-- ╔══════════════════════════════════════════════════════════════╗
-- ║  Test fixture: packages on a disk with a capacity             ║
-- ║                                                                ║
-- ║  NOT a test — the runner globs test_*.lua, so this is only     ║
-- ║  ever loaded by the tests that ask for it.                     ║
-- ║                                                                ║
-- ║  The disk answers as an OC filesystem does: opening for        ║
-- ║  writing empties the file at once, a write past the capacity   ║
-- ║  returns nil and "not enough space", and every file and        ║
-- ║  folder costs 512 bytes. On it sit the REAL kernel.fs,         ║
-- ║  kernel.pkg (and pkgops), kernel.rc, serialize and sha256, so  ║
-- ║  what a half-finished install leaves is what a player finds.   ║
-- ╚══════════════════════════════════════════════════════════════╝
-- local D = dofile(base .. "fixture_pkgdisk.lua")()   from TOS-Dev

return function()
  package.path = "tos/?.lua;TOS-Dev/tos/?.lua;" .. package.path
  local D = { cap = 1e9 }
  package.loaded["component"] = { list = function() return function() end end, proxy = function() end }
  package.loaded["computer"] = { uptime = function() return 0 end, pullSignal = function() end,
    freeMemory = function() return 1e6 end, totalMemory = function() return 2e6 end }
  package.loaded["kernel.process"] = { yieldCooperative = function() end }

  -- ── The disk ───────────────────────────────────────────────
  local files, dirs, handles, nextH = {}, { ["/"] = true }, {}, 1
  D.files = files
  local disk = { address = "d0000000-0000-4000-8000-000000000000" }
  function D.used()
    local n = 0
    for _, v in pairs(files) do n = n + #v + 512 end
    for d in pairs(dirs) do if d ~= "/" then n = n + 512 end end
    return n
  end
  --- Leave `n` bytes free from here on; nil makes the disk roomy again.
  function D.leave(n) D.cap = n and D.used() + n or 1e9 end
  local function trim(p) return p == "/" and p or (p:gsub("/+$", "")) end
  function disk.getLabel() return "d" end
  function disk.isReadOnly() return false end
  function disk.exists(p) p = trim(p); return files[p] ~= nil or dirs[p] == true end
  function disk.isDirectory(p) return dirs[trim(p)] == true end
  function disk.makeDirectory(p)
    local at = ""
    for seg in p:gmatch("[^/]+") do at = at .. "/" .. seg; dirs[at] = true end
    return true
  end
  function disk.list(p)
    p = trim(p)
    local pre, out = p == "/" and "/" or p .. "/", {}
    for k in pairs(files) do
      if k:sub(1, #pre) == pre and not k:find("/", #pre + 1, true) then out[#out + 1] = k:sub(#pre + 1) end
    end
    for k in pairs(dirs) do
      if k ~= "/" and k:sub(1, #pre) == pre and not k:find("/", #pre + 1, true) then
        out[#out + 1] = k:sub(#pre + 1) .. "/"
      end
    end
    table.sort(out)
    return out
  end
  function disk.size(p) return files[trim(p)] and #files[trim(p)] or 0 end
  function disk.lastModified() return 0 end
  function disk.spaceTotal() return D.cap end
  function disk.spaceUsed() return D.used() end
  function disk.remove(p)
    p = trim(p)
    local had = files[p] ~= nil or dirs[p] ~= nil
    files[p], dirs[p] = nil, nil
    for k in pairs(files) do if k:sub(1, #p + 1) == p .. "/" then files[k] = nil end end
    for k in pairs(dirs) do if k:sub(1, #p + 1) == p .. "/" then dirs[k] = nil end end
    return had
  end
  function disk.rename(a, b)
    if files[a] == nil then return nil, "no such file" end
    files[b], files[a] = files[a], nil
    return true
  end
  function disk.open(p, mode)
    p = trim(p)
    if (mode or "r"):sub(1, 1) == "r" and not files[p] then return nil, "no such file" end
    if mode == "w" then
      if not files[p] and D.used() + 512 > D.cap then return nil, "not enough space" end
      files[p] = ""
    end
    local h = nextH
    nextH = nextH + 1
    handles[h] = { path = p, pos = 1 }
    return h
  end
  function disk.write(h, s)
    if D.used() + #s > D.cap then return nil, "not enough space" end
    files[handles[h].path] = files[handles[h].path] .. s
    return true
  end
  function disk.read(h, n)
    local t = handles[h]
    local s = files[t.path]
    if t.pos > #s then return nil end
    local chunk = s:sub(t.pos, t.pos + math.min(n, 2048) - 1)
    t.pos = t.pos + #chunk
    return chunk
  end
  function disk.seek(h, whence, offset)
    local t = handles[h]
    local base = whence == "set" and 0 or whence == "end" and #files[t.path] or t.pos - 1
    t.pos = base + (offset or 0) + 1
    return t.pos - 1
  end
  function disk.close(h) handles[h] = nil; return true end

  -- ── The kernel on it ───────────────────────────────────────
  for _, m in ipairs({ "kernel.fs", "kernel.pkg", "kernel.pkgops", "kernel.pkgremote", "kernel.rc" }) do
    package.loaded[m] = nil
  end
  local fs = require("kernel.fs")
  fs.init(disk)
  D.fs = fs
  local serialize = require("kernel.serialize")
  local sha = require("kernel.sha256")
  package.loaded["kernel.crypto"] = { hash = sha.hex, ctEquals = function(a, b) return a == b end }
  D.root = { user = "root", tier = 3 }
  package.loaded["kernel.users"] = { currentSession = function() return D.root end,
    kernelSession = function() return D.root end, TIER = {}, canAccessAs = function() return true end }
  _G._TOS = { bootSession = D.root }
  -- Services load with the plain globals and D.world, where they can say what they did.
  D.world = {}
  D.disk = disk
  package.loaded["kernel.sandbox"] = { build = function()
    return setmetatable({ world = D.world }, { __index = _G })
  end }
  local rc = require("kernel.rc")
  rc.init({ fs = fs })
  D.rc = rc
  local pkg = require("kernel.pkg")
  assert(pkg.init({ fs = fs, users = package.loaded["kernel.users"] }) ~= false)
  D.pkg = pkg

  --- Put package `m` in the repository at `root`: bodies is { [target] = content }.
  --- Its hashes are made here unless m.hashes is false.
  function D.put(root, m, bodies)
    if m.hashes == false then m.hashes = nil
    else
      m.hashes = {}
      for t, b in pairs(bodies) do m.hashes[t] = sha.hex(b) end
    end
    if not m.files then
      m.files = {}
      for t in pairs(bodies) do m.files[#m.files + 1] = t end
      table.sort(m.files)
    end
    -- A folder here, where a machine has a disk.
    fs.makeDirectory(root:match("^/mnt/[^/]+") or root)
    for t, b in pairs(bodies) do assert(fs.writeFile(root .. "/" .. m.name .. t, b)) end
    assert(fs.writeFile(root .. "/" .. m.name .. "/package.lua", serialize.encode(m)))
  end
  local S = { session = D.root }
  local function with(o)
    o = o or {}
    o.session = D.root
    return o
  end
  function D.install(name, o) return pkg.install("/usr/repo/" .. name, with(o)) end
  function D.installByName(name, o) return pkg.installByName(name, with(o)) end
  function D.upgrade(name, o) return pkg.upgrade(name, with(o)) end
  function D.uninstall(name, o) return pkg.uninstall(name, with(o)) end
  --- Type `pkg ...` at the real shell command, as root. Returns what it said.
  --- Every question is answered yes, unless D.answer(text, opts) says otherwise.
  function D.shell(...)
    local C, lines = {}, {}
    local yes = function() return true end
    local function confirm(text, opts)
      if D.answer then return D.answer(text, opts) end
      return true
    end
    require("shell.panels.commands.pkg")(C, {
      T = setmetatable({}, { __index = function(_, k) return k end }),
      K = {}, E = { push = function() end }, P = {}, F = {}, D = {}, W = 80, H = 25,
      U = package.loaded["kernel.users"], tier = 3, cwd = "/", displayIdx = 1, tabs = {},
    }, {
      rp = function(p) return p end, rootOnly = yes, adminOnly = yes, confirm = confirm,
      confirmTyped = yes, canRead = yes, canWrite = yes, canAccess = yes,
      openViewTab = yes, openEditTab = yes, refreshBrowser = yes,
      promptInput = function() return "y" end, makeProgramEnv = function() return {} end,
    })
    C.pkg({ ... }, function(t) lines[#lines + 1] = tostring(t) end)
    return table.concat(lines, "\n")
  end
  local function hex(s) return (s:gsub(".", function(c) return ("%02x"):format(c:byte()) end)) end
  local function signature(bytes, seed)
    local ed = require("kernel.ed25519")
    local pub = ed.publickey(seed)
    return serialize.encode({ v = 1, alg = "ed25519", key = hex(pub), sig = hex(ed.sign(bytes, seed, pub)) }),
      hex(pub)
  end
  --- Sign package `name` in the repository at `root` with a 32-byte seed.
  --- Returns its public key.
  function D.sign(root, name, seed)
    local sig, key = signature(assert(fs.readFile(root .. "/" .. name .. "/package.lua")), seed)
    fs.writeFile(root .. "/" .. name .. "/package.sig", sig)
    return key
  end
  --- An internet card and a web to go with it. `repos` = { { name, url }, ... }
  --- are the ones the admin added. Returns W: W.put(url, m, bodies, seed, as,
  --- says) serves a package there (`as` the name in the index, when not its
  --- own; `says` what else its index entry says, true for the signer's key),
  --- W.asked is every URL asked for, W.down[url prefix] = true takes one away.
  function D.web(repos)
    local W = { served = {}, index = {}, asked = {}, down = {} }
    local function get(url)
      W.asked[#W.asked + 1] = url
      for prefix in pairs(W.down) do if url:sub(1, #prefix) == prefix then return nil, "timed out", {} end end
      if W.served[url] then return W.served[url] end
      return nil, "HTTP 404 Not Found", { status = 404, bytes = 0 }
    end
    package.loaded["kernel.internet"] = {
      available = function() return true end, status = function() return { ok = true } end,
      parseUrl = function() return true end,
      hostOf = function(u) return u:match("^https?://([^/:]+)") end,
      get = get,
      download = function(url, dest)
        local body, why = get(url)
        if not body then return false, why end
        fs.writeFile(dest, body)
        return true, nil, { bytes = #body }
      end,
    }
    local list = {}
    for _, r in ipairs(repos) do list[#list + 1] = { name = r[1], url = r[2] } end
    fs.writeFile("/etc/pkg-repos.cfg", serialize.encode(list))
    -- Not loaded here: the operations load it, and let go of it when a `pkg`
    -- command ends, as they do on a machine.
    function W.forget()
      local r = package.loaded["kernel.pkgremote"]
      if r then r.clearCache() end
      D.pkg.release()
    end
    function W.put(url, m, bodies, seed, as, says)
      local dir = as or m.name
      m.files, m.hashes = {}, {}
      local entry = { version = m.version, files = { [dir .. "/package.lua"] = "/" } }
      for t, b in pairs(bodies) do
        m.files[#m.files + 1], m.hashes[t] = t, sha.hex(b)
        W.served[url .. "/" .. dir .. t] = b
        entry.files[dir .. t] = "/"
      end
      table.sort(m.files)
      local bytes = serialize.encode(m)
      W.served[url .. "/" .. dir .. "/package.lua"] = bytes
      W.served[url .. "/" .. dir .. "/package.sig"] = nil
      if seed then
        local sig, key = signature(bytes, seed)
        W.served[url .. "/" .. dir .. "/package.sig"] = sig
        entry.files[dir .. "/package.sig"] = "/"
        if says == true then says = { key = key } end
      end
      for k, v in pairs(type(says) == "table" and says or {}) do entry[k] = v end
      W.index[url] = W.index[url] or {}
      W.index[url][dir] = entry
      W.served[url .. "/programs.cfg"] = serialize.encode(W.index[url])
      W.forget()
    end
    return W
  end
  --- The paths on the disk that contain `part`, outside the repository, sorted.
  function D.find(part)
    local out = {}
    for p in pairs(files) do
      if p:find(part, 1, true) and p:sub(1, 10) ~= "/usr/repo/" then out[#out + 1] = p end
    end
    table.sort(out)
    return table.concat(out, " ")
  end
  return D
end
