-- SPDX-License-Identifier: GPL-3.0-or-later
-- Copyright (C) 2026 Discover! Interactive
-- ╔══════════════════════════════════════════════════════════════╗
-- ║  cluster.jobs — Job lifecycle and assignment management      ║
-- ╚══════════════════════════════════════════════════════════════╝
-- Owns the translation from "user-submitted job" to "dispatched
-- assignments." Lives between the API (where jobs come in) and
-- the scheduler (which picks Managers) + net (which delivers
-- assignments).

local computer = require("computer")

local jobs = {}

-- How much an assignment carries inside its packet: its tasks and the job's
-- inputs together, written out. Past this they go to Public storage and the
-- assignment names them (§4.3's tasks_ref and inputs_ref; design principle 5:
-- pointers over payloads once a scratch tier exists). 4 KB, sealed on a
-- machine without a data card, is what the 8192-byte packet has room for.
local INLINE_BUDGET = 4096
-- Of that, what inputs may take while there is a node to hold them. They ride
-- in every assignment of the job, and what they take, its tasks cannot.
local INLINE_INPUTS = 2048

-- Optional collaborators, injected by clusterd (and by tests). Both stay
-- nil on a cluster with no Storage Node, which is the normal case today
-- and MUST behave exactly as it did before: everything stays inline.
local storeRef, serializeRef

function jobs.setStore(store, serialize)
  storeRef, serializeRef = store, serialize
end

-- Assignment sizing heuristic. Chosen to stay comfortably inside the
-- 6 KB effective packet payload even when tasks are modest-size Lua
-- tables. The storage-node fallback (tasks_ref) kicks in for jobs that
-- spill past MAX_TASKS_PER_ASSIGNMENT.
--
-- There is deliberately no "small job" threshold. A MIN_SPLIT = 8 used to
-- sit here with a branch of its own, but the chunking loop already emits
-- a single assignment for anything at or under one chunk, so the branch
-- changed nothing for 1..8 tasks and the constant described a split that
-- never happened for 9..40. Its one real effect was harmful: that branch
-- handed the caller's own `tasks` table to the assignment, aliasing
-- `job.spec.tasks` to `assignment.tasks_inline`, so the tasks_ref swap
-- below would have corrupted the spec kept for retry.
local MAX_TASKS_PER_ASSIGNMENT = 40 -- per §9 / §4.3 (fits < ~5 KB typical)

-- A count cannot promise a size. Forty tasks of 200 bytes each is 8 KB, which
-- no assignment carries, so a job like that went round the scheduler once a
-- second for ever with "Packet too large". A slice is therefore also cut by
-- bytes; with a Storage Node one may run to this. One task alone cannot be
-- cut, so one too big for either is refused at submit (jobs.refusal).
local STORED_SLICE = 5120
local STORED_MOST  = 32 * 1024     -- one task, or the job's inputs, on a node

-- Pieces in one result: 128 KB in pieces of 2000 bytes, more than a Manager sends.
local MAX_RESULT_CHUNKS = 64

-- Retry budgets by policy. "safe" gets multiple attempts because the
-- work is idempotent by declaration; "once" gets exactly one retry;
-- "none" gets zero retries beyond the initial dispatch.
local POLICY_ATTEMPTS = {
  safe = 5,
  once = 2,
  none = 1,
}

local function attemptsFor(policy)
  return POLICY_ATTEMPTS[policy or "safe"] or 1
end

-- An assignment in one of these has a settled outcome: it will not be
-- dispatched again and its result will not change. Everything else
-- ("pending", "running") is still in flight.
local TERMINAL_ASSIGNMENT_STATES = {
  completed = true, failed = true, lost = true, cancelled = true,
}

-- Forward declaration: used inside onResult and later defined below.
local _allAssignmentsTerminal

-- Best-effort log hook; not critical. kernel.log first — bare "log"
-- resolves nowhere on TOS, which made these logs silently vanish.
local log
do
  local okK, mod = pcall(require, "kernel.log")
  if not (okK and mod and mod.info) then okK, mod = pcall(require, "log") end
  if okK and mod and mod.info then log = mod
  else log = { info=function() end, warn=function() end, error=function() end } end
end
local LOG_TAG = "cluster.jobs"

-- ============================================================
-- Job intake
-- ============================================================

-- `v` written out as it travels, or nil if nothing here can do it.
local function written(v)
  local write = serializeRef and (serializeRef.compact or serializeRef.encode)
  if v == nil or not write then return nil end
  local ok, blob = pcall(write, v)
  return ok and type(blob) == "string" and blob or nil
end
local function sizeOf(v) return #(written(v) or "") end

local function haveStore()
  return storeRef ~= nil and storeRef.available ~= nil and storeRef.available() and serializeRef ~= nil
end

--- Why no Manager could ever be sent this job, or nil when one could.
--- `stored`: is there a node to hold what is big (default: ask).
function jobs.refusal(jobSpec, stored)
  if stored == nil then stored = haveStore() end
  local inputs = sizeOf(jobSpec.inputs)
  local most = stored and STORED_MOST or INLINE_BUDGET
  local hint = stored and "" or (" (with a Storage Node, %d)"):format(STORED_MOST)
  if inputs > most then
    return ("inputs_too_large: the job's inputs are %d bytes; the most they can be is %d%s")
      :format(inputs, most, hint)
  end
  -- Without a node the inputs share the packet with the tasks.
  if not stored then most = most - inputs end
  for i, task in ipairs(jobSpec.tasks or {}) do
    local n = sizeOf(task)
    if n > most then
      return ("task_too_large: task %d is %d bytes; the most one can be%s is %d%s")
        :format(i, n, (inputs > 0 and not stored) and " beside this job's inputs" or "", most, hint)
    end
  end
end

-- planAssignments with one answer to "is there a node to hold what is big".
-- nil and why when there is and it did not take something.
local function plan(job_id, jobSpec, stored)
  local tasks = jobSpec.tasks or {}
  local policy = jobSpec.retry_policy or "safe"
  -- What every assignment of this job says.
  local common = {
    job_id             = job_id,
    priority           = jobSpec.priority or 5,
    timeout            = jobSpec.timeout or 0,        -- seconds, for each try; 0 is no limit
    retry_policy       = policy,
    compute_profile    = jobSpec.compute_profile or "mixed",
    storage_preference = jobSpec.storage_preference,
    inputs_inline      = jobSpec.inputs,
    result_sink        = "inline",
    state              = "pending",
    attempts           = 0,
    max_attempts       = attemptsFor(policy),
  }
  local room = INLINE_BUDGET - sizeOf(jobSpec.inputs)

  if stored and room < INLINE_BUDGET - INLINE_INPUTS then
    local kept, err = storeRef.putJob(job_id, "inputs", written(jobSpec.inputs))
    if not kept then return nil, err end
    common.inputs_inline, common.inputs_ref, common.inputs_parts = nil, kept.ref, kept.parts
    common.store_addrs, room = kept.addrs, INLINE_BUDGET
  end
  if jobSpec.result_sink == "public" then
    if stored then
      local grant, err = storeRef.grantResults(job_id)
      if not grant then return nil, err end
      common.result_sink, common.result_pass = "public", grant.pass
      common.store_addrs = grant.addrs
    else
      log.warn(LOG_TAG, ("job %d asks for its results on Public storage and there is none; "
        .. "they come back to the Master, 32 KB each at most"):format(job_id))
    end
  end

  local planned = {}
  local function add(slice)
    local idx = #planned + 1                -- split_index: 1-based, for the logs
    local a = { split_index = idx, tasks_inline = slice }
    for k, v in pairs(common) do a[k] = v end
    local blob = stored and #slice > 0 and written(slice)
    if blob and #blob > room then
      local kept, err = storeRef.putJob(job_id, "tasks/assignment-" .. idx, blob)
      if not kept then return nil, err end
      a.tasks_inline, a.tasks_ref, a.tasks_parts = nil, kept.ref, kept.parts
      a.store_addrs = kept.addrs
    end
    -- The Manager holds no storage config of its own, so it is told which
    -- members have it, in the order to try them. (`store_addr` is what a
    -- Manager before 1.4.0 reads.)
    a.store_addr = a.store_addrs and a.store_addrs[1]
    planned[idx] = a
    return true
  end

  -- Each slice is a fresh table, so no assignment aliases jobSpec.tasks.
  local most = stored and STORED_SLICE or room
  local slice, bytes = {}, 0
  for i = 1, #tasks do
    local n = sizeOf(tasks[i])
    if #slice > 0 and (bytes + n > most or #slice >= MAX_TASKS_PER_ASSIGNMENT) then
      local ok, err = add(slice)
      if not ok then return nil, err end
      slice, bytes = {}, 0
    end
    slice[#slice + 1] = tasks[i]
    bytes = bytes + n
  end
  -- A job with no tasks is legal: one empty assignment runs its lifecycle.
  if #slice > 0 or #tasks == 0 then
    local ok, err = add(slice)
    if not ok then return nil, err end
  end
  return planned
end

--- Cut a job into assignments and put what is too big to send inline on the
--- Public tier. Touches NO cluster state, so it runs outside the state lock:
--- what spills waits on a STORE_PUT round trip to every member that must hold
--- it, and api.submit used to make those waits holding the lock. On three
--- headless machines a 32 KB job held it long enough that the daemon's own
--- result handler gave up ("lock wait timed out") and `cluster submit` never
--- returned.
--- @return a list of assignment tables, not yet recorded (jobs.addPlanned),
---   or nil, err
function jobs.planAssignments(job_id, jobSpec)
  local stored = haveStore()
  local planned, err = plan(job_id, jobSpec, stored)
  if planned then return planned end
  -- A scratch tier that is full or away is no reason to fail a job that can
  -- run without it, and it is the reason when one cannot.
  storeRef.releaseJob(job_id, "")
  if jobs.refusal(jobSpec, false) then
    return nil, "storage_failed: the job needs Public storage, and it said: " .. tostring(err)
  end
  log.warn(LOG_TAG, ("job %d: Public storage did not take it (%s); sending everything inline")
    :format(job_id, tostring(err)))
  return (plan(job_id, jobSpec, false))
end

--- Record planned assignments for a job that already exists. State only,
--- no network: this is the half that belongs under the lock. One save for
--- the lot (state.addAssignments) -- a save per assignment serialized the
--- whole state once per slice, which on a 2 MB Master ran out of memory.
--- @return the new assignment ids
function jobs.addPlanned(job_id, planned, stateRef)
  stateRef = stateRef or require("cluster.state")
  local created = stateRef.addAssignments(job_id, planned) or {}
  log.info(LOG_TAG, string.format("job %d split into %d assignment(s)", job_id, #created))
  return created
end

--- Both halves at once, for a caller that holds no lock or has no network
--- to wait on (tests, and anything with no Public tier configured).
function jobs.splitIntoAssignments(job_id, jobSpec, stateRef)
  return jobs.addPlanned(job_id, assert(jobs.planAssignments(job_id, jobSpec)), stateRef)
end

-- ============================================================
-- Pending queue
-- ============================================================

function jobs.pendingAssignments(stateRef)
  stateRef = stateRef or require("cluster.state")
  local out = {}
  -- Access _data directly; list construction snapshots keys so a
  -- concurrent setAssignmentState from a packet handler doesn't cause
  -- iteration skips.
  for _, job in pairs(stateRef._data.jobs) do
    -- Skip jobs that are themselves terminal.
    if job.state == "pending" or job.state == "running" then
      for _, a in pairs(job.assignments) do
        if a.state == "pending" then out[#out + 1] = a end
      end
    end
  end
  -- Higher priority first, then in the order they came.
  table.sort(out, function(a, b)
    local ap = a.priority or 5
    local bp = b.priority or 5
    if ap ~= bp then return ap > bp end
    return (a.assignment_id or 0) < (b.assignment_id or 0)
  end)
  return out
end

-- ============================================================
-- Dispatch
-- ============================================================

function jobs.dispatch(assignment, managerAddr, stateRef, netRef)
  stateRef = stateRef or require("cluster.state")
  if not netRef then netRef = require("cluster.net") end

  local now = computer.uptime()
  local prior_attempts = assignment.attempts or 0
  local ok_set, set_err = stateRef.setAssignmentState(assignment.job_id, assignment.assignment_id,
    "running", {
      dispatched_at = now,
      assigned_to   = managerAddr,
      attempts      = prior_attempts + 1,
    })
  if not ok_set then
    -- Pass the store's own reason through. It distinguishes no_such_job
    -- from no_such_assignment, and collapsing both into one opaque
    -- string threw away the only diagnosis available at this point.
    log.error(LOG_TAG, "dispatch: setAssignmentState failed for " ..
      tostring(assignment.assignment_id) .. ": " .. tostring(set_err))
    return false, set_err or "state_update_failed"
  end

  -- Mark the parent job "running" the first time one of its assignments
  -- actually leaves the queue.
  local job = stateRef.getJob(assignment.job_id)
  if job and job.state == "pending" then
    stateRef.setJobState(assignment.job_id, "running")
  end

  local ok, err = netRef.sendAssignment(managerAddr, assignment)
  if not ok then
    -- Roll back to pending; the scheduler will pick a different Manager
    -- next tick (or this same one if it was a transient failure).
    -- Too large for a packet is not a transient failure: no Manager can ever
    -- take it, and requeuing would try once a tick for ever.
    if tostring(err):find("too large", 1, true) then
      log.error(LOG_TAG, string.format("asn %d cannot fit in a packet; failing it",
        assignment.assignment_id))
      stateRef.setAssignmentState(assignment.job_id, assignment.assignment_id, "failed", {
        assigned_to = stateRef.CLEAR, attempts = prior_attempts,
        reason = "packet_too_large", completed_at = computer.uptime(),
      })
      if job and _allAssignmentsTerminal(job) then
        jobs.finalizeJob(assignment.job_id, stateRef)
      end
      return false, "packet_too_large"
    end
    log.warn(LOG_TAG, string.format("send failed to %s: %s; requeuing asn %d",
      tostring(managerAddr), tostring(err), assignment.assignment_id))
    -- Roll the attempt back too. A packet that never left the Master is
    -- not an attempt at running the work, and charging it spends the
    -- job's §8.2 redistribution budget on an unreachable Manager: two
    -- failed sends exhaust a "once" job before any Manager has seen it.
    stateRef.setAssignmentState(assignment.job_id, assignment.assignment_id, "pending",
      { assigned_to = stateRef.CLEAR, attempts = prior_attempts })
    return false, "send_failed: " .. tostring(err)
  end

  stateRef.pushEvent("assignment_dispatched", {
    job_id = assignment.job_id,
    assignment_id = assignment.assignment_id,
    manager = managerAddr,
    attempt = assignment.attempts,
  })
  return true
end

-- ============================================================
-- Result handling
-- ============================================================

-- Walk jobs to find the assignment by id. O(n_assignments) but only
-- invoked on the result path. If this becomes a hot path we'll maintain
-- a reverse index in state.
local function _resolveAssignment(stateRef, assignment_id)
  for job_id, job in pairs(stateRef._data.jobs) do
    local a = job.assignments[assignment_id]
    if a then return job_id, a, job end
  end
  return nil
end

--- Is this result still of use: an assignment this Master has, not settled.
function jobs.wantsResult(assignment_id, stateRef)
  local _, a = _resolveAssignment(stateRef or require("cluster.state"), assignment_id)
  return a ~= nil and not TERMINAL_ASSIGNMENT_STATES[a.state]
end

-- Where a Manager says it put a result: job, parts and members, or nothing
-- when that is not a place it was allowed to write.
local function storedOutput(job_id, p)
  local ref, parts = p.output_ref, tonumber(p.output_parts)
  if type(ref) ~= "string" or type(p.output_addrs) ~= "table" or not parts
     or parts < 1 or parts > MAX_RESULT_CHUNKS or #p.output_addrs == 0 or #p.output_addrs > 8
     or ref:sub(1, #("public://job-%d/results/"):format(job_id))
        ~= ("public://job-%d/results/"):format(job_id) then
    return {}
  end
  return { ref = ref, parts = math.floor(parts), addrs = p.output_addrs,
           bytes = tonumber(p.output_bytes) }
end

function jobs.onResult(assignment_id, payload, stateRef, from)
  stateRef = stateRef or require("cluster.state")
  local job_id, a, job = _resolveAssignment(stateRef, assignment_id)
  if not a then
    log.warn(LOG_TAG, "result for unknown assignment " .. tostring(assignment_id))
    return false, "no_such_assignment"
  end
  if TERMINAL_ASSIGNMENT_STATES[a.state] then
    -- §8.6: when a partition heals, both attempts report. Dedupe by
    -- assignment_id and keep whichever landed FIRST. This is not merely
    -- about which output wins: a late "failed" would fall through to the
    -- retry path below and park a *completed* assignment back in
    -- "pending" inside a job that has already finalized — where
    -- pendingAssignments skips it forever, so it is never dispatched and
    -- the job is never re-finalized. A late "ok" is milder but still
    -- re-stamps completed_at, so replay drifts the operator's timings.
    log.warn(LOG_TAG, string.format(
      "duplicate result for asn %d, already %s; keeping the first",
      assignment_id, tostring(a.state)))
    stateRef.pushEvent("assignment_result_duplicate", {
      job_id = job_id, assignment_id = assignment_id,
      kept = a.state, discarded = payload.status or "ok",
    })
    return false, "duplicate_result"
  end
  -- Work that got done counts whoever did it. A failure or a "cancelled"
  -- counts only from the Manager that has the assignment now, about the try
  -- it has now: a timeout cancels one try and queues the next, and the
  -- answer to that cancel used to cancel the next one.
  if payload.status and payload.status ~= "ok" and payload.status ~= "partial"
     and ((from and a.assigned_to ~= from)
       or (payload.attempt and payload.attempt ~= a.attempts)) then
    log.info(LOG_TAG, string.format("asn %d: %s from an earlier try, ignored",
      assignment_id, tostring(payload.status)))
    return false, "stale_result"
  end
  if a.state ~= "running" then
    -- Requeued but not yet re-dispatched, and the original assignee's
    -- result finally arrived. Accept it: that is work recovered, and the
    -- first-wins rule above is about not overturning a settled outcome,
    -- not about refusing one that hasn't settled yet.
    log.info(LOG_TAG, string.format("result for requeued asn %d in state %s; accepting",
      assignment_id, tostring(a.state)))
  end

  local status = payload.status or "ok"
  local newState
  if status == "ok" then
    newState = "completed"
  elseif status == "partial" then
    newState = "completed"   -- still "done"; partials flagged via result
  elseif status == "cancelled" then
    newState = "cancelled"
  else
    newState = "failed"
  end

  local kept = storedOutput(job_id, payload)
  local by = from or a.assigned_to
  local extra = {
    completed_at = computer.uptime(),
    assigned_to  = from,
    result = {
      status        = status,
      output_inline = payload.output_inline,
      output_ref    = kept.ref,
      output_parts  = kept.parts,
      output_addrs  = kept.addrs,
      output_bytes  = kept.bytes,
      errors        = payload.errors,
      stats         = payload.stats,
    },
  }

  stateRef.setAssignmentState(job_id, assignment_id, newState, extra)
  stateRef.pushEvent("assignment_result", {
    job_id = job_id, assignment_id = assignment_id, status = status, manager = by,
  })

  -- Retry failed assignments if policy allows and we haven't burned attempts.
  -- `final`: running it again would end the same way (a result too big).
  if newState == "failed" and job and job.retry_policy ~= "none" and not payload.final then
    if (a.attempts or 0) < attemptsFor(job.retry_policy) then
      stateRef.setAssignmentState(job_id, assignment_id, "pending",
        { assigned_to = stateRef.CLEAR, retry_reason = "failed_result" })
      log.info(LOG_TAG, string.format(
        "retrying asn %d (attempt %d/%d)",
        assignment_id, (a.attempts or 0), attemptsFor(job.retry_policy)))
      return true
    end
  end

  -- If every assignment in the job is terminal, finalize the job.
  if _allAssignmentsTerminal(job) then
    jobs.finalizeJob(job_id, stateRef)
  end
  return true
end

_allAssignmentsTerminal = function(job)
  if not job then return false end
  for _, a in pairs(job.assignments) do
    local st = a.state
    if st == "pending" or st == "running" then return false end
  end
  return true
end

-- Buffer for multi-chunk results, keyed by assignment_id. Entries are
-- { chunks = { [idx] = data }, expected = N, stats = final_stats,
--   last_touch = uptime }. Cleared on assembly or on stale timeout.
local _resultChunkBuffer = {}

local function _gcChunkBuffer()
  local now = computer.uptime()
  for aid, entry in pairs(_resultChunkBuffer) do
    if now - (entry.last_touch or 0) > 300 then
      log.warn(LOG_TAG, "discarding stale chunk buffer for asn " .. tostring(aid))
      _resultChunkBuffer[aid] = nil
    end
  end
end

--! `whole`: the pieces are the entire result payload, serialized -- status,
--! errors and all -- which is what cluster-manager 1.4.2 sends. Without it
--! they are the output alone, and a failure in them could not be told from a
--! success. Nothing sent either before that: a result too big for one packet
--! was never delivered at all.
function jobs.onResultChunk(assignment_id, chunk_idx, chunk_total, data, final_stats, stateRef, whole, from, attempt)
  _gcChunkBuffer()
  chunk_idx, chunk_total = tonumber(chunk_idx), tonumber(chunk_total)
  if type(data) ~= "string" or not chunk_idx or not chunk_total
     or chunk_total < 1 or chunk_total > MAX_RESULT_CHUNKS then
    return false, "malformed_chunk"
  end
  local entry = _resultChunkBuffer[assignment_id]
  -- Another cut of the same result (a second attempt at running it) is a
  -- different set of pieces: never join the two.
  if not entry or entry.expected ~= chunk_total or entry.from ~= from or entry.attempt ~= attempt then
    entry = { chunks = {}, expected = chunk_total, from = from, attempt = attempt,
              last_touch = computer.uptime() }
    _resultChunkBuffer[assignment_id] = entry
  end
  entry.chunks[chunk_idx] = data
  entry.last_touch = computer.uptime()
  if final_stats then entry.stats = final_stats end

  -- Complete? Count by index rather than trusting a running total, so a
  -- retransmitted chunk can't fake a full set while a hole remains.
  local have = 0
  for i = 1, entry.expected do
    if entry.chunks[i] ~= nil then have = have + 1 end
  end
  if have ~= entry.expected then return false, "incomplete" end

  local parts = {}
  for i = 1, entry.expected do parts[i] = entry.chunks[i] end
  local blob = table.concat(parts)
  _resultChunkBuffer[assignment_id] = nil

  if whole then
    local ser = serializeRef or require("kernel.serialize")
    local payload, derr = ser.decode(blob, { maxBytes = #blob })
    if type(payload) ~= "table" then
      -- Every piece is here and this is what they make, so asking for them
      -- again would change nothing: the task ran and its result is lost.
      payload = { status = "failed", final = true, attempt = attempt,
        errors = { "the result arrived but could not be read: " .. tostring(derr) } }
    end
    return jobs.onResult(assignment_id, payload, stateRef, from)
  end

  return jobs.onResult(assignment_id, {
    status = "ok",
    output_inline = blob,
    stats = entry.stats,
  }, stateRef, from)
end

--- A Manager said no. Not an attempt at the work, so it is not charged as
--- one; and that Manager is not asked about this assignment again for a
--- while, or it would be asked every second while another stood idle.
function jobs.onRefused(assignment_id, from, reason, stateRef)
  stateRef = stateRef or require("cluster.state")
  local job_id, a = _resolveAssignment(stateRef, assignment_id)
  if not a then return false, "no_such_assignment" end
  -- Only the Manager it is out with may hand it back.
  if a.state ~= "running" or a.assigned_to ~= from then return false, "wrong_state: not running there" end
  local refused = a.refused or {}
  refused[from] = computer.uptime()
  stateRef.setAssignmentState(job_id, assignment_id, "pending", {
    assigned_to    = stateRef.CLEAR,
    attempts       = math.max(0, (a.attempts or 1) - 1),
    refused        = refused,
    refused_reason = tostring(reason or "no reason given"):sub(1, 120),
    retry_reason   = "manager_rejected",
  })
  return true
end

function jobs.onAssignmentTimeout(assignment_id, stateRef, netRef)
  stateRef = stateRef or require("cluster.state")
  if not netRef then netRef = require("cluster.net") end

  local job_id, a, job = _resolveAssignment(stateRef, assignment_id)
  if not a or a.state ~= "running" then return false, "wrong_state: not running" end

  -- Best-effort cancel the Manager-side work.
  if a.assigned_to then
    pcall(netRef.sendCancel, a.assigned_to, assignment_id, a.attempts)
  end

  stateRef.pushEvent("assignment_timeout", {
    job_id = job_id, assignment_id = assignment_id,
  })

  local policy = job and job.retry_policy or "safe"
  local budget = attemptsFor(policy)
  if policy ~= "none" and (a.attempts or 0) < budget then
    -- Re-queue on a different domain next tick.
    stateRef.setAssignmentState(job_id, assignment_id, "pending", {
      assigned_to = stateRef.CLEAR,
      retry_reason = "timed_out",
    })
    log.info(LOG_TAG, string.format(
      "asn %d timed out, requeued (attempts=%d/%d)",
      assignment_id, (a.attempts or 0), budget))
    return true
  end

  stateRef.setAssignmentState(job_id, assignment_id, "failed", {
    reason = "timed_out",
    completed_at = computer.uptime(),
  })
  if _allAssignmentsTerminal(job) then
    jobs.finalizeJob(job_id, stateRef)
  end
  return true
end

-- An assignment its Manager no longer has: queue it again, or call it lost
-- when its policy or its attempts say that was the last try.
local function _giveBack(stateRef, job_id, aid, a, job, reason)
  local policy = job.retry_policy or "safe"
  if policy ~= "none" and (a.attempts or 0) < attemptsFor(policy) then
    stateRef.setAssignmentState(job_id, aid, "pending", {
      assigned_to = stateRef.CLEAR, retry_reason = reason,
    })
  else
    stateRef.setAssignmentState(job_id, aid, "lost", {
      reason = reason, completed_at = computer.uptime(),
    })
  end
end

--! "Running" is this Master's belief, and nothing ever checked it: a Manager
--! that restarted inside the 30 s before it is called offline, or a result
--! sent while the Master was down, left the job running for ever. Every
--! heartbeat now says which assignments the Manager has in hand, counting a
--! result it has not been able to deliver. One it does not name twice running
--! is not there. A Manager from before 1.4.2 names none; it can still say it
--! is doing nothing at all, which counts after a minute, because reading its
--! tasks from a Storage Node does not show as busy.
--! (test_cluster_stuck_jobs.lua)
function jobs.onHeartbeat(addr, snap, stateRef)
  stateRef = stateRef or require("cluster.state")
  local held, grace = nil, 10
  if type(snap.assignments_running) == "table" then
    held = {}
    for _, id in pairs(snap.assignments_running) do held[id] = true end
  elseif snap.workers_busy == 0 then
    held, grace = {}, 60
  else
    return 0
  end
  local now, gone = computer.uptime(), {}
  for job_id, job in pairs(stateRef._data.jobs) do
    for aid, a in pairs(job.assignments) do
      if a.state == "running" and a.assigned_to == addr then
        if held[aid] or now - (a.dispatched_at or 0) < grace then a.missing = nil
        else
          a.missing = (a.missing or 0) + 1
          if a.missing >= 2 then gone[#gone + 1] = { job_id, aid, a, job } end
        end
      end
    end
  end
  for _, g in ipairs(gone) do
    local job_id, aid, a, job = table.unpack(g)
    a.missing = nil
    log.warn(LOG_TAG, string.format("asn %d is not on %s any more", aid, tostring(addr):sub(1, 8)))
    _giveBack(stateRef, job_id, aid, a, job, "manager_lost_it")
    stateRef.pushEvent("assignment_missing", { job_id = job_id, assignment_id = aid, manager = addr })
    if _allAssignmentsTerminal(job) then jobs.finalizeJob(job_id, stateRef) end
  end
  return #gone
end

function jobs.onManagerOffline(domain_id, stateRef)
  stateRef = stateRef or require("cluster.state")
  local mgr = stateRef.getManagerByDomainId(domain_id)
  if not mgr then return end
  local addr = mgr.address

  -- For every running assignment currently dispatched to this Manager,
  -- either re-queue (retryable) or mark lost.
  local touched = 0
  for job_id, job in pairs(stateRef._data.jobs) do
    for aid, a in pairs(job.assignments) do
      if a.state == "running" and a.assigned_to == addr then
        _giveBack(stateRef, job_id, aid, a, job, "manager_offline")
        touched = touched + 1
      end
    end
  end
  stateRef.pushEvent("manager_offline_reassign", {
    domain_id = domain_id, affected = touched,
  })
  -- Finalize any job whose last in-flight assignment just terminated.
  for job_id, job in pairs(stateRef._data.jobs) do
    if (job.state == "running" or job.state == "pending") and _allAssignmentsTerminal(job) then
      jobs.finalizeJob(job_id, stateRef)
    end
  end
end

-- Does this job keep anything on the Public tier, and are results among it?
local function keeps(job)
  local any, results = false, false
  for _, a in pairs(job.assignments or {}) do
    any = any or a.store_addrs ~= nil
    results = results or (a.result ~= nil and a.result.output_ref ~= nil)
  end
  return any, results
end

--- A job has ended: hand its Public keys back, all but results somebody may
--- still want to read. Those go when the job is forgotten (`everything`).
---
--- This is also the signal a Storage Node cannot produce for itself. §5.1
--- ranks eviction as expired keys, THEN "keys in job-<id>/ where the job has
--- completed", THEN least-recently-used, and a node has no idea a job
--- finished. Best-effort: what is not released expires.
function jobs.releaseStored(job_id, job, everything)
  if not (haveStore() and storeRef.releaseJob) then return false end
  local any, results = keeps(job)
  if not any then return false end
  if everything or not results then return storeRef.releaseJob(job_id, "") end
  for _, name in ipairs({ "tasks/", "inputs", "pass" }) do storeRef.releaseJob(job_id, name) end
  return true
end

--- Keep what jobs still have there: all of a job that is not over, and the
--- results of one that is. clusterd runs this well inside their lifetime.
function jobs.keepStored(stateRef)
  stateRef = stateRef or require("cluster.state")
  if not (haveStore() and storeRef.extendJob) then return 0 end
  local n = 0
  for job_id, job in pairs(stateRef._data.jobs) do
    local any, results = keeps(job)
    if results or (any and (job.state == "pending" or job.state == "running")) then
      storeRef.extendJob(job_id)
      n = n + 1
    end
  end
  return n
end

function jobs.finalizeJob(job_id, stateRef)
  stateRef = stateRef or require("cluster.state")
  local job = stateRef.getJob(job_id)
  if not job then return false, "no_such_job" end

  pcall(jobs.releaseStored, job_id, job)

  local completed, failed, lost, cancelled = 0, 0, 0, 0
  for _, a in pairs(job.assignments) do
    if a.state == "completed" then completed = completed + 1
    elseif a.state == "failed" then failed = failed + 1
    elseif a.state == "lost"   then lost   = lost   + 1
    elseif a.state == "cancelled" then cancelled = cancelled + 1
    end
  end

  local newState
  if cancelled > 0 and completed == 0 and failed == 0 and lost == 0 then
    newState = "cancelled"
  elseif failed == 0 and lost == 0 then
    newState = "done"
  elseif (job.retry_policy or "safe") == "none" then
    newState = "failed"
  else
    -- Retry policy allowed retries but the budget was exhausted.
    newState = (completed > 0) and "done" or "failed"
  end

  stateRef.setJobState(job_id, newState)
  -- Only a failed job can be retried, so only a failed job keeps its spec.
  if newState ~= "failed" and stateRef.dropJobSpec then stateRef.dropJobSpec(job_id) end
  stateRef.pushEvent("job_finalized", {
    job_id = job_id, state = newState,
    completed = completed, failed = failed, lost = lost, cancelled = cancelled,
  })
  log.info(LOG_TAG, string.format(
    "job %d finalized: %s (ok=%d fail=%d lost=%d cancel=%d)",
    job_id, newState, completed, failed, lost, cancelled))
  return true, newState
end

-- Expose internals for tests / introspection.
jobs._internal = {
  MAX_TASKS_PER_ASSIGNMENT = MAX_TASKS_PER_ASSIGNMENT,
  INLINE_BUDGET            = INLINE_BUDGET,
  STORED_MOST              = STORED_MOST,
  POLICY_ATTEMPTS          = POLICY_ATTEMPTS,
  attemptsFor              = attemptsFor,
  resolveAssignment        = _resolveAssignment,
  allAssignmentsTerminal   = function(job) return _allAssignmentsTerminal(job) end,
  chunkBuffer              = _resultChunkBuffer,
}

return jobs
