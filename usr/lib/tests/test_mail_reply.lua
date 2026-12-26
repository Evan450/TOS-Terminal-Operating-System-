-- ╔══════════════════════════════════════════════════════════════════╗
-- ║  Regression Test: a reply reaches the person who wrote             ║
-- ║                                                                    ║
-- ║  R on a mail filled in the writer's name and nothing else ("root"),║
-- ║  which names no machine, so every reply was refused: "no shared    ║
-- ║  secret with root". A mail for a name nobody has on the machine it ║
-- ║  is for was put in a box no one can open, and the sender was told  ║
-- ║  it had arrived; a mail sent from chat was signed with the         ║
-- ║  machine's name, so an answer to it went the same way. And `mail   ║
-- ║  ui`, the inbox for the command line, was refused there            ║
-- ║  (2026-12-24).                                                     ║
-- ║                                                                    ║
-- ║  The real mail package on two machines (fixture_lan.lua), answered ║
-- ║  from the real inbox tab, full-screen inbox and chat.              ║
-- ╚══════════════════════════════════════════════════════════════════╝
-- Run: lua usr/lib/tests/test_mail_reply.lua   (from TOS-Dev)

local passed, failed = 0, 0
local function test(name, cond, detail)
  if cond then passed = passed + 1; print("  PASS: " .. name)
  else
    failed = failed + 1
    print("  FAIL: " .. name .. (detail ~= nil and ("  (" .. tostring(detail) .. ")") or ""))
  end
end

-- Beside TOS-Dev here, inside it on the public dev branch.
local MAIL = "../TOS-Extras/modules/mail/usr/lib/%s.lua"
do
  local inside = io.open("TOS-Extras/README.md", "rb")
  if inside then inside:close(); MAIL = "TOS-Extras/modules/mail/usr/lib/%s.lua" end
  local f = io.open((MAIL:format("mail")), "rb")
  if not f then
    print("  SKIP: TOS-Extras is not beside TOS-Dev")
    print("Results: 0 passed, 0 failed"); print("All tests passed."); return
  end
  f:close()
end

local LAN = dofile("usr/lib/tests/fixture_lan.lua")
local A, B = "aaaa0000-0000-0000-0000-00000000000a", "bbbb0000-0000-0000-0000-00000000000b"
local theme = setmetatable({}, { __index = function(_, k) return k end })

local lan = LAN.new({ paths = { MAIL } })
local function machine(name, addr, accounts)
  local n = lan:node(name, addr, { disk = LAN.disk({}), config = { hostname = name }, loaded = {
    ["kernel.users"] = {
      currentSession = function() return { isKernel = true, tier = 3 } end,
      getUser = function(who) return accounts[who] and { username = who } or nil end,
    },
    ["shell.panels.ui"] = { drawRail = function() end, drawRampBar = function() end },
    ["shell.panels.tabs"] = { find = function() end, close = function() end, create = function(St, _, _, data)
      St.tabs[#St.tabs + 1] = data; St.activeTab = #St.tabs; return data end },
  } })
  n.mail = n.require("mail")
  return n
end
local a, b = machine("alpha", A, { root = true, alice = true }), machine("bravo", B, { root = true, bob = true })
lan:trust(a, b)
assert(a.mail.start()); assert(b.mail.start())

local function settle() for _ = 1, 8 do lan:run(1, 0.25); a.mail.tick(); b.mail.tick() end end
local function letter(from, o)
  local id, why = lan:call(from, function() return from.mail.send(o) end)
  settle()
  return id, why
end
-- The newest mail in somebody's own box, straight from the file.
local function newest(n, who)
  local box = n.mail._mailboxFor(who)
  local l = box:list()
  return l[#l] and box:get(#l) or {}, #l
end

-- Somebody at a screen on machine `n`: fn(D) runs as a process there, and each
-- time it waits it gets the next of `keys`. What it drew is handed back.
local function screen(seen)
  return { fill = function() end, clear = function() end,
    set = function(_, _, text) seen[#seen + 1] = tostring(text) end,
    getSize = function() return 80, 25 end, getTheme = function() return theme end }
end
local WAIT = {}
local function at(n, keys, fn)
  local seen, ui = {}, nil
  lan:call(n, function()
    ui = coroutine.create(fn)
    assert(coroutine.resume(ui, screen(seen)))
    for i = 1, #keys + 40 do
      if coroutine.status(ui) == "dead" then break end
      coroutine.yield()
      local k = keys[i]
      if k == WAIT then
        local till = lan.clock + 3
        while lan.clock < till do assert(coroutine.resume(ui)); coroutine.yield() end
      elseif type(k) == "string" then assert(coroutine.resume(ui, "clipboard", "kb", k))
      elseif k then assert(coroutine.resume(ui, "key_down", "kb", k[1], k[2]))
      else assert(coroutine.resume(ui)) end
    end
  end)
  settle()
  return table.concat(seen, "\n"), coroutine.status(ui) == "dead"
end
local ENTER, R, QUIT = { 13, 28 }, { 114, 19 }, { 17, 16 }

print("=== a reply reaches the person who wrote ===")

print("\n-- from the inbox tab --")
assert(letter(a, { to = B, user = "bob", fromUser = "alice", subject = "lunch?", body = "at noon" }))
do
  local seen = at(b, { ENTER, ENTER, "yes", ENTER, ENTER }, function(D)      -- To, Subject, the body, a blank line
    local S = { who = "bob", W = 80, H = 25, T = theme, D = D, tabs = {}, activeTab = 0, NM = b.net }
    local app = b.require("mailapp")
    app.handleKey(S, app.open(S), R[1], R[2])
  end)
  local m = newest(a, "alice")
  test("it is in her box", m.subject == "Re: lunch?" and m.body:find("yes", 1, true) ~= nil,
    tostring(m.subject) .. " " .. tostring(seen:match("Send failed[^\n]*")))
  test("...from him", m.fromUser == "bob", m.fromUser)
  test("the screen names the machine too", seen:find("alice@aaaa0000", 1, true) ~= nil)
end

print("\n-- from the full-screen inbox --")
assert(letter(a, { to = B, user = "bob", fromUser = "alice", subject = "dinner?", body = "at six" }))
do
  local seen, left = at(b, { { nil, 208 }, R, ENTER, ENTER, "gladly", ENTER, ENTER, WAIT, QUIT }, function(D)
    b.require("mailui").run({ display = D, me = "bob", aliases = b.net.aliases })
  end)
  local m = newest(a, "alice")
  test("it is in her box", m.subject == "Re: dinner?",
    tostring(m.subject) .. " " .. tostring(seen:match("Send failed[^\n]*")))
  test("(and Ctrl+Q left it)", left == true)
  -- opened first, and answered from there
  assert(letter(a, { to = B, user = "bob", fromUser = "alice", subject = "supper?", body = "at ten" }))
  at(b, { { nil, 208 }, { nil, 208 }, ENTER, R, ENTER, ENTER, "no", ENTER, ENTER, WAIT, QUIT }, function(D)
    b.require("mailui").run({ display = D, me = "bob", aliases = b.net.aliases })
  end)
  m = newest(a, "alice")
  test("...and answered from an open mail", m.subject == "Re: supper?", m.subject)
end

print("\n-- a mail for nobody on that machine --")
do
  assert(letter(a, { to = B, user = "bobb", fromUser = "alice", subject = "misspelt", body = "x" }))
  local m = newest(b, "_node")
  test("goes to the machine, where an admin finds it", m.subject == "misspelt", m.subject)
  test("...and says who it was for", m.user == "bobb"
    and b.mail.strayNote(m, "root") == "  (for bobb, who has no account here)" and b.mail.strayNote(m, "bobb") == "", m.user)
  test("no box is made for the name", b.disk.files["/var/mail/bobb/inbox.dat"] == nil)
  assert(letter(a, { to = B, user = "..", fromUser = "alice", subject = "dots", body = "x" }))
  test("nor a file beside the boxes", b.disk.files["/var/mail/../inbox.dat"] == nil
    and b.disk.files["/var/inbox.dat"] == nil)
end

print("\n-- sent from chat --")
do
  local D = screen({})
  local S = { who = "alice", W = 80, H = 25, T = theme, D = D, tabs = { { type = "shell" } }, activeTab = 1, NM = a.net }
  local app = a.require("shell.panels.chatapp")
  local tab = app.open(S)
  for c in ("/mail bbbb0000 ping"):gmatch(".") do app.handleKey(S, tab, c:byte(), 0) end
  lan:call(a, function() app.handleKey(S, tab, 13, 28) end)
  settle()
  local m = newest(b, "_node")
  test("it is signed by the person, so it can be answered", m.body == "ping" and m.fromUser == "alice",
    tostring(m.body) .. " from " .. tostring(m.fromUser))
end

print("\n-- `mail ui` at the command line --")
do
  local ran, drawn, out = nil, 0, {}
  b.loaded["mailui"] = { run = function(o) ran = o end }
  local C, S = {}, { who = "bob", W = 80, H = 25, T = theme, D = {}, E = {}, NM = b.net, isCLI = true }
  b.require("shell.panels.commands.extras")(C, S, { drawAll = function() drawn = drawn + 1 end })
  local function o(line) out[#out + 1] = tostring(line) end
  C.mail({ "ui" }, o)
  test("opens the full-screen inbox", ran ~= nil and ran.me == "bob" and ran.display == S.D, table.concat(out, " "))
  test("...and the shell draws itself again after", drawn == 1, drawn)
  ran, out = nil, {}
  C.mail({ "snd", "alpha" }, o)
  test("a word it does not know is said to be one", table.concat(out, " "):find("Usage: mail", 1, true) ~= nil,
    table.concat(out, " "))
end

print()
print(string.format("Results: %d passed, %d failed", passed, failed))
if failed > 0 then print("*** TESTS FAILED ***"); os.exit(1) end
print("All tests passed.")
