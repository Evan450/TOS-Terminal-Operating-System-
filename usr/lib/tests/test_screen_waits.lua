-- ╔══════════════════════════════════════════════════════════════╗
-- ║  Regression Test: a screen that waits leaves the machine going ║
-- ║                                                                ║
-- ║  The kiosk's prompt, the tutorial, the tape menu and the       ║
-- ║  package picker read computer.pullSignal themselves. That      ║
-- ║  stops every other process and takes their signals: a machine  ║
-- ║  at the kiosk's prompt answered no ping (headless runner), its ║
-- ║  services stood still, and what was typed at a second seat     ║
-- ║  went to the tutorial somebody was reading at the first.       ║
-- ║                                                                ║
-- ║  Each runs here as a process of the real kernel.process, next  ║
-- ║  to one that stands for the rest of the machine.               ║
-- ╚══════════════════════════════════════════════════════════════╝
-- Run: lua usr/lib/tests/test_screen_waits.lua   (from TOS-Dev)

local passed, failed = 0, 0
local function test(name, cond, detail)
  if cond then passed = passed + 1; print("  PASS: " .. name)
  else
    failed = failed + 1
    print("  FAIL: " .. name .. (detail ~= nil and ("  (" .. tostring(detail) .. ")") or ""))
  end
end
package.path = "tos/?.lua;tos/?/init.lua;" .. package.path

-- ── The machine: a queue of signals, and who took one from it ──────
local clock, queue, inProcess, raw = 0, {}, nil, 0
package.loaded["computer"] = {
  uptime = function() return clock end,
  pullSignal = function(t)
    if inProcess and inProcess() then
      raw = raw + 1
      if raw > 20 then error("a raw wait inside a process") end
    end
    local s = table.remove(queue, 1)
    if s then return table.unpack(s) end
    clock = clock + math.min(t or 3600, 3600)
  end,
  pushSignal = function() end, beep = function() end,
  freeMemory = function() return 4e6 end, totalMemory = function() return 8e6 end,
  address = function() return "pc" end,
}
local drawn = 0
local gpu = setmetatable({
  getResolution = function() return 80, 25 end, maxResolution = function() return 80, 25 end,
  getViewport = function() return 80, 25 end, getDepth = function() return 8 end,
  set = function() drawn = drawn + 1 end,
}, { __index = function() return function() return 0 end end })
package.loaded["component"] = {
  list = function(kind) local done = kind ~= "gpu"
    return function() if not done then done = true; return "gpu-1" end end end,
  proxy = function() return gpu end, isAvailable = function() return false end,
  invoke = function() end,
}
local proc = require("kernel.process")
local event = require("kernel.event")
inProcess = proc.inProcess or function() return proc.current() ~= nil end

--- Run `body` as the process in front, give it `keys` one after another, and
--- report how many turns another process got meanwhile.
local function screen(body, keys)
  local r = { others = 0 }
  queue, raw, drawn = {}, 0, 0
  local other = proc.spawn("service", function()
    while true do r.others = r.others + 1; coroutine.yield() end
  end)
  r.pid = proc.spawn("screen", function() r.ok, r.err = pcall(body); r.ended = true end)
  proc.setForeground(r.pid, nil, { kernel = true })
  local function turn()
    local sig = table.pack(event.pull(0.1))
    proc.tick(sig[1] and sig or nil)
  end
  for _ = 1, 10 do turn() end
  local before = r.others
  for _ = 1, 10 do turn() end
  r.waiting = r.others - before          -- turns while the screen only waits
  for _, k in ipairs(keys) do
    if type(k) == "table" then queue[#queue + 1] = k else k() end
    for _ = 1, 3 do turn() end
  end
  r.raw = raw
  proc.kill(r.pid, { kernel = true })
  proc.kill(other, { kernel = true })
  return r
end
local function key(ch, code) return { "key_down", "kb", ch or 0, code or 0, "player" } end

local display = setmetatable({
  getTheme = function() return { fg = 1, bg = 0 } end, getSize = function() return 80, 25 end,
  set = function() drawn = drawn + 1 end,
}, { __index = function() return function() end end })
local function check(what, r)
  test(what .. ": the rest of the machine goes on while it waits", r.waiting >= 8, r.waiting)
  test("...and none of its signals are taken", r.raw == 0, r.raw)
  test("...and its keys reach it", r.ended and r.ok, r.err or "still waiting")
end

print("=== the kiosk ===")
do
  local ran = {}
  package.loaded["shell.panels.helpers"] = { mayHavePackages = function() return false end,
    liveTier = function() return 1 end, resolvePath = function(_, p) return p end }
  package.loaded["shell.panels.commands"] = { build = function()
    return { date = function() ran[#ran + 1] = "date" end } end, entry = function() end }
  local session = { user = "kiosk", tier = 1, home = "/public" }
  _G._TOS = { display = display, net = {}, config = {}, log = function() end, process = proc,
    users = { getSession = function() return session end, logout = function() end },
    securefs = { exists = function() return false end } }
  local kiosk = require("shell.kiosk")
  local mark, behind
  local front = true
  local kernel = { getDisplay = function() return display end, isForeground = function() return front end }
  local r = screen(function() kiosk.run(kernel, "tok") end,
    { key(100), key(97),                                        -- da
      function() mark = drawn; front = false; clock = clock + 100 end,
      function() behind = drawn - mark; front = true end,
      function() mark = drawn; proc.signalKernel(proc.getForeground(), "tos_focus") end,
      function() mark = drawn - mark end,
      key(116), key(101), key(13, 28), key(4, 32) })            -- te, Enter, Ctrl+D
  check("the kiosk's prompt", r)
  test("it draws nothing while the monitor is over it", behind == 0, behind)
  test("the monitor closing over it has it drawn again", (mark or 0) >= 3, mark)
  test("...with the half typed line kept", ran[1] == "date", ran[1])
end

print("=== the tutorial ===")
do
  local tutorial = require("shell.tutorial")
  local F = { exists = function() return false end, writeFile = function() return true end }
  local U = { getSession = function() return { user = "alice", tier = 1, home = "/home/alice" } end }
  local r = screen(function() tutorial.run({ D = display, F = F, U = U, st = "tok", W = 80, H = 25 }) end,
    { key(13, 28), key(17, 16), function() end, key(121, 21) })      -- Enter, Ctrl+Q, wait, y
  check("the tutorial", r)
end

print("=== the computer takes over ===")
do
  local r = screen(function() require("shell.panels.takeover").run({ who = "root", D = display }) end,
    { key(17, 16) })
  test("the rest of the machine goes on while it plays", r.waiting >= 8, r.waiting)
  test("...and none of its signals are taken", r.raw == 0, r.raw)
end

print("=== chat with no network ===")
do
  local r = screen(function() require("shell.chat").run({
    getDisplay = function() return display end, getEvent = function() return event end, getNet = function() end }) end, { key(32, 57) })
  check("the message that there is none", r)
end

print("=== the tape menu ===")
do
  local launcher = require("shell.launcher")
  local ran
  local r = screen(function()
    launcher.run({ display = display, profile = { title = "Mine", items = { { label = "Date", run = "date" } } },
      runLine = function(l) ran = l; return { { "today", 1 } } end })
  end, { key(49, 2), key(32, 57), key(113, 16) })                    -- 1, any key, q
  check("the tape menu", r)
  test("...and it ran the item", ran == "date", ran)
end

print("=== the package picker ===")
do
  package.loaded["kernel.pkg"] = {
    installByName = function() return true, { installed = {}, skipped = {} } end,
    listAllAvailable = function() return { { name = "snake", version = "1.0.1", category = "games",
      description = "Snake", root = "/mnt/d/snake" } } end,
    repoRoots = function() return {} end, info = function() return nil end,
  }
  package.loaded["kernel.users"] = { currentSession = function() return { tier = 3, user = "root" } end,
    TIER = { ADMIN = 2 } }
  package.loaded["kernel.fs"] = { exists = function() return false end }
  local picker = require("shell.pkgpicker")
  local r = screen(function() picker.run({}) end, { key(103, 34), key(113, 16) })      -- G, Q
  check("the package picker", r)
end

print(string.format("\n  Results: %d passed, %d failed\n", passed, failed))
if failed > 0 then print("*** TESTS FAILED ***"); os.exit(1) end
print("All tests passed.")
