-- ╔══════════════════════════════════════════════════════════════╗
-- ║  Test: a Desktop people arrange (shell/panels/deskmodel.lua)  ║
-- ║                                                               ║
-- ║  From a person's file and the apps that are there now to      ║
-- ║  places on the screen, and back. What has to hold: a tile     ║
-- ║  nobody placed moves nothing that somebody did, an app that   ║
-- ║  goes and comes back finds its place, two for one place is    ║
-- ║  decided the same way every time, an old, newer or broken     ║
-- ║  file costs its own bad lines and no more, and another screen ║
-- ║  size keeps the order.                                        ║
-- ╚══════════════════════════════════════════════════════════════╝
-- Run: lua usr/lib/tests/test_desktop_layout.lua   (from TOS-Dev)

local passed, failed = 0, 0
local function test(name, cond, detail)
  if cond then passed = passed + 1; print("  PASS: " .. name)
  else
    failed = failed + 1
    print("  FAIL: " .. name .. (detail ~= nil and ("  (" .. tostring(detail) .. ")") or ""))
  end
end
local function eq(name, want, got)
  test(name, want == got, "expected " .. tostring(want) .. ", got " .. tostring(got))
end

local here = ((arg and arg[0]) or ""):gsub("[^/\\]*$", "")
package.path = here .. "../../../tos/?.lua;tos/?.lua;" .. package.path
local M = require("shell.panels.deskmodel")
local decode = require("kernel.serialize").decode

--- The apps by one-letter names; a "+" in front makes one a package's.
local function apps(names)
  local list = {}
  for n in names:gmatch("%S+") do
    local pkg, id = n:match("^(%+?)(.+)$")
    list[#list + 1] = { id = id, label = id:upper(), glyph = "*", cmd = id, pkg = pkg == "+" or nil }
  end
  return list
end
local GRID = { 5, 3 }
--- What is where: "a1 b3" is a at place 1, b at place 3.
local function where(cfg, names, grid)
  local shown, hidden = M.arrange(cfg, apps(names), grid)
  local out = {}
  for _, a in ipairs(shown) do out[#out + 1] = a.id .. a.at end
  for _, a in ipairs(hidden) do out[#out + 1] = "-" .. a.id end
  return table.concat(out, " ")
end
local function cfgOf(tiles, grid) return M.clean({ version = 1, grid = grid or GRID, tiles = tiles }) end

print("=== places ===")
eq("no file: the shipped order, no gaps", "a1 b2 c3", where(M.clean({}), "a b c", GRID))
local gapped = cfgOf({ { id = "a", at = 7 }, { id = "b", at = 2 }, { id = "c", at = 16 } })
eq("each tile is where it was put, on any page, with the gaps", "b2 a7 c16", where(gapped, "a b c", GRID))
eq("a new app takes the first free place and moves nobody", "+n1", "+" .. where(gapped, "a b c +n", GRID):match("^%S+"))
eq("...and the next one the next", "n1 b2 o3 a7 c16", where(gapped, "a b c +n +o", GRID))
eq("a smaller screen keeps the order without the gaps", "b1 a2 c3", where(gapped, "a b c", { 3, 3 }))
eq("...and so does the list", "b1 a2 c3", where(gapped, "a b c", nil))
eq("...new ones where they would be on the big one", "n1 b2 o3 a4 c5", where(gapped, "a b c +n +o", nil))

print("=== an app goes and comes back ===")
eq("its place is free meanwhile", "b2 c16", where(gapped, "b c", GRID))
eq("a new app may stand there", "n1 b2 o3 p4 q5 r6 s7 c16", where(gapped, "b c +n +o +p +q +r +s", GRID))
eq("back, it has its place again", "n1 b2 o3 p4 q5 r6 a7 s8 c16", where(gapped, "a b c +n +o +p +q +r +s", GRID))
do
  local cfg = cfgOf({ { id = "a", at = 2 }, { id = "b", at = 1 }, { id = "c", at = 3 } })
  M.move(cfg, apps("b c"), GRID, "c", 2)              -- while a is gone
  eq("moved to the place of one that is gone", "b1 c2", where(cfg, "b c", GRID))
  eq("...it has it, and the other the first free one", "b1 c2 a3", where(cfg, "a b c", GRID))
end

print("=== two for one place ===")
local two = cfgOf({ { id = "c", at = 1 }, { id = "a", at = 1 }, { id = "b", at = 2 } })
eq("the first in the file has it, the other the first free one", "c1 b2 a3", where(two, "a b c", GRID))
eq("...before the ones nobody placed", "c1 b2 a3 d4", where(two, "d a b c", GRID))
eq("the same id twice counts once", "a4 b1", (function()
  local cfg = cfgOf({ { id = "a", at = 4 }, { id = "a", at = 9 } })
  local s = where(cfg, "a b", GRID)
  return s:match("a%d+") .. " " .. s:match("b%d+")
end)())

print("=== hidden, named, signed ===")
local dressed = cfgOf({ { id = "a", hidden = true, at = 3 }, { id = "b", name = "Boss", sign = "B" } })
eq("a hidden tile is not shown, and is on the list of them", "b1 c2 -a", where(dressed, "a b c", GRID))
do
  local list = apps("a b c")
  local shown = M.arrange(dressed, list, GRID)
  test("the name and the sign are the person's", shown[1].label == "Boss" and shown[1].glyph == "B")
  test("the others keep their own", shown[2].label == "C" and shown[2].glyph == "*")
  test("shown again, in its place", M.show(dressed, "a") and where(dressed, "a b c", GRID) == "b1 c2 a3")
  local ok, why = M.show(dressed, "a")
  test("what is not hidden is not shown twice", not ok and why:find("not hidden"), why)
  test("an empty name and sign are the tile's own again", M.edit(dressed, "b", "", "") ~= nil)
  shown = M.arrange(dressed, list, GRID)
  test("...on the same tiles, drawn again", shown[1].label == "B" and shown[1].glyph == "*", shown[1].label)
  eq("...and a line that says nothing goes", nil, M.entry(dressed, "b"))
end

print("=== a file that is not what it should be ===")
local function survives(name, raw, want)
  local ok, s = pcall(function() return where(M.clean(raw), "a b c", GRID) end)
  test(name, ok and s == (want or "a1 b2 c3"), s)
end
survives("nothing", nil); survives("a word", "hello"); survives("a list of numbers", { 1, 2, 3 })
survives("tiles that is no table", { version = 1, tiles = "x" })
survives("tiles of no use", { tiles = { 5, "x", {}, { id = 7 }, { at = 3 }, { id = "" }, { id = "a\nb", at = 2 } } })
survives("places that are none", { grid = GRID, tiles = { { id = "a", at = 0 }, { id = "b", at = 1e9 },
  { id = "c", at = "2" }, { id = "a", at = 1.5 } } })
survives("place -1, nan and inf", { grid = GRID, tiles = { { id = "a", at = -1 }, { id = "b", at = 0 / 0 },
  { id = "c", at = math.huge } } })
survives("a good line among bad ones holds", { grid = GRID, tiles = { 9, { id = "c", at = 1 }, { id = "b", at = {} } } },
  "c1 a2 b3")
survives("no grid (an older file): the order, without gaps", { tiles = { { id = "c", at = 2 }, { id = "b", at = 9 } } },
  "a1 c2 b3")
survives("fields a later TOS adds are let be", { version = 1, grid = GRID, colour = "red",
  tiles = { { id = "a", at = 5, spin = true } } }, "b1 c2 a5")
survives("a hidden that is not true hides nothing", { tiles = { { id = "a", hidden = "yes" } } })
do
  local cfg = M.clean({ tiles = { { id = "a", name = "x\27[31m" }, { id = "b", name = string.rep("n", 25) },
    { id = "c", name = string.rep("n", 5000), sign = "ab" } } })
  local shown = M.arrange(cfg, apps("a b c"), GRID)
  eq("a name with a control character, too long or huge is not used", "A B C",
    shown[1].label .. " " .. shown[2].label .. " " .. shown[3].label)
  eq("nor a sign of two", "*", shown[3].glyph)
  cfg = M.clean({ tiles = { { id = "b", run = "rm -rf /", name = "Settings" } } })
  shown = M.arrange(cfg, apps("a b"), GRID)
  test("a file cannot make a tile run something else", shown[2].id == "b" and shown[2].cmd == "b", shown[2].cmd)
  local many = {}
  for i = 1, 500 do many[i] = { id = "sc:" .. i, name = "n" .. i, run = "x" } end
  test("a list without end is cut", #M.clean({ tiles = many }).tiles <= 128)
  eq("a file of a later version is marked", true, M.clean({ version = 2 }).newer)
  eq("...an older one is not", nil, M.clean({ version = 0 }).newer)
end

print("=== moving ===")
do
  local cfg = M.clean({})
  local list = apps("a b c d")
  local t, to, other = M.move(cfg, list, GRID, "a", 9)
  test("it answers what went where", t.id == "a" and to == 9 and other == nil)
  eq("the first move leaves a gap and nothing else moves", "b2 c3 d4 a9", where(cfg, "a b c d", GRID))
  eq("...which a new app fills", "n1 b2 c3 d4 a9", where(cfg, "a b c d +n", GRID))
  t, to, other = M.move(cfg, list, GRID, "a", 3)
  test("onto another tile: they change places", other and other.id == "c")
  eq("...and only they", "b2 a3 d4 c9", where(cfg, "a b c d", GRID))
  M.move(cfg, list, nil, "c", 1)
  eq("in the list the ones between move along", "c1 b2 a3 d4", where(cfg, "a b c d", nil))
  eq("...and the big screen keeps its gaps", "c2 b3 a4 d9", where(cfg, "a b c d", GRID))
  M.move(cfg, list, nil, "c", 99)
  eq("past the end of a list is its end", "b2 a3 d4 c9", where(cfg, "a b c d", GRID))
  M.move(cfg, list, { 8, 6 }, "c", 20)
  eq("arranged on another screen, that one's places count", "b1 a2 d3 c20", where(cfg, "a b c d", { 8, 6 }))
  local ok, why = M.move(cfg, list, GRID, "zz", 2)
  test("a tile that is not there", not ok and why, why)
  ok, why = M.move(cfg, list, GRID, "a", 0)
  test("a place that is none", not ok and why:find("240"), why)
  ok, why = M.move(cfg, list, GRID, "a", 241)
  test("...nor past the last", not ok and why:find("240"), why)
end
do
  -- A hidden tile's place is taken: back, it stands in the first free one.
  local cfg = M.clean({})
  M.move(cfg, apps("a b c"), GRID, "a", 5)
  M.hide(cfg, "a")
  M.move(cfg, apps("a b c"), GRID, "b", 5)
  M.show(cfg, "a")
  eq("a place taken while a tile was hidden stays taken", "a1 c3 b5", where(cfg, "a b c", GRID))
end

do
  -- Lines about packages long gone do not pile up for ever.
  local cfg = M.clean({ tiles = { { id = "b", at = 30 } } })
  for i = 1, 120 do M.hide(cfg, "old" .. i) end
  M.move(cfg, apps("a b"), GRID, "a", 4)
  test("the oldest lines about tiles that are gone go first",
    #cfg.tiles <= 96 and M.entry(cfg, "b") ~= nil and M.entry(cfg, "old120") ~= nil and not M.entry(cfg, "old1"), #cfg.tiles)
end

print("=== shortcuts ===")
do
  local cfg = M.clean({})
  local e = M.add(cfg, "Edit", "E", "edit {File}")
  test("one is made", e and e.id == "sc:1" and e.run == "edit {File}")
  eq("it stands after the built-in ones and before the packages", "a1 b2 sc:13 p4", where(cfg, "a b +p", GRID))
  local ok, why, field = M.add(cfg, "edit", nil, "x")
  test("a second of that name is refused, and says so", not ok and why:find("already") and field == 1, why)
  ok, why, field = M.add(cfg, " ", nil, "x"); test("no name", not ok and field == 1 and why:find("name"), why)
  ok, why, field = M.add(cfg, "x", nil, ""); test("no command", not ok and field == 2 and why:find("command"), why)
  ok, why, field = M.add(cfg, "x", "ab", "y"); test("a sign of two", not ok and field == 3, why)
  ok, why, field = M.add(cfg, "x", nil, string.rep("y", 201)); test("a command too long", not ok and field == 2 and why:find("200"), why)
  ok, why = M.add(cfg, string.rep("я", 24), "я", "y"); test("24 letters are 24 letters in any alphabet", ok, why)
  test("changed", M.edit(cfg, "sc:1", "Ed", "", "edit -r {File}"))
  local shown = M.arrange(cfg, apps("a"), GRID)
  test("...in name, sign and command", shown[2].label == "Ed" and shown[2].glyph == M.PLAIN
    and shown[2].cmd == "edit -r {File}", shown[2].glyph)
  ok, why = M.edit(cfg, "sc:1", "", "", "x"); test("a shortcut needs its name", not ok and why, why)
  ok, why = M.edit(cfg, "sc:9", "x", "", "x"); test("one that is gone", not ok and why:find("gone"), why)
  ok, why = M.remove(cfg, "a"); test("a tile that is no shortcut cannot be deleted", not ok and why:find("hide"), why)
  test("deleted", M.remove(cfg, "sc:1") and M.entry(cfg, "sc:1") == nil)
  M.add(cfg, "New", nil, "x")
  eq("a number is not given out twice", "sc:3", cfg.tiles[#cfg.tiles].id)
  for i = 1, 40 do ok, why = M.add(cfg, "n" .. i, nil, "x") end
  test("there is a most", not ok and why:find("32"), why)
  test("one written by hand needs no id", M.clean({ tiles = { { name = "Ping", run = "ping gate" } } }).tiles[1].id == "sc:1")
end

print("=== questions ===")
local function q(run) return table.concat(M.questions(run), ",") end
eq("one", "File", q("edit {File}"))
eq("several, each asked once", "From,To", q("cp {From} {To} && echo {From}"))
eq("${NAME} is the environment's", "", q("echo ${HOME}"))
eq("braces with nothing in them, or no end, are text", "", q("echo {} { } {x"))
eq("...and one that opens twice asks for the inner", "b", q("echo {a {b}"))
local quote = function(w) return w:find("[%s'\"$;]") and "'" .. w .. "'" or w end
local function fill(run, t) return M.fill(run, t, quote) end
eq("an answer goes in", "edit notes.txt", fill("edit {File}", { File = "notes.txt" }))
eq("...as one word", "edit 'my notes.txt'", fill("edit {File}", { File = "my notes.txt" }))
eq("...inside quotes as well", "say \"to \"'a b'\"!\" ${HOME}", fill('say "to {T}!" ${HOME}', { T = "a b" }))
eq("...and everywhere it is asked for", "x a a", fill("x {q} {q}", { q = "a" }))
eq("a brace behind a backslash is a brace", "b", q([[echo \{a} \\{b} "\{c}"]]))
eq("...and stays as it is", [[echo \{a} x]], fill([[echo \{a} {b}]], { b = "x" }))
eq("a quote behind a backslash begins none", [[echo it\'s 'a && b']], fill([[echo it\'s {T}]], { T = "a && b" }))
eq("a quote behind a backslash does not end one", [[say "a\" "'b c'""]], fill([[say "a\" {T}"]], { T = "b c" }))

print("=== finding one ===")
do
  local list = M.arrange(cfgOf({ { id = "a", at = 7 }, { id = "b", name = "Mailbox" }, { id = "c", name = "Mail" } }),
    apps("a b c"), GRID)
  local function f(w) local a, why = M.find(list, w); return a and a.id or why end
  eq("by name, whatever its case", "c", f("mail"))
  eq("by the beginning of only one", "b", f("mailb"))
  eq("by place", "a", f("7"))
  eq("by the name it shipped with", "b", f("B"))
  test("none", f("zz"):find("no tile 'zz'", 1, true), f("zz"))
  test("several", f("mai"):find("2 tiles"), f("mai"))
end

print("=== written and read again ===")
do
  local cfg = M.clean({})
  M.add(cfg, 'Say "hi"', "●", [[echo "a\b" {Who}]])
  M.move(cfg, apps("a b"), GRID, "b", 14)
  M.hide(cfg, "a")
  local back = M.clean(decode(M.encode(cfg), { maxBytes = 8192 }))
  eq("the same layout", where(cfg, "a b c", GRID), where(back, "a b c", GRID))
  eq("the same command", cfg.tiles[1].run, back.tiles[1].run)
  test("the same grid", back.grid and back.grid[1] == 5 and back.grid[2] == 3)
  test("one tile to a line", select(2, M.encode(cfg):gsub("\n    {", "")) == #cfg.tiles, M.encode(cfg))
end

print("")
print(string.format("Results: %d passed, %d failed", passed, failed))
if failed > 0 then print("*** TESTS FAILED ***"); os.exit(1) end
print("All tests passed.")
