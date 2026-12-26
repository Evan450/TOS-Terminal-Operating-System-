-- ╔══════════════════════════════════════════════════════════════════╗
-- ║  Regression Test: a full disk inside a pool is heard about        ║
-- ║                                                                    ║
-- ║  A pool's write was `return handle and member.write(...)`, and     ║
-- ║  `and` hands on ONE value. A full member answers                   ║
-- ║  nil, "not enough space"; what came out of the pool was a bare     ║
-- ║  nil, which kernel.fs takes for an old proxy's silent success. So  ║
-- ║  a save, an append and a `cp` onto a pool whose disk was full all  ║
-- ║  said they had worked, and `mv` then deleted the original.         ║
-- ║                                                                    ║
-- ║  Drives the REAL kernel.fs over a REAL pool. The two disks answer  ║
-- ║  as OpenComputers' do.                                             ║
-- ╚══════════════════════════════════════════════════════════════════╝
-- Run: lua usr/lib/tests/test_jbod_full_member.lua   (from TOS-Dev)

local passed, failed = 0, 0
local function test(name, cond)
  if cond then passed = passed + 1; print("  PASS: " .. name)
  else failed = failed + 1; print("  FAIL: " .. name) end
end

package.path = "tos/?.lua;" .. package.path
package.loaded["component"] = { list = function() return function() end end, proxy = function() end }
package.loaded["computer"]  = { uptime = function() return 0 end, pullSignal = function() end }
package.loaded["kernel.process"] = { yieldCooperative = function() end }
local fs   = require("kernel.fs")
local jbod = require("kernel.jbod")

--- A managed disk: truncates on open("w"), makes a name only in a directory it
--- has, and answers a write that does not fit with nil and the reason.
local function newDisk(addr, total)
  local d = { address = addr, files = {}, dirs = { ["/"] = true } }
  local open, nextH = {}, 1
  local function parentOf(p) return p:match("^(.+)/[^/]+$") or "/" end
  function d.isReadOnly() return false end
  function d.spaceTotal() return total end
  function d.spaceUsed()
    local n = 0
    for _, s in pairs(d.files) do n = n + #s end
    return n
  end
  function d.exists(p) return d.files[p] ~= nil or d.dirs[p] == true end
  function d.isDirectory(p) return d.dirs[p] == true end
  function d.size(p) return #(d.files[p] or "") end
  function d.lastModified() return 0 end
  function d.list(p)
    local out = {}
    for k in pairs(d.files) do if parentOf(k) == p then out[#out + 1] = k:match("[^/]+$") end end
    for k in pairs(d.dirs) do
      if k ~= "/" and parentOf(k) == p then out[#out + 1] = k:match("[^/]+$") .. "/" end
    end
    return out
  end
  function d.makeDirectory(p)
    if d.exists(p) or not d.dirs[parentOf(p)] then return false end
    d.dirs[p] = true
    return true
  end
  function d.remove(p)
    local had = d.exists(p)
    d.files[p], d.dirs[p] = nil, nil
    return had
  end
  function d.rename(a, b)
    if not d.files[a] or d.exists(b) then return false end
    d.files[a], d.files[b] = nil, d.files[a]
    return true
  end
  function d.open(p, mode)
    if mode == "r" and not d.files[p] then return nil, p end
    if mode ~= "r" and not d.dirs[parentOf(p)] then return nil, p end
    if mode == "w" then d.files[p] = "" end
    if mode == "a" then d.files[p] = d.files[p] or "" end
    local h = nextH; nextH = nextH + 1
    open[h] = { path = p, pos = 0 }
    return h
  end
  function d.write(h, data)
    local st = open[h]
    if not st then return nil, "bad file descriptor" end
    if d.spaceUsed() + #data > d.spaceTotal() then return nil, "not enough space" end
    d.files[st.path] = d.files[st.path] .. data
    return true
  end
  function d.read(h, n)
    local st = open[h]
    if not st then return nil, "bad file descriptor" end
    local s = d.files[st.path]
    if st.pos >= #s then return nil end
    local chunk = s:sub(st.pos + 1, st.pos + n)
    st.pos = st.pos + #chunk
    return chunk
  end
  function d.seek(h, whence, off)
    local st = open[h]
    if not st then return nil, "bad file descriptor" end
    if off < 0 then return nil, "invalid offset" end
    st.pos = off
    return off
  end
  function d.close(h)
    if not open[h] then return nil, "bad file descriptor" end
    open[h] = nil
    return true
  end
  return d
end

local root = newDisk("root", 100000)
root.dirs["/mnt"] = true
fs.init(root)

-- A is all but full and holds the files; B has room. The pool as a whole does
-- too, so nothing asked before the write says no.
local A, B, px
local function pool(freeOnA, freeOnB)
  A, B = newDisk("aaaa", 10000), newDisk("bbbb", 10000)
  px = jbod.makePool({ A, B })
  fs.unmount("/mnt/pool")
  assert(fs.mount("/mnt/pool", px))
  A.files["/log.txt"] = "line one\n"
  A.files["/plan"] = string.rep("p", 200)
  A.files["/filler"] = string.rep("f", 10000 - freeOnA - A.spaceUsed())
  B.files["/filler2"] = string.rep("f", 10000 - freeOnB)
end
local function says(why) return tostring(why):find("not enough space", 1, true) ~= nil end

print("=== a full disk inside a pool ===")
print()

-- ── 1. The pool's own answers ──
pool(50, 50)
do
  local h = px.open("/plan", "a")
  local r, why = px.write(h, string.rep("x", 60))
  test("a write that does not fit is refused", not r)
  test("...with the disk's reason (" .. tostring(why) .. ")", says(why))
  local s, swhy = px.seek(h, "set", -1)
  test("a seek the disk refuses keeps its reason too", s == nil and swhy == "invalid offset")
  test("a good write still answers true", px.write(h, "x") == true)
  test("so does closing", px.close(h) == true)
  local c, cwhy = px.close(h)
  test("closing twice says what is wrong", not c and type(cwhy) == "string")
  for _, op in ipairs({ "read", "write", "seek", "close" }) do
    local v, bad = px[op](nil, 1)
    test(op .. " on no handle is a bad handle", not v and bad == "bad handle")
  end
end

-- ── 2. What the kernel makes of them ──
pool(50, 50)
local ok, why = fs.appendFile("/mnt/pool/log.txt", string.rep("a", 60))
test("an append that does not fit fails (" .. tostring(why) .. ")", ok == false and says(why))

ok, why = fs.writeFile("/mnt/pool/new.txt", string.rep("n", 60))
test("so does a new file (" .. tostring(why) .. ")", ok == false and says(why))
test("...which leaves nothing behind", not fs.exists("/mnt/pool/new.txt"))

ok, why = fs.writeFileAtomic("/mnt/pool/plan", string.rep("n", 260))
test("a careful save fails (" .. tostring(why) .. ")", ok == false and says(why))
test("...and the old file is whole", fs.readFile("/mnt/pool/plan") == string.rep("p", 200))

root.files["/big"] = string.rep("b", 5000)
ok, why = fs.copy("/big", "/mnt/pool/big")
test("a copy that does not fit fails (" .. tostring(why) .. ")", ok == false and says(why))
test("...and leaves no part of itself", not fs.exists("/mnt/pool/big"))

-- ── 3. Room on ANOTHER disk is not room for a file that is already here ──
-- The pool has 5050 bytes free; the disk /plan is on has 50.
pool(50, 5000)
ok, why = fs.writeFile("/mnt/pool/plan", string.rep("n", 260))
test("a plain save is refused before the old file is emptied (" .. tostring(why) .. ")",
  ok == false and says(why))
test("...so the old file is whole", fs.readFile("/mnt/pool/plan") == string.rep("p", 200))
ok, why = fs.copy("/big", "/mnt/pool/plan")
test("a copy over it is refused the same way (" .. tostring(why) .. ")", ok == false and says(why))
test("...and the old file is still whole", fs.readFile("/mnt/pool/plan") == string.rep("p", 200))
test("what does fit there is still written",
  fs.writeFile("/mnt/pool/plan", string.rep("n", 250)) == true
  and fs.readFile("/mnt/pool/plan") == string.rep("n", 250))
test("a careful save finds the disk with room",
  fs.writeFileAtomic("/mnt/pool/plan", string.rep("m", 4000)) == true
  and fs.readFile("/mnt/pool/plan") == string.rep("m", 4000))
test("...and the file is there once", A.files["/plan"] == nil and #B.files["/plan"] == 4000)
B.spaceTotal = function() return math.huge end
test("a disk without a limit is not taken for a full one",
  fs.writeFile("/mnt/pool/plan", string.rep("u", 20000)) == true)

print()
print(string.format("Results: %d passed, %d failed", passed, failed))
if failed > 0 then print("*** TESTS FAILED ***"); os.exit(1)
else print("All tests passed."); return true end
