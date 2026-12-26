-- ╔══════════════════════════════════════════════════════════════╗
-- ║  Regression Test: TBFS when the power goes, or the drive does ║
-- ║                                                                ║
-- ║  Every operation is cut off after each sector write it makes.  ║
-- ║  The volume is then used as a person would: mounted, with no   ║
-- ║  check first, and written to. Before this a cut in a delete,   ║
-- ║  a rename or a save could cost a whole folder, or give a name  ║
-- ║  another file's contents, and one in a defrag cost every file  ║
-- ║  on the volume. Also a locked drive, a drive that fails and    ║
-- ║  comes back, and what `check` says about names.                ║
-- ╚══════════════════════════════════════════════════════════════╝
-- Run: lua modules/blockfs/test_blockfs_power.lua   (from TOS-Extras)

local passed, failed = 0, 0
local function test(name, expected, actual)
  if expected == actual then
    passed = passed + 1; print("  PASS: " .. name)
  else
    failed = failed + 1
    local function short(v) return (tostring(v):sub(1, 110)) end
    print("  FAIL: " .. name .. "  (expected " .. short(expected) .. ", got " .. short(actual) .. ")")
  end
end

local base = ((arg and arg[0]) or "modules/blockfs/x"):gsub("[^/\\]*$", "")
package.path = base .. "usr/lib/?.lua;" .. package.path      -- blockfs.repair
local B = dofile(base .. "usr/lib/blockfs.lua")

local SS, SECTORS = 512, 512
local function copy(t) local r = {}; for k, v in pairs(t) do r[k] = v end; return r end
--- A drive over `store`. `left`: how many more writes it takes before the
--- power goes. `locked`: as OpenComputers answers for one, nil and a reason.
local function drive(store, sectors)
  local d = { store = store or {}, W = 0 }
  d.getSectorSize = function() return SS end
  d.getCapacity = function() return SS * (sectors or SECTORS) end
  d.readSector = function(i) return d.store[i] or ("\0"):rep(SS) end
  d.writeSector = function(i, s)
    if d.locked then return nil, "drive is read only" end
    if d.left then
      if d.left <= 0 then error("the power is off", 0) end
      d.left = d.left - 1
    end
    d.W = d.W + 1
    d.store[i] = (s .. ("\0"):rep(SS - #s)):sub(1, SS)
  end
  return d
end
local function mounted(d) return (assert(B.mount(d))) end
local function put(P, path, data)
  local h, err = P.open(path, "w")
  if not h then return nil, err end
  local ok, why = P.write(h, data)
  P.close(h)
  return ok, why
end
local function get(P, path)
  local h = P.open(path, "r")
  if not h then return nil end
  local t = {}
  while true do
    local ok, c = pcall(P.read, h, 4096)
    if not ok then return "cannot be read: " .. tostring(c) end
    if not c then break end
    t[#t + 1] = c
  end
  P.close(h)
  return table.concat(t)
end
--- Every name on the volume, with what is in it.
local function all(P, dir, out)
  out, dir = out or {}, dir or ""
  for _, e in ipairs(P.list(dir == "" and "/" or dir)) do
    if e:sub(-1) == "/" then
      out[dir .. "/" .. e] = "folder"
      all(P, dir .. "/" .. e:sub(1, -2), out)
    else out[dir .. "/" .. e] = get(P, dir .. "/" .. e) or "unreadable" end
  end
  return out
end

-- ── A volume with something on it ──────────────────────────────────
local full = drive()
assert(B.format(full, { label = "home" }))
do
  local P = mounted(full)
  P.makeDirectory("/docs"); P.makeDirectory("/old"); P.makeDirectory("/empty")
  for i = 1, 30 do put(P, "/docs/file" .. i, ("%02d"):format(i):rep(60 + i * 20)) end
  put(P, "/big", ("BIG!"):rep(3000))
  put(P, "/settings", "old settings"); put(P, "/settings.tmp", "new settings")
  put(P, "/old/a", "a"); put(P, "/old/b", ("b"):rep(900))
  P.remove("/docs/file3"); P.remove("/docs/file9"); P.remove("/docs/file10")
  put(P, "/pieces", ("P"):rep(6000))
  P.unmount()
end
local before = all(mounted(drive(copy(full.store))))

--- Cut `op` off after each of its writes. `mine`: the names it may change.
--- `settled(P, after)` says what is wrong with those, or nil. Returns the
--- first thing that went wrong, and how many writes there were to cut at.
local function cutEverywhere(op, mine, settled)
  local d = drive(copy(full.store))
  local P = mounted(d)
  d.W = 0; op(P)
  local writes = d.W
  for k = 0, writes - 1 do
    for _, checked in ipairs({ false, true }) do
      local c = drive(copy(full.store))
      local Q = mounted(c)
      c.left = k; pcall(op, Q); c.left = nil
      local at = "after write " .. k .. (checked and ", checked" or "") .. ": "
      if checked then
        B.check(c, { repair = true })
        local r = B.check(c)
        if not r.ok then return at .. "a repair left: " .. r.problems[1], writes end
      end
      local ok, wrong = pcall(function()
        Q = mounted(c)
        for i = 1, 6 do put(Q, "/new" .. i, ("n" .. i):rep(1200)) end   -- life goes on
        local after = all(Q)
        for name, data in pairs(before) do
          if not mine[name] and after[name] ~= data then
            return name .. " is " .. tostring(after[name]):sub(1, 20)
          end
        end
        for i = 1, 6 do
          if after["/new" .. i] ~= ("n" .. i):rep(1200) then return "a file made since is damaged" end
        end
        return settled and settled(Q, after)
      end)
      if not ok or wrong then return at .. tostring(wrong), writes end
    end
  end
  return nil, writes
end
--- Do it again, as a person would who still sees it there: is anything that
--- was made since still what it was?
local function again(P, path)
  if P.exists(path) then P.remove(path) end
  for i = 1, 6 do
    if get(P, "/new" .. i) ~= ("n" .. i):rep(1200) then return "deleting " .. path .. " again cost /new" .. i end
  end
end

print("=== TBFS and the power ===")
print()
print("-- cut off after every write --")
local function cut(name, op, mine, settled)
  local set = {}
  for _, m in ipairs(mine) do set[m] = true end
  local wrong, writes = cutEverywhere(op, set, settled)
  test(name .. " (" .. writes .. " writes)", nil, wrong)
end
cut("a new file", function(P) put(P, "/docs/new", ("x"):rep(3000)) end, { "/docs/new" })
cut("a file written over", function(P) put(P, "/docs/file12", ("x"):rep(3000)) end, { "/docs/file12" })
cut("a line added", function(P)
  local h = P.open("/docs/file12", "a"); P.write(h, ("x"):rep(3000)); P.close(h)
end, { "/docs/file12" }, function(_, after)
  local s, was = after["/docs/file12"], before["/docs/file12"]
  if s ~= was and s ~= was .. ("x"):rep(3000) then return "neither the old file nor the longer one" end
end)
cut("a file deleted", function(P) P.remove("/docs/file12") end, { "/docs/file12" },
  function(P) return again(P, "/docs/file12") end)
cut("a folder deleted", function(P) P.remove("/old") end, { "/old/", "/old/a", "/old/b" },
  function(P) return again(P, "/old") end)
cut("a folder made", function(P) P.makeDirectory("/docs/more") end, { "/docs/more/" })
local function oneOf(from, to, want)
  return function(P, after)
    if after[from] ~= want and after[to] ~= want then return "the file is under neither name" end
    if after[from] and after[to] == want then P.remove(from) end
    if get(P, from) ~= want and get(P, to) ~= want then return "taking one of its two names cost the file" end
  end
end
cut("a file renamed", function(P) P.rename("/docs/file12", "/docs/another name") end,
  { "/docs/file12", "/docs/another name" }, oneOf("/docs/file12", "/docs/another name", before["/docs/file12"]))
cut("a file moved to another folder", function(P) P.rename("/docs/file12", "/empty/file12") end,
  { "/docs/file12", "/empty/file12" }, oneOf("/docs/file12", "/empty/file12", before["/docs/file12"]))
cut("a file moved over another", function(P) P.rename("/docs/file12", "/old/b") end,
  { "/docs/file12", "/old/b" }, oneOf("/docs/file12", "/old/b", before["/docs/file12"]))
cut("a save: the new file renamed over the old", function(P) P.rename("/settings.tmp", "/settings") end,
  { "/settings", "/settings.tmp" }, function(P, after)
    local s = after["/settings"]
    if s ~= "old settings" and s ~= "new settings" then return "the settings are " .. tostring(s):sub(1, 20) end
    P.remove("/settings.tmp")
    if get(P, "/settings") ~= s then return "clearing the leftover cost the settings" end
  end)

print()
print("-- a defrag cut off after every write --")
do
  local d = drive(copy(full.store))
  local r = B.defrag(d)
  local worst, where = 0, nil
  for k = 0, d.W - 1 do
    local c = drive(copy(full.store))
    c.left = k; pcall(B.defrag, c); c.left = nil
    local ok, after = pcall(function()
      local P = mounted(c)
      put(P, "/new", ("n"):rep(4000))
      return all(P)
    end)
    local lost = 0
    for name, data in pairs(before) do if not ok or after[name] ~= data then lost = lost + 1 end end
    if lost > worst then worst, where = lost, k end
  end
  test("no file is lost, wherever it was (" .. d.W .. " writes)", "0 at nil", worst .. " at " .. tostring(where))
  test("and one that ran to its end left every file in one piece", 0, r.after)
  test("...from pieces", true, r.before > 0)
  test("...as they were", true, (function()
    local after = all(mounted(d))
    for name, data in pairs(before) do if after[name] ~= data then return name end end
    return true
  end)())
end
do
  -- Two files that have grown in turn, on a drive with no room for a copy.
  local d = drive(nil, 200)
  assert(B.format(d, { label = "tight" }))
  local P = mounted(d)
  local a, b = P.open("/a", "w"), P.open("/b", "w")
  while P.write(a, ("a"):rep(SS)) and P.write(b, ("b"):rep(SS)) do end
  P.close(a); P.close(b)
  local wasA, wasB = get(P, "/a"), get(P, "/b")
  P.unmount()
  local r = B.defrag(d)
  test("files there is no room to copy are left, and counted", 2, r.left)
  P = mounted(d)
  test("...whole", true, get(P, "/a") == wasA and get(P, "/b") == wasB)
end

print()
print("-- the room after a power cut --")
do
  local d = drive(nil, 128)
  assert(B.format(d, { label = "small" }))
  local P = mounted(d)
  while put(P, "/fill", ("f"):rep(P.size("/fill") + SS)) do end
  put(P, "/fill", ("f"):rep((P.spaceTotal() // SS - 3) * SS))
  local h = P.open("/fill", "w")               -- emptied, and the power goes
  local Q = mounted(drive(d.store, 128))
  test("what was freed can be written to", true, put(Q, "/more", ("m"):rep(20 * SS)))
end

print()
print("-- a drive that fails in the middle and comes back --")
do
  local d = drive(copy(full.store))
  local P = mounted(d)
  local h = P.open("/docs/new", "w")
  d.left = 3
  test("the write raises", false, (pcall(P.write, h, ("x"):rep(20000))))
  d.left = nil
  P.close(h)
  put(P, "/later", ("l"):rep(9000))
  -- And then the power, so that nothing is tidied up on the way out.
  P = mounted(drive(d.store))
  for i = 1, 4 do put(P, "/new" .. i, ("n"):rep(9000)) end
  local ok, later = pcall(get, P, "/later")
  test("what is written after it has blocks of its own", true, ok and later == ("l"):rep(9000))
end

print()
print("-- a locked drive --")
do
  local d = drive(copy(full.store))
  d.locked = true
  local P = mounted(d)
  test("it is read-only", true, P.isReadOnly())
  test("...and can be read", "old settings", get(P, "/settings"))
  local ok, why = put(P, "/settings", "mine")
  test("a save is refused, and says why", "nil drive is read only", tostring(ok) .. " " .. tostring(why))
  test("...so is a delete", false, (P.remove("/settings")))
  test("...a folder", false, (P.makeDirectory("/x")))
  test("...a new name", false, (P.rename("/settings", "/s")))
  P.unmount()
  ok, why = B.format(d, { label = "x" })
  test("a format does not say it worked", "false drive is read only", tostring(ok) .. " " .. tostring(why))
  ok, why = B.defrag(d)
  test("...nor a defrag", "nil drive is read only", tostring(ok) .. " " .. tostring(why))
  local r = B.check(d, { repair = true })
  test("...nor a repair", false, r.repaired)
  test("not locked, it is not read-only", false, mounted(drive(copy(full.store))).isReadOnly())
end

print()
print("-- what a check says about names --")
do
  -- A volume an older version left: the name of a deleted file, still there.
  local d = drive(copy(full.store))
  local P = mounted(d)
  local s = d.store[1]
  local inodeStart = string.unpack("<I4", s, 20)
  local rec = nil
  for i = inodeStart, inodeStart + 40 do           -- the inode of /settings: 12 bytes long
    local sec = d.store[i + 1] or ""
    for at = 1, #sec - 63, 64 do
      if sec:byte(at) == 1 and string.unpack("<I4", sec, at + 2) == 12 and not rec then
        rec = true
        d.store[i + 1] = sec:sub(1, at - 1) .. ("\0"):rep(64) .. sec:sub(at + 64)
      end
    end
  end
  local r = B.check(d)
  local text = table.concat(r.problems, "|")
  test("a name that leads nowhere is found", true, text:find("/settings", 1, true) ~= nil
    and text:find("name with no file", 1, true) ~= nil)
  B.check(d, { repair = true })
  test("...a repair takes it away", true, B.check(d).ok)
  P = mounted(d)
  test("...and nothing else", before["/docs/file12"], get(P, "/docs/file12"))
end
do
  -- A folder whose names are gone: its files are not.
  local d = drive(copy(full.store))
  local P = mounted(d)
  local listing
  for i, sec in pairs(d.store) do if sec:find("\1a....\1b", 1) and #sec == SS then listing = i end end
  test("(the listing of /old was found)", true, listing ~= nil)
  d.store[listing] = ("\200garbage"):rep(64)
  test("a damaged folder can be listed", 0, #mounted(drive(copy(d.store))).list("/old"))
  local text = table.concat(B.check(d).problems, "|")
  test("a check names the folder", true, text:find("listing of /old is damaged", 1, true) ~= nil)
  B.check(d, { repair = true })
  test("a repair makes it whole", true, B.check(d).ok)
  local found = 0
  for name, data in pairs(all(mounted(d))) do
    if name:match("^/lost%-%d+$") and (data == before["/old/a"] or data == before["/old/b"]) then found = found + 1 end
  end
  test("...and its files have a name again", 2, found)
end

print()
print("-- why not --")
do
  local P = mounted(drive(copy(full.store)))
  local h, why = P.open("/" .. ("long"):rep(20), "w")
  test("a name that is too long is called that", "nil name too long", tostring(h) .. " " .. tostring(why))
end

print()
print(string.format("Results: %d passed, %d failed", passed, failed))
if failed > 0 then print("*** TESTS FAILED ***"); os.exit(1) end
print("All tests passed.")
