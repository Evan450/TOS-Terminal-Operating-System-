-- ╔══════════════════════════════════════════════════════════════╗
-- ║  logwall: what reaches the wall, whose lines, and how it is     ║
-- ║  drawn                                                          ║
-- ║                                                                 ║
-- ║  The two machines here are two REAL kernel.net instances with    ║
-- ║  real trust tables: the bytes one modem sends are handed to the  ║
-- ║  other. The log, the ipc channel and the kernel's serializer are ║
-- ║  the real ones too. Only the modem, the screen and the disk are  ║
-- ║  stand-ins.                                                      ║
-- ╚══════════════════════════════════════════════════════════════╝
-- Run: lua modules/logwall/test_logwall.lua   (from TOS-Extras)

local passed, failed = 0, 0
local function test(name, cond, detail)
  if cond then passed = passed + 1; print("  PASS: " .. name)
  else
    failed = failed + 1
    print("  FAIL: " .. name .. (detail ~= nil and ("  (" .. tostring(detail) .. ")") or ""))
  end
end

local TOS, HERE
-- On the public dev branch the add-ons are a folder inside TOS's own tree.
for _, c in ipairs({ { "../TOS-Dev/", "modules/logwall/" }, { "../../../TOS-Dev/", "" },
    { "", "../TOS-Extras/modules/logwall/" }, { "../", "modules/logwall/" },
    { "../../../", "" }, { "", "TOS-Extras/modules/logwall/" } }) do
  local f = io.open(c[1] .. "tos/kernel/net/init.lua", "rb")
  local g = f and io.open(c[2] .. "usr/lib/logwalld.lua", "rb")
  if f then f:close() end
  if g then g:close(); TOS, HERE = c[1], c[2]; break end
end
if not TOS then
  print("  FAIL: could not find TOS-Dev beside TOS-Extras")
  print("Results: 0 passed, 1 failed"); print("*** TESTS FAILED ***"); os.exit(1)
end
package.path = TOS .. "tos/?.lua;" .. TOS .. "tos/?/init.lua;"
  .. HERE .. "usr/modules/?.lua;" .. HERE .. "usr/modules/?/init.lua;" .. package.path

local clock = 100
package.loaded["computer"] = { uptime = function() return clock end,
  freeMemory = function() return 1e6 end, totalMemory = function() return 2e6 end }

local quiet = function() end
local function readAll(p) local f = assert(io.open(p, "rb")); local d = f:read("a"); f:close(); return d end
local LIB = readAll(HERE .. "usr/lib/logwalld.lua")

local WALL = "aaaa0000-0000-0000-0000-00000000000a"
local SRC  = "bbbb0000-0000-0000-0000-00000000000b"
local SECRET = "0123456789abcdefghijklmnopqrstuv"

-- One machine: a real kernel.net over a fake modem, a real log and a real
-- ipc of its own, and the service on top of them.
local function machine(myAddr, cfgText)
  local outbox, files, timers = {}, { ["/etc/logwall.cfg"] = cfgText }, {}
  package.loaded["component"] = {
    list = function(t)
      local done = t ~= "modem"
      return function() if done then return nil end; done = true; return myAddr, "modem" end
    end,
    proxy = function() return {
      open = quiet, isWireless = function() return false end,
      send = function(to, _, data) outbox[#outbox + 1] = data; return true end,
      broadcast = function(_, data) outbox[#outbox + 1] = data; return true end,
    } end,
  }
  for _, m in ipairs({ "kernel.net.trust", "kernel.net.meshctl", "kernel.net.mesh" }) do
    package.loaded[m] = nil
  end
  local fs = setmetatable({
    exists = function(p) return files[p] ~= nil end,
    readFile = function(p) return files[p] end,
    writeFile = function(p, c) files[p] = c; return true end,
  }, { __index = function() return function() return true end end })
  local log = dofile(TOS .. "tos/kernel/log.lua"); log.init({})
  local net = dofile(TOS .. "tos/kernel/net/init.lua")
  net.init({
    log = { info = quiet, warn = quiet, debug = quiet, error = quiet },
    config = { get = function() return nil end, deviceType = function() return "computer" end },
    event = { on = quiet }, fs = fs,
  })
  local ipc = dofile(TOS .. "tos/kernel/ipc.lua")
  local M = assert(load(LIB, "=logwalld.lua"))()
  local ok, why = M.start({ net = net, log = log, ipc = ipc, fs = fs,
    serialize = dofile(TOS .. "tos/kernel/serialize.lua"),
    event = { interval = function(_, fn) timers[#timers + 1] = fn; return #timers end,
              cancelTimer = function(id) timers[id] = nil end } })
  return { M = M, net = net, log = log, ipc = ipc, outbox = outbox, timers = timers, ok = ok, why = why,
    feed = function(self, seq) return self.ipc.call("logwall", { user = "kiosk", tier = 0 }, "since", seq or 0, 60) end }
end
local function trustEach(a, aAddr, b, bAddr)
  for _, pr in ipairs({ { a, bAddr }, { b, aAddr } }) do
    local t = pr[1].net.getTrust()
    assert(t.setLevel("root", pr[2], t.LEVEL.TRUSTED, 3))
    assert(t.setSecret("root", pr[2], SECRET, 3))
  end
end
local function carry(from, fromAddr, to)
  for _, data in ipairs(from.outbox) do to.net.handleIncoming(fromAddr, 42, 1, data) end
  for i = #from.outbox, 1, -1 do from.outbox[i] = nil end
end
local function texts(m)
  local t = {}
  for _, l in ipairs(m:feed().lines) do t[#t + 1] = (l.from and (l.from .. ": ") or "") .. l.text end
  return table.concat(t, "\n")
end

print("=== this machine's own log ===")
local w = machine(WALL, "{ min = \"warn\", accept = \"trusted\" }")
test("the service starts", w.ok == true, w.why)
w.log.warn("disk", "nearly full")
w.log.info("disk", "chatter")
w.log.info("notify", "[mail] a letter came")
w.log.warn("auth", "root failed to log in")
local t = texts(w)
test("a warning is on the wall", t:find("nearly full", 1, true) ~= nil, t)
test("what is below `min` is not", not t:find("chatter", 1, true), t)
test("a message box a program raised is, whatever its level", t:find("a letter came", 1, true) ~= nil, t)
test("a source only admins may read is not", not t:find("root failed", 1, true), t)
test("a guest's session may read the wall", w:feed() ~= nil)
test("no session at all may not", (w.ipc.call("logwall", nil, "since", 0, 60)) == nil)

local seq = w:feed().seq
w.log.error("a", "newer")
local more = w:feed(seq)
test("asked from where it was, it gives only what is new", #more.lines == 1 and more.lines[1].text == "newer", #more.lines)
for i = 1, w.M.KEEP + 20 do w.log.warn("flood", "n" .. i) end
local f = w:feed()
test("the feed is bounded", f.seq - f.first + 1 == w.M.KEEP, f.seq - f.first + 1)
test("...and one answer is too, with the newest kept", #f.lines == 60
  and f.lines[60].text == "n" .. (w.M.KEEP + 20), #f.lines)

print("=== a line from another machine, over the real mesh ===")
local function pair(cfgWall, cfgSrc)
  local a = machine(WALL, cfgWall or "{}")
  local b = machine(SRC, cfgSrc or ('{ forward_to = { "' .. WALL .. '" } }'))
  assert(a.ok and b.ok, tostring(a.why) .. tostring(b.why))
  trustEach(a, WALL, b, SRC)
  return a, b
end
local a, b = pair()
b.log.warn("reactor", "column 4 is hot")
b.log.warn("auth", "somebody tried root")
b.log.warn("mesh", "outbox is busy")
test("the sender has a timer to send by", b.timers[1] ~= nil)
b.timers[1]()
test("it sends", #b.outbox >= 1, #b.outbox)
test("...sealed: the words are not on the air", not table.concat(b.outbox):find("column 4", 1, true))
carry(b, SRC, a)
t = texts(a)
test("the wall shows it, named by the address this machine knows", t:find("bbbb0000: column 4 is hot", 1, true) ~= nil, t)
test("an admin-only source is not sent", not t:find("somebody tried", 1, true), t)
test("nor what the network itself logs", not t:find("outbox is busy", 1, true), t)
test("the wall confirms, and the sender stops holding it", (function()
  carry(a, WALL, b); return b.net.meshPending() == 0 end)(), b.net.meshPending())
test("what came in is not logged, so it cannot be sent on", (function()
  for _, e in ipairs(a.log.recent(64)) do if e.msg:find("column 4", 1, true) then return false end end
  return true end)())

a, b = pair()
b.log.warn("x", "from a machine that is only KNOWN")
b.M.flush()
do local tr = a.net.getTrust(); assert(tr.setLevel("root", SRC, tr.LEVEL.KNOWN, 3)) end
carry(b, SRC, a)
test("a peer that is no longer TRUSTED is not shown", not texts(a):find("only KNOWN", 1, true), texts(a))
test("...nor if its line reaches the service all the same", a.M.onMesh({ from = SRC, sealed = true,
  payload = { lines = { { l = 2, s = "x", t = "only KNOWN" } } } }) == false
  and not texts(a):find("only KNOWN", 1, true))

a, b = pair('{ accept = "none" }')
b.log.warn("x", "unwanted"); b.M.flush(); carry(b, SRC, a)
test("accept = none shows nobody's", not texts(a):find("unwanted", 1, true))
a, b = pair('{ accept = { "' .. WALL .. '" } }')
b.log.warn("x", "unlisted"); b.M.flush(); carry(b, SRC, a)
test("accept as a list shows only those on it", not texts(a):find("unlisted", 1, true))
a, b = pair('{ accept = { "' .. SRC .. '" } }')
b.log.warn("x", "listed"); b.M.flush(); carry(b, SRC, a)
test("...and does show one that is", texts(a):find("listed", 1, true) ~= nil, texts(a))
a, b = pair('{ accept = { "bbbb0000" } }', '{ forward_to = { "aaaa0000" } }')
b.log.warn("x", "by short address"); b.M.flush(); carry(b, SRC, a)
test("the start of an address will do, on both sides", texts(a):find("by short address", 1, true) ~= nil,
  tostring(b.M.status().problem) .. " / " .. texts(a))
b.net.getTrust().setLevel("root", "aaaa0000-0000-0000-0000-0000000000ff", b.net.getTrust().LEVEL.TRUSTED, 3)
b.log.warn("x", "to whom?"); b.M.flush()
test("...unless two trusted peers share it, and then it is said",
  #b.outbox == 0 and tostring(b.M.status().problem):find("more than one", 1, true) ~= nil, b.M.status().problem)
a, b = pair("{ accept = ")
b.log.warn("x", "after a typo"); b.M.flush(); carry(b, SRC, a)
test("a config that does not parse shows nobody else's lines", not texts(a):find("after a typo", 1, true))

print("=== what a line may be ===")
a = pair()
local function hand(msg) return a.M.onMesh(msg) end
local ok1 = hand({ from = SRC, sealed = false, payload = { lines = { { l = 2, s = "x", t = "in the clear" } } } })
test("a line that came unsealed is refused", ok1 == false and not texts(a):find("in the clear", 1, true))
hand({ from = SRC, sealed = true, payload = { lines = {
  { l = 99, s = "sys\ntem", t = "one\n[FATAL] fake\27[2J" .. string.rep("z", 5000) },
  { l = 2, s = {}, t = 42 }, { l = 2, s = "ok", t = "a\226\128\174b" }, { l = 2, s = "ok", t = "bad \255 byte" } } } })
local ls = a:feed().lines
local long
for _, l in ipairs(ls) do if l.text:find("fake", 1, true) then long = l end end
test("control characters cannot start a line of their own", long and not long.text:find("%c") and not long.source:find("%c"))
test("...it is cut to length", long and #long.text <= a.M.MAX_TEXT, long and #long.text)
test("...and an unknown level is brought into range", long and long.level == 4, long and long.level)
test("a right-to-left override is taken out", texts(a):find(": ab", 1, true) ~= nil, texts(a))
test("bytes that are not text are replaced", texts(a):find("bad ? byte", 1, true) ~= nil)
test("a message that is not a list of lines is refused", hand({ from = SRC, sealed = true, payload = {} }) == false)

a = pair()
for i = 1, 20 do
  local lines = {}
  for j = 1, 10 do lines[j] = { l = 2, s = "loud", t = "l" .. i .. "." .. j } end
  hand({ from = SRC, sealed = true, payload = { lines = lines } })
end
local n = 0
for _, l in ipairs(a:feed().lines) do if l.source == "loud" then n = n + 1 end end
test("one peer cannot fill the wall: 60 lines a minute", n <= a.M.PER_MINUTE and a.M.status().seq <= 62, a.M.status().seq)
clock = clock + 61
hand({ from = SRC, sealed = true, payload = { lines = { { l = 2, s = "loud", t = "later" } } } })
test("...and the wall says how many it left out", texts(a):find("140 lines not shown", 1, true) ~= nil)

print("=== a wall that is switched off ===")
a, b = pair()
for i = 1, 30 do b.log.warn("x", "m" .. i); b.M.flush() end
test("the sender leaves mail and chat their room in the outbox", b.net.meshPending() <= b.M.MESH_ROOM, b.net.meshPending())
test("...and says what it is waiting for", tostring(b.M.status().problem):find("undelivered", 1, true) ~= nil, b.M.status().problem)
for i = 1, 100 do b.log.warn("x", "n" .. i) end
test("...holding a bounded number of lines", b.M.status().waiting == b.M.HOLD, b.M.status().waiting)
test("stopping gives everything back", b.M.stop() and b.timers[1] == nil
  and not b.net.meshHasHandler("logwall") and (b.ipc.call("logwall", { user = "x" }, "status")) == nil)
local before = b.M.status().seq
b.log.warn("x", "after stop")
test("...the log too", b.M.status().seq == before)

-- ── Drawing ──────────────────────────────────────────────────────
print("=== the stream writer ===")
local view = require("logwall.view")
-- A screen that does what an OC screen does, so the picture is checked, not
-- the calls.
local function screen(W, H)
  local G = { cells = {}, copies = 0, sets = 0 }
  for y = 1, H do G.cells[y] = {}; for x = 1, W do G.cells[y][x] = " " end end
  G.getResolution = function() return W, H end
  G.getDepth = function() return 8 end
  G.setForeground, G.setBackground = quiet, quiet
  G.set = function(x, y, s)
    G.sets = G.sets + 1
    for _, c in utf8.codes(s) do if x >= 1 and x <= W and y >= 1 and y <= H then G.cells[y][x] = utf8.char(c) end; x = x + 1 end
  end
  G.fill = function(x, y, w0, h0, ch) for j = y, y + h0 - 1 do for i = x, x + w0 - 1 do G.cells[j][i] = ch end end end
  G.copy = function(x, y, w0, h0, tx, ty)
    G.copies = G.copies + 1
    local src = {}
    for j = 0, h0 - 1 do src[j] = {}; for i = 0, w0 - 1 do src[j][i] = G.cells[y + j][x + i] end end
    for j = 0, h0 - 1 do for i = 0, w0 - 1 do
      local r = G.cells[y + j + ty]; if r and r[x + i + tx] then r[x + i + tx] = src[j][i] end
    end end
  end
  G.row = function(y) return (table.concat(G.cells[y]):gsub("%s+$", "")) end
  return G
end
local G = screen(20, 6)
local S = view.stream(G, 20, 2, 4, 0)
S.clear()
for i = 1, 3 do S.put({ { "line " .. i, 1 } }) end
test("lines fill from the top", G.row(2) == "line 1" and G.row(4) == "line 3" and G.copies == 0)
for i = 4, 9 do S.put({ { "line " .. i, 1 } }) end
test("a full region scrolls", G.row(2) == "line 6" and G.row(5) == "line 9", G.row(2) .. "|" .. G.row(5))
test("...and leaves the rows around it alone", G.row(1) == "" and G.row(6) == "")
local calls = S.calls
S.put({ { "one more", 1 } })
test("a new line on a full screen is one copy and one set", S.calls - calls <= 3, S.calls - calls)
S.put({ { "a", 1 }, { "b", 2 }, { "c", 1 } })
test("several at once are one scroll", G.row(2) == "one more" and G.row(5) == "c", G.row(2))
local copies = G.copies
local many = {}; for i = 1, 30 do many[i] = { "big " .. i, 1 } end
S.put(many)
test("more than a screenful shows the last of it, with no scroll at all",
  G.row(2) == "big 27" and G.row(5) == "big 30" and G.copies == copies, G.row(2))
S.put({ { "x", 1 } })
test("...and it scrolls on from there", G.row(5) == "x" and G.row(2) == "big 28", G.row(2))

local rows = view.rows({ at = "12:30", level = 2, from = "bbbb0000", source = "reactor",
  text = "the quick brown fox jumps over the lazy dog and then some more words follow" }, 40)
test("a long line wraps under itself", #rows == 4 or #rows == 3, #rows)
local fits = true
for _, r in ipairs(rows) do if utf8.len(r) > 40 then fits = false end end
test("...every row fits", fits)
test("...with who said it first", rows[1]:find("^12:30 WARN bbbb0000 %[reactor%]") ~= nil, rows[1])
rows = view.rows({ at = "12:30", level = 1, source = "s", text = string.rep("word ", 200) }, 40)
test("a very long one is cut at " .. view.MAX_ROWS .. " rows", #rows == view.MAX_ROWS and rows[#rows]:find("%.%.%.$") ~= nil)
rows = view.rows({ at = "12:30", level = 1, source = "s", text = string.rep("é", 60) }, 40)
local whole = true
for _, r in ipairs(rows) do if not utf8.len(r) then whole = false end end
test("a character is never cut in half", whole)

-- ── The program, on the real service through the real ipc ─────────
print("=== the program ===")
local G2 = screen(60, 10)
local m = machine(WALL, "{}")
m.log.warn("disk", "nearly full")
package.loaded["component"] = { list = function() return function() return "gpu0" end end, proxy = function() return G2 end }
package.loaded["shell.keys"] = nil
local function runWith(steps, args, ipcTable)
  _G.ipc = ipcTable or { call = function(name, ...) return m.ipc.call(name, { user = "kiosk", tier = 0 }, ...) end }
  package.loaded["computer"].pullSignal = function()
    local s = table.remove(steps, 1)
    if type(s) == "function" then s(); return nil end
    if s then return table.unpack(s) end
    return "key_down", "kb", 113, 16
  end
  package.loaded["logwall"] = nil
  local mod = assert(load(readAll(HERE .. "usr/modules/logwall/init.lua"), "=logwall"))()
  local said = {}
  local ok, err = pcall(mod.commands.logwall, args or {}, function(s) said[#said + 1] = s end)
  _G.ipc = nil
  return ok, err or table.concat(said, "\n")
end
local seen = {}
local function look(key) return function() local r = {}; for y = 1, 10 do r[y] = G2.row(y) end; seen[key] = table.concat(r, "\n") end end
local ok, err = runWith({ look("first"),
  function() m.log.error("disk", "full now") end, look("second"),
  function() G2.fill(1, 1, 60, 10, "#") end, { "tos_focus" }, look("third"),
  function() m.M.stop() end, look("stopped"),
  function() m.M.start({ net = m.net, log = m.log, ipc = m.ipc, fs = { exists = function() return false end },
    serialize = require("kernel.serialize"), event = { interval = quiet, cancelTimer = quiet } }) end,
  function() m.log.warn("disk", "after the restart") end, look("restarted") })
test("it runs and quits on a key", ok, err)
test("it shows what was there", seen.first and seen.first:find("nearly full", 1, true) ~= nil, seen.first)
test("...then what comes", seen.second and seen.second:find("ERR  [disk] full now", 1, true) ~= nil, seen.second)
test("back in front, it draws itself again", seen.third and not seen.third:find("#", 1, true)
  and seen.third:find("nearly full", 1, true) ~= nil and seen.third:find("LOG WALL", 1, true) ~= nil, seen.third)
test("a stopped service is said, once", seen.stopped and select(2, seen.stopped:gsub("%s+", " "):gsub("service start logwalld", "")) == 1, seen.stopped)
test("a restarted one is picked up again", seen.restarted and seen.restarted:find("after the restart", 1, true) ~= nil, seen.restarted)
test("it leaves an empty screen", G2.row(1) == "" and G2.row(5) == "")
ok, err = runWith({}, { "status" })
test("status says what it does", ok and err:find("running", 1, true) ~= nil and err:find("trusted", 1, true) ~= nil, err)
ok, err = runWith({}, { "status" }, { call = function() return nil, "not running" end })
test("...and how to start it", ok and err:find("service start logwalld", 1, true) ~= nil, err)

-- ── The manifest ─────────────────────────────────────────────────
local man = dofile(HERE .. "package.lua")
local missing
for _, p in ipairs(man.files) do
  local fh = io.open(HERE .. p:sub(2), "rb")
  if fh then fh:close() else missing = p end
end
test("every file the manifest lists is here", missing == nil, missing)
test("it starts switched off", man.service.defaultState == "disabled")
test("the shipped config loads, feeds nobody and shows admins' sources to nobody", (function()
  local x = machine(WALL, readAll(HERE .. "etc/logwall.cfg"))
  local s = x.M.status()
  x.log.warn("auth", "private")
  return x.ok and s.walls == 0 and s.accept == "trusted" and not texts(x):find("private", 1, true)
end)())

print()
print(string.format("Results: %d passed, %d failed", passed, failed))
if failed > 0 then print("*** TESTS FAILED ***"); os.exit(1) end
print("All tests passed.")
