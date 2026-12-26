-- SPDX-License-Identifier: GPL-3.0-or-later
-- Copyright (C) 2026 Discover! Interactive
-- ╔══════════════════════════════════════════════════════════════╗
-- ║  Test: rbmk.guard, the rules for a level asked for from far  ║
-- ║                                                                ║
-- ║  The whole decision is arithmetic on tables, so all of it is   ║
-- ║  driven here: the config an operator mistyped, every reason to ║
-- ║  refuse or hold back a request, and the deadman. A level is    ║
-- ║  WITHDRAWAL (0 = fully in), and what is pinned hardest is that ║
-- ║  nothing the guard decides by itself ever raises one.          ║
-- ╚══════════════════════════════════════════════════════════════╝
-- Run: lua rbmk/test_rbmk_guard.lua   (from the TOS-Extras root)

local passed, failed = 0, 0
local function test(name, cond, detail)
  if cond then passed = passed + 1; print("  PASS: " .. name)
  else
    failed = failed + 1
    print("  FAIL: " .. name .. (detail ~= nil and ("  (" .. tostring(detail) .. ")") or ""))
  end
end

local LIB
for _, b in ipairs({ "rbmk/controller-skeleton/", "TOS-Extras/rbmk/controller-skeleton/", "controller-skeleton/" }) do
  local f = io.open(b .. "usr/lib/rbmk/guard.lua", "rb")
  if f then f:close(); LIB = b; break end
end
if not LIB then
  print("  FAIL: rbmk/guard.lua is not there")
  print("Results: 0 passed, 1 failed"); print("*** TESTS FAILED ***"); os.exit(1)
end
local G = assert(loadfile(LIB .. "usr/lib/rbmk/guard.lua"))()

local MASTER = "11111111-2222-4333-8444-555555555555"
local NAN, INF = 0 / 0, math.huge
local function near(a, b) return type(a) == "number" and type(b) == "number" and math.abs(a - b) < 1e-9 end
local function show(d)
  local t = {}
  for k, v in pairs(d or {}) do t[#t + 1] = tostring(k) .. "=" .. tostring(v) end
  table.sort(t); return table.concat(t, " ")
end

-- The file the package installs, read the way the service reads it.
local shipped = assert(loadfile(LIB .. "etc/reactor-guard.cfg", "t", {}))()

print("=== the config: what the package ships ===")
do
  local cfg, notes = G.mergeConfig(shipped)
  test("the shipped file has nothing to complain about", #notes == 0, table.concat(notes, " | "))
  test("the shipped envelope is the documented one", cfg.level_min == 0 and cfg.level_max == 0.80
    and cfg.level_rate == 0.05 and cfg.raise_interval == 10 and cfg.setpoint_ttl == 30
    and cfg.safe_level == 0.10 and cfg.hold_max == 1800 and cfg.ai_enabled == true, show(cfg))
  test("no reactor is anybody's until the operator says so", cfg.master == nil and cfg.rods == nil)
end

print()
print("=== the config: what an operator can get wrong ===")
do
  local function full(over)
    local c = { master = MASTER, rods = 1, level_min = 0.05, level_max = 0.6, level_rate = 0.05,
      raise_interval = 10, setpoint_ttl = 30, safe_level = 0.1, hold_max = 1800, ai_enabled = true }
    for k, v in pairs(over or {}) do if v == "GONE" then c[k] = nil else c[k] = v end end
    return c
  end
  local cfg, notes = G.mergeConfig(full())
  test("a complete config is taken as written", #notes == 0 and cfg.level_max == 0.6
    and cfg.level_min == 0.05 and cfg.rods == 1 and cfg.master == MASTER, table.concat(notes, " | "))

  -- For every number: whatever is wrong with it, what replaces it is never
  -- looser than what the package ships, and it is said by name.
  local stricter = {
    level_max      = function(v) return v <= 0.10 end,
    level_min      = function(v) return v == 0 end,
    safe_level     = function(v) return v == 0 end,
    level_rate     = function(v) return v <= 0.05 end,
    raise_interval = function(v) return v >= 10 end,
    setpoint_ttl   = function(v) return v <= 30 end,
    hold_max       = function(v) return v <= 1800 end,
  }
  local BAD = { missing = "GONE", ["a string"] = "0.5", ["not a number"] = NAN, infinite = INF,
    ["minus infinity"] = -INF, negative = -1, enormous = 1e9, ["a table"] = {}, ["a boolean"] = true }
  local wrong = {}
  for key, isStrict in pairs(stricter) do
    for what, v in pairs(BAD) do
      local c, n = G.mergeConfig(full({ [key] = v }))
      local said = table.concat(n, " | "):find(key, 1, true)
      if not (type(c[key]) == "number" and c[key] == c[key] and isStrict(c[key]) and said) then
        wrong[#wrong + 1] = key .. " " .. what .. " -> " .. tostring(c[key]) .. (said and "" or " (not said)")
      end
    end
  end
  test("each number: missing, a string, NaN, infinite, negative, absurd -> a stricter one, and said",
    #wrong == 0, table.concat(wrong, "; "))

  local zero = G.mergeConfig(full({ setpoint_ttl = 0, hold_max = 0, raise_interval = 0, level_rate = 0 }))
  test("a zero time or rate is not 'no limit'", zero.setpoint_ttl > 0 and zero.hold_max > 0
    and zero.raise_interval > 0 and zero.level_rate > 0, show(zero))

  local c, n = G.mergeConfig(full({ level_min = 0.7, level_max = 0.6 }))
  test("level_min above level_max: the ceiling stands, the floor goes", c.level_max == 0.6 and c.level_min == 0
    and #n == 1, table.concat(n, " | "))
  c, n = G.mergeConfig(full({ safe_level = 0.7 }))
  test("a safe_level above level_max is not safe", c.safe_level == 0 and #n == 1, c.safe_level)
  c, n = G.mergeConfig(full({ level_max = "0.9", safe_level = 0.5 }))
  test("...and that is judged against the ceiling really in force", c.safe_level <= c.level_max, show(c))

  c, n = G.mergeConfig(full({ ai_enabled = "yes" }))
  test("ai_enabled that is not true or false is off", c.ai_enabled == false and #n == 1)
  c = G.mergeConfig(full({ ai_enabled = "GONE" }))
  test("...and so is one that is not there", c.ai_enabled == false)

  for _, m in ipairs({ "11111111", 5, "", MASTER .. "0", "zzzzzzzz-2222-4333-8444-555555555555" }) do
    c, n = G.mergeConfig(full({ master = m }))
    test("master = " .. tostring(m) .. " is no machine, and said", c.master == nil and #n == 1)
  end
  c, n = G.mergeConfig(full({ master = MASTER:upper():gsub("5", "a") }))
  test("a full address in capitals is one", c.master == MASTER:gsub("5", "a") and #n == 0, c.master)

  for _, r in ipairs({ 0, 1, 4, "all" }) do
    c, n = G.mergeConfig(full({ rods = r }))
    test("rods = " .. tostring(r) .. " is a group", c.rods == r and #n == 0)
  end
  for _, r in ipairs({ 5, -1, 1.5, "red", "ALL ", NAN, true, "1" }) do
    c, n = G.mergeConfig(full({ rods = r }))
    test("rods = " .. tostring(r) .. " is not, and is said", c.rods == nil and #n == 1, tostring(c.rods))
  end
  c, n = G.mergeConfig(full({ rods = "GONE" }))
  test("no rods chosen is a choice, not a mistake", c.rods == nil and #n == 0)
  c, n = G.mergeConfig(full({ level_mx = 0.3 }))
  test("a setting that does not exist is said (a misspelled one)", #n == 1 and n[1]:find("level_mx", 1, true), n[1])

  for _, junk in ipairs({ "GONE", "text", 5, true }) do
    local j = junk ~= "GONE" and junk or nil
    c, n = G.mergeConfig(j)
    test("a config that is " .. tostring(j) .. " lets nobody do anything", c.master == nil and c.rods == nil
      and c.ai_enabled == false and #n >= 1)
  end
end

-- One guard: a config, a reactor as the controller reports it, a clock.
local function rig(over)
  local cfg = G.mergeConfig({ master = MASTER, rods = 1, level_min = 0, level_max = 0.6, level_rate = 0.05,
    raise_interval = 10, setpoint_ttl = 30, safe_level = 0.1, hold_max = 600, ai_enabled = true })
  for k, v in pairs(over or {}) do cfg[k] = v end
  local r = { cfg = cfg, st = G.newState(cfg, "t"), now = 1000,
    view = { running = true, fresh = true, level = "ok", scram = false, can_set = true,
             rods = { n = 4, mean = 0.30, lo = 0.30, hi = 0.30 } } }
  function r.rodsAt(lo, hi)
    hi = hi or lo
    r.view.rods = { n = 4, lo = lo, hi = hi, mean = (lo + hi) / 2 }
  end
  function r.ask(level) return G.decide(r.cfg, r.st, r.view, level, r.now) end
  --- Ask, and have the console take it: the rods are there at once.
  function r.go(level)
    local d = r.ask(level)
    if not d.refused_by then
      G.accept(r.cfg, r.st, r.view, d, r.now)
      r.rodsAt(d.applied)
    end
    return d
  end
  function r.due() return G.due(r.cfg, r.st, r.view, r.now) end
  return r
end

print()
print("=== a request inside the envelope ===")
do
  local r = rig()
  local d = r.ask(0.33)
  test("a small raise is applied as asked", near(d.applied, 0.33) and d.requested == 0.33
    and d.clamped_by == nil and d.refused_by == nil, show(d))
  test("...it is known to be a raise", d.raise == true)
  test("deciding changes nothing by itself", r.st.sp == nil and r.st.raised_at == nil)
  G.accept(r.cfg, r.st, r.view, d, r.now)
  test("accepting it makes it the setpoint", r.st.sp and near(r.st.sp.level, 0.33) and type(r.st.sp.id) == "string")
  test("...which ends by itself after setpoint_ttl", near(r.st.sp.expires, r.now + 30))

  r = rig()
  d = r.ask(0.20)
  test("pushing rods in is applied at once, however far", near(d.applied, 0.20) and not d.raise
    and not d.clamped_by, show(d))
  d = r.ask(0)
  test("...all the way", d.applied == 0 and not d.clamped_by and not d.refused_by, show(d))
  d = r.ask(0.30)
  test("asking for where they are is no raise", near(d.applied, 0.30) and not d.raise, show(d))
end

print()
print("=== held back ===")
do
  local r = rig()
  local d = r.ask(0.55)
  test("a big raise is one step of level_rate", near(d.applied, 0.35) and d.clamped_by == "rate_limit", show(d))
  test("...and says what was asked", d.requested == 0.55)
  r.rodsAt(0.58)
  d = r.ask(0.95)
  test("the ceiling holds", near(d.applied, 0.60) and d.clamped_by == "level_max", show(d))
  r.rodsAt(0.30)
  d = r.ask(0.95)
  test("both at once: the one that decided the level is named", near(d.applied, 0.35)
    and d.clamped_by == "rate_limit", show(d))
  r.rodsAt(0.80)
  d = r.ask(0.90)
  test("rods a person left above the ceiling come down to it, whatever is asked",
    near(d.applied, 0.60) and d.clamped_by == "level_max" and not d.raise, show(d))

  r = rig({ level_min = 0.20 })
  d = r.ask(0.05)
  test("level_min holds rods from going further in", near(d.applied, 0.20) and d.clamped_by == "level_min", show(d))
  r.rodsAt(0.10)
  d = r.ask(0.05)
  test("...but never pulls them out to reach it", near(d.applied, 0.10) and not d.raise, show(d))

  r = rig()
  test("a first raise goes", r.go(0.55).raise == true)
  r.now = r.now + 4
  d = r.ask(0.55)
  test("a second within raise_interval is refused, with the wait", d.refused_by == "rate_limit"
    and near(d.retry_in, 6) and near(d.applied, 0.35), show(d))
  test("...and leaves the setpoint as it was", near(r.st.sp.level, 0.35))
  d = r.ask(0.20)
  test("pushing in is not made to wait", near(d.applied, 0.20) and not d.refused_by, show(d))
  r.now = r.now + 6
  test("after raise_interval the next step goes", near(r.go(0.55).applied, 0.40))
end

print()
print("=== where a raise starts from ===")
do
  local r = rig()
  r.view.rods = { n = 2, lo = 0.10, hi = 0.50, mean = 0.30 }
  local d = r.ask(0.60)
  test("from the measured mean, not from an assumed level", near(d.applied, 0.35), show(d))
  d = r.ask(0.20)
  test("a level above the lowest rod withdraws that rod, so it is a raise", d.raise == true and near(d.applied, 0.20), show(d))
  r.view.level = "warn"
  test("...and a warning refuses it", r.ask(0.20).refused_by == "not_ok")
  test("...but not one at or under the lowest", near(r.ask(0.10).applied, 0.10))

  r = rig()
  r.rodsAt(0.40); r.view.aim = 0.10
  d = r.ask(0.60)
  test("rods still travelling in are where they are going, not where they are", near(d.applied, 0.15), show(d))
  d = r.ask(0.30)
  test("...so 0.30 on the way to 0.10 is a raise", d.raise == true and near(d.applied, 0.15), show(d))
end

print()
print("=== refused ===")
do
  local r = rig()
  for name, v in pairs({ NaN = NAN, infinity = INF, ["minus infinity"] = -INF, ["1.01"] = 1.01, ["-0.01"] = -0.01,
      ["a string"] = "0.4", ["a table"] = {}, ["a boolean"] = true }) do
    test("a level that is " .. name, G.decide(r.cfg, r.st, r.view, v, r.now).refused_by == "bad_level")
  end
  test("no level at all", G.decide(r.cfg, r.st, r.view, nil, r.now).refused_by == "bad_level")

  local function refusal(change, level)
    local x = rig(); change(x); return x.ask(level or 0.33)
  end
  test("after a SCRAM", refusal(function(x) x.view.scram = true end).refused_by == "scrammed")
  test("...rods in too: AZ-5 owns them", refusal(function(x) x.view.scram = true end, 0).refused_by == "scrammed")
  test("switched off", refusal(function(x) x.st.enabled = false end).refused_by == "ai_disabled")
  test("the controller is not running", refusal(function(x) x.view.running = false end).refused_by == "no_reading")
  test("the reading is old", refusal(function(x) x.view.fresh = false end).refused_by == "no_reading")
  test("...rods in too", refusal(function(x) x.view.fresh = false end, 0).refused_by == "no_reading")
  test("the group has no rods to measure", refusal(function(x) x.view.rods = nil end).refused_by == "no_reading")
  test("no group chosen", refusal(function(x) x.cfg.rods = nil end).refused_by == "no_setlevel")
  test("a console that cannot set a level", refusal(function(x) x.view.can_set = false end).refused_by == "no_setlevel")
  test("withdrawing in a warning", refusal(function(x) x.view.level = "warn" end).refused_by == "not_ok")
  test("...pushing in is allowed", near(refusal(function(x) x.view.level = "warn" end, 0.1).applied, 0.1))
  test("any level but ok and warn refuses both", refusal(function(x) x.view.level = "scram" end, 0.1).refused_by == "not_ok"
    and refusal(function(x) x.view.level = nil end, 0.1).refused_by == "not_ok")
  local d = refusal(function(x) x.view.scram = true; x.st.enabled = false; x.view.fresh = false end)
  test("every refusal says something in words", type(d.detail) == "string" and #d.detail > 5, d.detail)
  test("...and what was asked, and that nothing is applied", d.requested == 0.33 and d.applied == nil)
end

print()
print("=== a renewal ===")
do
  local r = rig()
  r.go(0.33)
  local id = r.st.sp.id
  r.now = r.now + 20
  local ok, left = G.renew(r.cfg, r.st, id, r.now)
  test("the current id buys another ttl", ok == true and near(left, 30), left)
  test("...and no other level", near(r.st.sp.level, 0.33))
  for name, v in pairs({ ["another id"] = "t-99", ["no id"] = false, ["a number"] = 1 }) do
    test(name .. " renews nothing", (G.renew(r.cfg, r.st, v or nil, r.now)) == false)
  end
  r.go(0.20)
  test("a new setpoint retires the old id", (G.renew(r.cfg, r.st, id, r.now)) == false and r.st.sp.id ~= id)
  id = r.st.sp.id
  r.now = r.now + 30
  test("one that has already run out cannot be brought back", (G.renew(r.cfg, r.st, id, r.now)) == false)
  test("...by any clock", r.due() ~= nil)

  r = rig()
  r.go(0.33); id = r.st.sp.id
  r.st.enabled = false
  test("switched off, nothing is renewed", (G.renew(r.cfg, r.st, id, r.now)) == false)

  r = rig()                              -- hold_max = 600
  r.go(0.33); id = r.st.sp.id
  local t0, stopped, promised = r.now, nil, 0
  for _ = 1, 100 do
    r.now = r.now + 10
    local okR, left = G.renew(r.cfg, r.st, id, r.now)
    if not okR then stopped = r.now - t0; break end
    promised = math.max(promised, r.now - t0 + left)
  end
  test("no renewal promises more than hold_max leaves", promised == 600, promised)
  -- Each of the two clocks stops a renewal without the other's help.
  r.st.sp.expires = r.now + 1000
  test("past hold_max nothing is renewed, whatever else is left", (G.renew(r.cfg, r.st, id, r.now)) == false)
  test("renewals do not carry a setpoint past hold_max", stopped == 600, stopped)
  local a = r.due()
  test("...and it ends for that reason", a and a.act == "revert" and a.why == "hold_max", show(a))
  local other = G.newState(r.cfg, "u")
  G.accept(r.cfg, other, r.view, { applied = 0.2 }, 0)
  test("ids from another boot are not this one's", other.sp.id ~= "t-1")
end

print()
print("=== the deadman ===")
do
  local r = rig()
  test("no setpoint, nothing to do", r.due() == nil)
  r.go(0.35)
  r.now = r.now + 29.9
  test("inside the ttl, nothing", r.due() == nil)
  r.now = r.now + 0.1
  local a = r.due()
  test("silence: the rods go to safe_level", a and a.act == "revert" and a.why == "silent" and near(a.level, 0.10), show(a))
  test("it is still wanted until somebody says it worked", r.due() ~= nil)
  G.ended(r.st, a.why, a.level, r.now)
  test("then it is over", r.st.sp == nil and r.due() == nil and r.st.last.why == "silent")
  test("...and the id says why, to whoever asks", select(3, G.renew(r.cfg, r.st, r.st.last.id, r.now)) == "silent")

  r = rig()
  r.go(0.05)
  r.now = r.now + 30
  a = r.due()
  test("rods already further in than safe_level stay there", a and near(a.level, 0.05), show(a))

  r = rig()
  r.go(0.35); r.rodsAt(0.04, 0.35); r.st.sp.peak = nil
  r.now = r.now + 30
  a = r.due()
  test("a rod still on its way up is not brought up to safe_level", a and near(a.level, 0.04), show(a))

  r = rig()
  r.go(0.35); r.st.enabled = false
  a = r.due()
  test("switched off: at once", a and a.act == "revert" and a.why == "off", show(a))

  r = rig()
  r.go(0.35); r.view.scram = true; r.now = r.now + 999
  a = r.due()
  test("a SCRAM nothing has accepted yet: the setpoint is not forgotten", a == nil and r.st.sp ~= nil, show(a))
  r.view.scrammed = true
  a = r.due()
  test("after a SCRAM the guard touches nothing: AZ-5 put them at 0", a and a.act == "drop" and a.level == nil, show(a))

  r = rig()
  r.go(0.35); r.view.rods = nil; r.view.fresh = false; r.now = r.now + 30
  a = r.due()
  test("rods it cannot see still go back", a and a.act == "revert" and near(a.level, 0.10), show(a))

  r = rig()
  r.go(0.35)
  G.failed(r.st, "silent")
  r.now = r.now + 1
  a = r.due()
  test("a revert the console refused stays wanted, for the same reason", a and a.act == "revert" and a.why == "silent", show(a))
  test("...and meanwhile no request is taken", r.ask(0.2).refused_by == "reverting", show(r.ask(0.2)))
  test("...nor a renewal", (G.renew(r.cfg, r.st, r.st.sp.id, r.now)) == false)
end

print()
print("=== somebody put the rods in by hand ===")
do
  local r = rig()
  r.go(0.35)
  r.rodsAt(0.35); test("standing still is nobody", r.due() == nil)
  r.rodsAt(0.28)
  local a = r.due()
  test("rods below the setpoint and falling: hands off", a and a.act == "yield" and a.level == nil, show(a))

  r = rig()
  local d = r.ask(0.35)
  G.accept(r.cfg, r.st, r.view, d, r.now)          -- the rods are still at 0.30
  test("rods on their way up are not that", r.due() == nil)
  for _, l in ipairs({ 0.31, 0.33, 0.35 }) do r.rodsAt(l); if r.due() then d = nil end end
  test("...at any point", d ~= nil)
  r.rodsAt(0.31)
  test("...until they turn round", (r.due() or {}).act == "yield")

  r = rig()
  d = r.ask(0.10)
  G.accept(r.cfg, r.st, r.view, d, r.now)
  local quiet = true
  for _, l in ipairs({ 0.25, 0.18, 0.10 }) do r.rodsAt(l); if r.due() then quiet = false end end
  test("rods on their way in to a setpoint are not that either", quiet)
  r.rodsAt(0.02)
  test("...past it they are", (r.due() or {}).act == "yield")

  r = rig()
  r.go(0.35)
  r.view.aim = nil
  r.rodsAt(0.40); r.view.rods.lo = 0.35
  test("one a person pulls out is not", r.due() == nil)

  -- Turning round part way: the rods were at 0.30 going to 0.20 when the
  -- raise to 0.25 was taken, and coast below it before they come back.
  r = rig()
  r.rodsAt(0.21); r.view.aim = 0.20
  d = r.ask(0.25)
  G.accept(r.cfg, r.st, r.view, d, r.now)
  r.rodsAt(0.20)
  test("rods that turn round are not", r.due() == nil, show(d))

  r = rig()
  r.go(0.35); G.failed(r.st, "silent"); r.rodsAt(0.10)
  test("a refused revert that a person did by hand is done", (r.due() or {}).act == "yield")
end

print()
print("=== nothing the guard does by itself raises a level ===")
do
  -- Every deadman outcome over a grid of reactors, against what the rods
  -- and the last setpoint were.
  local bad, n = nil, 0
  for _, safe in ipairs({ 0, 0.1, 0.35, 0.6 }) do
    for sp = 0, 6 do
      for lo = 0, 10 do
        for _, why in ipairs({ "silent", "hold", "off", "failed", "blind" }) do
          local r = rig({ safe_level = safe })
          r.st.sp = { id = "x", level = sp / 10, rods = 1, at = 0, expires = 2000, hold = 3000 }
          r.rodsAt(lo / 10, math.max(lo / 10, 0.5))
          if why == "silent" then r.now = 2000 elseif why == "hold" then r.now = 3000
          elseif why == "off" then r.st.enabled = false
          elseif why == "failed" then G.failed(r.st, "silent")
          else r.view.rods = nil; r.now = 2000 end
          local a = r.due()
          n = n + 1
          if a and a.level and (a.level > sp / 10 + 1e-9 or a.level > safe + 1e-9
              or (r.view.rods and a.level > lo / 10 + 1e-9)) then
            bad = string.format("sp %.1f lo %.1f safe %.2f %s -> %.3f", sp / 10, lo / 10, safe, why, a.level)
          end
          if not a then bad = bad or ("nothing happened: " .. why) end
        end
      end
    end
  end
  test("in " .. n .. " cases, never above the setpoint, the lowest rod or safe_level", bad == nil, bad)

  -- And every accepted request: inside the ceiling, and a raise only ever
  -- one step above where the rods were.
  bad, n = nil, 0
  for lo = 0, 20 do
    for hi = lo, 20, 4 do
      for req = 0, 20 do
        for _, lvl in ipairs({ "ok", "warn" }) do
          local r = rig({ level_min = 0.15 })
          r.rodsAt(lo / 20, hi / 20); r.view.level = lvl
          local d = r.ask(req / 20)
          n = n + 1
          if not d.refused_by then
            local mean = (lo + hi) / 40
            if d.applied > 0.6 + 1e-9 then bad = "over level_max: " .. show(d) end
            if d.applied > lo / 20 + G.EPS and (lvl ~= "ok" or not d.raise) then bad = "a quiet raise: " .. show(d) end
            if d.raise and d.applied > mean + 0.05 + 1e-9 then bad = "more than a step: " .. show(d) end
            if d.applied > req / 20 + 1e-9 and d.applied > lo / 20 + 1e-9 and d.applied > 0.15 + 1e-9 then
              bad = "more than was asked: " .. show(d) end
          end
        end
      end
    end
  end
  test("in " .. n .. " requests, no raise outside the rules", bad == nil, bad)
end

print()
print(string.format("Results: %d passed, %d failed", passed, failed))
if failed > 0 then print("*** TESTS FAILED ***"); os.exit(1) end
print("*** ALL TESTS PASSED ***")
