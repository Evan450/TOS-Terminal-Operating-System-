-- SPDX-License-Identifier: GPL-3.0-or-later
-- Copyright (C) 2026 Discover! Interactive
-- ╔══════════════════════════════════════════════════════════════════╗
-- ║  Regression Test: a disk that is out is not written to elsewhere   ║
-- ║                                                                    ║
-- ║  With a file of a floppy open and the floppy taken out, Ctrl+S     ║
-- ║  said "Saved": the missing folder was made on the BOOT disk, under ║
-- ║  /mnt, and the file went there. Put back, the floppy came up under ║
-- ║  another name, since that folder held its own, without the change. ║
-- ║  Seen on a headless machine. So for cp, >, and any program.        ║
-- ║                                                                    ║
-- ║  The real kernel.fs, kernel.diskmount and kernel.securefs over     ║
-- ║  disks that behave as OpenComputers' do: one folder at a time, and ║
-- ║  an error from every call once they are out.                       ║
-- ╚══════════════════════════════════════════════════════════════════╝
-- Run: lua usr/lib/tests/test_disk_gone.lua   (from TOS-Dev)

local passed, failed = 0, 0
local function test(name, cond, detail)
  if cond then passed = passed + 1; print("  PASS: " .. name)
  else
    failed = failed + 1
    print("  FAIL: " .. name .. (detail ~= nil and ("  (" .. tostring(detail) .. ")") or ""))
  end
end

package.path = "tos/?.lua;" .. package.path
package.loaded["component"] = {
  list = function() return function() return nil end end,
  proxy = function() return nil end, invoke = function() return nil end,
}
package.loaded["computer"] = { uptime = function() return 0 end, freeMemory = function() return 1e6 end,
  totalMemory = function() return 2e6 end }

local function method(f) return setmetatable({}, { __call = function(_, ...) return f(...) end }) end
local function newDisk(address, label)
  local d = { files = {}, dirs = { ["/"] = true }, out = false }
  local px = { address = address, label = label }
  local handles, nh = {}, 0
  local function up(p) return p:match("^(.+)/[^/]+$") or "/" end
  local calls = {
    getLabel = function() return label end,
    spaceTotal = function() return 1e6 end, spaceUsed = function() return 0 end,
    exists = function(p) return d.files[p] ~= nil or d.dirs[p] == true end,
    isDirectory = function(p) return d.dirs[p] == true end,
    size = function(p) return #(d.files[p] or "") end, lastModified = function() return 0 end,
    list = function(p)
      if not d.dirs[p] then return nil, "no such file or directory" end
      local out, pre = {}, p == "/" and "/" or p .. "/"
      for f in pairs(d.files) do if f:sub(1, #pre) == pre and not f:find("/", #pre + 1, true) then out[#out + 1] = f:sub(#pre + 1) end end
      for f in pairs(d.dirs) do if f ~= "/" and f:sub(1, #pre) == pre and not f:find("/", #pre + 1, true) then out[#out + 1] = f:sub(#pre + 1) .. "/" end end
      return out
    end,
    makeDirectory = function(p)
      if d.dirs[p] or d.files[p] or not d.dirs[up(p)] then return false end
      d.dirs[p] = true
      return true
    end,
    remove = function(p) local had = d.files[p] or d.dirs[p]; d.files[p], d.dirs[p] = nil, nil; return had ~= nil end,
    rename = function(a, b) d.files[b], d.files[a] = d.files[a], nil; return true end,
    open = function(p, mode)
      if mode == "r" and not d.files[p] then return nil, "file not found" end
      if mode ~= "r" and not d.dirs[up(p)] then return nil, "file not found" end
      nh = nh + 1
      handles[nh] = { p = p, at = 1 }
      if mode == "w" or mode == "a" and not d.files[p] then d.files[p] = "" end
      return nh
    end,
    read = function(h, n)
      local f = handles[h]
      local s = d.files[f.p]:sub(f.at, f.at + n - 1)
      f.at = f.at + #s
      return #s > 0 and s or nil
    end,
    write = function(h, s) local f = handles[h]; d.files[f.p] = d.files[f.p] .. s; return true end,
    close = function() return true end, seek = function() return 0 end,
  }
  for k, fn in pairs(calls) do
    px[k] = method(function(...)
      if d.out then error("no such component", 0) end
      return fn(...)
    end)
  end
  return d, px
end

local fs, dm = require("kernel.fs"), require("kernel.diskmount")
local boot, bootPx = newDisk("boot-0000", "tos")
for _, p in ipairs({ "/mnt", "/home", "/mnt/mine" }) do boot.dirs[p] = true end
fs.init(bootPx)
dm.init({ fs = fs, bootAddr = "boot-0000" })
boot.files["/home/note.txt"] = "from home"
local usb, usbPx = newDisk("5e550000", "usb")
usb.files["/a.txt"] = "as it was"
usb.dirs["/docs"] = true

--- What is on the boot disk under /mnt.
local function strays()
  local t = {}
  for f in pairs(boot.files) do if f:find("^/mnt/") and not f:find("^/mnt/mine") then t[#t + 1] = f end end
  for f in pairs(boot.dirs) do if f:find("^/mnt/") and f ~= "/mnt/mine" then t[#t + 1] = f .. "/" end end
  return table.concat(t, " ")
end
local function pull() usb.out = true; dm.unmount("5e550000") end
local function putBack() usb.out = false; return (dm.mount("5e550000", usbPx)) end

print("=== while it is in ===")
test("setup: it is at /mnt/usb", dm.mount("5e550000", usbPx) == "/mnt/usb")
test("setup: and written there", fs.writeFileAtomic("/mnt/usb/b.txt", "b") == true and usb.files["/b.txt"] == "b")

print("\n=== taken out: every way to write ===")
pull()
local function refused(what, ok, why)
  test(what .. " is refused, and says what is wrong", not ok and tostring(why):find("mounted at /mnt/usb", 1, true) ~= nil,
    tostring(ok) .. " " .. tostring(why))
end
refused("a save", fs.writeFileAtomic("/mnt/usb/a.txt", "changed"))
refused("a plain write", fs.writeFile("/mnt/usb/a.txt", "changed"))
refused("an append", fs.appendFile("/mnt/usb/a.txt", "more"))
refused("a copy", fs.copy("/home/note.txt", "/mnt/usb/note.txt"))
refused("a copy of a folder", fs.copy("/home", "/mnt/usb"))
refused("a copy of a folder into one of its folders", fs.copy("/home", "/mnt/usb/docs/home"))
refused("opening a file to write", fs.open("/mnt/usb/a.txt", "w"))
refused("opening one to append", fs.open("/mnt/usb/a.txt", "a"))
refused("a new folder", fs.makeDirectory("/mnt/usb/new"))
refused("a move", fs.rename("/home/note.txt", "/mnt/usb/note.txt"))
test("nothing of it is on the boot disk", strays() == "", strays())
test("...and what was to be moved is still there", boot.files["/home/note.txt"] == "from home")
test("reading says that the file is not there", fs.exists("/mnt/usb/a.txt") == false and fs.readFile("/mnt/usb/a.txt") == nil)

print("\n=== put back ===")
test("it has the name it had", putBack() == "/mnt/usb", dm.mountPointOf("5e550000"))
test("...with its files as they were", fs.readFile("/mnt/usb/a.txt") == "as it was")
test("...and is written again", fs.writeFileAtomic("/mnt/usb/a.txt", "changed") == true and usb.files["/a.txt"] == "changed")

print("\n=== one that was never in since the start ===")
local ok, why = fs.writeFile("/mnt/other/a.txt", "x")
test("a file on it does not make a folder on the boot disk", not ok and tostring(why):find("mounted at /mnt/other", 1, true)
  and strays() == "", tostring(why) .. " " .. strays())
ok, why = fs.copy("/home/note.txt", "/mnt/other/note.txt")
test("...nor a copy", not ok and tostring(why):find("mounted at /mnt/other", 1, true) and strays() == "", why)
ok, why = fs.copy("/home", "/mnt/other/home")
test("...nor a copy of a folder", not ok and tostring(why):find("mounted at /mnt/other", 1, true) and strays() == "", why)

print("\n=== what still works ===")
test("a folder of one's own under /mnt", fs.writeFile("/mnt/mine/x.txt", "x") == true and boot.files["/mnt/mine/x.txt"] == "x")
test("a new one, asked for", fs.makeDirectory("/mnt/pool") == true and boot.dirs["/mnt/pool"] == true)
test("...and a disk mounted in it", fs.mount("/mnt/pool", usbPx) == true and fs.writeFile("/mnt/pool/p.txt", "p") == true
  and usb.files["/p.txt"] == "p")
fs.unmount("/mnt/pool")
ok, why = fs.writeFile("/mnt/pool/q.txt", "q")
test("...which is not written to when that is unmounted", not ok and boot.files["/mnt/pool/q.txt"] == nil, why)
test("a file beside the folders", fs.writeFile("/mnt/readme", "r") == true)
test("a missing folder elsewhere is made, as ever", fs.writeFile("/home/new/x.txt", "x") == true and boot.dirs["/home/new"] == true)

print("\n=== taken out in the middle of a copy ===")
usb.files["/big"] = ("x"):rep(20000)
do
  local read = usbPx.read
  local n = 0
  usbPx.read = method(function(...) n = n + 1; if n == 3 then usb.out = true end return read(...) end)
  ok, why = fs.copy("/mnt/usb/big", "/home/big")
  test("it says that the disk is out", not ok and tostring(why):find("taken out", 1, true) ~= nil, why)
  test("...and leaves no half of it", boot.files["/home/big"] == nil)
end

print()
print(string.format("Results: %d passed, %d failed", passed, failed))
if failed > 0 then print("*** TESTS FAILED ***"); os.exit(1) end
print("All tests passed.")
