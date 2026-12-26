-- ╔══════════════════════════════════════════════════════════════╗
-- ║  Regression Test: `menu` says what it did to the bar          ║
-- ║                                                               ║
-- ║  An edit is kept by label and ignored when the label is not   ║
-- ║  on the bar. `menu hide Help` answered "Hidden: Help" and the ║
-- ║  menu stayed (only `menu hide Help menu` hides it), and so    ║
-- ║  did any misspelt name; rename and move said "Saved." for     ║
-- ║  things that are not there; `add ... in Nowhere` named a menu ║
-- ║  that does not exist; undoing a hide said "Removed '?'."      ║
-- ║                                                               ║
-- ║  Types at a real seat (fixture_shell.lua).                    ║
-- ╚══════════════════════════════════════════════════════════════╝
-- Run: lua usr/lib/tests/test_menu_command.lua   (from TOS-Dev)

local passed, failed = 0, 0
local function test(name, cond, detail)
  if cond then passed = passed + 1; print("  PASS: " .. name)
  else
    failed = failed + 1
    print("  FAIL: " .. name .. (detail ~= nil and ("  (" .. tostring(detail) .. ")") or ""))
  end
end
local function has(s, w) return tostring(s):find(w, 1, true) ~= nil end

local here = ((arg and arg[0]) or ""):gsub("[^/\\]*$", "")
local bench = dofile(here .. "fixture_shell.lua")
local b = bench.new({ ui = "panels" })

--- Is this menu, or this item, on the bar the seat is showing?
local function menu(label)
  for _, m in ipairs(b.S.menuDefs) do if m.label == label then return m end end
end
local function item(label, inMenu)
  for _, m in ipairs(b.S.menuDefs) do
    for _, it in ipairs(m.items) do
      if it.label == label and (not inMenu or m.label == inMenu) then return m.label end
    end
  end
end
b.cmd("menu show"); b.key("f4")          -- builds the bar
b.S.menuDefs = require("shell.panels.draw").buildMenuDefs(b.S)

print("=== hide ===")
local s = b.cmd("menu hide Help")
test("a whole menu goes by its name alone", not menu("Help") and has(s, "whole menu"), s)
s = b.cmd("menu remove 1")
test("...and comes back, and the line says what was undone", menu("Help") and has(s, "Undone: remove Help"), s)
s = b.cmd('menu hide "disk usage"')
test("an item goes whatever case it is typed in", not item("Disk Usage") and has(s, "Hidden: Disk Usage"), s)
s = b.cmd("menu hide Nonesuch")
test("a name that is not there is refused", has(s, "There is no") and not has(s, "Hidden: Nonesuch"), s)
s = b.cmd("menu list")
test("...and is not kept", not has(s, "Nonesuch"), s)

print("=== rename and move ===")
s = b.cmd("menu rename Nonesuch Thing")
test("renaming what is not there is refused", has(s, "There is no") and not has(s, "Saved."), s)
s = b.cmd("menu rename tools Workshop")
test("a menu is renamed", menu("Workshop") and not menu("Tools"), s)
s = b.cmd("menu rename Workshop a-name-much-longer-than-the-bar-takes")
test("a name the bar would not take is refused", has(s, "24") and menu("Workshop"), s)
s = b.cmd("menu move Memory Nowhere")
test("moving to a menu that is not there is refused", has(s, "There is no") and item("Memory", "System"), s)
s = b.cmd("menu move memory workshop")
test("moving to one that is works", item("Memory", "Workshop"), s)

print("=== add ===")
s = b.cmd("menu add Space df in System")
test("it says which menu it went to", item("Space", "System") and has(s, "(menu: System)"), s)
s = b.cmd("menu add Clock date in Nowhere")
test("...and Custom when that menu is not there", item("Clock", "Custom") and has(s, "Custom"), s)

print("")
print(string.format("Results: %d passed, %d failed", passed, failed))
if failed > 0 then print("*** TESTS FAILED ***"); os.exit(1) end
print("All tests passed.")
