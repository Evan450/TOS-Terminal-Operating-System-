-- ╔══════════════════════════════════════════════════════════════╗
-- ║  Regression Test: a command answers what was typed            ║
-- ║                                                               ║
-- ║  Found by typing the manual's commands with the obvious wrong ║
-- ║  arguments. Each of these said yes, or something else:        ║
-- ║   * `hostname ""` left the machine without a name             ║
-- ║   * `cron add x 60 /nothere.lua` said only "Added job"        ║
-- ║   * `theme nord`, the form the manual gives, printed usage    ║
-- ║   * `open with` alone looked for a file called "with"         ║
-- ║   * `compat` left out 4 of the 15 libraries                   ║
-- ║   * `pkg install` with no disk in wrote over the header       ║
-- ║                                                               ║
-- ║  Types at a real seat (fixture_shell.lua).                    ║
-- ╚══════════════════════════════════════════════════════════════╝
-- Run: lua usr/lib/tests/test_command_answers.lua   (from TOS-Dev)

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
local cfg = { hostname = "workshop" }
local CONFIG = {
  get = function(k) return cfg[k] end, set = function(k, v) cfg[k] = v end,
  save = function() return true end, getAll = function() return cfg end,
  deviceType = function() return "computer" end,
}
local b = bench.new({ user = "root", config = CONFIG,
  put = { ["/root/tick.lua"] = "print(1)", ["/root/with"] = "a file of that name" },
  before = function()
    local themes = require("kernel.theme")
    _G._TOS.theme = themes
    themes.init({ display = require("kernel.display") })
    require("kernel.display").isMonochrome = function() return false end
  end })

print("=== hostname ===")
local s = b.cmd('hostname ""')
test("an empty name is refused", cfg.hostname == "workshop" and has(s, "1-32"), s)
s = b.cmd('hostname "   "')
test("so is one of spaces", cfg.hostname == "workshop" and has(s, "1-32"), s)
s = b.cmd("hostname my box")
test("two words are not half a name", cfg.hostname == "workshop" and has(s, "quotes"), s)
s = b.cmd('hostname "my box"')
test("a quoted name with a space is a name", cfg.hostname == "my box", s)

print("=== cron add ===")
s = b.cmd("cron add x 60 /root/nothere.lua")
test("a script that is not there is said", has(s, "Added job") and has(s, "There is no /root/nothere.lua"), s)
s = b.cmd("cron add y 60 /root/tick.lua")
test("...and one that is there needs no remark", has(s, "Added job") and not has(s, "There is no"), s)

print("=== theme, open, compat ===")
s = b.cmd("theme nord")
test("`theme NAME` sets it", has(s, "Applied theme: nord"), s)
s = b.cmd("theme nosuch")
test("...and a name that is no theme gets the usage", has(s, "Usage"), s)
s = b.cmd("open with")
test("`open with` alone is a question about usage", has(s, "Usage: open"), s)
do
  local names = {}
  for _, m in ipairs(require("compat").list()) do names[m.name] = true end
  local all = true
  for _, n in ipairs({ "internet", "robot", "process", "note", "term", "io" }) do all = all and names[n] or false end
  test("`compat` lists every library", all)
end

print("=== keys set, for a key nothing reads ===")
do
  s = b.cmd("keys set save ^W")
  test("says no program looks it up", has(s, "save is now ^W") and has(s, "no TOS program"), s)
  s = b.cmd("keys set view F8")
  test("...and not for one that is read", has(s, "view is now F8") and not has(s, "no TOS program"), s)
  -- And it stays right: when the shell starts to look one up, this fails.
  local src = ""
  for _, f in ipairs({ "events", "home", "dialogs", "keymap" }) do
    local h = assert(io.open("tos/shell/panels/" .. f .. ".lua", "rb"))
    src = src .. h:read("a"); h:close()
  end
  local found
  for name in pairs(require("shell.keys").UNREAD) do
    if src:find('is%w*%("' .. name .. '"') then found = name end
  end
  test("the shell looks none of them up", found == nil and src:find('is%w*%("paste"') ~= nil, found)
end

print("=== bootsettings, and a word it does not know ===")
do
  local function saved() return require("kernel.bootcfg").load(_G._TOS.fs) end
  s = b.cmd("bootsettings showconfig yes")
  test("\"yes\" is not off", not has(s, "Saved") and saved().showConfig == true, s)
  s = b.cmd("bootsettings showconfig")
  test("...nor is nothing", not has(s, "Saved") and saved().showConfig == true, s)
  s = b.cmd("bootsettings showconfig off")
  test("off is", has(s, "Saved") and saved().showConfig == false, s)
  s = b.cmd("bootsettings integrityCheck on")
  test("integrityCheck is a setting, as the manual says",
    has(s, "Saved") and (saved().advanced or {}).integrityCheck == true, s)
end

print("=== overlay, set for the next boot ===")
s = b.cmd("overlay")
test("none is none", has(s, "No overlay") and not has(s, "next boot"), s)
b.disk.put("/etc/overlay.cfg", "disk=5e550000-1111-2222\nreset=1\n")
s = b.cmd("overlay")
test("one that starts at the next boot is said",
  has(s, "From the next boot") and has(s, "5e550000") and has(s, "forgotten"), s)

print("=== doctor, for a section it does not have ===")
s = b.cmd("doctor storage")
test("is not a clean bill of health", has(s, "No section 'storage'") and has(s, "disks") and not has(s, "Summary"), s)
s = b.cmd("doctor users")
test("...and one it has runs", has(s, "users: ") and has(s, "Summary"), s)

print("=== an ordinary user ===")
do
  local a = bench.new({ user = "alice", config = CONFIG,
    put = { ["/home/alice/n.txt"] = "my notes\n", ["/home/alice/a b.txt"] = "x", ["/root/r.txt"] = "r" } })
  s = a.cmd("open n.txt")
  test("`open` shows a text file, since the editor needs ADMIN",
    has(s, "my notes") and not has(s, "Permission denied"), s)
  s = a.cmd("cd /root")
  test("`cd /root` is refused, not \"not a directory\"",
    has(s, "Permission denied") and not has(s, "Not a directory"), s)
  s = a.cmd("cd nosuch")
  test("...which is for one that is not there", has(s, "Not a directory: nosuch"), s)
  s = a.cmd('rm "a b.txt"')
  test("the way back out of the trash can be typed as it stands", has(s, "trash restore 'a b.txt')"), s)
end

print("=== grep where there is nothing to look in ===")
s = b.cmd("grep x /root")
test("a folder is not \"No matches\"", has(s, "Is a folder: /root") and not has(s, "No matches"), s)
s = b.cmd("grep zzz /root/tick.lua")
test("...a file without it is", has(s, "No matches"), s)

print("=== a folder where a file belongs, or is already ===")
s = b.cmd("echo hi > /tmp")
test("a redirect says it is a folder", has(s, "Not written: /tmp is a folder"), s)
s = b.cmd("screendump /tmp")
test("so does screendump", has(s, "it is a folder"), s)
s = b.cmd("mkdir /tmp && echo made || echo not made")
test("mkdir of a folder that is there is a no", has(s, "Already exists: /tmp") and has(s, "not made"), s)
s = b.cmd("mkdir -p /tmp && echo made || echo not made")
test("...and a yes with -p", has(s, "made") and not has(s, "not made\n"), s)

print("=== a file typed as if it were a command ===")
s = b.cmd("/root/tick.lua")
test("says what runs it", has(s, "Unknown command") and has(s, "'run'"), s)
s = b.cmd("/root")
test("a folder says cd", has(s, "'cd'"), s)
s = b.cmd("nosuchthing")
test("...and a plain typo is told to try help", has(s, "Type 'help'"), s)

print("=== a file that is not there, a folder, and somebody else's ===")
do
  local b3 = bench.new({ user = "alice", put = {
    ["/home/bob/priv.txt"] = "x", ["/home/alice/docs/a.txt"] = "x" } })
  for _, c in ipairs({ "cat", "more", "wc", "grep x", "head" }) do
    s = b3.cmd(c .. " nosuch")
    test(c .. ": a missing file is missing", has(s, "No such file: nosuch"), s)
    s = b3.cmd(c .. " docs")
    test("...and a folder is a folder", has(s, "Is a folder: docs"), s)
  end
  s = b3.cmd("head -n x docs/a.txt")
  test("head -n takes a number", has(s, "Not a number of lines: x"), s)
  s = b3.cmd("why E-999")
  test("why: a code nobody has is not a misspelt command", has(s, "no error code E-999"), s)
  s = b3.cmd("tree nosuch")
  test("tree of nothing says so", has(s, "No such folder"), s)
  s = b3.cmd("find nosuch a")
  test("...and find", has(s, "No such folder"), s)
  for _, c in ipairs({ "tree /home/bob", "find /home/bob priv", "open /home/bob/priv.txt" }) do
    s = b3.cmd(c)
    test(c .. " is refused, not missing", has(s, "Permission denied") and not has(s:lower(), "no such"), s)
  end
end

print("=== options and forms people bring with them ===")
do
  local b6 = bench.new({ user = "root", put = { ["/root/n.txt"] = "one two\nthree\n" } })
  s = b6.cmd("wc -l /root/n.txt")
  test("wc -l FILE counts lines (it was 'No such file: -l')", has(s, "Lines: 2") and not has(s, "Words"), s)
  s = b6.cmd("wc /root/n.txt")
  test("...and wc FILE everything", has(s, "Lines: 2  Words: 3  Bytes: 14  -- /root/n.txt"), s)
  s = b6.cmd("cat /root/n.txt | wc -l")
  test("...and at the end of a pipe", has(s, "2 lines") and not has(s, "words"), s)
  s = b6.cmd("cat /root/n.txt | wc")
  test("...where wc alone counts everything", has(s, "2 lines  3 words"), s)
  s = b6.cmd("cat /root/n.txt | wc -x")
  test("...and an option it has not is named", has(s, "Unknown option '-x'"), s)
  s = b6.cmd('alias two="wc -l"')
  test('alias NAME="COMMAND" is taken', has(s, "alias two -> wc -l"), s)
  s = b6.cmd("two /root/n.txt")
  test("...and works", has(s, "Lines: 2"), s)
  s = b6.cmd("history 4")                          -- the bench types `clear` before each
  test("history N is the last N", has(s, "two /root/n.txt") and has(s, "history 4") and not has(s, "alias two"), s)
  s = b6.cmd("history x")
  test("...and a word is no number", has(s, "Not a number: x"), s)
  s = b6.cmd("cron add y 60 /root")
  test("cron: a folder is not a script", has(s, "/root is a folder"), s)
end

print("=== edit opens the file that was named ===")
do
  local b5 = bench.new({ user = "root", ui = "panels", put = { ["/home/adam/n.txt"] = "x\n" } })
  local function typed(l) b5.type(l); b5.key("enter"); return b5.screen(), #b5.S.tabs end
  local n
  s, n = typed("edit /home/adam/my file.txt")
  test("a name with a space wants quotes", n == 1 and has(s, 'quotes'), s)
  s, n = typed("edit /home/adam")
  test("a folder is called one", n == 1 and has(s, "/home/adam is a folder"), s)
  s, n = typed('edit "/home/adam/my file.txt"')
  test("...and in quotes it opens", n == 2 and has(s, "my file.txt"), s)
end

print("=== turning off a service whose file does not load ===")
do
  local b4 = bench.new({ user = "root" })
  -- What rc answers for one that failed to load: the marker is written, and
  -- there is no such service in memory to stop.
  local rc = require("kernel.rc")
  local real = rc.setBootEnabled
  rc.setBootEnabled = function() return true end
  s = b4.cmd("service disable broken")
  rc.setBootEnabled = real
  test("it is not called running", has(s, "Disabled: broken") and not has(s, "still running"), s)
end

print("=== pkg install with nothing in the drive ===")
do
  local b2 = bench.new({ user = "root" })
  -- What the picker prints goes straight to the screen, whoever drew it.
  local realWrite, wrote = io.write, {}
  io.write = function(...) for _, v in ipairs({ ... }) do wrote[#wrote + 1] = tostring(v) end end
  b2.type("pkg install"); b2.key("enter")
  io.write = realWrite
  s = b2.screen()
  test("nothing is written past the shell", #wrote == 0, table.concat(wrote))
  test("...and the answer is there", has(s, "Insert a package disk"), s)
end

print("")
print(string.format("Results: %d passed, %d failed", passed, failed))
if failed > 0 then print("*** TESTS FAILED ***"); os.exit(1) end
print("All tests passed.")
