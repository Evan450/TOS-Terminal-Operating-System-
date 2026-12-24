-- ╔══════════════════════════════════════════════════════════════╗
-- ║  Regression Test: ls of one file, and find under /tos         ║
-- ║                                                                ║
-- ║  `ls keep.txt` said 0B for a 15 byte file: it looked for the   ║
-- ║  size of keep.txt/keep.txt. `ls a b` listed a and never spoke  ║
-- ║  of b. `find /tos -name *.lua`, the help's own example, found  ║
-- ║  one file of two hundred, because find never went into any     ║
-- ║  folder under /tos -- or under /tosomething.                   ║
-- ║                                                                ║
-- ║  Types at a real seat (fixture_shell.lua).                     ║
-- ╚══════════════════════════════════════════════════════════════╝
-- Run: lua usr/lib/tests/test_ls_find_named.lua   (from TOS-Dev)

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

print("=== ls ===")
do
  local b = bench.new({ put = { [HOME .. "keep.txt"] = "fifteen bytes..", [HOME .. ".hid"] = "abc",
    [HOME .. "docs/a.txt"] = "alpha", [HOME .. "more/b.txt"] = "beta" } })
  local out = b.cmd("ls keep.txt")
  test("one file with its size", has(out, "keep.txt") and has(out, " 15B"), out)
  test("...one item", has(out, "1 item") and not has(out, "items"), out)
  out = b.cmd("ls -l docs/a.txt")
  test("...by a longer name, in the long form", has(out, "a.txt") and has(out, " 5B"), out)
  out = b.cmd("ls .hid")
  test("...a hidden one, since it was asked for", has(out, ".hid") and has(out, " 3B"), out)
  out = b.cmd("ls docs more")
  test("two folders are both listed", has(out, "a.txt") and has(out, "b.txt"), out)
  test("...under their names", has(out, "docs:") and has(out, "more:"), out)
  out = b.cmd("ls docs nope")
  test("one that is not there does not hide the other", has(out, "a.txt") and has(out, "no such file: nope"), out)
end

print()
print("=== find ===")
do
  local b = bench.new({ user = "root", put = { ["/tos/kernel/one.lua"] = "x", ["/tos/shell/panels/two.lua"] = "x",
    ["/tosses/three.lua"] = "x" } })
  local out = b.cmd("find /tos -name *.lua")
  test("the help's example goes into the folders", has(out, "/tos/kernel/one.lua")
    and has(out, "/tos/shell/panels/two.lua"), out)
  out = b.cmd("find / -name *.lua")
  test("so does a search of everything", has(out, "/tos/kernel/one.lua") and has(out, "/tosses/three.lua"), out)
end

print()
print(string.format("Results: %d passed, %d failed", passed, failed))
if failed > 0 then print("*** TESTS FAILED ***"); os.exit(1)
else print("All tests passed."); return true end
