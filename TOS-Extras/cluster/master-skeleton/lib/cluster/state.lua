-- SPDX-License-Identifier: GPL-3.0-or-later
-- Copyright (C) 2026 Discover! Interactive
-- ╔══════════════════════════════════════════════════════════════╗
-- ║  cluster.state — Cluster state store                         ║
-- ║  In-memory master state + load/save to persistence           ║
-- ╚══════════════════════════════════════════════════════════════╝
-- State persistence strategy: write-through on mutations, NOT journaled.
-- Losing the last ~500ms on crash is acceptable; losing the fact that a
-- Manager exists is not. Mutations that change registry membership or
-- job state call save() synchronously. Heartbeat updates do not — they're
-- rebuilt from the next heartbeat round on restart.

-- Boot-order-proof requires (#FIX round-1 "cluster services error on
-- boot"): the OpenOS "filesystem"/"event" aliases don't exist yet when
-- rc.d loads this via clusterd — prefer the TOS kernel modules, keep
-- the OpenOS names as fallbacks for off-box tests.
local function firstRequire(...)
  for i = 1, select("#", ...) do
    local ok, mod = pcall(require, (select(i, ...)))
    if ok and mod then return mod end
  end
end
local serialize = require("kernel.serialize")
local fs        = firstRequire("kernel.fs", "filesystem")
local computer  = require("computer")
local event     = firstRequire("kernel.event", "event")

-- Best-effort log — not critical to state correctness.
local log
do
  local mod = firstRequire("kernel.log", "log")
  if mod and mod.info then log = mod
  else log = { info=function() end, warn=function() end, error=function() end } end
end
local LOG_TAG = "cluster.state"

local state = {}

-- Sentinel for "unset this field". `{ assigned_to = nil }` is an EMPTY
-- table in Lua: the key is never created, so the pairs() walk in
-- setAssignmentState never visits it and the old value silently survives.
-- Every requeue path meant to clear the assignee and none of them did,
-- which left pending assignments still naming the Manager they had just
-- been taken off — the "MGR" column in `cluster jobs`. Callers that mean
-- "delete this key" pass state.CLEAR.
state.CLEAR = setmetatable({}, { __tostring = function() return "<clear>" end })

-- ============================================================
-- In-memory state (the canonical data; see §0.5.4 of the spec)
-- ============================================================

local function freshData()
  return {
    managers = {},                     -- [address] = { hostname, domain_id, ... }
    domain_id_counter = 1,

    storage_node = nil,                -- { address, capacity, used, last_seen } or nil
    -- A storage POOL's shared/ keys, as this Master last wrote them:
    -- [key] = { n = version counter, blob = bytes, ttl = seconds }. The
    -- pool's repair sweep brings every member to these (storage-spec §10,
    -- answer 2), so they must survive a Master restart.
    shared_store = {},

    jobs = {},                         -- [job_id] = { ... }
    finished_counter = 0,              -- numbers jobs in the order they ended
    job_id_counter = 1,
    assignment_id_counter = 1,

    -- Runtime-only; NOT persisted
    _runtime = {
      compute_bound_in_flight = 0,
      events = {},                     -- ring buffer; see pushEvent
      events_head = 1,
      events_size = 0,
      EVENTS_MAX = 128,
      lock_held = false,               -- cooperative lock for CLI ↔ daemon
    },
  }
end

state._data = freshData()

-- ============================================================
-- Cooperative lock
-- ============================================================
-- Because TOS is cooperative, "acquiring" a lock means checking a flag
-- and yielding until it clears. Any state mutation that spans multiple
-- yield points MUST wrap in state.withLock().

function state.withLock(fn, ...)
  local rt = state._data._runtime
  local waited = 0
  while rt.lock_held do
    -- Cooperative yield; 50ms is short enough that contention doesn't
    -- stall the CLI visibly but long enough that we aren't busy-looping.
    local ok, pull = pcall(event.pull, 0.05)
    if not ok then
      -- event.pull missing — bare sleep as fallback
      local deadline = computer.uptime() + 0.05
      while computer.uptime() < deadline do end
    end
    waited = waited + 1
    -- Safety valve: if we've waited ~10s the other holder is wedged.
    if waited > 200 then
      error("cluster.state: lock wait timed out (held by stuck caller)", 2)
    end
  end
  rt.lock_held = true
  local args = {...}
  local ok, r1, r2, r3 = pcall(function() return fn(table.unpack(args)) end)
  rt.lock_held = false
  if not ok then error(r1, 2) end
  return r1, r2, r3
end

-- ============================================================
-- Persistence
-- ============================================================

local _statePath  -- set by init()
local _keepOff    -- why the file on disk must not be written over, or nil

function state.init(statePath)
  _statePath, _keepOff = statePath, nil
end

--! The file is this Master's whole memory, so what it holds decides what may
--! be done with it, never the reverse. It used to be saved at any size and
--! read only up to 256 KB: a Master that had outgrown that came up empty and
--! its next save wrote "nothing" over every Manager and job it had.
--! (test_cluster_state_size.lua)
--! Moves an unreadable file aside, so a fresh start cannot destroy it. If it
--! will not move, nothing is saved at all until someone deals with it.
local function setAside(path, why)
  local to, n = path .. ".damaged", 1
  while fs.exists(to) do n = n + 1; to = path .. ".damaged" .. n end
  local ok, moved = pcall(fs.rename, path, to)
  if ok and moved then
    log.error(LOG_TAG, why .. "; kept it as " .. to .. " and starting empty")
  else
    _keepOff = why
    log.error(LOG_TAG, why .. "; it could not be moved out of the way, so nothing will be saved")
  end
end

--- Why nothing may be saved (the file on disk could not be read or moved
--- out of the way), or nil. clusterd refuses to start on it.
function state.blocked() return _keepOff end

--- Validate enough of the persisted shape that downstream code doesn't
-- have to defensively nil-check every field. Returns (ok, reason).
--
-- The reasons here are deliberately prose, not codes: this is a private
-- helper and its reason is the *detail* half of the caller's error.
-- state.load wraps them as "bad_state_shape: <reason>", so the stable
-- code is minted once at the public boundary rather than seven times
-- here. See error-conventions.md §4.
local function validateShape(d)
  if type(d) ~= "table" then return false, "root not a table" end
  if type(d.managers) ~= "table" then return false, "managers not a table" end
  if type(d.jobs) ~= "table" then return false, "jobs not a table" end
  if type(d.domain_id_counter) ~= "number" then return false, "domain_id_counter not a number" end
  if type(d.job_id_counter) ~= "number" then return false, "job_id_counter not a number" end
  if type(d.assignment_id_counter) ~= "number" then return false, "assignment_id_counter not a number" end
  if d.saved_at ~= nil and type(d.saved_at) ~= "number" then return false, "saved_at not a number" end
  if d.storage_node ~= nil and type(d.storage_node) ~= "table" then
    return false, "storage_node not a table"
  end
  if d.shared_store ~= nil and type(d.shared_store) ~= "table" then
    return false, "shared_store not a table"
  end
  return true
end

local ENDED = { done = true, failed = true, cancelled = true }

-- Nothing runs an ended job's tasks again: a retry reads the spec's own file.
local function dropTasks(j)
  for _, a in pairs(type(j.assignments) == "table" and j.assignments or {}) do
    if type(a.tasks_inline) == "table" then a.task_count = #a.tasks_inline end
    a.tasks_inline, a.inputs_inline = nil, nil
  end
end

function state.load(path)
  path = path or _statePath
  if not path then return false, "no_state_path" end
  -- A cut in the middle of a save can leave only the new copy.
  if fs.exists and fs.rename and not fs.exists(path) and fs.exists(path .. ".tmp") then
    pcall(fs.rename, path .. ".tmp", path)
  end
  if not fs.exists or not fs.exists(path) then
    log.info(LOG_TAG, "no persisted state at " .. path .. "; starting fresh")
    -- Success, but the caller needs to tell a first boot from a restore:
    -- a Master that came up with no managers because the file was absent
    -- is a different situation from one that restored an empty registry.
    return true, "cold_start"
  end

  local data
  if fs.readFile then
    local rerr
    data, rerr = fs.readFile(path)
    if not data then
      _keepOff = "read_failed: " .. tostring(rerr)
      log.error(LOG_TAG, "cannot read " .. path .. ": " .. tostring(rerr))
      return false, _keepOff
    end
  else
    local h, err = fs.open(path, "r")
    if not h then
      log.error(LOG_TAG, "open failed: " .. tostring(err))
      return false, "read_failed: " .. tostring(err)
    end
    local parts = {}
    local n = 0
    while true do
      local chunk = h:read(4096)
      if not chunk or chunk == "" then break end
      n = n + 1
      parts[n] = chunk
    end
    h:close()
    data = table.concat(parts)
  end

  if not data or data == "" then
    log.warn(LOG_TAG, "state file empty; starting fresh")
    return true, "cold_start"
  end

  local decoded, err = serialize.decode(data, { maxBytes = #data })
  data = nil
  if not decoded then
    err = "decode_failed: " .. tostring(err)
    if err:find("not enough memory", 1, true) then
      -- Nothing is wrong with the file. Leave it where it is.
      _keepOff = err
      log.error(LOG_TAG, "no memory to load " .. path .. ": " .. err)
    else
      setAside(path, path .. " cannot be read (" .. err .. ")")
    end
    return false, err
  end

  local ok, reason = validateShape(decoded)
  if not ok then
    reason = "bad_state_shape: " .. reason
    setAside(path, path .. " is damaged (" .. reason .. ")")
    return false, reason
  end

  -- Merge persisted fields; leave _runtime untouched.
  state._data.managers               = decoded.managers
  state._data.jobs                   = decoded.jobs
  state._data.domain_id_counter      = decoded.domain_id_counter
  state._data.job_id_counter         = decoded.job_id_counter
  state._data.assignment_id_counter  = decoded.assignment_id_counter
  state._data.storage_node           = decoded.storage_node
  state._data.shared_store           = decoded.shared_store or {}
  state._data.finished_counter       = tonumber(decoded.finished_counter) or 0

  -- Every time in the file is uptime, and uptime starts again at 0 with the
  -- machine. Move them so "five minutes ago" and "due in ten seconds" still
  -- are. A file from before `saved_at` cannot say when it was written.
  local shift = decoded.saved_at and computer.uptime() - decoded.saved_at or 0
  local function moved(t) return tonumber(t) and t + shift or t end
  local cores = 0
  for _, j in pairs(state._data.jobs) do
    j.submitted_at, j.completed_at = moved(j.submitted_at), moved(j.completed_at)
    if ENDED[j.state] then dropTasks(j) end      -- a file from before 1.3.1 has them
    for _, a in pairs(type(j.assignments) == "table" and j.assignments or {}) do
      a.completed_at = moved(a.completed_at)
      a.dispatched_at = a.state == "running" and computer.uptime() or moved(a.dispatched_at)
      a.refused, a.missing = nil, nil
      if a.state == "running" and j.compute_profile == "compute_bound" then cores = cores + 1 end
    end
  end
  --! Kept in memory only, it was 0 after a restart, and as many again went out
  --! beside the ones that ran on. (test_cluster_state_size.lua)
  state._data._runtime.compute_bound_in_flight = cores
  state.pruneJobs()

  -- Mark every loaded Manager as "unknown heartbeat" until one arrives.
  -- This prevents the sweep from immediately declaring everyone offline
  -- using the pre-restart last_heartbeat timestamp.
  local now = computer.uptime()
  local mgr_count = 0
  for _, m in pairs(state._data.managers) do
    m.last_heartbeat = now
    m.busy = nil
    mgr_count = mgr_count + 1
    -- Keep state as-is; if they don't heartbeat we'll demote them.
  end

  log.info(LOG_TAG, "loaded state: " .. tostring(mgr_count) ..
    " manager entries, " .. tostring(decoded.job_id_counter - 1) .. " historical jobs")
  return true, "loaded"
end

-- Without the indentation it is two thirds the length, and a save needs the
-- memory for it twice.
local function written(t)
  return serialize.compact and ("return " .. serialize.compact(t)) or serialize.encode(t)
end

function state.save(path)
  path = path or _statePath
  if not path then return false, "no_state_path" end
  if _keepOff and path == _statePath then return false, _keepOff end

  -- Build a shallow copy of _data without _runtime. We copy top-level
  -- keys only; the nested tables are referenced (serialize will walk them).
  local out = {}
  for k, v in pairs(state._data) do
    if k ~= "_runtime" then out[k] = v end
  end
  out.saved_at = computer.uptime()

  local blob = written(out)
  local tmp = path .. ".tmp"

  -- Ensure parent dir exists (/var/cluster)
  local dir = path:match("(.+)/[^/]+$")
  if dir and fs.exists and not fs.exists(dir) then
    if fs.makeDirectory then fs.makeDirectory(dir) end
  end

  local ok, err
  if fs.writeFile then
    ok, err = fs.writeFile(tmp, blob)
  else
    local h
    h, err = fs.open(tmp, "w")
    if h then
      h:write(blob); h:close(); ok = true
    end
  end
  if not ok then
    if fs.remove then pcall(fs.remove, tmp) end
    return false, "write_failed: " .. tostring(err)
  end

  -- Atomic replace: remove old if exists, rename tmp into place.
  if fs.exists and fs.exists(path) and fs.remove then
    pcall(fs.remove, path)
  end
  if fs.rename then
    local rok, rerr = fs.rename(tmp, path)
    if not rok then
      log.error(LOG_TAG, "rename failed: " .. tostring(rerr))
      return false, "rename_failed: " .. tostring(rerr)
    end
  else
    -- No rename support? fall back to write-directly and cleanup.
    if fs.writeFile then fs.writeFile(path, blob) end
    if fs.remove then pcall(fs.remove, tmp) end
  end

  return true
end

-- Called by every mutating function that changes persistent state.
-- Consolidated here so we can add debouncing later if disk I/O becomes
-- a cost concern.
--
-- A save can fail on memory that is only garbage: a big table.concat fails
-- rather than collects. Seen on a 2 MB Master at 90% used, on every save with
-- a job in it. So the garbage goes and it is tried again; a power cut before
-- a later save would have lost it. If that fails too it is remembered and
-- retried from the scheduler tick (state.flush): the last save of a job is
-- the one that says it finished, and nothing follows it. A full disk says so
-- with `false, why` rather than a raise, and that counts too.
local function withRoom(f, ...)
  local ok, done, why = pcall(f, ...)
  if not ok then done, why = false, done end
  if done or not tostring(why):find("not enough memory", 1, true) then return done, why end
  local okH, hal = pcall(require, "kernel.hal")
  if not (okH and type(hal) == "table" and hal.reclaim and pcall(hal.reclaim)) then return done, why end
  ok, done, why = pcall(f, ...)
  if not ok then done, why = false, done end
  return done, why
end

local _unsaved = false
local function persist()
  if not _statePath then return end
  local saved, why = withRoom(state.save, _statePath)
  if not saved and not _unsaved then log.warn(LOG_TAG, "save deferred: " .. tostring(why)) end
  _unsaved = not saved
end

--- Retry a save that failed. Cheap when there is nothing to do.
function state.flush()
  if _unsaved then persist() end
end

-- ============================================================
-- Manager operations
-- ============================================================

function state.registerManager(address, reg)
  local now = computer.uptime()
  local existing = state._data.managers[address]

  local domain_id
  if existing then
    -- Re-registration after Manager restart: preserve domain_id, refresh fields.
    domain_id = existing.domain_id
  else
    domain_id = state._data.domain_id_counter
    state._data.domain_id_counter = state._data.domain_id_counter + 1
  end

  state._data.managers[address] = {
    hostname         = reg.hostname,
    domain_id        = domain_id,
    profile          = reg.profile,
    worker_count     = reg.worker_count,
    storage          = reg.storage or { external_type = "none", external_capacity = 0 },
    master_path      = reg.master_path or "direct",
    relay_peer       = reg.relay_peer,
    has_console      = reg.has_console,
    compute_capable  = reg.compute_capable,
    cluster_protocol = reg.cluster_protocol,
    software_version = reg.software_version,
    reads_parts      = reg.reads_parts == true,    -- scheduler.lua
    state            = "active",
    last_heartbeat   = now,
    last_snapshot    = nil,
    registered_at    = existing and existing.registered_at or now,
  }

  persist()
  state.pushEvent(existing and "manager_reregistered" or "manager_registered",
                  { domain_id = domain_id, hostname = reg.hostname })
  return domain_id
end

function state.updateManagerHeartbeat(address, snapshot)
  local m = state._data.managers[address]
  if not m then return false, "unknown_manager" end
  m.last_snapshot = snapshot
  m.last_heartbeat = computer.uptime()
  -- NOT persisted — pure runtime telemetry.

  -- What this Master has out with it, when that is more: the heartbeat may
  -- have left before the last work arrived there (setAssignmentState).
  if snapshot then
    local out = 0
    for _, j in pairs(state._data.jobs) do
      if j.state == "running" then
        for _, a in pairs(j.assignments) do
          if a.state == "running" and a.assigned_to == address then out = out + 1 end
        end
      end
    end
    m.busy = math.max(tonumber(snapshot.workers_busy) or 0, out)
  end

  -- ...with one exception. A Manager can gain or lose external storage
  -- without re-registering (operator bolts a RAID on, edits the config,
  -- restarts the service — or pulls the tape drive). The heartbeat carries
  -- the currently-declared type (§4.2 external_type); fold it into the
  -- persisted record, because that — not last_snapshot — is what the
  -- scheduler reads for storage-preference matching (§9). Persist only on
  -- an actual change: this runs every heartbeat_interval seconds.
  if snapshot and snapshot.external_type then
    if not m.storage then
      m.storage = { external_type = "none", external_capacity = 0 }
    end
    if m.storage.external_type ~= snapshot.external_type then
      m.storage.external_type = snapshot.external_type
      state.pushEvent("manager_storage_change",
        { domain_id = m.domain_id, external_type = snapshot.external_type })
      persist()
    end
  end
  -- Kept in memory only: the next heartbeat says it again.
  if snapshot and snapshot.reads_parts == true then m.reads_parts = true end
  -- A Manager with a Storage Node on its own box reports what is left of
  -- it (storage-spec §10, answer 3). Telemetry: kept in memory, not
  -- persisted on its own -- the number is as old as the last heartbeat
  -- whatever is done with it, and placement already handles a full member.
  if snapshot and tonumber(snapshot.external_capacity) then
    if not m.storage then
      m.storage = { external_type = "none", external_capacity = 0 }
    end
    m.storage.external_capacity = tonumber(snapshot.external_capacity)
  end
  return true
end

local VALID_MANAGER_STATES = {
  active = true, degraded = true, draining = true, offline = true,
}

--- An undrain the Master has sent, kept in memory only: until the Manager
--- has heard it, its heartbeats still say "draining", and those must not
--- undo the operator's undrain.
function state.noteUndrain(address)
  local rt = state._data._runtime
  rt.undrained = rt.undrained or {}
  rt.undrained[address] = computer.uptime()
end

function state.recentlyUndrained(address, window)
  local t = state._data._runtime.undrained and state._data._runtime.undrained[address]
  return t ~= nil and (computer.uptime() - t) <= window
end

--- Assignments still running on a Manager.
function state.runningOn(address)
  local n = 0
  for _, j in pairs(state._data.jobs) do
    for _, a in pairs(j.assignments) do
      if a.state == "running" and a.assigned_to == address then n = n + 1 end
    end
  end
  return n
end

function state.setManagerState(address, newState)
  if not VALID_MANAGER_STATES[newState] then
    return false, "invalid_state: " .. tostring(newState)
  end
  local m = state._data.managers[address]
  if not m then return false, "unknown_manager" end
  if m.state == newState then return true end

  local prev = m.state
  m.state = newState
  state.pushEvent("manager_state_change",
    { domain_id = m.domain_id, from = prev, to = newState })
  persist()
  return true
end

function state.forgetManager(address)
  local m = state._data.managers[address]
  if not m then return false, "unknown_manager" end

  -- Any running assignments on this Manager are left behind — caller
  -- (jobs.onManagerOffline) is responsible for marking them lost first.
  state._data.managers[address] = nil
  state.pushEvent("manager_forgotten", { domain_id = m.domain_id, hostname = m.hostname })
  persist()
  return true
end

function state.listManagers(filter)
  local out = {}
  for addr, m in pairs(state._data.managers) do
    if (not filter) or filter(m) then
      -- Shallow copy with address stitched in so the CLI can key on it.
      local row = {}
      for k, v in pairs(m) do row[k] = v end
      row.address = addr
      out[#out + 1] = row
    end
  end
  table.sort(out, function(a, b) return (a.domain_id or 0) < (b.domain_id or 0) end)
  return out
end

function state.getManager(address)
  return state._data.managers[address]
end

function state.getManagerByDomainId(domain_id)
  for addr, m in pairs(state._data.managers) do
    if m.domain_id == domain_id then
      local row = {}
      for k, v in pairs(m) do row[k] = v end
      row.address = addr
      return row
    end
  end
  return nil
end

-- ============================================================
-- Job operations
-- ============================================================

-- ============================================================
-- Job specs, kept out of the state record
-- ============================================================
--! A job's spec is kept so a failed job can be retried (api.retryJob splits
--! it again). It used to live in the job record, so every save -- and there
--! is one per assignment and one per result -- serialized every task of
--! every job still on record. A 32 KB job on a 2 MB Master ran those saves
--! out of memory (3-machine headless run, 2026-11-22). The record now keeps
--! the small fields; the task list and inputs go to a file of their own,
--! written once at submit, read only by a retry, and removed when the job
--! ends in a state a retry cannot start from.
local SPEC_HEAVY = { tasks = true, inputs = true }

local function specPath(job_id)
  local dir = _statePath and _statePath:match("(.+)/[^/]+$")
  return dir and (dir .. "/specs/" .. tostring(math.floor(job_id)) .. ".dat") or nil
end

local function specCache()
  local rt = state._data._runtime
  rt.specs = rt.specs or {}
  return rt.specs
end

-- Write the whole spec to its file. Only if that fails is it held in memory,
-- which keeps a retry working until the Master restarts.
local function keepSpec(job_id, spec)
  local p = specPath(job_id)
  local ok, tried = false, false
  if p and fs.writeFile then
    tried = true
    local blob, whyB = withRoom(function()
      return written(spec)
    end)
    if type(blob) == "string" then
      local dir = p:match("(.+)/[^/]+$")
      if fs.exists and fs.makeDirectory and not fs.exists(dir) then pcall(fs.makeDirectory, dir) end
      -- fs.writeFile refuses by returning false, why; it does not throw.
      local done, why = withRoom(fs.writeFile, p, blob)
      ok = done and true or false
      if not ok then tried = tostring(why) end
    else
      tried = "could not serialize: " .. tostring(whyB)
    end
  end
  if not ok then
    specCache()[job_id] = spec
    if tried then
      log.warn(LOG_TAG, "job " .. tostring(job_id) .. ": spec kept in memory only ("
        .. tostring(tried) .. "); a retry after a restart will not have it")
    end
  end
end

--- The full spec a job was submitted with, for a retry; nil, err if it is
--- gone. Reads the spec file, so it costs a read and a decode.
function state.jobSpec(job_id)
  local j = state._data.jobs[job_id]
  if not j then return nil, "no_such_job" end
  local held = specCache()[job_id]
  if held then return held end
  -- A record saved before specs moved out still carries its tasks.
  if j.spec and j.spec.tasks then return j.spec end
  local p = specPath(job_id)
  if p and fs.exists and fs.readFile and fs.exists(p) then
    local okR, data = pcall(fs.readFile, p)
    local spec = okR and data and serialize.decode(data)
    if type(spec) == "table" then return spec end
    return nil, "decode_failed: spec of job " .. tostring(job_id)
  end
  return nil, "spec_unavailable: job " .. tostring(job_id) .. " has no spec on record"
end

--- Forget a job's spec: it ended done or cancelled, and only a failed job
--- can be retried.
function state.dropJobSpec(job_id)
  specCache()[job_id] = nil
  local j = state._data.jobs[job_id]
  if j and j.spec then j.spec.tasks, j.spec.inputs = nil, nil end
  local p = specPath(job_id)
  if p and fs.exists and fs.remove and fs.exists(p) then pcall(fs.remove, p) end
end

--- Take the next job id without creating the job. api.submit plans the
--- job's assignments -- which may wait on the Public tier -- between this
--- and createJob, so it holds the lock for neither wait. An id reserved and
--- never used is a gap in the numbering, nothing more.
function state.reserveJobId()
  local job_id = state._data.job_id_counter
  state._data.job_id_counter = job_id + 1
  return job_id
end

function state.createJob(spec, reserved_id)
  local job_id = tonumber(reserved_id)
  if not job_id then job_id = state.reserveJobId() end

  local light = {}
  for k, v in pairs(spec) do
    if not SPEC_HEAVY[k] then light[k] = v end
  end
  keepSpec(job_id, spec)

  state._data.jobs[job_id] = {
    job_id          = job_id,
    submitted_by    = spec.submitted_by or "?",
    submitted_at    = computer.uptime(),
    state           = "pending",
    compute_profile = spec.compute_profile or "mixed",
    retry_policy    = spec.retry_policy or "safe",
    timeout         = (spec.timeout or 0) > 0 and spec.timeout or nil,
    storage_preference = spec.storage_preference,
    result_sink     = spec.result_sink or "inline",
    assignments     = {},
    spec            = light,       -- the small fields; state.jobSpec has the rest
  }
  persist()
  state.pushEvent("job_submitted", { job_id = job_id, by = spec.submitted_by })
  return job_id
end

--- Record several assignments for one job, with one save for the lot.
--- @return the new assignment ids, or nil, err
function state.addAssignments(job_id, list)
  local j = state._data.jobs[job_id]
  if not j then return nil, "no_such_job: " .. tostring(job_id) end
  local ids = {}
  for _, assignment in ipairs(list or {}) do
    local aid = state._data.assignment_id_counter
    state._data.assignment_id_counter = aid + 1
    assignment.assignment_id = aid
    assignment.job_id = job_id
    assignment.state = assignment.state or "pending"
    assignment.attempts = assignment.attempts or 0
    j.assignments[aid] = assignment
    ids[#ids + 1] = aid
  end
  persist()
  return ids
end

function state.addAssignment(job_id, assignment)
  local j = state._data.jobs[job_id]
  if not j then return nil, "no_such_job: " .. tostring(job_id) end

  local aid = state._data.assignment_id_counter
  state._data.assignment_id_counter = state._data.assignment_id_counter + 1
  assignment.assignment_id = aid
  assignment.job_id = job_id
  assignment.state = assignment.state or "pending"
  assignment.attempts = assignment.attempts or 0
  j.assignments[aid] = assignment
  persist()
  return aid
end

function state.setAssignmentState(job_id, assignment_id, newState, extra)
  local j = state._data.jobs[job_id]
  if not j then return false, "no_such_job" end
  local a = j.assignments[assignment_id]
  if not a then return false, "no_such_assignment" end

  local prev, holder = a.state, a.assigned_to
  a.state = newState
  if extra then
    for k, v in pairs(extra) do
      if v == state.CLEAR then a[k] = nil else a[k] = v end
    end
  end

  --! A Manager says how many workers are busy once a heartbeat, every 5 s.
  --! Until the next one the Master counts what it gives and gets back itself:
  --! without that, all that waited at one look went to one Manager while
  --! another stood idle, and what was left waited for a heartbeat after the
  --! work was done. (test_cluster_spread.lua)
  local step = newState == "running" and prev ~= "running" and 1
    or prev == "running" and newState ~= "running" and -1
  if step then
    local m = state._data.managers[step == 1 and a.assigned_to or holder or ""]
    local snap = m and m.last_snapshot
    if snap then m.busy = math.max(0, (m.busy or tonumber(snap.workers_busy) or 0) + step) end
  end

  -- Bookkeeping for the compute-bound cap.
  if j.compute_profile == "compute_bound" then
    if prev ~= "running" and newState == "running" then
      state._data._runtime.compute_bound_in_flight =
        state._data._runtime.compute_bound_in_flight + 1
    elseif prev == "running" and newState ~= "running" then
      state._data._runtime.compute_bound_in_flight =
        math.max(0, state._data._runtime.compute_bound_in_flight - 1)
    end
  end

  persist()
  return true
end

--! What the Master remembers of jobs that have ended. Every save writes the
--! whole state, results included, so without a limit it only grows: past what
--! a save has memory for, and past what `cluster jobs` can show. A job of one
--! small task is 0.8 KB written and 1.7 KB in memory, and a save holds twice
--! what is written: 100 of them are over 300 KB while one is written, about
--! what a 2 MB Master has free. So a small machine keeps fewer: 1/48 of its
--! memory as text, 43 KB or some 50 jobs on 2 MB. (test_cluster_state_size.lua)
local KEEP_JOBS, KEEP_BYTES = 100, 128 * 1024

local function keepBytes()
  local ok, total = pcall(function() return computer.totalMemory() end)
  return ok and tonumber(total) and math.min(KEEP_BYTES, total // 48) or KEEP_BYTES
end

-- state.onForget(job_id, job), when set, hears of each job as it goes.
local function forget(id)
  state.dropJobSpec(id)
  if state.onForget then pcall(state.onForget, id, state._data.jobs[id]) end
  state._data.jobs[id] = nil
  local sizes = state._data._runtime.sizes
  if sizes then sizes[id] = nil end
end

--- Forget one ended job now, not when a hundred newer ones have ended.
function state.forgetJob(job_id)
  local j = state._data.jobs[job_id]
  if not j then return false, "no_such_job" end
  if not ENDED[j.state] then return false, "wrong_state: job is " .. tostring(j.state) end
  forget(job_id)
  persist()
  return true
end

-- Forget the oldest ended jobs beyond that, and always keep the last one.
function state.pruneJobs()
  local ended = {}
  for id, j in pairs(state._data.jobs) do
    if ENDED[j.state] then ended[#ended + 1] = { id = id, no = j.finished_no or 0 } end
  end
  table.sort(ended, function(a, b)
    if a.no ~= b.no then return a.no > b.no end
    return a.id > b.id
  end)
  local rt = state._data._runtime
  rt.sizes = rt.sizes or {}
  local total, dropped, most = 0, 0, keepBytes()
  for i, e in ipairs(ended) do
    if not rt.sizes[e.id] then
      local ok, blob = pcall(written, state._data.jobs[e.id])
      rt.sizes[e.id] = ok and #blob or 1024
    end
    total = total + rt.sizes[e.id]
    if i > 1 and (i > KEEP_JOBS or total > most) then
      forget(e.id)
      dropped = dropped + 1
    end
  end
  return dropped
end

function state.setJobState(job_id, newState)
  local j = state._data.jobs[job_id]
  if not j then return false, "no_such_job" end
  j.state = newState
  if ENDED[newState] then
    dropTasks(j)
    j.completed_at = computer.uptime()
    state._data.finished_counter = (state._data.finished_counter or 0) + 1
    j.finished_no = state._data.finished_counter
    if state._data._runtime.sizes then state._data._runtime.sizes[job_id] = nil end
    state.pruneJobs()
  end
  persist()
  state.pushEvent("job_state_change", { job_id = job_id, to = newState })
  return true
end

function state.listJobs(filter)
  local out = {}
  for _, j in pairs(state._data.jobs) do
    if (not filter) or filter(j) then
      -- Produce a row with an assignments counter summary for table
      -- output. Full detail is via state.getJob.
      local done, total = 0, 0
      for _, a in pairs(j.assignments) do
        total = total + 1
        if a.state == "completed" then done = done + 1 end
      end
      out[#out + 1] = {
        job_id          = j.job_id,
        state           = j.state,
        submitted_by    = j.submitted_by,
        submitted_at    = j.submitted_at,
        compute_profile = j.compute_profile,
        assignments     = done .. "/" .. total,
      }
    end
  end
  table.sort(out, function(a, b) return (a.job_id or 0) < (b.job_id or 0) end)
  return out
end

function state.getJob(job_id)
  return state._data.jobs[job_id]
end

-- ============================================================
-- Storage node
-- ============================================================

function state.setStorageNode(info)
  state._data.storage_node = info
  persist()
  state.pushEvent("storage_configured", { address = info and info.address })
end

--- A pool's shared/ record (see freshData), or nil.
function state.sharedRecord(key)
  local t = state._data.shared_store
  return t and t[key] or nil
end

function state.setSharedRecord(key, rec)
  state._data.shared_store = state._data.shared_store or {}
  state._data.shared_store[key] = rec
  persist()
end

function state.sharedRecords()
  return state._data.shared_store or {}
end

function state.updateStorageUsage(used_bytes)
  if not state._data.storage_node then return end
  state._data.storage_node.used = used_bytes
  state._data.storage_node.last_seen = computer.uptime()
  -- NOT persisted — runtime telemetry.
end

-- ============================================================
-- Event ring buffer
-- ============================================================

function state.pushEvent(kind, detail)
  local rt = state._data._runtime
  rt.events[rt.events_head] = {
    time = computer.uptime(),
    kind = kind,
    detail = detail,
  }
  rt.events_head = (rt.events_head % rt.EVENTS_MAX) + 1
  if rt.events_size < rt.EVENTS_MAX then
    rt.events_size = rt.events_size + 1
  end
end

function state.recentEvents(n)
  local rt = state._data._runtime
  n = math.min(n or 20, rt.events_size)
  local out = {}
  -- Walk backward from the most recently written slot.
  local cursor = rt.events_head - 1
  if cursor < 1 then cursor = rt.EVENTS_MAX end
  for _ = 1, n do
    local ev = rt.events[cursor]
    if ev then out[#out + 1] = ev end
    cursor = cursor - 1
    if cursor < 1 then cursor = rt.EVENTS_MAX end
  end
  return out
end

-- ============================================================
-- Counters
-- ============================================================

function state.incrementComputeBoundInFlight(delta)
  state._data._runtime.compute_bound_in_flight =
    state._data._runtime.compute_bound_in_flight + (delta or 1)
  if state._data._runtime.compute_bound_in_flight < 0 then
    state._data._runtime.compute_bound_in_flight = 0
  end
end

function state.computeBoundInFlight()
  return state._data._runtime.compute_bound_in_flight
end

return state
