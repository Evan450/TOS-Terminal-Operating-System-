-- SPDX-License-Identifier: GPL-3.0-or-later
-- Copyright (C) 2026 Discover! Interactive
-- ╔══════════════════════════════════════════════════════════════════╗
-- ║  Regression Test: a cluster machine gets its network card back     ║
-- ║                                                                    ║
-- ║  A Storage Node, a Manager with workers and a worker each open     ║
-- ║  ports of their own, once, at the start. With the card taken out   ║
-- ║  and put back those stayed closed: the node answered nobody and    ║
-- ║  the worker was given nothing, until somebody restarted them.      ║
-- ║                                                                    ║
-- ║  The real clusterd, cluster-manager, cluster-storaged and the      ║
-- ║  OpenOS worker on the real kernel.net; the card is a fake.         ║
-- ╚══════════════════════════════════════════════════════════════════╝
-- Run: lua usr/lib/tests/test_cluster_card_swap.lua   (from TOS-Dev)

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
  local f = io.open(CLUSTER .. "openos/cluster-worker.lua", "rb")
  if not f then
    print("  SKIP: TOS-Extras is not beside TOS-Dev")
    print("Results: 0 passed, 0 failed"); print("All tests passed."); return
  end
  f:close()
end

local LAN = dofile("usr/lib/tests/fixture_lan.lua")
local PATHS = { CLUSTER .. "master-skeleton/%s.lua", CLUSTER .. "master-skeleton/lib/%s.lua",
  CLUSTER .. "manager-skeleton/usr/lib/%s.lua", CLUSTER .. "storage-skeleton/usr/lib/%s.lua" }
local MA = "aaaa0000-0000-0000-0000-00000000000a"
local WA = "bbbb0000-0000-0000-0000-00000000000b"
local SA = "cccc0000-0000-0000-0000-00000000000c"
local OA = "dddd0000-0000-0000-0000-00000000000d"
local SECRET = "worker-shared-secret-0123456789"

local lan = LAN.new({ paths = PATHS })
local m, w, s = lan:node("master", MA), lan:node("w1", WA), lan:node("s1", SA)
m.disk.put("/etc/cluster-master.cfg", ("return { storage_node_address = %q }"):format(SA))
w.disk.put("/etc/cluster-manager.cfg", ([[return { master_address = %q, hostname = "w1",
  worker_bridge_enabled = true, worker_bridge_mode = "prefer", worker_bridge_secret = %q }]]):format(MA, SECRET))
s.disk.put("/etc/cluster-storage.cfg", ("return { master = %q, capacity = 1000000 }"):format(MA))
lan:trust(m, w); lan:trust(m, s)
s.d = s.require("cluster-storaged"); assert(s.d.start())
m.d, m.api = m.require("clusterd"), m.require("cluster.api"); assert(m.d.start())
w.d = w.require("cluster-manager"); assert(w.d.start())
local o = lan:openos("ow1", OA, CLUSTER .. "openos/cluster-worker.lua",
  ("return { domain_id = 0, hostname = 'ow1', shared_secret = %q }"):format(SECRET))
lan:run(15)

local toWorker = 0
lan.filter = function(_, to, data)
  if to == OA and data:find('"TASK"', 1, true) then toWorker = toWorker + 1 end
end
-- Twelve tasks that no packet carries go through the node; four short ones go
-- to the Manager's worker.
local function job(big)
  toWorker = 0
  local tasks = {}
  for i = 1, big and 12 or 4 do
    tasks[i] = { code = "return #_input + " .. i, input = ("x"):rep(big and 350 or 5) }
  end
  local id, err = lan:call(m, function() return m.api.submit({ tasks = tasks }) end, 600)
  if not id then return err end
  local stop = lan.clock + 90
  while lan.clock < stop do
    local j = m.api.getJob(id)
    if j.state ~= "pending" and j.state ~= "running" then break end
    lan:run(0.5)
  end
  local j = m.api.getJob(id)
  local a = j.assignments_list[1]
  if big and j.state == "done" and not (a and a.tasks_ref) then return "done without the node" end
  return j.state .. (j.state == "done" and "" or " " .. tostring(a and (a.reason or a.waiting)))
end
local function idle()
  local t = {}
  for _, x in ipairs(w.d.workers()) do t[#t + 1] = x.hostname .. ":" .. x.state end
  return table.concat(t, " ")
end

print("=== a cluster machine gets its network card back ===")
local how = job(true)
test("setup: a large job goes through the node", how == "done", how)
how = job()
test("setup: a small one goes to the worker", how == "done" and toWorker > 0,
  how .. ", " .. toWorker .. " to the worker, " .. idle())

s:pullCard(); lan:run(5); s:putCard(); lan:run(5)
how = job(true)
test("the Storage Node: a job goes through it again", how == "done", how)

w:pullCard(); lan:run(5); w:putCard(); lan:run(15)
how = job()
test("the Manager: its worker gets tasks again", how == "done" and toWorker > 0,
  how .. ", " .. toWorker .. " to the worker, " .. idle())

o:pullCard(); lan:run(40); o:putCard(); lan:run(40)
how = job()
test("the worker, out for long enough to be given up", how == "done" and toWorker > 0,
  how .. ", " .. toWorker .. " to the worker, " .. idle())

print()
print(string.format("Results: %d passed, %d failed", passed, failed))
if failed > 0 then print("*** TESTS FAILED ***"); os.exit(1) end
print("All tests passed.")
