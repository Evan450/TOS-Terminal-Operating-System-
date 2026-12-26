-- SPDX-License-Identifier: GPL-3.0-or-later
-- Copyright (C) 2026 Discover! Interactive
-- ╔══════════════════════════════════════════════════════╗
-- ║  TOS Shell - Panels Menu Actions                     ║
-- ║  Handle menu bar item execution                      ║
-- ╚══════════════════════════════════════════════════════╝

local filebrowser = require("shell.panels.filebrowser")
local dialogs = require("shell.panels.dialogs")
local draw = require("shell.panels.draw")
local widgets = require("shell.panels.widgets")
local editor = require("shell.panels.editor")
local helpers = require("shell.panels.helpers")
local keys = require("shell.keys")   -- the quit key, for the prompts below

local M = {}

local function pullSignal()
  if coroutine.isyieldable and coroutine.isyieldable() then
    local P = package.loaded["kernel.process"]
    if P and P.promptWait then return P.promptWait() end
    return coroutine.yield()
  end
  return require("computer").pullSignal(0.05)
end

function M.execute(S, action, deps)
  local onDesk = type(action) == "string" and action:match("^desk:(.+)$")
  if onDesk then
    S.menuOpen, S.menuFocused, S._overMenu = nil, false, true
    return select(2, require("shell.panels.home").act(S, onDesk, { exec = deps.exec }))
  end
  -- What these say goes on Home. The Desktop tab has a menu bar too.
  local tab = S.tabs[S.activeTab]
  if tab and tab.type ~= nil and tab.type ~= "shell" then
    for i, t in ipairs(S.tabs) do if t.type == "shell" then S.activeTab = i; break end end
  end
  local T = S.T
  local D = S.D
  local K = S.K
  local E = S.E
  local W = S.W

  local exec = deps.exec
  local drawAll = deps.drawAll
  local widgetDefs = deps.widgetDefs

  S.menuOpen = nil
  S.menuFocused = false

  -- #REV — modular command shortcut: any menu item with action
  -- "run:<command>" runs that command through the shell executor. This is
  -- what lets a per-user ~/.menu.cfg entry put any command in a drop-down.
  if type(action) == "string" then
    local cmd = action:match("^run:(.+)$")
    if cmd then exec(cmd); return nil end
  end

  if action == "newfile" then filebrowser.doNewFile(S)
  elseif action == "mkdir" then filebrowser.doMkdir(S)
  elseif action == "rename" then filebrowser.doRename(S)
  elseif action == "delete" then filebrowser.doDelete(S)
  elseif action == "refresh" then helpers.refreshBrowser(S)
  elseif action == "viewfile" then
    --! What F3 does. The copy that was here read a file whole, with no eye on
    --! free memory, and did nothing at all when nothing was selected.
    deps.viewFile()
  elseif action == "editfile" then
    local path, f = helpers.selPath(S)
    if not (path and f) then S.lastOut = { "Nothing selected", T.warning }
    elseif f.dir then S.lastOut = { f.name .. " is a folder: Enter opens it in the file list", T.warning }
    else editor.openEditTab(S, path) end
  elseif action == "logout" then
    if not dialogs.mayLeave(S) then return nil end
    helpers.logout(S); return "exit"
  elseif action == "quit" then
    drawAll()
    D.fill(1, S.OUT_ROW, W, 1, " ", T.fg, T.bg)
    -- Kept identical to the ^Q prompt in events.lua — two spellings of
    -- the same four choices is how an operator learns to distrust both.
    D.set(1, S.OUT_ROW, (" [1]Reboot [2]Shut down [3]Log out [4]CLI Mode [" .. keys.quitHint(S.who) .. "]Cancel"):sub(1, W),
          T.title, T.bg)
    while true do
      local s2, _, c2, k2 = pullSignal()
      if s2 == "key_down" then
        if c2 == 49 or c2 == 50 then  -- Reboot / Off — power-off gated (#9)
          local ok, reason = helpers.canPowerOff(S)
          if not ok then
            D.fill(1, S.OUT_ROW, W, 1, " ", T.fg, T.bg)
            D.set(1, S.OUT_ROW, reason:sub(1, W), T.error, T.bg)
          elseif not dialogs.mayLeave(S) then return nil
          elseif c2 == 49 then K.reboot(); return "exit"
          else K.shutdown(); return "exit" end
        elseif (c2 == 51 or c2 == 52) and not dialogs.mayLeave(S) then return nil
        elseif c2 == 51 then helpers.logout(S); return "exit"
        elseif c2 == 52 then return "cli"
        elseif keys.isQuit(c2, k2, true, S.who) then S.lastOut = nil; return nil end
      end
    end
  elseif action == "lua" then exec("lua")
  elseif action == "verify" then exec("verify")
  elseif action == "flash" then
    local fpath = dialogs.promptInput(S, "Flash file: ", 60)
    if fpath and #fpath > 0 then exec("flash " .. helpers.quoteWord(fpath)) end
  elseif action == "ps" then exec("ps")
  elseif action == "mem" then exec("mem")
  elseif action == "hw" then exec("hw")
  elseif action == "df" then exec("df")
  elseif action == "log" then exec("log")
  elseif action == "reboot" then
    local ok, reason = helpers.canPowerOff(S)
    if not ok then S.lastOut = { reason, T.error }
    elseif dialogs.mayLeave(S) then K.reboot() end
  elseif action == "shutdown" then
    local ok, reason = helpers.canPowerOff(S)
    if not ok then S.lastOut = { reason, T.error }
    elseif dialogs.mayLeave(S) then K.shutdown() end
  -- Help menu — all of these run an existing guest-accessible command,
  -- except keyhelp which renders a static read-only key reference.
  elseif action == "help" then exec("help")
  elseif action == "man" then exec("man")
  elseif action == "tutorial" then exec("tutorial")
  elseif action == "about" then exec("about")
  elseif action == "keyhelp" then
    local title = T.title or T.highlight
    local key   = T.highlight or T.title
    local body  = T.fg
    local okH, home = pcall(require, "shell.panels.home")
    local merged  = okH and home and home.enabled(S)
    local viewKey = merged and home.viewKeyLabel(S) or "F2"
    local cycle   = (okH and home) and home.cycleKeyLabel(S) or "F2"
    local function ck(action)
      local okK, keys = pcall(require, "shell.keys")
      if not (okK and keys) then return "?" end
      local l = keys.label(action, S.who)
      return (l ~= "" ) and l or "?"
    end
    local buf = {
      { " TOS Keyboard Shortcuts", title },
      { "", body },
    }
    local function add(t, c) buf[#buf + 1] = { t, c or body } end
    if merged then
      add(" Home", title)
      add("   " .. viewKey .. string.rep(" ", math.max(1, 17 - #viewKey))
            .. "Flip the view: tiles / files", key)
      add("   Up/Down/Left/Rt  Move the selection in whichever view is up")
      add("   Enter            Open the selection, or run the typed command")
      add("   Alt+1-9          Quick-launch a tile on this page")
      add("   PgUp / PgDn      Page the tiles / the file list")
      add("   F3               What a tile can do: open, move, name, hide")
      add("   F6 F7 F8         Move a tile, make a shortcut, hide a tile")
      add("   " .. cycle .. string.rep(" ", math.max(1, 17 - #cycle))
            .. "Next tab (on an empty command line)", key)
      add("")
      add(" The prompt is always there, in both views. Anything you type")
      add(" goes to it — which is why quick-launch is Alt+1-9 and history")
      add(" is ^P / ^N rather than the arrows.", T.dim or body)
    else
      add(" File browser", title)
      add("   Up / Down        Move selection")
      add("   PgUp / PgDn      Page up / down")
      add("   Home / End       Jump to first / last")
      add("   Enter            Open folder / run typed command")
      add("   Backspace        Go up a directory (empty command line)")
    end
    add("")
    add(" The Actions tab (F9, Help, Find an Action)", title)
    add("   Letters          Search what can be done")
    add("   Left / Right     The next subject, or the one before")
    add("   Enter            Do it: a box asks for what it needs")
    add("")
    add(" Function keys", title)
    if merged then add(" (F3 and F5 to F8 as here while the file list is up)", T.dim or body) end
    add("   F1   Help            " .. viewKey .. "   "
          .. (merged and "Flip view (tiles/files)" or "Next pane / tab"), key)
    add("   F3   View file       F4   Close tab", key)
    add("   F5   Copy a FILE      F6   Move a FILE", key)
    add("   F7   New directory   F8   Delete", key)
    add("   F9   Menu bar        F10  Power menu (reboot/off/logout)", key)
    add("")
    add(" Menus (F9): every tab has its own, then the general ones", title)
    add("   Arrows           Choose. Enter does it")
    add("   A letter         Goes to the entry that begins with it, and does")
    add("                    it when it is the only one")
    add("   Grey, or in ( )  Cannot be used now. The last row says why, and")
    add("                    otherwise what to type for the same")
    add("")
    add(" Command line", title)
    add("   Type a command, then Enter to run it.")
    if merged then
      add("   Ctrl+P / Ctrl+N   Recall command history")
    else
      add("   Up / Down         Recall command history")
    end
    add("   Tab               Auto-complete")
    add("   Ctrl+Q            Close menu / cancel prompt")
    add("")
    add(" Selecting and the clipboard", title)
    add("   Shift + arrows   Select text (prompt, editor)")
    add("   Shift + Up/Down  Select lines in a view buffer")
    add("   " .. ck("copy") .. string.rep(" ", math.max(1, 17 - #ck("copy")))
          .. "Copy the selection", key)
    add("   " .. ck("cut") .. string.rep(" ", math.max(1, 17 - #ck("cut")))
          .. "Cut the selection", key)
    add("   " .. ck("paste") .. string.rep(" ", math.max(1, 17 - #ck("paste")))
          .. "Paste", key)
    add("   With nothing selected, copy and cut take the whole line.")
    add("   With the mouse driver, click and drag selects.")
    add("")
    add("   Copy is Ctrl+Insert, not Ctrl+C: the kernel takes Ctrl+C to")
    add("   interrupt the running program (twice stops it), so the key")
    add("   itself reaches nobody. DOS moved copy for the same reason.",
        T.dim or body)
    add("   F5 and F6 in the file list are a separate FILE clipboard:")
    add("   they mark and copy files, not text.", T.dim or body)
    add("")
    add(" Editor / viewer", title)
    add("   Ctrl+S  Save     Ctrl+F  Find     " .. ck("quit"):gsub(" /.*", "") .. "  Close", key)
    add("   Ctrl+Z  Undo     F3      Next match", key)
    add("   Ctrl+G  Go to a line             Ctrl+H  Replace all", key)
    add("   Tab, in the viewer, goes to the next tab.")
    add("")
    add(" Tip: type 'help' for commands, or 'man <topic>' for detail.", T.dim or body)
    editor.openViewTab(S, buf, "Keyboard")
  elseif action == "statusbar_cfg" then
    local available = { "memory", "disk", "clock", "user", "uptime" }
    for wname, _ in pairs(widgetDefs) do
      local found = false
      for _, a in ipairs(available) do if a == wname then found = true; break end end
      if not found then available[#available + 1] = wname end
    end
    local current = widgets.getWidgetList(S)
    local enabled = {}
    for _, wname in ipairs(current) do enabled[wname] = true end
    local wsel = 1
    while true do
      D.fill(1, S.OUT_ROW, W, 1, " ", T.fg, T.bg)
      local wparts = {}
      for i, wname in ipairs(available) do
        local mark = enabled[wname] and "[x]" or "[ ]"
        if i == wsel then
          wparts[#wparts + 1] = ">" .. mark .. wname
        else
          wparts[#wparts + 1] = " " .. mark .. wname
        end
      end
      D.set(1, S.OUT_ROW, table.concat(wparts, " "):sub(1, W), T.title, T.bg)
      local sig, _, ch2, co2 = pullSignal()
      if sig == "touch" and type(S._mouseLib) == "table" and co2 == S.OUT_ROW then
        -- Mouse driver installed (probed by shell.panels.mouse): click a
        -- checkbox to toggle it. Touch tuple: (name, addr, x, y, ...) so
        -- ch2 = x, co2 = y. Mirror the widths used to draw wparts above:
        -- ">"/" " + "[x]"/"[ ]" + name, joined by single spaces from x=1.
        local x = 1
        for i, wname in ipairs(available) do
          local w2 = 4 + #wname
          if ch2 >= x and ch2 < x + w2 then
            wsel = i
            enabled[wname] = not enabled[wname]
            break
          end
          x = x + w2 + 1
        end
      elseif sig == "key_down" then
        if co2 == 203 then wsel = math.max(1, wsel - 1)
        elseif co2 == 205 then wsel = math.min(#available, wsel + 1)
        elseif co2 == 28 then
          local wname = available[wsel]
          enabled[wname] = not enabled[wname]
        elseif keys.isQuit(ch2, co2, true, S.who) then
          local result = {}
          for _, wname in ipairs(available) do
            if enabled[wname] then result[#result + 1] = wname end
          end
          S.lastOut = widgets.setWidgetList(S, result)
          break
        end
      end
    end
  end
  return nil
end

return M
