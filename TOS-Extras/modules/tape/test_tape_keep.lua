-- ╔══════════════════════════════════════════════════════════════╗
-- ║  Regression Test: tape never costs you what was there         ║
-- ║                                                                ║
-- ║  `tape store` took any tape that did not begin with an         ║
-- ║  archive for an empty one, and wrote over an encrypted         ║
-- ║  archive, or a song, under "Done". Two folders with a file of  ║
-- ║  one name restored as one file, counted as two. `tape raw      ║
-- ║  read` said "Saved" whatever the disk answered. All through    ║
-- ║  the real package manager, sandbox and filesystem, with a      ║
-- ║  stand-in tape drive.                                          ║
-- ╚══════════════════════════════════════════════════════════════╝
-- Run: lua modules/tape/test_tape_keep.lua   (from TOS-Extras)

local passed, failed = 0, 0
local function test(name, expected, actual)
  if expected == actual then
    passed = passed + 1; print("  PASS: " .. name)
  else
    failed = failed + 1
    local function short(v) return (tostring(v):gsub("%s+", " "):sub(1, 200)) end
    print("  FAIL: " .. name .. "  (expected " .. short(expected) .. ", got " .. short(actual) .. ")")
  end
end
local function has(name, text, sub)
  test(name .. "  [" .. sub .. "]", true, tostring(text):find(sub, 1, true) ~= nil or text)
end

local base = ((arg and arg[0]) or "modules/tape/x"):gsub("[^/\\]*$", "")
local ROOT = base .. "../../"
local rig = dofile(ROOT .. "build/rig.lua")(ROOT)

--- A drive with a blank tape in it. What is written past the end is lost
--- without a word, as Computronics does it.
local function tapeDrive(size)
  local d = { address = "7a9e0000-0000-4000-8000-000000000001", type = "tape_drive" }
  local t = { data = "", pos = 0, size = size or 65536 }
  local function def(name, f) d[name] = rig.method(f) end
  def("isReady", function() return true end)
  def("getSize", function() return t.size end)
  def("getPosition", function() return t.pos end)
  def("getState", function() return "STOPPED" end)
  def("getLabel", function() return "" end)
  def("setLabel", function() end)
  def("stop", function() return true end)
  def("play", function() return true end)
  def("isEnd", function() return t.pos >= t.size end)
  def("seek", function(n)
    local want = math.max(0, math.min(t.size, t.pos + n))
    local moved = want - t.pos
    t.pos = want
    return moved
  end)
  local function fill(n) if #t.data < n then t.data = t.data .. ("\0"):rep(n - #t.data) end end
  def("read", function(n)
    n = math.min(n or 1, t.size - t.pos)
    fill(t.pos + n)
    local out = t.data:sub(t.pos + 1, t.pos + n)
    t.pos = t.pos + n
    return out
  end)
  def("write", function(s)
    s = s:sub(1, t.size - t.pos)
    fill(t.pos)
    t.data = t.data:sub(1, t.pos) .. s .. t.data:sub(t.pos + #s + 1)
    t.pos = t.pos + #s
  end)
  function t.put(s) t.data, t.pos = s, 0 end
  return d, t
end

local function machine(size)
  local d, t = tapeDrive(size)
  local m = rig.machine({ components = { tape_drive = d } })
  assert(m.install("modules/tape"))
  m.home = m.proc.session.home
  function m.put(p, s)
    m.fs.makeDirectory((m.home .. p):match("^(.*)/"))
    assert(m.fs.writeFile(m.home .. p, s))
  end
  return m, t
end

print("=== what was there stays there ===")
print()
print("-- storing onto a tape that is not an archive --")
do
  local m, t = machine()
  m.put("/notes.txt", "notes")
  local locked = "TVAULT2\0" .. ("\1\2\3\4"):rep(200)
  t.put(locked)
  local out = m.run("tape", "store", m.home .. "/notes.txt")
  test("an encrypted archive is not written over", locked, t.data:sub(1, #locked))
  has("...and it says why", out, "is encrypted")
  has("...and what to do", out, "tape decrypt")
  has("restore says it too, not 'bad magic'", m.run("tape", "restore", m.home .. "/back"), "is encrypted")
  has("...and list", m.run("tape", "list"), "is encrypted")
  has("...and info", m.run("tape", "info"), "Encrypted")

  local song = ("\85\170\1\2"):rep(500)
  t.put(song)
  out = m.run("tape", "store", m.home .. "/notes.txt")
  test("nor is a song", song, t.data:sub(1, #song))
  has("...and it says why", out, "not a TOS archive")
  has("...and names the way past it", out, "--overwrite")
  t.put(("\0"):rep(900) .. song)
  m.run("tape", "store", m.home .. "/notes.txt")
  test("nor one that begins with silence", ("\0"):rep(900) .. song, t.data:sub(1, 900 + #song))
  out = m.run("tape", "store", m.home .. "/notes.txt", "--overwrite")
  has("--overwrite replaces it", out, "Done: 1 files")
  has("...for good", m.run("tape", "list"), "notes.txt")

  t.put("")
  has("a blank tape needs no flag", m.run("tape", "store", m.home .. "/notes.txt"), "Done: 1 files")
  m.run("tape", "erase")
  has("nor does one that was erased", m.run("tape", "store", m.home .. "/notes.txt"), "Done: 1 files")
end

print()
print("-- an archive whose end was never written --")
do
  -- A power cut during a store: the entries are there, the end marker is not.
  local m, t = machine()
  m.put("/one.txt", "first file")
  m.put("/two.txt", "second file")
  m.run("tape", "store", m.home .. "/one.txt")
  t.put((t.data:gsub("TOS\0", "\0\0\0\0")))
  m.run("tape", "store", m.home .. "/two.txt")
  local out = m.run("tape", "restore", m.home .. "/back")
  test("storing after it leaves its last file whole", "first file", m.raw(m.home .. "/back/one.txt"))
  test("...and adds the new one", "second file", m.raw(m.home .. "/back/two.txt"))
  has("...both counted", out, "Restored: 2 files")
end

print()
print("-- two files of one name on a tape --")
do
  local m = machine()
  m.put("/alice/notes.txt", "from alice")
  m.put("/bobby/notes.txt", "from bobby")
  m.put("/alice/same.txt", "alike"); m.put("/bobby/same.txt", "alike")
  m.run("tape", "store", m.home .. "/alice")
  local out = m.run("tape", "store", m.home .. "/bobby")
  has("the store says so", out, "2 of these names are already on this tape")
  out = m.run("tape", "restore", m.home .. "/back")
  test("the restore gives the name to the newer", "from bobby", m.raw(m.home .. "/back/notes.txt"))
  test("...and keeps the older beside it", "from alice", m.raw(m.home .. "/back/notes.txt.older"))
  has("...and says so", out, "notes.txt.older")
  test("...with one copy of a file that is the same in both", nil, m.raw(m.home .. "/back/same.txt.older"))
  test("...which is there", "alike", m.raw(m.home .. "/back/same.txt"))

  -- A restore over files that were there before is what was asked for.
  m.put("/back/notes.txt", "edited since")
  m.run("tape", "store", m.home .. "/alice", "--overwrite")
  m.run("tape", "restore", m.home .. "/back")
  test("a file from before the restore is replaced", "from alice", m.raw(m.home .. "/back/notes.txt"))
end

print()
print("-- loading music --")
do
  local m, t = machine()
  m.put("/song.dfpwm", ("\85\170"):rep(100))
  m.put("/song2.dfpwm", ("\1\2"):rep(100))
  m.put("/notes.txt", "notes")
  m.run("tape", "load", m.home .. "/song.dfpwm")
  has("one song replaces another", m.run("tape", "load", m.home .. "/song2.dfpwm"), "Loaded")
  m.run("tape", "store", m.home .. "/notes.txt", "--overwrite")
  has("but not an archive of files", m.run("tape", "load", m.home .. "/song.dfpwm"), "nothing was loaded")
  has("...which is still there", m.run("tape", "list"), "notes.txt")
  has("...unless it is told to", m.run("tape", "load", m.home .. "/song.dfpwm", "--overwrite"), "Loaded")
end

print()
print("-- a restore that does not fit --")
do
  local m = machine()
  m.put("/docs/big.txt", ("new"):rep(2000))
  m.run("tape", "store", m.home .. "/docs")
  m.put("/docs/big.txt", "the old copy")
  m.disk.cap = m.disk.used() + 100
  local out = m.run("tape", "restore", m.home .. "/docs")
  has("it is said", out, "1 NOT restored: not enough room")
  test("...and the file it would have replaced is whole", "the old copy", m.raw(m.home .. "/docs/big.txt"))
  -- A share whose answer was lost says 0 for its size, and is not full.
  m.disk.cap = 4 * 1024 * 1024
  m.disk.spaceTotal = rig.method(function() return 0 end)
  m.disk.spaceUsed = m.disk.spaceTotal
  m.run("tape", "restore", m.home .. "/docs")
  test("a disk that cannot say how big it is still takes a restore", ("new"):rep(2000), m.raw(m.home .. "/docs/big.txt"))
end

print()
print("-- raw reads --")
do
  local m, t = machine()
  t.put(("0123456789"):rep(1000))
  local out = m.run("tape", "raw", "read", "10", "5000", m.home .. "/part.bin")
  has("a raw read saves", out, "Saved")
  test("...those bytes", ("0123456789"):rep(500), m.raw(m.home .. "/part.bin"))
  m.put("/part.bin", "older")
  m.disk.cap = m.disk.used() + 600
  out = m.run("tape", "raw", "read", "0", "5000", m.home .. "/part.bin")
  test("one that does not fit is not called saved", nil, out:find("Saved", 1, true))
  has("...but refused", out, "not enough room")
  test("...before it empties the file", "older", m.raw(m.home .. "/part.bin"))
end

print()
print("-- a tape that is too short --")
do
  local m, t = machine(4096)
  m.put("/a.bin", ("x"):rep(3000))
  local out = m.run("tape", "raw", "write", "2000", m.home .. "/a.bin")
  has("a raw write past the end is refused", out, "does not fit")
  test("...with nothing written", "", (t.data:gsub("%z", "")))
  m.run("tape", "store", m.home .. "/a.bin")
  m.put("/b.bin", ("y"):rep(3000))
  out = m.run("tape", "store", m.home .. "/b.bin")
  has("a store that cannot fit says what is not there", out, "1 file(s) NOT on the tape")
  has("...by name", out, "b.bin")
end

print()
print("-- a path without a folder --")
do
  local m, t = machine()
  m.put("/x.txt", "x")
  for _, c in ipairs({ { "store", "x.txt" }, { "restore", "back" }, { "load", "x.txt" },
                       { "raw", "read", "0", "10", "x.bin" }, { "raw", "write", "0", "x.txt" },
                       { "vault", "encrypt", "x.txt", "y.txt", "pw" } }) do
    has("tape " .. table.concat(c, " ") .. " asks for the whole path", m.run("tape", table.unpack(c)), "Give a full path")
  end
  test("...and nothing is written in /", nil, m.raw("/x.bin"))
end

print()
print("-- a folder the user may not read --")
do
  local m = machine()
  m.fs.makeDirectory("/var/pkg/secrets")
  assert(m.fs.writeFile("/var/pkg/secrets/key", "k"))
  assert(m.fs.writeFile("/var/pkg/open.txt", "o"))
  m.proc.session = m.alice
  local out = m.run("tape", "store", "/var/pkg")
  has("a folder that cannot be listed is named", out, "NOT on the tape")
  has("...by its path", out, "secrets  (")
end

print()
print(string.format("Results: %d passed, %d failed", passed, failed))
if failed > 0 then print("*** TESTS FAILED ***"); os.exit(1) end
print("All tests passed.")
