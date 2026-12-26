-- ╔══════════════════════════════════════════════════════════════╗
-- ║  Regression Test: two requests at once ask for one proof       ║
-- ║                                                                ║
-- ║  net.verifyPeer sends a challenge and waits. A second packet   ║
-- ║  from the same peer, handled during that wait, sent a second   ║
-- ║  one, and a peer answers one challenge a second: the second    ║
-- ║  request was dropped as unproven, and both handlers sat there  ║
-- ║  for the whole 5 seconds. Seen on two booted machines, a       ║
-- ║  cluster Master and a reactor's guard, once the minute's       ║
-- ║  cache had run out.                                            ║
-- ║                                                                ║
-- ║  Two REAL kernel.net instances over fake modems.               ║
-- ╚══════════════════════════════════════════════════════════════╝
-- Run: lua usr/lib/tests/test_verify_peer_shared.lua   (from TOS-Dev)

local passed, failed = 0, 0
local function test(name, cond, detail)
  if cond then passed = passed + 1; print("  PASS: " .. name)
  else
    failed = failed + 1
    print("  FAIL: " .. name .. (detail ~= nil and ("  (" .. tostring(detail) .. ")") or ""))
  end
end

package.path = "tos/?.lua;tos/?/init.lua;" .. package.path
local clock = 100
package.loaded["computer"] = { uptime = function() return clock end,
  freeMemory = function() return 1e6 end, totalMemory = function() return 2e6 end }
_G._TOS = _G._TOS or { version = "test" }

local A = "aaaa0000-0000-0000-0000-00000000000a"
local B = "bbbb0000-0000-0000-0000-00000000000b"
local quiet = function() end
local PROTOCOL = require("kernel.net.protocol")

-- One real kernel.net. `node.pull` is its event.pull: hand it one packet if
-- there is one, or let the time pass.
local function makeNode(myAddr)
  local node = { addr = myAddr, out = {}, warns = {} }
  package.loaded["component"] = {
    list = function(t)
      local done = t ~= "modem"
      return function() if done then return nil end; done = true; return myAddr, "modem" end
    end,
    proxy = function() return {
      open = function() end, isWireless = function() return false end,
      send = function(to, _, data) node.out[#node.out + 1] = { to = to, data = data }; return true end,
      broadcast = function(_, data) node.out[#node.out + 1] = { to = "*", data = data }; return true end,
    } end,
  }
  package.loaded["kernel.net.trust"] = nil
  package.loaded["kernel.net.meshctl"] = nil
  package.loaded["kernel.net.mesh"] = nil
  local files = {}
  node.net = dofile("tos/kernel/net/init.lua")
  node.net.init({
    log = { info = quiet, debug = quiet, error = quiet,
            warn = function(_, m) node.warns[#node.warns + 1] = tostring(m) end },
    config = { get = function() return nil end, deviceType = function() return "computer" end },
    event = { on = quiet, pull = function(s) return node.pull(s) end },
    fs = setmetatable({
      exists = function(p) return files[p] ~= nil end,
      readFile = function(p) return files[p] end,
      writeFile = function(p, c) files[p] = c; return true end,
      writeFileAtomic = function(p, c) files[p] = c; return true end,
    }, { __index = function() return function() return true end end }),
  })
  node.trust = node.net.getTrust()
  return node
end

local function step(from, to)
  local m = table.remove(from.out, 1)
  if not m then return false end
  if m.to == to.addr or m.to == "*" then to.net.handleIncoming(from.addr, 42, 1, m.data) end
  return true
end

local a, b = makeNode(A), makeNode(B)
local function pump(s)
  if step(a, b) or step(b, a) then return end
  clock = clock + (s or 0.5)
end
a.pull, b.pull = pump, pump

assert(a.trust.setLevel("root", B, a.trust.LEVEL.TRUSTED, 3))
assert(b.trust.setLevel("root", A, b.trust.LEVEL.TRUSTED, 3))
while step(a, b) or step(b, a) do end
assert(a.trust.getSecret("root", B, 3) and a.trust.getSecret("root", B, 3) == b.trust.getSecret("root", A, 3))

local challenges = 0
b.net.on(PROTOCOL.TYPE.CHALLENGE_RES, function() end)
do
  local real = a.net.handleIncoming
  a.net.handleIncoming = function(from, port, dist, data)
    local p = PROTOCOL.deserialize(data)
    if type(p) == "table" and p.type == PROTOCOL.TYPE.CHALLENGE then challenges = challenges + 1 end
    return real(from, port, dist, data)
  end
end

local verified = {}
b.net.on(PROTOCOL.TYPE.AI_REQ, function(packet, from)
  local n = packet.payload.n
  local ok, why = b.net.verifyPeer(from)
  verified[#verified + 1] = { n = n, ok = ok, why = why }
end)
local function ask(n)
  assert(a.net.send(B, PROTOCOL.makePacket(PROTOCOL.TYPE.AI_REQ, { n = n }, { to = B })))
end

print("=== Two requests from one peer, the second during the first's wait ===")
print()
clock = 200
ask(1); ask(2); ask(3)
local t0 = clock
while step(a, b) or step(b, a) do end
test("all three are handled", #verified == 3, #verified)
for _, v in ipairs(verified) do test("request " .. v.n .. " is proven", v.ok == true, v.why) end
test("one challenge was enough", challenges == 1, challenges)
test("...so the peer had none to throttle", not table.concat(a.warns, "\n"):find("throttled", 1, true))
test("nobody waited for a timeout", clock - t0 < 1, clock - t0)

print()
print("=== What the shared challenge does not change ===")
print()
ask(4); while step(a, b) or step(b, a) do end
test("within the minute nothing is asked again", verified[4].ok and challenges == 1, challenges)
clock = clock + 61
ask(5); while step(a, b) or step(b, a) do end
test("after it, a new proof is", verified[5].ok and challenges == 2, challenges)

-- A peer that does not answer: both fail, at the first one's deadline.
clock = clock + 61
ask(6); ask(7)
local deaf = true
local function deafPump(s)
  if #a.out > 0 then return step(a, b) end
  while deaf and #b.out > 0 do table.remove(b.out, 1) end
  if step(b, a) then return end
  clock = clock + (s or 0.5)
end
b.pull = deafPump
t0 = clock
while step(a, b) do end
test("a peer that does not answer is not proven, twice", #verified == 7 and not verified[6].ok and not verified[7].ok)
test("...and the two waits are one wait", clock - t0 <= 5.5, clock - t0)
deaf = false
clock = clock + 2
ask(8); while step(a, b) or step(b, a) do end
test("the next request starts a new challenge", verified[8] and verified[8].ok == true, verified[8] and verified[8].why)

-- An answer to a challenge that was given up on is not the answer to this one.
clock = clock + 61
local held
b.pull = function(s)
  if not held then
    for i, m in ipairs(b.out) do
      local p = PROTOCOL.deserialize(m.data)
      if p.type == PROTOCOL.TYPE.CHALLENGE then held = table.remove(b.out, i); return end
    end
  end
  clock = clock + (s or 0.5)
end
test("a lost challenge times out", b.net.verifyPeer(A, 1) == false and held ~= nil)
b.pull = pump
a.net.handleIncoming(B, 42, 1, held.data)   -- it was only late: A answers it now
clock = clock + 1.5
local ok, why = b.net.verifyPeer(A)
test("a late answer to the old one does not spoil the next", ok == true, why)

b.net.invalidateVerification(A)
clock = clock + 2
local before = challenges
b.net.verifyPeer(A)
test("invalidateVerification still forces a new proof", challenges == before + 1, challenges - before)

print()
print("=== Trust withdrawn while the challenge is out ===")
print()
-- The peer goes on answering with the secret it had: what it proves is that
-- it holds a secret we no longer accept.
local function during(change)
  b.net.invalidateVerification(A)
  clock = clock + 2
  local done
  b.pull = function(s)
    if not done then done = true; change() end
    pump(s)
  end
  local okV, whyV = b.net.verifyPeer(A)
  b.pull = pump
  return okV, whyV, (b.net.verifyPeer(A))
end
local secret = b.trust.getSecret("root", A, 3)
local okV, whyV, again = during(function() assert(b.trust.setSecret("root", A, ("n"):rep(32), 3)) end)
test("a secret changed meanwhile: the old one proves nothing", okV == false, whyV)
test("...and is not remembered as proof for the next minute", again == false, again)
assert(b.trust.setSecret("root", A, secret, 3))
okV, whyV, again = during(function() assert(b.trust.setLevel("root", A, b.trust.LEVEL.KNOWN, 3)) end)
test("trust taken away meanwhile: not proven", okV == false, whyV)
test("...nor from then on", again == false, again)
assert(b.trust.setLevel("root", A, b.trust.LEVEL.TRUSTED, 3))
if not b.trust.getSecret("root", A, 3) then assert(b.trust.setSecret("root", A, secret, 3)) end
clock = clock + 2
okV, whyV = b.net.verifyPeer(A)
test("trusted again, it proves itself again", okV == true, whyV)
assert(b.trust.setLevel("root", A, b.trust.LEVEL.KNOWN, 3))
test("trust taken away inside the minute: the remembered proof is worth nothing", b.net.verifyPeer(A) == false)

print()
print(string.format("Results: %d passed, %d failed", passed, failed))
if failed > 0 then print("*** TESTS FAILED ***"); os.exit(1) end
print("All tests passed.")
