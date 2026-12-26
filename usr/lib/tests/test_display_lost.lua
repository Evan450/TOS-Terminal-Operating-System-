-- ╔══════════════════════════════════════════════════════════╗
-- ║  Regression Test: GPU hot-removal guard (#REV finding #3)  ║
-- ║                                                            ║
-- ║  Pulling the GPU mid-frame used to raise "no such          ║
-- ║  component" out of display.set into whatever was drawing.  ║
-- ║  The guard wraps the proxy once in display.init: draws     ║
-- ║  no-op after the first failure, getters return last-known  ║
-- ║  values, a tos_display_lost signal fires exactly once, and ║
-- ║  the same card put back, or display.init(newProxy), ends   ║
-- ║  it.                                                       ║
-- ╚══════════════════════════════════════════════════════════╝
-- Run: lua usr/lib/tests/test_display_lost.lua   (from the TOS-Dev root)

local passed, failed = 0, 0
local function test(name, cond)
  if cond then passed = passed + 1; print("  PASS: " .. name)
  else failed = failed + 1; print("  FAIL: " .. name) end
end
local function eq(name, expected, actual)
  test(name .. "  (got " .. tostring(actual) .. ")", expected == actual)
end

local pushed = {}
local slot = {}          -- address -> type, as component.type answers
package.loaded["component"] = {
  list = function() return function() end end,
  type = function(a) if slot[a] then return slot[a] end return nil, "no such component" end,
}
package.loaded["computer"] = {
  uptime = function() return 0 end,
  freeMemory = function() return 1000000 end,
  pushSignal = function(...) pushed[#pushed + 1] = { ... } end,
}
package.path = "tos/?.lua;" .. package.path
local display = require("kernel.display")

print("=== display GPU hot-removal guard Tests ===")
print()

-- A fake GPU whose every method raises "no such component" once killed.
--! A method of a real proxy is a CALLABLE TABLE (machine.lua), and with the
--! plain functions this file used the guard was tested and never worked on a
--! machine: it wrapped nothing there.
local function fakeGpu(addr)
  local alive = true
  local calls = {}
  local g = { address = addr, fields = {} }
  local function mk(name, ...)
    local rets = { ... }
    g[name] = setmetatable({ address = addr, name = name }, { __call = function(_, a)
      if not alive then error("no such component", 0) end
      if name == "setBackground" and type(a) ~= "number" then
        error("bad argument #1 (number expected, got " .. type(a) .. ")", 0)
      end
      calls[#calls + 1] = name
      return (table.unpack or unpack)(rets)
    end })
  end
  mk("setResolution", true)
  mk("getResolution", 80, 25)
  mk("maxResolution", 80, 25)
  mk("getDepth", 8)
  mk("setBackground", true)
  mk("setForeground", true)
  mk("fill", true)
  mk("set", true)
  mk("copy", true)
  slot[addr] = "gpu"
  return g, function(back) alive = back or false; slot[addr] = alive and "gpu" or nil end, calls
end

-- ── Healthy init + draw ────────────────────────────────────────────
local g1, kill1, calls1 = fakeGpu("gpu-one")
display.init(g1, 80, 25)
test("init leaves isLost() false", display.isLost() == false)
test("draws reach the raw GPU", #calls1 > 0)
local okDraw = pcall(display.set, 2, 2, "hello", 0xFFFFFF, 0x000000)
test("display.set works while healthy", okDraw)

-- A mistake in the caller is not a card that is gone: it is heard, as ever,
-- and the display goes on.
local okBad, whyBad = pcall(display.getGpu().setBackground, "red")
test("a wrong argument still raises", not okBad and tostring(whyBad):find("bad argument", 1, true) ~= nil)
test("...and does not take the display away", display.isLost() == false and #pushed == 0)
test("what is no method is handed out as it is",
  display.getGpu().address == "gpu-one" and type(display.getGpu().fields) == "table"
    and display.getGpu().nothing == nil)

-- ── Hardware vanishes mid-session ──────────────────────────────────
kill1()
local okLost = pcall(display.set, 2, 3, "after pull", 0xFFFFFF, 0x000000)
test("display.set does NOT raise after GPU pull", okLost)
test("guard tripped: isLost() true", display.isLost() == true)
eq("tos_display_lost pushed once", 1, #pushed)
eq("signal name", "tos_display_lost", pushed[1] and pushed[1][1])

-- Subsequent draws stay quiet and don't re-push.
local okAgain = pcall(function()
  display.set(2, 4, "still quiet", 0xFFFFFF, 0x000000)
  display.clear(0x000000)
end)
test("later draws still no-op cleanly", okAgain)
eq("no duplicate lost signal", 1, #pushed)

-- Getters keep returning numbers (callers do `W,H = getResolution()`).
local gw = display.getGpu()
local rw, rh = gw.getResolution()
test("getResolution still returns numbers", type(rw) == "number" and type(rh) == "number")
eq("getDepth falls back to last-known", 8, gw.getDepth())

-- ── The same card back in its slot ────────────────────────────────
-- The emergency shell and the goodbye screen draw here: they must be seen.
local quiet = #calls1
kill1(true)
pcall(display.set, 2, 5, "in again", 0xFFFFFF, 0x000000)
test("the same card put back is drawn on again", #calls1 > quiet and display.isLost() == false)
local coloured = false
for i = quiet + 1, #calls1 do if calls1[i] == "setForeground" then coloured = true end end
test("...with its colours set anew", coloured)
kill1()
pcall(display.set, 2, 6, "and out", 0xFFFFFF, 0x000000)
eq("pulled a second time: told a second time", 2, #pushed)

-- ── A card whose screen is gone answers nil and a reason ──────────
do
  local g3 = fakeGpu("gpu-three")
  display.init(g3, 80, 25)
  rawset(g3, "getResolution", setmetatable({}, { __call = function() return nil, "no screen" end }))
  local w3, h3 = display.getGpu().getResolution()
  test("no screen: getResolution still returns numbers", w3 == 80 and h3 == 25, w3)
  test("...and the card is not called lost", display.isLost() == false and #pushed == 2)
  pushed[2] = nil
end
kill1()
display.init(g1, 80, 25)
eq("a card that is gone at init is told of too", 2, #pushed)
pushed[2] = nil

-- ── Reattach: display.init(new proxy) clears the lost state ───────
local g2, _, calls2 = fakeGpu("gpu-two")
display.init(g2, 80, 25)
test("re-init clears isLost()", display.isLost() == false)
local before = #calls2
pcall(display.set, 2, 2, "back", 0xFFFFFF, 0x000000)
test("draws reach the NEW GPU after reattach", #calls2 > before)
eq("still only the one historical lost signal", 1, #pushed)

print()
print(string.format("Results: %d passed, %d failed", passed, failed))
if failed > 0 then print("*** TESTS FAILED ***"); os.exit(1)
else print("All tests passed."); return true end
