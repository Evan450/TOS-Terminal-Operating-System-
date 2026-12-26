-- ╔══════════════════════════════════════════════════════════════╗
-- ║  Regression Test: the shell's command files make room        ║
-- ║                                                              ║
-- ║  A command file stayed loaded until the reboot once any of   ║
-- ║  its commands was typed, about 130 KB for the largest. On a  ║
-- ║  2 MB cluster Master that left 90 KB, and `cluster submit`   ║
-- ║  had no room for a 9 KB job file.                            ║
-- ║                                                              ║
-- ║  When memory is short they go before a program starts, and   ║
-- ║  when nobody has typed a command for a while. The dispatcher,║
-- ║  the executor and the timers here are the real ones.         ║
-- ╚══════════════════════════════════════════════════════════════╝
-- Run: lua usr/lib/tests/test_commands_give_room.lua   (from the TOS-Dev root)

local passed, failed = 0, 0
local function test(name, cond, detail)
  if cond then passed = passed + 1; print("  PASS: " .. name)
  else
    failed = failed + 1
    print("  FAIL: " .. name .. (detail ~= nil and ("  (" .. tostring(detail) .. ")") or ""))
  end
end

package.path = "tos/?.lua;tos/?/init.lua;" .. package.path
local now, free = 0, 2000000
package.loaded["computer"] = {
  uptime = function() return now end,
  freeMemory = function() return free end,
  totalMemory = function() return 2097152 end,
  pushSignal = function() end,
  pullSignal = function(t) now = now + (t or 0) return nil end,
}
package.loaded["component"] = { list = function() return function() end end }
local event = dofile("tos/kernel/event.lua")
package.loaded["kernel.event"] = event
local ticking = 0
do
  local add, cancel = event.interval, event.cancelTimer
  event.interval = function(...) ticking = ticking + 1; return add(...) end
  event.cancelTimer = function(id) local ok = cancel(id); if ok then ticking = ticking - 1 end; return ok end
end

local loads = {}
local function category(name, commands)
  package.preload["shell.panels.commands." .. name] = function()
    loads[name] = (loads[name] or 0) + 1
    return function(C)
      for _, cmd in ipairs(commands) do C[cmd] = function() return name .. " " .. cmd end end
    end
  end
end
category("core", { "ls", "mem" })
category("admin", { "service" })
category("extras", { "disk" })

local M = dofile("tos/shell/panels/commands.lua")
local function seat()
  local S = { T = {}, K = {} }
  return S, M.build(S, {})
end
local function held(name) return package.loaded["shell.panels.commands." .. name] ~= nil end
local function wait(seconds)
  local till = now + seconds
  while now < till do event.pull(0.5) end
end

print("=== before the next command file ===")
do
  local S, C = seat()
  local coreThere
  package.preload["shell.panels.commands.pkg"] = function()
    coreThere = held("core")
    return function(C2) C2.pkg = function() return "pkg" end end
  end
  _G._TOS = { fs = { size = function(path)
    return path == "/tos/shell/panels/commands/pkg.lua" and 40000 or 80000 end } }
  local hal = package.loaded["kernel.hal"] or require("kernel.hal")
  free = 2000000
  local _ = C.ls
  free = math.floor(2.4 * 40000) + 48 * 1024
  _ = C.pkg
  test("with room for it beside the others, they stay", coreThere == true)
  S.commandsEnd()
  package.loaded["shell.panels.commands.pkg"] = nil
  S, C = seat()
  _ = C.ls
  free = free - 1
  _ = C.pkg
  test("without, they go before it is read, not when that has failed", coreThere == false)
  test("...and it works", C.pkg and C.pkg() == "pkg" and hal ~= nil)
  S.commandsEnd()
  --! 7 KB free in the full interface of a 1 MB machine: trying stopped it.
  loads = {}
  S, C = seat()
  free = 7 * 1024
  test("one that cannot fit is not tried", C.ls == nil and loads.core == nil, loads.core)
  test("...the reason says what will help", tostring(S.lastOut and S.lastOut[1]):find("type 'cli'", 1, true) ~= nil,
       S.lastOut and S.lastOut[1])
  --! "(1KB free)" with 156 KB free: what the failed load had just read was
  --! garbage by then, and counted.
  local real = hal.freeMemory
  free, hal.freeMemory = 1024, function() return 156 * 1024, true end
  package.preload["shell.panels.commands.pkg"] = function() error("not enough memory", 0) end
  _ = C.pkg
  hal.freeMemory = real
  test("...and how much is free, without the garbage", tostring(S.lastOut[1]):find("(156KB free)", 1, true) ~= nil,
       S.lastOut[1])
  test("...and `cli` works without any of them", (function()
    local all = C
    if type(all.cli) ~= "function" then return false end
    all.cli({}, function() end)
    return S._exitTo == "cli"
  end)())
  free = 2000000
  test("with memory again it loads", C.ls and C.ls() == "core ls" and loads.core == 1)
  S.commandsEnd()
  for _, n in ipairs({ "core", "pkg" }) do package.loaded["shell.panels.commands." .. n] = nil end
  _G._TOS, loads = nil, {}
end

print("=== before a program starts ===")
do
  local S, C = seat()
  local _ = C.ls, C.service
  test("two command files are loaded", held("core") and held("admin"))
  test("with memory to spare a program leaves them", S.roomForProgram() == 0 and held("core"))
  free = 90000
  test("with little left they go", S.roomForProgram() == 2 and not held("core") and not held("admin"))
  test("...and nothing keeps hold of a command of theirs", rawget(C, "ls") == nil)
  test("the next command loads its file again", C.ls and C.ls() == "core ls" and loads.core == 2)
  S.roomForProgram()
  wait(12)
end

print("=== while nobody types ===")
do
  local S, C = seat()
  free = 90000
  local _ = C.ls
  S.lastCommandAt = now
  wait(6)
  test("not while the person is still at it", held("core"))
  S.lastCommandAt = now                         -- the next command
  wait(7)
  test("...a command starts the wait again", held("core"))
  wait(15)
  test("then they are given back", not held("core"))

  free = 2000000
  _ = C.service
  S.lastCommandAt = now
  wait(60)
  test("a machine with room keeps them", held("admin"))
  test("...and one timer looks, not one a command", ticking == 1, ticking)
  free = 90000                                    -- a service has started
  wait(12)
  test("...until it has not", not held("admin"))
  test("nothing goes on looking once all are gone", ticking == 0, ticking)
end

print("=== what came with them ===")
do
  -- A 1 MB machine after `pkg list`: no category is loaded any more, and the
  -- next one has no room beside the modules the last ones had brought in.
  local names = { "shell.filemove", "kernel.monitor", "kernel.pipe", "shell.tutorial", "kernel.sysinfo" }
  local missing = {}
  for _, name in ipairs(names) do
    local f = io.open("tos/" .. name:gsub("%.", "/") .. ".lua", "rb")
    if f then f:close() else missing[#missing + 1] = name end
    package.loaded[name] = {}
  end
  test("each of them is a module there is", #missing == 0, table.concat(missing, " "))
  local function there()
    local n = 0
    for _, name in ipairs(names) do if package.loaded[name] ~= nil then n = n + 1 end end
    return n
  end
  local S, C = seat()
  free = 2000000
  S.roomForProgram()
  test("with memory to spare they stay", there() == #names, there())
  local load = package.preload["shell.panels.commands.core"]
  package.loaded["shell.panels.commands.core"] = nil
  package.preload["shell.panels.commands.core"] = function(...)
    if there() > 0 then error("not enough memory", 0) end
    return load(...)
  end
  free = 170000
  test("a command file that finds no room gets theirs", C.ls ~= nil and C.ls() == "core ls",
    S.lastOut and S.lastOut[1])
  package.preload["shell.panels.commands.core"] = load
  for _, name in ipairs(names) do package.loaded[name] = nil end

  --! `help` asks the Home screen what its keys are called, at the command line
  --! too. On 1 MB those 35 KB stayed, and after `pkg list` no command of core
  --! had room again, `echo` included (headless, 2026-12-25).
  local home, ui = "shell.panels.home", "shell.panels.ui"
  test("the Home screen is a module there is", (io.open("tos/shell/panels/home.lua", "rb") and
    io.open("tos/shell/panels/ui.lua", "rb")) ~= nil)
  package.loaded[home], package.loaded[ui] = {}, {}
  package.loaded["shell.panels"] = {}             -- the full interface, at any seat
  S.releaseCommands()
  test("a Home screen that is on a seat's screen stays", package.loaded[home] and package.loaded[ui])
  package.loaded["shell.panels"] = nil
  S.releaseCommands()
  test("one that only `help` asked goes", package.loaded[home] == nil and package.loaded[ui] == nil)
  package.loaded[home], package.loaded[ui] = nil, nil
end

print("=== when an interface ends ===")
do
  local S, C = seat()
  free, now = 2000000, now + 1
  local was = ticking
  local _ = C.ls
  test("(a timer waits to give them back)", ticking == was + 1, ticking)
  S.commandsEnd()
  test("the timer goes with it", ticking == was, ticking)
  test("and with memory to spare the next one finds them loaded", held("core"))
  S, C = seat()
  _ = C.ls
  free = 500 * 1024
  S.commandsEnd()
  test("without, the next one gets the room", not held("core") and ticking == was and rawget(C, "ls") == nil)
end

print("=== the executor asks before a program, not before a command ===")
do
  local h = assert(io.open("tos/shell/panels/executor.lua", "rb"))
  local src = h:read("a"):gsub("\r\n", "\n"); h:close()
  local at = src:find("S.roomForProgram()", 1, true)
  local built = src:find("local fn = C[name]", 1, true)
  local pkg = src:find("pkgMod.getCommand(name", 1, true)
  test("between the built-ins and the packages", at and built and pkg and built < at and at < pkg)
end

print()
print("Results: " .. passed .. " passed, " .. failed .. " failed")
if failed > 0 then print("*** TESTS FAILED ***"); os.exit(1) end
print("All tests passed.")
