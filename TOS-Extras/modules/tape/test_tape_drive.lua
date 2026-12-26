-- ╔══════════════════════════════════════════════════════════════╗
-- ║  Regression Test: tape and the drive as it is                 ║
-- ║                                                                ║
-- ║  The stand-in drive here does what Computronics' bytecode      ║
-- ║  does (TapeStorage, TileTapeDrive): a write answers nothing,   ║
-- ║  with a tape in or without; a read always gives the bytes it   ║
-- ║  was asked for, zeros past the end; the head stops one short   ║
-- ║  of the end, and no block reaches the last byte. So a tape     ║
-- ║  taken out half way was "Done", and a raw read past the end    ║
-- ║  never ended. And a file goes through in pieces: whole, one    ║
-- ║  of 300 KB did not fit in the memory of a 2 MB machine.        ║
-- ╚══════════════════════════════════════════════════════════════╝
-- Run: lua modules/tape/test_tape_drive.lua   (from TOS-Extras)

local passed, failed = 0, 0
local function test(name, expected, actual)
  if expected == actual then
    passed = passed + 1; print("  PASS: " .. name)
  else
    failed = failed + 1
    local function short(v) return (tostring(v):gsub("[%s%c]+", " "):sub(1, 200)) end
    print("  FAIL: " .. name .. "  (expected " .. short(expected) .. ", got " .. short(actual) .. ")")
  end
end
local function has(name, text, sub)
  test(name .. "  [" .. sub .. "]", true, tostring(text):find(sub, 1, true) ~= nil or text)
end
local function hasNot(name, text, sub)
  test(name .. "  [no " .. sub .. "]", true, tostring(text):find(sub, 1, true) == nil or text)
end

local base = ((arg and arg[0]) or "modules/tape/x"):gsub("[^/\\]*$", "")
local ROOT = base .. "../../"
local rig = dofile(ROOT .. "build/rig.lua")(ROOT)

local newTape = rig.newTape

local BIG = 100000
local function noise(n, seed)
  local out, x = {}, seed or 7
  for i = 1, n do x = (x * 1103515245 + 12345) % 2147483648; out[i] = string.char(x // 65536 % 256) end
  return table.concat(out)
end

local function machine(size)
  local d, t = rig.tapeDrive()
  t.tape = newTape(size or 1048576)
  local m = rig.machine({ components = { tape_drive = d } })
  assert(m.install("modules/tape"))
  m.home = m.proc.session.home
  function m.put(p, s)
    m.fs.makeDirectory((m.home .. p):match("^(.*)/"))
    assert(m.fs.writeFile(m.home .. p, s))
  end
  -- The longest string that a program was handed of a file, or gave to one.
  m.longest = 0
  local realRead, realWrite = m.fs.readFile, m.fs.writeFile
  m.fs.readFile = function(p, ...)
    local data, why = realRead(p, ...)
    if p:find(m.home, 1, true) == 1 and data then m.longest = math.max(m.longest, #data) end
    return data, why
  end
  m.fs.writeFile = function(p, data, ...)
    if p:find(m.home, 1, true) == 1 then m.longest = math.max(m.longest, #data) end
    return realWrite(p, data, ...)
  end
  function m.reset() t.writes, t.reads, t.pullWrite, t.pullRead, m.longest = 0, 0, nil, nil, 0 end
  return m, t
end

print("=== tape and the drive as it is ===")
print()
print("-- a big file goes through in pieces --")
local big = noise(BIG)
do
  local m, t = machine()
  m.put("/docs/big.bin", big); m.put("/docs/small.txt", "small"); m.put("/docs/zero.txt", "")
  m.reset()
  has("a folder with a big file in it is stored", m.run("tape", "store", m.home .. "/docs"), "Done: 3 files")
  m.run("tape", "restore", m.home .. "/back")
  test("...and restored, byte for byte", true, m.raw(m.home .. "/back/big.bin") == big)
  test("...the small one too", "small", m.raw(m.home .. "/back/small.txt"))
  test("...and the empty one", "", m.raw(m.home .. "/back/zero.txt"))
  has("again onto the same files, nothing is copied aside", m.run("tape", "restore", m.home .. "/back"), "Restored: 3 files")
  test("...so there is no second one", nil, m.raw(m.home .. "/back/big.bin.before"))
  m.put("/back/big.bin", big:sub(1, BIG - 1) .. "X")
  has("one that differs in its last byte is kept", m.run("tape", "restore", m.home .. "/back"), "big.bin.before")
  test("...and the tape's has the name", true, m.raw(m.home .. "/back/big.bin") == big)
  m.put("/back/big.bin", "older")
  m.reset()
  m.run("tape", "restore", m.home .. "/back")
  m.run("tape", "load", m.home .. "/docs/big.bin", "--overwrite")
  test("a song that big is loaded", true, t.tape.data:sub(1, BIG) == big)
  m.run("tape", "raw", "write", "500", m.home .. "/docs/big.bin")
  test("...and written raw", true, t.tape.data:sub(501, 500 + BIG) == big)
  test("no more than 8 KB of a file was in memory at once", true, m.longest <= 8192 or m.longest)
end

print()
print("-- a big file that is damaged, or does not fit --")
do
  local m, t = machine()
  m.put("/big.bin", big)
  m.run("tape", "store", m.home .. "/big.bin")
  local s = t.tape
  local good = s.data
  s.data = s.data:sub(1, 50000) .. (s.data:sub(50001, 50001) == "a" and "b" or "a") .. s.data:sub(50002)
  has("one bad byte in the middle is found", m.run("tape", "restore", m.home .. "/back"), "CHECKSUM MISMATCH: big.bin")
  test("...and it does not get the name", nil, m.raw(m.home .. "/back/big.bin"))
  test("...but is kept", BIG, #(m.raw(m.home .. "/back/big.bin.damaged") or ""))
  s.data = good
  m.put("/back/big.bin", "mine")
  m.disk.cap = m.disk.used() + 5000
  has("no room for it is said", m.run("tape", "restore", m.home .. "/back"), "1 NOT restored: not enough room")
  test("...and yours is where it was", "mine", m.raw(m.home .. "/back/big.bin"))
end

print()
print("-- a tape that is taken out --")
do
  local m, t = machine()
  package.loaded["kernel.crypto"], package.loaded["kernel.vault"] = nil, nil   -- the rig's stand-in has no cipher
  m.put("/docs/a.txt", "first"); m.put("/docs/b.bin", big); m.put("/docs/c.txt", "last")
  local cartridge = t.tape
  m.reset(); t.pullWrite = 6
  local out = m.run("tape", "store", m.home .. "/docs")
  hasNot("a store is not done", out, "Done:")
  has("...it says why", out, "taken out")
  has("...and how much is on the tape", out, "1 file")
  t.tape = cartridge; m.reset()
  out = m.run("tape", "list")
  has("that tape still has an archive with an end", out, "1 files, 1 dirs")
  has("...with what was whole", out, "a.txt")
  hasNot("...and not the half", out, "b.bin")
  has("the rest is stored after it", m.run("tape", "store", m.home .. "/docs"), "Done: 3 files")
  m.run("tape", "restore", m.home .. "/back")
  test("...and all of it comes back", true, m.raw(m.home .. "/back/b.bin") == big)

  m.reset(); t.pullRead = 12
  out = m.run("tape", "restore", m.home .. "/back2")
  has("a restore says it was cut short", out, "taken out")
  test("...and leaves no half file", nil, m.raw(m.home .. "/back2/b.bin"))

  for _, c in ipairs({ { "load", "/docs/b.bin" }, { "raw", "write", "0", "/docs/b.bin" }, { "erase", "full" }, { "erase" } }) do
    m.reset(); t.tape = newTape(1048576)
    t.pullWrite = c[2] and 3 or 1
    local a = {}
    for i, w in ipairs(c) do a[i] = w:sub(1, 1) == "/" and m.home .. w or w end
    has("tape " .. c[1] .. " " .. (c[2] or "") .. " says so too", m.run("tape", table.unpack(a)), "taken out")
  end

  m.reset(); t.tape = newTape(1048576)
  m.put("/docs/b.bin", big:sub(1, 20000))
  m.run("tape", "store", m.home .. "/docs")
  cartridge = t.tape
  for cut = 1, 3 do
    t.tape = cartridge
    m.reset(); t.pullWrite = cut
    out = m.run("tape", "encrypt", "pw123456")
    if cut == 1 then
      hasNot("nor is it encrypted", out, "Encrypted")
      has("...and it says so", out, "taken out")
    end
    t.tape = cartridge; m.reset()
    if cartridge.data:sub(1, 6) == "TVAULT" then m.run("tape", "decrypt", "pw123456") end
    m.run("tape", "restore", m.home .. "/e" .. cut)
    test("...and a tape taken out at write " .. cut .. " has all its files", true,
      m.raw(m.home .. "/e" .. cut .. "/b.bin") == big:sub(1, 20000))
  end
end

print()
print("-- an archive that stops without an end --")
do
  local m, t = machine()
  m.put("/docs/a.txt", "first"); m.put("/docs/b.txt", "second")
  m.run("tape", "store", m.home .. "/docs")
  local at = t.tape.data:find("TOS\0", 1, true)
  t.tape.data = t.tape.data:sub(1, at - 1) .. "\0\0\0\0"
  local out = m.run("tape", "restore", m.home .. "/back")
  has("what was on it is counted", out, "Restored: 2 files")
  has("...and that it has no end is said", out, "no end")
  hasNot("...it is an archive", out, "Not a TOS archive")
  has("the list says it too", m.run("tape", "list"), "no end")
  -- A header whose length runs past the tape.
  t.tape.data = "TOS\1\1\0\0\1a" .. "\255\255\255\255" .. "\0\0\0\0"
  out = m.run("tape", "restore", m.home .. "/back3")
  has("a length past the end of the tape is not followed", out, "past the end")
end

print()
print("-- the last byte of a tape --")
do
  local m, t = machine(20000)
  local s = noise(20000, 3)
  m.put("/full.bin", s)
  has("a file as long as the tape is written", m.run("tape", "raw", "write", "0", m.home .. "/full.bin"), "Wrote")
  test("...to its last byte", true, t.tape.data == s)
  m.run("tape", "raw", "read", "0", "20000", m.home .. "/out.bin")
  test("...and read to its last byte", true, m.raw(m.home .. "/out.bin") == s)
  local out = m.run("tape", "raw", "read", "19990", "4000000000", m.home .. "/tail.bin")
  test("a read past the end stops there", s:sub(19991), m.raw(m.home .. "/tail.bin"))
  has("...and says so", out, "Tape ended after 10B")
  has("one that starts past it says that", m.run("tape", "raw", "read", "20000", "10", m.home .. "/no.bin"), "the tape ends at byte 20000")
  has("nor before its start", m.run("tape", "raw", "write", "-5", m.home .. "/full.bin"), "Usage")
  -- An archive of exactly the tape's length has no room for its end.
  m.put("/a.bin", ("x"):rep(20000 - 16 - 5 - 4))
  has("an archive has to leave that byte", m.run("tape", "store", m.home .. "/a.bin", "--overwrite"), "NOT on the tape")
  m.put("/a.bin", ("x"):rep(20000 - 16 - 5 - 4 - 1))
  has("one byte less fits", m.run("tape", "store", m.home .. "/a.bin", "--overwrite"), "Done: 1 files")
  hasNot("...with its end", m.run("tape", "list"), "no end")
end

print()
print("-- words left over --")
do
  local m, t = machine()
  package.loaded["kernel.crypto"], package.loaded["kernel.vault"] = nil, nil
  m.put("/a.txt", "a"); m.put("/b.txt", "b")
  local a, b = m.home .. "/a.txt", m.home .. "/b.txt"
  has("two files to store is one too many", m.run("tape", "store", a, b), "in quotes")
  test("...and neither is", "", (t.tape.data:gsub("%z", "")))
  m.run("tape", "store", a)
  has("a passphrase of two words has to be quoted", m.run("tape", "encrypt", "correct", "horse"), "in quotes")
  test("...and nothing is encrypted with its first word", "TOS\1", t.tape.data:sub(1, 4))
  has("...nor a file", m.run("tape", "vault", "encrypt", a, m.home .. "/a.enc", "correct", "horse"), "in quotes")
  test("...", nil, m.raw(m.home .. "/a.enc"))
  has("a passphrase with a space in it works", m.run("tape", "encrypt", "correct horse"), "Encrypted")
  has("...both ways", m.run("tape", "decrypt", "correct horse"), "Decrypted")
  has("a folder to restore to as well", m.run("tape", "restore", m.home .. "/my", "folder"), "in quotes")
end

print()
print("-- a file encrypted where it is --")
do
  local m = machine()
  package.loaded["kernel.crypto"], package.loaded["kernel.vault"] = nil, nil
  m.put("/diary.txt", noise(3000))
  local p = m.home .. "/diary.txt"
  -- The power goes at each write to the disk in turn.
  local plain, w = m.raw(p), m.disk.write
  local lost
  for cut = 1, 40 do
    local n, cutNow = 0, false
    m.disk.write = rig.method(function(...)
      n = n + 1
      if n >= cut then cutNow = true; error("RIG: the power is gone", 0) end
      return w(...)
    end)
    pcall(m.run, "tape", "vault", "encrypt", p, p, "pw123456")
    m.disk.write = w
    local now = m.raw(p) or m.raw(p .. ".tos-tmp") or ""
    if now ~= plain and now:sub(1, 6) ~= "TVAULT" then lost = cut; break end
    if not cutNow then break end
  end
  test("a power cut never costs the only copy", nil, lost)
end

print()
print("-- playing --")
do
  local m, t = machine(20000)
  t.tape.pos = 19999
  has("at the end of the tape there is nothing to play", m.run("tape", "play"), "tape rewind")
  t.tape.pos = 0
  has("...at its start there is", m.run("tape", "play"), "Playing")
  t.tape.data = noise(15000)
  m.put("/short.dfpwm", noise(9000, 4))
  has("a shorter song says that the longer one plays on after it", m.run("tape", "load", m.home .. "/short.dfpwm"), "still on the tape")
  t.tape.data = ""
  hasNot("...on a blank tape there is none", m.run("tape", "load", m.home .. "/short.dfpwm"), "still on the tape")
end

print()
print(string.format("Results: %d passed, %d failed", passed, failed))
if failed > 0 then print("*** TESTS FAILED ***"); os.exit(1) end
print("All tests passed.")
