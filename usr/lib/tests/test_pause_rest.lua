-- ╔══════════════════════════════════════════════════════════╗
-- ║  Regression Test: work goes on at once, waiting rests      ║
-- ║                                                            ║
-- ║  The kernel loop waited up to 0.1 s for a signal between   ║
-- ║  the 50 ms slices of a program at work, so the machine     ║
-- ║  rested most of the time a download or a copy took.        ║
-- ║  proc.restFor() says how long it may wait: nothing between ║
-- ║  slices, the rest of a proc.pause, and the full time when  ║
-- ║  only the dead or the backgrounded are "in a pause".       ║
-- ╚══════════════════════════════════════════════════════════╝
-- Run: lua usr/lib/tests/test_pause_rest.lua   (from the TOS-Dev root)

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
if not proc then
  print("FAIL: could not load process.lua"); print("Results: 0 passed, 1 failed"); os.exit(1)
end
-- What the loop did before: the full wait whenever nothing is queued.
proc.restFor = proc.restFor or function(most) return most end

print("=== pause and rest Tests ===")
print()

-- The kernel loop, as init.lua runs it, over a host queue: the pull takes a
-- signal that is there, or waits its time out.
local host, waited, pulls = {}, 0, 0
local function turn(most)
  local wait = proc.hasQueued() and 0 or proc.restFor(most or 0.1)
  pulls = pulls + 1
  local signal = table.remove(host, 1)
  if not signal then waited = waited + wait; clock = clock + wait end
  proc.tick(signal)
  return wait
end
local function near(a, b) return math.abs(a - b) < 1e-9 end

eq("no processes: the full wait", 0.1, proc.restFor(0.1))

-- ── Work in slices ──────────────────────────────────────────────
local done = false
local seen = {}
local other = proc.spawn("other seat", function()
  while true do
    local name = coroutine.yield()
    if name then seen[#seen + 1] = name .. " while " .. (done and "idle" or "busy") end
  end
end)
local worker = proc.spawn("worker", function()
  coroutine.yield()
  for _ = 1, 20 do clock = clock + 0.06; proc.yieldCooperative() end
  done = true
  while true do coroutine.yield() end
end)
turn()
eq("a process waiting for a signal: the full wait", 0.1, turn())
waited, pulls = 0, 0
for i = 1, 100 do
  if i == 5 then host[1] = table.pack("modem_message") end
  if done then break end
  turn()
end
eq("20 slices of work are done", true, done)
eq("...and the machine never sat idle between them", 0, waited)
eq("...while it pulled a signal between each two", true, pulls >= 19)
eq("a signal that came meanwhile reached the other seat at once",
  "modem_message while busy", seen[1])
turn()                                         -- the worker's copy of the signal
eq("the work is over: the full wait again", 0.1, turn())
eq("the headless loop's longer one as well", 0.5, turn(0.5))

-- ── A pause with a time ─────────────────────────────────────────
local gap
proc.kill(worker, { kernel = true })
local beeper = proc.spawn("beeper", function()
  local t0 = clock
  proc.pause(0.05)
  gap = clock - t0
  while true do coroutine.yield() end
end)
turn()
waited, pulls = 0, 0
while not gap and pulls < 10 do turn() end
eq("a pause of 0.05 s ends after 0.05 s, not after a whole wait", true, gap ~= nil and near(gap, 0.05))
eq("...and the machine rested through it", true, near(waited, 0.05))
proc.kill(beeper, { kernel = true })

-- ── Waiting by pausing in a loop ────────────────────────────────
local flag, turns = false, 0
local waiter = proc.spawn("waiter", function()
  while not flag do turns = turns + 1; proc.pause(0.1) end
end)
turn()
waited, pulls = 0, 0
local from = clock
for _ = 1, 10 do turn() end
eq("a program that waits by pausing: the machine rests all that time",
  true, near(waited, clock - from) and near(waited, 1))
host[1] = table.pack("modem_message")
turn()
eq("...and the other seat still hears at once", 2, #seen)
eq("...and its own copy, which it cannot take yet, does not wake the machine", 0.1,
  (function() turn(); return turn() end)())
flag = true
for _ = 1, 3 do turn() end
eq("...and it ends when it has what it waited for", nil, (function()
  local p = proc.get and proc.get(waiter); return p and p.state ~= "dead" and p.state or nil end)())

-- pause(0) is a turn of the loop: no rest, but never without a pull.
local spinning = true
local spinner = proc.spawn("spinner", function() while spinning do proc.pause(0) end end)
turn()
waited, pulls = 0, 0
host = { table.pack("one"), table.pack("two") }
for _ = 1, 12 do turn() end
eq("a dozen pause(0) take a dozen pulls and no waiting", "12 0", pulls .. " " .. waited)
eq("...and signals get through between them", 4, #seen)

-- ── Those that must not keep the machine awake ──────────────────
-- A kill in the middle of a pause leaves the mark: nothing resumes it to
-- clear it, and the last three dead stay in the table.
proc.kill(spinner, { kernel = true })
turn()
eq("killed in the middle of a pause: the full wait", 0.1, turn())
spinning = false

-- A full-screen program in the background is resumed at its own rate, then
-- not at all. Its pause must not hold the machine at full speed for good.
local prog = proc.spawn("program", function() while true do proc.pause(0) end end,
  { background = "drowsy" })
proc.setForeground(prog, nil, { kernel = true })
eq("a program in front that pauses: no wait", 0, (function() turn(); return turn() end)())
proc.setForeground(other, nil, { kernel = true })
turn()
eq("the same program in the background: the full wait", 0.1, turn())
clock = clock + (proc.BG_GRACE or 30) + 1
turn()
eq("...and frozen: the full wait", 0.1, turn())

-- ── os.sleep(0) between two pieces of work ──────────────────────
-- It is how an OpenOS program that computes for long keeps the machine
-- going: there every one of them is a turn. Here it was none at all, so the
-- whole computation was one resume, and OpenComputers stops one of those
-- after 5 seconds.
proc.kill(prog, { kernel = true })
local before, longest, finished, kept, heard = #seen, 0, false, nil, nil
local cruncher = proc.spawn("cruncher", function()
  local from = clock
  for _ = 1, 100 do
    clock = clock + 0.06
    longest = math.max(longest, clock - (proc.current()._resumeStart or 0))
    proc.sleep(0)
  end
  finished, heard = true, seen[before + 1]
  repeat kept = coroutine.yield() until kept
  while true do coroutine.yield() end
end)
turn()
host = { table.pack("modem_message") }
for _ = 1, 150 do if finished then break end; turn() end
eq("6 s of work with os.sleep(0) in it is done", true, finished)
eq("...in pieces no longer than the work between two of them", true, longest < 0.13)
eq("...and the other seat hears its signal meanwhile", "modem_message while idle", heard)
turn(); turn()
eq("...and the program has not lost its own copy", "modem_message", kept)
proc.kill(cruncher, { kernel = true })
do
  local rounds = 0
  proc.spawn("quick", function() for _ = 1, 1000 do rounds = rounds + 1; proc.sleep(0) end end)
  turn()
  eq("a thousand of them with nothing in between are not a thousand turns", 1000, rounds)
end

-- ── Both kernel loops ask it ────────────────────────────────────
do
  local src
  for _, p in ipairs({ "tos/kernel/init.lua", "TOS-Dev/tos/kernel/init.lua" }) do
    local f = io.open(p, "rb"); if f then src = f:read("a"); f:close(); break end
  end
  local n = 0
  for _ in (src or ""):gmatch("0 or proc%.restFor%(0%.[15]%)") do n = n + 1 end
  eq("the screen loop and the headless loop both ask it", 2, n)
end

print()
print(string.format("Results: %d passed, %d failed", passed, failed))
if failed > 0 then print("*** TESTS FAILED ***"); os.exit(1) end
print("All tests passed.")
