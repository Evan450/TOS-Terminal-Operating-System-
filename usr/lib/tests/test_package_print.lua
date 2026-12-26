-- ╔══════════════════════════════════════════════════════════════╗
-- ║  Regression Test: a script wrapped as a package command        ║
-- ║                                                                ║
-- ║  MANUAL 13.3 shows how. On a machine, a command that said      ║
-- ║  `print` ran and showed nothing: OpenComputers has no print    ║
-- ║  of its own and nothing took the text. And the manual's        ║
-- ║  sample was called `backup`, which is a built-in: "Installed:  ║
-- ║  backup", and then the built-in's usage, with no word of why.  ║
-- ║                                                                ║
-- ║  Real kernel.pkg, sandbox and shell on the bench.              ║
-- ╚══════════════════════════════════════════════════════════════╝
-- Run: lua usr/lib/tests/test_package_print.lua   (from TOS-Dev)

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
local put = {}
local function sample(name, body)
  local at = "/usr/modules/" .. name .. "/init.lua"
  put["/mnt/d/" .. name .. "/package.lua"] = string.format(
    'return { name = %q, version = "1.0.0", kind = "command", files = { %q },'
    .. ' commands = { %s = %q }, capabilities = { "fs.read" } }', name, at, name, at)
  put["/mnt/d/" .. name .. at] = body
  put["/usr/modules/" .. name .. "/.keep"] = ""     -- the bench disk makes no parents
end
sample("greet", 'return { commands = { greet = function(args, o)'
  .. ' print("printed for", args[1]); o("said through o") end } }')
sample("backup", 'return { commands = { backup = function() print("mine") end } }')
sample("tape", 'return { commands = { tape = function(args, o) o("the package ran") end } }')

-- The suite's own print writes to the test's output, as OC's machine has none.
local real = print
local stray = {}
local b = bench.new({ user = "root", put = put })
local s = b.cmd("pkg install /mnt/d/greet --allow-unverified")
test("the sample installs", has(s, "Installed: greet"), s)
test("...with nothing said about a built-in", not has(s, "built-in"), s)
_G.print = function(...) stray[#stray + 1] = table.concat({ ... }, " ") end
s = b.cmd("greet you")
_G.print = real
test("what it prints is shown", has(s, "printed for") and has(s, "you"), s)
test("...and so is what it says through o", has(s, "said through o"), s)
test("...and none of it went round the shell", #stray == 0, stray[1])
b.cmd("greet you > /root/o.txt")
s = b.cmd("cat /root/o.txt")
test("a redirect takes both", has(s, "printed for") and has(s, "said through o"), s)
test("nothing is left on the shell's process", (b.proc.current and b.proc.current() or {}).printTo == nil)

s = b.cmd("pkg install /mnt/d/backup --allow-unverified")
test("a command with a built-in's name says it will not run",
  has(s, "Installed: backup") and has(s, "runs the built-in"), s)

-- `tape` is a built-in that is only the way to the package: it said the same.
s = b.cmd("pkg install /mnt/d/tape --allow-unverified")
test("the tape package is not said to be hidden by one",
  has(s, "Installed: tape") and not has(s, "built-in"), s)
s = b.cmd("tape")
test("...and typing it runs it", has(s, "the package ran"), s)

-- A path installs that one package. What it needs beside it was named in the
-- same breath as the file count, with no word of what to do.
sample("needy", 'return { commands = { needy = function() end } }')
put["/mnt/d/needy/package.lua"] = put["/mnt/d/needy/package.lua"]:gsub("files =", 'requires = { "greet", { name = "absent", version = ">=2" }, { name = "nice", optional = true } }, files =', 1)
b = bench.new({ user = "root", put = put })
s = b.cmd("pkg install /mnt/d/needy --allow-unverified")
test("a package that needs others says which are not here", has(s, "Installed: needy (1 files)") and has(s, "needs"), s)
test("...and the command that gets them", has(s, "pkg install greet absent") and not has(s, "nice"), s)
b.cmd("pkg install /mnt/d/greet --allow-unverified")
s = b.cmd("pkg info greet")
test("...which is quiet for one that has all it needs", has(s, "enabled"), s)

-- Several places at once: only the first was installed, and nothing said so.
b = bench.new({ user = "root", put = put })
s = b.cmd("pkg install /mnt/d/greet /mnt/d/backup --allow-unverified")
test("two paths install two packages", has(s, "2 installed") and has(s, "0 failed"), s)
s = b.cmd("greet you")
test("...the first", has(s, "said through o"), s)
test("...and the second", has(b.cmd("pkg info backup"), "enabled"))
s = b.cmd("pkg install /mnt/d/greet /mnt/d/nosuch --allow-unverified")
test("one that is not there is named", has(s, "/mnt/d/nosuch") and has(s, "FAILED"), s)

-- `install` and `upgrade` take several names; these did the first in silence.
s = b.cmd("pkg disable greet backup")
test("disable takes several", has(s, "Disabled: greet") and has(s, "Disabled: backup"), s)
b.cmd("pkg enable greet backup")
s = b.cmd("pkg uninstall backup nosuch")
test("so does uninstall, and says which it could not", has(s, "Uninstalled: backup")
  and has(s, "not installed: nosuch"), s)

-- A command whose package is switched off is not unknown.
b.cmd("pkg disable greet")
s = b.cmd("greet you")
test("a switched off package's command says so",
  has(s, "switched off") and has(s, "pkg enable greet") and not has(s, "Unknown command"), s)
put["/mnt/d/wall/package.lua"] = 'return { name = "wall", version = "1.0.0", kind = "service",'
  .. ' files = { "/etc/rc.d/walld.lua", "/usr/modules/wall/init.lua" },'
  .. ' commands = { wall = "/usr/modules/wall/init.lua" },'
  .. ' service = { defaultState = "disabled" }, capabilities = {} }'
put["/mnt/d/wall/etc/rc.d/walld.lua"] = "return {}"
put["/etc/rc.d/.keep"], put["/usr/modules/wall/.keep"] = "", ""
put["/mnt/d/wall/usr/modules/wall/init.lua"] = 'return { commands = { wall = function(a, o) o("up") end } }'
b = bench.new({ user = "root", put = put })
s = b.cmd("pkg install /mnt/d/wall --allow-unverified")
test("the one with a service installs", has(s, "Installed: wall"), s)
s = b.cmd("wall")
test("...and its command names the service to start", has(s, "service start walld"), s)

-- What installing says, one name and several, and a disk made of nothing.
for k, v in pairs({ ["/usr/repo/.keep"] = "", ["/etc/rc.d/.keep"] = "",
    ["/usr/repo/daemon/package.lua"] = 'return { name = "daemon", version = "1.0.0",'
      .. ' kind = "service", files = { "/etc/rc.d/daemon.lua" }, capabilities = {} }',
    ["/usr/repo/daemon/etc/rc.d/daemon.lua"] = "return {}",
    ["/mnt/d/optutil-set.lua"] = "return { packages = { a = {} } }" }) do put[k] = v end
b = bench.new({ user = "root", put = put })
b.cmd("pkg install /mnt/d/greet --allow-unverified")
s = b.cmd("pkg install greet daemon --allow-unverified")
test("several at once: a service still says when it starts",
  has(s, "daemon runs as a service from the next boot"), s)
test("...and what was there already is not counted as installed",
  has(s, "already installed") and has(s, "1 installed, 1 already here, 0 failed"), s)
s = b.cmd("pkg install greet")
test("one that is there says so", has(s, "Already installed: greet") and not has(s, "Installed: \n"), s)
s = b.cmd("pkg make-disk /mnt/d nosuch")
test("a disk of nothing is not \"Built\"", has(s, "nosuch: not installed") and not has(s, "Built"), s)
test("...and the disk's own list is left alone",
  has(b.cmd("cat /mnt/d/optutil-set.lua"), "a = {}"), b.cmd("cat /mnt/d/optutil-set.lua"))

print()
print(string.format("Results: %d passed, %d failed", passed, failed))
if failed > 0 then print("*** TESTS FAILED ***"); os.exit(1) end
print("All tests passed.")
