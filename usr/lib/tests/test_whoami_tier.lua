-- ╔══════════════════════════════════════════════════════════════╗
-- ║  Regression Test: whoami prints the tier too                  ║
-- ║                                                                ║
-- ║  The manual says "the current user and tier"; it printed the   ║
-- ║  name alone, and no other everyday command says what tier you  ║
-- ║  have. Typed at a real seat (fixture_shell.lua).               ║
-- ╚══════════════════════════════════════════════════════════════╝
-- Run: lua usr/lib/tests/test_whoami_tier.lua   (from TOS-Dev)

local passed, failed = 0, 0
local function test(name, cond, detail)
  if cond then passed = passed + 1; print("  PASS: " .. name)
  else
    failed = failed + 1
    print("  FAIL: " .. name .. (detail ~= nil and ("  (" .. tostring(detail) .. ")") or ""))
  end
end

local here = ((arg and arg[0]) or ""):gsub("[^/\\]*$", "")
local bench = dofile(here .. "fixture_shell.lua")

print("=== whoami ===")
for _, c in ipairs({ { "alice", "alice (USER)" }, { "adam", "adam (ADMIN)" }, { "root", "root (ROOT)" } }) do
  local out = bench.new({ user = c[1] }).cmd("whoami")
  test(c[2], out:find(c[2], 1, true) ~= nil, out)
end

print()
print(string.format("Results: %d passed, %d failed", passed, failed))
if failed > 0 then print("*** TESTS FAILED ***"); os.exit(1)
else print("All tests passed."); return true end
