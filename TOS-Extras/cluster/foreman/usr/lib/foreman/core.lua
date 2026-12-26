-- SPDX-License-Identifier: GPL-3.0-or-later
-- Copyright (C) 2026 Discover! Interactive
-- ╔══════════════════════════════════════════════════════════════╗
-- ║  foreman.core — the Foreman on the cluster Master            ║
-- ║  TOS service; started by /etc/rc.d/foreman.lua               ║
-- ╚══════════════════════════════════════════════════════════════╝
-- One door: core.endpoint, which the `foreman` command calls over
-- kernel.ipc. It knows the TOS account that asks (the kernel says, not the
-- program), finds the shift of the seat it asks from, and checks three
-- things for every call: the account's tier, the person's role, and that
-- the log can be written. Every call that changes something, and every
-- refusal, is a line in the log.
--
-- A shift belongs to a login: the token of the TOS session the command runs
-- under. So it ends with that session, and nobody at another seat has it.
--
-- The Master has a few hundred KB to spare. What is not needed all the time
-- (orders, reports, the learning, reading a card) is loaded for one call by
-- `use` and let go after it.

local core = {}

core.VERSION = "1.0.0"

local ADMIN, ROOT = 2, 3
local TIER_NAME = { [0] = "GUEST", [1] = "USER", [2] = "ADMIN", [3] = "ROOT" }
local TAG = "foreman"
local CFG_PATH = "/etc/foreman.cfg"
local DIR = "/var/foreman"

local DEFAULTS = {
  needs        = "either",   -- what a person shows: code, tape, either, both
  tier         = ADMIN,      -- the TOS tier an account needs to use it at all
  idle_minutes = 15,         -- a shift nobody uses ends after this long
  log_kb       = 128,        -- the log's bound; the oldest goes first
  history      = 400,        -- finished runs kept to learn from
  results      = 20,         -- ended jobs whose results stay on the Master
}

-- What may be called. `role`: the least a person's role must be. `root`:
-- true, root may without a shift; "only", nobody else may. `open`: no shift
-- needed. `changes`: refused when the log cannot be written. `mod`: the part
-- that does it, loaded for the call.
local ACTS = {
  status   = { open = true },
  signOn   = { open = true, changes = true },
  signOff  = { open = true },
  people   = { role = "manage", root = true },
  enroll   = { root = "only", changes = true },
  remove   = { root = "only", changes = true },
  code     = { role = "watch", changes = true },
  log      = { role = "watch", root = true },
  logCheck = { role = "manage", root = true },
  -- foreman.orders
  orders      = { mod = "orders", role = "watch", root = true },
  jobs        = { mod = "orders", role = "watch", root = true },
  job         = { mod = "orders", role = "watch", root = true },
  schedules   = { mod = "orders", role = "watch", root = true },
  start       = { mod = "orders", role = "work", changes = true },
  stop        = { mod = "orders", role = "work", changes = true },
  schedule    = { mod = "orders", role = "work", changes = true },
  unschedule  = { mod = "orders", role = "work", changes = true },
  orderAdd    = { mod = "orders", root = "only", changes = true },
  orderRemove = { mod = "orders", root = "only", changes = true },
  -- foreman.ask; what the model may have done is asked there, verb by verb
  ask         = { mod = "ask", role = "watch", changes = true },
  confirm     = { mod = "ask", role = "watch", changes = true },
  deny        = { mod = "ask", role = "watch" },
  report      = { mod = "report", role = "watch", root = true },
  model       = { mod = "model", role = "watch", root = true },
  train       = { mod = "train", role = "manage", root = true, changes = true },
}

local d = {}                   -- what it works with; the tests hand in theirs
local cfg = {}
local running = false
local timers = {}
local shifts = {}              -- [session token] = shift
local refused = {}             -- [token .. call] = { at, n }
local J, P                     -- the log and the roster
local journal, people
local ctx = {}                 -- what a part loaded for one call gets
local do_ = {}                 -- the calls this file does itself

local function use(name)
  local full = "foreman." .. name
  local m = require(full)
  package.loaded[full] = nil
  return m
end

-- ============================================================
-- The log
-- ============================================================

--- Write what `who` did. `who`: a shift, or { kind, account, seat }.
local function note(who, verb, answer, what)
  return J.append({ kind = who.kind, who = who.name, account = who.account, shown = who.shown,
    seat = who.seat, verb = verb, answer = answer, what = what })
end
local SYSTEM = { kind = "system" }

local function real() return (d.clock()) end

-- ============================================================
-- Shifts
-- ============================================================

local function minutes(s) return math.floor(s / 60 + 0.5) end

local function endShift(token, why)
  local s = shifts[token]
  if not s then return end
  shifts[token] = nil
  local n = note(s, "sign-off", "done", ("%s, after %d min"):format(why, minutes(d.uptime() - s.since)))
  local p = P.find(s.key)
  if p then p.mark, p.seen = n or J.last(), real(); P.save() end
end

--- The shift of this login, if it still stands.
local function shiftOf(token)
  local s = token and shifts[token]
  if not s then return nil end
  local p = P.find(s.key)
  if not p then endShift(token, "taken off the roster"); return nil end
  if d.uptime() - s.last > cfg.idle_minutes * 60 then endShift(token, "not used"); return nil end
  s.role = p.role
  return s
end

--- Tries made while their wait was running: one line for all of them.
local function noteUnlooked(all)
  local n = P.unlooked(all)
  if n > 0 then note(SYSTEM, "sign-on", "refused", n .. (n == 1 and " more try" or " more tries") .. ", during the wait") end
end

local function sweep()
  noteUnlooked()
  local gone = {}
  for token in pairs(shifts) do
    if not d.alive(token) then gone[#gone + 1] = token else shiftOf(token) end
  end
  for _, token in ipairs(gone) do endShift(token, "the TOS session ended") end
end

local function shiftView(s, token)
  return { name = s.name, role = s.role, account = s.account, shown = s.shown, seat = s.seat,
    since = d.uptime() - s.since, idle_left = cfg.idle_minutes * 60 - (d.uptime() - s.last),
    here = token ~= nil and shifts[token] == s }
end

-- ============================================================
-- The calls this file does itself
-- ============================================================

function do_.status(who, token)
  local s = shifts[token or ""]
  local up = false
  if d.api then up = pcall(d.api.status) end
  local out = { version = core.VERSION, needs = people.needsText(people.needs(cfg.needs)),
    people = P.count(), cluster_up = up, idle_minutes = cfg.idle_minutes, shifts = {},
    shift = s and shiftView(s, token), entries = J.last() }
  if who.tier >= ROOT or (s and people.ROLES[s.role] >= people.ROLES.manage) then
    for _, v in pairs(shifts) do out.shifts[#out.shifts + 1] = shiftView(v, token) end
    table.sort(out.shifts, function(a, b) return a.since > b.since end)
  end
  return out
end

--- Every card in the machine's drives, checked with the key
--- tape-authenticator keeps here.
local function cards()
  if not d.component then return {} end
  if not d.component.list("tape_drive")() then return {} end
  return use("card").all({ component = d.component, crypto = d.crypto,
    secret = d.fs.readFile("/var/pkg/secrets/tape-authenticator") })
end

local REFUSAL = "Not signed on: that name, code and card do not go together."

--- One attempt to begin a shift. The answer to a wrong one is the same
--- whatever was wrong with it; the log has more.
function do_.signOn(who, token, name, code)
  if not token then return nil, "This has to be done at a seat somebody is logged in at." end
  if name ~= nil and type(name) ~= "string" then name = nil end
  if type(code) ~= "string" then code = "" end
  local card
  for _, c in ipairs(cards()) do
    if not card or (c.valid and not card.valid) then card = c end
  end
  local p, how = P.try({ name = name, account = who.account, seat = who.seat, code = code:sub(1, 200), card = card })
  if not p then
    -- The name as typed stays out of the log when nobody has it: people type
    -- their code into the wrong field.
    if not how.unasked then
      note({ kind = "person", name = how.known, account = who.account, seat = who.seat }, "sign-on", "refused",
        (how.known and "" or "no such name; ") .. "tried with " .. how.tried)
    end
    if how.wait and how.wait > 0 then
      return nil, (how.unasked and "Too many wrong tries. " or REFUSAL .. " ") .. "Try again in " .. how.wait .. " s."
    end
    return nil, how.tried == "nothing" and "Not signed on: no code was typed and no card is in the drive." or REFUSAL
  end
  if shifts[token] then endShift(token, "another sign-on at this seat") end
  local now = d.uptime()
  local s = { kind = "person", key = p.name:lower(), name = p.name, role = p.role, account = who.account,
    shown = how, seat = who.seat, since = now, last = now, mark = p.mark or 0, seen = p.seen }
  shifts[token] = s
  p.mark, p.seen = note(s, "sign-on", "done", "role " .. p.role) or J.last(), real()
  P.save()
  return shiftView(s, token)
end

function do_.signOff(who, token)
  if not shifts[token or ""] then return nil, "Nobody is signed on at this seat." end
  local name = shifts[token].name
  endShift(token, "signed off")
  return { name = name }
end

function do_.people() return P.list() end

--- `o`: { name, role, needs, code, card = true to bind the one in the drive
--- or "off" to take theirs off }
function do_.enroll(who, token, o)
  if type(o) ~= "table" then return nil, "nothing to enroll" end
  local id, label
  local off = o.card == "off"
  local was = P.find(tostring(o.name))
  local had = was and was.card
  if off and not had then return nil, tostring(o.name) .. " has no card" end
  if off then id = false end
  if o.card and not off then
    for _, c in ipairs(cards()) do if c.valid then id, label = c.id, c.label; break end end
    if not id then
      return nil, "No card made on this machine is in a drive. Make one with tape-auth init, then enroll again."
    end
  end
  local p, new = P.enroll({ name = o.name, role = o.role, needs = o.needs, code = o.code,
    card = id, by = who.name or who.account })
  if not p then
    note(who, "enroll", "refused", new)
    return nil, new
  end
  local what = { p.name, "role " .. p.role }
  if o.needs then what[#what + 1] = "needs " .. p.needs end
  if o.code then what[#what + 1] = "new code" end
  if id then what[#what + 1] = "card '" .. label .. "'" end
  if off then what[#what + 1] = "card taken off" end
  note(who, new and "enroll" or "change", "done", table.concat(what, ", "))
  -- What a shift was begun with does not count any more.
  local why = o.code and was and was.hash and "root changed their code"
    or had and p.card ~= had and "root changed their card"
  for t, s in pairs(shifts) do
    if why and s.key == p.name:lower() and t ~= token then endShift(t, why) end
  end
  return { name = p.name, role = p.role, new = new, label = label, off = off, out = P.lacks(p) ~= nil,
    needs = people.needsText(people.needs(cfg.needs, p.needs)) }
end

function do_.remove(who, _, name)
  local p, why = P.remove(tostring(name))
  if not p then return nil, why end
  note(who, "remove", "done", p.name)
  for token, s in pairs(shifts) do
    if s.key == p.name:lower() then shiftOf(token) end
  end
  use("orders").dropFor(ctx, p.name:lower(), p.name)
  return { name = p.name }
end

function do_.code(who, _, old, code)
  local card
  if not P.find(who.key).hash then
    for _, c in ipairs(cards()) do if c.valid then card = card or c end end
  end
  local p, why, unasked = P.setCode(who.key, code, { old = old, seat = who.seat, card = card })
  if not unasked then note(who, "code", p and "done" or "refused", p and "changed their own code" or why) end
  if not p then return nil, why end
  return { name = p.name }
end

--- `q`: { n, who, ago = seconds, before }. Somebody below `manage` sees
--- their own lines.
function do_.log(who, _, q)
  q = type(q) == "table" and q or {}
  local own = not (who.tier >= ROOT or people.ROLES[who.role] >= people.ROLES.manage) and who.key or nil
  local r, g = d.clock()
  local ago = tonumber(q.ago)
  local list = J.read({ n = q.n, before = tonumber(q.before),
    who = own or (type(q.who) == "string" and q.who:lower()) or nil, accounts = not own,
    since = ago and r and r - ago, since_game = ago and (g or 0) - ago * 72 })
  return { list = list, own = own ~= nil, tz = d.tz(), last = J.last() }
end

function do_.logCheck(who)
  local res = J.check()
  note(who, "log check", res.ok and "done" or "failed",
    res.ok and (res.entries .. " entries, unbroken") or table.concat(res.problems, "; "))
  return res
end

-- ============================================================
-- The door
-- ============================================================

local function refuse(who, fn, why)
  -- One line a minute for the same refusal at the same seat, with how many:
  -- otherwise asking over and over would push older entries out of the log.
  local key = tostring(who.token) .. fn
  local r = refused[key]
  local now = d.uptime()
  if r and now - r.at < 60 then r.n = r.n + 1; return false, why end
  for k, v in pairs(refused) do if now - v.at >= 600 then refused[k] = nil end end
  note(who, fn, "refused", why .. (r and r.n > 0 and (" (" .. r.n .. " more before)") or ""))
  refused[key] = { at = now, n = 0 }
  return false, why
end

--- true and what the call answered (which is nil and why when it could not
--- be done), or false and why it was not made.
function core.endpoint(caller, fn, ...)
  local act = ACTS[fn]
  if not act then return false, "unknown call: " .. tostring(fn) end
  local tier = tonumber(caller and caller.tier) or 0
  if tier < cfg.tier then
    return false, ("permission denied (need %s, have %s)"):format(
      TIER_NAME[cfg.tier] or cfg.tier, TIER_NAME[tier] or tier)
  end
  local token, seat = d.seat()
  local who = shiftOf(token)
  if who then who.tier, who.account, who.token = tier, caller.user, token
  else who = { kind = "account", account = caller.user, seat = seat, tier = tier, token = token } end
  local isRoot = tier >= ROOT and act.root ~= nil
  if act.root == "only" and not isRoot then
    return refuse(who, fn, "Only root may do that.")
  end
  if not act.open and not isRoot then
    if not who.key then return refuse(who, fn, "Sign on first: foreman sign-on") end
    if people.ROLES[who.role] < people.ROLES[act.role] then
      return refuse(who, fn, ("That needs the role %s; yours is %s."):format(act.role, who.role))
    end
  end
  if act.changes then
    local ok, why = J.ready()
    if not ok then return false, "Not done: the log cannot be written (" .. tostring(why) .. ")." end
  end
  if who.key and fn ~= "status" then who.last = d.uptime() end
  --! Loading a part and reading its files needs room that a collection may
  --! have to make first; clusterd's saves fail on the garbage too.
  if act.mod and d.free() < 160 * 1024 then d.reclaim() end
  local f = act.mod and use(act.mod)[fn] or do_[fn]
  if act.mod then return true, f(ctx, who, ...) end
  return true, f(who, token, ...)
end

-- ============================================================
-- Lifecycle
-- ============================================================

function core.loadConfig(path)
  local c = {}
  for k, v in pairs(DEFAULTS) do c[k] = v end
  local src = d.fs.readFile(path or CFG_PATH)
  local t = type(src) == "string" and d.serialize.decode(src) or nil
  if type(t) == "table" then
    for k, v in pairs(t) do if DEFAULTS[k] ~= nil and type(v) == type(DEFAULTS[k]) then c[k] = v end end
  elseif src then
    d.log.warn(TAG, (path or CFG_PATH) .. " did not read; using the defaults")
  end
  if not people.NEEDS[c.needs] then
    d.log.warn(TAG, "needs must be code, tape, either or both; asking for both until it is")
    c.needs = "both"
  end
  c.tier = math.max(ADMIN, math.min(c.tier, ROOT))
  c.idle_minutes = math.max(1, math.min(c.idle_minutes, 600))
  c.results = math.floor(math.max(1, math.min(c.results, 100)))
  c.history = math.floor(math.max(40, math.min(c.history, 1000)))
  return c
end

local function defaultSeat(proc)
  return function()
    local p = proc and proc.current and proc.current()
    if not p or not p.token then return nil, "no seat" end
    return p.token, "screen " .. tostring(p.display or 1)
  end
end

--- @param o  for the tests: any of the things below in place of the real ones
function core.start(o)
  if running then return true end
  o = o or {}
  local function mod(key, name)
    if o[key] ~= nil then return o[key] end
    local ok, m = pcall(require, name)
    return ok and m or nil
  end
  d = {
    fs = mod("fs", "kernel.fs"), serialize = mod("serialize", "kernel.serialize"),
    crypto = mod("crypto", "kernel.crypto"), log = mod("log", "kernel.log"),
    event = mod("event", "kernel.event"), ipc = mod("ipc", "kernel.ipc"),
    proc = mod("proc", "kernel.process"), users = mod("users", "kernel.users"),
    component = mod("component", "component"), api = mod("api", "cluster.api"),
  }
  local computer = o.computer or require("computer")
  d.uptime, d.free = computer.uptime, computer.freeMemory or function() return math.huge end
  d.reclaim = function()
    local okH, hal = pcall(require, "kernel.hal")
    return okH and type(hal) == "table" and hal.reclaim ~= nil and hal.reclaim()
  end
  if not d.api then return false, "cluster-master is not installed (no cluster.api)" end
  if not (d.ipc and d.users and d.proc) then return false, "this TOS is too old; update it" end
  d.seat = o.seat or defaultSeat(d.proc)
  d.pause = o.pause or function(s) return d.proc.pause ~= nil and d.proc.pause(s) end
  d.spawn = o.spawn or function(name, fn)
    -- Nobody's child and nobody's session: it outlives the login that
    -- happened to be there when it was started.
    return d.proc.spawn(name, fn, { inherit = false, source = "service", priority = 8,
      signalInterest = { "foreman" }, principal = d.users.kernelSession and d.users.kernelSession() })
  end
  d.store = o.store or function()
    local okS, m = pcall(require, "cluster.store_client")
    return okS and type(m) == "table" and m or nil
  end
  d.ai = o.ai or function() return package.loaded["ai.exec"] end
  d.alive = o.alive or function(token) return d.users.getSession(token) ~= nil end
  d.tz = o.tz or function()
    local c = _G._TOS and _G._TOS.config
    return tonumber(c and c.get and c.get("timezone")) or 0
  end
  local realAt, realWas = nil, nil
  local hostTime, time = o.hostTime or d.fs.hostTime, o.time or os.time
  d.clock = function()
    -- The real time costs a write to the RAM disk; the machine's own clock
    -- carries it for half a minute.
    local up = d.uptime()
    if not realAt or up - realAt > 30 then realAt, realWas = up, hostTime and hostTime() end
    --! OpenComputers' os.time() has a fraction, and %d refuses one.
    return realWas and realWas + math.floor(up - realAt), math.floor(time())
  end
  journal, people = use("journal"), use("people")
  cfg = core.loadConfig(o.config_path)
  J = journal.new({ fs = d.fs, crypto = d.crypto, dir = DIR .. "/log", max_kb = cfg.log_kb,
    key_path = "/var/pkg/secrets/foreman", clock = d.clock,
    yield = d.proc.yieldCooperative, warn = function(m) d.log.warn(TAG, m) end })
  local ok, why = J.open()
  if not ok then return false, why end
  P = people.new({ fs = d.fs, serialize = d.serialize, crypto = d.crypto, uptime = d.uptime,
    path = DIR .. "/people.dat", needs = function() return cfg.needs end })
  ok, why = P.load()
  if not ok then
    local kept = d.fs.setAside and d.fs.setAside(DIR .. "/people.dat")
    note(SYSTEM, "roster", "failed", why .. (kept and ("; kept as " .. kept) or ""))
    d.log.error(TAG, why)
  end
  shifts, refused = {}, {}
  ctx = { d = d, cfg = cfg, J = J, P = P, note = note, use = use, dir = DIR, SYSTEM = SYSTEM,
    roles = people.ROLES, shiftOf = shiftOf }
  ctx.W = use("watch").new(ctx)
  ctx.W.open()
  local okI, whyI = d.ipc.register("foreman", core.endpoint, "foreman")
  if not okI then return false, whyI end
  timers = { d.event.interval(10, sweep, "foreman"), d.event.interval(2, ctx.W.tick, "foreman") }
  running = true
  note(SYSTEM, "service", "started", ("version %s, needs %s, tier %s, %d on the roster"):format(core.VERSION,
    cfg.needs, TIER_NAME[cfg.tier], P.count()))
  d.log.info(TAG, ("up: %d people, log at entry %d"):format(P.count(), J.last()))
  return true
end

function core.stop()
  if not running then return true end
  local open = {}
  for token in pairs(shifts) do open[#open + 1] = token end
  for _, token in ipairs(open) do endShift(token, "the Foreman stopped") end
  noteUnlooked(true)
  note(SYSTEM, "service", "stopped")
  for _, id in ipairs(timers) do d.event.cancelTimer(id) end
  timers = {}
  d.ipc.unregister("foreman", "foreman")
  running = false
  return true
end

function core.isRunning() return running end

-- For the tests.
core._internal = { ctx = function() return ctx end, shifts = function() return shifts end, sweep = sweep }

return core
