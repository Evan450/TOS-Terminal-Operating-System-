-- ╔══════════════════════════════════════════════════════════════╗
-- ║  Test: a program that ends behind another takes nothing       ║
-- ║                                                               ║
-- ║  When a full-screen program ends, its seat goes back to the    ║
-- ║  shell. It did that wherever the program was: one put behind   ║
-- ║  with ^B that finished on its own took the seat from the       ║
-- ║  program somebody was using by then, in the middle of a key,   ║
-- ║  and put the screen back to its own size under it.             ║
-- ║                                                               ║
-- ║  The real executor and the real scheduler; the packages are    ║
-- ║  two functions.                                                ║
-- ╚══════════════════════════════════════════════════════════════╝
-- Run: lua usr/lib/tests/test_program_ends_behind.lua   (from TOS-Dev)

local passed, failed = 0, 0
local function test(name, cond, detail)
  if cond then passed = passed + 1; print("  PASS: " .. name)
  else
    failed = failed + 1
    print("  FAIL: " .. name .. (detail ~= nil and ("  (" .. tostring(detail) .. ")") or ""))
  end
end

package.loaded["computer"] = {
  uptime = function() return 0 end, pullSignal = function() end, pushSignal = function() end,
  freeMemory = function() return 1e6 end, totalMemory = function() return 1e6 end,
  address = function() return "test" end,
}
package.loaded["component"] = {
  list = function() return function() end end, proxy = function() end, type = function() end,
}
_G._TOS = _G._TOS or {}
package.path = "tos/?.lua;" .. package.path

package.loaded["shell.panels.helpers"] = {
  routeOutput = function(n) return n == 0 and "clear" or "inline" end,
  expandBuf = function(_, buf) return buf end,
  canWrite = function() return true end, refreshBrowser = function() end,
  expandAlias = function(_, parts) return parts end, resolveProgram = function() end,
  clearFailure = function() end, noteFailure = function() end, mayHavePackages = function() return true end,
  liveTier = function() return 3 end, tierName = function(n) return "tier " .. n end,
  fail = function(_, msg, o) o(msg, "ERR"); return false end,
}
package.loaded["shell.panels.editor"] = { openViewTab = function() end }
local closed = {}
package.loaded["shell.panels.tabs"] = {
  create = function(S, kind, name, o) S.tabs[#S.tabs + 1] = { type = kind, label = name, pid = o.pid } end,
  close = function(S, i) closed[#closed + 1] = table.remove(S.tabs, i).label end,
}
-- The screen has one size at a time: as the shell has it, or as a program asked.
local size = "80x25"
package.loaded["kernel.screen"] = {
  fitDisplay = function(_, r) size = r.w .. "x" .. r.h; return r.w end,
  restore = function() size = "80x25" end,
  displayForKeyboard = function() return 1 end,
}
local stop, reads = {}, {}
local function program(name)
  return function(_, o)
    if name == "prints" then
      -- As `stock list` does: no key is asked for, and it takes a moment.
      while not stop[name] do proc_pause() end
      o("the list"); return
    end
    while not stop[name] do
      if coroutine.yield() == "key_down" then reads[name] = (reads[name] or 0) + 1 end
    end
    o(name .. " is done")
  end
end
package.loaded["kernel.pkg"] = {
  getCommand = function(n) return (n == "long" or n == "game" or n == "wide" or n == "prints") and program(n) or nil end,
  getCommandFullscreen = function() return true end,
  getCommandBackground = function() return "always" end,
  getCommandScreen = function(n)
    if n == "wide" then return { width = 160, height = 50 } end
    if n == "game" then return { width = 50, height = 16 } end
  end,
}

local proc = require("kernel.process")
local S = {
  W = 80, H = 25, T = { error = "ERR", highlight = "HL", fg = "FG" }, cwd = "/", displayIdx = 1,
  tabs = { { type = "shell" } }, D = {},
  F = { join = function(a, b) return a .. "/" .. b end, exists = function() return false end },
  U = { getSession = function() return { user = "root", tier = 3 } end }, st = "r",
}
local dropped = 0
S.D.invalidate = function() dropped = dropped + 1 end
local exec = require("shell.panels.executor").build(S, {
  rp = function(p) return p end, makeProgramEnv = function() return {} end, C = {},
})

-- The shell runs one line for each it is given, and counts what it is told.
local line, focused, typed = nil, 0, {}
local shell = proc.spawn("shell@1", function()
  while true do
    local sig, _, ch = coroutine.yield()
    if sig == "tos_focus" then focused = focused + 1
    elseif sig == "key_down" then typed[#typed + 1] = string.char(ch) end
    if line then local l = line; line = nil; exec(l) end
  end
end, { display = 1 })
proc.setForeground(shell, 1, { kernel = true })
proc.tick()
local function steps(n) for _ = 1, n or 6 do proc.tick() end end
local function start(name) line = name; steps(); return proc.getForeground(1) end
local function behind() proc.setForeground(shell, 1, { kernel = true }); steps() end
local function finish(name) stop[name] = true; steps(); stop[name] = nil end

print("=== it ends in front: the shell is back ===")
do
  local long = start("long")
  test("setup: the program is in front", long ~= shell)
  focused = 0
  finish("long")
  test("the shell has the seat", proc.getForeground(1) == shell)
  test("...is told to draw", focused == 1, focused)
  test("...and has what the program said", S.outLines and S.outLines[1][1] == "long is done")
end

print("\n=== it ends behind the shell ===")
do
  start("long"); behind()
  focused, S.outLines = 0, nil
  finish("long")
  test("the shell keeps the seat and draws again: a tab is gone", proc.getForeground(1) == shell and focused == 1, focused)
  test("...and shows what it said", S.outLines and S.outLines[1][1] == "long is done")
end

print("\n=== it ends behind another program ===")
do
  local wide = start("wide"); behind()
  test("setup: the first asked for a size", size == "160x50", size)
  local game = start("game")
  test("setup: another is in front, at its own size", game ~= wide and game ~= shell and size == "50x16", size)
  focused, S.outLines, closed, dropped = 0, nil, {}, 0
  finish("wide")
  test("the card is left as the one in front has it", dropped == 0, dropped)
  test("setup: the first has ended, and its tab with it", proc.get(wide) == nil or proc.get(wide).state == "dead", closed[1])
  test("...", closed[1] == "wide", closed[1])
  test("the other keeps the seat", proc.getForeground(1) == game)
  test("...and the size it asked for", size == "50x16", size)
  test("the shell is not told to draw over it", focused == 0, focused)
  finish("game")
  test("when that ends too the shell is back, at its own size",
    proc.getForeground(1) == shell and focused == 1 and size == "80x25" and dropped == 1, size)
end

print("\n=== it is ended from outside ===")
do
  -- ^C twice, K in the Monitor or closing its tab: nothing of its own runs then.
  local apps = require("shell.panels.apps")
  local wide = start("wide")
  proc.kill(wide, { kernel = true })
  S.suspendIdleDraw = nil          -- as events.lua does once the shell is in front
  proc.setForeground(shell, 1, { kernel = true })
  apps.refreshTabs(S)
  test("the screen has the shell's size again", size == "80x25", size)

  wide = start("wide"); behind()
  S.suspendIdleDraw = nil
  apps.get("program").onClose(S, S.tabs[#S.tabs])
  test("...and when its tab is closed", size == "80x25" and (proc.get(wide) == nil or proc.get(wide).state == "dead"), size)
  S.tabs[#S.tabs] = nil

  wide = start("wide"); behind()
  local game = start("game")
  proc.kill(wide, { kernel = true })
  apps.refreshTabs(S)
  test("...but not under a program that is in front", size == "50x16", size)
  finish("game")
  test("...which gives it back in its turn", size == "80x25", size)
end

print("\n=== what was typed while it ran ===")
do
  -- `stock sides` typed two seconds after `stock list` arrived as `tock sides`.
  function proc_pause()
    local p = proc.get(proc.current().pid)
    p._coopYield = true
    coroutine.yield()
  end
  local function key(c) proc.tick(table.pack("key_down", "kb", c:byte(), 0, "ann")) end
  -- The first of them finds a process that has not begun: a key was handed
  -- to it as what it was started with, and was gone.
  line = "prints"; proc.tick()
  typed = {}
  key("d"); key("f"); steps(2)
  test("setup: the shell has not seen it", #typed == 0, table.concat(typed))
  finish("prints")
  test("a command that only prints: the keys reach the prompt", table.concat(typed) == "df", table.concat(typed))
  key("x"); steps(2)
  test("...in front of what comes after", table.concat(typed) == "dfx", table.concat(typed))

  local game = start("game")
  typed, reads = {}, {}
  key("a"); key("s")
  stop.game = true
  proc.get(game)._coopYield = true             -- in the middle of its last move
  key("\r")
  steps(); stop.game = nil
  test("a game that reads keys: what is left of them starts nothing", reads.game == 2 and #typed == 0,
    (reads.game or 0) .. " read, the prompt got " .. #typed)
end

print("\n=== fg PID ===")
do
  local C, said = {}, {}
  local function o(s) said[#said + 1] = s end
  assert(loadfile("tos/shell/panels/commands/admin.lua"))()(C,
    setmetatable({ P = proc, K = {}, T = S.T, tier = 3 }, { __index = S, __newindex = S }),
    { adminOnly = function() return true end, rp = function(p) return p end })
  local told = 0
  local app = proc.spawn("app@1", function()
    while true do if coroutine.yield() == "tos_focus" then told = told + 1 end end
  end, { display = 1 })
  local daemon = proc.spawn("daemon", function() while true do coroutine.yield() end end, {})
  steps()
  C.fg({ tostring(daemon) }, o)
  test("one without a screen: refused", said[1] and said[1]:find("no screen", 1, true) and proc.getForeground(1) ~= daemon, said[1])
  said = {}
  C.fg({ tostring(app) }, o); steps()
  test("it has the seat", proc.getForeground(1) == app)
  test("...is told to draw", told == 1, told)
  test("...and nothing is printed under it", #said == 0, said[1])
  proc.kill(app, { kernel = true }); proc.kill(daemon, { kernel = true })
end

print()
print(string.format("Results: %d passed, %d failed", passed, failed))
if failed > 0 then os.exit(1) end
print("All tests passed.")
