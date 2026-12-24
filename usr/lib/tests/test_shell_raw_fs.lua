-- ╔══════════════════════════════════════════════════════════════╗
-- ║  Regression Test: a command writes as the person who typed it  ║
-- ║                                                                ║
-- ║  `screendump PATH` wrote through the kernel's own filesystem,  ║
-- ║  which asks nobody's permission, so a USER account could       ║
-- ║  replace any file on the machine with a picture of its screen: ║
-- ║  another user's diary, /etc/users.dat, /init.lua. `/group new` ║
-- ║  in Chat wrote /etc/chat-groups.cfg the same way, for anyone,  ║
-- ║  though the manual calls that file admin-managed. And `crash   ║
-- ║  PATH`, which an ADMIN may run, read files only root may.      ║
-- ║                                                                ║
-- ║  Types at a real seat (fixture_shell.lua): real accounts, real ║
-- ║  securefs, in-memory disk.                                     ║
-- ╚══════════════════════════════════════════════════════════════╝
-- Run: lua usr/lib/tests/test_shell_raw_fs.lua   (from TOS-Dev)

local passed, failed = 0, 0
local function test(name, cond, detail)
  if cond then passed = passed + 1; print("  PASS: " .. name)
  else
    failed = failed + 1
    print("  FAIL: " .. name .. (detail ~= nil and ("  (" .. tostring(detail) .. ")") or ""))
  end
end

local here = ((arg and arg[0]) or ""):gsub("[^/\\]*$", "")
local bench = dofile(here .. "fixture_shell.lua")

print("=== a command writes as the person who typed it ===")

print()
print("-- screendump, as a USER --")
do
  local b = bench.new({ user = "alice", put = {
    ["/home/bob/diary.txt"] = "bob private", ["/init.lua"] = "-- BOOT",
    ["/home/alice/x.txt"] = "mine" } })
  local shadow = b.disk.data("/etc/users.dat")
  assert(shadow and #shadow > 0, "setup: no accounts on the disk")

  local out = b.cmd("screendump /home/bob/diary.txt")
  test("another user's file is untouched", b.disk.data("/home/bob/diary.txt") == "bob private")
  test("...and the refusal is shown", out:find("Could not write", 1, true) ~= nil, out)
  test("...not a success", out:find("captured", 1, true) == nil)
  b.cmd("screendump /etc/users.dat")
  test("the account file is untouched", b.disk.data("/etc/users.dat") == shadow)
  b.cmd("screendump /init.lua")
  test("the boot file is untouched", b.disk.data("/init.lua") == "-- BOOT")

  out = b.cmd("screendump shot.txt")
  test("her own folder still works", (b.disk.data("/home/alice/shot.txt") or ""):find("TOS screendump", 1, true) ~= nil)
  test("...and says so", out:find("captured", 1, true) ~= nil, out)
end

print()
print("-- crash, as an ADMIN --")
do
  local b = bench.new({ user = "adam", put = {
    ["/root/plans.txt"] = "ROOT ONLY", ["/var/crash/report-1.txt"] = "it fell over" } })
  test("a report is still listed", b.cmd("crash"):find("report-1.txt", 1, true) ~= nil)
  test("...and still read", b.cmd("crash report-1.txt"):find("it fell over", 1, true) ~= nil)
  local out = b.cmd("crash /root/plans.txt")
  test("a file only root may read is not shown", out:find("ROOT ONLY", 1, true) == nil, out)
end

print()
print("-- chat groups --")
do
  local function group(user)
    local trust = { LEVEL = { TRUSTED = 2 }, listPeers = function() return {} end,
                    getLevel = function() return 0 end }
    local b = bench.new({ user = user, ui = "panels", net = {
      getTrust = function() return trust end,
      getProtocol = function() return { TYPE = { MSG = "M", MSG_ACK = "A" } } end,
      on = function() return 1 end, off = function() end } })
    b.cmd("chat")
    b.type("/group new ops bob"); b.key("enter")
    return b, b.screen()
  end
  local b, scr = group("alice")
  test("a USER does not write the machine's group file", b.disk.data("/etc/chat-groups.cfg") == nil)
  test("...and is told why", scr:find("Only an admin can change", 1, true) ~= nil, scr)
  b, scr = group("adam")
  test("an ADMIN still can", (b.disk.data("/etc/chat-groups.cfg") or ""):find("ops", 1, true) ~= nil, scr)
  test("...and sees it done", scr:find("Created @ops", 1, true) ~= nil or scr:find("@ops", 1, true) ~= nil, scr)
end

print()
print(string.format("Results: %d passed, %d failed", passed, failed))
if failed > 0 then print("*** TESTS FAILED ***"); os.exit(1)
else print("All tests passed."); return true end
