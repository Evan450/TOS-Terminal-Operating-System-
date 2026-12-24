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
M.MAX_BOX_BYTES = 200 * 1024   -- and as a file: it is loaded whole, into RAM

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

--- One inbox row: unread marker, index, time sent, sender, subject — fit
--- to `width`. Unread mail is marked "*". Pure.
function M.inboxRow(m, idx, width)
  local rd   = (type(m) == "table" and m.read) and " " or "*"
  local who  = M.senderName(m):sub(1, 12)
  local subj = (type(m) == "table" and m.subject ~= "" and m.subject) or "(no subject)"
  local when = M.formatTs(type(m) == "table" and m.ts or nil)
  local line = string.format(" %s %2d %s %-12s  %s", rd, idx, when, who, subj)
  width = width or 60
  if #line > width then line = line:sub(1, width - 1) .. "~" end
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
-- store = { read(path)->str|nil[,err], write(path,str)->ok[,err],
--           exists(path)->bool, setAside(path)->newpath|nil }

local Mailbox = {}
Mailbox.__index = Mailbox

function M.newMailbox(store, path)
  return setmetatable({ store = store, path = path, _cache = nil }, Mailbox)
end

--! A box that is there and does not load is not an empty box. It used to come
--! back as {}, and the next delivery saved that over everything in it: 58 long
--! mails passed the decoder's 256 KB and took each other with them. Any size
--! is read now (save() keeps it down), and what still will not load is said.
--! (test_mail_box_limits.lua)
--- The messages, or {}, why, damaged when the file is there and will not load.
function Mailbox:load()
  if self._cache then return self._cache end
  local list = {}
  if self.store.exists(self.path) then
    local data, rerr = self.store.read(self.path)
    if not data then
      return {}, "the inbox file cannot be read: " .. tostring(rerr or "no reason given"), false
    end
    if #data > 0 then
      local ok, parsed, derr = pcall(serialize.decode, data, { maxBytes = #data })
      if not ok then parsed, derr = nil, parsed end
      if type(parsed) ~= "table" then
        derr = tostring(derr)
        return {}, "the inbox file is damaged: " .. derr, not derr:find("not enough memory", 1, true)
      end
      list = parsed
    end
  end
  self._cache = list
  return list
end

-- Dropping the oldest until it is small enough to load again. A save that
-- failed forgets the list in memory, so what is shown is what is on the disk.
function Mailbox:save()
  local list = self._cache or {}
  local data = serialize.encode(list)
  while #data > M.MAX_BOX_BYTES and #list > 1 do
    local over = #data - M.MAX_BOX_BYTES
    data = nil
    while over > 0 and #list > 1 do
      over = over - #serialize.encode(table.remove(list, 1))
    end
    data = serialize.encode(list)
  end
  local ok, err = self.store.write(self.path, data)
  if not ok then
    self._cache = nil
    return false, tostring(err or "write refused")
  end
  return true
end

-- Append a received message. De-dups by id (a re-flood of an already
-- delivered message must not pile up duplicate inbox entries). Prunes to
-- MAX_BOX, dropping the oldest. Returns true if it was newly added, false if
-- it was here already, and false and a reason if it could not be kept.
function Mailbox:add(msg)
  local list, lerr, damaged = self:load()
  if lerr then
    -- Damaged: keep the file for whoever can mend it and start a new box, or
    -- no mail would ever arrive again. Any other failure may pass.
    local kept = damaged and self.store.setAside and self.store.setAside(self.path)
    if not kept then return false, lerr end
    log.warn("mail", lerr .. "; kept it as " .. tostring(kept) .. " and started a new inbox")
    self._cache = list
  end
  for _, m in ipairs(list) do if m.id == msg.id then return false end end
  msg.read = false
  list[#list + 1] = msg
  while #list > M.MAX_BOX do table.remove(list, 1) end
  return self:save()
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
  m.read = true
  return self:save()
end

function Mailbox:delete(i)
  local list = self:load()
  if not list[i] then return false end
  table.remove(list, i)
  return self:save()
end

-- ============================================================
-- Storage binding (/var/mail/<user>/inbox.dat, raw kernel fs)
-- ============================================================
-- The DELIVERY path writes via raw fs (kernel context — securefs's
-- /var/mail owner-or-ADMIN ACL protects interactive reads; see
-- test_mail_privacy in the base image). The username is sanitised so it
-- can't escape /var/mail.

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
    read   = function(p) return fs.readFile(p) end,
    --! Through a temporary file, so a disk with no room leaves the box as it
    --! was: opening inbox.dat to write empties it first. A box that is no
    --! bigger than the one it replaces always fits in place, and that is how
    --! mail can still be deleted on a disk with no room for a second copy.
    write  = function(p, d)
      if not fs.exists(dir) then pcall(fs.makeDirectory, dir) end
      local ok, err = fs.writeFileAtomic(p, d)
      if not ok and fs.exists(p) and #d <= (tonumber(fs.size(p)) or 0) then
        ok, err = fs.writeFile(p, d)
      end
      return ok, err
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
  if not r or (r.box == self.machine and not self.all) then return false end
  return r.box:delete(r.i)
end

--- The Mailbox object for `user` (list/markRead/delete/unread), or
--- (nil, reason), also when its file will not load. Owner or ADMIN+ only — enforced against the calling
--- process's principal, so a sandboxed program that require()s this lib
--- can't read someone else's inbox by claiming a name. Opening your OWN
--- inbox also shows the machine's mail you may see (Merged, above); an
--- admin opening someone else's by name sees exactly that box.
function M.inboxBox(user)
  user = (type(user) == "string" and user ~= "") and user or "_node"
  local caller, tier, isKernel = callerPrincipal()
  if not (isKernel or tier >= 2 or (caller ~= nil and caller == user)) then
    return nil, "access denied: inbox '" .. tostring(user)
      .. "' is owner-or-admin only (you are " .. tostring(caller or "nobody") .. ")"
  end
  local own = mailboxFor(user)
  local _, lerr = own:load()
  if lerr then return nil, lerr end
  if user == "_node" or caller ~= user then return own end
  local merged = setmetatable({ own = own, machine = mailboxFor("_node"),
    all = isKernel or tier >= 2 }, Merged)
  local hasMachineMail = #merged:rows() > #own:list()
  return hasMachineMail and merged or own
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

--- Send a mail. `opts` = { to=address|"*", user=, fromUser=, subject=,
--- body=, allowPlaintext= }. Returns (id, sealed) or (nil, reason).
--- Plaintext unicast is refused by the TRANSPORT unless allowPlaintext;
--- "*" bulletins are public by definition, so they auto-allow (the UIs
--- label them PLAINTEXT loudly).
function M.send(opts)
  opts = opts or {}
  return net.meshSend({
    svc = "mail",
    to = opts.to, user = opts.user, fromUser = opts.fromUser,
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
-- to the sender; false (storage refused / duplicate) leaves it unACKed, and
-- the sender's machine offers it again until it is taken or an hour is up.
local function onMeshMail(msg)
  local p = msg.payload
  local record = {
    id = msg.id, from = msg.from, fromUser = msg.fromUser,
    to = msg.to, user = msg.user,
    subject = (p and p.subject) or "(unreadable)",
    body    = (p and p.body) or "",
    ts = msg.ts, sealed = msg.sealed, readable = msg.readable, how = msg.how,
  }
  local box = mailboxFor(msg.user)
  local added, why = box:add(record)
  if added then
    log.info("mail", "Mail delivered to " .. tostring(msg.user or "_node")
      .. " from " .. tostring(msg.from):sub(1, 8))
  elseif why then
    log.warn("mail", "Mail for " .. tostring(msg.user or "_node") .. " from "
      .. tostring(msg.from):sub(1, 8) .. " could not be kept: " .. why
      .. ". It will be offered again for a while.")
  end
  return added and true or false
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
