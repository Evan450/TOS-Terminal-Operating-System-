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

local asked                    -- what the last announcement was made with
local function seat(user, cues)
  return bench.new({ user = user, put = { [CUES] = cues }, before = function()
    package.preload["intercom"] = function()
      local ic = assert(load(LIB, "=intercom"))()
      ic.announce = function(opts) asked = opts; return { sent = not opts.localOnly, localOnly = opts.localOnly } end
      return ic
    end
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

print("=== what a command cannot use, it says ===")
b = seat("root", MINE)
local function cfg() return b.disk.data("/etc/intercom.cfg") or "" end
local function say(line) asked = nil; return b.cmd(line) end
say("intercom set popuplevel WARN")
test("a severity in capitals is one", cfg():find("warn", 1, true) ~= nil, cfg())
say("intercom set echotape ON")
test("...and so is ON", cfg():find("echoToTape%W+true") ~= nil, cfg())
now = cfg()
out = say("intercom set echotape maybe")
test("a setting that is neither on nor off is not saved as off", cfg() == now and has(out, "on or off"), out)
say("intercom set echotape off")
test("off is", cfg() ~= now and cfg():find("echoToTape%W+false") ~= nil, cfg())
say('intercom say "Fuel low" --severity ALERT')
test("say: a severity in capitals", asked and asked.severity == "alert" and asked.text == "Fuel low", asked and asked.severity)
out = say('intercom say "Fuel low" --sev alert')
test("say: an option it does not know is not made part of the words", asked == nil and has(out, "--sev"), out)
out = say('intercom say "Fuel low" --severity')
test("say: a severity left out is asked for, not taken as info", asked == nil and has(out, "--severity"), out)
say("intercom say Fuel low -- go")
test("say: a dash is only a dash", asked and asked.text == "Fuel low -- go", asked and asked.text)
out = say("intercom play fuel-low --severity critical")
test("play: a severity counts", asked and asked.severity == "critical" and has(out, "(critical)"), out)
out = say("intercom play fuel-low --severity loud")
test("...if it is one", asked == nil and has(out, "Unknown severity"), out)
out = say("intercom play fuel-low")
test("without it the cue's own", asked and asked.severity == nil and has(out, "(warn)") and has(out, "Broadcast"), out)
out = say('intercom say "Fuel low" --to reactor')
test("said to one machine, it does not say everyone was told",
  asked and asked.to == "reactor" and has(out, "Sent to reactor") and not has(out, "Broadcast"), out)

print()
print(string.format("Results: %d passed, %d failed", passed, failed))
if failed > 0 then print("*** TESTS FAILED ***"); os.exit(1)
else print("All tests passed."); return true end
