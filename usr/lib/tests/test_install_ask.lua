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
  local reads, warned = {}, {}
  local env = setmetatable({
    color = function() end,
    warn = function(s) warned[#warned + 1] = s end,
    t = function(_, english) return english end,
    io = { write = function() end, read = function() return nil end },
    print = function() end,
    term = { read = function()
      local r = table.remove(reads, 1)
      if r == "ERROR" then error("interrupted") end
      return r
    end },
  }, { __index = _G })
  local chunk = assert(load(src:sub(from, to) .. "\nreturn answerOf, ask, confirm, CANCELLED, askNumber",
    "=" .. name, "t", env))
  local answerOf, ask, confirm, CANCELLED, askNumber = chunk()
  return { answerOf = answerOf, askNumber = askNumber, ask = ask, confirm = confirm, CANCELLED = CANCELLED,
           script = function(...) reads, warned = { ... }, {} end,
           left = function() return #reads end, warned = function() return table.concat(warned, "|") end }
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

    --! At "Choice [1/2/3]" anything that was not 2 or 3 was 1, so a `y` meant
    --! for the next question picked Computer, or Standard security.
    local three = { "1", "2", "3" }
    L.script("y\n", "4\n", "2\n")
    test("a choice that is not listed is asked for again", L.ask("Choice", three, "1") == "2")
    test("...both times", L.left() == 0)
    test("...and it says what is listed", L.warned():find("1, 2, 3", 1, true) ~= nil, L.warned())
    L.script("y\n", "\n")
    test("Enter then is still the default", L.ask("Choice", three, "3") == "3")
    L.script(" 3 \n")
    test("a space beside the answer is not another answer", L.ask("Choice", three, "1") == "3")
    L.script("ok\n", "n\n")
    test("neither is a word at a yes or no question", L.confirm("Continue?") == false)
    test("...it asks again", L.left() == 0)
    L.script("YES\n")
    test("yes in full is a yes", L.confirm("Remove?", "n") == true)
    L.script("No\n")
    test("...and no a no", L.confirm("Continue?") == false)
    L.script("y\n", false)
    okC, res = pcall(L.ask, "Choice", three, "1")
    test("Ctrl+C at the second asking still means stop", name == "install.lua" and not okC
      and res == L.CANCELLED or name ~= "install.lua" and okC and res == nil, tostring(res))
    L.script(" tos-7 \n")
    test("a question with no list takes what is typed", L.ask("Hostname", nil, "tos-1") == " tos-7 ")
    if L.askNumber then
      -- `Listen port: 4 2` was the old port, and so was 70000.
      L.script("4 2\n", "70000\n", "0\n", "42.5\n", " 43 \n")
      test("a number that will not do is asked for again", L.askNumber("Listen port", 1, 65535, 42) == 43)
      test("...each time", L.left() == 0)
      test("...and it says what will", L.warned():find("1 - 65535", 1, true) ~= nil, L.warned())
      L.script("\n")
      test("Enter is what it was", L.askNumber("Listen port", 1, 65535, 42) == 42)
      L.script("x\n", false)
      okC, res = pcall(L.askNumber, "Listen port", 1, 65535, 42)
      test("Ctrl+C stops there too", not okC and res == L.CANCELLED, tostring(res))
    elseif name == "install.lua" then test("install.lua has askNumber", false) end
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
