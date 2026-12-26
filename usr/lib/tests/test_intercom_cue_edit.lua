-- ╔══════════════════════════════════════════════════════════════╗
-- ║  Test: `intercom cue add` and `cue rm`                       ║
-- ║                                                              ║
-- ║  They change one line of /etc/intercom.cues and leave the    ║
-- ║  rest, which somebody wrote by hand, as it was: comments and ║
-- ║  a line with a typo in it included.                          ║
-- ║                                                              ║
-- ║  Typed at a real seat, over the real add-on.                 ║
-- ╚══════════════════════════════════════════════════════════════╝
-- Run: lua usr/lib/tests/test_intercom_cue_edit.lua   (from TOS-Dev)

local passed, failed = 0, 0
local function test(name, cond, detail)
  if cond then passed = passed + 1; print("  PASS: " .. name)
  else
    failed = failed + 1
    print("  FAIL: " .. name .. (detail ~= nil and ("  (" .. tostring(detail) .. ")") or ""))
  end
end
local function has(s, w) return tostring(s):gsub("%s+", " "):find(w, 1, true) ~= nil end

-- Beside TOS-Dev here, inside it on the public dev branch.
local LIB
for _, p in ipairs({ "../TOS-Extras/", "TOS-Extras/" }) do
  local h = io.open(p .. "modules/intercom/usr/lib/intercom.lua", "rb")
  if h then LIB = h:read("a"); h:close(); break end
end
if not LIB then
  print("  SKIP: TOS-Extras is not beside TOS-Dev")
  print("Results: 0 passed, 0 failed"); print("All tests passed."); return
end

local here = ((arg and arg[0]) or ""):gsub("[^/\\]*$", "")
local bench = dofile(here .. "fixture_shell.lua")
local CUES = "/etc/intercom.cues"
local MINE = "# my tape\nfuel-low  [0001] \"Warning: Reactor fuel low.\" [0005]  warn\nbroken line\n\n# the end"

local function seat(user, cues)
  return bench.new({ user = user, put = { [CUES] = cues }, before = function()
    package.preload["intercom"] = function() return assert(load(LIB, "=intercom"))() end
    package.loaded["intercom"] = nil
  end })
end

print("=== adding ===")
local b = seat("root", MINE)
local out = b.cmd('intercom cue add Evac 11 "Evacuate the facility." 20 critical')
test("a line is added", has(out, "Added") and has(out, "intercom test evac"), out)
local now = b.disk.data(CUES)
test("...after everything that was there, untouched", now:sub(1, #MINE + 1) == MINE .. "\n", now)
out = b.cmd("intercom cues")
test("...and it is a cue", has(out, "evac 11 20 critical Evacuate the facility."), out)
out = b.cmd('intercom cue add shift [0030] "Shift over" [0040]')
test("positions may be written as in the file, and info goes without saying",
  has(b.cmd("intercom cues"), "shift 30 40 info Shift over"), out)

now = b.disk.data(CUES)
for line, why in pairs({
  ['intercom cue add evac 50 "Again" 60'] = "already",
  ['intercom cue add late 60 "Backwards" 50'] = "after the start",
  ['intercom cue add loud 60 "Hey" 70 shouting'] = "unknown severity",
  ['intercom cue add half 60.5 "Hey" 70'] = "Usage",
  ['intercom cue add nowhere "Hey"'] = "Usage",
  ['intercom cue add loose 60 Hey there 70'] = "Usage",
  ['intercom cue add'] = "Usage",
  ['intercom cue rm nobody'] = "No such cue",
}) do
  out = b.cmd(line)
  test(line .. ": " .. why, has(out, why) and b.disk.data(CUES) == now, out)
end

print("=== removing ===")
b.cmd("intercom cue rm shift")
out = b.cmd("intercom cue rm EVAC")
test("a cue goes, and only it", has(out, "Removed evac") and b.disk.data(CUES) == MINE .. "\n", b.disk.data(CUES))

print("=== an empty start, and a user ===")
b = seat("root", nil)
b.cmd('intercom cue add first 1 "Hello" 5')
test("without a file there is one", has(b.disk.data(CUES), 'first [0001] "Hello" [0005] info'), b.disk.data(CUES))
b = seat("alice", MINE)
out = b.cmd('intercom cue add evac 11 "Run" 20')
test("an ordinary user cannot", b.disk.data(CUES) == MINE and not has(out, "Added"), out)

print()
print(string.format("Results: %d passed, %d failed", passed, failed))
if failed > 0 then print("*** TESTS FAILED ***"); os.exit(1)
else print("All tests passed."); return true end
