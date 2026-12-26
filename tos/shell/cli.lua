-- SPDX-License-Identifier: GPL-3.0-or-later
-- Copyright (C) 2026 Discover! Interactive
-- ╔══════════════════════════════════════════════════════════════╗
-- ║  TOS CLI — the command-line shell                            ║
-- ║                                                              ║
-- ║  AS CAPABLE AS THE TUI, JUST LAZIER. It dispatches through   ║
-- ║  the SAME registry the panels shell uses                     ║
-- ║  (shell/panels/commands.lua) rather than reimplementing the  ║
-- ║  verbs, which is the whole point of this file existing.      ║
-- ║                                                              ║
-- ║  WHAT WAS HERE BEFORE, and why it had to go: shell/init.lua  ║
-- ║  carried its own hand-rolled command table — a second        ║
-- ║  implementation of ls, cat, pkg, useradd and eighty more.    ║
-- ║  Measured on 2026-08-11 it had 85 commands against the TUI's ║
-- ║  124, so 45 things you could do in the TUI simply did not    ║
-- ║  exist at the prompt. That gap was not the disease. The      ║
-- ║  disease was that closing it meant hand-writing 45 more      ║
-- ║  commands, whereupon the two copies would start drifting     ║
-- ║  again from the next commit onward.                          ║
-- ║                                                              ║
-- ║  THE LAZINESS IS NOT A CONSOLATION PRIZE. commands.lua       ║
-- ║  loads its category files (core / admin / extras) on first   ║
-- ║  touch, so a session that only types `ls` and `cat` never    ║
-- ║  parses admin.lua or extras.lua. The CLI is what a low-RAM   ║
-- ║  box falls back to and what `ui=cli` boots into; paying for  ║
-- ║  the whole registry up front is exactly what it must not do. ║
-- ║                                                              ║
-- ║  WHAT THE CLI IS NOT: the emergency terminal. That lives in  ║
-- ║  kernel/init.lua, has seven commands and no dependencies at  ║
-- ║  all, and runs when THIS could not. Three layers, and each   ║
-- ║  one is the fallback for the one above:                      ║
-- ║      panels TUI  →  this  →  emergency terminal              ║
-- ║  So this file may depend on the command registry, and the    ║
-- ║  emergency terminal may depend on nothing.                   ║
-- ╚══════════════════════════════════════════════════════════════╝

local computer = require("computer")

local M = {}

-- ============================================================
-- Shell state
-- ============================================================
-- The registry's command bodies read a shell state `S`. Most of what
-- they touch is plain data (cwd, who, tier, F, T) and applies equally
-- to a CLI; the rest is TUI geometry, which is given sane values rather
-- than left nil so a command that computes a column width does not
-- divide by nothing.

-- Layout constants. The CLI is a scrolling teletype, not a panel layout,
-- but registry commands occasionally read these to size their output. Point
-- them all at the last row so anything that "draws" to a chrome row lands
-- somewhere harmless.
local function layout(S, w, h)
  S.W, S.H = w, h
  S.MENU_ROW, S.RAIL_ROW, S.LIST_TOP = 1, 2, 3
  S.SUM_ROW, S.OUT_ROW, S.CMD_ROW, S.STAT_ROW = h, h, h, h
  S.LIST_H = math.max(1, h - 4)
end

local function newState(ctx)
  local S = {}
  S.K, S.E, S.P, S.F = ctx.K, ctx.E, ctx.P, ctx.F
  S.D, S.U, S.SC, S.NM = ctx.D, ctx.U, ctx.SC, ctx.NM
  S.st = ctx.st
  S.displayIdx = ctx.displayIdx
    or (ctx.K and ctx.K.getDisplayIdx and ctx.K.getDisplayIdx()) or nil
  layout(S, ctx.W, ctx.H)
  S.T = S.D.getTheme()
  S.tier = S.D.getGpuTier()
  S.cwd = ctx.cwd or "/"
  S.who = ctx.who or "root"
  S.prompt = ctx.login and ctx.login.prompt    -- `profile set prompt`

  -- #SEC — default to GUEST and promote only from a confirmed session,
  -- carried over verbatim from the old cliLoop. A missing or invalid
  -- session must fail CLOSED; the panels state defaults to ROOT because
  -- it is only ever built after a login succeeded, and that assumption
  -- does not hold here (the CLI is also the TUI-failed fallback).
  S.userTier = 0
  if S.U and S.st then
    local sess = S.U.getSession(S.st)
    if sess then S.userTier = sess.tier or 0; S.who = sess.user or S.who end
  end

  S.padW = string.rep(" ", S.W)

  S.cmdline, S.cmdCursor = "", 1
  S.cmdHistory, S.cmdHistIdx = {}, 0
  S.lastOut = nil
  -- The FILE clipboard only. Text lives on kernel.clipboard, which is
  -- per-seat and deliberately SURVIVES a panels->CLI handoff: it is the
  -- same operator in the same session, and losing what they just copied
  -- because they typed `cli` would be a bug, not hygiene. The kernel clears
  -- it when the seat's login screen comes up.
  S.clipboard = nil
  S.browser = { path = S.cwd, sel = 1, scroll = 0, files = {} }
  -- A single pseudo-tab. Some admin commands read S.tabs to report what
  -- is open; an empty list reads as "no shell", which is wrong.
  S.tabs = { { type = "shell", label = "CLI" } }
  S.activeTab = 1
  S.KEYS = require("shell.panels.keymap")
  S.isCLI = true          -- commands may degrade politely; see `edit`
  return S
end

-- ============================================================
-- The shell
-- ============================================================
function M.run(ctx)
  local S = newState(ctx)
  local D, F, K = S.D, S.F, S.K
  local W, H = S.W, S.H

  local helpers = require("shell.panels.helpers")

  -- ── Screen ─────────────────────────────────────────────────────
  local cy = 3

  local function scroll()
    if cy <= H - 2 then return end
    -- Hardware scroll where the GPU offers it; a full repaint is the
    -- fallback and looks the same, just slower.
    local g = D.getGpu and D.getGpu()
    if g then
      local ok = pcall(g.copy, 1, 4, W, H - 5, 0, -1)
      if ok then
        pcall(g.fill, 1, H - 2, W, 1, " ")
        cy = H - 2
        return
      end
    end
    D.fill(1, 3, W, H - 4, " ", D.c("fg"), D.c("bg"))
    cy = 3
  end

  -- What the running command has printed live, for drawAll to put back
  -- after a mid-command repaint. A screenful at most: the rest has
  -- scrolled away anyway. nil between commands.
  local cmdLines = nil
  local function keepForReplay(text, color)
    if not cmdLines then return end
    cmdLines[#cmdLines + 1] = { text, color }
    if #cmdLines > H then table.remove(cmdLines, 1) end
  end
  local replayCommand

  local function o(text, color)
    -- Wrap rather than truncate. The old CLI cut at the screen edge with
    -- `:sub(1, W)`, which silently ate the end of any long line — and
    -- the registry's commands were written for a shell that wraps.
    local s = (text == nil) and "" or tostring(text)
    --! A newline is a line break. wrapLine knows only widths, so a message of
    --! several lines -- every `alert` and `confirmTyped` at the CLI -- was
    --! wrapped as one string and painted with its newlines inside a row:
    --! "...machine.\n\nThis is destructive. It..." came out cut in the wrong
    --! places, a full stop gone (headless runner, `strip`, 2026-11-07).
    --! Each line is wrapped on its own now. (test_cli_prompt_lines.lua)
    local lines = {}
    local n = 0
    for part in helpers.linesOf(s) do
      -- "\r\n" ends a line as "\n" does; the last part has no end to lose.
      n = n + #part + 1
      if n <= #s and part:byte(-1) == 13 then part = part:sub(1, -2) end
      for _, l in ipairs(helpers.wrapLine(part, W)) do lines[#lines + 1] = l end
    end
    for _, line in ipairs(lines) do
      scroll()
      D.fill(1, cy, W, 1, " ", D.c("fg"), D.c("bg"))
      if line ~= "" then D.set(1, cy, line, color or D.c("fg"), D.c("bg")) end
      cy = cy + 1
    end
  end

  replayCommand = function()
    if not cmdLines then return end
    for _, l in ipairs(cmdLines) do o(l[1], l[2]) end
  end

  local function chrome()
    D.fill(1, 1, W, 1, " ", D.c("bar_fg"), D.c("bar_bg"))
    D.set(2, 1, (" TOS CLI  ·  " .. S.who .. "  ·  type 'tui' for the full interface")
      :sub(1, W - 2), D.c("bar_fg"), D.c("bar_bg"))
    D.fill(1, H, W, 1, " ", D.c("bar_fg"), D.c("bar_bg"))
    D.set(2, H, (" [tui] TUI   [help] Commands   [exit] Log out"):sub(1, W - 2),
      D.c("bar_fg"), D.c("bar_bg"))
  end

  --! The size is asked for on every repaint. It was kept from login, so after
  --! `screen res 50x16`, or a broken screen block, the prompt and everything
  --! printed went to rows below the glass: a screen that looked frozen, until
  --! a blind `logout`. (test_live_resize.lua)
  local function sizeNow()
    local g = D.getGpu and D.getGpu()
    if g and g.getResolution then
      local ok, w, h = pcall(g.getResolution)
      if ok and tonumber(w) and tonumber(h) and w > 0 and h > 0 then return w, h end
    end
    return W, H
  end

  local function redraw()
    W, H = sizeNow()
    layout(S, W, H)
    D.clear(D.c("bg"))
    chrome()
    cy = 3
  end

  -- What to put back when the seat returns from a full-screen program:
  -- whatever it printed. Assigned below, once viewBuffer exists.
  local refocused, listed

  -- ── Input ──────────────────────────────────────────────────────
  local function pullSignal()
    if coroutine.isyieldable and coroutine.isyieldable() then
      local P = package.loaded["kernel.process"]
      if P and P.promptWait then return P.promptWait() end
      return coroutine.yield()
    end
    return computer.pullSignal(0.25)
  end

  --- A prompt's lines: every line but the last, and the last one.
  -- "a\nb\nAsk? " -> { "a", "b" }, "Ask? ". No newline: {}, prompt.
  local function splitPrompt(prompt)
    prompt = tostring(prompt or "")
    local lead = {}
    local last = prompt:match("\n([^\n]*)$")
    if not last then return lead, prompt end
    for l in prompt:sub(1, #prompt - #last):gmatch("([^\n]*)\n") do lead[#lead + 1] = l end
    return lead, last
  end

  -- Letters longer than a byte (panels/textcol.lua), read when a line has one:
  -- a machine without them holds nothing for it, and Safe Mode has no such file.
  local BYTES = { cells = string.len, slice = string.sub, cellOf = function(_, c) return c end,
    prevCol = function(_, c) return math.max(1, c - 1) end, nextCol = function(s, c) return math.min(#s + 1, c + 1) end }
  local function units(s)
    if not s:find("[\128-\255]") then return BYTES end
    local ok, tc = pcall(require, "shell.panels.textcol")
    return ok and tc or BYTES
  end

  --- Read one line, with history, cursor movement and tab completion.
  -- @param prompt  string
  -- @param mask    true to echo asterisks (passwords)
  -- @param idle    called while nothing is typed; true means it printed
  -- @param endIf   the question is off once this says true
  local function readLine(prompt, mask, maxLen, idle, endIf)
    --! ONE ROW IS ALL A PROMPT GETS, so a prompt with newlines in it is
    --! printed above the input line and only its last line is kept as the
    --! prompt. `confirm` and `promptInput` hand their whole message here,
    --! and a message of several lines (pkg's "Which copy?", the media
    --! scan's "Install X?\n\nFrom: ...") was painted as one row: sliced to
    --! its last 80 characters, newlines and all, so the question was cut at
    --! "[y/" on the headless runner and the operator could not see what was
    --! being asked. (test_cli_prompt_lines.lua)
    local lead
    lead, prompt = splitPrompt(prompt)
    for _, l in ipairs(lead) do o(l) end
    -- Only a question that asked for a limit has one: the command line's own
    -- 256 dropped the rest of a longer line without a word.
    maxLen = maxLen or math.huge
    local buf, cur = "", 1
    local histIdx = #S.cmdHistory + 1
    local row = math.min(cy, H - 1)

    local function paint()
      scroll()
      row = math.min(cy, H - 1)
      local shown = mask and string.rep("*", #buf) or buf
      local line = prompt .. shown
      -- Scrolled so that the cursor is on screen, wherever it is in the line.
      local u = units(line)
      local at = u.cellOf(line, #prompt + cur)
      local off = helpers.cmdScroll(u.cells(line), at, W)
      D.fill(1, row, W, 1, " ", D.c("fg"), D.c("bg"))
      D.set(1, row, u.slice(line, off + 1, off + W), D.c("fg"), D.c("bg"))
      -- Cursor as an inverted cell: OC has no hardware caret.
      local cx = at - off
      if cx >= 1 and cx <= W then
        local ch = u.slice(line, at, at)
        if ch == "" then ch = " " end
        D.set(cx, row, ch, D.c("bg"), D.c("highlight"))
      end
    end

    --- Leave the line as it stands in the scrollback, whole.
    local function leave()
      cy = row
      o(prompt .. (mask and string.rep("*", #buf) or buf), D.c("dim"))
    end

    local function insert(text)
      if #buf + #text > maxLen then text = text:sub(1, math.max(0, maxLen - #buf)) end
      buf = buf:sub(1, cur - 1) .. text .. buf:sub(cur)
      cur = cur + #text
    end

    paint()
    while true do
      local sig, _, ch, code = pullSignal()
      if endIf and endIf() then leave(); return nil end
      if not sig and idle then
        cy = row                       -- what it prints goes over the line,
        if idle() then paint() end     -- and the line is painted again below
      elseif sig == "key_down" then
        if code == 28 then                              -- Enter
          leave()
          return buf
        elseif code == 1 or require("shell.quitkey").is(ch, code, true) then  -- ^Q / Esc
          -- #FIX (real Minecraft, 2026-08-11) — ^Q, because Esc closes
          -- the screen GUI and never reaches the computer. On a masked
          -- read (a passphrase) this is the only way to back out, so
          -- offering just Esc meant the prompt could not be cancelled.
          if mask then return nil end
          buf, cur = "", 1
        elseif code == 14 then                          -- Backspace
          local p = units(buf).prevCol(buf, cur)
          buf, cur = buf:sub(1, p - 1) .. buf:sub(cur), p
        elseif code == 211 then                         -- Delete
          buf = buf:sub(1, cur - 1) .. buf:sub(units(buf).nextCol(buf, cur))
        elseif code == 203 then cur = units(buf).prevCol(buf, cur)
        elseif code == 205 then cur = units(buf).nextCol(buf, cur)
        elseif code == 199 then cur = 1
        elseif code == 207 then cur = #buf + 1
        elseif code == 200 and not mask then            -- Up: history
          if histIdx > 1 then
            histIdx = histIdx - 1
            buf = S.cmdHistory[histIdx] or ""
            cur = #buf + 1
          end
        elseif code == 208 and not mask then            -- Down
          if histIdx <= #S.cmdHistory then
            histIdx = histIdx + 1
            buf = S.cmdHistory[histIdx] or ""
            cur = #buf + 1
          end
        elseif code == 15 and not mask then             -- Tab: completion
          -- The same completer the TUI prompt uses, over the same command
          -- name list — so completion knows about every command the CLI
          -- can now actually run, including the ones in categories that
          -- have not been loaded yet (commandNames() is static).
          local completed, matches = helpers.completeCmdlineIn(S, buf)
          if #matches > 1 then
            leave()
            o(#matches .. " matches: " .. table.concat(matches, "  "), D.c("dim"))
          end
          if completed ~= buf then buf = completed; cur = #buf + 1 end
        elseif ch and ch >= 32 and ch < 127 then
          insert(string.char(ch))
        elseif ch and ch > 159 and not mask then
          local typed = units("\255").typed
          insert(typed and typed(ch) or "")
        end
        paint()
      elseif sig == "clipboard" and type(ch) == "string" then
        -- The player's paste, on one line as the full interface puts it. A
        -- line copied whole brings its line break along: a space there is
        -- one more character of a password, and nobody can see it.
        local text = ch:gsub("[\r\n]+$", "")
        text = mask and text:gsub("[^\32-\126]", "") or text:gsub("[\r\n]+", " ")
        insert(text)
        paint()
      elseif sig == "tos_focus" then
        -- The seat is ours again: a full-screen program (calc, tetris,
        -- stock...) ended or was put in the background. It ran in its own
        -- process and drew over everything, and its process sends this
        -- when it hands the seat back, so this is where the CLI repaints.
        -- Seen on the headless machine: quitting calc from the CLI left a
        -- blank screen -- no prompt, no header -- until the operator
        -- typed blind. (test_cli_refocus.lua)
        if D.invalidate then D.invalidate() end
        redraw()
        if refocused then refocused() end
        paint()
      elseif sig == "tos_monitor" and idle and listed then
        -- Ctrl+T with no Monitor on the disk, or no memory for it: the list,
        -- and the line again below it (kernel/init.lua). (test_cli_refocus.lua)
        cy = row
        listed()
        paint()
      elseif sig == "screen_resized" then
        --! Not under a program: this prompt came up over it, and the program
        --! was still there. tos_focus has the new size once the seat is back.
        --! (test_cli_refocus.lua)
        local k = _G._TOS and _G._TOS.kernel
        local w, h = sizeNow()
        if (w ~= W or h ~= H) and not (k and k.isForeground and not k.isForeground()) then
          redraw(); paint()
        end
      elseif sig == "tos_interrupt" then
        -- ^C, by the kernel's name for it. The prompt waited for OpenOS's,
        -- "interrupted", which never comes.
        leave()
        return nil
      end
    end
  end

  -- ── Command table + executor ───────────────────────────────────
  -- This is the parity fix in four lines: the CLI builds the SAME
  -- command table and the SAME executor the panels shell does. Pipes,
  -- redirects, quoting, tier gates, package-provided commands and the
  -- sudo path all come along, because they were never CLI features to
  -- reimplement — they were executor features the CLI could not reach.
  local commandsMod = require("shell.panels.commands")
  local executorMod = require("shell.panels.executor")

  local makeProgramEnv = require("shell.progenv").builder(S)

  --- Deps that are TUI-shaped get CLI answers. Everything a command
  --- might do to "open a tab" or "raise a dialog" resolves to printing
  --- or to an inline prompt — which is what those things MEAN in a
  --- teletype, not a degradation.
  local function viewBuffer(buf, label)
    if label and label ~= "output" then o("── " .. tostring(label) .. " ──", D.c("dim")) end
    for _, entry in ipairs(buf or {}) do
      if type(entry) == "table" then o(entry[1], entry[2]) else o(tostring(entry)) end
    end
  end

  local deps
  deps = {
    rp             = function(p) return helpers.resolvePath(S, p) end,
    canRead        = function(path, out) return helpers.canRead(S, path, out) end,
    canWrite       = function(path, out) return helpers.canWrite(S, path, out) end,
    canAccess      = function(path, mode, out) return helpers.canAccess(S, path, mode, out) end,
    rootOnly       = function(out) return helpers.rootOnly(S, out) end,
    adminOnly      = function(out) return helpers.adminOnly(S, out) end,
    makeProgramEnv = makeProgramEnv,
    refreshBrowser = function() return helpers.refreshBrowser(S) end,
    loadFiles      = function(b) return helpers.loadFiles(S, b) end,
    tabs           = S.tabs,
    pullSignal     = pullSignal,

    -- A "view tab" is a scrollback of lines. Printing them IS the CLI's
    -- scrollback.
    openViewTab    = function(buf, label) viewBuffer(buf, label) end,

    -- A "live tab" re-runs a producer on a timer. There is no timer here,
    -- so it runs ONCE and says so — a one-shot is the honest answer, and
    -- `watch` remains the way to ask for repetition.
    openLiveTab    = function(label, fn, _interval)
      local okL, buf = pcall(fn)
      if okL and type(buf) == "table" then viewBuffer(buf, label) end
      -- It said "'watch " .. label .. "' repeats it here", and watch's label
      -- is "watch: ps": `watch ps` ended "'watch watch: ps' repeats it
      -- here", a command that is not one. (test_cli_prompt_lines.lua)
      o("(Once: a live view needs the full interface, 'tui'. Run it again to"
        .. " refresh.)", D.c("dim"))
    end,

    -- The editor is genuinely a full-screen, tab-hosted program. Rather
    -- than pretending, say what to type instead. This is the one place
    -- the CLI is honestly less capable, and it is a UI fact rather than
    -- a missing command.
    openEditTab    = function(path)
      if helpers.noPanels(o, "The editor", D.c("warning")) then return end
      --! In quotes when it needs them: a&&mkdir x.txt, typed as advised, ran
      --! the mkdir. (test_name_on_a_line.lua)
      o("The editor needs the full interface. Type 'tui', then:  edit "
        .. helpers.quoteWord(path), D.c("warning"))
    end,
    createTab      = function()
      o("Tabs need the full interface — type 'tui'.", D.c("warning"))
      return nil
    end,

    promptInput    = function(msg, maxLen, isPw)
      return readLine(tostring(msg or "> "), isPw and true or false, maxLen)
    end,
    -- Dialogs become questions at the prompt. `confirm` defaults to NO on
    -- an interrupted read, matching the framed dialog's Esc behaviour.
    alert          = function(msg) o(tostring(msg), D.c("warning")); return true end,
    confirm        = function(msg)
      local a = readLine(tostring(msg) .. " [y/N]: ", false, 4)
      return a ~= nil and a:lower():sub(1, 1) == "y"
    end,
    -- Text mode has no frame to draw, but the GATE is the same: the
    -- exact word or nothing. Never weaken this to y/N just because the
    -- box is missing -- the box was never what made it safe.
    confirmTyped   = function(msg, word)
      if msg then o(tostring(msg), D.c("warning")) end
      local a = readLine('Type "' .. tostring(word) .. '" to confirm: ', false, 32)
      return a == word
    end,
    dialog         = function(opts)
      opts = opts or {}
      if opts.title then o(tostring(opts.title), D.c("title")) end
      for _, line in ipairs(opts.lines or {}) do o(tostring(line)) end
      if opts.text then o(tostring(opts.text)) end
      if opts.message then
        for line in (tostring(opts.message) .. "\n"):gmatch("(.-)\n") do o(line) end
      end
      -- A choice stays a choice. A y/N here hid the buttons, so cluster-setup
      -- asked "What is this machine?" and offered only OK. Anything but a
      -- listed number takes the last button (or escIndex), as Esc does on the
      -- framed one, and Enter the one that has the focus there, when the
      -- caller names it.
      local buttons = opts.buttons
      if type(buttons) == "table" and #buttons > 0 then
        for i, label in ipairs(buttons) do o("  " .. i .. ". " .. tostring(label)) end
        local answer = readLine("Choice" .. (opts.default and " [" .. opts.default .. "]" or "") .. ": ",
          false, 4, nil, opts.closeIf)
        if answer == "" and opts.default then return opts.default end
        local pick = tonumber(answer or "")
        return (pick and buttons[pick]) and pick or opts.escIndex or #buttons
      end
      local a = readLine((opts.prompt or "OK?") .. " [y/N]: ", false, 4)
      return (a ~= nil and a:lower():sub(1, 1) == "y") and 1 or 2
    end,

    -- A built-in that takes the whole screen -- the package picker, the
    -- tutorial, the tape toolbox -- draws straight to the GPU and calls
    -- this when it hands back. The CLI keeps no copy of what it printed,
    -- so it cannot put that back; it does what it does when a full-screen
    -- program ends (tos_focus): a clean screen, the header and key bar,
    -- and the prompt on row 3. This was a no-op, and on the headless
    -- machine quitting the picker left a blank screen and a bare prompt,
    -- with no header or key bar for the rest of the session. What a
    -- built-in prints reaches the screen as it happens now (the executor's
    -- live route), so a command that prints and then repaints (`theme
    -- set`) would wipe its own message: the lines this command printed are
    -- put back after the repaint. (test_cli_takeover.lua)
    drawAll        = function() redraw(); replayCommand() end,
    drawOutRow     = function(text, color) if text then o(text, color) end end,
  }

  --! Notices (kernel.notify) are questions here, as the dialogs are, and the
  --! same rules hold as in the full interface's idle loop (events.lua): one
  --! at a time, a quiet gap after each, never over a program that has the
  --! screen. Only the command prompt asks, so never inside another question.
  --! Nothing is loaded for it: nobody has posted while the module is not in
  --! memory. `notify` said "Raised on every seat" and this seat showed
  --! nothing. (test_cli_notices.lua)
  local function noticeMod() return package.loaded["kernel.notify"] end
  S._noticeSeen = noticeMod() and noticeMod().highWater() or 0
  local function showNotice()
    local now = computer.uptime()
    if now - (S._lastNotice or 0) < 1 then return false end
    S._lastNotice = now
    local nf, k = noticeMod(), _G._TOS and _G._TOS.kernel
    if not nf or (k and k.isForeground and not k.isForeground()) then return false end
    nf.sweep()
    local n = nf.nextToShow(nf.pending(S._noticeSeen), S._noticeShownAt)
    if not n then return false end
    S._noticeSeen = n.seq
    local function settled() return nf.result(n.id) ~= nil end
    local pick = deps.dialog({ title = "*** " .. n.title .. " ***", buttons = n.buttons,
      message = n.message .. "\nFrom: " .. n.from, closeIf = settled })
    if settled() then o("(Answered at another seat.)", D.c("dim"))
    else nf.settle(n.id, pick) end
    S._noticeShownAt = computer.uptime()
    return true
  end

  local C = commandsMod.build(S, deps)
  deps.C = C

  local exec = executorMod.build(S, {
    rp             = deps.rp,
    makeProgramEnv = makeProgramEnv,
    C              = C,
    -- The one executor behaviour the CLI overrides: output routing.
    -- The TUI picks between the status row, an inline region and a view
    -- tab; a teletype has one surface and everything goes to it.
    showOutput     = function(wrapped, _label) viewBuffer(wrapped, nil) end,
    -- A running program's lines go straight to the teletype, and its typing
    -- gets the next row.
    liveLine       = function(text, color) o(text, color); keepForReplay(text, color) end,
    repaint        = function() redraw() end,
    inputRow       = function()
      scroll()
      local row = cy
      cy = cy + 1
      return row
    end,
  })

  -- ── CLI-local verbs ────────────────────────────────────────────
  -- ONLY the things that are properties of THIS SHELL rather than
  -- commands: clearing its screen, and the ways out of it.
  -- Everything else must come from the registry, or the drift starts
  -- over. They are intercepted before dispatch rather than written into
  -- the command table, because the table is metatable-backed: a name it
  -- knows would be overwritten by its own category on first load, and a
  -- name it does not know is never read at all.
  local leaving = nil
  local LOCAL_VERBS = {
    tui   = function() leaving = "tui" end,
    exit  = function() leaving = "logout" end,
    --! The registry has a `logout`, in the biggest command file there is: on
    --! a 1 MB machine out of memory it "could not be loaded", and nobody could
    --! leave the seat to somebody else. (test_no_shell_parts_as_programs.lua)
    logout = function() leaving = "logout" end,
    cls   = function() redraw() end,
    clear = function() redraw() end,
  }

  -- ── Greeting ───────────────────────────────────────────────────
  redraw()
  o("TOS CLI", D.c("title"))
  o("Every command the full interface has, loaded as you use them.", D.c("dim"))
  o("'help' lists them · 'tui' returns to the full interface · 'exit' logs out", D.c("dim"))
  -- Started here FOR the operator (bootcfg.ui's auto): the full interface
  -- would load and then crash the machine on its first command.
  local auto = ctx.autoCLI
  if auto and auto.haveKB and auto.needKB then
    o(string.format("Started at the command line: this machine has %d KB of memory "
      .. "and the full interface needs %d KB.", auto.haveKB, auto.needKB), D.c("warning"))
    o("'tui' opens it anyway · 'bootsettings ui panels' makes it the default", D.c("dim"))
  end
  -- Below TOS's own floor the commands will not load either: say so first,
  -- rather than let each one fail with advice that cannot help.
  do
    local okB, bcfg = pcall(require, "kernel.bootcfg")
    local have = okB and type(bcfg) == "table" and bcfg.belowFloor and bcfg.belowFloor()
    if have then
      o(string.format("This machine has %d KB of memory and TOS needs at least %d KB "
        .. "(one Tier 3.5 stick), so most commands will not load. Add memory.",
        have, bcfg.FLOOR_KB), D.c("error"))
    end
  end
  -- The full interface was asked for and would not load. Its own
  -- warning is gone in two seconds; this one stays in the scrollback.
  if ctx.tuiFailed then
    -- A minimal install has no panels on purpose. That is not a failure, and
    -- the module search path says nothing to someone who chose it.
    local F = ctx.F
    if F and F.exists and not F.exists("/tos/shell/panels.lua") then
      o("This is a minimal install, so the full interface is not on this disk.",
        D.c("warning"))
    else
      o(tostring(ctx.tuiFailed), D.c("error"))
      o("This is the command line instead · 'tui' tries again", D.c("dim"))
    end
  end
  o("")

  listed = function() C.ps({}, o) end
  refocused = function()
    -- A program that printed and exited (`ttt help`) left its text here.
    if S.outLines then viewBuffer(S.outLines, nil); S.outLines = nil end
    if S.lastOut then
      if type(S.lastOut) == "table" then o(S.lastOut[1], S.lastOut[2])
      else o(tostring(S.lastOut)) end
      S.lastOut = nil
    end
  end

  -- ── Loop ───────────────────────────────────────────────────────
  local login = ctx.login or {}
  for _, note in ipairs(login.notes or {}) do o(note, D.c("warning")) end
  login.notes = nil
  while true do
    -- `[sudo]` in the prompt for an elevated shell, matching the TUI's
    -- command row (draw.lua ~336). S._sudo is the flag `sudo -s` sets;
    -- an elevated shell that does not LOOK elevated is how someone runs
    -- the wrong thing.
    local prompt = helpers.promptText(S, S.SC and S.SC.get("hostname") or "tos",
      (S._sudo and "[sudo] " or "") .. S.who .. ":" .. S.cwd .. "$ ")
    -- The profile's startup commands go first, as if they had been typed.
    local line = login.startup and table.remove(login.startup, 1)
    --! HELPER does not learn from these: at the command line it took them for
    --! the person's own, the first thing done in every session.
    S.notTyped = line and true or nil
    if line then o(prompt .. line, D.c("dim")) else line = readLine(prompt, false, nil, showNotice) end
    if line == nil then
      -- Interrupted (^C). Treat as a blank
      -- line rather than an exit: an accidental interrupt should not log
      -- an operator out of a recovery shell.
      line = ""
    end
    line = line:match("^%s*(.-)%s*$")
    if line ~= "" then
      S.cmdHistory[#S.cmdHistory + 1] = line
      S.lastOut = nil
      S.outLines = nil
      -- A local verb only counts when it is the WHOLE line: `tui` leaves,
      -- but `grep tui /etc/motd` is a grep.
      local localVerb = LOCAL_VERBS[line]
      if localVerb then
        localVerb()
      else
        cmdLines = {}
        local okE, err = pcall(exec, line)
        cmdLines = nil
        if not okE then
          o("Error: " .. tostring(err), D.c("error"))
        else
          -- Some commands report through S.lastOut / S.outLines instead
          -- of returning a buffer (that is the TUI's status row and its
          -- inline region). Drain both, or their output vanishes here.
          if S.outLines then
            viewBuffer(S.outLines, nil); S.outLines = nil
          end
          if S.lastOut then
            if type(S.lastOut) == "table" then o(S.lastOut[1], S.lastOut[2])
            else o(tostring(S.lastOut)) end
            S.lastOut = nil
          end
          -- `cli` from inside the CLI sets the flag the PANELS loop
          -- reads; nothing here would ever clear it, and it would then
          -- bounce the operator straight back out of the TUI next time
          -- they went there.
          if S._exitTo == "tui" then leaving = "tui" end
          S._exitTo = nil
        end
      end
      -- A full-screen program (tetris, calc, stock…) handed the seat here
      -- has only just been STARTED in its own process; the CLI repaints
      -- when that process says the seat is back (tos_focus, in readLine).
      -- This used to redraw at this point, which was before the program
      -- had drawn anything, and clear S._program, which the executor owns
      -- and clears itself when the program ends.
    end

    if leaving then
      -- #SEC — drop any `sudo -s` elevation on the way out, exactly as
      -- the panels loop does. The CLI and the TUI run in the SAME
      -- process, so a swapped principal would otherwise follow the
      -- operator across the handoff.
      if S.sudoDrop then pcall(S.sudoDrop) end
      if S.commandsEnd then pcall(S.commandsEnd) end
      login.cwd = S.cwd                          -- `tui` opens in this folder
      D.clear(D.c("bg"))
      return leaving
    end
  end
end

return M
