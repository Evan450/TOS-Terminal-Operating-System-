-- ╔══════════════════════════════════════════════════════════════╗
-- ║  Regression Test: a key draws what it changed, and all of it ║
-- ║                                                              ║
-- ║  A graphics card answers only so many calls in a tick. A     ║
-- ║  program that draws its whole screen for each key falls      ║
-- ║  behind the typing: write showed 11 of 26 letters a second   ║
-- ║  after they were typed, on a tier 1 machine with a page of   ║
-- ║  text. So these programs leave a row alone that is as it was. ║
-- ║  Counted here on the real programs, and what is on the       ║
-- ║  screen is compared with a screen drawn whole.               ║
-- ╚══════════════════════════════════════════════════════════════╝
-- Run: lua build/test_redraw.lua   (from the TOS-Extras root)
-- calc has the same checks in modules/calc/test_calc_screen.lua.

local passed, failed = 0, 0
local function test(name, cond, detail)
  if cond then passed = passed + 1; print("  PASS: " .. name)
  else failed = failed + 1; print("  FAIL: " .. name .. (detail and "  (" .. tostring(detail) .. ")" or "")) end
end

local ROOT = ((arg and arg[0]) or "build/test_redraw.lua"):gsub("\\", "/"):gsub("[^/]*$", "") .. "../"
local rig = dofile(ROOT .. "build/rig.lua")(ROOT)

--- A machine with `pkgs` on it, whose card counts what it is asked and keeps
--- every cell's two colours. A program is given a copy of the card once, so
--- each program needs a machine of its own.
local function machine(W, H, pkgs, components)
  local m = rig.machine({ W = W, H = H, components = components })
  for _, p in ipairs(pkgs) do m.install(p) end
  local gpu, calls, fg, bg, tone, real = m.screen.gpu, 0, 0xFFFFFF, 0, {}, {}
  for _, f in ipairs({ "set", "fill", "setForeground", "setBackground" }) do
    real[f] = gpu[f]
    gpu[f] = rig.method(function(a, b, c, d, e)
      calls = calls + 1
      if f == "setForeground" then fg = a elseif f == "setBackground" then bg = a
      else
        local w, h = f == "set" and utf8.len(c) or c, f == "set" and 1 or d
        for y = b, b + h - 1 do for x = a, a + w - 1 do tone[y * 200 + x] = fg .. "/" .. bg end end
      end
      return real[f](a, b, c, d, e)
    end)
  end
  local function picture()
    local t = { m.screen.text() }
    for y = 1, H do for x = 1, W do t[#t + 1] = tostring(tone[y * 200 + x]) end end
    return table.concat(t, " ")
  end
  --- Run `cmd` with these keys. Returns the pictures before each key, what
  --- the card was asked for since the key before, and why it ended.
  return function(cmd, args, keys)
    m.reset(); m.keys(table.unpack(keys))
    local shots, asked = {}, {}
    calls = 0
    m.onKey = function(_, k)
      shots[#shots + 1], asked[#asked + 1], calls = picture(), calls, 0
      if k and k.signal and k.signal[1] == "BLANK" then
        real.fill(1, 1, W, H, " "); tone = {}
      end
    end
    local _, err = m.run(cmd, table.unpack(args))
    m.onKey = nil
    return shots, asked, err
  end, m
end

local long = {}
for i = 1, 80 do long[i] = "line " .. i .. " of a text that is a bit longer than a small screen, so it folds." end
long = table.concat(long, "\n")

local HTML = "<h1>Top</h1>" .. ("<p>A paragraph with a <a href='/x'>link</a> in it.</p>"):rep(40)
local internet = {
  address = "1e000000-0000-4000-8000-000000000001", type = "internet",
  isHttpEnabled = rig.method(function() return true end),
  isTcpEnabled = rig.method(function() return true end),
  request = rig.method(function()
    local given = false
    return {
      finishConnect = function() return true end,
      response = function() return 200, "OK", { ["Content-Type"] = { "text/html" } } end,
      read = function() if given then return nil end; given = true; return HTML end,
      close = function() end,
    }
  end),
}

--- `key` is pressed after `before`; `most` is what it may ask of the card.
local PROGRAMS = {
  { cmd = "write", args = { "/root/t.txt" }, pkgs = { "modules/printer", "modules/write" },
    keys = {
      { "a letter", {}, "a", 40 },
      { "the cursor, a line down", {}, "down", 40 },
    },
    after = {
      ["a letter"] = { "abc" },
      ["a new line"] = { "abc", "enter", "enter" },
      ["a page down and up"] = { "pgdn", "pgdn", "pgup" },
      ["the help"] = { "f1", "enter", "x" },
      ["the pages"] = { "f5", "pgdn", "f5" },
      ["in the pages"] = { "f5", "pgdn" },
      ["a title taken back"] = { "f4", "Report", "^q" },
      ["a title"] = { "f4", "Report", "enter" },
      ["a warning gone again"] = { "enter", "up", ".color x", "down", "up", "back", "back" },
      ["a quit not meant"] = { "x", "^q", "^q" },
    } },
  { cmd = "prefab", args = { "new", "8", "4", "8", "Hut" }, pkgs = { "modules/prefab" },
    keys = {
      { "a block", {}, " ", 110 },
      { "the cursor", {}, "right", 60 },
      { "the cursor, beside a corner", { "r", "right" }, "right", 70 },
    },
    after = {
      ["a block"] = { " ", "right", " ", "del" },
      ["a corner"] = { "r", "right", "down", "right" },
      ["a filled box"] = { "r", "right", "down", "r", "left" },
      ["another slice"] = { " ", "pgup", "right" },
      ["another view"] = { " ", "y", "down" },
      ["a pop-up"] = { " ", "m", "enter", "right" },
      ["a question"] = { " ", "^q", "n" },
      ["one more block"] = { "a", "minecraft:glass", "enter", "Glass", "enter", "right" },
    } },
  { cmd = "prefab", args = { "base", "6", "6", "Hut" }, pkgs = { "modules/prefab" }, name = "prefab base",
    keys = { { "the cursor", {}, "right", 90 } },
    after = {
      ["a room"] = { " ", "right", "right", " " },
      ["a room turned and gone"] = { " ", "r", "right", "left", "del" },
      ["another part"] = { "tab", "tab", " " },
      ["a report"] = { " ", "m", "enter", "right" },
      ["a corner far off"] = { "down", "down", "down", "down", "down", "right", "right", "right", "right", "right" },
    } },
  { cmd = "warhead", args = {}, pkgs = { "modules/warhead" }, least = 80,
    keys = { { "the next design", { "down" }, "down", 90 } },
    after = {
      ["a move"] = { "down", "down", "up" },
      ["a design of one's own"] = { "enter", "right", "right" },
      ["an ingredient"] = { "enter", "u", "enter", "right" },
      ["a map"] = { "down", "m" },
      ["a map left"] = { "down", "m", "^q", "down" },
      ["a shelter"] = { "down", "s", "down", "right", "+" },
      ["the settings and back"] = { "c", "down", "^q", "down" },
    } },
  { cmd = "web", args = { "http://example.com/" }, pkgs = { "web/browser" }, components = { internet = internet },
    keys = { { "a scroll past the end", { "end" }, "down", 20 } },
    after = {
      ["a scroll"] = { "down", "down", "pgdn", "up" },
      ["a link"] = { "1", "enter", "down" },
      ["part of an address"] = { "o", "abc" },
      ["an address taken back"] = { "o", "abc", "^q", "down" },
    } },
}

for _, size in ipairs({ { 50, 16 }, { 80, 25 }, { 160, 50 } }) do
  local W, H = size[1], size[2]
  for _, p in ipairs(PROGRAMS) do if W >= (p.least or 0) then
    print()
    print("=== " .. (p.name or p.cmd) .. ", " .. W .. "x" .. H .. " ===")
    local watch, m = machine(W, H, p.pkgs, p.components)
    m.fs.writeFile("/root/t.txt", long)
    local function run(keys) return watch(p.cmd, p.args, keys) end
    for _, k in ipairs(p.keys) do
      local keys = { table.unpack(k[2]) }
      keys[#keys + 1] = k[3]
      local _, asked, why = run(keys)
      local n = asked[#asked]
      test("the whole screen is drawn first", asked[1] and asked[1] > 40, why)
      test(k[1] .. " asks the card at most " .. k[4] .. " times", #asked == #keys + 1 and n <= k[4], n)
    end
    for name, keys in pairs(p.after) do
      local script = { table.unpack(keys) }
      script[#script + 1], script[#script + 2] = { "BLANK" }, { "tos_focus" }
      local shots, _, why = run(script)
      local n = #shots
      test("after " .. name .. ": the screen is as if drawn whole",
        n > 2 and why and why:find("still open", 1, true) and shots[n] == shots[n - 2], why)
    end
  end end
end

print()
print(string.format("Results: %d passed, %d failed", passed, failed))
if failed > 0 then print("*** TESTS FAILED ***"); os.exit(1) end
print("All tests passed.")
