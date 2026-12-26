-- SPDX-License-Identifier: GPL-3.0-or-later
-- Copyright (C) 2026 Discover! Interactive
-- ╔══════════════════════════════════════════════════════════════╗
-- ║  aid — the operator agent's uplink (spec §1.1, §5)           ║
-- ║  TOS service; started by /etc/rc.d/aid.lua                   ║
-- ╚══════════════════════════════════════════════════════════════╝
-- Runs on the one box with an internet card, which is in the cluster for
-- nothing (spec §1.4). The Master's ai-exec sends it a turn (AI_REQ); it
-- POSTs the turn to the model proxy, polls until the model has answered,
-- and sends the reply and at most one proposed verb back (AI_RES).
--
-- It decides nothing. The proxy's URL comes from /etc/ai-uplink.cfg and
-- nowhere else -- never from a turn, an answer or anything the model says
-- -- and the only machine it listens to is the Master its operator named.
-- What the model proposes is cut down to a verb name and scalars here so
-- junk never reaches the radio, but the check that matters is ai-exec's.
--
-- HTTP: the turn goes out as JSON, which the proxy (Python) reads natively;
-- the proxy answers in TOS's own data format, which kernel.serialize
-- decodes as data (it runs no code). So no JSON decoder lives on the box.

local aid = {}

aid.VERSION = "1.0.1"

local LOG_TAG = "aid"
local CFG_PATH = "/etc/ai-uplink.cfg"

local DEFAULTS = {
  master        = nil,     -- the Master's FULL modem address: the only machine heard
  endpoint      = nil,     -- the model proxy, e.g. "http://127.0.0.1:8787"
  token         = nil,     -- sent as "Authorization: Bearer <token>" when set
  poll_interval = 2,       -- seconds between asks while the model works
  turn_timeout  = 110,     -- give up on a turn after this (ai-exec waits 120)
  http_timeout  = 10,
  max_response  = 16384,   -- bytes of one proxy answer
  max_reply     = 2000,    -- characters of the model's reply passed on
}

local net, protocol, internet, serialize, log, computer, event, fs, ipc

local function firstRequire(...)
  for i = 1, select("#", ...) do
    local ok, mod = pcall(require, (select(i, ...)))
    if ok and mod then return mod end
  end
end

local _cfg = {}
local _running = false
local _handlerId, _timer = nil, nil
local _job = nil            -- the turn in progress
local _last = nil           -- { at, ok, err, turn_id } for `ai-uplink status`
local _turns = 0

local function short(a) return tostring(a):sub(1, 8) end

-- ============================================================
-- JSON out (the request body)
-- ============================================================

local function jsonString(s)
  return '"' .. s:gsub('[%c"\\]', function(c)
    if c == '"' then return '\\"' elseif c == "\\" then return "\\\\"
    elseif c == "\n" then return "\\n" elseif c == "\r" then return "\\r"
    elseif c == "\t" then return "\\t" end
    return string.format("\\u%04x", c:byte())
  end) .. '"'
end

local function isArray(t)
  local n = 0
  for k in pairs(t) do
    if type(k) ~= "number" or k < 1 or k ~= math.floor(k) then return false end
    n = n + 1
  end
  return n == #t
end

local function json(v, depth)
  depth = depth or 0
  if depth > 12 then error("too deep for JSON", 0) end
  local t = type(v)
  if v == nil then return "null"
  elseif t == "boolean" then return v and "true" or "false"
  elseif t == "number" then
    if v ~= v or v == math.huge or v == -math.huge then return "null" end
    if v == math.floor(v) and math.abs(v) < 2^53 then return string.format("%d", v) end
    return string.format("%.14g", v)
  elseif t == "string" then return jsonString(v)
  elseif t == "table" then
    local parts = {}
    if next(v) ~= nil and isArray(v) then
      for i = 1, #v do parts[i] = json(v[i], depth + 1) end
      return "[" .. table.concat(parts, ",") .. "]"
    end
    local keys = {}
    for k in pairs(v) do if type(k) == "string" or type(k) == "number" then keys[#keys + 1] = k end end
    table.sort(keys, function(a, b) return tostring(a) < tostring(b) end)
    for _, k in ipairs(keys) do parts[#parts + 1] = jsonString(tostring(k)) .. ":" .. json(v[k], depth + 1) end
    return "{" .. table.concat(parts, ",") .. "}"
  end
  return "null"
end
aid.json = json

-- ============================================================
-- What crosses back to the Master
-- ============================================================

local function clip(s, max)
  s = tostring(s or "")
  if #s > max then s = s:sub(1, max) end
  return s
end

local function scalar(v)
  local t = type(v)
  if t == "number" then return v == v and v < math.huge and v > -math.huge and v or nil end
  if t == "boolean" then return v end
  if t == "string" then return clip(v, 64) end
end

--- A verb name and scalars, one level of params, nothing else.
local function shapeIntent(i)
  if type(i) ~= "table" or type(i.verb) ~= "string" then return nil end
  local out = { verb = clip(i.verb, 32), rationale = type(i.rationale) == "string" and clip(i.rationale, 300) or nil }
  if type(i.args) == "table" then
    out.args = {}
    local n = 0
    for k, v in pairs(i.args) do
      n = n + 1
      if n > 16 then break end
      if type(k) == "string" and #k <= 32 then
        if type(v) == "table" then
          local sub, m = {}, 0
          for sk, sv in pairs(v) do
            m = m + 1
            if m > 16 then break end
            if type(sk) == "string" and #sk <= 32 then sub[sk] = scalar(sv) end
          end
          out.args[k] = sub
        else
          out.args[k] = scalar(v)
        end
      end
    end
  end
  return out
end
aid._shapeIntent = shapeIntent

local function reply(payload)
  local okS, sent, why = pcall(net.send, _cfg.master,
    protocol.makePacket(protocol.TYPE.AI_RES, payload, { to = _cfg.master }))
  if not okS or sent == false then
    log.warn(LOG_TAG, "could not answer the Master: " .. tostring(okS and why or sent))
  end
end

local function finish(payload, ok, err)
  reply(payload)
  _last = { at = computer.uptime(), ok = ok, err = err, turn_id = payload.turn_id }
  _job = nil
end

-- ============================================================
-- The proxy (spec §5.1: submit, then poll)
-- ============================================================

local function http(path, body)
  if not (internet and internet.get) then return nil, "no_internet: this TOS has no kernel.internet" end
  if internet.available and not internet.available() then return nil, "no_internet_card" end
  local headers = { ["Accept"] = "text/plain" }
  if body then headers["Content-Type"] = "application/json" end
  if _cfg.token then headers["Authorization"] = "Bearer " .. tostring(_cfg.token) end
  local res, err = internet.get(_cfg.endpoint .. path, {
    body = body, headers = headers, method = body and "POST" or "GET",
    timeout = _cfg.http_timeout, maxBytes = _cfg.max_response,
  })
  if not res then return nil, "proxy: " .. tostring(err) end
  local okD, data = pcall(serialize.decode, res)
  if not okD or type(data) ~= "table" then return nil, "proxy_answer_unreadable" end
  return data
end

local function step()
  local j = _job
  if not j then return end
  local now = computer.uptime()
  if now - j.started > _cfg.turn_timeout then
    return finish({ op = "error", turn_id = j.turn_id, nonce = j.nonce,
      err = "proxy_timeout: no answer from the model in " .. _cfg.turn_timeout .. "s" }, false, "proxy_timeout")
  end
  if now < (j.next_at or 0) then return end
  j.next_at = now + _cfg.poll_interval
  if j.phase == "post" then
    local okJ, body = pcall(json, j.turn)
    if not okJ then
      return finish({ op = "error", turn_id = j.turn_id, nonce = j.nonce, err = "encode_failed" }, false, "encode_failed")
    end
    local res, err = http("/turn", body)
    if not res then
      return finish({ op = "error", turn_id = j.turn_id, nonce = j.nonce, err = err }, false, err)
    end
    if type(res.job) ~= "string" or not res.job:match("^[%w%-]+$") or #res.job > 64 then
      local e = res.err and ("proxy refused the turn: " .. clip(res.err, 120)) or "proxy_answer_unreadable"
      return finish({ op = "error", turn_id = j.turn_id, nonce = j.nonce, err = e }, false, e)
    end
    j.proxy_job, j.phase = res.job, "poll"
    return
  end
  local res, err = http("/turn/" .. j.proxy_job, nil)
  if not res then
    j.misses = (j.misses or 0) + 1
    if j.misses >= 3 then
      return finish({ op = "error", turn_id = j.turn_id, nonce = j.nonce, err = err }, false, err)
    end
    return
  end
  j.misses = 0
  if res.state == "pending" then return end
  if res.state == "done" then
    _turns = _turns + 1
    return finish({ op = "reply", turn_id = j.turn_id, nonce = j.nonce,
      reply = clip(res.reply, _cfg.max_reply), intent = shapeIntent(res.intent),
      history_reset = res.history_reset == true or nil }, true)
  end
  local e = "model_error: " .. clip(res.err or res.state or "?", 160)
  finish({ op = "error", turn_id = j.turn_id, nonce = j.nonce, err = e }, false, e)
end
aid._step = step

-- ============================================================
-- AI_REQ from the Master
-- ============================================================

local serve

function aid.handle(packet, from)
  if not _running then return end
  if from ~= _cfg.master then
    log.warn(LOG_TAG, "AI_REQ from " .. short(from) .. ", which is not the configured Master; dropped")
    return
  end
  local p = type(packet) == "table" and packet.payload or nil
  if type(p) ~= "table" or type(p.nonce) ~= "string" or #p.nonce > 32 then return end
  -- A TRUSTED peer with no shared secret is delivered unsealed; verifyPeer
  -- makes the Master prove it holds the secret (cached after the first).
  -- Without waiting, where TOS can (net.whenVerified): this is kernel context.
  local function take(verified)
    if not _running or from ~= _cfg.master then return end
    if verified then return serve(p) end
    log.warn(LOG_TAG, "AI_REQ from " .. short(from) .. " failed verifyPeer; dropped")
  end
  if net.whenVerified then return net.whenVerified(from, take) end
  if net.verifyPeer then
    local okV, verified = pcall(net.verifyPeer, from)
    return take(okV and verified)
  end
  take(true)
end

serve = function(p)
  if p.op == "ping" then
    local res, err
    if _cfg.endpoint then res, err = http("/health", nil) else err = "no_endpoint" end
    reply({ op = "pong", nonce = p.nonce, proxy_ok = res ~= nil and res.ok == true,
      backend = res and clip(res.backend, 40) or nil, model = res and clip(res.model, 60) or nil,
      err = err })
    return
  end
  if p.op ~= "turn" or type(p.turn_id) ~= "number" then return end
  if not _cfg.endpoint then
    reply({ op = "error", turn_id = p.turn_id, nonce = p.nonce, err = "no_endpoint: set endpoint in " .. CFG_PATH })
    return
  end
  if _job then
    reply({ op = "error", turn_id = p.turn_id, nonce = p.nonce, err = "busy: the uplink is still on turn " .. _job.turn_id })
    return
  end
  _job = { turn_id = p.turn_id, nonce = p.nonce, phase = "post", started = computer.uptime(),
    turn = { turn_id = p.turn_id, epoch = p.epoch, text = p.text, digest = p.digest,
             results = p.results, templates = p.templates } }
  step()
end

-- ============================================================
-- ipc (`ai-uplink status`) and lifecycle
-- ============================================================

function aid.status()
  return { running = _running, version = aid.VERSION, master = _cfg.master, endpoint = _cfg.endpoint,
    busy = _job ~= nil, turns = _turns,
    internet = internet and internet.available and internet.available() or false,
    last = _last and { ago = math.floor(computer.uptime() - _last.at), ok = _last.ok, err = _last.err } or nil }
end

function aid.endpointHandler(caller, fn)
  if (caller and tonumber(caller.tier) or 0) < 2 then return false, "permission denied (need ADMIN)" end
  if fn == "status" then return true, aid.status() end
  return false, "unknown call: " .. tostring(fn)
end

local ADDR = "^%x%x%x%x%x%x%x%x%-%x%x%x%x%-%x%x%x%x%-%x%x%x%x%-%x%x%x%x%x%x%x%x%x%x%x%x$"

function aid.loadConfig(path)
  local cfg = {}
  for k, v in pairs(DEFAULTS) do cfg[k] = v end
  path = path or CFG_PATH
  if fs and fs.exists and fs.exists(path) then
    local loaded = serialize.decode(fs.readFile(path) or "")
    if type(loaded) == "table" then
      for k, v in pairs(loaded) do
        if (DEFAULTS[k] ~= nil and type(v) == type(DEFAULTS[k]))
           or ((k == "master" or k == "endpoint" or k == "token") and type(v) == "string") then
          cfg[k] = v
        end
      end
    else
      log.warn(LOG_TAG, path .. " did not decode; using defaults")
    end
  end
  if cfg.master and not cfg.master:match(ADDR) then
    log.warn(LOG_TAG, "master must be a FULL modem address; ignoring it")
    cfg.master = nil
  end
  if cfg.endpoint then
    local e = cfg.endpoint:gsub("/+$", "")
    if not e:match("^https?://[%w%.%-]+:?%d*[%w%./%-]*$") then
      log.warn(LOG_TAG, "endpoint is not an http(s) URL; ignoring it")
      e = nil
    end
    cfg.endpoint = e
  end
  _cfg = cfg
  return cfg
end

function aid.start(opts)
  opts = opts or {}
  if _running then return true end
  computer  = opts.computer or require("computer")
  log       = opts.log or firstRequire("kernel.log")
    or { info = function() end, warn = function() end, error = function() end }
  fs        = opts.fs or firstRequire("kernel.fs", "filesystem")
  serialize = opts.serialize or require("kernel.serialize")
  net       = opts.net or firstRequire("kernel.net")
  internet  = opts.internet or firstRequire("kernel.internet")
  event     = opts.event or firstRequire("kernel.event", "event")
  ipc       = opts.ipc or firstRequire("kernel.ipc")
  if not net then return false, "no_network" end
  protocol = opts.protocol or (net.getProtocol and net.getProtocol()) or firstRequire("kernel.net.protocol")
  if not (protocol and protocol.TYPE and protocol.TYPE.AI_REQ and protocol.TYPE.AI_RES) then
    return false, "this TOS has no AI_REQ packet type; update TOS first"
  end
  aid.loadConfig(opts.config_path)
  _handlerId = net.on(protocol.TYPE.AI_REQ, aid.handle)
  if event and event.interval then
    _timer = event.interval(1, function() pcall(step) end, "aid.poll")
  end
  if ipc and ipc.register then ipc.register("aid", aid.endpointHandler, "aid") end
  _running = true
  if not _cfg.master then log.warn(LOG_TAG, "no master configured: set master in " .. CFG_PATH) end
  if not _cfg.endpoint then log.warn(LOG_TAG, "no endpoint configured: set endpoint in " .. CFG_PATH) end
  if not (internet and internet.available and internet.available()) then
    log.warn(LOG_TAG, "no internet card: no turn can reach the model")
  end
  log.info(LOG_TAG, "up: master " .. (_cfg.master and short(_cfg.master) or "none")
    .. ", proxy " .. tostring(_cfg.endpoint or "none"))
  return true
end

function aid.stop()
  if _handlerId ~= nil and net and net.off and protocol then pcall(net.off, protocol.TYPE.AI_REQ, _handlerId) end
  if _timer and event and event.cancelTimer then pcall(event.cancelTimer, _timer) end
  if ipc and ipc.unregister then pcall(ipc.unregister, "aid", "aid") end
  _handlerId, _timer, _running, _job = nil, nil, false, nil
  return true
end

function aid.isRunning() return _running end

aid._internal = { job = function() return _job end, reset = function() _job, _last, _turns = nil, nil, 0 end }

return aid
