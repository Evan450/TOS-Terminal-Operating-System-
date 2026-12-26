-- SPDX-License-Identifier: GPL-3.0-or-later
-- Copyright (C) 2026 Discover! Interactive
-- ╔══════════════════════════════════════════════════════════════╗
-- ║  foreman.journal — the Foreman's log                         ║
-- ╚══════════════════════════════════════════════════════════════╝
-- One line per action. Each line ends in a MAC over itself and the MAC of
-- the line before, made with a key the kernel keeps, so a line changed,
-- taken out or put in shows up in check(). A signed `head` file says where
-- the log begins and ends, which is what shows a tail cut off or an old
-- segment gone.
--
--   seq|real|game|kind|who|account|shown|seat|verb|answer|what|mac
--
-- What this cannot show: a log AND its head both put back to an older copy
-- of themselves, or the work of somebody who has read the key.
--
-- Segments are files named after their first entry. The oldest goes when the
-- whole is over its bound.

local journal = {}

local FIELDS = { "seq", "real", "game", "kind", "who", "account", "shown", "seat",
                 "verb", "answer", "what" }
local MAC_LEN  = 32          -- hex digits kept of an HMAC-SHA256: 128 bits
local MAX_WHAT = 160
local MAX_WAIT = 40          -- lines kept in memory while the disk refuses

--- One field: nothing in it can end the field or the line.
local function clean(v, max)
  if v == nil or v == "" then return "-" end
  local s = tostring(v)
  if #s > max * 2 then s = s:sub(1, max * 2) end
  s = s:gsub("%c", " "):gsub("|", "/"):gsub("  +", " ")
  if #s > max then s = s:sub(1, max - 3) .. "..." end
  return s
end

local function split(line)
  if #line > 480 then return nil end     -- longer than append writes
  local e, n = {}, 0
  for part in (line .. "|"):gmatch("([^|]*)|") do
    n = n + 1
    if FIELDS[n] then e[FIELDS[n]] = part
    elseif n == #FIELDS + 1 then e.mac = part end
  end
  if n ~= #FIELDS + 1 then return nil end
  e.seq = math.tointeger(tonumber(e.seq))
  if not e.seq then return nil end
  e.real, e.game = tonumber(e.real), tonumber(e.game) or 0
  return e
end

--- Lines of `text`, with where each ended. string.find with plain=true: over
--- a long string OpenComputers runs patterns in a slow matcher.
local function eachLine(text)
  local at = 1
  return function()
    if at > #text then return nil end
    local nl = text:find("\n", at, true)
    local line = text:sub(at, (nl or #text + 1) - 1)
    at = (nl or #text) + 1
    return line, nl ~= nil
  end
end

--- @param d { fs, crypto, dir, key_path, max_kb, clock = fn -> real|nil, game,
---            yield = fn, warn = fn }
function journal.new(d)
  local J = {}
  local fs, crypto = d.fs, d.crypto
  local dir = d.dir
  local maxBytes = math.max(32, tonumber(d.max_kb) or 128) * 1024
  local segBytes = math.floor(maxBytes / 8)
  local key
  local seq, mac = 0, ("0"):rep(MAC_LEN)
  local first = 1              -- the oldest entry kept
  local cur, curSize           -- the segment being written, and its size
  local waiting, dropped = {}, 0
  local lastErr

  local function sign(prev, body)
    return crypto.hmac(key, prev .. "\n" .. body):sub(1, MAC_LEN)
  end
  local function segPath(n) return dir .. "/" .. ("%09d.log"):format(n) end
  local function headPath() return dir .. "/head" end

  local function mkdirs(path)
    local at = ""
    for part in path:gmatch("[^/]+") do
      at = at .. "/" .. part
      if not fs.exists(at) then fs.makeDirectory(at) end
    end
    return fs.exists(path)
  end

  --- The segments there are, oldest first, as their first entries' numbers.
  local function segments()
    local out = {}
    for _, name in ipairs(fs.list(dir) or {}) do
      local n = tostring(name):match("^(%d+)%.log$")
      if n then out[#out + 1] = math.tointeger(tonumber(n)) end
    end
    table.sort(out)
    return out
  end

  local function headBody(f, s, m) return ("head|%d|%d|%s"):format(f, s, m) end
  local function saveHead()
    local body = headBody(first, seq, mac)
    return fs.writeFileAtomic(headPath(), body .. "|" .. sign("head", body) .. "\n")
  end
  --- first, last, mac of the last; or nil and why.
  local function readHead()
    local raw = fs.readFile(headPath())
    if not raw then return nil, "missing" end
    local f, s, m, sig = raw:sub(1, 200):match("^head|(%d+)|(%d+)|(%x+)|(%x+)")
    if not f or not crypto.ctEquals(sig, sign("head", ("head|%s|%s|%s"):format(f, s, m))) then
      return nil, "altered"
    end
    return math.tointeger(tonumber(f)), math.tointeger(tonumber(s)), m
  end

  -- A segment's first line carries the MAC it goes on from, signed: when the
  -- segment before it has been rotated out, that is where the chain starts.
  local function segHead(n, prev) return ("seg|%d|%s"):format(n, prev) end
  local function openSegment()
    local n = seq + 1
    local body = segHead(n, mac)
    local text = body .. "|" .. sign("seg", body) .. "\n"
    local ok, err = fs.writeFile(segPath(n), text)
    if not ok then pcall(fs.remove, segPath(n)); return false, err end
    cur, curSize = segPath(n), #text
    return true
  end

  local function rotate()
    local segs = segments()
    local total, sizes = 0, {}
    for i, n in ipairs(segs) do sizes[i] = fs.size(segPath(n)); total = total + sizes[i] end
    local i = 1
    while total > maxBytes and i < #segs do
      total = total - sizes[i]
      i = i + 1
    end
    if i == 1 then return end
    -- The head first: a crash after this leaves files to tidy at the next
    -- start, one before it would read as files somebody took.
    first = segs[i]
    saveHead()
    for k = 1, i - 1 do fs.remove(segPath(segs[k])) end
  end

  local function write(body)
    if not cur or curSize > segBytes then
      local ok, err = openSegment()
      if not ok then return false, err end
      rotate()
    end
    local n = seq + 1
    local line = n .. "|" .. body
    local m = sign(mac, line)
    local text = line .. "|" .. m .. "\n"
    local ok, err = fs.appendFile(cur, text)
    if not ok then
      --! A full disk can take half a line. What follows then goes in a new
      --! segment, or the next good line would join the broken one.
      cur = nil
      return false, err
    end
    seq, mac, curSize = n, m, curSize + #text
    saveHead()
    return true
  end

  local function flush()
    while waiting[1] do
      local ok, err = write(waiting[1])
      if not ok then lastErr = tostring(err or "write failed"); return false end
      table.remove(waiting, 1)
    end
    lastErr = nil
    return true
  end

  --- Write one entry. `e`: { kind, who, account, shown, seat, verb, answer,
  --- what }. A line the disk refuses waits in memory for the next one.
  --- @return the entry's number, or nil and why it is not on the disk
  function J.append(e)
    local real, game = d.clock()
    local body = table.concat({
      real and ("%d"):format(real) or "-", ("%d"):format(game or 0),
      clean(e.kind or "system", 8), clean(e.who, 24), clean(e.account, 24), clean(e.shown, 10),
      clean(e.seat, 16), clean(e.verb, 16), clean(e.answer, 10), clean(e.what, MAX_WHAT),
    }, "|")
    if #waiting >= MAX_WAIT then table.remove(waiting, 1); dropped = dropped + 1 end
    waiting[#waiting + 1] = body
    if not flush() then
      if d.warn then d.warn("the log could not be written: " .. lastErr) end
      return nil, lastErr
    end
    if dropped > 0 then
      local n = dropped
      dropped = 0
      J.append({ verb = "log", answer = "failed", what = n .. " entries were lost while the disk was full" })
    end
    return seq
  end

  --- Can an action be written down? Asked before anything is changed.
  function J.ready()
    if #waiting > 0 and not flush() then return false, lastErr end
    local free = fs.spaceFree and fs.spaceFree(dir)
    if type(free) == "number" and free < 1024 then return false, "the disk is full" end
    return true
  end

  function J.last() return seq end
  function J.first() return first end

  --- Open the log, or begin one. A torn last line (power cut) is taken off
  --- and said, and the chain goes on from the last whole entry.
  function J.open()
    if not mkdirs(dir) then return false, "cannot make " .. dir end
    key = fs.readFile(d.key_path)
    local fresh = not (type(key) == "string" and #key >= 16)
    if fresh then
      key = crypto.salt(32)
      mkdirs(d.key_path:match("^(.*)/[^/]+$"))
      local ok, err = fs.writeFile(d.key_path, key)
      if not ok then return false, "cannot store the log's key: " .. tostring(err) end
    end
    local function note(what) J.append({ verb = "log", answer = "failed", what = what }) end
    local segs = segments()
    local hf, hs, hm = readHead()
    while hf and segs[2] and segs[1] < hf do      -- a rotation that was cut short
      fs.remove(segPath(table.remove(segs, 1)))
    end
    if #segs == 0 then
      if hf then
        -- The head remembers more than there is. The count goes on from
        -- there, so that what is gone stays visible to check().
        first, seq, mac = hf, hs, hm
        note("entries " .. hf .. " to " .. hs .. " are gone")
      elseif not fresh then
        note("a log was here before, and it is gone")
      end
      return true
    end
    first = hf and math.min(hf, segs[1]) or segs[1]
    local n = segs[#segs]
    local text = fs.readFile(segPath(n)) or ""
    local kept, torn, lastEntry, prev = 0, false, nil, nil
    for line, whole in eachLine(text) do
      if not whole then torn = true; break end
      local e = split(line)
      if e then lastEntry = e
      elseif not prev then prev = line:match("^seg|%d+|(%x+)|") end
      kept = kept + #line + 1
    end
    if lastEntry then seq, mac = lastEntry.seq, lastEntry.mac
    else seq, mac = n - 1, prev or mac end
    if fresh or torn or not prev then
      -- Never on from a broken line, nor under a key the lines before it were
      -- not signed with.
      cur = nil
    else
      cur, curSize = segPath(n), kept
    end
    if hf and hs > seq then
      local short = seq
      seq, mac, cur = hs, hm, nil
      note("the log ended at entry " .. short .. " and should go to " .. hs)
    elseif torn then
      note("a half-written line at the end, as a power cut leaves")
    end
    if fresh then note("the log's key was gone: entries before this one cannot be checked")
    elseif not hf then note("the log's head file was missing or altered") end
    if first < segs[1] then note("entries " .. first .. " to " .. segs[1] - 1 .. " are gone") end
    return true
  end

  --- Entries, oldest first. `q`: { n = how many at most (100), who = name in
  --- lower case, accounts = true to take it as an account's too where no
  --- person is named, since = real seconds since 1970 or nil, since_game,
  --- before = only entries below this number, pick = fn(entry) }
  function J.read(q)
    q = q or {}
    local n = math.max(1, math.min(tonumber(q.n) or 20, 100))
    local out = {}
    local segs = segments()
    for i = #segs, 1, -1 do
      if not (q.before and segs[i] >= q.before) then
        local text = fs.readFile(segPath(segs[i])) or ""
        local here, older = {}, false
        for line in eachLine(text) do
          local e = split(line)
          if e then
            local late = true
            if q.since and e.real then late = e.real >= q.since
            elseif q.since_game then late = e.game >= q.since_game end
            if not late then older = true end
            if late and (not q.before or e.seq < q.before)
               and (not q.who or e.who:lower() == q.who
                 or q.accounts and e.who == "-" and e.account:lower() == q.who) and (not q.pick or q.pick(e)) then
              e.mac = nil
              here[#here + 1] = e
              if #here > n then table.remove(here, 1) end
            end
          end
        end
        text = nil
        for k = #here, 1, -1 do
          if #out < n then table.insert(out, 1, here[k]) end
        end
        if #out >= n or older then break end
        if d.yield then d.yield() end
      end
    end
    return out
  end

  --- Every entry from number `from` on, oldest first: fn(entry).
  function J.scan(from, fn)
    local segs = segments()
    for i, n in ipairs(segs) do
      if not (segs[i + 1] and segs[i + 1] <= from) then
        for line in eachLine(fs.readFile(segPath(n)) or "") do
          local e = split(line)
          if e and e.seq >= from then fn(e) end
        end
        if d.yield then d.yield() end
      end
    end
  end

  --- Go through the whole chain. Returns { ok, entries, first, last,
  --- problems = { text, ... } }: what is wrong and at which entry.
  function J.check()
    local res = { entries = 0, problems = {}, more = 0 }
    local function bad(text)
      if #res.problems < 12 then res.problems[#res.problems + 1] = text
      else res.more = res.more + 1 end
    end
    local function range(a, b)
      return a == b and ("entry " .. a .. " is") or ("entries " .. a .. " to " .. b .. " are")
    end
    -- What the service itself knows counts for more than the file, and it is
    -- taken now: others may write while this reads.
    local upto, uptoMac, from = seq, mac, first
    local grown = cur and fs.size(cur) ~= curSize
    local badAt
    local hf, hs = readHead()
    if not hf and upto > 0 then bad("the head file is " .. hs) end
    local segs = segments()
    local at, prev = from - 1, nil     -- the last entry seen, and its MAC
    if segs[1] and segs[1] > from then
      bad(range(from, segs[1] - 1) .. " missing")
      at = segs[1] - 1
    end
    for _, n in ipairs(segs) do
      local text = fs.readFile(segPath(n)) or ""
      local headSeen, usable = false, true
      for line, whole in eachLine(text) do
        if at >= upto and headSeen then break end
        if not headSeen then
          headSeen = true
          local sn, sp, sig = line:match("^seg|(%d+)|(%x+)|(%x+)$")
          if not sn or not crypto.ctEquals(sig, sign("seg", ("seg|%s|%s"):format(sn, sp)))
             or tonumber(sn) ~= n then
            bad("the file that begins at entry " .. n .. " cannot be checked: its first line was altered, or the key was replaced")
            usable = false
            break
          end
          if n > at + 1 then bad(range(at + 1, n - 1) .. " missing"); at = n - 1
          elseif prev and prev ~= sp then bad("the file that begins at entry " .. n .. " does not go on from the one before it") end
          prev = sp
        elseif not whole then
          -- A line cut by a power failure; its number was given again.
        else
          local e = split(line)
          local body = e and line:sub(1, #line - #e.mac - 1)
          if not e then bad("a line after entry " .. at .. " is not an entry")
          elseif e.seq <= at then bad("entry " .. e.seq .. " is there again after entry " .. at)
          else
            if e.seq > at + 1 then
              bad(range(at + 1, e.seq - 1) .. " missing")
            elseif not crypto.ctEquals(e.mac, sign(prev, body)) then
              bad("entry " .. e.seq .. " was altered")
              badAt = e.seq
            end
            at, prev = e.seq, e.mac
            res.entries = res.entries + 1
          end
        end
        if d.yield then d.yield() end
      end
      text = nil
      if not usable then
        -- Go on with the next file from where it says it begins.
        prev = nil
        for _, m in ipairs(segs) do if m > n then at = m - 1; break end end
        if n == segs[#segs] then at = upto end
      end
    end
    if at < upto then bad(range(at + 1, upto) .. " missing at the end")
    elseif prev and at == upto and prev ~= uptoMac and badAt ~= at then bad("entry " .. at .. " was altered") end
    if grown and #res.problems == 0 then bad("something else has written to the newest file") end
    if first > from then return J.check() end    -- the oldest were rotated out meanwhile
    res.first, res.last, res.ok = from, upto, #res.problems == 0
    return res
  end

  return J
end

journal._split = split
return journal
