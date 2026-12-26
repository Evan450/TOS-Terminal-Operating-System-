-- ╔══════════════════════════════════════════════════════════════╗
-- ║  Regression Test: what a key says is seen over old output      ║
-- ║                                                                ║
-- ║  In the panels a command's result of two or more lines stays   ║
-- ║  above the prompt, and the one-line message a key leaves was   ║
-- ║  not drawn while it did. After `ls`, F5 marked a file and said ║
-- ║  nothing, F8's "Moved to trash" was not to be seen, nor why F7 ║
-- ║  could not make a folder. A disk's "inserted" line had been    ║
-- ║  cured of this by itself (test_disk_announce.lua).             ║
-- ╚══════════════════════════════════════════════════════════════╝
-- Run: lua usr/lib/tests/test_message_over_output.lua   (from TOS-Dev)

local passed, failed = 0, 0
local function test(name, cond, detail)
  if cond then passed = passed + 1; print("  PASS: " .. name)
  else
    failed = failed + 1
    print("  FAIL: " .. name .. (detail ~= nil and ("\n" .. tostring(detail)) or ""))
  end
end

local here = ((arg and arg[0]) or ""):gsub("[^/\\]*$", "")
local bench = dofile(here .. "fixture_shell.lua")

--- The files view with a file selected and a command's lines on the screen.
local function seat()
  local b = bench.new({ ui = "panels", user = "alice", put = {
    ["/home/alice/aa.txt"] = "one\n", ["/home/alice/bb.txt"] = "two\n" } })
  function b.has(w) return b.screen():find(w, 1, true) ~= nil end
  b.key("f2"); b.key("down")
  b.type("nosuchcommand"); b.key("enter")
  assert(b.has("Type 'help' for available"), "the command's lines are up: " .. b.screen())
  return b
end

local b = seat()
b.key("f5")
test("F5 says what it marked", b.has("Marked: aa.txt"), b.screen())
test("...and the old lines are gone, all of them", not b.has("Type 'help' for available"), b.screen())
test("...and the list they covered is back", b.has("bb.txt"), b.screen())

b = seat()
b.key("f7"); b.type("aa.txt"); b.key("enter")
test("F7 says why it made no folder", b.has("Could not create aa.txt"), b.screen())

b = seat()
b.key("f6"); b.type("cc.txt"); b.key("enter")
test("F6 says where the file went", b.has("cc.txt") and b.disk.data("/home/alice/cc.txt") == "one\n"
  and not b.has("Type 'help' for available"), b.screen())

b = seat()
b.type("x"); b.key("left")
test("typing leaves a result where it is", b.has("Type 'help' for available"), b.screen())

print("=== the View menu answers too: the entry says why it cannot be used ===")
--- Open menu `n` and pick its `item`th entry.
local function pick(b2, n, item)
  b2.send("key_down", "kb", 0, 67, "player")
  for _ = 2, n do b2.key("right") end
  b2.key("enter")
  for _ = 2, item do b2.key("down") end
  b2.key("enter")
end
for i, name in ipairs({ "View File", "Edit File" }) do
  b = seat(); b.key("up")
  pick(b, 2, i)
  test(name .. " with nothing selected", b.has("Not now: no file is selected"), b.screen())
  b = seat()
  b.type("mkdir aaa"); b.key("enter"); b.key("up"); b.key("down")
  b.S.browser.sel = 2
  pick(b, 2, i)
  test(name .. " on a folder", b.has("Not now: it is a folder"), b.screen())
  b = seat()
  pick(b, 2, i)
  test(name .. " on a file opens it", #b.S.tabs == 2 and b.has("one"), b.screen())
end
-- F3 stops at the memory floor and says so; the menu's copy took it all.
b = seat()
b.disk.put("/home/alice/aa.txt", ("line\n"):rep(4000))
local real = require("computer").freeMemory
require("computer").freeMemory = function() return 40 * 1024 end
pick(b, 2, 1)
require("computer").freeMemory = real
test("View File minds the memory, as F3 does", #b.S.tabs < 2 or #b.S.tabs[2].content < 4000,
  b.S.tabs[2] and #b.S.tabs[2].content)

print("")
print(string.format("Results: %d passed, %d failed", passed, failed))
if failed > 0 then print("*** TESTS FAILED ***"); os.exit(1) end
print("All tests passed.")
