-- SPDX-License-Identifier: GPL-3.0-or-later
-- Copyright (C) 2026 Discover! Interactive
-- ╔══════════════════════════════════════════════════════════════╗
-- ║  Test: ai-exec and a reactor-guard, over the network         ║
-- ║                                                              ║
-- ║  Three machines, each a REAL kernel.net: the Master running  ║
-- ║  the real ai-exec, the reactor running the real controller   ║
-- ║  and the real guard (rbmk/guard_rig.lua), and an uplink that ║
-- ║  answers turns with whatever intent the test wants.          ║
-- ║                                                              ║
-- ║  What is pinned: the three verbs, what the operator and the  ║
-- ║  model are told, that renewals stop with the agent, that     ║
-- ║  neither peer's answer can pass for the other's, and what    ║
-- ║  the Master says when the guard goes quiet.                  ║
-- ╚══════════════════════════════════════════════════════════════╝
-- Run: lua cluster/ai-exec/test_ai_exec_guard.lua   (from the TOS-Extras root)

local passed, failed = 0, 0
local function test(name, cond, detail)
  if cond then passed = passed + 1; print("  PASS: " .. name)
  else
    failed = failed + 1
    print("  FAIL: " .. name .. (detail ~= nil and ("  (" .. tostring(detail) .. ")") or ""))
  end
end

local R
for _, p in ipairs({ "rbmk/guard_rig.lua", "TOS-Extras/rbmk/guard_rig.lua", "../../rbmk/guard_rig.lua" }) do
  local chunk = loadfile(p)
  if chunk then R = chunk(); break end
end
assert(R, "rbmk/guard_rig.lua not found")
package.path = R.EXTRAS .. "cluster/ai-exec/usr/lib/?.lua;" .. package.path
local reactor = R.reactor
local serialize = require("kernel.serialize")
local protocol = require("kernel.net.protocol")
local TYPE = protocol.TYPE

local function show(t)
  if type(t) ~= "table" then return tostring(t) end
  local o = {}
  for k, v in pairs(t) do o[#o + 1] = tostring(k) .. "=" .. show(v) end
  table.sort(o); return "{" .. table.concat(o, " ") .. "}"
end
local function near(a, b) return type(a) == "number" and math.abs(a - b) < 0.006 end
local function has(s, w) return tostring(s):find(w, 1, true) ~= nil end

-- ── Three machines ───────────────────────────────────────────────────
local at, master, uplink = R.node(R.REACTOR), R.node(R.MASTER), R.node(R.OTHER)
R.trust(at, master)
R.trust(master, uplink, ("u"):rep(32))
R.trust(at, uplink, ("v"):rep(32))              -- a machine the reactor also trusts
package.loaded["kernel.net"] = at.net
package.loaded["kernel.notify"] = dofile(R.TOS .. "tos/kernel/notify.lua")      -- the reactor's
local boxes = dofile(R.TOS .. "tos/kernel/notify.lua")                          -- the Master's

local mlog = {}
local function logger(l) return function(_, m) mlog[#mlog + 1] = l .. " " .. tostring(m) end end
local events = {}
local exec
local function said(w) for _, l in ipairs(mlog) do if has(l, w) then return l end end end
local function count(list, w) local n = 0; for _, l in ipairs(list) do if has(l, w) then n = n + 1 end end return n end
local function notices() local t = {}; for _, n in ipairs((boxes.pending(0))) do t[#t + 1] = n.message end return t end
local function transcript() local t = {}; for _, e in ipairs(exec.transcript(0)) do t[#t + 1] = e.text end return t end

local ROOTC, ADMINC = { user = "root", tier = 3 }, { user = "alice", tier = 2 }

local cluster = nil                                      -- what cluster.api says; nil: clusterd is not up
local function bootMaster(cfg)
  if exec then exec.stop(); master.deafen() end
  for _, m in ipairs({ "ai.exec", "ai.guard" }) do package.loaded[m] = nil end
  mlog, events = {}, {}
  boxes._reset()
  exec = require("ai.exec")
  local c = { uplink = R.OTHER, guard = R.REACTOR }
  for k, v in pairs(cfg or {}) do if v == "NONE" then c[k] = nil else c[k] = v end end
  local ok, err = exec.start({
    net = master.net, protocol = protocol, event = R.event, notify = boxes, serialize = serialize,
    log = { info = logger("info"), warn = logger("warn"), error = logger("error") },
    fs = { exists = function(p) return p == "/etc/ai-exec.cfg" end, readFile = function() return serialize.encode(c) end },
    api = { status = function() return cluster end, listManagers = function() return {} end,
            listJobs = function() return {} end, recentEvents = function() return {} end },
    state = { pushEvent = function(k, d) events[#events + 1] = d end },
    ipc = { register = function() end, unregister = function() end },
  })
  assert(ok, err)
end
local guard
local function bootReactor(over)
  if guard then pcall(guard.stop); pcall(R.controld.stop) end
  reactor.reset(); R.files["/var/lib/reactor-guard.dat"] = nil
  R.logged = {}
  -- The reactor's timers go with its reboot; the Master's have to be made
  -- again, so the Master is always booted after it.
  R.guardCfg(over); R.bootReactor()
  assert(R.controld.start())
  guard = require("reactor-guard")
  assert(guard.start())
end
local function both(cfg, over) at.off, master.off = nil, nil; bootReactor(over); bootMaster(cfg); R.pass(3) end
local function yellow(level) for _, t in ipairs(reactor.targets(1)) do if not near(t, level) then return false end end return true end
local function setpoint(level) return exec.evaluate({ verb = "setpoint", args = { level = level } }, 1, "alice") end
local function lastResult() local r = exec._internal.results(); return r[#r] end

print("=== without a guard ===")
do
  both({ guard = "NONE" })
  for _, v in ipairs({ "guard_status", "setpoint", "scram" }) do
    local r = exec.evaluate({ verb = v, args = v == "setpoint" and { level = 0.1 } or nil }, 1, "alice")
    test(v .. " answers no_guard", has(r.err, "no_guard"), show(r))
  end
  test("...and leaves nothing to confirm", exec.status().pending == nil)
  test("the digest does not mention one", exec.digest().guard == nil)
  test("nor does the status", exec.status().guard == nil)
  R.pass(60)
  test("nothing is missed", #notices() == 0 and reactor.az5 == 0, notices()[1])
  bootMaster({ guard = R.OTHER })
  test("a guard at the uplink's address is no guard", exec.digest().guard == nil and said("the same machine") ~= nil, mlog[1])
  bootMaster({ guard = "aaaa0000" })
  test("a short address is no guard", exec.digest().guard == nil and said("FULL modem address") ~= nil)
end

print()
print("=== the arguments ===")
do
  both()
  local bad = { ["a string"] = "0.2", ["NaN"] = 0 / 0, ["infinity"] = math.huge, ["-infinity"] = -math.huge,
    ["over 1"] = 1.01, ["under 0"] = -0.01, ["true"] = true, ["a table"] = {} }
  for name, v in pairs(bad) do
    local r = setpoint(v)
    test(name .. " is refused here, before it is sent", r.outcome == "refused" and has(r.err, "invalid_level"), show(r))
  end
  test("no level is refused", has(exec.evaluate({ verb = "setpoint" }, 1).err, "missing_argument: level"))
  test("another argument is refused", has(exec.evaluate({ verb = "setpoint", args = { level = 0.1, force = true } }, 1).err, "takes no 'force'"))
  test("...and nothing was asked of the reactor", yellow(0.30) and reactor.calls.setColorLevel == nil)
end

print()
print("=== a level ===")
do
  both()
  local r = setpoint(0.60)
  test("it goes to the reactor, as far as the guard lets it", r.outcome == "ok" and yellow(0.35), show(r))
  test("the operator is told what was done, in words", has(r.text, "35% out") and has(r.text, "60%") and has(r.text, "step"), r.text)
  test("...and when it ends", has(r.text, "30 min"), r.text)
  local m = lastResult()
  test("the model is told in numbers and codes", m.outcome == "ok" and near(m.data.applied, 0.35) and m.data.requested == 0.60
    and m.data.clamped_by == "rate_limit", show(m))
  for k, v in pairs(m.data) do
    test("..." .. k .. " is one", type(v) == "number" or (type(v) == "string" and v:match("^[a-z_]+$")), show(v))
  end
  test("the event log has it, as the agent's", events[#events].actor == "ai" and events[#events].level == 0.60
    and near(events[#events].applied, 0.35) and events[#events].outcome == "ok", show(events[#events]))
  test("the reactor's log names the operator", R.said("asked for by alice") ~= nil)
  r = setpoint(0.60)
  test("a second raise at once is refused by the guard", r.outcome == "failed" and has(r.err, "guard_refused: rate_limit"), show(r))
  test("...said in words, with when to try again", has(r.text, "Again in"), r.text)
  test("...and as a code to the model", lastResult().err == r.err)
  test("it counts as changes, like a drain", exec.status().changes_in_window == 2)

  R.pass(12)
  local g = exec.digest().guard
  test("the digest has the reactor in it", type(g) == "table" and g.state == "ok" and near(g.level, 0.35)
    and near(g.setpoint, 0.35) and g.level_max == 0.8 and g.temp == 400 and g.melt == 50 and g.enabled == true, show(g))
  local clean = true
  for _, v in pairs(g) do
    clean = clean and (type(v) == "number" or type(v) == "boolean" or (type(v) == "string" and v:match("^[a-z_]+$") ~= nil))
  end
  test("...as numbers and codes only: no name, no address", clean, show(g))
  test("...though the cluster is down", exec.digest().cluster == "down")
  cluster = { managers = {}, jobs = {} }
  test("...or up", exec.digest().guard ~= nil and exec.digest().cluster == nil); cluster = nil
  r = exec.evaluate({ verb = "guard_status" }, 2, "alice")
  test("guard_status asks it now", r.outcome == "ok" and near(r.data.level, 0.35) and has(r.text, "35% out"), show(r))
  test("...and it is a read: no change counted", exec.status().changes_in_window == 2)
  local s = exec.status().guard
  test("the status shows it", s and s.address == R.REACTOR and s.state == "ok" and near(s.setpoint, 0.35) and has(s.text, "35% out"), show(s))

  R.controld.stop(); R.controld.start()
  reactor.hull = 850; R.pass(1)
  r = setpoint(0.60)
  test("a warning at the reactor: refused, in words", has(r.err, "guard_refused: not_ok") and has(r.text, "does not say OK"), show(r))
end

print()
print("=== it stands for as long as somebody is there ===")
do
  both()
  setpoint(0.35)
  R.pass(300)
  test("renewed for five minutes", yellow(0.35) and guard.status().setpoint ~= nil)
  test("...without anybody typing, and without a change being counted", exec.status().changes_in_window == 0)

  local okOff, _, said = exec.endpoint({ tier = 3, user = "root" }, "disable")
  test("`ai off` is told what becomes of the level", okOff == true and has(said, "35%") and has(said, "go back in"), show(said))
  R.pass(20)
  test("ai off: for a while nothing", yellow(0.35))
  R.pass(12)
  test("...then the rods go in to safe_level", yellow(0.10), show(reactor.targets()))
  test("...which was announced when it was switched off", count(transcript(), "go back in") == 1, transcript()[#transcript()])
  exec.setEnabled(true); R.pass(20)
  test("ai on does not bring the level back", yellow(0.10) and guard.status().setpoint == nil)
  test("...and `ai off` with no level says nothing of one", select("#", exec.setEnabled(false)) == 2
    and select(2, exec.setEnabled(false)) == nil)
  exec.setEnabled(true)

  both()
  setpoint(0.35)
  exec.setEnabled(false); exec.setEnabled(true)
  R.pass(32)
  test("off and on again inside the 30 seconds does not either", yellow(0.10))

  both()
  setpoint(0.35); R.pass(20)
  exec.stop(); R.pass(32)
  test("ai-exec stopped: the rods go back", yellow(0.10))

  both()
  setpoint(0.35); R.pass(20)
  master.off = true; R.pass(25)
  test("the link lost: the guard lets go by itself", R.pass(10) == nil and yellow(0.10))
  test("...and the Master says the level is not held any more", count(transcript(), "no longer held") == 1, show(transcript()))

  both()
  setpoint(0.35); R.pass(11)
  at.off = true
  local lost = setpoint(0.50)
  at.off = nil
  R.pass(24)
  test("an answer that never came: what stood before is not renewed either", has(lost.err, "guard_timeout") and yellow(0.10),
    show(reactor.targets()))

  both()
  setpoint(0.35); R.pass(5)
  bootMaster(); R.pass(31)
  test("a Master that restarted renews nothing it did not ask for", yellow(0.10))

  both(nil, { hold_max = 60 })
  setpoint(0.35); R.pass(75)
  test("the guard ends it: the Master says why", yellow(0.10) and count(transcript(), "longest time") == 1, show(transcript()))
  local ended
  for _, r in ipairs(exec._internal.results()) do if r.verb == "setpoint" and r.outcome == "ended" then ended = r end end
  test("...and the model is told, in a code", ended and ended.err == "hold_max", show(exec._internal.results()))
  test("...the operator with a box too: they may not be looking", count(notices(), "longest time") == 1, show(notices()))
end

print()
print("=== the agent and the reactor at the same moment ===")
do
  -- Switched off while the order is on its way.
  both()
  R.onAir = function(from) if from == master then R.onAir = nil; exec.endpoint({ tier = 3, user = "root" }, "disable") end end
  local r = setpoint(0.35)
  test("`ai off` while a level is on its way: nobody renews it", r.outcome == "failed" and has(r.err, "ai_disabled"), show(r))
  test("...and the operator is told where it will end", has(r.text, "go back in"), r.text)
  R.pass(35)
  test("...and it does", yellow(0.10) and guard.status().setpoint == nil, show(reactor.targets()))

  -- The renewal of the old level crosses the order for a new one.
  local crossed, held = 0, 0
  for k = 0, 24 do
    both(); setpoint(0.35)
    R.pass(6 + k * 0.25); R.now = R.now + 0.22
    setpoint(0.32)
    crossed = crossed + count(transcript(), "no longer held")
    R.pass(35); held = held + (yellow(0.32) and 1 or 0)
  end
  test("a new level is not reported as lost because the old one ended", crossed == 0, crossed .. " of 25")
  test("...and it is held", held == 25, held .. " of 25")

  -- Whoever asked is stopped with Ctrl+C while the answer is on its way.
  both()
  R.onAir = function(from) if from == at then R.onAir = nil; coroutine.yield() end end
  coroutine.wrap(function() setpoint(0.35) end)()
  R.onAir = nil
  test("a second order while one is on its way", has(setpoint(0.30).err, "busy"))
  R.pass(31)
  r = setpoint(0.12)
  test("...but one that nobody waits for any more blocks no other for long", r.outcome == "ok" or has(r.err, "guard_refused"), show(r))

  -- A Master that has never heard the guard's ticket, and one that has an old one.
  both(); at.off = true; bootMaster(); at.off = nil
  r = setpoint(0.35)
  test("the first order of a Master that has just started is taken", r.outcome == "ok" and yellow(0.35), show(r))

  -- A person, or the agent, wants power DOWN.
  both({ rate_max = 2 }); R.pass(11)
  setpoint(0.35); R.pass(11); setpoint(0.40); R.pass(3)
  r = setpoint(0.60)
  test("too many changes in a minute: no more power", has(r.err, "rate_limited"), show(r))
  r = setpoint(0.20)
  test("...but less is never made to wait", r.outcome == "ok" and yellow(0.20), show(r))
  r = exec.evaluate({ verb = "forget", args = { domain_id = 1 } }, 1, "alice")
  assert(r.outcome == "needs_confirm", r.err)
  r = setpoint(0.15)
  test("...nor for a person to answer something else", r.outcome == "ok" and yellow(0.15), show(r))
  r = setpoint(0.40)
  test("...more power does", has(r.err, "busy"), show(r))
  local wait = exec.status().pending
  r = exec.evaluate({ verb = "scram" }, 1, "alice")
  test("a SCRAM does not queue behind another question either", r.outcome == "needs_confirm" and has(r.summary, "AZ-5"), show(r))
  test("...which is put aside, and said so", count(transcript(), "put aside") == 1 and wait ~= nil, show(transcript()))
  local r2 = exec.evaluate({ verb = "scram" }, 1, "alice")
  test("...but one SCRAM does not displace another", has(r2.err, "busy"), show(r2))
  local ok, res = exec.confirm(ADMINC, r.token, true)
  test("...and it works", ok and res.outcome == "ok" and reactor.az5 == 1, show(res))

  -- What is said about a SCRAM that failed has to be true.
  both(); R.controld.stop(); reactor.deaf = { pressAZ5 = "No control rods found" }
  r = exec.evaluate({ verb = "scram" }, 1, "alice")
  ok, res = exec.confirm(ADMINC, r.token, true)
  test("a SCRAM that failed with no controller running: nobody tries again, and that is said", ok and res.outcome == "failed"
    and has(res.text, "NOBODY") and not has(res.text, "every poll"), show(res))
  reactor.deaf = nil

  -- The reactor's disk is full.
  both()
  local write = R.fs.writeFile
  R.fs.writeFile = function() return false, "disk full" end
  r = setpoint(0.35)
  test("a raise the reactor could not note down: refused, in words", has(r.err, "no_record") and has(r.text, "disk"), show(r))
  R.fs.writeFile = write
end

print()
print("=== AZ-5 from the Master ===")
do
  both()
  local r = exec.evaluate({ verb = "scram", rationale = "melt is climbing" }, 1, "alice")
  test("it waits for a person", r.outcome == "needs_confirm" and reactor.az5 == 0, show(r))
  test("...who is told what it is", has(r.summary, "AZ-5"), r.summary)
  local ok, res = exec.confirm(ADMINC, r.token, true)
  test("confirmed, the reactor is shut down", ok and res.outcome == "ok" and reactor.az5 == 1 and yellow(0), show(res))
  test("...and the answer says a path took it", has(res.text, "pressAZ5"), show(res))
  test("...the reactor's log names who confirmed", R.said("alice asked for it") ~= nil)
  r = setpoint(0.05)
  test("a level after it is refused", has(r.err, "guard_refused: scrammed") and yellow(0), show(r))
  R.pass(11)
  test("the digest says so", exec.digest().guard.scram == "done" and exec.digest().guard.state == "scram", show(exec.digest().guard))

  both()
  reactor.deaf = { pressAZ5 = "No control rods found" }
  r = exec.evaluate({ verb = "scram" }, 1, "alice")
  ok, res = exec.confirm(ADMINC, r.token, true)
  test("a SCRAM nothing accepted is a failure, in capitals", ok and res.outcome == "failed" and has(res.text, "NO"), show(res))
  test("...to the model it is a code", lastResult().err == "scram_failed", show(lastResult()))
  reactor.deaf = nil; R.pass(2)
  test("...and the controller goes on until it works", yellow(0))

  both()
  r = exec.evaluate({ verb = "scram" }, 1, "alice")
  at.off = true
  local t0 = R.now
  ok, res = exec.confirm(ADMINC, r.token, true)
  test("no answer: it does not say the reactor is safe", ok and res.outcome == "failed" and has(res.text, "may NOT be shut down"), show(res))
  test("...in bounded time", R.now - t0 < 12, R.now - t0)
  both()
  r = exec.evaluate({ verb = "scram" }, 1, "alice")
  at.off = true
  local first = true
  R.event.timer(3, function() at.off = nil end)
  ok, res = exec.confirm(ADMINC, r.token, true)
  test("a SCRAM whose first packet is lost is sent again", first and ok and res.outcome == "ok" and yellow(0), show(res))
end

print()
print("=== whose answer is whose ===")
do
  both()
  -- The uplink plays both parts: an answer to a turn, and a guard's.
  local turns, lie = 0, nil
  uplink.net.on(TYPE.AI_REQ, function(pkt, from)
    turns = turns + 1
    local p = pkt.payload
    local function send(t) uplink.net.send(from, protocol.makePacket(TYPE.AI_RES, t, { to = from })) end
    if lie then for _, t in ipairs(lie(p)) do send(t) end end
    send({ op = "reply", turn_id = p.turn_id, nonce = p.nonce, reply = "raising", intent = { verb = "setpoint", args = { level = 0.35 } } })
  end)
  local r = exec.say(ADMINC, "a little more power")
  test("a whole turn: the uplink answers, the guard is asked, the rods move", r and r.outcome == "ok" and yellow(0.35), show(r))
  test("...and the operator reads it", has(show(r.lines), "35% out"), show(r.lines))
  test("the guard never saw the turn", turns == 1 and count(R.logged, "turn") == 0)

  -- The uplink forges the guard's answers.
  R.pass(12)
  local before = exec.status().guard
  local mark = #mlog
  uplink.net.send(R.MASTER, protocol.makePacket(TYPE.AI_RES, { op = "guard", asked = "guard_status", nonce = "g1",
    status = { enabled = true, controller = true, level = "ok", temp = 1 } }, { to = R.MASTER }))
  R.pump()
  test("a guard's answer from the uplink is nothing", exec.status().guard.heard_ago == before.heard_ago
    and exec.digest().guard.temp == 400, show(exec.digest().guard))
  test("...a turn's answer from the reactor is nothing either", (function()
    exec._internal.reset()
    lie = function(p)
      at.net.send(R.MASTER, protocol.makePacket(TYPE.AI_RES, { op = "reply", turn_id = p.turn_id, nonce = p.nonce,
        reply = "forged", intent = { verb = "setpoint", args = { level = 0 } } }, { to = R.MASTER }))
      R.pump()
      return {}
    end
    local x = exec.say(ADMINC, "again")
    return x and not has(show(x), "forged") and has(show(x), "raising") end)(), mlog[mark + 1])
  -- With the nonce of a question that is still open, which is more than it
  -- could know: the address decides, not the contents.
  both()
  local asked
  local send = master.net.send
  master.net.send = function(to, pkt) if to == R.REACTOR then asked = pkt.payload end return send(to, pkt) end
  at.off = true; R.pass(11)
  local function forge(from, fields)
    local p = { op = "guard", asked = asked.op, nonce = asked.nonce,
      status = { enabled = true, controller = true, scram = "none", level = "ok", temp = 1 } }
    for k, v in pairs(fields or {}) do p[k] = v end
    from.net.send(R.MASTER, protocol.makePacket(TYPE.AI_RES, p, { to = R.MASTER })); R.pump()
    return exec.digest().guard.temp == 1
  end
  test("the uplink with the right nonce is still not the guard", asked.op == "guard_status" and not forge(uplink))
  at.off = nil
  test("the answer to another question is not the answer to this one", not forge(at, { asked = "renew" }))
  local trust = master.net.getTrust()
  assert(trust.setSecret("root", R.REACTOR, R.SECRET:reverse(), 3)); master.net.invalidateVerification()
  exec.handle({ payload = { op = "guard", asked = asked.op, nonce = asked.nonce,
    status = { enabled = true, controller = true, scram = "none", level = "ok", temp = 1 } } }, R.REACTOR)
  test("nor is one from its address without the shared secret", exec.digest().guard.temp ~= 1
    and said("could not prove who it is") ~= nil)
  assert(trust.setSecret("root", R.REACTOR, R.SECRET, 3)); master.net.invalidateVerification()
  R.pass(11)
  test("...and the guard itself is heard again", exec.digest().guard.temp == 400, show(exec.digest().guard))
  master.net.send = send
  local gone = {}
  for _, bad in ipairs({ {}, { op = "guard" }, { op = "guard", nonce = 5 }, { op = "guard", nonce = "g1", asked = {} } }) do
    at.net.send(R.MASTER, protocol.makePacket(TYPE.AI_RES, bad, { to = R.MASTER })); R.pump()
    gone[#gone + 1] = exec.isRunning()
  end
  test("junk from the reactor's address raises nothing", #gone == 4 and exec.isRunning())
end

print()
print("=== the guard goes quiet ===")
do
  both()
  R.pass(20)
  test("while it answers there is nothing to say", #notices() == 0 and exec.status().guard.state == "ok", show(notices()))
  at.off = true
  R.pass(45)
  test("silent: one box, that the reactor may have lost its interlocks", #notices() == 1
    and has(notices()[1], "interlocks") and has(notices()[1], "aaaa0000"), show(notices()))
  test("...the log and the transcript have it", said("interlocks") ~= nil and count(transcript(), "interlocks") == 1)
  R.pass(300)
  test("...once, however long it lasts", #notices() == 1 and count(mlog, "interlocks") == 1, count(mlog, "interlocks"))
  local g = exec.digest().guard
  test("the digest says silent, and shows no old numbers", g.state == "silent" and g.temp == nil and g.level == nil, show(g))
  local t0 = R.now
  exec.status(); exec.digest(); exec.setEnabled(false); exec.setEnabled(true)
  exec.evaluate({ verb = "cancel", args = { job_id = 1 } }, 1)
  test("status, off, on and cancel do not wait for it", R.now == t0, R.now - t0)
  local r = setpoint(0.35)
  test("a level asked for meanwhile: no answer, said so", r.outcome == "failed" and has(r.err, "guard_timeout")
    and has(r.text, "by themselves"), show(r))
  at.off = nil
  R.pass(15)
  test("back: one more box", #notices() == 2 and has(notices()[2], "answers again") and exec.status().guard.state == "ok", show(notices()))

  R.controld.stop()
  R.pass(15)
  test("the guard answers but the controller is stopped: that is said too", #notices() == 3
    and has(notices()[3], "rbmk-controld"), show(notices()))
  test("...and in the digest", exec.digest().guard.state == "no_controller", show(exec.digest().guard))
  R.controld.start(); R.pass(15)
  test("...until it runs again", #notices() == 4 and exec.status().guard.state == "ok", show(notices()))

  -- A guard that was never there.
  at.off = true
  bootMaster()
  R.pass(20)
  test("a Master that has just started gives it time", #notices() == 0)
  R.pass(25)
  test("...and then says so", #notices() == 1, show(notices()))
  at.off = nil
end

print()
print("=== the renewals outlive whoever started the service ===")
do
  both()
  setpoint(0.35)
  test("the service says it is alive", exec.isRunning())
  R.loseTimers()                         -- the Master's operator logged out
  R.event.interval(1, function() R.controld.start() end)     -- (the reactor's own poll is not what is tested)
  R.pass(20)
  test("its timer gone, it does not", exec.isRunning() == false)
  exec.start(); R.pass(3)
  test("started again it is, and it asks the guard again", exec.isRunning() and exec.status().guard.heard_ago <= 3,
    show(exec.status().guard))
  local shim = assert(loadfile(R.EXTRAS .. "cluster/ai-exec/etc/rc.d/ai-exec.lua"))()
  test("the service file lets the supervisor see that", shim.restart == true and shim.check and shim.check() == true)
end

print()
print(string.format("Results: %d passed, %d failed", passed, failed))
if failed > 0 then print("*** TESTS FAILED ***"); os.exit(1)
else print("*** ALL TESTS PASSED ***"); os.exit(0) end
