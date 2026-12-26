-- ╔══════════════════════════════════════════════════════════════╗
-- ║  Regression Test: a disk goes by the name `df` shows for it    ║
-- ║                                                                ║
-- ║  `df` says /mnt/disk_5e55. `jbod create`, `overlay on` and      ║
-- ║  `mount` wanted the start of the address or the label, and      ║
-- ║  answered that there was no such disk; `umount` and `disk       ║
-- ║  eject` took the path and not the name. And `df` cut a mount    ║
-- ║  point at 16 characters, so a disk called Optional Utilities    ║
-- ║  was shown under a name nothing could take.                     ║
-- ║                                                                ║
-- ║  Types at a real seat (fixture_shell.lua).                      ║
-- ╚══════════════════════════════════════════════════════════════╝
-- Run: lua usr/lib/tests/test_disk_names.lua   (from TOS-Dev)

local passed, failed = 0, 0
local function test(name, cond, detail)
  if cond then passed = passed + 1; print("  PASS: " .. name)
  else
    failed = failed + 1
    print("  FAIL: " .. name .. (detail ~= nil and ("  (" .. tostring(detail) .. ")") or ""))
  end
end
local function has(s, w) return tostring(s):find(w, 1, true) ~= nil end

local here = ((arg and arg[0]) or ""):gsub("[^/\\]*$", "")
local bench = dofile(here .. "fixture_shell.lua")

--- A root seat with three disks beside the boot disk: one with no label, two
--- with the same one.
local function seat()
  local disks = {}
  local function disk(addr, label)
    local d = bench.newDisk({ address = addr })
    d.getLabel = function() return label end
    disks[addr] = d
    return d
  end
  local b = bench.new({ user = "root", before = function(B)
    disk("5e550000-1", nil); disk("77aa0000-2", "Optional Utilities"); disk("88bb0000-3", "Optional Utilities")
    assert(B.fs.mount("/mnt/disk_5e55", disks["5e550000-1"]))
    assert(B.fs.mount("/mnt/Optional Utilities", disks["77aa0000-2"]))
    assert(B.fs.mount("/mnt/Optional Utilities_88bb", disks["88bb0000-3"]))
    B.disk.address = "b0070000-0"
    disks[B.disk.address] = B.disk
    local jb = require("kernel.jbod")
    local component = require("component")
    local list, proxy = component.list, component.proxy
    component.list = function(kind, exact)
      if kind ~= "filesystem" then return list(kind, exact) end
      local names, i = {}, 0
      for addr in pairs(disks) do names[#names + 1] = addr end
      return function() i = i + 1; return names[i] end
    end
    component.proxy = function(addr) return disks[addr] or proxy(addr) end
    _G._TOS.jbod, _G._TOS.bootAddr = jb, B.disk.address
    B.K.getJBOD = function() return jb end
  end })
  b.disks = disks
  return b
end
local function mountOf(b, mp)
  for _, m in ipairs(b.fs.mounts()) do if m.mountPoint == mp then return m end end
end
local function pool(b)
  local cfg = b.disk.data("/etc/jbod.cfg")
  local ok, t = pcall(require("kernel.serialize").decode, cfg or "")
  return ok and t and t.pools[1] and table.concat(t.pools[1].members, " ") or nil
end

print("=== df shows the whole name ===")
do
  local out = seat().cmd("df")
  test("a long mount point is not cut", has(out, "/mnt/Optional Utilities_88bb "), out)
  test("...and the numbers still follow it", out:match("/mnt/disk_5e55%s+%d") ~= nil, out)
end

print("=== jbod create ===")
for _, name in ipairs({ "disk_5e55", "/mnt/disk_5e55", "/mnt/disk_5e55/", "5e55" }) do
  local b = seat()
  local out = b.cmd("jbod create /mnt/pool " .. name .. ' "/mnt/Optional Utilities"')
  test("takes " .. name, pool(b) == "5e550000-1 77aa0000-2", tostring(pool(b)) .. " " .. out)
end
do
  local b = seat()
  local out = b.cmd('jbod create /mnt/pool "Optional Utilities" disk_5e55')
  test("a label two disks have is still refused", pool(b) == nil and has(out, "ambiguous label"), out)
  out = b.cmd('jbod create /mnt/pool "Optional Utilities_88bb"')
  test("...and the name of the one mounted second is not", pool(b) == "88bb0000-3", out)
  out = b.cmd("jbod create /mnt/two /mnt/pool disk_5e55")
  test("a pool is not a disk to put in a pool", has(out, "is a pool") and mountOf(b, "/mnt/two") == nil, out)
  out = b.cmd("jbod create /mnt/two disk_5e55 5e55")
  test("the same disk twice is refused", has(out, "same disk twice") and mountOf(b, "/mnt/two") == nil, out)
  out = b.cmd("jbod create /mnt/two disk_9999")
  test("a disk that is not there is named", has(out, "disk_9999"), out)
  _G._TOS.overlay = { disk = "77aa0000-2" }
  out = b.cmd("jbod create /mnt/two disk_5e55 77aa")
  _G._TOS.overlay = nil
  test("the disk under the overlay is refused, second or not", has(out, "overlay's writes")
    and mountOf(b, "/mnt/two") == nil, out)
  out = b.cmd("jbod destroy pool")
  test("jbod destroy takes the pool's name", mountOf(b, "/mnt/pool") == nil and pool(b) == nil, out)
end

print("=== overlay on ===")
for _, name in ipairs({ "disk_5e55", "/mnt/disk_5e55", "5e55" }) do
  local b = seat()
  local out = b.cmd("overlay on " .. name)
  test("takes " .. name, has(out, "writes land on 5e550000"), out)
end
do
  local out = seat().cmd('overlay on "Optional Utilities"')
  test("a label two disks have is refused", has(out, "Several disks match"), out)
end

print("=== mount, umount, disk ===")
do
  local b = seat()
  local out = b.cmd("mount disk_5e55 /mnt/again")
  local m = mountOf(b, "/mnt/again")
  test("mount takes it", m and m.address == "5e550000-1", out)
  b.cmd("umount again")
  out = b.cmd("mount disk_5e55")
  test("without a place for it, it says that one is needed", has(out, "mount disk_5e55 /mnt/"), out)
  b.cmd("umount disk_5e55")
  out = b.cmd("mount disk_5e55 /mnt/disk_5e55")
  m = mountOf(b, "/mnt/disk_5e55")
  test("an unmounted disk still goes by the name df had for it", m and m.address == "5e550000-1", out)
  b.cmd("umount again")
  test("umount takes the name alone", mountOf(b, "/mnt/again") == nil)
  b.cmd("umount /mnt/disk_5e55")
  test("...and the path, as before", mountOf(b, "/mnt/disk_5e55") == nil)
  out = b.cmd('disk info "Optional Utilities"')
  test("disk info takes the name", has(out, "Mount: /mnt/Optional Utilities"), out)
  out = b.cmd('disk eject "Optional Utilities"')
  test("disk eject takes the name", has(out, "Ejected") and mountOf(b, "/mnt/Optional Utilities") == nil, out)
end

print()
print(string.format("Results: %d passed, %d failed", passed, failed))
if failed > 0 then print("*** TESTS FAILED ***"); os.exit(1)
else print("All tests passed."); return true end
