-- ╔══════════════════════════════════════════════════════════════╗
-- ║  Test: a tab loads its own app and no other                   ║
-- ║                                                               ║
-- ║  Opening Settings loaded the Monitor, Chat, the Desktop and   ║
-- ║  the add-ons' tabs too, and kept them for as long as the      ║
-- ║  shell ran: on a 1 MB machine that is the memory a program    ║
-- ║  would have had. Now one is loaded, and where memory is short ║
-- ║  it goes with its last tab.                                   ║
-- ╚══════════════════════════════════════════════════════════════╝
-- Run: lua usr/lib/tests/test_app_need.lua   (from TOS-Dev)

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

local APPS = { "monitorapp", "chatapp", "settingsapp" }
local function loaded()
  local out = {}
  for _, name in ipairs(APPS) do
    if package.loaded["shell.panels." .. name] then out[#out + 1] = name end
  end
  return table.concat(out, " ")
end

local b = bench.new({ user = "adam", ui = "panels" })
test("at login none of them is there", loaded() == "", loaded())
b.cmd("settings"); b.key("down")
test("Settings brings itself", b.S.tabs[b.S.activeTab].type == "settings" and loaded() == "settingsapp", loaded())
b.ctrl("q")
test("...and stays for the next time where there is memory", loaded() == "settingsapp", loaded())

local computer = require("computer")
local real = computer.freeMemory
computer.freeMemory = function() return 150 * 1024 end
b.cmd("settings"); b.key("down")
b.cmd("settings")
b.ctrl("q")
test("where there is little it goes with its last tab", #b.S.tabs == 1 and loaded() == "", loaded())
b.cmd("settings"); b.key("down")
test("...and comes back", b.S.tabs[b.S.activeTab].type == "settings" and b.screen():find("Appearance", 1, true), b.screen())
computer.freeMemory = real
b.ctrl("q")

local apps = require("shell.panels.apps")
test("a kind nobody has is nil, and none of the others for it", apps.need("nothing") == nil and apps.need(nil) == nil)
test("the editor and a text in a tab have menus and no drawing of their own",
  apps.need("edit").menus and not apps.need("edit").draw and not apps.has("edit"))

print("")
print(string.format("Results: %d passed, %d failed", passed, failed))
if failed > 0 then print("*** TESTS FAILED ***"); os.exit(1) end
print("All tests passed.")
