-- SPDX-License-Identifier: GPL-3.0-or-later
-- Copyright (C) 2026 Discover! Interactive
-- ╔══════════════════════════════════════════════════════════════╗
-- ║  Regression Test: a big job does not wedge the Master          ║
-- ║                                                                ║
-- ║  On three headless machines (Master, Manager, two-member       ║
-- ║  storage pool) a 32 KB job broke a freshly booted Master:      ║
-- ║    * api.submit held the state lock while splitting the job,   ║
-- ║      and splitting writes each oversized slice to the pool and ║
-- ║      waits for every member. The daemon's own result handler   ║
-- ║      waited ~10 s for the lock, then threw ("lock wait timed   ║
-- ║      out"), and `cluster submit` never returned.               ║
-- ║    * every assignment saved the whole state, and the whole     ║
-- ║      state carried the job's full task list (kept for retry),  ║
-- ║      so the saves ran out of memory.                           ║
-- ║  Real api, state, jobs and scheduler, the real serializer,     ║
-- ║  an in-memory filesystem and a Public tier that records        ║
-- ║  whether the lock was held while it was being written to.      ║
-- ╚══════════════════════════════════════════════════════════════╝
-- Run: lua usr/lib/tests/test_cluster_submit_lock.lua   (from TOS-Dev)

local passed, failed = 0, 0
local function test(name, cond, detail)
  if cond then passed = passed + 1; print("  PASS: " .. name)
  else
    failed = failed + 1
    print("  FAIL: " .. name .. (detail ~= nil and ("  (" .. tostring(detail) .. ")") or ""))
  end
end

package.path = "tos/?.lua;tos/?/init.lua;" .. package.path

-- An in-memory filesystem with what state.lua uses.
local files = {}
local memfs = {
  exists = function(p) return files[p] ~= nil end,
  readFile = function(p) return files[p] end,
  writeFile = function(p, data) files[p] = data; return true end,
  remove = function(p) files[p] = nil; return true end,
  rename = function(a, b) files[b] = files[a]; files[a] = nil; return true end,
  makeDirectory = function(p) files[p] = files[p] or "<dir>"; return true end,
}
package.loaded["filesystem"] = memfs
package.loaded["kernel.fs"]  = memfs
local clock = 0
package.loaded["computer"] = { uptime = function() return clock end }
package.loaded["event"] = { on = function() end, interval = function() end,
  timer = function() end, cancelTimer = function() end,
  pull = function() clock = clock + 0.05 end }
package.loaded["kernel.event"] = package.loaded["event"]
local warned = {}
package.loaded["kernel.log"] = { info = function() end, error = function() end,
  warn = function(_, m) warned[#warned + 1] = m end }
package.loaded["log"] = package.loaded["kernel.log"]
package.loaded["cluster.net"] = { sendCancel = function() end }

local serialize = require("kernel.serialize")

local function loadRel(rel)
  for _, b in ipairs({ "../TOS-Extras/cluster/", "TOS-Extras/cluster/" }) do
    local chunk = loadfile(b .. rel)
    if chunk then return chunk() end
  end
end

local state     = loadRel("master-skeleton/lib/cluster/state.lua")
local scheduler = loadRel("master-skeleton/lib/cluster/scheduler.lua")
local jobs      = loadRel("master-skeleton/lib/cluster/jobs.lua")
local api       = loadRel("master-skeleton/lib/cluster/api.lua")
if not (state and scheduler and jobs and api) then
  print("  SKIP: TOS-Extras is not beside TOS-Dev")
  print("Results: 0 passed, 0 failed"); return
end
package.loaded["cluster.state"] = state

state.init("/var/cluster/state.dat")
local saves = 0
local realSave = state.save
state.save = function(...) saves = saves + 1; return realSave(...) end

-- A Public tier that takes every slice, and notes the lock each time.
local puts, heldDuringPut = {}, 0
local store = {
  available = function() return true end,
  address   = function() return "node-a" end,
  tasksKey  = function(job_id, idx) return string.format("job-%d/tasks/assignment-%d", job_id, idx) end,
  put = function(key, blob)
    if state._data._runtime.lock_held then heldDuringPut = heldDuringPut + 1 end
    puts[#puts + 1] = { key = key, size = #blob }
    clock = clock + 1                          -- a round trip takes time
    return { lease_id = "L" .. #puts, members = { "node-a", "node-b" },
             leases = { ["node-a"] = "L" .. #puts } }
  end,
  releaseAll = function() end,
}
jobs.setStore(store, serialize)

local clusterd = { getConfig = function() return { host_thread_budget = 4 } end }
api.bind(state, scheduler, jobs, clusterd)
state.registerManager("mgr-a", { hostname = "mgr", worker_count = 4 })
state.updateManagerHeartbeat("mgr-a", { state = "active", workers_active = 4,
  workers_busy = 0, queue_depth = 0 })

-- 40 tasks of ~800 bytes: about 32 KB, the job from the headless run.
local function bigJob()
  local t = {}
  for i = 1, 40 do t[i] = { code = "return " .. i .. "--" .. string.rep("x", 800) } end
  return { tasks = t }
end

print("=== the lock is free while the Public tier is written ===")
saves = 0
local job_id, err = api.submit(bigJob())
test("the job was submitted", job_id ~= nil, err)
test("its slices went to the Public tier", #puts >= 5, #puts)
test("not one of those writes held the lock", heldDuringPut == 0,
  heldDuringPut .. " of " .. #puts)
test("the lock is released afterwards", state._data._runtime.lock_held == false)
local j = state.getJob(job_id)
local nA = 0
for _ in pairs(j and j.assignments or {}) do nA = nA + 1 end
-- The tail slice (4 tasks, ~3 KB) is under the inline budget and rides in
-- its assignment, as it should; every other slice is a pointer.
local nRef, nInline = 0, 0
for _, a in pairs(j and j.assignments or {}) do
  if a.tasks_ref and a.tasks_ref:find("job%-" .. job_id .. "/tasks/") then nRef = nRef + 1
  elseif a.tasks_inline then nInline = nInline + 1 end
end
test("every stored slice became an assignment naming it", nRef == #puts, nRef .. " vs " .. #puts)
test("...and the small tail stayed inline", nInline == 1 and nA == nRef + 1, nInline)

print("=== a submit saves twice, not once per slice ===")
test("two saves for " .. nA .. " assignments", saves == 2, saves)

print("=== the task list is out of the state record ===")
test("the record keeps no tasks", j.spec.tasks == nil)
test("...but keeps the small fields", j.spec.retry_policy == nil and j.compute_profile == "mixed")
local onDisk = files["/var/cluster/state.dat"] or ""
-- Task 1 went to the Public tier, so its text must not be in the file;
-- before, every save carried all 40 tasks through the record's spec.
test("state.dat holds no stored task's text", not onDisk:find('"return 1--x', 1, true), #onDisk .. " bytes")
test("state.dat is a fraction of the job", #onDisk < 16000, #onDisk .. " bytes")
local specFile = "/var/cluster/specs/" .. job_id .. ".dat"
test("the spec has a file of its own", files[specFile] ~= nil)
local spec = state.jobSpec(job_id)
test("the spec reads back whole", spec and #spec.tasks == 40, spec and #spec.tasks)
test("...task for task", spec and spec.tasks[40].code == bigJob().tasks[40].code)

print("=== a failed job retries from its spec, after a restart too ===")
for aid in pairs(j.assignments) do state.setAssignmentState(job_id, aid, "failed") end
jobs.finalizeJob(job_id, state)
test("the job failed", state.getJob(job_id).state == "failed", state.getJob(job_id).state)
test("a failed job keeps its spec file", files[specFile] ~= nil)
-- A restart: a fresh state module loads state.dat, with no spec in memory.
local state2 = loadRel("master-skeleton/lib/cluster/state.lua")
state2.init("/var/cluster/state.dat")
local okL, how = state2.load("/var/cluster/state.dat")
test("state.dat loads", okL and how == "loaded", tostring(how))
local spec2 = state2.jobSpec(job_id)
test("the spec survives the restart", spec2 and #spec2.tasks == 40)
puts, heldDuringPut = {}, 0
local new_id, rerr = api.retryJob(job_id)
test("retry makes a new job", new_id ~= nil and new_id ~= job_id, rerr)
test("the retry's slices were stored too, lock free", #puts >= 5 and heldDuringPut == 0,
  #puts .. " puts, " .. heldDuringPut .. " under the lock")

print("=== a done or cancelled job lets its spec go ===")
local nj = state.getJob(new_id)
for aid in pairs(nj.assignments) do state.setAssignmentState(new_id, aid, "completed") end
jobs.finalizeJob(new_id, state)
test("the retry finished done", state.getJob(new_id).state == "done")
test("its spec file is gone", files["/var/cluster/specs/" .. new_id .. ".dat"] == nil)
local gone, gerr = state.jobSpec(new_id)
test("asking for it is a coded refusal", gone == nil and tostring(gerr):match("^spec_unavailable"), gerr)

local c_id = api.submit({ tasks = { { code = "return 1" } } })
api.cancelJob(c_id)
test("a cancelled job's spec file is gone", files["/var/cluster/specs/" .. c_id .. ".dat"] == nil)

print("=== a record saved before specs moved out still retries ===")
-- The old shape: the whole spec, tasks and all, inside the record.
local old_id = state.reserveJobId()
state._data.jobs[old_id] = { job_id = old_id, state = "failed", assignments = {},
  submitted_by = "root", spec = { tasks = { { code = "return 'old'" } } } }
local oldSpec = state.jobSpec(old_id)
test("its inline spec is used", oldSpec and oldSpec.tasks[1].code == "return 'old'")

api.unbind()
print()
print(string.format("Results: %d passed, %d failed", passed, failed))
if failed > 0 then print("*** TESTS FAILED ***"); os.exit(1) end
print("All tests passed.")
