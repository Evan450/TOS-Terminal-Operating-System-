-- SPDX-License-Identifier: GPL-3.0-or-later
-- Copyright (C) 2026 Discover! Interactive
-- ╔══════════════════════════════════════════════════════════════╗
-- ║  TBFS - TOS Block File System (driver for UNMANAGED drives)    ║
-- ║                                                                ║
-- ║  OpenComputers drives come in two flavours. A *managed* disk   ║
-- ║  is a `filesystem` component: it hands you open/read/write/     ║
-- ║  list already. An *unmanaged* disk is a raw `drive` component:  ║
-- ║  readSector/writeSector/getSectorSize/getCapacity and nothing  ║
-- ║  else - no files, no directories. To use one for storage you   ║
-- ║  must lay a filesystem down on the bare sectors yourself.      ║
-- ║                                                                 ║
-- ║  This library IS that filesystem. Given a raw drive proxy it   ║
-- ║  formats, checks, defragments, and - the payoff - returns a     ║
-- ║  proxy that speaks the EXACT managed-filesystem interface TOS   ║
-- ║  already mounts (exists/isDirectory/list/makeDirectory/remove/  ║
-- ║  rename/size/lastModified/open/read/write/close/seek/           ║
-- ║  spaceTotal/spaceUsed/getLabel/setLabel/isReadOnly). So once    ║
-- ║  mounted, securefs, the panels browser, cp, everything works    ║
-- ║  on it unmodified.                                              ║
-- ║                                                                 ║
-- ║  It is PURE: the only thing it touches is the drive proxy you   ║
-- ║  pass in (readSector/writeSector/getSectorSize/getCapacity),    ║
-- ║  so it unit-tests off-box against a table-backed fake drive.    ║
-- ║                                                                 ║
-- ║  ── On-disk layout (TBFS v1) ──                                 ║
-- ║    block 0            superblock                                ║
-- ║    bitmap region      1 bit per block (free/used)              ║
-- ║    inode region       fixed inode table                        ║
-- ║    data region        file + directory blocks                  ║
-- ║  A block is one sector. Files map logical→physical blocks via   ║
-- ║  8 direct + 1 single-indirect + 1 double-indirect pointer, so   ║
-- ║  a single file scales into the megabytes. Directories are just  ║
-- ║  files whose data is a list of {name, inode} entries.          ║
-- ╚══════════════════════════════════════════════════════════════╝

local blockfs = {}
blockfs._VERSION = "1.2.3"

local MAGIC        = "TBFS"
local FMT_VERSION  = 1
local INODE_SIZE   = 64          -- bytes per inode record
local N_DIRECT     = 8           -- direct block pointers in an inode
local T_FREE, T_FILE, T_DIR = 0, 1, 2
local NAME_MAX     = 48          -- longest directory-entry name
local ROOT_INODE   = 1           -- inode 0 is reserved (== "nil pointer")

-- ============================================================
-- Low-level drive I/O (whole-block reads/writes)
-- ============================================================
-- The drive proxy is the OC unmanaged `drive` component (readSector/
-- writeSector are 1-indexed in OC). We wrap it so the rest of the code
-- speaks in 0-indexed block numbers and never worries about padding.

local function driveGeom(drive)
  local ss = drive.getSectorSize and drive.getSectorSize() or 512
  local cap = drive.getCapacity and drive.getCapacity() or (ss * 1024)
  ss = math.max(64, math.floor(ss))
  local blocks = math.floor(cap / ss)
  return ss, blocks
end

-- Read block b (0-indexed) as an ss-byte string.
-- ============================================================
-- Block cache
-- ============================================================
--! MEASURED, not guessed. Writing one 8 KB file cost 219 sector reads
--! for 16 blocks of data, and TWO sectors were 89% of them: the file's
--! inode block, re-read 144 times, and the allocation bitmap, re-read 50
--! times. Both are read-modify-write per operation -- bitGet/bitSet
--! re-read the same bitmap sector for every single bit tested, and one
--! bitmap sector covers ss*8 blocks, so a scan can re-read one sector
--! thousands of times.
--!
--! WRITE-THROUGH, never write-back. The cached copy is updated at the
--! moment the drive is, so a machine that stops mid-operation -- which
--! here means someone broke the computer block -- never loses data a
--! caller was told had been written. Write-back would be faster again
--! and is the wrong trade on hardware that can vanish mid-write.
--!
--! Four slots: the hot set is one inode, one bitmap and one directory block.
--!
--! Safe only because of two facts about this file: every write goes
--! through writeBlock (the single writeSector call), and the only read
--! that bypasses readBlock is the superblock at mount time, before an fs
--! handle exists. If either stops being true, this becomes a corruption
--! bug rather than a speedup.
local CACHE_SLOTS = 4

--! MEASURED AGAIN with the cache in (2026-09-06): reads were fixed, WRITES
--! were not. A 64 KB file cost 384 sector writes for 128 blocks -- the
--! data, plus the bitmap sector rewritten per BIT and the pointer block
--! rewritten per POINTER -- and each block was read before being written
--! to keep bytes a fresh block does not have. Three changes, and
--! write-through survives all of them (test_blockfs_perf.lua):
--!  1. Bitmap/pointer writes are COALESCED PER OPERATION: inside a batch
--!     they update the cache, pinned, and are written once when the
--!     outermost batch closes -- before the caller hears "written". Data
--!     blocks are never deferred. A crash mid-batch leaves data the
--!     bitmap still calls free and no inode referencing it. Drive order:
--!     data, bitmap+pointers, inode, superblock.
--!  2. A block fully overwritten or just allocated is NOT read first.
--!  3. File data stays OUT of the 4-slot cache (it streamed 128 blocks
--!     through and evicted the inode/bitmap every time); directory data
--!     is metadata and stays cached.
local function cachePut(fs, b, data, pin)
  local c = fs.cache
  if not c then return end
  local e = c.map[b]
  c.tick = c.tick + 1
  if e then
    e.data, e.used = data, c.tick
    if pin then e.dirty = true end
    return
  end
  if c.n >= CACHE_SLOTS then
    -- Evict the least recently used CLEAN entry. A dirty (pinned) entry
    -- is a write the drive has not seen yet; it cannot be dropped.
    local oldest, oldestUsed
    for blk, ent in pairs(c.map) do
      if not ent.dirty and (not oldestUsed or ent.used < oldestUsed) then
        oldest, oldestUsed = blk, ent.used
      end
    end
    if oldest then c.map[oldest] = nil; c.n = c.n - 1 end
  end
  c.map[b] = { data = data, used = c.tick, dirty = pin or nil }
  c.n = c.n + 1
end

-- Read block b (0-indexed) as an ss-byte string. `cacheable = false`
-- reads around the cache (file data): the bytes come back but are not
-- kept, so they cannot evict the metadata the cache is for.
local function readBlock(fs, b, cacheable)
  if b < 0 or b >= fs.totalBlocks then
    error("readBlock out of range: " .. tostring(b), 2)
  end
  local c = fs.cache
  if c then
    local e = c.map[b]
    if e then c.tick = c.tick + 1; e.used = c.tick; return e.data end
  end
  local s = fs.drive.readSector(b + 1)          -- OC sectors are 1-indexed
  if type(s) ~= "string" then s = "" end
  if #s < fs.ss then s = s .. string.rep("\0", fs.ss - #s) end
  s = s:sub(1, fs.ss)
  if cacheable ~= false then cachePut(fs, b, s) end
  return s
end

--! A locked drive answers nil and "drive is read only", it does not raise. The
--! answer was dropped, so a file saved to one was "saved" and never was.
local function toDrive(fs, b, data)
  local _, why = fs.drive.writeSector(b + 1, data)
  if why then error(why, 0) end
end

-- Write every deferred (dirty) cache entry to the drive, lowest block
-- first, and unpin it. Called when the outermost batch closes.
local function flushDeferred(fs)
  local c = fs.cache
  if not c or not c.dirtyCount or c.dirtyCount == 0 then return end
  local blks = {}
  for blk, ent in pairs(c.map) do
    if ent.dirty then blks[#blks + 1] = blk end
  end
  table.sort(blks)
  for _, blk in ipairs(blks) do
    local ent = c.map[blk]
    toDrive(fs, blk, ent.data)
    ent.dirty = nil
  end
  c.dirtyCount = 0
end

-- Batching (see the cache note). Nestable; only the outermost close
-- flushes. A batch left open is metadata the drive never receives.
--! So `fn` runs in a pcall: an error in here (out of memory) left the batch
--! open for good, and no bitmap write after it reached the drive.
local function batched(fs, fn)
  fs.batchDepth = (fs.batchDepth or 0) + 1
  local ok, a, b = pcall(fn)
  fs.batchDepth = fs.batchDepth - 1
  if fs.batchDepth <= 0 then fs.batchDepth = 0; flushDeferred(fs) end
  if not ok then error(a, 0) end
  return a, b
end

-- Write an ss-byte block (data is padded/truncated to the sector).
-- `defer` is honoured only inside a batch and only when a cache exists;
-- otherwise this is the plain write-through it always was.
local function writeBlock(fs, b, data, defer)
  if b < 0 or b >= fs.totalBlocks then
    error("writeBlock out of range: " .. tostring(b), 2)
  end
  if #data < fs.ss then data = data .. string.rep("\0", fs.ss - #data)
  elseif #data > fs.ss then data = data:sub(1, fs.ss) end
  local c = fs.cache
  if defer and c and (fs.batchDepth or 0) > 0 then
    local wasDirty = c.map[b] and c.map[b].dirty
    cachePut(fs, b, data, true)
    if not wasDirty then c.dirtyCount = (c.dirtyCount or 0) + 1 end
    return
  end
  toDrive(fs, b, data)
  --! Through, not back: the drive already has it before the cache does.
  -- Metadata and already-cached blocks are kept; other data blocks stay
  -- out (see readBlock). A dirty entry superseded here is now on the
  -- drive, so unpin it.
  if c and (b < fs.dataStart or (c.map[b] ~= nil)) then
    local e = c.map[b]
    if e and e.dirty then e.dirty = nil; c.dirtyCount = c.dirtyCount - 1 end
    cachePut(fs, b, data)
  end
end

-- ============================================================
-- Superblock
-- ============================================================

-- Superblock layout. bootStart/bootBlocks describe an optional CONTIGUOUS
-- boot region (super | bitmap | inodes | BOOT | data) holding a stage-2
-- boot blob — this is what lets an unmanaged drive be BOOTABLE: the
-- tiny EEPROM reads this contiguous run and runs it (no in-EEPROM TBFS
-- parser needed). bootBlocks == 0 means a normal, non-bootable volume.
local function packSuper(sb)
  local label = (sb.label or ""):sub(1, 32)
  return string.pack("<c4 I1 I2 I4 I4 I4 I4 I4 I4 I4 I4 I4 I4 I1 s2",
    MAGIC, FMT_VERSION, sb.ss, sb.totalBlocks,
    sb.bitmapStart, sb.bitmapBlocks,
    sb.inodeStart, sb.inodeCount, sb.inodeBlocks,
    sb.bootStart or 0, sb.bootBlocks or 0,
    sb.dataStart, sb.freeBlocks, sb.clean and 1 or 0, label)
end

local function unpackSuper(raw)
  local ok, magic, ver, ss, tb, bmS, bmB, inS, inC, inB, btS, btB, dS, fb, clean, label =
    pcall(string.unpack, "<c4 I1 I2 I4 I4 I4 I4 I4 I4 I4 I4 I4 I4 I1 s2", raw)
  if not ok or magic ~= MAGIC then return nil, "not a TBFS volume" end
  if ver ~= FMT_VERSION then return nil, "unsupported TBFS version " .. tostring(ver) end
  return {
    ss = ss, totalBlocks = tb, bitmapStart = bmS, bitmapBlocks = bmB,
    inodeStart = inS, inodeCount = inC, inodeBlocks = inB,
    bootStart = btS, bootBlocks = btB,
    dataStart = dS, freeBlocks = fb, clean = (clean == 1), label = label,
  }
end

local function writeSuper(fs)
  writeBlock(fs, 0, packSuper({
    ss = fs.ss, totalBlocks = fs.totalBlocks,
    bitmapStart = fs.bitmapStart, bitmapBlocks = fs.bitmapBlocks,
    inodeStart = fs.inodeStart, inodeCount = fs.inodeCount,
    inodeBlocks = fs.inodeBlocks, bootStart = fs.bootStart, bootBlocks = fs.bootBlocks,
    dataStart = fs.dataStart, freeBlocks = fs.freeBlocks, clean = fs.clean, label = fs.label,
  }))
  fs.superDirty = false
end

-- The superblock only changes when the free count does (allocBlock /
-- freeBlock set the flag). A write that lands inside blocks a file already
-- owns -- every small append -- used to rewrite it anyway.
local function writeSuperIfDirty(fs)
  if fs.superDirty then writeSuper(fs) end
end

-- ============================================================
-- Block bitmap (1 bit per block; bit set == used)
-- ============================================================

local function bitmapByte(fs, blk)
  local bitIndex = blk
  local byteIndex = bitIndex >> 3
  local blkOfBitmap = fs.bitmapStart + (byteIndex // fs.ss)
  local offInBlk = byteIndex % fs.ss
  return blkOfBitmap, offInBlk, (bitIndex & 7)
end

local function bitGet(fs, blk)
  local bb, off, bit = bitmapByte(fs, blk)
  local sector = readBlock(fs, bb)
  local byte = sector:byte(off + 1) or 0
  return (byte >> bit) & 1
end

local function bitSet(fs, blk, val)
  local bb, off, bit = bitmapByte(fs, blk)
  local sector = readBlock(fs, bb)
  local byte = sector:byte(off + 1) or 0
  if val == 1 then byte = byte | (1 << bit) else byte = byte & (~(1 << bit) & 0xFF) end
  writeBlock(fs, bb, sector:sub(1, off) .. string.char(byte) .. sector:sub(off + 2), true)
end

-- Layout-aware allocation: prefer `near`+1 (keep a file's blocks
-- contiguous → the simulated head doesn't seek), else the nearest free
-- block scanning outward from the last-served cursor. Marks it used,
-- decrements the free count, and returns the block number (or nil).
local function allocBlock(fs, near)
  if fs.freeBlocks <= 0 then return nil end
  local first, last = fs.dataStart, fs.totalBlocks - 1
  local function tryTake(b)
    if b >= first and b <= last and bitGet(fs, b) == 0 then
      bitSet(fs, b, 1); fs.freeBlocks = fs.freeBlocks - 1; fs.allocHint = b
      fs.superDirty = true                     -- the free count moved
      return b
    end
    return nil
  end
  if near and tryTake(near + 1) then return near + 1 end
  local start = fs.allocHint or first
  for b = start, last do local t = tryTake(b); if t then return t end end
  for b = first, start - 1 do local t = tryTake(b); if t then return t end end
  return nil
end

local function freeBlock(fs, b)
  if b == 0 then return end
  if bitGet(fs, b) == 1 then
    bitSet(fs, b, 0); fs.freeBlocks = fs.freeBlocks + 1
    fs.superDirty = true
  end
end

-- ============================================================
-- Inodes
-- ============================================================
-- Record: type(1) flags(1) size(4) mtime(4) blocks(4) direct[8]*4
--         indirect(4) doubleIndirect(4)  = 1+1+4+4+4+32+4+4 = 54, pad 64.

local function inodeLoc(fs, ino)
  local perBlock = fs.ss // INODE_SIZE
  local idx = ino                      -- inode 0 reserved; array is dense
  local blk = fs.inodeStart + (idx // perBlock)
  local off = (idx % perBlock) * INODE_SIZE
  return blk, off
end

local function readInode(fs, ino)
  local blk, off = inodeLoc(fs, ino)
  local sector = readBlock(fs, blk)
  local rec = sector:sub(off + 1, off + INODE_SIZE)
  local t, flags, size, mtime, blocks = string.unpack("<I1 I1 I4 I4 I4", rec)
  local direct = {}
  local p = 15                          -- byte offset after the 14-byte header
  for i = 1, N_DIRECT do
    direct[i] = string.unpack("<I4", rec, p); p = p + 4
  end
  local indirect = string.unpack("<I4", rec, p); p = p + 4
  local double = string.unpack("<I4", rec, p)
  return { num = ino, type = t, flags = flags, size = size, mtime = mtime,
           blocks = blocks, direct = direct, indirect = indirect, double = double }
end

local function writeInode(fs, node)
  local parts = { string.pack("<I1 I1 I4 I4 I4",
    node.type, node.flags or 0, node.size or 0, node.mtime or 0, node.blocks or 0) }
  for i = 1, N_DIRECT do parts[#parts + 1] = string.pack("<I4", node.direct[i] or 0) end
  parts[#parts + 1] = string.pack("<I4", node.indirect or 0)
  parts[#parts + 1] = string.pack("<I4", node.double or 0)
  local rec = table.concat(parts)
  rec = rec .. string.rep("\0", INODE_SIZE - #rec)
  local blk, off = inodeLoc(fs, node.num)
  local sector = readBlock(fs, blk)
  writeBlock(fs, blk, sector:sub(1, off) .. rec:sub(1, INODE_SIZE) .. sector:sub(off + INODE_SIZE + 1))
end

local function noBlocks(node)
  node.blocks, node.size, node.indirect, node.double = 0, 0, 0, 0
  node.direct = {}
  for i = 1, N_DIRECT do node.direct[i] = 0 end
end

local function allocInode(fs, itype)
  for ino = ROOT_INODE, fs.inodeCount - 1 do
    local n = readInode(fs, ino)
    if n.type == T_FREE then
      local fresh = { num = ino, type = itype, flags = 0, mtime = fs.now() }
      noBlocks(fresh)
      writeInode(fs, fresh)
      return fresh
    end
  end
  return nil
end

-- ============================================================
-- Logical → physical block mapping (direct / indirect / double)
-- ============================================================
local function ppb(fs) return fs.ss // 4 end     -- pointers per block

local function readPtr(fs, blk, slot)
  local sector = readBlock(fs, blk)
  return (string.unpack("<I4", sector, slot * 4 + 1))
end
local function writePtr(fs, blk, slot, val)
  local sector = readBlock(fs, blk)
  local at = slot * 4
  writeBlock(fs, blk, sector:sub(1, at) .. string.pack("<I4", val) .. sector:sub(at + 5), true)
end

--! Journal for writeData's mapping pass: a failed write undoes every
--! allocation + link newest-first (no leaked blocks; test_blockfs_enospc).
local function jot(fs, op, a, b)
  local j = fs.journal
  if j then j[#j + 1] = { op, a, b } end
end

-- Physical block backing logical file-block `li`; when `alloc`, grows
-- the file (allocating indirect blocks as needed) and keeps blocks near
-- each other for a defrag-friendly, seek-cheap layout. Returns block#|nil,
-- plus `true` when this call allocated the data block (nothing in it to
-- preserve). node.blocks is counted here as blocks are gained, instead
-- of re-walking the whole map after every write.
local function mapBlock(fs, node, li, alloc)
  local P = ppb(fs)
  local function near() return fs.allocHint end
  local function take(nearBlk)
    local b = allocBlock(fs, nearBlk)
    if b then
      node.blocks = (node.blocks or 0) + 1; node._dirty = true
      jot(fs, "blk", b)
    end
    return b
  end
  if li < N_DIRECT then
    if node.direct[li + 1] == 0 and alloc then
      local b = take(li > 0 and node.direct[li] ~= 0 and node.direct[li] or near())
      if not b then return nil end
      node.direct[li + 1] = b; jot(fs, "direct", li + 1)
      return b, true
    end
    local d = node.direct[li + 1]
    return d ~= 0 and d or nil
  end
  li = li - N_DIRECT
  if li < P then                                   -- single indirect
    if node.indirect == 0 then
      if not alloc then return nil end
      local ib = take(near()); if not ib then return nil end
      writeBlock(fs, ib, string.rep("\0", fs.ss), true)
      node.indirect = ib; jot(fs, "ind")
    end
    local phys = readPtr(fs, node.indirect, li)
    if phys == 0 and alloc then
      phys = take(node.indirect); if not phys then return nil end
      writePtr(fs, node.indirect, li, phys); jot(fs, "ptr", node.indirect, li)
      return phys, true
    end
    return phys ~= 0 and phys or nil
  end
  li = li - P
  if li < P * P then                               -- double indirect
    if node.double == 0 then
      if not alloc then return nil end
      local db = take(near()); if not db then return nil end
      writeBlock(fs, db, string.rep("\0", fs.ss), true)
      node.double = db; jot(fs, "dbl")
    end
    local l1, l2 = li // P, li % P
    local mid = readPtr(fs, node.double, l1)
    if mid == 0 then
      if not alloc then return nil end
      mid = take(node.double); if not mid then return nil end
      writeBlock(fs, mid, string.rep("\0", fs.ss), true)
      writePtr(fs, node.double, l1, mid); jot(fs, "ptr", node.double, l1)
    end
    local phys = readPtr(fs, mid, l2)
    if phys == 0 and alloc then
      phys = take(mid); if not phys then return nil end
      writePtr(fs, mid, l2, phys); jot(fs, "ptr", mid, l2)
      return phys, true
    end
    return phys ~= 0 and phys or nil
  end
  return nil   -- beyond double-indirect reach (multi-MB file)
end

-- Undo a journal newest-first: node map and bitmap as before the write.
local function rollback(fs, node, j)
  for k = #j, 1, -1 do
    local op, a, b = j[k][1], j[k][2], j[k][3]
    if op == "blk" then freeBlock(fs, a); node.blocks = node.blocks - 1
    elseif op == "direct" then node.direct[a] = 0
    elseif op == "ind" then node.indirect = 0
    elseif op == "dbl" then node.double = 0
    else writePtr(fs, a, b, 0) end   -- "ptr"
  end
end

-- Visit every physical block a file owns (data + indirect metadata),
-- calling fn(block, kind) where kind is "data"|"meta". Used by free,
-- fsck, and defrag.
local function walkBlocks(fs, node, fn)
  local P = ppb(fs)
  local nblk = node.blocks
  local li = 0
  for i = 1, N_DIRECT do
    if node.direct[i] ~= 0 then fn(node.direct[i], "data") end
  end
  if node.indirect ~= 0 then
    fn(node.indirect, "meta")
    for s = 0, P - 1 do
      local p = readPtr(fs, node.indirect, s)
      if p ~= 0 then fn(p, "data") end
    end
  end
  if node.double ~= 0 then
    fn(node.double, "meta")
    for l1 = 0, P - 1 do
      local mid = readPtr(fs, node.double, l1)
      if mid ~= 0 then
        fn(mid, "meta")
        for l2 = 0, P - 1 do
          local p = readPtr(fs, mid, l2)
          if p ~= 0 then fn(p, "data") end
        end
      end
    end
  end
  return nblk, li
end

local function freeAll(fs, node)
  batched(fs, function()         -- one bitmap write per sector touched, not per block
    walkBlocks(fs, node, function(b) freeBlock(fs, b) end)
  end)
end

--! NOTHING IS FREE UNTIL NOTHING ON THE DRIVE LEADS TO IT. The blocks were
--! marked free first: after a power cut in between, the next file written took
--! blocks this one still had. Now the worst it leaves is a block nobody uses,
--! and a check gives that back. (test_blockfs_power.lua)
--- Take a node's blocks from it, on the drive as well.
local function emptyNode(fs, node)
  local old = { blocks = node.blocks, direct = node.direct, indirect = node.indirect, double = node.double }
  noBlocks(node)
  writeInode(fs, node)
  freeAll(fs, old)
end

-- ============================================================
-- File data read / write (byte ranges over the block map)
-- ============================================================

local function readData(fs, node, offset, count)
  if offset >= node.size then return "" end
  count = math.min(count, node.size - offset)
  local out = {}
  local pos = offset
  -- Directory blocks are metadata and stay cached; file data streams
  -- around the cache so it cannot evict the inode/bitmap blocks.
  local cacheable = (node.type == T_DIR)
  while count > 0 do
    local li = pos // fs.ss
    local within = pos % fs.ss
    local phys = mapBlock(fs, node, li, false)
    local chunk
    if phys then
      chunk = readBlock(fs, phys, cacheable):sub(within + 1, within + math.min(count, fs.ss - within))
    else
      chunk = string.rep("\0", math.min(count, fs.ss - within))   -- sparse hole
    end
    out[#out + 1] = chunk
    local n = #chunk
    if n == 0 then break end
    pos = pos + n; count = count - n
  end
  return table.concat(out)
end

--! Map (allocating) every block, THEN write: all-or-nothing like OC's
--! managed fs. Same I/O; metadata still lands after data.
local function writeData(fs, node, offset, data)
  local n = #data
  local ss = fs.ss
  local pos = offset
  local journal = {}
  local ok, why = batched(fs, function()   -- bitmap + pointer writes coalesce until the end
    fs.journal = journal
    local okW, done, err = pcall(function()
      -- Pass 1: map. (A zero-length write maps nothing.)
      local firstLi = offset // ss
      local phys, fresh = {}, {}
      if n > 0 then
        for li = firstLi, (offset + n - 1) // ss do
          local p, f = mapBlock(fs, node, li, true)
          if not p then return false, "out of space" end
          phys[li - firstLi + 1], fresh[li - firstLi + 1] = p, f
        end
      end
      -- Pass 2: data. Cannot fail for space now.
      local i = 1
      while i <= n do
        local within = pos % ss
        local k = pos // ss - firstLi + 1
        local blk = phys[k]
        local chunk = data:sub(i, i + ss - within - 1)
        local sector
        if #chunk == ss then
          sector = chunk                                   -- whole block: nothing to keep
        elseif fresh[k] then
          -- Just allocated: nothing in it is ours to preserve, and the bytes
          -- around the chunk are what a read would have returned anyway.
          sector = string.rep("\0", within) .. chunk .. string.rep("\0", ss - within - #chunk)
        else
          local old = readBlock(fs, blk, node.type == T_DIR)
          sector = old:sub(1, within) .. chunk .. old:sub(within + #chunk + 1)
        end
        writeBlock(fs, blk, sector)
        pos = pos + #chunk; i = i + #chunk
      end
      return true
    end)
    fs.journal = nil
    if okW and done then return true end
    rollback(fs, node, journal)
    if not okW then error(done, 0) end
    return false, err
  end)
  if not ok then return false, why end
  if pos > node.size then node.size = pos end
  -- node.blocks is maintained by mapBlock as blocks are allocated.
  node.mtime = fs.now()
  return true
end

-- ============================================================
-- Directories (a directory file is a list of entries)
-- ============================================================
-- Entry: nameLen(1) name(nameLen) inode(4). Packed back-to-back in the
-- directory's data. A zero-length name marks a tombstone (deleted slot).

--- The entries, and false when what is there stops being a listing before its
--- end: reading on raised, and then not even the good names could be listed.
--- The third value is where the next entry goes.
local function dirEntries(fs, dnode)
  local raw = readData(fs, dnode, 0, dnode.size)
  local list, p, stop = {}, 1, 0
  while p + 5 <= #raw + 1 do
    local nl = raw:byte(p)
    if nl > 0 then
      local ino = p + nl + 4 <= #raw and string.unpack("<I4", raw, p + 1 + nl)
      if not ino or ino < ROOT_INODE or ino >= fs.inodeCount then return list, false, stop end
      list[#list + 1] = { name = raw:sub(p + 1, p + nl), inode = ino, off = p - 1 }
      stop = p + nl + 4
    end
    p = p + 1 + nl + 4
  end
  return list, true, stop
end

local function dirRecord(name, ino) return string.char(#name) .. name .. string.pack("<I4", ino) end

local function dirLookup(fs, dnode, name)
  for _, e in ipairs((dirEntries(fs, dnode))) do
    if e.name == name then return e.inode, e.off end
  end
  return nil
end

local function dirAdd(fs, dnode, name, ino)
  -- Reload the directory inode fresh: two resolve() results for the same
  -- directory are SEPARATE in-memory copies, so a caller (e.g. rename,
  -- where source and dest share a parent) could otherwise hold a stale
  -- copy whose write-back clobbers an entry another copy just added.
  dnode = readInode(fs, dnode.num)
  if #name > NAME_MAX then return false, "name too long" end
  if dirLookup(fs, dnode, name) then return false, "exists" end
  -- Not at dnode.size: a power cut in the middle of dirEdit leaves zeros
  -- before that, and what is put after them would not be found.
  local _, _, stop = dirEntries(fs, dnode)
  local ok, err = writeData(fs, dnode, stop, dirRecord(name, ino))
  if not ok then return false, err end
  dnode.size = stop + #name + 5
  writeInode(fs, dnode)
  return true
end

--! A listing changes in ONE sector write: a power cut leaves the old one or
--! the new one. It was emptied and written again, and after a cut in between
--! the next file made took the sector the names were in, and the folder was
--! gone. (test_blockfs_power.lua)
--- Rewrite a directory as `change(entry)` says: the name and the inode the
--- entry has from now on, or nil for no entry. (Keeps the format simple and
--- the data compact: no tombstone accrual.)
local function dirEdit(fs, num, change)
  local dnode = readInode(fs, num)     -- fresh copy (see dirAdd)
  local kept = {}
  for _, e in ipairs((dirEntries(fs, dnode))) do
    local name, ino = change(e)
    if name then kept[#kept + 1] = dirRecord(name, ino) end
  end
  local listing = table.concat(kept)
  local was = dnode.size
  if #listing > 0 and #listing <= was and was <= fs.ss and dnode.direct[1] ~= 0 then
    -- It fits where it is, and the zeros after it read as nothing even with
    -- the old length.
    writeBlock(fs, dnode.direct[1], listing)
    dnode.size, dnode.mtime = #listing, fs.now()
    writeInode(fs, dnode)
    return true
  end
  -- Beside the old one, then the inode is turned to it, then the old one goes.
  local old = { blocks = dnode.blocks, direct = dnode.direct, indirect = dnode.indirect, double = dnode.double }
  noBlocks(dnode)
  local ok, err = writeData(fs, dnode, 0, listing)
  if ok then
    writeInode(fs, dnode)
    freeAll(fs, old)
    return true
  end
  if #listing > was then return false, err end
  -- A full drive has no room beside it, and must still let go of a file.
  dnode.blocks, dnode.direct, dnode.indirect, dnode.double = old.blocks, old.direct, old.indirect, old.double
  dnode.size = was
  ok, err = writeData(fs, dnode, 0, listing .. string.rep("\0", was - #listing))
  if not ok then return false, err end
  dnode.size = #listing
  writeInode(fs, dnode)
  return true
end

-- ============================================================
-- Path resolution
-- ============================================================

local function splitPath(path)
  local parts = {}
  for seg in tostring(path or ""):gmatch("[^/]+") do
    if seg == ".." then parts[#parts] = nil
    elseif seg ~= "." and seg ~= "" then parts[#parts + 1] = seg end
  end
  return parts
end

-- Resolve to (inode-number, node) or nil. Also returns the parent dir
-- node and the final path segment, so callers can create/remove.
local function resolve(fs, path)
  local parts = splitPath(path)
  local cur = readInode(fs, ROOT_INODE)
  local parent, leaf = cur, nil
  for i, seg in ipairs(parts) do
    if cur.type ~= T_DIR then return nil, nil, nil, "not a directory" end
    parent = cur; leaf = seg
    local ino = dirLookup(fs, cur, seg)
    if not ino then
      if i == #parts then return nil, parent, leaf end      -- missing leaf
      return nil, nil, nil, "no such path"
    end
    cur = readInode(fs, ino)
  end
  return cur, parent, leaf
end

-- ============================================================
-- Format
-- ============================================================

--- Pure: the layout format() will write (table, or nil + reason). `deploy
--- drive` checks it BEFORE erasing; format uses it, so they cannot disagree.
function blockfs.plan(drive, opts)
  opts = opts or {}
  local ss, totalBlocks = driveGeom(drive)
  if totalBlocks < 8 then return nil, "drive too small for TBFS" end

  local bitmapBlocks = math.max(1, math.ceil(totalBlocks / (ss * 8)))
  local cap = ss * totalBlocks
  local inodeCount = math.max(16, math.floor(cap / (opts.inodeRatio or 4096)))
  local perBlock = ss // INODE_SIZE
  local inodeBlocks = math.max(1, math.ceil(inodeCount / perBlock))
  inodeCount = inodeBlocks * perBlock

  local bootBlocks = 0
  if opts.bootBytes and opts.bootBytes > 0 then
    bootBlocks = math.ceil(opts.bootBytes / ss)
  end

  local bitmapStart = 1
  local inodeStart  = bitmapStart + bitmapBlocks
  local bootStart   = inodeStart + inodeBlocks
  local dataStart   = bootStart + bootBlocks
  if dataStart >= totalBlocks then return nil, "drive too small for metadata + boot region" end
  return {
    ss = ss, totalBlocks = totalBlocks,
    bitmapStart = bitmapStart, bitmapBlocks = bitmapBlocks,
    inodeStart = inodeStart, inodeCount = inodeCount, inodeBlocks = inodeBlocks,
    bootStart = bootStart, bootBlocks = bootBlocks,
    dataStart = dataStart, dataBlocks = totalBlocks - dataStart,
  }
end

--- Pure: blocks a file of `bytes` takes, indirect pointer blocks included.
function blockfs.blocksFor(bytes, ss)
  ss = ss or 512
  local data = math.ceil((tonumber(bytes) or 0) / ss)
  if data <= N_DIRECT then return data end
  local P = ss // 4
  local meta, rest = 1, data - N_DIRECT - P   -- 1: single indirect
  if rest > 0 then meta = meta + 1 + math.ceil(rest / P) end   -- double + mids
  return data + meta
end

--- Lay a fresh TBFS onto a raw drive. opts = { label, inodeRatio,
--- bootBytes }. inodeRatio = data-bytes per inode (default 4 KB).
--- bootBytes > 0 reserves a contiguous BOOT region of that many bytes
--- (rounded up to a sector) between the inode table and the data region,
--- making the volume bootable (see blockfs.writeBoot). Default 0.
function blockfs.format(drive, opts)
  opts = opts or {}
  local fs, lerr = blockfs.plan(drive, opts)   -- the plan IS the handle
  if not fs then return false, lerr end
  local ss, totalBlocks, dataStart = fs.ss, fs.totalBlocks, fs.dataStart
  fs.drive, fs.freeBlocks, fs.clean = drive, 0, true
  fs.label = (opts.label or "tbfs"):sub(1, 32)
  fs.now = opts.now or function() return 0 end
  fs.allocHint = dataStart
  -- A cache so the bitmap marking below coalesces (see writeBlock);
  -- this handle is dropped when format returns.
  fs.cache = { map = {}, n = 0, tick = 0 }

  -- Zero metadata (superblock + bitmap + inode table).
  local okW, why = pcall(writeBlock, fs, 0, "")
  if not okW then return false, why end        -- a locked drive
  for b = 1, dataStart - 1 do writeBlock(fs, b, "") end
  -- Mark metadata blocks used in the bitmap; data blocks free. One
  -- bitmap write per sector, not one per block marked.
  fs.freeBlocks = totalBlocks - dataStart
  batched(fs, function()
    for b = 0, dataStart - 1 do bitSet(fs, b, 1) end
  end)
  -- Root directory inode (empty).
  local root = { num = ROOT_INODE, type = T_DIR, flags = 0, mtime = fs.now() }
  noBlocks(root)
  writeInode(fs, root)
  writeSuper(fs)
  return true
end

-- ============================================================
-- Open a formatted volume → the in-memory fs handle
-- ============================================================

local function openVolume(drive, opts)
  opts = opts or {}
  local raw = drive.readSector(1)
  if type(raw) ~= "string" then return nil, "cannot read drive" end
  local sb, err = unpackSuper(raw)
  if not sb then return nil, err end
  local fs = {
    --! Created here so it lives and dies with the handle: unmounting
    --! or reformatting drops it, and there is no global to go stale.
    cache = { map = {}, n = 0, tick = 0 },
    drive = drive, ss = sb.ss, totalBlocks = sb.totalBlocks,
    bitmapStart = sb.bitmapStart, bitmapBlocks = sb.bitmapBlocks,
    inodeStart = sb.inodeStart, inodeCount = sb.inodeCount,
    inodeBlocks = sb.inodeBlocks, bootStart = sb.bootStart, bootBlocks = sb.bootBlocks,
    dataStart = sb.dataStart, freeBlocks = sb.freeBlocks, clean = sb.clean, label = sb.label,
    now = opts.now or function() return 0 end, allocHint = sb.dataStart,
  }
  return fs
end

-- ============================================================
-- The managed-filesystem proxy (what TOS mounts)
-- ============================================================

-- An inode's flags. GONE: a file that was deleted while a program had it open.
-- It has no name any more; the last close frees it. (blockfs.check)
-- MOVING: on its way from one folder to another, it may have a name in both.
local GONE, MOVING = 1, 2

--- How many blocks the bitmap calls free. The superblock's own count is as old
--- as the last write before a power cut.
local function countFree(fs)
  local used = 0
  for b = fs.bitmapStart, fs.bitmapStart + fs.bitmapBlocks - 1 do
    for c in readBlock(fs, b):gmatch("[^%z]") do
      local v = c:byte()
      while v > 0 do v, used = v & (v - 1), used + 1 end
    end
  end
  return fs.totalBlocks - used
end

--- Build the OC-`filesystem`-shaped proxy over a formatted drive.
--- Returns (proxy, fs) or (nil, err).
function blockfs.mount(drive, opts)
  local fs, err = openVolume(drive, opts)
  if not fs then return nil, err end
  if not fs.clean then fs.freeBlocks = countFree(fs) end
  fs.clean = false
  local okW, why = pcall(writeSuper, fs)    -- dirty until a clean unmount
  if not okW then
    if not tostring(why):find("read only", 1, true) then return nil, why end
    fs.locked = why                         -- it can be read
  end
  local handles, nextH = {}, 1
  --! ONE RECORD PER OPEN FILE, shared by everything that has it open:
  --! inode -> { node, n = handles on it }. Each open() used to read its own
  --! copy, and each write put that copy back, so two programs appending to
  --! one log lost each other's lines, and a file deleted while a program
  --! wrote it came back over whatever had its inode and blocks by then: `rm`
  --! of a download in progress rewrote the next file made.
  --! (test_blockfs_handles.lua)
  local live = {}

  local function freeFile(node)
    node.type, node.flags = T_FREE, 0
    emptyNode(fs, node)
  end

  --- The last name of this one is gone.
  local function nameless(node)
    local open = live[node.num]
    if open then                       -- close() frees it, for the last one out
      open.node.flags = GONE; writeInode(fs, open.node)
    else
      freeFile(node)
    end
  end

  --- How many names lead to this node. More than one only after a power cut in
  --- the middle of a move, and then losing one must not cost the file.
  local function names(node)
    if node.flags ~= MOVING then return 1 end
    local num, n, todo = node.num, 0, { ROOT_INODE }
    while #todo > 0 do
      for _, e in ipairs((dirEntries(fs, readInode(fs, table.remove(todo))))) do
        if e.inode == num then n = n + 1
        elseif readInode(fs, e.inode).type == T_DIR then todo[#todo + 1] = e.inode end
      end
    end
    return n
  end

  local function nodeAt(path)
    local node = select(1, resolve(fs, path))
    return node
  end

  local P = {}

  -- Component-proxy shape: expose the underlying drive's address (and the
  -- filesystem type tag) so consumers can treat the root like any managed
  -- FS proxy. init.lua's _TOS.bootAddr reads .address — without it the
  -- shell's auto-mount gate (#SEC H26, fail-closed) would silently refuse
  -- every inserted disk on a TBFS-booted box.
  P.address = drive.address
  P.type = "filesystem"

  function P.getLabel() return fs.label end
  function P.setLabel(name)
    if fs.locked then return nil, fs.locked end
    fs.label = tostring(name or ""):sub(1, 32); writeSuper(fs); return fs.label
  end
  function P.isReadOnly() return fs.locked ~= nil end
  function P.spaceTotal() return (fs.totalBlocks - fs.dataStart) * fs.ss end
  function P.spaceUsed()
    return ((fs.totalBlocks - fs.dataStart) - fs.freeBlocks) * fs.ss
  end

  function P.exists(path) return nodeAt(path) ~= nil end

  function P.isDirectory(path)
    local n = nodeAt(path); return n ~= nil and n.type == T_DIR
  end

  function P.size(path)
    local n = nodeAt(path); return (n and n.type == T_FILE) and n.size or 0
  end

  --! In milliseconds, as every OpenComputers filesystem answers; the drive
  --! holds seconds, which fit its four bytes. Anything before 2001 is no date
  --! but a machine's uptime, which `drive mount` used to pass.
  function P.lastModified(path)
    local n = nodeAt(path)
    return n and n.mtime > 978307200 and n.mtime * 1000 or 0
  end

  function P.list(path)
    local n = nodeAt(path)
    if not n or n.type ~= T_DIR then return {} end
    local out = {}
    for _, e in ipairs((dirEntries(fs, n))) do
      local child = readInode(fs, e.inode)
      out[#out + 1] = e.name .. (child.type == T_DIR and "/" or "")
    end
    return out
  end

  --! Creates parents as needed, for what holds this proxy DIRECTLY and calls
  --! it with a full path: the boot blob, before there is a kernel, and `deploy
  --! drive`. A managed disk does not (Java's File.mkdir, one level), so
  --! portable code must not count on it: kernel.fs.makeDirectory walks the
  --! chain for every backend.
  function P.makeDirectory(path)
    local parts = splitPath(path)
    if #parts == 0 then return true end                 -- "/" already exists
    if fs.locked then return false, fs.locked end
    local acc = ""
    for _, seg in ipairs(parts) do
      acc = acc .. "/" .. seg
      local node, parent, leaf = resolve(fs, acc)
      if node then
        if node.type ~= T_DIR then return false end     -- a file is in the way
      else
        if not parent or not leaf then return false end
        local dir = allocInode(fs, T_DIR)
        if not dir then return false, "no inodes" end
        local ok, err = dirAdd(fs, parent, leaf, dir.num)
        if not ok then dir.type = T_FREE; writeInode(fs, dir); return false, err end
      end
    end
    writeSuperIfDirty(fs)
    return true
  end

  function P.remove(path)
    if fs.locked then return false, fs.locked end
    local node, parent, leaf = resolve(fs, path)
    if not node or not parent or not leaf then return false end
    local last = names(node) == 1
    if node.type == T_DIR and last then
      -- recursive remove of children first
      for _, e in ipairs((dirEntries(fs, node))) do
        P.remove((path:gsub("/+$", "")) .. "/" .. e.name)
      end
    end
    --! The name first. The file went first, and a power cut before its name
    --! did left a name for whatever was made next: deleting it again, as
    --! anybody would, deleted that. (test_blockfs_power.lua)
    local ok, err = dirEdit(fs, parent.num, function(e)
      if e.name ~= leaf then return e.name, e.inode end
    end)
    if not ok then return false, err end
    if last then nameless(node) end
    writeSuper(fs)
    return true
  end

  function P.rename(from, to)
    if fs.locked then return false, fs.locked end
    local node, fparent, fleaf = resolve(fs, from)
    if not node or not fleaf then return false end      -- no source, or "/"
    -- A directory cannot move into itself or its own subtree: the link
    -- would succeed, the unlink would cut the only path to it, and the
    -- whole subtree becomes an unreachable cycle fsck counts as leaked.
    if node.type == T_DIR then
      local f, t = splitPath(from), splitPath(to)
      local inside = #t >= #f
      for i = 1, #f do if t[i] ~= f[i] then inside = false; break end end
      if inside and #t == #f then return true end       -- renamed onto itself
      if inside then return false end
    end
    local existing, tparent, tleaf = resolve(fs, to)
    if not tparent or not tleaf then return false end
    if existing and existing.num == node.num then return true end   -- same entry
    --! A folder is never what a rename replaces. This removed it, with all
    --! that was in it, and gave its name to the file.
    if existing and existing.type == T_DIR then return false end
    if #tleaf > NAME_MAX then return false, "name too long" end
    local last = existing and names(existing) == 1

    --! The one write that changes the listing takes the name from the old file
    --! to the new. The old one was deleted first, so a save cut off there (a
    --! save is a new file renamed over the old) left no file by that name, or
    --! one with another file's contents. (test_blockfs_power.lua)
    local ok, err
    if tparent.num == fparent.num then
      ok, err = dirEdit(fs, fparent.num, function(e)
        if e.name == fleaf then return tleaf, e.inode end
        if e.name ~= tleaf then return e.name, e.inode end
      end)
      if not ok then return false, err end
    else
      local rec = live[node.num] and live[node.num].node or node   -- what a writer puts back
      rec.flags = MOVING; writeInode(fs, rec)
      if existing then
        ok, err = dirEdit(fs, tparent.num, function(e)
          return e.name, e.name == tleaf and node.num or e.inode
        end)
      else
        ok, err = dirAdd(fs, tparent, tleaf, node.num)
      end
      if ok then
        ok, err = dirEdit(fs, fparent.num, function(e)
          if e.name ~= fleaf then return e.name, e.inode end
        end)
      end
      rec.flags = 0; writeInode(fs, rec)
      if not ok then return false, err end
    end
    if last then nameless(existing) end
    writeSuper(fs)
    return true
  end

  function P.open(path, mode)
    mode = (mode or "r"):gsub("b", "")
    if mode ~= "r" and fs.locked then return nil, fs.locked end
    local node, parent, leaf = resolve(fs, path)
    if mode == "r" then
      if not node or node.type ~= T_FILE then return nil, "no such file" end
    else                                                 -- w / a: create if absent
      if not node then
        if not parent or not leaf then return nil, "bad path" end
        node = allocInode(fs, T_FILE); if not node then return nil, "no inodes" end
        local ok, err = dirAdd(fs, parent, leaf, node.num)
        if not ok then
          node.type = T_FREE; writeInode(fs, node); return nil, err
        end
      elseif node.type ~= T_FILE then return nil, "is a directory" end
    end
    local open = live[node.num]
    if not open then open = { node = node, n = 0 }; live[node.num] = open end
    open.n = open.n + 1
    node = open.node
    if mode == "w" then emptyNode(fs, node) end
    local h = nextH; nextH = nextH + 1
    handles[h] = { node = node, mode = mode, pos = (mode == "a") and node.size or 0,
                   atEnd = mode == "a" }
    return h
  end

  function P.read(h, count)
    local st = handles[h]; if not st then return nil, "bad handle" end
    if st.pos >= st.node.size then return nil end        -- EOF (OC returns nil)
    local data = readData(fs, st.node, st.pos, math.min(count, st.node.size - st.pos))
    st.pos = st.pos + #data
    return data
  end

  function P.write(h, data)
    local st = handles[h]; if not st then return false, "bad handle" end
    if st.mode == "r" then return false, "read-only handle" end
    if st.atEnd then st.pos = st.node.size end   -- where the end is by now
    local ok, err = writeData(fs, st.node, st.pos, data)
    if not ok then writeSuperIfDirty(fs); return false, err end   -- rolled back
    st.pos = st.pos + #data
    writeInode(fs, st.node); writeSuperIfDirty(fs)
    return true
  end

  function P.seek(h, whence, offset)
    local st = handles[h]; if not st then return nil, "bad handle" end
    offset = offset or 0
    if whence == "set" then st.pos = offset
    elseif whence == "cur" then st.pos = st.pos + offset
    elseif whence == "end" then st.pos = st.node.size + offset end
    if st.pos < 0 then st.pos = 0 end
    st.atEnd = st.mode == "a" and st.pos == st.node.size
    return st.pos
  end

  -- A nil handle is what a caller hands us when it forgot to check
  -- open()'s return. Indexing `handles` with it raises "table index is
  -- nil" from inside the driver, which points the reader at this file
  -- instead of at their own missing check.
  function P.close(h)
    if h == nil or handles[h] == nil then return false, "bad file descriptor" end
    local node = handles[h].node
    handles[h] = nil
    local open = live[node.num]
    open.n = open.n - 1
    if open.n == 0 then
      live[node.num] = nil
      if node.flags == GONE then freeFile(node); writeSuper(fs) end
    end
    return true
  end

  --- How many file handles are open on this volume right now.
  --- The shell asks before it unmounts a volume to run format / fsck /
  --- defrag: with nothing open it can unmount, act and remount without
  --- troubling the operator; with something open it has to ask, because
  --- unmounting pulls the volume out from under whatever holds them.
  function P.openHandles()
    local n = 0
    for _ in pairs(handles) do n = n + 1 end
    return n
  end

  -- Flush the clean bit so a later mount knows the volume was shut down
  -- properly (fsck can then trust the free counts). Call on unmount.
  function P.sync() if fs.locked then return end; fs.clean = true; writeSuper(fs); fs.clean = false; writeSuper(fs) end
  function P.unmount()
    if fs.locked then return end
    -- Nothing else will close what a program left open.
    for _, open in pairs(live) do if open.node.flags == GONE then freeFile(open.node) end end
    live, handles = {}, {}
    fs.clean = true; writeSuper(fs)
  end

  return P, fs
end

-- ============================================================
-- Statistics + fragmentation
-- ============================================================

--- Volume stats without mounting: capacity, usage, inode use, and the
--- FRAGMENTATION ratio — the share of a file's data-block steps that
--- jump to a non-adjacent block (0 = perfectly contiguous). Pure read.
function blockfs.stats(drive, opts)
  local fs, err = openVolume(drive, opts)
  if not fs then return nil, err end
  local files, dirs = 0, 0
  local totalSteps, jumps = 0, 0
  for ino = ROOT_INODE, fs.inodeCount - 1 do
    local n = readInode(fs, ino)
    if n.type == T_FILE or n.type == T_DIR then
      if n.type == T_FILE then files = files + 1 else dirs = dirs + 1 end
      local prev = nil
      walkBlocks(fs, n, function(b, kind)
        if kind == "data" then
          if prev ~= nil then
            totalSteps = totalSteps + 1
            if b ~= prev + 1 then jumps = jumps + 1 end
          end
          prev = b
        end
      end)
    end
  end
  local frag = (totalSteps > 0) and (jumps / totalSteps) or 0
  return {
    label = fs.label, sectorSize = fs.ss, totalBlocks = fs.totalBlocks,
    freeBlocks = fs.freeBlocks, usedBlocks = (fs.totalBlocks - fs.dataStart) - fs.freeBlocks,
    dataBlocks = fs.totalBlocks - fs.dataStart, inodeCount = fs.inodeCount,
    files = files, dirs = dirs, clean = fs.clean,
    fragmentation = frag, fragJumps = jumps, fragSteps = totalSteps,
  }
end

-- ============================================================
-- check and defrag
-- ============================================================
-- In a file of their own, read when one of them is asked for. This one is in
-- memory on every machine with such a drive, and whole in the boot region of
-- one that TOS boots from. (test_blockfs_perf.lua has the ceiling.)
local repair
local function repairs()
  if not repair then
    local ok, make = pcall(require, "blockfs.repair")
    if not ok then error("/usr/lib/blockfs/repair.lua does not load (install blockfs again): " .. tostring(make), 0) end
    repair = make(blockfs, {
      T_FREE = T_FREE, T_FILE = T_FILE, T_DIR = T_DIR, GONE = GONE, MOVING = MOVING,
      N_DIRECT = N_DIRECT, ROOT_INODE = ROOT_INODE,
      openVolume = openVolume, writeSuper = writeSuper, batched = batched,
      readBlock = readBlock, writeBlock = writeBlock, readInode = readInode, writeInode = writeInode,
      bitGet = bitGet, bitSet = bitSet, freeBlock = freeBlock, freeAll = freeAll, noBlocks = noBlocks,
      walkBlocks = walkBlocks, dirEntries = dirEntries, dirEdit = dirEdit, dirAdd = dirAdd, ppb = ppb,
    })
  end
  return repair
end

--- Check the volume; opts.repair = true puts right what can be.
--- Returns { ok, problems = {...}, repaired = bool }.
function blockfs.check(drive, opts) return repairs().check(drive, opts) end

--- Make every file's blocks one run. Returns { moved, before, after, left }.
function blockfs.defrag(drive, opts) return repairs().defrag(drive, opts) end

-- ============================================================
-- Boot support (make an unmanaged drive BOOTABLE)
-- ============================================================
-- A drive formatted with a boot region (format opts.bootBytes > 0) holds
-- a stage-2 boot blob in a fixed CONTIGUOUS run of sectors. The whole
-- point: a ~15-line EEPROM can read that run and run() it without any
-- TBFS parser of its own. The blob (assembled by blockfs.bootBlob) is a
-- self-contained chunk that embeds this very driver, mounts the drive as
-- root, and hands off to /init.lua.

--- The default stage-2 bootstrap. Runs in the OC boot environment (the
--- globals `component` and `computer` exist). `blockfs` is already in
--- scope because bootBlob prepends the driver. Mounts the boot drive as
--- root and executes /init.lua from it.
blockfs.BOOTSTRAP = [==[
-- TBFS stage-2 bootstrap (loaded from the boot region by the EEPROM).
local component = component or require("component")
local computer  = computer  or require("computer")
-- The TOS BIOS hands us the exact drive it read this blob from — trust it
-- first: getBootAddress may still point at a managed FS (fresh deploy) and
-- a blind first-drive scan could mount the wrong volume on a multi-drive box.
local addr = _G._TBFS_BOOT_DRIVE
_G._TBFS_BOOT_DRIVE = nil
if not addr then addr = computer.getBootAddress and computer.getBootAddress() end
local drive
if addr and component.type and component.type(addr) == "drive" then
  drive = component.proxy(addr)
else
  for a in component.list("drive") do drive = component.proxy(a); break end
end
if not drive then error("TBFS boot: no drive component") end
local root, mErr = blockfs.mount(drive)
if not root then error("TBFS boot: mount failed: " .. tostring(mErr)) end
-- init.lua prefers this global over proxying a managed boot filesystem,
-- so the unmanaged root reaches the kernel unchanged.
_G._TOS_UNMANAGED_ROOT = root
local h = root.open("/init.lua", "r")
if not h then error("TBFS boot: /init.lua not found on root") end
local parts = {}
while true do local c = root.read(h, 8192); if not c then break end; parts[#parts + 1] = c end
root.close(h)
local fn, lErr = load(table.concat(parts), "=/init.lua", "t")
if not fn then error("TBFS boot: init load error: " .. tostring(lErr)) end
return fn()
]==]

--- Assemble a runnable stage-2 boot blob: the driver source embedded as
--- an inline module, then the bootstrap. `blockfsSrc` is the text of this
--- file (the caller reads /usr/lib/blockfs.lua — the library stays pure
--- and never reads its own file). `bootstrapSrc` defaults to BOOTSTRAP.
--- Returns the blob string (valid Lua).
function blockfs.bootBlob(blockfsSrc, bootstrapSrc)
  bootstrapSrc = bootstrapSrc or blockfs.BOOTSTRAP
  -- blockfsSrc ends with `return blockfs`, so the IIFE yields the module.
  return "local blockfs = (function()\n" .. blockfsSrc .. "\nend)()\n" .. bootstrapSrc
end

--- Write a boot blob into the volume's reserved boot region. The region
--- stores a 4-byte little-endian length, then the blob bytes. Fails if
--- the volume has no boot region or the blob doesn't fit. Returns
--- (true) or (false, reason).
function blockfs.writeBoot(drive, blob)
  local fs, err = openVolume(drive)
  if not fs then return false, err end
  if (fs.bootBlocks or 0) == 0 then return false, "volume has no boot region (format with bootBytes)" end
  local capacity = fs.bootBlocks * fs.ss - 4
  if #blob > capacity then
    return false, string.format("boot blob too large (%d > %d bytes)", #blob, capacity)
  end
  local payload = string.pack("<I4", #blob) .. blob
  -- Write sector by sector across the contiguous boot region.
  local off = 1
  for b = fs.bootStart, fs.bootStart + fs.bootBlocks - 1 do
    writeBlock(fs, b, payload:sub(off, off + fs.ss - 1))
    off = off + fs.ss
    if off > #payload then break end
  end
  return true
end

--- Read the boot blob back (nil if no boot region / empty). Pure read;
--- this is essentially what the EEPROM does (read the contiguous run,
--- take the length-prefixed blob).
function blockfs.readBoot(drive)
  local fs, err = openVolume(drive)
  if not fs then return nil, err end
  if (fs.bootBlocks or 0) == 0 then return nil, "no boot region" end
  local parts = {}
  for b = fs.bootStart, fs.bootStart + fs.bootBlocks - 1 do
    parts[#parts + 1] = readBlock(fs, b)
  end
  local raw = table.concat(parts)
  local len = string.unpack("<I4", raw)
  if len == 0 or len > #raw - 4 then return nil, "no boot blob written" end
  return raw:sub(5, 4 + len)
end

--- Is this a bootable TBFS volume (has a boot region with a blob)?
function blockfs.isBootable(drive)
  local blob = blockfs.readBoot(drive)
  return blob ~= nil and #blob > 0
end

return blockfs
