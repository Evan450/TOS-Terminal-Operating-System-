-- SPDX-License-Identifier: GPL-3.0-or-later
-- Copyright (C) 2026 Discover! Interactive
-- ╔══════════════════════════════════════════════════════════════╗
-- ║  Regression Test: two Tier 1 machines can talk                 ║
-- ║                                                                ║
-- ║  A Tier 1 data card has no cipher, so a Tier 1 box seals with  ║
-- ║  XOR. crypto.hasHardware() was true for any card, and the net  ║
-- ║  layer refuses XOR on a box with hardware AES (#SEC C10), so   ║
-- ║  every sealed packet between two Tier 1 machines was dropped   ║
-- ║  as a downgrade. Here: two REAL kernel.net instances over fake ║
-- ║  modems, each with a fake card carrying exactly its tier's     ║
-- ║  method set, and a real sealed message sent between them.      ║
-- ║  (The crypto seam itself: test_crypto_tier1_card.lua.)         ║
-- ╚══════════════════════════════════════════════════════════════╝
-- Run: lua usr/lib/tests/test_net_tier1_card.lua   (from TOS-Dev)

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

local sha256hex = require("kernel.sha256").hex
local function rawHex(h) return (h:gsub("..", function(x) return string.char(tonumber(x, 16)) end)) end
local function xorWith(data, k)
  local out = {}
  for i = 1, #data do out[i] = string.char(data:byte(i) ~ k:byte(((i - 1) % #k) + 1)) end
  return table.concat(out)
end
local function card(tier)
  local c = {
    sha256 = function(d) return rawHex(sha256hex(d)) end,
    md5 = function() return string.rep("\0", 16) end,
    crc32 = function() return "\0\0\0\0" end,
    deflate = function(d) return d end, inflate = function(d) return d end,
    encode64 = function(d) return d end, decode64 = function(d) return d end,
  }
  if tier >= 2 then
    local ctr = 0
    c.random = function(n)
      local out = {}
      for i = 1, n do ctr = (ctr * 73 + 41) % 256; out[i] = string.char(ctr) end
      return table.concat(out)
    end
    c.encrypt = function(data, key, iv)
      if #key ~= 16 or #iv ~= 16 then error("expected a 128-bit AES key") end
      return xorWith(data, key .. iv)
    end
    c.decrypt = function(data, key, iv)
      if #key ~= 16 or #iv ~= 16 then error("expected a 128-bit AES key") end
      return xorWith(data, key .. iv)
    end
  end
  return c
end

local function makeNode(myAddr, dataCard)
  local outbox, warns = {}, {}
  package.loaded["component"] = {
    list = function(t)
      local item = (t == "modem" and myAddr) or (t == "data" and "card-" .. myAddr) or nil
      local done = item == nil
      return function() if done then return nil end; done = true; return item, t end
    end,
    proxy = function(addr)
      if addr:sub(1, 5) == "card-" then return dataCard end
      return {
        open = function() end, isWireless = function() return false end,
        send = function(to, _, data) outbox[#outbox + 1] = { to = to, data = data }; return true end,
        broadcast = function(_, data) outbox[#outbox + 1] = { to = "*", data = data }; return true end,
      }
    end,
  }
  package.loaded["kernel.net.trust"] = nil
  package.loaded["kernel.net.meshctl"] = nil
  package.loaded["kernel.net.mesh"] = nil
  local files = {}
  local net = dofile("tos/kernel/net/init.lua")
  net.init({
    log = { info = quiet, debug = quiet, error = quiet,
            warn = function(_, m) warns[#warns + 1] = tostring(m) end },
    config = { get = function() return nil end, deviceType = function() return "computer" end },
    event = { on = quiet },
    fs = setmetatable({
      exists = function(p) return files[p] ~= nil end,
      readFile = function(p) return files[p] end,
      writeFile = function(p, c) files[p] = c; return true end,
      writeFileAtomic = function(p, c) files[p] = c; return true end,
    }, { __index = function() return function() return true end end }),
  })
  return { net = net, out = outbox, warns = warns, trust = net.getTrust(), addr = myAddr }
end

local function drain(from, to)
  local snap = {}
  for i, m in ipairs(from.out) do snap[i] = m end
  for i = #from.out, 1, -1 do from.out[i] = nil end
  if to then
    for _, m in ipairs(snap) do
      if m.to == to.addr or m.to == "*" then to.net.handleIncoming(from.addr, 42, 1, m.data) end
    end
  end
  return snap
end

-- One Lua state holds one crypto module, so both machines share a card tier:
-- the case under test (two machines of the same tier) is exactly that.
local function pair(tier)
  for _, m in ipairs({ "kernel.crypto", "kernel.datacard", "kernel.net.protocol" }) do
    package.loaded[m] = nil
  end
  local c = card(tier)
  local a, b = makeNode(A, c), makeNode(B, c)
  local crypto = require("kernel.crypto")
  crypto.init()
  local PROTOCOL = require("kernel.net.protocol")
  assert(a.trust.setLevel("root", b.addr, a.trust.LEVEL.TRUSTED, 3))
  drain(a, b)
  assert(b.trust.setLevel("root", a.addr, b.trust.LEVEL.TRUSTED, 3))
  drain(b, a); drain(a, b); drain(b, a)
  return a, b, crypto, PROTOCOL
end

local function exchange(a, b, PROTOCOL, text)
  local heard = {}
  b.net.on("msg", function(pkt) heard[#heard + 1] = pkt end)
  assert(a.net.send(B, PROTOCOL.makePacket("msg", { text = text }, { to = B })))
  local snap = drain(a)
  local wire = PROTOCOL.deserialize(snap[#snap].data)
  for i = #b.warns, 1, -1 do b.warns[i] = nil end
  b.net.handleIncoming(A, 42, 1, snap[#snap].data)
  return heard, wire, table.concat(b.warns, " | ")
end

print("=== two Tier 1 machines ===")
do
  local a, b, crypto, PROTOCOL = pair(1)
  test("a Tier 1 card is not counted as a hardware cipher", crypto.hasHardware() == false)
  test("the two machines agreed a secret", b.trust.getSecret("root", A, 3) ~= nil)
  local heard, wire, why = exchange(a, b, PROTOCOL, "hello from tier 1")
  test("the message went out sealed, with XOR (the only cipher there is)", wire.enc == "xor", wire.enc)
  test("and the other Tier 1 machine hears it", #heard == 1, why)
  test("with the text intact", heard[1] and heard[1].payload
    and heard[1].payload.text == "hello from tier 1")
end

print("=== two Tier 2 machines ===")
do
  local a, b, crypto, PROTOCOL = pair(2)
  test("a Tier 2 card is a hardware cipher", crypto.hasHardware() == true)
  local heard, wire, why = exchange(a, b, PROTOCOL, "hello from tier 2")
  test("the message went out sealed with AES", wire.enc == "aes", wire.enc)
  test("and is heard", #heard == 1, why)
end

print()
print(string.format("Results: %d passed, %d failed", passed, failed))
if failed > 0 then print("*** TESTS FAILED ***"); os.exit(1)
else print("All tests passed."); return true end
