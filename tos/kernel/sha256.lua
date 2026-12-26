-- SPDX-License-Identifier: GPL-3.0-or-later
-- Copyright (C) 2026 Discover! Interactive
-- ╔══════════════════════════════════════════════════════════╗
-- ║  TOS Kernel - Software SHA-256 (pure Lua 5.3)             ║
-- ║                                                            ║
-- ║  Extracted from kernel.crypto so it can be used WITHOUT    ║
-- ║  the component/computer machine globals — the release      ║
-- ║  build (build-disk.lua, standalone Lua) needs it to        ║
-- ║  generate package file hashes. kernel.crypto still owns    ║
-- ║  the hardware-accelerated path (data-card sha256) and only ║
-- ║  falls back to this when no card is present.               ║
-- ║                                                            ║
-- ║  Pure: no require of component/computer/fs; Lua 5.3        ║
-- ║  bitwise ops only. Returns 64-char lowercase hex, matching ║
-- ║  a data card's sha256 -> hex.                              ║
-- ╚══════════════════════════════════════════════════════════╝

local sha256 = {}

local unpack, WORDS = string.unpack, ">" .. ("I4"):rep(16)

local K = {
  0x428a2f98,0x71374491,0xb5c0fbcf,0xe9b5dba5,0x3956c25b,0x59f111f1,0x923f82a4,0xab1c5ed5,
  0xd807aa98,0x12835b01,0x243185be,0x550c7dc3,0x72be5d74,0x80deb1fe,0x9bdc06a7,0xc19bf174,
  0xe49b69c1,0xefbe4786,0x0fc19dc6,0x240ca1cc,0x2de92c6f,0x4a7484aa,0x5cb0a9dc,0x76f988da,
  0x983e5152,0xa831c66d,0xb00327c8,0xbf597fc7,0xc6e00bf3,0xd5a79147,0x06ca6351,0x14292967,
  0x27b70a85,0x2e1b2138,0x4d2c6dfc,0x53380d13,0x650a7354,0x766a0abb,0x81c2c92e,0x92722c85,
  0xa2bfe8a1,0xa81a664b,0xc24b8b70,0xc76c51a3,0xd192e819,0xd6990624,0xf40e3585,0x106aa070,
  0x19a4c116,0x1e376c08,0x2748774c,0x34b0bcb5,0x391c0cb3,0x4ed8aa4a,0x5b9cca4f,0x682e6ff3,
  0x748f82ee,0x78a5636f,0x84c87814,0x8cc70208,0x90befffa,0xa4506ceb,0xbef9a3f7,0xc67178f2
}

local function tohex32(x) return string.format("%08x", x & 0xFFFFFFFF) end

--- SHA-256 of a string → 64-char lowercase hex.
function sha256.hex(msg)
  local bitLen = #msg * 8

  -- The message is read in place, a block at a time, the way sha512.lua
  -- does it. This used to be
  --     local bytes = { msg:byte(1, #msg) }
  -- which returns ONE LUA VALUE PER BYTE and raises "stack overflow
  -- (string slice too long)" past a few hundred thousand of them -- it
  -- could not hash the one-million-'a' FIPS vector at all.
  --
  -- sha512.lua already carried a note calling this latent "on the grounds
  -- that nothing feeds it a file today". That premise expired:
  -- kernel/backup.lua hashes file BODIES through crypto.hash, and
  -- crypto.hash comes here without a data card, and with one for anything
  -- over 8 KB.
  --! Only the last, padded piece is a string of its own. Padding the whole
  --! message made a second copy of every file hashed, on a machine where a
  --! 200 KB file is a tenth of the memory.
  local whole = #msg - #msg % 64
  local tail = msg:sub(whole + 1) .. "\128"
  tail = tail .. ("\0"):rep((56 - #tail) % 64) .. string.pack(">I8", bitLen)

  local h0,h1,h2,h3,h4,h5,h6,h7 =
    0x6a09e667,0xbb67ae85,0x3c6ef372,0xa54ff53a,0x510e527f,0x9b05688c,0x1f83d9ab,0x5be0cd19

  local w = {}

  --! A rotation is a shift of the word written twice, side by side in a
  --! 64-bit integer, and the masks wait until a value would outgrow it. One
  --! function call and three masks a rotation, twelve rotations a round, was
  --! most of the cost of hashing in Lua.
  local function block(s, at)
    w[1], w[2], w[3], w[4], w[5], w[6], w[7], w[8],
    w[9], w[10], w[11], w[12], w[13], w[14], w[15], w[16] = unpack(WORDS, s, at)
    for i = 17, 64 do
      local x, y = w[i-15], w[i-2]
      local xx, yy = x | x << 32, y | y << 32
      w[i] = (w[i-16] + w[i-7] + ((xx >> 7 ~ xx >> 18 ~ x >> 3) & 0xFFFFFFFF)
        + ((yy >> 17 ~ yy >> 19 ~ y >> 10) & 0xFFFFFFFF)) & 0xFFFFFFFF
    end

    local a,b,c,d,e,f,g,h = h0,h1,h2,h3,h4,h5,h6,h7

    for i = 1, 64 do
      local ee, aa = e | e << 32, a | a << 32
      local t1 = h + ((ee >> 6 ~ ee >> 11 ~ ee >> 25) & 0xFFFFFFFF)
        + (g ~ e & (f ~ g)) + K[i] + w[i]
      h, g, f, e = g, f, e, (d + t1) & 0xFFFFFFFF
      d, c, b, a = c, b, a, (t1 + ((aa >> 2 ~ aa >> 13 ~ aa >> 22) & 0xFFFFFFFF)
        + (a & b | c & (a | b))) & 0xFFFFFFFF
    end

    h0 = (h0 + a) & 0xFFFFFFFF
    h1 = (h1 + b) & 0xFFFFFFFF
    h2 = (h2 + c) & 0xFFFFFFFF
    h3 = (h3 + d) & 0xFFFFFFFF
    h4 = (h4 + e) & 0xFFFFFFFF
    h5 = (h5 + f) & 0xFFFFFFFF
    h6 = (h6 + g) & 0xFFFFFFFF
    h7 = (h7 + h) & 0xFFFFFFFF
  end

  for at = 1, whole, 64 do block(msg, at) end
  for at = 1, #tail, 64 do block(tail, at) end

  return tohex32(h0)..tohex32(h1)..tohex32(h2)..tohex32(h3)..tohex32(h4)..tohex32(h5)..tohex32(h6)..tohex32(h7)
end

return sha256
