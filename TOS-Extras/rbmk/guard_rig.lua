-- SPDX-License-Identifier: GPL-3.0-or-later
-- Copyright (C) 2026 Discover! Interactive
-- ╔══════════════════════════════════════════════════════════════╗
-- ║  A reactor, its controller and the cluster Master, off-box   ║
-- ║                                                              ║
-- ║  Shared by rbmk/test_reactor_guard.lua and                   ║
-- ║  cluster/ai-exec/test_ai_exec_guard.lua. The two machines    ║
-- ║  are two REAL kernel.net instances with real trust tables,   ║
-- ║  and what one modem sends is handed to the other. The        ║
-- ║  controller, the guard and the protocol are the shipped      ║
-- ║  ones. Stand-ins: the modem, the disk, and the console,      ║
-- ║  which behaves as HBM's was read to off its bytecode:        ║
-- ║  callable tables for methods, rods that travel, a string     ║
-- ║  for "there was no such rod", nothing at all for success.    ║
-- ╚══════════════════════════════════════════════════════════════╝

local R = {}

-- Beside TOS-Dev here; a folder inside TOS's own tree on the public dev branch.
for _, c in ipairs({ { "../TOS-Dev/", "" }, { "../../TOS-Dev/", "../" }, { "", "../TOS-Extras/" },
    { "../", "" }, { "../../", "../" }, { "", "TOS-Extras/" } }) do
  local f = io.open(c[1] .. "tos/kernel/net/init.lua", "rb")
  local g = f and io.open(c[2] .. "rbmk/guard_rig.lua", "rb")
  if f then f:close() end
  if g then g:close(); R.TOS, R.EXTRAS = c[1], c[2]; break end
end
assert(R.TOS, "TOS-Dev is not beside TOS-Extras")
R.LIB = R.EXTRAS .. "rbmk/controller-skeleton/"
package.path = R.TOS .. "tos/?.lua;" .. R.TOS .. "tos/?/init.lua;" .. R.LIB .. "usr/lib/?.lua;" .. package.path

R.REACTOR = "aaaa0000-0000-4000-8000-00000000000a"
R.MASTER  = "bbbb0000-0000-4000-8000-00000000000b"
R.OTHER   = "cccc0000-0000-4000-8000-00000000000c"
R.SECRET  = "0123456789abcdefghijklmnopqrstuv"
R.ROD_SPEED = 0.0554                 -- withdrawal per second, controlSpeed 1

local quiet = function() end
_G._TOS = _G._TOS or { version = "test" }

function R.readAll(path)
  local f = assert(io.open(path, "rb")); local d = f:read("a"); f:close(); return d
end

-- ── The clock: rods travel, timers fire, radios deliver ──────────────
R.now = 100
local timers, nextId = {}, 0
local nodes = {}

package.loaded["computer"] = { uptime = function() return R.now end, beep = quiet,
  freeMemory = function() return 1e6 end, totalMemory = function() return 2e6 end }

--- Hand on everything in every outbox until nothing is left. A node whose
--- radio is `off` neither sends nor hears.
function R.pump()
  for _ = 1, 50 do
    local moved = false
    for _, n in pairs(nodes) do
      while #n.out > 0 do
        local m = table.remove(n.out, 1)
        moved = true
        for _, to in pairs(nodes) do
          if to ~= n and not n.off and not to.off and (m.to == to.addr or m.to == "*") then
            if R.onAir then R.onAir(n, to, m.data) end
            to.net.handleIncoming(n.addr, 42, 1, m.data)
          end
        end
      end
    end
    if not moved then return end
  end
end

local function step(dt)
  R.now = R.now + dt
  R.reactor.travel(dt)
  local due = {}
  for id, t in pairs(timers) do if R.now >= t.at - 1e-9 then due[#due + 1] = id end end
  table.sort(due)
  for _, id in ipairs(due) do
    local t = timers[id]
    if t then
      if t.every then t.at = R.now + t.every else timers[id] = nil end
      t.fn()
    end
  end
  R.pump()
end
--- Let `sec` seconds pass, a quarter at a time.
function R.pass(sec) for _ = 1, math.floor(sec * 4 + 0.5) do step(0.25) end end

R.event = {
  interval = function(every, fn) nextId = nextId + 1; timers[nextId] = { at = R.now + every, every = every, fn = fn }; return nextId end,
  timer = function(after, fn) nextId = nextId + 1; timers[nextId] = { at = R.now + after, fn = fn }; return nextId end,
  cancelTimer = function(id) local had = timers[id] ~= nil; timers[id] = nil; return had end,
  on = function() return 0 end, off = quiet,
  pull = function() step(0.05) end,
}
package.loaded["kernel.event"] = R.event
--- Lose every timer, the way a service started from a shell does when the
--- person who started it logs out.
function R.loseTimers() for id in pairs(timers) do timers[id] = nil end end

-- ── The log, the disk ────────────────────────────────────────────────
R.logged = {}
local function logger(lvl) return function(_, m) R.logged[#R.logged + 1] = lvl .. " " .. tostring(m) end end
R.log = { info = logger("info"), warn = logger("warn"), error = logger("error"), debug = quiet }
package.loaded["kernel.log"] = R.log
function R.said(pattern)
  for _, l in ipairs(R.logged) do if l:find(pattern, 1, true) then return l end end
end
function R.count(pattern)
  local n = 0
  for _, l in ipairs(R.logged) do if l:find(pattern, 1, true) then n = n + 1 end end
  return n
end

R.files = {}
R.fs = setmetatable({
  exists = function(p) return R.files[p] ~= nil end,
  readFile = function(p) return R.files[p] end,
  writeFile = function(p, d) R.files[p] = d; return true end,
  writeFileAtomic = function(p, d) return R.fs.writeFile(p, d) end,
  remove = function(p) R.files[p] = nil; return true end,
}, { __index = function() return function() return true end end })
package.loaded["kernel.fs"] = R.fs

-- ── The reactor and its console ──────────────────────────────────────
local reactor = { rods = {}, az5 = 0, calls = {} }
R.reactor = reactor
function reactor.reset()
  reactor.hull, reactor.melt, reactor.az5, reactor.gone, reactor.deaf = 400, 50, 0, false, nil
  reactor.stuck, reactor.bad = false, {}     -- rods without power; "x,y" of channels that raise
  reactor.calls = {}
  reactor.rods = {
    { x = 5, y = 5, color = 1, at = 0.30, target = 0.30 }, { x = 9, y = 5, color = 1, at = 0.30, target = 0.30 },
    { x = 5, y = 9, color = 3, at = 0.60, target = 0.60 }, { x = 9, y = 9, color = -1, at = 0.80, target = 0.80 },
    { x = 7, y = 7, color = -1, at = 0.50, target = 0.50, auto = true },
  }
end
reactor.reset()
function reactor.travel(dt)
  if reactor.stuck then return end
  for _, r in ipairs(reactor.rods) do
    local d = r.target - r.at
    local most = (r.speed or R.ROD_SPEED) * dt
    r.at = math.abs(d) <= most and r.target or r.at + (d > 0 and most or -most)
  end
end
--- Set rods of `color` (nil: all of them) standing still at `level`.
function reactor.put(color, level)
  for _, r in ipairs(reactor.rods) do
    if not r.auto and (color == nil or r.color == color) then r.at, r.target = level, level end
  end
end
--- Where the rods of `color` have been told to go: a list.
function reactor.targets(color)
  local t = {}
  for _, r in ipairs(reactor.rods) do if not r.auto and (color == nil or r.color == color) then t[#t + 1] = r.target end end
  return t
end
local function drive(match, level)
  local hit = false
  for _, r in ipairs(reactor.rods) do
    if not r.auto and match(r) then r.target = math.min(1, math.max(0, level)); hit = true end
  end
  if hit then return end                 -- success is an EMPTY result
  return "No control rods found"
end
--- A component method as OpenComputers makes one: a callable table.
local function method(name, fn)
  return setmetatable({}, { __call = function(_, ...)
    if reactor.gone then error("no such component", 0) end
    reactor.calls[name] = (reactor.calls[name] or 0) + 1
    if reactor.deaf and reactor.deaf[name] then return reactor.deaf[name] end
    return fn(...)
  end, __tostring = function() return "function: " .. name end })
end
local console = {
  getColumnData = method("getColumnData", function(x, y)
    if reactor.bad[x .. "," .. y] then error("this channel does not answer", 0) end
    if x == 6 and y == 5 then
      return { type = "FUEL", hullTemp = reactor.hull, coreTemp = reactor.melt * 20, coreMaxTemp = 2000,
               fluxQuantity = 100, enrichment = 0.5 }
    end
    for _, r in ipairs(reactor.rods) do
      if r.x == x and r.y == y then
        return { type = r.auto and "CONTROL_AUTO" or "CONTROL", hullTemp = reactor.hull - 20, level = r.at, color = r.color }
      end
    end
  end),
  getRBMKPos = method("getRBMKPos", function() return { rbmkCenterX = 0, rbmkCenterY = 64, rbmkCenterZ = 0 } end),
  pressAZ5 = method("pressAZ5", function() reactor.az5 = reactor.az5 + 1; return drive(function() return true end, 0) end),
  setLevel = method("setLevel", function(l) return drive(function() return true end, l) end),
  setColorLevel = method("setColorLevel", function(c, l)
    if c < 0 or c > 4 then return "Color " .. c .. " is out of range [0, 4]" end
    return drive(function(r) return r.color == c end, l)
  end),
}
R.console = console
local CONSOLE = "c0c0c0c0-0000-4000-8000-0000000000c0"
R.CONSOLE = CONSOLE
local COMPONENTS = { [CONSOLE] = { "rbmk_console", console },
  ["d0d0d0d0-0000-4000-8000-0000000000d0"] = { "modem", { broadcast = method("broadcast", function(_, ...)
    R.lastFrame = table.pack(...); return true
  end) } } }
--- What the other screens were last sent, as they read it.
function R.frame()
  local f = R.lastFrame
  return f and require("rbmk.core").decodeWire(table.unpack(f, 1, f.n))
end
R.COMPONENTS, R.method = COMPONENTS, method
local function hardware()
  return {
    list = function(filter)
      local keys, i = {}, 0
      for a, c in pairs(COMPONENTS) do if not filter or c[1] == filter then keys[#keys + 1] = a end end
      table.sort(keys)
      return function() i = i + 1; if keys[i] then return keys[i], COMPONENTS[keys[i]][1] end end
    end,
    proxy = function(a) return COMPONENTS[a] and COMPONENTS[a][2] end,
    methods = function(a)
      local m = {}
      for k in pairs(COMPONENTS[a] and COMPONENTS[a][2] or {}) do m[k] = true end   -- name -> direct, as OC answers
      return m
    end,
  }
end

-- ── A machine on the network: a real kernel.net over a fake modem ────
function R.node(addr)
  local out, files = {}, {}
  package.loaded["component"] = {
    list = function(t)
      local done = t ~= "modem"
      return function() if done then return nil end; done = true; return addr, "modem" end
    end,
    proxy = function() return {
      open = quiet, isWireless = function() return false end,
      send = function(to, _, data) out[#out + 1] = { to = to, data = data }; return true end,
      broadcast = function(_, data) out[#out + 1] = { to = "*", data = data }; return true end,
    } end,
  }
  for _, m in ipairs({ "kernel.net.trust", "kernel.net.meshctl", "kernel.net.mesh" }) do package.loaded[m] = nil end
  local net = dofile(R.TOS .. "tos/kernel/net/init.lua")
  net.init({
    log = { info = quiet, debug = quiet, error = quiet, warn = quiet },
    config = { get = function() return nil end, deviceType = function() return "computer" end },
    event = { on = quiet, pull = R.event.pull },
    fs = setmetatable({ exists = function(p) return files[p] ~= nil end, readFile = function(p) return files[p] end,
      writeFile = function(p, c) files[p] = c; return true end }, { __index = function() return function() return true end end }),
  })
  -- Listeners by id, so that a "reboot" can take them all with it.
  local heard, on = {}, net.on
  net.on = function(t, cb) local id = on(t, cb); heard[#heard + 1] = { t, id }; return id end
  local n = { net = net, out = out, addr = addr, deafen = function()
    for i = #heard, 1, -1 do net.off(heard[i][1], heard[i][2]); heard[i] = nil end
  end }
  nodes[addr] = n
  package.loaded["component"] = hardware()
  return n
end
--- What `net trust <addr> full` on both leaves behind.
function R.trust(a, b, secret)
  for _, pr in ipairs({ { a, b.addr }, { b, a.addr } }) do
    local t = pr[1].net.getTrust()
    assert(t.setLevel("root", pr[2], t.LEVEL.TRUSTED, 3))
    if secret ~= false then assert(t.setSecret("root", pr[2], secret or R.SECRET, 3)) end
    for i = #pr[1].out, 1, -1 do pr[1].out[i] = nil end
  end
end

-- ── The software on the reactor's machine ────────────────────────────
R.files["/etc/rbmk.cfg"] = [[return { name = "test", pollInterval = 1, limits = { tempWarn = 800, tempScram = 1000 } }]]
--- The guard's config as an operator would have filled it in.
function R.guardCfg(over)
  local c = { master = '"' .. R.MASTER .. '"', rods = 1, level_min = 0, level_max = 0.8, level_rate = 0.05,
    raise_interval = 10, setpoint_ttl = 30, safe_level = 0.10, hold_max = 1800, ai_enabled = "true", announce = "false" }
  for k, v in pairs(over or {}) do c[k] = v end
  local t = {}
  for k, v in pairs(c) do if v ~= "nil" then t[#t + 1] = k .. " = " .. tostring(v) end end
  R.files["/etc/reactor-guard.cfg"] = "return { " .. table.concat(t, ", ") .. " }"
end
--- What a setpoint has to carry: the guard gives it out with every status.
--- For a test that plays the Master and does not want to ask first.
function R.ticket()
  local g = package.loaded["reactor-guard"]
  return g and g.status().ticket
end
--- Fresh modules, as after a reboot of the reactor's machine.
function R.bootReactor()
  R.loseTimers()
  if nodes[R.REACTOR] then nodes[R.REACTOR].deafen() end
  for _, m in ipairs({ "rbmk.core", "rbmk.guard", "rbmk.skala", "rbmk-cmd", "rbmk-controld", "reactor-guard" }) do
    package.loaded[m] = nil
  end
  package.loaded["component"] = hardware()
  R.cmd = require("rbmk-cmd")
  R.controld = require("rbmk-controld")
  return R.controld
end

return R
