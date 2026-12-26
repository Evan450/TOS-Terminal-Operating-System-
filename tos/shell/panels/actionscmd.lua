-- SPDX-License-Identifier: GPL-3.0-or-later
-- Copyright (C) 2026 Discover! Interactive
-- ╔══════════════════════════════════════════════════════════╗
-- ║  TOS Shell - the `actions` command                       ║
-- ║                                                          ║
-- ║  actions [WORDS]        the tab, or at the command line  ║
-- ║                         the list with what to type       ║
-- ║  actions list [WORDS]   that list, anywhere              ║
-- ║  actions open NAME      ask for what it needs and run it ║
-- ║                                                          ║
-- ║  Loaded when it is typed, and given back (core.lua).     ║
-- ╚══════════════════════════════════════════════════════════╝

return function(S, helpers, args, o)
  local T = S.T
  local actions = require("shell.panels.actions")
  if not require("shell.panels.tabs").find(S, "actions") then
    package.loaded["shell.panels.actions"] = nil       -- only an open tab keeps it
  end

  if args[1] == "open" and args[2] then
    if helpers.needsTabs(S, o, "actions open") then return end
    if not S._plainPath then o("'actions open' stands by itself, not in a longer line.", T.error); return end
    local row = not args[3] and actions.find(S, args[2])
    if not row then
      o("There is no '" .. table.concat(args, " ", 2) .. "' for you here. The names: actions list", T.error)
      return
    end
    local line, none = actions.ask(S, row)
    if line then S._runNext = line                     -- the executor takes it from here
    elseif none then o("Nothing to choose: " .. none .. ".", T.warning) end
    return
  end

  local list = args[1] == "list"
  local words = table.concat(args, " ", list and 2 or 1)
  if not (list or S.isCLI) then
    require("shell.panels.actionsapp").open(S, words)
    return
  end
  local rows = actions.filter(actions.all(S), words)
  if #rows == 0 then o("No action has '" .. words .. "' in it.", T.warning); return end
  local fit = require("kernel.ustr").padR
  for _, row in ipairs(rows) do
    local id, _, label, run = actions.read(row)
    if not id then o(label, T.title)
    else o((S.W and S.W < 76 and "  " or "  " .. fit(id, 11)) .. label .. ": " .. actions.shape(run), T.fg) end
  end
  o("Type the command, or in the full interface: actions open NAME", T.dim)
end
