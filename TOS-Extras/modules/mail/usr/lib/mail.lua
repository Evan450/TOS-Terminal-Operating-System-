-- SPDX-License-Identifier: GPL-3.0-or-later
-- Copyright (C) 2026 Discover! Interactive
-- ╔══════════════════════════════════════════════════════════════╗
-- ║  Optional Utilities — Mail (mesh mailbox service)            ║
-- ║                                                              ║
-- ║  Stage 5: mail left the base OS. The kernel now provides a   ║
-- ║  generic, service-multiplexed mesh transport (net.meshSend / ║
-- ║  net.meshOn — flood + dedup + TTL, store-and-forward,        ║
-- ║  end-to-end sealed, TRUSTED-only blind relays); this package ║
-- ║  is mail as a TENANT of that transport: mailbox storage at   ║
-- ║  /var/mail/<user>/inbox.dat, subject/body semantics, the     ║
-- ║  inbox/compose UIs (mailui = CLI TUI, mailapp = panels tab), ║
-- ║  and the rc.d service that registers the delivery handler at ║
-- ║  boot so store-and-forward receive works with nobody logged  ║
-- ║  in.                                                         ║
-- ║                                                              ║
-- ║  FULL-PRIV LIBRARY (blockfs precedent): loaded by the base   ║
-- ║  shell / rc via the real require, so it may use kernel.*.    ║
-- ║  The manifest declares no sandboxed command entrypoints.     ║
-- ║                                                              ║
-- ║  #SEC (review holdovers, both live here now):                ║
-- ║   • refuse-plaintext is enforced by the TRANSPORT            ║
-- ║     (net.meshSend); M.send only forwards an explicit         ║
-- ║     allowPlaintext, auto-allowing the "*" bulletin case      ║
-- ║     (a bulletin is public by definition, and the UIs label   ║
-- ║     it PLAINTEXT loudly).                                    ║
-- ║   • inbox access is enforced against the CALLING PROCESS's   ║
-- ║     kernel-stamped principal (users.currentSession), not a   ║
-- ║     caller-supplied session table: owner or ADMIN+ only.     ║
-- ╚══════════════════════════════════════════════════════════════╝

local M = {}

M._VERSION = "1.0.2"

-- Boot-order-proof requires (cluster lesson): rc.d loads this BEFORE the
-- OpenOS compat aliases exist — use the kernel modules directly.
local net       = require("kernel.net")
local fs        = require("kernel.fs")
local serialize = require("kernel.serialize")
local log
do
  local ok, mod = pcall(require, "kernel.log")
  if ok and mod and mod.info then log = mod
  else log = { info = function() end, warn = function() end, error = function() end } end
end

M.MAX_BODY    = 4096    -- chars; keeps a sealed payload under the mesh cap
M.MAX_SUBJECT = 120
M.MAX_BOX     = 200     -- inbox entries retained (oldest pruned)
M.MAX_BOX_BYTES = 200 * 1024   -- and as a file (boxLimit, below)

-- ============================================================
-- Pure helpers (shared by the CLI TUI and the panels tab)
-- ============================================================

--- Display name for a message's sender: the user name if present, else a
--- short form of the network address. Pure.
function M.senderName(m)
  if type(m) ~= "table" then return "?" end
  if type(m.fromUser) == "string" and m.fromUser ~= "" then return m.fromUser end
  return (tostring(m.from or "?")):sub(1, 8)
end

--! Who an answer to `m` goes to, and its subject. The person AND their
--! machine: the name on its own ("root") names no machine, so every reply was
--! refused with "no shared secret with root". (test_mail_reply.lua)
function M.replyTo(m)
  local at = tostring(m.from or "")
  local trust = net.getTrust and net.getTrust()
  -- The start of the address, as every list prints it, when it names one peer.
  if trust and trust.resolveAddress and trust.resolveAddress(at:sub(1, 8)) == at then at = at:sub(1, 8) end
  local who = type(m.fromUser) == "string" and m.fromUser or ""
  local subj = m.subject or ""
  if subj ~= "" and not subj:match("^[Rr][Ee]:") then subj = "Re: " .. subj end
  return (who ~= "" and at ~= "") and (who .. "@" .. at) or at, subj
end

--- What to add to a mail's subject when it was for a name with no account
--- here (it is in the machine's box, read by `me`).
function M.strayNote(m, me)
  return (m.user and m.user ~= me) and ("  (for " .. tostring(m.user) .. ", who has no account here)") or ""
end

--- HH:MM:SS from a message's `ts` (the SENDER's uptime-seconds at send
--- time — mesh has no wall clock to share across machines; see
--- net/mesh.lua's own comment on the field). Unknown/missing timestamps
--- (older stored mail predates this, or a sealed message never opened)
--- fall back to a same-width placeholder so the inbox columns don't
--- shift between rows. Same formula chat already uses, for one
--- convention across both. Pure.
function M.formatTs(ts)
  if type(ts) ~= "number" then return "--:--:--" end
  ts = math.max(0, ts)
  local h = math.floor(ts / 3600)
  local m = math.floor((ts % 3600) / 60)
  local s = math.floor(ts % 60)
  return string.format("%02d:%02d:%02d", h, m, s)
end

-- In characters, not bytes: textcol.lua counts as the screen does. Read by the
-- two screens, which are the only ones that need it; a TOS from before it had
-- `typed` takes English letters, as it does at its own prompt.
local function textcol() return require("shell.panels.textcol") end

--- The letter a key types, or nil.
function M.typed(ch)
  local tc = textcol()
  if tc.typed then return tc.typed(ch) end
  return ch and ch >= 32 and ch < 127 and string.char(ch) or nil
end

--- `s` without its last character.
function M.shorter(s) return s:sub(1, textcol().prevCol(s, #s + 1) - 1) end

--- The last `width` cells of `s`.
function M.tail(s, width)
  local tc = textcol()
  local n = tc.cells(s)
  return n > width and tc.slice(s, n - width + 1, n) or s
end

--- A mail's text in rows of `width` cells.
function M.fold(text, width)
  local tc, out = textcol(), {}
  for raw in (tostring(text or "") .. "\n"):gmatch("(.-)\n") do
    repeat
      local next = tc.colOf(raw, width + 1)
      out[#out + 1] = raw:sub(1, next - 1)
      raw = raw:sub(next)
    until raw == ""
  end
  return out
end

--- One inbox row: unread marker, index, time sent, sender, subject — fit
--- to `width`. Unread mail is marked "*". Pure.
function M.inboxRow(m, idx, width)
  local rd   = (type(m) == "table" and m.read) and " " or "*"
  local who  = M.senderName(m):sub(1, 12)
  local subj = (type(m) == "table" and m.subject ~= "" and m.subject) or "(no subject)"
  local when = M.formatTs(type(m) == "table" and m.ts or nil)
  local line = string.format(" %s %2d %s %-12s  %s", rd, idx, when, who, subj)
  width = width or 60
  local tc = textcol()
  if tc.cells(line) > width then line = tc.slice(line, 1, width - 1) .. "~" end
  return line
end

--- Resolve a typed recipient ("peer", "alias", "user@peer", "*") to
--- (toAddr, ruser) using an alias resolver. Pure given `resolve`.
function M.resolveRecipient(to, resolve)
  if not to or to == "" then return nil end
  local ruser, host = to:match("^([^@]+)@(.+)$")
  host = host or to
  local toAddr = host
  if host == "*" then
    toAddr = "*"
  elseif resolve then
    toAddr = resolve(host) or host
  end
  return toAddr, ruser
end

-- ============================================================
-- Mailbox (persisted inbox behind an injected store)
-- ============================================================
-- store = { exists(path)->bool, setAside(path)->newpath|nil,
--           read(path)->str|nil[,err], write(path,str)->ok[,err] }
-- or, in place of read and write, a piece at a time:
--   open(path)->next|nil[,err],close   next() -> piece, or nil at the end
--   save(path,each)->ok[,err]      each(put) hands every piece to put()

--! A box is read and written one mail at a time. As one string it needs its
--! size in memory several times over (the pieces, the buffer they are joined
--! in, the result), and a 2 MB machine with 900 KB free could not read a
--! 186 KB box or save a 143 KB one (headless, 2026-12-23).
--! (test_mail_box_limits.lua)

local OOM, SLOW = "not enough memory", "too long without yielding"

--! Plain searches only: on a string of 500 characters or more OC runs a
--! pattern in a matcher written in Lua, and a 200 KB box took 2.4 s to read.
--- Hand each table one level down in `next`'s text to each(key, text): in
--- "return {[1]={...},[2]={...}}", the mails, until each returns true. Raises
--- when it is cut short or is not such a table.
local function eachRecord(next, each)
  local buf, at, depth, inString, from, key, closed = "", 1, 0, false, nil, nil, false
  local function first(a, b, c)
    local i = math.min(buf:find(a, at, true) or math.huge, buf:find(b, at, true) or math.huge,
      c and buf:find(c, at, true) or math.huge)
    return i < math.huge and i or nil
  end
  while true do
    local piece = next()
    if not piece then break end
    buf = buf .. piece
    while true do
      local i
      if inString then i = first('"', "\\") else i = first('"', "{", "}") end
      if not i then at = #buf + 1; break end
      local c = buf:sub(i, i)
      if c == "\\" then
        if i == #buf then at = i; break end      -- what it escapes comes next
        i = i + 1
      elseif c == '"' then inString = not inString
      elseif c == "{" then
        depth = depth + 1
        if depth == 2 then
          key, from = tonumber(buf:sub(1, i - 1):match("%[(%d+)%]%s*=%s*$")), i
        end
      else
        depth = depth - 1
        if depth == 1 then
          if each(key, buf:sub(from, i)) then return end
          buf, i, from = buf:sub(i + 1), 0, nil
        elseif depth == 0 then closed = true
        elseif depth < 0 then error("it ends twice", 0) end
      end
      at = i + 1
    end
    if not from and #buf > 4096 then error("it is not a list of mails", 0) end
  end
  if not closed or depth ~= 0 then error("it stops in the middle", 0) end
end

--- fn() -> ok, err, and once more when that ran out of memory: what was
--- missing is often only garbage (hal.reclaim says why). Not when `once`.
local function roomFor(fn, once)
  local function try()
    local okC, ok, err = pcall(fn)
    if not okC then return false, tostring(ok) end
    return ok, err
  end
  local ok, err = try()
  if not ok and not once and tostring(err):find(OOM, 1, true) then
    local okH, hal = pcall(require, "kernel.hal")
    if okH and type(hal) == "table" and hal.reclaim and hal.reclaim() then ok, err = try() end
  end
  return ok, err
end

--- How big a box may get. On a disk with no room for a second copy it is held
--- in memory to be saved, and a 2 MB machine with a shell running has about
--- 300 KB free.
local function boxLimit()
  local okC, computer = pcall(require, "computer")
  local total = okC and type(computer) == "table" and computer.totalMemory and computer.totalMemory()
  return math.min(M.MAX_BOX_BYTES, total and total // 16 or M.MAX_BOX_BYTES)
end

local Mailbox = {}
Mailbox.__index = Mailbox

function M.newMailbox(store, path)
  return setmetatable({ store = store, path = path, _cache = nil }, Mailbox)
end

--! A box that is there and does not load is not an empty box. It used to come
--! back as {}, and the next delivery saved that over everything in it: 58 long
--! mails passed the decoder's 256 KB and took each other with them. Any size
--! is read now (add() keeps it down), and what still will not load is said.
--! (test_mail_box_limits.lua)
--- each(key, text) for every mail in the file, as it is written there, until
--- it returns true. begin() is called first, and again before a second try
--- (none when `once`). Returns true, or nil, why, damaged.
function Mailbox:_each(begin, each, once)
  begin()
  if not self.store.exists(self.path) then return true end
  local readErr
  local ok, err = roomFor(function()
    begin()
    readErr = nil
    local next, oerr, close
    if self.store.open then next, oerr, close = self.store.open(self.path)
    else
      local data
      data, oerr = self.store.read(self.path)
      if data then next = function() local d = data; data = nil; return d end end
    end
    local first
    if next then
      local okR, piece = pcall(next)
      if okR then first = piece else next, oerr = nil, piece end
    end
    local okE, eerr = true, nil
    if not next then
      readErr = true
      okE, eerr = false, tostring(oerr or "no reason given")
    elseif first ~= nil and first ~= "" then              -- else a box with nothing in it
      okE, eerr = pcall(eachRecord, function()
        local p = first
        first = nil
        if p then return p end
        local okR, piece = pcall(next)
        if not okR then readErr = true; error(piece, 0) end
        return piece
      end, each)
    end
    if close then pcall(close) end
    return okE, eerr
  end, once)
  if ok then return true end
  err = tostring(err)
  if readErr or err:find(OOM, 1, true) or err:find(SLOW, 1, true) then
    return nil, "the inbox file cannot be read: " .. err, false
  end
  return nil, "the inbox file is damaged: " .. err, true
end

local function decoded(text)
  local m, derr = serialize.decode(text, { maxBytes = #text })
  if type(m) ~= "table" then error(derr, 0) end
  return m
end

-- What tells one mail from another.
local function idOf(m)
  return tostring(m.id or table.concat({ tostring(m.from), tostring(m.ts), tostring(m.subject) }, "|"))
end

--! Without their text, which is what a mail is made of: a screen keeps the list
--! for as long as it is open, and 70 long mails left a 2 MB machine 10 KB. A new
--! mail had no room to be looked at and was turned away, and a delete failed
--! and left "(inbox empty)" (headless, 2026-12-23). A mail's `body` is read
--! from the file when somebody asks for it. (test_mail_box_limits.lua)
--- What is in the file: { size=, key=, mail= } for every mail as it is written
--- there, and their places in the order of the keys. Or nil, why, damaged.
function Mailbox:_index()
  local list, order
  local meta = { __index = function(m, k) if k == "body" then return self:_body(m) end end }
  local ok, why, damaged = self:_each(function() list, order = {}, {} end, function(key, text)
    local m, n = decoded(text), #list + 1
    m.body = nil
    list[n], order[n] = { size = #text, key = key or n, mail = setmetatable(m, meta) }, n
  end)
  if not ok then return nil, why, damaged end
  table.sort(order, function(x, y) return list[x].key < list[y].key end)
  return list, order
end

-- The text of one mail in the list, or why there is none.
function Mailbox:_body(mail)
  local id, body = idOf(mail), nil
  local ok, why = self:_each(function() body = nil end, function(_, text)
    local m = decoded(text)
    if idOf(m) == id then body = tostring(m.body or "") end
    return body ~= nil
  end)
  return body or "(" .. (ok and "this mail is no longer in the inbox" or tostring(why)) .. ")"
end

--- The messages as they were when this box was opened, or {}, why, damaged.
--- Their `body` is read from the file each time it is asked for.
function Mailbox:load()
  if self._cache then return self._cache end
  local list, order, damaged = self:_index()
  if not list then return {}, order, damaged end
  local mails = {}
  for i, n in ipairs(order) do mails[i] = list[n].mail end
  self._cache = mails
  return mails
end

-- Write the text each(put) hands over.
function Mailbox:_store(each)
  if self.store.save then return self.store.save(self.path, each) end
  local parts = {}
  local ok, err = each(function(s) parts[#parts + 1] = s; return true end)
  if not ok then return false, err end
  return self.store.write(self.path, table.concat(parts))
end

-- The text of the box, as each(put), with `new` after the mails that `keep`
-- gives a place: keep[n] is the new place of the n-th mail in the file, which
-- holds `count` of them. swap(n, text) may give another text for one.
function Mailbox:_with(count, keep, swap, new)
  return function(put)
    local werr
    local function give(...)
      for _, s in ipairs({ ... }) do
        local okP, perr = put(s)
        if not okP then werr = tostring(perr or "write refused"); error(werr, 0) end
      end
    end
    return pcall(function()
      give("return {\n")
      local n, last, comma = 0, 0, ""
      if next(keep) then
        -- once: a second try would hand over what was written already
        local okE, eerr = self:_each(function() n = 0 end, function(_, text)
          n = n + 1
          if keep[n] then
            give(comma .. "[" .. keep[n] .. "]=", swap and swap(n, text) or text)
            comma, last = ",\n", math.max(last, keep[n])
          end
        end, true)
        if not okE then error(werr or eerr, 0) end
        if n ~= count then error("the inbox file changed while it was copied", 0) end
      end
      if new then give(comma .. "[" .. last + 1 .. "]=", new) end
      give("\n}")
    end)
  end
end

--! A screen keeps the box it opened, and the mail service puts new mail in the
--! file meanwhile: saving the screen's list to mark one mail read wiped a mail
--! its sender had been told was delivered. So the change is made to the file as
--! it is now, and the list keeps its order, so that a number still means the
--! mail it stands beside. (test_mail_box_limits.lua)
--- Mark the i-th mail shown as read, or remove it, in the file and in what is
--- shown. Returns true, or false and why.
function Mailbox:_change(i, remove)
  local shown = self:load()
  local mail = shown[i]
  if not mail then return false end
  local ok, err = roomFor(function()
    local list, order = self:_index()
    if not list then return false, order end
    local at
    for n, e in ipairs(list) do
      if idOf(e.mail) == idOf(mail) then at = n end
    end
    if not at then return false, "that mail is no longer there" end
    local keep, place = {}, 0
    for _, n in ipairs(order) do
      if n ~= at or not remove then place = place + 1; keep[n] = place end
    end
    return self:_store(self:_with(#list, keep, function(n, text)
      if n ~= at then return text end
      local m = decoded(text)
      m.read = true
      return serialize.compact(m)
    end))
  end)
  if not ok then return false, tostring(err or "write refused") end
  if remove then table.remove(shown, i) else mail.read = true end
  return true
end

--! A delivery copies the box one mail at a time instead of opening it: with
--! the inbox on the screen there was no room for a second copy of it, and the
--! mail was turned away for as long as the screen was open.
--! (test_mail_box_limits.lua)
-- The text a box holds after `msg` joins it, as each(put); or nil, true when
-- it is in there already, or nil, false, why, damaged.
function Mailbox:_joined(msg)
  local new, id = serialize.compact(msg), msg.id
  local list, order, damaged = self:_index()
  if not list then return nil, false, order, damaged end
  for _, e in ipairs(list) do
    if id ~= nil and e.mail.id == id then return nil, true end
  end

  -- The newest that fit, counting back from the end.
  local limit, total, keep, first = boxLimit(), 20 + #new + 10, {}, #order + 1
  while first > 1 and #order - first + 2 < M.MAX_BOX do
    total = total + list[order[first - 1]].size + 10
    if total > limit then break end
    first = first - 1
  end
  for i = first, #order do keep[order[i]] = i - first + 1 end
  return self:_with(#list, keep, nil, new)
end

-- Append a received message. De-dups by id (a re-flood of an already
-- delivered message must not pile up duplicate inbox entries). Prunes to
-- MAX_BOX and boxLimit(), dropping the oldest. Returns true if it was newly
-- added, false if it was here already, and false and a reason if it could not
-- be kept.
function Mailbox:add(msg)
  msg.read = false
  self._cache = nil
  local ok, err = roomFor(function()
    local each, have, why, damaged = self:_joined(msg)
    if have then return true, "duplicate" end
    if damaged then
      -- Keep the file for whoever can mend it and start a new box, or no mail
      -- would ever arrive again. Any other failure may pass.
      local kept = self.store.setAside and self.store.setAside(self.path)
      if kept then
        log.warn("mail", why .. "; kept it as " .. tostring(kept) .. " and started a new inbox")
        each, have, why = self:_joined(msg)
      end
    end
    if not each then return false, why end
    return self:_store(each)
  end)
  if not ok then return false, tostring(err or "write refused") end
  return err ~= "duplicate"
end

function Mailbox:list() return self:load() end
function Mailbox:get(i) return self:load()[i] end

function Mailbox:unread()
  local n = 0
  for _, m in ipairs(self:load()) do if not m.read then n = n + 1 end end
  return n
end

function Mailbox:markRead(i)
  local m = self:get(i)
  if not m then return false end
  if m.read then return true end
  return self:_change(i, false)
end

function Mailbox:delete(i)
  return self:_change(i, true)
end

-- ============================================================
-- Storage binding (/var/mail/<user>/inbox.dat, raw kernel fs)
-- ============================================================
-- The DELIVERY path writes via raw fs (kernel context — securefs's
-- /var/mail owner-or-ADMIN ACL protects interactive reads; see
-- test_mail_privacy in the base image). The username is sanitised so it
-- can't escape /var/mail.

-- `each`, with its pieces joined into blocks of about 4 KB: a write to a disk
-- costs the same whatever its size. Joined with .., which can collect garbage
-- to make room; table.concat cannot (hal.reclaim says why).
local function inBlocks(each)
  return function(put)
    local held = ""
    local ok, err = each(function(s)
      held = held .. s
      if #held < 4096 then return true end
      s, held = held, ""
      return put(s)
    end)
    if ok and held ~= "" then return put(held) end
    return ok, err
  end
end

-- Write what each(put) hands over to the file at `path`. A full disk answers
-- nil, and may only do so when the file is closed.
local function writePieces(path, each)
  local h, err = fs.open(path, "w")
  if not h then return false, tostring(err) end
  local function done(ok, res, why)
    if ok and res ~= false and not (res == nil and why) then return true end
    return false, tostring(why or (not ok and res) or "write refused")
  end
  local okC, ok, werr = pcall(each, function(s) return done(pcall(h.write, h, s)) end)
  if not okC then ok, werr = false, tostring(ok) end
  local okClose, cerr = done(pcall(h.close, h))
  if not ok then return false, werr end
  return okClose, cerr
end

local saves = 0       -- by this machine since it started: a file's date may be coarse

local function mailboxFor(user)
  user = (type(user) == "string" and user ~= "") and user or "_node"
  user = user:gsub("[^%w%._%-]", "_")
  local dir = "/var/mail/" .. user
  return M.newMailbox({
    exists = function(p)
      -- A cut in the middle of a save can leave only the new copy.
      if not fs.exists(p) then fs.recoverAtomic({ p }) end
      return fs.exists(p)
    end,
    stamp = function(p)
      return table.concat({ saves, tostring(fs.size(p)), tostring(fs.lastModified(p)), "" }, " ")
    end,
    open   = function(p)
      local h, err = fs.open(p, "r")
      if not h then return nil, err end
      return function()
        local ok, piece, why = pcall(h.read, h, 2048)
        if ok and piece then return piece end
        if not ok or why then error(tostring(ok and why or piece), 0) end
      end, nil, function() h:close() end
    end,
    --! Through a temporary file, so a disk with no room leaves the box as it
    --! was: opening inbox.dat to write empties it first. A box that is no
    --! bigger than the one it replaces always fits in place, and that is how
    --! mail can still be deleted on a disk with no room for a second copy.
    save   = function(p, each)
      saves = saves + 1
      if not fs.exists(dir) then pcall(fs.makeDirectory, dir) end
      -- fs.recoverAtomic makes a .tos-tmp the box when there is none. A first
      -- save has no box beside it either, and cut short it is half a mail.
      local tmp = p .. (fs.exists(p) and ".tos-tmp" or ".tos-part")
      each = inBlocks(each)
      local ok, err = writePieces(tmp, each)
      if ok then
        if fs.exists(p) and not fs.remove(p) then ok, err = false, "the old inbox file cannot be replaced" end
        if ok then return fs.rename(tmp, p) end
      end
      pcall(fs.remove, tmp)
      if not fs.exists(p) or tostring(err):find(OOM, 1, true) then return ok, err end
      -- All of it is made before the box is opened, which empties it.
      local parts, size = {}, 0
      local okE, eerr = each(function(s) parts[#parts + 1], size = s, size + #s; return true end)
      if not okE then return okE, eerr end
      if size > (tonumber(fs.size(p)) or 0) then return ok, err end
      return writePieces(p, function(put)
        for _, s in ipairs(parts) do
          local okP, perr = put(s)
          if not okP then return okP, perr end
        end
        return true
      end)
    end,
    setAside = function(p)
      local to, n = p .. ".damaged", 1
      while fs.exists(to) do n = n + 1; to = p .. ".damaged" .. n end
      return fs.rename(p, to) and to or nil
    end,
  }, dir .. "/inbox.dat")
end
M._mailboxFor = mailboxFor   -- test hook (not an access path — see inboxBox)

-- ============================================================
-- Inbox access (#SEC — principal-enforced, not caller-claimed)
-- ============================================================

-- Resolve the CALLER's identity from the kernel-stamped process
-- principal. Returns (user, tier, isKernel). Fails closed to guest when
-- the user system is up but no session exists.
local function callerPrincipal()
  local okU, users = pcall(require, "kernel.users")
  if not (okU and users and users.currentSession) then
    -- No user system (early boot / minimal box): kernel-equivalent.
    return nil, 3, true
  end
  local s = users.currentSession()
  if not s then return nil, 0, false end
  return s.user, s.tier or 0, s.isKernel or false
end

-- What a person reads: their own mail, then the machine's. Mail addressed
-- to a machine rather than user@machine (a bare peer, chat's /mail, a "*"
-- bulletin) is filed under _node, and every UI opens the reader's own box,
-- so nothing could read it: the sender saw "queued", the receiver acked it,
-- and it sat in /var/mail/_node (two machines, 2026-10-26). An admin sees
-- all of it. Anyone else sees only bulletins, which are public by
-- definition, and may not delete one: it is the machine's, not theirs.
-- Rows are recomputed on each call, so an index stays the one on screen.
local Merged = {}
Merged.__index = Merged

function Merged:rows()
  local rows = {}
  for i, m in ipairs(self.own:list()) do
    rows[#rows + 1] = { box = self.own, i = i, m = m }
  end
  for i, m in ipairs(self.machine:list()) do
    if self.all or m.to == "*" then
      rows[#rows + 1] = { box = self.machine, i = i, m = m }
    end
  end
  return rows
end

function Merged:list()
  local out = {}
  for _, r in ipairs(self:rows()) do out[#out + 1] = r.m end
  return out
end

function Merged:get(i)
  local r = self:rows()[i]
  return r and r.m or nil
end

function Merged:unread()
  local n = 0
  for _, r in ipairs(self:rows()) do if not r.m.read then n = n + 1 end end
  return n
end

function Merged:markRead(i)
  local r = self:rows()[i]
  return r ~= nil and r.box:markRead(r.i)
end

function Merged:delete(i)
  local r = self:rows()[i]
  if not r then return false end
  if r.box == self.machine and not self.all then return false, "it is the machine's mail, so only an admin can" end
  return r.box:delete(r.i)
end

--- The Mailbox object for `user` (list/markRead/delete/unread), or
--- (nil, reason), also when its file will not load. Its changed() says
--- whether the files were written since. Owner or ADMIN+ only — enforced
--- against the calling process's principal, so a sandboxed program that
--- require()s this lib can't read someone else's inbox by claiming a name.
--- Opening your OWN inbox also shows the machine's mail you may see (Merged,
--- above); an admin opening someone else's by name sees exactly that box.
function M.inboxBox(user)
  user = (type(user) == "string" and user ~= "") and user or "_node"
  local caller, tier, isKernel = callerPrincipal()
  if not (isKernel or tier >= 2 or (caller ~= nil and caller == user)) then
    return nil, "access denied: inbox '" .. tostring(user)
      .. "' is owner-or-admin only (you are " .. tostring(caller or "nobody") .. ")"
  end
  local own, machine = mailboxFor(user), mailboxFor("_node")
  local function stamp() return own.store.stamp(own.path) .. machine.store.stamp(machine.path) end
  local opened = stamp()
  local _, lerr = own:load()
  if lerr then return nil, lerr end
  local box = own
  if user ~= "_node" and caller == user then
    local merged = setmetatable({ own = own, machine = machine, all = isKernel or tier >= 2 }, Merged)
    if #merged:rows() > #own:list() then box = merged end
  end
  --! A screen asks every two seconds whether there is new mail, and used to
  --! read the whole box again to find out. (test_mail_box_limits.lua)
  box.changed = function() return stamp() ~= opened end
  return box
end

--- The inbox (array of message records) for `user`. Same enforcement.
function M.inbox(user)
  local box, err = M.inboxBox(user)
  if not box then return nil, err end
  return box:list()
end

-- ============================================================
-- Send / status (thin veneer over the mesh transport)
-- ============================================================

--- True when the mesh transport is up (network hardware present).
function M.available()
  return net.meshAvailable and net.meshAvailable() or false
end

-- A machine you trust, by its hostname. Any machine can claim any name, so
-- only trusted ones count, and only when a single one of them has it. What is
-- no such name goes on as it is: an address, or for the transport to refuse.
local function addressOf(to)
  if type(to) ~= "string" or to == "" then
    return nil, "no recipient: name a machine, user@machine, or * for every machine you trust"
  end
  if to == "*" then return to end
  local trust = net.getTrust and net.getTrust()
  if not (trust and trust.listPeers) or trust.resolveAddress(to) then return to end
  local found
  for _, p in ipairs(trust.listPeers()) do
    if p.hostname == to and (p.level or 0) >= trust.LEVEL.TRUSTED then
      if found then
        return nil, "more than one machine you trust is called " .. to
          .. ". Use the start of its address instead (`net peers` shows it)"
      end
      found = p.address
    end
  end
  return found or to
end

--- Send a mail. `opts` = { to=address|hostname|"*", user=, fromUser=, subject=,
--- body=, allowPlaintext= }. Returns (id, sealed) or (nil, reason).
--- Plaintext unicast is refused by the TRANSPORT unless allowPlaintext;
--- "*" bulletins are public by definition, so they auto-allow (the UIs
--- label them PLAINTEXT loudly).
function M.send(opts)
  opts = opts or {}
  local to, why = addressOf(opts.to)
  if not to then return nil, why end
  return net.meshSend({
    svc = "mail",
    to = to, user = opts.user, fromUser = opts.fromUser,
    payload = {
      subject = tostring(opts.subject or ""):sub(1, M.MAX_SUBJECT),
      body    = tostring(opts.body or ""):sub(1, M.MAX_BODY),
    },
    allowPlaintext = opts.allowPlaintext or (opts.to == "*") or nil,
  })
end

--- Count of our sent mails still awaiting acknowledgement.
function M.pending()
  return net.meshPending and net.meshPending() or 0
end

--- Pump mesh retries (throttled kernel-side; safe to call often).
function M.tick()
  if net.meshTick then pcall(net.meshTick) end
end

-- ============================================================
-- Service (rc.d): the boot-time delivery handler
-- ============================================================

local _running = false

-- Mesh delivery -> inbox record. Returning true ACKs the delivery back
-- to the sender; false (it could not be stored) leaves it unACKed, and
-- the sender's machine offers it again until it is taken or an hour is up.
--! One that is in the box already is ACKed too. It comes again when the power
--! went before the network had written down that it was delivered; it used to
--! be refused, and the sender's screen said "awaiting delivery" about a mail
--! that had arrived. (test_mail_box_limits.lua)
local function onMeshMail(msg)
  local p = msg.payload
  local record = {
    id = msg.id, from = msg.from, fromUser = msg.fromUser,
    to = msg.to, user = msg.user,
    subject = (p and p.subject) or "(unreadable)",
    body    = (p and p.body) or "",
    ts = msg.ts, sealed = msg.sealed, readable = msg.readable, how = msg.how,
  }
  --! For a name nobody has here: a box no one could open, while the sender
  --! was told it had arrived. It goes to the machine instead, where an admin
  --! finds it. (test_mail_reply.lua)
  local user = msg.user
  local okU, users = pcall(require, "kernel.users")
  if user and okU and type(users) == "table" and users.getUser and not users.getUser(user) then user = nil end
  local box = mailboxFor(user)
  local added, why = box:add(record)
  if added then
    log.info("mail", "Mail delivered to " .. tostring(user or "_node")
      .. " from " .. tostring(msg.from):sub(1, 8))
  elseif why then
    log.warn("mail", "Mail for " .. tostring(user or "_node") .. " from "
      .. tostring(msg.from):sub(1, 8) .. " could not be kept: " .. why
      .. ". It will be offered again for a while.")
  end
  return added or not why
end
M._onMeshMail = onMeshMail   -- test hook

--- Start receiving: register the "mail" handler on the mesh transport.
function M.start()
  if _running then return true end
  if not (net.meshOn and net.meshAvailable and net.meshAvailable()) then
    return false, "mesh transport not available (no network?)"
  end
  net.meshOn("mail", onMeshMail)
  _running = true
  log.info("mail", "Mail service up (mesh kind 'mail' registered)")
  return true
end

--- Stop receiving: unregister the handler. Queued outbound retries keep
--- flowing (they live in the kernel transport).
function M.stop()
  if not _running then return true end
  if net.meshOff then net.meshOff("mail") end
  _running = false
  log.info("mail", "Mail service stopped")
  return true
end

--- Is the delivery handler registered (i.e. can this box RECEIVE)?
function M.running()
  return _running
end

return M
