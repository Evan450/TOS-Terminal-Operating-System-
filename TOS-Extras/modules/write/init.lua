-- SPDX-License-Identifier: GPL-3.0-or-later
-- Copyright (C) 2026 Discover! Interactive
-- ╔══════════════════════════════════════════════════════════════╗
-- ║  TOS Module: write — a word processor for TOS                ║
-- ║                                                              ║
-- ║  TOS already has `edit`, a text editor. This is not that.    ║
-- ║  The difference is the PAGE: `write` knows how wide a        ║
-- ║  printed line is in pixels, how many lines fit on a sheet,   ║
-- ║  and therefore where your document breaks — live, in the     ║
-- ║  rail, while you type. That is the one thing an editor       ║
-- ║  cannot tell you and the only reason to have a second        ║
-- ║  program that edits text.                                    ║
-- ║                                                              ║
-- ║  It DEPENDS on the printer driver package rather than        ║
-- ║  recommending it, because the page model lives in the        ║
-- ║  driver's printerfmt.lua and without it there is no page —   ║
-- ║  just `edit` with extra steps. The printer HARDWARE is a     ║
-- ║  different matter and is soft: compose, paginate and save    ║
-- ║  all work with no printer in the world, and F3 says so       ║
-- ║  rather than pretending.                                     ║
-- ║                                                              ║
-- ║  The model (write/doc.lua) is pure and unit-tested off-box   ║
-- ║  by modules/write/test_write.lua. This file is drawing,      ║
-- ║  keys and files.                                             ║
-- ╚══════════════════════════════════════════════════════════════╝

local component = require("component")
local computer  = require("computer")
local D_        = require("write.doc")
local fmt       = require("printerfmt")

-- The driver is optional AT RUNTIME even though the package is a hard
-- dependency: `pkg disable printer` leaves the files in place but the
-- machine may still have no printer, and this program must open anyway.
local okP, P = pcall(require, "printer")
if not okP then P = nil end

-- ── Screen ────────────────────────────────────────────────────────────
-- Same kit stock/calc use, duplicated rather than shared so installing
-- `write` pulls in nothing but the driver.
local function screen(o, minW, minH)
  local gpuAddr = component.list and component.list("gpu")()
  if not gpuAddr then o("No GPU found.", 0xFF0000); return nil end
  local okG, gpu = pcall(component.proxy, gpuAddr)
  if not okG or not gpu then o("Cannot open the GPU.", 0xFF0000); return nil end
  local W, H = gpu.getResolution()
  if not W or not H then o("Cannot detect screen size.", 0xFF0000); return nil end
  if W < minW or H < minH then
    o(string.format("Screen too small: need %dx%d, have %dx%d.", minW, minH, W, H), 0xFF6600)
    return nil
  end
  local okD, depth = pcall(gpu.getDepth)
  local tier = (okD and type(depth) == "number")
    and (depth <= 1 and 1 or (depth <= 4 and 2 or 3)) or 1
  local T = (tier == 1) and {
    fg = 0xFFFFFF, dim = 0xFFFFFF, border = 0xFFFFFF, title = 0xFFFFFF,
    hi = 0xFFFFFF, warn = 0xFFFFFF, bg = 0x000000, sel = 0xFFFFFF,
  } or {
    fg = 0xFFFFFF, dim = 0xAAAAAA, bg = 0x000000,
    border = tier == 2 and 0x55FFFF or 0x00FFFF,
    title  = tier == 2 and 0xFFFF55 or 0xFFFF00,
    hi     = tier == 2 and 0x55FF55 or 0x00FF00,
    warn   = tier == 2 and 0xFF5555 or 0xFF4040,
    sel    = tier == 2 and 0x336699 or 0x2A4A6A,
  }
  local Dv = { W = W, H = H, tier = tier, T = T, gpu = gpu }
  --! The whole screen was drawn at every key, and a card answers only so many
  --! calls in a tick: the text went away and came back under the typing. So what
  --! Dv.show draws goes into `frame` first, a list for each row, and a row that is
  --! as it `was` is left alone. Drawing past it makes its rows unknown.
  local frame, was, lastFg, lastBg = nil, {}, 0xFFFFFF, 0x000000
  function Dv.set(x, y, s, fg, bg)
    lastFg, lastBg = fg or lastFg, bg or lastBg
    if frame then
      local row = frame[y]
      if not row then row = {}; frame[y] = row end
      local n = #row
      row[n + 1], row[n + 2], row[n + 3], row[n + 4] = x, s, lastFg, lastBg
      return
    end
    was[y] = nil
    pcall(gpu.setForeground, lastFg)
    pcall(gpu.setBackground, lastBg)
    pcall(gpu.set, x, y, s)
  end
  function Dv.fill(x, y, w, h, ch, fg, bg)
    if frame then
      local s = (ch or " "):rep(w)
      for i = y, y + h - 1 do Dv.set(x, i, s, fg, bg) end
      return
    end
    lastFg, lastBg = fg or lastFg, bg or lastBg
    for i = y, y + h - 1 do was[i] = nil end
    pcall(gpu.setForeground, lastFg)
    pcall(gpu.setBackground, lastBg)
    pcall(gpu.fill, x, y, w, h, ch or " ")
  end
  --- Have `draw` draw, and put on the screen what is not there yet.
  function Dv.show(draw)
    frame = {}
    local ok, why = pcall(draw)
    local rows, fgNow, bgNow = frame, nil, nil
    frame = nil
    if not ok then error(why, 0) end
    for y = 1, H do
      local row = rows[y]
      local new = row and table.concat(row, "\1")
      if new and was[y] ~= new then
        was[y] = new
        for i = 1, #row, 4 do
          if row[i + 2] ~= fgNow then fgNow = row[i + 2]; pcall(gpu.setForeground, fgNow) end
          if row[i + 3] ~= bgNow then bgNow = row[i + 3]; pcall(gpu.setBackground, bgNow) end
          pcall(gpu.set, row[i], y, row[i + 1])
        end
      end
    end
  end
  --- Something else has been on the screen: all of it is unknown.
  function Dv.forget() was = {} end
  function Dv.clear() Dv.fill(1, 1, W, H, " ", T.fg, T.bg) end
  return Dv
end

local len, sub = D_.len, D_.sub

local function pad(s, w)
  s = tostring(s or "")
  local n = len(s)
  if n > w then return sub(s, 1, math.max(1, w - 1)) .. "…" end
  return s .. string.rep(" ", w - n)
end

--- The end of `s`, where a path says which file it is and a prompt is typed at.
local function tail(s, w)
  local n = len(s)
  return n > w and "…" .. sub(s, n - w + 2) or s
end

-- ── Keys ──────────────────────────────────────────────────────────────
-- F-keys rather than Ctrl chords, and not only for period flavour: the
-- panels shell already owns ^B (background) and ^T (task switch), so a
-- word processor reaching for them would be fighting the seat for its
-- own keyboard. ^S is kept for save because everyone's hands do it.
--
-- #FIX (real Minecraft, 2026-08-11) — QUIT IS F10 OR ^Q, NOT Esc.
-- Esc belongs to the game: it closes the screen GUI, so the keypress
-- never reaches the computer and the player just walks away from a
-- terminal that is still running this editor. Shipping Esc as the only
-- way out made `write` genuinely unexitable in real Minecraft.
-- ^Q rather than plain Q because this is an editor — Q types a Q. See
-- the convention block in tos/shell/panels/keymap.lua.
local K = {
  F1 = 59, F2 = 60, F3 = 61, F4 = 62, F5 = 63, F6 = 64, F7 = 65, F10 = 68,
  ESC = 1, ENTER = 28, BACK = 14, DEL = 211, TAB = 15,
  UP = 200, DOWN = 208, LEFT = 203, RIGHT = 205,
  PGUP = 201, PGDN = 209, HOME = 199, END = 207,
}
local CTRL_Q = 17   -- character code, not a scancode

-- Shared with the shell (tos/shell/keys.lua), so ^Q closes this the same
-- way it closes everything else TOS ships, and an operator who rebinds
-- `quit` with `keys set` has it reach here too. Falls back to the coded
-- defaults when the module is unavailable (an older base image, or the
-- off-box tests).
local KEYS do local okK, m = pcall(require, "shell.keys"); KEYS = okK and m or nil end

--- True when this keypress means "get me out of here". Esc is still
--- honoured on the chance a future OC build delivers it, but it is never
--- the only way.
local function isQuit(ch, code)
  if KEYS and KEYS.is then return KEYS.is("quit", ch, code) end
  return code == K.F10 or ch == CTRL_Q or code == K.ESC
end
local function quitLabel()
  if KEYS and KEYS.label then
    local l = KEYS.label("quit")
    if l ~= "" then return l end
  end
  return "F10"
end

--- The next thing done here: "key", its character and code; "paste", text;
--- "touch", x, y; "scroll", direction; "focus" when the screen is ours again.
--! Everything else is not for us. Letting go of a key is a signal too, and the
--! help used to close on it, and the document was drawn twice for every letter.
local function pull()
  while true do
    local e = { computer.pullSignal() }
    if e[1] == "key_down" then return "key", e[3], e[4] end
    -- A kernel interrupt reads as a quit request. Reported as ^Q rather
    -- than Esc so every downstream check sees the key that actually works.
    if e[1] == "interrupted" then return "key", CTRL_Q, nil end
    if e[1] == "clipboard" and type(e[3]) == "string" then return "paste", e[3] end
    if e[1] == "touch" then return "touch", e[3], e[4] end
    if e[1] == "scroll" then return "scroll", e[5] end
    if e[1] == "tos_focus" then return "focus" end
  end
end

-- ── Files ─────────────────────────────────────────────────────────────
-- Everything goes through the sandbox's session-bound `fs`, so a
-- document is always read and written with the calling user's
-- permissions. A save that the filesystem refuses is reported, never
-- swallowed — the worst outcome for a word processor is an operator who
-- believes their work is on disk.
local function haveFs() return fs and fs.readFile and fs.writeFile end

local MAX_DOC_BYTES = 64 * 1024

--- `name` in full: one without a folder is in the folder the shell is in. An
--- older TOS cannot say which that is, and leaves it as it was.
local function inFull(name)
  return fs and fs.resolve and fs.resolve(name) or name
end

local function loadFile(path)
  if not haveFs() then return nil, "no filesystem access" end
  if not fs.exists(path) then return nil, nil end     -- a new document
  local ok, data, why = pcall(fs.readFile, path)
  if not ok or not data then return nil, tostring(data or why or "cannot read") end
  if #data > MAX_DOC_BYTES then
    return nil, string.format("%d bytes; the limit is %d", #data, MAX_DOC_BYTES)
  end
  return data
end

local function writeAll(path, text)
  --! fs.writeFile refuses by RETURNING false and a reason, not by throwing,
  --! so pcall alone called a refused save a success, and the document was
  --! marked saved when it was not. (build/test_addon_fs_refusals.py)
  local ok, done, why = pcall(fs.writeFile, path, text)
  if not ok then return false, tostring(done or "write failed") end
  if done == false or done == nil then
    return false, (tostring(why or "the write was refused"):gsub("^Write failed: ", ""))
  end
  --! A drive pool answers a write its disk had no room for as if it had been
  --! done, so a write counts once the disk says it holds it all.
  local got = fs.size and fs.exists(path) and tonumber((fs.size(path))) or #text
  if got < #text then
    return false, string.format("the disk holds only %d of its %d bytes", got, #text)
  end
  return true
end

--- Write over the file at `path`, and put it back as it was if that fails.
local function overwrite(path, text)
  local okR, old = pcall(fs.readFile, path)
  local ok, why = writeAll(path, text)
  if ok then return true end
  if okR and type(old) == "string" and fs.readFile(path) ~= old and not writeAll(path, old) then
    why = why .. "; the old file is damaged"
  end
  return false, why
end

--! A SAVE THAT FAILS NEVER COSTS THE OLD DOCUMENT. Writing a file empties it
--! first, so a save on a full disk left neither the old text nor the new.
--! With room for a second copy the new one is written beside it and takes
--! its name once it is whole; with room only once the old bytes are free,
--! or in a folder that takes no new file, it is written in place; with no
--! room nothing is touched. The kernel's own writeFileAtomic has no
--! in-place half, and an older TOS does not give it to programs, so the
--! steps are here. (test_write_ui.lua)
local function saveFile(path, text)
  if not haveFs() then return false, "no filesystem access" end
  if not fs.exists(path) then
    local ok, why = writeAll(path, text)
    if not ok and fs.exists(path) then pcall(fs.remove, path) end   -- a cut-off new file
    return ok, why
  end
  local free = fs.spaceFree and tonumber((fs.spaceFree(path))) or nil
  --! No size at all is a share whose answer was lost, not a full disk.
  if fs.spaceTotal and (tonumber((fs.spaceTotal(path))) or 0) <= 0 then free = nil end
  if free == nil or free >= #text + 1024 then
    --! The name the kernel's own saves use: the machine stopping between the
    --! two steps below leaves the new copy only under this name, and the next
    --! boot gives it its own back (fs.sweepAtomic, in the home folders).
    local tmp = path .. ".tos-tmp"
    local ok, why = writeAll(tmp, text)
    local there = fs.exists(tmp)
    if ok and there then
      pcall(fs.remove, path)
      if fs.exists(path) then
        pcall(fs.remove, tmp)
        return false, "the old file could not be replaced"
      end
      local okR, moved, rWhy = pcall(fs.rename, tmp, path)
      if okR and moved then return true end
      return false, "it was written as " .. tmp .. " and could not be renamed: "
        .. tostring(okR and rWhy or moved)
    end
    pcall(fs.remove, tmp)
    if there or ok then return false, why or "the new copy could not be read back" end
    return overwrite(path, text)                      -- this folder takes no new file
  end
  local old = fs.size and tonumber((fs.size(path))) or 0
  if free + old < #text then
    return false, string.format("not enough room: %d bytes short", #text - free - old)
  end
  return overwrite(path, text)
end

-- ══════════════════════════════════════════════════════════════════════
-- The word processor
-- ══════════════════════════════════════════════════════════════════════
--- `composed`, when given, is the document's text from another program
--- (calc's /Print Document): it opens as unsaved work at `path`, and
--- nothing reaches the disk unless the operator saves it.
local function run(path, o, composed)
  local Dv = screen(o, 46, 12)
  if not Dv then return end
  local T, W, H = Dv.T, Dv.W, Dv.H

  local raw, lErr
  if composed then
    raw = tostring(composed)
  else
    raw, lErr = loadFile(path)
    if lErr then o("Cannot open " .. path .. ": " .. lErr, 0xFF5555); return end
  end
  local isNew = (raw == nil)

  local buf, finalNewline = D_.toBuffer(raw or "")
  local cy, cx  = 1, 1        -- cursor line, column (1 = before first char)
  local top     = 1           -- first visible buffer line
  local dirty   = composed ~= nil
  local status  = isNew and ("New document: " .. path) or nil
  if composed then status = "Not saved yet: F2 saves it as " .. path end
  --! A save cut short on a disk the boot does not look through: the document
  --! looked like one that had never been written (see saveFile).
  if isNew and not composed and haveFs() and fs.exists(path .. ".tos-tmp") then
    status = "Not here, but a save of it was cut short: open " .. (path:match("[^/]+$") or path) .. ".tos-tmp"
  end
  local pageView = false
  local pvPage, pvTop = 1, 0  -- the sheet shown, and how many of its lines are above the screen

  -- Wrapping is the expensive thing this program does, and doing all of
  -- it per character on a T1 turns typing into a slideshow. `stale` marks
  -- a change; draw() resolves it once per frame, and `wrapped` keeps the
  -- lines that are as they were.
  local parsed, pages, stats
  local stale, wrapped, bytes = true, {}, 0

  -- Measure with the attached printer where there is one, so the page
  -- breaks the rail shows are the breaks the paper will have. With no
  -- printer we fall back to the transcribed width table and SAY so —
  -- an estimated break and a real one are not equally trustworthy.
  local measure, maxWidth, metricSrc = fmt.width, fmt.MAX_WIDTH, "estimated"
  if P and P.available() then
    measure  = P.measurer()
    maxWidth = P.maxWidth()
    local _, src = P.width("M")
    if src == "component" then metricSrc = "printer" end
  end

  local function relayout()
    if not stale then return end
    parsed = D_.parse(buf)
    pages  = D_.layout(parsed, { measure = measure, maxWidth = maxWidth, cache = wrapped })
    stats  = D_.stats(parsed, pages)
    bytes  = #buf
    for _, line in ipairs(buf) do bytes = bytes + #line end
    stale  = false
  end

  local function touch() dirty = true; stale = true end

  --- Whether `n` bytes more still make a document this program will open.
  --! It took more than it could read back: a document grown past the limit was
  --! saved, and never opened again.
  local function room(n)
    if bytes + n <= MAX_DOC_BYTES then return true end
    pcall(computer.beep, 440, 0.05)
    status = string.format("Full: a document holds %d KB. Go on in a second one.", MAX_DOC_BYTES // 1024)
    return false
  end

  -- ── Drawing ────────────────────────────────────────────────────────
  local bodyTop, bodyBottom = 3, H - 2
  local bodyRows = bodyBottom - bodyTop + 1

  local function drawHeader()
    relayout()
    Dv.fill(1, 1, W, 1, " ", T.bg, T.border)
    local name = path:match("[^/]+$") or path
    local left = "WRITE  " .. name .. (dirty and " *" or "")
    Dv.set(2, 1, left, T.bg, T.border)
    local right = "Title: " .. (parsed.title or "(untitled)")
    if len(left) + len(right) + 5 <= W then
      Dv.set(W - len(right), 1, right, T.bg, T.border)
    end

    -- The rail. This is the program's reason to exist, so it says the
    -- things a plain editor cannot: which sheet the cursor is on, how
    -- full that sheet is, and what the whole document will cost.
    local page = D_.pageFor(pages, cy) or 1
    local _, lineOnPage = D_.locate(pages, cy)
    local cost = D_.cost(pages, 1)
    -- The short one is for a screen of 50 columns, where the cost was past
    -- the edge.
    local rail
    for _, f in ipairs({ "page %d/%d  line %s/%d  %d words  %d sheet(s), %d black, %d colour  [%s widths]",
                         "p%d/%d line %s/%d %dw  %dsh %dbk %dcol [%s]" }) do
      rail = string.format(f, page, #pages, lineOnPage and tostring(lineOnPage) or "-", fmt.MAX_LINES,
        stats.words, cost.paper, cost.black, cost.color, metricSrc)
      if len(rail) <= W then break end
    end
    Dv.set(1, 2, pad(rail, W), T.dim, T.bg)
  end

  local textW = W - 5                       -- what the gutter leaves
  local rowOf = {}                          -- screen row -> line of the document, and how far it has slid
  local function drawSource()
    Dv.fill(1, bodyTop, W, bodyRows, " ", T.fg, T.bg)
    rowOf = {}
    -- Where each sheet begins, drawn as a rule across the text. This is
    -- the page break made visible in the place you are actually typing,
    -- rather than in a separate preview you have to go and look at.
    local breakAt = {}
    for p = 2, #pages do
      local first = pages[p][1]
      if first and first.src then breakAt[first.src] = p end
    end
    --! The rule takes a row of its OWN above that line. It used to be drawn
    --! in the line's place, so the first line of every sheet but the first
    --! was never on the screen, not even to type in. The rows a sheet break
    --! takes are known only after the layout, so the last of the scrolling
    --! is done here: down until the cursor's line fits.
    local rows = 0
    for n = top, cy do rows = rows + (breakAt[n] and 2 or 1) end
    while rows > bodyRows and top < cy do
      rows = rows - (breakAt[top] and 2 or 1)
      top = top + 1
    end
    local y, n = bodyTop, top
    while y <= bodyBottom and buf[n] do
      if breakAt[n] then
        Dv.set(1, y, string.rep("─", math.max(0, W - 12))
          .. string.format(" page %d ", breakAt[n]), T.border, T.bg)
        y = y + 1
        if y > bodyBottom then break end
      end
      local line = buf[n]
      local isDirective = line:sub(1, 1) == "." and line:sub(1, 2) ~= ".."
      local fg = isDirective and T.title or T.fg
      -- A paragraph is one long line: the cursor's line slides left so the
      -- place being typed in is on the screen.
      local off = (n == cy and cx > textW) and (cx - textW) or 0
      -- The gutter carries the source line number; a document that
      -- warns about line 14 is useless if you cannot find line 14.
      Dv.set(1, y, string.format("%4d ", n), T.dim, T.bg)
      Dv.set(6, y, pad(sub(line, off + 1), textW), fg, T.bg)
      rowOf[y] = { n, off }
      if off > 0 then Dv.set(6, y, "…", T.dim, T.bg) end
      if n == cy then
        -- Cursor: rendered as an inverted cell rather than a hardware
        -- cursor, which OC does not have.
        local ch = sub(line, cx, cx)
        if ch == "" then ch = " " end
        Dv.set(6 + cx - 1 - off, y, ch, T.bg, T.hi)
      end
      y, n = y + 1, n + 1
    end
  end

  local pvRows = bodyRows - 1
  --- Turn the page view by `d`: through the sheet first, where the screen is
  --- too low to hold one, and then to the next.
  --! A sheet has 20 lines and a screen of 16 rows showed the first eleven.
  local function turn(d)
    local n = #(pages[pvPage] or {})
    if d > 0 then
      if pvTop + pvRows < n then pvTop = math.min(pvTop + pvRows, n - pvRows)
      elseif pvPage < #pages then pvPage, pvTop = pvPage + 1, 0 end
    elseif pvTop > 0 then pvTop = math.max(0, pvTop - pvRows)
    elseif pvPage > 1 then
      pvPage = pvPage - 1
      pvTop = math.max(0, #(pages[pvPage] or {}) - pvRows)
    end
  end

  local function drawPageView()
    Dv.fill(1, bodyTop, W, bodyRows, " ", T.fg, T.bg)
    local page = pages[pvPage] or {}
    local head = string.format("── sheet %d of %d ──", pvPage, #pages)
    if #page > pvRows then
      head = head .. string.format(" lines %d to %d of %d", pvTop + 1, math.min(#page, pvTop + pvRows), #page)
    end
    Dv.set(2, bodyTop, head, T.title, T.bg)
    for i = 1, pvRows do
      local y, entry = bodyTop + i, page[pvTop + i]
      if not entry then break end
      local text = entry.text
      -- Centring is shown centred. The printed page is 164 PIXELS wide
      -- and the screen is 80 CELLS, so this is an impression of the
      -- layout and not a facsimile — which is exactly why the rail
      -- reports numbers and this view does not claim to be WYSIWYG.
      local inner = W - 4
      if entry.align == "center" then
        text = string.rep(" ", math.max(0, (inner - len(text)) // 2)) .. text
      end
      Dv.set(3, y, pad(text, inner), entry.color and T.warn or T.fg, T.bg)
    end
    if #page == 0 then
      Dv.set(3, bodyTop + 1, "(this sheet is empty)", T.dim, T.bg)
    end
  end

  local function drawFooter()
    if status then
      Dv.set(1, H - 1, pad(status, W), T.hi, T.bg)
    else
      local warn = parsed.warnings[1]
      if warn then
        Dv.set(1, H - 1, pad(string.format("line %d: %s", warn.line, warn.text), W),
          T.warn, T.bg)
      else
        Dv.fill(1, H - 1, W, 1, " ", T.fg, T.bg)
      end
    end
    local help
    for _, h in ipairs(pageView and { "F5 edit · PgUp/PgDn sheet · F3 print · ", "F5 edit · PgUp/PgDn sheet · " } or {
        "F1 help · F2 save · F3 print · F4 title · F5 pages · F6 break · F7 centre · ",
        "F1 help · F2 save · F3 print · F5 pages · ", "F1 help · F2 save · F3 print · " }) do
      help = h .. quitLabel() .. " quit"
      if len(help) <= W - 2 then break end
    end
    Dv.fill(1, H, W, 1, " ", T.bg, T.border)
    Dv.set(2, H, pad(help, W - 2), T.bg, T.border)
  end

  local function draw()                     -- between them these cover every row
    Dv.show(function()
      relayout()
      drawHeader()
      if pageView then drawPageView() else drawSource() end
      drawFooter()
    end)
  end

  -- ── Modal helpers ──────────────────────────────────────────────────
  local function prompt(label, default)
    local s = tostring(default or "")
    local fresh = s ~= ""                -- the first letter typed replaces it
    while true do
      -- The end of a long name is the part being typed.
      Dv.set(1, H - 1, pad(label .. " " .. tail(s, W - len(label) - 2) .. "_", W), T.title, T.bg)
      local kind, ch, code = pull()
      local typed = kind == "paste" and ch:gsub("[%c]", "") or kind == "key" and D_.typed(ch)
      if kind == "focus" then Dv.forget(); draw()
      elseif kind == "key" and code == K.ENTER then return s
      -- ^Q cancels, not Esc: Esc never arrives (see the key block above).
      elseif kind == "key" and isQuit(ch, code) then return nil
      elseif kind == "key" and code == K.BACK then s = sub(s, 1, len(s) - 1); fresh = false
      elseif typed and typed ~= "" then
        --! Only a letter ends `fresh`: Shift is a key too, and a name used to
        --! be added to the end of the old one.
        if fresh then s = ""; fresh = false end
        s = s .. typed
      end
    end
  end

  --- true, false, or nil when the quit key answered neither. `name` stands for
  --- %s in the question, and gives way when the line is too long: what to press
  --- was past the edge.
  local function confirm(question, hint, name)
    hint = "  " .. (hint or "(Y/N)")
    if name then
      local free = math.max(8, W - len(question) + 2 - len(hint))
      question = question:gsub("%%s", function() return tail(name, free) end)
    end
    while true do
      Dv.set(1, H - 1, pad(question .. hint, W), T.warn, T.bg)
      local kind, ch, code = pull()
      if kind == "focus" then Dv.forget(); draw()
      elseif kind == "key" and isQuit(ch, code) then return nil
      --! A letter is its number in Unicode, and string.char stops at 255: "н",
      --! on the key of Y, ended the program and the document with it.
      elseif kind == "key" and ch and ch < 128 then
        local c = string.char(ch):lower()
        if c == "y" then return true end
        if c == "n" then return false end
      end
    end
  end

  local function showHelp()
    local lines = {                                  -- 44 columns, for the smallest screen
      "WRITE — a word processor for TOS",
      "",
      "The line under the name shows which printed",
      "sheet the cursor is on, how full it is, and",
      "what the document costs in paper and ink.",
      "",
      "F2 or ^S  save          F5  the printed pages",
      "F3        print         F6  new page here",
      "F4        title         F7  centre from here",
      "",
      "Formatting is a DOT COMMAND at the start of",
      "a line. The file stays plain text to read,",
      "search and mail:",
      "",
      ".title My Report  the printed item's name",
      ".center / .left   from here on",
      ".color 0xFF0000   from here on; .color off",
      ".page             start a new sheet",
      ".nf / .fi         lines as typed / filled",
      "..text            a line that starts with .",
      "",
      "Colour costs one unit of COLOUR ink a line,",
      "counted by itself in the line at the top.",
    }
    local from = 0
    while true do
      Dv.fill(1, bodyTop, W, bodyRows, " ", T.fg, T.bg)
      for i = 1, bodyRows do
        if lines[from + i] then
          Dv.set(2, bodyTop + i - 1, pad(lines[from + i], W - 2), from + i == 1 and T.title or T.fg, T.bg)
        end
      end
      local last = math.max(0, #lines - bodyRows)
      Dv.set(1, H - 1, pad(last > 0 and " PgUp/PgDn: more. Any other key goes back." or " Any key goes back.", W), T.hi, T.bg)
      local kind, ch, code = pull()
      if kind == "scroll" then code = (tonumber(ch) or 0) > 0 and K.UP or K.DOWN end
      if kind == "focus" then Dv.forget(); draw()
      elseif code == K.PGDN or code == K.DOWN then from = math.min(last, from + bodyRows)
      elseif code == K.PGUP or code == K.UP then from = math.max(0, from - bodyRows)
      -- Shift and Ctrl by themselves are no answer.
      elseif kind ~= "key" or (ch or 0) ~= 0 or (code or 0) >= 59 then return end
    end
  end

  -- ── Actions ────────────────────────────────────────────────────────
  --! A file this account may not write, or a full disk, would leave the
  --! text with nowhere to go, so a save after a failed one asks for a name.
  local refused = false
  local ours = composed == nil       -- a composed document has not been here yet
  local function doSave()
    local target = path
    if refused then
      target = prompt("Save as:", path)
      if not target or target == "" then status = "Not saved."; return false end
      target = inFull(target)
      if target:sub(1, 1) ~= "/" then
        status = "Not saved: give a full path (e.g. /home/report.txt)."
        return false
      end
    end
    if haveFs() and fs.isDirectory(target) then
      refused = true
      status = "NOT SAVED: " .. target .. " is a folder. F2: another name"
      return false
    end
    if (target ~= path or not ours) and haveFs() and fs.exists(target)
       and not confirm("Replace %s?", nil, target) then
      status = "Not saved."
      refused = true
      return false
    end
    local ok, err = saveFile(target, D_.serialize(buf, finalNewline))
    if not ok then
      refused = true
      status = "NOT SAVED: " .. tostring(err) .. ". F2: another name"
      return false
    end
    path, refused, ours = target, false, true
    dirty = false
    status = "Saved " .. path
    return true
  end

  local function doPrint()
    relayout()
    if not P then
      status = "The printer driver is not available (pkg enable printer)."
      return
    end
    if not P.available() then
      status = "No printer: " .. tostring(P.unavailableReason())
      return
    end
    local cost = D_.cost(pages, 1)
    if not confirm(string.format("Print %d sheet(s), %d black, %d colour?",
        cost.paper, cost.black, cost.color)) then
      status = "Not printed."
      return
    end
    -- Built page by page from the LAID-OUT document rather than handed
    -- to the driver as raw text: the pagination on screen and the
    -- pagination on paper are then the same computation, not two that
    -- have to be kept agreeing.
    local job = P.job(parsed.title or (path:match("[^/]+$") or "Document"))
    for i, page in ipairs(pages) do
      if i > 1 then job:pageBreak() end
      for _, entry in ipairs(page) do
        local okL, lErr2 = job:line(entry.text, entry.color, entry.align)
        if not okL then status = "Cannot print: " .. tostring(lErr2); return end
      end
    end
    local okC, why = job:check()
    if not okC then
      status = "Refused: " .. tostring(why)
      return
    end
    local printed, pErr, partial = job:commit()
    if not printed then
      status = "Print failed: " .. tostring(pErr)
      if (partial or 0) > 0 then
        status = status .. string.format(" (%d sheet(s) DID print)", partial)
      end
      return
    end
    status = string.format("Printed %d sheet(s).", printed)
  end

  local function setTitle()
    local t = prompt("Title:", parsed.title or "")
    if t == nil then return end
    if t ~= "" and not room(#t + 8) then return end
    -- Written as a .title line at the top of the buffer, because the
    -- source file is the document: a title kept only in memory would
    -- vanish on save and reappear as a mystery on reload.
    for i, line in ipairs(buf) do
      if line:match("^%.title%s") or line == ".title" then
        if t == "" and #buf > 1 then                  -- none: the line goes
          table.remove(buf, i)
          if cy > i then cy = cy - 1 elseif cy == i then cx = 1 end
          if cy > #buf then cy = #buf end
        else buf[i] = ".title " .. t end
        touch(); status = t == "" and "No title." or "Title set."
        return
      end
    end
    if t == "" then return end
    table.insert(buf, 1, ".title " .. t)
    cy = cy + 1
    touch(); status = "Title set."
  end

  local function insertLine(text)
    if not room(#text + 1) then return end
    table.insert(buf, cy, text)
    cy = cy + 1; cx = 1
    touch()
  end

  local function toggleCentre()
    -- Insert the directive above the current line, or flip an existing
    -- one — pressing F7 twice should undo itself rather than stack.
    local prev = buf[cy - 1]
    if prev == ".center" then buf[cy - 1] = ".left"; touch(); status = "Left."; return end
    if prev == ".left" then buf[cy - 1] = ".center"; touch(); status = "Centred."; return end
    if not room(8) then return end
    table.insert(buf, cy, ".center")
    cy = cy + 1
    touch(); status = "Centred."
  end

  -- ── Cursor ─────────────────────────────────────────────────────────
  local function clampCursor()
    if cy < 1 then cy = 1 end
    if cy > #buf then cy = #buf end
    cx = math.max(1, math.min(cx, len(buf[cy]) + 1))
    if cy < top then top = cy end
    if cy > top + bodyRows - 1 then top = cy - bodyRows + 1 end
    if top < 1 then top = 1 end
  end

  --- Put `text` in at the cursor, whatever it is made of.
  local function insert(text)
    text = text:gsub("\r\n?", "\n"):gsub("\t", "    "):gsub("[^\n%C]", "")
    if text == "" or not room(#text) then return end
    local rest = sub(buf[cy], cx)
    local head = sub(buf[cy], 1, cx - 1)
    local first = true
    for piece in (text .. "\n"):gmatch("(.-)\n") do
      if not first then cy = cy + 1; table.insert(buf, cy, ""); head = "" end
      buf[cy], first = head .. piece, false
    end
    cx = len(buf[cy]) + 1
    buf[cy] = buf[cy] .. rest
    touch(); clampCursor()
  end

  -- ── Main loop ──────────────────────────────────────────────────────
  draw()
  while true do
    local kind, ch, code = pull()
    if kind ~= "focus" then status = nil end

    if kind == "paste" then
      if not pageView then insert(ch) end

    elseif kind == "touch" then
      local at = not pageView and rowOf[code]
      if at then cy, cx = at[1], ch - 5 + at[2]; clampCursor() end

    elseif kind == "scroll" then
      local d = (tonumber(ch) or 0) > 0 and -1 or 1
      if pageView then turn(d) else cy = cy + 3 * d; clampCursor() end

    elseif kind == "focus" then Dv.forget()  -- and the drawing below

    elseif isQuit(ch, code) then
      --! A save that did not happen does not close the document: it is
      --! the only copy of what was typed. Nor does the quit key pressed
      --! twice, which used to answer the question with "no".
      local leave = true
      if dirty then
        local answer = confirm("Save %s first?", "(Y/N, " .. quitLabel():match("^%S+") .. " to go back)", path)
        if answer == nil then leave = false
        elseif answer then leave = doSave() end
      end
      if leave then break end

    elseif code == K.F1 then
      showHelp()

    elseif code == K.F2 or ch == 19 then     -- F2 / ^S
      doSave()

    elseif code == K.F3 then
      doPrint()

    elseif code == K.F4 then
      setTitle()

    elseif code == K.F5 then
      relayout()
      pageView = not pageView
      pvPage = math.min(math.max(1, D_.pageFor(pages, cy) or 1), math.max(1, #pages))
      -- Where the screen is too low for a sheet, the part with the cursor.
      local p, l = D_.locate(pages, cy)
      pvTop = p == pvPage and l > pvRows and math.min(l - 1, #pages[p] - pvRows) or 0

    elseif pageView then
      -- Page view is read-only: it is a proof, not a second editor.
      if code == K.PGDN or code == K.DOWN or code == K.RIGHT then
        turn(1)
      elseif code == K.PGUP or code == K.UP or code == K.LEFT then
        turn(-1)
      end

    elseif code == K.F6 then
      insertLine(".page")

    elseif code == K.F7 then
      toggleCentre()

    elseif code == K.UP then
      cy = cy - 1; clampCursor()
    elseif code == K.DOWN then
      cy = cy + 1; clampCursor()
    elseif code == K.LEFT then
      if cx > 1 then cx = cx - 1
      elseif cy > 1 then cy = cy - 1; cx = len(buf[cy]) + 1 end
      clampCursor()
    elseif code == K.RIGHT then
      if cx <= len(buf[cy]) then cx = cx + 1
      elseif cy < #buf then cy = cy + 1; cx = 1 end
      clampCursor()
    elseif code == K.HOME then
      cx = 1
    elseif code == K.END then
      cx = len(buf[cy]) + 1
    elseif code == K.PGUP then
      cy = cy - bodyRows; clampCursor()
    elseif code == K.PGDN then
      cy = cy + bodyRows; clampCursor()

    elseif code == K.ENTER then
      insert("\n")

    elseif code == K.BACK then
      if cx > 1 then
        local line = buf[cy]
        buf[cy] = sub(line, 1, cx - 2) .. sub(line, cx)
        cx = cx - 1
        touch()
      elseif cy > 1 then
        local prevLen = len(buf[cy - 1])
        buf[cy - 1] = buf[cy - 1] .. buf[cy]
        table.remove(buf, cy)
        cy = cy - 1; cx = prevLen + 1
        touch()
      end
      clampCursor()

    elseif code == K.DEL then
      local line = buf[cy]
      if cx <= len(line) then
        buf[cy] = sub(line, 1, cx - 1) .. sub(line, cx + 1)
        touch()
      elseif cy < #buf then
        buf[cy] = line .. buf[cy + 1]
        table.remove(buf, cy + 1)
        touch()
      end

    elseif code == K.TAB then
      insert("    ")

    elseif D_.typed(ch) then
      insert(D_.typed(ch))
    end

    draw()
  end

  Dv.clear()
end

-- ══════════════════════════════════════════════════════════════════════
-- Command entry
-- ══════════════════════════════════════════════════════════════════════
local function writeCmd(args, o)
  args = args or {}
  local path = args[1]
  if not path or path == "help" then
    o("write — a word processor for TOS", 0xFFFF55)
    o("  write <path>     Open (or create) a document", 0xFFFFFF)
    o("", 0xFFFFFF)
    o("Unlike `edit`, it knows where the printed page breaks and", 0xAAAAAA)
    o("what the document will cost in paper and ink. Formatting", 0xAAAAAA)
    o("uses dot commands (.title .center .color .page), so the", 0xAAAAAA)
    o("file stays plain text.", 0xAAAAAA)
    if P and not P.available() then
      o("", 0xFFFFFF)
      o("No printer attached: composing and pagination still work.", 0xAAAAAA)
    end
    return
  end
  path = inFull(path)
  if path:sub(1, 1) ~= "/" then
    o("Give a full path (e.g. /home/report.txt).", 0xFF5555)
    return
  end
  run(path, o)
end

-- For other packages. calc's /Print Document lays a range out as pages
-- and hands them here, in its own process, so the operator lands in a
-- word processor holding the document — and decides whether it is ever
-- saved. A caller checks for `api` before using it: an older write has
-- none.
local api = {
  VERSION = "1.1.3",
  --- Open `text` as an unsaved document that F2 would save at `path`.
  open = function(path, text, o)
    o = o or print
    if type(path) ~= "string" or path:sub(1, 1) ~= "/" then
      o("write: a document needs a full path to be saved at.", 0xFF5555)
      return false
    end
    run(path, o, text or "")
    return true
  end,
}

return { commands = { write = writeCmd }, api = api }
