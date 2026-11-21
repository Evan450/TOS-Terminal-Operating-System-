-- ╔══════════════════════════════════════════════════════════════╗
-- ║  Regression Test: `passwd <user>` changes THAT user's password  ║
-- ║                                                                ║
-- ║  The manual documents `passwd [user]` (other users: admin), but ║
-- ║  C.passwd never read its argument. It prompted "Current         ║
-- ║  password:" with no account named and changed the CALLER's      ║
-- ║  password, so an admin resetting a locked-out user by the book  ║
-- ║  set their own password to the one meant for the user, and      ║
-- ║  `passwd nobody` answered "Password changed." (audit 2026-11-15 ║
-- ║  C3, seen in Ocelot.)                                           ║
-- ╚══════════════════════════════════════════════════════════════╝
-- Run: lua usr/lib/tests/test_passwd_other_user.lua   (from TOS-Dev)

local passed, failed = 0, 0
local function test(name, cond, detail)
  if cond then passed = passed + 1; print("  PASS: " .. name)
  else
    failed = failed + 1
    print("  FAIL: " .. name .. (detail ~= nil and ("  (" .. tostring(detail) .. ")") or ""))
  end
end

package.path = "tos/?.lua;tos/?/init.lua;" .. package.path
package.loaded["computer"] = { uptime = function() return 0 end, freeMemory = function() return 1e6 end }
package.loaded["component"] = { list = function() return function() end end, proxy = function() end }

-- A user module that records what it was asked to do.
local calls, accounts = {}, { root = true, alice = true }
local U = {
  getSession = function() return { user = "root" } end,
  exists = function(n) return accounts[n] == true end,
  changePassword = function(actor, who, old, new)
    calls[#calls + 1] = { actor = actor, who = who, old = old, new = new }
    return true
  end,
}
-- Scripted answers to promptInput, and the prompts it was shown.
local answers, prompts = {}, {}
local function promptInput(label)
  prompts[#prompts + 1] = label
  return table.remove(answers, 1)
end

local S = { T = setmetatable({}, { __index = function(_, k) return k end }),
            F = {}, P = {}, D = {}, K = {}, E = {}, U = U, W = 80, H = 25, userTier = 3 }
local deps = { rp = function(p) return p end, promptInput = promptInput,
               rootOnly = function() return true end, adminOnly = function() return true end }
local C = {}
assert(loadfile("tos/shell/panels/commands/core.lua"))()(C, S, deps)

local function run(args, script)
  calls, prompts, answers, S.lastOut = {}, {}, script, nil
  local out = {}
  C.passwd(args, function(line) out[#out + 1] = tostring(line) end)
  return table.concat(out, "|"), S.lastOut and S.lastOut[1] or ""
end

print("=== passwd <user> ===")

local out, last = run({ "alice" }, { "resetpass1", "resetpass1" })
test("an admin's `passwd alice` changes alice's password", #calls == 1 and calls[1].who == "alice",
  calls[1] and calls[1].who)
test("...as the admin, with no current password", calls[1] and calls[1].actor == "root"
  and calls[1].old == nil)
test("...to the password typed", calls[1] and calls[1].new == "resetpass1")
test("...without asking for a current password", #prompts == 2, table.concat(prompts, " / "))
test("...and every prompt names alice", prompts[1] and prompts[1]:find("alice", 1, true)
  and prompts[2] and prompts[2]:find("alice", 1, true))
test("...and the result names her", last:find("alice", 1, true) ~= nil, last)

out, last = run({}, { "oldpass1", "newpass12", "newpass12" })
test("bare `passwd` changes your own", #calls == 1 and calls[1].who == "root"
  and calls[1].old == "oldpass1" and calls[1].new == "newpass12")
test("...asking for the current password, naming you", prompts[1] and
  prompts[1]:find("Current password for root", 1, true) ~= nil, prompts[1])

out, last = run({ "nobody" }, { "x1234567", "x1234567" })
test("an account that does not exist changes nothing", #calls == 0)
test("...asks for nothing", #prompts == 0)
test("...and says so", out:find("No such user: nobody", 1, true) ~= nil, out)

S.userTier = 1
out, last = run({ "alice" }, { "resetpass1", "resetpass1" })
test("a non-admin's `passwd alice` changes nothing", #calls == 0)
test("...and says only an admin can", out:find("admin", 1, true) ~= nil, out)
out, last = run({ "root" }, { "oldpass1", "newpass12", "newpass12" })
test("a user naming their own account changes their own", #calls == 1 and calls[1].who == "root")
S.userTier = 3

out, last = run({ "alice" }, { "resetpass1", "typo" })
test("a mismatched confirmation changes nothing", #calls == 0 and last:find("match", 1, true) ~= nil)

-- The kernel's refusal (outranks, tier) is shown as it is.
U.changePassword = function() return false, "Cannot change the password of an account that outranks you" end
out, last = run({ "alice" }, { "resetpass1", "resetpass1" })
test("the kernel's refusal is shown", last:find("outranks", 1, true) ~= nil, last)
-- A keychain note from the kernel is passed on.
U.changePassword = function() return true, "'alice' has a keychain; a reset cannot re-key it." end
out, last = run({ "alice" }, { "resetpass1", "resetpass1" })
test("the kernel's keychain note is passed on", last:find("keychain", 1, true) ~= nil, last)

print(string.format("\nResults: %d passed, %d failed", passed, failed))
if failed > 0 then print("*** TESTS FAILED ***"); os.exit(1) end
print("All tests passed.")
