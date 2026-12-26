-- ╔══════════════════════════════════════════════════════════════╗
-- ║  Test: calc — what the screen says, and what it lets you see ║
-- ║                                                              ║
-- ║  Installed by the real package manager (build/rig.lua) and   ║
-- ║  worked from the keyboard. Most of what is here was right in ║
-- ║  the sheet and wrong on the screen: a refusal drawn over     ║
-- ║  before it was shown, a menu wider than the screen, a number ║
-- ║  typed that went on reading as the one before it.            ║
-- ╚══════════════════════════════════════════════════════════════╝
-- Run: lua modules/calc/test_calc_screen.lua   (from the TOS-Extras root)

local passed, failed = 0, 0
local function test(name, cond, detail)
  if cond then passed = passed + 1; print("  PASS: " .. name)
  else failed = failed + 1; print("  FAIL: " .. name .. (detail and "\n" .. tostring(detail) or "")) end
end
local function eq(name, want, got) test(name, want == got, "    want " .. tostring(want) .. "\n    got  " .. tostring(got)) end

local ROOT = ((arg and arg[0]) or "modules/calc/test_calc_screen.lua"):gsub("\\", "/")
  :gsub("[^/]*$", "") .. "../../"
local rig = dofile(ROOT .. "build/rig.lua")(ROOT)
local m
local function machine(W, H)
  m = rig.machine({ W = W, H = H })
  m.install("modules/printer")                 -- the driver, and no printer to go with it
  m.install("modules/calc")
end
machine(80, 25)

--- Type these keys into calc on `path`. Returns the last screen, every
--- screen in one string, and the error it ended with.
local function calc(path, ...)
  m.reset()
  m.keys(...)
  local all, last = {}, nil
  m.onKey = function() last = m.screen.text(); all[#all + 1] = last end
  local _, err = m.run("calc", path)
  m.onKey = nil
  return last, table.concat(all, "\n"), err
end
local function row(screen, n)
  local i = 0
  for l in (screen .. "\n"):gmatch("(.-)\n") do i = i + 1; if i == n then return l end end
end
local function saved(name) return m.raw("/root/" .. name) or "" end
local function touch(x, y) return { "touch", "5c", x, y, 0, "root" } end

print("=== what a command had to say is on the screen ===")
local s = calc(nil, "1", "enter", "/pfg")
eq("/Print File Go with no range set", "Set a print range first (Range).", row(s, 3))
s = calc(nil, "1", "enter", "/pfg", "r")
test("...and the next key goes on", row(s, 2):find("Enter print range:", 1, true), s)
s = calc(nil, "1", "enter", "/ppr", "enter", "g")
test("/Print Printer Go with no printer", row(s, 3):find("No printer:", 1, true), s)
s = calc(nil, "1", "enter", "/gv")
test("/Graph View with nothing to draw", row(s, 3):find("Cannot draw: no data range", 1, true), s)
s = calc(nil, "1", "enter", "/dsp", "enter", "X", "enter")
eq("a sort order that is none", "A for ascending, D for descending.", row(s, 3))
s = calc(nil, "1", "enter", "/pfr", "enter", "g", "enter")
test("a print that went", row(s, 3):find("Printed 1 page(s) to /root/sheet.prn", 1, true), s)
s = calc(nil, "1", "enter", "/pfg", "q")
eq("...and none of it is left in READY", "", row(s, 3))
s = calc(nil, "1", "enter", "/c", "zz99", "enter")
eq("an address that is none", "Invalid cell or range address: zz99", row(s, 3))
test("...is there to put right", row(s, 2):find("copy FROM: zz99_", 1, true), s)
s = calc(nil, "/df", "enter", "10", "enter", "-1", "enter")
test("a fill that counts down is offered a stop below", row(s, 2):find("Stop: -8191", 1, true), s)
s = calc(nil, "/df", "enter", "10", "enter", "-1", "enter", "20", "enter")
eq("a fill that fills nothing", "Nothing filled: 10 is already past the stop, 20.", row(s, 3))
s = calc(nil, "x", "enter", "/c", "enter", "bz511..bz512", "enter")
eq("a copy that fits says nothing", "", row(s, 3))
s = calc(nil, "x", "down", "y", "up", "/c", "a1..a2", "enter", "a512", "enter")
eq("one that does not all fit does", "1 cell(s) had no place: the sheet ends at BZ512.", row(s, 3))

print()
print("=== a sheet that is full to the edge ===")
do
  local lines = { "TOSCALC2" }
  for r = 1, 512 do lines[#lines + 1] = "A" .. r .. "\t" .. r end
  m.fs.writeFile("/root/full.calc", table.concat(lines, "\n"))
  s = calc("/root/full.calc", "/wir", "enter")
  eq("/Worksheet Insert Row says why not", "No room: row 512 is in use, and the sheet ends at row 512.", row(s, 3))
  test("...and changes nothing", not row(s, 25):find("*", 1, true), s)
end

print()
print("=== recalculation by hand ===")
s = calc(nil, "5", "enter", "/wgrm", "7", "enter")
eq("a number typed over another shows", "1           7", row(s, 5))
s = calc(nil, "5", "right", "+A1*2", "enter", "/wgrm", "left", "7", "enter")
eq("...and what depends on it waits", "1           7       10", row(s, 5))
test("...with CALC in the corner", row(s, 25):find("CALC", 1, true), s)
s = calc(nil, "5", "right", "+A1*2", "enter", "/wgrm", "left", "7", "enter", { "key_down", "kb000000", 0, 67, "root" })
eq("...for F9", "1           7       14", row(s, 5))
s = calc(nil, "3", "down", "1", "down", "2", "up", "up", "/wgrm", "/dsd", "down", "down", "enter", "p", "enter", "enter", "g")
eq("a sorted column shows its new order", "1           1|2           2|3           3", row(s, 5) .. "|" .. row(s, 6) .. "|" .. row(s, 7))
s = calc(nil, "5", "enter", "/wgrm")
test("choosing it leaves nothing due", not row(s, 25):find("CALC ", 1, true), s)

print()
print("=== the width of a column ===")
calc(nil, "/wcs20", "enter", "x", "enter", "/wcs", "right", "^q", "/fs", "w.calc", "enter")
test("cancelled, it is what it was", saved("w.calc"):find("#width A 20", 1, true), saved("w.calc"))
calc(nil, "/wcs20", "enter", "x", "enter", "/wcs", "right", "5", "^q", "/fs", "w2.calc", "enter")
test("...also in the middle of a number", saved("w2.calc"):find("#width A 20", 1, true), saved("w2.calc"))

print()
print("=== titles ===")
s = calc(nil, "pgdn", "pgdn", "x", "enter", "/wth")
test("more than the screen holds are refused", row(s, 3):find("Too much to freeze", 1, true), s)
test("...and the pointer is on the screen", s:find("\n41   x", 1, true), s)
s = calc(nil, "down", "down", "/wth", "pgdn", "pgdn")
test("two rows are not, and stay while the rest goes by", s:find("\n1\n2\n22\n", 1, true), s)

print()
print("=== pointing and pasting ===")
s = calc(nil, "+", touch(26, 7), "*2", "enter")
test("a click while a formula waits for a cell points at it", row(s, 1):find("A1: +C3*2", 1, true), s)
s = calc(nil, "@SUM(", "down", ".", touch(26, 7), ")", "enter")
test("...and stretches a range", row(s, 1):find("A1: @SUM(A2..C3)", 1, true), s)
s = calc(nil, { "clipboard", "kb000000", "42", "root" }, "down")
test("an arrow after a paste enters it and moves", row(s, 1):find("A2:", 1, true) and row(s, 5):find("42", 1, true), s)

print()
print("=== letters that are not English ===")
s = calc(nil, "мирра", "back", "enter")
test("a label takes them, and Backspace takes one", row(s, 1):find("A1: 'мирр  ", 1, true) and row(s, 5) == "1    мирр", s)
s = calc(nil, "Наименование товара", "enter", "right", "x", "left")
test("one too long is cut between letters", row(s, 5) == "1    Наименоваx", s)
calc(nil, "жук", "enter", "f2", "left", "left", "back", "л", "right", "del", "enter", "/fs", "u.calc", "enter")
test("F2 edits by the letter", saved("u.calc") == "TOSCALC2\nA1\t'лу", saved("u.calc"))
s = calc(nil, "жук", "enter", "f2", "left")
test("...with the cursor on the last one", row(s, 2) == "'жук", s)
s = calc(nil, "1", "down", "2", "enter", "/gofПродажи", "enter", "q", "a", "a1..a2", "enter", "v")
test("a graph's title", row(s, 1):find("^ +Продажи$") and #row(s, 1):match("^ +") == 36, s)
s = calc(nil, "x", "enter", "/fs", "отчёт", "enter")
eq("a file name", "TOSCALC2", (saved("отчёт.calc"):match("^[^\n]*")))
s = calc(nil, { "key_down", "kb000000", 0xF700, 200, "root" }, { "key_down", "kb000000", 0xD83D, 0, "root" })
test("a key that types nothing starts no entry", row(s, 1):find("READY", 1, true), s)

print()
print("=== files ===")
do
  local notes = "milk\neggs\nbread\n"
  m.fs.writeFile("/root/notes.txt", notes)
  s = calc("/root/notes.txt", "1", "enter", "^s")
  test("a file that was no worksheet is not saved over unasked", row(s, 2):find("notes.txt exists.", 1, true), s)
  eq("...", notes, m.raw("/root/notes.txt"))
  m.fs.writeFile("/root/milk.txt", "milk")
  s = calc("/root/milk.txt", "1", "enter", "^s")
  test("...nor one of a single line", row(s, 2):find("milk.txt exists.", 1, true), s)
  m.fs.writeFile("/root/gone.calc.tos-tmp", "TOSCALC2\nA1\t5")
  s = calc("/root/gone", { "tos_focus" })
  test("a copy left by a save that was cut short is pointed at", row(s, 3):find("retrieve gone.calc.tos-tmp", 1, true), s)
  m.fs.writeFile("/root/cut.calc", "TOSCALC2\nA1\t5")
  local rename = m.disk.rename
  m.disk.rename = rig.method(function() error("the power is gone", 0) end)
  calc("/root/cut.calc", "7", "enter", "^s")
  m.disk.rename = rename
  m.fs.sweepAtomic({ "/root" }, true)          -- as the next boot does
  eq("the power going in the middle of a save costs nothing", "TOSCALC2\nA1\t7", saved("cut.calc"))
  m.fs.makeDirectory("/root/books")
  s = calc(nil, "/fd", "books", "enter", "1", "enter", "^s")
  test("/File Directory takes a folder of this one", row(s, 2):find("/root/books/sheet.calc", 1, true), s)
  s = calc(nil, "/fd", "nowhere", "enter")
  eq("...and says where it looked", "Not a directory: /root/nowhere", row(s, 3))
end

print()
print("=== only what changed is drawn, and it is all there ===")
do
  -- Every cell with its two colours, and how often the card is asked. On a
  -- new machine: a program is given a copy of the card, once.
  machine(80, 25)
  local gpu, calls, fg, bg, tone = m.screen.gpu, 0, nil, nil, {}
  local real = {}
  for _, f in ipairs({ "set", "fill", "setForeground", "setBackground" }) do
    real[f] = gpu[f]
    gpu[f] = rig.method(function(a, b, c, d, e)
      calls = calls + 1
      if f == "setForeground" then fg = a elseif f == "setBackground" then bg = a
      else
        local w, h = f == "set" and utf8.len(c) or c, f == "set" and 1 or d
        for y = b, b + h - 1 do for x = a, a + w - 1 do tone[y * 200 + x] = fg .. "/" .. bg end end
      end
      return real[f](a, b, c, d, e)
    end)
  end
  local function picture()
    local t = { m.screen.text() }
    for y = 1, 25 do for x = 1, 80 do t[#t + 1] = tostring(tone[y * 200 + x]) end end
    return table.concat(t, " ")
  end
  local shots, asked
  local function watch(...)
    m.reset(); m.keys(...)
    shots, asked, calls = {}, {}, 0
    m.onKey = function(_, k)
      shots[#shots + 1], asked[#asked + 1], calls = picture(), calls, 0
      if k and k.signal and k.signal[1] == "BLANK" then
        real.fill(1, 1, 80, 25, " "); tone = {}
      end
    end
    m.run("calc")
    m.onKey = nil
  end
  --! Each key drew the whole sheet: 279 calls to the card on the smallest
  --! screen, and three letters a second on a real machine.
  watch("R", "e", "n", "t")
  test("the card is asked at all", asked[1] and asked[1] > 100, asked[1])
  test("a letter typed asks the card for its own line", asked[5] and asked[5] < 20, asked[5])
  watch("1", "enter", "down", "down")
  test("the pointer, for the two rows it touches", asked[5] and asked[5] < 60, asked[5])

  local BLANK, FOCUS = { "BLANK" }, { "tos_focus" }
  for name, keys in pairs({
    ["a sheet"] = { "Rent", "right", "1200", "right", "=B1*2", "down", "=1/0", "enter" },
    ["a long label, cut and let go"] = { "a label that goes on past its column", "right", "5", "enter", "del", "left" },
    ["after the help"] = { "7", "enter", "f1", "esc", "down" },
    ["after the status screen"] = { "7", "enter", "/ws", "esc" },
    ["after a graph"] = { "1", "down", "2", "enter", "/ga", "a1..a2", "enter", "v", "esc", "q", "down" },
    ["after a menu left behind"] = { "7", "enter", "/", "right", "esc" },
    ["after a message"] = { "7", "enter", "/pfg", "q", "down" },
    ["after a scroll"] = { "7", "pgdn", "pgdn", "tab", "tab", "pgup" },
    ["after a row went in"] = { "1", "down", "2", "down", "3", "enter", "home", "/wir", "enter", "enter" },
    ["in the middle of a question"] = { "7", "enter", "/fs", "abc" },
    ["pointing at a range"] = { "1", "down", "2", "enter", "/c", "up", ".", "down" },
  }) do
    local script = { table.unpack(keys) }
    script[#script + 1], script[#script + 2] = BLANK, FOCUS
    watch(table.unpack(script))
    local n = #shots
    test(name .. ": the screen is as if drawn whole", n > 2 and shots[n] == shots[n - 2])
  end
end

print()
print("=== 50 columns ===")
machine(50, 16)
s = calc(nil, "/", "left")
test("the last item of the menu can be seen", row(s, 2):find("Quit", 1, true), s)
eq("...and what is under it", "No  Yes", row(s, 3))
s = calc(nil, "/")
test("the first ones are where they were", row(s, 2):find("Worksheet  Range  Copy", 1, true) and row(s, 2):sub(-1) == ">", s)
s = calc(nil, "/", "right", "right", "right", "right", "right", "right", "right", "right", "right")
test("the arrows go round", row(s, 2):find("Worksheet", 1, true), s)
s = calc(nil, "1", "enter", "^q")
test("Leave anyway? shows its answers", row(s, 2):find("Leave anyway?  No  Yes  Save", 1, true), s)
m.fs.writeFile("/root/aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa.calc", "x")
s = calc(nil, "1", "enter", "^s", "aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa", "enter")
test("so does Replace?, whatever the name", row(s, 2):find("aaa.calc exists.  Cancel  Replace", 1, true), s)
s = calc(nil, "1", "enter", "^s", "/root/some/long/way/down/to/the/quarter")
test("the end of a long name is on the screen, where it is typed", row(s, 2):find("the/quarter_", 1, true), s)
local _, all = calc(nil, "f1", "pgdn", "pgdn")
test("a line of the help goes on in the next", all:gsub("%s+", " "):find("anything else starts a LABEL. Enter keeps the pointer where", 1, true), all)
s = calc(nil, "f1", { "tos_focus" })
test("back from another program, the help is still the help", row(s, 1):find("Help", 1, true) and not s:find("\n1 ", 1, true), s)

print()
print(string.format("Results: %d passed, %d failed", passed, failed))
if failed > 0 then print("*** TESTS FAILED ***"); os.exit(1) end
print("All tests passed.")
