-- ╔══════════════════════════════════════════════════════════════╗
-- ║  Regression Test: cd goes home, and back                      ║
-- ║                                                                ║
-- ║  The manual says `cd` alone goes home and `cd -` goes to the   ║
-- ║  folder before. `cd` alone printed where you were, `cd -` was  ║
-- ║  "Not a directory: -", and for root `~` meant /home/root,      ║
-- ║  which no machine has: `cat ~/notes` read nothing.             ║
-- ║                                                                ║
-- ║  Types at a real seat (fixture_shell.lua).                     ║
-- ╚══════════════════════════════════════════════════════════════╝
-- Run: lua usr/lib/tests/test_cd_home.lua   (from TOS-Dev)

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

for _, ui in ipairs({ "cli", "panels" }) do
  print("=== " .. ui .. " ===")
  local b = bench.new({ ui = ui, put = { ["/home/alice/docs"] = true, ["/public/x"] = true } })
  local function at() b.type("clear"); b.key("enter"); return b.cmd("pwd") end
  b.cmd("cd /public/x")
  test("cd goes there", has(at(), "/public/x"), at())
  b.cmd("cd")
  test("cd alone goes home", has(at(), "/home/alice") and not has(at(), "/public"), at())
  local out = b.cmd("cd -")
  test("cd - goes back", has(at(), "/public/x"), at())
  test("...and says where that is", has(out, "/public/x"), out)
  b.cmd("cd -")
  test("...and back again", has(at(), "/home/alice"), at())
  b.cmd("cd docs"); b.cmd("cd nowhere"); b.cmd("cd -")
  test("a cd that failed is not a folder before", has(at(), "/home/alice") and not has(at(), "docs"), at())
  if ui == "panels" then
    test("the file list moves with it", b.S.browser.path == "/home/alice", b.S.browser.path)
  end
end

print("=== root ===")
do
  local b = bench.new({ user = "root", put = { ["/root/notes"] = "ROOT NOTES", ["/public/x"] = true } })
  test("~ is root's own home", has(b.cmd("cat ~/notes"), "ROOT NOTES"), b.cmd("cat ~/notes"))
  b.cmd("cd /public/x"); b.cmd("cd")
  test("and so is cd", has(b.cmd("pwd"), "/root"), b.cmd("pwd"))
end

print("=== the first cd - ===")
do
  local b = bench.new({})
  test("with nowhere to go back to, it says so", has(b.cmd("cd -"), "No folder"), b.cmd("cd -"))
end

print()
print(string.format("Results: %d passed, %d failed", passed, failed))
if failed > 0 then print("*** TESTS FAILED ***"); os.exit(1)
else print("All tests passed."); return true end
