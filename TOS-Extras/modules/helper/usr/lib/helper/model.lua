-- SPDX-License-Identifier: GPL-3.0-or-later
-- Copyright (C) 2026 Discover! Interactive
-- ╔══════════════════════════════════════════════════════════════╗
-- ║  HELPER - what it learned, and what it makes of this moment    ║
-- ║                                                                ║
-- ║  Heuristic Empathetic Learning Program for Efficient Routines. ║
-- ║  Pure: a list of remembered commands and a moment go in, a     ║
-- ║  ranking with a reason for every line comes out. No files, no  ║
-- ║  screen, no clock of its own (helper.lua has those).           ║
-- ╚══════════════════════════════════════════════════════════════╝
--
-- Every command remembered speaks for itself again, a little less each day
-- (half as much after 30). From the list, ten numbers are read for each
-- different command: is this the hour it is used, the time of the Minecraft
-- day, does it follow what was just done, is it used in this folder, at this
-- screen (or this place, with a navigation upgrade), at the start of a
-- session, lately, often, was it picked here before, was it turned down. All
-- but the last four are "how many times more than usual", as a logarithm, with
-- a few made-up uses mixed in, so that something done twice has no schedule.
--
-- The score is a weighted sum of the ten, and the weights are what is learned.
-- From a pick, "the person wanted A, and B stood above it" is one step of
-- logistic regression on the difference of the two scores (RankNet's loss,
-- without the network). From a line typed by hand it is a step of logistic
-- regression over the whole list (M.learn). The Windows HELPER this follows
-- was measured against "most used" and "most recent" on 84 made-up days;
-- M.trial does the same here on the person's own.

local M = {}

local exp, log, cos, floor, max, min = math.exp, math.log, math.cos, math.floor, math.max, math.min

M.KEEP     = 400                         -- commands remembered
local TAU  = 30 * 1440 / log(2)          -- minutes; a half-life of 30 days
local FEW  = 3                           -- made-up uses against a schedule from two
local AFTER = 20                         -- minutes in which one thing follows another
local LIMIT = 5

M.FEATURES = { "clock", "daytime", "after", "folder", "spot", "start",
               "recent", "often", "picked", "refused" }
-- Where the weights start: the "heuristic" in the name.
M.START = { clock = 0.7, daytime = 0.3, after = 0.8, folder = 0.6, spot = 0.3, start = 0.6,
            recent = 0.4, often = 1, picked = 0.8, refused = -0.8 }

--- How close two times on a clock face are, 1 at the same minute; 23:50 and
--- 00:10 are neighbours. `kappa` 21 is about an hour each way, 5 about two.
local function near(a, b, kappa)
  return exp(kappa * (cos(2 * math.pi * (a - b) / 1440) - 1))
end
local function average(kappa)
  local s = 0
  for i = 0, 95 do s = s + near(i * 15, 0, kappa) end
  return s / 96
end
local HOUR, WIDE = 21, 5
local HOUR_AVG, WIDE_AVG = average(HOUR), average(WIDE)

--- Minute of the day and whether it is a weekend, from minutes since 1970.
local function when(t, tz)
  t = t + (tz or 0) * 60
  return t % 1440, (floor(t / 1440) + 3) % 7 >= 5       -- 1970 began on a Thursday
end
M.when = when

-- ── The list ───────────────────────────────────────────────────────
-- Side by side instead of a table each: 400 tables would be 100 KB.
-- line, t (real minutes), g (minute of the Minecraft day), folder, spot,
-- kind: "f" first of a session, "p" picked in HELPER, "n" turned down, "-".

function M.new()
  return { n = 0, line = {}, t = {}, g = {}, folder = {}, spot = {}, kind = {} }
end

function M.add(h, line, t, g, folder, spot, kind)
  local n = h.n + 1
  h.n, h.line[n], h.t[n], h.g[n] = n, line, t, g
  h.folder[n], h.spot[n], h.kind[n] = folder or "", spot or "", kind or "-"
end

--- One remembered command as a line of the file, and back. A line that does
--- not read is nil, and is left out.
function M.write(line, t, g, folder, spot, kind)
  local function plain(s) return (tostring(s or ""):gsub("[%c]", " ")) end
  return ("%d %d %s %s\t%s\t%s"):format(floor(t), floor(g), kind or "-",
    plain(spot):gsub("%s", "") .. ".", plain(folder), plain(line))
end
function M.read(h, text)
  local t, g, kind, spot, folder, line = text:match("^(%d+) (%d+) ([fpn%-]) (%S*)%.\t([^\t]*)\t(.+)$")
  if not t or #line > 200 or #folder > 200 then return nil end
  M.add(h, line, tonumber(t), tonumber(g) % 1440, folder, spot, kind)
  return true
end

-- ── This moment ────────────────────────────────────────────────────

local function lift(part, whole, share)
  if whole <= 0 or share <= 0 then return 0 end
  return log((part + 2 * share) / ((whole + 2) * share))
end

--- What the first `upto` entries say about the moment `now`:
---   { t =, g =, tz =, folder =, spot =, prev = <the command before>,
---     start = <is this the first of a session> }
--- Returns { { line =, f = { ten numbers }, last = }, ... } in no order.
function M.look(h, now, upto)
  upto = min(upto or h.n, h.n)
  local minute, weekend = when(now.t, now.tz)
  local all, by = {}, {}
  local total, firsts, here, there, follows = 0, 0, 0, 0, 0
  local before = nil                            -- the line run before this one; a refusal is not one
  for i = 1, upto do
    local line, t, kind = h.line[i], h.t[i], h.kind[i]
    local s = by[line]
    if not s then
      s = { line = line, n = 0, clock = 0, day = 0, first = 0, here = 0, there = 0, after = 0,
            picked = 0, refused = 0, last = -1 }
      by[line], all[#all + 1] = s, s
    end
    local age = max(0, now.t - t)
    local at, wasWeekend = when(t, now.tz)
    if kind == "n" then
      s.refused = s.refused + exp(-age / 2880) * near(minute, at, WIDE)
    else
      local g = exp(-age / TAU)
      total, s.n = total + g, s.n + g
      s.clock = s.clock + g * near(minute, at, HOUR) * (weekend == wasWeekend and 1 or 0.15)
      s.day = s.day + g * near(now.g, h.g[i], WIDE)
      if kind == "f" then firsts, s.first = firsts + g, s.first + g end
      if kind == "p" then s.picked = s.picked + g end
      if h.folder[i] == now.folder then here, s.here = here + g, s.here + g end
      if h.spot[i] == now.spot then there, s.there = there + g, s.there + g end
      if before and kind ~= "f" and h.line[before] == now.prev and t - h.t[before] <= AFTER then
        follows, s.after = follows + g, s.after + g
      end
      before = i
      if t > s.last then s.last = t end
    end
  end
  local days = weekend and (2 + 5 * 0.15) / 7 or (5 + 2 * 0.15) / 7
  for _, s in ipairs(all) do
    local share = total > 0 and s.n / total or 0
    local even = HOUR_AVG * days
    local f = {
      s.n > 0 and log((s.clock + FEW * even) / ((s.n + FEW) * even)) or 0,
      s.n > 0 and log((s.day + FEW * WIDE_AVG) / ((s.n + FEW) * WIDE_AVG)) or 0,
      now.prev and lift(s.after, follows, share) or 0,
      lift(s.here, here, share),
      lift(s.there, there, share),
      now.start and lift(s.first, firsts, share) or 0,
      s.last >= 0 and exp(-max(0, now.t - s.last) / 360) or 0,
      log(1 + s.n),
      log(1 + s.picked),
      s.refused,
    }
    for k = 1, #f do f[k] = max(-LIMIT, min(LIMIT, f[k])) end
    s.f = f
  end
  return all
end

--- Give each its score and put the best first. `never` is a set of commands
--- not to show.
function M.rank(all, weights, never)
  local w = {}
  for k, name in ipairs(M.FEATURES) do w[k] = weights and weights[name] or M.START[name] end
  local out = {}
  for _, s in ipairs(all) do
    if s.n > 0 and not (never and never[s.line]) then
      local score = 0
      for k = 1, #w do score = score + w[k] * s.f[k] end
      s.score, out[#out + 1] = score, s
    end
  end
  table.sort(out, function(a, b)
    if a.score ~= b.score then return a.score > b.score end
    return a.line < b.line
  end)
  return out, w
end

--- Which of its numbers put this one where it is: the one that stands out
--- most from the others on the list, not the largest. "Used often" is large
--- for every habit and would be the reason each time.
function M.reason(list, at, w)
  local best, name = 0.05, nil
  for k = 1, #w - 1 do                      -- not "refused"
    local mean = 0
    for _, o in ipairs(list) do mean = mean + o.f[k] end
    local more = w[k] * (list[at].f[k] - mean / #list)
    if w[k] * list[at].f[k] > 0.05 and more > best then best, name = more, M.FEATURES[k] end
  end
  return name or "often"
end

-- ── Learning ───────────────────────────────────────────────────────

--- The person wanted `a` and `b` was there as well: one step of the weights
--- toward putting `a` first. A pair in the right order already moves them
--- little. The pull back to the start keeps one odd evening from deciding.
function M.prefer(weights, a, b, strength)
  local diff = 0
  for k, name in ipairs(M.FEATURES) do
    diff = diff + (weights[name] or M.START[name]) * (a.f[k] - b.f[k])
  end
  local wrong = 1 - 1 / (1 + exp(-max(-30, min(30, diff))))
  for k, name in ipairs(M.FEATURES) do
    local w = weights[name] or M.START[name]
    weights[name] = w + 0.08 * strength
      * (wrong * (a.f[k] - b.f[k]) - 0.01 * (w - M.START[name]))
  end
end

--- The person typed `mine`, with nobody showing them `list`: one step of the
--- weights toward the list on which it is likelier. Each line counts by how
--- likely it was taken to be.
--! Not against the top five alone, as it was. Those are there because they are
--! used often, so each line that was not one of them taught that "often" is
--! wrong. For somebody without a routine that weight went from 0.5 to 0.03 in a
--! month, and the line was among the first three 23% of the time where "the
--! most used" had it 33%. (test_helper_model.lua)
function M.learn(weights, list, mine)
  local p, sum = {}, 0
  for k = 1, #list do
    p[k] = exp(list[k].score - list[1].score)
    sum = sum + p[k]
  end
  for f, name in ipairs(M.FEATURES) do
    local mean = 0
    for k = 1, #list do mean = mean + p[k] * list[k].f[f] end
    local w = weights[name] or M.START[name]
    weights[name] = w + 0.05 * (mine.f[f] - mean / sum - 0.01 * (w - M.START[name]))
  end
end

--- The moment entry `i` was typed in, as it was then.
local function momentOf(h, i, tz)
  local j = i - 1
  while j > 0 and h.kind[j] == "n" do j = j - 1 end
  local prev = j > 0 and h.kind[i] ~= "f" and h.t[i] - h.t[j] <= AFTER and h.line[j] or nil
  return { t = h.t[i], g = h.g[i], tz = tz, folder = h.folder[i], spot = h.spot[i],
           prev = prev, start = h.kind[i] == "f" }
end

--- Learn from what was typed since entry `from`: each time, had HELPER been
--- asked just before, would it have been on top? A pick has been learned from
--- already. `rest` is called now and then on the way.
function M.catchUp(h, weights, from, tz, rest)
  for i = max(from, 10), h.n do
    if h.kind[i] == "-" or h.kind[i] == "f" then
      local list = M.rank(M.look(h, momentOf(h, i, tz), i - 1), weights)
      local mine
      for _, s in ipairs(list) do if s.line == h.line[i] then mine = s end end
      if mine then M.learn(weights, list, mine) end
    end
    if rest then rest() end
  end
end

--- How well it would have done: every remembered command is guessed from the
--- ones before it, by HELPER as it learns, by "most used" and by "last used".
--- Returns { n =, helper = { top1, top3 }, often = {…}, recent = {…} } where
--- n counts the commands that had been used before: nobody guesses a first.
function M.trial(h, tz, rest)
  local weights, out = {}, { n = 0, helper = { 0, 0 }, often = { 0, 0 }, recent = { 0, 0 } }
  local function place(list, line, by)
    if by then
      table.sort(list, function(a, b)
        if a[by] ~= b[by] then return a[by] > b[by] end
        return a.line < b.line
      end)
    end
    for k = 1, min(3, #list) do if list[k].line == line then return k end end
  end
  for i = 11, h.n do
    if h.kind[i] ~= "n" then
      local list = M.rank(M.look(h, momentOf(h, i, tz), i - 1), weights)
      local mine
      for _, s in ipairs(list) do if s.line == h.line[i] then mine = s end end
      if mine then
        out.n = out.n + 1
        M.learn(weights, list, mine)
        for _, by in ipairs({ "helper", "often", "recent" }) do
          local k = place(list, mine.line, by == "often" and "n" or by == "recent" and "last" or nil)
          if k == 1 then out[by][1] = out[by][1] + 1 end
          if k then out[by][2] = out[by][2] + 1 end
        end
      end
    end
    if rest then rest() end
  end
  return out, weights
end

return M
