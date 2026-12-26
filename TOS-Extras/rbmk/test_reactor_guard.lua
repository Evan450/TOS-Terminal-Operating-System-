-- SPDX-License-Identifier: GPL-3.0-or-later
-- Copyright (C) 2026 Discover! Interactive
-- ╔══════════════════════════════════════════════════════════════╗
-- ║  Test: reactor-guard and the controller it moves rods through ║
-- ║                                                                ║
-- ║  The shipped controller, command library and guard over a      ║
-- ║  stand-in console (guard_rig.lua), asked by a second machine   ║
-- ║  over two real kernel.net instances. What the rules decide is  ║
-- ║  test_rbmk_guard.lua's; here it is whether the rods do it, who ║
-- ║  is heard, and whether they go back in when nobody is.         ║
-- ╚══════════════════════════════════════════════════════════════╝
-- Run: lua rbmk/test_reactor_guard.lua   (from the TOS-Extras root)

local passed, failed = 0, 0
local function test(name, cond, detail)
  if cond then passed = passed + 1; print("  PASS: " .. name)
  else
    failed = failed + 1
    print("  FAIL: " .. name .. (detail ~= nil and ("  (" .. tostring(detail) .. ")") or ""))
  end
end
local R
for _, b in ipairs({ "rbmk/", "TOS-Extras/rbmk/", "" }) do
  local chunk = loadfile(b .. "guard_rig.lua")
  if chunk then R = chunk(); break end
end
if not R then print("  FAIL: guard_rig.lua is missing"); print("Results: 0 passed, 1 failed"); os.exit(1) end
local reactor = R.reactor

local function near(a, b) return type(a) == "number" and type(b) == "number" and math.abs(a - b) < 1e-6 end
local function all(list, v) for _, x in ipairs(list) do if not near(x, v) then return false end end return #list > 0 end
local function list(t) local s = {}; for i, v in ipairs(t) do s[i] = string.format("%.3f", v) end return table.concat(s, " ") end
local function show(d)
  local t = {}
  for k, v in pairs(type(d) == "table" and d or {}) do t[#t + 1] = tostring(k) .. "=" .. tostring(v) end
  table.sort(t); return table.concat(t, " ")
end

print("=== the controller's one way to move a rod ===")
do
  reactor.reset()
  local c = R.bootReactor()
  test("before it is started it moves nothing", select(2, c.moveRods(1, 0.1, "t")) == "not_running")
  --! This was pinned the other way round: nothing pressed, "not running".
  --! AZ-5 needs a console and no supervisor, as `rbmk scram` always knew.
  test("...but AZ-5 it presses, when asked", (c.requestScram("t")) == true and reactor.az5 == 1)
  reactor.reset()
  assert(c.start())
  local v = c.reading(1)
  test("before its first reading, nothing is fresh", v.running and not v.fresh, show(v))
  test("...so it withdraws nothing", select(2, c.moveRods(1, 0.35, "t")) == "no_reading")
  R.pass(1)
  v = c.reading(1)
  test("it measures the rods of one colour", v.fresh and v.level == "ok" and v.rods.n == 2
    and near(v.rods.mean, 0.30) and v.can_set, show(v) .. " " .. show(v.rods))
  v = c.reading("all")
  test("...or every manual one, and no automatic one", v.rods.n == 4 and near(v.rods.lo, 0.30) and near(v.rods.hi, 0.80), show(v.rods))
  test("a colour nobody painted has no rods", c.reading(4).rods == nil)
  test("no group is no rods", c.reading(nil).rods == nil)

  test("a raise while the reactor is OK goes", c.moveRods(1, 0.35, "t") == true)
  test("...to that colour and no other", all(reactor.targets(1), 0.35) and all(reactor.targets(3), 0.60)
    and reactor.calls.setLevel == nil, list(reactor.targets()))
  test("while they travel, it says where they are going", near(c.reading(1).aim, 0.35))
  R.pass(3)
  test("...and stops when they are there", c.reading(1).aim == nil and near(c.reading(1).rods.lo, 0.35))
  test("the log says who and why", R.said("rod group 1 (yellow) to 0.35: t") ~= nil, R.logged[#R.logged])

  for name, l in pairs({ NaN = 0 / 0, infinity = math.huge, ["1.5"] = 1.5, ["-1"] = -1, ["a string"] = "0.1" }) do
    test("a level that is " .. name .. " never reaches the console", select(2, c.moveRods(1, l, "t")) == "bad_level")
  end
  test("...nil neither", select(2, c.moveRods(1, nil, "t")) == "bad_level")
  test("nor a group that is none", select(2, c.moveRods(nil, 0.1, "t")) == "no_setlevel")

  local ok, code, how = c.moveRods(4, 0, "t")
  test("'No control rods found' is a refusal, in the console's words", ok == false and code == "console_refused"
    and tostring(how):find("No control rods found", 1, true) ~= nil, how)

  reactor.hull = 850
  R.pass(1)
  test("in a warning it withdraws nothing", select(2, c.moveRods(1, 0.40, "t")) == "not_ok" and all(reactor.targets(1), 0.35))
  test("...and still pushes in", c.moveRods(1, 0.20, "t") == true and all(reactor.targets(1), 0.20))
  reactor.hull = 400
  R.pass(1)
  test("half way in, a level above where they are going is a raise", c.moveRods(1, 0.25, "t") == true)
  reactor.hull = 850; R.pass(1)
  test("...so a warning refuses it", select(2, c.moveRods(1, 0.28, "t")) == "not_ok")
  reactor.hull = 400

  assert(c.moveRods("all", 0.10, "t"))
  test("\"all\" is every manual rod at one level", all(reactor.targets(), 0.10), list(reactor.targets()))
  R.pass(20)
  c.stop()
end

print()
print("=== a poll that has stopped is found out ===")
do
  reactor.reset()
  local c = R.bootReactor()
  c.start(); R.pass(2)
  test("polling, it is alive", c.running() == true)
  R.loseTimers()
  R.pass(3)
  test("a poll or two late is still alive", c.running() == true)
  R.pass(12)
  test("its timer gone, it does not call itself running", c.running() == false)
  test("...a reading from before then is not fresh", not c.reading(1).fresh)
  local still, code = c.moveRods(1, 0.35, "t")
  test("...so an old 'ok' withdraws nothing", c.reading(1).level == "ok" and still == false and code == "no_reading", code)
  test("starting it again starts the poll", c.start() == true and c.running() == true)
  local n = reactor.calls.getColumnData
  R.pass(2)
  test("...which reads the core", reactor.calls.getColumnData > n)
  reactor.melt = 95; R.pass(1)
  test("...and shuts it down", reactor.az5 == 1 and c.state().scrammed)
  R.loseTimers(); R.pass(12); c.start()
  test("a restart of the poll does not clear a SCRAM", c.state().scrammed == true)
  c.stop()
  local shim = assert(loadfile(R.LIB .. "etc/rc.d/rbmk-controld.lua"))()
  test("the service file asks to be started again", shim.restart == true and shim.check == c.running)
end

print()
print("=== a SCRAM somebody asks for ===")
do
  reactor.reset()
  local c = R.bootReactor()
  c.start(); R.pass(1)
  local fired, how = c.requestScram("the Master asked")
  test("it is pressed at once, and says how", fired == true and reactor.az5 == 1 and tostring(how):find("pressAZ5", 1, true), how)
  test("...latched like any other", c.state().scrammed and c.state().scramWhy == "the Master asked")
  test("...and no rod moves after it", select(2, c.moveRods(1, 0, "t")) == "scrammed")
  R.pass(5)
  test("...pressed once", reactor.az5 == 1)
  c.stop(); c.start(); R.pass(1)
  test("restarting the controller clears it, as ever", c.moveRods(1, 0, "t") == true)

  reactor.deaf = { pressAZ5 = "No control rods found" }
  fired, how = c.requestScram("again")
  test("one no path accepts says so", fired == false and tostring(how):find("No control rods found", 1, true), how)
  test("...stays wanted, and holds the rods still", c.state().scramFailed and select(2, c.moveRods(1, 0, "t")) == "scrammed")
  local n = reactor.calls.pressAZ5
  R.pass(3)
  test("...and is tried on every poll", reactor.calls.pressAZ5 == n + 3, reactor.calls.pressAZ5 - n)
  reactor.deaf = nil; R.pass(1)
  test("...until it works", c.state().scrammed and reactor.az5 >= 1)

  -- Pressed a second time by a person who sees the rods come out again.
  reactor.put(nil, 0.5)
  fired = c.requestScram("pressed again")
  test("AZ-5 can be pressed again", fired and all(reactor.targets(), 0))
  c.stop()

  -- `rbmk scram` at the reactor goes the same way.
  reactor.reset()
  c.start(); R.pass(1)
  local lines = {}
  R.cmd.run({ "scram" }, function(s) lines[#lines + 1] = tostring(s) end)
  test("`rbmk scram` tells the running controller", c.state().scrammed and reactor.az5 == 1, table.concat(lines, "|"))
  test("...and says it fired", table.concat(lines, "\n"):find("SCRAM fired", 1, true) ~= nil)
  c.stop()
  reactor.az5 = 0
  R.cmd.run({ "scram" }, function() end)
  test("...with no controller it still presses", reactor.az5 == 1)
end

-- ══ The two machines ═════════════════════════════════════════════════
local TYPE = require("kernel.net.protocol").TYPE
local protocol = require("kernel.net.protocol")
local near_, far = R.node(R.REACTOR), R.node(R.MASTER)      -- the reactor's machine, the Master
local other = R.node(R.OTHER)
R.trust(near_, far)
R.trust(near_, other)
package.loaded["kernel.net"] = near_.net
-- The real notice queue, and the real intercom over the reactor's network.
local notify = dofile(R.TOS .. "tos/kernel/notify.lua")
package.loaded["kernel.notify"] = notify
local intercom = assert(loadfile(R.EXTRAS .. "modules/intercom/usr/lib/intercom.lua"))()
local spoken = {}
do
  local real = intercom.announce
  assert(type(real) == "function")
  intercom.announce = function(o) local rep = real(o); spoken[#spoken + 1] = { text = o.text, rep = rep }; return rep end
end
local function notices() local t = {}; for _, n in ipairs((notify.pending(0))) do t[#t + 1] = n.message end return table.concat(t, "\n") end

local answers = {}
for _, n in ipairs({ far, other }) do
  n.net.on(TYPE.AI_RES, function(pkt, from) answers[#answers + 1] = { at = n, from = from, p = pkt.payload } end)
end
local nonce = 0
--- Send the reactor a request as `from` and return what came back.
local function ask(op, fields, from)
  nonce = nonce + 1
  local payload = { op = op, nonce = "n" .. nonce, ticket = op == "setpoint" and R.ticket() or nil }
  for k, v in pairs(fields or {}) do if v == "NONE" then payload[k] = nil else payload[k] = v end end
  local before = #answers
  local node = from or far
  node.net.send(R.REACTOR, protocol.makePacket(TYPE.AI_REQ, payload, { to = R.REACTOR }))
  R.pump()
  local a = answers[#answers]
  return #answers > before and a.p or nil, a
end
--- Everything as after a boot of the reactor's machine with both services
--- started and one poll done. `keep`: the disk and the rods are as they were.
local guard
local function boot(over, keep)
  if not keep then
    if guard then pcall(guard.stop); pcall(R.controld.stop) end
    reactor.reset(); R.files["/var/lib/reactor-guard.dat"] = nil
  end
  R.guardCfg(over)
  notify._reset(); R.logged = {}; spoken = {}
  R.bootReactor()
  assert(R.controld.start())
  guard = require("reactor-guard")
  assert(guard.start())
  R.pass(1)
  return guard
end
local function rodsIn(level) return all(reactor.targets(1), level) end

print()
print("=== without reactor-guard, nothing on the network moves a rod ===")
do
  reactor.reset(); R.guardCfg()
  local c = R.bootReactor()
  local ons = 0
  local realOn = near_.net.on
  near_.net.on = function(...) ons = ons + 1; return realOn(...) end
  local shim = assert(loadfile(R.LIB .. "etc/rc.d/rbmk-controld.lua"))()
  shim.start(); R.pass(2)
  test("the controller runs", c.running())
  test("...and has asked the network for nothing", ons == 0, ons)
  test("...and has not even loaded the guard", package.loaded["reactor-guard"] == nil)
  local before = list(reactor.targets())
  for _, op in ipairs({ "guard_status", "setpoint", "renew", "scram" }) do
    test("the Master asks for " .. op .. ": no answer", ask(op, { level = 0.1, id = "x" }) == nil)
  end
  R.pass(5)
  test("...no rod moved, no AZ-5", list(reactor.targets()) == before and reactor.az5 == 0
    and not reactor.calls.setLevel and not reactor.calls.setColorLevel)
  shim.stop()
  near_.net.on = realOn
end

print()
print("=== starting it ===")
do
  R.bootReactor()
  local g = require("reactor-guard")
  R.files["/etc/reactor-guard.cfg"] = R.readAll(R.LIB .. "etc/reactor-guard.cfg")
  local ok, why = g.start()
  test("as shipped it refuses, and says what to fill in", ok == false and tostring(why):find("set master in /etc/reactor-guard.cfg", 1, true), why)
  R.files["/etc/reactor-guard.cfg"] = "return { master = "
  test("a broken file refuses too", (g.start()) == false)
  R.files["/etc/reactor-guard.cfg"] = nil
  test("...and a missing one", (g.start()) == false)
  local shim = assert(loadfile(R.LIB .. "etc/rc.d/reactor-guard.lua"))()
  local okP, perr = pcall(shim.start)
  test("the service file turns a refusal into an error rc reports", not okP and tostring(perr):find("set master", 1, true), perr)
  test("...and comes after the controller, on a machine with a network", shim.needs == "net" and shim.deps[1] == "rbmk-controld")
  R.guardCfg()
  ok, why = g.start({ protocol = { TYPE = { MSG = "msg" } } })
  test("a TOS without the packet type is told to update", ok == false and tostring(why):find("update TOS", 1, true), why)
  test("with a master it starts", g.start() == true and g.running())
  test("...and says the controller is not running", R.said("rbmk-controld is not running") ~= nil)
  local a = ask("setpoint", { level = 0.2 })
  test("...so a request is refused, not lost", a and a.refused_by == "no_reading" and a.ok == false, show(a))
  g.stop()
end

print()
print("=== a level is asked for, and the rods go ===")
do
  boot()
  local a, at = ask("setpoint", { level = 0.60, by = "alice" })
  test("the answer says what was asked and what was done", a and a.ok == true and a.requested == 0.60
    and near(a.applied, 0.35) and a.clamped_by == "rate_limit", show(a))
  test("...when it ends, and its id", near(a.reverts_in, 30) and near(a.hold_in, 1800) and type(a.id) == "string", show(a))
  test("...marked as the guard's, with the asker's nonce", a.op == "guard" and a.asked == "setpoint" and a.nonce == "n" .. nonce)
  test("...sent to the Master", at.at == far and at.from == R.REACTOR)
  test("the console was told that, for that colour", rodsIn(0.35) and all(reactor.targets(3), 0.60), list(reactor.targets()))
  R.pass(2)
  test("the rods are there", near(R.controld.reading(1).rods.mean, 0.35))
  a = ask("setpoint", { level = 0.60 })
  test("a second raise at once is refused, and nothing moves", a.ok == false and a.refused_by == "rate_limit"
    and near(a.applied, 0.35) and rodsIn(0.35), show(a))
  a = ask("setpoint", { level = 0.20 })
  test("in is at once", a.ok and near(a.applied, 0.20) and rodsIn(0.20), show(a))
  a = ask("setpoint", { level = 0 / 0 })
  test("NaN is refused", a == nil or a.refused_by == "bad_level", show(a))
  a = ask("setpoint", { level = "0.1" })
  test("a string is refused", a and a.refused_by == "bad_level" and rodsIn(0.20), show(a))
  a = ask("guard_status")
  local s = a and a.status or {}
  test("status: the envelope, the rods, the setpoint", s.enabled and s.controller and s.level == "ok" and s.scram == "none"
    and s.level_max == 0.8 and s.rods == 1 and type(s.rods_now) == "number" and near(s.setpoint and s.setpoint.level, 0.20), show(s))
  test("...the reactor in numbers", s.temp == 400 and s.melt == 50 and s.flux == 100, show(s))
  test("the console refusing is said, in a code", (function()
    reactor.deaf = { setColorLevel = "No control rods found" }
    local x = ask("setpoint", { level = 0.10 }); reactor.deaf = nil
    return x and x.ok == false and x.refused_by == "console_refused" and near(x.applied, 0.20) end)())
  reactor.hull = 850; R.pass(1); a = ask("setpoint", { level = 0.25 })
  test("no raise in a warning", a.refused_by == "not_ok", show(a))
end

print()
print("=== who is heard ===")
do
  boot()
  local before = list(reactor.targets())
  test("another TRUSTED machine with a secret of its own is not", ask("setpoint", { level = 0 }, other) == nil)
  test("...nor for AZ-5", ask("scram", {}, other) == nil and reactor.az5 == 0)
  test("...and the log says so, once", R.count("was dropped") == 1, R.count("was dropped"))
  for name, f in pairs({ ["no nonce"] = { nonce = "NONE" }, ["a table for a nonce"] = { nonce = {} },
      ["a nonce like a book"] = { nonce = ("x"):rep(33) }, ["an empty nonce"] = { nonce = "" } }) do
    f.level = 0
    test(name .. " is ignored", ask("setpoint", f) == nil)
  end
  test("an op it does not have is ignored", ask("turn", { turn_id = 1 }) == nil and ask("lua") == nil and ask("") == nil)
  test("...nothing moved for any of them", list(reactor.targets()) == before, list(reactor.targets()))
  near_.net.handleIncoming(R.MASTER, 42, 1, "return { op = 'setpoint' }")
  local junk = pcall(guard.handle, nil, R.MASTER) and pcall(guard.handle, { payload = 5 }, R.MASTER)
    and pcall(guard.handle, { payload = { op = {}, nonce = "a" } }, R.MASTER)
  test("junk raises nothing", junk)

  -- The Master's address, from a machine that does not hold our secret.
  assert(near_.net.getTrust().setSecret("root", R.MASTER, R.SECRET:reverse(), 3))
  near_.net.invalidateVerification()
  guard.handle({ payload = { op = "setpoint", nonce = "z", level = 0 } }, R.MASTER)
  R.pump()
  test("the Master's address without the shared secret is nobody", list(reactor.targets()) == before)
  assert(near_.net.getTrust().setSecret("root", R.MASTER, R.SECRET, 3))

  boot()
  local n = 0
  for _ = 1, 60 do if ask("guard_status") then n = n + 1 end end
  test("thirty requests in ten seconds are answered, not sixty", n == 30, n)
  local a = ask("scram")
  test("AZ-5 is, whatever came before it", a and a.ok == true and reactor.az5 == 1, show(a))
end

print()
print("=== the deadman ===")
do
  boot()
  local a = ask("setpoint", { level = 0.35 })
  for _ = 1, 6 do R.pass(10); a = ask("renew", { id = a.id }); if not (a and a.ok) then break end end
  test("renewed every ten seconds, it stands for a minute", a and a.ok and rodsIn(0.35), show(a))
  test("...and a renewal says how long it bought", near(a.reverts_in, 30), show(a))
  test("a renewal of something else keeps nothing", ask("renew", { id = "x" }).ok == false and ask("renew").ok == false)
  far.off = true
  R.pass(29)
  test("the link dies: for setpoint_ttl nothing happens", rodsIn(0.35))
  R.pass(2)
  test("...then the rods go in to safe_level", rodsIn(0.10), list(reactor.targets()))
  test("...no other rod moved", all(reactor.targets(3), 0.60))
  test("...the log says why", R.said("Control rods going in to 10% out: the operator agent went silent.") ~= nil, R.logged[#R.logged])
  test("...and so does a box on the screen here", notices():find("went silent", 1, true) ~= nil, notices())
  far.off = nil
  local r = ask("renew", { id = a.id })
  test("back on the air, the old id is told it has ended, and how", r and r.ok == false and r.err == "no_such_setpoint"
    and r.ended == "silent", show(r))
  R.pass(20)
  a = ask("setpoint", { level = 0.60 })
  test("a new request starts from where the rods are", near(a.applied, 0.15), show(a))

  boot({ hold_max = 60 })
  a = ask("setpoint", { level = 0.35 })
  local id, t0, ended = a.id, R.now, nil
  for _ = 1, 20 do R.pass(5); a = ask("renew", { id = id }); if not a.ok then ended = R.now - t0; break end end
  test("however well it is renewed it ends at hold_max", ended and ended >= 60 and ended <= 66 and rodsIn(0.10), ended)
  test("...and says so", a.ended == "hold_max" and R.said("stood for its longest time") ~= nil, show(a))

  boot()
  reactor.put(1, 0.05); R.pass(1)
  ask("setpoint", { level = 0.05 })
  R.pass(31)
  test("rods further in than safe_level are left there", rodsIn(0.05), list(reactor.targets()))
end

print()
print("=== the console will not take the rods back ===")
do
  boot()
  ask("setpoint", { level = 0.35 })
  reactor.deaf = { setColorLevel = "No control rods found" }
  R.pass(31)
  local n = reactor.calls.setColorLevel
  R.pass(10)
  test("it is tried on every poll", reactor.calls.setColorLevel - n == 10, reactor.calls.setColorLevel - n)
  test("the log says so, not on every poll", R.count("error The rods could NOT be put back") == 1, R.count("could NOT be put back"))
  test("...in the console's words", R.said("No control rods found") ~= nil)
  test("...and a box on the screen", notices():find("could NOT", 1, true) ~= nil, notices())
  local a = ask("setpoint", { level = 0.2 })
  test("no request is taken meanwhile", a.refused_by == "reverting", show(a))
  test("the reactor is not scrammed for it", reactor.az5 == 0)
  reactor.deaf = nil
  R.pass(1)
  test("the first poll that can, does", rodsIn(0.10), list(reactor.targets()))
  R.pass(10)
  test("...and then stops", R.controld.running() and guard.status().setpoint == nil and guard.status().last.why == "silent")

  boot()
  ask("setpoint", { level = 0.35 })
  for _, r in ipairs(reactor.rods) do if r.color == 1 then r.color = 2 end end      -- repainted
  R.pass(50)
  test("rods that are no longer in the group: said, and given up", guard.status().setpoint == nil
    and R.said("no such rod is left to put back") ~= nil and guard.status().last.why == "no_rods", show(guard.status().last))
end

print()
print("=== SCRAM ===")
do
  boot()
  ask("setpoint", { level = 0.35 })
  local a = ask("scram", { by = "alice" })
  test("asked for from the Master, AZ-5 is pressed at once", a and a.ok == true and a.how:find("pressAZ5", 1, true)
    and reactor.az5 == 1 and all(reactor.targets(), 0), show(a))
  test("...the log names who asked, and where", R.said("alice asked for it at the cluster Master bbbb0000") ~= nil)
  R.pass(40)
  test("the setpoint is dropped, not 'put back' to safe_level", all(reactor.targets(), 0) and guard.status().setpoint == nil,
    list(reactor.targets()))
  for _, l in ipairs({ 0, 0.05, 0.5 }) do
    a = ask("setpoint", { level = l })
    test("a request for " .. l .. " after it is refused", a.refused_by == "scrammed" and all(reactor.targets(), 0), show(a))
  end
  test("status says scrammed", ask("guard_status").status.scram == "done")
  R.controld.stop(); R.controld.start(); R.pass(1)
  a = ask("setpoint", { level = 0.05 })
  test("until the operator restarts the controller", a.ok == true and near(a.applied, 0.05), show(a))

  boot()
  ask("setpoint", { level = 0.35 })
  reactor.melt = 95; R.pass(1)
  test("the controller's own SCRAM asks nobody", reactor.az5 == 1 and all(reactor.targets(), 0))
  R.pass(40)
  test("...and the deadman leaves the rods at 0 after it", all(reactor.targets(), 0), list(reactor.targets()))

  boot()
  reactor.deaf = { pressAZ5 = "No control rods found" }
  a = ask("scram")
  test("one that no path accepts is answered as failed", a.ok == false and a.how:find("No control rods found", 1, true), show(a))
  test("...and wanted", ask("guard_status").status.scram == "wanted")
  reactor.deaf = nil; R.pass(1)
  test("...until it works", ask("guard_status").status.scram == "done" and all(reactor.targets(), 0))

  -- AZ-5 pressed on the block itself: nobody tells the guard.
  boot()
  ask("setpoint", { level = 0.35 }); R.pass(5)
  R.console.pressAZ5()
  R.pass(60)
  test("AZ-5 pressed at the block is not undone by the deadman", all(reactor.targets(), 0), list(reactor.targets()))
  a = ask("setpoint", { level = 0.05 })
  test("...and the agent is off until a person says otherwise", a.refused_by == "ai_disabled", show(a))
  test("...which a box on the screen says", notices():find("rbmk guard on", 1, true) ~= nil, notices())
end

print()
print("=== the switch, and the ends of the service ===")
do
  boot()
  ask("setpoint", { level = 0.35 })
  test("off", guard.setEnabled(false, "root") == true)
  test("...puts the rods back at once", rodsIn(0.10), list(reactor.targets()))
  test("...and refuses what comes next", ask("setpoint", { level = 0.05 }).refused_by == "ai_disabled")
  test("AZ-5 still works", ask("scram").ok == true)
  boot({ ai_enabled = "false" })
  test("it can come up off", ask("setpoint", { level = 0.05 }).refused_by == "ai_disabled")
  guard.setEnabled(true, "root")
  test("...and be switched on", ask("setpoint", { level = 0.05 }).ok == true)

  boot()
  ask("setpoint", { level = 0.35 })
  guard.stop()
  test("stopping the service puts the rods back", rodsIn(0.10), list(reactor.targets()))
  test("...and nothing is heard any more", ask("setpoint", { level = 0.05 }) == nil and ask("scram") == nil and reactor.az5 == 0)

  boot()
  ask("setpoint", { level = 0.35 })
  R.controld.stop()
  test("stopping the CONTROLLER puts them back first: nobody would be left to", rodsIn(0.10), list(reactor.targets()))

  boot()
  ask("setpoint", { level = 0.35 })
  reactor.deaf = { setColorLevel = "No control rods found" }
  guard.stop()
  reactor.deaf = nil
  test("stopped while the console refuses, it says the rods are still out", R.said("still at 35% out") ~= nil)
  R.pass(2)
  test("...and the controller goes on trying until it has them in", rodsIn(0.10), list(reactor.targets()))

  -- The machine restarts under a setpoint: no stop, no warning.
  boot()
  ask("setpoint", { level = 0.35 }); R.pass(5)
  test("a standing setpoint is on disk", R.files["/var/lib/reactor-guard.dat"] ~= nil)
  boot(nil, true)
  test("after a restart the rods go back by themselves", rodsIn(0.10), list(reactor.targets()))
  test("...which is said, and forgotten", R.said("this machine restarted under a setpoint") ~= nil
    and R.files["/var/lib/reactor-guard.dat"] == nil)
  boot()
  local write = R.fs.writeFile
  R.fs.writeFile = function() return false, "disk full" end
  --! Pinned as "the level stands" until the review of 2026-12-23: rods out,
  --! and a restart that knows nothing of it. test_reactor_faults.lua has more.
  test("a disk that will not take the note: no rod comes out", ask("setpoint", { level = 0.35 }).refused_by == "no_record" and rodsIn(0.30))
  test("...and the log says why", R.said("disk full") ~= nil)
  R.fs.writeFile = write
  boot()
  R.files["/var/lib/reactor-guard.dat"] = "9 all"
  reactor.put(1, 0.5); boot(nil, true)
  --! And this as "moves nothing": there is a file, so something stood.
  test("a file that makes no sense: the rods go in", rodsIn(0.10), list(reactor.targets()))
end

print()
print("=== `rbmk guard`, for the person at the reactor ===")
do
  local ROOT, BOB = { user = "root", tier = 3 }, { user = "bob", tier = 1 }
  local function run(args, session)
    local lines = {}
    R.cmd.run(args, function(s) lines[#lines + 1] = tostring(s) end, { session = session })
    return table.concat(lines, "\n")
  end
  local function has(s, w) return s:find(w, 1, true) ~= nil end
  boot()
  local t = run({ "guard" }, BOB)
  test("anybody may look", has(t, "bbbb0000") and has(t, "rod group 1 (yellow)") and has(t, "0% to 80%"), t)
  test("...and see that nothing is set", has(t, "none"), t)
  test("...where the rods are, and which way is in", has(t, "30% out") and has(t, "0% is fully in"), t)
  ask("setpoint", { level = 0.60, by = "alice" })
  ask("setpoint", { level = 0.60 })
  t = run({ "guard" }, BOB)
  test("the setpoint, who asked and when it ends", has(t, "35% out") and has(t, "alice") and has(t, "30s"), t)
  test("the last refusals", has(t, "60%") and has(t, "one raise every 10s"), t)
  t = run({ "guard", "off" }, BOB)
  test("a user may not switch it off", has(t, "admin") and rodsIn(0.35), t)
  t = run({ "guard", "off" }, nil)
  test("...nor somebody nobody can name", has(t, "admin") and rodsIn(0.35), t)
  t = run({ "guard", "off" }, ROOT)
  test("an admin may, and the rods go back at once", rodsIn(0.10) and has(t, "10%"), t)
  test("...by name in the log", R.said("switched off at this reactor by root") ~= nil)
  t = run({ "guard" }, BOB)
  test("...and it shows", has(t, "OFF") and has(t, "rbmk guard on"), t)
  t = run({ "guard", "on" }, BOB)
  test("a user may not switch it on", guard.status().enabled == false, t)
  run({ "guard", "on" }, ROOT)
  test("an admin may", guard.status().enabled == true)
  test("an unknown word changes nothing", has(run({ "guard", "onn" }, ROOT), "rbmk guard on") and guard.status().enabled)
  boot({ rods = "nil", level_max = '"0.5"' })
  t = run({ "guard" }, BOB)
  test("no rod group chosen is said with what to do", has(t, "rods") and has(t, "/etc/reactor-guard.cfg"), t)
  test("...and so is what was wrong with the config", has(t, "level_max"), t)
  guard.stop()
  t = run({ "guard" }, BOB)
  test("not running: what that means, and how to start it", has(t, "not running") and has(t, "service start reactor-guard"), t)
  test("...and switching it is refused", has(run({ "guard", "on" }, ROOT), "not running"))
  R.bootReactor(); package.loaded["reactor-guard"] = nil
  t = run({ "guard" }, BOB)
  test("looking does not load the service", has(t, "not running") and package.loaded["reactor-guard"] == nil, t)
end

print()
print("=== the intercom ===")
do
  boot({ announce = "true" })
  package.loaded["intercom"] = nil
  local a = ask("setpoint", { level = 0.35 })
  test("without the intercom package, nothing is missing", a and a.ok == true)
  package.loaded["intercom"] = intercom
  boot({ announce = "true" })
  ask("setpoint", { level = 0.35 })
  test("a raise is said before it happens", #spoken == 1 and spoken[1].text:find("coming out to 35%", 1, true), spoken[1] and spoken[1].text)
  ask("setpoint", { level = 0.20 })
  test("pushing in is not", #spoken == 1)
  R.pass(31)
  test("the rods going back is", #spoken == 2 and spoken[2].text:find("going in to 10%", 1, true), spoken[2] and spoken[2].text)
  boot({ announce = "false" })
  ask("setpoint", { level = 0.35 })
  test("announce = false is silence", #spoken == 0)
  package.loaded["intercom"] = nil
end

print()
print(string.format("Results: %d passed, %d failed", passed, failed))
if failed > 0 then print("*** TESTS FAILED ***"); os.exit(1) end
print("*** ALL TESTS PASSED ***")
