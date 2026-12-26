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
--- without a word, as Computronics does it. While it plays, the head moves on
--- by itself, so between two calls it is somewhere else.
local function tapeDrive(size)
  local d = { address = "7a9e0000-0000-4000-8000-000000000001", type = "tape_drive" }
  local t = { data = "", pos = 0, size = size or 65536 }
  local function def(name, f)
    d[name] = rig.method(function(...)
      if t.playing then t.pos = math.min(t.size, t.pos + 300) end
      return f(...)
    end)
  end
  def("isReady", function() return true end)
  def("getSize", function() return t.size end)
  def("getPosition", function() return t.pos end)
  def("getState", function() return t.playing and "PLAYING" or "STOPPED" end)
  def("getLabel", function() return "" end)
  def("setLabel", function() end)
  def("stop", function() t.playing = false; return true end)
  def("play", function() t.playing = true; return true end)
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

local function machine(size, noFolder)
  local d, t = tapeDrive(size)
  local m = rig.machine({ components = { tape_drive = d }, noFolder = noFolder })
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
print("-- a tape that is playing --")
do
  local m, t = machine()
  m.put("/notes.txt", "notes")
  m.put("/song.dfpwm", ("\85\170\1\2"):rep(500))
  t.put(("\85\170\1\2"):rep(10000))
  m.run("tape", "seek", "20000")
  m.run("tape", "play")
  local out = m.run("tape", "info")
  test("asking about it does not start the music again", true, t.playing and t.pos > 20000 or t.pos)
  has("...and it says what it did not look at", out, "not read while it plays")
  m.run("tape", "stop")
  m.run("tape", "seek", "20000")
  has("info on a stopped tape looks", m.run("tape", "info"), "raw data")
  test("...and puts the head back", 20000, t.pos)

  t.put("")
  m.run("tape", "store", m.home .. "/notes.txt")
  local archive = t.data
  m.run("tape", "play")
  out = m.run("tape", "load", m.home .. "/song.dfpwm")
  test("an archive that is played is still known for one", archive, t.data)
  has("...and the song is refused", out, "holds an archive of files")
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
print("-- a restore onto files that are there --")
do
  -- With no path it goes straight into your home, where a letter you have
  -- worked on since was replaced by the tape's copy without a word.
  local m = machine()
  m.put("/docs/letter.txt", "as stored")
  m.put("/docs/same.txt", "no change")
  m.put("/docs/sub/deep.txt", "deep, stored")
  m.run("tape", "store", m.home .. "/docs")
  m.put("/letter.txt", "worked on since")
  m.put("/same.txt", "no change")
  m.put("/sub/deep.txt", "deep, since")
  local out = m.run("tape", "restore")
  test("the tape's copy has the name", "as stored", m.raw(m.home .. "/letter.txt"))
  test("yours is beside it", "worked on since", m.raw(m.home .. "/letter.txt.before"))
  test("...in a folder too", "deep, since", m.raw(m.home .. "/sub/deep.txt.before"))
  has("...and it says so", out, "2 were there already and not the same")
  has("...by name", out, "/letter.txt.before")
  test("one that is the same is left alone", nil, m.raw(m.home .. "/same.txt.before"))
  has("...and counted", out, "Restored: 3 files")
  m.put("/letter.txt", "once more")
  m.run("tape", "restore")
  test("a second time keeps both of yours", "once more", m.raw(m.home .. "/letter.txt.before2"))
  test("...and the first", "worked on since", m.raw(m.home .. "/letter.txt.before"))
end

print()
print("-- a file named to be written --")
do
  local m, t = machine()
  -- The rig's stand-in has no more than the package manager needs.
  package.loaded["kernel.crypto"], package.loaded["kernel.vault"] = nil, nil
  t.put(("0123456789"):rep(100))
  m.put("/a.txt", "plain")
  m.put("/b.txt", "something else")
  local a, b = m.home .. "/a.txt", m.home .. "/b.txt"
  has("vault encrypt will not write over one", m.run("tape", "vault", "encrypt", a, b, "pw123456"), "Already exists: " .. b)
  m.run("tape", "vault", "encrypt", a, m.home .. "/a.enc", "pw123456")
  has("nor vault decrypt", m.run("tape", "vault", "decrypt", m.home .. "/a.enc", b, "pw123456"), "Already exists: " .. b)
  has("nor a raw read", m.run("tape", "raw", "read", "0", "10", b), "Already exists: " .. b)
  test("...so it is as it was", "something else", m.raw(b))
  m.run("tape", "vault", "encrypt", a, a, "pw123456")
  test("one encrypted where it is, by name, still is", true, (m.raw(a) or ""):sub(1, 7) == "TVAULT2")
end

print()
print("-- the head cannot leave the tape --")
do
  local m, t = machine(1000)
  has("past the end", m.run("tape", "seek", "5000"), "Tape head at byte 1000")
  has("before the start", m.run("tape", "seek", "-5"), "Tape head at byte 0")
  has("in between", m.run("tape", "seek", "10"), "Tape head at byte 10")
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
  m.put("/docs/x.txt", "from the folder")
  m.put("/docs/y.txt", "beside it")
  m.cwd = m.home .. "/docs"
  has("a name is one in the folder the shell is in", m.run("tape", "store", "x.txt"), "x.txt")
  has("...and that is what is stored", t.data, "from the folder")
  m.run("tape", "restore", "back")
  test("...and where it is restored to", "from the folder", m.raw(m.home .. "/docs/back/x.txt"))
  m.run("tape", "raw", "read", "0", "4", "x.bin")
  test("...a piece of the tape too", t.data:sub(1, 4), m.raw(m.home .. "/docs/x.bin"))
  m.run("tape", "raw", "write", "0", "y.txt")
  test("...and what is put on it raw", "beside it", t.data:sub(1, 9))
  m.run("tape", "load", "x.txt", "--overwrite")
  test("...or loaded", "from the folder", t.data:sub(1, 15))
  has("...or encrypted", m.run("tape", "vault", "encrypt", "none.txt", "../z.vlt", "pw"),
    "No such file: " .. m.home .. "/docs/none.txt")
end

do
  -- On a TOS that cannot say which folder that is.
  local m, t = machine(nil, true)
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
