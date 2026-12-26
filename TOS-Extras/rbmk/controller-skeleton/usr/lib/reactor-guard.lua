-- SPDX-License-Identifier: GPL-3.0-or-later
-- Copyright (C) 2026 Discover! Interactive
-- ╔══════════════════════════════════════════════════════════════╗
-- ║  reactor-guard — a rod level asked for from far away          ║
-- ║  TOS service; started by /etc/rc.d/reactor-guard.lua          ║
-- ╚══════════════════════════════════════════════════════════════╝
-- The operator agent (ai-exec on the cluster Master) may ask this service
-- for a rod level, renew it, and press AZ-5. This is the one exception to
-- "nothing arriving over the network can move a rod", it is a service of
-- its own that ships switched off, and it hears ONE machine: `master` in
-- /etc/reactor-guard.cfg.
--
-- It decides with rbmk/guard.lua and touches no hardware: every rod moves
-- through rbmk-controld's moveRods(), which checks again for itself. What
-- puts the rods back when the asker goes silent is poll() below, which the
-- controller calls each time it reads the core. So it works with the
-- network gone and with this service's own handler never called again.
--
-- What it says is always what it DID: asked for, applied, and what held it
-- back.

local G = require("rbmk.guard")
local core = require("rbmk.core")

local S = {}

local LOG = "reactor-guard"
local CFG_PATH = "/etc/reactor-guard.cfg"
--! A standing setpoint, on disk: a machine that restarts under one would
--! otherwise leave the rods where the agent put them and know nothing of it.
--! Beside it, why the agent is off when a person or a SCRAM switched it off:
--! a power cut is nobody's decision to switch it on again. rbmk-controld
--! looks for this file too, and calls recover() when there is one.
local STATE_PATH = "/var/lib/reactor-guard.dat"

local RATE_MAX, RATE_WINDOW = 30, 10      -- requests heard per window, SCRAM not counted
local NAG = 30                            -- seconds between repeats of a failure
local TRAVEL = 60                         -- seconds by which rods are where they were sent

local net, protocol, computer, log, fs

local _cfg, _notes, _st = nil, {}, nil
local _running, _handler = false, nil
local _heard, _strangerAt, _nagAt = {}, nil, nil
local _gone = 0                           -- polls that found no rod of the group
local _refusals = {}                      -- the last five, for `rbmk guard`
local _onDisk, _saveErr, _saveAt          -- what the file says; what stopped the last write, and when
local _rescram = false                    -- a SCRAM from before a restart that nobody carried out
local _check = nil                        -- rods that were told to go in: { rods, level, due, low, times }

local function firstRequire(...)
  for i = 1, select("#", ...) do
    local ok, mod = pcall(require, (select(i, ...)))
    if ok and mod then return mod end
  end
end

local function short(a) return tostring(a):sub(1, 8) end

-- Why a setpoint ended, for a person.
local WHY = {
  silent     = "the operator agent went silent",
  hold_max   = "the setpoint had stood for its longest time",
  off        = "the agent was switched off here",
  stopped    = "reactor-guard was stopped",
  controller = "the controller was stopped",
  restart    = "this machine restarted under a setpoint",
  scram      = "the reactor was scrammed",
  by_hand    = "somebody put the rods in by hand",
  no_rods    = "no rod of that group is left",
}
-- Why the agent is off when it is not the config that says so.
S.OFF = {
  switch  = "switched off here",
  by_hand = "somebody put the rods in by hand",
  scram   = "the reactor was scrammed before this machine restarted",
  damaged = STATE_PATH .. " could not be read: look at the rods first",
}
S.WHY = WHY

-- The controller, looked up each time: `pkg upgrade` replaces the module.
local _hooked
local function controller()
  local c = package.loaded["rbmk-controld"] or firstRequire("rbmk-controld")
  if type(c) ~= "table" or not c.moveRods then return nil end
  if _hooked ~= c then c.setDeadman(function(now, stopping) S.poll(now, stopping) end); _hooked = c end
  return c
end

local function tell(message, style)
  local n = firstRequire("kernel.notify")
  if n and n.post then pcall(n.post, { from = "reactor", title = "Reactor", message = message, style = style, ttl = 600 }) end
end

--! Only if the intercom package is on this machine, only through the
--! function it offers everybody, and whatever comes of it changes nothing.
local function announce(text)
  if not (_cfg and _cfg.announce) then return end
  local ok, ic = pcall(require, "intercom")
  if ok and type(ic) == "table" and ic.announce then pcall(ic.announce, { text = text, severity = "warn" }) end
end

local function percent(level) return string.format("%d%%", math.floor(level * 100 + 0.5)) end

-- ── The setpoint on disk ───────────────────────────────────────────

--- Put what must outlive the power on disk; `sp` is a setpoint that is about
--- to be made. Returns true, or false and why.
local function save(sp)
  local text = _st and G.record(_st, sp)
  if text == _onDisk and not _saveErr then return true end
  local ok, done, why = true, true, nil
  if text then
    if fs.exists and not fs.exists("/var/lib") and fs.makeDirectory then pcall(fs.makeDirectory, "/var/lib") end
    --! Not writeFile: that empties the file first, and the power going just
    --! then would leave a record of nothing.
    ok, done, why = pcall(fs.writeFileAtomic or fs.writeFile, STATE_PATH, text)
  elseif fs.exists(STATE_PATH) then
    ok, done, why = pcall(fs.remove, STATE_PATH)
  end
  if ok and done then _onDisk, _saveErr = text, nil; return true end
  why = tostring(why or done)
  if _saveErr ~= why then
    log.warn(LOG, "could not write " .. STATE_PATH .. " (" .. why
      .. "): if this machine restarts now, the rods stay where the agent put them")
  end
  _saveErr, _saveAt = why, computer.uptime()
  return false, why
end

--- Take over what the last run of this machine left on disk, as `_st`.
local function load_(cfg)
  if not fs.exists(STATE_PATH) then return end
  local okR, text = pcall(fs.readFile, STATE_PATH)
  _onDisk = okR and text or ""
  local rec = G.readRecord(_onDisk)
  local st = G.newState(cfg, "0")
  st.sp, st.off = rec.sp, rec.off or rec.scram and "scram"
  if st.sp then st.sp.rods = st.sp.rods or cfg.rods or "all" end
  _rescram = rec.scram == "wanted"
  if rec.damaged then
    log.error(LOG, STATE_PATH .. " could not be read: the agent may have had rods out, so they go in. It is off until `rbmk guard on`")
  end
  return st
end

-- ── The deadman ────────────────────────────────────────────────────

--- Called by the controller on every poll, after it has judged the core.
--- `stopping`: this is its last one.
function S.poll(now, stopping)
  local c = controller()
  if not (c and _st) then return end
  if _rescram and not stopping then
    _rescram = false
    c.requestScram("a SCRAM from before this machine restarted had not been carried out")
  end
  local sp = _st.sp
  local view = c.reading(sp and sp.rods)
  local scram = view.scram and (view.scrammed and "done" or "wanted") or nil
  if scram ~= _st.scram and not stopping then _st.scram = scram; save() end
  if _saveErr and now - _saveAt >= NAG then save() end
  if _check then S.checkIn(c, now) end
  if not sp then return end
  if stopping then G.failed(_st, "controller") end
  local a = G.due(_cfg, _st, view, now)
  if not a then return end

  if a.act == "revert" then
    local ok, code, how = c.moveRods(sp.rods, a.level, "putting the agent's rods back: " .. (WHY[a.why] or a.why))
    --! After a restart nobody knows where they were sent, and with a hole in
    --! the scan nobody knows where they are. All the way in is never a raise.
    if code == "no_reading" and (not view.fresh or (view.unread or 0) > 0) then
      a.level = 0
      ok, code, how = c.moveRods(sp.rods, 0, "putting the agent's rods in, unseen: " .. (WHY[a.why] or a.why))
    end
    if ok then
      G.ended(_st, a.why, a.level, now)
      _check = { rods = sp.rods, level = a.level, due = now + TRAVEL, times = 0 }
      _nagAt, _gone = nil, 0
      save()
      local msg = "Control rods going in to " .. percent(a.level) .. " out: " .. (WHY[a.why] or a.why) .. "."
      log.warn(LOG, msg)
      if a.why ~= "off" and a.why ~= "stopped" then tell(msg, "warn") end
      announce(msg)
      return
    end
    G.failed(_st, a.why)
    --! The group can be gone for good (repainted, or the rods taken out).
    --! Ten whole scans in a row without one is an answer: say so once and
    --! stop, or this would be tried for ever, across reboots too.
    _gone = (view.fresh and not view.rods and (view.unread or 0) == 0) and _gone + 1 or 0
    if _gone >= 10 then
      G.ended(_st, "no_rods", nil, now)
      _nagAt, _gone = nil, 0
      save()
      local msg = "The agent had " .. core.rodsName(sp.rods) .. " at " .. percent(sp.level)
        .. " out, and no such rod is left to put back. Look at the rods."
      log.error(LOG, msg); tell(msg, "danger")
      return
    end
    if _nagAt and now - _nagAt < NAG then return end
    _nagAt = now
    local msg = "The rods could NOT be put back in (" .. tostring(how or code) .. "). Trying again every poll."
    log.error(LOG, msg)
    tell(msg, "danger")
    if computer.beep then pcall(computer.beep, 1400, 0.2); pcall(computer.beep, 1000, 0.4) end
    return
  end

  -- A SCRAM, or a person: the rods are theirs.
  G.ended(_st, a.why, nil, now)
  _nagAt, _gone = nil, 0
  if a.act == "yield" then _st.enabled, _st.off = false, "by_hand" end
  save()
  if a.act == "yield" then
    local msg = "Somebody put the rods in by hand. The operator agent is off at this reactor until `rbmk guard on`."
    log.warn(LOG, msg); tell(msg, "warn")
  else
    log.warn(LOG, "the setpoint is dropped: " .. (WHY[a.why] or a.why))
  end
end

--! The console takes an order for a rod that has no power, and nothing comes
--! of it: "going in" was then the last anybody heard. Sent again each minute
--! until they are in. Rods that went in, or that come out again after they
--! had moved, are somebody else's: this never works against a person.
function S.checkIn(c, now)
  local k = _check
  local v = c.reading(k.rods)
  if v.scram or _st.sp then _check = nil; return end
  if not (v.fresh and v.rods) or (v.unread or 0) > 0 then return end
  local hi = v.rods.hi
  if hi <= k.level + 0.02 or hi > (k.low or hi) + 0.02 then _check = nil; return end
  k.low = math.min(k.low or hi, hi)
  if now < k.due then return end
  k.due, k.times = now + TRAVEL, k.times + 1
  c.moveRods(k.rods, k.level, "they are still " .. percent(hi) .. " out")
  local msg = "The rods were told to go in to " .. percent(k.level) .. " and are still at " .. percent(hi)
    .. " out. Do they have power?"
  log.error(LOG, msg)
  if k.times % 10 == 1 then tell(msg, "danger") end
end

local function endNow(why)
  if _st and _st.sp then
    G.failed(_st, why)
    S.poll(computer.uptime())
  end
end

-- ── What the Master can ask ────────────────────────────────────────

local function round(v, d) local m = 10 ^ (d or 0); return v and math.floor(v * m + 0.5) / m or nil end

--- Where things stand: numbers, and codes in lower case. `rbmk guard`
--- prints it, and the Master is sent it.
function S.status()
  local now = computer.uptime()
  local c = controller()
  local view = c and c.reading(_cfg and _cfg.rods) or {}
  local cs = c and c.state() or {}
  local snap = cs.snap or {}
  local out = {
    ticket = _st and G.nextId(_st),
    running = _running, enabled = _st ~= nil and _st.enabled == true, off = _st and _st.off,
    controller = view.running == true, fresh = view.fresh == true, level = view.level,
    scram = cs.scrammed and "done" or view.scram and "wanted" or "none",
    temp = round(snap.temp), melt = round(snap.melt), flux = round(snap.flux), water = round(snap.water),
  }
  if _cfg then
    for _, k in ipairs({ "rods", "level_min", "level_max", "level_rate", "raise_interval", "setpoint_ttl",
        "safe_level", "hold_max" }) do out[k] = _cfg[k] end
  end
  if view.rods then
    out.rods_now, out.rods_lo, out.rods_hi = round(view.rods.mean, 3), round(view.rods.lo, 3), round(view.rods.hi, 3)
  end
  local sp, last = _st and _st.sp, _st and _st.last
  if sp then
    out.setpoint = { id = sp.id, level = sp.level, by = sp.by, ending = sp.ending,
      reverts_in = round(math.max(0, sp.expires - now)), hold_in = round(math.max(0, sp.hold - now)) }
  end
  if last then out.last = { why = last.why, from = last.from, level = last.level, ago = round(now - last.at) } end
  return out
end

--- What `rbmk guard` shows beside it, which never leaves this machine.
function S.detail()
  local now, r = computer and computer.uptime() or 0, {}
  for i, x in ipairs(_refusals) do r[i] = { requested = x.requested, why = x.why, detail = x.detail, ago = round(now - x.at) } end
  return { master = _cfg and _cfg.master, notes = _notes, refusals = r }
end

local OPS = {}

function OPS.guard_status() return { status = S.status() } end

--! An order carries the ticket it was given with the last answer, which is
--! good for one level. The kernel refuses a packet it has seen before, but
--! what it has seen is forgotten when the machine restarts: an order recorded
--! off the air yesterday, played back then, moved the rods.
--! (test_reactor_faults.lua)
function OPS.setpoint(p)
  local now = computer.uptime()
  if p.ticket ~= G.nextId(_st) then
    return { ok = false, refused_by = "stale", detail = "the order is from before the last one, or from before a restart",
      applied = _st.sp and _st.sp.level or nil, ticket = G.nextId(_st) }
  end
  local c = controller()
  local view = c and c.reading(_cfg.rods) or {}
  local d = G.decide(_cfg, _st, view, p.level, now)
  local by = type(p.by) == "string" and p.by:gsub("[^%w_%-%.]", ""):sub(1, 24) or nil
  if not d.refused_by then
    --! Written before they move, and no rod comes out that is not written
    --! down: a power cut in between would leave them out and nobody to know.
    local noted, whyNot = save({ id = G.nextId(_st), rods = _cfg.rods,
      level = math.max(d.applied, _st.sp and _st.sp.level or 0) })
    if d.raise and not noted then
      d.refused_by, d.detail = "no_record", "the disk there will not take a note of it: " .. tostring(whyNot)
      d.applied, d.clamped_by, d.raise = _st.sp and _st.sp.level or nil, nil, nil
    end
  end
  if not d.refused_by then
    if d.raise then
      announce("Control rods coming out to " .. percent(d.applied) .. ", asked for by the operator agent.")
    end
    local ok, code, how = c.moveRods(_cfg.rods, d.applied, "asked for by " .. (by or "the agent")
      .. " at " .. short(_cfg.master))
    if ok then
      local sp = G.accept(_cfg, _st, view, d, now, by)
      _check = nil
      save()
      d.id, d.reverts_in, d.hold_in = sp.id, sp.expires - now, sp.hold - now
    else
      d.refused_by, d.detail = code, how or ("the controller said " .. code)
      d.applied, d.clamped_by, d.raise = _st.sp and _st.sp.level or nil, nil, nil
      save()
    end
  end
  if d.refused_by then
    _refusals[#_refusals + 1] = { at = now, requested = d.requested, why = d.refused_by, detail = d.detail }
    while #_refusals > 5 do table.remove(_refusals, 1) end
    log.info(LOG, "refused a level of " .. tostring(p.level):sub(1, 12) .. ": " .. d.refused_by .. " (" .. tostring(d.detail) .. ")")
  end
  d.ok, d.raise, d.ticket = d.refused_by == nil, nil, G.nextId(_st)
  return d
end

function OPS.renew(p)
  local ok, left, why = G.renew(_cfg, _st, p.id, computer.uptime())
  if ok then return { ok = true, id = p.id, reverts_in = left } end
  return { ok = false, id = type(p.id) == "string" and p.id:sub(1, 32) or nil, err = left, ended = why }
end

function OPS.scram(p)
  local by = type(p.by) == "string" and p.by:gsub("[^%w_%-%.]", ""):sub(1, 24) or "somebody"
  local c = controller()
  if not c then return { ok = false, how = "no controller on this machine" } end
  local fired, how, again = c.requestScram(by .. " asked for it at the cluster Master " .. short(_cfg.master))
  local res = { ok = fired == true, how = tostring(how):sub(1, 200) }
  if not fired then res.retried = again == true end
  return res
end

-- Runs fn(true) once `addr` has proved who it is, or fn(false). Without
-- waiting, where TOS can: this is kernel context, and a wait stops every
-- program on the machine until the other end answers.
local function proven(addr, fn)
  if net.whenVerified then return net.whenVerified(addr, fn) end
  local ok, yes = pcall(net.verifyPeer, addr)
  return fn(ok and yes)
end

--- AI_REQ from the Master. Kernel context: nothing here waits, except on a
--- TOS from before net.whenVerified, once a minute.
function S.handle(packet, from)
  if not _running then return end
  local now = computer.uptime()
  local function drop(why)
    if _strangerAt and now - _strangerAt < 60 then return end
    _strangerAt = now
    log.warn(LOG, "a request from " .. short(from) .. " was dropped: " .. why)
  end
  if from ~= _cfg.master then return drop("it is not the master in " .. CFG_PATH) end
  local p = type(packet) == "table" and packet.payload or nil
  local op = type(p) == "table" and type(p.op) == "string" and OPS[p.op]
  -- The uplink's requests have the same packet type and other names.
  if not op or type(p.nonce) ~= "string" or #p.nonce == 0 or #p.nonce > 32 then return end
  if p.op ~= "scram" then
    while _heard[1] and now - _heard[1] >= RATE_WINDOW do table.remove(_heard, 1) end
    if #_heard >= RATE_MAX then return drop("too many of them") end
    _heard[#_heard + 1] = now
  end
  --! A TRUSTED peer we share no secret with is delivered unsealed, and an
  --! address is only a claim. This makes it prove it holds the secret.
  proven(from, function(verified)
    if not _running or from ~= _cfg.master then return end
    if not verified then return drop("it could not prove it is the Master") end
    local res = op(p)
    res.op, res.asked, res.nonce = "guard", p.op, p.nonce
    local okS, sent, why = pcall(net.send, from, protocol.makePacket(protocol.TYPE.AI_RES, res, { to = from }))
    if not okS or sent == false then log.warn(LOG, "could not answer the Master: " .. tostring(okS and why or sent)) end
  end)
end

-- ── The switch, and the service ────────────────────────────────────

--- `rbmk guard on` and `off`. Off puts the rods back now, and stays off
--- until somebody says on; on is for this run when the config says off.
function S.setEnabled(on, who)
  if not _running then return false, "reactor-guard is not running" end
  _st.enabled = on and true or false
  _st.off = not on and "switch" or nil
  save()
  log.warn(LOG, "the operator agent was switched " .. (on and "on" or "off") .. " at this reactor by " .. tostring(who or "?"))
  if not on then S.poll(computer.uptime()) end
  return true
end

--- The settings, what was wrong with them, and why there are none when the
--- file is there and will not load.
function S.loadConfig()
  if not fs.exists(CFG_PATH) then return G.mergeConfig(nil) end
  local src = fs.readFile(CFG_PATH)
  local chunk, bad, ok, raw = nil, "it cannot be read", nil, nil
  if type(src) == "string" then chunk, bad = load(src, "=" .. CFG_PATH, "t", {}) end
  if chunk then
    ok, raw = pcall(chunk)
    if not ok then raw, bad = nil, tostring(raw)
    elseif type(raw) ~= "table" then raw, bad = nil, "it returns no table" end
  end
  local cfg, notes = G.mergeConfig(raw)
  return cfg, notes, bad
end

local function modules(opts)
  computer = opts.computer or require("computer")
  fs       = opts.fs or firstRequire("kernel.fs", "filesystem")
  log      = opts.log or firstRequire("kernel.log")
    or { info = function() end, warn = function() end, error = function() end }
end

--- Undo what a setpoint left behind when the power went, with no network, no
--- master and no good config: called by the controller when the file is
--- there. It opens nothing to the network; the rods go in from the poll.
function S.recover()
  if _st then return end
  modules({})
  local cfg, notes = S.loadConfig()
  local st = load_(cfg)
  if not st then return end
  _cfg, _notes, _st = cfg, notes, st
  controller()
end

function S.start(opts)
  if _running then return true end
  opts = opts or {}
  modules(opts)
  net = opts.net or firstRequire("kernel.net")
  if not net then return false, "this machine has no network" end
  protocol = opts.protocol or (net.getProtocol and net.getProtocol()) or firstRequire("kernel.net.protocol")
  if not (protocol and protocol.TYPE and protocol.TYPE.AI_REQ and protocol.TYPE.AI_RES) then
    return false, "this TOS has no AI_REQ packet type; update TOS first"
  end
  local cfg, notes, bad = S.loadConfig()
  if bad then return false, CFG_PATH .. " is damaged: " .. bad end
  for _, n in ipairs(notes) do log.warn(LOG, CFG_PATH .. ": " .. n) end
  if not cfg.master then
    return false, "no master: set master in " .. CFG_PATH .. " to the cluster Master's full modem address"
      .. " (`net status` there shows it)"
  end
  local c = controller()
  if not c then return false, "rbmk-controld is missing or too old" end

  --! A revert the console refused outlives a stop and a start of this
  --! service, and one on disk outlives the machine. So does the reason the
  --! agent is off: `service start` is not `rbmk guard on`.
  local before = _st or load_(cfg)
  local epoch = type(os) == "table" and os.time and math.floor(os.time()) or 0
  _cfg, _notes, _st = cfg, notes, G.newState(cfg, string.format("%x.%x", epoch % 0x7fffffff, math.random(0, 0xffff)))
  if before then
    _st.sp, _st.off, _st.scram, _st.last = before.sp, before.off, before.scram, before.last
    if _st.sp then _st.sp.ending = _st.sp.ending or "restart" end
    if _st.off then
      _st.enabled = false
      log.warn(LOG, "the agent stays off until `rbmk guard on`: " .. (S.OFF[_st.off] or _st.off))
    end
  end
  _heard, _refusals, _strangerAt, _nagAt, _gone = {}, {}, nil, nil, 0
  _handler = net.on(protocol.TYPE.AI_REQ, S.handle)
  _running = true
  log.info(LOG, string.format("up: %s may ask for %s, %s to %s out", short(cfg.master), core.rodsName(cfg.rods),
    percent(cfg.level_min), percent(cfg.level_max)))
  if not c.state().running then
    log.warn(LOG, "rbmk-controld is not running: every request is refused until it is"
      .. (_st.sp and ", and the agent's rods are still out until it puts them in" or ""))
  end
  return true
end

function S.stop()
  if not _running then return true end
  endNow("stopped")
  if _handler ~= nil and net.off then pcall(net.off, protocol.TYPE.AI_REQ, _handler) end
  _handler, _running = nil, false
  if _st.sp then
    log.error(LOG, "stopped, with " .. core.rodsName(_st.sp.rods) .. " still at " .. percent(_st.sp.level)
      .. " out: the controller keeps trying to put them back for as long as it runs")
  else
    log.info(LOG, "stopped: nothing over the network can move a rod")
  end
  return true
end

function S.running() return _running end

return S
