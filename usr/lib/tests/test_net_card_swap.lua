-- SPDX-License-Identifier: GPL-3.0-or-later
-- Copyright (C) 2026 Discover! Interactive
-- ╔══════════════════════════════════════════════════════════════════╗
-- ║  Regression Test: a network card taken out and put back works       ║
-- ║                                                                    ║
-- ║  The network looked for its cards once, at boot. One that was      ║
-- ║  taken out and put back had no port open and was deaf until the    ║
-- ║  next boot, another in its place was never found, and with none    ║
-- ║  in, `net scan` said "0 peer(s) responded." Seen on two headless    ║
-- ║  machines. The real kernel.net on both sides.                      ║
-- ╚══════════════════════════════════════════════════════════════════╝
-- Run: lua usr/lib/tests/test_net_card_swap.lua   (from TOS-Dev)

local passed, failed = 0, 0
local function test(name, cond, detail)
  if cond then passed = passed + 1; print("  PASS: " .. name)
  else
    failed = failed + 1
    print("  FAIL: " .. name .. (detail ~= nil and ("  (" .. tostring(detail) .. ")") or ""))
  end
end

local LAN = dofile("usr/lib/tests/fixture_lan.lua")
local AA, BB = "aaaa0000-0000-0000-0000-00000000000a", "bbbb0000-0000-0000-0000-00000000000b"
local CC = "cccc0000-0000-0000-0000-00000000000c"

local lan = LAN.new()
local a, b = lan:node("one", AA), lan:node("two", BB)
lan:trust(a, b)

local function scan(n)
  local found, why = lan:call(n, function() return n.net.scan(1) end)
  return type(found) == "table" and #found or 0, why
end
local heard = {}
b.net.on(b.net.getProtocol().TYPE.MSG, function(p, from) heard[#heard + 1] = { from, p.payload and p.payload.text } end)
local function say(text)
  local ok, err = lan:call(a, function() return a.net.send(BB, a.net.getProtocol().message(text)) end)
  lan:run(0.5)
  return ok, err
end
local function logged(n, words)
  for _, l in ipairs(n.logs) do if l:find(words, 1, true) then return true end end
  return false
end
-- `net` as somebody types it, on machine `n`.
local X = a.require("shell.ext")
local function net(...)
  local said, args = {}, { ... }
  lan:call(a, function()
    X.net(args, { o = function(t) said[#said + 1] = tostring(t) end, NM = a.net, st = "t",
      K = { getNet = function() return a.net end },
      U = { getSession = function() return { user = "root", tier = 3 } end } })
  end)
  return table.concat(said, "\n")
end

print("=== as the machine started ===")
test("setup: they find each other", scan(a) == 1 and scan(b) == 1)
test("setup: a sealed message arrives", say("first") == true and #heard == 1 and heard[1][1] == AA, #heard)

print("\n=== the card is out ===")
a:pullCard(); lan:run(1)
test("the network says that it has no card", a.net.isAvailable() == false)
test("...in the log too", logged(a, "No network card is left"))
local n, why = scan(a)
test("a scan says so and does not wait for answers", n == 0 and type(why) == "string" and why:find("network card", 1, true) ~= nil, why)
local text = net("scan")
test("`net scan` does not say that nobody answered",
  text:find("network card", 1, true) ~= nil and not text:find("responded", 1, true), text)
test("a message is refused, with the reason", select(1, say("lost")) == false and #heard == 1)
text = net("status")
test("`net status` has no card, and still the machine's address", text:find("Modem: No", 1, true) and text:find(AA, 1, true), text)

print("\n=== the same card back in ===")
a:putCard(); lan:run(1)
test("the network has a card again", a.net.isAvailable() == true)
test("it is heard", scan(b) == 1)
test("...and hears", scan(a) == 1)
test("the peer still knows it: a sealed message arrives", say("second") == true and #heard == 2 and heard[2][1] == AA, #heard)

print("\n=== another card in its place ===")
a:pullCard(); lan:run(1)
a:putCard(CC); lan:run(1)
test("the machine goes by the new card's address", a.net.getAddress() == CC, a.net.getAddress())
test("...which the log says, and what it means", logged(a, "cccc0000") and logged(a, "trust"))
test("it is found and finds", scan(a) == 1 and scan(b) == 1)
local id
b.net.meshOn("test", function(m) id = m and m.from or m end)
test("the mesh signs with the address it has now", a.net._meshctl.myAddr == CC, a.net._meshctl.myAddr)

print("\n=== a card more: it hears on both, and stays who it is ===")
do
  local real = a.loaded["component"].list
  local second = { address = "0000dddd" }
  local opened = {}
  for _, k in ipairs({ "open", "isWireless", "broadcast", "send" }) do
    second[k] = setmetatable({}, { __call = function(_, p) opened[k] = p return k ~= "isWireless" end })
  end
  a.loaded["component"].list = function(kind)
    if kind ~= "modem" then return real(kind) end
    local all, i = { "0000dddd", CC }, 0
    return function() i = i + 1 return all[i], all[i] and "modem" end
  end
  local proxy = a.loaded["component"].proxy
  a.loaded["component"].proxy = function(x) if x == "0000dddd" then return second end return proxy(x) end
  a.queue[#a.queue + 1] = { "component_added", "0000dddd", "modem" }
  lan:run(1)
  test("the new card is opened", opened.open == 42, opened.open)
  test("the address stays the first card's", a.net.getAddress() == CC, a.net.getAddress())
  test("both are counted", a.net.modemCount() == 2, a.net.modemCount())
end

print()
print(string.format("Results: %d passed, %d failed", passed, failed))
if failed > 0 then print("*** TESTS FAILED ***"); os.exit(1) end
print("All tests passed.")
