-- SPDX-License-Identifier: GPL-3.0-or-later
-- Copyright (C) 2026 Discover! Interactive
-- ╔══════════════════════════════════════════════════════════╗
-- ║  TOS kernel.sandbox                                      ║
-- ║  Capability-checked environments for user programs.      ║
-- ║                                                          ║
-- ║  Replaces ad-hoc __index=_G environments and the legacy  ║
-- ║  panels.makeProgramEnv. User programs see ONLY what the  ║
-- ║  caller explicitly granted via the `caps` table. No      ║
-- ║  ambient authority, no raw computer/component/io, no     ║
-- ║  back-door require into kernel.* modules.                ║
-- ╚══════════════════════════════════════════════════════════╝

local sandbox = {}

-- ============================================================
-- Capability set — what a sandboxed program may touch.
-- ============================================================
-- "fs.read"     — read via securefs bound to opts.session
-- "fs.write"    — write via securefs bound to opts.session
-- "compat.io"   — Lua io/os/filesystem/shell compat API
-- "component"   — component proxy (filtered: no computer.shutdown)
-- "load"        — load/loadstring (for REPL/debug tools)
-- "net"         — network module (in-world, modem-based)
-- "internet"    — internet card: outbound HTTP/TCP to the real world,
--                 plus raw `component.internet` for OpenOS compat
-- "swap"        — disk-backed table API (self-namespacing only)
-- "vault"       — passphrase blob encrypt/decrypt/isEncrypted (pure
--                 data-in/data-out; no keychain or fs access)
-- "crypto"      — hash/hmac/ctEquals/random primitives, plus a
--                 per-PACKAGE machine secret (admin-gated; see below)
-- "ipc:<name>"  — ipc.call to that one service endpoint (kernel/ipc.lua)
-- "legacy"      — unlocks full os.* and io.* (opt-in compat for
--                 ported OpenOS programs; default OFF)
-- ============================================================

--! WHAT IS ALLOWED IS DECIDED IN kernel/policy.lua; this file enforces it. A
--! policy that will not load denies everything: see policy.closed().
local POLICY = require("kernel.policyload")("sandbox")

local KERNEL_MODULE_PREFIX = "kernel."

local ALLOWED_MODULE_PREFIXES = POLICY.MODULE_PREFIXES

local ALLOWED_MODULE_NAMES = POLICY.MODULE_NAMES

local BLOCKED_MODULE_NAMES = POLICY.BLOCKED_MODULES

--! What the sandbox refused, in the log. securefs has always said when it
--! refused a path; a capability the sandbox withheld went out as an error the
--! program could swallow, and left nothing behind, so "the package installed
--! and does nothing" had no trail. Once per program and refusal: a program
--! that hits the same wall every frame must not be able to fill the log, and
--! the table is capped because a program chooses the names.
local denialsSeen, denialCount = {}, 0
local MAX_DENIALS = 128
local function noteDenial(who, what)
  local key = tostring(who) .. "|" .. tostring(what)
  if denialsSeen[key] or denialCount >= MAX_DENIALS then return end
  denialsSeen[key] = true
  denialCount = denialCount + 1
  local log = package.loaded["kernel.log"]
  if log and log.warn then
    pcall(log.warn, "sandbox", "denied: " .. tostring(who) .. " wanted " .. tostring(what))
  end
end

local function currentProgram()
  local P = package.loaded["kernel.process"]
  local cur = P and P.current and P.current()
  return cur and cur.name or "?"
end

local function isKernelModule(name)
  return type(name) == "string" and name:sub(1, #KERNEL_MODULE_PREFIX) == KERNEL_MODULE_PREFIX
end

local function isAllowedPrefix(name)
  for _, p in ipairs(ALLOWED_MODULE_PREFIXES) do
    if name:sub(1, #p) == p then return true end
  end
  return false
end

-- True for names that look like user-installed libraries (installed into
-- /usr/lib or /usr/modules). Conservative: only accepts plain identifiers
-- and dotted identifiers so "../foo" or "/abs/path" style names are denied.
local function isUserLibName(name)
  if name:find("[^%w_.-]") then return false end
  if name:sub(1, 1) == "." then return false end
  return true
end

-- Shallow copy helper — we want a fresh table for string/math/table so
-- a malicious program can't monkey-patch the base libraries for everyone.
local function shallowCopy(t)
  local out = {}
  for k, v in pairs(t) do out[k] = v end
  return out
end

-- ============================================================
-- Trimmed os table — drops functions that would bypass securefs
-- or leak machine info a user program has no business touching.
-- ============================================================
-- OC's `unicode` library, probed the way kernel.ustr does (/init.lua puts
-- it in package.loaded); absent off-box, where a sandbox simply has none.
local unicodeLib = nil
do
  local okU, u = pcall(require, "unicode")
  if okU and type(u) == "table" then unicodeLib = u end
end

-- checkArg exactly as OpenComputers' machine.lua defines it.
local function sandboxCheckArg(n, have, ...)
  have = type(have)
  for i = 1, select("#", ...) do
    if have == select(i, ...) then return end
  end
  error(string.format("bad argument #%d (%s expected, got %s)",
    n, table.concat({ ... }, " or "), have), 3)
end

--! os.exit for a sandboxed program. OpenOS ends a program with
--! os.exit([code]), and a PATH program here has no process of its own to
--! end -- it runs inline, in the shell's. So exit raises an error carrying
--! this private key, and every runner asks sandbox.exitStatus() before
--! calling an error a failure. A program cannot forge it (the key is not
--! reachable); it can only re-raise its own, which is just exiting.
local EXIT_KEY = {}
-- env -> flush its pending output line (sandbox.finish). Weak: an env the
-- runner forgot to finish is collected with the program.
local finishers = setmetatable({}, { __mode = "k" })
local EXIT_MT = { __tostring = function(e) return "exit " .. tostring(rawget(e, "code")) end,
                  __metatable = false }

local function makeSafeOs()
  return {
    time     = os.time,
    date     = os.date,
    clock    = os.clock,
    difftime = os.difftime,
    -- #SEC M-18 — os.getenv dropped: it leaks the host process environment
    -- (PATH, HOME, and anything the OC launcher set) into every sandbox
    -- holding only `compat.io`. Programs that genuinely need the full os
    -- (including getenv) must request the `legacy` cap, which exposes the
    -- real os table below.
    -- os.remove / os.rename intentionally omitted — use fs/filesystem.
    -- os.execute intentionally omitted.
    --! sleep and exit are how OpenOS programs pause and end, and neither is
    --! authority: sleep yields this process (kernel.process.sleep; outside
    --! one it pulls through the event layer, as that function documents),
    --! and exit ends only the program that calls it.
    sleep = function(seconds)
      local okP, procMod = pcall(require, "kernel.process")
      if okP and type(procMod) == "table" and type(procMod.sleep) == "function" then
        if procMod.asProgram then return procMod.asProgram(procMod.sleep, tonumber(seconds) or 0) end
        return procMod.sleep(tonumber(seconds) or 0)
      end
      error("os.sleep: the process scheduler is unavailable", 2)
    end,
    exit = function(code)
      error(setmetatable({ [EXIT_KEY] = true, code = code }, EXIT_MT), 0)
    end,
  }
end

-- ============================================================
-- Trimmed computer table — no shutdown/beep/eeprom mutation.
-- pushSignal is wrapped to filter dangerous internal signals.
-- ============================================================
--! #SEC — signals a sandboxed program must never SYNTHESIZE via
--! computer.pushSignal. The old wrapper dropped only the tos_* control set,
--! which left every HARDWARE INPUT signal pushable:
--! a program holding the `component` cap could push("key_down", kbAddr,
--! char, code) — or touch/clipboard/scroll — and proc.tick routes an input
--! signal to the FOREGROUND process of the seat that owns that address, or
--! to the GLOBAL foreground when the address doesn't resolve. That is
--! keystroke/pointer injection into another seat's (or another user's)
--! session: a guest could type a command into a root shell on another seat.
--! modem_message is here too, so a program can't forge inbound network
--! traffic other processes' listeners trust. Input arrives from real
--! hardware and the kernel — never from a guest program — so refusing to
--! re-emit it costs honest code nothing (custom app signals still push).
--!
--! The list itself lives in kernel.event (reservedSignal), shared with
--! compat.event.push: this one and that one were kept apart, and both
--! missed signals the shell trusts -- tos_interrupt, component_removed,
--! interrupted -- which, being broadcast, reached every seat. With no rule
--! to consult, refuse: never guess. (test_sandbox_push.lua)
local reservedRule = nil
local function isReservedSignal(name)
  if reservedRule == nil then
    local okE, ev = pcall(require, "kernel.event")
    reservedRule = (okE and type(ev) == "table"
                    and type(ev.reservedSignal) == "function" and ev.reservedSignal) or false
  end
  if not reservedRule then return true end
  return reservedRule(name)
end

-- #SEC (review, Jul 2026) — signals a sandboxed program must NEVER receive
-- from pullSignal: broadcast network traffic (packet sniffing) and kernel
-- control signals (login/shutdown spoofing + surveillance). Seat-ROUTED
-- input (key/touch/clipboard/...) is NOT here: the scheduler already
-- delivers it only to THIS seat's foreground, so a routed key event is the
-- program's own input and is safe to hand back.
local PULL_DROP = {
  modem_message      = true,
  tos_shutdown       = true, tos_logout        = true,
  tos_login_complete = true, tos_seat_changed  = true,
  tos_shell_exited   = true,
}

--! MODEM PORTS. A program that opened a port through its gated modem proxy
--! (gatedModem, below) hears modem_message on that port, and PULL_DROP still
--! drops the rest, so this is one door per port and no way to sniff. It is
--! how `rc` hears its robot, which speaks no TOS protocol and so can never
--! come in through the `net` capability.
--!
--! A port belongs to the ENV that opened it, not to a pid. A package command
--! runs inline in the shell, its env cached between runs, and a service's
--! start() runs in whichever process said `service start`. Only a program's
--! ports are also noted on its process, for hearing and to close at its exit:
--! a service outlives the shell that started it. (test_sandbox_modem_ports.lua)
local outsideProcess                       -- what off-box and pre-init callers hold

local function callerProcess()
  local P = package.loaded["kernel.process"]
  return P and type(P.current) == "function" and P.current() or nil
end

local function hearsPort(modemAddr, port)
  local p = callerProcess()
  local held
  if p then held = p.modemPorts else held = outsideProcess end
  local mine = held and held[modemAddr]
  return mine ~= nil and mine[port] ~= nil
end

local function pullDrops(sig)
  local name = sig[1]
  if not PULL_DROP[name] then return false end
  return not (name == "modem_message" and hearsPort(sig[2], sig[4]))
end

--- Close what a dead process still held. kernel.process calls this once, from
--- its reaper. Nothing is opened on a program's behalf by anyone else, so
--- nothing here can be another program's.
function sandbox.releasePorts(p)
  local held = p and p.modemPorts
  if not held then return end
  p.modemPorts = nil
  local comp = require("component")
  for addr, mine in pairs(held) do
    for port, owner in pairs(mine) do
      if owner == p then
        mine[port] = nil
        pcall(comp.invoke, addr, "close", port)
      end
    end
  end
end

-- #SEC — the old sandbox handed out `computer.pullSignal` raw. That drains
-- the GLOBAL hardware queue: a sandboxed program could steal another seat's
-- keystrokes, sniff every modem packet, block the whole machine inside one
-- pull, and bypass the scheduler's per-seat input routing entirely.
--
-- The fix mirrors how the real shell reads input: when we're inside a
-- scheduler coroutine (always, for a running command), YIELD instead of
-- pulling raw. proc.tick then resumes us with THIS seat's routed signal —
-- and yielding, unlike a raw pull, cannot consume another process's copy of
-- a broadcast (each process is resumed with its own). We just loop past the
-- broadcast/control signals in PULL_DROP; whatever's left is this seat's own
-- input. A rare non-scheduler caller (pre-init / off-box test) falls back to
-- a raw pull with a hard timeout ceiling, still dropping the sensitive set.
--! "Inside a scheduler coroutine" is asked of the SCHEDULER. On
--! OpenComputers coroutine.isyieldable() is TRUE in kernel context too, so an
--! rc.d service's start code took the yield branch: it yielded to the HOST,
--! had no 3 s ceiling, and ignored its own timeout until some signal arrived
--! to resume it. Same helper as net.waitFor's. (test_inprocess_callers.lua)
local function inProcess()
  local P = package.loaded["kernel.process"]
  if P and type(P.inProcess) == "function" then return P.inProcess() end
  return (coroutine.isyieldable and coroutine.isyieldable()) and true or false
end

local function safePullSignal(timeout)
  local computer = require("computer")
  local deadline
  if type(timeout) == "number" and timeout >= 0 and timeout ~= math.huge then
    deadline = computer.uptime() + timeout
  end
  if inProcess() then
    local P = package.loaded["kernel.process"]
    local wait = P and P.asProgram or function(fn) return fn() end
    while true do
      local sig = table.pack(wait(coroutine.yield))
      local name = sig[1]
      -- ^C, by the name an OpenOS program and every add-on of ours knows.
      if name == "tos_interrupt" then return "interrupted", computer.uptime() end
      if name ~= nil and not pullDrops(sig) then
        return table.unpack(sig, 1, sig.n)
      end
      -- Dropped signal or idle (nil) resume: honour the deadline, else keep
      -- waiting. We already yielded, so other seats/processes ran — no spin.
      if deadline and computer.uptime() >= deadline then return nil end
    end
  end
  -- No scheduler (pre-init / test): raw pull, ceilinged so a program can't
  -- wedge the machine, still filtering the sensitive set.
  local CEIL = 3
  local stop = computer.uptime()
    + ((type(timeout) == "number" and timeout >= 0 and timeout < CEIL) and timeout or CEIL)
  while true do
    local remaining = stop - computer.uptime()
    if remaining < 0 then return nil end
    local sig = table.pack(computer.pullSignal(remaining))
    local name = sig[1]
    if name == nil then return nil end
    if not pullDrops(sig) then return table.unpack(sig, 1, sig.n) end
  end
end

local function makeSafeComputer()
  local computer = require("computer")
  return {
    uptime      = computer.uptime,
    freeMemory  = computer.freeMemory,
    totalMemory = computer.totalMemory,
    address     = computer.address,
    pullSignal  = safePullSignal,
    pushSignal  = function(name, ...)
      -- #SEC — drop synthesized input / network / control signals. A
      -- sandboxed program may push its OWN custom signals for coordination,
      -- but never forge the hardware input or modem traffic the scheduler
      -- routes as genuine input to real foreground processes.
      if isReservedSignal(name) then
        return  -- silently drop
      end
      return computer.pushSignal(name, ...)
    end,
    energy      = computer.energy,
    maxEnergy   = computer.maxEnergy,
  }
end

-- Exposed for the regression test (drives the yield path in a coroutine).
sandbox._safePullSignal = safePullSignal
-- compat.event asks it whether a packet is the calling program's own.
sandbox._hearsPort = hearsPort

-- ============================================================
-- Filtered component API — hides dangerous component types
-- (eeprom, computer) and only exposes user-safe peripherals.
-- ============================================================
-- #SEC — `filesystem` is intentionally NOT on this list. A raw
-- filesystem proxy bypasses securefs/ACL entirely (proxy.open,
-- proxy.list, proxy.remove all hit the disk directly). Sandboxed
-- code wanting filesystem access must use require("filesystem")
-- (the compat shim) or the bound `fs` global, both of which route
-- through securefs. Granting raw disk access via component.proxy
-- would silently restore the very bypass that securefs exists to
-- prevent.
-- #SEC C4 — component types split into two categories:
--   BASE  — granted by the `component` cap. Read-only-ish surfaces
--           (gpu/screen for drawing, keyboard for input, crafting/
--           navigation/geolyzer/sign for benign sensors and a few
--           low-impact actuators).
--   GATED — require an additional per-type cap (peripheral.<type>).
--           These have network reach (modem), persistent state
--           (tape_drive, hologram), real-world actuation (redstone,
--           piston), or inventory mutation (robot, inventory_*).
-- The audit's worst case (a module with the default `component` cap
-- proxying a modem and sniffing all network traffic) is closed: every
-- module needs an explicit `peripheral.modem` grant to even open a
-- proxy on the modem type.
local BASE_COMPONENT_TYPES = POLICY.BASE_COMPONENTS

local GATED_COMPONENT_TYPES = POLICY.GATED_COMPONENTS

-- FEAT-5 — operator-extensible component allowlist.
-- /etc/component_caps.cfg lets an admin add component types (HBM
-- Nuclear Tech, OpenSecurity, Computronics, AE2, etc.) WITHOUT touching
-- this file. Schema:
--   {
--     base = { "reactor_logic_adapter", "geiger_counter" },   -- granted by `component`
--     gated = {
--       reactor_control = "peripheral.reactor",
--       rfid_writer     = "peripheral.security",
--       ...
--     },
--   }
-- Loaded lazily on first sandbox build and cached. Reload via
-- sandbox.reloadComponentConfig() after editing the file.
local _extraBase  = {}
local _extraGated = {}
local _extraLoaded = false

local function loadComponentConfig()
  if _extraLoaded then return end
  _extraLoaded = true  -- mark before we try, so failures don't loop
  local okF, fsMod = pcall(require, "kernel.fs")
  local okS, serMod = pcall(require, "kernel.serialize")
  if not (okF and okS) then return end
  local path = "/etc/component_caps.cfg"
  if not fsMod.exists(path) then return end
  local raw = fsMod.readFile(path)
  if not raw or #raw == 0 or #raw > 8192 then return end
  local ok, cfg = pcall(serMod.decode, raw, { maxBytes = 8192 })
  if not ok or type(cfg) ~= "table" then return end
  -- Validate + accept. Same shape constraints as the kiosk config
  -- loader: alphanumeric / underscore / dash, bounded length.
  if type(cfg.base) == "table" then
    for _, t in ipairs(cfg.base) do
      if type(t) == "string" and #t <= 64 and t:match("^[%w_]+$") then
        _extraBase[t] = true
      end
    end
  end
  if type(cfg.gated) == "table" then
    for ctype, cap in pairs(cfg.gated) do
      if type(ctype) == "string" and #ctype <= 64 and ctype:match("^[%w_]+$")
         and type(cap) == "string" and #cap <= 64 and cap:match("^[%w_%.]+$") then
        _extraGated[ctype] = cap
      end
    end
  end
end

--- Reload /etc/component_caps.cfg from disk. Admin command for the
--- "I just edited the file, refresh sandbox" workflow. Existing
--- sandboxes keep their captured cap lists; new sandbox.build()s
--- pick up the new config.
function sandbox.reloadComponentConfig()
  _extraBase  = {}
  _extraGated = {}
  _extraLoaded = false
  loadComponentConfig()
  return _extraBase, _extraGated
end

local function isAllowedComponentType(ctype, caps)
  if not ctype then return false end
  loadComponentConfig()
  if BASE_COMPONENT_TYPES[ctype] or _extraBase[ctype] then return true end
  local gated = GATED_COMPONENT_TYPES[ctype] or _extraGated[ctype]
  if gated and caps and caps[gated] then return true end
  return false
end

-- Back-compat: exported list used by older callers that just want to
-- check "is this type whitelisted at all." Returns the BASE set only —
-- a caller relying on this view will be slightly more restrictive than
-- before, which is the right direction.
local ALLOWED_COMPONENT_TYPES = BASE_COMPONENT_TYPES

-- #FIX/#SEC (emulator round 7) — SEAT-SCOPED display hardware.
--
-- Every sandboxed TUI program opens its screen the obvious way:
--   local gpuAddr = component.list("gpu")()
-- which is the FIRST GPU on the bus — seat 1's. On a two-seat machine a
-- game launched from seat 2 therefore drew onto seat 1's SCREEN, over the
-- other operator's work (observed: `ttt 2p` typed on one seat, the board
-- painted on the other). It is also a spoofing surface: a package could
-- paint a convincing login prompt on somebody else's screen.
--
-- The sandbox already routes INPUT per seat (safePullSignal yields for the
-- scheduler's seat-routed delivery). This is the output half: a program's
-- view of gpu/screen/keyboard is narrowed to the seat it was launched from,
-- so the obvious code is automatically the correct code. When the seat
-- can't be resolved (kernel context, boot, off-box tests) nothing is
-- filtered — a single-seat machine behaves exactly as it always did.
local SEAT_SCOPED_TYPES = { gpu = true, screen = true, keyboard = true }

local function seatDeviceFilter()
  local okS, scr = pcall(require, "kernel.screen")
  if not okS or type(scr) ~= "table" or not scr.callerDevices then return nil end
  local okD, dev = pcall(scr.callerDevices)
  if not okD or type(dev) ~= "table" then return nil end
  -- A seat with no resolvable GPU address tells us nothing useful; don't
  -- filter on it or the program would see no display at all.
  if not dev.gpu then return nil end
  local allow = { [dev.gpu] = true }
  if dev.screen then allow[dev.screen] = true end
  for _, kb in ipairs(dev.keyboards or {}) do allow[kb] = true end
  return allow, dev
end

--- This seat's own address for a seat-scoped component type (nil if the
--- seat is unresolvable, i.e. don't narrow anything).
local function seatOwnAddress(ctype)
  local allow, dev = seatDeviceFilter()
  if not allow then return nil end
  if ctype == "gpu"      then return dev.gpu end
  if ctype == "screen"   then return dev.screen end
  if ctype == "keyboard" then return (dev.keyboards or {})[1] end
  return nil
end

local SERVICE_PORTS = POLICY.SERVICE_PORTS

local function isKernelPort(port)
  local net = _G._TOS and _G._TOS.net
  if net and type(net.kernelPorts) == "function" then
    return net.kernelPorts()[port] == true
  end
  return port == 42
end

--! What a sandbox gets instead of the raw modem. open and close are the only
--! change. The raw close() with no port shuts every port on the card, the
--! kernel's included, so one call from any holder of peripheral.modem took
--! the machine off the network. `held` is the env's own table: see MODEM PORTS.
local function gatedModem(px, held, service)
  local addr = px.address
  local mine = held[addr]
  if not mine then mine = {}; held[addr] = mine end
  local g = {}
  for k, v in pairs(px) do g[k] = v end

  local function refuse(port, why)
    noteDenial(currentProgram(), "modem port " .. tostring(port))
    return nil, "port " .. tostring(port) .. " " .. why
  end

  function g.open(port)
    if type(port) ~= "number" then return refuse(port, "is not a number") end
    -- Whole numbers only past this point: the card truncates, and 42.5 must
    -- not get past a check for 42.
    port = math.floor(port)
    if isKernelPort(port) then return refuse(port, "is the kernel's") end
    if not service and SERVICE_PORTS[port] then
      return refuse(port, "belongs to " .. SERVICE_PORTS[port])
    end
    if mine[port] then return px.open(port) end
    if px.isOpen(port) then return refuse(port, "is already in use") end
    local ok, why = px.open(port)
    if ok then
      local p = not service and callerProcess() or nil
      mine[port] = p or true
      if p then
        p.modemPorts = held
      elseif not service then
        outsideProcess = held
      end
    end
    return ok, why
  end

  function g.close(port)
    if port == nil then
      local closed = false
      for p in pairs(mine) do
        mine[p] = nil
        px.close(p)
        closed = true
      end
      return closed
    end
    if type(port) ~= "number" then return refuse(port, "is not a number") end
    port = math.floor(port)
    if not mine[port] then return refuse(port, "is not yours") end
    mine[port] = nil
    return px.close(port)
  end

  return g
end

local function makeSafeComponent(caps, opts)
  caps = caps or {}
  local comp = require("component")
  local safe = {}

  local held, gated = {}, {}
  local function modemView(px)
    if not px or not px.address then return px end
    local g = gated[px.address]
    if not g then
      g = gatedModem(px, held, opts and opts.service)
      gated[px.address] = g
    end
    return g
  end

  -- A device as a program is given it. The card of a full-screen program
  -- stops drawing while something else is in front of it (kernel/glass.lua).
  local function given(ctype, px)
    if ctype == "modem" then return modemView(px) end
    if ctype == "gpu" then
      local ok, glass = pcall(require, "kernel.glass")
      if ok and type(glass) == "table" then return glass.over(px) end
    end
    return px
  end

  -- Resolved per call, not once at build time: seats come and go with
  -- hot-plug, and a sandbox env outlives any single screen.
  local function seatDenies(addr, ctype)
    if not SEAT_SCOPED_TYPES[ctype] then return false end
    local allow = seatDeviceFilter()
    if not allow then return false end
    return not allow[addr]
  end

  function safe.list(filter, exact)
    local raw = comp.list(filter, exact)
    -- Resolve the seat ONCE per enumeration rather than per component:
    -- the answer can't change mid-walk, and this is called on a machine
    -- that already runs at a few ticks per second.
    local allow = seatDeviceFilter()
    return function()
      while true do
        local addr, ctype = raw()
        if addr == nil then return nil end
        local denied = allow and SEAT_SCOPED_TYPES[ctype] and not allow[addr]
        if isAllowedComponentType(ctype, caps) and not denied then
          return addr, ctype
        end
      end
    end
  end

  function safe.proxy(addr)
    local ctype = comp.type(addr)
    if not isAllowedComponentType(ctype, caps) then
      return nil, "access denied"
    end
    if seatDenies(addr, ctype) then return nil, "not your seat" end
    return given(ctype, comp.proxy(addr))
  end

  function safe.type(addr) return comp.type(addr) end
  function safe.slot(addr) return comp.slot(addr) end

  function safe.get(addr, ctype)
    local result = comp.get(addr, ctype)
    if result then
      local t = comp.type(result)
      if isAllowedComponentType(t, caps) then return result end
    end
    return nil, "access denied"
  end

  function safe.invoke(addr, method, ...)
    local ctype = comp.type(addr)
    if not isAllowedComponentType(ctype, caps) then
      noteDenial(currentProgram(), "component " .. tostring(ctype))
      error("sandbox: access denied to " .. tostring(ctype))
    end
    if seatDenies(addr, ctype) then
      error("sandbox: " .. tostring(ctype) .. " belongs to another seat")
    end
    if ctype == "modem" and (method == "open" or method == "close") then
      return modemView(comp.proxy(addr))[method](...)
    end
    if ctype == "gpu" then
      local px = given(ctype, comp.proxy(addr))
      if px and px[method] then return px[method](...) end
    end
    return comp.invoke(addr, method, ...)
  end

  function safe.isAvailable(ctype)
    if not isAllowedComponentType(ctype, caps) then return false end
    return comp.isAvailable(ctype)
  end

  function safe.getPrimary(ctype)
    if not isAllowedComponentType(ctype, caps) then
      return nil, "access denied"
    end
    -- "Primary" for a sandboxed program means primary FOR ITS SEAT, not
    -- the machine's first device — same reasoning as safe.list.
    if SEAT_SCOPED_TYPES[ctype] then
      local mine = seatOwnAddress(ctype)
      if mine then return given(ctype, comp.proxy(mine)) end
    end
    return given(ctype, comp.getPrimary(ctype))
  end

  return safe
end

--! OpenOS's component library answers a TYPE NAME with that type's primary
--! device -- component.gpu, component.data -- and that is how nearly every
--! OpenOS program finds its hardware. A sandbox's `component` had no such
--! field, so the data loot disk's data.lua died on `component.data[key]`
--! (headless machine, 2026-10-09); only require("compat.component") had it,
--! under the same `component` cap. Now the env's `component`, require
--! ("component") and require("compat.component") are this one view.
--! It reads through to the FILTERED table and resolves a type through its
--! getPrimary/list/proxy, so a type the caps refuse is nil and a seat-scoped
--! type is this seat's: no authority the table itself did not carry.
--! (test_sandbox_openos_names.lua)
local function componentFieldView(safe)
  local function primary(ctype)
    local okP, px = pcall(safe.getPrimary, ctype)
    if okP and px then return px end
    local okL, it = pcall(safe.list, ctype, true)
    if okL and type(it) == "function" then
      local addr = it()
      if addr then return (safe.proxy(addr)) end
    end
    return nil
  end
  return setmetatable({}, {
    __index = function(_, key)
      local v = safe[key]
      if v ~= nil then return v end
      if type(key) == "string" then return primary(key) end
      return nil
    end,
    -- Walks the library's functions without handing back the table itself.
    __pairs = function()
      local k
      return function()
        local v
        k, v = next(safe, k)
        return k, v
      end
    end,
    __newindex  = function() error("component view is read-only", 2) end,
    __metatable = false,
  })
end

-- ============================================================
-- Capability-checked require. Never returns a kernel.* module;
-- only modules that live under /usr/lib, /usr/modules, or the
-- compat/shell namespaces. Everything goes through the caller's
-- session so securefs can enforce ACLs on the source file.
-- ============================================================
-- TOS's user-library search roots. A name is allowed if (a) it's on the
-- explicit prefix/name whitelist above, or (b) the require resolves to a
-- file inside one of these roots (i.e. it was installed there, not
-- shipped as part of the kernel/shell).
local USER_LIB_ROOTS = { "/usr/lib", "/usr/modules" }

local function nameToCandidatePaths(name)
  local rel = name:gsub("%.", "/")
  return {
    rel .. ".lua",
    rel .. "/init.lua",
  }
end

-- Return the absolute path that `name` would resolve to under a user-lib
-- root, if any. Used as the final gate: if we can't locate the source
-- file inside /usr/lib or /usr/modules, we refuse to require it.
local function resolveUserLibPath(name)
  local fs = nil
  local ok, mod = pcall(require, "kernel.fs")
  if ok then fs = mod end
  if not fs then return nil end
  for _, root in ipairs(USER_LIB_ROOTS) do
    for _, rel in ipairs(nameToCandidatePaths(name)) do
      local path = root .. "/" .. rel
      if fs.exists(path) then return path end
    end
  end
  return nil
end

-- #SEC H4 — one sandbox must not be able to monkey-patch event.listen /
-- filesystem.list / shell.execute for everyone else (including the
-- kernel). H4 did it with a shallow copy of a listed set of compat.*
-- names; isolatedModule below now covers every module a sandbox gets.

--! #SEC (pentest, Sep 2026) — EVERY module table a sandbox receives is its
--! own view, not only the compat.* names H4 listed. The rest came back as
--! the very table the kernel and the shell use: shell.keys (every seat's
--! shell calls keys.is on each keystroke), peripheral.*, compat.shell_api
--! and compat.internet, every installed library (blockfs, whose mount()
--! the `drive` command hands a raw drive proxy), and -- through build()
--! below -- compat.io, compat.filesystem and kernel.net themselves.
--! `require("shell.keys").is = f` made f run inside every other seat's
--! shell process, as that seat's principal, seeing its keystrokes;
--! `net.send = f` did the same inside kernel services running as _kernel_.
--! A view reads through to the real module (so it never goes stale, unlike
--! a copy) and keeps its own writes; its metatable is locked, and pairs()
--! walks the module without ever handing the original table back.
--! (test_sandbox_module_isolation.lua)
--! #SEC (AUDIT 5, H-01) — `hidden` masks kernel-only hooks. A view reads
--! THROUGH to the real module, so a function the kernel puts on a module
--! purely so sandbox.lua can call it is reachable by the sandbox too. That
--! is how compat.term._gpuForCaps became a display-capability generator:
--! the caps it gates on arrive as an ARGUMENT, and below we override .gpu
--! with a closure carrying the real ones — but the builder itself sat
--! right beside the override, so `term._gpuForCaps({gpu=true})` handed any
--! capless program a mutation-capable GPU proxy. Authority passed as data
--! is only authority if the caller cannot forge the data.
--! Masked keys read as nil and do not appear in pairs(), so the sandbox
--! cannot see the hook at all; the kernel keeps the REAL module table and
--! calls it directly. (test_sandbox_module_isolation.lua)
local function isolatedModule(mod, hidden)
  if type(mod) ~= "table" then return mod end
  -- Nothing to mask (every module but compat.term): keep the plain table
  -- __index. A function __index would put a Lua call on EVERY field read a
  -- sandboxed program makes, which on a 192 KB box is not free.
  local index = mod
  if hidden then
    index = function(_, k)
      if hidden[k] then return nil end
      return mod[k]
    end
  end
  return setmetatable({}, {
    __index = index,
    __len   = function() return #mod end,
    __pairs = function()
      local k
      return function()
        local v
        repeat
          k, v = next(mod, k)
        until k == nil or not (hidden and hidden[k])
        return k, v
      end
    end,
    __call  = function(_, ...) return mod(...) end,
    __metatable = false,
  })
end

--! Per-module keys a sandbox must never reach. Keyed by require() name.
local HIDDEN_MODULE_KEYS = {
  ["compat.term"] = { _gpuForCaps = true },
  --! compat.process._forProgram is the same shape of hook: the kernel
  --! calls it to bind info()/running() to THIS sandbox's launch path
  --! (below), so the sandbox must not be able to call it and answer its own
  --! question. Forging a path is not authority here — file access still
  --! goes through securefs with the caller's ACLs — but an unmasked hook on
  --! a compat module is how H-01 happened, so the rule stays uniform.
  ["compat.process"] = { _forProgram = true },
  -- Takes caps as an argument, so it is exactly H-01's shape.
  ["compat.shell_api"] = { _forProgram = true },
}

--! #SEC (pentest, Sep 2026) — what the `net` capability means for a
--! program: send and receive, find peers, ask to be trusted. It used to be
--! the whole kernel.net module, which also carries getTrust() (the trust
--! manager: setLevel/setSecret/getSecret), handleIncoming() (inject a
--! packet "from" any address), setServiceArm() (arm rshd), shutdown(), and
--! the _-prefixed internals. And the peer lookups returned the LIVE
--! discovery records, so `findPeer("server").addr = me` redirected every
--! other user's ssh/share. A program now gets an allowlist, and copies.
local NET_FACADE = {
  "send", "broadcast", "on", "off", "onceFrom", "offAll", "waitFor",
  "sendMessage", "requestTrust", "discover", "getAddress", "getHostname",
  "isAvailable", "modemCount",
}
local function copyPeer(p)
  if type(p) ~= "table" then return p end
  return { addr = p.addr, lastSeen = p.lastSeen, hostname = p.hostname,
           device = p.device, trust = p.trust }
end

--! #SEC — the message types a program holding `net` may SPEAK and HEAR:
--! discovery, the machine-wide chat channel, and the generic replies. The
--! facade above passed net.on/off/onceFrom/send/broadcast through raw, and
--! every other type belongs to a kernel subsystem:
--!   * net.on("*", f) received EVERY packet this machine got, AFTER the net
--!     layer decrypted it -- other users' netfs file blocks, rsh output,
--!     trust and pairing handshakes -- the sniffing that PULL_DROP and
--!     compat.event refuse on the modem_message route;
--!   * a listener gets the LIVE packet, and one registered before a
--!     request's own listener runs first: rewrite NETFS_RES data and root
--!     reads a file of the program's choosing off a mounted share;
--!   * net.off(type, id) removed ANY listener -- ids are global counters --
--!     so a loop unregistered the kernel's mesh, netfs and rshd handlers;
--!   * send() is sealed with this MACHINE's secrets, so REMOTE_EXEC and
--!     FILE_REQ went out past the admin gate on `rsh` and `scp`, and
--!     NETFS_RES / CLUSTER_* / TRUST_REVOKE could be forged as this box.
--! protocol.validate drops unknown types, so there is no private app type
--! to hand out instead: the allowlist IS the capability. Chat is on it
--! because any user may already read it (every chat tab listens for MSG).
--! (test_sandbox_net_facade.lua)
local NET_PROGRAM_TYPES = { "PING", "PONG", "HELLO", "HELLO_ACK", "INFO_REQ",
                            "INFO_RES", "MSG", "MSG_ACK", "DENY", "ERROR" }

-- A plain, RAW copy: `next` ignores __index and __pairs, so what is checked
-- is what is sent, and a callback's copy shares nothing with the packet the
-- kernel's own listeners go on to read. Packets are small (one modem
-- message) and acyclic from the wire; the depth cap covers a crafted one.
local function snapshot(v, depth)
  if type(v) ~= "table" then return v end
  if depth > 16 then return nil end
  local out = {}
  for k, x in next, v do
    if type(k) ~= "table" then out[k] = snapshot(x, depth + 1) end
  end
  return out
end

local function netFacade(net)
  local f = {}
  for _, k in ipairs(NET_FACADE) do
    if type(net[k]) == "function" then f[k] = net[k] end
  end

  local okP, P = pcall(function() return net.getProtocol and net.getProtocol() end)
  local TYPE = okP and type(P) == "table" and type(P.TYPE) == "table" and P.TYPE or {}
  local allowed = {}
  for _, name in ipairs(NET_PROGRAM_TYPES) do
    allowed[TYPE[name] or name:lower()] = true
  end
  local function refuse(t, verb)
    return nil, "net: programs may not " .. verb .. " '" .. tostring(t) .. "' packets"
  end
  -- The raw versions copied in by the loop above never reach the program;
  -- only the wrappers below replace them.
  f.on, f.onceFrom, f.off, f.offAll, f.send, f.broadcast = nil, nil, nil, nil, nil, nil

  -- ^C^C ends the program here, as at any other wait of its own.
  local procMod = package.loaded["kernel.process"]
  if f.waitFor and procMod and procMod.asProgram then
    f.waitFor = function(...) return procMod.asProgram(net.waitFor, ...) end
  end

  -- Listener ids THIS program registered, per type: off() may remove only these.
  local mine = {}
  local function remember(msgType, id)
    if id ~= nil then mine[msgType] = mine[msgType] or {}; mine[msgType][id] = true end
    return id
  end
  local function copying(callback)
    return function(packet, from) return callback(snapshot(packet, 0), from) end
  end

  if type(net.on) == "function" then
    f.on = function(msgType, callback)
      if not allowed[msgType] then return refuse(msgType, "listen for") end
      if type(callback) ~= "function" then return nil, "net.on: callback must be a function" end
      return remember(msgType, net.on(msgType, copying(callback)))
    end
  end
  if type(net.onceFrom) == "function" then
    f.onceFrom = function(msgType, addr, callback)
      if not allowed[msgType] then return refuse(msgType, "listen for") end
      if type(callback) ~= "function" then return nil, "net.onceFrom: callback must be a function" end
      return remember(msgType, net.onceFrom(msgType, addr, copying(callback)))
    end
  end
  if type(net.off) == "function" then
    f.off = function(msgType, id)
      if not (mine[msgType] and mine[msgType][id]) then return false end
      mine[msgType][id] = nil
      return net.off(msgType, id)
    end
    f.offAll = function(entries)
      if type(entries) ~= "table" then return end
      for _, e in ipairs(entries) do
        if type(e) == "table" then f.off(e.type, e.id) end
      end
    end
  end
  if type(net.send) == "function" then
    f.send = function(address, packet, port)
      local pkt = snapshot(packet, 0)
      if type(pkt) ~= "table" or not allowed[pkt.type] then
        return refuse(type(pkt) == "table" and pkt.type or type(packet), "send")
      end
      return net.send(address, pkt, port)
    end
  end
  if type(net.broadcast) == "function" then
    f.broadcast = function(packet, port)
      local pkt = snapshot(packet, 0)
      if type(pkt) ~= "table" or not allowed[pkt.type] then
        return refuse(type(pkt) == "table" and pkt.type or type(packet), "broadcast")
      end
      return net.broadcast(pkt, port)
    end
  end
  local function copyList(list)
    local out = {}
    for i, p in ipairs(type(list) == "table" and list or {}) do out[i] = copyPeer(p) end
    return out
  end
  if type(net.peers) == "function" then f.peers = function() return copyList(net.peers()) end end
  if type(net.scan) == "function" then f.scan = function(t) return copyList(net.scan(t)) end end
  if type(net.findPeer) == "function" then
    f.findPeer = function(q) return copyPeer(net.findPeer(q)) end
  end
  if type(net.getProtocol) == "function" then
    f.getProtocol = function() return isolatedModule(net.getProtocol()) end
  end
  if type(net.status) == "function" then
    f.status = function()
      local s, out = net.status(), {}
      for k, v in pairs(type(s) == "table" and s or {}) do
        if type(v) ~= "table" then out[k] = v end
      end
      return out
    end
  end
  return f
end

--! #SEC — three more compat names are the FILE capability, not libraries.
--! compat.io, compat.filesystem and compat.shell_api read and write through
--! securefs as the program's user: exactly what the `compat.io` cap grants
--! as env.io / env.filesystem. Behind the free "compat." prefix they needed
--! no capability at all, so a package declaring NOTHING could read and
--! rewrite its user's files -- root's, if root ran it, and root may write
--! /etc/users.dat -- while `pkg info` showed no filesystem access. And
--! shell.execute started its child with fs.read + compat.io whenever it
--! could not see a parent's caps. Same rule as compat.component and
--! compat.internet below: the name needs the cap. (test_sandbox_compat_caps.lua)
local COMPAT_FILE_CAP = {
  ["compat.io"]         = "compat.io",
  ["compat.filesystem"] = "compat.io",
  ["compat.shell_api"]  = "compat.io",
}

--! The OpenOS library names, each answered with the compat module that
--! stands in for it. An OpenOS program says require("shell"), never
--! require("compat.shell_api"), and the kernel's own require maps the names
--! (OPENOS_SHIMS in /init.lua) -- but this require never did. "shell" and
--! "filesystem" were refused outright as TOS internals and the rest were
--! "not on the allowed list", so a foreign package installed, was granted
--! the compat surface, and died on line 1. Found 2026-10-09 running the
--! data loot disk's base64 on the headless machine.
--! The alias goes through THIS require under the compat name, so it is
--! answered exactly as `require("compat.x")` already was: the same cap
--! (COMPAT_FILE_CAP, compat.internet's), the same isolated view and the
--! same per-program bindings (term.gpu, process.info). It grants nothing
--! that name did not. (test_sandbox_openos_names.lua)
local OPENOS_NAMES = {
  sides = "compat.sides", colors = "compat.colors", keyboard = "compat.keyboard",
  text = "compat.text", serialization = "compat.serialization",
  buffer = "compat.buffer", term = "compat.term", event = "compat.event",
  shell = "compat.shell_api", filesystem = "compat.filesystem", io = "compat.io",
  internet = "compat.internet", robot = "compat.robot",
  process = "compat.process", note = "compat.note",
}

local function makeSafeRequire(opts, prebound, envRef)
  local cache = {}
  local loading = {}
  if prebound then
    for k, v in pairs(prebound) do cache[k] = v end
  end
  local safeRequire
  safeRequire = function(name)
    if type(name) ~= "string" then
      error("bad argument #1 to 'require' (string expected)", 2)
    end
    if cache[name] ~= nil then return cache[name] end

    if isKernelModule(name) then
      noteDenial(opts.pkgName or opts.name, "module " .. name)
      error("sandbox: cannot require kernel module '" .. name .. "'", 2)
    end

    -- OpenOS globals a program may also require by name: the env's own
    -- copy, so require("unicode") == unicode as it is on OpenOS.
    if name == "unicode" then
      local u = envRef and envRef.env and envRef.env.unicode
      if u == nil then error("sandbox: module 'unicode' is not available", 2) end
      cache[name] = u
      return u
    end

    local alias = OPENOS_NAMES[name]
    if alias then
      -- Safe Mode turns the compat layer off; the kernel's require refuses
      -- these names then, and so does this one.
      local T = _G._TOS
      if T and T.compatDisabled then
        error("sandbox: '" .. name .. "' is OpenOS's, and the compat layer is off in this boot profile", 2)
      end
      -- io and filesystem are already this env's globals under compat.io
      -- (or the real ones under legacy); hand back the same tables.
      local env = envRef and envRef.env
      if (name == "io" or name == "filesystem") and env and env[name] ~= nil then
        cache[name] = env[name]
        return env[name]
      end
      local okA, mod = pcall(safeRequire, alias)
      if not okA then
        error("sandbox: require('" .. name .. "'): " .. tostring(mod):gsub("^sandbox: ", ""), 2)
      end
      cache[name] = mod
      return mod
    end

    --! #SEC (pentest, Sep 2026) — two compat names are CAPABILITIES, not
    --! libraries, and the "compat." prefix below admitted both for anyone:
    --!   compat.component  OpenOS-style field access built over the RAW
    --!     component library: .proxy, .list, and a raw proxy for any type
    --!     (`.filesystem.remove("/init.lua")`, `.eeprom.set(...)`), with no
    --!     cap consulted -- the whole C4 component split, undone by one
    --!     require. It is now the same shape over THIS sandbox's filtered
    --!     component table, and needs the `component` cap.
    --!   compat.internet  reaches the card through the real component
    --!     library; "the capability is the gate" held only for the
    --!     component route. It now needs the `internet` cap.
    --! (test_sandbox_compat_caps.lua)
    if name == "compat.component" then
      -- The same field-access view the env's `component` already is (see
      -- componentFieldView), never one over the raw library.
      local view = prebound and prebound.component
      if not view then
        noteDenial(opts.pkgName or opts.name, "capability component")
        error("sandbox: 'compat.component' needs the component capability", 2)
      end
      cache[name] = view
      return view
    end
    if name == "compat.internet" and not (opts.caps and opts.caps["internet"]) then
      noteDenial(opts.pkgName or opts.name, "capability internet")
      error("sandbox: 'compat.internet' needs the internet capability", 2)
    end
    do
      local need = COMPAT_FILE_CAP[name]
      if need and not (opts.caps and (opts.caps[need] or opts.caps["legacy"])) then
        noteDenial(opts.pkgName or opts.name, "capability " .. need)
        error("sandbox: '" .. name .. "' needs the " .. need .. " capability", 2)
      end
    end
    --! #SEC (pentest, Sep 2026) — `compat` itself is the layer's LOADER.
    --! init() re-run after boot forwards opts.procSleep into the os.sleep
    --! that every real-`os` caller shares, and setProcSleep() does it
    --! outright, so a sandbox could make its function run inside whichever
    --! process next slept. A sandbox gets the read-only part: has(), list().
    if name == "compat" and ALLOWED_MODULE_NAMES.compat then
      local okC, cm = pcall(require, "compat")
      if not okC or type(cm) ~= "table" then
        error("sandbox: the compat layer is unavailable", 2)
      end
      local view = { has = cm.has, list = cm.list }
      cache[name] = view
      return view
    end

    if BLOCKED_MODULE_NAMES[name] then
      -- #FIX (emulator round 6) — an rc.d SERVICE shim is allowed past the
      -- block for names that genuinely resolve to an installed user
      -- library. The blocklist exists to stop ordinary sandboxed COMMAND
      -- code (a game, a user program) from pulling in a full-priv add-on
      -- lib like `mail`. But a service package's own shim legitimately
      -- does `local mail = require("mail")` — that's how cluster-manager
      -- and clusterd have always started — and blocking it stopped the
      -- mail service from ever registering its delivery handler.
      --
      -- Safe, because: (a) rc.d services already hold `net` in their
      -- DEFAULT caps, so this grants no reach they lacked; (b) rc.d
      -- scripts are admin-installed system glue, gated by pkg's narrow
      -- /etc/rc.d write exception; and (c) the bypass only applies to
      -- names that RESOLVE under a user-lib root, so `debug`, `os`, `io`,
      -- `component`, `computer` and every `shell.*` internal stay blocked
      -- for services too (none of them live in /usr/lib or /usr/modules).
      if not (opts and opts.allowUserLibs and resolveUserLibPath(name)) then
        noteDenial(opts and (opts.pkgName or opts.name), "module " .. name)
        error("sandbox: module '" .. name .. "' is not available to sandboxed code", 2)
      end
    end

    -- Explicit whitelist (prefix or exact name).
    if ALLOWED_MODULE_NAMES[name] or isAllowedPrefix(name) then
      -- #SEC H4 / pentest — this sandbox's own view (isolatedModule).
      local real = require(name)
      local mod = isolatedModule(real, HIDDEN_MODULE_KEYS[name])
      -- #SEC CR-8 — bind term.gpu() to THIS sandbox's capabilities so a
      -- mutation-capable GPU proxy is only handed to processes that hold
      -- a display cap. Without it, term.gpu() stays read-only.
      --! #SEC (AUDIT 5, H-01) — close over the REAL module, not the view:
      --! _gpuForCaps is masked on the view (HIDDEN_MODULE_KEYS above), so
      --! the sandbox cannot call the builder with caps of its own
      --! invention, and this closure is the only way to a mutating proxy.
      if name == "compat.term" and type(real) == "table"
         and type(real._gpuForCaps) == "function" then
        local sbCaps = opts and opts.caps
        mod.gpu = function() return real._gpuForCaps(sbCaps) end
        --! Whose screen is it? A program that has cleared it, or put the
        --! cursor somewhere, is drawing there: a question it writes is
        --! answered beside the question, and sending the typing to the
        --! shell's input row put it, and all that was written next,
        --! somewhere else. One that has done neither is a plain program, and
        --! its term.write is output like its print: written to the glass it
        --! landed on the top row, over the shell. `runner` tells one run
        --! from the next, since a package's env is kept between them.
        --! (test_compat_streams.lua)
        local realRead = real.read
        local takenIn = nil
        local function runner()       -- see flushForRead in sandbox.build
          if opts and opts.flushForRead then return opts.flushForRead end
          -- A package command: its shell set this for the call.
          local p = callerProcess()
          local ask = p and p.beforeRead
          return ask or nil, ask and "" or nil
        end
        local function drawing()
          return takenIn ~= nil and takenIn == runner()
        end
        for _, name2 in ipairs({ "clear", "setCursor", "clearLine" }) do
          mod[name2] = function(...)
            takenIn = runner()
            return real[name2](...)
          end
        end
        mod.write = function(text, wrap)
          if opts and opts.emit and not drawing() then
            opts.emit(tostring(text))
            return
          end
          return real.write(text, wrap)
        end
        mod.read = function(...)
          if not drawing() then
            local ask, partial = runner()
            if ask then ask(partial) end
          end
          return realRead(...)
        end
      end
      --! Bind compat.process to THIS program. An OpenOS program calls
      --! process.running() for one reason — to find the directory its own
      --! script lives in — and the only thing that knows the answer is the
      --! launcher, which handed us opts.name. envRef.env is this sandbox's
      --! own globals, i.e. exactly the table the program already has as _G,
      --! so returning it as info().env leaks nothing.
      if name == "compat.process" and type(real) == "table"
         and type(real._forProgram) == "function" then
        local bound = real._forProgram(opts and opts.name,
                                       envRef and envRef.env)
        if type(bound) == "table" then
          mod.info    = bound.info
          mod.running = bound.running
        end
      end
      -- require("io") is the io this program already has: its own streams,
      -- its own output, and paths from its own directory.
      local own = envRef and envRef.env and envRef.env.io
      if name == "compat.io" and opts and opts.place and type(own) == "table"
         and not opts.caps.legacy then
        mod = own
      end
      -- And compat.shell_api to where this program was run, and to what it
      -- may do: its working directory and aliases are its own.
      if name == "compat.shell_api" and type(real) == "table"
         and type(real._forProgram) == "function" and opts and opts.place then
        for k, v in pairs(real._forProgram(opts.place)) do mod[k] = v end
      end
      cache[name] = mod
      return mod
    end

    -- User-installed library: must resolve to a file under /usr/lib or
    -- /usr/modules. This prevents requiring shell.init or similar by
    -- name: they live under /tos and will not resolve under user roots.
    if isUserLibName(name) then
      local resolved = resolveUserLibPath(name)
      if resolved then
        -- #SEC M-19 — resolveUserLibPath() checks existence via the RAW
        -- kernel fs, but the load must respect the caller's session ACL.
        -- Re-verify the seat principal may actually read the resolved path
        -- before loading; fail closed so a user lib can't be pulled in
        -- past securefs (and so a name that resolves to a file the caller
        -- can't read isn't silently loaded). The check is skipped only for
        -- sessionless/kernel contexts where ACLs don't apply.
        local usersMod = _G._TOS and _G._TOS.users
        if opts.session and usersMod and usersMod.canAccessAs then
          local okR = usersMod.canAccessAs(opts.session, resolved, "r")
          if not okR then
            error("sandbox: access denied loading user lib '" .. name .. "'", 2)
          end
        end
        -- An rc.d service (allowUserLibs) loads through the kernel loader
        -- and keeps the real table: it is the package's own admin-installed
        -- glue, already running as the service's principal (root when it
        -- declares none), and a package's service and library share state
        -- through it.
        if opts.allowUserLibs then
          local mod = require(name)
          cache[name] = mod
          return mod
        end
        --! #SEC (pentest, Sep 2026) — everyone else loads the library INSIDE
        --! this sandbox. require(name) is the kernel loader, which compiles
        --! the file with no environment -- the real _G -- so any package
        --! could ship /usr/lib/x.lua beside a command that says require("x")
        --! and have x run as the kernel: its declared capabilities, the
        --! legacy ban and securefs all bypassed by one require. A library
        --! now runs with exactly the authority of the code that required it,
        --! one instance per sandbox, so it also cannot be shared and
        --! poisoned. The first-party libraries reached this way (mouse,
        --! printer, printerfmt) use only what a sandbox provides.
        --! (test_sandbox_userlib_env.lua)
        local env = envRef and envRef.env
        if type(env) ~= "table" then
          error("sandbox: no environment to load user lib '" .. name .. "' into", 2)
        end
        if loading[name] then
          error("sandbox: circular require of '" .. name .. "'", 2)
        end
        local okF, kfs = pcall(require, "kernel.fs")
        local src, rerr
        if okF and type(kfs) == "table" and kfs.readFile then src, rerr = kfs.readFile(resolved) end
        if type(src) ~= "string" then
          error("sandbox: cannot read user lib '" .. name .. "': " .. tostring(rerr), 2)
        end
        local fn, lerr = sandbox.load(src, "=" .. resolved, env)
        if not fn then
          error("sandbox: cannot load user lib '" .. name .. "': " .. tostring(lerr), 2)
        end
        loading[name] = true
        local okR, result = pcall(fn, name)
        loading[name] = nil
        if not okR then
          error("sandbox: user lib '" .. name .. "' failed: " .. tostring(result), 2)
        end
        if result == nil then result = true end
        cache[name] = result
        return result
      end
    end

    error("sandbox: module '" .. name .. "' is not on the allowed list", 2)
  end
  return safeRequire
end

-- ============================================================
-- sandbox.load(src, name, env, turn) -> function | nil, message
-- ============================================================
--! Every program is loaded through this, wherever it is started from: it is
--! what gives a program its time slices (kernel.instrument). A place that
--! calls load() itself gets a program that holds the machine for as long as
--! it computes. (test_time_slices.lua reads the sources for one.)
--
--! A program shares its data with its own service: the mail service puts a
--! letter in the box while someone reads it. Set aside between reading a file
--! and writing it back, the reader would write the letter away. So an env
--! built with `cooperative` gets no slices, and neither do the libraries it
--! asks for. kernel.pkg builds a service package's commands that way.
local instrument = nil
local cooperative = setmetatable({}, { __mode = "k" })
function sandbox.load(src, name, env, turn)
  if turn == nil and cooperative[env] then turn = false end
  if instrument == nil then
    local ok, mod = pcall(require, "kernel.instrument")
    instrument = ok and type(mod) == "table" and mod or false
  end
  if instrument then return instrument.load(src, name, env, turn) end
  return load(src, name, "t", env)
end

-- A program's own copy of coroutine. Its resume and wrap know when a time
-- slice ended inside the coroutine and pass that on (proc.resume).
local function wrapped(ok, first, ...)
  if ok then return first, ... end
  error(first, 2)
end
local function programWrap(fn)
  local resume, co = package.loaded["kernel.process"].resume, coroutine.create(fn)
  return function(...) return wrapped(resume(co, ...)) end
end
local function programCoroutine()
  local copy = shallowCopy(coroutine)
  local proc = package.loaded["kernel.process"]
  if type(proc) == "table" and proc.resume then
    copy.resume, copy.wrap = proc.resume, programWrap
  end
  return copy
end

-- ============================================================
-- sandbox.build(opts) -> env
-- ============================================================
function sandbox.build(opts)
  opts = opts or {}
  local caps = opts.caps or {}
  local session = opts.session

  -- Resolve securefs with the caller's session pre-bound. If the
  -- caller lacks fs caps we still expose it as nil so attempts to
  -- touch it produce a clear error rather than working by accident.
  local secfs = _G._TOS and _G._TOS.securefs
  if not secfs then
    local ok, mod = pcall(require, "kernel.securefs")
    if ok then secfs = mod end
  end
  local boundFs = nil
  if secfs and (caps["fs.read"] or caps["fs.write"]) then
    boundFs = secfs.forSession(session)
  end

  -- A read-only projection of securefs. Named readers are forwarded;
  -- everything else is simply absent, so a program probing for a writer
  -- finds nil rather than a function that refuses -- there is no
  -- ambiguity for it to mistake for "try harder".
  --
  -- `open` is forwarded but MODE-GATED: it is the one reader that is
  -- also a writer, and a view that forwarded it unfiltered would hand
  -- back everything it just withheld.
  local function readOnlyFsView(fsImpl)
    local READERS = {
      "exists", "isDirectory", "list", "readFile", "size", "lastModified",
      "normalize", "split", "join", "spaceTotal", "spaceUsed", "spaceFree",
      "mounts", "home", "resolve",
    }
    local view = {}
    for _, name in ipairs(READERS) do
      local fn = fsImpl[name]
      if type(fn) == "function" then
        view[name] = function(...) return fn(...) end
      end
    end
    if type(fsImpl.open) == "function" then
      view.open = function(path, mode, ...)
        mode = mode or "r"
        if type(mode) ~= "string" or mode:find("[wa+]") then
          return nil, "fs.write capability required"
        end
        return fsImpl.open(path, mode, ...)
      end
    end
    return view
  end

  -- ^C^C while the runner prints a line for the program ends the program.
  if type(opts.stdout) == "function" then
    local P, plain = package.loaded["kernel.process"], opts.stdout
    if P and P.asProgram then
      opts.stdout = function(...) return P.asProgram(plain, ...) end
    end
  end

  -- Output stream: opts.stdout is a function(text) — if absent, fall
  -- through to the global print so CLI scripts still produce output.
  -- printSink is set below when io.write shares the runner's stdout, so
  -- print and io.write keep their order.
  local printSink = nil
  local function sandboxPrint(...)
    local parts = {}
    for i = 1, select("#", ...) do
      parts[i] = tostring(select(i, ...))
    end
    local line = table.concat(parts, "\t")
    -- A package command's env has no stdout of its own: it is kept between
    -- runs, so its shell leaves one on the process for the call.
    local caller = not opts.stdout and callerProcess()
    if printSink then
      printSink(line)
    elseif opts.stdout then
      opts.stdout(line)
    elseif caller and caller.printTo then
      caller.printTo(line)
    elseif type(print) == "function" then
      -- OC's sandbox ships `print = nil` (machine.lua: "in boot/*_base.lua");
      -- TOS only gains one when compat/init.lua loads, which a low-RAM boot
      -- skips. Without this guard a program's print() would raise "attempt
      -- to call a nil value" from inside the wrapper meant to serve it.
      print(line)
    end
  end

  -- Safe-only meta helpers. The real getmetatable/setmetatable leak the
  -- string metatable (via getmetatable("")) which points at the REAL
  -- string library, letting a sandbox monkey-patch string functions for
  -- everyone. We deny access to any protected metatable (__metatable set)
  -- and we refuse to hand back metatables for raw strings. setmetatable
  -- is still useful on tables the sandbox itself owns, so we leave that
  -- intact but block the string-library attack by forbidding attempts to
  -- reach the string metatable.
  --! On a REAL machine stringMT is nil: OpenComputers' machine.lua wraps
  --! getmetatable so that getmetatable("") answers nil ("don't allow
  --! messing with the string mt"). The comparison below then matched every
  --! ABSENT field -- nil == nil -- so setmetatable refused any metatable
  --! lacking one of __index, __newindex or __metatable, i.e. nearly all of
  --! them: the data loot disk's data.lua, and the printer add-on's own
  --! setmetatable(self, Printer). Off-box Lua has a real string metatable,
  --! so no test ever saw it. Only a value that IS the string library or
  --! its metatable is refused. (test_sandbox_setmetatable_oc.lua)
  local stringMT = getmetatable("")
  local realStringLib = string
  local function refersToString(v)
    if v == nil then return false end
    return v == stringMT or v == realStringLib
  end
  local function safeGetMetatable(v)
    if type(v) == "string" then
      return nil  -- hide the shared string metatable entirely
    end
    local mt = getmetatable(v)
    if stringMT ~= nil and mt == stringMT then return nil end
    return mt
  end
  local function safeSetMetatable(t, mt)
    if type(t) ~= "table" then
      error("bad argument #1 to 'setmetatable' (table expected)", 2)
    end
    if mt ~= nil then
      if type(mt) ~= "table" then
        error("bad argument #2 to 'setmetatable' (nil or table expected)", 2)
      end
      -- Guard against a metatable that aliases the real string library or
      -- its metatable: such a metatable would let sandboxed code reach or
      -- monkey-patch string.* for the whole VM through the metatable chain.
      -- rawget so a hostile metatable on `mt` itself can't hide the field.
      if refersToString(mt)
         or refersToString(rawget(mt, "__index"))
         or refersToString(rawget(mt, "__newindex"))
         or refersToString(rawget(mt, "__metatable")) then
        error("setmetatable: metatable referencing protected library denied", 2)
      end
    end
    return setmetatable(t, mt)
  end

  local sandboxedStringCopy = shallowCopy(string)

  -- Prebuild the safe component/computer tables once so they can be
  -- returned both as globals and via require("component") / require("computer").
  local safeComp, safeCompr
  if caps["component"] then
    safeComp  = componentFieldView(makeSafeComponent(caps, opts))
    safeCompr = makeSafeComputer()
  end
  local prebound = {}
  if safeComp  then prebound.component = safeComp  end
  if safeCompr then prebound.computer  = safeCompr end
  -- A user library loads INSIDE this env, and the require below is built
  -- before the env exists, so it reaches the env through this box.
  local envRef = {}

  local env = {
    -- Base Lua — safe pure functions.
    assert      = assert,
    error       = error,
    pcall       = pcall,
    xpcall      = xpcall,
    type        = type,
    tostring    = tostring,
    tonumber    = tonumber,
    pairs       = pairs,
    ipairs      = ipairs,
    next        = next,
    select      = select,
    unpack      = table.unpack,  -- some programs still expect the 5.1 name
    rawequal    = rawequal,
    rawlen      = rawlen,
    -- rawget/rawset intentionally omitted — a sandbox doesn't need them,
    -- and they can be used to poke at fields that metatables would guard.
    setmetatable = safeSetMetatable,
    getmetatable = safeGetMetatable,

    -- Fresh shallow copies so sandboxes can't mutate each other's libs.
    math        = shallowCopy(math),
    string      = sandboxedStringCopy,
    table       = shallowCopy(table),
    utf8        = utf8 and shallowCopy(utf8) or nil,
    coroutine   = programCoroutine(),
    --! Two globals every OpenComputers program is born with (machine.lua
    --! defines them before any OS runs) and OpenOS code leans on: unicode
    --! for screen-width-aware strings, checkArg at the top of most library
    --! functions. Both are pure; neither was here, so OpenOS code died on
    --! its first unicode.len or checkArg.
    unicode     = unicodeLib and shallowCopy(unicodeLib) or nil,
    checkArg    = sandboxCheckArg,

    -- Bound I/O
    print       = sandboxPrint,
    require     = makeSafeRequire(opts, prebound, envRef),
  }

  envRef.env = env
  if opts.cooperative then cooperative[env] = true end
  env._G = env
  env._ENV = env
  env._VERSION = _VERSION

  -- Session-bound filesystem. Programs that want raw path operations
  -- use this; compat.io/compat.filesystem provide the OpenOS flavor.
  --
  -- fs.read WITHOUT fs.write gets a READER-ONLY view. This used to hand
  -- over the whole securefs surface whenever EITHER cap was present, so
  -- a manifest declaring `capabilities = { "fs.read" }` -- which is what
  -- `pkg info` shows the operator -- could writeFile, remove and rename
  -- anything the invoking user could. securefs still applied the user's
  -- ACLs, so it was not privilege escalation; it was the DECLARATION
  -- being false, which is worse in its own way. The capability list is
  -- the thing an operator reads before installing, and the header of
  -- this very file lists fs.read and fs.write as separate powers.
  --
  -- Found by the in-emulator battery (60-sandbox), which asks the live
  -- sandbox what a cap set actually yields. Every off-box sandbox test
  -- builds an environment by hand and then asserts about the thing it
  -- just built, so none of them could see this.
  if boundFs then
    if caps["fs.write"] then
      env.fs = boundFs
    else
      env.fs = readOnlyFsView(boundFs)
    end
  end

  -- Where the program is: for fs.resolve, for require("shell"), and for every
  -- relative path it gives io (as on OpenOS; the rest of `fs`, and
  -- `filesystem`, count from the root, there too).
  local place = { caps = caps, session = session }
  if opts.liveCwd then
    --! A package's sandbox is built once and shared by everybody who runs one
    --! of its commands, so the folder is asked of the process each time, where
    --! pkg.getCommand puts it. Kept here it was "/" for all, and one program's
    --! setWorkingDirectory was the next one's starting point.
    --! (test_addon_folder.lua)
    local function me()
      local P = package.loaded["kernel.process"]
      return P and P.current and P.current() or nil
    end
    setmetatable(place, {
      __index = function(_, k)
        if k ~= "cwd" then return nil end
        local p = me()
        return p and type(p.cwd) == "string" and p.cwd or "/"
      end,
      __newindex = function(t, k, v)
        if k ~= "cwd" then rawset(t, k, v); return end
        local p = me()
        if p then p.cwd = v end
      end,
    })
  else
    place.cwd = type(opts.cwd) == "string" and opts.cwd or "/"
  end
  opts.place = place
  --! `fs` counts from the root, so a program that takes a file name from its
  --! arguments had no way to know what "notes.txt" meant. fs.resolve makes
  --! any name a full path; on a TOS from before this it only knew "~", and
  --! gives a relative one back as it was. (env.fs is this program's own copy.)
  if type(env.fs) == "table" and env.fs.resolve then
    local tilde = env.fs.resolve
    env.fs.resolve = function(path)
      path = tilde(path)
      if path:sub(1, 1) ~= "/" then path = place.cwd .. "/" .. path end
      return env.fs.normalize(path)
    end
  end

  -- compat.io cap: expose io + trimmed os + filesystem compat module.
  if caps["compat.io"] then
    local ok, compatIo = pcall(require, "compat.io")
    if ok then
      env.io = isolatedModule(compatIo)
      local function here(path)
        if type(path) ~= "string" or path:sub(1, 1) == "/" then return path end
        return place.cwd .. "/" .. path
      end
      for name, at in pairs({ open = 1, lines = 1, input = 1, output = 1 }) do
        if type(compatIo) == "table" and type(compatIo[name]) == "function" then
          env.io[name] = function(...)
            local a = table.pack(...)
            a[at] = here(a[at])
            return compatIo[name](table.unpack(a, 1, a.n))
          end
        end
      end
    end
    env.os = makeSafeOs()
    local okFs, compatFs = pcall(require, "compat.filesystem")
    if okFs then env.filesystem = isolatedModule(compatFs) end
  end

  -- Legacy cap: unlock the full os/io libraries for ported OpenOS
  -- programs that need os.remove etc. Should only be granted when the
  -- user explicitly opts in via a "legacy" flag.
  --
  -- #SEC — DANGER: granting `legacy` is granting "do anything".
  --
  -- The unfiltered `os` table includes os.execute (shells out to the
  -- host) and os.remove (raw filesystem.remove, bypassing securefs and
  -- every ACL we maintain). The unfiltered `io` table includes
  -- io.popen (process spawn with attacker-controlled command) and
  -- io.open with no path validation. Any one of these is sufficient
  -- to fully compromise the kernel sandbox.
  --
  -- This cap exists for porting third-party OpenOS programs whose
  -- author expected the standard library and would otherwise need
  -- per-call rewrites. It is NOT intended for kernel-managed services,
  -- rc.d entries, cron jobs, or modules — any of those should declare
  -- the narrower caps (fs.read, fs.write, component, etc.) they
  -- actually need. There is no granular form of `legacy`; the only
  -- way to grant less than "do anything" is to not grant it at all.
  --
  -- The manifest validator in /tos/kernel/modules.lua deliberately
  -- excludes "legacy" from ALLOWED_MANIFEST_CAPS so a module's
  -- manifest can't request it; granting `legacy` requires hand-built
  -- caller code that explicitly passes it.
  if caps["legacy"] then
    env.os = os
    env.io = io
    -- Audit-trail: every legacy build leaves a log entry so an operator
    -- can cross-check what was granted that. pcall-require so a tight
    -- low-memory boot that skipped the log module doesn't crash here.
    local okLog, logMod = pcall(require, "kernel.log")
    if okLog and logMod and logMod.warn then
      logMod.warn("sandbox", "Built env with legacy cap — full os/io exposed")
    end
  end

  --! A runner that hands the program an output function (the shell does:
  --! stdout = o(line)) is saying where the program's output goes. print
  --! always went there; io.write, io.stdout and io.stderr went to
  --! compat.term -- straight onto the GPU -- and the shell's repaint wiped
  --! them, so the data loot disk's base64 ran and showed nothing on either
  --! shell (headless machine, 2026-10-09). Now all of them feed ONE line
  --! sink, so io.write("a") print("b") keeps its order, and a last line
  --! with no newline comes out when the runner calls sandbox.finish(env).
  --! The program also gets its OWN default streams. compat.io keeps them
  --! per process, and a PATH program runs inline in the shell's process, so
  --! one program's io.output(f) used to become the shell's -- and the next
  --! program run from it wrote into f. (test_sandbox_openos_names.lua)
  if caps["compat.io"] and not caps["legacy"] and type(opts.stdout) == "function"
     and type(env.io) == "table" then
    local okB, bufferMod = pcall(require, "compat.buffer")
    if okB and type(bufferMod) == "table" and type(bufferMod.new) == "function" then
      local stdout, pending = opts.stdout, ""
      local function emit(text)
        -- Not pending any more while it is printed: ^C^C can end the program
        -- there, and finish() would print the line a second time.
        text, pending = pending .. text, ""
        local start = 1
        while true do
          local nl = text:find("\n", start, true)
          if not nl then break end
          stdout(text:sub(start, nl - 1))
          start = nl + 1
        end
        pending = text:sub(start)
      end
      local function sinkStream()
        return bufferMod.new("w", { write = function(_, data) emit(data) end,
                                    close = function() end })
      end
      local real = env.io
      local out, errS = sinkStream(), sinkStream()
      local D = { input = real.stdin, output = out }
      local function isStd(s) return s == out or s == errS or s == real.stdin end
      local function swap(field, file, mode)
        if type(file) == "string" then
          local f, e = real.open(file, mode)
          if not f then error(e, 3) end
          file = f
        end
        local old = D[field]
        if old ~= file and not isStd(old) and type(old) == "table"
           and type(old.close) == "function" then
          pcall(old.close, old)
        end
        D[field] = file
      end
      env.io = setmetatable({
        stdout = out,
        stderr = errS,
        output = function(file) if file then swap("output", file, "w") end; return D.output end,
        input  = function(file) if file then swap("input", file, "r") end; return D.input end,
        write  = function(...) return D.output:write(...) end,
        read   = function(...) return D.input:read(...) end,
        lines  = function(path, ...)
          if path == nil then return D.input:lines() end
          return real.lines(path, ...)
        end,
        close  = function(file)
          file = file or D.output
          if isStd(file) then return true end
          return file:close()
        end,
      }, { __index = real, __metatable = false })
      printSink = function(line) emit(line .. "\n") end
      opts.emit = emit   -- term.write's way in, above
      -- A program this one runs prints here, and asks through here.
      opts.place.child = function()
        return {
          stdout = function(line) emit(line .. "\n") end,
          beforeRead = function(partial)
            if partial and partial ~= "" then emit(partial) end
            opts.flushForRead()
          end,
        }
      end
      --! A program that asks a question has written it with no newline, so
      --! it sat in `pending` while the read waited: on the shell's screen,
      --! nothing at all, and the machine looked hung. Before a read the
      --! partial line goes out, and the runner is told so that it can say
      --! where the typing should appear.
      opts.flushForRead = function()
        local partial = pending
        pending = ""
        if opts.beforeRead then opts.beforeRead(partial)
        elseif partial ~= "" then stdout(partial) end
      end
      local plainRead = env.io.read
      env.io.read = function(...)
        opts.flushForRead()
        return plainRead(...)
      end
      finishers[env] = function()
        if pending ~= "" then
          local last = pending
          pending = ""
          stdout(last)
        end
      end
    end
  end

  -- component cap: filtered component + trimmed computer API.
  if caps["component"] then
    env.component = safeComp
    env.computer  = safeCompr
  end

  -- load cap: dynamic code evaluation, for REPLs and debuggers.
  -- #SEC — The previous implementation honored an arbitrary env passed
  -- by the sandboxed caller (`e or env`), which let a program with the
  -- load cap pass in the real `_G` (or any other table) and escape the
  -- sandbox entirely. We now always force the sandbox env: a sandboxed
  -- REPL evaluates its input in the SAME environment as the REPL
  -- itself, never a richer one. mode is also pinned to "t" (text only)
  -- so bytecode attacks aren't reintroduced via a creative mode flag.
  if caps["load"] then
    env.load = function(chunk, name, _mode, _e)
      return sandbox.load(chunk, name, env)
    end
    env.loadstring = env.load
  end

  -- notify cap: let a sandboxed program put a DOS-style dialog box in the
  -- operator's face, instead of only writing to the output area above the
  -- command line. Gated because interrupting someone is a privilege — but
  -- a SAFE one to grant, because kernel.notify's rate limits are enforced
  -- inside post() and there is no way to opt out of them from here.
  --
  -- Deliberately a NARROWED surface, not the module: post/result only. A
  -- sandboxed program may raise its own notices and read its own answers;
  -- it may not read the queue (other programs' notices are none of its
  -- business), settle someone else's dialog, or _reset the facility.
  -- Follows the crypto/vault precedent — inject a global, don't unlock
  -- require().
  if caps["notify"] then
    local okN, nf = pcall(require, "kernel.notify")
    if okN and nf and nf.post then
      -- #SEC — result() is scoped to THIS sandbox's OWN notices. Notice ids
      -- are a single global monotonic sequence and nf.result reads a shared
      -- table, so forwarding an arbitrary id let a program read the
      -- operator's button choice for ANY notice — including ones another
      -- program or another seat's user posted — by walking the id space.
      -- kernel.notify's header and this cap's own contract both say a
      -- program may "read its OWN answers"; hold to that literally by only
      -- answering for ids that post() handed back through this wrapper.
      local ownIds = {}
      env.notify = {
        post = function(spec)
          if type(spec) ~= "table" then return nil, "spec must be a table" end
          -- Stamp the source from the PACKAGE NAME, ignoring any `from` the
          -- program supplied: the operator must be able to trust that the
          -- name on an interrupting dialog is really who raised it. It is
          -- also the per-source rate-limit key, so letting a program choose
          -- it would let one program evade its own gap by rotating names.
          local copy = {}
          for k, v in pairs(spec) do copy[k] = v end
          local pkgName = opts.pkgName
          copy.from = (type(pkgName) == "string"
            and pkgName:match("^[%w][%w%-]*$")) and pkgName or "package"
          local id, err = nf.post(copy)
          if id ~= nil then ownIds[id] = true end
          return id, err
        end,
        result = function(id)
          if not ownIds[id] then return nil end  -- not ours: no answer
          return nf.result(id)
        end,
      }
    end
  end

  -- net cap: expose the net module. The net module itself may
  -- check per-call permissions in a later phase.
  if caps["net"] then
    local ok, net = pcall(require, "kernel.net")
    if ok then
      -- rc.d services keep the whole module: they arm themselves
      -- (setServiceArm) and run the transfer/remote handlers.
      env.net = opts.allowUserLibs and isolatedModule(net) or netFacade(net)
    end
  end

  -- ipc:<name> caps: call that one service's endpoint, as the session this
  -- program runs under. Plain data only, copied both ways (kernel/ipc.lua).
  do
    local reach = nil
    for k in pairs(caps) do
      local name = type(k) == "string" and k:match("^ipc:(.+)$")
      if name then reach = reach or {}; reach[name] = true end
    end
    local okI, kipc = false, nil
    if reach then okI, kipc = pcall(require, "kernel.ipc") end
    if okI and kipc then
      env.ipc = {
        call = function(name, ...)
          if not reach[name] then
            return nil, "this program may not reach '" .. tostring(name) .. "'"
          end
          --! A package command's env has no session of its own: it is built
          --! once and shared by everyone who runs it (kernel/pkg.lua). The
          --! caller is then whoever the running process belongs to, as
          --! securefs has it. Asking nobody made every such call tier 0.
          local who = session
          if who == nil then
            local okP, procMod = pcall(require, "kernel.process")
            who = okP and procMod and procMod.currentSession and procMod.currentSession() or nil
          end
          -- The answer may take its time (a model's, a cluster's), and ^C^C
          -- is then for this program.
          local P = package.loaded["kernel.process"]
          if P and P.asProgram then return P.asProgram(kipc.call, name, who, ...) end
          return kipc.call(name, who, ...)
        end,
      }
    end
  end

  -- internet cap: outbound access to the real world.
  --
  --! Exposes the KERNEL WRAPPER (bounded reads, timeouts, http/https only),
  --! which is what well-behaved code and TOS's own callers should use. It
  --! does NOT make those bounds a containment boundary: this same cap is
  --! what unlocks the raw `internet` component type above, because an
  --! OpenOS program doing require("internet") reaches for the card
  --! directly and compat would be a fiction without it. The capability
  --! grant is the boundary; the bounds are there so honest code cannot
  --! accidentally OOM a 192 KB machine on somebody's web page.
  if caps["internet"] then
    local ok, inet = pcall(require, "kernel.internet")
    if ok and inet then
      env.internet = {
        get      = function(url, o) return inet.get(url, o) end,
        --! #SEC — a download lands through THIS program's securefs, and only
        --! with fs.write. internet.download writes with the fs it is handed
        --! and leaves vetting the path to its caller; this wrapper was that
        --! caller and vetted nothing, so every download went through the RAW
        --! kernel fs: any package declaring `internet` could replace
        --! /tos/kernel/init.lua, /etc/users.dat or an /etc/rc.d script with
        --! bytes it served, past every ACL and the protected-path guard.
        --! `internet` is network reach; writing files is fs.write's. Only the
        --! request options are forwarded, and `fs` is set last, so a caller
        --! cannot hand in a filesystem of its own. (test_sandbox_internet_download.lua)
        download = function(url, dest, o)
          if not (caps["fs.write"] and boundFs) then
            return false, "internet.download needs the fs.write capability"
          end
          local req = {}
          if type(o) == "table" then
            for _, k in ipairs({ "maxBytes", "timeout", "headers", "method", "body" }) do
              req[k] = o[k]
            end
          end
          req.fs = boundFs
          return inet.download(url, dest, req)
        end,
        socket   = function(addr, port) return inet.socket(addr, port) end,
        status   = function() return inet.status() end,
        available = function() return inet.available() end,
        --! Another machine's card, through webproxyd (kernel.internet says
        --! why the exchange lives in the kernel). Still `internet`: a machine
        --! with no card and no proxy cannot browse, and nothing in a program
        --! changes that. Only maxBytes is forwarded.
        viaProxy = function(proxy, url, o)
          return inet.viaProxy(proxy, url,
            { maxBytes = type(o) == "table" and o.maxBytes or nil })
        end,
        proxyStatus = function(proxy) return inet.proxyStatus(proxy) end,
        proxies  = function() return inet.proxies() end,
      }
    end
  end

  -- swap cap: disk-backed "slow RAM" tables. We expose ONLY the
  -- self-namespacing table API — each swap.table() gets a private key
  -- namespace, so one sandboxed program can't read or clobber another's
  -- (or the kernel's) swap keys. The raw global key/value store is
  -- deliberately NOT exposed for that reason. Total disk use stays bounded
  -- by the kernel's swap cap; an over-budget write surfaces as a normal
  -- "swap full" error rather than corrupting anything.
  if caps["swap"] then
    local ok, sw = pcall(require, "kernel.swap")
    if ok and sw and sw.table then
      env.swap = {
        table     = function(o) return sw.table(o) end,
        freeTable = function(p) return sw.freeTable(p) end,
        usage     = sw.usage,
      }
    end
  end

  -- vault cap: passphrase-encrypted blobs (used by the tape package's
  -- encrypt/decrypt commands). We expose ONLY the pure data-in/data-out
  -- trio — encrypt(plaintext, passphrase[, opts]), decrypt(blob,
  -- passphrase), isEncrypted(s). All three operate exclusively on
  -- caller-supplied strings with a caller-supplied passphrase: no
  -- filesystem access, no keychain, no ambient key material — so the
  -- grant adds crypto capability without widening any other surface.
  if caps["vault"] then
    local ok, v = pcall(require, "kernel.vault")
    if ok and v and v.encrypt and v.decrypt then
      env.vault = {
        encrypt     = function(plaintext, passphrase, o) return v.encrypt(plaintext, passphrase, o) end,
        decrypt     = function(blob, passphrase) return v.decrypt(blob, passphrase) end,
        isEncrypted = function(s) return v.isEncrypted(s) end,
      }
    end
  end

  -- crypto cap: keyed-integrity primitives (used by tape-authenticator's
  -- HMAC keycards). Like vault, the exposed functions are pure
  -- data-in/data-out: hash(s), hmac(key, msg), ctEquals(a, b), and
  -- random(n) (CSPRNG bytes via crypto.salt). Password hashing, the
  -- cipher surface, and entropy export stay kernel-only.
  --
  -- crypto.secret() — the one stateful member — returns a 32-byte
  -- machine secret OWNED BY THIS PACKAGE, minted on first use and kept
  -- at /var/pkg/secrets/<pkgName> via the RAW kernel fs (the store is
  -- kernel-owned; user ACLs don't apply, the gate below does):
  --   * isolation — the scope is opts.pkgName, threaded in by
  --     kernel.pkg's loader, NOT caller-supplied; package A can never
  --     name (and thus never read) package B's secret, and a sandbox
  --     built without a pkgName has no secret() at all.
  --   * privilege — resolved against the LIVE session per call (same
  --     pattern as securefs): ADMIN+ tier or a kernel/login
  --     pseudo-session is required, failing closed with no session.
  --     A guest at the same seat can therefore verify nothing and
  --     mint nothing; key minting/verification is an operator action.
  if caps["crypto"] then
    local okC, kcrypto = pcall(require, "kernel.crypto")
    if okC and kcrypto and kcrypto.hmac then
      env.crypto = {
        hash     = function(s) return kcrypto.hash(s) end,
        hmac     = function(key, msg) return kcrypto.hmac(key, msg) end,
        ctEquals = function(a, b) return kcrypto.ctEquals(a, b) end,
        random   = function(n) return kcrypto.salt(n) end,
      }
      local pkgName = opts.pkgName
      if type(pkgName) == "string" and pkgName:match("^[%w][%w%-]*$") then
        env.crypto.secret = function()
          -- Live principal, fail closed (mirrors securefs.sessionOf).
          local sess = nil
          local okP, procMod = pcall(require, "kernel.process")
          if okP and procMod and procMod.currentSession then
            sess = procMod.currentSession()
          end
          if not sess then
            local usersMod = _G._TOS and _G._TOS.users
            if not usersMod then
              local okU, u = pcall(require, "kernel.users")
              if okU then usersMod = u end
            end
            if usersMod and usersMod.currentSession then
              sess = usersMod.currentSession()
            end
          end
          local allowed = sess and (sess.isKernel or sess.isLogin
            or (type(sess.tier) == "number" and sess.tier >= 2))
          if not allowed then
            return nil, "crypto.secret requires an admin session"
          end
          local okF, kfs = pcall(require, "kernel.fs")
          if not okF or not kfs then return nil, "fs unavailable" end
          local dir  = "/var/pkg/secrets"
          local path = dir .. "/" .. pkgName
          if kfs.exists(path) then
            local data = kfs.readFile(path)
            if data and #data >= 16 then return data end
            return nil, "secret unreadable"
          end
          if not kfs.exists(dir) then kfs.makeDirectory(dir) end
          local secret = kcrypto.salt(32)
          local wOk, wErr = kfs.writeFile(path, secret)
          if not wOk then return nil, "cannot store secret: " .. tostring(wErr) end
          return secret
        end
      end
    end
  end

  return env
end

-- ============================================================
-- sandbox.run(src, chunkname, opts, ...) -> ok, result
-- Convenience wrapper: build env, load source, pcall.
-- ============================================================
function sandbox.run(src, chunkname, opts, ...)
  local env = sandbox.build(opts)
  local fn, err = sandbox.load(src, chunkname, env)
  if not fn then
    return false, "compile error: " .. tostring(err)
  end
  return pcall(fn, ...)
end

--- A program has ended (however it ended): flush the last line it wrote
--- without a newline to the runner's stdout. Runners that pass `stdout`
--- call this; for any other env it does nothing.
function sandbox.finish(env)
  local f = finishers[env]
  if f then
    finishers[env] = nil
    pcall(f)
  end
end

--- Did a program's error come from os.exit? Returns its status -- the
--- code it passed, or true for a bare os.exit() -- or nil for a real error.
function sandbox.exitStatus(err)
  if type(err) == "table" and rawget(err, EXIT_KEY) == true then
    local code = rawget(err, "code")
    if code == nil then return true end
    return code
  end
  return nil
end

--- How a runner reports a program's end: (text, isError), or nil when there
--- is nothing to say. os.exit() / exit(true) / exit(0) is a clean end; any
--- other status is reported, dimly, as a status rather than as an error.
function sandbox.describeEnd(ok, result)
  if ok then
    --! A returned string, number or boolean is shown (`run` on a one-line
    --! `return 2 + 2` says 4). Anything else is not output: a program that
    --! ends `return M` because it doubles as a library (the OpenOS cluster
    --! worker setup does) printed "table: 000001ddb4ee7430" under its own
    --! messages (headless machine, 2026-10-09). OpenOS shows neither.
    local t = type(result)
    if t == "string" or t == "number" or t == "boolean" then return tostring(result), false end
    return nil
  end
  if result == "interrupted" then return "^C", false end   -- proc.asProgram's
  local code = sandbox.exitStatus(result)
  if code == nil then return tostring(result), true end
  if code == true or code == 0 then return nil end
  return "exited with status " .. tostring(code), false
end

-- ============================================================
-- Audit mode (pkg audit)
-- ============================================================
--! A package root has put under audit runs with what it declared, and with
--! every other auditable capability as well. Each use of something only an
--! undeclared one supplies is recorded instead of refused: the way to learn
--! what a package really needs before granting it. It is root's, for one
--! package, and ends at reboot (kernel/pkg.lua).
--!
--! What an undeclared capability supplies is found by building once more with
--! it and keeping only what that build adds to the declared one, so a record
--! names the capability that would be needed. A capability that changes how
--! something already there behaves, rather than adding to it, cannot be seen
--! this way: the peripheral ones gate on the process, and ipc is scoped, so
--! neither is here. legacy never is.
--!
--! Additions go into a copy of a table, never the table: env.string and its
--! kind are the real shared libraries, and writing into them would change
--! them for everything on the machine.
sandbox.AUDITABLE = { "fs.read", "fs.write", "component", "compat.io", "load",
  "net", "swap", "internet", "vault", "crypto", "notify" }

local function watched(v, cap, name, record, seen)
  if type(v) == "function" then
    return function(...) record(cap, name); return v(...) end
  end
  if type(v) ~= "table" then return v end
  seen = seen or {}
  if seen[v] then return seen[v] end
  if getmetatable(v) == nil then
    local t = {}
    seen[v] = t
    for k, x in pairs(v) do t[k] = watched(x, cap, name .. "." .. tostring(k), record, seen) end
    return t
  end
  --! A table with a metatable is answered through it, as `component` is, so
  --! it is watched on the way out rather than copied: a copy would lose what
  --! its metatable does, and a use would go unrecorded.
  local proxy = setmetatable({}, {
    __index = function(_, k)
      local x = v[k]
      if type(x) == "function" then
        return function(...) record(cap, name .. "." .. tostring(k)); return x(...) end
      end
      return x
    end,
    __newindex = function(_, k, x) v[k] = x end,
    __pairs = function() return pairs(v) end,
    __len = function() return #v end,
  })
  seen[v] = proxy
  return proxy
end
sandbox._watched = watched

--- The environment for a package under audit. record(cap, name) is called on
--- every use of something the declared capabilities do not supply.
function sandbox.buildAudit(opts, record)
  local declared = opts.caps or {}
  local env = sandbox.build(opts)
  for _, cap in ipairs(sandbox.AUDITABLE) do
    if not declared[cap] then
      local caps, o = {}, {}
      for k, v in pairs(declared) do caps[k] = v end
      caps[cap] = true
      for k, v in pairs(opts) do o[k] = v end
      o.caps = caps
      local wide = sandbox.build(o)
      for k, v in pairs(wide) do
        local mine = rawget(env, k)
        if mine == nil then
          rawset(env, k, watched(v, cap, tostring(k), record))
        elseif type(mine) == "table" and type(v) == "table" and getmetatable(mine) == nil then
          local copy
          for sk, sv in pairs(v) do
            if rawget(mine, sk) == nil then
              if not copy then
                copy = {}
                for ck, cv in pairs(mine) do copy[ck] = cv end
              end
              copy[sk] = watched(sv, cap, tostring(k) .. "." .. tostring(sk), record)
            end
          end
          if copy then rawset(env, k, copy) end
        end
      end
    end
  end
  return env
end

return sandbox
