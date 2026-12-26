-- SPDX-License-Identifier: GPL-3.0-or-later
-- Copyright (C) 2026 Discover! Interactive
-- ╔══════════════════════════════════════╗
-- ║  TOS Kernel - Scheduled Tasks        ║
-- ║  Timer-based job execution           ║
-- ╚══════════════════════════════════════╝
-- Lightweight cron-like scheduler. Jobs are stored in /etc/cron.dat
-- and checked every tick by a kernel interval timer.

local computer = require("computer")
local serialize = require("kernel.serialize")

local cron = {}

local CRON_PATH = "/etc/cron.dat"
local jobs = {}       -- id -> { interval, lastRun, script, name, enabled, user }
local odd = {}        -- id -> whatever the file has there that is no job
local nextID = 1
local fs = nil
local log = nil
local event = nil
local timerID = nil
local unreadable = nil  -- why the saved jobs could not be read, if they could not

-- Caps granted to every cron job. Deliberately modest: a cron job that
-- needs more than this (e.g. net) should be scheduled via a wrapping
-- rc.d service. The sandbox is bound to the scheduling user's session,
-- so fs ops are enforced against that user's ACL — NOT root's.
local CRON_CAPS = {
  ["fs.read"]  = true,
  ["fs.write"] = true,
  -- `io` over the same session-bound fs, so nothing new is granted. A script
  -- that works under `run` died here on its first io.open.
  ["compat.io"] = true,
  ["component"] = true,
}

-- Resolve the session to run a job as. Prefers the user recorded when
-- the job was scheduled (so admin-created jobs don't suddenly run as
-- root once root logs in). Falls back to the kernel boot session.
local function sessionForJob(job)
  if not job then return nil end
  local usersmod = nil
  local ok, mod = pcall(require, "kernel.users")
  if ok then usersmod = mod end
  if job.user and usersmod then
    if usersmod.sessionFor then
      local s = usersmod.sessionFor(job.user)
      if s then return s end
    end
    if usersmod.getUser and usersmod.createSession then
      local u = usersmod.getUser(job.user)
      if u then return usersmod.createSession(u) end
    end
  end
  if _G._TOS and _G._TOS.bootSession then return _G._TOS.bootSession end
  if usersmod and usersmod.kernelSession then return usersmod.kernelSession() end
  return nil
end

-- Build a sandbox env for a given session. Cached per-tick so that
-- multiple jobs running as the same user share one env build
-- (previously every job got its own fresh env every firing).
local function makeSandboxFor(session)
  local sandbox = require("kernel.sandbox")
  return sandbox.build({ caps = CRON_CAPS, session = session })
end

--- Why the entry `id` of the saved jobs cannot be one, or nil.
local function notAJob(id, job)
  if math.type(id) ~= "integer" then return "its ID is not a whole number" end
  if type(job) ~= "table" then return "it is a " .. type(job) .. ", not a table" end
  if type(job.interval) ~= "number" then return "it has no interval" end
  if type(job.script) ~= "string" then return "it has no script" end
end

function cron.init(modules)
  -- #MEM — re-init safe: the module can now self-initialize on load (lazy
  -- path below) and STILL receive an explicit init() from the kernel or a
  -- test. Cancel any previous tick timer first so a second init can't
  -- leave two schedulers running.
  if timerID and event then
    pcall(event.cancelTimer, timerID)
    timerID = nil
  end
  fs    = modules.fs
  log   = modules.log
  event = modules.event

  -- Load saved jobs
  local saved, loadErr = serialize.loadFile(fs, CRON_PATH)
  unreadable = nil
  jobs, odd, nextID = {}, {}, 1
  if saved ~= nil and type(saved) ~= "table" then saved, loadErr = nil, "it is not a table" end
  if saved and saved.jobs ~= nil and type(saved.jobs) ~= "table" then
    saved, loadErr = nil, "its jobs are not a table"
  end
  if saved then
    nextID = math.tointeger(saved.nextID) or 1
    --! An entry that is no job (the file is edited by hand) kept the scheduler
    --! from loading, and so every job in the file from running. It is left
    --! out, named in the log, and saved again as it is, to be put right.
    for id, job in pairs(saved.jobs or {}) do
      local why = notAJob(id, job)
      if why then
        odd[id] = job
        if log then
          log.warn("cron", "Skipping job " .. tostring(id) .. " in " .. CRON_PATH
            .. (type(job) == "table" and type(job.name) == "string" and " (" .. job.name .. ")" or "")
            .. ": " .. why)
        end
      else
        jobs[id] = job
        if type(job.name) ~= "string" then job.name = "job " .. id end
        --! lastRun counts in uptime, which starts again at every boot. A job
        --! last run at 9000 s kept quiet until the machine had been up 9000 s
        --! more. A file an older TOS wrote still holds one. (test_cron_restart.lua)
        job.lastRun = 0
      end
      -- math.tointeger also takes the text "2", which >= does not.
      if math.type(id) == "integer" and id >= nextID then nextID = id + 1 end
    end
  elseif fs and fs.exists(CRON_PATH) and loadErr ~= "empty input" then
    unreadable = tostring(loadErr or "damaged")
    if log then log.error("cron", "Cannot read " .. CRON_PATH .. ": " .. unreadable) end
  end

  -- Register a kernel interval timer to check jobs
  --! Detached: the first `cron` command brings this module up when there
  --! were no jobs at boot, and a timer made then belonged to that shell, so
  --! every job stopped when it logged out. (test_cron_restart.lua)
  if event then
    local function arm()
      return event.interval(10, function() cron.tick() end, "kernel:cron")
    end
    local okP, procMod = pcall(require, "kernel.process")
    if okP and type(procMod) == "table" and procMod.detached then
      timerID = procMod.detached(arm)
    else
      timerID = arm()
    end
  end

  if log then
    local count = 0
    for _ in pairs(jobs) do count = count + 1 end
    log.info("cron", "Scheduler initialized (" .. count .. " jobs)")
  end

  return true
end

--- Write the job table. True, or false and why.
local function saveJobs()
  -- Never over a file that could not be read: the jobs in it may be fine.
  if unreadable then
    return false, "the jobs saved in " .. CRON_PATH .. " could not be read ("
      .. unreadable .. "), and saving would lose them. Correct that file, or "
      .. "delete it to start again, and reboot"
  end
  local out = {}
  for id, entry in pairs(odd) do out[id] = entry end
  for id, job in pairs(jobs) do
    local copy = {}
    for k, v in pairs(job) do if k ~= "lastRun" then copy[k] = v end end
    out[id] = copy
  end
  local ok, err = serialize.saveFile(fs, CRON_PATH, { jobs = out, nextID = nextID })
  if ok then return true end
  return false, "could not save " .. CRON_PATH .. ": " .. tostring(err or "write failed")
end

--- Add a recurring job.
-- @param name string: Human-readable name
-- @param intervalSec number: Seconds between runs
-- @param script string: Lua code to execute OR path to a .lua file
-- @param opts table|nil: { user = "alice" } to override the actor.
--        If omitted, the current session's user is recorded — so the
--        job runs under the identity of whoever scheduled it, not as
--        whoever happens to be logged in when the timer fires.
--        Setting opts.user to a different user than the caller requires
--        ADMIN tier (>=2). A normal user can only schedule jobs that
--        will run as themselves.
-- @return number: Job ID
function cron.add(name, intervalSec, script, opts)
  --! A WHOLE number. 1.5 passed the old `> 0` test, was stored and saved,
  --! and only then did the log line's %d raise "number has no integer
  --! representation": the command reported an error for a job that existed
  --! and ran, and a retry made two (audit 2026-11-15 C1, Ocelot). Checked
  --! before anything is stored. The scheduler looks every 10 s anyway.
  local whole = type(intervalSec) == "number" and math.tointeger and math.tointeger(intervalSec)
  if not whole or whole < 1 then
    return nil, "Invalid interval: a whole, positive number of seconds "
      .. "(jobs are checked every 10 seconds)"
  end
  intervalSec = whole
  if type(script) ~= "string" or script == "" then
    return nil, "Script must be a non-empty string"
  end
  -- #SEC H12 — enforce a script size ceiling at insertion time. Cron
  -- jobs run in the timer-callback context (no per-tick supervisor),
  -- so a 1MB inline script (or a path pointing at a multi-megabyte
  -- file) would consume the whole tick budget. Reject obviously
  -- pathological inputs up front.
  if #script > 16384 then
    return nil, "cron: script too large (max 16 KB)"
  end

  opts = opts or {}

  -- Resolve the caller's identity. Every scheduling call must be
  -- attributable — anonymous jobs are refused.
  --
  -- #SEC H11 — the boot-session fallback used to fire whenever no live
  -- session resolved, which let a listener registered during boot
  -- schedule jobs as root from a callback that fired AFTER boot
  -- completed. We now require an explicit `kernelMode = true` opt for
  -- boot-time callers to claim that fallback; everyone else gets the
  -- normal nil-session refusal path.
  local callerUser, callerTier = nil, 0
  do
    local ok, usersmod = pcall(require, "kernel.users")
    if ok and usersmod and usersmod.currentSession then
      local sess = usersmod.currentSession()
      if sess then
        callerUser = sess.user
        callerTier = sess.tier or 0
      end
    end
    if not callerUser and opts.kernelMode
       and _G._TOS and _G._TOS.bootSession then
      callerUser = _G._TOS.bootSession.user
      callerTier = _G._TOS.bootSession.tier or 3
    end
  end
  if not callerUser then
    return nil, "cron: no identity available; refusing to schedule"
  end

  local actorUser = opts.user or callerUser
  -- Enforce: scheduling as someone other than yourself requires ADMIN.
  if actorUser ~= callerUser and callerTier < 2 then
    return nil, "cron: tier " .. tostring(callerTier) ..
      " cannot schedule jobs as '" .. tostring(actorUser) .. "'"
  end
  --! #SEC (pentest, Sep 2026) — nor as a user who OUTRANKS you. ADMIN was the
  --! whole bar, so a tier-2 admin could set opts.user = "root" and the job ran
  --! as root at tick time (sessionForJob mints the actor's own session): the
  --! same ADMIN-to-root escalation the service-install gate closes. You may
  --! schedule as an account only if you at least match its tier, so scheduling
  --! as root needs root. (test_cron_actor_tier.lua)
  if actorUser ~= callerUser then
    local okU, usersmod = pcall(require, "kernel.users")
    local rec = okU and usersmod and usersmod.getUser and usersmod.getUser(actorUser)
    local actorTier = type(rec) == "table" and rec.tier or nil
    if type(actorTier) == "number" and actorTier > callerTier then
      return nil, "cron: tier " .. tostring(callerTier)
        .. " cannot schedule jobs as '" .. tostring(actorUser)
        .. "' (that account outranks you)"
    end
  end

  --! A job is Lua source or a path to a .lua file, never a shell line, and
  --! the timer only finds that out by logging a syntax error every interval.
  --! The manual's own example was one. Say so now, while someone is looking.
  --! (test_cron_add_report.lua)
  if script:sub(1, 1) ~= "/" then
    local fn, lerr = load(script, "=cron", "t", {})
    if not fn then
      return nil, "cron: a job is Lua source or a path to a .lua file, not a "
        .. "shell line (" .. tostring(lerr) .. ")"
    end
  end

  -- #SEC H12 — if `script` is a path, validate canRead AT INSERTION
  -- time as the caller (not the actor). A USER scheduling a job as
  -- themselves shouldn't be able to register `/etc/users.dat` and then
  -- have cron read it on their behalf at tick time.
  if script:sub(1, 1) == "/" then
    local okU, usersmod = pcall(require, "kernel.users")
    if okU and usersmod and usersmod.canAccessAs then
      local sess
      if usersmod.currentSession then sess = usersmod.currentSession() end
      if sess then
        local ok = usersmod.canAccessAs(sess, script, "r")
        if not ok then
          return nil, "cron: caller cannot read '" .. script .. "'"
        end
      end
    end
  end

  local id = nextID
  nextID = nextID + 1
  jobs[id] = {
    name     = name,
    interval = intervalSec,
    script   = script,
    lastRun  = 0,
    enabled  = true,
    user     = actorUser,
  }
  --! A job that is only in memory runs until the reboot and is then gone,
  --! so one that cannot be saved is not added.
  local saved, saveErr = saveJobs()
  if not saved then
    jobs[id] = nil
    return nil, "cron: job not added: " .. saveErr
  end
  if log then
    log.info("cron", string.format("Added job: %s (every %ds, as %s)",
      name, intervalSec, tostring(actorUser or "?")))
  end
  return id
end

--- Remove a job.
function cron.remove(id)
  local from = jobs[id] and jobs or odd
  local job = from[id]
  if job == nil then return false, "No such job" end
  from[id] = nil
  local saved, saveErr = saveJobs()
  if not saved then
    from[id] = job
    return false, "job not removed: " .. saveErr
  end
  if log then
    log.info("cron", "Removed job: " .. tostring(type(job) == "table" and job.name or id))
  end
  return true
end

--- Enable/disable a job.
function cron.setEnabled(id, enabled)
  if not jobs[id] then return false, "No such job" end
  local was = jobs[id].enabled
  jobs[id].enabled = enabled
  local saved, saveErr = saveJobs()
  if not saved then jobs[id].enabled = was; return false, saveErr end
  return true
end

--- List all jobs.
function cron.list()
  local result = {}
  for id, job in pairs(jobs) do
    result[#result + 1] = {
      id       = id,
      name     = job.name,
      interval = job.interval,
      lastRun  = job.lastRun,
      enabled  = job.enabled,
      user     = job.user,
      script   = (job.script or ""):sub(1, 60),
    }
  end
  table.sort(result, function(a, b) return a.id < b.id end)
  return result
end

--- What /etc/cron.dat holds that is no job: { id =, why = }, by ID.
function cron.skipped()
  local result = {}
  for id, entry in pairs(odd) do result[#result + 1] = { id = id, why = notAJob(id, entry) } end
  table.sort(result, function(a, b) return tostring(a.id) < tostring(b.id) end)
  return result
end

--- Execute pending jobs (called by interval timer).
function cron.tick()
  local now = computer.uptime()
  -- Per-tick sandbox cache keyed by user. Jobs owned by the same user
  -- share one env build; jobs for different users still get their own.
  local envCache = {}
  -- Use a securefs proxy for reading script files so a job scheduled
  -- by a non-admin can't resolve a path that user has no read access to.
  local secfs = _G._TOS and _G._TOS.securefs

  -- #SEC M28 — spawn cron jobs via proc.spawn instead of running them
  -- inline in the timer callback. Two wins:
  --   1. An infinite-loop job can be killed (`kill <pid>`) without
  --      taking down the kernel. Inline execution wedged everything.
  --   2. CPU is properly accounted; `ps` shows the job among other
  --      processes; and it gives way in its loops (kernel.instrument).
  -- Falls through to the old inline path only when proc.spawn isn't
  -- available (very early boot, no process subsystem yet).
  local procMod
  do local okP, p = pcall(require, "kernel.process"); if okP then procMod = p end end

  for _, job in pairs(jobs) do
    if job.enabled and (now - job.lastRun) >= job.interval then
      job.lastRun = now
      local session = sessionForJob(job)
      if not session then
        if log then
          log.warn("cron", "Job '" .. job.name .. "' skipped: no session for user '" ..
            tostring(job.user) .. "'")
        end
      else
        local userKey = (job.user or "__boot__")
        local env = envCache[userKey]
        if not env then
          env = makeSandboxFor(session)
          envCache[userKey] = env
        end

        -- Resolve source body up front (file path or inline code).
        local source, srcErr
        local chunkName
        if job.script:match("^/") then
          chunkName = "=" .. job.script
          if secfs and secfs.readFile then
            source, srcErr = secfs.readFile(job.script, session)
          elseif fs then
            source = fs.readFile(job.script)
            if not source then srcErr = "Cannot read: " .. job.script end
          else
            srcErr = "No filesystem available"
          end
        else
          chunkName = "=cron:" .. job.name
          source = job.script
        end

        if not source then
          if log then log.warn("cron", "Job '" .. job.name .. "' read failed: " ..
            tostring(srcErr)) end
        else
          local fn, err = require("kernel.sandbox").load(source, chunkName, env)
          if not fn then
            if log then log.warn("cron", "Job '" .. job.name .. "' compile error: " ..
              tostring(err)) end
          elseif procMod and procMod.spawn then
            -- Spawn as a real process so it's killable + accounted.
            local pid = procMod.spawn("cron:" .. (job.name or "?"), function()
              local pok, perr = pcall(fn)
              if not pok and log then
                log.warn("cron", "Job '" .. job.name .. "' runtime error: " ..
                  tostring(perr))
              end
            end, {
              source    = "cron",
              principal = session,
              priority  = 8,  -- low-priority by default
              tsr       = false,
            })
            if log and pid then
              log.info("cron", "Job '" .. job.name .. "' started as PID " .. tostring(pid))
            end
          else
            -- Fallback: inline execution. Same behavior as before
            -- M28 — used only when the process subsystem isn't ready.
            local pok, perr = pcall(fn)
            if not pok and log then
              log.warn("cron", "Job '" .. job.name .. "' failed: " .. tostring(perr))
            end
          end
        end
      end
    end
  end
end

--- Shutdown: cancel the timer
function cron.shutdown()
  if timerID and event then
    event.cancelTimer(timerID)
  end
end

-- #MEM — lazy self-initialization. When no /etc/cron.dat exists the kernel
-- skips the scheduler at boot entirely; the first `cron` command loads this
-- module (shell paths pcall(require, "kernel.cron") directly) and this
-- block brings it up from the live _TOS handles — including registering
-- the tick timer, so a job added now runs without a reboot. Off-box tests
-- (no _TOS.fs) keep using explicit init().
-- #SEC — a boot profile that gates cron OFF (Safe Mode, minimal) sets
-- _TOS.cronDisabled. Honor it here, or the first `cron` command would
-- self-init the scheduler and start running saved jobs on a boot whose
-- whole point was that no stored job code runs.
do
  local T = rawget(_G, "_TOS")
  if T and T.fs and not fs and not T.cronDisabled then
    pcall(cron.init, { fs = T.fs, log = T.logObj, event = T.event })
  end
end

return cron
