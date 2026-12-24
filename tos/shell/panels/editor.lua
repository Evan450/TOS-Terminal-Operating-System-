-- SPDX-License-Identifier: GPL-3.0-or-later
-- Copyright (C) 2026 Discover! Interactive
-- ╔══════════════════════════════════════════════════════╗
-- ║  TOS Shell - Panels Editor Tab Operations            ║
-- ║  Open view/edit tabs                                 ║
-- ╚══════════════════════════════════════════════════════╝

local helpers = require("shell.panels.helpers")
local tabs = require("shell.panels.tabs")
local selMod = require("shell.panels.selection")

local M = {}

--! `wrapped`: the caller has already run helpers.expandBuf over rawBuf (the
--! executor does, to choose status row vs inline vs tab). Wrapping it again
--! copied every line a third time -- see expandBuf (#MEM, pentest Sep 2026).
function M.openViewTab(S, rawBuf, label, wrapped)
  local content = wrapped and rawBuf or helpers.expandBuf(S, rawBuf)
  if #content == 0 then return end
  label = label or "Output"
  if #label > 16 then label = label:sub(1, 15) .. "~" end
  tabs.create(S, "view", label, {
    content    = content,
    offset     = 0,
    searchTerm = nil,
  })
end

-- A LIVE tab is a view tab that regenerates its OWN content on a timer (driven
-- by the event loop's idle tick). `refresh()` returns a rawBuf (array of
-- {text,color} or strings). refreshLiveTab wraps it with a header and rebuilds
-- tab.content, keeping the scroll position valid. Scroll/search/close behave
-- exactly like a static view tab — only the content updates by itself.
function M.refreshLiveTab(S, tab)
  if not tab or type(tab.refresh) ~= "function" then return end
  local T = S.T or {}
  local okR, raw = pcall(tab.refresh)
  if not okR or type(raw) ~= "table" then
    raw = { { "(refresh error: " .. tostring(raw) .. ")", T.error } }
  end
  -- A monotonically rising tick count in the header proves the tab is LIVE even
  -- when the watched command's output is static (e.g. `watch ps` on an idle box
  -- looks frozen otherwise — the body is identical refresh-to-refresh).
  tab.refreshCount = (tab.refreshCount or 0) + 1
  local full = {
    { "\226\151\143 LIVE  " .. (tab.liveLabel or tab.label or "")
      .. "   ~" .. (tab.interval or 1) .. "s  \194\183  \226\159\179 " .. tab.refreshCount
      .. "  \194\183  r refresh  \194\183  q/F4 close", T.dim },
    { "", T.fg },
  }
  for _, l in ipairs(raw) do full[#full + 1] = l end
  tab.content = helpers.expandBuf(S, full)
  local viewH  = (S.H or 25) - 2
  local maxOff = math.max(0, #tab.content - viewH)
  if (tab.offset or 0) > maxOff then tab.offset = maxOff end
end

-- Open a live tab. `refreshFn` is called now (for the initial paint) and again
-- on each interval tick while the tab is in front. `interval` is in seconds
-- (>= 1). The label gets a ● marker so it's distinct from a static view tab.
function M.openLiveTab(S, label, refreshFn, interval)
  if type(refreshFn) ~= "function" then return end
  label = label or "Live"
  interval = tonumber(interval) or 1
  if interval < 1 then interval = 1 end
  local short = (#label > 13) and (label:sub(1, 12) .. "~") or label
  local tab = tabs.create(S, "view", "\226\151\143" .. short, {
    content     = {},
    offset      = 0,
    searchTerm  = nil,
    live        = true,
    refresh     = refreshFn,
    interval    = interval,
    liveLabel   = label,
    lastRefresh = 0,
  })
  M.refreshLiveTab(S, tab)
  return tab
end

--! OPEN AND SAVE ARE EXACT INVERSES. The old split dropped the file's
--! final newline and the join never gave it back, so every save changed
--! the file's last byte, "a\n\n" came back as "a", and a file that was
--! one newline saved as an empty one. The final newline is remembered
--! now, and the split does not rely on gmatch's empty-match quirk.
--! (test_editor_save.lua)
function M.splitLines(content)
  content = tostring(content or "")
  local finalNewline = content:sub(-1) == "\n"
  local body = finalNewline and content:sub(1, -2) or content
  local lines = {}
  for l in (body .. "\n"):gmatch("([^\n]*)\n") do lines[#lines + 1] = l end
  if #lines == 0 then lines[1] = "" end
  return lines, finalNewline
end

--- The text a save writes: the lines, and the final newline if the file had one.
function M.textOf(tab)
  return table.concat(tab.lines, "\n") .. (tab.finalNewline and "\n" or "")
end

--! SAVING NEVER COSTS THE FILE. writeFile opens with truncation, so a
--! save that ran out of room (a full disk, a file that grew) left a cut-off
--! file, and the quit prompt's "[y]es" ignored the answer and closed the
--! tab, so the text went too. With room for a whole second copy the save
--! is atomic (temp, then rename); with room only once the old bytes are
--! freed it is in place, which cannot run short; with neither nothing is
--! touched. Returns true, or false and why. (test_editor_open_unreadable.lua)
function M.save(F, path, text)
  local free = F.spaceFree and tonumber((F.spaceFree(path))) or nil
  local ok, why
  if F.writeFileAtomic and (free == nil or free >= #text + 1024) then
    ok, why = F.writeFileAtomic(path, text)
  else
    local old = 0
    if F.exists and F.exists(path) and F.size then old = tonumber((F.size(path))) or 0 end
    if free and free + old < #text then
      return false, string.format("not enough room: %d bytes short", #text - free - old)
    end
    ok, why = F.writeFile(path, text)
  end
  if ok then return true end
  return false, (tostring(why or "the write was refused"):gsub("^Write failed: ", ""))
end

--- One step for ^Z to go back to: the lines as they are now.
function M.pushUndo(tab)
  tab.undoStack = tab.undoStack or {}
  local snap = {}; for j, ln in ipairs(tab.lines) do snap[j] = ln end
  tab.undoStack[#tab.undoStack + 1] = { lines = snap, row = tab.curRow, col = tab.curCol }
  if #tab.undoStack > (tab.undoMax or 32) then table.remove(tab.undoStack, 1) end
end

--- Take out what is selected, if anything, and leave the cursor there.
function M.dropSelection(tab)
  if not tab.selAnchor then return end
  local _, r, c = selMod.removeBlock(tab.lines, tab.selAnchor, { row = tab.curRow, col = tab.curCol })
  tab.curRow, tab.curCol, tab.selAnchor = r, c, nil
end

--- The player's own clipboard. The game sends one signal for each line of it,
--- so signals in a row are one paste, and one step for ^Z.
function M.pastePlayer(tab, text)
  if tab.run ~= "paste" or tab.selAnchor then M.pushUndo(tab) end
  tab.run = "paste"
  M.dropSelection(tab)
  local block = {}
  for l in (text:gsub("\r\n?", "\n") .. "\n"):gmatch("([^\n]*)\n") do block[#block + 1] = l end
  tab.curRow, tab.curCol = selMod.insertBlock(tab.lines, tab.curRow, tab.curCol, block)
  tab.modified = true
end

function M.openEditTab(S, path)
  local existing = tabs.find(S, "edit", path)
  if existing then
    S.activeTab = existing
    return
  end
  if path and S.F.exists(path) and not helpers.canRead(S, path) then return end
  local lines, finalNewline = { "" }, false
  if path and S.F.exists(path) then
    --! A FILE THAT CANNOT BE READ IS NOT OPENED AS AN EMPTY ONE. This was
    --! `readFile(path) or ""`, and readFile answers nil on a failed read --
    --! including "not enough memory", which a large file on a small machine
    --! hits. The editor then showed a blank buffer for a file that has
    --! contents, and saving it wrote the blank (or whatever was typed) over
    --! the real file. An empty file reads as "", so it still opens.
    --! (test_editor_open_unreadable.lua)
    local content, why = S.F.readFile(path)
    if content == nil then
      -- The reason without Lua's "file.lua:80: " in front of it.
      why = tostring(why or "it could not be read"):gsub("^[^:]*%.lua:%d+: ", "")
      local tag = why:find("not enough memory", 1, true) and "  [E-202 ERR_OUT_OF_MEMORY]" or ""
      return helpers.fail(S, "Cannot open " .. tostring(path) .. ": " .. why
        .. " (not opened, so nothing can be saved over it)" .. tag)
    end
    lines, finalNewline = M.splitLines(content)
  end
  local fname = (path and path:match("[^/]+$")) or "new file"
  local tab = tabs.create(S, "edit", fname, {
    path       = path,
    lines      = lines,
    curRow     = 1,
    curCol     = 1,
    viewTop    = 1,
    --! Horizontal companion to viewTop: the leftmost visible column.
    --! Maintained by clampEdit on every cursor move. draw.lua defaults
    --! it too, so a tab from an older session cannot render blank.
    viewLeft   = 1,
    modified   = false,
    finalNewline = finalNewline,   -- given back on save (M.textOf)
    searchTerm = nil,
    undoStack  = {},
    undoMax    = 32,
  })
  -- Does another program suit this file better? write for a document
  -- full of its dot commands, calc for a .calc. Only where a package
  -- could be installed (helpers.mayHavePackages): asking must cost a
  -- machine with none nothing at all.
  if tab and path and helpers.mayHavePackages() then
    local okO, OP = pcall(require, "shell.open")
    if okO then
      local head = table.concat(lines, "\n", 1, math.min(#lines, 200)):sub(1, OP.HEAD_BYTES)
      local sess = helpers.sessionOf(S)
      local okS, sug = pcall(function()
        return OP.suggestion(path, OP.gather(S.F, sess and sess.home, path, head))
      end)
      if okS and sug then tab.suggest = { cmd = sug.cmd, why = sug.why } end
    end
  end
end

return M
