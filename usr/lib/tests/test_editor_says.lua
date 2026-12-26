-- ╔══════════════════════════════════════════════════════════════╗
-- ║  Regression Test: the editor and the view tab answer you      ║
-- ║                                                                ║
-- ║  ^F for a word that is not there and ^Z with nothing to undo   ║
-- ║  wrote their answers where only the shell's own tab shows      ║
-- ║  them, so the key looked dead. ^Z did not undo typing at all:  ║
-- ║  only Enter, cut and replace took a step. A paste from the     ║
-- ║  game joined its lines into one. In a view tab, ^F found the   ║
-- ║  line it was already on, for ever; in the editor it missed a   ║
-- ║  word further left on the cursor's own line; and backing out   ║
-- ║  of the search box searched anyway. ^G, in the manual and in   ║
-- ║  `man edit`, did not exist.                                    ║
-- ║                                                                ║
-- ║  Keys at a real seat (fixture_shell.lua).                      ║
-- ╚══════════════════════════════════════════════════════════════╝
-- Run: lua usr/lib/tests/test_editor_says.lua   (from TOS-Dev)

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
local NOTE = "/home/adam/note.txt"
local function editor(text)
  local b = bench.new({ ui = "panels", user = "adam", put = { [NOTE] = text } })
  b.type("edit note.txt"); b.key("enter")
  b.tab = b.S.tabs[b.S.activeTab]
  function b.text() return table.concat(b.tab.lines, "\n") end
  function b.status() return b.rows(25, 25)[1] end
  function b.find(w) b.ctrl("f"); for _ = 1, 40 do b.key("back") end; b.type(w); b.key("enter") end
  return b
end

print("=== the editor says what happened ===")
do
  local b = editor("alpha beta alpha\ngamma")
  test("(the editor is open)", b.tab.type == "edit" and b.text() == "alpha beta alpha\ngamma", b.screen())
  b.ctrl("z")
  test("^Z with nothing to undo", has(b.status(), "Nothing to undo"), b.status())
  b.key("right")
  test("...for one key", not has(b.status(), "Nothing to undo"), b.status())
  b.find("nowhere")
  test("^F for a word that is not there", has(b.status(), "Not found: nowhere"), b.status())
  b.key("left")
  b.find("gamma")
  test("^F for one that is", b.tab.curRow == 2 and b.tab.curCol == 1, b.tab.curRow)
end

print()
print("=== ^F goes round ===")
do
  local b = editor("alpha beta alpha\ngamma")
  b.key("end")
  b.find("beta")
  test("a word further left on this line", b.tab.curRow == 1 and b.tab.curCol == 7,
    b.tab.curCol .. " " .. b.status())
  b.ctrl("f"); b.ctrl("q")
  test("^Q in the search box does not search", b.tab.curCol == 7, b.tab.curCol)
  b.find("alpha")
  test("the next one", b.tab.curCol == 12, b.tab.curCol)
  b.ctrl("f"); b.key("enter")
  test("...and round to the first", b.tab.curCol == 1, b.tab.curCol)
end

print()
print("=== ^G goes to a line ===")
do
  local b = editor("a\nb\nc\nd")
  b.ctrl("g"); b.type("3"); b.key("enter")
  test("the line asked for", b.tab.curRow == 3 and b.tab.curCol == 1, b.tab.curRow)
  b.ctrl("g"); b.type("99"); b.key("enter")
  test("past the end is the last one", b.tab.curRow == 4, b.tab.curRow)
  b.ctrl("g"); b.type("two"); b.key("enter")
  test("not a number: it says so and stays", b.tab.curRow == 4 and has(b.status(), "number"), b.status())
end

print()
print("=== ^Z undoes typing ===")
do
  local b = editor("one")
  b.key("end"); b.type(" two"); b.key("home"); b.type("zero ")
  test("(typed)", b.text() == "zero one two", b.text())
  b.ctrl("z")
  test("one run of typing at a time", b.text() == "one two", b.text())
  b.ctrl("z")
  test("...and the one before", b.text() == "one", b.text())
  b.key("end"); b.key("back"); b.key("back")
  test("(rubbed out)", b.text() == "o", b.text())
  b.ctrl("z")
  test("Backspace too", b.text() == "one", b.text())
end

print()
print("=== a paste from the game ===")
do
  local b = editor("head\ntail")
  b.key("end")
  b.paste("-1\r\n2\n3-")
  test("keeps its lines", b.text() == "head-1\n2\n3-\ntail", b.text())
  test("the cursor is after it", b.tab.curRow == 3 and b.tab.curCol == 3, b.tab.curRow .. "," .. b.tab.curCol)
  b.ctrl("z")
  test("^Z takes the whole paste back", b.text() == "head\ntail", b.text())
  -- The game sends one signal for each line.
  b.paste("x\n"); b.paste("y\n"); b.paste("z")
  test("line by line, as the game sends it", b.text() == "headx\ny\nz\ntail", b.text())
  b.ctrl("z")
  test("...still one step", b.text() == "head\ntail", b.text())
end

print()
print("=== a file of the system ===")
--! The refusal is a paragraph and the row is a row: it ended before the part
--! that says what to do ("... path. This gu").
for who, want in pairs({ root = "`protect off`", adam = "only root can" }) do
  local b = bench.new({ ui = "panels", user = who, put = { ["/etc/some.cfg"] = "x" } })
  b.type("edit /etc/some.cfg"); b.key("enter")
  b.type("y"); b.ctrl("s")
  local function row() return b.rows(25, 25)[1]:sub(1, utf8.offset(b.rows(25, 25)[1], 47) - 1) end  -- 50 columns show this
  test(who .. ": ^S says what it takes", has(row(), "NOT SAVED") and has(row(), want), row())
  b.ctrl("q"); b.type("y")
  test("...and so does the last question", has(row(), "NOT SAVED") and has(row(), want)
    and b.S.tabs[b.S.activeTab].type == "edit", row())
  if who == "root" then
    b.key("f2"); b.type("why"); b.key("enter")
    test("`why` on Home explains it", has(b.screen(), "a guard, not a permission problem"), b.screen())
    b.ctrl("q"); b.key("f2"); b.type("protect off"); b.key("enter"); b.key("tab"); b.ctrl("s")
    test("...and doing that saves it", b.disk.data("/etc/some.cfg") == "yx", b.screen())
  end
end

print()
print("=== ^F in a view tab ===")
do
  local t = {}
  for i = 1, 90 do t[i] = "line " .. i .. (i % 30 == 5 and " needle" or "") end
  local b = bench.new({ ui = "panels", user = "adam", put = { ["/home/adam/long.txt"] = table.concat(t, "\n") } })
  b.type("cat long.txt"); b.key("enter")
  local tab = b.S.tabs[b.S.activeTab]
  test("(a view tab is open)", tab.type == "view", b.screen())
  local first = nil
  for i, e in ipairs(tab.content) do
    if has(type(e) == "table" and e[1] or e, "needle") then first = i; break end
  end
  b.ctrl("f"); b.type("needle"); b.key("enter")
  test("the first", tab.offset + 1 == first, tab.offset)
  b.ctrl("f"); b.key("enter")
  test("the next", tab.offset + 1 == first + 30, tab.offset)
  b.ctrl("f"); b.ctrl("q")
  test("^Q in the search box stays where it is", tab.offset + 1 == first + 30, tab.offset)
  b.ctrl("f"); b.key("enter")
  test("the last", tab.offset + 1 == first + 60, tab.offset)
  b.ctrl("f"); b.key("enter")
  test("and round to the first, saying so", tab.offset + 1 == first and has(b.rows(25, 25)[1], "top"), b.rows(25, 25)[1])
  b.ctrl("f"); b.type("zzz"); b.key("enter")
  test("not there: it says so", has(b.rows(25, 25)[1], "Not found: needlezzz"), b.rows(25, 25)[1])
end

print()
print(string.format("Results: %d passed, %d failed", passed, failed))
if failed > 0 then print("*** TESTS FAILED ***"); os.exit(1)
else print("All tests passed."); return true end
