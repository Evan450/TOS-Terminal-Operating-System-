-- SPDX-License-Identifier: GPL-3.0-or-later
-- Copyright (C) 2026 Discover! Interactive
-- ╔══════════════════════════════════════════════════════════════╗
-- ║  blockfs.repair - check and defragment a TBFS volume           ║
-- ╚══════════════════════════════════════════════════════════════╝
-- The two jobs that go through a whole volume while nothing has it mounted.
-- Loaded by blockfs.lua when one is asked for, with the driver's own
-- functions; see there for the layout. As pure as that is.

return function(blockfs, x)

local R = {}
local T_FREE, T_FILE, T_DIR, GONE, MOVING = x.T_FREE, x.T_FILE, x.T_DIR, x.GONE, x.MOVING
local N_DIRECT, ROOT_INODE, ppb = x.N_DIRECT, x.ROOT_INODE, x.ppb
local openVolume, writeSuper, batched = x.openVolume, x.writeSuper, x.batched
local readBlock, writeBlock, readInode, writeInode = x.readBlock, x.writeBlock, x.readInode, x.writeInode
local bitGet, bitSet, freeBlock, freeAll = x.bitGet, x.bitSet, x.freeBlock, x.freeAll
local noBlocks, walkBlocks = x.noBlocks, x.walkBlocks
local dirEntries, dirEdit, dirAdd = x.dirEntries, x.dirEdit, x.dirAdd

-- ============================================================
-- fsck — consistency check (+ optional repair of the free counts)
-- ============================================================

--- Check the volume. opts.repair = true rebuilds the block bitmap and
--- free count from what the inodes actually reference (the safe repair:
--- reachable blocks become the truth), puts the names right, and clears the
--- dirty flag.
--- Returns { ok, problems = {...}, repaired = bool }.
function R.check(drive, opts)
  opts = opts or {}
  local fs, err = openVolume(drive, opts)
  if not fs then return nil, err end
  -- opts.yield (a function) is called between inodes during the scan so
  -- a big fsck doesn't freeze other seats — but ONLY on a read-only
  -- check: a --repair rewrites the bitmap from the scan results, and a
  -- yield window there would let concurrent writes make the scan stale
  -- before it's applied. Repairs stay atomic. (defrag has NO yield hook
  -- for the same reason, deliberately — a torn snapshot is data loss.)
  local repair = opts.repair
  local yield = (not repair) and type(opts.yield) == "function"
    and opts.yield or nil
  local problems = {}
  local function problem(fmt, ...) problems[#problems + 1] = fmt:format(...) end
  local function emptied(n) n.type, n.flags = T_FREE, 0; noBlocks(n); writeInode(fs, n) end
  if repair then
    local okW, why = pcall(writeSuper, fs)
    if not okW then return { ok = false, problems = { "it cannot be repaired: " .. tostring(why) }, repaired = false } end
  end
  local used, shared = {}, 0            -- block → times referenced
  local function mark(b)
    if b < fs.dataStart or b >= fs.totalBlocks then
      problem("pointer out of range: %d", b); return
    end
    used[b] = (used[b] or 0) + 1
    if used[b] > 1 then shared = shared + 1; problem("block %d double-allocated", b) end
  end
  for ino = ROOT_INODE, fs.inodeCount - 1 do
    if yield then yield() end
    local n = readInode(fs, ino)
    if n.type == T_FILE and n.flags == GONE then
      --! No name leads to it, so nothing else can ever free it. A repair does,
      --! and leaves its blocks out of `used`, so they are free as well.
      problem("a file deleted while it was open still has its blocks")
      if repair then emptied(n)
      else walkBlocks(fs, n, function(b) mark(b) end) end
    elseif n.type == T_FILE or n.type == T_DIR then
      walkBlocks(fs, n, function(b) mark(b) end)
    end
  end
  -- Compare against the bitmap.
  local leaked, unmarked = 0, 0
  for b = fs.dataStart, fs.totalBlocks - 1 do
    local bit = bitGet(fs, b)
    if bit == 1 and not used[b] then leaked = leaked + 1 end
    if bit == 0 and used[b] then unmarked = unmarked + 1 end
  end
  if unmarked > 0 then problem("%d block(s) referenced but marked free", unmarked) end
  if leaked > 0 then problem("%d leaked block(s) (used-bit set, unreferenced)", leaked) end
  if not fs.clean then problem("volume was not cleanly unmounted") end

  if repair then
    -- Rebuild the bitmap from reachability: metadata + referenced blocks used.
    -- Batched: the whole bitmap lands in one write per sector, and only
    -- after every bit is decided -- a repair is not something to leave
    -- half-applied on the drive.
    local free = 0
    batched(fs, function()
      for b = 0, fs.dataStart - 1 do bitSet(fs, b, 1) end
      for b = fs.dataStart, fs.totalBlocks - 1 do
        if used[b] then bitSet(fs, b, 1) else bitSet(fs, b, 0); free = free + 1 end
      end
    end)
    fs.freeBlocks = free
  end
  used = nil

  --! And the names: only the blocks were looked at, so a volume whose names led
  --! nowhere, or two of them to one file, was "clean". After the bitmap,
  --! because writing a listing takes a block. (test_blockfs_power.lua)
  local seen = {}                       -- inode → the name that leads to it
  local function visit(num, path)
    local todo = { { num, path } }
    while #todo > 0 do
      if yield then yield() end
      local dir = table.remove(todo)
      local entries, whole = dirEntries(fs, readInode(fs, dir[1]))
      if not whole then problem("the listing of %s is damaged: names are missing from it", dir[2]) end
      local drop
      for _, e in ipairs(entries) do
        local name = (dir[2] == "/" and "" or dir[2]) .. "/" .. e.name
        local n = readInode(fs, e.inode)
        if n.type == T_FREE then
          problem("%s is a name with no file", name)
          drop = drop or {}; drop[e.off] = true
        elseif seen[e.inode] then
          problem("%s is a second name for %s", name, seen[e.inode])
          drop = drop or {}; drop[e.off] = true
        else
          seen[e.inode] = name
          if n.type == T_DIR then todo[#todo + 1] = { e.inode, name } end
          if repair and n.flags == MOVING then n.flags = 0; writeInode(fs, n) end
        end
      end
      if repair and (drop or not whole) then
        dirEdit(fs, dir[1], function(e) if not (drop and drop[e.off]) then return e.name, e.inode end end)
      end
    end
  end
  seen[ROOT_INODE] = "/"
  visit(ROOT_INODE, "/")

  -- What no name leads to. One that has nothing in it was being made when the
  -- power went; anything else gets a name, for a person to decide about.
  local lost, inner = {}, {}
  for ino = ROOT_INODE, fs.inodeCount - 1 do
    if not seen[ino] then
      local n = readInode(fs, ino)
      if n.type ~= T_FREE and n.flags ~= GONE then
        lost[#lost + 1] = n
        if n.type == T_DIR then
          for _, e in ipairs((dirEntries(fs, n))) do inner[e.inode] = true end
        end
      end
    end
  end
  for _, n in ipairs(lost) do
    if not inner[n.num] and not seen[n.num] then
      local what, name = n.type == T_DIR and "a folder" or "a file", "lost-" .. n.num
      if n.size == 0 and n.blocks == 0 then
        problem("%s that was being made when the power went", what)
        if repair then emptied(n) end
      elseif repair and dirAdd(fs, readInode(fs, ROOT_INODE), name, n.num) then
        problem("%s without a name (%d bytes) is now /%s", what, n.size, name)
      else
        problem("%s without a name (%d bytes)", what, n.size)
      end
      seen[n.num] = "/" .. name
      if n.type == T_DIR then visit(n.num, "/" .. name) end
    end
  end

  if repair and shared > 0 then
    problem("a repair cannot tell whose a shared block is: copy the files off and format")
  end
  if repair then fs.clean = true; writeSuper(fs) end
  return { ok = (#problems == 0), problems = problems, repaired = repair and true or false,
           leaked = leaked, referenced = fs.totalBlocks - fs.dataStart - fs.freeBlocks }
end

-- ============================================================
-- Defragmentation
-- ============================================================

--- Write a copy of a node's blocks at `start`, its pointer blocks first and
--- its data after them in one run, and turn the inode to it.
--! The order is what makes it safe: the copy is whole, and marked used, before
--! the one sector write that makes it the file; the old blocks go after.
local function relocate(fs, node, start, tables)
  local old = { blocks = node.blocks, direct = node.direct, indirect = node.indirect, double = node.double }
  local nextTable, nextData = start, start + tables
  batched(fs, function()
    for b = start, start + node.blocks - 1 do bitSet(fs, b, 1) end
  end)
  fs.freeBlocks = fs.freeBlocks - node.blocks
  local function data(p)
    if p == 0 then return 0 end
    writeBlock(fs, nextData, readBlock(fs, p, false))
    nextData = nextData + 1
    return nextData - 1
  end
  local function pointers(p, depth)
    if p == 0 then return 0 end
    local at, sector, out = nextTable, readBlock(fs, p), {}
    nextTable = nextTable + 1
    for i = 1, ppb(fs) do
      local q = string.unpack("<I4", sector, i * 4 - 3)
      out[i] = string.pack("<I4", depth > 1 and pointers(q, depth - 1) or depth == 1 and data(q))
    end
    writeBlock(fs, at, table.concat(out))
    return at
  end
  node.direct = {}
  for i = 1, N_DIRECT do node.direct[i] = data(old.direct[i]) end
  node.indirect, node.double = pointers(old.indirect, 1), pointers(old.double, 2)
  writeInode(fs, node)
  freeAll(fs, old)
end

--- The first run of `n` free blocks; or nil, and where the window of `n` with
--- the fewest used blocks in it starts, and how many those are.
local function findRun(fs, n)
  local map, inWindow, least, at = {}, 0, nil, nil
  for i = 0, fs.bitmapBlocks - 1 do map[i + 1] = readBlock(fs, fs.bitmapStart + i) end
  map = table.concat(map)
  local function bit(b) return (map:byte((b >> 3) + 1) >> (b & 7)) & 1 end
  for b = fs.dataStart, fs.totalBlocks - 1 do
    inWindow = inWindow + bit(b)
    local s = b - n + 1
    if s >= fs.dataStart then
      if inWindow == 0 then return s end
      if not least or inWindow < least then least, at = inWindow, s end
      inWindow = inWindow - bit(s)
    end
  end
  return nil, at, least
end

--- Move every block that is in the window [from, to] to a free one outside it.
--- As in relocate(): the copies first, then the sector that points to them.
local function clearWindow(fs, from, to)
  local spare, old = fs.totalBlocks, {}
  local function moved(p)
    if p < from or p > to then return p end
    repeat
      spare = spare - 1
      if spare < fs.dataStart then error("no free block left", 0) end
    until (spare < from or spare > to) and bitGet(fs, spare) == 0
    bitSet(fs, spare, 1); fs.freeBlocks = fs.freeBlocks - 1
    writeBlock(fs, spare, readBlock(fs, p, false))
    old[#old + 1] = p
    return spare
  end
  local function pointers(p, depth)
    if p == 0 then return end
    local sector, out, was = readBlock(fs, p), {}, #old
    batched(fs, function()
      for i = 1, ppb(fs) do
        out[i] = string.pack("<I4", moved((string.unpack("<I4", sector, i * 4 - 3))))
      end
    end)
    if #old > was then writeBlock(fs, p, table.concat(out)) end
    if depth > 1 then
      for i = 1, #out do pointers(string.unpack("<I4", out[i]), depth - 1) end
    end
  end
  for ino = ROOT_INODE, fs.inodeCount - 1 do
    local n = readInode(fs, ino)
    if n.type ~= T_FREE then
      local was = #old
      batched(fs, function()
        for i = 1, N_DIRECT do n.direct[i] = moved(n.direct[i]) end
        n.indirect, n.double = moved(n.indirect), moved(n.double)
      end)
      if #old > was then writeInode(fs, n) end
      pointers(n.indirect, 1); pointers(n.double, 2)
    end
  end
  batched(fs, function() for _, b in ipairs(old) do freeBlock(fs, b) end end)
end

--- Make every file's data blocks one run, so the simulated head stops
--- seeking. opts.now for timestamps. Returns { moved = <blocks>, before,
--- after, left = files still in pieces } (before and after are
--- fragmentation ratios). Manual; the `drive` command also calls this
--- automatically when stats().fragmentation crosses a threshold.
---
--! It used to read every file into memory, mark the whole drive free, and
--! write it all back. The power going anywhere in that lost everything on
--! the volume (35 files of 35 in test_blockfs_power.lua), and a machine with
--! less memory than the drive has files could not do it at all. Now one file
--! is copied at a time to a free run, and is where it was until the copy is
--! whole. It needs as much free room as the largest file it moves.
function R.defrag(drive, opts)
  opts = opts or {}
  local before = blockfs.stats(drive, opts)
  if not before then return nil, "not a TBFS volume" end
  local moved, left = 0, 0
  local ok, why = pcall(function()
    local fs = openVolume(drive, opts)
    --! It believes the bitmap, which is only right on a volume that was let go of.
    if not fs.clean then
      R.check(drive, { repair = true })
      local again = R.check(drive, opts)
      if not again.ok then error("the volume is damaged: " .. tostring(again.problems[1]), 0) end
      fs = openVolume(drive, opts)
    end
    fs.clean = false; writeSuper(fs)
    -- Making room for one file can break up another, so: again, while it helps.
    for _ = 1, 4 do
      local was = left
      left = 0
      for ino = ROOT_INODE, fs.inodeCount - 1 do
        local n = readInode(fs, ino)
        if n.type == T_FILE or n.type == T_DIR then
          local prev, broken, tables, count = nil, false, 0, 0
          walkBlocks(fs, n, function(b, kind)
            count = count + 1
            if kind == "meta" then tables = tables + 1
            else broken = broken or (prev ~= nil and b ~= prev + 1); prev = b end
          end)
          if broken then
            n.blocks = count
            local at, window
            if count <= fs.freeBlocks then at, window = findRun(fs, count) end
            if not at and window then
              clearWindow(fs, window, window + count - 1)
              at, n = window, readInode(fs, ino)      -- its own blocks may have been in it
              n.blocks = count
            end
            if at then relocate(fs, n, at, tables); moved = moved + count
            else left = left + 1 end
          end
        end
      end
      local s = blockfs.stats(drive, opts)
      if s.fragJumps == 0 or left > 0 and left == was then break end
    end
    fs.clean = true; writeSuper(fs)
  end)
  if not ok then return nil, tostring(why) end
  local after = blockfs.stats(drive, opts)
  return { moved = moved, before = before.fragmentation, left = left,
           after = after and after.fragmentation or 0 }
end

return R
end
