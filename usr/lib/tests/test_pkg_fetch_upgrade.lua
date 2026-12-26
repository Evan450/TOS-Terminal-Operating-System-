-- ╔══════════════════════════════════════════════════════════════╗
-- ║  Test: `pkg fetch` upgrades a shared library, and undoes it    ║
-- ║                                                                ║
-- ║  test_pkg_shared_upgrade.lua, for packages that come over the  ║
-- ║  network. A fetch whose dependency was installed and too old   ║
-- ║  stopped and named the version. It takes the newer one from a  ║
-- ║  repo the admin added, asks, and puts everything back if a     ║
-- ║  later step fails; it used to leave what it had installed.     ║
-- ║  And the whole set is checked together before any of it goes   ║
-- ║  in: two packages wanting different versions of a third, a pin ║
-- ║  the installed copy does not meet, an installed package the    ║
-- ║  new one would break. None of those was looked at.             ║
-- ║                                                                ║
-- ║  Real kernel.pkg, kernel.pkgremote, kernel.pkgsign and `pkg`.  ║
-- ╚══════════════════════════════════════════════════════════════╝
-- Run: lua usr/lib/tests/test_pkg_fetch_upgrade.lua   (from TOS-Dev)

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
local machine = dofile(here .. "fixture_pkgdisk.lua")
local MAIN, NEXT, STRANGER = "https://main.example", "https://next.example", "https://stranger.example"
local A, B = ("a"):rep(32), ("b"):rep(32)

local function lib(name, version, requires, extra)
  local m = { name = name, version = version, kind = "lib", requires = requires }
  for k, v in pairs(extra or {}) do m[k] = v end
  return m, { ["/usr/lib/" .. name .. ".lua"] = "return '" .. name .. " " .. version .. "'" }
end
-- lib 1.0.0 (signed by A) installed and used by `old`; the repos to fetch from.
local function shared(oldNeeds, seed)
  local D = machine()
  D.put("/usr/repo", lib("lib", "1.0.0"))
  if seed ~= false then D.sign("/usr/repo", "lib", seed or A) end
  D.put("/usr/repo", lib("old", "1.0.0", { oldNeeds or "lib" }))
  assert(D.install("lib")); assert(D.install("old"))
  D.fs.remove("/usr/repo/lib"); D.fs.remove("/usr/repo/old")
  local W = D.web({ { "main", MAIN }, { "next", NEXT } })
  local function serve(url, name, version, requires, s, extra)
    local m, b = lib(name, version, requires, extra)
    W.put(url, m, b, s)
  end
  return D, W, serve
end
local function version(D, name) local m = D.pkg.info(name); return m and m.version end
local function fetch(D, name, o)
  o = o or { upgradeShared = true }
  o.session = D.root
  return D.pkg.installRemote(name, o)
end

print("-- the library it needs is installed and too old --")
do
  local D, W, serve = shared()
  serve(MAIN, "app", "1.0.0", { "lib >=2.0" }, A)
  serve(MAIN, "lib", "2.0.0", nil, A)
  local ok, err = fetch(D, "app", {})
  test("nobody agreed to an upgrade: refused", false, ok)
  has("...saying what it takes", err, "lib 1.0.0 -> 2.0.0")
  has("...and how to agree", err, "pkg fetch app --yes")
  test("...with nothing installed", "nil 1.0.0", tostring(version(D, "app")) .. " " .. version(D, "lib"))
  test("...and nothing left staged", "", D.find("/var/pkg/remote/"))
  local asked
  ok = fetch(D, "app", { upgradeShared = function(list)
    asked = list[1].name .. " " .. list[1].to .. ", used by " .. table.concat(list[1].usedBy, " ")
    return true
  end })
  test("whoever may answer is asked", "lib 2.0.0, used by old", asked)
  test("yes: app is in", "1.0.0", version(D, "app"))
  test("...and lib is 2.0.0", "2.0.0", version(D, "lib"))
end

print("-- the package itself is installed --")
do
  local D, W, serve = shared()
  serve(MAIN, "lib", "2.0.0", nil, A)
  W.asked = {}
  local ok, err = fetch(D, "lib")
  test("fetch does not upgrade it", false, ok)
  has("...it says what does", err, "`pkg upgrade lib`")
  test("...without downloading it", 0, #W.asked)
  test("...and it stays", "1.0.0", version(D, "lib"))
end

print("-- in the shell --")
do
  local D, W, serve = shared()
  serve(MAIN, "app", "1.0.0", { "lib >=2.0" }, A)
  serve(MAIN, "lib", "2.0.0", nil, A)
  local text
  D.answer = function(t) text = t; return false end
  local out = D.shell("fetch", "app")
  has("the question names the upgrade", text, "lib 1.0.0 -> 2.0.0, which old also uses")
  has("no: not installed", out, "lib stays at 1.0.0")
  D.answer = function() error("asked") end
  out = D.shell("fetch", "app", "--yes")
  has("--yes agrees", out, "Installed 'app' from repo 'main'")
  has("...and the answer says what was upgraded", out, "Upgraded: lib 1.0.0 -> 2.0.0")
end

do
  local D, W, serve = shared()
  D.pkg.uninstall("old", { session = D.root })
  serve(MAIN, "app", "1.0.0", { "lib >=2.0" }, A)
  serve(MAIN, "lib", "2.0.0", nil, A)
  local text
  D.answer = function(t) text = t; return true end
  local out = D.shell("fetch", "app")
  has("one nobody uses is asked about too", text, "  lib 1.0.0 -> 2.0.0\n")
  has("...and installed", out, "Installed 'app'")
end

print("-- the first repo has it, but not new enough --")
do
  local D, W, serve = shared()
  serve(MAIN, "app", "1.0.0", { "lib >=2.0" }, A)
  serve(MAIN, "lib", "1.0.0", nil, A)
  serve(NEXT, "lib", "2.0.0", nil, A)
  local ok, err = fetch(D, "app")
  test("the next one's copy is taken", "2.0.0", ok and version(D, "lib") or err)
end
do
  -- The same for one that is not installed at all.
  local D, W, serve = shared()
  serve(MAIN, "app", "1.0.0", { "extra >=2.0" }, A)
  serve(MAIN, "extra", "1.0.0", nil, A)
  serve(NEXT, "extra", "2.0.0", nil, A)
  local ok, err = fetch(D, "app")
  test("for a new dependency too", "2.0.0", ok and version(D, "extra") or err)
end

print("-- it has to suit whoever else uses it --")
do
  local D, W, serve = shared("lib <2.0")
  serve(MAIN, "app", "1.0.0", { "lib >=2.0" }, A)
  serve(MAIN, "lib", "2.0.0", nil, A)
  local ok, err = fetch(D, "app")
  test("refused", false, ok)
  has("...naming who it would break", err, "the installed old requires 'lib' <2.0")
  test("...lib stays", "1.0.0", version(D, "lib"))
end

print("-- and come from the same publisher --")
do
  local D, W, serve = shared()
  serve(MAIN, "app", "1.0.0", { "lib >=2.0" }, A)
  serve(MAIN, "lib", "2.0.0", nil, B)
  local ok, err = fetch(D, "app")
  test("somebody else's lib is refused", false, ok)
  has("...saying so", err, "signed by another key")
  test("...lib stays", "1.0.0", version(D, "lib"))
end

print("-- an upgrade only from a repo the admin added --")
do
  local D, W, serve = shared()
  serve(MAIN, "app", "1.0.0", { { name = "lib", version = ">=2.0", repos = { STRANGER } } }, A)
  serve(STRANGER, "lib", "2.0.0", nil, A)
  W.asked = {}
  local ok, err = fetch(D, "app")
  test("one a package points at does not count", false, ok)
  has("...the refusal has what to do", err, "pkg upgrade lib")
  local n = 0
  for _, u in ipairs(W.asked) do if u:find(STRANGER, 1, true) then n = n + 1 end end
  test("...and it was not asked", 0, n)
end

print("-- something later fails --")
do
  local D, W, serve = shared()
  serve(MAIN, "app", "1.0.0", { "extra", "lib >=2.0" }, A)
  serve(MAIN, "extra", "1.0.0", nil, A)
  serve(MAIN, "lib", "2.0.0", nil, A)
  W.served[MAIN .. "/app/usr/lib/app.lua"] = "damaged on the way"
  local ok, err = fetch(D, "app")
  test("refused", false, ok)
  has("...for that", err, "hash mismatch on /usr/lib/app.lua")
  test("lib is back at 1.0.0", "1.0.0", version(D, "lib"))
  test("...its file too", "return 'lib 1.0.0'", D.files["/usr/lib/lib.lua"])
  test("and what had been installed for it is gone", nil, version(D, "extra"))
end

print("-- the set is checked together, before any of it goes in --")
do
  local D, W, serve = shared()
  serve(MAIN, "app", "1.0.0", { "extra", "helper" }, A)
  serve(MAIN, "extra", "2.0.0", nil, A)
  serve(MAIN, "helper", "1.0.0", { "extra <2.0" }, A)
  local ok, err = fetch(D, "app")
  test("two that want different versions of a third are refused", false, ok)
  has("...saying who wants what", err, "helper requires 'extra' <2.0")
  test("...with nothing installed", "nil nil nil", tostring(version(D, "app")) .. " "
    .. tostring(version(D, "extra")) .. " " .. tostring(version(D, "helper")))
end
do
  local D, W, serve = shared(nil, false)               -- the installed lib is unsigned
  D.put("/usr/repo", lib("probe", "1.0.0"))
  local keyB = D.sign("/usr/repo", "probe", B)
  serve(MAIN, "app", "1.0.0", { { name = "lib", key = keyB } }, A)
  local ok, err = fetch(D, "app")
  test("an installed library that is not its pinned publisher's is refused", false, ok)
  has("...saying so", err, "app requires 'lib' signed by")
end
do
  local D, W, serve = shared()
  D.put("/usr/repo", lib("mail", "1.0.0", { { name = "crypt", version = "^3.0", optional = true } }))
  assert(D.install("mail"))
  serve(MAIN, "crypt", "2.0.0", nil, A)
  local ok, err = fetch(D, "crypt")
  test("one an installed package could not use is refused", false, ok)
  has("...naming it", err, "the installed mail requires 'crypt' ^3.0")
end

print()
print(string.format("Results: %d passed, %d failed", passed, failed))
if failed > 0 then print("*** TESTS FAILED ***"); os.exit(1)
else print("All tests passed."); return true end
