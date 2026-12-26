-- ╔══════════════════════════════════════════════════════════════╗
-- ║  Regression Test: a logout gives the command files back        ║
-- ║                                                                ║
-- ║  The shell gives its command files back when memory is short,  ║
-- ║  on a timer of its own. That timer ends with the shell, so a   ║
-- ║  machine left at the login screen, as a server is, kept them   ║
-- ║  for good: 1281 KB used at the first login and 1603 at the     ║
-- ║  second (headless runner, `service`, `net` and `pkg` typed     ║
-- ║  once each), and the second shell could not give back what it  ║
-- ║  had not loaded itself. The real shell, command files, login.  ║
-- ╚══════════════════════════════════════════════════════════════╝
-- Run: lua usr/lib/tests/test_logout_gives_room.lua   (from TOS-Dev)

local passed, failed = 0, 0
local function test(name, cond, detail)
  if cond then passed = passed + 1; print("  PASS: " .. name)
  else
    failed = failed + 1
    print("  FAIL: " .. name .. (detail ~= nil and ("  (" .. tostring(detail) .. ")") or ""))
  end
end

local bench = dofile("usr/lib/tests/fixture_shell.lua")
local function held()
  local t = {}
  for name in pairs(package.loaded) do
    local cat = name:match("^shell%.panels%.commands%.?(.*)$")
    if cat then t[#t + 1] = cat == "" and "(the dispatcher)" or cat end
  end
  table.sort(t)
  return table.concat(t, " ")
end
--- The login screen comes up on a seat.
local function login(b)
  local co = coroutine.create(function()
    require("shell.login").new().run({ display = b.D, event = b.K.getEvent(), users = b.users,
      proc = package.loaded["kernel.process"] })
  end)
  local ok, err = coroutine.resume(co)
  assert(ok, err)
  test("(it is waiting for a name)", coroutine.status(co) == "suspended")
end
local b = bench.new({ user = "root" })
b.users.changePassword("root", "root", "root", "headless1")      -- first boot is done

print("=== the last one out ===")
b.cmd("service list"); b.cmd("trash list")
test("(two files are loaded)", held():find("admin", 1, true) and held():find("core", 1, true), held())
_G._TOS.shellPIDs = { [2] = 9 }
login(b)
test("somebody at another seat keeps them", held():find("admin", 1, true) ~= nil, held())
_G._TOS.shellPIDs = {}
login(b)
test("nobody logged in: all of them go", held() == "(the dispatcher)", held())

print("=== ...and the shell that ended goes with them ===")
do
  local gone = setmetatable({}, { __mode = "v" })
  do
    local S = { T = {}, K = {} }
    local C = require("shell.panels.commands").build(S, {})
    gone.shell, gone.command = S, C.service
    require("shell.panels.helpers").tierRefusal(S, "ls")      -- what `watch` asks
  end
  b.S = nil                                       -- the fixture's own hold
  login(b)
  collectgarbage(); collectgarbage()
  test("nothing keeps hold of its commands", gone.command == nil)
  test("...nor of the shell itself", gone.shell == nil)
end

print("=== a shell gives back what another one loaded ===")
local function shell() return { T = {}, K = {} } end
local commands = require("shell.panels.commands")
local first = commands.build(shell(), {})
local _ = first.service, first.ls
local S = shell()
local second = commands.build(S, {})
_ = second.ls
S.releaseCommands()
test("a file only the other one had loaded goes too", held() == "(the dispatcher)", held())
test("...and the first shell still has its commands", type(first.service) == "function")
_ = second.ls
_ = second.service
S.releaseCommands("core")
test("the one to keep is kept", held() == "(the dispatcher) core", held())

print(string.format("\n  Results: %d passed, %d failed\n", passed, failed))
if failed > 0 then print("*** TESTS FAILED ***"); os.exit(1) end
print("All tests passed.")
