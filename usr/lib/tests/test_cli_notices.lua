-- ╔══════════════════════════════════════════════════════════════╗
-- ║  Regression Test: a notice reaches the command line           ║
-- ║                                                                ║
-- ║  `notify "Reactor maintenance"` answered "Raised on every      ║
-- ║  seat", and a seat at the command line showed nothing: only    ║
-- ║  the full interface ever asked kernel.notify what was waiting. ║
-- ║  An intercom alarm or a package's warning ran out unseen, and  ║
-- ║  a program waiting for its answer never got one. ^C at the     ║
-- ║  prompt did nothing either: the kernel sends "tos_interrupt"   ║
-- ║  and the prompt listened for another name.                     ║
-- ║                                                                ║
-- ║  The real kernel.notify at a real seat (fixture_shell.lua).    ║
-- ╚══════════════════════════════════════════════════════════════╝
-- Run: lua usr/lib/tests/test_cli_notices.lua   (from TOS-Dev)

local passed, failed = 0, 0
local function test(name, cond, detail)
  if cond then passed = passed + 1; print("  PASS: " .. name)
  else
    failed = failed + 1
    print("  FAIL: " .. name .. (detail ~= nil and ("  (" .. tostring(detail) .. ")") or ""))
  end
end
local function has(s, w) return tostring(s):find(w, 1, true) ~= nil end

local here = ((arg and arg[0]) or ""):gsub("[^/\\]*$", "")
local bench = dofile(here .. "fixture_shell.lua")

-- Idle ticks, enough for the once-a-second look and the 3 s of quiet.
local function idle(b, n) for _ = 1, n or 100 do b.send() end end

print("=== shown at the prompt ===")
do
  local b = bench.new({})
  b.cmd('notify "Reactor maintenance" --title REACTOR')
  idle(b)
  test("the message is on the screen", has(b.screen(), "Reactor maintenance"), b.screen())
  test("...with its title", has(b.screen(), "REACTOR"))
  test("...and who sent it", has(b.screen(), "notify/alice"))
  local nf = require("kernel.notify")
  test("it is not answered before anyone answers", nf.depth() == 1 and nf.result(1) == nil)
  b.key("enter")
  test("Enter answers it", nf.depth() == 0 and nf.result(1) == 1, nf.depth())
  test("the prompt is back", has(b.cmd("echo still here"), "still here"), b.screen())
end

print()
print("=== a half-typed line is kept ===")
do
  local b = bench.new({})
  b.cmd("clear")
  local nf = require("kernel.notify")
  local id = nf.post({ message = "Open the door?", from = "door", buttons = { "Open", "Leave it" } })
  b.type("echo half a l")
  idle(b)
  test("the question and its buttons are shown", has(b.screen(), "Open the door?")
    and has(b.screen(), "Open") and has(b.screen(), "Leave it"), b.screen())
  b.type("1"); b.key("enter")
  test("the answer is the button chosen", nf.result(id) == 1, nf.result(id))
  b.type("ine"); b.key("enter")
  test("the line goes on where it was", has(b.screen(), "half a line"), b.screen())
end

print()
print("=== the limits hold ===")
do
  local b = bench.new({})
  local nf = require("kernel.notify")
  b.cmd("clear")
  nf.post({ message = "first one", from = "a" })
  nf.post({ message = "second one", from = "b" })
  idle(b, 30)
  test("one at a time", has(b.screen(), "first one") and not has(b.screen(), "second one"), b.screen())
  b.key("enter"); idle(b, 30)
  test("three quiet seconds after an answer", not has(b.screen(), "second one"), b.screen())
  idle(b, 60)
  test("then the next", has(b.screen(), "second one"), b.screen())
  nf.settle(2, 1); idle(b, 3)
  test("answered on another seat: the question goes away here", has(b.cmd("echo free"), "free"), b.screen())
end
do
  local b = bench.new({})
  local nf = require("kernel.notify")
  b.cmd("clear")
  b.type("passwd"); b.key("enter")        -- it asks for a password
  nf.post({ message = "mid question", from = "a" })
  idle(b)
  test("never in the middle of another question", not has(b.screen(), "mid question"), b.screen())
end
do
  local b = bench.new({})
  local nf = require("kernel.notify")
  b.K.isForeground = function() return false end
  nf.post({ message = "over the game", from = "a" })
  idle(b)
  test("never over a program that has the screen", not has(b.screen(), "over the game"), b.screen())
end

print()
print("=== ^C ===")
do
  local b = bench.new({})
  b.cmd("clear")
  b.type("rm everything")
  b.send("tos_interrupt")
  b.type("echo clean"); b.key("enter")
  local rows = b.screen()
  test("^C drops the line", has(rows, "\nclean") and not has(rows, "everythingecho"), rows)

  b = bench.new({ user = "root", put = { ["/home/root/chip.lua"] = "return 1" } })
  b.type("flash /home/root/chip.lua"); b.key("enter")
  test("(flash waits for a chip)", has(b.screen(), "No EEPROM detected"), b.screen())
  b.send("tos_interrupt")
  test("^C aborts flash's wait, as it says", has(b.screen(), "Aborted."), b.screen())
end

print()
print(string.format("Results: %d passed, %d failed", passed, failed))
if failed > 0 then print("*** TESTS FAILED ***"); os.exit(1)
else print("All tests passed."); return true end
