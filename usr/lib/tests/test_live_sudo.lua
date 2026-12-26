-- ╔══════════════════════════════════════════════════════════════╗
-- ║  Regression Test: sudo and a live view                         ║
-- ║                                                                ║
-- ║  `sudo ps --live` became `watch sudo ps`, so the tab ran sudo  ║
-- ║  once a second, and every second it asked for the elevation    ║
-- ║  password again. sudo is for one run of a command: it says so  ║
-- ║  before it asks for anything, and names the way that works.    ║
-- ║                                                                ║
-- ║  Types at a real seat (fixture_shell.lua).                     ║
-- ╚══════════════════════════════════════════════════════════════╝
-- Run: lua usr/lib/tests/test_live_sudo.lua   (from TOS-Dev)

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
local PASSWORD = "[sudo] elevation password"

--- A seat with elevation set up; `asked` counts the password prompts.
local function seat(ui)
  local b = bench.new({ user = "alice", ui = ui })
  assert(b.users.setElevation(b.users.sessionFor("root"), "opensesame", 3))
  local elevate = b.users.elevate
  b.asked = 0
  b.users.elevate = function(...) b.asked = b.asked + 1; return elevate(...) end
  return b
end
local function has(s, w) return s:find(w, 1, true) ~= nil end

print("=== sudo and a live view ===")
for _, c in ipairs({
  { "sudo df --live", "sudo -s, then df --live" },
  { "sudo df -f", "sudo -s, then df -f" },
  { "sudo watch df", "sudo -s, then watch df" },
  { "watch sudo df", "sudo -s, then watch df" },
  { "watch 5 sudo df", "sudo -s, then watch df" },
}) do
  local b = seat("panels")
  local out = b.cmd(c[1])
  test("`" .. c[1] .. "` asks for no password", not has(out, PASSWORD), out)
  test("...opens no live tab", not has(out, "LIVE"), out)
  test("...and says what works", has(out, c[2]), out)
end

print()
do
  local b = seat("panels")
  b.cmd("sudo -s"); b.type("opensesame"); b.key("enter")
  test("in an elevated shell it asked once", b.asked == 1, b.asked)
  local out = b.cmd("df --live")
  test("...and a live tab opens", has(out, "LIVE"), out)
  for _ = 1, 100 do b.send() end
  test("...and stays, with nothing asked again", has(b.screen(), "LIVE") and not has(b.screen(), PASSWORD), b.screen())
end

do
  local b = seat()
  b.cmd("sudo whoami"); b.type("opensesame"); b.key("enter")
  test("a command run once is asked about and run", b.asked == 1, b.screen())
  local out = b.cmd("sudo df --live")
  test("the command line says the same", has(out, "sudo -s, then df --live") and not has(out, PASSWORD), out)
end

print()
print(string.format("Results: %d passed, %d failed", passed, failed))
if failed > 0 then print("*** TESTS FAILED ***"); os.exit(1)
else print("All tests passed."); return true end
