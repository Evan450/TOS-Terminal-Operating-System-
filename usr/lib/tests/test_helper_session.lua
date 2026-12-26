-- ╔══════════════════════════════════════════════════════════════╗
-- ║  Test: HELPER in a real shell                                  ║
-- ║                                                                ║
-- ║  The add-on lives in TOS-Extras/modules/helper and is told of  ║
-- ║  each line by the shell (executor.lua, S.habit). Its learning  ║
-- ║  has a test of its own there. This one sits down at a seat:    ║
-- ║  switches it on, works, asks, picks, refuses, forgets; at the  ║
-- ║  command line and in the tab.                                  ║
-- ╚══════════════════════════════════════════════════════════════╝
-- Run: lua usr/lib/tests/test_helper_session.lua   (from the TOS-Dev root)

local passed, failed = 0, 0
local function test(name, cond, detail)
  if cond then passed = passed + 1; print("  PASS: " .. name)
  else
    failed = failed + 1
    print("  FAIL: " .. name .. (detail ~= nil and ("  (" .. tostring(detail) .. ")") or ""))
  end
end

local here = ((arg and arg[0]) or ""):gsub("[^/\\]*$", "")
local bench = assert(loadfile(here .. "fixture_shell.lua") or loadfile("usr/lib/tests/fixture_shell.lua"))()

local EXTRAS
for _, p in ipairs({ "../TOS-Extras/", "TOS-Extras/", here .. "../../../../TOS-Extras/",
                     here .. "../../../TOS-Extras/" }) do
  local h = io.open(p .. "modules/helper/usr/lib/helper.lua", "rb")
  if h then h:close(); EXTRAS = p; break end
end
if not EXTRAS then
  print("  SKIP: TOS-Extras is not beside TOS-Dev")
  print("Results: 0 passed, 0 failed"); print("All tests passed."); os.exit(0)
end
package.path = EXTRAS .. "modules/helper/usr/lib/?.lua;" .. package.path

local REAL = 1798000000                  -- some afternoon; the bench adds its clock
local function machine(opts)
  for name in pairs(package.loaded) do if name:find("^helper") then package.loaded[name] = nil end end
  local before = opts.before
  opts.before = function(B)
    if before then before(B) end
    B.fs.hostTime = function() return REAL + math.floor(B.glass.clock) + (B.later or 0) end
    B.disk.put("/usr/lib/helper.lua", "installed")
    B.disk.put("/home/alice/src/gate.txt", "one\n")
    B.disk.put("/home/alice/my notes.txt", "two\n")
  end
  return bench.new(opts)
end
local function log(b) return b.disk.data("/home/alice/.helper.log") or "" end
local function lines(b) local n = 0; for _ in log(b):gmatch("\n") do n = n + 1 end return n end
local function remembers(b, line) return log(b):find("\t" .. line .. "\n", 1, true) ~= nil end

print("=== HELPER in a real shell ===")

print("\n-- off until it is asked for --")
local b = machine({ ui = "cli" })
do
  b.cmd("pwd")
  test("nothing is written before it is switched on", b.disk.data("/home/alice/.helper.log") == nil)
  test("and nothing of it is loaded", package.loaded["helper"] == nil)
  local out = b.cmd("helper")
  test("`helper` says what it keeps and how to switch it on",
       out:find(".helper.log", 1, true) and out:find("helper on", 1, true), out)
  out = b.cmd("helper on")
  test("`helper on`", out:find("HELPER is on", 1, true) and log(b) == "", out)
  out = b.cmd("helper")
  test("with nothing remembered it says so", out:find("Nothing yet", 1, true), out)
end

print("\n-- what is remembered --")
do
  b.cmd("whoami")
  test("a line that ran", remembers(b, "whoami"), log(b))
  test("the first of a session is marked", log(b):find("^%d+ %d+ f "), log(b))
  b.cmd("cat src/gate.txt")
  test("one that names a file here is kept with its folder",
       remembers(b, "cd ~ && cat src/gate.txt"), log(b))
  b.cmd("cd src"); test("a cd as the place it led to", remembers(b, "cd ~/src"), log(b))
  b.cmd("cat gate.txt")
  test("and the same in another folder", remembers(b, "cd ~/src && cat gate.txt"), log(b))
  local n = lines(b)
  b.cmd("nosuchcommand"); b.cmd("cat nothing.txt")
  test("what failed is not", lines(b) == n, log(b))
  b.cmd("touch a.txt"); b.cmd("rm a.txt"); b.cmd("echo gone && rm x")
  test("nor what deletes", not log(b):find("rm ", 1, true), log(b))
  b.cmd("echo my password is hunter2"); b.cmd("vault encrypt gate.txt g.v hunter2")
  test("nor what could hold a password", not log(b):find("hunter2", 1, true), log(b))
  test("nor HELPER's own", not log(b):find("\thelper", 1, true), log(b))
  test("another person cannot read it",
       not b.securefs.readFile("/home/alice/.helper.log", b.users.sessionFor("bob")))
end

print("\n-- asking, picking --")
do
  for _ = 1, 4 do b.cmd("cd ~"); b.cmd("whoami"); b.cmd("cd ~/src"); b.cmd("cat gate.txt"); b.cmd("uptime") end
  b.cmd("cd ~/src")
  local out = b.cmd("helper")
  local first = out:match("\n? 1  (.-)  ") or out
  test("the line that always follows comes first, typed as it is here", first:find("^cat gate.txt"), out)
  test("with its reason", out:find("after cd ~/src", 1, true) or out:find("in this folder", 1, true), out)
  test("nor the way to the folder we are in", not out:find("  cd ~/src  ", 1, true), out)
  test("no line twice", select(2, out:gsub("  whoami ", "")) <= 1, out)
  out = b.cmd("helper 1")
  test("`helper 1` runs it and says what it ran", out:find("> cat gate.txt", 1, true) and out:find("one", 1, true), out)
  test("remembered as picked", log(b):match("([^\n]*)\n$"):find("^%d+ %d+ p "), log(b):match("([^\n]*)\n$"))
  test("and something was learned", (b.disk.data("/home/alice/.helper.cfg") or ""):find("weights", 1, true))
  out = b.cmd("helper why 1")
  test("`helper why 1` adds it up", out:find("[%+%-]%d%.%d"), out)

  b.cmd("cd ~")
  b.cmd("helper")
  out = b.cmd("helper never uptime")
  test("`helper never`", out:find("Never again: uptime", 1, true), out)
  out = b.cmd("helper")
  test("and it is not there", not out:find("uptime", 1, true), out)
  out = b.cmd("helper again")
  test("`helper again` lists what is held back", out:find("uptime", 1, true), out)
  b.cmd("helper again uptime")
  test("and undoes it", b.cmd("helper"):find("uptime", 1, true))
  out = b.cmd("helper no 1")
  test("`helper no 1`", out:find("Not now", 1, true) and log(b):match("([^\n]*)\n$"):find("^%d+ %d+ n "), out)
  out = b.cmd("helper add 1")
  test("`helper add 1` makes a tile", out:find("is on the Desktop", 1, true)
       and b.disk.data("/home/alice/.desktop.cfg"):find("run", 1, true), out)
  out = b.cmd("helper 9")
  test("a number that is not there says so", out:find("no line 9", 1, true), out)
  b.cmd("cat my_nots.txt")
  out = b.cmd("helper")
  test("after a failure it offers the way on", out:find("^ 1  why"), out)
  out = b.cmd("helper 1")
  test("and `why` still knows what failed", out:find("my_nots", 1, true) or out:find("cat", 1, true), out)
end

print("\n-- a shortcut --")
do
  b.cmd("desktop add Clock date")
  b.cmd("desktop open Clock")
  test("opening one is remembered as the line it runs", log(b):find("\tdate\n$") and not log(b):find("desktop", 1, true),
       log(b):match("([^\n]*)\n$"))
end

print("\n-- the file --")
do
  b.disk.put("/home/alice/.helper.cfg", 'return { weights = { clock = 1e9, often = "x" }, never = 7, upto = {} }')
  local out = b.cmd("helper")
  test("a damaged settings file is no trouble", out:find(" 1  ", 1, true), out)
  b.disk.put("/home/alice/.helper.log", log(b) .. "junk\n" .. ("x"):rep(9000) .. "\n")
  out = b.cmd("helper")
  test("nor a damaged log", out:find(" 1  ", 1, true), out)
  local keep = log(b):match("[^\n]*\tcd ~/src\n")
  b.disk.put("/home/alice/.helper.log", keep:rep(math.floor(24 * 1024 / #keep)))
  local before = #log(b)
  b.cmd("whoami"); b.cmd("whoami"); b.cmd("whoami")
  test("a full log loses its oldest quarter", #log(b) < before * 0.8 and remembers(b, "whoami"), #log(b))
  test("and leaves nothing beside it", not b.disk.exists("/home/alice/.helper.log.tos-tmp"))
  out = b.cmd("helper forget whoami")
  test("`helper forget LINE`", out:find("Forgotten: whoami", 1, true) and not remembers(b, "whoami"), out)
  b.cmd("helper off")
  local n = lines(b)
  test("`helper off` keeps what it knows, elsewhere", n == 0 and b.disk.exists("/home/alice/.helper.off"))
  b.cmd("pwd")
  test("and stops remembering", b.disk.data("/home/alice/.helper.log") == nil)
  b.cmd("helper on")
  test("`helper on` goes on from there", lines(b) > 0)
end

-- A machine of its own: the lines above and below are counted.
local first = b
b = machine({ ui = "cli" })
b.cmd("helper on"); b.cmd("whoami")

print("\n-- what else is not --")
do
  local n = lines(b)
  b.cmd("alias ta tape-auth"); b.cmd("alias hide vault"); b.cmd('alias zap "rm"')
  b.cmd("export CODE=swordfish"); b.cmd("set code swordfish"); b.cmd("env CODE=swordfish")
  b.cmd("echo https://alice:swordfish@example.net/x")
  test("a line that sets something is not remembered", lines(b) == n, log(b))
  b.cmd("hide view x.v swordfish")
  test("nor what follows an alias of vault", not log(b):find("swordfish", 1, true), log(b))
  -- Neither package is here to run: what counts is that the line is turned down.
  local worth = package.loaded["helper"].worth
  test("an alias of a command that takes a passphrase", not worth(b.S, "ta log add swordfish hello")
       and not worth(b.S, "hide view x.v swordfish") and not worth(b.S, "date && ta log list swordfish"))
  b.cmd("touch b.txt"); n = lines(b); b.cmd("zap b.txt")
  test("an alias of one that deletes", lines(b) == n and not b.disk.exists("/home/alice/b.txt"), log(b))
  test("nor what stops something", not worth(b.S, "service stop mail") and not worth(b.S, "rbmk scram")
       and worth(b.S, "service list"))
  b.cmd("cat < nofile"); b.cmd("whoami &&"); b.cmd("echo x > src")
  test("nor a line the shell turned down, or that could not write", lines(b) == n, log(b))
  b.cmd("cat 'my notes.txt'")
  test("a name in single quotes is a name", remembers(b, "cd ~ && cat 'my notes.txt'"), log(b))
  b.cmd("cd src"); b.cmd("date >when.txt")
  test("and so is one behind a > with no space", remembers(b, "cd ~/src && date >when.txt"), log(b))
  b.cmd("rm when.txt"); b.cmd("cd ~")
  b.cmd("unalias ta"); b.cmd("unalias hide"); b.cmd("unalias zap")
end

print("\n-- the line that is meant --")
do
  b.cmd("cd ~/src"); b.cmd("cat gate.txt"); b.cmd("cat gate.txt")
  local out = b.cmd("helper")
  local n = out:match("(%d)  cat gate.txt")
  test("the list is made in ~/src", n, out)
  b.cmd("cd ~")
  out = b.cmd("helper " .. n)
  test("and its line, run from another folder, still goes there", out:find("> cd ~/src && cat gate.txt", 1, true)
       and out:find("one", 1, true), out)
  b.disk.put("/home/alice/gate.txt", "another\n")
  b.cmd("cd ~")
  n = b.cmd("helper"):match("(%d)  cd ~/src && cat gate.txt") or "1"
  b.cmd("helper " .. n)
  test("a file of that name here does not make it another line",
       log(b):match("([^\n]*)\n$"):find("p [^\t]*\t/home/alice\tcd ~/src && cat gate.txt$"), log(b):match("([^\n]*)\n$"))
  b.disk.remove("/home/alice/gate.txt")
  b.cmd("cd ~/src")
  out = b.cmd("helper never cat gate.txt")
  test("`helper never` takes the line as the list shows it", out:find("Never again: cd ~/src && cat gate.txt", 1, true)
       and not b.cmd("helper"):find("cat gate.txt", 1, true), out)
  b.cmd("helper again 1"); b.cmd("cd ~")
  out = b.cmd("helper never cat gate.txt")
  test("from another folder too", out:find("Never again: cd ~/src && cat gate.txt", 1, true), out)
  b.cmd("cd ~/src")
  out = b.cmd("helper never echo not yet")
  test("and one it has not seen", out:find("Never again: echo not yet", 1, true), out)
  out = b.cmd("helper again")
  n = out:match("(%d)  cd ~/src && cat gate.txt")
  test("what is held back has numbers", n, out)
  out = b.cmd("helper again " .. (n or 1))
  test("by which it is offered again", out:find("It may come up again: cd ~/src && cat gate.txt", 1, true)
       and b.cmd("helper"):find("cat gate.txt", 1, true), out)
  out = b.cmd("helper again tetris")
  test("a line that is not held back is not said to be", out:find("not held back", 1, true), out)
  out = b.cmd("helper forget cat nosuch.txt")
  test("nor one forgotten that was not known", out:find("does not know", 1, true), out)

  b.cmd("cat gone.txt"); b.cmd("helper")
  for _, c in ipairs({ "helper never 1", "helper no 1", "helper forget 1" }) do
    out = b.cmd(c)
    test("`" .. c .. "` on `why` says that it goes by itself", out:find("goes by itself", 1, true), out)
  end
  b.cmd("cd ~")
end

print("\n-- in a chain, a pipe --")
do
  b.cmd("whoami"); b.cmd("cat src/gate.txt")
  local n = b.cmd("helper"):match("(%d)  cat src/gate.txt") or b.cmd("helper"):match("(%d)  whoami")
  local out = b.cmd("helper " .. n .. " && echo after")
  test("`helper N && ...`: the line, then the rest", out:find("%w+[^\n]*\nafter"), out)
  b.cmd("helper")
  out = b.cmd("helper " .. n .. " | grep nothing-has-this")
  test("`helper N | ...`: the pipe gets what it prints", out == "", out)
end

print("\n-- the same person at another screen --")
do
  -- What `helper off` does there.
  b.disk.rename("/home/alice/.helper.log", "/home/alice/.helper.off")
  b.cmd("whoami"); b.cmd("date")
  test("switched off there, it is off here", b.disk.data("/home/alice/.helper.log") == nil and b.S.habit == nil)
  local kept = b.disk.data("/home/alice/.helper.off")
  -- Two copies, as one written before this was so leaves them.
  b.disk.put("/home/alice/.helper.log", kept .. kept:match("[^\n]*\n"))
  b.cmd("helper on"); b.cmd("helper off")
  test("off is off, whatever lies there", not b.disk.exists("/home/alice/.helper.log")
       and #b.disk.data("/home/alice/.helper.off") > #kept)
  b.cmd("helper on"); b.later = (b.later or 0) + 600
  for _ = 1, 3 do b.cmd("whoami"); b.cmd("uptime") end
  -- It rests while it learns, and the other seat has its turn.
  local P, once = package.loaded["kernel.process"], true
  local was = P.yieldCooperative
  P.yieldCooperative = function()
    if not once then return end
    once = false
    local book = require("helper.book")
    book.never(b.S, "uptime", true)
  end
  b.cmd("helper")
  P.yieldCooperative = was
  test("what is said there while it learns here is kept", not once
       and b.cmd("helper again"):find("uptime", 1, true), b.cmd("helper again"))
  b.cmd("helper again 1")
end

b = first

print("\n-- in the full interface --")
do
  local disk = b.disk
  local p = machine({ ui = "panels", disk = disk })
  test("a person who has it on has it on at the next login", p.S.habit ~= nil)
  local had = lines(p)
  p.S.execLines({ "date", "whoami" })
  test("a profile's startup commands are nobody's typing", lines(p) == had and p.S.habit ~= nil)
  for _ = 1, 4 do p.cmd("cd /home/alice/src"); p.cmd("cat gate.txt"); p.cmd("date") end
  test("one session has one first line", select(2, log(p):gsub("\n%d+ %d+ f ", "")) == 1, log(p))
  p.cmd("cli"); p.cmd("whoami"); p.cmd("tui"); p.cmd("whoami")
  test("and `cli` is not another", select(2, log(p):gsub("\n%d+ %d+ f ", "")) == 1, log(p))
  p.S.activeTab = 1
  local scr = p.cmd("helper")
  test("`helper` opens its tab", p.S.tabs[p.S.activeTab].type == "helper" and scr:find("For now:", 1, true), scr)
  test("the last line says how to close it, all of it", scr:find("1-9 Run", 1, true)
    and scr:match("([^\n]*)$"):find("^Q Close", 1, true), scr)
  local rows = p.S.tabs[p.S.activeTab].rows
  test("with lines on it", #rows >= 2 and scr:find("1  " .. rows[1].show, 1, true), scr)
  p.type("pass")
  scr = p.screen()
  test("typing looks for commands too", scr:find("passwd", 1, true), scr)
  for _ = 1, 4 do p.key("back") end
  test("and back", p.S.tabs[p.S.activeTab].rows[1].show == rows[1].show)
  p.key("del"); test("Del asks", p.screen():find("never again", 1, true), p.screen())
  p.key(nil, ("a"):byte())
  test("A: never", not p.screen():find("  " .. rows[1].show .. "  ", 1, true), p.screen())
  local want
  for i, r in ipairs(p.S.tabs[p.S.activeTab].rows) do if r.show:find("date", 1, true) then want = i end end
  test("`date` is still there", want, p.screen())
  p.key("f7")
  test("F7 makes a tile of it", (p.disk.data("/home/alice/.desktop.cfg") or ""):find("run", 1, true)
       and p.screen():find("is on the Desktop", 1, true), p.screen())
  p.key("tab")
  test("Tab takes a line to the prompt", p.S.tabs[p.S.activeTab].type == "shell" and #p.S.cmdline > 0, p.S.cmdline)
  p.S.cmdline = ""; p.S.cmdCursor = 1
  p.cmd("helper")
  local n = lines(p)
  p.key(nil, 48 + (want or 1))
  test("a digit runs it and the tab is gone", p.S.tabs[p.S.activeTab].type == "shell" and lines(p) == n + 1
       and #p.S.tabs == 1, log(p):match("([^\n]*)\n$"))
  for _, c in utf8.codes("echo Привет") do p.key(nil, c) end
  p.key("enter"); p.cmd("helper")
  for _, c in utf8.codes("Приж") do p.key(nil, c) end
  test("a letter that is not English is a letter", p.screen():find("Type what it is: Приж_", 1, true), p.screen())
  p.key("back")
  test("Backspace takes one away, and a line is found by the rest", p.screen():find("what it is: При_", 1, true)
       and p.S.tabs[p.S.activeTab].rows[1].show == "echo Привет", p.screen())
end

do
  local p = machine({ ui = "panels", disk = b.disk })
  for _, l in ipairs({ "echo a", "echo b", "echo c", "echo d", "echo e", "echo f", "echo g", "echo h", "echo i",
                       "cat gone.txt" }) do p.cmd(l) end
  p.cmd("helper")
  local rows = p.S.tabs[p.S.activeTab].rows
  test("nine lines at most, `why` among them: there are nine digits", #rows == 9 and rows[1].show == "why", #rows)
  p.ctrl("q")
  p.cmd("watch helper")
  for _ = 1, 40 do p.send(); p.glass.clock = p.glass.clock + 0.1 end
  local scr = p.screen()
  test("`watch helper` is a list that keeps up, and takes no tab", p.S.tabs[p.S.activeTab].type == "view"
       and scr:find("`helper 1` runs the first", 1, true), scr)
  p.S.activeTab = 1
  p.cmd("watch helper 1")
  for _ = 1, 40 do p.send(); p.glass.clock = p.glass.clock + 0.1 end
  p.S.activeTab = 1
  scr = p.cmd("echo typed by hand")
  test("`watch helper 1` runs nothing in the place of a line that is typed", scr:find("typed by hand", 1, true), scr)
end

do
  local function startup(B) B.disk.put("/home/alice/.profile.cfg", 'return { startup = { "battery", "helper" } }') end
  local p = machine({ ui = "panels", disk = b.disk, before = startup })
  test("`helper` as a startup command shows the list, as the README says", p.S.tabs[p.S.activeTab].type == "helper"
       and p.screen():find("For now:", 1, true) and not p.screen():find("Switch it on", 1, true), p.screen())
  local c = machine({ ui = "cli", disk = b.disk })
  local scr = c.screen()
  test("and at the command line", scr:find("`helper 1` runs the first", 1, true), scr)
  test("and those are not remembered there either", not log(c):find("\tbattery\n", 1, true), log(c))
end

--! On 1280 KB `helper` ran out of memory making the list, and the tab was there
--! already: drawing it without one ended the session. (Headless, 2026-12-25)
do
  local p = machine({ ui = "panels", disk = b.disk,
    before = function(B) B.disk.put("/home/alice/.profile.cfg", "return {}") end })
  local lib = require("helper")
  local each = lib.each
  lib.each = function() error("not enough memory", 0) end
  local scr = p.cmd("helper")
  lib.each = each
  test("no memory for the list: it says so, there is no tab, and the shell goes on", #p.S.tabs == 1
       and scr:lower():find("not enough memory", 1, true) and not scr:find("TOS CLI", 1, true), scr)
  package.loaded["helper.command"] = nil
  package.preload["helper.command"] = function() error("not enough memory", 0) end
  scr = p.cmd("helper on")
  package.preload["helper.command"] = nil
  test("nor is an add-on that found no room called not installed", scr:find("not enough free memory", 1, true)
       and not scr:find("isn't installed", 1, true), scr)

  local comp, dirty = require("computer"), true
  local free, collect = comp.freeMemory, collectgarbage
  comp.freeMemory = function() return dirty and 100 * 1024 or 900 * 1024 end
  collectgarbage = function(...) dirty = false; return collect(...) end
  local at = "/home/alice/.helper.log"
  p.disk.put(at, "29960000 1 - m-1.\t/home/alice\techo the oldest\n"
    .. ("29960001 1 - m-1.\t/home/alice\tbattery\n"):rep(250))
  scr = p.cmd("helper forget echo the oldest")
  comp.freeMemory, collectgarbage = free, collect
  test("garbage is not a lack of memory: all of the log is looked at", scr:find("Forgotten: echo the oldest (1 time)", 1, true), scr)
end

do
  local p = machine({ ui = "panels", user = "bob" })
  local scr = p.cmd("helper")
  test("switched off, the tab asks", scr:find("Switch it on?", 1, true), scr)
  p.key(nil, ("n"):byte())
  test("N leaves it off", p.S.habit == nil and #p.S.tabs == 1)
  p.cmd("helper"); p.S.activeTab = 1
  p.cmd("helper on"); scr = p.cmd("helper")
  test("switched on at the prompt, it asks no more", scr:find("For now:", 1, true), scr)
  p.ctrl("q"); p.cmd("helper forget"); p.key(nil, ("y"):byte())
  p.cmd("helper"); p.key(nil, ("y"):byte())
  test("Y switches it on", p.S.habit and p.disk.exists("/home/bob/.helper.log")
       and p.screen():find("Nothing yet", 1, true), p.screen())
end

print()
print(("Results: %d passed, %d failed"):format(passed, failed))
if failed == 0 then print("All tests passed.") end
os.exit(failed == 0 and 0 or 1)
