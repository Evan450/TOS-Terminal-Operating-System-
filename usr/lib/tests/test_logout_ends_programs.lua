-- ╔══════════════════════════════════════════════════════════════╗
-- ║  Regression Test: a session's programs end with it             ║
-- ║                                                                ║
-- ║  A program put in the background with ^B is a tab, and leaving ║
-- ║  closes the tabs. Logging out ended the shell alone: the       ║
-- ║  program ran on as the person who had left, with no tab for    ║
-- ║  anybody, and held its memory until an administrator killed    ║
-- ║  it. A Chat tab went on answering "received" for messages      ║
-- ║  nobody would read. Nothing was said about either.             ║
-- ╚══════════════════════════════════════════════════════════════╝
-- Run: lua usr/lib/tests/test_logout_ends_programs.lua   (from TOS-Dev)

local passed, failed = 0, 0
local function test(name, cond, detail)
  if cond then passed = passed + 1; print("  PASS: " .. name)
  else
    failed = failed + 1
    print("  FAIL: " .. name .. (detail ~= nil and ("  (" .. tostring(detail) .. ")") or ""))
  end
end
local function has(s, w) return tostring(s):find(w, 1, true) ~= nil end

print("=== the kernel: a login screen on a seat ===")
do
  local shut = {}
  package.loaded["computer"] = {
    uptime = function() return 0 end, pullSignal = function() end, pushSignal = function() end,
    freeMemory = function() return 1e6 end, totalMemory = function() return 1e6 end,
    address = function() return "test" end,
  }
  package.loaded["component"] = {
    list = function() return function() end end, proxy = function() end, type = function() end,
    invoke = function(_, what, port) if what == "close" then shut[#shut + 1] = port end end,
  }
  package.path = "tos/?.lua;tos/?/init.lua;" .. package.path
  local proc = require("kernel.process")
  require("kernel.event")
  local net = require("kernel.net")
  local protocol = require("kernel.net.protocol")
  package.loaded["kernel.sandbox"] = nil

  local function forever() while true do coroutine.yield() end end
  local function alive(pid)
    local p = proc.get(pid)
    return p ~= nil and p.state ~= proc.STATE.DEAD
  end
  local calc, theirs, bg, chat
  local S = { tabs = { { type = "shell" } }, activeTab = 1, displayIdx = 1, T = {}, who = "alice",
    NM = setmetatable({
      getProtocol = function() return protocol end,
      getTrust = function() return { LEVEL = { TRUSTED = 3 }, getAllPeers = function() return {} end,
        listPeers = function() return {} end, getPeers = function() return {} end } end,
    }, { __index = net }) }
  local shell = proc.spawn("shell:alice@1", function()
    calc = proc.spawn("prog:calc@1", forever, { background = "drowsy" })
    bg = proc.spawn("bg:watch.lua", forever, { tsr = true })
    chat = require("shell.panels.chatapp").open(S)
    require("shell.panels.chatapp").watchAcks(S, chat, { sent = {} })
    forever()
  end, { display = 1 })
  theirs = proc.spawn("prog:calc@2", forever, { background = "drowsy", display = 2 })
  proc.tick()
  local listeners
  for i = 1, 9 do
    local name, v = debug.getupvalue(net.on, i)
    if name == "listeners" then listeners = v end
  end
  local function listening(kind) return #(listeners[protocol.TYPE[kind]] or {}) end
  -- A service armed by whoever first used it is not theirs.
  net.on(protocol.TYPE.FILE_REQ, function() end)
  test("chat listens while its shell runs", chat and listening("MSG") == 1 and listening("MSG_ACK") == 1)

  local fh = assert(io.open("tos/kernel/init.lua", "rb"))
  local src = fh:read("a"):gsub("\r\n", "\n"); fh:close()
  local fn = src:match("\n  local function spawnLoginProcess(%(dIdx%).-\n  end)\n")
  local env = setmetatable({
    screenMod = { displayProxy = function() return {} end },
    proc = setmetatable({ spawn = function() return 99 end, setForeground = function() end }, { __index = proc }),
  }, { __index = _G })
  local spawnLogin = assert(load("return function" .. fn, "=spawnLoginProcess", "t", env))()
  test("all three run before", alive(calc) and alive(theirs) and alive(bg))
  proc.kill(shell, { kernel = true })      -- what tos_logout does first
  pcall(spawnLogin, 1)
  test("the program of the one who left has ended", not alive(calc))
  test("...and not the one on the next seat", alive(theirs))
  test("...nor a script started with bg", alive(bg))
  test("chat has stopped listening", listening("MSG") == 0 and listening("MSG_ACK") == 0,
    listening("MSG") .. ", " .. listening("MSG_ACK"))
  test("...and what is the machine's has not", listening("FILE_REQ") == 1)

  -- A program that is stopped lets go of its ports, as one that ends does.
  local released
  package.loaded["kernel.sandbox"] = { releasePorts = function(p) released = p.pid end }
  proc.get(theirs).modemPorts = {}
  proc.kill(theirs, { kernel = true }); proc.tick()
  test("a stopped program's ports are closed", released == theirs)
  for _, m in ipairs({ "kernel.sandbox", "kernel.process", "kernel.event", "kernel.net", "computer",
      "component", "kernel.net.protocol", "shell.panels.chatapp" }) do package.loaded[m] = nil end
end

print("=== the panels: leaving asks ===")
do
  local bench = dofile("usr/lib/tests/fixture_shell.lua")
  local function open(dirty)
    local b = bench.new({ user = "root", ui = "panels", put = { ["/root/n.txt"] = "one\n" },
      before = function(B)
        local ev = B.K.getEvent()
        ev.push = function(name) B.pushed = name end
        B.K.getEvent = function() return ev end
      end })
    if dirty then b.cmd("edit /root/n.txt"); b.type("hello") end
    local tabs = require("shell.panels.tabs")
    local pid = b.proc.spawn and b.proc.spawn("prog:calc@1", function() end, { background = "drowsy" }) or 77
    tabs.create(b.S, "program", "calc", { pid = pid, seat = 1, prog = "calc" })
    b.S.activeTab = 1
    return b
  end
  local b = open()
  b.type("logout"); b.key("enter")
  test("a program in the background is named", has(b.screen(), "Still open: calc"), b.screen())
  test("...before anything happens", b.pushed == nil)
  b.key("enter")
  test("Stay stays", b.pushed == nil and b.S.tabs[2] ~= nil)
  b.type("logout"); b.key("enter"); b.key("right"); b.key("enter")
  test("Leave leaves", b.pushed == "tos_logout", b.screen())

  b = open(true)
  b.type("cli"); b.key("enter")
  local s = b.screen()
  test("with a file not saved it names both", has(s, "Not saved: n.txt") and has(s, "Still open: calc"), s)
  local closed = 0
  local S = b.S
  local apps = require("shell.panels.apps")
  local was = apps.get("program").onClose
  apps.get("program").onClose = function(...) closed = closed + 1; return was(...) end
  b.key("right"); b.key("enter")
  test("going to the command line closes the tabs", has(b.screen(), "TOS CLI") and #S.tabs == 1, #S.tabs)
  test("...and the program with its own", closed == 1, closed)
end

print()
print(string.format("Results: %d passed, %d failed", passed, failed))
if failed > 0 then print("*** TESTS FAILED ***"); os.exit(1) end
print("All tests passed.")
