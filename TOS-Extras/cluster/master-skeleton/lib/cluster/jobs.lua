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

-- How much serialized task data still travels INSIDE the assignment
-- packet. Past this the slice goes to Public storage and the assignment
-- carries a pointer instead (§4.3's tasks_ref escape hatch, and design
-- principle 5: pointers over payloads once a scratch tier exists).
-- 4 KB leaves room for the rest of the assignment inside the 8192-byte
-- packet ceiling.
local INLINE_TASK_BUDGET = 4096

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
-- fits neither an assignment nor a STORE_PUT, so a job like that went round
-- the scheduler once a second for ever with "Packet too large". A slice is
-- therefore also cut by bytes. With a Storage Node one may run to this; the
-- part over INLINE_TASK_BUDGET is what spills. One task alone cannot be cut,
-- so anything bigger is refused at submit (jobs.oversizedTask).
local STORED_TASK_BUDGET = 5120

-- Pieces in one result. A Manager stops at 64 KB in pieces of 2000 bytes.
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

-- Bytes one task takes on the wire, or nil if nothing here can measure it.
local function taskBytes(task)
  if not (serializeRef and serializeRef.encode) then return nil end
  local ok, blob = pcall(serializeRef.encode, task)
  return ok and type(blob) == "string" and #blob or nil
end

--- The first task too big for any packet: its index and size, or nil.
function jobs.oversizedTask(jobSpec)
  if type(jobSpec) ~= "table" or type(jobSpec.tasks) ~= "table" then return nil end
  for i, task in ipairs(jobSpec.tasks) do
    local n = taskBytes(task)
    if n and n > STORED_TASK_BUDGET then return i, n, STORED_TASK_BUDGET end
  end
end

--- Cut a job into assignments and put any slice too big to send inline on
--- the Public tier. Touches NO cluster state, so it runs outside the state
--- lock: a slice that spills waits on a STORE_PUT round trip to every
--- member that must hold it, and api.submit used to make those waits
--- holding the lock. On three headless machines a 32 KB job held it long
--- enough that the daemon's own result handler gave up ("lock wait timed
--- out") and `cluster submit` never returned.
--- @return a list of assignment tables, not yet recorded (jobs.addPlanned)
function jobs.planAssignments(job_id, jobSpec)
  local tasks = jobSpec.tasks or {}
  local n_tasks = #tasks
  local compute_profile = jobSpec.compute_profile or "mixed"
  local retry_policy    = jobSpec.retry_policy or "safe"
  local deadline        = jobSpec.deadline or 0
  local priority        = jobSpec.priority or 5
  local storage_pref    = jobSpec.storage_preference
  local result_sink     = jobSpec.result_sink or "inline"

  -- Decide where a slice's tasks live. Returns (inline, ref, lease).
  -- Falls back to inline on ANY failure -- a scratch tier that is absent,
  -- full or unreachable must never turn into a failed job, only into a
  -- bigger packet.
  local function placeTasks(slice, idx)
    if #slice == 0 then return slice, nil, nil end
    if not (storeRef and storeRef.available and storeRef.available()) then
      return slice, nil, nil
    end
    if not (serializeRef and serializeRef.encode) then return slice, nil, nil end
    local okEnc, blob = pcall(serializeRef.encode, slice)
    if not okEnc or type(blob) ~= "string" or #blob <= INLINE_TASK_BUDGET then
      return slice, nil, nil
    end
    local key = storeRef.tasksKey(job_id, idx)
    local ack, err = storeRef.put(key, blob)
    if not ack then
      log.warn(LOG_TAG, string.format(
        "job %d slice %d: %d bytes but Public write failed (%s); staying inline",
        job_id, idx, #blob, tostring(err)))
      return slice, nil, nil
    end
    log.info(LOG_TAG, string.format(
      "job %d slice %d: %d bytes -> %s", job_id, idx, #blob, key))
    return nil, "public://" .. key, ack
  end

  local function mkAssignment(task_slice, idx)
    local inline, ref, ack = placeTasks(task_slice, idx)
    -- The Manager reads a pointer back from the node, so it needs to be told
    -- which node. It holds no storage config of its own. From a storage
    -- POOL the slice is on two members (cluster.placement), and the
    -- Manager is told both, in the order to try them: a member that is
    -- down must cost a retry, not the assignment.
    local members = ack and ack.members
    return {
      job_id          = job_id,
      priority        = priority,
      deadline        = deadline,
      retry_policy    = retry_policy,
      compute_profile = compute_profile,
      storage_preference = storage_pref,
      tasks_inline    = inline,         -- nil when the slice went to Public
      tasks_ref       = ref,
      tasks_lease     = ack and ack.lease_id, -- needed to release it at finalize
      tasks_leases    = ack and ack.leases,   -- a pool's: one lease per member
      store_addr      = ref and ((members and members[1])
                          or (storeRef.address and storeRef.address())) or nil,
      store_addrs     = ref and members or nil,
      inputs_inline   = jobSpec.inputs, -- only safe to copy when small
      inputs_ref      = jobSpec.inputs_ref,
      result_sink     = result_sink,
      result_prefix   = result_sink == "public"
                        and string.format("public://job-%d/results/", job_id) or nil,
      split_index     = idx,            -- 1-based for log readability
      state           = "pending",
      attempts        = 0,
      max_attempts    = attemptsFor(retry_policy),
    }
  end

  local planned = {}

  if n_tasks == 0 then
    -- Jobs with zero tasks are still legal — treat as a single empty
    -- assignment so the lifecycle still runs (useful for testing and
    -- for jobs that compute inputs on the Manager side). This case does
    -- need its own branch: the loop below never runs and the tail sees an
    -- empty slice, so it would create no assignment at all.
    planned[1] = mkAssignment({}, 1)
  else
    -- Chunk into MAX_TASKS_PER_ASSIGNMENT-sized pieces. A job at or under
    -- one chunk falls out of the tail as a single assignment, which is
    -- why there is no small-job branch — see the note on sizing above.
    -- Each slice is a fresh table, so no assignment aliases jobSpec.tasks.
    local haveStore = storeRef and storeRef.available and storeRef.available()
    local byteLimit = haveStore and STORED_TASK_BUDGET or INLINE_TASK_BUDGET
    local slice, bytes = {}, 0
    local idx = 1
    local function flush()
      planned[#planned + 1] = mkAssignment(slice, idx)
      slice, bytes = {}, 0
      idx = idx + 1
    end
    for i = 1, n_tasks do
      local n = taskBytes(tasks[i]) or 0
      if #slice > 0 and bytes + n > byteLimit then flush() end
      slice[#slice + 1] = tasks[i]
      bytes = bytes + n
      if #slice >= MAX_TASKS_PER_ASSIGNMENT then flush() end
    end
    if #slice > 0 then flush() end
  end
  return planned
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
  return jobs.addPlanned(job_id, jobs.planAssignments(job_id, jobSpec), stateRef)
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
  -- Priority order: higher priority first, then older deadline first
  -- (jobs with a real deadline run ahead of deadline=0 jobs).
  table.sort(out, function(a, b)
    local ap = a.priority or 5
    local bp = b.priority or 5
    if ap ~= bp then return ap > bp end
    local ad = (a.deadline and a.deadline > 0) and a.deadline or math.huge
    local bd = (b.deadline and b.deadline > 0) and b.deadline or math.huge
    if ad ~= bd then return ad < bd end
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
    -- take it, and requeuing would try once a tick for ever. It has already
    -- been cut to fit, so this is a job whose `inputs` ride every assignment.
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
  -- it has now: a deadline cancels one try and queues the next, and the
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

  local extra = {
    completed_at = computer.uptime(),
    assigned_to  = from,
    result = {
      status        = status,
      output_inline = payload.output_inline,
      output_ref    = payload.output_ref,
      errors        = payload.errors,
      stats         = payload.stats,
    },
  }

  stateRef.setAssignmentState(job_id, assignment_id, newState, extra)
  stateRef.pushEvent("assignment_result", {
    job_id = job_id, assignment_id = assignment_id, status = status,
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
      retry_reason = "deadline_exceeded",
    })
    log.info(LOG_TAG, string.format(
      "asn %d timed out, requeued (attempts=%d/%d)",
      assignment_id, (a.attempts or 0), budget))
    return true
  end

  stateRef.setAssignmentState(job_id, assignment_id, "failed", {
    reason = "deadline_exceeded",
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

--- Hand the job's Public keys back.
---
--- This is also the signal a Storage Node cannot produce for itself.
--- §5.1 ranks eviction as: expired keys, THEN "keys in job-<id>/ where
--- the job has completed", THEN least-recently-used. A storage node has
--- no idea a job finished -- storage-spec-draft.md §9 records tier 2 as
--- unimplemented for exactly that reason, and says the signal has to be
--- a STORE_RELEASE from the Master at finalize time. This is it.
---
--- Best-effort throughout: a release that fails leaves a key that will
--- expire on its own TTL anyway (§5, default 1 h), so nothing here is
--- allowed to affect whether the job finalizes.
local function releasePublicKeys(job_id, job)
  if not (storeRef and storeRef.available and storeRef.available()) then return 0 end
  local released = 0
  for _, a in pairs(job.assignments or {}) do
    if a.tasks_ref and a.tasks_lease then
      local key = a.tasks_ref:gsub("^public://", "")
      --! A pool write has a lease on EACH member, and a lease is only
      --! good where it was issued (storage-spec §10, answer 4). Releasing
      --! the first one alone would leave the replica to its TTL.
      local ok
      if type(a.tasks_leases) == "table" and storeRef.releaseAll then
        ok = pcall(storeRef.releaseAll, key, a.tasks_leases)
      else
        ok = pcall(storeRef.release, key, a.tasks_lease, a.store_addr)
      end
      if ok then released = released + 1 end
    end
  end
  if released > 0 then
    log.info(LOG_TAG, string.format("job %d: released %d Public key(s)",
      job_id, released))
  end
  return released
end

function jobs.finalizeJob(job_id, stateRef)
  stateRef = stateRef or require("cluster.state")
  local job = stateRef.getJob(job_id)
  if not job then return false, "no_such_job" end

  pcall(releasePublicKeys, job_id, job)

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
  INLINE_TASK_BUDGET       = INLINE_TASK_BUDGET,
  releasePublicKeys        = function(...) return releasePublicKeys(...) end,
  POLICY_ATTEMPTS          = POLICY_ATTEMPTS,
  attemptsFor              = attemptsFor,
  resolveAssignment        = _resolveAssignment,
  allAssignmentsTerminal   = function(job) return _allAssignmentsTerminal(job) end,
  chunkBuffer              = _resultChunkBuffer,
}

return jobs
