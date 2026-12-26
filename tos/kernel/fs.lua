-- SPDX-License-Identifier: GPL-3.0-or-later
-- Copyright (C) 2026 Discover! Interactive
-- ╔══════════════════════════════════════╗
-- ║  TOS Kernel - Filesystem Layer       ║
-- ╚══════════════════════════════════════╝

local component = require("component")

local fs = {}

-- Mount table: mountPoint -> filesystem proxy
local mounts = {}
local vacant = {}   -- mount points that nothing is mounted at any more
-- Boot filesystem (set during init)
local bootFS = nil

function fs.init(bfs)
  bootFS = bfs
  -- Mount boot drive as root
  mounts["/"] = bootFS
end

-- ============================================================
-- Path utilities
-- ============================================================

--- Normalize a path (resolve . and .., remove double slashes).
-- #SEC H28: also folds backslashes into forward slashes and rejects NUL
-- bytes outright. A path containing `\0` or backslashes used to slip
-- through every comparison-based ACL gate ("/etc\..\..\tos" would be a
-- single segment so the protected-set prefix check missed it). Returning
-- "/" on a tainted input fails closed — every downstream op then either
-- rejects or operates on root, which itself is protected.
function fs.normalize(path)
  -- nil / "" are a LEGITIMATE "no path given" → default to root. (Many
  -- callers rely on this, e.g. fs.join() of empty parts.)
  if path == nil or path == "" then return "/" end
  -- #SEC M-1 — TAINTED input must FAIL CLOSED, not collapse to "/" (the
  -- most-privileged boot-FS root). A wrong-typed path or one carrying a
  -- NUL byte (OC's filesystem proxy treats NUL as a truncator) now returns
  -- nil — an error sentinel that resolve() and every fs op reject — rather
  -- than silently routing the operation at the root filesystem.
  if type(path) ~= "string" then return nil end
  if path:find("\0", 1, true) then return nil end
  -- Fold backslashes to forward slashes BEFORE segmenting.
  path = path:gsub("\\", "/")
  -- Ensure leading slash
  if path:sub(1, 1) ~= "/" then path = "/" .. path end
  -- Split and resolve
  local parts = {}
  for segment in path:gmatch("[^/]+") do
    if segment == ".." then
      parts[#parts] = nil
    elseif segment ~= "." then
      parts[#parts + 1] = segment
    end
  end
  local result = "/" .. table.concat(parts, "/")
  return result
end

--- Split path into directory and filename
function fs.split(path)
  path = fs.normalize(path)
  if not path then return nil, nil end  -- #SEC M-1 — tainted path
  local dir, name = path:match("^(.-)([^/]+)$")
  if not dir or dir == "" then dir = "/" end
  return dir, name or ""
end

--- Join path segments
function fs.join(...)
  local parts = {...}
  return fs.normalize(table.concat(parts, "/"))
end

-- ============================================================
-- Mount management
-- ============================================================

--- Mount a filesystem at a path.
-- #SEC H27 — refuse to mount over a non-empty directory on the underlying
-- filesystem (would hide its contents from every caller). The kernel boot
-- code mounts "/" before any other path exists, so we explicitly allow
-- "/" itself (it is always the first mount). Other paths must be empty
-- or missing on the existing tree before the new proxy takes over.
function fs.mount(path, proxy, opts)
  path = fs.normalize(path)
  if not path then return false, "invalid mount path" end  -- #SEC M-1
  if mounts[path] then
    return false, "Already mounted at " .. path
  end
  --! opts.over is the one exception, for an overlay that keeps the directory's
  --! contents in view, which is what the rule exists to protect. Only kernel
  --! code holds this function: securefs.mount passes two arguments, always.
  if path ~= "/" and fs.exists(path) and not (opts and opts.over) then
    if fs.isDirectory(path) then
      local items = fs.list(path)
      if type(items) == "table" and #items > 0 then
        return false, "Refusing to mount over non-empty directory: " .. path
      end
    else
      return false, "Mount path is a file, not a directory: " .. path
    end
  end
  mounts[path], vacant[path] = proxy, nil
  return true
end

--- The root disk's proxy, for what has to reach the disk past a mount.
function fs.rootProxy() return mounts["/"] end

--- Unmount
function fs.unmount(path)
  path = fs.normalize(path)
  if not path then return false, "invalid path" end  -- #SEC M-1
  if path == "/" then return false, "Cannot unmount root" end
  local proxy = mounts[path]
  if proxy == nil then return false, "Not mounted: " .. path end
  mounts[path], vacant[path] = nil, true
  -- A proxy that keeps on-disk state of its own (TBFS marks its volume
  -- dirty at mount and clean at unmount) gets told. Managed OC filesystem
  -- components have no such method; nothing here depends on one existing.
  -- Without this, `umount` dropped the table entry and every TBFS volume
  -- stayed flagged "not cleanly unmounted" forever. (test_fs_unmount_hook.lua)
  if type(proxy) == "table" and type(proxy.unmount) == "function" then
    pcall(proxy.unmount)
  end
  return true
end

--- Tell every mounted volume that keeps state of its own that the machine is
--- going down. The mounts stay; nothing may be written after this.
function fs.sayGoodbye()
  for _, proxy in pairs(mounts) do
    if type(proxy) == "table" and type(proxy.unmount) == "function" then
      pcall(proxy.unmount)
    end
  end
end

--- Resolve a path to (filesystem_proxy, relative_path)
local function resolve(path)
  path = fs.normalize(path)
  if not path then return nil end  -- #SEC M-1 — tainted path: no proxy, fail closed
  -- Find longest matching mount point
  local bestMount = "/"
  local bestLen = 1
  for mp in pairs(mounts) do
    if #mp > bestLen then
      -- Match root "/" or prefix with boundary (e.g., /mnt/data must not match /mnt/data2)
      if mp == "/" or (path:sub(1, #mp) == mp and (#path == #mp or path:sub(#mp + 1, #mp + 1) == "/")) then
        bestMount = mp
        bestLen = #mp
      end
    end
  end
  local relPath = path:sub(bestLen + 1)
  if relPath == "" then relPath = "/" end
  if relPath:sub(1, 1) ~= "/" then relPath = "/" .. relPath end
  return mounts[bestMount], relPath, bestMount
end

--! What was mounted under /mnt leaves its path behind when it goes: in an open
--! editor, in the folder a prompt is in, in a job. Writing there made the
--! folder on the BOOT disk and said "Saved"; and the disk came back under
--! another name, because that folder now held its own. So nothing is written
--! below /mnt/NAME while nothing is mounted there, unless it is a folder that
--! somebody made on the boot disk. (test_disk_gone.lua)
--- Why `path` must not be written, or nil when it may.
local function nowhere(path)
  path = fs.normalize(path)
  local at = path and path:match("^/mnt/[^/]+")
  if not at then return nil end
  local _, _, mount = resolve(path)
  if mount ~= "/" then return nil end
  if vacant[at] or (path ~= at and not fs.exists(at)) then
    return "nothing is mounted at " .. at .. " (is the disk in?)"
  end
end

--- An error as a person should read it.
local function plain(err)
  err = tostring(err)
  return err:find("no such component", 1, true) and "the disk was taken out" or err
end

-- ============================================================
-- File operations
-- ============================================================

--! A mount point's PARENTS exist whether or not the disk below has them.
--! TOS mounts a disk at /mnt/<label> without creating /mnt on the boot
--! disk, so /mnt was a directory nobody could see: `ls /mnt` said "no such
--! file" with two floppies mounted under it (headless machine,
--! 2026-10-09), and the file browser and `cd` agreed. OpenOS shows mount
--! paths as directories; so does this, by answering for every proper
--! ancestor of a mount point and listing the mount names among what the
--! disk below really holds. (test_fs_mount_parents.lua)
--- The names of the mount points directly under `path` ("disk1/" ...),
--- as a set; nil when there are none.
local function mountChildren(path)
  local norm = fs.normalize(path)
  if not norm then return nil end
  local prefix = norm == "/" and "/" or norm .. "/"
  local out = nil
  for mp in pairs(mounts) do
    if mp ~= norm and #mp > #prefix and mp:sub(1, #prefix) == prefix then
      local child = mp:sub(#prefix + 1):match("^[^/]+")
      if child then
        out = out or {}
        out[child .. "/"] = true
      end
    end
  end
  return out
end

function fs.exists(path)
  local proxy, rel = resolve(path)
  if not proxy then return false end
  local ok, result = pcall(proxy.exists, rel)
  if ok and result then return result end
  return mountChildren(path) ~= nil
end

function fs.isDirectory(path)
  local proxy, rel = resolve(path)
  if not proxy then return false end
  local ok, result = pcall(proxy.isDirectory, rel)
  if ok and result then return result end
  return mountChildren(path) ~= nil
end

--! A listing that failed is {} AND a reason. The {} alone is what a folder
--! with nothing in it gives, and a move that cannot tell the two apart copies
--! nothing and then deletes the source. (test_netfs_honest.lua)
function fs.list(path)
  local proxy, rel = resolve(path)
  if not proxy then return {}, "No filesystem" end
  local ok, result, lerr = pcall(proxy.list, rel)
  if not ok then result, lerr = {}, tostring(result)
  elseif type(result) ~= "table" then result = {} end
  local extra = mountChildren(path)
  if extra then
    -- /mnt need not exist on the disk below it to hold mounts: no failure.
    if lerr and not select(2, pcall(proxy.exists, rel)) then lerr = nil end
    -- A copy, then the mount names the disk below does not already list.
    local merged, seen = {}, {}
    for _, name in ipairs(result) do
      merged[#merged + 1] = name
      seen[(tostring(name):gsub("/$", ""))] = true
    end
    local add = {}
    for name in pairs(extra) do
      if not seen[(name:gsub("/$", ""))] then add[#add + 1] = name end
    end
    table.sort(add)
    for _, name in ipairs(add) do merged[#merged + 1] = name end
    return merged, lerr
  end
  return result, lerr
end

--! CREATES PARENTS. The layer below does not, on any backend TOS runs on.
--!
--! OpenComputers' managed filesystem component is single-level: the
--! disk-backed one calls Java's File.mkdir() (not mkdirs()), and the
--! in-memory one resolves the parent and fails when it is absent. OpenOS
--! is the same by construction -- lib/core/full_filesystem.lua hands the
--! path straight to node.fs.makeDirectory, and OpenOS's own `mkdir` has
--! no -p flag at all.
--!
--! Several places in TOS believed otherwise. pkg.init() said in a comment
--! that "the OC proxy creates parents recursively, so a single call covers
--! /var, /var/pkg, /var/pkg/installed" and then made exactly that call:
--! on a fresh managed disk it failed and logged a warning, because
--! /var/pkg did not exist yet. backup.lua hand-rolled the segment loop
--! because it had found out. TBFS grew its own recursion for the same
--! reason, which left the two backends disagreeing -- code written
--! against a raw drive would break when moved to a managed one.
--!
--! So the guarantee lives HERE, once, where every caller already is.
--! Below this line the proxies stay single-level and portable.
--!
--! The return value is unchanged: true when this call created the final
--! directory, false when it was already there (what the OC proxy returns,
--! and what callers test). (test_fs_mkdir_parents.lua)
function fs.makeDirectory(path)
  local norm = fs.normalize(path)
  if not norm then return false, "invalid path" end   -- #SEC M-1
  if norm == "/" then return false, "already exists" end
  local no = nowhere(norm)
  if no then return false, no end

  local acc, created = "", false
  for seg in norm:gmatch("[^/]+") do
    acc = acc .. "/" .. seg
    if fs.exists(acc) then
      -- A FILE in the way is not a parent, and silently treating it as one
      -- would have the caller write into a path that does not exist.
      if not fs.isDirectory(acc) then
        return false, "not a directory: " .. acc
      end
      created = false
    else
      local proxy, rel = resolve(acc)
      if not proxy then return false, "No filesystem" end
      local ok, result = pcall(proxy.makeDirectory, rel)
      if not ok then return false, tostring(result) end
      if result == false then
        -- The backend refused a level we know is missing (read-only,
        -- out of space). Report the level, not just "false".
        return false, "could not create " .. acc
      end
      created = true
    end
  end
  if not created then return false, "already exists" end
  return true
end

function fs.remove(path)
  path = fs.normalize(path)
  if not path then return false, "invalid path" end  -- #SEC M-1 (don't let resolve() re-default nil to "/")
  -- Prevent deleting mount points directly
  if mounts[path] then
    return false, "Cannot delete a mount point (use umount)"
  end
  local proxy, rel = resolve(path)
  if not proxy then return false, "No filesystem" end
  local ok, result, why = pcall(proxy.remove, rel)
  if not ok then return false, tostring(result) end
  return result, why
end

--! On a Windows or macOS host notes.txt and NOTES.TXT are one file, and a
--! program that asks only whether the two PATHS differ will copy a file onto
--! itself (which empties it) or delete the "old one" before a rename (which
--! deletes the only one). Asked of the disk rather than of the letters: two
--! names that are both there, and not both in the listing, are one. Any
--! other spelling a host folds is found the same way.
--- Are these two paths the same file or directory?
function fs.sameFile(a, b)
  local pa, ra = resolve(a)
  local pb, rb = resolve(b)
  if not pa or pa ~= pb then return false end
  if ra == rb then return true end
  local at, theirs = "", rb:gmatch("[^/]+")
  for mine in ra:gmatch("[^/]+") do
    local other = theirs()
    if not other then return false end
    if mine ~= other then
      for _, name in ipairs({ mine, other }) do
        local ok, there = pcall(pa.exists, at .. "/" .. name)
        if not (ok and there) then return false end
      end
      local ok, names = pcall(pa.list, at == "" and "/" or at)
      local found = {}
      for _, name in ipairs(ok and type(names) == "table" and names or {}) do
        found[(name:gsub("/$", ""))] = true
      end
      if found[mine] and found[other] then return false end
    end
    at = at .. "/" .. mine
  end
  return theirs() == nil
end

function fs.rename(from, to)
  from = fs.normalize(from)
  to = fs.normalize(to)
  if not from or not to then return false, "invalid path" end  -- #SEC M-1
  -- Prevent renaming mount points
  if mounts[from] then
    return false, "Cannot rename a mount point"
  end
  local no = nowhere(to)
  if no then return false, no end
  local proxyFrom, relFrom = resolve(from)
  local proxyTo, relTo = resolve(to)
  if not proxyFrom then return false, "Source not found" end
  if proxyFrom ~= proxyTo then
    return false, "Cannot rename across filesystems"
  end
  local ok, result, why = pcall(proxyFrom.rename, relFrom, relTo)
  if not ok then return false, tostring(result) end
  return result, why
end

function fs.size(path)
  local proxy, rel = resolve(path)
  if not proxy then return 0 end
  local ok, result = pcall(proxy.size, rel)
  return ok and result or 0
end

function fs.lastModified(path)
  local proxy, rel = resolve(path)
  if not proxy then return 0 end
  local ok, result = pcall(proxy.lastModified, rel)
  return ok and result or 0
end

--! The real time, in seconds since 1970, or nil. OpenComputers' os.time() is
--! the in-game clock, 72 seconds to the real one, and nothing else in its
--! sandbox tells the time. A file's modification stamp does: the host writes
--! it in real milliseconds, which is why `ls -l` was right while `date` said
--! 1970. So write nothing to the RAM disk and read when that happened. The
--! tmpfs, so no drive pays for it. (test_host_time.lua)
function fs.hostTime()
  local path = "/tmp/.host-time"
  if not fs.exists("/tmp") then return nil end
  local okW = pcall(fs.writeFile, path, "")
  if not okW then return nil end
  local ms = fs.lastModified(path)
  pcall(fs.remove, path)
  -- Anything before 2001 is not a real stamp: a filesystem that has no clock
  -- answers 0, and a game-time answer must not pass for the date.
  if type(ms) == "number" and ms > 978307200000 then return math.floor(ms / 1000) end
  return nil
end

-- Cooperative slice (#REV multi-seat freeze), resolved lazily — fs
-- loads BEFORE kernel.process at boot. Called between whole-file
-- operations only (never mid-file), so per-file atomicity within one
-- resume is preserved; a no-op outside a yieldable process.
local coopProc = nil
local function coopYield()
  if coopProc == nil then
    local okP, m = pcall(require, "kernel.process")
    coopProc = (okP and m and m.yieldCooperative) and m or false
  end
  if coopProc then coopProc.yieldCooperative() end
end

-- ============================================================
-- File I/O
-- ============================================================

local function readWhole(path)
  local proxy, rel = resolve(path)
  if not proxy then return nil, "No filesystem" end
  local ok0, exists = pcall(proxy.exists, rel)
  if not ok0 or not exists then return nil, "File not found: " .. path end
  local h, err = proxy.open(rel, "r")
  if not h then return nil, err end
  local chunks = {}
  -- #MEM — table.concat runs INSIDE the pcall: on a tight heap the concat
  -- itself is the allocation most likely to raise ("not enough memory for
  -- buffer allocation"), and outside the pcall it escaped as a kernel
  -- panic (crash-24/41: verify → readFile → concat). Callers see nil+err.
  local readOk, result = pcall(function()
    repeat
      local chunk = proxy.read(h, 4096)
      if chunk then chunks[#chunks + 1] = chunk end
    until not chunk
    return table.concat(chunks)
  end)
  proxy.close(h)
  chunks = nil
  if not readOk then return nil, tostring(result) end
  return result
end

--! The concat at the end of a read fails on garbage that any other allocation
--! would have had collected first (hal.reclaim says why): a command read its
--! own files five times and not the sixth. So once more after a collection.
--! (test_fs_read_low_memory.lua)
--- Read entire file as string
function fs.readFile(path)
  local data, err = readWhole(path)
  if data or not tostring(err):find("not enough memory", 1, true) then return data, err end
  local okH, hal = pcall(require, "kernel.hal")
  if okH and type(hal) == "table" and hal.reclaim and hal.reclaim() then return readWhole(path) end
  return nil, err
end

--! A FAILED WRITE HAS TWO SHAPES, AND pcall ONLY SEES ONE. OC hands soft
--! errors back as VALUES, not raises: OpenOS reports a full disk as
--! `write() -> nil, "not enough space"` (lib/buffer.lua), and some proxies
--! answer `false, err`. `local ok = pcall(proxy.write, ...)` sees ok=true
--! for both and threw the reason away, so writeFile returned true having
--! written nothing -- and open(path,"w") had ALREADY truncated the file.
--!
--! writeFileAtomic is built on this, so the guard whose whole job is
--! "either the intact old file or the intact new one" removed the good
--! file and renamed an empty temp over it, reporting success. On a full
--! disk that is how /etc/users.dat, the elevate DB and the trust DB get
--! zeroed. init.lua's copier already caught both shapes ("#REV finding
--! #5"); this brings the kernel's own writers in line.
--! (test_fs_write_full.lua)
local function writeAll(proxy, h, content)
  local ok, res, werr = pcall(proxy.write, h, content)
  if not ok then return false, tostring(res) end
  -- A proxy that returns nothing at all is the historical success shape;
  -- only an explicit nil/false answer means the write was refused.
  if res == false or (res == nil and werr ~= nil) then
    return false, tostring(werr or "write refused")
  end
  return true
end

--! Opening a file for writing empties it, so a disk with no room for the new
--! contents is one to find out about before that and not after: every program
--! that saves with plain writeFile lost the blueprint, list or settings from
--! before when a save on a full disk failed. The bytes the old file gives back
--! count, so whatever fits is still written. nil when it fits, or when the
--! disk does not say; otherwise the reason it does not. (test_fs_write_full.lua)
local function noRoom(proxy, rel, size)
  local okT, total = pcall(proxy.spaceTotal)
  local okU, used = pcall(proxy.spaceUsed)
  if not (okT and okU and type(total) == "number" and type(used) == "number") or total <= 0 then
    return nil
  end
  local okS, old = pcall(proxy.size, rel)
  local room = total - used + (okS and type(old) == "number" and old or 0)
  -- A pool has room on one disk and the file on another, and an overlay gets
  -- none back for a file of the disk below. Those answer for themselves.
  if proxy.roomFor then
    local okR, n = pcall(proxy.roomFor, rel)
    if okR and type(n) == "number" then room = n end
  end
  local short = size - room
  if short <= 0 then return nil end
  return string.format("not enough space (%d bytes short); the old file was kept", math.ceil(short))
end

local function there(proxy, rel)
  local ok, yes = pcall(proxy.exists, rel)
  return ok and yes == true
end

--! writeAll's two shapes, for closing a file that was written to: a share holds
--! the last block back until then, so close() is where a full disk on the
--! other machine is first heard of. Ignored, `cp` said "Copied" over an empty
--! file and `mv` deleted the original. (test_netfs_honest.lua)
local function closeWritten(proxy, h)
  local ok, res, cerr = pcall(proxy.close, h)
  if not ok then return false, tostring(res) end
  if res == false or (res == nil and cerr ~= nil) then
    return false, tostring(cerr or "could not finish the file")
  end
  return true
end

--- Write string to file (overwrite)
function fs.writeFile(path, content)
  local proxy, rel = resolve(path)
  if not proxy then return false, "No filesystem" end
  local no = nowhere(path)
  if no then return false, no end
  -- Ensure parent directory exists
  local dir = rel:match("^(.+)/[^/]+$")
  if dir and dir ~= "" then
    local ok0, isDir = pcall(proxy.isDirectory, dir)
    if not ok0 or not isDir then pcall(proxy.makeDirectory, dir) end
  end
  local had = there(proxy, rel)
  local full = had and type(content) == "string" and noRoom(proxy, rel, #content)
  if full then return false, "Write failed: " .. full end
  local h, err = proxy.open(rel, "w")
  if not h then return false, err end
  local ok, werr = writeAll(proxy, h, content)
  local cok, cerr = closeWritten(proxy, h)
  if not (ok and cok) then
    if not had then pcall(proxy.remove, rel) end   -- nothing, not a part of it
    return false, "Write failed: " .. tostring(werr or cerr)
  end
  return true
end

--- Append to file
function fs.appendFile(path, content)
  local proxy, rel = resolve(path)
  if not proxy then return false, "No filesystem" end
  local no = nowhere(path)
  if no then return false, no end
  local h, err = proxy.open(rel, "a")
  if not h then return false, err end
  local ok, werr = writeAll(proxy, h, content)
  local cok, cerr = closeWritten(proxy, h)
  if not (ok and cok) then return false, "Write failed: " .. tostring(werr or cerr) end
  return true
end

-- ============================================================
-- Atomic write + crash recovery (power-loss corruption guard)
-- ============================================================
-- writeFileAtomic writes the FULL new content to a sibling temp file,
-- then replaces the target with a single rename. A power cut therefore
-- leaves EITHER the intact old file OR the intact new file — never a
-- truncated half-write (the failure mode that bricks /etc/users.dat and
-- friends when the machine is yanked mid-save). The one lossy window
-- (between removing the old file and renaming the temp in) is repaired at
-- boot by fs.recoverAtomic().
--! The first save of a file has nothing to replace, and gets the other name.
--! A temp without its file is then always a finished one. With one name for
--! both, a first save stopped half way looked the same, and boot gave the half
--! its real name. (test_power_state.lua)
local ATOMIC_SUFFIX, FIRST_SUFFIX = ".tos-tmp", ".tos-part"

function fs.writeFileAtomic(path, content)
  path = fs.normalize(path)
  if not path then return false, "invalid path" end
  --! A disk removes a folder with all that is in it, and the replace below is a
  --! remove. A plain write is refused by the disk itself.
  if fs.isDirectory(path) then return false, "there is a folder with that name" end
  local old = fs.exists(path)
  local tmp = path .. (old and ATOMIC_SUFFIX or FIRST_SUFFIX)
  local ok, err = fs.writeFile(tmp, content)
  if not ok then
    pcall(fs.remove, tmp)
    return false, err or "temp write failed"
  end
  -- Remove-then-rename: OC's rename is not guaranteed to overwrite an
  -- existing destination across host platforms, so clear it first.
  --! Judged by whether the file is GONE, not by pcall: fs.remove reports a
  --! refusal as `false, err` and never raises, so `pcall(fs.remove, path)`
  --! was always true and this branch could not run. A target that would
  --! not go (read-only disk, a mount point) then failed later as a
  --! misleading "rename failed", with the temp left behind until the next
  --! boot's recoverAtomic. (test_fs_write_full.lua)
  if old then
    pcall(fs.remove, path)
    if fs.exists(path) then
      pcall(fs.remove, tmp)
      return false, "cannot replace target"
    end
  end
  local mok, merr = fs.rename(tmp, path)
  if not mok then
    -- With the old one gone the temp is the only copy, and boot finishes it.
    if not old then pcall(fs.remove, tmp) end
    return false, "rename failed: " .. tostring(merr)
  end
  return true
end

-- Repair interrupted atomic writes for the given base paths. A temp with
-- no base file = crash mid-replace ⇒ promote the (complete) temp. Both
-- present = stale temp from an aborted write ⇒ discard. Returns
-- (recovered, cleaned). fs.sweepAtomic finds the paths; boot calls that.
function fs.recoverAtomic(paths)
  local recovered, cleaned = 0, 0
  for _, base in ipairs(paths or {}) do
    base = fs.normalize(base)
    if base then
      local tmp = base .. ATOMIC_SUFFIX
      if fs.exists(tmp) then
        if fs.exists(base) then
          pcall(fs.remove, tmp); cleaned = cleaned + 1
        else
          local pok, fok = pcall(fs.rename, tmp, base)
          if pok and fok then recovered = recovered + 1 end
        end
      end
    end
  end
  return recovered, cleaned
end

--! What cannot be read is not always damaged (a machine short of memory
--! answers the same for a good file), and what is damaged can often be put
--! right by hand. Neither can be done once it has been written over.
--- Keep a file that would not read as <path>.bad (.bad2, ... when there is one
--- already). Returns its new name, or nil and why.
function fs.setAside(path)
  local n = 1
  while n < 100 do
    local to = path .. ".bad" .. (n > 1 and n or "")
    if not fs.exists(to) then
      local ok, why = fs.rename(path, to)
      if ok then return to end
      return nil, why or "the disk refused"
    end
    n = n + 1
  end
  return nil, "there are too many already"
end

--! By what is on the disk, not by a list. Boot had a list of five names, one of
--! them wrong (/etc/cron.db: cron writes cron.dat), and repair deleted every
--! temp that was not on it, so an interrupted cron save lost every job with
--! the whole file sitting there under its temp name. A list on this side
--! cannot follow what the rest of the system, and every add-on, saves with
--! writeFileAtomic; the suffix can.
local SWEEP_DIRS = 300   -- each directory is a tick on a real disk
--- Finish or clear every interrupted atomic write in `dirs`, and in what is
--- under them when `deep`. Returns (recovered, cleaned), as recoverAtomic.
function fs.sweepAtomic(dirs, deep)
  local recovered, cleaned, looked = 0, 0, 0
  local function look(dir)
    looked = looked + 1
    if looked > SWEEP_DIRS then return end
    for _, name in ipairs(fs.list(dir)) do
      if name:sub(-1) == "/" then
        if deep then look(fs.join(dir, name)) end
      elseif #name > #ATOMIC_SUFFIX and name:sub(-#ATOMIC_SUFFIX) == ATOMIC_SUFFIX then
        local r, c = fs.recoverAtomic({ fs.join(dir, name:sub(1, -#ATOMIC_SUFFIX - 1)) })
        recovered, cleaned = recovered + r, cleaned + c
      elseif #name > #FIRST_SUFFIX and name:sub(-#FIRST_SUFFIX) == FIRST_SUFFIX then
        pcall(fs.remove, fs.join(dir, name)); cleaned = cleaned + 1
      end
    end
  end
  for _, dir in ipairs(dirs) do look(dir) end
  return recovered, cleaned
end

--! #MEM (pentest, Sep 2026) — copy a FILE a block at a time. fs.copy read
--! the whole source into one string (holding every chunk AND the joined
--! copy while readFile concatenated) and wrote it back out, so copying a
--! file needed its size in heap, more than once: a 150 KB file could not be
--! copied on a 256 KB machine at all, and `cp` of a big log could take the
--! kernel down with it. This holds one 4 KB block. Copying a path onto
--! itself is a no-op, because opening the destination "w" would truncate
--! the source before the first read (test_fs_copy_stream.lua). The same file
--! under another spelling is refused: there is no copy to report, and a
--! caller that goes on to delete the source would delete the only one. What
--! does not fit is refused before the destination is opened, and a new file
--! that could not be finished is removed. (test_fs_copy_safe.lua)
local COPY_BLOCK = 4096
function fs.copyFile(src, dst)
  src = fs.normalize(src)
  dst = fs.normalize(dst)
  if not src or not dst then return false, "invalid path" end  -- #SEC M-1
  if src == dst then return true end
  local no = nowhere(dst)
  if no then return false, no end
  local sProxy, sRel = resolve(src)
  local dProxy, dRel = resolve(dst)
  if not sProxy or not dProxy then return false, "No filesystem" end
  local okE, exists = pcall(sProxy.exists, sRel)
  if not okE or not exists then return false, "File not found: " .. src end
  if fs.sameFile(src, dst) then return false, src .. " and " .. dst .. " are the same file" end
  local had = there(dProxy, dRel)
  if had then
    local okS, size = pcall(sProxy.size, sRel)
    local full = okS and type(size) == "number" and noRoom(dProxy, dRel, size)
    if full then return false, full end
  end
  local dir = dRel:match("^(.+)/[^/]+$")
  if dir and dir ~= "" then
    local ok0, isDir = pcall(dProxy.isDirectory, dir)
    if not ok0 or not isDir then pcall(dProxy.makeDirectory, dir) end
  end
  local hin, ierr = sProxy.open(sRel, "r")
  if not hin then return false, ierr end
  local hout, oerr = dProxy.open(dRel, "w")
  if not hout then pcall(sProxy.close, hin); return false, oerr end
  local ok, err = pcall(function()
    while true do
      local chunk = sProxy.read(hin, COPY_BLOCK)
      if not chunk then return end
      --! `w == false` alone missed the shape OpenOS actually produces on a
      --! full disk -- write() -> nil, "not enough space" -- so the copy ran
      --! to completion and reported success having written nothing. Share
      --! the same two-shape test as writeFile. (test_fs_write_full.lua)
      local okW, werr = writeAll(dProxy, hout, chunk)
      if not okW then error(tostring(werr), 0) end
      coopYield()
    end
  end)
  pcall(sProxy.close, hin)
  local cok, cerr = closeWritten(dProxy, hout)
  if not (ok and cok) then
    if not had then pcall(dProxy.remove, dRel) end
    return false, plain(ok and "Write failed: " .. cerr or err)
  end
  return true
end

--- Is `path` the directory `dir`, or somewhere under it, however spelt?
function fs.isWithin(path, dir)
  path, dir = fs.normalize(path), fs.normalize(dir)
  if not path or not dir then return false end
  if dir == "/" or path == dir or path:sub(1, #dir + 1) == dir .. "/" then return true end
  local _, depth = dir:gsub("/", "")
  local head = path:match("^" .. ("/[^/]+"):rep(depth))
  return head ~= nil and fs.sameFile(head, dir)
end

--- Copy a file from src to dst (handles cross-filesystem copies)
function fs.copy(src, dst)
  src = fs.normalize(src)
  dst = fs.normalize(dst)
  if not src or not dst then return false, "invalid path" end  -- #SEC M-1
  -- If source is a directory, use recursive copy
  if fs.isDirectory(src) then
    return fs.copyRecursive(src, dst)
  end
  return fs.copyFile(src, dst)
end

--- Recursively copy a directory tree from src to dst.
-- Creates the destination directory and copies all files and subdirectories.
-- @param src string: Source directory path
-- @param dst string: Destination directory path
-- @return boolean, string: success or false + error
function fs.copyRecursive(src, dst)
  src = fs.normalize(src)
  dst = fs.normalize(dst)
  if not src or not dst then return false, "invalid path" end  -- #SEC M-1

  if not fs.exists(src) then
    return false, "Source not found: " .. src
  end
  if not fs.isDirectory(src) then
    -- Single file, just copy it
    return fs.copy(src, dst)
  end

  -- Prevent copying a directory into itself. "/" contains every
  -- destination; the prefix test below cannot see that (the boundary it
  -- looks for would be "//"), and `cp / /x` recursed until the disk filled.
  if fs.isWithin(dst, src) then
    return false, "Cannot copy a directory into itself"
  end

  local no = nowhere(dst)
  if no then return false, no end
  -- Create destination directory
  if not fs.exists(dst) then
    local ok, err = fs.makeDirectory(dst)
    if not ok then return false, "Cannot create directory: " .. tostring(err) end
  end

  -- Iterate contents
  local items, lerr = fs.list(src)
  if not items or lerr then return false, "Cannot list " .. src .. ": " .. tostring(lerr) end

  local copied, failed = 0, 0
  for _, name in ipairs(items) do
    coopYield()   -- between files: big trees stop freezing other seats
    -- Strip trailing slash from directory names (OC fs.list may include it)
    local cleanName = name:match("^(.-)/?$") or name
    if cleanName ~= "" then
      local srcPath = fs.join(src, cleanName)
      local dstPath = fs.join(dst, cleanName)

      if fs.isDirectory(srcPath) then
        local ok, err = fs.copyRecursive(srcPath, dstPath)
        if ok then copied = copied + 1 else failed = failed + 1 end
      else
        if fs.copyFile(srcPath, dstPath) then copied = copied + 1 else failed = failed + 1 end
      end
    end
  end

  if failed > 0 then
    return false, string.format("Copied %d items, %d failed", copied, failed)
  end
  return true
end

--- Open a file handle (low-level)
function fs.open(path, mode)
  local proxy, rel = resolve(path)
  if not proxy then return nil, "No filesystem" end
  local no = mode and not mode:find("r", 1, true) and nowhere(path)
  if no then return nil, no end
  local h, err = proxy.open(rel, mode or "r")
  if not h then return nil, err end
  -- Return a wrapper with read/write/close
  return {
    handle = h,
    proxy  = proxy,
    read = function(self, n)
      return proxy.read(h, n or 4096)
    end,
    write = function(self, data)
      return proxy.write(h, data)
    end,
    close = function(self)
      return proxy.close(h)
    end,
    seek = function(self, whence, offset)
      return proxy.seek(h, whence, offset)
    end,
  }
end

-- Disk space info
function fs.spaceTotal(path)
  local proxy = resolve(path or "/")
  if not proxy then return 0 end
  local ok, result = pcall(proxy.spaceTotal)
  return ok and result or 0
end

function fs.spaceUsed(path)
  local proxy = resolve(path or "/")
  if not proxy then return 0 end
  local ok, result = pcall(proxy.spaceUsed)
  return ok and result or 0
end

function fs.spaceFree(path)
  return fs.spaceTotal(path) - fs.spaceUsed(path)
end

-- List mount points
function fs.mounts()
  local result = {}
  for mp, proxy in pairs(mounts) do
    local label = "Unnamed"
    pcall(function() label = proxy.getLabel() or "Unnamed" end)
    local total, used = 0, 0
    pcall(function() total = proxy.spaceTotal() end)
    pcall(function() used = proxy.spaceUsed() end)
    -- How many file handles the driver has open, when it can say. Used by
    -- `drive` to decide whether unmounting for a format/fsck/defrag is
    -- safe to do without asking. A proxy that cannot answer reports nil,
    -- which callers must treat as "unknown", not as "idle".
    local openFiles = nil
    if type(proxy) == "table" and type(proxy.openHandles) == "function" then
      local okH, n = pcall(proxy.openHandles)
      if okH and type(n) == "number" then openFiles = n end
    end
    result[#result + 1] = {
      mountPoint = mp,
      label      = label,
      address    = proxy.address,
      total      = total,
      used       = used,
      openFiles  = openFiles,
    }
  end
  return result
end

return fs
