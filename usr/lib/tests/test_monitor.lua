-- ╔══════════════════════════════════════════════════════════╗
-- ║  Regression Test: System Monitor pure helpers              ║
-- ║  (kernel.monitor) — process labelling, who may act, mem    ║
-- ║  bar + uptime fmt. The rows are in test_proctree.lua.      ║
-- ╚══════════════════════════════════════════════════════════╝
-- Run: lua usr/lib/tests/test_monitor.lua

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
local m = require("kernel.monitor")

-- ── describe: machine names -> operator-readable ────────────────────
test("describe login broker", "Login broker — seat 2", m.describe({ name = "login@2" }))
test("describe shell", "Shell — root (seat 1)", m.describe({ name = "shell:root@1" }))
test("describe kernel daemon", "sshd  (kernel)", m.describe({ name = "sshd", source = "kernel" }))
test("describe plain user program", "edit", m.describe({ name = "edit", user = "bob" }))
test("describe a full-screen program", "tetris", m.describe({ name = "prog:tetris@1", user = "bob" }))
test("describe a background task", "sync.lua  (bg)", m.describe({ name = "bg:sync.lua", user = "bob" }))
test("describe a scheduled job", "backup  (scheduled)", m.describe({ name = "cron:backup", user = "root" }))

-- ── memBar ──────────────────────────────────────────────────────────
test("memBar half", "#####-----", m.memBar(50, 100, 10))
test("memBar full", "##########", m.memBar(100, 100, 10))
test("memBar empty", "----------", m.memBar(0, 100, 10))
test("memBar over clamps", "####", m.memBar(999, 100, 4))
test("memBar unknown total", "????", m.memBar(10, 0, 4))

-- ── fmtUptime ───────────────────────────────────────────────────────
test("uptime seconds", "37s", m.fmtUptime(37))
test("uptime minutes", "4m05s", m.fmtUptime(245))
test("uptime hours", "1h23m", m.fmtUptime(3600 + 23 * 60 + 9))
test("uptime negative -> 0s", "0s", m.fmtUptime(-5))

-- ── svcStatus: one wording for every view that lists services ─────────
-- On the headless machine (no network card) the Monitor tab listed the
-- four network services as "stopped", as if Enter would start them, while
-- `service` said "not loaded: needs network hardware".
test("svcStatus: running", "running", m.svcStatus({ running = true }))
test("svcStatus: a service whose need is missing says so",
  "not loaded: needs network hardware",
  m.svcStatus({ running = false, enabled = true, unavailable = "needs network hardware" }))
test("svcStatus: disabled", "disabled", m.svcStatus({ running = false, enabled = false }))
test("svcStatus: stopped", "stopped", m.svcStatus({ running = false, enabled = true }))
test("svcStatus: nothing known is stopped, not a crash", "stopped", m.svcStatus(nil))
-- ── svcToggle: a refusal is not a success ─────────────────────────────
-- rc.start refuses by RETURNING (false, why). On the headless machine
-- Enter on 10-discoveryd (no network card) said "Starting 10-discoveryd"
-- because only a raise counted as failure.
local logged = {}
package.loaded["kernel.log"] = { info = function(_, msg) logged[#logged + 1] = msg end }
local calls = {}
local fakeRC = {
  start = function(name)
    calls[#calls + 1] = "start " .. name
    if name == "10-discoveryd" then
      return false, "10-discoveryd needs network hardware (add a network card or linked card and reboot)"
    end
    if name == "broken" then error("boom") end
    return true
  end,
  stop = function(name) calls[#calls + 1] = "stop " .. name; return true end,
}
local done, why = m.svcToggle(fakeRC, { name = "10-discoveryd", running = false }, "root")
test("svcToggle: a refused start is not done", false, done)
test("...and carries rc's reason", true, tostring(why):find("needs network hardware", 1, true) ~= nil)
test("...and the log does not say Started", true,
  logged[#logged]:find("Could not start 10-discoveryd", 1, true) ~= nil
  and not logged[#logged]:find("Started", 1, true))
test("svcToggle: a start that works is done", true, (m.svcToggle(fakeRC, { name = "ok", running = false })))
test("...and is logged as Started", true, logged[#logged]:find("Started ok", 1, true) ~= nil)
test("svcToggle: a running service is stopped", "stop svc", (function()
  m.svcToggle(fakeRC, { name = "svc", running = true }); return calls[#calls] end)())
local d2, w2 = m.svcToggle(fakeRC, { name = "broken", running = false })
test("svcToggle: a start that raises is not done", false, d2)
test("...and says what raised", true, tostring(w2):find("boom", 1, true) ~= nil)
test("svcToggle: no rc at all is a reason, not a crash", false, (m.svcToggle(nil, { name = "x" })))
package.loaded["kernel.log"] = nil
-- ── canAct: ONE kill/TSR policy for the Ctrl+T switcher AND the Monitor
-- tab (kernel.monitorAct) — pinned here so the surfaces can't drift. ────
test("root acts on anything (even kernel)", true,
  m.canAct(3, "root", 1, { user = "_kernel_", display = 2 }))
test("kernel procs immune below root", false,
  m.canAct(2, "adm", 1, { user = "_kernel_" }))
test("admin: same display ok", true,
  m.canAct(2, "adm", 1, { user = "bob", display = 1 }))
test("admin: other display denied", false,
  m.canAct(2, "adm", 1, { user = "bob", display = 2 }))
test("admin: display-unbound ok", true,
  m.canAct(2, "adm", 1, { user = "bob" }))
test("user: own process ok", true,
  m.canAct(1, "bob", 1, { user = "bob", display = 1 }))
test("user: someone else's denied", false,
  m.canAct(1, "bob", 1, { user = "eve", display = 1 }))
test("anonymous seat can't act on unowned procs", false,
  m.canAct(0, nil, 1, { display = 1 }))

print(string.format("\n%d passed, %d failed", passed, failed))
if failed > 0 then print("*** TESTS FAILED ***"); os.exit(1)
else print("All tests passed.") end
