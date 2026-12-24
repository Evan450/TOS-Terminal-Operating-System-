-- ╔══════════════════════════════════════════════════════════════╗
-- ║  Regression Test: a profile does something at login            ║
-- ║                                                                ║
-- ║  `profile set cwd`, `set prompt`, `env` and `startup add` were ║
-- ║  saved, shown back and said to need a new login, and nothing   ║
-- ║  ever read them: the kernel put the startup list on the        ║
-- ║  session and no shell looked. Setting or adding also said      ║
-- ║  "Added." when the file could not be written.                  ║
-- ║                                                                ║
-- ║  Logs in with the real launcher and shells (fixture_shell.lua).║
-- ╚══════════════════════════════════════════════════════════════╝
-- Run: lua usr/lib/tests/test_profile_login.lua   (from TOS-Dev)

local passed, failed = 0, 0
local function test(name, cond, detail)
  if cond then passed = passed + 1; print("  PASS: " .. name)
  else
    failed = failed + 1
    print("  FAIL: " .. name .. (detail ~= nil and ("  (" .. tostring(detail) .. ")") or ""))
  end
end
local function has(s, w) return tostring(s):find(w, 1, true) ~= nil end

local here = ((arg and arg[0]) or ""):gsub("[^/\\]*$", "")
local bench = dofile(here .. "fixture_shell.lua")
local HOME = "/home/alice/"

--- Say these at the command line, then log in again with what they saved.
local function relogin(lines, ui, put)
  put = put or {}
  put[HOME .. "work"] = true
  put[HOME .. "work/plan.txt"] = "the plan"
  put[HOME .. "todo.txt"] = "buy bread"
  local a = bench.new({ put = put })
  local said = {}
  for _, l in ipairs(lines) do said[#said + 1] = a.cmd(l) end
  put[HOME .. ".profile.cfg"] = a.disk.data(HOME .. ".profile.cfg")
  return bench.new({ put = put, ui = ui }), table.concat(said, "\n")
end

print("=== at the command line ===")
do
  local b, said = relogin({ "profile set cwd work", 'profile set prompt "$user on tos> "',
    "profile env EDITOR write", "profile startup add cat todo.txt",
    'profile startup add "cat plan.txt"' })
  test("the prompt is yours", has(b.screen(), "alice on tos> "), b.screen())
  test("it starts in your folder", has(b.cmd("pwd"), "/home/alice/work"), b.cmd("pwd"))
  test("your variables are set", has(b.cmd("echo $EDITOR"), "write"))
  test("saving said so", not has(said, "ailed"), said)
end
do
  local b = relogin({ "profile startup add cat todo.txt", 'profile startup add "cat work/plan.txt"' })
  local s = b.screen()
  test("the commands you keep are run", has(s, "buy bread") and has(s, "the plan"), s)
  test("...in order, once", (s:find("buy bread", 1, true) or 0) < (s:find("the plan", 1, true) or 0)
    and not s:find("buy bread.*buy bread"), s)
  b.type("tui"); b.key("enter")
  test("...and not again in the full interface", not has(b.screen(), "the plan"), b.screen())
end

print()
print("=== in the full interface ===")
do
  local b = relogin({ "profile set cwd work", "profile set prompt $user::$cwd%", 
    "profile startup add cat plan.txt", "profile startup add echo $EDITOR",
    "profile env EDITOR write" }, "panels")
  local s = b.screen()
  test("the prompt is yours", has(s, "alice::/home/alice/work%"), s)
  test("the file list starts in your folder", b.S.browser.path == "/home/alice/work", b.S.browser.path)
  test("both commands' output is shown", has(s, "the plan") and has(s, "write"), s)
  test("the pointer still finds the character it is over",
    require("shell.panels.draw").cmdIndexAt(b.S, #"alice::/home/alice/work%" + 1) == 1)
end

print()
print("=== what cannot be kept is refused ===")
do
  local b = bench.new({ put = { [HOME .. "file.txt"] = "x" } })
  test("a folder that is not there", has(b.cmd("profile set cwd nowhere"), "No such directory"))
  test("...is not kept", has(b.cmd("profile show"), "cwd:     (unset)"), b.cmd("profile show"))
  test("a variable name that would be dropped", has(b.cmd("profile env MY-VAR x"), "letters"))
  test("logging out at every login", has(b.cmd("profile startup add logout"), "every time"))
  for _ = 1, 16 do b.cmd("profile startup add echo hi") end
  local out = b.cmd("profile startup add echo seventeen")
  test("a seventeenth command", has(out, "16"), out)
  test("...and the sixteen are still there", has(b.cmd("profile startup"), "16. echo hi"))
end
do
  local b = bench.new({ put = { [HOME .. ".profile.cfg"] = '{cwd="/gone"}' } })
  local s = b.screen()
  test("a folder gone since is said at login", has(s, "/gone"), s)
  test("...and you start at home", has(b.cmd("pwd"), "/home/alice"))
end
do
  local b = bench.new({ room = 9000 })
  b.disk.saysFull = true
  b.disk.put("/fill", ""); b.fs.writeFile("/fill", ("x"):rep(4000))
  while b.fs.appendFile("/fill", ("x"):rep(100)) do end
  local out = b.cmd("profile env C " .. ("x"):rep(150))
  test("a disk with no room is not \"set\"", not has(out, "] set"), out)
  out = b.cmd("profile startup add echo " .. ("x"):rep(150))
  test("...nor \"Added\"", not has(out, "Added"), out)
end

print()
print("=== a name or a folder it cannot keep ===")
do
  local b = bench.new({ user = "alice" })
  for _, line in ipairs({ 'profile set name "Night shift"', "profile set name " .. ("n"):rep(33) }) do
    local said = b.cmd(line)
    test("the name is refused", not tostring(said):find("updated", 1, true)
      and tostring(said):find("name is", 1, true) ~= nil, said)
  end
  b.cmd("profile set name night-shift")
  test("...and one it can keep is kept", tostring(b.cmd("profile")):find("night-shift", 1, true) ~= nil)
  local deep = "/home/alice"
  for _ = 1, 6 do deep = deep .. "/" .. ("d"):rep(50) end
  b.disk.put(deep)
  local said = b.cmd("profile set cwd " .. deep)
  test("a path that is too long is refused", not tostring(said):find("updated", 1, true)
    and tostring(said):find("too long", 1, true) ~= nil, said)
end

print()
print("=== safe mode ===")
do
  local b = bench.new({ put = { [HOME .. "todo.txt"] = "buy bread",
      [HOME .. ".profile.cfg"] = '{startup={"cat todo.txt"}}' },
    before = function() _G._TOS.pkgDispatchDisabled = true end })
  test("a safe boot does not run them, and says so",
    not has(b.screen(), "buy bread") and has(b.screen(), "Safe Mode"), b.screen())
end

print()
print(string.format("Results: %d passed, %d failed", passed, failed))
if failed > 0 then print("*** TESTS FAILED ***"); os.exit(1)
else print("All tests passed."); return true end
