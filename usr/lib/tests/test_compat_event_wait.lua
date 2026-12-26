-- ╔══════════════════════════════════════════════════════════════╗
-- ║  Regression Test: event.pull waits without stopping the machine ║
-- ║                                                                ║
-- ║  compat.event waited for any named signal but a key by pulling  ║
-- ║  the machine's own queue. Nothing else ran until it came: with  ║
-- ║  event.pull(25, "touch") on one seat, the other seat froze for  ║
-- ║  25 s and the line typed there was lost (headless machine).     ║
-- ║  A program waits by yielding now, whatever it waits for. The    ║
-- ║  other half of OpenOS's call is checked with it: a name is a    ║
-- ║  pattern, and further arguments must match too.                 ║
-- ║                                                                ║
-- ║  Drives the REAL compat.event, kernel.event, kernel.process and ║
-- ║  kernel.sandbox.                                                ║
-- ╚══════════════════════════════════════════════════════════════╝
-- Run: lua usr/lib/tests/test_compat_event_wait.lua   (from TOS-Dev)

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

local clock, queue, inKernel, rawPulls = 0, {}, true, 0
local ADDR = "modem-aaaa"
local card = { address = ADDR, type = "modem", ports = {} }
function card.open(p) card.ports[p] = true; return true end
function card.close(p) card.ports[p] = nil; return true end
function card.isOpen(p) return card.ports[p] == true end
package.loaded["computer"] = {
  uptime = function() return clock end,
  pullSignal = function(t)
    --! The machine's queue is the kernel's to read. A pull from inside a
    --! process is the freeze: nothing else runs until it returns.
    if not inKernel then rawPulls = rawPulls + 1 end
    local s = table.remove(queue, 1)
    if s then return table.unpack(s) end
    clock = clock + math.min(t or 3600, 3600)
  end,
  pushSignal = function() end,
  freeMemory = function() return 4e6 end, totalMemory = function() return 8e6 end,
  address = function() return "pc" end, beep = function() end,
}
package.loaded["component"] = {
  list = function(f)
    local done = f ~= nil and f ~= "modem"
    return function() if not done then done = true return ADDR, "modem" end end
  end,
  type = function(a) return a == ADDR and "modem" or nil end,
  slot = function() return 0 end,
  proxy = function(a) return a == ADDR and card or nil end,
  get = function(a) return a end,
  isAvailable = function() return true end,
  getPrimary = function() return card end,
  invoke = function(_, m, ...) return card[m](...) end,
}
_G._TOS = { net = { kernelPorts = function() return { [42] = true } end } }

local sandbox = require("kernel.sandbox")
local proc    = require("kernel.process")
local kEvent  = require("kernel.event")
local event   = require("compat.event")

--- One turn of the kernel's loop, at most half a second of waiting.
local function turn()
  local sig = table.pack(kEvent.pull(0.5))
  inKernel = false
  proc.tick(sig[1] and sig or nil)
  inKernel = true
end
local function run(turns) for _ = 1, turns do turn() end end

--- Run fn as a program, and hand back what it returned.
local function program(fn)
  local box = {}
  local pid = proc.spawn("program", function()
    box.r = table.pack(pcall(fn)); box.at = clock
    table.remove(box.r, 1); box.r.n = box.r.n - 1
  end)
  proc.setForeground(pid, nil, { kernel = true })   -- a click goes to the front one
  return box
end

print("=== another program runs while one waits ===")
do
  rawPulls = 0
  local turns = 0
  proc.spawn("other seat", function()
    while true do turns = turns + 1; coroutine.yield() end
  end)
  local box = program(function() return event.pull(25, "touch") end)
  local started = clock
  run(20)
  eq("it never reads the machine's queue itself", 0, rawPulls)
  eq("the other program ran every turn", 20, turns)
  eq("...and it is still waiting, 10 s in", nil, box.r)
  run(45)
  eq("it gives up when its time is over", true, box.r ~= nil and box.r[1] == nil)
  local waited = box.at and (box.at - started) or -1
  eq("...after the 25 s it asked for", true, waited >= 25 and waited < 27)
end

print("=== what it wakes for ===")
local function heard(fn, ...)
  local box = program(fn)
  run(1)
  for _, sig in ipairs({ ... }) do queue[#queue + 1] = sig end
  run(#{ ... } + 1)
  if box.r then return table.unpack(box.r, 1, box.r.n) end
end
eq("the signal it named, past the others", 12, select(3,
  heard(function() return event.pull(30, "touch") end,
    { "my_signal" }, { "touch", "screen", 12, 4, 0 })))
eq("with no time limit", "touch",
  (heard(function() return event.pull("touch") end, { "touch", "screen", 1, 1, 0 })))
eq("nil for the time means no limit", "touch",
  (heard(function() return event.pull(nil, "touch") end,
    { "my_signal" }, { "touch", "screen", 1, 1, 0 })))
eq("the name is a pattern", "my_timer_2",
  (heard(function() return event.pull(30, "^my_timer") end, { "other" }, { "my_timer_2" })))
eq("further arguments must match", 9, select(3,
  heard(function() return event.pull(30, "done", "job", nil, true) end,
    { "done", "other", 1, true }, { "done", "job", 2, false }, { "done", "job", 9, true })))
eq("pullFiltered takes a function", "b",
  (heard(function() return event.pullFiltered(30, function(n) return n == "b" end) end,
    { "a" }, { "b" })))
eq("...with no time limit too", "b",
  (heard(function() return event.pullFiltered(function(n) return n == "b" end) end,
    { "a" }, { "b" })))
eq("pullMultiple takes several names", "drag",
  (heard(function() return event.pullMultiple(30, "touch", "drag") end,
    { "scroll" }, { "drag", "s", 1, 1, 0 })))

print("=== and what it does not ===")
eq("a kernel signal is not handed over by name", nil,
  (heard(function() return event.pull(1, "tos_logout") end, { "tos_logout" })))
eq("...nor by a pattern", "mine",
  (heard(function() return event.pull(30, ".*") end, { "tos_logout" }, { "mine" })))
eq("the network's traffic is not either", nil,
  (heard(function() return event.pull(1, "modem_message") end,
    { "modem_message", ADDR, "peer", 42, 5, "kernel traffic" })))
eq("a port the program opened itself is its own", "pong", select(6,
  heard(function()
    local env = sandbox.build({ caps = { component = true, ["peripheral.modem"] = true } })
    env.component.proxy(ADDR).open(7777)
    return event.pull(30, "modem_message")
  end, { "modem_message", ADDR, "peer", 42, 5, "kernel traffic" },
       { "modem_message", ADDR, "robot", 7777, 5, "pong" })))

print("=== outside a process ===")
do
  -- A listener or a service's start() runs in the kernel's own loop, where
  -- there is nobody to yield to: the wait is short, whatever was asked.
  local at = clock
  eq("a wait with no limit ends", nil, (event.pull("touch")))
  eq("...within three seconds", true, clock - at <= 3)
  -- kernel.event.pull comes back for every timer that is due, and some timer
  -- of the machine's is always due.
  local ticks = 0
  local id = kEvent.interval(0.25, function() ticks = ticks + 1 end)
  at = clock
  eq("a timed wait gives up", nil, (event.pull(2, "touch")))
  eq("...when its time is over, not at the next timer", 2, clock - at)
  eq("...and the timers ran meanwhile", true, ticks >= 7)
  kEvent.cancelTimer(id)
end

print(string.format("\nResults: %d passed, %d failed", passed, failed))
if failed > 0 then print("*** TESTS FAILED ***"); os.exit(1) end
print("All tests passed.")
