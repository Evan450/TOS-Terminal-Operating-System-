-- ╔══════════════════════════════════════════════════════════════╗
-- ║  Test: the `printer` command on a real sandbox                ║
-- ║                                                                ║
-- ║  Installed by the real package manager and run through the     ║
-- ║  real sandbox and securefs, against a printer whose methods    ║
-- ║  are callable TABLES, which is how OpenComputers' machine.lua  ║
-- ║  makes every one. The driver asked type(m) == "function", so   ║
-- ║  on a real machine this printer had no methods at all: status  ║
-- ║  showed no levels and every job ended "this printer has no     ║
-- ║  clear()". test_printer.lua's stand-in had plain functions.    ║
-- ╚══════════════════════════════════════════════════════════════╝
-- Run: lua modules/printer/test_printer_cmd.lua   (from TOS-Extras)

local passed, failed = 0, 0
local function test(name, expected, actual)
  if expected == actual then
    passed = passed + 1; print("  PASS: " .. name)
  else
    failed = failed + 1
    local function short(v) return (tostring(v):gsub("%s+", " "):sub(1, 160)) end
    print("  FAIL: " .. name .. "  (expected " .. short(expected) .. ", got " .. short(actual) .. ")")
  end
end
local function has(name, text, sub)
  test(name .. "  [" .. sub .. "]", true, tostring(text):find(sub, 1, true) ~= nil or text)
end

local base = ((arg and arg[0]) or "modules/printer/x"):gsub("[^/\\]*$", "")
local ROOT = base .. "../../"
local rig = dofile(ROOT .. "build/rig.lua")(ROOT)

--- The methods of OpenPrinter's block, each a callable table. It throws
--- when it cannot do something, as the mod does.
local function printerBlock()
  local p = { address = "0b000000-0000-4000-8000-000000000001", type = "openprinter" }
  local log = { sheets = {}, lines = {}, paper = 10 }
  local function def(name, f) p[name] = rig.method(f) end
  def("clear", function() log.lines, log.title = {}, nil; return true end)
  def("setTitle", function(t) log.title = t; return true end)
  def("writeln", function(t, color)
    if #log.lines >= 20 then error("To many lines.") end
    log.lines[#log.lines + 1], log.color = t, color; return true
  end)
  def("print", function(n)
    if log.paper < (n or 1) then error("Please load Paper.") end
    log.paper = log.paper - (n or 1)
    log.sheets[#log.sheets + 1] = { title = log.title, text = table.concat(log.lines, "\n") }
    return true
  end)
  def("getPaperLevel", function() return log.paper end)
  def("getBlackInkLevel", function() return 400 end)
  def("getColorInkLevel", function() return 300 end)
  def("width", function(s) return #s * 5 end)
  def("maxWidth", function() return 164 end)
  def("scan", function() return { "first line", "second line" } end)
  def("scanBook", function() return {} end)
  def("printTag", function(t) log.tag = t; return true end)
  return p, log
end

print("=== the printer command ===")
print()
do
  local block, log = printerBlock()
  local m = rig.machine({ components = { openprinter = block } })
  assert(m.install("modules/printer"))
  local home = m.proc.session.home

  local out = m.run("printer")
  has("status shows the paper", out, "paper        10")
  has("...and the ink", out, "black ink    400")
  test("...and does not call a whole printer an older build", nil, out:find("older build", 1, true))

  out = m.run("printer", "test")
  has("the test page prints", out, "Test page printed")
  test("...on one sheet", 1, #log.sheets)
  has("...with its text", log.sheets[1] and log.sheets[1].text, "TOS PRINTER TEST")

  assert(m.fs.writeFile(home .. "/letter.txt", "Dear base,\nall is well."))
  out = m.run("printer", "file", home .. "/letter.txt")
  has("a file prints", out, "Printed 1 page(s)")
  test("...with its text and its name", "letter.txt: Dear base,\nall is well.",
    log.sheets[2] and log.sheets[2].title .. ": " .. log.sheets[2].text)
  out = m.run("printer", "preview", home .. "/letter.txt")
  has("a preview measures with the printer", out, "the attached printer's own metrics")

  log.paper = 0
  out = m.run("printer", "file", home .. "/letter.txt")
  has("an empty tray is refused before anything prints", out, "needs 1 sheets, 0 loaded")
  out = m.run("printer", "file", home .. "/letter.txt", "--force")
  has("...and forced, the printer's own words come back", out, "Please load Paper.")

  out = m.run("printer", "scan", home .. "/page.txt")
  has("a scan is saved", out, "Scanned 2 line(s)")
  test("...as it was read", "first line\nsecond line", m.raw(home .. "/page.txt"))
  m.run("printer", "tag", "Rex")
  test("a name tag prints", "Rex", log.tag)
end

print()
print("-- a path without a folder --")
do
  local block, log = printerBlock()
  local m = rig.machine({ components = { openprinter = block } })
  assert(m.install("modules/printer"))
  assert(m.fs.makeDirectory("/home/docs"))
  assert(m.fs.writeFile("/home/docs/letter.txt", "from the folder"))
  m.cwd = "/home/docs"
  has("a name is one in the folder the shell is in", m.run("printer", "file", "letter.txt"), "Printed 1 page(s)")
  has("...and that is what is printed", log.sheets[1] and log.sheets[1].text, "from the folder")
  has("...or previewed", m.run("printer", "preview", "letter.txt"), "printer's own metrics")
  has("...or written", m.run("printer", "scan", "page.txt"), "Scanned 2 line(s)")
  test("...there", "first line\nsecond line", m.raw("/home/docs/page.txt"))
  has("one that is not there is named in full", m.run("printer", "file", "../nope.txt"), "No such file: /home/nope.txt")
end

do
  -- On a TOS that cannot say which folder that is.
  local block = printerBlock()
  local m = rig.machine({ components = { openprinter = block }, session = "root", noFolder = true })
  assert(m.install("modules/printer"))
  assert(m.fs.writeFile("/root/letter.txt", "x"))
  has("a bare name is not looked for in /", m.run("printer", "file", "letter.txt"), "Give a full path")
  has("...nor previewed", m.run("printer", "preview", "letter.txt"), "Give a full path")
  has("...nor written there", m.run("printer", "scan", "page.txt"), "Give a full path")
  test("...and nothing is", nil, m.raw("/page.txt"))
end

print()
print("-- a flag's value, and a name in another alphabet --")
do
  local block, log = printerBlock()
  local m = rig.machine({ components = { openprinter = block } })
  assert(m.install("modules/printer"))
  local page = m.proc.session.home .. "/a.txt"
  assert(m.fs.writeFile(page, "one"))
  local function file(flag, what)
    local out, err = m.run("printer", what or "file", page, flag)
    return err and "it ended: " .. err or out
  end
  for _, flag in ipairs({ "--color", "--color=", "--color=-1", "--color=1e90", "--color=red" }) do
    has(flag .. " is told what a colour is", file(flag), "--color needs a colour")
  end
  for _, flag in ipairs({ "--copies", "--copies=0", "--copies=1e999", "--copies=two" }) do
    has(flag .. " is told what it needs", file(flag), "--copies needs a number")
    has("...in a preview too", file(flag, "preview"), "--copies needs a number")
  end
  test("none of them printed", 0, #log.sheets)
  file("--color=000080")
  test("six hex digits are a colour", 0x000080, log.color)
  file("--color=FF8800")
  test("...with a letter in them or not", 0xFF8800, log.color)
  file("--color=0x10")
  test("...and a number is one", 0x10, log.color)
  file("--title=" .. ("я"):rep(70))
  test("a long title keeps whole letters", ("я"):rep(64), log.sheets[#log.sheets].title)
  m.run("printer", "tag", "x" .. ("я"):rep(70))
  test("...and so does a name tag", "x" .. ("я"):rep(63), log.tag)
end

print()
print("-- a scan that does not fit --")
do
  local block = printerBlock()
  local m = rig.machine({ components = { openprinter = block } })
  assert(m.install("modules/printer"))
  local page = m.proc.session.home .. "/page.txt"
  assert(m.fs.writeFile(page, "an earlier scan"))
  has("a file that is there is not written over", m.run("printer", "scan", page), "Already exists: " .. page)
  test("...it is as it was", "an earlier scan", m.raw(page))
  m.disk.cap = m.disk.used() + 5
  has("it is refused", m.run("printer", "scan", page, "--force"), "Cannot write")
  test("...and the earlier one is still there", "an earlier scan", m.raw(page))
  -- A share whose answer was lost says 0 for its size, and is not full.
  m.disk.cap = 1024 * 1024
  m.disk.spaceTotal = rig.method(function() return 0 end)
  m.disk.spaceUsed = m.disk.spaceTotal
  has("a disk that cannot say how big it is still takes one", m.run("printer", "scan", page, "--force"), "Scanned 2 line(s)")
  test("...over the earlier one, as asked", "first line\nsecond line", m.raw(page))
end

print()
print(string.format("Results: %d passed, %d failed", passed, failed))
if failed > 0 then print("*** TESTS FAILED ***"); os.exit(1) end
print("All tests passed.")
