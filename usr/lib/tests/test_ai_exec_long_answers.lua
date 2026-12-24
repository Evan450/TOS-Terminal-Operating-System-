-- ╔══════════════════════════════════════════════════════════════════╗
-- ║  Regression Test: the operator agent survives a long answer       ║
-- ║                                                                    ║
-- ║  What the agent asked to see goes back to it with the next turn,   ║
-- ║  in one packet. A `jobs` listing of 40 jobs did not fit, the turn  ║
-- ║  failed, and the listing was put back for the turn after, which    ║
-- ║  failed the same way: the agent was gone until its service was     ║
-- ║  restarted (2026-12-23).                                           ║
-- ║                                                                    ║
-- ║  The real clusterd, cluster.api, ai-exec and kernel.net, over the  ║
-- ║  sealed wire of fixture_lan.lua (no data card). The uplink's model ║
-- ║  is a function here; test_ai_uplink.lua drives the real uplink.    ║
-- ╚══════════════════════════════════════════════════════════════════╝
-- Run: lua usr/lib/tests/test_ai_exec_long_answers.lua   (from TOS-Dev)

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
  local f = io.open(CLUSTER .. "ai-exec/usr/lib/ai/exec.lua", "rb")
  if not f then
    print("  SKIP: TOS-Extras is not beside TOS-Dev")
    print("Results: 0 passed, 0 failed"); print("All tests passed."); return
  end
  f:close()
end

local LAN = dofile("usr/lib/tests/fixture_lan.lua")
local PATHS = { CLUSTER .. "master-skeleton/%s.lua", CLUSTER .. "master-skeleton/lib/%s.lua",
  CLUSTER .. "ai-exec/usr/lib/%s.lua" }
local MA, UA = "aaaa0000-0000-0000-0000-00000000000a", "cccc0000-0000-0000-0000-00000000000c"
local ROOT = { user = "root", tier = 3 }

--- A Master with `njobs` finished jobs and `nmanagers` Managers, and an
--- uplink whose model answers a turn with `model(payload)`, an intent.
local function agent(njobs, nmanagers, templates)
  local lan = LAN.new({ paths = PATHS })
  local m, u = lan:node("master", MA), lan:node("uplink", UA)
  lan:trust(m, u)
  m.disk.put("/etc/ai-exec.cfg", ("{ enabled = true, uplink = %q }"):format(UA))
  for i = 1, templates or 0 do
    m.disk.put(("/usr/share/ai-templates/template-%03d.lua"):format(i),
      ("return { description = 'what template %d is for', params = {}, build = function() return {} end }"):format(i))
  end
  assert(m.require("clusterd").start())
  local state, api = m.require("cluster.state"), m.require("cluster.api")
  for i = 1, nmanagers do
    local addr = ("eeee%04d-0000-0000-0000-000000000000"):format(i)
    state.registerManager(addr, { hostname = "mgr-" .. i, worker_count = 4 })
    state.updateManagerHeartbeat(addr, { state = "active", workers_active = 4, workers_busy = 1,
      queue_depth = 2, errors_last_min = 0 })
  end
  for _ = 1, njobs do assert(api.submit({ tasks = {} })) end
  lan:run(2)
  local ex = m.require("ai.exec")
  assert(ex.start())
  local a = { seen = {} }
  local P = u.net.getProtocol()
  u.net.on(P.TYPE.AI_REQ, function(pkt)
    local p = pkt.payload
    a.seen[#a.seen + 1] = p
    u.net.send(MA, P.makePacket(P.TYPE.AI_RES, { op = "reply", turn_id = p.turn_id, nonce = p.nonce,
      reply = "ok", intent = a.model(p) }, { to = MA }))
  end)
  function a.say(verb, args)
    a.model = function() return { verb = verb or "none", args = args or {} } end
    local r, err = lan:call(m, function() return ex.say(ROOT, "how are the jobs?") end)
    return r and (r.err or r.outcome) or err, r, a.seen[#a.seen]
  end
  a.api = api
  return a
end

print("=== the operator agent and a long answer ===")

for _, n in ipairs({ 5, 40, 100 }) do
  print(("\n-- %d jobs in the Master's list --"):format(n))
  local a = agent(n, 1)
  local total = #a.api.listJobs()
  test("the agent asks for them", a.say("jobs") == "ok")
  local got, _, seen = a.say()
  test("the next turn reaches it", got == "none", got)
  local r = seen and seen.results and seen.results[1]
  local d = r and r.data
  if n == 5 then
    test("...with every one of them", type(d) == "table" and #d == total, d and #d)
  else
    test("...with the newest, and how many there are", type(d) == "table" and d.total == total
      and type(d.newest) == "table" and #d.newest >= 10
      and d.newest[#d.newest].job_id == a.api.listJobs()[total].job_id, d and d.total)
  end
  got = a.say()
  test("...and so does the one after", got == "none", got)
end

print("\n-- a cluster of 60 Managers --")
do
  local a = agent(40, 60)
  test("the agent asks for them", a.say("managers") == "ok")
  local got, _, seen = a.say()
  test("the next turn reaches it", got == "none", got)
  test("...and it knows how many there are", seen and seen.digest and seen.digest.managers_total == 60,
    seen and seen.digest and seen.digest.managers_total)
  got, _, seen = a.say("log", { n = 20 })
  got, _, seen = a.say("jobs")
  test("whatever it asks for next, the turns go on", got == "ok", got)
  got, _, seen = a.say()
  test("...and on", got == "none", got)
  local r = seen and seen.results[1]
  test("an answer that did not fit says so", r and (r.data ~= nil
    or tostring(r.err):find("too long", 1, true) ~= nil), r and r.err)
end

print("\n-- more templates than a packet holds --")
do
  local a = agent(3, 1, 80)
  local got, r, seen = a.say()
  test("a turn still reaches the agent", got == "none", got)
  test("...which is told that something is missing", seen and seen.digest.left_out ~= nil)
  test("...and so is the operator", (function()
    for _, l in ipairs(r and r.lines or {}) do if l.text:find("left out", 1, true) then return true end end
  end)())
end

print()
print(string.format("Results: %d passed, %d failed", passed, failed))
if failed > 0 then print("*** TESTS FAILED ***"); os.exit(1)
else print("All tests passed.") end
