-- ╔══════════════════════════════════════════════════════════════╗
-- ║  Regression Test: Lua code given on the command line keeps     ║
-- ║  its quotes                                                    ║
-- ║                                                                ║
-- ║  The tokenizer takes " and ' as shell quotes, and `rsh` glued  ║
-- ║  the args back together, so `rsh 1 print("RESULT-"..(1+2))`    ║
-- ║  reached the peer as print(RESULT-..(1+2)) and failed to load. ║
-- ║  `lua <code>` never read its code at all (audit 2026-11-15 C4, ║
-- ║  C5, both seen in Ocelot). The executor now keeps the line as  ║
-- ║  typed after the command word (S.curRest), and                 ║
-- ║  helpers.codeArg takes the code from it.                       ║
-- ╚══════════════════════════════════════════════════════════════╝
-- Run: lua usr/lib/tests/test_code_args.lua   (from TOS-Dev)

local passed, failed = 0, 0
local function test(name, cond, detail)
  if cond then passed = passed + 1; print("  PASS: " .. name)
  else
    failed = failed + 1
    print("  FAIL: " .. name .. (detail ~= nil and ("  (" .. tostring(detail) .. ")") or ""))
  end
end

_G._TOS = _G._TOS or {}
package.path = "tos/?.lua;" .. package.path
package.loaded["computer"] = { uptime = function() return 0 end, freeMemory = function() return 1e6 end }
package.loaded["component"] = { list = function() return function() end end, proxy = function() end }

-- The real helpers, for codeArg; the executor gets a thin stand-in, as in
-- test_live_flag.lua, because the real one pulls in the whole shell.
local realHelpers = require("shell.panels.helpers")
package.loaded["shell.panels.helpers"] = {
  routeOutput = function(n) return n == 0 and "clear" or "inline" end,
  expandBuf = function(_, buf) return buf end,
  canWrite = function() return true end,
  refreshBrowser = function() end,
  expandAlias = function(_, parts)
    if parts[1] == "l" then parts[1] = "lua" end   -- an alias, as `alias l=lua`
    return parts
  end,
  resolveProgram = function() return nil end,
  clearFailure = function() end,
  noteFailure = function() end,
  liveTier = function(St) return St.userTier or 0 end,
  fail = function(_, msg, o) o(msg, "ERR"); return false end,
  codeArg = realHelpers.codeArg,
}
package.loaded["shell.panels.editor"] = { openViewTab = function() end }
package.loaded["kernel.pkg"] = { getCommand = function() return nil end,
                                 getCommandScreen = function() return nil end }

local executorMod = require("shell.panels.executor")
local S = {
  W = 80, H = 25, T = { error = "ERR" }, cwd = "/", userTier = 3,
  F = { join = function(a, b) return a .. "/" .. b end, exists = function() return false end },
  D = {},
}
local got = {}
local C = {}
for _, n in ipairs({ "lua", "rsh", "watch" }) do
  C[n] = function(args) got = { name = n, args = args, rest = S.curRest } end
end
local exec = executorMod.build(S, { rp = function(p) return p end,
  makeProgramEnv = function() return {} end, C = C })
local function run(line) got = {}; exec(line); return got end

print("=== the executor keeps the line as typed ===")
local g = run('rsh 1 print("RESULT-"..(1+2))')
test("rsh's args lose the quotes (the tokenizer's job)", g.args and g.args[2] == "print(RESULT-..(1+2))", g.args and g.args[2])
test("...but S.curRest keeps them", g.rest == '1 print("RESULT-"..(1+2))', g.rest)
test("codeArg gives the peer the code as typed",
  realHelpers.codeArg(S, g.args, 2) == 'print("RESULT-"..(1+2))', realHelpers.codeArg(S, g.args, 2))

g = run("lua print(('hello'):upper())")
test("lua's code keeps its single quotes", realHelpers.codeArg(S, g.args, 1) == "print(('hello'):upper())",
  realHelpers.codeArg(S, g.args, 1))

g = run("lua 'print(1|2)'")
test("one shell-quoted word is how | gets past the shell, and is unquoted",
  g.name == "lua" and realHelpers.codeArg(S, g.args, 1) == "print(1|2)", realHelpers.codeArg(S, g.args, 1))
g = run([[rsh two 'print("hi")']])
test("...for rsh too", realHelpers.codeArg(S, g.args, 2) == 'print("hi")', realHelpers.codeArg(S, g.args, 2))

g = run('lua "a" .. "b"')
test("several words keep their quotes", realHelpers.codeArg(S, g.args, 1) == '"a" .. "b"',
  realHelpers.codeArg(S, g.args, 1))

g = run('l print("x")')
test("an alias drops S.curRest", g.name == "lua" and g.rest == nil, tostring(g.rest))
test("...and codeArg falls back to the args", realHelpers.codeArg(S, g.args, 1) == "print(x)")

g = run("lua print(1) --live")
test("--live (which rewrites the command) drops it too", g.name == "watch" and g.rest == nil, tostring(g.rest))

print("=== codeArg on its own ===")
test("no S.curRest: the args, joined", realHelpers.codeArg({}, { "two", "print(1)" }, 2) == "print(1)")
test("nothing after the peer: the args", realHelpers.codeArg({ curRest = "two" }, { "two" }, 2) == "")

print("=== lua <code> runs the code ===")
-- The real extras.lua (where `lua` lives), with the real helpers back in place.
package.loaded["shell.panels.helpers"] = realHelpers
realHelpers.requireRoomy = function(_, name) return pcall(require, name) end
package.loaded["kernel.log"] = { info = function() end }
local drew = false
local AS = {
  K = {}, E = { push = function() end }, P = {}, F = {}, U = {},
  D = { fill = function() drew = true end, set = function() drew = true end, getGpu = function() return {} end },
  T = { fg = 1, dim = 2, error = 3, warning = 4, highlight = 5, title = 6, bar_fg = 7, bar_bg = 8, bg = 9 },
  tier = 3, W = 80, H = 25, cwd = "/", displayIdx = 1, tabs = {},
}
local AC = {}
require("shell.panels.commands.extras")(AC, AS, {
  rp = function(p) return p end, refreshBrowser = function() end,
  openViewTab = function() end, openEditTab = function() end,
  adminOnly = function() return true end, rootOnly = function() return true end,
  canRead = function() return true end, canWrite = function() return true end,
  canAccess = function() return true end,
  makeProgramEnv = function(spec)
    return setmetatable({ print = function(...)
      local t = {} for i = 1, select("#", ...) do t[i] = tostring((select(i, ...))) end
      spec.stdout(table.concat(t, "\t"))
    end }, { __index = _G })
  end,
  pullSignal = function() error("the REPL opened") end,
})
local function lua(line)
  local args = {}
  for w in line:gmatch("%S+") do args[#args + 1] = w end
  AS.curRest, drew = line, false
  local out = {}
  local ok, err = pcall(AC.lua, args, function(t, c) out[#out + 1] = tostring(t) end)
  return ok, table.concat(out, "|"), err
end
local ok, out, err = lua("2^16")
test("lua 2^16 prints the value", ok and out == tostring(2^16), tostring(out) .. tostring(err))
test("...without opening the REPL", not drew)
ok, out = lua('print(("hello"):upper())')
test('lua print(("hello"):upper()) prints HELLO', ok and out == "HELLO", out)
ok, out = lua("for i=1,3 do print(i) end")
test("lua for i=1,3 do print(i) end prints 1, 2, 3", ok and out == "1|2|3", out)
ok, out = lua("error('boom')")
test("a runtime error is shown, not raised", ok and out:find("boom", 1, true) ~= nil, out)
ok, out = lua("print(")
test("a syntax error is shown", ok and out:find("Error", 1, true) ~= nil, out)

print()
print(string.format("Results: %d passed, %d failed", passed, failed))
if failed > 0 then print("*** TESTS FAILED ***"); os.exit(1)
else print("All tests passed."); return true end
