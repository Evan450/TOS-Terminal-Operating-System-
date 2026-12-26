-- SPDX-License-Identifier: GPL-3.0-or-later
-- Copyright (C) 2026 Discover! Interactive
-- ╔══════════════════════════════════════════════════════════════╗
-- ║  `rbmk` — operator command for the RBMK controller           ║
-- ║                                                              ║
-- ║    rbmk survey            find the console, prove it is      ║
-- ║                           linked, scan the core once, and    ║
-- ║                           report how the driver binds        ║
-- ║    rbmk status            live reading + safety evaluation   ║
-- ║    rbmk limits            show the active limits             ║
-- ║    rbmk scram             manual shutdown (anybody)          ║
-- ║    rbmk guard [on|off]    what the operator agent may do     ║
-- ║                           here, and the switch (admin)       ║
-- ║    rbmk skala [--wall]    the SKALA information panel        ║
-- ║                           (--net to watch a remote reactor)  ║
-- ║    rbmk wall              what each screen would show        ║
-- ║                                                              ║
-- ║  `survey` is the first thing to run: the driver (core.NTM)   ║
-- ║  was read off the mod's bytecode, never run in a world, and  ║
-- ║  this is where "the methods exist" becomes "the console is   ║
-- ║  linked and the core scans". A getter-style console (the     ║
-- ║  "hbm-generic" profile) still binds from /etc/rbmk.cfg.      ║
-- ║                                                              ║
-- ║  Full-priv library (loaded by the base shell / rc via the    ║
-- ║  real require), so kernel.* is available here.               ║
-- ╚══════════════════════════════════════════════════════════════╝

local core = require("rbmk.core")

local M = {}

local function firstRequire(...)
  for i = 1, select("#", ...) do
    local ok, mod = pcall(require, (select(i, ...)))
    if ok and mod then return mod end
  end
end
local component = firstRequire("component")
local fs        = firstRequire("kernel.fs", "filesystem")

local CFG_PATH = "/etc/rbmk.cfg"

-- ── Config ─────────────────────────────────────────────────────────
-- fs.readFile + text-only load (never `loadfile`: at rc time that
-- global doesn't exist — the cluster lesson).
--! And why it could not be read, when there is a file and it could not: the
--! limits and the AZ-5 line in it are then not in force, and the defaults
--! used to take their place without a word. (test_reactor_faults.lua)
--- `path`: another of this package's configs; /etc/rbmk.cfg without it.
local function loadCfg(path)
  path = path or CFG_PATH
  if not (fs and fs.exists and fs.exists(path) and fs.readFile) then return {} end
  local src = fs.readFile(path)
  if type(src) ~= "string" then return {}, "it cannot be read" end
  local chunk, err = load(src, "=" .. path, "t", {})
  if not chunk then return {}, tostring(err) end
  local ok, res = pcall(chunk)
  if ok and type(res) == "table" then return res end
  return {}, ok and "it returns no table" or tostring(res)
end
M.loadCfg = loadCfg

local function activeProfile(cfg)
  -- An operator-supplied profile (post-survey) always wins over the
  -- shipped candidates.
  if type(cfg.profile) == "table" then return cfg.profile end
  return core.PROFILES[cfg.profileName or "hbm-ntm"]
    or core.PROFILES["hbm-ntm"]
end
M.activeProfile = activeProfile

-- ── Component discovery ────────────────────────────────────────────
-- Any component whose type LOOKS like a reactor console. Deliberately
-- broad: we don't know the real type name, so we surface candidates and
-- let the operator confirm rather than silently finding nothing.
local function candidates(profile)
  local out = {}
  if not (component and component.list) then return out end
  local want = {}
  for _, t in ipairs((profile and profile.componentTypes) or {}) do
    want[t:lower()] = true
  end
  for addr, ctype in component.list() do
    local lc = tostring(ctype):lower()
    local hit = want[lc]
    if not hit then
      -- Fuzzy: anything mentioning rbmk / reactor / nuclear is worth showing.
      hit = lc:find("rbmk", 1, true) or lc:find("reactor", 1, true)
        or lc:find("nuclear", 1, true) or lc:find("ntm", 1, true)
    end
    if hit then out[#out + 1] = { address = addr, type = ctype, exact = want[lc] == true } end
  end
  --! Components come in no particular order. When another machine of the
  --! mod's in reach (a crane console, a tank) came first, it was taken for
  --! the console: the controller refused to start and `rbmk scram` pressed
  --! nothing. (test_reactor_faults.lua)
  table.sort(out, function(a, b)
    if a.exact ~= b.exact then return a.exact end
    return tostring(a.address) < tostring(b.address)
  end)
  return out
end
M.candidates = candidates

--- The console to use: the one `address` in the config pins, or the first
--- of the right type. nil and why when it is not here. A pinned one that is
--- missing is not replaced by another, which may be another reactor's.
--- The third value is how many of the right type there were to choose from.
function M.console(cfg, profile)
  local cands = candidates(profile)
  local pin = cfg.address ~= nil and tostring(cfg.address):lower() or ""
  if pin ~= "" then
    for _, c in ipairs(cands) do
      if tostring(c.address):lower():sub(1, #pin) == pin then return c end
    end
    return nil, "the console " .. pin .. " that " .. CFG_PATH .. " names is not here"
  end
  if #cands == 0 then return nil, "no console found" end
  local n = 0
  for _, c in ipairs(cands) do if c.exact then n = n + 1 end end
  if n > 0 then return cands[1], nil, n end
  -- None of a type the profile names: the first it can read a core from.
  for _, c in ipairs(cands) do if M.readable(c, profile) then return c, nil, 0 end end
  return cands[1], nil, 0
end

--- Can a temperature be read from this component with this profile?
function M.readable(c, profile)
  return (core.bindingUsable(core.bind(profile, M.methodsOf(c.address)), false))
end

-- The method list of a live component. OC exposes this via
-- component.methods(addr) — NOT by iterating a proxy (a proxy's fields
-- are callables whose names you can read, but methods() is the
-- documented surface and the one that works for data-card-style
-- components; see the kernel's own tier-detection note).
local function methodsOf(addr)
  local names = {}
  if component and component.methods then
    local ok, m = pcall(component.methods, addr)
    if ok and type(m) == "table" then
      for k, v in pairs(m) do
        if type(k) == "string" then names[#names + 1] = k
        elseif type(v) == "string" then names[#names + 1] = v end
      end
    end
  end
  if #names == 0 and component and component.proxy then
    local ok, px = pcall(component.proxy, addr)
    if ok and type(px) == "table" then
      for k, v in pairs(px) do
        --! A real proxy's methods are callable tables, not functions.
        local mt = type(v) == "table" and getmetatable(v)
        if type(k) == "string"
           and (type(v) == "function" or (type(mt) == "table" and mt.__call)) then
          names[#names + 1] = k
        end
      end
    end
  end
  table.sort(names)
  return names
end
M.methodsOf = methodsOf

-- ── Reading telemetry ──────────────────────────────────────────────
--- Read a snapshot through a binding. Every call is pcall'd: a console
--- that vanishes mid-poll must produce a MISSING reading (which the
--- safety rules treat as a scram condition), never an unhandled error
--- inside the control loop.
---
--- Returns (snap, cols). `cols` is the per-channel array when the binding
--- is the NTM console driver -- its one scan yields both the scalars and
--- the map, so the caller must not scan a second time for the picture --
--- and nil for a getter-style binding.
function M.read(proxy, binding)
  if binding and binding.driver == "ntm-console" then
    local get = proxy and proxy[binding.columns]
    if not get then return core.normalize({}), {} end
    local snap, cols = core.scanCore(function(x, y) return get(x, y) end)
    return core.normalize(snap), cols
  end
  local raw = {}
  if binding.bulk then
    local ok, t = pcall(proxy[binding.bulk])
    if ok and type(t) == "table" then
      for k, v in pairs(t) do raw[k] = v end
    end
  end
  for logical, method in pairs(binding.bound or {}) do
    if logical ~= "scram" and proxy[method] then
      local ok, v = pcall(proxy[method])
      if ok and v ~= nil then raw[logical] = v end
    end
  end
  return core.normalize(raw)
end

--- Read the per-channel core map, for the SKALA panel. Returns an
--- array (possibly empty). DISPLAY-ONLY: a console with no column
--- accessor is still fully supervised — see core.bind's note on why
--- `columns` is not part of the LOGICAL set.
---
--- pcall'd like every other read: a console that vanishes mid-poll must
--- yield an empty map, not an error inside a redraw loop.
function M.readColumns(proxy, binding, grid)
  if not (proxy and binding and binding.columns) then return {} end
  local m = proxy[binding.columns]
  if not m then return {} end
  local ok, raw = pcall(m)
  if not ok or type(raw) ~= "table" then return {} end
  return core.normalizeColumns(raw, grid)
end

-- A raised error without the file and line in front of it: a display cuts
-- a reason at 120 characters, and the words are the part to keep.
local function said(e) return (tostring(e):gsub("^[^\n]-:%d+: ", "")) end

--- Send one rod group to a level: 0 is fully in, 1 fully out. `rods` is a
--- colour (0 to 4) or "all". Returns true, or false and what the console
--- said. The caller is rbmk-controld's moveRods and nobody else: this one
--- checks nothing.
function M.setRods(proxy, binding, rods, level)
  local name = binding and (rods == "all" and binding.setAll or rods ~= "all" and binding.setColor)
  local m = name and proxy and proxy[name]
  if not m then return false, "the console has no method to set a rod level" end
  local ok, res
  if rods == "all" then ok, res = pcall(m, level) else ok, res = pcall(m, rods, level) end
  --! As with AZ-5: "there was no such rod" is a returned string, not an
  --! error, and success is an empty result.
  if ok and res == nil then return true end
  return false, name .. (ok and " refused (" .. tostring(res) or " failed (" .. said(res)) .. ")"
end

--- The hard-wired AZ-5 line of the config: the side to drive (a number, and
--- its card), nil when none is set, or nil and why the one that is set cannot
--- work.
--! Asked wherever the line is counted on, not only when it is needed. A side
--! by its name ("back") or out of range was no side to the SCRAM and still "a
--! SCRAM path" to the service, which then supervised a reactor it had no way
--! to shut down. (test_reactor_faults.lua)
function M.az5(cfg)
  local v = cfg and cfg.az5RedstoneSide
  if v == nil then return nil end
  local sides = firstRequire("compat.sides", "sides")
  local side = tonumber(v) or (type(v) == "string" and sides and sides[v:lower()])
  if type(side) ~= "number" or side % 1 ~= 0 or side < 0 or side > 5 then
    return nil, "az5RedstoneSide = " .. tostring(v) .. " in " .. CFG_PATH .. " is not a side (0 to 5, or a name such as \"back\")"
  end
  local addr = component and component.list and component.list("redstone")()
  local ok, card = pcall(component.proxy, addr or "")
  if not (addr and ok and card and card.setOutput) then
    return nil, "no redstone card or I/O block for the AZ-5 line"
  end
  return math.floor(side), nil, card
end

--- Fire the shutdown. Returns (ok, how); `how` names every path that was
--- tried and what came of it, so a failure can be put right. Tries the
--- console method, then the redstone AZ-5 backup line — Plan.md §Safety rule 2 requires SCRAM
--- to work with the network down, so both paths are local.
function M.scram(proxy, binding, cfg)
  local fired, how = false, {}
  if binding and binding.bound and binding.bound.scram and proxy then
    local m = proxy[binding.bound.scram]
    if m then
      --! pressAZ5 does not raise when it finds nothing to drive: it
      --! RETURNS the string "No control rods found". A call that "worked"
      --! and moved no rod is not a SCRAM, so any first result other than
      --! nothing or `true` (a getter-style console saying yes) is a failure,
      --! and the redstone line below still gets its turn.
      local ok, res = pcall(m, true)
      if ok and (res == nil or res == true) then
        fired = true; how[#how + 1] = "console." .. binding.bound.scram
      elseif ok then
        how[#how + 1] = "console." .. binding.bound.scram .. " refused (" .. tostring(res) .. ")"
      else
        how[#how + 1] = "console." .. binding.bound.scram .. " failed (" .. said(res) .. ")"
      end
    end
  end
  local side, bad, card = M.az5(cfg)
  if side then
    local ok, err = pcall(card.setOutput, side, 15)
    if ok then fired = true; how[#how + 1] = "redstone side " .. side
    else how[#how + 1] = "redstone side " .. side .. " failed (" .. said(err) .. ")" end
  elseif bad then
    how[#how + 1] = bad
  end
  if #how == 0 then how[1] = "no console method and no redstone AZ-5 line" end
  return fired, table.concat(how, " + ")
end

--- AZ-5 with no controller running: find the console and press it. The
--- redstone line gets its turn whether there is a console or not.
function M.scramNow()
  local cfg = loadCfg()
  local profile = activeProfile(cfg)
  local target, missing = M.console(cfg, profile)
  local okP, proxy
  if target then okP, proxy = pcall(component.proxy, target.address) end
  local fired, how = M.scram(okP and proxy or nil, target and core.bind(profile, methodsOf(target.address)), cfg)
  return fired, (missing and not fired) and missing .. "; " .. how or how
end

--- What the supervising service on this machine has DONE, which is not in
--- the readings: a reactor that reads OK may be scrammed, and one at its
--- limit may have refused to be. {} when the service was never loaded, and
--- asking does not load it.
function M.service()
  local svc = package and package.loaded and package.loaded["rbmk-controld"]
  local st = type(svc) == "table" and svc.state and svc.state()
  return type(st) == "table" and st or {}
end

--- A SCRAM that has worked, in words, for whoever only sees the readings.
function M.scrammed(svc)
  return "SCRAM fired (" .. tostring(svc.scramWhy) .. "); restart the service to clear it"
end

-- ── `rbmk guard` ───────────────────────────────────────────────────

local function out(level) return string.format("%d%%", math.floor((tonumber(level) or 0) * 100 + 0.5)) end

--- The caller, and whether they are an admin. The shell says who is at the
--- seat; an older TOS does not, and then the running process does.
local function admin(ctx)
  local s = ctx.session
  if type(s) ~= "table" then
    local u = firstRequire("kernel.users")
    local ok, cur = pcall(function() return u.currentSession() end)
    s = ok and cur or nil
  end
  return type(s) == "table" and (tonumber(s.tier) or 0) >= 2, type(s) == "table" and s.user or nil
end

local function guardCmd(args, o, ctx)
  local DIM, WARN, RED, OK_, HEAD = 0xAAAAAA, 0xFFAA00, 0xFF0000, 0x00FF00, 0x00AAFF
  local g = package and package.loaded and package.loaded["reactor-guard"]
  local up = type(g) == "table" and g.running and g.running()
  local word = args[2] and tostring(args[2]):lower() or nil

  if word == "on" or word == "off" then
    if not up then o("reactor-guard is not running: there is nothing to switch.", WARN); return end
    local may, who = admin(ctx)
    if not may then o("Switching the guard needs an admin. Anybody may run `rbmk scram`.", RED); return end
    g.setEnabled(word == "on", who)
    local s = g.status()
    if word == "on" then o("The operator agent may ask for rod levels again.", OK_)
    elseif s.setpoint then o("Off, but the console would not take the rods back. Trying again every poll: see `log`.", RED)
    else
      o("The operator agent is off at this reactor" .. (s.last and s.last.why == "off"
        and (", and its rods are going in to " .. out(s.last.level) .. " out.") or "."), OK_)
    end
    if word == "off" then o("It stays off, across a restart too, until `rbmk guard on`.", DIM)
    else o("With ai_enabled = false in /etc/reactor-guard.cfg this lasts until the service is started again.", DIM) end
    return
  elseif word and word ~= "status" then
    o("Usage: rbmk guard | rbmk guard on | rbmk guard off", DIM)
    return
  end

  if not up then
    o("Reactor guard: not running. Nothing that arrives over the network can move a rod.", HEAD)
    --! After a power cut with the file half-written, "fill that in" was all
    --! this said about a guard that had been running.
    local _, bad = loadCfg("/etc/reactor-guard.cfg")
    if bad then
      o("It cannot start, because /etc/reactor-guard.cfg is damaged:", WARN)
      o("  " .. bad, WARN)
      o("Mend the file, then: service start reactor-guard", DIM)
      return
    end
    o("It lets the cluster's operator agent ask for a rod level inside limits you write in", DIM)
    o("/etc/reactor-guard.cfg. To use it, fill that in, then: service start reactor-guard", DIM)
    return
  end
  local s, d = g.status(), g.detail()
  local function row(name, text, col) o(string.format("  %-9s %s", name, text), col or 0xFFFFFF) end
  o("Reactor guard: " .. (s.enabled and "on" or "OFF (`rbmk guard on` to switch it on)"), s.enabled and HEAD or WARN)
  if not s.enabled then row("why", s.off and (g.OFF[s.off] or s.off) or "ai_enabled is false in /etc/reactor-guard.cfg", WARN) end
  row("master", tostring(d.master):sub(1, 8) .. " may ask for " .. core.rodsName(s.rods))
  if s.rods == nil then o("            Every request is refused until you choose rods in /etc/reactor-guard.cfg.", WARN) end
  row("levels", out(s.level_min) .. " to " .. out(s.level_max) .. " out (0% is fully in), up "
    .. out(s.level_rate) .. " at most every " .. string.format("%gs", s.raise_interval))
  row("deadman", string.format("%gs without the Master: rods in to %s", s.setpoint_ttl, out(s.safe_level)))
  if s.rods_now then row("rods", "now " .. out(s.rods_now) .. " out") end
  if not s.controller then row("state", "the controller is not running: every request is refused", WARN)
  elseif s.scram ~= "none" then
    row("state", s.scram == "done" and "scrammed: nothing is accepted until you restart rbmk-controld"
      or "a SCRAM is being tried on every poll", RED)
  end
  local sp = s.setpoint
  if not sp then row("setpoint", "none", DIM)
  elseif sp.ending then row("setpoint", out(sp.level) .. " out, and the console will not take the rods back", RED)
  else
    row("setpoint", string.format("%s out, asked for by %s", out(sp.level), sp.by or "the agent"))
    row("", string.format("goes back in %ds unless renewed, and in %ds however often it is", sp.reverts_in, sp.hold_in))
  end
  if s.last then
    row("last", string.format("%s out ended %ds ago: %s", out(s.last.from), s.last.ago, g.WHY[s.last.why] or s.last.why), DIM)
  end
  for i = #d.refusals, 1, -1 do
    local r = d.refusals[i]
    row(i == #d.refusals and "refused" or "", string.format("%s, %ds ago: %s", r.requested and out(r.requested) or "?",
      r.ago, tostring(r.detail or r.why)), DIM)
  end
  for _, n in ipairs(d.notes) do row("config", n, WARN) end
end

-- ── Command entry ──────────────────────────────────────────────────

--- `ctx` carries the shell's display and event modules, handed in by
--- the base image's `rbmk` stub. It is optional and only the
--- full-screen subcommands need it: everything else prints lines, so
--- `rbmk status` keeps working from a script, an rc shim, or anywhere
--- else with no screen to own.
function M.run(args, o, ctx)
  o = o or print
  args = args or {}
  ctx = ctx or {}
  local sub = (args[1] or "status"):lower()
  local cfg, bad = loadCfg()
  local profile = activeProfile(cfg)
  if bad and (sub == "status" or sub == "limits" or sub == "survey" or sub == "scram") then
    o(CFG_PATH .. " is damaged, so your limits and AZ-5 line are NOT in force:", 0xFF0000)
    o("  " .. bad, 0xFF0000)
  end

  -- ── The SKALA panel ──────────────────────────────────────────────
  if sub == "skala" or sub == "panel" then
    if not ctx.display then
      o("The panel needs a screen; run `rbmk skala` from the shell.", 0xFF6600)
      return
    end
    local okUI, ui = pcall(require, "rbmk-skala")
    if not okUI or type(ui) ~= "table" or not ui.run then
      o("The panel renderer is missing: " .. tostring(ui), 0xFF0000)
      return
    end
    local mode, wallMode = "auto", false
    for i = 2, #args do
      local a = tostring(args[i]):lower()
      if a == "--wall" or a == "wall" then wallMode = true
      elseif a == "--net" or a == "net" then mode = "net"
      elseif a == "--local" or a == "local" then mode = "local" end
    end
    ui.run({ display = ctx.display, event = ctx.event, cfg = cfg,
             mode = mode, wallMode = wallMode, o = o })
    return
  end

  -- ── What the wall would show ─────────────────────────────────────
  if sub == "wall" then
    local okW, wallMod = pcall(require, "rbmk.wall")
    local okS, skalaMod = pcall(require, "rbmk.skala")
    if not (okW and okS) then o("The panel libraries are missing.", 0xFF0000); return end
    local seats = 1
    if ctx.screen and ctx.screen.list then seats = #ctx.screen.list() end
    local panes = wallMod.plan(seats, cfg.wall,
      function(k) return skalaMod.param(k) ~= nil end)
    o("Display wall on this machine (" .. seats .. " screen"
      .. (seats == 1 and "" or "s") .. "):", 0x00AAFF)
    for _, p in ipairs(panes) do
      local page = wallMod.page(p.page)
      o(string.format("  seat %d  %-9s %s%s%s", p.seat,
        page and page.label or p.page,
        (p.page == "map" or p.page == "trend") and ("[" .. p.param .. "] ") or "",
        p.pinned and "pinned " or "",
        p.rejected and "(config rejected -- using the default)" or ""),
        p.rejected and 0xFFAA00 or 0xFFFFFF)
    end
    o("")
    o("Run `rbmk skala --wall` to drive them all; plain `rbmk skala`", 0xAAAAAA)
    o("uses only the seat you are sitting at, so other operators keep", 0xAAAAAA)
    o("their screens. Set `wall = { [2] = { page = \"trend\" } }` in", 0xAAAAAA)
    o(CFG_PATH .. " to change the assignment.", 0xAAAAAA)
    o("")
    --! Stated because it is the obvious question and the answer is a
    --! deliberate safety choice, not a missing feature.
    o("Satellites are NOT listed: displays never register with the", 0xAAAAAA)
    o("controller. Each one picks its own page from its own config,", 0xAAAAAA)
    o("so no display can ask the machine that owns SCRAM for anything.", 0xAAAAAA)
    return
  end

  if sub == "guard" then return guardCmd(args, o, ctx) end

  if sub == "survey" then
    local line, lineBad = M.az5(cfg)
    o("RBMK component survey", 0x00AAFF)
    o("")
    local cands = candidates(profile)
    if #cands == 0 then
      o("No candidate components found.", 0xFF6600)
      o("Looked for the profile's types plus anything matching", 0xAAAAAA)
      o("rbmk / reactor / nuclear / ntm. Is the console adapter linked?", 0xAAAAAA)
      return
    end
    for _, c in ipairs(cands) do
      o(string.format("%s  %s", tostring(c.address):sub(1, 8), tostring(c.type)), 0xFFFFFF)
      local names = methodsOf(c.address)
      if #names == 0 then
        o("    (no methods visible)", 0xAAAAAA)
      else
        -- Print the real surface: this is the answer to open question #1.
        local line = "    "
        for _, n in ipairs(names) do
          if #line + #n + 2 > 76 then o(line, 0xAAAAAA); line = "    " end
          line = line .. n .. "  "
        end
        if #line > 4 then o(line, 0xAAAAAA) end
      end
      local binding = core.bind(profile, names)
      local boundList = {}
      for logical, method in pairs(binding.bound) do
        boundList[#boundList + 1] = logical .. "=" .. method
      end
      table.sort(boundList)
      o("    bound:   " .. (#boundList > 0 and table.concat(boundList, "  ") or "(nothing)"),
        #boundList > 0 and 0x00FF00 or 0xFF6600)
      if #binding.missing > 0 then
        o("    missing: " .. table.concat(binding.missing, "  "), 0xFFAA00)
      end
      if binding.bulk then o("    bulk:    " .. binding.bulk, 0x00FF00) end
      --! The core map's accessor, reported separately from `missing`
      --! because its absence is not a fault: it costs the SKALA panel
      --! its per-channel grid and nothing else. Saying so here is the
      --! difference between an operator knowing the map is unavailable
      --! and an operator thinking their reactor has no channels.
      if binding.columns then
        o("    columns: " .. binding.columns .. "  (SKALA core map available)", 0x00FF00)
      else
        o("    columns: (none) -- the panel will show reactor-wide", 0xAAAAAA)
        o("             readings only, no per-channel core map", 0xAAAAAA)
      end
      --! The NTM driver can be PROVEN rather than just matched: ask the
      --! console where its core is and read the whole thing once. This is
      --! the half of the survey the old name-matching could never do --
      --! "the methods exist" says nothing about "the console is linked to
      --! a reactor and the reactor has channels".
      if binding.driver and binding.columns then
        local okPx, px = pcall(component.proxy, c.address)
        if okPx and px then
          local posFn = binding.pos and px[binding.pos]
          local okPos, pos = false, nil
          if posFn then okPos, pos = pcall(posFn) end
          if okPos and type(pos) == "table" then
            o(string.format("    core:    linked, centre %s, %s, %s",
              tostring(pos.rbmkCenterX), tostring(pos.rbmkCenterY),
              tostring(pos.rbmkCenterZ)), 0x00FF00)
          else
            o("    core:    NOT LINKED -- the console reports no reactor", 0xFF6600)
          end
          local snap, cols = M.read(px, binding)
          local counts, kinds = {}, {}
          for _, col in ipairs(cols or {}) do
            local k = col.kind or "?"
            if not counts[k] then kinds[#kinds + 1] = k end
            counts[k] = (counts[k] or 0) + 1
          end
          table.sort(kinds)
          local parts = {}
          for _, k in ipairs(kinds) do parts[#parts + 1] = counts[k] .. " " .. k end
          o(string.format("    scan:    %d channel%s%s", #(cols or {}),
            #(cols or {}) == 1 and "" or "s",
            #parts > 0 and (" (" .. table.concat(parts, ", ") .. ")") or ""),
            #(cols or {}) > 0 and 0xFFFFFF or 0xFF6600)
          if snap.temp then
            o(string.format("    hottest: hull %.0f C%s", snap.temp,
              snap.melt and string.format(", fuel at %.0f%% of melting point", snap.melt) or ""),
              0xAAAAAA)
          end
          if snap.unread and snap.unread > 0 then
            o("    unread:  " .. snap.unread .. " channel(s) raised an error", 0xFFAA00)
          end
        end
      end
      local usable, why = core.bindingUsable(binding, line ~= nil)
      o("    usable:  " .. (usable and "YES" or ("NO — " .. tostring(why))),
        usable and 0x00FF00 or 0xFF0000)
      o("")
    end
    if lineBad then o("AZ-5 line: NOT WORKING. " .. lineBad, 0xFF0000); o("") end
    o("Default profile is hbm-ntm (the mod's real rbmk_console API). A console", 0xAAAAAA)
    o("with per-reading getters instead: profileName = \"hbm-generic\", or add", 0xAAAAAA)
    o("profile = { temp = { \"theRealName\" }, ... } to " .. CFG_PATH .. " and re-run.", 0xAAAAAA)
    return
  end

  if sub == "limits" then
    local lim = core.mergeLimits(cfg.limits)
    o("Active safety limits:", 0x00AAFF)
    local keys = {}
    for k in pairs(lim) do keys[#keys + 1] = k end
    table.sort(keys)
    for _, k in ipairs(keys) do
      o(string.format("  %-12s %s", k, tostring(lim[k])), 0xFFFFFF)
    end
    local line, lineBad = M.az5(cfg)
    o("AZ-5 redstone line: " .. (line and "side " .. line or lineBad and "NOT WORKING. " .. lineBad or "none"),
      lineBad and 0xFF0000 or 0xFFFFFF)
    o("Edit " .. CFG_PATH .. " (admin) to change them.", 0xAAAAAA)
    return
  end

  -- A running controller presses it, so that it knows: the SCRAM is
  -- latched, tried again until it works, and reactor-guard lets go of the
  -- rods. (Without one, below, it is pressed directly and once.)
  if sub == "scram" then
    local svc = package and package.loaded and package.loaded["rbmk-controld"]
    if type(svc) == "table" and svc.requestScram and svc.running() then
      local fired, how = svc.requestScram("somebody ran `rbmk scram`")
      if fired then
        o("SCRAM fired (" .. tostring(how) .. ")", 0xFF0000)
        o("Latched: restart the service to clear it.", 0xAAAAAA)
      else
        o("SCRAM FAILED: nothing has been shut down. Trying again every poll.", 0xFF0000)
        o("  " .. tostring(how), 0xFF0000)
      end
      return
    end
  end

  if sub == "scram" then
    -- Manual SCRAM is deliberately available to anyone at the console:
    -- an emergency stop that asks for credentials is not an emergency
    -- stop. Every firing is logged by the service.
    local fired, how = M.scramNow()
    if fired then o("SCRAM fired (" .. how .. ")", 0xFF0000)
    else
      o("SCRAM FAILED: nothing has been shut down.", 0xFF0000)
      o("  " .. how, 0xFF0000)
    end
    return
  end

  local target, missing = M.console(cfg, profile)
  if not target then
    o("No RBMK console: " .. missing .. ". Run `rbmk survey`.", 0xFF6600); return
  end
  local binding = core.bind(profile, methodsOf(target.address))
  local okP, proxy = pcall(component.proxy, target.address)
  if not okP or not proxy then o("Cannot open the console proxy.", 0xFF0000); return end

  local snap = M.read(proxy, binding)
  local lim = core.mergeLimits(cfg.limits)
  local level, reasons = core.evaluate(snap, lim, 0)
  o("RBMK " .. tostring(target.type) .. "  " .. tostring(target.address):sub(1, 8),
    0x00AAFF)
  local function row(label, v, unit)
    if v == nil then o(string.format("  %-10s (not reported)", label), 0xAAAAAA)
    else o(string.format("  %-10s %s%s", label, tostring(v), unit or ""), 0xFFFFFF) end
  end
  row("core", snap.temp, " C")
  row("melt", snap.melt and string.format("%.0f", snap.melt), " % of fuel melting point")
  row("flux", snap.flux)
  row("rods", snap.rodDepth)
  row("steam", snap.steam)
  row("water", snap.water, " %")
  row("fuel", snap.fuel)
  local col = (level == "scram") and 0xFF0000
    or (level == "warn") and 0xFFAA00 or 0x00FF00
  o("  state      " .. level:upper(), col)
  for _, r in ipairs(reasons) do o("    - " .. r, col) end
  local st = M.service()
  if not st.running then
    o("  service    not running: nothing shuts this reactor down by itself", 0xFFAA00)
  elseif st.scramFailed then
    o("  service    SCRAM FAILED, trying again every poll", 0xFF0000)
    o("    - " .. tostring(st.scramError), 0xFF0000)
  elseif st.scrammed then
    o("  service    SCRAM fired; restart the service to clear it", 0xFF0000)
    o("    - " .. tostring(st.scramWhy), 0xFF0000)
  else
    o("  service    supervising", 0x00FF00)
  end
  local _, lineBad = M.az5(cfg)
  if lineBad then o("  AZ-5 line  NOT WORKING: " .. lineBad, 0xFF0000) end
end

return M
