-- SPDX-License-Identifier: GPL-3.0-or-later
-- Copyright (C) 2026 Discover! Interactive
-- ╔══════════════════════════════════════════════════════╗
-- ║  Optional Utilities — Mail App (panels tab)          ║
-- ║                                                      ║
-- ║  The mail inbox as a persistent panels TAB (type     ║
-- ║  "mail"): list + read views, compose/reply, delete,  ║
-- ║  live refresh while front, unread badge on the tab   ║
-- ║  label. Ships with the mail package (stage 5); the   ║
-- ║  panels app registry pcall-requires "mailapp" and    ║
-- ║  simply skips it when the add-on isn't installed.    ║
-- ║                                                      ║
-- ║  Runs INSIDE the panels shell (full-priv), so the    ║
-- ║  shell.panels.* toolkit requires are fine here.      ║
-- ╚══════════════════════════════════════════════════════╝

-- The standard quit key (tos/shell/keys.lua), so `keys set quit F4`
-- closes this as it closes the rest of TOS. `typing`: text is being read
-- there, so a printable binding is a letter, not quit. Falls back to
-- ^Q / Esc where the key table is unavailable. (test_keys_readers.lua)
local function isQuit(ch, code, typing)
  if typing and ch and ch >= 32 and ch < 127 then return false end
  local ok, keys = pcall(require, "shell.keys")
  if ok and keys and keys.is then return keys.is("quit", ch, code) end
  return ch == 17 or code == 1
end
local function quitHint()
  local ok, keys = pcall(require, "shell.keys")
  local l = ok and keys and keys.label and keys.label("quit") or ""
  l = l:gsub(" / .*", "")
  return l ~= "" and l or "^Q"
end

local computer = require("computer")
local ui       = require("shell.panels.ui")
local tabsMod  = require("shell.panels.tabs")
local mailLib  = require("mail")   -- the package's service lib

local M = {}

local LIST_TOP = 4

local function listHeight(H) return math.max(1, (H - 1) - LIST_TOP) end

-- ── Model ───────────────────────────────────────────────────

function M.label(unread)
  if (unread or 0) > 0 then return "Mail(" .. unread .. ")" end
  return "Mail"
end

local function box(S, tab)
  -- Own inbox only (principal-enforced in the lib).
  return mailLib.inboxBox(S.who or "user")
end

--- Re-pump the mesh (retries + arrivals) and refresh the badge.
function M.refresh(S, tab)
  mailLib.tick()
  if not (tab._box and tab._box.changed) or tab._box.changed() then
    tab._box = nil                  -- first: there may not be room for both
    tab._box, tab._err = box(S, tab)
  end
  local b = tab._box
  local unread = (b and b.unread and b:unread()) or 0
  tab.unread = unread
  if S.tabs[S.activeTab] == tab then
    tab.label = M.label(0)     -- you're looking at it
  else
    tab.label = M.label(unread)
  end
end

local function msgs(tab)
  local b = tab._box
  return (b and b.list and b:list()) or {}
end

--- Find-or-create the Mail tab and focus it.
function M.open(S)
  local idx = tabsMod.find(S, "mail")
  local tab
  if idx then
    tab = S.tabs[idx]
    S.activeTab = idx
  else
    tab = tabsMod.create(S, "mail", "Mail",
      { mode = "list", sel = 1, scroll = 0, readScroll = 0,
        live = true, interval = 2 })
  end
  M.refresh(S, tab)
  return tab
end

-- ── Reading ─────────────────────────────────────────────────

-- Delete a mail. When it cannot be done the tab says why until the next key.
local function deleteMessage(S, tab, idx)
  local ok, done, why = pcall(function() return tab._box:delete(idx) end)
  if not (ok and done) then
    tab.note = "Not deleted: " .. tostring(why or (not ok and done) or "that mail is no longer there")
  end
  M.refresh(S, tab)
end

local function openMessage(S, tab, idx)
  local b = tab._box
  local m = b and b.get and b:get(idx)
  if not m then return false end
  if b.markRead then pcall(function() b:markRead(idx) end) end
  local T = S.T
  tab.openIdx = idx
  tab.bodyLines = {
    { "From:    " .. mailLib.senderName(m)
      .. (m.from and ("  (" .. tostring(m.from):sub(1, 12) .. ")") or ""), T.fg },
    { "Subject: " .. (m.subject ~= "" and m.subject or "(no subject)")
      .. mailLib.strayNote(m, S.who), T.title },
    { "Sent:    " .. mailLib.formatTs(m.ts) .. " (sender's uptime)", T.dim },
  }
  if not m.readable then
    tab.bodyLines[#tab.bodyLines + 1] =
      { "[sealed — no shared secret to open this]", T.warning }
  end
  tab.bodyLines[#tab.bodyLines + 1] = { "", T.fg }
  for _, l in ipairs(mailLib.fold(m.body, S.W - 1)) do
    tab.bodyLines[#tab.bodyLines + 1] = { l, T.fg }
  end
  tab.readScroll = 0
  tab.mode = "read"
  return true
end

-- ── Compose (blocking field editor, like the old TUI) ───────

local function pullSignal()
  if coroutine.isyieldable and coroutine.isyieldable() then
    -- As the shell waits, or two ^C end it. (mailui.lua says more)
    local P = package.loaded["kernel.process"]
    if P and P.promptWait then return P.promptWait() end
    return coroutine.yield()
  end
  return computer.pullSignal(0.1)
end

local function readField(S, label, initial, maxLen, y)
  local D, T, W = S.D, S.T, S.W
  local buf = initial or ""
  while true do
    D.fill(1, y, W, 1, " ", T.fg, T.bg)
    D.set(1, y, label, T.highlight, T.bg)
    local avail = math.max(1, W - #label - 1)
    D.set(#label + 1, y, mailLib.tail(buf, avail) .. "_", T.fg, T.bg)
    local sig, _, c, co = pullSignal()
    if sig == "key_down" then
      if co == 28 then return buf
      elseif isQuit(c, co, true) then return nil           -- quit cancels
      elseif co == 14 then buf = mailLib.shorter(buf)
      elseif mailLib.typed(c) and #buf < (maxLen or 256) then
        buf = buf .. mailLib.typed(c)
      end
    elseif sig == "tos_interrupt" then return nil
    elseif sig == "clipboard" and type(c) == "string" then
      buf = buf .. c:gsub("\n", "")
    end
  end
end

--! What became of the mail stands in row 3 until the next key. It was written
--! to the last row for 1.4 seconds, but the wait for them is over at the next
--! signal, which was the key coming up again: "Send failed" was painted over at
--! once, and what had been written was gone with it. Refused, it is kept and
--! offered again. (test_mail.lua)
local function compose(S, tab, prefillTo, prefillSubject)
  local D, T, W, H, NM = S.D, S.T, S.W, S.H, S.NM
  local draft = not prefillTo and tab.draft or { to = prefillTo, subject = prefillSubject }
  D.fill(1, 2, W, H - 1, " ", T.fg, T.bg)
  D.set(1, 2, " Compose mail   (Enter = next field/line, " .. quitHint() .. " = cancel)", T.title, T.bg)
  local to = readField(S, " To (peer / alias / user@peer / * = all): ", draft.to, 64, 4)
  if not to or to == "" then return end
  local subj = readField(S, " Subject: ", draft.subject, 100, 6)
  if subj == nil then return end
  D.set(1, 8, " Body — Enter for a new line, a blank line sends, " .. quitHint() .. " cancels:", T.dim, T.bg)
  local lines, y = {}, 10
  while #lines < 64 and y <= H - 1 do
    local ln = readField(S, "  ", draft[#lines + 1], 200, y)
    if ln == nil then return end
    if ln == "" then break end
    lines[#lines + 1] = ln
    y = y + 1
  end
  local toAddr, ruser = mailLib.resolveRecipient(to,
    NM and NM.aliases and NM.aliases.resolve)
  local id, sealed = mailLib.send({ to = toAddr, user = ruser,
    fromUser = S.who or "user", subject = subj, body = table.concat(lines, "\n") })
  if id then
    tab.draft = nil
    tab.note = "Queued " .. tostring(id):sub(1, 18) .. (sealed and "  (sealed)" or "  (PLAINTEXT bulletin)")
    tab.noteColor = sealed and T.highlight or T.warning
  else
    -- Refuse-plaintext lands here for an unpaired unicast peer.
    lines.to, lines.subject = to, subj
    tab.draft = lines
    tab.note = "Not sent (C has your text): " .. tostring(sealed)
  end
end

-- ── Menus and the bottom row (tos/shell/panels/apps.lua) ────

--- The same bottom row as every tab of TOS, on one that has it (1.4.7 has not).
local function bottomRow(S, facts, keys)
  if ui.statusRow then return ui.statusRow(S, facts, keys) end
  local T = S.T
  ui.drawRampBar(S.D, T, S.H, S.W, table.concat(keys, " \194\183 "),
    nil, T.statusbar_fg or T.bar_fg, T.statusbar_bg or T.bar_bg)
end

M.bar = { "Mail" }

function M.menus(S, tab)
  local reading = tab.mode == "read"
  local none = not reading and #msgs(tab) == 0 and "there is no mail" or nil
  return { { label = "Mail", items = {
    { label = "Write", key = not reading and "C" or nil,
      run = function() compose(S, tab); tab.mode = "list"; M.refresh(S, tab); return 3 end },
    { sep = true },
    { label = "Read",   key = "Enter", off = none or reading and "it is open" or nil },
    { label = "Reply",  key = "r", off = none },
    { label = "Delete", key = "D", off = none },
    { label = "Back to the List", press = "q", off = not reading and "this is the list" or nil },
    { sep = true },
    { label = "Look for New Mail", run = function() M.refresh(S, tab); return 3 end },
    { label = "Close", key = quitHint(), press = "quit" },
  } } }
end

-- ── Drawing ─────────────────────────────────────────────────
-- Row 1 top bar · row 2 rail · row 3 counts · rows 4..H-1 list/read ·
-- row H hints.

function M.draw(S, tab)
  local D, T, W, H = S.D, S.T, S.W, S.H
  if not tab._box then M.refresh(S, tab) end
  D.fill(1, 2, W, H - 1, " ", T.fg, T.bg)

  ui.drawRail(D, T, 2, W, { { label = "§ Mail — " .. (S.who or "user") } },
    { labelFg = T.title or T.fg })
  local list = msgs(tab)
  local b = tab._box
  local unread = (b and b.unread and b:unread()) or 0
  local pend = mailLib.pending()
  local svcNote = mailLib.running() and "" or "  [service stopped — receive off]"
  D.set(2, 3, string.format("%d message(s), %d unread%s%s", #list, unread,
    pend > 0 and (", " .. pend .. " sending") or "", svcNote),
    svcNote ~= "" and T.warning or T.dim, T.bg)
  local facts = { unread .. " unread", #list .. (#list == 1 and " mail" or " mails"),
    pend > 0 and pend .. " sending", svcNote ~= "" and "service stopped" }
  if tab.note then
    D.fill(1, 3, W, 1, " ", T.fg, T.bg)
    D.set(2, 3, tostring(tab.note):sub(1, W - 2), tab.noteColor or T.error, T.bg)
  end

  local listH = listHeight(H)
  if tab.mode == "read" then
    local body = tab.bodyLines or {}
    for r = 0, listH - 1 do
      local e = body[(tab.readScroll or 0) + r + 1]
      if e then
        D.set(1, LIST_TOP + r, mailLib.fold(e[1], W)[1], e[2] or T.fg, T.bg)
      end
    end
    bottomRow(S, facts, { "q Back", "r Reply", "D Delete", "Arrows Scroll", quitHint() .. " Close" })
  else
    if #list == 0 then
      local why = not b and tab._err
      D.set(2, LIST_TOP, why and tostring(why):sub(1, W - 2) or "(inbox empty)",
        why and T.error or T.dim, T.bg)
    else
      if tab.sel > #list then tab.sel = #list end
      if tab.sel < 1 then tab.sel = 1 end
      if tab.sel <= tab.scroll then tab.scroll = tab.sel - 1 end
      if tab.sel > tab.scroll + listH then tab.scroll = tab.sel - listH end
      if tab.scroll < 0 then tab.scroll = 0 end
      for r = 0, listH - 1 do
        local idx = tab.scroll + r + 1
        local m = list[idx]
        if m then
          local line = mailLib.inboxRow(m, idx, W - 1)
          local y = LIST_TOP + r
          if idx == tab.sel then
            D.fill(1, y, W, 1, " ", T.sel_fg or T.bg, T.sel_bg or T.highlight)
            D.set(1, y, line, T.sel_fg or T.bg, T.sel_bg or T.highlight)
          else
            D.set(1, y, line, m.read and T.dim or T.fg, T.bg)
          end
        end
      end
    end
    bottomRow(S, facts, { "Enter Read", "C Write", "r Reply", "D Delete", quitHint() .. " Close" })
  end
  tab.label = M.label(0)     -- looking at it = seen
end

-- ── Input ───────────────────────────────────────────────────

--- Keyboard. Returns (drawLevel[, result]).
function M.handleKey(S, tab, ch, co, deps)
  tab.note, tab.noteColor = nil, nil
  if not tab._box then M.refresh(S, tab) end
  local listH = listHeight(S.H)

  if isQuit(ch, co, true) then                        -- the quit key: close tab
    tabsMod.close(S)
    return 3
  end

  if tab.mode == "read" then
    local maxScroll = math.max(0, #(tab.bodyLines or {}) - listH)
    if co == 1 or ch == 113 then tab.mode = "list"; return 3   -- Esc/q back
    elseif co == 200 then
      tab.readScroll = math.max(0, (tab.readScroll or 0) - 1); return 3
    elseif co == 208 then
      tab.readScroll = math.min(maxScroll, (tab.readScroll or 0) + 1); return 3
    elseif co == 201 then
      tab.readScroll = math.max(0, (tab.readScroll or 0) - listH); return 3
    elseif co == 209 then
      tab.readScroll = math.min(maxScroll, (tab.readScroll or 0) + listH); return 3
    elseif ch == 114 or ch == 82 then                 -- r = reply
      local b = tab._box
      local m = tab.openIdx and b and b.get and b:get(tab.openIdx)
      if m then
        local to, subj = mailLib.replyTo(m)
        compose(S, tab, to, subj)
        tab.mode = "list"
        M.refresh(S, tab)
      end
      return 3
    elseif ch == 100 or ch == 68 then                 -- d = delete + back
      local b = tab._box
      if tab.openIdx and b and b.delete then
        tab.mode = "list"
        deleteMessage(S, tab, tab.openIdx)
      end
      return 3
    end
    return 0
  end

  -- List mode.
  local list = msgs(tab)
  if co == 200 then tab.sel = math.max(1, tab.sel - 1); return 3
  elseif co == 208 then tab.sel = math.min(math.max(1, #list), tab.sel + 1); return 3
  elseif co == 201 then tab.sel = math.max(1, tab.sel - listH); return 3
  elseif co == 209 then tab.sel = math.min(math.max(1, #list), tab.sel + listH); return 3
  elseif co == 199 then tab.sel = 1; return 3
  elseif co == 207 then tab.sel = math.max(1, #list); return 3
  elseif co == 28 then                                -- Enter = read
    if #list > 0 then openMessage(S, tab, tab.sel) end
    return 3
  elseif ch == 99 or ch == 67 then                    -- c = compose
    compose(S, tab)
    M.refresh(S, tab)
    return 3
  elseif ch == 114 then                               -- r = reply to selected
    local m = list[tab.sel]
    if m then
      local to, subj = mailLib.replyTo(m)
      compose(S, tab, to, subj)
      M.refresh(S, tab)
    end
    return 3
  elseif ch == 82 then                                -- R = refresh now
    M.refresh(S, tab)
    return 3
  elseif ch == 100 or ch == 68 then                   -- d = delete
    local b = tab._box
    if #list > 0 and b and b.delete then
      deleteMessage(S, tab, tab.sel)
    end
    return 3
  end
  return 0
end

--- Mouse: click selects (list mode); click on selected reads.
function M.handleClick(S, tab, ev, deps)
  if tab.mode ~= "list" then return 0 end
  local list = msgs(tab)
  local idx = (tab.scroll or 0) + (ev.y - LIST_TOP + 1)
  if ev.y >= LIST_TOP and list[idx] then
    if idx == tab.sel and ev.button ~= 1 then
      openMessage(S, tab, idx)
    else
      tab.sel = idx
    end
    return 3
  end
  return 0
end

--- Mouse scroll: move the selection (list) / scroll the body (read).
function M.handleScroll(S, tab, ev)
  local dir = (ev.dir or 0) > 0 and -1 or 1
  if tab.mode == "read" then
    local maxScroll = math.max(0, #(tab.bodyLines or {}) - listHeight(S.H))
    local n = math.max(0, math.min(maxScroll, (tab.readScroll or 0) + dir))
    if n == tab.readScroll then return 0 end
    tab.readScroll = n
  else
    local list = msgs(tab)
    local n = math.max(1, math.min(math.max(1, #list), (tab.sel or 1) + dir))
    if n == tab.sel then return 0 end
    tab.sel = n
  end
  return 3
end

--- Live refresh while front: pump the mesh + repaint the list.
function M.tick(S, tab)
  M.refresh(S, tab)
  if tab.mode == "list" then return 3 end
  return 0
end

return M
