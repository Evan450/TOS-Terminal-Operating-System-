-- SPDX-License-Identifier: GPL-3.0-or-later
-- Copyright (C) 2026 Discover! Interactive
-- ╔══════════════════════════════════════════════════════════╗
-- ║  TOS Shell - Copying and moving, without losing the file   ║
-- ║                                                            ║
-- ║  One answer for `cp`, `mv` and the file browser's paste,   ║
-- ║  move and rename. Each had its own, and each could destroy ║
-- ║  a file it was asked to move:                              ║
-- ║                                                            ║
-- ║   - a server on Windows or macOS sees notes.txt and        ║
-- ║     Notes.txt as ONE file. Copying one onto the other      ║
-- ║     emptied it, and "remove the target, then rename"       ║
-- ║     removed the only copy;                                 ║
-- ║   - a rename that a disk refuses falls back to copy and    ║
-- ║     remove. The copy was believed when it had not           ║
-- ║     happened (a file onto itself) or had stopped half way  ║
-- ║     (a full disk), and the original was removed anyway.    ║
-- ║                                                            ║
-- ║  So: nothing is replaced unless the caller says so, a copy ║
-- ║  is counted before anything is removed, and a file that is ║
-- ║  replaced is there until the new one is complete.          ║
-- ║  (test_cp_mv_safety.lua)                                   ║
-- ╚══════════════════════════════════════════════════════════╝

local M = {}

local function leaf(p) return p:match("([^/]+)/*$") or p end
local function parentOf(p)
  local d = p:match("^(.*)/[^/]+/*$")
  return (d == nil or d == "") and "/" or d
end

--- The names in a folder, without the trailing slashes, as a set; and why
--- that is not all of them, when the disk said so.
--! Whoever copies must look at the second: a share that is out of reach lists
--! nothing, with a reason, and a move of "nothing" deleted all of it.
local function namesIn(F, dir)
  local out = {}
  local list, why = F.list(dir)
  for _, n in ipairs(list or {}) do out[(tostring(n):gsub("/$", ""))] = true end
  if not list or why then why = leaf(dir) .. " could not be listed: " .. tostring(why or "no answer") end
  return out, why
end

--- Are these two paths one file? Different spellings of one name are, on a
--- disk that ignores case: such a disk says both exist and lists only one.
function M.same(F, a, b)
  a, b = F.normalize(a), F.normalize(b)
  if a == b then return true end
  if not a or not b or a:lower() ~= b:lower() then return false end
  if not (F.exists(a) and F.exists(b)) then return false end
  local at = ""
  local bs = b:gmatch("[^/]+")
  for pa in a:gmatch("[^/]+") do
    local pb = bs()
    if pa ~= pb then
      local there = namesIn(F, at == "" and "/" or at)
      return not (there[pa] and there[pb])
    end
    at = at .. "/" .. pa
  end
  return true
end

--- What the file really holds, counted by reading it: the check behind the
--- check, for a disk whose size() answers late.
local function countBytes(F, path)
  local h = F.open(path, "r")
  if not h then return nil end
  local n = 0
  while true do
    local chunk = h:read(4096)
    if not chunk or chunk == "" then break end
    n = n + #chunk
  end
  h:close()
  return n
end

--- The size of every file in `src`, by path, before it is copied: a log or a
--- chat that is written to meanwhile is longer afterwards, and the copy of
--- what was there is whole all the same.
local function sizesOf(F, src, into)
  into = into or {}
  if F.isDirectory(src) then
    into[src] = 0
    for name in pairs(namesIn(F, src)) do sizesOf(F, F.join(src, name), into) end
  else
    into[src] = F.size(src) or 0
  end
  return into
end

--- Did all of `src` arrive at `dst`? true, or false and what is missing.
--- `before` is sizesOf(src). With `all`, for a move, what was written to
--- `src` meanwhile must be there too, because `src` is removed next.
local function arrived(F, src, dst, before, all)
  if before and not all and not before[src] then return true end   -- made since
  if not F.exists(dst) then return false, "the copy is not there" end
  if F.isDirectory(src) then
    if not F.isDirectory(dst) then return false, "the copy is not a folder" end
    local names, short = namesIn(F, src)
    if short then return false, short end
    for name in pairs(names) do
      local ok, why = arrived(F, F.join(src, name), F.join(dst, name), before, all)
      if not ok then return false, why end
    end
    return true
  end
  local now, got = F.size(src) or 0, F.size(dst) or 0
  local want = before and before[src] or now
  if got < math.max(want, now) then got = countBytes(F, dst) or got end
  if all and got >= want and got < now then
    return false, leaf(src) .. " changed while it was being moved"
  end
  if got < want then
    return false, string.format("only %d of %d bytes of %s fitted", got, want, leaf(src))
  end
  return true
end

--- A name beside `path` that nothing is using.
local function spare(F, path)
  for i = 1, 99 do
    local p = path .. ".tos" .. i
    if not F.exists(p) then return p end
  end
end

--- Change only the case of a name. A disk that ignores case answers "that
--- exists" or does nothing, so it goes by way of another name.
local function respell(F, src, dst)
  local mid = spare(F, src)
  if not mid then return false, "no spare name in that folder" end
  local ok, why = F.rename(src, mid)
  if not ok or not F.exists(mid) then return false, tostring(why or "the disk refused the rename") end
  ok, why = F.rename(mid, dst)
  if ok and F.exists(dst) then return true end
  F.rename(mid, src)
  if F.exists(src) then return false, tostring(why or "the disk refused the new name") end
  return false, "the disk refused the new name, and the file is now " .. mid
end

--- A folder file by file, up to the first that fails, for its reason: F.copy
--- goes on to the end and answers how many it copied and how many not.
local function copyAll(F, src, dst)
  if not F.isDirectory(src) then return F.copy(src, dst) end
  local names, short = namesIn(F, src)
  if short then return false, short end
  local ok, why = F.makeDirectory(dst)
  if not ok and not F.isDirectory(dst) then return false, why end
  for name in pairs(names) do
    local from = F.join(src, name)
    ok, why = copyAll(F, from, F.join(dst, name))
    if not ok then
      return false, F.isDirectory(from) and why or name .. ": " .. tostring(why or "the copy failed")
    end
  end
  return true
end

--- Copy, count, and take the copy away again if it is short.
local function copyWhole(F, src, dst, all)
  local before = sizesOf(F, src)
  local ok, why = copyAll(F, src, dst)
  if ok then ok, why = arrived(F, src, dst, before, all) end
  if ok then return true end
  F.remove(dst)
  return false, tostring(why or "the copy failed")
end

--- Copy or move `src` to exactly `dst` (F is securefs, both paths absolute).
---   opts.move   remove the original once the copy has arrived
---   opts.force  replace a file that is already there
--- Returns true; or false, a sentence, and a kind: "missing", "same",
--- "exists", "inside", or nil for anything else. Whatever it refuses, both
--- files are as they were.
function M.put(F, src, dst, opts)
  opts = opts or {}
  local verb = opts.move and "moved" or "copied"
  if not F.exists(src) then return false, "No such file: " .. src, "missing" end
  if M.same(F, src, dst) then
    if opts.move and F.normalize(src) ~= F.normalize(dst) then return respell(F, src, dst) end
    return false, leaf(src) .. " is already there: that is the same file.", "same"
  end
  local isDir = F.isDirectory(src)
  if isDir then
    -- As the disk may fold the case, so does this: a folder copied into
    -- itself under another spelling never ends.
    local inside, up = false, parentOf(dst)
    while up ~= "/" do
      if M.same(F, src, up) then inside = true end
      up = parentOf(up)
    end
    if inside or F.normalize(src) == "/" then
      return false, "A folder cannot be " .. verb .. " into itself.", "inside"
    end
  end
  local parent = parentOf(dst)
  if not F.isDirectory(parent) then return false, "No such directory: " .. parent, "missing" end

  local there = F.exists(dst)
  if there then
    if not opts.force then
      return false, "Already exists: " .. dst .. ". Nothing was " .. verb .. ".", "exists"
    end
    if F.isDirectory(dst) and not isDir then
      return false, "There is a folder called " .. dst .. ". Nothing was " .. verb .. ".", "exists"
    elseif isDir and not F.isDirectory(dst) then
      return false, "There is a file called " .. dst .. ". Nothing was " .. verb .. ".", "exists"
    elseif isDir and opts.move then
      return false, "There is already a folder called " .. dst .. ". Nothing was moved.", "exists"
    end
  end

  if isDir and there then
    --! Into a folder that is there, one name at a time, so that each file it
    --! replaces is kept until its new one is whole. Copied as one tree, it
    --! opened them all for writing, and a full disk left them all empty.
    local names, bad, first = {}, 0, nil
    local set, short = namesIn(F, src)
    if short then bad, first = 1, short end
    for name in pairs(set) do names[#names + 1] = name end
    table.sort(names)
    for _, name in ipairs(names) do
      local ok, why = M.put(F, F.join(src, name), F.join(dst, name), { force = true })
      if not ok then bad, first = bad + 1, first or tostring(why) end
    end
    if bad == 0 then return true end
    if first:find("^Not all of it was copied: ") then return false, first end
    return false, "Not all of it was copied: " .. first
  end

  if there then
    -- Beside the old file first, so it is there until the new one is whole.
    local new = spare(F, dst)
    if not new then return false, "No spare name in " .. parent end
    local ok, why = copyWhole(F, src, new, opts.move)
    if ok then
      ok, why = F.remove(dst)
      if ok == false or F.exists(dst) then
        F.remove(new)
        return false, "Could not replace " .. dst .. ": " .. tostring(why or "the disk refused")
      end
      -- Gone with the target: one file under two names that same() could not
      -- tell (an accented letter in the other case). What was moved is dst.
      local one = not F.exists(src)
      if not F.rename(new, dst) or not F.exists(dst) then
        return false, "The new file is complete, but is called " .. new
      end
      if one then return true end
    elseif why:find("ERR_PATH_PROTECTED", 1, true) and F.writeFileAtomic then
      -- A settings file in /etc that may be written, in a folder that may
      -- not: only the kernel can put a second file beside it.
      local data = F.readFile(src)
      if not data then return false, "Cannot read " .. src end
      ok, why = F.writeFileAtomic(dst, data)
      if ok then ok, why = arrived(F, src, dst) end
      if not ok then return false, "Could not replace " .. dst .. ": " .. tostring(why) end
    else
      return false, why .. ". " .. dst .. " is unchanged."
    end
  else
    if opts.move and F.rename(src, dst) and F.exists(dst) and not F.exists(src) then return true end
    if F.exists(dst) then
      return false, "The disk moved only part of it. Look at both " .. src .. " and " .. dst .. "."
    end
    local ok, why = copyWhole(F, src, dst, opts.move)
    if not ok then return false, why .. ". Nothing was " .. verb .. "." end
  end

  if opts.move then
    local ok, why = F.remove(src)
    if ok == false or F.exists(src) then
      return false, "Copied to " .. dst .. ", but the original could not be removed: "
        .. tostring(why or "it is still there")
    end
  end
  return true
end

return M
