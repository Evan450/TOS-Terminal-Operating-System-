-- SPDX-License-Identifier: GPL-3.0-or-later
-- Copyright (C) 2026 Discover! Interactive
-- ╔═════════════════════════════════════════════════════╗
-- ║  TOS Shell - Panels Widgets                         ║
-- ║  Syntax highlighting + status bar widget defs       ║
-- ╚═════════════════════════════════════════════════════╝

local helpers = require("shell.panels.helpers")
local M = {}

-- Syntax highlighting (lazy-loaded)
local syntaxMod = nil

function M.getSyntax(S)
  if syntaxMod == nil then
    if S.tier >= 2 then
      local ok, mod = pcall(require, "shell.syntax")
      syntaxMod = ok and mod or false
    else
      syntaxMod = false
    end
  end
  return syntaxMod
end

-- ── Status bar widgets ────────────────────────────

function M.makeWidgetDefs(S)
  local F = S.F
  local K = S.K
  local defs = {
    memory = helpers.freeShown,
    disk = function()
      local mnts = F.mounts and F.mounts() or {}
      for _, m in ipairs(mnts) do
        if m.mountPoint == "/" then
          local free = (m.total or 0) - (m.used or 0)
          -- helpers is required once at module scope above now; this
          -- closure runs on every status-bar repaint (every keystroke,
          -- not just a 1s clock tick), and was require()ing afresh every
          -- time while every sibling widget in this table touches only
          -- already-cached locals.
          return helpers.fmtSz(free)
        end
      end
      return "?"
    end,
    clock = function()
      local ok2, t = pcall(os.date, "*t")
      if ok2 and t then return string.format("%02d:%02d", t.hour, t.min) end
      return "--:--"
    end,
    user = function()
      return S.who
    end,
    uptime = function()
      local up = K.uptime()
      local h2 = math.floor(up / 3600)
      local m2 = math.floor((up % 3600) / 60)
      return string.format("%dh%dm", h2, m2)
    end,
    battery = function()
      local pm = _G._TOS and _G._TOS.power
      if pm and pm.isActive() then
        return pm.level() .. "%"
      end
      return nil  -- nil = don't show this widget
    end,
    -- Which half of Home drew last. With one tab carrying two views, the
    -- chip zone no longer answers "where am I" — a chip that reads "Home"
    -- is true in both — so the bar does. It is an ordinary widget, which
    -- means it is checkbox-configurable in Settings → Status Bar like any
    -- other, and it reports nothing in split mode where the tab chips
    -- already say which surface is up.
    view = function()
      local okH, home = pcall(require, "shell.panels.home")
      if not (okH and home and home.enabled(S)) then return nil end
      return home.isTiles(S) and "TILES" or "FILES"
    end,
  }
  return defs
end

--- What this person picked for the bar: ~/.statusbar.cfg, read once a login
--- because the bar is drawn at every key. nil if they never did.
--! It was /etc/tos.cfg, for everybody: whoever ticked a box changed the bar of
--! everyone else on the machine, for good. That is only what those who picked
--! nothing get now, and an administrator sets it. (test_guest_session.lua)
local function ownList(S)
  if S.ownWidgets == nil then
    local path = helpers.homeOf(S) .. "/.statusbar.cfg"
    local t = helpers.liveTier(S) >= 1 and S.F and S.F.exists(path) and helpers.loadOwnList(S, path)
    S.ownWidgets = type(t) == "table" and type(t.widgets) == "table" and t.widgets or false
  end
  return S.ownWidgets or nil
end

--- Pick them. A guest's lasts until they log out. Returns what to say, as a
--- { text, colour } line.
function M.setWidgetList(S, list)
  S.ownWidgets = list
  if helpers.liveTier(S) < 1 then return { "Status bar updated, until you log out", S.T.highlight } end
  local ok, saved, why = pcall(S.F.writeFileAtomic, helpers.homeOf(S) .. "/.statusbar.cfg",
    require("kernel.serialize").encode({ widgets = list }))
  if ok and saved then return { "Status bar updated", S.T.highlight } end
  return { "~/.statusbar.cfg could not be saved (" .. tostring(ok and why or saved or "the write was refused")
    .. "), so this lasts until you log out.", S.T.warning }
end

--- Give the bar of the person here to everyone who picked none.
function M.setForAll(S)
  if helpers.liveTier(S) < 2 then return { "Only an administrator can", S.T.error } end
  if not (S.SC and S.SC.set) then return { "Config unavailable", S.T.error } end
  S.SC.set("statusbar_widgets", M.getWidgetList(S))
  local saved, why = helpers.saveConfig(S.SC)
  return saved and { "Everyone who picked none of their own has this bar now", S.T.highlight } or { why, S.T.warning }
end

function M.getWidgetList(S)
  local cfg = ownList(S) or S.SC and S.SC.get("statusbar_widgets")
  if type(cfg) == "table" then return cfg end
  local pm = _G._TOS and _G._TOS.power
  if pm and pm.isActive() then
    return { "battery", "memory", "disk", "view" }
  end
  return { "memory", "disk", "view" }
end

--- The widgets this person picked as one line, without the one called `skip`.
function M.line(S, defs, skip)
  local parts = {}
  for _, name in ipairs(M.getWidgetList(S)) do
    local fn = name ~= skip and defs[name]
    local ok, val
    if fn then ok, val = pcall(fn) end
    if ok and val then parts[#parts + 1] = name:sub(1, 1):upper() .. name:sub(2) .. ":" .. val end
  end
  return table.concat(parts, " │ ")
end

-- #SEC C15 — one-shot per panels-session cache. The previous version
-- re-scanned /etc/widgets on every status-bar redraw, repeatedly handing
-- attacker-writable Lua to `load()`. We cache the result keyed by the
-- shell session object so a single panels run loads once. An admin
-- installing a new widget has to log out and back in to pick it up —
-- this is acceptable for what is effectively privileged shell extension.
local _widgetCache = setmetatable({}, { __mode = "k" })

function M.loadCustomWidgets(S, widgetDefs)
  if _widgetCache[S] then return end
  _widgetCache[S] = true

  local F = S.F
  if not F.isDirectory("/etc/widgets") then return end

  -- #SEC C15 — read access must be granted to the current session.
  -- Without this gate, a guest-tier shell would still trigger every
  -- widget body to `load()`. Use the session-aware probe so a denied
  -- read doesn't even surface the widget existence.
  local U = S.U
  local st = S.st
  local function silentCanRead(p)
    if not U or not U.canAccessAs then return true end
    -- #SEC CR-9 — resolve the seat-bound session token first; only fall
    -- back to currentSession() when there's no token. Passing the raw
    -- token (the old `or st`) to canAccessAs silently failed every check.
    local sess = (st and U.getSession and U.getSession(st))
      or (U.currentSession and U.currentSession())
    local ok = U.canAccessAs(sess, p, "r")
    return ok
  end
  if not silentCanRead("/etc/widgets") then return end

  local ok, list = pcall(F.list, "/etc/widgets")
  if not ok or not list then return end
  local items = {}
  if type(list) == "table" then items = list
  elseif type(list) == "function" then for n in list do items[#items + 1] = n end end
  -- Hard cap on widget count so an attacker can't drop 10000 tiny .lua
  -- files into /etc/widgets and force the kernel through that many
  -- load() calls on first boot.
  local MAX_WIDGETS = 32
  local loaded = 0
  for _, n in ipairs(items) do
    if loaded >= MAX_WIDGETS then break end
    if n:match("%.lua$") then
      local wname = n:gsub("%.lua$", "")
      if not widgetDefs[wname] then
        local full = "/etc/widgets/" .. n
        if silentCanRead(full) then
          local data = F.readFile(full)
          if data and #data <= 8192 then
            local fn, _ = load(data, "=widget:" .. wname, "t", {})
            if fn then
              local ok2, widget = pcall(fn)
              if ok2 and type(widget) == "function" then
                widgetDefs[wname] = widget
                loaded = loaded + 1
              end
            end
          end
        end
      end
    end
  end
end

return M
