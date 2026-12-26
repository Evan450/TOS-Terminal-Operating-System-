-- ╔══════════════════════════════════════════════════════════════╗
-- ║  Regression Test: a package operation that fails half-way,    ║
-- ║  and what an uninstall leaves behind                           ║
-- ║                                                                ║
-- ║  * A write that failed left the file it was writing. For one   ║
-- ║    under /etc that made every later install refuse (E-612:     ║
-- ║    "already exists and no installed package owns it"), and     ║
-- ║    --force does not go past that.                              ║
-- ║  * An upgrade removed the old version and THEN found that the  ║
-- ║    new one did not fit, or was damaged: neither was left.      ║
-- ║  * A failed chain was rolled back in the order it went in, so  ║
-- ║    each uninstall was refused by the next package up.          ║
-- ║  * A requirement written as a string ("printer") did not hold  ║
-- ║    the package it names, and that is how ours write them.      ║
-- ║  * Uninstalling a service left it running, listed, and its     ║
-- ║    .disabled marker on the disk.                               ║
-- ║  * A disk made from a package that came by programs.cfg could  ║
-- ║    not be installed from.                                      ║
-- ╚══════════════════════════════════════════════════════════════╝
-- Run: lua usr/lib/tests/test_pkg_half_done.lua   (from TOS-Dev)

local passed, failed = 0, 0
local function test(name, expected, actual)
  if expected == actual then
    passed = passed + 1; print("  PASS: " .. name)
  else
    failed = failed + 1
    local function short(v) return (tostring(v):gsub("%s+", " "):sub(1, 60)) end
    print("  FAIL: " .. name .. "  (expected " .. short(expected) .. ", got " .. short(actual) .. ")")
  end
end
local function has(name, text, sub)
  test(name .. "  [" .. sub .. "]", true, tostring(text):find(sub, 1, true) ~= nil)
end

local base = ((arg and arg[0]) or "usr/lib/tests/x"):gsub("[^/\\]*$", "")
local machine = dofile(base .. "fixture_pkgdisk.lua")

local FILLER = ("-- a line of a longer file\n"):rep(300)
local function svcBodies(v)
  return {
    ["/etc/rc.d/svc.lua"] = "return { start = function() world.ran = " .. v
      .. " end, stop = function() world.stopped = (world.stopped or 0) + 1 end }",
    ["/etc/svc.cfg"] = "return { v = " .. v .. " }\n" .. FILLER,
    ["/usr/lib/svc.lua"] = "return " .. v,
  }
end
local function svc(v)
  return { name = "svc", version = v .. ".0.0", kind = "service",
           files = { "/usr/lib/svc.lua", "/etc/svc.cfg", "/etc/rc.d/svc.lua" },
           service = { defaultState = "disabled" } }
end
local function lib(name, requires, extra)
  local m = { name = name, version = "1.0.0", kind = "lib", requires = requires }
  for k, v in pairs(extra or {}) do m[k] = v end
  return m, { ["/usr/lib/" .. name .. ".lua"] = "return '" .. name .. "'" }
end

print("=== half-done package operations ===")
print()
print("-- an install that runs out of disk --")
do
  local D = machine()
  D.put("/usr/repo", svc(1), svcBodies(1))
  D.leave(5000)                                 -- room for the library, not for the config
  local ok, why = D.install("svc")
  test("it fails", false, ok)
  has("...and says what", why, "not enough space")
  test("...leaving nothing of itself", "", D.find("svc"))
  D.leave(nil)
  ok, why = D.install("svc")
  test("with room, the same install works" .. (ok and "" or ": " .. tostring(why)), true, ok)
end

do
  -- --force goes past "already installed by svc", for the file they share.
  local D = machine()
  D.put("/usr/repo", svc(1), svcBodies(1))
  assert(D.install("svc"))
  D.files["/etc/svc.cfg"] = "return { mine = true }"
  D.put("/usr/repo", { name = "rival", version = "1.0.0", kind = "service",
                       files = { "/usr/lib/rival.lua", "/etc/svc.cfg" } },
    { ["/usr/lib/rival.lua"] = "return 'rival'", ["/etc/svc.cfg"] = FILLER })
  D.leave(4000)
  local ok, why = D.install("rival", { force = true })
  test("a forced install over another package's file fails too", false, ok)
  has("...for room", why, "not enough space")
  test("...and that file is as it was", "return { mine = true }", D.files["/etc/svc.cfg"])
  test("...with nothing of its own left", "", D.find("rival"))
end

print()
print("-- an install that a power cut stopped --")
do
  local D = machine()
  D.put("/usr/repo", svc(1), svcBodies(1))
  local bodies = svcBodies(1)
  D.files["/usr/lib/svc.lua"] = bodies["/usr/lib/svc.lua"]
  D.files["/etc/svc.cfg"] = bodies["/etc/svc.cfg"]
  local ok, why = D.install("svc")
  test("a file that is already exactly the package's own does not stop it"
    .. (ok and "" or ": " .. tostring(why)), true, ok)

  D = machine()
  D.put("/usr/repo", svc(1), svcBodies(1))
  D.files["/etc/svc.cfg"] = "return { mine = true }"
  ok, why = D.install("svc")
  test("a file that is anything else still does", false, ok)
  has("...as before", why, "E-612")
  test("...and is not touched", "return { mine = true }", D.files["/etc/svc.cfg"])

  -- What the cut leaves is whole files under their own names, never a part
  -- of one: that is what makes the rule above enough.
  D = machine()
  D.put("/usr/repo", svc(1), svcBodies(1))
  local realWrite = D.fs.writeFile
  D.fs.writeFile = function(p, data)
    if p:sub(1, 12) == "/etc/svc.cfg" then
      realWrite(p, data:sub(1, 100))
      error("power cut", 0)
    end
    return realWrite(p, data)
  end
  pcall(D.install, "svc")
  D.fs.writeFile = realWrite
  test("a part of a file is not left under the file's name", nil, D.files["/etc/svc.cfg"])
  --! Boot takes a save's staged copy for a whole one when the file itself is
  --! not there, and gives it the name.
  D.fs.recoverAtomic({ "/etc/svc.cfg" })
  test("...nor put there by the next boot", nil, D.files["/etc/svc.cfg"])
  ok, why = D.install("svc")
  test("...so the next install works" .. (ok and "" or ": " .. tostring(why)), true, ok)
end

do
  -- Boot starts every script in /etc/rc.d that has no .disabled beside it,
  -- whatever became of its package. The power goes at each write in turn.
  local function cuts(from, go)
    local n, on, both = 0, {}, 0
    while true do
      local D = machine()
      for v = 1, from do D.put("/usr/repo", svc(v), svcBodies(v)); if v < from then assert(D.install("svc")) end end
      local real, off, left = {}, false, n
      for _, op in ipairs({ "open", "write", "remove", "rename", "makeDirectory", "list", "read",
                            "exists", "isDirectory", "size" }) do
        real[op] = D.disk[op]
        D.disk[op] = function(a, b)
          if op == "write" or op == "remove" or op == "rename" or op == "makeDirectory"
             or op == "open" and b == "w" then
            off, left = off or left == 0, left - 1
          end
          if off then error("power cut", 0) end
          return real[op](a, b)
        end
      end
      pcall(go, D)
      for op, f in pairs(real) do D.disk[op] = f end
      if D.files["/etc/rc.d/svc.lua"] then
        both = both + 1
        if not D.files["/etc/rc.d/svc.disabled"] then on[#on + 1] = n end
      end
      if not off then break end
      n = n + 1
    end
    return table.concat(on, " "), both
  end
  local on, both = cuts(1, function(D) D.install("svc") end)
  test("setup: some cuts leave the script there", true, both > 3)
  test("no cut in an install leaves a service that starts switched off to start at the next boot", "", on)
  on, both = cuts(2, function(D) D.upgrade("svc") end)
  test("setup: ...and so in an upgrade", true, both > 3)
  test("no cut in its upgrade does either", "", on)
end
do
  -- The mark is made first, and goes again with an install that fails.
  local D = machine()
  D.put("/usr/repo", svc(1), svcBodies(1))
  D.files["/usr/repo/svc/usr/lib/svc.lua"] = "damaged"
  test("setup: a damaged file fails it", false, (D.install("svc")))
  test("...and no mark is left", "", D.find("svc"))
  -- One the operator switched on stays on, and a script that is gone needs none.
  D.put("/usr/repo", svc(1), svcBodies(1))
  assert(D.install("svc"))
  D.fs.remove("/etc/rc.d/svc.disabled")
  D.put("/usr/repo", svc(2), svcBodies(2))
  assert(D.upgrade("svc"))
  test("an upgrade leaves on what was on", nil, D.files["/etc/rc.d/svc.disabled"])
  D.fs.writeFile("/etc/rc.d/svc.disabled", "1")
  D.put("/usr/repo", { name = "svc", version = "3.0.0", kind = "lib" }, { ["/usr/lib/svc.lua"] = "return 3" })
  assert(D.upgrade("svc"))
  test("...and no mark for a service the new version does not have", "", D.find("/etc/rc.d"))
end

print()
print("-- an upgrade that cannot be made --")
do
  local D = machine()
  D.put("/usr/repo", svc(1), svcBodies(1))
  assert(D.install("svc"))
  local b2 = svcBodies(2)
  b2["/usr/lib/svc.lua"] = "return 2\n" .. FILLER
  D.put("/usr/repo", svc(2), b2)
  D.leave(3000)
  local ok, why = D.upgrade("svc")
  test("without room the upgrade is refused", false, ok)
  has("...for that", why, "not enough room")
  test("...and version 1 is still there", "1.0.0", (D.pkg.info("svc") or {}).version)
  test("...with its files", "return 1", D.files["/usr/lib/svc.lua"])
  test("...all of them", svcBodies(1)["/etc/svc.cfg"], D.files["/etc/svc.cfg"])
  D.leave(nil)
  test("with room it goes through", true, (D.upgrade("svc")))

  -- Room only once the old version's bytes are free is room enough.
  local b3 = svcBodies(3)
  b3["/usr/lib/svc.lua"] = "return 3\n" .. FILLER
  D.put("/usr/repo", svc(3), b3)
  D.leave(4000)
  ok, why = D.upgrade("svc")
  test("one that fits in the old version's place is made" .. (ok and "" or ": " .. tostring(why)), true, ok)
  D.leave(nil)

  local b4 = svcBodies(4)
  D.put("/usr/repo", svc(4), b4)
  D.files["/usr/repo/svc/usr/lib/svc.lua"] = "return 'damaged'"
  ok, why = D.upgrade("svc")
  test("a damaged copy is refused", false, ok)
  has("...for its hash", why, "E-608")
  test("...and version 3 is still there", b3["/usr/lib/svc.lua"], D.files["/usr/lib/svc.lua"])
  D.files["/usr/repo/svc/usr/lib/svc.lua"] = nil
  ok, why = D.upgrade("svc")
  has("a copy with a file missing is refused", why, "E-604")
  test("...and version 3 is still installed", "3.0.0", (D.pkg.info("svc") or {}).version)

  -- One this machine cannot run. Only the install looked, after the old
  -- version had gone.
  local m5 = svc(5)
  m5.lua = "9.9"
  D.put("/usr/repo", m5, svcBodies(5))
  ok, why = D.upgrade("svc")
  test("a version for a newer Lua is refused", false, ok)
  has("...for that", why, "needs the Lua 9.9 architecture")
  test("...and version 3 is still installed", "3.0.0", (D.pkg.info("svc") or {}).version)
  test("...with its files", b3["/usr/lib/svc.lua"], D.files["/usr/lib/svc.lua"])
end

print()
print("-- a chain that fails --")
do
  local D = machine()
  D.put("/usr/repo", lib("chc"))
  D.put("/usr/repo", lib("chb", { { name = "chc" } }))
  D.put("/usr/repo", lib("cha", { "chb" }))
  D.files["/usr/repo/cha/usr/lib/cha.lua"] = nil
  local ok = D.installByName("cha")
  test("the last one's failure fails the install", false, ok)
  test("...and nothing of the chain stays", "", D.find("/ch"))
  test("...or is listed", nil, D.pkg.info("chc"))
end

print()
print("-- what holds a package --")
do
  local D = machine()
  D.put("/usr/repo", lib("printer"))
  D.put("/usr/repo", lib("write", { "printer" }))
  D.put("/usr/repo", lib("newer", { "printer >=1.0" }))
  D.put("/usr/repo", lib("maybe", { { name = "printer", optional = true } }))
  D.put("/usr/repo", lib("tape", nil, { provides = { "tape-storage" } }))
  D.put("/usr/repo", lib("backup", { "tape-storage" }))
  assert(D.installByName("write"))
  local ok, why = D.uninstall("printer")
  test("a requirement written as a string holds it", false, ok)
  has("...and is named", why, "write")
  assert(D.uninstall("write"))
  assert(D.installByName("newer"))
  test("...with a version too", false, (D.uninstall("printer")))
  assert(D.uninstall("newer"))
  assert(D.installByName("maybe"))
  test("an optional one does not", true, (D.uninstall("printer")))
  assert(D.install("tape")); assert(D.install("backup"))
  ok, why = D.uninstall("tape")
  test("nor may the one package that provides what another needs go", false, ok)
  has("...named again", why, "backup")
end

print()
print("-- uninstalling a service --")
do
  local D = machine()
  D.put("/usr/repo", svc(1), svcBodies(1))
  assert(D.install("svc"))
  test("it ships disabled", "/etc/rc.d/svc.disabled", D.find("svc.disabled"))
  assert(D.rc.start("svc"))
  test("(it runs)", 1, D.world.ran)
  assert(D.uninstall("svc"))
  test("uninstall stops it", 1, D.world.stopped)
  local listed
  for _, s in ipairs(D.rc.list()) do if s.name == "svc" then listed = s.running and "running" or "stopped" end end
  test("...and `service list` has no such service", nil, listed)
  test("nothing of it is left", "", D.find("svc"))

  assert(D.install("svc"))
  assert(D.uninstall("svc"))
  test("nor is its marker when it was never started", "", D.find("svc"))

  D.put("/usr/repo", { name = "stuck", version = "1.0.0", kind = "service", files = { "/etc/rc.d/stuck.lua" },
    service = { defaultState = "enabled" } },
    { ["/etc/rc.d/stuck.lua"] = "return { start = function() end, stop = function() error('busy', 0) end }" })
  assert(D.install("stuck"))
  assert(D.rc.start("stuck"))
  local said = D.shell("uninstall", "stuck")
  test("one that will not stop is still uninstalled", nil, D.pkg.info("stuck"))
  has("...and `pkg uninstall` says it runs on", said, "stuck would not stop")

  -- An upgrade is not an uninstall: the operator restarts it when it suits.
  D.world.stopped = 0
  assert(D.install("svc")); assert(D.rc.start("svc"))
  D.put("/usr/repo", svc(2), svcBodies(2))
  assert(D.upgrade("svc"))
  test("an upgrade leaves it running", 0, D.world.stopped)
  test("...and starting at boot", "", D.find("svc.disabled"))
end

do
  --! "service start rshd" finds 20-rshd, TOS's own remote shell, which ships
  --! switched off. A package may have a service of the short name.
  local D = machine()
  D.fs.writeFile("/etc/rc.d/20-svc.lua", "return { start = function() world.own = 'on' end, stop = function() end }")
  D.fs.writeFile("/etc/rc.d/20-svc.disabled", "1")
  D.rc.runAll()
  D.put("/usr/repo", svc(1), svcBodies(1))
  assert(D.install("svc"))
  assert(D.uninstall("svc"))
  test("uninstalling one starts no other service", nil, D.world.own)
  test("...and leaves its marker", "/etc/rc.d/20-svc.disabled", D.find("svc.disabled"))
end

print()
print("-- a disk made from what is installed --")
do
  local D = machine()
  -- An OPPM repository: one programs.cfg, the files where it says.
  D.fs.writeFile("/usr/repo/hello/master/hello.lua", "return 'hello'")
  D.fs.writeFile("/usr/repo/programs.cfg",
    '{ ["hello"] = { files = { ["hello/master/hello.lua"] = "/bin" }, description = "says hello" } }')
  assert(D.installByName("hello", { allowUnverified = true }))
  test("(it came by programs.cfg)", "return 'hello'", D.files["/usr/bin/hello.lua"])
  D.fs.makeDirectory("/mnt/disk")
  local ok, sum = D.pkg.exportDisk("/mnt/disk", { session = D.root })
  test("make-disk works", true, ok)
  test("...with nothing to warn of", "", table.concat(sum.problems, "; "))
  assert(D.uninstall("hello"))
  D.files["/usr/repo/programs.cfg"] = nil
  local why
  ok, why = D.pkg.install("/mnt/disk/hello", { session = D.root, allowUnverified = true })
  test("...and its disk can be installed from" .. (ok and "" or ": " .. tostring(why)), true, ok)
  test("...the file and all", "return 'hello'", D.files["/usr/bin/hello.lua"])

  D.put("/usr/repo", lib("solid"))
  assert(D.install("solid"))
  D.files["/usr/lib/solid.lua"] = "return 'patched'"
  ok, sum = D.pkg.exportDisk("/mnt/disk", { session = D.root, only = { "solid" } })
  has("a program that is not as it was installed is a warning, not a success",
    table.concat(sum.problems, "; "), "/usr/lib/solid.lua")
end

print()
print("-- a folder that cannot be listed is not an empty one --")
do
  --! A listing that failed (a machine short of memory, a share of another
  --! machine) is an empty table and a reason. Only the table was looked at, so
  --! an uninstall took the folder for one it had emptied, and OpenComputers
  --! removes a folder with everything in it.
  local D = machine()
  D.put("/usr/repo", { name = "app", version = "1.0.0", kind = "lib" },
    { ["/usr/modules/shared/app.lua"] = "return 1" })
  assert(D.install("app"))
  D.fs.writeFile("/usr/modules/shared/mine.txt", "somebody's own")
  local list = D.disk.list
  D.disk.list = function(p)
    if p:find("shared", 1, true) then error("not enough memory", 0) end
    return list(p)
  end
  test("the uninstall works", true, (D.uninstall("app")))
  D.disk.list = list
  test("...and what else is in the folder is still there", "somebody's own",
    D.files["/usr/modules/shared/mine.txt"])
end

print()
print(string.format("Results: %d passed, %d failed", passed, failed))
if failed > 0 then print("*** TESTS FAILED ***"); os.exit(1) end
print("All tests passed.")
