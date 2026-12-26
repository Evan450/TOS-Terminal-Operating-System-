-- ╔══════════════════════════════════════════════════════════════╗
-- ║  Regression Test: a module that cannot load says why           ║
-- ║                                                                ║
-- ║  On the smallest machine TOS runs on (1024 KB, measured on the ║
-- ║  headless OpenComputers machine), every `pkg` command printed  ║
-- ║  "pkg module unavailable" and nothing else. The reason, thrown ║
-- ║  away by the command, was the boot loader's:                   ║
-- ║    Syntax error in 'kernel.pkg' (/tos/kernel/pkg.lua):         ║
-- ║    not enough memory                                           ║
-- ║  -- itself wrong, since a compile that runs out of memory is   ║
-- ║  not a syntax error. Eight other commands dropped the reason   ║
-- ║  the same way.                                                 ║
-- ║                                                                ║
-- ║  Checks the loader's wording (lifted from init.lua), the       ║
-- ║  shell's one-line reason, and the real `pkg` command when      ║
-- ║  kernel.pkg will not load.                                     ║
-- ╚══════════════════════════════════════════════════════════════╝
-- Run: lua usr/lib/tests/test_module_load_errors.lua   (from TOS-Dev)

local passed, failed = 0, 0
local function test(name, cond, detail)
  if cond then passed = passed + 1; print("  PASS: " .. name)
  else
    failed = failed + 1
    print("  FAIL: " .. name .. (detail ~= nil and ("  (" .. tostring(detail) .. ")") or ""))
  end
end

package.path = "tos/?.lua;tos/?/init.lua;" .. package.path

local function readSrc(path)
  local h = assert(io.open(path, "rb"))
  local s = h:read("*a"); h:close()
  return (s:gsub("\r\n", "\n"))
end

print("=== a module that cannot load says why ===")

-- ── The boot loader's words ───────────────────────────────────────
print("-- the loader (init.lua) --")
do
  local src = readSrc("init.lua")
  local body = src:match("(local function loadErrorText.-end)%s*%-%-%[%[/TEST%-EXTRACT%]%]")
  test("found loadErrorText in init.lua", body ~= nil)
  if body then
    local f = load(body .. "\nreturn loadErrorText", "=loadErrorText", "t", { tostring = tostring })()
    local oom = f("kernel.pkg", "/tos/kernel/pkg.lua", "not enough memory", "compile")
    test("a compile that ran out of memory says so", oom:find("Out of memory loading 'kernel.pkg'", 1, true) ~= nil, oom)
    test("...and is not called a syntax error", not oom:find("Syntax error", 1, true), oom)
    test("...and keeps Lua's words, which the error explainer keys on",
      oom:find("not enough memory", 1, true) ~= nil, oom)
    local syn = f("kernel.x", "/tos/kernel/x.lua", "[string]:3: unexpected symbol", "compile")
    test("a real syntax error is still a syntax error",
      syn == "Syntax error in 'kernel.x' (/tos/kernel/x.lua): [string]:3: unexpected symbol", syn)
    local rd = f("kernel.x", "/tos/kernel/x.lua", "disk unplugged", "read")
    test("a read failure is a read error", rd:find("^Read error in 'kernel.x'") ~= nil, rd)
  end
end

-- ── The shell's one line ──────────────────────────────────────────
print("-- the shell's reason --")
package.loaded["computer"] = {
  uptime = function() return 10 end,
  totalMemory = function() return 1024 * 1024 end,
  freeMemory = function() return 200 * 1024 end,
}
package.loaded["component"] = { list = function() return function() end end, proxy = function() end }
local okH, helpers = pcall(require, "shell.panels.helpers")
test("the shell helpers load", okH, helpers)
if okH then
  test("helpers.loadFailure exists", type(helpers.loadFailure) == "function")
  if type(helpers.loadFailure) == "function" then
    local a = helpers.loadFailure("pkg", "Out of memory loading 'kernel.pkg' (/tos/kernel/pkg.lua): too little free RAM to compile it")
    test("out of memory reads as out of memory", a == "pkg cannot load: not enough free memory on this machine.", a)
    local b = helpers.loadFailure("srm", "Syntax error in 'kernel.srm' (/tos/kernel/srm.lua): x")
    test("anything else keeps its reason", b == "srm module unavailable: Syntax error in 'kernel.srm' (/tos/kernel/srm.lua): x", b)
    --! `srm status` on the minimal system printed the whole search path.
    local c = helpers.loadFailure("srm", "Module not found: kernel.srm\nSearched:\n  /tos/kernel/srm.lua\n  /usr/lib/kernel/srm.lua")
    test("a module that is not there says so in one line", c:find("srm is not on this machine", 1, true) ~= nil
      and c:find("kernel.srm", 1, true) ~= nil and not c:find("\n", 1, true), c)
    test("...and that the minimal system leaves it out", c:find("minimal system", 1, true) ~= nil, c)
    test("no reason at all still makes a sentence",
      helpers.loadFailure("cron", nil) == "cron module unavailable: unknown error")
  end
end

-- ── The real `pkg` command, when kernel.pkg will not load ─────────
print("-- pkg on a machine it does not fit --")
do
  package.loaded["kernel.pkg"] = nil
  package.preload["kernel.pkg"] = function()
    error("Out of memory loading 'kernel.pkg' (/tos/kernel/pkg.lua): too little free RAM to compile it", 0)
  end
  local S = { T = setmetatable({}, { __index = function(_, k) return k end }), F = {} }
  local deps = {
    rp = function(p) return p end,
    rootOnly = function() return true end, adminOnly = function() return true end,
    promptInput = function() return nil end,
    confirm = function() return false end, confirmTyped = function() return false end,
  }
  local C = {}
  local okR, err = pcall(function() assert(loadfile("tos/shell/panels/commands/pkg.lua"))()(C, S, deps) end)
  test("pkg.lua registers", okR and C.pkg ~= nil, err)
  if okR and C.pkg then
    local out = {}
    C.pkg({ "list" }, function(line) out[#out + 1] = tostring(line) end)
    local text = table.concat(out, "\n")
    test("pkg says it does not fit, not just 'unavailable'",
      text:find("pkg cannot load: not enough free memory", 1, true) ~= nil, text)
    test("...and how much memory it needs, against what this machine has",
      text:find("needs 1280 KB of RAM; this machine has 1024 KB", 1, true) ~= nil, text)
  end
  package.preload["kernel.pkg"] = nil
end

-- ── A command whose file the minimal system leaves out ─────────────
print("-- a command file that is not on the disk --")
do
  local gone = "/tos/shell/panels/commands/pkg.lua"
  local S = {
    W = 80, H = 25, T = { fg = 1, error = 3 }, cwd = "/", D = {}, U = {},
    F = { join = function(a, b) return a .. "/" .. b end, exists = function() return false end },
    lastOut = { "Its command group said something else", 3 },
  }
  local shown = {}
  _G._TOS = _G._TOS or {}
  package.loaded["shell.panels.executor"] = nil
  local exec = require("shell.panels.executor").build(S, {
    rp = function(p) return p end, makeProgramEnv = function() return {} end, C = {},
    showOutput = function(wrapped) shown = wrapped end,
  })
  local okRun, rerr = pcall(exec, "pkg list")
  local text = {}
  for _, l in ipairs(shown) do text[#text + 1] = type(l) == "table" and tostring(l[1]) or tostring(l) end
  text = table.concat(text, "\n")
  test("the line runs", okRun, rerr)
  test("it says the file is not on this machine", text:find(gone .. " is not there", 1, true) ~= nil, text)
  test("...and does not advise freeing memory", okRun and not text:find("Free some memory", 1, true), text)
end

print(string.format("\nResults: %d passed, %d failed", passed, failed))
if failed > 0 then print("*** TESTS FAILED ***"); os.exit(1) end
print("All tests passed.")
