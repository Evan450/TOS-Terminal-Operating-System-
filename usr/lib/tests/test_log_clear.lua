-- ╔══════════════════════════════════════════════════════════════╗
-- ║  Regression Test: log clear                                   ║
-- ║                                                                ║
-- ║  The manual and the usage line both offer `log clear`. It      ║
-- ║  wrote "ring cleared on operator request" into the log and     ║
-- ║  cleared nothing.                                              ║
-- ║                                                                ║
-- ║  The real kernel.log, at a real seat (fixture_shell.lua).      ║
-- ╚══════════════════════════════════════════════════════════════╝
-- Run: lua usr/lib/tests/test_log_clear.lua   (from TOS-Dev)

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
local PATH = "/var/log/kernel.log"

for _, who in ipairs({ "adam", "root" }) do
  print("=== " .. who .. " ===")
  local logMod
  local b = bench.new({ user = who, put = { [PATH .. ".1"] = "OLDEST" }, before = function(B)
    logMod = require("kernel.log")
    logMod.attachFile(B.fs, PATH)
    B.K.getLog = function() return logMod end
  end })
  logMod.warn("disk", "something from before")
  test("(the log has a line in it)", has(b.cmd("log"), "something from before"))
  local out = b.cmd("log clear")
  local after = b.cmd("log")
  test("log no longer shows it", not has(after, "something from before"), after)
  test("...and says who cleared it", has(after, "cleared by " .. who), after)
  test("the old lines are kept in .1", has(b.disk.data(PATH .. ".1"), "something from before"), b.disk.data(PATH .. ".1"))
  test("...and it says where", has(out, "kernel.log.1"), out)
  logMod.warn("disk", "something from after")
  test("the log goes on", has(b.cmd("log"), "something from after"))
end

print("=== who may ===")
do
  local b = bench.new({ user = "alice", put = { [PATH] = "KEEP" } })
  b.cmd("log clear")
  test("not a USER", b.disk.data(PATH) == "KEEP")
end

print()
print(string.format("Results: %d passed, %d failed", passed, failed))
if failed > 0 then print("*** TESTS FAILED ***"); os.exit(1)
else print("All tests passed."); return true end
