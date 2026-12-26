-- SPDX-License-Identifier: GPL-3.0-or-later
-- Copyright (C) 2026 Discover! Interactive
-- ╔══════════════════════════════════════════════════════════╗
-- ║  TOS Shell - which tiles there are                       ║
-- ║                                                          ║
-- ║  The built-in ones this person may use, the entries of   ║
-- ║  ~/.launcher.cfg and the commands packages brought, and  ║
-- ║  what ~/.desktop.cfg says about them. desktop.lua draws  ║
-- ║  them and desktopcmd.lua lists them.                     ║
-- ║                                                          ║
-- ║  Apart from the drawing because the command line of a    ║
-- ║  1 MB machine has room for this and not for that.        ║
-- ╚══════════════════════════════════════════════════════════╝

local M = {}

-- Show at most this many package-provided tiles; the footer says how
-- many more exist so the cap is never silent.
local MAX_PKG_APPS = 24

-- ============================================================
-- App model (pure given deps — unit-tested off-box)
-- ============================================================

-- Built-in tiles, in display order. `cmd` entries dispatch through the
-- shell executor and are gated by the command registry's tier + needs;
-- `kind` entries are handled by the desktop itself.
local BUILTINS = {
  { id = "files",    label = "Files",    glyph = "≡", kind = "tab",
    hint = "File browser and command prompt" },
  { id = "monitor",  label = "Monitor",  glyph = "▒", cmd = "monitor",
    hint = "Live processes, services, memory" },
  { id = "chat",     label = "Chat",     glyph = "»", cmd = "chat",
    hint = "Network chat" },
  { id = "mail",     label = "Mail",     glyph = "@", cmd = "mail",
    hint = "Mesh email inbox" },
  { id = "helper",   label = "Helper",   glyph = "*", cmd = "helper",
    hint = "What you usually do now" },
  -- (v1.4.0 consolidation: the Launcher tile is gone — the Desktop IS
  -- the menu surface now. Its surviving unique feature, the keycard
  -- menu, is the tape-menu tile below, auto-hidden without a drive.)
  { id = "settings", label = "Settings", glyph = "§", kind = "settings",
    hint = "Theme, status bar, desktop, system" },
  { id = "tapemenu", label = "Tape Menu", glyph = "▓", cmd = "tape-menu",
    hint = "Personal command menu from your identity tape" },
  { id = "help",     label = "Help",     glyph = "?", cmd = "help",
    hint = "Command reference" },
  { id = "tutorial", label = "Tutorial", glyph = "¶", cmd = "tutorial",
    hint = "Replay the welcome walkthrough" },
  { id = "logout",   label = "Log Out",  glyph = "«", kind = "logout",
    hint = "End this session" },
  -- After the ones there were: Alt and a digit opens them by their place.
  { id = "actions",  label = "Actions",  glyph = "►", cmd = "actions",
    hint = "What can be done, without knowing the command" },
}

--- Build the app list. deps = {
---   entry       = fn(name) -> { tier, help } | nil   (command registry)
---   needMet     = fn(token) -> bool                  (live availability)
---   needs       = { cmd = token, ... }
---   pkgCommands = { name = path, ... }               (installed pkg cmds)
---   userTier    = number
---   translate   = fn(key, default) -> string         (i18n.t; optional)
---   home        = bool   building for the MERGED Home surface
---   known       = { [id] = line }  what ~/.desktop.cfg says about a tile
--- }
--- Returns (apps, droppedCount). Pure — no requires, no globals.
function M.buildApps(deps)
  deps = deps or {}
  local entry    = deps.entry or function() return nil end
  local needMet  = deps.needMet or function() return true end
  local needs    = deps.needs or {}
  local userTier = deps.userTier or 0
  local tr       = deps.translate or function(_, default) return default end

  local apps = {}
  local builtinCmd = {}
  for _, b in ipairs(BUILTINS) do
    local keep = true
    -- On Home the file browser is a VIEW, one F2 away and named in the
    -- legend two rows below the grid. A tile for it would spend a tile
    -- slot restating a key the operator can already see.
    if deps.home and b.kind == "tab" then keep = false end
    if keep and b.cmd then
      builtinCmd[b.cmd] = true
      local e = entry(b.cmd)
      if e and (e.tier or 0) > userTier then keep = false end
      if keep and not needMet(needs[b.cmd]) then keep = false end
    end
    if keep then
      -- Clone (never hand out the shared BUILTINS row) with translated
      -- label/hint; English defaults stay inline in BUILTINS.
      apps[#apps + 1] = {
        id = b.id, kind = b.kind, cmd = b.cmd, glyph = b.glyph,
        label = tr("desktop." .. b.id, b.label),
        hint  = tr("desktop." .. b.id .. ".hint", b.hint),
      }
    end
  end

  -- Personal tiles (v1.4.0: absorbed from the retired launcher) — flat
  -- {label, run} entries from ~/.launcher.cfg become tiles, so an
  -- operator's hand-built menu lives on the Desktop now. Validated and
  -- bounded by the caller (launcher.normalizeMenu); submenu entries are
  -- skipped (tiles are flat by design).
  local taken = {}
  for i, e in ipairs(deps.personal or {}) do
    if i > 12 then break end
    local id = "my:" .. e.label
    while taken[id] do id = id .. "'" end      -- two of one name are two tiles
    taken[id] = true
    apps[#apps + 1] = {
      id = id, label = tostring(e.label), glyph = "◆",
      cmd = e.run, personal = true,
      hint = tr("desktop.my.hint", "From your ~/.launcher.cfg menu"),
    }
  end

  -- Package-provided commands become tiles too — that's the point of a
  -- desktop: an installed program should be visible, not memorized.
  local names = {}
  for name in pairs(deps.pkgCommands or {}) do
    if type(name) == "string" and not builtinCmd[name] then
      names[#names + 1] = name
    end
  end
  table.sort(names)
  -- Who chose a place for one sees it, whatever its name begins with; the
  -- cap is for the ones nobody has looked at. A hidden one takes no room.
  local known, kept, count = deps.known or {}, {}, 0
  for _, name in ipairs(names) do
    local e = known["pkg:" .. name]
    if e and (e.hidden or e.at) then
      kept[name] = true
      if not e.hidden then count = count + 1 end
    end
  end
  local dropped = 0
  for _, name in ipairs(names) do
    if not kept[name] then
      if count < MAX_PKG_APPS then kept[name] = true; count = count + 1
      else dropped = dropped + 1 end
    end
    if kept[name] then
      apps[#apps + 1] = {
        id = "pkg:" .. name, label = name:sub(1, 24), glyph = "•",
        cmd = name, pkg = true,
        hint = tr("desktop.pkg.hint", "Installed package command"),
      }
    end
  end
  return apps, dropped
end

-- ============================================================
-- What there is right now
-- ============================================================

local function helpersMod()
  local ok, h = pcall(require, "shell.panels.helpers")
  return ok and h or nil
end

local function liveDeps(S)
  local d = { userTier = S.userTier or 0 }
  local okC, commandsMod = pcall(require, "shell.panels.commands")
  if okC and commandsMod then
    d.entry   = commandsMod.entry
    d.needMet = commandsMod.needMet
    d.needs   = commandsMod.NEEDS
  end
  local okI, i18nMod = pcall(require, "kernel.i18n")
  if okI and i18nMod and i18nMod.t then d.translate = i18nMod.t end
  -- Personal menu entries (~/.launcher.cfg): flat run-items become
  -- tiles. normalizeMenu bounds/validates every field, so a malformed
  -- or hostile file yields tiles or nothing — never code.
  d.personal = {}
  pcall(function()
    local cfgPath = helpersMod().homeOf(S) .. "/.launcher.cfg"
    if not (S.F and S.F.exists and S.F.exists(cfgPath)) then return end
    local raw = S.F.readFile and S.F.readFile(cfgPath)
    if not raw or #raw == 0 or #raw > 8192 then return end
    local okSer, ser = pcall(require, "kernel.serialize")
    local okL, L = pcall(require, "shell.launcher")
    if not (okSer and ser and ser.decode and okL and L and L.normalizeMenu) then return end
    local okD, parsed = pcall(ser.decode, raw, { maxBytes = 8192 })
    if not okD then return end
    local menu = L.normalizeMenu(parsed)
    for _, item in ipairs(menu.items or {}) do
      if item.run then d.personal[#d.personal + 1] = { label = item.label, run = item.run } end
    end
  end)
  d.pkgCommands = {}
  -- Only where a package could be installed (helpers.mayHavePackages).
  local H = helpersMod()
  local okP, pkgMod = false, nil
  if not (H and H.mayHavePackages) or H.mayHavePackages() then
    okP, pkgMod = pcall(require, "kernel.pkg")
  end
  if okP and pkgMod and pkgMod.commands then
    local okL, list = pcall(pkgMod.commands)
    if okL and type(list) == "table" then d.pkgCommands = list end
  end
  return d
end

--- What this person arranged, or nil where there is no such file: then what
--- reads one is not loaded at all, and that is most seats.
local function layout(S)
  local ok, there = pcall(function()
    return S.F.exists(helpersMod().homeOf(S) .. "/.desktop.cfg") or S.F.exists("/etc/desktop.cfg")
  end)
  if not (ok and there) then return nil end
  local okM, model = pcall(require, "shell.panels.deskmodel")
  if not okM then return nil, "there is no memory left to read it" end
  return model.read(S)
end

--- Everything there is to put on the Desktop, in the order it comes in:
--- tiles, how many more package commands there are, the layout, and why there
--- is none when there should be. `home`: for Home, which has no Files tile.
function M.gather(S, home)
  local deps = liveDeps(S)
  deps.home = home or false
  local cfg, why = layout(S)
  if cfg then
    deps.known = {}
    for _, e in ipairs(cfg.tiles) do deps.known[e.id] = e end
  end
  local apps, dropped = M.buildApps(deps)
  return apps, dropped, cfg, why
end

--- The columns and rows of tiles on a screen like S's, or nil for a list:
--- what ui.tileGrid gives Home, or the Desktop tab (`split`), without drawing.
--- (test_desktop_command.lua compares them)
function M.shape(S, split)
  local h = S.TILE_H or S.H - 7
  if (S.tier or 1) < 2 or S.W < 46 or h < (split and 7 or 4) then return nil end
  local w, th = S.W >= 120 and 18 or 14, S.H >= 40 and 5 or 4
  return { math.max(1, math.floor(S.W / (w + 2))), math.max(1, math.floor((h + 1) / (th + 1))) }
end

return M
