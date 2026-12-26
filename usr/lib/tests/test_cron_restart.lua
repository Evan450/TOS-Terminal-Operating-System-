-- ╔══════════════════════════════════════════════════════════════╗
-- ║  Regression Test: scheduled jobs survive a restart, and a       ║
-- ║  logout, and say when they could not be saved                   ║
-- ║                                                                ║
-- ║   * lastRun is counted in uptime, and it was saved. After a     ║
-- ║     reboot uptime starts again at 0, so a job that had last run ║
-- ║     at 9000 s kept quiet until the machine had been up 9000 s   ║
-- ║     more. Seen on the headless machine: two ticks before a      ║
-- ║     power cycle, none in the 40 s after it.                     ║
-- ║   * The scheduler comes up at the first `cron` command when     ║
-- ║     there were no jobs at boot, and its timer then belonged to  ║
-- ║     that shell: every job stopped when it logged out.           ║
-- ║   * Whether the save worked was never looked at: `cron add` on  ║
-- ║     a full disk said "Added", and the job was gone next boot.   ║
-- ║                                                                ║
-- ║  Drives the REAL kernel.cron, kernel.event, kernel.process and  ║
-- ║  kernel.serialize.                                              ║
-- ╚══════════════════════════════════════════════════════════════╝
-- Run: lua usr/lib/tests/test_cron_restart.lua   (from TOS-Dev)

local passed, failed = 0, 0
local function test(name, expected, actual)
  if expected == actual then
    passed = passed + 1; print("  PASS: " .. name)
  else
    failed = failed + 1
    print("  FAIL: " .. name .. "  (expected " .. tostring(expected)
      .. ", got " .. tostring(actual) .. ")")
  end
end

package.path = "tos/?.lua;tos/?/init.lua;" .. package.path

local clock = 0
package.loaded["computer"] = {
  uptime = function() return clock end,
  pullSignal = function(t) clock = clock + (t or 0.5) end,
  pushSignal = function() end,
  freeMemory = function() return 1e6 end,
  totalMemory = function() return 1e6 end,
  address = function() return "test" end,
}
package.loaded["component"] = {
  list = function() return function() return nil end end,
  proxy = function() return nil end,
  type = function() return nil end,
}
_G.RAN = {}
package.loaded["kernel.sandbox"] = { build = function() return { RAN = _G.RAN } end,
  load = function(src, name, env) return load(src, name, "t", env) end }
local me = { user = "root", tier = 3 }
package.loaded["kernel.users"] = {
  currentSession = function() return me end,
  sessionFor     = function() return me end,
  canAccessAs    = function() return true end,
}

local files, full = {}, false
local F = {
  exists    = function(p) return files[p] ~= nil end,
  readFile  = function(p) return files[p] end,
  writeFile = function(p, d)
    if full then return false, "not enough space" end
    files[p] = d; return true
  end,
}
F.writeFileAtomic = F.writeFile

local proc, ev, cron
--- A boot: every module fresh, uptime back at zero.
local function boot(initCron)
  clock = 0
  for _, m in ipairs({ "kernel.process", "kernel.event", "kernel.cron" }) do
    package.loaded[m] = nil
  end
  _G._TOS = { fs = F }
  proc = require("kernel.process")
  ev   = require("kernel.event")
  _G._TOS.event = ev
  if initCron then
    cron = require("kernel.cron")
    cron.init({ fs = F, event = ev })
  end
end
local function run(seconds)
  local till = clock + seconds
  while clock < till do ev.pull(1); proc.tick(nil) end
end

print("=== a job runs on time after a restart ===")
boot(true)
clock = 9000
local id = cron.add("beat", 60, "RAN.beat = (RAN.beat or 0) + 1")
test("the job is added", 1, id)
run(130)
test("it runs", true, (RAN.beat or 0) >= 2)
cron.add("other", 600, "RAN.other = true")     -- anything that saves the table
test("the saved file does not hold a time that means nothing next boot",
  nil, files["/etc/cron.dat"]:match("lastRun"))

local before = RAN.beat
boot(true)
run(90)
test("after a restart it runs again within its interval", before + 1, RAN.beat)

-- A file an older TOS wrote still holds the old times.
files["/etc/cron.dat"] = '{ nextID = 2, jobs = { [1] = { name = "old", interval = 60, '
  .. 'lastRun = 9000, enabled = true, user = "root", script = "RAN.old = true" } } }'
boot(true)
run(90)
test("...also when an older TOS saved the time", true, RAN.old)
test("`cron list` still has a last run to show", true, type(cron.list()[1].lastRun) == "number")

print("=== the scheduler belongs to nobody ===")
files = {}
boot(false)
local shell = proc.spawn("shell", function()
  cron = require("kernel.cron")             -- what the first `cron` command does
  cron.add("late", 10, "RAN.late = (RAN.late or 0) + 1")
  while true do coroutine.yield() end
end)
run(25)
test("a job added in a shell runs without a reboot", true, (RAN.late or 0) > 0)
proc.kill(shell, { kernel = true })
before = RAN.late
run(25)
test("...and goes on running after that shell logs out", true, RAN.late > before)

print("=== a job that could not be saved ===")
files = {}
boot(true)
local keep = cron.add("keep", 60, "RAN.keep = true")
full = true
local why
id, why = cron.add("lost", 60, "RAN.lost = true")
test("`cron add` on a full disk is refused", nil, id)
test("...and says why", true, type(why) == "string" and why:find("not enough space", 1, true) ~= nil)
test("...and leaves nothing half-added", 1, #cron.list())
local ok
ok, why = cron.remove(keep)
test("`cron rm` that could not be saved says so", false, ok)
test("...with the reason", true, type(why) == "string" and why:find("not enough space", 1, true) ~= nil)
test("...and the job is still there", 1, #cron.list())
ok, why = cron.setEnabled(keep, false)
test("nor is a job switched off that would be on again next boot", false, ok)
test("...", true, cron.list()[1].enabled)
full = false
test("with room again, removing works", true, cron.remove(keep))
id = cron.add("next", 60, "RAN.x = true")
test("...and so does adding", "number", type(id))

print("=== saved jobs that cannot be read are not written over ===")
files["/etc/cron.dat"] = "{ jobs = { [1] = { name = "
boot(true)
id, why = cron.add("new", 60, "RAN.x = true")
test("adding is refused", nil, id)
test("...and the file is named", true,
  type(why) == "string" and why:find("/etc/cron.dat", 1, true) ~= nil)
test("...and is as it was", "{ jobs = { [1] = { name = ", files["/etc/cron.dat"])

print("=== one job in the file that is no job ===")
--! One entry that is not a table stopped the scheduler from loading, and with
--! it every job in the file. A table that lacks its interval let it load, and
--! then every look at the jobs ended there.
local said = {}
local LOG = { info = function() end, error = function() end,
  warn = function(_, line) said[#said + 1] = line end }
files["/etc/cron.dat"] = '{ nextID = 2, jobs = { [1] = "backup /home", [2] = { name = "good", interval = 60, '
  .. 'enabled = true, user = "root", script = "RAN.good = (RAN.good or 0) + 1" }, '
  .. '[3] = { name = "halfway", enabled = true, user = "root", script = "RAN.half = true" }, '
  .. '[4] = { interval = 60, enabled = true, user = "root", script = "RAN.nameless = true" }, '
  .. 'five = { name = "five", interval = 60, enabled = true, user = "root", script = "RAN.five = true" } } }'
boot(false)
cron = require("kernel.cron")
local okI, errI = pcall(cron.init, { fs = F, event = ev, log = LOG })
test("the scheduler loads", "true nil", tostring(okI) .. " " .. tostring(not okI and errI or nil))
run(130)
test("the good job runs", true, (RAN.good or 0) >= 1)
test("...and the one without a name", true, RAN.nameless)
local text = table.concat(said, "\n")
test("the log names the job that is not a table", true,
  text:find("job 1 in /etc/cron.dat", 1, true) ~= nil)
test("...and the one without an interval", true, text:find("job 3 in /etc/cron.dat (halfway)", 1, true) ~= nil)
test("`cron list` shows the good ones", 2, okI and #cron.list() or 0)
test("...and `cron skipped` the others", 3, cron.skipped and #cron.skipped() or 0)
id = cron.add("new", 60, "RAN.x = true")
test("a new job does not take a number that is in use", 5, id)
test("saving keeps what was skipped", true,
  files["/etc/cron.dat"]:find("backup /home", 1, true) ~= nil
  and files["/etc/cron.dat"]:find("halfway", 1, true) ~= nil)
test("...until it is removed", true, (cron.remove(1)))
test("...for good", nil, files["/etc/cron.dat"]:find("backup /home", 1, true))
files["/etc/cron.dat"] = '{ jobs = "none" }'
boot(false)
cron = require("kernel.cron")
okI, errI = pcall(cron.init, { fs = F, event = ev, log = LOG })
test("a file with no table of jobs in it: the scheduler loads", "true", tostring(okI))
id, why = cron.add("new", 60, "RAN.x = true")
test("...and does not write over it", '{ jobs = "none" }', files["/etc/cron.dat"])

print(string.format("\nResults: %d passed, %d failed", passed, failed))
if failed > 0 then print("*** TESTS FAILED ***"); os.exit(1) end
print("All tests passed.")
