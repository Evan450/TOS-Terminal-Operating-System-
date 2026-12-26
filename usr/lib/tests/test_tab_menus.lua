-- ╔══════════════════════════════════════════════════════════════╗
-- ║  Test: every tab brings its own menus                         ║
-- ║                                                               ║
-- ║  At fixture_shell.lua's seat, with keys and with the mouse:   ║
-- ║  the editor's File, Edit and Search, those of a text in a     ║
-- ║  tab, and of an app an add-on registers, beside the general   ║
-- ║  ones; what cannot be used now is grey and says why, and does ║
-- ║  nothing; a letter picks; the key and the command are beside  ║
-- ║  the entry; a tier-1 screen; the machine's own menu edits.    ║
-- ║  And the bottom row of a tab (ui.statusRow).                  ║
-- ╚══════════════════════════════════════════════════════════════╝
-- Run: lua usr/lib/tests/test_tab_menus.lua   (from TOS-Dev)

local passed, failed = 0, 0
local function test(name, cond, detail)
  if cond then passed = passed + 1; print("  PASS: " .. name)
  else
    failed = failed + 1
    print("  FAIL: " .. name .. (detail ~= nil and ("  (" .. tostring(detail) .. ")") or ""))
  end
end
local function eq(name, want, got)
  test(name, want == got, "expected " .. tostring(want) .. ", got " .. tostring(got))
end
local function has(s, w) return s:find(w, 1, true) ~= nil end
local here = ((arg and arg[0]) or ""):gsub("[^/\\]*$", "")
local bench = dofile(here .. "fixture_shell.lua")
local MOUSE = (function()
  for _, p in ipairs({ here .. "../../../../TOS-Extras/modules/mouse/usr/lib/mouse.lua",
                       "../TOS-Extras/modules/mouse/usr/lib/mouse.lua" }) do
    local fh = io.open(p, "rb")
    if fh then local s = fh:read("a"); fh:close(); return s end
  end
end)()

local NOTES = "/home/adam/notes.txt"
--- A seat with notes.txt and a.lua in the home folder; o.w, o.h, o.tier, o.put.
local function seat(o)
  o = o or {}
  o.user, o.ui = o.user or "adam", "panels"
  o.put = o.put or {}
  o.put["/home/" .. o.user .. "/notes.txt"] = "one\ntwo\nthree\ntwo again\n"
  o.put["/home/" .. o.user .. "/a.lua"] = "print('ran it')\n"
  local w, h = o.w, o.h
  o.w, o.h = nil, nil
  o.before = function()
    local stateMod = require("shell.panels.state")
    local new = stateMod.new
    stateMod.new = function(...) local S = new(...); S.tier = o.tier or 3; return S end
  end
  local b = bench.new(o)
  if w then
    b.D.getGpu().setResolution(w, h)
    require("kernel.screen").onResized(nil, w, h)
    b.send("screen_resized", "screen0", w, h)
  end
  return b
end
local function f9(b) b.send("key_down", "kb", 0, 67, "player") end
local function edit(b, path) require("shell.panels.editor").openEditTab(b.S, path or NOTES); b.S.drawAll() end
local function front(b) return b.S.tabs[b.S.activeTab] end
local function bar(b) return b.rows()[1] end
local function last(b) local r = b.rows(); return r[#r] end
local function menus(b) return require("shell.panels.draw").menus(b.S) end
local function lit(b) return menus(b)[b.S.menuOpen].items[b.S.menuSel].label end
local function entry(b, menu, label)
  for _, m in ipairs(menus(b)) do
    if m.label == menu then for _, it in ipairs(m.items) do if it.label == label then return it end end end
  end
end
--- F9 and the first letter of the menu.
local function open(b, menu) f9(b); b.type(menu:sub(1, 1)) end

print("=== the editor's menus ===")
local b = seat()
local home = bar(b)
b.cmd("edit " .. NOTES)
test("its own are first, then the general ones", bar(b):find("File   Edit   Search   System   Settings   Help", 1, true), bar(b))
test("...and the tabs have room", has(bar(b), "Home") and has(bar(b), "notes.txt"), bar(b))
test("nothing of a menu is loaded for that", not package.loaded["shell.panels.menubar"])
f9(b)
test("F9 leaves the tab in front", front(b).type == "edit" and b.S.menuFocused, b.screen())
b.key("enter")
test("Enter opens the first one", has(b.screen(), "Save   ^S") and has(b.screen(), "Close  ^Q"), b.screen())
test("Save cannot be used on a file that is as it was, and the last row says why",
  entry(b, "File", "Save").off and lit(b) == "Close", last(b))
b.key("up")
eq("the arrows go there all the same", "Save", lit(b))
test("...which is how one reads why not", has(last(b), "Not now: nothing has changed"), last(b))
b.key("enter")
test("...and Enter does nothing", b.S.menuOpen == 1 and front(b).type == "edit" and not front(b).flash, b.screen())
f9(b)
test("F9 closes it", not b.S.menuOpen and not b.S.menuFocused and has(last(b), "Ln 1, Col 1"), last(b))

b.type("zero ")
open(b, "File"); b.type("s")
test("a letter picks: File, Save", b.disk.data(NOTES):sub(1, 8) == "zero one" and not front(b).modified, b.disk.data(NOTES))
test("...and the menu is closed", not b.S.menuOpen)
b.type("x")
open(b, "Edit"); b.type("u")
test("Edit, Undo takes the letter back", not has(front(b).lines[1], "zero x") and has(front(b).lines[1], "zero"), front(b).lines[1])
open(b, "Edit")
test("the entry says what it would take", entry(b, "Edit", "Copy Line") and entry(b, "Edit", "Cut Line"), b.screen())
test("Paste waits for something to paste", has(entry(b, "Edit", "Paste").off or "", "nothing was copied"), b.screen())
b.type("c")
eq("two entries begin with C: a letter goes to the next", "Cut Line", lit(b))
b.type("c"); eq("...and the next", "Copy Line", lit(b))
b.type("c"); eq("...and round again", "Cut Line", lit(b))
b.type("c"); b.key("enter")
open(b, "Edit")
test("what was copied can be pasted", entry(b, "Edit", "Paste").off == nil)
b.type("p")
eq("...and is, where the cursor is", "zero zero oneone", front(b).lines[1])

print("=== the keys behind the entries ===")
open(b, "Search")
test("Next Match needs something to look for", has(entry(b, "Search", "Next Match").off or "", "searched"), b.screen())
b.type("f"); b.type("two"); b.key("enter")
eq("Find asks as ^F does, and goes there", "two", front(b).lines[front(b).curRow])
local row = front(b).curRow
open(b, "Search"); b.type("n")
test("Next Match goes to the next", front(b).lines[front(b).curRow] == "two again" and front(b).curRow > row,
  front(b).curRow)
b.send("key_down", "kb", 0, 61, "player")
eq("...as F3 does, round the end", row, front(b).curRow)
open(b, "Search"); b.type("g"); b.type("1"); b.key("enter")
eq("Go to Line", 1, front(b).curRow)
front(b).modified = false
open(b, "File"); b.key("enter")
b.S.menuOpen, b.S.menuFocused = nil, false

b = seat({ put = { ["/etc/keys.cfg"] = 'return { quit = { "F4" }, copy = { "f8" } }' } })
edit(b)
open(b, "File")
test("an entry shows the key the machine was given", has(b.screen(), "Close  F4"), b.screen())
b.type("c")
eq("...and choosing it works with that", 1, #b.S.tabs)

print("=== running what is being written ===")
b = seat(); edit(b, "/home/adam/a.lua")
open(b, "File")
test("a Lua file can be run, and that is a command", has(b.screen(), "run /home/adam/a.lua"), b.screen())
b.S.menuOpen, b.S.menuFocused = nil, false
b.type(" "); open(b, "File")
test("...but not before it is saved", has(entry(b, "File", "Run").off or "", "save it first"), b.screen())
b.type("r")
test("...so R goes there and does nothing", b.S.menuOpen and has(last(b), "Not now: save it first"), last(b))
b.key("up"); b.key("up"); b.key("up"); b.type("s"); open(b, "File"); b.type("r")
test("saved, it runs", has(b.screen(), "ran it"), b.screen())
b = seat(); edit(b)
open(b, "File"); test("a text cannot be run", entry(b, "File", "Run") == nil and entry(b, "File", "Close"))

print("=== a text in a tab ===")
b = seat()
if b.S.tabs[1].view == "tiles" then b.key("f2") end
b.select("notes.txt"); b.send("key_down", "kb", 0, 61, "player")
eq("it is one", "view", front(b).type)
test("it has menus", has(bar(b), "File   Edit   Search"), bar(b))
open(b, "Edit")
test("what cannot be done to it is not there", entry(b, "Edit", "Paste") == nil and entry(b, "Edit", "Copy Line"), b.screen())
b.key("down"); b.key("enter")
test("Select Down marks a line, as Shift+Down does", front(b).selAnchor, b.screen())
b.type("x")
open(b, "Search"); b.type("f"); b.type("two"); b.key("enter")
local off = front(b).offset
eq("Find", "two", front(b).searchTerm)
b.send("key_down", "kb", 0, 61, "player")
test("F3 goes on from there", front(b).offset ~= off or has(front(b).flash or "", "o"), front(b).offset)
b.key("tab")
eq("Tab goes to the next tab, as the bottom row has long said", "shell", front(b).type)

print("=== what an add-on brings ===")
b = seat()
local apps = require("shell.panels.apps")
local pressed, ran = {}, 0
local busy
apps.register({ type = "demo",
  draw = function(S) require("shell.panels.ui").statusRow(S, { "Demo", false, "3 parts" }, { "g Go", "^Q Close" }) end,
  onKey = function(_, _, ev) pressed[#pressed + 1] = ev.ch .. "/" .. ev.co; return 1 end,
  menus = function(_, tab)
    return { { label = "Parts", items = {
      { label = "Go", key = "G" },
      { label = "Sort", press = "F6" },
      { label = "Count", run = function(_, t) ran = ran + 1; t.counted = true; return 1 end, cmd = "ls" },
      { label = "Stop", key = "S", off = not busy and "nothing is running" or nil },
      { sep = true },
      { label = "List", action = "run:echo listed" },
    } } }
  end })
require("shell.panels.tabs").create(b.S, "demo", "Demo", {}); b.S.drawAll()
test("its menu is first on the bar", bar(b):find("^%s*Parts   ") and has(bar(b), "Help"), bar(b))
test("the bottom row is the same as everywhere", has(last(b), "Demo · 3 parts │ g Go · ^Q Close"), last(b))
open(b, "Parts"); b.type("g")
eq("an entry with a key presses it", (("G"):byte()) .. "/0", pressed[1])
open(b, "Parts"); b.key("down"); b.key("enter")
eq("...or another than it shows", "0/64", pressed[2])
open(b, "Parts"); b.type("c")
test("...or runs what it has", ran == 1 and front(b).counted)
open(b, "Parts"); b.type("s"); b.type("s"); b.key("enter")
test("what is off is not done", #pressed == 2 and has(last(b), "Not now: nothing is running"), last(b))
busy = true; f9(b); open(b, "Parts")
eq("...and is asked about again each time", nil, entry(b, "Parts", "Stop").off)
b.type("l")
test("a command goes where typing it would", has(b.screen(), "listed") and front(b).type == "shell", b.screen())
apps.register({ type = "demo", draw = function() end, menus = function() error("no parts") end })
b.S.activeTab = 2; f9(b)
test("one that fails costs its menus and nothing else", b.S.menuFocused and has(bar(b), "Help"), bar(b))
f9(b)

print("=== the general menus ===")
b = seat({ user = "alice" })
if b.S.tabs[1].view ~= "tiles" then b.key("f2") end
open(b, "Tools")
test("a user is not offered what the tier refuses", has(entry(b, "Tools", "Flash EEPROM").off or "", "only"),
  entry(b, "Tools", "Flash EEPROM").off)
test("...by the same table the prompt goes by", entry(b, "Tools", "Packages").off == nil)
f9(b); open(b, "System"); b.type("l")
eq("a letter does not log out", 1, b.S.menuOpen and 1 or 0)
eq("...it goes there", "Log Out", lit(b))
test("...and the row says what to type", has(last(b), "Or type: logout"), last(b))
b.ctrl("q")
test("^Q leaves the menus, not the session", not b.S.menuFocused and b.co and coroutine.status(b.co) ~= "dead")
open(b, "System")
test("beside the entry is what to type, on 80 columns", has(b.screen(), "Memory      mem"), b.screen())
f9(b); b.key("f2")
if b.S.browser and b.S.tabs[1].view == "files" then
  b.select("notes.txt")
  open(b, "File"); b.key("down"); b.key("down")
  test("a menu of the file list names the file that is lit", has(last(b), "Or type: mv notes.txt NEW"), last(b))
  f9(b)
end
b.key("f2")

b = seat({ put = { ["/etc/menu.cfg"] = 'return { { remove = "Settings", menu = true }, { label = "Lab", cmd = "echo lab", menu = "Help" } }' } })
edit(b)
test("the machine's menu.cfg is about the general ones, in every tab", has(bar(b), "File   Edit   Search   Tools   System   Help"), bar(b))
open(b, "Help"); b.type("l")
test("...and what it added works there", has(b.screen(), "lab"), b.screen())

print("=== where there is little memory ===")
b = seat(); edit(b); f9(b); b.key("enter")
test("the menus are there while they are up", package.loaded["shell.panels.menubar"])
local computer = require("computer")
local real = computer.freeMemory
computer.freeMemory = function() return 200 * 1024 end
f9(b)
test("...and given back after", not package.loaded["shell.panels.menubar"] and not b.S._menusNow.live)
computer.freeMemory = real

print("=== a tier-1 screen, 50 by 16 ===")
b = seat({ tier = 1, w = 50, h = 16 }); edit(b)
eq("it is one", "50x16", b.S.W .. "x" .. b.S.H)
b.S.activeTab = 1; b.S.drawAll()
test("Home's six menus fill the bar, and the memory is not written over the last",
  bar(b):find("Settings   Help ", 1, true) and not has(bar(b), "4096K") and has(last(b), "Memory:4096K"), bar(b) .. "/" .. last(b))
b.S.activeTab = 2; b.S.drawAll()
test("beside a tab's own menus it has room", bar(b):find("4096K%s*$"), bar(b))
test("the tab's own menus and Help are there", has(bar(b), "File   Edit   Search   Help"), bar(b))
test("...and the row says what matters", has(last(b), "Ln 1, Col 1 · saved") and has(last(b), "^Q Close"), last(b))
open(b, "Edit")
test("with one colour a bracket is the grey", has(b.screen(), "(Undo)") and has(b.screen(), "(Paste)") and has(b.screen(), "│ Copy Line"), b.screen())
b.key("up"); test("...and the last row says why", has(last(b), "Not now"), last(b))
f9(b)

if not MOUSE then print("  (the mouse driver is not here: its tests were not run)")
else
  print("=== the mouse ===")
  b = seat({ put = { ["/usr/lib/mouse.lua"] = MOUSE } })
  package.loaded["mouse"] = load(MOUSE, "=mouse")()
  local function click(x, y) b.send("touch", "scr", x, y, 0, "player"); b.send("drop", "scr", x, y, 0, "player") end
  --- Click on `text`, wherever the screen has it (its cell, not its byte).
  local function on(text, from)
    for y, line in ipairs(b.rows()) do
      local at = y >= (from or 1) and line:find(text, 1, true)
      if at then click(utf8.len(line:sub(1, at)), y); return true end
    end
  end
  edit(b)
  on("Edit"); test("a click opens a tab's menu over it", b.S.menuOpen == 2 and front(b).type == "edit" and has(b.screen(), "Undo"), b.screen())
  on("Undo"); test("one on what cannot be used does nothing but say why", b.S.menuOpen == 2 and has(last(b), "Not now"), last(b))
  on("Copy Line"); test("one on an entry does it", not b.S.menuOpen and has(last(b), "opied"), last(b))
  b.type("x"); on("^S Save", b.S.H)
  test("a key on the bottom row can be clicked", not front(b).modified and has(b.disk.data(NOTES), "xone"), last(b))
  b.key("right")
  on("F9 Menus", b.S.H); test("...F9 too", b.S.menuFocused)
  f9(b); on("^Q Close", b.S.H); eq("...and the one that closes", 1, #b.S.tabs)
  b.S.tabs[1].view = "tiles"; b.key("f2"); b.key("f2")
  on("System"); on("Memory      mem")
  test("the box is where it was drawn, commands and all", has(b.screen(), "RAM:"), b.screen())
end

print("=== a file name with a blank in it ===")
do
  local got
  local x = seat({ user = "root" })
  local co = coroutine.create(function()
    require("shell.panels.menus").execute(x.S, "flash", { exec = function(line) got = line end, drawAll = function() end })
  end)
  coroutine.resume(co)
  for ch in ("/root/my bios.lua\r"):gmatch(".") do
    coroutine.resume(co, "key_down", "kb", ch:byte(), ch == "\r" and 28 or 0)
  end
  local words = require("shell.panels.helpers").splitLine(tostring(got))
  eq("Flash EEPROM gives the command one name", "/root/my bios.lua", words[2])
end

print("=== the bottom row by itself ===")
local ui = require("shell.panels.ui")
local function parts(facts, keys, room)
  local out, first = ui.rowParts(facts, keys, room)
  return table.concat(out, "|"), first
end
local f, k = { "name", "one", false, "two" }, { "a A", "b B", "^Q Close" }
eq("all of it", "name|one|two|a A|b B|^Q Close", (parts(f, k, 60)))
eq("...and which is the first key", 4, (select(2, parts(f, k, 60))))
eq("the other keys go first", "name|one|two|^Q Close", (parts(f, k, 28)))
eq("then the facts, from the end", "name|one|^Q Close", (parts(f, k, 24)))
eq("a long first fact leaves room for the way out", 14 + 1 + 8, utf8.len((parts({ ("n"):rep(40) }, k, 25))))
b = seat({ w = 120, h = 40 }); edit(b)
test("on a wide screen Home's widgets are at its end", has(last(b), "Memory:") and has(last(b), "^Q Close"), last(b))
b = seat({ w = 100, h = 30 }); edit(b); b.S.widgetLine = function() return ("w"):rep(90) end; b.type("a")
test("...where there is room for them", has(last(b), "Ln 1, Col 2"), last(b))

print("")
print(string.format("Results: %d passed, %d failed", passed, failed))
if failed > 0 then print("*** TESTS FAILED ***"); os.exit(1) end
print("All tests passed.")
