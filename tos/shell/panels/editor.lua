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
      .. "   ~" .. (tab.interval or 1) .. "s  \194\183  \226\134\187 " .. tab.refreshCount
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
  local lines = {}
  for l in helpers.linesOf(content) do lines[#lines + 1] = l end
  if finalNewline then lines[#lines] = nil end   -- what follows it is not a line
  return lines, finalNewline
end

--- The lines of a file as splitLines gives them, read a block at a time so
--- the text is never held twice (#MEM). nil and why when it cannot be read.
local function readLines(F, path)
  if not F.open then
    local content, why = F.readFile(path)
    if content == nil then return nil, why end
    return M.splitLines(content)
  end
  local h, err = F.open(path, "r")
  if not h then return nil, err end
  local lines, begun, any = {}, {}, false      -- begun: a line not ended yet, in pieces
  local ok, why = pcall(function()
    while true do
      local chunk, rerr = h:read(4096)
      if not chunk then
        if rerr then error(rerr, 0) end
        return
      end
      if chunk ~= "" then
        any = true
        local last
        for l in helpers.linesOf(chunk) do
          if last then
            begun[#begun + 1] = last
            lines[#lines + 1] = #begun == 1 and last or table.concat(begun)
            if #begun > 1 then begun = {} else begun[1] = nil end
          end
          last = l
        end
        if last ~= "" then begun[#begun + 1] = last end
      end
    end
  end)
  pcall(h.close, h)
  if not ok then return nil, why end
  if #begun > 0 or not any then
    lines[#lines + 1] = table.concat(begun)
    return lines, false
  end
  return lines, true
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

--- M.save of what the tab holds. A text that cannot be put together for want
--- of memory is a save that failed, not the end of the shell and the text.
function M.saveTab(F, path, tab)
  local ok, text = pcall(M.textOf, tab)
  if not ok then
    helpers.lowMemory(math.huge)     -- a collection, whatever is free
    ok, text = pcall(M.textOf, tab)
  end
  if not ok then return false, "not enough memory. Close another tab and save again" end
  local saved, why = M.save(F, path, text)
  -- The guard over /etc and the like explains itself in a paragraph; the row
  -- this is said on holds a line, and the end is what helps.
  if not saved and why:find("E-402", 1, true) then
    why = (why:find("You own", 1, true) and "`protect off` on Home lifts the guard on this folder"
      or "only root can write in this folder, after `protect off`") .. "  [E-402 ERR_PATH_PROTECTED]"
  end
  return saved, why
end

--- One step for ^Z to go back to: the lines as they are now.
--! Only the newest step holds all the lines; an older one holds what was
--! there instead of the part that has changed since (`was`, for the `now`
--! lines from `at` on). Each used to hold the whole list, 16 bytes a line,
--! 32 times over: 40 new lines typed into a 60 KB file used up a 2 MB
--! machine, the shell died and the text with it. The list of the step
--! before becomes this one's, so a step makes no garbage either.
--! (test_editor_big_file.lua)
function M.pushUndo(tab)
  local stack, lines = tab.undoStack or {}, tab.lines
  tab.undoStack = stack
  local top, snap = stack[#stack], nil
  if top then
    snap = top.lines
    local a, n, m = 1, #snap, #lines
    while a <= n and a <= m and snap[a] == lines[a] do a = a + 1 end
    while n >= a and m >= a and snap[n] == lines[m] do n, m = n - 1, m - 1 end
    local was = {}
    for i = a, n do was[#was + 1] = snap[i] end
    top.lines, top.at, top.was, top.now = nil, a, was, m - a + 1
    if n == m then
      for i = a, m do snap[i] = lines[i] end
    else
      for i = a, #lines do snap[i] = lines[i] end
      for i = #snap, #lines + 1, -1 do snap[i] = nil end
    end
  else
    snap = {}
    for i = 1, #lines do snap[i] = lines[i] end
  end
  stack[#stack + 1] = { lines = snap, row = tab.curRow, col = tab.curCol }
  while #stack > (tab.undoMax or 32) do table.remove(stack, 1) end
  -- Big steps (a Replace all over the file) can still fill the machine:
  -- the oldest go first.
  while #stack > 1 and #stack % 8 == 0 and helpers.lowMemory(64 * 1024) do
    for _ = 1, #stack // 2 do table.remove(stack, 1) end
  end
end

--- Take the newest step off: { lines =, row =, col = }, or nil.
function M.popUndo(tab)
  local stack = tab.undoStack or {}
  local top = table.remove(stack)
  local below = stack[#stack]
  if below then
    local l = {}
    for i = 1, below.at - 1 do l[i] = top.lines[i] end
    for _, s in ipairs(below.was) do l[#l + 1] = s end
    for i = below.at + below.now, #top.lines do l[#l + 1] = top.lines[i] end
    below.lines, below.at, below.was, below.now = l, nil, nil, nil
  end
  return top
end

--- Every `find` in `line` as `repl`, both taken as they are written. The new
--- line, and how many there were.
function M.replaceIn(line, find, repl)
  local at = line:find(find, 1, true)
  if not at then return line, 0 end
  local parts, from, n = {}, 1, 0
  while at do
    parts[#parts + 1] = line:sub(from, at - 1)
    parts[#parts + 1] = repl
    n, from = n + 1, at + #find
    at = line:find(find, from, true)
  end
  parts[#parts + 1] = line:sub(from)
  return table.concat(parts), n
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
  if path and S.F.isDirectory(path) then
    return helpers.fail(S, path .. " is a folder, not a file.")
  end
  if path and S.F.exists(path) then
    --! A FILE THAT CANNOT BE READ IS NOT OPENED AS AN EMPTY ONE. This was
    --! `readFile(path) or ""`, and readFile answers nil on a failed read --
    --! including "not enough memory", which a large file on a small machine
    --! hits. The editor then showed a blank buffer for a file that has
    --! contents, and saving it wrote the blank (or whatever was typed) over
    --! the real file. An empty file reads as "", so it still opens.
    --! (test_editor_open_unreadable.lua)
    local why
    lines, finalNewline = readLines(S.F, path)
    why = finalNewline
    if lines == nil then
      -- The reason without Lua's "file.lua:80: " in front of it.
      why = tostring(why or "it could not be read"):gsub("^[^:]*%.lua:%d+: ", "")
      local tag = why:find("not enough memory", 1, true) and "  [E-202 ERR_OUT_OF_MEMORY]" or ""
      return helpers.fail(S, "Cannot open " .. tostring(path) .. ": " .. why
        .. " (not opened, so nothing can be saved over it)" .. tag)
    end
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
