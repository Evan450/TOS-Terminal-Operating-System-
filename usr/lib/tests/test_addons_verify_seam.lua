-- ╔══════════════════════════════════════════════════════════════════╗
-- ║  Test: the add-ons that prove who is asking do not stop the      ║
-- ║  machine while they do                                           ║
-- ║                                                                  ║
-- ║  The web proxy, the operator agent's uplink and the reactor's    ║
-- ║  guard take their requests in the kernel. A wait there holds     ║
-- ║  every program up, the reactor's own controller among them, for  ║
-- ║  as long as the other machine takes to answer.                   ║
-- ║                                                                  ║
-- ║  The real services over two real kernel.nets.                    ║
-- ╚══════════════════════════════════════════════════════════════════╝
-- Run: lua usr/lib/tests/test_addons_verify_seam.lua   (from TOS-Dev)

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
local EX
for _, p in ipairs({ "../TOS-Extras/", "TOS-Extras/" }) do
  local h = io.open(p .. "web/proxy/usr/lib/webproxyd.lua", "rb")
  if h then h:close(); EX = p; break end
end
if not EX then
  print("  SKIP: TOS-Extras is not beside TOS-Dev")
  print("Results: 0 passed, 0 failed"); print("All tests passed."); return
end

local SRV, CLI = "5e400000-0000-0000-0000-000000000001", "c1100000-0000-0000-0000-000000000002"
local pressed = 0
local SERVICES = {
  { name = "the web proxy", lib = "web/proxy", mod = "webproxyd", cfg = "/etc/webproxy.cfg",
    text = 'return { allow = { "*" } }', ask = "WEB_REQ", answer = "WEB_RES",
    p = { op = "fetch", req_id = 1, url = "http://example.com/" } },
  { name = "the agent's uplink", lib = "cluster/ai-uplink", mod = "aid", cfg = "/etc/ai-uplink.cfg",
    text = 'return { master = "' .. CLI .. '" }', ask = "AI_REQ", answer = "AI_RES", p = { op = "ping", nonce = "n1" } },
  { name = "the reactor's guard", lib = "rbmk/controller-skeleton", mod = "reactor-guard", cfg = "/etc/reactor-guard.cfg",
    text = 'return { master = "' .. CLI .. '", rods = 1 }', ask = "AI_REQ", answer = "AI_RES",
    p = { op = "scram", nonce = "n1", by = "alice" } },
}

local function machine(s)
  local lan = LAN.new({ paths = { EX .. s.lib .. "/usr/lib/%s.lua" } })
  local srv = lan:node("srv", SRV, { disk = LAN.disk({ files = { [s.cfg] = s.text } }), loaded = {
    ["kernel.internet"] = { available = function() return false end,
      get = function() return nil, "no card" end, request = function() return nil, "no card" end },
    ["rbmk-controld"] = { setDeadman = function() end, state = function() return { running = true } end, running = function() return true end,
      requestScram = function() pressed = pressed + 1; return true, "pressAZ5" end,
      moveRods = function() return true end, reading = function() return {} end },
  } })
  local cli = lan:node("cli", CLI)
  lan:trust(srv, cli)
  local ok, why = srv.require(s.mod).start()
  if not ok then print("    " .. s.name .. " did not start: " .. tostring(why)) end
  local last, worst = lan.clock, 0
  lan:spawn(srv, function()
    while true do worst, last = math.max(worst, lan.clock - last), lan.clock; coroutine.yield() end
  end)
  local P = cli.net.getProtocol()
  local got = {}
  cli.net.on(P.TYPE[s.answer], function(p) got[#got + 1] = p.payload end)
  assert(cli.net.send(SRV, P.makePacket(P.TYPE[s.ask], s.p, { to = SRV })))
  return lan, srv, got, function() return math.max(worst, lan.clock - last) end
end

for _, s in ipairs(SERVICES) do
  print("=== " .. s.name .. " ===")
  pressed = 0
  local lan, srv, got, gap = machine(s)
  lan:run(1)
  test("a peer that proves itself is answered", #got == 1 and got[1].err ~= "denied", got[1] and got[1].err)
  lan, srv, got, gap = machine(s)
  local before = pressed
  lan.filter = function(from) return from.addr ~= CLI end      -- the request was its last word
  lan:run(7)
  test("one that has gone gets nothing done", pressed == before and (#got == 0 or got[1].err == "denied"), #got)
  test("...and the log has it", table.concat(srv.logs, "\n"):find("could not prove") ~= nil
    or table.concat(srv.logs, "\n"):find("failed verifyPeer") ~= nil, table.concat(srv.logs, " | "))
  test("...while programs had their turns", gap() < 0.5, ("%.2f s without one"):format(gap()))
end

print()
print(string.format("Results: %d passed, %d failed", passed, failed))
if failed > 0 then print("*** TESTS FAILED ***"); os.exit(1)
else print("All tests passed."); return true end
