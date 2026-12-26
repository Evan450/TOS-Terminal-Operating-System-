-- ╔══════════════════════════════════════════════════════════════╗
-- ║  Regression Test: nothing leans on debug.sethook              ║
-- ║                                                                ║
-- ║  OpenComputers' machine.lua builds the sandbox's debug table   ║
-- ║  out of exactly four entries (getinfo, traceback, getlocal,    ║
-- ║  getupvalue) and keeps sethook: the machine enforces its "too  ║
-- ║  long without yielding" deadline with it, and guest code that  ║
-- ║  could call it could disarm that.                              ║
-- ║                                                                ║
-- ║  TOS built three limits on it all the same: the scheduler's    ║
-- ║  budget for a process, rsh's for a command and the cluster     ║
-- ║  Manager's cancel. Off-box they worked, and on every real      ║
-- ║  machine `if debug and debug.sethook then` skipped them        ║
-- ║  without a word. Since 2026-12-25 programs, rsh commands and   ║
-- ║  cluster tasks have countdowns in their loops instead          ║
-- ║  (kernel.instrument; test_time_slices.lua, test_remote_env.lua ║
-- ║  and test_cluster_long_tasks.lua hold them to it with a debug  ║
-- ║  table like OpenComputers'), and nothing may go back.          ║
-- ╚══════════════════════════════════════════════════════════════╝
-- Run: lua usr/lib/tests/test_sethook_absent.lua   (from the TOS-Dev root)

local passed, failed = 0, 0
local function test(name, cond, why)
  if cond then passed = passed + 1; print("  PASS: " .. name)
  else failed = failed + 1; print("  FAIL: " .. name .. (why and "  (" .. tostring(why) .. ")" or "")) end
end
local function eq(name, expected, actual)
  test(name, expected == actual, "expected " .. tostring(expected) .. ", got " .. tostring(actual))
end

local here = (arg and arg[0]) or "usr/lib/tests/test_sethook_absent.lua"
local base = here:gsub("[^/\\]*$", "")

print("=== nothing leans on debug.sethook ===")
print()
do
  local list = assert(loadfile("tos/system_manifest.lua"))()
  local paths, read, users = {}, 0, {}
  for _, f in ipairs(list) do paths[#paths + 1] = f.path:sub(2) end
  for _, dir in ipairs({ "../TOS-Extras/", "TOS-Extras/" }) do
    paths[#paths + 1] = dir .. "cluster/manager-skeleton/usr/lib/cluster-manager.lua"
  end
  for _, path in ipairs(paths) do
    local h = path:match("%.lua$") and io.open(path, "rb")
    if h then
      read = read + 1
      for line in h:read("a"):gmatch("[^\r\n]+") do
        local code = line:gsub("%-%-.*$", "")
        if code:find("sethook", 1, true) then users[#users + 1] = path end
      end
      h:close()
    end
  end
  test("the system's files were read (" .. read .. ")", read > 100)
  eq("none of them uses the hook", "", table.concat(users, " "))
end

-- ── Corroboration from the reference tree, if it is here ───────────
-- OpenOS is real OpenComputers code. If it never reaches for sethook while
-- freely reaching for traceback, that is independent evidence that OC's
-- debug table is real but sethook-less.
--
-- Read in pure Lua from an explicit file list, NOT by shelling out to grep:
-- the first version of this ran `grep` through io.popen, which on Windows
-- silently found nothing and turned "no hits for sethook" into a PASS. A
-- check that cannot tell success from a failed lookup is worse than no
-- check. Every file below is verified readable first, and the traceback
-- assertion is what proves the reads actually happened.
print()
print("-- corroboration: what real OC code uses --")
do
  local REF = {
    "Reference/OpenOS/openos/lib/tty.lua",
    "Reference/OpenOS/openos/lib/process.lua",
    "Reference/OpenOS/openos/lib/package.lua",
    "Reference/OpenOS/openos/init.lua",
  }
  local function readRef(rel)
    for _, p in ipairs({ base .. "../../../../" .. rel, "../" .. rel, rel }) do
      local fh = io.open(p, "r")
      if fh then local s = fh:read("*a"); fh:close(); return s end
    end
  end
  local read, sethook, traceback = 0, 0, 0
  for _, rel in ipairs(REF) do
    local src = readRef(rel)
    if src then
      read = read + 1
      if src:find("debug.sethook", 1, true) then sethook = sethook + 1 end
      if src:find("debug.traceback", 1, true) then traceback = traceback + 1 end
    end
  end
  if read == 0 then
    print("  (skipped: Reference/OpenOS is not in this checkout)")
  else
    eq("all reference files were readable", #REF, read)
    -- This one is the anti-vacuity guard: if it fails, the reads did not
    -- work and the sethook result below means nothing.
    test("OpenOS does use debug.traceback (proves the reads landed)", traceback > 0)
    eq("OpenOS never uses debug.sethook", 0, sethook)
  end
end

print()
print(string.format("Results: %d passed, %d failed", passed, failed))
if failed > 0 then print("*** TESTS FAILED ***"); os.exit(1)
else print("All tests passed."); return true end
