-- SPDX-License-Identifier: GPL-3.0-or-later
-- Copyright (C) 2026 Discover! Interactive
-- ╔══════════════════════════════════════════════════════╗
-- ║  TOS Shell - Chat App (tab)                          ║
-- ║                                                      ║
-- ║  Chat as a persistent panels TAB (type "chat")       ║
-- ║  instead of a screen-taking command: switch away and ║
-- ║  messages KEEP ARRIVING — an NM.on(MSG) listener     ║
-- ║  (dispatched by the kernel event pump under this     ║
-- ║  shell's context) appends to the tab and bumps an    ║
-- ║  unread badge on the tab label. No dedicated process ║
-- ║  needed: the kernel-side dispatch IS the background. ║
-- ║                                                      ║
-- ║  The listener must never draw (it runs while ANY     ║
-- ║  process may own the screen); it marks the tab dirty ║
-- ║  and the event loop's app tick repaints when this    ║
-- ║  tab is front. Send/parse logic reuses shell.chat's  ║
-- ║  pure helpers (parseInput / resolveTarget).          ║
-- ╚══════════════════════════════════════════════════════╝

local computer = require("computer")
local ui       = require("shell.panels.ui")
local tabsMod  = require("shell.panels.tabs")
local chatCore = require("shell.chat")   -- pure helpers only
local helpers  = require("shell.panels.helpers")
local tc       = require("shell.panels.textcol")

local M = {}

local MAX_MESSAGES = 128

-- ── Pure-ish model helpers (exposed for tests) ──────────────

--- Tab label with the unread badge. Pure.
function M.label(unread)
  if (unread or 0) > 0 then return "Chat(" .. unread .. ")" end
  return "Chat"
end

--- Append a message line to the tab's ring buffer. Pure given tab.
function M.addMessage(tab, text, color)
  local msgs = tab.messages
  msgs[#msgs + 1] = { text = text, color = color,
    time = computer.uptime and computer.uptime() or 0 }
  if #msgs > MAX_MESSAGES then
    local trimmed = {}
    for i = #msgs - MAX_MESSAGES + 1, #msgs do trimmed[#trimmed + 1] = msgs[i] end
    tab.messages = trimmed
  end
end

local function fmtTime(t)
  t = math.floor(t or 0)
  return string.format("%02d:%02d:%02d",
    math.floor(t / 3600), math.floor((t % 3600) / 60), t % 60)
end

local function trustedPeers(trustMgr)
  local out = {}
  for _, p in ipairs((trustMgr and trustMgr.listPeers and trustMgr.listPeers()) or {}) do
    if (p.level or 0) >= ((trustMgr.LEVEL and trustMgr.LEVEL.TRUSTED) or 2) then
      out[#out + 1] = p
    end
  end
  return out
end

-- ── Group storage (multi-operator addressing) ───────────────
-- chat.lua owns the pure group logic; this pair binds it to the live
-- kernel handles. Loaded on demand rather than cached, so an edit to
-- /etc/chat-groups.cfg (or a change made from another seat) takes effect
-- without reopening the tab.
local function groupIO()
  local okF, fsMod = pcall(require, "kernel.fs")
  local okS, ser   = pcall(require, "kernel.serialize")
  if okF and okS then return fsMod, ser end
end
local function loadGroups()
  local fsMod, ser = groupIO()
  return chatCore.loadGroups(fsMod, ser)
end
--! #SEC — saved as the person at this seat, through securefs: the file is
--! the machine's, and only an admin may change it. It went through the
--! kernel's fs, which asks nobody, so any account could add itself to a group
--! everyone else sends to. (test_shell_raw_fs.lua)
local function saveGroups(S, groups)
  local fsMod, ser = groupIO()
  local sfs = S.F and S.F.forSession and S.F.forSession(helpers.sessionOf(S)) or S.F or fsMod
  if not (sfs and ser) then return false, "filesystem unavailable" end
  local ok, err = chatCore.saveGroups(sfs, ser, groups)
  if not ok and tostring(err):find("denied", 1, true) then
    err = "Only an admin can change this machine's groups."
  end
  return ok, err
end

-- ── Open / lifecycle ────────────────────────────────────────

--- Find-or-create the Chat tab and focus it. Registers the incoming-
--- message listener on first open; the listener lives until the tab
--- CLOSES (tabs.close fires onClose), not merely until you switch away.
function M.open(S)
  local idx = tabsMod.find(S, "chat")
  if idx then
    local tab = S.tabs[idx]
    S.activeTab = idx
    return tab
  end
  local tab = tabsMod.create(S, "chat", "Chat",
    { messages = {}, input = "", unread = 0, scroll = 0,
      live = true, interval = 0.3 })
  local T = S.T
  local NM = S.NM

  if not NM then
    M.addMessage(tab, "Chat unavailable: no network module.", T.error)
    return tab
  end

  M.addMessage(tab, "Chat started. Send messages to TRUSTED peers.", T.title)
  M.addMessage(tab, "  peer:message   to one peer (addr prefix or hostname)", T.dim)
  M.addMessage(tab, "  message        broadcast to all trusted peers", T.dim)
  M.addMessage(tab, "  /who  /mail peer text  /clear  /help   " .. require("shell.keys").quitHint(S.who) .. " closes the tab", T.dim)
  M.addMessage(tab, "", T.dim)
  local peers = trustedPeers(NM.getTrust and NM.getTrust())
  for _, p in ipairs(peers) do
    M.addMessage(tab, "  " .. tostring(p.address):sub(1, 8) .. "  "
      .. (p.hostname or "?"), T.highlight)
  end
  if #peers == 0 then M.addMessage(tab, "  (no trusted peers)", T.warning) end

  -- Incoming messages: same TRUSTED gate + ack as the old chat TUI
  -- (#SEC M-3), but NO drawing — mark dirty, badge if not front.
  local protocol = NM.getProtocol and NM.getProtocol()
  local trustMgr = NM.getTrust and NM.getTrust()
  if protocol and trustMgr and NM.on then
    tab._listenerId = NM.on(protocol.TYPE.MSG, function(packet, fromAddr)
      local level = (trustMgr.getLevel and trustMgr.getLevel(fromAddr)) or 0
      if level < trustMgr.LEVEL.TRUSTED then return end
      local payload = packet.payload or {}
      local text = type(payload.text) == "string" and payload.text or ""
      local peer = trustMgr.getPeer and trustMgr.getPeer(fromAddr)
      local sender = (peer and peer.hostname) or tostring(fromAddr):sub(1, 8)
      M.addMessage(tab, "[" .. sender .. "] " .. text, S.T.border)
      tab._dirty = true
      if (tab.scroll or 0) > 0 then tab.below = (tab.below or 0) + 1 end
      if S.tabs[S.activeTab] ~= tab then
        tab.unread = (tab.unread or 0) + 1
        tab.label = M.label(tab.unread)
      end
      if _G._TOS and _G._TOS.audio then pcall(_G._TOS.audio.chat) end
      if NM.send and protocol.makePacket then
        pcall(function()
          NM.send(fromAddr, protocol.makePacket(protocol.TYPE.MSG_ACK,
            { ref = packet.seq }, { to = fromAddr }))
        end)
      end
    end, true)   -- ours: it ends with this shell
  end
  return tab
end

--- Tab closed: unregister the listener (the background reception ends
--- with the tab, deliberately — no invisible chat presence).
function M.onClose(S, tab)
  local NM = S.NM
  if tab._listenerId and NM and NM.off and NM.getProtocol then
    local protocol = NM.getProtocol()
    if protocol then pcall(NM.off, protocol.TYPE.MSG, tab._listenerId) end
    tab._listenerId = nil
  end
  if tab._ackListenerId and NM and NM.off and NM.getProtocol then
    local protocol = NM.getProtocol()
    if protocol then pcall(NM.off, protocol.TYPE.MSG_ACK, tab._ackListenerId) end
    tab._ackListenerId = nil
  end
end

-- ── Drawing ─────────────────────────────────────────────────
-- Row 1 top bar (shell) · row 2 rail · rows 3..H-2 messages ·
-- row H-1 input · row H hints.

--! THE INPUT ROW ALONE, which is all a keystroke changes. Typing returned
--! draw level 3, and an app tab has one way to draw, so every key cleared
--! the screen and re-wrapped every message: about 16 keys a second on the
--! runner's T2 APU, and a pasted line lagged (TODO, SMALLER, NOTED IN
--! PASSING). The row is cleared first, so Backspace leaves nothing behind.
--! (test_chat_keystroke.lua)
function M.drawInput(S, tab)
  local D, T, W, H = S.D, S.T, S.W, S.H
  D.fill(1, H - 1, W, 1, " ", T.fg, T.bg)
  D.set(1, H - 1, "> ", T.highlight, T.bg)
  local shown = require("shell.panels.dialogs").scrollTail(tab.input or "", W - 3)
  D.set(3, H - 1, shown .. "_", T.fg, T.bg)
end

function M.draw(S, tab)
  local D, T, W, H = S.D, S.T, S.W, S.H
  D.fill(1, 2, W, H - 1, " ", T.fg, T.bg)

  local hostname = (S.NM and S.NM.getHostname and S.NM.getHostname()) or "local"
  local peers = trustedPeers(S.NM and S.NM.getTrust and S.NM.getTrust())
  ui.drawRail(D, T, 2, W, {
    { label = "§ Chat — " .. hostname },
    { text = "peers:" .. #peers },
  }, { labelFg = T.title or T.fg })

  -- Messages: the tail, backed off by tab.scroll lines (PgUp/PgDn). Each
  -- message is wrapped to its own rows first (overflow fix, Area 3 sweep),
  -- the same chat.wrapLine scheme the standalone chat TUI uses, so the
  -- scroll/anchor math below works in display rows, not raw messages --
  -- otherwise one long wrapped message would jump the scrollback by more
  -- than one screen's worth of lines. Continuation rows repeat the blank-
  -- padded prefix width so wrapped text lines up under the first row's
  -- text, not under its timestamp.
  local msgTop, msgBot = 3, H - 2
  local msgH = msgBot - msgTop + 1
  local prefixW = #(fmtTime(0) .. " ")
  local textW = math.max(1, W - prefixW)
  local rows = {}
  for _, m in ipairs(tab.messages or {}) do
    local prefix = fmtTime(m.time) .. " "
    for i, line in ipairs(chatCore.wrapLine(m.text, textW)) do
      rows[#rows + 1] = {
        prefix = (i == 1) and prefix or string.rep(" ", prefixW),
        text = line, color = m.color,
      }
    end
  end
  local maxScroll = math.max(0, #rows - msgH)
  if (tab.scroll or 0) > maxScroll then tab.scroll = maxScroll end
  local startIdx = math.max(1, #rows - msgH + 1 - (tab.scroll or 0))
  for row = 0, msgH - 1 do
    local r = rows[startIdx + row]
    if r then
      local y = msgTop + row
      D.set(1, y, r.prefix, T.dim, T.bg)
      D.set(#r.prefix + 1, y, r.text, r.color or T.fg, T.bg)
    end
  end

  M.drawInput(S, tab)

  -- Who hears it, and what was said below while reading further up.
  if (tab.scroll or 0) == 0 then tab.below = 0 end
  local new = tab.below or 0
  ui.statusRow(S, { new > 0 and new .. " new below" or M.names(peers), new > 0 and M.names(peers) }, {
    "Enter Send", "F9 Menus", "PgUp Back", "/help",
    require("shell.keys").quitHint(S.who) .. " Close",
  })

  -- Seen: clear the badge + dirty flag.
  tab.unread = 0
  tab.label = M.label(0)
  tab._dirty = false
end

--- The first of these peers by name, and how many more there are. Pure.
function M.names(peers)
  if #peers == 0 then return "nobody trusted yet" end
  local out = {}
  for i = 1, math.min(2, #peers) do out[i] = peers[i].hostname or tostring(peers[i].address):sub(1, 8) end
  return "to " .. table.concat(out, ", ") .. (#peers > 2 and " and " .. #peers - 2 .. " more" or "")
end

-- ── Sending (Enter) ─────────────────────────────────────────

local function doSend(S, tab)
  local T, NM = S.T, S.NM
  local line = tab.input or ""
  tab.input = ""
  local act = chatCore.parseInput(line)
  if act.kind == "empty" then return end
  if not NM then M.addMessage(tab, "No network.", T.error); return end
  local trustMgr = NM.getTrust and NM.getTrust()
  local hostname = (NM.getHostname and NM.getHostname()) or "local"

  if act.kind == "command" then
    local name, arg = act.name, act.arg or ""
    if name == "quit" or name == "exit" then
      tabsMod.close(S)
    elseif name == "clear" then
      tab.messages = {}
    elseif name == "help" or name == "?" then
      M.addMessage(tab, "Commands:", T.title)
      M.addMessage(tab, "  peer:msg          send to one peer (addr-prefix or hostname)", T.dim)
      M.addMessage(tab, "  @group:msg        send to everyone in a group", T.dim)
      M.addMessage(tab, "  msg               broadcast to all trusted peers", T.dim)
      M.addMessage(tab, "  /who              list trusted peers", T.dim)
      M.addMessage(tab, "  /group            list groups (new/add/rm/del to edit)", T.dim)
      M.addMessage(tab, "  /mail peer text   send a store-and-forward mesh mail", T.dim)
      M.addMessage(tab, "  /clear  /help  " .. require("shell.keys").quitHint(S.who) .. " closes the tab", T.dim)

    elseif name == "group" then
      -- /group                        list every group and its members
      -- /group new  <name> [peer...]  create (optionally populated)
      -- /group add  <name> <peer...>  add members
      -- /group rm   <name> <peer...>  remove members
      -- /group del  <name>            delete the group
      local verb, gargs = arg:match("^(%S*)%s*(.*)$")
      verb = (verb or ""):lower()
      local gname, members = gargs:match("^(%S*)%s*(.*)$")
      local groups = loadGroups()

      local function memberList()
        local out = {}
        for tok in (members or ""):gmatch("%S+") do out[#out + 1] = tok end
        return out
      end
      local function persist(msg)
        local ok, err = saveGroups(S, groups)
        if ok then M.addMessage(tab, msg, T.title)
        else M.addMessage(tab, "Could not save groups: " .. tostring(err), T.error) end
      end

      if verb == "" or verb == "list" then
        local names = {}
        for n in pairs(groups) do names[#names + 1] = n end
        table.sort(names)
        if #names == 0 then
          M.addMessage(tab, "No groups yet.  /group new <name> <peer...>", T.warning)
        else
          for _, n in ipairs(names) do
            local mem = groups[n]
            M.addMessage(tab, "  @" .. n .. "  (" .. #mem .. ")  "
              .. table.concat(mem, " "), T.highlight)
          end
          M.addMessage(tab, "Send to one with  @<name>: your message", T.dim)
        end

      elseif not chatCore.validGroupName(gname or "") then
        M.addMessage(tab, "Group names are letters, digits, _ and - (max 24).", T.error)

      elseif verb == "new" then
        if groups[gname:lower()] then
          M.addMessage(tab, "@" .. gname:lower() .. " already exists.", T.warning)
        else
          groups[gname:lower()] = memberList()
          persist("Created @" .. gname:lower() .. ".")
        end

      elseif verb == "add" or verb == "rm" or verb == "remove" then
        local g = groups[gname:lower()]
        if not g then
          M.addMessage(tab, "No such group: @" .. gname:lower(), T.error)
        else
          local toks = memberList()
          if #toks == 0 then
            M.addMessage(tab, "Usage: /group " .. verb .. " <name> <peer...>", T.warning)
          else
            local changed = 0
            for _, tok in ipairs(toks) do
              if verb == "add" then
                local dup = false
                for _, m in ipairs(g) do if m == tok then dup = true end end
                if not dup then g[#g + 1] = tok; changed = changed + 1 end
              else
                for i = #g, 1, -1 do
                  if g[i] == tok then table.remove(g, i); changed = changed + 1 end
                end
              end
            end
            persist(string.format("@%s: %d member(s) %s.", gname:lower(), changed,
              verb == "add" and "added" or "removed"))
          end
        end

      elseif verb == "del" or verb == "delete" then
        if not groups[gname:lower()] then
          M.addMessage(tab, "No such group: @" .. gname:lower(), T.error)
        else
          groups[gname:lower()] = nil
          persist("Deleted @" .. gname:lower() .. ".")
        end

      else
        M.addMessage(tab, "Usage: /group [list|new|add|rm|del] ...", T.warning)
      end

    elseif name == "who" then
      local peers = trustedPeers(trustMgr)
      for _, p in ipairs(peers) do
        M.addMessage(tab, "  " .. tostring(p.address):sub(1, 8) .. "  "
          .. (p.hostname or "?"), T.highlight)
      end
      if #peers == 0 then M.addMessage(tab, "  (no trusted peers)", T.warning) end
    elseif name == "mail" then
      -- Mail is an ADD-ON (stage 5); the mesh transport under it is base.
      local mp, mtext = arg:match("^(%S+)%s+(.+)$")
      local dest = mp and trustMgr and chatCore.resolveTarget(
        trustMgr.listPeers(), mp, trustMgr.LEVEL.TRUSTED, NM and NM.aliases and NM.aliases.resolve)
      local okLib, mailLib = pcall(require, "mail")
      if not mp or not mtext then
        M.addMessage(tab, "Usage: /mail <peer> <message>", T.warning)
      elseif not dest then
        M.addMessage(tab, "Unknown peer: " .. tostring(mp), T.error)
      elseif not (okLib and type(mailLib) == "table" and mailLib.send) then
        M.addMessage(tab, "Mail add-on not installed (pkg install mail).", T.error)
      else
        -- Signed by the person: a reply goes to that name on this machine.
        local id, sealed = mailLib.send({ to = dest, fromUser = S.who or hostname,
          subject = "(via chat)", body = mtext })
        if id then
          M.addMessage(tab, "Mail queued to " .. mp
            .. (sealed and "" or " (plaintext)"), T.title)
        else
          M.addMessage(tab, "Mail failed: " .. tostring(sealed), T.error)
        end
      end
    else
      M.addMessage(tab, "Unknown command: /" .. name .. "  (try /help)", T.warning)
    end

  elseif act.kind == "group" then
    -- A group send is N directed sends, nothing more (see the design note
    -- in shell/chat.lua). Members that can't be resolved are NAMED, not
    -- quietly skipped — "sent to 2 of 4" is the difference between an
    -- operator knowing their message landed and assuming it did.
    local groups = loadGroups()
    local addrs, missing, nameOf = chatCore.resolveGroup(groups, act.group,
      (trustMgr and trustMgr.listPeers()) or {},
      trustMgr and trustMgr.LEVEL.TRUSTED or 2, NM and NM.aliases and NM.aliases.resolve)
    if not addrs then
      M.addMessage(tab, "No such group: @" .. act.group .. "  (/group to list)", T.error)
    elseif #addrs == 0 then
      M.addMessage(tab, "@" .. act.group .. " has nobody reachable right now.", T.warning)
      for _, m in ipairs(missing) do
        M.addMessage(tab, "  unreachable: " .. m, T.dim)
      end
    else
      --! "Delivered" means ACKNOWLEDGED. A send that left this machine says
      --! nothing about a member that is switched off: a group counted every
      --! member it had sent to as delivered (two headless machines,
      --! 2026-10-10). Each member that takes the message answers MSG_ACK
      --! { ref = seq } (its chatrelay service, always running); the tick
      --! below gives them ACK_WAIT seconds and then reports, naming whoever
      --! did not answer. A send the transport refused is named at once,
      --! with its reason -- "no shared secret" was silently a 0.
      local sent = {}
      M.addMessage(tab, "[" .. hostname .. " -> @" .. act.group .. "] " .. act.text, T.title)
      for _, a in ipairs(addrs) do
        local name = (nameOf and nameOf[a]) or tostring(a):sub(1, 8)
        local ok, err, seq = NM.sendMessage(a, "@" .. act.group .. " " .. act.text)
        if ok then sent[#sent + 1] = { addr = a, seq = seq, name = name }
        else M.addMessage(tab, "  not sent to " .. name .. ": " .. tostring(err), T.warning) end
      end
      for _, m in ipairs(missing) do
        M.addMessage(tab, "  unreachable: " .. m, T.dim)
      end
      local total = #addrs + #missing
      if #sent == 0 then
        M.addMessage(tab, string.format("  delivered to 0 of %d member(s)", total), T.warning)
      else
        M.watchAcks(S, tab, { group = act.group, sent = sent, total = total,
          deadline = (computer.uptime and computer.uptime() or 0) + M.ACK_WAIT })
      end
    end

  elseif act.kind == "directed" then
    local destAddr = trustMgr and chatCore.resolveTarget(
      trustMgr.listPeers(), act.target, trustMgr.LEVEL.TRUSTED, NM and NM.aliases and NM.aliases.resolve)
    if destAddr then
      local ok, err = NM.sendMessage(destAddr, act.text)
      -- Named like a group's: a line to one peer looked the same as one to
      -- everybody, so nothing showed that the "bravo:" in front had worked.
      if ok then M.addMessage(tab, "[" .. hostname .. " -> " .. act.target .. "] " .. act.text, T.title)
      else M.addMessage(tab, "Send failed: " .. tostring(err), T.error) end
    else
      M.addMessage(tab, "Unknown peer: " .. act.target, T.error)
    end

  else  -- broadcast
    local peers = trustedPeers(trustMgr)
    if #peers == 0 then
      M.addMessage(tab, "No trusted peers to send to.", T.warning)
    else
      -- Count what actually went, the way the group branch above does.
      -- This used to discard sendMessage's result and then echo the
      -- message unconditionally, so a send that was REFUSED still looked
      -- delivered. The common way to hit it: elevate a peer to TRUSTED
      -- by hand without provisioning a shared secret, at which point
      -- net.send refuses to downgrade to plaintext and returns
      -- false, "TRUSTED peer has no shared secret". The operator saw
      -- their own message echoed and no error -- the reason was only in
      -- kernel.log, which is not where anyone looks first.
      local sent, firstErr = 0, nil
      for _, p in ipairs(peers) do
        local ok, err = NM.sendMessage(p.address, act.text)
        if ok then sent = sent + 1
        elseif not firstErr then firstErr = err end
      end
      if sent > 0 then
        M.addMessage(tab, "[" .. hostname .. "] " .. act.text, T.title)
      end
      if sent < #peers then
        M.addMessage(tab, string.format("  delivered to %d of %d peer(s)",
          sent, #peers), T.warning)
        if firstErr then
          M.addMessage(tab, "  " .. tostring(firstErr), T.error)
          -- The refusal is actionable, so say what to do about it rather
          -- than leaving the operator to find `net trust gen` themselves.
          if tostring(firstErr):find("shared secret", 1, true) then
            M.addMessage(tab, "  run: net trust gen <addr>   (as admin)", T.dim)
          end
        end
      end
    end
  end
end

-- ── Menus (apps.lua) ────────────────────────────────────────

M.bar = { "Chat", "To", "Groups" }

function M.menus(S, tab)
  local NM = S.NM
  local none = not NM and "there is no network here" or nil
  local trustMgr = NM and NM.getTrust and NM.getTrust()
  --- An entry that sends `line` as if it had been typed, or that begins one:
  --- what is typed already stays behind it.
  local function sends(line)
    return function() local typed = tab.input; tab.input = line; doSend(S, tab); tab.input = typed; tab.scroll = 0; return 3 end
  end
  local function begins(text)
    return function()
      local said = (tab.input or ""):gsub("^@?[%w_%-%.]+:%s*", ""):gsub("^/%a+%s*%a*%s*", "")
      tab.input = text .. said
      return 3
    end
  end

  local to, trusted = { { label = "Everybody", run = begins("") }, { sep = true } }, trustedPeers(trustMgr)
  local groups, names = loadGroups(), {}
  for name in pairs(groups) do names[#names + 1] = name end
  table.sort(names)
  local room = math.max(4, S.H - 8)
  for _, name in ipairs(names) do
    if #to < room // 2 then to[#to + 1] = { label = "@" .. name, run = begins("@" .. name .. ": ") } end
  end
  -- By a name that only one of them has: a new TOS is called "tos" until
  -- somebody names it.
  local count, aliases = {}, NM and NM.aliases
  for _, p in ipairs(trusted) do if p.hostname then count[p.hostname] = (count[p.hostname] or 0) + 1 end end
  for _, p in ipairs(trusted) do
    if #to < room then
      local name = aliases and aliases.aliasOf and aliases.aliasOf(p.address)
        or count[p.hostname or ""] == 1 and p.hostname or tostring(p.address):sub(1, 8)
      to[#to + 1] = { label = name, run = begins(name .. ": ") }
    end
  end
  if #trusted == 0 then to[#to + 1] = { label = "Nobody is trusted yet", off = "net scan, then net trust <peer> full" } end

  local admin = helpers.liveTier(S) < 2 and "only an administrator can" or nil
  local okM, mailLib = pcall(require, "mail")
  return {
    { label = "Chat", items = {
      { label = "Send", key = "Enter", off = none or (tab.input or "") == "" and "nothing is typed" or nil },
      { label = "Mail Somebody", run = begins("/mail "),
        off = none or not (okM and type(mailLib) == "table") and "the 'mail' add-on is not installed" or nil },
      { sep = true },
      { label = "Older", key = "PgUp" },
      { label = "Newer", key = "PgDn", off = (tab.scroll or 0) == 0 and "it is the newest" or nil },
      { label = "Wipe the Tab", run = sends("/clear") },
      { sep = true },
      { label = "Help", run = sends("/help") },
      { label = "Quit", key = require("shell.keys").quitHint(S.who), press = "quit" },
    } },
    { label = "To", items = to },
    { label = "Groups", items = {
      { label = "List",   run = sends("/group") },
      { sep = true },
      { label = "New",    run = begins("/group new "), off = admin },
      { label = "Add Somebody", run = begins("/group add "), off = admin },
      { label = "Remove Somebody", run = begins("/group rm "), off = admin },
      { label = "Delete", run = begins("/group del "), off = admin },
    } },
  }
end

-- ── Input ───────────────────────────────────────────────────

--- Keyboard. Returns (drawLevel[, result]).
function M.handleKey(S, tab, ch, co, deps)
  if require("shell.keys").isQuit(ch, co, true, S.who) then  -- the quit key: close
    tabsMod.close(S)
    return 3
  elseif co == 28 then                                -- Enter: send
    doSend(S, tab)
    tab.scroll = 0
    return 3
  elseif co == 14 then                                -- Backspace
    local s = tab.input or ""
    tab.input = s:sub(1, tc.prevCol(s, #s + 1) - 1)
    M.drawInput(S, tab)
    return 0
  elseif co == 201 then                               -- PgUp: scrollback
    tab.scroll = (tab.scroll or 0) + math.max(1, S.H - 5)
    return 3
  elseif co == 209 then                               -- PgDn
    tab.scroll = math.max(0, (tab.scroll or 0) - math.max(1, S.H - 5))
    return 3
  elseif tc.typed(ch) then
    if tc.cells(tab.input or "") < 200 then
      tab.input = (tab.input or "") .. tc.typed(ch)
    end
    M.drawInput(S, tab)
    return 0
  end
  return 0
end

--- One line from a clipboard: as much of it as a message holds.
function M.paste(S, tab, text)
  tab.input = tc.slice((tab.input or "") .. text, 1, 200)
  M.drawInput(S, tab)
  return 0
end

--- Mouse scroll: scrollback.
function M.handleScroll(S, tab, ev)
  local dir = (ev.dir or 0) > 0 and 1 or -1
  local newScroll = math.max(0, (tab.scroll or 0) + dir * 2)
  if newScroll == tab.scroll then return 0 end
  tab.scroll = newScroll
  return 3
end

-- ── Intercom announcements in chat ──────────────────────────
-- The operator asked for announcements to "pop up in chat", and chat is the
-- right home for them: it is already the shell's running conversation log,
-- so an announcement reads as one more thing that was said. Urgent ones ALSO
-- raise a message box (panels/events.lua) — that is the interruption; this
-- is the record.
--
-- Pull-based, from the add-on's spool, so it works no matter which machine
-- or which seat received the announcement and needs no second listener. The
-- cursor is the spool's receive counter (intercom.since), which survives the
-- spool pruning its oldest entries.
local ANN_COLOR = { critical = "error", alert = "error",
                    warn = "warning", notice = "highlight", info = "dim" }

local function drainAnnouncements(S, tab)
  local okI, ic = pcall(require, "intercom")
  if not (okI and type(ic) == "table" and ic.since) then return false end
  local T = S.T
  -- First look: skip the backlog. Opening chat should not replay every
  -- announcement since boot — those are in `intercom log`.
  if tab._annSeen == nil then
    local okH, high = pcall(ic.highWater)
    tab._annSeen = (okH and high) or 0
    return false
  end
  local okS, list, high = pcall(ic.since, tab._annSeen)
  if not okS or type(list) ~= "table" then return false end
  if #list == 0 then return false end
  tab._annSeen = high
  for _, ann in ipairs(list) do
    M.addMessage(tab, "*** " .. ic.formatLine(ann),
      T[ANN_COLOR[ann.severity or "info"] or "dim"] or T.fg)
  end
  return true
end

--- Live: repaint when the listener marked us dirty while front, or when a
--- new announcement arrived while this tab was the one being looked at.
-- ── Group delivery: who answered ────────────────────────────
--- Seconds a group send waits for its members' MSG_ACKs before reporting.
M.ACK_WAIT = 4

--- Start waiting for the acknowledgements of one group send. `w` =
--- { group, sent = { {addr, seq, name}, ... }, total, deadline }. The
--- MSG_ACK listener is registered once per tab and dropped in onClose.
function M.watchAcks(S, tab, w)
  tab._acks = tab._acks or {}
  tab._acks[#tab._acks + 1] = w
  local NM = S.NM
  local protocol = NM and NM.getProtocol and NM.getProtocol()
  if tab._ackListenerId or not (protocol and NM.on) then return end
  tab._ackListenerId = NM.on(protocol.TYPE.MSG_ACK, function(packet, fromAddr)
    local ref = type(packet) == "table" and type(packet.payload) == "table"
      and packet.payload.ref or nil
    for _, pending in ipairs(tab._acks or {}) do
      for _, s in ipairs(pending.sent) do
        -- An ack without a ref is from a TOS older than this: take it as
        -- answering the newest thing we sent that machine.
        if s.addr == fromAddr and not s.got and (ref == nil or ref == s.seq) then
          s.got = true
          tab._dirty = true
        end
      end
    end
  end, true)
end

--- Report every group send whose members have all answered, or whose wait
--- is over. Returns true when it added lines.
function M.settleAcks(tab, now)
  if not tab._acks or #tab._acks == 0 then return false end
  local T, keep, said = tab._theme or {}, {}, false
  for _, w in ipairs(tab._acks) do
    local got, all = 0, true
    for _, s in ipairs(w.sent) do
      if s.got then got = got + 1 else all = false end
    end
    if all or now >= w.deadline then
      M.addMessage(tab, string.format("  @%s: delivered to %d of %d member(s)",
        w.group, got, w.total), (got == w.total) and T.highlight or T.warning)
      for _, s in ipairs(w.sent) do
        if not s.got then M.addMessage(tab, "  no answer from " .. s.name, T.dim) end
      end
      said = true
    else
      keep[#keep + 1] = w
    end
  end
  tab._acks = keep
  return said
end

function M.tick(S, tab)
  local newAnn = drainAnnouncements(S, tab)
  tab._theme = S.T
  local settled = M.settleAcks(tab, computer.uptime and computer.uptime() or 0)
  if tab._dirty or newAnn or settled then return 3 end
  return 0
end

return M
