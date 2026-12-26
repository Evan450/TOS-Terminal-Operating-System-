-- SPDX-License-Identifier: GPL-3.0-or-later
-- Copyright (C) 2026 Discover! Interactive
-- ╔═════════════════════════════════════════════════════╗
-- ║  TOS Shell - Panels Dialogs                         ║
-- ║                                                     ║
-- ║  Two registers of attention a developer can pick    ║
-- ║  between, whatever the message:                      ║
-- ║   • NON-INTRUSIVE - promptInput / promptSearch.     ║
-- ║       A single line on the status row. The screen   ║
-- ║       behind it stays put; the operator can ignore  ║
-- ║       it. Good for ordinary input (filenames, find).║
-- ║   • DIALOG BOX    - dialog / alert / confirm.       ║
-- ║       A titled, framed box painted over the middle  ║
-- ║       of the screen (the MS-DOS INSTALL/ERROR/      ║
-- ║       GENERAL look) that blocks until the operator  ║
-- ║       answers. It is a GENERAL primitive, not a     ║
-- ║       danger siren: use it for anything that wants  ║
-- ║       a focused yes/no/ack — installs, results,     ║
-- ║       "are you sure". The `style` only chooses the  ║
-- ║       colour; reserve the red (danger/error) styles ║
-- ║       for the genuinely destructive so the colour   ║
-- ║       still means something.                        ║
-- ╚═════════════════════════════════════════════════════╝

-- A label is as wide as its cells, not its bytes.
local _, ustr = pcall(require, "kernel.ustr")
ustr = type(ustr) == "table" and ustr
  or { width = function(s) return #s end, fit = function(s, n) return s:sub(1, n) end }

local tc = require("shell.panels.textcol")

local M = {}

--! The standard close key (shell/keys.lua), read here rather than ^Q / Esc
--! being tested by hand, so `keys set quit F4` closes a dialog as it
--! closes everything else. Every dialog here takes typed letters (a text
--! field, hot letters, a typed word), so a printable binding is never
--! taken as quit -- a quit bound to "q" must still type a q.
--! (test_keys_readers.lua)
local function isQuit(ch, code)
  if ch and ch >= 32 and ch < 127 then return false end
  local ok, keys = pcall(require, "shell.keys")
  if ok and keys and keys.is then return keys.is("quit", ch, code) end
  return ch == 17 or code == 1
end

--! computer.pullSignal(t) returns THE MOMENT a signal arrives; `t` is
--! only the longest it will wait when nothing happens. So this number
--! does not affect how fast a keypress registers -- it only decides how
--! often the machine wakes up to be told nothing happened.
--!
--! It was 0.05: twenty wakeups a second, per open dialog, burning
--! per-tick call budget the whole time a box sat there waiting for
--! someone to read it. Every other wait in the kernel uses 0.5. A modal
--! dialog has nothing to animate, so it can afford to wait far longer
--! than any of them.
--!
--! Not infinite, deliberately. Waking occasionally redraws the box,
--! which self-heals the case the screen log already reports -- "Display
--! cache was wrong ... Something moved the glass without declaring it".
--! A dialog that blocked forever would stay corrupted forever.
local DIALOG_IDLE_WAIT = 5

-- Cached rather than require()d fresh in the fallback below: that branch
-- is already the rare one (only when the caller isn't on a coroutine),
-- but every iteration of a non-coroutine caller's own polling loop hits
-- it again, and there's no reason to pay a fresh require() on each one.
-- Deliberately NOT pcall'd: the original let a missing "computer" raise
-- here, and a cache must not quietly change that to "wait forever" --
-- an error surfaces loudly where a nil would have looped silently.
local computerMod
local function pullSignal()
  --! The good path: inside a coroutine this is a true event wait, and it
  --! hands control back to the scheduler so background services keep
  --! running while the box is up. The timeout below is the fallback for
  --! callers that are not on a coroutine.
  if coroutine.isyieldable and coroutine.isyieldable() then
    local P = package.loaded["kernel.process"]
    if P and P.promptWait then return P.promptWait() end
    return coroutine.yield()
  end
  computerMod = computerMod or require("computer")
  return computerMod.pullSignal(DIALOG_IDLE_WAIT)
end

--! A live tab runs its command again every second (`watch`), and nobody asked
--! for the question it may put: `watch pkg install x` had a box up whenever the
--! last one was answered. While S.unattended is set a question is its own "no",
--! and leaves word that it was put. (test_watch_no_questions.lua)
local function nobodyThere(S)
  if not S.unattended then return false end
  S.unattended = "asked"
  return true
end

-- Keep the END of a growing input visible: return the trailing `width`
-- columns of `text`. A field that just `:sub(1, W)`'d clipped the cursor
-- (and whatever you were typing — e.g. a long ".example" extension) off
-- the right edge once the line filled; this scrolls it left to follow the
-- cursor instead. Pure + testable.
function M.scrollTail(text, width)
  width = math.max(0, math.floor(width or 0))
  local cells = tc.cells(text)
  if cells <= width then return text end
  return tc.slice(text, cells - width + 1, cells)
end

-- Fit a prompt MESSAGE to the row, middle-ellipsized. The TAIL is what
-- carries the affordance ("? [y/N]: "), so an over-long message must
-- lose its middle, never its end — `pkg from-floppy` built an 88-column
-- question whose "[y/N]: " AND the echo of the typed answer both fell
-- off the right edge of an 80-column screen. Also reserves ~10 columns
-- so the typed input stays visible. Pure + testable.
function M.fitPrompt(msg, width)
  msg = tostring(msg or "")
  local budget = math.max(12, math.floor(width or 80) - 10)
  local cells = tc.cells(msg)
  if cells <= budget then return msg end
  local tail = math.min(16, budget - 8)
  local head = budget - tail - 3
  return tc.slice(msg, 1, head) .. "..." .. tc.slice(msg, cells - tail + 1, cells)
end

function M.promptInput(S, msg, maxLen, isPassword)
  local D, T, W = S.D, S.T, S.W
  local OUT_ROW = S.OUT_ROW
  if nobodyThere(S) then return nil end
  msg = M.fitPrompt(msg, W)
  local buf = ""
  while true do
    D.fill(1, OUT_ROW, W, 1, " ", T.fg, T.bg)
    local disp = isPassword and string.rep("*", #buf) or buf
    -- Reserve room for the prompt + the trailing cursor, then scroll the
    -- input so the cursor end stays on screen as it grows.
    local shown = M.scrollTail(disp, W - tc.cells(msg) - 1)
    D.set(1, OUT_ROW, tc.slice(msg .. shown .. "_", 1, W), T.title, T.bg)
    local sig, _, ch2, co2 = pullSignal()
    if sig == "key_down" then
      if co2 == 28 then return buf
      elseif isQuit(ch2, co2) then return nil
      elseif co2 == 14 then buf = buf:sub(1, tc.prevCol(buf, #buf + 1) - 1)
      -- A password is ASCII (users.lua): a letter it cannot have is not taken.
      elseif tc.typed(ch2) and (ch2 < 127 or not isPassword) and tc.cells(buf) < (maxLen or 64) then
        buf = buf .. tc.typed(ch2)
      end
    elseif sig == "clipboard" and type(ch2) == "string" and not isPassword then
      buf = tc.slice(buf .. ch2:gsub("\n", ""), 1, maxLen or 64)
    end
  end
end

-- ============================================================
-- Intrusive modal box (pure geometry, then the interactive shells)
-- ============================================================

-- Word-wrap `text` to `width` columns. Honours explicit newlines and
-- hard-breaks any single word longer than the column. Pure + testable.
function M.wrapText(text, width)
  width = math.max(1, math.floor(width or 40))
  local lines = {}
  for rawLine in (tostring(text) .. "\n"):gmatch("(.-)\n") do
    if rawLine == "" then
      lines[#lines + 1] = ""
    else
      local cur = ""
      for word in rawLine:gmatch("%S+") do
        while tc.cells(word) > width do   -- a single over-long token
          if cur ~= "" then lines[#lines + 1] = cur; cur = "" end
          lines[#lines + 1] = tc.slice(word, 1, width)
          word = word:sub(tc.colOf(word, width + 1))
        end
        if cur == "" then cur = word
        elseif tc.cells(cur) + 1 + tc.cells(word) <= width then cur = cur .. " " .. word
        else lines[#lines + 1] = cur; cur = word end
      end
      if cur ~= "" then lines[#lines + 1] = cur end
    end
  end
  if #lines == 0 then lines[1] = "" end
  return lines
end

-- Lay a row of buttons out as a single string + per-button spans
-- (1-based column ranges within the row, and what is drawn there). Used for
-- both drawing and click hit-testing, so the two can never drift. Pure +
-- testable.
function M.layoutButtons(labels)
  local parts, spans, col = {}, {}, 1
  for i, lbl in ipairs(labels) do
    if i > 1 then parts[#parts + 1] = "   "; col = col + 3 end
    local cell = "[ " .. lbl .. " ]"
    parts[#parts + 1] = cell
    local w = ustr.width(cell)
    spans[i] = { s = col, e = col + w - 1, text = cell }
    col = col + w
  end
  return table.concat(parts), spans, (col - 1)
end

-- Centre a content box (contentW x contentH interior, excluding the
-- frame) on a W x H screen. Returns the outer rect {x,y,w,h}, clamped
-- to the screen. Pure + testable.
function M.boxRect(W, H, contentW, contentH)
  local w = math.min(W, math.max(1, contentW) + 4)   -- frame + 1 pad each side
  local h = math.min(H, math.max(1, contentH) + 2)   -- frame top + bottom
  local x = math.max(1, math.floor((W - w) / 2) + 1)
  local y = math.max(1, math.floor((H - h) / 2) + 1)
  return { x = x, y = y, w = w, h = h }
end

-- A dialog STYLE is pure presentation: which theme colour the frame and
-- title wear. It is NOT a claim that the dialog is dangerous — a dialog
-- box is a general way to talk to the operator (à la the MS-DOS
-- INSTALL/ERROR/GENERAL boxes), usable for anything from "package
-- installed" to "are you sure". Pick the style whose colour fits.
--   info/install -> accent (title colour)   general/plain -> neutral
--   warn -> warning (amber)                  danger/error  -> error (red)
local STYLES = {
  info    = { frame = "title",   title = "title"   },
  install = { frame = "title",   title = "title"   },
  warn    = { frame = "warning", title = "warning" },
  danger  = { frame = "error",   title = "error"   },
  error   = { frame = "error",   title = "error"   },
  general = { frame = "border",  title = "fg"      },
  plain   = { frame = "border",  title = "fg"      },
}
-- Default title shown when a caller gives a style but no explicit title.
local STYLE_TITLE = {
  info = "Information", install = "Install", warn = "Warning",
  danger = "Warning",  error = "Error",     general = "Message",
  plain = "Message",
}

--- The empty box: a centred frame with a "╡ Title ╞" tab on the top border and
--- an optional drop shadow, around contentW x contentH cells. Returns where it
--- is ({x,y,w,h}, frame included) and its background.
function M.frame(S, style, title, contentW, contentH, shadow)
  local D, T, W, H = S.D, S.T, S.W, S.H
  local meta = STYLES[style] or STYLES.general
  local frameColor = T[meta.frame] or T.border or T.fg
  local titleColor = T[meta.title] or T.fg
  title = title or ""
  -- Visual grammar rule 1: dialogs are MODAL, so they wear the
  -- double-line frame (+ the existing ▓-tinted shadow). Passive
  -- containers (tiles, panes) keep single-line — see ui.drawTile.
  local titleTab = (title ~= "") and ("╡ " .. title .. " ╞") or nil
  local titleCols = titleTab and ustr.width(titleTab) or 0

  local r = M.boxRect(W, H, math.max(contentW, titleCols - 2), contentH)
  local interior = r.w - 2                     -- columns between the side frames
  local bg = T.panel_bg or T.bg

  -- Drop shadow first (offset one row down / one col right), so the box
  -- paints on top. A near-black tint; on a black theme it just blends in
  -- harmlessly, on a lighter theme it reads as depth like the DOS look.
  -- None beside a box as wide as the screen: it left one letter of the row
  -- under it standing.
  if shadow ~= false and r.x + r.w <= W then
    local sh = 0x1A1A1A
    D.set(r.x + 1, r.y + r.h, string.rep(" ", r.w), sh, sh)         -- bottom edge
    for row = 1, r.h do
      D.set(r.x + r.w, r.y + row, " ", sh, sh)                      -- right edge
    end
  end

  -- Frame. Each box char is one column but 3 bytes — draw whole runs and
  -- never byte-slice them (a column-count :sub would cut one in half and
  -- corrupt the line on a real Unicode GPU).
  D.set(r.x, r.y, "╔" .. string.rep("═", interior) .. "╗", frameColor, bg)
  for row = 1, r.h - 2 do
    D.set(r.x, r.y + row, "║" .. string.rep(" ", interior) .. "║", frameColor, bg)
  end
  D.set(r.x, r.y + r.h - 1, "╚" .. string.rep("═", interior) .. "╝", frameColor, bg)

  -- Centre the "╡ Title ╞" tab on the top border (interior >= titleCols by
  -- construction). Drawn whole, in the title colour, over the ═ run.
  if titleTab then
    local off = math.max(0, math.floor((interior - titleCols) / 2))
    D.set(r.x + 1 + off, r.y, titleTab, titleColor, bg)
  end
  return r, bg
end

--- The buttons, centred on row `y` of the box `r`, with number `focus` lit (or
--- none). Returns their on-screen rects for click hit-testing.
function M.buttonRow(S, r, y, bg, labels, focus)
  local D, T = S.D, S.T
  local _, spans, btnW = M.layoutButtons(labels)
  local baseX = r.x + 1 + math.max(0, math.floor((r.w - 2 - btnW) / 2))
  local rects = {}
  for i, s in ipairs(spans) do
    local focused = (i == focus)
    local fg = focused and (T.selected_fg or bg) or T.fg
    local cbg = focused and (T.selected_bg or T.highlight) or bg
    D.set(baseX + s.s - 1, y, s.text, fg, cbg)
    rects[i] = { x1 = baseX + s.s - 1, x2 = baseX + s.e - 1, y = y, label = labels[i] }
  end
  return rects
end

-- A whole dialog: frame, message, buttons. Returns the button rects.
local function drawDialog(S, style, title, lines, labels, focus, shadow)
  local _, _, contentW = M.layoutButtons(labels)
  for _, l in ipairs(lines) do contentW = math.max(contentW, ustr.width(l)) end
  local r, bg = M.frame(S, style, title, contentW, #lines + 2, shadow)   -- blank + button row
  for i, l in ipairs(lines) do              -- left-aligned, one pad column in
    S.D.set(r.x + 2, r.y + i, ustr.fit(l, r.w - 4), S.T.fg, bg)
  end
  return M.buttonRow(S, r, r.y + #lines + 2, bg, labels, focus)
end

-- Block until one of the buttons is chosen. Keyboard: Left/Right or Tab
-- move focus, Enter accepts, Esc picks `escIndex`, and any label's first
-- letter is a hotkey. Touch: a click inside a button rect picks it.
-- Returns the 1-based index of the chosen button.
--! REPAINT ON CHANGE, NOT ON EVERY SIGNAL.
--!
--! These loops used to call drawDialog at the top of each iteration, so
--! the whole box -- shadow, frame runs, title tab, every message line and
--! every button -- was re-emitted for ANY signal that woke the loop. A
--! modal dialog waits inside coroutine.yield(), which returns on whatever
--! the scheduler resumes it with: a timer, a modem message, a component
--! event. None of those change the box.
--!
--! On a machine with room for the dirty-cell shadow that was invisible
--! (identical cells elide). The operator's box is not that machine: the
--! shadow is memory-gated off on a tight seat, every repaint reaches the
--! GPU, and the buttons visibly flickered while a dialog sat waiting.
--!
--! So: draw once, then only after something the box shows has actually
--! moved. The repaint that does happen is wrapped in the seat's frame, so
--! it lands in one blit instead of arriving cell by cell.
--! (test_dialog_repaint.lua)
function M.inFrame(S, draw, ...)
  local D = S.D
  local framed = D and D.beginFrame and D.beginFrame()
  if not framed then return draw(S, ...) end
  local ok, res = pcall(draw, S, ...)
  D.endFrame()
  if not ok then error(res, 0) end
  return res
end
local function framedDraw(S, ...) return M.inFrame(S, drawDialog, ...) end

-- For a box that lives in a file of its own (form.lua).
M.pullSignal, M.isQuit, M.nobodyThere = pullSignal, isQuit, nobodyThere

local function dialogLoop(S, style, title, lines, labels, focus, escIndex, shadow, closeIf)
  -- Build a first-letter hotkey map (lowercased).
  local hot = {}
  for i, l in ipairs(labels) do
    local c = l:sub(1, 1):lower()
    if c ~= "" and not hot[c] then hot[c] = i end
  end
  local rects = framedDraw(S, style, title, lines, labels, focus, shadow)
  while true do
    local lastFocus = focus
    local sig, _, b, c = pullSignal()
    -- Answered somewhere else (another seat's copy of the same notice):
    -- close with no answer of our own. Checked before the signal, so a
    -- key that arrives in the same breath is not taken as a second one.
    if closeIf and closeIf() then return nil end
    if sig == "key_down" then
      if c == 28 then return focus                       -- Enter
      -- ^Q cancels. Esc is still accepted, but it never arrives in real
      -- Minecraft (it closes the screen GUI), so a dialog that offered
      -- only Esc was a dialog with no way out but answering it.
      elseif isQuit(b, c) then return escIndex           -- the quit key
      elseif c == 203 then focus = (focus > 1) and (focus - 1) or #labels   -- Left
      elseif c == 205 or c == 15 then                    -- Right / Tab
        focus = (focus < #labels) and (focus + 1) or 1
      elseif b and b >= 32 and b < 127 then
        local i = hot[string.char(b):lower()]
        if i then return i end
      end
    elseif sig == "touch" and type(b) == "number" and type(c) == "number" then
      for i, rt in ipairs(rects) do
        if c == rt.y and b >= rt.x1 and b <= rt.x2 then return i end
      end
    end
    -- Only the focused button can have changed; nothing else in the box
    -- moves while it is up.
    if focus ~= lastFocus then
      rects = framedDraw(S, style, title, lines, labels, focus, shadow)
    end
  end
end

--- GENERAL dialog box — the reusable primitive. Shows a titled, framed,
--- centred box with a wrapped message and one or more buttons, and blocks
--- until the operator picks one. Returns the chosen button's 1-based index.
--- `opts` = {
---   title    = string,                       -- centred on the top border
---   message  = string,                       -- body (word-wrapped)
---   buttons  = { "OK" } | {"Yes","No"} | ..., -- labels, left to right
---   style    = "info"|"install"|"warn"|"danger"|"error"|"general",
---   default  = index of the initially-focused button (default 1),
---   escIndex = index returned on Esc (default last button),
---   shadow   = false to suppress the drop shadow,
---   redraw   = function() called to repaint under the box afterwards,
---   closeIf  = function() polled each time the box wakes; true closes it
---              and the dialog returns nil (answered elsewhere),
--- }
--- Use this for ANY interruptive prompt — install confirmations, results,
--- "are you sure" — not only dangerous ones. For a quiet, non-intrusive
--- prompt that stays on the status row instead, use M.promptInput.
-- Block until the operator either cancels or types `word` exactly and
-- chooses Confirm. Returns true only for the latter.
--
--! Same frame, same title tab, same shadow, same button styling as every
--! other dialog -- it calls drawDialog like dialogLoop does, and adds
--! nothing to the visual grammar. The only difference is what it takes
--! to answer yes.
--!
--! WHY THIS EXISTS RATHER THAN A y/N BOX. Typing a word is what defeats
--! muscle memory, and the operations using it (flashing an EEPROM,
--! forcing a non-BIOS image onto one) fail by leaving a machine that no
--! longer boots. Safe-choice-first helps a reflex press; it does nothing
--! for a confident wrong press, and these are the cases where the
--! operator being confident is the problem.
--!
--! No first-letter hotkeys here, unlike dialogLoop: every printable key
--! belongs to the text field, or the word could never be typed.
function M.confirmTyped(S, message, word, opts)
  opts = opts or {}
  if nobodyThere(S) then return false end
  local style  = opts.style or opts.severity or "danger"
  local title  = opts.title or STYLE_TITLE[style] or "Confirm"
  local labels = { opts.no or "Cancel", opts.yes or "Confirm" }
  local body   = M.wrapText(opts.message or message or "",
                            math.max(16, (S.W or 50) - 8))
  local buf, focus = "", 1
  local maxLen = math.max(#word + 8, 16)

  -- See the note on framedDraw: repaint when the box CHANGES (the typed
  -- text or the focused button), not on every signal that wakes the loop.
  local function render()
    --! Constant line COUNT in every state. Adding or removing a line as
    --! the text matched would resize the box mid-typing, and a dialog
    --! that jumps under the cursor is how a misclick happens.
    local lines = {}
    for _, l in ipairs(body) do lines[#lines + 1] = l end
    lines[#lines + 1] = ""
    lines[#lines + 1] = 'Type  ' .. word .. '  to confirm:'
    lines[#lines + 1] = "  " .. buf .. "_"
    --! Name the button as it is labelled. `flash` calls it "Flash", and a
    --! hint saying "choose Confirm" pointed at a button that was not on
    --! the screen. (test_dialog_confirm.lua)
    lines[#lines + 1] = (buf == word) and ("  the word matches - choose " .. labels[2])
                                       or ("  (" .. labels[2] .. " stays inert until it matches)")
    return framedDraw(S, style, title, lines, labels, focus, opts.shadow)
  end

  local rects = render()
  while true do
    local lastFocus, lastBuf = focus, buf
    local matched = (buf == word)
    local sig, _, b, c = pullSignal()

    if sig == "key_down" then
      if isQuit(b, c) then                           -- the quit key
        if opts.redraw then opts.redraw() end
        return false
      elseif c == 28 then                            -- Enter
        if focus == 1 then
          if opts.redraw then opts.redraw() end
          return false
        elseif matched then
          if opts.redraw then opts.redraw() end
          return true
        end
        -- Focused on Confirm without the word: do nothing. Not an error
        -- state, just not an answer yet.
      elseif c == 203 then focus = (focus > 1) and (focus - 1) or #labels
      elseif c == 205 or c == 15 then
        focus = (focus < #labels) and (focus + 1) or 1
      elseif c == 14 then                            -- Backspace
        if #buf > 0 then buf = buf:sub(1, -2) end
      elseif b and b >= 32 and b < 127 and #buf < maxLen then
        buf = buf .. string.char(b)
      end

    elseif sig == "touch" and type(b) == "number" and type(c) == "number" then
      for i, rt in ipairs(rects) do
        if c == rt.y and b >= rt.x1 and b <= rt.x2 then
          if i == 1 then
            if opts.redraw then opts.redraw() end
            return false
          elseif matched then
            if opts.redraw then opts.redraw() end
            return true
          else
            --! A click on an inert Confirm moves focus there rather than
            --! doing nothing at all, so the button is visibly the thing
            --! waiting on them.
            focus = 2
          end
        end
      end

    elseif sig == "clipboard" and type(b) == "string" then
      buf = (buf .. b:gsub("\n", "")):sub(1, maxLen)
    end
    if focus ~= lastFocus or buf ~= lastBuf then rects = render() end
  end
end

-- Render "3 of 7" plus a bar, as two extra body lines. ASCII only: the
-- Release minifier and the 4-bit GPUs both cope badly with box-drawing
-- characters mid-string, and this has to survive both.
--
--! Exists because a run of yes/no questions with no visible end is the
--! thing operators start clicking through. Telling them there are three
--! left costs two lines and buys an answer they actually meant.
function M.progressLines(index, total, width)
  if type(index) ~= "number" or type(total) ~= "number" or total < 1 then
    return {}
  end
  width = math.max(10, math.min(width or 30, 40))
  --! Counts the question you are ON, not the ones behind you. Measuring
  --! answered-so-far was defensible and read as broken: the last prompt
  --! sat at 3-of-4 filled and the bar never completed, no matter what
  --! you installed. "4 of 4" with a bar that is not full invites the
  --! reasonable conclusion that something is stuck.
  --!
  --! So the first prompt shows one step of progress rather than an empty
  --! trough, and the last one is full while it is still on screen -- the
  --! run finishes visibly, before the box goes away.
  local seen = math.max(0, math.min(index, total))
  local filled = math.floor((seen / total) * width + 0.5)
  return {
    "",
    string.format("%d of %d   [%s%s]", index, total,
      string.rep("#", filled), string.rep("-", width - filled)),
  }
end

function M.dialog(S, opts)
  opts = opts or {}
  local style  = opts.style or opts.severity or "general"
  local title  = opts.title or STYLE_TITLE[style] or "Message"
  local labels = opts.buttons or { "OK" }
  local lines  = M.wrapText(opts.message or opts.body or "", math.max(16, (S.W or 50) - 8))
  --! Appended to the body rather than drawn separately, so it lands
  --! inside the same frame with no change to drawDialog.
  if opts.progress then
    for _, l in ipairs(M.progressLines(opts.progress.index, opts.progress.total,
                                       (S.W or 50) - 16)) do
      lines[#lines + 1] = l
    end
  end
  local focus  = opts.default or 1
  local escIdx = opts.escIndex or #labels
  if nobodyThere(S) then return escIdx end
  local pick = dialogLoop(S, style, title, lines, labels, focus, escIdx, opts.shadow,
    opts.closeIf)
  --! `redraw == false` means "another box follows immediately -- leave
  --! the screen alone". Repainting the whole shell between questions is
  --! what made a sequence flicker: box, full redraw, box again, one row
  --! lower or in a different place. Only the LAST one in a run repaints.
  if opts.redraw and opts.redraw ~= false then opts.redraw() end
  return pick
end

-- Convenience: a one-button acknowledgement box. Returns true once
-- dismissed. Defaults to the "info" style (override with opts.style or
-- opts.severity). opts: { title, style/severity, ok=label, shadow, redraw }.
function M.alert(S, message, opts)
  opts = opts or {}
  M.dialog(S, {
    style   = opts.style or opts.severity or "info",
    title   = opts.title,
    message = opts.message or message,
    buttons = { opts.ok or "OK" },
    default = 1, escIndex = 1,
    shadow  = opts.shadow, redraw = opts.redraw,
  })
  return true
end

-- Convenience: a yes/no box. Returns true for yes, false for no/cancel
-- (Esc and the No button both mean false). Defaults to the "danger" style
-- and focuses the safe (No) choice. opts: { title, style/severity,
-- yes=label, no=label, default="yes"|"no", shadow, redraw }.
--
--! NO COMES FIRST. Keyboard focus already started on the safe choice, but
--! the button ORDER was { Yes, No } -- so the leftmost button, the one a
--! click-through or a stray mouse press lands on, was the destructive
--! one. Someone dismissing a dialog without reading it should get the
--! outcome that changes nothing.
--!
--! The return value is unchanged (true means yes), so callers did not
--! need touching -- which is also the trap: the index-to-meaning mapping
--! flipped inside here and nowhere else. test_dialog_confirm.lua pins
--! both the order and the mapping.
function M.confirm(S, message, opts)
  opts = opts or {}
  local pick = M.dialog(S, {
    style    = opts.style or opts.severity or "danger",
    title    = opts.title,
    message  = opts.message or message,
    buttons  = { opts.no or "No", opts.yes or "Yes" },
    default  = (opts.default == "yes") and 2 or 1,
    escIndex = 1,
    progress = opts.progress,
    shadow   = opts.shadow, redraw = opts.redraw,
  })
  return pick == 2
end

--- May the panels be left? Asks first when an editor tab holds work, or a
--- program is still open: it ends too, and only it knows what it had not saved.
--! F4 and ^Q asked before closing such a tab, and Reboot, Shut down, Log out
--! and CLI Mode closed every tab and did not. CLI Mode and `cli` do not even
--! sound like leaving: `tui` came back to a shell without the tab.
--! (test_leaving_unsaved.lua)
function M.mayLeave(S)
  local names, progs = {}, {}
  for _, t in ipairs(S.tabs or {}) do
    if t.type == "edit" and t.modified then names[#names + 1] = tostring(t.label or "new file") end
    if t.type == "program" and t.pid then progs[#progs + 1] = tostring(t.prog or t.label) end
  end
  if not (names[1] or progs[1]) then return true end
  local text = ""
  if names[1] then text = "Not saved: " .. table.concat(names, ", ") .. "\n" end
  if progs[1] then text = text .. "Still open: " .. table.concat(progs, ", ") .. "\n" end
  return M.confirm(S, text .. (progs[1] and "Leaving closes " .. (progs[2] and "them" or "it")
      .. ". What is not saved is lost." or "Leaving now loses what you changed."),
    { title = names[1] and "Unsaved changes" or "Still open", yes = "Leave", no = "Stay" })
end

-- Returns what to look for; backing out leaves the term as it was, and true.
function M.promptSearch(S, currentTerm)
  local D, T, W, H = S.D, S.T, S.W, S.H
  local buf = currentTerm or ""
  while true do
    D.fill(1, H, W, 1, " ", T.fg, T.bg)
    local shown = M.scrollTail(buf, W - 7)   -- "Find: " + cursor
    D.set(1, H, tc.slice("Find: " .. shown .. "_", 1, W), T.title, T.bg)
    local sig, _, ch2, co2 = pullSignal()
    if sig == "key_down" then
      if co2 == 28 then return #buf > 0 and buf or nil
      elseif isQuit(ch2, co2) then return currentTerm, true
      elseif co2 == 14 then buf = buf:sub(1, tc.prevCol(buf, #buf + 1) - 1)
      elseif tc.typed(ch2) then buf = buf .. tc.typed(ch2)
      end
    end
  end
end

return M
