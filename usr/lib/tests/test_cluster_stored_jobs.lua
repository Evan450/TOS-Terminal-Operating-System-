-- ╔══════════════════════════════════════════════════════════════════╗
-- ║  Regression Test: what a job keeps on Public storage              ║
-- ║                                                                    ║
-- ║  Tasks, inputs and results that no packet carries go to the        ║
-- ║  Storage Node (storage-spec §9 step 5). Until 2026-12-24 inputs    ║
-- ║  over 4 KB and result_sink = "public" did nothing; a task list of  ║
-- ║  4 to 5 KB failed BECAUSE there was a node (one STORE_PUT of it    ║
-- ║  does not fit a sealed packet); and a job that waited an hour for  ║
-- ║  a Manager lost its tasks with their lease.                        ║
-- ║                                                                    ║
-- ║  The real clusterd, cluster-manager and cluster-storaged on the    ║
-- ║  real kernel.net; only the modem, the disk and the clock are fakes.║
-- ╚══════════════════════════════════════════════════════════════════╝
-- Run: lua usr/lib/tests/test_cluster_stored_jobs.lua   (from TOS-Dev)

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
local SA = { "cccc0000-0000-0000-0000-00000000000c", "dddd0000-0000-0000-0000-00000000000d" }
local HOUR = 3600

local function startStore(s)
  s.d = s.require("cluster-storaged")
  assert(s.d.start())
  s.store = s.require("cluster.store")
end

-- A Master, a Manager, and `nodes` Storage Nodes (more than one is a pool).
-- The Manager and the nodes have never heard of each other.
local function cluster(nodes, opts)
  opts = opts or {}
  local lan = LAN.new({ paths = PATHS })
  local m, w = lan:node("master", MA), lan:node("w1", WA)
  local ss = {}
  if nodes == 1 then
    m.disk.put("/etc/cluster-master.cfg", ("return { storage_node_address = %q }")
      :format(opts.onManager and WA or SA[1]))
  elseif nodes > 1 then
    m.disk.put("/etc/cluster-master.cfg", ("return { storage_pool = { %q, %q } }"):format(SA[1], SA[2]))
  end
  w.disk.put("/etc/cluster-manager.cfg", ("return { master_address = %q, hostname = 'w1' }"):format(MA))
  lan:trust(m, w)
  for i = 1, nodes do
    local s = opts.onManager and w or lan:node("s" .. i, SA[i])
    s.disk.put("/etc/cluster-storage.cfg", ("return { master = %q, capacity = 1000000 }"):format(MA))
    if s ~= w then lan:trust(m, s) end
    startStore(s)
    ss[i] = s
  end
  m.d, m.api = m.require("clusterd"), m.require("cluster.api")
  w.d = w.require("cluster-manager")
  assert(m.d.start()); assert(w.d.start())
  lan:run(12)
  return lan, m, w, ss
end

local function submit(lan, m, spec)
  return lan:call(m, function() return m.api.submit(spec) end, 600)
end
local function finish(lan, m, id, limit)
  local stop = lan.clock + (limit or 120)
  while lan.clock < stop do
    local j = m.api.getJob(id)
    if j.state ~= "pending" and j.state ~= "running" then break end
    lan:run(0.5)
  end
  return m.api.getJob(id)
end
local function why(j)
  local out = { tostring(j and j.state) }
  for _, a in ipairs(j and j.assignments_list or {}) do
    local e = a.result and a.result.errors
    out[#out + 1] = tostring(a.state) .. "/" .. tostring(a.reason or a.waiting or (e and select(2, next(e))))
  end
  return table.concat(out, " ")
end
local function keysOf(s, prefix)
  local out = {}
  for _, r in ipairs((s.store.list(prefix))) do out[#out + 1] = r.key end
  return out
end
-- A stored result, put together as `cluster result` does.
local function readBack(lan, m, id, a)
  local text, err = lan:call(m, function() return m.api.resultText(id, a.assignment_id) end, 60)
  if not text then return nil, err end
  return m.require("kernel.serialize").decode(text)
end

print("=== what a job keeps on Public storage ===")

print("\n-- tasks no packet carries --")
do
  local lan, m, _, ss = cluster(1)
  local tasks = {}
  for i = 1, 12 do tasks[i] = { code = "return #_input + " .. i, input = ("x"):rep(350) } end
  local j = finish(lan, m, (assert(submit(lan, m, { tasks = tasks }))))
  local a = j.assignments_list[1]
  test("a 4.6 KB task list runs with a node, as without one", j.state == "done", why(j))
  test("...from the node", a.tasks_ref ~= nil and a.tasks_inline == nil, a.tasks_ref)
  test("...every task of it", a.result and a.result.output_inline and a.result.output_inline[12] == 362)

  local big = ("say \"hi\"\n"):rep(2200)
  j = finish(lan, m, (assert(submit(lan, m, { tasks = {
    { code = "return #_input, 1", input = big }, { code = "return 'small'" } } }))))
  local got = {}
  for _, one in ipairs(j.assignments_list) do
    for _, v in pairs(one.result and one.result.output_inline or {}) do got[v] = true end
  end
  test("one task of 20 KB runs too", j.state == "done" and got[#big] and got.small, why(j))
  local _, err = submit(lan, m, { tasks = { { code = "return 1", input = ("x"):rep(40000) } } })
  test("one of 40 KB is refused with its size and the limit",
    tostring(err):find("task_too_large: task 1 is 40", 1, true) and tostring(err):find("32768", 1, true), err)
  lan:run(2)
  test("a finished job leaves nothing on the node", #keysOf(ss[1], "job-") == 0,
    table.concat(keysOf(ss[1], "job-"), " "))
end

print("\n-- a job's inputs --")
do
  local lan, m, _, ss = cluster(1)
  local rows = {}
  for i = 1, 900 do rows[i] = "row " .. i end
  local tasks = {}
  for i = 1, 90 do tasks[i] = { code = ("return _input[%d] .. '/' .. #inputs"):format(i * 10) } end
  local puts = 0
  lan.filter = function(from, _, data)
    if from == m and data:find('"st_put"', 1, true) then puts = puts + 1 end
  end
  local id = assert(submit(lan, m, { inputs = rows, tasks = tasks }))
  local parts = m.api.getJob(id).assignments_list[1].inputs_parts
  local j = finish(lan, m, id)
  test("a job with 12 KB of inputs runs", j.state == "done" and #j.assignments_list == 3, why(j))
  local ok = true
  for n, a in ipairs(j.assignments_list) do
    for i, v in pairs(a.result and a.result.output_inline or {}) do
      if v ~= ("row %d/900"):format(((n - 1) * 40 + i) * 10) then ok = v end
    end
  end
  test("...and every task gets all of them", ok == true, ok)
  test("...written once, not once an assignment", parts and parts > 1 and puts == parts,
    puts .. " puts for " .. tostring(parts) .. " parts")
  j = finish(lan, m, (assert(submit(lan, m, { inputs = ("x"):rep(9000), tasks = { { code = "return #_input" } } }))))
  test("inputs that are one long string arrive too", j.assignments_list[1].result
    and j.assignments_list[1].result.output_inline[1] == 9000, why(j))
  -- Sealing without a data card makes some characters longer than others.
  local id, serr = submit(lan, m, { inputs = (" "):rep(4000) .. ("8%"):rep(4000),
    tasks = { { code = "return #_input" }, { code = "return #'" .. ("%"):rep(5000) .. "'" } } })
  j = id and finish(lan, m, id)
  test("...and one that grows a lot when it is sealed", j and j.state == "done"
    and j.assignments_list[1].result.output_inline[1] == 12000
    and j.assignments_list[1].result.output_inline[2] == 5000, tostring(serr) .. " " .. why(j))
  j = finish(lan, m, (assert(submit(lan, m, { inputs = { 5 }, tasks = { { code = "return _input[1]" } } }))))
  test("small ones stay in the assignment, sealed", j.state == "done"
    and j.assignments_list[1].inputs_ref == nil and j.assignments_list[1].store_addr == nil)
  local _, err = submit(lan, m, { inputs_ref = "public://shared/x", tasks = {} })
  test("a job file cannot name the pointer itself", tostring(err):find("inputs_ref", 1, true) ~= nil, err)
  lan:run(2)
  test("nothing is left on the node", #keysOf(ss[1], "job-") == 0)
end

print("\n-- a job that waits longer than a lease --")
do
  local lan, m, w, ss = cluster(1)
  w.up = false
  local id = assert(submit(lan, m, { inputs = ("y"):rep(6000), tasks = { { code = "return #_input" } } }))
  lan:run(9 * HOUR, 5)
  test("its inputs are still there after nine hours", #keysOf(ss[1], "job-" .. id .. "/") > 0)
  w.up, w.queue = true, {}
  lan:run(20)
  local j = finish(lan, m, id, 300)
  test("...and it runs when a Manager is back", j.state == "done"
    and j.assignments_list[1].result.output_inline[1] == 6000, why(j))
end

print("\n-- results to storage --")
do
  local lan, m, w, ss = cluster(1)
  local code = "local t = {} for i = 1, 25 do t[i] = ('line %d \"x\"\\n'):format(i):rep(80) end return table.concat(t)"
  local id = assert(submit(lan, m, { result_sink = "public", tasks = {
    { code = code }, { code = code }, { code = code }, { code = "return { n = 7 }" }, { code = "error('no')" } } }))
  local j = finish(lan, m, id)
  local a = j.assignments_list[1]
  local r = a.result or {}
  test("a result over the 32 KB the Master takes is kept", a.state == "completed" and r.output_ref ~= nil, why(j))
  test("...with its size, its parts and where it is", (r.output_bytes or 0) > 60000
    and (r.output_parts or 0) > 30 and r.output_addrs and r.output_addrs[1] == SA[1], r.output_bytes)
  test("...not in the Master's own state", r.output_inline == nil)
  test("...and an error comes back beside it", type(r.errors) == "table" and tostring(r.errors[5]):find("no", 1, true) ~= nil)
  local out, err = readBack(lan, m, id, a)
  local want = {}
  for i = 1, 25 do want[i] = ('line %d "x"\n'):format(i):rep(80) end
  test("the Master reads it back whole", type(out) == "table" and out[1] == table.concat(want)
    and out[3] == out[1] and out[4].n == 7, err)
  -- A relay passes on four packets a second, the askings among them.
  lan.relay = 0.25
  local from = lan.clock
  out = readBack(lan, m, id, a)
  local took = lan.clock - from
  test("...as fast as a relay passes the parts on", out and took < r.output_parts * 0.4,
    r.output_parts .. " parts in " .. took .. " s")
  lan.relay = nil
  -- One of them lost, and there is nobody else to ask.
  local seen = 0
  lan.filter = function(from, _, data)
    if from == ss[1] and #data > 1500 then seen = seen + 1; return seen ~= 3 end
  end
  out, err = readBack(lan, m, id, a)
  test("...and whole when a part is lost on the way", seen > r.output_parts and type(out) == "table"
    and out[1] == table.concat(want), tostring(err) .. " " .. seen)
  lan.filter = nil
  lan:run(2)
  local left = keysOf(ss[1], "job-" .. id .. "/")
  test("when the job ends only the results stay", #left == r.output_parts
    and left[1]:find("/results/", 1, true) ~= nil, #left .. " " .. tostring(left[1]))
  lan:run(9 * HOUR, 5)
  test("...for as long as the job is on record", readBack(lan, m, id, a) ~= nil)

  -- The command, over the daemon's own endpoint.
  local lines = {}
  local function cli(...)
    lines = {}
    local src = assert(io.open(CLUSTER .. "master-skeleton/cluster.lua", "rb"))
    local text = src:read("*a"); src:close()
    local env = setmetatable({ print = function(s) lines[#lines + 1] = tostring(s) end,
      os = { exit = function(c) error({ exit = c }, 0) end, date = os.date },
      io = { stderr = { write = function(_, s) lines[#lines + 1] = s end } },
      require = function(n) return n == "serialization" and m.require("compat.serialization") or error("no " .. n) end,
      ipc = { call = function(_, ...) return m.api.endpoint({ tier = 2, user = "op" }, ...) end },
    }, { __index = _G })
    local args = table.pack(...)
    local fn = assert(load(text, "=cluster", "t", env))
    lan:call(m, function() pcall(fn, table.unpack(args, 1, args.n)) end, 120)
    return table.concat(lines, "\n")
  end
  local shown = cli("jobs", tostring(id))
  test("`cluster jobs` says how big it is and how to see it", shown:find("KB on Public storage", 1, true)
    and shown:find("cluster result " .. id .. " " .. a.assignment_id, 1, true), shown)
  shown = cli("result", tostring(id))
  test("`cluster result` prints it all", shown:find(table.concat(want), 1, true)
    and shown:find('{["n"]=7}', 1, true) ~= nil, shown:sub(-200))

  -- Forgotten with its job.
  local st = m.require("cluster.state")
  for i = 1, 101 do
    st._data.jobs[1000 + i] = { job_id = 1000 + i, state = "done", assignments = {}, finished_no = 1000 + i }
  end
  st.pruneJobs()
  lan:run(2)
  test("a job the Master forgets takes its results with it", st.getJob(id) == nil
    and #keysOf(ss[1], "job-" .. id .. "/") == 0, #keysOf(ss[1], "job-"))
end

print("\n-- who may write there --")
do
  local lan, m, w, ss = cluster(1)
  w.up = false                    -- so that the job is not over at once
  local id = assert(submit(lan, m, { result_sink = "public", tasks = { { code = "return 1" } } }))
  local store, crypto = ss[1].store, w.require("kernel.crypto")
  local pass = store.get("job-" .. id .. "/pass")
  test("the job has a pass on the node", type(pass) == "string" and #pass == 32)
  local C, ser = w.require("cluster.protocol"), w.require("kernel.serialize")
  local got = {}
  local stranger = lan:add({ addr = "eeee", queue = {}, turn = function(self)
    for _, sig in ipairs(self.queue) do got[#got + 1] = ser.decode(sig[6]) end
    self.queue = {}
  end })
  local function ask(request)
    request.magic, request.req_id = C.PUB_MAGIC, 5
    lan:transmit(stranger, SA[1], C.PORT.PUBLIC_READ, ser.encode(request))
    lan:run(1)
    return got[#got]
  end
  local function put(key, data, sig)
    ask({ op = "PUT", key = key, data = data, sig = sig })
    return store.get(key)
  end
  local function sign(p, key, data) return crypto.hmac(p, key .. "\0" .. data) end
  local k = "job-" .. id .. "/results/"
  test("without it nothing is written", put(k .. "a", "x") == nil and put(k .. "b", "x", "guess") == nil)
  test("...nor with another's", put(k .. "c", "x", sign("wrong", k .. "c", "x")) == nil)
  test("...nor other data under a real signature", put(k .. "d", "y", sign(pass, k .. "d", "x")) == nil)
  test("...nor outside results/, signed or not",
    put("job-" .. id .. "/tasks/z", "x", sign(pass, "job-" .. id .. "/tasks/z", "x")) == nil
    and put("shared/z", "x", sign(pass, "shared/z", "x")) == nil)
  test("...and is told so", tostring(got[#got].err):find("namespace_denied", 1, true) ~= nil, got[#got].err)
  test("...nor for another job", put("job-99/results/a", "x", sign(pass, "job-99/results/a", "x")) == nil)
  test("with it, a write lands", put(k .. "e", "x", sign(pass, k .. "e", "x")) == "x")

  -- The read plane is open to anyone: everything but the pass.
  test("anyone may read a result", ask({ op = "GET", key = k .. "e" }).data == "x")
  local answer = ask({ op = "GET", key = "job-" .. id .. "/pass" })
  test("...and nobody the pass", answer.data == nil and answer.err ~= nil)
  local _, err = lan:call(m, function() return m.require("cluster.store_client").get("job-" .. id .. "/pass", 1, { SA[1] }) end)
  test("...by the other way in either", tostring(err):find("no_such_key", 1, true) ~= nil, err)

  -- Only the Master may name a whole job.
  lan:trust(w, ss[1])
  local P = w.net.getProtocol()
  w.net.send(SA[1], P.makePacket(P.TYPE.STORE_RELEASE, { key = "job-" .. id .. "/", prefix = true }, { to = SA[1] }), 2101)
  lan:run(1)
  test("a Manager cannot delete a job's keys", store.get("job-" .. id .. "/pass") == pass)
  m.api.cancelJob(id)
  lan:run(2)
  test("a cancelled job leaves nothing", #keysOf(ss[1], "job-" .. id .. "/") == 0)
end

print("\n-- when packets are lost and nodes are away --")
do
  local lan, m, w, ss = cluster(2)
  local lost = 0
  lan.filter = function(from, _, data)
    if from == w and lost < 1 and data:find('"PUT"', 1, true) then lost = lost + 1; return false end
  end
  local spec = { result_sink = "public", tasks = { { code = "return ('z'):rep(9000)" } } }
  local j = finish(lan, m, (assert(submit(lan, m, spec))))
  local r = j.assignments_list[1].result or {}
  test("a lost part is sent again", lost == 1 and r.output_ref ~= nil and #r.output_addrs == 2, why(j))

  local id = assert(submit(lan, m, spec))
  ss[1].up = false
  j = finish(lan, m, id, 200)
  r = j.assignments_list[1].result or {}
  test("one member of a pool is enough for a result", r.output_ref ~= nil
    and #r.output_addrs == 1 and r.output_addrs[1] == SA[2], why(j))
  local out = readBack(lan, m, id, j.assignments_list[1])
  test("...and it reads back", type(out) == "table" and #out[1] == 9000)
  ss[1].up, ss[1].queue = true, {}
  id = assert(submit(lan, m, spec))
  j = finish(lan, m, id, 200)
  ss[1].up = false
  out = readBack(lan, m, id, j.assignments_list[1])
  test("a result on both is read from the one that answers", type(out) == "table" and #out[1] == 9000)

  -- Each member has its own secret, and what fits a packet depends on it.
  ss[1].up, ss[1].queue = true, {}
  local send, refused, first = m.net.send, 0, nil
  m.net.send = function(to, pkt, ...)
    local d = pkt.type == "st_put" and type(pkt.payload) == "table" and pkt.payload.data
    first = first or d and to
    if d and to ~= first and #d > 2000 then refused = refused + 1; return false, "Packet too large" end
    return send(to, pkt, ...)
  end
  j = finish(lan, m, (assert(submit(lan, m, { inputs = ("m"):rep(900),
    tasks = { { code = "return #'" .. ("t"):rep(3300) .. "'" } } }))), 200)
  m.net.send = send
  test("a task only one member's packet can carry whole reaches both", refused == 1 and j.state == "done"
    and j.assignments_list[1].tasks_parts == 2 and j.assignments_list[1].result.output_inline[1] == 3300,
    refused .. " " .. why(j))

  -- Both gone, after the job was planned with them.
  ss[1].up, ss[1].queue = true, {}
  id = assert(submit(lan, m, spec))
  ss[1].up, ss[2].up = false, false
  j = finish(lan, m, id, 300)
  r = j.assignments_list[1].result or {}
  test("no node takes it: the Master does, up to what it can hold", j.state == "done"
    and type(r.output_inline) == "table" and #r.output_inline[1] == 9000, why(j))
  -- Neither there when the next job is planned.
  id = assert(submit(lan, m, { inputs = ("i"):rep(3000), tasks = { { code = "return #_input" } } }))
  j = finish(lan, m, id, 200)
  test("a job that fits a packet does not need one", j.state == "done"
    and j.assignments_list[1].inputs_ref == nil, why(j))
  local no, err = submit(lan, m, { inputs = ("i"):rep(9000), tasks = { { code = "return #_input" } } })
  test("one that does not is refused, with what storage said", no == nil
    and tostring(err):find("storage_failed", 1, true) and tostring(err):find("timeout", 1, true), err)
end
do
  local lan, m, w, ss = cluster(1)
  local id = assert(submit(lan, m, { result_sink = "public", retry_policy = "once",
    tasks = { { code = "return ('z'):rep(20000)" }, { code = "return ('z'):rep(20000)" } } }))
  ss[1].up = false
  local j = finish(lan, m, id, 400)
  local a = j.assignments_list[1]
  test("40 KB and no node is a failure that says so", j.state == "failed"
    and tostring(a.result.errors[1]):find("Public storage did not take it", 1, true), why(j))
  test("...after another try", a.attempts == 2, a.attempts)
end

print("\n-- a node on the Manager's own machine --")
do
  local lan, m, w = cluster(1, { onManager = true })
  local j = finish(lan, m, (assert(submit(lan, m, { result_sink = "public", inputs = ("q"):rep(8000),
    tasks = { { code = "return _input .. _input" } } }))))
  local a = j.assignments_list[1]
  test("reads its inputs and keeps its result there", a.result and a.result.output_ref ~= nil, why(j))
  local out = a.result and a.result.output_ref and readBack(lan, m, j.job_id, a)
  test("...and the Master reads it back", type(out) == "table" and #out[1] == 16000)
end

print("\n-- a Manager from before this --")
do
  local lan, m = cluster(1)
  local st = m.require("cluster.state")
  local heard = st.updateManagerHeartbeat
  st.updateManagerHeartbeat = function(addr, snap) snap.reads_parts = nil; return heard(addr, snap) end
  st._data.managers[WA].reads_parts = false
  local id = assert(submit(lan, m, { inputs = ("x"):rep(9000), tasks = { { code = "return #_input" } } }))
  lan:run(10)
  local a = m.api.getJob(id).assignments_list[1]
  test("is not given work it would run without its input", a.state == "pending" and a.attempts == 0, a.state)
  test("...and the job says what it waits for", tostring(a.waiting):find("update cluster-manager", 1, true) ~= nil, a.waiting)
  local j = finish(lan, m, (assert(submit(lan, m, { tasks = { { code = "return 1" } } }))))
  test("...but still gets the rest", j.state == "done", why(j))
end
do
  -- The Managers were updated first. The Master of before this wrote their
  -- records, and a Manager that is still running does not register again
  -- when the Master comes back as the new one.
  local lan, m = cluster(1)
  m.require("cluster.state")._data.managers[WA].reads_parts = nil
  local j = finish(lan, m, (assert(submit(lan, m, { inputs = ("x"):rep(9000), tasks = { { code = "return #_input" } } }))))
  test("one updated before its Master gets such work as well", j.state == "done", why(j))
end

print("\n-- the node's own packages --")
do
  -- cluster-storage speaks through the cluster.protocol that cluster-manager
  -- brings. Beside an older one it takes no result and says nothing: the
  -- request is no request to that protocol.
  local _, m = cluster(0)
  local pkg = m.require("kernel.pkg")
  local storage = dofile(CLUSTER .. "storage-skeleton/package.lua")
  local manager = dofile(CLUSTER .. "manager-skeleton/package.lua")
  local wants
  for _, r in ipairs(storage.requires) do wants = wants or r:match("^cluster%-manager%s+(.+)$") end
  test("it asks for the cluster-manager it was made with", wants ~= nil
    and pkg.satisfiesConstraint(manager.version, wants), table.concat(storage.requires, ", "))
  test("...and not for one that takes no results", wants ~= nil
    and not pkg.satisfiesConstraint("1.4.1", wants), wants)
end

print("\n-- a small result --")
do
  local lan, m = cluster(1)
  local j = finish(lan, m, (assert(submit(lan, m, { result_sink = "public",
    tasks = { { code = "return 42" } } }))))
  local r = j.assignments_list[1].result or {}
  test("comes back in the answer itself, and needs no Storage Node to be read",
    r.output_ref == nil and type(r.output_inline) == "table" and r.output_inline[1] == 42, r.output_ref)
end

print("\n-- no Storage Node at all --")
do
  local lan, m = cluster(0)
  local j = finish(lan, m, (assert(submit(lan, m, { result_sink = "public", inputs = ("i"):rep(1500),
    tasks = { { code = "return #_input", input = nil }, { code = "return 1 --" .. ("x"):rep(2000) },
              { code = "return 2 --" .. ("x"):rep(2000) } } }))))
  test("results come back the old way", j.state == "done"
    and j.assignments_list[1].result.output_inline[1] == 1500, why(j))
  test("the inputs count against what a slice may hold", #j.assignments_list == 2, #j.assignments_list)
  local _, err = submit(lan, m, { inputs = ("i"):rep(3000), tasks = { { code = "return 1 --" .. ("x"):rep(2000) } } })
  test("a task that does not fit beside them is refused at submit",
    tostring(err):find("beside this job's inputs", 1, true) ~= nil, err)
end

print(string.format("\nResults: %d passed, %d failed", passed, failed))
if failed > 0 then print("*** TESTS FAILED ***"); os.exit(1) end
print("All tests passed.")
