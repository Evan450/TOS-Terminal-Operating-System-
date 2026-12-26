-- SPDX-License-Identifier: GPL-3.0-or-later
-- Copyright (C) 2026 Discover! Interactive
-- ╔══════════════════════════════════════════════════════════════╗
-- ║  Regression Test: an install gives its memory back, and         ║
-- ║  survives a heap that is full of garbage                        ║
-- ║                                                                ║
-- ║  On a 2 MB headless machine (2026-11-22) one `pkg install` took ║
-- ║  free memory from 760 KB to 480 KB for the rest of the boot:    ║
-- ║  the operations half and the signing modules stayed loaded.     ║
-- ║  And a read in the middle of an install failed one time in      ║
-- ║  five with "not enough memory for buffer allocation" -- a       ║
-- ║  string buffer gets no emergency collection, so garbage alone   ║
-- ║  could fail it. pkg.release and hal.reclaim are the fixes.      ║
-- ║  The real pkg, pkgops, pkgsign and hal modules.                 ║
-- ╚══════════════════════════════════════════════════════════════╝
-- Run: lua usr/lib/tests/test_pkg_release.lua   (from TOS-Dev)

package.path = "tos/?.lua;" .. package.path
local passed, failed = 0, 0
local function test(name, cond, detail)
  if cond then passed = passed + 1; print("  PASS: " .. name)
  else
    failed = failed + 1
    print("  FAIL: " .. name .. (detail ~= nil and ("  (" .. tostring(detail) .. ")") or ""))
  end
end

local sha256 = require("kernel.sha256")
local serialize = require("kernel.serialize")
package.loaded["kernel.crypto"] = { hash = function(s) return sha256.hex(s) end,
  ctEquals = function(a, b) return a == b end }

-- hal.reclaim is counted rather than run: what is under test here is that the
-- install asks for a collection when it should, not the collection itself.
local reclaims = 0
package.loaded["component"] = package.loaded["component"]
  or { list = function() return function() end end, proxy = function() end, type = function() end }
package.loaded["computer"] = package.loaded["computer"]
  or { uptime = os.clock, freeMemory = function() return 1e6 end, totalMemory = function() return 2e6 end }
local realHal = dofile("tos/kernel/hal.lua")
package.loaded["kernel.hal"] = { reclaim = function() reclaims = reclaims + 1; return true end }

local DIR, BODY = "/mnt/disk1/demo", "return 'the publisher''s code'"
local SRC = DIR .. "/usr/lib/demo.lua"
local MANIFEST = serialize.encode({ name = "demo", version = "1.0.0", kind = "command",
  files = { "/usr/lib/demo.lua" }, hashes = { ["/usr/lib/demo.lua"] = sha256.hex(BODY) } })

--- A disk whose source file reads, or fails once the way a full heap fails a
--- string buffer and then reads.
local function newFS(failFirstRead)
  local files, dirs, failed1 = {}, { ["/"] = true }, false
  local F
  F = {
    normalize = function(p) return (tostring(p):gsub("//+", "/")) end,
    join = function(a, b) return tostring(a):gsub("/$", "") .. "/" .. tostring(b) end,
    exists = function(p) return files[p] ~= nil or dirs[p] == true end,
    isDirectory = function(p) return dirs[p] == true end,
    makeDirectory = function(p) dirs[p] = true; return true end,
    readFile = function(p)
      if p == SRC and failFirstRead and not failed1 then
        failed1 = true
        return nil, "not enough memory for buffer allocation"
      end
      if files[p] == nil then return nil, "File not found: " .. p end
      return files[p]
    end,
    writeFile = function(p, c)
      local acc = ""
      for seg in tostring(p):gmatch("[^/]+") do
        acc = acc .. "/" .. seg
        if acc ~= p then dirs[acc] = true end
      end
      files[p] = c; return true
    end,
    remove = function(p) files[p] = nil; return true end,
    list = function() return {} end,
  }
  F.writeFile(DIR .. "/package.lua", MANIFEST)
  F.writeFile(SRC, BODY)
  return F
end

local ADMIN = { user = "root", tier = 3 }
local usersMock = { currentSession = function() return ADMIN end,
  TIER = { GUEST = 0, USER = 1, ADMIN = 2, ROOT = 3 } }

-- As on the machine: the operations load signing themselves (and init it
-- with their own fs), so release may take it back.
local function freshPkg(fs)
  package.loaded["kernel.pkg"] = nil
  package.loaded["kernel.pkgops"] = nil
  package.loaded["kernel.pkgsign"] = nil
  local pkg = dofile("tos/kernel/pkg.lua")
  pkg.init({ fs = fs, log = nil, users = usersMock })
  return pkg
end

print("=== an install gives its memory back ===")
local fs = newFS(false)
local pkg = freshPkg(fs)
test("nothing to release before any operation", pkg.release() == false)
collectgarbage(); collectgarbage()
local before = collectgarbage("count")
local ok, why = pkg.install(DIR, { session = ADMIN })
test("the package installs", ok, why)
test("the operations half is loaded", package.loaded["kernel.pkgops"] ~= nil
  and rawget(pkg, "install") ~= nil)
test("so is signing", package.loaded["kernel.pkgsign"] ~= nil)
collectgarbage(); collectgarbage()
local loaded = collectgarbage("count")
test("release says it released", pkg.release() == true)
test("the operations half is gone", package.loaded["kernel.pkgops"] == nil
  and rawget(pkg, "install") == nil)
test("signing is gone", package.loaded["kernel.pkgsign"] == nil)
collectgarbage(); collectgarbage()
local freed = loaded - collectgarbage("count")
test("and the memory comes back (at least 80 KB here)", freed >= 80,
  string.format("%.0f KB freed of %.0f held", freed, loaded - before))
test("the core stays: what is installed is still known", pkg.info("demo") ~= nil)
test("a second release does nothing", pkg.release() == false)

print()
print("=== the next operation loads it again ===")
local okU, whyU = pkg.uninstall("demo", { session = ADMIN })
test("an uninstall works after a release", okU, whyU)
test("...and removed the file", not fs.exists("/usr/lib/demo.lua"))
pkg.release()
ok, why = pkg.install(DIR, { session = ADMIN })
test("an install works after another release", ok, why)
test("...and the file is there", fs.exists("/usr/lib/demo.lua"))
test("...through a fresh operations half", package.loaded["kernel.pkgops"] ~= nil)

print()
print("=== what is not the package manager's stays ===")
local field = require("kernel.curve25519field")
package.loaded["kernel.x25519"] = { field = field }   -- the network's key agreement holds it
pkg.release()
test("curve25519field stays while x25519 holds it", package.loaded["kernel.curve25519field"] == field)
package.loaded["kernel.x25519"] = nil
package.loaded["kernel.curve25519field"] = nil
pkg.listRepo = nil
local stub = function() return "a caller's stub" end
local _ = pkg.install                         -- attach again
require("kernel.curve25519field")             -- loaded by the operations this time
rawset(pkg, "listRepo", stub)
pkg.release()
test("a value a caller put on pkg survives a release", rawget(pkg, "listRepo") == stub)
test("...and with no x25519, the field goes too", package.loaded["kernel.curve25519field"] == nil)

-- What was loaded before the operations were stays: a test's own stand-in
-- (test_pkg_flags plants one), or the kernel's copy.
local planted = { stand_in = true }
package.loaded["kernel.pkgremote"] = planted
local _2 = pkg.install
pkg.release()
test("a module loaded before the operations is left alone", package.loaded["kernel.pkgremote"] == planted)
package.loaded["kernel.pkgremote"] = nil

print()
print("=== a read that runs out of memory is tried again ===")
fs = newFS(true)
pkg = freshPkg(fs)
reclaims = 0
ok, why = pkg.install(DIR, { session = ADMIN })
test("the install succeeds", ok, why)
test("after asking for a collection", reclaims >= 1, reclaims)
test("and the file is in place", fs.exists("/usr/lib/demo.lua"))
pkg.release()

print()
print("=== hal.reclaim ===")
test("with collectgarbage, it collects", realHal.reclaim() == true)
local cg = collectgarbage
collectgarbage = nil                          -- OpenComputers gives the guest none
local pauses, realLoad, forced = 0, load, 0
load = function(src, name, ...)               -- on the machine this runs out of memory, and Lua collects
  if name ~= "=collect" then return realLoad(src, name, ...) end
  return function() forced = forced + 1; error("not enough memory", 0) end
end
local pc = package.loaded["computer"]
local total = pc.totalMemory
pc.totalMemory = pc.totalMemory or function() return 2 * 1024 * 1024 end
package.loaded["kernel.process"] = { inProcess = function() return true end,
  pause = function() pauses = pauses + 1; return true end }
test("without it, it makes Lua collect", realHal.reclaim() == true and forced == 1, forced)
test("...and nobody waits for that", pauses == 0, pauses)
load, pc.totalMemory = realLoad, total
collectgarbage = cg
package.loaded["kernel.process"] = nil

print()
print(string.format("Results: %d passed, %d failed", passed, failed))
if failed > 0 then print("*** TESTS FAILED ***"); os.exit(1) end
print("All tests passed.")
