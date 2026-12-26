-- ╔══════════════════════════════════════════════════════════════╗
-- ║  Regression Test: a tab that fails is one tab                  ║
-- ║                                                                ║
-- ║  The shell draws Settings, Chat, Mail, HELPER and the others   ║
-- ║  itself and hands them their keys, so an error in one was the  ║
-- ║  shell's own. HELPER, short of memory on a 1280 KB machine,    ║
-- ║  put the person at the login screen, with the unsaved text in  ║
-- ║  every other tab gone.                                         ║
-- ║                                                                ║
-- ║  At a real seat (fixture_shell.lua), with a tab that fails     ║
-- ║  when it is drawn, by a key, by a click, by what is pasted and ║
-- ║  while nobody does anything.                                   ║
-- ╚══════════════════════════════════════════════════════════════╝
-- Run: lua usr/lib/tests/test_app_tab_error.lua   (from TOS-Dev)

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

-- Clicks come through the mouse add-on; without its file they are not tried.
local MOUSE
for _, p in ipairs({ here .. "../../../../TOS-Extras/modules/mouse/usr/lib/mouse.lua",
                     "../TOS-Extras/modules/mouse/usr/lib/mouse.lua" }) do
  local h = io.open(p, "rb")
  if h then MOUSE = MOUSE or h:read("a"); h:close() end
end

--- A seat with an editor open, and the add-on's tab in front.
local function seat()
  local b = bench.new({ user = "root", ui = "panels", put = { ["/root/a.txt"] = "one\n",
    ["/usr/lib/mouse.lua"] = MOUSE } })
  local app = { fail = nil, drawn = 0 }
  local function may(what)
    if app.fail == what then error("no room for the " .. what, 0) end
  end
  if MOUSE then package.loaded["mouse"] = load(MOUSE, "=mouse")() end
  package.loaded["helperapp"] = {
    draw = function(S)
      may("picture"); app.drawn = app.drawn + 1
      S.D.fill(1, 2, S.W, S.H - 1, " ", S.T.fg, S.T.bg)
      S.D.set(2, 5, "the add-on's tab", S.T.fg, S.T.bg)
    end,
    handleKey = function() may("key"); return 1 end,
    handleClick = function() may("click"); return 1 end,
    paste = function() may("text"); return 1 end,
    tick = function() may("clock"); return 1 end,
    bar = { "Helper" },
    menus = function()
      return { { label = "Helper", items = { { label = "Do It", run = function() may("menu"); return 1 end } } } }
    end,
  }
  b.type("edit /root/a.txt"); b.key("enter"); b.type("unsaved ")
  b.app = app
  function b.open()
    require("shell.panels.tabs").create(b.S, "helper", "Helper", { interval = 1 })
    b.send("tos_focus")
  end
  return b
end
local function alive(b) return coroutine.status(b.co) ~= "dead" end

for _, case in ipairs({
  { "picture", "drawn", function(b) b.app.fail = "picture"; b.open() end },
  { "picture", "drawn again", function(b) b.open(); b.app.fail = "picture"; b.key("x", 120) end },
  { "key", "typed into", function(b) b.open(); b.app.fail = "key"; b.key("x", 120) end },
  { "click", "clicked", function(b) b.open(); b.app.fail = "click"; b.send("touch", "scr", 10, 8, 0, "player") end },
  { "text", "pasted into", function(b) b.open(); b.app.fail = "text"; b.paste("hello") end },
  { "menu", "used from its menu", function(b)
      b.open(); b.app.fail = "menu"
      b.send("key_down", "kb", 0, 67, "player"); b.key("enter"); b.key("enter")
    end },
  { "clock", "left alone", function(b) b.open(); b.app.fail = "clock"; b.glass.clock = b.glass.clock + 5; b.send(nil) end },
}) do if case[1] ~= "click" or MOUSE then
  print("=== a tab that fails when " .. case[2] .. " ===")
  local b = seat()
  local ok, err = pcall(case[3], b)
  local up = ok and alive(b)
  test("the session goes on", up, err or "ended")
  if up then
    local s = b.screen()
    test("the tab says that it stopped, and why", has(s, "Helper") and has(s, "stopped") and has(s, "no room for the " .. case[1]), s)
    test("...and what one can do", has(s, "Enter Try Again") and has(s, "Close"), s)
    local n = b.app.drawn
    b.key("x", 120); b.send("touch", "scr", 10, 8, 0, "player"); b.paste("hello")
    test("nothing reaches it meanwhile", alive(b) and b.app.drawn == n and has(b.screen(), "stopped"), b.screen())
    b.app.fail = nil
    b.key("enter")
    test("Enter tries again", has(b.screen(), "the add-on's tab") and not has(b.screen(), "stopped"), b.screen())
    b.app.fail = "picture"; b.key("x", 120)
    b.ctrl("q")
    test("and it can be closed", #b.S.tabs == 2, #b.S.tabs)
    local text
    for _, t in ipairs(b.S.tabs) do if t.type == "edit" then text = t.lines and t.lines[1] end end
    test("the text in the other tab is there", text == "unsaved one", text)
  end
end end

print()
print(string.format("Results: %d passed, %d failed", passed, failed))
if failed > 0 then print("*** TESTS FAILED ***"); os.exit(1) end
print("All tests passed.")
