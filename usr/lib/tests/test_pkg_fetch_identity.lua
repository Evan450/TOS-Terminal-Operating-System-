-- ╔══════════════════════════════════════════════════════════════╗
-- ║  Regression Test: a repo serves the package it was asked for   ║
-- ║                                                                ║
-- ║  A package is its name plus the key that signs it. The disk    ║
-- ║  paths check the name in the manifest against the folder's;    ║
-- ║  what came over the network was never checked. A repo could    ║
-- ║  answer `pkg fetch calc` with another package, signature and   ║
-- ║  all (a trusted publisher's old mail, say): that installed and ║
-- ║  the shell said calc had. `pkg upgrade calc` removed calc.     ║
-- ║                                                                ║
-- ║  Real kernel.pkg, kernel.pkgremote and kernel.pkgsign.         ║
-- ╚══════════════════════════════════════════════════════════════╝
-- Run: lua usr/lib/tests/test_pkg_fetch_identity.lua   (from TOS-Dev)

local passed, failed = 0, 0
local function test(name, expected, actual)
  if expected == actual then passed = passed + 1; print("  PASS: " .. name)
  else failed = failed + 1
    print("  FAIL: " .. name .. "  (expected " .. tostring(expected)
      .. ", got " .. tostring(actual) .. ")") end
end
local function has(name, text, part)
  local found = tostring(text):find(part, 1, true) ~= nil
  test(name, true, found)
  if not found then print("        in: " .. tostring(text)) end
end

local here = ((arg and arg[0]) or "usr/lib/tests/x"):gsub("[^/\\]*$", "")
local D = dofile(here .. "fixture_pkgdisk.lua")()
local URL, KEY = "https://repo.example", ("k"):rep(32)
local W = D.web({ { "main", URL } })
local function lib(name, version, requires)
  return { name = name, version = version, kind = "lib", requires = requires },
    { ["/usr/lib/" .. name .. ".lua"] = "return '" .. name .. " " .. version .. "'" }
end
local function serve(name, version, as, requires)
  local m, b = lib(name, version, requires)
  W.put(URL, m, b, KEY, as)
end
local function version(name) local m = D.pkg.info(name); return m and m.version end
local opts = function() return { session = D.root } end

print("=== a repo serves the package it was asked for ===")
serve("mail", "1.0.0", "calc")
local ok, err = D.pkg.installRemote("calc", opts())
test("another package under calc's name is refused", false, ok)
has("...saying what came", err, "main sent 'mail' when it was asked for 'calc'")
test("...and mail did not go in", nil, version("mail"))
test("...nor anything of it", "", D.find("mail"))

serve("sheet", "1.0.0", nil, { "calc" })
ok, err = D.pkg.installRemote("sheet", opts())
test("nor may it stand in for a dependency", false, ok)
test("...with nothing installed", "nil nil", tostring(version("sheet")) .. " " .. tostring(version("mail")))

serve("calc", "1.0.0")
assert(D.pkg.installRemote("calc", opts()))
serve("mail", "2.0.0", "calc")
ok, err = D.pkg.upgradeRemote("calc", opts())
test("an upgrade to another package is refused", false, ok)
has("...saying what came", err, "'mail'")
test("...and calc is still there", "1.0.0", version("calc"))
test("...and mail is not", nil, version("mail"))
serve("calc", "2.0.0")
ok, err = D.pkg.upgradeRemote("calc", opts())
test("the real one goes in", "2.0.0", ok and version("calc") or err)

print()
print(string.format("Results: %d passed, %d failed", passed, failed))
if failed > 0 then print("*** TESTS FAILED ***"); os.exit(1)
else print("All tests passed."); return true end
