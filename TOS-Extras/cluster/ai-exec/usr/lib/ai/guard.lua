-- SPDX-License-Identifier: GPL-3.0-or-later
-- Copyright (C) 2026 Discover! Interactive
-- ╔══════════════════════════════════════════════════════════════╗
-- ║  ai-exec's line to a reactor-guard                           ║
-- ║  Loaded by ai/exec.lua, which owns the verbs and the gate    ║
-- ╚══════════════════════════════════════════════════════════════╝
-- One reactor, one address (`guard` in /etc/ai-exec.cfg), the other half
-- of rbmk-control's reactor-guard service. This module asks and renews; it
-- decides nothing about rods. Three things live here:
--
--   ask()   a request that waits for its answer IN THE CALLER'S PROCESS
--   tick()  a timer: renews the level that was granted, asks how the
--           reactor is, and notices when nobody answers
--   file()  the AI_RES handler for this one address
--
-- A level is held only by renewing it. So everything that ends the agent
-- (`ai off`, a stopped service, a dead Master, a cut cable) ends the level
-- too, without anybody having to send anything.

local L = {}

local POLL = 10           -- seconds between looks at the guard
local TICK = 2
local ASK_TTL = 60        -- how long an unanswered request is remembered

local net, protocol, computer, event, log, notify, serial
local _addr, _timeout, _silence
local _say, _tell                     -- exec's transcript, and the model's results
local _asks, _seq = {}, 0             -- [nonce] = { op, at, answer }
local _status, _heard, _since = nil, nil, 0
local _sp = nil                       -- { id, level, by, expires, every, next }
local _ticket = nil                   -- what the next order has to carry
local _asking = nil                   -- until when an order may be on its way
local _gen, _genWhy = 0, nil          -- bumped by whatever ends the agent's hold, and what that was
local _out = nil                      -- the outage somebody has been told of
local _timer, _ticked, _nextPoll, _dropAt

local function short(a) return tostring(a):sub(1, 8) end

local function finite(v) return type(v) == "number" and v == v and v < math.huge and v > -math.huge end
local function number(v, places)
  if not finite(v) then return nil end
  local m = 10 ^ (places or 0)
  return math.floor(v * m + 0.5) / m
end
local function code(v) return type(v) == "string" and #v <= 32 and v:match("^[a-z][a-z0-9_]*$") or nil end
local function clean(v, max) return (tostring(v or ""):gsub("%c", " "):sub(1, max or 160)) end
local function percent(v) return finite(v) and string.format("%d%%", math.floor(v * 100 + 0.5)) or "?" end
local function long(s)
  return not finite(s) and "?" or s >= 120 and string.format("%d min", math.floor(s / 60 + 0.5)) or string.format("%ds", math.floor(s + 0.5))
end

-- ── In words, for the operator. The model gets the code. ───────────

local REFUSED = {
  scrammed    = "The reactor was scrammed. Whoever is there restarts rbmk-controld first.",
  ai_disabled = "The agent is switched off at the reactor (`rbmk guard on` there).",
  no_reading  = "The controller there has no fresh reading of the core.",
  not_running = "rbmk-controld is not running at the reactor.",
  not_ok      = "The controller there does not say OK, so no rod comes out.",
  no_setlevel = "No rods are chosen there: `rods` in /etc/reactor-guard.cfg.",
  bad_level   = "The guard did not take that for a level.",
  reverting   = "The rods are on their way back in already.",
  rate_limit  = "The last raise was too recent.",
  console_refused = "The console refused.",
  no_record   = "The disk at the reactor will not take a note of it, so no rod comes out.",
  stale       = "The reactor is not where this order thought it was. Ask again.",
}
local HELD = {
  level_max  = "that is the most this reactor allows",
  level_min  = "that is the least this reactor allows",
  rate_limit = "power goes up one step at a time",
}
local ENDED = {
  silent     = "the reactor had not heard from here",
  hold_max   = "it had stood for its longest time",
  off        = "the agent was switched off at the reactor",
  stopped    = "reactor-guard was stopped",
  controller = "rbmk-controld was stopped",
  restart    = "the reactor's machine restarted",
  scram      = "the reactor was scrammed",
  by_hand    = "somebody there put the rods in by hand",
  no_rods    = "no rod of that group is left",
}

-- ── Asking ─────────────────────────────────────────────────────────

local function send(nonce, op, fields)
  local payload = { op = op, nonce = nonce }
  for k, v in pairs(fields or {}) do payload[k] = v end
  local okS, sent, why = pcall(net.send, _addr,
    protocol.makePacket(protocol.TYPE.AI_REQ, payload, { to = _addr }))
  if not okS then return false, tostring(sent) end
  if sent == false then return false, tostring(why) end
  return true
end

local function newAsk(op)
  _seq = _seq + 1
  -- Lower case: a turn's nonce to the uplink is all capitals and digits.
  local nonce = "g" .. _seq .. "x" .. serial()
  local a = { op = op, at = computer.uptime() }
  _asks[nonce] = a
  return nonce, a
end

local function waitFor(pred, timeout)
  if net.waitFor then return net.waitFor(pred, timeout) end
  local deadline = computer.uptime() + timeout
  while not pred() do
    if computer.uptime() >= deadline then return false end
    if coroutine.isyieldable() then coroutine.yield() end
  end
  return true
end

--- `again`: send it again every so many seconds. Only for a request that
--- can be done twice.
local function ask(op, fields, again)
  local nonce, a = newAsk(op)
  local deadline = computer.uptime() + _timeout
  repeat
    local ok, why = send(nonce, op, fields)
    if not ok and not again then _asks[nonce] = nil; return nil, "send_failed: " .. clean(why, 60) end
    local left = deadline - computer.uptime()
    waitFor(function() return a.answer ~= nil end, again and math.min(again, left) or left)
  until a.answer or not again or computer.uptime() >= deadline
  _asks[nonce] = nil
  if not a.answer then return nil, "guard_timeout" end
  return a.answer
end

-- ── What comes back ────────────────────────────────────────────────

local function dropLevel(why, words)
  local sp = _sp
  if not sp then return end
  _sp = nil
  local msg = "The reactor level of " .. percent(sp.level) .. " is no longer held: " .. words
    .. ". The rods go back in by themselves."
  _say(msg); _tell("setpoint", "ended", why)
  log.info("ai-exec", msg)
  return msg
end

local function box(message, style)
  if notify and notify.post then
    pcall(notify.post, { from = "ai-exec", title = "Reactor", message = message, style = style, ttl = 600 })
  end
end

local function onStatus(p)
  if type(p.status) ~= "table" then return end
  _status = p.status
  _ticket = type(p.status.ticket) == "string" and p.status.ticket or nil
end

local function onRenew(p, a)
  if not (_sp and a.id == _sp.id) then return end
  if p.ok == true and finite(p.reverts_in) then
    _sp.expires = computer.uptime() + p.reverts_in
    return
  end
  --! Not while a new level is on its way: if the guard has taken that one,
  --! this only says that the old one ended, which was the idea. If it has
  --! not, the next renewal says so again.
  if _asking and computer.uptime() < _asking then return end
  local why = code(p.ended)
  local msg = dropLevel(why or "unknown", ENDED[why] or "the guard does not hold it any more")
  -- A SCRAM or a hand on the lever is news there; here nobody may be looking.
  if msg then box(msg, "warn") end
end

--- An AI_RES from the guard's address. Kernel context. Taken only as the
--- answer to something that was asked, once; anything else is nothing.
function L.file(p)
  if type(p) ~= "table" or p.op ~= "guard" or type(p.nonce) ~= "string" then return end
  local a = _asks[p.nonce]
  if not a or a.answer or p.asked ~= a.op then return end
  -- Without waiting, where TOS can (net.whenVerified): this is kernel context.
  local function take(verified)
    if _asks[p.nonce] ~= a or a.answer then return end     -- given up on meanwhile
    if not verified then
      local now = computer.uptime()
      if not _dropAt or now - _dropAt >= 60 then
        _dropAt = now
        log.warn("ai-exec", "an answer from the reactor guard " .. short(_addr) .. " was dropped: it could not prove who it is")
      end
      return
    end
    _heard = computer.uptime()
    a.answer = p
    if a.op == "guard_status" then onStatus(p) end
    if a.op == "renew" then onRenew(p, a) end
    if a.quiet then _asks[p.nonce] = nil end
  end
  if net.whenVerified then return net.whenVerified(_addr, take) end
  if net.verifyPeer then
    local okV, verified = pcall(net.verifyPeer, _addr)
    return take(okV and verified)
  end
  take(true)
end

-- ── The timer ──────────────────────────────────────────────────────

--- How the reactor's end is: "ok" | "warn" | "scram" as its controller
--- says, or "waiting" | "silent" | "no_controller" | "unknown".
local function state(now)
  local age = now - (_heard or _since)
  if age > _silence then return "silent" end
  if not _status then return "waiting" end
  if _status.controller ~= true then return "no_controller" end
  if _status.scram ~= "none" then return "scram" end
  return code(_status.level) or "unknown"
end

local function watch(now)
  local s = state(now)
  local bad = (s == "silent" or s == "no_controller") and s or nil
  if bad and not _out then
    local msg = bad == "silent"
      and "The reactor guard at " .. short(_addr) .. " does not answer. The reactor may have lost its interlocks: go and look at it."
      or "rbmk-controld is not running at the reactor " .. short(_addr) .. ". Nothing is watching the core: it has lost its interlocks."
    log.error("ai-exec", msg); _say(msg); box(msg, "danger")
    _out = bad
  elseif _out and not bad and s ~= "waiting" then
    local msg = "The reactor guard at " .. short(_addr) .. " answers again, and its controller is running."
    log.warn("ai-exec", msg); _say(msg); box(msg, "success")
    _out = nil
  end
end

--- Nothing here waits: what it sends, file() receives.
function L.tick()
  if not _addr then return end
  local now = computer.uptime()
  _ticked = now
  for nonce, a in pairs(_asks) do if now - a.at > ASK_TTL then _asks[nonce] = nil end end
  --! One renewal's time after the guard let go, not at that moment: if it
  --! is there, its answer to the next renewal says why it ended.
  if _sp and now >= _sp.expires + _sp.every then dropLevel("silent", "the guard has not answered") end
  if _sp and now >= _sp.next then
    _sp.next = now + _sp.every
    local nonce, a = newAsk("renew")
    a.quiet, a.id = true, _sp.id
    send(nonce, "renew", { id = _sp.id })
  end
  if now >= _nextPoll then
    _nextPoll = now + POLL
    local nonce, a = newAsk("guard_status")
    a.quiet = true
    send(nonce, "guard_status")
  end
  watch(now)
end

--- Stop renewing. The guard does the rest.
function L.forget()
  _gen, _genWhy = _gen + 1, "ai_disabled"
  if not _sp then return end
  return dropLevel("off", "the agent was switched off")
end

--- Would this level put rods in, as far as is known here? That is never
--- made to wait: not for the rate limit, and not for a person who has
--- another question open.
function L.lowers(level)
  local at = _sp and _sp.level or _status and state(computer.uptime()) ~= "silent" and _status.rods_lo or nil
  return finite(level) and finite(at) and level < at
end

-- ── The verbs ──────────────────────────────────────────────────────
-- Each returns data (numbers and codes: the model sees it) or nil, a code;
-- and then what to tell the operator.

local function view(now)
  local s, st = state(now), _status or {}
  local out = { state = s, age = _heard and number(now - _heard) or nil }
  if s == "silent" or s == "waiting" then return out end
  out.enabled, out.scram = st.enabled == true, code(st.scram)
  out.level = number(st.rods_now, 3)
  for _, k in ipairs({ "level_min", "level_max", "level_rate" }) do out[k] = number(st[k], 3) end
  for _, k in ipairs({ "raise_interval", "temp", "melt", "flux", "water" }) do out[k] = number(st[k]) end
  if type(st.setpoint) == "table" then
    out.setpoint = number(st.setpoint.level, 3)
    out.hold_in = number(st.setpoint.hold_in)
  end
  return out
end

local STATE_TEXT = {
  waiting = "no answer yet", silent = "NO ANSWER: the reactor may have lost its interlocks",
  no_controller = "the guard answers, but rbmk-controld is not running there",
}
local function words(v)
  if STATE_TEXT[v.state] then return STATE_TEXT[v.state] end
  local t = { "the controller says " .. tostring(v.state):upper() }
  if v.level then t[#t + 1] = "rods " .. percent(v.level) .. " out" end
  if v.setpoint then t[#t + 1] = "held at " .. percent(v.setpoint) .. " for " .. long(v.hold_in) .. " more" end
  if v.level_max then t[#t + 1] = "allowed " .. percent(v.level_min) .. " to " .. percent(v.level_max) end
  if v.temp then t[#t + 1] = string.format("hull %d C", v.temp) end
  if v.melt then t[#t + 1] = string.format("fuel at %d%% of melting", v.melt) end
  if not v.enabled then t[#t + 1] = "the agent is switched off there" end
  return table.concat(t, ", ")
end

local NO_ANSWER = "The reactor guard did not answer. "

function L.status()
  local a, err = ask("guard_status")
  if not a then return nil, err, NO_ANSWER .. "The reactor may have lost its interlocks: go and look at it." end
  local v = view(computer.uptime())
  return v, nil, "Reactor: " .. words(v) .. "."
end

local MEANWHILE = { ai_disabled = "The agent was switched off", scrammed = "A shutdown was asked for" }

function L.setpoint(level, by)
  local now = computer.uptime()
  if _asking and now < _asking then return nil, "busy", "Another level is on its way to the reactor." end
  local gen, a, err = _gen, nil, nil
  --! A time and not a flag: whoever asks can be stopped while they wait, and
  --! then nobody is left to take a flag down.
  _asking = now + 2 * _timeout + 1
  --! Twice: a Master that has just started has no ticket, and one whose last
  --! answer was lost has an old one. The refusal brings the right one.
  local okA, why = pcall(function()
    for _ = 1, 2 do
      a, err = ask("setpoint", { level = level, by = by, ticket = _ticket })
      if a and type(a.ticket) == "string" then _ticket = a.ticket end
      if not a or a.refused_by ~= "stale" or gen ~= _gen then return end
    end
  end)
  _asking = nil
  if not okA then error(why, 0) end
  --! `ai off` while this waited found nothing to let go of, and the level
  --! was then held for half an hour by an agent that was switched off.
  if gen ~= _gen then
    _sp = nil
    return nil, _genWhy, (MEANWHILE[_genWhy] or "ai-exec was stopped")
      .. " while this was on its way. Nobody renews it, so if the rods moved they go back in by themselves."
  end
  if not a then
    --! It may have been taken. Not knowing its id, nobody can renew it, and
    --! whatever stood before is not renewed either: both end by themselves.
    _sp = nil
    return nil, err, NO_ANSWER .. "Whatever it did, nobody renews it now, and the rods go back in by themselves."
  end
  if a.ok ~= true then
    local why = code(a.refused_by) or "unknown"
    local retry = number(a.retry_in)
    return nil, "guard_refused: " .. why .. (retry and (", retry in " .. string.format("%d", retry) .. "s") or ""),
      (REFUSED[why] or "The guard refused.") .. (retry and (" Again in " .. long(retry) .. ".") or "")
  end
  now = computer.uptime()
  local ttl = finite(a.reverts_in) and a.reverts_in > 0 and a.reverts_in or TICK
  _sp = { id = a.id, level = a.applied, by = by, expires = now + ttl, every = ttl / 3, next = now + ttl / 3 }
  _nextPoll = now                             -- show it in the next digest
  local held = code(a.clamped_by)
  return { requested = number(a.requested, 3), applied = number(a.applied, 3), clamped_by = held,
           hold_in = number(a.hold_in) },
    nil, "The rods go to " .. percent(a.applied) .. " out"
      .. (held and (", not " .. percent(a.requested) .. ": " .. (HELD[held] or held)) or "")
      .. ". They go back in when the agent is switched off or goes silent, and in " .. long(a.hold_in) .. " at the latest."
end

function L.scram(by)
  _sp, _gen, _genWhy = nil, _gen + 1, "scrammed"
  local a, err = ask("scram", { by = by }, 2)
  if not a then
    return nil, err, NO_ANSWER .. "The reactor may NOT be shut down: press AZ-5 there."
  end
  _nextPoll = computer.uptime()
  if a.ok ~= true then
    return nil, "scram_failed", "NO shutdown path took it (" .. clean(a.how) .. "). "
      .. (a.retried == true and "The controller there tries again on every poll. Go and look, or press AZ-5 at the console."
        or "rbmk-controld is not running there, so NOBODY tries again. Press AZ-5 at the console.")
  end
  return {}, nil, "The reactor accepted the shutdown (" .. clean(a.how) .. ")."
end

-- ── For the digest and `ai status`: what is known, without asking ──

function L.configured() return _addr ~= nil end

function L.digest() return _addr and view(computer.uptime()) or nil end

function L.summary()
  if not _addr then return nil end
  local now = computer.uptime()
  local v = view(now)
  return { address = _addr, state = v.state, setpoint = v.setpoint, text = words(v),
           heard_ago = _heard and number(now - _heard) or nil }
end

-- ── Lifecycle ──────────────────────────────────────────────────────

--! A service started from a shell loses its timers when that person logs
--! out. Without this one the level it holds would lapse (safely) and nobody
--! would notice a guard going quiet, so the service says it is not alive
--! and the supervisor starts it again.
function L.alive() return _addr == nil or computer.uptime() - _ticked < 5 * TICK end

function L.arm()
  if _timer and event.cancelTimer then pcall(event.cancelTimer, _timer) end
  _ticked, _nextPoll = computer.uptime(), 0
  _timer = event.interval(TICK, L.tick)
end

--- d: net, protocol, computer, event, log, notify, address, timeout,
--- silence, say(text), tell(verb, outcome, code), token().
function L.start(d)
  net, protocol, computer, event, log, notify = d.net, d.protocol, d.computer, d.event, d.log, d.notify
  serial, _say, _tell = d.token, d.say, d.tell
  _addr, _timeout, _silence = d.address, d.timeout, math.max(d.silence, 2 * POLL)
  _asks, _status, _heard, _sp, _out, _dropAt = {}, nil, nil, nil, nil, nil
  _ticket, _asking, _gen, _genWhy = nil, nil, _gen + 1, "stopped"
  _since = computer.uptime()
  L.arm()
end

function L.stop()
  if _timer and event and event.cancelTimer then pcall(event.cancelTimer, _timer) end
  _timer, _addr, _sp, _asks, _gen, _genWhy = nil, nil, nil, {}, _gen + 1, "stopped"
end

return L
