-- SPDX-License-Identifier: GPL-3.0-or-later
-- Copyright (C) 2026 Discover! Interactive
-- ╔══════════════════════════════════════╗
-- ║  TOS Kernel - Event System           ║
-- ╚══════════════════════════════════════╝

local computer = require("computer")

local event = {}

-- Registered listeners: signal_name -> { {callback, source}, ... }
local listeners = {}
-- One-shot timers: { deadline, callback, id }
local timers = {}
local timerNextID = 1

-- Timer-callback error accounting (#REV review finding #7). Callback
-- errors can't crash the pump and kernel.log may not be loaded at fire
-- time (boot order), so they used to vanish entirely — a chronically
-- crashing cron or net retry timer was invisible. Count them here and
-- flush into log.warn lazily on the next pull once the log resolves.
local timerErrPending, timerErrTotal = 0, 0
local timerErrLast, timerErrSource = nil, nil

local function noteTimerError(t, err)
  timerErrPending = timerErrPending + 1
  timerErrTotal = timerErrTotal + 1
  timerErrLast = tostring(err)
  timerErrSource = t and t.source or "unknown"
end

--- Timer-callback error vitals (for doctor/monitor).
-- @return number, string|nil, string|nil: total errors, last error, its source
function event.timerErrors()
  return timerErrTotal, timerErrLast, timerErrSource
end

-- Cached kernel.process ref. event loads before process at boot, so this
-- can't be a top-level require; resolve lazily and cache on first success
-- (retrying is cheap and only happens in the early-boot window). Saves a
-- pcall(require, ...) on every event.pull dispatch — the hottest loop in
-- the system.
local procModCache = nil
local function getProc()
  if not procModCache then
    local okP, m = pcall(require, "kernel.process")
    if okP then procModCache = m end
  end
  return procModCache
end

-- #SEC H31 — capture the registering process so the firing context
-- matches proc.signal/proc.kill expectations: event.on and the timers.
-- #SEC M-11 — return BOTH the registering PID and its spawn generation
-- so the dispatcher can detect PID reuse before re-entering the callback.
--! proc.caller, not proc.current: inside a callback no process is current,
--! so a timer set from a timer belonged to nobody. It outlived its program
--! and its user's logout. (test_compat_event_owner.lua)
local function captureRegPid()
  local procMod = getProc()
  if not procMod then return nil, nil end
  local pid
  if procMod.caller then
    pid = procMod.caller()
  else
    local cur = procMod.current and procMod.current()
    pid = cur and cur.pid
  end
  if not pid then return nil, nil end
  return pid, procMod.genOf and procMod.genOf(pid) or nil
end

-- The service whose code is running now, so that the Monitor can say whose a
-- timer is. Boot runs the services outside every process: they have no PID.
local service = nil

--- Run fn() as the service `name`: the listeners and timers it registers, and
--- those that they register later, are listed as that service's.
function event.asService(name, fn)
  local was = service
  service = name
  local r = table.pack(pcall(fn))
  service = was
  if not r[1] then error(r[2], 0) end
  return table.unpack(r, 2, r.n)
end

-- Call what an entry registered, as whoever registered it.
local function fire(entry, procMod, ...)
  local was = service
  service = entry.service
  local ok, err
  if procMod and procMod.withListener and entry.regPid then
    ok, err = pcall(procMod.withListener, entry.regPid, entry.callback, ...)
  else
    ok, err = pcall(entry.callback, ...)
  end
  service = was
  return ok, err
end

-- ============================================================
-- Listener management
-- ============================================================

--- Register a listener for a specific signal type
-- @param signal string: Signal name (e.g., "key_down", "modem_message")
-- @param callback function: Handler function(signal, ...)
-- @param source string: (optional) Identifier for who registered this
-- @return number: Listener ID for removal
function event.on(signal, callback, source)
  if not listeners[signal] then
    listeners[signal] = {}
  end
  -- #SEC H13 — record the registering process's PID so the dispatcher
  -- can re-enter the callback with the right caller context (proc.kill,
  -- proc.signal will see the registering PID, not nil-kernel).
  local regPid, regGen = captureRegPid()  -- #SEC M-11
  local entry = {
    callback = callback,
    source   = source or "unknown",
    id       = timerNextID,
    regPid   = regPid,
    regGen   = regGen,
    service  = service,
  }
  timerNextID = timerNextID + 1
  listeners[signal][#listeners[signal] + 1] = entry
  return entry.id
end

--- Register a one-time listener (auto-removes after firing)
function event.once(signal, callback, source)
  local id
  id = event.on(signal, function(...)
    event.off(signal, id)
    return callback(...)
  end, source)
  return id
end

--- Remove a listener by signal + id
function event.off(signal, id)
  if not listeners[signal] then return end
  for i, entry in ipairs(listeners[signal]) do
    if entry.id == id then
      table.remove(listeners[signal], i)
      return true
    end
  end
  return false
end

--- Remove all listeners registered by a source
function event.removeSource(source)
  for signal, list in pairs(listeners) do
    for i = #list, 1, -1 do
      if list[i].source == source then
        table.remove(list, i)
      end
    end
  end
end

--! #MEM/#SEC (pentest, Sep 2026) — drop every listener and timer a process
--! registered, once it is dead. The dispatcher already refused to RUN them
--! (the M-11 generation check), but nothing removed them, and each entry's
--! callback keeps its program's whole environment alive. compat.event
--! registers under "compat:event", which proc.kill's removeSource never
--! matched, and a natural exit called nothing at all -- so every run of a
--! program that listened and exited leaked that program for good, and a
--! user could run a two-line program in a loop until the heap was gone.
--! process.lua calls this on both death paths. (test_event_owner_purge.lua)
function event.purgeOwner(pid)
  if pid == nil then return 0 end
  local n = 0
  for signal, list in pairs(listeners) do
    for i = #list, 1, -1 do
      if list[i].regPid == pid then table.remove(list, i); n = n + 1 end
    end
    if #list == 0 then listeners[signal] = nil end
  end
  for i = #timers, 1, -1 do
    if timers[i].regPid == pid then table.remove(timers, i); n = n + 1 end
  end
  return n
end

-- ============================================================
-- Timer support
-- ============================================================


--- Schedule a callback after `delay` seconds
-- @return number: Timer ID
function event.timer(delay, callback, source)
  local id = timerNextID
  timerNextID = timerNextID + 1
  local regPid, regGen = captureRegPid()  -- #SEC M-11
  timers[#timers + 1] = {
    deadline = computer.uptime() + delay,
    callback = callback,
    source   = source or "unknown",
    id       = id,
    interval = nil,
    regPid   = regPid,
    regGen   = regGen,
    service  = service,
  }
  return id
end

--- Schedule a repeating callback
function event.interval(delay, callback, source)
  local id = timerNextID
  timerNextID = timerNextID + 1
  local regPid, regGen = captureRegPid()  -- #SEC M-11
  timers[#timers + 1] = {
    deadline = computer.uptime() + delay,
    callback = callback,
    source   = source or "unknown",
    id       = id,
    interval = delay,
    regPid   = regPid,
    regGen   = regGen,
    service  = service,
  }
  return id
end

--! #SEC — the ids are 1, 2, 3 ... for everybody, so a program must not be
--! able to name one that is not its own: compat.event.cancel took any, and
--! a guest could count through them and stop cron, the services and every
--! other user's programs. (test_compat_event_owner.lua)
--- Cancel the caller's own timer or listener by id, one registered under a
--- source that starts with `source`. False for anything else.
function event.cancelOwn(id, source)
  local pid = captureRegPid()
  local function take(list)
    for i, entry in ipairs(list) do
      if entry.id == id then
        if entry.regPid ~= pid or entry.source:sub(1, #source) ~= source then return false end
        table.remove(list, i)
        return true
      end
    end
  end
  local done = take(timers)
  if done ~= nil then return done end
  for _, list in pairs(listeners) do
    done = take(list)
    if done ~= nil then return done end
  end
  return false
end

--- Cancel a timer
function event.cancelTimer(id)
  for i, t in ipairs(timers) do
    if t.id == id then
      table.remove(timers, i)
      return true
    end
  end
  return false
end

--- Everything registered, for the Monitor and `ps`. Entries that are alike are
--- one, counted in `n`, so a hundred timers of one kind are one line:
---   { kind = "timer", source, pid, service, every (nil: once), due (seconds), n }
---   { kind = "listener", signal, source, pid, service, n }
--- What a process that has ended left behind is not in it.
function event.registered()
  local procMod = getProc()
  local out, seen = {}, {}
  local function add(e, kind, what, every)
    if e.regPid and e.regGen and procMod and procMod.genOf
       and procMod.genOf(e.regPid) ~= e.regGen then return end
    local key = table.concat({ kind, tostring(what), e.source, tostring(e.regPid),
      tostring(e.service) }, "\0")
    local r = seen[key]
    if not r then
      r = { kind = kind, source = e.source, pid = e.regPid, service = e.service, n = 0,
            signal = kind == "listener" and what or nil, every = every }
      seen[key] = r
      out[#out + 1] = r
    end
    r.n = r.n + 1
    if e.deadline then
      local due = math.max(0, e.deadline - computer.uptime())
      if not r.due or due < r.due then r.due = due end
    end
  end
  for _, t in ipairs(timers) do add(t, "timer", t.interval, t.interval) end
  for signal, list in pairs(listeners) do
    for _, e in ipairs(list) do add(e, "listener", signal) end
  end
  table.sort(out, function(a, b)
    if a.kind ~= b.kind then return a.kind == "timer" end
    return (a.signal or a.source) < (b.signal or b.source)
  end)
  return out
end

-- ============================================================
-- Signals a kernel wait took
-- ============================================================
--! A wait in kernel context runs inside a listener or a timer, with the kernel
--! loop stopped underneath it, and pumps event.pull. The listeners see what
--! that pops, but only the loop hands a signal to programs, and the wait threw
--! it away: whatever was typed while a service checked who was asking
--! (net.verifyPeer) was gone. A password typed as the cluster Master came back
--! arrived as its first letter, and `rbmk scram` could have too.
--! (test_keys_during_kernel_wait.lua)
local kept, keptHead, keptTail = {}, 1, 0
local KEPT_MAX = 256                -- as many as a process's own queue

--- For a wait that has no use for what it pulled: leave it for the kernel
--- loop. Not the network's packets. Their listeners have had them, and a
--- flood of them would be megabytes.
function event.keep(...)
  local name = ...
  if name == nil or name == "modem_message" or keptTail - keptHead + 1 >= KEPT_MAX then return end
  keptTail = keptTail + 1
  kept[keptTail] = table.pack(...)
end

--- The kernel loop's: the oldest signal kept, packed, or nil. Its listeners
--- have run, so it only has to be handed out.
function event.takeKept()
  local signal = kept[keptHead]
  if not signal then return nil end
  kept[keptHead] = nil
  keptHead = keptHead + 1
  --! The loop does not pull while there are any, and each may cost a turn of a
  --! program at work: 100 keys were 5 s without a pull, which is when
  --! OpenComputers stops the machine. So every eighth time the loop's pull is
  --! made here, and what comes goes behind the rest, packets too.
  --! (test_keys_during_kernel_wait.lua)
  if keptHead % 8 == 0 then
    local new = table.pack(event.pull(0))
    if new[1] ~= nil then
      keptTail = keptTail + 1
      kept[keptTail] = new
    end
  end
  return signal
end

-- ============================================================
-- Callbacks of a program that is in the middle of its work
-- ============================================================
--! A program whose time slice ended (proc.turn) did not choose where, and its
--! own listeners and timers never could run there: `for k in pairs(t)` with a
--! timer that fills t is a program that always worked. They wait until it
--! next yields by itself. (test_time_slices.lua)
local late = {}                     -- { entry, signal }, oldest first
local LATE_MAX = 64

local function midWork(entry)
  local procMod = entry.regPid and getProc()
  return procMod and procMod.midWork and procMod.midWork(entry.regPid)
end

-- ============================================================
-- Core event loop
-- ============================================================

-- #SEC H13 -- each listener fires under its registering PID context via
-- proc.withListener, so proc.signal/kill called from the callback see that
-- PID's tier (not nil-kernel).
local function dispatchOne(entry, ...)
  local procMod = getProc()
  if procMod and procMod.withListener and entry.regPid then
    -- #SEC M-11 -- skip if the registering process is gone or its PID
    -- was reused by a different spawn. Running the callback under the
    -- new occupant's principal is the cross-principal hazard.
    if entry.regGen ~= nil and procMod.genOf
       and procMod.genOf(entry.regPid) ~= entry.regGen then
      return false
    end
  end
  return fire(entry, procMod, ...)
end

local function runLate()
  local was = late
  late = {}
  for _, l in ipairs(was) do
    local entry, signal = l[1], l[2]
    if midWork(entry) then late[#late + 1] = l
    else
      for _, now in ipairs(listeners[signal[1]] or {}) do
        if now == entry then          -- not taken away meanwhile
          dispatchOne(entry, table.unpack(signal, 1, signal.n))
          break
        end
      end
    end
  end
end

--- Pull one event, dispatch to listeners, handle timers
-- @param timeout number: Max seconds to wait (default 0.5)
-- @return string, ...: The signal and its arguments
function event.pull(timeout)
  timeout = timeout or 0.5

  -- Lazy flush of accumulated timer-callback errors. Deliberately here
  -- rather than at fire time: no boot-order dependency on kernel.log,
  -- and a rapid-fire crashing timer produces one summarizing line per
  -- pull instead of a log flood.
  if timerErrPending > 0 then
    local lg = package.loaded and package.loaded["kernel.log"]
    if lg and lg.warn then
      pcall(lg.warn, "event", "timer callback errors: +" .. timerErrPending
        .. " (total " .. timerErrTotal .. "), last ["
        .. tostring(timerErrSource) .. "]: " .. tostring(timerErrLast))
      timerErrPending = 0
    end
  end

  -- Check timers first
  local now = computer.uptime()
  local nextDeadline = now + timeout

  local procMod = getProc()
  if late[1] then runLate() end
  --! Two passes, never one. A callback may add or cancel timers, and
  --! `timers` is a plain array: cancelling an EARLIER entry shifts every
  --! later one down by an index. The old single reverse walk removed the
  --! fired one-shot by index AFTER its callback ran, so a callback that
  --! cancelled an older timer left itself in the array one slot lower
  --! (fired again -- same pass, then every pass) and the index removal
  --! deleted a different, already-processed timer instead.
  --! (test_event_timer_reentry.lua)
  -- Pass 1: collect what is due; nothing here can mutate the array.
  local due = nil
  for i = 1, #timers do
    local t = timers[i]
    if now >= t.deadline then
      if not midWork(t) then
        due = due or {}
        due[#due + 1] = t
      end
    elseif t.deadline < nextDeadline then
      nextDeadline = t.deadline
    end
  end
  -- Pass 2: settle each due timer's bookkeeping BY IDENTITY and BEFORE
  -- its callback runs, so whatever the callback does to the array is
  -- already safe. A timer cancelled by an earlier callback in this same
  -- pass is simply no longer found, and does not fire.
  if due then
    for _, t in ipairs(due) do
      local idx = nil
      for i = 1, #timers do
        if timers[i] == t then idx = i; break end
      end
      if idx then
        -- #SEC M-11 — if the registering process has died or its PID was
        -- reused by a different spawn (generation mismatch), the timer is
        -- stale: drop it WITHOUT firing, so its callback never runs under
        -- a wrong/new principal.
        local stale = t.regPid ~= nil and t.regGen ~= nil and procMod
          and procMod.genOf and (procMod.genOf(t.regPid) ~= t.regGen)
        if stale or not t.interval then
          table.remove(timers, idx)
        else
          t.deadline = now + t.interval
          -- The rescheduled deadline bounds this pull's wait too;
          -- otherwise a 0.1 s interval waited the full default 0.5 s.
          if t.deadline < nextDeadline then nextDeadline = t.deadline end
        end
        if not stale then
          -- #SEC H31 — fire timer under registering PID's context so
          -- proc.signal/kill called from the callback see that PID's
          -- tier rather than kernel's.
          local ok, err = fire(t, procMod)
          -- Don't crash the pump — but don't lose it either: count it
          -- and let the next pull flush into the log (see above).
          if not ok then noteTimerError(t, err) end
        end
      end
    end
  end

  -- Calculate remaining wait time
  local waitTime = math.max(0, math.min(timeout, nextDeadline - computer.uptime()))

  -- Pull signal from OC
  local signal = table.pack(computer.pullSignal(waitTime))

  if signal[1] then
    -- Dispatch to specific listeners (snapshot the list so that event.off
    -- calls from one-shot listeners don't skip entries during iteration).
    local stype = signal[1]
    if listeners[stype] then
      local snapshot = {table.unpack(listeners[stype])}
      for _, entry in ipairs(snapshot) do
        if not midWork(entry) then
          dispatchOne(entry, table.unpack(signal, 1, signal.n))
        elseif #late < LATE_MAX then late[#late + 1] = { entry, signal } end
      end
    end
  end

  return table.unpack(signal, 1, signal.n)
end

--- Pull a specific signal type, with timeout
function event.pullFiltered(filter, timeout)
  local deadline = computer.uptime() + (timeout or math.huge)
  while true do
    local remaining = deadline - computer.uptime()
    if remaining <= 0 then return nil end
    local sig = table.pack(event.pull(remaining))
    if sig[1] and (not filter or filter(table.unpack(sig, 1, sig.n))) then
      return table.unpack(sig, 1, sig.n)
    end
  end
end

--! #SEC — signals only the machine or the kernel may raise. User code
--! reaches the queue two ways -- the sandbox's computer.pushSignal (the
--! `component` cap) and compat.event.push (no cap at all: `compat.` is a free
--! require prefix) -- and each kept its own denylist. Both missed signals
--! that trusted code acts on, and proc.tick hands a non-input signal to
--! EVERY process, so one push reached every seat:
--!   tos_interrupt / tos_monitor / tos_focus  wiped each shell's command
--!       line, opened the Monitor, yanked the program tab -- on all seats
--!   component_removed <mounted fs addr>       every admin/root shell
--!       unmounted that disk (fs.mounts() shows any program the address)
--!   component_added <addr> "eeprom"           answered root's `flash` wait
--!   interrupted                               `write`, PaneUI, the RBMK
--!       panel and the CLI prompt all take it as "quit"
--!   screen_resized                            relayout on every seat
--! One rule, in one place, used by both routes: the whole `tos_` namespace
--! (the kernel's; a control signal added later is covered already), plus
--! everything OpenComputers itself generates for hardware -- input, the
--! modem, component hot-plug, screen size, OpenOS's interrupt. Custom
--! signals a program invents still push. (test_sandbox_push.lua)
local MACHINE_SIGNALS = {
  key_down = true, key_up = true, clipboard = true,
  touch = true, drag = true, drop = true, scroll = true, walk = true,
  modem_message = true,
  component_added = true, component_removed = true,
  component_available = true, component_unavailable = true,
  screen_resized = true, interrupted = true,
}
function event.reservedSignal(name)
  if type(name) ~= "string" then return false end
  return MACHINE_SIGNALS[name] == true or name:sub(1, 4) == "tos_"
end

--- Push a custom signal into the OC event queue (wraps computer.pushSignal)
-- Used by the shell to emit tos_logout, tos_shutdown, etc.
function event.push(...)
  computer.pushSignal(...)
end

return event
