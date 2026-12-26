-- SPDX-License-Identifier: GPL-3.0-or-later
-- Copyright (C) 2026 Discover! Interactive
-- ╔══════════════════════════════════════════════════════════════════╗
-- ║  Regression Test: a cluster's work goes to all of its Managers     ║
-- ║                                                                    ║
-- ║  The Master learned how busy a Manager is from its heartbeat, once ║
-- ║  every 5 seconds, and from nothing else. Whatever waited at one    ║
-- ║  look all went to the same Manager while the other stood idle, and ║
-- ║  what was left over waited for a heartbeat after every worker had  ║
-- ║  finished (2026-12-25).                                            ║
-- ║                                                                    ║
-- ║  The real clusterd and the real cluster-managers on the real       ║
-- ║  kernel.net; only the modem, the disk and the clock are fakes.     ║
-- ╚══════════════════════════════════════════════════════════════════╝
-- Run: lua usr/lib/tests/test_cluster_spread.lua   (from TOS-Dev)

local passed, failed = 0, 0
local function test(name, cond, detail)
  if cond then passed = passed + 1; print("  PASS: " .. name)
  else
    failed = failed + 1
    print("  FAIL: " .. name .. (detail ~= nil and ("  (" .. tostring(detail) .. ")") or ""))
  end
end

-- Beside TOS-Dev here, inside it on the public dev branch.
local CLUSTER = "../TOS-Extras/cluster/"
do
  local inside = io.open("TOS-Extras/cluster/README.md", "rb")
  if inside then inside:close(); CLUSTER = "TOS-Extras/cluster/" end
end
do
  local f = io.open(CLUSTER .. "master-skeleton/clusterd.lua", "rb")
  if not f then
    print("  SKIP: TOS-Extras is not beside TOS-Dev")
    print("Results: 0 passed, 0 failed"); print("All tests passed."); return
  end
  f:close()
end

local LAN = dofile("usr/lib/tests/fixture_lan.lua")
local PATHS = { CLUSTER .. "master-skeleton/%s.lua", CLUSTER .. "master-skeleton/lib/%s.lua",
  CLUSTER .. "manager-skeleton/usr/lib/%s.lua" }
local MA = "aaaa0000-0000-0000-0000-00000000000a"
local WA = "bbbb0000-0000-0000-0000-00000000000b"
local VA = "cccc0000-0000-0000-0000-00000000000c"

local function asMaster(m)
  m.d = m.require("clusterd")
  m.api = m.require("cluster.api")
  return m
end
local function asManager(w)
  w.d = w.require("cluster-manager")
  return w
end

-- A Master and a Manager per { name, addr, extra config }, registered.
local function cluster(managers)
  local lan = LAN.new({ paths = PATHS })
  local m = asMaster(lan:node("master", MA))
  local ws = {}
  for i, spec in ipairs(managers or { { "w1", WA } }) do
    local w = lan:node(spec[1], spec[2])
    w.disk.put("/etc/cluster-manager.cfg", ("return { master_address = %q, hostname = %q, %s }")
      :format(MA, spec[1], spec[3] or ""))
    lan:trust(m, w)
    ws[i] = asManager(w)
  end
  assert(m.d.start())
  for _, w in ipairs(ws) do assert(w.d.start()) end
  lan:run(12)
  return lan, m, table.unpack(ws)
end

-- `n` jobs of one task each, until all have ended. Returns whether all were
-- done, how long that took, and the most each Manager held at one time.
local function run(lan, m, n, extra)
  math.work = function(s) return lan:work(s) end
  local ids = {}
  for i = 1, n do
    local spec = { retry_policy = "none", tasks = { { code = "math.work(0.5) return _input * 2", input = i } } }
    for k, v in pairs(extra or {}) do spec[k] = v end
    ids[i] = assert(m.api.submit(spec))
  end
  local from, most, left, done = lan.clock, {}, n, 0
  while left > 0 and lan.clock - from < 300 do
    lan:run(0.25)
    local held = {}
    left, done = 0, 0
    for _, id in ipairs(ids) do
      local j = m.api.getJob(id)
      if j.state == "pending" or j.state == "running" then left = left + 1 end
      if j.state == "done" then done = done + 1 end
      for _, a in pairs(j.assignments_list) do
        if a.state == "running" then held[a.assigned_to] = (held[a.assigned_to] or 0) + 1 end
      end
    end
    for addr, k in pairs(held) do most[addr] = math.max(most[addr] or 0, k) end
  end
  return done == n, lan.clock - from, most
end
local function both(most) return tostring(most[WA]) .. " and " .. tostring(most[VA]) end

print("=== the work goes round ===")
print("\n-- two Managers with four workers each --")
do
  local lan, m = cluster({ { "w1", WA }, { "v1", VA } })
  local ok, took, most = run(lan, m, 8)
  test("eight jobs are done", ok)
  test("each Manager had four of them", most[WA] == 4 and most[VA] == 4, both(most))
  ok, took, most = run(lan, m, 24)
  test("twenty-four are done", ok)
  test("...and neither Manager held more than it has workers", (most[WA] or 0) <= 4 and (most[VA] or 0) <= 4, both(most))
  -- 12 s of work in all, on machines that work one after the other here.
  test("...with no wait for a heartbeat in between", took < 20, took .. " s")
end

print("\n-- one Manager, and more than the thread budget lets run at once --")
do
  local lan, m = cluster()
  local ok, took = run(lan, m, 24, { compute_profile = "compute_bound" })
  test("it goes on as results come in", ok and took < 20, tostring(ok) .. ", " .. took .. " s")
end

print("\n-- what a Manager says itself counts --")
do
  local lan, m = cluster({ { "w1", WA }, { "v1", VA } })
  local mgr = m.require("cluster.state").getManager(WA)
  mgr.last_snapshot.workers_busy = 4
  m.require("cluster.state").updateManagerHeartbeat(WA, mgr.last_snapshot)
  local ids = m.api.listManagers()
  test("...which is what `cluster managers` is given", ids[1].busy == 4 and ids[2].busy == 0,
    tostring(ids[1].busy) .. " and " .. tostring(ids[2].busy))
  local _, _, most = run(lan, m, 2)
  test("one that is full by its own account gets nothing", most[WA] == nil and most[VA] == 2, both(most))
  lan:run(12)
  test("...until its next heartbeat", mgr.busy == 0, mgr.busy)
end

print("\n-- more than there are workers, given one after another --")
-- The Master counting for itself made this refusal come at once: of twelve
-- jobs typed one after another a Manager with four workers got four, and the
-- rest were told there was no Manager.
do
  local lan, m = cluster()
  math.work = function(s) return lan:work(s) end
  local ids, no = {}, nil
  for i = 1, 12 do
    local id, why = m.api.submit({ tasks = { { code = "for i = 1, 8 do math.work(0.25) pause() end return _input", input = i } } })
    if id then ids[#ids + 1] = id else no = no or why end
    lan:run(0.4)
  end
  test("all twelve are taken", #ids == 12, #ids .. ": " .. tostring(no))
  lan:run(60)
  local done = 0
  for _, id in ipairs(ids) do if m.api.getJob(id).state == "done" then done = done + 1 end end
  test("...and done as workers come free", done == 12, done)

  local n, why = 0, nil
  for i = 1, 120 do
    local id
    id, why = m.api.submit({ tasks = { { code = "while true do pause() end" } } })
    if not id then break end
    n = n + 1
  end
  test("a small Master is not filled with them: at 100 it says so", n == 100 and tostring(why):match("^queue_full: ") ~= nil,
    n .. ": " .. tostring(why))
  for _, j in ipairs(m.api.listJobs(function(j) return j.state == "pending" or j.state == "running" end)) do m.api.cancelJob(j.job_id) end

  -- Twenty jobs of 28 KB filled an emulated Master of 2 MB until no command
  -- could be loaded any more, `cluster cancel` among them.
  lan:run(5)
  for i = 1, 4 do m.api.submit({ tasks = { { code = "while true do math.work(0.25) pause() end" } } }) lan:run(1.5) end
  local function big(tasks)
    local t = {}
    for i = 1, tasks do t[i] = { code = "while true do math.work(0.25) pause() end --" .. ("x"):rep(3500) } end
    return m.api.submit({ tasks = t, retry_policy = "none" })
  end
  local first = big(24)
  test("with every worker busy, a big job is taken to wait", first ~= nil)
  n, why = 1, nil
  for i = 1, 20 do
    local id
    id, why = big(1)
    if not id then break end
    n = n + 1
  end
  test("...and a second not, past 1/32 of the memory", n == 1 and tostring(why):match("^queue_full: ") ~= nil, n .. ": " .. tostring(why))
  m.api.cancelJob(first)
  n = 0
  for i = 1, 40 do
    local id
    id, why = big(1)
    if not id then break end
    n = n + 1
  end
  test("small ones until they are as much", n >= 15 and n <= 17, n)
  for _, j in ipairs(m.api.listJobs(function(j) return j.state == "pending" or j.state == "running" end)) do m.api.cancelJob(j.job_id) end
  m.api.drainManager(1)
  n, why = m.api.submit({ tasks = { { code = "return 1" } } })
  test("with no Manager to wait for it is still refused", n == nil and tostring(why):match("^no_eligible_manager: ") ~= nil, why)
end

print()
print(string.format("Results: %d passed, %d failed", passed, failed))
if failed > 0 then print("*** TESTS FAILED ***"); os.exit(1) end
print("All tests passed.")
