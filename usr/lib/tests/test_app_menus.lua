-- ╔══════════════════════════════════════════════════════════════╗
-- ║  Test: the menus and bottom rows of the app tabs              ║
-- ║                                                               ║
-- ║  Settings, Chat, the Monitor, and the add-ons' Mail, Intercom ║
-- ║  and HELPER at fixture_shell.lua's seat: what is in them does ║
-- ║  what their keys do, what cannot be done is off, and the row  ║
-- ║  at the bottom says what matters in each. The menus           ║
-- ║  themselves are in test_tab_menus.lua.                        ║
-- ╚══════════════════════════════════════════════════════════════╝
-- Run: lua usr/lib/tests/test_app_menus.lua   (from TOS-Dev)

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

-- Beside TOS-Dev here, inside it on the public dev branch.
local EXTRAS = (function()
  for _, p in ipairs({ here .. "../../../../TOS-Extras/", "../TOS-Extras/", "TOS-Extras/" }) do
    local fh = io.open(p .. "modules/mail/usr/lib/mailapp.lua", "rb")
    if fh then fh:close(); return p end
  end
end)()

local function front(b) return b.S.tabs[b.S.activeTab] end
local function last(b) local r = b.rows(); return r[#r] end
local function menus(b) return require("shell.panels.draw").menus(b.S) end
local function entry(b, menu, label)
  for _, m in ipairs(menus(b)) do
    if m.label == menu then for _, it in ipairs(m.items) do if it.label == label then return it end end end
  end
end
--- F9, the menu with this name, and the entry with this one; Enter on it.
local function choose(b, menu, label)
  b.send("key_down", "kb", 0, 67, "player")
  for i, m in ipairs(menus(b)) do
    if m.label == menu then
      b.S.menuIdx = i; b.key("enter")
      for k, it in ipairs(m.items) do if it.label == label then b.S.menuSel = k; b.key("enter"); return true end end
    end
  end
  return false
end
local function shut(b) b.S.menuOpen, b.S.menuFocused = nil, false; b.S.drawAll() end
--- F9, Enter: the menus with what is in them.
local function open(b) b.send("key_down", "kb", 0, 67, "player"); b.key("enter") end
--- An entry as it is now, whether the menus are open or not.
local function see(b, menu, label)
  open(b)
  local it = entry(b, menu, label)
  shut(b)
  return it or {}
end
--- Every entry of the tab's own menus does something: a key there is, a
--- command, or a function; and so does every key on its bottom row.
local function sound(b, name)
  local keys, bad = require("shell.keys"), nil
  open(b)
  for i, label in ipairs(require("shell.panels.apps").need(front(b).type).bar) do
    local m = menus(b)[i]
    if m.label ~= label then bad = "the bar says " .. label .. " and the menu " .. m.label end
    for _, it in ipairs(m.items) do
      if not (it.sep or it.run or it.action or it.off or keys.press(it.press or it.key, "x")) then bad = it.label end
    end
  end
  shut(b)
  test(name .. ": every entry can be done", bad == nil, bad)
end

print("=== Settings ===")
local b = bench.new({ user = "alice", ui = "panels" })
require("kernel.theme").init({ display = b.D, securefs = b.S.F })      -- as the kernel does
b.cmd("settings")
b.key("right")
test("one colour: the row goes on naming the theme that is on the screen", has(b.screen(), "« default »")
  and has(b.screen(), "Tier 2"), b.screen())
b.send("key_down", "kb", 0, 67, "player"); b.key("right"); b.key("enter")
test("...and the menu offers no other", entry(b, "Theme", "Next").off and entry(b, "Theme", "Previous").off)
shut(b)
b.D.isMonochrome = function() return false end
test("its menus are first on the bar", b.rows()[1]:find("^%s*Page   Theme   "), b.rows()[1])
test("the row says that nothing is waiting to be saved", has(last(b), "  saved │ ") or has(last(b), " saved │ "), last(b))
b.key("right")
test("a theme that is only tried is not saved, and it says so", has(last(b), "theme not saved"), last(b))
choose(b, "Page", "Language")
test("Page goes to one", has(b.screen(), "UI language"), b.screen())
open(b)
test("...and the one that is up is off", entry(b, "Page", "Language").off, b.screen())
shut(b)
choose(b, "Theme", "Save as My Theme")
test("Theme saves from any page", b.disk.data("/home/alice/.theme.cfg") and has(last(b), " saved │ "), last(b))
b.send("key_down", "kb", 0, 67, "player"); b.key("right"); b.key("enter")
test("...and then there is nothing to save", has(entry(b, "Theme", "Save as My Theme").off or "", "as it was saved"))
shut(b)
local was = require("kernel.theme").current().preset
choose(b, "Theme", "Next")
test("Next tries another", require("kernel.theme").current().preset ~= was)
choose(b, "Theme", "Previous")
eq("Previous goes back", was, require("kernel.theme").current().preset)
b.ctrl("q"); b.cmd("theme set " .. was); b.cmd("settings")
test("saved at the prompt is saved here", has(last(b), " saved │ "), last(b))
choose(b, "Page", "Close"); eq("Close closes", 1, #b.S.tabs)

b.cmd("settings"); sound(b, "Settings")

print("=== the Monitor ===")
do
  b = bench.new({ user = "root", ui = "panels" })
  local did, rows = {}, {
    { kind = "kernel", id = "kernel", depth = 0, last = true, label = "TOS", under = 4 },
    { kind = "proc", id = "p2", depth = 1, pid = 2, owner = "root", state = "waiting", cpu = 0.1, label = "Shell",
      doing = "running", canAct = true, under = 1, procs = 1 },
    { kind = "proc", id = "p8", depth = 2, last = true, pid = 8, owner = "root", state = "waiting", cpu = 0.1,
      label = "tetris", canAct = true, under = 0, procs = 0 },
    { kind = "group", id = "services", depth = 1, last = true, label = "Services", under = 1 },
    { kind = "svc", id = "s:web", depth = 2, last = true, name = "web", label = "web", canAct = true, running = true,
      status = "running", under = 0 } }
  _G._TOS.kernel.monitorList = function() return { vitals = "up 5s", rows = rows } end
  _G._TOS.kernel.monitorAct = function(what, id) did[#did + 1] = what .. " " .. tostring(id); return true, 1 end
  local function at(id)
    local t = front(b)
    for i, r in ipairs(t.rows) do if r.id == id then t.sel = i end end
    b.S.drawAll()
  end
  require("shell.panels.monitorapp").open(b.S); b.S.drawAll()
  test("its menus are first on the bar", b.rows()[1]:find("^%s*Process   View   "), b.rows()[1])
  test("the row says which one it is on, and what the keys do", has(last(b), "2/5 │ Enter Switch · K Kill"), last(b))
  sound(b, "the Monitor")
  test("the shell that shows it is not to be killed from here", has(see(b, "Process", "Kill").off or "", "exit"))
  at("p8")
  eq("the command for the same is that of the selected row", "kill 8", see(b, "Process", "Kill").typed)
  test("...and it has no branch to close", see(b, "View", "Close Branch").off)
  choose(b, "Process", "Kill"); eq("Kill is K", "kill 8", did[#did])
  choose(b, "Process", "Keep Resident (TSR)"); eq("Resident is T", "tsr 8", did[#did])
  at("s:web")
  test("a service says what Enter would do to it", has(last(b), "Enter Stop") and not has(last(b), "K Kill"), last(b))
  test("...and that it is no process", has(see(b, "Process", "Kill").off or "", "not a process"))
  eq("...with its command", "service stop web", see(b, "Process", "Stop").typed)
  choose(b, "Process", "Stop"); eq("Stop is Enter", "svc web", did[#did])
  at("services")
  test("a group has nothing for Enter in the menu", see(b, "Process", "Switch").off)
  choose(b, "View", "Close Branch"); eq("Close Branch is Left", 4, #front(b).rows)
  choose(b, "View", "Open Branch"); eq("Open Branch is Right", 5, #front(b).rows)
  choose(b, "View", "More Details"); test("More Details is D", front(b).more and see(b, "View", "Fewer Details").label)
  choose(b, "View", "Close"); eq("Close closes it", 1, #b.S.tabs)
end

print("=== Chat ===")
local sent, hear, peers = {}, nil, {
  { address = "aaaa1111-0000", hostname = "bravo", level = 2 },
  { address = "bbbb2222-0000", hostname = "tos", level = 2 },
  { address = "cccc3333-0000", hostname = "tos", level = 2 },
  { address = "dddd4444-0000", hostname = "stranger", level = 1 },
}
local TRUST = { LEVEL = { TRUSTED = 2 }, listPeers = function() return peers end,
  getLevel = function() return 2 end, getPeer = function() return { hostname = "bravo" } end }
local NET = {
  getProtocol = function() return { TYPE = { MSG = "MSG", MSG_ACK = "MSG_ACK" }, makePacket = function() return {} end } end,
  getTrust = function() return TRUST end, getHostname = function() return "here" end,
  on = function(kind, cb) if kind == "MSG" then hear = cb end; return 1 end, off = function() end, send = function() end,
  sendMessage = function(addr, text) sent[#sent + 1] = addr:sub(1, 4) .. ":" .. text; return true, nil, 1 end,
}
local function chat(user, h)
  local b2 = bench.new({ user = user, ui = "panels", net = NET, put = { ["/etc/chat-groups.cfg"] = 'return { crew = { "bravo" } }' } })
  b2.S.NM = NET
  if h then
    b2.D.getGpu().setResolution(50, h); require("kernel.screen").onResized(nil, 50, h)
    b2.send("screen_resized", "screen0", 50, h)
  end
  require("shell.panels.chatapp").open(b2.S); b2.S.drawAll()
  return b2
end
b = chat("alice")
test("the row says who hears it", has(last(b), "to bravo, tos and 1 more"), last(b))
sound(b, "Chat")
b.type("hello")
choose(b, "To", "bravo")
eq("To puts the name in front of what is typed", "bravo: hello", front(b).input)
choose(b, "To", "@crew")
eq("...a group's instead", "@crew: hello", front(b).input)
open(b); test("two called tos are told apart by address", entry(b, "To", "bbbb2222") and entry(b, "To", "cccc3333") and not entry(b, "To", "tos"))
test("one who is not trusted is not there", not entry(b, "To", "stranger") and not entry(b, "To", "dddd4444"))
shut(b)
choose(b, "To", "bravo"); choose(b, "Chat", "Send")
eq("Send is Enter", "aaaa:hello", sent[#sent])
test("...and is off with nothing typed", (function()
  open(b)
  local off = entry(b, "Chat", "Send").off; shut(b); return off end)())
b.type("half a")
choose(b, "Groups", "List")
test("List answers in the tab, and what was being typed stays", has(b.screen(), "@crew") and front(b).input == "half a", b.screen())
open(b)
test("an ordinary user cannot change the machine's groups, and sees that", entry(b, "Groups", "New").off and not entry(b, "Groups", "List").off)
shut(b)
for i = 1, 40 do require("shell.panels.chatapp").addMessage(front(b), "line " .. i) end
choose(b, "Chat", "Older")
test("Older goes up", (front(b).scroll or 0) > 0)
hear({ payload = { text = "news" } }, "aaaa1111-0000"); b.S.drawAll()
test("what comes in below is counted", has(last(b), "1 new below"), last(b))
choose(b, "Chat", "Newer")
test("...until one is there", not has(last(b), "new below") and has(b.screen(), "news"), last(b))
choose(b, "Chat", "Wipe the Tab"); test("Wipe the Tab", not has(b.screen(), "line 40"))
choose(b, "Chat", "Quit"); eq("Quit closes it", 1, #b.S.tabs)

b = chat("adam", 16)
choose(b, "Groups", "New")
eq("an administrator's New begins the line", "/group new ", front(b).input)
test("50 columns: who hears it and the way out", has(last(b), "to bravo, tos") and has(last(b), "^Q Close"), last(b))
peers = {}
b = chat("adam")
open(b)
test("with nobody to write to, To says what to do", entry(b, "To", "Nobody is trusted yet").off)
shut(b); test("...and the row says so", has(b.S._row.facts[1], "nobody trusted yet"))

if not EXTRAS then print("  (TOS-Extras is not here: Mail, the Intercom and HELPER were not run)")
else
  package.path = EXTRAS .. "modules/mail/usr/lib/?.lua;" .. EXTRAS .. "modules/intercom/usr/lib/?.lua;" .. package.path

  print("=== Mail ===")
  b = bench.new({ user = "alice", ui = "panels", net = NET })
  _G._TOS.net = NET
  b.S.NM = NET
  local mail = require("mail")
  local box = { { from = "aaaa1111", fromUser = "bob", subject = "first", body = "one", ts = 1, readable = true },
                { from = "aaaa1111", fromUser = "bob", subject = "second", body = "two", ts = 2, readable = true, read = true } }
  mail.inboxBox = function() return {
    list = function() return box end, get = function(_, i) return box[i] end,
    unread = function() local n = 0; for _, m in ipairs(box) do if not m.read then n = n + 1 end end; return n end,
    markRead = function(_, i) box[i].read = true end, delete = function(_, i) return table.remove(box, i) end,
  } end
  mail.tick, mail.pending, mail.running = function() end, function() return 1 end, function() return true end
  require("mailapp").open(b.S); b.S.drawAll()
  test("its own menu, then the general ones", b.rows()[1]:find("^%s*Mail   Tools"), b.rows()[1])
  test("the row counts", has(last(b), "1 unread · 2 mails · 1 sending"), last(b))
  sound(b, "Mail")
  choose(b, "Mail", "Read")
  test("Read opens it", front(b).mode == "read" and has(b.screen(), "first"), b.screen())
  open(b)
  test("...and then the list is what one can go back to", entry(b, "Mail", "Read").off and not entry(b, "Mail", "Back to the List").off)
  shut(b)
  choose(b, "Mail", "Back to the List"); eq("...which works", "list", front(b).mode)
  choose(b, "Mail", "Delete"); choose(b, "Mail", "Delete")
  eq("Delete takes them", 0, #box)
  open(b)
  test("with none there is nothing to read or answer", entry(b, "Mail", "Read").off and entry(b, "Mail", "Reply").off
    and entry(b, "Mail", "Delete").off and not entry(b, "Mail", "Write").off)
  shut(b)
  choose(b, "Mail", "Write")
  test("Write asks to whom", has(b.screen(), "Compose mail") and has(b.screen(), "To ("), b.screen())
  b.ctrl("q")
  choose(b, "Mail", "Close"); eq("Close closes", 1, #b.S.tabs)

  print("=== the Intercom ===")
  b.disk.put("/var/pkg/installed/intercom.lua", "return {}")
  _G._TOS.pkg = { info = function(n) return n == "intercom" and {} or nil end }
  local ic = require("intercom")
  local said = {}
  ic.loadCatalog = function() return { { name = "evac", text = "Evacuate.", severity = "critical", start = 1, stop = 2 } }, {} end
  ic.loadSpool, ic.loadCfg = function() return {} end, function() return {} end
  ic.findDrive = function() return nil end
  ic.announce = function(o) said[#said + 1] = o.cue.name .. (o.localOnly and " here" or ""); return { sent = true, errors = {} } end
  require("intercomapp").open(b.S); b.S.drawAll()
  test("its row is the last one, with what stands in the drive", has(last(b), "no drive · 1 cue │ Enter Announce"), last(b))
  sound(b, "the Intercom"); open(b)
  test("no tape: it cannot be tested", has(entry(b, "Intercom", "Test Here").off or "", "no tape"))
  eq("the command that does the same has the cue's name", "intercom play evac", entry(b, "Intercom", "Announce").typed)
  shut(b)
  choose(b, "Intercom", "Announce")
  test("Announce does", said[1] == "evac" and has(b.screen(), "Announced 'evac'"), b.screen())
  choose(b, "Intercom", "Close"); eq("Close closes", 1, #b.S.tabs)

  print("=== HELPER ===")
  package.path = EXTRAS .. "modules/helper/usr/lib/?.lua;" .. package.path
  b = bench.new({ user = "alice", ui = "panels", before = function(B)
    B.disk.put("/usr/lib/helper.lua", "installed")
    B.disk.put("/var/pkg/installed/helper.lua", "return {}")
    B.fs.hostTime = function() return 1798000000 + math.floor(B.glass.clock) end
  end })
  _G._TOS.pkg = { info = function(n) return n == "helper" and {} or nil end }
  b.cmd("helper")
  test("off: the row and the menu offer to switch it on", has(last(b), " off │ Y On") and see(b, "Helper", "Switch It On").typed == "helper on",
    last(b))
  sound(b, "HELPER, off")
  choose(b, "Helper", "Switch It On")
  test("Switch It On does, and the row says so once", has(last(b), "On. Run things"), last(b))
  test("with nothing remembered there is nothing to run", see(b, "Helper", "Run").off and see(b, "Helper", "Leave Out").off)
  choose(b, "Helper", "Close"); eq("Close closes", 1, #b.S.tabs)
  for _ = 1, 3 do b.cmd("whoami"); b.cmd("uptime") end
  while #b.S.tabs > 1 do b.S.activeTab = 2; b.ctrl("q") end
  b.cmd("helper")
  test("the row counts the lines and names the keys", last(b):find(" %d lines? │ 1%-9 Run · Tab To the Prompt"), last(b))
  sound(b, "HELPER")
  local first = front(b).rows[1].show
  eq("the command for the same names the line", "helper 1", see(b, "Helper", "Run").typed)
  choose(b, "Helper", "Leave Out")
  test("Leave Out asks which way, as Del does", front(b).ask and has(b.screen(), "N not now"), b.screen())
  b.type("n")
  choose(b, "Helper", "To the Prompt")
  test("To the Prompt closes it and leaves the line there", #b.S.tabs == 1 and #b.S.cmdline > 0, b.S.cmdline)
  b.S.cmdline, b.S.cmdCursor = "", 1
  b.cmd("helper")
  choose(b, "Helper", "Switch HELPER Off")
  test("Switch HELPER Off runs `helper off`", b.S.habit == nil or b.S.habit == false, tostring(b.S.habit))
end

print("")
print(string.format("Results: %d passed, %d failed", passed, failed))
if failed > 0 then print("*** TESTS FAILED ***"); os.exit(1) end
print("All tests passed.")
