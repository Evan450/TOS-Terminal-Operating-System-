-- ╔══════════════════════════════════════════════════════════════╗
-- ║  Regression Test: pkg says it is out of memory                 ║
-- ║                                                                ║
-- ║  What installs and upgrades loads the first time it is asked   ║
-- ║  for, and on a 2 MB machine that has done some work it may not ║
-- ║  fit. The answer then was "false, why" from calls that give a  ║
-- ║  list, so the command said "attempt to index a boolean value", ║
-- ║  or "Nothing to install" with a disk full of packages in the   ║
-- ║  drive, and `pkg info` left out what runs outside the sandbox. ║
-- ║                                                                ║
-- ║  Types at a real seat (fixture_shell.lua).                     ║
-- ╚══════════════════════════════════════════════════════════════╝
-- Run: lua usr/lib/tests/test_pkg_low_memory.lua   (from TOS-Dev)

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

local full = true
package.preload["kernel.pkgops"] = function()
  if full then error("Out of memory loading 'kernel.pkgops' (/tos/kernel/pkgops.lua): not enough memory", 0) end
  return dofile("tos/kernel/pkgops.lua")
end

local function files(root, version)
  return {
    [root .. "/package.lua"] = string.format('return { name = "tool", version = %q, kind = "command", '
      .. 'files = { "/usr/lib/tool.lua" }, commands = { tool = "/usr/lib/tool.lua" } }', version),
    [root .. "/usr/lib/tool.lua"] = "return { commands = { tool = function() end } }",
  }
end
local put = { ["/usr/lib/tool.lua"] = "return { commands = { tool = function() end } }" }
for k, v in pairs(files("/var/pkg/installed/tool", "1.0")) do
  if k:find("/package.lua", 1, true) then put[k] = v end
end
for k, v in pairs(files("/usr/repo/tool", "2.0")) do put[k] = v end

local b = bench.new({ user = "root", ui = "cli", put = put, before = function(B)
  assert(require("kernel.pkg").init({ fs = B.fs, users = require("kernel.users") }))
end })

print("=== pkg on a machine too full to load what installs ===")
for _, line in ipairs({ "pkg upgrade --all --yes", "pkg upgrade tool", "pkg outdated", "pkg search",
    "pkg install --all --yes", "pkg install --all --dry-run", "pkg trust", "pkg repo", "pkg info tool" }) do
  local out = b.cmd(line)
  test(line .. " says there is not enough memory", out:find("not enough memory", 1, true) ~= nil
    and not out:find("a boolean value", 1, true) and not out:find("No packages", 1, true)
    and not out:find("allowed", 1, true), out)
end

full = false
package.loaded["kernel.pkgops"] = nil
local out = b.cmd("pkg upgrade --all --yes --allow-unsigned --allow-unverified")
test("with room again, the same command works", out:find("1 upgraded, 0 failed", 1, true) ~= nil, out)

print()
print(string.format("Results: %d passed, %d failed", passed, failed))
if failed > 0 then print("*** TESTS FAILED ***"); os.exit(1)
else print("All tests passed."); return true end
