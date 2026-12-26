-- SPDX-License-Identifier: GPL-3.0-or-later
-- Copyright (C) 2026 Discover! Interactive
-- ╔══════════════════════════════════════════════════════════════════╗
-- ║  Regression Test: a data card put in later is used                 ║
-- ║                                                                    ║
-- ║  Encryption and compression looked for a data card at boot and     ║
-- ║  never again. One put in afterwards did nothing until a restart    ║
-- ║  (the keychain went on refusing for want of it), and with the card ║
-- ║  taken out hasHardware() still said yes.                           ║
-- ║                                                                    ║
-- ║  The kernel's own hot-plug listeners, lifted from its source, over ║
-- ║  the real kernel.crypto, kernel.compress and kernel.vault.         ║
-- ╚══════════════════════════════════════════════════════════════════╝
-- Run: lua usr/lib/tests/test_data_card_swap.lua   (from TOS-Dev)

local passed, failed = 0, 0
local function test(name, cond, detail)
  if cond then passed = passed + 1; print("  PASS: " .. name)
  else
    failed = failed + 1
    print("  FAIL: " .. name .. (detail ~= nil and ("  (" .. tostring(detail) .. ")") or ""))
  end
end

package.path = "tos/?.lua;" .. package.path
local clock = 0
package.loaded["computer"] = {
  uptime = function() clock = clock + 0.013 return clock end,
  freeMemory = function() return 500000 end, totalMemory = function() return 1000000 end,
  address = function() return "pc" end, energy = function() return 1 end, maxEnergy = function() return 1 end,
}
local quiet = function() end
local log = { info = quiet, warn = quiet, error = quiet, debug = quiet }
package.loaded["kernel.log"] = log

-- Component methods are callable tables on a machine.
local function method(fn) return setmetatable({}, { __call = function(_, ...) return fn(...) end }) end
local hex = require("kernel.sha256").hex
local function xorWith(d, k)
  return (d:gsub("()(.)", function(i, c) return string.char(c:byte() ~ k:byte((i - 1) % #k + 1)) end))
end
local cards = {}
local function card(addr)
  local c = {}
  for name, fn in pairs({
    sha256 = function(d) return (hex(d):gsub("..", function(x) return string.char(tonumber(x, 16)) end)) end,
    deflate = function(d) return "Z" .. #d end, inflate = function(d) return ("x"):rep(tonumber(d:sub(2))) end,
    encrypt = xorWith, decrypt = xorWith, random = function(n) return ("r"):rep(n) end,
  }) do
    c[name] = method(function(...)
      if not cards[addr] then error("no such component", 0) end
      return fn(...)
    end)
  end
  return c
end
local component = {
  list = function(kind)
    local a
    return function()
      if kind ~= "data" then return nil end
      a = next(cards, a)
      return a, a and "data"
    end
  end,
  proxy = function(a) return cards[a] end,
  methods = function(a) local m = {} for k in pairs(cards[a] or {}) do m[k] = true end return m end,
}
package.loaded["component"] = component

local crypto, compress = require("kernel.crypto"), require("kernel.compress")
local vault = require("kernel.vault")
crypto.init(); compress.init({ log = log })

-- The kernel's listeners.
local on = {}
do
  local f = assert(io.open("tos/kernel/init.lua", "rb"))
  local src = f:read("a"):gsub("\r\n", "\n"); f:close()
  local a = assert(src:find("  local SEAT_COMPONENT_TYPES", 1, true))
  local b = assert(src:find("  -- The glass changed size", a, true))
  assert(load("local event, hal, log, component, diskmount = ...\n" .. src:sub(a, b - 1), "=hotplug"))(
    { on = function(sig, fn) on[sig] = fn end, push = quiet },
    { handleComponentAdded = quiet, handleComponentRemoved = quiet }, log, component, nil)
end
local function put(addr) cards[addr] = card(addr); on.component_added("component_added", addr, "data") end
local function pull(addr) cards[addr] = nil; on.component_removed("component_removed", addr, "data") end
local function keeps() return vault.encrypt("a secret", "passphrase", { requireStrong = true }) ~= nil end
local text = ("x"):rep(2000)
local function squeezes() return select(2, compress.pack(text)) == "deflate" end

print("=== a data card put in later ===")
test("setup: without a card there is no cipher, and secrets are not kept", not crypto.hasHardware() and not keeps())
test("setup: ...and nothing to compress with", not compress.available())

put("aaaa1111")
test("a card put in: it encrypts", crypto.hasHardware() and select(2, crypto.encrypt("hello", "key")) == "aes")
test("...the keychain takes secrets", keeps())
test("...and it compresses", compress.available() and squeezes())

local packed = compress.pack(text)
pull("aaaa1111")
test("taken out: nobody is told there is a cipher", not crypto.hasHardware())
test("...secrets are refused, not written weakly", not keeps())
test("...files are stored as they are", not compress.available() and select(2, compress.pack(text)) == "stored")

put("bbbb2222")
test("another card in its place is used", crypto.hasHardware() and keeps() and squeezes())
test("...and reads what the first one packed", compress.unpack(packed) == text)

on.component_added("component_added", "cccc", "printer")
test("other parts change nothing here", crypto.hasHardware())

print()
print(string.format("Results: %d passed, %d failed", passed, failed))
if failed > 0 then print("*** TESTS FAILED ***"); os.exit(1) end
print("All tests passed.")
