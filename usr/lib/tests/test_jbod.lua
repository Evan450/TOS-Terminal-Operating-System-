-- ╔══════════════════════════════════════════════════════╗
-- ║  Regression Test: JBOD disk pooling                   ║
-- ║                                                        ║
-- ║   1. The pool proxy unions reads across members,       ║
-- ║      sums capacity, routes writes to the member with    ║
-- ║      the most free space, and overwrites in place.      ║
-- ║   2. The boot gate is DEFAULT-OFF in every profile —    ║
-- ║      jbod loads only when advanced.jbod = true.         ║
-- ╚══════════════════════════════════════════════════════╝
-- Run: lua usr/lib/tests/test_jbod.lua

local passed, failed = 0, 0
local function test(name, expected, actual)
  if expected == actual then
    passed = passed + 1; print("  PASS: " .. name)
  else
    failed = failed + 1
    print("  FAIL: " .. name .. "  (expected " .. tostring(expected)
      .. ", got " .. tostring(actual) .. ")")
  end
end

local here = (arg and arg[0]) or "usr/lib/tests/test_jbod.lua"
local base = here:gsub("[^/\\]*$", "")
local function tryload(rel)
  for _, p in ipairs({ base .. "../../../" .. rel, rel, "TOS-Dev/" .. rel }) do
    local chunk = loadfile(p)
    if chunk then return chunk end
  end
end

-- serialize is require()'d by jbod.lua at top level.
package.loaded["kernel.serialize"] = tryload("tos/kernel/serialize.lua")()

local jbod = tryload("tos/kernel/jbod.lua")()
local bootcfg = tryload("tos/kernel/bootcfg.lua")()

-- ── In-memory fake filesystem member ────────────────────────────────
-- Each member is a tiny RAM filesystem with a fixed capacity so we can
-- exercise the free-space write routing.
local function fakeMember(addr, total, seed)
  local files = {}        -- rel -> string
  for k, v in pairs(seed or {}) do files[k] = v end
  local function used()
    local u = 0; for _, v in pairs(files) do u = u + #v end; return u
  end
  local m = { address = addr }
  function m.isReadOnly() return false end
  function m.spaceTotal() return total end
  function m.spaceUsed() return used() end
  function m.exists(p) return files[p] ~= nil end
  function m.isDirectory(p) return false end
  function m.size(p) return files[p] and #files[p] or 0 end
  function m.lastModified(p) return files[p] and 1 or 0 end
  function m.list(p) local out = {}; for k in pairs(files) do out[#out+1] = k end; return out end
  function m.makeDirectory(p) return true end
  function m.remove(p) local had = files[p] ~= nil; files[p] = nil; return had end
  function m.rename(a, b) files[b] = files[a]; files[a] = nil; return true end
  -- Handles are OPAQUE, and read/write/close/seek live on the MEMBER
  -- with the handle as their first argument. This is what an
  -- OpenComputers filesystem component does, and what admin.lua's
  -- `component.proxy(addr)` members really are.
  --
  -- This stub used to return a method-bearing table from open(), which no
  -- component does. That mismatch is exactly why jbod.lua could ship a
  -- handle-forwarding path that errored on every real read and write
  -- while this suite stayed green -- a test is only as honest as the
  -- contract its fakes implement.
  local handles, nextH = {}, 1
  function m.open(p, mode)
    mode = mode or "r"
    if mode:find("[wa]") then
      if mode:find("w") then files[p] = "" end
      files[p] = files[p] or ""
    elseif files[p] == nil then
      return nil, "nf"
    end
    local id = nextH; nextH = nextH + 1
    handles[id] = { path = p, pos = 1 }
    return id
  end
  function m.read(h, n)
    local st = handles[h]; if not st then return nil end
    local data = files[st.path] or ""
    if st.pos > #data then return nil end
    local c = data:sub(st.pos, st.pos + n - 1)
    st.pos = st.pos + #c
    return c
  end
  function m.write(h, d)
    local st = handles[h]; if not st then return false end
    files[st.path] = (files[st.path] or "") .. d
    return true
  end
  function m.close(h) handles[h] = nil; return true end
  function m.seek(h, whence, off) return handles[h] and handles[h].pos or 0 end
  m._files = files
  return m
end

print("=== JBOD Tests ===")
print()

-- Member A is nearly full; member B is empty. A holds "alpha".
local A = fakeMember("aaaa", 1000, { ["/alpha"] = string.rep("x", 900) })
local B = fakeMember("bbbb", 1000, {})
local proxy, pool = jbod.makePool({ A, B })

-- 1. Capacity is the sum.
test("spaceTotal sums members", 2000, proxy.spaceTotal())

-- 2. Reads union across members.
test("exists finds file on member A", true, proxy.exists("/alpha"))
do
  local h = proxy.open("/alpha", "r")
  local data = ""
  while true do local c = h:read(4096); if not c then break end; data = data .. c end
  h:close()
  test("read pulls /alpha content", 900, #data)
end

-- 3. A NEW file routes to the member with the most free space (B, since A
--    is nearly full).
do
  local h = proxy.open("/beta", "w")
  h:write("hello"); h:close()
  test("new file landed on emptiest member (B)", "hello", B._files["/beta"])
  test("new file NOT on near-full member (A)", nil, A._files["/beta"])
end

-- 4. Overwrite goes in place (the member already holding it), not by free space.
do
  local h = proxy.open("/alpha", "w")
  h:write("Z"); h:close()
  test("overwrite stayed on A", "Z", A._files["/alpha"])
  test("overwrite did NOT copy to B", nil, B._files["/alpha"])
end

-- 5. list() unions + dedups.
do
  A._files["/shared"] = "1"; B._files["/shared"] = "2"
  local names = {}
  for _, n in ipairs(proxy.list("/")) do names[n] = (names[n] or 0) + 1 end
  test("list dedups a path present on both members", 1, names["/shared"])
end

-- 6. pool.stats reflects member count + summed capacity.
local s = pool.stats()
test("pool.stats member count", 2, s.members)
test("pool.stats total capacity", 2000, s.total)

-- ── Boot gate: default OFF in every profile ─────────────────────────
print()
for _, prof in ipairs({ "minimal", "normal", "full", "diagnostic" }) do
  -- No advanced override: jbod must NOT load, even on full/diagnostic.
  local cfg = bootcfg._normalize({ profile = prof })
  test("jbod default-off in profile '" .. prof .. "'",
    false, bootcfg.wants(cfg, "jbod", false))
end
-- Explicit opt-in flips it on regardless of profile.
do
  local cfg = bootcfg._normalize({ profile = "minimal", advanced = { jbod = true } })
  test("advanced.jbod=true enables it", true, bootcfg.wants(cfg, "jbod", false))
end
-- normalize must PRESERVE the advanced.jbod flag (it's a known FEATURE now).
do
  local cfg = bootcfg._normalize({ advanced = { jbod = true } })
  test("normalize keeps advanced.jbod", true, cfg.advanced.jbod)
end

-- ── Handle routing (the shipped member contract) ────────────────
-- kernel/fs.lua drives a mounted proxy component-style: it calls
-- `proxy.open(rel, mode)` and then `proxy.read(h, n)` -- handle first.
-- Everything above exercises the pool through the handle's convenience
-- methods; this section goes through the path fs.lua actually uses, and
-- pins that a handle routes back to the member that opened it.
print()
print("-- handle routing --")
do
  local C = fakeMember("cccc", 1000, { ["/gamma"] = string.rep("g", 120) })
  local D = fakeMember("dddd", 1000, {})
  local px = jbod.makePool({ C, D })

  local h = px.open("/gamma", "r")
  test("open returns a handle", true, h ~= nil)
  local ok, chunk = pcall(px.read, h, 4096)
  test("proxy.read(handle, n) does not error", true, ok)
  test("...and returns the bytes", 120, ok and chunk and #chunk or -1)
  pcall(px.close, h)

  local wh = px.open("/delta", "w")
  local wok = pcall(px.write, wh, "hello")
  test("proxy.write(handle, data) does not error", true, wok)
  pcall(px.close, wh)
  test("...and the bytes landed on the empty member", "hello", D._files["/delta"])

  -- Both members holding the same path is the case that makes routing
  -- load-bearing: a handle cannot be re-resolved by searching, because
  -- the search would find the wrong copy.
  C._files["/both"] = "from-C"
  D._files["/both"] = "from-D"
  local h2 = px.open("/both", "r")
  local ok2, c2 = pcall(px.read, h2, 64)
  test("handle routes to its owning member", "from-C", ok2 and c2 or nil)
  pcall(px.close, h2)

  -- A read handle and a write handle open at once must not collide.
  local rh = px.open("/gamma", "r")
  local wh2 = px.open("/epsilon", "w")
  px.write(wh2, "zzz")
  local rc = px.read(rh, 10)
  test("concurrent handles stay independent", "gggggggggg", rc)
  px.close(rh); px.close(wh2)
  test("...and the write still landed", "zzz", D._files["/epsilon"])
end

-- ── Moves and directories, on members that are real disks ───────
--! The members above have no directories and never run out of room, so nothing
--! here could see that a move with no room lost the file. These behave as an
--! OpenComputers disk does: a write that does not fit answers nil and a reason,
--! a new name needs its directory on that disk, and a rename onto something
--! that is there is refused.
print()
print("-- moves and directories --")

local function realMember(addr, total, files, dirs)
  local m = fakeMember(addr, total, files)
  local f, d = m._files, { ["/"] = true }
  for _, p in ipairs(dirs or {}) do d[p] = true end
  m._dirs, m.ro = d, false
  local function parentOf(p) local q = p:match("^(.+)/[^/]+$"); return q or "/" end
  function m.isReadOnly() return m.ro end
  function m.exists(p) return f[p] ~= nil or d[p] == true end
  function m.isDirectory(p) return d[p] == true end
  function m.list(p)
    if not d[p] then return nil, "no such directory" end
    local out = {}
    for k in pairs(f) do if parentOf(k) == p then out[#out + 1] = k:match("[^/]+$") end end
    for k in pairs(d) do
      if k ~= "/" and parentOf(k) == p then out[#out + 1] = k:match("[^/]+$") .. "/" end
    end
    return out
  end
  function m.makeDirectory(p)
    if m.ro or m.exists(p) or not d[parentOf(p)] then return false end
    d[p] = true
    return true
  end
  function m.rename(a, b)
    if m.ro or not m.exists(a) or m.exists(b) or not d[parentOf(b)] then return false end
    for _, t in ipairs({ f, d }) do
      local moved = {}
      for k, v in pairs(t) do
        if k == a or k:sub(1, #a + 1) == a .. "/" then moved[k] = v end
      end
      for k, v in pairs(moved) do t[k] = nil; t[b .. k:sub(#a + 1)] = v end
    end
    return true
  end
  local baseOpen, baseWrite = m.open, m.write
  function m.open(p, mode)
    if (mode or "r") ~= "r" and (m.ro or not d[parentOf(p)]) then return nil, p end
    return baseOpen(p, mode)
  end
  function m.write(h, data)
    if m.spaceUsed() + #data > total then return nil, "not enough space" end
    return baseWrite(h, data)
  end
  return m
end

do
  -- A 600 byte file and nowhere else with room for a second copy of it.
  local A = realMember("aaaa", 1000, { ["/x.bin"] = string.rep("x", 600) })
  local B = realMember("bbbb", 500, {})
  local px = jbod.makePool({ A, B })
  test("a file is moved with no room for a copy", true, px.rename("/x.bin", "/y.bin"))
  test("...whole", 600, px.size("/y.bin"))
  test("...and the old name is gone", false, px.exists("/x.bin"))
end

do
  local A = realMember("aaaa", 1000, { ["/d/one.txt"] = "1" }, { "/d" })
  local B = realMember("bbbb", 1000, { ["/d/two.txt"] = "22" }, { "/d" })
  local px = jbod.makePool({ A, B })
  test("a directory on two disks is moved", true, px.rename("/d", "/e"))
  test("...with what the first held", true, px.exists("/e/one.txt"))
  test("...and what the second held", true, px.exists("/e/two.txt"))
  test("...and nothing is left at the old name", false, px.exists("/d"))
end

do
  local A = realMember("aaaa", 1000, { ["/d/one.txt"] = "1" }, { "/d" })
  local B = realMember("bbbb", 1000, { ["/d/two.txt"] = "22" }, { "/d" })
  local px = jbod.makePool({ A, B })
  B.rename = function() return false end
  local ok, why = px.rename("/d", "/e")
  test("a move one disk will not make is refused", false, ok)
  test("...with a reason", "string", type(why))
  test("...and undone on the other", true, px.exists("/d/one.txt") and not px.exists("/e"))
end

do
  local A = realMember("aaaa", 1000, { ["/a.txt"] = "a" })
  local B = realMember("bbbb", 1000, { ["/b.txt"] = "b" })
  local px = jbod.makePool({ A, B })
  test("a move onto a file another disk holds is refused", false, px.rename("/a.txt", "/b.txt") == true)
  test("...and both are still there", "a b", tostring(A._files["/a.txt"]) .. " " .. tostring(B._files["/b.txt"]))
  B.ro = true
  test("a move of a file on a read-only disk is refused", false, px.rename("/b.txt", "/c.txt") == true)
  test("...and it is still there", true, px.exists("/b.txt") and not px.exists("/c.txt"))
end

do
  -- /d is on A only, as when a disk that has files on it joins a pool.
  local A = realMember("aaaa", 1000, { ["/d/one.txt"] = string.rep("1", 900), ["/n.txt"] = "n" }, { "/d" })
  local B = realMember("bbbb", 1000, { ["/m.txt"] = "m" })
  local px = jbod.makePool({ A, B })
  local h = px.open("/d/new.txt", "w")
  test("a new file goes in a directory its disk has not got", true, h ~= nil)
  if h then px.write(h, "new"); px.close(h) end
  test("...on the disk with room", "new", B._files["/d/new.txt"])
  test("a move into one does too", true,
    px.rename("/m.txt", "/d/m.txt") and px.exists("/d/m.txt"))
end

do
  local A, B = realMember("aaaa", 1000), realMember("bbbb", 1000)
  local px = jbod.makePool({ A, B })
  A.ro = true
  test("one read-only disk does not make the pool read-only", false, px.isReadOnly())
  test("a new directory is made where it can be", true, px.makeDirectory("/d"))
  B.ro = true
  test("two of two do", true, px.isReadOnly())
  test("a directory no disk will make is not reported made", false, px.makeDirectory("/e"))
  test("...and is not there", false, px.exists("/e"))
end

--! A disk pulled out of a running machine raises at every call ("no such
--! component"), and one raise ended the search of the pool: with the first
--! disk gone nothing on the others could be seen, read or saved.
do
  local A = realMember("aaaa", 9000, { ["/a.txt"] = "a", ["/d/a1"] = "1" }, { "/d" })
  local B = realMember("bbbb", 1000, { ["/b.txt"] = "b", ["/d/b1"] = "1" }, { "/d" })
  local px, pool = jbod.makePool({ A, B })
  local was = {}
  for k, v in pairs(A) do
    if type(v) == "function" then
      was[k] = v
      A[k] = function() error("no such component", 0) end
    end
  end
  local function try(f, ...)
    local r = table.pack(pcall(f, ...))
    if r[1] then return table.unpack(r, 2, r.n) end
    return "raised: " .. tostring(r[2])
  end
  test("a disk pulled out: what the other holds is there", true, try(px.exists, "/b.txt"))
  test("...and can be read", "b", try(function()
    local h = px.open("/b.txt", "r"); return px.read(h, 10) end))
  test("...with its size", 1, try(px.size, "/b.txt"))
  test("...and its directory", true, try(px.isDirectory, "/d"))
  test("what was on the pulled one is not", false, try(px.exists, "/a.txt"))
  test("a listing is what is left", "b1", try(function() return table.concat(px.list("/d"), ",") end))
  --! ...and says so. Without a reason beside it that listing is taken for all
  --! there is: `rm -r`, a backup and an overlay merge went by it.
  test("...and names the disk that is not there", "disk aaaa of the pool does not answer",
    (select(2, px.list("/d"))))
  test("...at the root of the pool too", "disk aaaa of the pool does not answer",
    (select(2, px.list("/"))))
  test("a save goes to the disk that is there", "new", try(function()
    local h = px.open("/new.txt", "w"); px.write(h, "new"); px.close(h)
    return B._files["/new.txt"] end))
  test("the pool is still writable", false, try(px.isReadOnly))
  test("its space is that of the disk left", 1000, try(px.spaceTotal))
  test("a directory can be made", true, try(px.makeDirectory, "/e"))
  test("a file can be moved", true, try(px.rename, "/new.txt", "/e/new.txt"))
  test("...and removed", true, try(px.remove, "/e/new.txt"))
  test("the pool still counts its disks", 2, try(function() return pool.stats().members end))
  for k, v in pairs(was) do A[k] = v end
  test("put back, its files are there again", true, px.exists("/a.txt"))
  test("...and a listing is whole", "nil", tostring(select(2, px.list("/d"))))
end

--! A disk that has the directory and cannot say what is in it (another
--! machine's share, with the network down) is not a disk with nothing in it: a
--! move copies what the listing gives and deletes the rest with the source.
do
  local A = realMember("aaaa", 1000, { ["/d/a1"] = "1" }, { "/d" })
  local B = realMember("bbbb", 1000, { ["/d/b1"] = "1" }, { "/d" })
  local px = jbod.makePool({ A, B })
  A.list = function() return {}, "timeout" end
  local names, why = px.list("/d")
  test("a disk that cannot list gives its reason", "timeout", why)
  test("...beside what the others have", "b1", table.concat(names, ","))
  A.list = function() error("network gone", 0) end
  test("...and when it raises", "network gone", (select(2, px.list("/d"))))
  names, why = px.list("/none")
  test("a directory that is not there is only empty", "0 nil", #names .. " " .. tostring(why))
end

print()
print(string.format("Results: %d passed, %d failed", passed, failed))
if failed > 0 then print("*** TESTS FAILED ***"); os.exit(1)
else print("All tests passed."); return true end
