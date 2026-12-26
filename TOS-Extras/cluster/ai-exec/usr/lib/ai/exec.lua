-- SPDX-License-Identifier: GPL-3.0-or-later
-- Copyright (C) 2026 Discover! Interactive
-- ╔══════════════════════════════════════════════════════════════╗
-- ║  ai-exec — the agent's gate on the Master                    ║
-- ║  TOS service; started by /etc/rc.d/ai-exec.lua               ║
-- ╚══════════════════════════════════════════════════════════════╝
-- ai-operator-spec-draft.md, built. A language model on the uplink box
-- proposes at most one verb per turn; this module decides whether it runs.
-- The model never executes anything, and nothing it says is code: what
-- reaches here is a verb name from VERBS and scalars that pass a validator.
--
-- A turn is driven by the operator. `ai say <text>` calls this module's ipc
-- endpoint, which sends the uplink the text and a digest of the cluster,
-- waits IN THE OPERATOR'S PROCESS for the answer, and acts on the proposal
-- there. So nothing is acted on unless the person who asked is still
-- waiting: an answer that arrives after they have gone is reported on
-- their next turn and never executed (spec §12: no acting into an empty
-- room). It also keeps every wait out of the network handlers, which run
-- in kernel context.
--
-- What the model sees is built here (§3.2, §10): domain and job ids, never
-- hostnames; numbers and short lowercase codes only, never a free-text
-- string from the cluster. What it can do is VERBS, and nothing else.
--
-- A service beside this one may ask for a person it knows better than the
-- TOS account does (the Foreman, which people sign on to): it calls
-- exec.endpoint itself, with `person`, `may` and `via` in the caller
-- (callerFor says what they are). Nobody can through ipc, where the kernel
-- writes the caller.
--
-- With `guard` set there is a second peer: a reactor-guard (rbmk-control),
-- which may be asked for a rod level and for AZ-5. ai/guard.lua talks to
-- it. Each peer is heard only at its own address and only as the answer to
-- something it was asked.

local exec = {}

exec.VERSION = "1.2.0"

local link = require("ai.guard")

local GUEST, USER, ADMIN, ROOT = 0, 1, 2, 3
local TIER_NAME = { [0] = "GUEST", [1] = "USER", [2] = "ADMIN", [3] = "ROOT" }

local LOG_TAG = "ai-exec"
local CFG_PATH = "/etc/ai-exec.cfg"

local DEFAULTS = {
  uplink         = nil,     -- the uplink box's FULL modem address
  guard          = nil,     -- a reactor-guard's FULL modem address; nobody else is heard
  guard_timeout  = 8,       -- seconds to wait for the guard's answer to a verb
  guard_silence  = 30,      -- seconds without an answer before somebody is told
  enabled        = true,    -- the operator's switch: off = no turns, no intents
  turn_timeout   = 120,     -- seconds to wait for the uplink's answer
  ping_timeout   = 8,
  max_utterance  = 400,     -- characters of what the operator types
  max_reply      = 1200,    -- characters of the model's reply that are kept
  max_rationale  = 200,
  rate_window    = 60,      -- §4.5: at most rate_max mutating intents per window
  rate_max       = 6,
  retry_window   = 600,     -- §4.5: at most retry_max retries of one job per window
  retry_max      = 2,
  confirm_ttl    = 60,      -- §4.6: seconds a confirm token lives
  digest_jobs    = 10,
  digest_events  = 10,
  say_tier       = ADMIN,   -- who may talk to the agent
  confirm_tier   = ADMIN,   -- who may approve a gated verb (§13 Q1: first ADMIN+ wins)
  templates_dir  = "/usr/share/ai-templates",
}

-- ============================================================
-- Dependencies (injectable: the tests hand in the real cluster
-- modules and a modelled radio)
-- ============================================================

local api, net, protocol, computer, log, fs, serialize, crypto, cstate, ipc

local function firstRequire(...)
  for i = 1, select("#", ...) do
    local ok, mod = pcall(require, (select(i, ...)))
    if ok and mod then return mod end
  end
end

-- ============================================================
-- Runtime state
-- ============================================================

local _cfg = {}
local _running = false
local _handlerId = nil
local _turnSeq = 0
local _outstanding = nil  -- { turn_id, nonce, sent_at, by, answer }
local _late = nil         -- an answer whose asker had gone: { turn_id, intent }
local _pending = nil      -- a gated intent awaiting a person (§4.6)
local _mutations = {}     -- uptimes of accepted mutating intents
local _retries = {}       -- [job_id] = { uptimes }
local _results = {}       -- outcomes the model has not been told yet
local _transcript, _tseq = {}, 0
local TRANSCRIPT_MAX = 80
local _epoch = nil
local _apiUp = nil
local _secret = nil

-- The addresses, which have no default for loadConfig to compare with.
local ADDRESS_KEYS = { "uplink", "guard" }

-- ============================================================
-- Cleaning what crosses (spec §10)
-- ============================================================

--- One line of text: control characters out, whitespace collapsed, capped.
local function line(s, max)
  s = tostring(s or ""):gsub("%c", " "):gsub("%s+", " "):gsub("^ ", ""):gsub(" $", "")
  if max and #s > max then s = s:sub(1, max) .. "..." end
  return s
end

--- Text that may keep its line breaks (a reply): other control characters
--- out, capped.
local function text(s, max)
  s = tostring(s or ""):gsub("\r\n?", "\n"):gsub("[%z\1-\9\11-\31\127]", " ")
  if max and #s > max then s = s:sub(1, max) .. "..." end
  return s
end

--- A short lowercase code, or nil. The only strings the model ever sees
--- from the cluster are these: states, statuses, kinds.
local function code(s)
  if type(s) ~= "string" or #s > 32 or not s:match("^[a-z][a-z0-9_]*$") then return nil end
  return s
end

local function num(v)
  v = tonumber(v)
  if not v or v ~= v or v == math.huge or v == -math.huge then return nil end
  return math.floor(v * 100 + 0.5) / 100
end

-- ============================================================
-- The verb whitelist (spec §4)
-- ============================================================
-- An arg spec is { type = "int"|"number"|"name"|"params", required = bool,
-- min, max }. `args` is a set: a key the verb does not declare is refused,
-- not ignored. run(args, by) returns data, or nil and why; a third value is
-- text for the operator, which the model never sees. `tell`: the data goes
-- to the model as well. `guard`: only with a reactor-guard configured.

local VERBS = {}

--- Every verb the model may name, by kind. The proxy's prompt carries its
--- own copy; this is the one that is enforced (spec §5.2).
exec.VERBS = VERBS

local function domainArg() return { domain_id = { type = "int", required = true, min = 1, max = 1e6 } } end
local function jobArg(req) return { job_id = { type = "int", required = req, min = 1, max = 1e9 } } end

-- A summary of one Manager, for the model: ids and numbers only.
local function managerRow(m, now)
  local snap = type(m.last_snapshot) == "table" and m.last_snapshot or {}
  return {
    domain_id     = num(m.domain_id),
    state         = code(m.state),
    workers       = num(m.worker_count),
    busy          = num(snap.workers_busy),
    queue_depth   = num(snap.queue_depth),
    errors_last_min = num(snap.errors_last_min),
    heartbeat_age = m.last_heartbeat and num(now - m.last_heartbeat) or nil,
  }
end

local function jobRow(j, now)
  local done, total = string.match(tostring(j.assignments or ""), "^(%d+)/(%d+)$")
  return {
    job_id      = num(j.job_id),
    state       = code(j.state),
    done        = num(done),
    assignments = num(total),
    age         = j.submitted_at and num(now - j.submitted_at) or nil,
  }
end

-- Event details: numbers, and codes under a short list of keys. Hostnames,
-- submitters and anything else a person on the server could have chosen
-- never pass (§10: a machine named with an instruction in it).
local EVENT_CODES = { state = true, status = true, to = true, from = true,
  external_type = true, outcome = true, verb = true }
local function eventRow(ev, now)
  local out = { kind = code(ev.kind), age = num(now - (ev.time or now)) }
  if type(ev.detail) == "table" then
    for k, v in pairs(ev.detail) do
      if type(k) == "string" and k:match("^[a-z_]+$") and #k <= 24 then
        if type(v) == "number" then out[k] = num(v)
        elseif EVENT_CODES[k] then out[k] = code(v) end
      end
    end
  end
  return out
end

local LIST_MAX = 15       -- rows of a listing the model gets

--- A listing as the model gets it: all of it when it is short, or else its
--- newest rows and how many there are. A turn is one packet, and the digest
--- has to fit in it too.
local function listing(rows)
  local n = #rows
  if n <= LIST_MAX then return rows end
  return { total = n, newest = table.move(rows, n - LIST_MAX + 1, n, 1, {}) }
end

VERBS.none = { kind = "none", args = {},
  doc = "do nothing; the right answer when the cluster is healthy" }

VERBS.status = { kind = "read", args = {}, doc = "cluster summary",
  run = function()
    local s = api.status()
    return { managers = s.managers, jobs = s.jobs,
             storage = s.storage and { kind = code(s.storage.kind),
               members = s.storage.members and #s.storage.members or nil } or nil }
  end }

VERBS.managers = { kind = "read", args = { domain_id = { type = "int", min = 1, max = 1e6 } },
  doc = "list Managers, or one by domain_id",
  run = function(a)
    local now = computer.uptime()
    if a.domain_id then
      local m, err = api.getManager(a.domain_id)
      if not m then return nil, err or "no_such_domain" end
      return managerRow(m, now)
    end
    local out = {}
    for _, m in ipairs(api.listManagers() or {}) do out[#out + 1] = managerRow(m, now) end
    return listing(out)
  end }

VERBS.jobs = { kind = "read", args = jobArg(false), doc = "list jobs, or one by job_id",
  run = function(a)
    local now = computer.uptime()
    if a.job_id then
      local j, err = api.getJob(a.job_id)
      if not j then return nil, err end
      local byState = {}
      for _, asn in ipairs(j.assignments_list or {}) do
        local st = code(asn.state) or "other"
        byState[st] = (byState[st] or 0) + 1
      end
      return { job_id = num(j.job_id), state = code(j.state),
               retry_policy = code(j.retry_policy), assignments = byState,
               age = j.submitted_at and num(now - j.submitted_at) or nil }
    end
    local out = {}
    for _, j in ipairs(api.listJobs() or {}) do out[#out + 1] = jobRow(j, now) end
    return listing(out)
  end }

VERBS.storage = { kind = "read", args = {}, doc = "the Public storage tier",
  run = function()
    local s = api.storageStatus()
    if not s then return { configured = false } end
    local free = {}
    for i, m in ipairs(s.members or {}) do free[i] = num(m.free_bytes) end
    return { configured = true, kind = code(s.kind), members = s.members and #s.members or 1,
             free_bytes = free, used_bytes = num(s.used_bytes), capacity_bytes = num(s.capacity_bytes) }
  end }

VERBS.log = { kind = "read", args = { n = { type = "int", min = 1, max = 20 } },
  doc = "recent cluster events (ids and codes only)",
  run = function(a)
    local now, out = computer.uptime(), {}
    for _, ev in ipairs(api.recentEvents(a.n or 10) or {}) do out[#out + 1] = eventRow(ev, now) end
    return out
  end }

VERBS.config_show = { kind = "read", args = {}, doc = "the Master's numeric settings",
  run = function()
    local c, out = api.getConfig() or {}, {}
    for k, v in pairs(c) do
      if type(k) == "string" and type(v) == "number" then out[k] = num(v) end
    end
    return out
  end }

VERBS.drain   = { kind = "mutate", args = domainArg(), doc = "stop new work going to a Manager (undrain reverses it)",
  run = function(a) return api.drainManager(a.domain_id) end }
VERBS.undrain = { kind = "mutate", args = domainArg(), doc = "let a drained Manager take work again",
  run = function(a) return api.undrainManager(a.domain_id) end }
VERBS.cancel  = { kind = "mutate", args = jobArg(true), doc = "cancel a job that is still running",
  run = function(a) return api.cancelJob(a.job_id) end }
VERBS.retry   = { kind = "mutate", args = jobArg(true), perJob = true,
  doc = "run a failed job again (at most 2 per job per 10 minutes)",
  run = function(a) return api.retryJob(a.job_id) end }

VERBS.guard_status = { kind = "read", args = {}, guard = true, doc = "the reactor, and what its guard allows",
  run = function() return link.status() end }
VERBS.setpoint = { kind = "mutate", args = { level = { type = "number", required = true, min = 0, max = 1 } },
  guard = true, tell = true,
  doc = "ask for a rod level: 0 is rods fully in, 1 fully out; the guard at the reactor limits it",
  -- Rods going in wait for nobody (spec §13, Q4).
  urgent = function(a) return link.lowers(a.level) end,
  run = function(a, by) return link.setpoint(a.level, by) end }
VERBS.scram = { kind = "gated", args = {}, guard = true,
  doc = "shut the reactor down with AZ-5 (a person must confirm)",
  run = function(_, by) return link.scram(by) end }

VERBS.forget = { kind = "gated", args = domainArg(),
  doc = "remove an offline Manager's registration (a person must confirm)",
  run = function(a) return api.forgetManager(a.domain_id) end }
VERBS.submit = { kind = "gated",
  args = { template = { type = "name", required = true }, params = { type = "params" } },
  doc = "submit a job from an operator-written template (a person must confirm)",
  run = function(a) return exec._submitTemplate(a.template, a.params or {}) end }

--- Names refused by name, so a refusal can say "denied" rather than
--- "unknown" (§4.4). Refused either way: absence from VERBS is the control.
local DENIED = { lua = true, component = true, run = true, service = true, pkg = true,
  internet = true, rs = true, redstone = true, robot = true, pair = true,
  config_set = true, shell = true, exec = true, eval = true }

-- ============================================================
-- Argument validation
-- ============================================================

local function checkInt(v, spec, name)
  if type(v) ~= "number" or v ~= math.floor(v) then
    return nil, "invalid_" .. name .. ": not a whole number"
  end
  if (spec.min and v < spec.min) or (spec.max and v > spec.max) then
    return nil, "invalid_" .. name .. ": out of range"
  end
  return v
end

--! NaN passes every comparison and infinity most, and a level is not
--! rounded into range here: what was not a level is refused.
local function checkNumber(v, spec, name)
  if type(v) ~= "number" or v ~= v or v == math.huge or v == -math.huge then
    return nil, "invalid_" .. name .. ": not a number"
  end
  if (spec.min and v < spec.min) or (spec.max and v > spec.max) then
    return nil, "invalid_" .. name .. ": out of range"
  end
  return v
end

local function checkArgs(verb, args)
  local specs = VERBS[verb].args or {}
  if args == nil then args = {} end
  if type(args) ~= "table" then return nil, "invalid_args: not a table" end
  local out = {}
  for k, v in pairs(args) do
    if type(k) ~= "string" or not specs[k] then
      return nil, "invalid_args: " .. verb .. " takes no '" .. line(tostring(k), 24) .. "'"
    end
  end
  for name, spec in pairs(specs) do
    local v = args[name]
    if v == nil then
      if spec.required then return nil, "missing_argument: " .. name end
    elseif spec.type == "int" then
      local okv, err = checkInt(v, spec, name)
      if not okv then return nil, err end
      out[name] = okv
    elseif spec.type == "number" then
      local okv, err = checkNumber(v, spec, name)
      if not okv then return nil, err end
      out[name] = okv
    elseif spec.type == "name" then
      if type(v) ~= "string" or not v:match("^[%w][%w_%-]*$") or #v > 32 then
        return nil, "invalid_" .. name .. ": not a template name"
      end
      out[name] = v
    elseif spec.type == "params" then
      if type(v) ~= "table" then return nil, "invalid_params: not a table" end
      local p, n = {}, 0
      for pk, pv in pairs(v) do
        n = n + 1
        if n > 16 then return nil, "invalid_params: too many" end
        if type(pk) ~= "string" or not pk:match("^[%a_][%w_]*$") then
          return nil, "invalid_params: bad name"
        end
        local t = type(pv)
        if t ~= "number" and t ~= "boolean" and not (t == "string" and #pv <= 64) then
          return nil, "invalid_params: " .. pk .. " is not a scalar"
        end
        p[pk] = pv
      end
      out[name] = p
    end
  end
  return out
end

-- ============================================================
-- Job templates (spec §5.3)
-- ============================================================
-- A template is an operator's file in templates_dir:
--   return { description = "...",
--            params = { n = { type = "int", min = 1, max = 100 }, ... },
--            build = function(p) return <job spec> end }
-- The model picks a template and fills its params; the body is the
-- operator's. Params are checked against the declaration HERE, never on
-- the proxy. The file runs with a small environment, so a mistake in one
-- cannot reach the rest of the Master.

local TEMPLATE_ENV_NAMES = { "string", "math", "table", "tostring", "tonumber",
  "pairs", "ipairs", "select", "type", "error", "assert" }

local function loadTemplate(name)
  local path = (_cfg.templates_dir or DEFAULTS.templates_dir) .. "/" .. name .. ".lua"
  if not (fs and fs.exists and fs.exists(path)) then return nil, "no_such_template: " .. name end
  local src = fs.readFile(path)
  if type(src) ~= "string" then return nil, "read_failed: " .. name end
  local env = {}
  for _, k in ipairs(TEMPLATE_ENV_NAMES) do env[k] = _G[k] end
  local chunk, err = load(src, "=" .. path, "t", env)
  if not chunk then return nil, "template_broken: " .. line(err, 120) end
  local okT, t = pcall(chunk)
  if not okT or type(t) ~= "table" or type(t.build) ~= "function" then
    return nil, "template_broken: " .. name .. " does not return { params, build }"
  end
  return t, path
end

local function checkParams(t, params)
  local decl = type(t.params) == "table" and t.params or {}
  local out = {}
  for k in pairs(params) do
    if not decl[k] then return nil, "invalid_params: the template takes no '" .. k .. "'" end
  end
  for k, d in pairs(decl) do
    local v = params[k]
    if v == nil then v = d.default end
    if v == nil then
      if d.required ~= false then return nil, "missing_argument: " .. k end
    elseif d.type == "int" then
      local okv, err = checkInt(v, d, k)
      if not okv then return nil, err end
      out[k] = okv
    elseif d.type == "bool" then
      if type(v) ~= "boolean" then return nil, "invalid_" .. k .. ": not true/false" end
      out[k] = v
    elseif d.type == "choice" then
      local hit = false
      for _, c in ipairs(d.choices or {}) do if v == c then hit = true end end
      if not hit then return nil, "invalid_" .. k .. ": not one of the choices" end
      out[k] = v
    else
      return nil, "template_broken: param " .. k .. " has no usable type"
    end
  end
  return out
end

--- Templates the operator installed: { name, description, params }.
function exec.templates()
  local dir = _cfg.templates_dir or DEFAULTS.templates_dir
  local out = {}
  if not (fs and fs.list and fs.exists and fs.exists(dir)) then return out end
  for _, f in ipairs(fs.list(dir) or {}) do
    local name = tostring(f):match("^([%w][%w_%-]*)%.lua$")
    if name then
      local t = loadTemplate(name)
      if t then
        local params = {}
        for k, d in pairs(type(t.params) == "table" and t.params or {}) do
          params[k] = { type = d.type, min = d.min, max = d.max, choices = d.choices }
        end
        out[#out + 1] = { name = name, description = line(t.description, 100), params = params }
      end
    end
  end
  table.sort(out, function(a, b) return a.name < b.name end)
  return out
end

function exec._submitTemplate(name, params)
  local t, err = loadTemplate(name)
  if not t then return nil, err end
  local p, perr = checkParams(t, params)
  if not p then return nil, perr end
  local okB, spec = pcall(t.build, p)
  if not okB or type(spec) ~= "table" then
    return nil, "template_broken: build failed: " .. line(tostring(spec), 120)
  end
  spec.submitted_by = "ai:" .. name
  return api.submit(spec)
end

-- ============================================================
-- Transcript and audit
-- ============================================================

local function say(who, msg, extra)
  _tseq = _tseq + 1
  local e = { seq = _tseq, at = computer.uptime(), who = who, text = msg }
  if extra then for k, v in pairs(extra) do e[k] = v end end
  _transcript[#_transcript + 1] = e
  while #_transcript > TRANSCRIPT_MAX do table.remove(_transcript, 1) end
  return e
end

--- §8: every intent, accepted, refused or gated, in the cluster's own event
--- ring (so `cluster log` shows it beside what people did) and in the
--- kernel log, with `actor = "ai"`. A `none` is the healthy answer and
--- would drown the ring, so it is only in the transcript.
local function audit(verb, args, outcome, err, rationale, approved_by, data)
  local detail = { actor = "ai", verb = code(verb) or "invalid", outcome = outcome }
  -- What was done, where that can be less than what was asked.
  if type(data) == "table" and type(data.applied) == "number" then detail.applied = data.applied end
  for k, v in pairs(type(args) == "table" and args or {}) do
    if type(v) == "number" then detail[k] = v end
  end
  if type(args) == "table" and type(args.template) == "string" then detail.template = args.template end
  if err then detail.err = line(err, 80) end
  if rationale and rationale ~= "" then detail.rationale = line(rationale, _cfg.max_rationale) end
  if approved_by then detail.approved_by = approved_by end
  if cstate and cstate.pushEvent then pcall(cstate.pushEvent, "ai_intent", detail) end
  local argtxt = {}
  for k, v in pairs(type(args) == "table" and args or {}) do
    if type(v) ~= "table" then argtxt[#argtxt + 1] = k .. "=" .. tostring(v) end
  end
  table.sort(argtxt)
  log.info(LOG_TAG, string.format("ai intent %s{%s}: %s%s%s", tostring(verb),
    table.concat(argtxt, ","), outcome, err and (" " .. line(err, 80)) or "",
    approved_by and (" (approved by " .. approved_by .. ")") or ""))
end

local function remember(turn_id, verb, outcome, err, data)
  _results[#_results + 1] = { turn_id = turn_id, verb = code(verb), outcome = outcome,
    err = err and line(err, 120) or nil, data = data }
  while #_results > 5 do table.remove(_results, 1) end
end

-- ============================================================
-- Rate limits (spec §4.5)
-- ============================================================

local function prune(list, window, now)
  local keep = {}
  for _, t in ipairs(list) do if now - t < window then keep[#keep + 1] = t end end
  return keep
end

local function pendingLive(now)
  if _pending and now >= _pending.expires then
    say("exec", "The proposal " .. _pending.summary .. " expired unconfirmed.")
    audit(_pending.verb, _pending.args, "expired", nil, nil, nil)
    remember(_pending.turn_id, _pending.verb, "expired")
    _pending = nil
  end
  return _pending
end

local function rateCheck(verb, args, now)
  if VERBS[verb].urgent and VERBS[verb].urgent(args) then return true end
  if pendingLive(now) then return false, "busy: a proposal is waiting for a person" end
  _mutations = prune(_mutations, _cfg.rate_window, now)
  if #_mutations >= _cfg.rate_max then
    return false, string.format("rate_limited: %d changes in %ds", #_mutations, _cfg.rate_window)
  end
  if VERBS[verb].perJob then
    local j = args.job_id
    _retries[j] = prune(_retries[j] or {}, _cfg.retry_window, now)
    if #_retries[j] >= _cfg.retry_max then
      return false, string.format("rate_limited: job %d retried %d times in %ds",
        j, #_retries[j], _cfg.retry_window)
    end
  end
  return true
end

local function recordMutation(verb, args, now)
  _mutations[#_mutations + 1] = now
  if VERBS[verb].perJob then
    _retries[args.job_id] = _retries[args.job_id] or {}
    table.insert(_retries[args.job_id], now)
  end
end

-- ============================================================
-- The confirm gate (spec §4.6)
-- ============================================================

local TOKEN_ALPHABET = "ABCDEFGHJKLMNPQRSTUVWXYZ23456789"

local function canonical(verb, args)
  local keys = {}
  for k in pairs(args or {}) do keys[#keys + 1] = k end
  table.sort(keys)
  local parts = { verb }
  for _, k in ipairs(keys) do
    local v = args[k]
    if type(v) == "table" then
      local pk = {}
      for kk in pairs(v) do pk[#pk + 1] = kk end
      table.sort(pk)
      local sub = {}
      for _, kk in ipairs(pk) do sub[#sub + 1] = kk .. "=" .. type(v[kk]) .. ":" .. tostring(v[kk]) end
      parts[#parts + 1] = k .. "={" .. table.concat(sub, ",") .. "}"
    else
      parts[#parts + 1] = k .. "=" .. type(v) .. ":" .. tostring(v)
    end
  end
  return table.concat(parts, "|")
end

local function bind(canon)
  if crypto and crypto.hmac then
    local ok, h = pcall(crypto.hmac, _secret, canon)
    if ok and h then return h end
  end
  return _secret .. "|" .. canon
end

local function newToken()
  local raw = (crypto and crypto.token and select(2, pcall(crypto.token))) or nil
  local out = {}
  for i = 1, 6 do
    local b = type(raw) == "string" and #raw >= i and raw:byte(i) or math.random(0, 255)
    local idx = (b % #TOKEN_ALPHABET) + 1
    out[i] = TOKEN_ALPHABET:sub(idx, idx)
  end
  return table.concat(out)
end

local function summarize(verb, args)
  if verb == "scram" then return "to shut the reactor down (AZ-5)" end
  if verb == "submit" then
    local p = {}
    for k, v in pairs(args.params or {}) do p[#p + 1] = k .. "=" .. tostring(v) end
    table.sort(p)
    return "submit template '" .. args.template .. "'" .. (#p > 0 and (" (" .. table.concat(p, ", ") .. ")") or "")
  end
  local a = {}
  for k, v in pairs(args) do a[#a + 1] = k .. " " .. tostring(v) end
  table.sort(a)
  return verb .. (#a > 0 and (" " .. table.concat(a, ", ")) or "")
end

-- ============================================================
-- Acting on a proposal
-- ============================================================

--- data | nil, err; and, third, text for the operator.
local function runVerb(verb, args, by)
  local okR, r1, r2, r3 = pcall(VERBS[verb].run, args, by)
  if not okR then return nil, "exec_failed: " .. line(tostring(r1), 120) end
  -- ok,err functions answer false,err; value,err functions nil,err.
  if r1 == nil or r1 == false then return nil, r2 or "failed", r3 end
  return r1 == true and {} or r1, nil, r3
end

--- What the model is told a change came to: a new id, or a verb's own
--- numbers and codes.
local function outcomeData(verb, data)
  if VERBS[verb].tell then return data end
  return type(data) == "number" and { id = data } or nil
end

--- Who a caller is, for the records: the TOS account, or the person a
--- service vouches for and the account they are on.
---   caller.person   their name
---   caller.may      fn(verb, kind) -> true, or false and why: what this
---                   person may have the agent do. Asked when it proposes and
---                   again when they say yes. It can only take away.
---   caller.via      the command they confirm with, in place of "ai"
local function nameOf(caller)
  local user = caller and caller.user or "?"
  local person = caller and caller.person and line(caller.person, 32)
  if not person or person == user then return user end
  return person .. " on " .. user
end

local function mayDo(caller, verb)
  if not (caller and caller.may) then return true end
  local okM, yes, why = pcall(caller.may, verb, VERBS[verb].kind)
  if okM and yes == true then return true end
  return false, "not_permitted: " .. line(okM and why or "nobody could say who may", 100)
end

--- Decide what happens to one proposal. Returns a table for the
--- transcript and the caller: { outcome, err, data, token, text, what }.
--- `by` is the operator who is watching, `caller` who they are to a service
--- that asks for them.
function exec.evaluate(intent, turn_id, by, caller)
  local now = computer.uptime()
  if type(intent) ~= "table" then
    return { outcome = "none" }
  end
  local verb = intent.verb
  local rationale = line(intent.rationale, _cfg.max_rationale)
  if type(verb) ~= "string" then
    audit("invalid", nil, "refused", "invalid_verb", rationale)
    remember(turn_id, "invalid", "refused", "invalid_verb")
    return { outcome = "refused", err = "invalid_verb" }
  end
  verb = verb:lower()
  local entry = VERBS[verb]
  if not entry then
    local err = DENIED[verb] and ("denied_verb: " .. verb) or ("unknown_verb: " .. line(verb, 24))
    audit(code(verb) or "invalid", nil, "refused", err, rationale)
    remember(turn_id, verb, "refused", err)
    return { outcome = "refused", err = err }
  end
  if entry.kind == "none" then
    remember(turn_id, "none", "none")
    return { outcome = "none" }
  end
  if not _cfg.enabled then
    audit(verb, nil, "refused", "ai_disabled", rationale)
    remember(turn_id, verb, "refused", "ai_disabled")
    return { outcome = "refused", err = "ai_disabled" }
  end
  local args, aerr = checkArgs(verb, intent.args)
  if args and entry.guard and not link.configured() then args, aerr = nil, "no_guard" end
  if not args then
    audit(verb, nil, "refused", aerr, rationale)
    remember(turn_id, verb, "refused", aerr)
    return { outcome = "refused", err = aerr }
  end

  local what = summarize(verb, args)
  local allowed, whyNot = mayDo(caller, verb)
  if not allowed then
    audit(verb, args, "refused", whyNot, rationale)
    remember(turn_id, verb, "refused", whyNot)
    return { outcome = "refused", err = whyNot, what = what }
  end

  if entry.kind == "read" then
    local data, err, words = runVerb(verb, args, by)
    if not data then
      audit(verb, args, "failed", err, rationale)
      remember(turn_id, verb, "failed", err)
      return { outcome = "failed", err = err, text = words, what = what }
    end
    audit(verb, args, "ok", nil, rationale)
    remember(turn_id, verb, "ok", nil, data)
    return { outcome = "ok", data = data, text = words, what = what }
  end

  if entry.kind == "mutate" then
    local okR, why = rateCheck(verb, args, now)
    if not okR then
      audit(verb, args, "refused", why, rationale)
      remember(turn_id, verb, "refused", why)
      return { outcome = "refused", err = why, what = what }
    end
    recordMutation(verb, args, now)
    local data, err, words = runVerb(verb, args, by)
    if not data then
      audit(verb, args, "failed", err, rationale)
      remember(turn_id, verb, "failed", err)
      return { outcome = "failed", err = err, text = words, what = what }
    end
    audit(verb, args, "ok", nil, rationale, nil, data)
    remember(turn_id, verb, "ok", nil, outcomeData(verb, data))
    return { outcome = "ok", data = data, text = words, what = what }
  end

  -- Gated: checked now, run only when a person says so.
  --! A shutdown was "busy" for as long as some other question went
  --! unanswered. It takes that one's place.
  local waiting = pendingLive(now)
  if verb == "scram" and waiting and waiting.verb ~= "scram" then
    say("exec", "The proposal " .. waiting.summary .. " was put aside: a shutdown is asked for.")
    audit(waiting.verb, waiting.args, "superseded", nil, nil, nil)
    remember(waiting.turn_id, waiting.verb, "superseded")
    _pending, waiting = nil, nil
  end
  if waiting then
    audit(verb, args, "refused", "busy", rationale)
    remember(turn_id, verb, "refused", "busy: a proposal is waiting for a person")
    return { outcome = "refused", err = "busy: a proposal is waiting for a person", what = what }
  end
  if verb == "submit" then
    local t, terr = loadTemplate(args.template)
    local okP, perr = t and checkParams(t, args.params or {})
    if not t or not okP then
      local err = terr or perr
      audit(verb, args, "refused", err, rationale)
      remember(turn_id, verb, "refused", err)
      return { outcome = "refused", err = err, what = what }
    end
  end
  local canon = canonical(verb, args)
  _pending = { token = newToken(), verb = verb, args = args, canon = canon,
    bind = bind(canon), expires = now + _cfg.confirm_ttl, rationale = rationale,
    turn_id = turn_id, summary = what, person = caller and caller.person, via = caller and caller.via }
  audit(verb, args, "needs_confirm", nil, rationale)
  remember(turn_id, verb, "needs_confirm")
  return { outcome = "needs_confirm", token = _pending.token, summary = what, what = what,
           expires_in = _cfg.confirm_ttl }
end

--- A person's answer to the waiting proposal. Runs it (approve) or drops
--- it (deny), once, and only if the token is the live one and the proposal
--- is still exactly what was bound. One made to a person a service vouches
--- for is theirs to allow, or their role would be worth nothing: `ai
--- confirm` on any other account would do. A shutdown waits for nobody.
function exec.confirm(caller, token, approve)
  local now = computer.uptime()
  local p = pendingLive(now)
  if not p then return false, "no_pending: nothing is waiting for confirmation" end
  if type(token) ~= "string" or token:upper() ~= p.token then
    return false, "bad_token: that is not the waiting proposal's token"
  end
  if approve and p.person and p.verb ~= "scram" and p.person ~= (caller and caller.person) then
    return false, "not_yours: it was proposed to " .. line(p.person, 32) .. ", who can allow it with: "
      .. tostring(p.via or "ai") .. " confirm " .. p.token
  end
  if approve then
    local allowed, whyNot = mayDo(caller, p.verb)
    if not allowed then return false, whyNot end
  end
  _pending = nil
  local who = nameOf(caller)
  if not approve then
    say("exec", who .. " declined " .. p.summary .. ".")
    audit(p.verb, p.args, "declined", nil, nil, who)
    remember(p.turn_id, p.verb, "declined")
    return true, { outcome = "declined", verb = p.verb, what = p.summary }
  end
  -- The binding is checked again at execution (§4.6 step 4).
  if bind(canonical(p.verb, p.args)) ~= p.bind then
    audit(p.verb, p.args, "refused", "binding_mismatch", nil, who)
    return false, "binding_mismatch: the proposal changed after it was shown"
  end
  local data, err, words = runVerb(p.verb, p.args, who)
  if not data then
    say("exec", p.summary .. " (approved by " .. who .. ") failed: " .. tostring(err)
      .. (words and (". " .. words) or ""))
    audit(p.verb, p.args, "failed", err, nil, who)
    remember(p.turn_id, p.verb, "failed", err)
    return true, { outcome = "failed", err = err, text = words, verb = p.verb, what = p.summary }
  end
  say("exec", p.summary .. " done (approved by " .. who .. ")." .. (words and (" " .. words) or ""))
  audit(p.verb, p.args, "ok", nil, nil, who)
  remember(p.turn_id, p.verb, "ok", nil, type(data) == "number" and { id = data } or nil)
  return true, { outcome = "ok", data = type(data) == "number" and data or nil, text = words,
    verb = p.verb, what = p.summary }
end

-- ============================================================
-- The digest the model sees (spec §3.2, §10)
-- ============================================================

local function apiUp()
  local okS, s = pcall(api.status)
  local up = okS and type(s) == "table"
  -- §13 Q2: the agent's memory is of a cluster that existed; a clusterd
  -- restart starts a new epoch, and the uplink drops its history.
  if up and _apiUp == false then _epoch = (_epoch or 0) + 1 end
  _apiUp = up
  return up and s or nil
end

function exec.digest()
  local s = apiUp()
  local now = computer.uptime()
  local d = { digest_at = math.floor(now), epoch = _epoch, enabled = _cfg.enabled and true or false,
              guard = link.digest() }
  if not s then
    d.cluster = "down"
    return d
  end
  d.managers, d.jobs, d.events = {}, {}, {}
  local managers = api.listManagers() or {}
  for i = 1, math.min(#managers, LIST_MAX) do d.managers[i] = managerRow(managers[i], now) end
  if #managers > LIST_MAX then d.managers_total = #managers end
  -- Jobs still in flight first, then the most recent of the rest.
  local live, done = {}, {}
  for _, j in ipairs(api.listJobs() or {}) do
    local row = jobRow(j, now)
    if j.state == "pending" or j.state == "running" then live[#live + 1] = row else done[#done + 1] = row end
  end
  for i = 1, math.min(#live, _cfg.digest_jobs) do d.jobs[#d.jobs + 1] = live[i] end
  for i = #done, 1, -1 do
    if #d.jobs >= _cfg.digest_jobs then break end
    d.jobs[#d.jobs + 1] = done[i]
  end
  if s.storage then
    d.storage = { kind = code(s.storage.kind), members = s.storage.members and #s.storage.members or 1 }
  end
  for _, ev in ipairs(api.recentEvents(_cfg.digest_events) or {}) do d.events[#d.events + 1] = eventRow(ev, now) end
  if pendingLive(now) then d.pending = { verb = _pending.verb, expires_in = num(_pending.expires - now) } end
  return d
end

-- ============================================================
-- The wire (AI_REQ to the uplink, AI_RES back; the guard's half of it is
-- in ai/guard.lua)
-- ============================================================

local function short(a) return tostring(a):sub(1, 8) end

local function sendUplink(payload)
  if not (_cfg.uplink and protocol and protocol.TYPE and protocol.TYPE.AI_REQ) then
    return false, "no_uplink"
  end
  local okS, sent, why = pcall(net.send, _cfg.uplink,
    protocol.makePacket(protocol.TYPE.AI_REQ, payload, { to = _cfg.uplink }))
  if not okS then return false, "send_failed: " .. tostring(sent) end
  if sent == false then return false, "send_failed: " .. tostring(why) end
  return true
end

--- Send a turn, leaving out what does not fit its one packet, the least
--- needed first. Returns ok, err, and what was left out.
--! An answer that did not fit used to be put back for the next turn, which
--! then did not fit either: one `jobs` listing of 40 jobs stopped every turn
--! until the service was restarted. (test_ai_exec_long_answers.lua)
local function sendTurn(payload)
  local d, left = payload.digest, {}
  local smaller = {
    function() if d.events and d.events[1] then d.events = {} return "events" end end,
    function() if d.managers and d.managers[6] then d.managers_total = d.managers_total or #d.managers
      d.managers = table.move(d.managers, 1, 5, 1, {}) return "managers" end end,
    function()
      local any
      for _, r in ipairs(payload.results) do
        if r.data ~= nil then
          r.data, r.err, any = nil, "too long to send: ask for one id, or fewer", true
        end
      end
      return any and "what it asked for last"
    end,
    function() if payload.templates[1] then payload.templates = {} return "templates" end end,
  }
  local okS, serr = sendUplink(payload)
  for _, drop in ipairs(smaller) do
    if okS or not tostring(serr):find("too large", 1, true) then break end
    local what = drop()
    if what then
      left[#left + 1] = what
      d.left_out = table.concat(left, ", ")
      okS, serr = sendUplink(payload)
    end
  end
  return okS, serr, d.left_out
end

local _ping = nil

--! Whoever asks waits in their own process, and Ctrl+C ends it there with
--! nothing cleaned up: every later turn was then "busy" until the service was
--! started again. So a turn is out only for as long as somebody can still be
--! waiting for it. (test_ai_exec.lua)
local TAKEN = 2                        -- seconds in which an answer is picked up
local function lateAnswer(turn_id, p)
  _late = _late or { turn_id = turn_id, had_intent = type(p.intent) == "table" }
end
local function turnOut()
  local o, now = _outstanding, computer.uptime()
  if not o then return nil end
  if o.answer and now - o.answered > TAKEN then
    lateAnswer(o.turn_id, o.answer)
  elseif o.answer or now - o.sent_at <= _cfg.turn_timeout + TAKEN then
    return o
  end
  _outstanding = nil
end

--- AI_RES handler. Kernel context: it only files the answer; the operator's
--- waiting call does the rest.
function exec.handle(packet, from)
  if not _running then return end
  local p = type(packet) == "table" and packet.payload or nil
  --! By address first: whatever an answer says it is, one from the guard
  --! can only be a guard's and one from the uplink only a turn's.
  if _cfg.guard and from == _cfg.guard then return link.file(p) end
  if from ~= _cfg.uplink then
    log.warn(LOG_TAG, "AI_RES from " .. short(from) .. ", which is not the configured uplink; dropped")
    return
  end
  if type(p) ~= "table" then return end
  if p.op == "pong" then
    if _ping and p.nonce == _ping.nonce then _ping.answer = p end
    return
  end
  local o = _outstanding
  if not o or p.turn_id ~= o.turn_id or p.nonce ~= o.nonce then
    -- An answer to a turn whose asker gave up: never executed, but said.
    if type(p.turn_id) == "number" and p.turn_id <= _turnSeq then lateAnswer(p.turn_id, p) end
    return
  end
  -- verifyPeer proves the sender holds the shared secret, which a TRUSTED
  -- peer with no secret would otherwise not have to (the kernel delivers
  -- such a peer's packets unsealed). Cached by the kernel after the first.
  -- Without waiting, where TOS can (net.whenVerified): this is kernel context.
  local function take(verified)
    if verified then o.answer, o.answered = p, computer.uptime()
    else log.warn(LOG_TAG, "AI_RES from " .. short(from) .. " failed verifyPeer; dropped") end
  end
  if net.whenVerified then return net.whenVerified(from, take) end
  if net.verifyPeer then
    local okV, verified = pcall(net.verifyPeer, from)
    return take(okV and verified)
  end
  take(true)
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

--- One turn: the operator's text out, the model's answer back, its
--- proposal decided. Runs in the caller's process.
function exec.say(caller, utterance)
  if not _running then return nil, "not_running" end
  if not _cfg.enabled then return nil, "ai_disabled: `ai on` (root) to switch the agent on" end
  if not _cfg.uplink then return nil, "no_uplink: set uplink in " .. CFG_PATH end
  if turnOut() then return nil, "busy: a turn is already waiting for the uplink" end
  local msg = line(utterance, _cfg.max_utterance)
  if msg == "" then return nil, "missing_argument: text" end

  local lines = {}
  if _late then
    lines[#lines + 1] = say("exec", "The answer to turn " .. _late.turn_id
      .. " arrived after you left" .. (_late.had_intent and "; its proposal was not acted on." or "."))
    remember(_late.turn_id, "late", "not_acted")
    _late = nil
  end

  _turnSeq = _turnSeq + 1
  local turn_id = _turnSeq
  local nonce = newToken() .. newToken()
  local who = nameOf(caller)
  lines[#lines + 1] = say("you", msg, { user = who })
  local results = _results
  _results = {}
  local payload = { op = "turn", turn_id = turn_id, nonce = nonce, epoch = _epoch,
    text = msg, digest = exec.digest(), results = results, templates = exec.templates() }
  _outstanding = { turn_id = turn_id, nonce = nonce, sent_at = computer.uptime(), by = who }
  local okS, serr, leftOut = sendTurn(payload)
  if not okS then
    _outstanding = nil
    _results = results
    lines[#lines + 1] = say("exec", "Could not reach the uplink: " .. tostring(serr))
    return { lines = lines, err = serr }
  end
  if leftOut then
    lines[#lines + 1] = say("exec", "Too much for one message, so left out of what the agent sees: "
      .. leftOut .. ".")
  end
  local o = _outstanding
  local answered = waitFor(function() return o.answer ~= nil end, _cfg.turn_timeout)
  _outstanding = nil
  if not answered then
    lines[#lines + 1] = say("exec", "The uplink did not answer in " .. _cfg.turn_timeout .. "s.")
    return { lines = lines, err = "uplink_timeout" }
  end
  local a = o.answer
  if a.op == "error" then
    lines[#lines + 1] = say("exec", "The uplink could not get an answer: " .. line(a.err, 160))
    return { lines = lines, err = "uplink_error: " .. line(a.err, 80) }
  end
  if a.reply and a.reply ~= "" then
    lines[#lines + 1] = say("ai", text(a.reply, _cfg.max_reply))
  end
  if a.history_reset then
    lines[#lines + 1] = say("exec", "The agent's memory was cleared: the cluster restarted since it last spoke.")
  end
  local intent = type(a.intent) == "table" and a.intent or nil
  local r = exec.evaluate(intent, turn_id, who, caller)
  if intent and r.outcome ~= "none" then
    local label = type(intent.verb) == "string" and line(intent.verb, 24) or "?"
    local why = (intent.rationale and intent.rationale ~= "")
      and (" Its reason, in its words: \"" .. line(intent.rationale, _cfg.max_rationale) .. "\"") or ""
    local words = r.text and (" " .. r.text) or ""
    local cmd = caller and caller.via or "ai"
    if r.outcome == "ok" then
      lines[#lines + 1] = say("exec", "Ran " .. label .. "." .. words .. why, { data = r.data })
    elseif r.outcome == "needs_confirm" then
      lines[#lines + 1] = say("exec", "The agent proposes: " .. r.summary .. "." .. why
        .. " To allow it: " .. cmd .. " confirm " .. r.token .. " (within " .. r.expires_in
        .. "s). To refuse: " .. cmd .. " deny " .. r.token, { token = r.token })
    else
      lines[#lines + 1] = say("exec", "Refused " .. label .. ": " .. tostring(r.err) .. "." .. words .. why)
    end
  end
  local verb = intent and type(intent.verb) == "string" and intent.verb:lower() or nil
  return { lines = lines, outcome = r.outcome, token = r.token, err = r.err, what = r.what,
    verb = verb and (code(verb) or "invalid"), kind = VERBS[verb] and VERBS[verb].kind }
end

--- Is the uplink there? Asks it, and it asks the proxy.
function exec.ping()
  if not _cfg.uplink then return nil, "no_uplink" end
  local now = computer.uptime()
  if _ping and now - _ping.at <= _cfg.ping_timeout + TAKEN then return nil, "busy" end
  _ping = { nonce = newToken(), at = now }
  local okS, serr = sendUplink({ op = "ping", nonce = _ping.nonce })
  if not okS then _ping = nil; return nil, serr end
  local pg = _ping
  local got = waitFor(function() return pg.answer ~= nil end, _cfg.ping_timeout)
  _ping = nil
  if not got then return nil, "uplink_timeout" end
  return { proxy_ok = pg.answer.proxy_ok and true or false, backend = line(pg.answer.backend, 40),
           model = line(pg.answer.model, 60), err = pg.answer.err and line(pg.answer.err, 120) or nil }
end

function exec.status()
  local now = computer.uptime()
  local p = pendingLive(now)
  return {
    running = _running, version = exec.VERSION, enabled = _cfg.enabled and true or false,
    uplink = _cfg.uplink, cluster_up = apiUp() ~= nil, epoch = _epoch,
    guard = link.summary(),        -- what is known: this asks nobody
    turns = _turnSeq, waiting = turnOut() ~= nil,
    pending = p and { summary = p.summary, token = p.token, expires_in = num(p.expires - now) } or nil,
    changes_in_window = #prune(_mutations, _cfg.rate_window, now), rate_max = _cfg.rate_max,
  }
end

function exec.transcript(since)
  since = tonumber(since) or 0
  local out = {}
  for _, e in ipairs(_transcript) do if e.seq > since then out[#out + 1] = e end end
  return out
end

--- The second value says what became of a reactor level that stood, or nil.
function exec.setEnabled(on)
  _cfg.enabled = on and true or false
  log.info(LOG_TAG, "agent switched " .. (_cfg.enabled and "on" or "off"))
  say("exec", "The agent was switched " .. (_cfg.enabled and "on." or "off."))
  return true, not on and link.forget() or nil
end

-- ============================================================
-- The ipc endpoint (the `ai` command)
-- ============================================================

local ACCESS = { status = "say_tier", transcript = "say_tier", say = "say_tier",
  ping = "say_tier", templates = "say_tier", confirm = "confirm_tier",
  deny = "confirm_tier", enable = ROOT, disable = ROOT }

function exec.endpoint(caller, fn, ...)
  local need = ACCESS[fn]
  if not need then return false, "unknown call: " .. tostring(fn) end
  if type(need) == "string" then need = tonumber(_cfg[need]) or ADMIN end
  local have = caller and tonumber(caller.tier) or 0
  if have < need then
    return false, string.format("permission denied (need %s, have %s)",
      TIER_NAME[need] or tostring(need), TIER_NAME[have] or tostring(have))
  end
  if fn == "status" then return true, exec.status() end
  if fn == "transcript" then return true, exec.transcript((...)) end
  if fn == "templates" then return true, exec.templates() end
  if fn == "say" then return true, exec.say(caller, (...)) end
  if fn == "ping" then return true, exec.ping() end
  if fn == "confirm" then return true, exec.confirm(caller, (...), true) end
  if fn == "deny" then return true, exec.confirm(caller, (...), false) end
  if fn == "enable" then return true, exec.setEnabled(true) end
  if fn == "disable" then return true, exec.setEnabled(false) end
end

-- ============================================================
-- Lifecycle
-- ============================================================

function exec.loadConfig(path)
  local cfg = {}
  for k, v in pairs(DEFAULTS) do cfg[k] = v end
  path = path or CFG_PATH
  if fs and fs.exists and fs.exists(path) then
    local src = fs.readFile(path)
    local loaded = type(src) == "string" and serialize and serialize.decode(src)
    if type(loaded) == "table" then
      for k, v in pairs(loaded) do
        if DEFAULTS[k] ~= nil and type(v) == type(DEFAULTS[k]) then cfg[k] = v end
      end
      for _, k in ipairs(ADDRESS_KEYS) do cfg[k] = loaded[k] end
    else
      log.warn(LOG_TAG, path .. " did not decode; using defaults (no uplink)")
    end
  end
  for _, k in ipairs(ADDRESS_KEYS) do
    if cfg[k] ~= nil and (type(cfg[k]) ~= "string"
        or not cfg[k]:match("^%x%x%x%x%x%x%x%x%-%x%x%x%x%-%x%x%x%x%-%x%x%x%x%-%x%x%x%x%x%x%x%x%x%x%x%x$")) then
      log.warn(LOG_TAG, k .. " must be a FULL modem address; ignoring " .. tostring(cfg[k]))
      cfg[k] = nil
    end
  end
  if cfg.guard and cfg.guard == cfg.uplink then
    --! Told apart by address, so they cannot share one. And the box with the
    --! internet card is no place for a reactor (spec §1.3).
    log.warn(LOG_TAG, "guard and uplink are the same machine; ignoring guard")
    cfg.guard = nil
  end
  _cfg = cfg
  return cfg
end

function exec.start(opts)
  opts = opts or {}
  if _running then
    if not link.alive() then link.arm() end
    return true
  end
  computer  = opts.computer or require("computer")
  log       = opts.log or firstRequire("kernel.log")
    or { info = function() end, warn = function() end, error = function() end }
  fs        = opts.fs or firstRequire("kernel.fs", "filesystem")
  serialize = opts.serialize or require("kernel.serialize")
  crypto    = opts.crypto or firstRequire("kernel.crypto")
  net       = opts.net or firstRequire("kernel.net")
  api       = opts.api or firstRequire("cluster.api")
  cstate    = opts.state or firstRequire("cluster.state")
  ipc       = opts.ipc or firstRequire("kernel.ipc")
  if not net then return false, "no_network" end
  if not api then return false, "cluster-master is not installed (no cluster.api)" end
  protocol = opts.protocol or (net.getProtocol and net.getProtocol()) or firstRequire("kernel.net.protocol")
  --! kernel.net drops a packet type it does not know before any listener
  --! sees it, so on an older TOS this would start, look healthy and never
  --! hear the uplink. Say so instead.
  if not (protocol and protocol.TYPE and protocol.TYPE.AI_REQ and protocol.TYPE.AI_RES) then
    return false, "this TOS has no AI_REQ packet type; update TOS first"
  end
  exec.loadConfig(opts.config_path)
  local raw = crypto and crypto.token and select(2, pcall(crypto.token)) or nil
  _secret = type(raw) == "string" and raw or tostring(math.random()) .. tostring(computer.uptime())
  _epoch = _epoch or 1
  _handlerId = net.on(protocol.TYPE.AI_RES, exec.handle)
  if ipc and ipc.register then ipc.register("ai-exec", exec.endpoint, "ai-exec") end
  _running = true
  if _cfg.guard then
    link.start({ net = net, protocol = protocol, computer = computer, log = log,
      event = opts.event or firstRequire("kernel.event", "event"),
      notify = opts.notify or firstRequire("kernel.notify"),
      address = _cfg.guard, timeout = _cfg.guard_timeout, silence = _cfg.guard_silence, token = newToken,
      say = function(msg) say("exec", msg) end,
      tell = function(verb, outcome, why) remember(_turnSeq, verb, outcome, why) end })
  end
  if not _cfg.uplink then
    log.warn(LOG_TAG, "no uplink configured: set uplink in " .. CFG_PATH .. " to the uplink box's full address")
  end
  log.info(LOG_TAG, "up: uplink " .. (_cfg.uplink and short(_cfg.uplink) or "none")
    .. (_cfg.guard and (", reactor guard " .. short(_cfg.guard)) or "")
    .. ", agent " .. (_cfg.enabled and "on" or "off"))
  return true
end

function exec.stop()
  if _handlerId ~= nil and net and net.off and protocol then
    pcall(net.off, protocol.TYPE.AI_RES, _handlerId)
  end
  if ipc and ipc.unregister then pcall(ipc.unregister, "ai-exec", "ai-exec") end
  link.stop()                      -- and with the renewals, any level that stands
  _handlerId, _running = nil, false
  _outstanding, _pending, _ping = nil, nil, nil
  return true
end

--- Running, and its line to the guard has not lost its timer.
function exec.isRunning() return _running and link.alive() end

-- For tests.
exec._internal = {
  canonical = canonical, checkArgs = checkArgs, line = line, code = code,
  reset = function()
    _turnSeq, _outstanding, _late, _pending = 0, nil, nil, nil
    _mutations, _retries, _results, _transcript, _tseq = {}, {}, {}, {}, 0
    _epoch, _apiUp = 1, nil
  end,
  pending = function() return _pending end,
  outstanding = function() return _outstanding end,
  results = function() return _results end,
  setConfig = function(k, v) _cfg[k] = v end,
}

return exec
