-- ╔══════════════════════════════════════════════════════════════╗
-- ║  Regression Test: a file is read on a heap full of garbage     ║
-- ║                                                                ║
-- ║  A read ends in table.concat, whose buffer fails at once where ║
-- ║  any other allocation would have had a collection first. On a  ║
-- ║  Master with clusterd and the Foreman, 200 KB of garbage was   ║
-- ║  in the way and `foreman start` said "cannot read user lib     ║
-- ║  'foreman.words'" for a file that was fine, the sixth time it  ║
-- ║  was typed (headless, 2026-12-25).                             ║
-- ╚══════════════════════════════════════════════════════════════╝
-- Run: lua usr/lib/tests/test_fs_read_low_memory.lua   (from TOS-Dev)

local passed, failed = 0, 0
local function test(name, cond, detail)
  if cond then passed = passed + 1; print("  PASS: " .. name)
  else
    failed = failed + 1
    print("  FAIL: " .. name .. (detail ~= nil and ("  (" .. tostring(detail) .. ")") or ""))
  end
end

package.path = "tos/?.lua;" .. package.path
package.loaded["computer"] = { uptime = function() return 0 end, freeMemory = function() return 1e5 end,
  totalMemory = function() return 2e6 end, pushSignal = function() end }
package.loaded["component"] = { list = function() return function() end end, proxy = function() end }

local collected, garbage, can = 0, true, true
package.loaded["kernel.hal"] = { reclaim = function()
  collected = collected + 1
  if not can then return false end                -- kernel context: nobody to wait for
  garbage = false
  return true
end }

local opened, closed = 0, 0
local LONG = ("x"):rep(9000)
local disk = {
  address = "disk0000", isReadOnly = function() return false end,
  exists = function(p) return p == "a.lua" or p == "/a.lua" end, isDirectory = function() return false end,
  open = function() opened = opened + 1; return { at = 0 } end,
  read = function(h, n)
    if garbage then error("not enough memory for buffer allocation", 0) end
    if h.at >= #LONG then return nil end
    local s = LONG:sub(h.at + 1, h.at + n)
    h.at = h.at + n
    return s
  end,
  close = function() closed = closed + 1 end,
}
local fs = require("kernel.fs")
fs.init(disk)

print("=== a read that runs out of memory ===")
local data, err = fs.readFile("/a.lua")
test("the garbage is collected, and it is read", data == LONG, err)
test("...once", collected == 1 and opened == 2, collected)
test("...and both handles are closed", closed == 2, closed)
garbage, can, collected = true, false, 0
data, err = fs.readFile("/a.lua")
test("where nothing can be collected it fails as before, and says why", data == nil
  and tostring(err):find("not enough memory", 1, true) ~= nil, err)
garbage, can, collected = false, true, 0
fs.readFile("/a.lua")
test("a read that works collects nothing", collected == 0)
data, err = fs.readFile("/b.lua")
test("nor does a file that is not there", data == nil and collected == 0 and tostring(err):find("not found", 1, true) ~= nil, err)

print()
print(string.format("Results: %d passed, %d failed", passed, failed))
if failed > 0 then print("*** TESTS FAILED ***"); os.exit(1)
else print("All tests passed."); return true end
