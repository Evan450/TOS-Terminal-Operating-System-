-- ╔══════════════════════════════════════════════════════════════╗
-- ║  Regression Test: the trash keeps what fits                   ║
-- ║                                                               ║
-- ║  Every `rm` deleted the oldest things in the trash for good,  ║
-- ║  however empty it was: the purge counted down the room the    ║
-- ║  new file needs, by the size of what it removed, and never    ║
-- ║  looked at the room there already was. The manual told people ║
-- ║  to treat `rm` as permanent. Drives the real kernel.trash.    ║
-- ╚══════════════════════════════════════════════════════════════╝
-- Run: lua usr/lib/tests/test_trash_purge.lua   (from TOS-Dev)

local passed, failed = 0, 0
local function test(name, cond, detail)
  if cond then passed = passed + 1; print("  PASS: " .. name)
  else
    failed = failed + 1
    print("  FAIL: " .. name .. (detail ~= nil and ("  (" .. tostring(detail) .. ")") or ""))
  end
end

package.path = "tos/?.lua;tos/?/init.lua;TOS-Dev/tos/?.lua;TOS-Dev/tos/?/init.lua;" .. package.path
package.loaded["computer"] = { uptime = function() return 0 end }
local serialize = require("kernel.serialize")
local trash = require("kernel.trash")

-- A disk as OC's is: folders exist through what is in them, a folder's size
-- is 0, renaming and removing one takes all of it.
local files
local function under(p, dir) return p:sub(1, #dir + 1) == dir .. "/" end
local fs = {
  exists = function(p)
    if files[p] ~= nil then return true end
    for f in pairs(files) do if under(f, p) then return true end end
    return false
  end,
  isDirectory = function(p)
    if files[p] ~= nil then return false end
    for f in pairs(files) do if under(f, p) then return true end end
    return false
  end,
  normalize = function(p) return p end,
  makeDirectory = function() return true end,
  readFile = function(p) return files[p] end,
  writeFile = function(p, d) files[p] = d; return true end,
  size = function(p) return #(files[p] or "") end,
  remove = function(p)
    files[p] = nil
    for f in pairs(files) do if under(f, p) then files[f] = nil end end
    return true
  end,
  rename = function(a, b)
    local moved = {}
    for f, d in pairs(files) do
      if f == a or under(f, a) then moved[b .. f:sub(#a + 1)] = d; files[f] = nil end
    end
    for f, d in pairs(moved) do files[f] = d end
    return next(moved) ~= nil
  end,
  list = function(dir)
    local seen, out = {}, {}
    for p in pairs(files) do
      if under(p, dir) then
        local n, more = p:sub(#dir + 2):match("^([^/]+)(/?)")
        if not seen[n] then seen[n] = true; out[#out + 1] = n .. more end
      end
    end
    return out
  end,
}
local session = { user = "alice", tier = 1, home = "/home/alice" }
local clock = 1000
os.time = function() return clock end
local function start(cfg)
  files = {}
  trash.init({ securefs = fs, fs = fs, users = { currentSession = function() return session end },
    serialize = serialize, config = { get = function(k) return cfg and cfg[k] end } })
end
local function rm(path) clock = clock + 1; return trash.put(path, session) end
local function names()
  local t = {}
  for _, e in ipairs(trash.list(session)) do t[#t + 1] = (e.origin or "?"):match("[^/]+$") end
  table.sort(t)
  return table.concat(t, " ")
end

print("=== The trash keeps what fits ===")
start()
for _, n in ipairs({ "a", "b", "c", "d" }) do
  files["/public/" .. n] = string.rep(n, 100)
  test("rm " .. n, (rm("/public/" .. n)))
end
test("four small files are all still there", names() == "a b c d", names())
files["/public/big"] = string.rep("x", 50000)
rm("/public/big")
test("a file bigger than all of them takes none with it", names() == "a b big c d", names())
test("...and the first can still be restored", trash.restore("a", { session = session }) == true
  and files["/public/a"] == string.rep("a", 100))

print("=== At the limits, the oldest go, and only as many as it takes ===")
start({ trashMaxMB = 1000 / 1048576 })       -- 1000 bytes
for _, n in ipairs({ "a", "b", "c" }) do files["/public/" .. n] = string.rep(n, 300); rm("/public/" .. n) end
files["/public/d"] = string.rep("d", 300); rm("/public/d")
test("one over: the oldest one goes", names() == "b c d", names())
files["/public/e"] = string.rep("e", 600); rm("/public/e")
test("a bigger one takes two", names() == "d e", names())
files["/public/f"] = string.rep("f", 100); rm("/public/f")
test("exactly full is not over", names() == "d e f", names())
files["/public/g"] = string.rep("g", 1001)
local ok, why = rm("/public/g")
test("one that can never fit is refused, and nothing is lost for it",
  ok == false and names() == "d e f" and files["/public/g"] ~= nil, tostring(why) .. " " .. names())

start({ trashMaxItems = 3 })
for i = 1, 5 do files["/public/n" .. i] = "x"; rm("/public/n" .. i) end
test("the count has a limit too", names() == "n3 n4 n5", names())

print("=== A folder counts for what is in it ===")
start({ trashMaxMB = 1000 / 1048576 })
files["/public/old"] = string.rep("o", 300); rm("/public/old")
files["/public/proj/one"] = string.rep("1", 400)
files["/public/proj/sub/two"] = string.rep("2", 400)
test("a folder is trashed", (rm("/public/proj")))
test("...and room is made for all of it", names() == "proj", names())
files["/public/huge/one"] = string.rep("1", 700)
files["/public/huge/two"] = string.rep("2", 700)
ok = rm("/public/huge")
test("a folder over the limit is refused as a file is", ok == false and names() == "proj"
  and files["/public/huge/one"] ~= nil, names())

print()
print(string.format("Results: %d passed, %d failed", passed, failed))
if failed > 0 then print("*** TESTS FAILED ***"); os.exit(1) end
print("All tests passed.")
