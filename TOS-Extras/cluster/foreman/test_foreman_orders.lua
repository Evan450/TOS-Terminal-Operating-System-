-- SPDX-License-Identifier: GPL-3.0-or-later
-- Copyright (C) 2026 Discover! Interactive
-- ╔══════════════════════════════════════════════════════════════╗
-- ║  Test: the Foreman's work orders, jobs and schedules         ║
-- ╚══════════════════════════════════════════════════════════════╝
-- The real service and program over the real cluster api, state, jobs and
-- scheduler; the Managers are played. test_foreman_lan.lua in the base
-- suite runs an order on a real Manager.
-- Run: lua cluster/foreman/test_foreman_orders.lua   (from the TOS-Extras root)

local F = dofile("cluster/foreman/fixture_foreman.lua")
local test = F.test
--- `what` is in the text, wherever its lines were broken.
local function has(text, what) return (tostring(text):gsub("\n%s*", " ")):find(what, 1, true) ~= nil end

--- Play an assignment: run its tasks for real, and say it took `secs`.
local secs = 20
local C = F.cluster({ run = function(a)
  local outs, errs = {}, nil
  for i, t in ipairs(a.tasks_inline) do
    local env = { _input = t.input, pause = function() end, error = error, tostring = tostring, string = string, math = math }
    local ok, v = pcall(assert(load(t.code, "=task", "t", env)))
    if ok then outs[i] = v else errs = errs or {}; errs[i] = v end
  end
  return type(secs) == "function" and secs(a) or secs, outs, errs
end })
C.manager("mgr-a", 2)

local M = F.service({ cluster = C })
assert(M.started, M.why)
M.disk.put("/usr/share/foreman-orders/count-primes.lua", F.read(F.PKG .. "usr/share/foreman-orders/count-primes.lua"))
local root, bob, ann = M.login("root", 3), M.login("bob", 2), M.login("ann", 2, "screen 2")
root.run("enroll bob role=work", { "apples-and", "apples-and" })
root.run("enroll ann role=watch", { "seven-pears", "seven-pears" })
bob.run("sign-on", { "apples-and" })
ann.run("sign-on", { "seven-pears" })
local out, code

print("=== what can be started ===")
out = ann.run("orders")
test("the order that ships reads", has(out, "count-primes: Count the primes") and has(out, "n=100 to 20000000 (200000)"), out)
local function add(name, text)
  M.disk.put("/home/x/" .. name .. ".lua", text)
  return root.run("orders add /home/x/" .. name .. ".lua")
end
out, code = bob.run("orders add /usr/share/foreman-orders/count-primes.lua mine")
test("only root adds an order", code == 1 and has(out, "Only root"), out)
out, code = add("greet", [==[
-- a comment with [[ in it, and task = 1
return { description = "says hello",
  params = { who = { type = "text", max = 20 }, loud = { type = "bool", default = false },
             how = { type = "choice", choices = { "warm", "cold" }, default = "warm" } },
  task = [=[
    local list = {} list[1] = _input.who
    return _input.how .. " hello " .. list[1] .. (_input.loud and "!" or "")
  ]=] }]==])
test("root adds one", code == 0 and has(out, "greet was added"), out)
out, code = add("bad", 'return { task = os.remove("/init.lua") }')
test("the file is data: a call in it is not run, it is refused", code == 1 and has(out, "does not read as data"), out)
out, code = add("bad", 'return { task = "return (" }')
test("a body that does not compile is refused", code == 1 and has(out, "its task"), out)
out, code = add("bad", 'return { params = { n = { type = "int" } }, task = "return 1" }')
test("a number without bounds is refused", code == 1 and has(out, "min and max"), out)
out, code = add("bad", 'return { params = { n = { type = "int", min = 1, max = 5, default = 9 } }, task = "return 1" }')
test("a default outside its bounds is refused", code == 1, out)
out, code = root.run("orders add /home/x/greet.lua ../../etc/x")
test("a name cannot be a path", code == 1 and has(out, "small letters"), out)

print("=== starting one ===")
out, code = ann.run("start count-primes")
test("watch may not start work", code == 1 and has(out, "needs the role work"), out)
out, code = bob.run("start count-primes n=1000 parts=3")
test("work may", code == 0 and has(out, "Job 1: count-primes n=1000 parts=3. On manager 1."), out)
test("...and nothing is claimed about how long it takes yet", not has(out, "about"), out)
local e
for _, x in ipairs(M.log()) do if x.verb == "start" and x.answer == "done" then e = x end end
test("the log says who started what", e and e.who == "bob" and has(e.what, "job 1: count-primes n=1000 parts=3"), e and e.what)
test("the cluster's own list says so too", C.api.getJob(1).submitted_by == "foreman:bob")
out = ann.run("jobs")
test("jobs: running", has(out, "1 count-primes n=1000 parts=3: running for") and has(out, "(bob)"), out)
M.pass(30)
out = ann.run("jobs 1")
local sum = 0
for _, v in ipairs(C.api.getJob(1).assignments_list[1].result.output_inline) do sum = sum + v end
test("the example counts right: 168 primes to 1000", sum == 168, sum)
test("jobs ID: how long it took, where, and what the tasks answered", has(out, "done after") and has(out, "manager 1")
  and has(out, "1: "), out)
e = nil
for _, x in ipairs(M.log()) do if x.verb == "job" then e = x end end
test("its end is in the log, with whose it was", e and e.answer == "done" and e.who == "bob" and has(e.what, "manager 1"), e and e.what)
for _, case in ipairs({
  { "start nothing-like-it", "There is no order called" }, { "start ../../../etc/passwd", "There is no order called" },
  { "start count-primes m=4", "has no parameter 'm'; it has n, parts" }, { "start count-primes n=5", "n is 100 to 20000000" },
  { "start count-primes n=1e3.5", "whole number" }, { "start count-primes n=nan", "whole number" },
  { "start greet", "needs who=" }, { "start greet who=me how=rude", "how is one of: warm, cold" },
  { "start greet who=abcdefghijklmnopqrstuvwxyz", "at most 20" }, { "start count-primes 1000", "name=value" } }) do
  out, code = bob.run(case[1])
  test("refused: " .. case[1], code == 1 and has(out, case[2]), out)
end
bob.run('start greet who="..os.exit()..[[ loud=yes')
M.pass(30)
test("text is a value, never part of the code", C.api.getJob(2).assignments_list[1].result.output_inline[1]
  == 'warm hello "..os.exit()..[[!', C.api.getJob(2).assignments_list[1].result.output_inline[1])

print("=== stopping ===")
secs = 500
bob.run("start count-primes")
root.run("enroll carl role=work", { "nine-lemons", "nine-lemons" })
local carl = M.login("bob", 2, "screen 5")
carl.run("sign-on carl", { "nine-lemons" })
out, code = carl.run("stop 3")
test("somebody else's job needs manage", code == 1 and has(out, "Job 3 is bob's"), out)
root.run("enroll carl role=manage", { "" })
out, code = carl.run("stop 3")
test("...and manage may", code == 0 and has(out, "Job 3 was stopped") and C.api.getJob(3).state == "cancelled", out)
M.pass(5)
out = ann.run("jobs 3")
test("a stopped job is not one whose tasks failed", has(out, "stopped after") and not has(out, "failed"), out)
C.api.submit({ tasks = { { code = "return 1" } }, submitted_by = "root" })
out, code = carl.run("stop 4")
test("a job not started here is not its to stop", code == 1 and C.api.getJob(4).state ~= "cancelled", out)
out, code = bob.run("stop 3")
test("one that has ended", code == 1 and has(out, "has ended already"), out)

print("=== failing ===")
secs = 5
add("oops", [==[return { description = "fails", retry = "none", task = [[ error("no coal") ]] }]==])
bob.run("start oops")
M.pass(20)
out = bob.run("jobs 5")
test("why it failed, in its own words", has(out, "failed after") and has(out, "1 of 1 tasks failed") and has(out, "no coal"), out)
C.state._data.managers["mgr-a"].state = "offline"
out, code = bob.run("start count-primes")
test("no Manager: not started, and it says so", code == 1 and has(out, "no Manager is up"), out)
test("...and so does the log", M.last().answer == "failed", M.last().answer)
C.state._data.managers["mgr-a"].state = "active"

print("=== what is learned from ===")
local H = M.disk.files["/var/foreman/history"] or ""
local rows = select(2, H:gsub("\n", ""))
test("a line for each assignment of an order that ended", rows == 3, H)
test("...with the Manager, the tasks, the size, how long and whether it went well",
  H:match("^1 count%-primes~%x%x%x%x 1 3 1000 0 %d+ %d+%.%d%d 1 0\n") ~= nil, H)
test("a stopped job teaches nothing", not has(H, " 500"), H)
test("a failed one does, as failed", H:match("oops~%x%x%x%x .- 0 2\n$") ~= nil, H)
do
  local cfg = M.core._internal.ctx().cfg
  cfg.history = 40
  secs = 1
  for _ = 1, 60 do bob.run("start greet who=x"); M.pass(3) end
  H = M.disk.files["/var/foreman/history"]
  rows = select(2, H:gsub("\n", ""))
  test("the history stays inside its bound", rows <= 50 and rows >= 40 and M.core._internal.ctx().W.rows() == rows, rows)
  test("...and its numbers go on", H:match("(%d+) %l[^\n]*\n$") == "63", H:match("(%d+) %l[^\n]*\n$"))
  local n = 0
  for _ in pairs(M.core._internal.ctx().W.jobs) do n = n + 1 end
  test("so does the list of jobs", n <= 31, n)
end

print("=== who is missing ===")
secs = 5
C.state.setManagerState("mgr-a", "offline"); M.pass(3)
test("a Manager that is gone", M.last().verb == "manager" and M.last().answer == "gone" and M.last().what == "manager 1", M.last().what)
C.state.setManagerState("mgr-a", "active"); M.pass(3)
test("...and back", M.last().answer == "back")
-- What a Manager does when its service or its machine has started again.
C.state.setManagerState("mgr-a", "offline"); M.pass(3)
C.manager("mgr-a", 2); M.pass(3)
test("...also when it registers again", M.last().verb == "manager" and M.last().answer == "back", M.last().answer)
C.manager("mgr-a", 2); M.pass(3)
test("one that starts again before it was missed", M.last().answer == "restarted" and M.last().what == "manager 1", M.last().answer)
do
  -- Its link breaks, the work goes to another, and then its answer comes
  -- after all: the seconds since the second one began are nobody's time.
  secs = 200
  local id = tonumber(bob.run("start count-primes n=5000 parts=1"):match("Job (%d+)"))
  C.manager("mgr-b", 2)
  M.pass(40)
  local aid, a = next(C.api.getJob(id).assignments)
  local first, second = a.assigned_to, "mgr-b"
  C.busy[aid], C.workers[first] = nil, nil
  C.jobs.onManagerOffline(C.no[first], C.state); C.state.setManagerState(first, "offline")
  M.pass(6)
  local before = M.disk.files["/var/foreman/history"]
  local there = C.api.getJob(id).assignments[aid].assigned_to
  C.jobs.onResult(aid, { status = "ok", output_inline = { 1 }, attempt = 1 }, C.state, first)
  M.pass(3)
  test("work that went to another Manager and was then answered by the first", there == second and C.api.getJob(id).state == "done",
    tostring(there) .. " " .. C.api.getJob(id).state)
  test("...is not learned as the second one's time", M.disk.files["/var/foreman/history"] == before,
    M.disk.files["/var/foreman/history"]:sub(-120))
  C.busy[aid] = nil
  secs = 5
  C.state.setManagerState("mgr-b", "offline"); C.workers["mgr-b"] = nil
  C.manager("mgr-a", 2); M.pass(3)
end
for i = 1, 3 do C.api.submit({ tasks = { { code = "return 1" } }, submitted_by = "root" }) end
M.pass(700)
do
  local got
  for _, x in ipairs(M.log()) do if x.verb == "others" then got = x end end
  test("jobs that others started are one line", got and has(got.what, "jobs that were not started here ended"), got and got.what)
end

print("=== schedules ===")
out, code = ann.run("schedule count-primes every 30m")
test("watch may not", code == 1, out)
ann.run("sign-on", { "seven-pears" })
bob.run("sign-on", { "apples-and" })
for _, bad in ipairs({ "every 1m", "every 2 fortnights", "at 25:00", "now", "" }) do
  out, code = bob.run("schedule count-primes " .. bad .. (bad == "" and " n=1000" or ""))
  test("not a time: '" .. bad .. "'", code == 1, out)
end
out, code = bob.run("schedule count-primes every 30 minutes n=5000")
test("every 30 minutes", code == 0 and has(out, "Schedule 1: count-primes n=5000 parts=4, every 30 min"), out)
out, code = bob.run("schedule greet at 06:00 who=all")
test("at 06:00 game time", code == 0 and has(out, "at 06:00 game time"), out)
out = bob.run("schedules")
test("both are listed", has(out, "1 count-primes") and has(out, "2 greet") and has(out, "for bob"), out)
local function runs(order)
  local n = 0
  for _, x in ipairs(M.log()) do if x.kind == "schedule" and x.verb == "start" and x.answer == "done" and has(x.what, order) then n = n + 1 end end
  return n
end
M.pass(1700)
test("not before its time", runs("count-primes") == 0, runs("count-primes"))
local daily = runs("greet")
test("a game day is 20 minutes: the daily one ran once or twice", daily >= 1 and daily <= 2, daily)
M.pass(150)
test("after 30 minutes it runs, without bob being signed on", runs("count-primes") == 1 and bob.call("jobs") == false, runs("count-primes"))
do
  local got
  for _, x in ipairs(M.log()) do if x.kind == "schedule" and has(x.what, "count-primes") then got = x end end
  test("...under his name, as a schedule", got.who == "bob" and got.account == "bob" and has(got.what, "(schedule 1)"), got.what)
end
M.core.stop()
M = F.service({ disk = M.disk, fs = M.fs, cluster = C })
F.LAN = nil
root = M.login("root", 3)
M.pass(1200)
local before = #M.core._internal.ctx().W.sched.list
test("schedules are there after a restart", before == 2)
M.pass(700)
test("...and go on from the last run, not from the restart", M.core._internal.ctx().W.sched.list[1].runs == 2,
  M.core._internal.ctx().W.sched.list[1].runs)
root.run("remove bob")
M.pass(1900)
test("they end with the person who set them", M.core._internal.ctx().W.sched.list[1].runs == 2)
root.run("enroll bob role=work", { "apples-and", "apples-and" })
M.pass(1900)
test("...also when somebody of that name comes back", M.core._internal.ctx().W.sched.list[1].runs == 2)
out = root.run("schedules")
test("...and the list says why", has(out, "Off: bob is no longer on the roster"), out)
bob = M.login("bob", 2)
bob.run("sign-on", { "apples-and" })
out, code = bob.run("unschedule 1")
test("taking one off", code == 0 and #M.core._internal.ctx().W.sched.list == 1, out)
bob.run("schedule count-primes every 5m n=1000")
M.accounts.bob.tier = 1
M.pass(400)
test("an account that lost its tier runs nothing", has(M.core._internal.ctx().W.sched.list[2].off, "may not do that any more"),
  M.core._internal.ctx().W.sched.list[2].off)
M.accounts.bob.tier = 2

-- A Master that restarted more often than the time a schedule waits never ran
-- it: until its first run there was nothing to go on from.
for _, known in ipairs({ true, false }) do
  F.haveReal = known
  M.pass(31)
  bob = M.login("bob", 2)
  bob.run("sign-on", { "apples-and" })
  bob.run("schedule count-primes every 60m n=1000")
  for _ = 1, 7 do
    M.pass(600)
    M.core.stop()
    M = F.service({ disk = M.disk, fs = M.fs, cluster = C })
  end
  local list = M.core._internal.ctx().W.sched.list
  test("a new one also goes on over restarts" .. (known and "" or ", when only the game's time is known"),
    list[#list].runs == 1, list[#list].runs)
  list[#list] = nil
end
F.haveReal = true
bob, root = M.login("bob", 2), M.login("root", 3)

print("=== results kept on the Master ===")
bob.run("sign-on", { "apples-and" })
secs = 2
do
  local cfg = M.core._internal.ctx().cfg
  cfg.results = 3
  local other = C.api.submit({ tasks = { { code = "return 1" } }, submitted_by = "root" })
  M.pass(10)
  local first
  for i = 1, 5 do
    out = bob.run("start count-primes n=70" .. i)
    first = first or tonumber(out:match("Job (%d+)"))
    M.pass(10)
  end
  test("the cluster's list keeps the last ones only", C.api.getJob(first) == nil and C.api.getJob(first + 1) == nil
    and C.api.getJob(first + 2) ~= nil and C.api.getJob(first + 4) ~= nil)
  test("...and all that is not the Foreman's", C.api.getJob(other) ~= nil)
  out = bob.run("jobs " .. first)
  test("the Foreman still knows it, and says what became of its answers",
    has(out, "n=701 parts=4: done after") and has(out, "only the last 3 jobs"), out)
  test("one stopped or failed is not lost for it", not has(bob.run("jobs"), "lost"))
  cfg.results = 20
end

print("=== every worker busy ===")
bob.run("sign-on", { "apples-and" })
secs = 40
for i = 1, 2 do bob.run("start count-primes n=80" .. i) end
out, code = bob.run("start count-primes n=803")
test("it waits for one, and is not refused", code == 0 and has(out, "n=803 parts=4. Waiting for a Manager."), out)
local third = tonumber(out:match("Job (%d+)"))
M.pass(60)
test("...and goes out when one is free", third and M.core._internal.ctx().W.jobs[third].where == "1",
  third and M.core._internal.ctx().W.jobs[third].where)
M.pass(60)

print("=== no memory for the list of jobs ===")
bob.run("sign-on", { "apples-and" })
secs = 300
do
  local encode = F.serialize.encode
  F.serialize.encode = function(t)
    if t == M.core._internal.ctx().W.jobs then error("not enough memory for buffer allocation", 0) end
    return encode(t)
  end
  out, code = bob.run("start count-primes n=905")
  local n = out:match("Job (%d+)")
  F.serialize.encode = encode
  test("the job starts all the same", code == 0 and n ~= nil, out)
  M.pass(5)
  test("...and the list is saved at the next look", M.disk.files["/var/foreman/jobs.dat"]:find("n=905", 1, true) ~= nil)
  M.pass(400)
end

print("=== the Master restarts ===")
bob.run("sign-on", { "apples-and" })
secs = 300
bob.run("start count-primes n=900")
local id = 0
for i in pairs(M.core._internal.ctx().W.jobs) do id = math.max(id, i) end
M.core.stop()
M = F.service({ disk = M.disk, fs = M.fs, cluster = C })
root = M.login("root", 3)
M.pass(5)
test("a job that was running is still known", has(root.run("jobs"), id .. " count-primes n=900 parts=4: running for"), root.run("jobs"))
local nrows = M.core._internal.ctx().W.rows()
M.pass(400)
test("...its end is seen", M.core._internal.ctx().W.jobs[id].state == "done", M.core._internal.ctx().W.jobs[id].state)
test("...but its time is not learned from: nobody saw when it began", M.core._internal.ctx().W.rows() == nrows)
secs = 30
bob = M.login("bob", 2)
bob.run("sign-on", { "apples-and" })
bob.run("start count-primes n=909")
M.pass(5)
M.core.stop()
for _ = 1, 3600 do F.clock = F.clock + 1; C.step() end
M = F.service({ disk = M.disk, fs = M.fs, cluster = C })
M.pass(5)
do
  local r = M.core._internal.ctx().W.jobs[id + 1]
  test("one that ended while the Foreman was off took as long as it ran, not until it was asked about",
    r.state == "done" and r.took >= 30 and r.took < 40, r.state .. " " .. r.took)
end
id = id + 1
secs = 3000
bob = M.login("bob", 2)
bob.run("sign-on", { "apples-and" })
bob.run("start count-primes n=901")
C.state._data.jobs[id + 1] = nil
M.core.stop()
M = F.service({ disk = M.disk, fs = M.fs, cluster = C })
M.pass(5)
test("one the Master lost is said to be lost", M.core._internal.ctx().W.jobs[id + 1].state == "lost")

print("=== a Master that counts its jobs from 1 again ===")
do
  -- Its state file was damaged, or taken away: what the Foreman remembers has
  -- higher numbers than anything that comes now.
  local d = C.state._data
  d.jobs, d.job_id_counter, d.assignment_id_counter = {}, 1, 1
  C.busy = {}
  secs = 1
  M.core.stop()
  M = F.service({ disk = M.disk, fs = M.fs, cluster = C })
  bob = M.login("bob", 2)
  bob.run("sign-on", { "apples-and" })
  local theirs = C.api.submit({ tasks = { { code = "return 1" } }, submitted_by = "root" })
  M.pass(3)
  local no = tonumber(bob.run("start greet who=again"):match("Job (%d+)"))
  M.pass(3)
  out, code = bob.run("jobs " .. tostring(no))
  test("a new job is still there when it has ended, with its result", no == theirs + 1 and code == 0 and has(out, "done")
    and C.api.getJob(no) ~= nil, tostring(no) .. " " .. out)
  test("...and so is somebody else's, whose number the Foreman once had", C.api.getJob(theirs) ~= nil)
  out = bob.run("jobs")
  test("...the list shows the jobs there are", not has(out, "n=901"), out)
  -- Of two started at two seats at once the later number can be there first:
  -- a number is taken before the Public tier is asked to keep the work.
  secs = 60
  local gap = C.state.reserveJobId()
  bob.run("start greet who=second")
  d.job_id_counter = gap
  bob.run("start greet who=first")
  d.job_id_counter = gap + 2
  out = bob.run("jobs")
  test("...and two numbers the wrong way round are no new count", has(out, "who=first") and has(out, "who=second"), out)
  secs = 1
  M.pass(65)
end

print("=== Storage Nodes ===")
local up = true
local store = { available = function() return true end, members = function() return { "57042a6e-0000" } end,
  list = function() return { keys = {}, missing = up and {} or { "57042a6e-0000" } } end }
M.core.stop()
M = F.service({ disk = M.disk, fs = M.fs, cluster = C, store = store })
M.pass(400)
up = false
M.pass(400)
test("one that does not answer is gone", M.last().verb == "storage" and M.last().answer == "gone" and has(M.last().what, "57042a6e"), M.last().what)
up = true
M.pass(400)
test("...and back", M.last().answer == "back")

C.api.unbind()
M.pass(5)
test("clusterd stops: said once", M.last().verb == "cluster" and M.last().answer == "gone", M.last().verb)
out = M.login("root", 3).run("")
test("...and in the status", has(out, "clusterd is not running"), out)
C.bind()
M.pass(5)
test("...and it is back", M.last().answer == "back")
test("the log is whole after all that", M.core._internal.ctx().J.check().ok)

F.done()
