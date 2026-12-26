-- ╔══════════════════════════════════════════════════════════════════╗
-- ║  Test fixture: several TOS machines on one network                ║
-- ║                                                                    ║
-- ║  Every machine gets its OWN copy of the real kernel.net, .event,   ║
-- ║  .fs, .crypto and whatever else is required on it. Only hardware   ║
-- ║  is faked: the modem, the disk and the clock. Each behaves as      ║
-- ║  OpenComputers' does, including the parts that keep catching TOS:  ║
-- ║    - a component's methods are callable tables, not functions;     ║
-- ║    - one disk read returns at most 2048 bytes, whatever was asked; ║
-- ║    - a full disk answers nil, "not enough space", and open("w")    ║
-- ║      has already emptied the file by then;                         ║
-- ║    - the modem refuses a packet over 8192 bytes.                   ║
-- ║                                                                    ║
-- ║  A machine's kernel runs in one coroutine and yields only in       ║
-- ║  pullSignal, so two machines can wait for each other, as they do   ║
-- ║  in a world. Not a test: test_*.lua files dofile it.               ║
-- ╚══════════════════════════════════════════════════════════════════╝

local LAN = {}
LAN.MAX_PACKET = 8192
LAN.MAX_READ   = 2048
local TURN = 0.05

--- A component method: callable, and type() says "table".
local function method(fn)
  return setmetatable({}, { __call = function(_, ...) return fn(...) end })
end

--- An OpenComputers managed disk. `files` is path -> contents.
function LAN.disk(opts)
  opts = opts or {}
  local d = { files = {}, dirs = { [""] = true }, capacity = opts.capacity or 1e9, handles = {} }
  local function clean(p)
    local parts = {}
    for seg in tostring(p):gmatch("[^/]+") do parts[#parts + 1] = seg end
    return #parts == 0 and "" or "/" .. table.concat(parts, "/")
  end
  local function parent(p) return p:match("^(.*)/[^/]+$") or "" end
  function d.put(p, data)
    p = clean(p)
    local at = parent(p)
    while at ~= "" do d.dirs[at] = true; at = parent(at) end
    d.files[p] = data
  end
  function d.mkdir(p) p = clean(p); while p ~= "" do d.dirs[p] = true; p = parent(p) end end
  local function used()
    local n = 0
    for _, v in pairs(d.files) do n = n + #v end
    return n
  end
  for p, data in pairs(opts.files or {}) do d.put(p, data) end

  local next_h = 0
  local m = {}
  function m.exists(p) p = clean(p); return d.files[p] ~= nil or d.dirs[p] == true end
  function m.isDirectory(p) return d.dirs[clean(p)] == true end
  function m.size(p) return #(d.files[clean(p)] or "") end
  function m.lastModified() return 1790000000000 end
  function m.spaceTotal() return d.capacity end
  function m.spaceUsed() return used() end
  function m.isReadOnly() return false end
  function m.getLabel() return opts.label or "disk" end
  function m.list(p)
    p = clean(p)
    if not d.dirs[p] then return nil, "no such file or directory: " .. p end
    local out = {}
    for f in pairs(d.files) do if parent(f) == p then out[#out + 1] = f:match("[^/]+$") end end
    for f in pairs(d.dirs) do
      if f ~= "" and parent(f) == p then out[#out + 1] = f:match("[^/]+$") .. "/" end
    end
    return out
  end
  function m.makeDirectory(p)
    p = clean(p)
    if d.dirs[p] or d.files[p] or not d.dirs[parent(p)] then return false end
    d.dirs[p] = true
    return true
  end
  function m.remove(p)
    p = clean(p)
    if not m.exists(p) then return false end
    for _, t in ipairs({ d.files, d.dirs }) do
      for k in pairs(t) do
        if k == p or k:sub(1, #p + 1) == p .. "/" then t[k] = nil end
      end
    end
    return true
  end
  function m.rename(a, b)
    a, b = clean(a), clean(b)
    if d.files[a] then d.files[b], d.files[a] = d.files[a], nil; return true end
    if not d.dirs[a] then return false end
    for _, t in ipairs({ d.files, d.dirs }) do
      local moved = {}
      for k, v in pairs(t) do
        if k == a or k:sub(1, #a + 1) == a .. "/" then moved[b .. k:sub(#a + 1)] = v; t[k] = nil end
      end
      for k, v in pairs(moved) do t[k] = v end
    end
    return true
  end
  function m.open(p, mode)
    p, mode = clean(p), (mode or "r"):sub(1, 1)
    if mode == "r" and not d.files[p] then return nil, p end
    if mode ~= "r" and (d.dirs[p] or not d.dirs[parent(p)]) then return nil, p end
    if mode == "w" then d.files[p] = "" end
    d.files[p] = d.files[p] or ""
    next_h = next_h + 1
    d.handles[next_h] = { path = p, mode = mode, pos = mode == "a" and #d.files[p] or 0 }
    return next_h
  end
  function m.read(h, n)
    local st = d.handles[h]
    if not st then return nil, "bad file descriptor" end
    local s = d.files[st.path]:sub(st.pos + 1, st.pos + math.min(n, LAN.MAX_READ))
    if s == "" then return nil end
    st.pos = st.pos + #s
    return s
  end
  function m.write(h, data)
    local st = d.handles[h]
    if not st or st.mode == "r" then return nil, "bad file descriptor" end
    if used() + #data > d.capacity then return nil, "not enough space" end
    local s = d.files[st.path]
    d.files[st.path] = s:sub(1, st.pos) .. data .. s:sub(st.pos + #data + 1)
    st.pos = st.pos + #data
    return true
  end
  function m.seek(h, whence, off)
    local st = d.handles[h]
    if not st then return nil, "bad file descriptor" end
    local base = whence == "cur" and st.pos or whence == "end" and #d.files[st.path] or 0
    st.pos = math.max(0, base + (off or 0))
    return st.pos
  end
  function m.close(h) d.handles[h] = nil end
  d.proxy = { address = opts.address or "disk-0000" }
  for name, fn in pairs(m) do d.proxy[name] = method(fn) end
  return d
end

local lan_mt = {}
lan_mt.__index = lan_mt

--- `opts.paths`: extra "dir/%s.lua" module templates, for add-ons.
function LAN.new(opts)
  opts = opts or {}
  local paths = { "tos/%s.lua", "tos/%s/init.lua" }
  for _, p in ipairs(opts.paths or {}) do paths[#paths + 1] = p end
  return setmetatable({ clock = 1000, nodes = {}, paths = paths, inRelay = {}, relayed = 0 }, lan_mt)
end

-- What this machine's modem puts on the air. `lan.filter(from, to, data)`
-- returning false loses the packet. `lan.relay` = seconds puts a relay in
-- between: it passes one packet on each time that long, 0.25 without upgrades,
-- and has room for 20.
local function transmit(lan, from, to, port, data)
  if #data + 2 > LAN.MAX_PACKET then       -- 2 a value: OC's Packet.size
    from.tooBig = (from.tooBig or 0) + 1
    error("packet too big (max " .. LAN.MAX_PACKET .. ")", 0)
  end
  if lan.filter and lan.filter(from, to, data) == false then return true end
  local function arrive()
    for _, n in ipairs(lan.nodes) do
      -- A card hears only the ports that were opened on IT: a new one, none.
      if n ~= from and n.up and (to == "*" or n.addr == to) and (n.ports == nil or n.ports[port]) then
        n.queue[#n.queue + 1] = { "modem_message", n.addr, from.addr, port, 1, data }
      end
    end
  end
  if not lan.relay then arrive()
  elseif #lan.inRelay < 20 then table.insert(lan.inRelay, arrive) end
  return true
end

-- Give machine `n` a slot with a network card in it, and pullCard() and
-- putCard(). `fit(card)` tells its component module what is in, and the
-- machine gets the signals `kinds` for it.
local function cardSlot(lan, n, addr, kinds, fit)
  local card
  function n:putCard(a)
    local mine, ports = { address = a or addr }, {}
    for k, fn in pairs({
      open = function(p) if ports[p] then return false end ports[p] = true return true end,
      close = function(p) if p then ports[p] = nil else for q in pairs(ports) do ports[q] = nil end end return true end,
      isOpen = function(p) return ports[p] == true end, isWireless = function() return false end,
      maxPacketSize = function() return LAN.MAX_PACKET end,
      send = function(to, port, data) return transmit(lan, n, to, port, data) end,
      broadcast = function(port, data) return transmit(lan, n, "*", port, data) end,
    }) do
      mine[k] = method(function(...)
        if card ~= mine then error("no such component", 0) end
        return fn(...)
      end)
    end
    card, n.addr, n.ports = mine, mine.address, ports
    fit(mine)
    n.queue[#n.queue + 1] = kinds.added(mine)
  end
  function n:pullCard()
    local was = card
    card, n.ports = nil, {}
    fit(nil)
    n.queue[#n.queue + 1] = kinds.removed(was)
  end
  n:putCard(addr)
  n.queue = {}
end

--- Add a machine. `opts.disk` is a LAN.disk (made if absent), `opts.loaded`
--- extra modules, `opts.config` tos.cfg values. `n:pullCard()` takes its
--- network card out, `n:putCard([address])` puts it, or another one, in.
function lan_mt:node(name, addr, opts)
  opts = opts or {}
  local lan = self
  local n = { name = name, addr = addr, queue = {}, procs = {}, logs = {}, up = true,
    booted = lan.clock, disk = opts.disk or LAN.disk() }
  local loaded, env = {}, nil
  n.loaded = loaded

  local function req(m)
    if loaded[m] ~= nil then return loaded[m] end
    for _, tpl in ipairs(lan.paths) do
      local f = tpl:format((m:gsub("%.", "/")))
      local h = io.open(f, "rb")
      if h then
        local src = h:read("*a"); h:close()
        local res = assert(load(src, "=" .. f, "t", env))(m)
        if loaded[m] == nil then loaded[m] = res == nil and true or res end
        return loaded[m]
      end
    end
    error("module '" .. m .. "' not found", 2)
  end
  n.require = req
  n.tos = { version = "test" }
  env = setmetatable({ require = req, package = { loaded = loaded, path = "" }, _TOS = n.tos,
    print = opts.print }, { __index = _G })
  env._G = env
  n.env = env

  loaded["computer"] = {
    uptime = function() return lan.clock - n.booted end,
    freeMemory = function() return n.freeMemory or 1e6 end,
    totalMemory = function() return 2e6 end,
    address = function() return "computer-" .. addr end,
    pushSignal = function(...) n.queue[#n.queue + 1] = { ... } end,
    pullSignal = function(t)
      local deadline = lan.clock + (t or math.huge)
      n.woke = lan.clock                -- asking lets go of the machine
      while true do
        local sig = table.remove(n.queue, 1)
        if sig then return table.unpack(sig) end
        -- Time passes in any wait, one of 0 included: it takes a tick of the
        -- server. One that returned at once had its caller ask again for ever.
        coroutine.yield()
        if #n.queue == 0 and lan.clock >= deadline then return nil end
      end
    end,
  }
  local card
  loaded["component"] = {
    list = function(kind)
      local done = kind ~= "modem" or not card
      return function() if not done then done = true; return card.address, "modem" end end
    end,
    proxy = function(a)
      if card and a == card.address then return card end
      return a == n.disk.proxy.address and n.disk.proxy or nil, "no such component"
    end,
    isAvailable = function(kind) return kind == "modem" and card ~= nil end,
  }
  cardSlot(lan, n, addr, {
    added = function(c) return { "component_added", c.address, "modem" } end,
    removed = function(c) return { "component_removed", c.address, "modem" } end,
  }, function(c) card, loaded["component"].modem = c, c end)
  local function logger(level)
    return function(tag, msg)
      n.logs[#n.logs + 1] = level .. " " .. tostring(tag) .. ": " .. tostring(msg)
    end
  end
  loaded["kernel.log"] = { info = logger("I"), warn = logger("W"), error = logger("E"),
    debug = function() end }
  -- Just enough scheduler to say whether we are inside a process.
  loaded["kernel.process"] = {
    inProcess = function() return n.current ~= nil end,
    current = function() return nil end,
    yieldCooperative = function() end,
  }
  for k, v in pairs(opts.loaded or {}) do loaded[k] = v end

  n.event = req("kernel.event")
  loaded["event"] = loaded["event"] or n.event
  n.fs = req("kernel.fs")
  n.fs.init(n.disk.proxy)
  loaded["filesystem"] = loaded["filesystem"] or n.fs
  n.net = req("kernel.net")
  local cfg = opts.config or {}
  n.net.init({ log = loaded["kernel.log"], event = n.event, fs = n.fs,
    config = { get = function(k) return cfg[k] end, deviceType = function() return "computer" end } })
  n.tos.net, n.tos.fs, n.tos.logObj, n.tos.event = n.net, n.fs, loaded["kernel.log"], n.event

  n.main = coroutine.create(function()
    while true do
      n.event.pull(TURN)
      for i = #n.procs, 1, -1 do
        local p = n.procs[i]
        n.current = p
        local res = table.pack(coroutine.resume(p.co))
        n.current = nil
        if coroutine.status(p.co) == "dead" then
          p.done, p.ok, p.res = true, res[1], res
          table.remove(n.procs, i)
        end
      end
    end
  end)
  lan.nodes[#lan.nodes + 1] = n
  return n
end

-- OpenOS's serialization library, as OpenComputers ships it (1.8): the same
-- refusals and the same reading back, which is a load().
local openosSerialization = {}
function openosSerialization.serialize(value)
  local seen, out = {}, {}
  local function put(v)
    local t = type(v)
    if t == "number" then
      out[#out + 1] = v ~= v and "0/0" or v == math.huge and "math.huge"
        or v == -math.huge and "-math.huge" or tostring(v)
    elseif t == "string" then out[#out + 1] = (string.format("%q", v):gsub("\\\n", "\\n"))
    elseif t == "nil" or t == "boolean" then out[#out + 1] = tostring(v)
    elseif t == "table" then
      if seen[v] then error("tables with cycles are not supported") end
      seen[v] = true
      out[#out + 1] = "{"
      local i, first = 1, true
      for k, x in pairs(v) do
        if not first then out[#out + 1] = "," end
        first = false
        if type(k) == "number" and k == i then i = i + 1
        elseif type(k) == "string" and k:match("^[%a_][%w_]*$") and load("return {" .. k .. "=1}") then
          out[#out + 1] = k .. "="
        else out[#out + 1] = "["; put(k); out[#out + 1] = "]=" end
        put(x)
      end
      seen[v] = nil
      out[#out + 1] = "}"
    else error("unsupported type: " .. t) end
  end
  put(value)
  return table.concat(out)
end
function openosSerialization.unserialize(data)
  local fn, why = load("return " .. data, "=data", nil, { math = { huge = math.huge } })
  if not fn then return nil, why end
  local ok, res = pcall(fn)
  if not ok then return nil, res end
  return res
end

--- An OpenOS machine running the program at `path` with `cfg` as the text of
--- its one config file. Its event loop is OpenOS's in what matters here: a
--- listener or a timer runs inside event.pull, nothing else runs while it
--- does, and it may pull again itself. `debug` has no sethook, as on every
--- OpenComputers machine.
--- `edit(source)` may change the program first, to stand in for an older one.
function lan_mt:openos(name, addr, path, cfg, edit)
  local lan = self
  local n = { name = name, addr = addr, queue = {}, up = true, prints = {}, booted = lan.clock }
  local listeners, timers, nextTimer = {}, {}, 0
  local parts = {}
  function parts.isAvailable(t) return t == "modem" and parts.modem ~= nil end
  -- As OpenOS tells it: the primary card is there, or is not.
  cardSlot(lan, n, addr, {
    added = function() return { "component_available", "modem" } end,
    removed = function() return { "component_unavailable", "modem" } end,
  }, function(c) parts.modem = c end)
  local mods = {
    component = parts,
    computer = { uptime = function() return lan.clock - n.booted end,
                 address = function() return "computer-" .. addr end },
    filesystem = { exists = function() return cfg ~= nil end },
    serialization = openosSerialization,
    event = {
      listen = function(ev, cb) listeners[#listeners + 1] = { ev, cb } return true end,
      ignore = function() return true end,
      cancel = function(id) timers[id] = nil return true end,
      timer = function(every, cb, times)
        nextTimer = nextTimer + 1
        timers[nextTimer] = { every = every, at = lan.clock + every, cb = cb, left = times or 1 }
        return nextTimer
      end,
      pull = function(timeout)
        local till, rested = lan.clock + (timeout or math.huge), false
        while true do
          for id, t in pairs({ table.unpack(timers, 1, nextTimer) }) do
            if lan.clock >= t.at then
              t.at, t.left = lan.clock + t.every, t.left - 1
              if t.left <= 0 then timers[id] = nil end
              t.cb()
            end
          end
          local sig = table.remove(n.queue, 1)
          if sig then
            for _, l in ipairs({ table.unpack(listeners) }) do
              if l[1] == sig[1] then l[2](table.unpack(sig)) end
            end
            return table.unpack(sig)
          end
          if rested and lan.clock >= till then return nil end
          rested = true
          coroutine.yield()
        end
      end,
    },
  }
  local env = setmetatable({
    require = function(m) return mods[m] or error("module '" .. m .. "' not found", 2) end,
    debug = { traceback = debug.traceback, getinfo = debug.getinfo },
    print = function(...) n.prints[#n.prints + 1] = table.concat({ ... }, " ") end,
    io = { open = function() return { read = function() return cfg end, close = function() end } end,
           stderr = { write = function(_, s) n.prints[#n.prints + 1] = s end } },
  }, { __index = _G })
  env._G = env
  local h = assert(io.open(path, "rb"))
  local src = h:read("*a"); h:close()
  if edit then src = edit(src) end
  n.main = coroutine.create(assert(load(src, "=" .. path, "t", env)))
  function n:turn()
    if coroutine.status(self.main) ~= "dead" then
      lan.running, self.woke = self, lan.clock
      assert(coroutine.resume(self.main))
    end
  end
  n:turn()
  lan.nodes[#lan.nodes + 1] = n
  return n
end

--- A machine that is not TOS. `obj` needs addr, queue, and turn().
function lan_mt:add(obj)
  obj.up = obj.up ~= false
  self.nodes[#self.nodes + 1] = obj
  return obj
end
function lan_mt:transmit(from, to, port, data) return transmit(self, from, to, port, data) end

--- Give two machines a shared secret at TRUSTED, as pairing would.
function lan_mt:trust(a, b, secret)
  for _, p in ipairs({ { a, b }, { b, a } }) do
    local t = p[1].net.getTrust()
    assert(t.setLevel("root", p[2].addr, t.LEVEL.TRUSTED, 3))
    assert(t.setSecret("root", p[2].addr, secret or "0123456789abcdefghijklmnopqrstuv", 3))
  end
  self:run(0.5)
end

local function turn(lan, dt)
  lan.clock = lan.clock + dt
  if lan.inRelay[1] and lan.clock >= lan.relayed + (lan.relay or 0) then
    lan.relayed = lan.clock
    table.remove(lan.inRelay, 1)()
  end
  for _, n in ipairs({ table.unpack(lan.nodes) }) do
    if n.up and n.turn then n:turn()
    elseif n.up then
      -- once for the clock, then for as long as signals keep arriving
      for _ = 1, 40 do
        lan.running, n.woke = n, lan.clock
        local ok, err = coroutine.resume(n.main)
        if not ok then error(n.name .. ": " .. tostring(err), 0) end
        if #n.queue == 0 then break end
      end
    end
  end
end

--- `seconds` of work by the machine that is running, with no pause in it.
--- OpenComputers allows 5 of them, and then every instruction raises, but for
--- half a second to clean up in.
function lan_mt:work(seconds)
  local n = self.running
  self.clock = self.clock + seconds
  local over = self.clock - n.woke - 5
  if over > 0 then
    if n.hit == n.woke and over > 0.5 then n.lost = true end
    n.hit = n.woke
    error(setmetatable({}, { __tostring = function() return "too long without yielding" end }), 0)
  end
end

--- Let `seconds` pass, in steps of `dt`.
function lan_mt:run(seconds, dt)
  local stop = self.clock + seconds
  while self.clock < stop do turn(self, dt or TURN) end
end

--- Start `fn` as a process on machine `n`.
function lan_mt:spawn(n, fn)
  local p = { co = coroutine.create(fn) }
  table.insert(n.procs, 1, p)
  return p
end

--- Wait for processes to end (at most `limit` seconds). True if they did.
function lan_mt:join(procs, limit, dt)
  local stop = self.clock + (limit or 600)
  while self.clock < stop do
    local all = true
    for _, p in ipairs(procs) do all = all and p.done == true end
    if all then return true end
    turn(self, dt or TURN)
  end
  return false
end

--- Run `fn` as a process on `n` and return what it returned. Raises what it
--- raised, and raises if it is still going after `limit` seconds.
function lan_mt:call(n, fn, limit)
  local p = self:spawn(n, fn)
  if not self:join({ p }, limit) then error(n.name .. ": still running", 2) end
  if not p.ok then error(p.res[2], 0) end
  return table.unpack(p.res, 2, p.res.n)
end

--- Power `n` off for `off` seconds and on again: same disk, fresh modules,
--- its clock back at zero. Returns the new node.
function lan_mt:reboot(n, off, opts)
  for i, x in ipairs(self.nodes) do if x == n then table.remove(self.nodes, i); break end end
  self:run(off or 5, 0.25)
  opts = opts or {}
  opts.disk = n.disk
  return self:node(n.name, n.addr, opts)
end

return LAN
