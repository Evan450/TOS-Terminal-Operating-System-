-- SPDX-License-Identifier: GPL-3.0-or-later
-- Copyright (C) 2026 Discover! Interactive
-- ╔══════════════════════════════════════╗
-- ║  TOS Shell - Kiosk Mode              ║
-- ╚══════════════════════════════════════╝
-- A read-only / locked-down shell wrapper for public terminals. Only
-- pre-configured commands are accepted; everything else is refused
-- with a generic "not available in kiosk mode" message.
--
-- Config lives at /etc/kiosk.cfg (admin-writable). Schema:
--
--   {
--     -- list of commands the kiosk user can run, by name.
--     -- These resolve against the normal shell command table; the
--     -- kiosk dispatcher just gates the dispatch.
--     allowed = { "help", "ls", "cat", "date", "time" },
--
--     -- shown at the top of the kiosk shell every redraw.
--     banner  = "Welcome to the front-desk kiosk — type 'help' for options.",
--
--     -- optional canned "shortcuts": these appear as menu items, and
--     -- when selected (number key or label) the kiosk runs the
--     -- corresponding command line. Lets operators expose curated
--     -- workflows without teaching kiosk users to type commands.
--     menu = {
--       { label = "Show today's date", cmd = "date" },
--       { label = "Building map",      cmd = "cat /public/map.txt" },
--     },
--
--     -- idle timeout, after which the menu screen comes back (default 60s)
--     idleSeconds = 60,
--
--     -- optional: a command line to run when the kiosk opens, and again
--     -- each time it has been idle for idleSeconds. Its command must be in
--     -- `allowed`, like any other. For a machine whose job is one program,
--     -- a wall display for example.
--     start = "stock",
--   }
--
-- `allowed` may name an installed add-on's command as well as a built-in.
--
-- Activation: kiosk mode is triggered when the logged-in user is the
-- account named "kiosk". No such account ships: root makes it with
-- `useradd kiosk`, which gives it the USER tier. The `kiosk` command only
-- explains this.
--
-- Security posture:
--   * Kiosk runs under the calling user's session — the C8 session-
--     binding fixes still apply.
--   * The allowed list is consulted BEFORE the registry/dispatcher,
--     so even if a registry entry exists for a privileged command,
--     it won't run unless explicitly listed.
--   * No shell history is preserved across sessions; the kiosk user
--     has no home dir by default (uses /public as home).

local kiosk = {}

local DEFAULT_CFG = {
  allowed = { "help", "ls", "cat", "date", "time", "echo", "whoami", "logout" },
  banner  = "TOS Kiosk Mode",
  menu    = {},
  idleSeconds = 60,
}

local CONFIG_PATH = "/etc/kiosk.cfg"
local MAX_CFG_BYTES = 8192

-- ============================================================
-- Config loading
-- ============================================================

--! A config that is there and cannot be used fails closed. These returned the
--! defaults, and the defaults are wider than most configs: one missing brace in
--! a file allowing only `date` gave a guest `cat`, `ls` and the rest, silently.
--! Nothing here is allowed but Ctrl+D, and the log says why. A missing file is
--! different: it has restricted nothing, and the defaults are what it documents.
local function brokenConfig(why)
  local okL, log = pcall(require, "kernel.log")
  if okL then pcall(log.error, "kiosk", CONFIG_PATH .. ": " .. why) end
  return { allowed = {}, menu = {}, idleSeconds = DEFAULT_CFG.idleSeconds,
           banner = "This kiosk is out of order" }
end

local function loadConfig(securefs, session)
  local cfg = {}
  for k, v in pairs(DEFAULT_CFG) do cfg[k] = v end
  if not securefs or not securefs.exists(CONFIG_PATH, session) then
    return cfg
  end
  local raw = securefs.readFile(CONFIG_PATH, session)
  if not raw then return brokenConfig("cannot be read") end
  if #raw == 0 or #raw > MAX_CFG_BYTES then return brokenConfig("empty or too large") end
  local serialize = require("kernel.serialize")
  local ok, parsed = pcall(serialize.decode, raw, { maxBytes = MAX_CFG_BYTES })
  if not ok or type(parsed) ~= "table" then return brokenConfig("not a config table") end

  -- Validate fields.
  if parsed.allowed ~= nil and type(parsed.allowed) ~= "table" then
    return brokenConfig("`allowed` is not a list")
  end
  if type(parsed.allowed) == "table" then
    cfg.allowed = {}
    for _, name in ipairs(parsed.allowed) do
      if type(name) == "string" and name:match("^[%w_%-]+$") and #name <= 32 then
        cfg.allowed[#cfg.allowed + 1] = name
      end
    end
  end
  if type(parsed.banner) == "string" and #parsed.banner <= 200 then
    cfg.banner = parsed.banner
  end
  if type(parsed.menu) == "table" then
    cfg.menu = {}
    for _, item in ipairs(parsed.menu) do
      if type(item) == "table"
         and type(item.label) == "string" and #item.label <= 60
         and type(item.cmd) == "string"   and #item.cmd <= 200
         and not item.cmd:find("[\n\r]") then
        cfg.menu[#cfg.menu + 1] = { label = item.label, cmd = item.cmd }
      end
      if #cfg.menu >= 12 then break end  -- one screen of menu items
    end
  end
  if type(parsed.idleSeconds) == "number"
     and parsed.idleSeconds >= 10 and parsed.idleSeconds <= 3600 then
    cfg.idleSeconds = parsed.idleSeconds
  end
  if type(parsed.start) == "string" and parsed.start ~= "" and #parsed.start <= 200
     and not parsed.start:find("[\n\r]") then
    cfg.start = parsed.start
  end
  return cfg
end

-- ============================================================
-- Allowed-command check
-- ============================================================

local function makeAllowedLookup(list)
  local set = {}
  for _, name in ipairs(list) do set[name:lower()] = true end
  return set
end

-- ============================================================
-- Display rendering
-- ============================================================

local function clearScreen(display, T)
  display.clear(T.bg)
end

local function drawHeader(display, T, banner)
  local W = display.getSize()
  display.fill(1, 1, W, 1, " ", T.bar_fg or T.fg, T.bar_bg or T.bg)
  display.set(1, 1, " " .. banner:sub(1, W - 2), T.bar_fg or T.fg, T.bar_bg or T.bg)
end

local function drawMenu(display, T, menu, banner)
  clearScreen(display, T)
  drawHeader(display, T, banner)
  local row = 3
  display.set(2, row, "Available options:", T.title or T.fg, T.bg)
  row = row + 2
  for i, item in ipairs(menu) do
    display.set(2, row, string.format(" [%d] %s", i, item.label),
      T.fg, T.bg)
    row = row + 1
  end
  if #menu == 0 then
    display.set(2, row, "  (no menu items configured — use the prompt below)",
      T.dim or T.fg, T.bg)
    row = row + 1
  end
  row = row + 1
  display.set(2, row, "Type a command, or press a number for a menu item.",
    T.dim or T.fg, T.bg)
  display.set(2, row + 1, "Press Ctrl+D to log out.",
    T.dim or T.fg, T.bg)
  return row + 3  -- next free row, used by prompt
end

-- ============================================================
-- Public API
-- ============================================================

--- Run the kiosk shell. Returns when the user logs out.
function kiosk.run(kernel, token)
  local display = kernel.getDisplay and kernel.getDisplay() or kernel.D or _G._TOS.display
  local usersmod = _G._TOS.users
  local securefs = _G._TOS.securefs

  local session = usersmod.getSession(token)
  if not session then return end

  local cfg = loadConfig(securefs, session)
  local allowedSet = makeAllowedLookup(cfg.allowed)

  -- Lazy-load the regular command table so we can dispatch into it
  -- when an allowed command fires. The kiosk doesn't define its own
  -- implementations — it just gates which existing implementations
  -- are reachable.
  local commandsMod = require("shell.panels.commands")
  local helpers     = require("shell.panels.helpers")

  -- Build a minimal S/deps table that the regular command modules expect.
  -- The kiosk shell deliberately uses a TRIMMED set of helpers: no
  -- editor, no panels, no background tasks.
  local T = display.getTheme()
  local W, H = display.getSize()
  local kioskOutputs = {}  -- collected lines for current command
  local function outLine(line, color)
    kioskOutputs[#kioskOutputs + 1] = { tostring(line), color or T.fg }
  end

  local S = {
    K = kernel, U = usersmod,
    -- #SEC — use securefs (NOT the raw _G._TOS.fs). The command bodies
    -- call F.readFile/list directly; with the raw fs they bypassed every
    -- ACL, so a default-allowed `cat` let a GUEST kiosk user read
    -- /etc/users.dat, /etc/trust.dat, or any home dir. securefs resolves
    -- the seat's bound session (kiosk runs in a proc spawned with `token`)
    -- and enforces per-user permissions on every op.
    F = securefs or _G._TOS.fs,
    P = _G._TOS.process or _G._TOS.proc,
    D = display, T = T, W = W, H = H,
    SC = _G._TOS.config, NM = _G._TOS.net,
    -- st must be the TOKEN (helpers.sessionOf -> U.getSession(token)), not
    -- the session object — the rest of the command layer assumes a token.
    who = session.user, st = token,
    -- Paths are relative to the account's folder: there is no `cd` here
    -- unless the config allows it, and `ls` alone asks for this one.
    cwd = session.home or "/",
    browser = {},
    tier = session.tier, userTier = session.tier,
    cmdHistory = {}, lastOut = nil,
  }
  local deps = {
    --! The shells' own resolver. This had one of its own, which died on no
    --! path at all (`ls`) and knew neither `~` nor `..`. (test_kiosk_commands)
    rp = function(p) return helpers.resolvePath(S, p) end,
    -- Real ACL checks against the kiosk session (was: stubbed always-true,
    -- which combined with the raw fs to expose the whole disk).
    canRead   = function(path, o) return helpers.canAccess(S, path, "r", o) end,
    -- Kiosk is read-only regardless of the user's tier: deny writes
    -- outright (defence-in-depth on top of securefs).
    canWrite  = function(_, o)
      if o then o("Kiosk mode is read-only.", T.error or T.fg) end
      return false
    end,
    canAccess = function(path, mode, o)
      if mode == "w" then
        if o then o("Kiosk mode is read-only.", T.error or T.fg) end
        return false
      end
      return helpers.canAccess(S, path, mode, o)
    end,
    adminOnly = function() return false end,  -- no admin commands in kiosk
    rootOnly  = function() return false end,
    refreshBrowser = function() end,
    loadFiles = function() end,
    makeProgramEnv = function() return {} end,
  }
  local CTable = commandsMod.build(S, deps)

  local function refuse(name)
    outLine("Command not available in kiosk mode: " .. name, T.error or T.fg)
  end

  --- What this kiosk allows, one line each. The shell's own `help` is the
  --- whole reference, and nearly all of it is refused here.
  local function listAllowed()
    for _, name in ipairs(cfg.allowed) do
      local entry = commandsMod.entry and commandsMod.entry(name:lower())
      outLine(string.format("  %-12s %s", name, entry and entry.help or ""), T.fg)
    end
  end

  --- Run one command line. True when it was `logout`.
  local function runOne(line)
    kioskOutputs = {}
    local parts = {}
    if line:find("[\"'\\]") then
      -- Only a quoted line needs the shell's parser, which is a big file.
      parts = helpers.splitLine(line)
    else
      for w in line:gmatch("%S+") do parts[#parts + 1] = w end
    end
    if #parts == 0 then return end
    local name = parts[1]:lower()
    if not allowedSet[name] then return refuse(name) end
    if name == "help" then
      if not parts[2] then return listAllowed() end
      if not allowedSet[parts[2]:lower()] then return refuse(parts[2]) end
    end
    if name == "logout" then return true end   -- the built-in one leaves a shell that is not here
    local fn, addon = CTable[name], false
    --! The registry's tier for a command, which both other shells enforce at
    --! their one dispatch point (panels/executor.lua). This one calls the
    --! table directly, so listing a command was the same as granting it.
    --! (test_kiosk_input.lua)
    local meta = fn and commandsMod.entry and commandsMod.entry(name)
    local need = meta and tonumber(meta.tier) or 0
    if need > 0 and (helpers.liveTier and helpers.liveTier(S) or 0) < need then
      outLine("Permission denied: '" .. name .. "' needs "
        .. (helpers.tierName and helpers.tierName(need) or ("tier " .. need)), T.error or T.fg)
      return
    end
    if not fn and helpers.mayHavePackages and helpers.mayHavePackages() then
      -- An add-on's command, sandboxed as it is everywhere, as this session.
      local okP, pkgMod = pcall(require, "kernel.pkg")
      fn = okP and pkgMod and pkgMod.getCommand and pkgMod.getCommand(name, S.cwd) or nil
      addon = fn ~= nil
    end
    if not fn then
      outLine("Command unavailable.", T.warning or T.fg)
      return
    end
    local args = {}
    for i = 2, #parts do args[#args + 1] = parts[i] end
    -- What it says with `print` is output too (executor.lua, printTo).
    local me = addon and S.P and S.P.current and S.P.current() or nil
    if me then me.printTo = outLine end
    local ok, err = pcall(fn, args, outLine)
    if me then me.printTo = nil end
    if not ok and err == "interrupted" then outLine("^C", T.dim or T.fg)
    elseif not ok then outLine("Error: " .. tostring(err), T.error or T.fg) end
    -- An add-on draws straight on the GPU, so what this shell believes is on
    -- the screen no longer is (executor.lua does the same).
    if addon and display.invalidate then pcall(display.invalidate) end
  end

  -- ── Input loop ──────────────────────────────────────
  local computer = require("computer")
  local function wait()
    if S.P and S.P.nextInput then return S.P.nextInput(1) end   -- the rest of the machine goes on
    return computer.pullSignal(1)
  end
  local function logOut()
    if usersmod.logout then usersmod.logout(token) end
  end
  if cfg.start and runOne(cfg.start) then return logOut() end
  local buf = ""
  while true do
    local nextRow = drawMenu(display, T, cfg.menu, cfg.banner)

    -- Render any output lines from the previous command underneath the menu.
    -- What does not fit is a PgDn away, and says so.
    local rows, top = math.max(1, H - 2 - nextRow), 0
    local function drawOutput()
      display.fill(1, nextRow, W, rows + 1, " ", T.fg, T.bg)
      for i = 1, rows do
        local ln = kioskOutputs[top + i]
        if not ln then break end
        display.set(2, nextRow + i - 1, ln[1]:sub(1, W - 3), ln[2] or T.fg, T.bg)
      end
      if #kioskOutputs > rows then
        display.set(2, nextRow + rows, string.format("-- lines %d-%d of %d: PgDn, PgUp",
          top + 1, math.min(top + rows, #kioskOutputs), #kioskOutputs), T.dim or T.fg, T.bg)
      end
    end
    drawOutput()

    -- Prompt at the very bottom.
    local promptRow = H
    display.fill(1, promptRow, W, 1, " ", T.fg, T.bg)
    display.set(1, promptRow, "kiosk> ", T.prompt or T.fg, T.bg)

    local lastInputAt, again, shown = computer.uptime(), false, nil
    while true do
      if shown ~= buf then
        display.fill(8, promptRow, W - 8, 1, " ", T.fg, T.bg)
        display.set(8, promptRow, buf .. "_", T.fg, T.bg)
        shown = buf
      end
      local sig, _, char, code = wait()
      if sig == "tos_focus" then
        again = true        -- the monitor was over it: draw, and keep the line
        break
      elseif sig == "key_down" then
        lastInputAt = computer.uptime()
        if code == 28 then
          break  -- Enter — execute below
        elseif code == 14 then
          if #buf > 0 then buf = buf:sub(1, -2) end
        elseif char == 4 then
          return logOut()   -- Ctrl+D
        elseif (code == 209 or code == 201) and #kioskOutputs > rows then
          top = math.max(0, math.min(#kioskOutputs - rows, top + (code == 209 and rows or -rows)))
          drawOutput()
        elseif char and char >= 49 and char <= 57 and buf == "" and cfg.menu[char - 48] then
          -- Number key → menu item, on an empty line only. Anywhere else a
          -- digit is text: it used to be swallowed, so `cat map2.txt` read
          -- map.txt, and with a menu it threw the line away and ran the item.
          buf = cfg.menu[char - 48].cmd
          break
        elseif char and char >= 32 and char < 127 and #buf < 80 then
          buf = buf .. string.char(char)
        end
      elseif kernel.isForeground and not kernel.isForeground() then
        lastInputAt = computer.uptime()      -- the monitor is in front
      else
        -- Idle timeout: bounce back to menu when user wanders off.
        if computer.uptime() - lastInputAt > cfg.idleSeconds then
          buf = cfg.start or ""
          kioskOutputs = {}
          break
        end
      end
    end
    if not again then
      local line = buf
      buf = ""
      if #line > 0 and runOne(line) then return logOut() end
    end
  end
end

return kiosk
