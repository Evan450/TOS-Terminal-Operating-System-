-- ╔══════════════════════════════════════════════════════════════╗
-- ║  Test: a program that computes gives the others a turn         ║
-- ║                                                                ║
-- ║  OpenComputers has no debug.sethook, so a program that did not  ║
-- ║  wait held every seat, heard no Ctrl+C, and was stopped by the  ║
-- ║  machine after 5 seconds. A program loaded through the sandbox  ║
-- ║  now has countdowns in its loops (kernel.instrument), and       ║
-- ║  proc.turn sets it aside after 50 ms. What matters as much is   ║
-- ║  where it must NOT: in a sort, in a callback, in a coroutine    ║
-- ║  someone else resumes, and never so that the program notices.   ║
-- ╚══════════════════════════════════════════════════════════════╝
-- Run: lua usr/lib/tests/test_time_slices.lua   (from the TOS-Dev root)

local passed, failed = 0, 0
local function test(name, cond, why)
  if cond then passed = passed + 1; print("  PASS: " .. name)
  else failed = failed + 1; print("  FAIL: " .. name .. (why ~= nil and "  (" .. tostring(why) .. ")" or "")) end
end
local function eq(name, expected, actual)
  test(name, expected == actual, "expected " .. tostring(expected) .. ", got " .. tostring(actual))
end

package.path = "tos/?.lua;" .. package.path
local clock, signals = 0, {}
local fakeComputer = {
  uptime = function() return clock end, freeMemory = function() return 4e6 end,
  totalMemory = function() return 8e6 end, address = function() return "addr" end,
  pushSignal = function() end, beep = function() end,
  pullSignal = function()
    local s = table.remove(signals, 1)
    if s then return table.unpack(s, 1, s.n) end
  end,
}
package.loaded["computer"] = fakeComputer
package.loaded["component"] = { list = function() return function() end end, proxy = function() end }
local settings = {}
package.loaded["kernel.config"] = { get = function(k) return settings[k] end }
--! The scheduler's other limit needs a hook this host has and OpenComputers
--! does not: without it, as there, the slices are on their own.
local realDebug = debug
debug = { traceback = realDebug.traceback, getinfo = realDebug.getinfo }

local proc    = require("kernel.process")
local event   = require("kernel.event")
local sandbox = require("kernel.sandbox")
print("=== time slices for programs ===")

-- Load `src` as a program and give it the names in `extra`.
local function program(src, extra, turn)
  local env = sandbox.build({ caps = { load = true } })
  env.work = function(t) clock = clock + (t or 0.01) end
  for k, v in pairs(extra or {}) do env[k] = v end
  return assert(sandbox.load(src, "=prog", env, turn)), env
end
-- Start it, and a neighbour that counts its own turns.
local function start(fn, opts)
  local r = { turns = 0 }
  r.pid = proc.spawn("prog", function() r.ok, r.err = pcall(fn); r.done = true end, opts)
  r.other = proc.spawn("neighbour", function() while true do r.turns = r.turns + 1; coroutine.yield() end end)
  return r
end
local function finish(r) proc.kill(r.pid, { kernel = true }); proc.kill(r.other, { kernel = true }); proc.tick(nil) end

-- ── The point of it ────────────────────────────────────────────────
do
  local fn, env = program("for i = 1, 100 do work() count = i end")
  local r = start(fn)
  proc.tick(nil)
  test("a program that computes stops after about its 50 ms", env.count < 20, env.count)
  local ticks = 1
  while not r.done and ticks < 200 do proc.tick(nil); ticks = ticks + 1 end
  eq("and gets all its work done", 100, env.count)
  test("the neighbour had a turn each time", r.turns >= 8, r.turns)
  finish(r)
end
do
  settings.timeSlices = false
  local fn = program("for i = 1, 100 do work() count = i end")
  settings.timeSlices = nil
  local r = start(fn)
  proc.tick(nil)
  eq("`optimize slices off`: it yields when it chooses to", true, r.done)
  finish(r)
end

-- ── Ctrl+C ends a program that never waits ─────────────────────────
do
  local r = start((program("while true do work() end")))
  proc.tick(nil)
  eq("the first ^C is only told to it", "signal", proc.interrupt(r.pid))
  proc.tick(nil)
  eq("the second stops the program, not the shell it runs in", "program", proc.interrupt(r.pid))
  proc.tick(nil)
  eq("...with the word the shell knows", "interrupted", r.err)
  finish(r)

  r = start((program("while true do pcall(function() while true do work() end end) end")))
  proc.tick(nil); proc.interrupt(r.pid); proc.interrupt(r.pid); proc.tick(nil)
  test("a program that catches it goes on, as with any other wait", not r.done)
  for _ = 1, 3 do proc.tick(nil) end
  test("...and goes on", not r.done)
  proc.interrupt(r.pid); proc.interrupt(r.pid)
  for _ = 1, 3 do proc.tick(nil) end
  eq("the same again ends it, whatever it catches", "interrupted", r.err)
  finish(r)

  -- What the shell runs next, after its prompt, has nothing to do with that.
  local fn, env = program("while true do pcall(function() while true do work() end end) end")
  r = { turns = 0 }
  local second = program("for i = 1, 30 do work() count = i end", env)
  r.pid = proc.spawn("shell", function()
    r.first = select(2, pcall(fn))
    proc.promptWait()
    r.ok, r.err = pcall(second)
    r.done = true
  end)
  proc.tick(nil)
  for _ = 1, 2 do proc.interrupt(r.pid); proc.interrupt(r.pid); proc.tick(nil); proc.tick(nil) end
  eq("(the first program is ended)", "interrupted", r.first)
  for _ = 1, 20 do proc.tick(nil) end
  eq("the next one is left alone", true, r.ok)
  proc.kill(r.pid, { kernel = true })

  -- A waiting program that takes ^C for a command of its own, now and then.
  r = start(function() while true do pcall(proc.asProgram, coroutine.yield) end end)
  proc.tick(nil)
  for _ = 1, 5 do
    proc.interrupt(r.pid); proc.interrupt(r.pid)
    proc.tick(nil); proc.tick(nil)
    clock = clock + 60
  end
  local p = proc.get(r.pid)
  test("a minute between them, it is never ended", p ~= nil and p.state ~= proc.STATE.DEAD and not r.done)
  for _ = 1, 3 do proc.interrupt(r.pid); proc.interrupt(r.pid); proc.tick(nil); proc.tick(nil) end
  p = proc.get(r.pid)
  test("one that has no countdowns and will not listen goes with its shell", p == nil or p.state == proc.STATE.DEAD)
  finish(r)
end

-- ── What it was sent meanwhile is still there ──────────────────────
do
  local got = {}
  local fn = program("for i = 1, 30 do work() end hear(yield()) hear(yield())",
    { yield = coroutine.yield, hear = function(...) got[#got + 1] = table.concat({ ... }, ",") end })
  local r = start(fn)
  proc.setForeground(r.pid, nil, { kernel = true })
  proc.tick(nil)
  proc.tick(table.pack("key_down", "kb", 97))
  proc.signalKernel(r.pid, "hello")
  for _ = 1, 20 do proc.tick(nil) end
  eq("the key typed while it computed comes first", "key_down,kb,97", got[1])
  eq("then the rest", "hello", got[2])
  finish(r)
end

-- ── Another seat's keys do not wait for a slice each ───────────────
do
  local fn, env = program("n = 0 while true do work() n = n + 1 end")
  local r = start(fn)
  local heard = 0
  local typist = proc.spawn("typist", function() while true do if coroutine.yield() then heard = heard + 1 end end end)
  proc.setForeground(typist, nil, { kernel = true })
  proc.tick(nil)
  local before, at = env.n, clock
  for _ = 1, 8 do proc.tick(table.pack("key_down", "kb", 97)) end
  eq("eight keys go by before its next slice", before, env.n)
  test("...and reach who they are for at once", heard >= 7 and clock == at, heard)
  for _ = 1, 8 do proc.tick(table.pack("key_down", "kb", 97)) end
  test("but it goes on however much is typed", env.n > before, env.n)
  proc.setForeground(r.pid, nil, { kernel = true })
  before = env.n
  proc.tick(table.pack("key_down", "kb", 97))
  test("its own keys do not hold it up", env.n > before, env.n)
  proc.kill(typist, { kernel = true })
  finish(r)
end

-- ── Where Lua cannot yield ─────────────────────────────────────────
do
  local fn, env = program([[
    local t = {}
    for i = 1, 40 do t[i] = (i * 7) % 41 end
    table.sort(t, function(a, b) for _ = 1, 2 do work(0.03) end return a < b end)
    sorted = t[1] == 1 and t[40] == 40
    out = ("abc"):gsub("%w", function(c) for _ = 1, 9 do work(0.03) end return c:upper() end)
  ]])
  local r = start(fn)
  for _ = 1, 400 do proc.tick(nil) end
  eq("a loop inside a sort's comparison does not raise", nil, r.err)
  eq("the sort is right", true, env.sorted)
  eq("and so is a gsub with a function", "ABC", env.out)
  finish(r)
end

-- ── A program's own coroutines ─────────────────────────────────────
do
  local fn, env = program([[
    local gen = coroutine.wrap(function(first)
      local got = first
      for i = 1, 20 do for _ = 1, 3 do work(0.03) end got = got + coroutine.yield(i, "v" .. i) end
      return "end", got
    end)
    seen, sum = {}, 0
    local a, b = gen(100)
    while a ~= "end" do seen[#seen + 1] = a .. b; a, b = gen(1) end
    total = b
    local co = coroutine.create(function() for i = 1, 50 do work(0.03) end error("oops", 0) end)
    ok, why = coroutine.resume(co)
    dead = coroutine.status(co)
    local w = coroutine.wrap(function() error("inside") end)
    _, said = pcall(w)
    -- One inside the other.
    deep = coroutine.wrap(function()
      return (coroutine.wrap(function() local n = 0 for i = 1, 40 do work(0.03) n = n + 1 end return n end))()
    end)()
  ]])
  local r = start(fn)
  proc.tick(nil)
  test("a slice ends inside a coroutine too", not r.done)
  local ticks = 1
  while not r.done and ticks < 1000 do proc.tick(nil); ticks = ticks + 1 end
  eq("nothing went wrong", nil, r.err)
  eq("the program saw only the values it yielded", "1v1 2v2 3v3 20v20",
    table.concat({ env.seen[1], env.seen[2], env.seen[3], env.seen[20] }, " "))
  eq("no more of them than there are", 20, #env.seen)
  eq("and what it sent in arrived", 120, env.total)
  eq("an error in a coroutine is resume's answer", "oops", env.why)
  eq("...and the coroutine is dead", "dead", env.dead)
  test("wrap raises what was raised inside", tostring(env.said):find("inside", 1, true) ~= nil, env.said)
  eq("a coroutine in a coroutine", 40, env.deep)
  test("the neighbour was served all along", r.turns > 50, r.turns)
  finish(r)
end
do
  -- The kernel's own resume knows nothing of slices: such a coroutine keeps
  -- the machine until it yields, and what it yields is its own.
  local fn = program("for i = 1, 20 do work(0.03) end return 'whole'")
  local first
  local r = start(function() local co = coroutine.create(fn); first = table.pack(coroutine.resume(co)) end)
  proc.tick(nil)
  eq("a coroutine someone else resumes is not cut", "whole", first and first[2])
  finish(r)
end

-- ── Callbacks ──────────────────────────────────────────────────────
print("-- a program's own timers and listeners --")
do
  local log = {}
  local fn = program([[
    listen(); timer()
    for i = 1, 30 do work() ; note("w") end
    note("waits"); repeat until yield() == "stop"
  ]], {
    note = function(s) log[#log + 1] = s end, yield = coroutine.yield,
    listen = function() event.on("ping", function(_, n) log[#log + 1] = "ping" .. n end, "compat:event") end,
    timer = function() event.timer(0.1, function() log[#log + 1] = "timer" end, "compat:event") end,
  })
  local r = start(fn)
  proc.tick(nil)
  for i = 1, 3 do signals[#signals + 1] = table.pack("ping", i) end
  for _ = 1, 40 do proc.tick(table.pack(event.pull(0))) end
  local text = table.concat(log, " ")
  local at = text:find("waits", 1, true)
  test("none of them runs in the middle of its work",
    at and not text:sub(1, at):find("ping", 1, true) and not text:sub(1, at):find("timer", 1, true), text)
  test("all of them run once it waits, in order",
    text:find("waits.*ping1 ping2 ping3") ~= nil and text:find("waits.*timer") ~= nil, text)
  finish(r)

  -- A callback of a program is the kernel loop's work: no slice ends there.
  local ran = 0
  local cb = program("for i = 1, 20 do work(0.03) end ran()", { ran = function() ran = ran + 1 end })
  local r2 = start(function() event.timer(0, cb, "compat:event"); coroutine.yield() end)
  proc.tick(nil); clock = clock + 1; event.pull(0)
  eq("a long callback runs to its end", 1, ran)
  finish(r2)
end

-- ── Every program comes this way ───────────────────────────────────
print("-- the places that load programs --")
do
  local function read(path) local h = assert(io.open(path, "rb"), path); local s = h:read("a"); h:close(); return s end
  -- A load() with an environment that is a program's. Data files are loaded
  -- with {} or nothing, and services (kernel.rc) are the machine's own.
  for _, path in ipairs({ "tos/kernel/pkg.lua", "tos/kernel/cron.lua", "tos/compat/shell_api.lua",
      "tos/shell/panels/executor.lua", "tos/shell/panels/context.lua",
      "tos/shell/panels/commands/admin.lua", "tos/shell/panels/commands/extras.lua" }) do
    local src, stray = read(path), nil
    for call in src:gmatch("[^%.%w_]load(%b())") do
      if call:find("[eE]nv%)$") then stray = call end
    end
    eq(path .. " has no load() of its own for a program", nil, stray)
  end
  local env = sandbox.build({ caps = { load = true } })
  env.work = function(t) clock = clock + t end
  local fn = assert(env.load("for i = 1, 40 do work(0.03) end return 1"))
  local r = start(fn)
  proc.tick(nil)
  test("nor does a program that loads another", not r.done)
  finish(r)
end

-- A package that shares its files with a service of its own must not be cut
-- between reading one and writing it back.
do
  local env = sandbox.build({ caps = {}, cooperative = true })
  env.work = function(t) clock = clock + t end
  local r = start(assert(sandbox.load("for i = 1, 40 do work(0.03) end return 1", "=pkg:mail", env)))
  proc.tick(nil)
  eq("a service package's command runs to its own yield", true, r.done)
  finish(r)
  local src = assert(io.open("tos/kernel/pkg.lua", "rb")):read("a")
  test("and kernel.pkg builds one that way", src:find('m.kind == "service"', 1, true) ~= nil
    and select(2, src:gsub("cooperative = gently", "")) == 2)
end

debug = realDebug
print()
print(string.format("Results: %d passed, %d failed", passed, failed))
if failed > 0 then print("*** TESTS FAILED ***"); os.exit(1) end
print("All tests passed.")
