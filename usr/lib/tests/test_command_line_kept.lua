-- ╔══════════════════════════════════════════════════════════════╗
-- ║  Regression Test: a command inside a command keeps its quotes  ║
-- ║                                                                ║
-- ║  `sudo rm "my file"` put the words back together with spaces   ║
-- ║  and split them again, so on the headless machine it trashed   ║
-- ║  two other files, called my and file. `watch` did the same     ║
-- ║  with the command it repeats, and `profile startup add` with   ║
-- ║  the command it keeps for the next login. The line is passed   ║
-- ║  on as it was typed now.                                       ║
-- ║                                                                ║
-- ║  That line was then cut at the first spaces, quotes or no:     ║
-- ║  `menu add "Disk use" df /home` kept `use" df /home`, and the  ║
-- ║  --system that `menu` takes for itself stayed in the command.  ║
-- ║                                                                ║
-- ║  Types at a real seat (fixture_shell.lua).                     ║
-- ╚══════════════════════════════════════════════════════════════╝
-- Run: lua usr/lib/tests/test_command_line_kept.lua   (from TOS-Dev)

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

print("=== sudo ===")
do
  local b = bench.new({ put = { [HOME .. "my file"] = "two words", [HOME .. "my"] = "MY", [HOME .. "file"] = "FILE",
      [HOME .. "it's"] = "quote" },
    before = function(B) assert(B.users.setElevation(B.users.sessionFor("root"), "elevpw12", 2)) end })
  local function sudo(line)
    b.type("clear"); b.key("enter")
    b.type("sudo " .. line); b.key("enter")
    b.type("elevpw12"); b.key("enter")
    return b.screen()
  end
  local out = sudo('cat "my file"')
  test("a quoted name reaches the command whole", has(out, "two words"), out)
  out = sudo('rm --hard "my file"')
  test("rm removes that file", b.disk.data(HOME .. "my file") == nil, out)
  test("...and not the two it falls apart into",
    b.disk.data(HOME .. "my") == "MY" and b.disk.data(HOME .. "file") == "FILE")
  out = sudo('cat "it\'s"')
  test("a name with a quote in it too", has(out, "quote"), out)
  b.disk.put(HOME .. "two w", "x")
  out = b.cmd('rm "two w"')
  test("the way back is written so it can be typed", has(out, "trash restore 'two w'"), out)
  out = sudo("cat my file")
  test("two plain names are still two", has(out, "MY") and has(out, "FILE"), out)
end

print()
print("=== an alias in front of it ===")
do
  local b = bench.new({ put = { [HOME .. "my file"] = "two words", [HOME .. "my"] = "MY" },
    before = function(B) assert(B.users.setElevation(B.users.sessionFor("root"), "elevpw12", 2)) end })
  b.cmd("alias please sudo")
  b.type("clear"); b.key("enter")
  b.type('please cat "my file"'); b.key("enter")
  b.type("elevpw12"); b.key("enter")
  test("the quotes survive an alias for sudo", has(b.screen(), "two words"), b.screen())
end

print()
print("=== watch ===")
do
  local b = bench.new({ put = { [HOME .. "my file"] = "two words", [HOME .. "my"] = "MY" } })
  local out = b.cmd('watch cat "my file"')
  test("watch runs the command as typed", has(out, "two words") and not has(out, "MY"), out)
  out = b.cmd('watch 2 cat "my file"')
  test("...after a number too", has(out, "two words"), out)
  out = b.cmd('watch "cat my"')
  test("a whole line in quotes is still a line", has(out, "MY"), out)
end

print()
print("=== a command that is kept for later ===")
do
  local b = bench.new({})
  b.cmd('profile startup add cat "my file"')
  b.cmd('profile startup add "cd /public"')
  local out = b.cmd("profile startup")
  test("a startup command is kept as typed", has(out, 'cat "my file"'), out)
  test("...and a whole line in quotes is that line", has(out, " cd /public"), out)
  out = b.cmd('alias notes cat "my file"')
  test("an alias that cannot hold the name says so", has(out, "cannot hold"), out)
  test("...and is not made", has(b.cmd("alias"), "no aliases"))
  out = b.cmd("alias ll ls -l")
  test("an ordinary alias still is", has(out, "ll -> ls -l"), out)
end

print()
print("=== a menu item ===")
do
  local b = bench.new({ user = "adam" })
  local function kept(line, path)
    local out = b.cmd(line)
    local list = load(b.disk.data(path or "/home/adam/.menu.cfg") or "return {}")()
    local e = list[#list] or {}
    return e.cmd, tostring(e.label) .. " -> " .. tostring(e.cmd) .. " / " .. out
  end
  local cmd, said = kept('menu add "Disk use" df /home')
  test("a label in quotes is not part of the command", cmd == "df /home", said)
  cmd, said = kept('menu add "Disk use" cat "my file" in System')
  test("...and the command keeps its own quotes", cmd == 'cat "my file"', said)
  cmd, said = kept("menu add Disk\\ use   df /home")
  test("...nor is a label with an escaped space", cmd == "df /home", said)
  cmd, said = kept("menu add Disk df /home --system", "/etc/menu.cfg")
  test("--system is for menu, not for the command", cmd == "df /home", said)
  cmd, said = kept('menu add Notes --system cat "my file"', "/etc/menu.cfg")
  test("...wherever it stands, and the quotes stay", cmd == "cat 'my file'", said)
end

print()
print(string.format("Results: %d passed, %d failed", passed, failed))
if failed > 0 then print("*** TESTS FAILED ***"); os.exit(1)
else print("All tests passed."); return true end
