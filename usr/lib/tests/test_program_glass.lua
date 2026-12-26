-- ╔══════════════════════════════════════════════════════════════╗
-- ║  Test: a program draws on its seat only while it is in front  ║
-- ║                                                               ║
-- ║  ^B hands the seat to the shell, which paints itself. The      ║
-- ║  program behind it is not stopped at once: it finishes what it ║
-- ║  was at, gets the keys typed before ^B, and a dashboard        ║
-- ║  refreshes on a timer. All of it was painted over the shell,   ║
-- ║  and stayed there: ^B a moment after a number typed into calc  ║
-- ║  left the sheet on the screen, with the shell under it reading ║
-- ║  the keys (headless machine, 2026-12-25).                      ║
-- ║                                                               ║
-- ║  The real scheduler, sandbox and compat.term over a graphics   ║
-- ║  card that writes down what reaches it.                        ║
-- ╚══════════════════════════════════════════════════════════════╝
-- Run: lua usr/lib/tests/test_program_glass.lua   (from the TOS-Dev root)

local passed, failed = 0, 0
local function test(name, cond, detail)
  if cond then passed = passed + 1; print("  PASS: " .. name)
  else
    failed = failed + 1
    print("  FAIL: " .. name .. (detail ~= nil and ("  (" .. tostring(detail) .. ")") or ""))
  end
end

local clock = 0
package.loaded["computer"] = {
  uptime = function() return clock end,
  pullSignal = function() return nil end, pushSignal = function() end,
  freeMemory = function() return 1e6 end, totalMemory = function() return 1e6 end,
  address = function() return "test" end,
}

-- ── Two cards; each notes every call that would change its screen ──
-- A method is a callable table, as on the real machine.
local reached = {}
local function method(fn) return setmetatable({}, { __call = function(_, ...) return fn(...) end }) end
local function card(addr)
  local fg, bg = 0xFFFFFF, 0x000000
  local function mark(what) reached[#reached + 1] = addr .. ":" .. what end
  return {
    address = addr, type = "gpu",
    getResolution = method(function() return 80, 25 end),
    getForeground = method(function() return fg, false end),
    getBackground = method(function() return bg, false end),
    getActiveBuffer = method(function() return 0 end),
    getScreen     = method(function() return "screen-1" end),
    getDepth      = method(function() return 8 end),
    setForeground = method(function(c) mark("fg"); local old = fg; fg = c; return old, false end),
    setBackground = method(function(c) mark("bg"); local old = bg; bg = c; return old, false end),
    set    = method(function(x, y, s) mark("set " .. x .. "," .. y .. " " .. s); return true end),
    fill   = method(function() mark("fill"); return true end),
    copy   = method(function() mark("copy"); return true end),
    bitblt = method(function() mark("bitblt"); return true end),
    setResolution   = method(function() mark("resolution"); return true end),
    setActiveBuffer = method(function() mark("buffer"); return 0 end),
  }
end
local DEV = { ["gpu-1"] = card("gpu-1"), ["gpu-2"] = card("gpu-2") }
local function list(filter)
  local at, order = 0, { "gpu-1", "gpu-2" }
  return function()
    if filter and filter ~= "gpu" then return nil end
    at = at + 1
    if order[at] then return order[at], "gpu" end
  end
end
package.loaded["component"] = {
  list = list,
  type = function(a) return DEV[a] and "gpu" or nil end,
  proxy = function(a) return DEV[a] end,
  slot = function() return 0 end,
  get = function(a) return a end,
  invoke = function(a, m, ...) return DEV[a][m](...) end,
  isAvailable = function(t) return t == "gpu" end,
  getPrimary = function() return DEV["gpu-1"] end,
}
package.loaded["kernel.fs"] = {
  exists = function() return false end, isDirectory = function() return false end,
  readFile = function() return nil end,
}
local SEATS = { [1] = { gpu = "gpu-1", keyboards = {} }, [2] = { gpu = "gpu-2", keyboards = {} } }

package.path = "tos/?.lua;" .. package.path
local proc = require("kernel.process")
local function seat() local p = proc.current(); return p and p.display end
package.loaded["kernel.screen"] = {
  callerSeat = seat, seatDevices = function(i) return SEATS[i] end,
  callerDevices = function() return SEATS[seat() or 0] end,
  invalidateAll = function() end,
}
local sandbox = require("kernel.sandbox")
local display = require("kernel.display")
display.init(DEV["gpu-1"], 80, 25)

local function env() return sandbox.build({ caps = { component = true, gpu = true, ["compat.io"] = true } }) end
-- Run one step and say what reached the cards in it.
local function step(signal)
  reached = {}
  proc.tick(signal)
  return table.concat(reached, " | ")
end

print("=== a program behind the shell does not draw over it ===")
do
  local shell = proc.spawn("shell@1", function() while true do coroutine.yield() end end, { display = 1 })
  local e = env()
  -- Fetched as the module loads, which the shell does, as many programs do it.
  local early = e.component.proxy("gpu-1")
  local got = {}
  local pid = proc.spawn("prog:sheet@1", function()
    local gpu = e.component.proxy(e.component.list("gpu")())
    while true do
      got = { gpu.setForeground(0x00FF00) }
      got[#got + 1] = gpu.set(1, 1, "sheet")
      early.set(2, 2, "early")
      e.component.gpu.fill(1, 1, 80, 25, " ")
      e.component.invoke("gpu-1", "set", 3, 3, "invoked")
      gpu.copy(1, 2, 80, 20, 0, -1)
      got.w = gpu.getResolution()
      coroutine.yield()
    end
  end, { background = "drowsy", display = 1 })

  proc.setForeground(pid, 1, { kernel = true })
  local seen = step()
  test("in front, every way of drawing reaches the screen",
    seen:find("set 1,1 sheet", 1, true) and seen:find("set 2,2 early", 1, true)
    and seen:find("fill", 1, true) and seen:find("set 3,3 invoked", 1, true)
    and seen:find("copy", 1, true) and seen:find(":fg", 1, true) and true, seen)
  test("and answers as the card does", got[1] == 0xFFFFFF and got[3] == true, got[1])

  proc.setForeground(shell, 1, { kernel = true })
  local over = {}
  for _ = 1, 4 do
    got = {}
    local s = step()
    if s ~= "" then over[#over + 1] = s end
  end
  test("behind the shell, nothing it draws does", #over == 0, over[1])
  test("it went on running all the same", got.w == 80 or proc.bgState(pid) == "drowsy")

  -- The answers it gets must be ones a program can use.
  got = {}
  step(); step()
  test("setForeground still answers with a colour", type(got[1]) == "number", got[1])
  test("set still answers true", got[#got] == true, got[#got])

  proc.setForeground(pid, 1, { kernel = true })
  seen = step()
  test("in front again, it draws again", seen:find("set 1,1 sheet", 1, true) ~= nil, seen)
  proc.kill(pid, { kernel = true })
end

print("\n=== nor through the terminal library ===")
do
  local shell = proc.spawn("shell@1", function() while true do coroutine.yield() end end, { display = 1 })
  local e = env()
  local term = e.require("compat.term")
  local ran = 0
  local pid = proc.spawn("prog:old@1", function()
    while true do
      term.clear()
      term.write("words")
      term.gpu().set(5, 5, "raw")
      ran = ran + 1
      coroutine.yield()
    end
  end, { background = "always", display = 1 })
  proc.setForeground(pid, 1, { kernel = true })
  local seen = step()
  test("in front, term.gpu() draws", seen:find("set 5,5 raw", 1, true) ~= nil, seen)
  test("and so does term.write", seen:find("words", 1, true) ~= nil and seen:find("fill", 1, true) ~= nil, seen)
  proc.setForeground(shell, 1, { kernel = true })
  ran = 0
  local over = {}
  for _ = 1, 4 do
    local s = step()
    if s ~= "" then over[#over + 1] = s end
  end
  test("behind the shell, neither does", #over == 0, over[1])
  test("and the program runs on", ran > 0, ran)
  proc.kill(pid, { kernel = true })
end

print("\n=== what is not such a program draws as it did ===")
do
  local shell = proc.spawn("shell@1", function() while true do coroutine.yield() end end, { display = 1 })
  proc.setForeground(shell, 1, { kernel = true })
  local e = env()
  local pid = proc.spawn("service", function()
    while true do
      e.component.proxy(e.component.list("gpu")()).set(1, 1, "clock")
      coroutine.yield()
    end
  end, { display = 1 })
  local seen = step()
  test("a process that was never a tab", seen:find("clock", 1, true) ~= nil, seen)
  proc.kill(pid, { kernel = true })

  -- The other seat's front has nothing to do with this one's.
  local far = env()
  local pid2 = proc.spawn("prog:far@2", function()
    while true do
      far.component.proxy(far.component.list("gpu")()).set(1, 1, "seat two")
      coroutine.yield()
    end
  end, { background = "drowsy", display = 2 })
  proc.setForeground(pid2, 2, { kernel = true })
  seen = step()
  test("a program in front on seat 2, with the shell in front on seat 1",
    seen:find("gpu-2:set 1,1 seat two", 1, true) ~= nil, seen)
  proc.kill(pid2, { kernel = true })
end

print()
print(string.format("Results: %d passed, %d failed", passed, failed))
if failed > 0 then os.exit(1) end
print("All tests passed.")
