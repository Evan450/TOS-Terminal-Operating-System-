-- ╔══════════════════════════════════════════════════════════════╗
-- ║  Regression Test: `export PATH=` says what it does not do     ║
-- ║                                                                ║
-- ║  The shell looks for a program in /bin, /usr/bin and           ║
-- ║  /tos/shell. That is on purpose: running a file from anywhere  ║
-- ║  else is `run`, which needs ADMIN. But `export PATH=/opt` was  ║
-- ║  taken without a word and the program stayed "unknown", and    ║
-- ║  the manual said safe PATH entries count.                      ║
-- ║                                                                ║
-- ║  Typed at a real seat (fixture_shell.lua).                     ║
-- ╚══════════════════════════════════════════════════════════════╝
-- Run: lua usr/lib/tests/test_export_path.lua   (from TOS-Dev)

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
local put = { ["/opt/hi.lua"] = 'print("hi from opt")', ["/usr/bin/hey.lua"] = 'print("hey")' }

print("=== export PATH ===")
do
  local b = bench.new({ put = put })
  local out = b.cmd("export PATH=/opt:/usr/bin")
  test("it is set, for programs that read it", has(b.cmd("env PATH"), "PATH=/opt:/usr/bin"), out)
  test("it says the shell does not look there", has(out, "/opt") and has(out, "only in /bin, /usr/bin"), out)
  test("...and it does not", has(b.cmd("hi"), "Unknown command"), b.screen())
  test("a program in /usr/bin runs as before", has(b.cmd("hey"), "hey"), b.screen())
  test("no word about it when every entry is one the shell looks in",
    not has(b.cmd("export PATH=/usr/bin:/bin"), "only in"), b.screen())
  test("nor for another variable", not has(b.cmd("export COLOR=red"), "only in"), b.screen())
  test("a USER is not sent to a command they cannot use", not has(out, "'run "), out)
end
do
  local b = bench.new({ user = "adam", put = put })
  test("an admin is told how to run it", has(b.cmd("set PATH /opt"), "/opt/NAME.lua'"), b.screen())
end

print()
print(string.format("Results: %d passed, %d failed", passed, failed))
if failed > 0 then print("*** TESTS FAILED ***"); os.exit(1)
else print("All tests passed."); return true end
