-- ╔══════════════════════════════════════════════════════════════╗
-- ║  Regression Test: decoding a long string is not a long job      ║
-- ║                                                                ║
-- ║  serialize.decode looked for the end of every string with a     ║
-- ║  pattern. On a string of 500 characters or more OpenComputers   ║
-- ║  runs patterns in a matcher written in Lua, so an inbox of      ║
-- ║  292 KB took 158 million instructions to read, about a third of ║
-- ║  what a machine may compute before it is stopped, and two       ║
-- ║  copies of it at once stopped one (headless, 2026-12-23).       ║
-- ╚══════════════════════════════════════════════════════════════╝
-- Run: lua usr/lib/tests/test_serialize_work.lua   (from TOS-Dev)

local passed, failed = 0, 0
local function test(name, cond, detail)
  if cond then passed = passed + 1; print("  PASS: " .. name)
  else failed = failed + 1; print("  FAIL: " .. name .. (detail ~= nil and ("  [" .. tostring(detail) .. "]") or "")) end
end

package.path = "tos/?.lua;" .. package.path
local s = require("kernel.serialize")
local WORK = dofile("usr/lib/tests/fixture_work.lua")

print("=== serialize.decode: the work it does ===")
print()
print("-- the meter --")
do
  local text, short = ("x"):rep(10000), ("x"):rep(400)
  local function cost(s, plain) return (WORK.of(function() return s:find("[yz]", 1, plain) end)) end
  test("a pattern over a long string is charged", cost(text) >= 10000 * 100, cost(text))
  test("...a plain search is not", cost(text, true) < 10000)
  test("...nor is a pattern over a short one", cost(short) < 10000)
  test("string functions are themselves again", WORK.of(function() end) < 10000 and string.find("ab", "b") == 2)
end

-- The most instructions a character of input may cost. The old decoder took
-- about 540, plus the parsing.
local LIMIT = 40
local function per(name, value, limit)
  local text = s.encode(value)
  local work, back = WORK.of(s.decode, text, { maxBytes = #text })
  test(string.format("%s: %d bytes, %.1f instructions each", name, #text, work / #text), work / #text < (limit or LIMIT))
  return back
end

print("\n-- long strings --")
do
  local mails = {}
  for i = 1, 70 do mails[i] = { id = "m" .. i, subject = "mail " .. i, body = ("mail " .. i .. " "):rep(500), read = true } end
  local back = per("an inbox", mails)
  test("...read back whole", type(back) == "table" and #back == 70 and back[70].body == mails[70].body)
  back = per("one string", { ("x"):rep(200000) })
  test("...read back whole", back and #back[1] == 200000)
end

-- Every search that is thrown away and made again shows in the time, not in
-- the instructions, so these are counted by the characters searched.
print("\n-- what a search finds is kept --")
do
  local real, searched = string.find, 0
  local function count(value)
    local text = s.encode(value)
    searched = 0
    string.find = function(str, p, init, plain)
      local a, b = real(str, p, init, plain)
      searched = searched + (a or #str) - (init or 1) + 1
      return a, b
    end
    local ok, back = pcall(s.decode, text, { maxBytes = #text })
    string.find = real
    return searched / #text, ok and back
  end
  local short = {}
  for i = 1, 5000 do short[i] = "word " .. i end
  local n, back = count(short)
  test(string.format("5000 short strings: each character passed %.1f times", n), n < 4 and #back == 5000)
  n, back = count({ ("\n"):rep(20000) })
  test(string.format("a string of 20000 escapes: %.1f times", n), n < 4 and back[1] == ("\n"):rep(20000))
end

print()
print(string.format("Results: %d passed, %d failed", passed, failed))
if failed > 0 then print("*** TESTS FAILED ***"); os.exit(1)
else print("All tests passed.") end
