-- SPDX-License-Identifier: GPL-3.0-or-later
-- Copyright (C) 2026 Discover! Interactive
-- ╔══════════════════════════════════════════════════════════════╗
-- ║  webproxy.cache — the pages this proxy fetched                ║
-- ╚══════════════════════════════════════════════════════════════╝
-- browser-spec-draft.md §4. The standalone back end: a directory on the
-- proxy, an index, eviction when it is full. Shaped as one surface
-- (adopt / lookup / open / list / stats) so a cluster.store back end can
-- replace it (§4.2) without webproxyd changing.
--
-- ONLY THE FETCHER WRITES (§4.3). There is no put-these-bytes call: a page
-- enters the cache only by `adopt`, which takes a file webproxyd itself
-- downloaded. A peer can never hand the proxy a page to keep, because
-- that would let any peer put a chosen document at a chosen URL in a store
-- every other machine reads, served with the proxy's credibility.
--
-- AGE IS REAL TIME, measured the way users.lua measures it: within one
-- boot by computer.uptime() (real seconds), across a reboot by the world
-- clock os.time(), which on OpenComputers runs 72 game seconds to the real
-- one and so is divided by 72. Time the world was not running is not
-- counted; that can make a page look younger than it is, never older.

local cache = {}

local INDEX = ".index"
local WORLD_PER_REAL = 72

local fs, serialize, computer, log
local _root, _max, _index, _used, _seq, _bootFn

local function quietLog() return { info = function() end, warn = function() end, error = function() end } end

function cache.init(opts)
  opts = opts or {}
  fs, serialize, computer = opts.fs, opts.serialize, opts.computer
  log = opts.log or quietLog()
  _root = (opts.root or "/var/webcache"):gsub("/+$", "")
  _max = tonumber(opts.max_bytes) or 524288
  _bootFn = opts.bootNumber or function()
    return (_G._TOS and tonumber(_G._TOS.bootCount)) or 0
  end
  _index, _used, _seq = {}, 0, 0
  if fs.makeDirectory then pcall(fs.makeDirectory, _root) end
  local path = _root .. "/" .. INDEX
  -- A cut in the middle of save() can leave only the new copy.
  if not fs.exists(path) and fs.exists(path .. ".tmp") then pcall(fs.rename, path .. ".tmp", path) end
  local blob = fs.exists(path) and fs.readFile(path)
  if blob and blob ~= "" then
    --! No size limit: this machine wrote the file, and it writes it at any
    --! size. Read up to 64 KB only, about 400 small pages were the end of
    --! the cache: it came back empty at the next start.
    local ok, t = pcall(serialize.decode, blob, { maxBytes = #blob })
    if ok and type(t) == "table" and type(t.index) == "table" then
      _index, _seq = t.index, tonumber(t.seq) or 0
      for key, rec in pairs(_index) do
        if fs.exists(_root .. "/" .. tostring(rec.id)) then _used = _used + (rec.size or 0)
        else _index[key] = nil end                 -- the file is gone: so is the entry
      end
    else
      log.warn("webproxy", "cache index unreadable; starting empty")
    end
  end
  -- A page no entry points at can never be served again. Left alone it takes
  -- disk that is not counted, under a name the next page will want.
  if fs.list then
    local known = {}
    for _, rec in pairs(_index) do known[rec.id] = true end
    for _, name in ipairs(fs.list(_root) or {}) do
      if name:match("^p%d+$") and not known[name] then pcall(fs.remove, _root .. "/" .. name) end
    end
  end
  return true
end

local function save()
  local path = _root .. "/" .. INDEX
  local ok = fs.writeFile(path .. ".tmp", serialize.encode({ index = _index, seq = _seq }))
  if not ok then pcall(fs.remove, path .. ".tmp"); return false end
  if fs.exists(path) then pcall(fs.remove, path) end
  return fs.rename(path .. ".tmp", path)
end

function cache.stamp()
  return { world = os.time and os.time() or 0, boot = _bootFn(),
           up = computer and computer.uptime() or 0 }
end

--- Seconds since a stamp, in real time (see the header).
function cache.age(stamp)
  if type(stamp) ~= "table" then return math.huge end
  local now = cache.stamp()
  if stamp.boot == now.boot and tonumber(stamp.up) then
    return math.max(0, now.up - stamp.up)
  end
  return math.max(0, ((now.world or 0) - (stamp.world or 0)) / WORLD_PER_REAL)
end

--- Take a page out, on the disk and here. The index on the disk is the
--- caller's to save: once, however many pages go. Cut before that, it names
--- files that are gone, and init drops those.
local function forget(key)
  local rec = _index[key]
  if not rec then return false end
  pcall(fs.remove, _root .. "/" .. rec.id)
  _used = math.max(0, _used - (rec.size or 0))
  _index[key] = nil
  return true
end

local function evictFor(need)
  if need > _max then return false end
  while _used + need > _max do
    --! Oldest first, and on a tie (two pages kept in the same second) the
    --! one kept first: `pairs` order is not an order, and choosing by it
    --! threw out a different page from one run to the next.
    local oldest, oldKey, oldId
    for key, rec in pairs(_index) do
      local a = cache.age(rec.stamp)
      if not oldest or a > oldest or (a == oldest and tostring(rec.id) < oldId) then
        oldest, oldKey, oldId = a, key, tostring(rec.id)
      end
    end
    if not oldKey then return false end
    forget(oldKey)
  end
  return true
end

--- Take a file webproxyd downloaded into the cache under `key`.
--- `meta` = { host, mime }. The file is moved, not copied.
function cache.adopt(key, tmpPath, meta)
  local size = fs.size and fs.size(tmpPath) or #(fs.readFile(tmpPath) or "")
  local old = forget(key)
  if not evictFor(size) then
    pcall(fs.remove, tmpPath)
    if old then save() end
    return nil, "too_big_for_cache: " .. size .. " bytes, cache holds " .. _max
  end
  _seq = _seq + 1
  local id = string.format("p%05d", _seq)
  local okR = fs.rename(tmpPath, _root .. "/" .. id)
  if not okR then pcall(fs.remove, tmpPath); save(); return nil, "write_failed: cache" end
  _index[key] = { id = id, size = size, host = meta and meta.host,
                  mime = meta and meta.mime, stamp = cache.stamp() }
  _used = _used + size
  save()
  return _index[key]
end

function cache.lookup(key)
  local rec = _index[key]
  if not rec then return nil end
  local path = _root .. "/" .. rec.id
  -- A file that is gone, or not the length it was kept at, is not the page:
  -- without an entry the next request fetches it again.
  if not fs.exists(path) or (fs.size and fs.size(path) ~= rec.size) then
    cache.drop(key)
    return nil
  end
  return rec, cache.age(rec.stamp)
end

--- Bytes [offset+1, offset+n] of a cached page (fewer only at its end), or
--- nil and why.
--! A disk hands over at most 2048 bytes per read, whatever it is asked for,
--! and a piece is 3072: read once, every piece came out 1 KB short and the
--! page arrived with holes in it, and nothing said so.
function cache.read(key, offset, n)
  local rec = _index[key]
  if not rec then return nil, "not_cached" end
  local h, oerr = fs.open(_root .. "/" .. rec.id, "r")
  if not h then return nil, tostring(oerr) end
  local want = math.max(0, math.min(n, (rec.size or 0) - offset))
  local parts, have = {}, 0
  local ok, err = true, nil
  if offset > 0 then ok, err = pcall(h.seek, h, "set", offset) end
  while ok and have < want do
    local okR, data, why = pcall(h.read, h, want - have)
    if not okR or not data or data == "" then
      ok, err = false, okR and (why or "the file ends early") or data
    else
      parts[#parts + 1], have = data, have + #data
    end
  end
  pcall(h.close, h)
  if not ok then return nil, tostring(err) end
  return table.concat(parts)
end

function cache.drop(key)
  if not forget(key) then return false end
  save()
  return true
end

function cache.list(prefix, limit)
  prefix, limit = prefix or "", math.min(tonumber(limit) or 64, 64)
  local rows = {}
  for key, rec in pairs(_index) do
    if key:sub(1, #prefix) == prefix then
      rows[#rows + 1] = { key = key, size = rec.size, age = math.floor(cache.age(rec.stamp)) }
    end
  end
  table.sort(rows, function(a, b) return a.key < b.key end)
  local truncated = #rows > limit
  while #rows > limit do table.remove(rows) end
  return rows, truncated
end

function cache.stats()
  local n = 0
  for _ in pairs(_index) do n = n + 1 end
  return { entries = n, used = _used, max = _max }
end

return cache
