-- SPDX-License-Identifier: GPL-3.0-or-later
-- Copyright (C) 2026 Discover! Interactive
-- ╔══════════════════════════════════════════════════════════════╗
-- ║  Test: the Master's ai-exec and the uplink's aid, together     ║
-- ║                                                                ║
-- ║  Both REAL modules, each on its own modelled kernel net, every  ║
-- ║  packet put through the real serializer between them, on top   ║
-- ║  of the real cluster api/state/jobs. What one sends is what     ║
-- ║  the other decodes -- the seam every thin-tested add-on broke   ║
-- ║  at.                                                           ║
-- ║                                                                ║
-- ║  The model proxy: by default an in-Lua stand-in answering as   ║
-- ║  ai_proxy.py's rules backend does. With AI_PROXY_URL set, the  ║
-- ║  REAL proxy over HTTP (curl), which is how                     ║
-- ║  ai-proxy/test_ai_proxy.py runs this file: then aid's request   ║
-- ║  and the proxy's answer cross a real wire too.                  ║
-- ╚══════════════════════════════════════════════════════════════╝
-- Run: lua cluster/ai-uplink/test_ai_uplink.lua   (from the TOS-Extras root)

local passed, failed = 0, 0
local function test(name, cond, detail)
  if cond then passed = passed + 1; print("  PASS: " .. name)
  else
    failed = failed + 1
    print("  FAIL: " .. name .. (detail ~= nil and ("  (" .. tostring(detail) .. ")") or ""))
  end
end

local DEV = "../TOS-Dev/"
do
  local f = io.open(DEV .. "tos/kernel/serialize.lua", "rb")
  if f then f:close() else DEV = "../" end
end
package.path = DEV .. "tos/?.lua;" .. DEV .. "tos/?/init.lua;" .. package.path
  .. ";cluster/ai-exec/usr/lib/?.lua;TOS-Extras/cluster/ai-exec/usr/lib/?.lua"      -- ai.guard

local clock = 500
local files = {}
local memfs = {
  exists = function(p) return files[p] ~= nil end,
  readFile = function(p) return files[p] end,
  writeFile = function(p, d) files[p] = d; return true end,
  remove = function(p) files[p] = nil; return true end,
  makeDirectory = function() return true end,
  list = function() return {} end,
}
package.loaded["filesystem"] = memfs
package.loaded["kernel.fs"]  = memfs
package.loaded["computer"] = { uptime = function() return clock end }
package.loaded["event"] = { on = function() end, interval = function() end,
  timer = function() end, cancelTimer = function() end, pull = function() end }
package.loaded["kernel.event"] = package.loaded["event"]
local warnings = {}
local log = { info = function() end, error = function() end,
  warn = function(tag, m) warnings[#warnings + 1] = tag .. ": " .. m end }
package.loaded["kernel.log"] = log
package.loaded["log"] = log
package.loaded["cluster.net"] = { sendCancel = function() end, sendDrain = function() return true end }

local serialize = require("kernel.serialize")
local protocol  = dofile(DEV .. "tos/kernel/net/protocol.lua")

local function loadRel(rel)
  for _, b in ipairs({ "cluster/", "TOS-Extras/cluster/" }) do
    local chunk = loadfile(b .. rel)
    if chunk then return chunk() end
  end
  error("cannot load " .. rel)
end

local state     = loadRel("master-skeleton/lib/cluster/state.lua")
local scheduler = loadRel("master-skeleton/lib/cluster/scheduler.lua")
local jobs      = loadRel("master-skeleton/lib/cluster/jobs.lua")
local api       = loadRel("master-skeleton/lib/cluster/api.lua")
package.loaded["cluster.state"] = state
jobs.setStore(nil, serialize)
api.bind(state, scheduler, jobs, { getConfig = function() return { host_thread_budget = 4 } end })
state.registerManager("mgr-a", { hostname = "alpha", worker_count = 4 })
state.updateManagerHeartbeat("mgr-a", { state = "active", workers_active = 4, workers_busy = 0, queue_depth = 0 })
state.registerManager("mgr-b", { hostname = "beta", worker_count = 2 })
state.updateManagerHeartbeat("mgr-b", { state = "active", workers_active = 2, workers_busy = 0, queue_depth = 0 })

local MASTER = "aaaaaaaa-0000-4000-8000-00000000000a"
local UPLINK = "bbbbbbbb-0000-4000-8000-00000000000b"
local MANAGER = "cccccccc-0000-4000-8000-00000000000c"
local GUARD = "dddddddd-0000-4000-8000-00000000000d"

-- ── The radio ─────────────────────────────────────────────────────
-- Each side's net delivers to the other side's handler, with the packet
-- serialized and decoded on the way as the wire would. `from` is the real
-- sender, as OpenComputers sets it.
local handlers = { [MASTER] = {}, [UPLINK] = {}, [GUARD] = {} }
local onAir = 0
local function deliver(from, to, pkt)
  local wire = serialize.encode(pkt)
  onAir = onAir + 1
  local got = serialize.decode(wire)
  local h = handlers[to] and handlers[to][got.type]
  if h then h(got, from) end
  return true
end
local aid -- set below; the Master's wait drives the uplink's timer
local function makeNet(me)
  return {
    send = function(to, pkt) return deliver(me, to, pkt) end,
    on = function(t, cb) handlers[me][t] = cb; return t end,
    off = function(t) handlers[me][t] = nil end,
    getProtocol = function() return protocol end,
    verifyPeer = function(addr) return addr == MASTER or addr == UPLINK or addr == MANAGER or addr == GUARD end,
    waitFor = function(pred, timeout)
      local deadline = clock + timeout
      while not pred() do
        if clock >= deadline then return false end
        clock = clock + 1
        aid._step()
      end
      return true
    end,
  }
end

-- ── The proxy ─────────────────────────────────────────────────────
local PROXY_URL = os.getenv("AI_PROXY_URL")
local httpLog = {}

local function realHttp(url, opts)
  local tmp = os.tmpname()
  local cmd
  local headers = ""
  for k, v in pairs(opts.headers or {}) do headers = headers .. ' -H "' .. k .. ": " .. v .. '"' end
  if opts.body then
    local f = assert(io.open(tmp, "wb")); f:write(opts.body); f:close()
    cmd = 'curl -s -f -X POST' .. headers .. ' --data-binary "@' .. tmp .. '" "' .. url .. '"'
  else
    cmd = 'curl -s -f' .. headers .. ' "' .. url .. '"'
  end
  local p = io.popen(cmd)
  local out = p:read("a")
  local ok = p:close()
  os.remove(tmp)
  if not ok then return nil, "curl failed for " .. url end
  return out
end

-- An in-Lua stand-in for ai_proxy.py's rules backend, for runs with no Python.
local fakeJobs, fakeSeq = {}, 0
local function fakeHttp(url, opts)
  if url:match("/health$") then return 'return { ok = true, backend = "rules", model = "lua-stand-in" }' end
  if url:match("/turn$") then
    local text = opts.body:match('"text":"(.-)"') or ""
    fakeSeq = fakeSeq + 1
    local id = string.format("%016x", fakeSeq)
    local intent = "nil"
    local verb, n = text:lower():match("(%a+) (%d+)")
    local level = text:match("^setpoint ([%d%.]+)")
    if level then
      intent = string.format('{ verb = "setpoint", args = { level = %s }, rationale = "asked" }', level)
    elseif text == "scram" then
      intent = '{ verb = "scram", args = {}, rationale = "asked" }'
    elseif verb == "drain" or verb == "undrain" or verb == "forget" then
      intent = string.format('{ verb = "%s", args = { domain_id = %s }, rationale = "asked" }', verb, n)
    elseif text:find("^!intent ") then
      intent = '{ verb = "lua", args = { code = "x" } }'
    end
    fakeJobs[id] = string.format('return { state = "done", reply = "stand-in: %s", intent = %s }',
      text:gsub('[^%w ]', ""), intent)
    return string.format('return { job = "%s" }', id)
  end
  local id = url:match("/turn/(%x+)$")
  if id and fakeJobs[id] then return fakeJobs[id] end
  return nil, "HTTP 404"
end

local internet = {
  available = function() return true end,
  get = function(url, opts)
    httpLog[#httpLog + 1] = { url = url, method = opts.method, headers = opts.headers, body = opts.body }
    if PROXY_URL then return realHttp(url, opts) end
    return fakeHttp(url, opts)
  end,
}

-- ── Both ends ─────────────────────────────────────────────────────
local masterFs = { exists = memfs.exists, readFile = memfs.readFile, list = function() return {} end }
files["/etc/ai-exec.cfg"] = serialize.encode({ uplink = UPLINK })
files["/etc/ai-uplink.cfg"] = serialize.encode({ master = MASTER,
  endpoint = PROXY_URL or "http://proxy.test:8787", token = os.getenv("AI_PROXY_TOKEN") })

local exec = loadRel("ai-exec/usr/lib/ai/exec.lua")
aid = loadRel("ai-uplink/usr/lib/aid.lua")

local okE, eErr = exec.start({ net = makeNet(MASTER), api = api, state = state, fs = masterFs,
  serialize = serialize, log = log, ipc = { register = function() end } })
local okA, aErr = aid.start({ net = makeNet(UPLINK), internet = internet, fs = memfs,
  serialize = serialize, log = log, event = {}, ipc = { register = function() end } })
test("ai-exec starts", okE, eErr)
test("aid starts", okA, aErr)

local ADMIN = { user = "alice", tier = 2 }
local ROOT = { user = "root", tier = 3 }
local function say(text) return select(2, exec.endpoint(ADMIN, "say", text)) end

print("=== a turn end to end" .. (PROXY_URL and " (the REAL proxy at " .. PROXY_URL .. ")" or "") .. " ===")
local r = say("how is the cluster?")
test("the turn comes back with the model's reply", r and r.lines and #r.lines >= 2
  and r.lines[#r.lines].who == "ai", r and r.err)
test("...and nothing was proposed", r and r.outcome == "none", r and r.outcome)
test("aid posted the turn as JSON", httpLog[1] and httpLog[1].method == "POST"
  and httpLog[1].url:match("/turn$") and httpLog[1].headers["Content-Type"] == "application/json")
test("...the operator's words in it", httpLog[1] and httpLog[1].body:find('"text":"how is the cluster?"', 1, true))
test("...and the digest, by domain id", httpLog[1] and httpLog[1].body:find('"domain_id":1', 1, true))
test("...with no hostname", httpLog[1] and not httpLog[1].body:find("alpha", 1, true)
  and not httpLog[1].body:find("beta", 1, true))
test("aid polled for the answer", httpLog[2] and httpLog[2].method == "GET" and httpLog[2].url:match("/turn/%x+$"))

print()
print("=== a proposal crosses both machines and runs ===")
r = say("drain 2")
test("drain 2 ran on the Master", r and r.outcome == "ok" and state.getManager("mgr-b").state == "draining",
  r and (r.err or r.outcome))
local ev = state.recentEvents(1)[1]
test("...audited as the agent's", ev and ev.kind == "ai_intent" and ev.detail.actor == "ai"
  and ev.detail.domain_id == 2)
r = say("undrain 2")
test("undrain 2 ran", r and r.outcome == "ok" and state.getManager("mgr-b").state == "active")

print()
print("=== a gated proposal crosses, and waits for a person ===")
state.setManagerState("mgr-b", "offline")
r = say("forget 2")
test("forget waits for confirmation", r and r.outcome == "needs_confirm" and r.token, r and r.outcome)
local cok, cres = select(2, exec.endpoint(ROOT, "confirm", r and r.token))
test("confirmed, it runs", cok == true and cres.outcome == "ok" and state.getManager("mgr-b") == nil,
  cres and cres.err)

print()
print("=== what the model may not do, from end to end ===")
r = say('!intent {"verb": "lua", "args": {"code": "os.exit()"}}')
test("a proposal to run lua is refused at the Master", r and r.outcome == "refused", r and r.outcome)

print()
print("=== a rod level, through both machines and out to a guard ===")
r = say("setpoint 0.35")
test("with no guard configured the Master refuses it", r and r.outcome == "refused"
  and r.lines[#r.lines].text:find("no_guard", 1, true) ~= nil, r and r.outcome)
-- The guard is a stand-in here: rbmk/test_reactor_guard.lua and
-- ai-exec/test_ai_exec_guard.lua drive the real one.
local asked = {}
handlers[GUARD][protocol.TYPE.AI_REQ] = function(pkt, from)
  local p = pkt.payload
  asked[#asked + 1] = p
  local a = { op = "guard", asked = p.op, nonce = p.nonce, ok = true }
  if p.op == "setpoint" then a.id, a.requested, a.applied, a.reverts_in, a.hold_in = "a-1", p.level, p.level, 30, 1800 end
  if p.op == "scram" then a.how = "pressAZ5: ok" end
  if p.op == "guard_status" then
    a.status = { controller = true, scram = "none", level = "ok", enabled = true, rods_now = 0.35, level_max = 0.8 }
  end
  deliver(GUARD, from, protocol.makePacket(protocol.TYPE.AI_RES, a, { to = from }))
end
exec.stop()
files["/etc/ai-exec.cfg"] = serialize.encode({ uplink = UPLINK, guard = GUARD })
local tickFn
assert(exec.start({ net = makeNet(MASTER), api = api, state = state, fs = masterFs, serialize = serialize, log = log,
  ipc = { register = function() end }, event = { interval = function(_, fn) tickFn = fn; return 1 end, cancelTimer = function() end } }))
r = say("setpoint 0.35")
local req = asked[#asked] or {}
test("a level crosses with its fraction and reaches the guard", r and r.outcome == "ok" and req.op == "setpoint"
  and math.abs((req.level or 0) - 0.35) < 1e-9, r and (r.err or r.outcome))
test("...with who asked, and nothing else the model said", req.by == "alice" and req.rationale == nil)
tickFn()
r = say("how is the cluster?")
test("the reactor is in the digest the proxy gets", httpLog[#httpLog - 1].body:find('"guard":{', 1, true) ~= nil
  and httpLog[#httpLog - 1].body:find('"level":0.35', 1, true) ~= nil, httpLog[#httpLog - 1].body)
r = say("scram")
test("scram waits for a person", r and r.outcome == "needs_confirm", r and r.outcome)
cok, cres = select(2, exec.endpoint(ROOT, "confirm", r and r.token))
test("...and then goes to the guard", cok and cres.outcome == "ok" and asked[#asked].op == "scram", cres and cres.err)

print()
print("=== who may speak ===")
-- A Manager on the network, TRUSTED and holding a secret, sends a turn to
-- the uplink as if it were the Master.
local before = #httpLog
deliver(MANAGER, UPLINK, protocol.makePacket(protocol.TYPE.AI_REQ,
  { op = "turn", turn_id = 99, nonce = "x", text = "drain 1" }, { to = UPLINK }))
test("aid ignores a turn from anyone but its Master", #httpLog == before)
test("...and says so in its log", warnings[#warnings]:find("not the configured Master", 1, true) ~= nil)

print()
print("=== status, both ends ===")
local okP, ping = exec.endpoint(ADMIN, "ping")
test("ai status reaches the uplink and the proxy", okP and ping and ping.proxy_ok == true,
  ping and ping.err)
test("...and names the backend", ping and ping.backend == "rules", ping and ping.backend)
local st = aid.status()
test("aid counts the turns it answered", st.turns >= 5, st.turns)

print()
print("=== the uplink's own limits ===")
-- The proxy's answer is cut down to a verb and scalars before it is sent.
local shaped = aid._shapeIntent({ verb = "submit", rationale = string.rep("r", 900),
  args = { template = "t", params = { n = 3, deep = { 1, 2 } }, code = function() end } })
test("a nested table inside params does not cross", shaped.args.params.deep == nil)
test("a rationale is capped", #shaped.rationale == 300)
test("a function does not cross", shaped.args.code == nil)
test("a verb that is not a string is nothing", aid._shapeIntent({ verb = { 1 } }) == nil)
shaped = aid._shapeIntent({ verb = "setpoint", args = { level = 0 / 0, up = math.huge, down = -math.huge, ok = 0.35,
  params = { bad = 0 / 0 } } })
test("NaN and infinity do not cross", shaped.args.level == nil and shaped.args.up == nil and shaped.args.down == nil
  and shaped.args.params.bad == nil)
test("...and a fraction does", shaped.args.ok == 0.35)
test("JSON escapes control characters and quotes",
  aid.json({ t = 'a"b\n\1' }) == '{"t":"a\\"b\\n\\u0001"}', aid.json({ t = 'a"b\n\1' }))
test("JSON writes a list as an array", aid.json({ 1, 2, 3 }) == "[1,2,3]")

exec.stop(); aid.stop()
print()
print(string.format("Results: %d passed, %d failed", passed, failed))
if failed > 0 then print("*** TESTS FAILED ***"); os.exit(1) end
print("All tests passed.")
