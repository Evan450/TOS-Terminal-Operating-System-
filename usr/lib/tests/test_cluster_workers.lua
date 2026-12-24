-- ╔══════════════════════════════════════════════════════════════════╗
-- ║  Regression Test: a Manager and its OpenOS workers stay together  ║
-- ║                                                                    ║
-- ║  A worker registered once and never again, so a Manager that       ║
-- ║  restarted had no workers until somebody restarted each of them.   ║
-- ║  With task_execution = "bridge", which promises that no task code  ║
-- ║  ever runs on the Manager, the second of two tasks ran there. And  ║
-- ║  a worker stuck in one task was handed the next (2026-12-22).      ║
-- ║                                                                    ║
-- ║  The real clusterd, cluster-manager and openos/cluster-worker.lua, ║
-- ║  on the real kernel.net; hardware, and what OpenOS itself offers,  ║
-- ║  come from fixture_lan.lua.                                        ║
-- ╚══════════════════════════════════════════════════════════════════╝
-- Run: lua usr/lib/tests/test_cluster_workers.lua   (from TOS-Dev)

local passed, failed = 0, 0
local function test(name, cond, detail)
  if cond then passed = passed + 1; print("  PASS: " .. name)
  else
    failed = failed + 1
    print("  FAIL: " .. name .. (detail ~= nil and ("  (" .. tostring(detail) .. ")") or ""))
  end
end

-- Beside TOS-Dev here, inside it on the public dev branch.
local CLUSTER = "../TOS-Extras/cluster/"
do
  local inside = io.open("TOS-Extras/cluster/README.md", "rb")
  if inside then inside:close(); CLUSTER = "TOS-Extras/cluster/" end
end
do
  local f = io.open(CLUSTER .. "openos/cluster-worker.lua", "rb")
  if not f then
    print("  SKIP: TOS-Extras is not beside TOS-Dev")
    print("Results: 0 passed, 0 failed"); print("All tests passed."); return
  end
  f:close()
end

local LAN = dofile("usr/lib/tests/fixture_lan.lua")
local PATHS = { CLUSTER .. "master-skeleton/%s.lua", CLUSTER .. "master-skeleton/lib/%s.lua",
  CLUSTER .. "manager-skeleton/usr/lib/%s.lua" }
local MA = "aaaa0000-0000-0000-0000-00000000000a"
local WA = "bbbb0000-0000-0000-0000-00000000000b"
local OA = { "dddd0000-0000-0000-0000-00000000000d", "eeee0000-0000-0000-0000-00000000000e" }
local SECRET = "worker-shared-secret-0123456789"

local function addWorker(lan, i)
  return lan:openos("ow" .. i, OA[i], CLUSTER .. "openos/cluster-worker.lua",
    ("return { domain_id = 0, hostname = 'ow%d', shared_secret = %q }"):format(i, SECRET))
end

local function manager(w)
  w.d = w.require("cluster-manager")
  assert(w.d.start())
  return w
end

-- A Master, a Manager with `cfg`, and `n` workers.
local function cluster(cfg, n)
  local lan = LAN.new({ paths = PATHS })
  local m = lan:node("master", MA)
  local w = lan:node("w1", WA)
  w.disk.put("/etc/cluster-manager.cfg", ([[return { master_address = %q, hostname = "w1",
    worker_bridge_enabled = true, worker_bridge_secret = %q, %s }]]):format(MA, SECRET, cfg))
  lan:trust(m, w)
  m.d, m.api = m.require("clusterd"), m.require("cluster.api")
  assert(m.d.start())
  manager(w)
  local os = {}
  for i = 1, n do os[i] = addWorker(lan, i) end
  lan:run(15)
  -- What each task was sent to, by its code.
  local ran = {}
  lan.filter = function(_, to, data)
    if data:find('"TASK"', 1, true) then ran[#ran + 1] = to end
  end
  return lan, m, w, os, ran
end

local function submit(m, spec) return (assert(m.api.submit(spec))) end
local function finish(lan, m, id, limit)
  local from = lan.clock
  while lan.clock - from < limit do
    local j = m.api.getJob(id)
    if j.state ~= "pending" and j.state ~= "running" then break end
    lan:run(0.25)
  end
  local j = m.api.getJob(id)
  return j.state, j.assignments_list[1], lan.clock - from
end
local function states(w)
  local t = {}
  for _, x in ipairs(w.d.workers()) do t[#t + 1] = x.hostname .. ":" .. x.state end
  table.sort(t)
  return table.concat(t, " ")
end
local function firstError(a)
  local e = a and a.result and a.result.errors
  return type(e) == "table" and tostring(select(2, next(e))) or tostring(e)
end

print("=== a Manager and its OpenOS workers stay together ===")

print("\n-- the Manager restarts --")
do
  local lan, m, w = cluster('worker_bridge_mode = "prefer"', 2)
  test("(two workers registered)", states(w) == "ow1:idle ow2:idle", states(w))
  w = manager(lan:reboot(w, 10))
  lan:run(70)
  test("its workers register again by themselves", states(w) == "ow1:idle ow2:idle", states(w))
  local said = 0
  lan:run(120)
  for _, n in ipairs(lan.nodes) do
    for _, p in ipairs(n.prints or {}) do if p:find("registered as id", 1, true) then said = said + 1 end end
  end
  test("...once, not over and over", said == 4, said)
  local id = submit(m, { tasks = { { code = "return 1" } } })
  test("...and are given work", (finish(lan, m, id, 30)) == "done")
end

print("\n-- a Manager that says no --")
do
  -- The window for new workers has closed: a worker that keeps asking must
  -- not fill its screen with the same refusal.
  local lan = cluster('worker_bridge_bootstrap = 1', 0)
  local o = addWorker(lan, 1)
  lan:run(120)
  local n = 0
  for _, p in ipairs(o.prints) do if p:find("rejected", 1, true) then n = n + 1 end end
  test("the same refusal is printed once", n == 1, n)
end

print("\n-- task_execution = \"bridge\": nothing runs on the Manager --")
do
  local lan, m, _, _, ran = cluster('task_execution = "bridge"', 1)
  local tasks = {}
  for i = 1, 6 do tasks[i] = { code = "return " .. i } end
  local id = submit(m, { tasks = tasks })
  local state, _, took = finish(lan, m, id, 60)
  test("six tasks and one worker: all six run", state == "done", state)
  test("...on the worker, every one", #ran == 6, #ran)
  test("...one after another without long gaps", took < 10, took)

  local a
  id = submit(m, { retry_policy = "none", tasks = { { code = "--" .. ('"'):rep(1000) .. ("x"):rep(1200) .. "\nreturn 1" } } })
  state, a = finish(lan, m, id, 60)
  test("a large task full of quotes fits a worker's frame", state == "done",
    state .. ": " .. firstError(a))
end
do
  local lan, m, w, os, ran = cluster('task_execution = "bridge"', 0)
  local id = submit(m, { tasks = { { code = "return 1" } } })
  lan:run(20)
  local a = m.api.getJob(id).assignments_list[1]
  test("with no worker at all the assignment is refused, and waits", a.state == "pending" and #ran == 0, a.state)
  test("...and the Master is told why", tostring(a.refused_reason):find("worker", 1, true) ~= nil,
    a.refused_reason)
  os[1] = addWorker(lan, 1)
  local state = finish(lan, m, id, 120)
  test("...until a worker comes", state == "done" and #ran == 1, state)

  -- The only worker goes away with two tasks waiting for it.
  id = submit(m, { retry_policy = "none", tasks = { { code = "return 1" }, { code = "return 2" }, { code = "return 3" } } })
  for _ = 1, 40 do
    if #ran > 1 then break end
    lan:run(0.05)
  end
  os[1].up = false
  local took
  state, a, took = finish(lan, m, id, 400)
  test("when the last worker is gone the tasks fail and say so", state ~= "running"
    and firstError(a) ~= "nil", state .. ": " .. firstError(a) .. " after " .. took .. " s")
  test("...none of them having run here", (function()
    for _, v in pairs(a.result and a.result.output_inline or {}) do if v == 2 or v == 3 then return false end end
    return true
  end)())
  test("(the Manager is still there)", w.d.status().registered)
end

print("\n-- a worker that is stuck --")
do
  local lan, m, w, os = cluster('worker_bridge_mode = "prefer", task_timeout_seconds = 5', 2)
  -- It has the task and says nothing more: a loop that never ends, on a
  -- machine that cannot interrupt one.
  local id = submit(m, { retry_policy = "none", tasks = { { code = "return 1", via_bridge = true } } })
  local stuck
  lan.filter = function(from, to, data)
    if data:find('"TASK"', 1, true) and not stuck then stuck = to end
    if from.addr == stuck then return false end
  end
  local _, a = finish(lan, m, id, 60)
  test("its task times out", firstError(a):find("timed out", 1, true) ~= nil, firstError(a))
  test("...and it is not called idle", states(w):find("unresponsive", 1, true) ~= nil, states(w))
  local ids = {}
  for i = 1, 4 do ids[i] = submit(m, { retry_policy = "none", tasks = { { code = "return 1" } } }); lan:run(2) end
  local done = 0
  for _, x in ipairs(ids) do if finish(lan, m, x, 30) == "done" then done = done + 1 end end
  test("the next tasks go to the other one", done == 4, done .. " of 4")
  stuck = ""
  lan:run(30)
  test("when it answers again it is idle again", states(w) == "ow1:idle ow2:idle", states(w))
  test("(two workers)", #os == 2)
end
do
  -- A worker's answer that cannot be sent is as final as the Manager's own.
  local lan, m = cluster('worker_bridge_mode = "prefer"', 1)
  local id = submit(m, { tasks = { { code = "return ('x'):rep(100000)" } } })
  local state, a = finish(lan, m, id, 120)
  test("a result too big to send is not asked for again", state == "failed" and a.attempts == 1,
    state .. ", " .. tostring(a.attempts) .. " tries: " .. firstError(a))
end

print()
print(string.format("Results: %d passed, %d failed", passed, failed))
if failed > 0 then print("*** TESTS FAILED ***"); os.exit(1)
else print("All tests passed.") end
