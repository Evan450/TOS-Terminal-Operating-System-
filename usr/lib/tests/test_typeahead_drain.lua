-- ╔══════════════════════════════════════════════════════════╗
-- ║  Regression Test: typed-ahead keys come back at full speed ║
-- ║                                                            ║
-- ║  Keys typed during a long command are queued (see          ║
-- ║  test_coop_yield.lua), and each tick hands the process one. ║
-- ║  The kernel loop waited up to 0.1 s between ticks whatever  ║
-- ║  was queued, so a typed-ahead line came back at a few keys  ║
-- ║  a second: the audit's E8 ("keys typed meanwhile are lost") ║
-- ║  on the headless runner was this. proc.hasQueued() lets the ║
-- ║  loop skip the wait while a backlog remains.                ║
-- ╚══════════════════════════════════════════════════════════╝
-- Run: lua usr/lib/tests/test_typeahead_drain.lua   (from the TOS-Dev root)

local passed, failed = 0, 0
local function eq(name, expected, actual)
  if expected == actual then
    passed = passed + 1; print("  PASS: " .. name)
  else
    failed = failed + 1
    print("  FAIL: " .. name .. "  (expected " .. tostring(expected)
      .. ", got " .. tostring(actual) .. ")")
  end
end

local clock = 0
package.loaded["computer"] = { uptime = function() return clock end,
  freeMemory = function() return 1e6 end }
package.loaded["kernel.event"] = { removeSource = function() end }

local proc
for _, p in ipairs({ "tos/kernel/process.lua", "TOS-Dev/tos/kernel/process.lua" }) do
  local chunk = loadfile(p); if chunk then proc = chunk(); break end
end
if not proc or not proc.hasQueued then
  print("FAIL: could not load process.lua / hasQueued missing")
  print("Results: 0 passed, 1 failed"); os.exit(1)
end

print("=== typed-ahead drain Tests ===")
print()

eq("no processes: nothing queued", false, proc.hasQueued())

-- A shell-like process: an event loop that records every key, and a long
-- command (`go`) that works in cooperative slices, as verify does.
local got = {}
local pid = proc.spawn("shell", function()
  while true do
    local a = coroutine.yield()
    if a == "go" then
      for _ = 1, 3 do clock = clock + 0.06; proc.yieldCooperative() end
    elseif a ~= nil then
      got[#got + 1] = a
    end
  end
end)
proc.tick(nil)
eq("a process waiting with an empty queue: nothing queued", false, proc.hasQueued())

proc.signalKernel(pid, "go")
proc.tick(nil)                                 -- the command starts
local typed = { "v", "e", "r", "s", "i", "o", "n", "\r" }
for _, k in ipairs(typed) do proc.signalKernel(pid, k) end
eq("keys typed during the command are queued", true, proc.hasQueued())

-- The kernel loop, as init.lua runs it: wait 0.1 s only when nothing is
-- queued. Count the idle time the loop would spend before every key lands.
local waited, ticks = 0, 0
while proc.hasQueued() or #got < #typed do
  ticks = ticks + 1
  if ticks > 100 then break end
  local wait = proc.hasQueued() and 0 or 0.1
  waited = waited + wait
  clock = clock + wait
  proc.tick(nil)
end
eq("every typed key reaches the event loop", #typed, #got)
eq("...in the order typed", "version\r", table.concat(got))
eq("...and the loop never sat idle while they were waiting", 0, waited)
eq("the backlog is gone afterwards", false, proc.hasQueued())
eq("...in a bounded number of ticks (the command's slices + one per key)",
  true, ticks <= #typed + 4)

-- A dead process's leftovers must not keep the loop awake forever.
local pid2 = proc.spawn("doomed", function() while true do coroutine.yield() end end)
proc.tick(nil)
proc.signalKernel(pid2, "x")
proc.kill(pid2, { kernel = true })
proc.tick(nil)
eq("a dead process's queue does not count", false, proc.hasQueued())

-- Both kernel loops ask it.
do
  local src
  for _, p in ipairs({ "tos/kernel/init.lua", "TOS-Dev/tos/kernel/init.lua" }) do
    local f = io.open(p, "rb"); if f then src = f:read("a"):gsub("\r\n", "\n"); f:close(); break end
  end
  local n = 0
  for _ in (src or ""):gmatch("event%.pull%(%(proc%.hasQueued and proc%.hasQueued%(%)%) and 0 or") do n = n + 1 end
  eq("the screen loop and the headless loop both skip the wait on a backlog", 2, n)
end

print()
print(string.format("Results: %d passed, %d failed", passed, failed))
if failed > 0 then print("*** TESTS FAILED ***"); os.exit(1) end
print("All tests passed.")
