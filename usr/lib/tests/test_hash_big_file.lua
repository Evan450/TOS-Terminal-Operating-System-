-- ╔══════════════════════════════════════════════════════════════════╗
-- ║  Regression Test: hashing a file does not stop the machine         ║
-- ║                                                                    ║
-- ║  A data card given more than 8 KB answers, and then stops the      ║
-- ║  whole computer for a second (OpenComputers' dataCardSoftLimit     ║
-- ║  and dataCardTimeout). crypto.hash gave it every file whole, so    ║
-- ║  `verify` spent 45 of its 67 seconds in that, on every seat, and   ║
-- ║  a machine without a card finished sooner. Anything over the       ║
-- ║  limit is hashed in Lua now, which had to become cheap enough:     ║
-- ║  it is measured here too.                                          ║
-- ╚══════════════════════════════════════════════════════════════════╝
-- Run: lua usr/lib/tests/test_hash_big_file.lua   (from the TOS-Dev root)

local passed, failed = 0, 0
local function test(name, cond, detail)
  if cond then passed = passed + 1; print("  PASS: " .. name)
  else failed = failed + 1; print("  FAIL: " .. name .. (detail ~= nil and ("  [" .. tostring(detail) .. "]") or "")) end
end

package.path = "tos/?.lua;" .. package.path
local WORK = assert(loadfile("usr/lib/tests/fixture_work.lua"))()
local sha256 = require("kernel.sha256")

local clock, calls, broken = 0, 0, false
package.loaded["computer"] = { uptime = function() return clock end, address = function() return "pc" end,
  freeMemory = function() return 1e6 end, totalMemory = function() return 2e6 end,
  energy = function() return 1 end, maxEnergy = function() return 1 end }
package.loaded["kernel.log"] = { warn = function() end, info = function() end, error = function() end, debug = function() end }
-- The card as DataCard.scala has it: a call, a second's pause past the soft
-- limit, an error past the hard one.
local card = {
  sha256 = function(d)
    if broken then error("not enough energy") end
    if #d > 1048576 then error("data size limit exceeded") end
    calls = calls + 1
    if #d > 8192 then clock = clock + 1 end
    return (sha256.hex(d):gsub("..", function(x) return string.char(tonumber(x, 16)) end))
  end,
  crc32 = function() end, deflate = function() end, inflate = function() end,
}
package.loaded["component"] = {
  list = function(k) local done = k ~= "data"; return function() if not done then done = true; return "card" end end end,
  proxy = function() return card end,
  methods = function() local m = {}; for k in pairs(card) do m[k] = true end; return m end,
}
local crypto = require("kernel.crypto")
crypto.init()

print("=== hashing files ===")
print("\n-- with a data card --")
for _, n in ipairs({ 0, 100, 8192, 8193, 30000, 200000 }) do
  local data = ("local x = 1\n"):rep(n // 12 + 1):sub(1, n)
  clock, calls = 0, 0
  local got = crypto.hash(data)
  test(n .. " bytes: the right digest", got == sha256.hex(data))
  test("...and the machine is not stopped", clock == 0, clock .. " s")
  if n <= 8192 then test("...the card does the small ones", calls == 1, calls) end
end
broken = true
test("a card that fails: hashed in Lua", crypto.hash("abc") == sha256.hex("abc"))

print("\n-- in Lua --")
do
  local data = ("x"):rep(200000)
  local work = WORK.of(sha256.hex, data)
  test("a 200 KB file is a quarter of a second at most", work < 25e6, work)
  collectgarbage(); collectgarbage("stop")
  local before = collectgarbage("count")
  sha256.hex(data)
  local made = collectgarbage("count") - before
  collectgarbage("restart")
  test("...and is not copied to be hashed", made < 100, string.format("%.0f KB", made))
end

print()
print(string.format("Results: %d passed, %d failed", passed, failed))
if failed > 0 then print("*** TESTS FAILED ***"); os.exit(1)
else print("All tests passed.") end
