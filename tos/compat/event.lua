-- SPDX-License-Identifier: GPL-3.0-or-later
-- Copyright (C) 2026 Discover! Interactive
-- TOS OpenOS Compatibility - event API
-- Wraps TOS kernel.event to provide the OpenOS event interface.
-- OpenOS programs use require("event") for event handling.

local kEvent = require("kernel.event")
local computer = require("computer")

local event = {}

-- Track callback -> { [signal] = id, ... } for event.ignore() support.
--
-- OpenOS identifies a listener by the (NAME, CALLBACK) PAIR, not by the
-- callback alone — lib/core/full_event.lua matches
-- `handler.key == name and handler.callback == callback` in both listen
-- and ignore. This map used to be keyed on the callback only, one entry
-- deep, which broke the ordinary case of one handler serving several
-- signals two ways at once:
--   event.listen("touch", f); event.listen("drag", f)
--     -> the second call saw f already present and returned false without
--        registering, so `drag` silently never fired;
--   event.ignore("touch", f)
--     -> removed whatever single signal f was mapped to, which could be a
--        different one entirely.
-- (test_compat_event.lua)
local callbackMap = {}
setmetatable(callbackMap, { __mode = "k" })  -- Weak keys: allow GC of callbacks

-- #SEC C5/C14 — signals that must never be visible to a sandboxed program.
-- A program with the compat event API previously could `event.listen` for
-- `modem_message` (see every inbound packet in plaintext), `key_down`
-- (keystroke-log every other seat), `clipboard` (sniff pastes), or any
-- of the internal `tos_*` lifecycle events (spoof login completion or
-- shutdown). They are intercepted here before reaching kernel.event.on
-- so the kernel layer can keep its low-level callers (rc.d, panels) on
-- the same API without losing the filter.
local SENSITIVE_SIGNALS = {
  modem_message      = true,
  key_down           = true,
  key_up             = true,
  clipboard          = true,
  tos_login_complete = true,
  tos_logout         = true,
  tos_shutdown       = true,
  tos_seat_changed   = true,
  tos_shell_exited   = true,
}

-- Input the scheduler routes to one seat's foreground.
local ROUTED_INPUT = { key_down = true, key_up = true, clipboard = true }

local function isSensitive(name)
  return type(name) == "string" and SENSITIVE_SIGNALS[name] == true
end

--! #SEC — what event.push refuses is kernel.event.reservedSignal: the whole
--! tos_ namespace and everything the machine itself raises (input, modem,
--! hot-plug, screen_resized, OpenOS's interrupted). This route needs no
--! capability at all, and its own list missed tos_interrupt, tos_focus,
--! tos_monitor, component_added/removed, screen_resized and interrupted --
--! each acted on by the shell or an app on EVERY seat, because proc.tick
--! broadcasts non-input signals. One rule, shared with the sandbox's
--! computer.pushSignal. Pointer events (touch/drag/drop) stay LISTENABLE:
--! they are legitimate OpenOS GUI input for the program's own seat.
--! (test_compat_event.lua, test_sandbox_push.lua)
local function unpushable(name)
  local rule = kEvent.reservedSignal
  if type(rule) ~= "function" then return true end   -- no rule: refuse, never guess
  return rule(name)
end

--! A wait that is not in a process has nobody to yield to: it stops the
--! whole machine, so it may only be short. sandbox.lua's own ceiling.
local KERNEL_WAIT = 3

--! #SEC C5/M-2 — what a program may be handed: never a sensitive signal, by
--! name, by a pattern or by asking for anything at all, and not a hint that
--! one came either. Its own keys are the exception, in a process: the
--! scheduler delivers a key only to this seat's foreground, so it is the
--! program's. So is a packet on a port it opened itself.
local function mayHave(sig, routed, sandbox)
  if not isSensitive(sig[1]) then return true end
  if not routed then return false end
  return ROUTED_INPUT[sig[1]] == true
    or (sig[1] == "modem_message" and sandbox._hearsPort ~= nil
        and sandbox._hearsPort(sig[2], sig[4]))
end

--! Every wait in a process goes through the scheduler. Only a key and an
--! unnamed pull did: any other name read the machine's own queue, and
--! nothing else ran until it came. event.pull(25, "touch") on one seat froze
--! the other for 25 s and lost the line being typed there.
--! (test_compat_event_wait.lua)
local function nextSignal(filter, timeout)
  timeout = timeout or math.huge
  local proc = package.loaded["kernel.process"]
  local sandbox = package.loaded["kernel.sandbox"]
  local routed = proc and proc.inProcess and proc.inProcess()
    and sandbox and sandbox._safePullSignal and true or false
  if not routed then timeout = math.min(timeout, KERNEL_WAIT) end
  local deadline = computer.uptime() + timeout
  while true do
    local left = deadline - computer.uptime()
    if left < 0 then return nil end
    local sig
    if routed then sig = table.pack(sandbox._safePullSignal(left))
    else sig = table.pack(kEvent.pull(left)) end
    if sig[1] == nil then
      -- kEvent.pull also answers nil when a timer was due, with time left.
      if routed or computer.uptime() >= deadline then return nil end
    elseif mayHave(sig, routed, sandbox)
       and (not filter or filter(table.unpack(sig, 1, sig.n))) then
      return table.unpack(sig, 1, sig.n)
    end
  end
end

-- OpenOS's filter: the name is a pattern, and every further argument that is
-- not nil must equal the signal's.
local function plainFilter(name, ...)
  local want = table.pack(...)
  if name == nil and want.n == 0 then return nil end
  return function(...)
    local sig = table.pack(...)
    if name and not (type(sig[1]) == "string" and sig[1]:match(name)) then return false end
    for i = 1, want.n do
      if want[i] ~= nil and want[i] ~= sig[i + 1] then return false end
    end
    return true
  end
end

--- Pull a signal with optional timeout and filter.
-- OpenOS signature: event.pull([timeout: number], [name: string], ...) -> ...
-- If first arg is a number, it's timeout. If first arg is a string, it's filter name.
function event.pull(...)
  if type((...)) == "string" then return nextSignal(plainFilter(...)) end
  return nextSignal(plainFilter(select(2, ...)), (...))
end

--- Pull the first signal filter(...) says yes to: event.pullFiltered([timeout], filter).
function event.pullFiltered(...)
  local first, second = ...
  if type(first) == "function" then return nextSignal(first) end
  return nextSignal(second, first)
end

--- Pull the first signal any of the names match: event.pullMultiple([timeout], name, ...).
function event.pullMultiple(...)
  local names, timeout = table.pack(...), nil
  if type(names[1]) == "number" then
    timeout = names[1]
    names = table.pack(select(2, ...))
  end
  if names.n == 0 then return nextSignal(nil, timeout) end
  return nextSignal(function(sig)
    if type(sig) ~= "string" then return false end
    for i = 1, names.n do
      if names[i] ~= nil and sig:match(names[i]) then return true end
    end
    return false
  end, timeout)
end

--- Listen for a signal until the callback returns false or it is told to stop.
-- @return number|boolean: the listener's id, for event.cancel; false when refused
function event.listen(name, callback)
  -- #SEC C5: deny sandboxed code from subscribing to signals that would
  -- otherwise grant cross-process surveillance or boot-flow spoofing.
  if isSensitive(name) then return false, "signal '" .. tostring(name) .. "' is not available to user programs" end
  if type(name) ~= "string" or type(callback) ~= "function" then return false end
  -- Duplicate is a no-op only for the SAME signal (OpenOS behaviour); the
  -- same callback on another signal is a new, legitimate registration.
  local entries = callbackMap[callback]
  if entries and entries[name] then return false end
  local id = kEvent.on(name, function(...)
    if callback(...) == false then event.ignore(name, callback) end
  end, "compat:event")
  if not entries then entries = {}; callbackMap[callback] = entries end
  entries[name] = id
  return id
end

--- Remove a listener registered for (name, callback), matching OpenOS.
function event.ignore(name, callback)
  if type(name) ~= "string" or type(callback) ~= "function" then return false end
  local entries = callbackMap[callback]
  local id = entries and entries[name]
  if not id then return false end
  local removed = kEvent.off(name, id)
  entries[name] = nil
  if next(entries) == nil then callbackMap[callback] = nil end
  return removed or false
end

--- Register a one-shot listener.
function event.listenOnce(name, callback)
  -- #SEC C5: same denylist as event.listen.
  if isSensitive(name) then return false, "signal '" .. tostring(name) .. "' is not available to user programs" end
  kEvent.once(name, callback, "compat:event")
  return true
end

--- Call back every `interval` seconds, `times` times (once if not given,
--- math.huge for ever) or until the callback returns false.
-- @return number: Timer ID
function event.timer(interval, callback, times)
  local left, id = times or 1, nil
  id = kEvent.interval(interval, function()
    --! The last one is taken off before it is called, as OpenOS does: a
    --! callback that failed, or waited, was called again for ever.
    left = left - 1
    if left <= 0 then kEvent.cancelTimer(id) end
    if callback() == false then kEvent.cancelTimer(id) end
  end, "compat:timer")
  return id
end

--- Cancel a timer or a listener by id: the calling program's own.
function event.cancel(id)
  if type(id) ~= "number" or not kEvent.cancelOwn(id, "compat:") then return false end
  for callback, entries in pairs(callbackMap) do
    for name, held in pairs(entries) do
      if held == id then
        entries[name] = nil
        if next(entries) == nil then callbackMap[callback] = nil end
        return true
      end
    end
  end
  return true
end

--- Push an event into the queue.
function event.push(name, ...)
  -- #SEC C14: prevent sandboxed code from synthesizing kernel control
  -- signals (tos_login_complete, tos_shutdown, etc.). Permitting the push
  -- would let the kernel main loop honour an attacker-supplied token or
  -- shut the machine down at will. Pushing a regular signal still works.
  if isSensitive(name) or unpushable(name) then
    return false, "signal '" .. tostring(name) .. "' cannot be pushed by user programs"
  end
  kEvent.push(name, ...)
  return true
end

--- Get computer uptime
function event.uptime()
  return computer.uptime()
end

return event
