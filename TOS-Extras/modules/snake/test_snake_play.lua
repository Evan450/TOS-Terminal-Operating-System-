-- ╔══════════════════════════════════════════════════════════════╗
-- ║  Regression Test: a game of snake, with a player at the keys  ║
-- ║                                                              ║
-- ║  The rules and the score file have tests of their own. This   ║
-- ║  plays the real init.lua against a clock and a keyboard: what ║
-- ║  a key does at the wrong moment, a pause, coming back from    ║
-- ║  ^B, and a score file that is damaged or cannot be written.   ║
-- ╚══════════════════════════════════════════════════════════════╝
-- Run: lua modules/snake/test_snake_play.lua   (from the TOS-Extras root)

local passed, failed = 0, 0
local function test(name, cond, detail)
  if cond then passed = passed + 1; print("  PASS: " .. name)
  else failed = failed + 1; print("  FAIL: " .. name .. (detail and "  (" .. tostring(detail) .. ")" or "")) end
end

local here = (arg and arg[0]) or "modules/snake/test_snake_play.lua"
local base = here:gsub("[^/\\]*$", "")
local function source(name)
  local f = io.open(base .. name, "rb") or assert(io.open("modules/snake/" .. name, "rb"))
  local s = f:read("a"); f:close(); return s
end

local HOME = "/home/ann/.snake_hs"

--- Play with `events`, a list of { at, signal... } by the clock. Returns
--- { ok, err, ended (when it left), pulls, spins (pulls that did not wait),
--- at(t) (the screen as it was at time t) }.
local function play(events, opts)
  opts = opts or {}
  local W, H, clock = 80, 25, 0
  local rows, shots = {}, {}
  local function wipe(c) for y = 1, H do rows[y] = {}; for x = 1, W do rows[y][x] = c end end end
  wipe(" ")
  local function text()
    local t = {}
    for y = 1, H do t[y] = table.concat(rows[y]) end
    return table.concat(t, "\n")
  end
  local function put(x, y, s)
    for ch in s:gmatch("[%z\1-\127\194-\244][\128-\191]*") do
      if rows[y] and x >= 1 and x <= W then rows[y][x] = ch end
      x = x + 1
    end
  end
  local gpu = {
    getResolution = function() return W, H end, getDepth = function() return 8 end,
    setForeground = function() end, setBackground = function() end, set = put,
    fill = function(x, y, w, h, c) for r = y, y + h - 1 do put(x, r, c:rep(w)) end end,
  }
  local G = { spins = 0, disk = opts.disk or {} }
  local computer = {
    uptime = function() return clock end, beep = function() end,
    pullSignal = function(timeout)
      if timeout and timeout <= 0 then G.spins = G.spins + 1; clock = clock + 0.001 end
      shots[#shots + 1] = { at = clock, text = text() }
      local e = events[1]
      local wake = timeout and clock + timeout or math.huge
      if e and e[1] <= wake then
        table.remove(events, 1)
        clock = math.max(clock, e[1])
        if e[2] == "tos_focus" then wipe("?") end      -- what was there meanwhile
        return table.unpack(e, 2)
      end
      if wake == math.huge or clock > 900 then error("nobody is left to press a key", 0) end
      clock = wake
      return nil
    end,
  }
  local component = {
    list = function(kind) local n = 0; return function() n = n + 1; if kind == "gpu" and n == 1 then return "g" end end end,
    proxy = function() return gpu end,
  }
  local fs = {
    home = function() return "/home/ann" end,
    exists = function(p) return G.disk[p] ~= nil end,
    readFile = function(p) return G.disk[p] end,
    writeFile = function(p, d)
      if opts.full then return false, "not enough space" end
      G.disk[p] = d; return true
    end,
  }
  local env
  env = setmetatable({ fs = fs, require = function(name)
    if name == "component" then return component end
    if name == "computer" then return computer end
    if name == "snake.logic" then return assert(load(source("logic.lua"), "=snake/logic.lua", "t", env))() end
    error("module not found: " .. name)
  end }, { __index = _G })
  local mod = assert(load(source("init.lua"), "=snake/init.lua", "t", env))()
  G.ok, G.err = pcall(mod.commands.snake, {}, function() end)
  G.ended = clock
  function G.at(t)
    local best = ""
    for _, s in ipairs(shots) do if s.at <= t then best = s.text end end
    return best
  end
  return G
end
local function key(t, ch, code) return { t, "key_down", "kb", ch, code } end
local function has(s, needle) return s:find(needle, 1, true) ~= nil end

print("A game of snake")

-- Nothing pressed: 20 cells to the wall at 0.22 s each, so it dies near 4.6 s.
local g = play({ key(20, 32, 57) })
test("left alone it ends at the wall, and waits for a key", g.ok and g.ended >= 20 and has(g.at(10), "Game Over"), g.err)

g = play({ key(1, 1081, 16), key(20, 32, 57) })
test("a key of another alphabet does not end the game", g.ok and has(g.at(3), "Score 0"), g.err)

-- The turn that came too late, and the key still held as it dies.
local died
for t = 4, 12, 0.05 do if has(g.at(t), "Game Over") then died = t; break end end
g = play({ key(died + 0.1, 0, 200), key(died + 0.4, 0, 200), key(30, 32, 57) })
test("the key that came too late does not take the score away with it", g.ok and g.ended >= 30, g.ended)

g = play({ key(1, 112, 25), key(61, 113, 16) })
test("a pause waits, and does not spin (" .. g.spins .. " pulls that did not wait in a minute)", g.ok and g.spins < 20, g.err)

g = play({ { 20, "tos_focus" }, key(30, 32, 57) })
test("back from ^B, the result is drawn again", has(g.at(25), "Game Over") and has(g.at(25), "Score: 0"))
test("...and nothing of what was there meanwhile is left", not has(g.at(25), "?"))

g = play({ key(20, 32, 57) }, { disk = { [HOME] = "99999999999999999999 up 5s\nrubbish\n12 up 9s\n-4\n" } })
test("a damaged score file costs the bad lines, not the result", g.ok and has(g.at(10), "1. 12"), g.err)

g = play({ key(20, 32, 57) }, { full = true })
test("a score that could not be saved says so", has(g.at(10), "not saved"))
g = play({ key(20, 32, 57) })
test("...and one that was does not", g.disk[HOME] ~= nil and not has(g.at(10), "not saved"))

print()
print(string.format("Results: %d passed, %d failed", passed, failed))
if failed > 0 then print("*** TESTS FAILED ***"); os.exit(1) end
print("All tests passed.")
