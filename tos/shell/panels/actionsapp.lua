-- SPDX-License-Identifier: GPL-3.0-or-later
-- Copyright (C) 2026 Discover! Interactive
-- ╔══════════════════════════════════════════════════════════╗
-- ║  TOS Shell - the Actions tab                             ║
-- ║                                                          ║
-- ║  The list of what can be done (actions.lua), by subject. ║
-- ║  What is typed searches it, Enter does what is lit: a    ║
-- ║  box asks for what the command needs, the line goes      ║
-- ║  through the shell's executor like a typed one, and a    ║
-- ║  short answer stands under the list. A long one, or a    ║
-- ║  program, takes a tab of its own as it does from Home.   ║
-- ╚══════════════════════════════════════════════════════════╝

local ui      = require("shell.panels.ui")
local tabsMod = require("shell.panels.tabs")
local keys    = require("shell.keys")
local tc      = require("shell.panels.textcol")

local M = {}

local function tr(key, default, ...)
  local ok, i18n = pcall(require, "kernel.i18n")
  if ok and i18n and i18n.t then return i18n.t(key, default, ...) end
  return select("#", ...) > 0 and string.format(default, ...) or default
end
local function actions() return require("shell.panels.actions") end
local function isHead(row) return row:byte() == 35 end

-- ============================================================
-- The list
-- ============================================================

--- The first row from `at` in the direction `dir` that does something, or nil.
local function real(rows, at, dir)
  while rows[at] and isHead(rows[at]) do at = at + dir end
  return rows[at] and at or nil
end

--- What the search leaves, with the one called that lit, or the first.
local function search(tab, words)
  tab.query, tab.answer = words, nil
  tab.rows = actions().filter(tab.all, words)
  tab.sel, tab.top = words ~= "" and actions().named(tab.rows, words) or real(tab.rows, 1, 1) or 0, 0
  tab.count = 0
  for _, row in ipairs(tab.rows) do if not isHead(row) then tab.count = tab.count + 1 end end
end

--- Open the tab, or go to it, with `words` searched for.
function M.open(S, words)
  local idx = tabsMod.find(S, "actions")
  local tab = idx and S.tabs[idx] or tabsMod.create(S, "actions", tr("act.title", "Actions"), {})
  if idx then S.activeTab = idx end
  tab.all = actions().all(S)
  search(tab, words or tab.query or "")
  return tab
end

function M.onClose() package.loaded["shell.panels.actions"] = nil end

--- Where the rows of the list are: the first, and how many. An answer takes
--- what it needs from the end of them, and leaves four on 16 rows: the
--- executor gives an answer of over eight lines a tab of its own.
local function place(S, tab)
  local under = tab.answer and math.min(#tab.answer.lines, S.H - 8) + 1 or 1
  return 3, math.max(1, S.H - 3 - under), under
end

-- ============================================================
-- Doing one
-- ============================================================

--- Run `line` as if it had been typed, and keep a short answer here.
--! What Home had on its output row is put back: the answer is this tab's, and
--! Home would have shown it a second time.
local function run(S, tab, line, exec)
  local wasLines, wasOut = S.outLines, S.lastOut
  S.outLines, S.lastOut = nil, nil
  local ok, err = pcall(exec, line)
  if not ok then S.lastOut = { "Error: " .. tostring(err), S.T.error } end
  if S.tabs[S.activeTab] == tab then
    local said = S.outLines or { S.lastOut or { tr("act.done", "Done."), S.T.highlight } }
    tab.answer = { cmd = line, lines = require("shell.panels.helpers").expandBuf(S, said) }
    tab.all = actions().all(S)              -- it may have been about who may do what
    S.outLines, S.lastOut = wasLines, wasOut
  end
end

--- Do the row that is lit.
local function doIt(S, tab, exec)
  local row = tab.rows[tab.sel]
  if not (row and exec) then return 0 end
  local line, none = actions().ask(S, row)
  if line then run(S, tab, line, exec)
  elseif none then
    local _, _, label = actions().read(row)
    tab.answer = { cmd = label, lines = { { tr("act.nothing", "Nothing to choose: %s.", none), S.T.warning } } }
  end
  return 3
end

-- ============================================================
-- Drawing
-- ============================================================

--- `text` from cell x to the end of the row.
local function put(S, x, y, text, fg, bg)
  local w = S.W - x + 1
  text = tc.slice(text, 1, w)
  S.D.set(x, y, text .. (" "):rep(w - tc.cells(text)), fg, bg)
end

function M.draw(S, tab)
  local D, T, W, H = S.D, S.T, S.W, S.H
  if not tab.rows then M.open(S) end
  local act = actions()
  put(S, 1, 2, " " .. tr("act.search", "Search:") .. " " .. tab.query .. "_", T.title or T.fg, T.bg)

  local y0, room = place(S, tab)
  local rows, sel = tab.rows, tab.sel
  -- The subject of the first row stays in sight.
  if sel <= tab.top + 1 then tab.top = math.max(0, sel - 2) end
  if sel > tab.top + room then tab.top = sel - room end
  tab.top = math.max(0, math.min(tab.top, #rows - room))
  local cmdAt = W >= 76 and 43 or nil
  for r = 1, room do
    local y, row, i = y0 + r - 1, rows[tab.top + r], tab.top + r
    if not row then
      put(S, 1, y, r == 1 and "  " .. tr("act.noneof", "Nothing here is called that.") or "", T.dim, T.bg)
    elseif isHead(row) then
      local _, _, name = act.read(row)
      put(S, 1, y, " " .. name, T.title or T.fg, T.bg)
    else
      local _, _, label, run_ = act.read(row)
      local on = i == sel
      local fg, bg = on and (T.sel_fg or T.bg) or T.fg, on and (T.sel_bg or T.highlight) or T.bg
      if cmdAt then
        D.set(1, y, tc.slice("   " .. label .. S.padW, 1, cmdAt - 2) .. " ", fg, bg)
        put(S, cmdAt, y, act.shape(run_), on and fg or T.dim or fg, bg)
      else put(S, 1, y, "   " .. label, fg, bg) end
    end
  end

  -- Under the list: the answer, or a line about what is lit.
  local y = y0 + room
  local lit = rows[sel]
  if tab.answer then
    put(S, 1, y, tab.answer.cmd .. " " .. ("─"):rep(W), T.title or T.fg, T.bg)
    for k = 1, H - 1 - y do
      local l = tab.answer.lines[k]
      put(S, 1, y + k, l and tostring(l[1]) or "", l and l[2] or T.fg, T.bg)
    end
  else
    local _, _, _, run_, note = act.read(lit or "x||||")
    -- What to type is beside each where there is room for that column.
    local text = not lit and "" or cmdAt and note or tr("menu.type", "Or type: %s", act.shape(run_))
    put(S, 1, y, " " .. text, T.dim or T.fg, T.bg)
  end
  ui.statusRow(S, { tab.query ~= "" and tr("act.found", "%d found", tab.count) or tr("act.count", "%d actions", tab.count) },
    { "Enter " .. tr("act.do", "Do It"), tr("act.type", "Type to Search"), "F9 Menus", keys.quitHint(S.who) .. " Close" })
end

-- ============================================================
-- Keys, mouse, menus
-- ============================================================

--- Go to the row `at`, or the nearest beyond it in the direction `dir`.
local function goTo(tab, at, dir)
  local n = #tab.rows
  at = math.max(1, math.min(n, at))
  tab.sel = real(tab.rows, at, dir) or real(tab.rows, at, -dir) or tab.sel
  return 3
end

--- The subject whose row is `i`, at the top of the list.
local function toSubject(tab, i)
  tab.top = i - 1
  return goTo(tab, i + 1, 1)
end

--- The next subject, or the start of this one, or of the one before.
local function subject(tab, dir)
  local rows, at = tab.rows, tab.sel
  if dir > 0 then
    for i = at, #rows do if isHead(rows[i]) then return toSubject(tab, i) end end
    return goTo(tab, #rows, -1)
  end
  for i = at - 2, 1, -1 do if isHead(rows[i]) then return toSubject(tab, i) end end
  return goTo(tab, 1, 1)
end

--- One more or one less character of what is searched for.
local function typed(tab, words) search(tab, words); return 3 end

function M.handleKey(S, tab, ch, co, deps)
  if not tab.rows then M.open(S) end
  if keys.isQuit(ch, co, true, S.who, S.mods) then
    tabsMod.close(S)
    return 3
  end
  local _, room = place(S, tab)
  if co == 28 then return doIt(S, tab, deps and deps.exec)
  elseif co == 200 then return goTo(tab, tab.sel - 1, -1)
  elseif co == 208 then return goTo(tab, tab.sel + 1, 1)
  elseif co == 201 then return goTo(tab, tab.sel - room, -1)
  elseif co == 209 then return goTo(tab, tab.sel + room, 1)
  elseif co == 199 then return goTo(tab, 1, 1)
  elseif co == 207 then return goTo(tab, #tab.rows, -1)
  elseif co == 203 then return subject(tab, -1)
  elseif co == 205 then return subject(tab, 1)
  elseif co == 14 then
    if tab.query == "" then return 0 end
    return typed(tab, tab.query:sub(1, tc.prevCol(tab.query, #tab.query + 1) - 1))
  elseif tc.typed(ch) and tc.cells(tab.query) < 40 then
    return typed(tab, tab.query .. tc.typed(ch))
  end
  return 0
end

function M.paste(S, tab, text)
  if not tab.rows then M.open(S) end
  return typed(tab, tc.slice(tab.query .. text, 1, 40))
end

--- A click lights a row, and a click on the lit one does it.
function M.handleClick(S, tab, ev, deps)
  local y0, room = place(S, tab)
  local i = ev.y - y0 + 1
  if i < 1 or i > room then return 0 end
  i = tab.top + i
  if not tab.rows[i] or isHead(tab.rows[i]) then return 0 end
  if i == tab.sel then return doIt(S, tab, deps and deps.exec) end
  tab.sel = i
  return 3
end

function M.handleScroll(S, tab, ev)
  local dir = (ev.dir or 0) > 0 and -1 or 1
  return goTo(tab, tab.sel + dir * 3, dir)
end

M.bar = { "Actions", "Subject" }

function M.menus(S, tab)
  local act = actions()
  local row = tab.rows and tab.rows[tab.sel]
  local id, _, label = act.read(row or "x||||")
  local none = not row and tr("act.noneof", "Nothing here is called that.") or nil
  local quote = require("shell.panels.helpers").quoteWord
  local tile = "desktop add " .. quote(label or "") .. " " .. quote("actions open " .. (id or ""))
  local subjects = {}
  for _, r in ipairs(act.filter(tab.all or {}, "")) do
    if isHead(r) then
      local _, _, name = act.read(r)
      subjects[#subjects + 1] = { label = name, run = function()
        search(tab, "")
        for i, have in ipairs(tab.rows) do if have == r then return toSubject(tab, i) end end
        return 3
      end }
    end
  end
  return {
    { label = "Actions", items = {
      { label = tr("act.do", "Do It"), key = "Enter", off = none },
      { label = tr("act.tile", "Put on the Desktop"), cmd = row and tile, off = none,
        run = function(_, _, deps) run(S, tab, tile, deps.exec); return 3 end },
      { sep = true },
      { label = tr("act.clear", "Clear the Search"), run = function() return typed(tab, "") end,
        off = tab.query == "" and tr("act.empty", "nothing is searched for") or nil },
      { label = "Close", key = keys.quitHint(S.who), press = "quit" },
    } },
    { label = "Subject", items = subjects },
  }
end

return M
