-- SPDX-License-Identifier: GPL-3.0-or-later
-- Copyright (C) 2026 Discover! Interactive
-- ╔══════════════════════════════════════════════════════════════╗
-- ║  cluster.api — In-process API for the `cluster` CLI          ║
-- ╚══════════════════════════════════════════════════════════════╝
-- Bridge between the operator-facing CLI (`cluster`) and the daemon
-- (`clusterd`). This copy runs in the daemon. The CLI is a sandboxed
-- program with its own instance of anything it requires, so it reaches
-- these functions through the "cluster" ipc endpoint (api.endpoint, below),
-- which is also where the tier checks live. For write operations the API
-- acquires the state lock (state.withLock) before mutating.
--
-- Design rule: this module is the ONLY entrypoint the CLI uses. It
-- exists so that the CLI can't accidentally touch state directly —
-- making the (daemon, CLI) contract explicit and small.

local computer = require("computer")

local api = {}

local _state, _scheduler, _jobs, _clusterd
local _bound = false

-- Lazy require for cluster.net so this module loads even when the
-- daemon hasn't been started (e.g. CLI autoloaded during shell init).
local function _netmod()
  return package.loaded["cluster.net"] or require("cluster.net")
end

-- ============================================================
-- Binding
-- ============================================================

function api.bind(state, scheduler, jobs, clusterd)
  _state     = state
  _scheduler = scheduler
  _jobs      = jobs
  _clusterd  = clusterd
  _bound     = true
end

function api.unbind()
  _state, _scheduler, _jobs, _clusterd = nil, nil, nil, nil
  _bound = false
end

local function _requireBound()
  if not _bound then
    error("cluster daemon is not running (clusterd not started)", 2)
  end
end

-- ============================================================
-- Job spec validation
-- ============================================================

-- Jobs that have not ended, at most: each is in every save, with its tasks,
-- and past a hundred small ones a 2 MB Master has no memory for that.
local MAX_OPEN = 100

-- What the work of the jobs that wait may take of the machine's memory: this
-- part of it.
--! A job that waits is in memory with all it brought, and twice more while a
--! save is made. Twenty of 28 KB each filled a 2 MB Master until no command
--! could be loaded, `cluster cancel` among them. (test_cluster_spread.lua)
local WAITING_PART = 32

--- About how many bytes `v` takes: its text, and a little for each value.
local function weigh(v)
  if type(v) == "string" then return #v + 24 end
  if type(v) ~= "table" then return 16 end
  local n = 56
  for k, x in pairs(v) do n = n + weigh(x) + (type(k) == "string" and 32 or 0) end
  return n
end

--- Is there room for one more job? nil and why not when there is none.
local function roomFor(spec)
  local open, waiting = 0, 0
  for _, j in pairs(_state._data.jobs) do
    if j.state == "pending" or j.state == "running" then
      open = open + 1
      for _, a in pairs(j.assignments or {}) do
        if a.state == "pending" then waiting = waiting + weigh(a.tasks_inline) + weigh(a.inputs_inline) end
      end
    end
  end
  if open >= MAX_OPEN then
    return nil, ("queue_full: %d jobs are waiting or running; let some of them end"):format(open)
  end
  -- One that has nothing in front of it is taken whatever it weighs.
  if waiting > 1024 and not _scheduler.hasAnyActiveCapacity(_state._data.managers) then
    local okT, total = pcall(function() return computer.totalMemory() end)
    if okT and tonumber(total) and waiting + weigh(spec.tasks) + weigh(spec.inputs) > total / WAITING_PART then
      return nil, ("queue_full: %d KB of work is waiting already, and every worker is busy"):format(waiting // 1024)
    end
  end
  return true
end

local VALID_PROFILES = { compute_bound = true, io_bound = true, mixed = true }
local VALID_POLICIES = { safe = true, once = true, none = true }
local VALID_SINKS    = { inline = true, public = true }

local function _validateJobSpec(spec)
  if type(spec) ~= "table" then return false, "invalid_spec: not a table" end
  if spec.tasks ~= nil and type(spec.tasks) ~= "table" then
    return false, "invalid_tasks: not a table"
  end
  if spec.compute_profile and not VALID_PROFILES[spec.compute_profile] then
    return false, "invalid_compute_profile: " .. tostring(spec.compute_profile)
  end
  if spec.retry_policy and not VALID_POLICIES[spec.retry_policy] then
    return false, "invalid_retry_policy: " .. tostring(spec.retry_policy)
  end
  if spec.result_sink and not VALID_SINKS[spec.result_sink] then
    return false, "invalid_result_sink: " .. tostring(spec.result_sink)
  end
  if spec.inputs_ref ~= nil then
    return false, "invalid_spec: inputs_ref is the Master's to set; give the job its inputs"
  end
  if spec.priority ~= nil then
    local p = tonumber(spec.priority)
    if not p or p < 0 or p > 9 then
      return false, "invalid_priority: must be 0..9"
    end
  end
  if spec.timeout ~= nil then
    local t = spec.timeout
    if type(t) ~= "number" or not (t >= 0 and t < math.huge) then
      return false, "invalid_timeout: must be a number of seconds; 0 is no limit"
    end
  end
  if spec.deadline ~= nil and spec.deadline ~= 0 then
    return false, "invalid_spec: deadline is no more; timeout = <seconds> says how long each try may take"
  end
  return true
end

-- ============================================================
-- Inspection (read-only; no lock needed for simple reads)
-- ============================================================

function api.now()
  return computer.uptime()
end

--- The Public tier as the operator set it up: a pool (storage_pool), one
--- node (storage_node_address), or nil for none. A pool lives in
--- store_client, not in state's storage_node, so reading only the latter
--- told an operator whose pool was taking every task list that storage
--- was "not configured" (3-machine headless run, 2026-11-22).
local function _storageSummary()
  local okS, sc = pcall(require, "cluster.store_client")
  if okS and type(sc) == "table" and sc.isPool and sc.isPool() then
    -- A Manager running a node on its own box reports what is left of it
    -- (storage-spec §10, answer 3); that is the only free-space figure a
    -- pool member has, so a member with no Manager beside it shows none.
    local freeBy = {}
    for addr, m in pairs(_state._data.managers or {}) do
      local cap = m.storage and tonumber(m.storage.external_capacity)
      if cap then freeBy[addr] = cap end
    end
    local members = {}
    for _, addr in ipairs(sc.members()) do
      members[#members + 1] = { address = addr, free_bytes = freeBy[addr] }
    end
    return { kind = "pool", configured = true, members = members }
  end
  local sn = _state._data.storage_node
  if not sn then return nil end
  return {
    kind           = "node",
    configured     = true,
    address        = sn.address,
    used_bytes     = sn.used,
    capacity_bytes = sn.capacity,
    last_seen      = sn.last_seen,
  }
end

function api.status()
  _requireBound()
  local s = {
    managers = { active = 0, degraded = 0, draining = 0, offline = 0 },
    jobs     = { pending = 0, running = 0, done = 0, failed = 0, cancelled = 0 },
    storage  = nil,
    host_thread_budget      = _clusterd and _clusterd.getConfig and
                              (_clusterd.getConfig().host_thread_budget) or nil,
    compute_bound_in_flight = _state.computeBoundInFlight(),
    uptime                  = computer.uptime(),
  }
  for _, m in pairs(_state._data.managers) do
    local st = m.state or "offline"
    s.managers[st] = (s.managers[st] or 0) + 1
  end
  for _, j in pairs(_state._data.jobs) do
    local st = j.state or "pending"
    s.jobs[st] = (s.jobs[st] or 0) + 1
  end
  s.storage = _storageSummary()
  return s
end

function api.listManagers(filter)
  _requireBound()
  return _state.listManagers(filter)
end

function api.getManager(domain_id)
  _requireBound()
  if not domain_id then return nil, "missing_argument: domain_id" end
  return _state.getManagerByDomainId(tonumber(domain_id))
end

function api.listJobs(filter)
  _requireBound()
  return _state.listJobs(filter)
end

function api.getJob(job_id)
  _requireBound()
  if not job_id then return nil, "missing_argument: job_id" end
  -- Answers the same condition the same way api.retryJob does. These two
  -- used to disagree — bare nil here, `nil, "no such job"` there — which
  -- is exactly the ambiguity a caller cannot code against.
  local j = _state.getJob(tonumber(job_id))
  if not j then return nil, "no_such_job" end
  -- Return a shallow copy of the job with assignments as a sorted array
  -- for easier CLI display.
  local out = {}
  for k, v in pairs(j) do out[k] = v end
  local arr = {}
  for _, a in pairs(j.assignments or {}) do arr[#arr + 1] = a end
  table.sort(arr, function(a, b) return (a.assignment_id or 0) < (b.assignment_id or 0) end)
  out.assignments_list = arr
  return out
end

--- A result that is on the Public tier, as text: the outputs, serialized.
--- It waits for a Storage Node to answer, about a quarter of a second for
--- each of result.output_parts.
function api.resultText(job_id, assignment_id)
  _requireBound()
  local job = _state.getJob(tonumber(job_id))
  if not job then return nil, "no_such_job" end
  local a = job.assignments[tonumber(assignment_id)]
  if not a then return nil, "no_such_assignment" end
  local r = a.result or {}
  if not r.output_ref then return nil, "wrong_state: its result is not on Public storage" end
  local base = r.output_ref:gsub("^public://", "")
  return require("cluster.store_client").get(base, r.output_parts, r.output_addrs)
end

--- The Public tier: { kind = "pool", members = { {address, free_bytes} } },
--- { kind = "node", address, used_bytes, capacity_bytes, last_seen }, or
--- bare nil when none is configured (absence, not failure: §2 of
--- error-conventions.md).
function api.storageStatus()
  _requireBound()
  return _storageSummary()
end

function api.recentEvents(n)
  _requireBound()
  return _state.recentEvents(n or 20)
end

-- ============================================================
-- Job management (mutating; require lock)
-- ============================================================

--- Create a job and its assignments. The lock is held twice, briefly, and
--- never across the plan: planning puts oversized slices on the Public tier
--- and waits for each member to answer, and holding the lock through that
--- starved the daemon's own handlers (they wait ~10 s, then throw). The id
--- is reserved first because a stored slice's key names its job.
local function _submitPlanned(jobSpec)
  local job_id = _state.withLock(_state.reserveJobId)
  local okP, planned, why = pcall(_jobs.planAssignments, job_id, jobSpec)
  if not okP then
    -- What was already written expires.
    return nil, "submit_failed: " .. tostring(planned)
  end
  if not planned then return nil, why end
  _state.withLock(function()
    _state.createJob(jobSpec, job_id)
    _jobs.addPlanned(job_id, planned, _state)
  end)
  return job_id
end

function api.submit(jobSpec)
  _requireBound()
  local ok, err = _validateJobSpec(jobSpec)
  if not ok then return nil, err end

  --! Refused when nobody is there to do it, not when they are busy: then it
  --! waits its turn. This asked for a free worker, and since the Master counts
  --! what it gives out, that said no from the moment every worker had
  --! something. (test_cluster_spread.lua)
  if not _scheduler.hasAnyWorkers(_state._data.managers) then
    return nil, "no_eligible_manager: no Manager is up, or none has workers"
  end
  local room, full = roomFor(jobSpec)
  if not room then return nil, full end

  local refusal = _jobs.refusal(jobSpec)
  if refusal then return nil, refusal end

  -- Fill in who submitted this for audit, if caller didn't set it.
  local okUsers, users = pcall(require, "users")
  if okUsers and users and not jobSpec.submitted_by then
    local sess = users.currentSession and users.currentSession()
    if sess and sess.user then jobSpec.submitted_by = sess.user end
  end

  return _submitPlanned(jobSpec)
end

function api.cancelJob(job_id)
  _requireBound()
  job_id = tonumber(job_id)
  if not job_id then return false, "missing_argument: job_id" end
  local job = _state.getJob(job_id)
  if not job then return false, "no_such_job" end
  if job.state == "done" or job.state == "failed" or job.state == "cancelled" then
    return false, "wrong_state: job already terminal, " .. tostring(job.state)
  end

  local net = _netmod()
  _state.withLock(function()
    for aid, a in pairs(job.assignments) do
      if a.state == "running" and a.assigned_to then
        pcall(net.sendCancel, a.assigned_to, aid, a.attempts)
      end
      if a.state == "pending" or a.state == "running" then
        _state.setAssignmentState(job_id, aid, "cancelled",
          { completed_at = computer.uptime() })
      end
    end
    pcall(_jobs.releaseStored, job_id, job)
    _state.setJobState(job_id, "cancelled")
    _state.dropJobSpec(job_id)
  end)
  return true
end

--- Drop a job that has ended from the list, with its results. For a program
--- that runs many small jobs of its own and has read their answers: the
--- Master remembers a hundred ended jobs, and they would push out people's.
function api.forgetJob(job_id)
  _requireBound()
  job_id = tonumber(job_id)
  if not job_id then return false, "missing_argument: job_id" end
  local done, why
  _state.withLock(function() done, why = _state.forgetJob(job_id) end)
  return done, why
end

function api.retryJob(job_id)
  _requireBound()
  job_id = tonumber(job_id)
  if not job_id then return nil, "missing_argument: job_id" end
  local job = _state.getJob(job_id)
  if not job then return nil, "no_such_job" end
  if job.state ~= "failed" then
    return nil, "wrong_state: only failed jobs can be retried (state=" .. tostring(job.state) .. ")"
  end
  -- The spec lives in its own file now (state.jobSpec); a copy, so the new
  -- job never shares a table with the old one's.
  local spec, serr = _state.jobSpec(job_id)
  if not spec then return nil, serr end
  local fresh = {}
  for k, v in pairs(spec) do fresh[k] = v end
  fresh.submitted_by = fresh.submitted_by or job.submitted_by
  return _submitPlanned(fresh)
end

-- ============================================================
-- Manager management (mutating)
-- ============================================================

function api.drainManager(domain_id)
  _requireBound()
  domain_id = tonumber(domain_id)
  if not domain_id then return false, "missing_argument: domain_id" end
  local m = _state.getManagerByDomainId(domain_id)
  if not m then return false, "no_such_domain" end
  if m.state == "offline" then return false, "wrong_state: already offline" end

  local net = _netmod()
  pcall(net.sendDrain, m.address)
  _state.setManagerState(m.address, "draining")
  return true
end

function api.undrainManager(domain_id)
  _requireBound()
  domain_id = tonumber(domain_id)
  if not domain_id then return false, "missing_argument: domain_id" end
  local m = _state.getManagerByDomainId(domain_id)
  if not m then return false, "no_such_domain" end
  if m.state ~= "draining" then
    return false, "wrong_state: manager is not draining (state=" .. tostring(m.state) .. ")"
  end
  -- The Manager drained itself when told to, so it has to be told to stop:
  -- setting "active" here alone was undone by its next heartbeat, which
  -- still said "draining".
  local net = _netmod()
  pcall(net.sendUndrain, m.address)
  _state.noteUndrain(m.address)
  _state.setManagerState(m.address, "active")
  return true
end

function api.forgetManager(domain_id)
  _requireBound()
  domain_id = tonumber(domain_id)
  if not domain_id then return false, "missing_argument: domain_id" end
  local m = _state.getManagerByDomainId(domain_id)
  if not m then return false, "no_such_domain" end
  -- Offline, or drained with nothing left running: a drained Manager stays
  -- "draining" (it is still there, and undrain brings it back), so this is
  -- the decommission path that used to go through offline.
  local idleDrained = m.state == "draining" and _state.runningOn(m.address) == 0
  if m.state ~= "offline" and not idleDrained then
    return false, "wrong_state: refusing to forget online manager (state=" .. tostring(m.state) ..
                  "); drain first, and wait for its work to finish"
  end
  _state.withLock(function()
    _jobs.onManagerOffline(domain_id, _state)
    _state.forgetManager(m.address)
  end)
  return true
end

-- ============================================================
-- Config
-- ============================================================

-- Keys the operator can tune at runtime. Keys marked restart_required
-- take effect only after `rc restart clusterd`.
local TUNABLE_KEYS = {
  host_thread_budget       = { type = "number", restart_required = false },
  heartbeat_interval       = { type = "number", restart_required = true  },
  heartbeat_degraded_after = { type = "number", restart_required = false },
  heartbeat_offline_after  = { type = "number", restart_required = false },
  scheduler_tick_interval  = { type = "number", restart_required = true  },
  status_snapshot_interval = { type = "number", restart_required = true  },
  heartbeat_sweep_interval = { type = "number", restart_required = true  },
  storage_node_address     = { type = "string", restart_required = false },
}

-- ============================================================
-- Pairing (CLUSTER-6)
-- ============================================================

--- Start a pairing window on the daemon.
--- Returns { code, expires_in } on success, or nil, err.
--- The window is returned as a table rather than as (code, expires_in):
--- the second slot of a `value, err` function is the error slot, and
--- filling it with a number on success meant no caller could read it
--- without already knowing the outcome.
function api.startPairing()
  _requireBound()
  if not _clusterd or not _clusterd.startPairing then
    return nil, "pairing_unsupported"
  end
  local code, expires_at = _clusterd.startPairing()
  return { code = code, expires_in = expires_at - computer.uptime() }
end

--- Close the active pairing window without waiting for expiry.
function api.closePairing()
  _requireBound()
  if not _clusterd or not _clusterd.closePairing then
    return false, "pairing_unsupported"
  end
  _clusterd.closePairing()
  return true
end

--- Inspect the pairing window. Returns { expires_in, paired } if one is
--- open, bare nil if none is (absence, not failure), or nil, err if the
--- daemon has no pairing support at all.
function api.pairingInfo()
  _requireBound()
  if not _clusterd or not _clusterd.pairingInfo then
    return nil, "pairing_unsupported"
  end
  return _clusterd.pairingInfo()
end

function api.getConfig()
  _requireBound()
  local cfg = _clusterd and _clusterd.getConfig and _clusterd.getConfig() or {}
  -- Return a shallow copy so the caller can't mutate the live config.
  local out = {}
  for k, v in pairs(cfg) do out[k] = v end
  return out
end

function api.setConfig(key, value)
  _requireBound()
  local spec = TUNABLE_KEYS[key]
  if not spec then
    return false, "invalid_key: unknown or read-only, " .. tostring(key)
  end
  if spec.type == "number" then
    local n = tonumber(value)
    if not n then return false, "invalid_value: must be numeric" end
    value = n
  elseif spec.type == "string" then
    if type(value) ~= "string" then return false, "invalid_value: must be a string" end
  end
  local cfg = _clusterd and _clusterd.getConfig and _clusterd.getConfig()
  if cfg then cfg[key] = value end
  return true, { restart_required = spec.restart_required }
end

-- ============================================================
-- The CLI's way in (the "cluster" ipc endpoint)
-- ============================================================
-- Every call the CLI may make, and the tier it needs. A name not listed
-- here cannot be reached, so bind and endpoint itself stay out of reach.
-- This is the gate: the `ipc:cluster` capability says which program may
-- knock, and any user can run that program.
local ADMIN, ROOT = 2, 3
local TIER_NAME = { [0] = "GUEST", [1] = "USER", [2] = "ADMIN", [3] = "ROOT" }
local ACCESS = {
  now = ADMIN, status = ADMIN, listManagers = ADMIN, getManager = ADMIN,
  listJobs = ADMIN, getJob = ADMIN, storageStatus = ADMIN, recentEvents = ADMIN,
  getConfig = ADMIN, resultText = ADMIN,
  submit = ROOT, cancelJob = ROOT, retryJob = ROOT, drainManager = ROOT,
  undrainManager = ROOT, forgetManager = ROOT, startPairing = ROOT,
  closePairing = ROOT, pairingInfo = ROOT, setConfig = ROOT,
}

local function allowed(caller, fn)
  local need = ACCESS[fn]
  if not need then return false, "unknown call: " .. tostring(fn) end
  local have = caller.tier or 0
  if have < need then
    return false, string.format("permission denied (need %s, have %s)",
      TIER_NAME[need], TIER_NAME[have] or tostring(have))
  end
  return true
end

--- The endpoint's handler. Answers true then what the call returned, or
--- false and why it was not made, so a CLI can tell the two apart.
--- may(fn) asks without calling: `cluster submit` runs the job file before
--- it can submit it, and must not do that for someone who may not. A yes to
--- "submit" also collects this machine's garbage first: a job file builds
--- long texts (string.rep, table.concat), and those fail on memory that only
--- a collection would free (kernel.hal's reclaim says why).
function api.endpoint(caller, fn, ...)
  if fn == "may" then
    local yes, why = allowed(caller, (...))
    if yes and (...) == "submit" then
      local okH, hal = pcall(require, "kernel.hal")
      if okH and type(hal) == "table" and hal.reclaim then pcall(hal.reclaim) end
    end
    return yes, why
  end
  local ok, why = allowed(caller, fn)
  if not ok then return false, why end
  -- Who asked is known here and only here; a spec cannot name someone else.
  if fn == "submit" and type((...)) == "table" then (...).submitted_by = caller.user end
  return true, api[fn](...)
end

return api
