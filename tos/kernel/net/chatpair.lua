-- SPDX-License-Identifier: GPL-3.0-or-later
-- Copyright (C) 2026 Discover! Interactive
-- ╔══════════════════════════════════════════════════════════════╗
-- ║  TOS Kernel - Chat / peer pairing                            ║
-- ║                                                              ║
-- ║  Out-of-band shared-secret bootstrap for two TRUSTED peers.  ║
-- ║                                                              ║
-- ║  Problem this solves:                                        ║
-- ║    Today, distributing a shared secret between two peers is  ║
-- ║    an eight-step manual ritual:                              ║
-- ║      1. operator on A: `net trust gen <B-addr>`              ║
-- ║      2. A prints 64 hex chars on screen                      ║
-- ║      3. operator transcribes them (no typos!)                ║
-- ║      4. operator on B: `net trust setSecret <A-addr> <hex>`  ║
-- ║    Until step 4 finishes, B can't decrypt anything from A,   ║
-- ║    and sends from B are refused by net.send() because B has  ║
-- ║    no secret for the TRUSTED peer.                           ║
-- ║                                                              ║
-- ║  This module replaces steps 2–4 with:                        ║
-- ║      1. operator on A: `net pair start` (shows 24-char code) ║
-- ║      2. operator on B: `net pair <A> <code>`                 ║
-- ║      3. both sides now share a secret for THIS link, keyed   ║
-- ║         by the PBKDF of the code (see "Per-link secret")     ║
-- ║                                                              ║
-- ║  Security model (the bit that matters):                      ║
-- ║    Pairing distributes a SECRET. It does NOT establish       ║
-- ║    TRUST. Both peers MUST already be at TRUSTED level on     ║
-- ║    both sides before pairing — that elevation is the manual  ║
-- ║    friction the operator explicitly keeps, so an automation  ║
-- ║    flaw here cannot trick the operator into trusting the     ║
-- ║    wrong peer. The worst case if a rogue actor on the OC     ║
-- ║    network learns the code is that the rogue's TRUSTED       ║
-- ║    address pairs in front of the legitimate one — but it     ║
-- ║    has to be TRUSTED first, which is the operator's call.    ║
-- ║                                                              ║
-- ║    The 5-minute window + 24-char code from a 31-character    ║
-- ║    alphabet (≈ 119 bits of entropy) bounds online brute      ║
-- ║    force comfortably. PBKDF cost on the code derivation      ║
-- ║    inherits crypto.hashPassword's tunable rounds.            ║
-- ║                                                              ║
-- ║    Distinct domain separator ("tos-chat-pair-v1") so a       ║
-- ║    stolen cluster-pair code can't be replayed here and       ║
-- ║    vice versa.                                               ║
-- ╚══════════════════════════════════════════════════════════════╝

local computer = require("computer")

local chatpair = {}

local crypto    = nil
local protocol  = nil
local trustMod  = nil
local netMod    = nil  -- set lazily because we live INSIDE kernel.net
local meshSend  = nil  -- function(to, kind, body), once the mesh is up
local _waiting  = nil  -- { peer =, fn = } while connect() waits for a confirm
local log       = nil
local LOG_TAG   = "chatpair"

-- ============================================================
-- Tunables
-- ============================================================

local PAIRING_WINDOW_SEC = 300   -- 5 minutes
local CODE_ALPHABET = "ABCDEFGHJKMNPQRSTUVWXYZ23456789"  -- skip 0/O/I/L/1
local CODE_LEN = 24
local PEER_CODE_LEN = 25  -- a window for one peer: see "Over the mesh"
local DOMAIN = "tos-chat-pair-v1"

-- Active window (receiver side): { code, secret, expires_at, paired_with }
-- nil when no window is open.
local _window = nil

-- We attribute pairing-driven trust.setSecret calls to "root" with
-- TIER.ROOT (= 3). The pairing window was opened by a ROOT-tier shell
-- session, but the packet handler runs deep inside the dispatch path
-- and we don't carry the originating actor through.
local PAIR_ACTOR = "root"
local TIER_ROOT  = 3

-- ============================================================
-- Init
-- ============================================================

function chatpair.init(opts)
  crypto   = opts and opts.crypto    or require("kernel.crypto")
  protocol = opts and opts.protocol  or require("kernel.net.protocol")
  trustMod = opts and opts.trust     or nil
  log      = opts and opts.log       or nil
  -- Optional injection point for tests; live kernel passes nothing
  -- here and we lazily require kernel.net on first use to avoid the
  -- init-time circular require with kernel.net.init.
  netMod   = opts and opts.net       or nil
end

-- Lazily attach the net module. kernel.net.init requires THIS file
-- during its own init(), so requiring kernel.net at module-load time
-- would be a cycle. We grab it on first use instead.
local function getNet()
  if netMod then return netMod end
  local ok, m = pcall(require, "kernel.net")
  if ok then netMod = m end
  return netMod
end

-- ============================================================
-- Code + secret derivation
-- ============================================================

--! crypto.salt returns CHARACTERS, uniform over its 62-symbol alphabet --
--! not uniform bytes. The byte-level rejection sampling below was written
--! for bytes: over the 62 ASCII codes that salt actually emits, `b % 31`
--! reaches only 27 of the 31 code characters, unevenly, so a code carried
--! about 113 bits rather than the ~119 the header states. A salt symbol's
--! POSITION is uniform over 62 = 2 * 31, so position mod 31 is exact. The
--! byte path stays for any source that does hand back raw bytes.
local SALT62 = "abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789"

local function generateCode(len)
  len = len or CODE_LEN
  local out, n = {}, #CODE_ALPHABET
  while #out < len do
    local raw = crypto.salt(64)
    for i = 1, #raw do
      if #out >= len then break end
      local ch = raw:sub(i, i)
      local pos = SALT62:find(ch, 1, true)
      local idx
      if pos then
        idx = ((pos - 1) % n) + 1
      else
        local b = raw:byte(i)
        if b < 248 then idx = (b % n) + 1 end  -- 248 = 31 * 8, largest multiple of 31 <= 256
      end
      if idx then out[#out + 1] = CODE_ALPHABET:sub(idx, idx) end
    end
  end
  return table.concat(out)
end

local function deriveSecret(code)
  -- hashPassword does the PBKDF; the salt argument is the domain
  -- separator so a code stolen from the cluster-pair UX cannot be
  -- replayed here (different DOMAIN → different secret).
  return crypto.hashPassword(code, DOMAIN)
end

-- Canonical MAC input: sorted address pair + timestamp, so BOTH sides
-- of the handshake produce the same value without having to know who
-- is "sender" or "receiver." Without this canonicalization the sender
-- would have to MAC over its own address and the receiver would
-- verify over the inbound `from` — which works one direction but
-- breaks for the confirm reply (where the roles are swapped). Using a
-- sorted pair sidesteps the asymmetry entirely.
local function macForCode(secret, addrA, addrB, ts)
  local lo, hi = tostring(addrA or ""), tostring(addrB or "")
  if lo > hi then lo, hi = hi, lo end
  return crypto.hmac(secret, lo .. "|" .. hi .. "|" .. tostring(ts or 0))
end

-- ============================================================
-- Per-link secret (pairing v2)
-- ============================================================
--! #SEC — v1 installed the CODE-DERIVED secret itself on both ends, so
--! every peer that paired during one `net pair start` window (the window
--! allows several, and `net pair status` counts them) held the SAME secret
--! with this machine. The mesh seals a message end-to-end with the secret
--! its sender shares with the recipient, and opens it with the secret for
--! the envelope's CLAIMED origin (meshctl.ingest), while every node relays
--! every envelope. So peer X, paired in the same window as Y, could read
--! Y's mail to us as it relayed it, and forge mail to us "from" Y.
--!
--! Deriving per link from the code and the two addresses would not help:
--! X typed the same code and knows both addresses. Each side therefore
--! adds a fresh nonce -- the initiator's in INIT, ours in CONFIRM -- and the
--! installed secret is HMAC(codeSecret, both addresses, both nonces). Both
--! packets are unicast and MAC'd under the code-derived secret, so the
--! nonces cannot be altered without the code, and a third machine that
--! has the code never sees them.
--!
--! Compatible both ways: v2 fields ride beside the unchanged v1 MAC. An
--! older receiver ignores them and confirms v1; an older initiator sends
--! none and is paired v1. Either way both ends install the same secret,
--! and the v1 case is logged: that peer shares the window secret with any
--! other older peer paired in the same window, until it is updated and
--! paired again. (test_chatpair.lua)
local PAIR_V2 = 2

local function nonceHex()
  -- crypto.salt is alphanumeric; hex keeps the value a plain token either way.
  return (crypto.salt(16):gsub(".", function(c) return string.format("%02x", c:byte()) end))
end

local function mac2(secret, addrA, addrB, ts, initNonce, confNonce)
  local lo, hi = tostring(addrA or ""), tostring(addrB or "")
  if lo > hi then lo, hi = hi, lo end
  return crypto.hmac(secret, table.concat({ "v2", lo, hi, tostring(ts or 0),
    tostring(initNonce or ""), tostring(confNonce or "") }, "|"))
end

local function linkSecret(secret, addrA, addrB, initNonce, confNonce)
  local lo, hi = tostring(addrA or ""), tostring(addrB or "")
  if lo > hi then lo, hi = hi, lo end
  return crypto.hmac(secret, table.concat({ DOMAIN, "link", lo, hi,
    tostring(initNonce), tostring(confNonce) }, "|"))
end

local function validNonce(n)
  return type(n) == "string" and #n >= 16 and #n <= 64 and not n:find("[^%x]")
end

-- ============================================================
-- Pre-condition check
-- ============================================================

-- Both pairing peers must already be at TRUSTED level on both sides.
-- This is the "manual friction" the operator keeps: pairing only
-- helps distribute a secret between peers they've already chosen to
-- trust; it cannot itself escalate trust.
local function ensureTrustedOrFail(addr)
  if not trustMod then return false, "trust manager unavailable" end
  local lvl = trustMod.getLevel(addr)
  if lvl < (trustMod.LEVEL and trustMod.LEVEL.TRUSTED or 2) then
    return false, "peer must be TRUSTED before pairing (run 'net trust <addr> full' first)"
  end
  return true
end

-- ============================================================
-- Receiver side ("net pair start")
-- ============================================================

--- Open a 5-minute pairing window. Returns (code, expires_at_uptime).
--- Caller displays the code to the operator; the operator types it on
--- the other peer. With `peer`, the window pairs that one address and no
--- other, and is the only kind that pairs over the mesh (see "Over the
--- mesh"); without it, any number of peers pair, point to point only.
function chatpair.startWindow(peer)
  if not crypto then return nil, "chatpair not initialized" end
  if peer ~= nil and (type(peer) ~= "string" or peer == "") then
    return nil, "peer address required"
  end
  local now = computer.uptime()
  local code = generateCode(peer and PEER_CODE_LEN or CODE_LEN)
  _window = {
    code        = code,
    secret      = deriveSecret(code),
    opens_at    = now,
    expires_at  = now + PAIRING_WINDOW_SEC,
    paired_with = {},
    peer        = peer,
  }
  if log then log.info(LOG_TAG, "pairing window opened ("..PAIRING_WINDOW_SEC.."s)") end
  return code, _window.expires_at
end

function chatpair.closeWindow()
  _window = nil
  if log then log.info(LOG_TAG, "pairing window closed") end
end

function chatpair.windowOpen()
  if not _window then return false end
  if computer.uptime() > _window.expires_at then
    _window = nil
    return false
  end
  return true
end

function chatpair.windowInfo()
  if not chatpair.windowOpen() then return nil end
  return {
    expires_in = _window.expires_at - computer.uptime(),
    paired     = #_window.paired_with,
    peer       = _window.peer,
  }
end

-- ============================================================
-- Packet handlers (registered by net.init)
-- ============================================================

-- ============================================================
-- Over the mesh
-- ============================================================
--! The mesh reaches a machine you cannot hear, but only with a shared
--! secret, and pairing was point to point: two machines that had never been
--! in range of each other could not be keyed at all, so mail between them
--! was refused. Seen on three machines in a line, 2026-11-05.
--!
--! Both MACs are keyed by the code and bound to both addresses and both
--! nonces, so a relay WITHOUT the code can neither forge an init or a
--! confirm nor learn the link secret, which never travels. The init goes out
--! on both routes with the same nonce; the receiver takes one per address per
--! window, so if both arrive the second is dropped and both sides still
--! derive the same secret. A confirm answers by the route its init came.
--!
--! #SEC (pentest, 2026-11-22) — ONLY A WINDOW FOR ONE PEER PAIRS OVER THE
--! MESH. The code does not prove who sent a packet: anyone holding it can
--! compute the MACs for any pair of addresses. Point to point that does not
--! matter, because the link layer names the real sender and a unicast is
--! heard by its addressee alone. Over the mesh neither holds: the envelope's
--! origin is whatever it says, and every node relays every envelope, nonces
--! included. A window open to anyone gives its code to every peer pairing in
--! it, so any one of them could init "as" another TRUSTED peer and replace
--! that peer's secret with one it could compute, or answer someone else's
--! init "as" this machine. So a mesh init is refused unless the window was
--! opened for that peer (`net pair start <peer>`), whose code then belongs to
--! the two machines alone; such a window refuses every other address on
--! either route; and its code is one character longer, which is how connect()
--! knows it may use the mesh. A shared code never touches it. (test_chatpair.lua)

--- How to reach a peer over the mesh. kernel.net sets it once the mesh is up.
function chatpair.setMeshSend(fn) meshSend = fn end

--- An init or a confirm that came over the mesh, from the address the
--- envelope names. The MAC decides whether that address is true.
function chatpair.onMeshPair(kind, body, from)
  if type(body) ~= "table" or type(from) ~= "string" then return end
  if kind == "init" then
    if chatpair.windowOpen() and not _window.peer then
      if log then
        log.warn(LOG_TAG, "pair_init over the mesh from " .. from:sub(1, 8)
          .. " refused: over the mesh, open the window for that peer (net pair start <peer>)")
      end
      return
    end
    chatpair.onPairInit({ payload = body }, from, function(confirm)
      if meshSend then pcall(meshSend, from, "confirm", confirm.payload) end
    end)
  elseif kind == "confirm" and _waiting and _waiting.peer == from then
    _waiting.fn(body)
  end
end

--- Receiver-side handler: inbound CHAT_PAIR_INIT.
--- Verifies the MAC against our window secret, installs the secret
--- locally, and sends CHAT_PAIR_CONFIRM back so the sender can do the
--- same on its side. `reply`, when given, is how to answer: the mesh, for
--- an init that came over it.
function chatpair.onPairInit(packet, from, reply)
  if not chatpair.windowOpen() then
    if log then log.warn(LOG_TAG, "pair_init from "..tostring(from):sub(1,8).." but no window open") end
    return
  end
  local p = packet.payload or {}
  if type(p.mac) ~= "string" or type(p.ts) ~= "number" then
    if log then log.warn(LOG_TAG, "malformed pair_init from "..tostring(from):sub(1,8)) end
    return
  end
  -- A window for one peer pairs that peer only, on either route.
  if _window.peer and from ~= _window.peer then
    if log then log.warn(LOG_TAG, "pair_init from "..tostring(from):sub(1,8)
      .." refused: this window is for "..tostring(_window.peer):sub(1,8)) end
    return
  end
  -- #SEC M-21 — we do NOT compare p.ts (the SENDER's uptime) against our
  -- own uptime: the two machines have independent, unsynchronised clocks,
  -- so the difference is meaningless and would reject legitimate inits at
  -- random. Replay is already bounded three ways: (1) our pairing window
  -- must be open (checked above), (2) per-address dedup (checked below),
  -- and (3) the MAC is computed over THIS window's secret, so an init
  -- captured from an earlier window fails MAC verification regardless of
  -- its timestamp. `p.ts` remains part of the authenticated payload but
  -- is not range-checked here.
  -- One pair attempt per address per window.
  for _, paddr in ipairs(_window.paired_with) do
    if paddr == from then
      if log then log.warn(LOG_TAG, "duplicate pair_init from "..tostring(from):sub(1,8)) end
      return
    end
  end
  -- Pre-condition: the sender must already be TRUSTED on our side.
  -- If not, we silently refuse — telling the sender they're not trusted
  -- would leak our trust DB to anyone who guesses the code.
  local okTrust, terr = ensureTrustedOrFail(from)
  if not okTrust then
    if log then log.warn(LOG_TAG, "pair_init from "..tostring(from):sub(1,8).." refused: "..terr) end
    return
  end
  -- MAC check. Compute over our own addr + the inbound sender's addr
  -- in canonical (sorted) order so both sides agree without caring
  -- which is the "sender".
  local net = getNet()
  local ourAddr = net and net.getAddress and net.getAddress() or nil
  if not ourAddr then
    if log then log.warn(LOG_TAG, "pair_init: no local address; dropping") end
    return
  end
  local expected = macForCode(_window.secret, ourAddr, from, p.ts)
  if not crypto.ctEquals(expected, p.mac) then
    if log then log.warn(LOG_TAG, "pair_init MAC mismatch from "..tostring(from):sub(1,8)) end
    return
  end
  -- v2 (per-link secret) when offered, and only if its nonce is proven
  -- under the code too. A v2 offer that does not verify is refused
  -- outright rather than quietly paired as v1.
  local v2 = (p.v == PAIR_V2)
  if v2 and not (validNonce(p.nonce) and type(p.mac2) == "string"
      and crypto.ctEquals(mac2(_window.secret, ourAddr, from, p.ts, p.nonce, nil), p.mac2)) then
    if log then log.warn(LOG_TAG, "pair_init v2 MAC mismatch from "..tostring(from):sub(1,8)) end
    return
  end
  local confNonce = v2 and nonceHex() or nil
  local installed = v2 and linkSecret(_window.secret, ourAddr, from, p.nonce, confNonce)
    or _window.secret

  -- Install the derived secret. Pre-condition checked above means
  -- trust.setSecret won't refuse on "Peer must be TRUSTED".
  local okS, sErr = trustMod.setSecret(PAIR_ACTOR, from, installed, TIER_ROOT)
  if not okS then
    if log then log.warn(LOG_TAG, "setSecret failed for "..tostring(from):sub(1,8)..": "..tostring(sErr)) end
    return
  end
  _window.paired_with[#_window.paired_with + 1] = from
  if log then
    log.info(LOG_TAG, "paired with "..tostring(from):sub(1,12).."...")
    if not v2 then
      log.warn(LOG_TAG, tostring(from):sub(1,8).." paired with the older (v1) handshake: "
        .. "it shares this window's secret with any other v1 peer paired in it. "
        .. "Update it and pair again.")
    end
  end

  -- Confirm back. Same canonical MAC so the sender can verify with
  -- (its own addr, our addr) → same value.
  local ts = computer.uptime()
  local payload = { mac = macForCode(_window.secret, ourAddr, from, ts), ts = ts }
  if v2 then
    payload.v     = PAIR_V2
    payload.nonce = confNonce
    payload.mac2  = mac2(_window.secret, ourAddr, from, ts, p.nonce, confNonce)
  end
  local confirm = protocol.makePacket(protocol.TYPE.CHAT_PAIR_CONFIRM, payload, { to = from })
  if reply then pcall(reply, confirm)
  elseif net and net.send then pcall(net.send, from, confirm) end
end

-- ============================================================
-- Sender side ("net pair <peer> <code>")
-- ============================================================

--- Pair with `peer` using the out-of-band code shown by the receiver.
--- Sends CHAT_PAIR_INIT, awaits CHAT_PAIR_CONFIRM, on success installs
--- the derived secret locally too.
---
--- Returns (true) on success or (false, reason) on failure.
function chatpair.connect(peer, code, timeout)
  if not crypto or not protocol or not trustMod then
    return false, "chatpair not initialized"
  end
  if type(peer) ~= "string" or peer == "" then
    return false, "peer address required"
  end
  if type(code) ~= "string" or #code < 4 then
    return false, "pairing code required"
  end
  local okTrust, terr = ensureTrustedOrFail(peer)
  if not okTrust then return false, terr end

  local net = getNet()
  if not net or not net.send or not net.on or not net.off then
    return false, "net module unavailable"
  end

  -- Normalise the code: alphabet is case-insensitive, but the receiver
  -- generated uppercase, so derive against uppercase here too.
  local norm   = code:upper():gsub("[^%w]", "")
  local secret = deriveSecret(norm)
  -- Only a code from a window for one peer may use the mesh, either way:
  -- see "Over the mesh".
  local single = (#norm == PEER_CODE_LEN)
  local ts     = computer.uptime()
  local ourAddr = net.getAddress and net.getAddress() or nil
  if not ourAddr then return false, "no local address" end

  local got, confirmPayload = false, nil
  local lid = net.onceFrom(protocol.TYPE.CHAT_PAIR_CONFIRM, peer, function(pkt)
    if not got then confirmPayload = pkt.payload; got = true end
  end)
  _waiting = single and { peer = peer, fn = function(body)
    if not got then confirmPayload = body; got = true end
  end } or nil

  -- v1 MAC unchanged (an older receiver checks only that); v2 fields ride
  -- beside it. See "Per-link secret" above.
  local initNonce = nonceHex()
  local pkt = protocol.makePacket(protocol.TYPE.CHAT_PAIR_INIT, {
    mac   = macForCode(secret, ourAddr, peer, ts),
    ts    = ts,
    v     = PAIR_V2,
    nonce = initNonce,
    mac2  = mac2(secret, ourAddr, peer, ts, initNonce, nil),
  }, { to = peer })
  local sent, sErr = net.send(peer, pkt)
  local viaMesh = false
  if meshSend and single then viaMesh = (pcall(meshSend, peer, "init", pkt.payload)) end
  if not sent and not viaMesh then
    net.off(protocol.TYPE.CHAT_PAIR_CONFIRM, lid)
    _waiting = nil
    return false, "send failed: "..tostring(sErr)
  end

  -- A mesh confirm has relays to cross, and each hop waits its turn.
  net.waitFor(function() return got end, timeout or (viaMesh and 30 or 10))
  net.off(protocol.TYPE.CHAT_PAIR_CONFIRM, lid)
  _waiting = nil
  if not got then
    return false, "no confirmation (wrong code, window expired, or peer offline)"
      .. "  [E-503 ERR_NET_PAIR_FAILED]"
  end

  -- Verify the confirm MAC. The receiver bound it to (us, their_ts)
  -- under the same code-derived secret, so a forged confirm from a
  -- bystander without the code can't authenticate.
  if type(confirmPayload) ~= "table"
     or type(confirmPayload.mac) ~= "string"
     or type(confirmPayload.ts)  ~= "number" then
    return false, "malformed confirm"
  end
  -- #SEC M-21 (round-1 "pairing never completes" root cause) — do NOT
  -- range-check confirmPayload.ts against our own clock. It is the
  -- RECEIVER's uptime: the two machines' clocks are independent and
  -- unsynchronised, so any pair of boxes booted more than the window
  -- apart could NEVER pair (|our_uptime - their_uptime| > 300 → refused
  -- every time, silently). This was the leftover sender-side twin of the
  -- receiver check M-21 already removed. Replay stays bounded the same
  -- three ways: the one-shot onceFrom listener only exists during THIS
  -- connect() call, the confirm must come from `peer`, and the MAC is
  -- computed over the code-derived secret + this ts — a confirm captured
  -- from an earlier exchange fails ctEquals below.
  -- Canonical MAC: (our addr, peer addr) sorted, plus confirm ts.
  -- Same value whether computed here or on the receiver.
  local installed
  if confirmPayload.v == PAIR_V2 then
    -- The receiver took the v2 offer: its nonce must be proven under the
    -- code, bound to OUR nonce, and both go into the per-link secret.
    if not (validNonce(confirmPayload.nonce) and type(confirmPayload.mac2) == "string"
        and crypto.ctEquals(mac2(secret, ourAddr, peer, confirmPayload.ts,
          initNonce, confirmPayload.nonce), confirmPayload.mac2)) then
      return false, "confirm MAC mismatch (wrong code or attacker on wire)"
    end
    installed = linkSecret(secret, ourAddr, peer, initNonce, confirmPayload.nonce)
  else
    local expected = macForCode(secret, ourAddr, peer, confirmPayload.ts)
    if not crypto.ctEquals(expected, confirmPayload.mac) then
      return false, "confirm MAC mismatch (wrong code or attacker on wire)"
    end
    -- An older receiver: it installed the code-derived secret, so we must too.
    installed = secret
    if log then
      log.warn(LOG_TAG, peer:sub(1,8).." answered with the older (v1) handshake; "
        .. "the link uses the pairing window's shared secret. Update it and pair again.")
    end
  end

  -- Install the secret locally so subsequent sends to `peer` encrypt
  -- and MAC correctly.
  local okI, iErr = trustMod.setSecret(PAIR_ACTOR, peer, installed, TIER_ROOT)
  if not okI then return false, "local setSecret failed: "..tostring(iErr) end

  if log then log.info(LOG_TAG, "paired with "..peer:sub(1,12).."...") end
  return true
end

return chatpair
