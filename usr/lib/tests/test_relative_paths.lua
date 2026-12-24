-- ╔══════════════════════════════════════════════════════════════╗
-- ║  Regression Test: a short name means "here"                    ║
-- ║                                                                ║
-- ║  In /home/alice, `trash restore keep.txt back.txt` put the     ║
-- ║  file at /back.txt, and `backup snapshot proj proj.bak` looked ║
-- ║  for /proj and wrote /proj.bak: a name with no / in front went ║
-- ║  to those modules as it was typed, and they start at the top   ║
-- ║  of the disk. `pkg install ./mine` and `pkg verify-sig mine`   ║
-- ║  did the same.                                                 ║
-- ║                                                                ║
-- ║  Types at a real seat (fixture_shell.lua).                     ║
-- ╚══════════════════════════════════════════════════════════════╝
-- Run: lua usr/lib/tests/test_relative_paths.lua   (from TOS-Dev)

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

print("=== trash restore ===")
do
  local HOME = "/home/adam/"
  local b = bench.new({ user = "adam", put = { [HOME .. "keep.txt"] = "KEEP", [HOME .. "keep2.txt"] = "TWO",
    [HOME .. "docs"] = true } })
  b.cmd("rm keep.txt")
  local out = b.cmd("trash restore keep.txt back.txt")
  test("a short name is put back here", b.disk.data(HOME .. "back.txt") == "KEEP", out)
  test("...and not at the top of the disk", b.disk.data("/back.txt") == nil)
  b.cmd("rm keep2.txt")
  out = b.cmd("trash restore keep2.txt docs")
  test("a folder is put back into", b.disk.data(HOME .. "docs/keep2.txt") == "TWO", out)
end

print()
print("=== backup ===")
do
  local HOME = "/home/adam/"
  local b = bench.new({ user = "adam",
    put = { [HOME .. "proj"] = true, [HOME .. "proj/a.txt"] = "alpha", ["/proj"] = true, ["/proj/no.txt"] = "wrong one" },
    before = function(B)
      _G._TOS.backup = require("kernel.backup")
      _G._TOS.backup.init({ securefs = B.securefs, fs = B.fs, crypto = require("kernel.crypto"), log = nil })
    end })
  local out = b.cmd("backup snapshot proj proj.bak")
  test("a snapshot of a folder here", b.disk.exists(HOME .. "proj.bak"), out)
  test("...is written here", not b.disk.exists("/proj.bak"))
  out = b.cmd("backup inspect proj.bak")
  test("inspect finds it", has(out, "entries"), out)
  out = b.cmd("backup restore proj.bak again")
  test("restore puts it here", b.disk.data(HOME .. "again/a.txt") == "alpha", out)
  test("...and not at the top", not b.disk.exists("/again"))
end

print()
print("=== pkg ===")
do
  local HOME = "/home/adam/"
  local seen = {}
  local b = bench.new({ user = "adam", put = { [HOME .. "mine"] = true } })
  local pkg = require("kernel.pkg")
  local realCheck, realInstall = pkg.checkSignature, pkg.install
  pkg.checkSignature = function(dir) seen.check = dir; return nil, "stop here" end
  pkg.install = function(dir) seen.install = dir; return false, "stop here" end
  b.cmd("pkg verify-sig mine")
  b.cmd("pkg install ./mine")
  pkg.checkSignature, pkg.install = realCheck, realInstall
  test("verify-sig looks here", seen.check == HOME .. "mine", seen.check)
  test("install takes a folder here", seen.install == HOME .. "mine", seen.install)
end

print()
print(string.format("Results: %d passed, %d failed", passed, failed))
if failed > 0 then print("*** TESTS FAILED ***"); os.exit(1)
else print("All tests passed."); return true end
