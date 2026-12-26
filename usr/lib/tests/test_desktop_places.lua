-- ╔══════════════════════════════════════════════════════════════╗
-- ║  Test: the tiles stand where ~/.desktop.cfg says              ║
-- ║                                                               ║
-- ║  A real seat (fixture_shell.lua) with a layout on its disk:   ║
-- ║  empty places are drawn as empty, the arrows go over them,    ║
-- ║  Alt+1-9 opens what stands at that place, the pages follow    ║
-- ║  the places, and a tier-1 list and a bigger screen have the   ║
-- ║  same order. A file that cannot be used costs the layout and  ║
-- ║  not the Desktop.                                             ║
-- ╚══════════════════════════════════════════════════════════════╝
-- Run: lua usr/lib/tests/test_desktop_places.lua   (from TOS-Dev)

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
local function has(s, w) return s:find(w, 1, true) ~= nil end
local here = ((arg and arg[0]) or ""):gsub("[^/\\]*$", "")
local bench = dofile(here .. "fixture_shell.lua")

local CFG = "/home/alice/.desktop.cfg"
local LAYOUT = [[return { version = 1, grid = { 5, 3 }, tiles = {
  { id = "monitor", at = 3 }, { id = "settings", at = 11 }, { id = "help", at = 17, name = "Read me", sign = "H" },
  { id = "tutorial", hidden = true }, { id = "logout", at = 1 }, { id = "actions", hidden = true },
  { id = "sc:1", name = "Who", run = "whoami", at = 5 },
} }]]
local function seat(o)
  o = o or {}
  o.user, o.ui = o.user or "alice", "panels"
  local b = bench.new(o)
  if b.S.tabs[1].view ~= "tiles" then b.key("f2") end
  return b
end
local function alt(b, n) b.send("key_down", "kb", 0, n + 1, "player") end
local function tab(b) return b.S.tabs[1] end
local function sel(b) return tab(b).apps[tab(b).sel].id end
--- The place on the page a label is drawn at (5 columns of 16 cells, rows of 5).
local function placeOf(b, label)
  for y, row in ipairs(b.rows()) do
    local x = y >= 4 and y <= 21 and row:find(label, 1, true)
    if x then
      x = #row:sub(1, x - 1):gsub("[\128-\191]", "") + 1
      return math.floor((y - 4) / 5) * 5 + math.floor((x - 2) / 16) + 1
    end
  end
end

print("=== drawn where they were put ===")
local b = seat({ put = { [CFG] = LAYOUT } })
eq("Log Out at 1", 1, placeOf(b, "Log Out"))
eq("Monitor at 3", 3, placeOf(b, "Monitor"))
eq("Settings at 11", 11, placeOf(b, "Settings"))
eq("the shortcut at 5", 5, placeOf(b, "Who"))
eq("the hidden one nowhere", nil, placeOf(b, "Tutorial"))
test("two pages, because one stands on the second", has(b.screen(), "page 1/2") and has(b.screen(), "5 tiles"), b.screen())

print("=== the arrows go over the gaps ===")
eq("Log Out is first", "logout", sel(b))
b.key("right"); eq("right: the next tile", "monitor", sel(b))
b.key("right"); eq("...and the next", "sc:1", sel(b))
b.key("down"); eq("down: the nearest one below, two rows on", "settings", sel(b))
b.key("up"); eq("up: the nearest in the row above that has any", "logout", sel(b))
b.key("pgdn"); eq("the next page", "help", sel(b))
test("...is drawn, with its own name and sign", has(b.screen(), "Read me") and has(b.screen(), "page 2/2")
  and not has(b.screen(), "Monitor"), b.screen())
eq("...at its place on it", 2, placeOf(b, "Read me"))
b.key("pgup"); eq("and back", "monitor", sel(b))
b.key("end"); eq("End: the last tile", "help", sel(b))
b.key("home"); eq("Home: the first", "logout", sel(b))

print("=== opening by place ===")
alt(b, 5)
test("Alt+5 opens what stands at 5", has(b.screen(), "alice") and sel(b) == "sc:1" and not has(b.screen(), "page 2"), b.screen())
alt(b, 2)
eq("Alt+2 is an empty place and does nothing", "sc:1", sel(b))

print("=== other screens ===")
local function order(x)
  local t = {}
  for i, a in ipairs(tab(x).apps) do t[i] = a.id .. "@" .. a.at end
  return table.concat(t, " ")
end
local want = "logout@1 monitor@2 sc:1@3 settings@4 help@5"
b.S.tier = 1; b.key("f2"); b.key("f2")
eq("the list keeps the order without the gaps", want, order(b))
test("...numbered from 1", has(b.screen(), "[2] ▒ Monitor") and has(b.screen(), "[5] H Read me"), b.screen())
alt(b, 2); eq("...and Alt+2 is its second line", "monitor", sel(b))
b = seat({ w = 160, h = 50, put = { [CFG] = LAYOUT } })
b.D.getGpu().setResolution(160, 50)
b.send("screen_resized", "screen0", 160, 50)
eq("so does a bigger screen, from the moment it is one", want, order(b))
test("...of 50 rows", b.S.H == 50 and b.S.W == 160, b.S.W .. "x" .. b.S.H)

print("=== a new package moves nobody ===")
b = seat({ put = { [CFG] = LAYOUT, ["/home/alice/.launcher.cfg"] = 'return { items = { { label = "Lamp", run = "echo on" } } }' } })
eq("an entry of ~/.launcher.cfg takes the first free place", 2, placeOf(b, "Lamp"))
eq("...and Monitor stays", 3, placeOf(b, "Monitor"))

print("=== no file, a broken one, the machine's ===")
b = seat()
eq("no file: the shipped order", "monitor@1 settings@2 help@3 tutorial@4 logout@5 actions@6", order(b))
test("...and what reads one is not loaded", package.loaded["shell.panels.deskmodel"] == nil)
b = seat({ put = { [CFG] = "return { tiles = {{{{" } })
eq("a broken file: the shipped order", "monitor@1 settings@2 help@3 tutorial@4 logout@5 actions@6", order(b))
test("...and a line that says so", has(b.screen(), "it is damaged"), b.screen())
b = seat({ put = { [CFG] = "return { tiles = { } } --" .. string.rep("x", 9000) } })
test("one over 8 KB is not read", has(b.screen(), "over 8 KB"), b.screen())
b = seat({ put = { ["/etc/desktop.cfg"] = 'return { version = 1, tiles = { { id = "logout", at = 1 } } }' } })
eq("the machine's, for somebody without their own", "logout@1 monitor@2 settings@3 help@4 tutorial@5 actions@6", order(b))
b = seat({ put = { ["/etc/desktop.cfg"] = 'return { version = 1, tiles = { { id = "logout", at = 1 } } }',
  [CFG] = 'return { version = 1, tiles = { { id = "help", at = 1 } } }' } })
eq("...and not for who has one", "help@1 monitor@2 settings@3 tutorial@4 logout@5 actions@6", order(b))

print("=== the Desktop tab of split mode ===")
b = seat({ put = { [CFG] = LAYOUT }, before = function() _G._TOS.bootcfg.ui = "split" end })
b.cmd("desktop")
local d
for _, t in ipairs(b.S.tabs) do if t.type == "desktop" then d = t end end
test("the same places", d ~= nil and d.apps[1].id == "logout" and has(b.screen(), "Who"), b.screen())
b.key("right"); b.type("3")
eq("a bare digit opens by place there", "monitor", d.apps[d.sel].id)

print("")
print(string.format("Results: %d passed, %d failed", passed, failed))
if failed > 0 then print("*** TESTS FAILED ***"); os.exit(1) end
print("All tests passed.")
