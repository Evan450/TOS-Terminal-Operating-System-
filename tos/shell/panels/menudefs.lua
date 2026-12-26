-- SPDX-License-Identifier: GPL-3.0-or-later
-- Copyright (C) 2026 Discover! Interactive
-- ╔══════════════════════════════════════════════════════╗
-- ║  TOS Shell - what is on the menu bar                 ║
-- ║                                                      ║
-- ║  The general menus, and the edits a person or the    ║
-- ║  machine makes to them. Loaded when the bar is       ║
-- ║  built (at login, and by `menu`) and given back.     ║
-- ║  A tab's own menus come from its app (apps.lua).     ║
-- ╚══════════════════════════════════════════════════════╝

local M = {}

-- #REV — reorganized so each item sits where it logically belongs, and the
-- system is MODULAR: any item may carry `action = "run:<command>"` to run an
-- arbitrary shell command, and per-user items from ~/.menu.cfg are merged in
-- by M.build(). The old File→Quit was removed (power actions live under
-- System now); F10 still opens the power menu directly.
--
-- Action conventions:
--   action = "<name>"      a built-in handled by menus.execute
--   action = "run:<cmd>"   run <cmd> through the shell executor (modular)
--   action = "desk:<verb>" do that to the Desktop (home.act)
--
-- `on` says where a menu belongs: "tiles" and "files" are Home's two views,
-- and a tab's app can name one of its own (draw.menus). Its items are on the bar
-- there and nowhere else. Without `on` they always are.
--
-- `cmd` is what does the same at the prompt: it is shown beside the item and on
-- the last row (menubar.lua). A "run:" action and one named like its command
-- need none. `tile` is for what is done to the selected tile: NAME is then its
-- name. `file` is the same for the file that is lit in the list, and FILE.
--
-- `yields`: which menu goes first where a tab has menus of its own and there
-- is no room for all (draw.menus). 0 is never.
--
-- A function, and not a table to copy: this file is given back as soon as the
-- bar is built, and what it made is the session's own.
local function base() return {
  { label = "Desktop", on = "tiles", items = {
    { label = "Open",              action = "desk:open",   key = "Enter", cmd = "desktop open NAME", tile = true },
    { label = "Move",              action = "desk:move",   key = "F6", cmd = "desktop move NAME PLACE", tile = true },
    { label = "Name and Sign",     action = "desk:edit",   cmd = "desktop rename NAME NEW", tile = true },
    { label = "Hide",              action = "desk:hide",   key = "F8", cmd = "desktop hide NAME", tile = true },
    { sep = true },
    { label = "New Shortcut",      action = "desk:new",    key = "F7", cmd = "desktop add NAME COMMAND" },
    { label = "From Last Command", action = "desk:last",   cmd = "desktop last" },
    { label = "Hidden Tiles",      action = "desk:hidden", cmd = "desktop show NAME" },
    { sep = true },
    { label = "Reset Desktop",     action = "desk:reset",  cmd = "desktop reset" },
    { label = "File List",         action = "desk:files",  key = "F2" },
  }},
  { label = "File", on = "files", items = {
    { label = "New File",      action = "newfile", cmd = "touch NAME" },
    { label = "New Directory", action = "mkdir",   key = "F7", cmd = "mkdir NAME" },
    { label = "Rename",        action = "rename",  cmd = "mv FILE NEW", file = true },
    { label = "Delete",        action = "delete",  key = "F8", cmd = "rm FILE", file = true },
    { sep = true },
    { label = "Make Shortcut", action = "desk:file", cmd = "desktop add NAME open FILE", file = true },
    { label = "Refresh",       action = "refresh" },
  }},
  { label = "View", on = "files", items = {
    { label = "View File",     action = "viewfile", key = "F3", cmd = "cat FILE", file = true },
    { label = "Edit File",     action = "editfile", cmd = "edit FILE", file = true },
  }},
  { label = "Tools", yields = 1, items = {
    { label = "Lua REPL",      action = "lua" },
    { label = "Verify System", action = "verify" },
    { label = "Flash EEPROM",  action = "flash", cmd = "flash FILE" },
    { sep = true },
    -- Added 2026-08-11. The bar had not been touched since it was
    -- written, so a year of new commands were reachable only by typing
    -- them — which for a discovery surface is the whole failure.
    { label = "Packages",      action = "run:pkg" },
    { label = "Repair (SRM)",  action = "run:srm" },
    { label = "Diagnostics",   action = "run:doctor" },
  }},
  { label = "System", yields = 3, items = {
    { label = "Desktop",    action = "run:desktop", on = "files" },
    { label = "Processes",  action = "ps" },
    { label = "Memory",     action = "mem" },
    { label = "Hardware",   action = "hw" },
    { label = "Disk Usage", action = "df" },
    { label = "System Log", action = "log" },
    { sep = true },
    -- The other interface. It is a first-class way to use the machine,
    -- not a fallback, so it belongs in a menu rather than only in the
    -- quit prompt.
    { label = "CLI Mode",   action = "run:cli" },
    { sep = true },
    { label = "Log Out",    action = "logout" },
    { label = "Reboot",     action = "reboot" },
    { label = "Shut Down",  action = "shutdown" },
  }},
  { label = "Settings", yields = 2, items = {
    { label = "Settings App", action = "run:settings" },
    { label = "Theme",      action = "run:theme list" },
    { label = "Status Bar", action = "statusbar_cfg", cmd = "settings" },
    { label = "Menu Bar",   action = "run:menu" },
    { label = "Boot Settings", action = "run:bootsettings" },
  }},
  -- Help is the rightmost menu by convention. Every entry maps to an
  -- existing guest-accessible command (help/man/tutorial/about) or, for
  -- "Keyboard Shortcuts", opens a read-only key reference — so the menu is
  -- safe for any tier and exists purely to make discovery easier for new
  -- users who don't yet know the function-key bindings.
  { label = "Help", yields = 0, items = {
    { label = "Find an Action",     action = "run:actions" },
    { label = "Quick Help",         action = "help",     key = "F1" },
    { label = "Keyboard Shortcuts", action = "keyhelp", cmd = "keys" },
    { label = "Manual Pages",       action = "man" },
    { sep = true },
    { label = "Tutorial",           action = "tutorial" },
    { label = "About TOS",          action = "about" },
  }},
} end

-- An item belongs where its menu does, unless it says otherwise.
local function fresh()
  local menus = base()
  for _, m in ipairs(menus) do
    for _, it in ipairs(m.items) do it.on = it.on or m.on end
  end
  return menus
end

-- ============================================================
-- Operator control over the bar
-- ============================================================
--! Two files, applied in this order, both decoded as DATA (never
--! load()ed — a menu config can arrive on a floppy in someone's home
--! directory):
--!
--!   /etc/menu.cfg    system-wide. Admin-writable via securefs, so it is
--!                    the machine's bar: every user sees it.
--!   ~/.menu.cfg      per-user, layered on top.
--!
--! Each file is a LIST OF EDITS, and the reason it is edits rather than a
--! whole replacement bar is that a replacement goes stale the moment TOS
--! adds a command — which is exactly how the built-in set came to be a
--! year out of date. An edit list survives an upgrade.
--!
--!   { label = "Tetris", cmd = "tetris", menu = "Tools" }   -- add (legacy shape)
--!   { add    = "Tetris", cmd = "tetris", menu = "Tools", after = "Lua REPL" }
--!   { remove = "Flash EEPROM" }              -- an item, by label
--!   { remove = "Help", menu = true }         -- a whole top-level menu
--!   { rename = "Tools", to = "Utilities" }   -- a menu or an item
--!   { move   = "Desktop", menu = "Tools" }   -- item to another menu
--!   { menu   = "Reactor", after = "System" } -- a new empty top-level menu
--!
--! The legacy add shape is kept working byte-for-byte: `menu` config
--! files written before this existed must not break, and an operator who
--! only ever wanted "put my command in a drop-down" should not have to
--! learn the rest of it.

local function findMenu(menus, label)
  for i, m in ipairs(menus) do
    if m.label == label then return m, i end
  end
end

local function findItem(menus, label)
  for _, m in ipairs(menus) do
    for i, it in ipairs(m.items) do
      if it.label == label then return it, i, m end
    end
  end
end

--- Apply one edit to `menus`. Unknown or malformed edits are IGNORED
--- rather than fatal: a typo in a menu config must not cost the operator
--- their menu bar, which is the surface they would use to fix it.
local function applyEdit(menus, e)
  if type(e) ~= "table" then return end
  local function str(v, max)
    return (type(v) == "string" and #v > 0 and #v <= (max or 24)) and v or nil
  end

  -- ── remove ───────────────────────────────────────────────
  if e.remove ~= nil then
    local target = str(e.remove, 32)
    if not target then return end
    if e.menu == true then
      local _, idx = findMenu(menus, target)
      if idx then table.remove(menus, idx) end
    else
      local _, idx, owner = findItem(menus, target)
      if owner then table.remove(owner.items, idx) end
    end
    return
  end

  -- ── rename ───────────────────────────────────────────────
  if e.rename ~= nil then
    local from, to = str(e.rename, 32), str(e.to, 24)
    if not (from and to) then return end
    local m = findMenu(menus, from)
    if m then m.label = to; return end
    local it = findItem(menus, from)
    if it then it.label = to end
    return
  end

  -- ── move an item to another menu ──────────────────────────
  if e.move ~= nil then
    local target, dest = str(e.move, 32), str(e.menu, 24)
    if not (target and dest) then return end
    local it, idx, owner = findItem(menus, target)
    local into = findMenu(menus, dest)
    if it and owner and into then
      table.remove(owner.items, idx)
      into.items[#into.items + 1] = it
    end
    return
  end

  -- ── a new empty top-level menu ────────────────────────────
  if e.menu ~= nil and e.cmd == nil and e.label == nil and e.add == nil then
    local name = str(e.menu, 24)
    if not name or findMenu(menus, name) then return end
    local newM = { label = name, items = {} }
    local _, at = findMenu(menus, str(e.after, 24) or "")
    if at then table.insert(menus, at + 1, newM)
    else table.insert(menus, math.max(1, #menus), newM) end   -- before Help
    return
  end

  -- ── add an item (the legacy shape, plus `after` placement) ─
  local label = str(e.add, 24) or str(e.label, 24)
  local cmd   = (type(e.cmd) == "string" and #e.cmd > 0 and #e.cmd <= 200) and e.cmd or nil
  if not (label and cmd) then return end
  local target = findMenu(menus, e.menu or "")
  if not target then
    target = findMenu(menus, "Custom")
    if not target then
      target = { label = "Custom", items = {} }
      table.insert(menus, math.max(1, #menus), target)   -- before Help
    end
  end
  local item = { label = label, action = "run:" .. cmd }
  local _, at, owner = findItem(menus, str(e.after, 32) or "")
  if at and owner == target then
    table.insert(target.items, at + 1, item)
  else
    target.items[#target.items + 1] = item
  end
end

local function applyConfig(menus, S, path)
  if not (S and S.F and S.F.exists and S.F.exists(path)) then return end
  local data = S.F.readFile(path)
  local okS, ser = pcall(require, "kernel.serialize")
  if not (data and okS and ser and ser.decode) then return end
  local okD, list = pcall(ser.decode, data, { maxBytes = 8192 })
  if not okD or type(list) ~= "table" then return end
  for _, e in ipairs(list) do applyEdit(menus, e) end
end

--- Build the menu set for a session: the built-ins, then the machine's
--- /etc/menu.cfg, then the user's ~/.menu.cfg (not with `systemOnly`).
function M.build(S, systemOnly)
  local menus = fresh()
  applyConfig(menus, S, "/etc/menu.cfg")
  if S and S.who and not systemOnly then
    local home = (S.who == "root") and "/root" or ("/home/" .. S.who)
    applyConfig(menus, S, home .. "/.menu.cfg")
  end
  -- A bar with nothing on it is unusable and unfixable from the UI. If
  -- an edit list removed everything, fall back to the built-ins and let
  -- the operator try again — the alternative is a machine you have to
  -- repair from another seat.
  -- "Nothing" is counted over the file list: the Desktop menu is not there.
  for _, m in ipairs(menus) do if m.on ~= "tiles" then return menus end end
  return fresh()
end

return M
