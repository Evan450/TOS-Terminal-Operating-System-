-- ╔══════════════════════════════════════════════════════════════╗
-- ║  Test: what the keys and tabs used most cost                  ║
-- ║                                                               ║
-- ║  Lua instructions of the interface itself (fixture_glass's    ║
-- ║  pretend screen is not counted), at fixture_shell.lua's seat, ║
-- ║  on three screens. The limits are what the shell took before  ║
-- ║  each tab had menus and a status row of its own (5b75acd0):   ║
-- ║  those may not make the prompt's echo, the editor or opening  ║
-- ║  a tab slower. A tenth is allowed for what is not theirs.     ║
-- ╚══════════════════════════════════════════════════════════════╝
-- Run: lua usr/lib/tests/test_tab_work.lua   (from TOS-Dev)

local passed, failed = 0, 0
local function test(name, cond, detail)
  if cond then passed = passed + 1; print("  PASS: " .. name)
  else
    failed = failed + 1
    print("  FAIL: " .. name .. (detail ~= nil and ("  (" .. tostring(detail) .. ")") or ""))
  end
end
local here = ((arg and arg[0]) or ""):gsub("[^/\\]*$", "")
local bench = dofile(here .. "fixture_shell.lua")

local big = {}
for i = 1, 400 do big[i] = "local x" .. i .. " = function(a, b) return a + b end -- line " .. i end
big = table.concat(big, "\n") .. "\n"

local function count(b, f)
  local n = 0
  debug.sethook(b.co, function()
    if not debug.getinfo(2, "S").source:find("fixture", 1, true) then n = n + 100 end
  end, "", 100)
  f()
  debug.sethook(b.co)
  return n
end
local function median(b, f)
  local t = {}
  for i = 1, 7 do t[i] = count(b, f) end
  table.sort(t)
  return t[4]
end

local JOBS = { "files", "tiles", "view", "down", "edit", "right", "type", "enter", "idle", "settings" }
for _, o in ipairs({
  { w = 80, h = 25, tier = 3, files = 14300, tiles = 17800, view = 482100, down = 98600, edit = 654800,
    right = 279600, type = 280800, enter = 246100, idle = 100, settings = 192000 },
  { w = 50, h = 16, tier = 1, files = 11800, tiles = 13900, view = 391100, down = 38600, edit = 359900,
    right = 54900, type = 54200, enter = 53300, idle = 100, settings = 139100 },
  { w = 160, h = 50, tier = 3, files = 22600, tiles = 25500, view = 863600, down = 236400, edit = 1242300,
    right = 613500, type = 614100, enter = 580300, idle = 100, settings = 401000 },
}) do
  print(("=== %d by %d, tier %d ==="):format(o.w, o.h, o.tier))
  local b = bench.new({ user = "adam", ui = "panels", put = { ["/home/adam/big.lua"] = big }, before = function()
    local stateMod = require("shell.panels.state")
    local new = stateMod.new
    stateMod.new = function(...) local S = new(...); S.tier = o.tier; return S end
  end })
  b.D.getGpu().setResolution(o.w, o.h)
  require("kernel.screen").onResized(nil, o.w, o.h)
  b.send("screen_resized", "screen0", o.w, o.h)
  if b.S.tabs[1].view == "tiles" then b.key("f2") end
  local got = {}
  got.files = median(b, function() b.type("a") end)
  b.ctrl("q"); b.key("f2")
  got.tiles = median(b, function() b.type("a") end)
  b.ctrl("q"); b.key("f2")
  got.view = count(b, function() b.cmd("cat /home/adam/big.lua") end)
  got.down = median(b, function() b.key("down") end)
  b.ctrl("q")
  got.edit = count(b, function() b.cmd("edit /home/adam/big.lua") end)
  got.right = median(b, function() b.key("right") end)
  got.type = median(b, function() b.type("a") end)
  got.enter = median(b, function() b.key("enter") end)
  got.idle = median(b, function() b.send() end)
  b.S.tabs[2].modified = false
  b.ctrl("q")
  got.settings = count(b, function() b.cmd("settings") end)
  for _, job in ipairs(JOBS) do
    test(job .. ": " .. got[job], got[job] <= math.max(1000, o[job] * 1.1), "it was " .. o[job])
  end
end

print("")
print(string.format("Results: %d passed, %d failed", passed, failed))
if failed > 0 then print("*** TESTS FAILED ***"); os.exit(1) end
print("All tests passed.")
