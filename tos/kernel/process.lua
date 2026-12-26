-- SPDX-License-Identifier: GPL-3.0-or-later
-- Copyright (C) 2026 Discover! Interactive
-- TOS Kernel - Process Manager
-- Cooperative multitasking with foreground/background

local computer = require("computer")
local proc = {}

local STATE = {
  RUNNING  = "running",
  READY    = "ready",
  SLEEPING = "sleeping",
  TSR      = "tsr",
  DEAD     = "dead",
}

local processes = {}
local pidCounter = 0
-- #SEC M-11 — monotonic spawn generation. PIDs are reused once a process
-- is reaped; a stale event listener that captured a now-dead PID would
-- otherwise run under whatever NEW process later claims that PID. Each
-- spawn gets a unique, never-reused generation token so the event
-- dispatcher can detect "this PID is no longer the process that
-- registered me" and refuse to run the callback.
local genCounter = 0
local currentPID = nil
local foregroundPID = nil

-- Per-display foreground mapping: display index → PID.
-- When a keyboard event arrives from display N, we deliver it to
-- displayForeground[N] instead of the global foregroundPID.
-- Falls back to foregroundPID if unmapped.
local displayForeground = {}

-- Input signals that only go to foreground process
local INPUT_SIGNALS = {
  key_down = true, key_up = true, clipboard = true,
  touch = true, drag = true, drop = true, scroll = true,
}

-- ============================================================
-- Held-key state, per keyboard (compat.keyboard.isKeyDown)
-- ============================================================
--! #SEC (AUDIT 5, H-03) — OpenComputers' keyboard component has NO
--! isKeyDown method: it only emits key_down / key_up. OpenOS tracks held
--! keys in software from those signals, and compat.keyboard called
--! component.keyboard.isKeyDown -- which raised on every machine that HAS a
--! keyboard (isAltDown/isControlDown/isShiftDown with it; OpenOS's own
--! Ctrl-C test is isControlDown()), and would have answered for the
--! PRIMARY keyboard, another seat's on a multi-seat box.
--!
--! Tracked HERE because proc.tick is the one place that sees every input
--! signal from boot on, in kernel context: no listener to register, none
--! that dies with whichever program happened to load compat first.
--! Per keyboard ADDRESS, so compat.keyboard can answer for the caller's
--! seat only. A key_up that never arrives (hold a key, close the screen
--! GUI, release it elsewhere) would wedge a key down forever, so a
--! keyboard idle for KEY_STALE seconds reads as all-released -- the same
--! rule, for the same reason, as shell.keys' modifier state.
--! (test_compat_keyboard.lua)
local KEY_STALE     = 15
local MAX_KEYBOARDS = 16
local keyState = {}   -- keyboard address -> { codes = {}, chars = {}, at = uptime }
local keyboardCount = 0

local function trackKey(sigType, kb, ch, code)
  if type(kb) ~= "string" then return end
  local st = keyState[kb]
  if not st then
    if keyboardCount >= MAX_KEYBOARDS then keyState, keyboardCount = {}, 0 end
    st = { codes = {}, chars = {}, at = 0 }
    keyState[kb] = st
    keyboardCount = keyboardCount + 1
  end
  local now = computer.uptime()
  if st.at > 0 and now - st.at > KEY_STALE then st.codes, st.chars = {}, {} end
  st.at = now
  local down = (sigType == "key_down") or nil
  if type(code) == "number" then st.codes[code] = down end
  if type(ch) == "number" and ch > 0 then st.chars[ch] = down end
end

--- Is `charOrCode` held on any of `keyboards` (a list of addresses)? With
--- no list, on any keyboard at all -- the caller could not be placed on a
--- seat (kernel, boot, a seatless daemon), which on a one-seat machine is
--- the same answer. A string asks by character, a number by scancode, as
--- OpenOS's keyboard.isKeyDown does.
function proc.keyDown(charOrCode, keyboards)
  local want, byChar
  if type(charOrCode) == "number" then
    want = charOrCode
  elseif type(charOrCode) == "string" and charOrCode ~= "" then
    local okC, cp = pcall(utf8.codepoint, charOrCode, 1)
    if not okC then return false end
    want, byChar = cp, true
  else
    return false
  end
  local now = computer.uptime()
  local function held(st)
    if not st or (st.at > 0 and now - st.at > KEY_STALE) then return false end
    return (byChar and st.chars or st.codes)[want] == true
  end
  if type(keyboards) == "table" then
    for _, kb in ipairs(keyboards) do
      if held(keyState[kb]) then return true end
    end
    return false
  end
  for _, st in pairs(keyState) do
    if held(st) then return true end
  end
  return false
end
proc.KEY_STALE = KEY_STALE

-- Screen module reference (lazy-loaded to avoid circular deps at boot)
local screenMod = nil
local function getScreen()
  if screenMod == nil then
    local ok, mod = pcall(require, "kernel.screen")
    screenMod = ok and mod or false
  end
  return screenMod or nil
end

-- ============================================================
-- Runnable-PID cache
-- ============================================================
-- proc.tick used to rebuild and re-sort the full PID list every call.
-- With a couple of processes that's cheap; with a dozen TSR + service
-- processes (rc.d entries, cron, fileshare, chatrelay, plus the shell)
-- it adds up to noticeable per-tick overhead since the table.sort
-- comparator does a property lookup per comparison.
--
-- Cache strategy: maintain a sorted list of non-DEAD PIDs, invalidate
-- via a single boolean (`runnableDirty`) on spawn / kill / mid-tick
-- death. Rebuild only when dirty. Priority changes are rare and would
-- need an explicit setPriority that flips the bit; for now there's no
-- such API, so the cache is correct as long as priority is set at
-- spawn time and never mutated.

local runnableCache = nil
local runnableDirty = true

local function invalidateRunnable() runnableDirty = true end

-- #SEC H13 — listener-dispatch context. When the kernel's main loop
-- pulls a signal and fires user-registered listeners, currentPID is nil
-- (no process is "running" the callback). The old behaviour was to
-- treat nil currentPID as kernel-initiated and skip every permission
-- check — but listener callbacks are registrable by ANY process via
-- compat.event.listen, so an attacker could `proc.signal(anyPid,
-- "key_down", ...)` from a callback to inject keystrokes into another
-- user's foreground process.
--
-- We expose a tri-state for the callers of proc.signal / proc.kill /
-- proc.goTSR:
--   nil           — true kernel-initiated (boot path, scheduler)
--   listenerPID   — a listener callback; uses the registering process's
--                   privileges, not kernel's
--   <real pid>    — normal process context (currentPID)
--
-- The event dispatcher in kernel.event.pull is responsible for setting
-- listenerPID via proc.withListener(pid, fn) before invoking each
-- callback. Code paths that aren't dispatcher-wrapped fall back to
-- currentPID == nil, which kill/signal treat as "no caller" and deny
-- (fail closed — every legitimate kernel path carries a PID).
local listenerPID = nil

function proc.withListener(pid, fn, ...)
  -- Run `fn` with listenerPID bound. Always clears on exit, even on
  -- error, so a buggy listener can't leave the binding "stuck".
  local prev = listenerPID
  listenerPID = pid
  local ok, a, b, c, d = pcall(fn, ...)
  listenerPID = prev
  if not ok then error(a, 0) end
  return a, b, c, d
end

--! For work that must outlive whoever asked for it. Whatever is registered
--! or spawned while `currentPID` is set belongs to that process and goes
--! with it, so a service started from a shell died at logout. Kernel-side
--! code only: it takes on the kernel's standing, as at boot.
--- Run fn(...) outside every process, as boot runs things: the timers,
--- listeners and children it makes belong to nobody and outlive the caller.
--- Returns what fn returns; an error in fn is raised here.
function proc.detached(fn, ...)
  local pid, lpid = currentPID, listenerPID
  currentPID, listenerPID = nil, nil
  local r = table.pack(pcall(fn, ...))
  currentPID, listenerPID = pid, lpid
  if not r[1] then error(r[2], 0) end
  return table.unpack(r, 2, r.n)
end

-- #SEC M-11 — current spawn-generation token for `pid`, or nil if no
-- process currently holds that PID. The event dispatcher captures this at
-- listener-registration time and re-checks it before re-entering the
-- callback, so a listener whose registering process has died (and whose
-- PID may have been reused by a different principal) is not run.
function proc.genOf(pid)
  local p = processes[pid]
  return p and p.gen or nil
end

--- Returns the PID that should be charged with the current call, or
--- nil if the call is truly kernel-initiated (scheduler).
local function effectiveCallerPID()
  if currentPID then return currentPID end
  if listenerPID then return listenerPID end
  return nil
end

--- The PID the current call is charged to: the running process, or the one
--- whose timer or listener is being called. Nil for the kernel itself.
function proc.caller() return effectiveCallerPID() end

local function rebuildRunnable()
  local pids = {}
  for pid, p in pairs(processes) do
    if p.state ~= STATE.DEAD then pids[#pids + 1] = pid end
  end
  -- Cache priority during sort so the comparator doesn't do a table
  -- lookup on every comparison (sort is O(n log n) on the comparator).
  local prio = {}
  for _, pid in ipairs(pids) do prio[pid] = processes[pid].priority or 5 end
  table.sort(pids, function(a, b) return prio[a] < prio[b] end)
  runnableCache = pids
  runnableDirty = false
end

-- ============================================================
-- Process creation
-- ============================================================

-- Accept both list-form { "modem_message", "tos_mail" } and set-form
-- { modem_message = true } interest declarations; nil/invalid → nil
-- (= interested in everything, the safe default).
local function buildInterestSet(decl)
  if type(decl) ~= "table" then return nil end
  local set = {}
  local any = false
  for k, v in pairs(decl) do
    if type(k) == "number" and type(v) == "string" then
      set[v] = true; any = true
    elseif type(k) == "string" and v == true then
      set[k] = true; any = true
    end
  end
  return any and set or nil
end

function proc.spawn(name, func, opts)
  opts = opts or {}
  -- #SEC M24 — walk past any PID that's still recorded (defence
  -- against latent counter wrap or a manual `pidCounter = N` from a
  -- debug-tier caller). In practice pidCounter is monotonic and this
  -- loop runs zero times; on the rare day someone does shenanigans
  -- we still won't reuse a live PID.
  repeat
    pidCounter = pidCounter + 1
  until processes[pidCounter] == nil
  local pid = pidCounter
  genCounter = genCounter + 1
  local gen = genCounter  -- #SEC M-11 — unique per-spawn token
  local co = coroutine.create(func)

  -- Identity inheritance from parent (phase 4).
  -- A child cannot gain caps its parent lacked — intersection only.
  local parentProc = currentPID and processes[currentPID] or nil
  local inherit = (opts.inherit ~= false)

  local principal = opts.principal
  local token     = opts.token
  local cwd       = opts.cwd
  local stdin     = opts.stdin
  local stdout    = opts.stdout
  local stderr    = opts.stderr
  local display   = opts.display

  if inherit and parentProc then
    principal = principal or parentProc.principal
    token     = token     or parentProc.token
    cwd       = cwd       or parentProc.cwd
    stdin     = stdin     or parentProc.stdin
    stdout    = stdout    or parentProc.stdout
    stderr    = stderr    or parentProc.stderr
    display   = display   or parentProc.display
  end

  -- Capability intersection. Start from parent caps (or full when we are
  -- the root process) and remove anything the caller didn't request. A
  -- child never gains a cap its parent lacks.
  -- #SEC M23 — when parent exists but has nil caps, treat that as an
  -- empty set: a process with no declared caps should not be a source
  -- of caps for its children. The previous code skipped the intersection
  -- step in that case, so an `opts.caps = { component = true }` request
  -- from a capless parent yielded a child WITH component cap.
  local caps = {}
  if opts.caps then
    for k, v in pairs(opts.caps) do caps[k] = v end
  elseif inherit and parentProc and parentProc.caps then
    for k, v in pairs(parentProc.caps) do caps[k] = v end
  end
  if inherit and parentProc then
    local parentCaps = parentProc.caps or {}
    for k in pairs(caps) do
      if not parentCaps[k] then caps[k] = nil end
    end
  end

  processes[pid] = {
    pid       = pid,
    gen       = gen,  -- #SEC M-11
    name      = name or ("proc_" .. pid),
    coroutine = co,
    state     = STATE.READY,
    tsr       = opts.tsr or false,
    priority  = opts.priority or 5,
    source    = opts.source or "user",
    created   = computer.uptime(),
    lastRun   = 0,
    cpuTime   = 0,
    -- #REV review finding #9 — optional signal-type interests. nil =
    -- wake on every broadcast signal (the default; nothing changes for
    -- processes that don't declare). A set means: do NOT burn a resume
    -- on a non-input broadcast signal whose type isn't in the set (a
    -- modem flood used to cost one resume per live process per packet).
    -- Directed wakes are never filtered: queued proc.signal deliveries
    -- and foreground input always resume the process.
    signalInterest = buildInterestSet(opts.signalInterest),
    -- Background lifecycle (multitasking pass). nil = the historical
    -- behaviour: a backgrounded process is resumed every tick, exactly
    -- as it always was. Services, shells and daemons leave this unset.
    -- Only full-screen PROGRAMS declare one; see proc.bgShouldResume.
    background = opts.background,
    bgSince    = nil,   -- uptime when it lost the foreground
    bgTicks    = 0,     -- background resumes considered (drives the divisor)
    -- Signal queue implemented as a ring via head/tail pointers so
    -- enqueue/dequeue are both O(1). table.remove(t, 1) would be O(n)
    -- and with 256-entry queues × many processes this dominated the
    -- scheduler on busy seats.
    signals   = {},
    sigHead   = 1,   -- index of next signal to deliver
    sigTail   = 0,   -- index of last enqueued signal (0 = empty)
    --! Begun like a slice of work: with nothing, and this tick's signal kept
    --! for its first wait. A coroutine's first resume is its function's
    --! arguments, where no program looks for a key. (test_coop_yield.lua)
    _coopYield = true,
    env       = {},
    parent    = currentPID,

    -- Phase 4 identity fields
    principal = principal,
    token     = token,
    caps      = caps,
    cwd       = cwd or "/",
    stdin     = stdin,
    stdout    = stdout,
    stderr    = stderr,
    display   = display,
  }
  invalidateRunnable()  -- new process changes the runnable set
  return pid
end

-- ── Cooperative mid-work yield (#REV multi-seat freeze) ─────
-- TOS is a cooperative scheduler: a command that runs to completion in
-- one resume freezes every OTHER seat for its whole duration (and
-- after 5 seconds OpenComputers ends it). Long loops call this every
-- iteration; it only actually yields once the current resume has been
-- running longer than one slice, so the cost of calling it eagerly is
-- a table lookup + uptime compare. The scheduler resumes a
-- cooperatively-yielded process with NOTHING and leaves its signal
-- queue untouched — typed-ahead keys stay queued for the shell's real
-- event loop instead of being eaten by the command's yield point.
local COOP_SLICE = 0.05   -- ~one MC tick of work per slice

-- "Can the current coroutine yield?" — `coroutine.isyieldable` is Lua 5.3+,
-- so on a Lua 5.2 architecture it's nil and a bare check would make
-- yieldCooperative a permanent no-op. TOS already refuses to boot on 5.2
-- (the arch guard in /init.lua), so this is defence-in-depth: fall back to
-- the 5.2-available `coroutine.running()` (returns co, isMain) — yieldable
-- iff we're in a non-main coroutine.
local function canYield()
  if coroutine.isyieldable then return coroutine.isyieldable() end
  local co, isMain = coroutine.running()
  -- 5.2: (co, isMain). 5.1: running() returns nil on the main thread.
  if isMain == true then return false end
  return co ~= nil
end

--! Outside a process there is nothing to slice and nobody to keep the
--! signal queue: a yield there is the host's, and it hands back a queued
--! signal nothing dispatches (see proc.inProcess). So this stays a no-op
--! unless whoever runs long work there has said how to pause and keep what
--! arrives. Only the boot battery does (kernel.selftest).
local kernelSlice = nil
function proc.setKernelSlice(fn) kernelSlice = fn end

function proc.yieldCooperative()
  local p = currentPID and processes[currentPID]
  if not p then return kernelSlice ~= nil and canYield() and kernelSlice() or false end
  if not canYield() then return false end
  if computer.uptime() - (p._resumeStart or 0) < COOP_SLICE then return false end
  p._coopYield, p._pausedTo = true, nil
  coroutine.yield()
  return true
end

-- Exposed for the regression test (drives the 5.2 fallback with isyieldable
-- temporarily nil'd).
proc._canYield = canYield

-- ── A program's time slices (kernel.instrument) ─────────────
-- A program has countdowns in its loops, put there as it was loaded, and
-- calls this when one runs out. It is yieldCooperative for code that never
-- asked to yield, so it is more careful about where:
--   * never inside a listener or timer callback: the kernel's loop runs
--     those, and it is the loop that would stop;
--   * never where Lua cannot (a sort's comparison, a gsub's function);
--   * inside a coroutine of the program's own only when the sandbox's resume
--     is what runs it. That one knows TURN and hands it outward; to any
--     other it would look like a value the program had yielded.
-- The program meets nothing new while it is set aside: its keys and signals
-- stay queued, and the event loop keeps its timers and listeners back
-- (p.midWork), as when it held the machine until it was done.
local TURN = {}
local LET_BY = 8          -- signals of others' keys between two slices (proc.tick)
local carrying = nil      -- the coroutine the sandbox's resume is running

function proc.turn()
  local p = currentPID and processes[currentPID]
  if p and p.stops == 2 and not listenerPID then error("interrupted", 0) end   -- proc.interrupt
  if not p or listenerPID or computer.uptime() - (p._resumeStart or 0) < COOP_SLICE
     or not canYield() then return false end
  local co = coroutine.running()
  if co ~= p.coroutine then
    if co ~= carrying then return false end
    coroutine.yield(TURN)
    return true
  end
  p._coopYield, p._pausedTo, p.midWork = true, nil, true
  p.slices = (p.slices or 0) + 1
  -- ^C ends the program here, as it does one that waits (proc.asProgram).
  local waits = p.programWaits
  p.programWaits = true
  coroutine.yield()
  p.programWaits, p.midWork = waits, nil
  if p.stopProgram then
    p.stopProgram = nil
    error("interrupted", 0)
  end
  return true
end

local function carry(before, co, ok, first, ...)
  carrying = before
  if ok and first == TURN and coroutine.status(co) == "suspended" then
    proc.turn()
    before, carrying = carrying, co
    return carry(before, co, coroutine.resume(co))
  end
  return ok, first, ...
end

--- coroutine.resume for programs: the same, but a program's time slice may
--- end inside the coroutine.
function proc.resume(co, ...)
  local before = carrying
  carrying = co
  return carry(before, co, coroutine.resume(co, ...))
end

--- Is this process set aside in the middle of its work, not at a yield of
--- its own?
function proc.midWork(pid)
  local p = processes[pid]
  return p ~= nil and p.midWork == true
end

--- True only while a PROCESS's own coroutine is running (resumed by
--- proc.tick), i.e. when a plain coroutine.yield() hands control back to
--- the scheduler.
--!
--! Not the same question as coroutine.isyieldable(), and on real hardware
--! the two disagree. OpenComputers runs the whole kernel inside
--! machine.lua's coroutine, so isyieldable() is TRUE in kernel context as
--! well -- the boot battery measured it (92-term, 2026-09-25). A yield
--! there goes to the HOST, which resumes the kernel with the next queued
--! signal: nothing dispatches it, and a caller that ignores the yield's
--! return value has thrown it away. Code that means "am I in a process?"
--! must ask this. (test_inprocess_waitfor.lua)
function proc.inProcess()
  return currentPID ~= nil and processes[currentPID] ~= nil and canYield()
end

--- Wait `seconds` without taking anyone's signals: every resume is a
--- cooperative one, so nothing is delivered to us mid-wait, and whatever
--- arrives stays queued for this process's next ordinary yield (see the
--- coop-resume branch in proc.tick). For short pauses in the middle of
--- other work -- audio's gaps between tones -- where proc.sleep would
--- swallow a keystroke. False (and no wait) outside a process; the caller
--- decides what to do there.
---
--- pause(0) is one turn of the kernel's loop and no rest at all. To wait
--- for something in a loop give it a time, or the machine never rests.
---
--- False too when ^C^C ended it: a loop that pauses for something to happen
--- gives up then (proc.waitTurn).
function proc.pause(seconds)
  local p = currentPID and processes[currentPID]
  if not p or not canYield() then return false end
  local deadline = computer.uptime() + (tonumber(seconds) or 0)
  repeat
    p._coopYield, p._pausedTo = true, deadline
    if proc.waitTurn() then return false end
  until computer.uptime() >= deadline
  return true
end

--- Has ^C^C asked for the end of what this process runs, and not been heard
--- yet? For long work in a service's handler, which waits for nothing.
function proc.stopAsked()
  local p = currentPID and processes[currentPID]
  return p ~= nil and p.stopProgram == true
end

--- One yield of a wait in kernel code that ^C^C may end: true when it did,
--- then what the yield returned. The wait gives up as at the end of its time.
--! Those waits run inside the shell, for a command of its own (`net scan`) or
--! for a service a program asked (`foreman train`, `ai`), and the scheduler
--! took them for the shell itself: two ^C at a machine that did not answer
--! logged the user out, with what was open in the other tabs.
--! (test_interrupt.lua)
function proc.waitTurn()
  local p = currentPID and processes[currentPID]
  if not p then return false, coroutine.yield() end
  local around = p.programWaits
  p.programWaits = true
  local sig = table.pack(coroutine.yield())
  p.programWaits = around
  local stop = p.stopProgram == true
  -- With a program around it, that one is to hear it as well (asProgram).
  if stop and not around then p.stopProgram = nil end
  return stop, table.unpack(sig, 1, sig.n)
end

--- Declare (or clear, with nil) the CALLING process's signal interests
--- at runtime — same forms as opts.signalInterest at spawn. Self-service
--- only: a process may narrow its own wakes, never another's.
function proc.setSignalInterest(decl)
  local p = currentPID and processes[currentPID]
  if not p then return false, "no current process" end
  p.signalInterest = buildInterestSet(decl)
  return true
end

-- Return the session (principal) of the currently-running process, or
-- nil if none. Wired into securefs.sessionOf() in phase 1 so permission
-- checks follow the process's identity, not a global.
function proc.currentSession()
  local p = proc.current()
  return p and p.principal or nil
end

-- Return the token of the currently-running process.
function proc.currentToken()
  local p = proc.current()
  return p and p.token or nil
end

function proc.current()
  return currentPID and processes[currentPID] or nil
end

function proc.get(pid) return processes[pid] end

function proc.list()
  local result = {}
  for pid, p in pairs(processes) do
    if p.state ~= STATE.DEAD then
      result[#result + 1] = {
        pid = p.pid, name = p.name, state = p.state,
        tsr = p.tsr, priority = p.priority,
        cpuTime = p.cpuTime, source = p.source,
        parent = p.parent,
        -- Phase 4 identity fields
        user = p.principal and p.principal.user or nil,
        -- A COPY of the capability set, for `ps -v`: the live table stays
        -- the kernel's. (test_ps_owner.lua)
        caps = (function()
          if type(p.caps) ~= "table" then return nil end
          local c = {}
          for k, v in pairs(p.caps) do c[k] = v end
          return c
        end)(),
        cwd  = p.cwd,
        display = p.display,
        sigDropped = p.sigDropped or 0,
      }
    end
  end
  table.sort(result, function(a, b) return a.pid < b.pid end)
  return result
end

-- #SEC H13/H16 — decide whether `caller` (a non-nil process table) may
-- control target process `p` (kill/signal/freeze). A nil principal is a
-- distinct identity that never matches another nil principal, so a
-- principal-less, non-root caller cannot reach principal-less system
-- processes via the old `nil == nil` path. Root (tier 3) and the real
-- kernel path (caller == nil, handled by each call site) bypass this.
local function callerMayControl(caller, p)
  local callerTier = caller.principal and caller.principal.tier or 0
  if callerTier >= 3 then return true end  -- root
  local callerUser = caller.principal and caller.principal.user
  local targetUser = p.principal and p.principal.user
  if callerUser == nil or targetUser == nil then
    -- Either side lacks an identity: only an admin acting strictly
    -- within its own (non-nil) display may proceed.
    return callerTier >= 2 and caller.display ~= nil
       and caller.display == p.display
  end
  if callerTier >= 2 then  -- admin: same-user or same-display
    return callerUser == targetUser or caller.display == p.display
  end
  return callerUser == targetUser  -- regular user / guest: same-user only
end

--- What a process registered goes with it, once, however it ended: its ports,
--- listeners and timers, and its mesh listeners.
--! The ports were only let go of when a program ended by itself: a killed one
--! was marked as seen to and its ports stayed open for good.
local function letGo(pid, p)
  if p._purged then return end
  p._purged = true
  local sb = p.modemPorts and package.loaded["kernel.sandbox"]
  if type(sb) == "table" and sb.releasePorts then pcall(sb.releasePorts, p) end
  local okEv, evMod = pcall(require, "kernel.event")
  if okEv and type(evMod) == "table" and evMod.purgeOwner then evMod.purgeOwner(pid) end
  local net = package.loaded["kernel.net"]
  if type(net) == "table" and net.purgeOwner then net.purgeOwner(pid) end
end

function proc.kill(pid, opts)
  local p = processes[pid]
  if not p then return false, "No such process" end

  -- #SEC H13 — Permission check: enforce process ownership. A call with
  -- no attributable caller is denied (fail closed); listener callbacks
  -- carry their registering PID's privileges via effectiveCallerPID.
  local callerPid = effectiveCallerPID()
  if not callerPid then
    -- #FIX (logout flicker) — effectiveCallerPID() is nil ONLY in genuine
    -- kernel top-level code (the main loop / scheduler); listener callbacks
    -- always carry a listenerPID. The kernel's OWN lifecycle reaping —
    -- logout, shutdown, hot-unplug, Ctrl+C, the task switcher AFTER its
    -- canAct check — must be able to kill a seat's shell. H13's blanket
    -- no-caller deny left the old shell alive and still drawing over the
    -- new session (the multi-user status-bar flicker the operator saw).
    -- Require an EXPLICIT opts.kernel acknowledgement, so any accidental or
    -- future no-caller path STILL fails closed by default. This is reachable
    -- only from kernel-side code that already holds the proc module
    -- (sandboxes can't require kernel.process; listeners have a listenerPID
    -- and so take the privilege-checked branch below regardless of opts).
    if not (type(opts) == "table" and opts.kernel) then
      return false, "Permission denied (no caller)"
    end
  else
    local caller = processes[callerPid]
    if caller and not callerMayControl(caller, p) then
      return false, "Permission denied"
    end
  end

  --! A process that has already ended still sits in the table until the
  --! sweep reaps it (the last three are kept), and `kill` on one said
  --! "Killed PID 2": on a two-seat machine that was a finished login, which
  --! `ps` does not list. The cleanup below still runs (it is harmless, and
  --! kernel callers may count on it), but the answer is the truth.
  --! (test_self_kill.lua)
  local alreadyDead = p.state == STATE.DEAD
  p.state = STATE.DEAD
  invalidateRunnable()
  -- If killed process was global foreground, switch to parent or first live
  if pid == foregroundPID then
    if p.parent and processes[p.parent] and processes[p.parent].state ~= STATE.DEAD then
      foregroundPID = p.parent
    else
      proc.cycleForeground()
    end
  end
  -- Clean per-display foreground refs to dead process
  for dIdx, fgPid in pairs(displayForeground) do
    if fgPid == pid then
      if p.parent and processes[p.parent]
         and processes[p.parent].state ~= STATE.DEAD
         and processes[p.parent].display == dIdx then
        displayForeground[dIdx] = p.parent
      else
        displayForeground[dIdx] = nil
      end
    end
  end
  local event = require("kernel.event")
  event.removeSource("proc:" .. pid)
  -- #MEM — and whatever it registered under any other source.
  letGo(pid, p)
  if alreadyDead then return false, "No such process (it had already ended)" end
  return true
end

function proc.goTSR(pid)
  local targetPid = pid or currentPID
  local p = processes[targetPid]
  if not p then return false end

  -- #SEC H13 — Permission check: same rules as proc.kill — a non-admin
  -- must not be able to freeze another user's process. Kernel-initiated
  -- calls (scheduler) skip the check; listener callbacks do NOT.
  local callerPid = effectiveCallerPID()
  if pid and callerPid and pid ~= callerPid then
    local caller = processes[callerPid]
    if caller and not callerMayControl(caller, p) then
      return false, "Permission denied"
    end
  end

  p.tsr = true; p.state = STATE.TSR
  return true
end

local MAX_SIGNAL_QUEUE = 256

local function sigCount(p)
  return p.sigTail - p.sigHead + 1
end

-- Enqueue a packed signal into a process's ring buffer (no permission check).
-- Shared by proc.signal (checked) and proc.signalKernel (kernel-context).
local function enqueueSignal(p, ...)
  -- Backfill head/tail for processes created before the ring upgrade.
  if p.sigHead == nil then p.sigHead, p.sigTail = 1, #p.signals end
  -- Drop oldest when the ring is full. Advancing the head is O(1). We
  -- keep a per-process counter so `proc.stats()` surfaces chronic drops
  -- instead of them disappearing silently under sustained load.
  if sigCount(p) >= MAX_SIGNAL_QUEUE then
    p.signals[p.sigHead] = nil
    p.sigHead = p.sigHead + 1
    p.sigDropped = (p.sigDropped or 0) + 1
  end
  p.sigTail = p.sigTail + 1
  p.signals[p.sigTail] = table.pack(...)
  -- Periodically compact the ring so the array doesn't grow unboundedly
  -- under a sustained producer. When the head has advanced past a
  -- threshold and everything before it is empty, rebase to 1.
  if p.sigHead > 256 and p.sigHead <= p.sigTail + 1 then
    local newSignals = {}
    local j = 1
    for i = p.sigHead, p.sigTail do
      newSignals[j] = p.signals[i]
      j = j + 1
    end
    p.signals = newSignals
    p.sigTail = j - 1
    p.sigHead = 1
  elseif p.sigHead > p.sigTail then
    -- Queue drained; reset pointers.
    p.signals = {}
    p.sigHead, p.sigTail = 1, 0
  end
end

function proc.signal(pid, ...)
  local p = processes[pid]
  if not p or p.state == STATE.DEAD then return false end

  -- #SEC H13 — Permission check: a non-root user must not be able to
  -- inject synthetic signals (like "key_down") into another user's
  -- process. A call with no attributable caller is denied (fail
  -- closed); listener callbacks carry their registering PID's tier.
  local callerPid = effectiveCallerPID()
  if not callerPid then
    return false, "Permission denied (no caller)"
  end
  if pid ~= callerPid then
    local caller = processes[callerPid]
    if caller and not callerMayControl(caller, p) then
      return false, "Permission denied"
    end
  end

  enqueueSignal(p, ...)
  return true
end

-- Kernel-context signal: enqueue WITHOUT the no-caller permission check.
-- Reachable only from kernel-side code that already holds the raw proc module
-- (sandboxes can't require kernel.process), mirroring proc.kill{kernel=true}.
-- The kernel loop has no attributable caller PID, so proc.signal() denies it —
-- which is why a kernel dialog (the task switcher) signalling a seat's shell to
-- repaint after it closes did nothing, leaving the dialog drawn over the shell.
function proc.signalKernel(pid, ...)
  local p = processes[pid]
  if not p or p.state == STATE.DEAD then return false end
  enqueueSignal(p, ...)
  return true
end

-- ── Ctrl+C ────────────────────────────────────────────────────────
--! The kernel's loop is nobody, and proc.signal refuses nobody: for as long
--! as it was used here the first ^C did nothing. The second killed the
--! foreground process, and a program typed at the prompt runs INSIDE the
--! shell, so stopping one that looped logged its user out, with whatever was
--! open in the other tabs. (test_interrupt.lua)
local TWICE = 1.5    -- seconds within which a second ^C means it
local AGAIN = 5      -- ...and a second pair of them: it is still there

--! `while true do pcall(main) end` caught the stop and went on, whatever was
--! pressed: the seat was gone until the machine was restarted. A second pair is
--! raised at every countdown until the program is out of all its pcalls, and a
--! third ends the process. The prompt (promptWait) forgets them.
--! (test_time_slices.lua)

--- ^C on the seat `pid` is in front on. The first is only told to it. A second
--- one stops what did not listen: the program it is running, or else the
--- process. Returns "signal", "program" or "killed"; nil when it is gone.
--- Kernel only, like signalKernel.
function proc.interrupt(pid)
  local p = processes[pid]
  if not p or p.state == STATE.DEAD then return nil end
  local now = computer.uptime()
  local again = p.interruptAt and now - p.interruptAt < TWICE
  p.interruptAt = now
  if not again then
    enqueueSignal(p, "tos_interrupt")
    return "signal"
  end
  p.interruptAt = nil
  if p.programWaits and not p.stopProgram then
    p.stops = p.stops and now - p.stoppedAt < AGAIN and p.stops + 1 or 1
    p.stoppedAt = now
    if p.stops < 3 then
      p.stopProgram = true       -- asProgram raises when it is resumed
      return "program"
    end
  end
  proc.kill(pid, { kernel = true })
  return "killed"
end

--! ^C pressed before the shell began to wait was for what it ran. A program
--! that ended at the first of two left the second to end the session.
--! (test_interrupt.lua)

--- The next signal, for what the shell itself waits at: a prompt, a dialog, the
--- login. A ^C that gets here was heard, so the next one is a first one again:
--- two in a row, from a hand used to ^C for copy, are no reason to end a
--- session and what is open in its tabs.
function proc.promptWait()
  local p = currentPID and processes[currentPID]
  if p then p.interruptAt, p.stops = nil, nil end
  local function heard(name, ...)
    if name == "tos_interrupt" and p then p.interruptAt = nil end
    return name, ...
  end
  return heard(coroutine.yield())
end

--- The next key, click or tos_focus ("the screen is yours again: draw") for a
--- part of the shell that has the whole screen, or nil after `timeout`.
--! Those read computer.pullSignal themselves, and that stops every other
--! process and takes their signals: a machine at the kiosk's prompt answered
--! no ping, and a second seat was dead while someone read the tutorial.
--! (test_screen_waits.lua)
function proc.nextInput(timeout)
  if not proc.inProcess() then return computer.pullSignal(timeout) end
  local deadline = computer.uptime() + (timeout or math.huge)
  repeat
    local sig = table.pack(proc.promptWait())
    if sig[1] == "key_down" or sig[1] == "touch" or sig[1] == "tos_focus" then
      return table.unpack(sig, 1, sig.n)
    end
  until computer.uptime() >= deadline
end

--- Put back what a wait took and had no use for: `signals`, packed, oldest
--- first, go in front of whatever is queued for this process. Too many, and it
--- is the oldest that are lost, as in enqueueSignal.
function proc.unread(signals)
  local p = currentPID and processes[currentPID]
  for i = #signals, 1, -1 do
    if not p or sigCount(p) >= MAX_SIGNAL_QUEUE then return end
    p.sigHead = p.sigHead - 1
    p.signals[p.sigHead] = signals[i]
  end
end

--- What was typed while this process had the seat goes on to `pid`, the shell
--- it hands it to. Not if it read any keys itself: those left over were for it,
--- and a prompt would run the end of a lost game.
--! `stock sides` typed while `stock list` ran arrived as `tock sides`.
--! (test_program_ends_behind.lua)
function proc.passOn(pid)
  local p, to = processes[currentPID], processes[pid]
  if not (p and to) or p.readKeys then return end
  for i = p.sigHead, p.sigTail do
    local s = p.signals[i]
    if s and (s[1] == "key_down" or s[1] == "key_up" or s[1] == "clipboard") then
      enqueueSignal(to, table.unpack(s, 1, s.n))
    end
  end
end

--- Run fn(...), which may wait, on behalf of a program rather than of the
--- shell it runs in. Raises "interrupted" when ^C ended the program meanwhile:
--- inside another such call, in both.
function proc.asProgram(fn, ...)
  local p = currentPID and processes[currentPID]
  if not p then return fn(...) end
  local around = p.programWaits
  p.programWaits = true
  local r = table.pack(pcall(fn, ...))
  p.programWaits = around
  if p.stopProgram then
    if not around then p.stopProgram = nil end
    error("interrupted", 0)
  end
  if not r[1] then error(r[2], 0) end
  return table.unpack(r, 2, r.n)
end

function proc.setForeground(pid, displayIdx, opts)
  -- #REV multi-seat — kernel bypass, mirroring proc.kill({kernel=true}).
  -- The System Monitor now runs AS a seat process (so it no longer
  -- freezes the box), but its own canAct policy is what gates its
  -- switch/kill/TSR actions — the underlying proc calls must stay
  -- kernel-authorized exactly as they were when the monitor ran modally
  -- in the kernel loop. Only kernel-side code can pass this (proc isn't
  -- reachable from the package sandbox), so it doesn't widen H13.
  if opts and opts.kernel then
    if displayIdx then displayForeground[displayIdx] = pid
    else foregroundPID = pid end
    return true
  end
  -- Permission: caller can only change foreground on their own display (unless root)
  local caller = currentPID and processes[currentPID] or nil
  if caller and displayIdx then
    local callerTier = caller.principal and caller.principal.tier or 0
    if callerTier < 3 and caller.display ~= displayIdx then
      return false, "Permission denied (wrong seat)"
    end
  end
  -- #SEC H13 — also gate the TARGET process. proc.tick routes this seat's
  -- input signals (key_down/touch/...) to displayForeground[dIdx], so a
  -- caller that can name an arbitrary `pid` here can have its OWN keystrokes
  -- delivered to a process it doesn't own — i.e. inject input into another
  -- user's foreground program (privilege escalation). kill/signal/goTSR
  -- already gate the target via callerMayControl; setForeground was the one
  -- H13 entry point that only checked the seat, not the target. Mirror them.
  -- True kernel-initiated calls (boot seat-spawn, kernel.taskSwitcher — both
  -- run with currentPID nil) have `caller == nil` and skip the check, exactly
  -- as the other three do.
  if caller and pid then
    local target = processes[pid]
    -- #REV-3 (critical) — a process may foreground its OWN CHILD on its
    -- OWN seat. This is the login→shell handoff: the seat's login broker
    -- runs as a tier-0 "_login_" principal by design (#135) and spawns
    -- the shell as the authenticated (higher-tier, different-user)
    -- session, so the plain callerMayControl gate denied the handoff —
    -- silently, since the call site ignored the return — leaving the
    -- seat's input routed at the soon-dead login process. The shell
    -- drew its UI but never received a single keystroke: the machine
    -- looked bricked after login. Scope stays narrow (direct child +
    -- same display only); H13's exploit — pointing a seat at an
    -- ARBITRARY victim process — remains blocked.
    local ownChildSameSeat = target ~= nil
      and target.parent == currentPID
      and caller.display ~= nil
      and target.display == caller.display
    if target and not ownChildSameSeat
       and not callerMayControl(caller, target) then
      return false, "Permission denied (not your process)"
    end
  end
  if displayIdx then
    displayForeground[displayIdx] = pid
  else
    foregroundPID = pid
  end
  return true
end

function proc.getForeground(displayIdx)
  if displayIdx then
    return displayForeground[displayIdx] or foregroundPID
  end
  return foregroundPID
end

--- Cycle foreground to next live process
function proc.cycleForeground()
  local pids = {}
  for pid, p in pairs(processes) do
    if p.state ~= STATE.DEAD then pids[#pids + 1] = pid end
  end
  table.sort(pids)
  if #pids == 0 then foregroundPID = nil return end
  -- Find current index and advance
  local idx = 1
  for i, pid in ipairs(pids) do
    if pid == foregroundPID then idx = i break end
  end
  idx = (idx % #pids) + 1
  foregroundPID = pids[idx]
  return foregroundPID
end

-- ============================================================
-- Scheduler
-- ============================================================

--! Nothing here can interrupt a process: OpenComputers keeps debug.sethook for
--! its own "too long without yielding" deadline and does not hand it out. Until
--! 2026-12-25 this file armed a 0.5 second budget with it all the same, which
--! never existed on a real machine. A PROGRAM gives way by the countdowns it is
--! loaded with (proc.turn above, kernel.instrument); the kernel, the shell and
--! rc.d services yield by hand (yieldCooperative), and what stops one of those
--! that does not is the machine itself. (test_sethook_absent.lua)

-- ============================================================
-- Background lifecycle for full-screen PROGRAMS
-- ============================================================
-- A program launched from the shell (calc, tetris, a game) used to own
-- the seat until it exited, because it ran inside the shell's own loop.
-- Run as its own process it can instead be pushed to the background —
-- but "background" for a program should not mean "runs flat out forever
-- drawing nothing".
--
-- Operator's policy, three states:
--   live    — it has the foreground: full rate, every tick.
--   drowsy  — just backgrounded: every Nth tick, so stepping away for a
--             moment and coming back finds it still running.
--   frozen  — backgrounded long enough that nobody is watching: not
--             resumed at all, costing exactly nothing.
--
-- A package may override the middle: "always" never freezes (it stays
-- drowsy indefinitely), "freeze" skips drowsy and stops the moment you
-- leave. No declaration at all (`background == nil`) means the process
-- is not a program — services, shells and daemons keep the historical
-- every-tick behaviour untouched.
--
-- A frozen process is NOT unreachable: queued/directed signals always
-- resume it, which is how tos_focus wakes it when you switch back.

proc.BG_DIVISOR = 2     -- drowsy: resume on every 2nd background tick
proc.BG_GRACE   = 30    -- seconds of drowsy before freezing

--- PURE — the background decision, split out so it can be tested without
--- a scheduler. Returns (resume, state) where state is "drowsy"|"frozen".
--- `policy` nil is handled by the caller (no policy = always resume).
function proc.bgShouldResume(policy, bgSeconds, bgTicks)
  bgSeconds = bgSeconds or 0
  bgTicks   = bgTicks or 0
  if policy == "freeze" then return false, "frozen" end
  -- "drowsy" (the default) freezes once nobody has come back for a while;
  -- "always" keeps the reduced rate forever.
  if policy ~= "always" and bgSeconds >= proc.BG_GRACE then
    return false, "frozen"
  end
  return (bgTicks % proc.BG_DIVISOR) == 0, "drowsy"
end

--- Mark a program foregrounded/backgrounded. The policy clock starts the
--- moment the seat looks away.
local function markBackground(p, isForeground, now)
  if not p or not p.background then return end
  if isForeground then
    p.bgSince, p.bgTicks = nil, 0
  elseif not p.bgSince then
    p.bgSince, p.bgTicks = now or computer.uptime(), 0
  end
end

--- The lifecycle state of a process, for `ps` and the Monitor: "live"
--- for anything without a background policy or currently in front.
function proc.bgState(pid, now)
  local p = processes[pid]
  if not p or not p.background or not p.bgSince then return "live" end
  local _, state = proc.bgShouldResume(p.background,
    (now or computer.uptime()) - p.bgSince, p.bgTicks)
  return state
end

--- End the full-screen programs of a seat whose person has gone. Kernel only.
--! ^B leaves a program as a tab, and leaving closes the tabs, but only the
--! shell was ended: the program ran on with no tab anywhere, as the person who
--! had left, and its memory was gone for whoever logged in next, who could
--! neither see what it was nor stop it.
--! (test_logout_ends_programs.lua)
function proc.endPrograms(displayIdx)
  local n = 0
  for pid, p in pairs(processes) do
    if p.background and p.display == displayIdx and p.state ~= STATE.DEAD then
      proc.kill(pid, { kernel = true })
      n = n + 1
    end
  end
  return n
end

--- Should this tick skip a backgrounded program? Advances the process's
--- own background tick counter as a side effect, so the divisor counts
--- ticks the program was ELIGIBLE for rather than wall time.
--- Never skips a process with queued signals: that is the wake path
--- (tos_focus, tos_kill) and it must survive a freeze.
local function bgSkipped(p, pid, inputFgPID)
  if not p.background then return false end          -- not a program
  -- "Is it in front?" must be asked of the process's OWN SEAT. Checking
  -- inputFgPID alone was wrong: on a tick carrying no input (or input
  -- for another seat) that variable falls back to the GLOBAL foreground,
  -- so a program in front on seat 2 read as backgrounded and ran at half
  -- rate while the operator was looking straight at it.
  local seatFg = p.display and displayForeground[p.display] or nil
  if pid == seatFg or (not p.display and pid == foregroundPID)
     or pid == inputFgPID then
    markBackground(p, true)
    return false
  end
  -- Directed wake pending (tos_focus / tos_kill): never skip. sigHead is
  -- normalised lazily in proc.tick, so tolerate it being unset here.
  if (p.sigTail or 0) >= (p.sigHead or 1) then return false end
  markBackground(p, false)
  local resume = proc.bgShouldResume(p.background,
    computer.uptime() - (p.bgSince or 0), p.bgTicks)
  p.bgTicks = p.bgTicks + 1
  return not resume
end

-- #REV review finding #9 — should this wake be skipped entirely? True
-- only when ALL of: the process declared interests, the tick carries a
-- non-input broadcast signal, that signal's type isn't in the set, and
-- no directed signals are queued (those must always deliver). Input
-- ticks are exempt — the input path already routes them to the
-- foreground only, and background processes rely on those nil resumes
-- to do cooperative work.
local function wakeSkipped(p, signal, isInput)
  if not p.signalInterest then return false end
  if p._coopYield then return false end  -- mid-work slice: must resume
  if isInput or not signal or signal[1] == nil then return false end
  if p.sigHead == nil then p.sigHead, p.sigTail = 1, #p.signals end
  if p.sigTail >= p.sigHead then return false end
  return not p.signalInterest[signal[1]]
end

--- True while some live process still has signals queued for it and not
--- yet delivered, or is in the middle of its work. The kernel loop asks
--- before each pull how long to wait.
--!
--! A resume hands a process ONE queued signal (proc.tick, below), and the
--! loop used to wait up to 0.1 s for the next real signal between ticks
--! whatever was queued. So keys typed during a long command (the E8 audit
--! finding: `verify` on a 4 MB install) were kept, but came back at a few
--! a second after it ended: three seconds after `verify` finished only
--! "echo typed-a" of the line typed meanwhile had reached the prompt
--! (headless runner, 2026-12-08), which reads as lost input. With a backlog
--! the loop does not wait, so it drains at the machine's speed. It cannot
--! spin for long: every live process is resumed on every tick and each
--! resume pops one, so the backlog is gone in as many ticks as it is long.
--! (test_typeahead_drain.lua)
--!
--! All but one that sits out a proc.pause: it is handed nothing until its time
--! is up, so its queue is no reason to hurry. Counted, one key typed at a
--! program that waits by pausing would keep the machine from ever resting.
--! (test_pause_rest.lua)
function proc.hasQueued()
  local now = computer.uptime()
  for _, p in pairs(processes) do
    if p.state ~= STATE.DEAD and type(p.signals) == "table"
       and not (p._coopYield and p._pausedTo and p._pausedTo > now) then
      local head = p.sigHead or 1
      local tail = p.sigTail or #p.signals
      if tail >= head then return true end
    end
  end
  return false
end

--! The loop waited 0.1 s between the slices of a program at work too, so a busy
--! machine rested most of the time: a 205 KB page took 25 s to fetch in `web`
--! (headless runner, 2026-12-24). A slice of work is followed
--! by the next at once now, and a proc.pause ends when its time is up.
--! Two that must NOT keep the machine awake, or it never rests again: one
--! killed in the middle of a pause, whose mark nobody clears, and a program
--! in the background, which is resumed at its own rate or, frozen, not at all.
--! The pull itself is never skipped: it is where keys, timers and the host's
--! "too long without yielding" clock are served. (test_pause_rest.lua)

--- How long the kernel loop may wait for a signal when nothing is queued:
--- `most`, or less while a process is only pausing in the middle of its work.
function proc.restFor(most)
  local now = computer.uptime()
  for _, p in pairs(processes) do
    if p._coopYield and p.state ~= STATE.DEAD and not p.bgSince then
      local left = (p._pausedTo or 0) - now
      if left <= 0 then return 0 end
      if left < most then most = left end
    end
  end
  return most
end

function proc.tick(signal)
  -- Pull the cached PID list, rebuilding only if something invalidated
  -- it since last tick (spawn / kill / mid-tick death).
  if runnableDirty then rebuildRunnable() end
  local pids = runnableCache

  -- Determine if this is an input signal (keyboard/mouse)
  local isInput = signal and signal[1] and INPUT_SIGNALS[signal[1]]
  if isInput and (signal[1] == "key_down" or signal[1] == "key_up") then
    trackKey(signal[1], signal[2], signal[3], signal[4])
  end

  -- Multi-screen: resolve which display this input belongs to, and
  -- which process is foreground on that display.
  -- OC signal layout: key_down/key_up/clipboard have keyboard addr in [2],
  -- while touch/drag/drop/scroll have screen addr in [2].
  local inputFgPID = foregroundPID
  if isInput and signal[2] then
    local scr = getScreen()
    if scr then
      local dIdx
      local sigType = signal[1]
      if sigType == "key_down" or sigType == "key_up" or sigType == "clipboard" then
        dIdx = scr.displayForKeyboard(signal[2])
      elseif sigType == "touch" or sigType == "drag" or sigType == "drop" or sigType == "scroll" then
        dIdx = scr.displayForScreen(signal[2])
      end
      if dIdx then
        inputFgPID = displayForeground[dIdx] or foregroundPID
      end
    end
  end

  for _, pid in ipairs(pids) do
    local p = processes[pid]
    if p and p.state ~= STATE.DEAD then
      local co = p.coroutine
      -- Cache coroutine.status: it crosses the C/Lua boundary on each
      -- call, so doing it once per process per tick (vs the original
      -- two calls in the dead-or-suspended branch) is a small but free
      -- improvement.
      local coStatus = coroutine.status(co)
      if coStatus == "dead" then
        p.state = STATE.DEAD
        invalidateRunnable()
      elseif coStatus == "suspended" and wakeSkipped(p, signal, isInput) then
        -- Declared interests exclude this broadcast type — don't burn a
        -- resume. (Queued/directed signals and input ticks still wake.)
      elseif coStatus == "suspended" and isInput and p.midWork and pid ~= inputFgPID
             and (p.letBy or 0) < LET_BY then
        --! Somebody else's key goes before a program's next slice. With a slice
        --! after each, and a key is two signals, a 25-letter command typed beside
        --! a program that computes took 4.5 seconds to appear. Only so many in
        --! a row, so the program goes on whatever is typed. (test_time_slices.lua)
        p.letBy = (p.letBy or 0) + 1
      elseif coStatus == "suspended" and bgSkipped(p, pid, inputFgPID) then
        -- A backgrounded PROGRAM that is drowsy-between-ticks or frozen.
        -- Its counter advanced inside bgSkipped; a queued signal would
        -- have overridden this, so it can always be woken by tos_focus.
      elseif coStatus == "suspended" then
        currentPID = pid
        p.state = STATE.RUNNING
        p.letBy = nil
        local startTime = computer.uptime()
        -- Slice reference for proc.yieldCooperative (elapsed-this-resume).
        p._resumeStart = startTime

        -- Determine what data to pass to this process
        local resumeData = nil
        if p.sigHead == nil then p.sigHead, p.sigTail = 1, #p.signals end
        if p._coopYield then
          -- Mid-work cooperative slice: resume with NOTHING and leave
          -- the signal queue alone (see proc.yieldCooperative). The
          -- command picks up exactly where it left off.
          p._coopYield = false
          --! ...but THIS tick's signal is kept, not dropped. It used to fall
          --! on the floor: a key typed while `cp` walked a tree, or while a
          --! beep sequence paused, was neither delivered nor queued, so the
          --! "typed-ahead keys reach the shell later" promise held only for
          --! signals that were ALREADY queued. Queued now if the process
          --! would have received it -- input when it is in front on its
          --! seat, a broadcast it has not declared uninterest in -- which is
          --! exactly what it would have got at its next yield had the work
          --! not been sliced at all. (test_coop_yield.lua)
          if signal and signal[1] ~= nil then
            local wanted
            if isInput then
              wanted = (pid == inputFgPID)
            else
              wanted = not (p.signalInterest and not p.signalInterest[signal[1]])
            end
            if wanted then enqueueSignal(p, table.unpack(signal, 1, signal.n)) end
          end
        elseif p.sigTail >= p.sigHead then
          -- Process has queued signals - deliver those first. O(1) pop
          -- from the head of the ring; compaction handled in proc.signal.
          --! ...and THIS tick's signal goes on the tail, by the same rule as
          --! the sliced case above. It was dropped: with a backlog, the
          --! process got the head and the key typed at that moment
          --! vanished. Any slow step that left something queued (keys typed
          --! while a package installed) made the next few keys disappear --
          --! cluster-setup on the headless machine lost an Enter at one
          --! prompt and an "n" at the next box this way (2026-10-10).
          --! (test_coop_yield.lua)
          if signal and signal[1] ~= nil then
            local wanted
            if isInput then
              wanted = (pid == inputFgPID)
            else
              wanted = not (p.signalInterest and not p.signalInterest[signal[1]])
            end
            if wanted then enqueueSignal(p, table.unpack(signal, 1, signal.n)) end
          end
          resumeData = p.signals[p.sigHead]
          p.signals[p.sigHead] = nil
          p.sigHead = p.sigHead + 1
        elseif isInput then
          -- Input signals: ONLY to the foreground process on the
          -- relevant display (multi-screen) or the global foreground.
          if pid == inputFgPID then
            resumeData = signal
          end
          -- Background processes get nil (still resumed to do work)
        else
          -- Non-input signals (modem, component, timer): everyone
          resumeData = signal
        end

        local ok, result
        if resumeData then
          if resumeData[1] == "key_down" then p.readKeys = true end      -- proc.passOn
          ok, result = coroutine.resume(co, table.unpack(resumeData, 1, resumeData.n or #resumeData))
        else
          ok, result = coroutine.resume(co)
        end

        p.cpuTime = p.cpuTime + (computer.uptime() - startTime)
        p.lastRun = computer.uptime()

        if not ok then
          p.state = STATE.DEAD
          p.error = tostring(result)
          invalidateRunnable()
        elseif coroutine.status(co) == "dead" then
          p.state = STATE.DEAD
          invalidateRunnable()
        elseif p.state == STATE.DEAD then
          --! Killed while it was the one running: a self-kill (`kill 2` from
          --! the shell that is PID 2). proc.kill marked it DEAD and dropped
          --! its seat's foreground, then the coroutine ran on to its next
          --! yield and this line made it READY again: alive to every check,
          --! taking no input, its seat frozen on the last screen for good.
          --! It stays dead now, and is reaped below like any other.
          --! (test_self_kill.lua)
          invalidateRunnable()
        else
          p.state = p.tsr and STATE.TSR or STATE.READY
        end
        currentPID = nil
      end
    end
  end

  -- Free coroutine refs on dead processes so they can be GC'd immediately,
  -- and, once, whatever listeners and timers they registered: a natural
  -- exit never goes through proc.kill, and the event dispatcher only ever
  -- SKIPPED a dead process's entries, each one pinning that program's
  -- environment. (#MEM, pentest Sep 2026 -- see event.purgeOwner.)
  for pid, p in pairs(processes) do
    if p.state == STATE.DEAD then
      if p.coroutine then p.coroutine = nil end
      letGo(pid, p)
    end
  end
  -- GC dead processes (keep last 3)
  local deadPIDs = {}
  for pid, p in pairs(processes) do
    if p.state == STATE.DEAD then deadPIDs[#deadPIDs + 1] = pid end
  end
  if #deadPIDs > 3 then
    table.sort(deadPIDs)
    for i = 1, #deadPIDs - 3 do
      processes[deadPIDs[i]] = nil
    end
  end

  -- Clean stale displayForeground entries pointing to dead/GC'd processes
  for dIdx, fgPid in pairs(displayForeground) do
    if not processes[fgPid] or processes[fgPid].state == STATE.DEAD then
      local deadP = processes[fgPid]
      if deadP and deadP.parent and processes[deadP.parent]
         and processes[deadP.parent].state ~= STATE.DEAD
         and processes[deadP.parent].display == dIdx then
        displayForeground[dIdx] = deadP.parent
      else
        displayForeground[dIdx] = nil
      end
    end
  end
end

--- Yield current process (safe from main thread)
--! A no-op outside a process. It asked coroutine.isyieldable(), which is
--! TRUE in kernel context on OpenComputers (see proc.inProcess), so a
--! kernel-context call yielded to the HOST and the signal that resumed it
--! was thrown away. (test_inprocess_callers.lua)
function proc.yield()
  if proc.inProcess() then
    return coroutine.yield()
  end
end

--- Sleep (yields repeatedly until deadline)
--! Outside a process there is no scheduler to yield to. The isyieldable()
--! test sent a kernel-context sleep -- os.sleep in an rc.d service's start
--! code -- to the host, which resumed it with whatever signal came next
--! (on an idle machine, not for a long time) and dropped that signal. It
--! waits in bounded slices now, pumping kernel.event when it is loaded so
--! listeners and timers still run: net.waitFor's answer to the same
--! question. (test_inprocess_callers.lua)
--!
--! os.sleep(0) is how an OpenOS program that computes for long lets the
--! machine go on: there it is a turn. Here it returned at once, so the whole
--! computation was one resume: the other seats stood still, Ctrl+C was not
--! heard, and after 5 seconds OpenComputers stopped the program. It is the
--! same turn the shell's own long work takes, at most one every 50 ms, and
--! keeps the program's signals. (test_pause_rest.lua)
function proc.sleep(seconds)
  local deadline = computer.uptime() + (tonumber(seconds) or 0)
  if proc.inProcess() then
    if deadline <= computer.uptime() then proc.yieldCooperative(); return end
    local p = processes[currentPID]
    while computer.uptime() < deadline and not p.stopProgram do coroutine.yield() end
    return
  end
  while computer.uptime() < deadline do
    local slice = math.min(0.05, deadline - computer.uptime())
    local E = package.loaded["kernel.event"]
    if type(E) == "table" and type(E.pull) == "function" then
      if E.keep then E.keep(E.pull(slice)) else E.pull(slice) end
    else
      computer.pullSignal(slice)
    end
  end
end

function proc.count()
  local alive = 0
  for _, p in pairs(processes) do
    if p.state ~= STATE.DEAD then alive = alive + 1 end
  end
  return alive
end

--- What proc.list() leaves out, for the Monitor and `ps`, or nil for a process
--- that has ended: gen, created (uptime), cmd (the line it was started with, when
--- whoever started it said so), cwd, queued (signals not delivered yet), ports
--- (modem ports it opened, sorted), wants (the only signals that wake it, sorted;
--- nil for all of them) and doing, one word for what it is at:
---   "running"  it is the one asking      "busy"     long work, a slice at a time
---   "pausing"  .left seconds more        "program"  runs a program, which waits
---   "drowsy"   in the background, at half speed
---   "frozen"   in the background, stopped until it is looked at
---   "waiting"  for a signal
function proc.vitals(pid)
  local p = processes[pid]
  if not p or p.state == STATE.DEAD then return nil end
  local now = computer.uptime()
  local function sorted(set)
    if type(set) ~= "table" then return nil end
    local out = {}
    for k, on in pairs(set) do if on then out[#out + 1] = k end end
    table.sort(out, function(a, b) return tostring(a) < tostring(b) end)
    return out
  end
  local left = p._coopYield and p._pausedTo and p._pausedTo - now or 0
  local bg = proc.bgState(pid, now)
  return {
    gen = p.gen, created = p.created, cmd = p.cmd, cwd = p.cwd,
    queued = math.max(0, (p.sigTail or #p.signals) - (p.sigHead or 1) + 1),
    ports = sorted(p.modemPorts), wants = sorted(p.signalInterest),
    left = left > 0 and left or nil,
    doing = (pid == currentPID and "running") or (bg ~= "live" and bg)
      or (left > 0 and "pausing") or (p._coopYield and "busy")
      or (p.programWaits and "program") or "waiting",
  }
end

proc.STATE = STATE
return proc
