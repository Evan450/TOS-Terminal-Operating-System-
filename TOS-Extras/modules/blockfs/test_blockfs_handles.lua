-- ╔══════════════════════════════════════════════════════════════╗
-- ║  Regression Test: TBFS with one file open more than once      ║
-- ║                                                                ║
-- ║  Every open() made its own copy of the file's record, and      ║
-- ║  each write put that copy back on the drive. So a file         ║
-- ║  deleted while a program still wrote it came back to life on   ║
-- ║  top of whatever had been given its blocks since, and two      ║
-- ║  programs appending to one log lost each other's lines. An     ║
-- ║  open file has one record now, and a deleted one goes when     ║
-- ║  the last program closes it. The drive is a stand-in; the      ║
-- ║  last section goes through the real kernel.fs.                 ║
-- ╚══════════════════════════════════════════════════════════════╝
-- Run: lua modules/blockfs/test_blockfs_handles.lua   (from TOS-Extras)

local passed, failed = 0, 0
local function test(name, expected, actual)
  if expected == actual then
    passed = passed + 1; print("  PASS: " .. name)
  else
    failed = failed + 1
    local function short(v) return (tostring(v):sub(1, 90)) end
    print("  FAIL: " .. name .. "  (expected " .. short(expected) .. ", got " .. short(actual) .. ")")
  end
end

local base = ((arg and arg[0]) or "modules/blockfs/x"):gsub("[^/\\]*$", "")
local ROOT = base .. "../../"
package.path = base .. "usr/lib/?.lua;" .. package.path      -- blockfs.repair
local B = dofile(base .. "usr/lib/blockfs.lua")

local function drive(kb)
  local s = {}
  return { address = "d1", getSectorSize = function() return 512 end,
    getCapacity = function() return kb * 1024 end,
    readSector = function(i) return s[i] or ("\0"):rep(512) end,
    writeSector = function(i, d) s[i] = d end }
end
local function volume()
  local d = drive(256)
  assert(B.format(d, { label = "x" }))
  return B.mount(d), d
end
local function put(P, path, data)
  local h = assert(P.open(path, "w"))
  assert(P.write(h, data)); P.close(h)
end
local function rest(P, h)
  local t = {}
  while true do local c = P.read(h, 700); if not c then break end; t[#t + 1] = c end
  return table.concat(t)
end
local function get(P, path)
  local h = P.open(path, "r")
  if not h then return nil end
  local all = rest(P, h); P.close(h)
  return all
end
--- nil when the volume is sound, or what is wrong with it.
local function wrong(d)
  local r = B.check(d)
  return r.problems[1]
end

print("=== one file, open more than once ===")
print()
print("-- deleted while a program writes it --")
do
  local P, d = volume()
  local before = P.spaceUsed()
  local h = P.open("/download.bin", "w")
  P.write(h, ("D"):rep(1000))
  test("it can be deleted", true, P.remove("/download.bin"))
  test("...and is gone", false, P.exists("/download.bin"))
  put(P, "/notes.txt", ("N"):rep(2000))
  test("the program can go on writing", true, P.write(h, ("D"):rep(3000)))
  test("a file made since is untouched", ("N"):rep(2000), get(P, "/notes.txt"))
  P.close(h)
  test("...after the close as well", ("N"):rep(2000), get(P, "/notes.txt"))
  P.remove("/notes.txt")
  test("and the room is given back", before, P.spaceUsed())
  P.unmount()
  test("the volume is sound", nil, wrong(d))
end

print()
print("-- replaced while a program reads it --")
do
  local P, d = volume()
  local old, new = ("old "):rep(600), ("new "):rep(600)
  put(P, "/list.txt", old)
  local h = P.open("/list.txt", "r")
  local first = P.read(h, 100)
  put(P, "/list.tmp", new)
  test("the new one takes the name", true, P.rename("/list.tmp", "/list.txt"))
  local f = P.open("/other.txt", "w")           -- every free block is used again
  while P.write(f, ("x"):rep(512)) do end
  P.close(f)
  test("the reader gets the whole of the file it opened", old, first .. rest(P, h))
  P.close(h)
  test("anyone who opens it now gets the new one", new, get(P, "/list.txt"))
  P.unmount()
  test("the volume is sound", nil, wrong(d))
end

print()
print("-- two programs, one log --")
do
  local P, d = volume()
  local a, b = P.open("/log", "a"), P.open("/log", "a")
  P.write(a, ("a"):rep(600)); P.write(b, ("b"):rep(100)); P.write(a, "c")
  P.close(a); P.close(b)
  test("every line is there, in order", ("a"):rep(600) .. ("b"):rep(100) .. "c", get(P, "/log"))
  P.unmount()
  test("the volume is sound", nil, wrong(d))
end

print()
print("-- emptied under a program that has it open --")
do
  local P, d = volume()
  local a = P.open("/f", "w")
  P.write(a, ("a"):rep(1500))
  local b = P.open("/f", "w")
  P.write(b, "bb")
  test("both see one length", 2, P.seek(a, "end", 0))
  P.write(a, "aa")
  P.close(a); P.close(b)
  test("both writes are in it", "bbaa", get(P, "/f"))
  P.unmount()
  test("the volume is sound", nil, wrong(d))
end

print()
print("-- a deleted file nobody closed --")
do
  local P, d = volume()
  local before = P.spaceUsed()
  P.write(P.open("/f", "w"), ("f"):rep(5000))
  P.remove("/f")
  P.unmount()
  test("goes when the volume is unmounted", nil, wrong(d))
  P = B.mount(d)
  test("...with its room", before, P.spaceUsed())

  -- The power goes instead.
  P.write(P.open("/g", "w"), ("g"):rep(5000))
  P.remove("/g")
  test("after a power cut, a check names it", true,
    table.concat(B.check(d).problems, "|"):find("deleted while it was open", 1, true) ~= nil)
  B.check(d, { repair = true })
  test("...and a repair frees it", nil, wrong(d))
  P = B.mount(d)
  test("...with its room", before, P.spaceUsed())
end

print()
print("-- a folder in the way --")
do
  local P = volume()
  P.makeDirectory("/docs")
  put(P, "/docs/a.txt", "a")
  put(P, "/b.txt", "b")
  test("a file does not take a folder's name", false, P.rename("/b.txt", "/docs"))
  test("...so what is in it stays", "a", get(P, "/docs/a.txt"))
  test("...and so does the file", "b", get(P, "/b.txt"))
end

print()
print("-- through kernel.fs --")
do
  local rig = dofile(ROOT .. "build/rig.lua")(ROOT)
  local m = rig.machine({})
  local P, d = volume()
  m.fs.makeDirectory("/mnt/raw")
  assert(m.fs.mount("/mnt/raw", P))
  local h = assert(m.fs.open("/mnt/raw/download.bin", "w"))
  h:write(("D"):rep(1000))
  assert(m.fs.remove("/mnt/raw/download.bin"))
  assert(m.fs.writeFile("/mnt/raw/notes.txt", ("N"):rep(2000)))
  h:write(("D"):rep(3000)); h:close()
  test("a file made since is untouched", ("N"):rep(2000), m.fs.readFile("/mnt/raw/notes.txt"))
  assert(m.fs.writeFileAtomic("/mnt/raw/notes.txt", "short"))
  test("a whole-file save replaces it", "short", m.fs.readFile("/mnt/raw/notes.txt"))
  assert(m.fs.unmount("/mnt/raw"))
  test("the volume is sound", nil, wrong(d))
end

print()
print(string.format("Results: %d passed, %d failed", passed, failed))
if failed > 0 then print("*** TESTS FAILED ***"); os.exit(1) end
print("All tests passed.")
