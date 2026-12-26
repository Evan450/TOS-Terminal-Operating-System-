-- ╔══════════════════════════════════════════════════════════╗
-- ║  Regression Test: Chat app tab (shell.panels.chatapp)      ║
-- ║                                                            ║
-- ║  Chat as a persistent tab: the NM.on(MSG) listener keeps   ║
-- ║  receiving while the tab is backgrounded (unread badge),   ║
-- ║  the TRUSTED gate + ack survive the port from the old TUI, ║
-- ║  send paths (broadcast/directed/slash) reuse shell.chat's  ║
-- ║  pure helpers, and closing the tab unregisters the         ║
-- ║  listener via the tabs.close onClose lifecycle hook.       ║
-- ╚══════════════════════════════════════════════════════════╝
-- Run: lua usr/lib/tests/test_chat_app.lua   (from the TOS-Dev root)

local passed, failed = 0, 0
local function test(name, cond)
  if cond then passed = passed + 1; print("  PASS: " .. name)
  else failed = failed + 1; print("  FAIL: " .. name) end
end
local function eq(name, expected, actual)
  test(name .. "  (got " .. tostring(actual) .. ")", expected == actual)
end

package.path = "tos/?.lua;../../../tos/?.lua;TOS-Dev/tos/?.lua;" .. package.path
package.loaded["computer"] = {
  uptime = function() return 42 end,
  pullSignal = function() return "key_down", "kb", 17, 16 end,  -- ^Q: cancels prompts
}

local chatApp = require("shell.panels.chatapp")

-- ── Network stub ───────────────────────────────────────────────────
local sent, acks, mailQueued = {}, {}, {}
local listener = { cb = nil, onCalls = 0, offCalls = 0 }
local TRUST = {
  LEVEL = { TRUSTED = 2 },
  listPeers = function()
    return {
      { address = "aaaa1111", hostname = "alpha", level = 2 },
      { address = "bbbb2222", hostname = "beta",  level = 1 },  -- not trusted
    }
  end,
  getLevel = function(addr) return addr == "aaaa1111" and 2 or 0 end,
  getPeer = function(addr)
    return addr == "aaaa1111" and { hostname = "alpha" } or nil
  end,
}
local NM = {
  getProtocol = function()
    return { TYPE = { MSG = "MSG", MSG_ACK = "MSG_ACK" },
      makePacket = function(t, payload, opts) return { type = t, to = opts and opts.to } end }
  end,
  getTrust = function() return TRUST end,
  getHostname = function() return "myhost" end,
  on = function(t, cb) listener.cb = cb; listener.onCalls = listener.onCalls + 1; return 7 end,
  off = function(t, id) listener.offCalls = listener.offCalls + 1 end,
  send = function(addr, pkt) acks[#acks + 1] = { addr = addr, pkt = pkt } end,
  sendMessage = function(addr, text) sent[#sent + 1] = { addr = addr, text = text }; return true end,
}

-- Stage 5: mail is an ADD-ON, so chat's /mail bridge pcall-requires the
-- package lib instead of calling NM.sendMail. Stub it as "installed".
package.loaded["mail"] = {
  send = function(m) mailQueued[#mailQueued + 1] = m; return "id1", true end,
}

local function newS()
  return {
    D = { set = function() end, fill = function() end },
    T = { fg = 1, bg = 2, dim = 3, title = 4, highlight = 5, warning = 6,
          error = 7, border = 8, sel_fg = 9, sel_bg = 10 },
    W = 80, H = 25, who = "root", NM = NM,
    tabs = { { type = "shell", label = "Shell" } },
    activeTab = 1,
  }
end

print("=== Chat app tab Tests ===")
print()

-- ── open: tab + listener ───────────────────────────────────────────
local S = newS()
local tab = chatApp.open(S)
eq("open creates a chat tab", "chat", tab.type)
eq("open focuses it", 2, S.activeTab)
eq("listener registered once", 1, listener.onCalls)
test("welcome lines present", #tab.messages > 0)
chatApp.open(S)
eq("second open reuses (no second listener)", 1, listener.onCalls)

-- ── incoming: trusted gate, ack, unread badge when backgrounded ────
S.activeTab = 1                       -- switch away from the chat tab
local before = #tab.messages
listener.cb({ payload = { text = "hello there" } }, "aaaa1111")
eq("trusted message appended", before + 1, #tab.messages)
test("message names the sender", tab.messages[#tab.messages].text:find("alpha", 1, true) ~= nil)
eq("ack sent back", 1, #acks)
eq("unread badge while backgrounded", 1, tab.unread)
eq("label carries the badge", "Chat(1)", tab.label)
test("dirty flagged for the tick repaint", tab._dirty == true)

listener.cb({ payload = { text = "spoof" } }, "bbbb2222")
eq("untrusted message ignored", before + 1, #tab.messages)

-- ── draw clears the badge ──────────────────────────────────────────
S.activeTab = 2
chatApp.draw(S, tab)
eq("draw resets unread", 0, tab.unread)
eq("draw resets the label", "Chat", tab.label)
test("draw clears dirty", tab._dirty == false)

-- ── tick: dirty-driven repaint ─────────────────────────────────────
tab._dirty = true
eq("tick repaints when dirty", 3, chatApp.tick(S, tab))
tab._dirty = false
eq("tick idles when clean", 0, chatApp.tick(S, tab))

-- ── sending ────────────────────────────────────────────────────────
local function typeLine(str)
  for i = 1, #str do chatApp.handleKey(S, tab, str:byte(i), 0) end
  chatApp.handleKey(S, tab, 13, 28)   -- Enter
end

sent = {}
typeLine("hello everyone")
eq("broadcast goes to trusted peers only", 1, #sent)
eq("broadcast target", "aaaa1111", sent[1].addr)
test("own line echoed", tab.messages[#tab.messages].text:find("myhost", 1, true) ~= nil)

-- ── A refused broadcast must NOT look delivered ────────────────────
-- Bug from the emulator: two boxes were elevated to TRUSTED by hand,
-- which provisions no shared secret, so net.send refused to downgrade to
-- plaintext and returned false. chat's broadcast branch discarded that
-- result and echoed the operator's own line anyway, so the message
-- looked sent. The reason existed only in kernel.log:
--   "Refusing plaintext send to TRUSTED peer ...: no shared secret"
do
  local REFUSAL = "TRUSTED peer has no shared secret; refusing plaintext send"
  local realSend = NM.sendMessage
  NM.sendMessage = function() return false, REFUSAL end
  local before = #tab.messages
  sent = {}
  typeLine("did this go?")

  local shown = {}
  for i = before + 1, #tab.messages do shown[#shown + 1] = tab.messages[i].text end
  local blob = table.concat(shown, " | ")

  test("a wholly refused broadcast is not echoed as sent",
    blob:find("did this go?", 1, true) == nil)
  test("the failure is reported", blob:find("0 of 1", 1, true) ~= nil)
  test("...with the reason", blob:find("shared secret", 1, true) ~= nil)
  test("...and the actionable command", blob:find("net trust gen", 1, true) ~= nil)

  NM.sendMessage = realSend
end

sent = {}
typeLine("alpha:psst")
eq("directed send", 1, #sent)
eq("directed resolves hostname to address", "aaaa1111", sent[1].addr)
eq("directed text", "psst", sent[1].text)
eq("...and the line on screen says who got it", "[myhost -> alpha] psst",
  tab.messages[#tab.messages].text)

sent = {}
typeLine("beta:psst")
eq("directed to UNTRUSTED peer refused", 0, #sent)
test("and explained", tab.messages[#tab.messages].text:find("Unknown peer", 1, true) ~= nil)

typeLine("/mail alpha remember the milk")
eq("/mail bridges to the mail add-on", 1, #mailQueued)
eq("/mail recipient resolved", "aaaa1111", mailQueued[1].to)
eq("/mail carries the chat line as the body", "remember the milk", mailQueued[1].body)

-- Without the add-on installed, the bridge degrades gracefully instead of
-- erroring (the transport is base, but mailbox semantics are the package's).
do
  local savedMail = package.loaded["mail"]
  package.loaded["mail"] = nil
  local before = #mailQueued
  typeLine("/mail alpha still there?")
  eq("no add-on -> nothing queued", before, #mailQueued)
  test("no add-on -> an install hint, not a crash",
    tab.messages[#tab.messages].text:find("not installed", 1, true) ~= nil)
  package.loaded["mail"] = savedMail
end

typeLine("/clear")
eq("/clear empties history", 0, #tab.messages)
typeLine("/zzz")
test("unknown slash command warns",
  tab.messages[#tab.messages].text:find("Unknown command", 1, true) ~= nil)

-- ── backspace edits ────────────────────────────────────────────────
tab.input = ""
chatApp.handleKey(S, tab, 97, 30)     -- 'a'
chatApp.handleKey(S, tab, 98, 48)     -- 'b'
chatApp.handleKey(S, tab, 0, 14)      -- Backspace
eq("backspace edits the buffer", "a", tab.input)
tab.input = ""

-- ── close: ^Q unregisters via the tabs.close onClose hook ──────────
S.activeTab = 2
chatApp.handleKey(S, tab, 17, 16)     -- Ctrl+Q
eq("tab closed", 1, #S.tabs)
eq("listener unregistered on close", 1, listener.offCalls)

-- ── A group's "delivered" means ACKNOWLEDGED ───────────────────────
-- Two headless machines, 2026-10-10: a group counted every member it had
-- SENT to as delivered, so one switched off was never named; a member named
-- by its alias was "unreachable" with the machine on; and a send the
-- transport refused (no shared secret) was a silent 0.
do
  local clock = 100
  package.loaded["computer"].uptime = function() return clock end
  package.loaded["kernel.fs"] = {
    exists = function(p) return p == "/etc/chat-groups.cfg" end,
    readFile = function() return '{ ops = { "alpha", "m2", "ghost" } }' end,
  }
  package.loaded["kernel.serialize"] = require("kernel.serialize")
  local ackCb, seq, refuse = nil, 0, {}
  local G = {
    LEVEL = { TRUSTED = 2 },
    listPeers = function() return {
      { address = "aaaa1111", hostname = "alpha", level = 2 },
      { address = "cccc3333", hostname = "tos",   level = 2 },
    } end,
    getLevel = function() return 2 end,
    getPeer = function() return nil end,
  }
  local NM2 = {
    getProtocol = function() return { TYPE = { MSG = "MSG", MSG_ACK = "MSG_ACK" },
      makePacket = function(t, p) return { type = t, payload = p } end } end,
    getTrust = function() return G end,
    getHostname = function() return "myhost" end,
    aliases = { resolve = function(s) return s == "m2" and "cccc3333" or nil end },
    on = function(t, cb) if t == "MSG_ACK" then ackCb = cb end; return 9 end,
    off = function() end,
    send = function() end,
    sendMessage = function(addr)
      if refuse[addr] then return false, refuse[addr] end
      seq = seq + 1; return true, nil, seq
    end,
  }
  local S2 = newS(); S2.NM = NM2
  local tab2 = chatApp.open(S2)
  local function say(str)
    for i = 1, #str do chatApp.handleKey(S2, tab2, str:byte(i), 0) end
    chatApp.handleKey(S2, tab2, 13, 28)
  end
  local function lines(from)
    local t = {}
    for i = from, #tab2.messages do t[#t + 1] = tab2.messages[i].text end
    return table.concat(t, "\n")
  end

  local mark = #tab2.messages + 1
  say("@ops: hello")
  test("the member named by its alias is sent to (not 'unreachable')",
    seq == 2 and not lines(mark):find("unreachable: m2", 1, true))
  test("the unknown member is named at once", lines(mark):find("unreachable: ghost", 1, true) ~= nil)
  test("nothing is called delivered before anyone answers",
    not lines(mark):find("delivered to", 1, true))
  ackCb({ payload = { ref = 1 } }, "aaaa1111")         -- alpha answers
  ackCb({ payload = { ref = 99 } }, "cccc3333")        -- not an answer to this
  clock = clock + 1; chatApp.tick(S2, tab2)
  test("...nor while the wait is on", not lines(mark):find("delivered to", 1, true))
  clock = clock + chatApp.ACK_WAIT; chatApp.tick(S2, tab2)
  test("after the wait: delivered to the one that answered, of all three",
    lines(mark):find("@ops: delivered to 1 of 3 member(s)", 1, true) ~= nil, lines(mark))
  test("...naming the one that did not (switched off)",
    lines(mark):find("no answer from m2", 1, true) ~= nil)

  mark = #tab2.messages + 1
  package.loaded["kernel.fs"].readFile = function() return '{ ops = { "alpha", "m2" } }' end
  say("@ops: again")
  ackCb({ payload = { ref = seq - 1 } }, "aaaa1111")
  ackCb({ payload = {} }, "cccc3333")                   -- an older TOS: no ref
  chatApp.tick(S2, tab2)
  test("when every member answers it says so at once",
    lines(mark):find("@ops: delivered to 2 of 2 member(s)", 1, true) ~= nil, lines(mark))

  mark = #tab2.messages + 1
  refuse["cccc3333"] = "TRUSTED peer has no shared secret"
  say("@ops: third")
  test("a refused send is named, with the reason",
    lines(mark):find("not sent to m2: TRUSTED peer has no shared secret", 1, true) ~= nil, lines(mark))
end

-- ── draw: a long message wraps, it does not truncate (Area 3 sweep) ──
-- A message wider than the pane used to be cut to one row with a
-- trailing "~"; it now wraps across rows the same way mail's body
-- viewer does (shell.chat.wrapLine, shared with the standalone chat TUI).
do
  local Sw = newS()
  local tabw = chatApp.open(Sw)
  tabw.messages = { { text = string.rep("x", 150), color = Sw.T.fg, time = 0 } }
  local rowsSet = {}
  Sw.D = { fill = function() end,
    set = function(x, y, text, fg, bg) rowsSet[y] = (rowsSet[y] or "") .. text end }
  chatApp.draw(Sw, tabw)
  local xCount, hasTilde, rowsWithX = 0, false, 0
  for _, line in pairs(rowsSet) do
    local _, n = line:gsub("x", "")
    if n > 0 then xCount = xCount + n; rowsWithX = rowsWithX + 1 end
    if line:find("~", 1, true) then hasTilde = true end
  end
  test("no row was truncated with a trailing ~", not hasTilde)
  test("the full 150-char message reached the screen, none lost to truncation",
    xCount == 150)
  test("the message actually spans more than one row", rowsWithX > 1)
end

print()
print(string.format("Results: %d passed, %d failed", passed, failed))
if failed > 0 then print("*** TESTS FAILED ***"); os.exit(1)
else print("All tests passed.") end
return true
