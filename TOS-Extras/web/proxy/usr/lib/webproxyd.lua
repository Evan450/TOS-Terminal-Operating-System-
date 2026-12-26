-- SPDX-License-Identifier: GPL-3.0-or-later
-- Copyright (C) 2026 Discover! Interactive
-- ╔══════════════════════════════════════════════════════════════╗
-- ║  webproxyd — fetch pages for peers, and keep what it fetched  ║
-- ╚══════════════════════════════════════════════════════════════╝
-- web/browser-spec-draft.md §3-§5, on the answers the operator approved
-- 2026-11-07 (§10). A machine with an internet card fetches for TRUSTED
-- peers, from ITS OWN allowlist, and serves what it fetched to peers at
-- the trust level its operator chose.
--
-- A FETCH REQUEST IS A REQUEST, NEVER AN INSTRUCTION (§1). The URL is
-- parsed and re-rendered (webproxy.url), its host is matched against this
-- machine's allow_hosts, and a host that is not on it is refused: not
-- asked about, not widened.
--
-- One handler for every op (§5). The trust check, verifyPeer, the rate
-- limit and the vague denial live in `handle` once, so an op added later
-- cannot skip them.
--
--   op        who may ask                      what it does
--   status    cache_read_trust and up          card, allowlist size, cache, public flag
--   fetch     TRUSTED, challenge-verified      fetch (or a fresh cached copy), rate-limited
--   chunk     cache_read_trust and up          bytes of a cached page, by index
--   cache_get cache_read_trust and up          a cached page's metadata; never fetches
--   cache_list cache_read_trust and up         cached keys
--
-- WHAT THE CARD DOES ON ITS OWN, written down because §3.1 rule 4 cannot be
-- kept for it: OpenComputers' card makes its request with Java's
-- HttpURLConnection and never turns redirect-following off (its classes
-- name no setInstanceFollowRedirects; Ocelot's jar, checked 2026-11-07),
-- so a redirect to the SAME scheme is followed inside the card, to any
-- host, and the reply says nothing about it. A redirect that changes
-- scheme comes back as a 3xx, and that is not followed: the reader is told
-- where the page is, and has to ask for it, past the allowlist. So the
-- allowlist binds the first hop: allow only hosts whose redirects you
-- accept.
--
-- NOT A CAPABILITY GRANT (§10 answer 3, departed from on purpose): rc loads
-- a service's own library with the service's authority (cluster-storaged's
-- shim says so), so an `internet.proxy` capability would gate nothing
-- here. What the answer was for is kept: the asker and the payer are told
-- apart by this daemon's own byte cap (max_page, not the browser's), its
-- per-peer rate limit, and a log line naming the peer behind every fetch.

local webproxyd = {}

local computer = require("computer")

local function firstRequire(...)
  for i = 1, select("#", ...) do
    local ok, mod = pcall(require, (select(i, ...)))
    if ok and mod then return mod end
  end
end

local LOG_TAG = "webproxy"
local CHUNK = 3072      -- page bytes per WEB_RES: %q escaping and sealing
                        -- both grow it, and one modem message is 8 KB
local MOST_CHUNKS = 8   -- for one asking: a relay has room for 20 packets
local STATUS_PATH = "/var/webproxy.status"
local CFG_PATH = "/etc/webproxy.cfg"

local DEFAULTS = {
  allow_hosts      = {},        -- exact host or *.suffix; empty serves nothing
  max_page         = 262144,    -- 256 K, checked while reading, before it is kept
  max_per_min      = 6,         -- fetches per peer per minute: protects the FAR host
  cache_ttl        = 86400,     -- seconds a fetched page is served as fresh
  cache_max        = 524288,    -- bytes of disk the cache may hold
  cache_read_trust = "known",   -- "trusted" | "known" | "unknown"
  allow_schemes    = { "http", "https" },
}
webproxyd.DEFAULTS = DEFAULTS

local fs, serialize, log, net, protocol, trust, internet, url, cache
local _cfg, _handlerId, _running = nil, nil, false
local _rate = {}                -- peer -> { uptime, ... } of recent fetches

-- ============================================================
-- Config (serialized DATA, never load()'d as code)
-- ============================================================

function webproxyd.loadConfig(path)
  local cfg = {}
  for k, v in pairs(DEFAULTS) do cfg[k] = v end
  path = path or CFG_PATH
  if fs and fs.exists and fs.exists(path) then
    local blob = fs.readFile(path)
    local ok, parsed = pcall(serialize.decode, blob or "", { maxBytes = 8192 })
    if ok and type(parsed) == "table" then
      for k, v in pairs(parsed) do cfg[k] = v end
    else
      log.error(LOG_TAG, "webproxy.cfg does not load; serving nothing until it does")
      cfg.allow_hosts = {}
      cfg.cache_read_trust = "trusted"
    end
  end
  if cfg.cache_read_trust ~= "unknown" and cfg.cache_read_trust ~= "known" then
    cfg.cache_read_trust = "trusted"
  end
  _cfg = cfg
  return cfg
end

function webproxyd.config() return _cfg end

local function schemeSet()
  local s = {}
  for _, v in ipairs(_cfg.allow_schemes or {}) do s[tostring(v):lower()] = true end
  return s
end

-- ============================================================
-- Trust
-- ============================================================

local function levelOf(addr)
  local ok, lv = pcall(trust.getLevel, addr)
  return ok and tonumber(lv) or -1
end

local function cacheFloor()
  local L = trust.LEVEL
  if _cfg.cache_read_trust == "unknown" then return L.UNKNOWN end
  if _cfg.cache_read_trust == "known" then return L.KNOWN end
  return L.TRUSTED
end

-- ============================================================
-- Replies
-- ============================================================

local function reply(to, payload)
  local ok, sent, why = pcall(net.send, to,
    protocol.makePacket(protocol.TYPE.WEB_RES, payload, { to = to }))
  if ok and sent ~= false then return true end
  return false, tostring(ok and why or sent)
end

--! The wire denial says "denied" and nothing else, whatever the reason
--! (netfs's rule, §6 of the storage spec): a peer must not be able to map
--! which machines trust it, or which challenges it fails, from the reply.
--! The reason goes to this machine's log, where its operator can read it.
local function deny(to, reqId, why)
  log.warn(LOG_TAG, string.format("refused %s: %s", tostring(to):sub(1, 8), why))
  reply(to, { req_id = reqId, err = "denied" })
end

-- A header by its name, in any case. The card gives each as a list.
local function header(meta, name)
  for k, v in pairs(type(meta) == "table" and type(meta.headers) == "table" and meta.headers or {}) do
    if tostring(k):lower() == name then
      if type(v) == "table" then v = v[1] end
      return type(v) == "string" and v or nil
    end
  end
end

local function pageMeta(key, rec, age)
  return {
    key = key, size = rec.size, mime = rec.mime,
    total_chunks = math.max(1, math.ceil((rec.size or 0) / CHUNK)),
    age = math.floor(age or 0), stale = (age or 0) > (tonumber(_cfg.cache_ttl) or 0),
  }
end

local function writeStatus()
  if not (fs and fs.writeFile) then return end
  local st = webproxyd.status()
  pcall(fs.writeFile, STATUS_PATH, serialize.encode(st))
end

function webproxyd.status()
  local c = cache and cache.stats() or { entries = 0, used = 0, max = 0 }
  local card = internet and internet.available and internet.available() or false
  return {
    running = _running, has_card = card == true,
    allow_count = #(_cfg and _cfg.allow_hosts or {}),
    cache_entries = c.entries, cache_used = c.used, cache_max = c.max,
    cache_read_trust = _cfg and _cfg.cache_read_trust,
    public = _cfg and _cfg.cache_read_trust == "unknown" or false,
  }
end

-- ============================================================
-- The rate limit (§3.3: it protects the far host, not us)
-- ============================================================

local function rateOk(peer)
  local now, list, kept = computer.uptime(), _rate[peer] or {}, {}
  for _, t in ipairs(list) do if now - t < 60 then kept[#kept + 1] = t end end
  if #kept >= (tonumber(_cfg.max_per_min) or 6) then _rate[peer] = kept; return false end
  kept[#kept + 1] = now
  _rate[peer] = kept
  return true
end

-- ============================================================
-- Ops
-- ============================================================

local OPS = {}

function OPS.status(p, from)
  local st = webproxyd.status()
  reply(from, { req_id = p.req_id, op = "status", has_card = st.has_card,
    allow_count = st.allow_count, cache_entries = st.cache_entries, public = st.public })
end

function OPS.fetch(p, from)
  local u, uerr = url.canonical(p.url, schemeSet())
  if not u then return reply(from, { req_id = p.req_id, err = uerr }) end
  if not url.allowed(u.host, _cfg.allow_hosts) then
    return reply(from, { req_id = p.req_id, err = "host_not_allowed: " .. u.host })
  end
  local rec, age = cache.lookup(u.key)
  if rec and age <= (tonumber(_cfg.cache_ttl) or 0) then
    local m = pageMeta(u.key, rec, age); m.req_id = p.req_id; m.cached = true
    return reply(from, m)
  end
  if not rateOk(from) then
    return reply(from, { req_id = p.req_id,
      err = "rate_limited: " .. tostring(_cfg.max_per_min) .. " fetches a minute" })
  end
  log.info(LOG_TAG, string.format("fetch %s for %s", u.key, tostring(from):sub(1, 8)))

  local tmp = "/var/webcache/.fetch-" .. tostring(math.floor(computer.uptime() * 1000))
  local ok, err, meta = false, "no internet card", nil
  if internet and internet.download then
    ok, err, meta = internet.download(u.key, tmp, { maxBytes = tonumber(_cfg.max_page) })
  end
  if not ok then
    pcall(fs.remove, tmp); pcall(fs.remove, tmp .. ".part")
    -- §7: the fetch failed but the cache has it -- the offline-reading
    -- case, served and marked stale rather than refused.
    if rec then
      local m = pageMeta(u.key, rec, age); m.req_id = p.req_id
      m.cached, m.stale, m.fetch_err = true, true, tostring(err)
      return reply(from, m)
    end
    local to = header(meta, "location")
    return reply(from, { req_id = p.req_id, err = "fetch_failed: " .. tostring(err),
      status = to and meta.status, location = to and #to <= 2048 and to or nil })
  end
  local kept, kerr = cache.adopt(u.key, tmp, { host = u.host, mime = header(meta, "content-type") })
  if not kept then return reply(from, { req_id = p.req_id, err = kerr }) end
  writeStatus()
  local m = pageMeta(u.key, kept, 0); m.req_id = p.req_id; m.cached = false
  return reply(from, m)
end

function OPS.cache_get(p, from)
  local u, uerr = url.canonical(p.url, schemeSet())
  if not u then return reply(from, { req_id = p.req_id, err = uerr }) end
  local rec, age = cache.lookup(u.key)
  if not rec then return reply(from, { req_id = p.req_id, err = "not_cached: " .. u.key }) end
  local m = pageMeta(u.key, rec, age); m.req_id = p.req_id; m.cached = true
  return reply(from, m)
end

local function sendChunk(p, from, idx)
  if type(p.key) ~= "string" or not idx or idx < 1 then
    return reply(from, { req_id = p.req_id, err = "bad_request: key and idx" })
  end
  local rec = cache.lookup(p.key)
  if not rec then return reply(from, { req_id = p.req_id, key = p.key, idx = idx,
    err = "not_cached: " .. p.key }) end
  local data, rerr = cache.read(p.key, (idx - 1) * CHUNK, CHUNK)
  if not data then
    log.error(LOG_TAG, "cannot read " .. p.key .. ": " .. tostring(rerr))
    return reply(from, { req_id = p.req_id, key = p.key, idx = idx,
      err = "read_failed: " .. tostring(rerr) })
  end
  local eof = idx * CHUNK >= (rec.size or 0)
  local ok, why = reply(from, { req_id = p.req_id, key = p.key, idx = idx, data = data,
    n = p.n, eof = eof })
  if not ok and why:lower():find("too large", 1, true) then
    -- Something that is mostly quotes or raw bytes doubles on the way out.
    -- Say so: the reader would ask twice more and then call it a timeout.
    reply(from, { req_id = p.req_id, key = p.key, idx = idx,
      err = "too_big_to_send: this part of the page does not fit one packet" })
    return
  end
  return not eof
end

--- Piece `idx`, or `n` of them from there on, an answer each. Each says `n`
--- again: an older proxy does not, and sends one.
function OPS.chunk(p, from)
  local idx = math.tointeger(tonumber(p.idx))
  p.n = math.tointeger(tonumber(p.n))
  for i = 0, math.min(p.n or 1, MOST_CHUNKS) - 1 do
    if not sendChunk(p, from, idx and idx + i) then return end
  end
end

function OPS.cache_list(p, from)
  local rows, truncated = cache.list(type(p.prefix) == "string" and p.prefix or "", p.limit)
  reply(from, { req_id = p.req_id, entries = rows, truncated = truncated })
end

-- Runs fn(true) once `addr` has proved who it is, or fn(false). Without
-- waiting, where TOS can: this is kernel context, and a wait stops every
-- program on the machine until the other end answers.
local function proven(addr, fn)
  if net.whenVerified then return net.whenVerified(addr, fn) end
  local ok, yes = pcall(net.verifyPeer, addr)
  return fn(ok and yes)
end

local function run(p, from)
  local ok, err = pcall(OPS[p.op], p, from)
  if not ok then
    log.error(LOG_TAG, p.op .. " failed: " .. tostring(err))
    reply(from, { req_id = p.req_id, err = "proxy_error" })
  end
end

--- The one gate (§5). Exposed for tests; kernel.net calls it as the
--- WEB_REQ listener.
function webproxyd.handle(packet, from)
  if not _running then return end
  local p = type(packet) == "table" and packet.payload
  if type(p) ~= "table" or type(p.op) ~= "string" or not OPS[p.op] then return end
  local level = levelOf(from)
  if level < trust.LEVEL.UNKNOWN then return end          -- BLOCKED: nothing at all

  if p.op == "fetch" then
    -- §2: a fetch spends this machine's card and its name with the far
    -- host, so it is TRUSTED and challenge-verified, whatever the cache
    -- setting says.
    if level < trust.LEVEL.TRUSTED then return deny(from, p.req_id, "fetch below TRUSTED") end
    return proven(from, function(verified)
      if not _running then return end
      if not verified then return deny(from, p.req_id, "failed verifyPeer") end
      run(p, from)
    end)
  elseif level < cacheFloor() then
    return deny(from, p.req_id, p.op .. " below cache_read_trust=" .. _cfg.cache_read_trust)
  end
  run(p, from)
end

-- ============================================================
-- Lifecycle
-- ============================================================

function webproxyd.start(opts)
  opts = opts or {}
  if _running then return true end
  fs        = opts.fs or firstRequire("kernel.fs", "filesystem")
  serialize = opts.serialize or require("kernel.serialize")
  log       = opts.log or firstRequire("kernel.log")
    or { info = function() end, warn = function() end, error = function() end }
  net       = opts.net or firstRequire("kernel.net")
  internet  = opts.internet or firstRequire("kernel.internet")
  url       = opts.url or require("webproxy.url")
  cache     = opts.cache or require("webproxy.cache")
  if not net then return false, "no_network" end
  protocol  = opts.protocol or (net.getProtocol and net.getProtocol())
  trust     = opts.trust or (net.getTrust and net.getTrust())
  --! An older TOS has no WEB_REQ type, and kernel.net drops a type it does
  --! not know before any listener sees it: the proxy would start, look
  --! healthy and never hear a request. Say so instead.
  if not (protocol and protocol.TYPE and protocol.TYPE.WEB_REQ) then
    return false, "this TOS has no WEB_REQ packet type; update TOS first"
  end
  if not (trust and trust.getLevel and trust.LEVEL) then return false, "no_trust_manager" end

  webproxyd.loadConfig(opts.config_path)
  cache.init({ fs = fs, serialize = serialize, computer = computer, log = log,
               root = opts.cache_root or "/var/webcache", max_bytes = _cfg.cache_max })
  _rate = {}
  _handlerId = net.on(protocol.TYPE.WEB_REQ, webproxyd.handle)
  _running = true
  if #(_cfg.allow_hosts or {}) == 0 then
    log.warn(LOG_TAG, "allow_hosts is empty: no fetch will be served (edit /etc/webproxy.cfg)")
  end
  if _cfg.cache_read_trust == "unknown" then
    log.warn(LOG_TAG, "PUBLIC CACHE: every page this proxy fetched is served to anyone in range")
  end
  if not (internet and internet.available and internet.available()) then
    log.warn(LOG_TAG, "no internet card: serving the cache only")
  end
  writeStatus()
  log.info(LOG_TAG, string.format("up: %d allowed host(s), cache read at %s",
    #(_cfg.allow_hosts or {}), _cfg.cache_read_trust))
  return true
end

function webproxyd.stop()
  if _handlerId ~= nil and net and net.off then pcall(net.off, protocol.TYPE.WEB_REQ, _handlerId) end
  _handlerId, _running = nil, false
  writeStatus()
  return true
end

function webproxyd.isRunning() return _running end

webproxyd._internal = { CHUNK = CHUNK, rate = function() return _rate end }

return webproxyd
