-- SPDX-License-Identifier: GPL-3.0-or-later
-- Copyright (C) 2026 Discover! Interactive
-- ╔══════════════════════════════════════════════════════════╗
-- ║  TOS Shell - Commands subfile                            ║
-- ║  Auto-extracted from commands.lua during the v1.3 split  ║
-- ║  to bring per-file size under ~500 lines and enable      ║
-- ║  lazy-loading via the dispatcher.                        ║
-- ║                                                          ║
-- ║  Each subfile exports a single registration function     ║
-- ║  that adds its commands to the shared C table. The       ║
-- ║  dispatcher in commands.lua loads each subfile only on   ║
-- ║  first access to one of its commands.                    ║
-- ╚══════════════════════════════════════════════════════════╝

local computer   = require("computer")
local component  = require("component")
local helpers    = require("shell.panels.helpers")

-- Cooperative slice (#REV multi-seat freeze) for silent walk loops
-- (find/du don't print per entry, so the executor's o() chokepoint
-- can't slice them). Throttled inside kernel.process; no-op off-box.
local coopYield = function() end
do
  local okP, procMod = pcall(require, "kernel.process")
  if okP and procMod and procMod.yieldCooperative then
    coopYield = procMod.yieldCooperative
  end
end

-- Help text must not spell keys that the session doesn't use. The merged
-- Home surface gave F2 to the `view` action and moved tab cycling to
-- Tab; split mode kept the old pair. Ask, don't hardcode — a help screen
-- that lies about a key is worse than no help screen.
local function homeMod()
  local ok, m = pcall(require, "shell.panels.home")
  return (ok and m) or nil
end
local function cycleKeyLabel(S)
  local h = homeMod()
  return h and h.cycleKeyLabel(S) or "F2"
end
local function viewKeyHelp(S)
  local h = homeMod()
  if h and h.enabled(S) then
    return h.viewKeyLabel(S) .. "  Tiles / files "
  end
  return "F2  Next tab      "
end
--- "Copy Ctrl+Insert  Cut Shift+Delete / ^X  Paste Shift+Insert / ^V",
--- straight from the live bindings.
local function clipHelpLine(S)
  local h = homeMod()   -- only used for its `who`-free convenience
  local okK, keys = pcall(require, "shell.keys")
  if not (okK and keys) then return "Copy Ctrl+Insert  Cut ^X  Paste ^V" end
  local who = S and S.who or nil
  return "Copy " .. keys.label("copy", who)
    .. "  Cut " .. keys.label("cut", who)
    .. "  Paste " .. keys.label("paste", who)
end

--- The quit key's name for help text: "^Q", or what `keys set quit` made it.
local function quitKey(S)
  local okK, keys = pcall(require, "shell.keys")
  return (okK and keys and keys.quitHint) and keys.quitHint(S and S.who or nil) or "^Q"
end

local function cycleKeyHelp(S)
  local k = cycleKeyLabel(S)
  return k .. string.rep(" ", math.max(1, 12 - #k)) .. "Next tab   "
end

return function(C, S, deps)
  -- Stable references aliased as locals (avoids per-call S/deps lookup).
  local K, E, P, F, D, U = S.K, S.E, S.P, S.F, S.D, S.U
  local SC, NM, st        = S.SC, S.NM, S.st
  local T                 = S.T
  local tier              = S.tier
  local W, H              = S.W, S.H
  local rp                = deps.rp
  local openViewTab       = deps.openViewTab
  local openEditTab       = deps.openEditTab
  local refreshBrowser    = deps.refreshBrowser
  local canRead           = deps.canRead
  local canWrite          = deps.canWrite
  local canAccess         = deps.canAccess
  local rootOnly          = deps.rootOnly
  local adminOnly         = deps.adminOnly
  local makeProgramEnv    = deps.makeProgramEnv
  local fmtSz             = helpers.fmtSz
  local expandBuf         = function(buf) return helpers.expandBuf(S, buf) end
  local promptInput       = deps.promptInput

  C.help = function(args, o)
    local topic = args and args[1] and args[1]:lower()
    if topic == "cp" or topic == "copy" then
      o("cp [-f] <source...> <dest>", T.title)
      o("  Copy a file or folder, or several into a folder.", T.fg)
      o("  A file that is already there is left alone unless you add -f.", T.fg)
      o("  Paths starting with / are absolute; others are relative to cwd.", T.fg)
      o("  Examples:", T.dim)
      o("    cp a.txt b.txt docs", T.dim)
      o("    cp notes.txt /home/root/notes_bak.txt", T.dim)
      o("    cp /etc/cfg.conf /tmp/cfg.conf", T.dim)
      o("  Tip: Use F5 in the browser for clipboard-style copy.", T.highlight)
    elseif topic == "mv" then
      o("mv [-f] <source...> <dest>", T.title)
      o("  Move or rename a file or folder, or move several into a folder.", T.fg)
      o("  A file that is already there is left alone unless you add -f.", T.fg)
      o("  Examples:", T.dim)
      o("    mv old.txt new.txt           (rename in cwd)", T.dim)
      o("    mv /tmp/work.lua /root/      (move to dir)", T.dim)
    elseif topic == "cd" then
      o("cd [dir]", T.title)
      o("  Change directory. With no argument, goes to your home folder.", T.fg)
      o("  Special paths:  ..  (parent)   ~  (home)   -  (the one before)", T.fg)
    elseif topic == "find" then
      o("find [path] [-name pattern]", T.title)
      o("  Search a folder and the folders in it. * and ? stand for any letters;", T.fg)
      o("  a plain word finds every name with it in.", T.fg)
      o("  Examples:", T.dim)
      o("    find /tos -name *.lua", T.dim)
      o("    find /home", T.dim)
    elseif topic == "grep" then
      o("grep <pattern> <file>", T.title)
      o("  Search file lines for pattern (plain text, not regex).", T.fg)
      o("  Example:  grep function /tos/shell/init.lua", T.dim)
    elseif topic == "flash" then
      o("flash <file>", T.title)
      o("  Write a Lua file to the EEPROM (overwrites BIOS!).", T.fg)
      o("  Prompts for confirmation. Use to install a new BIOS.", T.fg)
      o("  Example:  flash /tos/bios.lua", T.dim)
    elseif topic == "edit" then
      o("edit <file>", T.title)
      o("  Open file in editor tab. Creates the file if it doesn't exist.", T.fg)
      o("  Keys:  Ctrl+S = save   Ctrl+Q = close tab   Ctrl+F = find", T.dim)
      o("  Ctrl+H = find/replace  Ctrl+Z = undo", T.dim)
      -- These used to read "Ctrl+C = copy line", which never worked: the
      -- kernel eats char 3 for the interrupt. Read the live bindings so
      -- this line cannot drift from what the editor listens for again.
      o("  Select: Shift+arrows.  " .. clipHelpLine(S), T.dim)
      o("  With nothing selected, copy/cut take the whole line.", T.dim)
      o("  Use " .. cycleKeyLabel(S) .. " to switch tabs, F4 to close.", T.dim)
    elseif topic == "run" then
      o("run <file> [args...]", T.title)
      o("  Execute a Lua file in the current environment.", T.fg)
      o("  Args are passed as a table in the second argument.", T.fg)
    elseif topic == "tape" then
      o("tape [subcommand]", T.title)
      o("  Data storage on Computronics tapes (requires module).", T.fg)
      o("  If the tape package is not installed, shows", T.fg)
      o("  instructions for installing it or building your own.", T.fg)
      o("", T.fg)
      o("  Subcommands (when module is active):", T.dim)
      o("    detect           List tape drives", T.dim)
      o("    info             Tape size, label, format", T.dim)
      o("    label [name]     Get/set tape label", T.dim)
      o("    store <path>     Archive file/dir to tape", T.dim)
      o("    restore [path]   Restore archive from tape", T.dim)
      o("    list             List archived entries", T.dim)
      o("    dump [off] [len] Hex dump of tape bytes", T.dim)
      o("    erase [full]     Quick or full wipe", T.dim)
      o("    raw read/write   Low-level byte I/O", T.dim)
    elseif topic == "net" then
      o("net [subcommand]", T.title)
      o("  Network management (requires modem or linked card).", T.fg)
      o("", T.fg)
      o("  Subcommands:", T.dim)
      o("    status              Show network status", T.dim)
      o("    discover / scan     Broadcast ping to find peers", T.dim)
      o("    peers / list        List known peers and trust levels", T.dim)
      o("    trust <addr> [full] Elevate peer to KNOWN or TRUSTED", T.dim)
      o("    block <addr>        Block a peer", T.dim)
      o("    send <addr> <msg>   Send message to trusted peer", T.dim)
      o("", T.fg)
      o("  Related: ping <addr>, hostname [name], chat", T.dim)
    elseif topic == "pkg" or topic == "mod" or topic == "module" or topic == "modules"
        or topic == "package" or topic == "packages" then
      o("pkg [subcommand]", T.title)
      o("  Package manager — install and manage add-ons. (Replaces the old", T.fg)
      o("  'mod'/module manager, retired in v1.3.1.)", T.fg)
      o("", T.fg)
      o("  Subcommands:", T.dim)
      o("    list                List installed packages", T.dim)
      o("    search              List packages on repos + mounted disks", T.dim)
      o("    info <name>         Show a package's details + status", T.dim)
      o("    install [name|dir]  By name (deps+hashes); a path installs a dir;", T.dim)
      o("                        no arg scans mounted disks and prompts", T.dim)
      o("    enable|disable <n>  Toggle an installed package (admin)", T.dim)
      o("    uninstall <name>    Remove a package (admin)", T.dim)
      o("    commands            List commands provided by packages", T.dim)
      o("    make-disk <mount>   Build an add-on disk from installed packages", T.dim)
      o("", T.fg)
      o("  Insert the Optional Utilities disk, then: pkg install", T.dim)
      o("  Shortcuts: 'install <name>' and 'uninstall <name>' work too.", T.dim)
    elseif topic == "monitor" or topic == "top" then
      o("monitor   (alias: top; also opened with Ctrl+T)", T.title)
      o("  The live System Monitor — one screen showing what TOS is doing.", T.fg)
      o("", T.fg)
      o("  Shows:", T.dim)
      o("    · Every process (kernel AND user), each explained, with owner,", T.dim)
      o("      state, CPU and seat — auto-refreshing.", T.dim)
      o("    · rc.d services and their status (admin).", T.dim)
      o("    · Memory and uptime vitals.", T.dim)
      o("", T.fg)
      o("  Runs as a full-screen tab: scrolls, never truncates, per-seat.", T.dim)
      o("", T.fg)
      o("  Keys:", T.dim)
      o("    up/down move   Enter switch-to   K kill   T suspend/resume (TSR)", T.dim)
      o("    Enter start-stop a service (admin)   R refresh   " .. quitKey(S) .. " close", T.dim)
    elseif topic == "cron" then
      o("cron [subcommand]", T.title)
      o("  Manage scheduled tasks.  (admin+)", T.fg)
      o("", T.fg)
      o("  Subcommands:", T.dim)
      o("    list                Show all cron jobs", T.dim)
      o("    add <name> <secs> <lua>  Schedule Lua (whole seconds;", T.dim)
      o("                        jobs are checked every 10 s)", T.dim)
      o("    rm <id>             Remove a cron job", T.dim)
    elseif topic == "service" then
      o("service [subcommand]", T.title)
      o("  Manage startup services.  (admin+)", T.fg)
      o("", T.fg)
      o("  Subcommands:", T.dim)
      o("    (none)              List all services and status", T.dim)
      o("    start <name>        Start it now and at every boot", T.dim)
      o("    stop <name>         Stop it until the next boot", T.dim)
      o("    restart <name>      Stop it and start it, to take up new settings", T.dim)
      o("    enable <name>       Start it at boot (not now)", T.dim)
      o("    disable <name>      Stop it, and not at boot", T.dim)
    elseif topic == "users" or topic == "useradd" or topic == "userdel" or topic == "usermod" then
      o("User Management  (admin/root)", T.title)
      o("  users                   List all user accounts", T.fg)
      o("  useradd <name>          Create a new user", T.fg)
      o("  userdel <name>          Delete a user", T.fg)
      o("  usermod <user> <action> Modify a user:", T.fg)
      o("    lock / unlock         Lock or unlock an account", T.dim)
      o("    admin / user          Set role to admin or user", T.dim)
      o("  whoami                  Show current user", T.fg)
      o("  passwd [user]           Change a password (others: admin)", T.fg)
    elseif topic == "disk" then
      o("disk [subcommand]", T.title)
      o("  Manage removable disks (floppies, HDDs).", T.fg)
      o("", T.fg)
      o("  Subcommands:", T.dim)
      o("    list                List removable disks", T.dim)
      o("    info <mount>        Show disk contents", T.dim)
      o("    install <mount>     Install module from disk (admin)", T.dim)
      o("    export <name> <mnt> Write module to disk    (admin)", T.dim)
      o("    eject <mount>       Unmount a disk", T.dim)
    elseif topic == "redstone" or topic == "rs" then
      o("redstone [subcommand]  (alias: rs)", T.title)
      o("  Control redstone I/O on all sides.", T.fg)
      o("", T.fg)
      o("  Subcommands:", T.dim)
      o("    (none)              Show redstone levels", T.dim)
      o("    set <side> <level>  Set output (0-15)", T.dim)
      o("    pulse <side> [dur]  Pulse output (default 0.5s)", T.dim)
    elseif topic == "robot" then
      o("robot <command>", T.title)
      o("  Control robot/drone movement and interaction.", T.fg)
      o("", T.fg)
      o("  Movement: forward, back, up, down, left, right", T.dim)
      o("  Actions:  swing, use, place, suck, drop, detect", T.dim)
      o("  Info:     name, energy, slot <n>", T.dim)
    elseif topic == "audio" or topic == "sound" or topic == "beep" then
      o("audio [subcommand]", T.title)
      o("  Control audio feedback (beeps and notifications).", T.fg)
      o("", T.fg)
      o("  Subcommands:", T.dim)
      o("    (none)              Show audio status", T.dim)
      o("    on                  Enable audio feedback", T.dim)
      o("    off                 Disable audio feedback", T.dim)
      o("    volume <0-100>      Set volume level (shorter/longer beeps)", T.dim)
      o("    test                Play all beep codes", T.dim)
      o("", T.fg)
      o("  Beep codes:", T.dim)
      o("    1 short high        Success / positive action", T.dim)
      o("    2 ascending         Login success / confirm", T.dim)
      o("    1 long low          Error / login failure", T.dim)
      o("    3 short low         Critical error / kernel panic", T.dim)
      o("    2 short             Warning / command not found", T.dim)
      o("    2-tone chime        Chat message received", T.dim)
      o("    2 descending        Shutdown / logout", T.dim)
      o("    3 ascending         Boot complete", T.dim)
    elseif topic and topic ~= "" then
      -- Registry-driven fallback: a focused help entry for ANY known command
      -- that doesn't have a bespoke page above — so EVERY command has its own
      -- help sub-menu (name, one-liner, minimum tier, group), not just the
      -- couple dozen with hand-written pages.
      local Cmds = require("shell.panels.commands")
      local entry = Cmds.entry and Cmds.entry(topic)
      if entry then
        local TIERS = { [0] = "guest", [1] = "user", [2] = "admin", [3] = "root" }
        o(topic, T.title)
        o("  " .. (entry.help or "(no description)"), T.fg)
        o("", T.fg)
        o(string.format("  Minimum tier: %s    Group: %s",
          TIERS[entry.tier or 0] or tostring(entry.tier), entry.category or "?"), T.dim)
        -- Only advertise `man <topic>` when that page actually exists —
        -- "…'man launcher' for the manual" followed by "No manual page
        -- for 'launcher'" was a dead-end referral loop.
        local tip = "  Tip: run '" .. topic .. "' with no args for usage"
        if F.exists("/usr/man/" .. topic .. ".man") then
          tip = tip .. "; 'man " .. topic .. "' for the manual."
        else
          tip = tip .. "."
        end
        o(tip, T.dim)
      else
        o("No such command: '" .. topic .. "'.  Type 'help' for the full list.", T.warning)
      end
    else
      -- Role-aware AND install-aware help: only show commands the user
      -- can access AND whose dependency is present on THIS machine.
      -- TIER: GUEST=0, USER=1, ADMIN=2, ROOT=3
      local Cmds = require("shell.panels.commands")
      local function avail(token) return Cmds.needMet and Cmds.needMet(token) end
      o("=== TOS Command Reference ===  (help <cmd> for detail)", T.title)
      o("", T.fg)
      o(" Navigation & Files", T.highlight)
      o("  cd [dir]              Change directory  (alone = home, - = back, .. = parent)", T.fg)
      o("  ls [path]             List directory  (dir = alias)", T.fg)
      o("  cat <file...>         View file contents  (type = alias)", T.fg)
      o("  more <file>           Open file in view tab", T.fg)
      if S.userTier >= 1 then -- USER+
      o("  mkdir [-p] <dir...>   Create directories", T.fg)
      o("  touch <file...>       Create empty files", T.fg)
      o("  cp <src...> <dst>     Copy files  (-f replaces one that is there)", T.fg)
      o("  mv <src...> <dst>     Move or rename files  (-f as for cp)", T.fg)
      o("  rm <path>             Delete file or directory", T.fg)
      end
      o("  find [path] [-name p] Recursive file search", T.fg)
      o("  grep <pat> <file>     Search file for text pattern", T.fg)
      o("  wc <file>             Show line / word / byte counts", T.fg)
      o("  df                    Show disk usage for all mounts", T.fg)
      o("  echo [text]           Print text to output", T.fg)
      o("", T.fg)
      o(" UI & Shortcuts", T.highlight)
      o("  F1  Help      " .. viewKeyHelp(S) .. "  F3  View file", T.fg)
      -- F5/F6 are FILE operations (mark a file, copy it here). Text
      -- copy/paste is a different verb on a different clipboard, and
      -- calling them both "Copy" in one list is how an operator learns
      -- the wrong one.
      o("  F4  Close tab F5  Copy file      F6  Move file", T.fg)
      o("  " .. cycleKeyHelp(S) .. " F9  Menu bar", T.fg)
      o("  F7  Mkdir     F8  Delete", T.fg)
      o("  Text: Shift+arrows select.  " .. clipHelpLine(S), T.fg)
      o("  F10 Quit      " .. quitKey(S) .. "  Cancel/Close   ^F  Find", T.fg)
      o("  Enter on file = context menu  |  ^T  System Monitor", T.dim)
      if S.userTier >= 1 then -- USER+ can mount
      o("", T.fg)
      o(" Devices", T.highlight)
      o("  lsdev                 List all connected peripherals", T.fg)
      o("  mount                 List mounted filesystems", T.fg)
      if S.userTier >= 2 then -- ADMIN+ can mount/umount
      o("  mount <dev> <path>    Mount a device at path", T.fg)
      o("  umount <path>         Unmount a device", T.fg)
      end
      end
      o("", T.fg)
      o(" System", T.highlight)
      o("  mem    Show memory usage", T.fg)
      o("  hw     List hardware components", T.fg)
      o("  ps     Show running processes  (snapshot)", T.fg)
      o("  monitor  Live System Monitor: processes/services/memory  (also ^T)", T.fg)
      o("  ver    TOS version info", T.fg)
      o("  about  Changelog and credits", T.fg)
      o("  uptime Show system uptime", T.fg)
      if S.userTier >= 1 then -- USER+
      -- srm is the front door; doctor is the runtime-health half of it. The
      -- curated list advertised `verify` but neither of these, so the two
      -- commands an operator actually reaches for first were invisible here.
      o("  srm    System Repair & Maintenance  (status/scan/repair/baseline)", T.fg)
      o("  doctor Runtime health: memory, disk, services, power, security", T.fg)
      end
      if S.userTier >= 2 then -- ADMIN+
      o("  log [N]       Show last N system log entries", T.fg)
      o("  verify Check all system files for integrity", T.fg)
      end
      if S.userTier >= 1 then -- USER+
      o("  run <file>    Execute a Lua file", T.fg)
      o("  bg <file>     Run a Lua file in a background tab", T.fg)
      o("  edit <file>   Open in editor tab  (^S save, " .. quitKey(S) .. " close)", T.fg)
      end
      if S.userTier >= 3 then -- ROOT
      o("  lua           Interactive Lua REPL  (exit to quit)", T.fg)
      o("  flash <file>  Flash EEPROM with Lua file  (!CAUTION)", T.fg)
      end
      o("  programs      List executables in /bin and /usr/bin", T.fg)
      o("  history       Show command history", T.fg)
      o("  date [fmt]    Show wall clock  (time = alias)", T.fg)
      o("  tree [path] [depth]  Visual recursive directory listing", T.fg)
      o("  theme [list|set|color|...]  Customize colors  (colors = alias)", T.fg)
      o("  tutorial      Replay the welcome walkthrough", T.fg)
      if S.userTier >= 1 and avail("swap") then
      o("  swap                Disk-swap status ('slow RAM' on /var/swap)", T.fg)
      end
      if S.userTier >= 1 then
      o("  optimize [power|buffer|swap]  Performance & power conservation", T.fg)
      end
      if S.userTier >= 2 then
      o("  bootsettings [..]   Edit boot profile/verbosity  (or DEL at boot)", T.fg)
      end
      o("", T.fg)
      o(" Session & Power", T.highlight)
      o("  whoami  passwd  logout", T.fg)
      if S.userTier >= 2 then -- ADMIN+
      o("  users                            List user accounts", T.fg)
      o("  reboot  shutdown", T.fg)
      end
      if S.userTier >= 3 then -- ROOT
      o("", T.fg)
      o(" Administration (root)", T.highlight)
      o("  useradd <user>                   Create a new user", T.fg)
      o("  userdel <user>                   Delete a user", T.fg)
      o("  usermod <user> lock|unlock|admin|user  Modify user", T.fg)
      o("  deploy <mount>                   Copy TOS to another disk", T.fg)
      end
      if S.userTier >= 2 then -- ADMIN+
      o("", T.fg)
      o(" Environment & Services", T.highlight)
      o("  env [KEY=VAL]   Show/set environment variables", T.fg)
      o("  service [start|stop|restart <n>]  Manage services", T.fg)
      o("  cron [list|add|rm]        Scheduled tasks", T.fg)
      end
      -- Install-aware: only list peripherals actually attached / installed.
      local hasRs, hasRobot = avail("component:redstone"), avail("component:robot")
      local hasInv, hasTape = avail("inventory"), avail("module:tape")
      if hasRs or hasRobot or hasInv or hasTape or S.userTier >= 2 then
      o("", T.fg)
      o(" Peripherals", T.highlight)
      if hasRs    then o("  redstone [set|pulse] Control redstone I/O  (rs = alias)", T.fg) end
      if hasRobot then o("  robot <cmd>          Robot/drone movement & interaction", T.fg) end
      if hasInv   then o("  inventory [side]     Inspect inventories  (inv = alias)", T.fg) end
      if hasTape  then o("  tape [subcmd]        Tape drive data storage (module)", T.fg) end
      if S.userTier >= 2 then -- ADMIN+
      o("  component <type> [method] [args]  Call any component", T.fg)
      end
      end
      if NM then
      o("", T.fg)
      o(" Network", T.highlight)
      o("  net  ping  hostname", T.fg)
      if S.userTier >= 1 then -- USER+
      o("  chat               Open chat with trusted peers", T.fg)
      end
      if S.userTier >= 2 then -- ADMIN+
      o("  hostname  config  battery  audio", T.fg)
      o("  rsh <addr> <cmd>   Run command on remote peer", T.fg)
      o("  scp <addr>:<path> <local>  Transfer file from peer", T.fg)
      o("  screen [list|next|N]  Manage multiple displays", T.fg)
      end
      end
      o("", T.fg)
      o(" Packages & Disks", T.highlight)
      o("  pkg list           List installed packages", T.fg)
      o("  pkg search         Show packages on repos + mounted disks", T.fg)
      if S.userTier >= 2 then -- ADMIN+
      o("  pkg install <name>         Install an add-on (deps + verify)", T.fg)
      o("  pkg enable|disable <name>  Toggle an installed package", T.fg)
      o("  pkg uninstall <name>       Remove a package", T.fg)
      o("  pkg install                Install from an inserted disk (no arg)", T.fg)
      end
      o("  disk [list]        List removable disks", T.fg)
      o("  disk info <mount>  Show disk contents", T.fg)
      if S.userTier >= 2 then -- ADMIN+
      o("  disk install <mount>          Install module from disk", T.fg)
      o("  disk export <name> <mount>    Write module to disk", T.fg)
      end
      o("  disk eject <mount> Unmount a disk", T.fg)
      if S.userTier >= 2 then -- ADMIN+
      o("", T.fg)
      o(" Compatibility", T.highlight)
      o("  compat             Show OpenOS compatibility status", T.fg)
      end
      o("", T.fg)
      o(" Pipes & Redirects", T.highlight)
      o("  cmd1 | cmd2        Pipe output of cmd1 into cmd2", T.fg)
      o("  cmd > file         Redirect output to file", T.fg)
      o("  cmd >> file        Append output to file", T.fg)
      o("  cmd1 && cmd2       Run cmd2 only if cmd1 succeeded", T.fg)
      o("  cmd1 || cmd2       Run cmd2 only if cmd1 failed", T.fg)
      o("", T.fg)
      o("Showing only what's installed here. 'man <topic>' for detail; MANUAL.md for the book.", T.dim)
    end
  end

  -- man — detailed manual pages (deeper than 'help', lighter than the external
  -- MANUAL.md book). Reads /usr/man/<topic>; opens it in a scrollable view tab
  -- under panels, or prints it in the CLI fallback. Depth: help < man < Manual.
  C.man = function(args, o)
    local MANDIR = "/usr/man"
    local topic = args and args[1]
    if not topic then
      o("Manual pages — usage: man <topic>", T.title)
      local pages = (F.isDirectory and F.isDirectory(MANDIR) and F.list(MANDIR)) or {}
      if type(pages) == "table" and #pages > 0 then
        table.sort(pages)
        for _, p in ipairs(pages) do
          local name = (p:gsub("/$", "")):gsub("%.man$", "")
          if name ~= "" then o("  " .. name, T.fg) end
        end
      else
        o("  (no manual pages installed under " .. MANDIR .. ")", T.dim)
      end
      o("Depth: help (quick) < man (detailed) < MANUAL.md (the full book)", T.dim)
      return
    end
    -- Sanitize: a man topic is a bare name, never a path (no traversal).
    topic = tostring(topic):gsub("[^%w_%-]", "")
    if topic == "" then o("man: invalid topic", T.error); return end
    local path = F.join(MANDIR, topic .. ".man")
    if not F.exists(path) then path = F.join(MANDIR, topic) end
    if not F.exists(path) then
      o("No manual page for '" .. topic .. "'.", T.error)
      o("Try 'help " .. topic .. "', or open MANUAL.md for the full book.", T.dim)
      return
    end
    local content = F.readFile(path)
    if not content then o("man: cannot read page", T.error); return end
    if openViewTab then
      local buf = {}
      for l in (content .. "\n"):gmatch("([^\n]*)\n") do
        local col = T.fg
        if l:match("^[A-Z][A-Z0-9 /%-]+$") then col = T.title    -- section header
        elseif l:match("^%s") then col = T.dim end                -- indented body
        buf[#buf + 1] = { l, col }
      end
      openViewTab(buf, "man " .. topic)
    else
      for l in (content .. "\n"):gmatch("([^\n]*)\n") do o(l, T.fg) end
    end
  end

  -- (v1.4.0 consolidation: `ver` folded into `about` — two commands
  -- reported the same fact. about carries the hardware one-liner now.)
  C.about = function(args, o)
    -- Pull the live identity rather than hard-coding it (this command went
    -- stale at v0.3.0 once; reading the real values keeps it honest).
    local tos = _G._TOS or {}
    local vendor, motto, tagline = "Strata Systems LLC", nil, "Terminal Operating System"
    local okL, logo = pcall(require, "kernel.logo")
    if okL and logo then
      vendor  = logo.VENDOR  or vendor
      motto   = logo.MOTTO
      tagline = logo.TAGLINE or tagline
    end
    o("TOS - " .. tagline, T.title)
    o("Version " .. (tos.version or "?") .. "  [" .. (tos.codename or "?") .. "]", T.highlight)
    -- Which tree: the commit the release was built from (see init.lua).
    o("Build " .. tostring(tos.build or "?") .. " (" .. tostring(tos.variant or "?") .. ")", T.dim)
    o("GPU T" .. tier .. " | " ..
      math.floor(computer.totalMemory() / 1024) .. "K RAM", T.dim)
    o(vendor .. "   -   GNU GPL v3.0", T.dim)
    if motto and motto ~= "" then o('"' .. motto .. '"', T.dim) end
    o("", T.fg)
    o("A secure, multi-seat terminal OS for OpenComputers:", T.fg)
    o("  - Sandboxed processes, role-based users, encrypted homes", T.fg)
    o("  - Tabbed file browser + editor, themeable panels UI", T.fg)
    o("  - Zero-trust networking: chat, mesh mail, clustering", T.fg)
    o("  - Package manager + Optional Utilities add-on disk", T.fg)
    o("  - Boot Settings (DEL at POST), swap, backups, OpenOS compat", T.fg)
    o("", T.fg)
    o("'help' lists commands · 'tutorial' walks you through it.", T.dim)
  end
  -- `ver` is a muscle-memory alias for `about` (registry entry in
  -- commands.lua maps the name so the lazy-loader knows it). Folded here
  -- in v1.4.0; the name kept advertising itself in help, so restore it.
  C.ver = C.about

  C.echo = function(args, o)
    o(table.concat(args, " "), T.fg)
  end

  -- notify — put a DOS-style dialog box in front of whoever is at the
  -- machine (every seat), instead of a line in the output area above the
  -- command prompt that they'll see only when they next look down.
  --
  -- This is the operator/scripting surface for kernel.notify: the same
  -- facility the Intercom's announcements ride. Useful on its own (page the
  -- other seat, have a long `bg` job announce that it finished), and it is
  -- how you check the mechanism works without needing a second machine and
  -- a tape drive.
  C.notify = function(args, o)
    local okN, nf = pcall(require, "kernel.notify")
    if not okN or not nf then o("notify unavailable", T.error); return end

    local style, title, rest = "info", nil, {}
    local skip
    for i = 1, #(args or {}) do
      local a = tostring(args[i])
      if i == skip then                                  -- consumed as a value
      elseif a:sub(1, 2) == "--" then
        local k, v = a:match("^%-%-([%w%-]+)=?(.*)$")
        if k == "style" or k == "title" then
          if v == "" and args[i + 1] and tostring(args[i + 1]):sub(1, 2) ~= "--" then
            v = tostring(args[i + 1]); skip = i + 1
          end
          if k == "style" then style = v else title = v end
        end
      else rest[#rest + 1] = a end
    end
    local message = table.concat(rest, " ")

    if message == "" then
      o("Usage: notify <message> [--style info|warn|danger|error] [--title T]", T.title)
      o("Puts a modal dialog box in front of every seat — the intrusive", T.dim)
      o("counterpart to 'echo', which only writes above the command line.", T.dim)
      o("", T.dim)
      o(string.format("Pending now: %d   (limits: %ds between boxes, %ds per source)",
        nf.depth(), nf.MIN_GAP, nf.MIN_SOURCE_GAP), T.dim)
      return
    end

    local id, why = nf.post({
      message = message, style = style, title = title,
      -- Stamped with the user, not just "shell": on a multi-seat box the
      -- operator being interrupted should see WHO interrupted them.
      from = "notify/" .. tostring(S.who or "?"),
    })
    if id then
      o("Raised on every seat (dialog #" .. id .. ").", T.highlight)
    else
      -- A refusal is normal and is the rate limiter doing its job — say so
      -- plainly rather than reporting it as a failure.
      o("Not raised: " .. tostring(why), T.warning)
      o("The message is in the log either way ('log' to see it).", T.dim)
    end
  end

  C.tutorial = function(args, o)
    local ok2, tut = helpers.requireRoomy(S, "shell.tutorial", "core")
    if not ok2 then o(helpers.loadFailure("tutorial", tut), T.error); return end
    -- --reset clears THIS account's marker, so the walkthrough is offered
    -- again at their next login. It is per-account now: resetting your own
    -- must not silently re-run it for everyone else on the machine, and the
    -- old code deleted the one shared file that did exactly that.
    if args[1] == "--reset" then
      local sess = (U and st and U.getSession) and U.getSession(st) or nil
      local mark = tut.markerFor and tut.markerFor(sess)
      if mark and F.exists(mark) then
        F.remove(mark)
        o("Tutorial reset — it will run again at your next login.", T.success or T.fg)
      elseif mark then
        o("Tutorial was not marked done for this account.", T.dim)
      else
        o("This account has no home to remember the tutorial in.", T.dim)
      end
    end
    tut.run({ D = D, F = F, U = U, st = st, W = W, H = H })
    deps.drawAll()
  end

  C.cls = function(args, o)
    D.fill(1, 1, W, H, " ", T.fg, T.bg)
    deps.drawAll()
  end
  C.clear = C.cls
  C.cd = function(args, o)
    local target, t = args[1] or helpers.homeOf(S), nil
    if target == ".." then
      t = S.cwd:match("^(.*)/[^/]+/?$") or "/"
      if t == "" then t = "/" end
    else
      if target == "-" then
        target = S.prevCwd
        if not target then o("No folder to go back to yet.", T.error); return end
      end
      t = rp(target):gsub("//+", "/")
      if t ~= "/" and t:sub(-1) == "/" then t = t:sub(1,-2) end
      if not F.isDirectory(t) then o("Not a directory: " .. target, T.error); return end
    end
    if args[1] == "-" then o(t, T.fg) end
    if t ~= S.cwd then S.prevCwd = S.cwd end
    S.cwd = t
    S.browser.path = S.cwd
    S.browser.sel  = 1
    S.browser.scroll = 0
    deps.loadFiles(S.browser)
  end

  --- One folder, or one file by name.
  local function lsOne(target, long, all, o)
    local p  = rp(target or S.cwd)
    if not canRead(p, o) then return end
    if F.exists and not F.exists(p) then o("no such file: " .. (target or p), T.error); return end
    local ok2, l
    if F.isDirectory(p) then ok2, l = pcall(F.list, p)
    else
      -- Listed as the one entry of its folder: the size asked for below is
      -- folder/name, and it was p/name for a file, which is nothing: 0B.
      ok2, l, all = true, { p:match("[^/]+$") }, true
      p = p:match("^(.*)/[^/]+$")
      if p == "" then p = "/" end
    end
    if not ok2 or not l then o("Cannot list: " .. p, T.error); return end
    local e, hidden = {}, 0
    local function add(n)
      if all or n:sub(1, 1) ~= "." then e[#e+1] = n else hidden = hidden + 1 end
    end
    if type(l) == "table" then for _, n in ipairs(l) do add(n) end
    elseif type(l) == "function" then for n in l do add(n) end end
    table.sort(e, function(a, b2)
      local ad, bd = a:sub(-1)=="/", b2:sub(-1)=="/"
      if ad ~= bd then return ad end return a < b2
    end)
    -- The long form adds when each entry last changed.
    local function modified(name)
      if not F.lastModified then return "-" end
      local okM, ms = pcall(F.lastModified, F.join(p, name))
      if not okM or type(ms) ~= "number" or ms <= 0 then return "-" end
      local okD, txt = pcall(os.date, "%Y-%m-%d %H:%M", math.floor(ms / 1000))
      return okD and txt or "-"
    end
    --! The Name column is as wide as the longest name, from 24 up to what
    --! the screen holds. It was a fixed 24 that cut every longer file name
    --! there, silently: /etc listed "component_caps.cfg.examp", a name
    --! nobody could type back. Only a name too long for the screen is cut
    --! now, and it ends in "~" to say so. (test_ls_flags.lua)
    local function shown(n)
      if n:sub(-1) == "/" then return "[" .. n:sub(1, -2) .. "]" end
      return n
    end
    local widest = 24
    for _, n in ipairs(e) do widest = math.max(widest, #shown(n)) end
    local room = (tonumber(S.W) or 80) - 11 - (long and 18 or 0)
    local nameW = math.max(24, math.min(widest, room))
    local function fit(s)
      if #s <= nameW then return s end
      local cut = nameW - 1
      -- never split a UTF-8 character
      while cut > 0 and (s:byte(cut + 1) or 0) >= 0x80 and (s:byte(cut + 1) or 0) < 0xC0 do
        cut = cut - 1
      end
      return s:sub(1, cut) .. "~"
    end
    local row = " %-" .. nameW .. "s %8s"
    if long then
      o(string.format(row .. "  %s", "Name", "Size", "Modified"), T.title)
      o(string.rep("-", nameW + 28), T.border)
    else
      o(string.format(row, "Name", "Size"), T.title)
      o(string.rep("-", nameW + 10), T.border)
    end
    for _, n in ipairs(e) do
      local line, col
      if n:sub(-1) == "/" then
        line = string.format(row, fit(shown(n)), "<DIR>")
        col = T.dir or T.highlight
      else
        local sz = F.size(F.join(p, n))
        col = T.fg
        if n:match("%.lua$") then col = T.file_lua or T.file_exec or T.highlight
        elseif n:match("%.cfg$") or n:match("%.conf$") then col = T.file_cfg or T.warning
        elseif n:match("%.log$") then col = T.file_log or T.dim end
        line = string.format(row, fit(n), fmtSz(sz))
      end
      if long then line = line .. "  " .. modified(n) end
      o(line, col)
    end
    local count = #e .. (#e == 1 and " item" or " items")
    if hidden > 0 then
      o(count .. " (" .. hidden .. " hidden: ls -a shows them)", T.dim)
    else
      o(count, T.dim)
    end
  end
  C.ls = function(args, o)
    -- `ls [-l|-a] [dir]`, as the manual has always said. The flags were
    -- never parsed: `-l` became the PATH and listed "0 items" -- which
    -- broke the manual's own `alias ll ls -l` -- a missing directory
    -- listed as empty, and nothing was ever hidden for -a to show.
    -- (test_ls_flags.lua)
    local long, all, targets = false, false, {}
    for _, a in ipairs(args) do
      if a:sub(1, 1) == "-" and #a > 1 then
        for ch in a:sub(2):gmatch(".") do
          if ch == "l" then long = true
          elseif ch == "a" then all = true
          else o("Usage: ls [-l|-a] [dir]", T.dim); return end
        end
      else targets[#targets + 1] = a end
    end
    if #targets < 2 then lsOne(targets[1], long, all, o); return end
    for _, t in ipairs(targets) do
      if F.isDirectory(rp(t)) then o(t .. ":", T.title) end
      lsOne(t, long, all, o)
    end
  end
  C.dir = C.ls

  --! cat, mkdir and touch handle EVERY path given, each on its own terms,
  --! as rm does: a refusal on one says so and moves to the next. All three
  --! took args[1] and ignored the rest -- `touch a b c` made a and said
  --! "Touched: a", and `cat a b` printed a alone. (test_multi_path_cmds.lua)

  -- Streamed, with a memory floor (#MEM — see helpers.readLinesCapped).
  -- Returns false when memory ran short, so a later file is not started.
  local function catOne(arg, o)
    local p = rp(arg)
    if not canRead(p, o) then return true end
    local ok, shown, stopped = helpers.readLinesCapped(F, p, function(l) o(l, T.fg) end)
    if not ok then o("Cannot read: " .. arg, T.error)
    elseif stopped then o(string.format(helpers.VIEW_STOPPED, shown), T.warning); return false end
    return true
  end
  C.cat = function(args, o)
    if not args[1] then o("Usage: cat <file...>", T.dim); return end
    for _, a in ipairs(args) do
      if not catOne(a, o) then break end
    end
  end
  C.type = C.cat

  C.more = function(args, o)
    if not args[1] then o("Usage: more <file>", T.dim); return end
    local path = rp(args[1])
    if not canRead(path, o) then return end
    local buf = { { " " .. path, T.title } }
    local ok, shown, stopped = helpers.readLinesCapped(F, path, function(l) buf[#buf + 1] = { l, T.fg } end)
    if not ok then o("Cannot read: " .. args[1], T.error); return end
    if stopped then buf[#buf + 1] = { string.format(helpers.VIEW_STOPPED, shown), T.warning } end
    openViewTab(buf, args[1]:match("[^/]+$") or args[1])
  end

  local function mkdirOne(arg, parents, o)
    local p      = rp(arg)
    local parent = p:match("^(.*)/[^/]+/?$") or "/"
    if not canWrite(parent, o) then return false end
    -- fs.makeDirectory always makes the missing parents, so -p only
    -- changes what an existing directory means: fine, not a failure.
    if F.isDirectory and F.isDirectory(p) then
      if not parents then o("Already exists: " .. arg, T.warning) end
      return false
    end
    --! Surface the REASON. securefs returns a full explanation --
    --! which guard refused, why, and how root lifts it -- and this threw
    --! it away and printed "Failed", sending the operator to the kernel
    --! log to find out what happened.
    local okMk, errMk = F.makeDirectory(p)
    if okMk then
      o("Created: " .. arg, T.highlight)
      return true
    end
    o(tostring(errMk or "Could not create " .. arg), T.error)
    return false
  end
  C.mkdir = function(args, o)
    -- -p / --parents is OpenOS's spelling; it used to become a directory
    -- literally named "-p".
    local usage = "Usage: mkdir [-p] <dir...>"
    local opts, paths = helpers.getopt(args, { ["-p"] = "parents", ["--parents"] = "parents" },
      o, T, usage)
    if not opts then return end
    if not paths[1] then o(usage, T.dim); return end
    local made = false
    for _, a in ipairs(paths) do made = mkdirOne(a, opts.parents, o) or made end
    if made then refreshBrowser() end
  end

  local function touchOne(arg, o)
    local p = rp(arg)
    if F.isDirectory(p) then o("Is a directory: " .. arg, T.dim); return false end
    if not canWrite(p, o) then return false end
    if not F.exists(p) then
      local okW, errW = F.writeFile(p, "")
      if not okW then o(tostring(errW or "Could not create " .. arg), T.error); return false end
    end
    o("Touched: " .. arg, T.highlight)
    return true
  end
  C.touch = function(args, o)
    if not args[1] then o("Usage: touch <file...>", T.dim); return end
    local any = false
    for _, a in ipairs(args) do any = touchOne(a, o) or any end
    if any then refreshBrowser() end
  end

  -- Disk compression (data-card deflate/inflate). Writes a self-describing
  -- .tcz container; only actually compresses when a data card is present
  -- (otherwise it tells you, rather than storing something that saves nothing).
  local function parseKeep(args, o)
    local opts, files = helpers.getopt(args, { ["-k"] = "keep", ["--keep"] = "keep" }, o, T)
    if not opts then return nil end
    return opts.keep, files
  end

  C.compress = function(args, o)
    local keep, files = parseKeep(args, o)
    if not files then return end
    if not files[1] then o("Usage: compress <file> [out]   (-k keeps original)", T.dim); return end
    local cz = K.getCompress and K.getCompress()
    if not cz or not cz.available() then
      o("Compression needs a data card (none detected).", T.error); return
    end
    local src = rp(files[1])
    if not canRead(src, o) then return end
    if not F.exists(src) or (F.isDirectory and F.isDirectory(src)) then
      o("Not a file: " .. files[1], T.error); return
    end
    local data = F.readFile(src)
    if not data then o("Read failed", T.error); return end
    local out = files[2] and rp(files[2]) or (src .. ".tcz")
    if not canWrite(out, o) then return end
    local blob, method, orig, packed = cz.pack(data)
    if not blob then o("Compress failed", T.error); return end
    if not F.writeFile(out, blob) then o("Write failed", T.error); return end
    if not keep and out ~= src then pcall(F.remove, src) end
    refreshBrowser()
    local pct = (orig > 0) and math.floor((orig - packed) * 100 / orig) or 0
    -- The container has a header, so a tiny file comes out bigger.
    local change = packed < orig and (pct .. "% smaller") or "no smaller"
    o(string.format("%s -> %s  (%s: %s -> %s)",
      files[1], (out:gsub("^.*/", "")), change, fmtSz(orig), fmtSz(packed)),
      method == "deflate" and T.highlight or T.warning)
    if method == "stored" then
      o("(stored uncompressed — data didn't shrink)", T.dim)
    end
  end

  C.decompress = function(args, o)
    local keep, files = parseKeep(args, o)
    if not files then return end
    if not files[1] then o("Usage: decompress <file.tcz> [out]   (-k keeps original)", T.dim); return end
    local src = rp(files[1])
    if not canRead(src, o) then return end
    if not F.exists(src) then o("No such file: " .. files[1], T.error); return end
    local blob = F.readFile(src)
    if not blob then o("Read failed", T.error); return end
    local cz = K.getCompress and K.getCompress()
    if not cz then o("Compression module unavailable", T.error); return end
    if not cz.isPacked(blob) then o("Not a .tcz container: " .. files[1], T.error); return end
    local data, err = cz.unpack(blob)
    if not data then o("Decompress failed: " .. tostring(err), T.error); return end
    local out
    if files[2] then out = rp(files[2])
    elseif src:sub(-4) == ".tcz" then out = src:sub(1, -5)
    else out = src .. ".out" end
    if not canWrite(out, o) then return end
    if not F.writeFile(out, data) then o("Write failed", T.error); return end
    if not keep and out ~= src then pcall(F.remove, src) end
    refreshBrowser()
    o(string.format("%s -> %s  (%s restored)",
      files[1], (out:gsub("^.*/", "")), fmtSz(#data)), T.highlight)
  end

  -- One path's worth of `rm`. Every `return` below skips THIS path only;
  -- C.rm runs it once per path it was given.
  local function removeOne(target, recursive, hard, o)
    local p = rp(target)
    if p == "/" then o("Cannot remove root", T.error); return end

    --! Ask securefs FIRST. The -r guard below used to run before it, so
    --! `rm /tos/x` was told to add -r, and `rm -r /tos/x` then met
    --! securefs's protected-path refusal: a different error with a
    --! different fix (`protect off`), after advice that could not help.
    --! securefs's verdict comes first now, in securefs's own words.
    --! (test_rm_system_guard.lua)
    local secfs = _G._TOS and _G._TOS.securefs
    if secfs and type(secfs.removeRefusal) == "function" then
      local why = secfs.removeRefusal(p, helpers.sessionOf(S))
      if why then o(tostring(why), T.error); return end
    end

    -- #SEC — Guard against accidental deletion of system paths from a
    -- user shell. It is reached only where securefs WOULD allow the
    -- delete (root has lifted protection), and there an admin/root
    -- session could wipe the OS with one typo, so -r is the typed
    -- confirmation. (The shell expands no wildcards, so "typed out" is
    -- the only way a path arrives.)
    local systemGuards = {
      "^/$", "^/init%.lua$", "^/bios%.lua$",
      "^/tos$", "^/tos/", "^/etc$", "^/etc/",
      "^/boot$", "^/boot/",
    }
    for _, pat in ipairs(systemGuards) do
      if p:match(pat) and not recursive then
        o("Refusing to remove a system path without -r: " .. p
          .. "  [E-303 ERR_RM_SYSTEM_PATH]", T.error)
        o("Protection is off, so this would really delete it. Add -r to confirm.", T.dim)
        return
      end
    end

    if not canWrite(p, o) then return end

    -- Said here, because the trash would otherwise refuse it and the
    -- refusal goes on to say "It is still there".
    if F.exists and not F.exists(p) then
      o("No such file: " .. target, T.error)
      return
    end

    -- Non-empty directories need -r so `rm /home/user/project` doesn't
    -- silently wipe a whole tree when the user meant a single file.
    if F.isDirectory and F.isDirectory(p) then
      if not recursive then
        o("Cannot remove directory without -r: " .. p .. "  [E-302 ERR_NEEDS_RECURSIVE]", T.error)
        return
      end
      local items = F.list and F.list(p)
      if items and #items > 0 then
        o("Removing " .. #items .. " item(s) under " .. p .. "...", T.dim)
      end
    end

    -- FEAT-1 — soft delete via the trash module when available, unless
    -- the operator explicitly opted for --hard. Failures fall through
    -- to a hard delete (e.g. guest sessions have no trash dir; in that
    -- case the operator's `rm` IS the irreversible action they
    -- typed). System paths under /tos /etc /var also skip the trash so
    -- we don't leak system files into a user's home trash.
    --! WHY THE TRASH WAS SKIPPED IS NOT A DETAIL TO DROP.
    --!
    --! Operator report, real emulator: "the trash seems to be broken (or,
    --! if something's too large to put into the trash, it doesn't say
    --! so)." Both halves were true here. trash.put returns (false,
    --! reason) -- "file too large for trash (N > M)" among them -- and
    --! this captured `err2` and never used it. The delete then fell
    --! through to a HARD delete and printed a cheerful "Removed: x", so a
    --! file the operator expected to be recoverable was gone, and the one
    --! sentence explaining why was computed and thrown away.
    --!
    --! Falling through is right for a session that HAS no trash (a guest;
    --! their `rm` is the irreversible thing they typed, which is what the
    --! old comment meant). It is wrong when the trash exists and refused:
    --! that is a recoverable delete silently becoming an unrecoverable
    --! one. Those now refuse and name `--hard`, which is the operator's
    --! to type. (test_rm_trash_report.lua)
    local trashOk = false
    local systemSkip = p:match("^/tos") or p:match("^/etc") or p:match("^/var") or p:match("^/usr")
    if not hard and not systemSkip then
      local okT, trashMod = pcall(require, "kernel.trash")
      if okT and trashMod and trashMod.put then
        local sess = helpers.sessionOf(S)  -- #SEC CR-9 — seat-bound principal
        local ok2, err2 = trashMod.put(p, sess)
        --! Look, rather than believe it: a locked floppy, or a folder under
        --! an overlay, stays where it was. (test_rm_still_there.lua)
        if ok2 and F.exists(p) then
          refreshBrowser()
          o("Not removed: " .. target .. " is still there, because its disk would not let it go. "
            .. "A copy is in the trash.", T.error)
          return
        elseif ok2 then
          trashOk = true
          o("Trashed: " .. target .. " (use 'trash restore "
            .. helpers.quoteWord(target:match("[^/]+$") or target) .. "' to undo)", T.highlight)
        else
          local why = tostring(err2 or "unknown reason")
          if why:find("no trash", 1, true) then
            -- No trash for this principal at all: the delete IS the
            -- irreversible action they asked for. Say so and continue.
            o("No trash for this session — deleting " .. target .. " outright.", T.warning)
          else
            o("Not trashed: " .. why .. "  [E-304 ERR_TRASH_REFUSED]", T.error)
            o("It is still there. Delete it for good with:  rm " ..
              (recursive and "-r " or "") .. "--hard " .. helpers.quoteWord(target), T.dim)
            return
          end
        end
      end
    end

    if not trashOk then
      local okRm, errRm = F.remove(p)
      if okRm and F.exists(p) then
        refreshBrowser()
        o("Not removed: " .. target .. " is still there, because its disk would not let it go.", T.error)
      elseif okRm then
        refreshBrowser()
        o("Removed: " .. target, T.highlight)
      else o(tostring(errRm or "Could not remove " .. target), T.error) end
    else
      refreshBrowser()
    end
  end

  C.rm = function(args, o)
    -- Flag parsing: every non-flag arg is a path. -r / -rf allow
    -- recursive delete of directories; without it, rm refuses to touch
    -- a non-empty directory so `rm /etc` doesn't nuke /etc in one go.
    -- --hard skips the trash (FEAT-1) and unlinks immediately.
    local usage = "Usage: rm [-r] [--hard] <path...>"
    local opts, targets = helpers.getopt(args, {
      ["-r"] = "recursive", ["-rf"] = "recursive", ["-R"] = "recursive",
      ["--hard"] = "hard", ["-H"] = "hard" }, o, T, usage)
    if not opts then return end
    local recursive, hard = opts.recursive or false, opts.hard or false
    if #targets == 0 then o(usage, T.dim); return end
    --! Every path given is removed, each on its own terms: a guard or a
    --! trash refusal on one says so and moves to the next. This took
    --! targets[1] and dropped the rest without a word -- `rm a b c` said
    --! "Removed: a" and left b and c where they were. (test_rm_targets.lua)
    for _, target in ipairs(targets) do removeOne(target, recursive, hard, o) end
  end

  -- FEAT-1 — trash management.
  C.trash = function(args, o)
    local okT, trashMod = pcall(require, "kernel.trash")
    if not okT or not trashMod then o("Trash unavailable", T.error); return end
    local sub = args[1] or "list"
    local sess = helpers.sessionOf(S)  -- #SEC CR-9 — seat-bound principal
    if sub == "list" or sub == "ls" then
      local items = trashMod.list(sess)
      if #items == 0 then o("Trash is empty.", T.dim); return end
      o(string.format(" %-20s %-8s %s", "name", "size", "origin"), T.title)
      for _, it in ipairs(items) do
        o(string.format(" %-20s %-8d %s",
          it.name:sub(1, 20), it.size, it.origin), T.fg)
      end
      local u = trashMod.usage(sess)
      if u then
        o(string.format(" %d/%d items, %d/%d bytes used",
          u.count, u.max_count, u.bytes, u.max_bytes), T.dim)
      end
    elseif sub == "empty" then
      local ok2, n = trashMod.empty(sess)
      if ok2 then o("Emptied " .. tostring(n) .. (n == 1 and " item." or " items."), T.highlight)
      else o(tostring(n or "empty failed"), T.error) end
    elseif sub == "restore" then
      -- (v1.4.0 consolidation: was the standalone `restore` command —
      -- trash and restore are one feature.)
      if not args[2] then o("Usage: trash restore <name> [dest] [--force]", T.dim); return end
      local force, dest = false, nil
      for i = 3, #args do
        if args[i] == "--force" or args[i] == "-f" then force = true
        else dest = args[i] end
      end
      -- As in cp and mv: a short name is one here, and a folder is put into.
      dest = dest and rp(dest)
      if dest and F.isDirectory(dest) then
        dest = F.join(dest, args[2]:match("[^/]+$") or args[2])
      end
      local ok2, where = trashMod.restore(args[2],
        { session = sess, dest = dest, force = force })
      if ok2 then
        refreshBrowser()
        o("Restored to " .. tostring(where), T.highlight)
      else
        o(tostring(where or "restore failed"), T.error)
      end
    else
      o("Usage: trash [list|empty|restore <name> [dest] [--force]]", T.dim)
    end
  end

  -- FEAT-11 — `vault` command: standalone encryption for files
  -- (anywhere on the filesystem, including /mnt/<floppy>/...) and
  -- tapes. The kernel.vault module owns the wire format; this command
  -- is just the user-facing entry point that the tape module's
  -- legacy `tape encrypt` subcommands now defer to.
  --
  -- Subcommands:
  --   vault encrypt <src> <dst> <passphrase>     encrypt file
  --   vault decrypt <src> <dst> <passphrase>     decrypt file
  --   vault encrypt-in-place <file> <passphrase> encrypt file (overwrites)
  --   vault decrypt-in-place <file> <passphrase> decrypt file (overwrites)
  --   vault info <file>                          inspect blob (no decrypt)
  --   vault tape encrypt <passphrase>            encrypt current tape archive
  --   vault tape decrypt <passphrase>            decrypt current tape archive
  C.vault = function(args, o)
    local okV, vmod = helpers.requireRoomy(S, "kernel.vault", "core")
    if not okV or not vmod then o(helpers.loadFailure("vault", vmod), T.error); return end
    local sub = args[1]

    -- Resolve the calling session for ACL-aware reads/writes.
    local sess = helpers.sessionOf(S)  -- #SEC CR-9 — seat-bound principal
    local secfs = _G._TOS and _G._TOS.securefs

    -- #SEC M-8 — fail CLOSED. The old fallbacks dropped to the raw fs
    -- (F.readFile/F.writeFile), which performs NO ACL check, whenever
    -- securefs was absent — so on a degraded boot `vault` could read/write
    -- any path regardless of the caller's tier. Without securefs there is
    -- no enforcement authority, so we refuse rather than bypass it.
    local function readBytes(path)
      if secfs and secfs.readFile then return secfs.readFile(path, sess) end
      return nil, "securefs unavailable (refusing unchecked read)"
    end
    local function writeBytes(path, data)
      if secfs and secfs.writeFile then return secfs.writeFile(path, data, sess) end
      return false, "securefs unavailable (refusing unchecked write)"
    end

    --! A passphrase typed as an argument stays in this seat's command
    --! history (`history`, the up arrow) -- the finding closed for tape-auth
    --! and `pkg trust key`. Leave it off, or give "-", and it is asked for
    --! without echo: twice when it is being SET (encrypting), because a
    --! typo nobody saw would lock the data for good. A typed one still works
    --! for scripts, and says what it costs. (test_vault_prompt.lua)
    local function passphraseFor(given, setting)
      if given ~= nil and given ~= "-" then
        o("Note: a typed passphrase stays in this seat's command history;", T.dim)
        o("leave it off, or use -, to be asked for it instead.", T.dim)
        return given
      end
      if not promptInput then
        o("Cannot ask for a passphrase here: give it as the last argument.", T.error)
        return nil
      end
      local a = promptInput("Passphrase: ", 256, true)
      if not a or a == "" then o("Cancelled.", T.dim); return nil end
      if setting then
        local b = promptInput("Again, to confirm: ", 256, true)
        if b ~= a then
          o(b and "The two did not match; nothing was changed." or "Cancelled.", T.error)
          return nil
        end
      end
      return a
    end

    -- Without a Tier 2 data card this is XOR. Asking for encryption and
    -- getting that has to be said, not left to three letters.
    local function warnWeak(info)
      if tostring(info and info.algo) ~= "xor" then return end
      o("No Tier 2 data card here, so this is only scrambled: it hides the", T.warning)
      o("contents from a glance, not from anyone who tries.", T.warning)
    end

    if sub == "encrypt" or sub == "decrypt" then
      local src, dst = args[2], args[3]
      if not src or not dst then
        o("Usage: vault " .. sub .. " <src> <dst> [passphrase | -]", T.dim); return
      end
      local data = readBytes(rp(src))
      if not data then o("Cannot read: " .. src, T.error); return end
      if sub == "decrypt" and not vmod.isEncrypted(data) then
        o("Source is not a TOS vault blob.", T.warning); return
      end
      local passphrase = passphraseFor(args[4], sub == "encrypt")
      if not passphrase then return end
      local out, info
      if sub == "encrypt" then
        out, info = vmod.encrypt(data, passphrase)
      else
        out, info = vmod.decrypt(data, passphrase)
      end
      if not out then o("Failed: " .. tostring(info), T.error); return end
      local wOk, wErr = writeBytes(rp(dst), out)
      if not wOk then o("Write failed: " .. tostring(wErr), T.error); return end
      o(string.format("%s %d -> %d bytes (algo=%s)",
        sub == "encrypt" and "Encrypted" or "Decrypted",
        #data, #out, tostring(info.algo)), T.highlight)
      if sub == "encrypt" then warnWeak(info) end

    elseif sub == "encrypt-in-place" or sub == "decrypt-in-place" then
      local file = args[2]
      if not file then
        o("Usage: vault " .. sub .. " <file> [passphrase | -]", T.dim); return
      end
      local path = rp(file)
      local data = readBytes(path)
      if not data then o("Cannot read: " .. file, T.error); return end
      local encrypting = sub:sub(1, 7) == "encrypt"
      if encrypting and vmod.isEncrypted(data) then
        o("Already encrypted — refusing to double-encrypt.", T.warning); return
      elseif not encrypting and not vmod.isEncrypted(data) then
        o("Not a vault blob — nothing to decrypt.", T.warning); return
      end
      local passphrase = passphraseFor(args[3], encrypting)
      if not passphrase then return end
      local out, info
      if encrypting then
        out, info = vmod.encrypt(data, passphrase)
      else
        out, info = vmod.decrypt(data, passphrase)
      end
      if not out then o("Failed: " .. tostring(info), T.error); return end
      --! IN PLACE WITHOUT A WINDOW TO LOSE THE FILE. writeFile opens with
      --! truncation, so a write that ran out of room left neither the old
      --! file nor a whole new one, and the plaintext lived only in this
      --! command's memory. Encrypting grows a file by ~130 bytes: on a disk
      --! with less free than that, the file was destroyed. Now, with room
      --! for a whole second copy, the write is atomic (temp, then rename);
      --! with room only once the old file is gone, it is in place as before
      --! (truncation frees the old bytes first, so that cannot run short);
      --! with neither, nothing is touched. (test_vault_in_place.lua)
      local free = secfs and secfs.spaceFree and tonumber((secfs.spaceFree(path)))
      local wOk, wErr
      if free and free >= #out + 1024 and secfs.writeFileAtomic then
        wOk, wErr = secfs.writeFileAtomic(path, out, sess)
      elseif free and free + #data < #out then
        o(string.format("Not enough room to write it back: %d bytes short. Nothing was changed.",
          #out - free - #data), T.error)
        return
      else
        wOk, wErr = writeBytes(path, out)
      end
      -- fs.writeFile's reason already starts "Write failed: ".
      if not wOk then
        o("Write failed: " .. tostring(wErr):gsub("^Write failed: ", ""), T.error)
        return
      end
      o(string.format("%s in place: %d -> %d bytes (algo=%s)",
        encrypting and "Encrypted" or "Decrypted",
        #data, #out, tostring(info and info.algo)), T.highlight)
      if encrypting then warnWeak(info) end

    elseif sub == "info" then
      local file = args[2]
      if not file then o("Usage: vault info <file>", T.dim); return end
      local data = readBytes(rp(file))
      if not data then o("Cannot read: " .. file, T.error); return end
      if not vmod.isEncrypted(data) then
        o("Not a vault blob (no TVAULT1 magic).", T.warning); return
      end
      -- Pull algo + lengths out of the header without decrypting.
      o(string.format(" file:     %s", file), T.title)
      o(string.format(" size:     %d bytes", #data), T.fg)
      local off = #vmod.MAGIC + 1
      local algo = data:sub(off, off + 3):gsub("\0+$", "")
      o(string.format(" algo:     %s", algo), T.fg)
      o(string.format(" ctLen:    encrypted body inside this blob"), T.dim)
      o(" (decrypt with the right passphrase to access contents)", T.dim)

    elseif sub == "tape" then
      -- Delegate to the tape module's encrypt/decrypt subcommands so
      -- users have ONE command surface ("vault ...") for everything.
      local tapeSub = args[2]
      if tapeSub ~= "encrypt" and tapeSub ~= "decrypt" then
        o("Usage: vault tape encrypt|decrypt [passphrase | -]", T.dim); return
      end
      -- We can't call the tape module directly here (it's in usr/modules);
      -- we use the existing `tape` command dispatcher which already
      -- handles the tape side. Re-route args.
      local tapeCmd = C.tape
      if not tapeCmd then
        o("Tape module not installed (run `pkg install tape`).", T.warning); return
      end
      -- Handed over in-process: an asked-for passphrase never becomes a
      -- command line, so it never reaches the history either.
      local passphrase = passphraseFor(args[3], tapeSub == "encrypt")
      if not passphrase then return end
      tapeCmd({ tapeSub, passphrase }, o)

    else
      o("Usage: vault [encrypt|decrypt|encrypt-in-place|decrypt-in-place|info|tape] ...", T.dim)
      o("  vault encrypt <src> <dst> [passphrase]", T.dim)
      o("  vault decrypt <src> <dst> [passphrase]", T.dim)
      o("  vault encrypt-in-place <file> [passphrase]", T.dim)
      o("  vault decrypt-in-place <file> [passphrase]", T.dim)
      o("  vault info <file>", T.dim)
      o("  vault tape encrypt|decrypt [passphrase]", T.dim)
      o("  Leave the passphrase off (or use -) to be asked for it, unechoed:", T.dim)
      o("  a typed one stays in this seat's command history.", T.dim)
    end
  end

  -- FEAT-12 — keychain command.
  -- Subcommands:
  --   keychain unlock              prompt for master pass, decrypt vault
  --   keychain lock                zero the in-memory map
  --   keychain status              locked/unlocked
  --   keychain list                slot names (no passphrases)
  --   keychain set <name>          prompt for passphrase, add slot
  --   keychain get <name>          print slot (echoed to terminal)
  --   keychain remove <name>       drop slot
  C.keychain = function(args, o)
    local km = _G._TOS and _G._TOS.keychain
    if not km then o("keychain module unavailable", T.error); return end
    local sess = helpers.sessionOf(S)  -- #SEC CR-9 — seat-bound principal
    local sub = args[1] or "status"

    if sub == "status" then
      o(km.isUnlocked(sess) and "unlocked" or "locked", T.fg)

    elseif sub == "unlock" then
      if not promptInput then o("interactive prompt unavailable", T.error); return end
      local master = promptInput("Master password: ", 64, "*") or ""
      if #master == 0 then o("(empty — cancelled)", T.dim); return end
      --! With no keychain yet there is nothing to check this against: it
      --! BECOMES the key, and a typo nobody saw would lock everything stored
      --! next. (test_keychain_first_unlock.lua)
      if km.exists and not km.exists(sess) then
        o("This makes a new keychain. Use your login password, and type it again.", T.dim)
        local again = promptInput("Again, to confirm: ", 64, "*")
        if again ~= master then
          o(again and "The two did not match; no keychain was made." or "Cancelled.", T.error)
          return
        end
      end
      local ok2, err = km.unlock(master, sess)
      if ok2 then o("Keychain unlocked.", T.highlight)
      else o("Unlock failed: " .. tostring(err), T.error) end

    elseif sub == "lock" then
      km.lock(sess)
      o("Keychain locked.", T.highlight)

    elseif sub == "list" then
      if not km.isUnlocked(sess) then o("Keychain is locked.", T.warning); return end
      local names = km.list(sess)
      if #names == 0 then o("(empty)", T.dim); return end
      for _, n in ipairs(names) do o("  " .. n, T.fg) end

    elseif sub == "set" then
      if not args[2] then o("Usage: keychain set <name>", T.dim); return end
      if not km.isUnlocked(sess) then o("Keychain is locked. Run 'keychain unlock' first.", T.warning); return end
      if not promptInput then o("interactive prompt unavailable", T.error); return end
      local pass = promptInput("Passphrase for '" .. args[2] .. "': ", 256, "*") or ""
      if #pass == 0 then o("(empty — cancelled)", T.dim); return end
      local ok2, err = km.set(args[2], pass, sess)
      if ok2 then o("Slot '" .. args[2] .. "' saved.", T.highlight)
      else o("Save failed: " .. tostring(err), T.error) end

    elseif sub == "get" then
      if not args[2] then o("Usage: keychain get <name>", T.dim); return end
      if not km.isUnlocked(sess) then o("Keychain is locked.", T.warning); return end
      local pass, err = km.get(args[2], sess)
      if pass then o(pass, T.fg)
      else o(tostring(err or "no such slot"), T.error) end

    elseif sub == "remove" or sub == "rm" then
      if not args[2] then o("Usage: keychain remove <name>", T.dim); return end
      if not km.isUnlocked(sess) then o("Keychain is locked.", T.warning); return end
      local ok2, err = km.remove(args[2], sess)
      if ok2 then o("Removed '" .. args[2] .. "'.", T.highlight)
      else o("Remove failed: " .. tostring(err), T.error) end

    else
      o("Usage: keychain [status|unlock|lock|list|set|get|remove] ...", T.dim)
    end
  end

  -- FEAT-3 — per-user configuration profile.
  C.profile = function(args, o)
    local pmod = _G._TOS and _G._TOS.profile
    if not pmod then o("profile module unavailable", T.error); return end
    local sess = helpers.sessionOf(S)  -- #SEC CR-9 — seat-bound principal
    local sub = args[1] or "show"
    -- `env` and `startup` said "set" and "Added." without looking.
    local function keep(p, done)
      local okS, err = pmod.save(p, sess)
      if okS then o(done, T.highlight)
      else o("Not saved: " .. tostring(err or "the write failed"), T.error) end
    end

    if sub == "show" then
      local p, exists = pmod.load(sess)
      o(string.format(" name:    %s", p.name), T.title)
      o(string.format(" theme:   %s", p.theme or "(unset — uses `theme set` choice or default)"), T.fg)
      o(string.format(" cwd:     %s", p.cwd or "(unset)"), T.fg)
      o(string.format(" prompt:  %s", p.prompt or "(default)"), T.fg)
      local envN = 0; for _ in pairs(p.env) do envN = envN + 1 end
      o(string.format(" env:     %d entries", envN), T.fg)
      o(string.format(" startup: %d commands", #p.startup), T.fg)
      if not exists then o(" (no profile file — showing defaults)", T.dim) end

    elseif sub == "set" then
      if not args[2] or not args[3] then
        o("Usage: profile set <field> <value>", T.dim)
        o("  fields: name, theme, cwd, prompt", T.dim)
        return
      end
      local field, value = args[2], args[3]
      if field == "prompt" then
        value = table.concat(args, " ", 3)
        if value:find("[^\32-\126]") or #value > 200 then
          o("A prompt is plain keyboard characters, 200 at most.", T.error); return
        end
      elseif field == "name" and (#value > 32 or not value:match("^[%w_%-]+$")) then
        o("A name is letters, digits, - and _, 32 at most.", T.error); return
      elseif field == "cwd" then
        value = rp(value)
        if not F.isDirectory(value) then o("No such directory: " .. value, T.error); return end
        if #value > 256 then o("That path is too long to keep, 256 characters at most.", T.error); return end
      end
      local p = pmod.load(sess)
      if field == "name" or field == "theme" or field == "cwd" or field == "prompt" then
        -- Catch a bad preset name at set time instead of silently
        -- doing nothing at next login.
        if field == "theme" then
          local tm = _G._TOS and _G._TOS.theme
          if tm and tm.preset and not tm.preset(value) then
            o("Unknown theme preset: " .. value, T.error)
            if tm.list then
              o("Available: " .. table.concat(tm.list(), ", "), T.dim)
            end
            return
          end
        end
        p[field] = value
        keep(p, "Profile updated. Re-login to apply.")
      else
        o("Unknown field: " .. field, T.error)
      end

    elseif sub == "env" then
      if not args[2] then o("Usage: profile env <KEY> [VALUE]", T.dim); return end
      local p = pmod.load(sess)
      if args[3] then
        -- What a profile will not hold is dropped on save (kernel/profile.lua).
        local n, value = 0, table.concat(args, " ", 3)
        for _ in pairs(p.env) do n = n + 1 end
        if not args[2]:match("^[%a_][%w_]*$") or #args[2] > 32 then
          o("A variable's name is letters, digits and _, 32 at most.", T.error); return
        elseif #value > 1024 or (n >= 32 and not p.env[args[2]]) then
          o("A profile holds 32 variables of up to 1024 characters.", T.error); return
        end
        p.env[args[2]] = value
        keep(p, "env[" .. args[2] .. "] set. Re-login to apply.")
      else
        p.env[args[2]] = nil
        keep(p, "env[" .. args[2] .. "] cleared")
      end

    elseif sub == "startup" then
      local action = args[2] or "list"
      local p = pmod.load(sess)
      if action == "add" then
        local cmd = helpers.lineArg(S, args, 3)
        if #cmd == 0 then o("Usage: profile startup add <cmd>", T.dim); return end
        local word = cmd:match("^%S+"):lower()
        if #p.startup >= 16 or #cmd > 200 then
          o("A profile holds 16 startup commands of up to 200 characters.", T.error); return
        elseif word == "logout" or word == "exit" or word == "reboot" or word == "shutdown" then
          o("'" .. word .. "' would run every time you log in, and you could not stay.", T.error)
          return
        end
        p.startup[#p.startup + 1] = cmd
        keep(p, "Added. It runs at your next login.")
      elseif action == "clear" then
        p.startup = {}
        keep(p, "Startup commands cleared.")
      else
        for i, cmd in ipairs(p.startup) do
          o(string.format(" %d. %s", i, cmd), T.fg)
        end
        if #p.startup == 0 then o("(no startup commands)", T.dim) end
      end

    elseif sub == "reset" then
      local pmodSecfs = _G._TOS and _G._TOS.securefs
      local file = sess and sess.home and sess.home ~= "/" and sess.home .. "/.profile.cfg"
      if pmodSecfs and file then
        pmodSecfs.remove(file, sess)
        if pmodSecfs.exists(file, sess) then o("Cannot remove " .. file .. ".", T.error); return end
      end
      o("Profile reset to defaults.", T.highlight)

    else
      o("Usage: profile [show|set|env|startup|reset]", T.dim)
    end
  end

  -- (v1.4.0 consolidation: `restore` moved to `trash restore`.)

  --! `cp` and `mv` differ in one word, and each used to take the first two
  --! names and drop the rest: `mv a b docs` replaced b with a and never looked
  --! at docs. Several names go into a folder, the last one, or nothing is done.
  --! What must never be lost on the way is shell/filemove.lua's business.
  --! (test_cp_mv_safety.lua)
  local function copyOrMove(args, o, move)
    local name, did = move and "mv" or "cp", move and "moved" or "copied"
    local usage = "Usage: " .. name .. " [-f] <src...> <dst>"
    -- -r is what a hand types for a folder, and both do folders anyway.
    local opts, paths = helpers.getopt(args,
      { ["-r"] = "r", ["-R"] = "r", ["-f"] = "force" }, o, T, usage)
    if not opts then return end
    if #paths < 2 then o(usage, T.dim); return end
    local last = table.remove(paths)
    local into = rp(last)
    -- Copying or moving onto a folder means INTO it.
    local folder = F.isDirectory(into)
    if #paths > 1 and not folder then
      o("With several files, the last name must be a folder that exists, and "
        .. last .. " is not. Nothing was " .. did .. ".", T.error)
      return
    end
    if not folder and last:sub(-1) == "/" then
      o("No such directory: " .. into, T.error); return
    end
    local okM, FM = pcall(require, "shell.filemove")
    if not okM then o("Cannot " .. name .. ": " .. tostring(FM), T.error); return end
    local any = false
    for _, p in ipairs(paths) do
      local src = rp(p)
      local dst = folder and F.join(into, src:match("[^/]+$") or "") or into
      if not canRead(src, o) then
        any = any   -- it has said why
      elseif not F.exists(src) then
        o("No such file: " .. p, T.error)
      elseif (not move or canWrite(src, o)) and canWrite(dst, o) then
        local ok, why, kind = FM.put(F, src, dst, { move = move, force = opts.force })
        if ok then
          any = true
          o((move and "Moved: " or "Copied: ") .. p .. " -> " .. dst, T.highlight)
        else
          o(tostring(why), T.error)
          if kind == "exists" and not opts.force and not F.isDirectory(dst) then
            o("To replace it:  " .. name .. " -f " .. helpers.quoteWord(p) .. " "
              .. helpers.quoteWord(last), T.dim)
          end
        end
      end
    end
    if any then refreshBrowser() end
  end
  C.cp = function(args, o) copyOrMove(args, o, false) end
  C.mv = function(args, o) copyOrMove(args, o, true) end
  C.find = function(args, o)
    -- `find [path] <pattern>`, or -name <pattern>. Every bare word used to be
    -- a root, so the documented form searched the pattern as a path. One bare
    -- word is a path if there is such a directory, else what to look for.
    local root    = "/"
    local pattern = nil
    local bare    = {}
    local i = 1
    while i <= #args do
      if args[i] == "-name" and args[i+1] then
        pattern = args[i+1]; i = i + 2
      else
        bare[#bare + 1] = args[i]; i = i + 1
      end
    end
    if bare[2] then
      root = rp(bare[1])
      pattern = pattern or bare[2]
    elseif bare[1] then
      if pattern or F.isDirectory(rp(bare[1])) then root = rp(bare[1])
      else pattern = bare[1] end
    end
    --! A pattern with * or ? is a wildcard over the whole name, as `find
    --! -name` takes one everywhere else. It was read as a Lua pattern, where
    --! a leading * is a literal star: `find /etc -name *.example` answered
    --! "No matches found" beside two .example files on the headless machine.
    --! A % still means a Lua pattern, so one written on purpose keeps
    --! working; a plain word still finds every name containing it.
    --! (test_command_honesty.lua)
    local glob = pattern and pattern:find("[%*%?]") and not pattern:find("%", 1, true)
    if glob then
      local lua = pattern:gsub("[%^%$%(%)%.%[%]%+%-]", "%%%0")
      pattern = "^" .. (lua:gsub("%*", ".*"):gsub("%?", ".")) .. "$"
    end
    -- Validate the user-supplied pattern up front. Lua's string.match
    -- errors on malformed patterns like "%" or "[" — without this pcall
    -- a user typing `find -name "["` would propagate an error out of
    -- the shell and drop them to minimalAuth. A dry-run match against
    -- the empty string surfaces the problem immediately.
    if pattern then
      local pok, perr = pcall(string.match, "", pattern)
      if not pok then
        o("Invalid pattern: " .. tostring(perr), T.error)
        return
      end
    end
    o("Searching " .. root .. " ...", T.dim)
    -- #SEC H10 — bounded scan. Unbounded `find /` on a populated FS used
    -- to hang the shell event loop (and could amplify ReDoS-style pattern
    -- inputs across many filenames). Cap depth, cap total results, and
    -- skip directories the caller can't read so an admin-only tree isn't
    -- probed implicitly.
    local MAX_DEPTH   = 16
    local MAX_RESULTS = 1000
    local results = {}
    -- Silent read-permission probe: side-effect-free check via the
    -- session's canAccess so canRead-style toast errors don't pile up.
    local function silentCanRead(p)
      -- #SEC M-8 — fail CLOSED. The old code returned true (allow) when the
      -- users module was unavailable, so a degraded boot let `find` probe
      -- admin-only trees. With no ACL authority we skip the directory.
      if not U or not U.canAccessAs then return false end
      local sess = helpers.sessionOf(S)  -- #SEC CR-9 — seat-bound principal
      local ok = U.canAccessAs(sess, p, "r")
      return ok
    end
    local function scan(dir, depth)
      if depth > MAX_DEPTH then return end
      if #results >= MAX_RESULTS then return end
      if not silentCanRead(dir) then return end
      local ok2, list = pcall(F.list, dir)
      if not ok2 or not list then return end
      local fitems = {}
      if type(list) == "table" then fitems = list
      elseif type(list) == "function" then for n in list do fitems[#fitems+1] = n end end
      for _, n in ipairs(fitems) do
        if #results >= MAX_RESULTS then break end
        coopYield()   -- big trees: give other seats a slice
        -- The parentheses matter: gsub answers a count too, and join takes
        -- every argument, so each path ended /0 and no directory was entered.
        local full = F.join(dir, (n:gsub("/$", "")))
        local isDir = n:sub(-1) == "/"
        local matched = false
        if glob then
          matched = (n:gsub("/$", "")):match(pattern) ~= nil
        elseif pattern then
          local okA, ra = pcall(string.match, full, pattern)
          local okB, rb = pcall(string.match, n, pattern)
          matched = (okA and ra) or (okB and rb)
        else
          matched = true
        end
        if matched then
          results[#results+1] = { full .. (isDir and "/" or ""), isDir and (T.dir or T.highlight) or T.fg }
        end
        if isDir then scan(full, depth + 1) end
      end
    end
    scan(root, 0)
    if #results == 0 then o("No matches found", T.dim)
    else for _, r in ipairs(results) do o(r[1], r[2]) end end
    local note = #results .. " result(s)"
    if #results >= MAX_RESULTS then note = note .. " (truncated at " .. MAX_RESULTS .. ")" end
    o(note, T.dim)
  end

  C.grep = function(args, o)
    local opts, words = helpers.getopt(args, { ["-i"] = "fold" }, o, T,
      "Usage: grep [-i] <pattern> <file...>   (-- before a pattern that starts with -)")
    if not opts then return end
    local fold = opts.fold
    args = words
    if not args[2] then o("Usage: grep [-i] <pattern> <file...>", T.dim); return end
    local pat = fold and args[1]:lower() or args[1]
    -- With several files each hit says which, as every grep does. The rest of
    -- the list used to be ignored, as mkdir and cat once ignored theirs.
    local many = args[3] ~= nil
    local count = 0
    for i = 2, #args do
      local path = rp(args[i])
      if canRead(path, o) then
        -- Streamed a line at a time (#MEM — see helpers.eachLine).
        local ln = 0
        local okR = helpers.eachLine(F, path, function(line)
          ln = ln + 1
          if (fold and line:lower() or line):find(pat, 1, true) then
            if many then o(args[i] .. ":" .. ln .. ": " .. line, T.fg)
            else o(string.format("%4d: %s", ln, line), T.fg) end
            count = count + 1
          end
        end)
        if not okR then o("Cannot read: " .. args[i], T.error) end
      end
    end
    o(count > 0 and (count .. " match(es)") or "No matches", T.dim)
  end

  C.wc = function(args, o)
    if not args[1] then o("Usage: wc <file>", T.dim); return end
    local p = rp(args[1])
    if not canRead(p, o) then return end
    -- Streamed (#MEM — see helpers.eachLine).
    local wlines, words = 0, 0
    local okR, bytes = helpers.eachLine(F, p, function(line)
      wlines = wlines + 1
      for _ in line:gmatch("%S+") do words = words + 1 end
    end)
    if not okR then o("Cannot read: " .. args[1], T.error); return end
    o(string.format(" Lines: %d  Words: %d  Bytes: %d  -- %s",
      wlines, words, bytes, args[1]), T.fg)
  end

  C.pwd = function(_, o)
    o(S.cwd or "/", T.fg)
  end

  -- head/tail arguments: `-n N` (what the manual has always said), `-N`,
  -- or a trailing count (what they used to take, kept). They took their
  -- first word as the file, so `head -n 2 log` answered "Cannot read: -n".
  -- (test_head_tail_args.lua)
  local function linesArgs(args, o)
    local opts, words = helpers.getopt(args, { ["-n"] = { "n" }, number = "n" }, o, T)
    if not opts then return false end
    local file, n = words[1], tonumber(opts.n) or 10
    if words[2] and tonumber(words[2]) then n = tonumber(words[2]) end
    return file, n
  end
  -- Why a read failed, in words: "Cannot read: x" alone hid that the file
  -- was not there at all.
  local function cannotRead(file, p, err, o)
    if F.exists and not F.exists(p) then o("No such file: " .. file, T.error)
    else o("Cannot read " .. file .. (err and (": " .. tostring(err)) or ""), T.error) end
  end

  C.head = function(args, o)
    local file, n = linesArgs(args, o)
    if file == false then return end
    if not file then o("Usage: head [-n N] <file>", T.dim); return end
    local p = rp(file)
    if not canRead(p, o) then return end
    -- Streamed, and it stops reading once it has N lines (#MEM).
    local shown = 0
    if not n or n < 1 then return end
    local okR, err = helpers.eachLine(F, p, function(line)
      o(line, T.fg); shown = shown + 1
      if shown >= n then return false end
    end)
    if not okR then cannotRead(file, p, err, o) end
  end

  -- `head`'s missing other half. The reason it earns its place over
  -- "just use more": `watch tail /var/log/kernel.log` is how you follow the
  -- log, and without this the obvious phrasing of that could not be typed.
  C.tail = function(args, o)
    local file, n = linesArgs(args, o)
    if file == false then return end
    if not file then o("Usage: tail [-n N] <file>", T.dim); return end
    local p = rp(file)
    if not canRead(p, o) then return end
    if not n or n < 1 then return end
    -- Streamed into a ring of the last N lines (#MEM): memory is N lines,
    -- not the file. The ring IS the memory, so N is bounded too. The
    -- trailing-empty-line rule (5.4 changed gmatch's empty match) no longer
    -- arises: eachLine never produces one.
    if n > 1000 then n = 1000 end
    local ring, count = {}, 0
    local okR, err = helpers.eachLine(F, p, function(line)
      count = count + 1
      ring[(count - 1) % n + 1] = line
    end)
    if not okR then cannotRead(file, p, err, o); return end
    for i = math.max(1, count - n + 1), count do
      o(ring[(i - 1) % n + 1], T.fg)
    end
  end

  -- With built-ins, package commands and /usr/bin programs all able to
  -- answer to one name, "which one wins?" had no way to be asked. `which`
  -- reports the executor's real answer by calling the executor's own
  -- resolution helper — it cannot drift into describing a different shell.
  C.which = function(args, o)
    if not args[1] then o("Usage: which <name>", T.dim); return end
    local name = args[1]:lower()
    local found = false

    -- 0. An alias is resolved before anything else is consulted.
    local aliases = helpers.aliases(S)
    if aliases[name] then
      o(name .. ": alias for '" .. aliases[name] .. "'", T.highlight)
      o("  (expanded before dispatch; the expansion is resolved below)", T.dim)
      name = tostring(helpers.tokenizeSimple(aliases[name])[1] or name):lower()
      found = true
    end

    -- 1. Built-in command.
    local cmdsMod = require("shell.panels.commands")
    local meta = cmdsMod.entry and cmdsMod.entry(name) or nil
    if meta then
      local tierN = meta.tier or 0
      o(name .. ": built-in (" .. (meta.category or "?") .. ", needs "
        .. helpers.tierName(tierN) .. ")", T.title)
      if meta.help then o("  " .. meta.help, T.fg) end
      if tierN > helpers.liveTier(S) then
        o("  You do not have the tier to run it — 'why " .. name .. "'.", T.warning)
      end
      found = true
    end

    -- 2. Package-provided command. Uses ownerOfCommand, not getCommand:
    -- resolving a name must not load (and therefore run) the package.
    local okP, pkgMod = pcall(require, "kernel.pkg")
    local owner = okP and pkgMod and pkgMod.ownerOfCommand
      and pkgMod.ownerOfCommand(name) or nil
    if owner then
      o(name .. ": package command from '" .. owner .. "'",
        meta and T.dim or T.title)
      if meta then o("  (shadowed by the built-in above)", T.dim) end
      found = true
    end

    -- 3. External program on the safe search path.
    local path, source = helpers.resolveProgram(F, name)
    if path then
      o(name .. ": " .. path .. (source == "path" and "  (via PATH)" or ""),
        found and T.dim or T.title)
      if found then o("  (shadowed by the entry above)", T.dim) end
      found = true
    end

    if not found then
      o(name .. ": not found", T.error)
      o("  Not a built-in, an installed package's command, or a program on", T.dim)
      o("  /bin, /usr/bin or /tos/shell. 'help' lists what this box has.", T.dim)
    end
  end

  -- `open`: run a file in the program that suits it, chosen by
  -- shell/open.lua's ranking (the operator's choice, then the machine's,
  -- then what the packages declare, then edit for text) — never by which
  -- package happened to be installed first.
  local function canRun(name)
    local cmdsMod = require("shell.panels.commands")
    if cmdsMod.entry and cmdsMod.entry(name) then return true end
    if helpers.mayHavePackages() then
      local okP, pkgMod = pcall(require, "kernel.pkg")
      if okP and pkgMod and pkgMod.ownerOfCommand and pkgMod.ownerOfCommand(name) then return true end
    end
    return helpers.resolveProgram(F, name) ~= nil
  end
  C.open = function(args, o)
    local OP = require("shell.open")
    local sess = helpers.sessionOf(S)
    local home = sess and sess.home
    local sub = args[1]
    local function usage()
      o("Usage: open <file>                    in the program that suits it", T.dim)
      o("       open with <file> [program]     every program that could, and why", T.dim)
      o("       open set .<ext> <program> [--system]   choose (--system: every user)", T.dim)
      o("       open unset .<ext> [--system]   forget the choice", T.dim)
      o("       open list                      the choices and what packages declare", T.dim)
      o("       open hints on|off              edit's suggestions", T.dim)
    end
    if not sub then usage(); return end
    local function cfgFile(system)
      if system then return OP.SYSTEM_FILE end
      return home and (home .. "/" .. OP.USER_FILE) or nil
    end
    local function readCfg(file)
      local okE, there = pcall(F.exists, file)
      return OP.parseDefaults(okE and there and F.readFile(file) or nil)
    end
    local function writeCfg(file, t)
      local okW, werr = F.writeFileAtomic(file, OP.serializeDefaults(t))
      if not okW then o("Not saved: " .. tostring(werr or file), T.error) end
      return okW
    end
    local function run(cmd, path)
      if not S.execOne then o("open: the executor is unavailable", T.error); return end
      local buf = S.execOne(cmd .. " " .. OP.quote(path), nil, true)
      for _, e in ipairs(buf or {}) do o(e[1], e[2]) end
    end

    if sub == "set" or sub == "unset" then
      local system = args[#args] == "--system"
      local ext = (args[2] or ""):gsub("^%.", ""):lower()
      if ext == "" or not ext:match("^[%w]+$") or #ext > 8 then usage(); return end
      if system and not adminOnly(o) then return end
      local file = cfgFile(system)
      if not file then o("There is no home directory to keep your choice in.", T.error); return end
      local t = readCfg(file)
      if sub == "set" then
        local cmd = args[3] and args[3]:lower()
        if not cmd or cmd == "--system" then usage(); return end
        if not canRun(cmd) then o("'" .. cmd .. "' is not a command this machine has ('which " .. cmd .. "').", T.error); return end
        t.ext[ext] = cmd
        if writeCfg(file, t) then o("." .. ext .. " files now open in " .. cmd .. (system and " for every user." or " for you."), T.highlight) end
      else
        t.ext[ext] = nil
        if writeCfg(file, t) then o("." .. ext .. ": back to the ranking.", T.highlight) end
      end
    elseif sub == "hints" then
      local file = cfgFile(false)
      if not file or (args[2] ~= "on" and args[2] ~= "off") then usage(); return end
      local t = readCfg(file)
      t.hints = (args[2] == "on")
      if writeCfg(file, t) then o("edit's suggestions are " .. args[2] .. ".", T.highlight) end
    elseif sub == "list" then
      local info = OP.gather(F, home, nil, "")
      local function show(label, t)
        local keys = {}
        for e in pairs(t.ext) do keys[#keys + 1] = e end
        table.sort(keys)
        o(label .. (#keys == 0 and "  (none)" or ""), T.title)
        for _, e in ipairs(keys) do o(string.format("  .%-8s %s", e, t.ext[e]), T.fg) end
      end
      show("Your choices (~/" .. OP.USER_FILE .. "):", info.user)
      show("This machine's (" .. OP.SYSTEM_FILE .. "):", info.system)
      o("What installed packages open:" .. (#info.decls == 0 and "  (none)" or ""), T.title)
      for _, d in ipairs(info.decls) do
        local exts = {}
        for e in pairs(d.exts) do exts[#exts + 1] = "." .. e end
        table.sort(exts)
        local how = d.markers and ("when a line starts " .. table.concat(d.markers, " "))
          or (d.as == "native" and "its own format" or "can open")
        o(string.format("  %-8s %s  %s", d.cmd, table.concat(exts, " "), how), T.fg)
      end
      if info.user.hints == false then o("edit's suggestions are off ('open hints on').", T.dim) end
    else
      local withMode = sub == "with"
      local target = withMode and args[2] or sub
      if not target then usage(); return end
      local path = rp(target)
      local okE, there = pcall(F.exists, path)
      if not okE or not there then o("open: no such file: " .. path, T.error); return end
      if F.isDirectory and F.isDirectory(path) then o("open: " .. path .. " is a directory ('cd' into it).", T.error); return end
      local ranked = OP.rank(path, OP.gather(F, home, path))
      if withMode and not args[3] then
        if #ranked == 0 then o("Nothing here opens " .. path .. ".", T.warning); return end
        o("Programs that could open " .. path .. ", best first:", T.title)
        for i, c in ipairs(ranked) do
          o(string.format("  %-8s %3d  %s", c.cmd, c.score, c.why), i == 1 and T.highlight or T.fg)
        end
        o("'open with " .. target .. " <program>' uses another; 'open set ." .. (OP.ext(path) or "ext")
          .. " <program>' makes it yours.", T.dim)
        return
      end
      local cmd = withMode and args[3]:lower() or (ranked[1] and ranked[1].cmd)
      if not cmd then o("Nothing here opens " .. path .. " ('open with' lists what could).", T.warning); return end
      if not withMode then o("Opening in " .. cmd .. ": " .. ranked[1].why .. ".", T.dim) end
      run(cmd, path)
    end
  end

  -- Per-user command aliases, stored in ~/.profile.cfg. `alias` with no
  -- arguments lists; `alias <name> <command...>` defines; `unalias` removes.
  C.alias = function(args, o)
    local pmod = _G._TOS and _G._TOS.profile
    if not pmod then o("profile module unavailable", T.error); return end
    local sess = helpers.sessionOf(S)   -- #SEC CR-9 — seat-bound principal

    if not args[1] then
      local p = pmod.load(sess)
      local names = {}
      for k in pairs(p.aliases or {}) do names[#names + 1] = k end
      table.sort(names)
      if #names == 0 then
        o("(no aliases)", T.dim)
        o("Define one:  alias ll ls -l", T.dim)
        return
      end
      for _, k in ipairs(names) do
        o(string.format(" %-12s %s", k, p.aliases[k]), T.fg)
      end
      return
    end

    local name = args[1]:lower()
    if not name:match("^[%w_%-]+$") then
      o("Bad alias name: " .. args[1], T.error)
      o("Letters, digits, underscore and hyphen only.", T.dim)
      return
    end
    local p = pmod.load(sess)
    if not args[2] then
      -- `alias <name>` alone reports what it maps to, matching `which`.
      if p.aliases and p.aliases[name] then
        o(string.format(" %-12s %s", name, p.aliases[name]), T.fg)
      else
        o(name .. ": not aliased", T.dim)
      end
      return
    end

    -- An alias is a plain list of words (helpers.tokenizeSimple says why),
    -- so a name with a space in it would come back as two.
    if #args > 2 then
      for i = 2, #args do
        if tostring(args[i]):find("%s") then
          o("An alias cannot hold a name with a space in it: " .. args[i], T.error)
          return
        end
      end
    end
    local expansion = table.concat(args, " ", 2)
    -- Refuse an alias whose expansion starts with itself. It would work —
    -- expandAlias breaks the cycle — but it reads like recursion to whoever
    -- wrote it, and refusing is clearer than silently doing something subtle.
    local firstWord = tostring(helpers.tokenizeSimple(expansion)[1] or ""):lower()
    if firstWord == name then
      o("An alias cannot expand to itself.", T.error)
      o("To add default flags, alias to a different name.", T.dim)
      return
    end
    p.aliases = p.aliases or {}
    p.aliases[name] = expansion
    local ok2, err2 = pmod.save(p, sess)
    if not ok2 then o(tostring(err2 or "save failed"), T.error); return end
    helpers.invalidateAliases(S)   -- effective on the next command, not next login
    o("alias " .. name .. " -> " .. expansion, T.highlight)
  end

  C.unalias = function(args, o)
    local pmod = _G._TOS and _G._TOS.profile
    if not pmod then o("profile module unavailable", T.error); return end
    if not args[1] then o("Usage: unalias <name>", T.dim); return end
    local sess = helpers.sessionOf(S)
    local name = args[1]:lower()
    local p = pmod.load(sess)
    if not p.aliases or not p.aliases[name] then
      o(name .. ": not aliased", T.dim); return
    end
    p.aliases[name] = nil
    local ok2, err2 = pmod.save(p, sess)
    if not ok2 then o(tostring(err2 or "save failed"), T.error); return end
    helpers.invalidateAliases(S)
    o("Removed alias '" .. name .. "'.", T.highlight)
  end

  C.du = function(args, o)
    local target = rp(args[1] or (S.cwd or "/"))
    if not canRead(target, o) then return end
    if not F.exists(target) then o("No such file or directory: " .. tostring(args[1]), T.error); return end
    local function join(a, b) return a:sub(-1) == "/" and (a .. b) or (a .. "/" .. b) end
    local function sizeOf(path)
      if F.isDirectory(path) then
        local total, list = 0, F.list(path)
        if type(list) == "table" then
          for _, name in ipairs(list) do
            coopYield()   -- big trees: give other seats a slice
            total = total + sizeOf(join(path, (name:gsub("/$", ""))))
          end
        end
        return total
      end
      return (F.size and F.size(path)) or 0
    end
    if F.isDirectory(target) then
      local list = F.list(target)
      if type(list) == "table" then
        for _, name in ipairs(list) do
          local clean = name:gsub("/$", "")
          o(string.format(" %8s  %s", fmtSz(sizeOf(join(target, clean))), clean), T.fg)
        end
      end
    end
    o(string.format(" %8s  %s (total)", fmtSz(sizeOf(target)), target), T.title)
  end

  -- df — per-mount DISK SPACE (distinct from `du`, which sizes a path, and
  -- `disk`, which manages removable media + pools). Now shows a usage bar + %.
  C.df = function(args, o)
    local okM, mon = pcall(require, "kernel.monitor")
    o(string.format(" %-16s %8s %8s %8s  %s", "Mount", "Total", "Used", "Free", "Use%"), T.title)
    o(string.rep("-", math.min(W, 56)), T.dim)
    local mounts = F.mounts and F.mounts() or {}
    if #mounts == 0 then
      o("(mount info unavailable)", T.dim)
    else
      for _, m in ipairs(mounts) do
        local total = m.total or 0
        local used  = m.used  or 0
        local free  = total - used
        local pct   = total > 0 and math.floor(used * 100 / total) or 0
        local bar   = (okM and mon.memBar) and mon.memBar(used, total, 8) or ""
        local bc    = pct < 80 and T.fg or (pct < 95 and T.warning or T.error)
        o(string.format(" %-16s %8s %8s %8s  [%s] %3d%%",
          (m.mountPoint or "?"):sub(1, 16), fmtSz(total), fmtSz(used), fmtSz(free), bar, pct), bc)
      end
    end
    -- #FIX (in-game, 2026-08-11) — a read-only root is the kind of fault
    -- that only announces itself through some unrelated write failing
    -- much later (it surfaced as "Persist failed" halfway through the
    -- First Boot password prompt). The boot flags it; `df` is where an
    -- operator looks afterwards, so it says so here too.
    if _G._TOS_ROOT_READONLY then
      o("", T.dim)
      o("WARNING: the root filesystem is READ-ONLY.", T.error)
      o("Nothing TOS writes will survive a reboot — users, logs, packages,", T.dim)
      o("settings. Install to a writable drive, or unprotect this one.", T.dim)
    end
    o("A path's own size: 'du <path>'.  Removable media + pools: 'disk'.", T.dim)
  end

  -- mem — the dedicated MEMORY report: RAM used/total + bar, tier, swap, and the
  -- low-RAM danger zone. (`hw` covers hardware tiers; `monitor` is the live view.)
  C.mem = function(args, o)
    -- `mem --boot`: what each boot stage left free, when this boot was
    -- profiled (/etc/boot.cfg memprofile = true; kernel/init.lua memMark).
    if args and args[1] == "--boot" then
      local prof = _G._TOS and _G._TOS.bootMem
      if type(prof) ~= "table" or #prof == 0 then
        o("This boot was not profiled.", T.warning)
        o("Add  memprofile = true  to /etc/boot.cfg and reboot.", T.dim)
        return
      end
      o("=== Memory each boot stage used ===", T.title)
      -- Marks are taken as each stage starts: a stage's cost is its mark
      -- minus the next one's.
      for i, m in ipairs(prof) do
        local nxt = prof[i + 1]
        if nxt then
          o(string.format(" %-30s %4dK  (%dK free after)", tostring(m.stage),
            math.floor(((m.free or 0) - (nxt.free or 0)) / 1024),
            math.floor((nxt.free or 0) / 1024)), T.fg)
        else
          o(string.format(" %-30s %5dK free", tostring(m.stage), math.floor((m.free or 0) / 1024)), T.dim)
        end
      end
      return
    end
    local fr, tot = computer.freeMemory(), computer.totalMemory()
    local used = tot - fr
    local pct  = tot > 0 and math.floor(used * 100 / tot) or 0
    local okM, mon = pcall(require, "kernel.monitor")
    local barW = math.min(24, math.max(8, W - 36))
    local bar  = (okM and mon.memBar) and mon.memBar(used, tot, barW)
      or (string.rep("#", math.floor(pct / 100 * barW)) .. string.rep("-", barW - math.floor(pct / 100 * barW)))
    o("=== Memory ===", T.title)
    o(string.format(" RAM:  %dK used / %dK total   (%d%% used, %dK free)",
      math.floor(used / 1024), math.floor(tot / 1024), pct, math.floor(fr / 1024)), T.fg)
    local bc = pct < 75 and T.highlight or (pct < 90 and T.warning or T.error)
    o(" [" .. bar .. "]", bc)
    local okH, hal = pcall(function() return K.getHAL().systemInfo() end)
    if okH and hal and (hal.memTierName or hal.memTier) then
      o(" Tier: " .. (hal.memTierName or ("T" .. hal.memTier)), T.dim)
    end
    local sw = K.getSwap and K.getSwap()
    if sw and sw.usage then
      local okU, u = pcall(sw.usage)
      if okU and type(u) == "table" then
        o(string.format(" Swap: %dK / %dK on /var/swap   ('slow RAM' overflow)",
          math.floor((u.bytes or 0) / 1024), math.floor((u.max or 0) / 1024)), T.dim)
      end
    else
      o(" Swap: off   (enable in Boot Settings for low-RAM overflow)", T.dim)
    end
    if fr < 16 * 1024 then o(" ! Low memory — near the ~16K danger zone.", T.warning) end
    o("Live usage: 'monitor'.  Hardware tiers: 'hw'.", T.dim)
  end

  -- hw — the HARDWARE inventory: component tiers (incl. data card, shared with
  -- the System Config screen), counts, and network reach. For the raw component
  -- list use `lsdev`; for memory detail use `mem`; for live state use `monitor`.
  C.hw = function(args, o)
    local info = K.getHAL().systemInfo()
    o("=== Hardware ===", T.title)
    o(string.format(" CPU T%d    GPU T%d    RAM %s",
      info.cpuTier or 0, info.gpuTier or 0,
      info.memTierName or ("T" .. (info.memTier or 0))), T.fg)
    local okDC, dc = pcall(require, "kernel.datacard")
    if okDC and dc and dc.detect then
      local d = dc.detect()
      o(" Data card: " .. (d.present and d.name or "none"), d.present and T.fg or T.dim)
    end
    o(string.format(" Components: %d    Network: %s    Tunnel: %s",
      info.components or 0,
      info.canNetwork and "yes" or "no",
      info.hasTunnel and "yes" or "no"), T.dim)
    o("Full component list: 'devices'.  Memory detail: 'mem'.  Live: 'monitor'.", T.dim)
  end
  C.hardware = C.hw   -- operator-friendly alias (v1.4.0)

  -- CORE 1 — Permissions-aware task manager.
  -- Shows owner + tier + caps and filters which processes the caller is
  -- entitled to see in detail. GUEST sees only their own; USER sees own
  -- + sibling user processes (name only); ADMIN+ sees everything with
  -- full detail.
  C.ps = function(args, o)
    local fgPID = P.getForeground(S.displayIdx)
    local sess = helpers.sessionOf(S)  -- #SEC CR-9 — seat-bound principal
    local viewerTier = (sess and sess.tier) or 0
    local viewerUser = sess and sess.user or "?"
    -- Verbose mode shows caps too; only meaningful for ADMIN+.
    local verbose = (args[1] == "-v" or args[1] == "--verbose") and viewerTier >= 2

    if verbose then
      o(string.format(" %-4s %-14s %-8s %-3s %-10s %-6s %s",
        "PID", "Name", "State", "DSP", "Owner", "CPU", "Caps"), T.title)
    else
      o(string.format(" %-4s %-16s %-8s %-3s %-10s %s",
        "PID", "Name", "State", "DSP", "Owner", "CPU"), T.title)
    end
    o(string.rep("-", verbose and 70 or 50), T.border)

    for _, proc in ipairs(P.list()) do
      -- proc.list() names the owner as `user`; it carries no principal.
      -- Reading proc.principal made every owner "?", and a USER then
      -- matched none of their own processes. (test_ps_owner.lua)
      local procUser = proc.user or "?"
      if procUser == "_kernel_" then procUser = "kernel" end
      -- Visibility filter.
      local visible = false
      if viewerTier >= 2 then visible = true        -- ADMIN+ sees all
      elseif viewerTier >= 1 and procUser == viewerUser then visible = true
      elseif viewerTier >= 1 then
        -- USER sees other users' processes as a redacted line
        visible = "redacted"
      end
      if visible == true then
        local fg2 = T.fg
        local state = proc.state
        if proc.tsr then state = "TSR" end
        if proc.pid == fgPID then
          fg2 = T.highlight; state = state .. " *"
        elseif proc.tsr then
          fg2 = T.dim
        end
        if verbose then
          local capsList = {}
          if proc.caps then
            for k in pairs(proc.caps) do capsList[#capsList + 1] = k end
            table.sort(capsList)
          end
          o(string.format(" %-4d %-14s %-8s %-3s %-10s %-6.1f %s",
            proc.pid, proc.name:sub(1,14), state,
            tostring(proc.display or "-"),
            (procUser):sub(1,10),
            proc.cpuTime or 0,
            #capsList > 0 and table.concat(capsList, ",") or "-"), fg2)
        else
          o(string.format(" %-4d %-16s %-8s %-3s %-10s %.1fs",
            proc.pid, proc.name:sub(1,16), state,
            tostring(proc.display or "-"),
            (procUser):sub(1,10),
            proc.cpuTime or 0), fg2)
        end
      elseif visible == "redacted" then
        o(string.format(" %-4d %-16s %-8s %-3s %-10s   ",
          proc.pid, "(other user)", "?", "?", "?"), T.dim)
      end
    end
    o("", T.dim)
    o(" * = foreground  |  -v for caps (admin+)  |  'monitor' for the live view", T.dim)
  end

  -- Live System Monitor — the grown-up task switcher (also opened with Ctrl+T):
  -- every process (kernel + user, each explained), the rc.d services, and
  -- memory/uptime vitals, auto-refreshing and interactive (switch / kill / TSR
  -- / service start-stop). A full-screen APP TAB — roomy + scrollable (the old
  -- centred modal truncated), per-seat, driven by the panels event loop.
  C.monitor = function(args, o)
    if helpers.needsTabs(S, o, "monitor") then
      -- Not live, but not nothing: what the monitor's list would show.
      o("The processes now:", T.dim)
      C.ps({}, o)
      return
    end
    local okM, monMod = pcall(require, "shell.panels.monitorapp")
    if not okM then o("Monitor unavailable: " .. tostring(monMod), T.error); return end
    monMod.open(S)
  end
  C.top = C.monitor

  -- watch — open a LIVE tab that re-runs a (read-only) command on a timer, the
  -- live counterpart to running it once for static output. Works for any safe
  -- status command: `watch ps`, `watch 2 df`, `watch net peers`, `watch mem`.
  -- The watched command still runs at your tier (its own gate applies).
  C.watch = function(args, o)
    if not args[1] then
      o("Usage: watch [seconds] <command ...>", T.dim)
      o("  Opens a self-updating tab. e.g.  watch ps  ·  watch 2 df  ·  watch mem", T.dim)
      return
    end
    local idx, interval = 1, tonumber(args[1])
    if interval then idx = 2 else interval = 1 end
    if interval < 1 then interval = 1 end
    if not args[idx] then o("Usage: watch [seconds] <command ...>", T.dim); return end
    local cmdline = helpers.lineArg(S, args, idx)
    local parts = helpers.splitLine(cmdline)
    local name = (parts[1] or ""):lower()
    -- Interactive / screen-driven commands can't be watched: they'd block the
    -- refresh tick or fight the watched tab for the screen.
    local UNSAFE = {
      edit = true, lua = true, monitor = true, top = true, watch = true,
      launcher = true, launch = true, apps = true, kiosk = true, chat = true,
      more = true, man = true, vault = true, keychain = true, passwd = true,
      tutorial = true, bootsettings = true, useradd = true, ["tape-auth"] = true,
    }
    if UNSAFE[name] then
      o("Can't watch '" .. name .. "' — it's interactive/screen-driven.", T.error)
      return
    end
    --! #SEC — the watched command meets the tier the registry gives it.
    --! The executor gates the name it dispatches, which here is `watch`
    --! (tier 0); the watched command ran through C[name] with no gate, so a
    --! GUEST could `watch redstone set left 15`, drive a robot, eject a
    --! disk or mount a remote share. Checked when the tab opens AND on
    --! every refresh: a sudo token can expire while the tab is live.
    --! (helpers.tierRefusal; test_watch_tier.lua)
    do
      local refusal, need, have = helpers.tierRefusal(S, name)
      if refusal then
        o(refusal, T.error)
        S.lastDenial = { cmd = name, need = need, have = have }
        return
      end
    end
    if not deps.openLiveTab then o("Live tabs aren't available in this shell.", T.error); return end
    -- Refresh closure: run the command, capturing its output as the tab content.
    -- Reuses the live command table `C` (lazy-resolved) + package commands.
    local function runOnce()
      local out = {}
      if #parts == 0 then return out end
      local cname = parts[1]:lower()
      local cargs = {}
      for i = 2, #parts do cargs[#cargs + 1] = parts[i] end
      local refusal = helpers.tierRefusal(S, cname)
      if refusal then out[#out + 1] = { refusal, T.error }; return out end
      local fn = C[cname]
      if not fn then
        local okP, pkgMod = pcall(require, "kernel.pkg")
        if okP and pkgMod and pkgMod.getCommand then fn = pkgMod.getCommand(cname) end
      end
      if not fn then out[#out + 1] = { "Unknown command: " .. cname .. "  [E-801 ERR_UNKNOWN_CMD]", T.error }; return out end
      local sink = function(text, color) out[#out + 1] = { tostring(text), color or T.fg } end
      local okR, err = pcall(fn, cargs, sink)
      if not okR then out[#out + 1] = { "Error: " .. tostring(err), T.error } end
      return out
    end
    deps.openLiveTab("watch: " .. cmdline, runOnce, interval)
  end

  -- why — turn a "Permission denied" into a plain-English explanation + the fix.
  --   why            explain the LAST command this seat was denied
  --   why <command>  explain what <command> needs and whether you can run it
  -- Reads the command's required tier from the registry (single source of truth)
  -- and compares it to the seat's live tier. Pure formatting lives in
  -- helpers.whyExplain so it's unit-tested off-box.
  C.why = function(args, o)
    local commandsMod = require("shell.panels.commands")
    local have = helpers.liveTier(S)
    local tone = {
      title = T.title or T.highlight or T.fg,
      ok    = T.success or T.highlight or T.fg,
      err   = T.error,
      fix   = T.highlight or T.fg,
      dim   = T.dim,
    }
    local function emit(lines)
      for _, l in ipairs(lines) do o(l.text, tone[l.tone] or T.fg) end
    end
    local target = args and args[1] and args[1]:lower()
    if not target then
      local d = S.lastDenial
      if d and d.cmd then
        emit(helpers.whyExplain(d.cmd, d.need, d.have or have, true))
        return
      elseif d then
        o("Your last blocked action needed " .. helpers.tierName(d.need)
          .. "; you are " .. helpers.tierName(d.have or have) .. ".", T.error)
        o("Fix: run it on an admin/root account, or have an admin grant access.", tone.fix)
        return
      end
      --! NOT a tier denial -- and most refusals aren't. `why` used to stop
      --! at lastDenial and print its own usage for everything else, which
      --! is what the operator hit: the protected-path guard that refuses
      --! `rm -r /tos` is not a tier check, so the one failure `why` was
      --! reached for was the one it could not discuss.
      local f = S.lastFailure
      if f then
        o((f.cmd and (f.cmd .. " failed:") or "The last action failed:"), tone.title)
        -- Plain `o`: the executor wraps every output line to the surface
        -- it routes to (helpers.expandBuf), so a long refusal arrives whole
        -- rather than clipped at the screen edge.
        o("  " .. f.text, T.error)
        local lines, _, label = helpers.explainFailure(f.text)
        if label then o("  " .. label, tone.dim) end
        if lines then
          emit(lines)
        else
          --! No canned explanation for this one. Say so rather than
          --! inventing a plausible cause -- a confident wrong answer is
          --! worse than the usage line this replaced.
          o("No canned explanation for that one.", T.dim)
          o("`log` has the kernel's own record of it, and `doctor` checks", T.dim)
          o("memory, disks, services and security for a cause.", T.dim)
        end
        return
      end
      o("Nothing has failed since the last command ran.", T.dim)
      o("why            — explain the last refusal or error.", T.dim)
      o("why <code>     — explain an error code: E-402, ERR_PATH_PROTECTED, K4.", T.dim)
      o("why <command>  — explain what a command needs and whether you can run it.", T.dim)
      return
    end
    -- A code, in any spelling: the operator read it on a stop screen or in
    -- a log and wants it in words. Anything that is not recognisably a code
    -- falls through and is treated as a command name.
    local codeLines = helpers.explainCode(args[1])
    if codeLines then emit(codeLines); return end
    local entry = commandsMod.entry(target)
    emit(helpers.whyExplain(target, entry and entry.tier or 0, have, entry ~= nil))
  end

  -- screendump — capture this seat's screen to a text file for a bug report.
  --   screendump            -> ./screen-<uptime>.txt
  --   screendump <path>     -> the given file
  -- Reads the seat's display (shadow buffer when active, else gpu.get), so it
  -- captures exactly what the operator sees — including a garbled/panicked TUI.
  C.screendump = function(args, o)
    if not D or not D.dump then o("Screen capture isn't available on this seat.", T.error); return end
    local okCap, cap = pcall(D.dump)
    if not okCap or type(cap) ~= "table" or not cap.lines then
      o("Screen capture failed.", T.error); return
    end
    local path = (args and args[1]) and rp(args[1])
      or rp("screen-" .. math.floor(K.uptime()) .. ".txt")
    local who = (helpers.sessionOf(S) or {}).user or "?"
    local hdr = string.format("TOS screendump — seat %s · user %s · %dx%d · uptime %ds · read from the %s",
      tostring(S.displayIdx or "?"), who, cap.w or 0, cap.h or 0,
      math.floor(K.uptime()), tostring(cap.source or "?"))
    -- string.char(10) rather than an escape, and a COLOUR MAP alongside
    -- the text: a dump of characters alone cannot show the class of fault
    -- that changes only colour, and "the status bar went black" is exactly
    -- that -- same text, wrong background. Run-length encoded, so a
    -- correct full-width bar is one line and a broken one says where.
    local NL = string.char(10)
    local blob = hdr .. NL .. string.rep("-", #hdr) .. NL
      .. table.concat(cap.lines, NL) .. NL
    if cap.bg then
      blob = blob .. NL .. "--- background colour runs, per row ---" .. NL
      for y = 1, (cap.h or 0) do
        local runs = cap.bg[y]
        if runs then
          local parts = {}
          for _, r in ipairs(runs) do
            parts[#parts + 1] = string.format("%d-%d:%s", r.from, r.to,
              r.c and string.format("%06X", r.c) or "nil")
          end
          blob = blob .. string.format("row %2d  %s", y,
            table.concat(parts, "  ")) .. NL
        end
      end
      local T2 = S.T or {}
      blob = blob .. NL .. "theme: bg=" .. string.format("%06X", T2.bg or 0)
        .. "  statusbar_bg=" .. string.format("%06X", T2.statusbar_bg or 0)
        .. "  menubar_bg=" .. string.format("%06X", T2.menubar_bg or T2.bar_bg or 0)
        .. NL
    end
    -- ── The section that names the guilty layer ───────────────────────
    -- Everything above describes the screen. This describes the MACHINERY,
    -- and for the fault TOS keeps having -- a cell the shadow believes is
    -- painted, so it elides the repaint forever -- the disagreement IS the
    -- bug. Empty is the good answer.
    local hx = function(c) return c and string.format("%06X", c) or "nil" end
    blob = blob .. NL .. "--- cache vs glass ---" .. NL
    if cap.disagree and #cap.disagree > 0 then
      blob = blob .. "THE SHADOW DISAGREES WITH THE SCREEN on "
        .. #cap.disagree .. " row(s)." .. NL
      for _, m in ipairs(cap.disagree) do
        blob = blob .. string.format(
          "  row %2d col %2d  glass=%s  shadow believes=%s", m.row, m.col,
          hx(m.glass), hx(m.shadow)) .. NL
        local pr = cap.pageBg and cap.pageBg[m.row]
        if pr then
          local parts = {}
          for _, r in ipairs(pr) do
            parts[#parts + 1] = string.format("%d-%d:%s", r.from, r.to, hx(r.c))
          end
          blob = blob .. "    off-screen page holds: "
            .. table.concat(parts, "  ") .. NL
        end
      end
    elseif cap.shadowBg then
      blob = blob .. "none — the shadow matches the glass everywhere." .. NL
    else
      blob = blob .. "(no shadow active on this seat)" .. NL
    end
    local st = cap.state
    if st then
      blob = blob .. NL .. "--- display machinery ---" .. NL
        .. "  shadow=" .. tostring(st.shadow)
        .. "  colour cache: fg=" .. hx(st.lastFg) .. " bg=" .. hx(st.lastBg) .. NL
        .. "  backbuffer=" .. tostring(st.backbuffer)
        .. "  broken=" .. tostring(st.backBroken)
        .. "  frameDepth=" .. tostring(st.frameDepth)
        .. "  pageStale=" .. tostring(st.pageStale) .. NL
        .. "  writerGen=" .. tostring(st.writerGen)
        .. "  mine=" .. tostring(st.myWriterGen)
        .. "  lastWriterIsMe=" .. tostring(st.lastWriterIsMe) .. NL
    end
    --! #SEC — through securefs, as the person at this seat. This wrote with
    --! the kernel's own fs, which asks nobody, so any account could replace
    --! any file on the machine with a picture of its screen.
    --! (test_shell_raw_fs.lua)
    local ok, err = F.writeFile(path, blob, helpers.sessionOf(S))
    if ok then
      o("Screen captured -> " .. path .. "  (" .. (cap.h or 0) .. " rows)", T.success or T.fg)
      o("Attach it to a bug report, or 'cat' it to read it back.", T.dim)
    else
      o("Could not write " .. path .. ": " .. tostring(err), T.error)
    end
  end

  -- crash — list or read the flight-recorder's post-mortems (/var/crash).
  -- Admin-gated: the reports embed the dmesg ring, which can carry sensitive
  -- lines (mirrors `log` being privileged).
  C.crash = function(args, o)
    if not adminOnly(o) then return end
    -- securefs, not the kernel's fs: PATH may be any file, and an admin may
    -- not read everything (/root). (test_shell_raw_fs.lua)
    local sess = helpers.sessionOf(S)
    if args and args[1] then
      local p = args[1]:find("/") and rp(args[1]) or ("/var/crash/" .. args[1])
      local ok, data, why = pcall(F.readFile, p, sess)
      if not ok or not data then
        if tostring(why):find("denied", 1, true) then o(tostring(why), T.error)
        else o("No such crash report: " .. p, T.error) end
        return
      end
      for line in (tostring(data) .. "\n"):gmatch("(.-)\n") do o(line, T.fg) end
      return
    end
    local ok, entries = pcall(F.list, "/var/crash", sess)
    local names = {}
    if ok and type(entries) == "table" then
      for _, n in ipairs(entries) do
        n = tostring(n):gsub("/$", "")
        if n ~= "" and n ~= "NEW" then names[#names + 1] = n end
      end
    end
    if #names == 0 then
      o("No crash reports — clean so far.", T.dim)
      o("(TOS saves one here on a panic or an unrecoverable shell, so you", T.dim)
      o(" can read it after rebooting.)", T.dim)
      return
    end
    o("Crash reports in /var/crash:", T.title or T.highlight or T.fg)
    for _, n in ipairs(names) do o("  " .. n, T.fg) end
    o("Read one with:  crash <name>", T.dim)
  end

  C.history = function(args, o)
    for i, cmd in ipairs(S.cmdHistory) do
      o(string.format(" %3d  %s", i, cmd), T.dim)
    end
    if #S.cmdHistory == 0 then o("(no history)", T.dim) end
  end

  C.uptime = function(args, o)
    local up = K.uptime()
    local h2 = math.floor(up / 3600)
    local m2 = math.floor((up % 3600) / 60)
    local s2 = math.floor(up % 60)
    o(string.format("Uptime: %dh %dm %ds (%.1fs total)", h2, m2, s2, up), T.fg)
  end

  -- date / time — OC's os.time() is in-game ticks*1000, so we use the
  -- real Lua os.time for wall clock and os.date() for formatting. The
  -- timezone offset config knob is cosmetic; we honor it for readability
  -- but don't pretend to do real TZ math.
  C.date = function(args, o)
    local cfg = K.getConfig and K.getConfig() or nil
    -- #REV — `date tz <hours>` sets the display timezone offset. There is
    -- no settable real-time clock in OpenComputers (the world clock that
    -- backs os.time is read-only), so shifting the offset is the only way
    -- to change the displayed time — make that discoverable instead of
    -- leaving "how do I set the date?" ambiguous.
    if args[1] == "tz" or args[1] == "timezone" or args[1] == "set" then
      local cur = (cfg and cfg.get and cfg.get("timezone")) or 0
      local n = tonumber(args[2])
      if not n then
        o("Timezone offset: " .. cur .. "h", T.fg)
        o("Usage: date tz <hours>   e.g. 'date tz -5'", T.dim)
        o("OpenComputers has no settable clock; this only shifts the", T.dim)
        o("DISPLAYED time relative to the world/host clock.", T.dim)
        return
      end
      if n < -23 or n > 23 then o("Offset must be between -23 and 23.", T.error); return end
      --! #SEC (pentest, Sep 2026) — reading the offset is for everyone; SETTING
      --! it rewrites /etc/tos.cfg for every user, through the kernel config
      --! store (no securefs check below it), so it is an admin action -- the
      --! same line `internet on|off` and `lang system` already hold. `date`
      --! is tier 0, so without this any guest could change the machine clock.
      if not adminOnly(o) then return end
      if not (cfg and cfg.set) then o("No writable config available.", T.error); return end
      cfg.set("timezone", n)
      local saved, why = helpers.saveConfig(cfg)
      o("Timezone offset set to " .. n .. "h. (was " .. cur .. "h)", T.highlight)
      if not saved then o(why, T.warning) end
      return
    end
    local fmt = args[1] or "%Y-%m-%d %H:%M:%S"
    local offset = (cfg and cfg.get and cfg.get("timezone")) or 0
    local kfs = _G._TOS and _G._TOS.fs
    local real = kfs and kfs.hostTime and kfs.hostTime()
    local t = (real or os.time()) + (offset * 3600)
    local ok, out = pcall(os.date, fmt, t)
    if ok and out then o(tostring(out), T.fg) else o(tostring(out or "date error"), T.error) end
  end
  C.time = C.date

  -- #REV — modular menu shortcuts. `menu add <label> <cmd...> [in <Menu>]`
  -- writes ~/.menu.cfg (per-user, now writable since the securefs home fix)
  -- and rebuilds the live menu bar so any command can live in a drop-down.
  -- ── keys — the standard shortcuts, and the operator's control of them
  -- Tier 0 on purpose: which key closes a window is not a privilege, and
  -- a guest who cannot find out how to leave a program is stuck.
  C.keys = function(args, o)
    local okK, K2 = pcall(require, "shell.keys")
    if not okK or not K2 then o("Keybind module unavailable.", T.error); return end
    local sub = (args[1] or "list"):lower()

    local system = false
    for i = 2, #args do
      if args[i] == "--system" then system = true; table.remove(args, i); break end
    end
    local home = (S.who == "root") and "/root" or ("/home/" .. (S.who or ""))
    local path = system and "/etc/keys.cfg" or (home .. "/.keys.cfg")

    --- nil: there is a list and it cannot be read, so it is left alone.
    local function loadCfg()
      local t, why = helpers.loadOwnList(S, path)
      if not t then
        o("Nothing changed: " .. path .. ": " .. why .. ". 'keys reset' starts it over.", T.error)
      end
      return t
    end
    local function saveCfg(t)
      local ok2 = helpers.saveOwnList(S, path, t, o)
      if ok2 then K2.reload() end
      return ok2
    end

    if sub == "list" or sub == "ls" then
      o("TOS standard shortcuts:", T.title)
      -- The keys column fits the longest binding: at 14 "Shift+Delete ^X"
      -- ran into its own description. (test_keys_list.lua)
      local rows, kw = K2.actions(S.who), 14
      for _, row in ipairs(rows) do kw = math.max(kw, #row.keys) end
      for _, row in ipairs(rows) do
        o(string.format("  %-9s %-" .. kw .. "s  %s", row.action, row.keys, row.help),
          row.isDefault and T.fg or T.highlight)
      end
      o("", T.dim)
      o("Reserved by the kernel — these cannot be rebound:", T.dim)
      for _, r in ipairs(K2.reserved()) do
        o(string.format("  %-9s %s", r.key, r.help), T.dim)
      end
      o("", T.dim)
      o("Change one:  keys set quit F4       (add --system for everyone)", T.dim)
      o("Undo:        keys reset [action]", T.dim)
      -- Say out loud what the standard buys, because the operator asked
      -- for it by name: one combination that closes anything of ours.
      o("Every first-party TOS program follows this table.", T.dim)

    elseif sub == "set" then
      local action, keyName = args[2], args[3]
      if not (action and keyName) then
        o("Usage: keys set <action> <key> [<key>...]", T.dim)
        o("  e.g. keys set quit F4      keys set find ^F", T.dim)
        o("Key names are written the way you say them: ^Q, F10, Ctrl+S, /", T.dim)
        return
      end
      if not K2.DEFAULTS[action] then
        o("No such action: " .. action .. "  (see 'keys list')", T.error); return
      end
      local names = {}
      for i = 3, #args do
        local nm = args[i]
        if not K2.parse(nm) then
          o("Not a key name: '" .. nm .. "'  (try ^Q, F10, Ctrl+S, /)", T.error); return
        end
        -- Rebinding a kernel chord produces a setting that silently does
        -- nothing, because the kernel eats the key before any program
        -- sees it. Refuse, and say which one it is.
        if K2.isReserved(nm) then
          o(nm .. " is reserved by the kernel and never reaches a program.", T.error)
          o("See 'keys list' for the reserved set.", T.dim); return
        end
        names[#names + 1] = nm
      end
      local cfg = loadCfg()
      if not cfg then return end
      cfg[action] = names
      if saveCfg(cfg) then
        o(action .. " is now " .. table.concat(names, " ")
          .. (system and "  (machine-wide)" or ""), T.highlight)
      end

    elseif sub == "reset" then
      local action = args[2]
      if action then
        if not K2.DEFAULTS[action] then
          o("No such action: " .. action, T.error); return
        end
        local cfg = loadCfg()
        if not cfg then return end
        cfg[action] = nil
        if saveCfg(cfg) then o(action .. " is back to the default.", T.highlight) end
      elseif saveCfg({}) then o("All shortcuts back to the defaults.", T.highlight) end

    else
      o("keys — TOS's standard keyboard shortcuts", T.title)
      o("  keys list                     Show them", T.fg)
      o("  keys set <action> <key>...    Rebind one", T.fg)
      o("  keys reset [action]           Back to the default", T.fg)
      o("Add --system to change them for every user (/etc/keys.cfg, admin).", T.dim)
    end
  end

  C.menu = function(args, o)
    local sub = (args[1] or "list"):lower()
    -- `--system` edits /etc/menu.cfg (the machine's bar, every user sees
    -- it) instead of ~/.menu.cfg. Admin-gated by securefs on the write,
    -- not by a check here — the filesystem is the authority and a second
    -- gate would be a second thing to keep in step.
    local system = false
    for i = 2, #args do
      if args[i] == "--system" then
        system = true; table.remove(args, i)
        S.curRest = nil                -- the typed line still has it
        break
      end
    end
    local home = (S.who == "root") and "/root" or ("/home/" .. (S.who or ""))
    local path = system and "/etc/menu.cfg" or (home .. "/.menu.cfg")
    --- nil: there is a list and it cannot be read, so it is left alone.
    local function loadList()
      local t, why = helpers.loadOwnList(S, path)
      if not t then
        o("Nothing changed: " .. path .. ": " .. why .. ". 'menu reset' starts it over.", T.error)
      end
      return t
    end
    local function saveList(list) return helpers.saveOwnList(S, path, list, o) end
    local function rebuild()
      local okD, dm = pcall(require, "shell.panels.draw")
      if okD and dm and dm.buildMenuDefs then S.menuDefs = dm.buildMenuDefs(S) end
    end

    local function describe(e)
      if e.remove then return "remove " .. tostring(e.remove)
        .. (e.menu == true and " (whole menu)" or "") end
      if e.rename then return "rename " .. tostring(e.rename) .. " -> " .. tostring(e.to) end
      if e.move   then return "move " .. tostring(e.move) .. " -> " .. tostring(e.menu) end
      if e.menu and not e.cmd then return "new menu " .. tostring(e.menu) end
      return string.format("[%s] %s -> %s", e.menu or "Tools",
        e.add or e.label or "?", e.cmd or "?")
    end

    if sub == "list" or sub == "ls" then
      local list = loadList()
      if not list then return end
      if #list == 0 then
        o("No menu edits in " .. path .. ".", T.dim)
        o("Add one:  menu add <label> <command...> [in <Menu>]", T.dim)
        o("Machine-wide instead of just you:  menu add ... --system", T.dim)
        return
      end
      o("Menu edits (" .. path .. "):", T.title)
      for i, e in ipairs(list) do
        o(string.format("  %d. %s", i, describe(e)), T.fg)
      end

    -- ── The bar as it currently IS ────────────────────────────
    -- The point of `show`: the operator asked for the bar to be
    -- adjustable, and the first thing you need in order to adjust
    -- something is to see what it currently says. `list` shows your
    -- EDITS; this shows the RESULT, built-ins included.
    elseif sub == "show" then
      local okD, dm = pcall(require, "shell.panels.draw")
      if not okD or not dm or not dm.buildMenuDefs then
        o("Menu system unavailable.", T.error); return
      end
      for _, m in ipairs(dm.buildMenuDefs(S)) do
        o(m.label, T.title)
        for _, it in ipairs(m.items) do
          if it.sep then o("    ---", T.dim)
          else
            o(string.format("    %-20s %s", it.label,
              (it.action or ""):match("^run:(.+)$") or (it.action or "")), T.fg)
          end
        end
      end
      o("Change it with: menu add|remove|rename|move  (add --system for everyone)", T.dim)

    elseif sub == "rename" or sub == "move" then
      -- rename <from> <to>   |   move <item> <Menu>
      local a, b = args[2], args[3]
      if not (a and b) then
        o("Usage: menu " .. sub .. " <name> <" .. (sub == "rename" and "new name" or "Menu") .. ">", T.dim)
        return
      end
      local list = loadList()
      if not list then return end
      list[#list + 1] = (sub == "rename") and { rename = a, to = b } or { move = a, menu = b }
      if saveList(list) then rebuild(); o("Saved. " .. describe(list[#list]), T.highlight) end

    elseif sub == "hide" then
      -- Removing a BUILT-IN is an edit, not a deletion from the list —
      -- the built-ins live in code, so "hide" is the honest verb.
      local target = args[2]
      if not target then
        o("Usage: menu hide <item or Menu name>", T.dim)
        o("Hides a built-in entry. 'menu reset' brings everything back.", T.dim)
        return
      end
      local list = loadList()
      if not list then return end
      list[#list + 1] = { remove = target, menu = (args[3] == "menu") or nil }
      if saveList(list) then rebuild(); o("Hidden: " .. target, T.highlight) end

    elseif sub == "reset" then
      if saveList({}) then
        rebuild()
        o("Menu reset to the built-in bar (" .. path .. " cleared).", T.highlight)
      end

    elseif sub == "add" then
      local label = args[2]
      if not label or not args[3] then
        o("Usage: menu add <label> <command...> [in <Menu>]", T.dim)
        o("  e.g. menu add Tetris tetris   |   menu add Disk df in System", T.dim)
        return
      end
      local cmd = helpers.lineArg(S, args, 3)
      local targetMenu = cmd:match("%s+in%s+(%S+)%s*$")
      if targetMenu then cmd = cmd:gsub("%s+in%s+%S+%s*$", "") end
      if #label > 24 then o("Label too long (max 24).", T.error); return end
      if #cmd == 0 or #cmd > 200 then o("Command empty or too long.", T.error); return end
      local list = loadList()
      if not list then return end
      list[#list + 1] = { label = label, cmd = cmd, menu = targetMenu or "Tools" }
      if saveList(list) then
        rebuild()
        o(string.format("Added '%s' -> %s  (menu: %s)", label, cmd, targetMenu or "Tools"),
          T.highlight)
      end
    elseif sub == "remove" or sub == "rm" or sub == "del" then
      local n = tonumber(args[2])
      local list = loadList()
      if not list then return end
      if not n or not list[n] then
        o("Usage: menu remove <#>   (see 'menu list')", T.error); return
      end
      local rem = table.remove(list, n)
      if saveList(list) then
        rebuild()
        o("Removed '" .. (rem.label or "?") .. "'.", T.highlight)
      end
    else
      o("menu — adjust the menu bar", T.title)
      o("  menu show                     The bar as it is right now", T.fg)
      o("  menu list                     Your edits to it", T.fg)
      o("  menu add <label> <cmd...> [in <Menu>]", T.fg)
      o("  menu hide <item|Menu> [menu]  Hide a built-in entry", T.fg)
      o("  menu rename <name> <new>      Rename a menu or an item", T.fg)
      o("  menu move <item> <Menu>       Move an item to another menu", T.fg)
      o("  menu remove <#>               Undo one of your edits", T.fg)
      o("  menu reset                    Back to the built-in bar", T.fg)
      o("Add --system to any of these to change the bar for EVERY user", T.dim)
      o("(/etc/menu.cfg, admin-only) instead of just yourself.", T.dim)
    end
  end

  -- tree — visual recursive listing. Capped depth/entry count so a
  -- runaway directory doesn't fill the output buffer.
  C.tree = function(args, o)
    local start = rp(args[1] or S.cwd)
    local maxDepth = tonumber(args[2]) or 3
    local MAX_ENTRIES = 400
    local count, truncated = 0, false
    local function walk(path, prefix, depth)
      if truncated then return end
      if depth > maxDepth then return end
      local entries = F.list(path) or {}
      table.sort(entries, function(a, b)
        local ad = F.isDirectory(path .. "/" .. (a:gsub("/$", "")))
        local bd = F.isDirectory(path .. "/" .. (b:gsub("/$", "")))
        if ad ~= bd then return ad end
        return a < b
      end)
      for i, name in ipairs(entries) do
        if count >= MAX_ENTRIES then truncated = true; return end
        local clean = name:gsub("/$", "")
        local sub = path == "/" and ("/" .. clean) or (path .. "/" .. clean)
        local isDir = F.isDirectory(sub)
        local last = (i == #entries)
        local connector = last and "`-- " or "|-- "
        local color = isDir and T.dir or T.fg
        o(prefix .. connector .. clean .. (isDir and "/" or ""), color)
        count = count + 1
        if isDir then
          walk(sub, prefix .. (last and "    " or "|   "), depth + 1)
        end
      end
    end
    o(start, T.title)
    walk(start, "", 1)
    if truncated then
      o(string.format("(truncated at %d entries; raise the limit or narrow the path)", MAX_ENTRIES), T.dim)
    end
  end
  C.whoami = function(args, o)
    local s = U and U.getSession(st)
    o((s and s.user or S.who) .. " (" .. helpers.tierName(helpers.liveTier(S)) .. ")", T.fg)
  end
  C.passwd = function(args, o)
    if not U then o("No user system", T.error); return end
    --! `passwd <user>` never read its argument: it changed the CALLER's
    --! password, prompting with no account named, so an admin resetting a
    --! locked-out user by the manual set their own password to the one
    --! meant for the user, and `passwd nobody` said "Password changed."
    --! (audit 2026-11-15 C3, Ocelot). Another account: an admin reset, no
    --! current password (users.changePassword checks tier and rank).
    local s = U.getSession(st)
    local me = s and s.user or "root"
    local who = args and args[1] or me
    if who ~= me then
      if (S.userTier or 0) < 2 then
        o("Only an admin can change another account's password.", T.error); return
      end
      if U.exists and not U.exists(who) then o("No such user: " .. who, T.error); return end
    end
    local old
    if who == me then
      old = promptInput("Current password for " .. who .. ": ", 64, true)
      if not old then return end
    end
    local new = promptInput("New password for " .. who .. ": ", 64, true)
    if not new then return end
    -- Confirm the new password so a typo doesn't silently lock the
    -- user out. useradd has done this forever; passwd should too.
    local confirm = promptInput("Confirm new password for " .. who .. ": ", 64, true)
    if confirm ~= new then
      S.lastOut = { "Passwords do not match — unchanged.", T.error }
      return
    end
    if new == "" then
      S.lastOut = { "Password cannot be empty.", T.error }
      return
    end
    local ok2, err2 = U.changePassword(me, who, old, new)
    -- On success the second value is a note about the keychain, when it
    -- could not follow the new password (see users.changePassword).
    local done = "Password changed for " .. who .. "."
    if ok2 and err2 then S.lastOut = { done .. " " .. tostring(err2), T.warning }
    elseif ok2 then S.lastOut = { done, T.highlight }
    else        S.lastOut = { tostring(err2), T.error } end
  end
  -- ── sudo / doas — temporary privilege elevation ──────────
  -- A separate elevation password (users.elevate; configured by root via
  -- `sudo setup`) lets a non-root USER run higher-tier commands WITHOUT the
  -- root account or its login password. Runs the command under an elevated
  -- session by swapping BOTH the shell tier-gate token (S.st) AND the shell
  -- process principal (which securefs + users.currentSession resolve
  -- through), then ALWAYS restoring — never left elevated.
  --! `o` is a PARAMETER, not an upvalue. Every command body receives its own
  --! `o` from the executor (C.sudo = function(args, o)), so this helper had
  --! no `o` in scope and the `o(...)` below read a nil GLOBAL — meaning the
  --! one path that reports a failure ("sudo: <err>") crashed with "attempt to
  --! call a nil value" instead, turning any error thrown by an elevated
  --! command into a second, more confusing error. (test_sudo_report.lua)
  local function sudoRunElevated(elevated, fn, o)
    local origSt = S.st
    local token = U.registerSession and U.registerSession(elevated) or nil
    local okP, procMod = pcall(require, "kernel.process")
    local p = okP and procMod.current and procMod.current()
    local origPrincipal = p and p.principal
    if token then S.st = token end
    if p then p.principal = elevated end
    local ok, err = pcall(fn)
    -- Restore on EVERY path (a thrown command must not leave us root).
    S.st = origSt
    if p then p.principal = origPrincipal end
    if token and U.logout then pcall(U.logout, token) end
    if not ok then o("sudo: " .. tostring(err), T.error) end
  end

  local function sudoDrop()
    if not S._sudo then return false end
    S.st = S._sudo.origSt
    local okP, procMod = pcall(require, "kernel.process")
    local p = okP and procMod.current and procMod.current()
    if p then p.principal = S._sudo.origPrincipal end
    if S._sudo.token and U.logout then pcall(U.logout, S._sudo.token) end
    S._sudo = nil
    return true
  end
  S.sudoDrop = sudoDrop   -- so logout can drop an active elevated shell

  C.sudo = function(args, o)
    if not U then o("No user system", T.error); return end
    local sess = helpers.sessionOf(S)
    local sub = args[1]

    -- Root-only configuration.
    if sub == "setup" then
      if not rootOnly(o) then return end
      local cap = 2
      if args[2] == "root" then cap = 3
      elseif args[2] and args[2] ~= "admin" then
        o("Usage: sudo setup [admin|root]", T.dim); return end
      local pw = promptInput("New elevation password: ", 64, true)
      if not pw or pw == "" then o("Aborted.", T.dim); return end
      if promptInput("Confirm: ", 64, true) ~= pw then
        o("Passwords do not match.", T.error); return end
      local ok2, err2 = U.setElevation(sess, pw, cap)
      if ok2 then o("Elevation configured (cap: " .. helpers.tierName(cap) .. ").", T.highlight)
      else o(tostring(err2), T.error) end
      return
    elseif sub == "off" then
      if not rootOnly(o) then return end
      local ok2, err2 = U.clearElevation and U.clearElevation(sess)
      if ok2 then o("Elevation disabled.", T.highlight)
      else o(tostring(err2 or "unavailable"), T.error) end
      return
    elseif sub == "-k" then
      o(sudoDrop() and "Elevated session dropped." or "No active elevation.", T.dim)
      return
    end

    if not sub then
      o("Usage: sudo <command> | sudo -s | sudo -k | sudo setup [admin|root] | sudo off", T.dim)
      return
    end
    -- Guests never elevate.
    if helpers.liveTier(S) < 1 then o("sudo: guests cannot elevate.", T.error); return end
    local info = U.elevationInfo and U.elevationInfo() or { configured = false }
    if not info.configured then
      o("sudo: elevation is not configured. Root: sudo setup [admin|root]", T.warning); return
    end

    local cmdline = helpers.lineArg(S, args, 1)
    local pw = promptInput("[sudo] elevation password: ", 64, true)
    if pw == nil then o("Aborted.", T.dim); return end
    local elevated, err = U.elevate(sess, pw)
    if not elevated then o("sudo: " .. tostring(err or "elevation failed"), T.error); return end

    if sub == "-s" then
      -- Persistent elevated shell until `sudo -k`, `exit`, or logout.
      sudoDrop()   -- replace any existing elevation cleanly
      local token = U.registerSession and U.registerSession(elevated) or nil
      local okP, procMod = pcall(require, "kernel.process")
      local p = okP and procMod.current and procMod.current()
      S._sudo = { origSt = S.st, origPrincipal = p and p.principal, token = token }
      if token then S.st = token end
      if p then p.principal = elevated end
      o("Elevated to " .. helpers.tierName(elevated.tier)
        .. ". 'sudo -k' or 'logout' drops it.", T.highlight)
      return
    end

    -- Per-command: run the rest of the line elevated, capture its output.
    sudoRunElevated(elevated, function()
      if not S.execOne then o("sudo: executor unavailable", T.error); return end
      local buf = S.execOne(cmdline)
      if type(buf) == "table" then
        for _, line in ipairs(buf) do
          if type(line) == "table" then o(line[1], line[2] or T.fg)
          else o(tostring(line), T.fg) end
        end
      end
    end, o)
  end

  -- helpers.logout is the single implementation: it drops an active
  -- elevation and then pushes the signal. This used to be the only one of
  -- five logout paths that dropped it.
  C.logout   = function(args, o) helpers.logout(S) end
  -- ── The two shells ───────────────────────────────────────────
  -- Same command set, different interface. `cli` sets a flag the panels
  -- event loop reads on its next turn (command bodies have no way to
  -- return an exit code, and giving them one would mean touching every
  -- command for the sake of this pair). In the CLI, `cli` is a no-op
  -- that says so and `tui` is intercepted before dispatch — the CLI
  -- cannot leave itself by setting a flag nobody there reads.
  C.cli = function(args, o)
    if S.isCLI then
      o("You are already at the command line. Type 'tui' for the full interface.", T.dim)
      return
    end
    S._exitTo = "cli"
  end
  C.tui = function(args, o)
    if S.isCLI then
      -- Unreachable in practice (the CLI intercepts `tui` before
      -- dispatch, because it has to break its own read loop), but a
      -- command that silently does nothing is worse than one that
      -- explains itself if the interception ever moves.
      o("Returning to the full interface…", T.dim)
      S._exitTo = "tui"
      return
    end
    o("You are already in the full interface. Type 'cli' for the command line.", T.dim)
  end
  -- #REV (#9) — power-off policy: a sole operator may reboot/shut down even
  -- as a non-admin; with other operators logged in, admin+ only.
  C.reboot   = function(args, o)
    local ok, reason = helpers.canPowerOff(S)
    if not ok then o(reason, T.error); return end
    K.reboot()
  end
  C.shutdown = function(args, o)
    local ok, reason = helpers.canPowerOff(S)
    if not ok then o(reason, T.error); return end
    K.shutdown()
  end
  C.env = function(args, o)
    local ok2, envMod = pcall(require, "kernel.env")
    if not ok2 then o("Env module unavailable", T.error); return end
    local P2 = K.getProc()
    local cur = P2 and P2.current() or nil
    if args[1] then
      -- set: env KEY=VALUE
      local k, v = args[1]:match("^([%w_]+)=(.*)$")
      -- `set NAME value`, the way DOS spells it. This read NAME and dropped
      -- the value, so it looked like a set and left the variable empty.
      if not k and args[2] and args[1]:match("^[%w_]+$") then
        k, v = args[1], table.concat(args, " ", 2)
      end
      if k then
        envMod.write(cur, k, v)
        o(k .. "=" .. v, T.highlight)
        --! PATH goes to programs that read it and never to the shell's own
        --! lookup: a file from anywhere else runs through `run`, an ADMIN
        --! command, and a PATH a USER sets must not be a way round that.
        --! So say it here. (helpers.resolveProgram; test_export_path.lua)
        local other = nil
        for dir in (k == "PATH" and v or ""):gmatch("[^:]+") do
          local known = false
          for _, d in ipairs(helpers.SYSTEM_BIN_DIRS) do known = known or F.normalize(dir) == d end
          if not known then other = other or dir end
        end
        if other then
          o("Programs can read it, but the shell does not look in " .. other .. ": it looks for "
            .. "commands only in " .. table.concat(helpers.SYSTEM_BIN_DIRS, ", ") .. "."
            .. (helpers.liveTier(S) >= 2 and " To run one from there: 'run "
              .. F.join(other, "NAME.lua") .. "'." or ""), T.dim)
        end
      else
        -- get: env KEY
        local val = envMod.read(cur, args[1])
        o(args[1] .. "=" .. tostring(val or ""), T.fg)
      end
    else
      local all, names = envMod.list(cur), {}
      for k in pairs(all) do names[#names + 1] = k end
      table.sort(names)
      for _, k in ipairs(names) do o("  " .. k .. "=" .. tostring(all[k]), T.fg) end
    end
  end
  C.export = C.env
  C.set = C.env

  -- ── Launcher: menu-driven Operator multi-tool ──────────────
  -- Opens a full-screen, clickable menu of actions. Items run REAL commands
  -- at YOUR tier (click instead of type) — the generalized successor to the
  -- kiosk menu. Sources: a built-in home (quick actions + a cluster helper
  -- when the cluster add-on is installed) plus the operator's optional
  -- ~/.launcher.cfg. Returns to the shell on Q / Ctrl+D / Back-past-root.
  -- (v1.4.0 consolidation: `launcher`/`apps` retired. The Desktop is
  -- the menu surface — ~/.launcher.cfg entries appear there as tiles
  -- and package commands auto-tile. What survives here is the one
  -- launcher feature the Desktop can't cover: the PERSONAL MENU that
  -- travels on a tape-authenticator keycard, now honestly named.)
  C["tape-menu"] = function(args, o)
    local okL, L = pcall(require, "shell.launcher")
    if not okL or not L then o("Menu engine unavailable (low RAM?)", T.error); return end
    if not D or not D.getSize then o("tape-menu needs a screen.", T.error); return end

    -- runLine: dispatch a command line through a fresh command table bound
    -- to THIS session (operator tier), collecting output as lines. Same
    -- execution path the shell uses; screen-taking commands (edit/chat) just
    -- take over and return, after which the launcher redraws.
    -- #FIX Tape-Menu OOM (round 4, part 2): build that table LAZILY, on the
    -- first item actually run — building a second full command table up
    -- front stacked onto the tape read at the menu's peak-memory moment.
    local CTable = nil
    local function runLine(line)
      local out = {}
      local parts = helpers.splitLine(line)
      if #parts == 0 then return out end
      local name = parts[1]
      local cargs = {}
      for i = 2, #parts do cargs[#cargs + 1] = parts[i] end
      --! #SEC — "at your tier" has to mean the registry's tier too: the
      --! toolbox calls commands by name, past the executor, so a USER's
      --! card could carry `disk eject` or `netfs mount` and run them.
      --! (helpers.tierRefusal; test_watch_tier.lua)
      local refusal = helpers.tierRefusal(S, name:lower())
      if refusal then out[#out + 1] = { refusal, T.error }; return out end
      if not CTable then
        CTable = require("shell.panels.commands").build(S, deps)
      end
      local fn = CTable[name]
      if not fn then
        local okP, pkgMod = pcall(require, "kernel.pkg")
        if okP and pkgMod and pkgMod.getCommand then fn = pkgMod.getCommand(name) end
      end
      if not fn then out[#out + 1] = { "Unknown command: " .. name, T.error }; return out end
      local sink = function(text, color) out[#out + 1] = { tostring(text), color or T.fg } end
      local okR, err = pcall(fn, cargs, sink)
      if not okR then out[#out + 1] = { "Error: " .. tostring(err), T.error } end
      return out
    end

    -- Open the personal menu carried on your identity tape (a
    -- tape-authenticator keycard, managed by `tape-auth menu`). Read
    -- the card, unlock its menu with your passphrase, and run THAT
    -- menu at your tier. The card travels between machines, so your
    -- toolbox follows you.
    local addr = component.list and component.list("tape_drive")()
    if not addr then o("No tape drive found.", T.error); return end
    local drive = component.proxy(addr)
    local okR, ready = pcall(function() return drive.isReady() end)
    if not okR or not ready then o("No tape inserted.", T.warning); return end
    local size = (drive.getSize and drive.getSize()) or 0
    if size <= 0 then o("Tape is empty.", T.warning); return end
    local pass = promptInput and promptInput("Tape menu passphrase: ", 64, true) or nil
    if not pass or pass == "" then o("Cancelled.", T.dim); return end
    local okV, vault = pcall(require, "kernel.vault")
    if not okV or not vault then o("vault unavailable", T.error); return end
    -- #FIX Tape-Menu OOM (round 4): STREAM only the header + menu region
    -- off the card. The old path read the WHOLE tape into one string
    -- (chunk list + concat = 2x tape size at peak) — a stock 4 MB tape
    -- OOMs every realistic RAM config the moment the menu opened.
    local menu, mErr = L.readTapeMenuFromDrive(drive, pass, vault)
    if not menu then o(tostring(mErr), T.error); return end
    L.run({ display = D, profile = menu, runLine = runLine, title = "Tape toolbox" })
    if deps.drawAll then pcall(deps.drawAll) end   -- repaint the shell on return
  end

  -- ── The text clipboard ───────────────────────────────────
  -- The clipboard is otherwise invisible: you copy, and nothing on
  -- screen says what you now hold. This is the command that answers it,
  -- and it is also how a script gets text onto the clipboard for the
  -- operator to paste somewhere the script cannot reach.
  C.clip = function(args, o)
    local okCB, clip = pcall(require, "kernel.clipboard")
    if not okCB or not clip then
      o("Clipboard unavailable: " .. tostring(clip), T.error); return
    end
    local seat = S.displayIdx
    local sub = args[1]

    if not sub then
      o("Clipboard: " .. clip.describe(seat), T.title)
      local lines = clip.get(seat)
      if lines and not clip.isEmpty(seat) then
        -- Show at most a screenful; the clipboard can hold 512 lines and
        -- dumping all of them into the output region would push the
        -- thing you were reading off the top.
        local shown = math.min(#lines, 10)
        for i = 1, shown do o("  " .. lines[i], T.fg) end
        if #lines > shown then
          o("  ... " .. (#lines - shown) .. " more line(s)", T.dim)
        end
      end
      o("Usage: clip [set <text> | clear]   Copy: "
        .. (function()
             local okK, keys = pcall(require, "shell.keys")
             return (okK and keys) and keys.label("copy", S.who) or "Ctrl+Insert"
           end)(), T.dim)
      return
    end

    if sub == "clear" then
      clip.clear(seat)
      o("Clipboard cleared.", T.highlight)
      return
    end

    if sub == "set" then
      local text = table.concat(args, " ", 2)
      if text == "" then o("Usage: clip set <text>", T.warning); return end
      local ok, truncated = clip.set(text, seat)
      if not ok then o("Could not set clipboard: " .. tostring(truncated), T.error); return end
      if truncated then
        o("Clipboard set, TRUNCATED at the cap: " .. clip.describe(seat), T.warning)
      else
        o("Clipboard: " .. clip.describe(seat), T.highlight)
      end
      return
    end

    o("Usage: clip [set <text> | clear]", T.warning)
  end

  -- ── Desktop + Settings (tab-based apps) ──────────────────
  -- Both open (or focus) their tab; the panels event loop drives them.
  C.desktop = function(args, o)
    if helpers.needsTabs(S, o, "desktop") then return end
    local okD, desktopMod = pcall(require, "shell.panels.desktop")
    if not okD then o("Desktop unavailable: " .. tostring(desktopMod), T.error); return end
    desktopMod.open(S)
  end

  C.settings = function(args, o)
    if helpers.needsTabs(S, o, "settings") then return end
    local okS2, settingsMod = pcall(require, "shell.panels.settingsapp")
    if not okS2 then o("Settings unavailable: " .. tostring(settingsMod), T.error); return end
    settingsMod.open(S)
  end

  -- ── Language (kernel.i18n) ───────────────────────────────
  --   lang                 current language + installed catalogs
  --   lang <code> | en     set for YOURSELF (live now + saved to profile)
  --   lang system <code>   machine default (admin; /etc/tos.cfg `language`)
  --   lang dump [path]     translator template of every t() key seen this
  --                        session (open a few screens first to seed it)
  C.lang = function(args, o)
    local okI, i18nMod = pcall(require, "kernel.i18n")
    if not okI or not i18nMod then o("i18n unavailable: " .. tostring(i18nMod), T.error); return end
    local sub = args[1]

    if not sub then
      o("Language: " .. i18nMod.language() .. "  (" .. i18nMod.languageName() .. ")", T.title)
      o("Installed catalogs:", T.fg)
      for _, l in ipairs(i18nMod.available()) do
        local mark = (l.code == i18nMod.language()) and " * " or "   "
        o(mark .. string.format("%-8s %s", l.code, l.name), T.fg)
      end
      o("Usage: lang <code> | lang system <code> | lang dump [path]", T.dim)
      o("Catalogs are DATA files at /usr/lang/<code>.lang — see 'man lang'.", T.dim)
      return
    end

    if sub == "system" then
      if not adminOnly(o) then return end
      local code = args[2]
      if not code then o("Usage: lang system <code|en>", T.dim); return end
      local ok, err = i18nMod.setLanguage(code)
      if not ok then o("Cannot set: " .. tostring(err), T.error); return end
      o("System language: " .. i18nMod.language(), T.highlight)
      if SC and SC.set then
        SC.set("language", code)
        local saved, why = helpers.saveConfig(SC)
        if not saved then o(why, T.warning) end
      end
      return
    end

    if sub == "dump" then
      local path = rp(args[2] or "/tmp/lang-template.lang")
      local keys = i18nMod.keysSeen()
      if #keys == 0 then
        o("No keys seen yet — visit a few screens first (log out/in, open the Desktop).", T.warning)
        return
      end
      local lines = {
        "-- TOS language catalog template (every t() key seen this session).",
        "-- Translate the values, set meta.code/name, save as /usr/lang/<code>.lang,",
        "-- then run `lang <code>`. Untranslated keys keep their English default.",
        "-- An admin can write there directly, or ship the catalog as a package.",
        "return {",
        '  meta = { code = "xx", name = "Language name" },',
        "  strings = {",
      }
      for _, e in ipairs(keys) do
        lines[#lines + 1] = string.format("    [%q] = %q,", e.key, e.default)
      end
      lines[#lines + 1] = "  },"
      lines[#lines + 1] = "}"
      if not canWrite(path) then o("Cannot write: " .. path, T.error); return end
      local okW, wErr = F.writeFile(path, table.concat(lines, "\n") .. "\n")
      if okW then
        o("Template with " .. #keys .. " key(s) -> " .. path, T.highlight)
        refreshBrowser()
      else
        o("Write failed: " .. path, T.error)
        if wErr then o(tostring(wErr), T.dim) end
      end
      return
    end

    -- lang <code>: apply live, persist to the caller's own profile.
    local ok, err = i18nMod.setLanguage(sub)
    if not ok then
      o("Cannot set '" .. tostring(sub) .. "': " .. tostring(err), T.error)
      o("Run 'lang' to list installed catalogs.", T.dim)
      return
    end
    local sess = helpers.sessionOf(S)
    local okP, profileMod = pcall(require, "kernel.profile")
    if okP and profileMod and profileMod.load and profileMod.save then
      local p = profileMod.load(sess)
      p.lang = (i18nMod.language() ~= "en") and i18nMod.language() or nil
      local okSave, sErr = profileMod.save(p, sess)
      if okSave then
        o("Language: " .. i18nMod.language() .. "  (saved to your profile)", T.highlight)
      else
        o("Language set for this session (profile save failed: " .. tostring(sErr) .. ")", T.warning)
      end
    else
      o("Language: " .. i18nMod.language() .. "  (this session)", T.highlight)
    end
  end

end
