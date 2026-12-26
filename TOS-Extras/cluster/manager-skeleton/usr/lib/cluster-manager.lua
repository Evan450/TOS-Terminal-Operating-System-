-- SPDX-License-Identifier: GPL-3.0-or-later
-- Copyright (C) 2026 Discover! Interactive
-- ╔══════════════════════════════════════════════════════════════╗
-- ║  cluster-manager — Manager daemon                            ║
-- ║                                                              ║
-- ║  Spec reference: cluster-protocol-spec-draft.md §§3, 4, 6    ║
-- ╚══════════════════════════════════════════════════════════════╝
-- Lifecycle:
--   1. Load /etc/cluster-manager.cfg (Master address, worker count,
--      compute profile, etc.).
--   2. Wait for TOS net layer to be up.
--   3. Send CLUSTER_REGISTER to the Master via the trusted-peer path.
--   4. On CLUSTER_REGISTER_ACK: cache the assigned domain_id and the
--      Master-provided heartbeat_interval.
--   5. Start heartbeat timer.
--   6. Listen for CLUSTER_ASSIGN packets. For each assignment:
--        * Validate locally (size, tasks-count).
--        * Either accept (ACK then dispatch) or reject (ACK + reason).
--        * Run the tasks (locally on this machine for TOS-workers,
--          or hand off to the OpenOS worker bridge on port 2001+id).
--        * Send CLUSTER_RESULT back when done.
--   7. Handle CLUSTER_CANCEL and CLUSTER_DRAIN per spec.

-- Boot-order-proof requires (#FIX round-1 "cluster services error on
-- boot"): rc.d services load BEFORE the OpenOS compat layer registers
-- the "filesystem"/"event" module aliases, so requiring those names at
-- load time killed this service on every boot ("Module not found:
-- filesystem") — TOS booted fine, the daemon just never ran. The TOS
-- kernel modules are always up by the time rc.d loads (and their API is
-- what this file actually calls: event.interval/cancelTimer, fs.exists/
-- readFile) — prefer them; keep the OpenOS names as fallbacks so off-box
-- tests and OpenOS ports still resolve.
local function firstRequire(...)
  for i = 1, select("#", ...) do
    local ok, mod = pcall(require, (select(i, ...)))
    if ok and mod then return mod end
  end
end
local fs       = firstRequire("kernel.fs", "filesystem")
local computer = require("computer")
local event    = firstRequire("kernel.event", "event")
local net      = require("kernel.net")
local protocol = require("kernel.net.protocol")

local log
do
  -- kernel.log first: bare "log" resolves nowhere on TOS, which left the
  -- daemon running with silent no-op logs.
  local mod = firstRequire("kernel.log", "log")
  if mod and mod.info then log = mod
  else log = { info=function() end, warn=function() end, error=function() end } end
end
local LOG_TAG = "cluster.mgr"

local mgr = {}

-- ============================================================
-- Module state
-- ============================================================

local _running   = false
local _cfg       = nil     -- merged config (see DEFAULT_CFG)
local _state     = nil     -- run-time state (domain_id, master_addr, ...)
local _listeners = {}      -- net.on() ids to tear down on stop
local _timers    = {}      -- timer ids to cancel on stop
local _inflight  = {}      -- [assignment_id] = { tasks, started_at, ... }
local _results   = {}      -- [assignment_id] = a result the Master has not acknowledged
local _bridge    = nil     -- { mod = cluster.worker } when the v2 bridge is up
local _rrCursor  = 0       -- round-robin cursor over idle workers
local _waiting   = {}      -- tasks for a worker while none is free, oldest first
local _here      = {}      -- assignments with tasks to run on this machine
local _hereTimer = nil     -- set while a turn of theirs is on its way
local _noWorkerSince = nil -- uptime since when no worker has been there at all

local CONFIG_PATH = "/etc/cluster-manager.cfg"

local DEFAULT_CFG = {
  master_address           = nil,            -- REQUIRED: hex address of Master
  hostname                 = nil,            -- defaults to the machine's own (`hostname`)
  compute_profile          = "mixed",        -- "compute_bound" | "io_bound" | "mixed"
  worker_count             = 4,
  -- External storage attached to this node (a RAID block, a tape drive, a
  -- JBOD pool). The Master's scheduler matches a job's storage_preference
  -- against this (§9), so nil means "no external storage" and any job that
  -- names a preference will skip us.
  storage_type             = nil,            -- "raid"|"tape"|"jbod"|"floppy"|"drive"
  storage_capacity         = nil,            -- bytes; operator-declared, 0 if unknown
  cluster_protocol         = "1.0",
  -- How often to retry CLUSTER_REGISTER while we're unregistered.
  register_retry_seconds   = 10,
  -- Lower bound on heartbeat interval — Master suggests one in the ACK,
  -- but we clamp here so a misconfigured Master can't ask us to flood.
  min_heartbeat_seconds    = 2,
  max_heartbeat_seconds    = 30,
  -- Optional: address of a worker bridge (OpenOS worker process) on
  -- the same OC network. If nil, the Manager runs tasks inline.
  worker_bridge_address    = nil,

  -- ── CLUSTER v2 — OpenOS worker bridge (port 2001 + domain) ──────────
  -- When enabled, the Manager registers OpenOS worker machines (the
  -- cluster/openos/cluster-worker.lua daemon) and hands them tasks instead
  -- of running everything inline. Frames are HMAC-authenticated with
  -- worker_bridge_secret (#SEC H21/CR-3 — the SAME 16+ byte secret each
  -- worker's /etc/cluster-worker.cfg carries). Off by default: a Manager
  -- with no workers keeps running tasks inline exactly as before.
  worker_bridge_enabled    = false,
  worker_bridge_domain     = 0,        -- worker port = 2001 + this
  worker_bridge_secret     = nil,      -- REQUIRED when enabled (16+ bytes)
  worker_bridge_bootstrap  = 180,      -- seconds the register window stays open
  -- "opt-in"  → only tasks flagged task.via_bridge run on a worker.
  -- "prefer"  → every task runs on a worker when one is idle (else inline).
  worker_bridge_mode       = "opt-in",
  task_timeout_seconds     = 30,       -- how long a worker with a task may be silent

  --! WHERE THE MASTER'S TASK CODE MAY RUN. An operator decision, because
  --! the honest answer depends on what the machine is for.
  --!
  --! An assignment carries Lua source. It arrives from a TRUSTED peer --
  --! the Master this Manager paired with -- so this is not a question of
  --! hostile code; it is a question of what a HEAVY one costs. An inline
  --! task has this machine for half a second at a time, and nobody on it
  --! gets a key in meanwhile. A cancel ends one, endless or not, at the
  --! end of such a stretch (startTask).
  --!
  --!   "inline"  run tasks on this Manager. The default, and what every
  --!             build before this one did. This box is slow meanwhile.
  --!   "bridge"  never run task code here; hand every task to an OpenOS
  --!             worker over the bridge. An endless one takes out that
  --!             worker, whose only job is running tasks. This
  --!             needs worker_bridge_enabled and at least one worker; an
  --!             assignment arriving with no worker registered is refused,
  --!             and tasks wait their turn while every worker is busy.
  --!   "refuse"  run nothing. Assignments carrying task code are rejected
  --!             at ACK time with a reason the Master can schedule
  --!             around. Strictest, and the right setting for a Manager
  --!             that exists to contribute storage or presence rather
  --!             than compute.
  --!
  --! The default stays "inline" so an upgrade changes nothing on its own;
  --! start() warns on a TOS that cannot end an endless task, and
  --! mgr.status().task_execution reports the live setting.
  task_execution           = "inline",
}

-- ============================================================
-- Helpers
-- ============================================================

local function freshState()
  return {
    registered          = false,
    domain_id           = nil,
    master_addr         = nil,
    heartbeat_interval  = 5,
    last_register_try   = 0,
    workers_active      = 0,
    workers_busy        = 0,
    storage_used        = 0,
    errors_last_min     = 0,
    state               = "active",   -- one of: active, degraded, draining, offline
    started_at          = computer.uptime(),
  }
end

-- The machine's own name: what `hostname NAME` set, or nil while it has only
-- the one every TOS starts with.
local function loadHostname()
  local okN, name = pcall(function() return net.getHostname and net.getHostname() end)
  if okN and type(name) == "string" and name ~= "" and name ~= "tos" then return name end
end

-- fs.readFile + load, NOT io.open/loadfile: neither of those globals
-- exists at rc.d time (compat registers them later, and only when the
-- compat stage runs at all). Text-only load, same as the kernel's rule.
local function loadConfig()
  local out = {}
  for k, v in pairs(DEFAULT_CFG) do out[k] = v end
  if fs.exists(CONFIG_PATH) then
    local src = fs.readFile and fs.readFile(CONFIG_PATH)
    local chunk, err = src and load(src, "=" .. CONFIG_PATH, "t")
    if chunk then
      local ok, result = pcall(chunk)
      if ok and type(result) == "table" then
        for k, v in pairs(result) do out[k] = v end
      else
        log.error(LOG_TAG, "config did not return a table: " .. tostring(result))
      end
    else
      log.error(LOG_TAG, "config load failed: " .. tostring(err))
    end
  end
  if not out.hostname then out.hostname = loadHostname() or "manager" end
  return out
end

-- ============================================================
-- Registration
-- ============================================================

-- Build the §4.1 CLUSTER_REGISTER payload. Pure (cfg + state in, table
-- out) so the storage declaration is unit-testable without a network —
-- see TOS-Dev/usr/lib/tests/test_cluster_storage_pref.lua.
local function registerPayload(cfg, st)
  return {
    hostname         = cfg.hostname,
    profile          = cfg.compute_profile,
    worker_count     = cfg.worker_count,
    -- §4.1. The scheduler reads storage.external_type when matching a
    -- job's storage_preference, and state.registerManager only ever fills
    -- that field from THIS payload. Omitting it left every Manager looking
    -- like external_type="none" forever, so any job naming a preference was
    -- rejected cluster-wide with storage_pref_mismatch. Declared here at
    -- register time; refreshed in-place by the heartbeat (§4.2).
    storage          = {
      external_type     = cfg.storage_type or "none",
      external_capacity = cfg.storage_capacity or 0,
    },
    cluster_protocol = cfg.cluster_protocol,
    started_at       = st.started_at,
    -- Stored tasks and inputs in parts, and results written to storage: the
    -- Master sends a job that needs them only where this is said.
    reads_parts      = true,
  }
end
mgr._registerPayload = registerPayload

local function sendRegister()
  if not _cfg.master_address then
    log.error(LOG_TAG, "no master_address configured; cannot register")
    return false
  end
  local payload = registerPayload(_cfg, _state)
  local pkt = protocol.makePacket(protocol.TYPE.CLUSTER_REGISTER, payload,
    { to = _cfg.master_address })
  local ok, err = net.send(_cfg.master_address, pkt)
  if not ok then
    log.warn(LOG_TAG, "register send failed: " .. tostring(err))
    return false
  end
  _state.last_register_try = computer.uptime()
  log.info(LOG_TAG, "CLUSTER_REGISTER sent to " ..
    _cfg.master_address:sub(1, 8) .. "...")
  return true
end
mgr._sendRegister = sendRegister

local function onRegisterAck(packet, from)
  local p = packet.payload or {}
  if from ~= _cfg.master_address then
    log.warn(LOG_TAG, "register_ack from unexpected sender " .. tostring(from))
    return
  end
  if not p.accepted then
    if _state.registered then
      -- The Master does not know this Manager (any more): it was forgotten
      -- there, or the Master lost its state. Our own heartbeats are what it
      -- is answering, so introduce ourselves again now.
      log.warn(LOG_TAG, "the Master does not know this machine ("
        .. tostring(p.reason) .. "); registering again")
      _state.registered = false
      return mgr._sendRegister()
    end
    log.error(LOG_TAG, "register rejected: " .. tostring(p.reason))
    -- Stay un-registered; the retry timer will try again periodically
    -- in case the Master's policy changes (e.g. operator un-bans us).
    return
  end
  _state.result_acks         = p.result_acks == true
  _state.registered          = true
  _state.domain_id           = p.domain_id
  _state.master_addr         = from
  -- Clamp heartbeat interval to our local bounds.
  local hb = tonumber(p.heartbeat_interval) or 5
  if hb < _cfg.min_heartbeat_seconds then hb = _cfg.min_heartbeat_seconds end
  if hb > _cfg.max_heartbeat_seconds then hb = _cfg.max_heartbeat_seconds end
  _state.heartbeat_interval = hb
  log.info(LOG_TAG, string.format("registered as domain %d (hb=%ds)",
    p.domain_id or -1, hb))
  -- The Master is there, perhaps after a restart: what it missed goes now.
  for _, r in pairs(_results) do r.next_at = 0 end
  mgr._resendResults()
end

-- ============================================================
-- Heartbeat
-- ============================================================

-- A Storage Node on this box (cluster-storage installed beside the
-- Manager) is storage this Manager contributes, and the Master should see
-- how much is left (storage-spec §10, answer 3). Read from the running
-- daemon, never required here: requiring the store would hand back a
-- fresh, empty module rather than the one serving the disk.
local CAPACITY_EVERY = 6          -- heartbeats between unchanged reports
local _capSent, _capBeats = nil, 0
local function localStoreFree()
  local d = package.loaded["cluster-storaged"]
  if type(d) ~= "table" or not (d.isRunning and d.isRunning()) or not d.stats then return nil end
  local ok, st = pcall(d.stats)
  return ok and type(st) == "table" and tonumber(st.free_bytes) or nil
end
mgr._localStoreFree = localStoreFree

--- The assignments this Manager has in hand (spec §4.2 assignments_running):
--- being worked on, or done with a result the Master has not taken yet. The
--- Master requeues what it thinks is here and is not named, so a list too
--- long for a heartbeat is left out rather than cut.
local function assignmentsHeld()
  local ids, seen = {}, {}
  for _, t in ipairs({ _inflight, _results }) do
    for id in pairs(t) do
      if not seen[id] then seen[id] = true; ids[#ids + 1] = id end
    end
  end
  return #ids <= 200 and ids or nil
end

local function sendHeartbeat()
  if not _state.registered or not _state.master_addr then return end
  -- Build a status snapshot. Counters get reset by the operator-side
  -- (errors_last_min) on every send; if we drop a heartbeat the Master
  -- just sees the next one with the accumulated count.
  local snap = {
    state           = _state.state,
    workers_active  = _cfg.worker_count,
    workers_busy    = _state.workers_busy,
    queue_depth     = #_waiting,
    storage_used    = _state.storage_used,
    errors_last_min = _state.errors_last_min,
    uptime          = computer.uptime() - _state.started_at,
    assignments_running = assignmentsHeld(),
    -- Again, not only at registration: a Master updated after this Manager
    -- finds a record its older self wrote, without it.
    reads_parts     = true,
  }
  -- If we have a configured external storage (a tape drive, a JBOD
  -- pool, etc.), advertise its type so the scheduler can match jobs.
  if _cfg.storage_type then
    snap.external_type = _cfg.storage_type
  end
  --! Sent when it changes, and every CAPACITY_EVERY heartbeats otherwise,
  --! not on every one: the number is advisory (a member can fill between
  --! heartbeats, and placement already handles a full one), so it is not
  --! worth a field in every packet.
  local free = localStoreFree()
  if free then
    _capBeats = _capBeats + 1
    if free ~= _capSent or _capBeats >= CAPACITY_EVERY then
      snap.external_capacity = free
      _capSent, _capBeats = free, 0
    end
  end
  local pkt = protocol.makePacket(protocol.TYPE.CLUSTER_HEARTBEAT, snap,
    { to = _state.master_addr })
  local ok = pcall(net.send, _state.master_addr, pkt)
  if ok then _state.errors_last_min = 0 end
end

-- ============================================================
-- Assignment intake + execution
-- ============================================================

--- Validate an incoming assignment. Returns (true) to accept, or
--- (false, reason) to reject. Cheap checks only — the Manager will
--- ACK before starting execution.
local function validateAssignment(p)
  if type(p) ~= "table" then return false, "payload not a table" end
  if not p.assignment_id then return false, "missing assignment_id" end
  if not p.job_id        then return false, "missing job_id" end
  if p.tasks_inline ~= nil and type(p.tasks_inline) ~= "table" then
    return false, "tasks_inline not a list"
  end
  if p.tasks_inline and #p.tasks_inline > 100 then
    return false, "too many tasks_inline (>100)"
  end
  for _, what in ipairs({ "tasks", "inputs" }) do
    local ref, parts = p[what .. "_ref"], p[what .. "_parts"]
    if ref ~= nil and (type(ref) ~= "string" or type(p.store_addr) ~= "string") then
      return false, what .. "_ref needs a store_addr"
    end
    if parts ~= nil and (math.type(parts) ~= "integer" or parts < 1 or parts > 64) then
      return false, what .. "_parts is not a number of parts"
    end
  end
  if p.store_addrs ~= nil then
    if type(p.store_addrs) ~= "table" or #p.store_addrs > 8 then
      return false, "store_addrs not a short list"
    end
    for _, a in ipairs(p.store_addrs) do
      if type(a) ~= "string" then return false, "store_addrs holds a non-address" end
    end
  end
  return true
end

local function sendAssignAck(assignment_id, accepted, reason)
  if not _state.master_addr then return end
  local pkt = protocol.makePacket(protocol.TYPE.CLUSTER_ASSIGN_ACK, {
    assignment_id = assignment_id,
    accepted      = accepted and true or false,
    reason        = reason,
  }, { to = _state.master_addr })
  pcall(net.send, _state.master_addr, pkt)
end

-- == A TASK'S WORLD: the same text in cluster-manager.lua and
-- == openos/cluster-worker.lua. Whoever submits a task does not choose which
-- == of the two runs it, and neither file can load the other, so change both.
-- == (test_cluster_task_parity.lua compares them, and what they do.)
local MAX_PRINT  = 5 * 1024        -- of what one task prints
local MAX_RESULT = 32 * 1024       -- of a result, written out
local MAX_ERROR  = 1000            -- characters of an error message
local SLICE      = 0.5             -- seconds a task works before pause() is one

--- A copy: a task that writes into `string` must spoil only its own.
local function copyLib(lib)
  local c = {}
  for k, v in pairs(lib) do c[k] = v end
  return c
end

--- What a task can use, and a function that gives the text it printed.
--- `_input` is the task's input, whatever it is. `inputs` is the older name:
--- always a table, empty when the input is not one.
local function taskEnv(input)
  local lines, size, cut = {}, 0, false
  local since = computer.uptime()
  local env = {
    _input = input,
    inputs = type(input) == "table" and input or {},
    print = function(...)
      if cut then return end
      local parts = {}
      for i = 1, select("#", ...) do parts[i] = tostring((select(i, ...))) end
      local line = table.concat(parts, "\t")
      if size + #line > MAX_PRINT then
        line, cut = line:sub(1, math.max(0, MAX_PRINT - size)), true
      end
      lines[#lines + 1] = line
      size = size + #line + 1
    end,
    -- For a long task to call as often as it likes: a real pause costs a tick
    -- of the server, so there is one only when the task has worked a while.
    pause = function()
      if computer.uptime() - since < SLICE then return end
      coroutine.yield()
      since = computer.uptime()
    end,
    tostring = tostring, tonumber = tonumber, type = type,
    pairs = pairs, ipairs = ipairs, next = next, select = select,
    pcall = pcall, xpcall = xpcall, error = error, assert = assert,
    unpack = table.unpack,
    table = copyLib(table), string = copyLib(string), math = copyLib(math),
    os = { clock = os.clock, time = os.time, date = os.date },
  }
  env.string.dump = nil
  return env, function()
    if cut then lines[#lines + 1] = "... (cut: a task may print 5 KB)" end
    return #lines > 0 and table.concat(lines, "\n") or nil
  end
end

--- What a task that failed says about it.
local function taskError(kind, e)
  -- The one table here with a text of its own is the machine's, when it ends
  -- code that never paused: a task has no setmetatable.
  local mt = type(e) == "table" and getmetatable(e)
  if type(mt) == "table" and mt.__tostring then e = tostring(e) end
  if e == "too long without yielding" then
    e = "it computed for longer than the machine allows without a pause (5 seconds unless the server says "
      .. "otherwise); call pause() in its loops, or split it into smaller tasks"
  end
  local text = (type(e) == "string" or type(e) == "number") and tostring(e)
    or "the error is a " .. type(e) .. ", not a message"
  if #text > MAX_ERROR then text = text:sub(1, MAX_ERROR) .. "..." end
  return kind .. ": " .. text
end

--- What stops `v` being sent as a result: a sentence, or nil when nothing
--- does. A function used to arrive as nil under "ok"; 1/0, or a table that
--- holds itself, made a packet the other side throws away, or none at all.
local function unsendable(v, depth, inside)
  local t = type(v)
  if t == "function" or t == "thread" or t == "userdata" then return "a " .. t end
  if t == "number" and (v ~= v or v == math.huge or v == -math.huge) then
    return "a number that is " .. (v ~= v and "not a number (0/0)" or "infinite")
  end
  if t ~= "table" then return nil end
  if inside[v] then return "a table that holds itself" end
  if depth > 40 then return "tables more than 40 deep" end
  inside[v] = true
  for k, x in pairs(v) do
    if type(k) ~= "string" and type(k) ~= "number" and type(k) ~= "boolean" then
      return "a table with a " .. type(k) .. " as a key"
    end
    local why = unsendable(k, depth + 1, inside) or unsendable(x, depth + 1, inside)
    if why then return why end
  end
  inside[v] = nil
  return nil
end

--- `v` written out by `write`, or nil and why it cannot be a result.
local function writeResult(v, write)
  local why = unsendable(v, 1, {})
  if why then return nil, "result: " .. why .. " cannot be sent back" end
  local text = write(v)
  if #text > MAX_RESULT then
    return nil, ("result: too big to send back: %d KB of at most %d. Return less, or split the job")
      :format(math.ceil(#text / 1024), MAX_RESULT // 1024)
  end
  return text
end
-- == end of A TASK'S WORLD

--! GETTING A RESULT TO THE MASTER. It was one packet, sent once, and nobody
--! looked at whether it left: over about 4.3 KB the modem refused it, a lost
--! packet was lost, a Master that was restarting never heard it, and each
--! time the job read "running" for ever. So: a result stays here until the
--! Master says it has it (sendResultAck there), is sent again until then,
--! and goes in parts when it is not small. A Master before 1.2.2 has neither
--! acks nor parts (it does not say result_acks when we register); it gets
--! one packet once, as before, or a failure it can read when that is too big.
--! (test_cluster_stuck_jobs.lua)
local ONE_PACKET  = 1500           -- a payload up to this goes as one packet
local PART        = 2000           -- fits however the packet has to escape it
local RETRY_FIRST, RETRY_MOST = 10, 60

local function encodeResult(payload)
  local serialize = firstRequire("kernel.serialize")
  local ok, blob = pcall(serialize.compact, payload)
  return ok and blob or nil, blob
end

local function toMaster(kind, payload)
  local pkt = protocol.makePacket(kind, payload, { to = _state.master_addr })
  local ok, sent, err = pcall(net.send, _state.master_addr, pkt)
  if not ok then return false, tostring(sent) end
  return sent ~= false, err
end

local function transmitResult(r)
  if #r.blob <= ONE_PACKET or not _state.result_acks then
    local sent, err = toMaster(protocol.TYPE.CLUSTER_RESULT, r.payload)
    if not sent and not _state.result_acks and tostring(err):find("too large", 1, true) then
      log.error(LOG_TAG, "the result of assignment " .. tostring(r.id)
        .. " does not fit one packet, and this Master takes only one")
      toMaster(protocol.TYPE.CLUSTER_RESULT, { assignment_id = r.id, status = "failed",
        errors = { "the result is too big for one packet: update cluster-master" },
        stats = r.payload.stats, attempt = r.payload.attempt, final = true })
    end
    return
  end
  local total = math.ceil(#r.blob / PART)
  for i = 1, total do
    toMaster(protocol.TYPE.CLUSTER_RESULT_CHUNK, { assignment_id = r.id,
      chunk_idx = i, chunk_total = total, whole = true, attempt = r.payload.attempt,
      data = r.blob:sub((i - 1) * PART + 1, i * PART) })
  end
end

-- == RESULTS THAT GO TO PUBLIC STORAGE (result_sink = "public")
-- The job's pass (result_pass) lets this machine write under the job's
-- results/ on the members in store_addrs; the Master is told where it went.
local STORED_MOST  = 64 * PART     -- what the outputs of one assignment may be
local STORED_TTL   = 4 * 3600      -- the Master extends it from there
local PUT_TIMEOUT  = 10

--- Is this Storage Node on this machine? No modem reaches itself.
local function isHere(storeAddr)
  for a in firstRequire("component").list("modem") do
    if a == storeAddr then return true end
  end
  return false
end

--- One request to a node over §3.2's plain framing, on the port that asks
--- for no trust. `heard(reply)` returns a value, or nil and why not, when it
--- has heard enough; done(value) or done(nil, why).
local function askNode(storeAddr, request, op, timeout, heard, done)
  local cproto = firstRequire("cluster.protocol")
  local serialize = firstRequire("kernel.serialize")
  local component = firstRequire("component")
  local addr = component and component.list and component.list("modem")()
  local modem = addr and component.proxy(addr)
  if not (cproto and serialize and modem) then return done(nil, "no_modem") end
  local port = cproto.PORT.PUBLIC_READ
  local opened = false
  if modem.isOpen and not modem.isOpen(port) then opened = modem.open(port) end

  local listener, timer
  local function finish(value, err)
    if listener then event.off("modem_message", listener); listener = nil end
    if timer then event.cancelTimer(timer); timer = nil end
    if opened then pcall(modem.close, port); opened = false end
    done(value, err)
  end
  listener = event.on("modem_message", function(_, _, from, msgPort, _, data)
    if msgPort ~= port or from ~= storeAddr then return end
    local ok, msg = pcall(serialize.decode, data, { maxBytes = 8192 })
    if not ok or type(msg) ~= "table" or msg.magic ~= cproto.PUB_MAGIC
       or msg.op ~= op or msg.req_id ~= request.req_id or msg.key ~= request.key then
      return
    end
    local value, err = heard(msg)
    if value ~= nil or err then finish(value, err) end
  end, "cluster-mgr.store")
  timer = event.timer(timeout, function() timer = nil; finish(nil, "timed out") end)
  local okS, errS = pcall(modem.send, storeAddr, port, serialize.compact(request))
  if not okS then finish(nil, tostring(errS)) end
end

-- One part to one member: done(true) or done(nil, why).
local function putPart(addr, key, data, pass, reqId, done)
  if isHere(addr) then
    local store = firstRequire("cluster.store")
    local ok, why = nil, "no local store"
    if store then ok, why = store.put(key, data, { ttl = STORED_TTL, overwrite = true }) end
    event.timer(0, function() done(ok and true, why) end)   -- and let go of the machine
    return
  end
  askNode(addr, { magic = firstRequire("cluster.protocol").PUB_MAGIC, op = "PUT",
    key = key, data = data, ttl = STORED_TTL, req_id = reqId,
    sig = firstRequire("kernel.crypto").hmac(pass, key .. "\0" .. data) }, "PUT_RES", PUT_TIMEOUT,
    function(msg) if msg.err then return nil, tostring(msg.err) end return true end, done)
end

--- `text` under `base`, on every member that takes all of it.
--- done(addrs, parts, why): the members that did, and why another did not.
local function putStored(base, text, addrs, pass, reqId, done)
  local parts, good, why = math.max(1, math.ceil(#text / PART)), {}, nil
  local function step(m, i, tries)
    local addr = addrs[m]
    if not addr then return done(good, parts, why) end
    if i > parts then
      good[#good + 1] = addr
      return step(m + 1, 1, 1)
    end
    putPart(addr, parts == 1 and base or base .. "/" .. i, text:sub((i - 1) * PART + 1, i * PART),
      pass, reqId, function(ok, err)
        if ok then return step(m, i + 1, 1) end
        -- A packet can be lost; a no is a no.
        if err == "timed out" and tries < 2 then return step(m, i, tries + 1) end
        why = addr:sub(1, 8) .. ": " .. tostring(err)
        step(m + 1, 1, 1)
      end)
  end
  step(1, 1, 1)
end

local finishResult

-- The outputs to storage, then the result with their place in it. It is in
-- _results the whole time, so the heartbeat still names the assignment.
local function storeResult(p, payload)
  local r = { id = payload.assignment_id, storing = true }
  local text, eerr = encodeResult(payload.output_inline)
  if not text or #text > STORED_MOST then
    payload.status, payload.output_inline, payload.final = "failed", nil, true
    payload.errors = { text
      and string.format("the result is too big for Public storage: %d KB of at most %d. Return less, or split the job",
            math.ceil(#text / 1024), STORED_MOST // 1024)
      or "the result cannot be stored: " .. tostring(eerr) }
    return finishResult(payload)
  end
  if #text <= ONE_PACKET then return finishResult(payload) end   -- no point: it fits, and goes sealed
  _results[r.id] = r
  local base = ("job-%d/results/%d-%d"):format(p.job_id, r.id, p.attempt or 1)
  putStored(base, text, p.store_addrs, p.result_pass, r.id, function(addrs, parts, why)
    if _results[r.id] ~= r then return end        -- a newer try, or a stop
    if addrs[1] then
      payload.output_inline = nil
      payload.output_ref, payload.output_parts = "public://" .. base, parts
      payload.output_addrs, payload.output_bytes = addrs, #text
      return finishResult(payload)
    end
    log.warn(LOG_TAG, "assignment " .. tostring(r.id) .. ": Public storage did not take its result: "
      .. tostring(why))
    finishResult(payload, why)                    -- the Master takes it, if it is small enough
  end)
end

local function sendResult(assignment_id, status, output, errors, stats, attempt, final, p)
  if not _state.master_addr then return end
  local payload = { assignment_id = assignment_id, status = status,
    output_inline = output, errors = errors, stats = stats, attempt = attempt, final = final }
  if p and p.result_pass and type(p.store_addrs) == "table" and _state.result_acks
     and type(output) == "table" and next(output) ~= nil then
    return storeResult(p, payload)
  end
  finishResult(payload)
end

--- Send a result, and keep it until the Master has it. `unstored`: why
--- storage did not take what was meant for it.
function finishResult(payload, unstored)
  local assignment_id = payload.assignment_id
  local blob, eerr = encodeResult(payload)
  if not blob or #blob > MAX_RESULT then
    local why = blob and unstored
      and string.format("the result is %d KB, and Public storage did not take it: %s",
            math.ceil(#blob / 1024), unstored)
      or blob
      and string.format("the result is too big to send back: %d KB of at most %d. Return less, or split the job",
            math.ceil(#blob / 1024), MAX_RESULT // 1024)
      or "the result cannot be sent back: " .. tostring(eerr)
    payload.status, payload.output_inline, payload.errors = "failed", nil, { why }
    payload.final = not unstored         -- storage may take it next time
    blob = encodeResult(payload)
  end
  local r = { id = assignment_id, payload = payload, blob = blob, wait = RETRY_FIRST,
              next_at = computer.uptime() + RETRY_FIRST }
  _results[assignment_id] = _state.result_acks and r or nil
  transmitResult(r)
end

function mgr._resendResults()
  if not _state.registered then return end
  local now = computer.uptime()
  for _, r in pairs(_results) do
    if not r.storing and now >= r.next_at then
      transmitResult(r)
      r.next_at, r.wait = now + r.wait, math.min(r.wait * 2, RETRY_MOST)
    end
  end
end

local function onResultAck(packet, from)
  local p = packet.payload or {}
  if from ~= _state.master_addr or p.result ~= true then return end
  local r = p.assignment_id ~= nil and _results[p.assignment_id]
  if r and not r.storing then _results[p.assignment_id] = nil end
end

-- CLUSTER-7 — task cancellation. Each inflight entry carries a `cancelled`
-- flag. oneTurn looks at it before every task and every slice of one, and a
-- cancel that lands before the dispatch timer fires runs nothing at all.
--! A slice ends at a pause(), and also where the task has none: kernel.instrument
--! puts a countdown in its loops and functions as it is loaded. Until
--! 2026-12-25 that part was a debug.sethook, which OpenComputers does not hand
--! out, so on every real machine an endless task ran until OC ended it, with
--! every seat on the box frozen meanwhile. On a TOS without kernel.instrument
--! it still does; mgr.status().cancel_midtask says which this is.
local instrument = firstRequire("kernel.instrument")

--- A task's result, or nil and an error when it could never reach the Master.
local function sendable(res, err)
  if res == nil then return nil, err end
  local serialize = firstRequire("kernel.serialize")
  local text, why = writeResult(res, serialize.compact)
  if text then return res, err end
  return nil, err or why
end

--- Begin one inline task: { code = "<lua source>", input = <any> }.
--- @param task table — task spec, with code
--- @param input any — what the code sees as `_input`
--- @param inflight table — _inflight[id] record, for its .cancelled
--- @return { co, printed } for runSlice | nil, why it does not load
local function startTask(task, input, inflight)
  local env, printed = taskEnv(input)
  local pause, co = env.pause, nil
  local fn, lerr
  if instrument then
    fn, lerr = instrument.load(task.code, "=cluster:task", env, function()
      if inflight and inflight.cancelled then error("cancelled by CLUSTER_CANCEL", 0) end
      -- Not where Lua cannot: in a sort's comparison, or a gsub's function.
      if coroutine.running() == co and coroutine.isyieldable() then pause() end
    end, true)
  else
    fn, lerr = load(task.code, "=cluster:task", "t", env)
  end
  if not fn then return nil, taskError("compile", lerr) end
  co = coroutine.create(fn)
  return { co = co, printed = printed }
end

--- Go on with a task until it ends or pauses. Its result is what the code
--- returns first, or else what it printed.
--- @return true when it only paused | false, result, error
local function runSlice(t, inflight)
  local co, printed = t.co, t.printed
  local ok, result = coroutine.resume(co)
  if ok and coroutine.status(co) ~= "dead" then return true end
  if not ok then
    -- Our own countdown stopped it. A task whose error merely says "cancelled"
    -- has failed.
    if inflight and inflight.cancelled then return false, nil, "cancelled" end
    return false, printed(), taskError("runtime", result)
  end
  if result == nil then result = printed() end
  return false, result
end

--! Tasks run here one at a time, and every task, and every slice of one that
--! pauses, in an event-loop cycle of its own. All of an assignment, up to 40,
--! used to run in one cycle. OpenComputers allows 5 seconds from one pause to
--! the next for the lot of them, so the task that crossed the line failed
--! however short it was, the ones after it had half a second between them, and
--! no key, packet or cancel was heard until the end.
--! (test_cluster_long_tasks.lua)
--
-- An entry of _here is one assignment: { inflight, record, todo = { { i, task,
-- input }... }, at = the one it is on, now = that one begun }. Assignments take
-- turns, so a short one need not wait for a long one to end.
local function oneTurn(run)
  local item, res, err = run.todo[run.at], nil, "cancelled"
  if not run.inflight.cancelled then
    if not run.now then run.now, err = startTask(item.task, item.input, run.inflight) end
    if run.now then
      local paused
      paused, res, err = runSlice(run.now, run.inflight)
      if paused then return end
    end
  end
  run.now, run.at = nil, run.at + 1
  run.record(item.i, res, err)
end

local function runHere()
  _hereTimer = nil
  local run = table.remove(_here, 1)
  if run then
    local ok, why = pcall(oneTurn, run)
    if not ok then run.inflight.broke(why)
    elseif run.todo[run.at] then _here[#_here + 1] = run end
  end
  if _here[1] and not _hereTimer then _hereTimer = event.timer(0, runHere) end
end

-- CLUSTER v2 — assignment dispatch can now run each task EITHER inline on
-- the Manager OR on a registered OpenOS worker over the authenticated bridge.
-- Worker dispatch is asynchronous (results arrive in later event-loop ticks),
-- so the assignment is finished by a callback once every task has reported,
-- not by a straight-line loop. The two pure helpers below are unit-tested.

--- Dominant status for an assignment from its per-task tallies. Cancellation
--- wins (the operator asked us to stop); else ok / failed (all errored) /
--- partial. Shared by the inline and bridge result paths.
local function aggregateStatus(total, errorCount, cancelledCount)
  if cancelledCount > 0 then return "cancelled" end
  if errorCount == 0 then return "ok" end
  if total > 0 and errorCount == total then return "failed" end
  return "partial"
end
mgr._aggregateStatus = aggregateStatus

--- Where a task runs: "bridge" (an OpenOS worker), "inline" (this
--- Manager), or "refuse" (nowhere — the operator's task_execution policy
--- forbids the only place it could have run; see DEFAULT_CFG).
--- Bridge when one is up AND the task opts in (via_bridge) or the mode
--- prefers it; `policy` then has the last word over an inline landing.
local function routeTask(task, bridgeAvailable, mode, policy)
  local want = "inline"
  if bridgeAvailable then
    if type(task) == "table" and task.via_bridge == true then want = "bridge"
    elseif mode == "prefer" then want = "bridge" end
  end
  if want == "inline" then
    if policy == "refuse" then return "refuse" end
    if policy == "bridge" then
      -- Bridge-only: use a worker if there is one, never fall back here.
      return bridgeAvailable and "bridge" or "refuse"
    end
  end
  return want
end
mgr._routeTask = routeTask

--- Can this Manager run an assignment's tasks at all, under the current
--- policy? Pure. Used at ACK time so the Master learns to schedule
--- elsewhere instead of collecting a failure per task.
local function canAcceptTasks(taskCount, policy, bridgeAvailable)
  if (taskCount or 0) == 0 then return true end          -- nothing to run
  if policy == "refuse" then return false, "task_execution=refuse" end
  if policy == "bridge" and not bridgeAvailable then
    return false, "task_execution=bridge and no worker bridge is up"
  end
  return true
end
mgr._canAcceptTasks = canAcceptTasks

--- Round-robin pick of an idle bridge worker, or nil if none/no bridge.
local function pickIdleWorker()
  if not _bridge or not _bridge.mod or not _bridge.mod.list then return nil end
  local idle = {}
  for _, w in ipairs(_bridge.mod.list()) do
    if w.state == "idle" then idle[#idle + 1] = w.addr end
  end
  if #idle == 0 then return nil end
  _rrCursor = (_rrCursor % #idle) + 1
  return idle[_rrCursor]
end

--- A per-assignment result COLLECTOR. State-free w.r.t. the module (takes
--- the task count + an onDone callback), so it unit-tests in isolation.
--- collector.record(i, res, err) is idempotent PER INDEX — a worker result
--- racing a cancel for the same task can't double-count, and the assignment
--- finishes exactly once (onDone) when every task has reported. err shapes:
--- nil = ok, "cancelled" = cancelled, anything else = an error string.
local function newCollector(total, onDone)
  local c = {
    total = total, done = 0, errorCount = 0, cancelledCount = 0,
    outputs = {}, errors = {}, recorded = {}, finished = false, unsent = 0,
  }
  local function maybeFinish()
    if c.finished or c.done < c.total then return end
    c.finished = true
    onDone(aggregateStatus(c.total, c.errorCount, c.cancelledCount),
      c.outputs, c.errorCount > 0 and c.errors or nil,
      { errorCount = c.errorCount, cancelledCount = c.cancelledCount,
        -- Nothing failed but results that cannot be sent: another try ends
        -- the same way, and the Master need not make one.
        final = c.unsent > 0 and c.unsent == c.errorCount or nil })
  end
  function c.record(i, res, err)
    if c.recorded[i] then return end
    c.recorded[i] = true
    res, err = sendable(res, err)
    c.outputs[i] = res
    if err == "cancelled" then
      c.cancelledCount = c.cancelledCount + 1
    elseif err then
      c.errors[i] = err
      c.errorCount = c.errorCount + 1
      if tostring(err):find("^result: ") then c.unsent = c.unsent + 1 end
    end
    c.done = c.done + 1
    maybeFinish()
  end
  if total <= 0 then maybeFinish() end   -- empty assignment finishes now
  return c
end
mgr._newCollector = newCollector

-- Map an OpenOS worker RESULT frame's status to our (res, err) shape.
local function workerResultToErr(result)
  local s = result.status
  if s == "ok"        then return result.output, nil end
  if s == "cancelled" then return result.output, "cancelled" end
  if s == "timeout"   then return result.output, "timeout: " .. tostring(result.err or "") end
  return result.output, result.err or s or "worker error"
end

-- What the Master put on the Storage Node (tasks_ref and inputs_ref, §4.3).
-- Read back over §3.2's plain framing on the read port, chunk by chunk.
--! Until 2026-11-01 nothing did this. dispatchAssignment took
--! `p.tasks_inline or {}`, so a job that spilled ran no tasks at all, and the
--! assignment reported ok, with zero tasks, and the job read "done". A pointer
--! that cannot be followed has to be a failure.
local FETCH_TIMEOUT = 15

-- One key from one member. `done(text)` or `done(nil, why)`.
local function fetchKeyFrom(key, reqId, storeAddr, done)
  -- cluster-storage pulls a Manager onto the node's own box, so a node on
  -- this machine is read directly.
  if isHere(storeAddr) then
    local store = firstRequire("cluster.store")
    if not store then return done(nil, "no local store") end
    local data, err = store.get(key)
    if not data then return done(nil, "store: " .. tostring(err)) end
    return done(data)
  end
  local parts, got = {}, 0
  askNode(storeAddr, firstRequire("cluster.protocol").pubGet(key, reqId), "RES", FETCH_TIMEOUT,
    function(msg)
      if msg.err then return nil, "store: " .. tostring(msg.err) end
      if type(msg.data) ~= "string" or parts[msg.chunk or 1] then return end
      parts[msg.chunk or 1] = msg.data
      got = got + 1
      if got >= (msg.total or 1) then return table.concat(parts) end
    end, done)
end

--- The value under `ref`, in `count` parts, each from the first member that
--- has it, in the Master's order. A storage POOL writes job-<id>/ keys to
--- two members (storage-spec §5), and that replica exists so a member that is
--- down costs a retry here instead of the assignment. One node is a list of
--- one. `done(value)` or `done(nil, why)`.
local function fetchStored(p, ref, count, done)
  local addrs, seen = {}, {}
  local function add(a)
    if type(a) == "string" and not seen[a] then seen[a] = true; addrs[#addrs + 1] = a end
  end
  add(p.store_addr)
  for _, a in ipairs(type(p.store_addrs) == "table" and p.store_addrs or {}) do add(a) end
  local base, texts = ref:gsub("^public://", ""), {}
  count = count or 1
  local function part(i)
    if i > count then
      local text = table.concat(texts)
      local ok, value = pcall(firstRequire("kernel.serialize").decode, text, { maxBytes = #text })
      if ok and value ~= nil then return done(value) end
      return done(nil, "it did not decode")
    end
    local key, whys = count == 1 and base or (base .. "/" .. i), {}
    local function try(n)
      if n > #addrs then
        return done(nil, #addrs == 1 and whys[1]
          or ("no member had it: " .. table.concat(whys, "; ")))
      end
      fetchKeyFrom(key, p.assignment_id, addrs[n], function(text, why)
        if text then texts[i] = text; return part(i + 1) end
        whys[#whys + 1] = (#addrs == 1) and tostring(why)
          or (addrs[n]:sub(1, 8) .. " " .. tostring(why))
        try(n + 1)
      end)
    end
    try(1)
  end
  part(1)
end

local WORKER_GRACE = 60       -- seconds with no worker at all before giving up

--- Is any worker there: free, or at work.
local function workerPresent()
  for _, w in ipairs(_bridge and _bridge.mod and _bridge.mod.list() or {}) do
    if w.state == "idle" or w.state == "busy" then return true end
  end
  return false
end

--- Hand out the tasks that wait for a worker (task_execution = "bridge").
--! This Manager may not run them, and used to: with one worker busy the
--! next task ran right here, on the machine the setting is meant to keep
--! task code off.
local function serveWaiting()
  if #_waiting == 0 then _noWorkerSince = nil return end
  if workerPresent() then _noWorkerSince = nil
  else
    _noWorkerSince = _noWorkerSince or computer.uptime()
    if computer.uptime() - _noWorkerSince >= WORKER_GRACE then
      local lost = _waiting
      _waiting, _noWorkerSince = {}, nil
      for _, t in ipairs(lost) do
        t.record(t.i, nil, "no worker has answered for a minute, and task_execution=bridge "
          .. "keeps tasks off the Manager")
      end
    end
    return
  end
  while _waiting[1] do
    local t = _waiting[1]
    if not t.inflight.cancelled then
      local addr = pickIdleWorker()
      if not addr then break end
      local sent, why = t.send(addr)
      if not sent then t.record(t.i, nil, "could not be handed to a worker: " .. tostring(why)) end
    end
    table.remove(_waiting, 1)
  end
end

local function dispatchAssignment(p, inflight)
  local id = p.assignment_id
  local tasks = p.tasks_inline or {}
  local started_at = computer.uptime()
  -- `inflight` is the record onAssign made; it may already be cancelled, or
  -- replaced by a newer try at the same assignment, which has its own.
  if inflight.superseded then return end
  inflight.pending = nil
  if inflight.cancelled then
    -- Cancelled between the ACK and now: nothing ran, say so once.
    _inflight[id] = nil
    sendResult(id, "cancelled", nil, nil,
      { duration = 0, task_count = #tasks, error_count = 0, cancelled_count = #tasks }, p.attempt)
    return
  end
  _state.workers_busy = _state.workers_busy + 1

  inflight.collector = newCollector(#tasks,
    function(status, outputs, errors, tallies)
      _state.workers_busy   = math.max(0, _state.workers_busy - 1)
      _state.errors_last_min = _state.errors_last_min + (tallies.errorCount or 0)
      if inflight.superseded then return end      -- the newer try reports
      _inflight[id] = nil
      sendResult(id, status, outputs, errors, {
        duration        = computer.uptime() - (p.dispatched_at or started_at),
        task_count      = #tasks,
        error_count     = tallies.errorCount,
        cancelled_count = tallies.cancelledCount,
      }, p.attempt, tallies.final, p)
    end)

  -- Empty assignment already finished inside newCollector.
  if #tasks == 0 then return end

  local record = inflight.collector.record
  local here = {}                 -- the ones this machine runs itself
  for i, task in ipairs(tasks) do
    --! A job file can hold anything. A number among the tasks raised an error
    --! here, and the tasks beside it never ran. (test_cluster_stuck_jobs.lua)
    local good = type(task) == "table" and type(task.code) == "string"
    local input
    if good then input = task.input end
    if input == nil then input = p.inputs_inline end    -- the whole job's
    -- To one worker. True when it went; the callback finishes it.
    local function send(addr)
      local tid, why = _bridge.mod.dispatch(addr, task.code, {
        input   = input,
        timeout = _cfg.task_timeout_seconds,
        on_result = function(_wa, _tid, result)
          inflight.bridgeTids[i] = nil
          record(i, workerResultToErr(result))
          -- That worker is free. Not from in here: this may be the bridge's
          -- own walk over its tasks.
          if #_waiting > 0 then event.timer(0, serveWaiting) end
        end,
      })
      if tid then inflight.bridgeTids[i] = tid end
      return tid ~= nil, why
    end
    if inflight.cancelled then
      record(i, nil, "cancelled")
    elseif not good then
      record(i, nil, "malformed task")
    else
      local route = routeTask(task, _bridge ~= nil, _cfg.worker_bridge_mode, _cfg.task_execution)
      if route == "refuse" then
        -- The operator's policy forbids the only place this could run.
        record(i, nil, "refused by task_execution=" .. tostring(_cfg.task_execution))
      elseif route == "bridge" and _cfg.task_execution == "bridge" then
        _waiting[#_waiting + 1] = { i = i, inflight = inflight, record = record, send = send }
      else
        -- A worker when one is wanted and free, and here otherwise: the
        -- documented fallback of "opt-in" and "prefer".
        local addr = route == "bridge" and pickIdleWorker()
        if not (addr and send(addr)) then here[#here + 1] = { i = i, task = task, input = input } end
      end
    end
  end
  serveWaiting()
  if here[1] then
    _here[#_here + 1] = { inflight = inflight, record = record, todo = here, at = 1 }
    if not _hereTimer then _hereTimer = event.timer(0, runHere) end
  end
  -- The assignment finishes on the last record(), whoever makes it. That is
  -- idempotent, so nothing double-fires.
end

-- Tasks already out on a worker won't be stopped by the inline sethook:
-- cancel them on the bridge and record each as cancelled. record() is
-- per-index idempotent, so a worker result that races this is harmless, and
-- finishing the assignment no longer depends on a callback that may never
-- arrive after a bridge cancel.
local function cancelOnWorkers(in_f)
  if not (in_f.bridgeTids and in_f.collector) then return end
  for i, tid in pairs(in_f.bridgeTids) do
    if _bridge and _bridge.mod and _bridge.mod.cancel then
      pcall(_bridge.mod.cancel, tid)
    end
    in_f.collector.record(i, nil, "cancelled")
  end
  for k = #_waiting, 1, -1 do
    local t = _waiting[k]
    if t.inflight == in_f then
      table.remove(_waiting, k)
      t.record(t.i, nil, "cancelled")
    end
  end
end

local function onAssign(packet, from)
  if from ~= _state.master_addr then
    log.warn(LOG_TAG, "assign from non-master " .. tostring(from):sub(1, 8))
    return
  end
  local p = packet.payload or {}
  local ok, why = validateAssignment(p)
  if not ok then
    sendAssignAck(p.assignment_id, false, why)
    return
  end
  if _state.state == "draining" then
    sendAssignAck(p.assignment_id, false, "draining")
    return
  end
  -- Reject at ACK time when the policy means nothing here could run it:
  -- the Master can then schedule the job somewhere that will, instead of
  -- collecting one refusal per task and calling the assignment failed. A
  -- list on a Storage Node is not read yet, but there is one.
  local count = p.tasks_ref and 1 or p.tasks_inline and #p.tasks_inline or 0
  local canRun, whyNot = canAcceptTasks(count, _cfg.task_execution, _bridge ~= nil)
  if canRun and count > 0 and _cfg.task_execution == "bridge" and not workerPresent() then
    canRun, whyNot = false, "task_execution=bridge and no worker is here"
  end
  if not canRun then
    sendAssignAck(p.assignment_id, false, whyNot)
    log.info(LOG_TAG, "assignment refused: " .. tostring(whyNot))
    return
  end
  sendAssignAck(p.assignment_id, true)
  --! Inflight from the ACK onward, not from the dispatch. The dispatch
  --! runs one event-loop cycle later, and a CLUSTER_CANCEL landing in
  --! that window used to find nothing inflight: it reported "cancelled"
  --! to the Master, and then the timer fired and ran the assignment
  --! anyway, reporting a SECOND result. The pending record makes the
  --! cancel land on the assignment it was meant for.
  -- The same assignment again is the Master's next try at it (or another
  -- Master's, that lost its counters): what this machine has under that
  -- number, running or waiting to be taken, answers a question that is no
  -- longer being asked.
  local before = _inflight[p.assignment_id]
  if before then
    before.superseded, before.cancelled = true, true
    cancelOnWorkers(before)
  end
  _results[p.assignment_id] = nil
  local inflight = { id = p.assignment_id, p = p, cancelled = false,
                     pending = true, bridgeTids = {} }
  _inflight[p.assignment_id] = inflight
  -- A fault of ours must not leave the Master waiting.
  function inflight.broke(derr)
    log.error(LOG_TAG, "assignment " .. tostring(p.assignment_id) .. ": " .. tostring(derr))
    --! And must not keep a place: after four of them this Manager was full
    --! until somebody restarted it. (test_cluster_stuck_jobs.lua)
    local c = inflight.collector
    if c and not c.finished then
      c.finished, inflight.cancelled = true, true
      _state.workers_busy = math.max(0, _state.workers_busy - 1)
      cancelOnWorkers(inflight)
    end
    if inflight.superseded then return end
    _inflight[p.assignment_id] = nil
    sendResult(p.assignment_id, "failed", nil, { "the Manager could not run it: " .. tostring(derr) },
      nil, p.attempt)
  end
  local function run()
    local okD, derr = pcall(dispatchAssignment, p, inflight)
    if not okD then inflight.broke(derr) end
  end
  -- Run in a separate event-loop cycle so this handler returns fast
  -- (the spec mandates an ACK within a heartbeat interval).
  -- What of it is on a Storage Node (`what` is tasks or inputs), then `go`.
  local function fetched(what, go)
    local ref = p[what .. "_ref"]
    if not ref then return go() end
    fetchStored(p, ref, p[what .. "_parts"], function(value, err)
      if inflight.superseded then return end
      if what == "tasks" and value ~= nil and type(value) ~= "table" then
        value, err = nil, "it is not a list"
      end
      if value ~= nil then
        p[what .. "_inline"] = value
        return go()
      end
      log.warn(LOG_TAG, "assignment " .. tostring(p.assignment_id)
        .. ": cannot read its " .. what .. ": " .. tostring(err))
      _inflight[p.assignment_id] = nil
      sendResult(p.assignment_id, "failed", nil, { "cannot read " .. what .. ": " .. tostring(err) },
        { duration = 0, task_count = 0, error_count = 1, cancelled_count = 0 }, p.attempt)
    end)
  end
  event.timer(0.1, function()
    fetched("tasks", function() fetched("inputs", run) end)
  end)
end

local function onCancel(packet, from)
  -- CLUSTER-7 — REAL cancellation: flip the inflight record's
  -- `cancelled` flag. runHere reads it before each task and after each
  -- pause of one, and the collector then takes the "cancelled" status to
  -- the Master via sendResult.
  --
  -- We do NOT clear _inflight here. That happens when the last task has
  -- reported, so the bookkeeping stays consistent regardless of where the
  -- cancellation lands (between tasks vs. mid-task vs. just after the last
  -- task finished legitimately).
  local p = packet.payload or {}
  -- Sender check FIRST. It used to come after the unknown-id branch, so
  -- any peer could make this node emit "cancelled" results to the Master
  -- for assignment ids it did not hold.
  if from and from ~= _state.master_addr then
    log.warn(LOG_TAG, "cancel from non-master " .. tostring(from):sub(1, 8) .. " ignored")
    return
  end
  local in_f = _inflight[p.assignment_id]
  if not in_f then
    -- Finished already and on its way: the Master will say what it makes of it.
    if _results[p.assignment_id] then return end
    -- The Master cancelled an assignment we don't have inflight. Could
    -- be a stale cancel arriving after we already finished. Send a
    -- best-effort cancelled-shaped result back so the Master's view
    -- doesn't sit in "running" forever, matching the old behaviour.
    sendResult(p.assignment_id, "cancelled", nil, nil,
      { reason = "cancel_for_unknown_inflight" }, p.attempt)
    return
  end
  in_f.cancelled = true
  if in_f.pending then
    -- ACKed, not yet dispatched: the dispatch timer will see the flag
    -- and report "cancelled" without running anything.
    log.info(LOG_TAG, string.format("cancel before dispatch for assignment %s",
      tostring(p.assignment_id)))
    return
  end
  cancelOnWorkers(in_f)
  log.info(LOG_TAG, string.format("cancel flagged for assignment %d", p.assignment_id))
end

local function onDrain(packet, from)
  if from ~= _state.master_addr then return end
  local p = type(packet) == "table" and packet.payload or nil
  -- The Master's undrain is the same type with `undrain = true` (a new
  -- wire type would need a new kernel). Without this a drain from the
  -- Master could only be ended here, by hand.
  if type(p) == "table" and p.undrain == true then
    if _state.state == "draining" then
      log.info(LOG_TAG, "undrain requested")
      _state.state = "active"
    end
    return
  end
  log.info(LOG_TAG, "drain requested")
  _state.state = "draining"
end

-- ============================================================
-- Timer ticks
-- ============================================================

local function registerTick()
  if _state.registered then return end
  if computer.uptime() - _state.last_register_try < _cfg.register_retry_seconds then
    return
  end
  sendRegister()
end

local function heartbeatTick()
  if not _state.registered then return end
  -- The timer ticks at min_heartbeat_seconds; the Master's negotiated
  -- interval (clamped in onRegisterAck) is honoured here. It used to be
  -- stored and never read, so every Manager heartbeated at the floor
  -- rate whatever the Master asked for.
  local now = computer.uptime()
  if now - (_state.last_heartbeat or 0) < (_state.heartbeat_interval or 0) then return end
  _state.last_heartbeat = now
  sendHeartbeat()
end

-- ============================================================
-- Public API
-- ============================================================

function mgr.start()
  if _running then return true end
  _cfg = loadConfig()
  _state = freshState()
  _inflight, _results, _waiting, _noWorkerSince = {}, {}, {}, nil
  _here, _hereTimer = {}, nil
  if not _cfg.master_address then
    log.error(LOG_TAG, "no master_address in /etc/cluster-manager.cfg; refusing to start")
    return false, "no master_address"
  end

  -- Register packet listeners.
  local function add(typeStr, cb)
    local id = net.on(typeStr, cb)
    _listeners[#_listeners + 1] = { type = typeStr, id = id }
  end
  add(protocol.TYPE.CLUSTER_REGISTER_ACK, onRegisterAck)
  add(protocol.TYPE.CLUSTER_ASSIGN,       onAssign)
  add(protocol.TYPE.CLUSTER_CANCEL,       onCancel)
  add(protocol.TYPE.CLUSTER_DRAIN,        onDrain)
  add(protocol.TYPE.CLUSTER_ASSIGN_ACK,   onResultAck)

  -- Start timers. Registration retry runs more aggressively than the
  -- heartbeat — once we're up, the heartbeat takes over.
  _timers.register = event.interval(_cfg.register_retry_seconds,
    registerTick, "cluster-mgr.register")
  -- Heartbeat ticks at min_heartbeat_seconds initially; we re-use the
  -- same timer slot but the actual send is gated on registered=true.
  _timers.heartbeat = event.interval(_cfg.min_heartbeat_seconds,
    heartbeatTick, "cluster-mgr.heartbeat")
  _timers.results = event.interval(5, mgr._resendResults, "cluster-mgr.results")
  _timers.waiting = event.interval(1, serveWaiting, "cluster-mgr.waiting")

  -- CLUSTER v2 — bring up the OpenOS worker bridge if configured. Failures
  -- here are non-fatal: the Manager falls back to inline execution and logs
  -- why, rather than refusing to start. setDomainId default-denies without a
  -- valid shared secret (#SEC CR-3), so a misconfigured bridge stays off.
  if _cfg.worker_bridge_enabled then
    local okW, cworker = pcall(require, "cluster.worker")
    if not okW or not cworker then
      log.warn(LOG_TAG, "worker_bridge_enabled but cluster.worker module unavailable; running inline")
    else
      if cworker.init then pcall(cworker.init, { log = log, event = event }) end
      local sOk, sErr = cworker.setSecret(_cfg.worker_bridge_secret)
      if not sOk then
        log.error(LOG_TAG, "worker bridge disabled: " .. tostring(sErr))
      else
        local dOk, dErr = cworker.setDomainId(_cfg.worker_bridge_domain or 0)
        if not dOk then
          log.error(LOG_TAG, "worker bridge bind failed: " .. tostring(dErr))
        else
          pcall(cworker.setBootstrap, _cfg.worker_bridge_bootstrap)
          _bridge = { mod = cworker }
          log.info(LOG_TAG, string.format(
            "worker bridge up (domain %d, mode '%s', %ds bootstrap)",
            _cfg.worker_bridge_domain or 0, _cfg.worker_bridge_mode,
            _cfg.worker_bridge_bootstrap or 0))
        end
      end
    end
  end

  -- Say once, at start, what the task policy actually costs here. A
  -- Manager running unbounded task code is a deliberate choice; it should
  -- not be an unnoticed one. (Same shape as rshd's no-step-budget warning.)
  do
    local pol = _cfg.task_execution
    if pol ~= "inline" and pol ~= "bridge" and pol ~= "refuse" then
      log.warn(LOG_TAG, "task_execution=" .. tostring(pol)
        .. " is not a known policy; treating it as 'inline'")
      _cfg.task_execution = "inline"; pol = "inline"
    end
    if pol == "inline" then
      if not instrument then
        log.warn(LOG_TAG, "task_execution=inline, and this TOS is too old to end a "
          .. "task that never pauses: one holds every seat until OpenComputers "
          .. "stops it, or the whole computer. Update TOS, or set "
          .. "task_execution='bridge' (run tasks on an OpenOS worker) or "
          .. "'refuse' (run none) in /etc/cluster-manager.cfg to bound it.")
      end
    elseif pol == "bridge" and not _bridge then
      log.warn(LOG_TAG, "task_execution=bridge but no worker bridge is up: "
        .. "every assignment carrying tasks will be refused until one is.")
    elseif pol == "refuse" then
      log.info(LOG_TAG, "task_execution=refuse: assignments carrying task code "
        .. "are rejected; this Manager contributes presence and storage only.")
    end
  end

  -- Try first register immediately (don't wait for the timer).
  sendRegister()

  _running = true
  log.info(LOG_TAG, "started (master=" .. _cfg.master_address:sub(1, 8) .. "...)")
  return true
end

function mgr.stop()
  if not _running then return true end
  for _, l in pairs(_listeners) do
    pcall(net.off, l.type, l.id)
  end
  _listeners = {}
  for _, tid in pairs(_timers) do pcall(event.cancelTimer, tid) end
  _timers = {}
  -- CLUSTER v2 — tear the worker bridge down (closes its port + timers).
  if _bridge and _bridge.mod and _bridge.mod.stop then
    pcall(_bridge.mod.stop)
  end
  _bridge = nil
  _running = false
  _state.registered = false
  log.info(LOG_TAG, "stopped")
  return true
end

--- Snapshot of the OpenOS worker bridge (empty list when the bridge is off).
function mgr.workers()
  if not _bridge or not _bridge.mod or not _bridge.mod.list then return {} end
  return _bridge.mod.list()
end

function mgr.status()
  if not _running then return { running = false } end
  local bridge_workers = 0
  if _bridge and _bridge.mod and _bridge.mod.list then
    bridge_workers = #_bridge.mod.list()
  end
  return {
    running             = true,
    registered          = _state.registered,
    domain_id           = _state.domain_id,
    master_addr         = _state.master_addr,
    state               = _state.state,
    bridge_enabled      = _bridge ~= nil,
    bridge_workers      = bridge_workers,
    -- Can a cancel end a task that never pauses? (startTask)
    cancel_midtask      = instrument ~= nil,
    -- Where the Master's task code may run here (see DEFAULT_CFG).
    task_execution      = _cfg.task_execution,
    workers_active      = _cfg.worker_count,
    workers_busy        = _state.workers_busy,
    queue_depth         = #_waiting,
    errors_last_min     = _state.errors_last_min,
    uptime              = computer.uptime() - _state.started_at,
    inflight_assignments = (function()
      local n = 0; for _ in pairs(_inflight) do n = n + 1 end; return n
    end)(),
  }
end

-- Every call the CLI may make, and the tier it needs. The CLI is a sandboxed
-- program any user can start, so this is the gate.
local ADMIN, ROOT = 2, 3
local TIER_NAME = { [0] = "GUEST", [1] = "USER", [2] = "ADMIN", [3] = "ROOT" }
local ACCESS = { status = ADMIN, workers = ADMIN, drain = ROOT, undrain = ROOT, pair = ROOT }

--- The "cluster-manager" ipc endpoint's handler. Answers true then what the
--- call returned, or false and why it was not made.
function mgr.endpoint(caller, fn, ...)
  local need = ACCESS[fn]
  if not need then return false, "unknown call: " .. tostring(fn) end
  local have = caller.tier or 0
  if have < need then
    return false, string.format("permission denied (need %s, have %s)",
      TIER_NAME[need], TIER_NAME[have] or tostring(have))
  end
  return true, mgr[fn](...)
end

-- Registered as the library loads, not at start(): `pair` works with the
-- daemon stopped, and `status` says so. A TOS older than kernel/ipc.lua
-- just has no CLI.
do
  local okI, ipc = pcall(require, "kernel.ipc")
  if okI and type(ipc) == "table" then
    ipc.register("cluster-manager", mgr.endpoint, "cluster-manager")
  end
end

function mgr.drain()  _state.state = "draining"; return true end
function mgr.undrain() _state.state = "active";   return true end

-- ============================================================
-- CLUSTER-6 — Pairing (Manager side)
-- ============================================================
-- Operator-facing helper. Called by the cluster-manager CLI's `pair`
-- subcommand. Takes the Master's address and the pairing code shown on
-- the Master's screen by `cluster pair start`. Derives the same secret
-- the Master derived, applies it to the LOCAL trust DB at TRUSTED
-- level, and sends CLUSTER_PAIR_INIT carrying a MAC the Master can
-- verify. On a successful CLUSTER_PAIR_CONFIRM reply the Manager is
-- ready for normal CLUSTER_REGISTER traffic.
function mgr.pair(masterAddr, code, opts)
  opts = opts or {}
  if type(masterAddr) ~= "string" or #masterAddr < 16 then
    return false, "invalid master address"
  end
  if type(code) ~= "string" or #code < 12 then
    return false, "pairing code looks too short"
  end
  -- Lazy-load the crypto module — pair is called from the CLI before
  -- mgr.start() has wired up state, so we don't want to require it at
  -- module load time.
  local crypto = require("kernel.crypto")
  local trustMod = require("kernel.net.trust")

  -- Same derivation as the Master side. Domain-separated so a vault
  -- passphrase reuse can't double as a cluster trust secret.
  local secret = crypto.hashPassword(code, "tos-cluster-pair-v1")

  -- Apply locally FIRST so even if the round-trip fails, the operator
  -- can re-run `cluster pair` later and resume from the Manager side
  -- via `net trust gen` (the Manager already has the right secret).
  local TIER_ROOT = 3
  local ok1 = pcall(trustMod.setLevel, "root", masterAddr, trustMod.LEVEL.TRUSTED, TIER_ROOT)
  local ok2 = pcall(trustMod.setSecret, "root", masterAddr, secret, TIER_ROOT)
  if not (ok1 and ok2) then
    return false, "could not update local trust DB (admin tier required?)"
  end

  --! BOTH MACs COVER THE MANAGER'S OWN ADDRESS. The Master verifies the
  --! init with macForCode(secret, from, ts) where `from` is what it saw
  --! on the wire -- this machine's modem address -- and signs its
  --! confirm the same way. This side used to MAC over the MASTER's
  --! address in both places, so every pairing died at "pair_init MAC
  --! mismatch" on the Master, and had the Master ever answered, the
  --! confirm would have failed here too. The comment beside the old
  --! check even said "the address it covers is OUR address" and then
  --! used the other one. net.getAddress() is the clean way to get our
  --! modem address that the old fallback comment said did not exist.
  --! (test_cluster_pairing.lua drives the real Master pair module
  --! against this function.)
  local selfAddr = net.getAddress and net.getAddress() or nil
  if type(selfAddr) ~= "string" or #selfAddr < 16 then
    return false, "cannot determine this machine's modem address (no modem?)"
  end
  local ts = computer.uptime()
  local mac = crypto.hmac(secret, tostring(selfAddr) .. "|" .. tostring(ts))
  local init = protocol.makePacket(protocol.TYPE.CLUSTER_PAIR_INIT, {
    mac = mac,
    ts  = ts,
  }, { to = masterAddr })

  local got_confirm = false
  local confirm_err = nil
  local listenerId = net.on(protocol.TYPE.CLUSTER_PAIR_CONFIRM, function(packet, from)
    if from ~= masterAddr then return end
    local p = packet.payload or {}
    if type(p.mac) ~= "string" or type(p.ts) ~= "number" then
      confirm_err = "malformed confirm"; return
    end
    local expected = crypto.hmac(secret, tostring(selfAddr) .. "|" .. tostring(p.ts))
    if crypto.ctEquals(expected, p.mac) then
      got_confirm = true
    else
      confirm_err = "MAC mismatch"
    end
  end)

  local ok_send, send_err = pcall(net.send, masterAddr, init)
  if not ok_send then
    net.off(protocol.TYPE.CLUSTER_PAIR_CONFIRM, listenerId)
    return false, "send failed: " .. tostring(send_err)
  end

  -- Wait up to 10 seconds for the confirm.
  local deadline = computer.uptime() + 10
  while not got_confirm and computer.uptime() < deadline do
    event.pull(0.25)
  end
  net.off(protocol.TYPE.CLUSTER_PAIR_CONFIRM, listenerId)

  if got_confirm then
    -- Stash the master_address into the running cfg if we're already
    -- started, so the next REGISTER goes to the right place.
    if _state then _state.master_addr = masterAddr end
    return true, "paired"
  end
  -- Even on timeout the LOCAL trust DB is set correctly — the operator
  -- can verify with `net trust list` and proceed manually if the
  -- confirm got lost in a transient network hiccup.
  return false, "no confirm received within 10s (local trust DB still updated; check net link). " ..
    (confirm_err or "")
end

return mgr
