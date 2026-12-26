-- ╔══════════════════════════════════════════════════════════════╗
-- ║  Test: kernel.instrument puts countdowns in a program's loops   ║
-- ║                                                                ║
-- ║  A program is rewritten on its way into load(). Whatever that   ║
-- ║  does to it, it must still be the same program: every byte of   ║
-- ║  the source in its order, every line where it was, and nothing  ║
-- ║  put inside a string or a comment. So every Lua file of TOS is   ║
-- ║  read here and compared, and a second, slower lexer counts the   ║
-- ║  loops.                                                        ║
-- ╚══════════════════════════════════════════════════════════════╝
-- Run: lua usr/lib/tests/test_instrument.lua   (from the TOS-Dev root)

local passed, failed = 0, 0
local function test(name, cond, why)
  if cond then passed = passed + 1; print("  PASS: " .. name)
  else failed = failed + 1; print("  FAIL: " .. name .. (why and "  (" .. tostring(why) .. ")" or "")) end
end
local function eq(name, expected, actual)
  test(name, expected == actual, "expected " .. tostring(expected) .. ", got " .. tostring(actual))
end

package.path = "tos/?.lua;TOS-Dev/tos/?.lua;" .. package.path
local clock, free = 0, 4e6
package.loaded["component"] = {}
package.loaded["computer"] = { uptime = function() return clock end,
  freeMemory = function() return free end }

local I = require("kernel.instrument")
print("=== kernel.instrument Tests ===")

local TICK = " _tk=_tk-1 if _tk<0 then _tk=_tY()end "
local function scan(src)
  local out, small = {}, 0
  local n = I.scan(src, function(piece)
    if #piece == 0 then small = small + 1 end      -- load() would stop here
    out[#out + 1] = piece
  end)
  return n, table.concat(out), small
end
local function without(text)
  local out, pos = {}, 1
  while true do
    local a, b = text:find(TICK, pos, true)
    if not a then out[#out + 1] = text:sub(pos); return table.concat(out) end
    out[#out + 1] = text:sub(pos, a - 1); pos = b + 1
  end
end

-- ── What counts as a loop, and what only looks like one ────────────
for _, c in ipairs({
  { "while true do end", 1 }, { "repeat until x", 1 }, { "for i = 1, 2 do x() end", 1 },
  { "do local x = 1 end", 1 }, { "::a:: goto a", 1 },
  { "local s = 'do repeat goto'", 0 }, { 'local s = "a\\"do" do end', 1 },
  { "-- do\nx = 1 --[[ do\n do ]] do end", 1 }, { "s = [==[ do ]] do ]==] do end", 1 },
  { "x = [[\ndo\n]] do end", 1 }, { "local undo, redo, dodo, do_, _do = 1", 0 },
  { "s = 'a\\\ndo' do end", 1 }, { "s = 'x\\\r\ndo' do end", 1 },
  { "s = 'a\\z\n   \n do' do end", 1 }, { "s = '\\\\' do end", 1 },
  { "t[1] = 2 t[x] = [[do]] do end", 1 }, { "a = b-c do end", 1 },
  { "a = b--c do end\ndo end", 1 }, { "--[==[ do\n]==] do end", 1 }, { "--[=do\ndo end", 1 },
  { "x = 'unfinished do", nil }, { "", 0 },
}) do
  local n, text = scan(c[1])
  eq(("%q"):format(c[1]):gsub("\\\n", "\\n"), c[2], n)
  if n then eq("  ...and it is the same program", c[1], without(text)) end
end

-- ── Lines longer than the window, cut at every place ───────────────
do
  local bad
  for k = 370, 450 do
    local src = ("a"):rep(k) .. " = 1 do x = '" .. ("\\'"):rep(300) .. "do' end while x do end"
    local n, text = scan(src)
    if n ~= 2 or without(text) ~= src then bad = k end
  end
  eq("a word, a string and an escape across the window's edge", nil, bad)
  local src = ("x = 1 "):rep(200) .. "do end " .. ("y = 2 "):rep(200) .. "repeat until true"
  eq("loops far along one line", 2, (scan(src)))
end

-- ── Every Lua file TOS has ─────────────────────────────────────────
--! The second opinion is Lua's own: a file's tokens are read one at a time
--! with load() left out of it, slowly and with no fast path.
local function count(src)
  local n, pos = 0, 1
  while pos <= #src do
    local c = src:sub(pos, pos)
    local long = src:match("^%[(=*)%[", pos)
    local comment = src:match("^%-%-", pos)
    local commentLong = comment and src:match("^%-%-%[(=*)%[", pos)
    if long or commentLong then
      local _, e = src:find("]" .. (long or commentLong) .. "]", pos, true)
      pos = (e or #src) + 1
    elseif comment then pos = (src:find("\n", pos, true) or #src) + 1
    elseif c == '"' or c == "'" then
      pos = pos + 1
      while src:sub(pos, pos) ~= c do
        pos = pos + (src:sub(pos, pos) == "\\" and 2 or 1)
        if pos > #src then break end
      end
      pos = pos + 1
    elseif c:match("[%a_]") then
      local word = src:match("^[%w_]+", pos)
      if word == "do" or word == "repeat" or word == "goto" then n = n + 1 end
      pos = pos + #word
    elseif c:match("%d") then pos = pos + #src:match("^[%w%.]+", pos)
    else pos = pos + 1 end
  end
  return n
end
do
  local list = assert(loadfile("tos/system_manifest.lua") or loadfile("TOS-Dev/tos/system_manifest.lua"))()
  local files, loops, wrong = 0, 0, {}
  for _, f in ipairs(list) do
    local h = f.path:match("%.lua$") and io.open(f.path:sub(2), "rb")
    if h and f.path ~= "/tos/kernel/instrument.lua" then     -- it says TICK itself
      local src = h:read("a"); h:close()
      local n, text, small = scan(src)
      files, loops = files + 1, loops + (n or 0)
      if n ~= count(src) or without(text) ~= src or small > 0
         or not load("local _tY,_tk=...,0 return function(...)" .. text .. "\nend") then
        wrong[#wrong + 1] = f.path
      end
    elseif h then h:close() end
  end
  test("all of TOS was read (" .. files .. " files, " .. loops .. " loops)", files > 100 and loops > 1000)
  eq("each is the same program with a countdown in every loop", "", table.concat(wrong, " "))
end

-- ── Function entries, for code that has a limit ───────────────────
print("-- at the start of a function, when asked --")
for _, c in ipairs({
  { "local function f(n) return f(n + 1) end f(1)", 1 },
  { "local t = { a = function() end, b = function (x, ...) return x end }", 2 },
  { "function a.b:c(\n  one, -- not here: )\n  two)\n  return one end", 1 },
  { "local s = 'function (x)' -- function (y)", 0 },
  { "for i = 1, 3 do x(function(a) return a end) end", 2 },
}) do
  local out = {}
  local n = I.scan(c[1], function(p) out[#out + 1] = p end, true)
  local text = table.concat(out)
  eq(c[1]:sub(1, 30):gsub("\n", " ") .. "...", c[2], n)
  test("...is still a program, and the same one", load(text) ~= nil and without(text) == c[1], text)
end
do
  local fn = I.load("local function f(n) if n > 1e7 then return n end return f(n + 1) end return f(1)", "=p", {},
    function() error("ended", 0) end, true)
  local ok, e = pcall(fn)
  test("so one that only calls itself can be ended", not ok and e == "ended", e)
  local _, with = I.load("return f(1)", "=p", {}, function() end, true)
  eq("and even a program with neither has gone through it", true, with)
end

-- ── Loading ────────────────────────────────────────────────────────
print("-- loading --")
local turns = 0
local function turn() turns = turns + 1; return false end
do
  local env = { tostring = tostring, select = select, error = error, pcall = pcall }
  local fn, with = I.load("local a, b = ... local n = 0 for i = 1, 5000 do n = n + a end return n, b, select('#', ...)",
    "=prog", env, turn)
  test("a program with a loop has countdowns", with == true)
  local n, b, args = fn(2, nil)
  eq("it computes what it did", 10000, n)
  eq("and gets its arguments", 2, args)
  test("the clock was asked now and then, not every time", turns > 5 and turns < 200, turns)

  local _, plain = I.load("return 1 + 1", "=prog", env, turn)
  eq("one without a loop is left alone", nil, plain)

  fn = I.load("\n\nfor i = 1, 3 do\n  error('here')\nend", "=prog", env, turn)
  local _, e = pcall(fn)
  eq("an error names the line the author wrote", "prog:4: here", e)

  fn = I.load("x = 5 for i = 1, 1 do y = x end return y", "=prog", env, turn)
  eq("globals are the program's own", 5, fn())
  test("and nothing of ours is among them", env._tk == nil and env._tY == nil and env.y == 5)

  fn = I.load("local _ENV = { n = 0 } for i = 1, 100 do n = n + 1 end return n", "=prog", env, turn)
  eq("a program that swaps its _ENV still runs", 100, fn())

  fn = I.load("for i = 1, 3 do for j = 1, 3 do if j == 2 then goto continue end x = j ::continue:: end end return x",
    "=prog", env, turn)
  eq("goto continue still compiles", 3, fn and fn())
end

-- ── Falling back ───────────────────────────────────────────────────
print("-- what cannot be done is loaded as it was --")
do
  local fn, err = I.load("for i = 1, 3 do oops(", "=prog", {}, turn)
  local _, own = load("for i = 1, 3 do oops(", "=prog")
  eq("a mistake is reported in Lua's own words", own, err)
  eq("...and gives no function", nil, fn)

  local names = {}
  for i = 1, 200 do names[i] = "v" .. i end
  local many = "local " .. table.concat(names, ",", 1, 200) .. " = 1 for i = 1, 0 do end return v1"
  local real, own2 = load(many)
  local got, msg = I.load(many, "=p", {}, turn)
  eq("too many locals: the same verdict", real == nil, got == nil)

  free = 40000
  local _, with = I.load("for i = 1, 3 do end return 7", "=prog", {}, turn)
  test("a small program still gets them at 40 KB free", with == true)
  local f, w = I.load("for i = 1, 3 do end return 7" .. (" "):rep(5000), "=prog", {}, turn)
  test("a bigger one there runs without", w == nil and f() == 7)
  free = 4e6

  _, with = I.load("-- tos:cooperative\nfor i = 1, 3 do end", "=prog", {})
  eq("a program can say it yields by itself", nil, with)
  _, with = I.load("for i = 1, 3 do end", "=prog", {}, false)
  eq("and so can whoever loads it", nil, with)
  eq("a compiled chunk stays refused", nil, (I.load(string.dump(function() for _ = 1, 2 do end end), "=prog", {}, turn)))
end

-- ── The countdown settles where the clock moves now and then ───────
do
  local looks, loops, cost = 0, 0, 0.0001
  local fn = I.load("for i = 1, N do work() end", "=prog",
    { N = 60000, work = function() loops = loops + 1; clock = math.floor((loops * cost) / 0.05) * 0.05 end },
    function() looks = looks + 1; return false end)
  fn()                                    -- 0.1 ms a loop: 500 of them are one step of the clock
  test("cheap loops: looked at the clock at least every 50 ms or so", looks >= 100, looks)
  test("and not more than every few ms", looks < 1500, looks)
end

print()
print(string.format("Results: %d passed, %d failed", passed, failed))
if failed > 0 then print("*** TESTS FAILED ***"); os.exit(1) end
print("All tests passed.")
