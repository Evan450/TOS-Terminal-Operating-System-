-- SPDX-License-Identifier: GPL-3.0-or-later
-- Copyright (C) 2026 Discover! Interactive
-- ╔══════════════════════════════════════╗
-- ║  OpenOS TOS-Cluster Worker Daemon    ║
-- ║  Talks to a TOS Manager over raw     ║
-- ║  OC modem on port 2001 + domain_id   ║
-- ╚══════════════════════════════════════╝
--
-- Deploy to: /home/cluster-worker.lua on each OpenOS worker machine.
-- Config:    /etc/cluster-worker.cfg — Lua table literal:
--              return {
--                domain_id     = 3,
--                hostname      = "wk-a",
--                shared_secret = "set-me-to-match-the-manager",  -- 16+ bytes
--              }
--
-- shared_secret is REQUIRED. Set it to the SAME value the Manager uses; every
-- WRK frame is then HMAC-authenticated (#SEC H21/CR-3). Without it this worker
-- refuses to run tasks and a hardened Manager rejects it.
--
-- Start at boot by adding to /etc/rc.cfg:
--   enabled = { "cluster-worker", ... }
--   cluster-worker = { autostart = true }
--
-- Wire format (Lua table literal via serialization.serialize). See
-- TOS/tos/kernel/net/cluster_worker.lua for the full protocol table.

local component     = require("component")
local computer      = require("computer")
local event         = require("event")
local serialization = require("serialization")
local fs            = require("filesystem")

local MAGIC              = "WRK"
local CFG_PATH           = "/etc/cluster-worker.cfg"
local REGISTER_RETRY     = 5    -- seconds between registration attempts
local MANAGER_SILENT     = 45   -- the Manager pings every 10: longer is gone
local REGISTER_TIMEOUT   = 10   -- seconds to wait for REGISTER_ACK
local MAX_FRAME          = 8192 -- bytes
local VALUE_PART         = 2000 -- characters of a result in one frame
local PROGRESS_EVERY     = 10   -- seconds between two words from a long task
local STEP_BUDGET        = 1e6
local STEP_TICK          = 1e5

-- ============================================================
-- #SEC H21/H2/CR-3 — frame authentication (matches the Manager)
-- ============================================================
-- The Manager side (TOS kernel.net.cluster_worker / cluster.worker) refuses
-- to bind without a shared secret and HMAC-verifies every WRK frame, signing
-- its own with a fresh nonce. This OpenOS worker — the side that actually
-- RUNS Manager-supplied `code` — must do the same, for two reasons:
--   1. Security: without it, a spoofed REGISTER_ACK makes us adopt any
--      sender as "manager", after which their TASK frames drive runTask().
--   2. Interop: a hardened Manager DROPS our unsigned frames, so an
--      unauthenticated worker can never register at all.
-- We carry our own software SHA-256 + HMAC because OpenOS has no kernel.crypto;
-- the digests are standard SHA-256, identical to the Manager's, so the MACs
-- match. The shared secret comes from /etc/cluster-worker.cfg's `shared_secret`
-- (16+ bytes), which the operator sets to the SAME value as the Manager.

local function rrot(x, n) return ((x >> n) | (x << (32 - n))) & 0xFFFFFFFF end
local SHA_K = {
  0x428a2f98,0x71374491,0xb5c0fbcf,0xe9b5dba5,0x3956c25b,0x59f111f1,0x923f82a4,0xab1c5ed5,
  0xd807aa98,0x12835b01,0x243185be,0x550c7dc3,0x72be5d74,0x80deb1fe,0x9bdc06a7,0xc19bf174,
  0xe49b69c1,0xefbe4786,0x0fc19dc6,0x240ca1cc,0x2de92c6f,0x4a7484aa,0x5cb0a9dc,0x76f988da,
  0x983e5152,0xa831c66d,0xb00327c8,0xbf597fc7,0xc6e00bf3,0xd5a79147,0x06ca6351,0x14292967,
  0x27b70a85,0x2e1b2138,0x4d2c6dfc,0x53380d13,0x650a7354,0x766a0abb,0x81c2c92e,0x92722c85,
  0xa2bfe8a1,0xa81a664b,0xc24b8b70,0xc76c51a3,0xd192e819,0xd6990624,0xf40e3585,0x106aa070,
  0x19a4c116,0x1e376c08,0x2748774c,0x34b0bcb5,0x391c0cb3,0x4ed8aa4a,0x5b9cca4f,0x682e6ff3,
  0x748f82ee,0x78a5636f,0x84c87814,0x8cc70208,0x90befffa,0xa4506ceb,0xbef9a3f7,0xc67178f2,
}
local function tohex32(x) return string.format("%08x", x & 0xFFFFFFFF) end
local function sha256_hex(msg)
  local bytes = { msg:byte(1, #msg) }
  local bitLen = (#bytes) * 8
  bytes[#bytes + 1] = 0x80
  while (#bytes % 64) ~= 56 do bytes[#bytes + 1] = 0 end
  local hi = math.floor(bitLen / 2^32)
  local lo = bitLen & 0xFFFFFFFF
  bytes[#bytes + 1] = (hi >> 24) & 0xFF; bytes[#bytes + 1] = (hi >> 16) & 0xFF
  bytes[#bytes + 1] = (hi >>  8) & 0xFF; bytes[#bytes + 1] = (hi      ) & 0xFF
  bytes[#bytes + 1] = (lo >> 24) & 0xFF; bytes[#bytes + 1] = (lo >> 16) & 0xFF
  bytes[#bytes + 1] = (lo >>  8) & 0xFF; bytes[#bytes + 1] = (lo      ) & 0xFF
  local h0,h1,h2,h3,h4,h5,h6,h7 =
    0x6a09e667,0xbb67ae85,0x3c6ef372,0xa54ff53a,0x510e527f,0x9b05688c,0x1f83d9ab,0x5be0cd19
  local w = {}
  for chunk = 1, #bytes, 64 do
    for i = 0, 15 do
      local j = chunk + i*4
      w[i+1] = ((bytes[j] << 24) | (bytes[j+1] << 16) | (bytes[j+2] << 8) | (bytes[j+3])) & 0xFFFFFFFF
    end
    for i = 16, 63 do
      local s0 = (rrot(w[i-15+1], 7) ~ rrot(w[i-15+1], 18) ~ (w[i-15+1] >> 3)) & 0xFFFFFFFF
      local s1 = (rrot(w[i-2+1], 17) ~ rrot(w[i-2+1], 19) ~ (w[i-2+1] >> 10)) & 0xFFFFFFFF
      w[i+1] = (w[i-16+1] + s0 + w[i-7+1] + s1) & 0xFFFFFFFF
    end
    local a,b,c,d,e,f,g,h = h0,h1,h2,h3,h4,h5,h6,h7
    for i = 0, 63 do
      local S1  = (rrot(e, 6) ~ rrot(e,11) ~ rrot(e,25)) & 0xFFFFFFFF
      local ch  = ((e & f) ~ ((~e) & g)) & 0xFFFFFFFF
      local t1  = (h + S1 + ch + SHA_K[i+1] + w[i+1]) & 0xFFFFFFFF
      local S0  = (rrot(a, 2) ~ rrot(a,13) ~ rrot(a,22)) & 0xFFFFFFFF
      local maj = ((a & b) ~ (a & c) ~ (b & c)) & 0xFFFFFFFF
      local t2  = (S0 + maj) & 0xFFFFFFFF
      h=g; g=f; f=e; e=(d+t1)&0xFFFFFFFF; d=c; c=b; b=a; a=(t1+t2)&0xFFFFFFFF
    end
    h0=(h0+a)&0xFFFFFFFF; h1=(h1+b)&0xFFFFFFFF; h2=(h2+c)&0xFFFFFFFF; h3=(h3+d)&0xFFFFFFFF
    h4=(h4+e)&0xFFFFFFFF; h5=(h5+f)&0xFFFFFFFF; h6=(h6+g)&0xFFFFFFFF; h7=(h7+h)&0xFFFFFFFF
  end
  return tohex32(h0)..tohex32(h1)..tohex32(h2)..tohex32(h3)..tohex32(h4)..tohex32(h5)..tohex32(h6)..tohex32(h7)
end

local HMAC_BLOCK = 64
local function hmacSha256(key, msg)
  if #key > HMAC_BLOCK then
    local hexed = sha256_hex(key)
    local raw = {}
    for i = 1, 32 do raw[i] = string.char(tonumber(hexed:sub(i*2-1, i*2), 16)) end
    key = table.concat(raw)
  end
  if #key < HMAC_BLOCK then key = key .. string.rep("\0", HMAC_BLOCK - #key) end
  local ipad, opad = {}, {}
  for i = 1, HMAC_BLOCK do
    local kb = key:byte(i)
    ipad[i] = string.char(kb ~ 0x36)
    opad[i] = string.char(kb ~ 0x5C)
  end
  local innerHex = sha256_hex(table.concat(ipad) .. msg)
  local innerRaw = {}
  for i = 1, 32 do innerRaw[i] = string.char(tonumber(innerHex:sub(i*2-1, i*2), 16)) end
  return sha256_hex(table.concat(opad) .. table.concat(innerRaw))
end

-- Constant-time hex-digest compare (both are 64-char hex from our HMAC).
local function ctEquals(a, b)
  if type(a) ~= "string" or type(b) ~= "string" then return false end
  local la, lb = #a, #b
  local n = la > lb and la or lb
  local diff = la ~ lb
  for i = 1, n do
    local ba = i <= la and a:byte(i) or 0
    local bb = i <= lb and b:byte(i) or 0
    diff = diff | (ba ~ bb)
  end
  return diff == 0
end

-- Canonical, length-prefixed frame encoding for the MAC. MUST byte-match the
-- Manager's canonicalFrame: sort keys, length-prefix scalars, exclude `mac`.
local function canonicalFrame(v)
  local t = type(v)
  if t == "string" then
    return "s" .. #v .. ":" .. v
  elseif t == "number" then
    local s = tostring(v)
    return "n" .. #s .. ":" .. s
  elseif t == "boolean" then
    return v and "bT" or "bF"
  elseif t == "table" then
    local keys = {}
    for k in pairs(v) do if k ~= "mac" then keys[#keys + 1] = k end end
    table.sort(keys, function(a, b)
      local ta, tb = type(a), type(b)
      if ta ~= tb then return ta < tb end
      return a < b
    end)
    local parts = {}
    for _, k in ipairs(keys) do
      parts[#parts + 1] = canonicalFrame(k) .. canonicalFrame(v[k])
    end
    return "{" .. table.concat(parts) .. "}"
  end
  return "z"
end

-- Per-frame nonce. Uniqueness (not unpredictability) is what the replay ring
-- needs; mix uptime + address + a monotonic counter so back-to-back frames
-- differ even within one tick.
local _nonceCounter = 0
local function makeNonce()
  _nonceCounter = _nonceCounter + 1
  return sha256_hex(tostring(computer.uptime()) .. "|" ..
    tostring(computer.address()) .. "|" .. tostring(_nonceCounter)):sub(1, 32)
end

-- Shared secret + inbound replay ring (populated from cfg below).
local sharedSecret = nil
local seenNonces, seenOrder, SEEN_MAX = {}, {}, 1024

-- ============================================================
-- Config
-- ============================================================

local function loadConfig()
  local cfg = {
    domain_id    = 0,
    hostname     = "worker-" .. (computer.address():sub(1, 4)),
    capabilities = {},
  }
  if fs.exists(CFG_PATH) then
    local f = io.open(CFG_PATH, "r")
    if f then
      local body = f:read("*a")
      f:close()
      -- Accept both "return {...}" and bare "{...}" forms.
      local code = body:match("^%s*return%s+(.+)$") or body
      local chunk, err = load("return " .. code, "=cluster-worker.cfg", "t", {})
      if chunk then
        local ok, parsed = pcall(chunk)
        if ok and type(parsed) == "table" then
          for k, v in pairs(parsed) do cfg[k] = v end
        else
          io.stderr:write("cluster-worker: malformed cfg: " ..
            tostring(parsed) .. "\n")
        end
      else
        io.stderr:write("cluster-worker: cfg parse error: " ..
          tostring(err) .. "\n")
      end
    end
  end
  return cfg
end

-- ============================================================
-- Modem
-- ============================================================

local modem = component.isAvailable("modem") and component.modem or nil
if not modem then
  io.stderr:write("cluster-worker: no modem component available\n")
  return
end

local cfg        = loadConfig()
local workerPort = 2001 + (tonumber(cfg.domain_id) or 0)
modem.open(workerPort)

-- #SEC CR-3 — install the shared secret from cfg. Default-deny: with no
-- (valid) secret we can neither sign frames the hardened Manager will accept
-- nor verify the ones it sends, so we refuse to execute tasks at all.
if type(cfg.shared_secret) == "string" and #cfg.shared_secret >= 16 then
  sharedSecret = cfg.shared_secret
else
  if cfg.shared_secret ~= nil then
    io.stderr:write("cluster-worker: shared_secret too short (need 16+ bytes); ignoring\n")
  end
  io.stderr:write("cluster-worker: WARNING — no shared_secret set in " .. CFG_PATH .. ".\n")
  io.stderr:write("  A hardened Manager will reject this worker, and tasks are\n")
  io.stderr:write("  refused until you set shared_secret to match the Manager.\n")
end

-- Manager address — discovered during registration. Until we know it we
-- broadcast REGISTER on workerPort; the Manager listening on that port
-- replies directly to our address.
local managerAddr = nil
local workerId    = nil
local managerRev  = 1           -- 2: takes a result itself, not only text
local managerHeard = 0          -- uptime of the last frame from it
local lastRefusal  = nil

local function sendFrame(addr, frame)
  frame.magic = MAGIC
  -- #SEC H2/H21 — sign the WHOLE frame (every field but `mac`) with a fresh
  -- nonce so the Manager accepts it and a captured frame can't be replayed.
  if sharedSecret then
    frame.nonce = makeNonce()
    frame.mac   = hmacSha256(sharedSecret, canonicalFrame(frame))
  end
  local data = serialization.serialize(frame)
  if #data > MAX_FRAME then return false, "frame too large" end
  -- A card that has been taken out raises.
  local ok, sent, why
  if addr then ok, sent, why = pcall(modem.send, addr, workerPort, data)
  else ok, sent, why = pcall(modem.broadcast, workerPort, data) end
  if not ok then return false, tostring(sent) end
  return sent, why
end

-- ============================================================
-- Sandbox for executing Manager-supplied code
-- ============================================================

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

--- Execute `code` under a restricted environment with a step-budget hook.
-- Returns status, result, err, printed. `status` is "ok"|"fail"|"budget"|
-- "cancelled"; the result is what the code returns first, or else what it
-- printed. `rest()` is called each time the task pauses, and says whether to
-- go on with it.
local function runTask(code, input, rest)
  local env, printedText = taskEnv(input)
  local fn, loadErr = load(code, "=cluster:task", "t", env)
  if not fn then
    return "fail", nil, taskError("compile", loadErr)
  end

  -- Step-budget hook: same logic as TOS's remote.lua. After the budget
  -- trips we switch the hook to fire every instruction so in-task pcall
  -- can't swallow the abort and loop forever. It counts from the task's last
  -- pause, as OpenComputers' own limit does.
  local co = coroutine.create(fn)
  local stepsRun, tripped = 0, false

  if debug and debug.sethook then
    local hook
    hook = function()
      if tripped then
        error("task: step budget exceeded", 0)
      end
      stepsRun = stepsRun + STEP_TICK
      if stepsRun >= STEP_BUDGET then
        tripped = true
        pcall(debug.sethook, co, hook, "", 1)
        error("task: step budget exceeded", 0)
      end
    end
    pcall(debug.sethook, co, hook, "", STEP_TICK)
  end

  local okRun, result
  while true do
    okRun, result = coroutine.resume(co)
    if not okRun or coroutine.status(co) == "dead" then break end
    if not rest() then return "cancelled", nil, "cancelled", printedText() end
    stepsRun = 0
  end

  local printed = printedText()
  if not okRun then
    return tripped and "budget" or "fail", printed, taskError("runtime", result), printed
  end
  if result == nil then result = printed end
  return "ok", result, nil, printed
end

-- ============================================================
-- Frame handlers
-- ============================================================

-- Currently running task (cooperative — only one at a time). CANCEL sets
-- this to nil, and the task ends when it next pauses.
local currentTask = nil
local stopping    = false       -- ^C, wherever it was heard

local function handleRegisterAck(addr, frame)
  if frame.accepted then
    managerAddr = addr
    managerHeard = computer.uptime()
    lastRefusal = nil
    workerId    = tonumber(frame.worker_id)
    managerRev  = tonumber(frame.rev) or 1
    print("[cluster-worker] registered as id=" .. tostring(workerId) ..
      " with manager " .. addr:sub(1, 8))
  elseif tostring(frame.reason) ~= lastRefusal then
    -- Said once: we keep asking every few seconds and get the same answer.
    lastRefusal = tostring(frame.reason)
    io.stderr:write("[cluster-worker] registration rejected: " .. lastRefusal ..
      " (still trying)\n")
  end
end

--- Send a finished task to the Manager. The result goes written out, in as
--- many frames as it needs: one frame held 5 KB of text and nothing else.
local function sendResult(addr, tid, status, result, err, printed)
  if managerRev < 2 then
    -- A Manager from before that knows text, and only what was printed.
    return sendFrame(addr, { op = "RESULT", task_id = tid, status = status,
      output = printed or "", err = err })
  end
  local text
  if result ~= nil then
    local why
    text, why = writeResult(result, serialization.serialize)
    if not text then
      err = err or why
      if status == "ok" then status = "fail" end
    end
  end
  local parts = text and math.max(1, math.ceil(#text / VALUE_PART)) or 1
  for i = 1, parts do
    sendFrame(addr, { op = "RESULT", task_id = tid, status = status, err = err,
      part = i, parts = parts,
      value = text and text:sub((i - 1) * VALUE_PART + 1, i * VALUE_PART) })
  end
end

local function handleTask(addr, frame)
  -- Per spec, tasks come from our Manager. Ignore TASK from anyone else.
  if managerAddr and addr ~= managerAddr then return end

  local tid = tonumber(frame.task_id)
  if not tid then return end
  if type(frame.code) ~= "string" then
    sendResult(addr, tid, "fail", nil, "no code provided")
    return
  end
  -- Written out by a rev 2 Manager, so that it can be anything; an older one
  -- sends a table as `inputs`, or an empty one.
  local input = frame.inputs
  if type(frame.input) == "string" then input = serialization.unserialize(frame.input) end

  currentTask = tid
  -- The Manager gives up on a worker that is silent for `timeout` seconds.
  local every = math.min(PROGRESS_EVERY, (tonumber(frame.timeout) or 30) / 3)
  local said = computer.uptime()
  -- If cancelled mid-run we still send the result — the Manager discards
  -- late results for unknown task IDs anyway, and hears that we are free.
  sendResult(addr, tid, runTask(frame.code, input, function()
    -- What came in while it worked is dealt with in here: a CANCEL, a PING,
    -- or, from a Manager that has started again, the next TASK.
    if event.pull(0) == "interrupted" then stopping = true end
    managerHeard = computer.uptime()
    if stopping or currentTask ~= tid then return false end
    if managerHeard - said >= every then
      said = managerHeard
      sendFrame(addr, { op = "PROGRESS", task_id = tid })
    end
    return true
  end))

  if currentTask == tid then currentTask = nil end
  -- Nothing is heard while a task runs, so the silence counts from here.
  managerHeard = computer.uptime()
end

local function handleCancel(_, frame)
  local tid = tonumber(frame.task_id)
  if tid and currentTask == tid then
    -- Heard while the task pauses, which is where it looks at this.
    currentTask = nil
  end
end

local function handlePing(addr, frame)
  if managerAddr and addr ~= managerAddr then return end
  --! INTEGER, not the raw float. The MAC covers canonicalFrame, which
  --! renders a number with tostring: Lua 5.3+ prints an integral float as
  --! "100.0" and Lua 5.2 prints it as "100". This file does not parse on
  --! 5.2 (it needs 5.3's operators; cluster-worker-setup.lua refuses a 5.2
  --! CPU), and TOS needs 5.3 too, so today both ends agree -- but a frame
  --! that crossed architectures would canonicalize differently and the MAC
  --! would fail. computer.uptime() advances in 0.05 steps, so it lands on an
  --! integral value about once a second -- roughly one ping in twenty
  --! would have been dropped, and the worker marked unresponsive for no
  --! reason anyone could see.
  --!
  --! Nobody reads this field (the Manager stamps its own last_seen), so
  --! flooring it costs nothing and needs no lockstep upgrade: a receiver
  --! canonicalizes whatever arrived, old or new. The underlying format
  --! fragility is recorded in TODO.txt. (test_cluster_worker_frames.lua)
  sendFrame(addr, { op = "PONG", time = math.floor(computer.uptime()) })
end

local DISPATCH = {
  REGISTER_ACK = handleRegisterAck,
  TASK         = handleTask,
  CANCEL       = handleCancel,
  PING         = handlePing,
}

local function handleIncoming(_, _, remoteAddr, port, _, data)
  if port ~= workerPort then return end
  if type(data) ~= "string" then return end
  if #data > MAX_FRAME then return end
  local ok, frame = pcall(serialization.unserialize, data)
  if not ok or type(frame) ~= "table" then return end
  if frame.magic ~= MAGIC then return end

  -- #SEC H21 — authenticate every inbound frame against the shared secret
  -- before dispatch. A frame missing/with a bad nonce or MAC, or replaying a
  -- nonce we've already accepted, is dropped silently. Without a configured
  -- secret we cannot verify the Manager at all, so we drop everything (the
  -- startup warning told the operator to set shared_secret).
  if not sharedSecret then return end
  local nonce, mac = frame.nonce, frame.mac
  if type(nonce) ~= "string" or #nonce < 8 or #nonce > 64 then return end
  if type(mac) ~= "string" or #mac ~= 64 then return end
  if not ctEquals(hmacSha256(sharedSecret, canonicalFrame(frame)), mac) then return end
  if seenNonces[nonce] then return end
  seenNonces[nonce] = true
  seenOrder[#seenOrder + 1] = nonce
  if #seenOrder > SEEN_MAX then
    local stale = table.remove(seenOrder, 1)
    seenNonces[stale] = nil
  end

  if remoteAddr == managerAddr then managerHeard = computer.uptime() end
  local handler = DISPATCH[frame.op]
  if handler then handler(remoteAddr, frame) end
end

-- ============================================================
-- Registration loop
-- ============================================================

event.listen("modem_message", handleIncoming)

-- A card put back in, or another one in its place, has no port open.
local function cardIn(_, kind)
  if kind ~= "modem" then return end
  modem = component.modem
  modem.open(workerPort)
end
event.listen("component_available", cardIn)

-- Initial registration: broadcast REGISTER until we get a REGISTER_ACK.
-- Repeat every REGISTER_RETRY seconds until managerAddr is known, then
-- fall silent. A Manager that restarted knows no workers and pings none, so
-- its silence starts this again: it used to be forever, and every worker
-- had to be restarted by hand after its Manager.
local function tryRegister()
  if managerAddr and computer.uptime() - managerHeard > MANAGER_SILENT then
    print("[cluster-worker] nothing from the manager for " .. MANAGER_SILENT
      .. " s; registering again")
    managerAddr = nil
  end
  if managerAddr then return end
  sendFrame(nil, {
    op           = "REGISTER",
    rev          = 2,
    hostname     = cfg.hostname,
    capabilities = cfg.capabilities,
  })
end

tryRegister()
local regTimer = event.timer(REGISTER_RETRY, tryRegister, math.huge)

print("[cluster-worker] listening on port " .. workerPort ..
  " (domain=" .. tostring(cfg.domain_id) .. ", host=" .. cfg.hostname .. ")")

-- ============================================================
-- Main loop — stays alive; Ctrl+Alt+C or the process scheduler kills it.
-- ============================================================

while not stopping do
  -- event.pull returns nil on timeout; we just loop and keep the process
  -- alive so the modem_message listener keeps firing.
  if event.pull(1) == "interrupted" then stopping = true end
end

event.ignore("modem_message", handleIncoming)
event.ignore("component_available", cardIn)
if regTimer then event.cancel(regTimer) end
pcall(modem.close, workerPort)
print("[cluster-worker] shut down")
