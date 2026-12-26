-- SPDX-License-Identifier: GPL-3.0-or-later
-- Copyright (C) 2026 Discover! Interactive
-- ╔══════════════════════════════════════════════════════════════╗
-- ║  rig — a TOS machine for the add-on tests                    ║
-- ║                                                              ║
-- ║  The REAL kernel.fs, users, securefs, sandbox and pkg over   ║
-- ║  fake HARDWARE only: a disk with a capacity, a screen and a  ║
-- ║  keyboard. An add-on is installed by pkg.install from its    ║
-- ║  source directory and run through pkg.getCommand, so a test  ║
-- ║  sees what the sandbox really hands it -- not a stand-in fs  ║
-- ║  with an API the real one lacks.                             ║
-- ║                                                              ║
-- ║  The disk behaves as OpenComputers' does where it matters:   ║
-- ║  a write that does not fit answers nil and a reason, every   ║
-- ║  file and directory costs 512 bytes, rename will not replace ║
-- ║  a file, and methods are callable TABLES, not functions.     ║
-- ╚══════════════════════════════════════════════════════════════╝
-- local rig = dofile(ROOT .. "build/rig.lua")(ROOT)     ROOT: TOS-Extras/
-- local m = rig.machine({ cap = 1e6 })
-- m.install("modules/write"); m.keys("hello", "^s", "^q"); m.run("write", "/home/a.txt")

return function(ROOT)
local rig = {}

--- A component method, as a real proxy holds one.
function rig.method(f)
  return setmetatable({}, { __call = function(_, ...) return f(...) end })
end
local method = rig.method

local function clean(p)
  p = "/" .. tostring(p or ""):gsub("^/+", ""):gsub("/+$", "")
  return p
end
local function parentOf(p) local d = p:match("^(.*)/[^/]+$"); return (not d or d == "") and "/" or d end

--- A filesystem component. `d.files` / `d.dirs` are the bytes; `d.cap` may
--- be changed at any time.
function rig.disk(cap, address)
  local d = { files = {}, dirs = { ["/"] = true }, cap = cap or 4 * 1024 * 1024,
              address = address or "d15c0000-0000-4000-8000-000000000001", type = "filesystem" }
  local files, dirs, handles, nextH = d.files, d.dirs, {}, 1
  function d.used()
    local n = 0
    for _, v in pairs(files) do n = n + #v + 512 end
    for k in pairs(dirs) do if k ~= "/" then n = n + 512 end end
    return n
  end
  local function def(name, f) d[name] = method(f) end
  def("exists", function(p) p = clean(p); return files[p] ~= nil or dirs[p] == true end)
  def("isDirectory", function(p) return dirs[clean(p)] == true end)
  def("size", function(p) return #(files[clean(p)] or "") end)
  def("lastModified", function() return 0 end)
  def("spaceTotal", function() return d.cap end)
  def("spaceUsed", function() return d.used() end)
  def("isReadOnly", function() return d.readOnly == true end)
  def("getLabel", function() return d.label end)
  def("list", function(p)
    p = clean(p)
    if not dirs[p] then return nil, "no such file or directory" end
    local pre, out = p == "/" and "/" or p .. "/", {}
    for f in pairs(files) do
      if parentOf(f) == p then out[#out + 1] = f:sub(#pre + 1) end
    end
    for k in pairs(dirs) do
      if k ~= "/" and parentOf(k) == p then out[#out + 1] = k:sub(#pre + 1) .. "/" end
    end
    table.sort(out)
    return out
  end)
  def("makeDirectory", function(p)
    p = clean(p)
    if d.readOnly or files[p] or dirs[p] or not dirs[parentOf(p)] then return false end
    if d.used() + 512 > d.cap then return nil, "not enough space" end
    dirs[p] = true
    return true
  end)
  def("remove", function(p)
    p = clean(p)
    if d.readOnly or p == "/" then return false end
    if files[p] then files[p] = nil; return true end
    if not dirs[p] then return false end
    for k in pairs(files) do if k:sub(1, #p + 1) == p .. "/" then files[k] = nil end end
    for k in pairs(dirs) do if k:sub(1, #p + 1) == p .. "/" then dirs[k] = nil end end
    dirs[p] = nil
    return true
  end)
  def("rename", function(a, b)
    a, b = clean(a), clean(b)
    if d.readOnly or files[b] or dirs[b] or not dirs[parentOf(b)] then return false end
    if files[a] then files[b], files[a] = files[a], nil; return true end
    if not dirs[a] then return false end
    for _, t in ipairs({ files, dirs }) do
      local move = {}
      for k in pairs(t) do if k:sub(1, #a + 1) == a .. "/" then move[#move + 1] = k end end
      for _, k in ipairs(move) do t[b .. k:sub(#a + 1)], t[k] = t[k], nil end
    end
    dirs[b], dirs[a] = true, nil
    return true
  end)
  def("open", function(p, mode)
    p, mode = clean(p), (mode or "r"):gsub("b", "")
    if mode == "r" then
      if not files[p] then return nil, p end
    else
      if d.readOnly then return nil, "filesystem is read only" end
      if dirs[p] or not dirs[parentOf(p)] then return nil, p end
      if not files[p] and d.used() + 512 > d.cap then return nil, "not enough space" end
      if mode == "w" or not files[p] then files[p] = "" end
    end
    local h = nextH; nextH = h + 1
    handles[h] = { path = p, mode = mode, pos = mode == "a" and #files[p] or 0 }
    return h
  end)
  def("read", function(h, n)
    local s = handles[h]
    if not s then return nil, "bad file descriptor" end
    local data = files[s.path] or ""
    if s.pos >= #data then return nil end
    -- OpenComputers hands back at most 2048 bytes a call.
    local chunk = data:sub(s.pos + 1, s.pos + math.min(n or 2048, 2048))
    s.pos = s.pos + #chunk
    return chunk
  end)
  def("write", function(h, bytes)
    local s = handles[h]
    if not s or s.mode == "r" then return nil, "bad file descriptor" end
    local cur = files[s.path] or ""
    local grow = math.max(0, s.pos + #bytes - #cur)
    if d.used() + grow > d.cap then return nil, "not enough space" end
    files[s.path] = cur:sub(1, s.pos) .. bytes .. cur:sub(s.pos + #bytes + 1)
    s.pos = s.pos + #bytes
    return true
  end)
  def("seek", function(h, whence, off)
    local s = handles[h]
    if not s then return nil, "bad file descriptor" end
    s.pos = (whence == "set" and 0 or whence == "end" and #(files[s.path] or "") or s.pos) + (off or 0)
    return s.pos
  end)
  def("close", function(h) handles[h] = nil end)
  return d
end

function rig.newTape(size) return { data = "", pos = 0, size = size } end

--- Computronics' tape drive as its bytecode has it (TapeStorage,
--- TileTapeDrive), and what holds the tape: `t.tape` is nil with none in.
--- `t.pullWrite = n` takes the tape out at the n-th write, `t.pullRead` at
--- the n-th read; t.writes and t.reads count them.
function rig.tapeDrive()
  local d = { address = "7a9e0000-0000-4000-8000-000000000001", type = "tape_drive" }
  local t = { writes = 0, reads = 0 }      -- t.tape: what is in it, or nil
  local function def(name, f) d[name] = method(f) end
  def("isReady", function() return t.tape ~= nil end)
  def("getSize", function() return t.tape and t.tape.size or 0 end)
  def("getPosition", function() return t.tape and t.tape.pos or 0 end)
  def("getState", function() return "STOPPED" end)
  def("getLabel", function() return "" end)
  def("setLabel", function() end)
  def("stop", function() return true end)
  def("play", function() return true end)
  def("isEnd", function() return not t.tape or t.tape.pos + 1024 > t.tape.size end)
  def("seek", function(n)
    local s = t.tape
    if not s then return end
    local want = math.max(0, math.min(s.size - 1, s.pos + n))
    local moved = want - s.pos
    s.pos = want
    return moved
  end)
  local function byteAt(s, i) return s.data:byte(i + 1) or 0 end
  def("read", function(n)
    t.reads = t.reads + 1
    if t.reads > 5000 then error("RIG: this read never ends", 0) end
    if t.pullRead and t.reads >= t.pullRead then t.tape = nil end
    local s = t.tape
    if not s then return end
    if not n then
      if s.pos >= s.size then return 0 end
      s.pos = s.pos + 1
      return byteAt(s, s.pos - 1)
    end
    local got = math.max(0, math.min(s.size - s.pos - 1, n))
    local out = s.data:sub(s.pos + 1, s.pos + got)
    s.pos = s.pos + got
    return out .. ("\0"):rep(n - #out)
  end)
  def("write", function(v)
    t.writes = t.writes + 1
    if t.pullWrite and t.writes >= t.pullWrite then t.tape = nil end
    local s = t.tape
    if not s then return end
    if type(v) == "number" then v = s.pos < s.size and string.char(v) or ""
    else v = v:sub(1, math.max(0, s.size - s.pos - 1)) end
    if #s.data < s.pos then s.data = s.data .. ("\0"):rep(s.pos - #s.data) end
    s.data = s.data:sub(1, s.pos) .. v .. s.data:sub(s.pos + #v + 1)
    s.pos = s.pos + #v
  end)
  return d, t
end

--- A graphics card and its screen: `s.row(y)`, `s.text()`.
function rig.screen(W, H)
  local s = { W = W, H = H, cells = {} }
  for y = 1, H do s.cells[y] = {}; for x = 1, W do s.cells[y][x] = " " end end
  local fg, bg = 0xFFFFFF, 0
  s.gpu = {
    address = "9b000000-0000-4000-8000-000000000001", type = "gpu",
    getResolution = method(function() return W, H end),
    maxResolution = method(function() return W, H end),
    getDepth = method(function() return 8 end),
    getScreen = method(function() return "5c000000-0000-4000-8000-000000000001" end),
    setForeground = method(function(c) local o = fg; fg = c; return o end),
    setBackground = method(function(c) local o = bg; bg = c; return o end),
    getForeground = method(function() return fg end),
    getBackground = method(function() return bg end),
    get = method(function(x, y) return s.cells[y] and s.cells[y][x] end),
    set = method(function(x, y, str)
      if not s.cells[y] then return false end
      for _, c in utf8.codes(str, true) do
        if x >= 1 and x <= W then s.cells[y][x] = utf8.char(c) end
        x = x + 1
      end
      return true
    end),
    fill = method(function(x, y, w, h, ch)
      for j = math.max(1, y), math.min(H, y + h - 1) do
        for i = math.max(1, x), math.min(W, x + w - 1) do s.cells[j][i] = ch end
      end
      return true
    end),
  }
  function s.row(y) return (table.concat(s.cells[y]):gsub("%s+$", "")) end
  function s.text()
    local out = {}
    for y = 1, H do out[y] = s.row(y) end
    return table.concat(out, "\n")
  end
  return s
end

local function readFile(p)
  local f = io.open(p, "rb")
  if not f then return nil end
  local s = f:read("a"); f:close()
  return s
end
rig.readFile = readFile

local KEY = { enter = { 13, 28 }, back = { 8, 14 }, del = { 127, 211 }, tab = { 9, 15 },
  up = { 0, 200 }, down = { 0, 208 }, left = { 0, 203 }, right = { 0, 205 },
  pgup = { 0, 201 }, pgdn = { 0, 209 }, home = { 0, 199 }, ["end"] = { 0, 207 },
  f1 = { 0, 59 }, f2 = { 0, 60 }, f3 = { 0, 61 }, f4 = { 0, 62 }, f5 = { 0, 63 },
  f6 = { 0, 64 }, f7 = { 0, 65 }, f10 = { 0, 68 }, esc = { 27, 1 } }

--- A booted machine. opts: cap (bytes), W, H, session (the caller; default
--- the root account), components = { [type] = proxy, ... }, noFolder (a TOS
--- from before a command was told which folder it runs in).
function rig.machine(opts)
  opts = opts or {}
  local m = { disk = opts.disk or rig.disk(opts.cap), screen = rig.screen(opts.W or 80, opts.H or 25) }
  local clock = 0
  local parts = { gpu = m.screen.gpu, filesystem = m.disk }
  for k, v in pairs(opts.components or {}) do parts[k] = v end
  m.parts = parts

  -- Hardware.
  for name in pairs(package.loaded) do
    if name:match("^kernel%.") or name:match("^compat%.") or name:match("^shell%.") then
      package.loaded[name] = nil
    end
  end
  package.loaded.component = {
    list = function(filter)
      local out = {}
      for ctype, px in pairs(parts) do
        if not filter or ctype:find(filter, 1, true) then out[#out + 1] = { px.address, ctype } end
      end
      local i = 0
      return function() i = i + 1; if out[i] then return out[i][1], out[i][2] end end
    end,
    proxy = function(a) for _, px in pairs(parts) do if px.address == a then return px end end return nil, "no such component" end,
    type = function(a) for t, px in pairs(parts) do if px.address == a then return t end end end,
    methods = function(a)
      local out = {}
      for _, px in pairs(parts) do
        if px.address == a then for k, v in pairs(px) do if type(v) == "table" and getmetatable(v) then out[k] = true end end end
      end
      return out
    end,
    invoke = function(a, name, ...)
      for _, px in pairs(parts) do if px.address == a then return px[name](...) end end
      error("no such component", 0)
    end,
  }
  local queue, at, held = {}, 0, nil
  m.pressed = function() return at end
  package.loaded.computer = {
    uptime = function() clock = clock + 0.05; return clock end,
    freeMemory = function() return 2e6 end, totalMemory = function() return 4e6 end,
    address = function() return "c0000000-0000-4000-8000-000000000001" end,
    pushSignal = function() end, beep = function() end,
    -- Letting a key go is a signal too, and a program must not take it for
    -- another key.
    pullSignal = function(timeout)
      if held then
        local k = held
        held = nil
        return "key_up", "kb000000", k[1], k[2], "root"
      end
      at = at + 1
      local k = queue[at]
      if m.onKey then m.onKey(at, k) end
      if not k then error("RIG: the program is still open and wants another key", 0) end
      if k.signal then return table.unpack(k.signal) end
      held = k
      return "key_down", "kb000000", k[1], k[2], "root"
    end,
  }
  --- Queue keys: "^s" is a control key, a name in KEY is that key, any
  --- other string is typed, a table is a raw signal.
  function m.keys(...)
    for _, k in ipairs({ ... }) do
      if type(k) == "table" then queue[#queue + 1] = { signal = k }
      elseif KEY[k] then queue[#queue + 1] = KEY[k]
      elseif k:match("^%^%l$") then queue[#queue + 1] = { k:byte(2) - 96, 0 }
      else for _, c in utf8.codes(k) do queue[#queue + 1] = { c, 0 } end end
    end
  end

  -- The kernel.
  if not package.path:find("TOS-Dev/tos/?.lua", 1, true) then
    package.path = ROOT .. "../TOS-Dev/tos/?.lua;" .. ROOT .. "../tos/?.lua;" .. package.path
  end
  local proc = { caps = nil }
  package.loaded["kernel.process"] = {
    current = function() return proc end,
    currentSession = function() return proc.session end,
    currentToken = function() end, yieldCooperative = function() end,
  }
  local sha = require("kernel.sha256")
  package.loaded["kernel.crypto"] = {
    init = function() end, hash = sha.hex, ctEquals = function(a, b) return a == b end,
    salt = function() return "SALT" end, token = function() return "tok" end,
    hashPassword = function(pw, salt) return "H:" .. tostring(salt) .. "|" .. tostring(pw) end,
    verifyPassword = function(pw, salt, h) return h == "H:" .. tostring(salt) .. "|" .. tostring(pw), false end,
    hasHardware = function() return false end,
  }
  local fs = require("kernel.fs")
  fs.init(m.disk)
  m.fs = fs
  for _, d in ipairs({ "/etc/rc.d", "/home", "/root", "/tmp", "/tos", "/usr/lib", "/usr/modules",
                       "/usr/repo", "/var/pkg/installed", "/var/log" }) do fs.makeDirectory(d) end
  local users = require("kernel.users")
  _G._TOS = { bootSession = users.kernelSession() }
  users.init({ fs = fs, crypto = package.loaded["kernel.crypto"] })
  users.create("root", "root", "rootpw12", users.TIER.ROOT)
  users.create("root", "alice", "alicepw1", users.TIER.USER)
  _G._TOS.bootSession, _G._TOS.bootCompleted = nil, true
  local securefs = require("kernel.securefs")
  securefs.init({ fs = fs, users = users, process = package.loaded["kernel.process"] })
  _G._TOS.securefs, _G._TOS.users = securefs, users
  m.users, m.root, m.alice = users, users.sessionFor("root"), users.sessionFor("alice")
  proc.session = opts.session or m.root
  m.proc = proc
  local pkg = require("kernel.pkg")
  pkg.init({ fs = fs, users = users })
  m.pkg = pkg
  if opts.noFolder then
    local sandbox = require("kernel.sandbox")
    local build = sandbox.build
    sandbox.build = function(o)
      local env = build(o)
      if env.fs then env.fs.resolve = function(p) return securefs.resolve(p, o.session) end end
      return env
    end
  end

  --- What a disk or the disk's bytes hold at `path`.
  function m.raw(p) return m.disk.files[clean(p)] end

  --- Install an add-on from its source directory ("modules/write") through
  --- the real pkg.install. A manifest target is found as the pack builder
  --- finds it: at its own path under the directory, or beside package.lua.
  function m.install(dir, iopts)
    local src = ROOT .. dir .. "/"
    local man = assert(load(assert(readFile(src .. "package.lua"), "no " .. src), "=package.lua", "t", {}))()
    local at_ = "/usr/repo/" .. man.name
    man.hashes = {}
    for _, target in ipairs(man.files) do
      local body = readFile(src .. target:sub(2)) or readFile(src .. target:match("[^/]+$"))
        or readFile(src .. target:match("([^/]+/[^/]+)$"))
      assert(body, "no source for " .. target .. " in " .. src)
      body = body:gsub("\r\n", "\n")
      man.hashes[target] = sha.hex(body)
      fs.makeDirectory((at_ .. target):match("^(.*)/"))
      assert(fs.writeFile(at_ .. target, body))
    end
    assert(fs.writeFile(at_ .. "/package.lua", require("kernel.serialize").encode(man)))
    local o = { session = m.root }
    for k, v in pairs(iopts or {}) do o[k] = v end
    local ok, why = pkg.install(at_, o)
    assert(ok, "install " .. man.name .. ": " .. tostring(why))
    fs.remove(at_)
    return man
  end

  --- Run an installed command in the folder m.cwd (default the top). Returns
  --- what it printed, and the error that stopped it (nil when it returned).
  function m.run(name, ...)
    local fn = assert(pkg.getCommand(name, m.cwd), "no command " .. name .. ": " .. tostring(pkg.commandFailure(name)))
    local out = {}
    local ok, err = pcall(fn, { ... }, function(t) out[#out + 1] = tostring(t) end)
    return table.concat(out, "\n"), not ok and tostring(err) or nil
  end
  --- Load a library as another package would: `caps` are the caller's.
  function m.require(name, ...)
    local caps = {}
    for _, c in ipairs({ ... }) do caps[c] = true end
    return require("kernel.sandbox").build({ caps = caps, pkgName = "rig" }).require(name)
  end
  --- Forget keys already pressed or still queued.
  function m.reset() queue, at, held = {}, 0, nil end
  return m
end

return rig
end
