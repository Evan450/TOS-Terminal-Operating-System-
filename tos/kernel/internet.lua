-- SPDX-License-Identifier: GPL-3.0-or-later
-- Copyright (C) 2026 Discover! Interactive
-- ╔══════════════════════════════════════════════════════════╗
-- ║  TOS Kernel - Internet card transport                     ║
-- ║                                                            ║
-- ║  ONE place that answers "can this machine reach outside    ║
-- ║  the world, and how much of it may it pull in?" — so pkg,  ║
-- ║  the compat shim, sysinfo and the `internet` command all   ║
-- ║  agree, and so every size/timeout bound lives together     ║
-- ║  instead of once per caller.                               ║
-- ║                                                            ║
-- ║  An OpenComputers internet card offers two things, each    ║
-- ║  separately switchable in the mod's own config:            ║
-- ║    HTTP  — request(url, [postData], [headers], [method])   ║
-- ║    TCP   — connect(host:port)  (raw sockets)               ║
-- ║  A card with HTTP disabled server-side is present and      ║
-- ║  useless; status() reports the difference so an operator    ║
-- ║  is told "your server has HTTP off" rather than "failed".  ║
-- ╚══════════════════════════════════════════════════════════╝
--
--! THREAT MODEL — read before widening anything here.
--!
--! This module is the first way code on a TOS machine can reach a system
--! outside the Minecraft world. Two consequences follow, and they pull in
--! opposite directions:
--!
--!   1. OUTBOUND is an exfiltration channel. Anything a program can read,
--!      it can now post somewhere. That is why reaching this module at all
--!      requires the `internet` capability, which a package manifest must
--!      declare and an operator must accept — the same shape as
--!      peripheral.modem. The bounds below are NOT a containment boundary
--!      against code that holds the cap; the capability grant is.
--!   2. INBOUND is untrusted bytes. Everything this returns was written by
--!      a stranger. It is never executed here, never deserialized here, and
--!      the byte caps exist so a hostile (or merely large) response cannot
--!      exhaust a machine whose entire RAM is measured in kilobytes.
--!
--! What this module deliberately does NOT do:
--!   * It does not maintain a host allowlist. Policy belongs to the caller
--!     that knows what the fetch is FOR — pkg allowlists repository hosts
--!     because it is about to install executable code; a browser or a
--!     status poller has no business being confined to pkg's list. A
--!     transport that hardcoded one policy would either break the honest
--!     callers or lie to the dangerous one.
--!   * It does not follow redirects. The card does, by itself and without a
--!     word, while the scheme stays the same; a change of scheme (http to
--!     https) comes back as an error, and meta.headers says where to.
--!   * It does not touch the filesystem except through the caller's own
--!     `download` destination path, which the caller must have vetted.

local component = require("component")
local computer  = require("computer")

local internet = {}

local log    = nil
local config = nil

-- ============================================================
-- Bounds
-- ============================================================
-- These are sized for OpenComputers, not for a desktop. A Tier 1 machine
-- has 192 KB of RAM in TOTAL; a response held as a Lua string is real RAM,
-- so "just read it all" is how you OOM a machine from a web page.
local DEFAULT_MAX_BYTES   = 64 * 1024   -- string reads (internet.get)
local HARD_MAX_BYTES      = 512 * 1024  -- ceiling on any configured value
local DEFAULT_TIMEOUT     = 15          -- seconds of no progress
local READ_CHUNK_YIELD    = 8           -- yield to other seats every N chunks

internet.DEFAULT_MAX_BYTES = DEFAULT_MAX_BYTES
internet.DEFAULT_TIMEOUT   = DEFAULT_TIMEOUT

function internet.init(modules)
  modules = modules or {}
  log    = modules.log
  config = modules.config
end

-- ============================================================
-- URL vetting
-- ============================================================
--! Only http/https. An OC internet card's request() will happily be handed
--! whatever string you give it, and a scheme we have not thought about is a
--! surface we have not thought about. Control characters are refused
--! outright: a newline in a URL is how header injection starts.
local ALLOWED_SCHEMES = { http = true, https = true }

--- Validate a URL for use with request(). Returns ok, scheme|err, host.
function internet.parseUrl(url)
  if type(url) ~= "string" or url == "" then return false, "empty URL" end
  if #url > 2048 then return false, "URL too long" end
  if url:find("[%c]") then return false, "URL contains control characters" end
  local scheme, rest = url:match("^(%a[%w+.-]*)://(.+)$")
  if not scheme then return false, "URL must start with http:// or https://" end
  scheme = scheme:lower()
  if not ALLOWED_SCHEMES[scheme] then
    return false, "unsupported scheme '" .. scheme .. "' (http and https only)"
  end
  local hostport = rest:match("^([^/?#]+)") or ""
  if hostport == "" then return false, "URL has no host" end
  -- Strip any userinfo; a "user:pass@host" URL is a phishing shape and the
  -- credentials would be logged by anything that echoes the URL back.
  if hostport:find("@", 1, true) then
    return false, "URL must not contain credentials"
  end
  local host = hostport:match("^([^:]+)") or hostport
  return true, scheme, host:lower()
end

--- The host part of a URL, lower-cased, or nil.
function internet.hostOf(url)
  local ok, _, host = internet.parseUrl(url)
  if not ok then return nil end
  return host
end

-- ============================================================
-- Card detection
-- ============================================================
local function card()
  local addr = component.list("internet")()
  if not addr then return nil end
  local ok, p = pcall(component.proxy, addr)
  if not ok then return nil end
  return p, addr
end

--- Is internet access usable right now? Reports WHY not, because the three
--- reasons an operator hits are genuinely different problems: no card
--- installed, the mod's server config has HTTP off, or an admin here has
--- switched it off in /etc/tos.cfg.
function internet.status()
  local st = {
    present = false, http = false, tcp = false,
    enabled = internet.isEnabled(), addr = nil, reason = nil,
  }
  local p, addr = card()
  if not p then
    st.reason = "no internet card installed"
    return st
  end
  st.present = true
  st.addr = addr and addr:sub(1, 8) or nil
  st.http = (p.isHttpEnabled and select(2, pcall(p.isHttpEnabled))) == true
  st.tcp  = (p.isTcpEnabled  and select(2, pcall(p.isTcpEnabled)))  == true
  if not st.enabled then
    st.reason = "disabled on this machine (config: internet = false)"
  elseif not st.http then
    st.reason = "the server has HTTP disabled for internet cards"
  end
  return st
end

function internet.available()
  local st = internet.status()
  return st.present and st.http and st.enabled
end

--- Machine-wide kill switch. A card is installed by a deliberate physical
--- act, so the default when one is present is ON — requiring both a card
--- and a config toggle is friction without a matching gain. The switch
--- exists for the shared box where the card is wanted for one service and
--- not for everybody.
function internet.isEnabled()
  if not config or not config.get then return true end
  local v = config.get("internet")
  if v == nil then return true end
  return v ~= false and v ~= "false" and v ~= "off" and v ~= 0
end

-- ============================================================
-- Limits
-- ============================================================
local function maxBytesLimit(opts)
  local want = (opts and tonumber(opts.maxBytes))
    or (config and config.get and tonumber(config.get("internetMaxKB") or 0) * 1024)
    or nil
  if not want or want <= 0 then want = DEFAULT_MAX_BYTES end
  if want > HARD_MAX_BYTES then want = HARD_MAX_BYTES end
  return math.floor(want)
end

local function timeoutOf(opts)
  local t = (opts and tonumber(opts.timeout))
    or (config and config.get and tonumber(config.get("internetTimeout") or 0))
  if not t or t <= 0 then t = DEFAULT_TIMEOUT end
  return t
end

local function coopYield()
  local okP, proc = pcall(require, "kernel.process")
  if okP and proc and proc.yieldCooperative then proc.yieldCooperative() end
end

-- ============================================================
-- The request core
-- ============================================================
-- `sink(chunk)` is called with each body chunk and returns true to keep
-- going. Both get() and download() are thin wrappers over this, so the
-- timeout / byte-cap / yield behaviour cannot drift between them.
--
-- Returns ok, err, meta   where meta = { status=, headers=, bytes= }.
local function requestInto(url, sink, opts)
  opts = opts or {}
  local okUrl, schemeOrErr = internet.parseUrl(url)
  if not okUrl then return false, schemeOrErr end

  local st = internet.status()
  if not st.present then return false, "no internet card installed" end
  if not st.enabled then return false, st.reason end
  if not st.http   then return false, st.reason or "HTTP is not available" end

  local p = card()
  if not p or not p.request then return false, "internet card has no HTTP support" end

  local limit   = maxBytesLimit(opts)
  local timeout = timeoutOf(opts)

  local okReq, handle, reason = pcall(p.request, url, opts.body, opts.headers, opts.method)
  if not okReq then return false, "request failed: " .. tostring(handle) end
  if not handle then return false, tostring(reason or "request refused") end

  local meta = { bytes = 0 }
  local closed = false
  local function shut()
    if not closed then closed = true; pcall(function() handle.close() end) end
  end

  -- Response metadata is available only once the card has a reply; OC's
  -- handle exposes response() on newer versions. Absent = not fatal.
  local function grabMeta()
    if meta.status or not handle.response then return end
    local okR, code, msg, headers = pcall(handle.response)
    if okR and code then
      meta.status  = tonumber(code) or code
      meta.message = msg
      meta.headers = headers
    end
  end

  local deadline = computer.uptime() + timeout
  local chunks = 0
  while true do
    local okRead, chunk, readErr = pcall(handle.read)
    if not okRead then
      shut(); return false, "read failed: " .. tostring(chunk)
    end
    grabMeta()
    --! #SEC (pentest, Sep 2026) — a non-2xx reply is not the resource. The
    --! status was recorded and never looked at, so a 404 page, a 500 body or
    --! an unfollowed (cross-scheme) redirect page came back as ok=true: the
    --! repo index "failed to decode", a package file was saved as HTML and
    --! only a declared hash stood between it and the disk.
    if type(meta.status) == "number" and (meta.status < 200 or meta.status > 299) then
      shut()
      return false, "HTTP " .. meta.status .. " " .. tostring(meta.message or ""), meta
    end
    if chunk == nil then
      -- nil = end of stream, or an error carried in the second return.
      shut()
      if readErr then return false, tostring(readErr), meta end
      return true, nil, meta
    end
    if #chunk > 0 then
      meta.bytes = meta.bytes + #chunk
      if meta.bytes > limit then
        shut()
        return false, string.format(
          "response exceeds the %d KB limit (raise it with the maxBytes option " ..
          "or the internetMaxKB config key)", math.floor(limit / 1024)), meta
      end
      if not sink(chunk) then
        shut(); return false, "write failed while saving the response", meta
      end
      deadline = computer.uptime() + timeout   -- progress resets the clock
    else
      -- Empty chunk = "nothing yet"; yield rather than spin. This is the
      -- loop that would otherwise hold the CPU for every seat on the box.
      coopYield()
    end
    chunks = chunks + 1
    if chunks % READ_CHUNK_YIELD == 0 then coopYield() end
    if computer.uptime() > deadline then
      shut()
      return false, "timed out after " .. timeout .. "s with no data", meta
    end
  end
end

--- Fetch a URL into a STRING. For small things — an index, a status page.
--- Bounded by maxBytes (default 64 KB) because the result is RAM.
--- Returns body, err, meta.
function internet.get(url, opts)
  local parts = {}
  local ok, err, meta = requestInto(url, function(chunk)
    parts[#parts + 1] = chunk
    return true
  end, opts)
  if not ok then return nil, err, meta end
  return table.concat(parts), nil, meta
end

--- Fetch a URL straight to a FILE, a chunk at a time.
--
-- This is the one to use for anything that might be big: the body is never
-- held in RAM as a whole, which on a 192 KB machine is the difference
-- between a download and a crash. Writes to `destPath .. ".part"` and
-- renames on success, so a failed or truncated transfer never leaves a
-- half-file that looks complete to the next reader.
--
-- The CALLER is responsible for vetting destPath — this module does not
-- know which paths the caller is allowed to write.
--! #SEC — opts.fs, when given, is the filesystem EVERY write goes through
--! (the .part, the rename, the fallback copy). The sandbox passes the
--! program's session-bound securefs, so a download lands only where that
--! program could write anyway. Kernel callers vet their own paths
--! (pkgremote's staging tree) and keep the raw fs. (test_sandbox_internet_download.lua)
-- Returns ok, err, meta.
function internet.download(url, destPath, opts)
  local fs = (type(opts) == "table" and type(opts.fs) == "table" and opts.fs)
    or (_G._TOS and _G._TOS.fs) or require("kernel.fs")
  if type(destPath) ~= "string" or destPath == "" then
    return false, "no destination path"
  end
  local tmp = destPath .. ".part"
  pcall(fs.remove, tmp)

  -- Buffered append: one fs write per chunk would be brutal on a managed
  -- filesystem, and holding everything is what we are avoiding.
  local buf, bufLen = {}, 0
  local FLUSH_AT = 8 * 1024
  local writeFailed = false
  local function flush()
    if bufLen == 0 then return true end
    local data = table.concat(buf)
    buf, bufLen = {}, 0
    --! #SEC (pentest, Sep 2026) — append or fail. `appendFile(..) or
    --! writeFile(..)` fell through to writeFile whenever an append FAILED
    --! (disk full), truncating the .part to the latest chunk and carrying
    --! on; with no appendFile every flush replaced the last. Either way a
    --! short file was renamed into place as if the whole body had arrived.
    local okW = false
    if fs.appendFile then okW = fs.appendFile(tmp, data) end
    if not okW then writeFailed = true end
    return okW and true or false
  end

  local ok, err, meta = requestInto(url, function(chunk)
    buf[#buf + 1] = chunk
    bufLen = bufLen + #chunk
    if bufLen >= FLUSH_AT then return flush() end
    return true
  end, opts)

  if ok then
    if not flush() then ok, err = false, "write failed" end
  end
  if not ok or writeFailed then
    pcall(fs.remove, tmp)
    return false, err or "write failed", meta
  end
  -- Atomic-ish finish: remove any previous file, then rename the part in.
  pcall(fs.remove, destPath)
  local okMv = fs.rename and fs.rename(tmp, destPath)
  if not okMv then
    -- No rename in this fs layer: fall back to copy-then-drop, still only
    -- after the whole body arrived.
    local data = fs.readFile(tmp)
    if not data or not fs.writeFile(destPath, data) then
      pcall(fs.remove, tmp)
      return false, "could not finalize " .. destPath, meta
    end
    pcall(fs.remove, tmp)
  end
  if log then
    log.info("internet", string.format("Downloaded %d bytes to %s",
      (meta and meta.bytes) or 0, destPath))
  end
  return true, nil, meta
end

--- Raw TCP socket, for the few things that are not HTTP. Returns the OC
--- socket handle untouched — there is no useful bounding to apply to a
--- stream whose protocol we do not know, so this is deliberately thin and
--- the `internet` capability is the whole of the gate.
function internet.socket(address, port)
  local st = internet.status()
  if not st.present then return nil, "no internet card installed" end
  if not st.enabled then return nil, st.reason end
  if not st.tcp then
    return nil, "the server has TCP sockets disabled for internet cards"
  end
  local p = card()
  if not p or not p.connect then return nil, "internet card has no TCP support" end
  local target = tostring(address) .. (port and (":" .. tostring(port)) or "")
  local ok, sock, reason = pcall(p.connect, target)
  if not ok then return nil, tostring(sock) end
  if not sock then return nil, tostring(reason or "connection refused") end
  return sock
end

-- ============================================================
-- Through a proxy: another machine's card (the webproxy add-on)
-- ============================================================
-- web/browser-spec-draft.md §5, on the answers approved 2026-11-07. A
-- machine with no card asks a peer running webproxyd to fetch for it, and
-- reads the pages that peer kept.
--
--! In the KERNEL, not a program, on purpose. A program holding `net` may
--! speak only the packet types sandbox.lua's facade lists, and WEB_RES is
--! not one: a program listening for it would read every page fetched
--! through a proxy by anyone on this machine. Here the request is this
--! caller's alone, matched by proxy address and request id, and what the
--! program gets back is the page it asked for.
--!
--! The proxy is one an admin NAMED (§10 answer 1): a proxy decides what this
--! machine is shown, so whoever answers first must never become it. Nothing
--! here discovers one: `proxies()` lists the peers that answer, and the
--! caller chooses. Fetching takes a TRUSTED proxy. A KNOWN one may be read
--! for the pages it already keeps, and is never asked to fetch: that is what
--! its cache_read_trust setting offers a neighbour (answer 2), and it was out
--! of reach while this side took only TRUSTED proxies, because a TRUSTED
--! peer's unsealed reply is dropped (kernel/net/init.lua) and a proxy cannot
--! seal one to a machine it holds below TRUSTED. Such a page crosses the air
--! in the clear, and its meta says cache_only so the caller can say so.
local PROXY_TIMEOUT  = 15     -- seconds for one reply
--! For the reply to a fetch. The proxy gives a silent host DEFAULT_TIMEOUT and
--! answers then, with the reason or the copy it kept; a client that waited no
--! longer than that had just hung up. (test_internet_proxy.lua)
local PROXY_FETCH_TIMEOUT = DEFAULT_TIMEOUT + 5
local PROXY_RETRIES  = 2      -- per chunk: chunks are idempotent by (key, idx)
local PROXY_MAX_CHUNKS = 192  -- 576 KB at 3 KB a chunk, above HARD_MAX_BYTES
local PROXY_LIST_SECS = 20    -- proxies() stops asking KNOWN peers after this

local _proxyReq = 0

local function proxyNet()
  local okN, net = pcall(require, "kernel.net")
  if not (okN and type(net) == "table" and net.send and net.on) then return nil, "no network" end
  local P = net.getProtocol and net.getProtocol()
  if not (P and P.TYPE and P.TYPE.WEB_REQ) then return nil, "this TOS has no WEB_REQ packet type" end
  local tm = net.getTrust and net.getTrust()
  if not (tm and tm.getLevel and tm.LEVEL) then return nil, "no trust manager" end
  return net, P, tm
end

local function short(a) return tostring(a):sub(1, 8) end

-- One WEB_REQ, its WEB_RES.
local function proxyAsk(net, P, proxy, payload, timeout)
  _proxyReq = _proxyReq + 1
  payload.req_id = _proxyReq
  local got
  local id = net.on(P.TYPE.WEB_RES, function(packet, from)
    if from ~= proxy or got then return end
    local p = type(packet) == "table" and packet.payload
    if type(p) == "table" and p.req_id == payload.req_id then got = p end
  end)
  local okS = net.send(proxy, P.makePacket(P.TYPE.WEB_REQ, payload, { to = proxy }))
  if okS ~= false and net.waitFor then net.waitFor(function() return got ~= nil end, timeout or PROXY_TIMEOUT) end
  pcall(net.off, P.TYPE.WEB_RES, id)
  if okS == false then return nil, "could not send to proxy " .. short(proxy) end
  if not got then return nil, "proxy " .. short(proxy) .. " did not answer" end
  return got
end

local function proxyErr(proxy, err)
  err = tostring(err)
  if err == "denied" then
    return "proxy " .. short(proxy) .. " refused this machine (does it trust this one?)"
  end
  -- §7: name WHOSE allowlist to edit.
  if err:find("^host_not_allowed") then return err .. " (allowlist of proxy " .. short(proxy) .. ")" end
  return err
end

--- Ask for pieces `first` to `last` of a page and put what comes in `parts`.
--- Returns how many bytes came, then why it is no use asking again.
--! Several for one asking. One at a time, each cost the way there and back,
--! and a relay passes on one packet in a quarter of a second, in both
--! directions together: a page of 120 KB took half a minute. A proxy that
--! sends several says `n` in each; before webproxy 1.0.2 it sends the first
--! and is not waited for. (test_internet_proxy.lua)
local PROXY_AT_ONCE = 8
local function proxyPieces(net, P, proxy, key, parts, first, last)
  _proxyReq = _proxyReq + 1
  local req, open, bytes, err = _proxyReq, last - first + 1, 0, nil
  local id = net.on(P.TYPE.WEB_RES, function(packet, from)
    local p = from == proxy and type(packet) == "table" and packet.payload
    if type(p) ~= "table" or p.req_id ~= req then return end
    local idx = tonumber(p.idx) or 0
    if p.err then err, open = proxyErr(proxy, p.err), 0
    elseif idx >= first and idx <= last and not parts[idx] then
      if type(p.data) ~= "string" then err, open = "proxy sent a chunk with no data", 0
      else parts[idx], bytes, open = p.data, bytes + #p.data, p.n and open - 1 or 0 end
    end
  end)
  local okS = net.send(proxy, P.makePacket(P.TYPE.WEB_REQ,
    { op = "chunk", key = key, idx = first, n = last - first + 1, req_id = req }, { to = proxy }))
  while okS ~= false and open > 0 do
    local before = open
    if not net.waitFor(function() return open < before end, PROXY_TIMEOUT) then break end
  end
  pcall(net.off, P.TYPE.WEB_RES, id)
  return bytes, err
end

--- What a proxy reports about itself, or nil and why. This is what tells
--- "no proxy will serve me" from "the proxy is there and said no".
function internet.proxyStatus(proxy, timeout)
  local net, P, tm = proxyNet()
  if not net then return nil, P end
  local r, err = proxyAsk(net, P, proxy, { op = "status" }, timeout)
  if not r then return nil, err end
  if r.err then return nil, proxyErr(proxy, r.err) end
  r.trusted = tm.getLevel(proxy) >= tm.LEVEL.TRUSTED     -- answer 1: only these fetch
  return r
end

--- Peers that answer `status`: the TRUSTED ones, then the KNOWN ones, which
--- are marked cache_only. Lists; never chooses.
function internet.proxies(timeout)
  local net, P, tm = proxyNet()
  if not net then return nil, P end
  local out, peers = {}, tm.listPeers and tm.listPeers() or {}
  local up = require("computer").uptime
  local started = up()
  for _, trusted in ipairs({ true, false }) do
    for _, peer in ipairs(peers) do
      local lv = tonumber(peer.level) or -1
      -- A silent peer costs its whole timeout, and a base can know many.
      if (lv >= tm.LEVEL.TRUSTED) == trusted and lv >= tm.LEVEL.KNOWN
         and (trusted or up() - started < PROXY_LIST_SECS) then
        local st = internet.proxyStatus(peer.address, timeout or 2)
        if st then
          out[#out + 1] = { address = peer.address, hostname = peer.hostname,
            has_card = st.has_card, allow_count = st.allow_count,
            cache_entries = st.cache_entries, public = st.public,
            cache_only = not trusted or nil }
        end
      end
    end
  end
  return out
end

--- Fetch `url` through `proxy`. Returns body, err, meta as get() does;
--- meta adds { proxy, cached, stale, age (seconds), mime, fetch_err }. For a
--- page that moved it is { status, headers = { Location } } beside the error.
--- A fetch the proxy cannot make (no card, rate limit, far host down) is
--- answered from its cache when it has the page, marked stale (§7). A proxy
--- held at KNOWN is read for its cache alone, and meta.cache_only says so.
function internet.viaProxy(proxy, url, opts)
  if type(proxy) ~= "string" or proxy == "" then return nil, "no proxy given" end
  local net, P, tm = proxyNet()
  if not net then return nil, P end
  local level = tm.getLevel(proxy)
  if level < tm.LEVEL.KNOWN then
    return nil, "proxy " .. short(proxy) .. " is not known here (net trust it first)"
  end
  local cacheOnly = level < tm.LEVEL.TRUSTED
  local limit = maxBytesLimit(opts)

  local r, err = proxyAsk(net, P, proxy, { op = cacheOnly and "cache_get" or "fetch", url = url },
    not cacheOnly and PROXY_FETCH_TIMEOUT)
  if cacheOnly then
    if not r then
      -- It may have answered: a machine that TRUSTS this one seals its
      -- replies, and a sealed packet from a KNOWN peer is not opened.
      err = tostring(err) .. " (if it trusts this machine, trust it back)"
    elseif r.err and tostring(r.err):find("^not_cached") then
      return nil, "proxy " .. short(proxy) .. " keeps no copy of that page, and only a TRUSTED "
        .. "proxy is asked to fetch one"
    end
  elseif r and r.err and not tostring(r.err):find("^host_not_allowed")
     and tostring(r.err) ~= "denied" and not tostring(r.err):find("^bad_url")
     and not tostring(r.err):find("^scheme_not_allowed") then
    local c = proxyAsk(net, P, proxy, { op = "cache_get", url = url })
    if c and not c.err then c.stale, c.fetch_err = true, r.err; r = c end
  end
  if not r then return nil, err end
  if r.err then
    local moved = type(r.location) == "string" and tonumber(r.status)
    return nil, proxyErr(proxy, r.err),
      moved and { proxy = proxy, status = moved, headers = { Location = r.location } } or nil
  end

  local size, total = tonumber(r.size) or 0, math.tointeger(tonumber(r.total_chunks)) or 0
  if size > limit then
    return nil, string.format("the page is %d KB, over the %d KB limit", size // 1024, limit // 1024)
  end
  if total < 1 or total > PROXY_MAX_CHUNKS then return nil, "proxy sent a bad chunk count" end
  local parts, have, idx, silent = {}, 0, 1, 0
  while idx <= total do
    if parts[idx] then idx = idx + 1
    else
      local last = idx
      while last < total and last < idx + PROXY_AT_ONCE - 1 and not parts[last + 1] do last = last + 1 end
      local came, cerr = proxyPieces(net, P, proxy, r.key, parts, idx, last)
      if cerr then return nil, cerr end
      have, silent = have + came, came > 0 and 0 or silent + 1
      if have > limit then return nil, "the page grew past the limit while it arrived" end
      if silent > PROXY_RETRIES then
        return nil, "page incomplete at chunk " .. idx .. " of " .. total .. ": proxy "
          .. short(proxy) .. " did not answer"
      end
      coopYield()
    end
  end
  --! webproxy 1.0.1 and before lose 1 KB of every 3 KB they send. Read as the
  --! page, that is a text with holes and no sign of it.
  if have ~= size then
    return nil, string.format("only %d of the page's %d bytes arrived (update webproxy on %s)",
      have, size, short(proxy))
  end
  return table.concat(parts), nil, {
    status = 200, bytes = have, proxy = proxy, cached = r.cached == true,
    stale = r.stale == true, age = tonumber(r.age) or 0, mime = r.mime,
    fetch_err = r.fetch_err, cache_only = cacheOnly or nil,
  }
end

return internet
