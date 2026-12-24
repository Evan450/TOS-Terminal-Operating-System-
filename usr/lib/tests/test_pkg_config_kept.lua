-- ╔══════════════════════════════════════════════════════════════╗
-- ║  Regression Test: what an upgrade does with the settings      ║
-- ║                                                                ║
-- ║  A service package ships one /etc/<name>.cfg, and it is there  ║
-- ║  to be edited. `pkg upgrade` put the shipped one over it       ║
-- ║  without a word: webproxy's allow list came back empty, a      ║
-- ║  cluster forgot its peers. An edited one now stays, with the   ║
-- ║  new default beside it when that changed; one nobody touched   ║
-- ║  is replaced as before. An uninstall moves an edited one out   ║
-- ║  of the way instead of deleting it, so the next install is     ║
-- ║  not refused either.                                           ║
-- ╚══════════════════════════════════════════════════════════════╝
-- Run: lua usr/lib/tests/test_pkg_config_kept.lua   (from TOS-Dev)

local passed, failed = 0, 0
local function test(name, expected, actual)
  if expected == actual then
    passed = passed + 1; print("  PASS: " .. name)
  else
    failed = failed + 1
    local function short(v) return (tostring(v):gsub("%s+", " "):sub(1, 80)) end
    print("  FAIL: " .. name .. "  (expected " .. short(expected) .. ", got " .. short(actual) .. ")")
  end
end
local function has(name, text, sub)
  test(name .. "  [" .. sub .. "]", true, tostring(text):find(sub, 1, true) ~= nil)
end

local base = ((arg and arg[0]) or "usr/lib/tests/x"):gsub("[^/\\]*$", "")
local machine = dofile(base .. "fixture_pkgdisk.lua")

local CFG = "/etc/proxy.cfg"
local MINE = "return { allow_hosts = { 'tos.example' } }   -- edited"
local function default(v) return "return { allow_hosts = {} }   -- default " .. v end
--- Put proxy `v` in the repository, shipping `cfg` (its default by itself;
--- false = none), its hashes left out when `bare`.
local function put(D, v, cfg, bare)
  local files = { "/usr/lib/proxy.lua", "/etc/rc.d/proxy.lua" }
  local bodies = { ["/usr/lib/proxy.lua"] = "return " .. v,
                   ["/etc/rc.d/proxy.lua"] = "return { start = function() end, stop = function() end } -- " .. v }
  if cfg ~= false then
    files[3] = CFG
    bodies[CFG] = cfg or default(v)
  end
  D.put("/usr/repo", { name = "proxy", version = (v % 1 == 0 and v .. ".0.0") or v .. ".0", kind = "service", files = files,
                       service = { defaultState = "disabled" }, hashes = not bare and {} }, bodies)
end
local function installed1()
  local D = machine()
  put(D, 1)
  assert(D.install("proxy"))
  return D
end

print("=== the operator's settings across an upgrade ===")
print()
print("-- edited --")
do
  local D = installed1()
  D.files[CFG] = MINE
  put(D, 2)
  local said = D.shell("upgrade", "proxy")
  test("the upgrade goes through", "2.0.0", D.pkg.info("proxy").version)
  test("...with the settings as they were", MINE, D.files[CFG])
  test("...the new default beside them", default(2), D.files[CFG .. ".new"])
  has("...and says so", said, "kept your " .. CFG)
  has("...and where the default is", said, CFG .. ".new")

  -- The next version ships the same default. While the copy is still there
  -- it has not been looked at; once it is deleted there is nothing new.
  put(D, 3, default(2))
  assert(D.upgrade("proxy"))
  test("the next upgrade keeps them too", MINE, D.files[CFG])
  test("...and the default nobody has looked at yet", default(2), D.files[CFG .. ".new"])
  D.files[CFG .. ".new"] = nil
  put(D, 3.5, default(2))
  said = D.shell("upgrade", "proxy")
  test("a default that did not change is not put there again", CFG, D.find("proxy.cfg"))
  has("...and says it kept them", said, "kept your " .. CFG)
  put(D, 4)
  assert(D.upgrade("proxy"))
  put(D, 5)
  assert(D.upgrade("proxy"))
  test("there is one default beside them, the latest", default(5), D.files[CFG .. ".new"])
  test("...not one for each upgrade", CFG .. " " .. CFG .. ".new", D.find("proxy.cfg"))

  -- The operator takes the default over: from here on it is not edited.
  D.files[CFG] = D.files[CFG .. ".new"]
  put(D, 6)
  said = D.shell("upgrade", "proxy")
  test("settings put back to the default follow it again", default(6), D.files[CFG])
  test("...with nothing beside them", CFG, D.find("proxy.cfg"))
  test("...and nothing said", nil, said:find("kept your", 1, true))
end

print()
print("-- not edited --")
do
  local D = installed1()
  put(D, 2)
  local said = D.shell("upgrade", "proxy")
  test("the new default replaces the old", default(2), D.files[CFG])
  test("...and only that", CFG, D.find("proxy.cfg"))
  test("...and nothing is said", nil, said:find("kept", 1, true))
  D.files[CFG] = nil
  put(D, 3)
  assert(D.upgrade("proxy"))
  test("one that was deleted comes back", default(3), D.files[CFG])
end

print()
print("-- a name that is taken, a disk that is full, a file that is gone --")
do
  local D = installed1()
  D.files[CFG] = MINE
  D.files[CFG .. ".new"] = "somebody's own notes"
  put(D, 2)
  assert(D.upgrade("proxy"))
  test("a .new that is not ours is left alone", "somebody's own notes", D.files[CFG .. ".new"])
  test("...and the default goes beside it", default(2), D.files[CFG .. ".new2"])

  D = installed1()
  D.files[CFG] = MINE
  put(D, 2, false)
  local said = D.shell("upgrade", "proxy")
  test("a version that ships no settings does not delete them", MINE, D.files[CFG .. ".old"])
  has("...and says where they went", said, CFG .. ".old")

  -- The disk lies about its room, so the install fails after the removal.
  D = installed1()
  D.files[CFG] = MINE
  put(D, 2)
  local real = D.fs.writeFile
  D.fs.writeFile = function(p, d)
    if p == "/usr/lib/proxy.lua" then return false, "Write failed: disk error" end
    return real(p, d)
  end
  local ok, why = D.upgrade("proxy")
  D.fs.writeFile = real
  test("an upgrade that fails after all", false, ok)
  has("...says where the settings are", why, CFG .. ".old")
  test("...and they are there", MINE, D.files[CFG .. ".old"])
  ok, why = D.install("proxy")
  test("...and its advice to reinstall works" .. (ok and "" or ": " .. tostring(why)), true, ok)
end

print()
print("-- a package without hashes --")
do
  local D = machine()
  put(D, 1, nil, true)
  assert(D.install("proxy", { allowUnverified = true }))
  D.files[CFG] = MINE
  put(D, 2, nil, true)
  assert(D.upgrade("proxy", { allowUnverified = true }))
  test("nothing says whether it was edited, so it is kept", MINE, D.files[CFG])
  test("...with the default beside it", default(2), D.files[CFG .. ".new"])
end

print()
print("-- uninstall --")
do
  local D = installed1()
  D.files[CFG] = MINE
  put(D, 2)
  assert(D.upgrade("proxy"))
  local said = D.shell("uninstall", "proxy")
  test("edited settings are moved, not deleted", MINE, D.files[CFG .. ".old"])
  has("...and it says where", said, CFG .. ".old")
  test("...and nothing else is left", CFG .. ".old", D.find("proxy"))
  local ok, why = D.install("proxy")
  test("...so the package can be installed again" .. (ok and "" or ": " .. tostring(why)), true, ok)
  test("...as shipped", default(2), D.files[CFG])
  assert(D.uninstall("proxy"))
  test("unedited settings go with the package", CFG .. ".old", D.find("proxy"))

  -- A package may not name what an uninstall deletes.
  D.files["/etc/users.dat"] = "accounts"
  put(D, 3)
  local mf = D.files["/usr/repo/proxy/package.lua"]
  D.files["/usr/repo/proxy/package.lua"] = mf:gsub("{", '{ _configNew = { ["/etc/proxy.cfg"] = "/etc/users.dat" },', 1)
  assert(D.install("proxy"))
  assert(D.uninstall("proxy"))
  test("a manifest cannot have another file deleted", "accounts", D.files["/etc/users.dat"])
end

print()
print("-- make-disk --")
do
  local D = installed1()
  D.files[CFG] = MINE
  D.fs.makeDirectory("/mnt/disk")
  local said = D.shell("make-disk", "/mnt/disk")
  has("a disk carries the settings, and says so", said, CFG .. " goes as you have it")
  assert(D.uninstall("proxy"))
  local ok, why = D.pkg.install("/mnt/disk/proxy", { session = D.root })
  test("...and can be installed from" .. (ok and "" or ": " .. tostring(why)), true, ok)
  test("...with them", MINE, D.files[CFG])
end

print()
print(string.format("Results: %d passed, %d failed", passed, failed))
if failed > 0 then print("*** TESTS FAILED ***"); os.exit(1) end
print("All tests passed.")
