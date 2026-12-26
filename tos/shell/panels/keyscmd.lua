-- SPDX-License-Identifier: GPL-3.0-or-later
-- Copyright (C) 2026 Discover! Interactive
-- ╔══════════════════════════════════════════════════════════╗
-- ║  TOS Shell - the `keys` command                          ║
-- ║                                                          ║
-- ║  Shows and rebinds the standard shortcuts (shell/keys.lua),║
-- ║  in ~/.keys.cfg or, for everybody, in /etc/keys.cfg.     ║
-- ╚══════════════════════════════════════════════════════════╝

return function(S, helpers, args, o)
  local T = S.T
  local okK, K2 = pcall(require, "shell.keys")
  if not okK or not K2 then o("Keybind module unavailable.", T.error); return end
  local sub = (args[1] or "list"):lower()

  local system = false
  for i = 2, #args do
    if args[i] == "--system" then system = true; table.remove(args, i); break end
  end
  local home = (S.who == "root") and "/root" or ("/home/" .. (S.who or ""))
  local path = system and "/etc/keys.cfg" or (home .. "/.keys.cfg")

  --- nil: there is a list and it cannot be read, so it is left alone.
  local function loadCfg()
    local t, why = helpers.loadOwnList(S, path)
    if not t then
      o("Nothing changed: " .. path .. ": " .. why .. ". 'keys reset' starts it over.", T.error)
    end
    return t
  end
  local function saveCfg(t)
    local ok2 = helpers.saveOwnList(S, path, t, o)
    if ok2 then K2.reload() end
    return ok2
  end

  if sub == "list" or sub == "ls" then
    o("TOS standard shortcuts:", T.title)
    -- The keys column fits the longest binding: at 14 "Shift+Delete ^X"
    -- ran into its own description. (test_keys_list.lua)
    local rows, kw = K2.actions(S.who), 14
    for _, row in ipairs(rows) do kw = math.max(kw, #row.keys) end
    for _, row in ipairs(rows) do
      o(string.format("  %-9s %-" .. kw .. "s  %s", row.action, row.keys, row.help),
        row.isDefault and T.fg or T.highlight)
    end
    o("", T.dim)
    o("Reserved by the kernel — these cannot be rebound:", T.dim)
    for _, r in ipairs(K2.reserved()) do
      o(string.format("  %-9s %s", r.key, r.help), T.dim)
    end
    o("", T.dim)
    o("Change one:  keys set quit F4       (add --system for everyone)", T.dim)
    o("Undo:        keys reset [action]", T.dim)
    -- Say out loud what the standard buys, because the operator asked
    -- for it by name: one combination that closes anything of ours.
    local unread = {}
    for action in pairs(K2.UNREAD) do unread[#unread + 1] = action end
    table.sort(unread)
    o("TOS's programs look their keys up here.", T.dim)
    o("Not looked up by any program yet: " .. table.concat(unread, ", "), T.dim)

  elseif sub == "set" then
    local action, keyName = args[2], args[3]
    if not (action and keyName) then
      o("Usage: keys set <action> <key> [<key>...]", T.dim)
      o("  e.g. keys set quit F4      keys set find ^F", T.dim)
      o("Key names are written the way you say them: ^Q, F10, Ctrl+S, /", T.dim)
      return
    end
    if not K2.DEFAULTS[action] then
      o("No such action: " .. action .. "  (see 'keys list')", T.error); return
    end
    local names = {}
    for i = 3, #args do
      local nm = args[i]
      if not K2.parse(nm) then
        o("Not a key name: '" .. nm .. "'  (try ^Q, F10, Ctrl+S, /)", T.error); return
      end
      -- Rebinding a kernel chord produces a setting that silently does
      -- nothing, because the kernel eats the key before any program
      -- sees it. Refuse, and say which one it is.
      if K2.isReserved(nm) then
        o(nm .. " is reserved by the kernel and never reaches a program.", T.error)
        o("See 'keys list' for the reserved set.", T.dim); return
      end
      names[#names + 1] = nm
    end
    local cfg = loadCfg()
    if not cfg then return end
    cfg[action] = names
    if saveCfg(cfg) then
      o(action .. " is now " .. table.concat(names, " ")
        .. (system and "  (machine-wide)" or ""), T.highlight)
      if K2.UNREAD[action] then
        o("But no TOS program looks '" .. action .. "' up yet: their keys for it stay the same.", T.warning)
      end
    end

  elseif sub == "reset" then
    local action = args[2]
    if action then
      if not K2.DEFAULTS[action] then
        o("No such action: " .. action, T.error); return
      end
      local cfg = loadCfg()
      if not cfg then return end
      cfg[action] = nil
      if saveCfg(cfg) then o(action .. " is back to the default.", T.highlight) end
    elseif saveCfg({}) then o("All shortcuts back to the defaults.", T.highlight) end

  else
    o("keys — TOS's standard keyboard shortcuts", T.title)
    o("  keys list                     Show them", T.fg)
    o("  keys set <action> <key>...    Rebind one", T.fg)
    o("  keys reset [action]           Back to the default", T.fg)
    o("Add --system to change them for every user (/etc/keys.cfg, admin).", T.dim)
  end
end
