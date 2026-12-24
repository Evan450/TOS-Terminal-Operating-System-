-- ╔══════════════════════════════════════════════════════════════╗
-- ║  Regression Test: a backup does not replace another file      ║
-- ║                                                                ║
-- ║  `backup snapshot proj notes.txt` wrote the backup over your   ║
-- ║  notes without a word. An older backup is still replaced: that ║
-- ║  is what a nightly job on the same name does.                  ║
-- ║                                                                ║
-- ║  Typed at a real seat over the real kernel.backup.             ║
-- ╚══════════════════════════════════════════════════════════════╝
-- Run: lua usr/lib/tests/test_backup_over_file.lua   (from TOS-Dev)

local passed, failed = 0, 0
local function test(name, cond, detail)
  if cond then passed = passed + 1; print("  PASS: " .. name)
  else
    failed = failed + 1
    print("  FAIL: " .. name .. (detail ~= nil and ("  (" .. tostring(detail) .. ")") or ""))
  end
end
local function has(s, w) return tostring(s):gsub("%s+", " "):find(w, 1, true) ~= nil end

local here = ((arg and arg[0]) or ""):gsub("[^/\\]*$", "")
local bench = dofile(here .. "fixture_shell.lua")
local HOME = "/home/adam/"

print("=== backup snapshot onto a name that is taken ===")
local b = bench.new({ user = "adam",
  put = { [HOME .. "proj/a.txt"] = "alpha", [HOME .. "notes.txt"] = "my notes", [HOME .. "empty.txt"] = "" },
  before = function(B)
    _G._TOS.backup = require("kernel.backup")
    _G._TOS.backup.init({ securefs = B.securefs, fs = B.fs, crypto = require("kernel.crypto"), log = nil })
  end })
local out = b.cmd("backup snapshot proj notes.txt")
test("a file that is not a backup is kept", b.disk.data(HOME .. "notes.txt") == "my notes", out)
test("...and it says so", has(out, "notes.txt") and has(out, "not a backup"), out)
out = b.cmd("backup snapshot proj empty.txt")
test("an empty one too", b.disk.data(HOME .. "empty.txt") == "", out)
out = b.cmd("backup snapshot proj proj.bak")
test("a new name is written", has(out, "Snapshot OK"), out)
out = b.cmd("backup snapshot proj other new.bak")
test("a word too many is refused, not dropped", has(out, "Nothing was written")
  and not b.disk.exists(HOME .. "other"), out)
b.disk.put(HOME .. "proj/b.txt", "beta")
out = b.cmd("backup snapshot proj proj.bak")
test("an older backup is replaced", has(out, "Snapshot OK") and has(b.cmd("backup inspect proj.bak"), "2"), out)

print()
print(string.format("Results: %d passed, %d failed", passed, failed))
if failed > 0 then print("*** TESTS FAILED ***"); os.exit(1)
else print("All tests passed."); return true end
