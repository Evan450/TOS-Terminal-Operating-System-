-- ╔══════════════════════════════════════════════════════════════════╗
-- ║  Regression Test: a cluster job always ends                       ║
-- ║                                                                    ║
-- ║  A job read "running" for ever when its result did not fit one     ║
-- ║  packet, when the Master or the Manager restarted at the wrong     ║
-- ║  moment, and when the packet with the result was simply lost. A    ║
-- ║  Manager the operator forgot never came back. A Manager that       ║
-- ║  refuses work was asked once a second while another stood idle.    ║
-- ║  And the answer to a cancel could cancel the retry (2026-12-22).   ║
-- ║                                                                    ║
-- ║  The real clusterd and the real cluster-manager on the real        ║
-- ║  kernel.net; only the modem, the disk and the clock are fakes.     ║
-- ╚══════════════════════════════════════════════════════════════════╝
-- Run: lua usr/lib/tests/test_cluster_stuck_jobs.lua   (from TOS-Dev)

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

local function submit(m, spec) return (assert(m.api.submit(spec))) end
local function job(m, id)
  local j = m.api.getJob(id)
  return j, j and j.assignments_list[1]
end
-- Until the job ends, or `limit` seconds. Returns its state and how long.
local function finish(lan, m, id, limit)
  local from = lan.clock
  while lan.clock - from < limit do
    local j = m.api.getJob(id)
    if not j or (j.state ~= "pending" and j.state ~= "running") then break end
    lan:run(0.5)
  end
  local j = m.api.getJob(id)
  return j and j.state, lan.clock - from
end
local function firstError(a)
  local e = a and a.result and a.result.errors
  return type(e) == "table" and tostring(select(2, next(e))) or tostring(e)
end
-- The next `n` packets of a kind from `node` are lost on the way.
local function lose(lan, node, kind, n)
  local lost = 0
  lan.filter = function(from, _, data)
    if from == node and lost < n and data:find('"' .. kind .. '"', 1, true) then
      lost = lost + 1
      return false
    end
  end
  return function() return lost end
end

print("=== a cluster job always ends ===")

print("\n-- results of every size --")
do
  local lan, m = cluster()
  for _, n in ipairs({ 100, 2000, 4400, 6000, 20000 }) do
    local id = submit(m, { tasks = { { code = ("return ('say \"hi\"\\n'):rep(%d)"):format(n // 9) } } })
    local state, took = finish(lan, m, id, 60)
    local _, a = job(m, id)
    local out = a and a.result and type(a.result.output_inline) == "table" and a.result.output_inline[1]
    test("a result of " .. n .. " bytes arrives, whole", state == "done"
      and out == ('say "hi"\n'):rep(n // 9), tostring(state) .. " after " .. took .. " s")
  end
  -- Small on the wire, large to unpack: kernel.net refuses such a packet.
  local id = submit(m, { tasks = { { code = "local t = {} for i = 1, 900 do t[i] = {} end return t" } } })
  local state = finish(lan, m, id, 60)
  local _, a = job(m, id)
  test("so does a table of 900 small tables", state == "done" and a.result.output_inline
    and #a.result.output_inline[1] == 900, state)

  id = submit(m, { tasks = { { code = "return ('x'):rep(200000)" } } })
  local took
  state, took = finish(lan, m, id, 120)
  _, a = job(m, id)
  test("one too big to send at all fails the job", state == "failed", state)
  test("...at once: trying again would end the same way", a.attempts == 1 and took < 10,
    a.attempts .. " tries, " .. took .. " s")
  test("...and says so", firstError(a):find("too big", 1, true) ~= nil, firstError(a))
end

print("\n-- results that cannot be sent --")
do
  local lan, m = cluster()
  for what, code in pairs({
    ["a function"] = "return pairs",
    ["a table that holds itself"] = "local t = {} t.me = t return t",
    ["1/0"] = "return 1/0",
    ["a function in a table"] = "return { 1, { f = pairs } }",
  }) do
    local id = submit(m, { retry_policy = "none", tasks = { { code = code } } })
    local state = finish(lan, m, id, 60)
    local _, a = job(m, id)
    test("returning " .. what .. " fails the task and says why",
      state == "failed" and firstError(a):find("cannot be sent", 1, true) ~= nil,
      tostring(state) .. ": " .. firstError(a))
  end
end

print("\n-- a packet that is lost --")
do
  local lan, m, w = cluster()
  local T = m.require("kernel.net.protocol").TYPE
  local lost = lose(lan, w, T.CLUSTER_RESULT, 2)
  local id = submit(m, { tasks = { { code = "return 1" } } })
  local state, took = finish(lan, m, id, 120)
  test("a result lost twice is sent again", state == "done" and lost() == 2,
    tostring(state) .. " after " .. took .. " s, lost " .. lost())
  test("...without running the job again", select(2, job(m, id)).attempts == 1)

  lost = lose(lan, m, T.CLUSTER_ASSIGN, 1)
  id = submit(m, { tasks = { { code = "return 2" } } })
  state, took = finish(lan, m, id, 120)
  test("an assignment that never arrived is sent again", state == "done" and lost() == 1,
    tostring(state) .. " after " .. took .. " s")
  lan.filter = nil
  lan:run(120)
  test("once the Master has a result it is not sent for ever", (function()
    local n = 0
    lan.filter = function(from, _, data)
      if from == w and data:find('"' .. T.CLUSTER_RESULT .. '"', 1, true) then n = n + 1 end
    end
    lan:run(120)
    lan.filter = nil
    return n == 0
  end)())
end

print("\n-- a restart in the middle --")
do
  local lan, m, w = cluster()
  -- The result leaves while the Master is off.
  lan.filter = function(from) if from == w then return false end end
  local id = submit(m, { tasks = { { code = "return 'kept'" } } })
  lan:run(2)
  lan.filter = nil
  m = asMaster(lan:reboot(m, 10))
  assert(m.d.start())
  local state, took = finish(lan, m, id, 120)
  local _, a = job(m, id)
  test("the Master restarts: the job ends", state == "done",
    tostring(state) .. " after " .. took .. " s")
  test("...with the result the Manager kept for it", a and a.attempts == 1
    and a.result and a.result.output_inline[1] == "kept", a and a.attempts)

  -- The Manager restarts with the work in hand, inside the 30 s before the
  -- Master would call it offline.
  lan.filter = function(from) if from == w then return false end end
  id = submit(m, { tasks = { { code = "return 1" } } })
  lan:run(2)
  lan.filter = nil
  w = asManager(lan:reboot(w, 15))
  assert(w.d.start())
  state, took = finish(lan, m, id, 120)
  test("the Manager restarts: the job is run again", state == "done",
    tostring(state) .. " after " .. took .. " s")

  lan.filter = function(from) if from == w then return false end end
  id = submit(m, { retry_policy = "none", tasks = { { code = "return 1" } } })
  lan:run(2)
  lan.filter = nil
  w = asManager(lan:reboot(w, 15))
  assert(w.d.start())
  state = finish(lan, m, id, 120)
  test("...or, when it may run only once, ends as failed", state == "failed", state)
end

print("\n-- a Manager that was forgotten --")
do
  local lan, m, w = cluster()
  local cut = function(from, to) if from == w or to == w.addr then return false end end
  lan.filter = cut
  lan:run(45)
  test("(it is offline)", m.api.listManagers()[1].state == "offline")
  assert(m.api.forgetManager(1))
  lan.filter = nil
  lan:run(75)
  test("back on the network it registers again by itself", #m.api.listManagers() == 1
    and m.api.listManagers()[1].state == "active", #m.api.listManagers())
  local id, why = m.api.submit({ tasks = { { code = "return 1" } } })
  test("...and is given work", id and (finish(lan, m, id, 30)) == "done", why)
end

print("\n-- a Manager that says no --")
do
  local lan, m, w = cluster({ { "w1", WA, 'worker_count = 8, task_execution = "refuse"' }, { "w2", VA } })
  local T = m.require("kernel.net.protocol").TYPE
  local asked = 0
  lan.filter = function(from, to, data)
    if from == m and to == w.addr and data:find('"' .. T.CLUSTER_ASSIGN .. '"', 1, true) then
      asked = asked + 1
    end
  end
  local id = submit(m, { tasks = { { code = "return 1" } } })
  local state, took = finish(lan, m, id, 60)
  local _, a = job(m, id)
  test("the job goes to the one that will", state == "done" and a.assigned_to == VA, state)
  test("...within seconds", took < 6, took)
  test("...having asked the first one once", asked == 1, asked)
  test("...and not counted that as a try", a.attempts == 1, a.attempts)
end

print("\n-- the answer to a cancel --")
do
  local lan, m, w = cluster()
  local T = m.require("kernel.net.protocol").TYPE
  -- The assignment is lost, its deadline passes, the Master cancels it and
  -- queues it again; the Manager answers "cancelled" for work it never had.
  local lost = lose(lan, m, T.CLUSTER_ASSIGN, 1)
  local id = submit(m, { deadline = m.require("computer").uptime() + 4, tasks = { { code = "return 1" } } })
  lan:run(3)
  local j = m.require("cluster.state")._data.jobs[id]
  lan:run(3)
  for _, a in pairs(j.assignments) do a.deadline = 0 end
  local state = finish(lan, m, id, 120)
  local _, a = job(m, id)
  test("does not cancel the second try", lost() == 1 and state == "done"
    and a.state == "completed", tostring(state) .. ", " .. tostring(a and a.state))
  test("(the Manager is still there)", w.d.status().registered)
end

print()
print(string.format("Results: %d passed, %d failed", passed, failed))
if failed > 0 then print("*** TESTS FAILED ***"); os.exit(1)
else print("All tests passed.") end
