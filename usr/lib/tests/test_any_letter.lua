-- ╔══════════════════════════════════════════════════════════════╗
-- ║  Test: a letter that is not English can be typed              ║
-- ║                                                               ║
-- ║  At fixture_shell.lua's seat, in Russian: the prompt of both  ║
-- ║  shells, the editor, the one-line questions, Chat, and the    ║
-- ║  menus and choices that are picked by their first letter.     ║
-- ║  One key is one character: what goes in, what an arrow steps  ║
-- ║  over, what Backspace takes, and the cell the cursor is in.   ║
-- ╚══════════════════════════════════════════════════════════════╝
-- Run: lua usr/lib/tests/test_any_letter.lua   (from TOS-Dev)

local passed, failed = 0, 0
local function test(name, cond, detail)
  if cond then passed = passed + 1; print("  PASS: " .. name)
  else
    failed = failed + 1
    print("  FAIL: " .. name .. (detail ~= nil and ("  (" .. tostring(detail) .. ")") or ""))
  end
end
local function eq(name, want, got)
  test(name, want == got, "expected " .. tostring(want) .. ", got " .. tostring(got))
end
local here = ((arg and arg[0]) or ""):gsub("[^/\\]*$", "")
local bench = dofile(here .. "fixture_shell.lua")

local function letters(b, text)
  for _, c in utf8.codes(text) do b.send("key_down", "kb", c, 0, "player") end
end
local function key(b, name, n) for _ = 1, n or 1 do b.key(name) end end
local function front(b) return b.S.tabs[b.S.activeTab] end

print("=== the prompt ===")
local b = bench.new({ user = "root", ui = "panels",
  put = { ["/root/мой файл.txt"] = "привет\n", ["/root/привет/x.txt"] = "x\n" } })
local function row() return b.rows()[b.S.CMD_ROW] end
b.cmd("cd /root")
letters(b, "echo привет")
eq("what is typed is on the line", "echo привет", b.S.cmdline)
eq("...and the cursor right behind it", "root@tos:/root$ echo привет_", row())
key(b, "back")
eq("Backspace takes one letter", "echo приве", b.S.cmdline)
key(b, "left", 2); letters(b, "с")
eq("the arrows step one letter", "echo присве", b.S.cmdline)
key(b, "del")
eq("Delete takes the one under the cursor", "echo прися", (b.S.cmdline:gsub("е$", "я")))
key(b, "right"); key(b, "right"); key(b, "back", 5)
eq("...as many as there were", "echo ", b.S.cmdline)
letters(b, "дом"); key(b, "enter")
eq("the command gets it whole", "дом", b.S.lastOut and b.S.lastOut[1])
b.paste("cat м"); key(b, "tab")
eq("a name that Tab filled in leaves the cursor at its end", "root@tos:/root$ cat 'мой файл.txt' _", row())
key(b, "home"); letters(b, "é")
test("Home, then a letter", b.S.cmdline:sub(1, 4) == "éca", b.S.cmdline)
b.ctrl("q")
b.paste("cd привет"); key(b, "enter"); letters(b, "ls")
eq("a folder's Russian name in the prompt moves nothing", "root@tos:/root/привет$ ls_", row())
b.ctrl("q")
letters(b, ("ы"):rep(100))
test("a line longer than the row ends at the cursor", row():sub(-3) == "ы_" and utf8.len(row()) == 80, row())
do
  local draw = require("shell.panels.draw")
  local at = utf8.len("root@tos:/root/привет$ ") + 1
  b.ctrl("q"); letters(b, "дом и сад")
  eq("a click is on the letter it is over", #"дом и " + 1, draw.cmdIndexAt(b.S, at + 6))
  eq("...and past the end at the end", #"дом и сад" + 1, draw.cmdIndexAt(b.S, at + 40))
  b.ctrl("q")
end
b.send("key_down", "kb", 0xF700, 0, "player")    -- what some systems send for a key without a letter
b.send("key_down", "kb", 0x85, 0, "player")
eq("a key that is no letter types none", "", b.S.cmdline)

print("=== a question in one line ===")
key(b, "f2"); if not b.screen():find("Name", 1, true) then key(b, "f2") end
b.cmd("cd /root")
b.send("key_down", "kb", 0, 65, "player")        -- F7: a new folder
letters(b, "Новая"); key(b, "back"); key(b, "enter")
test("a folder is named in Russian", b.fs.isDirectory("/root/Нова"), table.concat(b.disk.names and b.disk.names("/root") or {}, " "))

print("=== the editor ===")
require("shell.panels.editor").openEditTab(b.S, "/root/мой файл.txt"); b.S.drawAll()
key(b, "end"); letters(b, " мир")
eq("letters go in", "привет мир", front(b).lines[1])
key(b, "back"); key(b, "left"); letters(b, "п")
eq("one at a time", "привет мпи", front(b).lines[1])
b.ctrl("f"); letters(b, "вет"); key(b, "back"); key(b, "enter")
eq("^F looks for a Russian word", #"при" + 1, front(b).curCol)
b.ctrl("z"); b.ctrl("s"); b.ctrl("q")

print("=== Chat ===")
do
  local chat = require("shell.panels.chatapp")
  local tab = chat.open(b.S)
  letters(b, "привет"); key(b, "back")
  eq("a message can be written", "приве", tab.input)
  local rows = require("shell.chat").wrapLine("привет мир", 6)
  eq("...and is folded between letters", "привет| мир", table.concat(rows, "|"))
  b.paste(" два\nтри\n")                         -- from the game: middle mouse button
  eq("one can be pasted into it", "приве два три", tab.input)
  require("kernel.clipboard").set("!", b.S.displayIdx)
  b.ctrl("v")
  eq("...from TOS's own clipboard too", "приве два три!", tab.input)
  b.paste(("я"):rep(300))
  eq("...as much as a message holds", 200, utf8.len(tab.input))
  b.ctrl("q")
  require("shell.panels.actionsapp").open(b.S)
  b.paste("reb")
  test("so can what is searched for in Actions", front(b).query == "reb" and front(b).rows[front(b).sel]:find("^reboot"), front(b).query)
  b.ctrl("q")
end

print("=== picked by a letter ===")
do
  local bar = require("shell.panels.menubar")
  b.S.ctxItems = { { label = "Файлы" }, { label = "Диски" }, { label = "Сеть" } }
  b.S.ctxSel, b.S.ctxOpen = 1, true
  local ran
  bar.contextKey(b.S, 0x441, 0, function(it) ran = it.label end)      -- a small "с"
  eq("a small letter finds the entry", "Сеть", ran)
  b.S.ctxOpen = false
end

print("=== the command line ===")
b = bench.new({ user = "root", put = { ["/root/мой файл.txt"] = "привет\n" } })
letters(b, "echo привет"); key(b, "back"); key(b, "left"); letters(b, "д")
test("the cursor is where the letters are", b.screen():find("$ echo привде", 1, true), b.screen())
key(b, "del"); key(b, "enter")
test("...and the command gets them", b.screen():find("\nпривд\n", 1, true), b.screen())

print("=== Chat at the command line ===")
do
  local rows, sent = {}, nil
  local D = { clear = function() rows = {} end, fill = function(_, y) rows[y] = "" end,
    set = function(x, y, s) rows[y] = rows[y] or ""; rows[y] = rows[y] .. (" "):rep(x - 1 - utf8.len(rows[y])) .. s end,
    getSize = function() return 40, 16 end, getTheme = function() return {} end }
  local T = { LEVEL = { TRUSTED = 2 }, listPeers = function() return { { address = "abcdef0123", level = 2 } } end }
  local net = { getProtocol = function() return { TYPE = {} } end, getTrust = function() return T end,
    getHostname = function() return "alpha" end, on = function() end, off = function() end,
    sendMessage = function(_, text) sent = text; return true end }
  local co = coroutine.create(function()
    require("shell.chat").run({ getDisplay = function() return D end, getEvent = function() return { pull = coroutine.yield } end, getNet = function() return net end })
  end)
  local function press(ch, code) assert(coroutine.resume(co, "key_down", "kb", ch, code)) end
  assert(coroutine.resume(co))
  for _, c in utf8.codes("привет") do press(c, 0) end
  press(8, 14)
  eq("the row shows what was written", "> приве_", rows[16])
  for _ = 1, 40 do press(0x44F, 0) end
  eq("...and its end when it is longer", "> " .. ("я"):rep(37) .. "_", rows[16])
  press(13, 28)
  eq("...and it is sent", "приве" .. ("я"):rep(40), sent)
end

print(string.format("\nResults: %d passed, %d failed", passed, failed))
if failed > 0 then print("*** TESTS FAILED ***") os.exit(1) end
print("All tests passed.")
