-- SPDX-License-Identifier: GPL-3.0-or-later
-- Copyright (C) 2026 Discover! Interactive
-- ╔══════════════════════════════════════════════════════════════╗
-- ║  Test: what the Foreman learns from finished runs            ║
-- ╚══════════════════════════════════════════════════════════════╝
-- Histories are made from a truth the test knows. It has to find that truth
-- when there is one, claim nothing when there is none or too little, and the
-- training done by cluster tasks has to give the numbers of the training
-- done on the Master. The tasks go through the cluster's real api, state,
-- jobs and scheduler; test_foreman_lan.lua in the base suite runs them on a
-- real Manager and a real OpenOS worker.
-- Run: lua cluster/foreman/test_foreman_learning.lua   (from the TOS-Extras root)

local F = dofile("cluster/foreman/fixture_foreman.lua")
local test = F.test
local function has(text, what) return (tostring(text):gsub("\n%s*", " ")):find(what, 1, true) ~= nil end

local secs, spoil = 1, nil
local C = F.cluster({ run = function(a, no)
  if spoil then return spoil(a, no) end
  local outs, errs = F.runTasks(a)
  return type(secs) == "function" and secs(a, no) or secs, outs, errs
end })
C.manager("mgr-a", 4)
C.manager("mgr-b", 4)

local M, root
--- The service over a history, with the learned file as given.
local function serve(history, learned)
  local disk, fs = M and M.disk, M and M.fs
  if M then M.core.stop() end
  if disk then
    disk.files["/var/foreman/history"], disk.files["/var/foreman/model.dat"] = history, learned
    disk.files["/var/foreman/jobs.dat"] = nil
  end
  M = F.service({ cluster = C, disk = disk, fs = fs })
  if not disk then
    M.disk.put("/usr/share/foreman-orders/count-primes.lua", F.read(F.PKG .. "usr/share/foreman-orders/count-primes.lua"))
  end
  root = M.login("root", 3)
end
serve()
local ctx = function() return M.core._internal.ctx() end
local function saved() return F.serialize.decode(M.disk.files["/var/foreman/model.dat"] or "nil") end
local function key() return ctx().use("orders").load(ctx(), "count-primes").key end
local out, code

print("=== before there is anything to learn from ===")
root.run("enroll bob role=work", { "apples-and", "apples-and" })
local bob = M.login("bob", 2)
bob.run("sign-on", { "apples-and" })
out = bob.run("model")
test("it says that nothing is learned, and what it takes", has(out, "0 finished runs are known, and learning takes 40"), out)
secs = 20
for i = 1, 5 do bob.run("start count-primes n=" .. 1000 + i); M.pass(30) end
out = bob.run("jobs")
test("nothing is said about the first three runs", not out:match("^[^\n]*about"), out)
out = bob.run("start count-primes n=1006")
test("from the third on, the median of the past ones", has(out, "It should take about 20 s") and has(out, "the median of 5 runs"), out)
M.pass(30)
out = bob.run("start count-primes n=900000")
test("...but not for a size it never ran", not has(out, "about"), out)
M.pass(30)
out, code = root.run("train")
test("seven runs are too few to learn from, and it says so", code == 1 and has(out, "There are 7 finished runs")
  and has(out, "It takes 40"), out)
test("...and keeps nothing", saved() == nil)
out, code = bob.run("train")
test("training needs the role manage", code == 1 and has(out, "needs the role manage"), out)
-- Lines ended the Windows way, as a tool on the PC would write them.
serve((F.history(60, { orders = { { key = "x", a = 1 } } }):gsub("\n", "\r\n")))
out, code = root.run("train here")
test("a history that does not read is not learned from, and it says so", code == 1
  and has(out, "Only 0 of the 60 runs") and saved() == nil, out)
serve()

print("=== a truth that is there ===")
local TRUTH = { orders = { { key = "primes~aa11", a = 2.5, b = 1.1 }, { key = "sort~bb22", a = 1.2, b = 0.8 },
  { key = "fixed~cc33", a = 3.0 } }, speed = { 0, -0.7, 0.4 }, crowd = 0.35, noise = 0.12 }
local H = F.history(300, TRUTH, 3)
serve(H)
secs = 1
out, code = root.run("train")
local far = saved()
test("it learns", code == 0 and far and far.durSaid.used == "new", out)
test("on runs it never saw it is off by about as much as chance is (10 %), the median by far more",
  far.durSaid.off < 0.13 and far.durSaid.rule > 0.35, far.durSaid.off .. " " .. far.durSaid.rule)
test("...and it says both numbers", has(out, "never saw it was off by") and has(out, "the median of an order's past runs by"), out)
do
  local list = ctx().use("model").managers(far)
  local t = {}
  for _, m in ipairs(list) do t[m.id] = m.times end
  test("it finds the quickest Manager, and how much slower the others are (2.0 and 3.0 times)", list[1].id == 2
    and math.abs(t[1] - math.exp(0.7)) < 0.2 and math.abs(t[3] - math.exp(1.1)) < 0.35, t[1] .. " " .. t[3])
  local model = ctx().use("model")
  local function say(q) return model.predict(ctx(), q).est end
  local small = say({ key = "primes~aa11", m = 1, tasks = 2, size = 2000, inhand = 0, hour = 3 })
  local big = say({ key = "primes~aa11", m = 1, tasks = 2, size = 32000, inhand = 0, hour = 3 })
  test("it finds how the time grows with the size (16 times as big, 21 times as long)", big / small > 15 and big / small < 27, big / small)
  local alone = say({ key = "sort~bb22", m = 2, tasks = 2, size = 8000, inhand = 0, hour = 9 })
  local want = math.exp(1.2 + 0.8 * math.log(8) - 0.7)
  test("an estimate is the truth, near enough", math.abs(alone / want - 1) < 0.15, alone .. " for " .. want)
  local crowded = say({ key = "sort~bb22", m = 2, tasks = 2, size = 8000, inhand = 3, hour = 9 })
  test("...longer when the Manager has work in hand (1.6 times)", crowded / alone > 1.4 and crowded / alone < 1.9, crowded / alone)
end
do
  -- Of new runs from the same truth, four in five should fall in the range.
  local model, s, new = ctx().use("model"), saved(), F.history(400, TRUTH, 99)
  local inside, n = 0, 0
  model.each(new, function(_, k, m, tasks, size, inhand, hour, took)
    if n >= 150 then return end
    local p = model.predict(ctx(), { key = k, m = m, tasks = tasks, size = size, inhand = inhand, hour = hour }, H, s)
    n = n + 1
    if took >= p.lo and took <= p.hi then inside = inside + 1 end
  end)
  test("the range it gives holds about four runs in five", inside / n > 0.66 and inside / n < 0.92, inside / n)
end

print("=== on the Managers, and here ===")
test("the steps were jobs on the cluster", has(out, "on manager 1, 2") and #far.where.managers == 2, out)
test("...which do not stay in the Master's list", #C.api.listJobs() <= 7, #C.api.listJobs())
M.pass(700)
do
  local got
  for _, x in ipairs(M.log()) do if x.verb == "others" then got = x.what end end
  test("...nor count in the Foreman's log as other people's", next(ctx().W.training) == nil and got == nil, got)
end
root.run("train here")
local here = saved()
test("done on the Master alone it says so", #here.where.managers == 0)
local same = true
for i, w in ipairs(far.dur.w) do same = same and w == here.dur.w[i] end
test("both ways give the same weights, to the last digit", same and #far.dur.w == #here.dur.w and #far.dur.w > 10, #far.dur.w)
do
  local n = 0
  spoil = function(a, no)
    n = n + 1
    if n % 3 == 0 then return 1, nil, { "the task was lost" } end
    local outs = F.runTasks(a)
    if n % 3 == 1 then outs[1][5] = "7" end               -- a wrong answer
    return 1, outs
  end
  out = root.run("train")
  spoil = nil
  local again = saved()
  same = true
  for i, w in ipairs(far.dur.w) do same = same and w == again.dur.w[i] end
  test("parts that fail or come back damaged are done here, with the same result", same and again.where.redone > 0, again.where.redone)
  test("...and it says so", has(out, "did not come back and were done here"), out)
end
C.state.setManagerState("mgr-a", "offline"); C.state.setManagerState("mgr-b", "offline")
out = root.run("train")
test("with no Manager it learns on the Master", saved().dur ~= nil and has(out, "all on the Master"), out)
C.state.setManagerState("mgr-a", "active"); C.state.setManagerState("mgr-b", "active")

print("=== a cluster that takes the work and does not answer ===")
do
  -- Runs that failed, so that there are several steps to wait for.
  serve(F.history(300, { orders = { { key = "a~1", a = 2, bad = -1 }, { key = "b~2", a = 1, bad = -4 }, { key = "c~3", a = 3 } },
    speed = { 0, 0.5 }, noise = 0.1 }, 5))
  root.run("train here")
  local alone = saved()
  secs = 1e6
  local at = F.clock
  out = root.run("train")
  local got = saved()
  same = got.where.steps > 3 and #got.where.managers == 0
  for i, w in ipairs(alone.dur.w) do same = same and w == got.dur.w[i] end
  test("one wait is enough, then it learns here", same and F.clock - at < 120, F.clock - at)
  test("...and it says why", has(out, "all on the Master (no Manager answered in time)"), out)
  test("...with nothing left on the cluster", next(C.busy) == nil and #C.api.listJobs(function(j) return j.submitted_by == "foreman:training" end) == 0)
  secs = function(a) return a.assigned_to == "mgr-a" and 1 or 1e6 end
  at = F.clock
  out = root.run("train")
  got = saved()
  same = got.where.steps > 3
  for i, w in ipairs(alone.dur.w) do same = same and w == got.dur.w[i] end
  test("the same with one that answers and one that does not", same and F.clock - at < 120 and has(out, "on manager 1,")
    and has(out, "did not come back and were done here"), out .. (F.clock - at))
  serve(H)
  root.run("train here")
  secs = 1
end

print("=== stopped with Ctrl+C ===")
do
  local before = M.disk.files["/var/foreman/model.dat"]
  secs = 1e6
  M.stopAt = 2                        -- proc.pause says so
  out, code = root.run("train")
  M.stopAt = nil
  secs = 1
  test("it stops, and does not go on alone", code == 1 and has(out, "Learning was stopped"), out)
  test("...keeps what it knew", M.disk.files["/var/foreman/model.dat"] == before)
  test("...leaves nothing on the cluster", next(C.busy) == nil and #C.api.listJobs(function(j) return j.submitted_by == "foreman:training" end) == 0)
  test("...writes it down", M.last().verb == "train" and M.last().answer == "stopped", M.last().answer)
  out, code = root.run("train")
  test("...and can be asked again at once", code == 0, out)
end

print("=== the Foreman stops while it learns ===")
do
  secs = 1e6
  local id = C.api.submit({ tasks = { { code = "return 1", input = {} } }, submitted_by = "foreman:training" })
  M.pass(3)
  local was = C.api.getJob(id)
  serve(H)
  M.pass(3)
  test("the step it had out is taken back when it starts", was.state == "running" and C.api.getJob(id) == nil, was.state)
  M.pass(700)
  local got
  for _, x in ipairs(M.log()) do if x.verb == "others" then got = x.what end end
  test("...and is no other person's job", got == nil, got)
  secs = 1
end

print("=== nothing to find ===")
local NOISE = { orders = { { key = "a~1", a = 2 }, { key = "b~2", a = 1, b = 0 }, { key = "c~3", a = 3 } }, speed = { 0, 0, 0 }, noise = 0.4 }
local claimed = 0
for seed = 1, 60 do
  serve(F.history(seed % 2 == 0 and 60 or 200, NOISE, seed))
  root.run("train here")
  if saved().durSaid.used ~= "rule" then claimed = claimed + 1 end
end
test("on 60 histories of pure chance it claims to have learned in at most 3", claimed <= 3, claimed)
serve(F.history(200, NOISE, 1))
out = root.run("train here")
test("...and it says that the plain median is as good", has(out, "the median of an order's past runs is used")
  and has(out, "which is not clearly better"), out)
test("...and answers with the median", ctx().use("model").predict(ctx(), { key = "a~1", m = 1, tasks = 1, size = 0 }).from == "rule")

print("=== what it knew before ===")
serve(H)
root.run("train here")
local good = M.disk.files["/var/foreman/model.dat"]
serve(F.history(44, TRUTH, 8), good)
out = root.run("train here")
test("weights from few runs do not take the place of better ones", saved().durSaid.used == "old"
  and has(out, "the earlier one, still the better"), out)
serve(F.history(200, { orders = NOISE.orders, speed = NOISE.speed, noise = 0.4 }, 5), good)
root.run("train here")
test("weights that no longer beat the median are given up", saved().durSaid.used == "rule" and saved().dur == nil)
serve(H, "return { v = 1, orders = ")
out, code = root.run("model")
test("a damaged file is nothing learned", code == 0 and has(out, "nothing learned yet"), out)

print("=== what fails ===")
local FAULTY = { orders = { { key = "a~1", a = 2, bad = -3 }, { key = "b~2", a = 1, bad = -3 } }, speed = { 0, 0, 0 },
  faulty = { 0, 0, 4 }, noise = 0.2 }
serve(F.history(400, FAULTY, 2))
root.run("train")
test("it learns that work fails on one Manager", saved().failSaid.used == "new", saved().failSaid.new .. " " .. saved().failSaid.rule)
do
  local model = ctx().use("model")
  local on3 = model.predict(ctx(), { key = "a~1", m = 3, tasks = 2, size = 0, hour = 1 }).fail
  local on1 = model.predict(ctx(), { key = "a~1", m = 1, tasks = 2, size = 0, hour = 1 }).fail
  test("...73 times in 100, and 5 on the others", on3 > 0.55 and on3 < 0.88 and on1 < 0.15, on3 .. " " .. on1)
end
local w1 = saved().fail.w
root.run("train here")
same = true
for i, w in ipairs(w1) do same = same and w == saved().fail.w[i] end
test("the logistic part too is the same from the cluster and from here", same and saved().where.steps > 2, saved().where.steps)
claimed = 0
for seed = 1, 40 do
  serve(F.history(200, { orders = { { key = "a~1", a = 2, bad = -1 }, { key = "b~2", a = 1, bad = -2 } }, speed = { 0, 0, 0 } }, seed))
  root.run("train here")
  if saved().failSaid.used ~= "rule" then claimed = claimed + 1 end
end
test("where failing is chance it claims nothing, in 40 histories at most twice", claimed <= 2, claimed)

print("=== in use ===")
do
  local k = key()
  serve(F.history(200, { orders = { { key = k, a = 2.5, b = 1 } }, speed = { 0, 0 }, noise = 0.1, faulty = { 0, 0 } }, 4))
  root.run("train here")
  bob = M.login("bob", 2)
  bob.run("sign-on", { "apples-and" })
  secs = 25
  out = bob.run("start count-primes n=2000 parts=1")
  local said = tonumber(out:gsub("\n%s*", " "):match("It should take about (%d+) s %("))
  test("starting one says how long, from what, and tested on how many", said and math.abs(said - 24) <= 4
    and has(out, "learned, tested on"), out)
  M.pass(40)
  test("a run that takes what was expected is not slow", not has(bob.run("log 20"), "job slow"), bob.run("log 20"))
  secs = 400
  bob.run("start count-primes n=2000 parts=1")
  local r
  for _, x in pairs(ctx().W.jobs) do if not x.ended then r = x end end
  M.pass(math.floor(r.late) - 10)
  test("one that takes longer is not called slow too early", not r.slow, r.late)
  M.pass(30)
  test("...but when none of the tested runs took so long", r.slow == true and r.late < 60, r.late)
  out = bob.run("jobs")
  test("...and it says what was expected and how sure that is", has(out, "Slow: about") and has(out, "was expected, and none of"), out)
  local got = 0
  for _, x in ipairs(M.log()) do if x.verb == "job" and x.answer == "slow" then got = got + 1 end end
  test("...once in the log", got == 1, got)
  M.pass(400)
end
do
  local before = #M.log()
  bob.run("schedule count-primes every 5m n=3000 parts=1")
  secs = 30
  M.pass(330)
  local r
  for _, x in pairs(ctx().W.jobs) do if x.schedule then r = x end end
  test("a scheduled job is judged too", r and r.est and r.from == "model", r and tostring(r.est) .. " " .. #M.log() - before)
end

F.done()
