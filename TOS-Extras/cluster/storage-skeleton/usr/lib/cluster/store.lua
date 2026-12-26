-- SPDX-License-Identifier: GPL-3.0-or-later
-- Copyright (C) 2026 Discover! Interactive
-- ╔══════════════════════════════════════════════════════════════╗
-- ║  cluster.store — Public storage tier, on-disk key store       ║
-- ╚══════════════════════════════════════════════════════════════╝
-- The Storage Node's core: keys, leases, TTL, eviction and the bytes
-- on disk. Protocol spec §4.5 (operations), §4.6 (namespaces) and §5
-- (TTL / lease semantics) are the contract.
--
-- SEPARATION, deliberate: this module does NOT decide who may write
-- where. Namespace ownership (§4.6) is `cluster.protocol.canWrite`,
-- which the Manager already implements and which the daemon calls
-- before reaching this module. What lives here is the storage concern:
-- is the key well-formed, does it fit, when does it expire, and which
-- key gets thrown out when the disk is full. Duplicating the ACL here
-- would mean two copies of a security rule that must agree.
--
-- Error strings follow TOS-Extras/cluster/error-conventions.md §4:
-- a stable snake_case code, optional human detail after a colon.

local store = {}

-- ── Tunables (§5) ───────────────────────────────────────────────────
local DEFAULT_TTL   = 3600     -- 1 hour
local MAX_LEASE     = 86400    -- 24 h ceiling on any SINGLE lease window
local INDEX_NAME    = ".index"
local MAX_KEY       = 192      -- refuse absurd keys before touching disk
local MAX_SEGMENTS  = 8

-- ── Injected modules ────────────────────────────────────────────────
local fs, computer, serialize, log
local _root, _capacity
local _leaseSeq = 0
local _leaseFn                  -- injectable so tests are deterministic

-- The index: key -> { lease_id, expires_at, size, created, last_access }
-- Authoritative for what exists. The files under _root are the payload;
-- the index is what makes list/expiry/eviction possible without walking
-- a directory tree on every operation, which on an OC machine is the
-- difference between a sweep that fits in a tick and one that does not.
local _index = {}
local _used  = 0
local _dirty = false            -- the index on disk is behind the one above

function store.init(opts)
  opts       = opts or {}
  fs         = opts.fs or require("kernel.fs")
  computer   = opts.computer or require("computer")
  serialize  = opts.serialize or require("kernel.serialize")
  log        = opts.log or { info = function() end, warn = function() end,
                             error = function() end }
  _root      = (opts.root or "/var/cluster-store"):gsub("/+$", "")
  _capacity  = opts.capacity or 0        -- 0 = "ask the filesystem"
  _leaseFn   = opts.leaseFn
  _index, _used, _leaseSeq, _dirty = {}, 0, 0, false
  if fs.makeDirectory then pcall(fs.makeDirectory, _root) end
  -- An index that would not load is still on the disk, and the first write
  -- would replace it: no index, no node.
  local ok, why = store.loadIndex()
  if not ok then
    return false, why .. " (" .. store.indexPath() .. "; to start empty, move that file away)"
  end
  return true
end

local function now() return computer and computer.uptime() or 0 end

-- ============================================================
-- Key validation and path mapping
-- ============================================================

--- Keys map onto real directories so an operator can look at them with
--- `ls`, which is worth a lot when something is wrong. That makes key
--- validation a path-safety problem, so it is strict: every segment is
--- [%w_%-%.]+, ".." never appears as a whole segment, and the key can
--- neither be absolute nor end in a separator.
---
--- Note this is BELOW the namespace rules, not a substitute for them:
--- a key can be perfectly well-formed here and still be refused by
--- cluster.protocol.canWrite. See the header.
function store.validateKey(key)
  if type(key) ~= "string" or key == "" then return nil, "invalid_key: empty" end
  if #key > MAX_KEY then return nil, "invalid_key: too long" end
  if key:sub(1, 1) == "/" then return nil, "invalid_key: absolute" end
  if key:sub(-1) == "/" then return nil, "invalid_key: trailing separator" end
  if key:find("//") then return nil, "invalid_key: empty segment" end
  local segs = {}
  for seg in key:gmatch("[^/]+") do
    if seg == ".." or seg == "." then return nil, "invalid_key: relative segment" end
    if not seg:match("^[%w_%-%.]+$") then
      return nil, "invalid_key: bad character in '" .. seg .. "'"
    end
    segs[#segs + 1] = seg
  end
  if #segs < 2 then return nil, "invalid_key: needs <namespace>/<path>" end
  if #segs > MAX_SEGMENTS then return nil, "invalid_key: too deep" end
  return segs
end

function store.pathFor(key)
  local segs, err = store.validateKey(key)
  if not segs then return nil, err end
  return _root .. "/" .. table.concat(segs, "/")
end

-- ============================================================
-- Index persistence
-- ============================================================

function store.indexPath() return _root .. "/" .. INDEX_NAME end

--! The times in the index are uptime, and uptime starts again at 0 with the
--! machine: saved as they stood, a key with an hour to live was still held
--! three days after a restart. So the index says when it was saved, by that
--! clock and by the real one (kernel.fs.hostTime, when there is one), and
--! loading it moves every time by what has passed since.
local function realTime()
  if not (fs and fs.hostTime) then return nil end
  local ok, t = pcall(fs.hostTime)
  return ok and tonumber(t) or nil
end

local function rebase(saved_at, saved_real)
  local real = realTime()
  -- Off for how long? Unknown without a clock: count none of it, so a key
  -- can only live longer than it should and never shorter.
  local off = (real and saved_real) and math.max(0, real - saved_real) or 0
  if not saved_at then
    -- Written before this was noted. The newest time in it is close enough.
    saved_at = 0
    for _, rec in pairs(_index) do
      saved_at = math.max(saved_at, tonumber(rec.last_access) or 0, tonumber(rec.created) or 0)
    end
  end
  local shift = now() - off - saved_at
  for _, rec in pairs(_index) do
    for _, k in ipairs({ "expires_at", "created", "last_access" }) do
      if tonumber(rec[k]) then rec[k] = rec[k] + shift end
    end
  end
end

function store.saveIndex()
  if not (fs and serialize) then return false, "not_initialized" end
  local blob = serialize.encode({ index = _index, used = _used,
    saved_at = now(), saved_real = realTime() })
  local path, tmp = store.indexPath(), store.indexPath() .. ".tmp"
  -- Atomic: write the temp file, verify, rename over. Truncating the
  -- live index in place and then failing would lose the record of every
  -- key on the disk while the payloads sat there unreferenced.
  local ok, werr
  if fs.writeFile then ok, werr = fs.writeFile(tmp, blob) else
    local h = fs.open(tmp, "w")
    if h then h:write(blob); h:close(); ok = true end
  end
  if not ok then
    if fs.remove then pcall(fs.remove, tmp) end
    return false, "write_failed: index: " .. tostring(werr)
  end
  if fs.exists and fs.exists(path) and fs.remove then pcall(fs.remove, path) end
  if fs.rename then
    local rok, rerr = fs.rename(tmp, path)
    if not rok then return false, "rename_failed: " .. tostring(rerr) end
  end
  return true
end

function store.loadIndex()
  _index, _used = {}, 0
  local path = store.indexPath()
  if not (fs and fs.exists) then return true, "cold_start" end
  -- A cut in the middle of saveIndex can leave only the new copy.
  if fs.rename and not fs.exists(path) and fs.exists(path .. ".tmp") then
    pcall(fs.rename, path .. ".tmp", path)
  end
  if not fs.exists(path) then return true, "cold_start" end
  local blob, rerr
  if fs.readFile then blob, rerr = fs.readFile(path) end
  if not blob then
    log.error("cluster.store", "cannot read " .. path .. ": " .. tostring(rerr))
    return false, "read_failed: index: " .. tostring(rerr)
  end
  if blob == "" then return true, "cold_start" end
  --! Any size: this node wrote it. It stopped at 64 KB once, which is under
  --! 400 keys, and past that the node came back empty with every file still
  --! on its disk, and its next write replaced the index.
  --! (test_cluster_state_size.lua)
  local ok, decoded, derr = pcall(serialize.decode, blob, { maxBytes = #blob })
  if not ok or type(decoded) ~= "table" or type(decoded.index) ~= "table" then
    -- A corrupt index must not delete anything. The payload files are
    -- still on disk; refusing to start with an empty index is better
    -- than silently presenting the node as empty and then overwriting.
    log.error("cluster.store", "index unreadable; refusing to run with an empty one: "
      .. tostring(ok and derr or decoded))
    return false, "decode_failed: index"
  end
  _index = decoded.index
  _used = tonumber(decoded.used) or 0
  rebase(tonumber(decoded.saved_at), tonumber(decoded.saved_real))
  return true, "loaded"
end

-- ============================================================
-- Capacity
-- ============================================================

function store.capacity()
  if _capacity and _capacity > 0 then return _capacity end
  if fs and fs.spaceTotal then return fs.spaceTotal(_root) or 0 end
  return 0
end

function store.used() return _used end
function store.free() return math.max(0, store.capacity() - _used) end

-- ============================================================
-- Leases
-- ============================================================

local function newLeaseId()
  if _leaseFn then return _leaseFn() end
  _leaseSeq = _leaseSeq + 1
  -- Not a security boundary — §4.6 namespaces are. This exists so a
  -- stale RELEASE from a previous holder cannot delete a key that has
  -- since been rewritten by someone else.
  return string.format("%04x%02x", (math.floor(now() * 100) + _leaseSeq) % 0xFFFF,
                       _leaseSeq % 0xFF)
end

local function clampExpiry(base, seconds)
  local want = base + (seconds or DEFAULT_TTL)
  local ceiling = now() + MAX_LEASE
  return want > ceiling and ceiling or want
end

-- ============================================================
-- Eviction (§5.1)
-- ============================================================

--- Reclaim at least `need` bytes. Priority order from §5.1:
---   1. expired keys
---   2. job-<id>/ keys whose job has completed
---   3. least-recently-accessed, oldest first
---
--- Tier 2 is NOT implemented, and deliberately so: a Storage Node has
--- no idea whether a job finished. The signal has to come from the
--- Master, which knows — as a STORE_RELEASE when it finalizes the job.
--- Guessing here (say, by age) would delete live task lists out from
--- under a running job. Recorded rather than quietly skipped.
function store.evict(need)
  local reclaimed = 0
  local t = now()

  -- Tier 1: anything past its expiry, regardless of pressure.
  for key, rec in pairs(_index) do
    if rec.expires_at and rec.expires_at <= t then
      local sz = rec.size or 0
      if store._delete(key) then reclaimed = reclaimed + sz end
    end
  end
  if reclaimed >= (need or 0) then return reclaimed end

  -- Tier 3: LRU. Only run under real pressure — a live lease is only
  -- broken when the disk is genuinely full (§5.1).
  local candidates = {}
  for key, rec in pairs(_index) do
    candidates[#candidates + 1] = { key = key, at = rec.last_access or rec.created or 0 }
  end
  table.sort(candidates, function(a, b)
    if a.at ~= b.at then return a.at < b.at end
    return a.key < b.key                      -- deterministic tie-break
  end)
  for _, c in ipairs(candidates) do
    if reclaimed >= (need or 0) then break end
    local sz = (_index[c.key] or {}).size or 0
    if store._delete(c.key) then reclaimed = reclaimed + sz end
  end
  return reclaimed
end

--- Delete without lease checks. Internal: every caller has already
--- decided the key should go.
function store._delete(key)
  local rec = _index[key]
  if not rec then return false end
  local path = store.pathFor(key)
  if path and fs.exists and fs.exists(path) then pcall(fs.remove, path) end
  _used = math.max(0, _used - (rec.size or 0))
  _index[key] = nil
  return true
end

--- The periodic sweep (§5: every 60 s, best-effort).
function store.sweep()
  local t, n = now(), 0
  for key, rec in pairs(_index) do
    if rec.expires_at and rec.expires_at <= t then
      if store._delete(key) then n = n + 1 end
    end
  end
  if n > 0 or _dirty then _dirty = not store.saveIndex() end
  return n
end

-- ============================================================
-- Operations (§4.5)
-- ============================================================

-- ── Versions (storage-spec §10, answer 2) ─────────────────────────
-- A key written to a POOL's shared/ namespace goes to every member and
-- stands once a majority have it, so two members can briefly hold
-- different copies. Each such write carries { n = counter, writer = addr }
-- and the higher pair wins: last-writer-wins, which is right for the
-- configuration-sized data shared/ holds and wrong for anything that must
-- merge. Without this a repair sweep, or a member coming back with its
-- old copy, could put an older value over a newer one.
--! math.tointeger, not math.type: a counter that crossed the wire may
--! come back as 3.0 from a decoder, and 3.0 is the same version as 3.
local function validVersion(v)
  if type(v) ~= "table" then return nil end
  local n = math.tointeger(v.n)
  if not n or n < 1 or type(v.writer) ~= "string" or v.writer == "" then return nil end
  return { n = n, writer = v.writer }
end

--- Compare two versions: 1 if a is newer, -1 if older, 0 if the same.
function store.compareVersions(a, b)
  if not b then return a and 1 or 0 end
  if not a then return -1 end
  if a.n ~= b.n then return a.n > b.n and 1 or -1 end
  if a.writer == b.writer then return 0 end
  return a.writer > b.writer and 1 or -1
end

--- The version a key was written with, or nil (unversioned, or absent).
function store.versionOf(key)
  local rec = _index[key]
  return rec and rec.version or nil
end

--- STORE_PUT. Returns { lease_id, expires_at, size } | nil, err
--- opts.version: see Versions above. An older version is refused with
--- `stale_version`; the SAME version is a repeat (a repair resent after a
--- lost ACK) and is acknowledged without rewriting anything.
function store.put(key, data, opts)
  opts = opts or {}
  local path, err = store.pathFor(key)
  if not path then return nil, err end
  if type(data) ~= "string" then return nil, "invalid_data: not a string" end
  local version
  if opts.version ~= nil then
    version = validVersion(opts.version)
    if not version then
      return nil, "invalid_version: needs an integer n >= 1 and a writer"
    end
  end

  local existing = _index[key]
  if existing and version and existing.version then
    local cmp = store.compareVersions(version, existing.version)
    if cmp < 0 then
      return nil, string.format("stale_version: have %d from %s",
        existing.version.n, tostring(existing.version.writer):sub(1, 8))
    elseif cmp == 0 then
      return {
        key = key, lease_id = existing.lease_id, expires_at = existing.expires_at,
        size_bytes = existing.size, version = existing.version, unchanged = true,
      }
    end
  end
  if existing and opts.overwrite == false then
    return nil, "exists: " .. key
  end

  local size = #data
  local delta = size - ((existing and existing.size) or 0)
  if delta > store.free() then
    -- Try to make room before refusing. Expired keys go first, so a
    -- node that is merely holding stale data recovers on its own.
    store.evict(delta - store.free())
    -- The oldest key thrown out may have been this one's own old copy.
    if existing and not _index[key] then existing, delta = nil, size end
    if delta > store.free() then
      return nil, "out_of_space: need " .. delta .. ", free " .. store.free()
    end
  end

  local dir = path:match("(.+)/[^/]+$")
  if dir and fs.makeDirectory then pcall(fs.makeDirectory, dir) end

  -- Write via temp+rename so a failure mid-write cannot leave a
  -- half-written payload indexed as complete.
  local tmp = path .. ".tmp"
  local wok, werr
  if fs.writeFile then wok, werr = fs.writeFile(tmp, data) else
    local h = fs.open(tmp, "w")
    if h then h:write(data); h:close(); wok = true end
  end
  if not wok then
    if fs.remove then pcall(fs.remove, tmp) end
    return nil, "write_failed: " .. key .. ": " .. tostring(werr)
  end
  if fs.exists and fs.exists(path) and fs.remove then pcall(fs.remove, path) end
  if fs.rename then
    local rok, rerr = fs.rename(tmp, path)
    if not rok then return nil, "rename_failed: " .. tostring(rerr) end
  end

  local t = now()
  local lease = (existing and opts.keep_lease) and existing.lease_id or newLeaseId()
  _index[key] = {
    lease_id    = lease,
    expires_at  = clampExpiry(t, opts.ttl and opts.ttl > 0 and opts.ttl or DEFAULT_TTL),
    size        = size,
    created     = (existing and existing.created) or t,
    last_access = t,
    version     = version,
  }
  _used = _used + delta
  -- Without a record a key is gone at the next restart and its file is never
  -- found again, so this write did not happen. (An overwrite's old copy is
  -- already replaced; the sweep tries the index again.)
  local sok, serr = store.saveIndex()
  if not sok then
    _dirty = true
    if not existing then store._delete(key) end
    return nil, serr
  end
  return {
    key = key, lease_id = lease,
    expires_at = _index[key].expires_at, size_bytes = size,
    version = _index[key].version,
  }
end

--- Read. Used by the PUB read path (§3.2) and by STORE_LIST's siblings.
--- §5: a key past expiry but not yet swept MAY still return data, and
--- that is explicitly benign — readers handle "not found" on retry
--- anyway. We honour that rather than adding a check the spec says is
--- unnecessary, but we do NOT refresh last_access for an expired key,
--- so reading it cannot keep it alive past its lease.
function store.get(key)
  local path, err = store.pathFor(key)
  if not path then return nil, err end
  local rec = _index[key]
  if not rec then return nil, "no_such_key" end
  if not (fs.exists and fs.exists(path)) then
    -- Index says yes, disk says no. Trust the disk and repair.
    _index[key] = nil
    _used = math.max(0, _used - (rec.size or 0))
    return nil, "no_such_key"
  end
  if not rec.expires_at or rec.expires_at > now() then
    rec.last_access = now()
  end
  local data = fs.readFile and fs.readFile(path)
  if data == nil then return nil, "read_failed: " .. key end
  return data
end

function store.exists(key) return _index[key] ~= nil end

--- STORE_LIST / PUB LIST. Prefix match on the key, not the filesystem.
function store.list(prefix, limit)
  prefix = prefix or ""
  local out = {}
  for key, rec in pairs(_index) do
    if key:sub(1, #prefix) == prefix then
      out[#out + 1] = { key = key, size = rec.size, expires_at = rec.expires_at,
                        version = rec.version }
    end
  end
  table.sort(out, function(a, b) return a.key < b.key end)
  if limit and #out > limit then
    local trimmed = {}
    for i = 1, limit do trimmed[i] = out[i] end
    return trimmed, true
  end
  return out, false
end

--- STORE_LEASE_EXTEND. §5: unlimited extensions, each clamped to 24 h
--- from NOW — the cap is on a single window, not on total lifetime.
function store.extend(key, lease_id, seconds)
  local rec = _index[key]
  if not rec then return nil, "no_such_key" end
  if rec.lease_id ~= lease_id then return nil, "lease_mismatch" end
  rec.expires_at = clampExpiry(now(), seconds or DEFAULT_TTL)
  rec.last_access = now()
  store.saveIndex()
  return { key = key, expires_at = rec.expires_at }
end

--- STORE_RELEASE. The lease_id must match: it is what stops a stale
--- release from a previous holder deleting a key someone else has
--- since rewritten.
function store.release(key, lease_id)
  local rec = _index[key]
  if not rec then return nil, "no_such_key" end
  if rec.lease_id ~= lease_id then return nil, "lease_mismatch" end
  store._delete(key)
  store.saveIndex()
  return { key = key, released = true }
end

-- ── A whole job at once ─────────────────────────────────────────────
-- What is too big for one packet is kept in parts, a key each, so one job
-- can own a hundred keys. Its Master names them by what they begin with, and
-- needs no lease: job-<id>/ is the Master's to write anyway (§4.6).

local function each(prefix, fn)
  local keys = {}
  for key in pairs(_index) do
    if key:sub(1, #prefix) == prefix then keys[#keys + 1] = key end
  end
  for _, key in ipairs(keys) do fn(key, _index[key]) end
  if #keys > 0 then _dirty = not store.saveIndex() end
  return #keys
end

--- Delete every key that begins with `prefix`. Returns how many.
function store.releasePrefix(prefix) return each(prefix, store._delete) end

--- Keep every key that begins with `prefix` for `seconds` from now.
function store.extendPrefix(prefix, seconds)
  local till = clampExpiry(now(), seconds or DEFAULT_TTL)
  return each(prefix, function(_, rec)
    rec.expires_at = math.max(rec.expires_at or 0, till)
  end)
end

function store.stats()
  local n = 0
  for _ in pairs(_index) do n = n + 1 end
  return {
    keys = n, used_bytes = _used,
    capacity_bytes = store.capacity(), free_bytes = store.free(),
    root = _root,
  }
end

store._internal = {
  DEFAULT_TTL = DEFAULT_TTL,
  MAX_LEASE   = MAX_LEASE,
  MAX_KEY     = MAX_KEY,
  index       = function() return _index end,
  setUsed     = function(v) _used = v end,
}

return store
