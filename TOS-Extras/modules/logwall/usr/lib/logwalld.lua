-- SPDX-License-Identifier: GPL-3.0-or-later
-- Copyright (C) 2026 Discover! Interactive
-- ╔══════════════════════════════════════════════════════════════╗
-- ║  logwalld — the feed behind a log wall                        ║
-- ╚══════════════════════════════════════════════════════════════╝
-- One service, two jobs, either or both on a machine:
--
--   THE WALL   keeps the last lines of a feed, and hands them to the
--              `logwall` program over ipc. The feed is this machine's own
--              log (kernel.log's tap) and what other machines send.
--   A SENDER   forwards its own log lines to the walls named in
--              `forward_to`.
--
-- WHOSE LINES ARE SHOWN. A display that renders whatever a peer sends is an
-- injection surface, so a line from another machine is shown only when it
-- came sealed with the secret this machine shares with that peer (which is
-- what proves who sent it: over the mesh, the envelope's sender is only a
-- claim), the peer is TRUSTED now, and `accept` lets it in. It is reduced to
-- one line of printable text, it is limited in number, and it is labelled
-- with the name and address THIS machine knows the peer by, never with
-- anything the line says about itself.
--
-- WHAT IS NOT SHOWN. A wall is read by whoever walks past. Log sources that
-- only an admin may read (auth, users, trust, ...) stay off it, here and on
-- the wire, unless `admin_sources` is set.
--
-- NO ECHO. A line received is never logged, so it is never forwarded: two
-- walls that feed each other cannot build a loop. And what the network layer
-- itself logs is never sent over the network.

local computer = require("computer")

local M = {}

M.SVC      = "logwall"
M.CFG_PATH = "/etc/logwall.cfg"
local LOG_TAG = "logwall"

M.KEEP        = 200    -- lines held for the wall
M.MAX_TEXT    = 240    -- bytes of one line
M.BATCH       = 10     -- lines in one mesh message
M.SEND_EVERY  = 5      -- seconds between messages to the walls
M.HOLD        = 40     -- lines a sender holds while it cannot send
M.PER_MINUTE  = 60     -- lines a minute shown from one peer
M.MESH_ROOM   = 8      -- our undelivered mesh messages, past which we wait
M.MAX_WALLS   = 4      -- machines one sender feeds

-- Never sent: each send can make these speak, and that would feed itself.
local NEVER_SENT = { logwall = true, mesh = true, net = true, notifyd = true }

local LEVEL_OF = { info = 1, warn = 2, error = 3, fatal = 4 }

M.DEFAULTS = {
  min           = "warn",      -- this machine's log lines at this level and up
  notices       = true,        -- and every message box a program here raises
  skip          = {},          -- log sources to leave out
  admin_sources = false,       -- show what only an admin may read in the log
  accept        = "trusted",   -- "trusted" | "none" | { "<address>", ... }
  forward_to    = {},          -- addresses of the walls this machine feeds
}

local deps = {}
local cfg
local running = false
local tapId, timerId
local feed, feedSeq = {}, 0
local out, outLost = {}, 0
local rate = {}                -- peer -> { minute started, shown, dropped }
local lastErr

-- `short` allows the first part of an address, 8 characters or more.
local function isAddress(a, short)
  return type(a) == "string" and #a <= 36 and #a >= (short and 8 or 36)
    and a:match("^[%x%-]+$") ~= nil
end

-- ============================================================
-- Text
-- ============================================================

local function cut(s, max)
  if #s <= max then return s end
  local n = max - 3
  while n > 0 and (s:byte(n + 1) or 0) & 0xC0 == 0x80 do n = n - 1 end   -- not mid-character
  return s:sub(1, n) .. "..."
end

--- One line of printable text, whatever it was given.
function M.clean(s, max)
  s = tostring(s)
  s = cut(s, 4 * M.MAX_TEXT)      -- before the work, whatever the length
  s = s:gsub("%c", " ")
  if not utf8.len(s) then s = s:gsub("[\128-\255]", "?") end
  --! A right-to-left override or a zero-width mark is printable to %c and
  --! rewrites how the rest of the row reads.
  s = s:gsub("\226\128[\139-\143\168-\174]", ""):gsub("\226\129[\160-\175]", "")
       :gsub("\239\187\191", "")
  return cut((s:gsub("%s+", " "):gsub("^ ", ""):gsub(" $", "")), max or M.MAX_TEXT)
end

-- ============================================================
-- The feed
-- ============================================================

local function clock()
  local ok, t = pcall(os.date, "%H:%M")
  return ok and type(t) == "string" and t or "--:--"
end

--- Append one line. `from` is nil for this machine's own.
function M.add(level, source, text, from)
  feedSeq = feedSeq + 1
  feed[#feed + 1] = { seq = feedSeq, at = clock(), level = level,
    source = M.clean(source, 24), text = M.clean(text), from = from }
  if #feed > M.KEEP then table.remove(feed, 1) end
  return feedSeq
end

--- Lines after `seq`, at most `max`, newest kept. `first` is the oldest one
--- still held, so a reader that fell behind can say it missed some.
function M.since(seq, max)
  seq, max = tonumber(seq) or 0, math.min(math.tointeger(tonumber(max) or 0) or 60, 60)
  if max < 1 then max = 60 end
  local lines = {}
  for i = #feed, 1, -1 do
    if feed[i].seq <= seq or #lines >= max then break end
    table.insert(lines, 1, feed[i])
  end
  return { lines = lines, seq = feedSeq, first = feed[1] and feed[1].seq or feedSeq + 1 }
end

-- ============================================================
-- This machine's own lines
-- ============================================================

local function wanted(e)
  if cfg.skipSet[e.source] then return false end
  if not cfg.admin_sources and deps.log.adminOnly(e.source) then return false end
  if cfg.notices and e.source == "notify" then return true end
  return e.level >= cfg.minLevel
end

local function onEntry(e)
  if not wanted(e) then return end
  M.add(e.level, e.source, e.msg)
  if #cfg.forward_to == 0 or NEVER_SENT[e.source] then return end
  out[#out + 1] = { l = e.level, s = M.clean(e.source, 24), t = M.clean(e.msg) }
  if #out > M.HOLD then table.remove(out, 1); outLost = outLost + 1 end
end

-- A wall as the operator wrote it: a full address, or the first 8 characters
-- or more of one, which is what `net peers` prints. Looked up when it is
-- used, since a peer can be trusted after the service starts.
local function wallAddress(a)
  if #a == 36 then return a end
  local trust = deps.net.getTrust and deps.net.getTrust()
  local found
  for _, p in ipairs(trust and trust.listPeers() or {}) do
    if p.address:sub(1, #a) == a and p.level >= trust.LEVEL.TRUSTED then
      if found then return nil, "more than one trusted peer starts with that" end
      found = p.address
    end
  end
  return found, "no trusted peer starts with that"
end

--- Send what is waiting to every wall. One message a call, so a storm costs
--- the mesh one message every SEND_EVERY seconds and no more.
function M.flush()
  if #out == 0 or #cfg.forward_to == 0 then return 0 end
  local net = deps.net
  --! Undelivered messages are kept and retried for an hour, and there is room
  --! for 16 of ours: a wall that is switched off must not take the room that
  --! mail and chat need.
  if net.meshPending() >= M.MESH_ROOM then
    lastErr = "waiting: earlier messages are still undelivered"
    return 0
  end
  local n = math.min(#out, M.BATCH)
  local lines = {}
  for i = 1, n do lines[i] = out[i] end
  local sent = 0
  for _, addr in ipairs(cfg.forward_to) do
    local to, why = wallAddress(addr)
    local id
    if to then
      id, why = net.meshSend({ svc = M.SVC, to = to,
        payload = { v = 1, lines = lines, lost = outLost > 0 and outLost or nil } })
    end
    if id then sent = sent + 1 else lastErr = addr:sub(1, 8) .. ": " .. tostring(why) end
  end
  if sent == 0 then return 0 end
  if sent == #cfg.forward_to then lastErr = nil end
  outLost = 0
  for _ = 1, n do table.remove(out, 1) end
  return n
end

-- ============================================================
-- Other machines' lines
-- ============================================================

local function accepts(addr)
  if cfg.accept == "none" then return false end
  local trust = deps.net.getTrust and deps.net.getTrust()
  if not (trust and trust.LEVEL and trust.getLevel(addr) >= trust.LEVEL.TRUSTED) then return false end
  if type(cfg.accept) ~= "table" then return true end
  for _, a in ipairs(cfg.accept) do if addr:sub(1, #a) == a then return true end end
  return false
end

local function label(addr)
  local trust = deps.net.getTrust and deps.net.getTrust()
  local peer = trust and trust.getPeer and trust.getPeer(addr)
  local host = peer and peer.hostname and M.clean(peer.hostname, 12) or ""
  -- Every fresh machine is called "tos", so the address is always shown.
  if host == "" or host == "tos" then return addr:sub(1, 8) end
  return host .. "~" .. addr:sub(1, 4)
end

--- One mesh message. True means "delivered", which ends the sender's
--- retries: said also of lines the rate limit dropped, since the same lines
--- again would not be shown either.
function M.onMesh(msg)
  if type(msg) ~= "table" or not isAddress(msg.from) then return false end
  if not msg.sealed or type(msg.payload) ~= "table" then return false end
  if not accepts(msg.from) then return false end
  local lines = msg.payload.lines
  if type(lines) ~= "table" then return false end

  local now, who = computer.uptime(), label(msg.from)
  local r = rate[msg.from]
  if not r or now - r.since >= 60 then
    if r and r.dropped > 0 then
      M.add(LEVEL_OF.warn, "logwall", r.dropped .. " lines not shown: more than "
        .. M.PER_MINUTE .. " in a minute", who)
    end
    r = { since = now, shown = 0, dropped = 0 }
    rate[msg.from] = r
  end
  local lost = math.tointeger(tonumber(msg.payload.lost))
  if lost and lost > 0 and r.shown < M.PER_MINUTE then
    r.shown = r.shown + 1
    M.add(LEVEL_OF.warn, "logwall", math.min(lost, 999999) .. " earlier lines were never sent", who)
  end
  for i = 1, M.BATCH do
    local l = lines[i]
    if type(l) ~= "table" then break end
    if r.shown >= M.PER_MINUTE then
      r.dropped = r.dropped + 1
    elseif type(l.t) == "string" then
      local lv = math.tointeger(tonumber(l.l)) or LEVEL_OF.info
      r.shown = r.shown + 1
      M.add(math.max(LEVEL_OF.info, math.min(LEVEL_OF.fatal, lv)), tostring(l.s or "?"), l.t, who)
    end
  end
  return true
end

-- ============================================================
-- Asking (the `logwall` program, over ipc)
-- ============================================================

function M.status()
  local peers = 0
  for _ in pairs(rate) do peers = peers + 1 end
  return { running = running, lines = #feed, seq = feedSeq, peers = peers,
    min = cfg and cfg.min, accept = cfg and (type(cfg.accept) == "table"
      and (#cfg.accept .. " named machines") or cfg.accept),
    walls = cfg and #cfg.forward_to or 0, waiting = #out, problem = lastErr }
end

--! Any account may look, a guest's included, though the log itself is closed
--! to guests: a wall is for whoever is standing there, and starting this
--! service is the operator's decision to have one. What must not be read by
--! them was left out when the line came in (`wanted`).
local function endpoint(caller, fn, a, b)
  if type(caller.user) ~= "string" then return nil, "log in first" end
  if fn == "since" then return M.since(a, b) end
  if fn == "status" then return M.status() end
  return nil, "no such request"
end

-- ============================================================
-- Config and lifecycle
-- ============================================================

local function addressList(v)
  local list, set = {}, {}
  for _, a in ipairs(type(v) == "table" and v or {}) do
    if isAddress(a, true) and not set[a] then
      list[#list + 1] = a; set[a] = true
    end
  end
  return list
end

--- A file that cannot be used shows this machine's warnings and nothing from
--- anyone else, and says so.
function M.loadConfig(path)
  local c = {}
  for k, v in pairs(M.DEFAULTS) do c[k] = v end
  path = path or M.CFG_PATH
  local fs = deps.fs
  if fs and fs.exists and fs.exists(path) then
    local ok, parsed = pcall(deps.serialize.decode, fs.readFile(path) or "", { maxBytes = 8192 })
    if ok and type(parsed) == "table" then
      for k in pairs(M.DEFAULTS) do if parsed[k] ~= nil then c[k] = parsed[k] end end
    else
      deps.log.error(LOG_TAG, path .. " does not load: showing this machine's warnings only")
      c.accept, c.forward_to = "none", {}
    end
  end
  c.min = LEVEL_OF[c.min] and c.min or "warn"
  c.minLevel = LEVEL_OF[c.min]
  c.skipSet = {}
  for _, s in ipairs(type(c.skip) == "table" and c.skip or {}) do c.skipSet[tostring(s)] = true end
  c.notices, c.admin_sources = c.notices == true, c.admin_sources == true
  local given = type(c.forward_to) == "table" and #c.forward_to or 0
  c.forward_to = addressList(c.forward_to)
  if #c.forward_to < given then
    deps.log.warn(LOG_TAG, "forward_to: " .. (given - #c.forward_to) .. " entr"
      .. (given - #c.forward_to == 1 and "y is" or "ies are") .. " not an address (8 characters of it at least) and left out")
  end
  if #c.forward_to > M.MAX_WALLS then
    deps.log.warn(LOG_TAG, "forward_to: only the first " .. M.MAX_WALLS .. " walls are fed")
    for i = #c.forward_to, M.MAX_WALLS + 1, -1 do c.forward_to[i] = nil end
  end
  if type(c.accept) == "table" then c.accept = addressList(c.accept)
  elseif c.accept ~= "trusted" then c.accept = "none" end
  cfg = c
  return c
end

local function soft(name)
  local ok, m = pcall(require, name)
  return ok and m or nil
end

function M.start(opts)
  if running then return true end
  opts = opts or {}
  deps = {
    log = opts.log or soft("kernel.log"), fs = opts.fs or soft("kernel.fs"),
    serialize = opts.serialize or soft("kernel.serialize"),
    net = opts.net or soft("kernel.net"), event = opts.event or soft("kernel.event"),
    ipc = opts.ipc or soft("kernel.ipc"),
  }
  if not (deps.log and deps.log.tap and deps.log.adminOnly) then
    return false, "this TOS has no log.tap; update TOS first"
  end
  if not (deps.ipc and deps.ipc.register) then return false, "this TOS has no ipc; update TOS first" end
  feed, out, outLost, rate, lastErr = {}, {}, 0, {}, nil
  M.loadConfig(opts.config_path)

  local okE, whyE = deps.ipc.register(M.SVC, endpoint, "logwalld")
  if not okE then return false, whyE end
  local mesh = deps.net and deps.net.meshAvailable and deps.net.meshAvailable()
  if mesh and cfg.accept ~= "none" then deps.net.meshOn(M.SVC, M.onMesh) end
  if #cfg.forward_to > 0 then
    if mesh then
      timerId = deps.event.interval(M.SEND_EVERY, function() pcall(M.flush) end, "logwalld")
    else
      deps.log.warn(LOG_TAG, "forward_to is set and there is no network: nothing is sent")
      cfg.forward_to = {}
    end
  end
  tapId = deps.log.tap(onEntry)
  running = true
  M.add(LEVEL_OF.info, "logwall", "listening: this machine's log at " .. cfg.min .. " and up"
    .. ((mesh and cfg.accept ~= "none") and ", and other machines' lines" or ""))
  deps.log.info(LOG_TAG, "started")
  return true
end

function M.stop()
  if not running then return true end
  deps.log.untap(tapId)
  if timerId then pcall(deps.event.cancelTimer, timerId) end
  if deps.net and deps.net.meshOff then pcall(deps.net.meshOff, M.SVC) end
  deps.ipc.unregister(M.SVC, "logwalld")
  tapId, timerId, running = nil, nil, false
  return true
end

function M.running() return running end

return M
