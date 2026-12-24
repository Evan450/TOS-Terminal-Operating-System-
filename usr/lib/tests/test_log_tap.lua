-- ╔══════════════════════════════════════════════════════════════╗
-- ║  Regression Test: log.tap, a subscription to the log           ║
-- ║                                                                ║
-- ║  The ring is a diagnostic: 64 entries, overwritten, and a read  ║
-- ║  of it resets the "entries lost" count the operator is shown.   ║
-- ║  A service that wants every entry as it happens (the logwall    ║
-- ║  add-on) subscribes instead. A subscriber can never cost the    ║
-- ║  kernel its log: an error in one, or one that logs, is           ║
-- ║  contained.                                                      ║
-- ╚══════════════════════════════════════════════════════════════╝
-- Run: lua usr/lib/tests/test_log_tap.lua   (from TOS-Dev)

local passed, failed = 0, 0
local function test(name, cond, detail)
  if cond then passed = passed + 1; print("  PASS: " .. name)
  else
    failed = failed + 1
    print("  FAIL: " .. name .. (detail ~= nil and ("  (" .. tostring(detail) .. ")") or ""))
  end
end

package.path = "tos/?.lua;tos/?/init.lua;" .. package.path
package.loaded["computer"] = { uptime = function() return 7 end,
  totalMemory = function() return 2e6 end, freeMemory = function() return 1e6 end }
local log = require("kernel.log")
log.init({})

print("=== log.tap ===")
test("there is a tap", type(log.tap) == "function" and type(log.untap) == "function")
if type(log.tap) ~= "function" then
  print("Results: " .. passed .. " passed, " .. failed .. " failed"); print("*** TESTS FAILED ***"); os.exit(1)
end

local got = {}
local id = log.tap(function(e) got[#got + 1] = e end)
log.warn("net", "one\ntwo")
test("a subscriber gets the entry as it is written", #got == 1 and got[1].source == "net"
  and got[1].level == log.LEVELS.WARN and got[1].time == 7)
test("...already scrubbed of control characters", got[1] and got[1].msg == "one\\x0atwo", got[1] and got[1].msg)
log.debug("net", "hidden")
test("an entry the log does not keep reaches nobody", #got == 1, #got)

got[1].msg = "edited"
test("the entry is a copy: a subscriber cannot rewrite the log",
  log.recent(1)[1].msg == "one\\x0atwo", log.recent(1)[1].msg)

local bad = log.tap(function() error("boom") end)
local okL = pcall(log.warn, "a", "x")
test("a subscriber that raises does not break logging, nor the others", okL and #got == 2, #got)
log.untap(bad)

local loud
loud = log.tap(function() log.warn("loud", "again") end)
local okR = pcall(log.warn, "a", "y")
test("a subscriber that logs does not loop", okR)
test("...and what it logged is still in the log", log.recent(1)[1].source == "loud", log.recent(1)[1].source)
log.untap(loud)

local inner = "unset"
local adder = log.tap(function() inner = log.tap(function() end) end)
log.warn("a", "w")
test("a subscriber cannot subscribe from inside a call", inner == nil, inner)
log.untap(adder)

local n = #got
test("untap ends the subscription", log.untap(id) == true)
log.warn("a", "z")
test("...and it hears nothing more", #got == n, #got - n)
test("untap of an unknown id says false", log.untap(999) == false)

test("a source only admins may read is known as one", log.adminOnly("auth") == true
  and log.adminOnly("users") == true)
test("...and an ordinary one is not", log.adminOnly("net") == false)

print()
print(string.format("Results: %d passed, %d failed", passed, failed))
if failed > 0 then print("*** TESTS FAILED ***"); os.exit(1) end
print("All tests passed.")
