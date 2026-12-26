-- ╔══════════════════════════════════════════════════════════════╗
-- ║  Regression Test: a command runs what is installed NOW         ║
-- ║                                                                ║
-- ║  A package's entry is loaded once and kept, with the libraries ║
-- ║  it required. Nothing dropped it when the package changed: the ║
-- ║  comment on flushCommandCache said the lifecycle called it,    ║
-- ║  and nobody did. After `pkg upgrade draw` the command went on  ║
-- ║  running draw's old code until a reboot, and on the headless   ║
-- ║  machine a program kept shapes 1.0 after shapes went to 2.0.   ║
-- ║                                                                ║
-- ║  Real kernel.pkg and kernel.sandbox.                           ║
-- ╚══════════════════════════════════════════════════════════════╝
-- Run: lua usr/lib/tests/test_pkg_fresh_code.lua   (from TOS-Dev)

local passed, failed = 0, 0
local function test(name, expected, actual)
  if expected == actual then passed = passed + 1; print("  PASS: " .. name)
  else failed = failed + 1
    print("  FAIL: " .. name .. "  (expected " .. tostring(expected)
      .. ", got " .. tostring(actual) .. ")") end
end

local here = ((arg and arg[0]) or "usr/lib/tests/x"):gsub("[^/\\]*$", "")
local D = dofile(here .. "fixture_pkgdisk.lua")()
package.loaded["kernel.sandbox"] = nil
_G._TOS.fs = D.fs

local function lib(version)
  D.put("/usr/repo", { name = "shapes", version = version, kind = "lib" },
    { ["/usr/lib/shapes.lua"] = "return '" .. version .. "'" })
end
local function command(name, version, requires)
  local path = "/usr/modules/" .. name .. "/init.lua"
  D.put("/usr/repo", { name = name, version = version, kind = "command", requires = requires,
    commands = { [name] = path } }, { [path] =
      "local ok, shapes = pcall(require, 'shapes')\n"
      .. "return { commands = { " .. name .. " = function() return '" .. version
      .. " with ' .. (ok and shapes or 'no shapes') end } }" })
end
local function run(name)
  local fn, why = D.pkg.getCommand(name)
  return fn and fn() or ("no command: " .. tostring(why or D.pkg.commandFailure(name)))
end

print("=== a command runs what is installed now ===")
command("draw", "1.0.0")
assert(D.install("draw"))
test("the command runs", "1.0.0 with no shapes", run("draw"))

lib("1.0.0"); assert(D.install("shapes"))
test("a library installed since is there", "1.0.0 with 1.0.0", run("draw"))

command("draw", "2.0.0"); assert(D.upgrade("draw"))
test("after an upgrade it is the new version", "2.0.0 with 1.0.0", run("draw"))

lib("2.0.0"); assert(D.upgrade("shapes"))
test("after an upgrade of its library it uses the new one", "2.0.0 with 2.0.0", run("draw"))

assert(D.uninstall("draw"))
command("draw", "3.0.0"); assert(D.install("draw"))
test("removed and installed again, it is the one installed", "3.0.0 with 2.0.0", run("draw"))

assert(D.uninstall("shapes"))
test("and a library that has gone is gone", "3.0.0 with no shapes", run("draw"))

print()
print(string.format("Results: %d passed, %d failed", passed, failed))
if failed > 0 then print("*** TESTS FAILED ***"); os.exit(1)
else print("All tests passed."); return true end
