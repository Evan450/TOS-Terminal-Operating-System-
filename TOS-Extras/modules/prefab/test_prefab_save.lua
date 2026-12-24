-- ╔══════════════════════════════════════════════════════════════╗
-- ║  Regression Test: where prefab saves, and what it writes over ║
-- ║                                                                ║
-- ║  The name both designers suggested had no folder, so it meant  ║
-- ║  the top of the disk: a user could not save by pressing Enter, ║
-- ║  and root filled / with blueprints. A new design took the      ║
-- ║  name of one that was there without a question, and a save on  ║
-- ║  a full disk left neither the old one nor the new. The real    ║
-- ║  package manager, sandbox and filesystem; a keyboard types.    ║
-- ╚══════════════════════════════════════════════════════════════╝
-- Run: lua modules/prefab/test_prefab_save.lua   (from TOS-Extras)

local passed, failed = 0, 0
local function test(name, expected, actual)
  if expected == actual then
    passed = passed + 1; print("  PASS: " .. name)
  else
    failed = failed + 1
    print("  FAIL: " .. name .. "\n    expected " .. tostring(expected) .. "\n    got      " .. tostring(actual))
  end
end
local function has(name, text, sub)
  local found = tostring(text):find(sub, 1, true) ~= nil
  test(name, true, found)
  if not found then print("    in: " .. tostring(text):gsub("\n", "\n        ")) end
end

local base = ((arg and arg[0]) or "modules/prefab/x"):gsub("[^/\\]*$", "")
local ROOT = base .. "../../"
local rig = dofile(ROOT .. "build/rig.lua")(ROOT)

local function starts(s, head) return s ~= nil and s:sub(1, #head) == head end

print("=== where prefab saves ===")
print()
print("-- the designer --")
local m = rig.machine({ cap = 1024 * 1024 })
m.install("modules/prefab")
m.proc.session = m.alice

m.reset(); m.keys("s", "enter", "^q")
local out, err = m.run("prefab", "new", "4", "4", "4", "Hut")
test("a user can save by pressing Enter", nil, err)
test("...in their own folder", true, starts(m.raw("/home/alice/hut.bp"), "PREFAB1"))

local first = m.raw("/home/alice/hut.bp")
m.reset(); m.keys("s", "enter", "n", "^q", "y")
out, err = m.run("prefab", "new", "9", "4", "4", "Hut")
test("a new design does not take a name that is in use", nil, err)
test("...unless told to", first, m.raw("/home/alice/hut.bp"))
m.reset(); m.keys("s", "enter", "y", "^q")
out, err = m.run("prefab", "new", "9", "4", "4", "Hut")
test("Y writes over it", nil, err)
test("...with the new one", true, (m.raw("/home/alice/hut.bp") or ""):find("size 9 4 4", 1, true) ~= nil)

m.reset(); m.keys(" ", "s", "enter", "^q")
out, err = m.run("prefab", "/home/alice/hut.bp")
test("the file it was opened from is not asked about", nil, err)

m.reset(); m.keys("s", "shed.bp", "enter", "o", "hut.bp", "enter", "^q")
out, err = m.run("prefab", "new", "4", "4", "4", "Hut")
test("a name with no folder is one in your own", true, starts(m.raw("/home/alice/shed.bp"), "PREFAB1"))
test("...to open as well", nil, err)

print()
print("-- the base layout --")
m.reset(); m.keys(" ", "s", "enter", "x", "enter", "n", "^q")
out, err = m.run("prefab", "base", "2", "2", "Hut")
test("a user can save by pressing Enter", nil, err)
test("...in their own folder", true, starts(m.raw("/home/alice/hut.base"), "PREFABBASE1"))
test("the blueprint of it asks before it takes a name", true,
  (m.raw("/home/alice/hut.bp") or ""):find("size 9 4 4", 1, true) ~= nil)

print()
print("-- a full disk --")
local old = m.raw("/home/alice/hut.bp")
m.disk.cap = m.disk.used() + 20
local last
m.reset(); m.keys("a", "minecraft:some_very_long_block_name", "enter", "enter", "enter", "s", "enter")
m.onKey = function() last = m.screen.text() end
out, err = m.run("prefab", "/home/alice/hut.bp")
m.onKey = nil
has("a save that does not fit says so", last, "NOT saved: not enough room")
has("...with the design still open", err, "still open")
test("...and the old one whole", old, m.raw("/home/alice/hut.bp"))
m.disk.cap = 1024 * 1024
-- A share whose answer was lost says 0 for its size, and is not full.
do
  local total, used = m.disk.spaceTotal, m.disk.spaceUsed
  m.disk.spaceTotal = rig.method(function() return 0 end)
  m.disk.spaceUsed = m.disk.spaceTotal
  m.run("prefab", "csv", "/home/alice/hut.bp", "/home/alice/mats.csv")
  test("a disk that cannot say how big it is still takes a file", true, m.raw("/home/alice/mats.csv") ~= nil)
  m.disk.spaceTotal, m.disk.spaceUsed = total, used
end

print()
print("-- the command line --")
for _, a in ipairs({ { "hut.bp" }, { "info", "hut.bp" }, { "check", "hut.base" },
                     { "export", "/home/alice/hut.bp", "hut.bp" }, { "csv", "/home/alice/hut.bp", "hut.bp" } }) do
  out, err = m.run("prefab", table.unpack(a))
  has(table.concat(a, " ") .. " asks for the full path", out, "full path, like /home/alice/hut.b")
end
m.proc.session = m.root
m.run("prefab", "export", "/home/alice/hut.bp", "build.lua")
test("nothing is written at the top of the disk", nil, m.raw("/build.lua"))

print()
print(string.format("Results: %d passed, %d failed", passed, failed))
if failed > 0 then print("*** TESTS FAILED ***"); os.exit(1) end
print("All tests passed.")
