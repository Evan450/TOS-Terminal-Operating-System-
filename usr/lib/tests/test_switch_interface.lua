-- ╔══════════════════════════════════════════════════════════════╗
-- ║  Regression Test: switching between the two interfaces        ║
-- ║                                                                ║
-- ║  `cd work`, `tui`, and the full interface was in your home     ║
-- ║  folder (root's: in /), and the same on the way back: the next ║
-- ║  `rm` ran somewhere else than you had just been. And `bg` at   ║
-- ║  the command line, which has no tabs, started the script and   ║
-- ║  then ended in a Lua error, with its output nowhere.           ║
-- ║                                                                ║
-- ║  Typed at a real seat, through the real launcher.              ║
-- ╚══════════════════════════════════════════════════════════════╝
-- Run: lua usr/lib/tests/test_switch_interface.lua   (from TOS-Dev)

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
local put = { ["/home/adam/work/here.txt"] = "the work folder", ["/home/adam/play/there.txt"] = "the play folder",
  ["/home/adam/a.lua"] = "print('hi')" }

print("=== the folder you are in ===")
do
  local b = bench.new({ user = "adam", put = put })
  b.type("cd work"); b.key("enter"); b.type("tui"); b.key("enter"); b.send()
  b.type("cat here.txt"); b.key("enter")
  test("is the same in the full interface", has(b.screen(), "the work folder"), b.screen())
  b.type("cd ../play"); b.key("enter"); b.type("cli"); b.key("enter"); b.send()
  b.type("cat there.txt"); b.key("enter")
  test("...and back at the command line", has(b.screen(), "the play folder"), b.screen())
  b.type("cd ~"); b.key("enter"); b.type("rm -r play"); b.key("enter"); b.type("tui"); b.key("enter"); b.send()
  b.type("cat a.lua"); b.key("enter")
  test("home is home again after cd ~", has(b.screen(), "print('hi')"), b.screen())
end

print()
print("=== bg at the command line ===")
do
  local b = bench.new({ user = "adam", put = put })
  local out = b.cmd("bg a.lua")
  test("says that it needs the full interface", has(out, "tui"), out)
  test("no Lua error", not has(out, ".lua:"), out)
  test("nothing was started", #(b.spawned or {}) == 0)
end

print()
print(string.format("Results: %d passed, %d failed", passed, failed))
if failed > 0 then print("*** TESTS FAILED ***"); os.exit(1)
else print("All tests passed."); return true end
