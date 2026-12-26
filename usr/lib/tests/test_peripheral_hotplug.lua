-- ╔══════════════════════════════════════════════════════════════════╗
-- ║  Regression Test: a card swapped at runtime is the card that is    ║
-- ║  used                                                              ║
-- ║                                                                    ║
-- ║  peripheral.redstone, .inventory and .robot each kept a proxy and  ║
-- ║  a listener to drop it when the hardware changed. They are loaded  ║
-- ║  by the first program that wants one, so the listener was that     ║
-- ║  program's, and went with it. The module stayed, with its proxy:   ║
-- ║  after the next swap every program was told "no such component"    ║
-- ║  until a restart.                                                  ║
-- ║                                                                    ║
-- ║  Drives the REAL kernel.hal, kernel.event and peripheral modules.  ║
-- ╚══════════════════════════════════════════════════════════════════╝
-- Run: lua usr/lib/tests/test_peripheral_hotplug.lua   (from TOS-Dev)

local passed, failed = 0, 0
local function test(name, cond, got)
  if cond then passed = passed + 1; print("  PASS: " .. name)
  else failed = failed + 1; print("  FAIL: " .. name .. (got ~= nil and ("  (got " .. tostring(got) .. ")") or "")) end
end

package.path = "tos/?.lua;" .. package.path

-- What is plugged in: address -> its methods. A proxy of one that is gone
-- raises, as OpenComputers' does.
local plugged = {}
package.loaded["component"] = {
  list = function() return function() end end,
  proxy = function(addr)
    return setmetatable({ address = addr }, { __index = function(_, method)
      return function(...)
        if not plugged[addr] then error("no such component", 0) end
        return plugged[addr][method](...)
      end
    end })
  end,
}
package.loaded["computer"] = { uptime = function() return 0 end, pullSignal = function() end,
  totalMemory = function() return 2 ^ 21 end, freeMemory = function() return 2 ^ 20 end }

local running = nil
package.loaded["kernel.process"] = {
  current = function() return running end,
  caller = function() return running and running.pid end,
  genOf = function() return 1 end,
}
local event = require("kernel.event")
local hal = require("kernel.hal")
local function plug(addr, ctype, methods)
  plugged[addr] = methods
  hal.handleComponentAdded(addr, ctype)
end
local function pull(addr, ctype)
  plugged[addr] = nil
  hal.handleComponentRemoved(addr, ctype)
end

local CASES = {
  { mod = "peripheral.redstone", ctype = "redstone",
    methods = function(n) return { getInput = function() return n end } end,
    ask = function(m) return m.getInput("top") end },
  { mod = "peripheral.robot", ctype = "robot",
    methods = function(n) return { count = function() return n end } end,
    ask = function(m) return m.count(1) end },
  { mod = "peripheral.inventory", ctype = "transposer",
    methods = function(n) return { getStackInSlot = function() return { size = n, name = "x" } end } end,
    ask = function(m) local s, why = m.getSlot("top", 1); if not s then return nil, why end; return s.size end },
}

for _, c in ipairs(CASES) do
  print("\n--- " .. c.mod .. " ---")
  plug(c.ctype .. "-1", c.ctype, c.methods(1))
  -- The first program that wants it loads it, uses it and ends.
  running = { pid = 5, caps = { [c.mod] = true } }
  local m = require(c.mod)
  local ok, got = pcall(c.ask, m)
  test("the first program reads the card", ok and got == 1, got)
  running = nil
  event.purgeOwner(5)

  pull(c.ctype .. "-1", c.ctype)
  running = { pid = 6, caps = { [c.mod] = true } }
  ok, got = pcall(c.ask, m)
  test("with the card out the next one is told there is none", ok and got == nil, got)
  plug(c.ctype .. "-2", c.ctype, c.methods(2))
  ok, got = pcall(c.ask, m)
  test("...and with another one in, that is the one it reads", ok and got == 2, got)
  running = { pid = 7, caps = {} }
  ok, got = pcall(c.ask, m)
  test("a program without the right still gets nothing", ok and got == nil, got)
  running = nil
end

print()
print(string.format("Results: %d passed, %d failed", passed, failed))
if failed > 0 then print("*** TESTS FAILED ***"); os.exit(1)
else print("All tests passed."); return true end
