-- ╔══════════════════════════════════════════════════════════════╗
-- ║  Regression Test: a letter that is not English ends nothing  ║
-- ║                                                              ║
-- ║  A key arrives as the number of its character in Unicode,    ║
-- ║  and string.char takes 0 to 255. So with a Russian or Greek  ║
-- ║  keyboard set, one letter in a menu, or in answer to "save   ║
-- ║  before leaving?", stopped the program with "value out of    ║
-- ║  range", and what had been typed was gone. Each program here ║
-- ║  is installed by the real package manager and gets that key  ║
-- ║  wherever it waits for one letter.                           ║
-- ╚══════════════════════════════════════════════════════════════╝
-- Run: lua build/test_any_key.lua   (from the TOS-Extras root)

local passed, failed = 0, 0
local function test(name, cond, detail)
  if cond then passed = passed + 1; print("  PASS: " .. name)
  else failed = failed + 1; print("  FAIL: " .. name .. (detail and "  (" .. tostring(detail) .. ")" or "")) end
end

local ROOT = ((arg and arg[0]) or "build/test_any_key.lua"):gsub("\\", "/"):gsub("[^/]*$", "") .. "../"
local rig = dofile(ROOT .. "build/rig.lua")(ROOT)
local m = rig.machine()
for _, p in ipairs({ "printer", "write", "calc", "pic", "prefab", "warhead" }) do m.install("modules/" .. p) end
m.fs.writeFile("/home/a.ppm", "P3 2 2 255 " .. ("255 0 0 "):rep(4))

--- The program is still there when the script is over, waiting for a key.
local function stays(name, cmd, args, ...)
  m.reset(); m.keys(...)
  local _, err = m.run(cmd, table.unpack(args))
  test(name, err and err:find("still open", 1, true), err or "it ended")
end

print("=== a letter that is not English, where one letter is asked for ===")
stays("calc: in the menu", "calc", {}, "7", "enter", "/", "фЖ")
stays("calc: at the quit question", "calc", {}, "7", "enter", "^q", "н")
stays("write: at the quit question", "write", { "/home/a.txt" }, "text", "^q", "н")
stays("pic: looking at a picture", "pic", { "/home/a.ppm" }, "ф")
stays("prefab: drawing", "prefab", { "new", "4", "4", "4", "Hut" }, "ф")
stays("prefab: at the quit question", "prefab", { "new", "4", "4", "4", "Hut" }, " ", "^q", "н")
stays("prefab: laying out a base", "prefab", { "base", "2", "2", "Hut" }, "ф")
stays("warhead: in the list", "warhead", {}, "ф")

-- ── And where text is typed, it is a letter ──────────────────────────
print("\n=== warhead: a name takes any letter ===")
do
  local shots
  local function warhead(...)
    m.reset(); m.keys(...)
    shots = {}
    m.onKey = function(_, k)
      shots[#shots + 1] = m.screen.text()
      if k and k.signal and k.signal[1] == "BLANK" then m.screen.gpu.fill(1, 1, 160, 50, " ") end
    end
    local _, err = m.run("warhead")
    m.onKey = nil
    return shots[#shots], err
  end
  local function saved() return m.raw("/root/.warhead") or "" end
  local SHIFT = { "key_down", "kb000000", 0, 42, "root" }
  local FOCUS, BLANK = { "tos_focus" }, { "BLANK" }

  local s = warhead("enter", "g", "царь-бомбаж", "back", "enter", "^q", "^q")
  test("a design is saved under it", saved():find("design царь-бомба\t", 1, true), saved())
  s = warhead("enter", "g", "Мир", "enter", "l", "царьж", "back")
  test("...and found by it", s:find("царь-бомба", 1, true) and s:find("1/1", 1, true), s)
  s = warhead("enter", "l", "царь", "enter", "g", SHIFT, "Budget")
  test("a name typed with a capital replaces the one offered", s:find(" Budget_", 1, true), s)
  s = warhead("enter", "g", { "clipboard", "kb000000", "Мир\n", "root" }, "enter")
  test("a name can be pasted, and one that is taken is asked about", s:find("Write over it?", 1, true), s)
  s = warhead("enter", "g", "abc", BLANK, FOCUS)
  test("a question is there again when the screen is ours again", s:find("Save design as:", 1, true) and s:find("abc_", 1, true), s)
  s = warhead("enter", "l", "ца", BLANK, FOCUS)
  test("...and so is a list", s:find("load design", 1, true) and s:find("царь-бомба", 1, true), s)
end

print()
print(string.format("Results: %d passed, %d failed", passed, failed))
if failed > 0 then print("*** TESTS FAILED ***"); os.exit(1) end
print("All tests passed.")
