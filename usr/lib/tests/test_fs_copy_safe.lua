-- ╔══════════════════════════════════════════════════════════════╗
-- ║  Regression Test: a copy that fails destroys nothing            ║
-- ║                                                                ║
-- ║   * `cp big.log old.log` on a full disk emptied old.log and     ║
-- ║     then failed; to a new name it left a part of the file       ║
-- ║     there, looking like a copy.                                 ║
-- ║   * On a Windows or macOS host, where notes.txt and NOTES.TXT   ║
-- ║     are one file, `cp notes.txt NOTES.TXT` opened the copy for  ║
-- ║     writing, which emptied the original, and said "Copied".     ║
-- ║   * `rm` of a file on a disk that cannot be written said it was ║
-- ║     in the trash while it was still where it had been, and a    ║
-- ║     refused move left half of it in .trash.                     ║
-- ║   * A disk's own reason for refusing a delete or a rename was   ║
-- ║     dropped on the way up.                                      ║
-- ║                                                                ║
-- ║  Drives the REAL kernel.fs and kernel.trash over disks that     ║
-- ║  have a size, a case rule and a write protection.               ║
-- ╚══════════════════════════════════════════════════════════════╝
-- Run: lua usr/lib/tests/test_fs_copy_safe.lua   (from TOS-Dev)

local passed, failed = 0, 0
local function eq(name, expected, actual)
  if expected == actual then passed = passed + 1; print("  PASS: " .. name)
  else
    failed = failed + 1
    print("  FAIL: " .. name .. "  (expected " .. tostring(expected):sub(1, 60)
      .. ", got " .. tostring(actual):sub(1, 60) .. ")")
  end
end
local function has(s, needle) return tostring(s):find(needle, 1, true) ~= nil end

package.path = "tos/?.lua;" .. package.path
package.loaded["component"] = { list = function() return function() end end, proxy = function() end }
package.loaded["computer"]  = { uptime = function() return 0 end, pullSignal = function() end }
package.loaded["kernel.process"] = { yieldCooperative = function() end }
local fs = require("kernel.fs")
local serialize = require("kernel.serialize")
local trash = require("kernel.trash")

-- opts: cap (bytes), fold (names differ by more than case or are one file),
-- ro (write-protected), stuck (a path that will not be removed, and why).
-- With `fold`, a path is looked up folded and listed as it was first written,
-- which is what a Windows host does.
local function newDisk(opts)
  local d = { address = tostring(opts), opts = opts, type = "filesystem" }
  local nodes = { ["/"] = { name = "", dir = true } }   -- key -> node
  local handles, nextH = {}, 1
  local function key(p)
    p = #p > 1 and p:gsub("/+$", "") or p
    return opts.fold and p:lower() or p
  end
  local function up(k) return k:match("^(.+)/[^/]+$") or "/" end
  function d.exists(p) return nodes[key(p)] ~= nil end
  function d.isDirectory(p) local n = nodes[key(p)] return n ~= nil and n.dir == true end
  function d.size(p) local n = nodes[key(p)] return n and n.data and #n.data or 0 end
  function d.lastModified() return 0 end
  function d.spaceTotal() return opts.cap or 1e6 end
  function d.spaceUsed()
    local n = 0
    for _, node in pairs(nodes) do n = n + (node.data and #node.data or 0) end
    return n
  end
  function d.isReadOnly() return opts.ro == true end
  function d.list(p)
    local k, out = key(p), {}
    for nk, node in pairs(nodes) do
      if nk ~= "/" and up(nk) == k then out[#out + 1] = node.name .. (node.dir and "/" or "") end
    end
    table.sort(out)
    return out
  end
  function d.makeDirectory(p)
    local k = key(p)
    if opts.ro or nodes[k] or not nodes[up(k)] then return false end
    nodes[k] = { name = p:match("[^/]+$"), dir = true }
    return true
  end
  function d.remove(p)
    local k = key(p)
    if opts.stuck == k then return false, "the disk will not let go of it" end
    if opts.ro or not nodes[k] then return false end
    for nk in pairs(nodes) do
      if nk == k or nk:sub(1, #k + 1) == k .. "/" then nodes[nk] = nil end
    end
    return true
  end
  function d.rename(a, b)
    if opts.ro then return false, "filesystem is read-only" end
    local ka, kb = key(a), key(b)
    if not nodes[ka] or nodes[kb] then return false end
    local moved = {}
    for nk, node in pairs(nodes) do
      if nk == ka or nk:sub(1, #ka + 1) == ka .. "/" then moved[nk] = node end
    end
    for nk, node in pairs(moved) do nodes[nk] = nil nodes[kb .. nk:sub(#ka + 1)] = node end
    nodes[kb].name = b:match("[^/]+$")
    return true
  end
  function d.open(p, mode)
    local k = key(p)
    if mode == "r" then
      if not nodes[k] or nodes[k].dir then return nil, p end
    else
      if opts.ro then return nil, "filesystem is read-only" end
      if not nodes[up(k)] then return nil, p end
      nodes[k] = nodes[k] or { name = p:match("[^/]+$"), data = "" }
      if mode == "w" then nodes[k].data = "" end
    end
    handles[nextH] = { node = nodes[k], at = 0 }
    nextH = nextH + 1
    return nextH - 1
  end
  function d.read(h, n)
    local st = handles[h]
    local s = st.node.data:sub(st.at + 1, st.at + math.min(n, 2048))
    st.at = st.at + #s
    if s == "" then return nil end
    return s
  end
  function d.write(h, s)
    if opts.cap and d.spaceUsed() + #s > opts.cap then return nil, "not enough space" end
    handles[h].node.data = handles[h].node.data .. s
    return true
  end
  function d.close(h) handles[h] = nil return true end
  return d
end
local root = newDisk({ cap = 20000 })
local win  = newDisk({ fold = true })
local lock = newDisk({})
fs.init(root)
fs.mount("/win", win)
fs.mount("/lock", lock)
local BIG = string.rep("0123456789", 1200)   -- 12000 bytes, several reads

print("=== a full disk ===")
do
  fs.writeFile("/big.log", BIG)
  fs.writeFile("/old.log", "keep me")
  local ok, why = fs.copyFile("/big.log", "/old.log")
  eq("a copy that will not fit is refused", false, ok)
  eq("...saying so", true, has(why, "not enough space"))
  eq("...and what it would have replaced is untouched", "keep me", fs.readFile("/old.log"))
  ok = fs.copyFile("/big.log", "/new.log")
  eq("to a new name, it fails too", false, ok)
  eq("...and leaves nothing behind", false, fs.exists("/new.log"))
  -- 12000 + 7800 leaves no room for a second copy beside the old one, but
  -- the old one's own room is enough.
  fs.writeFile("/old.log", string.rep("o", 7800))
  fs.writeFile("/mid.log", string.rep("m", 100))
  ok, why = fs.copyFile("/mid.log", "/old.log")
  eq("one that fits in the place of the old one goes ahead", true, ok)
  eq("...", string.rep("m", 100), fs.readFile("/old.log"))
  fs.makeDirectory("/tree"); fs.writeFile("/tree/a", "a"); fs.writeFile("/tree/b", string.rep("b", 7000))
  ok = fs.copy("/tree", "/tree2")
  eq("a tree that will not all fit says so", false, ok)
  eq("...with no part of a file in it", false, fs.exists("/tree2/b"))
  for _, p in ipairs({ "/tree", "/tree2", "/old.log", "/mid.log", "/big.log" }) do fs.remove(p) end
end

print("=== one file under two spellings ===")
do
  fs.writeFile("/win/notes.txt", "dear diary")
  local ok, why = fs.copyFile("/win/notes.txt", "/win/NOTES.TXT")
  eq("copying a file onto itself is refused", false, ok)
  eq("...saying why", true, has(why, "same file"))
  eq("...and it is still whole", "dear diary", fs.readFile("/win/notes.txt"))
  fs.makeDirectory("/win/Dir"); fs.writeFile("/win/Dir/x", "x")
  ok, why = fs.copyFile("/win/Dir/x", "/win/dir/x")
  eq("through a directory spelt otherwise as well", false, ok)
  eq("...", "x", fs.readFile("/win/Dir/x"))
  ok = fs.copy("/win/Dir", "/win/DIR/sub")
  eq("a directory is not copied into itself that way", false, ok)
  eq("...", false, fs.exists("/win/Dir/sub"))
  fs.writeFile("/a.txt", "small"); fs.writeFile("/A.txt", "other")
  eq("where they are two files, a copy is a copy", true, (fs.copyFile("/a.txt", "/A.txt")))
  eq("...", "small", fs.readFile("/A.txt"))
  eq("a new name is not the same file", true, (fs.copyFile("/a.txt", "/B.txt")))
  eq("fs.sameFile: one file", true, fs.sameFile("/win/notes.txt", "/win/Notes.Txt"))
  eq("...two", false, fs.sameFile("/a.txt", "/A.txt"))
  eq("...two disks", false, fs.sameFile("/a.txt", "/win/a.txt"))
end

print("=== the disk's own reason ===")
do
  fs.writeFile("/lock/held", "held")
  lock.opts.stuck = "/held"
  local ok, why = fs.remove("/lock/held")
  eq("a refused delete", false, ok)
  eq("...says what the disk said", "the disk will not let go of it", why)
  lock.opts.ro = true
  ok, why = fs.rename("/lock/held", "/lock/other")
  eq("a refused rename", false, ok)
  eq("...says it too", "filesystem is read-only", why)
end

print("=== the trash ===")
do
  local me = { user = "me", tier = 1, home = "/home" }
  -- securefs with nothing to refuse: what is under test is below it.
  local open = {}
  for _, f in ipairs({ "exists", "isDirectory", "list", "readFile", "writeFile", "remove",
                       "rename", "copy", "size", "makeDirectory" }) do open[f] = fs[f] end
  open.normalize = fs.normalize
  trash.init({ securefs = open, fs = fs, serialize = serialize,
               users = { currentSession = function() return me end } })
  fs.makeDirectory("/home")
  local function kept()
    local n = 0
    for _, name in ipairs(fs.list("/home/.trash")) do n = n + 1 end
    return n
  end
  local ok, why = trash.put("/lock/held", me)
  eq("a file that cannot be taken away is not trashed", false, ok)
  eq("...saying why", true, has(why, "will not let go"))
  eq("...it is where it was", "held", fs.readFile("/lock/held"))
  eq("...and there is no second one in the trash", 0, kept())

  lock.opts.ro, lock.opts.stuck = nil, nil
  fs.writeFile("/lock/huge", string.rep("h", 20500))
  ok = trash.put("/lock/huge", me)
  eq("a file the home disk has no room for is not trashed", false, ok)
  eq("...and no part of it is in the trash", 0, kept())
  fs.makeDirectory("/lock/d")
  fs.writeFile("/lock/d/one", "1"); fs.writeFile("/lock/d/two", string.rep("2", 20500))
  ok = trash.put("/lock/d", me)
  eq("nor a directory", false, ok)
  eq("...nor any part of that", 0, kept())
  eq("...and it is all still there", "1", fs.readFile("/lock/d/one"))

  -- A directory that would not go may have lost some of itself in the try.
  fs.remove("/lock/d/two")
  lock.opts.stuck = "/d"
  ok, why = trash.put("/lock/d", me)
  eq("a directory that cannot be taken away is not called trashed", false, ok)
  eq("...but the copy is kept, and it says so", true, has(why, "copy"))
  eq("...", 2, kept())
  lock.opts.stuck = nil
  trash.empty(me)

  fs.writeFile("/lock/n.txt", "note")
  ok = trash.put("/lock/n.txt", me)
  eq("a file from another disk is trashed", true, ok)
  eq("...and gone from there", false, fs.exists("/lock/n.txt"))
  lock.opts.cap = lock.spaceUsed()
  ok = trash.restore("n.txt", { session = me })
  eq("a restore with no room fails", false, ok)
  eq("...leaving no part of the file", false, fs.exists("/lock/n.txt"))
  eq("...and the trash as it was", 2, kept())
  lock.opts.cap = nil
  eq("then it works", true, (trash.restore("n.txt", { session = me })))
  eq("...", "note", fs.readFile("/lock/n.txt"))
  eq("...and leaves the trash empty", 0, kept())
end

print(string.format("\nResults: %d passed, %d failed", passed, failed))
if failed > 0 then print("*** TESTS FAILED ***"); os.exit(1) end
print("All tests passed.")
