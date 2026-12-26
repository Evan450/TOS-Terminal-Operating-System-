-- ╔══════════════════════════════════════════════════════════════╗
-- ║  Regression Test: PaneUI actually running, keys in, screen out ║
-- ║                                                                ║
-- ║  Every other PaneUI test reads the source. The first time the  ║
-- ║  program ran on OpenOS 1.8.9 (the headless machine, 2026-10-31)║
-- ║  it showed what that cannot: ^Q on help quit the program,      ║
-- ║  because Ctrl raises a key_down of its own and "any key" took  ║
-- ║  it; ^Q at a save prompt threw the work away; F10 anywhere     ║
-- ║  but the editor quit past unsaved tabs; and a full disk, which ║
-- ║  ANSWERS nil rather than raising, read "Saved".                ║
-- ║                                                                ║
-- ║  So this loads the real file on a fake OpenOS: a keyboard      ║
-- ║  queue, a screen grid and an in-memory disk.                   ║
-- ╚══════════════════════════════════════════════════════════════╝
-- Run: lua pane-ui/test_paneui_session.lua   (from the TOS-Extras root)

local passed, failed = 0, 0
local function test(name, cond, detail)
  if cond then passed = passed + 1; print("  PASS: " .. name)
  else
    failed = failed + 1
    print("  FAIL: " .. name .. (detail ~= nil and ("  (" .. tostring(detail) .. ")") or ""))
  end
end

local src
for _, p in ipairs({ "pane-ui/PaneUI.lua", "PaneUI.lua", "../pane-ui/PaneUI.lua" }) do
  local h = io.open(p, "rb")
  if h then src = h:read("*a"); h:close(); break end
end
if not src then
  print("FAIL: could not find PaneUI.lua")
  print("Results: 0 passed, 1 failed"); print("*** TESTS FAILED ***"); os.exit(1)
end
src = src:gsub("\r\n", "\n")

local F = { f1 = 59, f2 = 60, f3 = 61, f4 = 62, f5 = 63, f8 = 66, f10 = 68 }
local CTRL, Q = 29, 16

-- A session's input. A plain string is typed; a table is { ch, code }, or a
-- signal by its name.
local function keys(...)
  local out = {}
  for _, k in ipairs({ ... }) do
    if type(k) == "string" then
      for i = 1, #k do
        local b = k:byte(i)
        out[#out + 1] = b == 10 and { 13, 28 } or { b, 0 }
      end
    else
      out[#out + 1] = k
    end
  end
  return out
end
local CTRL_Q = { { 0, CTRL }, { 17, Q } }
local function ctrlQ() return { 0, CTRL }, { 17, Q } end

--- OpenOS's filesystem library over TOS's own fake disks, one per mount, so
--- that what a disk does (ignore case, fill up, refuse to rename onto a name
--- that is taken) is what it does in the tests of `cp` and `mv`.
local bench
for _, p in ipairs({ "../TOS-Dev/usr/lib/tests/", "../usr/lib/tests/", "../../TOS-Dev/usr/lib/tests/",
                     "../../usr/lib/tests/", "usr/lib/tests/" }) do
  local h = io.open(p .. "fixture_shell.lua", "rb")
  if h then h:close(); bench = dofile(p .. "fixture_shell.lua"); break end
end
local function openosFs(mounts)
  local fs = {}
  function fs.canonical(p)
    local parts = {}
    for seg in p:gmatch("[^/]+") do
      if seg == ".." then parts[#parts] = nil
      elseif seg ~= "." then parts[#parts + 1] = seg end
    end
    return (p:sub(1, 1) == "/" and "/" or "") .. table.concat(parts, "/")
  end
  local function at(p)
    p = "/" .. fs.canonical(p):gsub("^/+", "")
    for mp, disk in pairs(mounts) do
      if mp ~= "/" and (p == mp or p:sub(1, #mp + 1) == mp .. "/") then return disk, p:sub(#mp + 1) end
    end
    return mounts["/"], p
  end
  for _, name in ipairs({ "exists", "isDirectory", "size", "remove", "makeDirectory" }) do
    fs[name] = function(p) local d, rel = at(p); return d[name](rel == "" and "/" or rel) end
  end
  function fs.concat(a, b) return (a:gsub("/$", "")) .. "/" .. b end
  function fs.path(p) return p:match("^(.*/)") or "" end
  function fs.list(p)
    local d, rel = at(p)
    local names, i = d.list(rel == "" and "/" or rel) or {}, 0
    return function() i = i + 1; return names[i] end
  end
  function fs.open(p, mode)
    local d, rel = at(p)
    local h, why = d.open(rel, mode)
    if not h then return nil, why end
    return { read = function(_, n) return d.read(h, n) end, write = function(_, s) return d.write(h, s) end,
             close = function() d.close(h) end }
  end
  -- As OpenOS has it: between two disks it copies, and then removes.
  function fs.rename(a, b)
    local da, ra = at(a)
    local db, rb = at(b)
    if da == db then return da.rename(ra, rb) end
    local from = fs.open(a, "rb")
    if not from then return nil, a end
    local to = fs.open(b, "wb")
    if not to then from:close(); return nil, b end
    local ok = true
    while ok do
      local chunk = from:read(1024)
      if not chunk then break end
      ok = to:write(chunk)
    end
    from:close(); to:close()
    if not ok then return nil, "failed to write" end
    return fs.remove(a)
  end
  return fs
end

local function run(input, opts)
  opts = opts or {}
  local W, H = opts.W or 80, opts.H or 25
  local grid = {}
  for y = 1, H do grid[y] = {} end
  local function put(x, y, s)
    if not grid[y] then return end
    if not utf8.len(s, 1, -1, true) then s = s:gsub("[\128-\255]", "?") end
    local i = 0
    for _, cp in utf8.codes(s, true) do
      if x + i >= 1 and x + i <= W then grid[y][x + i] = utf8.char(cp) end
      i = i + 1
    end
  end
  local gpu = setmetatable({
    getDepth = function() return 4 end,
    getResolution = function() return W, H end,
    set = function(x, y, s) put(x, y, s); return true end,
    fill = function(x, y, w, h, ch)
      for r = y, y + h - 1 do put(x, r, ch:rep(w)) end
      return true
    end,
    getForeground = function() return 0xFFFFFF end,
    getBackground = function() return 0 end,
  }, { __index = function() return function() return true end end })

  local function screen()
    local rows = {}
    for y = 1, H do
      local cells = {}
      for x = 1, W do cells[x] = grid[y][x] or " " end
      rows[y] = table.concat(cells)
    end
    return table.concat(rows, "\n")
  end

  local disk = opts.disk or {}
  local dirs = { ["/"] = true, ["/home"] = true }
  local queue = {}
  for _, k in ipairs(input) do queue[#queue + 1] = k end
  local shots = {}

  local fs = {}
  function fs.exists(p) return dirs[p] ~= nil or disk[p] ~= nil end
  function fs.isDirectory(p) return dirs[p] == true end
  function fs.size(p) return disk[p] and #disk[p] or 0 end
  function fs.concat(a, b) return (a:gsub("/$", "")) .. "/" .. b end
  function fs.path(p) return p:match("^(.*/)") or "" end
  function fs.canonical(p) return p end
  function fs.remove(p) disk[p] = nil; return true end
  function fs.list(p)
    local names = {}
    local prefix = (p:gsub("/$", "")) .. "/"
    for k in pairs(disk) do
      local rest = k:sub(1, #prefix) == prefix and k:sub(#prefix + 1)
      if rest and not rest:find("/", 1, true) then names[#names + 1] = rest end
    end
    table.sort(names)
    local i = 0
    return function() i = i + 1; return names[i] end
  end
  function fs.open(p, mode)
    if mode:sub(1, 1) == "r" then
      if not disk[p] then return nil, "no such file" end
      local at = 1
      return {
        read = function(_, n)
          if at > #disk[p] then return nil end
          local s = disk[p]:sub(at, at + n - 1); at = at + n; return s
        end,
        close = function() end,
      }
    end
    if p:find(opts.refuseOpen or "\0", 1, true) then return nil, "read only" end
    disk[p] = ""
    return {
      write = function(_, s)
        if opts.fullDisk then return nil, "not enough space" end
        disk[p] = disk[p] .. s
        return true
      end,
      close = function() end,
    }
  end

  if opts.mounts then fs = openosFs(opts.mounts) end
  local event = {}
  function event.pull(a)
    if opts.stop then error("interrupted", 0) end      -- OpenOS's Ctrl+Alt+C
    if type(a) == "string" then
      local k = table.remove(queue, 1)
      -- The end of the session is ^C, and that asks about unsaved work: No.
      if not k and #shots > 0 then return "key_down", "kb", 110, 49 end
      if not k then shots[1] = screen(); error("a prompt was left waiting for a key", 0) end
      return "key_down", "kb", k[1], k[2]
    end
    local k = table.remove(queue, 1)
    if k and k.signal then if opts.onSignal then opts.onSignal() end; return k.signal end
    if k then return "key_down", "kb", k[1], k[2] end
    shots[#shots + 1] = screen()
    return "interrupted"
  end

  local cried = {}
  local wd, ran = "/home", {}
  local env = setmetatable({
    io = { stderr = { write = function(_, s) cried[#cried + 1] = s end }, open = io.open, write = function() end },
    require = function(name)
      if name == "component" then return { gpu = gpu } end
      if name == "computer" then
        return {
          uptime = function() return 10 end,
          freeMemory = function() return 512 * 1024 end,
          totalMemory = function() return 2048 * 1024 end,
        }
      end
      if name == "event" then return event end
      if name == "filesystem" then return fs end
      if name == "term" then
        return { getCursor = function() return 1, 1 end, setCursor = function() end,
                 setCursorBlink = function() end, getCursorBlink = function() return true end }
      end
      if name == "unicode" then
        return { len = function(s) return utf8.len(s) or #s end, char = utf8.char, sub = function(s, i, j)
          local n = utf8.len(s)
          if not n then return s:sub(i, j) end
          j = j or n
          if i < 0 then i = math.max(1, n + 1 + i) end
          if j < 0 then j = n + 1 + j end
          if j > n then j = n end
          if i > j then return "" end
          return s:sub(utf8.offset(s, i), utf8.offset(s, j + 1) - 1)
        end, wlen = utf8.len, charWidth = function() return 1 end }
      end
      if name == "shell" then
        -- OpenOS's: a name is looked for in the working directory, and it
        -- refuses one that is not there.
        return { resolve = function(p) return p:sub(1, 1) == "/" and p or fs.canonical(wd .. "/" .. p) end,
                 execute = function(cmd) ran[#ran + 1] = wd .. "$ " .. cmd; return true end,
                 getWorkingDirectory = function() return wd end,
                 setWorkingDirectory = function(p)
                   if not fs.isDirectory(p) then error("not a directory", 0) end
                   wd = p
                 end }
      end
      error("the fake OpenOS has no " .. name)
    end,
  }, { __index = _G })

  local chunk = assert(load(src, "=PaneUI", "t", env))
  local rc = chunk()
  return {
    rc = rc,
    left = #queue,
    screen = shots[1] or screen(),
    disk = disk,
    cried = table.concat(cried),
    ran = table.concat(ran, "; "), wd = wd,
    shot = function(n) return shots[n] end,
  }
end

print("=== it runs ===")
do
  local r = run(keys(), { disk = { ["/home/a.txt"] = "line one" } })
  test("a session with no keys ends cleanly", r.rc == 0, r.rc)
  test("the browser lists the disk", r.screen:find("a.txt", 1, true) ~= nil)
end

do
  local r = run(keys(), { stop = true })
  test("stopped by force it does not say it crashed", r.cried == "", r.cried)
end

print("=== help is closed by ^Q, not the program ===")
do
  local r = run(keys({ 0, F.f1 }, { 0, CTRL }, { 17, Q }, "x"))
  -- help is open after F1; Ctrl must not close it, Q must, and the x then
  -- lands on the browser's command line, which only a live PaneUI can do.
  test("the program was still running for the key after ^Q", r.left == 0, r.left)
  test("the key after ^Q reached the browser", r.screen:find("$ x", 1, true) ~= nil)
  test("help is closed", r.screen:find("HELP", 1, true) == nil)
end
do
  local r = run(keys({ 0, F.f1 }, { 0, CTRL }, "x"))
  test("a bare Ctrl leaves help open until a real key", r.screen:find("HELP", 1, true) == nil
    and r.screen:find("$ ", 1, true) ~= nil)
end

print("=== a save prompt can be backed out of ===")
do
  local a, b = ctrlQ()
  local c, d = ctrlQ()
  local r = run(keys({ 0, F.f4 }, "n.txt\n", "hi", a, b, c, d, "!"))
  test("^Q at the prompt stays in the editor", r.screen:find("EDIT: ", 1, true) ~= nil)
  test("nothing was written", r.disk["/home/n.txt"] == nil)
  test("the prompt says it is there to take",
    src:find("^Q Cancel", 1, true) ~= nil)
end
do
  local a, b = ctrlQ()
  local r = run(keys({ 0, F.f4 }, "n.txt\n", "hi", a, b, "n"))
  test("No still closes without saving", r.disk["/home/n.txt"] == nil
    and r.screen:find("EDIT: ", 1, true) == nil)
end
do
  local a, b = ctrlQ()
  local r = run(keys({ 0, F.f4 }, "n.txt\n", "hi", a, b, "y"))
  test("Yes saves and closes", r.disk["/home/n.txt"] == "hi", r.disk["/home/n.txt"])
  test("the tab is gone", r.screen:find("EDIT: ", 1, true) == nil)
end

print("=== no way out skips an unsaved tab ===")
do
  local r = run(keys({ 0, F.f4 }, "n.txt\n", "hi", { 0, F.f2 }, { 0, F.f10 }, "y"))
  test("F10 from the browser asks, and Yes saves", r.disk["/home/n.txt"] == "hi", r.disk["/home/n.txt"])
  test("then it quits (nothing left unread)", r.left == 0 and r.rc == 0)
end
do
  local a, b = ctrlQ()
  local r = run(keys({ 0, F.f4 }, "n.txt\n", "hi", { 0, F.f2 }, { 0, F.f10 }, a, b, "!"))
  test("Cancel keeps PaneUI open on the unsaved tab", r.screen:find("EDIT: ", 1, true) ~= nil
    and r.screen:find("hi!", 1, true) ~= nil)
end
do
  local a, b = ctrlQ()
  local r = run(keys({ 0, F.f4 }, "n.txt\n", "hi", { 0, F.f2 }, a, b, "n"))
  test("^Q from the browser takes the same path", r.left == 0 and r.disk["/home/n.txt"] == nil)
end
do
  local r = run(keys({ 0, F.f4 }, "n.txt\n", "hi", { 0, F.f2 }, "exit\n", "y"))
  test("so does typing exit", r.disk["/home/n.txt"] == "hi", r.disk["/home/n.txt"])
end
do
  local r = run(keys({ 0, F.f4 }, "n.txt\n", "hi", { 0, F.f1 }, { 0, F.f10 }, "n"))
  test("and F10 from help", r.left == 0 and r.rc == 0)
end

print("=== a refused write is not called done ===")
do
  local r = run(keys({ 0, F.f4 }, "n.txt\n", "hi", { 19, 31 }), { fullDisk = true })
  test("a full disk reads as a failed save", r.screen:find("Save failed", 1, true) ~= nil)
  test("and says why", r.screen:find("not enough space", 1, true) ~= nil)
  test("the tab still says unsaved", r.screen:find("[+]", 1, true) ~= nil)
end
do
  local r = run(keys({ 0, F.f5 }, "\n"), { disk = { ["/home/a.txt"] = "line one" }, fullDisk = true })
  test("a copy onto a full disk reports it", r.screen:find("Copy failed", 1, true) ~= nil)
  test("and leaves no empty copy behind", r.disk["/home/a.txt.bak"] == nil)
  test("the original is untouched", r.disk["/home/a.txt"] == "line one")
end

--! PaneUI had a copy and a move of its own, without what `cp` and `mv` learned
--! in TOS: a copy that failed had already emptied the file it was to replace.
print("=== copy and move keep the file they replace ===")
test("TOS's fake disks are here", bench ~= nil)
if bench then
  local F6, BACK = { 0, 64 }, { 8, 14 }
  --- The prompt opens with a path in it; take that away and type another.
  local function instead(n, text)
    local out = {}
    for i = 1, n do out[i] = BACK end
    for _, k in ipairs(keys(text)) do out[#out + 1] = k end
    return table.unpack(out)
  end
  local function session(disks, ...)
    local input = {}
    for _, k in ipairs({ ... }) do input[#input + 1] = k end
    return run(input, { mounts = disks })
  end
  local down = { 0, 208 }
  local BAK, SELF = #"/home/a.txt.bak", #"/home/a.txt"

  -- Overwriting, on a disk that fills up.
  local d = bench.newDisk({}); d.saysFull = true
  d.put("/home/a.txt", ("new "):rep(1000)); d.put("/home/b.txt", "the old one")
  d.opts.room = 100
  local r = session({ ["/"] = d }, { 0, F.f5 }, instead(BAK, "/home/b.txt\ny"))
  test("a copy that does not fit leaves the old file", d.data("/home/b.txt") == "the old one", d.data("/home/b.txt"))
  test("...and says that it failed", r.screen:find("Copy failed", 1, true) ~= nil)
  test("...and leaves nothing half written behind", #d.list("/home") == 2, table.concat(d.list("/home"), " "))
  d.opts.room = nil
  session({ ["/"] = d }, { 0, F.f5 }, instead(BAK, "/home/b.txt\ny"))
  test("with room it replaces it", d.data("/home/b.txt") == ("new "):rep(1000) and #d.list("/home") == 2)
  d.put("/home/b.txt", "again")
  session({ ["/"] = d }, { 0, F.f5 }, instead(BAK, "/home/b.txt\nn"))
  test("No leaves it", d.data("/home/b.txt") == "again")

  -- Between two disks, the other one full.
  local home, other = bench.newDisk({}), bench.newDisk({})
  home.put("/home/a.txt", "precious words"); other.put("/b.txt", "old"); home.put("/mnt/usb")
  other.saysFull = true; other.opts.room = 4
  r = session({ ["/"] = home, ["/mnt/usb"] = other }, F6, instead(SELF, "/mnt/usb/b.txt\ny"))
  test("a move to a full disk keeps both", home.data("/home/a.txt") == "precious words"
    and other.data("/b.txt") == "old", tostring(home.data("/home/a.txt")) .. " " .. tostring(other.data("/b.txt")))
  test("...and says that it failed", r.screen:find("Move failed", 1, true) ~= nil)
  r = session({ ["/"] = home, ["/mnt/usb"] = other }, F6, instead(SELF, "/mnt/usb/c.txt\n"))
  test("to a new name there, no piece of it is left", home.data("/home/a.txt") == "precious words"
    and other.data("/c.txt") == nil, other.data("/c.txt"))
  other.opts.room = nil
  local remove = home.remove
  home.remove = function() return nil, "locked" end
  r = session({ ["/"] = home, ["/mnt/usb"] = other }, F6, instead(SELF, "/mnt/usb/c.txt\n"))
  test("an original that will not go is not called moved", r.screen:find("Moved", 1, true) == nil
    and r.screen:find("could not be removed", 1, true) ~= nil and other.data("/c.txt") == "precious words")
  r = session({ ["/"] = home, ["/mnt/usb"] = other }, { 0, F.f8 }, { 121, 21 })
  test("nor a delete that was refused deleted", r.screen:find("Deleted", 1, true) == nil
    and r.screen:find("Delete failed", 1, true) ~= nil)
  home.remove = remove

  -- One file under two spellings: a server on Windows or macOS.
  local w = bench.newDisk({ nocase = true })
  w.put("/home/a.txt", "the only copy")
  r = session({ ["/"] = w }, F6, instead(SELF, "/home/A.txt\ny"))
  test("another case of its name is a rename", w.data("/home/a.txt") == "the only copy"
    and w.nameOf("/home/a.txt") == "/home/A.txt", tostring(w.data("/home/a.txt")) .. " " .. tostring(w.nameOf("/home/a.txt")))
  w.put("/home/a.txt", "the only copy")
  session({ ["/"] = w }, { 0, F.f5 }, instead(BAK, "/home/A.TXT\ny"))
  test("a file copied onto itself keeps what is in it", w.data("/home/a.txt") == "the only copy", w.data("/home/a.txt"))

  -- Where it goes.
  local p = bench.newDisk({})
  p.put("/home/a.txt", "x"); p.put("/home/box"); p.put("/home/box/a.txt", "in the box")
  session({ ["/"] = p }, down, { 0, F.f5 }, instead(BAK, "copy.txt\n"))
  test("a name alone means this folder", p.data("/home/copy.txt") == "x" and p.data("/copy.txt") == nil)
  r = session({ ["/"] = p }, down, F6, instead(SELF, "box\nn"))
  test("a folder means into it, and asks before it replaces", p.data("/home/box/a.txt") == "in the box"
    and p.data("/home/a.txt") == "x")
  session({ ["/"] = p }, down, F6, instead(SELF, "box\ny"))
  test("...and Yes does it", p.data("/home/box/a.txt") == "x" and p.data("/home/a.txt") == nil)
  r = session({ ["/"] = p }, F6, instead(#"/home/box", "box/inner\n"))
  test("a folder does not go into itself", p.data("/home/box") == "<dir>" and p.data("/home/box/a.txt") == "x"
    and r.screen:find("into itself", 1, true) ~= nil)

  -- The editor writes over a file too.
  local e = bench.newDisk({}); e.saysFull = true
  e.put("/home/a.txt", "what was there"); e.opts.room = 3
  r = session({ ["/"] = e }, { 0, F.f4 }, { 33, 2 }, { 19, 31 })
  test("a save that does not fit leaves the file as it was", e.data("/home/a.txt") == "what was there",
    e.data("/home/a.txt"))
  test("...says so, and keeps the tab unsaved", r.screen:find("Save failed", 1, true) ~= nil
    and r.screen:find("[+]", 1, true) ~= nil)
  -- Opening and saving undo each other: the last newline went at every save.
  local n = bench.newDisk({})
  for _, text in ipairs({ "one\ntwo\n", "one\ntwo", "one\n\n", "\n" }) do
    n.put("/home/a.txt", text)
    session({ ["/"] = n }, { 0, F.f4 }, { 33, 2 }, { 19, 31 })
    test(("saving %q changes what was typed and nothing else"):format(text),
      n.data("/home/a.txt") == "!" .. text, n.data("/home/a.txt"))
  end
  -- It reads 64 KB of a file, and saved those.
  local big = ("line of a long log\n"):rep(5000)
  local l = bench.newDisk({}); l.put("/home/a.txt", big)
  r = session({ ["/"] = l }, { 0, F.f4 }, { 33, 2 }, { 19, 31 })
  test("a file too long to be read whole is not cut by a save", l.data("/home/a.txt") == big, #l.data("/home/a.txt"))
  r = session({ ["/"] = l }, { 0, F.f4 })
  test("...it is not opened, and that is said", r.screen:find("EDIT: ", 1, true) == nil
    and r.screen:find("too big", 1, true) ~= nil)
  local open = l.open
  l.put("/home/a.txt", "short"); l.open = function(p, mode)
    if (mode or "r"):sub(1, 1) == "r" then return nil, "read error" end
    return open(p, mode)
  end
  session({ ["/"] = l }, { 0, F.f4 }, { 33, 2 }, { 19, 31 })
  test("nor one that cannot be read replaced by nothing", l.data("/home/a.txt") == "short", l.data("/home/a.txt"))
end

print("=== a command runs in the folder on the screen ===")
if bench then
  local ENTER = { 13, 28 }
  local d = bench.newDisk({})
  d.put("/home/box"); d.put("/home/box/x.txt", "inner"); d.put("/home/x.txt", "outer")
  local r = run(keys(ENTER, "rm x.txt\n"), { mounts = { ["/"] = d } })
  --! It ran in the folder PaneUI was started from, whatever the prompt said:
  --! on a headless OpenOS machine this deleted the other x.txt (2026-12-26).
  test("rm in a folder that was opened", r.ran:find("/home/box$ rm x.txt", 1, true) == 1, r.ran)
  test("...and the shell it came from is where it was", r.wd == "/home", r.wd)
  r = run(keys(ENTER, "cd ..\n", "ls\n"), { mounts = { ["/"] = d } })
  test("cd goes from the folder on the screen", r.ran:find("/home$ ls", 1, true) == 1, r.ran)
  r = run(keys(ENTER, { 0, 67 }), { mounts = { ["/"] = d } })
  test("the F9 shell starts there too", r.ran:find("/home/box$ /bin/sh", 1, true) == 1, r.ran)
  -- The disk is pulled out: there is no such folder to run it in.
  local usb = bench.newDisk({}); usb.put("/sub"); usb.put("/sub/y.txt", "y")
  local all = { ["/"] = d, ["/mnt/usb"] = usb }
  d.put("/mnt/usb")
  r = run(keys("cd /mnt/usb/sub\n", { signal = "component_removed" }, "rm x.txt\n", "cd /home\n", "ls\n"),
    { mounts = all, onSignal = function() all["/mnt/usb"] = bench.newDisk({}) end })
  test("not in another one when that folder is gone", r.ran:find("rm", 1, true) == nil, r.ran)
  test("...and cd still leaves it", r.ran:find("/home$ ls", 1, true) == 1, r.ran)
end

print("=== ^C does not throw unsaved work away ===")
do
  local r = run(keys({ 0, F.f4 }, "n.txt\n", "hi", { signal = "interrupted" }, "y"))
  test("it asks, and Yes saves", r.disk["/home/n.txt"] == "hi", r.disk["/home/n.txt"])
  local a, b = ctrlQ()
  r = run(keys({ 0, F.f4 }, "n.txt\n", "hi", { signal = "interrupted" }, a, b, "!"))
  test("...and Cancel stays", r.screen:find("hi!", 1, true) ~= nil)
  r = run(keys({ signal = "interrupted" }, "x"))
  test("with nothing unsaved it quits", r.left == 1 and r.rc == 0)
end

print("=== text in other alphabets ===")
if bench then
  local LEFT, RIGHT, BACK, DEL, SAVE = { 0, 203 }, { 0, 205 }, { 8, 14 }, { 127, 211 }, { 19, 31 }
  local function edited(text, ...)
    local d = bench.newDisk({}); d.put("/home/a.txt", text)
    local r = run(keys({ 0, F.f4 }, ...), { mounts = { ["/"] = d } })
    return d.data("/home/a.txt"), r.screen
  end
  local s = edited("caf\195\169!", RIGHT, RIGHT, RIGHT, RIGHT, BACK, SAVE)
  test("Backspace takes the whole letter", s == "caf!", ("%q"):format(s))
  s = edited("\195\169a", DEL, SAVE)
  test("...and so does Delete", s == "a", ("%q"):format(s))
  s = edited("\195\169\195\169", RIGHT, "x", SAVE)
  test("Right steps over one letter", s == "\195\169x\195\169", ("%q"):format(s))
  s = edited("\195\169\195\169", { 0, 207 }, LEFT, "x", SAVE)
  test("...and Left", s == "\195\169x\195\169", ("%q"):format(s))
  s = edited("\195\169\195\169\nabc", { 0, 208 }, RIGHT, { 0, 200 }, "x", SAVE)
  test("Up lands beside a letter, not in one", s == "\195\169x\195\169\nabc", ("%q"):format(s))
  s = edited("", { 1103, 44 }, { 1078, 39 }, SAVE)
  test("letters of another alphabet can be typed", s == "\209\143\208\182", ("%q"):format(s))
  local bad = edited("a\255\254b", { 0, 207 }, BACK, SAVE)
  test("bytes that are no text at all are left alone", bad == "a\255\254", ("%q"):format(bad))
  local _, scr = edited("-- \195\169\195\169 end", { 0, 207 })
  test("the line is drawn whole", scr:find("\195\169\195\169 end", 1, true) ~= nil)
  local r = run(keys({ 0, F.f4 }), { disk = { ["/home/a.lua"] = "x = '\195\169\195\169' + 1" } })
  test("...by the highlighter too", r.screen:find("x = '\195\169\195\169' + 1", 1, true) ~= nil)
  r = run(keys({ 1103, 44 }, { 1078, 39 }, { 8, 14 }))
  test("the command line takes them", r.screen:find("$ \209\143_", 1, true) ~= nil)
  r = run(keys({ 0, F.f4 }, { 1103, 44 }, ".txt\n", "hi", SAVE))
  test("...and so does a file's name", r.disk["/home/\209\143.txt"] == "hi")
end

print("=== what does not fit on the screen ===")
do
  local long = ("abcdefghi "):rep(20)
  local r = run(keys({ 0, F.f4 }, { 0, 207 }, "THE END"), { disk = { ["/home/a.txt"] = long } })
  test("the end of a long line can be seen while typing there", r.screen:find("THE END", 1, true) ~= nil)
  r = run(keys({ 0, F.f4 }, { 0, 207 }, "THE END"), { disk = { ["/home/a.lua"] = "local s = '" .. long } })
  test("...in a Lua file too", r.screen:find("THE END", 1, true) ~= nil)
  r = run(keys({ 0, F.f4 }, { 0, 207 }, "THE END", { 0, 199 }), { disk = { ["/home/a.txt"] = long } })
  test("...and Home goes back to its beginning", r.screen:find(" abcdefghi abc", 1, true) ~= nil)

  local deep = "a_rather_long_name_for_a_file_that_somebody_keeps.txt"
  r = run(keys({ 0, F.f5 }, { 8, 14 }, { 8, 14 }, { 8, 14 }, { 8, 14 }, "2\n"),
    { disk = { ["/home/" .. deep] = "x" }, W = 50, H = 16 })
  test("a path longer than the row can be typed to its end", r.disk["/home/" .. deep .. "2"] == "x")

  local log = ("a line of the log\n"):rep(5000)
  r = run(keys({ 13, 28 }), { disk = { ["/home/a.txt"] = log } })
  test("a file shown in part is said to be", r.screen:find("Only the first 64.0K of 87.9K", 1, true) ~= nil)
  r = run(keys({ 0, F.f3 }), { disk = { ["/home/a.png"] = "x" } })
  test("F3 on what it will not show says so", r.screen:find("binary", 1, true) ~= nil)

  r = run(keys({ 0, F.f1 }, { 0, 209 }))
  test("help goes on past the first screen", r.screen:find("HELP", 1, true) ~= nil
    and r.screen:find("EDITOR", 1, true) ~= nil)
  r = run(keys({ 0, F.f1 }, { 0, 207 }))
  test("...to its last line", r.screen:find("Close current tab", 1, true) ~= nil)
  r = run(keys(), { W = 50, H = 16 })
  test("the smallest screen still says how to quit", r.screen:find("10Quit", 1, true) ~= nil)
end

print("=== a folder is not a file ===")
if bench then
  local d = bench.newDisk({})
  d.put("/home/box"); d.put("/home/box/x.txt", "x")
  local r = run(keys({ 0, F.f8 }), { mounts = { ["/"] = d } })
  test("deleting one says what goes with it", r.screen:find("everything in it", 1, true) ~= nil)
  test("...and it is still there until Yes", d.data("/home/box/x.txt") == "x")
end

print(string.format("\nResults: %d passed, %d failed", passed, failed))
if failed > 0 then
  print("*** TESTS FAILED ***"); os.exit(1)
end
print("All tests passed.")
