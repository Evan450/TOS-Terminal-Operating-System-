-- SPDX-License-Identifier: GPL-3.0-or-later
-- Copyright (C) 2026 Discover! Interactive
-- ╔══════════════════════════════════════════════════════╗
-- ║  TOS Shell - Desktop (home screen tab)               ║
-- ║                                                      ║
-- ║  A tile grid of the things this machine can DO —     ║
-- ║  built-in apps (Files, Chat, Mail, Monitor, ...) and ║
-- ║  every command an installed package provides — so a  ║
-- ║  fresh operator lands on a menu of capabilities, not ║
-- ║  a bare prompt. Runs as a panels TAB (type           ║
-- ║  "desktop"), so activating a tile dispatches through ║
-- ║  the SAME command executor the prompt uses: tier     ║
-- ║  gates, output routing and screen-taking commands    ║
-- ║  all behave identically to typing the command.       ║
-- ║                                                      ║
-- ║  Tier degradation: T2+ draws bordered tiles; a T1    ║
-- ║  (50x16 mono) or very narrow screen gets a numbered  ║
-- ║  list — same model, launcher-style presentation.     ║
-- ║                                                      ║
-- ║  Keyboard-first: arrows/Enter, 1-9 quick-launch,     ║
-- ║  Ctrl+Q jumps to the Shell tab. Mouse (optional      ║
-- ║  driver): click a tile to open it, drag it to move   ║
-- ║  it, right-click for its menu.                       ║
-- ║                                                      ║
-- ║  Home draws the same tiles with the functions here.  ║
-- ║  Where each one stands is deskmodel.lua's to say,    ║
-- ║  and changing it is deskedit.lua's: neither is       ║
-- ║  loaded for somebody who never arranged anything.    ║
-- ╚══════════════════════════════════════════════════════╝

local tiles = require("shell.panels.desktiles")
local ui = require("shell.panels.ui")
local tabsMod = require("shell.panels.tabs")

local M = { buildApps = tiles.buildApps }

--- Resolve what activating `apps[idx]` should do. Pure.
--- Returns { type = "tab"|"settings"|"logout"|"cmd"|"none", cmd = ... }.
function M.resolveApp(apps, idx)
  local app = apps and apps[idx]
  if not app then return { type = "none" } end
  if app.kind == "tab"      then return { type = "tab" } end
  if app.kind == "settings" then return { type = "settings" } end
  if app.kind == "logout"   then return { type = "logout" } end
  if app.cmd then return { type = "cmd", cmd = app.cmd, asks = app.shortcut } end
  return { type = "none" }
end

-- ============================================================
-- Live model refresh
-- ============================================================

-- Lazy width-aware fit: real unicode math on-box, byte fallback off-box.
-- Cached after first resolution, same idiom as shell.panels.ui's _ustr —
-- this runs once per tile on every Desktop redraw, so re-resolving the
-- module on each call charged a pcall(require, ...) per tile, per frame.
local _ustrDesktop = nil
local function ustrLibDesktop()
  if _ustrDesktop == nil then
    local ok, u = pcall(require, "kernel.ustr")
    _ustrDesktop = (ok and u) or false
  end
  return _ustrDesktop or nil
end
local function ufit(s, cols)
  local u = ustrLibDesktop()
  if u and u.fit then return u.fit(s, cols) end
  return tostring(s or ""):sub(1, cols)
end

local function tr(key, default, ...)
  local ok, i18n = pcall(require, "kernel.i18n")
  if ok and i18n and i18n.t then return i18n.t(key, default, ...) end
  return select("#", ...) > 0 and string.format(default, ...) or default
end

--- The columns and rows of tiles on the surface `tab` is on, nil for a list.
function M.shape(S, tab)
  local f = M.field(S, tab)
  return not f.list and { f.g.cols, f.g.rows } or nil
end

--- Put the tiles in their places, when that has not been done for a screen of
--- this shape yet. The tile that was selected stays it.
function M.place(S, tab)
  local g = M.shape(S, tab)
  local shape = g and g[1] * 100 + g[2] or 0
  if not tab.base or tab.placedOn == shape then return end
  tab.placedOn = shape
  tab.carry = nil                        -- its places were another screen's
  local was = tab.apps and tab.apps[tab.sel or 1]
  local okM, model = false, nil
  if tab.cfg then okM, model = pcall(require, "shell.panels.deskmodel") end
  if okM then tab.apps, tab.hidden = model.arrange(tab.cfg, tab.base, g)
  else
    tab.apps, tab.hidden = tab.base, nil
    for i, a in ipairs(tab.apps) do a.at = i end
  end
  package.loaded["shell.panels.deskmodel"] = nil
  tab.sel = math.max(1, math.min(tab.sel or 1, #tab.apps))
  if was then M.select(tab, was.id) end
end

function M.select(tab, id)
  for i, a in ipairs(tab.apps) do if a.id == id then tab.sel = i; return true end end
end

--- opts.home = true builds the merged Home tile set (no Files tile).
function M.refresh(S, tab, opts)
  local why
  tab.base, tab.dropped, tab.cfg, why = tiles.gather(S, opts and opts.home)
  tab.placedOn = nil
  M.place(S, tab)
  if why and S._deskWhy ~= why then
    S._deskWhy = why                    -- once: the tiles are there either way
    S.lastOut = { "Your Desktop is as shipped. " .. why .. ".  desktop reset starts over",
      (S.T or {}).warning }
  end
end

--- Find-or-create the Desktop tab. opts.background = true creates it
--- without focusing it (used at startup when the landing is "shell").
---
--- On the MERGED surface there is no Desktop tab to find: `desktop` and
--- System → Desktop mean "show me the tiles", which is a view flip. The
--- old entry points keep working rather than being removed — an operator
--- who types `desktop` should land on tiles, not read an error about a
--- surface that was reorganised out from under them.
function M.open(S, opts)
  opts = opts or {}
  local okH, home = pcall(require, "shell.panels.home")
  if okH and home and home.enabled(S) then
    local tab = home.tab(S)
    if tab then
      if not opts.background then
        for i, t in ipairs(S.tabs) do
          if t == tab then S.activeTab = i; break end
        end
        home.setView(S, "tiles", tab)
      end
      home.refresh(S, tab)
      return tab
    end
  end
  local idx = tabsMod.find(S, "desktop")
  local tab
  if idx then
    tab = S.tabs[idx]
    if not opts.background then S.activeTab = idx end
  else
    local prevActive = S.activeTab
    tab = tabsMod.create(S, "desktop", "Desktop", { sel = 1 })
    if opts.background then S.activeTab = prevActive end
  end
  M.refresh(S, tab)   -- re-scan on every open so new packages show up
  return tab
end

-- ============================================================
-- Layout helpers
-- ============================================================

local function shellTabIndex(S)
  for i, t in ipairs(S.tabs) do
    if t.type == "shell" then return i end
  end
  return 1
end

-- List mode is the T1 / narrow-screen degradation.
local function listMode(S)
  return (S.tier or 1) < 2 or S.W < 46 or S.H < 14
end

local function gridFor(S)
  -- Rows: 1 tab bar, 2 header, 3 blank, grid, H-1 hint, H footer.
  local region = { x = 2, y = 4, w = S.W - 2, h = math.max(3, S.H - 5 - 2) }
  local tileW = (S.W >= 120) and 18 or 14
  local tileH = (S.H >= 40) and 5 or 4
  return ui.tileGrid(region, { tileW = tileW, tileH = tileH })
end

--- Where the tiles of `tab` go: { list=, top=, per=, cols=, g= }. Home has
--- its own rows for them.
function M.field(S, tab)
  if tab.type ~= "desktop" then return require("shell.panels.home").field(S) end
  if listMode(S) then return { list = true, top = 4, per = math.max(1, S.H - 6), cols = 1 } end
  local g = gridFor(S)
  return { g = g, per = g.perPage, cols = g.cols }
end

--- Which page is up: its number, how many there are, the place before its
--- first one, and how many tiles are on it.
function M.page(tab, per)
  local apps, sel = tab.apps or {}, tab.sel or 1
  local here = tab.carry and tab.carry.to or apps[sel] and apps[sel].at or sel
  local last = math.max(here, #apps > 0 and apps[#apps].at or #apps, 1)
  local page = math.floor((math.max(1, here) - 1) / per) + 1
  local start, shown = (page - 1) * per, 0
  for i, a in ipairs(apps) do
    local at = a.at or i
    if at > start and at <= start + per then shown = shown + 1 end
  end
  return page, math.ceil(last / per), start, shown
end

--- The tile at `place`, or nil: a place can be empty.
function M.atPlace(tab, place)
  for i, a in ipairs(tab.apps or {}) do if (a.at or i) == place then return i end end
end

--- Where a movement key takes the selection, or nil for another key. Left and
--- right go to the next tile there is. Up and down go to the nearest one in
--- the next row that has any, and the page keys to the nearest on the next
--- page: an empty place cannot be selected.
function M.step(tab, co, cols, per)
  local apps, sel = tab.apps or {}, tab.sel or 1
  local n = #apps
  local function at(i) return apps[i].at or i end
  if co == 199 then return 1
  elseif co == 207 then return math.max(1, n)
  elseif co == 203 then return math.max(1, sel - 1)
  elseif co == 205 then return math.max(1, math.min(n, sel + 1)) end
  local dir = (co == 200 or co == 201) and -1 or (co == 208 or co == 209) and 1
  if not dir then return nil end
  if not apps[sel] then return sel end
  local size = (co == 201 or co == 209) and per or cols
  local here = at(sel)
  local band, want = math.floor((here - 1) / size), here + dir * size
  local best, bestBand, bestOff
  local i = sel + dir
  while apps[i] do
    local b = math.floor((at(i) - 1) / size)
    if b ~= band then
      if best and b ~= bestBand then break end
      -- In the row it lands on, the column counts and not how far down it is.
      local off = size == cols and math.abs((at(i) - 1) % cols - (here - 1) % cols) or math.abs(at(i) - want)
      if not best or off < bestOff then best, bestBand, bestOff = i, b, off end
    end
    i = i + dir
  end
  return best or co == 201 and 1 or co == 209 and n or sel
end

-- ============================================================
-- Drawing
-- ============================================================

function M.drawHeader(S, tab)
  local D, T, W = S.D, S.T, S.W
  local host = (S.SC and S.SC.get and S.SC.get("hostname")) or "tos"
  local clock = "--:--"
  local okT, t = pcall(os.date, "*t")
  if okT and t then clock = string.format("%02d:%02d", t.hour, t.min) end
  -- Grammar rule 2: the header is a rail. drawRail's column math is
  -- ustr-based, so the multi-byte ⌂ can't skew the clock position.
  ui.drawRail(D, T, 2, W, {
    { label = "⌂ " .. (S.who or "?") .. "@" .. host },
    { text = clock, at = W - 8 },
  }, { labelFg = T.title or T.fg })
end

--- One tile, or one row of the list, in slot `slot` of the page. `carried`:
--- it is being moved (deskedit.lua).
function M.drawOne(S, f, slot, app, selected, carried)
  local D, T, W = S.D, S.T, S.W
  if not f.list then
    return ui.drawTile(D, T, ui.tileRect(f.g, slot),
      { glyph = app.glyph, label = app.label, selected = selected, dim = app.pkg, carried = carried })
  end
  local y = f.top + slot - 1
  local fg = selected and (T.sel_fg or T.bg) or T.fg
  local bg = selected and (T.sel_bg or T.highlight) or T.bg
  D.fill(1, y, W, 1, " ", fg, bg)
  D.set(2, y, carried and "↑↓ " or slot <= 9 and "[" .. slot .. "] " or "    ",
    selected and fg or (T.dim or T.fg), bg)
  D.set(6, y, app.glyph or "•", selected and fg or (T.title or T.fg), bg)
  D.set(8, y, ufit(tostring(app.label), W - 9), fg, bg)
end

--- The page of tiles that is up, on a field that has been cleared.
function M.drawField(S, tab, f)
  if tab.carry then return require("shell.panels.deskedit").drawField(S, tab, f) end
  local apps = tab.apps or {}
  if #apps == 0 then
    S.D.set(3, (f.top or f.g.oy) + 1, ufit(tr("desktop.none",
      "Every tile is hidden. F3 has them, and 'desktop show all'."), S.W - 3), S.T.dim or S.T.fg, S.T.bg)
  end
  local _, _, start = M.page(tab, f.per)
  for i, app in ipairs(apps) do
    local slot = (app.at or i) - start
    if slot >= 1 and slot <= f.per then M.drawOne(S, f, slot, app, i == tab.sel) end
  end
end

-- The keys that arrange the tiles, on both surfaces: what each does (a verb
-- of deskedit.lua) and what the legend calls it.
local KEYS = { [61] = "menu", [221] = "menu", [64] = "move", [65] = "new", [66] = "hide" }
function M.verbFor(co) return KEYS[co] end
M.menuOn = "tiles"                        -- the menus of this tab: Home's over the tiles
function M.keyNames()
  return { { tr("desk.key.tile", "F3 Tile"), "menu" }, { tr("desk.key.move", "F6 Move"), "move" },
           { tr("desk.key.new", "F7 New"), "new" }, { tr("desk.key.hide", "F8 Hide"), "hide" } }
end

local function drawFooter(S, tab)
  local D, T, W, H = S.D, S.T, S.W, S.H
  local apps = tab.apps or {}
  local page, pages = M.page(tab, M.field(S, tab).per)
  if tab.carry then
    ui.drawRail(D, T, H - 1, W, {})
    ui.statusRow(S, {}, {}, require("shell.panels.deskedit").legend(S, tab):sub(2))
    return
  end

  -- Hint row: the selected app's one-liner (the tile-grid equivalent of
  -- the shell's idle F-key legend). Width-fitted, not byte-sliced —
  -- translated hints are multi-byte UTF-8.
  local app = apps[tab.sel]
  local hint = app and ((app.label or "") .. " — " .. (app.hint or "")) or ""
  if tab.dropped and tab.dropped > 0 then
    hint = hint .. tr("desktop.more", "   (+%d more via the prompt)", tab.dropped)
  end
  if tab.flash then hint = tab.flash end    -- what the last key had to say
  local parts = (hint ~= "") and { { label = ufit(hint, W - 8) } } or {}
  ui.drawRail(D, T, H - 1, W, parts)

  local all = { tr("desk.key.open", "Enter Open") }
  for _, k in ipairs(M.keyNames()) do all[#all + 1] = k[1] end
  all[#all + 1] = "F9 " .. tr("desk.key.menus", "Menus")
  all[#all + 1] = "F2 " .. tr("desk.key.tabs", "Tabs")
  all[#all + 1] = "1-9 " .. tr("desk.key.quick", "Quick")
  all[#all + 1] = require("shell.keys").quitHint(S.who) .. " Shell"
  ui.statusRow(S, { pages > 1 and page .. "/" .. pages or #apps .. (#apps == 1 and " tile" or " tiles") }, all)
end

function M.draw(S, tab)
  local D, T, W, H = S.D, S.T, S.W, S.H
  if not tab.apps then M.refresh(S, tab) end
  M.place(S, tab)                 -- the screen may have another size now
  D.fill(1, 2, W, H - 1, " ", T.fg, T.bg)
  M.drawHeader(S, tab)
  M.drawField(S, tab, M.field(S, tab))
  drawFooter(S, tab)
end

-- ============================================================
-- Activation
-- ============================================================

--- Activate app `idx`. deps = { exec = fn(cmdline) }.
--- Returns (drawLevel, result) — result "exit" propagates a logout.
local function activate(S, tab, idx, deps)
  local act = M.resolveApp(tab.apps, idx)
  if act.type == "tab" then
    S.activeTab = shellTabIndex(S)
    return 3
  elseif act.type == "settings" then
    local ok, settingsMod = pcall(require, "shell.panels.settingsapp")
    if ok and settingsMod then settingsMod.open(S)
    else S.lastOut = { "Settings unavailable: " .. tostring(settingsMod), S.T.error } end
    return 3
  elseif act.type == "logout" and not require("shell.panels.dialogs").mayLeave(S) then
    return 3
  elseif act.type == "logout" then
    -- Lazily, like the settings app above: this file is loaded on demand
    -- and a hard require would drag kernel.computer in behind it, which
    -- is the wrong direction on a box already short of memory.
    local okH, helpers = pcall(require, "shell.panels.helpers")
    if okH and helpers and helpers.logout then
      helpers.logout(S)
    else
      -- Same rule inline: never carry an elevation across a logout.
      if S._sudo and S.sudoDrop then pcall(S.sudoDrop) end
      S.E.push("tos_logout", S.displayIdx)
    end
    return 3, "exit"
  elseif act.type == "cmd" then
    -- A shortcut may leave something to ask: "edit {File}".
    local cmd = act.cmd
    if act.asks and cmd:find("{", 1, true) then
      cmd = require("shell.panels.home").fill(S, tab.apps[idx].label, cmd)
      if not cmd then return 3 end
    end
    -- Land on the Shell tab FIRST so the command's output routing
    -- (inline lines, view tabs, screen-taking TUIs) behaves exactly as
    -- if the operator had typed it at the prompt.
    S.activeTab = shellTabIndex(S)
    if deps and deps.exec then deps.exec(cmd) end
    return 3
  end
  return 0
end
M.activate = activate   -- Home's tiles open the same way

-- ============================================================
-- Input handling
-- ============================================================

--- Keyboard. Returns (drawLevel[, result]).
function M.handleKey(S, tab, ch, co, deps)
  if not tab.apps or #tab.apps == 0 then M.refresh(S, tab) end
  M.place(S, tab)
  local f = M.field(S, tab)

  if co == 28 or ch == 32 then                        -- Enter / Space
    return activate(S, tab, tab.sel or 1, deps)
  elseif require("shell.keys").isQuit(ch, co, true, S.who) then  -- quit -> Shell tab
    S.activeTab = shellTabIndex(S)
    return 3
  elseif ch == 114 or ch == 82 then                   -- r / R: rescan apps
    M.refresh(S, tab)
    return 3
  elseif ch and ch >= 49 and ch <= 57 then            -- 1..9: that place on the page
    local _, _, start = M.page(tab, f.per)
    local i = M.atPlace(tab, start + ch - 48)
    if i then
      tab.sel = i
      return activate(S, tab, i, deps)
    end
    return 0
  elseif M.verbFor(co) then                           -- F3, F6-F8: arranging
    return require("shell.panels.home").act(S, M.verbFor(co), deps, tab)
  end
  local to = M.step(tab, co, f.cols, f.per)
  if not to or to == tab.sel then return 0 end
  tab.sel = to
  return 3
end

--- The slot of the page a screen cell is in, or nil.
function M.slotAt(f, x, y)
  if not f.list then return ui.tileHit(f.g, x, y) end
  local slot = y - f.top + 1
  return slot >= 1 and slot <= f.per and slot or nil
end

--- A press on the tiles, here and on Home. Returns (drawLevel[, result]).
---
--! It opened the tile there and then, so there was nothing left to drag. A tile
--! opens when the button is let go on it now (M.release), and dragging it
--! moves it. A screen block touched in the world sends the press and never the
--! release: there a second press on the tile that is lit opens it, and from
--! then on, until a release does come, the first one does.
--! (test_panels_mouse.lua, test_desktop_arrange.lua)
function M.handleClick(S, tab, ev, deps)
  local place = M.placeAt(S, tab, ev)
  if not place then return 0 end
  local hit = M.atPlace(tab, place)
  if ev.button == 1 then                -- right-click: the menu, there
    if hit then tab.sel = hit end
    return require("shell.panels.home").act(S, hit and "menu" or "empty:" .. place,
      { exec = deps and deps.exec, ev = ev }, tab)
  end
  if not hit then return 0 end
  local app, before = tab.apps[hit], S._tap
  tab.sel = hit
  S._tap = app.id
  if before == app.id then S._noDrop = true end
  if S._noDrop then
    S._tap = nil
    return M.openTile(S, tab, hit, deps)
  end
  S._drag = { kind = "tile", id = app.id, place = app.at or hit }
  return 3
end

--- The place under the pointer, whether a tile is on it or not.
function M.placeAt(S, tab, ev)
  local f = M.field(S, tab)
  local slot = M.slotAt(f, ev.x, ev.y)
  local _, _, start = M.page(tab, f.per)
  return slot and start + slot or nil
end

--- The pointer moves with the button down. What carries a tile is loaded when
--- one leaves its place, and not for a hand that shakes.
function M.drag(S, tab, ev)
  if not tab.carry then
    local place = M.placeAt(S, tab, ev)
    if not place or place == S._drag.place then return 0 end
  end
  return require("shell.panels.home").act(S, "drag", { ev = ev }, tab)
end

--- The button is let go: a carried tile is dropped, one that was only pressed
--- opens.
function M.release(S, tab, ev, deps)
  if tab.carry then return require("shell.panels.home").act(S, "drop", { ev = ev }, tab) end
  local place = M.placeAt(S, tab, ev)
  local hit = place and M.atPlace(tab, place)
  if not hit or tab.apps[hit].id ~= S._drag.id then return 0 end
  return M.openTile(S, tab, hit, deps)
end

function M.openTile(S, tab, idx, deps)
  if tab.type == "desktop" then return activate(S, tab, idx, deps) end
  return require("shell.panels.home").activate(S, tab, idx, deps)
end

--- Mouse scroll: move the selection to the next tile. Returns drawLevel.
function M.handleScroll(S, tab, ev)
  local to = M.step(tab, (ev.dir or 0) > 0 and 203 or 205, 1, 1)
  if to == (tab.sel or 1) then return 0 end
  tab.sel = to
  return 3
end

return M
