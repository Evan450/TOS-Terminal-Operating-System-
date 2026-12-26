-- ╔══════════════════════════════════════════════════════════════╗
-- ║  Regression Test: the shell's own files are not programs       ║
-- ║                                                                ║
-- ║  The shell looked for programs in /tos/shell as well, where    ║
-- ║  its own modules live. Typing `login` or `init` ran one in the ║
-- ║  sandbox: "attempt to call a nil value (global 'require')". On ║
-- ║  a 1 MB machine short of memory, `tutorial` and `cli`, whose   ║
-- ║  command file would not load, answered with that too, and the  ║
-- ║  real reason was never said. `logout` could not load either.   ║
-- ╚══════════════════════════════════════════════════════════════╝
-- Run: lua usr/lib/tests/test_no_shell_parts_as_programs.lua   (from TOS-Dev)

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
local PART = 'local x = require("computer") return {}'
local b = bench.new({ user = "root", put = {
  ["/tos/shell/login.lua"] = PART, ["/tos/shell/tutorial.lua"] = PART,
  ["/usr/bin/hello.lua"] = 'print("hello from a program")' } })

local s = b.cmd("login")
test("`login` is not a command", has(s, "Unknown command: login"), s)
test("...and `which` agrees", not has(b.cmd("which login"), "/tos/shell"))
s = b.cmd("hello")
test("a program in /usr/bin runs", has(s, "hello from a program"), s)

-- The group will not load: what a machine out of memory does.
package.preload["shell.panels.commands.core"] = function() error("not enough memory", 0) end
b = bench.new({ user = "root", put = { ["/tos/shell/tutorial.lua"] = PART,
  ["/tos/shell/panels/commands/core.lua"] = "-- there, and it will not fit" } })
b.type("tutorial"); b.key("enter")
s = b.screen()
test("`tutorial` with no memory for it gives the reason", has(s, "'tutorial' could not be loaded")
  and has(s, "more memory than is free") and not has(s, "require"), s)
b.type("logout"); b.key("enter")
test("...and `logout` still gets out", b.exited ~= nil, b.screen())
package.preload["shell.panels.commands.core"] = nil

print()
print(string.format("Results: %d passed, %d failed", passed, failed))
if failed > 0 then print("*** TESTS FAILED ***"); os.exit(1) end
print("All tests passed.")
