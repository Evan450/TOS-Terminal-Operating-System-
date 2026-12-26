-- SPDX-License-Identifier: GPL-3.0-or-later
-- Copyright (C) 2026 Discover! Interactive
-- What the Foreman's tests share: the real kernel.fs, crypto and serializer
-- over a disk that behaves as OpenComputers' does (fixture_lan.lua), and a
-- clock the test moves. Not a test itself; test_*.lua files dofile it.
-- cwd: the TOS-Extras root.

local F = {}
local passed, failed = 0, 0

function F.test(name, cond, detail)
  if cond then passed = passed + 1; print("  PASS: " .. name)
  else
    failed = failed + 1
    print("  FAIL: " .. name .. (detail ~= nil and ("  (" .. tostring(detail) .. ")") or ""))
  end
end
function F.done()
  print()
  print(("Results: %d passed, %d failed"):format(passed, failed))
  if failed > 0 then print("SOME TESTS FAILED."); os.exit(1) end
  print("All tests passed.")
end

-- TOS-Dev is beside TOS-Extras here, and around it on the public dev branch.
F.DEV = "../TOS-Dev/"
do
  local f = io.open(F.DEV .. "tos/kernel/serialize.lua", "rb")
  if f then f:close() else F.DEV = "../" end
end
F.PKG = "cluster/foreman/"
package.path = F.DEV .. "tos/?.lua;" .. F.DEV .. "tos/?/init.lua;" .. F.PKG .. "usr/lib/?.lua;" .. package.path

F.clock = 1000                     -- computer.uptime()
F.REAL0 = 1798200000               -- 2026-12-25 12:00:00 UTC
F.GAME0 = 5000000
F.haveReal = true
local computer = {
  uptime = function() return F.clock end,
  freeMemory = function() return 500000 end, totalMemory = function() return 2097152 end,
  pushSignal = function() end, pullSignal = function(t) F.clock = F.clock + (t or 0) end,
}
package.loaded["computer"] = computer
package.loaded["component"] = package.loaded["component"]
  or { list = function() return function() end end, isAvailable = function() return false end }
F.computer = computer

local LAN = dofile(F.DEV .. "usr/lib/tests/fixture_lan.lua")
F.LAN = LAN
F.logged = {}
local function logger(level)
  return function(tag, m) F.logged[#F.logged + 1] = level .. " " .. tostring(tag) .. ": " .. tostring(m) end
end
F.klog = { info = logger("I"), warn = logger("W"), error = logger("E"), debug = function() end }
package.loaded["kernel.log"] = F.klog

F.crypto = require("kernel.crypto")
F.serialize = require("kernel.serialize")

--- Real and game time as TOS knows them.
function F.now()
  local up = F.clock - 1000
  return F.haveReal and F.REAL0 + math.floor(up) or nil, F.GAME0 + math.floor(up * 72)
end
--- As OpenComputers has it: os.time() there is seldom a whole number.
function F.gameTime() return F.GAME0 + (F.clock - 1000) * 72 + 0.4 end

--- A machine's disk, and the kernel's fs over it.
function F.disk(opts)
  local disk = LAN.disk(opts)
  local fs = assert(loadfile(F.DEV .. "tos/kernel/fs.lua"))("kernel.fs")
  fs.init(disk.proxy)
  return disk, fs
end

function F.read(path)
  local f = assert(io.open(path, "rb"))
  local s = f:read("a"); f:close()
  return (s:gsub("\r\n", "\n"))
end

-- ============================================================
-- A cluster: the real api, state, jobs and scheduler. Managers are played.
-- ============================================================

--- `o.run(input, mgr)` -> seconds, output, error: what one assignment does.
function F.cluster(o)
  o = o or {}
  local C = { busy = {}, run = o.run }
  local files = {}
  local memfs = {
    exists = function(p) return files[p] ~= nil end, readFile = function(p) return files[p] end,
    writeFile = function(p, t) files[p] = t; return true end, writeFileAtomic = function(p, t) files[p] = t; return true end,
    remove = function(p) files[p] = nil; return true end, makeDirectory = function() return true end,
    list = function() return {} end, rename = function(a, b) files[b], files[a] = files[a], nil; return true end,
  }
  local loaded = { computer = computer, ["kernel.log"] = F.klog, log = F.klog, ["kernel.fs"] = memfs, filesystem = memfs,
    ["kernel.serialize"] = F.serialize, ["kernel.event"] = { pull = function() end },
    ["cluster.net"] = { sendCancel = function(_, aid) C.busy[aid] = nil end, sendDrain = function() return true end,
      sendAssignment = function(addr, a)
        local secs, outs, errs = C.run(a, C.no[addr])
        C.busy[a.assignment_id] = { ends = F.clock + secs, addr = addr, outs = outs, errs = errs, attempt = a.attempts }
        return true
      end } }
  local env
  env = setmetatable({ package = { loaded = loaded }, require = function(m)
    if loaded[m] == nil then
      local path = m:match("^cluster%.(.*)$")
      if not path then return require(m) end
      loaded[m] = assert(loadfile("cluster/master-skeleton/lib/cluster/" .. path .. ".lua", "t", env))(m)
    end
    return loaded[m]
  end }, { __index = _G })
  C.state, C.jobs, C.scheduler, C.api = env.require("cluster.state"), env.require("cluster.jobs"),
    env.require("cluster.scheduler"), env.require("cluster.api")
  C.jobs.setStore(nil, F.serialize)
  C.no = {}
  function C.bind() C.api.bind(C.state, C.scheduler, C.jobs, { getConfig = function() return { host_thread_budget = 8 } end }) end
  C.bind()
  function C.manager(addr, workers)
    C.state.registerManager(addr, { hostname = addr, worker_count = workers or 2 })
    for _, m in ipairs(C.api.listManagers()) do if m.address == addr then C.no[addr] = m.domain_id end end
    C.beat(addr, workers or 2)
    C.workers = C.workers or {}
    C.workers[addr] = workers or 2
    return C.no[addr]
  end
  function C.beat(addr, workers)
    local busy = 0
    for _, b in pairs(C.busy) do if b.addr == addr then busy = busy + 1 end end
    C.state.updateManagerHeartbeat(addr, { state = "active", workers_active = workers, workers_busy = math.min(busy, workers),
      queue_depth = math.max(0, busy - workers), errors_last_min = 0 })
  end
  --- What clusterd does in one second: send out what waits, take in what is
  --- finished.
  function C.step()
    for aid, b in pairs(C.busy) do
      if F.clock >= b.ends then
        C.busy[aid] = nil
        C.jobs.onResult(aid, { status = b.errs and "failed" or "ok", output_inline = b.outs, errors = b.errs, attempt = b.attempt },
          C.state, b.addr)
      end
    end
    for addr, n in pairs(C.workers or {}) do C.beat(addr, n) end
    for _, a in ipairs(C.jobs.pendingAssignments(C.state)) do
      local addr = C.scheduler.pickDomain(a, C.state._data.managers, { host_thread_budget = 8, uptime = F.clock,
        compute_bound_in_flight = 0 })
      if addr then C.jobs.dispatch(a, addr, C.state, loaded["cluster.net"]); C.beat(addr, C.workers[addr]) end
    end
  end
  return C
end

-- ============================================================
-- A history with a truth known to the test
-- ============================================================

--- `t`: { orders = { { key, a, b, bad }, ... }, speed = { by Manager },
--- crowd, noise, faulty = { [manager] = odds }, plain = true for runs whose
--- time depends on the order alone }. ln(seconds) = a + b ln(size / 1000) +
--- speed + crowd ln(1 + in hand) + noise.
function F.history(n, t, seed)
  math.randomseed(seed or 1)
  local function gauss()
    return math.sqrt(-2 * math.log(1 - math.random())) * math.cos(2 * math.pi * math.random())
  end
  local out = {}
  for i = 1, n do
    local o = t.orders[math.random(#t.orders)]
    local m = math.random(#(t.speed or { 0 }))
    local size = o.b and math.floor(1000 * math.exp(math.random() * 4)) or 0
    local inhand = math.random(0, 3)
    local y = o.a + (o.b or 0) * math.log(math.max(size, 1) / 1000) + (t.speed or { 0 })[m]
      + (t.crowd or 0) * math.log(1 + inhand) + (t.noise or 0.1) * gauss()
    local odds = (o.bad or -20) + ((t.faulty or {})[m] or 0)
    local ok = math.random() > 1 / (1 + math.exp(-odds))
    out[i] = ("%d %s %d %d %d %d %d %.2f %d %d\n"):format(i, o.key, m, math.random(1, 4), size, inhand,
      math.random(0, 23), math.exp(y), ok and 1 or 0, math.max(0, i - 1 - math.random(0, 2)))
  end
  return table.concat(out)
end

--- Play an assignment as a Manager would: run its tasks in the environment a
--- Manager gives them.
function F.runTasks(a)
  local outs, errs = {}, nil
  for i, t in ipairs(a.tasks_inline) do
    local env = { _input = t.input, pause = function() end, error = error, tostring = tostring, tonumber = tonumber,
      ipairs = ipairs, pairs = pairs, type = type, string = string, math = math, table = table }
    local ok, v = pcall(assert(load(t.code, "=task", "t", env)))
    if ok then outs[i] = v else errs = errs or {}; errs[i] = v end
  end
  return outs, errs
end

-- ============================================================
-- The service, as rc.d would start it, and people at its seats
-- ============================================================

--- A Computronics tape drive. Methods are callable tables, and a read gives
--- at most 2048 bytes.
function F.drive(image)
  local d = { data = image or "", pos = 0, ready = image ~= nil, state = "STOPPED", size = 65536 }
  local function method(fn) return setmetatable({}, { __call = function(_, ...) return fn(...) end }) end
  local function at(p) return math.max(0, math.min(p, d.size)) end
  d.proxy = {
    isReady = method(function() return d.ready end),
    getState = method(function() return d.state end),
    getSize = method(function() return d.size end),
    stop = method(function() d.state = "STOPPED"; return true end),
    seek = method(function(n) local was = d.pos; d.pos = at(d.pos + n); return d.pos - was end),
    read = method(function(n)
      n = math.min(n or 1, 2048, d.size - d.pos)
      local s = d.data:sub(d.pos + 1, d.pos + n)
      s = s .. ("\0"):rep(n - #s)
      d.pos = d.pos + n
      return s
    end),
    write = method(function(s)
      d.data = d.data .. ("\0"):rep(d.pos - #d.data)
      d.data = d.data:sub(1, d.pos) .. s .. d.data:sub(d.pos + #s + 1)
      d.pos = d.pos + #s
      return true
    end),
  }
  return d
end

--- The components of a machine with these drives: { [address] = F.drive() }.
function F.components(drives)
  return {
    list = function(kind)
      local list, i = {}, 0
      if kind == "tape_drive" then for a in pairs(drives) do list[#list + 1] = a end end
      table.sort(list)
      return function() i = i + 1; if list[i] then return list[i], kind end end
    end,
    proxy = function(a) return drives[a] and drives[a].proxy end,
    isAvailable = function(k) return k == "tape_drive" and next(drives) ~= nil end,
  }
end

--- Start the real service over a disk. `o`: { disk, fs, cfg = table for
--- /etc/foreman.cfg, api, drives, start = more for core.start }.
function F.service(o)
  o = o or {}
  local M = { drives = o.drives or {}, dead = {}, timers = {}, accounts = o.accounts or {
    root = { tier = 3 }, bob = { tier = 2 }, ann = { tier = 2 } } }
  if o.disk then M.disk, M.fs = o.disk, o.fs else M.disk, M.fs = F.disk() end
  if o.cfg then M.disk.put("/etc/foreman.cfg", F.serialize.encode(o.cfg)) end
  M.ipc = assert(loadfile(F.DEV .. "tos/kernel/ipc.lua"))()
  M.core = assert(loadfile(F.PKG .. "usr/lib/foreman/core.lua"))()
  M.api = o.cluster and o.cluster.api or o.api or { status = function() return {} end,
    recentEvents = function() return {} end, listJobs = function() return {} end, listManagers = function() return {} end }
  local opts = {
    fs = M.fs, serialize = F.serialize, crypto = F.crypto, log = F.klog, ipc = M.ipc, computer = computer,
    api = M.api, component = F.components(M.drives), time = F.gameTime, hostTime = F.now, tz = function() return 0 end,
    proc = { yieldCooperative = function() end },
    event = {
      interval = function(s, fn) M.timers[#M.timers + 1] = { every = s, fn = fn }; return #M.timers end,
      timer = function() return 0 end,
      cancelTimer = function(id) M.timers[id] = false end,
    },
    seat = function() return M.at and M.at.token, M.at and M.at.seat or "no seat" end,
    alive = function(token) return not M.dead[token] end,
    users = { getUser = function(n) return M.accounts[n] end },
    -- M.stopAt: Ctrl+C twice, at the so-manieth pause from now.
    pause = function(s)
      if M.stopAt then M.stopAt = M.stopAt - 1; if M.stopAt <= 0 then return false end end
      M.pass(s); return true
    end,
    spawn = function(_, fn) M.spawned = (M.spawned or 0) + 1; fn(); return 1 end,
    store = function() return o.store end, ai = o.ai or function() end,
  }
  for k, v in pairs(o.start or {}) do opts[k] = v end
  M.started, M.why = M.core.start(opts)

  --- Everything that is due after `s` seconds, as the kernel's timers would.
  function M.pass(s)
    local till = F.clock + s
    while F.clock < till do
      local step = math.min(1, till - F.clock)
      local was = F.clock
      F.clock = F.clock + step
      if o.cluster and math.floor(F.clock) > math.floor(was) then o.cluster.step() end
      for _, t in ipairs(M.timers) do
        if t and math.floor(F.clock / t.every) > math.floor(was / t.every) then t.fn() end
      end
    end
  end

  --- Somebody at a seat: a TOS login. Calls go the way a program's do.
  function M.login(user, tier, seat)
    local who = { user = user, tier = tier, token = user .. "-" .. #F.logged .. tostring({}), seat = seat or "screen 1" }
    function who.call(fn, ...)
      M.at = who
      local res = table.pack(M.ipc.call("foreman", { user = who.user, tier = who.tier }, fn, ...))
      M.at = nil
      return table.unpack(res, 1, res.n)
    end
    --- Run the real `foreman` program. `typed`: what is typed when it asks.
    --- Returns what it printed, and its exit code.
    function who.run(line, typed)
      local out, asked, code = {}, 0, 0
      local args = {}
      for w in line:gmatch("%S+") do args[#args + 1] = w end
      typed = typed or {}
      local env
      local EXIT = {}
      local loaded = {
        ["compat.term"] = { read = function(_, _, _, mask)
          asked = asked + 1
          who.mask = mask
          return typed[asked] and typed[asked] .. "\n" or nil
        end },
        term = { getViewport = function() return who.width or 51, 16 end },
      }
      env = setmetatable({
        ipc = { call = function(name, ...)
          M.at = who
          local res = table.pack(M.ipc.call(name, { user = who.user, tier = who.tier }, ...))
          M.at = nil
          return table.unpack(res, 1, res.n)
        end },
        require = function(m)
          if loaded[m] == nil then
            local f = assert(loadfile(F.PKG .. "usr/lib/" .. m:gsub("%.", "/") .. ".lua", "t", env))
            loaded[m] = f(m)
          end
          return loaded[m]
        end,
        print = function(...) out[#out + 1] = table.concat({ ... }, "\t") end,
        io = { write = function(s) out[#out + 1] = s end, stderr = { write = function(_, s) out[#out + 1] = s end },
               open = function(p, mode)
                 local h, err = M.fs.open(p, mode)
                 if not h then return nil, err end
                 return { read = function() local t = {}; repeat local c = h:read(4096); t[#t + 1] = c until not c; return table.concat(t) end,
                          close = function() return h:close() end }
               end },
        os = setmetatable({ exit = function(c) code = c or 0; error(EXIT, 0) end, sleep = function(s) M.pass(math.max(1, s)) end },
          { __index = os }),
      }, { __index = _G })
      local ok, err = pcall(assert(loadfile(F.PKG .. "usr/bin/foreman.lua", "t", env)), table.unpack(args))
      if not ok and err ~= EXIT then error(err, 0) end
      who.asked = asked
      return table.concat(out, "\n"), code
    end
    return who
  end

  --- The log's entries, newest last.
  function M.log(n) return M.core._internal.ctx().J.read({ n = n or 100 }) end
  function M.last() return M.log(1)[1] end
  return M
end

return F
