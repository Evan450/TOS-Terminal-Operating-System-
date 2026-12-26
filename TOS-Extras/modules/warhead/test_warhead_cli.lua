-- ╔══════════════════════════════════════════════════════════════╗
-- ║  Test: warhead's command line and screen, end to end         ║
-- ║                                                              ║
-- ║  Loads the REAL init.lua inside a fake of the package        ║
-- ║  sandbox — a GPU that keeps a screen buffer, a keyboard fed  ║
-- ║  from a script, a session-bound fs, and a transposer with a  ║
-- ║  bomb beside it — and drives it the way an operator would.   ║
-- ║  The model is tested in test_warhead.lua; this is the seam   ║
-- ║  where a screen that cannot draw, a settings file that does  ║
-- ║  not round-trip, or a scan that reads the wrong slot would   ║
-- ║  otherwise only show up in a world.                          ║
-- ╚══════════════════════════════════════════════════════════════╝
-- Run: lua modules/warhead/test_warhead_cli.lua   (from the TOS-Extras root)

local passed, failed = 0, 0
local function test(name, cond)
  if cond then passed = passed + 1; print("  PASS: " .. name)
  else failed = failed + 1; print("  FAIL: " .. name) end
end

local ROOT = "modules/warhead/"

-- ── A screen that remembers what was drawn ────────────────────────────
local function utf8chars(s)
  local out = {}
  for ch in s:gmatch("[%z\1-\127\194-\244][\128-\191]*") do out[#out + 1] = ch end
  return out
end

local function makeFixture(opts)
  opts = opts or {}
  local W, H = opts.W or 80, opts.H or 25
  local fx = { files = opts.files or {}, out = {}, rows = {} }
  for y = 1, H do fx.rows[y] = {} for x = 1, W do fx.rows[y][x] = " " end end
  function fx.text() local t = {} for y = 1, H do t[y] = table.concat(fx.rows[y]) end return table.concat(t, "\n") end
  fx.screens = {}

  local gpu = {
    getResolution = function() return W, H end,
    getDepth      = function() return opts.depth or 8 end,
    setForeground = function() end,
    setBackground = function() end,
    set = function(x, y, s)
      if y < 1 or y > H then return end
      for i, ch in ipairs(utf8chars(s)) do
        local xx = x + i - 1
        if xx >= 1 and xx <= W then fx.rows[y][xx] = ch end
      end
    end,
    fill = function(x, y, w, h, ch)
      for yy = y, y + h - 1 do
        for xx = x, x + w - 1 do
          if yy >= 1 and yy <= H and xx >= 1 and xx <= W then fx.rows[yy][xx] = ch end
        end
      end
    end,
  }
  local component = {
    list = function(ctype)
      local done = false
      return function()
        if done or ctype ~= "gpu" then return nil end
        done = true
        return "gpu-addr", "gpu"
      end
    end,
    proxy = function() return gpu end,
  }
  local queue = {}
  for _, s in ipairs(opts.keys or {}) do queue[#queue + 1] = s end
  local computer = {
    uptime = function() return 0 end,
    pullSignal = function()
      -- Every keypress first takes a picture of the screen it answers.
      fx.screens[#fx.screens + 1] = fx.text()
      local s = table.remove(queue, 1)
      if type(s) == "function" then s(fx); s = { "nothing" } end   -- something else happens
      if s then return table.unpack(s) end
      return "interrupted"      -- the script ran out: get out, don't hang
    end,
  }
  local fs = {
    home = function() return "/home/tester" end,
    exists = function(p) return fx.files[p] ~= nil end,
    readFile = function(p)
      if opts.readError then return nil, opts.readError end
      return fx.files[p]
    end,
    writeFile = function(p, d)
      if opts.writeError then error(opts.writeError, 0) end
      if opts.writeRefused then return false, opts.writeRefused end
      fx.files[p] = d; return true
    end,
  }
  local inventory = opts.inventory

  local env
  local loaded = {}
  local function req(name)
    if name == "component" then return component end
    if name == "computer" then return computer end
    -- The shared shortcut table, as a real TOS has it ("^Q / F10"); absent
    -- unless a test asks, as on an older base image.
    if name == "shell.keys" and opts.quitLabel then
      return {
        is = function(action, ch, code) return action == "quit" and (ch == 17 or code == 68) end,
        label = function(action) return action == "quit" and opts.quitLabel or "" end,
      }
    end
    if name == "peripheral.inventory" then
      if inventory then return inventory end
      error("no inventory component")
    end
    if name:sub(1, 8) == "warhead." then
      if loaded[name] then return loaded[name] end
      local chunk = assert(loadfile(ROOT .. name:sub(9) .. ".lua", "t", env))
      loaded[name] = chunk()
      return loaded[name]
    end
    error("sandbox: module '" .. name .. "' is not on the allowed list", 2)
  end
  env = setmetatable({ require = req, fs = fs }, { __index = _G })
  local main = assert(loadfile(ROOT .. "init.lua", "t", env))()
  fx.run = function(args)
    fx.out = {}
    main.commands.warhead(args, function(t) fx.out[#fx.out + 1] = tostring(t) end)
    return table.concat(fx.out, "\n")
  end
  fx.W = main.text
  return fx
end

-- Keys, as OpenComputers delivers them: (key_down, kbd, char, code).
local function key(code, ch) return { "key_down", "kbd", ch or 0, code } end
local function char(c) return key(0, c:byte()) end
local function typed(s) local t = {} for c in s:gmatch(".") do t[#t + 1] = char(c) end return t end
local CTRL_Q = key(16, 17)
local ENTER, DOWN, UP = key(28, 13), key(208), key(200)
local function script(...)
  local out = {}
  for _, part in ipairs({ ... }) do
    if part[1] == "key_down" then out[#out + 1] = part
    else for _, k in ipairs(part) do out[#out + 1] = k end end
  end
  return out
end

-- A transposer with bombs on two sides.
local function fakeInventory(sides)
  local NAMES = { [0] = "bottom", "top", "north", "south", "west", "east" }
  return {
    available = function() return true end,
    sides = function()
      local out = {}
      for s, inv in pairs(sides) do out[#out + 1] = { side = s, name = NAMES[s], size = inv.size } end
      table.sort(out, function(a, b) return a.side < b.side end)
      return out
    end,
    stacks = function(side)
      local inv = sides[side]
      if not inv then return nil, "no inventory on that side" end
      local out = {}
      for slot, st in pairs(inv.slots) do
        out[#out + 1] = { slot = slot, id = st[1], damage = st[2] or 0, count = st[3] or 1, label = st[1] }
      end
      return out
    end,
  }
end

print("=== The command line ===")
do
  local fx = makeFixture()
  local out = fx.run({ "list" })
  test("list names the Tsar Bomba", out:find("Tsar Bomba", 1, true) ~= nil)
  test("list gives its radius", out:find("tsar.-r500") ~= nil)
  out = fx.run({ "sim", "tsar" })
  test("sim tsar: radius 500", out:find("radius 500", 1, true) ~= nil)
  test("sim tsar: fallout (int)(500 * 2.5) = 1250", out:find("rain out to 1250", 1, true) ~= nil)
  test("sim tsar: blast to 1000", out:find("hurts to 1000", 1, true) ~= nil)
  out = fx.run({ "sim", "fleija" })
  test("sim fleija: the jammer warning", out:find("Field Disturber", 1, true) ~= nil)
  out = fx.run({ "sim", "nonsense-bomb" })
  test("an unknown name says how to find one", out:find("warhead list", 1, true) ~= nil)
end
do
  local fx = makeFixture()
  local out = fx.run({ "best", "hydro" })
  test("best hydro: 350", out:find("radius 350", 1, true) ~= nil)
  test("best hydro: lists 2 Tritium-Deuterium-Cakes", out:find("2 x Tritium-Deuterium-Cake", 1, true) ~= nil)
  test("best hydro: 8 of 27 slots", out:find("8 of 27 slots", 1, true) ~= nil)
  out = fx.run({ "best" })
  test("best with no kind lists the kinds", out:find("Thermonuclear", 1, true) ~= nil)
end
do
  local fx = makeFixture()
  local out = fx.run({ "config", "set", "boyRadius", "150" })
  test("config set reports", out:find("Set boyRadius = 150", 1, true) ~= nil)
  test("and saves in the caller's home", (fx.files["/home/tester/.warhead"] or ""):find("cfg boyRadius 150", 1, true) ~= nil)
  out = fx.run({ "sim", "boy" })
  test("the override is used: Little Boy at 150", out:find("radius 150", 1, true) ~= nil)
  fx.run({ "config", "reset" })
  out = fx.run({ "sim", "boy" })
  test("reset puts the mod's 120 back", out:find("radius 120", 1, true) ~= nil)
  out = fx.run({ "config", "set", "boyRadius", "huge" })
  test("a non-number is refused", out:find("needs a number", 1, true) ~= nil)
end
do
  local fx = makeFixture()
  local out = fx.run({ "shelter", "boy", "60", "concrete", "1" })
  test("shelter: 1 block of concrete at half Little Boy's radius holds",
    out:find("holds", 1, true) ~= nil and out:find("NOT", 1, true) == nil)
  out = fx.run({ "shelter", "boy", "5", "dirt", "3" })
  test("shelter: 3 dirt at 5 blocks does not", out:find("will NOT hold", 1, true) ~= nil)
  test("...109 would", out:find("109 blocks", 1, true) ~= nil)
  out = fx.run({ "shelter", "boy", "110", "dirt", "3" })
  test("...and where no number of blocks is enough, none is named",
    out:find("cannot stop it", 1, true) and not out:find("stop it at", 1, true) and not out:find("stops it at", 1, true), out)
  out = fx.run({ "shelter", "boy", "5", "unobtainium" })
  test("an unknown material is named", out:find("Unknown material", 1, true) ~= nil)
end

print()
print("=== Scanning a real bomb through a transposer ===")
do
  -- An Ivy Mike with lenses and core but no deuterium stage (east), and a
  -- custom nuke (south): 2 Explosive Charges, 7 Neptunium, and a stick in
  -- slot 27 that is no ingredient.
  local mike = { size = 8, slots = {} }
  for s = 1, 4 do mike.slots[s] = { "hbm:man_explosive8" } end
  mike.slots[5] = { "hbm:man_core" }
  local custom = { size = 27, slots = {} }
  custom.slots[1] = { "hbm:det_charge", 0, 64 }
  custom.slots[2] = { "hbm:det_charge" }
  for s = 3, 9 do custom.slots[s] = { "hbm:ingot_neptunium" } end
  custom.slots[27] = { "minecraft:stick" }
  local fx = makeFixture({ inventory = fakeInventory({ [5] = mike, [3] = custom }) })
  local out = fx.run({ "scan" })
  test("the Mike is recognised", out:find("east side (8 slots): Ivy Mike", 1, true) ~= nil)
  test("and caught fizzling to 175", out:find("Fizzles to Fat Man's 175", 1, true) ~= nil)
  test("naming the missing deuterium tank", out:find("Deuterium Tank", 1, true) ~= nil)
  test("the custom nuke is read: a 200 fission", out:find("Nuclear blast (MK5), radius 200", 1, true) ~= nil)
  test("the stick is reported as adding nothing", out:find("slot 27 holds minecraft:stick", 1, true) ~= nil)
  out = fx.run({ "scan", "east" })
  test("scan <side> reads one side only", out:find("Ivy Mike", 1, true) ~= nil and out:find("Custom", 1, true) == nil)
end
do
  -- Design from a chest: 1 C-4, 1 Explosive Charge, 5 Pu-239, 6 deuterium cells.
  local chest = { size = 27, slots = {
    [1] = { "hbm:ingot_c4" }, [2] = { "hbm:det_charge" }, [3] = { "hbm:ingot_pu239", 0, 5 },
    [4] = { "hbm:cell", 8, 6 }, [5] = { "hbm:cell", 0, 3 } } }
  local fx = makeFixture({ inventory = fakeInventory({ [4] = chest }) })
  local out = fx.run({ "best", "hydro", "stock", "west" })
  test("best from a chest: 188 with what is there", out:find("radius 188", 1, true) ~= nil)
  test("empty cells are not counted as deuterium", out:find("6 x Deuterium Cell", 1, true) ~= nil)
end
do
  local fx = makeFixture()
  local out = fx.run({ "scan" })
  test("scan with no transposer says so", out:find("no transposer", 1, true) ~= nil)
end

print()
print("=== Settings file ===")
do
  local W = makeFixture().W
  local st = W.newSettings()
  st.cfg.tsarRadius = 400
  st.designs["big one"] = { "det_charge", "det_charge", nil, "td_cake" }
  st.order[1] = "big one"
  st.places[1] = { name = "Base", dx = 120, dz = -40 }
  local back = W.parseSettings(W.serializeSettings(st))
  test("config round-trips", back.cfg.tsarRadius == 400)
  test("a design round-trips, empty slots included",
    back.designs["big one"][1] == "det_charge" and back.designs["big one"][3] == nil
    and back.designs["big one"][4] == "td_cake")
  test("a place round-trips", back.places[1].name == "Base" and back.places[1].dz == -40)
  local hostile = W.parseSettings("WARHEAD1\ncfg print 1\ndesign x\tos.execute,td_cake\nplace 1 2 ok")
  test("unknown config keys and item keys are dropped",
    hostile.cfg.print == nil and hostile.designs.x[1] == nil and hostile.designs.x[2] == "td_cake")
  test("names lose control characters", W.cleanName("a\tb\nc") == "a b c")
end

print()
print("=== The screen ===")
do
  local fx = makeFixture({ W = 50, H = 16 })
  local out = fx.run({})
  test("a 50x16 screen is told the size it needs, and pointed at the commands",
    out:find("80x24", 1, true) ~= nil and out:find("warhead help", 1, true) ~= nil)
end
do
  -- Down to Little Boy, look at the map, back, then open the designer,
  -- ask for the best thermonuclear, decline salting, save it as "big",
  -- and quit.
  local keys = script(
    { DOWN, DOWN },                       -- Custom -> Gadget -> Little Boy
    { char("m") },                        -- the map
    { CTRL_Q },                           -- back to the list
    { char("s") }, { DOWN }, { CTRL_Q },  -- the shelter, one block nearer, back
    { UP, UP, ENTER },                    -- the designer
    { char("b") }, typed("thermo"), { ENTER },   -- best: thermonuclear
    { char("n") },                        -- no salting
    { char("g") }, typed("big"), { ENTER },      -- save as "big"
    { CTRL_Q }, { CTRL_Q })
  local fx = makeFixture({ keys = keys })
  local ok, err = pcall(fx.run, {})
  test("a whole session runs without an error" .. (ok and "" or (" (" .. tostring(err) .. ")")), ok)
  local S = fx.screens
  local function any(pat)
    for _, s in ipairs(S) do if s:find(pat, 1, true) then return true end end
    return false
  end
  test("the list shows Little Boy's report", any("Nuclear blast (MK5), radius 120"))
  test("the map draws its legend", any("one tick kills"))
  test("the map names its scale", any("1 column = "))
  test("the shelter planner shows the distance", any("Distance  49"))
  test("the designer shows the stage table", any("Stages"))
  test("best thermonuclear lands in the grid", any("Tritium-Deut"))
  test("and the outcome reads 350", any("Nuclear blast (MK5) r350"))
  test("the list keeps its label column when it wraps", any("Blocks    carved"))
  local saved = fx.files["/home/tester/.warhead"] or ""
  test("the design is saved under its name", saved:find("design big\t", 1, true) ~= nil)
  test("with the cake in it", saved:find("td_cake", 1, true) ~= nil)
end
do
  -- A one-bit screen draws the map in ASCII.
  local keys = script({ DOWN, DOWN }, { char("m") }, { CTRL_Q }, { CTRL_Q })
  local fx = makeFixture({ keys = keys, depth = 1 })
  local ok = pcall(fx.run, {})
  local found = false
  for _, s in ipairs(fx.screens) do if s:find("#", 1, true) and s:find("%", 1, true) then found = true end end
  test("monochrome: the rings are drawn in ASCII", ok and found)
end

do
  -- On a real TOS the quit label is "^Q / F10". The list's key bar was
  -- built for "^Q" and the headless machine showed it cut to "Qu".
  local fx = makeFixture({ keys = { CTRL_Q }, quitLabel = "^Q / F10" })
  pcall(fx.run, {})
  local bottom = (fx.screens[1] or ""):match("([^\n]*)$") or ""
  test("the key bar ends on the whole way out: " .. bottom:gsub("%s+$", ""),
    bottom:gsub("%s+$", ""):sub(-13) == "^Q / F10 Quit")
  local W = fx.W
  test("fitKeys drops whole hints from the right, never the way out",
    W.fitKeys({ "aaaa", "bbbb", "cccc" }, "QUIT", 18) == "aaaa \194\183 bbbb \194\183 QUIT")
end

print()
print("=== Pop-ups wear a frame ===")
print()

local function rowsOf(screen)
  local rows = {}
  for line in (screen .. "\n"):gmatch("(.-)\n") do rows[#rows + 1] = utf8chars(line) end
  return rows
end
local function firstWith(fx, needle)
  for _, s in ipairs(fx.screens) do if s:find(needle, 1, true) then return s end end
end
local function has(s, needle) return s ~= nil and s:find(needle, 1, true) ~= nil end

do
  -- The designer, Enter on a slot, and a filter that matches nothing.
  local keys = script({ ENTER }, { ENTER }, typed("zzz"), { CTRL_Q }, { CTRL_Q }, { CTRL_Q })
  local fx = makeFixture({ keys = keys })
  pcall(fx.run, {})
  local s = firstWith(fx, "ingredient for slot 1")
  test("the pick list has a title tab", has(s, "╡ ingredient for slot 1 ╞"))
  local rows = rowsOf(s or "")
  local box = 73 - 6                      -- 80 wide: columns 6 to 73
  test("...a top edge", rows[4] and rows[4][6] == "╔" and rows[4][73] == "╗")
  test("...and a bottom edge", rows[21] and rows[21][6] == "╚" and rows[21][73] == "╝")
  local sides = rows[4] ~= nil
  for y = 5, 20 do
    if not (rows[y] and rows[y][6] == "║" and rows[y][73] == "║") then sides = false end
  end
  test("...and both sides on every row, " .. box .. " columns apart", sides)
  test("...with a drop shadow to the right", rows[5] and rows[5][74] == " ")
  local blank = firstWith(fx, "Nothing matches.")
  test("a filter that matches nothing says so", blank ~= nil)
  local inside = rowsOf(blank or "")
  local clean = #inside > 0
  for y = 7, 18 do
    for x = 7, 72 do if inside[y][x] ~= " " then clean = false end end
  end
  test("...and nothing from behind shows through the box", clean)
  test("the key hints sit inside the frame", has(blank, "║ Type to filter · Enter pick"))
end

do
  -- Best design, nuclear: a pick list, then a question too long for the
  -- status row, which was cut there.
  local keys = script({ ENTER }, { char("b") }, typed("thermo"), { ENTER }, { char("n") },
    { CTRL_Q }, { CTRL_Q })
  local fx = makeFixture({ keys = keys })
  pcall(fx.run, {})
  local q = firstWith(fx, "Fill the spare slots")
  test("a question has a Confirm box", has(q, "╡ Confirm ╞"))
  test("...with all of it readable", has(q, "(longer") and has(q, "fallout)?"))
  test("...and no label column made up from its first word", has(q, "║ fallout)?"))
  test("...and the keys it takes", has(q, "Y Yes · N No"))
  test("the pick list before it is gone", q ~= nil and not has(q, "best design"))
end

do
  -- A name longer than the box keeps its end in view, inside the frame.
  local long = string.rep("a", 70) .. "END"
  local keys = script({ ENTER }, { char("g") }, typed(long), { CTRL_Q }, { CTRL_Q }, { CTRL_Q })
  local fx = makeFixture({ keys = keys })
  pcall(fx.run, {})
  local s = fx.screens[#fx.screens - 2]
  test("a prompt has a titled box", has(s, "╡ Save design ╞"))
  test("...and says how to get out", has(s, "Enter OK · ^Q cancel"))
  test("a long entry shows its end, not its start", has(s, "END_"))
  local rows = rowsOf(s or "")
  local framed = false
  for _, r in ipairs(rows) do
    local line = table.concat(r)
    if line:find("END_", 1, true) and r[11] == "║" and r[70] == "║" then framed = true end
  end
  test("...inside the frame", framed)
end

do
  -- A status too long for its row becomes a box rather than being cut.
  local why = "the disk has no room left for this file, and it was the last one you had free"
  local keys = script({ ENTER }, { char("g") }, typed("big"), { ENTER }, { char("x") },
    { CTRL_Q }, { CTRL_Q })
  local fx = makeFixture({ keys = keys, writeError = why })
  pcall(fx.run, {})
  local s = firstWith(fx, "Any key to go on")
  test("a long status opens a box", has(s, "╡ Warhead ╞"))
  test("...with all of it readable", has(s, "NOT saved:") and has(s, "last one you had free"))
  local after = fx.screens[#fx.screens - 1]
  test("...and a key closes it", after ~= nil and not has(after, "Any key to go on"))
end

do
  -- A real refusal is a return, not an error, and has to say why.
  local keys = script({ ENTER }, { char("g") }, typed("big"), { ENTER }, { CTRL_Q }, { CTRL_Q })
  local fx = makeFixture({ keys = keys, writeRefused = "access denied" })
  pcall(fx.run, {})
  test("a refused save says why, not \"false\"", firstWith(fx, "NOT saved: access denied") ~= nil)
end

print()
print("=== What a person does and no test did ===")
do
  local fx = makeFixture({ files = { ["/home/tester/.warhead"] = "WARHEAD1\ndesign big\ttnt,tnt\n" } })
  local out = fx.run({ "sim", "design", "big" })
  test("a saved design is shown, and the whole help is not put under it",
    has(out, 'Custom Nuke "big"') and not has(out, "warhead materials"))
  test("nor under a name it does not know", not has(fx.run({ "sim", "nosuch" }), "warhead materials"))

  for _, words in ipairs({ { "120", "concrete", "thick" }, { "120", "concrete", "2.5" }, { "120.5", "concrete" },
      { "120", "concrete", "-4" }, { "-5", "concrete" } }) do
    local ok, said = pcall(fx.run, { "shelter", "tsar", table.unpack(words) })
    test("shelter tsar " .. table.concat(words, " ") .. ": told how, no error", ok and has(said, "Usage: warhead shelter"))
  end
  test("best tnt radius abc: said, not left out", has(fx.run({ "best", "tnt", "radius", "abc" }), "radius"
    .. " needs a whole number"))
  test("best tnt 50: the word it does not know is named", has(fx.run({ "best", "tnt", "50" }), '"50"'))
  test("config reset of no such key is not \"Reset.\"", has(fx.run({ "config", "reset", "nosuch" }), "Unknown key"))
  test("config set 1e30 is refused: no server has it, and drawing it takes for ever",
    has(fx.run({ "config", "set", "tsarRadius", "1e30" }), "needs a"))
end
do
  -- A letter of another alphabet. string.char takes a byte, and this one
  -- closed the program with whatever was in the designer.
  local cyr = key(16, 1081)
  local fx = makeFixture({ keys = script({ cyr }, { ENTER }, { cyr }, { char("b") }, typed("thermo"), { ENTER },
    { cyr }, { char("n") }, { char("g") }, { cyr }, typed("big"), { ENTER }, { CTRL_Q }, { CTRL_Q }) })
  local ok, err = pcall(fx.run, {})
  test("a Cyrillic key ends nothing, in any view", ok)
  if not ok then print("    " .. tostring(err)) end
  test("...the work goes on, and a name takes it", has(fx.files["/home/tester/.warhead"], "design " .. utf8.char(1081) .. "big\t"))
end
do
  -- The key that asked for the scan is let go while its report is up.
  local mike = { size = 8, slots = { { "hbm:man_explosive8" } } }
  local fx = makeFixture({ inventory = fakeInventory({ [5] = mike }),
    keys = script({ char("k") }, { { "key_up", "kbd", 107, 37 } }, { char("x") }, { CTRL_Q }) })
  pcall(fx.run, {})
  local n = 0
  for _, s in ipairs(fx.screens) do if has(s, "As loaded. Any key") then n = n + 1 end end
  test("a scanned bomb's report stays up until a key is pressed", n == 2)
end
do
  -- ^B, something else on the screen, and back. A box that was not drawn
  -- again left its keys to go to something nobody could see.
  local function away(fx) for y = 1, #fx.rows do for x = 1, #fx.rows[y] do fx.rows[y][x] = "?" end end end
  for _, case in ipairs({
      { "a pick list", { { ENTER }, { ENTER } }, "ingredient for slot 1" },
      { "a question", { { ENTER }, { char("b") }, typed("thermo"), { ENTER } }, "Fill the spare slots" },
      { "a prompt", { { ENTER }, { char("g") }, typed("half a name") }, "half a name_" } }) do
    local keys = script(table.unpack(case[2]))
    keys[#keys + 1] = away; keys[#keys + 1] = { "tos_focus" }
    local fx = makeFixture({ keys = keys })
    local ok = pcall(fx.run, {})
    local s = fx.screens[#keys + 1]
    test("back from ^B, " .. case[1] .. " is drawn again", ok and has(s, case[3]) and not has(s, "??"))
  end
end
do
  -- Slots filled in by hand, and out.
  local work = { { ENTER }, typed("tnt"), { ENTER } }
  local function with(...) local k = {}; for _, w in ipairs(work) do k[#k + 1] = w end
    for _, w in ipairs({ ... }) do k[#k + 1] = w end; return script(table.unpack(k)) end
  local fx = makeFixture({ keys = with({ CTRL_Q }, { CTRL_Q }, { DOWN }, { CTRL_Q }, { CTRL_Q }) })
  pcall(fx.run, {})
  test("leaving with a design that is not saved says so first", firstWith(fx, "is not saved") ~= nil)
  test("...a second time leaves, but only straight after (" .. #fx.screens .. " keys)", #fx.screens == 10)
  fx = makeFixture({ keys = with({ char("g") }, typed("mine"), { ENTER }, { CTRL_Q }, { CTRL_Q }) })
  pcall(fx.run, {})
  test("...and a saved one goes at once", firstWith(fx, "is not saved") == nil)
  fx = makeFixture({ files = { ["/home/tester/.warhead"] = "WARHEAD1\ndesign big\ttd_cake\n" },
    keys = with({ char("l") }, { char("n") }, { CTRL_Q }) })
  pcall(fx.run, {})
  test("loading another asks before the one on the screen goes", firstWith(fx, "is not saved") ~= nil
    and has(fx.screens[8], " 1 Gunpowder"))
end
do
  -- Two of them open, on two seats or behind ^B, or the command beside the
  -- screen: each has read the file once.
  local function other(fx)
    fx.files["/home/tester/.warhead"] = "WARHEAD1\ncfg tsarRadius 400\ndesign theirs\ttnt\n"
  end
  local fx = makeFixture({ keys = script({ ENTER }, { other }, { char("g") }, typed("mine"), { ENTER }, { CTRL_Q }, { CTRL_Q }) })
  pcall(fx.run, {})
  local text = fx.files["/home/tester/.warhead"] or ""
  test("saving keeps what was saved from elsewhere meanwhile", has(text, "design theirs\t") and has(text, "design mine\t")
    and has(text, "cfg tsarRadius 400"))
  fx = makeFixture({ keys = script({ ENTER }, { other }, { char("g") }, typed("theirs"), { ENTER }, { char("n") }, { CTRL_Q }, { CTRL_Q }) })
  pcall(fx.run, {})
  test("...and one of theirs is not written over unasked", firstWith(fx, "called theirs already") ~= nil
    and has(fx.files["/home/tester/.warhead"], "design theirs\ttnt\n"))

  -- A disk that will not read is not an empty file.
  fx = makeFixture({ files = { ["/home/tester/.warhead"] = "WARHEAD1\ndesign big\ttnt\n" }, readError = "i/o error" })
  local out = fx.run({ "config", "set", "tsarRadius", "400" })
  test("settings that cannot be read are not written over",
    has(fx.files["/home/tester/.warhead"], "design big\t") and has(out, "Not saved"))

  local keys = script({ DOWN }, { char("m") }, { char("x") }, { ENTER }, { CTRL_Q }, { CTRL_Q })
  fx = makeFixture({ keys = keys, writeRefused = "access denied",
    files = { ["/home/tester/.warhead"] = "WARHEAD1\nplace 1 2 base\n" } })
  pcall(fx.run, {})
  test("a place that could not be removed for good says so", firstWith(fx, "access denied") ~= nil)
end

do
  -- One bit: the frame is ASCII, like the rest of a mono screen.
  local keys = script({ ENTER }, { ENTER }, { CTRL_Q }, { CTRL_Q }, { CTRL_Q })
  local fx = makeFixture({ keys = keys, depth = 1 })
  pcall(fx.run, {})
  local s = firstWith(fx, "ingredient for slot 1")
  test("monochrome: the frame is ASCII", has(s, "[ ingredient for slot 1 ]") and has(s, "+====="))
  test("...and no shadow is painted", s ~= nil and not has(s, "╔"))
end

print()
print(string.format("Results: %d passed, %d failed", passed, failed))
if failed > 0 then os.exit(1) end
print("All tests passed.")
