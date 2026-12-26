-- SPDX-License-Identifier: GPL-3.0-or-later
-- Copyright (C) 2026 Discover! Interactive
-- ╔══════════════════════════════════════════════════════════╗
-- ║  TOS Shell - the `menu` command                          ║
-- ║                                                          ║
-- ║  Shows and edits the menu bar: a person's own list in    ║
-- ║  ~/.menu.cfg, or the machine's in /etc/menu.cfg.         ║
-- ╚══════════════════════════════════════════════════════════╝

return function(S, helpers, args, o)
  local T = S.T
  local sub = (args[1] or "list"):lower()
  -- `--system` edits /etc/menu.cfg (the machine's bar, every user sees
  -- it) instead of ~/.menu.cfg. Admin-gated by securefs on the write,
  -- not by a check here — the filesystem is the authority and a second
  -- gate would be a second thing to keep in step.
  local system = false
  for i = 2, #args do
    if args[i] == "--system" then
      system = true; table.remove(args, i)
      S.curRest = nil                -- the typed line still has it
      break
    end
  end
  local home = (S.who == "root") and "/root" or ("/home/" .. (S.who or ""))
  local path = system and "/etc/menu.cfg" or (home .. "/.menu.cfg")
  --- nil: there is a list and it cannot be read, so it is left alone.
  local function loadList()
    local t, why = helpers.loadOwnList(S, path)
    if not t then
      o("Nothing changed: " .. path .. ": " .. why .. ". 'menu reset' starts it over.", T.error)
    end
    return t
  end
  local function saveList(list) return helpers.saveOwnList(S, path, list, o) end
  local function rebuild()
    local okD, dm = pcall(require, "shell.panels.draw")
    if okD and dm and dm.buildMenuDefs then S.menuDefs = dm.buildMenuDefs(S) end
  end

  --! An edit names a thing by its label, and one that matches nothing is
  --! ignored when the bar is drawn. `menu hide Help` said "Hidden: Help" and
  --! hid nothing (a whole menu needs `menu = true`), and so did a name in
  --! lower case or one that is not there. So the name is looked up on the
  --! bar the edit goes to: the label as the bar spells it and whether it is
  --! a menu, or nil. (test_menu_command.lua)
  local function onBar(name, menusOnly, menuFirst)
    local okD, dm = pcall(require, "shell.panels.draw")
    if not okD or not dm or not dm.buildMenuDefs then return name, menusOnly end
    local want, menu, item = tostring(name):lower(), nil, nil
    for _, m in ipairs(dm.buildMenuDefs(S, system)) do
      if m.label:lower() == want then menu = menu or m.label end
      for _, it in ipairs(m.items) do
        if it.label and it.label:lower() == want then item = item or it.label end
      end
    end
    if menusOnly then item = nil end
    if menu and (menuFirst or not item) then return menu, true end
    return item, false
  end
  local function notThere(name, what)
    o("There is no " .. what .. " '" .. tostring(name) .. "' on the bar ('menu show').", T.error)
  end

  local function describe(e)
    if e.remove then return "remove " .. tostring(e.remove)
      .. (e.menu == true and " (whole menu)" or "") end
    if e.rename then return "rename " .. tostring(e.rename) .. " -> " .. tostring(e.to) end
    if e.move   then return "move " .. tostring(e.move) .. " -> " .. tostring(e.menu) end
    if e.menu and not e.cmd then return "new menu " .. tostring(e.menu) end
    return string.format("[%s] %s -> %s", e.menu or "Tools",
      e.add or e.label or "?", e.cmd or "?")
  end

  if sub == "list" or sub == "ls" then
    local list = loadList()
    if not list then return end
    if #list == 0 then
      o("No menu edits in " .. path .. ".", T.dim)
      o("Add one:  menu add <label> <command...> [in <Menu>]", T.dim)
      o("Machine-wide instead of just you:  menu add ... --system", T.dim)
      return
    end
    o("Menu edits (" .. path .. "):", T.title)
    for i, e in ipairs(list) do
      o(string.format("  %d. %s", i, describe(e)), T.fg)
    end

  -- ── The bar as it currently IS ────────────────────────────
  -- The point of `show`: the operator asked for the bar to be
  -- adjustable, and the first thing you need in order to adjust
  -- something is to see what it currently says. `list` shows your
  -- EDITS; this shows the RESULT, built-ins included.
  elseif sub == "show" then
    local okD, dm = pcall(require, "shell.panels.draw")
    if not okD or not dm or not dm.buildMenuDefs then
      o("Menu system unavailable.", T.error); return
    end
    for _, m in ipairs(dm.buildMenuDefs(S)) do
      o(m.label, T.title)
      for _, it in ipairs(m.items) do
        if it.sep then o("    ---", T.dim)
        else
          o(string.format("    %-20s %s", it.label,
            (it.action or ""):match("^run:(.+)$") or (it.action or "")), T.fg)
        end
      end
    end
    o("Change it with: menu add|remove|rename|move  (add --system for everyone)", T.dim)

  elseif sub == "rename" or sub == "move" then
    -- rename <from> <to>   |   move <item> <Menu>
    local a, b = args[2], args[3]
    if not (a and b) then
      o("Usage: menu " .. sub .. " <name> <" .. (sub == "rename" and "new name" or "Menu") .. ">", T.dim)
      return
    end
    if sub == "rename" then
      a = onBar(a, false, true)
      if not a then notThere(args[2], "menu or item"); return end
      if #b == 0 or #b > 24 then o("A name is 1 to 24 characters.", T.error); return end
    else
      local isMenu
      a, isMenu = onBar(a)
      if not a or isMenu then notThere(args[2], "item"); return end
      b = onBar(b, true)
      if not b then notThere(args[3], "menu"); return end
    end
    local list = loadList()
    if not list then return end
    list[#list + 1] = (sub == "rename") and { rename = a, to = b } or { move = a, menu = b }
    if saveList(list) then rebuild(); o("Saved. " .. describe(list[#list]), T.highlight) end

  elseif sub == "hide" then
    -- Removing a BUILT-IN is an edit, not a deletion from the list —
    -- the built-ins live in code, so "hide" is the honest verb.
    local target = args[2]
    if not target then
      o("Usage: menu hide <item or Menu name>", T.dim)
      o("Hides a built-in entry. 'menu reset' brings everything back.", T.dim)
      return
    end
    local label, isMenu = onBar(target, args[3] == "menu")
    if not label then notThere(target, args[3] == "menu" and "menu" or "menu or item"); return end
    local list = loadList()
    if not list then return end
    list[#list + 1] = { remove = label, menu = isMenu or nil }
    if saveList(list) then
      rebuild()
      o("Hidden: " .. label .. (isMenu and " (the whole menu)" or ""), T.highlight)
    end

  elseif sub == "reset" then
    if saveList({}) then
      rebuild()
      o("Menu reset to the built-in bar (" .. path .. " cleared).", T.highlight)
    end

  elseif sub == "add" then
    local label = args[2]
    if not label or not args[3] then
      o("Usage: menu add <label> <command...> [in <Menu>]", T.dim)
      o("  e.g. menu add Tetris tetris   |   menu add Disk df in System", T.dim)
      return
    end
    local cmd = helpers.lineArg(S, args, 3)
    local targetMenu = cmd:match("%s+in%s+(%S+)%s*$")
    if targetMenu then cmd = cmd:gsub("%s+in%s+%S+%s*$", "") end
    if #label > 24 then o("Label too long (max 24).", T.error); return end
    if #cmd == 0 or #cmd > 200 then o("Command empty or too long.", T.error); return end
    local list = loadList()
    if not list then return end
    list[#list + 1] = { label = label, cmd = cmd, menu = targetMenu or "Tools" }
    if saveList(list) then
      rebuild()
      -- A menu that is not on the bar puts it in Custom (draw.lua).
      local into = onBar(targetMenu or "Tools", true)
      o(string.format("Added '%s' -> %s  (menu: %s)", label, cmd, into or "Custom"), T.highlight)
      if not into then o("There is no menu '" .. (targetMenu or "Tools") .. "' on the bar.", T.warning) end
    end
  elseif sub == "remove" or sub == "rm" or sub == "del" then
    local n = tonumber(args[2])
    local list = loadList()
    if not list then return end
    if not n or not list[n] then
      o("Usage: menu remove <#>   (see 'menu list')", T.error); return
    end
    local rem = table.remove(list, n)
    if saveList(list) then
      rebuild()
      o("Undone: " .. describe(rem), T.highlight)
    end
  else
    o("menu — adjust the menu bar", T.title)
    o("  menu show                     The bar as it is right now", T.fg)
    o("  menu list                     Your edits to it", T.fg)
    o("  menu add <label> <cmd...> [in <Menu>]", T.fg)
    o("  menu hide <item|Menu> [menu]  Hide a built-in entry", T.fg)
    o("  menu rename <name> <new>      Rename a menu or an item", T.fg)
    o("  menu move <item> <Menu>       Move an item to another menu", T.fg)
    o("  menu remove <#>               Undo one of your edits", T.fg)
    o("  menu reset                    Back to the built-in bar", T.fg)
    o("Add --system to any of these to change the bar for EVERY user", T.dim)
    o("(/etc/menu.cfg, admin-only) instead of just yourself.", T.dim)
  end
end
