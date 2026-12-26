-- SPDX-License-Identifier: GPL-3.0-or-later
-- Copyright (C) 2026 Discover! Interactive
-- ╔══════════════════════════════════════════════════════════════╗
-- ║  stock — PURE inventory aggregation (no component, no I/O)   ║
-- ║                                                              ║
-- ║  Value-in/value-out so the interesting half unit-tests        ║
-- ║  off-box (test_stock.lua) while init.lua keeps only hardware  ║
-- ║  scanning, drawing and input. The pkg sandbox resolves this   ║
-- ║  through the /usr/modules user-lib root: require("stock.stock")║
-- ╚══════════════════════════════════════════════════════════════╝

local S = {}

-- ============================================================
-- Aggregation
-- ============================================================
--- Total a flat list of stack readings into one row per distinct item.
--
-- Input: array of { key, id, label, count, side, sideName, slot, max }
--        (one entry per occupied SLOT, as inv.stacks() returns, with the
--        side folded in by the caller).
-- Output: array of { key, id, label, total, stacks, sides = {name,…} },
--        sorted by total descending then label ascending.
--
--! Identity is `key` (registry name + damage), NOT the label. Two mods
--! can both ship a "Copper Ingot", and an anvil can rename any item —
--! keying on the display name silently merges different items and splits
--! identical ones, which is the one thing a stock count must never do.
--! The label is carried for DISPLAY only, and the first one seen wins so
--! the reading stays stable between refreshes.
function S.aggregate(readings)
  local byKey, order = {}, {}
  for _, r in ipairs(readings or {}) do
    if type(r) == "table" and r.key and (tonumber(r.count) or 0) > 0 then
      local row = byKey[r.key]
      if not row then
        row = {
          key = r.key, id = r.id, label = r.label or r.id or "?",
          total = 0, stacks = 0, sides = {}, _sideSeen = {},
          max = tonumber(r.max),     -- what it stacks to: 16 for ender pearls
        }
        byKey[r.key] = row
        order[#order + 1] = row
      end
      row.total  = row.total + (tonumber(r.count) or 0)
      row.stacks = row.stacks + 1
      local sn = r.sideName
      if sn and not row._sideSeen[sn] then
        row._sideSeen[sn] = true
        row.sides[#row.sides + 1] = sn
      end
    end
  end
  for _, row in ipairs(order) do
    row._sideSeen = nil
    table.sort(row.sides)
  end
  table.sort(order, function(a, b)
    if a.total ~= b.total then return a.total > b.total end
    return (a.label or "") < (b.label or "")
  end)
  return order
end

-- ============================================================
-- Low-stock watches
-- ============================================================
--- Apply watch thresholds to an aggregated list.
--
-- `watches` is a map of key -> minimum. Rows gain `.min` and `.low`.
-- A watched item that is entirely ABSENT still has to appear, or the
-- monitor answers "you have plenty of everything" the moment a bin hits
-- zero — which is precisely when it should be shouting. Missing watched
-- items are synthesized at total 0 and sort to the top.
function S.applyWatches(rows, watches, labels)
  rows = rows or {}
  watches = watches or {}
  labels = labels or {}
  local seen = {}
  for _, row in ipairs(rows) do
    seen[row.key] = true
    local min = tonumber(watches[row.key])
    if min then
      row.min = min
      row.low = row.total < min
    end
  end
  local missing = {}
  for key, min in pairs(watches) do
    if not seen[key] and tonumber(min) then
      missing[#missing + 1] = {
        key = key, id = key:match("^(.-)#") or key,
        label = labels[key] or key:match("^(.-)#") or key,
        total = 0, stacks = 0, sides = {},
        min = tonumber(min), low = true, absent = true,
      }
    end
  end
  table.sort(missing, function(a, b) return (a.label or "") < (b.label or "") end)
  local out = {}
  for _, r in ipairs(missing) do out[#out + 1] = r end
  for _, r in ipairs(rows) do out[#out + 1] = r end
  return out
end

--- Just the rows below their threshold, worst deficit first — "what do I
--- need to go make?" is a different question from "what do I have".
function S.lowStock(rows)
  local out = {}
  for _, row in ipairs(rows or {}) do
    if row.low then out[#out + 1] = row end
  end
  table.sort(out, function(a, b)
    local da = (a.min or 0) - (a.total or 0)
    local db = (b.min or 0) - (b.total or 0)
    if da ~= db then return da > db end
    return (a.label or "") < (b.label or "")
  end)
  return out
end

-- ============================================================
-- Filtering + display
-- ============================================================
--- Case-insensitive substring filter over label AND registry id: an
--- operator hunting for an item will type either the name they see or
--- the one the mod uses, and shouldn't have to know which is which.
function S.filter(rows, query)
  if not query or query == "" then return rows or {} end
  local q = tostring(query):lower()
  local out = {}
  for _, row in ipairs(rows or {}) do
    local label = tostring(row.label or ""):lower()
    local id    = tostring(row.id or ""):lower()
    if label:find(q, 1, true) or id:find(q, 1, true) then
      out[#out + 1] = row
    end
  end
  return out
end

--- Human-readable count. Big warehouses reach numbers that do not fit a
--- column, and "12.4k" beats a truncated "12403" that reads as 1240.
function S.fmtCount(n)
  n = tonumber(n) or 0
  if n < 10000 then return tostring(math.floor(n)) end
  if n < 1000000 then return string.format("%.1fk", n / 1000) end
  return string.format("%.1fM", n / 1000000)
end

--- Stacks-and-remainder, the unit a player actually thinks in.
--- 130 items at 64/stack = "2s+2".
function S.fmtStacks(count, maxStack)
  count = tonumber(count) or 0
  maxStack = tonumber(maxStack) or 64
  if maxStack < 1 then maxStack = 64 end
  if count < maxStack then return tostring(math.floor(count)) end
  local s = math.floor(count / maxStack)
  local r = math.floor(count % maxStack)
  if r == 0 then return s .. "s" end
  return s .. "s+" .. r
end

--- A total across every row — the one-line "how full is this base".
function S.totals(rows)
  local items, distinct, slots = 0, 0, 0
  for _, row in ipairs(rows or {}) do
    if not row.absent then
      items = items + (row.total or 0)
      slots = slots + (row.stacks or 0)
      distinct = distinct + 1
    end
  end
  return { items = items, distinct = distinct, slots = slots }
end

-- ============================================================
-- The number prompt
--- One key at a number prompt. It opens showing the current value, and the
--- first digit REPLACES that rather than landing after it: typing 50 over a
--- shown 64 used to set a threshold of 6450, with no sign anything was wrong.
--- Backspace means the value is being edited, so digits append from there.
--- Returns the new text and whether it is still untouched. Nine digits are
--- plenty, and twenty are no whole number any more: saving that raised.
function S.numberKey(buf, fresh, k)
  if not fresh and #buf >= 9 and k and k:match("^%d$") then return buf, false end
  if k == "back" then return buf:sub(1, -2), false end
  if k and k:match("^%d$") then return (fresh and "" or buf) .. k, false end
  return buf, fresh
end

-- Watch persistence (pure encode/decode; init.lua does the file I/O)
-- ============================================================
--- Watches are stored as plain lines so the file stays hand-editable and
--- can never be anything but data:  <key>\t<min>\t<label>
--- Deliberately not a Lua table literal — this file is written by a
--- program and read back by it, and a config that is code is a config
--- that can be made to run.
function S.encodeWatches(watches, labels)
  local keys = {}
  for k in pairs(watches or {}) do keys[#keys + 1] = k end
  table.sort(keys)
  local lines = {}
  for _, k in ipairs(keys) do
    local min = tonumber(watches[k])
    if min and not tostring(k):find("[\t\n\r]") then
      lines[#lines + 1] = string.format("%s\t%d\t%s",
        k, math.floor(min), tostring((labels or {})[k] or ""))
    end
  end
  return table.concat(lines, "\n")
end

function S.decodeWatches(text)
  local watches, labels = {}, {}
  for line in tostring(text or ""):gmatch("[^\n]+") do
    local key, min, label = line:match("^([^\t]+)\t(%-?%d+)\t?(.*)$")
    if key and min then
      local n = tonumber(min)
      if n and n >= 0 then
        watches[key] = n
        if label and label ~= "" then labels[key] = label end
      end
    end
  end
  return watches, labels
end

-- ============================================================
-- Where the list lives
-- ============================================================
--! /etc is a protected path, closed above the permission model, so this
--! file has to be on securefs's WRITE_PROTECTED_EXEMPT list. It was not until
--! 2026-10-31, so no threshold was ever saved on a real machine, and the
--! refusal went unseen (see saveWatches). An admin can write it and anyone
--! can read it, which is what a base-wide alarm level wants.
S.WATCH_FILE = "/etc/stock-watch.cfg"

--- Thresholds and labels, through the caller's own `fs`. prefab reads the
--- list through this too, so there is one idea of where it is. A list that is
--- there and cannot be read is empty as well, with the reason third.
function S.readWatches(fs)
  if not (fs and fs.exists and fs.readFile) or not fs.exists(S.WATCH_FILE) then return {}, {} end
  local ok, data, why = pcall(fs.readFile, S.WATCH_FILE)
  if not ok or not data then return {}, {}, tostring(ok and why or data or "no answer") end
  return S.decodeWatches(data)
end

--- Save the list. Returns true, or false and why.
--! Through the CALLER's session, so someone who may not write it is refused
--! and told. fs.writeFile refuses by RETURNING false and a reason, not by
--! throwing, so pcall alone calls a refused write a success: that is how this
--! said "saved" on every machine it ever ran on.
function S.saveWatches(fs, watches, labels)
  if not (fs and fs.writeFile) then return false, "no filesystem access" end
  local ok, done, why = pcall(fs.writeFile, S.WATCH_FILE, S.encodeWatches(watches, labels))
  if not ok then return false, tostring(done) end
  if done == false or done == nil then return false, tostring(why or "the write was refused") end
  return true
end

--- Set the threshold of one item, or take it off (`min` nil). Returns the list
--- as it is now with its labels, or nil and why.
--! The list is read again for it. Each open monitor kept the one it had read
--! at its start and saved all of that, so of two at two screens the last to
--! press W took back every threshold set at the other. (test_stock_screen.lua)
function S.changeWatch(fs, key, min, label)
  local watches, labels, why = S.readWatches(fs)
  if why then return nil, S.WATCH_FILE .. " cannot be read: " .. why end
  watches[key], labels[key] = min, min and label or nil
  local ok, sErr = S.saveWatches(fs, watches, labels)
  if not ok then return nil, sErr end
  return watches, labels
end

return S
