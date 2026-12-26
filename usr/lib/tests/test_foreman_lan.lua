-- ╔══════════════════════════════════════════════════════════════════╗
-- ║  Test: the Foreman on a cluster of real daemons                   ║
-- ║                                                                    ║
-- ║  cluster/foreman's own tests play the Managers. Here its orders    ║
-- ║  and its learning go through the real clusterd, over the modelled  ║
-- ║  network, to a real cluster-manager and to openos/cluster-worker,  ║
-- ║  whose environments for a task are not the same.                   ║
-- ╚══════════════════════════════════════════════════════════════════╝
-- Run: lua usr/lib/tests/test_foreman_lan.lua   (from TOS-Dev)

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
local function read(path)
  local f = io.open(path, "rb")
  if not f then return nil end
  local s = f:read("a"); f:close()
  return (s:gsub("\r\n", "\n"))
end
if not read(CLUSTER .. "foreman/package.lua") then
  print("  SKIP: TOS-Extras is not beside TOS-Dev")
  print("Results: 0 passed, 0 failed"); print("All tests passed."); return
end

local LAN = dofile("usr/lib/tests/fixture_lan.lua")
local MA = "aaaa0000-0000-0000-0000-00000000000a"
local WA = "bbbb0000-0000-0000-0000-00000000000b"
local OA = "dddd0000-0000-0000-0000-00000000000d"
local SECRET = "worker-shared-secret-0123456789"

local lan = LAN.new({ paths = { CLUSTER .. "master-skeleton/%s.lua", CLUSTER .. "master-skeleton/lib/%s.lua",
  CLUSTER .. "manager-skeleton/usr/lib/%s.lua", CLUSTER .. "foreman/usr/lib/%s.lua" } })
local m, w = lan:node("master", MA), lan:node("w1", WA)
w.disk.put("/etc/cluster-manager.cfg", ([[return { master_address = %q, hostname = "w1",
  worker_bridge_enabled = true, worker_bridge_secret = %q }]]):format(MA, SECRET))
lan:trust(m, w)
m.d, m.api, w.d = m.require("clusterd"), m.require("cluster.api"), w.require("cluster-manager")
assert(m.d.start()); assert(w.d.start())
lan:openos("ow1", OA, CLUSTER .. "openos/cluster-worker.lua",
  ("return { domain_id = 0, hostname = 'ow1', shared_secret = %q }"):format(SECRET))
lan:run(15)
assert(#w.d.workers() == 1, "the worker did not register")

m.disk.put("/usr/share/foreman-orders/count-primes.lua", read(CLUSTER .. "foreman/usr/share/foreman-orders/count-primes.lua"))
m.disk.put("/var/foreman/orders/where.lua", [==[return { worker = true, parts = 6,
  task = [[ return _input.part * 7 ]] }]==])
local core = m.require("foreman.core")
local proc = m.require("kernel.process")
-- The fixture has no scheduler and no seats of its own.
local function start()
  assert(core.start({
    proc = { yieldCooperative = proc.yieldCooperative },
    users = { getUser = function() return { tier = 3 } end, getSession = function() return {} end },
    seat = function() return "login-1", "screen 1" end,
    pause = function(s)
      local till = lan.clock + s
      while lan.clock < till do coroutine.yield() end
      return true
    end,
    spawn = function(_, fn) return lan:spawn(m, fn) end,
    time = function() return lan.clock * 72 + 0.4 end, hostTime = function() return 1798200000 + math.floor(lan.clock) end,
    tz = function() return 0 end,
  }))
end
start()
local function call(fn, ...)
  local args = table.pack(...)
  return lan:call(m, function()
    local made, value, no = core.endpoint({ user = "root", tier = 3 }, fn, table.unpack(args, 1, args.n))
    if not made then return nil, value end
    return value, no
  end, 900)
end

print("=== the Foreman on a real cluster ===")

assert(call("enroll", { name = "root", role = "manage", code = "apples-and" }))
assert(call("signOn", "root", "apples-and"))
print("\n-- an order on the Manager --")
do
  local j, no = call("start", "count-primes", { n = "3000", parts = "5" })
  test("it starts, on manager 1", j and j.where == "1", no or j and j.where)
  lan:run(20)
  local r = call("job", j.id)
  local sum = 0
  for _, v in ipairs(r.results) do sum = sum + tonumber(v) end
  test("its tasks count the 430 primes to 3000", r.state == "done" and sum == 430, r.state .. " " .. sum)
  test("...and it is a line to learn from", (m.fs.readFile("/var/foreman/history") or ""):match("^1 count%-primes~%x+ 1 5 3000 0 ") ~= nil,
    m.fs.readFile("/var/foreman/history"))
end
do
  local j = call("start", "where", {})
  lan:run(20)
  local r = call("job", j.id)
  test("an order for OpenOS workers comes back too", r.state == "done" and r.results[6] == "42", r.state .. " " .. tostring(r.results[6]))
end

print("\n-- learning there --")
do
  -- A truth: 20 times as long for 20 times the size, half as long on manager 2.
  math.randomseed(11)
  local t = {}
  for i = 1, 240 do
    local size, mgr = math.random(1000, 50000), math.random(1, 2)
    t[i] = ("%d work~ab12 %d 4 %d 0 %d %.2f %d %d\n"):format(i, mgr, size, i % 24,
      size / 1000 * (mgr == 2 and 0.5 or 1) * math.exp((math.random() - 0.5) * 0.3), (mgr == 1 and i % 5 == 0) and 0 or 1, i - 1)
  end
  core.stop()
  m.fs.writeFile("/var/foreman/history", table.concat(t))
  start()
  local from = lan.clock
  local r, no = call("train", {})
  test("it learns on the Manager and its worker", r and r.dur.used == "new" and #r.where.managers == 1
    and (r.where.redone or 0) == 0, no or r and ("%s, %d redone"):format(r.dur.used, r.where.redone or 0))
  print(("  %d steps of %d parts in %.0f s; off by %.3f, the median by %.3f"):format(r.where.steps, r.where.shards,
    lan.clock - from, r.dur.off or 0, r.dur.rule))
  local ser = m.require("kernel.serialize")
  local far = ser.decode(m.fs.readFile("/var/foreman/model.dat"))
  assert(call("train", { here = true }))
  local here = ser.decode(m.fs.readFile("/var/foreman/model.dat"))
  local same = #far.dur.w == #here.dur.w and #far.dur.w > 7
  for i, v in ipairs(far.dur.w) do same = same and v == here.dur.w[i] end
  test("the weights are those of training on the Master, to the last digit", same)
  test("one job a step, and none is left in the Master's list", #m.api.listJobs() == 2, #m.api.listJobs())
end
do
  -- The Manager goes off in the middle: what does not come back is done here.
  local p = lan:spawn(m, function()
    local _, r = core.endpoint({ user = "root", tier = 3 }, "train", {})
    return r
  end)
  lan:run(1.5)
  w.up = false
  lan:join({ p }, 1200)
  test("a Manager that goes off in the middle costs time, not the result", p.done and p.ok and p.res[2]
    and p.res[2].dur.used == "new", p.ok and "no answer" or p.res and p.res[2])
end

print()
print(("Results: %d passed, %d failed"):format(passed, failed))
if failed > 0 then print("SOME TESTS FAILED."); os.exit(1) end
print("All tests passed.")
