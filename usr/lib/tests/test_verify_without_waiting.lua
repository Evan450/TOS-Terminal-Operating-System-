-- ╔══════════════════════════════════════════════════════════════════╗
-- ║  Regression Test: a service that checks who is asking does not   ║
-- ║  stop the machine while it does                                  ║
-- ║                                                                  ║
-- ║  File shares, rsh and scp each prove a peer's identity once a    ║
-- ║  minute. Their handlers run in the kernel, and waited there for  ║
-- ║  the answer: no program got a turn, on any screen, for the round ║
-- ║  trip, or for 5 seconds when the peer had gone.                  ║
-- ║                                                                  ║
-- ║  Real kernel.net, .event and services on each side.              ║
-- ╚══════════════════════════════════════════════════════════════════╝
-- Run: lua usr/lib/tests/test_verify_without_waiting.lua   (from TOS-Dev)

local passed, failed = 0, 0
local function test(name, cond, detail)
  if cond then passed = passed + 1; print("  PASS: " .. name)
  else
    failed = failed + 1
    print("  FAIL: " .. name .. (detail ~= nil and ("  (" .. tostring(detail) .. ")") or ""))
  end
end

local here = ((arg and arg[0]) or ""):gsub("[^/\\]*$", "")
local LAN = dofile(here .. "fixture_lan.lua")
local SRV, CLI = "5e400000-0000-0000-0000-000000000001", "c1100000-0000-0000-0000-000000000002"

-- A server with all three services on, and a program there that notes when it
-- got its turns: `gap()` is the longest it went without one.
local function pair()
  local lan = LAN.new()
  local sdisk = LAN.disk({ files = { ["/srv/data/a.txt"] = "alpha", ["/public/b.txt"] = "beta" } })
  sdisk.put("/etc/netfs-exports.cfg",
    'return {{ name = "data", path = "/srv/data", mode = "rw", allow = { "*paired*" } }}')
  local cdisk = LAN.disk(); cdisk.mkdir("/mnt"); cdisk.mkdir("/public")
  local srv, cli = lan:node("srv", SRV, { disk = sdisk }), lan:node("cli", CLI, { disk = cdisk })
  lan:trust(srv, cli)
  for _, s in ipairs({ "netfsd", "fileshare", "rshd" }) do srv.net.setServiceArm(s, true) end
  srv.require("kernel.net.remote")
  local last, worst = lan.clock, 0
  lan:spawn(srv, function()
    while true do
      worst, last = math.max(worst, lan.clock - last), lan.clock
      coroutine.yield()
    end
  end)
  local function gap()
    local w = math.max(worst, lan.clock - last); worst, last = 0, lan.clock; return w
  end
  return lan, srv, cli, gap
end

local P = nil
local ask = {
  { "a file share", function(cli) return P.makePacket(P.TYPE.NETFS_REQ,
      { op = "list", share = "data", path = "/", req_id = 7 }, { to = SRV }) end, "NETFS_RES" },
  { "scp", function() return P.makePacket(P.TYPE.FILE_REQ,
      { path = "/public/b.txt", req = 7 }, { to = SRV }) end, "FILE_RES" },
  { "rsh", function() return P.makePacket(P.TYPE.REMOTE_EXEC,
      { cmd = "print('hi')", req = 7 }, { to = SRV }) end, "REMOTE_RES" },
}

print("=== the peer answers, slowly ===")
for _, a in ipairs(ask) do
  local lan, srv, cli, gap = pair()
  P = cli.net.getProtocol()
  local got = 0
  cli.net.on(P.TYPE[a[3]] or a[3]:lower(), function() got = got + 1 end)
  -- its answer to the challenge is a second on the way
  local held, since = {}, nil
  lan.filter = function(from, to, data)
    if from.addr == CLI and data:find('"' .. P.TYPE.CHALLENGE_RES .. '"', 1, true) and not since then
      held[1], since = data, lan.clock
      return false
    end
  end
  gap()
  assert(cli.net.send(SRV, a[2](cli)))
  lan:run(1)
  lan.filter = nil
  local before = got
  lan:run(3)                        -- it is asked again, and answers
  test(a[1] .. ": held up on the way", since ~= nil and before == 0, tostring(since) .. " " .. before)
  test("...then served", got == 1, got)
  local g = gap()
  test("...while programs there had their turns", g < 0.5, ("%.2f s without one"):format(g))
end

print("=== the peer has gone ===")
do
  local lan, srv, cli, gap = pair()
  P = cli.net.getProtocol()
  local answers, denied = 0, 0
  srv.net.on("*", function() end)
  local asked = 0
  for i = 1, 3 do assert(cli.net.send(SRV, P.makePacket(P.TYPE.NETFS_REQ,
    { op = "list", share = "data", path = "/", req_id = i }, { to = SRV }))) end
  lan.filter = function(from, _, data)
    if from.addr == CLI then return false end
    if data:find('"' .. P.TYPE.CHALLENGE .. '"', 1, true) then asked = asked + 1 end
    if data:find('"' .. P.TYPE.NETFS_RES .. '"', 1, true) then
      answers = answers + 1
      if data:find("denied", 1, true) then denied = denied + 1 end
    end
  end
  gap()
  lan:run(4)
  test("nothing is given out meanwhile", answers == 0, answers)
  lan:run(3)
  local g = gap()
  test("programs had their turns all the while", g < 0.5, ("%.2f s without one"):format(g))
  test("all three are refused when the time is up", answers == 3, answers)
  test("the peer was asked more than once, not once for each", asked >= 3 and asked <= 4, asked)
  lan.filter = nil
  assert(cli.net.send(SRV, P.makePacket(P.TYPE.NETFS_REQ, { op = "list", share = "data", path = "/", req_id = 9 }, { to = SRV })))
  local list
  cli.net.on(P.TYPE.NETFS_RES, function(p) list = p.payload end)
  lan:run(3)
  test("back again, it is served", type(list) == "table" and list.err == nil and list.req_id == 9,
    list and list.err)
end

print("=== whenVerified itself ===")
do
  local lan, srv, cli = pair()
  local said, sent = {}, 0
  lan.filter = function(from, _, data)
    if from.addr == SRV and data:find('"' .. P.TYPE.CHALLENGE .. '"', 1, true) then sent = sent + 1 end
  end
  local function asks(n) return function(ok, why) said[#said + 1] = n .. "=" .. tostring(ok); said.why = why end end
  srv.net.whenVerified(CLI, asks(1)); srv.net.whenVerified(CLI, function() error("a bad handler") end)
  srv.net.whenVerified(CLI, asks(2))
  test("it returns before the answer", #said == 0)
  lan:run(1)
  test("everyone who asked hears, in order, past one that fails", table.concat(said, " ") == "1=true 2=true",
    table.concat(said, " "))
  test("...for one challenge", sent == 1, sent)
  srv.net.whenVerified(CLI, asks(3))
  test("within the minute: at once", said[3] == "3=true", said[3])
  -- a program waiting for the same proof, and a service that joins it
  srv.net.invalidateVerification(CLI)
  local ok
  lan:spawn(srv, function() ok = srv.net.verifyPeer(CLI) end)
  lan.filter = function(from) return from.addr ~= CLI end
  lan:run(0.2)
  srv.net.whenVerified(CLI, asks(4))
  lan.filter = nil
  lan:run(3)
  test("a service can join a program's question", ok == true and said[4] == "4=true", tostring(ok) .. " " .. tostring(said[4]))
  srv.net.invalidateVerification(CLI)
  lan.filter = function(from) return from.addr ~= CLI end
  said = {}
  for i = 1, 40 do srv.net.whenVerified(CLI, asks(i)) end
  test("a peer cannot pile up requests: past 32 they are refused", #said == 8 and said[1] == "33=false", #said)
  lan:run(6)
  test("...the rest when the time is up", #said == 40 and said.why == "challenge timeout", #said)
  srv.net.getTrust().setLevel("root", CLI, 0, 3)
  said = {}
  srv.net.whenVerified(CLI, asks(5))
  test("a peer that is not trusted: at once", said[1] == "5=false", said[1])
end

print()
print(string.format("Results: %d passed, %d failed", passed, failed))
if failed > 0 then print("*** TESTS FAILED ***"); os.exit(1)
else print("All tests passed."); return true end
