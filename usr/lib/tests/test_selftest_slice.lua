-- ╔══════════════════════════════════════════════════════════════╗
-- ║  Regression Test: the boot battery pauses before OC's watchdog  ║
-- ║                                                                ║
-- ║  OpenComputers stops a machine that runs 5 s without yielding.  ║
-- ║  The battery runs in kernel context, where yieldCooperative     ║
-- ║  was a no-op, so on a busy host the signing check crashed with  ║
-- ║  "too long without yielding" (seen once, 2026-11-21). It pauses ║
-- ║  there now, and a signal that arrives during a pause is put     ║
-- ║  back in order. Drives the REAL kernel.process and the REAL     ║
-- ║  kernel.selftest against a clock that charges for work.         ║
-- ╚══════════════════════════════════════════════════════════════╝
-- Run: lua usr/lib/tests/test_selftest_slice.lua   (from TOS-Dev)

local passed, failed = 0, 0
local function test(name, cond, extra)
  if cond then passed = passed + 1; print("  PASS: " .. name)
  else failed = failed + 1; print("  FAIL: " .. name .. (extra and ("  (" .. tostring(extra) .. ")") or "")) end
end

local here = (arg and arg[0]) or "usr/lib/tests/test_selftest_slice.lua"
local base = here:gsub("[^/\\]*$", "")
local function loadMod(rel)
  for _, p in ipairs({ base .. "../../../tos/kernel/" .. rel,
      "tos/kernel/" .. rel, "TOS-Dev/tos/kernel/" .. rel }) do
    local chunk = loadfile(p); if chunk then return chunk() end
  end
  error("cannot load " .. rel)
end

-- A machine: a clock, a signal queue, and the longest stretch it ran
-- without yielding. pullSignal yields, as OC's does.
local WATCHDOG = 5
local M = { now = 100, queue = {}, lastYield = 100, longest = 0, tripped = false }
local function work(secs)
  M.now = M.now + secs
  local run = M.now - M.lastYield
  if run > M.longest then M.longest = run end
  if run > WATCHDOG then M.tripped = true; error("too long without yielding", 0) end
end
local comp
comp = {
  uptime = function() return M.now end,
  freeMemory = function() return 1024 * 1024 end,
  pushSignal = function(...)
    if #M.queue >= 256 then return false end
    M.queue[#M.queue + 1] = table.pack(...); return true
  end,
  pullSignal = function()
    coroutine.yield("host")
    M.lastYield = M.now
    local s = table.remove(M.queue, 1)
    if s then return table.unpack(s, 1, s.n) end
  end,
}
package.loaded["computer"] = comp
package.preload["computer"] = function() return comp end

local proc = loadMod("process.lua")
if proc.init then pcall(proc.init, { computer = comp }) end
package.loaded["kernel.process"] = proc
local selftest = loadMod("selftest.lua")

local log, files = {}, {}
local fakeFs = {
  exists = function(p) return files[p] ~= nil end,
  readFile = function(p) return files[p] end,
  writeFile = function(p, c) if p == selftest.RESULTS then log = {} end; return true end,
  appendFile = function(_, line) log[#log + 1] = line; return true end,
}

-- A check that works 9 s in slices, asking to yield as ed25519 does, while
-- a player types. `_busy` and `_type` are the test's, reached through _G.
_G._busy, _G._type = work, function(k) comp.pushSignal("key_down", "kbd", k, 0) end
files["/c/10-long.lua"] = [[
  return function(t)
    local proc = require("kernel.process")
    for i = 1, 90 do
      _busy(0.1)
      if i % 20 == 0 then _type(i) end
      proc.yieldCooperative()
    end
    t.ok("finished", true)
  end]]
files["/c/20-throws.lua"] = [[return function() error("broken check", 0) end]]
files["/c/30-short.lua"] = [[return function(t) t.ok("ran", true) end]]

-- The kernel runs inside the host's coroutine, so a yield there is legal
-- and proc has no current process.
local function inKernel(fn)
  local co = coroutine.create(fn)
  local out
  repeat
    out = table.pack(coroutine.resume(co))
    if not out[1] then return false, out[2] end
  until coroutine.status(co) == "dead"
  return true, out[2]
end

print("=== the battery pauses before the watchdog ===")
print()
comp.pushSignal("component_added", "addr-1", "printer")
local ok, res = inKernel(function()
  return selftest.run({ fs = fakeFs, computer = comp, cfg = {},
    files = { "/c/10-long.lua", "/c/20-throws.lua", "/c/30-short.lua" } })
end)
test("a battery with 9 s of work finishes", ok and type(res) == "table", res)
test("...the watchdog never tripped", not M.tripped, "longest stretch " .. M.longest)
test("...it paused about every half second", M.longest < 1, "longest stretch " .. M.longest)
test("...and its checks were counted", type(res) == "table" and res.pass == 2 and res.fail == 1)

local got = {}
for _, s in ipairs(M.queue) do got[#got + 1] = s[1] .. ":" .. tostring(s[3]) end
test("every signal that arrived is queued again, oldest first",
  table.concat(got, " ") == "component_added:printer key_down:20 key_down:40 key_down:60 key_down:80",
  table.concat(got, " "))
test("...with its arguments", M.queue[1] and M.queue[1].n == 3 and M.queue[1][2] == "addr-1")

print()
print("-- nothing of it is left behind --")
M.queue = {}
comp.pushSignal("key_down", "kbd", 1, 0)
local yielded
inKernel(function()
  M.now = M.now + 3
  yielded = proc.yieldCooperative()
end)
test("after the battery, a kernel-context call pauses nothing", yielded == false)
test("...and the queue is untouched", #M.queue == 1)

-- An error that escapes the run must not leave the pause installed either.
local okE = inKernel(function()
  return selftest.run({ fs = fakeFs, computer = comp, cfg = {}, files = 5 })
end)
inKernel(function() M.now = M.now + 3; yielded = proc.yieldCooperative() end)
test("nor after a battery that errored", okE == false and yielded == false and #M.queue == 1)

print()
print(string.format("Results: %d passed, %d failed", passed, failed))
if failed > 0 then print("*** TESTS FAILED ***"); os.exit(1)
else print("All tests passed."); return true end
