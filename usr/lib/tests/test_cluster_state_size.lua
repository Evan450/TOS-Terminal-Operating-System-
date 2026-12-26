-- ╔══════════════════════════════════════════════════════════════════╗
-- ║  Regression Test: the cluster's own files outlive their size      ║
-- ║                                                                    ║
-- ║  The Master wrote /var/cluster/state.dat at any size and read it   ║
-- ║  back up to 256 KB; a Storage Node did the same with its index at  ║
-- ║  64 KB. Past that they came up empty after a restart, said so only ║
-- ║  in the log, and the next save wrote "nothing" over the lot. A     ║
-- ║  full disk was the same: the save failed and nobody heard. And a   ║
-- ║  stored key's expiry was uptime, which starts again at 0           ║
-- ║  (2026-12-22).                                                     ║
-- ║                                                                    ║
-- ║  The real daemons on the real kernel.net, .event and .fs; only the ║
-- ║  modem, the disk and the clock are fakes (fixture_lan.lua).        ║
-- ╚══════════════════════════════════════════════════════════════════╝
-- Run: lua usr/lib/tests/test_cluster_state_size.lua   (from TOS-Dev)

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
  CLUSTER .. "manager-skeleton/usr/lib/%s.lua", CLUSTER .. "storage-skeleton/usr/lib/%s.lua" }
local MA = "aaaa0000-0000-0000-0000-00000000000a"
local WA = "bbbb0000-0000-0000-0000-00000000000b"
local STATE = "/var/cluster/state.dat"

local function logged(n, what)
  for _, l in ipairs(n.logs) do if l:find(what, 1, true) then return l end end
end

local function master(disk)
  local lan = LAN.new({ paths = PATHS })
  local m = lan:node("master", MA, { disk = disk or LAN.disk() })
  m.d = m.require("clusterd")
  m.state = m.require("cluster.state")
  return lan, m
end

local function again(lan, m, off)
  local n = lan:reboot(m, off)
  n.d = n.require("clusterd")
  n.state = n.require("cluster.state")
  return n
end

local function count(t) local n = 0; for _ in pairs(t) do n = n + 1 end; return n end

-- A job that ran and ended, with a result of `bytes`.
local function endedJob(m, bytes, as)
  local id = m.state.createJob({ tasks = { { code = "return 1" } }, submitted_by = "t" })
  local aid = m.state.addAssignment(id, { tasks_inline = {} })
  m.state.setAssignmentState(id, aid, "completed",
    { result = { status = "ok", output_inline = { ("r"):rep(bytes) } } })
  m.state.setJobState(id, as or "done")
  return id
end

print("=== the cluster's own files outlive their size ===")

print("\n-- the Master: a state file over 256 KB --")
do
  local lan, m = master()
  assert(m.d.start())
  m.state.registerManager(WA, { hostname = "w1", profile = "mixed", worker_count = 4 })
  -- As a Master that never forgot a job left it: written by hand, so this
  -- does not depend on what the Master now does to stay small.
  for i = 1, 90 do
    m.state._data.jobs[i] = { job_id = i, state = "done", submitted_by = "t", submitted_at = 5,
      assignments = { [i] = { assignment_id = i, job_id = i, state = "completed", attempts = 1,
        result = { status = "ok", output_inline = { ("r"):rep(3500) } } } } }
  end
  m.state._data.job_id_counter, m.state._data.assignment_id_counter = 91, 91
  assert(m.state.save(STATE))
  local size = #m.disk.files[STATE]
  test("(the file is over 256 KB)", size > 256 * 1024, size)
  m = again(lan, m)
  test("the Master starts on it", m.d.start() == true)
  test("...and still knows its Manager", count(m.state._data.managers) == 1,
    count(m.state._data.managers))
  test("...and the last job it ran", m.state.getJob(90) ~= nil)
  test("...and does not hand out a job number twice", m.state._data.job_id_counter == 91,
    m.state._data.job_id_counter)
  m.state.setStorageNode({ address = WA })
  m = again(lan, m)
  assert(m.d.start())
  test("the next save does not wipe it", count(m.state._data.managers) == 1
    and m.state.getJob(90) ~= nil)
end

print("\n-- the Master: jobs that ended do not pile up for ever --")
do
  local lan, m = master()
  assert(m.d.start())
  local first = endedJob(m, 2000)
  local running = m.state.createJob({ tasks = { { code = "return 1" } } })
  m.state.addAssignment(running, { tasks_inline = {} })
  for _ = 1, 150 do endedJob(m, 2000) end
  local retry = endedJob(m, 2000, "failed")
  local size = #m.disk.files[STATE]
  test("150 results of 2 KB leave a small file", size < 200 * 1024, size)
  test("the oldest ended job is forgotten", m.state.getJob(first) == nil)
  test("a job still running never is", m.state.getJob(running) ~= nil)
  test("the newest is kept", m.state.getJob(retry) ~= nil)
  test("...with the spec a retry needs", (m.state.jobSpec(retry)) ~= nil)
  local big = endedJob(m, 200 * 1024)
  test("one result bigger than the limit is still kept while it is the newest",
    m.state.getJob(big) ~= nil)
  local specs = 0
  for p in pairs(m.disk.files) do if p:find("/specs/", 1, true) then specs = specs + 1 end end
  test("no spec file outlives its job", specs <= 2, specs)
end

print("\n-- the Master: a file it cannot read --")
do
  local lan, m = master()
  m.disk.put(STATE, "return { managers = { [\"x\"] = { hostname = \"w1\" ")
  test("a damaged file does not stop the Master", m.d.start() == true)
  test("...and is put aside, not written over",
    (m.disk.files[STATE .. ".damaged"] or ""):find("hostname", 1, true) ~= nil)
  test("...and the log says where", logged(m, STATE .. ".damaged") ~= nil)
  m.state.registerManager(WA, { hostname = "w2", profile = "mixed", worker_count = 4 })
  m = again(lan, m)
  assert(m.d.start())
  test("from there on it saves as usual", count(m.state._data.managers) == 1)

  -- Nothing is wrong with the file: this machine has no room for it.
  local before = m.disk.files[STATE]
  m = again(lan, m)
  local ser = m.require("kernel.serialize")
  local real = ser.decode
  ser.decode = function(s, o)
    if #s == #before then return nil, "not enough memory" end
    return real(s, o)
  end
  local ok, why = m.d.start()
  test("with no memory for its state the Master does not start", ok == false, ok)
  test("...and says why", tostring(why):find("not enough memory", 1, true) ~= nil, why)
  test("...and the file is as it was", m.disk.files[STATE] == before)
end

print("\n-- the Master: a save that did not happen --")
do
  local lan, m = master()
  assert(m.d.start())
  m.state.registerManager(WA, { hostname = "w1", profile = "mixed", worker_count = 4 })
  local before = m.disk.files[STATE]
  m.disk.capacity = 0
  local id = m.state.createJob({ tasks = { { code = "return 1" } } })
  test("on a full disk the last good file stays", m.disk.files[STATE] == before)
  test("...and no half of the new one is left", m.disk.files[STATE .. ".tmp"] == nil)
  m.disk.capacity = 1e9
  lan:run(3)
  test("when there is room again it is saved after all",
    ((m.require("kernel.serialize").decode(m.disk.files[STATE]) or {}).jobs or {})[id] ~= nil)

  -- The power goes between removing the old file and naming the new one.
  m = again(lan, m)
  m.disk.files[STATE .. ".tmp"], m.disk.files[STATE] = m.disk.files[STATE], nil
  assert(m.d.start())
  test("a cut in the middle of a save loses nothing", count(m.state._data.managers) == 1)
end

print("\n-- the Master: times in the file --")
do
  local lan, m = master()
  lan:run(5000, 5)
  assert(m.d.start())
  local id = m.state.createJob({ tasks = { { code = "return 1" } } })
  local up = m.require("computer").uptime
  local aid = m.state.addAssignment(id, { tasks_inline = {}, timeout = 60, state = "running",
    assigned_to = "x", dispatched_at = up() })
  m = again(lan, m, 5)
  assert(m.d.start())
  up = m.require("computer").uptime
  local a = m.state.getJob(id).assignments[aid]
  test("work with a minute to run still has it after a restart",
    a.timeout == 60 and math.abs(a.dispatched_at - up()) < 2, a.dispatched_at - up())
  test("...and the job was not submitted in the future", m.state.getJob(id).submitted_at <= up())
end

-- ══════════════════════════════════════════════════════════════════
local ROOT = "/var/cluster-store"
local function node(disk, lan)
  lan = lan or LAN.new({ paths = PATHS })
  local n = lan:node("store", WA, { disk = disk or LAN.disk() })
  if not n.disk.files["/etc/cluster-storage.cfg"] then
    n.disk.put("/etc/cluster-storage.cfg", ('return { master = %q, capacity = 1000000 }'):format(MA))
  end
  n.d = n.require("cluster-storaged")
  n.store = n.require("cluster.store")
  return lan, n
end
local function nodeAgain(lan, n, off)
  local x = lan:reboot(n, off)
  x.d = x.require("cluster-storaged")
  x.store = x.require("cluster.store")
  return x
end

print("\n-- a Storage Node: an index over 64 KB --")
do
  local lan, n = node()
  assert(n.d.start())
  for i = 1, 450 do assert(n.store.put(string.format("shared/key-%04d", i), "value " .. i, { ttl = 80000 })) end
  test("(the index is over 64 KB)", #n.disk.files[ROOT .. "/.index"] > 65536,
    #n.disk.files[ROOT .. "/.index"])
  n = nodeAgain(lan, n)
  test("the node starts on it", n.d.start() == true)
  test("...holding every key", n.store.stats().keys == 450, n.store.stats().keys)
  test("...and their values", n.store.get("shared/key-0001") == "value 1")
  assert(n.store.put("shared/new", "x"))
  n = nodeAgain(lan, n)
  assert(n.d.start())
  test("the next write does not wipe them", n.store.stats().keys == 451, n.store.stats().keys)

  n = nodeAgain(lan, n)
  local idx = n.disk.files[ROOT .. "/.index"]
  n.disk.files[ROOT .. "/.index.tmp"], n.disk.files[ROOT .. "/.index"] = idx, nil
  assert(n.d.start())
  test("nor does a cut in the middle of saving the index", n.store.stats().keys == 451,
    n.store.stats().keys)

  n = nodeAgain(lan, n)
  n.disk.files[ROOT .. "/.index"] = "return { index = { "
  local ok, why = n.d.start()
  test("a damaged index stops the node instead of emptying it", ok == false, ok)
  test("...which names the file", tostring(why):find(ROOT .. "/.index", 1, true) ~= nil, why)
  test("...and leaves it alone", n.disk.files[ROOT .. "/.index"] == "return { index = { ")
end

print("\n-- a Storage Node: when a key expires --")
do
  local lan, n = node()
  lan:run(200000, 50)
  assert(n.d.start())
  assert(n.store.put("job-1/tasks/1", "tasks", { ttl = 3600 }))
  n = nodeAgain(lan, n)
  assert(n.d.start())
  lan:run(1800, 1)
  test("half an hour into its hour it is there, restart or not", n.store.exists("job-1/tasks/1"))
  lan:run(1900, 1)
  test("after its hour it is gone", not n.store.exists("job-1/tasks/1"))
  test("...and off the disk", n.disk.files[ROOT .. "/job-1/tasks/1"] == nil)

  -- With a clock to ask, the time the node was off counts too.
  assert(n.store.put("job-2/tasks/1", "tasks", { ttl = 3600 }))
  local now = 1790000000
  n.fs.hostTime = function() return now end
  assert(n.store.saveIndex())
  n = nodeAgain(lan, n)
  n.fs.hostTime = function() return now + 7200 end
  assert(n.d.start())
  lan:run(70, 1)
  test("a key whose hour ran out while the node was off goes at the next sweep",
    not n.store.exists("job-2/tasks/1"))
end

print("\n-- a Storage Node: a full disk --")
do
  local _, n = node()
  assert(n.d.start())
  assert(n.store.put("shared/a", "one", { ttl = 3600 }))
  local used = 0
  for _, d in pairs(n.disk.files) do used = used + #d end
  n.disk.capacity = used + 60
  local ack, why = n.store.put("shared/b", ("x"):rep(50), { ttl = 3600 })
  test("a write whose record cannot be kept is refused", ack == nil and why ~= nil, ack and "acked" or why)
  test("...and leaves nothing behind", n.disk.files[ROOT .. "/shared/b"] == nil
    and n.disk.files[ROOT .. "/.index.tmp"] == nil and n.disk.files[ROOT .. "/shared/b.tmp"] == nil)
  test("...and what was there is there", n.store.get("shared/a") == "one"
    and n.store.stats().keys == 1)
end

print("\n-- a Storage Node: a value that grows on the wire --")
do
  local lan, n = node()
  assert(n.d.start())
  local value = ('say "hi"\n'):rep(900)
  assert(n.store.put("shared/quotes", value, { ttl = 3600 }))
  local parts, total = {}, nil
  local ser = n.require("kernel.serialize")
  lan:add({ addr = MA, queue = {}, turn = function(self)
    while #self.queue > 0 do
      local s = table.remove(self.queue, 1)
      local t = ser.decode(s[6])
      if type(t) == "table" and t.op == "RES" then parts[t.chunk], total = t.data, t.total end
    end
  end })
  local asker = lan.nodes[#lan.nodes]
  lan:transmit(asker, WA, 2100, ser.encode({ magic = "PUB", op = "GET", key = "shared/quotes", req_id = 7 }))
  lan:run(2)
  local whole = total and #parts == total and table.concat(parts)
  test("it arrives whole", whole == value, tostring(total) .. " parts promised, " .. #parts .. " came")

  -- 120 rows are more than one packet holds: the Master's own list and
  -- repair got no answer at all.
  for i = 1, 120 do assert(n.store.put(("shared/a-longer-name-%04d"):format(i), "v", { ttl = 3600 })) end
  local proto = n.require("kernel.net.protocol")
  local net = n.require("kernel.net")
  local real, got, kept = net.send, nil, nil
  net.send = function(to, pkt, ...)
    local ok, why = real(to, pkt, ...)
    if pkt.type == proto.TYPE.STORE_LIST_RES then got = pkt.payload; kept = ok end
    return ok, why
  end
  n.d._onList({ payload = { prefix = "shared/" } }, MA)
  test("a list too long for a packet is cut to one that fits", kept ~= false and got and #got.keys > 20,
    got and #got.keys)
  test("...and says there are more", got and got.truncated == true)
end

print("\n-- how many ended jobs a Master of a size remembers --")
for _, size in ipairs({ { "2 MB", 2e6 }, { "16 MB", 16e6 } }) do
  local lan, m = master()
  m.require("computer").totalMemory = function() return size[2] end
  assert(m.d.start())
  local last
  for _ = 1, 130 do last = endedJob(m, 600) end
  local text, n = 0, count(m.state._data.jobs)
  for _, j in pairs(m.state._data.jobs) do text = text + #m.require("kernel.serialize").compact(j) end
  if size[2] == 2e6 then
    test("2 MB: no more than 1/48 of its memory, as text", text <= 2e6 / 48 and n >= 20, n .. " jobs, " .. text .. " bytes")
    test("...with the last one", m.state.getJob(last) ~= nil)
  else
    test("16 MB: a hundred", n == 100, n .. " jobs, " .. text .. " bytes")
  end
end
do
  local lan, m = master()
  assert(m.d.start())
  local id = m.state.createJob({ tasks = { { code = ("x"):rep(3000) } }, submitted_by = "t" })
  local aid = m.state.addAssignment(id, { tasks_inline = { { code = ("x"):rep(3000) } }, inputs_inline = { ("y"):rep(3000) } })
  local a = m.state.getJob(id).assignments[aid]
  test("a job keeps its tasks while it runs", a.tasks_inline ~= nil and a.inputs_inline ~= nil)
  m.state.setAssignmentState(id, aid, "failed", { result = { status = "failed" } })
  m.state.setJobState(id, "failed")
  test("...and not after: only how many there were", a.tasks_inline == nil and a.inputs_inline == nil and a.task_count == 1)
  test("...and can still be retried", (m.state.jobSpec(id) or {}).tasks ~= nil)
end

print("\n-- what a Master that starts again finds in its file --")
do
  local lan, m = master()
  assert(m.d.start())
  -- As a version before 1.3.1 left an ended job: with all its tasks.
  local old = endedJob(m, 100)
  local _, a = next(m.state.getJob(old).assignments)
  a.tasks_inline, a.inputs_inline = { { code = ("x"):rep(3000) }, { code = "return 2" } }, { ("y"):rep(3000) }
  local id = m.state.createJob({ tasks = { { code = "return 1" } }, submitted_by = "t", compute_profile = "compute_bound" })
  local one = m.state.addAssignment(id, { tasks_inline = { { code = "return 1" } } })
  local two = m.state.addAssignment(id, { tasks_inline = { { code = "return 1" } } })
  local three = m.state.addAssignment(id, { tasks_inline = { { code = "return 1" } } })
  m.state.setAssignmentState(id, one, "running", { assigned_to = WA })
  m.state.setAssignmentState(id, two, "running", { assigned_to = WA })
  test("two of three tasks that take a whole core are out", m.state.computeBoundInFlight() == 2)
  assert(m.state.save())
  m = again(lan, m)
  assert(m.d.start())
  test("it still counts them, so no more go out than the host has cores for", m.state.computeBoundInFlight() == 2,
    m.state.computeBoundInFlight())
  m.state.setAssignmentState(id, one, "completed", {})
  test("...and one less when one is done", m.state.computeBoundInFlight() == 1, m.state.computeBoundInFlight())
  _, a = next(m.state.getJob(old).assignments)
  test("an ended job's tasks are not kept in memory and written again", a.tasks_inline == nil and a.inputs_inline == nil and a.task_count == 2)
  a = m.state.getJob(id).assignments[three]
  test("...one that has not run keeps its own", a.tasks_inline ~= nil)
end

print()
print(string.format("Results: %d passed, %d failed", passed, failed))
if failed > 0 then print("*** TESTS FAILED ***"); os.exit(1)
else print("All tests passed.") end
