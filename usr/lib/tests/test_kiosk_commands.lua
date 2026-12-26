-- ╔══════════════════════════════════════════════════════════════╗
-- ║  Regression Test: the kiosk's own commands, run for real      ║
-- ║                                                               ║
-- ║  `ls` is on the list a kiosk ships with, and with no folder   ║
-- ║  named it died: "kiosk.lua:52: attempt to index a nil value". ║
-- ║  The kiosk had a path resolver of its own, which knew neither ║
-- ║  an empty path nor `~` nor `..`. test_kiosk_input.lua fakes   ║
-- ║  the command table, so no real command had ever met it.       ║
-- ║                                                               ║
-- ║  `help` printed the whole built-in reference, rm and mkdir    ║
-- ║  and the function keys included, to a visitor who may run     ║
-- ║  eight commands. A quoted name was split at its space.        ║
-- ╚══════════════════════════════════════════════════════════════╝
-- Run: lua usr/lib/tests/test_kiosk_commands.lua   (from TOS-Dev)

local passed, failed = 0, 0
local function test(name, cond, detail)
  if cond then passed = passed + 1; print("  PASS: " .. name)
  else
    failed = failed + 1
    print("  FAIL: " .. name .. (detail ~= nil and ("  (" .. tostring(detail) .. ")") or ""))
  end
end

local here = (arg and arg[0]) or "usr/lib/tests/test_kiosk_commands.lua"
local base = here:gsub("[^/\\]*$", "")
package.path = base .. "../../../tos/?.lua;tos/?.lua;" .. package.path

-- ── A machine with three folders on it ───────────────────────────
local FILES = {
  ["/public"] = { "map.txt", "opening hours.txt", "maps/" },
  ["/public/maps"] = { "cellar.txt" },
  ["/public/map.txt"] = "the ground floor",
  ["/public/opening hours.txt"] = "nine to five",
  ["/public/maps/cellar.txt"] = "mind the step",
}
local function normalize(p)
  local out = {}
  for part in tostring(p):gmatch("[^/]+") do
    if part == ".." then out[#out] = nil elseif part ~= "." then out[#out + 1] = part end
  end
  return "/" .. table.concat(out, "/")
end
local function at(p) return FILES[normalize(p)] end
local SECUREFS = {
  normalize = normalize,
  join = function(...) return normalize(table.concat({ ... }, "/")) end,
  exists = function(p) return at(p) ~= nil end,
  isDirectory = function(p) return type(at(p)) == "table" end,
  list = function(p) return at(p) end,
  size = function(p) return type(at(p)) == "string" and #at(p) or 0 end,
  lastModified = function() return 0 end,
  readFile = function(p) return type(at(p)) == "string" and at(p) or nil end,
  open = function(p)
    local left = type(at(p)) == "string" and at(p) or nil
    return left and { read = function() local d = left; left = nil; return d end, close = function() end }
  end,
}
local session = { user = "kiosk", tier = 1, home = "/public" }
local USERS = {
  getSession = function() return session end,
  currentSession = function() return session end,
  canAccessAs = function(_, p, mode) return mode == "r" and normalize(p):sub(1, 7) == "/public" end,
  logout = function() end,
}
local shown = {}
local DISPLAY = {
  getTheme = function() return { fg = 1, bg = 0, error = 2, dim = 3, title = 4, highlight = 5 } end,
  getSize = function() return 80, 25 end,
  clear = function() shown = {} end, fill = function() end,
  set = function(_, _, s) shown[#shown + 1] = tostring(s) end,
}
_G._TOS = { users = USERS, display = DISPLAY, net = nil, config = {}, securefs = SECUREFS,
            log = function() end, version = "test" }

local keys = {}
package.loaded["computer"] = {
  uptime = function() return 0 end,
  totalMemory = function() return 1048576 end, freeMemory = function() return 524288 end,
  pullSignal = function()
    local k = table.remove(keys, 1)
    if not k then error("the kiosk asked for a key after the script ended") end
    return table.unpack(k)
  end,
}
package.loaded["component"] = {
  list = function() return function() end end, isAvailable = function() return false end,
  proxy = function() return nil end, invoke = function() end, type = function() end,
}
local kiosk = require("shell.kiosk")

--- What is on the screen after typing `line` and Enter.
local function screenAfter(line)
  keys = {}
  for ch in line:gmatch(".") do keys[#keys + 1] = { "key_down", "kb", ch:byte(), 0 } end
  keys[#keys + 1] = { "key_down", "kb", 13, 28 }
  keys[#keys + 1] = { "key_down", "kb", 4, 32 }
  local ok, err = pcall(kiosk.run, { getDisplay = function() return DISPLAY end }, "tok")
  return ok and table.concat(shown, "\n") or ("DIED: " .. tostring(err))
end
local function has(s, w) return s:find(w, 1, true) ~= nil end

print("=== ls and cat, relative to the account's own folder ===")
local s = screenAfter("ls")
test("`ls` alone lists the account's folder", has(s, "map.txt") and has(s, "[maps]") and not has(s, "Error"), s)
s = screenAfter("ls maps")
test("`ls maps` lists a folder in it", has(s, "cellar.txt"), s)
s = screenAfter("ls ~/maps")
test("`ls ~/maps` too", has(s, "cellar.txt"), s)
s = screenAfter("cat maps/../map.txt")
test("`..` is followed", has(s, "the ground floor"), s)
s = screenAfter('cat "opening hours.txt"')
test("a quoted name keeps its space", has(s, "nine to five"), s)

print("=== help is about this kiosk ===")
s = screenAfter("help")
test("it lists what is allowed", has(s, "ls") and has(s, "whoami") and has(s, "logout"), s)
test("...with what each does", has(s, "List directory entries"), s)
test("...and nothing that is refused", not has(s, "mkdir") and not has(s, "F7") and not has(s, "theme"), s)
s = screenAfter("help ls")
test("`help ls` still explains one command", has(s, "ls") and not has(s, "not available"), s)
s = screenAfter("help rm")
test("`help rm` says it is not here", has(s, "not available in kiosk mode"), s)

print("")
print(string.format("Results: %d passed, %d failed", passed, failed))
if failed > 0 then print("*** TESTS FAILED ***"); os.exit(1) end
print("All tests passed.")
