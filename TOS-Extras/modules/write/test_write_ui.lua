-- ╔══════════════════════════════════════════════════════════════╗
-- ║  Test: write — the program, at the keyboard                  ║
-- ║                                                              ║
-- ║  test_write.lua drives the document model. This installs the ║
-- ║  package through the real kernel.pkg on a disk with a        ║
-- ║  capacity and types at it: what a save that cannot be made   ║
-- ║  does to the document on screen and to the one on the disk,  ║
-- ║  and whether every line of the document can be seen.         ║
-- ╚══════════════════════════════════════════════════════════════╝
-- Run: lua modules/write/test_write_ui.lua   (from TOS-Extras root)

local passed, failed = 0, 0
local function test(name, expected, actual)
  if expected == actual then passed = passed + 1; print("  PASS: " .. name)
  else
    failed = failed + 1
    print(string.format("  FAIL: %s  (expected %q, got %q)", name,
      tostring(expected):sub(1, 60), tostring(actual):sub(1, 60)))
  end
end
local function has(name, text, sub)
  test(name .. "  [" .. sub .. "]", true, tostring(text):find(sub, 1, true) ~= nil)
end

local ROOT = ((arg and arg[0]) or "modules/write/test_write_ui.lua"):gsub("\\", "/")
  :gsub("[^/]*$", "") .. "../../"
local rig = dofile(ROOT .. "build/rig.lua")(ROOT)
local m = rig.machine()
m.install("modules/printer")
m.install("modules/write")

local W, H = m.screen.W, m.screen.H
--- Open `path`, press the keys, and collect the screen before each of them.
local function session(path, ...)
  m.reset()
  m.keys(...)
  local frames = {}
  m.onKey = function(i) frames[i] = m.screen.text() end
  local _, err = m.run("write", path)
  m.onKey = nil
  frames.last = frames[#frames]
  return err, frames
end
local OPEN = "still open"
local function fill(leave) m.disk.cap = m.disk.used() + leave end
local function roomy() m.disk.cap = 4 * 1024 * 1024 end

print("=== write at the keyboard ===")
print()
print("-- a save that cannot be made does not cost the document --")
do
  local OLD = ("the letter as it was, line after line\n"):rep(60)
  m.fs.writeFile("/home/letter.txt", OLD)
  fill(700)
  local typed = ("and a good deal more "):rep(60)
  local err, f = session("/home/letter.txt", typed, "^q", "y")
  has("saying yes to a save that fails keeps the program open", err, OPEN)
  test("...the old document is still whole on the disk", OLD, m.raw("/home/letter.txt"))
  has("...what was typed is still on the screen", f.last, "and a good deal more")
  has("...and it says the document was not saved", f.last, "NOT SAVED")
  has("...and why", f.last, "not enough room")
  test("nothing is left beside the document", 1, (function()
    local n = 0
    for k in pairs(m.disk.files) do if k:find("^/home/") then n = n + 1 end end
    return n
  end)())

  -- With room made, the same keys save it and leave.
  roomy()
  err = session("/home/letter.txt", "NEW ", "^q", "y")
  test("with room, yes saves and leaves", nil, err)
  test("...the new document", "NEW " .. OLD, m.raw("/home/letter.txt"))
end

do
  --! Room for the document but not for a second copy of it: replacing the
  --! old one in place fits, because its bytes come free.
  local OLD = ("x"):rep(3000)
  m.fs.writeFile("/home/tight.txt", OLD)
  fill(1000)
  local err = session("/home/tight.txt", "short ", "^q", "y")
  test("a nearly full disk still takes a document that fits", nil, err)
  test("...and holds the new one", "short " .. OLD, m.raw("/home/tight.txt"))
  roomy()
end

do
  -- A save the machine refuses: not alice's folder.
  m.proc.session = m.alice
  local err, f = session("/home/root/notes.txt", "hello", "^s")
  has("a refused save says so", f.last, "NOT SAVED")
  has("...and why", f.last, "Permission denied")
  has("...with the document still open", err, OPEN)
  --! Without a way to name another file, the text could only be thrown away.
  m.fs.writeFile("/home/alice/taken.txt", "mine already")
  err = session("/home/root/notes.txt", "hello", "^s", "f2", "/home/alice/notes.txt", "enter", "^q")
  test("saving again asks for another name, and that one is saved", nil, err)
  test("...with the text in it", "hello", m.raw("/home/alice/notes.txt"))
  err, f = session("/home/root/notes.txt", "hello", "^s", "f2", "/home/alice/taken.txt", "enter", "n")
  has("a name that is taken is asked about", f[#f - 1], "Replace")
  test("...and N leaves that file alone", "mine already", m.raw("/home/alice/taken.txt"))
  has("...with the document still open", err, OPEN)
  m.proc.session = m.root
end

do
  -- A document another program made (calc's /Print Document) at a name that
  -- is already somebody's file.
  m.fs.writeFile("/home/report.txt", "last month")
  m.reset(); m.keys("^s", "n", "^q", "n")
  local frames = {}
  m.onKey = function(i) frames[i] = m.screen.text() end
  m.require("write", "fs.read", "fs.write", "component").api.open(
    "/home/report.txt", "this month", function() end)
  m.onKey = nil
  has("saving a composed document over a file asks first", frames[2], "Replace")
  test("...and N leaves the file alone", "last month", m.raw("/home/report.txt"))
end

do
  -- A folder is a name that is taken, and no document may take it.
  m.fs.makeDirectory("/home/root/docs")
  m.fs.writeFile("/home/root/docs/a.txt", "a week of work")
  m.proc.session = m.alice
  m.fs.makeDirectory("/home/alice/docs")
  m.fs.writeFile("/home/alice/docs/a.txt", "a week of work")
  local err, f = session("/home/root/x.txt", "hello", "^s", "f2", "/home/alice/docs", "enter", "y")
  test("saving under a folder's name leaves the folder", "a week of work", m.raw("/home/alice/docs/a.txt"))
  has("...says what it is", f[#f - 1], "/home/alice/docs is a folder")
  has("...and keeps the document open", err, OPEN)
  m.proc.session = m.root
end

do
  -- A name without a folder is one in the folder the shell is in.
  m.fs.makeDirectory("/home/box")
  m.fs.writeFile("/home/box/memo.txt", "from the box")
  m.cwd = "/home/box"
  local err, f = session("memo.txt", "NEW ", "^q", "y")
  test("a name is one in the folder the shell is in", nil, err)
  has("...so it opens", f.last, "from the box")
  test("...and is saved there", "NEW from the box", m.raw("/home/box/memo.txt"))
  m.proc.session = m.alice
  m.cwd = "/home/alice"
  err = session("/home/root/notes.txt", "hello", "^s", "f2", "else.txt", "enter", "^q")
  test("another name at a refused save as well", "hello", m.raw("/home/alice/else.txt"))
  m.proc.session, m.cwd = m.root, nil
end

do
  --! A drive pool counts the room of all its disks, and a file has to fit on
  --! one. The copy beside the letter did not, and the pool did not say so.
  local a, b = rig.disk(20000, "aaaaaaaa-0000-4000-8000-000000000001"), rig.disk(20000, "bbbbbbbb-0000-4000-8000-000000000001")
  assert(m.fs.mount("/pool", require("kernel.jbod").makePool({ a, b })))
  local OLD = ("the old letter\n"):rep(6)
  assert(m.fs.writeFile("/pool/letter.txt", OLD))
  for _, d in ipairs({ a, b }) do d.files["/fill"] = ("x"):rep(d.cap - d.used() - 512 - 1500) end
  local err, f = session("/pool/letter.txt", ("new "):rep(420), "^s")
  test("on a pool with no disk that holds it the old one stays", OLD, m.fs.readFile("/pool/letter.txt"))
  has("...and it says the new one is not saved", f.last, "NOT SAVED")
  test("...with nothing left beside it", nil, (function()
    for _, d in ipairs({ a, b }) do for k in pairs(d.files) do if k:find("^/letter%.txt.") then return k end end end
  end)())
  err, f = session("/pool/new.txt", ("new "):rep(420), "^s")
  has("a new document there is not called saved either", f.last, "NOT SAVED")

  --! Together the disks have room once the old letter is gone, and the one
  --! it is on has not. It was emptied before the new one ran out.
  OLD = ("x"):rep(3000)
  a.files["/fill"], b.files["/fill"] = nil, nil
  assert(m.fs.writeFile("/pool/tight.txt", OLD))
  for _, d in ipairs({ a, b }) do d.files["/fill"] = ("x"):rep(d.cap - d.used() - 512 - 600) end
  err, f = session("/pool/tight.txt", ("y"):rep(900), "^s")
  has("one that runs short half-way is not saved", f.last, "NOT SAVED")
  test("...and the old one is put back", OLD, m.fs.readFile("/pool/tight.txt"))
  test("...and nobody is told it is damaged", nil, f.last:find("damaged", 1, true))

  -- A share that does not say how big it is (the answer was lost) is not full.
  local share = rig.disk(1e6, "cccccccc-0000-4000-8000-000000000001")
  share.spaceTotal = rig.method(function() return 0 end)
  share.spaceUsed = share.spaceTotal
  assert(m.fs.mount("/share", share))
  assert(m.fs.writeFile("/share/letter.txt", "old"))
  err, f = session("/share/letter.txt", "the new ", "^s", "^q")
  test("a disk that cannot say how big it is still takes a save", "the new old", share.files["/letter.txt"])
end

print()
print("-- leaving --")
do
  m.fs.writeFile("/home/q.txt", "one\n")
  local err = session("/home/q.txt", "Z", "^q", "^q")
  has("a second Ctrl+Q at the question goes back to the document", err, OPEN)
  test("...and has not saved it", "one\n", m.raw("/home/q.txt"))
  err = session("/home/q.txt", "Z", "^q", "n")
  test("N leaves without saving", nil, err)
  test("...and the file is as it was", "one\n", m.raw("/home/q.txt"))
end

print()
print("-- the document on the disk is the one that was opened --")
do
  for _, text in ipairs({ "a\nb\n", "a\nb", "a\n\n", "\n", "" }) do
    m.fs.writeFile("/home/nl.txt", text)
    session("/home/nl.txt", "^s", "^q")
    test(string.format("opening and saving %q changes nothing", text):gsub("\n", "\\n"), text, m.raw("/home/nl.txt"))
  end
end

print()
print("-- every line can be seen --")
do
  local L = {}
  for i = 1, 45 do L[i] = "line number " .. i end
  m.fs.writeFile("/home/long.txt", table.concat(L, "\n") .. "\n")
  local keys = {}
  for _ = 1, 44 do keys[#keys + 1] = "down" end
  keys[#keys + 1] = "^q"
  local _, f = session("/home/long.txt", table.unpack(keys))
  -- Frame i is the screen with the cursor on line i.
  local lost
  for i = 1, 45 do
    if not (f[i] .. "\n"):find("line number " .. i .. "[ \n]") then lost = lost or i end
  end
  test("the line the cursor is on is always on the screen", nil, lost)
  has("a new sheet is marked by a rule", f[21], "page 2")
  has("...above its first line, which is still there", f[21], "  21 line number 21")
  local ruleRow, lineRow
  for y = 1, H do
    local row = ({ f[21]:match(("[^\n]*\n"):rep(y - 1) .. "([^\n]*)") })[1] or ""
    if row:find("── page 2", 1, true) or row:find("page 2 $") or row:find("─ page 2") then ruleRow = y end
    if row:find("line number 21", 1, true) then lineRow = y end
  end
  test("...directly above it", true, ruleRow ~= nil and lineRow == ruleRow + 1)
end

do
  -- A paragraph is one line of the source, so it runs off the screen.
  local para = ""
  for i = 1, 40 do para = para .. "word" .. i .. " " end
  m.fs.writeFile("/home/para.txt", para .. "\n")
  local _, f = session("/home/para.txt", "end", "Q", "^q", "n")
  has("typing at the end of a long line can be seen", f[3], "word40 Q")
  has("the start of it shows again when the cursor goes back", f[1], "word1 word2")
end

local function touch(x, y) return { "touch", "5c", x, y, 0, "root" } end
local function clip(t) return { "clipboard", "kb000000", t, "root" } end
local function row(screen, n)
  local i = 0
  for l in (screen .. "\n"):gmatch("(.-)\n") do i = i + 1; if i == n then return l end end
end

print()
print("-- a colour half typed --")
do
  --! ".color 1e90", on the way to 1E90FF, is a number of ninety digits.
  local err, f = session("/home/c.txt", ".color 1e90ff", "enter", "blue", "^s", "^q")
  test("typing a colour does not end the program", nil, err)
  test("...and it is in the document", ".color 1e90ff\nblue", m.raw("/home/c.txt"))
  has("...which says while it is not one yet", f[12] or "", "is not a colour")
end

print()
print("-- letters that are not English --")
do
  local err, f = session("/home/ru.txt", "мир", "left", "left", "back", "Л", "end", "é!", "^s", "^q")
  test("they are typed, and one Backspace takes one", "Лирé!", m.raw("/home/ru.txt"))
  test("...", nil, err)
  has("the cursor stands on a letter, not inside one", f[5], "   1 мир")
  err = session("/home/ru.txt", "right", "del", "enter", "^s", "^q")
  test("so do Del and Enter", "Л\nрé!", m.raw("/home/ru.txt"))
  session("/home/ru2.txt", "жук", "home", "right", "я", "down", "up", "end", "back", "^s", "^q")
  test("the arrows go by letters", "жяу", m.raw("/home/ru2.txt"))
  _, f = session("/home/ru2.txt", "f4", "Отчёт", "enter", "^s", "^q")
  test("a title too", ".title Отчёт\nжяу", m.raw("/home/ru2.txt"))
  has("...which the first line shows whole", row(f.last, 1), "Title: Отчёт")
  err = session("/home/ru2.txt", "x", "^s", { "key_down", "kb000000", 0xF700, 200, "root" }, "^q")
  test("a key that types nothing puts nothing in", 1, select(2, (m.raw("/home/ru2.txt")):gsub("x", "")))
  -- A file from elsewhere: a byte that is no letter can be passed and taken out.
  m.fs.writeFile("/home/bad.txt", "a\233b\nж\233")
  session("/home/bad.txt", "right", "del", "down", "end", "back", "^s", "^q")
  test("a byte that is no letter counts as one", "ab\nж", m.raw("/home/bad.txt"))
end

print()
print("-- pasting and clicking --")
do
  m.fs.writeFile("/home/p.txt", "one two\nthree")
  local err = session("/home/p.txt", "end", clip(" a\r\nb\tc\n"), clip("\7!"), "^s", "^q")
  test("what is pasted goes in at the cursor, all its lines", "one two a\nb    c\n!\nthree", m.raw("/home/p.txt"))
  test("...", nil, err)
  m.fs.writeFile("/home/p.txt", "one two\nthree")
  session("/home/p.txt", touch(9, 4), "X", touch(40, 3), "Y", "^s", "^q")
  test("a click puts the cursor there", "one twoY\nthrXee", m.raw("/home/p.txt"))
  err = session("/home/nn.txt", "hi", "^s", "f4", clip("My\nTitle"), "enter", "^s", "^q")
  test("a prompt can be pasted into", ".title MyTitle\nhi", m.raw("/home/nn.txt"))
end

print()
print("-- a document that is full --")
do
  m.fs.writeFile("/home/big.txt", ("x"):rep(63) .. "\n" .. (("y"):rep(63) .. "\n"):rep(1021))
  local err, f = session("/home/big.txt", clip(("z"):rep(4000)), "z", "^s")
  has("more than write opens is not taken", f[2], "Full: a document holds 64 KB")
  has("...what fits still is", f[3], "zx")
  has("...so what is saved can be opened again", f.last, "Saved")
  test("...", true, #m.raw("/home/big.txt") <= 64 * 1024)
end

print()
print("-- help, and a save cut short --")
do
  local _, f = session("/home/q.txt", "f1", "x", "^q")
  has("the help stays until a key is pressed", f[2], "a word processor for TOS")
  test("...which is not typed into the document", "one\n", m.raw("/home/q.txt"))
  _, f = session("/home/q.txt", "f1", { "tos_focus" }, "x")
  has("...also when the screen comes back to it", f[3] or "", "a word processor for TOS")
  m.fs.writeFile("/home/cut.txt", "old")
  local rename = m.disk.rename
  m.disk.rename = rig.method(function() error("the power is gone", 0) end)
  session("/home/cut.txt", "new and ", "^s")
  m.disk.rename = rename
  m.fs.sweepAtomic({ "/home" }, true)          -- as the next boot does
  test("the power going in the middle of a save costs nothing", "new and old", m.raw("/home/cut.txt"))
  m.fs.writeFile("/home/lost.txt.tos-tmp", "all of it")
  _, f = session("/home/lost.txt", "^q")
  has("a copy left by a save that was cut short is pointed at", f[1], "open lost.txt.tos-tmp")
end

print()
print("-- 50 columns by 16 rows --")
do
  m = rig.machine({ W = 50, H = 16 })
  m.install("modules/printer"); m.install("modules/write")
  local L = {}
  for i = 1, 30 do L[i] = "line number " .. i end
  m.fs.writeFile("/home/long.txt", table.concat(L, "\n") .. "\n")
  local _, f = session("/home/long.txt", "f5", "pgdn", "pgdn", "pgup", "pgup")
  local all = table.concat(f, "\n") .. "\n"
  local lost
  for i = 1, 30 do if not all:find("  line number " .. i .. "\n", 1, true) then lost = lost or i end end
  test("the page view shows every line of a sheet", nil, lost)
  has("...and which", f[3], "sheet 1 of 2 ── lines 10 to 20 of 20")
  has("the cost is on the screen", row(f[1], 2), "2sh 30bk 0col")
  _, f = session("/home/long.txt", "f1", "pgdn", "pgdn")
  has("the help can be read to its end", f.last, "in the line at the top.")
  local far = "/home/a/long/way/down/in/the/tree/of/folders/report.txt"
  m.fs.makeDirectory("/home/a/long/way/down/in/the/tree/of/folders")
  _, f = session(far, "x", "^q")
  has("the question before leaving shows what to press", f.last, "/report.txt first?  (Y/N, ^Q to go back)")
end

print()
print(string.format("Results: %d passed, %d failed", passed, failed))
if failed > 0 then print("*** TESTS FAILED ***"); os.exit(1)
else print("All tests passed.") end
