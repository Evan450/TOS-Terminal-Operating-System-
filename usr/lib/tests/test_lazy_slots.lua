-- ╔══════════════════════════════════════════════════════════════╗
-- ║  Regression Test: a kernel module that is not there reads as   ║
-- ║  not there                                                     ║
-- ║                                                                ║
-- ║  backup, keychain, trash, cron and pkg load on first use,      ║
-- ║  behind a stand-in at _TOS.<name> that is there whether the    ║
-- ║  module is or not. The minimal system has none of them, and    ║
-- ║  `backup snapshot` and `keychain list` got past their own      ║
-- ║  "unavailable" and ended in "attempt to call a nil value";     ║
-- ║  `doctor` counted its trash check as an error (headless,       ║
-- ║  2026-12-25).                                                  ║
-- ╚══════════════════════════════════════════════════════════════╝
-- Run: lua usr/lib/tests/test_lazy_slots.lua   (from TOS-Dev)

local passed, failed = 0, 0
local function test(name, cond, detail)
  if cond then passed = passed + 1; print("  PASS: " .. name)
  else
    failed = failed + 1
    print("  FAIL: " .. name .. (detail ~= nil and ("  (" .. tostring(detail) .. ")") or ""))
  end
end

package.path = "tos/?.lua;tos/?/init.lua;" .. package.path
package.loaded["computer"] = {
  uptime = function() return 10 end,
  totalMemory = function() return 2048 * 1024 end,
  freeMemory = function() return 1024 * 1024 end,
}
package.loaded["component"] = { list = function() return function() end end, proxy = function() end }

local h = assert(io.open("tos/kernel/init.lua", "rb"))
local src = h:read("a"):gsub("\r\n", "\n"); h:close()
local body = src:match("\n(  local function lazySlot%(.-\n  end)\n")
test("(found lazySlot in the kernel)", body ~= nil)

local onDisk, memory, loads = {}, true, 0
_G._TOS = {}
local lazySlot = assert(load(body .. "\nreturn lazySlot", "=lazySlot", "t", setmetatable({
  fs = { exists = function(p) return onDisk[p] == true end },
  log = { warn = function() end, info = function() end },
  require = function(name)
    if not onDisk["/tos/" .. name:gsub("%.", "/") .. ".lua"] then error("Module not found: " .. name, 0) end
    if not memory then error("Out of memory loading '" .. name .. "'", 0) end
    loads = loads + 1
    return { usage = function() return { count = 1, max_count = 9, bytes = 1, max_bytes = 9 } end }
  end,
}, { __index = _G })))()

local function shell()
  local S = {
    T = setmetatable({}, { __index = function(_, k) return k end }), K = {}, E = {}, D = {}, W = 80, H = 25,
    F = { exists = function() return false end }, st = "tok", isCLI = true,
    U = { getSession = function() return { user = "root", tier = 3 } end },
  }
  local deps = setmetatable({}, { __index = function() return function() return true end end })
  local C = {}
  assert(loadfile("tos/shell/panels/commands/admin.lua"))()(C, S, deps)
  assert(loadfile("tos/shell/panels/commands/core.lua"))()(C, S, deps)
  return function(name, ...)
    local out = {}
    local ok, err = pcall(C[name], { ... }, function(line) out[#out + 1] = tostring(line) end)
    return ok, ok and table.concat(out, "\n") or err
  end
end
local run = shell()
local function doctor()
  _G._TOS.users = { currentSession = function() return { user = "root", tier = 3 } end }
  local out = {}
  assert(loadfile("tos/kernel/diag.lua"))().run(function(msg)
    if msg:find("^trash") then out[#out + 1] = msg end
  end)
  _G._TOS.users = nil
  return table.concat(out, "\n")
end

print("=== not on this disk ===")
for _, name in ipairs({ "backup", "keychain", "trash" }) do lazySlot(name, "kernel." .. name) end
local ok, out = run("backup", "snapshot", "/etc", "/tmp/a.bak")
test("backup says it is unavailable", ok and out:find("unavailable", 1, true) ~= nil, out)
ok, out = run("keychain", "list")
test("so does keychain", ok and out:find("unavailable", 1, true) ~= nil, out)
out = doctor()
test("doctor has no trash to check, and nothing failed", out == "", out)

print("=== on the disk ===")
_G._TOS = {}
onDisk["/tos/kernel/trash.lua"] = true
lazySlot("trash", "kernel.trash")
test("it is not loaded until somebody uses it", _G._TOS.trash ~= nil and loads == 0)
test("...then it is", _G._TOS.trash.usage().count == 1 and loads == 1)
test("doctor reads it", doctor():find("trash: 1/9 items", 1, true) ~= nil, doctor())

print("=== and no memory for it ===")
_G._TOS, memory = {}, false
onDisk["/tos/kernel/backup.lua"] = true
lazySlot("trash", "kernel.trash"); lazySlot("backup", "kernel.backup")
ok, out = run("backup", "snapshot", "/etc", "/tmp/a.bak")
test("backup says it is unavailable, not a Lua error", ok and out:find("unavailable", 1, true) ~= nil, out)
lazySlot("keychain", "kernel.keychain")
onDisk["/tos/kernel/keychain.lua"] = true
lazySlot("keychain", "kernel.keychain")
ok, out = run("keychain", "list")
test("keychain too", ok and out:find("unavailable", 1, true) ~= nil, out)
out = doctor()
test("doctor does not count it as a fault", not out:find("nil value", 1, true), out)
memory = true
test("with memory again it loads", _G._TOS.trash.usage ~= nil)

print(string.format("\nResults: %d passed, %d failed", passed, failed))
if failed > 0 then print("*** TESTS FAILED ***"); os.exit(1) end
print("All tests passed.")
