-- SPDX-License-Identifier: GPL-3.0-or-later
-- Copyright (C) 2026 Discover! Interactive
-- ╔══════════════════════════════════════════════════════════════╗
-- ║  foreman.card — read an identity tape                        ║
-- ╚══════════════════════════════════════════════════════════════╝
-- The front of a card tape-authenticator made (its init.lua has the format):
--
--   "TAUTH2\0" | issuedAt u32 | labelLen u16 | label | 64 hex HMAC-SHA256
--
-- The HMAC is under the secret that package keeps on THIS machine, so a card
-- is good only where it was made, and nothing here can make one. A copy of
-- the tape is as good as the tape. Loaded for one reading, then let go.

local card = {}

local MAGIC = "TAUTH2\0"
local MAX_LABEL, MAC_LEN = 200, 64

local function readN(drive, n)
  local parts, need = {}, n
  while need > 0 do
    local ok, s = pcall(drive.read, need)
    if not ok or type(s) ~= "string" or s == "" then break end
    parts[#parts + 1] = s
    need = need - #s
  end
  return table.concat(parts), n - need
end

local function readOne(drive, crypto, secret)
  local okR, ready = pcall(drive.isReady)
  if not okR or not ready then return nil end
  -- A tape that is playing is somebody's music, not a card held out.
  local okS, state = pcall(drive.getState)
  if okS and type(state) == "string" and state ~= "STOPPED" then return nil end
  local size = tonumber(drive.getSize()) or 0
  if size < #MAGIC + 6 + MAC_LEN then return nil end
  local before = -(tonumber(drive.seek(-size)) or 0)
  local head, got = readN(drive, #MAGIC + 6)
  local found
  if #head == #MAGIC + 6 and head:sub(1, #MAGIC) == MAGIC then
    local len = head:byte(#MAGIC + 5) | head:byte(#MAGIC + 6) << 8
    if len <= MAX_LABEL then
      local rest, more = readN(drive, len + MAC_LEN)
      got = got + more
      if #rest == len + MAC_LEN then
        local body, mac = head .. rest:sub(1, len), rest:sub(len + 1)
        found = {
          label = rest:sub(1, len):gsub("%c", " "),
          -- Which card it is: two with one label are still two.
          id = crypto.hash("foreman card\0" .. body .. mac),
          valid = secret ~= nil and crypto.ctEquals(crypto.hmac(secret, body), mac),
        }
      end
    end
  end
  drive.seek(before - got)                -- the tape is left where it was
  return found
end

--- Every card in the machine's drives.
--- @param d { component, crypto, secret = tape-authenticator's, or nil }
function card.all(d)
  local out = {}
  for addr in d.component.list("tape_drive") do
    local drive = d.component.proxy(addr)
    local ok, c = pcall(readOne, drive, d.crypto, d.secret)
    if ok and c then out[#out + 1] = c end
  end
  return out
end

return card
