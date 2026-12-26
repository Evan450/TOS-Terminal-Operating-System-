-- SPDX-License-Identifier: GPL-3.0-or-later
-- Copyright (C) 2026 Discover! Interactive
-- ╔══════════════════════════════════════════════════════╗
-- ║  TOS Shell - Home (the merged surface)               ║
-- ║                                                      ║
-- ║  ONE TAB, TWO VIEWS. The Desktop used to be a tab    ║
-- ║  beside the Shell, and F2 flipped between them —     ║
-- ║  which made "where is my prompt?" a question with    ║
-- ║  two answers. Home merges them: tiles and the file   ║
-- ║  list are two views of the SAME tab, the prompt is   ║
-- ║  resident in both at the row it has always been on,  ║
-- ║  and F2 flips the view rather than the tab.          ║
-- ║                                                      ║
-- ║  What that buys, and why it is worth a merge:        ║
-- ║    · one command surface, so one scrollback to       ║
-- ║      budget and one swap tenant (see tabs.lua)       ║
-- ║    · the bottom four rows never move, so a command's ║
-- ║      output lands where it always did and the tiles  ║
-- ║      don't jump under your hand                      ║
-- ║    · the chip zone carries only REAL tabs (editors,  ║
-- ║      Monitor, view buffers), so it stops competing   ║
-- ║      with view switching for the 80th column         ║
-- ║                                                      ║
-- ║  This module owns the TILES view only. The files     ║
-- ║  view is the file browser TOS has always drawn, and  ║
-- ║  it is untouched — that is the point.                ║
-- ║                                                      ║
-- ║  The app MODEL is desktop.lua's, deliberately not a  ║
-- ║  second copy, and so are the drawing of a page of    ║
-- ║  tiles, the way the arrows go over it and what a     ║
-- ║  tile does when it is opened.                        ║
-- ╚══════════════════════════════════════════════════════╝

local ui = require("shell.panels.ui")

local M = {}

-- Lazy: desktop.lua carries the app model and is ~9KB of source. An
-- operator who lands on the files view and never presses F2 should not
-- pay to parse it (the v1.4.0 emulator round OOM'd a ~230KB-free box
-- doing exactly that kind of eager load at shell start).
local _desktop = nil
local function desktopMod()
  if _desktop == nil then
    local ok, mod = pcall(require, "shell.panels.desktop")
    _desktop = (ok and mod) or false
  end
  return _desktop or nil
end

--- Test hook: drop the cached probe so a test can simulate the module
--- being unavailable (and then available again).
function M._forgetDesktop() _desktop = nil end

-- Cached the same way desktopMod() just above is — this was the one
-- lazy-module helper in this file that wasn't, re-resolving kernel.ustr
-- with a fresh pcall(require, ...) on every tile width/fit call instead
-- of once.
local _ustr = nil
local function ustrLib()
  if _ustr == nil then
    local ok, u = pcall(require, "kernel.ustr")
    _ustr = (ok and u) or false
  end
  return _ustr or nil
end
local function ufit(s, cols)
  local u = ustrLib()
  if u and u.fit then return u.fit(s, cols) end
  return tostring(s or ""):sub(1, cols)
end
local function uwidth(s)
  local u = ustrLib()
  if u and u.width then return u.width(s) end
  return #tostring(s or "")
end

--- Record where a "press this to flip the view" legend landed, so a
--- mouse can click the words instead of learning the key. Keyed by row
--- because two rows can carry one (the files rail and the legend), and
--- the writer of a row always owns that row's entry.
function M.markToggle(S, row, s, e)
  S._viewToggleSpans = S._viewToggleSpans or {}
  S._viewToggleSpans[row] = (s and e) and { s = s, e = e } or nil
end

--- Did this click land on a view-toggle legend?
function M.hitToggle(S, x, y)
  local sp = S._viewToggleSpans and S._viewToggleSpans[y]
  return sp ~= nil and x >= sp.s and x <= sp.e
end

local function tr(key, default, ...)
  local ok, i18n = pcall(require, "kernel.i18n")
  if ok and i18n and i18n.t then return i18n.t(key, default, ...) end
  if select("#", ...) > 0 then return string.format(default, ...) end
  return default
end

-- ============================================================
-- View state
-- ============================================================
-- The view lives on the TAB, not on S: it is per-tab state exactly like
-- tab.sel, so a future second Home (a second seat, a restored session)
-- carries its own and nothing has to be reset globally.

--- Is this session running the merged surface at all?
function M.enabled(S)
  return S and not S.uiSplit
end

local function homeTab(S)
  local tab = S.tabs and S.tabs[S.activeTab]
  if tab and (tab.type == nil or tab.type == "shell") then return tab end
  for _, t in ipairs(S.tabs or {}) do
    if t.type == "shell" then return t end
  end
  return nil
end
M.tab = homeTab

--- "tiles" | "files". Always "files" in split mode — there is a whole
--- separate Desktop tab there, and a tiles view inside the Shell tab
--- would be the same surface drawn twice.
function M.view(S, tab)
  if not M.enabled(S) then return "files" end
  tab = tab or homeTab(S)
  return (tab and tab.view == "tiles") and "tiles" or "files"
end

function M.isTiles(S, tab) return M.view(S, tab) == "tiles" end

--- Set the view. Returns true if it actually changed.
---
--- Flipping to tiles can FAIL, and has to say so rather than land the
--- operator on an empty grid. desktop.lua is loaded lazily (that
--- laziness is what keeps a ~230KB-free box from OOMing at shell start),
--- so the box that most needs the files view is the box where the tile
--- model may not fit. Refuse and stay put — a working file list beats a
--- surface that came up blank with no explanation.
function M.setView(S, view, tab)
  if not M.enabled(S) then return false end
  tab = tab or homeTab(S)
  if not tab then return false end
  local want = (view == "tiles") and "tiles" or "files"
  if tab.view == want then return false end
  if want == "tiles" and not desktopMod() then
    S.lastOut = { "Tiles unavailable: not enough memory to load the app list",
                  (S.T or {}).error }
    return false
  end
  tab.view = want
  if want == "tiles" then M.refresh(S, tab) end
  return true
end

--- The `view` action (F2 by default): flip the surface.
function M.toggle(S, tab)
  tab = tab or homeTab(S)
  return M.setView(S, M.isTiles(S, tab) and "files" or "tiles", tab)
end

--- The label an F-key legend should print for the flip, read from the
--- live keybind so a rebound `view` action can never leave a legend
--- advertising F2. Falls back to "F2" when shell.keys is unavailable.
function M.viewKeyLabel(S)
  local ok, keys = pcall(require, "shell.keys")
  if ok and keys and keys.label then
    local lbl = keys.label("view", S and S.who or nil)
    if lbl and lbl ~= "" then return (lbl:match("^[^/]+") or lbl):gsub("%s+$", "") end
  end
  return "F2"
end

--- What an operator should press to move between TABS. F2 used to do
--- it; the `view` action has F2 now, so on the merged surface it is Tab
--- (on an empty command line). Split mode keeps F2. Every help text and
--- footer asks this rather than spelling a key, so the two shapes can't
--- end up documented as one.
function M.cycleKeyLabel(S)
  return M.enabled(S) and "Tab" or "F2"
end

--- Does this keypress mean "flip the view"?
function M.isViewKey(S, ch, co)
  local ok, keys = pcall(require, "shell.keys")
  if ok and keys and keys.is then
    return keys.is("view", ch, co, S and S.who or nil)
  end
  return co == (S and S.KEYS and S.KEYS.homeView or 60)
end

-- ============================================================
-- Model
-- ============================================================

--- Rebuild the tile list. Home drops the "Files" builtin: F2 is the way
--- to the file list now, and a tile that duplicates a key which is drawn
--- in the legend two rows below it is just a tile you can't spend on
--- something else.
function M.refresh(S, tab)
  tab = tab or homeTab(S)
  if not tab then return end
  local d = desktopMod()
  if not d then tab.apps = tab.apps or {}; return end
  d.refresh(S, tab, { home = M.enabled(S) })
end

function M.apps(S, tab)
  tab = tab or homeTab(S)
  if not tab then return {} end
  if not tab.apps then M.refresh(S, tab) end
  -- The screen may have another size than when they were put in their places.
  if tab.base then desktopMod().place(S, tab) end
  return tab.apps or {}
end

-- ============================================================
-- Geometry
-- ============================================================
-- The tile region is whatever is left between the band rail and the
-- summary rail. Nothing here is a constant: recomputeLayout owns the
-- rows, so a live `screen res` change re-fits the grid for free.

--- T1 / narrow degradation: a numbered list where the tiles would be.
function M.listMode(S)
  return (S.tier or 1) < 2 or S.W < 46 or S.TILE_H < 4
end

function M.grid(S)
  local region = { x = 2, y = S.TILE_TOP, w = S.W - 2, h = math.max(3, S.TILE_H) }
  local tileW = (S.W >= 120) and 18 or 14
  local tileH = (S.H >= 40) and 5 or 4
  return ui.tileGrid(region, { tileW = tileW, tileH = tileH })
end

function M.perPage(S)
  if M.listMode(S) then return math.max(1, S.TILE_H) end
  return M.grid(S).perPage
end

--- The field desktop.lua draws the tiles on.
function M.field(S)
  if M.listMode(S) then return { list = true, top = S.TILE_TOP, per = M.perPage(S), cols = 1 } end
  local g = M.grid(S)
  return { g = g, per = g.perPage, cols = g.cols }
end

--- (page, pages, pageStart, perPage, tiles on it) for the current selection.
--- Paging is derived from the selection rather than stored beside it, so the
--- two can never disagree — the bug you get from keeping both.
function M.pageOf(S, tab)
  local pp, d = M.perPage(S), desktopMod()
  M.apps(S, tab)
  if not (d and tab) then return 1, 1, 0, pp, 0 end
  local page, pages, start, shown = d.page(tab, pp)
  return page, pages, start, pp, shown
end

-- ============================================================
-- Drawing
-- ============================================================

--- Row 2 in the tiles view: the same ⌂ user@host rail the Desktop tab
--- draws, plus the cwd — the prompt is right there on row H-1, so the
--- rail says which directory it will run in.
function M.drawHeader(S, tab)
  local D, T, W = S.D, S.T, S.W
  local host = (S.SC and S.SC.get and S.SC.get("hostname")) or "tos"
  local clock = "--:--"
  local okT, t = pcall(os.date, "*t")
  if okT and t then clock = string.format("%02d:%02d", t.hour, t.min) end
  -- One tabbed segment (who you are), then the cwd as plain rail text —
  -- ┤ x ├┤ y ├ reads as two separate claims, and these are one: this is
  -- the directory that prompt two rows down will run in.
  ui.drawRail(D, T, S.RAIL_ROW, W, {
    { label = "\226\140\130 " .. (S.who or "?") .. "@" .. host },
    { text = S.cwd or "/" },
    { text = clock, at = W - 8 },
  }, { labelFg = T.title or T.fg })
end

--- Row 3: the band rail. ui.tileGrid has always computed perPage; the
--- band is what makes it VISIBLE — before this, a tile past the first
--- page existed but nothing on screen said so.
function M.drawBand(S, tab)
  local D, T, W = S.D, S.T, S.W
  local apps = M.apps(S, tab)
  local page, pages, _, _, shown = M.pageOf(S, tab)

  local parts = {}
  S._homeBand = nil
  if pages > 1 then
    parts[#parts + 1] = { label = "\226\128\185 page " .. page .. "/" .. pages .. " \226\128\186" }
  end
  local facts = tr("home.band", "%d tiles \194\183 %d shown", #apps, shown)
  if pages > 1 then
    facts = facts .. " \194\183 " .. ((page < pages)
      and tr("home.band.next", "PgDn next page")
      or  tr("home.band.back", "PgUp back"))
  end
  parts[#parts + 1] = { text = facts }

  local spans = ui.drawRail(D, T, S.BAND_ROW, W, parts, { labelFg = T.title or T.fg })
  -- Hit spans for the ‹ › markers: single cells at each end of the page
  -- label, so a mouse can page without learning PgUp/PgDn.
  if pages > 1 and spans[1] then
    S._homeBand = { row = S.BAND_ROW, prev = spans[1].s,
                    next = spans[1].e, pages = pages }
  end
end

--- The tile field (or the numbered list on T1). Never touches rows the
--- shell owns — the summary rail down is the shell's, in both views.
function M.drawTiles(S, tab)
  local D, T, W = S.D, S.T, S.W
  D.fill(1, S.TILE_TOP, W, math.max(0, S.TILE_H), " ", T.fg, T.bg)
  M.apps(S, tab)
  local d = desktopMod()
  if d then d.drawField(S, tab, M.field(S)) end
end

--- The tiles view's summary-rail text (the shell draws the rail itself,
--- so both views keep one implementation of that row).
function M.summaryText(S, tab)
  local apps = M.apps(S, tab)
  local _, _, _, _, shown = M.pageOf(S, tab)
  local txt = tr("home.sum", "%d tiles \194\183 %d shown", #apps, shown)
  if S.browser and S.browser.freeStr then
    txt = txt .. " \194\183 " .. S.browser.freeStr .. " free"
  end
  return txt
end

--- The keys that arrange the tiles, for the right end of that rail, as
--- { text, verb } pairs; nil where it has no room for them.
function M.sumKeys(S, tab)
  local d = desktopMod()
  if not d or tab.carry then return nil end
  local names, w = d.keyNames(), 0
  for _, k in ipairs(names) do w = w + uwidth(k[1]) + 3 end
  if uwidth(M.summaryText(S, tab)) + w + 9 > S.W then return nil end
  return names, w
end

--- Remember where legend `verb`s were drawn on a row, so the words can be
--- clicked: { { s, e, verb }, ... }, or nil for a row that shows none.
function M.markKeys(S, row, spans)
  S._keySpans = S._keySpans or {}
  S._keySpans[row] = spans
end
function M.hitKey(S, x, y)
  for _, sp in ipairs(S._keySpans and S._keySpans[y] or {}) do
    if x >= sp[1] and x <= sp[2] then return sp[3] end
  end
end

--- The tiles view's legend for the output row. Leads with what Enter
--- will do to the thing under the cursor — a tile whose label is a bare
--- package name is not self-explaining — then the keys, which drop from
--- the right on a narrow screen rather than wrapping.
---
--- Returns (text, spanStart, spanEnd) and marks NOTHING itself: the row
--- is shared with command output, so whoever actually draws it has to be
--- the one that records the click target, after the draw rather than
--- before it.
function M.hintText(S, tab)
  local apps = M.apps(S, tab)
  local app = apps[tab.sel or 1]
  local vk = M.viewKeyLabel(S)
  local page, pages = M.pageOf(S, tab)
  if tab.carry then return require("shell.panels.deskedit").legend(S, tab) end

  local flip = vk .. " " .. tr("home.key.files", "Files")
  local keys = { flip }
  local lead
  if not M.sumKeys(S, tab) then
    -- The rail above has no room to name the keys that arrange: they are
    -- worth more here than what the tile is for.
    lead = app and app.label or tr("desk.key.open", "Enter Open")
    for _, k in ipairs(desktopMod() and desktopMod().keyNames() or {}) do keys[#keys + 1] = k[1] end
  elseif app and app.hint and app.hint ~= "" then
    lead = (app.label or "") .. " \226\128\148 " .. app.hint
  else
    lead = tr("home.keys", "Enter Open \194\183 Arrows Move \194\183 Alt+1-9 Quick")
  end
  if pages > 1 then
    keys[#keys + 1] = ((page < pages) and "PgDn" or "PgUp") .. " " .. tr("home.key.page", "Page")
  end
  keys[#keys + 1] = "F9 " .. tr("desk.key.menus", "Menus")
  keys[#keys + 1] = "F10 " .. tr("home.key.quit", "Quit")

  -- Leading space, like the F-key legend it replaces: the output row is
  -- text on the background, not a bar, and butting it against column 1
  -- makes it read as chrome.
  local s = " " .. lead
  local spanS, spanE = nil, nil
  for _, k in ipairs(keys) do
    local cand = s .. " \194\183 " .. k
    -- COLUMNS, not bytes. The separator is a two-byte middot and the
    -- lead holds an em dash, so a byte test drops keys that would have
    -- fitted — which on a 50-column T1 meant the legend lost every key
    -- it had to say.
    if uwidth(cand) > S.W - 2 then break end
    -- The flip legend is a click target, not just prose (the design's
    -- "click the screen's F2 legend").
    if k == flip then
      spanS = uwidth(s) + 4
      spanE = spanS + uwidth(k) - 1
    end
    s = cand
  end
  if tab.dropped and tab.dropped > 0 then
    local cand = s .. tr("home.more", "   (+%d more via the prompt)", tab.dropped)
    if uwidth(cand) <= S.W - 2 then s = cand end
  end
  return ufit(s, S.W - 1), spanS, spanE
end

-- ============================================================
-- Activation
-- ============================================================

--- Activate tile `idx`. deps = { exec = fn(cmdline) }.
--- Returns (drawLevel[, result]); result "exit" propagates a logout.
--- NOTE the difference from the split Desktop: there is no "land on the
--- Shell tab first" step, because there is no other tab to land on. A
--- command's output routes to the same output region that is already on
--- screen, which is the whole reason the merge is worth doing.
function M.activate(S, tab, idx, deps)
  local d = desktopMod()
  if not d then return 0 end
  if d.resolveApp(tab.apps, idx).type == "tab" then
    -- The Files builtin (split mode only): flip the view rather than
    -- hunting for a Shell tab.
    M.setView(S, "files", tab)
    return 3
  end
  --! The Desktop's own, not a copy. The copy pushed tos_logout and nothing
  --! else: the Log Out tile neither asked about unsaved work nor dropped a
  --! sudo in force. (test_leaving_unsaved.lua)
  return d.activate(S, tab, idx, deps)
end

-- ============================================================
-- Arranging (deskedit.lua)
-- ============================================================

--- The tab the tiles are on: the Desktop tab of split mode, or Home.
function M.deskTab(S)
  local tab = S.tabs and S.tabs[S.activeTab]
  if tab and tab.type == "desktop" then return tab end
  if M.enabled(S) then return homeTab(S) end
  for _, t in ipairs(S.tabs or {}) do if t.type == "desktop" then return t end end
end

local function arranger(S)
  local ok, mod = false, nil
  if desktopMod() then ok, mod = pcall(require, "shell.panels.deskedit") end
  if ok then return mod end
  S.lastOut = { "The Desktop cannot be changed now: " .. tostring(mod or "there is no memory left for it"),
                (S.T or {}).error }
end
local function giveBack()
  for _, name in ipairs({ "deskedit", "deskmodel", "form" }) do
    package.loaded["shell.panels." .. name] = nil
  end
end

--- Do one thing to the Desktop: "menu", "move", "new", "hide", "edit",
--- "hidden", "show:help", "reset"... (deskedit.lua's verbs). A menu entry
--- does one with the action "desk:<verb>". Returns (drawLevel[, result]).
--- The file that does it is given back at once, unless a tile is carried.
function M.act(S, verb, deps, tab)
  tab = tab or M.deskTab(S)
  local mod = arranger(S)
  if not mod then return 3 end
  local level, result = mod.run(S, tab, verb, deps)
  S._overMenu = nil
  if not (tab and tab.carry) then giveBack() end
  return level, result
end

--- `run` with what it leaves open ("edit {File}") asked for, or nil when the
--- person left the question.
function M.fill(S, name, run)
  local mod = arranger(S)
  local cmd = mod and mod.fill(S, name, run)
  giveBack()
  return cmd
end

-- ============================================================
-- Input
-- ============================================================

-- Alt+digit, as OC delivers it. A bare digit arrives with its character
-- (49..57) AND its scancode (2..10); hold a modifier and the character
-- is suppressed while the scancode still arrives. That is the whole
-- discriminator, and it has to exist because on Home the bare digits
-- belong to the PROMPT — every printable key does. Ctrl+digit lands here
-- too, which is fine: both mean "the digit was a command, not text".
local DIGIT_CODE_BASE = 1   -- scancode 2 == "1" … scancode 10 == "9"
local function altDigit(ch, co)
  if type(co) ~= "number" or co < 2 or co > 10 then return nil end
  if ch ~= nil and ch ~= 0 then return nil end
  return co - DIGIT_CODE_BASE
end
M._altDigit = altDigit

--- Keyboard for the TILES view. Returns (drawLevel[, result]), or nil
--- when the key isn't ours — the caller then hands it to the prompt,
--- which is where anything printable belongs.
function M.handleKey(S, tab, ch, co, deps)
  local apps = M.apps(S, tab)
  local d, f = desktopMod(), M.field(S)
  if not d then return nil end

  -- Enter activates the SELECTION only when the prompt is empty; with a
  -- command on the line Enter runs it. Same rule the file browser has
  -- always used, so the merge adds no new one.
  if co == 28 and (S.cmdline == "" or S.cmdline == nil) then
    return M.activate(S, tab, tab.sel or 1, deps)
  end

  local n = altDigit(ch, co)
  if n then
    local _, _, pageStart = M.pageOf(S, tab)
    local i = d.atPlace(tab, pageStart + n)
    if i then
      tab.sel = i
      return M.activate(S, tab, i, deps)
    end
    return 0
  end
  if d.verbFor(co) then return M.act(S, d.verbFor(co), deps, tab) end   -- F3, F6-F8

  -- Home and End are the prompt's while there is something on it.
  if (co == 199 or co == 207) and S.cmdline ~= "" and S.cmdline ~= nil then return nil end
  local to = d.step(tab, co, f.cols, f.per)
  if not to then return nil end
  if to == tab.sel then return 0 end
  tab.sel = to
  -- What the last change had to say gives the row back to the legend.
  if S._deskSaid and S.lastOut == S._deskSaid then S.lastOut = nil end
  return 3
end

--- Mouse click inside the tiles region, the band rail, or the legend.
function M.handleClick(S, tab, ev, deps)
  local d = desktopMod()
  if not d then return 0 end
  local _, _, _, pp = M.pageOf(S, tab)

  -- Band rail: the ‹ › markers page.
  local band = S._homeBand
  if band and ev.y == band.row then
    local co = ev.x == band.prev and 201 or ev.x == band.next and 209
    if not co then return 0 end
    tab.sel = d.step(tab, co, M.field(S).cols, pp)
    return 3
  end

  local verb = M.hitKey(S, ev.x, ev.y)      -- the words "F6 Move" do what F6 does
  if verb and ev.button ~= 1 then return M.act(S, verb, deps, tab) end
  if ev.y < S.TILE_TOP or ev.y >= S.TILE_TOP + S.TILE_H then return 0 end
  return d.handleClick(S, tab, ev, deps)
end

--- What desktop.lua does with the button held ("drag") and let go
--- ("release") after a press on a tile.
function M.pointer(S, what, tab, ev, deps)
  local d = desktopMod()
  if not d then return 0 end
  return d[what](S, tab, ev, deps)
end

--- Mouse scroll: move the selection, like Left and Right.
function M.handleScroll(S, tab, ev)
  M.apps(S, tab)
  local d = desktopMod()
  return d and d.handleScroll(S, tab, ev) or 0
end

return M
