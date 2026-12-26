-- ╔══════════════════════════════════════════════════════════════╗
-- ║  Test: prefab's two designers, used as a person uses them    ║
-- ║                                                              ║
-- ║  The real package in the real sandbox (build/rig.lua), at a  ║
-- ║  screen of 50x16 for the most part: what is said there is    ║
-- ║  read whole, a name takes any letter, and the design         ║
-- ║  outlives a full memory and a cut of the power.              ║
-- ╚══════════════════════════════════════════════════════════════╝
-- Run: lua modules/prefab/test_prefab_designer.lua   (from the TOS-Extras root)

local ROOT = (arg and arg[0] or ""):match("^(.*)modules/prefab/[^/]*$") or ""
local rig = dofile(ROOT .. "build/rig.lua")(ROOT)

local passed, failed = 0, 0
local function test(name, cond, got)
  if cond then passed = passed + 1; print("  PASS: " .. name)
  else failed = failed + 1; print("  FAIL: " .. name .. (got ~= nil and "\n" .. tostring(got) or "")) end
end

local function machine(W, H)
  local m = rig.machine({ W = W, H = H, cap = 1024 * 1024 })
  m.install("modules/prefab")
  return m
end

-- Type `keys` at `prefab args...` and give back every screen, the last one first
-- in the list's `last`. Whatever is still open is left with it.
local function use(m, args, ...)
  m.reset()
  for _, k in ipairs({ ... }) do m.keys(k) end
  local seen = {}
  m.onKey = function(_, k)
    seen[#seen + 1] = m.screen.text()
    if k and k.signal and k.signal[1] == "BLANK" then m.screen.gpu.fill(1, 1, 160, 50, " ") end
  end
  local _, err = m.run("prefab", table.unpack(args))
  m.onKey = nil
  seen.last, seen.err = seen[#seen] or "", err
  seen.ended = err == nil
  function seen.any(what)
    for _, s in ipairs(seen) do if s:find(what, 1, true) then return true end end
    return false
  end
  return seen
end
local function key(ch, code) return { "key_down", "kb000000", ch, code, "root" } end
local SHIFT = key(0, 42)
local SMALL = "PREFAB1\nname Small\nsize 3 1 1\nblock a m:a 0 A\nlayer 1\na..\n"

print("=== prefab's designers ===")
print("-- 50x16 --")
local m = machine(50, 16)
do
  local ADD = {}
  for _, id in ipairs({ "mod:one", "mod:two", "mod:three" }) do
    for _, k in ipairs({ "a", id, "enter", "enter", "enter" }) do ADD[#ADD + 1] = k end
  end
  local function added(...)
    local all = { table.unpack(ADD) }
    for _, k in ipairs({ ... }) do all[#all + 1] = k end
    return table.unpack(all)
  end
  local s = use(m, {}, added())
  test("a block just added is in the list", s.last:find("7 g three", 1, true), s.last)
  s = use(m, {}, added({ "touch", "5c", 40, 4, 0, "root" }, " "))
  test("a click takes the block it is on", s.last:match("\n(%w) %.") == "d", s.last)     -- the first of 4 to 7
  s = use(m, {}, added({ "touch", "5c", 40, 9, 0, "root" }, " "))
  test("...and a click below the list takes none", s.last:match("\n(%w) %.") == "g", s.last)

  -- Seven kinds of block, and one of them in the air.
  local paint = {}
  for i = 1, 7 do paint[#paint + 1] = tostring(i); paint[#paint + 1] = " "; paint[#paint + 1] = "right" end
  local function report(...)
    local all = { added(table.unpack(paint)) }
    for _, k in ipairs({ "pgup", "down", " ", "m", ... }) do all[#all + 1] = k end
    return use(m, {}, table.unpack(all))
  end
  s = report("pgdn", "pgdn")
  test("the report goes on past the box", s.last:find("to place", 1, true) and s.last:find("first at 8,2,2", 1, true), s.last)
  test("...with nothing cut off at the side", s.any("(minecraft:cobblestone)") and s.any("robot"), s[#s - 2])
  s = report("pgdn", "esc", "^q", "y")
  test("...and one key leaves it", s.ended, s.last)
end
do
  local s = use(m, { "base", "3", "3" }, " ", "right", " ", "c")
  local whole = s.last:gsub("[^%w%s,]", ""):gsub("%s+", " ")
  test("what is wrong with a base is read to its end", whole:find("through to", 1, true) and whole:find("the rest", 1, true), s.last)

  -- What the shell had on the screen.
  m.screen.gpu.fill(1, 1, 50, 16, "#")
  s = use(m, { "base", "3", "3" })
  test("nothing of the shell's stays on the layout", not s.last:find("#", 1, true), s.last)
  m.screen.gpu.fill(1, 1, 50, 16, "#")
  s = use(m, {})
  test("...nor on the blueprint", not s.last:find("#", 1, true), s.last)
end

print("-- names --")
m = machine(80, 25)
do
  local SAVE = { "^s" }
  local s = use(m, { "new", "3", "3", "3", "Old", "name" }, " ", "s", SHIFT, "Budget.bp")
  test("a name typed with a capital replaces the one offered", s.last:find("║ Budget.bp_", 1, true), s.last)
  s = use(m, {}, " ", "s", "дом.bpж", "back", "enter", "^q")
  test("a name takes any letter", m.raw("/root/дом.bp") ~= nil and s.ended, s.last)
  s = use(m, {}, "a", { "clipboard", "kb000000", "minecraft:obsidian\n", "root" }, "enter", "Обсидиан", "enter", "enter")
  test("a name can be pasted, and a block called anything", s.last:find("5 e Обсидиан", 1, true), s.last)
  s = use(m, { "new", "3", "3", "3", ("Крепость "):rep(6) }, " ", "s", "enter", "^q")
  test("a long name is cut between letters, and is a file's name", m.raw("/root/крепость-крепость-крепость-крепо.bp")
    or m.raw("/root/Крепость-Крепость-Крепость-Крепо.bp"), table.concat(m.fs.list("/root") or {}, " "))
  s = use(m, {}, " ", "s", "/no/such/x.bp", "enter")
  test("a folder that is not there is the reason given", s.last:find("NOT saved: there is no folder /no/such", 1, true), s.last)
  s = use(m, {}, "a", "minecraft", { "BLANK" }, { "tos_focus" })
  test("a question is asked again when the screen is ours again", s.last:find("Registry name", 1, true)
    and s.last:find("minecraft_", 1, true), s.last)
  assert(m.fs.writeFile("/root/small.bp", SMALL))
  test("a robot has whole slots", select(2, m.run("prefab", "info", "/root/small.bp", "2.5")) == nil)
end

print("-- a part of your own --")
do
  assert(m.fs.makeDirectory("/root/my parts"))
  assert(m.fs.writeFile("/root/one.base", "PREFABBASE1\nname One\nsize 1 1\npart room 1 1 0\n"))
  m.run("prefab", "compile", "/root/one.base", "/root/my parts/den.bp")
  local s = use(m, { "base", "2", "1" }, "a", "my parts/den.bp", "enter", " ", "s", "/root/own.base", "enter", "^q")
  test("it is found in your own folder by its name", s.any("Added den"), s.last)
  s = use(m, { "/root/own.base" })
  test("a base with one from a folder with a space in its name opens again", s.last:find("│den", 1, true), tostring(s.err) .. "\n" .. s.last)
  s = use(m, { "base", "2", "1" }, "o", "own.base", "enter", { "touch", "5c", 60, 14, 0, "root" }, "right", " ")
  test("a base opened from the layout brings its parts into the list", s.last:find("│den │den", 1, true)
    or select(2, s.last:gsub("den", "")) >= 3, s.last)
end

print("-- what must not be lost --")
do
  -- From the first call of `at` on, the disk does nothing any more.
  for _, at in ipairs({ "write", "rename" }) do
    assert(m.fs.writeFile("/root/cut.bp", SMALL))
    local real, dead = {}, false
    for _, name in ipairs({ "open", "write", "remove", "rename" }) do
      local was = m.disk[name]
      real[name] = was
      m.disk[name] = rig.method(function(...)
        dead = dead or name == at
        if dead then error("the power is gone", 0) end
        return was(...)
      end)
    end
    use(m, { "/root/cut.bp" }, "right", " ", "s", "enter")
    for name, was in pairs(real) do m.disk[name] = was end
    m.fs.sweepAtomic({ "/root" }, true)            -- as the next boot does
    local now = m.raw("/root/cut.bp")
    test("the power going at a save's " .. at .. " costs nothing", now == SMALL or (now or ""):find("\naa%."), now)
  end

  -- A machine whose memory runs out in the middle of filling a rectangle.
  m = machine(80, 25)
  local file = "/usr/modules/prefab/blueprint.lua"
  local src = m.raw(file)
  local broke, n = src:gsub("\nreturn B%s*$", [[

local short = true
for _, name in ipairs({ "rect", "fill" }) do
  local real = B[name]
  B[name] = real and function(...)
    if short then short = false; error("not enough memory", 0) end
    return real(...)
  end
end
return B
]])
  assert(n == 1 and m.fs.writeFile(file, broke))
  local s = use(m, { "new", "4", "1", "4" }, " ", "down", "r", "right", "down", "r", "s", "/root/kept.bp", "enter", "^q")
  test("a full memory does not end the designer", s.ended and s.any("Not enough memory for that"), s.err)
  test("...and the design is saved after it", (m.raw("/root/kept.bp") or ""):find("\na%.%.%.\n%.%.%.%.\n"), m.raw("/root/kept.bp"))
end
do
  local B = assert(loadfile(ROOT .. "modules/prefab/blueprint.lua"))()
  local bp = B.new(64, 64, 64)
  B.addBlock(bp, "a", "m:a", 0, "A"); B.addBlock(bp, "b", "m:b", 0, "B")
  local function fill(ch) return B.fill and B.fill(bp, "y", 1, 1, 1, 64, 64, ch) or B.paint(bp, B.rect(bp, "y", 1, 1, 1, 64, 64), ch) end
  fill("a")
  collectgarbage(); collectgarbage()
  local before = collectgarbage("count")
  local undo, clip = fill("b"), B.copySlice(bp, "y", 1)
  collectgarbage(); collectgarbage()
  local kb = collectgarbage("count") - before
  test("undoing and copying a whole slice of 64x64 keeps under 100 KB", kb < 100, string.format("%.0f KB", kb))
  B.undo(bp, undo)
  test("...and it is undone", B.get(bp, 1, 1, 1) == "a" and B.get(bp, 64, 1, 64) == "a")
  B.pasteSlice(bp, clip, "y", 2)
  test("...and pasted", B.get(bp, 64, 2, 64) == "b")
end

print()
print(string.format("Results: %d passed, %d failed", passed, failed))
if failed > 0 then print("*** TESTS FAILED ***"); os.exit(1) end
print("All tests passed.")
