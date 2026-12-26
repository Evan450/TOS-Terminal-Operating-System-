-- ╔══════════════════════════════════════════════════════════════╗
-- ║  Test: 80-pkg-signing never touches the machine's own trust    ║
-- ║                                                                ║
-- ║  It trusts a key whose secret is printed in the check itself,   ║
-- ║  and switches "signatures required" off and on. Put back at the ║
-- ║  end, that was still what the disk said for as long as the      ║
-- ║  check took, and a machine can stop in the middle of one.       ║
-- ║                                                                ║
-- ║  The real check over the real kernel modules and one disk in    ║
-- ║  memory.                                                        ║
-- ╚══════════════════════════════════════════════════════════════╝
-- Run: lua modules/selftest/test_selftest_trust.lua   (from TOS-Extras)

local passed, failed = 0, 0
local function test(name, want, got)
  if want == got then passed = passed + 1; print("  PASS: " .. name)
  else
    failed = failed + 1
    print("  FAIL: " .. name .. "  (expected " .. tostring(want) .. ", got " .. tostring(got) .. ")")
  end
end

-- Beside TOS-Dev here, inside it on the published dev branch.
for _, p in ipairs({ "../TOS-Dev/tos", "../tos", "TOS-Dev/tos" }) do
  local h = io.open(p .. "/kernel/pkgsign.lua", "rb")
  if h then h:close(); package.path = p .. "/?.lua;" .. package.path; break end
end

local TRUST = "/etc/pkg_trust.cfg"
local files, writes = {}, 0
local fs = {
  exists = function(p) return files[p] ~= nil end,
  readFile = function(p) return files[p] end,
  writeFile = function(p, d) if p == TRUST then writes = writes + 1 end; files[p] = d; return true end,
  remove = function(p) files[p] = nil; return true end,
  makeDirectory = function() return true end,
}
fs.writeFileAtomic = fs.writeFile
_G._TOS = { fs = fs }
_G.computer = { uptime = os.clock, pullSignal = function() end }
local quiet = function() end
package.loaded["kernel.log"] = { info = quiet, warn = quiet, error = quiet, debug = quiet }

local pkgsign = require("kernel.pkgsign")
local ed, serialize = require("kernel.ed25519"), require("kernel.serialize")
local function hex(s) return (s:gsub(".", function(c) return ("%02x"):format(c:byte()) end)) end
local friend = hex(ed.publickey(("\9"):rep(32)))

local MINE = serialize.encode({ requireSignature = true, keys = { friend = friend }, discovered = "off" })
files[TRUST] = MINE
pkgsign.init({ fs = fs, serialize = serialize, log = package.loaded["kernel.log"] })
pkgsign.reloadTrust()

local check
for _, p in ipairs({ "", "modules/selftest/" }) do
  local here = p == "" and ((arg and arg[0]) or ""):gsub("[^/\\]*$", "") or p
  check = check or loadfile(here .. "usr/lib/selftest/80-pkg-signing.lua")
end
check = assert(check, "80-pkg-signing.lua not found")()

local bad, ran = {}, 0
local t = { cfg = {}, note = quiet }
function t.ok(name, cond) ran = ran + 1; if not cond then bad[#bad + 1] = name end; return cond end
function t.eq(name, want, got) return t.ok(name .. " (got " .. tostring(got) .. ")", want == got) end
function t.skip(name, why) bad[#bad + 1] = "skipped " .. name .. ": " .. tostring(why) end

print("=== 80-pkg-signing and the trust store ===")
print()
check(t)
test("the check passes whole", "", table.concat(bad, " | "))
test("...and it did check something", true, ran >= 12)
test("the machine's trust store was never written", 0, writes)
test("...and holds what it held", MINE, files[TRUST])
test("signatures are still required", true, pkgsign.requiresSignature())
test("the key the operator trusts still counts", "friend", pkgsign.labelForKey(friend))
test("the one in the check does not", nil, pkgsign.labelForKey(hex(ed.publickey(("\7"):rep(32)))))
test("a setting changed afterwards reaches the machine's own store", true,
  pkgsign.setRequireSignature(false) and writes == 1)
local left = {}
for p in pairs(files) do if p ~= TRUST then left[#left + 1] = p end end
test("nothing else is left behind", "", table.concat(left, " "))

print()
print(string.format("Results: %d passed, %d failed", passed, failed))
if failed > 0 then print("*** TESTS FAILED ***"); os.exit(1)
else print("All tests passed."); return true end
