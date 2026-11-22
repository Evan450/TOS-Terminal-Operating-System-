-- SPDX-License-Identifier: GPL-3.0-or-later
-- Copyright (C) 2026 Discover! Interactive
-- ╔══════════════════════════════════════════════════════════════╗
-- ║  Regression Test: a Tier 1 data card is not a cipher           ║
-- ║                                                                ║
-- ║  OpenComputers' Tier 1 data card hashes (sha256, md5), crc32s  ║
-- ║  and deflates; it has no encrypt, decrypt or random (Ocelot's  ║
-- ║  DataCard$Tier1 vs $Tier2). crypto.init set hasHardware() for  ║
-- ║  ANY data card, so on a Tier 1 box:                            ║
-- ║   * encrypt fell back to XOR, while the net layer -- seeing    ║
-- ║     hasHardware() -- refused every XOR packet as a downgrade:  ║
-- ║     two Tier 1 machines dropped each other's sealed traffic;   ║
-- ║   * vault's requireStrong gate (#SEC CR-7, the keychain) let   ║
-- ║     secrets through and they were written under XOR;           ║
-- ║   * the RNG fell back to software without the degraded warning.║
-- ║  And on any card, an encrypt that failed at runtime fell back  ║
-- ║  to XOR inside a requireStrong vault.                          ║
-- ║  The fake cards carry exactly the method set of each tier.     ║
-- ╚══════════════════════════════════════════════════════════════╝
-- Run: lua usr/lib/tests/test_crypto_tier1_card.lua   (from TOS-Dev)

local passed, failed = 0, 0
local function test(name, cond)
  if cond then passed = passed + 1; print("  PASS: " .. name)
  else failed = failed + 1; print("  FAIL: " .. name) end
end

package.path = "tos/?.lua;../../../tos/?.lua;TOS-Dev/tos/?.lua;" .. package.path
local _t = 0
package.loaded["computer"] = {
  uptime = function() _t = _t + 0.013; return _t end,
  freeMemory = function() return 500000 end, totalMemory = function() return 1000000 end,
  address = function() return "pc" end,
  energy = function() return 1 end, maxEnergy = function() return 1 end,
}
local warnings = {}
package.loaded["kernel.log"] = {
  warn = function(_, msg) warnings[#warnings + 1] = tostring(msg) end,
  info = function() end, error = function() end, debug = function() end,
}

local sha256hex = require("kernel.sha256").hex
local function rawHex(h) return (h:gsub("..", function(x) return string.char(tonumber(x, 16)) end)) end
local function xorWith(data, k)
  local out = {}
  for i = 1, #data do out[i] = string.char(data:byte(i) ~ k:byte(((i - 1) % #k) + 1)) end
  return table.concat(out)
end

local hashCalls = 0
local function tier1()
  return {
    sha256 = function(d) hashCalls = hashCalls + 1; return rawHex(sha256hex(d)) end,
    md5 = function() return string.rep("\0", 16) end,
    crc32 = function() return "\0\0\0\0" end,
    deflate = function(d) return d end, inflate = function(d) return d end,
    encode64 = function(d) return d end, decode64 = function(d) return d end,
  }
end
local function tier2(encryptFails)
  local c = tier1()
  local ctr = 0
  c.random = function(n)
    local out = {}
    for i = 1, n do ctr = (ctr * 73 + 41) % 256; out[i] = string.char(ctr) end
    return table.concat(out)
  end
  c.encrypt = function(data, key, iv)
    if encryptFails then error("not enough energy") end
    if #key ~= 16 or #iv ~= 16 then error("expected a 128-bit AES key") end
    return xorWith(data, key .. iv)
  end
  c.decrypt = function(data, key, iv)
    if #key ~= 16 or #iv ~= 16 then error("expected a 128-bit AES key") end
    return xorWith(data, key .. iv)
  end
  return c
end

-- A fresh crypto + vault over one fake card (nil = no card at all).
local function boot(card)
  package.loaded["component"] = {
    list = function(kind)
      local done = false
      return function()
        if card and kind == "data" and not done then done = true; return "card1", "data" end
      end
    end,
    proxy = function() return card end,
  }
  for _, m in ipairs({ "kernel.crypto", "kernel.vault", "kernel.datacard" }) do
    package.loaded[m] = nil
  end
  local crypto = require("kernel.crypto")
  crypto.init()
  return crypto, require("kernel.vault")
end

print("=== Tier 1 data card: hashing yes, cipher no ===")
print()
do
  warnings = {}
  local crypto, vault = boot(tier1())
  test("a Tier 1 card is not hardware crypto (net would refuse XOR)", crypto.hasHardware() == false)
  local ct, method = crypto.encrypt("attack at dawn", "a-peer-secret-0123456789abcdefgh")
  test("encrypt says xor, which is what it does", method == "xor")
  test("...and an XOR packet decrypts", crypto.decrypt(ct, "a-peer-secret-0123456789abcdefgh", "xor") == "attack at dawn")
  test("an AES packet is refused, not mis-decrypted", crypto.decrypt(string.rep("x", 40), "k", "aes") == nil)
  local before = hashCalls
  crypto.hash("still hashed on the card")
  test("hashing still uses the card's sha256", hashCalls == before + 1)
  crypto.token()   -- session tokens are where the degraded-RNG warning fires
  local warned = false
  for _, w in ipairs(warnings) do if w:find("software RNG", 1, true) then warned = true end end
  test("the software-RNG warning fires (the card has no random)", warned)
  local blob, err = vault.encrypt("keychain secrets", "master", { requireStrong = true })
  test("a requireStrong vault refuses (CR-7 fails closed)", blob == nil and type(err) == "string")
  local soft = vault.encrypt("an archive", "pp")
  test("a vault without requireStrong still works", type(soft) == "string")
end

print()
print("=== Tier 2 data card: AES ===")
print()
do
  local crypto, vault = boot(tier2(false))
  test("a Tier 2 card is hardware crypto", crypto.hasHardware() == true)
  local _, method = crypto.encrypt("attack at dawn", "a-peer-secret-0123456789abcdefgh")
  test("encrypt uses AES", method == "aes")
  local blob, info = vault.encrypt("keychain secrets", "master", { requireStrong = true })
  test("a requireStrong vault encrypts, with AES", type(blob) == "string" and info and info.algo == "aes")
  test("...and decrypts", vault.decrypt(blob, "master") == "keychain secrets")
end

print()
print("=== Tier 2 card whose encrypt fails at runtime ===")
print()
do
  local crypto, vault = boot(tier2(true))
  local _, method = crypto.encrypt("x", "a-peer-secret-0123456789abcdefgh")
  test("crypto.encrypt falls back to xor (as before)", method == "xor")
  local blob, err = vault.encrypt("keychain secrets", "master", { requireStrong = true })
  test("a requireStrong vault refuses the XOR result", blob == nil and type(err) == "string")
end

print()
print(string.format("Results: %d passed, %d failed", passed, failed))
if failed > 0 then print("*** TESTS FAILED ***"); os.exit(1)
else print("All tests passed."); return true end
