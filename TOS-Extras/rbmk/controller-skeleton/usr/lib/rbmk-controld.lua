-- SPDX-License-Identifier: GPL-3.0-or-later
-- Copyright (C) 2026 Discover! Interactive
-- ╔══════════════════════════════════════════════════════════════╗
-- ║  rbmk-controld — the supervising service                     ║
-- ║                                                              ║
-- ║  Polls the console, evaluates the safety rules, broadcasts   ║
-- ║  telemetry to display satellites, and owns SCRAM.            ║
-- ║                                                              ║
-- ║  Plan.md §Safety, implemented:                               ║
-- ║   1. The controller is authoritative. This service registers ║
-- ║      NO network receive handler at all, and displays are     ║
-- ║      broadcast-only consumers: nothing inbound moves a rod.  ║
-- ║      The one exception is another service the operator has   ║
-- ║      to start, reactor-guard, and it moves rods through      ║
-- ║      moveRods() below, which checks for itself.              ║
-- ║   2. SCRAM works with the network down: the trigger is the   ║
-- ║      local poll loop, and the action is a local console      ║
-- ║      method and/or a hard-wired redstone AZ-5 line.          ║
-- ║   3. Watchdog both ways: frames carry seq + uptime so a      ║
-- ║      display can show STALE; here, a reading that goes       ║
-- ║      missing or stale is itself a SCRAM condition.           ║
-- ║   4. Limits live in /etc/rbmk.cfg, admin-edited only.        ║
-- ║                                                              ║
-- ║  The console binding is the NTM driver (core.NTM): the API   ║
-- ║  was read off the mod's bytecode, not yet exercised in-world.║
-- ║  If the binding is unusable the service REFUSES TO START     ║
-- ║  rather than idling next to an unsupervised reactor.         ║
-- ╚══════════════════════════════════════════════════════════════╝

local core  = require("rbmk.core")
local cmd   = require("rbmk-cmd")
-- Only for PARAMS: the packed core map has to be encoded in the same
-- field order the panel decodes it in, and that order is defined once,
-- in rbmk.skala. No drawing happens here.
local skala = require("rbmk.skala")

local function firstRequire(...)
  for i = 1, select("#", ...) do
    local ok, mod = pcall(require, (select(i, ...)))
    if ok and mod then return mod end
  end
end
local component = firstRequire("component")
local computer  = firstRequire("computer")
local event     = firstRequire("kernel.event", "event")
local fs        = firstRequire("kernel.fs", "filesystem")
local log
do
  local m = firstRequire("kernel.log", "log")
  if m and m.info then log = m
  else log = { info = function() end, warn = function() end, error = function() end } end
end
local LOG = "rbmk"

local D = {}

local _running = false
local _timer, _proxy, _binding, _cfg, _limits
-- Core-map state. Declared here with the rest for the reason the note
-- below records: an undeclared name here is a GLOBAL in whatever
-- environment the service was loaded under, and test_rbmk.lua checks
-- for exactly that.
local _grid, _nextMap, _packedCols
-- _lastLevel belongs here with the rest: without the `local` it was a plain
-- GLOBAL, written into whatever environment the service happened to be
-- loaded under. (test_rbmk.lua)
local _seq, _lastGood, _scrammed, _lastLevel = 0, nil, false, nil
-- A SCRAM that has been decided on: why, what stopped it (nil once it has
-- worked), and when the log and the beeper last said so.
local _scramWhy, _scramFail, _scramToldAt
local _scramAt           -- when a path last accepted it
local SCRAM_NAG = 30     -- seconds between repeats of "SCRAM FAILED"
-- What the log was last told, so that a poll or a supervisor that comes
-- back every few seconds does not say it again.
local _cfgBad, _readErr, _startErr, _lineErr
-- What the last poll saw and decided, and when it ran.
local _snap, _cols, _verdict, _polledAt, _interval
-- Where a rod group was last sent: { rods, level, at, travelling }.
local _sent
local TRAVEL_MAX = 60    -- seconds after which rods count as wherever they are
-- reactor-guard's deadman, asked on every poll (D.setDeadman).
local _deadman, _deadmanErr
local _deadmanFails, DEADMAN_TRIES = 0, 5
--! What reactor-guard had on disk when this service started: a setpoint
--! nobody has put back yet. It is undone from here and not by starting that
--! service, which refuses without a network or a config, and used to leave
--! the rods where the agent had put them. (test_reactor_faults.lua)
local GUARD_STATE = "/var/lib/reactor-guard.dat"
local _recover

-- ── Telemetry out ──────────────────────────────────────────────────
-- #FIX — this used to go out as a TOS protocol MSG packet. That was
-- unreachable by construction: net/trust.lua's PERMISSIONS table allows
-- `msg` only at TRUSTED, and displays are UNTRUSTED BY DESIGN
-- (Plan.md §Protocol) — so every satellite dropped every frame at the
-- trust gate. OpenOS satellites could not have read it either;
-- net/protocol.lua's own header says TOS machines only talk to TOS
-- machines. Nothing caught it because the display half did not exist.
--
-- Now: a RAW MODEM BROADCAST of fixed primitive arguments on
-- core.TELEMETRY_PORT. Still strictly one-way — the controller never
-- opens the port, so telemetry adds no inbound network path
-- (§Safety rule 1). The mesh is still not used: telemetry is
-- high-rate and local, and a relayed stale frame is worse than none.
--! The cards are looked for every time: one can be swapped while the machine
--! runs, and the service went on with the one it had found first, so no
--! display heard the reactor again. (test_rbmk_panel.lua)
local _nModems
local function broadcast(frame)
  local modems, port = {}, tonumber(_cfg and _cfg.telemetryPort) or core.TELEMETRY_PORT
  if component and component.list then
    for addr in component.list("modem") do
      local ok, m = pcall(component.proxy, addr)
      if ok and m and m.broadcast then modems[#modems + 1] = m end
    end
  end
  if #modems ~= _nModems then
    _nModems = #modems
    if #modems == 0 then
      log.warn(LOG, "no modem: supervising locally, but no display can see this")
    else
      log.info(LOG, string.format("telemetry on port %d (%d modem%s)",
        port, #modems, #modems == 1 and "" or "s"))
    end
  end
  if #modems == 0 then return end
  local a = core.encodeWire(frame)
  for _, m in ipairs(modems) do
    pcall(m.broadcast, port, a[1], a[2], a[3], a[4], a[5], a[6], a[7], a[8], a[9])
  end
end

--! Only a SCRAM that WORKED latches. This used to latch on the attempt, so
--! a console that was unreachable for a few seconds left the reactor
--! running with the controller sure it had shut it down. A failed one is
--! tried again on every poll until something accepts it.
local function fireScram(now)
  local fired, how = cmd.scram(_proxy, _binding, _cfg)
  if fired then
    _scrammed, _scramFail, _scramAt = true, nil, now
    log.error(LOG, "SCRAM fired (" .. tostring(how) .. "): " .. _scramWhy)
  else
    _scramFail = tostring(how)
    -- Every poll tries; the log and the beeper repeat every SCRAM_NAG s.
    if _scramToldAt and now - _scramToldAt < SCRAM_NAG then return end
    _scramToldAt = now
    log.error(LOG, "SCRAM FAILED, trying again every poll: " .. _scramFail
      .. " (wanted because: " .. _scramWhy .. ")")
  end
  -- Audible: the operator may not be looking at a screen.
  if computer and computer.beep then
    pcall(computer.beep, 1400, 0.2); pcall(computer.beep, 1000, 0.4)
  end
  return fired, how
end

-- ── Moving rods (reactor-guard) ────────────────────────────────────

local function uptime() return computer and computer.uptime() or 0 end

--- What reactor-guard may know before it asks for anything, from the last
--- poll: rbmk.guard's `view`. `rods` is a colour group (0 to 4) or "all".
function D.reading(rods)
  local now = uptime()
  local limit = _limits and _limits.staleAfter or 0
  return {
    running = _running,
    fresh   = _running and _lastGood ~= nil and _polledAt ~= nil
      and now - _polledAt <= limit and now - _lastGood <= limit,
    level   = _verdict,
    scram   = _scramWhy ~= nil, scrammed = _scrammed,
    unread  = _snap and _snap.unread or nil,
    can_set = _binding ~= nil and rods ~= nil
      and (rods == "all" and _binding.setAll or rods ~= "all" and _binding.setColor) ~= nil or false,
    rods    = core.rodLevels(_cols, rods),
    aim     = _sent and _sent.travelling and _sent.rods == rods and _sent.level or nil,
  }
end

--- The only way anything but AZ-5 moves a rod. It trusts no caller to have
--- looked first: after a SCRAM nothing moves, and nothing is withdrawn
--- unless the last poll said "ok" on a fresh reading. Pushing in is always
--- allowed, because the deadman has to work on a bad day.
--- Returns true, or false, why (a code), the console's words.
function D.moveRods(rods, level, why)
  if not _running then return false, "not_running" end
  if type(level) ~= "number" or level ~= level or level < 0 or level > 1 then return false, "bad_level" end
  if _scramWhy then return false, "scrammed" end
  local v = D.reading(rods)
  if not v.can_set then return false, "no_setlevel" end
  --! Against where the lowest rod is GOING, if it is still travelling. When
  --! the group cannot be seen, what counts is where it was last sent.
  local low = v.rods and v.rods.lo
  if v.aim then low = low and math.min(low, v.aim) or v.aim end
  if not low and _sent and _sent.rods == rods then low = _sent.level end
  if level > (low or 0) + 0.0005 then
    if not low or not v.fresh then return false, "no_reading" end
    if v.level ~= "ok" then return false, "not_ok" end
  end
  local ok, how = cmd.setRods(_proxy, _binding, rods, level)
  if not ok then return false, "console_refused", how end
  _sent = { rods = rods, level = level, at = uptime(), travelling = true }
  log.info(LOG, string.format("%s to %.2f: %s", core.rodsName(rods), level, tostring(why)))
  return true
end

--- Somebody pressed SCRAM: latched and retried like the controller's own.
--- Pressed again after one that worked it is sent again, in case the rods
--- were pulled since. Returns whether a path accepted it, what each said,
--- and whether a failed one is tried again.
function D.requestScram(why)
  --! AZ-5 needs a console, not a supervisor: `rbmk scram` always pressed it
  --! without one, and this answered the Master "not running" instead.
  if not _running then
    local fired, how = cmd.scramNow()
    log.error(LOG, (fired and "SCRAM fired (" or "SCRAM FAILED (") .. tostring(how) .. "), without the controller: " .. tostring(why))
    return fired, how, false
  end
  _scramWhy = _scramWhy or tostring(why)
  _scrammed, _scramToldAt = false, nil
  local fired, how = fireScram(uptime())
  return fired, how, true
end

--- `fn(now, stopping)` is called on every poll, and once more when the
--- service stops. reactor-guard hangs its deadman here, so that putting
--- rods back depends on nothing but the poll that watches the core.
function D.setDeadman(fn) _deadman, _deadmanErr, _deadmanFails = fn, nil, 0 end

local function recoverGuard()
  local g = firstRequire("reactor-guard")
  if not (g and g.recover) then error("reactor-guard does not load", 0) end
  g.recover()
  _recover = nil
end

local function deadman(now, stopping)
  local ok, err = true, nil
  if _recover then ok, err = pcall(recoverGuard) end
  if ok and _deadman then ok, err = pcall(_deadman, now, stopping) end
  if ok then _deadmanFails, _deadmanErr = 0, nil; return end
  _deadmanFails = _deadmanFails + 1
  if tostring(err) ~= _deadmanErr then
    _deadmanErr = tostring(err)
    log.error(LOG, "reactor-guard failed: " .. _deadmanErr)
  end
  if _deadmanFails < DEADMAN_TRIES then return end
  --! It cannot say whether the agent's level still stands, so it does not:
  --! in, all the way, the group it last moved. Since a restart that is not
  --! known either, and then it is every rod, if there was a level at all.
  local rods
  if _sent then rods = _sent.level > 0 and _sent.rods or nil
  elseif _recover and (_recover:find("level=", 1, true) or not _recover:find(" end$")) then rods = "all" end
  if not rods then return end
  local moved, code, how = D.moveRods(rods, 0, "reactor-guard keeps failing, so nobody holds them")
  if not moved and _deadmanFails % 30 == DEADMAN_TRIES then
    log.error(LOG, "the agent's rods could NOT be put in (" .. tostring(how or code) .. "). Trying again every poll")
  end
end

local function tick()
  if not _running then return end
  local now = computer and computer.uptime() or 0
  _polledAt = now
  --! An error in here (out of memory) used to end the poll: no verdict, no
  --! deadman, and a service that still called itself running. It is given as
  --! long as a reading may be old, and then it is a console nobody can read.
  local okR, snap, scanned = pcall(cmd.read, _proxy, _binding)
  if not okR then
    if tostring(snap) ~= _readErr then
      _readErr = tostring(snap)
      log.error(LOG, "the core could not be read: " .. _readErr)
    end
    if not _scramWhy and _lastGood and now - _lastGood <= _limits.staleAfter then return deadman(now) end
    snap, scanned = {}, {}
  end
  _snap, _cols = snap, scanned
  local age
  if snap.temp ~= nil then
    _lastGood = now
    age = 0
  else
    age = _lastGood and (now - _lastGood) or (_limits.staleAfter + 1)
  end

  local level, reasons = core.evaluate(snap, _limits, age)
  _seq = _seq + 1
  --! Not OK: these are not the limits somebody wrote. A warning keeps the
  --! agent from pulling rods out on them, and is on every screen.
  if _cfgBad then
    if level == "ok" then level = "warn" end
    reasons[#reasons + 1] = "/etc/rbmk.cfg is damaged: the built-in limits are in force"
  end

  --! Before the map and the broadcast, so the frame that goes out says how
  --! the SCRAM went. Once wanted it stays wanted: readings that recover do
  --! not cancel a shutdown that has not happened yet, for the same reason
  --! one that did never un-latches.
  if level == "scram" and not _scramWhy then
    _scramWhy = table.concat(reasons, "; ")
  end
  --! AZ-5 tells the rods once. Without power they stay out, and a person can
  --! pull them out again; the latch then kept this service from ever pressing
  --! it a second time, whatever the core did. A minute is three times what
  --! they need. Only over a limit: rods withdrawn from a cool core after a
  --! SCRAM are somebody's decision. (test_reactor_faults.lua)
  if _scrammed and level == "scram" and now - _scramAt >= TRAVEL_MAX then
    local r = core.rodLevels(_cols, "all")
    if r and r.hi > 0.02 then
      log.error(LOG, string.format("over the limit with rods still %d%% out after a SCRAM: pressing AZ-5 again",
        math.floor(r.hi * 100 + 0.5)))
      _scrammed, _scramToldAt = false, nil
    end
  end
  if _scramWhy and not _scrammed then
    fireScram(now)
    if _scramFail then
      level = "scram"
      table.insert(reasons, 1, "SCRAM FAILED, trying again: " .. _scramFail)
    end
  end
  _verdict = level

  if _sent and _sent.travelling then
    local r = core.rodLevels(_cols, _sent.rods)
    _sent.travelling = now - _sent.at < TRAVEL_MAX
      and not (r and math.abs(r.lo - _sent.level) < 0.005 and math.abs(r.hi - _sent.level) < 0.005)
  end
  deadman(now)

  --! The core map is throttled independently of the safety poll. The
  --! safety loop must run as often as the operator asked; the map is a
  --! picture, and re-reading 225 channels four times a second spends
  --! the machine's per-tick component budget on something no human can
  --! read that fast. Safety NEVER waits on this: `snap` above is read
  --! every tick regardless, and evaluate() runs on `snap` alone.
  if now >= (_nextMap or 0) then
    _nextMap = now + (tonumber(_cfg.mapInterval) or 1)
    --! The NTM driver's single scan already produced the channels; only
    --! a getter-style console needs a second pass for the picture.
    local cols = scanned or cmd.readColumns(_proxy, _binding, _grid)
    _packedCols = (#cols > 0) and core.packColumns(cols, _grid, skala.PARAMS) or nil
  end

  -- A display hears only this frame: "ok" there read as a reactor at work.
  local shown = level
  if _scrammed then
    if shown == "ok" then shown = "warn" end
    table.insert(reasons, 1, cmd.scrammed({ scramWhy = _scramWhy }))
  end
  broadcast(core.frame(snap, shown, _seq, now, _cfg.name, _packedCols, reasons))

  if level == "warn" then
    -- Warn once per transition, not once per poll — a 1 Hz log flood
    -- would bury the entry that matters.
    if _lastLevel ~= "warn" then
      log.warn(LOG, "warning: " .. table.concat(reasons, "; "))
    end
  elseif _scrammed and level == "ok" and _lastLevel ~= "ok" then
    -- Latch cleared only by the operator restarting the service: an
    -- automatic un-SCRAM is never correct.
    log.info(LOG, "conditions normal (SCRAM latch still set — restart to clear)")
  end
  _lastLevel = level
end

local function arm()
  _polledAt = uptime()
  _timer = event and event.interval and event.interval(_interval, tick, "rbmk.poll")
end

--! A timer registered from a shell dies with that shell: start the service
--! by hand, log out, and the core was watched by nobody while the service
--! still read "running". rc's supervisor asks this every 30 s and starts
--! what says no; start() then only arms the poll again, so a SCRAM stays
--! latched.
local function stalled() return uptime() - (_polledAt or 0) > math.max(10, 4 * (_interval or 1)) end

function D.start()
  if _running then
    if stalled() then
      if _timer and event and event.cancelTimer then pcall(event.cancelTimer, _timer) end
      arm()
      log.error(LOG, "the poll had stopped: nothing was watching the core. Polling again")
    end
    return true
  end
  _cfg, _cfgBad = cmd.loadCfg()
  if _cfgBad then
    log.error(LOG, "/etc/rbmk.cfg is damaged: the default limits are in force, without an AZ-5 redstone line (" .. _cfgBad .. ")")
  end
  _limits = core.mergeLimits(_cfg.limits)
  _grid = core.mergeGrid(_cfg.grid)
  --! Dropped so the next broadcast re-reads the modem list and the
  --! configured port. A service restarted after the operator edited
  --! /etc/rbmk.cfg (or plugged a card in) must pick both up.
  _nModems, _nextMap, _packedCols = nil, 0, nil
  local profile = cmd.activeProfile(_cfg)

  local target, missing, consoles = cmd.console(_cfg, profile)
  if not target then
    -- Once: rc's supervisor asks again every 30 s until it is there.
    if missing ~= _startErr then log.error(LOG, missing .. ": run `rbmk survey`") end
    _startErr = missing
    return false, missing
  end
  _startErr = nil
  if (consoles or 0) > 1 then
    log.warn(LOG, consoles .. " consoles are linked and none is chosen: watching " .. tostring(target.address):sub(1, 8)
      .. ". Put the right one's address in /etc/rbmk.cfg")
  end
  local names = cmd.methodsOf(target.address)
  _binding = core.bind(profile, names)

  local line, lineBad = cmd.az5(_cfg)
  if lineBad and lineBad ~= _lineErr then
    log.error(LOG, "the AZ-5 redstone line does not work: " .. lineBad)
  end
  _lineErr = lineBad
  local usable, why = core.bindingUsable(_binding, line ~= nil)
  if not usable then
    -- Refusing to start is the safe failure: a service that "runs" but
    -- can't read a temperature or fire a SCRAM is worse than an absent
    -- one, because the operator believes they are supervised.
    log.error(LOG, "refusing to start: " .. tostring(why)
      .. " (run `rbmk survey` and fix /etc/rbmk.cfg)")
    return false, why
  end

  local okP, proxy = pcall(component.proxy, target.address)
  if not okP or not proxy then
    log.error(LOG, "cannot open the console proxy")
    return false, "proxy failed"
  end
  _proxy = proxy
  _seq, _scrammed, _lastGood, _lastLevel = 0, false, nil, nil
  _scramWhy, _scramFail, _scramToldAt, _scramAt, _readErr = nil, nil, nil, nil, nil
  _snap, _cols, _verdict, _sent = nil, nil, nil, nil
  _recover, _deadmanFails = nil, 0
  if fs and fs.exists and fs.exists(GUARD_STATE) then
    local okF, text = pcall(fs.readFile, GUARD_STATE)
    _recover = okF and type(text) == "string" and text or ""
  end

  _interval = tonumber(_cfg.pollInterval) or 1
  if _interval < 0.25 then _interval = 0.25 end
  arm()
  _running = true
  log.info(LOG, string.format("supervising %s (%s) every %.2fs",
    tostring(target.type), tostring(target.address):sub(1, 8), _interval))
  return true
end

function D.stop()
  if not _running then return true end
  -- Nobody would be left to put the agent's rods back.
  deadman(uptime(), true)
  if _timer and event and event.cancelTimer then pcall(event.cancelTimer, _timer) end
  _timer, _running = nil, false
  log.info(LOG, "stopped (reactor is NO LONGER SUPERVISED)")
  return true
end

function D.running() return _running and not stalled() end

--- Snapshot for `rbmk status` / diagnostics. `scrammed` is a SCRAM that a
--- path accepted; `scramFailed` is one still being tried, and `scramError`
--- what the last try said.
function D.state()
  return { running = _running, seq = _seq, scrammed = _scrammed,
           scramFailed = _scramFail ~= nil, scramError = _scramFail,
           scramWhy = _scramWhy, cfgBad = _cfgBad,
           level = _lastLevel, binding = _binding, snap = _snap }
end

return D
