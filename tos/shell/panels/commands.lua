-- SPDX-License-Identifier: GPL-3.0-or-later
-- Copyright (C) 2026 Discover! Interactive
-- ╔══════════════════════════════════════════════════════════╗
-- ║  TOS Shell - Command Dispatcher                          ║
-- ║                                                          ║
-- ║  Used to be one 2200-line file with 60+ commands inline. ║
-- ║  v1.3 split it into three category modules under         ║
-- ║  /tos/shell/panels/commands/:                            ║
-- ║                                                          ║
-- ║    core.lua    the frequently-used commands              ║
-- ║                (help, ls, cat, mem, ps, env, ...)        ║
-- ║    admin.lua   the privileged sysadmin commands          ║
-- ║                (flash, theme, useradd, mount, ...)       ║
-- ║    pkg.lua     the package manager's three names         ║
-- ║    extras.lua  the rarely-used / heavy commands          ║
-- ║                (lua, disk, deploy, redstone, chat, ...)  ║
-- ║                                                          ║
-- ║  Lazy-load: a category is `require`d the first time one  ║
-- ║  of its commands is accessed. On a typical session that  ║
-- ║  uses only fs + system commands, admin and extras never  ║
-- ║  parse — saving the Lua compile cost (~600 LOC each) and ║
-- ║  the 60+ closures they would otherwise allocate.         ║
-- ║                                                          ║
-- ║  Aliases (C.dir = C.ls, C.rs = C.redstone, etc.) live in ║
-- ║  the same category as their target so a single load      ║
-- ║  registers both sides.                                   ║
-- ╚══════════════════════════════════════════════════════════╝

local M = {}

-- ============================================================
-- Command → category map
-- ============================================================
-- Every name the shell can dispatch through C[name] must have
-- an entry here, INCLUDING aliases. The values are category file
-- names (without .lua extension) under shell.panels.commands.
--
-- Keep in sync with the actual C.* assignments in each subfile.

-- ─────────────────────────────────────────────────────────────
-- Unified registry (CORE 5)
-- ─────────────────────────────────────────────────────────────
-- Single source of truth for every command's metadata:
--   category  — file ownership (drives lazy load)
--   tier      — minimum tier the command requires
--                 0 = GUEST   any logged-in user
--                 1 = USER    regular accounts
--                 2 = ADMIN   sysadmin-only
--                 3 = ROOT    root only
--   help      — one-line description (used by `help`, panels search)
--   slow      — true for a builtin that can take seconds (it walks disks or
--               verifies signatures): the shell shows "Running <name>…"
--               while it works, as it does for programs, instead of a
--               frozen prompt. `pkg install --all --dry-run` took 12.7 s
--               on a T3 headless machine with nothing on screen.
--
-- The dispatcher uses `category` for lazy loading; the help/list
-- system uses `tier` + `help` to render per-tier menus. Adding a new
-- command means ONE edit here AND the function body — no third place
-- to forget to update. Tier guards inside command bodies (helpers
-- adminOnly/rootOnly from #SEC C7) remain belt-and-braces.
local REGISTRY = {
  -- ── core: frequently-used commands + aliases ─────────────
  -- `alias = "<canonical>"` marks a second name for the same command:
  -- it still DISPATCHES (the category file assigns both), but helpList
  -- collapses it onto the canonical row ("ls (dir)") so the visible
  -- command surface stays small. (v1.4.0 consolidation pass.)
  help     = { category = "core", tier = 0, help = "Quick help (install-aware); 'man' for detail" },
  man      = { category = "core", tier = 0, help = "Detailed manual page for a command/topic" },
  why      = { category = "core", tier = 0, help = "Explain the last error, an error code (E-402, K4), or what a command needs" },
  screendump = { category = "core", tier = 1, help = "Capture this screen to a text file (for bug reports)" },
  crash    = { category = "core", tier = 2, help = "List/read crash post-mortems saved in /var/crash" },
  about    = { category = "core", tier = 0, help = "OS info: version, codename, hardware summary" },
  -- `ver` was folded into `about` in v1.4.0, but help still advertised it
  -- and the lazy-loader no longer knew the name — so typing it said
  -- "unknown command". Restore it as a proper alias (registry entry maps
  -- the name to the core category + collapses it in help; C.ver = C.about
  -- in core.lua does the dispatch).
  ver      = { category = "core", tier = 0, help = "TOS version info", alias = "about" },
  echo     = { category = "core", tier = 0, help = "Print arguments" },
  -- The intrusive counterpart to echo: a modal dialog on every seat. Tier 1
  -- (not guest) — interrupting everyone at the machine is a real action, and
  -- kernel.notify's rate limits are the floor under it.
  notify   = { category = "core", tier = 1, help = "Raise a dialog box on every seat (the intrusive 'echo')" },
  tutorial = { category = "core", tier = 0, help = "Replay the welcome walkthrough (--reset to see it again at login)" },
  cls      = { category = "core", tier = 0, help = "Clear the screen" },
  clear    = { category = "core", tier = 0, help = "Clear the screen", alias = "cls" },
  cd       = { category = "core", tier = 0, help = "Change directory" },
  ls       = { category = "core", tier = 0, help = "List directory entries" },
  dir      = { category = "core", tier = 0, help = "List directory entries", alias = "ls" },
  pwd      = { category = "core", tier = 0, help = "Print working directory" },
  cat      = { category = "core", tier = 0, help = "Print file contents" },
  type     = { category = "core", tier = 0, help = "Print file contents", alias = "cat" },
  more     = { category = "core", tier = 0, help = "Page through a file" },
  head     = { category = "core", tier = 0, help = "Print the first lines of a file" },
  tail     = { category = "core", tier = 0, help = "Print the last lines of a file: tail [-n N] <file> (watch tail to follow it)" },
  mkdir    = { category = "core", tier = 1, help = "Make a directory" },
  touch    = { category = "core", tier = 1, help = "Create an empty file" },
  compress   = { category = "core", tier = 1, help = "Compress a file with the data card (-> .tcz)" },
  decompress = { category = "core", tier = 1, help = "Restore a .tcz file compressed by 'compress'" },
  rm       = { category = "core", tier = 1, help = "Remove a file (--hard skips trash)" },
  trash    = { category = "core", tier = 1, help = "Per-user trash: list/empty/restore" },
  vault    = { category = "core", tier = 1, help = "Encrypt/decrypt files, tapes, or in-place (passphrase-based)" },
  keychain = { category = "core", tier = 1, help = "Per-user passphrase stash (unlocked with login password)" },
  cp       = { category = "core", tier = 1, help = "Copy a file" },
  mv       = { category = "core", tier = 1, help = "Move/rename a file" },
  find     = { category = "core", tier = 0, slow = true, help = "Find files by name" },
  grep     = { category = "core", tier = 0, help = "Search a file for a pattern" },
  wc       = { category = "core", tier = 0, help = "Count lines/words/bytes" },
  df       = { category = "core", tier = 0, help = "Disk space per mount (with usage bars)" },
  du       = { category = "core", tier = 0, slow = true, help = "Size of a path on disk (recursive)" },
  mem      = { category = "core", tier = 0, help = "Memory report: RAM + swap usage, tier, danger zone" },
  hw       = { category = "core", tier = 0, help = "Hardware inventory: tiers, data card, components" },
  hardware = { category = "core", tier = 0, help = "Hardware inventory", alias = "hw" },
  ps       = { category = "core", tier = 0, help = "List processes (-t as a tree, -v for caps, or one PID)" },
  monitor  = { category = "core", tier = 0, help = "Live System Monitor: processes, services, memory (also Ctrl+T)" },
  top      = { category = "core", tier = 0, help = "Live System Monitor", alias = "monitor" },
  watch    = { category = "core", tier = 0, help = "Open a live, self-updating tab for a command (e.g. watch ps)" },
  history  = { category = "core", tier = 0, help = "Show command history" },
  uptime   = { category = "core", tier = 0, help = "Show kernel uptime" },
  date     = { category = "core", tier = 0, help = "Show date/time (date tz <h> to set offset)" },
  time     = { category = "core", tier = 0, help = "Show date/time", alias = "date" },
  menu     = { category = "core", tier = 1, help = "Adjust the menu bar (show/add/hide/rename/move/reset)" },
  keys     = { category = "core", tier = 0, help = "Show or change TOS's standard keyboard shortcuts" },
  -- (v1.4.0 consolidation: `launcher`/`apps` retired — the Desktop is
  -- the menu surface now; ~/.launcher.cfg entries appear as tiles and
  -- the tape toolbox lives on as `tape-menu`. The launcher ENGINE
  -- stays in shell/launcher.lua for kiosk mode.)
  ["tape-menu"] = { category = "core", tier = 1, help = "Personal command menu from your identity tape (keycard)" },
  desktop  = { category = "core", tier = 0, help = "The Desktop: open it, make shortcuts, arrange the tiles ('desktop help')" },
  clip     = { category = "core", tier = 0, help = "Show, set or clear the text clipboard" },
  settings = { category = "core", tier = 0, help = "Open the Settings app (theme, status bar, desktop, system)" },
  actions  = { category = "core", tier = 0, help = "Find what can be done and do it, without knowing the command" },
  lang     = { category = "core", tier = 0, help = "Show or set the UI language (data catalogs in /usr/lang)" },
  tree     = { category = "core", tier = 0, help = "Show directory tree" },
  whoami   = { category = "core", tier = 0, help = "Show current user" },
  passwd   = { category = "core", tier = 0, help = "Change your password, or (admin) another's" },
  -- sudo is USER+ (guests can't elevate); its own body prompts for the
  -- elevation password and enforces the cap. `sudo setup/off` self-gate root.
  sudo     = { category = "core", tier = 1, help = "Run a command with elevated privileges (sudo <cmd> | -s | -k | setup)" },
  logout   = { category = "core", tier = 0, help = "Log out of this session" },
  -- The two shells, each reachable from the other. Both are tier 0: which
  -- interface you use is not a privilege, and the CLI is specifically what
  -- you want available when the full one is misbehaving.
  cli      = { category = "core", tier = 0, help = "Drop to the command-line shell (same commands, no panels)" },
  tui      = { category = "core", tier = 0, help = "Return to the full panels interface" },
  -- Tier 0 on purpose: helpers.canPowerOff is the rule, and it has to be
  -- reachable by a lone operator of any tier (the low-memory rescue).
  reboot   = { category = "core", tier = 0, help = "Reboot the system" },
  shutdown = { category = "core", tier = 0, help = "Shut the system down" },
  -- `which` answers "three things could own this name — which one runs?"
  -- (built-in vs package command vs /usr/bin program). Sibling to `why`,
  -- which answers "and why was I refused?".
  which    = { category = "core", tier = 0, help = "Show what a command name resolves to (built-in, package, or program)" },
  -- `open` is which's sibling for FILES: which program suits this one,
  -- ranked by rule (shell/open.lua), and the operator's say over it.
  open     = { category = "core", tier = 0, help = "Open a file in the program that suits it ('open with' says why)" },
  alias    = { category = "core", tier = 0, help = "Per-user command aliases: 'alias' lists, 'alias ll ls -l' defines" },
  unalias  = { category = "core", tier = 0, help = "Remove a command alias" },
  env      = { category = "core", tier = 0, help = "Show environment variables" },
  export   = { category = "core", tier = 0, help = "Set an environment variable" },
  set      = { category = "core", tier = 0, help = "Set an environment variable", alias = "export" },

  -- ── admin: privileged commands ───────────────────────────
  kill     = { category = "admin", tier = 2, help = "Kill a process by PID (-t: and what it started)" },
  fg       = { category = "admin", tier = 2, help = "Bring a process to foreground" },
  -- srm is the front door over doctor + verify + the boot fixer pass, and the
  -- only command that can report a POST fault the EEPROM half caught. Tier 1
  -- because status/scan/health are read-only; baseline/repair/restore
  -- self-gate to admin in-body (same split `optimize` uses).
  srm      = { category = "admin", tier = 1, slow = true, help = "System Repair & Maintenance: status/scan/repair/baseline (front door for doctor+verify)" },
  verify   = { category = "admin", tier = 2, slow = true, help = "File integrity vs the manifest (vs 'doctor' = runtime health)" },
  doctor   = { category = "admin", tier = 1, slow = true, help = "Runtime health: memory/disk/services/power/security ('verify' = files)" },
  backup   = { category = "admin", tier = 2, slow = true, help = "Snapshot/inspect/restore a directory tree" },
  pkg      = { category = "pkg", tier = 1, slow = true, help = "Package manager: list/search/install/upgrade/outdated/uninstall/enable/disable/make-disk" },
  install  = { category = "pkg", tier = 2, help = "Install a package (shortcut for 'pkg install')", alias = "pkg" },
  uninstall = { category = "pkg", tier = 2, help = "Remove a package (shortcut for 'pkg uninstall')", alias = "pkg" },
  diag     = { category = "admin", tier = 1, help = "Runtime health", alias = "doctor" },
  optimize = { category = "admin", tier = 1, help = "Optimizations: power profile, display buffer, time slices, disk swap" },
  --! `swap` came BACK as a command after v1.4.0, when an operator used the
  --! folded-in form and reported it reads wrong ("optimize swap status"
  --! parses as optimising a status). Same function, two names; the
  --! subcommand stays so nothing that documented it breaks.
  swap     = { category = "admin", tier = 1, help = "Disk swap ('slow RAM' on /var/swap): status/keys/now/clear/on/off/auto" },
  bootsettings = { category = "admin", tier = 2, help = "Edit boot profile/verbosity/toggles (DEL during boot = visual editor)" },
  kiosk    = { category = "admin", tier = 2, help = "Kiosk-mode info (log in as 'kiosk' to activate)" },
  profile  = { category = "core",  tier = 0, help = "Per-user profile (theme, env, startup, prompt)" },
  programs = { category = "admin", tier = 2, help = "List installed executables" },
  log      = { category = "admin", tier = 2, help = "Show recent kernel log" },
  bg       = { category = "admin", tier = 2, help = "Run a script in the background" },
  run      = { category = "admin", tier = 2, help = "Run a Lua file directly" },
  lua      = { category = "extras", tier = 3, help = "Run Lua code, or open the Lua REPL (root only)" },
  edit     = { category = "admin", tier = 2, help = "Open a file in the editor" },
  flash    = { category = "admin", tier = 3, help = "Flash a BIOS to EEPROM (root only)" },
  protect  = { category = "admin", tier = 3, help = "Stand down protected-path guards for this session (root only)" },
  reclaim  = { category = "admin", tier = 3, help = "Remove leftover OpenOS files after installing over it (root only)" },
  users    = { category = "admin", tier = 2, help = "List users (tier-filtered)" },
  -- Root, not admin: each body calls rootOnly, and always has. The registry
  -- said 2, so `help` showed an admin a command that then refused them.
  -- (test_command_gate_tiers.lua; TODO: WHO MAY MANAGE ACCOUNTS)
  -- Admin here so the executor lets an admin reach the body, whose gate is
  -- the operator's setting: root only unless `users manage admins`, and then
  -- an admin touches ordinary accounts only. (admin.lua, accountsGate)
  useradd  = { category = "admin", tier = 2, help = "Create a new user (root; admins if allowed)" },
  userdel  = { category = "admin", tier = 2, help = "Delete a user (root; admins if allowed)" },
  usermod  = { category = "admin", tier = 2, help = "Modify a user (root; admins if allowed)" },
  lsdev    = { category = "admin", tier = 1, help = "List connected components (devices)" },
  devices  = { category = "admin", tier = 1, help = "List connected components", alias = "lsdev" },
  mount    = { category = "admin", tier = 2, help = "Mount a disk" },
  umount   = { category = "admin", tier = 2, help = "Unmount a path" },
  jbod     = { category = "admin", tier = 2, help = "Disk pooling: combine several disks into one mount (opt-in)" },
  netfs    = { category = "admin", tier = 2, help = "Remote shares: mount a directory exported by another TOS machine" },
  theme    = { category = "admin", tier = 1, help = "Pick a preset theme for yourself (custom colours admin-only)" },
  colors   = { category = "admin", tier = 1, help = "Pick a theme", alias = "theme" },
  service  = { category = "admin", tier = 1, help = "Start/stop/restart/list rc.d services" },
  cron     = { category = "admin", tier = 2, help = "Manage cron jobs" },  -- #SEC M-9 — matches in-body adminOnly gate (was 1)

  -- ── extras: rare / heavy commands + aliases ──────────────
  redstone = { category = "extras", tier = 1, help = "Redstone I/O (requires peripheral.redstone cap)" },
  rs       = { category = "extras", tier = 1, help = "Redstone I/O", alias = "redstone" },
  robot    = { category = "extras", tier = 1, help = "Robot control (requires peripheral.robot cap)" },
  inventory = { category = "extras", tier = 1, help = "Inventory control (requires peripheral.inventory cap)" },
  inv      = { category = "extras", tier = 1, help = "Inventory control", alias = "inventory" },
  component = { category = "extras", tier = 2, help = "Generic component invocation" },
  compat   = { category = "extras", tier = 0, help = "OpenOS compat layer status" },
  overlay  = { category = "extras", tier = 3, help = "Copy-on-write root: keep writes on another disk, then merge or forget them" },
  strip    = { category = "extras", tier = 3, help = "Take a feature group (network, internet, jbod, i18n, cluster) off this machine, or put it back" },
  disk     = { category = "extras", tier = 2, help = "Removable disks: list/info/eject (install from one = 'pkg install', pooling = 'jbod', space = 'df')" },
  drive    = { category = "extras", tier = 1, slow = true, help = "Unmanaged (raw) drives: list/info/format/mount/check/defrag (needs 'blockfs')" },
  tape     = { category = "extras", tier = 1, help = "Tape archive (via the tape package)" },
  deploy   = { category = "extras", tier = 3, slow = true, help = "Create install disk from running system" },
  chat     = { category = "extras", tier = 1, help = "Network chat" },
  mail     = { category = "extras", tier = 1, help = "Mesh email (needs the 'mail' add-on): 'mail' opens the inbox; mail send/read/delete" },
  helper   = { category = "extras", tier = 0, help = "What you usually do now, to run at one key (needs the 'helper' add-on; learns as you use it)" },
  intercom = { category = "extras", tier = 1, help = "Announcement system (needs the 'intercom' add-on): say/play a tape cue + broadcast it" },
  -- Base-image wizard, present whether or not either cluster package is: its
  -- first job is telling you WHICH one this machine needs. Not named
  -- `cluster` — a registry name shadows /usr/bin, which would break the
  -- Master's own CLI once cluster-master is installed.
  ["cluster-setup"] = { category = "extras", tier = 3, help = "Set this machine up as a cluster Master or Manager (guided; works before anything is installed)" },
  rbmk     = { category = "extras", tier = 1, help = "RBMK reactor supervisor (needs the 'rbmk-control' add-on): survey/status/limits/scram/skala/wall/guard" },
  rsh      = { category = "extras", tier = 2, help = "Remote shell client" },
  scp      = { category = "extras", tier = 2, help = "Network file copy" },
  -- Second names, and tier 2 like the commands they name. These were
  -- /usr/bin programs that never reached the network; working as they stood
  -- they would have given remote execution to users `rsh` keeps it from.
  ssh      = { category = "extras", tier = 2, help = "Remote shell client", alias = "rsh" },
  share    = { category = "extras", tier = 2, help = "Network file copy", alias = "scp" },
  screen   = { category = "extras", tier = 1, help = "Seat/screen info; 'screen res <auto|max|WxH>' sets resolution" },
  -- ext stubs (lazy-load via shell.ext on first use):
  net      = { category = "extras", tier = 1, help = "Network admin (trust, peers, servers, ports)" },
  ping     = { category = "extras", tier = 1, help = "Network ping" },
  hostname = { category = "extras", tier = 0, help = "Show device type + hostname; 'hostname <name>' sets it (admin)" },
  config   = { category = "extras", tier = 2, help = "Show /etc/tos.cfg, the machine's settings (read-only)" },
  battery  = { category = "extras", tier = 0, help = "Power management info" },
  internet = { category = "extras", tier = 1, help = "Internet card: status, a test fetch, and the machine-wide on/off" },
  audio    = { category = "extras", tier = 1, help = "Audio feedback controls" },
}

-- ============================================================
-- Install-aware help: per-command dependency tokens
-- ============================================================
-- A built-in is hidden from `help` (and the run path can warn) when its
-- dependency isn't present on THIS machine — so you never see `chat`
-- without a modem or `tape` without the module. Module/package commands
-- are already dynamic (they only exist when installed), so this table
-- only needs to gate the optional built-ins. Tokens:
--   "net"/"swap"/"audio"/"compat"/"cluster" — that subsystem is loaded
--   "component:<type>"  — an OC component of <type> is attached
--   "module:<name>"     — a module/package providing <name> is installed
--   "inventory"         — any inventory-ish peripheral
local NEEDS = {
  net = "net", ping = "net", chat = "net", rsh = "net", scp = "net",
  ssh = "net", share = "net",
  -- Mail is an ADD-ON. The base image keeps only the privileged stub that
  -- hands the package the shell's display and session (see extras.lua), and
  -- must not ADVERTISE mail until the package is actually installed — no
  -- tile, no help row, nothing. Both tokens: the package to exist, the
  -- network to carry it.
  mail = { "module:mail", "net" },
  helper = "module:helper",
  -- The Intercom needs the mesh to tell anyone; a tape drive only adds the
  -- voice, so it is `net` (not the drive) that it wants besides the package.
  intercom = { "module:intercom", "net" },
  -- `swap` is a command again (post-1.4.0), so it keys a real name once more:
  -- the row is hidden on a box with no swap store rather than advertising
  -- a command whose every subcommand answers "Swap not available".
  -- core.lua's help also asks needMet("swap") directly for the same reason.
  swap = "swap",
  audio = "audio", compat = "compat", jbod = "jbod",
  -- netfs is useless without a mesh: both halves (serving an export,
  -- mounting someone else's) are network operations.
  netfs = "net",
  compress = "component:data", decompress = "component:data",
  redstone = "component:redstone", rs = "component:redstone",
  robot = "component:robot",
  inventory = "inventory", inv = "inventory",
  tape = "module:tape",
  ["tape-menu"] = "component:tape_drive",
  -- Hidden from `help` on the overwhelming majority of machines, which
  -- have no internet card. `pkg fetch` is gated by the same hardware, but
  -- stays visible under `pkg` because that is where an operator goes
  -- looking for it.
  internet = "component:internet",
}
M.NEEDS = NEEDS

--- Is a `needs` token satisfied on the live system? Fails OPEN on an
--- unknown token so a typo never hides a real command.
function M.needMet(token)
  if not token then return true end
  -- A command can depend on more than one thing at once. `mail` is the case
  -- that forced it: it needs the PACKAGE installed to exist at all, and a
  -- network to be any use. It was gated on the network alone, so vanilla TOS
  -- showed a Mail tile on every networked box and answered a click with "not
  -- installed" — the base image advertising a package it does not have.
  -- Every token in a list must hold.
  if type(token) == "table" then
    for _, t in ipairs(token) do
      if not M.needMet(t) then return false end
    end
    return true
  end
  local TOS = _G._TOS or {}
  if token == "net"     then return TOS.net     ~= nil end
  if token == "swap"    then return TOS.swap    ~= nil end
  if token == "jbod"    then return TOS.jbod    ~= nil end
  if token == "audio"   then return TOS.audio   ~= nil end
  if token == "compat"  then return TOS.compat  ~= nil end
  if token == "cluster" then return TOS.cluster_worker ~= nil end
  local ctype = token:match("^component:(.+)$")
  if ctype then
    local ok, component = pcall(require, "component")
    if not ok then return false end
    for _ in component.list(ctype) do return true end
    return false
  end
  if token == "inventory" then
    local ok, component = pcall(require, "component")
    if not ok then return false end
    for _, t in ipairs({ "inventory_controller", "transposer", "tank_controller" }) do
      for _ in component.list(t) do return true end
    end
    return false
  end
  local mod = token:match("^module:(.+)$")
  if mod then
    --! Only where a package could be: reading a field of TOS.pkg loads the
    --! package manager, about 116 KB that stays. Every look at the tiles and
    --! every `help` paid that for the word "mail". (test_no_pkg_for_typos.lua)
    local okH, helpers = pcall(require, "shell.panels.helpers")
    if okH and helpers.mayHavePackages and not helpers.mayHavePackages() then return false end
    return (TOS.pkg and TOS.pkg.info and TOS.pkg.info(mod)) ~= nil
  end
  return true
end

--- Commands visible to `viewerTier` on THIS machine, grouped by category.
--- Filters by tier AND live availability. Each entry: { name, help, manual }.
--- Alias entries collapse onto their canonical row — "ls (dir)" — so a
--- dozen second names stop doubling the visible surface (v1.4.0).
function M.helpList(viewerTier)
  viewerTier = viewerTier or 0
  -- Gather alias names per canonical first.
  local aliasesOf = {}
  for name, meta in pairs(REGISTRY) do
    if meta.alias then
      aliasesOf[meta.alias] = aliasesOf[meta.alias] or {}
      table.insert(aliasesOf[meta.alias], name)
    end
  end
  local groups = { core = {}, admin = {}, extras = {} }
  for name, meta in pairs(REGISTRY) do
    if not meta.alias
       and (meta.tier or 0) <= viewerTier and M.needMet(NEEDS[name]) then
      local disp = name
      if aliasesOf[name] then
        table.sort(aliasesOf[name])
        disp = name .. " (" .. table.concat(aliasesOf[name], ", ") .. ")"
      end
      -- pkg.lua is a file of its own to load, and an admin command to read.
      local g = groups[meta.category == "pkg" and "admin" or meta.category] or groups.extras
      g[#g + 1] = { name = disp, help = meta.help, manual = meta.manual }
    end
  end
  for _, g in pairs(groups) do
    table.sort(g, function(a, b) return a.name < b.name end)
  end
  return groups
end

--- A single command's registry metadata: { category, tier, help, manual }, or
--- nil for an unknown name. Used by `help <cmd>` to give EVERY command a focused
--- help entry (one-liner + tier + category) even without a bespoke man page.
function M.entry(name)
  return name and REGISTRY[name] or nil
end

-- Back-compat: derive the old CATEGORY view from REGISTRY so callers
-- that haven't migrated to the registry yet still work.
local CATEGORY = setmetatable({}, {
  __index = function(_, k) local e = REGISTRY[k]; return e and e.category or nil end,
  __pairs = function()
    return function(_, k)
      local nk, ne = next(REGISTRY, k)
      while nk and not ne.category do nk, ne = next(REGISTRY, nk) end
      if nk then return nk, ne.category end
    end
  end,
})

-- ============================================================
-- M.build(S, deps) -> C
-- ============================================================
-- Returns a metatable-backed command table. The first access to
-- C.someCmd triggers loading of the relevant category subfile,
-- which registers all of that category's commands (and aliases).
-- Subsequent accesses hit the underlying table directly.
--
-- If a name isn't in CATEGORY (typo, deleted command, module-
-- registered command), __index returns nil and the shell's exec
-- path can fall through to the modules.getCommand path.

function M.build(S, deps)
  local C        = {}    -- the actual command table (lazy-populated)
  local loaded   = {}    -- category name → true once registered

  -- An out-of-memory failure is TRANSIENT — `core.lua` is a large file and
  -- reading it needs a big contiguous buffer, which can fail on a minimal box
  -- (e.g. a T1 GPU with no data card sitting at ~250KB free). Distinguish it
  -- from a real (code) load error so we can (a) nudge a GC and retry, and
  -- (b) NOT cache the failure: a later access, once RAM frees up, self-heals.
  local function isOOM(err)
    err = tostring(err or ""):lower()
    return err:find("memory", 1, true) ~= nil or err:find("buffer alloc", 1, true) ~= nil
  end
  local function nudgeGC()
    -- Prefer the kernel's guarded GC (it knows whether the host exposes
    -- collectgarbage); fall back to a local guarded call.
    local K = _G._TOS and _G._TOS.kernel
    if K and K.gc then pcall(K.gc); return end
    if type(collectgarbage) == "function" then pcall(collectgarbage, "collect") end
  end

  --! Give a category back. Nothing did this before: once a category was
  --! require()d it sat in package.loaded for the life of the boot, and
  --! the three of them are 268 KB of SOURCE (admin 112K, core 100K,
  --! extras 56K) before Lua compiles them. Anything that iterates the
  --! command table -- `help`, tab-completion, the app launcher, via the
  --! __pairs below -- pulls in all three at once and they never leave.
  --!
  --! Safe precisely because loading is lazy and idempotent: the next
  --! access to any command in an evicted category loads it again. The
  --! cost of being wrong is a reload, not a broken command.
  --!
  --! `keep` is the category we are trying to make room FOR, so evicting
  --! never throws away the thing being asked for.
  --! A file another seat's shell loaded, or one that has ended, goes as well:
  --! nobody else gives that one back. (test_logout_gives_room.lua)
  --!
  --! With them go the modules only they use, and what only the boot and the
  --! login used. Those stayed: on a 1 MB machine `pkg list` left 155 KB free
  --! with every category gone, `core` needs more than that to load, and every
  --! command in it was out of reach until a reboot (headless, 2026-12-25).
  --! Only modules that keep nothing between two calls may be named here:
  --! whoever is in one goes on with it, and the next caller gets another copy.
  local COMPANIONS = { "shell.filemove", "kernel.monitor", "kernel.pipe",
                       "shell.tutorial", "kernel.sysinfo", "kernel.diag",
                       "shell.panels.home", "shell.panels.ui" }
  local function releaseCategories(keep)
    local freed = 0
    for name in pairs(package.loaded) do
      local cat = name:match("^shell%.panels%.commands%.(%w+)$")
      if cat and cat ~= keep then
        package.loaded[name] = nil
        loaded[cat] = loaded[cat] or false
      end
    end
    for cat in pairs(loaded) do
      if cat ~= keep then loaded[cat] = nil; freed = freed + 1 end
    end
    --! The command table itself still holds every function the evicted
    --! module registered, and those closures are what pin the chunk in
    --! memory -- dropping only package.loaded would free nothing at all.
    if freed > 0 then
      for name, cat in pairs(CATEGORY) do
        if cat ~= keep and not loaded[cat] then C[name] = nil end
      end
    end
    local came = false
    --! `help` asks the Home screen what its keys are called, at the command
    --! line too, and those 35 KB then stayed. Not while a seat has the full
    --! interface up: that is its screen, and a second copy would cost more.
    for _, name in ipairs(COMPANIONS) do
      if package.loaded[name] and not (package.loaded["shell.panels"] and name:find("panels")) then
        package.loaded[name], came = nil, true
      end
    end
    if freed > 0 or came then nudgeGC() end
    return freed
  end
  --! Nor only when something has already failed. On a cluster Master with the
  --! most memory OpenComputers allows, typing `pkg`, `net` and `service` once
  --! each left a third of it holding command files until the next reboot. With
  --! clusterd running 90 KB was free, and `cluster submit` could not evaluate
  --! a 9 KB job file (headless, 2026-12-24). So they go when memory is short:
  --! before a program starts (S.roomForProgram, the executor), and when nobody
  --! has typed a command for a while, for the services that go on working.
  --! (test_commands_give_room.lua)
  local IDLE = 10                                 -- seconds
  local function short()
    local okC, c = pcall(require, "computer")
    if not (okC and type(c) == "table" and c.freeMemory and c.totalMemory) then return false end
    local eighth = c.totalMemory() / 8            -- 256 KB of 2 MB
    return require("kernel.hal").freeMemory(eighth) < eighth
  end
  function S.roomForProgram()
    return short() and releaseCategories() or 0
  end
  local watching
  local function watch()
    local E = package.loaded["kernel.event"]
    if watching or not (type(E) == "table" and E.interval and E.cancelTimer) then return end
    watching = E.interval(IDLE, function()
      local idle = require("computer").uptime() - (S.lastCommandAt or 0)
      if next(loaded) and idle >= IDLE and short() then releaseCategories() end
      if not next(loaded) then E.cancelTimer(watching); watching = nil end
    end, "shell.commands")
  end
  -- On this seat's state, for a command that runs short loading a module of
  -- its own (helpers.requireRoomy).
  --! #MEM: and nowhere else. This module had a copy too, and with it the last
  --! seat's commands, state and tabs until the next shell started: 670 KB
  --! after an editor ran out of memory, held while the login tried to come
  --! back. (test_crash_recovers_login.lua)
  S.releaseCommands = releaseCategories
  --- This interface ends, and another may follow in the same session.
  --! The timer above held the whole of the last one, commands and all, until
  --! nobody had typed for ten seconds: on 1 MB, 220 KB that `tui` was short
  --! of. (Headless machine, 2026-12-25; test_commands_give_room.lua)
  function S.commandsEnd()
    local E = package.loaded["kernel.event"]
    if watching and E then E.cancelTimer(watching) end
    watching = nil
    local hal, room = package.loaded["kernel.hal"], 512 * 1024
    if hal and hal.freeMemory(room) < room then releaseCategories() end
  end

  local function loadCategory(cat)
    if loaded[cat] then return end
    --! Not only after it has failed: on 1 MB, `log` after `mem` read a second
    --! file into the last 20 KB, and that did not fail as an error here but
    --! stopped the machine ("Unrecoverable Error: not enough memory"; headless,
    --! 2026-12-25). Loaded, a file takes 1.6 times its size as the machine
    --! counts (140 KB for core), and more while it is read; with less than
    --! that it is not tried at all.
    local fs = _G._TOS and _G._TOS.fs
    local okS, size = pcall(function() return fs.size("/tos/shell/panels/commands/" .. cat .. ".lua") end)
    local hal = package.loaded["kernel.hal"]
    local ok, mod = true, nil
    if okS and type(size) == "number" and hal then
      local need = math.floor(2.4 * size) + 48 * 1024
      if hal.freeMemory(need) < need then
        releaseCategories(cat)
        need = math.floor(1.6 * size)
        if hal.freeMemory(need) < need then ok, mod = false, "not enough memory" end
      end
    end
    local tried = ok
    if tried then ok, mod = pcall(require, "shell.panels.commands." .. cat) end
    if not ok and tried and isOOM(mod) then
      --! Out of memory, and the likeliest thing holding it is the OTHER
      --! command categories -- which are reloadable. Give them back
      --! before retrying, so a low-memory box loses a reload rather than
      --! losing half its commands. A GC alone cannot free them: they are
      --! live references, not garbage.
      releaseCategories(cat)
      ok, mod = pcall(require, "shell.panels.commands." .. cat)
    end
    if not ok and tried and isOOM(mod) then
      -- Still short: nothing left to evict, so fall back to the GC nudge.
      nudgeGC()
      ok, mod = pcall(require, "shell.panels.commands." .. cat)
    end
    if not ok then
      local oom = isOOM(mod)
      local logMod = (S.K and S.K.getLog and S.K.getLog()) or nil
      if logMod and logMod.warn then
        logMod.warn("commands", "Failed to load category '" .. cat .. "': " .. tostring(mod))
      end
      -- Surface a plain-English reason in the shell so the operator doesn't see
      -- bare "command not found" for every core command and assume the install
      -- is broken. For an OOM, leave the category UNcached so the next command
      -- retries after memory frees (reboot / closing tabs); for a genuine code
      -- error, cache it (retrying won't help) to avoid a per-keystroke retry storm.
      if oom then
        local kb = ""
        -- This file requires nothing at the top (it is the dispatcher, and
        -- staying import-free is what keeps it cheap to load), so `computer`
        -- was a nil GLOBAL here and the `if` never fired: the free-RAM figure
        -- — the one number that tells an operator how much they need to free
        -- — was silently absent from every OOM message. Ask for it here.
        -- (test_global_leaks.lua)
        local okC, computer = pcall(require, "computer")
        if okC and computer and computer.freeMemory then
          -- Without the garbage the failed load has just made: "1KB free" with 156 free.
          local left = hal and hal.freeMemory() or computer.freeMemory()
          kb = string.format(" (%dKB free)", math.floor(left / 1024))
        end
        -- Below TOS's floor no amount of closing tabs frees enough: say what
        -- will help. (bootcfg.FLOOR_KB, test_below_floor.lua)
        local bcfg = package.loaded["kernel.bootcfg"]
        local have = type(bcfg) == "table" and bcfg.belowFloor and bcfg.belowFloor()
        local advice = have
          and string.format(" — this machine has %d KB and TOS needs %d KB: add memory.",
            have, bcfg.FLOOR_KB)
          or not S.isCLI and " — type 'cli': the command line leaves room for them."
          or " — free RAM (close tabs / reboot) and they'll load on next use."
        S.lastOut = { "'" .. cat .. "' commands need more memory than is free" .. kb
          .. advice, (S.T and S.T.error) or nil }
      else
        loaded[cat] = true
      end
      return
    end
    -- Each subfile returns a registration function.
    local rok, rerr = pcall(mod, C, S, deps)
    if not rok then
      local logMod = (S.K and S.K.getLog and S.K.getLog()) or nil
      if logMod and logMod.warn then
        logMod.warn("commands", "Category '" .. cat .. "' register error: " .. tostring(rerr))
      end
    end
    loaded[cat] = true
    watch()
  end

  --! RESCUE COMMANDS -- the escape hatch must not need the thing that broke.
  --!
  --! `reboot`, `shutdown` and `help` all live in the `core` category, which
  --! is the biggest command file in the tree. On a tight box it is exactly
  --! the file that fails to load: reading it wants a large contiguous
  --! buffer, and a machine at ~56 KB free has not got one. The operator was
  --! then told to "free some memory and try again" -- by freeing memory, or
  --! rebooting. Which is the command that just failed. Reported from a real
  --! machine, and it is a trap, not a message problem: the advice was
  --! correct and impossible to follow.
  --!
  --! So these four are served from HERE, out of the dispatcher, which is
  --! already loaded by the time any of this can happen. They are used only
  --! when the real one is absent, so the full versions win whenever they
  --! exist and this costs nothing on a healthy box. Deliberately minimal:
  --! every line of them is a line that has to work when nothing else does.
  --! (test_lowmem_rescue.lua)
  local RESCUE = {}
  do
    local function err(o, msg) o(msg, (S.T and S.T.error) or nil) end
    local function dim(o, msg) o(msg, (S.T and S.T.dim) or nil) end

    --! The seat's USER tier, failing closed. Not S.tier: that field is the
    --! GPU tier (state.lua, cli.lua), so the fallback below used to let any
    --! user power the box off from a Tier 2 or 3 screen. Not S.userTier
    --! either: panels seeds it to 3 until the session resolves.
    local function seatTier()
      if S and S.U and S.st and S.U.getSession then
        local okS, s = pcall(S.U.getSession, S.st)
        if okS and type(s) == "table" and type(s.tier) == "number" then return s.tier end
      end
      return 0
    end

    -- The same gate the real commands use, with a fallback that does not
    -- need a module load: helpers is normally already in package.loaded, but
    -- "normally" is not a safety argument when we are here because a load
    -- failed. Never fails OPEN -- an unresolvable tier denies.
    local function mayPowerOff(o)
      local okH, helpers = pcall(require, "shell.panels.helpers")
      if okH and helpers and helpers.canPowerOff then
        local ok, reason = helpers.canPowerOff(S)
        if not ok then err(o, tostring(reason)); return false end
        return true
      end
      if seatTier() < 2 then
        err(o, "Admin tier required to power off.")
        return false
      end
      return true
    end

    -- Prefer the kernel's clean path (it flushes the log and clears the
    -- dirty bit). Fall back to the raw component call only if the kernel
    -- handle has gone: an unclean restart costs a repair pass next boot,
    -- which is a far better outcome than a machine that cannot be restarted.
    local function power(o, reboot)
      if not mayPowerOff(o) then return end
      dim(o, "(rescue: the core commands could not load, using the built-in)")
      local K = S.K
      if K then
        local fn = reboot and K.reboot or K.shutdown
        if fn then pcall(fn); return end
      end
      local okC, computer = pcall(require, "computer")
      if okC and computer and computer.shutdown then
        dim(o, "(kernel handle missing -- restarting without a clean flush)")
        pcall(computer.shutdown, reboot and true or false)
      else
        err(o, "Cannot reach the power controls at all.")
      end
    end

    RESCUE.reboot   = function(_, o) power(o, true) end
    RESCUE.cli = function(_, o)
      if S.isCLI then dim(o, "You are already at the command line.") else S._exitTo = "cli" end
    end
    RESCUE.shutdown = function(_, o) power(o, false) end

    -- The registry is a plain table in this file, so `help` can list every
    -- command without loading a single category.
    RESCUE.help = function(_, o)
      err(o, "Command help is running in rescue mode: the full listing needs")
      err(o, "memory that is not free. Names only, from the registry.")
      local groups = M.helpList(seatTier())
      for _, cat in ipairs({ "core", "admin", "extras" }) do
        local g = groups[cat]
        if g and #g > 0 then
          local names = {}
          for _, e in ipairs(g) do names[#names + 1] = (e.name:match("^%S+") or e.name) end
          local line, W = "", (S and S.W or 80) - 2
          for _, n in ipairs(names) do
            if #line + #n + 2 > W then dim(o, line); line = "" end
            line = (line == "" ) and ("  " .. n) or (line .. "  " .. n)
          end
          if line ~= "" then dim(o, line) end
        end
      end
      dim(o, "'reboot' and 'shutdown' work from here too.")
    end

    -- How bad is it? The number that decides whether to close a tab or
    -- reboot, and it is one component call.
    RESCUE.mem = function(_, o)
      local okC, computer = pcall(require, "computer")
      if not (okC and computer and computer.freeMemory) then
        err(o, "Memory figures unavailable."); return
      end
      local hal   = package.loaded["kernel.hal"]
      local free  = hal and hal.freeMemory() or computer.freeMemory()
      local total = computer.totalMemory and computer.totalMemory() or 0
      o(string.format("Free: %dK of %dK  (rescue reading)",
        math.floor(free / 1024), math.floor(total / 1024)),
        (S.T and S.T.warning) or nil)
    end
  end

  local all = setmetatable({}, {
    __index = function(_, name)
      local cat = CATEGORY[name]
      if not cat then return nil end
      loadCategory(cat)
      -- After load, the command lives in C. If it didn't (mismatch
      -- between CATEGORY map and actual subfile contents), return
      -- nil — shell handles missing commands gracefully.
      local fn = C[name]
      if fn then return fn end
      -- The category is not there. If this is one of the commands an
      -- operator needs to GET OUT of that, hand back the built-in rather
      -- than nil: nil is what turned a low-memory box into an unrebootable
      -- one. Checked after the real lookup, so a loaded category always wins.
      return RESCUE[name]
    end,
    __newindex = function(_, k, v)
      -- Allow direct sets (e.g. modules registering ad-hoc commands).
      C[k] = v
    end,
    -- Lua 5.3+ honors __pairs; older versions ignore it, in which
    -- case `pairs(C-via-dispatcher)` only sees already-loaded
    -- categories. The shell doesn't rely on full iteration, but
    -- make it correct when supported by force-loading first.
    __pairs = function()
      local seen = {}
      for _, cat in pairs(CATEGORY) do
        if not seen[cat] then seen[cat] = true; loadCategory(cat) end
      end
      return pairs(C)
    end,
  })
  --! For a command that runs another by name. The table a category is handed
  --! holds only what has been loaded: `watch net peers`, the example in
  --! watch's own help, was an unknown command until some admin command had
  --! been typed. (test_watch_no_questions.lua)
  deps.command = function(name) return all[name] end
  return all
end

-- ============================================================
-- M.commandNames() -> array of all known command names
-- ============================================================
-- Static list — doesn't trigger any category loads. Use this for
-- tab completion, help-list rendering, etc., when you need the
-- full set without paying the load cost.

function M.commandNames()
  local out = {}
  for name in pairs(CATEGORY) do out[#out + 1] = name end
  table.sort(out)
  return out
end

return M
