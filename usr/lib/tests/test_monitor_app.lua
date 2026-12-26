-- ╔══════════════════════════════════════════════════════════╗
-- ║  Regression Test: Monitor app tab (shell.panels.monitorapp)║
-- ║                                                            ║
-- ║  The full-screen Ctrl+T replacement. Pins: open is find-   ║
-- ║  or-create, refresh keeps the selection on the same thing, ║
-- ║  branches open and close, actions route through            ║
-- ║  kernel.monitorAct (switch/kill/killtree/tsr/svc) with the ║
-- ║  client-side canAct greying, a branch is killed only after ║
-- ║  a yes, a switch suspends idle draws, and every size of    ║
-- ║  screen is drawn inside its edges. The rows themselves:    ║
-- ║  test_proctree.lua.                                        ║
-- ╚══════════════════════════════════════════════════════════╝
-- Run: lua usr/lib/tests/test_monitor_app.lua   (from the TOS-Dev root)

local passed, failed = 0, 0
local function test(name, cond, detail)
  if cond then passed = passed + 1; print("  PASS: " .. name)
  else failed = failed + 1; print("  FAIL: " .. name .. (detail and "  (" .. tostring(detail) .. ")" or "")) end
end
local function eq(name, expected, actual)
  test(name .. "  (got " .. tostring(actual) .. ")", expected == actual)
end

package.path = "tos/?.lua;../../../tos/?.lua;TOS-Dev/tos/?.lua;" .. package.path
package.loaded["computer"] = { uptime = function() return 0 end }
package.loaded["unicode"] = assert(loadfile("usr/lib/tests/fixture_glass.lua"))().unicode

-- ── Kernel API stub (what _TOS.kernel exposes to the shell) ────────
-- Rows as kernel.proctree.gather makes them: in the tree's order, with depth,
-- last (of its siblings) and under (how many are beneath).
local kcalls, asked = {}, nil
local function proc(id, depth, t)
  t.kind, t.id, t.depth, t.pid = "proc", "p" .. id, depth, id
  t.owner, t.state, t.cpu = t.owner or "root", "waiting", 0.1
  t.under, t.procs = t.under or 0, t.under or 0
  return t
end
local function svc(name, t)
  t = t or {}
  t.kind, t.id, t.depth, t.name, t.label, t.canAct, t.under = "svc", "s:" .. name, 2, name, name, true, 0
  t.status = t.status or (t.running and "running" or "stopped")
  return t
end
local function machine(services, extra)
  local rows = { { kind = "kernel", id = "kernel", depth = 0, last = true, label = "TOS 1.5", right = "up 5s" } }
  for _, r in ipairs(extra or {}) do rows[#rows + 1] = r end
  rows[#rows + 1] = proc(2, 1, { label = "Shell — root (seat 1)", isFg = true, canAct = true, under = 2 })
  rows[#rows + 1] = { kind = "tab", id = "tab:edit:notes", depth = 2, label = "notes.txt", tab = 1, right = "tab", under = 0 }
  rows[#rows + 1] = proc(8, 2, { label = "tetris", canAct = true, last = true })
  rows[#rows + 1] = proc(7, 1, { label = "sshd  (kernel)", owner = "kernel" })
  rows[#rows + 1] = { kind = "group", id = "services", depth = 1, last = true, label = "Services", under = #services }
  for i, s in ipairs(services) do s.last = i == #services; rows[#rows + 1] = s end
  rows[1].under = #rows - 1
  return { vitals = "up 5s  ·  mem [####--------] 100K/512K free 412K  ·  3 proc", rows = rows }
end
local canned = machine({ svc("clusterd") })
_G._TOS = {
  kernel = {
    monitorList = function(displayIdx, sess, opts) asked = opts; return canned end,
    monitorAct = function(action, id)
      kcalls[#kcalls + 1] = { action = action, id = id }
      return true, 2
    end,
  },
}

local mon = require("shell.panels.monitorapp")

-- ── Shared state stub ──────────────────────────────────────────────
local function newS(W, H)
  local painted = {}
  local D = {
    painted = painted,
    set  = function(x, y, s)
      painted[#painted + 1] = { y = y, s = tostring(s) }
      if x - 1 + (utf8.len(s) or #s) > (W or 80) or y > (H or 25) then painted.over = s end
    end,
    fill = function() end,
  }
  return {
    D = D, W = W or 80, H = H or 25, displayIdx = 1,
    T = { fg = 1, bg = 2, dim = 3, title = 4, highlight = 5,
          sel_fg = 6, sel_bg = 7, error = 8, warning = 9 },
    tabs = { { type = "shell", label = "Shell" } },
    activeTab = 1,
  }
end
local function painted(S, tab)
  for i = #S.D.painted, 1, -1 do S.D.painted[i] = nil end
  mon.draw(S, tab)
  local out = {}
  for _, p in ipairs(S.D.painted) do out[#out + 1] = p.s end
  return table.concat(out, "\n")
end
local function on(tab) return tab.rows[tab.sel] and tab.rows[tab.sel].id end
local function go(tab, id) for i, r in ipairs(tab.rows) do if r.id == id then tab.sel = i end end end
local DOWN, UP, LEFT, RIGHT, ENTER, END = 208, 200, 203, 205, 28, 207

print("=== Monitor app tab Tests ===")
print()

-- ── open: find-or-create + refresh ─────────────────────────────────
local S = newS()
local tab = mon.open(S)
eq("open creates a monitor tab", "monitor", tab.type)
eq("open focuses it", 2, S.activeTab)
eq("rows populated from kernel.monitorList", 7, #tab.rows)
test("vitals captured", tab.vitals ~= nil)
test("the kernel is told this shell's tabs, for the tree", asked.tabs == S.tabs)
S.activeTab = 1
local again = mon.open(S)
test("second open reuses the tab", again == tab and #S.tabs == 2)
eq("and refocuses it", 2, S.activeTab)

-- ── selection: every row is one, clamped at the ends ───────────────
eq("the first look is on the first process", "p2", on(tab))
mon.handleKey(S, tab, nil, DOWN)
eq("down moves to the next row", "tab:edit:notes", on(tab))
mon.handleKey(S, tab, nil, END)
eq("End goes to the last", "s:clusterd", on(tab))
mon.handleKey(S, tab, nil, DOWN)
eq("down clamps at the end", "s:clusterd", on(tab))
mon.handleKey(S, tab, nil, UP)
eq("up goes back to the group, which is a row as well", "services", on(tab))

-- ── branches ───────────────────────────────────────────────────────
mon.handleKey(S, tab, nil, LEFT)
eq("Left closes a branch", 6, #tab.rows)
eq("...and stays on it", "services", on(tab))
test("...which says how many it holds", painted(S, tab):find("└+ Services (1)", 1, true))
mon.refresh(S, tab)
eq("a live look leaves it closed", 6, #tab.rows)
mon.handleKey(S, tab, nil, RIGHT)
eq("Right opens it", 7, #tab.rows)
mon.handleKey(S, tab, nil, RIGHT)
eq("Right again goes in", "s:clusterd", on(tab))
mon.handleKey(S, tab, nil, LEFT)
eq("Left on a leaf goes to its parent", "services", on(tab))
mon.handleKey(S, tab, nil, ENTER)
eq("Enter on a group closes it too", 6, #tab.rows)
mon.handleKey(S, tab, nil, ENTER)

-- ── drawn inside every screen, with what the keys do ───────────────
for _, size in ipairs({ { 50, 16 }, { 80, 25 }, { 160, 50 } }) do
  local S2 = newS(size[1], size[2])
  local t2 = mon.open(S2)
  for _, more in ipairs({ false, true }) do
    t2.more = more
    local ok, text = pcall(painted, S2, t2)
    test(size[1] .. "x" .. size[2] .. " draws" .. (more and ", with details" or ""), ok, text)
    test("...inside its edges", S2.D.painted.over == nil, S2.D.painted.over)
    test("...with the tree", ok and text:find("├─ Shell — root (seat 1)", 1, true) and text:find("│  └─ tetris", 1, true))
    test("...the keys", ok and text:find("K Kill", 1, true) and text:find("^Q Close", 1, true), text)
    test("...and a word about the selected one", ok and text:find("In front, and waits", 1, true)
      or text:find("Waits for something", 1, true), text)
  end
end

-- ── actions route through kernel.monitorAct ────────────────────────
-- k on a canAct=false row: refused client-side, no kernel call.
go(tab, "p7")                             -- the kernel proc (canAct=false)
kcalls = {}
mon.handleKey(S, tab, 107, nil)           -- k
eq("kill on protected row makes NO kernel call", 0, #kcalls)
test("and explains itself", tab.msg ~= nil)

-- Enter on a svc row toggles it.
go(tab, "s:clusterd")
kcalls = {}
mon.handleKey(S, tab, nil, ENTER)
eq("svc toggle called", 1, #kcalls)
eq("svc action name", "svc", kcalls[1].action)
eq("svc id is the service name", "clusterd", kcalls[1].id)

-- Enter on a proc row switches to it and suspends idle draws.
go(tab, "p7")
kcalls = {}
mon.handleKey(S, tab, nil, ENTER)
eq("switch called", "switch", kcalls[1] and kcalls[1].action)
eq("switch id is the pid", 7, kcalls[1] and kcalls[1].id)
test("switch suspends idle repaints", S.suspendIdleDraw == true)
S.suspendIdleDraw = nil

-- Enter on a tab goes to the tab.
go(tab, "tab:edit:notes")
kcalls = {}
mon.handleKey(S, tab, nil, ENTER)
test("Enter on a tab goes to it, and asks the kernel nothing", S.activeTab == 1 and #kcalls == 0)
S.activeTab = 2

-- k on an actionable row kills through the kernel.
go(tab, "p8")
kcalls = {}
mon.handleKey(S, tab, 107, nil)           -- k
eq("kill called", "kill", kcalls[1] and kcalls[1].action)
eq("kill id is the pid", 8, kcalls[1] and kcalls[1].id)

-- k on a process with others under it asks first.
go(tab, "p2")
kcalls = {}
mon.handleKey(S, tab, 107, nil)
eq("a branch is not killed at the first key", 0, #kcalls)
test("...the question is on the screen", painted(S, tab):find("Kill Shell", 1, true))
mon.handleKey(S, tab, 110, nil)           -- n
test("...no is no", #kcalls == 0 and tab.ask == nil)
mon.handleKey(S, tab, 107, nil)
mon.handleKey(S, tab, nil, ENTER)
test("...and Enter is not a yes", #kcalls == 0 and tab.ask == nil)
mon.handleKey(S, tab, 107, nil)
mon.handleKey(S, tab, 111, nil)           -- o
eq("...o is only it", "kill", kcalls[1] and kcalls[1].action)
mon.handleKey(S, tab, 107, nil)
mon.handleKey(S, tab, 121, nil)           -- y
eq("...y is all of it", "killtree", kcalls[2] and kcalls[2].action)
eq("...from the same process", 2, kcalls[2] and kcalls[2].id)
test("...and it says how many went", tostring(tab.msg and tab.msg[1]):find("Killed 2", 1, true))

tab.rows[tab.sel].doing = "running"
kcalls = {}
mon.handleKey(S, tab, 107, nil)
test("the shell that shows this is not asked about: it says how to end it",
  #kcalls == 0 and tab.ask == nil and tostring(tab.msg and tab.msg[1]):find("exit", 1, true))
tab.rows[tab.sel].doing = nil

-- t toggles TSR.
go(tab, "p2")
kcalls = {}
mon.handleKey(S, tab, 116, nil)           -- t
eq("tsr called", "tsr", kcalls[1] and kcalls[1].action)

-- ── the mouse ──────────────────────────────────────────────────────
kcalls = {}
tab.scroll = 0
mon.draw(S, tab)
mon.handleClick(S, tab, { x = 20, y = 5 + 3, button = 0 })
eq("a click selects", "p8", on(tab))
eq("...and does nothing else", 0, #kcalls)
mon.handleClick(S, tab, { x = 20, y = 5 + 3, button = 0 })
eq("a second one does what Enter does", "switch", kcalls[1] and kcalls[1].action)
S.suspendIdleDraw = nil
mon.handleClick(S, tab, { x = 3, y = 5 + 1, button = 0 })
eq("a click on a branch's lines closes it", 5, #tab.rows)
mon.handleClick(S, tab, { x = 3, y = 5 + 1, button = 0 })
eq("...and opens it", 7, #tab.rows)

-- ── refresh keeps the selection on the same ENTRY, not index ───────
go(tab, "s:clusterd")
canned = machine({ svc("other", { running = true }), svc("clusterd") },
  { proc(9, 1, { label = "new", canAct = true }) })
mon.refresh(S, tab)
eq("selection follows clusterd to its new index", "s:clusterd", on(tab))
eq("...", 9, tab.sel)
-- And a vanished selection stays on the list.
canned = machine({ svc("other", { running = true }) })
mon.refresh(S, tab)
eq("vanished selection lands on a row that is there", 7, tab.sel)

-- ── kernel API missing: degrade with a message, don't crash ────────
local realList = _G._TOS.kernel.monitorList
_G._TOS.kernel.monitorList = nil
local S2 = newS()
local tab2 = mon.open(S2)
eq("no kernel feed -> empty rows", 0, #tab2.rows)
test("and a visible message", tab2.msg ~= nil)
test("...that can be drawn, and closed", pcall(mon.draw, S2, tab2) and pcall(mon.handleKey, S2, tab2, 107, nil)
  and mon.handleKey(S2, tab2, 17, nil) == 3 and #S2.tabs == 1)
_G._TOS.kernel.monitorList = realList

-- ── tick refreshes (the event loop's live hook) ────────────────────
canned = { vitals = "up 8s", rows = { proc(1, 0, { label = "x" }) } }
local dl = mon.tick(S, tab)
eq("tick returns a full-draw hint", 3, dl)
eq("tick re-snapshots", 1, #tab.rows)

-- ── Ctrl+Q closes the tab, and the tree leaves memory ──────────────
S.activeTab = 2
test("the tree is loaded while it is open", package.loaded["kernel.proctree"] ~= nil)
mon.handleKey(S, tab, 17, nil)            -- Ctrl+Q
eq("Ctrl+Q closes the monitor tab", 1, #S.tabs)
eq("...and drops it", nil, package.loaded["kernel.proctree"])

-- ── A service row shows the kernel's words for its state ──────────
-- On a machine with no network card the four network services read
-- "stopped" here; the feed carries monitor.svcStatus's wording.
do
  canned = machine({ svc("clusterd", { status = "not loaded: needs network hardware" }) })
  for _, W in ipairs({ 80, 50 }) do
    local S3 = newS(W)
    local said = false
    for line in painted(S3, mon.open(S3)):gmatch("[^\n]+") do
      if line:find("clusterd", 1, true) and line:find(W == 80 and "not loaded: needs network hardware"
        or "not loaded: needs", 1, true) then said = true end
    end
    eq("an unloaded service says why, not 'stopped', on " .. W .. " columns", true, said)
  end
end

print()
print(string.format("Results: %d passed, %d failed", passed, failed))
if failed > 0 then print("*** TESTS FAILED ***"); os.exit(1)
else print("All tests passed.") end
return true
