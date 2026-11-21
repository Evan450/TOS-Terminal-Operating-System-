-- SPDX-License-Identifier: GPL-3.0-or-later
-- Copyright (C) 2026 Discover! Interactive
-- ╔══════════════════════════════════════════════════════════════╗
-- ║  cluster-worker-setup — OpenOS worker node wizard             ║
-- ║                                                                ║
-- ║  Sets up an OpenOS machine as a cluster worker: writes         ║
-- ║  /etc/cluster-worker.cfg, checks the shared secret actually    ║
-- ║  matches what the HMAC needs, and offers to autostart the      ║
-- ║  daemon from /etc/rc.cfg.                                      ║
-- ║                                                                ║
-- ║  THIS IS AN OPENOS PROGRAM, and the first thing it does is     ║
-- ║  prove it. Worker nodes are OpenOS-native on purpose: OpenOS   ║
-- ║  robots and computers are far more common in OC, and worker    ║
-- ║  code wants the wider library surface. Someone who copies      ║
-- ║  this onto a TOS box is not doing something slightly wrong,    ║
-- ║  they are on the wrong machine entirely — so instead of        ║
-- ║  failing on a missing `require`, it says which OS it is        ║
-- ║  looking at, how it can tell, and what to run instead.         ║
-- ║                                                                ║
-- ║  Deploy: copy next to cluster-worker.lua on the worker, then   ║
-- ║          run it.  (Both files, same directory.)                ║
-- ╚══════════════════════════════════════════════════════════════╝

local M = {}

M.CFG_PATH    = "/etc/cluster-worker.cfg"
M.RC_PATH     = "/etc/rc.cfg"
M.WORKER_NAME = "cluster-worker"
-- The Manager HMACs every frame with this secret; a short one is the
-- difference between authentication and decoration. Matches the length the
-- worker daemon and the installer README both state.
M.MIN_SECRET  = 16

-- ============================================================
-- Which OS is this?
-- ============================================================
-- Capability probes, not a version string: OpenOS and TOS both expose
-- `component` and `computer` (they are the OC machine API), so the honest
-- discriminator is what each one has that the other does NOT.
--
--   TOS-only     _G._TOS            the kernel's global state table
--                compat             TOS's OpenOS compat loader (has/list)
--                kernel.pkg         package manager
--                kernel.users       tier/session system
--                /tos/kernel/init.lua
--   OpenOS-only  filesystem         OpenOS's fs library (TOS calls it kernel.fs)
--                shell / term       OpenOS userland
--                /lib/core/         OpenOS's own library tree
--
-- `probe` is injected so the whole detection is testable off-box against a
-- fake environment; the default probes the real machine.

--- Default environment probe. Returns a table of booleans.
function M.probeEnvironment(probe)
  probe = probe or {}
  local function hasModule(name)
    if probe.hasModule then return probe.hasModule(name) end
    local ok, mod = pcall(require, name)
    return ok and mod ~= nil
  end
  local function hasGlobal(name)
    if probe.hasGlobal then return probe.hasGlobal(name) end
    return _G[name] ~= nil
  end
  --! TOS's compat loader, as a sandbox sees it: a table with has() and
  --! list(). OpenOS has no module by that name. Since TOS answers the
  --! OpenOS names (term, shell, filesystem) to sandboxed programs too,
  --! this is what keeps those answers from reading as OpenOS: run on a TOS
  --! box, the probes saw /tos/kernel/init.lua against three OpenOS
  --! libraries and called it OpenOS (headless machine, 2026-10-09).
  local function hasCompatLoader()
    if probe.hasCompatLoader then return probe.hasCompatLoader() end
    local ok, mod = pcall(require, "compat")
    return ok and type(mod) == "table" and type(mod.has) == "function"
      and type(mod.list) == "function"
  end
  local function hasPath(p)
    if probe.hasPath then return probe.hasPath(p) end
    local okF, fsMod = pcall(require, "filesystem")
    if okF and fsMod and fsMod.exists then return fsMod.exists(p) end
    local h = io and io.open and io.open(p, "r")
    if h then h:close(); return true end
    return false
  end
  return {
    tosGlobal   = hasGlobal("_TOS"),
    tosPkg      = hasModule("kernel.pkg"),
    tosUsers    = hasModule("kernel.users"),
    tosKernel   = hasPath("/tos/kernel/init.lua"),
    tosCompat   = hasCompatLoader(),
    ooFilesystem = hasModule("filesystem"),
    ooShell     = hasModule("shell"),
    ooTerm      = hasModule("term"),
    ooLibCore   = hasPath("/lib/core/boot.lua"),
  }
end

--- Classify an environment table. Returns (os, confidence, reasons) where
--- os is "openos" | "tos" | "unknown" and reasons is an array of the
--- specific observations behind the verdict — so the operator is told HOW
--- it can tell, not just what it decided.
function M.classify(env)
  local tosHits, ooHits, reasons = 0, 0, {}
  local function tos(cond, why)
    if cond then tosHits = tosHits + 1; reasons[#reasons + 1] = "TOS: " .. why end
  end
  local function oo(cond, why)
    if cond then ooHits = ooHits + 1; reasons[#reasons + 1] = "OpenOS: " .. why end
  end

  tos(env.tosGlobal, "the _TOS kernel global is present")
  tos(env.tosPkg,    "kernel.pkg (TOS package manager) loads")
  tos(env.tosUsers,  "kernel.users (TOS tier system) loads")
  tos(env.tosKernel, "/tos/kernel/init.lua exists on disk")
  tos(env.tosCompat, "TOS's OpenOS compat layer answers (require 'compat')")

  -- Where TOS's compat layer is answering, the OpenOS library names are
  -- IT answering: they say nothing about which OS this is.
  if env.tosCompat then
    if env.ooFilesystem or env.ooShell or env.ooTerm then
      reasons[#reasons + 1] = "(the OpenOS libraries that load are TOS's compat layer, so they are not counted)"
    end
  else
    oo(env.ooFilesystem, "the 'filesystem' library loads (TOS calls it kernel.fs)")
    oo(env.ooShell,      "the 'shell' library loads")
    oo(env.ooTerm,       "the 'term' library loads")
  end
  oo(env.ooLibCore,    "/lib/core/boot.lua exists on disk")

  -- Absences are evidence too, and on a bare machine they may be the ONLY
  -- evidence — say so rather than reporting "unknown" with an empty list.
  if ooHits == 0 and tosHits == 0 then
    reasons[#reasons + 1] = "neither OS's libraries are reachable from here"
    return "unknown", 0, reasons
  end
  if tosHits > ooHits then return "tos", tosHits - ooHits, reasons end
  if ooHits > tosHits then return "openos", ooHits - tosHits, reasons end
  -- A tie is genuinely ambiguous (a TOS box with the compat layer loaded can
  -- answer to some OpenOS names). Report it rather than guessing.
  return "unknown", 0, reasons
end

--- The message shown when this lands on a TOS machine. Data, so a test can
--- assert it actually names the right command instead of just "wrong OS".
function M.wrongOsMessage(osName, reasons)
  local out = {
    "This is the OpenOS worker setup, but this machine is running "
      .. (osName == "tos" and "TOS" or "an OS I can't identify") .. ".",
    "",
    "How I can tell:",
  }
  for _, r in ipairs(reasons or {}) do out[#out + 1] = "  - " .. r end
  out[#out + 1] = ""
  if osName == "tos" then
    out[#out + 1] = "Worker nodes are OpenOS-native by design: OpenOS machines are"
    out[#out + 1] = "far more common in OC and worker code wants the wider library"
    out[#out + 1] = "surface. TOS machines join a cluster as a MANAGER instead."
    out[#out + 1] = ""
    out[#out + 1] = "On this machine, run:   cluster-setup"
    out[#out + 1] = "and choose Manager. It installs and configures everything."
    out[#out + 1] = ""
    out[#out + 1] = "A Manager can then offload work to OpenOS workers — set up"
    out[#out + 1] = "those boxes with THIS script, on the OpenOS side."
  else
    out[#out + 1] = "Run this on an OpenOS machine. If this IS OpenOS, its"
    out[#out + 1] = "libraries aren't reachable — check the install."
  end
  return out
end

-- ============================================================
-- Config
-- ============================================================

--- Validate a shared secret. The HMAC is only as good as this, and it must
--- match the Manager's byte for byte.
function M.checkSecret(s)
  if type(s) ~= "string" or s == "" then return false, "no secret given" end
  if #s < M.MIN_SECRET then
    return false, string.format(
      "too short: %d characters, needs at least %d (it is the HMAC key, "
      .. "not a password)", #s, M.MIN_SECRET)
  end
  if s:find("%s") then
    return false, "no spaces — it has to match the Manager's value exactly, "
      .. "and a stray space is invisible in a config file"
  end
  return true, s
end

--- Domain id: picks the port (2001 + domain). Must match the Manager.
function M.checkDomain(s)
  local n = tonumber(s)
  if not n or n ~= math.floor(n) then return false, "domain id is a whole number" end
  if n < 0 or n > 999 then return false, "domain id is 0-999" end
  return true, n
end

function M.checkHostname(s)
  if type(s) ~= "string" or s:gsub("%s+", "") == "" then
    return false, "a hostname makes this worker identifiable in 'cluster-manager workers'"
  end
  -- Trim the ENDS only. Stripping interior whitespace would quietly turn
  -- "wk a" into "wka" — a name the operator never typed, appearing in the
  -- Manager's worker list. Reject it instead and let them retype.
  s = s:gsub("^%s+", ""):gsub("%s+$", "")
  if #s > 24 then return false, "keep it under 24 characters" end
  if not s:match("^[%w_%-]+$") then
    return false, "letters, digits, _ and - only (no spaces)"
  end
  return true, s
end

--- Render the config file. Pure, and it round-trips through the loadfile()
--- the worker daemon uses.
function M.encodeConfig(cfg)
  return table.concat({
    "-- Generated by cluster-worker-setup.",
    "-- domain_id and shared_secret MUST match the Manager's",
    "-- /etc/cluster-manager.cfg exactly, or every frame fails its HMAC",
    "-- check and this worker never registers.",
    "return {",
    string.format("  domain_id     = %d,", cfg.domain_id),
    string.format("  hostname      = %q,", cfg.hostname),
    string.format("  shared_secret = %q,", cfg.shared_secret),
    "}",
    "",
  }, "\n")
end

--- Add the worker to OpenOS's rc autostart list, preserving whatever is
--- already there. Pure string surgery so it is testable; the caller does
--- the reading and writing.
function M.addToRc(existing, name)
  existing = existing or ""
  if existing:find('"' .. name .. '"', 1, true) then
    return existing, false            -- already listed; change nothing
  end
  if existing:match("enabled%s*=%s*{") then
    local out = existing:gsub("(enabled%s*=%s*{)", '%1 "' .. name .. '",', 1)
    return out, true
  end
  local add = 'enabled = { "' .. name .. '" }\n'
  if existing:gsub("%s+", "") == "" then return add, true end
  return existing .. "\n" .. add, true
end

-- ============================================================
-- The flow
-- ============================================================
-- ctx supplies every side effect (same shape as the TOS cluster wizard):
--   say(text, kind)  ask(prompt, default)  confirm(prompt) -> bool
--   readFile(path) -> string|nil     writeFile(path, data) -> ok, err
--   probe  (optional) -> passed to probeEnvironment

--! cluster-worker.lua uses Lua 5.3's bitwise operators (its SHA-256 and
--! HMAC), so on a Lua 5.2 CPU it does not parse: setup succeeded and the
--! worker then died at start with "unexpected symbol near '>'" (audit
--! 2026-11-15 F1, Ocelot). Making it 5.2-capable would also need the
--! canonical number format fixed (TODO, at the next protocol bump), so a
--! worker needs 5.3 or 5.4 and setup says so before asking anything.
M.LUA52_MESSAGE = {
  "cluster-worker needs the Lua 5.3 or 5.4 CPU architecture.",
  "This CPU is set to Lua 5.2. Fix: take the CPU out, hold it,",
  "and sneak + right-click until it says Lua 5.3. Put it back,",
  "reboot, and run this setup again. Nothing was written.",
}

function M.run(ctx)
  local env = M.probeEnvironment(ctx.probe)
  local osName, _, reasons = M.classify(env)

  if osName ~= "openos" then
    for _, line in ipairs(M.wrongOsMessage(osName, reasons)) do
      ctx.say(line, "err")
    end
    return false, osName
  end

  -- The parser-feature probe TOS's boot files use (ctx.lua53 for tests).
  local lua53 = ctx.lua53
  if lua53 == nil then lua53 = load("return 1<<1") ~= nil end
  if not lua53 then
    for _, line in ipairs(M.LUA52_MESSAGE) do ctx.say(line, "err") end
    return false, "lua52"
  end

  ctx.say("OpenOS cluster worker setup", "title")
  ctx.say("", nil)
  ctx.say("This worker takes tasks from a TOS cluster MANAGER. Three answers,", nil)
  ctx.say("and two of them have to match that Manager exactly.", nil)
  ctx.say("", nil)

  local domain
  while true do
    local raw = ctx.ask("Domain id (must match the Manager)", "0")
    if raw == nil then ctx.say("Cancelled.", nil); return false end
    local okD, res = M.checkDomain(raw)
    if okD then domain = res; break end
    ctx.say(res, "err")
  end

  local hostname
  while true do
    local raw = ctx.ask("A name for this worker", "wk-a")
    if raw == nil then ctx.say("Cancelled.", nil); return false end
    local okH, res = M.checkHostname(raw)
    if okH then hostname = res; break end
    ctx.say(res, "err")
  end

  local secret
  while true do
    local raw = ctx.ask("Shared secret (copy it from the Manager)", nil)
    if raw == nil then ctx.say("Cancelled.", nil); return false end
    local okS, res = M.checkSecret(raw)
    if okS then secret = res; break end
    ctx.say(res, "err")
  end

  local cfg = { domain_id = domain, hostname = hostname, shared_secret = secret }
  local okW, werr = ctx.writeFile(M.CFG_PATH, M.encodeConfig(cfg))
  if not okW then
    ctx.say("Could not write " .. M.CFG_PATH .. ": " .. tostring(werr), "err")
    return false
  end
  ctx.say("Wrote " .. M.CFG_PATH, "ok")
  ctx.say("Worker port: " .. (2001 + domain) .. "  (2001 + domain id)", nil)

  if ctx.confirm("Start this worker automatically at boot?") then
    local rc = ctx.readFile(M.RC_PATH) or ""
    local newRc, changed = M.addToRc(rc, M.WORKER_NAME)
    if not changed then
      ctx.say("Already in " .. M.RC_PATH .. " — left alone.", "ok")
    else
      local okR, rerr = ctx.writeFile(M.RC_PATH, newRc)
      if okR then ctx.say("Added to " .. M.RC_PATH, "ok")
      else ctx.say("Could not update " .. M.RC_PATH .. ": " .. tostring(rerr), "warn") end
    end
  end

  ctx.say("", nil)
  ctx.say("Done", "title")
  ctx.say("On the MANAGER, /etc/cluster-manager.cfg needs:", nil)
  ctx.say("  worker_bridge_enabled = true,", nil)
  ctx.say("  worker_bridge_domain  = " .. domain .. ",", nil)
  ctx.say("  worker_bridge_secret  = \"" .. ("*"):rep(#secret) .. "\",  (the same secret)", nil)
  ctx.say("", nil)
  ctx.say("Then 'cluster-manager workers' on the Manager should list " .. hostname .. ".", nil)
  return true
end

-- ============================================================
-- The real side effects (pure enough to test with fakes)
-- ============================================================

--- What one io.read() at a question means: the answer, the default for
--- an empty line, or nil when the operator wants out.
--! OpenOS's io.read() returns FALSE on Ctrl+C, and this tested `== nil`
--! only, so Ctrl+C reached s:gsub and died with "attempt to index a
--! boolean value" (audit 2026-11-15 E6).
function M.answerOf(s, default)
  if type(s) ~= "string" then return nil end
  s = s:gsub("^%s+", ""):gsub("%s+$", "")
  if s == "" then return default end
  return s
end

--- Write `data` to `path` through `path`.tmp and a rename, judging the
--- write by what landed. `open` is io.open; `fsMod` OpenOS's filesystem
--- (or nil, then os.rename).
--! The write was unchecked. On OpenComputers a write that does not fit
--! fails whole and OpenOS returns nil, "not enough space", so on a full
--! disk an EMPTY temp file was renamed over the worker's config -- the
--! thing the temp + rename was there to prevent (audit 2026-11-15 E6;
--! the bootstrap's staging had the same bug, B2).
function M.writeAtomic(path, data, open, fsMod)
  local tmp = path .. ".tmp"
  local h, err = open(tmp, "w")
  if not h then return false, err end
  local okW, res, werr = pcall(h.write, h, data)
  local okF, fres, ferr = true, true, nil
  if okW and res and h.flush then okF, fres, ferr = pcall(h.flush, h) end
  pcall(h.close, h)
  local size = fsMod and fsMod.size and fsMod.size(tmp)
  if not (okW and res and okF and fres) or (size and size ~= #data) then
    if fsMod and fsMod.remove then pcall(fsMod.remove, tmp) else os.remove(tmp) end
    return false, "the write did not complete (is the disk full?) "
      .. tostring(werr or ferr or (not okW and res) or "")
  end
  if fsMod and fsMod.rename then
    if fsMod.exists(path) then pcall(fsMod.remove, path) end
    return fsMod.rename(tmp, path)
  end
  return os.rename(tmp, path)
end

M.USAGE = {
  "Usage: cluster-worker-setup",
  "  Sets this OpenOS machine up as a cluster worker. It takes no",
  "  arguments: it asks for the domain id, a name and the shared secret.",
}
-- What the tests pass to load this file without running the wizard.
M.LIBRARY = "--library"

-- ============================================================
-- Entry point (skipped when loaded as a library by the tests)
-- ============================================================

--! Any argument at all used to mean "loaded as a library", so
--! `cluster-worker-setup --help` did nothing and printed nothing (audit
--! 2026-11-15 E6). Only M.LIBRARY means that now; --help prints the usage,
--! and anything else says the wizard takes no arguments.
local arg1 = ...
if arg1 == "--help" or arg1 == "-h" then
  for _, line in ipairs(M.USAGE) do print(line) end
elseif arg1 ~= nil and arg1 ~= M.LIBRARY then
  print("cluster-worker-setup: unexpected argument '" .. tostring(arg1) .. "'")
  for _, line in ipairs(M.USAGE) do print(line) end
elseif arg1 == nil then
  local ctx = {}
  function ctx.say(text, kind)
    local prefix = (kind == "err" and "  !! ") or (kind == "ok" and "  ok ")
      or (kind == "warn" and "  ?  ") or (kind == "title" and "== ") or ""
    print(prefix .. tostring(text or ""))
  end
  function ctx.ask(prompt, default)
    io.write("  " .. prompt .. (default and (" [" .. default .. "]") or "") .. ": ")
    local s = M.answerOf(io.read(), default)
    if s == nil then print() end
    return s
  end
  function ctx.confirm(prompt)
    io.write("  " .. prompt .. " [y/N]: ")
    local s = io.read()
    if type(s) ~= "string" then print(); return false end
    s = s:gsub("%s+", ""):lower()
    return s == "y" or s == "yes"
  end
  function ctx.readFile(path)
    local h = io.open(path, "r")
    if not h then return nil end
    local s = h:read("*a"); h:close(); return s
  end
  function ctx.writeFile(path, data)
    local okF, fsMod = pcall(require, "filesystem")
    return M.writeAtomic(path, data, io.open, okF and fsMod or nil)
  end
  M.run(ctx)
end

return M
