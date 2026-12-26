-- ╔══════════════════════════════════════════════════════╗
-- ║  Regression Test: Power-loss corruption guard         ║
-- ║  - fs.writeFileAtomic: temp-then-replace, no leftover  ║
-- ║  - fs.recoverAtomic: promote orphan temp / drop stale  ║
-- ║  - dirty-bit marker convention (clean vs unsafe)       ║
-- ╚══════════════════════════════════════════════════════╝
-- Run: lua usr/lib/tests/test_power_state.lua

local passed, failed = 0, 0
local function test(name, expected, actual)
  if expected == actual then
    passed = passed + 1
    print("  PASS: " .. name)
  else
    failed = failed + 1
    print("  FAIL: " .. name .. "  (expected " .. tostring(expected)
      .. ", got " .. tostring(actual) .. ")")
  end
end

-- fs.lua requires("component") but never calls it for path ops (mounts
-- hold proxies passed via fs.init). An empty stub is enough.
package.loaded["component"] = {}

local here = (arg and arg[0]) or "usr/lib/tests/test_power_state.lua"
local base = here:gsub("[^/\\]*$", "")
local fs
for _, p in ipairs({ base .. "../../../tos/kernel/fs.lua", "tos/kernel/fs.lua",
    "TOS-Dev/tos/kernel/fs.lua" }) do
  local chunk = loadfile(p)
  if chunk then fs = chunk(); break end
end
if not fs then
  print("FAIL: could not load fs.lua")
  print("Results: 0 passed, 1 failed"); print("*** TESTS FAILED ***"); os.exit(1)
end

-- ── In-memory filesystem proxy (OC component.filesystem shape) ──────
local function newMemFS()
  local files, dirs = {}, { ["/"] = true }
  local handles, hid = {}, 0
  return {
    address = "mem", getLabel = function() return "mem" end,
    spaceTotal = function() return 1 << 20 end,
    spaceUsed  = function() return 0 end,
    exists      = function(p) return files[p] ~= nil or dirs[p] == true end,
    isDirectory = function(p) return dirs[p] == true end,
    list        = function(p)
      local out, seen, prefix = {}, {}, p == "/" and "/" or (p .. "/")
      for _, t in ipairs({ files, dirs }) do
        for k in pairs(t) do
          local rest = k:sub(1, #prefix) == prefix and k:sub(#prefix + 1) or ""
          local name = rest:match("^[^/]+")
          if name and not seen[name] then
            seen[name] = true
            out[#out + 1] = name .. ((rest ~= name or t == dirs) and "/" or "")
          end
        end
      end
      return out
    end,
    size        = function(p) return files[p] and #files[p] or 0 end,
    lastModified = function() return 0 end,
    makeDirectory = function(p) dirs[p] = true; return true end,
    remove = function(p)
      if files[p] ~= nil then files[p] = nil; return true end
      if dirs[p] then dirs[p] = nil; return true end
      return false
    end,
    rename = function(a, b)
      if files[a] == nil then return false end
      files[b] = files[a]; files[a] = nil; return true
    end,
    open = function(p, mode)
      hid = hid + 1
      if mode == "r" then
        if not files[p] then return nil, "not found" end
        handles[hid] = { mode = "r", data = files[p], pos = 1 }
      else
        handles[hid] = { mode = "w", buf = {}, path = p }
      end
      return hid
    end,
    read = function(h, n)
      local H = handles[h]; if not H or H.mode ~= "r" then return nil end
      if H.pos > #H.data then return nil end
      local c = H.data:sub(H.pos, H.pos + n - 1); H.pos = H.pos + #c
      return #c > 0 and c or nil
    end,
    write = function(h, data)
      local H = handles[h]; if not H or H.mode ~= "w" then return false end
      H.buf[#H.buf + 1] = data; return true
    end,
    close = function(h)
      local H = handles[h]; if not H then return end
      if H.mode == "w" then files[H.path] = table.concat(H.buf) end
      handles[h] = nil; return true
    end,
    _files = files,  -- test introspection
  }
end

local mem = newMemFS()
fs.init(mem)

print("=== Power-loss Corruption Guard Tests ===")
print()

-- ── writeFileAtomic ────────────────────────────────────────────────
test("writeFileAtomic returns true", true, (fs.writeFileAtomic("/etc/users.dat", "v1")))
test("content written", "v1", fs.readFile("/etc/users.dat"))
test("no leftover temp after write", false, fs.exists("/etc/users.dat.tos-tmp"))

-- Overwrite must replace atomically, still no temp residue.
fs.writeFileAtomic("/etc/users.dat", "v2-longer-content")
test("content overwritten", "v2-longer-content", fs.readFile("/etc/users.dat"))
test("no temp residue after overwrite", false, fs.exists("/etc/users.dat.tos-tmp"))

-- ── recoverAtomic: orphan temp (crash mid-replace) ─────────────────
-- Simulate a crash AFTER the old file was removed but BEFORE the rename:
-- only the temp survives. Recovery must promote it to the base path.
mem._files["/etc/trust.dat"] = nil
mem._files["/etc/trust.dat.tos-tmp"] = "recovered-trust"
local rec, cleaned = fs.recoverAtomic({ "/etc/trust.dat" })
test("orphan temp recovered (count)", 1, rec)
test("base promoted from temp", "recovered-trust", fs.readFile("/etc/trust.dat"))
test("temp gone after promote", false, fs.exists("/etc/trust.dat.tos-tmp"))

-- ── recoverAtomic: stale temp (base intact) ────────────────────────
-- Crash AFTER a successful replace left a stale temp from a prior op;
-- the base is intact, so the temp must be discarded, not promoted.
mem._files["/etc/tos.cfg"] = "good-config"
mem._files["/etc/tos.cfg.tos-tmp"] = "stale-junk"
local rec2, cleaned2 = fs.recoverAtomic({ "/etc/tos.cfg" })
test("stale temp not recovered", 0, rec2)
test("stale temp cleaned (count)", 1, cleaned2)
test("base left intact", "good-config", fs.readFile("/etc/tos.cfg"))
test("stale temp removed", false, fs.exists("/etc/tos.cfg.tos-tmp"))

-- ── The sweep: every interrupted save, not a list of five ──────────
--! Boot recovered from a list of file names, and one of them was wrong: cron
--! writes /etc/cron.dat and the list said cron.db. So a save cut off in the
--! middle lost every job, with the whole file sitting beside where it should
--! be. A dozen more files are written this way and were on no list. The real
--! cron, stopped at the rename, then the sweep the boot does.
do
  local real = {}
  package.loaded["computer"] = { uptime = function() return 100 end }
  for _, n in ipairs({ "serialize", "cron" }) do
    for _, p in ipairs({ base .. "../../../tos/kernel/", "tos/kernel/", "TOS-Dev/tos/kernel/" }) do
      local chunk = loadfile(p .. n .. ".lua")
      if chunk then
        real[n] = chunk
        if n == "serialize" then package.loaded["kernel.serialize"] = chunk() end
        break
      end
    end
  end
  package.loaded["kernel.users"] = { currentSession = function() return { user = "root", tier = 3 } end }
  local cron = real.cron()
  cron.init({ fs = fs })
  cron.add("first", 60, "x = 1")
  local realRename = mem.rename
  mem.rename = function() error("power cut") end
  cron.add("second", 60, "x = 2")
  mem.rename = realRename
  test("a cron save cut off at the rename leaves no cron.dat", false, fs.exists("/etc/cron.dat"))

  test("the sweep finds it", 1, (fs.sweepAtomic({ "/etc" })))
  local again = real.cron()
  again.init({ fs = fs })
  test("and both jobs are there after the reboot", 2, #again.list())

  mem._files["/etc/jbod.cfg.tos-tmp"] = "pools"
  mem._files["/etc/motd"] = "hi"
  mem._files["/etc/motd.tos-tmp"] = "stale"
  local r, c = fs.sweepAtomic({ "/etc" })
  test("one with its file gone is put back", "pools", fs.readFile("/etc/jbod.cfg"))
  test("one with its file there is taken away", nil, mem._files["/etc/motd.tos-tmp"])
  test("and the file is as it was", "hi", fs.readFile("/etc/motd"))
  test("each is counted", "1 1", r .. " " .. c)

  for _, d in ipairs({ "/home", "/home/bob", "/home/bob/docs" }) do mem.makeDirectory(d) end
  mem._files["/home/bob/docs/plan.txt.tos-tmp"] = "the plan"
  fs.sweepAtomic({ "/home" })
  test("a plain sweep stays in the directory it was given", nil, mem._files["/home/bob/docs/plan.txt"])
  fs.sweepAtomic({ "/home" }, true)
  test("a deep one goes all the way down", "the plan", mem._files["/home/bob/docs/plan.txt"])
  test("a directory that is not there is no trouble", 0, (fs.sweepAtomic({ "/nope" }, true)))
end

-- ── A save cut off while it was being written ──────────────────────
--! The sweep took a temp without its file for a finished one. That is what a
--! save stopped at the rename leaves, and also what the FIRST save of a file
--! leaves when it is stopped half way: half a users.dat got its real name,
--! and the machine had accounts nobody could read instead of none.
do
  --- Run `save` with the power going at the call that would put `after` bytes
  --- in one write; from then on nothing answers.
  local function cutDuring(save)
    local was, dead = {}, false
    for k, v in pairs(mem) do
      if type(v) == "function" then
        was[k] = v
        mem[k] = function(...)
          if dead then error("no power", 0) end
          if k == "write" then
            local h, data = ...
            was.write(h, data:sub(1, #data // 2))
            was.close(h)
            dead = true
            error("no power", 0)
          end
          return v(...)
        end
      end
    end
    pcall(save)
    for k, v in pairs(was) do mem[k] = v end
  end
  local function names(prefix)
    local out = {}
    for k in pairs(mem._files) do if k:sub(1, #prefix) == prefix then out[#out + 1] = k end end
    table.sort(out)
    return table.concat(out, " ")
  end

  cutDuring(function() fs.writeFileAtomic("/etc/first.dat", "0123456789") end)
  local r, c = fs.sweepAtomic({ "/etc" })
  test("half of a file that was never there does not get its name", nil, mem._files["/etc/first.dat"])
  test("...and is taken away", "", names("/etc/first"))
  test("...as a leftover, not a recovery", "0 1", r .. " " .. c)

  mem._files["/etc/second.dat"] = "old"
  cutDuring(function() fs.writeFileAtomic("/etc/second.dat", "0123456789") end)
  fs.sweepAtomic({ "/etc" })
  test("half of a new version leaves the old one", "old", mem._files["/etc/second.dat"])
  test("...with nothing beside it", "/etc/second.dat", names("/etc/second"))

  test("a first save still works", true, (fs.writeFileAtomic("/etc/third.dat", "3")))
  test("...and leaves only the file", "/etc/third.dat", names("/etc/third"))
  local rename = mem.rename
  mem.rename = function() return false end
  test("one the disk will not rename is a failure", false, (fs.writeFileAtomic("/etc/fourth.dat", "4")))
  mem.rename = rename
  test("...that leaves nothing", "", names("/etc/fourth"))
end

-- ── Dirty-bit marker convention ────────────────────────────────────
-- Mirrors the logic inlined in kernel/init.lua (kernel.boot): the first
-- byte of /var/run/pwrstate is 'C' for a clean shutdown; anything else
-- (a 'running' 'R' marker or corrupt bytes) means unsafe; a missing
-- marker is a first boot, NOT an unsafe shutdown.
local function wasUnsafe(marker)
  if type(marker) ~= "string" or #marker == 0 then return false end  -- missing = first boot
  return marker:sub(1, 1) ~= "C"
end
test("clean marker -> safe",        false, wasUnsafe("C\n3\n1700000000"))
test("running marker -> unsafe",    true,  wasUnsafe("R\n3\n1700000000"))
test("corrupt marker -> unsafe",    true,  wasUnsafe("\0garbage"))
test("missing marker -> first boot", false, wasUnsafe(nil))

print()
print(string.format("Results: %d passed, %d failed", passed, failed))
if failed > 0 then
  print("*** TESTS FAILED ***")
  os.exit(1)
else
  print("All tests passed.")
  return true
end
