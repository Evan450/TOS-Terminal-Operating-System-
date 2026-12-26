-- SPDX-License-Identifier: GPL-3.0-or-later
-- Copyright (C) 2026 Discover! Interactive
-- ╔══════════════════════════════════════════════════════════╗
-- ║  TOS Shell - how a person arranged their Desktop         ║
-- ║                                                          ║
-- ║  ~/.desktop.cfg, or /etc/desktop.cfg for whoever has     ║
-- ║  none of their own (an admin's layout for new users):    ║
-- ║                                                          ║
-- ║    version = 1                                           ║
-- ║    grid    = { 5, 3 }   the columns and rows it was      ║
-- ║                         arranged on                      ║
-- ║    tiles   = { { id = "mail", at = 7 },                  ║
-- ║                { id = "chat", hidden = true },           ║
-- ║                { id = "help", name = "?", sign = "H" },  ║
-- ║                { id = "sc:1", name = "Edit", sign = "E", ║
-- ║                  run = "edit {File}", at = 2 } }         ║
-- ║                                                          ║
-- ║  An entry with `run` is a shortcut the person made, any  ║
-- ║  other says something about a tile that is there anyway. ║
-- ║  `at` counts the places row by row, on through the       ║
-- ║  pages. A tile without one takes the first free place,   ║
-- ║  so a new package shows up and moves nothing. On another ║
-- ║  grid, and in the list of a tier-1 screen, the order     ║
-- ║  holds and the empty places go.                          ║
-- ║                                                          ║
-- ║  Loaded only where there is such a file, or to make one. ║
-- ║  Everything but read/write/change is pure.               ║
-- ╚══════════════════════════════════════════════════════════╝

local tc = require("shell.panels.textcol")

local M = {}

M.VERSION  = 1
M.FILE     = ".desktop.cfg"
M.SYSTEM   = "/etc/desktop.cfg"
M.NAME_MAX = 24
M.RUN_MAX  = 200
M.PLACES   = 240          -- the last place a tile can have
M.SHORTCUTS = 32
M.PLAIN    = "◆"          -- a shortcut nobody gave a sign
-- What the form offers. Any other single character can be typed.
M.SIGNS = { "◆", "●", "■", "▲", "►", "○", "□", "♦", "♥", "♠", "♣", "♪", "☼", "☺",
            "⌂", "§", "¶", "≡", "▓", "»", "@", "#", "$", "%", "&", "*", "+", "!", "?" }
local ENTRIES, KEPT, BYTES = 128, 96, 8192   -- read, kept past a move, the whole file

-- ── What a file may say ────────────────────────────────────────
--! The file can come from a floppy, and it is decoded, never run. Each field
--! is checked by itself: one that is no good is dropped and the rest holds.

local function text(v, max)
  if type(v) ~= "string" or #v > max * 4 then return nil end
  v = v:match("^%s*(.-)%s*$")
  if v == "" or v:find("%c") or tc.cells(v) > max then return nil end
  return v
end
local function whole(v, max)
  if type(v) == "number" and v >= 1 and v <= max and v == math.floor(v) then return math.floor(v) end
end

--- A decoded file (or anything at all) as a layout that can be used.
--- `newer` is set when a later TOS wrote it: it is shown as far as it is
--- understood, and not written over.
function M.clean(raw)
  raw = type(raw) == "table" and raw or {}
  local cfg = { tiles = {}, newer = type(raw.version) == "number" and raw.version > M.VERSION or nil }
  local g = type(raw.grid) == "table" and raw.grid or {}
  local cols, rows = whole(g[1], 40), whole(g[2], 40)
  if cols and rows then cfg.grid = { cols, rows } end
  local seen, last = {}, 0
  local list = type(raw.tiles) == "table" and raw.tiles or {}
  for i = 1, math.min(#list, ENTRIES) do
    local r = list[i]
    if type(r) == "table" then
      local id = text(r.id, 64)
      local n = id and tonumber(id:match("^sc:(%d+)$"))
      local e = { id = id, at = whole(r.at, M.PLACES), name = text(r.name, M.NAME_MAX),
                  sign = text(r.sign, 1), hidden = r.hidden == true or nil }
      -- Only a shortcut runs something: nobody's file makes Settings do it.
      if n or not id then
        e.run = text(r.run, M.RUN_MAX)
        if not (e.run and e.name) then e = nil end
      end
      if n and n > last then last = n end
      if e and not (id and seen[id]) then
        if id then seen[id] = true end
        cfg.tiles[#cfg.tiles + 1] = e
      end
    end
  end
  for _, e in ipairs(cfg.tiles) do        -- one written by hand, with no id
    if not e.id then last = last + 1; e.id = "sc:" .. last end
  end
  return cfg
end

--- The file's text. One tile to a line, for whoever reads it.
function M.encode(cfg)
  local compact = require("kernel.serialize").compact
  local out = { "return {\n  version = " .. M.VERSION .. "," }
  if cfg.grid then out[#out + 1] = string.format("  grid = { %d, %d },", cfg.grid[1], cfg.grid[2]) end
  out[#out + 1] = "  tiles = {"
  for _, e in ipairs(cfg.tiles) do out[#out + 1] = "    " .. compact(e) .. "," end
  out[#out + 1] = "  },\n}\n"
  return table.concat(out, "\n")
end

-- ── Places ─────────────────────────────────────────────────────

--- `apps` (desktop.lua's buildApps, in the shipped order) and the person's
--- shortcuts, put where the layout says. `grid` is { cols, rows } of this
--- screen, nil for a list. Returns the tiles to show in the order of their
--- places, each with `at` (its place here) and `place` (its place on the grid
--- it was arranged on); and the hidden ones.
---
--- Two for one place: the first in the file has it, the other goes where a
--- tile nobody placed goes. One whose app is gone keeps its line, and gets
--- its place back when the app is.
function M.arrange(cfg, apps, grid)
  local entry, rank, all = {}, {}, {}
  for i, e in ipairs(cfg.tiles) do entry[e.id] = e; rank[e] = i end
  local function shortcuts()
    for _, e in ipairs(cfg.tiles) do
      if e.run then
        all[#all + 1] = { id = e.id, label = e.name, glyph = M.PLAIN, cmd = e.run, hint = e.run, shortcut = true }
      end
    end
  end
  local done = false
  for _, a in ipairs(apps) do              -- before the packages, like ~/.launcher.cfg's
    if a.pkg and not done then done = true; shortcuts() end
    all[#all + 1] = a
  end
  if not done then shortcuts() end

  local hidden, wanted, free, place, last = {}, {}, {}, {}, 0
  for _, a in ipairs(all) do
    local e = entry[a.id]
    a.was, a.sign0 = a.was or a.label, a.sign0 or a.glyph
    a.label, a.glyph = e and e.name or a.was, e and e.sign or a.sign0
    if e and e.hidden then hidden[#hidden + 1] = a
    elseif e and e.at then wanted[#wanted + 1] = { a, e.at, rank[e] }
    else free[#free + 1] = a end
  end
  table.sort(wanted, function(x, y)
    if x[2] ~= y[2] then return x[2] < y[2] end
    return x[3] < y[3]
  end)
  local bumped = 0
  for _, w in ipairs(wanted) do
    if place[w[2]] then bumped = bumped + 1; table.insert(free, bumped, w[1])
    else place[w[2]] = w[1]; last = math.max(last, w[2]) end
  end
  local p = 1
  for _, a in ipairs(free) do
    while place[p] do p = p + 1 end
    place[p] = a
    last = math.max(last, p)
  end

  local same = grid and cfg.grid and grid[1] == cfg.grid[1] and grid[2] == cfg.grid[2]
  local shown = {}
  for i = 1, last do
    local a = place[i]
    if a then
      shown[#shown + 1] = a
      a.place, a.at = i, same and i or #shown
    end
  end
  return shown, hidden
end

-- ── Changing it ────────────────────────────────────────────────
-- Each takes the layout as it was read just now and answers what was done,
-- or nil and a reason for whoever asked.

local function entryOf(cfg, id)
  for i, e in ipairs(cfg.tiles) do if e.id == id then return e, i end end
end
M.entry = entryOf
local function entryFor(cfg, id)
  local e = entryOf(cfg, id)
  if not e then e = { id = id }; cfg.tiles[#cfg.tiles + 1] = e end
  return e
end

--- Put tile `id` at place `to`. A tile that is there changes places with it;
--- in a list the ones between move along by one. Every tile on the screen
--- keeps the place it was seen at from then on, so nothing else moves.
--- Returns the tile, the place, and the one it changed places with.
function M.move(cfg, apps, grid, id, to)
  local shown = M.arrange(cfg, apps, grid)
  local from
  for i, a in ipairs(shown) do if a.id == id then from = i end end
  if not from then return nil, "that tile is not on the Desktop" end
  local me, other = shown[from], nil
  local taken = {}
  if grid then
    if not whole(to, M.PLACES) then return nil, "a place is a number from 1 to " .. M.PLACES end
    local mine = me.at
    for _, a in ipairs(shown) do
      local p = a.at
      if a == me then p = to elseif p == to then p = mine; other = a end
      entryFor(cfg, a.id).at = p
      taken[p] = a.id
    end
    cfg.grid = { grid[1], grid[2] }
  else
    -- A list has no empty places. The tiles trade the ones they have, so a
    -- gap left on a bigger screen is still there on it.
    local places = {}
    for i, a in ipairs(shown) do places[i] = a.place end
    to = math.floor(math.max(1, math.min(#shown, to)))
    table.insert(shown, to, table.remove(shown, from))
    for i, a in ipairs(shown) do
      entryFor(cfg, a.id).at = places[i]
      taken[places[i]] = a.id
    end
  end
  -- What is hidden, or gone for now, has no claim on a place somebody has.
  for _, e in ipairs(cfg.tiles) do
    if e.at and taken[e.at] and taken[e.at] ~= e.id then e.at = nil end
  end
  M.tidy(cfg, shown)
  return me, to, other
end

--- Drop the lines that say nothing and, when it is known what is `shown` and
--- there are too many, the oldest ones about a tile that is not there.
function M.tidy(cfg, shown)
  for i = #cfg.tiles, 1, -1 do
    local e = cfg.tiles[i]
    if not (e.at or e.name or e.sign or e.hidden) then table.remove(cfg.tiles, i) end
  end
  if not shown then return end
  local here = {}
  for _, a in ipairs(shown) do here[a.id] = true end
  local i, over = 1, #cfg.tiles - KEPT
  while over > 0 and cfg.tiles[i] do
    local e = cfg.tiles[i]
    if e.run or here[e.id] then i = i + 1 else table.remove(cfg.tiles, i); over = over - 1 end
  end
end

function M.hide(cfg, id) entryFor(cfg, id).hidden = true; return true end
function M.show(cfg, id)
  local e = entryOf(cfg, id)
  if not (e and e.hidden) then return nil, "that tile is not hidden" end
  e.hidden = nil
  M.tidy(cfg)
  return true
end

--- What a person typed for a name, a sign and a command, ready to keep; or
--- nil, the reason, and which of the three it is about. An empty name or sign
--- is nil: the tile's own.
function M.check(name, sign, run, shortcut)
  local n, s, r = text(name, M.NAME_MAX), text(sign, 1), text(run, M.RUN_MAX)
  if not n and tostring(name or ""):find("%S") then
    return nil, "a name is up to " .. M.NAME_MAX .. " characters", 1
  end
  if not s and tostring(sign or ""):find("%S") then return nil, "a sign is one character", 3 end
  if shortcut then
    if not n then return nil, "it needs a name", 1 end
    if not r then
      return nil, tostring(run or ""):find("%S") and "a command is up to " .. M.RUN_MAX .. " characters"
        or "it needs a command to run", 2
    end
  end
  return { name = n, sign = s, run = r }
end

--- Is there another shortcut of that name? By name is how `desktop` finds one.
local function namesake(cfg, name, id)
  for _, e in ipairs(cfg.tiles) do
    if e.run and e.id ~= id and e.name:lower() == name:lower() then return true end
  end
end
--- An id nobody has, and how many shortcuts there are.
local function newId(cfg)
  local n, last = 0, 0
  for _, e in ipairs(cfg.tiles) do
    if e.run then n = n + 1; last = math.max(last, tonumber(e.id:match("%d+$")) or 0) end
  end
  return "sc:" .. (last + 1), n
end

--- A new shortcut. Returns its line.
function M.add(cfg, name, sign, run)
  local v, why, field = M.check(name, sign, run, true)
  if not v then return nil, why, field end
  local id, n = newId(cfg)
  if n >= M.SHORTCUTS then return nil, "there are " .. n .. " shortcuts, which is the most: delete one" end
  if namesake(cfg, v.name) then return nil, "there is a shortcut '" .. v.name .. "' already", 1 end
  v.id = id
  cfg.tiles[#cfg.tiles + 1] = v
  return v
end

--- A tile's name and sign, and a shortcut's command. What is empty goes back
--- to the tile's own.
function M.edit(cfg, id, name, sign, run)
  local e = entryOf(cfg, id)
  local shortcut = id:find("^sc:") ~= nil
  if shortcut and not e then return nil, "that shortcut is gone" end
  local v, why, field = M.check(name, sign, run or shortcut and e.run, shortcut)
  if not v then return nil, why, field end
  if shortcut and namesake(cfg, v.name, id) then
    return nil, "there is a shortcut '" .. v.name .. "' already", 1
  end
  e = entryFor(cfg, id)
  e.name, e.sign = v.name, v.sign
  if shortcut then e.run = v.run end
  M.tidy(cfg)
  return true
end

function M.remove(cfg, id)
  local e, i = entryOf(cfg, id)
  if not (e and e.run) then return nil, "only a shortcut can be deleted: hide this one" end
  table.remove(cfg.tiles, i)
  return e
end

--- The tile a person means: its name, else its id, else its place, else the
--- only name that begins so. Or nil and why.
function M.find(list, what)
  local want = tostring(what or ""):lower()
  if want == "" then return nil, "which tile?" end
  local function by(match)
    local hit, n = nil, 0
    for _, a in ipairs(list) do if match(a) then hit = hit or a; n = n + 1 end end
    return hit, n
  end
  local hit, n = by(function(a) return a.label:lower() == want end)
  if n == 0 then hit, n = by(function(a) return a.id:lower() == want or a.was:lower() == want end) end
  if n == 0 and tonumber(want) then hit, n = by(function(a) return a.at == tonumber(want) end) end
  if n == 0 then hit, n = by(function(a) return a.label:lower():sub(1, #want) == want end) end
  if n == 1 then return hit end
  if n == 0 then return nil, "there is no tile '" .. tostring(what) .. "'" end
  return nil, n .. " tiles go by '" .. tostring(what) .. "': give its number"
end

--- A name for a command nobody named: its beginning, whole words of it.
function M.nameFor(run)
  local s = tc.slice(run, 1, M.NAME_MAX)
  if s ~= run then s = s:match("^(.+)%s%S*$") or s end
  return s
end

--- The last line of `history` that was not about the Desktop itself.
function M.lastCommand(history)
  for i = #(history or {}), 1, -1 do
    local line = history[i]:match("^%s*(.-)%s*$")
    if line ~= "" and line:match("^%S+") ~= "desktop" then return line end
  end
end

-- ── Questions ──────────────────────────────────────────────────
-- "edit {File}" asks for File when it is opened. ${NAME} is the environment,
-- and \{ is a brace, as the shell reads it.

local function questionAt(run, i)
  if run:byte(i) ~= 123 or (i > 1 and run:byte(i - 1) == 36) then return nil end
  if #run:sub(1, i - 1):match("\\*$") % 2 == 1 then return nil end
  local close = run:find("}", i, true)
  local q = close and run:sub(i + 1, close - 1)
  return q and q:find("%S") and not q:find("{", 1, true) and q or nil
end

--- What to ask before running `run`, each once, in order.
function M.questions(run)
  local list, seen, i = {}, {}, 1
  while true do
    i = run:find("{", i, true)
    if not i then return list end
    local q = questionAt(run, i)
    if q and not seen[q] then seen[q] = true; list[#list + 1] = q end
    i = i + 1
  end
end

--- A name as one word of a shortcut's line, with no question in it.
--! A tile made from the file plan{v2}.txt asked for "v2".
--! (test_desktop_arrange.lua)
function M.word(name, quoteWord)
  if not name:find("{", 1, true) then return quoteWord(name) end
  return '"' .. name:gsub('[\\"${]', "\\%0") .. '"'
end

--- `run` with the answers in it. Each stays one word, whatever is in it, and
--- inside quotes too: "say {Text}" closes them, puts it in and opens them.
function M.fill(run, answers, quoteWord)
  local out, i, quote = {}, 1, nil
  while i <= #run do
    local q = questionAt(run, i)
    if q and answers[q] then
      out[#out + 1] = (quote or "") .. quoteWord(answers[q]) .. (quote or "")
      i = i + #q + 2
    else
      local c = run:sub(i, i)
      if c == quote then quote = nil
      elseif not quote and (c == "'" or c == '"') then quote = c
      elseif quote ~= "'" and c == "\\" then c = run:sub(i, i + 1) end
      out[#out + 1] = c
      i = i + #c
    end
  end
  return table.concat(out)
end

-- ── The file ───────────────────────────────────────────────────

--- The layout in force: the person's own, else the machine's. `why` when
--- there is one that cannot be used; the tiles are then as shipped.
function M.read(S)
  local helpers = require("shell.panels.helpers")
  local path = helpers.homeOf(S) .. "/" .. M.FILE
  -- A guest's folder is everybody's: what lies there is nobody's own layout.
  if helpers.liveTier(S) < 1 or not S.F.exists(path) then path = M.SYSTEM end
  local raw, why
  local okS, size = pcall(function() return S.F.exists(path) and S.F.size(path) end)
  if okS and size and size > BYTES then why = "it is over 8 KB"
  else raw, why = helpers.loadOwnList(S, path) end
  local cfg = M.clean(raw)
  if cfg.newer then why = "a newer TOS wrote it" end
  -- The machine's that cannot be read is no layout, and must not stand in the
  -- way of somebody's own.
  return cfg, why and path ~= M.SYSTEM and path .. ": " .. why or nil, path
end

--- Keep it: whole or not at all, so a full disk leaves the old one.
function M.write(S, cfg)
  local helpers = require("shell.panels.helpers")
  if helpers.liveTier(S) < 1 then return nil, "a guest has no folder to keep it in" end
  local data = M.encode(cfg)
  if #data > BYTES then return nil, "that is more than ~/" .. M.FILE .. " can hold (8 KB): delete a shortcut" end
  local ok, why = S.F.writeFileAtomic(helpers.homeOf(S) .. "/" .. M.FILE, data)
  if not ok then return nil, "not saved: " .. tostring(why or "the write was refused") end
  return true
end

--- Read it as it is on the disk now, let `fn(cfg)` change it, and keep it.
--! Never from what this screen read earlier: the same person at another seat
--! may have saved since, and one of the two changes would be gone.
--! (test_desktop_arrange.lua)
function M.change(S, fn)
  local cfg, why = M.read(S)
  if why then return nil, why .. ". 'desktop reset' starts it over" end
  local r = table.pack(fn(cfg))
  if not r[1] then return nil, r[2], r[3] end
  local ok, werr = M.write(S, cfg)
  if not ok then return nil, werr end
  return table.unpack(r, 1, r.n)
end

--- `cfg` is what everybody starts with who has arranged nothing; nil takes it
--- away. The write is refused to who may not (securefs), and says why.
function M.publish(S, cfg)
  local ok, why
  if cfg then ok, why = S.F.writeFileAtomic(M.SYSTEM, M.encode(cfg))
  elseif not S.F.exists(M.SYSTEM) then return nil, "there is no " .. M.SYSTEM
  else ok, why = S.F.remove(M.SYSTEM) end
  if ok then return true end
  return nil, "not saved: " .. tostring(why or "the write was refused")
end

--- The person's own layout goes, and the machine's or the shipped one is back.
--- `keep`: their shortcuts stay, and stand where a new one would.
function M.reset(S, keep)
  local helpers = require("shell.panels.helpers")
  if helpers.liveTier(S) < 1 then return nil, "a guest has no Desktop of their own" end
  local path = helpers.homeOf(S) .. "/" .. M.FILE
  if not S.F.exists(path) then return true end
  if keep then
    local mine = M.read(S)
    local cfg = M.clean(S.F.exists(M.SYSTEM) and helpers.loadOwnList(S, M.SYSTEM) or nil)
    local some = false
    for _, e in ipairs(mine.tiles) do
      if e.run and not namesake(cfg, e.name) then
        some = true
        cfg.tiles[#cfg.tiles + 1] = { id = newId(cfg), name = e.name, sign = e.sign, run = e.run }
      end
    end
    if some then return M.write(S, cfg) end
  end
  local ok, why = S.F.remove(path)
  if not ok then return nil, "not reset: " .. tostring(why or "the file cannot be removed") end
  return true
end

return M
