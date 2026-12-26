-- ╔══════════════════════════════════════════════════════════════╗
-- ║  Regression Test: a service outlives whoever started it         ║
-- ║                                                                ║
-- ║   * `service start` ran start() as the shell that typed it, so  ║
-- ║     every timer and listener the service set up belonged to     ║
-- ║     that shell. They were dropped when it logged out, while     ║
-- ║     `service list` still said running. Seen on the headless     ║
-- ║     machine: a one-second ticker stopped at logout.             ║
-- ║   * start() returning false and a reason was read as a start:   ║
-- ║     "Started: rbmk-controld", then "stopped" 30 s later, and    ║
-- ║     the reason was thrown away.                                 ║
-- ║                                                                ║
-- ║  Drives the REAL kernel.rc, kernel.event and kernel.process.    ║
-- ╚══════════════════════════════════════════════════════════════╝
-- Run: lua usr/lib/tests/test_rc_service_owner.lua   (from TOS-Dev)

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
local queue = {}
package.loaded["computer"] = {
  uptime = function() return clock end,
  pullSignal = function()
    clock = clock + 0.5
    local s = table.remove(queue, 1)
    if s then return table.unpack(s) end
  end,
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
local seen = {}
package.loaded["kernel.sandbox"] = {
  build = function()
    return { require = require, seen = seen, tostring = tostring, error = error }
  end,
}
package.loaded["kernel.users"] = { kernelSession = function() return {} end }
_G._TOS = { bootSession = {} }

local proc = require("kernel.process")
local ev   = require("kernel.event")
local rc   = require("kernel.rc")

local function makeFs(files)
  return {
    exists        = function(p)
      if files[p] ~= nil then return true end
      local prefix = p:sub(-1) == "/" and p or (p .. "/")
      for k in pairs(files) do if k:sub(1, #prefix) == prefix then return true end end
      return false
    end,
    makeDirectory = function() return true end,
    list          = function(dir)
      local out, prefix = {}, dir .. "/"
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

local TICKER = [[
local ev = require("kernel.event")
local id
seen.loadedBy = require("kernel.process").current()
return {
  start = function()
    seen.startedBy = require("kernel.process").current()
    id = ev.interval(1, function() seen.ticks = (seen.ticks or 0) + 1 end, "ticker")
    ev.on("tos_test_ping", function() seen.pings = (seen.pings or 0) + 1 end, "ticker")
    seen.child = require("kernel.process").spawn("ticker-worker", function()
      while true do coroutine.yield() end
    end)
  end,
  stop = function() ev.cancelTimer(id) end,
}]]

local logged = {}
local function note(_, m) logged[#logged + 1] = m end
local files = {
  ["/etc/rc.d/ticker.lua"]  = TICKER,
  ["/etc/rc.d/ticker.disabled"] = "",
  ["/etc/rc.d/refuses.lua"] =
    'return { start = function() seen.tries = (seen.tries or 0) + 1 return false, "no console found" end,'
    .. ' stop = function() end, restart = true }',
  ["/etc/rc.d/nilwhy.lua"] =
    'return { start = function() return nil, "no modem" end, stop = function() end }',
  ["/etc/rc.d/mute.lua"] =
    'return { start = function() return false end, stop = function() end }',
  ["/etc/rc.d/quiet.lua"] =
    'return { start = function() end, stop = function() end }',
  ["/etc/rc.d/throws.lua"] =
    'return { start = function() error("broken wire", 0) end, stop = function() end }',
  ["/etc/rc.d/offboot.lua"] =
    'return { start = function() return false, "no console found" end, stop = function() end }',
  ["/etc/rc.d/offboot.disabled"] = "",
}
rc.init({ fs = makeFs(files), proc = proc,
          log = { info = note, warn = note, error = note } })

local function row(name)
  for _, s in ipairs(rc.list()) do if s.name == name then return s end end
end
local function said(what)
  for _, m in ipairs(logged) do if tostring(m):find(what, 1, true) then return true end end
  return false
end
local function settle(n)
  for _ = 1, n or 6 do ev.pull(0.5); proc.tick(nil) end
end

print("=== a service outlives whoever started it ===")
rc.runAll()

-- ── Started by hand from a shell, which then logs out ───────────────
local ok, why, after
local shell = proc.spawn("shell", function()
  local before = proc.current()
  ok, why = rc.start("ticker")
  after = proc.current() == before
  while true do coroutine.yield() end
end, { principal = { user = "root", tier = 3 } })
settle()
test("`service start` from a shell succeeds", true, ok)
test("...the shell is itself again afterwards", true, after)
test("...the script was not run as the shell", nil, seen.loadedBy)
test("...nor its start()", nil, seen.startedBy)
test("...its worker process is not the shell's child", nil,
  proc.get(seen.child) and proc.get(seen.child).parent)
local ticks = seen.ticks or 0
test("...and it ticks", true, ticks > 0)

do      -- With no process to go by, the Monitor is told the service.
  local timer, listener
  for _, e in ipairs(ev.registered()) do
    if e.source == "ticker" then
      if e.kind == "timer" then timer = e else listener = e end
    end
  end
  test("...its timer is listed as the service's, not as a process's", true,
    timer ~= nil and timer.service == "ticker" and timer.pid == nil and timer.every == 1)
  test("...and so is its listener", "ticker", listener and listener.signal == "tos_test_ping" and listener.service)
  test("...and it says since when it runs", "number", type(row("ticker").startedAt))
end

proc.kill(shell, { kernel = true })
settle()
test("it still ticks after that shell has logged out", true, (seen.ticks or 0) > ticks)
queue[1] = { "tos_test_ping" }
settle()
test("...and still hears its signals", 1, seen.pings)
test("...and `service list` is telling the truth", true, row("ticker").running)
test("`service stop` still ends its timer", true, rc.stop("ticker"))
ticks = seen.ticks
settle()
test("...for good", ticks, seen.ticks)

-- ── start() that says no ────────────────────────────────────────────
print("=== start() returning false is not a start ===")
test("at boot: not marked running", false, row("refuses").running)
test("...and the log has the reason", true, said("no console found"))
test("nil and a reason is a refusal too", false, row("nilwhy").running)
test("a start() that returns nothing did start", true, row("quiet").running)

ok, why = rc.start("refuses")
test("`service start` reports the refusal", false, ok)
test("...with the service's own reason", "no console found", why)
test("...and does not mark it running", false, row("refuses").running)
ok, why = rc.start("mute")
test("a refusal without a reason still fails", false, ok)
test("...and says that much", true, type(why) == "string" and why:find("reason", 1, true) ~= nil)
ok, why = rc.start("throws")
test("a start() that throws reports as it did", "broken wire", why)
rc.start("offboot")
test("a refused start leaves the service off at boot", "", files["/etc/rc.d/offboot.disabled"])

local tries = seen.tries
rc.supervise()
test("the supervisor tries a refused restart = true service again", tries + 1, seen.tries)
test("...and does not call it running either", false, row("refuses").running)

print(string.format("\nResults: %d passed, %d failed", passed, failed))
if failed > 0 then print("*** TESTS FAILED ***"); os.exit(1) end
print("All tests passed.")
