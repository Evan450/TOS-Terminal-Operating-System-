-- ╔══════════════════════════════════════════════════════════════════╗
-- ║  Regression Test: a long command is not kept waiting between       ║
-- ║  its slices                                                        ║
-- ║                                                                    ║
-- ║  A command that works for long pauses every 0.05 s so the other    ║
-- ║  seats get their turn. The kernel's loop then waited up to 0.1 s   ║
-- ║  for a signal before it resumed it, because nothing was queued:    ║
-- ║  two thirds of `find /`, of a download and of every other long     ║
-- ║  command was that wait, on a machine with nothing else to do.      ║
-- ║  proc.restFor() counts a process in the middle of its work now.    ║
-- ║  A process that waits on purpose, or was sent to the background,   ║
-- ║  is still none of the loop's hurry.                                ║
-- ╚══════════════════════════════════════════════════════════════════╝
-- Run: lua usr/lib/tests/test_slice_no_wait.lua   (from the TOS-Dev root)

local passed, failed = 0, 0
local function test(name, cond, detail)
  if cond then passed = passed + 1; print("  PASS: " .. name)
  else failed = failed + 1; print("  FAIL: " .. name .. (detail ~= nil and ("  [" .. tostring(detail) .. "]") or "")) end
end

local clock = 0
package.loaded["computer"] = { uptime = function() return clock end, freeMemory = function() return 1e6 end }
package.loaded["kernel.event"] = { removeSource = function() end }
local proc = assert(loadfile("tos/kernel/process.lua"))()

-- The kernel's loop, as init.lua runs it (test_typeahead_drain.lua and
-- test_pause_rest.lua check that both loops ask this). Returns the seconds it waited and its passes.
local function loop(isDone, limit)
  local waited, passes = 0, 0
  while not isDone() and passes < (limit or 1000) do
    local wait = proc.hasQueued() and 0 or proc.restFor(0.1)
    waited, passes, clock = waited + wait, passes + 1, clock + wait
    proc.tick(nil)
  end
  return waited, passes
end

local function atWork() return proc.hasQueued() or proc.restFor(0.1) == 0 end

print("=== long work is not kept waiting ===")
print("\n-- a command that works for two seconds --")
do
  local done = false
  proc.spawn("find", function()
    for _ = 1, 200 do clock = clock + 0.01; proc.yieldCooperative() end
    done = true
  end)
  local before = clock
  local waited = loop(function() return done end)
  test("it ends", done)
  test("the loop waited once at most, to start it", waited <= 0.1, waited .. " s")
  test("...so it took the two seconds", clock - before < 2.2, clock - before)
end

print("\n-- a pause of no length --")
do
  local done = false
  proc.spawn("reclaim", function() for _ = 1, 12 do proc.pause(0) end; done = true end)
  local waited = loop(function() return done end)
  test("a dozen of them are over at once", done and waited <= 0.1, waited .. " s")
end

print("\n-- what waits on purpose --")
do
  local done, before = false, clock
  proc.spawn("beeps", function() proc.pause(2); done = true end)
  local waited, passes = loop(function() return done end)
  test("a pause lasts as long as it was asked to", done and clock - before >= 2, clock - before)
  test("...and the loop sleeps through it", passes <= 25, passes .. " passes")
  -- Twenty waits of 0.1 s come to a hair under 2.
  test("...which it never counted as work", waited > 2 - 1e-9, string.format("%.17g", waited))
end
do
  proc.spawn("shell", function() while true do coroutine.yield() end end)
  proc.tick(nil)
  test("a shell at its prompt is not work", atWork() == false)
end

print("\n-- a program sent to the background in the middle of its work --")
do
  local pid = proc.spawn("game", function()
    while true do clock = clock + 0.06; proc.yieldCooperative() end
  end, { background = "drowsy", display = 1 })
  proc.setForeground(pid, 1, { kernel = true })
  proc.tick(nil)
  test("in front, it is work", atWork() == true)
  proc.setForeground(999, 1, { kernel = true })
  proc.tick(nil); proc.tick(nil)
  test("behind another, the loop does not spin for it", atWork() == false)
  proc.kill(pid, { kernel = true })
end

print("\n-- a command that ended in the middle of a slice --")
do
  local pid = proc.spawn("doomed", function() while true do clock = clock + 0.06; proc.yieldCooperative() end end)
  proc.tick(nil)
  test("it was at work", atWork() == true)
  proc.kill(pid, { kernel = true })
  test("...and is not any more", atWork() == false)
end

print()
print(string.format("Results: %d passed, %d failed", passed, failed))
if failed > 0 then print("*** TESTS FAILED ***"); os.exit(1)
else print("All tests passed.") end
