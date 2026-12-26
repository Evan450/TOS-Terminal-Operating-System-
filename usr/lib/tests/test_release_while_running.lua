-- ╔══════════════════════════════════════════════════════════════╗
-- ║  Regression Test: a command file given back under its command  ║
-- ║                                                                ║
-- ║  When memory is short the shell gives its command files back   ║
-- ║  once nobody has typed a command for ten seconds. A command    ║
-- ║  that is still working counts as nobody typing, and three of   ║
-- ║  them call themselves or a neighbour through the command       ║
-- ║  table, which the release had just emptied: `pkg uninstall a   ║
-- ║  b c` removed a, then "attempt to call a nil value (field      ║
-- ║  'pkg')". The real shell, command files and timers; the clock, ║
-- ║  the memory reading and the slow work are stood in for.        ║
-- ╚══════════════════════════════════════════════════════════════╝
-- Run: lua usr/lib/tests/test_release_while_running.lua   (from TOS-Dev)

local passed, failed = 0, 0
local function test(name, cond, detail)
  if cond then passed = passed + 1; print("  PASS: " .. name)
  else
    failed = failed + 1
    print("  FAIL: " .. name .. (detail ~= nil and ("  (" .. tostring(detail) .. ")") or ""))
  end
end

local HERE = (arg and arg[0] or ""):match("^(.*)[/\\][^/\\]+$") or "usr/lib/tests"
local fixture = dofile(HERE .. "/fixture_shell.lua")

local b = fixture.new({ ui = "cli", user = "root", before = function()
  package.loaded.computer.freeMemory = function() return 150 * 1024 end
  package.loaded.computer.totalMemory = function() return 2048 * 1024 end
  package.loaded["kernel.event"] = nil
end })
local event = require("kernel.event")
local clock = b.glass

-- Twelve seconds of work, with the kernel's timers running meanwhile.
local released = 0
local function work()
  local before = package.loaded["shell.panels.commands.pkg"]
    or package.loaded["shell.panels.commands.admin"] or package.loaded["shell.panels.commands.extras"]
  for _ = 1, 24 do clock.clock = clock.clock + 0.5; event.pull(0) end
  local after = package.loaded["shell.panels.commands.pkg"]
    or package.loaded["shell.panels.commands.admin"] or package.loaded["shell.panels.commands.extras"]
  if before and not after then released = released + 1 end
end

print("=== pkg, several names ===")
local gone = {}
package.loaded["kernel.pkg"] = {
  list = function() return {} end,
  info = function(n) return { name = n, files = {} } end,
  uninstall = function(n) gone[#gone + 1] = n; work(); return true end,
}
local said = b.cmd("pkg uninstall one two three")
test("the file was given back meanwhile, as it is meant to be", released > 0, released)
test("every name is handled", table.concat(gone, " ") == "one two three", table.concat(gone, " "))
test("...and nothing is reported broken", not said:find("Error", 1, true), said)

print("=== srm full ===")
local ran = {}
local none = { findings = {}, counts = { ok = 0, info = 0, warn = 0, err = 0 } }
local srm = {
  parseArgs = function(args) return args[1], {}, {} end, worst = function() return "ok" end,
  status = function() ran[#ran + 1] = "status"; return none end,
  scan = function() ran[#ran + 1] = "scan"; return none end,
}
package.loaded["kernel.srm"] = srm
package.loaded["kernel.diag"] = { sections = function() return {} end,
  run = function() ran[#ran + 1] = "health"; work(); return none.counts end }
said = b.cmd("srm full")
test("the report goes on after the health part", ran[#ran] == "scan", table.concat(ran, " ") .. "\n" .. said)
test("...with the files checked in between", said:find("=== File integrity", 1, true) ~= nil, said)

print("=== inventory, every side ===")
local listed = {}
package.loaded["peripheral.inventory"] = {
  available = function() return true end,
  getMode = function() return "transposer" end,
  sides = function()
    return { { side = 1, name = "up", size = 9 }, { side = 2, name = "north", size = 9 }, { side = 3, name = "south", size = 9 } }
  end,
  list = function(side) listed[#listed + 1] = side; work(); return {} end,
}
said = b.cmd("inventory")
test("every side is listed", #listed == 3, #listed .. "\n" .. said)

print(string.format("\n  Results: %d passed, %d failed\n", passed, failed))
if failed > 0 then print("*** TESTS FAILED ***"); os.exit(1) end
print("All tests passed.")
