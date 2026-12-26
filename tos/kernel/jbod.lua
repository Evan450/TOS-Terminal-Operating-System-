-- SPDX-License-Identifier: GPL-3.0-or-later
-- Copyright (C) 2026 Discover! Interactive
-- ╔══════════════════════════════════════════════════════════╗
-- ║  TOS Kernel - JBOD (Just a Bunch Of Disks)                ║
-- ║                                                            ║
-- ║  Spill-over disk pool: presents N filesystem components    ║
-- ║  as ONE filesystem-component-shaped proxy that can be      ║
-- ║  mounted at a single path. Reads search every member;      ║
-- ║  writes land on whichever member already holds the file,   ║
-- ║  else the one with the most free space.                    ║
-- ║                                                            ║
-- ║  WHY JBOD AND NOT RAID, for OpenComputers:                 ║
-- ║    - No striping/parity math (OC CPUs are slow; a per-     ║
-- ║      block XOR across members would crawl).                ║
-- ║    - A member removed -> only THAT member's files are      ║
-- ║      lost; the rest of the pool stays readable. RAID-0     ║
-- ║      would lose everything. That makes JBOD strictly       ║
-- ║      safer than striping for OC use.                       ║
-- ║    - It is a TRANSPORT (a union mount), not an access      ║
-- ║      layer: securefs still mediates every op on the mount  ║
-- ║      point, so per-user ACLs apply to the pool as a whole. ║
-- ║                                                            ║
-- ║  OPT-IN: this module is NOT loaded unless /etc/boot.cfg    ║
-- ║  has advanced.jbod = true (default off). See the boot      ║
-- ║  stage in kernel/init.lua and `man jbod` / `jbod` command. ║
-- ╚══════════════════════════════════════════════════════════╝

local serialize = require("kernel.serialize")
local jbod = {}

-- FNV-1a over a relative path. Used only to spread NEW files across
-- members deterministically when none already holds the path and we have
-- no free-space reason to prefer one — keeps a fresh pool from piling
-- every file onto member #1. (Existing files and the free-space rule in
-- pickWriteMember take precedence; this is just the tiebreak seed.)
local function hashPath(p)
  local h = 0x811C9DC5
  for i = 1, #p do
    h = (h ~ p:byte(i)) & 0xFFFFFFFF
    h = (h * 0x01000193) & 0xFFFFFFFF
  end
  return h
end

-- ============================================================
-- Pool proxy: looks like an OC filesystem component
-- ============================================================
-- `members` is an array of filesystem-component proxies (each with the
-- usual exists/open/read/write/list/... surface). makePool returns:
--   proxy  — mount this via kernel.fs.mount(path, proxy)
--   pool   — a small management handle (members/add/remove/stats)
function jbod.makePool(members)
  local proxy = {}

  -- A mounted proxy needs an address; reuse the first member's so
  -- df/mount listings show something stable.
  proxy.address = members[1] and members[1].address or "jbod"

  function proxy.getLabel()
    return "JBOD(" .. tostring(#members) .. ")"
  end

  --! A disk pulled out of a running machine raises at every call, and one
  --! raise ended the loops below: with the first of three gone, nothing on the
  --! other two could be seen, read or saved. (test_jbod.lua)
  --- Ask one member; nil from one that is not there.
  local function ask(m, method, ...)
    local ok, res = pcall(m[method], ...)
    if ok then return res end
  end
  local function writable(m)
    local ok, ro = pcall(m.isReadOnly)
    return ok and not ro
  end
  local function freeOn(m)
    return (ask(m, "spaceTotal") or 0) - (ask(m, "spaceUsed") or 0)
  end

  -- The pool is read-only only if EVERY member is read-only; a single
  -- writable member makes the pool writable.
  function proxy.isReadOnly()
    for _, m in ipairs(members) do
      if writable(m) then return false end
    end
    return true
  end

  -- Capacity is the sum across members (the whole point of pooling).
  function proxy.spaceTotal()
    local sum = 0
    for _, m in ipairs(members) do sum = sum + (ask(m, "spaceTotal") or 0) end
    return sum
  end
  function proxy.spaceUsed()
    local sum = 0
    for _, m in ipairs(members) do sum = sum + (ask(m, "spaceUsed") or 0) end
    return sum
  end

  -- A path exists in the pool if any member has it.
  function proxy.exists(rel)
    for _, m in ipairs(members) do
      if ask(m, "exists", rel) then return true end
    end
    return false
  end
  function proxy.isDirectory(rel)
    for _, m in ipairs(members) do
      if ask(m, "exists", rel) and ask(m, "isDirectory", rel) then return true end
    end
    return false
  end
  function proxy.size(rel)
    for _, m in ipairs(members) do
      if ask(m, "exists", rel) and not ask(m, "isDirectory", rel) then
        return ask(m, "size", rel) or 0
      end
    end
    return 0
  end
  function proxy.lastModified(rel)
    -- Most recent across members (a dir can exist on several).
    local latest = 0
    for _, m in ipairs(members) do
      if ask(m, "exists", rel) then
        local ts = ask(m, "lastModified", rel) or 0
        if ts > latest then latest = ts end
      end
    end
    return latest
  end

  -- A directory listing is the UNION of members' listings, de-duplicated
  -- (the same dir can exist on several members at once).
  --! A member that has the directory and cannot list it says why, as fs.list
  --! does: a move copies what is listed and deletes everything. So does one
  --! that raises at every question, pulled out of the machine: what it holds
  --! here nobody can say, and that is not the same as nothing.
  function proxy.list(rel)
    local seen = {}
    local out = {}
    local short = nil
    for _, m in ipairs(members) do
      local items
      local ok, list, why = pcall(m.list, rel)
      if ok and type(list) == "table" then items = list else why = why or list end
      if why or not items then
        local answers, there = pcall(m.exists, rel)
        if not answers then
          short = short or string.format("disk %s of the pool does not answer",
            tostring(m.address or "?"):sub(1, 8))
        elseif there then
          short = short or tostring(why or "a disk in the pool could not list it")
        end
      end
      if items then
        for _, name in ipairs(items) do
          local clean = name:gsub("/$", "")
          if not seen[clean] then
            seen[clean] = true
            out[#out + 1] = name
          end
        end
      end
    end
    return out, short
  end

  --! A directory of the pool can be missing on any one member: it was there
  --! before the pool was, or the disk was full or away when it was made. A
  --! disk only makes a name inside a directory it has, so a write or a move
  --! makes the directories above it there first.
  local function ensureParent(m, rel)
    local dir = rel:match("^(.+)/[^/]+/?$")
    if not dir or ask(m, "exists", dir) or not proxy.isDirectory(dir) then return end
    ensureParent(m, dir)
    pcall(m.makeDirectory, dir)
  end

  -- mkdir on every writable member that lacks the dir. True when any of them
  -- made it: ensureParent brings the others up to date when they need it.
  function proxy.makeDirectory(rel)
    local made = false
    for _, m in ipairs(members) do
      if not ask(m, "exists", rel) and writable(m) then
        ensureParent(m, rel)
        local ok, res = pcall(m.makeDirectory, rel)
        if ok and res then made = true end
      end
    end
    return made
  end

  -- Choose the member a write should go to:
  --   1. the member that already holds the file (overwrite in place), else
  --   2. the writable member with the most free space (spread the load).
  local function pickWriteMember(rel)
    for _, m in ipairs(members) do
      if ask(m, "exists", rel) and not ask(m, "isDirectory", rel) then return m end
    end
    local best, bestFree = nil, -1
    for _, m in ipairs(members) do
      if writable(m) then
        local free = freeOn(m)
        if free > bestFree then bestFree = free; best = m end
      end
    end
    return best
  end

  --! The space the pool adds up is not space for a file that is already on one
  --! of its disks: that file is written where it is. fs asks this before it
  --! empties one, or a save onto a full disk in a roomy pool loses both.
  --- The most bytes a file at `rel` can hold: what is free on the disk it is
  --- written to, and what an old one there gives back.
  function proxy.roomFor(rel)
    local m = pickWriteMember(rel)
    if not m then return 0 end
    return freeOn(m) + (ask(m, "exists", rel) and ask(m, "size", rel) or 0)
  end

  -- A pool handle MUST remember which member opened it. Members are
  -- OpenComputers filesystem components (shell/panels/commands/admin.lua
  -- builds pools straight from `component.proxy(addr)`), and a component's
  -- open() returns an OPAQUE handle: reads are `member.read(handle, n)`,
  -- with the handle as an argument, not a receiver. It has no methods of
  -- its own.
  --
  -- This used to return the member's handle bare and forward with
  -- `handle:read(n)`, which cannot work for any real member -- and since
  -- the pool proxy is what kernel/fs.lua calls `proxy.read(h, n)` on, it
  -- meant every read and write through a mounted pool errored. The unit
  -- test missed it because its fake member returned a method-bearing
  -- table, which no component does.
  --
  -- The wrapper carries the routing information; the `:read`/`:write`/
  -- `:close`/`:seek` methods are kept so a caller holding the wrapper
  -- directly still works.
  local function wrapHandle(member, h)
    local w = { member = member, h = h }
    function w:read(n)           return self.member.read(self.h, n) end
    function w:write(d)          return self.member.write(self.h, d) end
    function w:close()           return self.member.close(self.h) end
    function w:seek(whence, off) return self.member.seek(self.h, whence, off) end
    return w
  end

  function proxy.open(rel, mode)
    mode = mode or "r"
    if mode:find("[wa]") or mode:find("%+") then
      local m = pickWriteMember(rel)
      if not m then return nil, "no writable pool member" end
      ensureParent(m, rel)
      local h, err = m.open(rel, mode)
      if not h then return nil, err end
      return wrapHandle(m, h)
    end
    for _, m in ipairs(members) do
      if ask(m, "exists", rel) and not ask(m, "isDirectory", rel) then
        local h, err = m.open(rel, mode)
        if not h then return nil, err end
        return wrapHandle(m, h)
      end
    end
    return nil, "file not found in pool"
  end

  -- Handle ops route back to the member that opened the handle. Which
  -- member that was is the one thing the pool cannot rediscover later:
  -- two members can hold the same path, so "search for it again" would
  -- read one file and write another.
  --! Not `return handle and handle.member.write(...)`: `and` hands on one
  --! value. A full disk answers nil and a reason; the bare nil that came out
  --! of here is what kernel.fs takes for an old proxy's silent success, so a
  --! save, a `cp` and a `mv` onto a full member all said they had worked.
  --! (test_jbod_full_member.lua)
  function proxy.read(handle, n)
    if not handle then return nil, "bad handle" end
    return handle.member.read(handle.h, n)
  end
  function proxy.write(handle, d)
    if not handle then return nil, "bad handle" end
    return handle.member.write(handle.h, d)
  end
  function proxy.close(handle)
    if not handle then return nil, "bad handle" end
    return handle.member.close(handle.h)
  end
  function proxy.seek(handle, w, o)
    if not handle then return nil, "bad handle" end
    return handle.member.seek(handle.h, w, o)
  end

  function proxy.remove(rel)
    -- The same path could exist on several members (e.g. a dir); remove
    -- from all, and only report success if every copy is gone.
    local found = false
    local allOk = true
    for _, m in ipairs(members) do
      if ask(m, "exists", rel) then
        found = true
        local mok = pcall(m.remove, rel)
        if not mok or ask(m, "exists", rel) then allOk = false end
      end
    end
    if not found then return false end
    return allOk
  end

  --! Each member renames what it holds, where it is. This used to copy a file
  --! to the emptiest member, ignore whether that fitted, and delete the
  --! original, so a move on a pool with no room lost the file; and only the
  --! first member's part of a directory moved. In place needs no room, and a
  --! directory on three disks is three renames, undone if one is refused.
  function proxy.rename(from, to)
    if from == to then return proxy.exists(from) end
    local holders = {}
    for _, m in ipairs(members) do
      if ask(m, "exists", from) then holders[#holders + 1] = m end
    end
    if #holders == 0 then return false, "source not found in pool" end
    --! Two members could not show that the name is taken, so ask. Not when only
    --! the case changes: a disk that ignores case has "the new name" already.
    if from:lower() ~= to:lower() and proxy.exists(to) then
      return false, "destination exists"
    end
    for i, m in ipairs(holders) do
      ensureParent(m, to)
      local ok, res = pcall(m.rename, from, to)
      if not (ok and res) then
        for j = 1, i - 1 do pcall(holders[j].rename, to, from) end
        return false, "a disk in the pool refused the move"
      end
    end
    return true
  end

  -- ── Management handle (not the mountable proxy) ──────────
  local pool = {}
  function pool.members() return members end
  function pool.addMember(newMember)
    members[#members + 1] = newMember
  end
  function pool.removeMember(addr)
    for i, m in ipairs(members) do
      if m.address == addr then
        table.remove(members, i)
        return true
      end
    end
    return false
  end
  function pool.stats()
    local s = { members = #members, total = 0, used = 0, free = 0 }
    for _, m in ipairs(members) do
      s.total = s.total + (ask(m, "spaceTotal") or 0)
      s.used  = s.used  + (ask(m, "spaceUsed")  or 0)
    end
    s.free = s.total - s.used
    return s
  end

  return proxy, pool
end

-- ============================================================
-- Config persistence (/etc/jbod.cfg)
-- ============================================================
-- Schema (serialized data, never load()'d as code):
--   { pools = { { mount = "/mnt/pool", members = { "<fs-addr>", ... } }, ... } }
local CONFIG_PATH = "/etc/jbod.cfg"

function jbod.loadConfig(fsModule)
  if not fsModule.exists(CONFIG_PATH) then return nil end
  local content = fsModule.readFile(CONFIG_PATH)
  if not content then return nil end
  local ok, cfg = pcall(serialize.decode, content, { maxBytes = 8192 })
  if not ok or type(cfg) ~= "table" then return nil end
  return cfg
end

function jbod.saveConfig(fsModule, cfg)
  return (fsModule.writeFileAtomic or fsModule.writeFile)(
    CONFIG_PATH, serialize.encode(cfg))
end

jbod.CONFIG_PATH = CONFIG_PATH

return jbod
