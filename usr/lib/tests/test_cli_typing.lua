-- ╔══════════════════════════════════════════════════════════════╗
-- ║  Regression Test: typing at the command line                  ║
-- ║                                                                ║
-- ║  Four things the full interface's prompt did and the command   ║
-- ║  line's did not. Tab looked in / whatever folder you were in;  ║
-- ║  a paste was ignored; a line longer than 256 characters lost   ║
-- ║  the rest without a word (a long `echo ... > file` wrote half  ║
-- ║  of it, into the wrong name); and moving left in a line wider  ║
-- ║  than the screen took the cursor out of sight. In both, a name ║
-- ║  with a space in it was completed as two words.                ║
-- ║                                                                ║
-- ║  Types at a real seat (fixture_shell.lua).                     ║
-- ╚══════════════════════════════════════════════════════════════╝
-- Run: lua usr/lib/tests/test_cli_typing.lua   (from TOS-Dev)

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
local HOME = "/home/alice/"
local files = { [HOME .. "shopping.txt"] = "bread", [HOME .. "my file.txt"] = "two words",
  [HOME .. "docs/plan.txt"] = "the plan", [HOME .. "it's.txt"] = "quote",
  [HOME .. "pair-a.txt"] = "A", [HOME .. "pair-b.txt"] = "B" }
local function put() local t = {}; for k, v in pairs(files) do t[k] = v end; return t end

for _, ui in ipairs({ "cli", "panels" }) do
  print("=== Tab: " .. ui .. " ===")
  local b = bench.new({ ui = ui, put = put() })
  local function tabbed(typed, more)
    b.type("clear"); b.key("enter")
    b.type(typed); b.key("tab"); b.type(more or ""); b.key("enter")
    return b.screen()
  end
  test("a file in this folder", has(tabbed("cat shop"), "bread"), b.screen())
  test("a folder, then a file in it", (function()
    b.type("clear"); b.key("enter")
    b.type("cat do"); b.key("tab"); b.type("pl"); b.key("tab"); b.key("enter")
    return has(b.screen(), "the plan")
  end)(), b.screen())
  test("a file under ~", has(tabbed("cat ~/shop"), "bread"), b.screen())
  test("a name with a space", has(tabbed("cat my"), "two words"), b.screen())
  test("...when the quote is typed too", has(tabbed('cat "my'), "two words"), b.screen())
  test("a name with a quote in it", has(tabbed("cat it"), "quote"), b.screen())
  b.type("clear"); b.key("enter"); b.type("cat pair"); b.key("tab")
  test("several are listed", has(b.screen(), "pair-a.txt") and has(b.screen(), "pair-b.txt"), b.screen())
  b.type("a"); b.key("tab"); b.key("enter")
  test("...and the line is still there to finish", has(b.screen(), "A"), b.screen())
end

print()
print("=== a paste ===")
do
  local b = bench.new({ put = put() })
  b.type("clear"); b.key("enter")
  b.type("cat "); b.paste("shopping.txt"); b.key("enter")
  test("goes where the cursor is", has(b.screen(), "bread"), b.screen())
  b.type("clear"); b.key("enter")
  b.type("echo  end"); for _ = 1, 4 do b.key("left") end
  b.paste("one\ntwo\r\nthree"); b.key("enter")
  test("lines are joined with spaces, as in the full interface", has(b.screen(), "one two three end"), b.screen())
end

print()
print("=== a long line ===")
do
  local b = bench.new({ put = put() })
  local long = ("abcdefghi "):rep(60)
  b.cmd("echo " .. long .. "> long.txt")
  local got = b.disk.data(HOME .. "long.txt")
  test("600 characters are 600 characters", got and #got >= 599, got and #got)
  b.type("clear"); b.key("enter")
  b.type("echo START" .. ("x"):rep(120)); b.key("home")
  test("the start can be seen again", has(b.screen(), "echo START"), b.screen())
  b.key("end")
  test("...and the end", not has(b.screen(), "echo START"), b.screen())
end

print()
print("=== a password that is pasted ===")
do
  local b = bench.new({ user = "alice" })
  b.type("passwd"); b.key("enter"); b.type("alicepw1"); b.key("enter")
  for _ = 1, 2 do b.paste("Secret99x\n"); b.key("enter") end
  test("passwd takes it", tostring(b.screen()):find("Password changed", 1, true) ~= nil, b.screen())
  -- The line break it was copied with became a space on the end, which no
  -- one could see, and the login screen leaves the break out.
  test("...as it reads, so that it can be typed at the login",
    b.users.login("alice", "Secret99x") ~= nil and b.users.login("alice", "Secret99x ") == nil)
end

print()
print(string.format("Results: %d passed, %d failed", passed, failed))
if failed > 0 then print("*** TESTS FAILED ***"); os.exit(1)
else print("All tests passed."); return true end
