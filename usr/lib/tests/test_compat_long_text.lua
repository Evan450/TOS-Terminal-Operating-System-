-- ╔══════════════════════════════════════════════════════════════════╗
-- ║  Regression Test: a program that reads a long file                 ║
-- ║                                                                    ║
-- ║  io.lines looked for the end of every line with a pattern, on the  ║
-- ║  4 KB it had read ahead, and OpenComputers runs a pattern on a     ║
-- ║  long text in Lua: a second for every 180 KB read, on top of the   ║
-- ║  program's own work. Each line also left a new copy of the rest    ║
-- ║  of the 4 KB behind. read(n) joined what it had to every piece     ║
-- ║  that came in: 10 MB of copies for 200 KB. text.wrap and           ║
-- ║  text.trim did the same to what they were given, and on a long     ║
-- ║  text OpenComputers' matcher gave text.wrap an empty line after    ║
-- ║  every paragraph besides.                                          ║
-- ╚══════════════════════════════════════════════════════════════════╝
-- Run: lua usr/lib/tests/test_compat_long_text.lua   (from the TOS-Dev root)

local passed, failed = 0, 0
local function test(name, cond, detail)
  if cond then passed = passed + 1; print("  PASS: " .. name)
  else failed = failed + 1; print("  FAIL: " .. name .. (detail ~= nil and ("  [" .. tostring(detail) .. "]") or "")) end
end

local here = ((arg and arg[0]) or ""):gsub("[^/\\]*$", "")
local WORK = dofile(here .. "fixture_work.lua")
local buffer = assert(loadfile("tos/compat/buffer.lua"))()
local text = assert(loadfile("tos/compat/text.lua"))()
local SECOND = 95e6

-- A file as OpenComputers gives it: 2 KB a read at most, or `step` bytes.
local function open(data, step)
  local at = 1
  return buffer.new("r", { read = function(_, n)
    if at > #data then return nil end
    local piece = data:sub(at, at + math.min(n, step or 2048) - 1)
    at = at + #piece
    return piece
  end })
end
local function linesOf(data, fmt, step)
  local t = {}
  for l in open(data, step):lines(fmt) do t[#t + 1] = l end
  return t
end
-- What the lines are, worked out a byte at a time.
local function reference(data, keep)
  local t, from, i = {}, 1, 1
  while i <= #data do
    local c = data:sub(i, i)
    if c == "\r" or c == "\n" then
      local stop = i
      if c == "\r" and data:sub(i + 1, i + 1) == "\n" then stop = i + 1 end
      t[#t + 1] = data:sub(from, keep and stop or i - 1)
      from, i = stop + 1, stop + 1
    else i = i + 1 end
  end
  if from <= #data then t[#t + 1] = data:sub(from) end
  return t
end
local function same(a, b)
  if #a ~= #b then return false, #a .. " and " .. #b end
  for i = 1, #a do if a[i] ~= b[i] then return false, i .. ": " .. a[i] .. " | " .. b[i] end end
  return true
end
-- KB allocated while fn runs.
local function made(fn)
  collectgarbage(); collectgarbage("stop")
  local before = collectgarbage("count")
  fn()
  local kb = collectgarbage("count") - before
  collectgarbage("restart")
  return kb
end

local t = {}
for i = 1, 4000 do t[i] = ("%05d a line of a log, as long as most of them are"):format(i) end
local BIG = table.concat(t, "\n") .. "\n"

print("=== a program that reads a long file ===")
print("\n-- " .. #BIG // 1024 .. " KB --")
do
  local work, got = WORK.of(linesOf, BIG)
  test("io.lines: every line", same(got, t))
  test("...in a fifth of a second", work < 0.2 * SECOND, string.format("%.2f s", work / SECOND))
  local kb = made(function() for _ in open(BIG):lines() do end end)
  test("...without a copy of what is left for each", kb < 4 * #BIG / 1024, string.format("%.0f KB", kb))
  work, got = WORK.of(linesOf, (BIG:gsub("\n", "\r\n")))
  test("a file from Windows: the same lines", same(got, t))
  test("...as quickly", work < 0.2 * SECOND, string.format("%.2f s", work / SECOND))
  local all
  kb = made(function() all = open(BIG):read(#BIG) end)
  test("read(n) of all of it", all == BIG)
  test("...joined once", kb < 4 * #BIG / 1024, string.format("%.0f KB", kb))
  local f = open(BIG)
  test("...and what comes after it is still there",
    f:read(5) == "00001" and f:read(3000) == BIG:sub(6, 3005) and f:read("a") == BIG:sub(3006))
end

print("\n-- ends of lines, cut in any place --")
do
  math.randomseed(11)
  local bad, why = 0, nil
  for _ = 1, 600 do
    local s = {}
    for i = 1, math.random(0, 60) do s[i] = ({ "\r", "\n", "\r\n", "a", "b", " ", "12" })[math.random(7)] end
    s = table.concat(s)
    local step = math.random(1, 9)
    for _, keep in ipairs({ false, true }) do
      local ok, d = same(linesOf(s, keep and "L" or "l", step), reference(s, keep))
      if not ok then bad = bad + 1; why = why or d end
    end
  end
  test("600 random texts, a few bytes at a time, with and without their ends", bad == 0, why)
  local f = open("12 0x1F -3.5e2 x\nnext\n", 3)
  test("numbers, then the rest of the line", f:read("n") == 12 and f:read("n") == 31 and f:read("n") == -350
    and f:read("l") == " x" and f:read("l") == "next" and f:read("l") == nil)
  f = open("ab", 1)
  test("read(0) says whether anything is left", f:read(0) == "" and f:read(5) == "ab" and f:read(0) == nil)
end

print("\n-- text.wrap and text.trim --")
do
  local para = ("some words of a manual page "):rep(200)
  local long = para .. "\n\n" .. para .. "\n" .. para
  local work, got = WORK.of(text.wrap, long, 60)
  test("16 KB wrapped quickly", work < 0.1 * SECOND, string.format("%.2f s", work / SECOND))
  local words, blank, wide = 0, 0, 0
  for _, l in ipairs(got) do
    for _ in l:gmatch("%S+") do words = words + 1 end
    if l == "" then blank = blank + 1 end
    if #l > 60 then wide = wide + 1 end
  end
  test("...every word, one blank line, none too wide", words == 3600 and blank == 1 and wide == 0,
    words .. " " .. blank .. " " .. wide)
  work, got = WORK.of(text.wrap, ("x"):rep(30000), 60)
  test("30 KB with no space in it as well", #got == 1 and #got[1] == 30000 and work < 0.02 * SECOND,
    string.format("%.2f s", work / SECOND))
  local function joined(s, w) return table.concat(text.wrap(s, w), "|") end
  test("short ones as before", joined("a b c d", 3) == "a b|c d" and joined("one\ntwo", 9) == "one|two"
    and joined("one\n\ntwo", 9) == "one||two" and joined("  x  ", 9) == "x" and joined("toolong x", 3) == "toolong|x")
  test("a paragraph of spaces is an empty line", joined("a\n   \nb", 9) == "a||b", joined("a\n   \nb", 9))
  work, got = WORK.of(text.trim, " \t" .. long .. " \n ")
  test("trimmed quickly", got == long:gsub("%s+$", "") and work < 0.01 * SECOND, string.format("%.3f s", work / SECOND))
  test("short ones as before", text.trim("  a b ") == "a b" and text.trim("   ") == "" and text.trim("") == ""
    and text.trim("x") == "x")
end

print()
print(string.format("Results: %d passed, %d failed", passed, failed))
if failed > 0 then print("*** TESTS FAILED ***"); os.exit(1)
else print("All tests passed.") end
