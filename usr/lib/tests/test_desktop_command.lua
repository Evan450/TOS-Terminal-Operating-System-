-- ╔══════════════════════════════════════════════════════════════╗
-- ║  Test: the `desktop` command                                  ║
-- ║                                                               ║
-- ║  All that the Desktop's menus do, typed: at the command line  ║
-- ║  and in the full interface, for a user, a guest, an admin who ║
-- ║  sets what everybody starts with, on a full disk, in a chain, ║
-- ║  and by a shortcut that opens itself.                         ║
-- ╚══════════════════════════════════════════════════════════════╝
-- Run: lua usr/lib/tests/test_desktop_command.lua   (from TOS-Dev)

local passed, failed = 0, 0
local function test(name, cond, detail)
  if cond then passed = passed + 1; print("  PASS: " .. name)
  else
    failed = failed + 1
    print("  FAIL: " .. name .. (detail ~= nil and ("  (" .. tostring(detail) .. ")") or ""))
  end
end
local function has(s, w) return tostring(s):find(w, 1, true) ~= nil end
local here = ((arg and arg[0]) or ""):gsub("[^/\\]*$", "")
local bench = dofile(here .. "fixture_shell.lua")
local CFG = "/home/alice/.desktop.cfg"

--- `line` answers something with `want` in it.
local function says(b, line, want, name)
  local out = b.cmd(line)
  test(name or line, has((out:gsub("%s+", " ")), want), out)
  return out
end
local function row(b, name)      -- its row in `desktop list`
  return (b.cmd("desktop list") .. "\n"):match("([^\n]*" .. name .. "[^\n]*)\n")
end

print("=== at the command line ===")
local b = bench.new({ user = "alice" })
says(b, "desktop", "Here: 'desktop list'", "alone it says where the tiles are, and what works here")
says(b, "desktop list", "3 ? Help help", "the tiles, their places and what they run")
says(b, "desktop add Say echo {What}", "Say is on the Desktop, at 7. It runs: echo {What} It asks for: What")
says(b, "desktop open say hi there", "hi there", "opened with its answer, in any spelling")
b.type("clear"); b.key("enter"); b.type("desktop open Say"); b.key("enter")
test("without one it asks", has(b.screen(), "\nWhat:"), b.screen())
b.type("a; b"); b.key("enter")
test("...and the answer is one word", has(b.screen(), "a; b"), b.screen())
says(b, "desktop move Log Out 9", "Log Out is at 9 now.", "a name of two words needs no quotes")
says(b, "desktop move Say 1", "Say is at 1 now, and Monitor at 7.", "a place that is taken: they change")
test("(and it is)", has(row(b, "Monitor"), "7 "), row(b, "Monitor"))
says(b, "desktop hide tut", "Tutorial is hidden", "the beginning of a name does")
test("the list has it, as hidden", has(row(b, "Tutorial"), " - "), row(b, "Tutorial"))
says(b, "desktop hide Tutorial", "hidden already")
says(b, "desktop move Tutorial 3", "desktop show Tutorial")
says(b, "desktop show Help", "is not hidden")
says(b, "desktop show all", "Every tile is shown")
says(b, "desktop show all", "No tile is hidden", "...and then there is none")
says(b, "desktop rename Log Out Leave", "Log Out is Leave now.")
says(b, "desktop rename Leave", "Log Out has its own name again.")
says(b, "desktop sign Help H", "Help has the sign H.")
test("(and it is)", has(row(b, "Help"), "H Help"), row(b, "Help"))
says(b, "desktop sign Help", "its own sign again")
says(b, "desktop sign Help HH", "A sign is one character")
says(b, "desktop set Say 'echo said | grep s'", "Say runs: echo said | grep s", "a command with a pipe in quotes")
says(b, "desktop open Say", "said", "...runs with its pipe")
says(b, "desktop open Say x", "asks for nothing")
says(b, "desktop set Help x", "not a shortcut")
says(b, "desktop rm Help", "Only a shortcut can be deleted")
says(b, "desktop rm Say", "Say is deleted. It ran: echo said | grep s")
says(b, "desktop rm Say", "There is no tile 'Say'")
says(b, "desktop move Help 500", "A place is a number from 1 to 240")
says(b, "desktop move Help", "Usage: desktop move NAME PLACE")
says(b, "desktop frob", "'desktop' has no 'frob'")
says(b, "desktop add " .. ("n"):rep(25) .. " x", "A name is up to 24 characters")
b.type("whoami"); b.key("enter"); b.type("desktop last Me"); b.key("enter")
test("the last command as a shortcut", has(b.screen(), "Me is on the Desktop. It runs: whoami"), b.screen())
says(b, "desktop add me x", "There is a shortcut 'me' already")
says(b, "desktop open Settings", "full-screen app", "what needs the full interface says so itself")
test("nothing of the tiles stays loaded here", not package.loaded["shell.panels.desktop"]
  and not package.loaded["shell.panels.deskmodel"] and not package.loaded["shell.panels.home"])

print("=== on a machine with little memory ===")
do
  -- `desktop list` ran out of it on a 1 MB stick, loading what draws the tiles.
  local draws = { "desktop", "home", "ui", "tabs", "deskedit", "form" }
  local asked = {}
  for _, n in ipairs(draws) do
    package.preload["shell.panels." .. n] = function() asked[#asked + 1] = n; error("not here") end
  end
  says(b, "desktop list", "3 ? Help help", "the list needs nothing that draws")
  says(b, "desktop move Help 8", "Help is at 8 now.", "...and moving a tile neither")
  says(b, "desktop open Me", "alice (USER)", "...nor opening one")
  test("(none was asked for)", #asked == 0, table.concat(asked, " "))
  for _, n in ipairs(draws) do package.preload["shell.panels." .. n] = nil end
  -- So it counts the places of a screen itself, as Home and the tab do.
  local lib, desk, odd = require("shell.panels.desktiles"), require("shell.panels.desktop"), nil
  for w = 30, 160 do
    for h = 8, 50 do
      for tier = 1, 2 do
        local S = { W = w, H = h, tier = tier, TILE_TOP = 4, TILE_H = h - 7 }
        for _, kind in ipairs({ "shell", "desktop" }) do
          local a, c = lib.shape(S, kind == "desktop"), desk.shape(S, { type = kind })
          if (a and a[1] .. "x" .. a[2]) ~= (c and c[1] .. "x" .. c[2]) then odd = w .. "x" .. h .. " " .. kind end
        end
      end
    end
  end
  test("it counts the places as the screen does, on every size", odd == nil, odd)
  for _, n in ipairs({ "desktiles", "desktop", "home", "ui", "tabs" }) do package.loaded["shell.panels." .. n] = nil end
end

print("=== shortcuts that open shortcuts ===")
b.cmd("desktop add Loop desktop open Loop")
says(b, "desktop open Loop", "these shortcuts open one another")
says(b, "desktop open Loop && echo on", "these shortcuts open one another", "...in a chain as well")
says(b, "desktop open Me && echo on", "alice (USER) on", "a tile in a chain")
b.cmd("desktop add Twice desktop open Me")
says(b, "desktop open Twice", "alice", "one that opens another is fine")

print("=== reset ===")
b.type("clear"); b.key("enter"); b.type("desktop reset"); b.key("enter")
test("it asks, and says what stays", has(b.screen(), "Your shortcuts (3) stay.") and has(b.screen(), "2. Reset"), b.screen())
b.key("enter")
test("Enter changes nothing", has(b.screen(), "Nothing is changed") and b.disk.data(CFG))
b.cmd("desktop hide Help")
says(b, "desktop reset -y", "as it came, with your shortcuts")
test("(they are)", has(row(b, "Twice"), "desktop open Me") and has(row(b, "Help"), "3 "), row(b, "Help"))
says(b, "desktop reset all -y", "as it came.")
test("everything: the file is gone", not b.disk.data(CFG))
says(b, "desktop reset now", "Usage: desktop reset [all] [-y]")

print("=== refused ===")
b.cmd("desktop move Help 9")
local before = b.disk.data(CFG)
b.disk.opts.room, b.disk.saysFull = 10, true
says(b, "desktop move Help 8", "Not saved", "a full disk")
test("...and the old layout is there", b.disk.data(CFG) == before)
b.disk.opts.room = nil
b.disk.put(CFG, "junk")
says(b, "desktop hide Help", "'desktop reset' starts it over", "a damaged file")
says(b, "desktop list", "it is damaged. The tiles are as they came.", "...and the list says so")
says(b, "desktop reset -y", "as it came.", "...and reset does")
b = bench.new({ user = "guest" })
says(b, "desktop hide Help", "A guest has no folder to keep it in", "a guest")
says(b, "desktop reset -y", "A guest has no Desktop of their own", "...has nothing to reset")

print("=== what everybody starts with ===")
b = bench.new({ user = "alice" })
says(b, "desktop default", "Permission denied", "a user may not")
b = bench.new({ user = "root" })
b.cmd("desktop move Help 9"); b.cmd("desktop add News cat /public/news"); b.cmd("desktop hide Tutorial")
says(b, "desktop default", "is what everybody starts with")
local made = b.disk.data("/etc/desktop.cfg")
b = bench.new({ user = "alice", put = { ["/etc/desktop.cfg"] = made } })
test("a new user has it", has(row(b, "Help"), "9 ") and has(row(b, "News"), "cat /public/news") and has(row(b, "Tutorial"), " - "))
b.cmd("desktop move Help 8")
test("...and arranges a copy", b.disk.data("/etc/desktop.cfg") == made and has(row(b, "Help"), "8 ") and has(row(b, "News"), "cat"))
says(b, "desktop reset all -y", "as it came")
test("...which reset takes away", has(row(b, "Help"), "9 "), row(b, "Help"))
b = bench.new({ user = "root", put = { ["/etc/desktop.cfg"] = made } })
says(b, "desktop default clear", "came with again")
test("(the file is gone)", not b.disk.data("/etc/desktop.cfg"))
says(b, "desktop default clear", "There is no /etc/desktop.cfg")

print("=== in the full interface ===")
b = bench.new({ user = "alice", ui = "panels", put = { ["/home/alice/docs/a.txt"] = "x" } })
if b.S.tabs[1].view ~= "tiles" then b.key("f2") end
local function typed(line) b.S.cmdline = ""; b.type(line); b.key("enter") end
typed("desktop add Say echo {What}"); typed("desktop move Say 9")
test("the tiles on the screen follow", (function()
  for _, a in ipairs(b.S.tabs[1].apps) do if a.label == "Say" then return a.at == 9 end end end)())
typed("desktop open Say"); test("it asks on its row", has(b.rows()[23], "What: "), b.rows()[23])
b.type("so"); b.key("enter"); test("...and runs", b.rows()[23] == "so", b.rows()[23])
typed("desktop open Settings"); test("a tile that is a tab opens it", b.S.tabs[b.S.activeTab].type == "settings")
b.S.activeTab = 1; b.key("f2"); typed("desktop"); test("alone it shows the tiles", b.S.tabs[1].view == "tiles")

print("=== `open` on a folder ===")
typed("open docs")
test("goes there and shows it", b.S.cwd == "/home/alice/docs" and b.S.tabs[1].view == "files" and has(b.screen(), "a.txt"), b.screen())
typed("open .."); test("...and back", b.S.cwd == "/home/alice", b.S.cwd)
b = bench.new({ user = "alice", put = { ["/home/alice/docs/a.txt"] = "x" } })
says(b, "open docs", "/home/alice/docs", "at the command line it says where that is")
test("(and is there)", has(b.cmd("ls"), "a.txt"))

print("")
print(string.format("Results: %d passed, %d failed", passed, failed))
if failed > 0 then print("*** TESTS FAILED ***"); os.exit(1) end
print("All tests passed.")
