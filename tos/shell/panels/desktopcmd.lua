-- SPDX-License-Identifier: GPL-3.0-or-later
-- Copyright (C) 2026 Discover! Interactive
-- ╔══════════════════════════════════════════════════════════╗
-- ║  TOS Shell - the `desktop` command                       ║
-- ║                                                          ║
-- ║  Alone it opens the Desktop. With a word after it, it    ║
-- ║  does what the Desktop's menus do (deskedit.lua), at     ║
-- ║  either prompt: the rules and the file are               ║
-- ║  deskmodel.lua's for both.                               ║
-- ╚══════════════════════════════════════════════════════════╝

--! At the command line of a 1 MB machine a USER has about 80 KB left. So the
--! tiles come from desktiles.lua and nothing that draws is loaded for them:
--! `desktop list` ran out of memory there. (test_desktop_command.lua)

--- What the tiles are for the person here: read now, and not what a screen
--- has up. `shape` is the columns and rows of the screen, nil for a list.
local function gather(S, model)
  local lib = require("shell.panels.desktiles")
  local split = S.uiSplit or S.isCLI and ((_G._TOS or {}).bootcfg or {}).ui == "split"
  local t = { shape = lib.shape(S, split) }
  t.base, t.dropped, t.cfg, t.why = lib.gather(S, not split)
  t.apps, t.hidden = model.arrange(t.cfg or { tiles = {} }, t.base, t.shape)
  if S.isCLI then package.loaded["shell.panels.desktiles"] = nil end
  return t
end

--- A Desktop that is on the screen shows the change.
local function repaint(S)
  if S.isCLI then return end
  for _, t in ipairs(S.tabs or {}) do
    if t.type == "desktop" then require("shell.panels.desktop").refresh(S, t)
    elseif t.type == "shell" and t.view == "tiles" then require("shell.panels.home").refresh(S, t) end
  end
end

local function usage(o, T)                      -- a tier-1 screen, 50 by 16, shows all of it
  o("desktop WORD ...     ('man desktop' has the rest)", T.title)
  for _, l in ipairs({
    "  list                 the tiles, their places",
    "  open NAME [ANSWERS]  open a tile",
    "  add NAME COMMAND     make a shortcut",
    "  last [NAME]          ...of the last command",
    "  set NAME COMMAND     change what it runs",
    "  rm NAME              delete a shortcut",
    "  move NAME PLACE      put a tile elsewhere",
    "  hide NAME            show NAME|all: it is back",
    "  rename NAME [NEW]    sign NAME [SIGN]",
    "  reset [all] [-y]     the first layout again",
    "  default [clear]      admin: yours for new people",
  }) do o(l, T.fg) end
  o("{File} in a COMMAND is asked for: edit {File}", T.dim)
end

local function run(S, helpers, args, o, deps)
  local T = S.T
  local sub = (args[1] or ""):lower()
  if sub == "" then
    if helpers.needsTabs(S, o, "desktop") then
      o("Here: 'desktop list', and 'desktop help' for the rest.", T.dim)
      return
    end
    require("shell.panels.desktop").open(S)
    return
  end
  if sub == "help" or sub == "-h" or sub == "--help" then return usage(o, T) end

  local model = require("shell.panels.deskmodel")
  local quote = helpers.quoteWord
  local function say(text) o(text, T.highlight) end
  local function no(why)
    why = tostring(why)
    o(why:sub(1, 1):upper() .. why:sub(2), T.error)
  end
  local function need(what) o("Usage: desktop " .. sub .. " " .. what, T.dim) end

  --- The tile named from the second word on, and where the words after its
  --- name begin. `desktop hide Log Out` needs no quotes: the longest name
  --- there is wins, and without one the word may be the beginning of a name,
  --- an id or a place.
  local function tile(list)
    for last = #args, 3, -1 do
      local name = table.concat(args, " ", 2, last):lower()
      for _, a in ipairs(list) do if a.label:lower() == name then return a, last + 1 end end
    end
    local a, why = model.find(list, args[2])
    return a, a and 3 or why
  end
  local function change(fn)
    local r = table.pack(model.change(S, fn))
    if not r[1] then no(r[2]); return nil end
    repaint(S)
    return table.unpack(r, 1, r.n)
  end

  local there = gather(S, model)
  local apps, hidden, shape = there.apps, there.hidden, there.shape

  if sub == "list" or sub == "ls" then
    local cfg, why, path = model.read(S)
    if why then o(why .. ". The tiles are as they came.", T.warning) end
    local cells, wide = require("shell.panels.textcol").cells, 0
    for _, l in ipairs({ apps, hidden }) do
      for _, a in ipairs(l) do wide = math.max(wide, cells(a.label)) end
    end
    local function row(a, at)
      o(string.format("%4s  %s %s%s  %s", at, a.glyph, a.label, (" "):rep(wide - cells(a.label)),
        a.cmd or a.kind or ""), at == "-" and T.dim or T.fg)
    end
    for _, a in ipairs(apps) do row(a, tostring(a.at)) end
    for _, a in ipairs(hidden) do row(a, "-") end
    if #hidden > 0 then o("   -  is hidden: desktop show NAME", T.dim) end
    if there.dropped > 0 then
      o(there.dropped .. " more package commands have no tile.", T.dim)
    end
    o(#cfg.tiles > 0 and "Kept in " .. path .. ". 'desktop help' says how to change it."
      or "As it came. 'desktop help' says how to change it.", T.dim)

  elseif sub == "add" or sub == "new" then
    if not args[3] then return need("NAME COMMAND     (desktop add Edit edit {File})") end
    local e = change(function(cfg) return model.add(cfg, args[2], nil, helpers.lineArg(S, args, 3)) end)
    if not e then return end
    for _, a in ipairs(gather(S, model).apps) do
      if a.id == e.id then say(string.format("%s is on the Desktop, at %d. It runs: %s", e.name, a.at, e.run)) end
    end
    local asks = model.questions(e.run)
    if #asks > 0 then o("It asks for: " .. table.concat(asks, ", "), T.dim) end

  elseif sub == "last" then
    local line = model.lastCommand(S.cmdHistory)
    if not line then return no("nothing was typed at the prompt yet") end
    local name = args[2] and table.concat(args, " ", 2) or model.nameFor(line)
    local e = change(function(cfg) return model.add(cfg, name, nil, line) end)
    if e then say(e.name .. " is on the Desktop. It runs: " .. e.run) end

  elseif sub == "open" or sub == "run" then
    if not args[2] then return need("NAME [ANSWERS]") end
    local a, from = tile(apps)
    if not a then a = tile(hidden) end       -- hidden, but asked for by name
    if not a then return no(from) end
    from = type(from) == "number" and from or 3
    local cmd = a.cmd or ({ settings = "settings", logout = "logout" })[a.kind]
    if not cmd then
      if not helpers.needsTabs(S, o, a.label) then require("shell.panels.home").setView(S, "files") end
      return
    end
    local asks = a.shortcut and model.questions(cmd) or {}
    if #args - from + 1 > 0 and #asks == 0 then return no("'" .. a.label .. "' asks for nothing: " .. cmd) end
    local answers = {}
    for i, q in ipairs(asks) do
      local v = i == #asks and table.concat(args, " ", from + i - 1) or args[from + i - 1] or ""
      if v == "" then v = deps.promptInput and deps.promptInput(q .. ": ", model.RUN_MAX) or "" end
      if not v:find("%S") then return no(q .. " is needed: " .. cmd) end
      answers[q] = v
    end
    if #asks > 0 then cmd = model.fill(cmd, answers, quote) end
    if S._plainPath and not S.unattended then S._runNext = cmd; return end   -- the executor takes it from here
    -- In a chain, a pipe or a live tab, or under sudo: its output belongs there.
    S._desktopIn = (S._desktopIn or 0) + 1
    local ok, buf = true, nil
    if S._desktopIn > 4 then buf = { { "Stopped: these shortcuts open one another.", T.error } }
    else ok, buf = pcall(S.execLine, cmd) end
    S._desktopIn = S._desktopIn > 1 and S._desktopIn - 1 or nil
    if not ok then error(buf, 0) end
    for _, e in ipairs(type(buf) == "table" and buf or {}) do o(e[1], e[2]) end

  elseif sub == "move" or sub == "mv" then
    local to = tonumber(args[#args])
    if not (args[3] and to) then return need("NAME PLACE     ('desktop list' has the numbers)") end
    args[#args] = nil
    local a, why = tile(apps)
    if not a then return no(tile(hidden) and "that tile is hidden: desktop show " .. args[2] or why) end
    local me, at, other = change(function(cfg) return model.move(cfg, there.base, shape, a.id, to) end)
    if me then
      say(other and shape and string.format("%s is at %d now, and %s at %d.", a.label, at, other.label, me.at)
        or string.format("%s is at %d now.", a.label, at))
    end

  elseif sub == "hide" then
    if not args[2] then return need("NAME") end
    local a, why = tile(apps)
    if not a then return no(tile(hidden) and "that tile is hidden already" or why) end
    if change(function(cfg) return model.hide(cfg, a.id) end) then
      say(a.label .. " is hidden. It is back with: desktop show " .. quote(a.label))
    end

  elseif sub == "show" then
    if not args[2] then return need("NAME|all") end
    if #hidden == 0 then return no("no tile is hidden") end
    local all = args[2]:lower() == "all" and not args[3]
    local a, why = nil, nil
    if not all then
      a, why = tile(hidden)
      if not a then return no(tile(apps) and "that tile is not hidden" or why) end
    end
    if change(function(cfg)
      for _, h in ipairs(all and hidden or { a }) do model.show(cfg, h.id) end
      return true
    end) then say(all and "Every tile is shown." or a.label .. " is back.") end

  elseif sub == "rename" or sub == "sign" or sub == "set" then
    if not args[2] or sub == "set" and not args[3] then
      return need(sub == "set" and "NAME COMMAND" or sub == "sign" and "NAME [SIGN]" or "NAME [NEW]")
    end
    local both = {}
    for _, l in ipairs({ apps, hidden }) do for _, a in ipairs(l) do both[#both + 1] = a end end
    local a, from = tile(both)
    if not a then return no(from) end
    if sub == "set" and not a.shortcut then
      return no(a.personal and "what it runs is in ~/.launcher.cfg" or "that is not a shortcut: only its name and sign can change")
    end
    local rest = args[from] and (sub == "set" and helpers.lineArg(S, args, from) or table.concat(args, " ", from)) or ""
    if a.shortcut and rest == "" and sub ~= "sign" then
      return need(sub == "set" and "NAME COMMAND" or "NAME NEW     (a shortcut needs a name)")
    end
    if change(function(cfg)
      local e = model.entry(cfg, a.id) or {}
      if sub == "rename" then return model.edit(cfg, a.id, rest, e.sign)
      elseif sub == "sign" then return model.edit(cfg, a.id, e.name, rest) end
      return model.edit(cfg, a.id, e.name, e.sign, rest)
    end) then
      if sub == "set" then say(a.label .. " runs: " .. rest)
      elseif sub == "sign" then say(a.label .. (rest == "" and " has its own sign again." or " has the sign " .. rest .. "."))
      else say(rest == "" and a.was .. " has its own name again." or a.label .. " is " .. rest .. " now.") end
    end

  elseif sub == "rm" or sub == "del" or sub == "delete" or sub == "remove" then
    if not args[2] then return need("NAME") end
    local a, why = tile(apps)
    if not a then a = tile(hidden) end
    if not a then return no(why) end
    local gone = change(function(cfg) return model.remove(cfg, a.id) end)
    if gone then say(gone.name .. " is deleted. It ran: " .. gone.run) end

  elseif sub == "reset" then
    local all, sure = false, false
    for i = 2, #args do
      if args[i] == "all" then all = true
      elseif args[i] == "-y" or args[i] == "--yes" then sure = true
      else return need("[all] [-y]") end
    end
    local cfg, bad = model.read(S)
    local mine = 0
    for _, e in ipairs(cfg.tiles) do if e.run then mine = mine + 1 end end
    if bad then all = true end                 -- nothing in it can be kept
    if not sure then
      local pick = deps.dialog and deps.dialog({ title = "Reset Desktop", style = "warn",
        message = "Every tile goes back to the place, the name and the sign it came with, and the hidden ones come back."
          .. (bad and "\n" .. bad or mine > 0 and (all and "\nYour shortcuts (" .. mine .. ") are deleted."
            or "\nYour shortcuts (" .. mine .. ") stay.") or ""),
        buttons = { "Cancel", "Reset" }, default = 1, escIndex = 1 })
      if pick ~= 2 then o("Nothing is changed.", T.dim); return end
    end
    local ok, why = model.reset(S, not all)
    if not ok then return no(why) end
    repaint(S)
    say("The Desktop is as it came" .. (mine > 0 and not all and ", with your shortcuts." or "."))

  elseif sub == "default" then
    if not helpers.adminOnly(S, o) then return end
    local clear = args[2] == "clear"
    if args[2] and not clear then return need("[clear]") end
    local cfg, why = model.read(S)
    if not clear and why then return no(why) end
    local ok, err = model.publish(S, not clear and cfg or nil)
    if not ok then return no(err) end
    repaint(S)
    say(clear and "Everybody starts with the Desktop TOS came with again."
      or "Your Desktop is what everybody starts with who has not arranged one (" .. model.SYSTEM .. ").")
  else
    no("'desktop' has no '" .. args[1] .. "'")
    usage(o, T)
  end
end

local HELD = { "deskmodel", "desktiles", "textcol" }

return function(S, helpers, args, o, _, deps)
  -- At the command line none of these has another use, and a small machine
  -- wants the room back.
  local was = {}
  for _, n in ipairs(HELD) do was[n] = package.loaded["shell.panels." .. n] end
  --! The command files go when memory is short, the one that got here too:
  --! after `pkg` on 1 MB, `desktop list` ran out loading the tiles.
  if S.isCLI and S.roomForProgram then S.roomForProgram() end
  local ok, err = pcall(run, S, helpers, args, o, deps or {})
  for _, n in ipairs(HELD) do
    if not was[n] then package.loaded["shell.panels." .. n] = nil end
  end
  if not ok then error(err, 0) end
end
