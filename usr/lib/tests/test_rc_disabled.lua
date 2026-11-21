-- ╔══════════════════════════════════════════════════════╗
-- ║  Regression Test: rc.d disabled-by-default services    ║
-- ║  A `<name>.disabled` marker (written by pkg.install for ║
-- ║  defaultState="disabled" packages) must REGISTER the    ║
-- ║  service but keep rc.runAll from auto-starting it. An   ║
-- ║  explicit rc.start clears the marker (persists enable). ║
-- ╚══════════════════════════════════════════════════════╝
-- Run: lua usr/lib/tests/test_rc_disabled.lua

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

-- The shared env the stub sandbox hands every service; the service writes a
-- flag into it from start() so the test can observe whether it ran.
local sharedEnv = {}
package.loaded["kernel.sandbox"] = { build = function() return sharedEnv end }
package.loaded["kernel.users"]   = { kernelSession = function() return {} end }
_G._TOS = { bootSession = {} }   -- sessionForUser(nil) returns this

-- In-memory /etc/rc.d.
local function makeFs(files)
  return {
    exists        = function(p)
      if files[p] ~= nil then return true end
      -- A path is also "present" if it's a directory holding known files.
      local prefix = p:sub(-1) == "/" and p or (p .. "/")
      for k in pairs(files) do if k:sub(1, #prefix) == prefix then return true end end
      return false
    end,
    makeDirectory = function() return true end,
    list          = function(dir)
      local out = {}
      local prefix = dir:sub(-1) == "/" and dir or (dir .. "/")
      for p in pairs(files) do
        local rest = p:sub(#prefix + 1)
        if p:sub(1, #prefix) == prefix and not rest:find("/") then out[#out + 1] = rest end
      end
      table.sort(out)
      return out
    end,
    readFile  = function(p) return files[p] end,
    writeFile = function(p, d) files[p] = d; return true end,
    remove    = function(p) files[p] = nil; return true end,
  }
end

local SERVICE_SRC = "return { start = function() STARTED = true end, stop = function() end }"

-- ── Disabled: registered but not started ────────────────────────────
do
  package.loaded["kernel.rc"] = nil
  local rc = require("kernel.rc")
  sharedEnv.STARTED = nil
  local files = {
    ["/etc/rc.d/mysvc.lua"]      = SERVICE_SRC,
    ["/etc/rc.d/mysvc.disabled"] = "1",
  }
  local fs = makeFs(files)
  rc.init({ fs = fs })
  rc.runAll()
  local listed = rc.list()
  local found
  for _, s in ipairs(listed) do if s.name == "mysvc" then found = s end end
  test("disabled service is registered", true, found ~= nil)
  test("disabled service did NOT start", nil, sharedEnv.STARTED)
  test("disabled service reports enabled=false", false, found and found.enabled)
  -- Explicit start runs it AND clears the marker.
  local ok = rc.start("mysvc")
  test("rc.start succeeds", true, ok)
  test("service started after rc.start", true, sharedEnv.STARTED)
  test("marker cleared after start", nil, files["/etc/rc.d/mysvc.disabled"])
end

-- ── The restart supervisor must NOT resurrect a disabled service ────
-- Regression (emulator, 2026-07): rshd ships disabled but is a
-- restart=true daemon; rc.supervise saw restart+not-running and started
-- it ~30s after boot, defeating the security default. supervise must skip
-- a disabledAtBoot service; after a manual start it may restart on crash.
do
  package.loaded["kernel.rc"] = nil
  local rc = require("kernel.rc")
  sharedEnv.STARTED = nil
  -- ALIVE is what its check hook reports: set it false to simulate a crash.
  local files = {
    ["/etc/rc.d/rshd.lua"]      = "return { restart = true, "
      .. "start = function() STARTED = true; ALIVE = true end, stop = function() end, "
      .. "check = function() return ALIVE end }",
    ["/etc/rc.d/rshd.disabled"] = "1",
  }
  local fs = makeFs(files)
  rc.init({ fs = fs })
  rc.runAll()
  test("disabled restart-daemon did NOT start at boot", nil, sharedEnv.STARTED)
  rc.supervise()  -- the ~30s tick
  test("supervise did NOT resurrect the disabled daemon", nil, sharedEnv.STARTED)
  -- After a manual start, a crash IS restarted (disabledAtBoot cleared).
  rc.start("rshd")
  test("manual start runs it", true, sharedEnv.STARTED)
  sharedEnv.STARTED = nil
  -- Simulate a crash: the check hook reports it dead; supervise restarts it.
  sharedEnv.ALIVE = false
  rc.supervise()
  test("supervise DOES restart an operator-enabled crashed daemon",
    true, sharedEnv.STARTED)
end

-- ── An operator's stop is not a crash ───────────────────────────────
-- Regression (audit 2026-11-15 A1, Ocelot, two machines): rc.stop only
-- set running = false, so the next supervisor tick started every
-- restart = true service again. `service stop 20-rshd` printed "Stopped"
-- and 21 s later a peer was running code on the machine.
do
  package.loaded["kernel.rc"] = nil
  local rc = require("kernel.rc")
  sharedEnv.STARTS, sharedEnv.ALIVE = 0, nil
  local files = {
    ["/etc/rc.d/svc.lua"] = "return { restart = true, "
      .. "start = function() STARTS = STARTS + 1; ALIVE = true end, "
      .. "stop = function() ALIVE = false end, check = function() return ALIVE end }",
  }
  rc.init({ fs = makeFs(files) })
  rc.runAll()
  test("restart=true service starts at boot", 1, sharedEnv.STARTS)
  test("rc.stop succeeds", true, (rc.stop("svc")))
  rc.supervise(); rc.supervise()
  local function running()
    for _, s in ipairs(rc.list()) do if s.name == "svc" then return s.running end end
  end
  test("supervise leaves an operator-stopped service stopped", false, running())
  test("...and never ran its start again", 1, sharedEnv.STARTS)
  -- A start clears the stop: a crash after it is restarted as before.
  test("rc.start after the stop succeeds", true, (rc.start("svc")))
  test("...and runs it", 2, sharedEnv.STARTS)
  sharedEnv.ALIVE = false   -- crash
  rc.supervise()
  test("a crash after the operator's start is restarted", 3, sharedEnv.STARTS)
  test("...and it reads running again", true, running())
end

-- ── setBootEnabled: a started service can be switched off for good ───
-- Regression (audit 2026-11-15 A2): `service start 20-rshd` deletes the
-- marker, and nothing could put it back -- the marker said to `touch` it,
-- which the /etc guard refuses -- so rshd listened on every boot after.
do
  package.loaded["kernel.rc"] = nil
  local rc = require("kernel.rc")
  sharedEnv.STARTS = 0
  local files = {
    ["/etc/rc.d/20-rshd.lua"]      = "return { restart = true, "
      .. "start = function() STARTS = STARTS + 1 end, stop = function() end }",
    ["/etc/rc.d/20-rshd.disabled"] = "the shipped notes",
  }
  local function entry()
    for _, s in ipairs(rc.list()) do if s.name == "20-rshd" then return s end end
  end
  rc.init({ fs = makeFs(files) }); rc.runAll()
  rc.start("20-rshd")
  test("start removes the shipped marker", nil, files["/etc/rc.d/20-rshd.disabled"])
  rc.stop("20-rshd")
  test("setBootEnabled(false) by its short name succeeds", true, (rc.setBootEnabled("rshd", false)))
  test("...and writes the marker", "string", type(files["/etc/rc.d/20-rshd.disabled"]))
  test("...which names the command that undoes it", true,
    (files["/etc/rc.d/20-rshd.disabled"] or ""):find("service enable 20-rshd", 1, true) ~= nil)
  test("...and the service reads disabled", false, entry().enabled)
  -- Next boot: registered, not started.
  package.loaded["kernel.rc"] = nil
  rc = require("kernel.rc"); sharedEnv.STARTS = 0
  rc.init({ fs = makeFs(files) }); rc.runAll()
  test("a disabled service stays off at the next boot", 0, sharedEnv.STARTS)
  test("...and is still registered", true, entry() ~= nil)
  -- enable: on at boot, not started now.
  test("setBootEnabled(true) succeeds", true, (rc.setBootEnabled("20-rshd", true)))
  test("...removes the marker", nil, files["/etc/rc.d/20-rshd.disabled"])
  test("...reads enabled", true, entry().enabled)
  test("...and starts nothing now", 0, sharedEnv.STARTS)
  package.loaded["kernel.rc"] = nil
  rc = require("kernel.rc"); sharedEnv.STARTS = 0
  rc.init({ fs = makeFs(files) }); rc.runAll()
  test("an enabled service starts at the next boot", 1, sharedEnv.STARTS)
  -- A marker that is already there is kept as it is.
  files["/etc/rc.d/20-rshd.disabled"] = "the shipped notes"
  rc.setBootEnabled("20-rshd", false)
  test("an existing marker is not overwritten", "the shipped notes",
    files["/etc/rc.d/20-rshd.disabled"])
  -- Names.
  test("an unknown service is refused", false, (rc.setBootEnabled("nosuch", false)))
  test("...and writes nothing", nil, files["/etc/rc.d/nosuch.disabled"])
  test("a name that leaves /etc/rc.d is refused", false, (rc.setBootEnabled("../tmp/x", false)))
end

-- ── Enabled (no marker): auto-starts at boot ────────────────────────
do
  package.loaded["kernel.rc"] = nil
  local rc = require("kernel.rc")
  sharedEnv.STARTED = nil
  local files = { ["/etc/rc.d/autosvc.lua"] = SERVICE_SRC }
  rc.init({ fs = makeFs(files) })
  rc.runAll()
  test("unmarked service auto-starts", true, sharedEnv.STARTED)
end

-- ── pkg marker-path derivation (pure) ───────────────────────────────
-- Mirrors the stem match in pkg.install / the install picker.
local function rcStem(path) return path:match("^/etc/rc%.d/(.+)%.lua$") end
test("clusterd stem", "clusterd", rcStem("/etc/rc.d/clusterd.lua"))
test("cluster-manager stem", "cluster-manager", rcStem("/etc/rc.d/cluster-manager.lua"))
test("non-rc.d path no stem", nil, rcStem("/usr/lib/clusterd.lua"))

print(string.format("\n%d passed, %d failed", passed, failed))
if failed > 0 then print("*** TESTS FAILED ***"); os.exit(1)
else print("All tests passed.") end
