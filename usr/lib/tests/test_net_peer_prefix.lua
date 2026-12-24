-- ╔══════════════════════════════════════════════════════════════════╗
-- ║  Regression Test: a machine named by the start of its address     ║
-- ║                                                                    ║
-- ║  `mail send root@6d237809 hello` said "Queued (sealed)" and never  ║
-- ║  arrived (two headless machines, 2026-12-23). The mesh found the   ║
-- ║  shared secret by that prefix and then sealed the message for a    ║
-- ║  machine called "6d237809", which every machine passed on and none ║
-- ║  took. The names the net commands accept had the same gap: a       ║
-- ║  prefix was only looked up among the peers that have an alias.     ║
-- ║                                                                    ║
-- ║  Real kernel.net on both sides (fixture_lan.lua).                  ║
-- ╚══════════════════════════════════════════════════════════════════╝
-- Run: lua usr/lib/tests/test_net_peer_prefix.lua   (from TOS-Dev)

local passed, failed = 0, 0
local function test(name, cond, detail)
  if cond then passed = passed + 1; print("  PASS: " .. name)
  else
    failed = failed + 1
    print("  FAIL: " .. name .. (detail ~= nil and ("  (" .. tostring(detail) .. ")") or ""))
  end
end

local LAN = dofile("usr/lib/tests/fixture_lan.lua")
local A = "aaaa0000-0000-0000-0000-00000000000a"
local B = "bbbb1111-0000-0000-0000-00000000000b"
local C = "bbbb2222-0000-0000-0000-00000000000c"

local lan = LAN.new()
local a, b, c = lan:node("a", A), lan:node("b", B), lan:node("c", C)
lan:trust(a, b); lan:trust(a, c); lan:trust(b, c)

print("=== a machine named by the start of its address ===")

print("\n-- a mesh message --")
do
  local got = {}
  for _, n in ipairs({ b, c }) do
    n.net.meshOn("note", function(m) got[#got + 1] = n.name .. ":" .. m.payload.text; return true end)
  end
  local id, sealed = lan:call(a, function()
    return a.net.meshSend({ svc = "note", to = "bbbb1111", payload = { text = "hello" } })
  end)
  lan:run(3)
  test("it is sealed", id ~= nil and sealed == true, sealed)
  test("it arrives, at that machine only", table.concat(got, " ") == "b:hello", table.concat(got, " "))
  test("the sender hears that it arrived", a.net.meshPending() == 0, a.net.meshPending())

  got = {}
  id, sealed = lan:call(a, function()
    return a.net.meshSend({ svc = "note", to = "bbbb", payload = { text = "which" } })
  end)
  lan:run(3)
  test("a start that two machines share is refused", id == nil and type(sealed) == "string", id)
  test("...and nobody gets it", #got == 0, #got)
end

print("\n-- the name a net command is given --")
do
  local al = a.require("kernel.net.aliases")
  test("eight letters of a known peer are enough", al.resolve("bbbb1111") == B, al.resolve("bbbb1111"))
  test("a start that two peers share is not", al.resolve("bbbb") == nil, al.resolve("bbbb"))
  local _, why = al.resolve("bbbb")
  test("...and it says so", tostring(why):find("more than one", 1, true) ~= nil, why)
  test("a machine nobody has heard of is not found", al.resolve("cccc3333") == nil)
  -- "3" is the third line of `net scan`: never a machine whose address
  -- happens to begin with it.
  test("a short number is never taken for an address", al.resolve("aaa") == nil and al.resolve("b") == nil)
  -- ...nor is nothing at all, on a machine that knows just one other
  local two = LAN.new()
  local x, y = two:node("x", A), two:node("y", B)
  two:trust(x, y)
  local id = two:call(x, function()
    return x.net.meshSend({ svc = "note", to = "", payload = { text = "?" } })
  end)
  test("an empty name is not the only peer there is", id == nil, id)
  test("a full address still passes through", al.resolve(C) == C)
end

print()
print(string.format("Results: %d passed, %d failed", passed, failed))
if failed > 0 then print("*** TESTS FAILED ***"); os.exit(1)
else print("All tests passed."); return true end
