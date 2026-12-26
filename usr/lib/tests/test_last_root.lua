-- ╔══════════════════════════════════════════════════════════════╗
-- ║  Regression Test: a machine keeps one account that is root     ║
-- ║                                                                ║
-- ║  `usermod root lock` was refused only while root was the last  ║
-- ║  account of ADMIN or above. With one admin on the machine it   ║
-- ║  went through, and that admin can neither unlock root nor make ║
-- ║  another: accounts, `protect` and the REPL were out of reach   ║
-- ║  until /etc/users.dat was deleted, and every account with it.  ║
-- ║                                                                ║
-- ║  And `useradd "a b"` asked for a password twice before saying  ║
-- ║  the name will not do; `useradd john smith` made `john`.       ║
-- ╚══════════════════════════════════════════════════════════════╝
-- Run: lua usr/lib/tests/test_last_root.lua   (from TOS-Dev)

local passed, failed = 0, 0
local function test(name, cond, detail)
  if cond then passed = passed + 1; print("  PASS: " .. name)
  else
    failed = failed + 1
    print("  FAIL: " .. name .. (detail ~= nil and ("  (" .. tostring(detail) .. ")") or ""))
  end
end
local function has(s, w) return s:find(w, 1, true) ~= nil end

local bench = dofile("usr/lib/tests/fixture_shell.lua")
local b = bench.new({ user = "root", put = { ["/home/carol/old.txt"] = "hers" } })
local U = b.users

print("=== the last root ===")
local s = b.cmd("usermod root lock")
test("cannot be locked, with an admin on the machine", has(s, "Refusing to lock the last usable root account"), s)
test("...and still is root", has(b.cmd("whoami"), "(ROOT)"))
s = b.cmd("usermod adam lock")
test("an admin can be, since root is there", has(s, "'adam' locked"), s)
b.cmd("usermod adam unlock")
b.cmd("usermod adam root")
-- From here on the seat is adam's.
b.proc.session = U.sessionFor("adam")
b.proc.token = U.registerSession(b.proc.session)
test("root can be locked once another account is root", U.setLocked("adam", "root", true) == true)
local ok, why = U.setTier("adam", "adam", 2)
test("...which then cannot be demoted", ok == false and has(tostring(why), "last usable root"), why)
ok, why = U.delete("adam", "adam")
test("...nor deleted", ok == false and has(tostring(why), "last usable root"), why)
ok, why = U.setLocked("adam", "adam", true)
test("...nor locked", ok == false and has(tostring(why), "last usable root"), why)
test("...and can let root back in", U.setLocked("adam", "root", false) == true)
test("...after which it can be demoted", U.setTier("root", "adam", 2) == true)

print("=== useradd ===")
b = bench.new({ user = "root", put = { ["/home/carol/old.txt"] = "hers" } })
for line, want in pairs({
  ['useradd "a b"'] = "only contain letters", ["useradd Alice"] = "already exists",
  ["useradd x"] = "2-20 characters", ["useradd john smith"] = "Usage: useradd" }) do
  s = b.cmd(line)
  test(line .. " is answered at once", has(s, want) and not has(b.screen(), "Password for"), s)
  b.key("escape")
end
b.type("useradd carol"); b.key("enter")
b.type("carolpw1"); b.key("enter")
b.type("carolpw1"); b.key("enter")
s = b.screen()
test("a name that had an account before says whose files are there", has(s, "/home/carol was already there"), s)
test("...and the account is made", has(s, "User 'carol' created.") and b.users.exists("carol"), s)
b.type("useradd dora"); b.key("enter")
b.type("dorapw12"); b.key("enter")
b.type("dorapw12"); b.key("enter")
s = b.screen()
test("a new name says nothing of the kind", has(s, "User 'dora' created.") and not has(s, "/home/dora was"), s)

print()
print(string.format("Results: %d passed, %d failed", passed, failed))
if failed > 0 then print("*** TESTS FAILED ***"); os.exit(1) end
print("All tests passed.")
