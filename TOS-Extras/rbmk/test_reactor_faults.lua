-- SPDX-License-Identifier: GPL-3.0-or-later
-- Copyright (C) 2026 Discover! Interactive
-- ╔══════════════════════════════════════════════════════════════╗
-- ║  Test: what goes wrong at a reactor, and where the rods end  ║
-- ║                                                              ║
-- ║  One rule behind all of it: when nobody can say how things   ║
-- ║  stand, the rods go in or stay in. The power fails under a   ║
-- ║  level, a file is damaged, a channel stops answering, a rod  ║
-- ║  has no power, the wrong console is found first. The machine ║
-- ║  is guard_rig.lua's; what works when nothing goes wrong is   ║
-- ║  test_reactor_guard.lua's.                                   ║
-- ╚══════════════════════════════════════════════════════════════╝
-- Run: lua rbmk/test_reactor_faults.lua   (from the TOS-Extras root)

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
local function has(s, w) return tostring(s):find(w, 1, true) ~= nil end
local CFG = R.files["/etc/rbmk.cfg"]

print("=== which console ===")
do
  -- Components come in no particular order; the rig lists them by address.
  local CRANE = "a0a0a0a0-0000-4000-8000-0000000000a0"
  local crane = { setCraneRotation = R.method("setCraneRotation", function() end) }
  reactor.reset()
  R.COMPONENTS[CRANE] = { "rbmk_crane", crane }
  local c = R.bootReactor()
  local ok, why = c.start()
  test("another of the mod's machines found first is not taken for the console", ok == true, why)
  R.pass(1)
  test("...so the core is watched", c.state().level == "ok", c.state().level)
  c.stop()
  local lines = {}
  R.cmd.run({ "scram" }, function(s) lines[#lines + 1] = tostring(s) end)
  test("...and `rbmk scram` presses the right one", reactor.az5 == 1, table.concat(lines, "|"))
  -- What a machine that is only a display shows: the broadcast, not a crane.
  local skala = require("rbmk-skala")
  local kinds = {}
  local realLocal, realNet = skala.localSource, skala.netSource
  skala.localSource = function(...) kinds[#kinds + 1] = "local"; return realLocal(...) end
  skala.netSource = function(...) kinds[#kinds + 1] = "net"; error("enough", 0) end
  R.COMPONENTS[R.CONSOLE], reactor.console = nil, R.COMPONENTS[R.CONSOLE]
  pcall(skala.run, { display = {}, cfg = {}, mode = "auto" })
  test("...and a display with a crane on it listens to the controller", kinds[1] == "net", kinds[1])
  skala.localSource, skala.netSource = realLocal, realNet
  R.COMPONENTS[R.CONSOLE] = reactor.console
  -- A console of a type nobody listed, with a profile written after a survey.
  local old = R.COMPONENTS[R.CONSOLE]
  R.COMPONENTS[R.CONSOLE] = { "my_reactor_thing", old[2] }
  R.files["/etc/rbmk.cfg"] = 'return { profile = { driver = "ntm-console" } }'
  c = R.bootReactor()
  ok, why = c.start()
  test("a console of another type: the one the profile fits, not the first", ok == true, why)
  c.stop()
  R.COMPONENTS[R.CONSOLE] = old
  R.files["/etc/rbmk.cfg"] = CFG
  R.COMPONENTS[CRANE] = nil

  -- Two consoles, no choice made: always the same one, and it is said.
  local TWIN = "b0b0b0b0-0000-4000-8000-0000000000b0"
  R.COMPONENTS[TWIN] = R.COMPONENTS[R.CONSOLE]; R.logged = {}
  c = R.bootReactor(); c.start()
  test("two consoles and none chosen: the log says so", R.said("2 consoles are linked") ~= nil, R.logged[1])
  c.stop(); R.COMPONENTS[TWIN] = nil

  -- A console pinned by address that is not there. The one that is there
  -- may be another reactor's.
  reactor.reset(); R.logged = {}
  R.files["/etc/rbmk.cfg"] = 'return { address = "beef" }'
  c = R.bootReactor()
  ok, why = c.start()
  test("a pinned console that is not there: no other is taken instead", ok == false and has(why, "beef"), why)
  test("...and the log says which one is missing", R.said("beef") ~= nil, R.logged[#R.logged])
  c.stop(); lines = {}
  R.cmd.run({ "scram" }, function(s) lines[#lines + 1] = tostring(s) end)
  test("...`rbmk scram` presses nobody else's, and says it failed", reactor.az5 == 0 and has(lines[1], "FAILED")
    and has(lines[2], "beef"), table.concat(lines, "|"))
  -- The hard-wired line does not need a console.
  local out = {}
  R.COMPONENTS["e5e5e5e5-0000-4000-8000-0000000000e5"] = { "redstone", { setOutput = R.method("setOutput", function(s, v) out[s] = v end) } }
  R.files["/etc/rbmk.cfg"] = 'return { address = "beef", az5RedstoneSide = 3 }'; lines = {}
  R.cmd.run({ "scram" }, function(s) lines[#lines + 1] = tostring(s) end)
  test("...but fires the redstone line", out[3] == 15 and has(lines[1], "SCRAM fired"), table.concat(lines, "|"))
  R.COMPONENTS["e5e5e5e5-0000-4000-8000-0000000000e5"] = nil
  R.files["/etc/rbmk.cfg"] = 'return { address = "beef" }'; lines = {}
  R.cmd.run({ "status" }, function(s) lines[#lines + 1] = tostring(s) end)
  test("...`rbmk status` says so too, instead of showing another reactor", has(table.concat(lines, "|"), "beef")
    and not has(table.concat(lines, "|"), "melting"), table.concat(lines, "|"))
  R.files["/etc/rbmk.cfg"] = 'return { address = "c0c0" }'
  c = R.bootReactor()
  test("...and one that is there is", c.start() == true)
  c.stop()
  local shim = assert(loadfile(R.LIB .. "etc/rc.d/rbmk-controld.lua"))()
  test("a console that comes back late is still found: the supervisor does not give up", (shim.maxRestart or 5) > 100000, shim.maxRestart)
  R.files["/etc/rbmk.cfg"] = CFG
end

print()
print("=== the hard-wired AZ-5 line ===")
do
  -- It is what is left when the console cannot be used, and it only shows
  -- that it was set up wrong on the day it is needed.
  local CARD = "e5e5e5e5-0000-4000-8000-0000000000e5"
  local out = {}
  local card = { "redstone", { setOutput = R.method("setOutput", function(s, v) out[s] = v end) } }
  local function run(...)
    local lines = {}
    R.cmd.run({ ... }, function(s) lines[#lines + 1] = tostring(s) end)
    return table.concat(lines, "|")
  end
  local function line(v) R.files["/etc/rbmk.cfg"] = "return { az5RedstoneSide = " .. v .. " }" end
  local c

  reactor.reset(); R.COMPONENTS[CARD] = card
  line('"back"')
  local said = run("scram")
  test("a side given by its name is that side", out[2] == 15 and has(said, "redstone side 2"), said)

  -- With the console's own AZ-5 there, a line that cannot work is said.
  line('"behind"'); R.logged = {}
  c = R.bootReactor()
  test("a side there is none of: the reactor is still watched", c.start() == true)
  test("...the log says the line does not work", R.said("az5RedstoneSide") ~= nil, table.concat(R.logged, "|"))
  test("...so does `rbmk status`", has(run("status"), "az5RedstoneSide"), run("status"))
  test("...and `rbmk limits`", has(run("limits"), "az5RedstoneSide"), run("limits"))
  c.stop()
  said = run("scram")
  test("...and `rbmk scram` tells the console's from the line's", has(said, "console.pressAZ5") and has(said, "az5RedstoneSide"), said)
  line("7"); test("nor is there a side 7", has(run("limits"), "az5RedstoneSide"), run("limits"))
  line("3"); test("one that works is shown", has(run("limits"), "side 3"), run("limits"))

  -- Without it the line is the only way to shut the core down.
  local press = R.console.pressAZ5
  R.console.pressAZ5 = nil
  for _, case in ipairs({ { '"behind"', true }, { "7", true }, { "3", false } }) do
    line(case[1]); R.COMPONENTS[CARD] = case[2] and card or nil
    local what = case[1] .. (case[2] and "" or " with no redstone card")
    c = R.bootReactor()
    local ok, why = c.start()
    test("no console AZ-5 and " .. what .. ": it does not start, as with no line at all", ok == false and has(why, "SCRAM"),
      tostring(ok) .. " " .. tostring(why))
    test("...and the survey does not say it is usable", not has(run("survey"), "usable:  YES"), run("survey"))
    c.stop()
  end
  line("3"); R.COMPONENTS[CARD] = card
  c = R.bootReactor()
  test("...and with a line that works it starts", c.start() == true)
  c.stop()
  R.console.pressAZ5 = press
  R.COMPONENTS[CARD] = nil
  R.files["/etc/rbmk.cfg"] = CFG
end

print()
print("=== what the panel says of the service ===")
do
  --! `rbmk status` said these from the start. The panel is what people look
  --! at, and it said OK in green.
  reactor.reset()
  local skala = require("rbmk-skala")
  local function panel()
    local st = skala.localSource({}).poll(R.now)
    return st.level, table.concat(st.why, "|")
  end
  local c = R.bootReactor()
  local level, why = panel()
  test("with nothing supervising, the panel does not say OK", level == "warn" and has(why, "not running"), level .. " " .. why)
  c.start(); R.pass(2)
  level, why = panel()
  test("supervised and well it says OK", level == "ok" and why == "", level .. " " .. why)
  c.requestScram("a test"); R.pass(2)
  level, why = panel()
  test("scrammed and cool again, the panel says it is scrammed", level == "warn" and has(why, "SCRAM fired") and has(why, "a test"),
    level .. " " .. why)
  local f = R.frame and R.frame()
  test("...and so does what the other screens are sent", f and f.level == "warn" and has(table.concat(f.why or {}, "|"), "SCRAM fired"),
    f and (f.level .. " " .. table.concat(f.why or {}, "|")) or "no frame")
  test("...the guard is still told the reading itself", c.reading("all").level == "ok" and c.reading("all").scrammed == true)
  c.stop()
end

print()
print("=== the controller's own config is damaged ===")
do
  reactor.reset(); R.logged = {}
  R.files["/etc/rbmk.cfg"] = "return { limits = { tempScram = 600 }, az5Redst"
  local c = R.bootReactor()
  test("the reactor is still watched", c.start() == true)
  test("...and the log says whose limits are in force", R.said("/etc/rbmk.cfg") ~= nil and R.said("default") ~= nil, table.concat(R.logged, "|"))
  R.pass(2)
  test("...the panel shows a warning, not OK", c.state().level == "warn", c.state().level)
  local own = require("rbmk-skala").localSource({}).poll(R.now)
  test("...on the controller's own screen too, with the reason", own.level == "warn" and has(table.concat(own.why, "|"), "rbmk.cfg"),
    own.level .. " " .. table.concat(own.why, "|"))
  test("...so nobody withdraws a rod on limits nobody chose", select(2, c.moveRods(1, 0.35, "t")) == "not_ok")
  test("...and pushing in works", c.moveRods(1, 0.10, "t") == true)
  test("...nothing is scrammed for it", reactor.az5 == 0)
  c.stop()
  R.files["/etc/rbmk.cfg"] = nil; R.logged = {}
  c = R.bootReactor(); c.start(); R.pass(2)
  test("no file at all is a choice: the defaults, and OK", c.state().level == "ok" and R.said("rbmk.cfg") == nil, c.state().level)
  c.stop()
  R.files["/etc/rbmk.cfg"] = CFG
end

print()
print("=== a poll that cannot read ===")
do
  reactor.reset(); R.logged = {}
  local c = R.bootReactor()
  c.start(); R.pass(2)
  local read = R.cmd.read
  R.cmd.read = function() error("not enough memory", 0) end
  local ok, err = pcall(R.pass, 10)
  test("an error in the scan does not end the poll", ok, err)
  test("...it is a reading that went missing, and that is a SCRAM", reactor.az5 >= 1 and c.state().scrammed, show(c.state()))
  R.cmd.read = read
  c.stop()
end

print()
print("=== AZ-5 was pressed, and the rods are still out ===")
do
  reactor.reset(); R.logged = {}
  local c = R.bootReactor()
  c.start(); R.pass(2)
  reactor.stuck = true                       -- ReaSim rods without power
  reactor.melt = 95
  R.pass(50)
  test("pressed once, and given the time rods take", reactor.az5 == 1, reactor.az5)
  R.pass(30)
  test("a minute on, over the limit with rods still out: pressed again", reactor.az5 == 2, reactor.az5)
  test("...and the log says how far out they are", R.said("80% out") ~= nil, R.logged[#R.logged])
  reactor.stuck = false
  R.pass(130)
  test("...and once they are in, no more", reactor.az5 == 3 or reactor.az5 == 2, reactor.az5)
  local n = reactor.az5
  -- Shut down, and somebody pulls the rods out again without restarting it.
  reactor.melt = 50; reactor.put(nil, 0.5)
  R.pass(120)
  test("a person who withdraws rods after it, with the core cool, is left alone", reactor.az5 == n and c.state().scrammed, reactor.az5 - n)
  reactor.melt = 95
  R.pass(1)
  test("...but the core is not unprotected: over the limit again, AZ-5 again", reactor.az5 == n + 1 and all(reactor.targets(), 0), reactor.az5 - n)
  c.stop()
end

-- ══ The two machines ═════════════════════════════════════════════════
local protocol = require("kernel.net.protocol")
local TYPE = protocol.TYPE
local near_, far = R.node(R.REACTOR), R.node(R.MASTER)      -- the reactor's machine, the Master
R.trust(near_, far)
package.loaded["kernel.net"] = near_.net
local notify = dofile(R.TOS .. "tos/kernel/notify.lua")
package.loaded["kernel.notify"] = notify
local function notices() local t = {}; for _, n in ipairs((notify.pending(0))) do t[#t + 1] = n.message end return table.concat(t, "\n") end
local answer, nonce = nil, 0
far.net.on(TYPE.AI_RES, function(pkt) answer = pkt.payload end)
--- Send the reactor a request as the Master does, and return what came back.
local function ask(op, fields)
  nonce, answer = nonce + 1, nil
  local payload = { op = op, nonce = "n" .. nonce, ticket = op == "setpoint" and R.ticket() or nil }
  for k, v in pairs(fields or {}) do payload[k] = v end
  far.net.send(R.REACTOR, protocol.makePacket(TYPE.AI_REQ, payload, { to = R.REACTOR }))
  R.pump()
  return answer
end
local STATE = "/var/lib/reactor-guard.dat"
local guard
--- The reactor's machine starts. `o.keep`: after a power cut, so the disk
--- and the rods are as they were. `o.cfg`: the guard's config as it stands
--- on the disk, else a good one. Returns what the guard's start() said.
local function boot(o)
  o = o or {}
  if not o.keep then
    if guard then pcall(guard.stop); pcall(R.controld.stop) end
    reactor.reset(); R.files[STATE] = nil
  end
  if o.cfg then R.files["/etc/reactor-guard.cfg"] = o.cfg elseif not o.leave then R.guardCfg(o.over) end
  notify._reset(); R.logged = {}
  R.bootReactor()
  R.controld.start()
  guard = nil
  local ok, why
  if o.net ~= false then guard = require("reactor-guard"); ok, why = guard.start() end
  R.pass(o.wait or 1)
  return ok, why
end
local function rodsIn(level) return all(reactor.targets(1), level) end
--- The agent holds the rods at 35%.
local function held(over)
  boot({ over = over })
  assert(ask("setpoint", { level = 0.35 }).ok)
  R.pass(5)
end

print()
print("=== the power fails while the agent holds a level ===")
do
  -- What the guard needs to START is not needed to put the rods back.
  held()
  local ok, why = boot({ keep = true, cfg = "return { master = " })
  test("its config is damaged: it will not start", ok == false)
  test("...and says that, not that no master was set", has(why, "damaged") and has(why, "/etc/reactor-guard.cfg")
    and not has(why, "no master"), why)
  local t = {}
  R.cmd.run({ "guard" }, function(s) t[#t + 1] = tostring(s) end)
  t = table.concat(t, "|")
  test("...`rbmk guard` gives the reason, not how to set it up", has(t, "not running") and has(t, "damaged")
    and not has(t, "fill that in"), t)
  test("...and the rods still go in, all the way: nobody knows what was safe", rodsIn(0), list(reactor.targets()))
  test("...no other rod is touched", all(reactor.targets(3), 0.60))
  test("...once", R.files[STATE] == nil and reactor.calls.setColorLevel ~= nil)

  held()
  boot({ keep = true, net = false })
  test("its network card is gone, and with it the whole service: the rods go in", rodsIn(0.10), list(reactor.targets()))
  test("...and the log says why", R.said("this machine restarted under a setpoint") ~= nil, R.logged[#R.logged])

  -- A record nobody can read says that something stood, and not what.
  for _, junk in ipairs({ "", "9 all", "level=0.35", "level=0.3500 rods=1 id=x", "level=7 rods=1 id=x end",
      "level=0.35 rods=9 id=x end", ("\0"):rep(40) }) do
    boot(); R.files[STATE] = junk
    reactor.put(1, 0.5); boot({ keep = true, leave = true })
    test(string.format("a record that reads %q: the rods go in", junk:gsub("%z+", "(zeros)")), rodsIn(0.10), list(reactor.targets()))
  end
  test("...it is said, and the agent stays off", R.said("could not be read") ~= nil
    and ask("setpoint", { level = 0.05 }).refused_by == "ai_disabled", R.logged[#R.logged])
  guard.setEnabled(true, "root")
  test("...until somebody has looked", ask("setpoint", { level = 0.05 }).ok == true)

  -- The Master went on renewing while the machine was down.
  boot(); local id = ask("setpoint", { level = 0.35 }).id
  R.pass(5); boot({ keep = true, wait = 0 })
  local a = ask("renew", { id = id })
  test("the Master's renewal does not keep it", a.ok == false and a.ended == "restart", show(a))
  R.pass(1)
  a = ask("renew", { id = id })
  test("...and is told why, afterwards too", rodsIn(0.10) and a.ok == false and a.ended == "restart", show(a))
end

print()
print("=== the note is written before the rods come out ===")
do
  boot()
  local order, write = {}, R.fs.writeFile
  R.fs.writeFile = function(p, d) if p == STATE then order[#order + 1] = "note " .. list(reactor.targets(1)) end; return write(p, d) end
  ask("setpoint", { level = 0.35 })
  test("a raise is on disk before the console hears of it", order[1] == "note 0.300 0.300" and rodsIn(0.35), order[1])

  -- A console that refuses: what the note says is not what stands.
  boot(); reactor.deaf = { setColorLevel = "No control rods found" }
  ask("setpoint", { level = 0.35 })
  test("a raise the console refused leaves no note", R.files[STATE] == nil, R.files[STATE])

  boot()
  R.fs.writeFile = function(p) if p == STATE then return false, "disk full" end return true end
  local a = ask("setpoint", { level = 0.35 })
  test("a disk that will not take it: no rod comes out", a.ok == false and a.refused_by == "no_record" and rodsIn(0.30), show(a))
  test("...and the answer says what is wrong", has(a.detail, "disk full"), a.detail)
  a = ask("setpoint", { level = 0.20 })
  test("...in still goes", a.ok == true and rodsIn(0.20), show(a))
  test("...and the log says what that costs", R.said("disk full") ~= nil and R.said("the rods stay where the agent put them") ~= nil)
  R.fs.writeFile = write
  R.pass(31)
  test("...when there is room again it is written, if it still stands", R.files[STATE] == nil)
end

print()
print("=== what a person or a SCRAM decided outlives the power ===")
do
  held()
  R.console.pressAZ5()
  R.pass(3)
  boot({ keep = true })
  local a = ask("setpoint", { level = 0.05 })
  test("rods put in by hand: the agent is still off after a restart", a.refused_by == "ai_disabled" and all(reactor.targets(), 0), show(a))
  guard.setEnabled(true, "root")
  test("...until `rbmk guard on`", ask("setpoint", { level = 0.05 }).ok == true)
  R.pass(1); boot({ keep = true })
  test("...which is remembered too", ask("setpoint", { level = 0.05 }).refused_by ~= "ai_disabled")

  boot(); guard.setEnabled(false, "root"); boot({ keep = true })
  test("switched off by an admin: off after a restart", ask("setpoint", { level = 0.05 }).refused_by == "ai_disabled")

  held()
  ask("scram"); R.pass(1); boot({ keep = true })
  a = ask("setpoint", { level = 0.05 })
  test("scrammed, and the power failed: that is nobody clearing the SCRAM", a.refused_by == "ai_disabled" and all(reactor.targets(), 0), show(a))
  local lines = {}
  R.cmd.run({ "guard" }, function(s) lines[#lines + 1] = tostring(s) end, {})
  test("...`rbmk guard` says that is why", has(table.concat(lines, "|"), "scrammed"), lines[1])
  guard.setEnabled(true, "root")
  test("...a person is", ask("setpoint", { level = 0.05 }).ok == true)

  held()
  ask("scram"); R.pass(1); R.controld.stop(); R.controld.start(); R.pass(1); boot({ keep = true })
  test("a SCRAM somebody cleared before the restart stays cleared", ask("setpoint", { level = 0.05 }).ok == true)

  -- A SCRAM no path would take, and then the power goes.
  held()
  reactor.deaf = { pressAZ5 = "No control rods found" }
  a = ask("scram"); R.pass(40)
  test("a SCRAM that is still being tried keeps the note", a.ok == false and R.files[STATE] ~= nil and rodsIn(0.35), R.files[STATE])
  reactor.deaf = nil
  boot({ keep = true })
  test("after a restart it is carried out", reactor.az5 == 1 and all(reactor.targets(), 0) and R.controld.state().scrammed,
    reactor.az5 .. " " .. list(reactor.targets()))
  test("...and the log says whose it was", R.said("before this machine restarted") ~= nil)
end

print()
print("=== a scan with holes in it ===")
do
  -- One lagging rod and one bad channel are not a person at the lever.
  boot()
  reactor.rods[1].speed = 0.005
  ask("setpoint", { level = 0.35 }); R.pass(3)   -- the other one is there already
  reactor.bad["5,5"] = true; R.pass(1)
  reactor.bad = {}; R.pass(2)
  test("a channel that missed one scan is not somebody putting the rods in", guard.status().enabled == true
    and R.said("by hand") == nil, R.logged[#R.logged])

  held()
  reactor.bad["5,5"], reactor.bad["9,5"] = true, true
  R.pass(60)
  test("rods it cannot see are not rods that are gone", R.said("no such rod is left") == nil, R.logged[#R.logged])
  test("...they are sent in", rodsIn(0.10), list(reactor.targets()))

  held()
  reactor.bad["5,5"], reactor.bad["9,5"] = true, true
  boot({ keep = true, wait = 15 })
  test("...after a restart as well, all the way, when nobody knows where they were", rodsIn(0)
    and R.said("no such rod is left") == nil, list(reactor.targets()))
end

print()
print("=== rods that were told to go in, and do not ===")
do
  held()
  reactor.stuck = true
  R.pass(27)
  test("told to go in when the Master goes silent", rodsIn(0.10), list(reactor.targets()))
  R.pass(65)
  test("a minute later they are still out: said", R.said("35% out") ~= nil and notices():find("power", 1, true) ~= nil, notices())
  local n = reactor.calls.setColorLevel
  R.pass(61)
  test("...and they are told again", reactor.calls.setColorLevel == n + 1, reactor.calls.setColorLevel - n)
  reactor.stuck = false
  R.pass(130); n = reactor.calls.setColorLevel
  R.pass(130)
  test("...until they are in, and no longer", reactor.calls.setColorLevel == n, reactor.calls.setColorLevel - n)

  held(); R.pass(27)
  test("a person who pulls them out again a moment later", rodsIn(0.10))
  R.pass(10); reactor.put(1, 0.5); R.pass(130)
  test("...is not worked against", rodsIn(0.5), list(reactor.targets()))
end

print()
print("=== the deadman itself fails ===")
do
  held()
  local rules = require("rbmk.guard")
  local due = rules.due
  rules.due = function() error("not enough memory", 0) end
  R.pass(3)
  test("for a few polls it is only said", rodsIn(0.35) and R.said("not enough memory") ~= nil, list(reactor.targets()))
  R.pass(10)
  test("then the controller puts the rods in without it", rodsIn(0), list(reactor.targets()))
  rules.due = due
end

print()
print("=== an order from another time ===")
do
  -- Everything the Master said, off the air, sealed as it was. The kernel
  -- drops what it has seen before, and forgets what it has seen when the
  -- machine restarts.
  boot()
  local heard = {}
  R.onAir = function(from, _, data) if from.addr == R.MASTER then heard[#heard + 1] = data end end
  assert(ask("setpoint", { level = 0.35 }).ok)
  R.onAir = nil
  near_ = R.node(R.REACTOR); R.trust(near_, far)
  package.loaded["kernel.net"] = near_.net
  boot()
  test("(a new day at the reactor)", rodsIn(0.30) and #heard > 0)
  for _, data in ipairs(heard) do near_.net.handleIncoming(R.MASTER, 42, 1, data); R.pump() end
  test("yesterday's order played back moves nothing", rodsIn(0.30) and guard.status().setpoint == nil, list(reactor.targets()))
  assert(ask("setpoint", { level = 0.05 }))
  test("...the Master's own order does", rodsIn(0.05), list(reactor.targets()))

  -- One that was on its way while a later one was taken.
  boot()
  local ticket = R.ticket()
  assert(ask("setpoint", { level = 0.35, ticket = ticket }).ok)
  R.pass(12)
  local a = ask("setpoint", { level = 0.60, ticket = ticket })
  test("an order from before the last one is refused", a.ok == false and a.refused_by == "stale" and rodsIn(0.35), show(a))
  test("...with what the next one has to carry", a.ticket == R.ticket() and a.ticket ~= ticket, show(a))
  a = ask("setpoint", { level = 0.60, ticket = a.ticket })
  test("...which is taken", a.ok == true and rodsIn(0.40), show(a))
  test("one that carries nothing is refused too", ask("setpoint", { level = 0.05, ticket = "" }).refused_by == "stale")
end

print()
print("=== AZ-5 from the Master with nobody watching the core ===")
do
  held()
  R.controld.stop()
  local a = ask("scram", { by = "alice" })
  test("rbmk-controld is stopped: AZ-5 is pressed all the same", a.ok == true and reactor.az5 == 1 and all(reactor.targets(), 0), show(a))
  R.controld.start(); R.pass(1); R.controld.stop()
  reactor.deaf = { pressAZ5 = "No control rods found" }
  a = ask("scram")
  test("...and when that fails, the answer does not promise another try", a.ok == false and a.retried == false, show(a))
  R.controld.start(); R.pass(1)
  a = ask("scram")
  test("...as it does while the controller runs", a.ok == false and a.retried == true, show(a))
  reactor.deaf = nil
end

print()
print(string.format("Results: %d passed, %d failed", passed, failed))
if failed > 0 then print("*** TESTS FAILED ***"); os.exit(1) end
print("*** ALL TESTS PASSED ***")
