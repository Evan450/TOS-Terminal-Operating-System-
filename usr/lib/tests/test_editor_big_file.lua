-- ╔══════════════════════════════════════════════════════════════════╗
-- ║  Regression Test: editing a big file does not cost the session     ║
-- ║                                                                    ║
-- ║  Every step for ^Z was a copy of the whole list of lines, and 32   ║
-- ║  were kept. In a 60 KB file that is 20 to 40 KB a step: on a 2 MB  ║
-- ║  machine about 40 new lines typed used up all the memory, the      ║
-- ║  shell died ("not enough memory"), the machine fell to the         ║
-- ║  emergency shell, and everything typed was lost. A step keeps      ║
-- ║  what changed now. Opening reads the file a block at a time, and   ║
-- ║  a save that cannot get the memory at once asks for a collection   ║
-- ║  and says so when even that is not enough.                         ║
-- ║  Types at a real seat (fixture_shell.lua, the full interface).     ║
-- ╚══════════════════════════════════════════════════════════════════╝
-- Run: lua usr/lib/tests/test_editor_big_file.lua   (from the TOS-Dev root)

local passed, failed = 0, 0
local function test(name, cond, detail)
  if cond then passed = passed + 1; print("  PASS: " .. name)
  else failed = failed + 1; print("  FAIL: " .. name .. (detail ~= nil and ("  [" .. tostring(detail) .. "]") or "")) end
end

local here = ((arg and arg[0]) or ""):gsub("[^/\\]*$", "")
local WORK  = dofile(here .. "fixture_work.lua")
local bench = dofile(here .. "fixture_shell.lua")
local HOME = "/home/adam/"

local t = {}
for i = 1, 1300 do t[i] = ("%4d a line of a script, as long as most of them are"):format(i) end
local BIG = table.concat(t, "\n") .. "\n"
local function inUse() collectgarbage(); collectgarbage(); return collectgarbage("count") end

print("=== editing a big file ===")
print("\n-- " .. #BIG // 1024 .. " KB, at a real seat --")
do
  local b = bench.new({ ui = "panels", user = "adam", put = { [HOME .. "big.lua"] = BIG } })
  local reads = 0
  local readFile = b.fs.readFile
  b.fs.readFile = function(p) if tostring(p):find("big.lua", 1, true) then reads = reads + 1 end return readFile(p) end
  local work = WORK.of(b.cmd, "edit big.lua")
  b.fs.readFile = readFile
  local tab = b.S.tabs[b.S.activeTab]
  test("it opens", tab and tab.type == "edit" and #tab.lines == 1300 and tab.lines[1300] == t[1300])
  test("...without the slow matcher", work < 0.05 * 95e6, string.format("%.2f s", work / 95e6))
  test("...and without the whole file in one string", reads == 0, reads)

  local before = inUse()
  for i = 1, 40 do b.type("x" .. i % 10); b.key("enter") end
  local grown = inUse() - before
  test("40 lines typed cost what they hold, not 40 copies of the list", grown < 120, string.format("%.0f KB", grown))
  test("...they are there", #tab.lines == 1340 and tab.lines[1] == "x1" and tab.lines[41] == t[1])

  b.ctrl("s")
  local typed = {}
  for i = 1, 40 do typed[i] = "x" .. i % 10 end
  local WANT = table.concat(typed, "\n") .. "\n" .. BIG
  test("...and saved", b.disk.data(HOME .. "big.lua") == WANT)

  -- 32 steps back: the last 32 lines typed.
  for _ = 1, 32 do b.ctrl("z") end
  test("32 steps can be taken back", #tab.lines == 1308 and tab.lines[8] == "x8" and tab.lines[9] == "x9" .. t[1], tab.lines[9])
  b.ctrl("z")
  test("...and no more", #tab.lines == 1308)

  -- A save that finds memory in pieces: joining the text fails.
  local join, fails = table.concat, 1
  table.concat = function(list, ...)
    if #list > 1000 and fails > 0 then fails = fails - 1; error("not enough memory for buffer allocation", 0) end
    return join(list, ...)
  end
  b.type("y"); b.ctrl("s")
  test("a save that runs short once collects and goes through",
    (b.disk.data(HOME .. "big.lua") or ""):sub(1, 30):find("y", 1, true) and not tab.modified)
  b.type("z"); fails = 99
  local ok = pcall(b.ctrl, "s")
  table.concat = join
  test("one that cannot does not end the shell", ok and coroutine.status(b.co) ~= "dead")
  test("...says it is not saved", tostring(tab.flash):find("NOT SAVED", 1, true) ~= nil and tab.modified, tab.flash)
  local now = b.disk.data(HOME .. "big.lua")
  test("...and leaves the file as it was", #now > #BIG and not now:sub(1, 30):find("z", 1, true))
  b.ctrl("s")
  test("...until there is room", (b.disk.data(HOME .. "big.lua") or ""):sub(1, 30):find("z", 1, true) and not tab.modified)
end

print("\n-- what a step remembers --")
do
  local editor = require("shell.panels.editor")
  math.randomseed(9)
  local wrong = 0
  for _ = 1, 60 do
    local tab = { lines = {}, curRow = 1, curCol = 1 }
    for i = 1, math.random(1, 30) do tab.lines[i] = "l" .. math.random(5) end
    local was = {}
    local function edit()
      editor.pushUndo(tab)
      was[#was + 1] = table.concat(tab.lines, "\n") .. "@" .. tab.curRow
      if #was > 32 then table.remove(was, 1) end
      for _ = 1, math.random(0, 3) do
        local at, what = math.random(1, #tab.lines), math.random(4)
        if what == 1 then table.insert(tab.lines, at, "new" .. math.random(9))
        elseif what == 2 and #tab.lines > 1 then table.remove(tab.lines, at)
        elseif what == 3 then tab.lines[at] = "chg" .. math.random(9)
        else tab.lines[#tab.lines + 1] = "end" end
      end
      tab.curRow = math.random(1, #tab.lines)
    end
    local function back()
      local st = editor.popUndo(tab)
      if (st and table.concat(st.lines, "\n") .. "@" .. st.row) ~= table.remove(was) then wrong = wrong + 1 end
      if st then tab.lines, tab.curRow = st.lines, st.row end
    end
    for _ = 1, 80 do if math.random(3) == 1 then back() else edit() end end
    for _ = 1, 35 do back() end
  end
  test("60 files, 80 edits and undos each: every step back is what was there", wrong == 0, wrong)

  local cut = 0
  for _, s in ipairs({ "", "\n", "a", "a\n", "a\n\n", "\n\na", "a\r\nb\n", ("x"):rep(9000) .. "\n" .. ("y"):rep(5000) }) do
    local l, final = editor.splitLines(s)
    if table.concat(l, "\n") .. (final and "\n" or "") ~= s then cut = cut + 1 end
  end
  test("open and save are still each other's opposite", cut == 0, cut)
end

print("\n-- Replace, in a long line --")
do
  local editor = require("shell.panels.editor")
  local line = ("word "):rep(6000)
  local work, got, n = WORK.of(editor.replaceIn, line, "word", "w%1")
  test("6000 of them in 30 KB", n == 6000 and got == ("w%1 "):rep(6000), n)
  test("...without the slow matcher", work < 0.01 * 95e6, string.format("%.2f s", work / 95e6))
  test("none", select(2, editor.replaceIn(line, "x", "y")) == 0)
  test("plain text, not a pattern", editor.replaceIn("a.b.c", ".", "") == "abc")
end

print()
print(string.format("Results: %d passed, %d failed", passed, failed))
if failed > 0 then print("*** TESTS FAILED ***"); os.exit(1)
else print("All tests passed.") end
