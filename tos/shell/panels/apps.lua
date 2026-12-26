-- SPDX-License-Identifier: GPL-3.0-or-later
-- Copyright (C) 2026 Discover! Interactive
-- ╔══════════════════════════════════════════════════════════╗
-- ║  TOS Shell - Panels App Registry                          ║
-- ║                                                            ║
-- ║  Tabs used to be a hardcoded `type` chain duplicated in    ║
-- ║  draw.lua (render) and events.lua (input). Adding an       ║
-- ║  interactive tab meant editing both. This registry lets an ║
-- ║  app register under a tab `type` and implement a small     ║
-- ║  lifecycle contract; the shell dispatches render + input   ║
-- ║  to the active tab's app.                                  ║
-- ║                                                            ║
-- ║  HYBRID app model (operator's call), both halves built:    ║
-- ║   * "inshell" -- a module the shell draws inside its own   ║
-- ║     loop: Desktop, Settings, Monitor, Chat, and the Mail   ║
-- ║     and Intercom tabs their add-ons register. Cheap; a     ║
-- ║     live one (Monitor, Chat) ticks while it is in front.   ║
-- ║   * "process" -- a running full-screen PROGRAM (the        ║
-- ║     PROGRAM_APP below). Its tab hands the seat over: the   ║
-- ║     program owns the screen while the tab is active, keeps ║
-- ║     running or freezes per its background policy when you ║
-- ║     switch away (^B), and dies with the tab (^W).          ║
-- ║  `model` names which. Input and mouse go through the same  ║
-- ║  contract for both.                                        ║
-- ╚══════════════════════════════════════════════════════════╝
--
-- App spec (all fields optional except `type`):
--   type    string    the tab.type this app owns
--   title   string|fn(tab)->string   tab label (defaults to type)
--   model   "inshell"|"process"      how it runs (default "inshell")
--   draw    fn(S, tab)               render the content area (below top bar)
--   onKey   fn(S, tab, ev)->redraw   ev = { ch=, co= }; return a redraw hint
--                                     (1/2/3) or true if handled, false/nil if not
--   onMouse fn(S, tab, ev)->redraw   ev = { kind=, x=, y=, button= }
--   onClose fn(S, tab)               cleanup when the tab closes
--   tick    fn(S, tab)               optional periodic (live/refreshing apps)
--   menus   fn(S, tab)->menus        menus of its own on row 1, before the
--                                     general ones. Asked when the menus are
--                                     opened, so what they say is true then:
--     { { label = "File", items = { ENTRY, { sep = true }, ... } }, ... }
--     ENTRY.label   what it says. A letter of the keyboard picks it
--     ENTRY.key     the key that does it, as shell.keys writes one ("^S",
--                   "F6", "Enter", "r") or an action of its table ("copy").
--                   It is shown, and choosing the entry presses it, so the
--                   tab's onKey is the only place that knows how
--     ENTRY.press   the key to press where another is shown, or none is
--     ENTRY.action  instead of a key: "run:COMMAND", or a name menus.lua has
--     ENTRY.run     instead of a key: fn(S, tab, deps)->redraw, result
--     ENTRY.cmd     what to type for the same (shown; "run:" needs none)
--     ENTRY.off     why it cannot be used now: it is grey, and says that
--   bar     { "File", ... }          their labels, where `menus` would load a
--                                     file: that waits for the first F9
--   menuOn  string                   or: it has the menus of menudefs.lua
--                                     whose `on` is this (the Desktop)
--
-- The bottom row of a tab is ui.statusRow(S, facts, keys, note).

local M = {}

local registry = {}

--- Register (or replace) an app spec. `spec.type` is required.
function M.register(spec)
  assert(type(spec) == "table" and type(spec.type) == "string",
    "app spec needs a string `type`")
  registry[spec.type] = spec
  return spec
end

-- What the shell draws and drives itself (draw.lua, events.lua) and only has
-- menus here: the editor, and a text in a tab.
local CORE = {}
for _, t in ipairs({ "edit", "view", "output" }) do
  CORE[t] = { type = t, bar = { "File", "Edit", "Search" }, menus = function(S, tab)
    return require("shell.panels.menubar").text(S, tab)
  end }
end

function M.get(t) return registry[t] or CORE[t] end
function M.has(t) return registry[t] ~= nil end

--- All registered types (for tests / introspection).
function M.types()
  local out = {}
  for t in pairs(registry) do out[#out + 1] = t end
  table.sort(out)
  return out
end

-- Built-in apps that already exist as their own modules. Registered lazily
-- (and pcall-guarded) so off-box unit tests that load draw.lua without every
-- app module still work — exactly the posture draw.lua used before.
-- `mail` resolves to /usr/lib/mailapp.lua, shipped by the mail ADD-ON
-- (stage 5) rather than the base image; the pcall below simply skips it
-- when the package isn't installed, so an add-on can register a tab app
-- exactly like a built-in one.
local BUILTINS = {
  desktop  = "shell.panels.desktop",
  settings = "shell.panels.settingsapp",
  actions  = "shell.panels.actionsapp",
  monitor  = "shell.panels.monitorapp",
  chat     = "shell.panels.chatapp",
  mail     = "mailapp",
  intercom = "intercomapp",
  helper   = "helperapp",
}

-- Forward declaration: the process-backed program app is defined near
-- the bottom of this file, but ensureBuiltins (above it) has to be able
-- to re-register it after M._reset(). Without this it would resolve as
-- a nil GLOBAL there and the re-registration would silently no-op.
local PROGRAM_APP

-- ============================================================
-- A tab that fails is one tab
-- ============================================================
--! The shell draws these and hands them their keys itself, so an error in one
--! was the shell's own: HELPER, short of memory, put the person at the login
--! screen, and the unsaved text in every other tab was gone.
--! (test_app_tab_error.lua)

--- Say so where the tab was, and what can be done.
local function drawStopped(S, tab)
  local T, D, W = S.T, S.D, S.W
  local helpers = require("shell.panels.helpers")
  D.fill(1, 2, W, S.H - 1, " ", T.fg, T.bg)
  D.set(2, 3, (tab.label or tab.type) .. " stopped:", T.error, T.bg)
  local y = 5
  for _, line in ipairs(helpers.wrapLine(tab.stopped, W - 3)) do
    if y < S.H - 2 then D.set(2, y, line, T.fg, T.bg); y = y + 1 end
  end
  D.set(2, y + 1, "The other tabs are as you left them.", T.dim, T.bg)
  require("shell.panels.ui").statusRow(S, { "stopped" }, { "Enter Try Again", "F9 Menus",
    require("shell.keys").quitHint(S.who) .. " Close" })
end

--- `fn` of a tab's module, called so that an error stays in the tab.
local function kept(fn)
  return fn and function(S, tab, ...)
    if tab.stopped then return 0 end
    local ok, draw, result = pcall(fn, S, tab, ...)
    if ok then return draw, result end
    tab.stopped = tostring(draw)
    local log = _G._TOS and _G._TOS.logObj
    if log and log.warn then log.warn("tabs", (tab.label or tab.type) .. " stopped: " .. tab.stopped) end
    return 3
  end or nil
end
M.kept = kept

-- Adapt a module's interface (draw/handleKey/handleClick/handleScroll →
-- (draw, result)) to the app contract, so events.lua and mouse.lua dispatch
-- input through the registry instead of a hardcoded per-type chain.
local function adapt(typ, mod)
  local draw, key = kept(mod.draw), kept(mod.handleKey)
  return M.register({
    type = typ, model = "inshell",
    draw = function(S, tab)
      draw(S, tab)
      if tab.stopped then drawStopped(S, tab) end
    end,
    onKey = key and function(S, tab, ev)
      if tab.stopped then
        if require("shell.keys").isQuit(ev.ch, ev.co, true, S.who) then
          require("shell.panels.tabs").close(S, S.activeTab)
        elseif ev.ch == 13 then tab.stopped = nil
        else return 0 end
        return 3
      end
      return key(S, tab, ev.ch, ev.co, { exec = ev.exec })
    end or nil,
    onMouse = kept(mod.handleClick),
    onScroll = kept(mod.handleScroll),
    -- Text from a clipboard, for an app one types into.
    onPaste = kept(mod.paste),
    -- Periodic callback (live apps like the Monitor); the event
    -- loop drives it only while the tab is front and the shell
    -- owns the screen.
    tick = kept(mod.tick),
    menuOn = mod.menuOn, bar = mod.bar,
    menus = mod.menus and function(S, tab) return not tab.stopped and mod.menus(S, tab) or {} end or nil,
    -- Lifecycle: tabs.close fires this so an app can release
    -- listeners/processes (Chat's NM.on registration).
    onClose = mod.onClose,
    _module = mod,
  })
end

--- The app of this kind of tab, its module loaded if it was not.
--! That one module and no other. Every surface asked for all of them, so
--! opening Settings loaded the Monitor, Chat, the Desktop, Mail and the
--! Intercom as well, for as long as the shell ran. (test_app_need.lua)
function M.need(t)
  local app = registry[t] or CORE[t]
  if app or not t then return app end
  if PROGRAM_APP and t == PROGRAM_APP.type then return M.register(PROGRAM_APP) end
  if not BUILTINS[t] then return nil end
  local ok, mod = pcall(require, BUILTINS[t])
  return ok and mod and mod.draw and adapt(t, mod) or nil
end

--- Load and register every one there is.
local ensured = false
function M.ensureBuiltins()
  if ensured then return end
  ensured = true
  M.need("program")
  for typ in pairs(BUILTINS) do M.need(typ) end
end

--- The last tab of this kind is closed. Where memory is short, what draws it
--- goes too; it is loaded again the next time. Not the Desktop's: Home's tiles
--- are drawn with it.
function M.release(S, t)
  if t == "desktop" or not (BUILTINS[t] and registry[t]) then return end
  for _, tab in ipairs(S.tabs) do if tab.type == t then return end end
  local ok, hal = pcall(require, "kernel.hal")
  if not ok or hal.freeMemory(300 * 1024) >= 300 * 1024 then return end
  local mod = registry[t]._module
  if not mod or mod ~= package.loaded[BUILTINS[t]] then return end
  registry[t], package.loaded[BUILTINS[t]] = nil, nil
end

-- ============================================================
-- The PROCESS-backed app: a running full-screen program
-- ============================================================
-- The "process" half of the model, and the one app whose "draw" is not a
-- draw at all: a program owns the real
-- screen, so making its tab active means HANDING THE SEAT OVER —
-- foreground its process, tell it to repaint, and stop drawing.
--
-- Lifecycle:
--   executor.handOff  creates the tab when a program is launched
--   activate (draw)   gives it the seat (F2 / clicking the chip)
--   Ctrl+B            kernel hands the seat back; events.lua moves the
--                     active tab off this one so we don't immediately
--                     hand it straight back again
--   refresh           keeps the chip honest: bracketed while the
--                     program is still running in the background,
--                     plain once the scheduler has frozen it
--   onClose           ^W / F4 kills the process
--
-- The tab carries { pid, seat, prog }. A tab whose process is gone is
-- closed on sight rather than left as a chip that does nothing.
local function procOf(tab)
  if not tab or not tab.pid then return nil, nil end
  local ok, proc = pcall(require, "kernel.process")
  if not ok or type(proc) ~= "table" or not proc.get then return nil, nil end
  local p = proc.get(tab.pid)
  if not p or (proc.STATE and p.state == proc.STATE.DEAD) then return proc, nil end
  return proc, p
end

--- The screen back to its own size after a program that asked for another
--- (executor.handOff notes it in S.fitted) and was ended from outside: killed,
--- or its tab closed. Not under one that is in front now.
local function sizeBack(S)
  if not (S and S.fitted) or S.suspendIdleDraw then return end
  S.fitted = nil
  local ok, scr = pcall(require, "kernel.screen")
  if ok and type(scr) == "table" and scr.restore then pcall(scr.restore, S.displayIdx) end
end

--- Is this program still alive? Closes its tab if not.
local function alive(S, tab)
  local proc, p = procOf(tab)
  if p then return proc, p end
  -- Gone: drop the chip. Guarded require so a headless test that never
  -- loaded tabs.lua doesn't explode here.
  local okT, tabsMod = pcall(require, "shell.panels.tabs")
  if okT and tabsMod and S and S.tabs then
    for i, t in ipairs(S.tabs) do
      if t == tab then tabsMod.close(S, i); break end
    end
  end
  sizeBack(S)
  return nil, nil
end

PROGRAM_APP = {
  type  = "program",
  model = "process",
  title = function(tab) return tab.prog or tab.label or "program" end,

  -- Activating the tab hands the program the seat.
  draw = function(S, tab)
    local proc, p = alive(S, tab)
    if not p then return end
    local seat = tab.seat or S.displayIdx
    if not seat then return end
    -- Stop painting BEFORE handing over, or this shell's own tick could
    -- land a status bar on top of the program's first frame.
    S.suspendIdleDraw = true
    if S.D and S.D.invalidate then pcall(S.D.invalidate) end
    proc.setForeground(tab.pid, seat, { kernel = true })
    ;(proc.signalKernel or proc.signal)(tab.pid, "tos_focus")
  end,

  -- Chip state (visual grammar rule 5): a backgrounded program that is
  -- still being scheduled is BUSY; once frozen it is idle. Nothing here
  -- draws — refreshTabs calls it just before the top bar is built.
  refresh = function(S, tab)
    local proc, p = alive(S, tab)
    if not p then return end
    if proc.bgState then
      local ok, state = pcall(proc.bgState, tab.pid)
      --! Busy unless FROZEN. Right after Ctrl+B the scheduler has not yet
      --! recorded when the program went to the background, and bgState
      --! answers "live" for that tick -- this read only "drowsy" as busy,
      --! so the chip came up plain, as if frozen, the moment it appeared
      --! (headless machine, 2026-10-10). A program tab exists only while
      --! its program is behind the shell, so "live" means still running.
      tab.live = ok and state ~= "frozen" or false
    end
  end,

  onClose = function(S, tab)
    local proc, p = procOf(tab)
    if proc and p then pcall(proc.kill, tab.pid, { kernel = true }); sizeBack(S) end
  end,
}
M.register(PROGRAM_APP)

--- Give every tab whose app wants it a chance to update its chip state
--- before the top bar is drawn. Cheap: only apps that define `refresh`
--- do anything, and today that is only the program app.
function M.refreshTabs(S)
  if not S or type(S.tabs) ~= "table" then return end
  -- Iterate a snapshot: refresh may CLOSE a tab (dead process), and
  -- mutating S.tabs under ipairs would skip the next one.
  local snapshot = {}
  for i, t in ipairs(S.tabs) do snapshot[i] = t end
  for _, tab in ipairs(snapshot) do
    local app = registry[tab.type]
    if app and app.refresh then pcall(app.refresh, S, tab) end
  end
end

--- Has any program chip changed state since the last call? Refreshes the
--- chips and answers true once per change, so the shell's idle tick can
--- repaint the top bar only when there is something new to show.
--! A chip changes on its own: busy, then plain once the scheduler freezes
--! the program BG_GRACE seconds later. Chips were refreshed only when the
--! top bar happened to repaint, so on a quiet screen a frozen program kept
--! showing busy indefinitely. Costs nothing without a program tab.
function M.chipsChanged(S)
  if not S or type(S.tabs) ~= "table" then return false end
  local any = false
  for _, t in ipairs(S.tabs) do if t.type == "program" then any = true; break end end
  if not any then
    local was = S._chipSig
    S._chipSig = nil
    return was ~= nil
  end
  M.refreshTabs(S)
  local sig = {}
  for _, t in ipairs(S.tabs) do
    if t.type == "program" then sig[#sig + 1] = tostring(t.pid) .. (t.live and "+" or "-") end
  end
  sig = table.concat(sig, ",")
  local changed = sig ~= S._chipSig
  S._chipSig = sig
  return changed
end

--- Test hook: forget all registrations (so a test starts clean).
function M._reset() registry = {}; ensured = false end

return M
