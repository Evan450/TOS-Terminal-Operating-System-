-- ╔══════════════════════════════════════════════════════════════════╗
-- ║  Regression Test: Ctrl+C                                          ║
-- ║                                                                    ║
-- ║  The kernel takes the key and tells the foreground process. It did ║
-- ║  so with proc.signal, which refuses a caller that is no process,   ║
-- ║  and the kernel's loop is none: the first ^C did nothing at all.   ║
-- ║  The second killed the foreground process, and a program typed at  ║
-- ║  the prompt runs INSIDE the shell, so stopping a loop logged its   ║
-- ║  user out.                                                         ║
-- ║                                                                    ║
-- ║  Now a program hears the first one as "interrupted", OpenOS's name ║
-- ║  for it, and the second ends the program and leaves the shell.     ║
-- ║                                                                    ║
-- ║  Drives the REAL process, event, sandbox, compat.event and         ║
-- ║  compat.term modules.                                              ║
-- ╚══════════════════════════════════════════════════════════════════╝
-- Run: lua usr/lib/tests/test_interrupt.lua   (from TOS-Dev)

local passed, failed = 0, 0
local function eq(name, expected, actual)
  if expected == actual then passed = passed + 1; print("  PASS: " .. name)
  else
    failed = failed + 1
    print("  FAIL: " .. name .. "  (expected " .. tostring(expected) .. ", got " .. tostring(actual) .. ")")
  end
end

package.path = "tos/?.lua;tos/?/init.lua;" .. package.path

local clock, queue = 0, {}
package.loaded["computer"] = {
  uptime = function() return clock end,
  pullSignal = function(t)
    local s = table.remove(queue, 1)
    if s then return table.unpack(s) end
    clock = clock + math.min(t or 3600, 3600)
  end,
  pushSignal = function() end,
  freeMemory = function() return 4e6 end, totalMemory = function() return 8e6 end,
  address = function() return "pc" end, beep = function() end,
}
local gpu = setmetatable({}, { __index = function(_, k)
  if k == "getResolution" or k == "maxResolution" or k == "getViewport" then
    return function() return 80, 25 end
  end
  return function() return 0 end
end })
package.loaded["component"] = {
  list = function() return function() end end, type = function() end, slot = function() return 0 end,
  proxy = function() return gpu end, get = function(a) return a end,
  isAvailable = function() return false end, getPrimary = function() return gpu end,
  invoke = function() end, gpu = gpu,
}
_G._TOS = {}
local sandbox = require("kernel.sandbox")
local proc    = require("kernel.process")
local kEvent  = require("kernel.event")
local net     = require("kernel.net.init")
package.loaded["kernel.net"] = net
local ipc     = require("kernel.ipc")

local function turn()
  local sig = table.pack(kEvent.pull(0.1))
  proc.tick(sig[1] and sig or nil)
end
local function run(turns) for _ = 1, turns do turn() end end

--- A shell that runs `src` as the program somebody typed, then asks for the
--- next command: what happened, and whether the shell is still there.
local function shell(src)
  local s = { out = {} }
  s.pid = proc.spawn("shell", function()
    local env = sandbox.build({ name = "prog", caps = { ["compat.io"] = true, component = true, net = true, ["ipc:slow"] = true },
      stdout = function(line)
        s.out[#s.out + 1] = line
        clock = clock + 0.06            -- printing takes time, and the shell shares it
        proc.yieldCooperative()
      end })
    local fn = assert(load(src, "=prog", "t", env))
    s.ok, s.err = pcall(fn)
    sandbox.finish(env)
    s.said = sandbox.describeEnd(s.ok, s.err)
    s.ended = true
    while true do
      if (proc.promptWait or coroutine.yield)() == "tos_interrupt" then
        s.atPrompt = (s.atPrompt or 0) + 1
      end
    end
  end)
  proc.setForeground(s.pid, nil, { kernel = true })
  run(3)
  function s.alive()
    local p = proc.get(s.pid)
    return p ~= nil and p.state ~= proc.STATE.DEAD
  end
  return s
end

if not proc.interrupt then
  -- What the kernel did before it had one.
  local last
  function proc.interrupt(pid)
    if last and clock - last < 1.5 then proc.kill(pid, { kernel = true }); last = nil return "killed" end
    last = clock
    return proc.signal(pid, "tos_interrupt") and "signal"
  end
end

print("=== a program that listens ===")
do
  local s = shell([[
    local event = require("event")
    repeat local e = event.pull() if e then print(e) end until e == "interrupted"
    print("goodbye")]])
  proc.interrupt(s.pid)
  run(3)
  eq("it hears OpenOS's name for it", "interrupted,goodbye", table.concat(s.out, ","))
  eq("...and ends its own way", true, s.ended and s.ok)
  eq("...in a shell that goes on", true, s.alive())
end
do
  local s = shell([[
    local event = require("event")
    print(tostring((event.pull(60, "interrupted"))))
    local name = computer.pullSignal(60)
    print(tostring(name))]])
  proc.interrupt(s.pid); run(2)
  clock = clock + 5
  proc.interrupt(s.pid); run(2)
  eq("by name, and from computer.pullSignal", "interrupted,interrupted", table.concat(s.out, ","))
end

do
  -- Pressed twice, as one does: the program goes at the first, and the second
  -- meets the shell's prompt.
  local s = shell([[
    local event = require("event")
    repeat local e = event.pull() until e == "interrupted"]])
  proc.interrupt(s.pid); run(3)
  eq("it ends at the first of two", true, s.ended)
  proc.interrupt(s.pid); run(2)
  eq("...and the second does not end the shell", true, s.alive())
end

print("=== a program that does not ===")
for _, case in ipairs({
  { "a loop that sleeps", "while true do os.sleep(0.2) end" },
  { "a long sleep",       "os.sleep(86400)" },
  { "a wait for a touch", "local event = require('event') while true do event.pull('touch') end" },
  { "a loop that prints", "while true do print('x') end" },
  { "a loop that writes", "while true do io.write('x\\n') end" },
}) do
  local name = case[1]
  local s = shell(case[2])
  proc.interrupt(s.pid); run(3)
  eq(name .. ": one ^C is only a word to it", nil, s.ended)
  proc.interrupt(s.pid); run(3)
  eq(name .. ": two end it", true, s.ended)
  eq(name .. ": the shell stays", true, s.alive())
  eq(name .. ": and says so in two characters", "^C", s.said)
  proc.interrupt(s.pid); run(2)
  eq(name .. ": a third one too many does no harm", true, s.alive())
end

do
  local s = shell("local n = 0 while true do n = n + 1 print(n) end")
  proc.interrupt(s.pid); proc.interrupt(s.pid); run(2)
  eq("the line it was printing is not printed again", #s.out, tonumber(s.out[#s.out]))
end

print("=== a service that answers late, and the network ===")
-- `foreman train`, `foreman ask` and `ai` are a call to a service that takes
-- its time inside the caller's process, and `net scan` and `rsh` wait for the
-- network there. Two ^C at any of them logged the user out.
do
  local ends = {}
  ipc.register("slow", function(_, how)
    local far, heard = clock + 60, nil
    if how == "pauses" then
      while clock < far and heard == nil do if not proc.pause(0.25) then heard = true end end
    elseif how == "pauses once" then heard = not proc.pause(60)
    elseif how == "waits for the network" then heard = not net.waitFor(function() return false end, 60)
    elseif how == "works" then
      while clock < far and not proc.stopAsked() do clock = clock + 0.06; proc.yieldCooperative() end
      heard = proc.stopAsked()
    else while clock < far do proc.pause(1) end end             -- hears nothing
    ends[#ends + 1] = { how = how, early = clock < far, heard = heard }
    return "late"
  end, "test")
  for _, how in ipairs({ "pauses", "pauses once", "waits for the network", "works" }) do
    local s = shell("print(tostring(ipc.call('slow', '" .. how .. "')))")
    proc.interrupt(s.pid); run(2)
    eq("a service that " .. how .. ": one ^C is only a word", nil, s.ended)
    proc.interrupt(s.pid); run(3)
    eq(how .. ": two end the command", "^C", s.said)
    eq(how .. ": the shell stays", true, s.alive())
    local e = ends[#ends] or {}
    eq(how .. ": the service came to its own end, early, and knows", "true true", tostring(e.early) .. " " .. tostring(e.heard))
    eq(how .. ": and nothing came of its answer", 0, #s.out)
  end
  local s = shell("print(tostring(ipc.call('slow', 'deaf')))")
  proc.interrupt(s.pid); run(2); proc.interrupt(s.pid); run(2)
  eq("one that does not look: the shell stays", true, s.alive())
  local turns = 0
  while not s.ended and turns < 5000 do turns = turns + 1; turn() end
  eq("...and the command ends when the service is done", "^C", s.said)
  eq("...which did not spin meanwhile", true, turns < 1000)
end
do
  local s = shell("while true do net.waitFor(function() return false end, 60) end")
  proc.interrupt(s.pid); run(2); proc.interrupt(s.pid); run(3)
  eq("a program that waits for the network ends too", "^C", s.said)
  eq("...in a shell that goes on", true, s.alive())
end
do
  -- `net scan`, a command of the shell's own: no program is running.
  local got, prompt = nil, 0
  local pid = proc.spawn("shell", function()
    got = net.waitFor(function() return false end, 60)
    while true do if proc.promptWait() == "tos_interrupt" then prompt = prompt + 1 end end
  end)
  proc.setForeground(pid, nil, { kernel = true })
  run(2)
  local at = clock
  proc.interrupt(pid); run(2)
  eq("the shell's own wait: one ^C is only a word", nil, got)
  proc.interrupt(pid); run(3)
  eq("...two end the wait, as if its time were up", false, got)
  eq("...at once", true, clock - at < 5)
  eq("...and the shell goes on", true, proc.get(pid) ~= nil and proc.get(pid).state ~= proc.STATE.DEAD)
  proc.interrupt(pid); run(2)
  eq("...where the next one is heard at the prompt", 1, prompt)
end

print("=== a question ===")
do
  local s = shell("local a = io.read() print('got ' .. tostring(a))")
  proc.interrupt(s.pid); run(3)
  eq("^C leaves a question unanswered", "got nil", s.out[#s.out])
end
do
  local s = shell("local a repeat a = io.read() until a")
  proc.interrupt(s.pid); run(2)
  proc.interrupt(s.pid); run(3)
  eq("one that is asked for ever ends at the second", true, s.ended)
  eq("...and the shell stays", true, s.alive())
end

print("=== the shell itself ===")
do
  local s = shell("return 1")
  for _ = 1, 4 do proc.interrupt(s.pid); run(1) end
  eq("a shell that takes them is not killed for them", true, s.alive())
  eq("...and took them all", 4, s.atPrompt)
end
do
  -- Every place the shell itself waits at: a prompt, the tabs, the menus, a
  -- dialog and the file list. One that yields by itself is one where two ^C
  -- end the session, with what is not saved in its tabs.
  for _, f in ipairs({ "cli", "login", "panels/events", "panels/dialogs", "panels/menus",
                       "panels/filebrowser", "panels/init" }) do
    local h = assert(io.open("tos/shell/" .. f .. ".lua", "rb"))
    local text = h:read("a"); h:close()
    eq("shell/" .. f .. " waits as a prompt does", true, text:find("P.promptWait()", 1, true) ~= nil)
  end
end

print("=== an add-on that runs inside the shell ===")
--! `mail` and `rbmk skala` are driven by the base commands, in the shell's own
--! process, and yielded by themselves: the first ^C did nothing there and the
--! second ended the session.
do
  local extras
  for _, dir in ipairs({ "../TOS-Extras", "TOS-Extras" }) do
    local h = io.open(dir .. "/modules/mail/usr/lib/mailui.lua", "rb")
    if h then h:close(); extras = extras or dir end
  end
  eq("the add-ons are here to be tried", true, extras ~= nil)
  extras = extras or "TOS-Extras"
  package.path = extras .. "/modules/mail/usr/lib/?.lua;" .. extras .. "/rbmk/controller-skeleton/usr/lib/?.lua;"
    .. extras .. "/rbmk/controller-skeleton/usr/lib/?/init.lua;" .. package.path
  local shown = {}
  local D = setmetatable({}, { __index = function(_, k)
    if k == "getSize" then return function() return 80, 25 end end
    if k == "getTheme" then return function() return setmetatable({}, { __index = function() return 0 end }) end end
    return function(_, _, s) if type(s) == "string" then shown[#shown + 1] = s end end
  end })
  package.loaded["mail"] = {
    available = function() return true end, tick = function() end,
    pending = function() return 0 end, running = function() return true end,
    inboxBox = function() return { list = function() return {} end } end,
    inboxRow = function() return "" end, formatTs = tostring, senderName = tostring,
    tail = tostring,
  }
  --- The shell runs `fn`, as it runs a built-in, and then prompts.
  local function shellRuns(fn)
    local s = {}
    s.pid = proc.spawn("shell", function()
      s.ok, s.err = pcall(fn); s.ended = true
      while true do proc.promptWait() end
    end)
    proc.setForeground(s.pid, nil, { kernel = true })
    run(3)
    function s.alive()
      local p = proc.get(s.pid)
      return p ~= nil and p.state ~= proc.STATE.DEAD
    end
    return s
  end

  local mailui = require("mailui")
  local s = shellRuns(function() mailui.run({ display = D, me = "ann" }) end)
  eq("mail is up", nil, s.ended)
  proc.interrupt(s.pid); run(3)
  eq("^C leaves it", "true true", tostring(s.ended) .. " " .. tostring(s.ok))
  proc.interrupt(s.pid); run(3)
  eq("...and the second leaves the shell alone", true, s.alive())

  s = shellRuns(function() mailui.run({ display = D, me = "ann" }) end)
  proc.signalKernel(s.pid, "key_down", "kb", 99, 46); run(3)
  local writing = false
  for _, line in ipairs(shown) do writing = writing or line:find("Compose mail", 1, true) ~= nil end
  eq("writing one", true, writing)
  proc.interrupt(s.pid); run(3); proc.interrupt(s.pid); run(3)
  eq("^C gives up the message, then the mailbox", "true true", tostring(s.ended) .. " " .. tostring(s.ok))
  eq("...and the shell is there", true, s.alive())

  local mailapp = require("mailapp")
  local S = { D = D, T = D.getTheme(), W = 80, H = 25, who = "ann", tabs = {} }
  s = shellRuns(function() mailapp.handleKey(S, { mode = "list", sel = 1, scroll = 0 }, 99, 46, {}) end)
  eq("the same from the mail tab", "nil nil", tostring(s.ended) .. " " .. tostring(s.err))
  proc.interrupt(s.pid); run(3)
  eq("...given up at the first", "true true", tostring(s.ended) .. " " .. tostring(s.ok))
  proc.interrupt(s.pid); run(3)
  eq("...with the shell alive after two", true, s.alive())

  local skala = require("rbmk-skala")
  skala.drawPane = function() end
  skala.netSource = function()
    return { kind = "net", poll = function() return { level = "ok", stale = false } end }
  end
  local said = {}
  s = shellRuns(function() skala.run({ display = D, cfg = {}, mode = "net",
    o = function(l) said[#said + 1] = l end }) end)
  eq("the reactor panel is up", nil, s.ended)
  proc.interrupt(s.pid); run(3)
  eq("^C leaves it", "true true", tostring(s.ended) .. " " .. tostring(s.ok))
  eq("...and it reports no error", nil, said[1])
  proc.interrupt(s.pid); run(3)
  eq("...and the shell stays", true, s.alive())
end

print("=== a process that is stuck ===")
do
  local pid = proc.spawn("stuck", function() while true do coroutine.yield() end end)
  proc.interrupt(pid); run(1)
  eq("one ^C kills nothing", true, proc.get(pid).state ~= proc.STATE.DEAD)
  clock = clock + 5
  proc.interrupt(pid); run(1)
  eq("nor do two that are far apart", true, proc.get(pid).state ~= proc.STATE.DEAD)
  proc.interrupt(pid)
  local p = proc.get(pid)
  eq("two together end one that is stuck", true, p == nil or p.state == proc.STATE.DEAD)
end
do
  -- pcall round everything, for ever: it swallows the stop.
  local s = shell("while true do pcall(os.sleep, 0.1) end")
  for _ = 1, 4 do proc.interrupt(s.pid) end
  local p = proc.get(s.pid)
  eq("a program that will not be stopped goes with its shell", true,
    p == nil or p.state == proc.STATE.DEAD)
end

print()
print(string.format("Results: %d passed, %d failed", passed, failed))
if failed > 0 then print("*** TESTS FAILED ***"); os.exit(1)
else print("All tests passed."); return true end
