-- SPDX-License-Identifier: GPL-3.0-or-later
-- Copyright (C) 2026 Discover! Interactive
-- ╔══════════════════════════════════════════════════════╗
-- ║  TOS Shell - Panels Drawing                          ║
-- ║  All TUI rendering: tabs, menus, file list, editor   ║
-- ╚══════════════════════════════════════════════════════╝

local helpers = require("shell.panels.helpers")
local widgets = require("shell.panels.widgets")
local ui = require("shell.panels.ui")
local selMod = require("shell.panels.selection")
local tc = require("shell.panels.textcol")

local M = {}

-- Width-aware string helpers. Several rows here carry text that is not
-- ASCII — translated command output, a tile hint, the ▸ in the view
-- legend — and byte math on those slices a UTF-8 character in half and
-- leaves the GPU a broken cell. Declared up here because the rail draws
-- before the output row does.
-- Cached like every other lazy module ref in this tree (kernel.event's
-- getProc, kernel.process's getScreen, shell.panels.ui's _ustr): draw.lua
-- is the per-frame render path, and ufitRow/uwidthRow are called once per
-- row, so an uncached pcall(require, ...) here paid that cost on every
-- row of every redraw instead of once.
local _ustr = nil
local function ustrLib()
  if _ustr == nil then
    local ok, u = pcall(require, "kernel.ustr")
    _ustr = (ok and u) or false
  end
  return _ustr or nil
end
local function ufitRow(s, cols)
  local u = ustrLib()
  if u and u.fit then return u.fit(s, cols) end
  return tostring(s or ""):sub(1, cols)
end
local function uwidthRow(s)
  local u = ustrLib()
  if u and u.width then return u.width(s) end
  return #tostring(s or "")
end

-- shell.panels.home and shell.panels.apps aren't required at module scope
-- the way most of this file's deps are (helpers/widgets/ui/selMod/tc,
-- above) -- home and apps both reach back into drawing, so an eager
-- top-level require here would risk the circular-load events.lua avoids
-- by caching them AFTER its own top-level require succeeds (see its
-- homeMod/appsMod). Lazy is the right call; uncached was not -- this file
-- re-resolved "shell.panels.home" via a fresh pcall(require, ...) at five
-- separate call sites and "shell.panels.apps" at two, every one of them
-- reached on an ordinary redraw.
local _home = nil
local function getHome()
  if _home == nil then
    local ok, m = pcall(require, "shell.panels.home")
    _home = (ok and m) or false
  end
  return _home or nil
end
local _apps = nil
local function getApps()
  if _apps == nil then
    local ok, m = pcall(require, "shell.panels.apps")
    _apps = (ok and m) or false
  end
  return _apps or nil
end

-- A row's text cut AND padded to exactly `cols` cells, counted the way
-- the screen paints them: one character per cell (textcol, required just
-- above). `(s .. padW):sub(1, cols)` counts BYTES, so every "—" or "é"
-- left the row a cell or two short, and whatever was there before showed
-- through at the end -- seen as two stray "──" after a `pkg verify-sig`
-- message -- and a cut could split a character. (test_draw_cells.lua)
local function fitCells(S, s, cols)
  s = tostring(s or "")
  if tc.isAscii(s) then return (s .. S.padW):sub(1, cols) end
  local cut = tc.slice(s, 1, cols)
  return cut .. S.padW:sub(1, math.max(0, cols - tc.cells(cut)))
end


-- ============================================================
-- The menus on row 1
-- ============================================================
-- What the general ones are is in menudefs.lua, what a tab brings is its
-- app's (apps.lua), and what happens while one is up is in menubar.lua. Here
-- is only what every redraw of row 1 needs: which of them are on it.

--- The general menus of this session, with the edits made to them
--- (menudefs.lua, which is given back).
function M.buildMenuDefs(S, systemOnly)
  local menus = require("shell.panels.menudefs").build(S, systemOnly)
  package.loaded["shell.panels.menudefs"] = nil
  return menus
end

--- Which menus the front tab has: the view that is up on Home, for a tab
--- without menus Home's as well (F9 goes there), and for one with menus its
--- own. Returns the place, whether it is the tab's own, and the tab's app.
function M.menuPlace(S)
  local tab = S.tabs and S.tabs[S.activeTab]
  local t = tab and tab.type
  if t and t ~= "shell" then
    local apps = getApps()
    local app = apps and apps.need(t)
    if app and app.menuOn then return app.menuOn, true, app end
    if app and app.menus then return t, true, app end
  end
  local home = getHome()
  return home and home.view(S) or "files", false
end

--- The menus on the bar now: the front tab's own, then S.menuDefs without
--- what does not belong here. `opening`: one is about to open, so the tab says
--- what is in its own, and what cannot be used now is marked (menubar.lua).
--! Asked on every redraw of row 1, and that is every key in the editor: what
--! it found is kept until the place, the bar or the width changes.
--! File and View stood over the tiles, and Delete there acted on a file that
--! was not on the screen. An item somebody added or moved is theirs, and
--! stays wherever they put it. (test_desktop_arrange.lua, test_tab_menus.lua)
function M.menus(S, opening)
  S.menuDefs = S.menuDefs or M.buildMenuDefs(S)
  local all, on, _, app = S.menuDefs, M.menuPlace(S)
  local now = S._menusNow
  local same = now and now.of == all and now.on == on and now.w == S.W
  if same and not opening then return now end
  local out, used = { of = all, on = on, w = S.W, live = opening }, 1
  if app and app.menus then
    local own
    if app.bar and not opening then
      own = {}
      for i, label in ipairs(app.bar) do own[i] = { label = label, items = {} } end
    else
      local ok, list = pcall(app.menus, S, S.tabs[S.activeTab])
      own = ok and list or {}
      if not ok and opening then S.lastOut = { "No menus: " .. tostring(list), (S.T or {}).error } end
    end
    for _, m in ipairs(own) do out[#out + 1] = m; used = used + #m.label + 3 end
  end
  local owns = #out
  for _, m in ipairs(all) do
    local keep = { label = m.label, items = {}, yields = m.yields or 4 }
    for _, it in ipairs(m.items) do
      local last = keep.items[#keep.items]
      local fits = (it.on or on) == on
      if it.sep then fits = last and not last.sep end
      if fits and it.action == "desk:files" and getHome() then       -- that key can be another one
        it = { label = it.label, action = it.action, key = getHome().viewKeyLabel(S) }
      end
      if fits then keep.items[#keep.items + 1] = it end
    end
    if #keep.items > 0 and keep.items[#keep.items].sep then keep.items[#keep.items] = nil end
    if #keep.items > 0 or #m.items == 0 then out[#out + 1] = keep; used = used + #m.label + 3 end
  end
  -- Beside a tab's own only as many general ones as leave the tabs 24 cells.
  for yields = 1, owns > 0 and 4 or 0 do
    for i = #out, owns + 1, -1 do
      if used > S.W - 24 and out[i].yields == yields then
        used = used - #out[i].label - 3
        table.remove(out, i)
      end
    end
  end
  if now and not same then S.menuOpen, S.menuIdx = nil, 1 end      -- the numbers mean other menus now
  S._menusNow = out
  if opening then require("shell.panels.menubar").dress(S, out) end
  return out
end

-- ── Row 1: the merged top bar ─────────────────────────────────
-- Menus (dim) on the left, ░ ramp filler, tab CHIPS on the right
-- (inverse = active, [brackets] = busy, plain = idle — grammar rule
-- 5), free memory at the far right. The menu and chip SPANS are
-- stored on S at draw time (S._menuSpans / S._tabSpans) and the mouse
-- reads those, so click targets can never drift from the pixels.
function M.topBar(S)
  local D, T, W = S.D, S.T, S.W
  local bfg = T.menubar_fg or T.bar_fg or T.fg
  local bbg = T.menubar_bg or T.bar_bg or T.bg
  D.fill(1, 1, W, 1, " ", bfg, bbg)

  -- Menus (dim; the open/focused one inverts).
  --! `dim` IS NOT ALWAYS LEGIBLE ON A BAR. T1 collapses the palette to
  --! 1-bit and sets dim = 0xFFFFFF, while menubar_bg is also white — so
  --! every inactive menu label used to be drawn white-on-white and simply
  --! vanish. Found while mocking the rework against the real theme
  --! tables. Fall back to the bar's own foreground whenever dim collides
  --! with the bar's background; this is theme-general, so a future preset
  --! that picks the same two colours can't reintroduce it.
  local mdim = (T.dim and T.dim ~= bbg) and T.dim or bfg
  local menuDefs = M.menus(S)
  local activeIdx = S.menuOpen or (S.menuFocused and S.menuIdx or nil)
  if menuDefs.live and not activeIdx then       -- closed: what was in them goes
    S._menusNow = nil
    menuDefs = M.menus(S)
    if require("kernel.hal").freeMemory(300 * 1024) < 300 * 1024 then
      package.loaded["shell.panels.menubar"], package.loaded["shell.panels.menus"] = nil, nil
    end
  end
  local mSpans = ui.menuSpans(menuDefs)
  for i, sp in ipairs(mSpans) do
    if menuDefs[i] then menuDefs[i]._x = sp.s end   -- dropdown anchor
    if i == activeIdx then
      D.set(sp.s, 1, sp.text, T.sel_fg or bbg, T.sel_bg or T.highlight)
    else
      D.set(sp.s, 1, sp.text, mdim, bbg)
    end
  end
  S._menuSpans = mSpans
  local menuEnd = #mSpans > 0 and mSpans[#mSpans].e or 1

  -- Free memory, far right (machine ASCII). Not where Home's six menus reach
  -- that far, on 50 columns: the status bar below has it as well.
  local mem = helpers.freeShown()
  if W - #mem <= menuEnd then mem = "" end
  D.set(W - #mem, 1, mem, mdim, bbg)

  -- Let apps update their own chip state first (the program app marks
  -- itself busy while its process is still being scheduled, and closes
  -- its tab if the process is gone). Cheap: only apps defining
  -- `refresh` do anything, and today that is only the program app.
  do
    local appsMod = getApps()
    if appsMod and appsMod.refreshTabs then
      pcall(appsMod.refreshTabs, S)
    end
  end

  -- Tab chips, right-aligned before the memory readout. fitChips
  -- shrinks labels under pressure and, when tabs STILL overflow the
  -- row (six menus leave only ~24 columns on 80 wide), leads with a
  -- clickable «N chip — every tab stays mouse-reachable.
  local spans = ui.fitChips(S.tabs, S.activeTab, W - #mem - 2, menuEnd + 2)
  for _, sp in ipairs(spans) do
    if sp.state == "active" then
      D.set(sp.s, 1, sp.text, T.sel_fg or bbg, T.sel_bg or T.highlight)
    elseif sp.state == "busy" then
      D.set(sp.s, 1, sp.text, T.title or bfg, bbg)
    elseif sp.state == "more" then
      D.set(sp.s, 1, sp.text, T.highlight or T.title or bfg, bbg)
    else
      D.set(sp.s, 1, sp.text, bfg, bbg)
    end
  end
  S._tabSpans = spans

  -- ░ ramp filler between the menu zone and the chips (edges only).
  local fillS = menuEnd + 2
  local fillE = ((spans[1] and spans[1].s) or (W - #mem - 1)) - 2
  if fillE >= fillS then
    D.set(fillS, 1, string.rep("░", fillE - fillS + 1), mdim, bbg)
  end
end
-- Back-compat aliases (older callers named the two rows separately).
M.tabBar = M.topBar
function M.menuBar(S) end  -- folded into topBar

-- ── Row 2: the path + columns rail ────────────────────────────
function M.rail(S)
  local T, W = S.T, S.W
  local SZ_W = 7
  local extraCols = S.tier >= 3 and W >= 80
  local typeW = extraCols and 6 or 0
  local nameW = extraCols and (W - SZ_W - typeW - 4) or (W - SZ_W - 3)
  local sizeAt = nameW + SZ_W - 3
  local parts = {
    { label = S.browser.path },
    { text = "Name" },
  }
  -- The way BACK to the tiles, named in the rail rather than the chip
  -- zone: free columns, and the rail is already where this surface
  -- answers "where am I". Skipped in split mode, where F2 still cycles
  -- tabs and there is no other view of this tab to offer.
  local home = getHome()
  local viewPart = nil
  if home and home.enabled(S) then
    local label = home.viewKeyLabel(S) .. " \226\150\184 tiles"
    -- Columns, not bytes — the ▸ is three bytes and one cell, and this
    -- has to land clear of the Size column or the whole header shifts.
    local at = sizeAt - (uwidthRow(label) + 5)
    if at > 14 then
      viewPart = { label = label, at = at }
      parts[#parts + 1] = viewPart
    end
  end
  parts[#parts + 1] = { text = "Size", at = sizeAt }
  if extraCols then
    parts[#parts + 1] = { text = "Type", at = nameW + SZ_W + 2 }
  end
  local spans = ui.drawRail(S.D, T, S.RAIL_ROW, W, parts, { labelFg = T.title or T.fg })
  -- Record where the toggle legend landed so a click on it does what it
  -- says. The span comes from the same call that drew the pixels, so it
  -- can't drift from the rendering.
  if home then
    home.markToggle(S, S.RAIL_ROW, nil, nil)
    for i, p in ipairs(parts) do
      if p == viewPart and spans[i] then
        home.markToggle(S, S.RAIL_ROW, spans[i].s, spans[i].e)
      end
    end
  end
end

-- ── Summary rail above the output row ─────────────────────────
-- States facts (item count + free space on this mount) instead of
-- leaving a dead separator; the free-space figure is cached by
-- helpers.loadFiles so this draw never touches the filesystem.
--
-- SAME ROW IN BOTH VIEWS. Only the facts differ (items vs tiles) —
-- keeping the row itself shared is what stops the bottom of the screen
-- from moving when F2 is pressed.
--
-- `keys`: { { "F6 Move", "move" }, ... } for the right end, `width` cells
-- with the gaps. The words can be clicked (home.hitKey).
function M.sumRail(S, text, keys, width)
  local txt = text
  if not txt then
    local files = S.browser.files or {}
    local n = #files
    if files[1] and files[1].name == ".." then n = n - 1 end
    txt = n .. (n == 1 and " item" or " items")
    if S.browser.freeStr then txt = txt .. " · " .. S.browser.freeStr .. " free" end
  end
  local parts = { { label = txt } }
  local names = {}
  for i, k in ipairs(keys or {}) do names[i] = k[1] end
  if keys then parts[2] = { text = table.concat(names, " \194\183 "), at = S.W - width - 1 } end
  local spans = ui.drawRail(S.D, S.T, S.SUM_ROW, S.W, parts)
  local home = getHome()
  if not (home and home.markKeys) then return end
  local marks, x = keys and {}, spans[2] and spans[2].s
  for i, k in ipairs(keys or {}) do
    local w = uwidthRow(k[1])
    marks[i] = { x, x + w - 1, k[2] }
    x = x + w + 3
  end
  home.markKeys(S, S.SUM_ROW, marks)
end

-- Layout for the file-list columns. Centralized so fileList() and
-- fileListRow() agree on widths instead of redoing the math twice.
local function fileListLayout(S)
  local W = S.W
  local SZ_W = 7
  local extraCols = S.tier >= 3 and W >= 80
  local typeW = extraCols and 6 or 0
  local nameW = extraCols and (W - SZ_W - typeW - 4) or (W - SZ_W - 3)
  return SZ_W, typeW, nameW, extraCols
end

local function renderFileListRow(S, fi, y, SZ_W, typeW, nameW, extraCols)
  local D, T, W = S.D, S.T, S.W
  if fi < 1 or fi > #S.browser.files then
    D.fill(1, y, W, 1, " ", T.bg, T.bg)
    return
  end
  local f = S.browser.files[fi]
  local name = f.dir and ("[" .. f.name .. "]") or f.name
  local szStr = f.dir and " <DIR> " or helpers.padL(helpers.fmtSz(f.sz), SZ_W)
  -- Two columns of the name field belong to the type glyph + a space.
  -- The line itself stays pure ASCII (all padding math is byte==column);
  -- the multi-byte glyph is overlaid with its own single-cell set below.
  name = name:sub(1, nameW - 2)
  local namePad = "   " .. helpers.padR(name, nameW - 2)
  local line
  if extraCols then
    local ext = f.dir and "dir" or (f.name:match("%.(%w+)$") or "")
    line = namePad .. " " .. szStr .. " " .. helpers.padR(ext:sub(1, typeW), typeW)
  else
    line = namePad .. " " .. szStr
  end
  local fg, bg
  if fi == S.browser.sel then
    fg, bg = T.sel_fg, T.sel_bg
  else
    fg, bg = helpers.fileColor(S, f), T.bg
  end
  -- PAD to W, don't just truncate to it. The column widths above sum to
  -- W-1 (both branches: 3+nameW-2+1+SZ_W, and the same plus 1+typeW), so
  -- a bare `line:sub(1, W)` left the last column of every row unwritten.
  -- On an unselected row nothing showed; on a SELECTED one that cell kept
  -- the highlight colour, and deselecting repainted 1..W-1 and left it
  -- behind -- reported as a cursor "partly in one place and fully in the
  -- other", which cleared the moment anything repainted that cell.
  --
  -- Padding rather than correcting the arithmetic on purpose: the widths
  -- are derived in fileListLayout from tier and W, and a future column
  -- added there would otherwise be free to be off by one all over again.
  -- The invariant worth holding is "a row paints its whole width", and
  -- that is what test_filelist_row.lua pins.
  D.set(1, y, fitCells(S, line, W), fg, bg)
  if W >= 4 then
    D.set(2, y, ui.fileGlyph(f.name, f.dir), fg, bg)
  end
end

function M.fileList(S)
  local SZ_W, typeW, nameW, extraCols = fileListLayout(S)
  for row = 1, S.LIST_H do
    local fi = S.browser.scroll + row
    local y  = S.LIST_TOP + row - 1
    renderFileListRow(S, fi, y, SZ_W, typeW, nameW, extraCols)
  end
end

-- Redraw a single file-list row by file index. Used to repaint just
-- the previously and newly selected rows when arrow-key navigation
-- doesn't move the scroll window — saving a full list redraw.
-- No-op if `fi` is outside the visible window.
function M.fileListRow(S, fi)
  local row = fi - S.browser.scroll
  if row < 1 or row > S.LIST_H then return end
  local SZ_W, typeW, nameW, extraCols = fileListLayout(S)
  renderFileListRow(S, fi, S.LIST_TOP + row - 1, SZ_W, typeW, nameW, extraCols)
end

function M.outRow(S, text, color)
  local D, T, W = S.D, S.T, S.W
  -- Whatever was on this row is gone, including any click target the
  -- legend left behind. A caller that draws a legend re-marks it AFTER
  -- this returns.
  if S._viewToggleSpans then S._viewToggleSpans[S.OUT_ROW] = nil end
  local s = ufitRow(text and tostring(text) or "", W)
  D.set(1, S.OUT_ROW, s .. S.padW:sub(1, math.max(0, W - uwidthRow(s))),
    color or T.dim, T.bg)
end

-- Function-key legend shown on the output row when the shell is idle (no
-- command result to display). Classic file-manager affordance: it makes the
-- F-key bindings discoverable without adding a screen row, and disappears the
-- moment a command produces output (S.lastOut). Width-responsive — entries are
-- dropped from the right on narrow screens so it never wraps or truncates a
-- key mid-label.
local HINT_PARTS = {
  "F1 Help", "F3 View", "F5 Copy", "F6 Move",
  "F7 New", "F8 Del", "F9 Menu", "F10 Quit", "Tab Complete",
}
function M.idleHint(S)
  local D, T, W = S.D, S.T, S.W
  local parts = HINT_PARTS
  -- On Home the flip to tiles is the second thing the legend says, right
  -- after Help — it is the key an operator most needs told about, since
  -- the surface it reaches is no longer a visible tab chip. The label is
  -- read from the live bind, never spelled "F2" here, so rebinding
  -- `view` in /etc/keys.cfg re-labels the legend too.
  local home = getHome()
  local flip = nil
  if home and home.enabled(S) then
    flip = home.viewKeyLabel(S) .. " Tiles"
    parts = { HINT_PARTS[1], flip }
    for i = 2, #HINT_PARTS do parts[#parts + 1] = HINT_PARTS[i] end
    home.markToggle(S, S.OUT_ROW, nil, nil)
  end
  local sep, s = "  ", ""
  for _, part in ipairs(parts) do
    local cand = (s == "") and (" " .. part) or (s .. sep .. part)
    if #cand > W then break end
    -- Clickable, like the rail's copy of it. All ASCII here, so byte
    -- offsets are column offsets.
    if flip and part == flip then home.markToggle(S, S.OUT_ROW, #cand - #part + 1, #cand) end
    s = cand
  end
  local padded = (s .. S.padW):sub(1, W)
  D.set(1, S.OUT_ROW, padded, T.dim, T.bg)
end

--- Where the prompt row's pieces land: (promptText, px, avail, hs, cur).
--- `hs` cells of the line are off to the left; `cur` is a byte column of it.
--- Shared by the renderer and by the mouse, so a click can never land on
--- a different character than the one drawn there — the same rule the
--- menu and tab-chip spans already follow.
function M.cmdGeom(S)
  local W = S.W
  local host = S.SC and S.SC.get("hostname") or "tos"
  -- Elevated-shell indicator (sudo -s): a "[sudo]" marker + the classic
  -- "#" prompt sigil so an operator can never forget they're elevated.
  local elevated = S._sudo ~= nil
  local mark  = elevated and "[sudo] " or ""
  local sigil = elevated and "# " or "$ "
  local pr   = helpers.promptText(S, host,
    mark .. S.who .. "@" .. host .. ":" .. S.cwd .. sigil)
  if tc.cells(pr) > math.floor(W / 2) then pr = mark .. S.who .. sigil end
  local px    = tc.cells(pr) + 1
  local avail = W - px + 1                    -- columns for cmdline + cursor cell
  if avail < 1 then avail = 1 end
  local cl    = S.cmdline
  local cur   = S.cmdCursor or (#cl + 1)
  if cur < 1 then cur = 1 elseif cur > #cl + 1 then cur = #cl + 1 end
  local hs    = helpers.cmdScroll(tc.cells(cl), tc.cellOf(cl, cur), avail)
  return pr, px, avail, hs, cur, elevated
end

--- The command-line index a screen column points at, or nil when the
--- column is left of the prompt text.
function M.cmdIndexAt(S, x)
  local _, px, avail, hs = M.cmdGeom(S)
  if not x or x < px then return nil end
  if x > px + avail - 1 then x = px + avail - 1 end
  return tc.colOf(S.cmdline, (x - px) + 1 + hs)
end

function M.cmdRow(S)
  local D, T, W = S.D, S.T, S.W
  local pr, px, avail, hs, cur, elevated = M.cmdGeom(S)
  local cl = S.cmdline
  local visible = tc.slice(cl, hs + 1, hs + avail)
  local trail   = S.padW:sub(1, math.max(0, avail - tc.cells(visible)))
  D.set(1,  S.CMD_ROW, pr,               T.highlight, T.bg)
  -- Recolour just the "[sudo]" marker so it stands out from the prompt.
  if elevated then D.set(1, S.CMD_ROW, "[sudo]", T.warning, T.bg) end
  D.set(px, S.CMD_ROW, visible .. trail, T.fg,        T.bg)
  -- Selection: inverse over the selected run, drawn BEFORE the cursor so
  -- the cursor still shows inside it.
  local selFrom, selTo = selMod.range(S.cmdSel, cur)
  if selFrom then
    local from = math.max(hs + 1, tc.cellOf(cl, selFrom))
    local to   = math.min(hs + avail, tc.cellOf(cl, selTo) - 1)
    if from <= to then
      D.set(px + from - 1 - hs, S.CMD_ROW, tc.slice(cl, from, to), T.sel_fg or T.bg, T.sel_bg or T.highlight)
    end
  end

  -- Cursor: an inverse-video block over the char it sits on (or a "_" at the
  -- end of the line). Drawn last so it overlays the text.
  local cell   = tc.cellOf(cl, cur)
  local curCol = px + ((cell - 1) - hs)
  if curCol >= px and curCol <= W then
    local under = tc.slice(cl, cell, cell)
    if under == "" or under == " " then under = "_" end
    D.set(curCol, S.CMD_ROW, under, T.bg, T.highlight)
  end
end

function M.statusBar(S, widgetDefs)
  local D, T, W = S.D, S.T, S.W
  ui.drawRampBar(D, T, S.STAT_ROW, W, widgets.line(S, widgetDefs), nil,
    T.statusbar_fg, T.statusbar_bg)
end

--- Blank row `y` from cell `x` on, or `rows` rows of it.
--! After the text, not all of it before: a row that is as it was then costs
--! the glass nothing, where one key in the editor used to write every line
--! again, twice. (test_tab_work.lua)
local function clearFrom(S, x, y, rows)
  if x <= S.W then S.D.fill(x, y, S.W - x + 1, rows or 1, " ", S.T.fg, S.T.bg) end
end

function M.viewTab(S, tab)
  local D, T, W, H = S.D, S.T, S.W, S.H
  local content = tab.content or {}
  local gutterW = S.tier >= 2 and (#tostring(#content) + 1) or 0
  local viewW = W - gutterW
  local viewH = H - 2

  for i = 1, viewH do
    local li = tab.offset + i
    if li > #content then clearFrom(S, 1, 1 + i, viewH - i + 1); break end
    do
      local e   = content[li]
      local txt = type(e) == "table" and e[1] or tostring(e)
      local col = type(e) == "table" and e[2] or T.fg

      if gutterW > 0 then
        D.set(1, 1 + i, helpers.formatLineNum(li, gutterW), T.dim, T.bg)
      end
      local shown = tc.slice(txt, 1, viewW)
      D.set(gutterW + 1, 1 + i, shown, col, T.bg)
      clearFrom(S, gutterW + tc.cells(shown) + 1, 1 + i)

      if tab.searchTerm and #tab.searchTerm > 0 then
        local pos = txt:find(tab.searchTerm, 1, true)
        if pos then
          -- `pos` is a byte; the highlight goes in the CELL it starts in.
          local cell = tc.cellOf(txt, pos)
          local matchText = txt:sub(pos, pos + #tab.searchTerm - 1)
          if cell <= viewW then
            D.set(gutterW + cell, 1 + i, tc.slice(matchText, 1, viewW - cell + 1), T.sel_fg, T.sel_bg)
          end
        end
      end

      -- Selection is WHOLE LINES here. A view buffer has no cursor to
      -- position within a line, and the thing an operator wants from a
      -- scrollback is "those lines of output", so the granularity that
      -- matches the intent is also the one that needs no new machinery.
      if tab.selAnchor and selMod.lineRange(tab.selAnchor, tab.selCur or tab.selAnchor) then
        local from, to = selMod.lineRange(tab.selAnchor, tab.selCur or tab.selAnchor)
        if li >= from and li <= to then
          D.set(gutterW + 1, 1 + i,
            fitCells(S, txt, viewW), T.sel_fg or T.bg, T.sel_bg or T.highlight)
        end
      end
    end
  end
  local shown = math.min(viewH, math.max(0, #content - tab.offset))
  local home = getHome()
  ui.statusRow(S, {
    string.format("%d-%d / %d", tab.offset + 1, tab.offset + shown, #content),
    tab.live and "every " .. (tab.interval or 1) .. " s" or tab.searchTerm and "/" .. tab.searchTerm or false,
  }, {
    "^F Find", "F9 Menus",
    (home and home.cycleKeyLabel(S) or "F2") .. " Next tab",
    require("shell.keys").quitHint(S.who) .. " Close",
  }, tab.flash)                               -- a flash is for one key, as in the editor
end

--- How big the text would be as a file.
local function sizeOf(lines)
  local n = #lines
  for i = 1, n do n = n + #lines[i] end
  return helpers.fmtSz(n)
end

function M.editTab(S, tab)
  local D, T, W, H = S.D, S.T, S.W, S.H
  local lines = tab.lines or { "" }
  local edH = H - 2
  local gutterW = S.tier >= 2 and (math.max(#tostring(#lines), 2) + 1) or 0
  local editW = W - gutterW
  local isLua = tab.path and tab.path:match("%.lua$")
  local syn = isLua and widgets.getSyntax(S)
  --! Horizontal scroll offset, decided HERE and nowhere else.
  --!
  --! This is the only code that knows the real geometry: gutterW depends
  --! on the tier and the line count, editW on the current screen width.
  --! Computing it in the key handler as well would be two places
  --! deriving the same number from different information -- and the one
  --! that gets it wrong is invisible, because a mis-scrolled view just
  --! looks like the editor lost your cursor.
  --!
  --! Deciding it at draw time also means a screen RESIZE needs no
  --! special handling: the next repaint recomputes from the new width.
  --!
  --! viewLeft, lastCol and every x below are CELLS, which is what the
  --! screen counts; tab.curCol is a BYTE column into the line, which is
  --! what the edits count. textcol is the one map between them. Doing
  --! this in bytes drew text, the cursor, the selection and the scroll
  --! edge in the wrong place from a line's first non-ASCII character
  --! (AUDIT 5). (test_editor_utf8_columns.lua)
  local curCell = tc.cellOf(lines[tab.curRow] or "", tab.curCol)
  local viewLeft = tab.viewLeft or 1
  if curCell < viewLeft then viewLeft = curCell end
  if curCell > viewLeft + editW - 1 then viewLeft = curCell - editW + 1 end
  if viewLeft < 1 then viewLeft = 1 end
  tab.viewLeft = viewLeft            -- remembered so the view is stable
  local lastCol = viewLeft + editW - 1

  for i = 1, edH do
    local li = tab.viewTop + i - 1
    if li > #lines then clearFrom(S, 1, 1 + i, edH - i + 1); break end
    do
      local lineText = lines[li]
      local y, blank = 1 + i, gutterW + 1        -- the first cell after the text

      if gutterW > 0 then
        local lnColor = li == tab.curRow and T.title or T.dim
        D.set(1, y, helpers.formatLineNum(li, gutterW), lnColor, T.bg)
      end

      if syn then
        --! Tokenize the WHOLE line, then clip each token to the visible
        --! window. Tokenizing only the visible slice would be simpler
        --! and wrong: a slice can cut a string literal or comment in
        --! half, and the highlighter would then colour the remainder as
        --! code from there to the end of the line.
        local tokens = syn.tokenize(lineText)
        local col = 1                      -- absolute CELL of tok start
        for _, tok in ipairs(tokens) do
          local tokText = tok.text
          local tokEnd  = col + tc.cells(tokText) - 1
          local from = math.max(col, viewLeft)
          local to   = math.min(tokEnd, lastCol)
          if to >= from then
            local piece = tc.slice(tokText, from - col + 1, to - col + 1)
            if #piece > 0 then
              D.set(gutterW + (from - viewLeft) + 1, y,
                piece, syn.tokenColor(tok.type, T), T.bg)
              blank = gutterW + (to - viewLeft) + 2
            end
          end
          col = tokEnd + 1
          if col > lastCol then break end
        end
      else
        local piece = tc.slice(lineText, viewLeft, lastCol)
        D.set(gutterW + 1, y, piece, T.fg, T.bg)
        blank = blank + tc.cells(piece)
      end
      clearFrom(S, blank, y)

      --! Say when a line runs past either edge, the way nano does. Only
      --! drawn when there IS more text that way, so the markers are
      --! information rather than decoration -- and only over the edge
      --! cell, which is the one column they cost.
      if viewLeft > 1 then
        D.set(gutterW + 1, y, "<", T.dim, T.bg)
      end
      if tc.cells(lineText) > lastCol then
        D.set(gutterW + editW, y, ">", T.dim, T.bg)
      end
    end
  end

  -- Selection: inverse over every selected cell, painted over whatever
  -- the syntax highlighter just drew. It runs after the text loop rather
  -- than inside it so the highlighter keeps its own colour logic and
  -- knows nothing about selections.
  if tab.selAnchor then
    local sfg = T.sel_fg or T.bg
    local sbg = T.sel_bg or T.highlight
    local here = { row = tab.curRow, col = tab.curCol }
    for i = 1, edH do
      local li = tab.viewTop + i - 1
      local lineText = lines[li]
      if lineText then
        --! Walk the VISIBLE cells, not 1..editW. Iterating from 1
        --! painted the selection at the wrong x once the view scrolled,
        --! and highlighted cells the operator could not see. selMod
        --! speaks byte columns, so each cell asks about the byte it
        --! starts at, and paints what that cell shows.
        local starts, disps
        if tc.isAscii(lineText) then
          starts = nil
        else
          starts, disps = tc.units(lineText)
        end
        local nCells = starts and #starts or #lineText
        for cix = viewLeft, math.min(nCells, lastCol) do
          local bcol = starts and starts[cix] or cix
          if selMod.contains(tab.selAnchor, here, li, bcol) then
            D.set(gutterW + (cix - viewLeft) + 1, 1 + i,
              starts and disps[cix] or lineText:sub(cix, cix), sfg, sbg)
          end
        end
        -- A selection that runs past the end of a line covers the
        -- newline; show that as one highlighted cell so a multi-line
        -- selection doesn't look ragged.
        local eol = nCells + 1
        if eol >= viewLeft and eol <= lastCol
           and selMod.contains(tab.selAnchor, here, li, #lineText + 1) then
          D.set(gutterW + (eol - viewLeft) + 1, 1 + i, " ", sfg, sbg)
        end
      end
    end
  end

  -- Cursor
  local cy = tab.curRow - tab.viewTop + 2
  if cy >= 2 and cy < 2 + edH then
    --! Offset by the scroll, so the cursor is drawn where the character
    --! it sits on actually IS. Previously this was gutterW + curCol and
    --! simply skipped when that fell past the screen -- which is what
    --! made typing past the right edge look like a frozen editor.
    local curX = gutterW + (curCell - viewLeft) + 1
    if curX >= gutterW + 1 and curX <= gutterW + editW then
      local char = tc.slice(lines[tab.curRow] or "", curCell, curCell)
      if char == "" then char = " " end
      D.set(curX, cy, char, T.sel_fg, T.sel_bg)
    end
  end

  -- The bottom row. Col is the column the operator SEES (cells), not bytes.
  -- A better-suited program is announced in full until the first key
  -- (shell/open.lua chose it); a one-key note replaces the row likewise.
  local note = tab.flash
  if not note and tab.suggest and not tab.hintSeen then
    note = string.format("%s suits this file: %s.  ^O opens it there", tab.suggest.cmd, tab.suggest.why)
  end
  ui.statusRow(S, {
    string.format("Ln %d, Col %d", tab.curRow, curCell), tab.modified and "changed" or "saved",
    tab.label, sizeOf(lines), tab.searchTerm and "/" .. tab.searchTerm or false,
  }, {
    "^S Save", tab.suggest and "^O " .. tab.suggest.cmd or "F9 Menus",
    tab.suggest and "F9 Menus" or "^F Find", "^G Line",
    require("shell.keys").quitHint(S.who) .. " Close",
  }, note)
end

-- Home. The bottom four rows — summary rail, output, prompt, status —
-- are drawn identically whichever view is up; only the middle changes.
-- That symmetry is the design, not an accident of the code: press F2 and
-- nothing below row H-3 moves, so the prompt is never somewhere else and
-- a command's output lands where the last one did.
function M.shell(S, widgetDefs)
  local home = getHome()
  local tab = S.tabs[S.activeTab]
  local tiles = home and home.isTiles(S, tab)

  if tiles then
    home.drawHeader(S, tab)
    home.drawBand(S, tab)
    home.drawTiles(S, tab)
    M.sumRail(S, home.summaryText(S, tab), home.sumKeys(S, tab))
  else
    S._homeBand = nil
    M.rail(S)
    M.fileList(S)
    M.sumRail(S)
  end

  -- Command output takes the row from the legend, so the legend's click
  -- target has to go with it — a span left behind would make a click on
  -- someone's `df` output flip the view. outRow clears it; the two
  -- legends re-mark it after they have actually drawn.
  if home then home.markToggle(S, S.OUT_ROW, nil, nil) end
  if S.outLines and #S.outLines > 0 then M.outLines(S)
  elseif S.lastOut then M.outMessage(S, S.lastOut[1], S.lastOut[2])
  elseif tiles then
    local txt, ts, te = home.hintText(S, tab)
    M.outRow(S, txt, S.T.dim)
    home.markToggle(S, S.OUT_ROW, ts, te)
  else M.idleHint(S) end
  M.cmdRow(S)
  M.statusBar(S, widgetDefs)
end

--! A one-line result that does not fit gets the rows it needs.
--!
--! Operator report, real emulator: an error ran off the right edge and
--! stopped mid-word -- "Refused: removing /usr is a protected system
--! path. This guard sit". The message was written to explain a refusal
--! and the explanation is the half that got cut, which is the worst
--! possible place to lose it.
--!
--! S.lastOut is one row by construction and outRow truncates to fit. The
--! multi-row region already exists for command output (M.outLines, which
--! grows upward and stops at the top of the content area), so a long
--! message uses it instead of being cut. Short ones -- almost all of
--! them -- still take exactly one row and look identical.
--! (test_out_message_wrap.lua)
function M.outMessage(S, text, color)
  local W = S.W
  local s = tostring(text or "")
  if uwidthRow(s) <= W then return M.outRow(S, s, color) end
  local wrapped = helpers.wrapLine(s, W)
  local lines = {}
  for _, l in ipairs(wrapped) do lines[#lines + 1] = { l, color } end
  M.outLines(S, lines)
end

-- A short multi-line command result shown INLINE — a transient region just
-- above the prompt, drawn over the bottom of the file list — instead of
-- opening a whole tab for a few lines (the executor gates long output to a
-- real scrollable tab). Cleared on the next keypress (events.lua), which
-- redraws the list. Grows upward from OUT_ROW and never overruns the list top.
function M.outLines(S, override)
  local D, T, W = S.D, S.T, S.W
  local lines = override or S.outLines
  if not lines or #lines == 0 then return end
  -- Never grow past the top of the CONTENT region. In the files view
  -- that is the list; on tiles it is one row lower, because the band
  -- rail carrying the page counter has to survive a long result.
  local top = S.LIST_TOP
  local home = getHome()
  if home and home.isTiles(S) then top = S.TILE_TOP end
  local n = math.min(#lines, S.OUT_ROW - top + 1)
  local top = S.OUT_ROW - n + 1
  for i = 1, n do
    local e = lines[i] or { "", T.fg }
    D.set(1, top + i - 1, fitCells(S, e[1], W), e[2] or T.fg, T.bg)
  end
end

-- The whole-screen redraw. This is the ONE natural frame boundary in an
-- otherwise immediate-mode TUI, so it is where the seat's hardware
-- backbuffer (when it has one) opens and closes: every draw below lands
-- on the off-screen page and reaches the glass in a single bitblt, which
-- kills the tearing you'd otherwise see mid-redraw on a busy screen.
--
-- endFrame MUST run even if drawing throws — an unclosed frame leaves the
-- GPU pointed at an invisible page and the seat looks dead. Hence the
-- pcall + rethrow rather than a plain call pair. S.D is a seat proxy on a
-- multi-seat rig and plain kernel.display elsewhere; only the former has
-- the frame API, so both are probed for.
function M.all(S, widgetDefs)
  local framed = S.D and S.D.beginFrame and S.D.beginFrame()
  if not framed then return M._allBody(S, widgetDefs) end
  local ok, err = pcall(M._allBody, S, widgetDefs)
  S.D.endFrame()
  if not ok then error(err, 0) end
end

function M._allBody(S, widgetDefs)
  M.topBar(S)
  local tab = S.tabs[S.activeTab]
  -- Core built-in tab kinds stay inline (shell, file viewer, editor); every
  -- other tab type is drawn by its registered app (see shell.panels.apps).
  -- A new interactive tab now registers an app instead of adding a branch
  -- here AND in events.lua.
  if not tab or tab.type == "shell" then
    M.shell(S, widgetDefs)
  elseif tab.type == "view" or tab.type == "output" then
    M.viewTab(S, tab)
  elseif tab.type == "edit" then
    M.editTab(S, tab)
  else
    local apps = getApps()
    if apps then
      local app = apps.need(tab.type)
      if app and app.draw then app.draw(S, tab) end
    end
  end
end

function M.menuDropdown(S) require("shell.panels.menubar").draw(S) end
function M.contextMenu(S) require("shell.panels.menubar").drawContext(S) end

return M
