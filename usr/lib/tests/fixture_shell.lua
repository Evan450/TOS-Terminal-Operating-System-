-- ╔══════════════════════════════════════════════════════════════╗
-- ║  Test fixture: a logged-in seat you can type at                ║
-- ║                                                                ║
-- ║  NOT a test — the runner globs test_*.lua, so this is only     ║
-- ║  ever loaded by the tests that ask for it.                     ║
-- ║                                                                ║
-- ║  Everything between the keyboard and the disk is REAL: the     ║
-- ║  launcher (shell/init.lua), the CLI or the panels, the shared  ║
-- ║  command registry and executor, kernel.pipe, kernel.env,       ║
-- ║  kernel.users with real accounts, and securefs over kernel.fs. ║
-- ║  Only hardware is stood in for: a GPU that stores pixels       ║
-- ║  (fixture_glass.lua) and an in-memory disk.                    ║
-- ║                                                                ║
-- ║  The disk can be told to behave like the two hosts that bite:  ║
-- ║    nocase = true   names differ only by case are ONE file, as  ║
-- ║                    on a Windows or macOS server                ║
-- ║    room = N        only N more bytes fit, and a write that     ║
-- ║                    does not fit keeps what did and says true,  ║
-- ║                    as OpenComputers' own disk does not but a   ║
-- ║                    layered one (overlay, JBOD) has. With       ║
-- ║                    disk.saysFull it refuses, as OC's own does  ║
-- ╚══════════════════════════════════════════════════════════════╝

local F = {}

local here = (debug.getinfo(1, "S").source:match("^@(.*[/\\])") or "")
local glassMod
for _, p in ipairs({ here .. "fixture_glass.lua", "usr/lib/tests/fixture_glass.lua" }) do
  local chunk = loadfile(p)
  if chunk then glassMod = chunk(); break end
end

-- ── The disk ───────────────────────────────────────────────────────
local function clean(p)
  p = "/" .. tostring(p or "/"):gsub("^/+", "")
  if #p > 1 then p = p:gsub("/+$", "") end
  return p == "" and "/" or p
end
local function parentOf(p)
  local d = p:match("^(.*)/[^/]+$")
  return (d == "" or not d) and "/" or d
end

--- opts: nocase, room. Returns the component stand-in; .nodes holds what
--- is on it as { [key] = { name =, dir = bool, data = } }.
function F.newDisk(opts)
  opts = opts or {}
  local d = { address = opts.address or "disk0", nodes = {}, writes = 0, opts = opts }
  local nodes, handles, nextH = d.nodes, {}, 1
  local function key(p)
    p = clean(p)
    if type(opts.nocase) == "function" then return opts.nocase(p) end   -- its own folding
    return opts.nocase and p:lower() or p
  end
  nodes["/"] = { name = "/", dir = true }

  function d.exists(p) return nodes[key(p)] ~= nil end
  function d.isDirectory(p) local n = nodes[key(p)]; return n ~= nil and n.dir == true end
  function d.size(p) local n = nodes[key(p)]; return n and n.data and #n.data or 0 end
  function d.lastModified() return 0 end
  function d.spaceTotal() return 1e7 end
  function d.spaceUsed() return 0 end
  function d.getLabel() return "test" end
  function d.isReadOnly() return false end
  function d.list(p)
    local k = key(p)
    if not (nodes[k] and nodes[k].dir) then return nil end
    local prefix, out = (k == "/") and "/" or (k .. "/"), {}
    for q, n in pairs(nodes) do
      if q ~= "/" and q:sub(1, #prefix) == prefix and not q:sub(#prefix + 1):find("/", 1, true) then
        out[#out + 1] = n.name:match("[^/]+$") .. (n.dir and "/" or "")
      end
    end
    table.sort(out)
    return out
  end
  function d.makeDirectory(p)
    local k = key(p)
    if nodes[k] or not (nodes[parentOf(k)] and nodes[parentOf(k)].dir) then return false end
    -- A folder copied into itself must fail a test, not hang the suite.
    d.made = (d.made or 0) + 1
    if d.made > 300 then return false end
    nodes[k] = { name = clean(p), dir = true }
    return true
  end
  function d.open(p, mode)
    local k = key(p); mode = (mode or "r"):gsub("b", "")
    local n = nodes[k]
    if mode == "r" then
      if not n or n.dir then return nil, p end
    else
      if n and n.dir then return nil, p end
      if not (nodes[parentOf(k)] and nodes[parentOf(k)].dir) then return nil, p end
      if not n then n = { name = clean(p), data = "" }; nodes[k] = n end
      if mode == "w" then n.data = "" end
    end
    local h = nextH; nextH = nextH + 1
    handles[h] = { n = n, mode = mode, pos = (mode == "a") and #n.data or 0 }
    return h
  end
  function d.read(h, count)
    local st = handles[h]; if not st then return nil, "bad file descriptor" end
    if st.pos >= #st.n.data then return nil end
    if count > 2048 then count = 2048 end      -- OC's own cap per read
    local chunk = st.n.data:sub(st.pos + 1, st.pos + count)
    st.pos = st.pos + #chunk
    return chunk
  end
  function d.write(h, s)
    local st = handles[h]; if not st or st.mode == "r" then return nil, "bad file descriptor" end
    d.writes = d.writes + 1
    if opts.room then
      if d.saysFull and #s > opts.room then return nil, "not enough space" end
      if #s > opts.room then s = s:sub(1, opts.room) end
      opts.room = opts.room - #s
    end
    st.n.data = st.n.data:sub(1, st.pos) .. s .. st.n.data:sub(st.pos + #s + 1)
    st.pos = st.pos + #s
    return true
  end
  function d.seek(h, whence, off)
    local st = handles[h]; if not st then return nil, "bad file descriptor" end
    off = off or 0
    if whence == "set" then st.pos = off
    elseif whence == "cur" then st.pos = st.pos + off
    elseif whence == "end" then st.pos = #st.n.data + off end
    return st.pos
  end
  function d.close(h) handles[h] = nil end
  function d.remove(p)
    local k = key(p)
    if not nodes[k] or k == "/" then return false end
    for q in pairs(nodes) do
      if q:sub(1, #k + 1) == k .. "/" then nodes[q] = nil end
    end
    nodes[k] = nil
    return true
  end
  -- Refuses a target that exists, as java.io.File.renameTo does on Windows
  -- and the copy-on-write root does everywhere. A target that is the SAME
  -- file under another case answers true and changes nothing, which is what
  -- the headless machine did on this PC.
  function d.rename(a, b)
    local ka, kb = key(a), key(b)
    if not nodes[ka] then return nil, a end
    if ka == kb then return true end
    if nodes[kb] or not nodes[parentOf(kb)] then return false end
    local moved = {}
    for q, n in pairs(nodes) do
      if q == ka or q:sub(1, #ka + 1) == ka .. "/" then moved[#moved + 1] = { q, n } end
    end
    for _, m in ipairs(moved) do nodes[m[1]] = nil end
    for _, m in ipairs(moved) do
      local tail = m[2].name:sub(#clean(a) + 1)
      m[2].name = clean(b) .. tail
      nodes[kb .. m[1]:sub(#ka + 1)] = m[2]
    end
    return true
  end

  --- What a file holds, or nil. A folder answers "<dir>".
  function d.data(p)
    local n = nodes[key(p)]
    return n and (n.dir and "<dir>" or n.data) or nil
  end
  --- Put a file (or, with no content, a folder) there, parents and all.
  function d.put(p, content)
    p = clean(p)
    local acc = ""
    for seg in parentOf(p):gmatch("[^/]+") do
      acc = acc .. "/" .. seg
      if not nodes[key(acc)] then nodes[key(acc)] = { name = acc, dir = true } end
    end
    nodes[key(p)] = content and { name = p, data = content } or { name = p, dir = true }
  end
  --- The name as the disk spells it: "/home/alice/Notes.txt".
  function d.nameOf(p) local n = nodes[key(p)]; return n and n.name or nil end
  return d
end

-- ── The seat ───────────────────────────────────────────────────────
local SCAN = { enter = 28, back = 14, tab = 15, del = 211, left = 203, right = 205,
               up = 200, down = 208, home = 199, ["end"] = 207, pgup = 201, pgdn = 209,
               f2 = 60, f3 = 61, f4 = 62, f5 = 63, f6 = 64, f7 = 65, f8 = 66 }
F.SCAN = SCAN

--- opts:
---   ui     "cli" (default) or "panels"
---   user   who is at the keyboard: alice (USER, default), bob (USER),
---          adam (ADMIN), root or guest
---   disk   from F.newDisk; nocase / room are passed to a new one
---   net    what the kernel's net module answers (default: no network)
---   put    { [path] = content } laid down before login
--- Each call boots a fresh machine: every kernel and shell module is loaded
--- again, so nothing leaks from one seat to the next.
function F.new(opts)
  opts = opts or {}
  for name in pairs(package.loaded) do
    if name:find("^kernel%.") or name:find("^shell") then package.loaded[name] = nil end
  end
  local B = { out = {} }
  local G = glassMod.newGlass(opts.w or 80, opts.h or 25).install()
  G.clock = 100
  B.glass = G
  package.path = here .. "../../../tos/?.lua;" .. here .. "../../../tos/?/init.lua;"
    .. "tos/?.lua;tos/?/init.lua;" .. package.path
  package.loaded["computer"].address = function() return "machine0" end
  package.loaded["computer"].pushSignal = function(...)
    B.pushed = B.pushed or {}; B.pushed[#B.pushed + 1] = { ... }
    return true
  end
  package.loaded["computer"].tmpAddress = function() return "tmpfs0" end

  local disk = opts.disk or F.newDisk({ nocase = opts.nocase, room = opts.room })
  B.disk = disk

  -- The shell's own process: what securefs, users and env ask about.
  local proc = { pid = 7, name = "shell", env = {}, session = nil }
  B.proc = proc
  package.loaded["kernel.process"] = {
    current = function() return proc end,
    currentSession = function() return proc.principal or proc.session end,   -- sudo swaps the principal
    currentToken = function() return proc.token end,
    currentPid = function() return proc.pid end,
    yieldCooperative = function() end,
    list = function() return {} end,
    get = function() return proc end,
    spawn = function(name, fn)
      B.spawned = B.spawned or {}; B.spawned[#B.spawned + 1] = { fn = fn, name = name }
      return 100 + #B.spawned
    end,
    setSession = function(_, s) proc.session = s; return true end,
  }
  package.loaded["kernel.crypto"] = {
    init = function() end,
    salt = function() return "SALT" end,
    hash = function(data) return require("kernel.sha256").hex(data) end,
    ctEquals = function(a, b) return a == b end,
    hashPassword = function(pw, salt) return "H:" .. tostring(salt) .. "|" .. tostring(pw) end,
    verifyPassword = function(pw, salt, hash)
      return hash == "H:" .. tostring(salt) .. "|" .. tostring(pw), false
    end,
    token = (function() local n = 0; return function() n = n + 1; return "tok" .. n end end)(),
    hasHardware = function() return false end,
  }

  for _, dir in ipairs({ "/tos/kernel", "/usr/bin", "/usr/lib", "/bin", "/var/log",
                         "/var/pkg", "/root", "/etc", "/tmp", "/public" }) do
    if not disk.exists(dir) then disk.put(dir) end
  end
  disk.put("/tos/shell/panels.lua", "")          -- the full system, not the minimal one

  local fs = require("kernel.fs")
  fs.init(disk)
  local users = require("kernel.users")
  _G._TOS = { version = "test", fs = fs, bootSession = users.kernelSession(),
              bootcfg = { ui = opts.ui == "panels" and "home" or "cli" } }
  users.init({ fs = fs, crypto = package.loaded["kernel.crypto"], log = nil })
  local T = users.TIER
  if not users.exists("alice") then
    assert(users.create("root", "alice", "alicepw1", T.USER))
    assert(users.create("root", "bob",   "bobpw123", T.USER))
    assert(users.create("root", "adam",  "adampw12", T.ADMIN))
  end
  _G._TOS.bootSession, _G._TOS.bootCompleted = nil, true
  local securefs = require("kernel.securefs")
  securefs.init({ fs = fs, users = users, log = nil, process = package.loaded["kernel.process"] })
  _G._TOS.securefs, _G._TOS.users = securefs, users
  B.fs, B.securefs, B.users = fs, securefs, users
  _G._TOS.profile = require("kernel.profile")      -- wired as kernel/init.lua does
  _G._TOS.profile.init({ securefs = securefs, users = users,
                         serialize = require("kernel.serialize") })
  for p, c in pairs(opts.put or {}) do disk.put(p, c ~= true and c or nil) end

  local who = opts.user or "alice"
  if who == "guest" and not users.exists("guest") then users.createGuestAccount() end
  local sess = assert(users.sessionFor(who))
  local token = users.registerSession(sess) or sess.token
  sess = users.getSession(token) or sess
  proc.session, proc.token = sess, token
  B.session, B.token = sess, token

  local display = require("kernel.display")
  local screen  = require("kernel.screen")
  screen.init()
  local D = screen.displayProxy(1) or display
  B.D = D

  local K = {}
  function K.getEvent() return { push = function() end, on = function() return 1 end, off = function() end } end
  function K.getProc() return package.loaded["kernel.process"] end
  function K.getSecureFS() return securefs end
  function K.getFS() return fs end
  function K.getDisplay() return D end
  function K.getUsers() return users end
  function K.getConfig() return opts.config end
  function K.getNet() return opts.net end
  function K.getDisplayIdx() return 1 end
  function K.uptime() return G.clock end
  function K.reboot() B.rebooted = true end
  function K.shutdown() B.shutdown = true end
  _G._TOS.kernel = K
  B.K = K

  if opts.before then opts.before(B) end

  -- The panels keep their state to themselves; a test that wants to know
  -- which file is selected asks for the table they made.
  if opts.ui == "panels" then
    local stateMod = require("shell.panels.state")
    local new = stateMod.new
    stateMod.new = function(...) B.S = new(...); return B.S end
  else                          -- and the command line hands its own to these
    local commandsMod = require("shell.panels.commands")
    local build = commandsMod.build
    commandsMod.build = function(S, ...) B.S = S; return build(S, ...) end
  end
  --- Put the file list's selection on `name`. True if it is there.
  function B.select(name)
    for i, f in ipairs(B.S.browser.files) do
      if f.name == name then B.S.browser.sel = i; return true end
    end
    return false
  end

  local shell = require("shell")
  B.co = coroutine.create(function() return shell.run(K, token) end)

  --- Give the seat one signal (none: an idle tick).
  function B.send(...)
    G.clock = G.clock + 0.05
    local ok, r = coroutine.resume(B.co, ...)
    if not ok then error("the shell crashed: " .. tostring(r) .. "\n" .. debug.traceback(B.co), 2) end
    if coroutine.status(B.co) == "dead" then B.exited = r or true end
    return r
  end
  function B.key(name, ch)
    local code = SCAN[name]
    if name == "enter" then ch = 13 elseif name == "back" then ch = 8 elseif name == "tab" then ch = 9 end
    B.send("key_down", "kb", ch or 0, code or 0, "player")
    if coroutine.status(B.co) ~= "dead" then B.send("key_up", "kb", ch or 0, code or 0, "player") end
  end
  --- Ctrl+letter.
  function B.ctrl(letter)
    local ch = letter:lower():byte() - 96
    B.send("key_down", "kb", ch, 0, "player")
  end
  function B.type(text)
    for i = 1, #text do B.send("key_down", "kb", text:byte(i), 0, "player") end
  end
  function B.paste(text) B.send("clipboard", "kb", text, "player") end
  function B.rows(from, to)
    local t = {}
    for y = from or 1, to or G.H do
      t[#t + 1] = (G.rowText(y):gsub("\1", " "):gsub("%s+$", ""))
    end
    return t
  end
  function B.screen() return table.concat(B.rows(), "\n") end

  --- Run one command line. CLI: returns what it printed (the last screenful),
  --- without the prompt. Panels: returns the whole screen.
  function B.cmd(line)
    if opts.ui ~= "panels" then
      B.type("clear"); B.key("enter")
      B.type(line); B.key("enter")
      local rows = B.rows(3, G.H - 1)
      -- The typed line, however many times it was repainted, and the new prompt.
      while rows[#rows] == "" do rows[#rows] = nil end
      if rows[1] and rows[1]:find("$ ", 1, true) then table.remove(rows, 1) end
      if rows[#rows] and rows[#rows]:find("%$$") then rows[#rows] = nil end
      return table.concat(rows, "\n")
    end
    B.type(line); B.key("enter")
    return B.screen()
  end

  B.send()
  return B
end

return F
