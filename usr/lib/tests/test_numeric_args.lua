-- ╔══════════════════════════════════════════════════════════════╗
-- ║  Regression Test: a count or interval is a whole number         ║
-- ║                                                                ║
-- ║  `log 2.5` crashed: first = #lines - 2.5 + 1 is fractional, so  ║
-- ║  lines[i] was nil for every i and line:find raised "attempt to ║
-- ║  index a nil value". `log ring 2.5` answered "(no log entries   ║
-- ║  in ring)" with a full ring. `cron add job 1.5 print(1)` saved  ║
-- ║  the job and THEN raised from the log line's %d, so the command ║
-- ║  said "Error" for a job that existed and ran, and a retry made  ║
-- ║  two. `log filter net 9` set INFO and said "now logs at 9+".    ║
-- ║  (audit 2026-11-15 C1, C2, E8; all seen in Ocelot.)             ║
-- ╚══════════════════════════════════════════════════════════════╝
-- Run: lua usr/lib/tests/test_numeric_args.lua   (from TOS-Dev)

local passed, failed = 0, 0
local function test(name, cond, detail)
  if cond then passed = passed + 1; print("  PASS: " .. name)
  else
    failed = failed + 1
    print("  FAIL: " .. name .. (detail ~= nil and ("  (" .. tostring(detail) .. ")") or ""))
  end
end

package.path = "tos/?.lua;tos/?/init.lua;" .. package.path
package.loaded["computer"]  = { uptime = function() return 0 end, freeMemory = function() return 1e6 end,
                                totalMemory = function() return 2e6 end, beep = function() end,
                                pullSignal = function() return nil end }
package.loaded["component"] = { list = function() return function() end end,
                                isAvailable = function() return false end }
package.loaded["kernel.screen"]  = {}
package.loaded["kernel.display"] = {}
package.loaded["kernel.users"] = { TIER = { ADMIN = 2, ROOT = 3 },
  currentSession = function() return { user = "root", tier = 3 } end,
  canAccessAs = function() return true end }

local helpers = require("shell.panels.helpers")
print("=== helpers.wholeArg ===")
test("10 is 10", helpers.wholeArg("10") == 10)
test("1e2 is 100", helpers.wholeArg("1e2") == 100)
test("2.5 is not a count", helpers.wholeArg("2.5") == nil)
test("0 is below the default floor of 1", helpers.wholeArg("0") == nil)
test("...but passes with a floor of 0", helpers.wholeArg("0", 0) == 0)
test("-3 is not a count", helpers.wholeArg("-3") == nil)
test("a word is not a count", helpers.wholeArg("soon") == nil)
test("inf is not a count", helpers.wholeArg("1e999") == nil)

-- ── log ──────────────────────────────────────────────────────────
local files = { ["/var/log/kernel.log"] = "[ 1.0][INF][a] one\n[ 2.0][INF][a] two\n[ 3.0][INF][a] three\n" }
local ring = {
  { level = 1, source = "a", message = "r1", time = 1 },
  { level = 1, source = "a", message = "r2", time = 2 },
  { level = 1, source = "a", message = "r3", time = 3 },
}
local realLog = require("kernel.log")
local logStub = {
  flush = function() end,
  recent = function(n) local out = {} for i = math.max(1, #ring - n + 1), #ring do out[#out + 1] = ring[i] end return out end,
  format = function(e) return e.message end,
  info = function() end,
  setSourceLevel = realLog.setSourceLevel,
  getSourceLevels = realLog.getSourceLevels,
}
local viewed
local S = {
  K = { getLog = function() return logStub end },
  E = { push = function() end }, P = {}, D = {},
  F = { exists = function(p) return files[p] ~= nil end, readFile = function(p) return files[p] end },
  U = package.loaded["kernel.users"],
  T = { fg = 1, dim = 2, error = 3, warning = 4, highlight = 5, title = 6 },
  tier = 3, W = 80, H = 25, cwd = "/", displayIdx = 1, tabs = {},
}
helpers.requireRoomy = function(_, name) return pcall(require, name) end
local C = {}
require("shell.panels.commands.admin")(C, S, {
  rp = function(p) return p end, refreshBrowser = function() end,
  openViewTab = function(buf) viewed = buf end, openEditTab = function() end,
  adminOnly = function() return true end, rootOnly = function() return true end,
  canRead = function() return true end, canWrite = function() return true end,
  canAccess = function() return true end, makeProgramEnv = function() return {} end,
  promptInput = function() return "" end,
})
local function run(cmd, ...)
  viewed = nil
  local out = {}
  local ok, err = pcall(C[cmd], { ... }, function(t) out[#out + 1] = tostring(t) end)
  local rows = {}
  for _, r in ipairs(viewed or {}) do rows[#rows + 1] = r[1] end
  return ok, table.concat(out, "\n"), table.concat(rows, "\n"), err
end

print("=== log ===")
local ok, said, shown, err = run("log", "2.5")
test("log 2.5 does not crash", ok, err)
test("...and says a count is a whole number", said:find("whole number", 1, true) ~= nil, said)
ok, said, shown = run("log", "2")
test("log 2 shows the last two lines", ok and shown:find("two", 1, true) and shown:find("three", 1, true)
  and not shown:find("one", 1, true), shown)
ok, said, shown = run("log", "file", "1.5")
test("log file 1.5 is refused the same way", ok and said:find("whole number", 1, true) ~= nil, said)
ok, said = run("log", "ring", "2.5")
test("log ring 2.5 says why instead of 'no log entries'", ok and said:find("whole number", 1, true) ~= nil
  and not said:find("no log entries", 1, true), said)
ok, said = run("log", "ring", "2")
test("log ring 2 shows two ring entries", ok and said:find("2 ring entries", 1, true) ~= nil, said)
files["/var/log/kernel.log"] = "[ 1.0][WRN][sandbox] denied: x wanted component\n"
ok, said = run("log", "denied", "1.5")
test("log denied 1.5 is refused the same way", ok and said:find("whole number", 1, true) ~= nil, said)

print("=== log filter ===")
ok, said = run("log", "filter", "net", "9")
test("log filter net 9 is refused", ok and said:find("Unknown level", 1, true) ~= nil, said)
test("...and sets nothing", realLog.getSourceLevels().net == nil)
ok, said = run("log", "filter", "net", "loud")
test("an unknown name is refused too", ok and said:find("Unknown level", 1, true) ~= nil, said)
ok, said = run("log", "filter", "net", "warn")
test("a real level is set", ok and realLog.getSourceLevels().net == 2, said)
test("the kernel refuses a number past FATAL", realLog.setSourceLevel("net", 9) == false)
test("...and a fraction", realLog.setSourceLevel("net", 1.5) == false)

-- ── cron ─────────────────────────────────────────────────────────
print("=== cron add ===")
local cfiles = {}
local CF = { readFile = function(p) return cfiles[p] end, writeFile = function(p, d) cfiles[p] = d; return true end,
  writeFileAtomic = function(p, d) cfiles[p] = d; return true end,
  exists = function(p) return cfiles[p] ~= nil end, normalize = function(p) return p end }
local EV = { interval = function() return 1 end, timer = function() return 1 end,
  cancelTimer = function() end, every = function() return 1 end }
_G._TOS = { fs = CF, event = EV }
local cron = require("kernel.cron")
local logged = {}
local function lg(...) logged[#logged + 1] = table.concat({ ... }, " ") end
cron.init({ fs = CF, event = EV, log = { info = lg, warn = lg, error = lg, debug = lg } })
local okA, id, why = pcall(cron.add, "job", 1.5, "print(1)")
test("cron.add 1.5 does not raise", okA, id)
test("...refuses", id == nil and tostring(why):find("whole", 1, true) ~= nil, why)
test("...and stores nothing", #cron.list() == 0, #cron.list())
test("cron.add math.huge is refused", (cron.add("job", math.huge, "print(1)")) == nil and #cron.list() == 0)
test("cron.add 60.0 is accepted", (cron.add("job", 60.0, "print(1)")) ~= nil and #cron.list() == 1)
test("...and stored as the integer 60", math.type(cron.list()[1].interval) == "integer", cron.list()[1].interval)

print()
print(string.format("Results: %d passed, %d failed", passed, failed))
if failed > 0 then print("*** TESTS FAILED ***"); os.exit(1) end
print("All tests passed.")
