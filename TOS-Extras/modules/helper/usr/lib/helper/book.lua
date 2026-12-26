-- SPDX-License-Identifier: GPL-3.0-or-later
-- Copyright (C) 2026 Discover! Interactive
-- ╔══════════════════════════════════════════════════════════════╗
-- ║  HELPER - what it offers now, and what it learns from the      ║
-- ║  answer. Loaded for the list and given back with it.           ║
-- ╚══════════════════════════════════════════════════════════════╝

local computer = require("computer")
local helper   = require("helper")
local model    = require("helper.model")

local B = {}

local function fresh() return { weights = {}, never = {}, upto = 0 } end

--- The person's settings. A file from anywhere: decoded as data, and what is
--- not what it should be is left out.
function B.settings(S)
  local out = fresh()
  local text = S.F.readFile(helper.home(S) .. helper.CFG)
  local raw = type(text) == "string" and #text < 16384
    and require("kernel.serialize").decode(text) or nil
  if type(raw) ~= "table" then return out end
  if type(raw.weights) == "table" then
    for name, start in pairs(model.START) do
      local w = raw.weights[name]
      if type(w) == "number" and w == w then out.weights[name] = math.max(start - 4, math.min(start + 4, w)) end
    end
  end
  if type(raw.never) == "table" then
    local n = 0
    for line in pairs(raw.never) do
      if type(line) == "string" and #line <= 400 and n < 100 then out.never[line], n = true, n + 1 end
    end
  end
  if type(raw.upto) == "number" and raw.upto == raw.upto then out.upto = raw.upto end
  return out
end

function B.save(S, cfg)
  return S.F.writeFileAtomic(helper.home(S) .. helper.CFG, require("kernel.serialize").encode({
    weights = cfg.weights, never = cfg.never, upto = cfg.upto }))
end

--- On from the next line, and in every session after this one.
function B.switch(S, on)
  local home = helper.home(S)
  local from, to = home .. helper.OFF, home .. helper.LOG
  if not on then
    from, to = to, from
    -- Both are there: the older of the two is in the way.
    if S.F.exists(from) and S.F.exists(to) then S.F.remove(to) end
  end
  if not S.F.exists(to) then
    local ok, why
    if S.F.exists(from) then ok, why = S.F.rename(from, to)
    else ok, why = S.F.writeFile(to, "") end
    if not ok then return false, why end
  end
  if on then helper.watch(S) else helper.unwatch(S) end
  return true
end

local function rest()
  local ok, p = pcall(require, "kernel.process")
  if ok and p.yieldCooperative then p.yieldCooperative() end
end

--- What it remembers: less of it on a machine that is short of memory.
function B.load(S)
  local need = 160 * 1024
  local roomy = require("kernel.hal").freeMemory(need) >= need
  local h, seen = model.new(), {}
  helper.each(S, roomy and helper.MOST or 8 * 1024, function(l)
    if h.n < model.KEEP * 2 and model.read(h, l) then
      -- One copy of each text, however often it is there.
      local n = h.n
      for _, col in ipairs({ h.line, h.folder, h.spot }) do
        local s = col[n]; seen[s] = seen[s] or s; col[n] = seen[s]
      end
    end
  end)
  return h
end

function B.zone()
  local K = _G._TOS
  local cfg = K and K.getConfig and K.getConfig()
  return tonumber(cfg and cfg.get and cfg.get("timezone")) or 0
end

--- This moment.
function B.now(S)
  local t, g = helper.clock()
  local mine = S._helper or {}
  local prev = mine.prev and computer.uptime() - mine.at < 1200 and mine.prev or nil
  return { t = t or 0, g = g or 0, tz = B.zone(), folder = S.cwd, spot = helper.spot(S),
           prev = prev, start = mine.prev == nil }, t ~= nil
end

--- A remembered line as it is typed here: without the cd when this is that
--- folder already.
function B.here(S, line)
  local where, what = line:match('^cd "([^"]+)" && (.+)$')
  if not where then where, what = line:match("^cd (%S+) && (.+)$") end
  if where and require("shell.panels.helpers").resolvePath(S, where) == S.cwd then return what end
  return line
end

local WHY = {
  clock = "around this time", daytime = "at this time of the world's day",
  folder = "in this folder", spot = "at this place", start = "first thing",
  recent = "lately", often = "often", picked = "you picked it here",
}
function B.why(S, row, now)
  if row.reason == "after" then
    local prev = B.here(S, now.prev or "")
    local tc = require("shell.panels.textcol")
    return "after " .. (tc.cells(prev) > 18 and tc.slice(prev, 1, 17) .. "~" or prev)
  end
  if row.reason == "often" and row.stat.n < 1.5 then return "once before" end
  return WHY[row.reason] or row.reason
end

--- The rows for this moment, best first:
---   { line = <as remembered>, show = <as typed here>, why =, stat = }
--- `most` of the learned ones, after a way on from a command that just failed.
--- Returns rows, settings, now, how many it remembers.
function B.offer(S, most)
  local cfg, h = B.settings(S), B.load(S)
  local now, clock = B.now(S)
  -- What was typed since it last looked. Little of it at a time: each line
  -- is a look over all that came before it.
  if h.n > 0 and clock then
    local from = h.n + 1
    while from > 1 and h.t[from - 1] > cfg.upto and h.n - from < 24 do from = from - 1 end
    if from <= h.n then
      model.catchUp(h, cfg.weights, from, now.tz, rest)
      --! It rests on the way, and `helper never` at another seat of the same
      --! person was undone by the save. (test_helper_session.lua)
      local weights = cfg.weights
      cfg = B.settings(S)
      cfg.weights, cfg.upto = weights, h.t[h.n]
      B.save(S, cfg)
    end
  end
  local all, there = model.look(h, now), require("shell.panels.helpers").resolvePath
  for i = #all, 1, -1 do                       -- not the way to where we are
    local to = all[i].line:match('^cd "([^"]+)"$') or all[i].line:match("^cd (%S+)$")
    if to and there(S, to) == S.cwd then table.remove(all, i) end
  end
  local list, w = model.rank(all, cfg.weights, cfg.never)
  local rows = {}
  local bad = S._helper and S._helper.failed
  if bad and computer.uptime() - bad.at < 300 then
    local word = bad.line:match("^%S+")
    rows[1] = { line = "why", show = "why", why = word .. " just failed" }
    if require("shell.panels.commands").entry(word) then
      rows[2] = { line = "man " .. word, show = "man " .. word, why = "how it is used" }
    end
  end
  for k = 1, math.min(most - #rows, #list) do
    local row = { line = list[k].line, show = B.here(S, list[k].line), stat = list[k],
                  reason = model.reason(list, k, w) }
    row.why = B.why(S, row, now)
    rows[#rows + 1] = row
  end
  return rows, cfg, now, h.n, list
end

--- Row `k` was chosen: it should have stood above those before it, and it was
--- right to stand above the next. Remembers what to run it as, which is as it
--- is typed in this folder: the list may be from another one.
function B.picked(S, rows, k)
  local row = rows[k]
  local mine = S._helper
  if not (row.stat and mine) then return row.show end
  local show = B.here(S, row.line)
  local cfg = B.settings(S)
  for j = 1, math.min(#rows, k + 1) do
    if j ~= k and rows[j].stat then model.prefer(cfg.weights, row.stat, rows[j].stat, 1) end
  end
  B.save(S, cfg)
  mine.picked, mine.whole = show, row.line
  return show
end

--- The remembered line somebody means by `text`: as it is kept, as it is typed
--- here, or as it was typed in another folder. Nil when there is none.
function B.known(S, text)
  local h, here, there = B.load(S), nil, nil
  for i = 1, h.n do
    local line = h.line[i]
    if line == text then return text end
    if B.here(S, line) == text then here = line end
    if line:match("^cd .- && (.+)$") == text then there = line end
  end
  return here or there
end

--- Not now: further down for a day or two, most of all at this hour.
function B.notNow(S, rows, k)
  local row = rows[k]
  if not row.stat then return end
  local cfg = B.settings(S)
  if rows[k + 1] and rows[k + 1].stat then
    model.prefer(cfg.weights, rows[k + 1].stat, row.stat, 0.5)
    B.save(S, cfg)
  end
  return helper.note(S, row.line, "n")
end

--- Never show `line`, or show it again.
function B.never(S, line, on)
  local cfg = B.settings(S)
  cfg.never[line] = on and true or nil
  return B.save(S, cfg)
end

--- A tile of it on the Desktop. Returns the tile's name.
function B.shortcut(S, line)
  local ok, dm = pcall(require, "shell.panels.deskmodel")
  if not ok then return nil, "this system has no Desktop" end
  local tile, why = dm.change(S, function(cfg)
    return dm.add(cfg, dm.nameFor(line:match("^cd .- && (.+)$") or line), nil, line)
  end)
  if not tile then return nil, why end
  for _, t in ipairs(S.tabs or {}) do
    if t.type == "desktop" then require("shell.panels.desktop").refresh(S, t)
    elseif t.type == "shell" and t.view == "tiles" then require("shell.panels.home").refresh(S, t) end
  end
  return tile.name
end

--- Forget one line, or everything it knows about this person.
function B.forget(S, line)
  local home = helper.home(S)
  if line then
    local n = 0
    local h = model.new()
    local ok, why = helper.rewrite(S, helper.MOST * 2, function(l)
      local before = h.n
      if model.read(h, l) and h.line[before + 1] == line then n = n + 1; return false end
      return true
    end)
    if not ok then return nil, why end
    return n
  end
  for _, f in ipairs({ helper.LOG, helper.OFF, helper.CFG }) do
    if S.F.exists(home .. f) then
      local ok, why = S.F.remove(home .. f)
      if ok == false then return nil, why end
    end
  end
  helper.unwatch(S)
  S._helper.prev, S._helper.failed, S._helper = nil, nil, nil
  return true
end

function B.score(S)
  local h = B.load(S)
  return model.trial(h, B.zone(), rest), h.n
end

return B
