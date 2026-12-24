-- ╔══════════════════════════════════════════════════════════════╗
-- ║  Regression Test: require("shell"), as OpenOS has it            ║
-- ║                                                                ║
-- ║   * getWorkingDirectory() was "/" wherever the program was run, ║
-- ║     and io.open("notes.txt") opened /notes.txt;                 ║
-- ║   * resolve() of a file that is not there yet was nil, and an   ║
-- ║     extension given OpenOS's way ("lua", no dot) found nothing; ║
-- ║   * execute("prog a b") looked for a program called "prog a b", ║
-- ║     and execute("prog", nil, "a") passed the nil on as the      ║
-- ║     first argument;                                             ║
-- ║   * what the program it ran printed was seen by nobody;         ║
-- ║   * the working directory and the aliases were one pair for the ║
-- ║     whole machine: one user's program set them for every other. ║
-- ║                                                                ║
-- ║  Drives the REAL compat.shell_api, compat.io and kernel.sandbox ║
-- ║  over the real kernel.fs.                                       ║
-- ╚══════════════════════════════════════════════════════════════╝
-- Run: lua usr/lib/tests/test_compat_shell.lua   (from TOS-Dev)

local passed, failed = 0, 0
local function eq(name, expected, actual)
  if expected == actual then passed = passed + 1; print("  PASS: " .. name)
  else
    failed = failed + 1
    print("  FAIL: " .. name .. "  (expected " .. tostring(expected)
      .. ", got " .. tostring(actual) .. ")")
  end
end

package.path = "tos/?.lua;tos/?/init.lua;" .. package.path

local files = {
  ["/usr/bin/tool.lua"]   = 'print("tool", select("#", ...), ...)',
  ["/usr/bin/lib"]        = 'return "bare"',
  ["/work/here.lua"]      = 'print("here") return 7',
  ["/work/caps.lua"]      = 'print(component and "component" or "none")',
  ["/work/asks.lua"]      = 'io.write("Sure? ") print("[" .. tostring(io.read()) .. "]")',
  ["/work/where.lua"]     = 'print(require("shell").getWorkingDirectory()) '
    .. 'local f = io.open("child.txt", "w") f:write("x") f:close()',
  ["/work/breaks.lua"]    = 'error("snapped", 0)',
  ["/home/bob/mine.lua"]  = 'print("mine")',
  ["/work/notes.txt"]     = "one\ntwo\n",
}
local dirs = { ["/"] = true, ["/usr"] = true, ["/usr/bin"] = true, ["/work"] = true,
               ["/work/sub"] = true, ["/home"] = true, ["/home/bob"] = true, ["/tmp"] = true }
local handles, nextH = {}, 1
local disk = {
  address = "boot", type = "filesystem",
  exists = function(p) return files[p] ~= nil or dirs[p] == true end,
  isDirectory = function(p) return dirs[p] == true end,
  makeDirectory = function(p) dirs[p] = true return true end,
  list = function() return {} end, size = function(p) return #(files[p] or "") end,
  lastModified = function() return 0 end,
  spaceTotal = function() return 1e6 end, spaceUsed = function() return 0 end,
  isReadOnly = function() return false end, getLabel = function() return "boot" end,
  remove = function(p) files[p] = nil return true end,
  rename = function(a, b) files[b], files[a] = files[a], nil return true end,
  open = function(p, m)
    if m:sub(1, 1) == "r" and not files[p] then return nil, p end
    if m:sub(1, 1) == "w" then files[p] = "" end
    handles[nextH] = { p = p, at = 0 }; nextH = nextH + 1
    return nextH - 1
  end,
  read = function(id, n)
    local h = handles[id]
    local s = files[h.p]:sub(h.at + 1, h.at + n)
    if s == "" then return nil end
    h.at = h.at + #s
    return s
  end,
  write = function(id, d) local h = handles[id] files[h.p] = files[h.p] .. d return true end,
  seek = function(id, _, o) handles[id].at = o return o end,
  close = function() return true end,
}
local signals = {}
package.loaded["computer"] = {
  uptime = function() return 0 end, freeMemory = function() return 1e6 end,
  totalMemory = function() return 2e6 end, address = function() return "pc" end,
  pushSignal = function() end, beep = function() end,
  pullSignal = function() return table.unpack(table.remove(signals, 1) or {}) end,
}
package.loaded["component"] = {
  list = function() return function() end end, proxy = function() return disk end,
  type = function() end, isAvailable = function() return false end,
}
package.loaded["kernel.display"] = {
  getSize = function() return 40, 10 end, set = function() end, fill = function() end,
  clear = function() end, scrollUp = function() end, getGpu = function() end,
  invalidateColors = function() end,
}
package.loaded["kernel.screen"] = { callerSeat = function() end, invalidateAll = function() end }
local me = { user = "me", tier = 1 }
package.loaded["kernel.users"] = { currentSession = function() return me end, TIER = { ADMIN = 2 } }

local kfs = require("kernel.fs")
kfs.init(disk)
_G._TOS = { fs = kfs, securefs = setmetatable(
  { forSession = function() return kfs end }, { __index = kfs }) }

local sandbox = require("kernel.sandbox")
local out, asked = {}, {}
local function program(cwd, caps)
  out, asked = {}, {}
  local env = sandbox.build({
    name = "/work/main.lua", cwd = cwd, session = me,
    caps = caps or { ["fs.read"] = true, ["fs.write"] = true, ["compat.io"] = true },
    stdout = function(l) out[#out + 1] = l end,
    beforeRead = function(partial) asked[#asked + 1] = partial end,
  })
  return env.require("shell"), env
end

print("=== where the program was run ===")
local shell, env = program("/work")
eq("getWorkingDirectory()", "/work", shell.getWorkingDirectory())
eq("io.open takes a relative path from there", "one",
  (function() local f = env.io.open("notes.txt") return f and f:read() end)())
eq("...and io.lines", "one|two", (function()
  local t = {} for l in env.io.lines("notes.txt") do t[#t + 1] = l end return table.concat(t, "|") end)())
do
  local f = env.io.open("new.txt", "w")
  f:write("made") f:close()
  eq("...and what it writes lands there", "made", files["/work/new.txt"])
  eq("...and not in the root", nil, files["/new.txt"])
end
eq("require(\"io\") is the same io", true, env.require("io") == env.io)
eq("an absolute path is as it was", "one", (env.io.open("/work/notes.txt"):read()))
eq("setWorkingDirectory takes a directory", true, (shell.setWorkingDirectory("/work/sub")))
eq("...and moves", "/work/sub", shell.getWorkingDirectory())
eq("...io.open with it", nil, (env.io.open("notes.txt")))
do
  local ok, why = shell.setWorkingDirectory("/work/notes.txt")
  eq("a file is not one", nil, ok)
  eq("...and it says so", "not a directory", why)
  eq("...and stays put", "/work/sub", shell.getWorkingDirectory())
end
do
  local other = program("/tmp")
  eq("another program is where IT was run", "/tmp", other.getWorkingDirectory())
  other.setAlias("t", "/home/bob/mine.lua")
  eq("...and its aliases are its own", nil, shell.getAlias("t"))
end

print("=== resolve ===")
shell, env = program("/work")
eq("a file that is not there yet", "/work/save.dat", shell.resolve("save.dat"))
eq("an absolute one", "/x/y", shell.resolve("/x/z/../y"))
eq("with an extension, from the PATH", "/usr/bin/tool.lua", shell.resolve("tool", "lua"))
eq("...the dot is not needed, and does no harm", "/usr/bin/tool.lua", shell.resolve("tool", ".lua"))
eq("...a file without it is found first", "/usr/bin/lib", shell.resolve("lib", "lua"))
eq("...from the working directory", "/work/here.lua", shell.resolve("here", "lua"))
eq("...from a path", "/work/here.lua", shell.resolve("/work/here", "lua"))
eq("...from a relative path", "/work/here.lua", shell.resolve("sub/../here", "lua"))
do
  local p, why = shell.resolve("nowhere", "lua")
  eq("...nil when there is none", nil, p)
  eq("...with OpenOS's reason", "file not found", why)
end

print("=== execute ===")
eq("a command line", true, (shell.execute("tool a 'b c' \"d\"")))
eq("...its words are the arguments, and its output is seen", "tool\t3\ta\tb c\td", out[1])
shell.execute("tool x", nil, "y", "z")
eq("arguments after OpenOS's environment follow the line's", "tool\t3\tx\ty\tz", out[2])
shell.execute("tool", { a = 1 }, "y")
eq("...an environment is not one of them", "tool\t1\ty", out[3])
shell.execute("tool", "y")
eq("arguments given without one still arrive", "tool\t1\ty", out[4])
do
  local ok, v = shell.execute("here")
  eq("what the program returns comes back", 7, ok and v)
  ok, v = shell.execute("breaks")
  eq("an error is false", false, ok)
  eq("...and the error", "snapped", v)
  ok, v = shell.execute("nothere a b")
  eq("a program that is not there is false", false, ok)
  eq("...and named, without its arguments", "Program not found: nothere", v)
  eq("an empty line does nothing", true, (shell.execute("")))
  for _, line in ipairs({ "tool a | tool", "tool a > /work/o.txt", "tool a; tool b", "tool a && tool" }) do
    ok, v = shell.execute(line)
    eq("refused, not misread: " .. line, false, ok)
  end
  ok, v = shell.execute("tool 'a")
  eq("an open quote is refused", false, ok)
end
eq("a quoted mark is a letter", true, (shell.execute("tool 'a|b'")))
eq("...", "tool\t1\ta|b", out[#out])
shell.setAlias("t", "tool -v")
shell.execute("t a")
eq("an alias stands for its words", "tool\t2\t-v\ta", out[#out])
shell, env = program("/work")
env.io.write("before ")
shell.execute("where")
eq("what the caller had begun to print comes first", "before /work", out[1])
eq("the child is where the caller is", "x", files["/work/child.txt"])
signals = { { "key_down", "kb", 121, 0, "me" }, { "key_down", "kb", 13, 28, "me" } }
shell.execute("asks")
eq("a question the child asks is put before its read", "Sure? ", asked[1])
eq("...and it gets the answer", "[y]", out[#out])
do
  shell = program("/home/bob")
  local ok, why = shell.execute("mine")
  eq("a bare name is still not run out of a home", false, ok)
  eq("...and it says how to", true, tostring(why):find("full path", 1, true) ~= nil)
  eq("...which works", true, (shell.execute("/home/bob/mine.lua")))
end
do
  -- A child never holds more than the program that ran it: it used to get
  -- what the SHELL's process holds.
  package.loaded["kernel.process"] = {
    current = function() return { caps = { component = true, ["fs.read"] = true,
      ["compat.io"] = true } } end,
    inProcess = function() return false end,
  }
  shell = program("/work")
  shell.execute("caps")
  eq("a child does not gain a capability its caller lacks", "none", out[1])
end

print("=== parse ===")
do
  local a, o = shell.parse("-ab", "x", "--key=v", "--empty=", "--flag", "-", 5, "--", "-z")
  eq("arguments, a lone dash among them", "x|-|5|-z", table.concat({ a[1], a[2], tostring(a[3]), a[4] }, "|"))
  eq("a number stays a number", "number", type(a[3]))
  eq("short options", true, o.a and o.b)
  eq("--key=value", "v", o.key)
  eq("--key= is an empty string", "", o.empty)
  eq("--flag", true, o.flag)
  eq("nothing after -- is an option", nil, o.z)
end
do
  local n = 0
  shell.setAlias("q", "tool")
  local ok = pcall(function() for k, v in shell.aliases() do if k == "q" and v == "tool" then n = n + 1 end end end)
  eq("aliases() is what a for loop takes", 1, ok and n or 0)
end

_G._TOS = nil
print(string.format("\nResults: %d passed, %d failed", passed, failed))
if failed > 0 then print("*** TESTS FAILED ***"); os.exit(1) end
print("All tests passed.")
