-- ╔══════════════════════════════════════════════════════════════╗
-- ║  Regression Test: tape-auth and the tape that is in the drive ║
-- ║                                                                ║
-- ║  `tape-auth init` looked for a keycard and for nothing else,   ║
-- ║  and wrote its own over an archive of files or a song. "Logged ║
-- ║  entry" was said to a drive the tape had been taken out of,    ║
-- ║  because the drive answers nothing to a write either way. With ║
-- ║  the real package manager, sandbox, crypto and vault, and a    ║
-- ║  drive that does what the mod's bytecode does.                 ║
-- ╚══════════════════════════════════════════════════════════════╝
-- Run: lua modules/tape-authenticator/test_tape_auth_drive.lua   (from TOS-Extras)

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

local base = ((arg and arg[0]) or "modules/tape-authenticator/x"):gsub("[^/\\]*$", "")
local ROOT = base .. "../../"
local rig = dofile(ROOT .. "build/rig.lua")(ROOT)

local d, t = rig.tapeDrive()
local m = rig.machine({ components = { tape_drive = d } })
package.loaded["kernel.crypto"], package.loaded["kernel.vault"] = nil, nil   -- the rig's stand-in has no cipher
assert(m.install("modules/tape-authenticator"))
assert(m.install("modules/tape"))
local function auth(...)
  local out, err = m.run("tape-auth", ...)
  return out .. (err and ("\nERROR " .. err) or "")
end
local function fresh(data)
  t.tape = rig.newTape(65536)
  t.tape.data = data or ""
  t.writes, t.pullWrite = 0, nil
end

print("=== tape-auth and the tape in the drive ===")
print()
print("-- init on a tape that holds something --")
do
  assert(m.fs.writeFile("/root/a.txt", "the only copy"))
  fresh()
  m.run("tape", "store", "/root/a.txt")
  has("an archive of files is not written over", auth("init", "Op-7"), "holds something")
  has("...and is still there", m.run("tape", "list"), "a.txt")
  m.run("tape", "encrypt", "pw123456")
  has("nor an encrypted one", auth("init", "Op-7"), "holds something")
  local song = ("\85\170\1\2"):rep(500)
  fresh(song)
  local out = auth("init", "Op-7")
  has("nor a song", out, "holds something")
  test("...", song, t.tape.data)
  has("...and it names the way past it", out, "--overwrite")
  has("--overwrite is that way", auth("init", "Op-7", "--overwrite"), "Keycard initialized")
  has("...and it is a card", auth("verify"), "VALID: label=Op-7")
  fresh()
  has("a blank tape needs no flag", auth("init", "Op-7"), "Keycard initialized")
  has("nor does a card with nothing on it", auth("init", "Op-8"), "Keycard initialized")
  fresh()
  m.run("tape", "store", "/root/a.txt"); m.run("tape", "erase")
  has("nor a tape that was erased", auth("init", "Op-7"), "Keycard initialized")
  -- A card whose log can no longer be read is somebody's all the same.
  auth("log", "add", "pw123456", "hello")
  local at = t.tape.data:find("TVAULT2", 1, true)
  t.tape.data = t.tape.data:sub(1, at - 5) .. "\255\255\255\127" .. t.tape.data:sub(at)
  has("nor a card that is damaged", auth("init", "Op-9"), "holds something")
end

print()
print("-- a label of two words --")
do
  fresh()
  auth("init", "Chief", "Engineer")
  has("is all of it", auth("verify"), "VALID: label=Chief Engineer")
end

print()
print("-- a tape that is taken out --")
do
  fresh(); t.pullWrite = 1
  local out = auth("init", "Op-7")
  hasNot("init does not say it made a card", out, "initialized")
  has("...it says what happened", out, "taken out")
  fresh(); auth("init", "Op-7"); auth("log", "add", "pw123456", "first")
  local card = t.tape
  t.writes, t.pullWrite = 0, 1
  out = auth("log", "add", "pw123456", "second")
  hasNot("nor is an entry logged", out, "Logged")
  has("...it says so", out, "taken out")
  t.tape = card; t.pullWrite = nil
  has("...and what was on the card still is", auth("log", "list", "pw123456"), "first")
  t.writes, t.pullWrite = 0, 1
  hasNot("nor is the log cleared", auth("log", "clear", "pw123456"), "cleared")
  t.tape = card; t.writes, t.pullWrite = 0, 1
  hasNot("nor a menu item added", auth("menu", "add", "pw123456", "Status", "--", "doctor"), "Added")
  -- A long log is one write too, so there is no half of it.
  t.tape = card; t.pullWrite = nil
  auth("log", "add", "pw123456", ("long "):rep(2500))
  t.writes, t.pullWrite = 0, 2
  auth("log", "add", "pw123456", "and one more")
  t.tape = card; t.pullWrite = nil
  has("a card taken out in the middle keeps its log", auth("log", "list", "pw123456"), "first")
end

print()
print("-- the passphrase of a log --")
do
  fresh(); auth("init", "Op-7")
  local out = auth("log", "passwd", "old12345", "new12345")
  hasNot("an empty log has none to change", out, "changed")
  has("...and it says when it gets one", out, "log add")
  has("the first entry says that it set it", auth("log", "add", "new12345", "hello"), "ITS passphrase")
  hasNot("...the second does not", auth("log", "add", "new12345", "again"), "ITS passphrase")
end

print()
print(string.format("Results: %d passed, %d failed", passed, failed))
if failed > 0 then print("*** TESTS FAILED ***"); os.exit(1) end
print("All tests passed.")
