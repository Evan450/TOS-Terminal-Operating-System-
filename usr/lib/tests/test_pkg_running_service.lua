-- ╔══════════════════════════════════════════════════════════════╗
-- ║  Regression Test: an upgrade under a running service           ║
-- ║                                                                ║
-- ║  `pkg upgrade` leaves a package's service running, on the old  ║
-- ║  code, for the operator to restart when it suits. But it made  ║
-- ║  the kernel forget the library that service runs in, so the    ║
-- ║  package's commands loaded a second copy, which knows of no    ║
-- ║  service. `mail` said "the mail service is stopped" beside a   ║
-- ║  `service list` that had it running, and `rbmk scram` did not  ║
-- ║  find the controller: the rods went in once, with no latch,    ║
-- ║  and the operator agent could draw them out again.             ║
-- ║  The real package manager and the real kernel.rc, on one disk. ║
-- ╚══════════════════════════════════════════════════════════════╝
-- Run: lua usr/lib/tests/test_pkg_running_service.lua   (from TOS-Dev)

package.path = package.path .. ";tos/?.lua;TOS-Dev/tos/?.lua;../TOS-Dev/tos/?.lua"  -- kernel.policy
local passed, failed = 0, 0
local function test(name, cond)
  if cond then passed = passed + 1; print("  PASS: " .. name)
  else failed = failed + 1; print("  FAIL: " .. name) end
end
local function eq(name, expected, actual)
  if expected == actual then passed = passed + 1; print("  PASS: " .. name)
  else
    failed = failed + 1
    print("  FAIL: " .. name .. "  (expected " .. tostring(expected)
      .. ", got " .. tostring(actual) .. ")")
  end
end

local here = (arg and arg[0]) or "usr/lib/tests/test_pkg_running_service.lua"
local base = here:gsub("[^/\\]*$", "")
local function loadMod(rel)
  for _, p in ipairs({ base .. "../../../tos/kernel/" .. rel,
      "tos/kernel/" .. rel, "TOS-Dev/tos/kernel/" .. rel }) do
    local chunk = loadfile(p); if chunk then return chunk() end
  end
end

local serialize = loadMod("serialize.lua")
package.loaded["kernel.serialize"] = serialize
-- pkg.install verifies every file against the manifest's hashes, so it
-- needs crypto. crypto.lua reaches for machine globals at load time; give
-- it the real SHA-256 instead, which is what crypto.hash resolves to on a
-- box with no data card anyway.
local sha256 = loadMod("sha256.lua")
package.loaded["kernel.sha256"] = sha256
package.loaded["kernel.crypto"] = {
  hash = function(s) return sha256.hex(s) end,
  ctEquals = function(a, b) return a == b end,
}

-- ── An in-memory filesystem shaped like kernel.fs ──
local FS = {}
local function newFS()
  local files, dirs = {}, { ["/"] = true }
  local F
  F = {
    _files = files,
    normalize = function(p) return (tostring(p):gsub("//+", "/")) end,
    join = function(a, b)
      a = tostring(a):gsub("/$", "")
      return a .. "/" .. tostring(b)
    end,
    exists = function(p) return files[p] ~= nil or dirs[p] == true end,
    isDirectory = function(p) return dirs[p] == true end,
    makeDirectory = function(p) dirs[p] = true; return true end,
    readFile = function(p) return files[p] end,
    writeFile = function(p, c)
      local acc = ""
      for seg in tostring(p):gmatch("[^/]+") do
        acc = acc .. "/" .. seg
        if acc ~= p then dirs[acc] = true end
      end
      files[p] = c; return true
    end,
    writeFileAtomic = function(p, c) return F.writeFile(p, c) end,
    remove = function(p) files[p] = nil; dirs[p] = nil; return true end,
    list = function(p)
      local out, seen = {}, {}
      p = tostring(p):gsub("/$", "")
      for k in pairs(files) do
        local rest = k:match("^" .. p:gsub("%p", "%%%1") .. "/([^/]+)")
        if rest and not seen[rest] then seen[rest] = true; out[#out + 1] = rest end
      end
      for k in pairs(dirs) do
        local rest = k:match("^" .. p:gsub("%p", "%%%1") .. "/([^/]+)$")
        if rest and not seen[rest] then seen[rest] = true; out[#out + 1] = rest .. "/" end
      end
      table.sort(out)
      return out
    end,
    size = function(p) return files[p] and #files[p] or 0 end,
  }
  return F
end

local ADMIN = { user = "root", tier = 3 }
local usersMock = {
  currentSession = function() return ADMIN end,
  TIER = { GUEST = 0, USER = 1, ADMIN = 2, ROOT = 3 },
  canAccessAs = function() return true end,
}

--- Fresh package manager over a fresh disk.
local function newPkg()
  local fs = newFS()
  package.loaded["kernel.pkg"] = nil
  local pkg = loadMod("pkg.lua")
  pkg.init({ fs = fs, log = nil, users = usersMock })
  return pkg, fs
end

--- Lay a package repo dir down on the fake disk.
local function putPkg(fs, root, name, manifestTable, fileBodies)
  local dir = root .. "/" .. name
  fs.makeDirectory(dir)
  fs.writeFile(dir .. "/package.lua", serialize.encode(manifestTable))
  for target, body in pairs(fileBodies or {}) do
    fs.writeFile(dir .. target, body)
  end
end

--- A manifest with hashes for every file, so the verification gate passes.
local function manifest(t, fileBodies)
  local sha = loadMod("sha256.lua")
  t.hashes = {}
  for target, body in pairs(fileBodies or {}) do
    t.hashes[target] = sha.hex(body)
  end
  return t
end

print("=== an upgrade under a running service ===")

local MAYBE = { "tos/kernel/rc.lua", "TOS-Dev/tos/kernel/rc.lua", base .. "../../../tos/kernel/rc.lua" }
local fs                      -- the disk of the machine being tested

--- The kernel loader, as /init.lua keeps it: one table a module for the
--- whole boot, and a note of the file it came from.
package.loadedFrom = {}
local function kernelRequire(name)
  if package.loaded[name] == nil then
    local path = "/usr/lib/" .. name .. ".lua"
    local fn = assert(load(assert(fs.readFile(path), "no " .. path), "=" .. path, "t",
      setmetatable({ require = kernelRequire }, { __index = _G })))
    package.loaded[name], package.loadedFrom[name] = fn(), path
  end
  return package.loaded[name]
end
package.loaded["kernel.sandbox"] = { build = function()
  return setmetatable({ require = kernelRequire }, { __index = _G })
end }
package.loaded["kernel.users"] = { kernelSession = function() return ADMIN end }
_G._TOS = { bootSession = ADMIN }

local function lib(version)
  return "local on = false; return { version = '" .. version .. "', start = function() on = true end, "
    .. "stop = function() on = false end, running = function() return on end, crash = function() on = false end }"
end
local function service(name)
  return "local m = require('" .. name .. "'); return { start = m.start, stop = m.stop, check = m.running }"
end

--- Version `version` of a package with a service for each of `names`, in the repo.
local function offer(version, names)
  local files, bodies = {}, {}
  for _, n in ipairs(names) do
    bodies["/usr/lib/" .. n .. ".lua"] = lib(version)
    bodies["/etc/rc.d/" .. n .. ".lua"] = service(n)
    files[#files + 1] = "/usr/lib/" .. n .. ".lua"
    files[#files + 1] = "/etc/rc.d/" .. n .. ".lua"
  end
  putPkg(fs, "/usr/repo", "post", manifest({ name = "post", version = version, kind = "service",
    files = files }, bodies), bodies)
end

--- A machine with 1.0.0 installed and its services running.
local function machine(names)
  local pkg
  for _, n in ipairs({ "post", "guard" }) do package.loaded[n], package.loadedFrom[n] = nil, nil end
  pkg, fs = newPkg()
  package.loaded["kernel.rc"] = nil
  local rc
  for _, p in ipairs(MAYBE) do
    local chunk = loadfile(p); if chunk then rc = chunk(); break end
  end
  package.loaded["kernel.rc"] = rc
  rc.init({ fs = fs })
  offer("1.0.0", names)
  assert(pkg.install("/usr/repo/post", { session = ADMIN }))
  for _, n in ipairs(names) do assert(rc.start(n)) end
  offer("2.0.0", names)
  return pkg, rc
end

print("-- the command and the service --")
do
  local pkg, rc = machine({ "post" })
  test("before: the command sees its service run", kernelRequire("post").running())
  local ok, res = pkg.upgrade("post", { session = ADMIN })
  test("the upgrade goes in", ok)
  eq("...and the service was left running", true, (rc.list()[1] or {}).running)
  test("the command still sees it run", kernelRequire("post").running())
  eq("...because it is the same copy", "1.0.0", kernelRequire("post").version)
  eq("the upgrade says which service that is", "post", type(res) == "table" and table.concat(res.running or {}, " "))

  test("it stops", (rc.stop("post")))
  eq("from then on the command is the new one", "2.0.0", kernelRequire("post").version)
  test("it starts", (rc.start("post")))
  test("...and the command sees that", kernelRequire("post").running())
  eq("...in the new version", "2.0.0", kernelRequire("post").version)
end

print("-- one that died by itself --")
do
  local pkg, rc = machine({ "post" })
  local runs = kernelRequire("post")
  pkg.upgrade("post", { session = ADMIN })
  runs.crash()
  rc.supervise()
  eq("rc knows it is down", false, (rc.list()[1] or {}).running)
  test("it starts", (rc.start("post")))
  eq("...and not on the old library", "2.0.0", kernelRequire("post").version)
  test("...which is the one that runs", kernelRequire("post").running())
end

print("-- two services in one package --")
do
  local pkg, rc = machine({ "post", "guard" })
  local _, res = pkg.upgrade("post", { session = ADMIN })
  local names = type(res) == "table" and res.running or {}
  table.sort(names)
  eq("both are named", "guard post", table.concat(names, " "))
  for _, n in ipairs({ "post", "guard" }) do
    rc.stop(n)
    test(n .. " starts again", (rc.start(n)))
  end
  for _, n in ipairs({ "post", "guard" }) do
    eq(n .. " is the new one", "2.0.0", kernelRequire(n).version)
    test("...and the command sees it run", kernelRequire(n).running())
  end
end

print("-- one that is not running --")
do
  local pkg, rc = machine({ "post" })
  rc.stop("post")
  local _, res = pkg.upgrade("post", { session = ADMIN })
  eq("nothing to restart", 0, type(res) == "table" and res.running and #res.running)
  eq("the command is the new one at once", "2.0.0", kernelRequire("post").version)
end

print(string.format("\nResults: %d passed, %d failed", passed, failed))
if failed > 0 then print("*** TESTS FAILED ***"); os.exit(1) end
print("All tests passed.")
