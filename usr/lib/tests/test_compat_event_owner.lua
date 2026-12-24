-- ╔══════════════════════════════════════════════════════════════╗
-- ║  Regression Test: a program's timers are its own, and only its  ║
-- ║                                                                ║
-- ║   * event.cancel(n) of the OpenOS layer cancelled ANY timer:    ║
-- ║     the ids are 1, 2, 3 ..., so a guest's program could count   ║
-- ║     through them and stop cron, a service or another user's.    ║
-- ║   * a timer set from inside a timer belonged to nobody: it went ║
-- ║     on after its program had ended, and after the logout.       ║
-- ║   * OpenOS stops a timer or listener that returns false, gives  ║
-- ║     listen()'s id back, and takes it in cancel(). Not here.     ║
-- ║   * a one-time timer whose function failed ran for ever.        ║
-- ║                                                                ║
-- ║  Drives the REAL compat.event, kernel.event and kernel.process. ║
-- ╚══════════════════════════════════════════════════════════════╝
-- Run: lua usr/lib/tests/test_compat_event_owner.lua   (from TOS-Dev)

local passed, failed = 0, 0
local function eq(name, expected, actual)
  if expected == actual then passed = passed + 1; print("  PASS: " .. name)
  else
    failed = failed + 1
    print("  FAIL: " .. name .. "  (expected " .. tostring(expected)
      .. ", got " .. tostring(actual) .. ")")
  end
end

package.path = "tos/?.lua;tos/?/init.lua;" .. package.path
local clock, queue = 0, {}
package.loaded["computer"] = {
  uptime = function() return clock end,
  pullSignal = function(t)
    local s = table.remove(queue, 1)
    if s then return table.unpack(s) end
    clock = clock + (t or 0)
  end,
  pushSignal = function(...) queue[#queue + 1] = { ... } end,
  freeMemory = function() return 4e6 end, totalMemory = function() return 8e6 end,
  address = function() return "pc" end, beep = function() end,
}
package.loaded["component"] = {
  list = function() return function() end end, type = function() end,
  proxy = function() end, isAvailable = function() return false end,
}
_G._TOS = {}

local proc   = require("kernel.process")
local kEvent = require("kernel.event")
local event  = require("compat.event")

local function run(seconds)
  local stop = clock + seconds
  while clock < stop do
    local sig = table.pack(kEvent.pull(0.1))
    proc.tick(sig[1] and sig or nil)
  end
end
--- A program that does fn, then stays until it is told to go.
local function program(name, fn)
  local p = {}
  p.pid = proc.spawn(name, function()
    p.r = table.pack(pcall(fn))
    while not p.go do coroutine.yield() end
  end)
  run(0.2)
  assert(p.r and p.r[1], p.r and p.r[2])
  return p, p.r[2]
end

print("=== event.cancel reaches only the program's own ===")
do
  local ticks, theirs = 0, 0
  local kernelId = kEvent.interval(1, function() ticks = ticks + 1 end, "cron")
  local other = program("other user's", function()
    event.timer(1, function() theirs = theirs + 1 end, math.huge)
  end)
  local rogue = program("rogue", function()
    local n = 0
    for id = 1, 100 do if event.cancel(id) then n = n + 1 end end
    return n
  end)
  eq("counting through the ids finds none of them", 0, rogue.r[2])
  ticks, theirs = 0, 0
  run(5)
  eq("the kernel's timer still runs", true, ticks >= 4)
  eq("...and the other program's", true, theirs >= 4)
  kEvent.cancelTimer(kernelId)
  other.go, rogue.go = true, true
  run(0.3)

  local mine = 0
  local p = program("own", function()
    local id = event.timer(1, function() mine = mine + 1 end, math.huge)
    return event.cancel(id)
  end)
  eq("its own it can cancel", true, p.r[2])
  run(3)
  eq("...and it is gone", 0, mine)
  p.go = true
end

print("=== what a timer sets up belongs to the program too ===")
do
  local inner, stopped = 0, nil
  local p = program("nested", function()
    event.timer(0.5, function()
      event.timer(0.5, function() inner = inner + 1 end, math.huge)
    end)
  end)
  run(3)
  eq("it runs while the program does", true, inner > 0)
  p.go = true
  run(0.5)
  inner = 0
  run(3)
  eq("...and not after it has ended", 0, inner)

  local id
  p = program("from inside", function()
    id = event.timer(0.5, function() stopped = (stopped or 0) + 1; event.cancel(id) end, math.huge)
  end)
  run(4)
  eq("a timer can cancel itself by its id", 1, stopped)
  p.go = true
end

print("=== OpenOS's rules ===")
do
  local n, again, late, fails, three = 0, nil, 0, 0, 0
  local function once() n = n + 1; return false end
  local p, id = program("listener", function() return event.listen("ping", once) end)
  eq("listen gives an id", "number", type(id))
  queue = { { "ping" }, { "ping" }, { "ping" } }
  run(1)
  eq("a listener that returns false is not called again", 1, n)
  p.go = true
  p = program("again", function()
    again = event.listen("ping", once)
    return event.cancel(again)
  end)
  eq("...and can be put back", "number", type(again))
  eq("cancel takes a listener's id", true, p.r[2])
  queue = { { "ping" } }
  run(1)
  eq("...and it is gone", 1, n)
  p.go = true
  p = program("listen after cancel", function() return event.listen("ping", once) end)
  eq("...so it can be put back again", "number", type(p.r[2]))
  p.go = true

  p = program("timers", function()
    event.timer(0.3, function() late = late + 1; return false end, math.huge)
    event.timer(0.3, function() fails = fails + 1; error("no") end)
    event.timer(0.3, function() three = three + 1 end, 3)
  end)
  run(5)
  eq("a timer that returns false stops", 1, late)
  eq("a one-time timer that fails is still one time", 1, fails)
  eq("one for three times runs three", 3, three)
  p.go = true
end

print(string.format("\nResults: %d passed, %d failed", passed, failed))
if failed > 0 then print("*** TESTS FAILED ***"); os.exit(1) end
print("All tests passed.")
