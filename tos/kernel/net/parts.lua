-- SPDX-License-Identifier: GPL-3.0-or-later
-- Copyright (C) 2026 Discover! Interactive
-- ╔══════════════════════════════════════╗
-- ║  TOS Network - Answers in parts      ║
-- ║  A long text over several packets    ║
-- ╚══════════════════════════════════════╝
-- For scp (kernel.net.transfer) and rsh (kernel.net.remote), which load it
-- when they load. A packet is 8192 bytes, and a payload sealed for a TRUSTED
-- peer is written out twice on its way in, so what fits depends on what is
-- in it: about 4 KB of Lua source, 6 KB with a tier 2 data card. The asker
-- puts `req`, a number of its own, in its request. That says it takes parts,
-- and every part of the answer carries it back: without it the answer to a
-- command that timed out was taken for the answer to the next one. An asker
-- from before sends none, and gets one packet or a refusal it can read.
-- (test_net_long_answers.lua)

local parts = {}

local PART = 2000              -- characters a packet holds whatever they are
local MOST = 16                -- parts an answer may claim to have

function parts.newRequest() return math.random(1, 0x7FFFFFFF) end

--- Send `payload` to `addr`, its text payload[field] over as many packets as
--- it needs. `req` is what the asker sent.
-- @return true, or false and why ("Packet too large" for an older asker)
function parts.send(net, addr, msgType, payload, field, req)
  local protocol = require("kernel.net.protocol")
  local text = payload[field]
  local total = req ~= nil and math.max(1, math.ceil(#text / PART)) or 1
  for i = 1, total do
    local p = {}
    for k, v in pairs(payload) do p[k] = v end
    p.req = req
    if total > 1 then
      p.part, p.parts, p[field] = i, total, text:sub((i - 1) * PART + 1, i * PART)
    end
    local ok, err = net.send(addr, protocol.makePacket(msgType, p, { to = addr }))
    if not ok then return false, err end
  end
  return true
end

--- Listen for the answer to request `req` from `addr`. `callback(payload)`
--- runs once, with payload[field] whole.
-- @return number: the listener's id, for net.off
function parts.once(net, addr, msgType, field, req, callback)
  local got, done = {}, false
  return net.on(msgType, function(packet, from)
    if done or from ~= addr then return end
    local p = type(packet.payload) == "table" and packet.payload or {}
    if p.req ~= nil and p.req ~= req then return end      -- an earlier one's
    if p.parts ~= nil then
      if type(p.parts) ~= "number" or p.parts > MOST or type(p.part) ~= "number"
         or type(p[field]) ~= "string" then
        return
      end
      got[p.part] = p[field]
      for i = 1, p.parts do if not got[i] then return end end
      p[field] = table.concat(got, "", 1, p.parts)
    end
    done = true
    callback(p)
  end)
end

return parts
