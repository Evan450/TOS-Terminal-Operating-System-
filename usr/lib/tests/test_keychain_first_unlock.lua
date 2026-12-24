-- ╔══════════════════════════════════════════════════════════════╗
-- ║  Regression Test: the unlock that MAKES a keychain asks twice ║
-- ║                                                               ║
-- ║  Before there is a keychain, whatever is typed at `keychain   ║
-- ║  unlock` becomes its key, with nothing to check it against.   ║
-- ║  It was asked for once, unseen, and answered "unlocked", so a ║
-- ║  typo locked everything stored next behind the typo. Drives   ║
-- ║  the real command and the real kernel.keychain.               ║
-- ╚══════════════════════════════════════════════════════════════╝
-- Run: lua usr/lib/tests/test_keychain_first_unlock.lua   (from TOS-Dev)

local passed, failed = 0, 0
local function test(name, cond, detail)
  if cond then passed = passed + 1; print("  PASS: " .. name)
  else
    failed = failed + 1
    print("  FAIL: " .. name .. (detail ~= nil and ("  (" .. tostring(detail) .. ")") or ""))
  end
end

package.path = "tos/?.lua;tos/?/init.lua;TOS-Dev/tos/?.lua;TOS-Dev/tos/?/init.lua;" .. package.path
package.loaded["component"] = { list = function() return function() end end, proxy = function() end }
package.loaded["computer"] = { uptime = function() return 0 end,
  freeMemory = function() return 1e6 end, totalMemory = function() return 2e6 end }

local session = { user = "alice", tier = 1, home = "/home/alice" }
local users = { getSession = function() return session end, currentSession = function() return session end }
local files = {}
local secfs = {
  exists = function(p) return files[p] ~= nil end,
  readFile = function(p) return files[p] end,
  writeFile = function(p, d) files[p] = d; return true end,
}
-- Stands in for the AES vault a data card gives: the wrong key is refused.
local vault = {
  isEncrypted = function(s) return s:sub(1, 2) == "V:" end,
  encrypt = function(plain, key) return "V:" .. key .. ":" .. plain, { algo = "aes" } end,
  decrypt = function(blob, key)
    local head = "V:" .. key .. ":"
    if blob:sub(1, #head) ~= head then return nil, "wrong passphrase" end
    return blob:sub(#head + 1)
  end,
}
local km = require("kernel.keychain")
km.init({ securefs = secfs, vault = vault, users = users, serialize = require("kernel.serialize") })
_G._TOS = { securefs = secfs, keychain = km }

local answers, asked
local C = {}
local S = { K = {}, E = {}, P = {}, F = {}, D = {}, U = users, SC = {}, NM = {}, st = "tok",
  T = setmetatable({}, { __index = function() return 0 end }), W = 80, H = 25, cmdHistory = {} }
local no = function() end
assert(loadfile("tos/shell/panels/commands/core.lua") or loadfile("TOS-Dev/tos/shell/panels/commands/core.lua"))()(C, S, {
  rp = function(p) return p end, openViewTab = no, openEditTab = no, refreshBrowser = no,
  canRead = function() return true end, canWrite = function() return true end,
  canAccess = function() return true end, rootOnly = function() return true end,
  adminOnly = function() return true end, makeProgramEnv = no, dialog = no, drawAll = no,
  promptInput = function(msg) asked[#asked + 1] = msg; return table.remove(answers, 1) end,
})
local function run(args, ...)
  answers, asked = { ... }, {}
  local out = {}
  C.keychain(args, function(t) out[#out + 1] = tostring(t) end)
  return table.concat(out, "\n")
end

print("=== The first unlock ===")
local said = run({ "unlock" }, "hunter22", "hunter23")
test("it asks twice, and two different answers open nothing", #asked == 2 and not km.isUnlocked(session), said)
test("...and it says so", said:find("match", 1, true) ~= nil, said)
said = run({ "unlock" }, "hunter22", nil)
test("backing out of the second opens nothing", not km.isUnlocked(session), said)
said = run({ "unlock" }, "hunter22", "hunter22")
test("the same twice opens it", km.isUnlocked(session), said)
test("...and says a keychain is being made", said:lower():find("new", 1, true) ~= nil, said)
test("a slot can be stored", run({ "set", "tape" }, "s3cret"):find("saved", 1, true) ~= nil)

print("=== After that ===")
km.lock(session)
said = run({ "unlock" }, "hunter22")
test("a keychain that exists is asked for once", #asked == 1 and km.isUnlocked(session), said)
test("...and still holds the slot", km.get("tape", session) == "s3cret")
km.lock(session)
said = run({ "unlock" }, "hunter99")
test("the wrong password is refused by the keychain itself", #asked == 1 and not km.isUnlocked(session), said)

print()
print(string.format("Results: %d passed, %d failed", passed, failed))
if failed > 0 then print("*** TESTS FAILED ***"); os.exit(1) end
print("All tests passed.")
