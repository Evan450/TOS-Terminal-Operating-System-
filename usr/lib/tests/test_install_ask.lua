-- ╔══════════════════════════════════════════════════════════════╗
-- ║  Regression Test: Ctrl+C at an installer prompt means stop     ║
-- ║                                                                ║
-- ║  OpenOS's term.read returns FALSE on Ctrl+C and nil on Ctrl+D. ║
-- ║  ask() in install.lua and bootstrap.lua took both for an empty ║
-- ║  line and returned the default, and confirm()'s default is     ║
-- ║  "y". So the universal "get me out" key ACCEPTED every y/n:    ║
-- ║  at "Continue?" the installer replaced /init.lua and copied    ║
-- ║  TOS (audit 2026-11-15 B1, seen on real OpenOS 1.8.9). It      ║
-- ║  also accepted "Remove OpenOS leftovers?", "Boot from the TOS  ║
-- ║  drive?", "Reboot now?" and bootstrap's "Download TOS?".       ║
-- ║                                                                ║
-- ║  Lifts the real answerOf/ask/confirm text and install.lua's    ║
-- ║  bottom-of-file wrapper out of both files and runs them with a ║
-- ║  scripted term.read.                                           ║
-- ╚══════════════════════════════════════════════════════════════╝
-- Run: lua usr/lib/tests/test_install_ask.lua   (from TOS-Dev)

local passed, failed = 0, 0
local function test(name, cond, detail)
  if cond then passed = passed + 1; print("  PASS: " .. name)
  else
    failed = failed + 1
    print("  FAIL: " .. name .. (detail ~= nil and ("  (" .. tostring(detail) .. ")") or ""))
  end
end

local function readSrc(rel)
  for _, p in ipairs({ rel, "TOS-Dev/" .. rel }) do
    local f = io.open(p, "rb")
    if f then local s = f:read("a"); f:close(); return (s:gsub("\r\n", "\n")) end
  end
end
local install, bootstrap = readSrc("install.lua"), readSrc("bootstrap.lua")
if not (install and bootstrap) then
  print("FAIL: could not read install.lua / bootstrap.lua")
  print("Results: 0 passed, 1 failed"); print("*** TESTS FAILED ***"); os.exit(1)
end

-- answerOf .. the end of confirm, as one chunk, run in an env whose
-- term.read gives the scripted answers.
local function lift(src, name)
  local from = src:find("local function answerOf", 1, true)
  local cstart = src:find("local function confirm", from or 1, true)
  local to = cstart and select(2, src:find("\nend\n", cstart, true))
  test(name .. ": answerOf..confirm can be lifted out", from and to)
  if not (from and to) then return nil end
  local reads = {}
  local env = setmetatable({
    color = function() end,
    io = { write = function() end, read = function() return nil end },
    print = function() end,
    term = { read = function()
      local r = table.remove(reads, 1)
      if r == "ERROR" then error("interrupted") end
      return r
    end },
  }, { __index = _G })
  local chunk = assert(load(src:sub(from, to) .. "\nreturn answerOf, ask, confirm, CANCELLED",
    "=" .. name, "t", env))
  local answerOf, ask, confirm, CANCELLED = chunk()
  return { answerOf = answerOf, ask = ask, confirm = confirm, CANCELLED = CANCELLED,
           script = function(...) reads = { ... } end }
end

for _, which in ipairs({ { "install.lua", install }, { "bootstrap.lua", bootstrap } }) do
  local name, src = which[1], which[2]
  print("-- " .. name .. " --")
  local L = lift(src, name)
  if L then
    local a = L.answerOf
    test("an empty line is the default", a(true, "\n", "y") == "y")
    test("a bare empty string is the default", a(true, "", "n") == "n")
    test("a typed answer loses its newline", a(true, "no\n", "y") == "no")
    test("...and a CRLF", a(true, "2\r\n", "1") == "2")
    test("Ctrl+C (false) is not the default", a(true, false, "y") == nil)
    test("Ctrl+D (nil) is not the default", a(true, nil, "y") == nil)
    test("a read that raised is not the default", a(false, "interrupted", "y") == nil)

    L.script(false)
    local okC, res = pcall(L.confirm, "Continue?")
    if name == "install.lua" then
      test("Ctrl+C at a confirm cancels the run (raises CANCELLED)",
        not okC and res == L.CANCELLED, tostring(res))
      test("...which reads as 'Cancelled.'", tostring(L.CANCELLED) == "Cancelled.")
      L.script(nil)
      okC, res = pcall(L.ask, "Hostname", nil, "tos-1")
      test("Ctrl+D at a question with a default cancels too", not okC and res == L.CANCELLED)
      L.script("ERROR")
      okC, res = pcall(L.ask, "Choice", { "1", "2" }, "1")
      test("a term.read that raises cancels too", not okC and res == L.CANCELLED)
    else
      test("Ctrl+C at bootstrap's confirm is a no", okC and res == false, tostring(res))
      L.script(nil)
      test("Ctrl+D at bootstrap's confirm is a no", L.confirm("Download?") == false)
    end
    L.script("\n")
    test("Enter at a confirm takes its default yes", L.confirm("Continue?") == true)
    L.script("\n")
    test("Enter at a confirm whose default is no is a no", L.confirm("Remove?", "n") == false)
    L.script("y\n")
    test("y is yes", L.confirm("Remove?", "n") == true)
    L.script("n\n")
    test("n is no", L.confirm("Continue?") == false)
  end
end

print("-- install.lua: the run stops, and says so --")
-- The wrapper at the bottom of install.lua, around a main that is cancelled,
-- one that returns, and one that fails for real.
local wfrom = install:find("local okMain, whyMain = xpcall(main", 1, true)
local wrapper = wfrom and install:sub(wfrom)
test("install.lua's main flow is run through the cancel wrapper", wrapper ~= nil)
if wrapper then
  local function runWith(mainFn)
    local CANCELLED = setmetatable({}, { __tostring = function() return "Cancelled." end })
    local printed = {}
    local env = setmetatable({ print = function(s) printed[#printed + 1] = tostring(s) end,
      color = function() end }, { __index = _G })
    local chunk = assert(load("local CANCELLED, main = ...\n" .. wrapper, "=wrapper", "t", env))
    local ok, r = pcall(chunk, CANCELLED, function() return mainFn(CANCELLED) end)
    return ok, r, table.concat(printed, "|")
  end
  local ok, r, out = runWith(function(C) error(C, 0) end)
  test("a cancelled run returns 'cancelled' (bootstrap's pcall sees no error)",
    ok and r == "cancelled", tostring(r))
  test("...and prints Cancelled.", out:find("Cancelled.", 1, true) ~= nil, out)
  ok, r = runWith(function() return nil end)
  test("a run that finishes returns normally", ok and r == nil)
  ok, r = runWith(function() error("disk on fire") end)
  test("a real error is still an error", not ok and tostring(r):find("disk on fire", 1, true) ~= nil,
    tostring(r))
end

print("-- the defaults that matter --")
test("Remove OpenOS leftovers defaults to no",
  install:find('confirm("Remove OpenOS leftovers for a clean install?", "n")', 1, true) ~= nil)
test("Verbose boot defaults to no, or to what this TOS is set to",
  install:find('"Verbose boot? (shows debug messages)"),\n    old.verbose == true and "y" or "n")',
    1, true) ~= nil)
test("bootstrap's and install's answerOf agree",
  install:match("local function answerOf.-\nend") == bootstrap:match("local function answerOf.-\nend"))

print()
print(string.format("Results: %d passed, %d failed", passed, failed))
if failed > 0 then print("*** TESTS FAILED ***"); os.exit(1) end
print("All tests passed.")
