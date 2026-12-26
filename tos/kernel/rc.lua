-- SPDX-License-Identifier: GPL-3.0-or-later
-- Copyright (C) 2026 Discover! Interactive
-- ╔══════════════════════════════════════╗
-- ║  TOS Kernel - Startup Scripts        ║
-- ║  /etc/rc.d/ service manager          ║
-- ╚══════════════════════════════════════╝
-- Loads and runs scripts from /etc/rc.d/ on boot.
-- Scripts are plain Lua files, executed in filename order.
-- A script can return a table with start/stop functions for
-- service-like behavior.
--
-- Phase 7 enhancements:
--   • Service tables may declare: deps, restart, caps, user
--   • Dependency-ordered startup (topological sort)
--   • Restart supervision for services that set restart = true
--   • Services run with sandboxed identity when caps/user are set

local rc = {}

local RC_DIR = "/etc/rc.d"
local services = {}  -- name -> service record
local fs = nil
local log = nil
local proc = nil  -- optional, for restart supervisor

local POLICY = require("kernel.policyload")("rc")

local DEFAULT_SERVICE_CAPS = POLICY.SERVICE_DEFAULT_CAPS

local ALLOWED_SERVICE_CAPS = POLICY.SERVICE_CAPS

local KERNEL_REQUIRE_ALLOW = POLICY.KERNEL_REQUIRE_ALLOW
local function gatedKernelRequire(modName)
  if type(modName) ~= "string" then
    error("require: module name must be a string", 2)
  end
  if KERNEL_REQUIRE_ALLOW[modName] then
    return require(modName)
  end
  error("rc.d kernel service denied require('" .. modName .. "') (#SEC CR-6)", 2)
end

-- Turn a caps spec (array or set) into a set, dropping anything not on
-- the allowed list so a malicious rc.d script can't request unknown caps.
--! restartCount used to be per-LIFETIME. Stopping at maxRestart ends a
--! crash loop, but a service that crashed once a week used its budget up
--! eventually and then stayed down for good, a log line the only trace. A
--! service that has stayed up RESTART_DECAY seconds since it last started
--! gets the budget back, and an operator's `service start` resets it.
--! (test_rc_peek_decay.lua)
local RESTART_DECAY = 600
local function now()
  local ok, c = pcall(require, "computer")
  return (ok and type(c) == "table" and type(c.uptime) == "function") and c.uptime() or 0
end

--! A service lives until it is stopped, so none of its code may run as the
--! process that happened to start it: `service start` used to hand every
--! timer it made to that shell, and logging out killed them while `service
--! list` went on saying running. Boot has no process to be run as, which is
--! why only a start by hand showed it. (test_rc_service_owner.lua)
--- What it registers is listed under `name` in the Monitor (event.asService).
local function runDetached(name, fn)
  local ev = package.loaded["kernel.event"]
  if type(ev) == "table" and ev.asService then
    local inner = fn
    fn = function() return ev.asService(name, inner) end
  end
  if proc and proc.detached then return pcall(proc.detached, fn) end
  return pcall(fn)
end

--! A start() that refuses says so by returning false and a reason, as
--! rbmk-controld does with no console in reach. Only a thrown error used to
--! count: that was "Started", then "stopped" at the supervisor's next look,
--! with the reason gone.
--- Run a service's start(). True when it started; false and why when it
--- threw, returned false, or returned nil and a reason.
local function launch(name, svc)
  local ok, res, why = runDetached(name, svc.start)
  if ok and res ~= false and not (res == nil and type(why) == "string") then
    svc.running = true
    svc.startedAt = now()
    return true
  end
  svc.running = false
  if ok then why = why or "it refused, and gave no reason" else why = res end
  svc.lastError = tostring(why)
  return false, svc.lastError
end

local function normalizeCaps(spec)
  if type(spec) ~= "table" then
    local out = {}
    for k, v in pairs(DEFAULT_SERVICE_CAPS) do out[k] = v end
    return out
  end
  local out = {}
  for k, v in pairs(spec) do
    local name
    if type(k) == "number" and type(v) == "string" then
      name = v
    elseif type(k) == "string" and v then
      name = k
    end
    if name and ALLOWED_SERVICE_CAPS[name] then
      out[name] = true
    end
  end
  return out
end

-- Resolve a session for a declared `user` field. Falls back to the
-- kernel boot session so services without a declared identity still
-- run, just at root. A service that declares user = "bob" must have
-- that user exist in the users DB; if not, we fail the service rather
-- than silently running it as root.
local function sessionForUser(userName)
  local ok, usersmod = pcall(require, "kernel.users")
  if not ok or not usersmod then return nil, "users module unavailable" end
  -- No user declared: fall back to the kernel session (root). Services
  -- that need a specific identity must set the `user` field explicitly.
  if not userName then
    if _G._TOS and _G._TOS.bootSession then return _G._TOS.bootSession end
    if usersmod.kernelSession then return usersmod.kernelSession() end
    return nil, "no session available"
  end
  -- "_kernel_" is the sentinel for kernel-tier services (rshd, etc.).
  -- It is NOT a user in the DB — resolve it to the synthetic kernel
  -- session directly so services can run at root without requiring a
  -- real account to exist.
  if userName == "_kernel_" then
    if usersmod.kernelSession then return usersmod.kernelSession() end
    return nil, "kernelSession unavailable"
  end
  if usersmod.sessionFor then
    local s = usersmod.sessionFor(userName)
    if s then return s end
  end
  -- Fall back to creating a session token for the named user if the
  -- users module exposes a helper for it.
  if usersmod.getUser then
    local u = usersmod.getUser(userName)
    if u and usersmod.createSession then
      local s = usersmod.createSession(u)
      if s then return s end
    end
  end
  return nil, "unknown user '" .. tostring(userName) .. "'"
end

function rc.init(modules)
  fs   = modules.fs
  log  = modules.log
  proc = modules.proc
end

-- ── Topological sort ────────────────────────────────────
-- Given a table of { name -> { deps = { ... } } }, returns an ordered
-- list of names such that each service's dependencies come before it.
-- Unresolvable deps are warned but not fatal (the service just starts
-- after everything else).
local function topoSort(svcs)
  local visited, sorted, inStack = {}, {}, {}
  local function visit(name)
    if visited[name] then return end
    if inStack[name] then
      if log then log.warn("rc", "Circular dependency at '" .. name .. "' — breaking cycle") end
      return
    end
    inStack[name] = true
    local rec = svcs[name]
    if rec and rec.deps then
      for _, dep in ipairs(rec.deps) do
        visit(dep)
      end
    end
    inStack[name] = nil
    visited[name] = true
    sorted[#sorted + 1] = name
  end
  -- Seed with all registered names
  local allNames = {}
  for name in pairs(svcs) do allNames[#allNames + 1] = name end
  table.sort(allNames) -- deterministic within a dep tier
  for _, n in ipairs(allNames) do visit(n) end
  return sorted
end

-- Two-pass load:
--   Pass A: peek at each script to read the declared `caps` / `user`
--           fields WITHOUT executing arbitrary service code at root.
--   Pass B: reload the script inside a sandbox built from those caps
--           and bound to the declared user's session.
--
-- We do the peek by looking for simple literal top-level assignments
-- in the script source. This is deliberately conservative: a service
-- that generates its manifest dynamically will fall through to the
-- default caps, which is the safest possible posture. The review
-- explicitly called out that the old code ran every rc.d script with
-- full kernel authority just to read result.caps — now we never do.

--! The peek reads CODE, not comments: block comments go first, then the
--! rest of any line from a `--` that is not inside a string. Reading the
--! raw source, a comment that mentioned `restart = true` made a service
--! restart, and one that sketched a caps table stood in for the real
--! one. (test_rc_peek_decay.lua)
local function stripComments(src)
  src = src:gsub("%-%-%[(=*)%[.-%]%1%]", "")
  local out = {}
  for line in (src .. "\n"):gmatch("([^\n]*)\n") do
    -- Most lines have no comment, and boot reads every service this way.
    local i, inS, inD, cut = line:find("--", 1, true) and 1 or #line + 1, false, false, #line
    while i <= #line do
      local c = line:sub(i, i)
      if not inS and not inD and c == "-" and line:sub(i + 1, i + 1) == "-" then
        cut = i - 1; break
      end
      if not inD and c == "'" and line:sub(i - 1, i - 1) ~= "\\" then inS = not inS end
      if not inS and c == '"' and line:sub(i - 1, i - 1) ~= "\\" then inD = not inD end
      i = i + 1
    end
    out[#out + 1] = line:sub(1, cut)
  end
  return table.concat(out, "\n")
end

local function peekServiceMeta(src)
  -- Returns a table of declared metadata fields (caps, user, restart,
  -- maxRestart, deps). Only accepts simple literal patterns so a
  -- clever script can't trick the peek into granting itself extra
  -- caps. Anything the peek can't parse is treated as absent.
  local meta = {}
  local code = stripComments(src)
  local capsStr = code:match("caps%s*=%s*(%b{})")
  if capsStr then
    --! Decoded as DATA (kernel.serialize runs no code), so every literal
    --! form reads alike: { "net" }, { ["net"] = true } and { net = true }.
    --! The quoted-name scan read only the first two, so cluster-storaged's
    --! `net = true` was dropped and the daemon started without the
    --! network it serves. A table that is not a literal falls back to
    --! that scan, and normalizeCaps grants only ALLOWED_SERVICE_CAPS
    --! either way.
    local okS, ser = pcall(require, "kernel.serialize")
    local okD, decoded = false, nil
    if okS and type(ser) == "table" and ser.decode then
      okD, decoded = pcall(ser.decode, capsStr)
    end
    if okD and type(decoded) == "table" then
      meta.caps = decoded
    else
      meta.caps = {}
      for cap in capsStr:gmatch('"([%w%._]+)"') do
        meta.caps[#meta.caps + 1] = cap
      end
      for cap in capsStr:gmatch("'([%w%._]+)'") do
        meta.caps[#meta.caps + 1] = cap
      end
    end
  end
  meta.user = src:match('user%s*=%s*"([%w_-]+)"')
             or src:match("user%s*=%s*'([%w_-]+)'")
  -- #SEC C2 — the regex peek above can fire on `user = "_kernel_"`
  -- found inside a comment, docstring, or string literal. Matching
  -- elevates the service to a kernel-tier sandbox-bypassed env. We
  -- harden against that two ways:
  --   (a) only honour `_kernel_` for services whose filename is on a
  --       hardcoded allowlist;
  --   (b) ALWAYS verify the match isn't inside a `--` comment.
  -- Anything else gets demoted to a regular user-tier service.
  if meta.user == "_kernel_" then
    meta._kernelClaimed = true
  end
  meta.restart = code:match("restart%s*=%s*true") and true or false
  -- `needs = "net"`: hardware the service is no use without. Read here,
  -- before anything runs, so loadService can leave the script unloaded on
  -- a machine that lacks it (see NEEDS). Declaring a need can only make a
  -- service load LESS often, so the loose peek grants nothing.
  meta.needs = code:match('needs%s*=%s*"([%w_]+)"')
            or code:match("needs%s*=%s*'([%w_]+)'")
  local mr = code:match("maxRestart%s*=%s*(%d+)")
  if mr then meta.maxRestart = tonumber(mr) end
  return meta
end

-- #MEM — what a declared `needs` asks of the machine, and the reason
-- `service` shows when it is missing. Every base service is a network
-- daemon, and each one already returned from start() when there was no
-- network -- but only after boot had compiled and run its script, and
-- 20-netfsd pulled in kernel.netfs (and, as a root-tier service, the whole
-- kernel.sandbox to build its env) before it looked. On a machine with no
-- network card all of that stayed resident for nothing, and `service`
-- listed four daemons as "running" that were doing nothing at all.
-- _TOS.net is set once, at boot stage 10, so the answer holds until a
-- reboot -- which is what the reason says. An unknown need is ignored:
-- a newer service must still load on an older kernel.
local NEEDS = {
  net = {
    met    = function() return _G._TOS ~= nil and _G._TOS.net ~= nil end,
    reason = "needs network hardware",
    hint   = "add a network card or linked card and reboot",
  },
}

local KERNEL_SERVICE_ALLOWLIST = POLICY.KERNEL_SERVICES

-- Returns true iff the literal `_kernel_` token appears outside of any
-- comment in `src`. Cheap line-by-line scan that strips comments first.
local function kernelTokenOutsideComments(src)
  for line in (src .. "\n"):gmatch("([^\n]*)\n") do
    -- Strip from `--` onwards, but be string-literal-aware: a `--` inside
    -- a quoted string doesn't start a comment. Conservative parse:
    -- walk the line, tracking single/double quote state.
    local code = {}
    local i = 1
    local inS, inD = false, false
    while i <= #line and line:find("_kernel_", 1, true) do
      local c = line:sub(i, i)
      if not inS and not inD and c == "-" and line:sub(i+1, i+1) == "-" then
        break  -- rest of line is comment
      end
      if not inD and c == "'" and line:sub(i-1, i-1) ~= "\\" then inS = not inS end
      if not inS and c == '"' and line:sub(i-1, i-1) ~= "\\" then inD = not inD end
      code[#code + 1] = c
      i = i + 1
    end
    if table.concat(code):find('"_kernel_"', 1, true)
       or table.concat(code):find("'_kernel_'", 1, true) then
      return true
    end
  end
  return false
end

-- #SEC H6 — explicit env for `_kernel_` services. The previous
-- implementation used `__index = _G` plus `env._G = _G`, which gave
-- every kernel-tier service full reach into the real global table —
-- one buggy or compromised allowlisted service had complete authority.
-- We now hand each service a fixed set of names it actually needs:
-- pcall/print/string/table/etc, plus an explicit `require` and the
-- read-only `_TOS` table. Anything else (`debug`, `package`, raw
-- `os.execute`) is out of reach unless they explicitly require() it,
-- which the require check below already gates via the safe list.
-- #SEC CR-6 — gatedKernelRequire (module-level) replaces the raw require.
local function buildKernelEnv()
  local env = {
    -- Base Lua (no debug, no rawset/rawget — same posture as sandbox)
    assert = assert, error = error, pcall = pcall, xpcall = xpcall,
    type = type, tostring = tostring, tonumber = tonumber,
    pairs = pairs, ipairs = ipairs, next = next, select = select,
    rawequal = rawequal, rawlen = rawlen,
    setmetatable = setmetatable, getmetatable = getmetatable,
    math = math, string = string, table = table,
    utf8 = utf8, coroutine = coroutine,
    print = print,
    require = gatedKernelRequire,  -- #SEC CR-6 — gated, not raw
    _VERSION = _VERSION,
  }
  -- _TOS exposed read-only via a metatable so a service can't mutate
  -- the shared kernel state by clobbering a key.
  if _G._TOS then
    local tos = _G._TOS
    env._TOS = setmetatable({}, {
      __index    = tos,
      __newindex = function(_, k)
        error("_TOS is read-only from rc.d services (key=" .. tostring(k) .. ")", 2)
      end,
      __metatable = false,
    })
  end
  env._G = env  -- shadow: code that touches _G sees this env, not real _G
  return env
end

--- Load ONE /etc/rc.d script and register it if it is a service: the
--- peek, the kernel-tier gates, the sandbox and the run, exactly as boot
--- does them. runAll calls it for every script at boot; rc.start calls it
--- again so a service starts from the file that is on disk now.
--- Returns the service record; nil, why for a script that failed to load;
--- nil for a plain script (it ran) or a file that cannot be read.
-- #MEM — kernel.sandbox (one of the largest kernel modules) is only
-- needed to build the env for USER-TIER services. The four shipped
-- services are all kernel-tier (allowlist below) and use the explicit
-- env from buildKernelEnv, so a stock install never loads sandbox at
-- boot; it is require()d at the one call site that needs it (a
-- third-party/package service), and later by pkg command dispatch.
local function loadService(name)
  local registered, failure
  local path = RC_DIR .. "/" .. name
  local svcName = name:gsub("%.lua$", "")

  if log then log.info("rc", "Loading: " .. name) end

  local source = fs.readFile(path)
  if source then
    -- Peek the declared caps/user before executing anything.
    local meta = peekServiceMeta(source)

    -- #SEC C2 — gate the kernel-tier claim.
    if meta._kernelClaimed then
      if not KERNEL_SERVICE_ALLOWLIST[svcName] then
        if log then
          log.warn("rc", "Refusing kernel-tier service '" .. name ..
            "': not in C2 allowlist; demoting to user-tier")
        end
        meta.user = "root"  -- safe default for a former kernel claim
      elseif not kernelTokenOutsideComments(source) then
        if log then
          log.warn("rc", "Refusing kernel-tier service '" .. name ..
            "': _kernel_ token only appears in comments")
        end
        meta.user = "root"
      end
    end

    local caps = normalizeCaps(meta.caps)
    local need = meta.needs and NEEDS[meta.needs]
    if need and not need.met() then
      -- Registered, never run: `service` can still name it and say why,
      -- and the supervisor leaves it alone (restart = false, no start).
      services[svcName] = {
        running        = false,
        unavailable    = need.reason,
        hint           = need.hint,
        disabledAtBoot = fs.exists(RC_DIR .. "/" .. svcName .. ".disabled"),
        path           = path,
        deps           = {},
        restart        = false,
        caps           = caps,
        user           = meta.user,
        restartCount   = 0,
        maxRestart     = 0,
      }
      if log then log.info("rc", "Not loading " .. name .. ": " .. need.reason) end
      return services[svcName]
    end
    local session, sessErr = sessionForUser(meta.user)
    if not session then
      failure = "Skipping '" .. name .. "': " .. tostring(sessErr)
      if log then log.warn("rc", failure) end
    else
      local svcEnv
      if meta.user == "_kernel_" then
        svcEnv = buildKernelEnv()
      else
        -- allowUserLibs: a service shim may require the library its own
        -- package installed (`require("mail")`, `require("clusterd")`) —
        -- the established pattern for every service add-on. It only
        -- lifts the blocklist for names that resolve under /usr/lib or
        -- /usr/modules, and rc.d services already carry `net` in their
        -- default caps, so it widens nothing else. See the note in
        -- sandbox.lua's makeSafeRequire. service: its modem ports outlive
        -- whichever process said `service start`.
        svcEnv = require("kernel.sandbox").build({
          caps = caps, session = session,
          allowUserLibs = true, service = true })
      end
      local fn, err = load(source, "=" .. path, "t", svcEnv)
      if fn then
        local ok, result = runDetached(svcName, fn)
        if ok then
          if type(result) == "table" and result.start then
            -- #SVC — a sibling `<name>.disabled` marker (written by pkg.install
            -- for service packages with defaultState="disabled") means: REGISTER
            -- this service so `service start` can find it, but do NOT auto-start
            -- it at boot. Without this the rc loader would start every installed
            -- daemon on the next boot regardless of the package's disabled state.
            local disabledAtBoot = fs.exists(RC_DIR .. "/" .. svcName .. ".disabled")
            services[svcName] = {
              start   = result.start,
              stop    = result.stop,
              -- The supervisor's liveness hook (see rc.supervise). It was
              -- never copied here, so no service could ever use it.
              check   = type(result.check) == "function" and result.check or nil,
              running = false,
              disabledAtBoot = disabledAtBoot,
              path    = path,
              -- Phase 7 fields (from service table).
              -- `caps`/`user` come from the peek-resolved values so
              -- rc.list() reports the ENFORCED identity, not whatever
              -- the service code decided to claim at runtime.
              deps    = result.deps or {},
              restart = meta.restart or (result.restart and true) or false,
              caps    = caps,
              user    = meta.user,
              restartCount = 0,
              maxRestart   = meta.maxRestart or result.maxRestart or 5,
            }
            registered = services[svcName]
          end
          -- (Anything else was a plain script: it has run, nothing to register.)
        else
          failure = "Error in " .. name .. ": " .. tostring(result)
          if log then log.warn("rc", failure) end
        end
      else
        failure = "Syntax error in " .. name .. ": " .. tostring(err)
        if log then log.warn("rc", failure) end
      end
    end
  end
  return registered, failure
end

--- Run all startup scripts in /etc/rc.d/
function rc.runAll()
  if not fs then return end
  if not fs.exists(RC_DIR) then
    fs.makeDirectory(RC_DIR)
    return
  end

  local files = fs.list(RC_DIR)
  if not files then return end

  -- Collect and sort filenames
  local names = {}
  if type(files) == "table" then
    for _, name in ipairs(files) do
      if name:match("%.lua$") then
        names[#names + 1] = name
      end
    end
  elseif type(files) == "function" then
    for name in files do
      if name:match("%.lua$") then
        names[#names + 1] = name
      end
    end
  end
  table.sort(names)

  -- Phase 1: load all scripts and register service tables
  for _, name in ipairs(names) do loadService(name) end


  -- Phase 2: topological sort by dependencies
  local order = topoSort(services)

  -- Phase 3: start services in dependency order. Leave `running` = false
  -- on a failed start so the supervisor picks the service up on its
  -- next tick (this was previously dead code — see tryRestart).
  for _, svcName in ipairs(order) do
    local svc = services[svcName]
    if svc and svc.unavailable then
      -- Its script was never loaded (see NEEDS); loadService logged why.
    elseif svc and svc.disabledAtBoot and not svc.running then
      -- Registered but intentionally not started (disabled-by-default package).
      if log then log.info("rc", "Service registered (disabled): " .. svcName) end
    elseif svc and not svc.running then
      local sok, serr = launch(svcName, svc)
      if sok then
        if log then log.info("rc", "Service started: " .. svcName) end
      else
        if log then log.warn("rc", "Service start failed: " .. svcName .. ": " .. serr) end
      end
    end
  end
end

--- Stop all running services (called on shutdown)
function rc.stopAll()
  for name, svc in pairs(services) do
    if svc.running and svc.stop then
      local ok, err = pcall(svc.stop)
      if ok then
        svc.running = false
        if log then log.info("rc", "Service stopped: " .. name) end
      else
        if log then log.warn("rc", "Service stop failed: " .. name .. ": " .. tostring(err)) end
      end
    end
  end
end

--- Start a specific service by name
-- The shipped services carry a load-order prefix (20-netfsd), and the man
-- pages and anyone typing call them netfsd.
--! #SEC — an exact name on disk comes first. A package's own rshd, installed
--! since the boot, is not in `services` yet, and `service start rshd`, which
--! `pkg install` prints, started the shipped 20-rshd: the remote shell that is
--! switched off on purpose. (test_rc_reload.lua)
local function fullName(name)
  if services[name] then return name end
  if fs and type(name) == "string" and name:match("^[%w_][%w_.%-]*$")
     and fs.exists(RC_DIR .. "/" .. name .. ".lua") then
    return name
  end
  local found
  for known in pairs(services) do
    if known:match("^%d+%-(.+)$") == name and (not found or known < found) then found = known end
  end
  return found or name
end

-- By a service's full name, what waits for it to end: an upgrade leaves one
-- that runs its old library until then (pkgops, pkg.forgetModules).
rc.ended = {}
local function ended(name)
  local fn = rc.ended[name]
  rc.ended[name] = nil
  if fn then fn() end
end

function rc.start(name)
  name = fullName(name)
  local svc = services[name]
  if svc and svc.running then return false, "Already running" end
  ended(name)               -- one that died by itself was never stopped
  -- Start what is on DISK now. Services were loaded only at boot, so one a
  -- package installed since then was "Unknown service" until a reboot, and
  -- after `pkg upgrade` a stop and start re-ran the code loaded at boot:
  -- the upgrade's own advice, "restart them to run the new code", did
  -- nothing. Seen on the headless machine. (test_rc_reload.lua)
  --! #SEC — the name becomes a path, so it must stay in /etc/rc.d. A name
  --! like "../tmp/x" would load /tmp/x.lua as a service, bound to a root
  --! session: an admin's file run as root. Only a plain file name passes.
  if type(name) ~= "string" or not name:match("^[%w_][%w_.%-]*$") or name:find("..", 1, true) then
    return false, "Unknown service: " .. tostring(name)
  end
  if fs and fs.exists(RC_DIR .. "/" .. name .. ".lua") then
    local fresh, why = loadService(name .. ".lua")
    if not fresh then
      return false, why or ("Not a service: " .. name)
    end
    svc = fresh
    if svc.unavailable then
      return false, name .. " " .. svc.unavailable .. " (" .. svc.hint .. ")"
    end
  elseif svc then
    -- Its file is gone (the package was removed): never start a ghost.
    services[name] = nil
    svc = nil
  end
  if not svc then return false, "Unknown service: " .. name end
  local ok, err = launch(name, svc)
  if ok then
    -- An operator's start is a fresh start: the restart budget is theirs
    -- to give back (see RESTART_DECAY).
    svc.restartCount = 0
    svc.operatorStopped = nil
    -- #SVC — an explicit operator start persists the enable: clear the
    -- disabled marker so the service also auto-starts on the next boot.
    if svc.disabledAtBoot and fs then
      pcall(fs.remove, RC_DIR .. "/" .. name .. ".disabled")
      svc.disabledAtBoot = false
    end
    return true
  end
  return false, err
end

--- Stop a specific service
function rc.stop(name)
  name = fullName(name)
  local svc = services[name]
  if not svc then return false, "Unknown service: " .. name end
  if not svc.running then return false, "Not running" end
  if not svc.stop then return false, "No stop handler" end
  local ok, err = pcall(svc.stop)
  if ok then
    svc.running = false
    ended(name)
    --! #SEC — an operator's stop is not a crash. Nothing told the two apart,
    --! so the supervisor's next tick (30 s) started every restart = true
    --! service again: `service stop 20-rshd` printed "Stopped" and a peer
    --! was running code on the machine 21 s later (Ocelot, two machines,
    --! audit 2026-11-15 A1). rc.supervise leaves an operator-stopped
    --! service alone; rc.start clears the flag. (test_rc_disabled.lua)
    svc.operatorStopped = true
    return true
  end
  return false, tostring(err)
end

--! `service start` removes the marker (that persists the enable), and
--! there was no way back short of recreating the file by hand: the
--! marker's own text said to `touch` it, which the /etc guard refuses, so
--! a remote shell tried once listened on every boot after (audit
--! 2026-11-15 A2). Not rc.disable, which deletes the script.
--- Whether a service starts at boot. on = false writes its `.disabled`
--- marker, on = true removes it. Starts and stops nothing.
function rc.setBootEnabled(name, on)
  if not fs then return false, "No filesystem" end
  name = fullName(name)
  if type(name) ~= "string" or not name:match("^[%w_][%w_.%-]*$") or name:find("..", 1, true) then
    return false, "Unknown service: " .. tostring(name)
  end
  local svc = services[name]
  if not svc and not fs.exists(RC_DIR .. "/" .. name .. ".lua") then
    local known          -- none is loaded in Safe Mode, so the short name is looked up on disk
    for _, s in ipairs(rc.saved()) do
      if s.name:match("^%d+%-(.+)$") == name then known = known or s.name end
    end
    if not known then return false, "Unknown service: " .. name end
    name = known
  end
  local marker = RC_DIR .. "/" .. name .. ".disabled"
  if on and fs.exists(marker) then
    pcall(fs.remove, marker)
  elseif not on and not fs.exists(marker) then
    pcall(fs.writeFile, marker,
      "Written by `service disable " .. name .. "`: the service is registered\n"
      .. "at boot but not started. `service enable " .. name .. "` removes this\n"
      .. "marker so it starts at boot again; `service start " .. name .. "`\n"
      .. "starts it now and removes the marker too.\n")
  end
  -- Judge by the file, not by what the calls returned.
  if fs.exists(marker) == (on and true or false) then
    return false, "Could not " .. (on and "remove " or "write ") .. marker
  end
  if svc then svc.disabledAtBoot = not on end
  return true
end

--- The service files on disk, for a boot that loaded none of them:
--- { { name, enabled }, ... }.
function rc.saved()
  local result = {}
  for _, f in ipairs(fs and fs.list(RC_DIR) or {}) do
    local name = tostring(type(f) == "table" and f.name or f):match("^(.+)%.lua$")
    if name then
      result[#result + 1] = { name = name, enabled = not fs.exists(RC_DIR .. "/" .. name .. ".disabled") }
    end
  end
  table.sort(result, function(a, b) return a.name < b.name end)
  return result
end

--- List all known services
function rc.list()
  local result = {}
  for name, svc in pairs(services) do
    result[#result + 1] = {
      name         = name,
      running      = svc.running,
      enabled      = not svc.disabledAtBoot,
      path         = svc.path,
      deps         = svc.deps,
      restart      = svc.restart,
      restartCount = svc.restartCount,
      caps         = svc.caps,
      user         = svc.user,
      unavailable  = svc.unavailable,
      startedAt    = svc.running and svc.startedAt or nil,   -- uptime
      lastError    = not svc.running and svc.lastError or nil,
    }
  end
  table.sort(result, function(a, b) return a.name < b.name end)
  return result
end

--- Attempt to restart a crashed service (called by supervisor tick).
function rc.tryRestart(name)
  local svc = services[name]
  if not svc then return false end
  if not svc.restart then return false end
  -- A service that stayed up RESTART_DECAY since its last start crashed
  -- once, not in a loop: it gets its budget back.
  if svc.startedAt and now() - svc.startedAt >= RESTART_DECAY then
    svc.restartCount = 0
  end
  if svc.restartCount >= svc.maxRestart then
    if log then log.warn("rc", "Service '" .. name .. "' exceeded max restarts (" .. svc.maxRestart .. ")") end
    return false
  end
  svc.restartCount = svc.restartCount + 1
  if log then log.info("rc", "Restarting service: " .. name .. " (attempt " .. svc.restartCount .. ")") end
  local ok, err = launch(name, svc)
  if ok then return true end
  if log then log.warn("rc", "Restart failed: " .. name .. ": " .. err) end
  return false
end

--- Supervisor tick: check for crashed services and restart them.
-- Call this periodically from the kernel loop or cron.
-- Also gives each service an optional `check` hook — if it returns a
-- falsy value, the service is considered dead and restarted. This
-- closes the loophole where a service's event listener throws but no
-- one ever clears svc.running, so the supervisor never fires.
function rc.supervise()
  for name, svc in pairs(services) do
    if svc.running and type(svc.check) == "function" then
      local ok, alive = pcall(svc.check)
      if not ok or not alive then
        svc.running = false
        svc.lastError = (not ok) and tostring(alive) or "check returned false"
      end
    end
    -- #SEC — a DISABLED-at-boot service (e.g. rshd shipped off-by-default
    -- via its .disabled marker) is intentionally not running; the restart
    -- supervisor must NOT resurrect it, or the security default is silently
    -- defeated ~30s after boot (caught in the emulator: rshd came back up).
    -- A manual `service start` clears disabledAtBoot, so a genuine crash of
    -- an operator-enabled service is still restarted. An operator's
    -- `service stop` (operatorStopped) is not a crash and is left alone.
    if svc.restart and not svc.running and not svc.disabledAtBoot
       and not svc.operatorStopped then
      rc.tryRestart(name)
    end
  end
end

--- Enable a script (create it in rc.d)
function rc.enable(name, content)
  if not fs then return false end
  if not fs.exists(RC_DIR) then fs.makeDirectory(RC_DIR) end
  return fs.writeFile(RC_DIR .. "/" .. name .. ".lua", content)
end

--- Disable a script (remove from rc.d)
function rc.disable(name)
  if not fs then return false end
  rc.stop(name)
  return fs.remove(RC_DIR .. "/" .. name .. ".lua")
end

-- Test hooks (not public API).
rc._gatedKernelRequire    = gatedKernelRequire
rc._KERNEL_REQUIRE_ALLOW  = KERNEL_REQUIRE_ALLOW

return rc
