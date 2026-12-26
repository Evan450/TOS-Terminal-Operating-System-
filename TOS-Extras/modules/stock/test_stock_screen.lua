-- ╔══════════════════════════════════════════════════════════════╗
-- ║  Regression Test: the stock monitor, looked at                ║
-- ║                                                                ║
-- ║  test_stock.lua tests the arithmetic and one key. This runs    ║
-- ║  the installed monitor on a screen that remembers its cells,   ║
-- ║  over a transposer with two chests: a list that got shorter    ║
-- ║  under the cursor was an empty screen, the footer lost the     ║
-- ║  quit key at 80 columns, 16 ender pearls were a quarter of a   ║
-- ║  stack, a Cyrillic key closed it with a Lua error, and two     ║
-- ║  monitors kept writing over each other's thresholds.           ║
-- ╚══════════════════════════════════════════════════════════════╝
-- Run: lua modules/stock/test_stock_screen.lua   (from TOS-Extras)

local passed, failed = 0, 0
local function test(name, expected, actual)
  if expected == actual then
    passed = passed + 1; print("  PASS: " .. name)
  else
    failed = failed + 1
    local function short(v) return (tostring(v):gsub("%s+", " "):sub(1, 200)) end
    print("  FAIL: " .. name .. "  (expected " .. short(expected) .. ", got " .. short(actual) .. ")")
  end
end
local function has(name, text, sub)
  test(name .. "  [" .. sub .. "]", true, tostring(text):find(sub, 1, true) ~= nil or text)
end

local base = ((arg and arg[0]) or "modules/stock/x"):gsub("[^/\\]*$", "")
local ROOT = base .. "../../"
local rig = dofile(ROOT .. "build/rig.lua")(ROOT)

--- A machine with a transposer between two chests.
local function machine(W, H)
  local chests = { [2] = {}, [3] = {} }
  local tp = { address = "7a000000-0000-4000-8000-000000000001", type = "transposer" }
  tp.getInventorySize = rig.method(function(s) if chests[s] then return 54 end return nil, "no inventory" end)
  tp.getStackInSlot = rig.method(function(s, i) return chests[s] and chests[s][i] end)
  local m = rig.machine({ W = W, H = H, components = { transposer = tp } })
  assert(m.install("modules/stock"))
  m.chests = chests
  m.proc.caps = { ["peripheral.inventory"] = true }      -- as the shell starts it
  package.loaded["peripheral.inventory"] = nil
  require("kernel.hal").scan()
  function m.put(side, name, label, n, max)
    local c = chests[side]
    c[#c + 1] = { name = name, label = label, size = n, maxSize = max or 64, damage = 0 }
  end
  function m.screenAt(n, fn)       -- look at the screen before the n-th key
    m.onKey = function(at) if at == n then fn() end end
  end
  return m
end
--- Rows of the list as they are on the screen.
local function listed(m, H)
  local out = {}
  for y = 5, H - 2 do if m.screen.row(y) ~= "" then out[#out + 1] = m.screen.row(y) end end
  return out
end

print("=== the stock monitor ===")
print()
print("-- the whole footer --")
for _, sz in ipairs({ { 80, 25 }, { 50, 16 }, { 160, 50 } }) do
  local m = machine(sz[1], sz[2])
  m.put(2, "minecraft:iron_ingot", "Iron Ingot", 100)
  m.keys("^q")
  local foot
  m.screenAt(1, function() foot = m.screen.row(sz[2]) end)
  local _, err = m.run("stock")
  test("(it runs at " .. sz[1] .. "x" .. sz[2] .. ")", nil, err)
  test("at " .. sz[1] .. " columns it ends in how to leave", " quit", foot:sub(-5))
  has("...and names the watch key", foot, "watch")
end

print()
print("-- a stack is what the item stacks to --")
do
  local m = machine(80, 25)
  m.put(2, "minecraft:ender_pearl", "Ender Pearl", 16, 16)
  m.put(3, "minecraft:ender_pearl", "Ender Pearl", 5, 16)
  m.put(3, "minecraft:diamond_sword", "Diamond Sword", 1, 1)
  m.put(3, "minecraft:cobblestone", "Cobblestone", 64, 64)
  local out = m.run("stock", "list")
  has("21 ender pearls", out, "1s+5")
  test("a sword is a stack", "1s", out:match("Diamond Sword%s+1%s+(%S+)"))
  test("cobblestone as ever", "1s", out:match("Cobblestone%s+64%s+(%S+)"))
  m.keys("^q")
  local row
  m.screenAt(1, function() row = m.screen.text() end)
  m.run("stock")
  has("the monitor says the same", row, "1s+5")
end

print()
print("-- a list that got shorter under the cursor --")
do
  local m = machine(80, 25)
  for i = 1, 40 do m.put(2, "mod:thing" .. i, "Thing " .. i, 41 - i) end
  m.keys("end", "r", "^q")
  local after
  m.onKey = function(at)
    if at == 2 then for i = 40, 11, -1 do m.chests[2][i] = nil end end
    if at == 3 then after = listed(m, 25) end
  end
  m.run("stock")
  test("what is left is on the screen", 10, #after)
end

print()
print("-- a threshold with more digits than a number has --")
do
  local m = machine(80, 25)
  m.put(2, "minecraft:iron_ingot", "Iron Ingot", 100)
  m.keys("w", ("9"):rep(25), "enter", "^q")
  local _, err = m.run("stock")
  test("does not end the monitor", nil, err)
end

print()
print("-- a key of another alphabet --")
do
  local m = machine(80, 25)
  m.put(2, "minecraft:iron_ingot", "Iron Ingot", 100)
  m.put(2, "mod:ruda", "\208\160\209\131\208\180\208\176", 7)       -- a label in Cyrillic
  m.keys({ "key_down", "kb000000", 1081, 16, "root" }, "/", { "key_down", "kb000000", 1091, 18, "root" },
    { "key_down", "kb000000", 1076, 38, "root" }, "enter", "^q")
  local after
  m.screenAt(6, function() after = listed(m, 25) end)
  local _, err = m.run("stock")
  test("it does not close the monitor", nil, err)
  test("...and it filters", 1, after and #after)
  has("...by a label in it", after and after[1], "\208\160\209\131\208\180\208\176")
end

print()
print("-- two monitors, one list of thresholds --")
do
  local m = machine(80, 25)
  m.put(2, "minecraft:iron_ingot", "Iron Ingot", 100)
  m.put(2, "minecraft:coal", "Coal", 50)
  -- The second monitor opens and sets one while the first is on the screen.
  m.keys("w", "8", "0", "enter", "^q")
  m.onKey = function(at)
    if at == 1 then
      assert(m.fs.writeFile("/etc/stock-watch.cfg", "minecraft:coal#0\t60\tCoal\n"))
    end
  end
  m.run("stock")
  local cfg = m.raw("/etc/stock-watch.cfg")
  has("the one set here is saved", cfg, "minecraft:iron_ingot#0\t80")
  has("...and the other monitor's is still there", cfg, "minecraft:coal#0\t60")
  m.reset(); m.keys("down", "u", "^q")
  m.onKey = function(at)
    if at == 1 then
      assert(m.fs.writeFile("/etc/stock-watch.cfg", "minecraft:coal#0\t60\tCoal\nminecraft:iron_ingot#0\t80\tIron Ingot\nmod:x#0\t5\tX\n"))
    end
  end
  m.run("stock")
  cfg = m.raw("/etc/stock-watch.cfg")
  test("taking one off takes that one off", nil, cfg:find("coal", 1, true))
  has("...and no other", cfg, "mod:x#0\t5")
  -- A list that is there and cannot be read is not an empty one.
  m.reset(); m.keys("w", "9", "enter", "^q")
  local read, said = m.disk.read, nil
  m.onKey = function(at)
    if at == 3 then m.disk.read = rig.method(function() error("disk fault", 0) end) end
    if at == 4 then m.disk.read = read; said = m.screen.text() end
  end
  m.run("stock")
  test("one that cannot be read is not written over", cfg, m.raw("/etc/stock-watch.cfg"))
  has("...and it says so", said, "cannot be read")
end

print()
print("-- a long label in another alphabet --")
do
  local m = machine(50, 16)
  m.put(2, "mod:long", ("\208\182"):rep(40), 7)
  m.keys("^q")
  local text
  m.screenAt(1, function() text = m.screen.text() end)
  local _, err = m.run("stock")
  test("does not end the monitor", nil, err)
  test("...and no character is cut in half", true, text and utf8.len(text) ~= nil)
  has("...with its count beside it", text, "7")
  local out = m.run("stock", "list")
  test("...nor in the listing", true, utf8.len(out) ~= nil)
end

print()
print("-- coming back to the number prompt --")
do
  local m = machine(80, 25)
  m.put(2, "minecraft:iron_ingot", "Iron Ingot", 100)
  m.keys("w", "7", { "tos_focus" }, "enter", "^q")
  local prompt
  m.onKey = function(at)
    if at == 3 then m.screen.gpu.fill(1, 1, 80, 25, "#") end
    if at == 4 then prompt = m.screen.text() end
  end
  m.run("stock")
  has("the list is drawn again", prompt, "STOCK")
  has("...with the prompt", prompt, "drops below: 7_")
end

print()
print("-- while it counts --")
do
  -- A transposer answers one call a tick, so a big chest takes seconds.
  local m = machine(80, 25)
  m.put(2, "minecraft:iron_ingot", "Iron Ingot", 100)
  local read, during = m.parts.transposer.getStackInSlot, {}
  m.parts.transposer.getStackInSlot = rig.method(function(...)
    during[#during + 1] = m.screen.text()
    return read(...)
  end)
  m.keys("r", "^q")
  local shown, again
  m.onKey = function(at)
    if at == 1 then shown, during = during[1], {} end
    if at == 2 then again = during[1] end
  end
  m.run("stock")
  has("it says so before the first list is there", shown, "Counting north")
  has("...and at R, over the list", again, "Counting north")
  has("...which stays", again, "Iron Ingot")
end

print()
print("-- no hardware --")
do
  local m = machine(80, 25)
  m.parts.transposer = nil
  require("kernel.hal").scan()
  m.keys("r", "^q")
  local after
  m.onKey = function(at) if at == 2 then after = m.screen.text() end end
  m.run("stock")
  has("it says what is missing", after, "no inventory controller or transposer attached")
  test("...and no scan is claimed", nil, after:find("Rescanned.", 1, true))
end

print()
print(string.format("Results: %d passed, %d failed", passed, failed))
if failed > 0 then print("*** TESTS FAILED ***"); os.exit(1) end
print("All tests passed.")
