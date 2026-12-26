-- SPDX-License-Identifier: GPL-3.0-or-later
-- Copyright (C) 2026 Discover! Interactive
-- ╔══════════════════════════════════════════════════════╗
-- ║  TOS Shell - a menu that is up                       ║
-- ║                                                      ║
-- ║  What an entry says, whether it can be used now, the ║
-- ║  keys while one is open, and the menus of the editor ║
-- ║  and of a text in a tab. Loaded by the first F9 or   ║
-- ║  click, and given back where memory is short         ║
-- ║  (draw.topBar). Which menus are on the bar is        ║
-- ║  draw.menus; the general ones are in menudefs.lua.   ║
-- ╚══════════════════════════════════════════════════════╝

local ui      = require("shell.panels.ui")
local helpers = require("shell.panels.helpers")
local keys    = require("shell.keys")

local M = {}

local function tr(key, default, ...)
  local ok, i18n = pcall(require, "kernel.i18n")
  if ok and i18n and i18n.t then return i18n.t(key, default, ...) end
  return select("#", ...) > 0 and string.format(default, ...) or default
end
local function width(s)
  local ok, u = pcall(require, "kernel.ustr")
  return ok and u.width and u.width(s) or #s
end
local function pad(s, w) return s .. (" "):rep(w - width(s)) end

-- ============================================================
-- What a command is, and whether it can be used
-- ============================================================

-- An action of menus.lua that is the command of the same name.
local SAME = {}
for name in ("lua verify ps mem hw df log logout reboot shutdown help man tutorial about flash"):gmatch("%a+") do
  SAME[name] = true
end

--- The command line that choosing `item` runs, or nil.
local function runs(item)
  local action = item.action or ""
  return action:match("^run:(.+)$") or SAME[action] and action or nil
end

local function missing(token)
  if type(token) == "table" then
    for _, t in ipairs(token) do
      if not require("shell.panels.commands").needMet(t) then return missing(t) end
    end
  end
  local kind, what = tostring(token):match("^(%a+):(.+)$")
  if token == "net" then return tr("off.net", "there is no network here") end
  if kind == "module" then return tr("off.addon", "the '%s' add-on is not installed", what) end
  return tr("off.part", "this machine has no %s", (what or tostring(token)):gsub("_", " "))
end

--- Why the person here cannot run the command `line` now, or nil. The same two
--- things the executor and `help` go by: the tier, and what the machine has.
--- A name the table does not know is somebody's own, and is let through.
function M.cannot(S, line)
  local commands = require("shell.panels.commands")
  local name = tostring(line):match("^%s*(%S+)")
  local e = commands.entry(name)
  if not e then return nil end
  local need = e.tier or 0
  if need > helpers.liveTier(S) then
    return need >= 3 and tr("off.root", "only root can") or need == 2 and tr("off.admin", "only an administrator can")
      or tr("off.guest", "a guest cannot")
  end
  local token = commands.NEEDS[name]
  if not commands.needMet(token) then return missing(token) end
end

--- What to type for the same as `item`, with the name of the tile or the file
--- it is about; nil where there is nothing, or this person may not type it.
local function typed(S, item)
  local cmd = item.cmd or runs(item)
  if not cmd or M.cannot(S, cmd) then return nil end
  if item.tile then
    local home = require("shell.panels.home")
    local tab = home.deskTab(S)
    local app = tab and tab.apps and tab.apps[tab.sel or 1]
    if app then
      local name = helpers.quoteWord(app.label)
      cmd = cmd:gsub("NAME", function() return name end, 1)
    end
  elseif item.file then
    local _, f = helpers.selPath(S)
    if f then
      local name = helpers.quoteWord(f.name)
      cmd = cmd:gsub("FILE", function() return name end, 1)
    end
  end
  return cmd
end

--- Get `menus` ready to be looked at: every entry of the general ones with
--- why it cannot be used (`off`), if so, and every entry with what to type.
function M.dress(S, menus)
  local _, lit = helpers.selPath(S)
  for _, menu in ipairs(menus) do
    for i, was in ipairs(menu.items) do
      local item = {}                       -- the general ones are the session's
      for k, v in pairs(was) do item[k] = v end
      local line = runs(item)
      item.off = item.off or line and M.cannot(S, line) or nil
      if item.file and not item.off then
        local name = item.action
        item.off = not lit and tr("off.file", "no file is selected")
          or lit.dir and (name == "viewfile" or name == "editfile")
             and tr("off.folder", "it is a folder: Enter opens it") or nil
      end
      if not item.sep then item.typed = typed(S, item) end
      menu.items[i] = item
    end
  end
end

-- ============================================================
-- On the screen
-- ============================================================

local MAX_CMD = 26                -- wider than this it is on the last row only

--- Draw `items` as a box at x, y: the label, what to type where there is room
--- for a column of it, and the key.
--! The box's place is kept for the mouse (S._drop). It worked the size out
--! again from the labels, and with this column they no longer say it.
local function drop(S, x, y, items, sel)
  local T, labelW, keyW = S.T, 0, 0
  local labels = {}
  for i, it in ipairs(items) do
    if not it.sep then
      -- One colour has no grey, so there a bracket says it cannot be used.
      labels[i] = (it.off and (S.tier or 1) < 2) and "(" .. it.label .. ")" or it.label
      labelW, keyW = math.max(labelW, width(labels[i])), math.max(keyW, width(it.key or ""))
    end
  end
  local cmdW = 0
  local room = S.W >= 80 and math.min(MAX_CMD, S.W - labelW - keyW - 10) or 0
  for _, it in ipairs(items) do
    local w = it.typed and width(it.typed) or 0
    if w <= room then cmdW = math.max(cmdW, w) end
  end
  local out = {}
  for i, it in ipairs(items) do
    local cmd = it.typed and width(it.typed) <= room and it.typed or ""
    out[i] = it.sep and it or { key = it.key, disabled = it.off and true,
      label = pad(labels[i], labelW) .. (cmdW > 0 and "  " .. pad(cmd, cmdW) or "") }
  end
  S.D.dropdown(x, y, out, sel)
  local bx, by, bw, bh = require("shell.panels.mouse").dropdownGeom(S, x, y, out)
  S._drop = { of = items, x = bx, y = by, w = bw, h = bh }
  if cmdW > 0 and (S.tier or 1) >= 2 then             -- structure dimmer than what it says
    for i, it in ipairs(items) do
      if i ~= sel and it.typed and width(it.typed) <= room then
        S.D.set(bx + 2 + labelW + 2, by + i, it.typed, T.dim, T.panel_bg or T.bg)
      end
    end
  end
end

--- The last row while a menu is up: why the entry cannot be used, or what to
--- type for the same, or which keys the menu takes.
local function row(S, item)
  local T, text = S.T, nil
  if item and item.off then text = tr("menu.off", "Not now: %s", item.off)
  else
    local cmd = item and (item.typed or not item.sep and typed(S, item))
    text = cmd and tr("menu.type", "Or type: %s", cmd)
      or tr("menu.keys", "Arrows/Letter Choose · Enter Do it · %s Leave", keys.quitHint(S.who))
  end
  local ok, u = pcall(require, "kernel.ustr")
  text = " " .. text
  text = ok and u.fit(text, S.W) or text:sub(1, S.W)
  S.D.set(1, S.H, pad(text, S.W), T.statusbar_fg or T.bar_fg or T.fg, T.statusbar_bg or T.bar_bg or T.bg)
end

--- The menu that is open, if one is, and the last row.
function M.draw(S)
  local def = require("shell.panels.draw").menus(S)[S.menuOpen or 0]
  row(S, def and def.items[S.menuSel])
  if def then drop(S, def._x or 2, S.MENU_ROW + 1, def.items, S.menuSel) end
end

--- The menu of what is lit (context.lua, deskedit.lua).
function M.drawContext(S)
  if not S.ctxOpen then return end
  row(S, S.ctxItems[S.ctxSel])
  drop(S, S.ctxX, S.ctxY, S.ctxItems, S.ctxSel)
end

-- ============================================================
-- Keys
-- ============================================================

--- The next entry after `from` in the direction `dir`; one that cannot be used
--- is stopped at too, because the last row says why.
local function step(items, from, dir)
  local n = from + dir
  while items[n] and items[n].sep do n = n + dir end
  return items[n] and n or from
end

--- The entry a typed letter means: the next one after `from` that begins with
--- it, and whether it is the only one.
local function byLetter(list, from, ch)
  local tc = require("shell.panels.textcol")
  local want = tc.typed(ch)
  if not want or want == " " then return nil end
  want = tc.lower(want)
  local found, count
  for k = 1, #list do
    local i = (from - 1 + k) % #list + 1
    local label = list[i].label
    if label and tc.lower(label):sub(1, #want) == want then found, count = found or i, (count or 0) + 1 end
  end
  return found, count == 1
end

--- Open menu number `idx`, on the first entry that can be used.
function M.open(S, idx)
  local menus = require("shell.panels.draw").menus(S)
  if not menus[idx] then return end
  S.menuFocused, S.menuOpen, S.menuIdx, S.menuSel = true, idx, idx, 1
  for i, it in ipairs(menus[idx].items) do
    if not it.sep and not it.off then S.menuSel = i; break end
  end
end

--- Do what an entry of the bar says. Returns (drawLevel[, result]).
--- `deps`: exec, drawAll, widgetDefs, viewFile, as events.lua has them.
function M.choose(S, item, deps)
  if not item or item.sep or item.off then return 3 end
  if item.action then return 3, require("shell.panels.menus").execute(S, item.action, deps) end
  S.menuOpen, S.menuFocused = nil, false
  if item.run then
    local tab = S.tabs[S.activeTab]
    -- An error in it stays with the tab, as one in the tab's keys does.
    local level, result = require("shell.panels.apps").kept(item.run)(S, tab, deps)
    return level or 3, result
  end
  -- The tab does it itself: the event loop takes this as the next key.
  S._press = item.press or item.key
  return 3
end

-- A letter alone does not end the session: it goes there, and Enter does it.
local STAYS = { logout = true, reboot = true, shutdown = true, ["run:cli"] = true }

--- One key while a menu is up. Returns (drawLevel[, result]).
function M.key(S, ch, co, deps)
  local menus = require("shell.panels.draw").menus(S)
  if keys.isQuit(ch, co, true, S.who, S.mods) or co == S.KEYS.menu then
    S.menuOpen, S.menuFocused = nil, false
  elseif co == 203 or co == 205 then                       -- left, right
    S.menuIdx = ((S.menuOpen or S.menuIdx) + (co == 203 and -2 or 0)) % #menus + 1
    if S.menuOpen then M.open(S, S.menuIdx) end
  elseif not S.menuOpen then
    if co == 28 or co == 208 then M.open(S, S.menuIdx)     -- Enter, down
    else
      local i = byLetter(menus, S.menuIdx - 1, ch)
      if i then M.open(S, i) end
    end
  else
    local items = menus[S.menuOpen].items
    if co == 200 or co == 208 then S.menuSel = step(items, S.menuSel, co == 200 and -1 or 1)
    elseif co == 28 then return M.choose(S, items[S.menuSel], deps)
    else
      local i, only = byLetter(items, S.menuSel, ch)
      if i then
        S.menuSel = i
        if only and not STAYS[items[i].action or ""] then return M.choose(S, items[i], deps) end
      end
    end
  end
  return 3
end

--- The same for the menu of what is lit; `run(item)` does an entry.
function M.contextKey(S, ch, co, run)
  local items, result = S.ctxItems, nil
  if keys.isQuit(ch, co, true, S.who, S.mods) then S.ctxOpen = false
  elseif co == 200 or co == 208 then S.ctxSel = step(items, S.ctxSel, co == 200 and -1 or 1)
  elseif co == 28 then
    local item = items[S.ctxSel]
    if item and not item.sep then result = run(item) end
  else
    local i, only = byLetter(items, S.ctxSel, ch)
    if i then
      S.ctxSel = i
      if only then result = run(items[i]) end
    end
  end
  return 3, result
end

-- ============================================================
-- The editor, and a text in a tab (apps.lua)
-- ============================================================

--- The shortest of the keys bound to `action`.
local function short(S, action)
  local best
  for name in (keys.label(action, S.who) .. " / "):gmatch("(.-) / ") do
    if name ~= "" and (not best or #name < #best) then best = name end
  end
  return best or "?"
end

function M.text(S, tab)
  local quit = { label = "Close", key = keys.quitHint(S.who), press = "quit" }
  local again = { label = "Next Match", key = "F3",
    off = not tab.searchTerm and tr("off.term", "nothing was searched for yet") or nil }
  local some = tab.selAnchor and "" or " Line"
  local copy = { label = "Copy" .. some, key = short(S, "copy"), press = "copy" }
  if tab.type ~= "edit" then
    local file = { label = "File", items = { quit } }
    if tab.live then table.insert(file.items, 1, { label = "Refresh", key = "R" }) end
    return {
      file,
      { label = "Edit", items = { copy,
        { label = "Select Down", key = "Shift+Down" },
        { label = "Select Up", key = "Shift+Up" } } },
      { label = "Search", items = {
        { label = "Find", key = "^F" }, again, { sep = true },
        { label = "Top", key = "Home" }, { label = "Bottom", key = "End" } } },
    }
  end

  local path = tab.path or ""
  local there = S.F and S.F.exists and S.F.exists(path)
  local first = tab.modified and tr("off.save", "save it first") or nil
  local file = { label = "File", items = {
    { label = "Save", key = "^S",
      off = there and not tab.modified and tr("off.same", "nothing has changed") or nil } } }
  local function add(item) file.items[#file.items + 1] = item end
  if tab.suggest then
    add({ label = "Open in " .. tab.suggest.cmd, key = "^O", off = first,
          cmd = tab.suggest.cmd .. " " .. helpers.quoteWord(path) })
  end
  if path:match("%.lua$") then
    local line = "run " .. helpers.quoteWord(path)
    add({ label = "Run", action = "run:" .. line, off = first or M.cannot(S, line) })
  end
  add({ sep = true })
  add(quit)
  local okC, clip = pcall(require, "kernel.clipboard")
  local held = okC and clip.get and clip.get(S.displayIdx)
  return {
    file,
    { label = "Edit", items = {
      { label = "Undo", key = "^Z",
        off = #(tab.undoStack or {}) == 0 and tr("off.undo", "there is nothing to undo") or nil },
      { sep = true },
      { label = "Cut" .. some, key = short(S, "cut"), press = "cut" },
      copy,
      { label = "Paste", key = short(S, "paste"), press = "paste",
        off = not (held and held[1]) and tr("off.clip", "nothing was copied yet") or nil } } },
    { label = "Search", items = {
      { label = "Find", key = "^F" }, again,
      { label = "Replace All", key = "^H" },
      { label = "Go to Line", key = "^G" } } },
  }
end

return M
