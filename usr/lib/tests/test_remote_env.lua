-- ╔════════════════════════════════════════════════════════════════╗
-- ║  Regression Test: what a remote chunk can reach                ║
-- ║                                                                ║
-- ║  remote.lua copies `string` without dump, but ("").dump gets   ║
-- ║  the real one through the string metatable. That cannot be     ║
-- ║  shadowed on OpenComputers: machine.lua answers                ║
-- ║  getmetatable(<string>) with nil and there is no               ║
-- ║  debug.setmetatable. It is safe only because a remote chunk    ║
-- ║  has nothing to load bytecode with, so that is what is pinned  ║
-- ║  here, by running chunks through the real handler. Adding      ║
-- ║  `load` to the env, or a way to reach it, fails this file.     ║
-- ║  `service start rshd` also has to say there is no step budget. ║
-- ╚════════════════════════════════════════════════════════════════╝
-- Run: lua usr/lib/tests/test_remote_env.lua   (from the TOS-Dev root)

local passed, failed = 0, 0
local function test(name, cond, detail)
  if cond then passed = passed + 1; print("  PASS: " .. name)
  else
    failed = failed + 1
    print("  FAIL: " .. name .. (detail ~= nil and ("  (" .. tostring(detail) .. ")") or ""))
  end
end

local here = (arg and arg[0]) or "usr/lib/tests/test_remote_env.lua"
local base = here:gsub("[^/\\]*$", "")
package.path = base .. "../../../tos/?.lua;tos/?.lua;TOS-Dev/tos/?.lua;"
  .. base .. "../../../tos/?/init.lua;tos/?/init.lua;" .. package.path
local clock, tick, free = 0, 0, 4e6
package.loaded["computer"] = { uptime = function() clock = clock + tick; return clock end,
  freeMemory = function() return free end, totalMemory = function() return 8e6 end,
  pullSignal = function() return nil end, beep = function() end,
  address = function() return "me" end }
package.loaded["component"] = { list = function() return function() end end,
  proxy = function() end, isAvailable = function() return false end }

local remote = require("kernel.net.remote")

local sent
remote.init({
  net = { on = function() end, send = function(_, pkt) sent = pkt; return true end,
    whenVerified = function(_, fn) return fn(true) end },
  trust = { getLevel = function() return 2 end, LEVEL = { TRUSTED = 2 } },
})
remote.setEnabled(true)

local function runChunk(code)
  sent = nil
  remote.handleExec({ payload = { cmd = code } }, "peer-address")
  return sent and sent.payload and sent.payload.output
end

print("=== what a remote chunk can reach ===")
print()

test("the handler runs a chunk at all (else the rest is vacuous)",
  runChunk("print(6 * 7)") == "42", runChunk("print(6 * 7)"))

for _, name in ipairs({ "load", "loadstring", "loadfile", "dofile", "require",
    "debug", "getmetatable", "setmetatable", "rawget", "rawset", "package",
    "_G", "io", "component" }) do
  test(name .. " is not in the env",
    runChunk("print(" .. name .. " == nil)") == "true", runChunk("print(" .. name .. ")"))
end

test("string.dump is gone from the copy", runChunk("print(string.dump == nil)") == "true")
test("a global write stays in the chunk's env",
  (function() runChunk("load = 1"); return type(_G.load) == "function" end)())

print()
print("=== what a remote chunk may spend ===")
print()
-- OpenComputers hands out no debug.sethook, which is what the limit was built
-- on, so there was none: a loop held the machine until its watchdog stopped it.
do
  local real = debug
  debug = { traceback = real.traceback, getinfo = real.getinfo }
  tick = 0.01
  local out = runChunk("for i = 1, 3e7 do end print('ran on')")
  test("a loop is ended after its time", tostring(out):find("2 seconds", 1, true) ~= nil, out)
  out = runChunk("for i = 1, 3e7 do pcall(function() for j = 1, 3e7 do end end) end print('ran on')")
  test("...also when it catches the error", tostring(out):find("2 seconds", 1, true) ~= nil, out)
  out = runChunk("local n = 0 local function f() n = n + 1 if n < 3e7 then return f() end end f() print('ran on')")
  test("...and when it has no loop at all", tostring(out):find("2 seconds", 1, true) ~= nil, out)
  out = runChunk("print('first') for i = 1, 3e7 do end")
  test("what it printed before that arrives", tostring(out):find("first", 1, true) == 1, out)
  tick = 0
  out = runChunk("local s = 0 for i = 1, 1e5 do s = s + i end print(s)")
  test("one that is quick enough is not touched", out == "5000050000", out)
  out = runChunk("local t = {} for i = 1, 100 do t[i] = i end low() print('ran on')")
  test("an error is still the command's own", tostring(out):find("low", 1, true) ~= nil, out)


  free = 40 * 1024
  local n = 0
  local was = package.loaded["computer"].freeMemory
  package.loaded["computer"].freeMemory = function() n = n + 1; return n > 6 and 8 * 1024 or 64 * 1024 end
  out = runChunk("local t = {} for i = 1, 1e6 do t[i] = i end print('ran on')")
  test("one that takes all the memory is ended too", tostring(out):find("memory", 1, true) ~= nil
    and not tostring(out):find("ran on", 1, true), out)
  package.loaded["computer"].freeMemory, free = was, 4e6
  debug = real
end
do
  local h
  for _, pre in ipairs({ "", base .. "../../../", "TOS-Dev/" }) do
    h = h or io.open(pre .. "tos/shell/panels/commands/admin.lua", "rb")
  end
  local admin = h:read("a"); h:close()
  test("`service start rshd` no longer says there is no limit",
    admin:find("no CPU or memory limit", 1, true) == nil)
end

print()
print(string.format("Results: %d passed, %d failed", passed, failed))
if failed > 0 then print("*** TESTS FAILED ***"); os.exit(1) end
print("All tests passed.")
