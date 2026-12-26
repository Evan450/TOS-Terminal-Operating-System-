-- ╔══════════════════════════════════════════════════════════════╗
-- ║  Regression Test: the next person gets their own settings      ║
-- ║                                                                ║
-- ║  A login applied a saved theme and language, and did nothing   ║
-- ║  for somebody without them: they got the last person's. With   ║
-- ║  `theme color fg 0x000000` that was a login screen and a shell ║
-- ║  in black on black until the machine was restarted. And        ║
-- ║  `lang en` on a machine in another language said "saved to     ║
-- ║  your profile" and was gone at the next login.                 ║
-- ╚══════════════════════════════════════════════════════════════╝
-- Run: lua usr/lib/tests/test_next_person_settings.lua   (from TOS-Dev)

local passed, failed = 0, 0
local function test(name, cond, detail)
  if cond then passed = passed + 1; print("  PASS: " .. name)
  else
    failed = failed + 1
    print("  FAIL: " .. name .. (detail ~= nil and ("  (" .. tostring(detail) .. ")") or ""))
  end
end
package.path = "tos/?.lua;" .. package.path
local serialize = require("kernel.serialize")

local files = { ["/usr/lang/ru.lang"] = serialize.encode({ meta = { code = "ru", name = "Russkij" },
  strings = { ["login.username"] = "Imya:" } }) }
local fs = {
  exists = function(p) return files[p] ~= nil or p == "/usr/lang" end,
  readFile = function(p) return files[p] end,
  writeFile = function(p, d) files[p] = d; return true end,
  list = function() return { "ru.lang" } end,
}
local screen = {}
local cfg = { language = "en" }
local theme, i18n, profile = require("kernel.theme"), require("kernel.i18n"), require("kernel.profile")
theme.init({ display = { setTheme = function(t) screen = t end }, securefs = fs, serialize = serialize })
i18n.init({ fs = fs, serialize = serialize, config = { get = function(k) return cfg[k] end } })
_G._TOS = { theme = theme, i18n = i18n, profile = profile }
profile.init({ securefs = fs, serialize = serialize, theme = theme })

local function person(name) return { user = name, tier = 1, home = "/home/" .. name } end
--- The two calls spawnShellForSeat makes.
local function login(name)
  local s = person(name)
  theme.applyForUser(s)
  profile.apply(profile.load(s), { session = s })
end

theme.apply("default")
local usual = screen.fg
print("=== colours ===")
theme.setColor("fg", 0x000000)
test("somebody's colour is on the screen", screen.fg == 0x000000 and usual ~= 0x000000)
login("bob")
test("bob, who has saved none, gets the default", screen.fg == usual, screen.fg)
theme.apply("nord"); theme.saveForUser(person("alice"))
local nord = screen.fg
login("bob"); login("alice")
test("alice, who has saved one, gets hers", theme.current().preset == "nord" and screen.fg == nord)
files["/home/carl/.theme.cfg"] = "{{{ not a theme"
login("carl")
test("one that cannot be read is the default as well", theme.current().preset == "default",
  theme.current().preset)

print("=== language ===")
i18n.setLanguage("ru")
local p = profile.load(person("alice")); p.lang = "ru"
profile.save(p, person("alice"))
login("bob")
test("bob gets the machine's language, not the last person's", i18n.language() == "en", i18n.language())
login("alice")
test("alice gets the one she chose", i18n.language() == "ru", i18n.language())

print("=== `lang en` where the machine speaks another ===")
do
  local bench = dofile("usr/lib/tests/fixture_shell.lua")
  local seen
  local b = bench.new({ user = "alice", put = { ["/usr/lang/ru.lang"] = files["/usr/lang/ru.lang"] } })
  local prof = require("kernel.profile")
  local save = prof.save
  prof.save = function(q, s) seen = q.lang; return save(q, s) end
  b.cmd("lang en")
  test("it is written down", seen == "en", seen)

  b = bench.new({ user = "alice", ui = "panels", put = { ["/usr/lang/ru.lang"] = files["/usr/lang/ru.lang"] } })
  require("kernel.i18n").init({ fs = fs, serialize = serialize })
  b.cmd("settings"); b.key("tab"); b.key("tab"); b.key("tab")
  test("Settings has the page", b.screen():find("Current: English", 1, true) ~= nil, b.screen())
  b.key("right")
  test("...and names the language it has just changed to",
    b.screen():find("Current: Russkij", 1, true) ~= nil, b.screen())
end

print("=== the login screen after them ===")
do
  local fh = assert(io.open("tos/kernel/init.lua", "rb"))
  local src = fh:read("a"):gsub("\r\n", "\n"); fh:close()
  local fn = src:match("\n  local function spawnLoginProcess(%(dIdx%).-\n  end)\n")
  local function seats(n)
    local env = setmetatable({
      screenMod = { displayProxy = function() return {} end, count = function() return n end },
      proc = { spawn = function() return 7 end, setForeground = function() end,
        endPrograms = function() end },
    }, { __index = _G })
    return assert(load("return function" .. fn, "=spawnLoginProcess", "t", env))()
  end
  _G._TOS = { theme = theme, i18n = i18n }
  i18n.setLanguage("ru"); theme.apply("nord")
  pcall(seats(2), 1)
  test("with another seat, nothing changes under whoever is there",
    i18n.language() == "ru" and theme.current().preset == "nord")
  pcall(seats(1), 1)
  test("the only seat gets the machine's language back", i18n.language() == "en", i18n.language())
  test("...and the default colours", theme.current().preset == "default", theme.current().preset)
end

print()
print(string.format("Results: %d passed, %d failed", passed, failed))
if failed > 0 then print("*** TESTS FAILED ***"); os.exit(1) end
print("All tests passed.")
