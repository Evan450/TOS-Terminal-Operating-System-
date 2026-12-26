-- ╔══════════════════════════════════════════════════════════════╗
-- ║  Test: the graphical installer asks, and says what went wrong  ║
-- ║                                                                ║
-- ║  `pkg install app` asks before it upgrades a library other     ║
-- ║  packages use. The picker (`pkg install` with no name) did     ║
-- ║  not: app failed there with "installing 'app'" in its row,     ║
-- ║  15 characters of a sentence that named the way out, and the   ║
-- ║  rest was shown nowhere.                                       ║
-- ║                                                                ║
-- ║  The real pkg command, package manager, picker and dialogs, on ║
-- ║  a fake 80x25 screen and a disk that is a table.               ║
-- ╚══════════════════════════════════════════════════════════════╝
-- Run: lua usr/lib/tests/test_picker_shared_upgrade.lua   (from TOS-Dev)

local passed, failed = 0, 0
local function test(name, cond, detail)
  if cond then passed = passed + 1; print("  PASS: " .. name)
  else
    failed = failed + 1
    print("  FAIL: " .. name .. (detail ~= nil and ("  (" .. tostring(detail) .. ")") or ""))
  end
end

local here = ((arg and arg[0]) or "usr/lib/tests/x"):gsub("[^/\\]*$", "")
local D = dofile(here .. "fixture_pkgdisk.lua")()

local W, H, grid = 80, 25, {}
for y = 1, H do grid[y] = {}; for x = 1, W do grid[y][x] = " " end end
local gpu = {
  getResolution = function() return W, H end, getDepth = function() return 8 end,
  setForeground = function() end, setBackground = function() end,
  set = function(x, y, s)
    for ch in tostring(s):gmatch("[%z\1-\127\194-\244][\128-\191]*") do
      if grid[y] and x >= 1 and x <= W then grid[y][x] = ch end
      x = x + 1
    end
  end,
  fill = function(x, y, w, h, ch)
    for yy = y, y + h - 1 do
      for xx = x, x + w - 1 do if grid[yy] and xx >= 1 and xx <= W then grid[yy][xx] = ch end end
    end
  end,
}
local function screen()
  local rows = {}
  for y = 1, H do rows[y] = table.concat(grid[y]) end
  return table.concat(rows, "\n")
end
package.loaded["component"].list = function(kind)
  local done = kind ~= "gpu"
  return function() if not done then done = true; return "gpu-1" end end
end
package.loaded["component"].proxy = function() return gpu end

-- Keys: each step is { ch, code } or a function that looks at the screen
-- first and returns one.
local steps
package.loaded["computer"].pullSignal = function()
  local step = table.remove(steps, 1) or error("the picker asked for more keys than the test has")
  if type(step) == "function" then step = step() end
  return "key_down", "kb", step[1], step[2]
end
local ENTER, SPACE, ALL = { 13, 28 }, { 32, 57 }, { 97, 30 }

local function lib(name, version, requires)
  return { name = name, version = version, kind = "lib", requires = requires },
    { ["/usr/lib/" .. name .. ".lua"] = "return '" .. name .. " " .. version .. "'" }
end
local function version(name) local m = D.pkg.info(name); return m and m.version end

-- lib 1.0.0 installed and used by `old`. On the disk: app, which needs a
-- newer lib, that lib, and fine, which needs nothing.
D.put("/usr/repo", lib("lib", "1.0.0"))
D.put("/usr/repo", lib("old", "1.0.0", { "lib" }))
assert(D.install("lib")); assert(D.install("old"))
D.fs.remove("/usr/repo/old")
D.put("/usr/repo", lib("app", "1.0.0", { "lib >=2.0" }))
D.put("/usr/repo", lib("fine", "1.0.0"))
D.put("/var/repo", lib("lib", "2.0.0"))

print("=== the question ===")
local box, done
steps = { ALL, ENTER, function() box = screen(); return ENTER end,
  function() done = screen(); return SPACE end }
local out = D.shell("install")
test("it asks before a shared library moves up", box and box:find("Upgrade a shared package?", 1, true), box)
test("...naming both versions and who else uses it",
  box and box:find("lib 1.0.0 -> 2.0.0", 1, true) and box:find("old also uses", 1, true), box)
test("Enter alone is no", version("app") == nil and version("lib") == "1.0.0", tostring(version("lib")))
test("...and the rest is installed", version("fine") == "1.0.0")
test("the box is gone afterwards", done and not done:find("Upgrade a shared", 1, true), done)
test("the shell says what was not installed, and why in full",
  out:find("app", 1, true) and out:find("not installed: lib stays at 1.0.0", 1, true), out)

box = nil
steps = { ALL, ENTER, function() box = screen(); return { 117, 22 } end, SPACE }   -- u = Upgrade
out = D.shell("install")
test("yes installs it, with the newer library", version("app") == "1.0.0" and version("lib") == "2.0.0",
  tostring(version("app")) .. " " .. tostring(version("lib")) .. "\n" .. tostring(box))
test("...and the shell has nothing to report", not out:find("ot installed", 1, true), out)

print("=== a package that can not go in ===")
D.put("/usr/repo", lib("needy", "1.0.0", { "lib >=9.0" }))
steps = { ALL, ENTER, SPACE }
out = D.shell("install")
test("the whole reason is on the shell's screen", out:find("needy", 1, true) and out:find(">=9.0", 1, true), out)

print(string.format("\nResults: %d passed, %d failed", passed, failed))
if failed > 0 then print("*** TESTS FAILED ***"); os.exit(1) end
print("All tests passed.")
