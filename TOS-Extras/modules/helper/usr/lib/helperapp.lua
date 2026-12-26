-- SPDX-License-Identifier: GPL-3.0-or-later
-- Copyright (C) 2026 Discover! Interactive
-- ╔══════════════════════════════════════════════════════════════╗
-- ║  HELPER - its tab: up to nine lines for this moment            ║
-- ║                                                                ║
-- ║  A digit runs a line. Typing looks for one that is not there,  ║
-- ║  among everything remembered and then among the commands.      ║
-- ║  Everything here is also `helper ...` at the prompt.           ║
-- ╚══════════════════════════════════════════════════════════════╝

local tabsMod = require("shell.panels.tabs")
local ui      = require("shell.panels.ui")
local tc      = require("shell.panels.textcol")     -- it counts as the screen does

local M = {}
local TOP, MOST = 2, 9

-- The letter a key types, or nil. A TOS from before textcol had `typed` takes
-- English ones, as it does at its own prompt.
local function typed(ch)
  if tc.typed then return tc.typed(ch) end
  return ch and ch >= 32 and ch < 127 and string.char(ch) or nil
end

local function keysMod()
  local ok, keys = pcall(require, "shell.keys")
  return ok and keys or nil
end
local function isQuit(ch, co)
  if typed(ch) then return false end
  local keys = keysMod()
  if keys and keys.is then return keys.is("quit", ch, co) end
  return ch == 17 or co == 1
end
local function quitName()
  local keys = keysMod()
  local l = keys and keys.label and (keys.label("quit") or ""):gsub(" / .*", "") or ""
  return l ~= "" and l or "^Q"
end

local function fit(s, w)
  s = tostring(s)
  return tc.cells(s) > w and tc.slice(s, 1, math.max(1, w - 1)) .. "~" or s
end

local function lower(s) return tc.lower and tc.lower(s) or s:lower() end

-- ── What is on it ──────────────────────────────────────────────────

local function drop()
  for _, n in ipairs({ "helper.book", "helper.model" }) do package.loaded[n] = nil end
end

--- The list for this moment.
function M.refresh(S, tab)
  local book = require("helper.book")
  local rows, _, now, n, all = book.offer(S, MOST)
  tab.offer, tab.all, tab.now, tab.known = rows, all, now, n
  tab.query, tab.sel, tab.ask = "", 1, nil
  tab.rows = rows
  drop()
end

--- What fits the words typed: remembered lines first, then commands, by
--- name and by what their help says.
function M.look(S, tab)
  if tab.query == "" then tab.rows, tab.sel = tab.offer, 1; return end
  local book = require("helper.book")
  local want, rows, have = lower(tab.query), {}, {}
  for _, s in ipairs(tab.all or {}) do
    if #rows < MOST and lower(s.line):find(want, 1, true) then
      local show = book.here(S, s.line)
      rows[#rows + 1] = { line = s.line, show = show, why = "you ran it before", stat = s }
      have[show] = true
    end
  end
  drop()
  local ok, cmds = pcall(require, "shell.panels.commands")
  local groups = ok and cmds.helpList and cmds.helpList(require("shell.panels.helpers").liveTier(S)) or {}
  for _, by in ipairs({ "name", "help" }) do
    for _, g in ipairs({ "core", "admin", "extras" }) do
      for _, c in ipairs(groups[g] or {}) do
        local name = c.name:match("^%S+")
        if #rows < MOST and not have[name] and tostring(c[by] or ""):lower():find(want, 1, true) then
          rows[#rows + 1] = { line = name, show = name, why = c.help or "" }
          have[name] = true
        end
      end
    end
  end
  tab.rows, tab.sel = rows, 1
end

--! The list first and then the tab. It was the other way round, and on 1280 KB,
--! where the memory ran out making the list, drawing a tab without one ended
--! the session. (test_helper_session.lua)
function M.open(S)
  local idx = tabsMod.find(S, "helper")
  local tab = idx and S.tabs[idx] or {}
  tab.off = not S.habit or nil
  if S.habit then M.refresh(S, tab) else tab.rows = {} end
  if idx then S.activeTab = idx
  else tab = tabsMod.create(S, "helper", "Helper", tab) end
  return tab
end

function M.onClose() drop() end

-- ── Menus and drawing ──────────────────────────────────────────────

M.bar = { "Helper" }

function M.menus(_, tab)
  local close = { label = "Close", key = quitName(), press = "quit" }
  if tab.off then
    return { { label = "Helper", items = {
      { label = "Switch It On", key = "Y", cmd = "helper on" }, { sep = true }, close } } }
  end
  local n = tab.sel
  local none = not tab.rows[n] and "there is no line" or nil
  local cmd = function(verb)
    return not none and tab.query == "" and "helper " .. verb .. n or nil
  end
  return { { label = "Helper", items = {
    { label = "Run", key = "Enter", cmd = cmd(""), off = none },
    { label = "To the Prompt", key = "Tab", off = none },
    { label = "Put on the Desktop", key = "F7", cmd = cmd("add "), off = none },
    { label = "Leave Out", key = "Del", cmd = cmd("no "),
      off = none or not tab.rows[n].stat and "it is a command, not a line you ran" or nil },
    { sep = true },
    { label = "Bring Lines Back", action = "run:helper again" },
    { label = "Switch HELPER Off", action = "run:helper off" },
    close,
  } } }
end

function M.draw(S, tab)
  local D, T, W, H = S.D, S.T, S.W, S.H
  local bottom = H
  D.fill(1, TOP, W, bottom - TOP + 1, " ", T.fg, T.bg)
  if tab.off then
    local y = TOP + 1
    for _, l in ipairs({
      "HELPER offers what you usually do.", "",
      "It remembers the lines you run, when, where and",
      "after what, and lists those that fit the moment.",
      "They are kept in ~/.helper.log, which root can",
      "read too. A line that could hold a password is",
      "left out.", "", "Switch it on?  Y / N" }) do
      D.set(3, y, fit(l, W - 4), T.fg, T.bg); y = y + 1
    end
    ui.statusRow(S, { "off" }, { "Y On", "N No", "F9 Menus", quitName() .. " Close" }, tab.said)
    return
  end

  local when = tab.now and ("%02d:%02d"):format(
    math.floor((tab.now.t + tab.now.tz * 60) % 1440 / 60), (tab.now.t + tab.now.tz * 60) % 60) or ""
  D.set(2, TOP, fit("For now: " .. when .. ", " .. S.cwd, W - 2), T.title, T.bg)

  local wide = 0
  for _, r in ipairs(tab.rows) do wide = math.max(wide, tc.cells(r.show)) end
  local both = W >= 70
  local first = both and math.min(wide, W - 38) or W - 7
  for i, r in ipairs(tab.rows) do
    local y = TOP + 1 + i
    if y < bottom - 1 then
      local on = i == tab.sel
      local fg, bg = on and (T.sel_fg or T.bg) or T.fg, on and (T.sel_bg or T.highlight) or T.bg
      if on then D.fill(1, y, W, 1, " ", fg, bg) end
      D.set(2, y, (tab.query == "" and tostring(i) or " ") .. "  " .. fit(r.show, first), fg, bg)
      if both then D.set(first + 8, y, fit(r.why, W - first - 9), on and fg or T.dim, bg) end
    end
  end
  if #tab.rows == 0 then
    D.set(2, TOP + 2, fit(tab.query ~= "" and "Nothing like that."
      or tab.known == 0 and "Nothing yet: it has not seen you run anything."
      or "Nothing fits.", W - 2), T.dim, T.bg)
  end

  local row = tab.rows[tab.sel]
  local line = "Not there? Type what it is: "
  local seen = tc.cells(tab.query)
  line = line .. tc.slice(tab.query, math.max(1, seen - (W - 3 - #line) + 1), seen) .. "_"
  if tab.ask then line = "Leave it out:  N not now   A never again   Esc back"
  elseif not both and tab.query == "" and row then line = "(" .. row.why .. ")  Type to search: _" end
  D.set(2, bottom - 1, fit(line, W - 2), tab.ask and T.warning or T.fg, T.bg)
  ui.statusRow(S, { #tab.rows .. (#tab.rows == 1 and " line" or " lines") }, {
    "1-9 Run", "Tab To the Prompt", "Del Leave Out", "F9 Menus", "F7 To the Desktop",
    quitName() .. " Close" }, tab.said)
end

-- ── Keys ───────────────────────────────────────────────────────────

local function toShell(S)
  local idx = tabsMod.find(S, "helper")
  if idx then S.activeTab = idx; tabsMod.close(S) end
  for i, t in ipairs(S.tabs) do if t.type == "shell" then S.activeTab = i end end
end

local function choose(S, tab, k, deps, edit)
  local row = tab.rows[k]
  if not row then return 0 end
  local mine = S._helper
  local line = row.show
  if row.stat then
    -- Found by typing: it should have been on the list, above all of it.
    local rows, at = tab.rows, k
    if tab.query ~= "" then
      rows = { table.unpack(tab.offer) }
      rows[#rows + 1], at = row, #rows + 1
    end
    line = require("helper.book").picked(S, rows, at)
  end
  toShell(S)
  if edit then
    S.cmdline = line; S.cmdCursor = #line + 1
    if mine then mine.picked = nil end         -- it may become another line
  elseif deps and deps.exec then
    if line == "why" and mine and mine.failed then S.lastFailure = mine.failed.what end
    deps.exec(line)
  end
  return 3
end

function M.handleKey(S, tab, ch, co, deps)
  tab.said = nil
  if tab.off then
    if ch == 121 or ch == 89 then                               -- Y
      local ok, why = require("helper.book").switch(S, true)
      if ok then tab.off = nil; M.refresh(S, tab); tab.said = "On. Run things as you always do."
      else tab.said = "Not saved: " .. tostring(why); drop() end
      return 3
    elseif ch == 110 or ch == 78 or isQuit(ch, co) then toShell(S); return 3 end
    return 0
  end
  if tab.ask then
    local row = tab.rows[tab.sel]
    tab.ask = nil
    if row and (ch == 110 or ch == 78 or ch == 97 or ch == 65) then
      local book = require("helper.book")
      local never = ch == 97 or ch == 65
      if never then book.never(S, row.line, true) else book.notNow(S, tab.rows, tab.sel) end
      M.refresh(S, tab)
      tab.said = never and "Never again. `helper again` undoes it." or "Not now, then."
    end
    return 3
  end
  if isQuit(ch, co) then toShell(S); return 3
  elseif co == 200 then tab.sel = math.max(1, tab.sel - 1); return 3             -- Up
  elseif co == 208 then tab.sel = math.max(1, math.min(#tab.rows, tab.sel + 1)); return 3
  elseif co == 28 then return choose(S, tab, tab.sel, deps)                      -- Enter
  elseif co == 15 then return choose(S, tab, tab.sel, deps, true)                -- Tab
  elseif co == 211 then                                                         -- Del
    if tab.rows[tab.sel] and tab.rows[tab.sel].stat then tab.ask = true; return 3 end
    return 0
  elseif co == 65 then                                                          -- F7
    local row = tab.rows[tab.sel]
    if not row then return 0 end
    local name, why = require("helper.book").shortcut(S, row.line)
    drop()
    tab.said = name and name .. " is on the Desktop." or "Not done: " .. tostring(why)
    return 3
  elseif co == 14 then                                                          -- Backspace
    if tab.query == "" then return 0 end
    tab.query = tab.query:sub(1, tc.prevCol(tab.query, #tab.query + 1) - 1); M.look(S, tab); return 3
  elseif ch and ch >= 49 and ch <= 57 and tab.query == "" then return choose(S, tab, ch - 48, deps)
  elseif typed(ch) and tc.cells(tab.query) < 40 then
    tab.query = tab.query .. typed(ch); M.look(S, tab); return 3
  end
  return 0
end

function M.handleClick(S, tab, ev, deps)
  local k = ev.y - TOP - 1
  if tab.off or tab.ask or not tab.rows[k] then return 0 end
  if k == tab.sel then return choose(S, tab, k, deps) end
  tab.sel = k
  return 3
end

return M
