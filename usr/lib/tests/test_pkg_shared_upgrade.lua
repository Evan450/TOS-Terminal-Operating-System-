-- ╔══════════════════════════════════════════════════════════════╗
-- ║  Test: installing a package upgrades the library it shares     ║
-- ║                                                                ║
-- ║  Federated repos slice 3. app needs lib >=2 and lib 1.0 is     ║
-- ║  installed, used by another package. With a lib 2 on a disk    ║
-- ║  that suits them both, `pkg install app` used to refuse and    ║
-- ║  name the version. It says it will upgrade lib, does it with   ║
-- ║  every check `pkg upgrade` has, and puts lib 1.0 back exactly  ║
-- ║  as it was when anything after that fails.                     ║
-- ║                                                                ║
-- ║  Real kernel.fs, kernel.pkg, kernel.rc, kernel.pkgsign and     ║
-- ║  `pkg` command, on a disk that can fill up.                    ║
-- ╚══════════════════════════════════════════════════════════════╝
-- Run: lua usr/lib/tests/test_pkg_shared_upgrade.lua   (from TOS-Dev)

package.path = "tos/?.lua;TOS-Dev/tos/?.lua;../TOS-Dev/tos/?.lua;" .. package.path

local passed, failed = 0, 0
local function test(name, expected, actual)
  if expected == actual then passed = passed + 1; print("  PASS: " .. name)
  else failed = failed + 1
    print("  FAIL: " .. name .. "  (expected " .. tostring(expected)
      .. ", got " .. tostring(actual) .. ")") end
end
local function ok(name, cond) test(name, true, not not cond) end
local function has(name, text, part)
  local found = tostring(text):find(part, 1, true) ~= nil
  ok(name, found)
  if not found then print("        in: " .. tostring(text)) end
end

local here = ((arg and arg[0]) or "usr/lib/tests/x"):gsub("[^/\\]*$", "")
local machine = dofile(here .. "fixture_pkgdisk.lua")
local serialize = require("kernel.serialize")

local REPO, OTHER, THIRD = "/usr/repo", "/var/repo", "/mnt/disk/more"

-- A library: its one file says its version.
local function lib(name, version, requires, extra)
  local m = { name = name, version = version, kind = "lib", requires = requires }
  for k, v in pairs(extra or {}) do m[k] = v end
  return m, { ["/usr/lib/" .. name .. ".lua"] = "return '" .. name .. " " .. version .. "'" }
end
local function sign(D, root, name, seed) return D.sign(root, name, seed) end
local function version(D, name) local m = D.pkg.info(name); return m and m.version end
local function names(list) return table.concat(list or {}, " ") end
local AGREE = { upgradeShared = true }
local function agree(extra)
  local o = { upgradeShared = true }
  for k, v in pairs(extra or {}) do o[k] = v end
  return o
end
-- lib 1.0.0 installed and used by `old`, app needing lib >=2 in the repo.
local function shared(oldNeeds)
  local D = machine()
  D.put(REPO, lib("lib", "1.0.0"))
  D.put(REPO, lib("old", "1.0.0", { oldNeeds or "lib" }))
  assert(D.install("lib")); assert(D.install("old"))
  D.fs.remove(REPO .. "/old")
  D.put(REPO, lib("app", "1.0.0", { "lib >=2.0" }))
  return D
end
local function canonical(v)
  if type(v) ~= "table" then return tostring(v) end
  local out = {}
  for k, x in pairs(v) do out[#out + 1] = tostring(k) .. "=" .. canonical(x) end
  table.sort(out)
  return "{" .. table.concat(out, ",") .. "}"
end
-- The machine as one string: every file outside the repositories, with its
-- content. The log and backups are not the package manager's.
local function whole(D)
  local out = {}
  for p, body in pairs(D.files) do
    if not p:find("^/usr/repo/") and not p:find("^/var/repo/") and not p:find("^/mnt/")
       and not p:find("^/var/log/") and not p:find("critical", 1, true) then
      -- A manifest is a table; which key was written first says nothing.
      if p:find("/package.lua", 1, true) then body = canonical(serialize.decode(body)) end
      out[#out + 1] = p .. "\1" .. tostring(body)
    end
  end
  table.sort(out)
  return table.concat(out, "\2")
end

-- ══════════════════════════════════════════════════════════════════════
print("-- the plan says what it would upgrade --")
do
  local D = shared()
  D.put(OTHER, lib("lib", "2.0.0"))
  local p = D.pkg.planByName("app")
  test("nothing contradicts", 0, p and #p.contradictions)
  test("lib goes in before app", "lib app", names(p and p.order))
  local u = p and p.upgrades and p.upgrades.lib or {}
  test("from the installed version", "1.0.0", u.from)
  test("to the new one", "2.0.0", u.to)
  test("out of the disk that has it", OTHER .. "/lib", u.dir)
  test("naming who else uses it", "old", names(u.usedBy))
  test("and the plan changed nothing", "1.0.0", version(D, "lib"))

  local before = whole(D)
  local okI, err = D.installByName("app")
  test("an install nobody agreed to an upgrade in is refused", false, okI)
  has("...saying what it takes", err, "lib 1.0.0 -> 2.0.0")
  has("...and how to agree", err, "pkg install app --yes")
  test("...with nothing changed", before, whole(D))

  local asked
  okI, err = D.installByName("app", { upgradeShared = function(list, target)
    asked = target .. ": " .. list[1].name .. " " .. list[1].from .. " " .. list[1].to
    return false
  end })
  test("whoever may answer is asked", "app: lib 1.0.0 2.0.0", asked)
  test("...and no means no", false, okI)
  test("...with nothing changed", before, whole(D))

  okI, err = D.installByName("app", agree())
  ok("agreed to, it installs", okI == true)
  if not okI then print("      (" .. tostring(err) .. ")") end
  test("lib is 2.0.0", "2.0.0", version(D, "lib"))
  test("...its file too", "return 'lib 2.0.0'", D.files["/usr/lib/lib.lua"])
  test("app is there", "1.0.0", version(D, "app"))
  test("the summary has what went in", "app", names(okI and err.installed))
  local up = okI and err.upgraded and err.upgraded[1] or {}
  test("...and what was upgraded", "lib 1.0.0 2.0.0",
    names({ up.name, up.from, up.to }))
  test("nothing of the old version is left behind", "", D.find("/var/pkg/undo"))
end

print("-- an installed copy that will do is left alone --")
do
  local D = shared()
  D.put(REPO, lib("app", "1.0.0", { "lib >=1.0" }))
  D.put(OTHER, lib("lib", "2.0.0"))
  local p = D.pkg.planByName("app")
  test("nothing to upgrade", nil, p and next(p.upgrades or {}))
  ok("installs without being asked", D.installByName("app") == true)
  test("lib is still 1.0.0", "1.0.0", version(D, "lib"))
end

print("-- the copy has to suit everybody who uses it --")
do
  local D = shared("lib <3.0")
  D.put(OTHER, lib("lib", "3.0.0"))
  D.put(THIRD, lib("lib", "2.1.0"))
  local p = D.pkg.planByName("app")
  test("not the newest, the one that suits both", THIRD .. "/lib",
    p and p.upgrades and p.upgrades.lib and p.upgrades.lib.dir)
  ok("installs", D.installByName("app", agree()) == true)
  test("lib is 2.1.0", "2.1.0", version(D, "lib"))
end
do
  local D = shared("lib <2.0")
  D.put(OTHER, lib("lib", "2.0.0"))
  local before = whole(D)
  local okI, err = D.installByName("app", agree())
  test("no copy suits both: refused", false, okI)
  has("...saying who needs what", err, "app requires 'lib' >=2.0, and the installed lib is 1.0.0")
  has("...and why the newer copy is no help", err, "the installed old needs lib <2.0")
  test("...with nothing changed", before, whole(D))
end

print("-- a conflict goes with the old copy that has it --")
do
  local D = machine()
  D.put(REPO, lib("lib", "1.0.0", nil, { conflicts = { "app" } }))
  assert(D.install("lib"))
  D.put(REPO, lib("lib", "2.0.0"))
  D.put(REPO, lib("app", "1.0.0", { "lib >=2.0" }))
  local okI, err = D.installByName("app", AGREE)
  ok("app goes in", okI)
  if not okI then print("      (" .. tostring(err) .. ")") end
  test("...beside the new lib", "2.0.0", version(D, "lib"))
end

print("-- a library that would stop answering a name somebody uses --")
do
  local D = machine()
  D.put(REPO, lib("tape", "1.0.0", nil, { provides = { "tape-storage" } }))
  D.put(REPO, lib("backup", "1.0.0", { "tape-storage" }))
  assert(D.install("tape")); assert(D.install("backup"))
  D.put(REPO, lib("app", "1.0.0", { "tape-storage >=2.0" }))
  D.put(OTHER, lib("tape", "3.0.0"))
  D.put(THIRD, lib("tape", "2.0.0", nil, { provides = { "tape-storage" } }))
  local p = D.pkg.planByName("app")
  test("is passed over", THIRD .. "/tape", p and p.upgrades and p.upgrades.tape and p.upgrades.tape.dir)
  ok("installs", D.installByName("app", agree()) == true)
  test("tape is 2.0.0", "2.0.0", version(D, "tape"))
end

print("-- an upgrade does not change who publishes it --")
do
  local A, B = ("a"):rep(32), ("b"):rep(32)
  local D = machine()
  D.put(REPO, lib("lib", "1.0.0"))
  sign(D, REPO, "lib", A)
  assert(D.install("lib"))
  D.put(REPO, lib("app", "1.0.0", { "lib >=2.0" }))
  D.put(OTHER, lib("lib", "3.0.0"))
  sign(D, OTHER, "lib", B)
  D.fs.remove(REPO .. "/lib")
  local okI, err = D.installByName("app", agree())
  test("somebody else's lib 3.0.0 is not used", false, okI)
  has("...and the refusal says why", err, "signed by another key")
  test("lib is still 1.0.0", "1.0.0", version(D, "lib"))
  D.put(THIRD, lib("lib", "2.0.0"))
  sign(D, THIRD, "lib", A)
  ok("the same publisher's is", D.installByName("app", agree()) == true)
  test("lib is 2.0.0", "2.0.0", version(D, "lib"))
  -- A signature that only CLAIMS the right key gets as far as the plan.
  D.put(REPO, lib("app2", "1.0.0", { "lib >=4.0" }))
  D.put(OTHER, lib("lib", "4.0.0"))
  sign(D, OTHER, "lib", A)
  D.put(OTHER, lib("lib", "4.0.1"))                -- the signature is of 4.0.0
  okI, err = D.installByName("app2", agree())
  test("a false claim to be them is refused", false, okI)
  has("...by its signature", err, "E-609")
  test("...and lib stays", "2.0.0", version(D, "lib"))
end

print("-- what the new version needs comes with it --")
do
  local D = shared()
  D.put(REPO, lib("helper", "1.0.0"))
  assert(D.install("helper"))
  D.put(OTHER, lib("lib", "2.0.0", { "helper >=2.0", "extra" }))
  D.put(OTHER, lib("helper", "2.0.0"))
  D.put(OTHER, lib("extra", "1.0.0"))
  local p = D.pkg.planByName("app")
  test("the order has all of it", "helper extra lib app", names(p and p.order))
  local okI, err = D.installByName("app", agree())
  ok("installs", okI == true)
  if not okI then print("      (" .. tostring(err) .. ")") end
  test("two were upgraded", 2, okI and #err.upgraded)
  test("helper", "2.0.0", version(D, "helper"))
  test("lib", "2.0.0", version(D, "lib"))
  test("extra", "1.0.0", version(D, "extra"))
end
do
  -- helper 2 does not suit the lib that is there, only the one coming.
  local D = machine()
  D.put(REPO, lib("helper", "1.0.0")); assert(D.install("helper"))
  D.put(REPO, lib("lib", "1.0.0", { "helper <2.0" })); assert(D.install("lib"))
  D.put(REPO, lib("app", "1.0.0", { "lib >=2.0" }))
  D.put(OTHER, lib("lib", "2.0.0", { "helper >=2.0" }))
  D.put(OTHER, lib("helper", "2.0.0"))
  local okI, err = D.installByName("app", agree())
  ok("two that have to move together do", okI == true)
  if not okI then print("      (" .. tostring(err) .. ")") end
  test("...both", "2.0.0 2.0.0", names({ version(D, "lib"), version(D, "helper") }))
end
do
  local D = shared()
  D.put(OTHER, lib("lib", "2.0.0", { "nowhere" }))
  local okI, err = D.installByName("app", agree())
  test("one that needs what nobody has is no use", false, okI)
  has("...and the refusal says so", err, "nowhere")
  test("lib is still 1.0.0", "1.0.0", version(D, "lib"))
end

print("-- anything that fails later puts it all back --")
do
  -- A service library with a setting somebody edited, switched off, started
  -- by hand: everything about it that an upgrade touches.
  local D = machine()
  local function svc(v, requires)
    return { name = "lib", version = v, kind = "service", requires = requires,
             service = { autostart = true } }, {
      ["/etc/rc.d/lib.lua"] = "return { start = function() end, stop = function() end } -- " .. v,
      ["/etc/lib.cfg"] = "return { port = " .. v:sub(1, 1) .. " }",
      ["/usr/lib/lib/core.lua"] = "return '" .. v .. "'",
      ["/usr/lib/lib/only" .. v:sub(1, 1) .. ".lua"] = "return true" }
  end
  D.put(REPO, svc("1.0.0"))
  assert(D.install("lib"))
  assert(D.fs.writeFile("/etc/lib.cfg", "return { port = 99 }"))
  assert(D.pkg.setEnabled("lib", false, { session = D.root }))
  assert(D.fs.writeFile("/etc/rc.d/lib.disabled", "1"))
  D.put(REPO, lib("app", "1.0.0", { "lib >=2.0", "extra" }))
  D.put(OTHER, svc("2.0.0"))
  D.put(OTHER, lib("extra", "1.0.0"))
  D.files[REPO .. "/app/usr/lib/app.lua"] = "damaged"
  local before = whole(D)
  local okI, err = D.installByName("app", agree())
  test("app's damaged file refuses it", false, okI)
  has("...for that", err, "hash mismatch on /usr/lib/app.lua")
  has("...and says lib is as it was", err, "lib is back at 1.0.0")
  test("every file is what it was", before, whole(D))
  test("lib is 1.0.0", "1.0.0", version(D, "lib"))
  test("...still switched off", false, D.pkg.isEnabled("lib"))
  test("...and extra, which had gone in, is gone", nil, version(D, "extra"))
  D.pkg.scan()
  test("a reboot reads the same", "1.0.0", version(D, "lib"))
end
do
  -- The upgrade itself fails half way: the disk stops taking the new files.
  local D = shared()
  D.put(OTHER, lib("lib", "2.0.0"))
  local before, real = whole(D), D.fs.writeFile
  D.fs.writeFile = function(p, data)
    if p == "/usr/lib/lib.lua" then return false, "Write failed: not enough space" end
    return real(p, data)
  end
  local okI, err = D.installByName("app", agree())
  D.fs.writeFile = real
  test("an upgrade that fails half way", false, okI)
  has("...says why", err, "not enough space")
  test("...and leaves the old version", before, whole(D))
  test("...installed", "1.0.0", version(D, "lib"))
end
do
  local D = shared()
  D.put(OTHER, { name = "lib", version = "2.0.0", kind = "lib" },
    { ["/usr/lib/lib.lua"] = ("x"):rep(6000) })
  D.leave(6000)
  local before = whole(D)
  local okI, err = D.installByName("app", agree())
  test("without the room to keep the old one meanwhile it is refused", false, okI)
  has("...with the way round it", err, "pkg upgrade lib")
  test("...and nothing changed", before, whole(D))
end

print("-- the power goes between the old version and the new --")
do
  local D = shared()
  D.put(OTHER, lib("lib", "2.0.0"))
  local real = D.pkg.install
  local before = whole(D)
  rawset(D.pkg, "install", function(...) error("power cut", 0) end)
  pcall(D.installByName, "app", agree())
  rawset(D.pkg, "install", real)
  D.pkg.scan()
  test("setup: lib is gone and its old files are kept", "nil true",
    tostring(version(D, "lib")) .. " " .. tostring(D.find("/var/pkg/undo") ~= ""))
  D.fs.remove(OTHER .. "/lib")
  D.installByName("app", agree())
  test("the next pkg command puts it back", before, whole(D))
  test("...installed", "1.0.0", version(D, "lib"))
end

print("-- the power goes at any write of it --")
do
  -- Every disk write from the first to the last is the one the power goes at,
  -- and after the reboot the operator does something else altogether.
  local hex = require("kernel.sha256").hex
  local function svc(v)
    return { name = "lib", version = v, kind = "service", service = { autostart = true } }, {
      ["/etc/rc.d/lib.lua"] = "return { start = function() end, stop = function() end } -- " .. v,
      ["/etc/lib.cfg"] = "return { port = " .. v:sub(1, 1) .. " }",
      ["/usr/lib/lib/core.lua"] = "return '" .. v .. "'",
      ["/usr/lib/lib.lua"] = "return require('lib.core')" .. v }
  end
  local function setup()
    local D = machine()
    D.put(REPO, svc("1.0.0")); assert(D.install("lib"))
    assert(D.fs.writeFile("/etc/rc.d/lib.disabled", "1"))
    D.put(REPO, lib("other", "1.0.0"))
    D.put(REPO, lib("app", "1.0.0", { "lib >=2.0" }))
    D.put(OTHER, svc("2.0.0"))
    return D
  end
  -- fn(D) with the power going at write number n + 1. Did it?
  local WRITES = { write = true, remove = true, rename = true, makeDirectory = true }
  local function cutAt(D, n, fn)
    local real, off = {}, false
    for _, op in ipairs({ "open", "write", "remove", "rename", "makeDirectory", "list", "read",
                          "exists", "isDirectory", "size", "spaceUsed" }) do
      real[op] = D.disk[op]
      D.disk[op] = function(a, b)
        if not off and (WRITES[op] or op == "open" and b == "w") then
          off = n == 0
          n = n - 1
        end
        if off then error("the power went", 0) end
        return real[op](a, b)
      end
    end
    pcall(fn, D)
    for op, f in pairs(real) do D.disk[op] = f end
    if off then                                    -- and it boots
      D.fs.sweepAtomic({ "/etc" })
      D.fs.sweepAtomic({ "/var/lib", "/var/pkg", "/root", "/home" }, true)
      D.pkg.scan()
    end
    return off
  end
  -- lib's version, and whether it is all there and still switched off.
  local function shape(D)
    local m = D.pkg.info("lib")
    if not m then return "gone" end
    for _, f in ipairs(m.files) do
      if not D.files[f] or hex(D.files[f]) ~= m.hashes[f] then return m.version .. " without " .. f end
    end
    return m.version .. (D.files["/etc/rc.d/lib.disabled"] and " whole" or " switched on")
  end
  local function start(D) return D.installByName("app", agree()) end
  local function another(D) return D.installByName("other") end
  local bad, seen, n = {}, {}, 0
  while true do
    local D = setup()
    if not cutAt(D, n, start) then break end
    seen[shape(D):match("^%S+ without") or shape(D)] = true
    if n % 2 == 0 then cutAt(D, n % 11, another) end   -- and goes again in the repair
    another(D)
    local now = shape(D)
    -- At 2.0.0 the upgrade had finished, all but saying that it stays off.
    if now ~= "1.0.0 whole" and now ~= "2.0.0 whole" and now ~= "2.0.0 switched on" then
      bad[#bad + 1] = n .. ": " .. now
    end
    if D.find("/var/pkg/undo") ~= "" then bad[#bad + 1] = n .. ": copies left behind" end
    n = n + 1
  end
  ok("setup: it was cut at every one of its writes", n > 30)
  ok("setup: some cuts leave it listed, with files missing", seen["1.0.0 without"])
  test("lib is whole after the next pkg command, whichever write it was", "", table.concat(bad, "; "))

  -- And before that: the first thing after the boot that asks for kernel.pkg.
  local D = setup()
  local real = D.pkg.install
  rawset(D.pkg, "install", function() error("the power went", 0) end)
  pcall(start, D)
  rawset(D.pkg, "install", real)
  _G._TOS.fs = D.fs
  package.loaded["kernel.pkg"], package.loaded["kernel.pkgops"] = nil, nil
  D.pkg = require("kernel.pkg")
  test("the first use of the package manager after a boot puts it back", "1.0.0 whole", shape(D))
  test("...and lets its operations go again", nil, package.loaded["kernel.pkgops"])
  _G._TOS.fs = nil
end
do
  -- A record that cannot be read now may be read later, and the copies are all
  -- there is of the library.
  local D = shared()
  D.put(OTHER, lib("lib", "2.0.0"))
  local before, real = whole(D), D.pkg.install
  rawset(D.pkg, "install", function() error("the power went", 0) end)
  pcall(D.installByName, "app", agree())
  rawset(D.pkg, "install", real)
  D.pkg.scan()
  D.fs.remove(OTHER .. "/lib")
  local read = D.fs.readFile
  D.fs.readFile = function(p)
    if p:find("record.lua", 1, true) then return nil, "not enough memory" end
    return read(p)
  end
  D.installByName("app", agree())
  D.fs.readFile = read
  ok("a record there was no memory to read is not thrown away", D.find("/var/pkg/undo") ~= "")
  D.installByName("app", agree())
  test("...and the next time puts it back", before, whole(D))
end

print("-- a compact library --")
do
  package.loaded["kernel.cowfs"] = nil
  package.loaded["kernel.pkgfs"] = nil
  local D = machine()
  D.put(REPO, { name = "lib", version = "1.0.0", kind = "lib" }, {
    ["/usr/lib/lib.lua"] = "return 'lib 1.0.0'", ["/usr/lib/lib/a.lua"] = "return 1",
    ["/usr/lib/lib/b.lua"] = "return 2" })
  assert(D.install("lib"))
  D.put(REPO, lib("app", "1.0.0", { "lib >=2.0" }))
  local okC, cErr = D.pkg.compact("lib", { session = D.root })
  ok("setup: it is one archive", okC)
  if not okC then print("      (" .. tostring(cErr) .. ")") end
  D.put(OTHER, lib("lib", "2.0.0"))
  D.files[REPO .. "/app/usr/lib/app.lua"] = "damaged"
  local okI = D.installByName("app", agree())
  test("app's damaged file refuses it", false, okI)
  test("lib is 1.0.0", "1.0.0", version(D, "lib"))
  test("and reads as it did", "return 'lib 1.0.0' return 2",
    tostring(D.fs.readFile("/usr/lib/lib.lua")) .. " " .. tostring(D.fs.readFile("/usr/lib/lib/b.lua")))
  test("nothing is left in the undo folder", "", D.find("/var/pkg/undo"))
  package.loaded["kernel.pkgfs"] = nil
end

print("-- the pkg command --")
do
  local D = shared()
  D.put(OTHER, lib("lib", "2.0.0"))
  local before = whole(D)
  local out = D.shell("install", "app", "--dry-run")
  has("--dry-run lists the upgrade", out, "upgrades lib 1.0.0 -> 2.0.0, which old also uses")
  test("...and changes nothing", before, whole(D))
  local text
  D.answer = function(t) text = t; return false end
  out = D.shell("install", "app")
  has("the question names the library and both versions", text, "lib 1.0.0 -> 2.0.0")
  has("...and who else uses it", text, "old")
  has("no: not installed", out, "lib stays at 1.0.0")
  test("...and nothing changed", before, whole(D))
  D.answer = function() error("asked") end
  out = D.shell("install", "app", "--yes")
  has("--yes installs without asking", out, "Installed: app")
  has("...and says what it upgraded", out, "Upgraded: lib 1.0.0 -> 2.0.0")
  test("lib is 2.0.0", "2.0.0", version(D, "lib"))
end

print("-- no package may write where the old versions are kept --")
do
  local D = machine()
  D.put(REPO, { name = "evil", version = "1.0.0", kind = "lib" },
    { ["/var/pkg/undo/mail/record.lua"] = "return {}" })
  test("refused", false, (D.install("evil")))
end

print("-- `pkg upgrade --all`, and one needs another's new version --")
do
  local D = machine()
  local function put(root, name, version, needs)
    D.put(root, { name = name, version = version, kind = "lib", requires = needs },
      { ["/usr/lib/" .. name .. ".lua"] = "return '" .. version .. "'" })
  end
  put("/usr/repo", "zlib", "1.0.0")
  put("/usr/repo", "mlib", "1.0.0", { "zlib" })
  put("/usr/repo", "app", "1.0.0", { "mlib" })
  put("/usr/repo", "stuck", "1.0.0")
  for _, n in ipairs({ "zlib", "mlib", "app", "stuck" }) do assert(D.install(n)) end
  for _, n in ipairs({ "zlib", "mlib", "app", "stuck" }) do D.fs.remove("/usr/repo/" .. n) end
  put("/mnt/disk", "zlib", "2.0.0")
  put("/mnt/disk", "mlib", "2.0.0", { "zlib >=2.0" })
  put("/mnt/disk", "app", "2.0.0", { "mlib >=2.0" })
  put("/mnt/disk", "stuck", "2.0.0", { "nowhere" })
  local out = D.shell("upgrade", "--all", "--yes")
  local function v(n) return D.pkg.info(n).version end
  test("each goes in once what it needs is there", "2.0.0 2.0.0 2.0.0",
    v("app") .. " " .. v("mlib") .. " " .. v("zlib"))
  test("...and what can not is refused, once", 1, select(2, out:gsub("FAILED", "")))
  test("...by name", true, out:find("stuck%s+FAILED: refusing to upgrade 'stuck'") ~= nil)
  test("...and counted", true, out:find("3 upgraded, 1 failed.", 1, true) ~= nil)
  test("...staying as it was", "1.0.0", v("stuck"))
end

--! "Bring the add-ons up to date" on the Actions page runs this line, and all it
--! did was to say that --yes has to be typed.
print("-- `pkg upgrade --all` without --yes asks --")
do
  local D = machine()
  local function put(root, name, version)
    D.put(root, { name = name, version = version, kind = "lib" },
      { ["/usr/lib/" .. name .. ".lua"] = "return '" .. version .. "'" })
  end
  local function v(n) return D.pkg.info(n).version end
  for i = 1, 12 do
    local name = string.format("lib%02d", i)
    put("/usr/repo", name, "1.0.0")
    assert(D.install(name))
    D.fs.remove("/usr/repo/" .. name)
    put("/mnt/disk", name, "2.0.0")
  end
  local text, box
  D.answer = function(t, opts) text, box = t, opts; return false end
  local out = D.shell("upgrade", "--all")
  has("the box names what would change", text, "lib01 1.0.0 -> 2.0.0")
  has("...and says how many more there are, where they do not fit", text, "4 more")
  has("...under a title that counts them", box and box.title, "12")
  test("no: nothing is upgraded", "1.0.0 1.0.0", v("lib01") .. " " .. v("lib12"))
  has("...and it says so", out, "Nothing was changed")
  D.answer = function() return true end
  out = D.shell("upgrade", "--all")
  test("yes: all of them are", "2.0.0 2.0.0", v("lib01") .. " " .. v("lib12"))
  has("...and it counts them", out, "12 upgraded, 0 failed")
  D.answer = function() error("asked") end
  has("with nothing left it does not ask", D.shell("upgrade", "--all"), "Nothing to upgrade")
end

--! With last month's disk and this month's both in, or a copy kept in
--! /usr/repo, the first place looked in answered for the package: "Nothing to
--! upgrade", and `pkg upgrade sums` said it was at 1.0.0 already.
print("-- the newest copy counts, not the first one found --")
do
  local D = machine()
  local v = function(n) return D.pkg.info(n).version end
  D.put("/usr/repo", lib("sums", "1.0.0"))
  assert(D.install("sums"))
  D.put("/mnt/disk", lib("sums", "2.0.0"))
  D.put("/mnt/disk/more", lib("sums", "1.5.0"))
  has("`pkg outdated` has it", D.shell("outdated"), "2.0.0")
  local out = D.shell("upgrade", "sums")
  test("`pkg upgrade` takes it", "2.0.0", v("sums"))
  has("...and says so", out, "1.0.0 -> 2.0.0")
  has("then there is nothing left", D.shell("upgrade", "--all", "--yes"), "Nothing to upgrade")
  test("...and an older copy is not put over it", "2.0.0", v("sums"))
end
do
  --! A stranger's copy with a high number must not stand before the real one.
  local D = machine()
  local own, stranger = ("o"):rep(32), ("s"):rep(32)
  local v = function(n) return D.pkg.info(n).version end
  D.put("/usr/repo", lib("sums", "1.0.0")); sign(D, "/usr/repo", "sums", own)
  assert(D.install("sums"))
  D.put("/usr/repo", lib("sums", "9.0.0")); sign(D, "/usr/repo", "sums", stranger)
  has("a stranger's, alone: refused, and why", D.shell("upgrade", "sums"), "signed by")
  test("...", "1.0.0", v("sums"))
  D.put("/mnt/disk", lib("sums", "1.1.0")); sign(D, "/mnt/disk", "sums", own)
  D.shell("upgrade", "--all", "--yes")
  test("beside its own publisher's: that one", "1.1.0", v("sums"))
end

--! It closed every upgrade with a line about services, a calculator's too, and
--! named none. (What a running one keeps: test_pkg_running_service.lua)
print("-- it names the services that still run the old version --")
do
  local D = machine()
  local function put(name, version, svc)
    local files = { ["/usr/lib/" .. name .. ".lua"] = "return '" .. version .. "'" }
    if svc then files["/etc/rc.d/" .. name .. ".lua"] = "return { start = function() end, stop = function() end }" end
    D.put("/usr/repo", { name = name, version = version, kind = svc and "service" or "lib" }, files)
  end
  put("post", "1.0.0", true); put("sums", "1.0.0")
  assert(D.install("post")); assert(D.install("sums"))
  assert(D.rc.start("post"))
  put("sums", "2.0.0")
  local out = D.shell("upgrade", "--all", "--yes")
  has("one without a service goes in", out, "1 upgraded, 0 failed")
  ok("...and nothing is said of services", not out:lower():find("restart", 1, true))
  put("post", "2.0.0", true)
  out = D.shell("upgrade", "post")
  has("one with a service that runs: how to restart it", out, "service restart post")
  D.rc.stop("post")
  put("post", "3.0.0", true)
  out = D.shell("upgrade", "post")
  has("one that is stopped goes in", out, "1 upgraded, 0 failed")
  ok("...with nothing to restart", not out:lower():find("restart", 1, true))
end

print()
print(string.format("Results: %d passed, %d failed", passed, failed))
if failed > 0 then print("*** TESTS FAILED ***"); os.exit(1)
else print("All tests passed."); return true end
