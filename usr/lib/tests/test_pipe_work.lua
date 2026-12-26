-- ╔══════════════════════════════════════════════════════════════════╗
-- ║  Regression Test: long text through a pipe, and at the prompt      ║
-- ║                                                                    ║
-- ║  `wc < notes.txt` took a newline off the end of the file with      ║
-- ║  gsub, which on OpenComputers copies the answer once for every     ║
-- ║  character: over a second for 64 KB, and the machine stopped for   ║
-- ║  200 KB ("too long without yielding"). cat, grep, wc, head and     ║
-- ║  tail each went through their input with patterns, which run in    ║
-- ║  Lua there, and the command line did all of that again to every    ║
-- ║  long line it printed. Measured by fixture_work.lua, typed at a    ║
-- ║  real seat (fixture_shell.lua).                                    ║
-- ╚══════════════════════════════════════════════════════════════════╝
-- Run: lua usr/lib/tests/test_pipe_work.lua   (from the TOS-Dev root)

local passed, failed = 0, 0
local function test(name, cond, detail)
  if cond then passed = passed + 1; print("  PASS: " .. name)
  else failed = failed + 1; print("  FAIL: " .. name .. (detail ~= nil and ("  [" .. tostring(detail) .. "]") or "")) end
end
local function eq(name, want, got) test(name, want == got, "wanted " .. tostring(want) .. ", got " .. tostring(got)) end

local here = ((arg and arg[0]) or ""):gsub("[^/\\]*$", "")
local WORK  = dofile(here .. "fixture_work.lua")
local bench = dofile(here .. "fixture_shell.lua")
local HOME = "/home/alice/"

-- 200 KB of ordinary lines, and one line of 30 KB.
local lines, words = {}, 0
for i = 1, 4000 do
  lines[i] = ("%04d the reactor ran at %d mB of steam and nothing broke"):format(i, i % 977)
  words = words + 12
end
local BIG = table.concat(lines, "\n") .. "\n"
local LONG = ("word "):rep(6000)

local b = bench.new({ put = {
  [HOME .. "big.txt"] = BIG, [HOME .. "long.txt"] = LONG,
  [HOME .. "crlf.txt"] = "one\r\ntwo\r\n", [HOME .. "end.txt"] = "one\ntwo", [HOME .. "blank.txt"] = "a\n\nb\n\n",
} })

-- What a line cost, and what it left on the screen. The fixture counts what
-- the seat's coroutine does in patterns; a second is about 95 million.
local SECOND = 95e6
local function run(line)
  local work, out = WORK.of(b.cmd, line)
  return out, work / SECOND
end
local function quick(name, line, limit)
  local out, secs = run(line)
  test(name .. ": less than " .. limit .. " s", secs < limit, string.format("%.2f s", secs))
  return out
end

print("=== long text ===")
print("\n-- a 200 KB file --")
local out = quick("wc < file", "wc < big.txt", 0.2)
test("...counts it", out:find(" 4000 lines  " .. words .. " words  " .. #BIG .. " bytes", 1, true), out)
out = quick("cat file | wc", "cat big.txt | wc", 0.2)
test("...the same", out:find(" 4000 lines  " .. words .. " words", 1, true), out)
out = quick("grep < file", "grep 3999 < big.txt", 0.2)
eq("...finds the line", lines[3999], out)
out = quick("cat file | grep", "cat big.txt | grep -i REACTOR | tail -n 1", 0.3)
eq("...and tail has the last", lines[4000], out)
out = quick("tail < file", "tail -n 2 < big.txt", 0.2)
eq("...the last two", lines[3999] .. "\n" .. lines[4000], out)
out = quick("head < file", "head -n 1 < big.txt", 0.2)
eq("...the first", lines[1], out)

do
  -- Joined, 200 KB is a second copy of the text and a buffer twice its size:
  -- `cat big.txt | tail` had a 2 MB machine out of memory.
  local biggest, join = 0, table.concat
  table.concat = function(...) local s = join(...); biggest = math.max(biggest, #s); return s end
  local last = run("cat big.txt | tail -n 1")
  run("grep 3999 < big.txt")
  table.concat = join
  test("the text is not joined into one string on the way", last == lines[4000] and biggest < 10000, biggest)
end
out = quick("cat file > file", "cat big.txt > copy.txt", 0.2)
eq("...a true copy", BIG, b.disk.data(HOME .. "copy.txt"))


print("\n-- when memory runs out on the way --")
do
  -- cat stops and says so. In a file or a count that was one more line.
  local comp = package.loaded["computer"]
  local free = comp.freeMemory
  comp.freeMemory = function() return 20 * 1024 end
  out = run("cat end.txt > short.txt")
  test("the note is shown", out:find("memory is low", 1, true) ~= nil, out)
  local got = b.disk.data(HOME .. "short.txt")
  test("...and is not in the file", got == nil or not got:find("stopped", 1, true), got)
  out = run("cat end.txt | wc")
  test("...nor counted", out:find(" 1 lines", 1, true) == nil and out:find("memory is low", 1, true) ~= nil, out)
  comp.freeMemory = free
end

print("\n-- a 30 KB line --")
out = quick("cat, at the command line", "cat long.txt", 0.2)
test("...wrapped between words", out:find("\nword word", 1, true) and not out:find("\nord", 1, true), out)
out = quick("wc file", "wc long.txt", 0.1)
test("...6000 words", out:find("Words: 6000", 1, true), out)
quick("echo of it", "cat long.txt | grep word", 0.2)

print("\n-- the edges are where they were --")
eq("\\r\\n: two lines", " 2 lines  2 words  10 bytes", (run("wc < crlf.txt")))
eq("...shown as two", "one\ntwo", (run("cat crlf.txt")):gsub("%s+\n", "\n"):gsub("%s+$", ""))
eq("no newline at the end: still two", " 2 lines  2 words  7 bytes", (run("wc < end.txt")))
eq("...and the last is there", "two", (run("tail -n 1 < end.txt")))
eq("blank lines count", " 4 lines  2 words  6 bytes", (run("wc < blank.txt")))
eq("...but a pipe has no end of line to tell the last one by", " 3 lines", (run("cat blank.txt | wc")):sub(1, 8))
eq("head of a pipe", "a", (run("cat blank.txt | head -n 1")))
test("a file that is not there", (run("wc < nope.txt")):find("No such file: nope.txt", 1, true) ~= nil)
test("a folder is not a file", (run("wc < /tmp")):find("No such file: /tmp", 1, true) ~= nil)

print("\n-- the helpers --")
local H = require("shell.panels.helpers")
local function listed(s) local t = {}; for l in H.linesOf(s) do t[#t + 1] = "[" .. l .. "]" end; return table.concat(t) end
eq("lines", "[a][][b]", listed("a\n\nb"))
eq("a newline at the end", "[a][]", listed("a\n"))
eq("nothing", "[]", listed(""))
math.randomseed(5)
local bad, wrong = 0, 0
-- As it was: the reference. It counted bytes, and wrapLine counts cells now, so
-- it is given the same text with one byte for each cell. (test_expandbuf_cli.lua)
local function cellwise(text) return (text:gsub("\195\169", "e"):gsub("[\195\169]", "?")) end
local function oldWrap(text, width)
  if #text <= width then return { text } end
  local out2 = {}
  while #text > width do
    local cut, space = width, false
    for i = width, math.max(1, width - 20), -1 do
      if text:sub(i, i) == " " then cut = i - 1; space = true; break end
    end
    out2[#out2 + 1] = text:sub(1, cut)
    text = text:sub(cut + (space and 2 or 1))
  end
  if #text > 0 then out2[#out2 + 1] = text end
  return out2
end
for _ = 1, 400 do
  local t = {}
  for i = 1, math.random(0, 1500) do t[i] = ({ " ", "\t", "\n", "a", "b", "c", "d", "\195", "\169" })[math.random(9)] end
  local s = table.concat(t)
  local n = 0
  for _ in s:gmatch("%S+") do n = n + 1 end
  if H.wordsIn(s) ~= n then bad = bad + 1 end
  local w = math.random(8, 80)
  if table.concat(oldWrap(cellwise(s), w), "|") ~= cellwise(table.concat(H.wrapLine(s, w), "|")) then wrong = wrong + 1 end
end
eq("words, 400 random texts: miscounted", 0, bad)
eq("wrapped, the same 400: different from before", 0, wrong)

print()
print(string.format("Results: %d passed, %d failed", passed, failed))
if failed > 0 then print("*** TESTS FAILED ***"); os.exit(1)
else print("All tests passed.") end
