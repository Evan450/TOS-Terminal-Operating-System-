-- ╔══════════════════════════════════════════════════════════════╗
-- ║  Regression Test: a guest starts where a guest may read       ║
-- ║                                                               ║
-- ║  The guest account's folder is /public. Its session started   ║
-- ║  in /, which a guest may not list, so the file list was empty ║
-- ║  and `ls` was refused; $HOME said /home/guest, which no       ║
-- ║  machine has. `passwd` asked a guest for the current password ║
-- ║  of an account that has none, took a new one twice, and then  ║
-- ║  called the first one wrong.                                  ║
-- ║                                                               ║
-- ║  Logs in with the real launcher and shells (fixture_shell).   ║
-- ╚══════════════════════════════════════════════════════════════╝
-- Run: lua usr/lib/tests/test_guest_session.lua   (from TOS-Dev)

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
local PUT = { ["/public/notice.txt"] = "welcome" }

print("=== at the command line ===")
do
  local b = bench.new({ user = "guest", put = PUT })
  test("it starts in the account's folder", has(b.cmd("pwd"), "/public"), b.cmd("pwd"))
  test("`ls` lists it", has(b.cmd("ls"), "notice.txt"), b.cmd("ls"))
  test("$HOME is that folder", has(b.cmd("echo $HOME"), "/public"), b.cmd("echo $HOME"))
  b.type("passwd"); b.key("enter")
  test("`passwd` says a guest has none", has(b.screen(), "no password") and not has(b.screen(), "Current"),
    b.screen())
end

print("=== in the full interface ===")
do
  local b = bench.new({ user = "guest", ui = "panels", put = PUT })
  test("the file list is that folder", b.S.browser.path == "/public" and b.select("notice.txt"),
    b.S.browser.path)
end

--! Whoever ticked a box changed everybody's bar, for good: the choice went
--! into /etc/tos.cfg, whatever the account.
print("=== a person's status bar is that person's ===")
for _, way in ipairs({ "the Settings app", "the menu" }) do
  for _, who in ipairs({ "guest", "alice" }) do
    local saved, stored = 0, {}
    local b = bench.new({ user = who, ui = "panels", put = PUT, config = {
      get = function(k) return stored[k] end, set = function(k, v) stored[k] = v end,
      save = function() saved = saved + 1; return true end } })
    test("(the bar shows memory)", has(b.rows()[25], "Memory:"), b.rows()[25])
    if way == "the menu" then
      b.send("key_down", "kb", 0, 67, "player")
      for _ = 1, 3 do b.key("right") end                          -- Settings, over the tiles
      b.key("enter"); b.key("down"); b.key("down"); b.key("enter") -- Status Bar
      b.key("enter"); b.ctrl("q")                                  -- memory off, done
    else
      b.type("settings"); b.key("enter"); b.key("tab"); b.key("enter")
      b.key("f4")
    end
    local bar = b.rows()[25]
    test(way .. ": " .. who .. " changes the bar", not has(bar, "Memory:") and has(bar, "Disk:"), b.screen())
    test("...and the machine's stays as it is", saved == 0 and stored.statusbar_widgets == nil, saved)
    local own = b.disk.data("/home/alice/.statusbar.cfg")
    test("...kept " .. (who == "guest" and "nowhere" or "at home"), (own ~= nil) == (who == "alice"), own)
    if own then
      b = bench.new({ user = "alice", ui = "panels", put = { ["/home/alice/.statusbar.cfg"] = own },
        config = { get = function(k) return k == "statusbar_widgets" and { "uptime" } or nil end } })
      test("...and there at the next login, before the machine's", not has(b.rows()[25], "Memory:")
        and has(b.rows()[25], "Disk:") and not has(b.rows()[25], "Uptime:"), b.rows()[25])
    end
  end
end
do
  local saved, stored = 0, { statusbar_widgets = { "uptime" } }
  local CFG = { get = function(k) return stored[k] end, set = function(k, v) stored[k] = v end,
                save = function() saved = saved + 1; return true end }
  local b = bench.new({ user = "alice", ui = "panels", config = CFG })
  test("who picked nothing has the machine's", has(b.rows()[25], "Uptime:"), b.rows()[25])
  b.type("settings"); b.key("enter"); b.key("tab")
  test("a user is not offered to set it", not has(b.screen(), "for everybody"), b.screen())
  b = bench.new({ user = "root", ui = "panels", config = CFG })
  b.type("settings"); b.key("enter"); b.key("tab"); b.key("enter")                 -- memory on
  test("an administrator's own is their own too", saved == 0, saved)
  for _ = 1, 7 do b.key("down") end
  b.key("enter")
  test("...until they say it is for everybody", saved == 1 and table.concat(stored.statusbar_widgets, " ") == "memory uptime",
    table.concat(stored.statusbar_widgets, " ") .. "\n" .. b.screen())
end

print("=== everyone else is where they were ===")
do
  local b = bench.new({ user = "alice" })
  test("a user starts at home", has(b.cmd("pwd"), "/home/alice"), b.cmd("pwd"))
  test("...and $HOME says so", has(b.cmd("echo $HOME"), "/home/alice"))
  b = bench.new({ user = "root" })
  test("root starts in /", b.cmd("pwd") == "/", b.cmd("pwd"))
  test("...and $HOME is /root", has(b.cmd("echo $HOME"), "/root"))
end

print("")
print(string.format("Results: %d passed, %d failed", passed, failed))
if failed > 0 then print("*** TESTS FAILED ***"); os.exit(1) end
print("All tests passed.")
