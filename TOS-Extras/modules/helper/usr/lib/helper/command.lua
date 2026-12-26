-- SPDX-License-Identifier: GPL-3.0-or-later
-- Copyright (C) 2026 Discover! Interactive
-- ╔══════════════════════════════════════════════════════════════╗
-- ║  HELPER - the `helper` command, everything its tab can do      ║
-- ╚══════════════════════════════════════════════════════════════╝
-- Loaded for one command and given back (the base's C.helper does that).

local PARTS = { "helper.command", "helper.book", "helper.model" }

local USAGE = {
  { "helper", "the list for this moment" },
  { "helper 2", "run the second line of it" },
  { "helper add 2", "make a tile of it on the Desktop" },
  { "helper no 2", "not now: it goes down for a day or two" },
  { "helper never 2", "never offer it (or give the line itself)" },
  { "helper again", "what is never offered; with its number, offer it again" },
  { "helper why 2", "what put it there" },
  { "helper forget 2", "forget that line; without a number, everything" },
  { "helper score", "how often it would have been right" },
  { "helper on | off", "remember the lines you run, or stop" },
}

local ABOUT = {
  "HELPER keeps a list of the lines you run and offers the one that fits:",
  "the hour, the folder, the screen, and what you did just before all count.",
  "It learns from what you pick. What it knows is in ~/.helper.log, on this",
  "disk: root can read it too. A line that could hold a password is left",
  "out, and so is anything that deletes or switches off.",
}

local WORDS = {
  clock = "the hour", daytime = "the world's time of day", after = "what you did before",
  folder = "the folder", spot = "the place", start = "the start of a session",
  recent = "used lately", often = "used often", picked = "picked before", refused = "turned down",
}

local function run(S, args, o, book)
  local T, helper = S.T, require("helper")
  local sub = args[1]
  local mine = S._helper or {}

  if sub == "help" then
    for _, l in ipairs(ABOUT) do o(l, T.fg) end
    for _, u in ipairs(USAGE) do o(("  %-20s %s"):format(u[1], u[2]), T.dim) end
    return
  end
  if sub == "on" or sub == "off" then
    local ok, why = book.switch(S, sub == "on")
    if not ok then o("Not saved: " .. tostring(why), T.error)
    elseif sub == "off" then o("HELPER is off. What it knows is kept; `helper forget` deletes it.", T.highlight)
    elseif not helper.clock() then
      o("This machine cannot tell the real time (no /tmp), so HELPER has nothing to go by.", T.warning)
    else o("HELPER is on. Run things as you always do, and ask `helper` now and then.", T.highlight) end
    return
  end
  if not sub and not S.isCLI and not S.unattended then     -- `watch helper` is a list
    require("helperapp").open(S)                -- off, it asks there
    return
  end
  if not S.habit then
    for _, l in ipairs(ABOUT) do o(l, T.fg) end
    o("It is off. To switch it on:  helper on", T.highlight)
    return
  end

  -- A row by its number on the list last shown, or a line by its text.
  local function rowOf(at)
    local n = tonumber(args[at])
    if not n then return nil end
    if not mine.rows then mine.rows = book.offer(S, 9) end
    if not mine.rows[n] then o("There is no line " .. args[at] .. " on the list.", T.error) end
    return mine.rows[n], n
  end
  local function onlyNow(row) o(row.show .. " is there because " .. row.why .. ". It goes by itself.", T.dim) end
  --! The line somebody means, by its number or as they read it on the list.
  --! In ~/src `cat gate.txt` is kept as `cd ~/src && cat gate.txt`, and
  --! `helper never cat gate.txt` said "Never again" and changed nothing.
  --! (test_helper_session.lua)
  local function lineOf(at)
    if tonumber(args[at]) then
      local row = rowOf(at)
      if row and not row.stat and sub ~= "add" then onlyNow(row); return nil end
      return row and row.line
    end
    local text = require("shell.panels.helpers").lineArg(S, args, at)
    local line = book.known(S, text) or sub == "add" and text
      or sub == "never" and helper.whole(S, text, S.cwd)
    if not line then o("It does not know that line: " .. text, T.error) end
    return line
  end
  local function saved(ok, why, said)
    if ok then o(said, T.highlight) else o("Not saved: " .. tostring(why), T.error) end
  end

  if not sub or sub == "list" then
    local rows, _, _, n = book.offer(S, 9)
    if #rows == 0 then
      o(n == 0 and "Nothing yet: it has not seen you run anything." or "Nothing fits.", T.dim)
      return
    end
    local wide, tc = 0, require("shell.panels.textcol")
    for _, r in ipairs(rows) do wide = math.max(wide, tc.cells(r.show)) end
    wide = math.min(wide, math.max(20, (S.W or 80) - 32))
    for i, r in ipairs(rows) do
      local show = tc.cells(r.show) > wide and tc.slice(r.show, 1, wide - 1) .. "~" or r.show
      show = show .. (" "):rep(wide - tc.cells(show))
      o((" %d  %s  %s"):format(i, show, r.why), T.fg)
      r.stat = r.stat and { f = r.stat.f, n = r.stat.n, line = r.line }
    end
    mine.rows = rows
    o("`helper 1` runs the first.  `helper no 1`: not now.  `helper help`: more", T.dim)

  elseif tonumber(sub) then
    local row, k = rowOf(1)
    if not row then return end
    if S.unattended then o("Nobody is there to run it: watch the command itself.", T.error); return end
    local line = book.picked(S, mine.rows, k)
    if line == "why" and mine.failed then S.lastFailure = mine.failed.what end
    mine.rows = nil
    if S._plainPath then
      o("> " .. line, T.dim)
      S._runNext = line
      return
    end
    -- In a chain or a pipe: what it prints belongs to that line.
    mine.picked, mine.whole = nil, nil
    for _, e in ipairs(S.execLine(line)) do o(e[1], e[2]) end

  elseif sub == "add" then
    if not args[2] then o("Usage: helper add 2", T.dim); return end
    local line = lineOf(2)
    if not line then return end
    local name, why = book.shortcut(S, line)
    if name then o(name .. " is on the Desktop.", T.highlight)
    else o("Not done: " .. tostring(why), T.error) end

  elseif sub == "no" then
    local row, k = rowOf(2)
    if not args[2] then o("Usage: helper no 2", T.dim) end
    if not row then return end
    if not row.stat then onlyNow(row); return end
    book.notNow(S, mine.rows, k)
    mine.rows = nil
    o("Not now, then: " .. row.show, T.highlight)

  elseif sub == "never" or sub == "again" then
    if sub == "never" and not args[2] then o("Usage: helper never 2, or the line itself", T.dim); return end
    local line
    if sub == "never" then line = lineOf(2)
    else
      --! By number too: of a line with && in it, typed after `helper again`,
      --! the shell runs the second half. (test_helper_session.lua)
      local held = {}
      for l in pairs(book.settings(S).never) do held[#held + 1] = l end
      table.sort(held)
      if not args[2] then
        for i, l in ipairs(held) do o((" %d  %s"):format(i, l), T.fg) end
        o(#held > 0 and "Never offered. `helper again 1` undoes the first." or "Nothing is held back.", T.dim)
        return
      end
      local text = require("shell.panels.helpers").lineArg(S, args, 2)
      line = held[tonumber(text)]
      for _, l in ipairs(held) do if l == text or book.here(S, l) == text then line = l end end
      if not line then o("That is not held back: " .. text .. ". `helper again` lists what is.", T.error) end
    end
    if not line then return end
    local ok, why = book.never(S, line, sub == "never")
    mine.rows = nil
    saved(ok, why, sub == "never" and "Never again: " .. line or "It may come up again: " .. line)

  elseif sub == "why" then
    local row = rowOf(2)
    if not args[2] then o("Usage: helper why 2", T.dim) end
    if not row then return end
    if not row.stat then o(row.show .. ": " .. row.why .. ".", T.fg); return end
    local model, cfg = require("helper.model"), book.settings(S)
    local parts = {}
    for i, name in ipairs(model.FEATURES) do
      local v = row.stat.f[i] * (cfg.weights[name] or model.START[name])
      if math.abs(v) >= 0.05 then parts[#parts + 1] = { WORDS[name], v } end
    end
    table.sort(parts, function(a, b) return a[2] > b[2] end)
    o(row.show .. ": " .. row.why .. ".", T.title)
    for _, p in ipairs(parts) do o(("  %+5.1f  %s"):format(p[2], p[1]), T.fg) end

  elseif sub == "forget" then
    local line
    if args[2] then
      line = lineOf(2)
      if not line then return end
    elseif not (S.ask and S.ask("Forget everything HELPER knows about you, and switch it off?")) then
      o(S.ask and "Kept." or "Add a line to forget, or run this at a keyboard to forget everything.", T.dim)
      return
    end
    local n, why = book.forget(S, line)
    mine.rows = nil
    if not n then o("Not done: " .. tostring(why), T.error)
    elseif line then o(("Forgotten: %s (%d time%s)"):format(line, n, n == 1 and "" or "s"), T.highlight)
    else o("Forgotten, and off.", T.highlight) end

  elseif sub == "score" then
    local r = book.score(S)
    if r.n < 20 then
      o(("Too early to tell: %d lines you had run before, 20 are needed."):format(r.n), T.dim)
      return
    end
    local function pc(by, k) return math.floor(100 * r[by][k] / r.n + 0.5) end
    o(("Each of %d lines, guessed from what came before it:"):format(r.n), T.title)
    o("                       first   first three", T.dim)
    for _, by in ipairs({ { "helper", "HELPER" }, { "often", "the most used" }, { "recent", "the last used" } }) do
      o(("  %-18s %5d%%  %8d%%"):format(by[2], pc(by[1], 1), pc(by[1], 2)), T.fg)
    end

  else
    o("No such part: helper " .. sub .. ". `helper help` lists them.", T.error)
  end
end

return function(S, args, o, ask)
  local book = require("helper.book")
  S.ask = ask
  local ok, err = pcall(run, S, args, o, book)
  S.ask = nil
  for _, name in ipairs(PARTS) do package.loaded[name] = nil end
  if not ok then error(err, 0) end
end
