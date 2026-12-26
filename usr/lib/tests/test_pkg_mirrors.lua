-- ╔══════════════════════════════════════════════════════════════╗
-- ║  Test: several repos carry the same package, and one is old    ║
-- ║                                                                ║
-- ║  A signature cannot say that a copy is the newest: a mirror    ║
-- ║  that serves last year's signed version looks as good as the   ║
-- ║  publisher. Nothing compared them. `pkg outdated` offered the  ║
-- ║  newer copy it had seen in the second repo, and `pkg upgrade`  ║
-- ║  fetched from the first and said "is already at".              ║
-- ║  (Federated repos slice 3, freshness.)                         ║
-- ║                                                                ║
-- ║  Only what the indexes say is used, and only indexes that were ║
-- ║  read anyway. What an index says is a claim: a repo that lies  ║
-- ║  must not win, nor keep the honest one from being used.        ║
-- ╚══════════════════════════════════════════════════════════════╝
-- Run: lua usr/lib/tests/test_pkg_mirrors.lua   (from TOS-Dev)

local passed, failed = 0, 0
local function test(name, expected, actual)
  if expected == actual then passed = passed + 1; print("  PASS: " .. name)
  else failed = failed + 1
    print("  FAIL: " .. name .. "  (expected " .. tostring(expected)
      .. ", got " .. tostring(actual) .. ")") end
end
local function has(name, text, part, want)
  local found = tostring(text):find(part, 1, true) ~= nil
  test(name, want ~= false, found)
  if found ~= (want ~= false) then print("        in: " .. tostring(text)) end
end

local here = ((arg and arg[0]) or "usr/lib/tests/x"):gsub("[^/\\]*$", "")
local machine = dofile(here .. "fixture_pkgdisk.lua")
local MAIN, NEXT = "https://main.example", "https://next.example"
local A, B = ("a"):rep(32), ("b"):rep(32)

local function setup()
  local D = machine()
  local W = D.web({ { "main", MAIN }, { "next", NEXT } })
  -- says: what the index entry adds; true is the signer's own key.
  local function serve(url, name, version, seed, says)
    W.put(url, { name = name, version = version, kind = "lib" },
      { ["/usr/lib/" .. name .. ".lua"] = "return '" .. version .. "'" }, seed, nil, says)
  end
  local function version(name) local m = D.pkg.info(name); return m and m.version end
  local function asked(url)
    local n = 0
    for _, u in ipairs(W.asked) do if u:sub(1, #url) == url then n = n + 1 end end
    return n
  end
  return D, W, serve, version, asked
end
local function keyOf(D, seed)
  D.put("/usr/repo", { name = "probe", version = "1.0.0", kind = "lib" }, { ["/usr/lib/probe.lua"] = "" })
  return D.sign("/usr/repo", "probe", seed)
end

print("-- an update comes from the repo that has it --")
do
  local D, W, serve, version = setup()
  serve(MAIN, "calc", "1.0.0", A)
  serve(NEXT, "calc", "1.0.0", A)
  assert(D.pkg.installRemote("calc", { session = D.root }))
  serve(NEXT, "calc", "1.2.0", A)
  local out = D.shell("outdated")
  has("`pkg outdated` offers the newer copy", out, "1.2.0")
  has("...and says the first repo is behind", out,
    "repo 'main' is behind: it has calc 1.0.0, and 'next' has 1.2.0")
  out = D.shell("upgrade", "calc")
  has("`pkg upgrade` takes it from there", out, "1.0.0 -> 1.2.0")
  test("...so it is 1.2.0", "1.2.0", version("calc"))
  out = D.shell("outdated")
  has("up to date now", out, "Everything is up to date")
  has("...and the repo is still behind", out, "repo 'main' is behind")
  serve(MAIN, "calc", "1.2.0", A)
  has("nothing is said once it has caught up", D.shell("outdated"), "behind", false)
end

print("-- an update asks nobody it would not have asked --")
do
  local D, W, serve, version, asked = setup()
  serve(MAIN, "calc", "1.0.0", A)
  assert(D.pkg.installRemote("calc", { session = D.root }))
  serve(MAIN, "calc", "1.2.0", A)
  serve(NEXT, "calc", "1.3.0", A)
  assert(D.pkg.upgradeRemote("calc", { session = D.root }))
  test("the first repo's copy, when only its index was read", "1.2.0", version("calc"))
  test("...and nothing from the second", 0, asked(NEXT))
end

print("-- `pkg search` shows the copy a fetch would take --")
do
  local D, W, serve = setup()
  serve(MAIN, "calc", "1.0.0", A, true)
  serve(NEXT, "calc", "1.2.0", A, true)
  local out = D.shell("search", "calc")
  has("the newer one", out, "1.2.0")
  has("...from its repo", out, "next")
  has("...and one line for it", out, "1.0.0", false)
  D, W, serve = setup()
  serve(MAIN, "calc", "1.0.0", A, true)
  serve(NEXT, "calc", "7.0.0", B, true)
  out = D.shell("search", "calc")
  has("another signer's is another package: the first repo's stands", out, "1.0.0")
  has("...", out, "7.0.0", false)
end

print("-- fetching: the newest from the same signer --")
do
  local D, W, serve, version, asked = setup()
  serve(MAIN, "calc", "1.0.0", A, true)
  serve(NEXT, "calc", "1.2.0", A, true)
  D.shell("outdated")                         -- both indexes have been read
  test("(the indexes went when that command ended)", nil, package.loaded["kernel.pkgremote"])
  W.asked = {}
  local out = D.shell("fetch", "calc")
  test("the newer one goes in", "1.2.0", version("calc"))
  has("...from the repo that has it", out, "from repo 'next'")
  has("...and the other is named", out, "repo 'main' is behind: it has calc 1.0.0, and 'next' has 1.2.0")
  test("...the first is asked for its index and no more", 1, asked(MAIN))
end
do
  local D, W, serve, version, asked = setup()
  serve(MAIN, "calc", "1.0.0", A, true)
  serve(NEXT, "calc", "1.2.0", A, true)
  D.shell("search", "calc")
  -- MAIN has caught up since. What was remembered must not outlive that.
  local m, b = { name = "calc", version = "1.3.0", kind = "lib" }, { ["/usr/lib/calc.lua"] = "return '1.3.0'" }
  local forget = W.forget
  W.forget = function() end
  W.put(MAIN, m, b, A, nil, true)
  W.forget = forget
  W.asked = {}
  local out = D.shell("fetch", "calc")
  test("a first repo that has caught up is used", "1.3.0", version("calc"))
  has("...and is not called late", out, "'main' is behind", false)
  test("...and the other is not asked", 0, asked(NEXT))
end
do
  local D, W, serve, version, asked = setup()
  serve(MAIN, "calc", "1.0.0", A, true)
  serve(NEXT, "calc", "1.2.0", A, true)
  D.shell("fetch", "calc")
  test("an index nobody has read is not read for this", 0, asked(NEXT))
  test("...so the first repo's copy goes in", "1.0.0", version("calc"))
end
do
  local D, W, serve, version = setup()
  serve(MAIN, "calc", "1.0.0", A)
  serve(NEXT, "calc", "1.2.0", A)
  D.shell("outdated")
  local out = D.shell("fetch", "calc")
  test("indexes that do not say who signed: the admin's order stands", "1.0.0", version("calc"))
  has("...and the newer one is mentioned", out, "'next' has 1.2.0")
end
do
  local D, W, serve, version = setup()
  serve(MAIN, "calc", "1.0.0", A, true)
  serve(NEXT, "calc", "7.0.0", B, true)
  D.shell("outdated")
  local out = D.shell("fetch", "calc")
  test("another signer's calc is another package", "1.0.0", version("calc"))
  has("...and makes nobody late", out, "behind", false)
end

print("-- a repo that lies --")
do
  local D, W, serve, version = setup()
  local keyA = keyOf(D, A)
  serve(MAIN, "calc", "1.0.0", A, true)
  serve(NEXT, "calc", "99.0.0", B, { key = keyA })
  D.shell("outdated")
  local out = D.shell("fetch", "calc")
  test("claiming the signer does not win a fetch", "1.0.0", version("calc"))
  has("...which comes from the other", out, "from repo 'main'")
  has("...and a claim that proved false makes nobody late", out, "behind", false)
  -- The signature file claims the key too, and does not verify.
  D.shell("uninstall", "calc")
  serve(NEXT, "calc", "99.0.0", A, true)
  W.served[NEXT .. "/calc/package.lua"] = W.served[NEXT .. "/calc/package.lua"]:gsub("99%.0%.0", "99.0.1")
  D.shell("outdated")
  D.shell("fetch", "calc")
  test("nor does a signature of something else", "1.0.0", version("calc"))
end
do
  local D, W, serve, version = setup()
  serve(MAIN, "calc", "1.0.0", A)
  assert(D.pkg.installRemote("calc", { session = D.root }))
  serve(MAIN, "calc", "1.2.0", A)
  serve(NEXT, "calc", "99.0.0", B)
  local out = D.shell("upgrade", "calc")
  test("somebody else's 99.0.0 does not stop the update", "1.2.0", version("calc"))
  serve(MAIN, "calc", "1.3.0", A)
  serve(NEXT, "calc", "1.0.0", A, { version = "99.0.0" })
  D.shell("upgrade", "calc")
  test("nor does an index that says 99.0.0 and serves 1.0.0", "1.3.0", version("calc"))
  serve(MAIN, "calc", "1.4.0", A)
  serve(NEXT, "calc", "1.5.0", A)
  W.served[NEXT .. "/calc/usr/lib/calc.lua"] = "damaged"
  D.shell("upgrade", "calc")
  test("nor does one with a damaged file", "1.4.0", version("calc"))
  serve(MAIN, "calc", "1.4.0", A)
  serve(NEXT, "calc", "99.0.0", B)
  out = D.shell("upgrade", "calc")
  has("with only the stranger's, it is refused for what it is", out, "E-611")
  test("...and nothing changes", "1.4.0", version("calc"))
end

print("-- a dependency's pin finds the repo that has it --")
do
  local D, W, serve, version = setup()
  local keyA = keyOf(D, A)
  serve(MAIN, "shapes", "2.0.0", B, true)
  serve(NEXT, "shapes", "1.0.0", A, true)
  W.put(MAIN, { name = "draw", version = "1.0.0", kind = "lib",
    requires = { { name = "shapes", key = keyA } } }, { ["/usr/lib/draw.lua"] = "" }, A)
  local ok, err = D.pkg.installRemote("draw", { session = D.root })
  test("the pinned publisher's copy is fetched", "1.0.0", ok and version("shapes") or err)
end

print("-- what `pkg fetch` advises when it refuses --")
do
  local D, W, serve = setup()
  serve(MAIN, "calc", "1.0.0", A)
  W.served[MAIN .. "/calc/usr/lib/calc.lua"] = "damaged"
  local out = D.shell("fetch", "calc")
  has("a file that is not the publisher's is refused", out, "E-608")
  has("...without saying it had no hashes", out, "ships no file hashes", false)
  has("...or how to go past the check", out, "--allow-unverified", false)
  serve(MAIN, "calc", "1.0.0")
  W.served[MAIN .. "/calc/package.lua"] = "return { name = 'calc', version = '1.0.0', kind = 'lib', "
    .. "files = { '/usr/lib/calc.lua' } }"
  out = D.shell("fetch", "calc")
  has("a package with no hashes is refused", out, "E-607")
  has("...and there the advice is right", out, "ships no file hashes")
end

print()
print(string.format("Results: %d passed, %d failed", passed, failed))
if failed > 0 then print("*** TESTS FAILED ***"); os.exit(1)
else print("All tests passed."); return true end
