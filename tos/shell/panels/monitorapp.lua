-- SPDX-License-Identifier: GPL-3.0-or-later
-- Copyright (C) 2026 Discover! Interactive
-- ╔══════════════════════════════════════════════════════╗
-- ║  TOS Shell - System Monitor App (tab)                ║
-- ║                                                      ║
-- ║  Everything that runs, as a tree: what the kernel     ║
-- ║  runs under the kernel, what a shell started under    ║
-- ║  that shell. Opened by Ctrl+T (the kernel sends       ║
-- ║  "tos_monitor") or by `monitor` / `top`.              ║
-- ║                                                      ║
-- ║  This is the drawing and the keys. The rows and the   ║
-- ║  actions come from the kernel: kernel.monitorList     ║
-- ║  leaves out what this session may not see, and        ║
-- ║  monitorAct asks again who the CALLING PROCESS is, so ║
-- ║  the canAct on a row only greys it.                   ║
-- ╚══════════════════════════════════════════════════════╝

local ui      = require("shell.panels.ui")
local tabsMod = require("shell.panels.tabs")
local helpers = require("shell.panels.helpers")

local M = {}

-- Everything about the tree is asked of kernel.proctree when it is needed,
-- so that it is in memory while a Monitor is open and not before or after.
local function tree() return require("kernel.proctree") end
function M.onClose() package.loaded["kernel.proctree"] = nil end

local function kernelAPI()
  local TOS = _G._TOS
  return TOS and TOS.kernel or nil
end

-- ── Layout ───────────────────────────────────────────────────
-- Row 1 the top bar (drawn by the shell) · 2 the rail · 3 the vitals · 4 the
-- heading · from 5 the list · with room for it a rail and a few lines about
-- what is selected · H-1 a message, or those lines' first where there is no
-- room for more · H the row every tab has. D gives the lines a third of the
-- screen.

local LIST_TOP = 5

--- Rows for the list, and for what is said about the selected one.
local function layout(tab, H)
  local about = tab.more and math.max(4, H // 3) or H >= 40 and 7 or H >= 22 and 3 or 0
  return math.max(1, H - LIST_TOP - 1 - (about > 0 and about + 1 or 0)), about
end

local function clampScroll(tab, H)
  local listH = layout(tab, H)
  local scroll = tab.scroll or 0
  if tab.sel <= scroll then scroll = tab.sel - 1 end
  if tab.sel > scroll + listH then scroll = tab.sel - listH end
  tab.scroll = math.max(0, math.min(scroll, #tab.rows - listH))
end

-- ── Data ─────────────────────────────────────────────────────

--- Show the branches as they are open now, on the row with the id `at`.
local function fold(tab, at)
  tab.rows = tree().fold(tab.all, tab.open)
  tab.sel = math.min(tab.sel or 1, #tab.rows)
  for i, r in ipairs(tab.rows) do if r.id == at then tab.sel = i; break end end
  if tab.sel < 1 then tab.sel = 1 end
end

--- Ask the kernel again, staying on the same thing when it is still there.
function M.refresh(S, tab)
  local k, snap = kernelAPI(), nil
  if k and k.monitorList then
    local ok, s = pcall(k.monitorList, S.displayIdx, helpers.sessionOf(S),
      { tabs = S.tabs, activeTab = S.activeTab, W = S.W, small = S.H < 22 })
    if ok then snap = s else tab.msg = { tostring(s), S.T.error } end
  end
  local prev = tab.rows and tab.rows[tab.sel or 0]
  tab.all, tab.vitals = snap and snap.rows or {}, snap and snap.vitals or nil
  tab.open, tab.memo = tab.open or {}, tab.memo or {}
  if not snap then tab.msg = tab.msg or { "System monitor data unavailable.", S.T.error } end
  local at = prev and prev.id
  if not prev then
    -- First look: on the first process, which is the shell more often than not.
    for _, r in ipairs(tab.all) do if r.kind == "proc" then at = r.id; break end end
  end
  tree().shares(tab.all, tab.memo)
  fold(tab, at)
end

--- Find-or-create the Monitor tab and focus it.
function M.open(S)
  local idx = tabsMod.find(S, "monitor")
  local tab
  if idx then
    tab = S.tabs[idx]
    S.activeTab = idx
  else
    tab = tabsMod.create(S, "monitor", "Monitor",
      { sel = 1, scroll = 0, live = true, interval = 2 })
  end
  M.refresh(S, tab)
  return tab
end

-- ── Drawing ──────────────────────────────────────────────────

local function rowColour(r, T)
  if r.isFg or r.running then return T.highlight or T.fg end
  if r.kind == "proc" then return (r.tsr or not r.canAct) and T.dim or T.fg end
  return (r.kind == "kernel" or r.kind == "tab") and T.fg or T.dim
end

--- What Enter does to this row, in a word, or nil.
local function enterDoes(r)
  if not r then return nil end
  if r.kind == "svc" then return r.running and "Stop" or "Start" end
  return (r.kind == "proc" or r.tab) and "Switch" or nil
end

function M.draw(S, tab)
  local D, T, W, H = S.D, S.T, S.W, S.H
  if not tab.rows then M.refresh(S, tab) end
  clampScroll(tab, H)
  local tr = tree()
  local listH, about = layout(tab, H)

  D.fill(1, 2, W, H - 1, " ", T.fg, T.bg)
  ui.drawRail(D, T, 2, W, { { label = "§ System Monitor" } },
    { labelFg = T.title or T.fg })
  if tab.vitals then D.set(2, 3, tr.pad(tab.vitals, W - 2), T.highlight or T.fg, T.bg) end
  D.set(1, 4, tr.head(W), T.dim, T.bg)

  for i = 1, listH do
    local idx = tab.scroll + i
    local r = tab.rows[idx]
    if not r then break end
    if idx == tab.sel then
      D.set(1, LIST_TOP + i - 1, tr.pad(tr.line(r, W), W), T.sel_fg or T.bg, T.sel_bg or T.highlight)
    else
      D.set(1, LIST_TOP + i - 1, tr.line(r, W), rowColour(r, T), T.bg)
    end
  end

  local r = tab.rows[tab.sel]
  local said = r and tr.detail(r) or {}
  if about > 0 and r then
    local y = LIST_TOP + listH
    ui.drawRail(D, T, y, W, { { label = tr.cut(tostring(r.label or r.name), W - 12) } },
      { labelFg = T.title or T.fg })
    for i, line in ipairs(tr.wrap(said, W - 2)) do
      if i > about then break end
      D.set(2, y + i, line, i == 1 and T.fg or T.dim, T.bg)
    end
  end

  local msg = tab.ask and { tab.ask.text, T.title or T.fg } or tab.msg
    or (about == 0 and said[1] and { said[1], T.dim })
  if msg then D.set(2, H - 1, tr.pad(tostring(msg[1]), W - 2), msg[2] or T.dim, T.bg) end

  local kind, enter = r and r.kind, enterDoes(r)
  ui.statusRow(S, { math.min(tab.sel, #tab.rows) .. "/" .. #tab.rows }, {
    enter and "Enter " .. enter or false,
    kind == "proc" and "K Kill" or false, kind == "proc" and "T TSR" or false,
    "D Details", "F9 Menus", "R Refresh", require("shell.keys").quitHint(S.who) .. " Close" })
end

--- Menus on row 1 (apps.lua). An entry presses the tab's own key; one that the
--- selected row has no use for is off, and says why.
M.bar = { "Process", "View" }

function M.menus(S, tab)
  if not tab.rows then M.refresh(S, tab) end
  local r = tab.rows[tab.sel] or {}
  local svc, enter = r.kind == "svc", enterDoes(r)
  local none = r.kind ~= "proc" and "the selected row is not a process"
    or not r.canAct and "you may not act on this one" or nil
  local branch = (r.under or 0) == 0 and "nothing is under this row" or nil
  return { { label = "Process", items = {
    { label = enter or "Switch", key = "Enter", off = not enter and "there is nothing to go to" or nil,
      cmd = svc and "service " .. enter:lower() .. " " .. r.name or nil },
    { label = "Kill", key = "K", cmd = r.pid and "kill " .. r.pid or nil,
      off = none or r.doing == "running" and "it is the shell you are in: `exit` ends it" or nil },
    { label = r.tsr and "Not Resident" or "Keep Resident (TSR)", key = "T", off = none },
  } }, { label = "View", items = {
    { label = "Open Branch", key = "Right", off = branch or not r.folded and "it is open" or nil },
    { label = "Close Branch", key = "Left", off = branch or r.folded and "it is closed" or nil },
    { label = tab.more and "Fewer Details" or "More Details", key = "D" },
    { sep = true },
    { label = "Refresh", key = "R" },
    { label = "Close", key = require("shell.keys").quitHint(S.who), press = "quit" },
  } } }
end

-- ── Actions ──────────────────────────────────────────────────

local function act(S, tab, action, id, okMsg)
  local k = kernelAPI()
  if not (k and k.monitorAct) then
    tab.msg = { "Monitor actions unavailable.", S.T.error }
    return 3
  end
  local okCall, ok, err = pcall(k.monitorAct, action, id)
  if not okCall then ok, err = false, ok end
  if ok then
    if action == "killtree" then okMsg = "Killed " .. tostring(err) end
    tab.msg = okMsg and { okMsg, S.T.highlight } or nil
    if action == "switch" then
      -- Foreground just moved to the target process; stop painting until
      -- input (or tos_focus / Ctrl+T) proves the shell is in front again.
      S.suspendIdleDraw = true
    end
  else
    tab.msg = { tostring(err or "action failed"), S.T.error }
  end
  M.refresh(S, tab)
  return 3
end

local function toggle(tab, r)
  tab.open[r.id] = r.folded and true or false
  fold(tab, r.id)
  return 3
end

local function activate(S, tab)
  local r = tab.rows and tab.rows[tab.sel]
  if not r then return 0 end
  if r.kind == "svc" then
    return act(S, tab, "svc", r.name,
      (r.running and "Stopping " or "Starting ") .. tostring(r.name))
  elseif r.tab and r.tabType ~= "program" then
    S.activeTab = r.tab            -- a tab, or a job whose output is one
    return 3
  elseif r.kind == "proc" then
    return act(S, tab, "switch", r.pid)
  elseif (r.under or 0) > 0 then return toggle(tab, r) end
  tab.more = not tab.more
  return 3
end

local function kill(S, tab, r)
  if r.kind ~= "proc" then
    tab.msg = { r.kind == "svc" and "Enter stops a service." or r.kind == "tab" and "Go to the tab and close it there."
      or "Not a process: there is nothing to kill.", S.T.warning }
  elseif not r.canAct then tab.msg = { "Not permitted.", S.T.warning }
  elseif r.doing == "running" then
    tab.msg = { "This is the shell you are in: `exit` ends it.", S.T.warning }
  else
    local q = tree().question(r, S.W)
    if not q then return act(S, tab, "kill", r.pid, "Killed PID " .. r.pid) end
    tab.ask = { pid = r.pid, text = q }
  end
  return 3
end

-- ── Input ────────────────────────────────────────────────────

--- Keyboard. Returns (drawLevel[, result]).
function M.handleKey(S, tab, ch, co, deps)
  if not tab.rows then M.refresh(S, tab) end
  local rows = tab.rows
  local listH = layout(tab, S.H)
  local r = rows[tab.sel]
  ch = ch or 0

  if tab.ask then
    -- Only a clear yes kills. The PID was asked about, so the row may move.
    local pid = tab.ask.pid
    tab.ask, tab.msg = nil, nil
    if ch == 121 or ch == 89 then return act(S, tab, "killtree", pid) end
    if ch == 111 or ch == 79 then return act(S, tab, "kill", pid, "Killed PID " .. pid) end
    return 3
  end
  if require("shell.keys").isQuit(ch, co, true, S.who) then  -- the quit key: close
    tabsMod.close(S)
    return 3
  end
  local by = ({ [200] = -1, [208] = 1, [201] = -listH, [209] = listH,
    [199] = -#rows, [207] = #rows })[co]
  if by then                                          -- Up, Down, PgUp, PgDn, Home, End
    tab.sel = math.max(1, math.min(#rows, tab.sel + by))
    tab.msg = nil
  elseif not r then return 0
  elseif co == 203 or co == 205 then                  -- Left closes, Right opens
    fold(tab, tree().step(rows, tab.sel, tab.open, co == 205))
  elseif ch == 114 or ch == 82 then M.refresh(S, tab) -- R
  elseif ch == 100 or ch == 68 then tab.more = not tab.more   -- D
  elseif co == 28 then return activate(S, tab)        -- Enter
  elseif ch == 107 or ch == 75 then return kill(S, tab, r)    -- K
  elseif (ch == 116 or ch == 84) and r.kind == "proc" then    -- T
    if r.canAct then return act(S, tab, "tsr", r.pid) end
    tab.msg = { "Not permitted.", S.T.warning }
  else return 0 end
  return 3
end

--- Mouse click: the first selects, one on the selected row does what Enter
--- does. On a branch's lines it opens or closes the branch. Right-click only
--- selects.
function M.handleClick(S, tab, ev, deps)
  if not tab.rows then M.refresh(S, tab) end
  local idx = (tab.scroll or 0) + (ev.y - LIST_TOP + 1)
  local r = tab.rows[idx]
  if ev.y < LIST_TOP or ev.y >= LIST_TOP + layout(tab, S.H) or not r then return 0 end
  tab.ask = nil
  local was = tab.sel
  tab.sel = idx
  if ev.button == 1 then return 3 end
  if (r.under or 0) > 0 and ev.x and ev.x <= 1 + 3 * (r.depth or 0) then return toggle(tab, r) end
  if idx == was then return activate(S, tab) end
  return 3
end

--- Mouse scroll: move the selection.
function M.handleScroll(S, tab, ev)
  if not tab.rows then M.refresh(S, tab) end
  local dir = (ev.dir or 0) > 0 and -1 or 1
  local newSel = math.max(1, math.min(#tab.rows, tab.sel + dir))
  if newSel == tab.sel then return 0 end
  tab.sel = newSel
  return 3
end

--- Periodic live refresh (driven by the event loop while this tab is
--- front and the shell is foreground). Returns a redraw hint.
function M.tick(S, tab)
  M.refresh(S, tab)
  return 3
end

return M
