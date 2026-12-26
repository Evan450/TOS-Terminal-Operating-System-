-- ╔══════════════════════════════════════════════════════════════╗
-- ║  Regression Test: files and the terminal, as OpenOS has them    ║
-- ║                                                                ║
-- ║  The compatibility layer answered an OpenOS program wrongly in  ║
-- ║  several small ways, each of which a program takes as fact:     ║
-- ║   * io.write on a full disk said it had written;                ║
-- ║   * every disk was read-only, by filesystem.get().isReadOnly(); ║
-- ║   * read("*all"), ("*line"), ("*L"), ("*number") gave nil, and  ║
-- ║     so did every format after the first;                        ║
-- ║   * seek("cur") was off by whatever had been read ahead;        ║
-- ║   * a number across a read's boundary came back as two;         ║
-- ║   * lines(format) gave lines whatever was asked;                ║
-- ║   * term.read had no newline, and term.write counted bytes.     ║
-- ║                                                                ║
-- ║  Drives the REAL compat.io, buffer, term and filesystem, over   ║
-- ║  the real kernel.fs and a disk with a size. OpenOS 1.7's own    ║
-- ║  lib/buffer.lua, lib/term.lua and lib/filesystem.lua are what   ║
-- ║  the answers are taken from.                                    ║
-- ╚══════════════════════════════════════════════════════════════╝
-- Run: lua usr/lib/tests/test_compat_streams.lua   (from TOS-Dev)

local passed, failed = 0, 0
local function eq(name, expected, actual)
  if expected == actual then passed = passed + 1; print("  PASS: " .. name)
  else
    failed = failed + 1
    print("  FAIL: " .. name .. "  (expected " .. string.format("%q", tostring(expected))
      .. ", got " .. string.format("%q", tostring(actual)) .. ")")
  end
end

package.path = "tos/?.lua;tos/?/init.lua;" .. package.path

-- ── A disk that behaves as OpenComputers' does ──────────────────────
local CAP = 20000
local function newDisk(addr, readOnly)
  local d = { address = addr, type = "filesystem", files = {}, dirs = { ["/"] = true } }
  local handles, nextH = {}, 1
  local function used() local n = 0 for _, s in pairs(d.files) do n = n + #s end return n end
  d.exists = function(p) return d.files[p] ~= nil or d.dirs[p] == true end
  d.isDirectory = function(p) return d.dirs[p] == true end
  d.makeDirectory = function(p) d.dirs[p] = true return true end
  d.list = function() return {} end
  d.size = function(p) return d.files[p] and #d.files[p] or 0 end
  d.lastModified = function() return 0 end
  d.spaceTotal = function() return CAP end
  d.spaceUsed = used
  d.isReadOnly = function() return readOnly == true end
  d.getLabel = function() return addr end
  d.remove = function(p) d.files[p] = nil return true end
  d.rename = function(a, b) d.files[b], d.files[a] = d.files[a], nil return true end
  d.open = function(p, mode)
    if mode:sub(1, 1) == "r" and not d.files[p] then return nil, p end
    if mode:sub(1, 1) == "w" then d.files[p] = "" end
    local id = nextH; nextH = nextH + 1
    handles[id] = { p = p, at = mode:sub(1, 1) == "a" and #(d.files[p] or "") or 0 }
    if not d.files[p] then d.files[p] = "" end
    return id
  end
  d.read = function(id, n)
    local h = handles[id]
    local s = d.files[h.p]:sub(h.at + 1, h.at + math.min(n, 2048))   -- OC's buffer size
    if s == "" then return nil end
    h.at = h.at + #s
    return s
  end
  d.write = function(id, data)
    local h = handles[id]
    if used() + #data > CAP then return nil, "not enough space" end
    local s = d.files[h.p]
    d.files[h.p] = s:sub(1, h.at) .. data .. s:sub(h.at + #data + 1)
    h.at = h.at + #data
    return true
  end
  d.seek = function(id, whence, off)
    local h = handles[id]
    local base = whence == "cur" and h.at or whence == "end" and #d.files[h.p] or 0
    if base + off < 0 then error("Invalid argument", 0) end
    h.at = base + off
    return h.at
  end
  d.close = function(id) handles[id] = nil return true end
  return d
end
local disks = { boot = newDisk("boot"), rom = newDisk("rom", true) }

local signals = {}
package.loaded["computer"] = {
  uptime = function() return 0 end, freeMemory = function() return 1e6 end,
  totalMemory = function() return 2e6 end, address = function() return "pc" end,
  pushSignal = function() end, beep = function() end,
  pullSignal = function() return table.unpack(table.remove(signals, 1) or {}) end,
}
package.loaded["component"] = {
  list = function() return function() end end,
  proxy = function(a) return disks[a] end,
  type = function(a) return disks[a] and "filesystem" or nil end,
  isAvailable = function() return false end,
}
-- The glass: a grid of characters, so what is on it can be read back.
local W, H, glass, scrolled = 40, 10, {}, 0
local function wipe() for y = 1, H do glass[y] = {} for x = 1, W do glass[y][x] = " " end end end
wipe()
package.loaded["kernel.display"] = {
  getSize = function() return W, H end,
  set = function(x, y, s)
    for ch in s:gmatch("[%z\1-\127\194-\244][\128-\191]*") do
      if glass[y] and glass[y][x] then glass[y][x] = ch end
      x = x + 1
    end
  end,
  fill = function(x, y, w, h, ch)
    for r = y, y + h - 1 do for c = x, x + w - 1 do
      if glass[r] and glass[r][c] then glass[r][c] = ch end
    end end
  end,
  clear = wipe,
  scrollUp = function()
    scrolled = scrolled + 1
    table.remove(glass, 1)
    glass[H] = {} for x = 1, W do glass[H][x] = " " end
  end,
  getGpu = function() return nil end, invalidateColors = function() end,
}
local function row(y) return (table.concat(glass[y]):gsub("%s+$", "")) end
package.loaded["kernel.screen"] = { callerSeat = function() return nil end, invalidateAll = function() end }

local kfs = require("kernel.fs")
kfs.init(disks.boot)
kfs.mount("/mnt/rom", disks.rom)
_G._TOS = { fs = kfs, securefs = setmetatable(
  { forSession = function() return kfs end }, { __index = kfs }) }

local io2  = require("compat.io")
local term = require("compat.term")
local cfs  = require("compat.filesystem")

local function file(text) disks.boot.files["/t.txt"] = text; return assert(io2.open("/t.txt")) end

print("=== reading ===")
local TEXT = "one\ntwo\nthree\n4 5\n"
eq("read(\"*all\")", TEXT, file(TEXT):read("*all"))
eq("read(\"a\")", TEXT, file(TEXT):read("a"))
eq("read(\"*line\")", "one", file(TEXT):read("*line"))
eq("read(\"*L\") keeps the newline", "one\n", file(TEXT):read("*L"))
do
  local a, b, c = file(TEXT):read("*l", 2, "*L")
  eq("several formats in one read: a line", "one", a)
  eq("...two bytes", "tw", b)
  eq("...and the rest of that line", "o\n", c)
end
do
  local f = file("12 -3.5 0x1F x")
  local a, b, c, d = f:read("*number", "n", "*n", "*n")
  eq("read(\"*number\")", 12, a)
  eq("...with a sign and a point", -3.5, b)
  eq("...in hex", 31, c)
  eq("...and nil at what is not one", nil, d)
end
do
  -- OpenComputers hands a file over 2048 bytes at a time.
  local nums = {}
  for i = 1, 600 do nums[i] = tostring(100000 + i) end
  local f, wrong = file(table.concat(nums, "\n")), 0
  for i = 1, 600 do if f:read("*n") ~= 100000 + i then wrong = wrong + 1 end end
  eq("600 numbers over several reads, none cut in two", 0, wrong)
end
eq("a line that ends in CR LF ends there", "a|b",
  (function() local f = file("a\r\nb\r\n"); return f:read() .. "|" .. f:read() end)())
do
  local f = file("")
  eq("read(0) at the end of the file is nil", nil, f:read(0))
  f = file("x")
  eq("...and an empty string before it", "", f:read(0))
end
eq("a format there is no such thing as is an error", false,
  (pcall(function() file(TEXT):read("*q") end)))

print("=== seeking ===")
do
  local f = file(TEXT)
  eq("four bytes", "one\n", f:read(4))
  eq("seek(\"cur\") is where the program is", 4, f:seek("cur"))
  eq("...as is seek() alone", 4, f:seek())
  eq("...and it has not moved", "two", f:read("*l"))
  eq("a step forward from there", 9, f:seek("cur", 1))
  eq("...lands there", "hree", f:read("*l"))
  eq("seek(\"set\")", 0, f:seek("set"))
  eq("...starts again", "one", f:read("*l"))
  eq("seek(\"end\") is the size", #TEXT, f:seek("end"))
end

print("=== lines ===")
do
  disks.boot.files["/t.txt"] = "ab\ncd\n"
  local got = {}
  for s in io2.lines("/t.txt", "*L") do got[#got + 1] = s end
  eq("io.lines(path, \"*L\")", "ab\n|cd\n", table.concat(got, "|"))
  got = {}
  for a, b in io2.lines("/t.txt", 1, 1) do got[#got + 1] = a .. "." .. b end
  eq("io.lines(path, 1, 1)", "a.b|\n.c|d.\n", table.concat(got, "|"))
  got = {}
  for s in file("ab\ncd\n"):lines(3) do got[#got + 1] = s end
  eq("file:lines(3)", "ab\n|cd\n", table.concat(got, "|"))
end

print("=== writing ===")
do
  local f = assert(io2.open("/big.txt", "w"))
  local ok, why
  for _ = 1, 30 do
    ok, why = f:write(string.rep("x", 1000))
    if not ok then break end
  end
  f:close()
  eq("a write that did not fit is not a write", nil, ok)
  eq("...and it says why", "not enough space", why)
  io2.output(assert(io2.open("/more.txt", "w")))
  ok, why = io2.write(string.rep("y", CAP))
  eq("io.write too", "not enough space", why)
  io2.output(io2.stdout)
  eq("reading a file open for writing is refused, not a crash", nil,
    (assert(io2.open("/w.txt", "w")):read("*a")))
  -- A share holds the last block back until the file is closed, so that is
  -- where a full disk on the other machine is heard of.
  local realClose = disks.boot.close
  local late = assert(io2.open("/late.txt", "w"))
  late:write("the end")
  disks.boot.close = function(id) realClose(id) return nil, "not enough space" end
  ok, why = late:close()
  disks.boot.close = realClose
  eq("a close that could not finish the file is not a close", nil, ok)
  eq("...and it says why", "not enough space", why)
  eq("a good one still answers true", true, (assert(io2.open("/late.txt", "w")):close()))
  disks.boot.files["/late.txt"] = nil
  eq("setvbuf is there to call", true, (pcall(function() io2.stdout:setvbuf("no") end)))
  local r = io2.write("")
  eq("a write to the terminal is a write", true, r ~= nil)
  disks.boot.files["/big.txt"], disks.boot.files["/more.txt"] = nil, nil
end

print("=== which disks can be written ===")
eq("the boot disk is not read-only", false, cfs.get("/x").isReadOnly())
eq("a read-only disk is", true, cfs.get("/mnt/rom/x").isReadOnly())

print("=== the terminal ===")
local function key(ch, code) return { "key_down", "kb", ch, code or 0, "me" } end
local ENTER = key(13, 28)
do
  signals = { key(104), key(105), ENTER }
  term.setCursor(1, 2)
  eq("term.read ends its line with a newline", "hi\n", term.read())
  signals = { key(104), key(105), ENTER }
  eq("...with dobreak off too", "hi\n", term.read(nil, false))
  signals = { key(104), key(105), ENTER }
  eq("...and io.read has none", "hi", io2.read())
  signals = { key(104), { "clipboard", "kb", "ey\nnext", "me" } }
  eq("a paste ends at its first line", "hey\n", term.read())
end
do
  wipe()
  term.setCursor(1, 1)
  term.write("caf\xC3\xA9!")
  eq("a letter outside ASCII takes one cell", 6, (term.getCursor()))
  eq("...and is whole on the screen", "caf\xC3\xA9!", row(1))
  term.write("?")
  eq("...with what follows beside it", "caf\xC3\xA9!?", row(1))
  term.setCursor(1, 3)
  signals = { key(0xE9), key(97), key(8, 14), key(98), ENTER }
  eq("one can be typed, and rubbed out by the letter", "\xC3\xA9b\n", term.read())
  eq("...and is echoed", "\xC3\xA9b", row(3))
end
do
  wipe()
  scrolled = 0
  term.setCursor(1, H)
  term.write("Name? ")
  signals = { key(104), ENTER }
  term.read()
  eq("Enter on the last row moves the screen up", 1, scrolled)
  local _, y = term.getCursor()
  eq("...and the cursor stays on it", H, y)
  term.write("after")
  eq("...so what is written next is seen", "after", row(H))
  eq("...below the question", "Name? h", row(H - 1))
end

print("=== a program and its terminal ===")
do
  local sandbox = require("kernel.sandbox")
  local out, asked = {}, 0
  local function program()
    out, asked = {}, 0
    return sandbox.build({
      name = "/p.lua", caps = { ["fs.read"] = true, ["compat.io"] = true },
      session = { user = "me", tier = 1 },
      stdout = function(l) out[#out + 1] = l end,
      --! What the command line does: print the question, and put the cursor
      --! on its own input row.
      beforeRead = function(partial)
        asked = asked + 1
        if partial ~= "" then out[#out + 1] = partial end
        term.setCursor(1, 9)
      end,
    })
  end
  wipe()
  term.setCursor(1, 1)
  local env = program()
  local t = env.require("term")
  t.write("Name? ")
  env.print("(a hint)")
  eq("term.write and print share the program's output", "Name? (a hint)", out[1])
  eq("...and nothing went over what was on the screen", "", row(1))
  signals = { key(104), ENTER }
  t.write("Again? ")
  t.read()
  eq("a question is out before the read", "Again? ", out[2])
  eq("...and is typed where the runner says", "h", row(9))

  env = program()
  t = env.require("term")
  wipe()
  t.clear()
  t.setCursor(1, 4)
  t.write("Q1? ")
  signals = { key(104), ENTER }
  t.read()
  eq("a program that has the screen writes on it", "Q1? h", row(4))
  eq("...and is not moved to the shell's row", 0, asked)
end

_G._TOS = nil
print(string.format("\nResults: %d passed, %d failed", passed, failed))
if failed > 0 then print("*** TESTS FAILED ***"); os.exit(1) end
print("All tests passed.")
