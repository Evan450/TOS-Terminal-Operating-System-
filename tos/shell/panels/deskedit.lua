-- SPDX-License-Identifier: GPL-3.0-or-later
-- Copyright (C) 2026 Discover! Interactive
-- ╔══════════════════════════════════════════════════════════╗
-- ║  TOS Shell - arranging the Desktop on the screen         ║
-- ║                                                          ║
-- ║  What a tile's menu, the Desktop menu, F3 and F6-F8 and  ║
-- ║  the mouse do: carry a tile to another place, hide it,   ║
-- ║  give it a name and a sign, make shortcuts and bring     ║
-- ║  the shipped layout back. The rules are deskmodel.lua's, ║
-- ║  the `desktop` command (desktopcmd.lua) does the same,   ║
-- ║  and every change says how it is typed.                  ║
-- ║                                                          ║
-- ║  home.lua's `act` loads this file and gives it back as   ║
-- ║  soon as nothing is carried.                             ║
-- ╚══════════════════════════════════════════════════════════╝

local desk    = require("shell.panels.desktop")
local dialogs = require("shell.panels.dialogs")
local helpers = require("shell.panels.helpers")
local model   = require("shell.panels.deskmodel")
local tc      = require("shell.panels.textcol")
local ui      = require("shell.panels.ui")

local M = {}

local function tr(key, default, ...)
  local ok, i18n = pcall(require, "kernel.i18n")
  if ok and i18n and i18n.t then return i18n.t(key, default, ...) end
  return select("#", ...) > 0 and string.format(default, ...) or default
end

--- What was done, or why it was not. The legend comes back with the next move.
local function say(S, tab, text, color)
  S.lastOut = { text, color or S.T.highlight }
  S.outLines = nil
  S._deskSaid = S.lastOut
  if tab and tab.type == "desktop" then tab.flash = text end   -- it has no such row
end
local function refuse(S, tab, why)
  why = tostring(why)
  say(S, tab, why:sub(1, 1):upper() .. why:sub(2), S.T.error)
  return 3
end
--- "text  ·  desktop hide Mail": what was done, and how to type it.
local function done(S, tab, text, cmd)
  say(S, tab, text .. "  \194\183  desktop " .. cmd)
  return 3
end

--- Before a box goes up: the menu it was chosen from comes off the screen.
local function clear(S)
  if S._overMenu and S.drawAll then S.drawAll() end
  S._overMenu = nil
end
local function ask(S, opts)
  clear(S)
  return require("shell.panels.form").ask(S, opts)
end
local function choose(S, opts)
  clear(S)
  return dialogs.dialog(S, opts)
end

local function reload(S, tab, id)
  if not tab then return end
  if tab.type == "desktop" then desk.refresh(S, tab)
  else require("shell.panels.home").refresh(S, tab) end
  if id then desk.select(tab, id) end
end

--- The place a tile stands at now.
local function placeOf(tab, id)
  for _, a in ipairs(tab and tab.apps or {}) do if a.id == id then return a.at end end
end

-- ── Carrying a tile ────────────────────────────────────────────
-- tab.carry = { id, name, from, to }: the places are the ones on this screen.
-- What is drawn is what dropping it here would give.

local function start(S, tab, app, to)
  S.lastOut, S.outLines = nil, nil
  tab.carry = { id = app.id, name = app.label, from = app.at, to = to or app.at }
  return 3
end

--- The last place it can go to: one page past the last tile, or the list's end.
local function lastPlace(tab, f)
  local apps = tab.apps
  if f.list then return #apps end
  local last = #apps > 0 and apps[#apps].at or 0
  return math.min(model.PLACES, (math.ceil(last / f.per) + 1) * f.per)
end

--- Who stands where while it is carried: function(place) -> app or nil.
local function preview(tab, f)
  local c, apps, at = tab.carry, tab.apps, {}
  if f.list then
    for i, a in ipairs(apps) do at[i] = a end
    table.insert(at, c.to, table.remove(at, c.from))
  else
    for _, a in ipairs(apps) do at[a.at] = a end
    at[c.to], at[c.from] = at[c.from], at[c.to]
  end
  return at
end

function M.drawField(S, tab, f)
  local _, _, first = desk.page(tab, f.per)
  local at = preview(tab, f)
  for slot = 1, f.per do
    local place = first + slot
    local app = at[place]
    if app then desk.drawOne(S, f, slot, app, place == tab.carry.to, place == tab.carry.to)
    elseif not f.list and place <= model.PLACES then
      -- An empty place shows its number, which is what the command takes.
      local r = ui.tileRect(f.g, slot)
      S.D.set(r.x + math.floor(r.w / 2) - (place > 9 and 1 or 0), r.y + math.floor(r.h / 2),
        tostring(place), S.T.dim or S.T.fg, S.T.bg)
    end
  end
end

--- The row under the tiles while one is carried.
function M.legend(S, tab)
  local c, dot = tab.carry, " \194\183 "
  local quit = require("shell.keys").quitHint(S.who)
  local keys = dot .. tr("desk.key.put", "Enter Drop it") .. dot .. quit .. " " .. tr("desk.key.cancel", "Cancel")
  local s = " " .. tr("desk.moving", "Moving %s to %d", c.name, c.to)
  local over = tc.cells(s .. keys) - (S.W - 1)            -- those two keys are there, whatever the name
  if over > 0 then
    s = " " .. tr("desk.moving", "Moving %s to %d", tc.slice(c.name, 1, math.max(3, tc.cells(c.name) - over)), c.to)
  end
  s = s .. keys
  for _, part in ipairs({ tr("desk.key.arrows", "Arrows Move"), tr("desk.key.page", "PgDn Page"),
                          tr("desk.key.digit", "1-9 Place") }) do
    if tc.cells(s .. dot .. part) > S.W - 1 then break end
    s = s .. dot .. part
  end
  return s
end

local function put(S, tab)
  local c = tab.carry
  tab.carry = nil
  if c.to == c.from then return 3 end
  local shape = desk.shape(S, tab)
  local tile, to, other = model.change(S, function(cfg) return model.move(cfg, tab.base, shape, c.id, c.to) end)
  if not tile then
    reload(S, tab, c.id)
    return refuse(S, tab, to)
  end
  reload(S, tab, c.id)
  return done(S, tab, other and shape and tr("desk.swapped", "%s and %s changed places", c.name, other.label)
    or tr("desk.moved", "%s is at %d now", c.name, to), "move " .. helpers.quoteWord(c.name) .. " " .. to)
end

local function flip(tab, f, dir)
  local c = tab.carry
  c.to = math.max(1, math.min(lastPlace(tab, f), c.to + dir * f.per))
end

--- A key while a tile is carried. All of them are the mode's.
function M.key(S, tab, ch, co)
  local c, f = tab.carry, desk.field(S, tab)
  local by = ({ [203] = -1, [205] = 1, [200] = -f.cols, [208] = f.cols, [201] = -f.per, [209] = f.per })[co]
  local to
  if co == 28 or ch == 32 or co == 64 then return put(S, tab)          -- Enter, Space, F6 again
  elseif by then
    to = c.to + by
    local last = lastPlace(tab, f)
    if to < 1 or to > last then to = (f.list or co == 201 or co == 209) and math.max(1, math.min(last, to)) or c.to end
  elseif co == 199 then to = 1
  elseif co == 207 then to = f.list and #tab.apps or tab.apps[#tab.apps].at
  elseif ch and ch >= 49 and ch <= 57 or co and co >= 2 and co <= 10 then   -- a digit, Alt or not
    local _, _, first = desk.page(tab, f.per)
    to = math.min(first + (ch and ch >= 49 and ch <= 57 and ch - 48 or co - 1), lastPlace(tab, f))
  elseif require("shell.keys").isQuit(ch, co, false, S.who) then
    tab.carry = nil
    return 3
  end
  if not to or to == c.to then return 0 end
  c.to = to
  return 3
end

-- ── The mouse ──────────────────────────────────────────────────

--- The place under the pointer, or nil; and -1 or 1 over the page markers.
local function pointed(S, tab, ev)
  local f = desk.field(S, tab)
  local slot = desk.slotAt(f, ev.x, ev.y)
  local _, _, first = desk.page(tab, f.per)
  local band = tab.type ~= "desktop" and S._homeBand
  local mark = band and ev.y == band.row and (ev.x == band.prev and -1 or ev.x == band.next and 1) or nil
  local place = slot and first + slot
  if place and place > lastPlace(tab, f) then place = nil end
  return place, mark, f
end

--- The pointer moved with the button down: the tile under it goes along.
local function drag(S, tab, ev)
  local place, mark, f = pointed(S, tab, ev)
  local c, d = tab.carry, S._drag
  if not c then
    if not (d and place) or place == d.place then return 0 end
    local app = tab.apps[tab.sel]
    if not (app and app.id == d.id) then return 0 end
    return start(S, tab, app, place)
  end
  if mark ~= c.mark then                 -- once for each time it gets there
    c.mark = mark
    if mark then flip(tab, f, mark); return 3 end
  end
  if not place or place == c.to then return 0 end
  c.to = place
  return 3
end

--- Let go of, or clicked while a key had started it.
local function drop(S, tab, ev)
  local place, mark, f = pointed(S, tab, ev)
  if mark and not S._drag then flip(tab, f, mark); return 3 end
  if not place then tab.carry = nil; return 3 end
  tab.carry.to = place
  return put(S, tab)
end

-- ── Menus on the tiles ─────────────────────────────────────────

local function openMenu(S, items, x, y)
  S.ctxItems, S.ctxSel, S.ctxOpen = items, 1, true
  S.ctxX, S.ctxY = math.max(1, x), math.max(2, y)
  S.menuOpen, S.menuFocused = nil, false
end

local function common(S, tab, items, at)
  items[#items + 1] = { label = "New Shortcut", key = "F7", action = "desk:new" .. (at and ":" .. at or ""),
    cmd = "desktop add NAME COMMAND" }
  items[#items + 1] = { label = "From Last Command", action = "desk:last" .. (at and ":" .. at or ""),
    cmd = "desktop last" }
  if tab.hidden and #tab.hidden > 0 then
    items[#items + 1] = { label = "Hidden Tiles (" .. #tab.hidden .. ")", action = "desk:hidden",
      cmd = "desktop show NAME" }
  end
  items[#items + 1] = { label = "Reset Desktop", action = "desk:reset", cmd = "desktop reset" }
  return items
end

--- The menu of the tile that is selected, at the pointer or beside the tile.
local function tileMenu(S, tab, ev)
  local app = tab.apps[tab.sel]
  if not app then return M.run(S, tab, "empty", { ev = ev }) end
  local name = helpers.quoteWord(app.label)
  local items = {
    { label = "Open", key = "Enter", action = "desk:open", cmd = app.cmd },
    { label = "Move", key = "F6", action = "desk:move", cmd = "desktop move " .. name .. " " .. app.at },
    { label = app.shortcut and "Change" or "Name and Sign", action = "desk:edit",
      cmd = app.shortcut and "desktop set " .. name .. " COMMAND" or "desktop rename " .. name .. " NEW" },
    { label = "Hide", key = "F8", action = "desk:hide:yes", cmd = "desktop hide " .. name },
  }
  if app.shortcut then
    items[#items + 1] = { label = "Delete", action = "desk:delete", cmd = "desktop rm " .. name }
  end
  items[#items + 1] = { sep = true }
  local x, y
  if ev then x, y = ev.x, ev.y
  else
    local f = desk.field(S, tab)
    local _, _, first = desk.page(tab, f.per)
    if f.list then x, y = 12, f.top + app.at - first
    else
      local r = ui.tileRect(f.g, app.at - first)
      x, y = r.x + 2, r.y + 1
    end
  end
  openMenu(S, common(S, tab, items), x, y)
  return 3
end

--- The hidden tiles to choose from, a screenful at a time.
local function hiddenMenu(S, tab, from)
  from = tonumber(from) or 1
  local list = tab.hidden or {}
  if #list == 0 then say(S, tab, tr("desk.nohidden", "No tile is hidden"), S.T.dim); return 3 end
  local items, room = {}, S.H - 6
  if from == 1 and #list > 1 then
    items[1] = { label = "Show all " .. #list, action = "desk:show:*", cmd = "desktop show all" }
  end
  for i = from, math.min(#list, from + room - 1) do
    items[#items + 1] = { label = list[i].label, action = "desk:show:" .. list[i].id,
      cmd = "desktop show " .. helpers.quoteWord(list[i].label) }
  end
  if from + room <= #list then items[#items + 1] = { label = "More...", action = "desk:hidden:" .. from + room } end
  openMenu(S, items, 6, 4)
  return 3
end

-- ── Shortcuts ──────────────────────────────────────────────────


local ASKS = "{File} in the command is asked for when you open it, as edit {File} or ping {Host}."

--- Ask for the three things and keep them. `at`: the place it was asked for on.
local function make(S, tab, name, run, at)
  local e
  local values = ask(S, {
    title = tr("desk.new", "New Shortcut"),
    fields = {
      { label = tr("desk.name", "Name"), value = name, max = model.NAME_MAX },
      { label = tr("desk.command", "Command"), value = run, max = model.RUN_MAX },
      { label = tr("desk.sign", "Sign"), signs = model.SIGNS, own = model.PLAIN },
    },
    note = tr("desk.asks", ASKS),
    buttons = { tr("desk.save", "Save"), tr("desk.key.cancel", "Cancel") },
    check = function(v)
      local why, field
      if v[1] == "" and v[2] ~= "" then v[1] = model.nameFor(v[2]) end
      e, why, field = model.change(S, function(cfg)
        local made, w, fi = model.add(cfg, v[1], v[3], v[2])
        if made and at and tab then
          local put_, w2 = model.move(cfg, tab.base, desk.shape(S, tab), made.id, at)
          if not put_ then return nil, w2 end
        end
        return made, w, fi
      end)
      return e, why, field
    end,
  })
  if not (values and e) then return 3 end
  reload(S, tab, e.id)
  local place = placeOf(tab, e.id)
  local how = "add " .. helpers.quoteWord(e.name) .. " " .. e.run
  return done(S, tab, place and tr("desk.made.at", "%s is on the Desktop, at %d", e.name, place)
    or tr("desk.made", "%s is on the Desktop", e.name), how)
end


--- Name, sign and (a shortcut's) command of the selected tile.
local function edit(S, tab)
  local app = tab.apps[tab.sel]
  if not app then return 0 end
  local sc = app.shortcut
  local fields = { { label = tr("desk.name", "Name"), value = app.label, max = model.NAME_MAX } }
  if sc then fields[2] = { label = tr("desk.command", "Command"), value = app.cmd, max = model.RUN_MAX } end
  local signAt = #fields + 1
  fields[signAt] = { label = tr("desk.sign", "Sign"), signs = model.SIGNS, own = sc and model.PLAIN or app.sign0,
    value = app.glyph ~= app.sign0 and app.glyph or "" }
  local cancel = tr("desk.key.cancel", "Cancel")
  local values, button = ask(S, {
    title = sc and tr("desk.change", "Change Shortcut") or tr("desk.names", "Name and Sign"),
    fields = fields,
    note = sc and tr("desk.asks", ASKS)
      or app.personal and tr("desk.personal", "What it runs is in ~/.launcher.cfg. Empty is its own name again.")
      or tr("desk.own", "Empty is its own again: %s %s", app.sign0, app.was),
    buttons = sc and { tr("desk.save", "Save"), tr("desk.delete", "Delete"), cancel } or { tr("desk.save", "Save"), cancel },
    check = function(v)
      local name = not sc and v[1] == app.was and "" or v[1]
      return model.change(S, function(cfg) return model.edit(cfg, app.id, name, v[signAt], sc and v[2] or nil) end)
    end,
  })
  if not values then return 3 end
  if button == 2 then return M.run(S, tab, "delete") end
  reload(S, tab, app.id)
  local new = tab.apps[tab.sel]
  local was, now = helpers.quoteWord(app.label), helpers.quoteWord(new.label)
  if new.label ~= app.label then return done(S, tab, tr("desk.renamed", "%s is %s now", app.label, new.label), "rename " .. was .. " " .. now)
  elseif new.cmd ~= app.cmd then return done(S, tab, tr("desk.runs", "%s runs %s", new.label, new.cmd), "set " .. now .. " " .. new.cmd)
  elseif new.glyph ~= app.glyph then return done(S, tab, tr("desk.signed", "%s has the sign %s", new.label, new.glyph), "sign " .. now .. " " .. new.glyph) end
  return 3
end

--- Ask what the command of a shortcut leaves open. nil: the person left.
function M.fill(S, name, run)
  local asks = model.questions(run)
  if #asks == 0 then return run end
  local fields = {}
  for i, q in ipairs(asks) do fields[i] = { label = q, max = model.RUN_MAX } end
  local values = ask(S, {
    title = name, fields = fields, note = run,
    buttons = { tr("desk.run", "Run"), tr("desk.key.cancel", "Cancel") },
    check = function(v)
      for i, q in ipairs(asks) do
        if not v[i]:find("%S") then return nil, tr("desk.needs", "%s is needed", q), i end
      end
      return true
    end,
  })
  if not values then return nil end
  local answers = {}
  for i, q in ipairs(asks) do answers[q] = values[i] end
  return model.fill(run, answers, helpers.quoteWord)
end

-- ── One verb at a time ─────────────────────────────────────────
-- deps = { exec = fn(cmdline), ev = the mouse event, path = a file }.
-- Each answers (drawLevel[, result]), as a key handler does.

local V = {}
M.verbs = V

function V.menu(S, tab, _, deps) return tileMenu(S, tab, deps.ev) end
function V.empty(S, tab, at, deps)            -- right-click where no tile is
  local ev = deps.ev or { x = 4, y = 4 }
  openMenu(S, common(S, tab, {}, tonumber(at)), ev.x, ev.y)
  return 3
end
function V.open(S, tab, _, deps) return desk.openTile(S, tab, tab.sel, deps) end
function V.move(S, tab)
  local app = tab.apps[tab.sel]
  return app and start(S, tab, app) or 0
end
function V.key(S, tab, _, deps) return M.key(S, tab, deps.ch, deps.co) end
function V.drag(S, tab, _, deps) return drag(S, tab, deps.ev) end
function V.drop(S, tab, _, deps) return drop(S, tab, deps.ev) end
V.edit = edit

function V.hide(S, tab, sure)
  local app = tab.apps[tab.sel]
  if not app then return 0 end
  if app.shortcut and not sure then
    local pick = choose(S, { title = app.label, message = tr("desk.hideordelete",
      "This is a shortcut of yours. It runs: %s", app.cmd), style = "general",
      buttons = { tr("desk.key.cancel", "Cancel"), tr("desk.hide", "Hide"), tr("desk.delete", "Delete") },
      default = 2, escIndex = 1 })
    if pick == 3 then return V.delete(S, tab)
    elseif pick ~= 2 then return 3 end
  end
  local ok, why = model.change(S, function(cfg) return model.hide(cfg, app.id) end)
  if not ok then return refuse(S, tab, why) end
  reload(S, tab)
  -- What brings it back, not what was just done.
  return done(S, tab, tr("desk.hidden", "%s is hidden. To have it back: F3, Hidden Tiles", app.label),
    "show " .. helpers.quoteWord(app.label))
end

function V.delete(S, tab)
  local app = tab.apps[tab.sel]
  if not app then return 0 end
  local gone, why = model.change(S, function(cfg) return model.remove(cfg, app.id) end)
  if not gone then return refuse(S, tab, why) end
  reload(S, tab)
  return done(S, tab, tr("desk.deleted", "%s is deleted. It ran: %s", gone.name, gone.run),
    "rm " .. helpers.quoteWord(gone.name))
end

function V.hidden(S, tab, from) return hiddenMenu(S, tab, from) end
function V.show(S, tab, id)
  local ok, why
  if id == "*" then
    ok, why = model.change(S, function(cfg)
      for _, a in ipairs(tab.hidden or {}) do model.show(cfg, a.id) end
      return true
    end)
  else ok, why = model.change(S, function(cfg) return model.show(cfg, id) end) end
  if not ok then return refuse(S, tab, why) end
  reload(S, tab, id)
  if id == "*" then return done(S, tab, tr("desk.allshown", "Every tile is shown"), "show all") end
  local app = tab.apps[tab.sel]
  return done(S, tab, tr("desk.shown", "%s is back, at %d", app.label, app.at), "show " .. helpers.quoteWord(app.label))
end

function V.new(S, tab, at)
  local line = (S.cmdline or ""):match("^%s*(.-)%s*$")     -- what stands at the prompt, if anything does
  return make(S, tab, line ~= "" and model.nameFor(line) or "", line, tonumber(at))
end
function V.last(S, tab, at)
  local line = model.lastCommand(S.cmdHistory)
  if not line then
    say(S, tab, tr("desk.nolast", "Nothing was typed at the prompt yet"), S.T.dim)
    return 3
  end
  return make(S, tab, model.nameFor(line), line, tonumber(at))
end
--- The file or folder that is selected in the file list.
function V.file(S, tab)
  local path, f = helpers.selPath(S)
  if not path or not f or f.name == ".." then return refuse(S, tab, "select a file or a folder first") end
  return make(S, tab, tc.slice(f.name, 1, model.NAME_MAX), "open " .. model.word(path, helpers.quoteWord))
end

function V.reset(S, tab)
  local cfg, bad = model.read(S)
  local mine = 0
  for _, e in ipairs(cfg.tiles) do if e.run then mine = mine + 1 end end
  local cancel, all = tr("desk.key.cancel", "Cancel"), tr("desk.reset.all", "Everything")
  local pick = choose(S, {
    title = tr("desk.reset", "Reset Desktop"), style = "warn",
    message = tr("desk.reset.ask", "Every tile goes back to the place, the name and the sign it came with, and the hidden ones come back.")
      .. (mine > 0 and not bad and "\n" .. tr("desk.reset.mine", "Your shortcuts (%d) can stay.", mine) or ""),
    buttons = mine > 0 and not bad and { cancel, tr("desk.reset.keep", "Keep shortcuts"), all }
      or { cancel, tr("desk.reset.yes", "Reset") },
    default = 1, escIndex = 1,
  })
  if pick == 1 then return 3 end
  local keep = mine > 0 and not bad and pick == 2
  local ok, why = model.reset(S, keep)
  if not ok then return refuse(S, tab, why) end
  reload(S, tab)
  return done(S, tab, tr("desk.reset.done", "The Desktop is as it came"), keep and "reset" or "reset all")
end

function V.files(S, tab)
  require("shell.panels.home").setView(S, "files", tab.type ~= "desktop" and tab or nil)
  return 3
end

--- "show:help" does V.show with "help".
function M.run(S, tab, verb, deps)
  local name, arg = verb:match("^(%a+):?(.*)$")
  local fn = V[name]
  if not fn then return 0 end
  return fn(S, tab, arg ~= "" and arg or nil, deps or {})
end

return M
