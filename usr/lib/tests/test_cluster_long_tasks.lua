-- ╔══════════════════════════════════════════════════════════════════╗
-- ║  Regression Test: a cluster task may take its time                ║
-- ║                                                                    ║
-- ║  OpenComputers allows a machine 5 seconds of work without a pause. ║
-- ║  A Manager ran all the tasks of an assignment, up to 40, in one    ║
-- ║  go, so they shared those 5 seconds: twelve tasks of one second    ║
-- ║  each came back as five results and seven failures. And a task     ║
-- ║  had no way to pause, so nothing longer could run at all, and the  ║
-- ║  machine heard no key, packet or cancel meanwhile (2026-12-25).    ║
-- ║                                                                    ║
-- ║  Real clusterd, cluster-manager and openos/cluster-worker.lua. The ║
-- ║  machine's clock runs while a task calls math.work(seconds).       ║
-- ╚══════════════════════════════════════════════════════════════════╝
-- Run: lua usr/lib/tests/test_cluster_long_tasks.lua   (from TOS-Dev)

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
local OA = "dddd0000-0000-0000-0000-00000000000d"
local SECRET = "worker-shared-secret-0123456789"

local lan = LAN.new({ paths = PATHS })
math.work = function(s) return lan:work(s) end
local m, w = lan:node("master", MA), lan:node("w1", WA)
w.disk.put("/etc/cluster-manager.cfg", ([[return { master_address = %q, hostname = "w1",
  worker_bridge_enabled = true, worker_bridge_secret = %q }]]):format(MA, SECRET))
lan:trust(m, w)
m.d, m.api, w.d = m.require("clusterd"), m.require("cluster.api"), w.require("cluster-manager")
assert(m.d.start()); assert(w.d.start())
local ow = lan:openos("ow1", OA, CLUSTER .. "openos/cluster-worker.lua",
  ("return { domain_id = 0, hostname = 'ow1', shared_secret = %q }"):format(SECRET))
lan:run(15)
assert(#w.d.workers() == 1, "the worker did not register")

local function submit(spec) return (assert(m.api.submit(spec))) end
local function job(id)
  local j = m.api.getJob(id)
  local r = j.assignments_list[1].result or {}
  return j, r.output_inline or {}, r.errors or {}
end
local function ended(id) local s = job(id).state return s ~= "pending" and s ~= "running" end
-- Until it ends, or `limit` seconds. Returns how long it took.
local function finish(id, limit)
  local from = lan.clock
  while not ended(id) and lan.clock - from < limit do lan:run(0.25) end
  return lan.clock - from
end
local function count(t) local n = 0 for _ in pairs(t) do n = n + 1 end return n end
local function many(n, code) local t = {} for i = 1, n do t[i] = { code = code, input = i } end return t end

print("=== a cluster task may take its time ===")

print("\n-- many short ones on the Manager --")
do
  local id = submit({ retry_policy = "none",
    tasks = many(12, "math.work(1) return _input * 2") })
  finish(id, 60)
  local j, out, errs = job(id)
  test("twelve tasks of a second each all give their result",
    #j.assignments_list == 1 and count(errs) == 0 and out[1] == 2 and out[12] == 24,
    ("%s: %d results, %d errors: %s"):format(j.state, count(out), count(errs), tostring(errs[6])))
end
do
  local id = submit({ retry_policy = "none", tasks = {
    { code = "return 'before'" }, { code = "math.work(6) return 1" }, { code = "math.work(1) return 'after'" } } })
  finish(id, 60)
  local _, out, errs = job(id)
  test("one that does not pause fails alone", out[1] == "before" and out[3] == "after" and out[2] == nil
    and tostring(errs[2]):find("pause()", 1, true) ~= nil, tostring(errs[2]) .. " / " .. tostring(errs[3]))
end

print("\n-- one that takes a minute, and pauses --")
local LONG = "local s = 0 for i = 1, 240 do math.work(0.25) s = s + 1 pause() end return s"
for _, where in ipairs({ "the Manager", "a worker" }) do
  local id = submit({ retry_policy = "none", tasks = { { code = LONG, via_bridge = where == "a worker" } } })
  local took = finish(id, 300)
  local _, out, errs = job(id)
  test(("on %s it ends with its result"):format(where), out[1] == 240 and took >= 60,
    ("%s after %.0f s: %s"):format(tostring(out[1]), took, tostring(errs[1])))
end

print("\n-- one that never thinks of pausing --")
-- TOS puts countdowns in its loops (kernel.instrument); OpenOS cannot.
do
  local FORGOT = "local s = 0 for i = 1, 60 do math.work(0.25) s = s + 1 end return s"
  local id = submit({ retry_policy = "none", tasks = { { code = FORGOT } } })
  local took = finish(id, 120)
  local _, out, errs = job(id)
  test("on the Manager it ends with its result", out[1] == 60 and took >= 15,
    ("%s after %.0f s: %s"):format(tostring(out[1]), took, tostring(errs[1])))
  id = submit({ retry_policy = "none", tasks = { { code = "while true do math.work(0.05) end" } } })
  lan:run(12)
  local short = submit({ retry_policy = "none", tasks = { { code = "return 'quick'" } } })
  took = finish(short, 40)
  test("an endless one does not hold up a short one", select(2, job(short))[1] == "quick" and took < 15, took)
  m.api.cancelJob(id)
  took = finish(id, 60)
  test("...and a cancel ends it", job(id).state == "cancelled" and took < 5, job(id).state .. " " .. took)
  id = submit({ retry_policy = "none",
    tasks = { { code = "local function f() math.work(0.05) return f() end return f()" } } })
  lan:run(12)
  m.api.cancelJob(id)
  took = finish(id, 60)
  test("one that only calls itself is ended too", job(id).state == "cancelled" and took < 5, job(id).state .. " " .. took)
  id = submit({ retry_policy = "none", tasks = { { code = "local t = {} for i = 1, 30 do t[i] = -i end "
    .. "table.sort(t, function(a, b) for i = 1, 2 do math.work(0.01) end return a < b end) return t[1]" } } })
  finish(id, 60)
  test("a sort with a slow comparison still sorts", select(2, job(id))[1] == -30, tostring(select(3, job(id))[1]))
  lan:run(2)
  test("the Manager is free after all that", w.d.status().workers_busy == 0, w.d.status().workers_busy)
  test("and says it can end a task that never pauses", w.d.status().cancel_midtask == true)
end

print("\n-- what goes on meanwhile --")
do
  local long = submit({ retry_policy = "none", tasks = { { code = LONG } } })
  lan:run(30)
  local seen
  for _, x in ipairs(m.api.listManagers()) do seen = x end
  local ago = lan.clock - m.booted - seen.last_heartbeat
  test("the Master goes on hearing from the Manager", ago <= 11, ago)
  local short = submit({ retry_policy = "none", tasks = { { code = "return 'quick'" } } })
  local took = finish(short, 40)
  local _, out = job(short)
  test("a short job does not wait for a long one to end", out[1] == "quick" and not ended(long) and took < 15, took)
  m.api.cancelJob(long)
  took = finish(long, 60)
  test("a cancel ends it where it is", job(long).state == "cancelled" and took < 5, job(long).state .. " " .. took)
  lan:run(2)
  test("...and the Manager is free", w.d.status().workers_busy == 0, w.d.status().workers_busy)
end
do
  local id = submit({ retry_policy = "none", timeout = 8, tasks = { { code = "while true do math.work(0.25) pause() end" } } })
  local took = finish(id, 120)
  test("the job's own time limit ends one that never would", ended(id) and took < 30, job(id).state .. " " .. took)
end
do
  local FOREVER = "while true do math.work(0.25) pause() end"
  local id = submit({ retry_policy = "none", tasks = { { code = FOREVER, via_bridge = true } } })
  lan:run(45)
  local first = w.d.workers()[1]
  test("a worker is not given up on while it pauses", not ended(id) and first.state == "busy", first.state)
  m.api.cancelJob(id)
  local took = finish(id, 60)
  lan:run(2)
  test("a cancel frees the worker", job(id).state == "cancelled" and took < 5 and w.d.workers()[1].state == "idle",
    job(id).state .. " " .. took .. " " .. w.d.workers()[1].state)
  id = submit({ retry_policy = "none", tasks = { { code = "return 'next'", via_bridge = true } } })
  took = finish(id, 60)
  local _, out = job(id)
  test("...and it takes the next task at once", out[1] == "next" and took < 10, tostring(out[1]) .. " " .. took)

  submit({ retry_policy = "none", tasks = { { code = FOREVER, via_bridge = true } } })
  lan:run(5)
  ow.queue[#ow.queue + 1] = { "interrupted" }
  lan:run(3)
  test("^C ends the worker in the middle of a task", coroutine.status(ow.main) == "dead"
    and ow.prints[#ow.prints]:find("shut down", 1, true) ~= nil, ow.prints[#ow.prints])
end
test("no machine went on working past its limit", not w.lost and not ow.lost)
math.work = nil

print()
print(string.format("Results: %d passed, %d failed", passed, failed))
if failed > 0 then print("*** TESTS FAILED ***"); os.exit(1)
else print("All tests passed.") end
