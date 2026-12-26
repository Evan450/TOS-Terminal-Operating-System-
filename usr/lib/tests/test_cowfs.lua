-- ╔════════════════════════════════════════════════════════════════╗
-- ║  Regression Test: the copy-on-write overlay                    ║
-- ║                                                                ║
-- ║  Two filesystems as one: reads fall through, every write lands ║
-- ║  on upper, and lower is never touched. The hazard is the       ║
-- ║  whiteout, a file that hides another, so a name that could     ║
-- ║  forge one has to be refused. Two in-memory proxies shaped     ║
-- ║  like OC's filesystem component, including its refusal to      ║
-- ║  rename over an existing file.                                 ║
-- ╚════════════════════════════════════════════════════════════════╝
-- Run: lua usr/lib/tests/test_cowfs.lua   (from TOS-Dev)

local passed, failed = 0, 0
local function test(name, cond, detail)
  if cond then passed = passed + 1; print("  PASS: " .. name)
  else
    failed = failed + 1
    print("  FAIL: " .. name .. (detail ~= nil and ("  (" .. tostring(detail) .. ")") or ""))
  end
end

package.path = "tos/?.lua;tos/?/init.lua;TOS-Dev/tos/?.lua;TOS-Dev/tos/?/init.lua;" .. package.path
local cowfs = require("kernel.cowfs")

local function disk(files, dirs, label)
  local px = { address = label, files = files, dirs = dirs or {}, writes = 0 }
  px.dirs["/"] = true
  local handles, nextH = {}, 1
  local function isDir(p) return px.dirs[p] == true end
  function px.exists(p) return files[p] ~= nil or isDir(p) end
  function px.isDirectory(p) return isDir(p) end
  function px.size(p) return files[p] and #files[p] or 0 end
  function px.lastModified() return 1000 end
  --! With px.cap set the disk is that big, and says no as OC's does: a write
  --! that does not fit answers nil and a reason, and a new file costs FILE.
  local FILE = 16
  function px.spaceTotal() return px.cap or 1000000 end
  function px.spaceUsed()
    local n = 0
    for _, d in pairs(files) do n = n + #d + FILE end
    return n
  end
  function px.makeDirectory(p)
    if px.exists(p) or (px.cap and px.spaceUsed() + FILE > px.cap) then return false end
    px.dirs[p] = true; px.writes = px.writes + 1; return true
  end
  -- With everything in it, as OC does.
  function px.remove(p)
    px.writes = px.writes + 1
    if files[p] then files[p] = nil; return true end
    if not isDir(p) then return false end
    for _, t in ipairs({ files, px.dirs }) do
      local gone = {}
      for k in pairs(t) do if k == p or k:sub(1, #p + 1) == p .. "/" then gone[#gone + 1] = k end end
      for _, k in ipairs(gone) do t[k] = nil end
    end
    return true
  end
  function px.rename(a, b)
    if px.exists(b) or not files[a] then return false end
    files[b], files[a] = files[a], nil
    px.writes = px.writes + 1
    return true
  end
  function px.list(p)
    local out, prefix = {}, p == "/" and "/" or (p .. "/")
    local seen = {}
    local function add(path, slash)
      local rest = path:sub(#prefix + 1)
      if path:sub(1, #prefix) == prefix and rest ~= "" then
        local name = rest:match("^[^/]+")
        local nested = rest:find("/", 1, true) ~= nil
        local e = name .. ((slash or nested) and "/" or "")
        if not seen[name] then seen[name] = true; out[#out + 1] = e end
      end
    end
    for f in pairs(files) do add(f, false) end
    for d in pairs(px.dirs) do if d ~= "/" then add(d, true) end end
    return out
  end
  function px.open(p, mode)
    if mode == "r" and not files[p] then return nil, p end
    if mode ~= "r" then
      if px.cap and not files[p] and px.spaceUsed() + FILE > px.cap then
        return nil, "not enough space"
      end
      px.writes = px.writes + 1
      if mode == "w" or not files[p] then files[p] = "" end
    end
    local id = nextH
    nextH = nextH + 1
    handles[id] = { p = p, pos = 1 }
    return id
  end
  function px.read(id, n)
    local st = handles[id]
    local data = files[st.p]
    if st.pos > #data then return nil end
    local c = data:sub(st.pos, st.pos + n - 1)
    st.pos = st.pos + #c
    return c
  end
  function px.write(id, d)
    local st = handles[id]
    if px.cap and px.spaceUsed() + #d > px.cap then return nil, "not enough space" end
    files[st.p] = files[st.p] .. d
    return true
  end
  function px.seek(id, _, off) handles[id].pos = off + 1; return off end
  function px.close(id) handles[id] = nil; return true end
  return px
end

local function read(px, p)
  local h = px.open(p, "r")
  if not h then return nil end
  local parts = {}
  while true do
    local c = px.read(h, 4096)
    if not c then break end
    parts[#parts + 1] = c
  end
  px.close(h)
  return table.concat(parts)
end
local function write(px, p, text, mode)
  local h, err = px.open(p, mode or "w")
  if not h then return nil, err end
  px.write(h, text)
  px.close(h)
  return true
end
local function has(list, name)
  for _, n in ipairs(list or {}) do if n == name or n == name .. "/" then return true end end
  return false
end
local function fresh()
  local lower = disk({ ["/base.txt"] = "from lower", ["/lib/a.lua"] = "A", ["/lib/b.lua"] = "B" },
    { ["/lib"] = true }, "lower")
  local upper = disk({}, {}, "upper")
  return lower, upper, cowfs.new(lower, upper)
end

print("=== reads fall through ===")
print()
do
  local lower, upper, ov = fresh()
  test("a lower file is there", ov.exists("/base.txt"))
  test("and reads", read(ov, "/base.txt") == "from lower")
  test("its size is lower's", ov.size("/base.txt") == 10)
  test("a lower directory is a directory", ov.isDirectory("/lib"))
  test("a listing shows it", has(ov.list("/"), "lib") and has(ov.list("/"), "base.txt"))
  test("a missing file is missing", not ov.exists("/nope"))
  test("and does not open", ov.open("/nope", "r") == nil)
  test("reading wrote nothing", lower.writes == 0 and upper.writes == 0)
end

print()
print("=== writes land on upper ===")
print()
do
  local lower, upper, ov = fresh()
  write(ov, "/new.txt", "fresh")
  test("a new file is readable", read(ov, "/new.txt") == "fresh")
  test("it is on upper", upper.files["/new.txt"] == "fresh")
  test("and not on lower", lower.files["/new.txt"] == nil)

  write(ov, "/base.txt", "changed")
  test("changing a lower file shows the change", read(ov, "/base.txt") == "changed")
  test("and lower still has the original", lower.files["/base.txt"] == "from lower")

  write(ov, "/lib/a.lua", "++", "a")
  test("append brings the file up first", read(ov, "/lib/a.lua") == "A++", read(ov, "/lib/a.lua"))
  test("lower is not touched by it", lower.files["/lib/a.lua"] == "A" and lower.writes == 0)
  test("a write under a lower-only directory makes it on upper", upper.dirs["/lib"] == true)
  test("a listing merges both, once each", #ov.list("/lib") == 2, #ov.list("/lib"))
  for _, half in ipairs({ { "lower", lower, 1 }, { "upper", upper, 2 } }) do
    local real = half[2].list
    half[2].list = function() return nil, "read error" end
    local names, why = ov.list("/lib")
    half[2].list = real
    test("what " .. half[1] .. " cannot list is said, beside what the other has",
      #names == half[3] and why == "read error", tostring(#names) .. " " .. tostring(why))
  end
  test("a whole listing has nothing beside it", select(2, ov.list("/lib")) == nil)
end

print()
print("=== removing ===")
print()
do
  local lower, upper, ov = fresh()
  test("a lower file can be removed", ov.remove("/base.txt") == true)
  test("it is gone from the overlay", not ov.exists("/base.txt") and read(ov, "/base.txt") == nil)
  test("from the listing too", not has(ov.list("/"), "base.txt"))
  test("lower still has it", lower.files["/base.txt"] == "from lower")
  test("the whiteout never shows", not has(ov.list("/"), cowfs.WHITEOUT .. "base.txt"))

  write(ov, "/base.txt", "again")
  test("writing it again brings it back", read(ov, "/base.txt") == "again")
  test("and the whiteout is gone", upper.files["/" .. cowfs.WHITEOUT .. "base.txt"] == nil)

  --! A disk removes a directory with everything in it, and `rm -r` and the
  --! trash count on that. This refused, so `rm -r` said "Trashed" and the
  --! directory stayed.
  write(ov, "/lib/c.lua", "C")
  test("a directory goes with everything in it, as on a disk",
    ov.remove("/lib") == true and not ov.exists("/lib"))
  test("and hides what was under it", not ov.exists("/lib/a.lua") and lower.files["/lib/a.lua"] == "A")
  test("and takes what the layer had there", not ov.exists("/lib/c.lua") and upper.files["/lib/c.lua"] == nil)

  test("a directory of the same name can be made again", ov.makeDirectory("/lib") == true)
  test("and is empty", ov.isDirectory("/lib") and #ov.list("/lib") == 0, table.concat(ov.list("/lib"), " "))
  test("the old files do not come back", not ov.exists("/lib/a.lua") and read(ov, "/lib/b.lua") == nil)
  write(ov, "/lib/a.lua", "new")
  test("it holds what is put in it", read(ov, "/lib/a.lua") == "new" and #ov.list("/lib") == 1)
  test("and goes again", ov.remove("/lib") == true and not ov.exists("/lib"))
end
do
  local lower, upper, ov = fresh()
  ov.remove("/lib")
  write(ov, "/lib/sub/x.lua", "x")
  test("writing under a removed directory does not bring its files back",
    read(ov, "/lib/sub/x.lua") == "x" and not ov.exists("/lib/a.lua"))
  ov.remove("/lib")
  write(ov, "/lib", "a file now")
  test("nor does a file in its place", read(ov, "/lib") == "a file now" and not ov.exists("/lib/a.lua"))
end

print()
print("=== a layer with no room ===")
print()
do
  local lower, upper, ov = fresh()
  lower.files["/big.log"] = ("line\n"):rep(200)
  write(ov, "/fill", ("f"):rep(500))
  upper.cap = 1000
  local h, why = ov.open("/big.log", "a")
  test("an append that cannot bring the file up is refused", h == nil and why ~= nil, why)
  test("the file is whole", #(read(ov, "/big.log") or "") == 1000, #(read(ov, "/big.log") or ""))
  test("and no part of it is on the layer", upper.files["/big.log"] == nil)
  local ok = ov.rename("/big.log", "/old.log")
  test("nor is a rename made", ok ~= true and #(read(ov, "/big.log") or "") == 1000
    and not ov.exists("/old.log"))

  -- Full to the last byte: there is no room even to note a removal.
  write(ov, "/base.txt", "mine")
  upper.cap = upper.spaceUsed()
  test("a removal that cannot be noted is refused", ov.remove("/lib/a.lua") ~= true)
  test("and the file is still there", read(ov, "/lib/a.lua") == "A")
  test("a file the layer changed makes its own room", ov.remove("/base.txt") == true
    and not ov.exists("/base.txt"), tostring(read(ov, "/base.txt")))
  upper.cap = upper.spaceUsed()
  test("a directory that cannot be made does not bring back the file it would replace",
    ov.makeDirectory("/base.txt") ~= true and not ov.exists("/base.txt"))
  test("nor does a file under it", ov.open("/base.txt/x", "w") == nil and not ov.exists("/base.txt"))
end

do
  --! fs asks whether the new contents fit before it empties the old file, and
  --! counts the old one's bytes as room it gives back. A file of the real root
  --! gives the layer nothing back.
  package.loaded["component"] = { list = function() return function() end end, proxy = function() end }
  package.loaded["kernel.process"] = { yieldCooperative = function() end }
  local fs = require("kernel.fs")
  local lower, upper, ov = fresh()
  fs.init(ov)
  lower.files["/plan"] = ("p"):rep(600)
  write(ov, "/fill", ("f"):rep(500))
  upper.cap = 1000
  local ok, why = fs.writeFile("/plan", ("n"):rep(601))
  test("a save the layer has no room for is refused", ok == false, why)
  test("and the old file still shows", fs.readFile("/plan") == ("p"):rep(600), #(fs.readFile("/plan") or ""))
  test("one it has room for is made", fs.writeFile("/plan", ("n"):rep(300)) == true
    and fs.readFile("/plan") == ("n"):rep(300))
  test("and the layer's own file does make room", fs.writeFile("/plan", ("m"):rep(450)) == true
    and fs.readFile("/plan") == ("m"):rep(450))
end

print()
print("=== a file is no directory, and a directory no file ===")
print()
do
  --! Each half of the overlay sees only what it holds, so upper would make a
  --! file where only lower has a directory, and a directory where only lower
  --! has a file. The one that was there vanished behind it.
  local lower, upper, ov = fresh()
  test("a directory is not opened for writing", ov.open("/lib", "w") == nil)
  test("nor for appending", ov.open("/lib", "a") == nil)
  test("and is still there", ov.isDirectory("/lib") and read(ov, "/lib/a.lua") == "A")
  test("a name under a file is not made", ov.open("/base.txt/x", "w") == nil)
  test("nor a directory", ov.makeDirectory("/base.txt/d") ~= true)
  write(ov, "/mine.txt", "m")
  test("nor a move into one", ov.rename("/mine.txt", "/base.txt/mine.txt") ~= true
    and read(ov, "/mine.txt") == "m")
  test("and the file is still there", read(ov, "/base.txt") == "from lower")
end

print()
print("=== the whiteout hazard ===")
print()
do
  local lower, upper, ov = fresh()
  local forged = "/" .. cowfs.WHITEOUT .. "base.txt"
  test("a whiteout cannot be created by name", ov.open(forged, "w") == nil)
  test("so the file it would hide is still there", ov.exists("/base.txt"))
  test("nor by makeDirectory", ov.makeDirectory(forged) ~= true and ov.exists("/base.txt"))
  write(ov, "/plain.txt", "x")
  test("nor by rename", ov.rename("/plain.txt", forged) ~= true and ov.exists("/base.txt"))
  test("nor through a directory of that name",
    ov.open("/" .. cowfs.WHITEOUT .. "d/x", "w") == nil)
  test("a read of one finds nothing", ov.open(forged, "r") == nil and not ov.exists(forged))

  -- On lower it is an ordinary file, and it hides nothing.
  local low2 = disk({ ["/.cfsdel.x"] = "just a file", ["/x"] = "real" }, {}, "low")
  local ov2 = cowfs.new(low2, disk({}, {}, "up"))
  test("a lower file of that name hides nothing", read(ov2, "/x") == "real")
end

print()
print("=== rename ===")
print()
do
  local lower, upper, ov = fresh()
  test("a lower file can be renamed", ov.rename("/base.txt", "/moved.txt") == true)
  test("it is at the new name", read(ov, "/moved.txt") == "from lower")
  test("and not at the old", not ov.exists("/base.txt"))
  test("lower did not change", lower.files["/base.txt"] == "from lower")
  test("onto something that exists is refused, as OC does", ov.rename("/moved.txt", "/lib/a.lua") ~= true)
  test("onto itself is nothing to do", ov.rename("/moved.txt", "/moved.txt") == true
    and read(ov, "/moved.txt") == "from lower")
  test("a lower directory is refused with a reason",
    select(2, ov.rename("/lib", "/lib2")) ~= nil)
end

print()
print("=== going back ===")
print()
do
  local lower, upper, ov = fresh()
  write(ov, "/base.txt", "changed")
  write(ov, "/new.txt", "added")
  ov.remove("/lib/a.lua")
  local ch = ov.changes()
  local seen = {}
  for _, c in ipairs(ch) do seen[c.path] = c.removed and "removed" or "changed" end
  test("it can say what changed", seen["/base.txt"] == "changed" and seen["/new.txt"] == "changed")
  test("and what it hides", seen["/lib/a.lua"] == "removed", seen["/lib/a.lua"])
  cowfs.wipe(upper)
  test("wiped, the lower file is back", read(ov, "/base.txt") == "from lower")
  test("the removed one too", read(ov, "/lib/a.lua") == "A")
  test("and the new one is gone", not ov.exists("/new.txt"))
end

print()
print("=== a handle is a handle ===")
print()
do
  local _, _, ov = fresh()
  test("a bad handle is an error, not a crash", ov.read(99, 10) == nil)
  local h = ov.open("/base.txt", "r")
  test("open handles are counted", ov.openHandles() == 1)
  ov.close(h)
  test("and closed", ov.openHandles() == 0)
end

print()
print("=== the root, at boot ===")
print()
local function machine(cfg, readOnly)
  local lower = disk({ ["/base.txt"] = "from lower", ["/tos/kernel/k.lua"] = "kernel" },
    { ["/etc"] = true, ["/tos"] = true, ["/tos/kernel"] = true }, "aaaaaaaa-1111")
  if cfg then lower.files[cowfs.CONFIG] = cfg end
  lower.isReadOnly = function() return readOnly == true end
  lower.getLabel = function() return "system" end
  local scratch = disk({ ["/mine.txt"] = "not the layer's" }, {}, "bbbbbbbb-2222")
  return lower, scratch, function(addr) return addr == "bbbbbbbb-2222" and scratch or nil end
end
do
  local lower, _, proxyOf = machine(nil)
  test("no config and no choice is no overlay", cowfs.boot(lower, nil, proxyOf) == nil)
end
do
  local lower, scratch, proxyOf = machine("disk=bbbbbbbb-2222\n")
  local root, st = cowfs.boot(lower, nil, proxyOf)
  test("the config names the disk", root ~= nil and st.disk == "bbbbbbbb-2222" and st.reset == false)
  test("the root keeps the boot disk's address", root.address == "aaaaaaaa-1111")
  test("and its label", root.getLabel() == "system")
  test("and is the shape fs and hal look for", root.type == "filesystem")
  write(root, "/new.txt", "kept")
  test("a write lands in the layer", scratch.files["/tos-overlay/aaaaaaaa/new.txt"] == "kept")
  test("not on the real disk", lower.files["/new.txt"] == nil)
  test("nothing else on the disk is touched", scratch.files["/mine.txt"] == "not the layer's")
  root.remove("/base.txt")
  test("the real file is still there", lower.files["/base.txt"] == "from lower")

  local again = cowfs.boot(lower, nil, proxyOf)
  test("the layer survives a reboot", read(again, "/new.txt") == "kept")
  test("and so does a removal", not again.exists("/base.txt"))
end
do
  local lower, scratch, proxyOf = machine("disk=bbbbbbbb-2222\nreset=1\n")
  local root, st = cowfs.boot(lower, nil, proxyOf)
  test("reset is read", st.reset == true)
  write(root, "/new.txt", "gone next boot")
  root.remove("/base.txt")
  local again = cowfs.boot(lower, nil, proxyOf)
  test("reset forgets a write", not again.exists("/new.txt"))
  test("and a removal", read(again, "/base.txt") == "from lower")
  test("and nothing else on that disk", scratch.files["/mine.txt"] == "not the layer's")
end
do
  local lower, _, proxyOf = machine("disk=bbbbbbbb-2222\n")
  local root, st = cowfs.boot(lower, nil, proxyOf)
  write(root, "/new.txt", "x")
  test("drop asks for the next boot", cowfs.drop(st) == true)
  test("and leaves this one alone", read(root, "/new.txt") == "x")
  local again, st2 = cowfs.boot(lower, nil, proxyOf)
  test("the layer goes once", not again.exists("/new.txt"))
  write(again, "/later.txt", "y")
  local third = cowfs.boot(lower, nil, proxyOf)
  test("and only once", read(third, "/later.txt") == "y" and st2.reset == false)
end
do
  local lower, _, proxyOf = machine("disk=cccccccc-3333\n")
  local root, st = cowfs.boot(lower, nil, proxyOf)
  test("a disk that is gone boots on the real root", root == nil)
  test("and says which, and whether it was a reset", st.missing == "cccccccc-3333" and st.reset == false)
end
do
  local lower, _, proxyOf = machine(nil, true)
  local root = cowfs.boot(lower, "bbbbbbbb-2222", proxyOf)
  test("the read-only offer needs no config", root ~= nil)
  test("a read-only disk runs writable", root.isReadOnly() == false and write(root, "/etc/users.dat", "x"))
  test("and the disk was never written", lower.writes == 0)
end
do
  test("a config is parsed, not run", cowfs.parseConfig("disk=abc-1\nreset=1\n") == "abc-1"
    and select(2, cowfs.parseConfig("disk=abc-1\n")) == false)
  test("rubbish names no disk", cowfs.parseConfig("os.execute('x')") == nil
    and cowfs.parseConfig(nil) == nil)
  local lower = machine(nil)
  test("a config can be saved", cowfs.saveConfig(lower, "bbbb", true) == true)
  test("and read back", cowfs.parseConfig(lower.files[cowfs.CONFIG]) == "bbbb"
    and select(2, cowfs.parseConfig(lower.files[cowfs.CONFIG])) == true)
  test("over an old one, with no temp file left", cowfs.saveConfig(lower, "cccc") == true
    and cowfs.parseConfig(lower.files[cowfs.CONFIG]) == "cccc"
    and lower.files[cowfs.CONFIG .. ".tmp"] == nil)
end

print()
print("=== merge ===")
print()
do
  local lower, _, proxyOf = machine("disk=bbbbbbbb-2222\n")
  local root, st = cowfs.boot(lower, nil, proxyOf)
  write(root, "/base.txt", "changed")
  write(root, "/lib/new.lua", "fresh")
  root.remove("/tos/kernel/k.lua")
  local n = cowfs.merge(st)
  test("every change is counted", n == 3, n)
  test("a change reaches the real disk", lower.files["/base.txt"] == "changed")
  test("a new file, directory and all", lower.files["/lib/new.lua"] == "fresh")
  test("and a removal", lower.files["/tos/kernel/k.lua"] == nil)
  test("no temp file", lower.files["/base.txt.tmp"] == nil)
end
do
  local lower, scratch, proxyOf = machine("disk=bbbbbbbb-2222\n")
  lower.files["/base.txt.tmp"] = "somebody's own"
  local root, st = cowfs.boot(lower, nil, proxyOf)
  root.makeDirectory("/empty")
  root.makeDirectory("/a")
  root.makeDirectory("/a/b")
  root.remove("/tos/kernel")
  root.makeDirectory("/tos/kernel")
  write(root, "/tos/kernel/k2.lua", "new kernel")
  write(root, "/base.txt", "changed")
  write(root, "/log", "one ")
  local log = root.open("/log", "a")

  local listed = {}
  for _, c in ipairs(root.changes()) do listed[c.path .. (c.removed and " -" or "")] = true end
  test("a new empty directory is a change", listed["/empty"] and listed["/a/b"])
  local n, err = cowfs.merge(st)
  test("the merge finishes", n ~= nil, err)
  test("an empty directory is merged", lower.isDirectory("/empty") and lower.isDirectory("/a/b"))
  test("a directory made in place of an old one replaces it",
    lower.files["/tos/kernel/k2.lua"] == "new kernel" and lower.files["/tos/kernel/k.lua"] == nil)
  test("a file that ends in .tmp is not the merge's to write over",
    lower.files["/base.txt.tmp"] == "somebody's own")
  test("a file in the layer that is still open stays in it",
    scratch.files["/tos-overlay/aaaaaaaa/log"] == "one ")
  --! `overlay merge` asks for a drop when it is done, which used to empty the
  --! layer at the next boot along with everything written since.
  test("a drop after a merge has nothing to forget", cowfs.drop(st) == true)
  root.write(log, "two")
  root.close(log)
  test("and takes what is written after", read(root, "/log") == "one two", read(root, "/log"))
  test("the rest has left the layer", scratch.files["/tos-overlay/aaaaaaaa/base.txt"] == nil
    and read(root, "/base.txt") == "changed")

  local again = cowfs.boot(lower, nil, proxyOf)
  test("and is there after a reboot", read(again, "/log") == "one two", read(again, "/log"))
end
do
  local lower, _, proxyOf = machine("disk=bbbbbbbb-2222\n")
  local root, st = cowfs.boot(lower, nil, proxyOf)
  write(root, "/base.txt", "changed")
  cowfs.merge(st)
  cowfs.drop(st)
  write(root, "/after.txt", "later")
  local again, st2 = cowfs.boot(lower, nil, proxyOf)
  test("so what is written before the reboot is kept", read(again, "/after.txt") == "later")
  test("and what was merged is still there", read(again, "/base.txt") == "changed")
  cowfs.merge(st2)
  write(again, "/more.txt", "x")
  cowfs.drop(st2)
  local third = cowfs.boot(lower, nil, proxyOf)
  test("a drop once there is something to forget still forgets it",
    not third.exists("/more.txt") and read(third, "/after.txt") == "later")
end
do
  local lower, _, proxyOf = machine("disk=bbbbbbbb-2222\n")
  local root, st = cowfs.boot(lower, nil, proxyOf)
  write(root, "/base.txt", "changed")
  local realWrite = lower.write
  lower.write = function() return nil, "disk full" end
  local n, err = cowfs.merge(st)
  lower.write = realWrite
  test("a merge that cannot write says so", n == nil and tostring(err):find("disk full", 1, true), err)
  test("and leaves the real file", lower.files["/base.txt"] == "from lower")
  test("and no temp file", lower.files["/base.txt.tmp"] == nil)
  test("and the change where it was", read(root, "/base.txt") == "changed")
  test("so it can be run again", cowfs.merge(st) == 1 and lower.files["/base.txt"] == "changed")
end

do
  local lower, _, proxyOf = machine("disk=bbbbbbbb-2222\n")
  local root, st = cowfs.boot(lower, nil, proxyOf)
  root.remove("/base.txt")
  root.makeDirectory("/base.txt")
  write(root, "/base.txt/in.txt", "in")
  local n, err = cowfs.merge(st)
  test("a directory made where a file was is merged", n ~= nil and lower.isDirectory("/base.txt")
    and lower.files["/base.txt/in.txt"] == "in", err)
end

do
  --! A disk that cannot list a folder answers nil. The merge then took the
  --! folder for one it had emptied, and removed it from the layer with the
  --! open file still in it.
  local lower, scratch, proxyOf = machine("disk=bbbbbbbb-2222\n")
  local root, st = cowfs.boot(lower, nil, proxyOf)
  root.makeDirectory("/d")
  write(root, "/d/log", "one ")
  local log = root.open("/d/log", "a")
  local list, changes = scratch.list, root.changes
  local found = root.changes()
  root.changes = function() return found end
  scratch.list = function(p) if p:match("/d/?$") then return nil end return list(p) end
  cowfs.merge(st)
  scratch.list, root.changes = list, changes
  pcall(root.write, log, "two")
  pcall(root.close, log)
  test("a folder of the layer that cannot be listed stays",
    read(root, "/d/log") == "one two", read(root, "/d/log"))
end

print()
print("=== the layer is never mounted ===")
print()
do
  --! Whoever can write the layer can shadow /tos/kernel, and a disk at /mnt is
  --! one a user can write to. Read from the source, because both refusals sit
  --! in modules this test has no kernel to run.
  local function source(rel)
    for _, base in ipairs({ "", "TOS-Dev/" }) do
      local h = io.open(base .. rel, "rb")
      if h then local s = h:read("a"); h:close(); return s end
    end
  end
  local dm = source("tos/kernel/diskmount.lua")
  test("diskmount passes over it", dm:find('if addr == layerAddr then return nil', 1, true) ~= nil)
  local kern = source("tos/kernel/init.lua")
  test("and is told which it is", kern:find("layerAddr = overlay and overlay.disk", 1, true) ~= nil)
  local sf = source("tos/kernel/securefs.lua")
  test("securefs.mount refuses it", sf:find("proxy.address == overlay.disk", 1, true) ~= nil)
  local cmd = source("tos/shell/panels/commands.lua")
  test("the command is root's", cmd:find('overlay  = { category = "extras", tier = 3', 1, true) ~= nil)
end

print()
print(string.format("Results: %d passed, %d failed", passed, failed))
if failed > 0 then print("*** TESTS FAILED ***"); os.exit(1) end
print("All tests passed.")
