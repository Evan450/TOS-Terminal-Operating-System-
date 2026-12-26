-- SPDX-License-Identifier: GPL-3.0-or-later
-- Copyright (C) 2026 Discover! Interactive
-- ╔══════════════════════════════════════════════════════════════╗
-- ║  Test: the shift report                                      ║
-- ╚══════════════════════════════════════════════════════════════╝
-- One shift ends, things happen, the next begins: everything that happened
-- is made to happen for real, through the cluster and the service, and the
-- report has to tell it, once, to the person it is news to.
-- Run: lua cluster/foreman/test_foreman_report.lua   (from the TOS-Extras root)

local F = dofile("cluster/foreman/fixture_foreman.lua")
local test = F.test
local function has(text, what) return (tostring(text):gsub("\n%s*", " ")):find(what, 1, true) ~= nil end

local secs = 20
local C = F.cluster({ run = function(a) local o, e = F.runTasks(a); return secs, o, e end })
C.manager("mgr-a", 4)
C.manager("mgr-b", 4)
local up = true
local store = { available = function() return true end, members = function() return { "57042a6e-0000" } end,
  list = function() return { keys = {}, missing = up and {} or { "57042a6e-0000" } } end }
local M = F.service({ cluster = C, store = store })
M.disk.put("/usr/share/foreman-orders/count-primes.lua", F.read(F.PKG .. "usr/share/foreman-orders/count-primes.lua"))
M.disk.put("/var/foreman/orders/oops.lua", 'return { retry = "none", task = "error(\'no coal\')" }')
local root = M.login("root", 3)
root.run("enroll bob role=manage", { "apples-and", "apples-and" })
root.run("enroll ann role=watch", { "seven-pears", "seven-pears" })
local out, code

print("=== the first shift, and a quiet one ===")
local bob = M.login("bob", 2)
out = bob.run("sign-on", { "apples-and" })
test("signing on brings the report", has(out, "bob, signed on by code") and has(out, "Your first shift. Since the log began:"), out)
bob.run("sign-off")
M.pass(3600)
out = bob.run("sign-on", { "apples-and" })
test("nothing happened: it says so, and since when", has(out, "Since your last shift, 12-25") and has(out, "(60 min ago): Nothing happened.")
  and has(out, "Nothing looks wrong now."), out)
test("...and suggests nothing", not has(out, "Suggestions"), out)

print("=== while bob is away ===")
for i = 1, 3 do bob.run("start count-primes n=" .. 1000 * i) end
bob.run("sign-off")
M.pass(60)
root.run("enroll carl role=work", { "nine-lemons", "nine-lemons" })
local carl = M.login("bob", 2, "screen 5")
carl.run("sign-on carl", { "nine-lemons" })
carl.run("start oops"); carl.run("start oops")
secs = 5000
carl.run("start count-primes n=1500")
carl.run("start count-primes n=1600")
carl.run("stop 7")
carl.run("schedule count-primes every 5m n=1000")
C.api.submit({ tasks = { { code = "return 1" } }, submitted_by = "root" })
M.pass(1100)
for _ = 1, 3 do C.state.setManagerState("mgr-b", "offline"); M.pass(4); C.state.setManagerState("mgr-b", "active"); M.pass(4) end
C.state.setManagerState("mgr-b", "offline")
up = false; M.pass(400)
local thief = M.login("ann", 2, "screen 9")
for i = 1, 6 do thief.run("sign-on bob", { "guess-" .. i }) end
root.run("remove carl")
M.pass(400)

bob = M.login("bob", 2)
out = bob.run("sign-on", { "apples-and" })
test("jobs that ended", has(out, "Jobs: 3 done, 2 failed, 1 stopped"), out)
test("...and why those failed", has(out, "failed: 4 oops") and has(out, "1 of 1 tasks failed") and has(out, "no coal"), out)
test("a Manager that came and went, and is gone", has(out, "Manager 2 went away 4 times and is still gone."), out)
test("a Storage Node that is gone", has(out, "Storage Node 57042a6e went away and is still gone."), out)
test("refused sign-ons, with where", has(out, "6 refused sign-ons, at screen 9."), out)
test("who was put on the roster and taken off", has(out, "roster, enroll: carl") and has(out, "roster, remove: carl"), out)
test("what runs now, and for how long", has(out, "Running now: 6 count-primes n=1500 parts=4: running for"), out)
test("what is wrong now", has(out, "Wrong now: Manager 2 is offline. Storage Node 57042a6e does not answer.")
  and has(out, "Schedule 1 has stopped."), out)
test("a job that hangs is, after three runs of its kind, with how few those are", has(out, "Job 6 runs far too long.")
  and has(out, "about 20 s was expected, and none of 3 past runs took so long."), out)
test("suggestions, each with its reason", has(out, "Look at the order oops. It failed 2 of 2 times, last with: ")
  and has(out, "Look at the power and the link of manager 2. It went away 4 times.")
  and has(out, "Find out who tried to sign on at screen 9. 6 tries were refused.")
  and has(out, "foreman unschedule 1. count-primes n=1000 parts=4 does not run any more: carl is no longer on the roster."), out)
do
  local wide = 0
  for l in out:gmatch("[^\n]+") do wide = math.max(wide, #l) end
  test("no line is wider than the screen", wide <= 79, wide)
end
bob.run("sign-off")
M.pass(30)
out = bob.run("sign-on", { "apples-and" })
test("told once: the next shift does not hear it again", has(out, "Nothing happened.") and not has(out, "oops"), out)
test("...but what is still wrong is still said", has(out, "Manager 2 is offline"), out)
out = bob.run("report 6h")
test("a time to look back brings it back", has(out, "The last 6 h") and has(out, "Jobs: 3 done, 2 failed, 1 stopped"), out)
C.manager("mgr-b", 2); C.manager("mgr-a", 2); M.pass(4)
out = bob.run("report")
test("a Manager that registers again is back", has(out, "Manager 2 came back.") and has(out, "Manager 1 started again.")
  and not has(out, "Manager 2 is offline"), out)
local ann = M.login("ann", 2)
out = ann.run("sign-on", { "seven-pears" })
test("another person gets what is news to them", has(out, "Your first shift") and has(out, "Jobs: 3 done, 2 failed"), out)
test("...the role watch gets no advice about training", not has(out, "foreman train"), out)

print("=== after a restart ===")
bob.run("sign-off")
M.core.stop()
M = F.service({ cluster = C, disk = M.disk, fs = M.fs, store = store })
bob = M.login("bob", 2)
out = bob.run("sign-on", { "apples-and" })
test("it knows when bob was here last, over a restart", has(out, "Since your last shift") and has(out, "The Foreman started."), out)

print("=== a job that hangs, and learning ===")
bob.run("sign-off")
do
  local key = M.core._internal.ctx().use("orders").load(M.core._internal.ctx(), "count-primes").key
  M.core.stop()
  M.disk.files["/var/foreman/history"] = F.history(120, { orders = { { key = key, a = 2.5, b = 1 } }, speed = { 0, 0.9 }, noise = 0.1 }, 4)
  M.disk.files["/var/foreman/jobs.dat"] = nil
  C.state.setManagerState("mgr-b", "active")
  up = true
  M = F.service({ cluster = C, disk = M.disk, fs = M.fs, store = store })
  bob = M.login("bob", 2)
  bob.run("sign-on", { "apples-and" })
  out = bob.run("report")
  test("there is something to learn from, and it says so", has(out, "Let it learn: foreman train. 120 runs have ended"), out)
  secs = 1
  bob.run("train")
  secs = 5000
  bob.run("start count-primes n=1000 parts=2")
  M.pass(400)
  out = bob.run("report")
  test("a job that hangs is wrong now, with what was expected", has(out, "runs far too long")
    and has(out, "was expected, and none of") and has(out, "or stop it: foreman stop"), out)
  test("a Manager that is much slower", has(out, "See what else manager 2 does. The same work takes it about 2."), out)
end
out, code = M.login("carl", 2).run("report")
test("nobody signed on gets no report", code == 1 and has(out, "Sign on first"), out)
out = M.login("root", 3).run("report")
test("root does, for the last day", has(out, "The last 24 h"), out)
print("=== a schedule that cannot start ===")
do
  root = M.login("root", 3)
  M.disk.put("/var/foreman/orders/nightly.lua", 'return { task = "return 1", params = { note = { type = "text", default = "" } } }')
  secs = 1
  bob.run("sign-on", { "apples-and" })
  local long = ("x"):rep(150)
  local id = tonumber(bob.run("schedule nightly every 60m note=" .. long):match("Schedule (%d+)"))
  root.run("orders remove nightly")
  bob.run("sign-off")
  M.pass(2 * 3600 + 60)
  out = bob.run("sign-on", { "apples-and" })
  test("the report says so, and why", has(out, "Schedule " .. id .. " could not start its order 2 times.")
    and not has(out, "Nothing happened."), out)
  test("...and what to do", has(out, "There is no order called 'nightly'") and has(out, "foreman unschedule " .. id), out)
  bob.run("sign-off")
  M.disk.put("/var/foreman/orders/nightly.lua", 'return { task = "return 1", params = { note = { type = "text", default = "" } } }')
  M.pass(3600)
  out = bob.run("report 4h")
  bob.run("sign-on", { "apples-and" })
  out = bob.run("report 4h")
  test("one that starts again needs nothing done", has(out, "could not start its order 2 times")
    and not has(out, "foreman unschedule " .. id), out)
  bob.run("unschedule " .. id)
end

print("=== looking back without the real time ===")
do
  F.haveReal = false
  M.pass(31)
  bob.run("sign-on", { "apples-and" })
  bob.run("start count-primes n=1111")
  M.pass(3 * 3600)
  secs = 1
  bob.run("sign-on", { "apples-and" })
  bob.run("start count-primes n=2222")
  M.pass(20)
  out = bob.run("report 1h")
  test("the game's clock says how far", has(out, "The last 60 min:") and has(out, "Jobs: 1 done."), out)
  F.haveReal = true
  M.pass(31)
end

C.api.unbind()
M.pass(5)
bob.run("sign-on", { "apples-and" })
out = bob.run("report")
test("clusterd is not running: said, with what to do", has(out, "Wrong now: clusterd is not running.")
  and has(out, "Start clusterd: service start clusterd. It is not running, so no work goes out."), out)
C.bind()

F.done()
