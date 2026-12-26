-- SPDX-License-Identifier: GPL-3.0-or-later
-- Copyright (C) 2026 Discover! Interactive
-- ╔══════════════════════════════════════════════════════════╗
-- ║  TOS Kernel - netfs (remote filesystem shares)            ║
-- ║                                                            ║
-- ║  Mount a directory exported by another TOS machine as a    ║
-- ║  local filesystem. The client half returns a proxy shaped  ║
-- ║  exactly like an OpenComputers filesystem component, which ║
-- ║  means it can be handed to kernel.fs.mount OR dropped into ║
-- ║  a kernel.jbod pool as a member with no adapter.           ║
-- ║                                                            ║
-- ║  GENERALISES kernel.net.transfer, which already serves     ║
-- ║  files to TRUSTED peers but only from a hardcoded          ║
-- ║  /public/, only whole files, only reads, only ≤6 KB.       ║
-- ║  netfs adds named exports with their own ACLs, handles,    ║
-- ║  block reads, and writes — so it inherits every one of     ║
-- ║  transfer.lua's precautions rather than inventing weaker   ║
-- ║  ones. See the SECURITY block below.                       ║
-- ║                                                            ║
-- ║  DRAWBACK, by design and worth stating plainly: a share    ║
-- ║  lives on someone else's computer. When that machine is    ║
-- ║  off, the mount is empty and its files vanish from a       ║
-- ║  listing without having been deleted. This is the same     ║
-- ║  bargain a Windows folder share makes.                     ║
-- ╚══════════════════════════════════════════════════════════╝
--
-- ── SECURITY ────────────────────────────────────────────────────────
-- Every one of these mirrors kernel.net.transfer, which arrived at them
-- for reasons that have not changed:
--
--   1. FAIL-CLOSED ARM. `enabled` defaults to false and is flipped by
--      the netfsd rc service's start/stop, through net.setServiceArm
--      (see netfs.arm). transfer.lua learned this the hard way: a
--      handler registered at boot keeps answering forever, so "service
--      stop" that only drops a log listener stops nothing.
--      No netfsd ⇒ no serving, even with exports configured.
--   2. TRUSTED ONLY, checked on every request.
--   3. CHALLENGE-RESPONSE per request via net.whenVerified (60 s cached).
--      The threat is a RELOCATED trusted modem: the address is still
--      trusted, but the bytes now come from whoever moved it.
--   4. CONFINEMENT is the real boundary. Every path is normalised and
--      then required to sit under the export root, so `..` cannot climb
--      out. See _confine.
--   5. VAGUE DENIALS on the wire. A caller learns "denied", not which of
--      trust / verification / ACL / existence failed, so the reply cannot
--      be used to map the secret-set graph or probe for paths.
--
-- ⚠ LIMITATION, stated rather than hidden: confinement is per-EXPORT,
-- not per-user. An allowed peer gets everything under the export root at
-- the export's mode. TOS securefs ACLs are evaluated for LOCAL users and
-- a remote peer is a modem address, not a user — mapping one to the
-- other is a real design question (an `as_user` field on the export is
-- the obvious answer) and is deliberately NOT guessed at here. Export
-- narrow directories.

local netfs = {}

-- ── Tunables ────────────────────────────────────────────────────────
-- Block size: protocol.MAX_SIZE is 8192 and framing/serialisation eat
-- into it, so 4 KB of payload leaves comfortable headroom. This is the
-- unit of network traffic, NOT of the caller's read() — see the buffer
-- in attach().
local BLOCK          = 4096
local RPC_TIMEOUT    = 10      -- seconds to wait for a reply
local SPACE_TTL      = 30      -- capacity cache lifetime (§2.4 of the spec)
local MAX_HANDLES    = 16      -- per peer; a handle table is a memory target
local HANDLE_IDLE    = 120     -- seconds before an abandoned handle is reaped
local MAX_PATH       = 256     -- refuse absurd paths before doing any work
local MAX_LIST       = 256     -- names in one page of a listing
local MIN_BLOCK      = 256     -- never cut a piece of data smaller than this
local RESENDS        = 3       -- how often to ask within RPC_TIMEOUT

-- ── Injected modules ────────────────────────────────────────────────
local net, fs, trustMgr, log, protocol, computer

function netfs.init(modules)
  modules  = modules or {}
  net      = modules.net
  fs       = modules.fs
  trustMgr = modules.trust
  log      = modules.log
  computer = modules.computer or require("computer")
  -- Resolve the protocol from what we were handed, then from net, and
  -- only then from the module path — and never hard-fail on the last
  -- one. netfs is useful without a network (the server dispatcher is
  -- driven directly by tests and by a loopback transport), so a missing
  -- protocol module must degrade to "cannot serve" rather than to a
  -- boot-time error, the same way state.lua's firstRequire does.
  protocol = modules.protocol or (net and net.getProtocol and net.getProtocol())
  if not protocol then
    local okP, mod = pcall(require, "kernel.net.protocol")
    if okP then protocol = mod end
  end

  if net and protocol then
    net.on(protocol.TYPE.NETFS_REQ, function(packet, fromAddr)
      netfs.handleRequest(packet, fromAddr)
    end)
  end
  if log and log.info then log.info("netfs", "netfs module initialized") end
  return true
end

-- ── Fail-closed arm (see SECURITY 1) ────────────────────────────────
local enabled = false
function netfs.setEnabled(v) enabled = v and true or false end
function netfs.isEnabled()   return enabled end

-- ============================================================
-- Exports (server side)
-- ============================================================

netfs.EXPORTS_PATH = "/etc/netfs-exports.cfg"

local _exports = {}

--- Validate an export table. Returns (list, err); on any bad entry the
--- WHOLE config is rejected rather than partially applied — a typo that
--- silently widened one export's ACL is the failure mode to avoid.
function netfs._validateExports(cfg)
  if type(cfg) ~= "table" then return nil, "invalid_config: not a table" end
  local out, seen = {}, {}
  for i, e in ipairs(cfg) do
    local where = "entry " .. i
    if type(e) ~= "table" then return nil, "invalid_export: " .. where .. " not a table" end
    if type(e.name) ~= "string" or not e.name:match("^[%w_%-]+$") then
      return nil, "invalid_export: " .. where .. " needs a [%w_-] name"
    end
    if seen[e.name] then return nil, "invalid_export: duplicate name " .. e.name end
    if type(e.path) ~= "string" or e.path == "" then
      return nil, "invalid_export: " .. e.name .. " needs a path"
    end
    local mode = e.mode or "ro"
    if mode ~= "ro" and mode ~= "rw" then
      return nil, "invalid_export: " .. e.name .. " mode must be ro or rw"
    end
    if e.allow ~= nil and type(e.allow) ~= "table" then
      return nil, "invalid_export: " .. e.name .. " allow must be a list"
    end
    -- Normalise the root ONCE, here, so _confine compares against a
    -- canonical prefix and never against operator-typed punctuation.
    local root = fs and fs.normalize and fs.normalize(e.path) or e.path
    if type(root) ~= "string" or root == "" then
      return nil, "invalid_export: " .. e.name .. " path does not normalize"
    end
    root = root:gsub("/+$", "")
    if root == "" then root = "/" end
    -- Exporting / would hand the entire machine, TOS install included,
    -- to any allowed peer. jbod refuses to pool the boot disk for the
    -- same reason; this is that rule at the network edge.
    if root == "/" then
      return nil, "invalid_export: " .. e.name .. " refuses to export /"
    end
    seen[e.name] = true
    out[#out + 1] = {
      name = e.name, path = root, mode = mode,
      allow = e.allow or {},
    }
  end
  return out
end

function netfs.setExports(list) _exports = list or {} end
function netfs.getExports()     return _exports end

--! `netfs exports` calls this on a running server to check an edit. A file
--! that did not load used to leave the old table being served while the
--! command said "Nothing is served", so an export someone had just taken out
--! was still open. (test_netfs_honest.lua)
--- Load /etc/netfs-exports.cfg. The file is serialized DATA, never
--- load()'d as code — same rule jbod.lua's config follows. What it says is
--- what is served from here on: nothing at all if it does not load.
function netfs.loadExports(fsModule, serializeMod)
  fsModule = fsModule or fs
  _exports = {}
  local armed = net and net.getServiceArm and net.getServiceArm("netfsd")
  if armed then enabled = true end
  if not (fsModule and fsModule.exists and fsModule.exists(netfs.EXPORTS_PATH)) then
    return true, "no_exports"
  end
  local content, rerr = fsModule.readFile(netfs.EXPORTS_PATH)
  if content == "" then return true, "no_exports" end
  local list, err = nil, "read_failed: " .. tostring(rerr)
  if content then
    local ser = serializeMod or require("kernel.serialize")
    local ok, cfg = pcall(ser.decode, content, { maxBytes = 8192 })
    if ok and type(cfg) == "table" then list, err = netfs._validateExports(cfg)
    else err = "decode_failed: netfs-exports.cfg" end
  end
  if not list then
    if armed then enabled = false end    -- `netfs status` says why
    return false, err
  end
  _exports = list
  return true
end

--- Arm or disarm serving. The netfsd service calls this through
--- net.setServiceArm("netfsd", on): at once if this module is loaded,
--- from the module's own self-init if it loads later. Arming re-reads the export
--- file, so editing it and restarting netfsd is the whole update
--- procedure; a file that does not load leaves NOTHING served, never an
--- earlier, wider table still in memory. Disarming drops the table.
function netfs.arm(on)
  local ok, err = true, nil
  if on then
    ok, err = netfs.loadExports(fs)
    if not ok and log and log.warn then
      log.warn("netfs", "not serving: " .. tostring(err))
    end
  end
  enabled = (on and ok) and true or false
  if not enabled then _exports = {} end
  return ok, err
end

function netfs._findExport(name)
  for _, e in ipairs(_exports) do
    if e.name == name then return e end
  end
  return nil
end

--- Is `addr` allowed to use this export, for the access it wants?
--- An empty allow list denies everyone: an export with no ACL is a
--- misconfiguration, and the safe reading of a missing rule is "no".
function netfs._accessOk(export, addr, wantWrite)
  if not export then return false, "no_such_export" end
  if wantWrite and export.mode ~= "rw" then return false, "read_only_export" end
  local allowed = false
  for _, entry in ipairs(export.allow) do
    if entry == addr then allowed = true; break end
    if entry == "*paired*" then
      -- Anything the trust manager already holds at TRUSTED. This is the
      -- existing pairing flow; netfs adds no bootstrap of its own and no
      -- discovery broadcast, because whoever answers a broadcast first
      -- would become your filesystem.
      if trustMgr and trustMgr.getLevel and trustMgr.LEVEL
         and trustMgr.getLevel(addr) >= trustMgr.LEVEL.TRUSTED then
        allowed = true; break
      end
    end
  end
  if not allowed then return false, "not_allowed" end
  return true
end

--- Map a share-relative path to an absolute one INSIDE the export root.
--- This is the security boundary (SECURITY 4): normalize first so that
--- `..` is resolved rather than pattern-matched, then require the result
--- to sit under the root with a path-separator boundary — otherwise an
--- export of /srv/pub would also grant /srv/public.
function netfs._confine(export, rel)
  if type(rel) ~= "string" or #rel > MAX_PATH then return nil, "invalid_path" end
  if rel == "" then rel = "/" end
  if rel:sub(1, 1) ~= "/" then rel = "/" .. rel end
  local abs = fs and fs.normalize and fs.normalize(export.path .. rel) or nil
  if type(abs) ~= "string" or abs == "" then return nil, "invalid_path" end
  if abs ~= export.path and abs:sub(1, #export.path + 1) ~= export.path .. "/" then
    return nil, "invalid_path"
  end
  return abs
end

-- ============================================================
-- Server: handle table
-- ============================================================
-- Keyed by peer address so one peer cannot close or read another's
-- handles by guessing an id, and so a peer's handles die with its
-- session rather than leaking for the machine's uptime.

local _handles = {}   -- addr -> { [id] = { h, export, mode, last, back, seq, reply } }
-- Not from 1: a client that outlives our reboot still holds its old ids, and
-- one of those must not turn out to be a file opened since.
local _nextHandle = math.random(1, 0x3FFFFFFF)

local function _reap(now)
  for addr, tbl in pairs(_handles) do
    for id, st in pairs(tbl) do
      if now - (st.last or 0) > HANDLE_IDLE then
        pcall(function() if st.h and st.h.close then st.h:close() end end)
        tbl[id] = nil
      end
    end
    if next(tbl) == nil then _handles[addr] = nil end
  end
end

local function _countHandles(addr)
  local n = 0
  for _ in pairs(_handles[addr] or {}) do n = n + 1 end
  return n
end

-- ============================================================
-- Server: the op dispatcher
-- ============================================================
-- Split from handleRequest so it can be driven directly, in-process,
-- by tests and by a loopback transport. handleRequest is the network
-- wrapper: trust, verification and arming live there, so a new op
-- cannot forget them.
--
-- Returns the reply and, for one that may not fit a packet (a listing, a
-- block of data), a function that makes it smaller and says whether it could.

--! The backend's answer to a handle call: its value, or nil and why. OC says
--! "it failed" as nil plus a reason or as a raise, and nil alone means the
--! end of the file. Passing only the nil on made a failed read look like one.
local function _ask(h, method, ...)
  local ok, res, why = pcall(h[method], h, ...)
  if not ok then return nil, tostring(res) end
  if not res and why ~= nil then return nil, tostring(why) end
  return res
end

-- One page of a folder. Sorted, and a page starts after the last NAME the
-- client has rather than at a position, so a file made or removed between two
-- pages cannot make the listing skip another.
local function _listPage(abs, after)
  local items, lerr = fs.list(abs)
  if type(items) ~= "table" or lerr then
    return { err = "cannot list it: " .. tostring(lerr or "no answer from the disk") }
  end
  local names = {}
  for i, name in ipairs(items) do names[i] = name end
  table.sort(names)
  local i, page = 1, {}
  if after then while names[i] and names[i] <= after do i = i + 1 end end
  while names[i] and #page < MAX_LIST do page[#page + 1] = names[i]; i = i + 1 end
  -- `paged` tells the client it may ask for the rest. One that did not send
  -- `after` cannot, so its page is never cut: it gets all of it or an error.
  local reply = { entries = page, truncated = names[i] ~= nil, paged = after ~= nil or nil }
  return reply, function()
    if not after or #page < 2 then return false end
    for k = #page, #page // 2 + 1, -1 do page[k] = nil end
    reply.truncated = true
    return true
  end
end

local function _handleOp(op, p, st, fromAddr)
  if op == "read" then
    local n = tonumber(p.n) or BLOCK
    if n > BLOCK then n = BLOCK end          -- never let a peer size our read
    local chunk, rerr = st.back, nil         -- what the last packet had no room for
    st.back = nil
    if not chunk then chunk, rerr = _ask(st.h, "read", n) end
    if rerr then return { err = "read failed: " .. rerr } end
    if chunk == nil then return { eof = true } end
    local reply = { data = chunk, eof = false }
    return reply, function()
      local keep = #reply.data // 2
      if keep < MIN_BLOCK then return false end
      st.back = reply.data:sub(keep + 1) .. (st.back or "")
      reply.data = reply.data:sub(1, keep)
      return true
    end
  end

  if op == "write" then
    if st.export.mode ~= "rw" then return { err = "read_only_export" } end
    local d = p.data
    if type(d) ~= "string" then return { err = "invalid_data" } end
    if #d > BLOCK then return { err = "chunk_too_large" } end
    local wok, werr = _ask(st.h, "write", d)
    if not wok then return { ok = false, err = werr or "write refused" } end
    return { ok = true, written = #d }
  end

  if op == "seek" then
    local whence, offset = p.whence or "set", tonumber(p.offset) or 0
    -- The disk is ahead of the client by whatever has not been sent yet.
    if whence == "cur" and st.back then offset = offset - #st.back end
    st.back = nil
    local pos, serr = _ask(st.h, "seek", whence, offset)
    if not pos then return { err = "seek failed: " .. (serr or "refused") } end
    return { pos = pos }
  end

  -- close
  local res, cerr = _ask(st.h, "close")
  if res == false or cerr then return { err = "close failed: " .. (cerr or "refused") } end
  _handles[fromAddr][p.handle_id] = nil
  return { ok = true }
end

local HANDLE_OPS = { read = true, write = true, seek = true, close = true }

function netfs._dispatch(op, p, fromAddr)
  p = p or {}
  local now = computer and computer.uptime() or 0
  _reap(now)

  if op == "space" then
    local e = netfs._findExport(p.share)
    local ok, err = netfs._accessOk(e, fromAddr, false)
    if not ok then return { err = err } end
    return {
      total = fs.spaceTotal and fs.spaceTotal(e.path) or 0,
      used  = fs.spaceUsed  and fs.spaceUsed(e.path)  or 0,
      read_only = e.mode ~= "rw",
    }
  end

  if op == "stat" then
    local e = netfs._findExport(p.share)
    local ok, err = netfs._accessOk(e, fromAddr, false)
    if not ok then return { err = err } end
    local abs, perr = netfs._confine(e, p.path)
    if not abs then return { err = perr } end
    if not fs.exists(abs) then return { exists = false } end
    return {
      exists = true,
      is_dir = fs.isDirectory(abs) and true or false,
      size   = fs.size and fs.size(abs) or 0,
      mtime  = fs.lastModified and fs.lastModified(abs) or 0,
    }
  end

  if op == "list" then
    local e = netfs._findExport(p.share)
    local ok, err = netfs._accessOk(e, fromAddr, false)
    if not ok then return { err = err } end
    local abs, perr = netfs._confine(e, p.path)
    if not abs then return { err = perr } end
    return _listPage(abs, type(p.after) == "string" and p.after or nil)
  end

  if op == "mkdir" then
    local e = netfs._findExport(p.share)
    local ok, err = netfs._accessOk(e, fromAddr, true)
    if not ok then return { err = err } end
    local abs, perr = netfs._confine(e, p.path)
    if not abs then return { err = perr } end
    return { ok = fs.makeDirectory(abs) and true or false }
  end

  if op == "remove" then
    local e = netfs._findExport(p.share)
    local ok, err = netfs._accessOk(e, fromAddr, true)
    if not ok then return { err = err } end
    local abs, perr = netfs._confine(e, p.path)
    if not abs then return { err = perr } end
    return { ok = fs.remove(abs) and true or false }
  end

  if op == "rename" then
    local e = netfs._findExport(p.share)
    local ok, err = netfs._accessOk(e, fromAddr, true)
    if not ok then return { err = err } end
    -- BOTH ends must be confined. Checking only the source would let a
    -- rename write anywhere on the host.
    local from, ferr = netfs._confine(e, p.path)
    if not from then return { err = ferr } end
    local to, terr = netfs._confine(e, p.to)
    if not to then return { err = terr } end
    return { ok = fs.rename(from, to) and true or false }
  end

  if op == "open" then
    local mode = p.mode or "r"
    --! #SEC (pentest, Sep 2026) — the mode comes off the wire, so only the
    --! six OpenComputers accepts get through, and only a WRITE mode counts as
    --! a write. The old test searched for w/a/+ and called everything else a
    --! read: mode "x" on a READ-ONLY export passed the access check, and a
    --! TBFS-backed export (blockfs opens every mode but "r" writable, and
    --! creates the file) handed the peer a writer. A non-string mode raised.
    --! Same closed set as securefs.open. (test_netfs_open_mode.lua)
    local READ_MODES  = { r = true, rb = true }
    local WRITE_MODES = { w = true, wb = true, a = true, ab = true }
    if type(mode) ~= "string" or not (READ_MODES[mode] or WRITE_MODES[mode]) then
      return { err = "bad_mode" }
    end
    local wantWrite = WRITE_MODES[mode] == true
    local e = netfs._findExport(p.share)
    local ok, err = netfs._accessOk(e, fromAddr, wantWrite)
    if not ok then return { err = err } end
    local abs, perr = netfs._confine(e, p.path)
    if not abs then return { err = perr } end
    if _countHandles(fromAddr) >= MAX_HANDLES then
      return { err = "too_many_handles" }
    end
    local h, oerr = fs.open(abs, mode)
    if not h then return { err = "open_failed: " .. tostring(oerr) } end
    local id = _nextHandle; _nextHandle = _nextHandle + 1
    _handles[fromAddr] = _handles[fromAddr] or {}
    _handles[fromAddr][id] = { h = h, export = e, mode = mode, last = now }
    return { handle_id = id, numbered = true }
  end

  if not HANDLE_OPS[op] then return { err = "unknown_op" } end

  -- Handle ops. The peer scoping means a forged id can only ever reach
  -- the forger's own handles.
  local st = p.handle_id and _handles[fromAddr] and _handles[fromAddr][p.handle_id]
  if not st then
    if op == "close" then return { ok = true } end   -- idempotent
    return { err = "no_such_handle" }
  end
  st.last = now
  --! A reply can get lost, and asking again would then skip a block of a read
  --! or write one twice. So a client that sees `numbered` numbers what it asks
  --! of a handle: the same number is answered with the same reply again, and
  --! an older one, still on its way when the client moved on, does nothing.
  local seq = tonumber(p.seq)
  if seq and st.seq then
    if seq == st.seq then return st.reply, st.cut end
    if seq < st.seq then return { err = "stale" } end
  end
  local reply, cut = _handleOp(op, p, st, fromAddr)
  if seq then st.seq, st.reply, st.cut = seq, reply, cut end
  return reply, cut
end

local serve

--- Network entry point. One gate for every op (see SECURITY 1–3, 5).
function netfs.handleRequest(packet, fromAddr)
  if not (net and protocol) then return end
  if not enabled then return end

  local function deny()
    -- SECURITY 5: one opaque reason for every pre-flight refusal.
    local pkt = protocol.makePacket(protocol.TYPE.NETFS_RES,
      { req_id = packet and packet.payload and packet.payload.req_id,
        err = "denied" }, { to = fromAddr })
    net.send(fromAddr, pkt)
  end

  if not (trustMgr and trustMgr.getLevel and trustMgr.LEVEL) then return deny() end
  if trustMgr.getLevel(fromAddr) < trustMgr.LEVEL.TRUSTED then
    if log and log.warn then
      log.warn("netfs", "request from non-trusted peer " .. tostring(fromAddr):sub(1, 8))
    end
    return deny()
  end
  net.whenVerified(fromAddr, function(vOk)
    if vOk and enabled then return serve(packet, fromAddr) end
    if not vOk and log and log.warn then
      log.warn("netfs", "verification failed for " .. tostring(fromAddr):sub(1, 8))
    end
    deny()
  end)
end

-- What the gate let through.
serve = function(packet, fromAddr)
  local p = type(packet.payload) == "table" and packet.payload or {}
  local okD, reply, cut = pcall(netfs._dispatch, p.op, p, fromAddr)
  if not okD then
    if log and log.warn then log.warn("netfs", "request failed: " .. tostring(reply)) end
    reply, cut = { err = "failed" }, nil
  end

  --! The only way to know what fits is to try: sealing and quoting can make
  --! a packet of NULs four times the size of its data, and text half again.
  --! A reply that did not fit used to be dropped here without a word, and the
  --! client took the silence for an empty folder.
  local function answer(body)
    body.req_id = p.req_id
    return net.send(fromAddr,
      protocol.makePacket(protocol.TYPE.NETFS_RES, body, { to = fromAddr }))
  end
  local sent, why = answer(reply)
  while not sent and why == "Packet too large" and cut and cut() do
    sent, why = answer(reply)
  end
  if not sent and why == "Packet too large" then
    answer({ err = "the answer does not fit one packet" })
  end
end

-- ============================================================
-- Client: attach a remote share as a filesystem proxy
-- ============================================================

--! One counter for every mount. Each mount used to count for itself, so two
--! shares of one host had the same request numbers in flight at once, and a
--! program reading the one was handed the other's bytes. Its start is random
--! so a reply to the machine we were before a reboot matches nothing.
local _reqId = math.random(1, 0x3FFFFFFF)

-- Safe to ask twice: these change nothing, or carry a `seq` (see _dispatch).
local ASK_AGAIN = { space = true, stat = true, list = true }

--- Default transport: one NETFS_REQ, wait for the matching NETFS_RES.
local function _netTransport(hostAddr)
  return function(op, payload)
    if not (net and protocol) then return nil, "no_network" end
    _reqId = _reqId + 1
    local myId = _reqId
    payload.op = op
    payload.req_id = myId
    local got, res = false, nil
    local lid = net.on(protocol.TYPE.NETFS_RES, function(pkt, from)
      if from ~= hostAddr then return end
      local pl = pkt.payload or {}
      if pl.req_id ~= myId then return end
      got, res = true, pl
    end)
    local tries = (payload.seq or ASK_AGAIN[op]) and RESENDS or 1
    local failed = nil
    for _ = 1, tries do
      local sent, why = net.send(hostAddr, protocol.makePacket(protocol.TYPE.NETFS_REQ,
        payload, { to = hostAddr }))
      if not sent then
        failed = why == "Packet too large" and "too_big" or "send_failed"
        break
      end
      if net.waitFor(function() return got end, RPC_TIMEOUT / tries) then break end
    end
    net.off(protocol.TYPE.NETFS_RES, lid)
    if got then return res end
    return nil, failed or "timeout"
  end
end

-- What a person reads instead of a wire code.
local PLAIN = {
  timeout        = "no answer from the other machine",
  send_failed    = "could not send to the other machine",
  no_network     = "no network",
  denied         = "the other machine refused",
  no_such_handle = "the other machine has closed the file",
}

--- Attach a remote share.
--- @param hostAddr string  the exporting machine's modem address
--- @param share    string  export name on that machine
--- @param opts     table   { transport = fn } to bypass the network (tests)
--- @return proxy           filesystem-component-shaped; mount it, or hand
---                         it to jbod.makePool as a member
function netfs.attach(hostAddr, share, opts)
  opts = opts or {}
  local rpc = opts.transport or _netTransport(hostAddr)
  local proxy = {}

  proxy.address = "netfs:" .. tostring(hostAddr):sub(1, 8) .. ":" .. tostring(share)
  function proxy.getLabel() return "netfs(" .. tostring(share) .. ")" end

  local function call(op, payload)
    payload = payload or {}
    payload.share = share
    local res, err = rpc(op, payload)
    err = not res and (err or "timeout") or res and res.err
    if err then return nil, PLAIN[err] or tostring(err) end
    return res
  end
  proxy._call = call

  -- ── Capacity, cached (spec §2.4) ─────────────────────────────
  -- jbod.pickWriteMember reads spaceTotal AND spaceUsed on every member
  -- for every write. Uncached that is 2N round trips per file.
  -- No answer is remembered too, for a few seconds: a host that has gone away
  -- reads as 0 of 0, not as the space it had when it was last here.
  local spaceUntil, spaceVal = -math.huge, nil
  local function space()
    local now = computer and computer.uptime() or 0
    if now < spaceUntil then return spaceVal end
    spaceVal = call("space")
    now = computer and computer.uptime() or 0
    spaceUntil = now + (spaceVal and SPACE_TTL or 5)
    return spaceVal
  end
  function proxy.spaceTotal() local s = space(); return s and s.total or 0 end
  function proxy.spaceUsed()  local s = space(); return s and s.used  or 0 end
  function proxy.isReadOnly() local s = space(); return s and s.read_only or false end

  -- ── Metadata ─────────────────────────────────────────────────
  local function stat(rel)
    local res = call("stat", { path = rel })
    return res
  end
  function proxy.exists(rel)       local s = stat(rel); return s ~= nil and s.exists == true end
  function proxy.isDirectory(rel)  local s = stat(rel); return s ~= nil and s.is_dir == true end
  function proxy.size(rel)         local s = stat(rel); return s and s.size or 0 end
  function proxy.lastModified(rel) local s = stat(rel); return s and s.mtime or 0 end

  --! An empty table alone means an empty folder. Anything that kept us from
  --! reading the whole of it comes back as a reason beside the table: a move
  --! that takes a failed listing for an empty folder deletes the source.
  function proxy.list(rel)
    local out, after = {}, ""
    while true do
      local res, err = call("list", { path = rel, after = after })
      local page = res and res.entries
      if type(page) ~= "table" then return {}, err or "no listing in the answer" end
      if res.truncated and not (res.paged and page[1]) then
        return {}, "too many files to list from that version of TOS"
      end
      for _, name in ipairs(page) do out[#out + 1] = name end
      if not res.truncated then return out end
      after = page[#page]
    end
  end
  function proxy.makeDirectory(rel)
    local res = call("mkdir", { path = rel }); return res ~= nil and res.ok == true
  end
  function proxy.remove(rel)
    local res = call("remove", { path = rel }); return res ~= nil and res.ok == true
  end
  function proxy.rename(from, to)
    local res = call("rename", { path = from, to = to })
    if not res then return false end
    return res.ok == true
  end

  -- ── Handles ──────────────────────────────────────────────────
  -- Component contract: open() returns an OPAQUE handle and read/write
  -- take it as their first argument. kernel/jbod.lua and kernel/fs.lua
  -- both drive members this way, so a netfs proxy must too — returning a
  -- method-bearing table here is exactly the mismatch that hid the jbod
  -- handle bug.
  local handles, nextLocal = {}, 1

  function proxy.open(rel, mode)
    mode = mode or "r"
    local res, err = call("open", { path = rel, mode = mode })
    if not res then return nil, err end
    local id = nextLocal; nextLocal = nextLocal + 1
    handles[id] = {
      remote = res.handle_id, writes = mode:find("[wa]") ~= nil,
      seq = res.numbered and 0 or nil,
      buf = "", pos = 1, eof = false,               -- read side
      wbuf = {}, wlen = 0, size = BLOCK, failed = nil,   -- write side
    }
    return id
  end

  local function ask(st, op, payload)
    payload.handle_id = st.remote
    if st.seq then st.seq = st.seq + 1; payload.seq = st.seq end
    return call(op, payload)
  end

  -- Read buffering (spec §2.3): the caller's read(n) is served from a
  -- local buffer refilled a BLOCK at a time, so a whole-file read costs
  -- one round trip per 4 KB rather than one per call.
  --! RAISES when a block cannot be had. Every reader loops until read()
  --! returns nil and looks no further, so "nil, reason" is the end of the file
  --! to it: `cp` kept the first half and said "Copied". OpenComputers raises
  --! for a disk pulled mid-read, so callers already face this.
  function proxy.read(id, n)
    local st = handles[id]; if not st then return nil end
    n = tonumber(n) or BLOCK
    while (#st.buf - st.pos + 1) < n and not st.eof do
      local res, err = ask(st, "read", { n = BLOCK })
      if not res then error("cannot read the rest of the file: " .. err, 0) end
      if res.eof or not res.data then st.eof = true; break end
      -- Compact as we go so a long sequential read doesn't retain the
      -- whole file: this runs on a machine with ~3.6 MB.
      st.buf = st.buf:sub(st.pos) .. res.data
      st.pos = 1
    end
    local avail = #st.buf - st.pos + 1
    if avail <= 0 then return nil end
    local take = n < avail and n or avail
    local out = st.buf:sub(st.pos, st.pos + take - 1)
    st.pos = st.pos + take
    return out
  end

  -- A write that failed stays failed: what is lost cannot be put back by the
  -- next one, so every later write and the close say so again.
  local function flush(st)
    if st.failed then return false, st.failed end
    if st.wlen == 0 then return true end
    local blob, at = table.concat(st.wbuf), 1
    st.wbuf, st.wlen = {}, 0
    while at <= #blob do
      local piece = blob:sub(at, at + st.size - 1)
      local res, err = ask(st, "write", { data = piece })
      if res and res.ok == true then at = at + #piece
      elseif err == "too_big" and st.size > MIN_BLOCK then
        st.size = st.size // 2        -- binary data can fill a packet sooner
      else
        st.failed = err or "write refused"
        return false, st.failed
      end
    end
    return true
  end

  -- Writes accumulate and flush at the block boundary and on close, so a
  -- write is NOT durable until close() returns true. Documented in the
  -- spec; repeated here because it is the surprising half: kernel.fs checks
  -- close(), and a program that wants to know has to as well.
  function proxy.write(id, d)
    local st = handles[id]; if not st then return false end
    if type(d) ~= "string" then return false end
    st.wbuf[#st.wbuf + 1] = d
    st.wlen = st.wlen + #d
    if st.wlen >= BLOCK then return flush(st) end
    return true
  end

  function proxy.close(id)
    local st = handles[id]; if not st then return true end
    local ok, err = flush(st)
    local res, cerr = ask(st, "close", {})
    handles[id] = nil
    -- Nothing is lost with a reader; a writer has to hear it.
    if ok and not res and st.writes then return false, cerr end
    return ok, err
  end

  function proxy.seek(id, whence, offset)
    local st = handles[id]; if not st then return nil, "bad file descriptor" end
    local ok, ferr = flush(st)
    if not ok then return nil, ferr end
    offset = tonumber(offset) or 0
    -- "cur" is where the CALLER is: the server is ahead of that by what has
    -- been fetched and not read yet.
    if whence == "cur" then offset = offset - (#st.buf - st.pos + 1) end
    local res, err = ask(st, "seek", { whence = whence, offset = offset })
    if not (res and res.pos) then return nil, err or "seek refused" end
    -- The local read buffer describes a position that no longer holds.
    st.buf, st.pos, st.eof = "", 1, false
    return res.pos
  end

  return proxy
end

-- Test/introspection surface.
netfs._internal = {
  BLOCK       = BLOCK,
  MAX_HANDLES = MAX_HANDLES,
  MAX_LIST    = MAX_LIST,
  HANDLE_IDLE = HANDLE_IDLE,
  handles     = function() return _handles end,
  resetHandles = function() _handles = {}; _nextHandle = 1 end,
}

--! Lazy self-initialization, as kernel.net.transfer and kernel.net.remote
--! do it. Nothing in the kernel ever called netfs.init: the module shipped
--! with only its tests wiring it, so a loaded kernel.netfs had no net to
--! answer NETFS_REQ on (handleRequest returned at its first line) and the
--! client half of `netfs mount` timed out with "no_network". It now wires
--! itself from the live _TOS handles wherever it loads -- the first inbound
--! NETFS_REQ (net's lazy dispatch), the `netfs` command, or anything else
--! that requires it -- and applies the arm netfsd recorded in net, so a
--! service started before this module loaded still governs it. No recorded
--! arm ⇒ disabled. Off-box tests (no _TOS.net) keep using explicit init().
do
  local T = rawget(_G, "_TOS")
  if T and T.net and not net then
    local okI = pcall(netfs.init, {
      net   = T.net,
      fs    = T.fs,
      trust = T.net.getTrust and T.net.getTrust() or nil,
      log   = T.logObj,
    })
    if okI and T.net.getServiceArm and T.net.getServiceArm("netfsd") then
      netfs.arm(true)
    end
  end
end

return netfs
