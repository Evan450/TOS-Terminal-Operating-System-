-- ╔══════════════════════════════════════════════════════════════╗
-- ║  Regression Test: leaving asks about work that is not saved    ║
-- ║                                                                ║
-- ║  Closing an editor tab with changes asks first. The four ways  ║
-- ║  out of F10, `cli`, `logout`, `reboot`, `shutdown` and the     ║
-- ║  menus closed every tab and asked nothing. "CLI Mode" was the  ║
-- ║  nasty one: it sounds like a visit, and `tui` came back to a   ║
-- ║  shell without the tab. And a guest, who has no trash, was     ║
-- ║  told by the delete box that the file would go to it.          ║
-- ╚══════════════════════════════════════════════════════════════╝
-- Run: lua usr/lib/tests/test_leaving_unsaved.lua   (from TOS-Dev)

local passed, failed = 0, 0
local function test(name, cond, detail)
  if cond then passed = passed + 1; print("  PASS: " .. name)
  else
    failed = failed + 1
    print("  FAIL: " .. name .. (detail ~= nil and ("  (" .. tostring(detail) .. ")") or ""))
  end
end
local function has(s, w) return s:find(w, 1, true) ~= nil end
local bench = dofile("usr/lib/tests/fixture_shell.lua")

local CODE = { f2 = 60, f8 = 66, f10 = 68 }
local function fkey(b, name) b.send("key_down", "kb", 0, CODE[name], "player") end

--- Panels as root, with n.txt open; `dirty` types into it.
local function open(dirty)
  local b = bench.new({ user = "root", ui = "panels", put = { ["/root/n.txt"] = "one\n" },
    before = function(B)
      local ev = B.K.getEvent()
      ev.push = function(name) B.pushed = name end
      B.K.getEvent = function() return ev end
    end })
  b.cmd("edit /root/n.txt")
  if dirty then b.type("hello") end
  fkey(b, "f10"); return b
end
local function typed(line)
  return function(b) b.ctrl("q"); b.type(line); b.key("enter") end
end
local function left(b) return b.exited or b.rebooted or b.shutdown or b.pushed == "tos_logout" end
local function hasTab(b)
  for _, t in ipairs(b.S.tabs) do if t.type == "edit" and t.modified then return true end end
end

local WAYS = {
  { "F10, Reboot",    function(b) b.type("1") end, function(b) return b.rebooted end },
  { "F10, Shut down", function(b) b.type("2") end, function(b) return b.shutdown end },
  { "F10, Log out",   function(b) b.type("3") end, function(b) return b.pushed == "tos_logout" end },
  { "F10, CLI Mode",  function(b) b.type("4") end, function(b) return has(b.screen(), "TOS CLI") end },
  { "cli",      typed("cli"),      function(b) return has(b.screen(), "TOS CLI") end },
  { "logout",   typed("logout"),   function(b) return b.pushed == "tos_logout" end },
  { "reboot",   typed("reboot"),   function(b) return b.rebooted end },
  { "shutdown", typed("shutdown"), function(b) return b.shutdown end },
  { "the Log Out tile", function(b)
      b.ctrl("q")
      if b.S.tabs[1].view ~= "tiles" then fkey(b, "f2") end
      for i, app in ipairs(b.S.tabs[1].apps) do if app.id == "logout" then b.S.tabs[1].sel = i end end
      b.key("enter")
    end, function(b) return b.pushed == "tos_logout" end },
}
for _, w in ipairs(WAYS) do
  print("=== " .. w[1] .. " ===")
  local b = open(true)
  w[2](b)
  test("asks, and names the file", has(b.screen(), "Not saved: n.txt"), b.screen())
  test("...before anything happens", not w[3](b) and not left(b))
  if not left(b) and not w[3](b) then b.key("enter") end     -- Stay is the one in focus
  test("Stay keeps the tab and the work", not left(b) and hasTab(b) == true)
  if not left(b) and not w[3](b) then
    fkey(b, "f10"); w[2](b); b.key("right"); b.key("enter")
    test("Leave leaves", w[3](b), b.screen())
  end
  b = open(false)
  w[2](b)
  test("with nothing unsaved it does not ask", w[3](b), b.screen())
end

print("=== a guest deletes with F8 ===")
do
  local b = bench.new({ user = "guest", ui = "panels", put = { ["/tmp/g.txt"] = "x" } })
  b.cmd("cd /tmp")
  b.S.homeView = "files"; fkey(b, "f2")
  if not has(b.screen(), "g.txt") then fkey(b, "f2") end
  test("the file is there to delete", b.select("g.txt"), b.screen())
  fkey(b, "f8")
  local s = b.screen()
  test("the box does not promise the trash", has(s, "Delete 'g.txt'?") and has(s, "cannot be undone"), s)
end

print()
print(string.format("Results: %d passed, %d failed", passed, failed))
if failed > 0 then print("*** TESTS FAILED ***"); os.exit(1) end
print("All tests passed.")
