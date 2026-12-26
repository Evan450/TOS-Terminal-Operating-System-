-- ╔══════════════════════════════════════════════════════════════╗
-- ║  Regression Test: Ctrl+C stops the line, not just the program  ║
-- ║                                                                ║
-- ║  A program Ctrl+C stops ends with a dim "^C" and leaves the    ║
-- ║  session alone. The rest of the line went on as if it had      ║
-- ║  finished: `backup && rm notes.txt` removed notes.txt after    ║
-- ║  the backup was stopped half way, and `report > list.txt`      ║
-- ║  wrote the half and the "^C" over the list that was there.     ║
-- ║  In other shells Ctrl+C stops the line. Both interfaces, the   ║
-- ║  real commands, a program on the path and one given to `run`.  ║
-- ╚══════════════════════════════════════════════════════════════╝
-- Run: lua usr/lib/tests/test_interrupt_chain.lua   (from TOS-Dev)

local passed, failed = 0, 0
local function test(name, cond, detail)
  if cond then passed = passed + 1; print("  PASS: " .. name)
  else
    failed = failed + 1
    print("  FAIL: " .. name .. (detail ~= nil and ("  (" .. tostring(detail) .. ")") or ""))
  end
end

local HERE = (arg and arg[0] or ""):match("^(.*)[/\\][^/\\]+$") or "usr/lib/tests"
local fixture = dofile(HERE .. "/fixture_shell.lua")

-- What kernel.process raises in a program at the second Ctrl+C.
local STOPPED = "print('half') error('interrupted', 0)\n"

for _, ui in ipairs({ "cli", "panels" }) do
  local b = fixture.new({ ui = ui, user = "adam", put = {
    ["/home/adam/stop.lua"] = STOPPED,
    ["/usr/bin/stopper.lua"] = STOPPED,
    ["/home/adam/keep.txt"] = "old text\n",
    ["/home/adam/list.txt"] = "old list\n",
    ["/home/adam/more.txt"] = "old more\n",
  } })
  local data = b.disk.data
  local function at(what) return ui .. ": " .. what end

  b.cmd("run stop.lua && rm keep.txt")
  test(at("`run` stopped by Ctrl+C: && does not go on"), data("/home/adam/keep.txt") == "old text\n")
  b.cmd("stopper && rm keep.txt")
  test(at("a program stopped by Ctrl+C: && does not go on"), data("/home/adam/keep.txt") == "old text\n")
  b.cmd("stopper || touch other.txt")
  test(at("...nor does ||: the whole line stops"), data("/home/adam/other.txt") == nil)
  b.cmd("stopper && echo x || touch other.txt")
  test(at("...wherever it is in the line"), data("/home/adam/other.txt") == nil)

  local said = b.cmd("stopper > list.txt")
  test(at("a redirect leaves the file as it was"), data("/home/adam/list.txt") == "old list\n",
    data("/home/adam/list.txt"))
  test(at("...says so"), said:find("Nothing was written to list.txt", 1, true) ~= nil, said)
  test(at("...and shows what the program had printed"), said:find("half", 1, true) and said:find("^C", 1, true), said)
  b.cmd("stopper >> more.txt")
  test(at(">> as well"), data("/home/adam/more.txt") == "old more\n", data("/home/adam/more.txt"))
  b.cmd("stopper | grep half > list.txt")
  test(at("a pipe stops at the program that was stopped"), data("/home/adam/list.txt") == "old list\n",
    data("/home/adam/list.txt"))

  -- The next line starts clean.
  b.cmd("echo one > new.txt && echo two >> new.txt")
  test(at("the next line runs whole"), data("/home/adam/new.txt") == "one\ntwo\n", data("/home/adam/new.txt"))
  b.cmd("cat nothere || touch other.txt")
  test(at("a command that failed still goes to ||"), data("/home/adam/other.txt") ~= nil)
end

print(string.format("\n  Results: %d passed, %d failed\n", passed, failed))
if failed > 0 then print("*** TESTS FAILED ***"); os.exit(1) end
print("All tests passed.")
