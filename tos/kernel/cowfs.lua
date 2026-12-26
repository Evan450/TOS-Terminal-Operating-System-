-- SPDX-License-Identifier: GPL-3.0-or-later
-- Copyright (C) 2026 Discover! Interactive
-- ╔══════════════════════════════════════════════════════════╗
-- ║  TOS Kernel - Copy-on-write overlay                       ║
-- ║                                                           ║
-- ║  Two filesystems as one. Reads come from `upper` when it  ║
-- ║  has the file and `lower` when it does not. Every write   ║
-- ║  lands on `upper`, so `lower` is never touched and can be ║
-- ║  read-only: a floppy, a package archive, a disk you want  ║
-- ║  back as it was. Remove what a lower file shows and a     ║
-- ║  whiteout hides it. Empty `upper` and you are back where  ║
-- ║  you started.                                             ║
-- ║                                                           ║
-- ║  The result is filesystem-component-shaped, like a netfs  ║
-- ║  or a jbod proxy, so fs.mount takes it and securefs       ║
-- ║  mediates it the same way: this is a transport, not an    ║
-- ║  access layer.                                            ║
-- ╚══════════════════════════════════════════════════════════╝

local cowfs = {}

--! A whiteout is a file on `upper`, named WHITEOUT .. name beside where the
--! file was. That makes the name a hazard: anything able to create
--! ".cfsdel.config" could hide "config" without ever touching it. Through
--! the overlay it cannot, because the prefix is refused on every path that
--! creates or renames anything. The names never appear in a listing, and a
--! file of that name on `lower` is not a whiteout: only `upper` can hide.
local WHITEOUT = ".cfsdel."
cowfs.WHITEOUT = WHITEOUT

local function split(path)
  local dir, name = path:match("^(.*)/([^/]*)$")
  if not dir then return "", path end
  return dir, name
end

local function reserved(path)
  for seg in path:gmatch("[^/]+") do
    if seg:sub(1, #WHITEOUT) == WHITEOUT then return true end
  end
  return false
end

--- The overlay of `lower` and `upper`. opts.label names it in `mount`.
function cowfs.new(lower, upper, opts)
  opts = opts or {}
  local px = {}
  local handles, nextId = {}, 1

  px.type = "filesystem"
  px.address = opts.address or ("cowfs:" .. tostring(lower.address or "?"):sub(1, 8))

  function px.getLabel() return opts.label or "overlay" end
  function px.spaceTotal() return upper.spaceTotal() end
  function px.spaceUsed() return upper.spaceUsed() end
  function px.isReadOnly() return upper.isReadOnly and upper.isReadOnly() or false end

  local function whiteoutPath(path)
    local dir, name = split(path)
    return dir .. "/" .. WHITEOUT .. name
  end

  --- Hidden, by this path or by a directory above it.
  local function hidden(path)
    local p = path
    while p ~= "" and p ~= "/" do
      if upper.exists(whiteoutPath(p)) then return true end
      p = split(p)
    end
    return false
  end

  local function onLower(path)
    return not hidden(path) and lower.exists(path) == true
  end

  function px.exists(path)
    if path == "/" or path == "" then return true end
    if reserved(path) then return false end
    return upper.exists(path) == true or onLower(path)
  end

  function px.isDirectory(path)
    if path == "/" or path == "" then return true end
    if upper.exists(path) then return upper.isDirectory(path) end
    return onLower(path) and lower.isDirectory(path) == true
  end

  function px.size(path)
    if upper.exists(path) then return upper.size(path) end
    if onLower(path) then return lower.size(path) end
    return 0
  end

  --! A file of the layer gives its bytes back when it is written over; one of
  --! `lower` stays where it is and gives nothing. Asked for the size alone, fs
  --! counted both, and a save that could not fit emptied the file it was of.
  --- The most bytes a file at `path` can hold. fs asks before it empties one.
  function px.roomFor(path)
    return upper.spaceTotal() - upper.spaceUsed()
      + (upper.exists(path) and upper.size(path) or 0)
  end

  function px.lastModified(path)
    if upper.exists(path) then return upper.lastModified(path) end
    if onLower(path) then return lower.lastModified(path) end
    return 0
  end

  function px.list(path)
    if not px.exists(path) then return nil, "no such directory" end
    -- A half that cannot be listed is not an empty one: whoever copies the
    -- folder and then removes it has to know. (test_cowfs.lua)
    local short
    local function listed(px2)
      local list, why = px2.list(path)
      if why or not list then short = tostring(why or "a disk of the overlay could not list it") end
      return ipairs(list or {})
    end
    local seen, out, gone = {}, {}, {}
    if upper.exists(path) and upper.isDirectory(path) then
      for _, name in listed(upper) do
        local bare = name:gsub("/$", "")
        if bare:sub(1, #WHITEOUT) == WHITEOUT then
          gone[bare:sub(#WHITEOUT + 1)] = true
        elseif not seen[bare] then
          seen[bare] = true
          out[#out + 1] = name
        end
      end
    end
    if onLower(path) and lower.isDirectory(path) then
      for _, name in listed(lower) do
        local bare = name:gsub("/$", "")
        if not gone[bare] and not seen[bare] then
          seen[bare] = true
          out[#out + 1] = name
        end
      end
    end
    table.sort(out)
    return out, short
  end

  --! Something new is at `path` on upper, so its whiteout has done its job,
  --! unless what it hides is a directory. That one stays, beside the new
  --! directory: hidden() finds it above every old file, and a directory made
  --! where one was removed is empty instead of getting the old files back.
  local function unhide(path)
    if upper.exists(whiteoutPath(path)) and not lower.isDirectory(path) then
      upper.remove(whiteoutPath(path))
    end
  end

  --- Make the parents of `path` on upper, however many lower has and upper
  --- does not. A write under a lower-only directory has to land somewhere.
  local function parents(path)
    local dir = split(path)
    if dir == "" or dir == "/" or upper.exists(dir) then return end
    parents(dir)
    if upper.makeDirectory(dir) then unhide(dir) end
  end

  --! `upper` sees only its own half, so it would make a directory where lower
  --! has a file, and that file vanished behind it: `echo x > notes.txt/a` was
  --! enough. A disk refuses, and so does this.
  --- Is there a file where `path` needs a directory?
  local function underFile(path)
    local dir = split(path)
    while dir ~= "" and dir ~= "/" do
      if px.exists(dir) then return not px.isDirectory(dir) end
      dir = split(dir)
    end
    return false
  end

  --- Hide what lower has at `path`. False and why when the layer has no room
  --- for even that.
  local function whiteout(path)
    parents(path)
    local h, err = upper.open(whiteoutPath(path), "w")
    if not h then return false, err or "the overlay's disk is full" end
    upper.close(h)
    return true
  end

  function px.makeDirectory(path)
    if reserved(path) then return false, "reserved name" end
    if px.exists(path) or underFile(path) then return false end
    parents(path)
    if not upper.makeDirectory(path) then return false end
    unhide(path)
    return true
  end

  --- Bring a lower file up, so that it can be changed. Whole, through the
  --- handle API, because that is what a filesystem proxy has.
  local function copyUp(path)
    if upper.exists(path) or not onLower(path) then return true end
    local src, err = lower.open(path, "r")
    if not src then return nil, err end
    parents(path)
    local dst, derr = upper.open(path, "w")
    if not dst then
      lower.close(src)
      return nil, derr
    end
    --! A disk says it is full by answering nil, not by raising. Unlooked-at,
    --! that left the part that fitted in front of the whole file: one line
    --! appended to an 8000-line log and 3147 lines were left.
    local ok, werr = true, nil
    while ok do
      local chunk = lower.read(src, 4096)
      if not chunk then break end
      ok, werr = upper.write(dst, chunk)
    end
    lower.close(src)
    upper.close(dst)
    if not ok then
      upper.remove(path)
      return nil, werr or "the overlay's disk is full"
    end
    return true
  end

  function px.open(path, mode)
    mode = mode or "r"
    if reserved(path) then return nil, "reserved name" end
    local fs, h, err
    if mode:sub(1, 1) == "r" then
      if upper.exists(path) then fs = upper
      elseif onLower(path) then fs = lower
      else return nil, path end
      h, err = fs.open(path, mode)
    else
      if px.isDirectory(path) or underFile(path) then return nil, path end
      if mode:sub(1, 1) == "a" then
        local ok, cerr = copyUp(path)
        if not ok then return nil, cerr end
      end
      parents(path)
      fs = upper
      h, err = upper.open(path, mode)
      if h then unhide(path) end
    end
    if not h then return nil, err end
    local id = nextId
    nextId = nextId + 1
    handles[id] = { fs = fs, h = h, path = path }
    return id
  end

  function px.read(id, n)
    local st = handles[id]
    if not st then return nil, "bad file handle" end
    return st.fs.read(st.h, n)
  end
  function px.write(id, data)
    local st = handles[id]
    if not st then return nil, "bad file handle" end
    return st.fs.write(st.h, data)
  end
  function px.seek(id, whence, offset)
    local st = handles[id]
    if not st then return nil, "bad file handle" end
    return st.fs.seek(st.h, whence, offset)
  end
  function px.close(id)
    local st = handles[id]
    if not st then return false end
    handles[id] = nil
    return st.fs.close(st.h)
  end
  function px.openHandles(path)
    local n = 0
    for _, st in pairs(handles) do
      if not path or st.path == path then n = n + 1 end
    end
    return n
  end

  --- A directory goes with everything in it, as it does on a disk: one
  --- whiteout hides all that lower has there.
  function px.remove(path)
    if path == "/" or path == "" then return false end
    if reserved(path) then return false, "reserved name" end
    local there, mine = onLower(path), upper.exists(path)
    if there and mine and not upper.isDirectory(path) then
      --! The layer's own copy becomes the whiteout, so this works on a full
      --! disk. Removed first, a whiteout that did not fit brought lower's old
      --! version back.
      if not upper.rename(path, whiteoutPath(path)) then return false end
      local h = upper.open(whiteoutPath(path), "w")
      if h then upper.close(h) end
      return true
    end
    if there then
      local ok, err = whiteout(path)
      if not ok then return false, err end
    end
    if not mine then return there end
    if upper.isDirectory(path) then cowfs.wipe(upper, path) end
    return upper.remove(path) == true
  end

  function px.rename(from, to)
    if reserved(from) or reserved(to) then return false, "reserved name" end
    if not px.exists(from) then return false end
    if from == to then return true end
    if px.exists(to) or underFile(to) then return false end
    if px.isDirectory(from) then
      -- A lower directory has no cheap rename: every file would come up.
      if onLower(from) then return false, "cannot rename a directory on the lower layer" end
      parents(to)
      return upper.rename(from, to)
    end
    local ok, err = copyUp(from)
    if not ok then return false, err end
    parents(to)
    --! The old name is hidden before the file leaves it: a whiteout that did
    --! not fit afterwards left the file under both names.
    local there = onLower(from)
    if there then
      ok, err = whiteout(from)
      if not ok then return false, err end
    end
    if not upper.rename(from, to) then
      if there then upper.remove(whiteoutPath(from)) end
      return false
    end
    unhide(to)
    return true
  end

  --- What this overlay has changed, and what it hides: what a merge or a reset
  --- has to look at. Whiteouts come back as { path, removed = true }, and a new
  --- directory with nothing in it as { path, dir = true }: one with something
  --- in it is there because of what is in it. A path both removed and made
  --- again is listed removed first.
  function px.changes()
    local out = {}
    local function walk(dir)
      local n = 0
      for _, name in ipairs(upper.list(dir) or {}) do
        local bare = name:gsub("/$", "")
        local child = (dir == "/" and "" or dir:gsub("/$", "")) .. "/" .. bare
        n = n + 1
        if bare:sub(1, #WHITEOUT) == WHITEOUT then
          local d = split(child)
          out[#out + 1] = { path = d .. "/" .. bare:sub(#WHITEOUT + 1), removed = true }
        elseif upper.isDirectory(child) then
          if walk(child) == 0 and not onLower(child) then
            out[#out + 1] = { path = child, dir = true }
          end
        else
          out[#out + 1] = { path = child }
        end
      end
      return n
    end
    walk("/")
    table.sort(out, function(a, b)
      if a.path == b.path then return a.removed == true and not b.removed end
      return a.path < b.path
    end)
    return out
  end

  return px
end

--- `upper` emptied, for an overlay that starts clean each boot. Everything
--- under it goes, so this is only ever called on a directory of its own.
function cowfs.wipe(upper, dir)
  dir = dir or "/"
  for _, name in ipairs(upper.list(dir) or {}) do
    local bare = name:gsub("/$", "")
    local child = (dir == "/" and "" or dir:gsub("/$", "")) .. "/" .. bare
    if upper.isDirectory(child) then cowfs.wipe(upper, child) end
    upper.remove(child)
  end
end

--- Take away whatever on `upper` would hide `path`. A name that was refused
--- through the overlay was an ordinary file before there was one, so anything
--- that makes an overlay out of a used directory clears the way for what it
--- means to show.
function cowfs.unhide(upper, path)
  local p = path
  while p ~= "" and p ~= "/" do
    local dir, name = split(p)
    local w = dir .. "/" .. WHITEOUT .. name
    if upper.exists(w) then upper.remove(w) end
    p = dir
  end
end

--- Whiteouts that no longer hide anything, once `lower` has lost what they hid.
function cowfs.sweep(upper, lower, dir)
  dir = dir or "/"
  for _, name in ipairs(upper.list(dir) or {}) do
    local bare = name:gsub("/$", "")
    local child = (dir == "/" and "" or dir:gsub("/$", "")) .. "/" .. bare
    if bare:sub(1, #WHITEOUT) == WHITEOUT then
      local target = (dir == "/" and "" or dir:gsub("/$", "")) .. "/" .. bare:sub(#WHITEOUT + 1)
      if not lower.exists(target) then upper.remove(child) end
    elseif upper.isDirectory(child) then
      cowfs.sweep(upper, lower, child)
    end
  end
end

--- A directory of one disk, as a proxy of its own. This is the real /usr under
--- the package overlay: it goes straight to the disk, because fs would resolve
--- /usr back to the overlay it is part of.
function cowfs.sub(px, base)
  local function at(path)
    if path == "/" or path == "" then return base end
    return base .. (path:sub(1, 1) == "/" and "" or "/") .. path
  end
  local v = { address = tostring(px.address) .. ":" .. base }
  function v.exists(p) return px.exists(at(p)) end
  function v.isDirectory(p) return px.isDirectory(at(p)) end
  function v.size(p) return px.size(at(p)) end
  function v.lastModified(p) return px.lastModified(at(p)) end
  function v.list(p) return px.list(at(p)) end
  function v.makeDirectory(p) return px.makeDirectory(at(p)) end
  function v.remove(p) return px.remove(at(p)) end
  function v.rename(a, b) return px.rename(at(a), at(b)) end
  function v.open(p, mode) return px.open(at(p), mode) end
  v.read, v.write, v.seek, v.close = px.read, px.write, px.seek, px.close
  v.spaceTotal, v.spaceUsed = px.spaceTotal, px.spaceUsed
  function v.isReadOnly() return px.isReadOnly and px.isReadOnly() or false end
  return v
end

-- ── The root ─────────────────────────────────────────────────

--! Three things come from this: running from a read-only disk with the writes
--! on another; a kiosk that forgets everything at each boot, because `reset`
--! empties the layer; and trying something, then merging it or dropping it.
--! The layer can shadow /tos/kernel, so whoever can write to it can run code as
--! the kernel. That is why it is never mounted: diskmount passes over this disk
--! and securefs.mount refuses it, and a disk at /mnt is one a user can write to.
--! Take the disk out and the machine boots from the real root, which is the way
--! back from a layer that broke something.

cowfs.CONFIG = "/etc/overlay.cfg"
local LAYERS = "/tos-overlay"

local function layerDir(lower)
  return LAYERS .. "/" .. tostring(lower.address):sub(1, 8)
end

local function readAll(px, path)
  local h = px.open(path, "r")
  if not h then return nil end
  local parts = {}
  while true do
    local chunk = px.read(h, 4096)
    if not chunk then break end
    parts[#parts + 1] = chunk
  end
  px.close(h)
  return table.concat(parts)
end

--- What /etc/overlay.cfg asks for: the disk's address, and whether to reset.
function cowfs.parseConfig(text)
  if type(text) ~= "string" then return nil end
  local disk = text:match("disk=([%x%-]+)")
  return disk, disk ~= nil and text:match("reset=1") ~= nil
end

--- The same, off the real disk: what the next boot will do.
function cowfs.config(lower)
  return cowfs.parseConfig(readAll(lower, cowfs.CONFIG))
end

--- Written to the real disk, past any overlay: a boot reads it from there.
function cowfs.saveConfig(lower, disk, reset)
  local tmp = cowfs.CONFIG .. ".tmp"
  local h, err = lower.open(tmp, "w")
  if not h then return nil, err end
  local ok = lower.write(h, "disk=" .. disk .. "\n" .. (reset and "reset=1\n" or ""))
  lower.close(h)
  if not ok then
    lower.remove(tmp)
    return nil, "disk full"
  end
  if lower.exists(cowfs.CONFIG) then lower.remove(cowfs.CONFIG) end
  if not lower.rename(tmp, cowfs.CONFIG) then
    lower.remove(tmp)
    return nil, "could not write " .. cowfs.CONFIG
  end
  return true
end

--- The root for this boot. `chosen` is a disk picked at the read-only offer,
--- else /etc/overlay.cfg names one. Returns the overlay and what to keep in
--- _TOS.overlay, or nil and that, when there is no overlay to run on. The
--- layer is a directory named for the lower disk, so nothing else on the disk
--- is touched and one disk can serve several machines.
function cowfs.boot(lower, chosen, proxyOf)
  local disk, reset = chosen, false
  if not disk then disk, reset = cowfs.config(lower) end
  if not disk then return nil end
  local ok, px = pcall(proxyOf, disk)
  if not ok or not px then return nil, { missing = disk, reset = reset } end

  local dir = layerDir(lower)
  if not px.exists(dir) then px.makeDirectory(dir) end
  local upper = cowfs.sub(px, dir)
  local mark = dir .. ".drop"
  local dropped = reset or px.exists(mark)
  if dropped then
    cowfs.wipe(upper)
    px.remove(mark)
  end
  local root = cowfs.new(lower, upper, { address = lower.address,
    label = lower.getLabel and lower.getLabel() or nil })
  return root, { disk = disk, reset = reset, lower = lower, upper = upper,
                 root = root, layerDisk = px, mark = mark }
end

--! What a merge left behind is already on the real root, so when that is all
--! there is, there is nothing to forget. `overlay merge` calls this when it is
--! done, and a mark then would take with it whatever was written next, up to
--! the reboot.
--- Forget the layer at the next boot. Not now: the system is running on it.
function cowfs.drop(state)
  local left = state.left
  if left then
    local more = false
    for _, c in ipairs(state.root.changes()) do
      if c.removed or left[c.path] ~= state.upper.size(c.path) then more = true end
    end
    if not more then return true end
  end
  local h, err = state.layerDisk.open(state.mark, "w")
  if not h then return nil, err end
  state.layerDisk.close(h)
  return true
end

--- Take the empty directories under `dir` off the layer. How many entries it
--- has left; one that cannot be listed counts as having some.
local function prune(upper, dir)
  local list, n = upper.list(dir or "/"), 0
  if not list then return 1 end
  for _, name in ipairs(list) do
    local child = (dir or "") .. "/" .. name:gsub("/$", "")
    if not upper.isDirectory(child) or prune(upper, child) > 0 then
      n = n + 1
    else
      upper.remove(child)
    end
  end
  return n
end

--- `path` as a directory of the real disk, for a merge: a file that has the
--- name is one the overlay removed.
local function mkdirs(px, path)
  if path == "" or px.isDirectory(path) then return true end
  if not mkdirs(px, (split(path))) then return false end
  if px.exists(path) then px.remove(path) end
  px.makeDirectory(path)
  return px.isDirectory(path) == true
end

--! The layer used to be left for the next boot to wipe, along with everything
--! written after the merge. Now what was merged leaves it here. A file still
--! open stays, because its next write would go nowhere.
--!
--! The temp names are the ones fs.writeFileAtomic uses, which nothing else is
--! called, and the next boot treats them as it does those. It was
--! "<name>.tmp", which somebody's file can be.
--- Everything in the layer, onto the real disk, and then out of the layer: the
--- machine carries on with an empty one. Each file goes to a temp name first,
--- and the layer still wins until all of it is there, so stopping half way
--- loses nothing and running it again finishes the job.
function cowfs.merge(state)
  local lower, upper, root = state.lower, state.upper, state.root
  local list = root.changes()
  for _, c in ipairs(list) do
    if c.removed then
      if lower.isDirectory(c.path) then cowfs.wipe(lower, c.path) end
      if lower.exists(c.path) then lower.remove(c.path) end
      if lower.exists(c.path) then return nil, "cannot remove " .. c.path end
    elseif c.dir then
      if not mkdirs(lower, c.path) then return nil, "cannot make " .. c.path end
    else
      local data = readAll(upper, c.path)
      if not data then return nil, "cannot read " .. c.path end
      if not mkdirs(lower, (split(c.path))) then return nil, "cannot make the directory of " .. c.path end
      local tmp = c.path .. (lower.exists(c.path) and ".tos-tmp" or ".tos-part")
      local h, err = lower.open(tmp, "w")
      if not h then return nil, tostring(err) end
      local ok = lower.write(h, data)
      lower.close(h)
      if not ok or lower.size(tmp) ~= #data then
        lower.remove(tmp)
        return nil, "disk full at " .. c.path
      end
      if lower.exists(c.path) then lower.remove(c.path) end
      if not lower.rename(tmp, c.path) then return nil, "cannot replace " .. c.path end
    end
  end

  state.left = {}
  for i = #list, 1, -1 do
    local c = list[i]
    if c.removed then
      local dir, name = split(c.path)
      upper.remove(dir .. "/" .. WHITEOUT .. name)
    elseif root.openHandles(c.path) == 0 then
      upper.remove(c.path)
    end
    if not c.removed and upper.exists(c.path) then state.left[c.path] = upper.size(c.path) end
  end
  prune(upper)
  return #list
end

return cowfs
