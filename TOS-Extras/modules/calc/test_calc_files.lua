-- ╔══════════════════════════════════════════════════════════════╗
-- ║  Test: calc — what goes to the disk, and what comes back     ║
-- ║                                                              ║
-- ║  CSV in and out, saves on a full disk, and names that are    ║
-- ║  already taken. The program is installed by the real         ║
-- ║  kernel.pkg on a disk with a capacity (build/rig.lua) and    ║
-- ║  worked from the keyboard; the model's own numbers are at    ║
-- ║  the end.                                                    ║
-- ╚══════════════════════════════════════════════════════════════╝
-- Run: lua modules/calc/test_calc_files.lua   (from TOS-Extras root)

local passed, failed = 0, 0
local function test(name, expected, actual)
  if expected == actual then passed = passed + 1; print("  PASS: " .. name)
  else
    failed = failed + 1
    print(string.format("  FAIL: %s  (expected %q, got %q)", name,
      tostring(expected):sub(1, 70), tostring(actual):sub(1, 70)))
  end
end
local function has(name, text, sub)
  test(name .. "  [" .. sub .. "]", true, tostring(text):find(sub, 1, true) ~= nil)
end

local ROOT = ((arg and arg[0]) or "modules/calc/test_calc_files.lua"):gsub("\\", "/")
  :gsub("[^/]*$", "") .. "../../"
local rig = dofile(ROOT .. "build/rig.lua")(ROOT)
local m = rig.machine()
m.install("modules/calc")
local HOME = m.proc.session.home
m.fs.makeDirectory(HOME)

--- Run calc on `path` with these keys. Returns the error it ended with
--- (nil when the program was left) and every screen it showed.
local function session(path, ...)
  m.reset()
  m.keys(...)
  local frames = {}
  m.onKey = function() frames[#frames + 1] = m.screen.text() end
  local _, err = m.run("calc", path)
  m.onKey = nil
  frames.last = frames[#frames]
  frames.all = table.concat(frames, "\n")
  return err, frames
end
local OPEN = "still open"
local function fill(leave) m.disk.cap = m.disk.used() + leave end
local function roomy() m.disk.cap = 4 * 1024 * 1024 end
local function beside(prefix)
  local n = 0
  for k in pairs(m.disk.files) do if k:sub(1, #prefix) == prefix then n = n + 1 end end
  return n
end

print("=== calc and its files ===")
print()
print("-- a save that cannot be made does not cost the worksheet --")
do
  local OLD = "TOSCALC2\nA1\t'" .. ("x"):rep(200) .. "\nA2\t'" .. ("y"):rep(2500)
  m.fs.writeFile(HOME .. "/book.calc", OLD)
  fill(300)
  local err, f = session(HOME .. "/book.calc", "down", "down", ("7"):rep(900), "enter", "^s")
  has("the program stays open", err, OPEN)
  has("...and says the save failed", f.last, "Save failed")
  has("...and why", f.last, "not enough room")
  test("...and the old worksheet is whole", OLD, m.raw(HOME .. "/book.calc"))
  test("...with nothing left beside it", 1, beside(HOME .. "/book"))

  err, f = session(HOME .. "/book.calc", "down", "down", ("7"):rep(900), "enter", "^q", "s")
  has("Save at the quit question does not leave when it fails", err, OPEN)
  roomy()
  err = session(HOME .. "/book.calc", "down", "down", "7", "enter", "^s", "^q")
  test("with room it saves and leaves", nil, err)
  has("...the new worksheet", m.raw(HOME .. "/book.calc"), "A3\t7")
  test("...and only that", 1, beside(HOME .. "/book"))
end

print()
print("-- a name without a folder --")
do
  m.fs.makeDirectory(HOME .. "/shop")
  m.fs.writeFile(HOME .. "/shop/stock.csv", "Item,Qty\nBolts,12\n")
  m.fs.writeFile(HOME .. "/shop/book.calc", "TOSCALC2\nA1\t'from the shop")
  m.cwd = HOME .. "/shop"
  local err, f = session("book.calc", "^q")
  has("it is one in the folder the shell is in", f.all, "from the shop")
  err, f = session("book", "^q")
  has("...with .calc left off too", f.all, "from the shop")
  err, f = session("stock.csv", "^s", "^q")
  has("...a .csv as well", m.raw(HOME .. "/shop/stock.calc"), "Bolts")
  err, f = session("new.calc", "1", "enter", "^s", "^q")
  has("...and a new worksheet is made there", m.raw(HOME .. "/shop/new.calc"), "A1\t1")
  m.cwd = nil
end

print()
print("-- a name that is taken --")
do
  local CSV = "Item,Qty\nBolts,12\n"
  local MINE = "TOSCALC2\nA1\t'the sheet I spent a week on"
  m.fs.writeFile(HOME .. "/data.csv", CSV)
  m.fs.writeFile(HOME .. "/data.calc", MINE)
  local err, f = session(HOME .. "/data.csv", "^s", "enter", "^q", "y")
  has("calc data.csv then ^S asks before it replaces data.calc", f.all, HOME .. "/data.calc exists.")
  test("...Cancel is first, and leaves it", MINE, m.raw(HOME .. "/data.calc"))
  err, f = session(HOME .. "/data.csv", "^s", "r", "^s", "^q")
  test("Replace replaces it", nil, err)
  has("...with the import", m.raw(HOME .. "/data.calc"), "Bolts")
  local _, asked = f.all:gsub("exists%.", "")
  test("...and asks once, not at every save after it", true, asked >= 1 and not f.last:find("exists.", 1, true))

  m.fs.writeFile(HOME .. "/sheet.calc", MINE)
  err, f = session(nil, "1", "enter", "^s", "enter", "enter", "^q", "y")
  test("^S on an unnamed worksheet asks too", MINE, m.raw(HOME .. "/sheet.calc"))
  m.fs.remove(HOME .. "/sheet.calc")

  -- data.calc suggests data.csv, which is the file it all came from.
  err, f = session(HOME .. "/data.calc", "/fe", "enter", "enter", "^q")
  has("/File Export asks before it replaces a file", f.all, HOME .. "/data.csv exists.")
  test("...and Cancel leaves it", CSV, m.raw(HOME .. "/data.csv"))
  err, f = session(HOME .. "/data.calc", "/fe", "enter", "r", "^q")
  test("...and Replace writes it", "Item,Qty\nBolts,12", m.raw(HOME .. "/data.csv"))
end

do
  -- A folder is a name that is taken, and no file may take it.
  m.fs.makeDirectory(HOME .. "/docs")
  m.fs.writeFile(HOME .. "/docs/a.txt", "a week of work")
  local err, f = session(nil, "1", "enter", "/fe", HOME .. "/docs", "enter", "r", "^q", "y")
  test("exporting under a folder's name leaves the folder", "a week of work", m.raw(HOME .. "/docs/a.txt"))
  has("...and says what it is", f.all, HOME .. "/docs is a folder")
end

do
  --! A drive pool counts the room of all its disks, and a file has to fit on
  --! one. The copy beside the old file did not, and the pool did not say so.
  local a, b = rig.disk(20000, "aaaaaaaa-0000-4000-8000-000000000001"), rig.disk(20000, "bbbbbbbb-0000-4000-8000-000000000001")
  assert(m.fs.mount("/pool", require("kernel.jbod").makePool({ a, b })))
  local OLD = "TOSCALC2\nA1\t'small"
  assert(m.fs.writeFile("/pool/book.calc", OLD))
  for _, d in ipairs({ a, b }) do d.files["/fill"] = ("x"):rep(d.cap - d.used() - 512 - 4000) end
  local keys = {}
  for _ = 1, 6 do keys[#keys + 1] = "down"; keys[#keys + 1] = "x" .. ("7"):rep(900); keys[#keys + 1] = "enter" end
  keys[#keys + 1] = "^s"
  local err, f = session("/pool/book.calc", table.unpack(keys))
  test("on a pool with no disk that holds it the old one stays", OLD, m.fs.readFile("/pool/book.calc"))
  has("...and it says the save failed", f.last, "Save failed")

  --! Together the disks have room once the old file is gone, and the one it
  --! is on has not. It was emptied before the new one ran out.
  OLD = "TOSCALC2\nA1\t'" .. ("x"):rep(1500) .. "\nA2\t'" .. ("x"):rep(1500)
  a.files["/fill"], b.files["/fill"] = nil, nil
  assert(m.fs.writeFile("/pool/tight.calc", OLD))
  for _, d in ipairs({ a, b }) do d.files["/fill"] = ("x"):rep(d.cap - d.used() - 512 - 600) end
  err, f = session("/pool/tight.calc", "down", "down", "x" .. ("7"):rep(900), "enter", "^s")
  has("a save that runs short half-way is not one", f.last, "Save failed")
  test("...and the old file is put back", OLD, m.fs.readFile("/pool/tight.calc"))

  -- A share that does not say how big it is (the answer was lost) is not full.
  local share = rig.disk(1e6, "cccccccc-0000-4000-8000-000000000001")
  share.spaceTotal = rig.method(function() return 0 end)
  share.spaceUsed = share.spaceTotal
  assert(m.fs.mount("/share", share))
  assert(m.fs.writeFile("/share/book.calc", OLD))
  err = session("/share/book.calc", "down", "down", "7", "enter", "^s", "^q")
  test("a disk that cannot say how big it is still takes a save", true,
    share.files["/book.calc"]:find("A3\t7", 1, true) ~= nil)
end

print()
print("-- a prompt's suggestion goes at the first letter --")
do
  local err = session(nil, "1", "enter", "^s", { "key_down", "kb", 0, 42, "root" }, "Mine", "enter", "^q")
  test("a capital letter's Shift does not keep it", nil, err)
  test("...so the file has the name that was typed", true, m.raw(HOME .. "/Mine.calc") ~= nil)
end

print()
print("-- CSV --")
do
  local rows = {}
  for i = 1, 600 do rows[i] = i .. ",x" end
  m.fs.writeFile(HOME .. "/long.csv", table.concat(rows, "\n"))
  local err, f = session(HOME .. "/long.csv", "^q", "y")
  has("a CSV longer than a worksheet says what is missing", f.last .. f.all, "176 did not fit")
  has("...and how big a worksheet is", f.all, "512 rows")
  err, f = session(nil, "/fi", HOME .. "/long.csv", "enter", "^q", "y")
  has("/File Import says it too", f.all, "176 did not fit")
  err, f = session(HOME .. "/data.csv", "^q", "y")
  test("one that fits says nothing of the kind", nil, f.all:find("did not fit", 1, true))
end

print()
print("-- the model --")
package.path = ROOT .. "modules/?.lua;" .. ROOT .. "modules/?/init.lua;" .. package.path
local S = dofile(ROOT .. "modules/calc/sheet.lua")
local function csvOf(...)
  local sh = S.new()
  for i, v in ipairs({ ... }) do S.set(sh, i, 1, v) end
  return S.toCSV(sh, S.evaluator(sh))
end
test("CSV carries the number, not its four-digit display", "1234.56,98765.43", csvOf("1234.56", "98765.43"))
test("...to 15 figures, as spreadsheets do", "0.333333333333333,0.3", csvOf("=1/3", "=0.1+0.2"))
test("a plain number leaves as it was typed", "007,1234567890123456789", csvOf("007", "1234567890123456789"))
test("a total is exact", "1111.35", csvOf("=1000.25+111.10"))
do
  local text = "'90s,^up,\\path,\"\"\"quoted\"\" word\",0x1F,=1+1,+5 apples"
  local sh = S.new()
  S.fromCSV(sh, text)
  local ctx = S.evaluator(sh)
  test("a field that starts with ' keeps it", "'90s", ctx.get(1, 1))
  test("...with ^", "^up", ctx.get(2, 1))
  test("...with \\", "\\path", ctx.get(3, 1))
  test("...with a quote", '"quoted" word', ctx.get(4, 1))
  test("...and 0x1F is text, not 31", "0x1F", ctx.get(5, 1))
  test("the whole row goes out as it came in", text, S.toCSV(sh, ctx))
end
do
  local sh = S.new()
  local n, lost = S.fromCSV(sh, "a,b\nc,d\n", S.MAX_COLS, S.MAX_ROWS)
  test("cells off the edge are not counted as set", 1, n)
  test("...they are counted as lost", 3, lost)
end

local function value(f)
  local sh = S.new()
  S.set(sh, 1, 1, f)
  return S.evaluator(sh).get(1, 1)
end
test("a product too big for an integer is still the product", 2e19, value("=5000000000*4000000000"))
test("...and a sum", 2 ^ 64, value("=9223372036854775807+9223372036854775807+2"))
test("...and @ABS", 2 ^ 63, value("=@ABS(-9223372036854775807-1)"))
test("whole numbers still show whole", "3", S.toStr(value("=1+2")))

-- A formula is data from somebody's file: none may stop the program.
do
  local function survives(f, fmt)
    local sh = S.new()
    S.set(sh, 1, 1, f)
    if fmt then sh.fmt["1:1"] = fmt end
    local ok, e = pcall(function() return S.cellText(sh, S.evaluator(sh), 1, 1, 9) end)
    return ok and "ok" or e
  end
  for _, f in ipairs({ '=@MID("abc",0,1E300)', '=@LEFT("abc",1E300)', '=@RIGHT("abc",1E300)',
      '=@FIND("a","abc",1E300)', '=@CHOOSE(1E300,1,2)', '=@REPEAT("",1E300)',
      '=@MID("abc",(0-1)^0.5,1)', '=@CHOOSE((0-1)^0.5,1,2)', '=@REPEAT("a",(0-1)^0.5)' }) do
    test("no crash: " .. f, "ok", survives(f))
  end
  test("a bar of a trillion is asterisks, not a trillion plus signs", "ok", survives("1000000000000", "+"))
  test("...", "ok", survives("1E300", "C15"))
end

print()
print(string.format("Results: %d passed, %d failed", passed, failed))
if failed > 0 then print("*** TESTS FAILED ***"); os.exit(1) end
print("All tests passed.")
