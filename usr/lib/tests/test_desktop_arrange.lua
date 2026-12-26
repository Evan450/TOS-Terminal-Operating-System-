-- ╔══════════════════════════════════════════════════════════════╗
-- ║  Test: arranging the Desktop at a real seat                   ║
-- ║                                                               ║
-- ║  Everything a person can do to the tiles, with the keyboard   ║
-- ║  and with the mouse, on fixture_shell.lua's seat: carry a     ║
-- ║  tile, its menu, the Desktop menu on the bar, hide and bring  ║
-- ║  back, name and sign, shortcuts with questions, from the file ║
-- ║  list and from the last command, reset. What lands in         ║
-- ║  ~/.desktop.cfg is what is checked, and what the screen says. ║
-- ║  Also: a full disk, two seats, a guest, a tier-1 screen.      ║
-- ╚══════════════════════════════════════════════════════════════╝
-- Run: lua usr/lib/tests/test_desktop_arrange.lua   (from TOS-Dev)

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

local CFG = "/home/alice/.desktop.cfg"
local function seat(o)
  o = o or {}
  o.user, o.ui = o.user or "alice", "panels"
  if o.tier then
    local before = o.before
    o.before = function(b)
      if before then before(b) end
      local stateMod = require("shell.panels.state")
      local new = stateMod.new
      stateMod.new = function(...) local S = new(...); S.tier = o.tier; return S end
    end
  end
  local b = bench.new(o)
  if b.S.tabs[1].view ~= "tiles" then b.key("f2") end
  return b
end
local function f9(b) b.send("key_down", "kb", 0, 67, "player") end
local function quit(b) b.ctrl("q") end
local function tab(b) return b.S.tabs[1] end
local function sel(b) return tab(b).apps[tab(b).sel] end
local function pick(b, id) for i, a in ipairs(tab(b).apps) do if a.id == id then tab(b).sel = i; return a end end end
local function at(b, id) for _, a in ipairs(tab(b).apps) do if a.id == id then return a.at end end end
local function saved(b, path)
  local s, was = b.disk.data(path or CFG), package.loaded["shell.panels.deskmodel"]
  local cfg = s and require("shell.panels.deskmodel").clean(require("kernel.serialize").decode(s, { maxBytes = 8192 })) or nil
  package.loaded["shell.panels.deskmodel"] = was       -- as the shell left it
  return cfg
end
local function line(b, id)
  for _, e in ipairs((saved(b) or { tiles = {} }).tiles) do if e.id == id then return e end end
end
local function said(b) return b.S.lastOut and b.S.lastOut[1] or "" end
local function gone() return not package.loaded["shell.panels.deskedit"] and not package.loaded["shell.panels.form"]
  and not package.loaded["shell.panels.deskmodel"] end
--- Choose `label` in the menu that is up.
local function choose(b, label)
  local items = b.S.ctxOpen and b.S.ctxItems or require("shell.panels.draw").menus(b.S)[b.S.menuOpen].items
  for i, it in ipairs(items) do
    if it.label == label or it.label and it.label:sub(1, #label) == label then
      if b.S.ctxOpen then b.S.ctxSel = i else b.S.menuSel = i end
      b.key("enter")
      return true
    end
  end
  return false
end
--- F9 and open the menu `label`.
local function menu(b, label)
  f9(b)
  for i, m in ipairs(require("shell.panels.draw").menus(b.S)) do
    if m.label == label then b.S.menuIdx = i; b.key("enter"); return true end
  end
  return false
end

print("=== what the screen says about it ===")
local b = seat()
test("the rail above the prompt names the keys", has(b.rows()[22], "F3 Tile · F6 Move · F7 New · F8 Hide"), b.rows()[22])
test("the bar has a Desktop menu, and not the file list's", has(b.rows()[1], "Desktop") and not has(b.rows()[1], "File")
  and not has(b.rows()[1], "View"), b.rows()[1])
b.key("f2")
test("...which are back over the file list", has(b.rows()[1], "File") and has(b.rows()[1], "View")
  and not has(b.rows()[1], "Desktop"), b.rows()[1])
b.key("f2")
test("nothing that arranges is loaded for that", gone())

print("=== F6 carries a tile ===")
pick(b, "help")
b.key("f6")
test("the row under the tiles says what to press", has(b.rows()[23], "Moving Help to 3") and has(b.rows()[23], "Enter Drop it")
  and has(b.rows()[23], "Cancel"), b.rows()[23])
test("empty places show their number", has(b.rows()[11], " 7 ") and has(b.rows()[16], " 15"), b.screen())
test("the tile has another frame", has(b.screen(), "╔════════════╗"))
b.key("down"); b.key("right"); b.key("right"); b.key("left")
eq("the arrows go to any place, empty or not", 9, tab(b).carry.to)
b.type("x"); b.key("f2"); f9(b); b.key("f8")
test("every key is the move's: nothing typed, no other view, no menu, nothing hidden",
  b.S.cmdline == "" and tab(b).view == "tiles" and not b.S.menuFocused and tab(b).carry.to == 9 and not b.disk.data(CFG))
b.key("enter")
eq("Enter puts it there", 9, at(b, "help"))
eq("...and nothing else moved", "1 2 4 5", at(b, "monitor") .. " " .. at(b, "settings") .. " " .. at(b, "tutorial") .. " " .. at(b, "logout"))
eq("...it is in the file", 9, line(b, "help").at)
test("...and the line says how it is typed", has(said(b), "desktop move Help 9"), said(b))
eq("the tile is still the one selected", "help", sel(b).id)
test("what arranges was given back", gone())
b.key("left")
test("the legend is back with the next move", b.S.lastOut == nil and has(b.rows()[23], "F2 Files"), b.rows()[23])

pick(b, "help"); b.key("f6"); b.key("up"); b.type("1"); b.key("enter")
eq("onto another tile: they change places", "1 9", at(b, "help") .. " " .. at(b, "monitor"))
test("...and it says so", has(said(b), "Help and Monitor changed places"), said(b))
b.key("f6"); b.key("pgdn")
test("a page further than the last there is", has(b.rows()[3], "page 2/2") and tab(b).carry.to == 16, b.rows()[3])
b.key("pgdn"); eq("...and no further", 30, tab(b).carry.to)
quit(b)
eq("the quit key puts it back", 1, at(b, "help"))
test("...and is not the way out of the shell", b.S.tabs[b.S.activeTab].type == "shell" and not tab(b).carry and gone())
b.key("f6"); b.key("enter")
test("dropped where it was, nothing is written about it", b.S.lastOut == nil)

print("=== the tile's menu ===")
pick(b, "monitor"); b.key("f3")
test("F3 opens it beside the tile", b.S.ctxOpen and has(b.screen(), "Name and Sign") and has(b.screen(), "Reset Desktop"), b.screen())
test("the last row says what to type for the same", has(b.rows()[25], "Or type: monitor"), b.rows()[25])
b.key("down")
test("...for each entry", has(b.rows()[25], "Or type: desktop move Monitor 9"), b.rows()[25])
quit(b); test("the quit key closes it", not b.S.ctxOpen and has(b.rows()[25], "Memory"), b.rows()[25])
b.key("f3"); choose(b, "Move")
test("Move is F6", tab(b).carry and tab(b).carry.id == "monitor"); b.type("3"); b.key("enter")
eq("...a digit is a place on the page", 3, at(b, "monitor"))

print("=== hide, and bring back ===")
pick(b, "tutorial"); b.key("f8")
eq("F8 hides it without a question", nil, at(b, "tutorial"))
test("...and says how to have it back", has(said(b), "F3, Hidden Tiles") and has(said(b), "desktop show Tutorial"), said(b))
b.key("f3"); test("the menu counts them", has(b.screen(), "Hidden Tiles (1)"), b.screen())
choose(b, "Hidden Tiles"); test("...and lists them", b.S.ctxOpen and has(b.screen(), "Tutorial")); choose(b, "Tutorial")
eq("back, where it was", 4, at(b, "tutorial"))
for _, id in ipairs({ "monitor", "settings", "help", "tutorial", "logout", "actions" }) do pick(b, id); b.key("f8") end
eq("all of them can go", 0, #tab(b).apps)
test("...and the screen says how to have them back", has(b.screen(), "Every tile is hidden. F3 has them"), b.screen())
b.key("f3"); choose(b, "Hidden Tiles"); choose(b, "Show all 6")
eq("all back at once", 6, #tab(b).apps)

print("=== a name and a sign ===")
pick(b, "settings"); b.key("f3"); choose(b, "Name and Sign")
test("the box has what there is", has(b.screen(), "Settings") and has(b.screen(), "Name and Sign") and has(b.screen(), "Save"), b.screen())
for _ = 1, 8 do b.key("back") end
b.type("Knobs"); b.key("enter"); b.type("K"); b.key("enter")
eq("both are kept", "Knobs K", line(b, "settings").name .. " " .. line(b, "settings").sign)
test("...drawn", has(b.screen(), "Knobs")); test("...said", has(said(b), "desktop rename Settings Knobs"), said(b))
b.key("f3"); choose(b, "Name"); for _ = 1, 5 do b.key("back") end
b.key("enter"); b.key("back"); b.key("enter")
test("empty is its own again", sel(b).label == "Settings" and not line(b, "settings").name, sel(b).label)

print("=== shortcuts ===")
b.disk.put("/home/alice/notes.txt", "hello notes")
b.key("f7")
test("F7 asks for the three things, and explains {File}", has(b.screen(), "New Shortcut") and has(b.screen(), "Command")
  and has(b.screen(), "{File}"), b.screen())
b.key("enter"); b.key("enter"); b.key("enter")
test("with nothing in it the box says what is missing and stays", has(b.screen(), "It needs a name") or has(b.screen(), "it needs a name"), b.screen())
b.type("Show"); b.key("enter"); b.type("cat {File}"); b.key("enter"); b.key("right"); b.key("right"); b.key("enter")
local sc = sel(b)
test("made, selected, with the sign that was picked", sc.shortcut and sc.label == "Show" and sc.cmd == "cat {File}" and sc.glyph == "●",
  tostring(sc.label) .. " " .. tostring(sc.glyph))
test("...and it says how it is typed", has(said(b), "desktop add Show cat {File}"), said(b))
b.key("enter")
test("opened, it asks for File", has(b.screen(), "File") and has(b.screen(), "Run") and has(b.screen(), "cat {File}"), b.screen())
b.key("enter"); test("...which has to be there", has(b.screen(), "File is needed"), b.screen())
b.type("notes.txt"); b.key("enter")
test("...and runs", has(b.screen(), "hello notes"), b.screen())
b.key("enter"); quit(b)
test("the question left: nothing runs", not has(said(b), "No such") and b.S.tabs[b.S.activeTab].type == "shell")
b.key("enter"); b.type("x; rm notes.txt"); b.key("enter")
test("an answer is one word, whatever is in it", b.disk.data("/home/alice/notes.txt") == "hello notes")
b.key("f3"); choose(b, "Change"); b.key("enter"); b.key("back"); b.type("}")
b.key("enter"); b.key("enter")
eq("its command can be changed", "cat {File}", line(b, sc.id).run)
b.key("f7"); b.type("show"); b.key("enter"); b.type("x"); b.key("enter"); b.key("enter")
test("a second of that name is refused, in the box", has(b.screen(), "already") and has(b.screen(), "New Shortcut"), b.screen())
quit(b)
pick(b, sc.id); b.key("f8")
test("F8 on one asks: hide or delete", has(b.screen(), "Delete") and has(b.screen(), "Hide"), b.screen())
b.type("d")
test("deleted", not line(b, sc.id) and has(said(b), "It ran: cat {File}"), said(b))

b.cmd("cat notes.txt"); b.cmd("desktop")
menu(b, "Desktop"); choose(b, "From Last Command")
test("the last command, and not the word that opened this", has(b.screen(), "cat notes.txt"), b.screen())
b.key("enter"); b.key("enter"); b.key("enter")
eq("...is a tile", "cat notes.txt", sel(b).cmd)
b.type("echo typed"); b.key("f7")
test("what stands at the prompt goes into a new one", has(b.screen(), "echo typed"), b.screen())
quit(b); for _ = 1, 10 do b.key("back") end

b.key("f2"); require("shell.panels.helpers").refreshBrowser(b.S); b.select("notes.txt")
menu(b, "File"); choose(b, "Make Shortcut")
test("from the file list", has(b.screen(), "open /home/alice/notes.txt"), b.screen())
b.key("enter"); b.key("enter"); b.key("enter")
test("...it says where it went", has(said(b), "notes.txt is on the Desktop, at"), said(b))
b.key("f2"); eq("...and it is there", "open /home/alice/notes.txt", pick(b, "sc:2") and sel(b).cmd)
do                                          -- {v2} in a file's name is no question
  b.disk.put("/home/alice/plan{v2}.txt", "the second plan\n")
  b.key("f2"); require("shell.panels.helpers").refreshBrowser(b.S); b.select("plan{v2}.txt")
  menu(b, "File"); choose(b, "Make Shortcut")
  b.key("enter"); b.key("enter"); b.key("enter")
  b.type("desktop open plan{v2}.txt"); b.key("enter")
  test("a file with braces in its name opens from its tile", has(b.screen(), "the second plan"), b.screen())
  while #b.S.tabs > 1 do b.ctrl("q") end
  b.key("f2"); b.type("desktop rm plan{v2}.txt"); b.key("enter")
  b.disk.put("/home/alice/plan{v2}.txt", nil)
end

print("=== reset ===")
menu(b, "Desktop"); choose(b, "Reset Desktop")
test("it asks, and the shortcuts can stay", has(b.screen(), "Your shortcuts (2) can stay") and has(b.screen(), "Keep shortcuts"), b.screen())
b.key("enter"); test("Enter is Cancel", b.disk.data(CFG) ~= nil and #saved(b).tiles > 2)
menu(b, "Desktop"); choose(b, "Reset Desktop"); b.type("k")
eq("kept: only they are in the file", 2, #saved(b).tiles)
eq("...and every tile is where it came", "1 2 3 4 5", at(b, "monitor") .. " " .. at(b, "settings") .. " " .. at(b, "help") .. " "
  .. at(b, "tutorial") .. " " .. at(b, "logout"))
menu(b, "Desktop"); choose(b, "Reset Desktop"); b.type("e")
eq("everything: the file is gone", nil, b.disk.data(CFG))

print("=== the bar ===")
b.S.cmdline = ""
menu(b, "Desktop"); choose(b, "File List"); eq("File List is F2", "files", tab(b).view); b.key("f2")
b.disk.put("/home/alice/.menu.cfg", 'return { { label = "Mine", cmd = "whoami", menu = "File" } }')
b.S.menuDefs = require("shell.panels.draw").buildMenuDefs(b.S); b.key("f2"); b.key("f2")
test("an item somebody put in File is there over the tiles too", has(b.rows()[1], "File") and menu(b, "File")
  and #require("shell.panels.draw").menus(b.S)[b.S.menuOpen].items == 1, b.rows()[1])
quit(b); quit(b)

pick(b, "logout"); menu(b, "Desktop")
test("its commands are about the tile that is selected", has(b.rows()[25], "Or type: desktop open 'Log Out'"), b.rows()[25])
quit(b); quit(b)

print("=== every entry of it does something ===")
do
  local draw = require("shell.panels.draw")
  local edit = assert(loadfile("tos/shell/panels/deskedit.lua"))()
  local n = 0
  for _, m in ipairs(draw.menus(b.S)) do
    for _, it in ipairs(m.items) do
      local verb = it.action and it.action:match("^desk:([^:]+)")
      if verb then
        n = n + 1
        test("desk:" .. verb, edit.verbs[verb] ~= nil)
        test("...and its command is named", it.cmd or verb == "files", it.label)
      end
    end
  end
  test("(there are some)", n > 6, n)
end

print("=== the box asks as a line does ===")
b.key("f7")
for _ = 1, 30 do b.type("a") end
b.key("enter")
b.paste("echo " .. ("x"):rep(60) .. "\nEND")
test("a long line shows its end, where it is being typed", has(b.screen(), "xxx END"), b.screen())
b.key("home"); b.type("print "); b.key("del"); b.key("end"); b.key("back"); b.key("left"); b.type("_"); b.key("right")
b.key("up"); test("...and its beginning when it is left", has(b.screen(), "Command  print cho xxx"), b.screen())
b.key("tab"); b.key("tab"); b.key("left"); b.key("tab"); b.key("right"); b.key("left"); b.key("enter")
eq("what was typed, pasted and taken out", "print cho " .. ("x"):rep(60) .. " E_N", sel(b).cmd)
eq("a name is as long as it may be", ("a"):rep(24), sel(b).label)
eq("...and Left from the first sign is the last", require("shell.panels.deskmodel").SIGNS[
  #require("shell.panels.deskmodel").SIGNS], sel(b).glyph)
package.loaded["shell.panels.deskmodel"] = nil
b.key("f7"); b.type("Cancelled"); b.key("up"); b.key("enter")
test("the last button leaves", not has(b.screen(), "Cancelled"), b.screen())

print("=== saving ===")
b = seat()
pick(b, "help"); b.key("f6"); b.type("9"); b.key("enter")
local before = b.disk.data(CFG)
b.disk.opts.room, b.disk.saysFull = 20, true
b.key("f6"); b.type("7"); b.key("enter")
test("a full disk keeps the old layout", b.disk.data(CFG) == before and at(b, "help") == 9, b.disk.data(CFG))
test("...and says so", has(said(b), "ot saved"), said(b))
b.disk.opts.room = nil
-- The same person at another seat moved something meanwhile.
local model = require("shell.panels.deskmodel")
local other = saved(b); model.hide(other, "tutorial"); b.disk.put(CFG, model.encode(other))
package.loaded["shell.panels.deskmodel"] = nil
pick(b, "help"); b.key("f6"); b.type("7"); b.key("enter")
test("another seat's change is not lost", line(b, "tutorial").hidden and line(b, "help").at == 7)
eq("...and is on this screen now", nil, at(b, "tutorial"))
b.disk.put(CFG, "return {{{"); pick(b, "help"); b.key("f6"); b.type("8"); b.key("enter")
test("a damaged file is not written over, and the way out is named", b.disk.data(CFG) == "return {{{" and has(said(b), "desktop reset"), said(b))
menu(b, "Desktop"); choose(b, "Reset Desktop"); b.type("r")
eq("...which works", nil, b.disk.data(CFG))

b.disk.put(CFG, 'return { version = 9, grid = { 5, 3 }, tiles = { { id = "help", at = 9 } } }')
b.key("f2"); b.key("f2")
eq("a newer TOS's file is used as far as it is known", 9, at(b, "help"))
pick(b, "help"); b.key("f6"); b.type("7"); b.key("enter")
test("...and not written over", has(b.disk.data(CFG), "version = 9") and has(said(b), "newer TOS"), said(b))

b = seat({ put = { ["/etc/desktop.cfg"] = "return {{{" } })
pick(b, "help"); b.key("f6"); b.type("9"); b.key("enter")
eq("the machine's that cannot be read is in nobody's way", 9, line(b, "help").at)

b = seat({ user = "guest", put = { ["/public/.desktop.cfg"] = 'return { version = 1, grid = { 5, 3 }, tiles = { { id = "help", at = 9 } } }' } })
eq("what lies in the guests' folder is nobody's Desktop", 3, at(b, "help"))
pick(b, "help"); b.key("f6"); b.type("9"); b.key("enter")
test("a guest is told why not", has(said(b):lower(), "a guest has no folder"), said(b))

print("=== a tier-1 screen, 50 by 16 ===")
b = seat({ tier = 1 })
b.D.getGpu().setResolution(50, 16)
require("kernel.screen").onResized(nil, 50, 16)     -- the kernel's half (kernel/init.lua)
b.send("screen_resized", "screen0", 50, 16)
eq("it is one", "50x16", b.S.W .. "x" .. b.S.H)
local rows = b.rows()
test("the legend has room for the keys that matter", has(rows[14], "F2 Files") and has(rows[14], "F3 Tile")
  and has(rows[14], "F6 Move"), rows[14])
pick(b, "help"); b.key("f6")
test("carrying: what to press", has(b.rows()[14], "Moving Help to 3") and has(b.rows()[14], "Enter Drop it")
  and has(b.rows()[14], "Cancel"), b.rows()[14])
b.key("up"); b.key("up")
test("the list shows the order as it would be", has(b.rows()[4], "Help") and has(b.rows()[5], "Monitor"), b.screen())
b.key("up"); eq("...and has an end", 1, tab(b).carry.to)
b.key("enter")
eq("dropped", "help monitor settings tutorial logout actions", (function()
  local t = {}; for i, a in ipairs(tab(b).apps) do t[i] = a.id end; return table.concat(t, " ") end)())
b.key("f7"); b.type(("n"):rep(24)); b.key("enter"); b.type("x"); b.key("enter"); b.key("enter"); b.key("f6")
test("a long name leaves room for the two keys that end it", has(b.rows()[14], "Enter Drop it") and has(b.rows()[14], "Cancel"),
  b.rows()[14])
quit(b); b.key("f8"); b.type("d")
b.key("f7"); b.type("Who"); b.key("enter"); b.type("whoami"); b.key("enter")
test("...and nothing of the row under it shows beside it", not b.rows()[13]:find("%w"), b.rows()[13])
test("the form fits", has(b.screen(), "New Shortcut") and has(b.screen(), "[ Save ]") and has(b.screen(), "Sign"), b.screen())
b.key("enter"); eq("...and works", "whoami", sel(b).cmd)
b.key("f3"); test("so does the tile's menu", has(b.screen(), "Reset Desktop") and has(b.rows()[16], "Or type: whoami"), b.screen())
quit(b)

print("=== the Desktop tab of split mode ===")
b = seat({ before = function() _G._TOS.bootcfg.ui = "split" end })
b.cmd("desktop")
local d = b.S.tabs[b.S.activeTab]
eq("it is a tab", "desktop", d.type)
test("its last row names the keys", has(b.rows()[25], "F3 Tile") and has(b.rows()[25], "F6 Move"), b.rows()[25])
b.key("f6"); test("carrying has its own row", has(b.rows()[25], "Enter Drop it"), b.rows()[25])
b.type("9"); b.key("enter")
eq("the tile is there", 9, d.apps[d.sel].at)
test("...and it says so on the tab", has(b.rows()[24], "at 9 now"), b.rows()[24])
f9(b); test("F9 stays on the tab, with the Desktop menu", b.S.activeTab ~= 1 and b.S.menuFocused and has(b.rows()[1], "Desktop"))
b.S.menuIdx = 1; b.key("enter"); test("...which opens over it", has(b.screen(), "New Shortcut"), b.screen()); choose(b, "Hide")
eq("...and works", 6, #d.apps)

if not MOUSE then print("  (the mouse driver is not here: its tests were not run)")
else
  print("=== the mouse ===")
  package.path = package.path
  b = seat({ put = { ["/usr/lib/mouse.lua"] = MOUSE } })
  package.loaded["mouse"] = load(MOUSE, "=mouse")()
  local function xy(place)     -- the middle of a place on an 80x25 screen
    local c, r = (place - 1) % 5, math.floor((place - 1) / 5)
    return 2 + c * 16 + 6, 4 + r * 5 + 1
  end
  local function press(p, btn) local x, y = xy(p); b.send("touch", "scr", x, y, btn or 0, "player") end
  local function dragTo(p) local x, y = xy(p); b.send("drag", "scr", x, y, 0, "player") end
  local function letGo(p) local x, y = xy(p); b.send("drop", "scr", x, y, 0, "player") end
  press(3); test("a press selects", sel(b).id == "help" and #b.S.tabs == 1)
  letGo(3); test("letting go opens", #b.S.tabs > 1 or b.S.outLines ~= nil or said(b) ~= "", b.screen())
  b.S.activeTab = 1; b.S.outLines, b.S.lastOut = nil, nil
  press(3); dragTo(3); test("a hand that shakes carries nothing", not tab(b).carry and gone())
  dragTo(8); test("dragging carries it", tab(b).carry and tab(b).carry.to == 8 and has(b.screen(), "Moving Help to 8"), b.screen())
  dragTo(12); letGo(12)
  eq("...to where it is dropped", 12, at(b, "help"))
  press(12); dragTo(9); b.send("drop", "scr", -1, -1, 0, "player")
  eq("let go outside the screen: it stays where it was", 12, at(b, "help"))
  press(1, 1); test("the right button opens the tile's menu there", b.S.ctxOpen and sel(b).id == "monitor" and b.S.ctxX == 8, b.S.ctxX)
  letGo(1); test("...and letting go leaves it open", b.S.ctxOpen)
  quit(b); press(9, 1)
  test("on an empty place it is the Desktop's", b.S.ctxOpen and b.S.ctxItems[1].label == "New Shortcut" and not has(b.screen(), "Name and Sign"))
  choose(b, "New Shortcut"); b.type("Who"); b.key("enter"); b.type("whoami"); b.key("enter"); b.key("enter")
  eq("...and what is made there is put there", 9, at(b, "sc:1"))
  local row = b.rows()[22]
  local x = #row:sub(1, row:find("F6 Move", 1, true) - 1):gsub("[\128-\191]", "") + 1
  b.send("touch", "scr", x + 1, 22, 0, "player"); b.send("drop", "scr", x + 1, 22, 0, "player")
  test("the words 'F6 Move' can be clicked", tab(b).carry ~= nil)
  press(4); eq("...and a click says where to", 4, at(b, "sc:1")); test("", not tab(b).carry); letGo(4)
  -- A block touched in the world: presses, and never a release.
  b.S.outLines, b.S.lastOut = nil, nil
  press(4); test("with no release, a first touch selects", b.S.lastOut == nil and b.S.outLines == nil)
  press(4); test("...a second one opens", has(b.screen(), "alice") and (b.S.lastOut or b.S.outLines), b.screen())
  b.S.outLines, b.S.lastOut = nil, nil
  press(4); test("...and from then on the first does", b.S.lastOut or b.S.outLines)
end

print("")
print(string.format("Results: %d passed, %d failed", passed, failed))
if failed > 0 then print("*** TESTS FAILED ***"); os.exit(1) end
print("All tests passed.")
