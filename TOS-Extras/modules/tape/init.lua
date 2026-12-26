-- SPDX-License-Identifier: GPL-3.0-or-later
-- Copyright (C) 2026 Discover! Interactive
-- ╔══════════════════════════════════════╗
-- ║  TOS Module: tape                    ║
-- ║  General Computronics tape control   ║
-- ║  (formerly "tape-storage")           ║
-- ╚══════════════════════════════════════╝
-- Provides file archival, restore, hex dump, and raw I/O
-- for Computronics tape drives used as data storage media.
--
-- Tape data format (per archived entry):
--   [4]  Magic      "TOS\x01"
--   [1]  Version    0x01
--   [1]  Flags      bit 0 = directory entry (no data)
--   [2]  Path len   uint16 big-endian
--   [N]  Path       UTF-8 path string
--   [4]  Data len   uint32 big-endian  (0 for dirs)
--   [4]  Checksum   CRC-like sum of data bytes
--   [D]  Data       raw file bytes
-- End-of-archive marker: "TOS\x00" (4 bytes)

local component = require("component")
local computer   = require("computer")
-- `fs` is provided by the sandbox as a session-bound securefs proxy
-- (cap "fs.read" + "fs.write" declared in module.cfg). Archive/restore
-- operations therefore enforce the invoking user's permissions rather
-- than running with raw kernel fs privileges.
local fs         = fs  -- luacheck: ignore

local mod = {}

-- ── Constants ────────────────────────────────────────────
local MAGIC     = "TOS\x01"
local EOA       = "TOS\x00"  -- end of archive
local VERSION   = 1
local FLAG_DIR  = 1
local BLOCK     = 8192        -- R/W chunk size

-- Vault blob wire format — see TOS-Dev/tos/kernel/vault.lua. We only mirror
-- the parts needed to BOUND a read: the magic says a tape is encrypted, and
-- ctLen says exactly how many bytes the blob occupies, so we never have to
-- guess from the physical tape length.
--! kernel.vault writes V2 today and still reads V1 (#SEC CR-7). Accept both.
local VAULT_MAGIC_V1 = "TVAULT1\0"
local VAULT_MAGIC_V2 = "TVAULT2\0"
local VAULT_HEADER   = 114    -- 8 magic +4 algo +2 rounds +16 salt +16 iv +4 ctLen +64 mac
local VAULT_CTLEN_AT = 47     -- 1-indexed offset of ctLen (uint32, LITTLE-endian)

-- ── Helpers ──────────────────────────────────────────────

--- Find the first tape_drive component, or a specific one by partial address.
local function findDrive(addr)
  if addr then
    for a in component.list("tape_drive") do
      if a:sub(1, #addr) == addr then
        return component.proxy(a)
      end
    end
    return nil, "No tape drive matching: " .. addr
  end
  local a = component.list("tape_drive")()
  if a then return component.proxy(a) end
  return nil, "No tape drive found"
end

--! #BUG (mod-source verification round, 2026-09-20) — THE TAPE DRIVE HAS NO
--! GETTER FOR SPEED OR VOLUME. Computronics' TileTapeDrive.java declares
--! exactly these @Callbacks, and this is the whole Lua surface:
--!   getLabel getPosition getSize getState isEnd isReady play read seek
--!   setLabel setSpeed setVolume stop write
--! setSpeed and setVolume are there; getSpeed and getVolume do not exist,
--! at any tier, in any version of that file. `tape state`, `tape speed` and
--! `tape volume` all called them inside a pcall, so the pcall failed on
--! EVERY machine: state printed no Speed or Volume line at all, and the two
--! bare commands answered "Current speed: ?" forever. The pcall is why it
--! looked like a hardware quirk instead of a typo.
--!   So TOS remembers what TOS SET, per drive address, and labels it as
--! such. That is deliberately narrower than a getter: a value set by
--! another computer on the same drive, or set before this reboot, is
--! reported as unknown rather than guessed at. Reporting a number nobody
--! asked the drive for would be the same class of mistake as the pcall
--! that hid this one.
local lastSet = {}   -- drive address -> { speed = n, volume = n }

local function noteSet(drive, key, value)
  local a = drive and drive.address
  if not a then return end
  lastSet[a] = lastSet[a] or {}
  lastSet[a][key] = value
end

local function recalled(drive, key)
  local a = drive and drive.address
  local rec = a and lastSet[a]
  return rec and rec[key] or nil
end

--- Encode uint16 big-endian.
local function enc16(n)
  return string.char(math.floor(n / 256) % 256, n % 256)
end
--- Decode uint16 big-endian.
local function dec16(s)
  return s:byte(1) * 256 + s:byte(2)
end
--- Encode uint32 big-endian.
local function enc32(n)
  local b1 = math.floor(n / 16777216) % 256
  local b2 = math.floor(n / 65536) % 256
  local b3 = math.floor(n / 256) % 256
  local b4 = n % 256
  return string.char(b1, b2, b3, b4)
end
--- Decode uint32 big-endian.
local function dec32(s)
  return s:byte(1) * 16777216 + s:byte(2) * 65536 + s:byte(3) * 256 + s:byte(4)
end

--- Simple checksum (sum of all bytes mod 2^32).
local function checksum(data)
  local sum = 0
  for i = 1, #data do
    sum = (sum + data:byte(i)) % 4294967296
  end
  return sum
end

--- Read exactly n bytes from tape. Returns string or nil.
local function tapeRead(drive, n)
  local parts = {}
  local remaining = n
  while remaining > 0 do
    local chunk = drive.read(math.min(remaining, BLOCK))
    if not chunk or #chunk == 0 then return nil end
    if #chunk == n then return chunk end
    parts[#parts + 1] = chunk
    remaining = remaining - #chunk
  end
  return table.concat(parts)
end

--- Write string to tape.
local function tapeWrite(drive, data)
  local written = 0
  while written < #data do
    local chunk = data:sub(written + 1, written + BLOCK)
    drive.write(chunk)
    written = written + #chunk
  end
end

--- Rewind tape to position 0.
local function rewind(drive)
  drive.seek(-drive.getSize())
end

--- Seek to an absolute position.
local function seekTo(drive, pos)
  rewind(drive)
  if pos > 0 then
    drive.seek(pos)
  end
end

--! The drive answers nothing to a write, and nothing is also what it answers
--! with no tape in it: a tape taken out half way was "Done". Only the head
--! can tell, which stands at 0 then. (TileTapeDrive.write; test_tape_drive.lua)
local GONE = "The tape was taken out while it was being written."
local function headIsAt(drive, pos)
  local ok, at = pcall(drive.getPosition)
  return not ok or at == pos
end

--! A block never reaches the last byte of a tape, only a single byte does
--! (TapeStorage.write). An archive leaves it alone; raw bytes may need it.
local function usable(drive) return (drive.getSize() or 0) - 1 end

--- Write `data` where the head is, at `pos`, to the very end if need be.
local function rawWrite(drive, data, pos)
  local last = pos + #data >= drive.getSize()
  tapeWrite(drive, last and data:sub(1, -2) or data)
  if last then drive.write(data:byte(-1)) end
end

--- Hand the file at `path` to `fn` in pieces of up to BLOCK bytes. Returns how
--- many bytes that was, or nil and why; `fn` stops it with false and a reason.
--! Read whole, a file has to fit in memory in one piece, and one of 300 KB
--! did not on a machine with 2 MB. `..` and not table.concat, which fails on
--! memory that a collection would have freed (kernel.hal's reclaim).
local function eachPiece(path, fn)
  local fh, why = fs.open(path, "r")
  if not fh then return nil, why end
  local total = 0
  local ok, res, err = pcall(function()
    while true do
      local buf, more = "", true
      while more and #buf < BLOCK do
        local piece, rerr = fh:read(BLOCK - #buf)
        if not piece and rerr then return nil, rerr end
        more = piece ~= nil and piece ~= ""
        if more then buf = buf .. piece end
      end
      if buf ~= "" then
        local go, stop = fn(buf)
        if go == false then return nil, stop end
        total = total + #buf
        if total % (BLOCK * 8) == 0 then computer.pullSignal(0) end
      end
      if not more then return total end
    end
  end)
  fh:close()
  if not ok then error(res, 0) end      -- Ctrl+C, as a rule
  return res, err
end

--- The first word that is one too many for the command: a name or a passphrase
--- with a space in it and no quotes. It was dropped without a word, so a
--- passphrase of three words locked with the first.
local function tooMany(words, n, o)
  if #words <= n then return false end
  o('Nothing was done: "' .. words[n + 1] .. '" is one word too many. A name or a passphrase with a space goes in quotes.', 0xFF0000)
  return true
end

--- Format byte count for display.
local function fmtSize(n)
  if n >= 1048576 then
    return string.format("%.1fMB", n / 1048576)
  elseif n >= 1024 then
    return string.format("%.1fKB", n / 1024)
  end
  return n .. "B"
end

--- Estimate tape length in minutes from byte capacity.
-- Computronics manual: storage ≈ (minutes / 4) MB
-- So: minutes ≈ bytes / 262144
local function tapeMinutes(sizeBytes)
  return sizeBytes / 262144
end

--- Format a tape capacity summary line.
local function fmtCapacity(size)
  local mins = tapeMinutes(size)
  if mins >= 1 then
    return string.format("%s (%d-minute tape)", fmtSize(size), math.floor(mins + 0.5))
  end
  return fmtSize(size)
end

--- Per-entry header overhead: 4 magic + 1 ver + 1 flags + 2 pathlen + 4 datalen + 4 checksum = 16 bytes + path length
local HEADER_FIXED = 16
--- End-of-archive marker size
local EOA_SIZE = 4

--- Calculate the total on-tape size for one entry (header + data).
local function entryTapeSize(pathLen, dataLen)
  return HEADER_FIXED + pathLen + dataLen
end

--! An archive path is RELATIVE, and it has to be relative to the byte.
--!
--! This was `path:sub(#basePath + 1)`, which leaves the separator: with
--! basePath "/home/docs", "/home/docs/a.txt" became "/a.txt" and the base
--! directory itself became "" -> "/". Restore's #SEC C16 guard refuses an
--! absolute path by rewinding and RETURNING, so the first entry aborted
--! the whole restore and a directory archive restored nothing at all.
--!
--! Single files escaped it because fs.split returns "/home/" WITH the
--! trailing slash, so the same arithmetic came out clean -- which is
--! exactly why a manual test of `tape store <file>` looked fine.
--!
--! The base directory itself is "." (fs.join(dest, ".") normalizes back
--! to dest, so restore recreates the destination and nothing else).
--! (test_tape_archive.lua)
local function relativeTo(basePath, full)
  if #basePath > 1 and full:sub(1, #basePath) == basePath then
    full = full:sub(#basePath + 1)
  end
  full = full:gsub("^/+", "")
  if full == "" then full = "." end
  return full
end

--- What the start of the tape says is on it: "archive", "empty" (an archive
--- with nothing in it), "encrypted", "blank" or "other" -- music, or raw
--- bytes, which have no mark of their own. Leaves the drive stopped and
--- rewound.
--! Stopped first: the head of a playing tape moves on between the rewind and
--! the read, and then an archive is a song, which `tape load` writes over.
local function whatIsOn(drive)
  drive.stop()
  rewind(drive)
  local head = tapeRead(drive, math.min(BLOCK, drive.getSize() or 0)) or ""
  rewind(drive)
  if head:sub(1, 4) == MAGIC then return "archive" end
  if head:sub(1, 4) == EOA then return "empty" end
  --! Match BOTH vault wire versions. kernel.vault writes V2 for every new
  --! blob (vault.lua: `local MAGIC = MAGIC_V2`) while still reading V1, so
  --! matching only V1 here made `tape decrypt` reject every tape that
  --! `tape encrypt` had just written.
  local m = head:sub(1, 8)
  if m == VAULT_MAGIC_V1 or m == VAULT_MAGIC_V2 then return "encrypted" end
  return head:find("[^%z]") and "other" or "blank"
end

--- Say why there is no archive to read here, unless there is one.
local function noArchive(drive, o)
  local kind = whatIsOn(drive)
  if kind == "archive" or kind == "empty" then return false end
  if kind == "encrypted" then
    o("This tape is encrypted. Read it with: tape decrypt <passphrase>", 0xFF6600)
  elseif kind == "blank" then
    o("This tape is blank.", 0xAAAAAA)
  else
    o("This tape holds something that is not a TOS archive (music, or raw data).", 0xFF6600)
    o("Use 'tape dump 0 64' to look at it.", 0xAAAAAA)
  end
  return true
end

--- `path` in full: a name without a folder is one in the folder the shell is
--- in. An older TOS cannot say which that is, and such a name would mean one
--- in /, whatever the prompt said: then nil, and it asks for the rest.
local function fullPath(path, o)
  if fs.resolve then path = fs.resolve(path) end
  if path:sub(1, 1) == "/" then return path end
  o("Give a full path (e.g. " .. (fs.home and fs.home() or "/home") .. "/" .. path .. ").", 0xFF0000)
end

--- nil when `n` bytes fit at `path`, or by how much they do not. Writing a
--- file empties it first, so this is asked before one is replaced.
local function noRoom(path, n)
  local free = fs.spaceFree and fs.spaceFree(path)
  -- 0 is a share that did not answer, not a full one.
  if type(free) ~= "number" or fs.spaceTotal(path) <= 0 then return nil end
  local short = n - free - (fs.exists(path) and fs.size(path) or 0)
  return short > 0 and ("not enough room, " .. fmtSize(short) .. " short") or nil
end

--- Write a file of `n` bytes that `pieces(fn)` hands over one at a time;
--- `pieces` is false or nil when it could not to the end. A refusal leaves no
--- part of it.
local function savePieces(path, n, pieces)
  local short = noRoom(path, n)
  if short then return false, short end
  local fh, why = fs.open(path, "w")
  if not fh then return false, why end
  local werr
  local whole = pieces(function(piece)
    local ok, e = fh:write(piece)
    if not ok then werr = tostring(e or "the write was refused"); return false end
  end)
  local closed, cerr = fh:close()       -- a share may only refuse here
  if closed == false or (closed == nil and cerr) then werr = werr or tostring(cerr) end
  if whole and not werr then return true end
  fs.remove(path)
  return false, werr or "the tape was taken out"
end

--- Write a whole file. A refusal leaves what was there, and no empty file.
local function saveFile(path, data)
  local short = noRoom(path, #data)
  if short then return false, short end
  local had = fs.exists(path)
  local ok, why = fs.writeFile(path, data)
  if ok then return true end
  if not had and fs.exists(path) then fs.remove(path) end
  return false, (tostring(why or "the write was refused"):gsub("^Write failed: ", ""))
end

--! Over itself the only copy was emptied and then written: a power cut there
--! left neither form of it. The name is the one that boot looks for and
--! finishes. (kernel.fs's writeFileAtomic, which an older TOS does not give a package)
local function saveInPlace(path, data)
  local tmp = path .. ".tos-tmp"
  local ok, why = saveFile(tmp, data)
  if not ok then return false, why .. "; the file is as it was" end
  fs.remove(path)
  if fs.exists(path) then fs.remove(tmp); return false, "it cannot be replaced" end
  return fs.rename(tmp, path)
end

--- A file named to be written that exists already: say so, and true.
local function there(path, o)
  if not fs.exists(path) then return false end
  o("Already exists: " .. path .. ". Nothing was written: give another name, or rm it first.", 0xFF0000)
  return true
end

--- Scan the archive on tape and return { used = bytes, files = N, dirs = N,
--- dataBytes = N, ended = its end marker is there, clashes = how many files
--- have a path that is in `names` }. Leaves the drive rewound to position 0.
local function scanArchive(drive, names)
  rewind(drive)
  local info = { used = 0, files = 0, dirs = 0, dataBytes = 0, clashes = 0 }

  while true do
    local magic = tapeRead(drive, 4)
    if not magic or #magic < 4 then break end
    if magic == EOA then
      info.used = info.used + EOA_SIZE
      info.ended = true
      break
    end
    if magic ~= MAGIC then break end

    local verFlag = tapeRead(drive, 2)
    if not verFlag then break end
    local flags = verFlag:byte(2)

    local pathLenRaw = tapeRead(drive, 2)
    if not pathLenRaw then break end
    local pathLen = dec16(pathLenRaw)

    local relPath = tapeRead(drive, pathLen)
    if not relPath then break end

    local dataLenRaw = tapeRead(drive, 4)
    if not dataLenRaw then break end
    local dataLen = dec32(dataLenRaw)

    -- Skip checksum
    tapeRead(drive, 4)

    local isDir = (flags % 2) == 1
    local overhead = HEADER_FIXED + pathLen

    if isDir then
      info.dirs = info.dirs + 1
      info.used = info.used + overhead
    else
      info.files = info.files + 1
      if names and names[relPath] then info.clashes = info.clashes + 1 end
      info.dataBytes = info.dataBytes + dataLen
      info.used = info.used + overhead + dataLen
    end

    -- Skip data
    if dataLen > 0 then
      drive.seek(dataLen)
    end

    -- Yield periodically
    if (info.files + info.dirs) % 10 == 0 then
      computer.pullSignal(0)
    end
  end

  rewind(drive)
  return info
end

-- ── Subcommands ──────────────────────────────────────────

--- tape detect — list all tape drives and tape status
local function cmdDetect(args, o)
  local count = 0
  for addr in component.list("tape_drive") do
    count = count + 1
    local drive = component.proxy(addr)
    local ready = drive.isReady()
    local label = ready and (drive.getLabel() or "(unlabeled)") or "(no tape)"
    local state = drive.getState()
    o(string.format(" %d. %s", count, addr:sub(1, 8)), 0xFFFF00)
    if ready then
      local size = drive.getSize()
      o(string.format("    Label: %s  Capacity: %s  State: %s",
        label, fmtCapacity(size), state), 0xFFFFFF)
    else
      o(string.format("    %s  State: %s", label, state), 0xFFFFFF)
    end
  end
  if count == 0 then
    o("No tape drives found.", 0xFF6600)
    o("Install a Computronics Tape Drive to use this module.", 0xAAAAAA)
  end
end

--- tape info — detailed info about the current tape
local function cmdInfo(args, o)
  local drive, err = findDrive(args[2])
  if not drive then o(err, 0xFF0000); return end
  if not drive.isReady() then
    o("No tape inserted in drive " .. drive.address:sub(1, 8), 0xFF6600); return
  end
  local size = drive.getSize()
  local mins = tapeMinutes(size)
  o(" Tape Drive Info", 0xFFFF00)
  o("  Address:  " .. drive.address:sub(1, 8), 0xFFFFFF)
  o("  Label:    " .. (drive.getLabel() or "(none)"), 0xFFFFFF)
  o("  Capacity: " .. fmtCapacity(size), 0xFFFFFF)
  o("  Bytes:    " .. size, 0xAAAAAA)
  local state = drive.getState()
  o("  State:    " .. state, 0xFFFFFF)
  --! Looking means rewinding. Asked about a song, it started the song again;
  --! asked during an intercom announcement, it ended the announcement.
  if state == "PLAYING" then
    o("  Format:   not read while it plays (tape stop)", 0xAAAAAA)
    return
  end
  local at = drive.getPosition()
  -- Check if tape has a TOS archive and scan usage
  local kind = whatIsOn(drive)
  if kind == "archive" then
    o("  Format:   TOS archive", 0x00FF00)
    -- Scan to get usage stats
    local info = scanArchive(drive)
    local free = size - info.used
    local pctUsed = info.used * 100 / size
    o("", 0xFFFFFF)
    o("  Archive:", 0xFFFF00)
    o(string.format("    Files:    %d files, %d directories", info.files, info.dirs), 0xFFFFFF)
    o(string.format("    Data:     %s (file content)", fmtSize(info.dataBytes)), 0xFFFFFF)
    o(string.format("    Overhead: %s (headers + index)", fmtSize(info.used - info.dataBytes)), 0xAAAAAA)
    o(string.format("    Used:     %s (%.1f%%)", fmtSize(info.used), pctUsed), 0xFFFFFF)
    o(string.format("    Free:     %s (%.1f%%)", fmtSize(free), 100 - pctUsed),
      free < size * 0.1 and 0xFF6600 or 0x00FF00)
  elseif kind == "encrypted" then
    o("  Format:   Encrypted TOS archive", 0x00FF00)
    o("  Read it with: tape decrypt <passphrase>", 0xAAAAAA)
  elseif kind == "empty" then
    o("  Format:   TOS archive (empty)", 0xAAAAAA)
    local free = size - EOA_SIZE
    o(string.format("  Free:     %s (entire tape)", fmtSize(free)), 0x00FF00)
  elseif kind == "other" then
    o("  Format:   Unknown / raw data", 0xAAAAAA)
    o("  Use 'tape dump 0 64' to inspect contents.", 0xAAAAAA)
  else
    o("  Format:   Blank", 0xAAAAAA)
    o(string.format("  Free:     %s (entire tape)", fmtSize(size)), 0x00FF00)
  end
  seekTo(drive, at)
end

--- tape label [name] — get or set tape label
local function cmdLabel(args, o)
  local drive, err = findDrive(nil)
  if not drive then o(err, 0xFF0000); return end
  if not drive.isReady() then
    o("No tape inserted.", 0xFF6600); return
  end
  if args[2] then
    local name = table.concat(args, " ", 2)
    drive.setLabel(name)
    o("Label set: " .. name, 0x00FF00)
  else
    local lbl = drive.getLabel()
    if lbl and lbl ~= "" then
      o("Current label: " .. lbl, 0xFFFFFF)
    else
      o("Tape has no label. Use: tape label <name>", 0xAAAAAA)
    end
  end
end

--- tape store <path> [--overwrite] — archive a file or directory to tape
local function cmdStore(args, o)
  local path = args[2]
  if not path then
    o("Usage: tape store <path> [--overwrite]", 0xAAAAAA)
    o("  Archives a file or directory to the tape.", 0xAAAAAA)
    o("  Appends after existing archive data by default.", 0xAAAAAA)
    o("  Use --overwrite to replace the entire archive.", 0xAAAAAA)
    return
  end

  -- Parse flags and path from args (args[1] is the subcommand "store")
  local overwrite = false
  local paths = {}
  for i = 2, #args do
    if args[i] == "--overwrite" then
      overwrite = true
    else
      paths[#paths + 1] = args[i]
    end
  end
  if tooMany(paths, 1, o) then return end
  path = paths[1]
  if not path or path == "" then
    o("Usage: tape store <path> [--overwrite]", 0xAAAAAA); return
  end
  path = fullPath(path, o)
  if not path then return end

  local drive, err = findDrive(nil)
  if not drive then o(err, 0xFF0000); return end
  if not drive.isReady() then
    o("No tape inserted.", 0xFF6600); return
  end

  drive.stop()

  -- Collect all files to archive
  path = fs.normalize(path)
  if not fs.exists(path) then
    o("Path not found: " .. path, 0xFF0000); return
  end

  local entries = {}  -- { path = string, isDir = bool }
  local basePath = path
  --! What is NOT going onto the tape, and why. A file that could not be read
  --! was stored as an empty one (`readFile(...) or ""`) under "Done", and a
  --! restore then wrote that zero-byte stand-in over the real one. The
  --! filesystem answers "" for an empty file, so nil is only ever a failed
  --! read. kernel.backup had the same line. (test_tape_archive.lua)
  local left = {}
  local function leave(full, why)
    left[#left + 1] = relativeTo(basePath, full) .. "  (" .. tostring(why or "cannot be read") .. ")"
  end

  local function scan(dir)
    entries[#entries + 1] = { path = dir, isDir = true }
    local list, why = fs.list(dir)
    if not list or why then leave(dir, why); return end   -- securefs answers {}, why
    for _, name in ipairs(list) do
      local full = fs.join(dir, name)
      if fs.isDirectory(full) then
        scan(full)
      else
        entries[#entries + 1] = { path = full, isDir = false }
      end
    end
  end

  if fs.isDirectory(path) then
    scan(path)
  else
    entries[#entries + 1] = { path = path, isDir = false }
    basePath = fs.split(path) or "/"
  end

  -- ── Find append position ────────────────────────────────
  -- By default, scan existing archive and append after it.
  -- With --overwrite, start from position 0.
  local tapeSize = drive.getSize()
  local appendPos = 0
  local existingUsed = 0  -- bytes used by existing data (excluding old EOA)

  if not overwrite then
    local kind = whatIsOn(drive)
    if kind == "archive" then
      local names = {}
      for _, entry in ipairs(entries) do
        if not entry.isDir then names[relativeTo(basePath, entry.path)] = true end
      end
      local info = scanArchive(drive, names)
      --! The end marker goes, and nothing else: a store that a power cut
      --! stopped has none, and taking four bytes off regardless cut into the
      --! last file on the tape.
      existingUsed = info.used - (info.ended and EOA_SIZE or 0)
      appendPos = existingUsed
      o(string.format("Existing archive: %d files, %d dirs (%s)",
        info.files, info.dirs, fmtSize(info.used)), 0x00AAFF)
      o("Appending after existing entries...", 0xAAAAAA)
      if info.clashes > 0 then
        o(info.clashes .. " of these names are already on this tape. A restore gives the name to the newest"
          .. " and keeps an older one that differs as <name>.older.", 0xFF6600)
      end
    elseif kind == "encrypted" or kind == "other" then
      --! Only an archive was looked for, so anything else counted as an empty
      --! tape, and an encrypted archive was written over under "Done".
      o(kind == "encrypted" and "This tape is encrypted, so nothing was stored."
        or "This tape holds something that is not a TOS archive (music, or raw data), so nothing was stored.",
        0xFF0000)
      if kind == "encrypted" then o("To add to it: tape decrypt <passphrase>", 0xAAAAAA) end
      o("To replace what is on it: tape store " .. path .. " --overwrite", 0xAAAAAA)
      return
    end
  end

  -- ── Pre-write estimate ──────────────────────────────────
  -- Calculate total bytes needed before writing anything.
  local estimatedBytes = EOA_SIZE  -- always need the end marker
  local estimateFiles = 0
  local estimateData = 0
  for _, entry in ipairs(entries) do
    local relPath = relativeTo(basePath, entry.path)
    if entry.isDir then
      estimatedBytes = estimatedBytes + entryTapeSize(#relPath, 0)
    else
      local sz = fs.size(entry.path) or 0
      estimatedBytes = estimatedBytes + entryTapeSize(#relPath, sz)
      estimateData = estimateData + sz
      estimateFiles = estimateFiles + 1
    end
  end

  local availableSpace = usable(drive) - existingUsed

  o(string.format("Archiving %d entries from %s", #entries, path), 0x00AAFF)
  o(string.format("  New data size:  %s (%s data + %s overhead)",
    fmtSize(estimatedBytes),
    fmtSize(estimateData),
    fmtSize(estimatedBytes - estimateData - EOA_SIZE)), 0xAAAAAA)
  if existingUsed > 0 then
    o(string.format("  Existing data:  %s", fmtSize(existingUsed)), 0xAAAAAA)
  end
  o(string.format("  Tape capacity:  %s", fmtCapacity(tapeSize)), 0xAAAAAA)

  if estimatedBytes > availableSpace then
    local over = estimatedBytes - availableSpace
    o(string.format("  WARNING: Data exceeds available space by %s!", fmtSize(over)), 0xFF6600)
    o("  Some files will not fit. Writing what we can...", 0xFF6600)
  else
    local afterFree = availableSpace - estimatedBytes
    local totalUsed = existingUsed + estimatedBytes
    o(string.format("  After write:    %s free (%.1f%% used)",
      fmtSize(afterFree), totalUsed * 100 / tapeSize), 0x00FF00)
  end
  o("", 0xFFFFFF)

  -- ── Write ───────────────────────────────────────────────
  --! The archive has its end marker from here on, and the first four bytes of
  --! the next entry are what replaces it, last of all. So a store that stops
  --! half way, by a power cut or a hand on the drive, costs the file it was at
  --! and nothing else. (test_tape_drive.lua)
  local at, limit = appendPos, usable(drive)
  seekTo(drive, at)
  tapeWrite(drive, EOA)
  local here = headIsAt(drive, at + EOA_SIZE)
  drive.seek(-EOA_SIZE)
  local fileCount = 0

  local function headerFor(entry, relPath, len, sum)
    return MAGIC .. string.char(VERSION, entry.isDir and FLAG_DIR or 0)
      .. enc16(#relPath) .. relPath .. enc32(len) .. enc32(sum)
  end

  for _, entry in ipairs(entries) do
    if not here then break end
    -- Make path relative to the base
    local relPath = relativeTo(basePath, entry.path)
    local len = entry.isDir and 0 or (fs.size(entry.path) or 0)
    local before = entryTapeSize(#relPath, 0)
    local why

    if at + before + len + EOA_SIZE > limit then
      why = "no room on the tape"
    elseif len <= BLOCK then
      local data = ""
      if not entry.isDir then data, why = fs.readFile(entry.path) end
      if not data then
        why = why or "cannot be read"
      else
        len, why = #data, nil
        -- In one write, so there is no half of it.
        drive.write(headerFor(entry, relPath, len, checksum(data)) .. data .. EOA)
        here = headIsAt(drive, at + before + len + EOA_SIZE)
        drive.seek(-EOA_SIZE)
      end
    else
      local sum
      len, sum = 0, 0
      seekTo(drive, at + before)
      local done, stop = eachPiece(entry.path, function(piece)
        if at + before + len + #piece + EOA_SIZE > limit then return false, "no room on the tape" end
        drive.write(piece)
        len, sum = len + #piece, (sum + checksum(piece)) % 4294967296
        here = headIsAt(drive, at + before + len)
        return here
      end)
      if done then
        tapeWrite(drive, EOA)
        here = headIsAt(drive, at + before + len + EOA_SIZE)
      end
      if here then
        seekTo(drive, at)
        if done then
          tapeWrite(drive, headerFor(entry, relPath, len, sum))
          here = headIsAt(drive, at + before)
          seekTo(drive, at + before + len)
        else
          why = stop or "cannot be read"
        end
      end
    end

    if why then
      leave(entry.path, why)
    elseif here then
      at = at + before + len
      -- Counted once it is on the tape.
      if not entry.isDir then fileCount = fileCount + 1 end
      -- Yield periodically to avoid "too long without yielding"
      if fileCount % 5 == 0 then computer.pullSignal(0) end
    end
  end

  if not here then
    o(GONE, 0xFF0000)
    o(string.format("%d file%s of this store %s on it whole. With that tape back in, store it again.",
      fileCount, fileCount == 1 and "" or "s", fileCount == 1 and "was" or "were"), 0xFF6600)
    return
  end
  local totalBytes = at - appendPos + EOA_SIZE

  rewind(drive)
  local totalOnTape = existingUsed + totalBytes
  local freeAfter = tapeSize - totalOnTape
  o(string.format("Done: %d files, %s written", fileCount, fmtSize(totalBytes)),
    #left > 0 and 0xFF6600 or 0x00FF00)
  if #left > 0 then
    o(string.format("%d file(s) NOT on the tape:", #left), 0xFF0000)
    for i = 1, math.min(#left, 10) do o("  " .. left[i], 0xFF6600) end
    if #left > 10 then o(string.format("  ... and %d more", #left - 10), 0xFF6600) end
  end
  o(string.format("Tape: %s free (%.1f%% used)",
    fmtSize(freeAfter), totalOnTape * 100 / tapeSize),
    freeAfter < tapeSize * 0.1 and 0xFF6600 or 0x00FF00)
end

--- tape restore [path] [--addr=X] — restore archived files from tape
local function cmdRestore(args, o)
  if tooMany(args, 2, o) then return end
  --! Your own home, not /home: only root can write there, so this default was
  --! a restore that failed for everyone else.
  local destBase = args[2] or (fs.home and fs.home()) or "/home"
  destBase = fullPath(destBase, o)
  if not destBase then return end
  destBase = fs.normalize(destBase)

  local drive, err = findDrive(nil)
  if not drive then o(err, 0xFF0000); return end
  if not drive.isReady() then
    o("No tape inserted.", 0xFF6600); return
  end

  drive.stop()
  if noArchive(drive, o) then return end

  o("Restoring from tape to " .. destBase .. " ...", 0x00AAFF)

  local fileCount = 0
  local dirCount = 0
  local totalBytes = 0
  local failed, firstErr, damaged = 0, nil, 0
  local landed, older = {}, {}   -- path -> written by this restore; what was kept as <name>.older
  local before = {}              -- your own files, kept as <name>.before
  local stopped                  -- why it ended before the archive did
  local CUT = "the tape was taken out, or ended"
  local tapeSize = drive.getSize()

  while true do
    -- Read magic
    local magic = tapeRead(drive, 4)
    if not magic or #magic < 4 then stopped = CUT; break end

    -- Check for end-of-archive
    if magic == EOA then
      break
    end

    if magic ~= MAGIC then stopped = "the archive has no end marker, so a store was cut off here"; break end

    -- Read rest of header
    local verFlag = tapeRead(drive, 2)
    if not verFlag then stopped = CUT; break end
    local ver   = verFlag:byte(1)
    local flags = verFlag:byte(2)

    if ver > VERSION then
      stopped = "archive version " .. ver .. " is newer than this command (" .. VERSION .. ")"
      break
    end

    local pathLenRaw = tapeRead(drive, 2)
    if not pathLenRaw then stopped = CUT; break end
    local pathLen = dec16(pathLenRaw)

    local relPath = tapeRead(drive, pathLen)
    if not relPath then stopped = CUT; break end

    local dataLenRaw = tapeRead(drive, 4)
    if not dataLenRaw then stopped = CUT; break end
    local dataLen = dec32(dataLenRaw)

    local cksumRaw = tapeRead(drive, 4)
    if not cksumRaw then stopped = CUT; break end
    local expectedSum = dec32(cksumRaw)

    totalBytes = totalBytes + 4 + 2 + 2 + pathLen + 4 + 4

    local isDir = (flags % 2) == 1
    -- #SEC C16 — refuse tape-supplied paths that escape destBase. A
    -- crafted tape can encode `../../etc/users.dat` or `/etc/users.dat`
    -- as its relPath; without this guard fs.join(...) would happily
    -- normalize it back to /etc/users.dat and we'd overwrite the shadow
    -- file on restore.
    if type(relPath) ~= "string" or relPath == "" then
      stopped = "an entry there has no name"
      break
    end
    if relPath:find("\0", 1, true) then
      o("REFUSING tainted path from tape: " .. relPath, 0xFF0000)
      stopped = "a path that is not one"
      break
    end
    --! A leading slash is STRIPPED, not refused. What contains a hostile
    --! path is the join under destBase plus the baseGuard check below --
    --! "/etc/users.dat" becomes "etc/users.dat" and lands inside the
    --! destination, which is the correct outcome. Refusing it outright
    --! also refused every tape written before the store side was fixed,
    --! and refusing meant aborting the whole restore.
    relPath = relPath:gsub("^/+", "")
    if relPath == "" then relPath = "." end
    -- Reject any `..` segment anywhere in the path.
    do
      local bad = false
      for seg in relPath:gmatch("[^/\\]+") do
        if seg == ".." then bad = true; break end
      end
      if bad then
        o("REFUSING traversal path from tape: " .. relPath, 0xFF0000)
        stopped = "a path that leads out of the folder"
        break
      end
    end
    local fullPath = fs.join(destBase, relPath)
    -- Defence in depth: the normalized join must remain strictly inside
    -- destBase. (`destBase .. "/"` so a sibling named `destBase2` cannot
    -- masquerade as a child.)
    local baseGuard = destBase
    if baseGuard:sub(-1) ~= "/" then baseGuard = baseGuard .. "/" end
    if fullPath ~= destBase and fullPath:sub(1, #baseGuard) ~= baseGuard then
      o("REFUSING path that escapes destBase: " .. fullPath, 0xFF0000)
      stopped = "a path that leads out of the folder"
      break
    end

    if isDir then
      if fs.exists(fullPath) or fs.makeDirectory(fullPath) then
        dirCount = dirCount + 1
      else
        failed = failed + 1
        firstErr = firstErr or ("cannot make " .. fullPath)
      end
    else
      --! A read past the end is answered with zeros, for as long as anybody
      --! asks: a damaged length has to be caught here.
      if totalBytes + dataLen > tapeSize then
        stopped = "the length given for " .. relPath .. " runs past the end of the tape"
        break
      end
      -- The file's bytes, `fn(piece)` at a time and as often as asked: a small
      -- one is held, a big one is read off the tape again.
      local dataAt, data = totalBytes, nil
      if dataLen <= BLOCK then
        data = dataLen == 0 and "" or tapeRead(drive, dataLen)
        if not data then stopped = CUT; break end
      end
      local function pieces(fn)
        if data then return fn(data) ~= false end
        seekTo(drive, dataAt)
        local left = dataLen
        while left > 0 do
          local piece = tapeRead(drive, math.min(left, BLOCK))
          if not piece then return nil end
          if fn(piece) == false then return false end
          left = left - #piece
          if (dataLen - left) % (BLOCK * 8) == 0 then computer.pullSignal(0) end
        end
        return true
      end
      totalBytes = totalBytes + dataLen

      -- Verify checksum
      local actualSum = 0
      if not pieces(function(p) actualSum = (actualSum + checksum(p)) % 4294967296 end) then
        stopped = CUT
        break
      end
      local target = fullPath
      if actualSum ~= expectedSum then
        o("CHECKSUM MISMATCH: " .. relPath, 0xFF6600)
        o("  Expected: " .. expectedSum .. " Got: " .. actualSum, 0xFF6600)
        --! Kept, because a damaged copy can be all there is, but under its own
        --! name: written to the real one, it replaced whatever good file was
        --! already there.
        target = fullPath .. ".damaged"
        damaged = damaged + 1
      end

      -- Ensure parent directory exists
      local parentDir = fs.split(fullPath)
      if parentDir and parentDir ~= "/" and not fs.exists(parentDir) then
        fs.makeDirectory(parentDir)
      end

      --! Two folders stored one after the other each have their own notes.txt,
      --! and here both are "notes.txt": the second replaced the first, and the
      --! report counted two. The name goes to the newer one, so a folder that
      --! was stored again still restores as it last was, and the older one is
      --! kept beside it. (test_tape_keep.lua)
      --! And a file that was there before the restore is yours. The default is
      --! your home folder itself, and what you had worked on since the store
      --! was replaced without a word. It is kept beside the tape's too.
      local mine = not landed[target] and fs.exists(target) and not fs.isDirectory(target)
      local same, okW, werr, aside = false, true, nil, nil
      if landed[target] or mine then
        if data then
          same = fs.readFile(target) == data
        elseif fs.size(target) == dataLen then
          seekTo(drive, dataAt)
          same = eachPiece(target, function(p) return tapeRead(drive, #p) == p end) == dataLen
        end
        if not same then
          local base = target .. (mine and ".before" or ".older")
          local n = 1
          aside = base
          while fs.exists(aside) do n = n + 1; aside = base .. n end
          okW, werr = fs.rename(target, aside)
        end
      end
      --! Counted only if it landed. This counted every file whatever writeFile
      --! said, so a restore nothing could be written by reported success.
      if okW and not same then
        if data then okW, werr = saveFile(target, data)
        else okW, werr = savePieces(target, dataLen, pieces) end
        if not okW and aside then fs.rename(aside, target) end
      end
      if okW then
        landed[target] = true
        if aside then
          local list = mine and before or older
          list[#list + 1] = aside
        end
        if mine or not same then fileCount = fileCount + 1 end
      else
        failed = failed + 1
        firstErr = firstErr or werr
      end
      if not data then seekTo(drive, dataAt + dataLen) end
    end

    -- Yield periodically
    if (fileCount + dirCount) % 5 == 0 then
      computer.pullSignal(0)
    end
  end

  rewind(drive)
  o(string.format("Restored: %d files, %d dirs (%s read from %s tape)",
    fileCount, dirCount, fmtSize(totalBytes), fmtCapacity(tapeSize)),
    (failed > 0 or stopped) and 0xFF6600 or 0x00FF00)
  if stopped then
    o("It stopped at byte " .. totalBytes .. ": " .. stopped .. ".", 0xFF0000)
  end
  if failed > 0 then
    o(string.format("%d NOT restored: %s", failed, tostring(firstErr)), 0xFF0000)
    o("Name a folder you can write to: tape restore <path>", 0xAAAAAA)
  end
  if damaged > 0 then
    o(damaged .. " damaged on the tape, kept as <name>.damaged. Nothing was replaced by them.", 0xFF6600)
  end
  local function kept(list, what)
    if #list == 0 then return end
    o(#list .. what, 0xFF6600)
    for i = 1, math.min(#list, 10) do o("  " .. list[i], 0xFF6600) end
    if #list > 10 then o(string.format("  ... and %d more", #list - 10), 0xFF6600) end
  end
  kept(older, " on the tape twice, and not the same. The newer has the name; the older is")
  kept(before, " were there already and not the same. The tape's has the name; yours is")
end

--- tape list — list files in a TOS tape archive
local function cmdList(args, o)
  local drive, err = findDrive(nil)
  if not drive then o(err, 0xFF0000); return end
  if not drive.isReady() then
    o("No tape inserted.", 0xFF6600); return
  end

  local tapeSize = drive.getSize()
  drive.stop()
  rewind(drive)

  local magic = tapeRead(drive, 4)
  if magic == EOA then
    o("Tape archive is empty.", 0xAAAAAA)
    o(string.format("Tape: %s available (%s)", fmtSize(tapeSize - EOA_SIZE), fmtCapacity(tapeSize)), 0x00FF00)
    rewind(drive)
    return
  end
  if magic ~= MAGIC then noArchive(drive, o); return end

  -- Rewind and scan all entries
  rewind(drive)

  o(string.format(" %-6s  %-8s  %s", "Type", "Size", "Path"), 0xFFFF00)
  o(string.rep("-", 40), 0xAAAAAA)

  local fileCount = 0
  local dirCount = 0
  local totalData = 0
  local totalUsed = 0  -- total bytes on tape (headers + data + EOA)
  local ended = false

  while true do
    local hdrMagic = tapeRead(drive, 4)
    if not hdrMagic or hdrMagic == EOA then
      totalUsed = totalUsed + EOA_SIZE
      ended = hdrMagic == EOA
      break
    end
    if hdrMagic ~= MAGIC then break end

    local verFlag = tapeRead(drive, 2)
    if not verFlag then break end
    local flags = verFlag:byte(2)

    local pathLenRaw = tapeRead(drive, 2)
    if not pathLenRaw then break end
    local pathLen = dec16(pathLenRaw)

    local relPath = tapeRead(drive, pathLen)
    if not relPath then break end

    local dataLenRaw = tapeRead(drive, 4)
    if not dataLenRaw then break end
    local dataLen = dec32(dataLenRaw)

    -- Skip checksum
    tapeRead(drive, 4)

    local isDir = (flags % 2) == 1
    local entryOverhead = HEADER_FIXED + pathLen

    if isDir then
      o(string.format(" %-6s  %-8s  %s", "DIR", "", relPath), 0x55FF55)
      dirCount = dirCount + 1
      totalUsed = totalUsed + entryOverhead
    else
      o(string.format(" %-6s  %-8s  %s", "FILE", fmtSize(dataLen), relPath), 0xFFFFFF)
      fileCount = fileCount + 1
      totalData = totalData + dataLen
      totalUsed = totalUsed + entryOverhead + dataLen
    end

    -- Skip data
    if dataLen > 0 then
      drive.seek(dataLen)
    end

    if (fileCount + dirCount) % 10 == 0 then
      computer.pullSignal(0)
    end
  end

  rewind(drive)

  local free = tapeSize - totalUsed
  local pctUsed = totalUsed * 100 / tapeSize
  local overhead = totalUsed - totalData - (ended and EOA_SIZE or 0)

  o("", 0xFFFFFF)
  o(string.format(" %d files, %d dirs | %s data + %s overhead",
    fileCount, dirCount, fmtSize(totalData), fmtSize(overhead)), 0xAAAAAA)
  o(string.format(" Tape: %s used (%.1f%%) | %s free",
    fmtSize(totalUsed), pctUsed, fmtSize(free)),
    free < tapeSize * 0.1 and 0xFF6600 or 0x00FF00)
  if not ended then
    o(" The archive has no end marker: a store was cut off after what is listed.", 0xFF6600)
  end
end

--- tape erase — wipe the tape (fill with zeros)
local function cmdErase(args, o)
  local drive, err = findDrive(nil)
  if not drive then o(err, 0xFF0000); return end
  if not drive.isReady() then
    o("No tape inserted.", 0xFF6600); return
  end

  -- Quick erase: just write the EOA marker at position 0
  -- Full erase: write zeros across the entire tape
  local full = args[2] == "full"

  drive.stop()
  rewind(drive)

  if full then
    o("Full erase: wiping " .. fmtSize(drive.getSize()) .. " ...", 0x00AAFF)
    local zeros = string.rep("\0", BLOCK)
    local size = drive.getSize()
    local written = 0
    while written < size do
      local chunk = math.min(BLOCK, size - written)
      rawWrite(drive, chunk < BLOCK and zeros:sub(1, chunk) or zeros, written)
      written = written + chunk
      if not headIsAt(drive, written) then o(GONE .. " It is not erased.", 0xFF0000); return end
      if written % (BLOCK * 16) == 0 then
        computer.pullSignal(0)
      end
    end
    rewind(drive)
    o("Tape erased (" .. fmtSize(size) .. " zeroed)", 0x00FF00)
  else
    -- Quick erase: just mark empty archive
    tapeWrite(drive, EOA)
    if not headIsAt(drive, EOA_SIZE) then o(GONE .. " It is not erased.", 0xFF0000); return end
    rewind(drive)
    o("Tape quick-erased (archive header cleared)", 0x00FF00)
    o("Use 'tape erase full' to zero all bytes", 0xAAAAAA)
  end
end

--- tape dump <offset> <length> — hex dump of tape contents
local function cmdDump(args, o)
  local offset = tonumber(args[2]) or 0
  local length = tonumber(args[3]) or 128

  if length > 1024 then
    length = 1024
    o("(clamped to 1024 bytes)", 0xAAAAAA)
  end

  local drive, err = findDrive(nil)
  if not drive then o(err, 0xFF0000); return end
  if not drive.isReady() then
    o("No tape inserted.", 0xFF6600); return
  end

  drive.stop()
  seekTo(drive, offset)

  local data = tapeRead(drive, length)
  if not data then
    o("Could not read tape at offset " .. offset, 0xFF0000)
    rewind(drive)
    return
  end

  o(string.format(" Tape dump: offset %d, %d bytes", offset, #data), 0xFFFF00)
  o("", 0xFFFFFF)

  -- Format as hex dump: OFFSET  HEX  ASCII
  for row = 0, #data - 1, 16 do
    local hex = {}
    local ascii = {}
    for col = 0, 15 do
      local idx = row + col + 1
      if idx <= #data then
        local b = data:byte(idx)
        hex[#hex + 1] = string.format("%02X", b)
        ascii[#ascii + 1] = (b >= 32 and b < 127) and string.char(b) or "."
      else
        hex[#hex + 1] = "  "
        ascii[#ascii + 1] = " "
      end
    end
    local addr = offset + row
    o(string.format(" %06X  %s  %s",
      addr,
      table.concat(hex, " "),
      table.concat(ascii)),
      0xFFFFFF)
  end

  rewind(drive)
end

--- tape seek <position> — seek the tape head to a position
local function cmdSeek(args, o)
  local pos = tonumber(args[2])
  if not pos then
    o("Usage: tape seek <position>", 0xAAAAAA)
    o("  Moves the tape head to the given byte position.", 0xAAAAAA)
    return
  end

  local drive, err = findDrive(nil)
  if not drive then o(err, 0xFF0000); return end
  if not drive.isReady() then
    o("No tape inserted.", 0xFF6600); return
  end

  seekTo(drive, pos)
  -- Where it is: the drive stops at either end of the tape.
  local okP, at = pcall(drive.getPosition)
  o("Tape head at byte " .. tostring(okP and at or pos), 0x00FF00)
end

--- tape raw read <offset> <length> <file> — read raw bytes to file
local function cmdRawRead(args, o)
  -- args: raw read <offset> <length> <file>
  local offset = tonumber(args[3])
  local length = tonumber(args[4])
  local file   = args[5]

  if not offset or not length or not file or offset < 0 or length < 0 then
    o("Usage: tape raw read <offset> <length> <file>", 0xAAAAAA)
    o("  Read raw bytes from tape and save to a file.", 0xAAAAAA)
    return
  end
  if tooMany(args, 5, o) then return end
  offset, length = math.floor(offset), math.floor(length)
  file = fullPath(file, o)
  if not file then return end

  local drive, err = findDrive(nil)
  if not drive then o(err, 0xFF0000); return end
  if not drive.isReady() then
    o("No tape inserted.", 0xFF6600); return
  end

  local size = drive.getSize()
  if offset >= size then
    o("Nothing to read: the tape ends at byte " .. size .. ".", 0xFF0000); return
  end
  --! Past the end the drive hands out zeros for as long as it is asked, and
  --! the file grew until the disk was full.
  local asked = length
  length = math.min(length, size - offset)

  drive.stop()
  seekTo(drive, offset)

  o("Reading " .. fmtSize(length) .. " from tape at " .. offset .. " ...", 0x00AAFF)

  -- Read in chunks and write directly to file
  local short = noRoom(file, length)
  if short then
    o("Cannot write " .. file .. ": " .. short .. ".", 0xFF0000)
    rewind(drive)
    return
  end
  if there(file, o) then rewind(drive); return end
  local fh, ferr = fs.open(file, "w")
  if not fh then
    o("Cannot open file: " .. tostring(ferr), 0xFF0000)
    rewind(drive)
    return
  end

  local remaining = length
  local total = 0
  local wrote, werr = true, nil
  while remaining > 0 do
    local chunk
    if offset + total == size - 1 then
      -- The last byte: a read of several gives a zero for it.
      chunk = drive.read()
      chunk = type(chunk) == "number" and string.char(chunk % 256) or chunk
    else
      chunk = drive.read(math.min(remaining, BLOCK, size - 1 - offset - total))
    end
    if not chunk or #chunk == 0 then
      wrote, werr = false, "the tape was taken out"
      break
    end
    wrote, werr = fh:write(chunk)
    if not wrote then break end
    total = total + #chunk
    remaining = remaining - #chunk
    if total % (BLOCK * 8) == 0 then computer.pullSignal(0) end
  end
  fh:close()
  rewind(drive)
  if not wrote then
    fs.remove(file)
    o(string.format("%s NOT saved: %s", file, tostring(werr or "the write was refused")), 0xFF0000)
    return
  end
  if asked > total then o("Tape ended after " .. fmtSize(total), 0xFF6600) end
  o("Saved " .. fmtSize(total) .. " to " .. file, 0x00FF00)
end

--- Put a file's bytes on the tape from `pos`, where the head is. Returns how
--- many, or nil and what to say.
local function fileToTape(drive, file, pos)
  local gone = false
  local wrote, why = eachPiece(file, function(piece)
    if pos + #piece > drive.getSize() then return false, "it no longer fits" end
    rawWrite(drive, piece, pos)
    pos = pos + #piece
    gone = not headIsAt(drive, pos)
    return not gone
  end)
  if gone then return nil, GONE end
  if not wrote then return nil, "Cannot read " .. file .. ": " .. tostring(why) end
  return wrote
end

--- tape raw write <offset> <file> — write raw bytes from file to tape
local function cmdRawWrite(args, o)
  -- args: raw write <offset> <file>
  local offset = tonumber(args[3])
  local file   = args[4]

  if not offset or not file or offset < 0 then
    o("Usage: tape raw write <offset> <file>", 0xAAAAAA)
    o("  Write raw file contents to tape at the given offset.", 0xAAAAAA)
    return
  end
  if tooMany(args, 4, o) then return end
  offset = math.floor(offset)
  file = fullPath(file, o)
  if not file then return end

  local drive, err = findDrive(nil)
  if not drive then o(err, 0xFF0000); return end
  if not drive.isReady() then
    o("No tape inserted.", 0xFF6600); return
  end

  if not fs.exists(file) then
    o("File not found: " .. file, 0xFF0000); return
  end

  local len = fs.size(file) or 0
  if offset + len > drive.getSize() then
    o(string.format("It does not fit: %s from byte %d ends past the end of the tape (%s).",
      fmtSize(len), offset, fmtSize(drive.getSize())), 0xFF0000)
    return
  end

  drive.stop()
  seekTo(drive, offset)

  o("Writing " .. fmtSize(len) .. " to tape at " .. offset .. " ...", 0x00AAFF)
  local wrote, why = fileToTape(drive, file, offset)
  if not wrote then o(why, 0xFF0000); return end
  rewind(drive)

  o("Wrote " .. fmtSize(wrote) .. " from " .. file, 0x00FF00)
end

-- ── EXP-1 — audio / playback / device-state subcommands ──
-- The tape module used to only handle DATA on tapes. Computronics
-- tape drives are also AUDIO devices: they play DFPWM-encoded sound
-- when you call `play()`. These subcommands expose that surface so a
-- single `tape` command covers everything the device can do.

local function cmdPlay(args, o)
  local drive, err = findDrive(nil)
  if not drive then o(err, 0xFF0000); return end
  if not drive.isReady() then o("No tape inserted.", 0xFF6600); return end
  local okE, atEnd = pcall(drive.isEnd)
  if okE and atEnd == true then
    o("The tape is at its end, so there is nothing to play. To hear it again: tape rewind", 0xFF6600)
    return
  end
  local ok, perr = pcall(drive.play)
  if not ok then o("Play failed: " .. tostring(perr), 0xFF0000); return end
  o("Playing.", 0x00FF00)
end

local function cmdStop(args, o)
  local drive, err = findDrive(nil)
  if not drive then o(err, 0xFF0000); return end
  pcall(drive.stop)
  o("Stopped.", 0x00FF00)
end

local function cmdState(args, o)
  local drive, err = findDrive(nil)
  if not drive then o(err, 0xFF0000); return end
  if not drive.isReady() then o("State: NO_TAPE", 0xFF6600); return end
  local state = "?"
  local okS, s = pcall(drive.getState)
  if okS and s then state = s end
  local okP, pos = pcall(drive.getPosition)
  local okSz, sz = pcall(drive.getSize)
  o("State:    " .. state, 0xFFFFFF)
  if okP and okSz and pos and sz and sz > 0 then
    o(string.format("Position: %s / %s (%d%%)",
      fmtSize(pos), fmtSize(sz),
      math.floor(pos * 100 / sz)), 0xFFFFFF)
  end
  local sp = recalled(drive, "speed")
  if sp then o(string.format("Speed:    %.2fx (set here)", sp), 0xFFFFFF)
  else o("Speed:    not reported by the drive", 0xAAAAAA) end
  local v = recalled(drive, "volume")
  if v then o(string.format("Volume:   %.2f (set here)", v), 0xFFFFFF)
  else o("Volume:   not reported by the drive", 0xAAAAAA) end
end

local function cmdSpeed(args, o)
  local drive, err = findDrive(nil)
  if not drive then o(err, 0xFF0000); return end
  if not args[2] then
    local sp = recalled(drive, "speed")
    if sp then o(string.format("Speed set here: %.2fx", sp), 0xFFFFFF)
    else o("The drive does not report its speed (setter only).", 0xAAAAAA) end
    return
  end
  local n = tonumber(args[2])
  if not n or n < 0.25 or n > 2.0 then
    o("Speed must be 0.25..2.0 (got " .. tostring(args[2]) .. ")", 0xFF0000); return
  end
  local ok, err2 = pcall(drive.setSpeed, n)
  if not ok then o("setSpeed failed: " .. tostring(err2), 0xFF0000); return end
  noteSet(drive, "speed", n)
  o(string.format("Speed set to %.2fx", n), 0x00FF00)
end

local function cmdVolume(args, o)
  local drive, err = findDrive(nil)
  if not drive then o(err, 0xFF0000); return end
  if not args[2] then
    local v = recalled(drive, "volume")
    if v then o(string.format("Volume set here: %.2f", v), 0xFFFFFF)
    else o("The drive does not report its volume (setter only).", 0xAAAAAA) end
    return
  end
  local n = tonumber(args[2])
  if not n or n < 0 or n > 1 then
    o("Volume must be 0..1 (got " .. tostring(args[2]) .. ")", 0xFF0000); return
  end
  local ok, err2 = pcall(drive.setVolume, n)
  if not ok then o("setVolume failed: " .. tostring(err2), 0xFF0000); return end
  noteSet(drive, "volume", n)
  o(string.format("Volume set to %.2f", n), 0x00FF00)
end

local function cmdRewind(args, o)
  local drive, err = findDrive(nil)
  if not drive then o(err, 0xFF0000); return end
  if not drive.isReady() then o("No tape inserted.", 0xFF6600); return end
  pcall(drive.stop)
  -- Reuse the existing rewind helper if it's in scope.
  local size = drive.getSize() or 0
  if size > 0 then pcall(drive.seek, -size) end
  o("Rewound.", 0x00FF00)
end

--- Load a raw audio file (DFPWM) onto tape at position 0.
-- Writes the file bytes directly — no archive header. This is the
-- complement to `tape raw write` for the common "I want to put this
-- audio clip on a tape and play it" workflow.
local function cmdLoad(args, o)
  local file, overwrite = args[2], args[3] == "--overwrite"
  if not file then o("Usage: tape load <file.dfpwm> [--overwrite]", 0xAAAAAA); return end
  file = fullPath(file, o)
  if not file then return end
  if not fs or not fs.exists or not fs.exists(file) then
    o("Cannot read: " .. tostring(file), 0xFF0000); return
  end
  if tooMany(args, overwrite and 3 or 2, o) then return end
  local len = fs.size(file) or 0

  local drive, err = findDrive(nil)
  if not drive then o(err, 0xFF0000); return end
  if not drive.isReady() then o("No tape inserted.", 0xFF6600); return end
  local size = drive.getSize() or 0
  if len > size then
    o(string.format("File too large for tape (%s > %s)",
      fmtSize(len), fmtSize(size)), 0xFF0000); return
  end

  -- One song over another is what this is for; your files are not a song.
  local kind = whatIsOn(drive)
  if not overwrite and (kind == "archive" or kind == "encrypted") then
    o("This tape holds " .. (kind == "encrypted" and "an encrypted archive" or "an archive of files")
      .. ", so nothing was loaded.", 0xFF0000)
    o("To replace it: tape load " .. file .. " --overwrite", 0xAAAAAA)
    return
  end

  -- Rewind, then write in chunks. Tapes have a small per-call cap on
  -- write size in OC; BLOCK (8192) is well under any reasonable limit.
  pcall(drive.stop)
  pcall(drive.seek, -size)
  local written, why = fileToTape(drive, file, 0)
  if not written then o(why, 0xFF0000); return end
  local after = written < size - 1 and tapeRead(drive, math.min(BLOCK, size - 1 - written)) or ""
  pcall(drive.seek, -size)  -- rewind for immediate play
  o(string.format("Loaded %s onto tape. Run `tape play` to listen.",
    fmtSize(written)), 0x00FF00)
  if after:find("[^%z]") then
    o("What was longer than this is still on the tape, and plays on after it. To clear a tape first: tape erase full", 0xFF6600)
  end
end

-- ── FEAT-10 — Vault: encrypted data on tape and arbitrary files ──
-- Encrypt anything the tape module would otherwise write in cleartext.
-- The header carries the magic "TVAULT1\0" so decrypt can refuse to
-- run on tape contents that aren't actually a vault blob — which
-- matters because Computronics tapes are dual-use (data AND audio).
-- An audio tape being misinterpreted as data and "decrypted" would
-- produce garbage; the magic check fails loudly instead.

local function loadVault()
  -- Under the pkg sandbox the kernel injects a narrow `vault` global
  -- (encrypt/decrypt/isEncrypted) when the manifest declares the
  -- "vault" capability — kernel.vault itself is require-blocked there.
  if type(vault) == "table" and vault.encrypt and vault.decrypt then
    return vault
  end
  -- Unsandboxed contexts (kernel-side callers, off-box tests) can still
  -- reach the real module.
  local ok, v = pcall(require, "kernel.vault")
  if ok and v then return v end
  return nil
end

--! Largest single Lua string we will build out of tape data. Derived from
--! ACTUAL free RAM rather than a fixed constant: unlike launcher.lua's
--! 64 KiB menu cap, this module legitimately handles multi-MB archives, so
--! the honest ceiling is what the machine can hold. encrypt/decrypt keep the
--! input, the cipher output and the assembled blob alive at once, hence /3.
local function memBudget()
  local free = computer.freeMemory and computer.freeMemory() or 0
  if free <= 0 then return math.huge end  -- off-box tests: no OC memory model
  return math.floor(free / 3)
end

--- Read exactly `n` bytes from the current position, or nil on short read.
-- Yields every 8 blocks so a multi-MB read doesn't starve the scheduler
-- (the old readWholeTape yielded on the same cadence; keep it).
local function readExact(drive, n)
  local parts, got, blocks = {}, 0, 0
  while got < n do
    local ok, c = pcall(drive.read, math.min(BLOCK, n - got))
    if not ok or type(c) ~= "string" or #c == 0 then break end
    parts[#parts + 1] = c
    got = got + #c
    blocks = blocks + 1
    if (blocks % 8) == 0 then computer.pullSignal(0) end
  end
  if got < n then return nil end
  return table.concat(parts)
end

--- Read the archive region off a tape — entries plus the end-of-archive
--- marker — and nothing past it.
---
--! Replaces readWholeTape(), which pulled getSize() bytes into one string on
--! the claim that "tapes typically hold a few hundred KB at most". That is
--! false for a stock 4 MB Computronics tape, and it is the same pattern that
--! caused the "Tape Menu OOMs" bug that launcher.readTapeMenuFromDrive was
--! written to fix (see modules/tape-authenticator/package.lua). scanArchive()
--! already walks the entries structurally, so ask it how long the archive
--! actually is instead of reading the cartridge and discarding the padding.
--- Public so it can be unit-tested against a fake drive, the same way
--- launcher.readTapeMenuFromDrive is.
function mod.readArchiveFromDrive(drive)
  if not (drive and drive.read and drive.seek and drive.getSize) then
    return nil, "no tape drive"
  end
  local size = drive.getSize() or 0
  if size <= 0 then return nil, "No tape data." end
  if drive.stop then pcall(drive.stop) end

  local info = scanArchive(drive)          -- leaves the drive rewound
  local used = info.used or 0
  if used <= 0 or used > size then
    return nil, "No TOS data archive found on this tape."
  end
  local budget = memBudget()
  if used > budget then
    return nil, string.format(
      "Archive is %s but only ~%s of RAM is safely usable. Free memory first.",
      fmtSize(used), fmtSize(budget))
  end

  rewind(drive)
  local data = readExact(drive, used)
  if not data then return nil, "Short read while loading the archive." end
  return data, nil
end

--- Read a vault blob off a tape, bounded by the ctLen its header declares
--- rather than by the physical tape length.
--- Public for the same unit-testing reason as readArchiveFromDrive.
function mod.readVaultBlobFromDrive(drive)
  if not (drive and drive.read and drive.seek and drive.getSize) then
    return nil, "no tape drive"
  end
  local size = drive.getSize() or 0
  if size <= 0 then return nil, "No tape data." end
  if drive.stop then pcall(drive.stop) end

  rewind(drive)
  local head = size >= VAULT_HEADER and readExact(drive, VAULT_HEADER) or nil
  if not head then
    return nil, "Tape is not encrypted (no TOS vault header)."
  end
  local magic = head:sub(1, 8)
  if magic ~= VAULT_MAGIC_V1 and magic ~= VAULT_MAGIC_V2 then
    return nil, "Tape is not encrypted (no TOS vault header)."
  end

  --! ctLen is LITTLE-endian in the vault format; this module's own dec32 is
  --! big-endian, so decode it explicitly rather than reusing dec32.
  local b1, b2, b3, b4 = head:byte(VAULT_CTLEN_AT, VAULT_CTLEN_AT + 3)
  local ctLen = b1 | (b2 << 8) | (b3 << 16) | (b4 << 24)
  local total = VAULT_HEADER + ctLen
  if ctLen <= 0 or total > size then
    return nil, "Vault blob is truncated or its length field is corrupt."
  end
  local budget = memBudget()
  if total > budget then
    return nil, string.format(
      "Encrypted blob is %s but only ~%s of RAM is safely usable.",
      fmtSize(total), fmtSize(budget))
  end

  local ct = readExact(drive, ctLen)
  if not ct then return nil, "Short read while loading the encrypted blob." end
  return head .. ct, nil
end

local function writeWholeTape(drive, data)
  --! The drive drops what runs past the end without a word, and this writes
  --! over the only copy: a nearly full archive that grew by its encryption
  --! header could never be read again.
  if #data > usable(drive) then
    return false, string.format("Nothing was changed: the result is %s, and the tape holds %s.",
      fmtSize(#data), fmtSize(drive.getSize() or 0))
  end
  drive.stop()
  drive.seek(-(drive.getSize() or 0))
  --! In one write, for there is no other copy: half an archive under half of
  --! its encrypted form is neither, and that is what a power cut left.
  local ok, werr = pcall(drive.write, data)
  if not ok then return false, "write failed: " .. tostring(werr) end
  local written = #data
  if not headIsAt(drive, written) then return false, GONE .. " It is as it was." end
  -- Pad the trailing portion of the tape with NULs so the new content
  -- is unambiguously shorter than whatever was there before.
  local tail = (drive.getSize() or 0) - written
  if tail > 0 then
    local pad = string.rep("\0", math.min(tail, BLOCK))
    while tail > 0 do
      local n = math.min(#pad, tail)
      pcall(drive.write, pad:sub(1, n))
      tail = tail - n
      if (tail / BLOCK) % 8 == 0 then computer.pullSignal(0) end
    end
  end
  drive.stop()
  drive.seek(-(drive.getSize() or 0))
  return true
end

local function cmdEncrypt(args, o)
  local passphrase = args[2]
  if not passphrase or #passphrase < 1 then
    o("Usage: tape encrypt <passphrase>", 0xAAAAAA)
    o("  Encrypts the tape's data archive in place. Refuses if the", 0xAAAAAA)
    o("  tape doesn't start with a TOS archive header (we don't want", 0xAAAAAA)
    o("  to encrypt an audio tape by accident).", 0xAAAAAA)
    return
  end
  if tooMany(args, 2, o) then return end
  local v = loadVault()
  if not v then o("vault module unavailable", 0xFF0000); return end

  local drive, err = findDrive(nil)
  if not drive then o(err, 0xFF0000); return end
  if not drive.isReady() then o("No tape inserted.", 0xFF6600); return end

  local kind = whatIsOn(drive)
  if kind == "encrypted" then
    o("Tape is already encrypted. Use 'tape decrypt' first.", 0xFF6600); return
  end
  if kind ~= "archive" then
    o("Tape does not start with a TOS data archive header.", 0xFF6600)
    o("Refusing to encrypt — audio tapes would become unplayable.", 0xFF6600)
    o("Use 'tape store' first, then encrypt.", 0xAAAAAA)
    return
  end

  -- Reads exactly the archive (entries + EOA marker); the stale padding
  -- past it never enters RAM, so there is nothing left to strip here.
  local data, rerr = mod.readArchiveFromDrive(drive)
  if not data then o(tostring(rerr), 0xFF0000); return end

  local blob, info = v.encrypt(data, passphrase)
  if not blob then o("encrypt failed: " .. tostring(info), 0xFF0000); return end

  local ok2, werr = writeWholeTape(drive, blob)
  if not ok2 then o(tostring(werr), 0xFF0000); return end
  o(string.format("Encrypted %s -> %s on tape (algo=%s).",
    fmtSize(#data), fmtSize(#blob), info.algo), 0x00FF00)
end

local function cmdDecrypt(args, o)
  local passphrase = args[2]
  if not passphrase or #passphrase < 1 then
    o("Usage: tape decrypt <passphrase>", 0xAAAAAA); return
  end
  if tooMany(args, 2, o) then
    o("(It used to take the first word and drop the rest. A tape locked that way opens with that word.)", 0xAAAAAA)
    return
  end
  local v = loadVault()
  if not v then o("vault module unavailable", 0xFF0000); return end

  local drive, err = findDrive(nil)
  if not drive then o(err, 0xFF0000); return end
  if not drive.isReady() then o("No tape inserted.", 0xFF6600); return end

  -- Bounded by the header's ctLen, so the trailing tape padding is never
  -- read at all — no over-read to trim before vault.decrypt, and the
  -- magic check (both wire versions) happens inside the reader.
  local data, rerr = mod.readVaultBlobFromDrive(drive)
  if not data then o(tostring(rerr), 0xFF6600); return end

  local plaintext, dinfo = v.decrypt(data, passphrase)
  if not plaintext then
    o("Decrypt failed: " .. tostring(dinfo), 0xFF0000)
    return
  end

  local ok2, werr = writeWholeTape(drive, plaintext)
  if not ok2 then o(tostring(werr), 0xFF0000); return end
  o(string.format("Decrypted %s -> %s on tape.",
    fmtSize(#data), fmtSize(#plaintext)), 0x00FF00)
end

-- FEAT-10 (extension) — vault encrypt/decrypt on arbitrary files,
-- including ones living on floppy disks under /mnt/<label>/. This is
-- the "extend to floppies" the user asked about: the same encrypted
-- format works on any byte string, and floppies appear as plain files
-- on disk so there's no special-casing.
local function cmdVault(args, o)
  local sub = args[2]
  if sub ~= "encrypt" and sub ~= "decrypt" then
    o("Usage: tape vault encrypt <src> <dst> <passphrase>", 0xAAAAAA)
    o("       tape vault decrypt <src> <dst> <passphrase>", 0xAAAAAA)
    o("  Encrypt or decrypt a file (works on /mnt/<floppy>/ paths too).", 0xAAAAAA)
    return
  end
  local src, dst, passphrase = args[3], args[4], args[5]
  if not src or not dst or not passphrase then
    o("Need src, dst, and passphrase.", 0xFF0000); return
  end
  if tooMany(args, 5, o) then
    if sub == "decrypt" then
      o("(It used to take the first word and drop the rest. A file locked that way opens with that word.)", 0xAAAAAA)
    end
    return
  end
  src = fullPath(src, o)
  dst = src and fullPath(dst, o)
  if not dst then return end
  local v = loadVault()
  if not v then o("vault module unavailable", 0xFF0000); return end
  if not fs.exists(src) then o("No such file: " .. src, 0xFF0000); return end
  if fs.normalize(dst) ~= fs.normalize(src) and there(dst, o) then return end

  local data, rwhy = fs.readFile(src)
  if not data then o("Cannot read " .. src .. ": " .. tostring(rwhy), 0xFF0000); return end
  local save = fs.normalize(dst) == fs.normalize(src) and saveInPlace or saveFile

  if sub == "encrypt" then
    local blob, info = v.encrypt(data, passphrase)
    if not blob then o("encrypt failed: " .. tostring(info), 0xFF0000); return end
    local ok2, werr = save(dst, blob)
    if not ok2 then o("write failed: " .. tostring(werr), 0xFF0000); return end
    o(string.format("Encrypted %s -> %s (algo=%s).",
      fmtSize(#data), fmtSize(#blob), info.algo), 0x00FF00)
  else
    if not v.isEncrypted(data) then
      o("Source is not a TOS vault blob.", 0xFF6600); return
    end
    local plaintext, dinfo = v.decrypt(data, passphrase)
    if not plaintext then o("Decrypt failed: " .. tostring(dinfo), 0xFF0000); return end
    local ok2, werr = save(dst, plaintext)
    if not ok2 then o("write failed: " .. tostring(werr), 0xFF0000); return end
    o(string.format("Decrypted %s -> %s.",
      fmtSize(#data), fmtSize(#plaintext)), 0x00FF00)
  end
end

-- ── Main command dispatcher ──────────────────────────────

local function tapeCmd(args, o)
  local sub = args[1]

  if not sub or sub == "help" then
    o("=== Tape Module ===", 0xFFFF00)
    o("", 0xFFFFFF)
    o(" Discovery & Info", 0x00FF00)
    o("  tape detect           List tape drives and status", 0xFFFFFF)
    o("  tape info             Tape details (label, size, format)", 0xFFFFFF)
    o("  tape state            Current head position, speed, volume", 0xFFFFFF)
    o("  tape label [name]     Get or set tape label", 0xFFFFFF)
    o("", 0xFFFFFF)
    o(" Archive Operations", 0x00FF00)
    o("  tape store <path>     Archive file/directory to tape", 0xFFFFFF)
    o("  tape restore [path]   Restore archive to path (default: your home)", 0xFFFFFF)
    o("  tape list             List entries in tape archive", 0xFFFFFF)
    o("", 0xFFFFFF)
    o(" Audio Playback (EXP-1)", 0x00FF00)
    o("  tape play             Start playback from current position", 0xFFFFFF)
    o("  tape stop             Stop playback", 0xFFFFFF)
    o("  tape rewind           Stop and seek to start of tape", 0xFFFFFF)
    o("  tape speed [0.25-2.0] Get or set playback speed", 0xFFFFFF)
    o("  tape volume [0-1]     Get or set playback volume", 0xFFFFFF)
    o("  tape load <file>      Rewind, write file (DFPWM) to tape", 0xFFFFFF)
    o("", 0xFFFFFF)
    o(" Low-Level Tools", 0x00FF00)
    o("  tape dump [off] [len] Hex dump (default: 0, 128)", 0xFFFFFF)
    o("  tape seek <pos>       Move tape head to byte position", 0xFFFFFF)
    o("  tape erase [full]     Quick-erase or full zero-wipe", 0xFFFFFF)
    o("", 0xFFFFFF)
    o(" Raw I/O", 0x00FF00)
    o("  tape raw read <off> <len> <file>", 0xFFFFFF)
    o("     Read raw bytes from tape into a file", 0xAAAAAA)
    o("  tape raw write <off> <file>", 0xFFFFFF)
    o("     Write raw file bytes to tape at offset", 0xAAAAAA)
    o("", 0xFFFFFF)
    o(" Encryption (FEAT-10)", 0x00FF00)
    o("  tape encrypt <passphrase>      Encrypt the tape's data archive", 0xFFFFFF)
    o("  tape decrypt <passphrase>      Decrypt the tape's data archive", 0xFFFFFF)
    o("  tape vault encrypt <src> <dst> <passphrase>", 0xFFFFFF)
    o("     Encrypt any file (works on floppy paths too)", 0xAAAAAA)
    o("  tape vault decrypt <src> <dst> <passphrase>", 0xFFFFFF)
    o("     Decrypt any vault file", 0xAAAAAA)
    return
  end

  if     sub == "detect"  then cmdDetect(args, o)
  elseif sub == "info"    then cmdInfo(args, o)
  elseif sub == "state"   then cmdState(args, o)
  elseif sub == "label"   then cmdLabel(args, o)
  elseif sub == "store"   then cmdStore(args, o)
  elseif sub == "restore" then cmdRestore(args, o)
  elseif sub == "list"    then cmdList(args, o)
  elseif sub == "erase"   then cmdErase(args, o)
  elseif sub == "dump"    then cmdDump(args, o)
  elseif sub == "seek"    then cmdSeek(args, o)
  elseif sub == "play"    then cmdPlay(args, o)
  elseif sub == "stop"    then cmdStop(args, o)
  elseif sub == "rewind"  then cmdRewind(args, o)
  elseif sub == "speed"   then cmdSpeed(args, o)
  elseif sub == "volume"  then cmdVolume(args, o)
  elseif sub == "load"    then cmdLoad(args, o)
  elseif sub == "encrypt" then cmdEncrypt(args, o)
  elseif sub == "decrypt" then cmdDecrypt(args, o)
  elseif sub == "vault"   then cmdVault(args, o)
  elseif sub == "raw"     then
    local rawSub = args[2]
    if rawSub == "read"  then cmdRawRead(args, o)
    elseif rawSub == "write" then cmdRawWrite(args, o)
    else
      o("Usage: tape raw read|write ...", 0xAAAAAA)
      o("  tape raw read <offset> <length> <file>", 0xAAAAAA)
      o("  tape raw write <offset> <file>", 0xAAAAAA)
    end
  else
    o("Unknown subcommand: " .. tostring(sub), 0xFF6600)
    o("Type 'tape help' for usage.", 0xAAAAAA)
  end
end

-- ── Module return ────────────────────────────────────────
-- Module system expects: { commands = { name = fn } }

mod.commands = {
  tape = tapeCmd,
}

return mod
