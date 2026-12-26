-- ╔══════════════════════════════════════════════════════════════╗
-- ║  Regression Test: a command knows who is asking NOW            ║
-- ║                                                                ║
-- ║  Four command files kept the login session of the moment they  ║
-- ║  were loaded, and sudo runs a command as another session. So   ║
-- ║  `sudo hostname newname` was refused as "requires admin" if    ║
-- ║  any command from that file had been typed before, and an      ║
-- ║  admin whose sudo had loaded the file was refused afterwards,  ║
-- ║  without sudo, for the rest of the login: the session it kept  ║
-- ║  had ended. The same went for net, config, battery and audio.  ║
-- ║  And `useradd` signed for "root" when the session it kept was  ║
-- ║  gone. The real shell, files, accounts and sudo.               ║
-- ╚══════════════════════════════════════════════════════════════╝
-- Run: lua usr/lib/tests/test_sudo_token.lua   (from TOS-Dev)

local passed, failed = 0, 0
local function test(name, cond, detail)
  if cond then passed = passed + 1; print("  PASS: " .. name)
  else
    failed = failed + 1
    print("  FAIL: " .. name .. (detail ~= nil and ("  (" .. tostring(detail) .. ")") or ""))
  end
end

local HERE = (arg and arg[0] or ""):match("^(.*)[/\\][^/\\]+$") or "usr/lib/tests"
local fixture = dofile(HERE .. "/fixture_shell.lua")

local function seat(user)
  local set = { hostname = "box", accountAdmins = true }
  local conf = { set = function(k, v) set[k] = v; return true end, get = function(k) return set[k] end,
    save = function() return true end, deviceType = function() return "computer" end }
  local b = fixture.new({ ui = "cli", user = user, config = conf })
  assert(b.users.setElevation(b.users.sessionFor("root"), "elevpw12", 2))
  function b.sudo(line)
    b.type("sudo " .. line); b.key("enter")
    b.type("elevpw12"); b.key("enter")
    return table.concat(b.rows(3, 24), "\n"):gsub("%s+$", "")
  end
  return b, set
end

print("=== an ordinary user ===")
do
  local b, set = seat("alice")
  b.cmd("hostname")
  b.cmd("clear")
  local said = b.sudo("hostname newname")
  test("sudo hostname works after a plain hostname", set.hostname == "newname", said)
  b.cmd("hostname other")
  test("...and without sudo it is still refused", set.hostname == "newname", set.hostname)
end

print("=== an admin, after a sudo that loaded the file ===")
do
  local b, set = seat("adam")
  b.sudo("hostname one")
  test("(sudo hostname itself)", set.hostname == "one", set.hostname)
  b.cmd("clear")
  local said = b.cmd("hostname two")
  test("hostname without sudo goes on working", set.hostname == "two", said)

  b.sudo("users")          -- loads the account commands under the other session
  b.cmd("clear")
  local by
  local create = b.users.create
  b.users.create = function(actor, ...) by = actor; return create(actor, ...) end
  b.type("useradd carol"); b.key("enter")
  b.type("carolpw12"); b.key("enter")
  b.type("carolpw12"); b.key("enter")
  test("useradd says who made the account", by == "adam", by)
end

print("=== passwd, when the file came in during sudo -s ===")
do
  local b = seat("alice")
  b.sudo("-s")
  b.cmd("whoami")
  b.S.releaseCommands()                                          -- as short memory does
  b.cmd("whoami")
  b.cmd("sudo -k")
  b.cmd("clear")
  b.type("passwd"); b.key("enter")
  local said = b.screen()
  test("it asks for your own password", said:find("Current password for alice", 1, true), said:gsub("\n%s*", "\n"))
end

print(string.format("\n  Results: %d passed, %d failed\n", passed, failed))
if failed > 0 then print("*** TESTS FAILED ***"); os.exit(1) end
print("All tests passed.")
