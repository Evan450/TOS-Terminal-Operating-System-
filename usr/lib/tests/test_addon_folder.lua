-- ╔══════════════════════════════════════════════════════════════╗
-- ║  Regression Test: an add-on stands in the folder you are in    ║
-- ║                                                                ║
-- ║  A package's command was never told which folder the shell is  ║
-- ║  in: for `printer file notes.txt` in /home/adam it stood in /,  ║
-- ║  whatever the prompt said, so every add-on that takes a file   ║
-- ║  refused a name and asked for a full path. Its sandbox is      ║
-- ║  built once and shared by everybody who runs it, so the folder ║
-- ║  cannot be put in there: it is asked of the process.           ║
-- ║                                                                ║
-- ║  Types at a real seat (fixture_shell.lua), with the real       ║
-- ║  package manager, sandbox and scheduler.                       ║
-- ╚══════════════════════════════════════════════════════════════╝
-- Run: lua usr/lib/tests/test_addon_folder.lua   (from TOS-Dev)

local passed, failed = 0, 0
local function test(name, cond, detail)
  if cond then passed = passed + 1; print("  PASS: " .. name)
  else
    failed = failed + 1
    print("  FAIL: " .. name .. (detail ~= nil and ("  (" .. tostring(detail) .. ")") or ""))
  end
end

local here = ((arg and arg[0]) or ""):gsub("[^/\\]*$", "")
local bench = dofile(here .. "fixture_shell.lua")

--- An installed package, as the files `pkg install` leaves.
local function package_(put, name, fields, code)
  local entry = "/usr/modules/" .. name .. "/init.lua"
  put["/var/pkg/installed/" .. name .. "/package.lua"] = string.format(
    'return { name = %q, version = "1.0", kind = "command", files = { %q }, commands = { %s = %q }, %s }',
    name, entry, name, entry, fields)
  put[entry] = code
end

local HOME = "/home/adam/"
local put = { [HOME .. "notes.txt"] = "at home", ["/public/box/notes.txt"] = "in the box", ["/notes.txt"] = "at the top" }
package_(put, "where", 'capabilities = { "fs.read" }', [[
return { commands = { where = function(args, o)
  local file = fs.resolve(args[1] or "notes.txt")
  o(file .. ": " .. tostring(fs.readFile(file)))
end } }]])
package_(put, "ported", 'capabilities = { "fs.read", "fs.write", "compat.io" }', [[
return { commands = { ported = function(args, o)
  local shell = require("shell")
  if args[1] == "cd" then shell.setWorkingDirectory(args[2]) end
  local h = io.open("notes.txt", "r")
  o(shell.getWorkingDirectory() .. " " .. shell.resolve("x") .. " " .. tostring(h and h:read("*a")))
  if h then h:close() end
end } }]])
package_(put, "screenful", 'capabilities = { "fs.read" }, fullscreen = true', [[
return { commands = { screenful = function(args, o)
  o("it is in " .. fs.resolve("."))
end } }]])

local function seat(ui)
  return bench.new({ user = "adam", ui = ui, put = put, before = function(B)
    local pkg = require("kernel.pkg")
    assert(pkg.init({ fs = B.fs, users = require("kernel.users") }))
  end })
end
local b = seat()

print("=== where a package's command is ===")
local out = b.cmd("where")
test("the folder the shell is in", out:find("/home/adam/notes.txt: at home", 1, true) ~= nil, out)
b.cmd("cd /public/box")
out = b.cmd("where")
test("...and after a cd, the new one", out:find("/public/box/notes.txt: in the box", 1, true) ~= nil, out)
out = b.cmd("where ../../home/adam/notes.txt")
test("...and from there", out:find("/home/adam/notes.txt: at home", 1, true) ~= nil, out)
test("a full path is what it was", b.cmd("where /notes.txt"):find("/notes.txt: at the top", 1, true) ~= nil)
test("and so is ~", b.cmd("where ~/notes.txt"):find("/home/adam/notes.txt: at home", 1, true) ~= nil)
out = b.cmd("where | cat")
test("the same inside a pipe", out:find("/public/box/notes.txt: in the box", 1, true) ~= nil, out)
do
  -- It is given a process, which this scheduler only writes down: run it as one.
  local P = package.loaded["kernel.process"]
  local shellProc, said = P.current(), nil
  P.setForeground, P.signal, P.STATE = function() end, function() end, { DEAD = "dead" }
  b.cmd("screenful")
  local its = b.spawned and b.spawned[#b.spawned]
  local own, current = { pid = 101, name = "prog", cwd = "/", env = {} }, P.current
  P.current = function() return own end
  local real = package.loaded["shell.panels.helpers"].expandBuf
  package.loaded["shell.panels.helpers"].expandBuf = function(S, buf) said = buf[1][1]; return real(S, buf) end
  its.fn()
  package.loaded["shell.panels.helpers"].expandBuf, P.current = real, current
  test("a full-screen one, which is a process of its own", said == "it is in /public/box", said)
  test("...and the shell's process is where it was", shellProc.cwd ~= "/public/box", shellProc.cwd)
end

print("=== one that came from OpenOS ===")
b = seat()
b.cmd("cd /public/box")
out = b.cmd("ported")
test("io opens a name from here", out:find("/public/box /public/box/x in the box", 1, true) ~= nil, out)
out = b.cmd("ported cd /home/adam")
test("it can go elsewhere", out:find("/home/adam /home/adam/x at home", 1, true) ~= nil, out)
out = b.cmd("pwd")
test("...without taking the shell along", out:find("/public/box", 1, true) ~= nil, out)
out = b.cmd("ported")
test("...or the next one who runs it", out:find("/public/box /public/box/x", 1, true) ~= nil, out)

print("=== in a live tab ===")
b = seat("panels")
b.cmd("cd /public/box")
out = b.cmd("watch where")
test("watch runs it from here", out:find("/public/box/notes.txt: in the box", 1, true) ~= nil, out)

print("=== outside a shell ===")
do
  -- A service or a scheduled job runs where nobody has a folder.
  local sandbox = require("kernel.sandbox")
  local env = sandbox.build({ caps = { ["fs.read"] = true, ["compat.io"] = true }, liveCwd = true })
  test("a program nobody typed is at the top", env.fs.resolve("a") == "/a", env.fs.resolve("a"))
  env = sandbox.build({ caps = { ["fs.read"] = true }, cwd = "/public" })
  test("one that is told where, there", env.fs.resolve("a") == "/public/a", env.fs.resolve("a"))
end

print()
print(string.format("Results: %d passed, %d failed", passed, failed))
if failed > 0 then print("*** TESTS FAILED ***"); os.exit(1)
else print("All tests passed."); return true end
