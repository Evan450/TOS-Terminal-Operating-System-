-- ╔══════════════════════════════════════════════════════════════╗
-- ║  Regression Test: `net trust N` only ever raises trust         ║
-- ║                                                                ║
-- ║  The manual page says it raises a peer to KNOWN. On a peer     ║
-- ║  that was already TRUSTED it lowered it to KNOWN and said      ║
-- ║  "Trust updated", so typing the short form again ended the     ║
-- ║  encrypted messages, shares and rsh with that machine. Any     ║
-- ║  third word but a lower-case `full` did the same.              ║
-- ║  Drives the real command on the real trust module.             ║
-- ╚══════════════════════════════════════════════════════════════╝
-- Run: lua usr/lib/tests/test_net_trust_command.lua   (from TOS-Dev)

local passed, failed = 0, 0
local function test(name, cond)
  if cond then passed = passed + 1; print("  PASS: " .. name)
  else failed = failed + 1; print("  FAIL: " .. name) end
end

package.path = "tos/?.lua;" .. package.path
package.loaded["computer"] = { uptime = function() return 0 end, freeMemory = function() return 1e6 end }
package.loaded["component"] = { list = function() return function() end end }

local files = {}
local trust = require("kernel.net.trust")
trust.init({ fs = {
  exists = function(p) return files[p] ~= nil end,
  readFile = function(p) return files[p] end,
  writeFile = function(p, d) files[p] = d; return true end,
  writeFileAtomic = function(p, d) files[p] = d; return true end,
}, crypto = { salt = function(n) return string.rep("A", n) end } })

local X = require("shell.ext")
local PEER = "aaaaaaaa-1111-1111-1111-111111111111"
local NM = {
  isAvailable = function() return true end, getTrust = function() return trust end,
  getPeers = function() return {} end,
}
local function run(...)
  local said = {}
  local ok, err = pcall(X.net, { ... }, {
    o = function(text) said[#said + 1] = tostring(text) end,
    K = { getNet = function() return NM end }, NM = NM, st = "t",
    U = { getSession = function() return { user = "root", tier = 3 } end },
  })
  if not ok then said[#said + 1] = "ERROR " .. tostring(err) end
  return table.concat(said, "\n")
end
local function level() return trust.getLevel(PEER) end

print("=== net trust ===")
print()
local said = run("trust", PEER)
test("net trust N raises an unknown peer to KNOWN (" .. said .. ")", level() == 1)
run("trust", PEER, "full")
test("...and `full` raises it to TRUSTED", level() == 2)

said = run("trust", PEER)
test("net trust N again leaves it TRUSTED", level() == 2)
test("...and says so (" .. said .. ")",
  said:find("already", 1, true) ~= nil and said:find("Trust updated", 1, true) == nil)
test("...and how to lower it", said:find("net revoke", 1, true) ~= nil)

run("revoke", PEER)
test("revoke lowers it", level() == 0)
run("trust", PEER)
test("...and then net trust N is KNOWN", level() == 1)
run("trust", PEER, "FULL")
test("FULL is full", level() == 2)

run("revoke", PEER)
said = run("trust", PEER, "ful")
test("a word it does not know changes nothing (" .. said .. ")", level() == 0)
test("...and shows how it is written", said:find("full", 1, true) ~= nil)

run("block", PEER)
run("trust", PEER)
test("a blocked peer can still be raised", level() == 1)

print()
print(string.format("Results: %d passed, %d failed", passed, failed))
if failed > 0 then print("*** TESTS FAILED ***"); os.exit(1) end
print("All tests passed.")
