-- ╔══════════════════════════════════════════════════════════════╗
-- ║  Regression Test: "Trashed" means it is gone from there       ║
-- ║                                                                ║
-- ║  Where a disk will not let go of a file (a locked floppy, a    ║
-- ║  folder under an overlay), the trash copies it, the removal    ║
-- ║  does nothing, and `rm` and F8 said "Trashed" over a file that ║
-- ║  was still there. `rm --hard` believed the disk the same way.  ║
-- ║                                                                ║
-- ║  A real seat, with a second disk that refuses.                 ║
-- ╚══════════════════════════════════════════════════════════════╝
-- Run: lua usr/lib/tests/test_rm_still_there.lua   (from TOS-Dev)

local passed, failed = 0, 0
local function test(name, cond, detail)
  if cond then passed = passed + 1; print("  PASS: " .. name)
  else
    failed = failed + 1
    print("  FAIL: " .. name .. (detail ~= nil and ("  (" .. tostring(detail) .. ")") or ""))
  end
end
local function has(s, w) return tostring(s):gsub("%s+", " "):find(w, 1, true) ~= nil end

local here = ((arg and arg[0]) or ""):gsub("[^/\\]*$", "")
local bench = dofile(here .. "fixture_shell.lua")

--- A seat with /public/stuck: files can be read there and never leave.
--- `says` is what the disk answers to a removal it does not do.
local function seat(ui, says)
  local stuck = bench.newDisk({ address = "stuck" })
  stuck.put("/note.txt", "keep me")
  stuck.remove = function() return says end
  stuck.rename = function() return false end
  local b = bench.new({ ui = ui, user = "adam",
    put = { ["/home/adam/plain.txt"] = "bye" },
    before = function(B) assert(B.fs.mount("/public/stuck", stuck)) end })
  b.stuck = stuck
  return b
end

print("=== rm ===")
do
  local b = seat("cli", false)
  local out = b.cmd("rm /public/stuck/note.txt")
  test("(the file is still there)", b.stuck.exists("/note.txt"))
  test("rm does not say Trashed", not has(out, "Trashed:"), out)
  test("...it says it is still there", has(out, "still there"), out)
  out = b.cmd("rm plain.txt")
  test("one that does go is trashed as before", has(out, "Trashed: plain.txt"), out)
end
do
  local b = seat("cli", true)
  local out = b.cmd("rm --hard /public/stuck/note.txt")
  test("--hard: a disk that says yes and keeps it", has(out, "still there") and not has(out, "Removed:"), out)
end

--! On a full disk `rm` of the big file said "Trashed", and not one byte came
--! back: the trash is on the same disk, and nothing said so.
print()
print("=== to make room ===")
for _, how in ipairs({ "rm", "F8" }) do
  local b = seat(how == "rm" and "cli" or "panels", false)
  local function drop()
    if how == "rm" then return b.cmd("rm plain.txt") end
    b.S.homeView = "files"; b.S.browser.focused = true
    b.key("f2")
    test("(the file is selected)", b.select("plain.txt"), b.screen())
    b.key("f8"); b.type("y"); b.key("left"); b.key("enter")
    return b.S.lastOut and b.S.lastOut[1] or ""
  end
  b.disk.spaceUsed = function() return 1e7 - 2000 end
  local out = drop()
  test(how .. ": on a full disk it says how the room comes back", has(out, "Trashed: plain.txt") and has(out, "trash empty"), out)
end
do
  local out = seat("cli", false).cmd("rm plain.txt")
  test("with room there is no word of it", has(out, "Trashed: plain.txt") and not has(out, "trash empty"), out)
end

print()
print("=== F8 in the file browser ===")
do
  local b = seat("panels", false)
  b.type("cd /public/stuck"); b.key("enter")
  b.S.homeView = "files"; b.S.browser.focused = true
  b.key("f2")
  test("(the file is selected)", b.select("note.txt"), b.screen())
  b.key("f8"); b.type("y")
  b.key("left"); b.key("enter")
  test("(still there)", b.stuck.exists("/note.txt"))
  local said = b.S.lastOut and b.S.lastOut[1] or ""
  test("it says so", has(said, "still there"), said .. b.screen())
end

print()
print(string.format("Results: %d passed, %d failed", passed, failed))
if failed > 0 then print("*** TESTS FAILED ***"); os.exit(1)
else print("All tests passed."); return true end
