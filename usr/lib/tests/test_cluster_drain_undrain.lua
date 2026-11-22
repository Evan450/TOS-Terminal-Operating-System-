-- SPDX-License-Identifier: GPL-3.0-or-later
-- Copyright (C) 2026 Discover! Interactive
-- ╔══════════════════════════════════════════════════════════════╗
-- ║  Regression Test: a drain can be undone                        ║
-- ║                                                                ║
-- ║  On three headless machines, `drain 1` and then `undrain 1`    ║
-- ║  left the Manager unusable: the Master's heartbeat sweep        ║
-- ║  called an idle drained Manager offline within one sweep, so    ║
-- ║  undrain refused it ("not draining"); undrain never told the    ║
-- ║  Manager, whose heartbeats kept saying "draining"; and an       ║
-- ║  offline Manager that kept heartbeating never came back.        ║
-- ║  The REAL clusterd (its heartbeat handler and sweep), the REAL  ║
-- ║  cluster api, state and net, with the kernel net modelled.      ║
-- ║  test_cluster_manager_lifecycle.lua has the Manager's half.     ║
-- ╚══════════════════════════════════════════════════════════════╝
-- Run: lua usr/lib/tests/test_cluster_drain_undrain.lua   (from TOS-Dev)

local passed, failed = 0, 0
local function test(name, cond, detail)
  if cond then passed = passed + 1; print("  PASS: " .. name)
  else
    failed = failed + 1
    print("  FAIL: " .. name .. (detail ~= nil and ("  (" .. tostring(detail) .. ")") or ""))
  end
end

local LIB
for _, p in ipairs({ "../TOS-Extras/cluster/master-skeleton/", "TOS-Extras/cluster/master-skeleton/" }) do
  local f = io.open(p .. "clusterd.lua", "rb")
  if f then f:close(); LIB = p; break end
end
if not LIB then
  print("  SKIP: TOS-Extras is not beside TOS-Dev")
  print("Results: 0 passed, 0 failed"); return
end
package.path = "tos/?.lua;tos/?/init.lua;" .. LIB .. "lib/?.lua;" .. LIB .. "?.lua;" .. package.path

local clock = 100
local files = {}
local memfs = {
  exists = function(p) return files[p] ~= nil end,
  readFile = function(p) return files[p] end,
  writeFile = function(p, d) files[p] = d; return true end,
  remove = function(p) files[p] = nil; return true end,
  rename = function(a, b) files[b] = files[a]; files[a] = nil; return true end,
  makeDirectory = function() return true end,
  isDirectory = function() return false end,
}
package.loaded["kernel.fs"] = memfs
package.loaded["filesystem"] = memfs
package.loaded["computer"] = { uptime = function() return clock end }
package.loaded["kernel.event"] = { interval = function() return {} end, timer = function() return {} end,
  cancelTimer = function() return true end, on = function() end, pull = function() clock = clock + 0.05 end }
package.loaded["event"] = package.loaded["kernel.event"]
package.loaded["kernel.log"] = { info = function() end, warn = function() end, error = function() end }
package.loaded["kernel.ipc"] = { register = function() return true end }
package.loaded["kernel.net.trust"] = { setLevel = function() return true end, LEVEL = { TRUSTED = 3 } }
package.loaded["component"] = { list = function() return function() end end, proxy = function() end }

local sent, listeners = {}, {}
package.loaded["kernel.net"] = {
  on = function(t, cb) listeners[t] = cb; return t end,
  off = function(t) listeners[t] = nil end,
  send = function(to, pkt) sent[#sent + 1] = { to = to, pkt = pkt }; return true end,
  getAddress = function() return "master-0000" end,
}

local protocol = require("kernel.net.protocol")
local clusterd = require("clusterd")
local state = require("cluster.state")
local api = require("cluster.api")

test("clusterd starts", clusterd.start() == true)

local A, B = "mgr-a-0000", "mgr-b-0000"
state.registerManager(A, { hostname = "a", worker_count = 4 })
state.registerManager(B, { hostname = "b", worker_count = 2 })
local function beat(addr, st) clusterd._onHeartbeat({ payload = { state = st or "active",
  workers_active = 4, workers_busy = 0, queue_depth = 0 } }, addr) end
local function stateOf(addr) return state.getManager(addr).state end
local function lastSent()
  local s = sent[#sent]
  return s and s.pkt.type == protocol.TYPE.CLUSTER_DRAIN and s.to or nil, s and s.pkt.payload
end

print("=== drain, idle, undrain ===")
beat(A); beat(B)
test("both active", stateOf(A) == "active" and stateOf(B) == "active")
test("drain is accepted", api.drainManager(1) == true and stateOf(A) == "draining")
local to, p = lastSent()
test("...and the Manager is told", to == A and p and not p.undrain)
-- Non-empty, so a Manager on a kernel that drops a sealed payload under 10
-- bytes still hears it: `{}` never arrived.
test("...in a payload that survives an older kernel", p and #protocol.serialize(p) >= 10,
  p and protocol.serialize(p))
beat(A, "draining")
clusterd._onHeartbeatSweep()
test("an idle drained Manager stays draining through the sweep", stateOf(A) == "draining", stateOf(A))
clock = clock + 6
beat(A, "draining"); clusterd._onHeartbeatSweep()
test("...and through the next", stateOf(A) == "draining", stateOf(A))

local okU, why = api.undrainManager(1)
test("undrain is accepted", okU == true and stateOf(A) == "active", why)
to, p = lastSent()
test("...and tells the Manager", to == A and p and p.undrain == true)
local before = #sent
beat(A, "draining")   -- sent before the undrain landed
test("a stale 'draining' beat does not undo the undrain", stateOf(A) == "active", stateOf(A))
to, p = lastSent()
test("...the undrain is said again instead", #sent == before + 1 and p and p.undrain == true)
beat(A, "active")
test("once the Manager says active, it is active", stateOf(A) == "active")
clock = clock + 60
beat(A, "draining")
test("a Manager drained by its own operator later is still reflected", stateOf(A) == "draining")

print()
print("=== decommission ===")
api.undrainManager(1); beat(A, "active")
local okF = api.forgetManager(1)
test("an active Manager cannot be forgotten", okF == false and state.getManager(A) ~= nil)
api.drainManager(1); beat(A, "draining")
state._data.jobs[1] = { job_id = 1, state = "running", assignments = {
  [1] = { assignment_id = 1, state = "running", assigned_to = A } } }
okF = api.forgetManager(1)
test("a drained Manager with work still running cannot be forgotten", okF == false)
state._data.jobs[1].assignments[1].state = "completed"
okF = api.forgetManager(1)
test("a drained idle Manager can be", okF == true and state.getManager(A) == nil)

print()
print("=== offline, then back ===")
clock = clock + 31
clusterd._onHeartbeatSweep()
test("silent past heartbeat_offline_after: offline", stateOf(B) == "offline", stateOf(B))
beat(B, "active")
test("heartbeating again: active", stateOf(B) == "active", stateOf(B))
local ev = state.recentEvents(3)
local returned = false
for _, e in ipairs(ev) do if e.kind == "manager_returned" and e.detail.domain_id == 2 then returned = true end end
test("...and the log says it came back", returned)

clusterd.stop()
print()
print(string.format("Results: %d passed, %d failed", passed, failed))
if failed > 0 then print("*** TESTS FAILED ***"); os.exit(1) end
print("All tests passed.")
