
local O,A,P,Q,G,R,C,S,H,I,T,U,V,D,J="  Examples:","  Subcommands:","Keychain is locked.","Language: ","No such file: ","Write failed: ","[^/]+$","function","kernel.pkg","kernel.process","kernel.proctree","recursive","shell.keys","shell.panels.commands","timezone"local K=require("computer")local E=require("component")
local z=require("shell.panels.helpers")local L=function()end
do local b,a=pcall(require,I)if b and a and a.yieldCooperative then
L=a.yieldCooperative end end;local function B()local a,b=pcall(require,"shell.panels.home")
return(a and b)or nil end;local function M(a)local b=B()return
b and b.cycleKeyLabel(a)or"F2"end
local function W(a)
local b=B()if b and b.enabled(a)then
return b.viewKeyLabel(a).."  Tiles / files "end;return"F2  Next tab      "end
local function N(a)local e=B()local d,b=pcall(require,V)if not(d and b)then
return"Copy Ctrl+Insert  Cut ^X  Paste ^V"end;local c=a and a.who or nil;return
"Copy "..
b.label("copy",c).."  Cut "..
b.label("cut",c).."  Paste "..b.label("paste",c)end
local function F(a)local c,b=pcall(require,V)return
(c and b and b.quitHint)and b.quitHint(a and a.who or
nil)or"^Q"end
local function X(a)local b=M(a)return b..
string.rep(" ",math.max(1,12-#b)).."Next tab   "end
return
function(b,a,c)local i,al,n,e,q,f=a.K,a.E,a.P,a.F,a.D,a.U;local r,ad=a.SC,a.NM;local d=a.T;local ae=a.tier;local g=c.rp
local t=c.openViewTab;local am=c.openEditTab;local k=c.refreshBrowser;local h=c.canRead;local m=c.canWrite
local an=c.canAccess;local x=c.rootOnly;local s=c.adminOnly;local ao=c.makeProgramEnv;local l=z.fmtSz;local ap=function(aq)return
z.expandBuf(a,aq)end;local j=c.promptInput
local function o(aq,ar,as)
b[aq]=function(au,at)local av,aw=pcall(require,
"shell.panels."..ar)if not av then
at("'"..aq..
"' is not on this system, or there is no memory for it.",d.error)return end;package.loaded["shell.panels."..ar]=
nil;return aw(a,z,au,at,g,c,as)end end
b.help=function(ar,aq)local as=ar and ar[1]and ar[1]:lower()
if as=="cp"or
as=="copy"then aq("cp [-f] <source...> <dest>",d.title)
aq("  Copy a file or folder, or several into a folder.",d.fg)
aq("  A file that is already there is left alone unless you add -f.",d.fg)
aq("  Paths starting with / are absolute; others are relative to cwd.",d.fg)aq(O,d.dim)aq("    cp a.txt b.txt docs",d.dim)
aq("    cp notes.txt /public/notes_bak.txt",d.dim)aq("    cp /etc/cfg.conf /tmp/cfg.conf",d.dim)
aq("  Tip: Use F5 in the browser for clipboard-style copy.",d.highlight)elseif as=="mv"then aq("mv [-f] <source...> <dest>",d.title)
aq("  Move or rename a file or folder, or move several into a folder.",d.fg)
aq("  A file that is already there is left alone unless you add -f.",d.fg)aq(O,d.dim)
aq("    mv old.txt new.txt           (rename in cwd)",d.dim)
aq("    mv /tmp/work.lua /root/      (move to dir)",d.dim)elseif as=="cd"then aq("cd [dir]",d.title)
aq("  Change directory. With no argument, goes to your home folder.",d.fg)
aq("  Special paths:  ..  (parent)   ~  (home)   -  (the one before)",d.fg)elseif as=="find"then aq("find [path] [-name pattern]",d.title)
aq("  Search a folder and the folders in it. * and ? stand for any letters;",d.fg)
aq("  a plain word finds every name with it in.",d.fg)aq(O,d.dim)aq("    find /tos -name *.lua",d.dim)
aq("    find /home",d.dim)elseif as=="grep"then aq("grep <pattern> <file>",d.title)
aq("  Search file lines for pattern (plain text, not regex).",d.fg)
aq("  Example:  grep function /tos/shell/init.lua",d.dim)elseif as=="flash"then aq("flash <file>",d.title)
aq("  Write a Lua file to the EEPROM (overwrites BIOS!).",d.fg)
aq("  Prompts for confirmation. Use to install a new BIOS.",d.fg)aq("  Example:  flash /tos/bios.lua",d.dim)elseif as=="edit"then
aq("edit <file>",d.title)
aq("  Open file in editor tab. Creates the file if it doesn't exist.",d.fg)
aq("  Keys:  Ctrl+S = save   Ctrl+Q = close tab   Ctrl+F = find",d.dim)aq("  Ctrl+H = find/replace  Ctrl+Z = undo",d.dim)aq(
"  Select: Shift+arrows.  "..N(a),d.dim)
aq("  With nothing selected, copy/cut take the whole line.",d.dim)
aq("  Use "..M(a).." to switch tabs, F4 to close.",d.dim)elseif as=="run"then aq("run <file> [args...]",d.title)
aq("  Execute a Lua file in the current environment.",d.fg)
aq("  Args are passed as a table in the second argument.",d.fg)elseif as=="tape"then aq("tape [subcommand]",d.title)
aq("  Data storage on Computronics tapes (requires module).",d.fg)
aq("  If the tape package is not installed, shows",d.fg)
aq("  instructions for installing it or building your own.",d.fg)aq("",d.fg)
aq("  Subcommands (when module is active):",d.dim)aq("    detect           List tape drives",d.dim)
aq("    info             Tape size, label, format",d.dim)
aq("    label [name]     Get/set tape label",d.dim)
aq("    store <path>     Archive file/dir to tape",d.dim)
aq("    restore [path]   Restore archive from tape",d.dim)
aq("    list             List archived entries",d.dim)
aq("    dump [off] [len] Hex dump of tape bytes",d.dim)
aq("    erase [full]     Quick or full wipe",d.dim)
aq("    raw read/write   Low-level byte I/O",d.dim)elseif as=="net"then aq("net [subcommand]",d.title)
aq("  Network management (requires modem or linked card).",d.fg)aq("",d.fg)aq(A,d.dim)
aq("    status              Show network status",d.dim)
aq("    discover / scan     Broadcast ping to find peers",d.dim)
aq("    peers / list        List known peers and trust levels",d.dim)
aq("    trust <addr> [full] Elevate peer to KNOWN or TRUSTED",d.dim)aq("    block <addr>        Block a peer",d.dim)
aq("    send <addr> <msg>   Send message to trusted peer",d.dim)aq("",d.fg)
aq("  Related: ping <addr>, hostname [name], chat",d.dim)elseif

as=="pkg"or as=="mod"or as=="module"or as=="modules"or as=="package"or as=="packages"then aq("pkg [subcommand]",d.title)
aq("  Package manager — install and manage add-ons. (Replaces the old",d.fg)
aq("  'mod'/module manager, retired in v1.3.1.)",d.fg)aq("",d.fg)aq(A,d.dim)
aq("    list                List installed packages",d.dim)
aq("    search              List packages on repos + mounted disks",d.dim)
aq("    info <name>         Show a package's details + status",d.dim)
aq("    install [name|dir]  By name (deps+hashes); a path installs a dir;",d.dim)
aq("                        no arg scans mounted disks and prompts",d.dim)
aq("    enable|disable <n>  Toggle an installed package (admin)",d.dim)
aq("    uninstall <name>    Remove a package (admin)",d.dim)
aq("    commands            List commands provided by packages",d.dim)
aq("    make-disk <mount>   Build an add-on disk from installed packages",d.dim)aq("",d.fg)
aq("  Insert the Optional Utilities disk, then: pkg install",d.dim)
aq("  Shortcuts: 'install <name>' and 'uninstall <name>' work too.",d.dim)elseif as=="monitor"or as=="top"then
aq("monitor   (alias: top; also opened with Ctrl+T)",d.title)
aq("  The live System Monitor: everything that runs, as a tree.",d.fg)aq("",d.fg)aq("  Shows:",d.dim)
aq("    · Every process under the one that started it: a shell, its tabs,",d.dim)
aq("      programs and background tasks. Owner, state, CPU and its share.",d.dim)
aq("    · For admins, what the kernel runs: services, scheduled jobs, the",d.dim)aq("      network, timers and listeners.",d.dim)
aq("    · Memory and uptime, and a few lines about the selected row.",d.dim)aq("",d.fg)aq("  Keys:",d.dim)
aq("    Up/Down move   Left/Right close and open a branch   D more about it",d.dim)
aq("    Enter go to a process or tab, start or stop a service   T TSR mark",d.dim)
aq("    K kill (asks first when others are under it)   R refresh   "..F(a).." close",d.dim)aq("",d.fg)
aq("  As commands: ps -t (the tree)  ps <pid> (one)  kill [-t] <pid>  service",d.dim)elseif as=="cron"then aq("cron [subcommand]",d.title)
aq("  Manage scheduled tasks.  (admin+)",d.fg)aq("",d.fg)aq(A,d.dim)
aq("    list                Show all cron jobs",d.dim)
aq("    add <name> <secs> <lua>  Schedule Lua (whole seconds;",d.dim)
aq("                        jobs are checked every 10 s)",d.dim)
aq("    rm <id>             Remove a cron job",d.dim)elseif as=="service"then aq("service [subcommand]",d.title)
aq("  Manage startup services.  (admin+)",d.fg)aq("",d.fg)aq(A,d.dim)
aq("    (none)              List all services and status",d.dim)
aq("    start <name>        Start it now and at every boot",d.dim)
aq("    stop <name>         Stop it until the next boot",d.dim)
aq("    restart <name>      Stop it and start it, to take up new settings",d.dim)
aq("    enable <name>       Start it at boot (not now)",d.dim)
aq("    disable <name>      Stop it, and not at boot",d.dim)elseif as=="users"or as=="useradd"or as=="userdel"or
as=="usermod"then
aq("User Management  (admin/root)",d.title)
aq("  users                   List all user accounts",d.fg)
aq("  useradd <name>          Create a new user",d.fg)aq("  userdel <name>          Delete a user",d.fg)
aq("  usermod <user> <action> Modify a user:",d.fg)
aq("    lock / unlock         Lock or unlock an account",d.dim)
aq("    admin / user          Set role to admin or user",d.dim)
aq("  whoami                  Show current user",d.fg)
aq("  passwd [user]           Change a password (others: admin)",d.fg)elseif as=="disk"then aq("disk [subcommand]",d.title)
aq("  Manage removable disks (floppies, HDDs).",d.fg)aq("",d.fg)aq(A,d.dim)
aq("    list                List removable disks",d.dim)
aq("    info <mount>        Show disk contents",d.dim)
aq("    install <mount>     Install module from disk (admin)",d.dim)
aq("    export <name> <mnt> Write module to disk    (admin)",d.dim)aq("    eject <mount>       Unmount a disk",d.dim)elseif as==
"redstone"or as=="rs"then
aq("redstone [subcommand]  (alias: rs)",d.title)aq("  Control redstone I/O on all sides.",d.fg)
aq("",d.fg)aq(A,d.dim)
aq("    (none)              Show redstone levels",d.dim)
aq("    set <side> <level>  Set output (0-15)",d.dim)
aq("    pulse <side> [dur]  Pulse output (default 0.5s)",d.dim)elseif as=="robot"then aq("robot <command>",d.title)
aq("  Control robot/drone movement and interaction.",d.fg)aq("",d.fg)
aq("  Movement: forward, back, up, down, left, right",d.dim)
aq("  Actions:  swing, use, place, suck, drop, detect",d.dim)aq("  Info:     name, energy, slot <n>",d.dim)elseif
as=="audio"or as=="sound"or as=="beep"then
aq("audio [subcommand]",d.title)
aq("  Control audio feedback (beeps and notifications).",d.fg)aq("",d.fg)aq(A,d.dim)
aq("    (none)              Show audio status",d.dim)
aq("    on                  Enable audio feedback",d.dim)
aq("    off                 Disable audio feedback",d.dim)
aq("    volume <0-100>      Set volume level (shorter/longer beeps)",d.dim)
aq("    test                Play all beep codes",d.dim)aq("",d.fg)aq("  Beep codes:",d.dim)
aq("    1 short high        Success / positive action",d.dim)
aq("    2 ascending         Login success / confirm",d.dim)
aq("    1 long low          Error / login failure",d.dim)
aq("    3 short low         Critical error / kernel panic",d.dim)
aq("    2 short             Warning / command not found",d.dim)
aq("    2-tone chime        Chat message received",d.dim)
aq("    2 descending        Shutdown / logout",d.dim)aq("    3 ascending         Boot complete",d.dim)elseif as and as~=
""then local au=require(D)
local at=au.entry and au.entry(as)
if at then local aw={[0]="guest",[1]="user",[2]="admin",[3]="root"}
aq(as,d.title)
aq("  ".. (at.help or"(no description)"),d.fg)aq("",d.fg)
aq(string.format("  Minimum tier: %s    Group: %s",aw[at.tier or 0]or
tostring(at.tier),at.category or"?"),d.dim)
local av="  Tip: run '"..as.."' with no args for usage"
if e.exists("/usr/man/"..as..".man")then av=av.."; 'man "..
as.."' for the manual."else av=av.."."end;aq(av,d.dim)else
aq("No such command: '"..as.."'.  Type 'help' for the full list.",d.warning)end else local au=require(D)
local function at(az)return au.needMet and au.needMet(az)end
aq("=== TOS Command Reference ===  (help <cmd> for detail)",d.title)
aq(" What is it called? 'actions WORD' finds it.",d.fg)aq("",d.fg)aq(" Navigation & Files",d.highlight)
aq("  cd [dir]              Change directory  (alone = home, - = back, .. = parent)",d.fg)
aq("  ls [path]             List directory  (dir = alias)",d.fg)
aq("  cat <file...>         View file contents  (type = alias)",d.fg)
aq("  more <file>           Open file in view tab",d.fg)
if a.userTier>=1 then
aq("  mkdir [-p] <dir...>   Create directories",d.fg)
aq("  touch <file...>       Create empty files",d.fg)
aq("  cp <src...> <dst>     Copy files  (-f replaces one that is there)",d.fg)
aq("  mv <src...> <dst>     Move or rename files  (-f as for cp)",d.fg)
aq("  rm <path>             Delete file or directory",d.fg)end
aq("  find [path] [-name p] Recursive file search",d.fg)
aq("  grep <pat> <file>     Search file for text pattern",d.fg)
aq("  wc [-l|-w|-c] <file>  Show line / word / byte counts",d.fg)
aq("  df                    Show disk usage for all mounts",d.fg)
aq("  echo [text]           Print text to output",d.fg)aq("",d.fg)aq(" UI & Shortcuts",d.highlight)
aq("  F1  Help      "..
W(a).."  F3  View file",d.fg)
aq("  F4  Close tab F5  Copy file      F6  Move file",d.fg)
aq("  "..X(a).." F9  Menu bar",d.fg)aq("  F7  Mkdir     F8  Delete",d.fg)
aq("  On the tiles: F3 menu  F6 move  F7 new shortcut  F8 hide",d.fg)
aq("  Text: Shift+arrows select.  "..N(a),d.fg)
aq("  F10 Quit      "..F(a).."  Cancel/Close   ^F  Find",d.fg)
aq("  Enter on file = context menu  |  ^T  System Monitor",d.dim)
if a.userTier>=1 then aq("",d.fg)aq(" Devices",d.highlight)
aq("  lsdev                 List all connected peripherals",d.fg)
aq("  mount                 List mounted filesystems",d.fg)if a.userTier>=2 then
aq("  mount <dev> <path>    Mount a device at path",d.fg)
aq("  umount <path>         Unmount a device",d.fg)end end;aq("",d.fg)aq(" System",d.highlight)
aq("  mem    Show memory usage",d.fg)aq("  hw     List hardware components",d.fg)
aq("  ps     Show running processes  (snapshot)",d.fg)
aq("  monitor  Live System Monitor: processes/services/memory  (also ^T)",d.fg)aq("  ver    TOS version info",d.fg)
aq("  about  Changelog and credits",d.fg)aq("  uptime Show system uptime",d.fg)
if a.userTier>=1 then
aq("  srm    System Repair & Maintenance  (status/scan/repair/baseline)",d.fg)
aq("  doctor Runtime health: memory, disk, services, power, security",d.fg)end;if a.userTier>=2 then
aq("  log [N]       Show last N system log entries",d.fg)
aq("  verify Check all system files for integrity",d.fg)end
if a.userTier>=
1 then aq("  run <file>    Execute a Lua file",d.fg)
aq("  bg <file>     Run a Lua file in a background tab",d.fg)
aq("  edit <file>   Open in editor tab  (^S save, "..F(a).." close)",d.fg)end
if a.userTier>=3 then
aq("  lua           Interactive Lua REPL  (exit to quit)",d.fg)
aq("  flash <file>  Flash EEPROM with Lua file  (!CAUTION)",d.fg)end
aq("  programs      List executables in /bin and /usr/bin",d.fg)aq("  history       Show command history",d.fg)
aq("  date [fmt]    Show wall clock  (time = alias)",d.fg)
aq("  tree [path] [depth]  Visual recursive directory listing",d.fg)
aq("  theme [list|set|color|...]  Customize colors  (colors = alias)",d.fg)
aq("  tutorial      Replay the welcome walkthrough",d.fg)if a.userTier>=1 and at("swap")then
aq("  swap                Disk-swap status ('slow RAM' on /var/swap)",d.fg)end;if a.userTier>=1 then
aq("  optimize [power|buffer|swap]  Performance & power conservation",d.fg)end;if a.userTier>=2 then
aq("  bootsettings [..]   Edit boot profile/verbosity  (or DEL at boot)",d.fg)end;aq("",d.fg)
aq(" Session & Power",d.highlight)aq("  whoami  passwd  logout",d.fg)
if a.userTier>=2 then
aq("  users                            List user accounts",d.fg)aq("  reboot  shutdown",d.fg)end
if a.userTier>=3 then aq("",d.fg)
aq(" Administration (root)",d.highlight)
aq("  useradd <user>                   Create a new user",d.fg)
aq("  userdel <user>                   Delete a user",d.fg)
aq("  usermod <user> lock|unlock|admin|user  Modify user",d.fg)
aq("  deploy <mount>                   Copy TOS to another disk",d.fg)end
if a.userTier>=2 then aq("",d.fg)
aq(" Environment & Services",d.highlight)
aq("  env [KEY=VAL]   Show/set environment variables",d.fg)
aq("  service [start|stop|restart <n>]  Manage services",d.fg)
aq("  cron [list|add|rm]        Scheduled tasks",d.fg)end;local av,aw=at("component:redstone"),at("component:robot")
local ax,ay=at("inventory"),at("module:tape")
if av or aw or ax or ay or a.userTier>=2 then aq("",d.fg)
aq(" Peripherals",d.highlight)if av then
aq("  redstone [set|pulse] Control redstone I/O  (rs = alias)",d.fg)end;if aw then
aq("  robot <cmd>          Robot/drone movement & interaction",d.fg)end;if ax then
aq("  inventory [side]     Inspect inventories  (inv = alias)",d.fg)end;if ay then
aq("  tape [subcmd]        Tape drive data storage (module)",d.fg)end;if a.userTier>=2 then
aq("  component <type> [method] [args]  Call any component",d.fg)end end
if ad then aq("",d.fg)aq(" Network",d.highlight)
aq("  net  ping  hostname",d.fg)if a.userTier>=1 then
aq("  chat               Open chat with trusted peers",d.fg)end
if a.userTier>=2 then
aq("  hostname  config  battery  audio",d.fg)
aq("  rsh <addr> <cmd>   Run command on remote peer",d.fg)
aq("  scp <addr>:<path> <local>  Transfer file from peer",d.fg)
aq("  screen [list|next|N]  Manage multiple displays",d.fg)end end;aq("",d.fg)aq(" Packages & Disks",d.highlight)
aq("  pkg list           List installed packages",d.fg)
aq("  pkg search         Show packages on repos + mounted disks",d.fg)
if a.userTier>=2 then
aq("  pkg install <name>         Install an add-on (deps + verify)",d.fg)
aq("  pkg enable|disable <name>  Toggle an installed package",d.fg)
aq("  pkg uninstall <name>       Remove a package",d.fg)
aq("  pkg install                Install from an inserted disk (no arg)",d.fg)end
aq("  disk [list]        List removable disks",d.fg)aq("  disk info <mount>  Show disk contents",d.fg)
if
a.userTier>=2 then
aq("  disk install <mount>          Install module from disk",d.fg)
aq("  disk export <name> <mount>    Write module to disk",d.fg)end;aq("  disk eject <mount> Unmount a disk",d.fg)if
a.userTier>=2 then aq("",d.fg)aq(" Compatibility",d.highlight)
aq("  compat             Show OpenOS compatibility status",d.fg)end
aq("",d.fg)aq(" Pipes & Redirects",d.highlight)
aq("  cmd1 | cmd2        Pipe output of cmd1 into cmd2",d.fg)
aq("  cmd > file         Redirect output to file",d.fg)
aq("  cmd >> file        Append output to file",d.fg)
aq("  cmd1 && cmd2       Run cmd2 only if cmd1 succeeded",d.fg)
aq("  cmd1 || cmd2       Run cmd2 only if cmd1 failed",d.fg)aq("",d.fg)
aq("Showing only what's installed here. 'man <topic>' for detail; MANUAL.md for the book.",d.dim)end end
b.man=function(ar,aq)local at="/usr/man"local as=ar and ar[1]
if not as then
aq("Manual pages — usage: man <topic>",d.title)local aw=
(e.isDirectory and e.isDirectory(at)and e.list(at))or{}
if
type(aw)=="table"and#aw>0 then table.sort(aw)
for ay,ax in ipairs(aw)do
local az=(ax:gsub("/$","")):gsub("%.man$","")if az~=""then aq("  "..az,d.fg)end end else
aq("  (no manual pages installed under "..at..")",d.dim)end
aq("Depth: help (quick) < man (detailed) < MANUAL.md (the full book)",d.dim)return end;as=tostring(as):gsub("[^%w_%-]","")if as==""then
aq("man: invalid topic",d.error)return end;local au=e.join(at,as..".man")if not
e.exists(au)then au=e.join(at,as)end
if not e.exists(au)then aq(
"No manual page for '"..as.."'.",d.error)
aq(
"Try 'help "..as.."', or open MANUAL.md for the full book.",d.dim)return end;local av=e.readFile(au)if not av then
aq("man: cannot read page",d.error)return end
if t then local aw={}
for ax in
(av.."\n"):gmatch("([^\n]*)\n")do local ay=d.fg
if ax:match("^[A-Z][A-Z0-9 /%-]+$")then ay=d.title elseif ax:match("^%s")then ay=d.dim end;aw[#aw+1]={ax,ay}end;t(aw,"man "..as)else for aw in(av.."\n"):gmatch("([^\n]*)\n")do
aq(aw,d.fg)end end end
b.about=function(ar,aq)local as=_G._TOS or{}
local av,at,aw="Strata Systems LLC",nil,"Terminal Operating System"local ax,au=pcall(require,"kernel.logo")if ax and au then
av=au.VENDOR or av;at=au.MOTTO;aw=au.TAGLINE or aw end;aq(
"TOS - "..aw,d.title)
aq("Version "..
(as.version or"?").."  [".. (
as.codename or"?").."]",d.highlight)
aq("Build "..tostring(as.build or"?").." ("..
tostring(as.variant or"?")..")",d.dim)
aq("GPU T"..ae.." | "..
math.floor(K.totalMemory()/1024).."K RAM",d.dim)aq(av.."   -   GNU GPL v3.0",d.dim)if
at and at~=""then aq('"'..at..'"',d.dim)end
aq("",d.fg)
aq("A secure, multi-seat terminal OS for OpenComputers:",d.fg)
aq("  - Sandboxed processes, role-based users, private homes",d.fg)
aq("  - Tabbed file browser + editor, themeable panels UI",d.fg)
aq("  - Zero-trust networking: chat, mesh mail, clustering",d.fg)
aq("  - Package manager + Optional Utilities add-on disk",d.fg)
aq("  - Boot Settings (DEL at POST), swap, backups, OpenOS compat",d.fg)aq("",d.fg)
aq("'help' lists commands · 'tutorial' walks you through it.",d.dim)end;b.ver=b.about
b.echo=function(aq,ar)ar(table.concat(aq," "),d.fg)end
b.notify=function(ar,aq)local az,as=pcall(require,"kernel.notify")if not az or not as then
aq("notify unavailable",d.error)return end;local au,av,at="info",nil,{}local aw
for aB=1,# (ar or{})
do local aC=tostring(ar[aB])
if aB==aw then elseif aC:sub(1,2)=="--"then
local aE,aD=aC:match("^%-%-([%w%-]+)=?(.*)$")
if aE=="style"or aE=="title"then if aD==""and ar[aB+1]and
tostring(ar[aB+1]):sub(1,2)~="--"then
aD=tostring(ar[aB+1])aw=aB+1 end
if aE=="style"then au=aD else av=aD end end else at[#at+1]=aC end end;local ax=table.concat(at," ")
if ax==""then
aq("Usage: notify <message> [--style info|warn|danger|error] [--title T]",d.title)
aq("Puts a modal dialog box in front of every seat — the intrusive",d.dim)
aq("counterpart to 'echo', which only writes above the command line.",d.dim)aq("",d.dim)
aq(string.format("Pending now: %d   (limits: %ds between boxes, %ds per source)",as.depth(),as.MIN_GAP,as.MIN_SOURCE_GAP),d.dim)return end
local ay,aA=as.post({message=ax,style=au,title=av,from="notify/"..tostring(a.who or"?")})
if ay then
aq("Raised on every seat (dialog #"..ay..").",d.highlight)else
aq("Not raised: "..tostring(aA),d.warning)
aq("The message is in the log either way ('log' to see it).",d.dim)end end
b.tutorial=function(ar,aq)local at,as=z.requireRoomy(a,"shell.tutorial","core")
if
not at then aq(z.loadFailure("tutorial",as),d.error)return end
if ar[1]=="--reset"then
local av=(f and a.st and f.getSession)and
f.getSession(a.st)or nil;local au=as.markerFor and as.markerFor(av)
if
au and e.exists(au)then e.remove(au)
aq("Tutorial reset — it will run again at your next login.",d.success or d.fg)elseif au then
aq("Tutorial was not marked done for this account.",d.dim)else
aq("This account has no home to remember the tutorial in.",d.dim)end end;as.run({D=q,F=e,U=f,st=a.st,W=a.W,H=a.H})
c.drawAll()end
b.cls=function(aq,ar)q.fill(1,1,a.W,a.H," ",d.fg,d.bg)c.drawAll()end;b.clear=b.cls
b.cd=function(ar,aq)local at,as=ar[1]or z.homeOf(a),nil
if at==".."then as=
a.cwd:match("^(.*)/[^/]+/?$")or"/"if as==""then as="/"end else if at=="-"then
at=a.prevCwd
if not at then aq("No folder to go back to yet.",d.error)return end end
as=g(at):gsub("//+","/")
if as~="/"and as:sub(-1)=="/"then as=as:sub(1,-2)end
if not e.isDirectory(as)then if h(as,aq)then
aq("Not a directory: "..at,d.error)end;return end end;if ar[1]=="-"then aq(as,d.fg)end
if as~=a.cwd then a.prevCwd=a.cwd end;a.cwd=as;a.browser.path=a.cwd;a.browser.sel=1;a.browser.scroll=0
c.loadFiles(a.browser)end
local function y(as,ar,at,aq)local au=g(as or a.cwd)if not h(au,aq)then return end;if e.exists and
not e.exists(au)then
aq("no such file: ".. (as or au),d.error)return end;local aA,av,aB
if e.isDirectory(au)then
aA,av,aB=pcall(e.list,au)else aA,av,at=true,{au:match(C)},true
au=au:match("^(.*)/[^/]+$")if au==""then au="/"end end
if not aA or not av then aq("Cannot list: "..au,d.error)return end;local aw,ay={},0;local function aD(aJ)
if at or aJ:sub(1,1)~="."then aw[#aw+1]=aJ else ay=ay+1 end end
if type(av)=="table"then for aK,aJ in ipairs(av)do
aD(aJ)end elseif type(av)==S then for aJ in av do aD(aJ)end end
table.sort(aw,function(aJ,aK)local aL,aM=aJ:sub(-1)=="/",aK:sub(-1)=="/"if aL~=aM then
return aL end;return aJ<aK end)
local function aH(aJ)if not e.lastModified then return"-"end
local aL,aK=pcall(e.lastModified,e.join(au,aJ))
if not aL or type(aK)~="number"or aK<=0 then return"-"end
local aM,aN=pcall(os.date,"%Y-%m-%d %H:%M",math.floor(aK/1000))return aM and aN or"-"end;local function aE(aJ)
if aJ:sub(-1)=="/"then return"["..aJ:sub(1,-2).."]"end;return aJ end;local aC=24;for aK,aJ in ipairs(aw)do aC=math.max(aC,#
aE(aJ))end
local aI=
(tonumber(a.W)or 80)-11- (ar and 18 or 0)local ax=math.max(24,math.min(aC,aI))
local function aF(aJ)
if#aJ<=ax then return aJ end;local aK=ax-1;while

aK>0 and(aJ:byte(aK+1)or 0)>=0x80 and(aJ:byte(aK+1)or 0)<0xC0 do aK=aK-1 end
return aJ:sub(1,aK).."~"end;local az=" %-"..ax.."s %8s"
if ar then
aq(string.format(az.."  %s","Name","Size","Modified"),d.title)aq(string.rep("-",ax+28),d.border)else
aq(string.format(az,"Name","Size"),d.title)aq(string.rep("-",ax+10),d.border)end
for aK,aJ in ipairs(aw)do local aM,aL
if aJ:sub(-1)=="/"then
aM=string.format(az,aF(aE(aJ)),"<DIR>")aL=d.dir or d.highlight else local aN=e.size(e.join(au,aJ))
aL=d.fg
if aJ:match("%.lua$")then
aL=d.file_lua or d.file_exec or d.highlight elseif aJ:match("%.cfg$")or aJ:match("%.conf$")then
aL=d.file_cfg or d.warning elseif aJ:match("%.log$")then aL=d.file_log or d.dim end;aM=string.format(az,aF(aJ),l(aN))end;if ar then aM=aM.."  "..aH(aJ)end;aq(aM,aL)end
local aG=#aw.. (#aw==1 and" item"or" items")if ay>0 then
aq(aG.." ("..ay.." hidden: ls -a shows them)",d.dim)else aq(aG,d.dim)end;if aB then
aq(
"This may not be all of it: "..tostring(aB),d.warning)end end
b.ls=function(ar,aq)local at,au,as=false,false,{}
for aw,av in ipairs(ar)do
if av:sub(1,1)=="-"and#av>1 then
for ax in
av:sub(2):gmatch(".")do if ax=="l"then at=true elseif ax=="a"then au=true else
aq("Usage: ls [-l|-a] [dir]",d.dim)return end end else as[#as+1]=av end end;if#as<2 then y(as[1],at,au,aq)return end
for aw,av in ipairs(as)do if
e.isDirectory(g(av))then aq(av..":",d.title)end;y(av,at,au,aq)end end;b.dir=b.ls
local function p(aq,as,at,ar)
if e.exists and not e.exists(as)then ar(G..aq,d.error)elseif
e.isDirectory and e.isDirectory(as)then
ar("Is a folder: "..aq,d.error)else
ar("Cannot read "..aq..
(at and(": "..tostring(at))or""),d.error)end end
local function af(ar,aq)local as=g(ar)if not h(as,aq)then return true end
local au,at,av=z.readLinesCapped(e,as,function(aw)aq(aw,d.fg)end)
if not au then p(ar,as,at,aq)elseif av then
aq(string.format(z.VIEW_STOPPED,at),
a._plainPath==false and d.error or d.warning)return false end;return true end
b.cat=function(aq,ar)
if not aq[1]then ar("Usage: cat <file...>",d.dim)return end;for at,as in ipairs(aq)do if not af(as,ar)then break end end end;b.type=b.cat
b.more=function(aq,ar)
if not aq[1]then ar("Usage: more <file>",d.dim)return end;local at=g(aq[1])if not h(at,ar)then return end
local as={{" "..at,d.title}}
local av,au,aw=z.readLinesCapped(e,at,function(ax)as[#as+1]={ax,d.fg}end)if not av then p(aq[1],at,au,ar)return end;if aw then
as[#as+1]={string.format(z.VIEW_STOPPED,au),d.warning}end
t(as,aq[1]:match(C)or aq[1])end
local function ag(aq,as,ar)local at=g(aq)local au=at:match("^(.*)/[^/]+/?$")or"/"if not
m(au,ar)then return false end;if e.isDirectory and e.isDirectory(at)then
if
not as then ar("Already exists: "..aq,d.error)end;return false end
local av,aw=e.makeDirectory(at)
if av then ar("Created: "..aq,d.highlight)return true end
ar(tostring(aw or"Could not create "..aq),d.error)return false end
b.mkdir=function(ar,aq)local at="Usage: mkdir [-p] <dir...>"
local au,av=z.getopt(ar,{["-p"]="parents",["--parents"]="parents"},aq,d,at)if not au then return end;if not av[1]then aq(at,d.dim)return end
local as=false
for ax,aw in ipairs(av)do as=ag(aw,au.parents,aq)or as end;if as then k()end end
local function ah(aq,ar)local as=g(aq)if e.isDirectory(as)then
ar("Is a directory: "..aq,d.dim)return false end
if not m(as,ar)then return false end
if not e.exists(as)then local at,au=e.writeFile(as,"")if not at then
ar(tostring(au or
"Could not create "..aq),d.error)return false end end;ar("Touched: "..aq,d.highlight)return true end
b.touch=function(aq,ar)
if not aq[1]then ar("Usage: touch <file...>",d.dim)return end;local as=false;for au,at in ipairs(aq)do as=ah(at,ar)or as end
if as then k()end end
local function Y(aq,ar)
local as,at=z.getopt(aq,{["-k"]="keep",["--keep"]="keep",["-f"]="force",["--force"]="force"},ar,d)if not as then return nil end;return as.keep,at,as.force end
local function u(as,aq,at,ar)
if not e.exists or not e.exists(aq)then return true end;if e.isDirectory and e.isDirectory(aq)then
ar("There is a folder called "..
aq..". Nothing was written.",d.error)return false end;if
require("shell.filemove").same(e,as,aq)then
ar("The result needs a name of its own. Nothing was written.",d.error)return false end;if
at then return true end
ar("Already exists: "..aq..". Nothing was written (-f replaces it).",d.error)return false end
local function Z(aq,ar)
local at=e.exists(aq)and e.writeFileAtomic or e.writeFile;local as,au=at(aq,ar)
if
as and e.size and e.exists(aq)and e.size(aq)~=#ar then return false,"the disk kept only part of it"end;return as,au end
b.compress=function(ar,aq)local aB,as,aC=Y(ar,aq)if not as then return end;if not as[1]then
aq("Usage: compress <file> [out]   (-k keeps original, -f replaces the result)",d.dim)return end;local aw=i.getCompress and
i.getCompress()if
not aw or not aw.available()then
aq("Compression needs a data card (none detected).",d.error)return end;local at=g(as[1])if not
h(at,aq)then return end;if not e.exists(at)or
(e.isDirectory and e.isDirectory(at))then
aq("Not a file: "..as[1],d.error)return end;local au=
as[2]and g(as[2])or(at..".tcz")if not m(au,aq)or not
u(at,au,aC,aq)then return end
local ay=e.readFile(at)if not ay then aq("Read failed",d.error)return end
local az,aA,av,ax=aw.pack(ay)
if not az then aq("Compress failed",d.error)return end;local aD,aE=Z(au,az)if not aD then
aq(R..tostring(aE or au),d.error)return end
if not aB then pcall(e.remove,at)end;k()
local aF=(av>0)and math.floor((av-ax)*100/av)or 0
local aG=ax<av and(aF.."% smaller")or"no smaller"
aq(string.format("%s -> %s  (%s: %s -> %s)",as[1],(au:gsub("^.*/","")),aG,l(av),l(ax)),
aA=="deflate"and d.highlight or d.warning)if aA=="stored"then
aq("(stored uncompressed — data didn't shrink)",d.dim)end end
b.decompress=function(ar,aq)local ay,as,az=Y(ar,aq)if not as then return end;if not as[1]then
aq("Usage: decompress <file.tcz> [out]   (-k keeps original, -f replaces the result)",d.dim)return end
local at=g(as[1])if not h(at,aq)then return end;if not e.exists(at)then
aq(G..as[1],d.error)return end;local av=e.readFile(at)if not av then
aq("Read failed",d.error)return end
local aw=i.getCompress and i.getCompress()
if not aw then aq("Compression module unavailable",d.error)return end;if not aw.isPacked(av)then
aq("Not a .tcz container: "..as[1],d.error)return end;local au
if as[2]then au=g(as[2])elseif
at:sub(-4)==".tcz"then au=at:sub(1,-5)else au=at..".out"end
if not m(au,aq)or not u(at,au,az,aq)then return end;local ax,aA=aw.unpack(av)if not ax then
aq("Decompress failed: "..tostring(aA),d.error)return end;local aB,aC=Z(au,ax)
if not aB then aq(R..
tostring(aC or au),d.error)return end;if not ay then pcall(e.remove,at)end;k()
aq(string.format("%s -> %s  (%s restored)",as[1],(au:gsub("^.*/","")),l(
#ax)),d.highlight)end
local function ai(ar,as,at,aq)local au=g(ar)
if au=="/"then aq("Cannot remove root",d.error)return end;local av=_G._TOS and _G._TOS.securefs
if av and
type(av.removeRefusal)==S then
local az=av.removeRefusal(au,z.sessionOf(a))if az then aq(tostring(az),d.error)return end end
local ax={"^/$","^/init%.lua$","^/bios%.lua$","^/tos$","^/tos/","^/etc$","^/etc/","^/boot$","^/boot/"}
for aA,az in ipairs(ax)do
if au:match(az)and not as then
aq("Refusing to remove a system path without -r: "..au..
"  [E-303 ERR_RM_SYSTEM_PATH]",d.error)
aq("Protection is off, so this would really delete it. Add -r to confirm.",d.dim)return end end;if not m(au,aq)then return end;if e.exists and not e.exists(au)then
aq(G..ar,d.error)return end
if
e.isDirectory and e.isDirectory(au)then if not as then
aq("Cannot remove directory without -r: "..au.."  [E-302 ERR_NEEDS_RECURSIVE]",d.error)return end
local az=e.list and e.list(au)if az and#az>0 then
aq("Removing "..#az.." item(s) under "..au.."...",d.dim)end end;local aw=false
local ay=au:match("^/tos")or au:match("^/etc")or
au:match("^/var")or au:match("^/usr")
if not at and not ay then local aA,az=pcall(require,"kernel.trash")
if
aA and az and az.put then local aC=z.sessionOf(a)local aB,aD=az.put(au,aC)
if aB and e.exists(au)then
k()
aq("Not removed: "..ar..
" is still there, because its disk would not let it go. ".."A copy is in the trash.",d.error)return elseif aB then aw=true
aq("Trashed: "..ar.." (to undo: trash restore "..
z.quoteWord(ar:match(C)or ar)..")",d.highlight)else local aE=tostring(aD or"unknown reason")
if
aE:find("no trash",1,true)then
aq("No trash for this session — deleting "..ar.." outright.",d.warning)else
aq("Not trashed: "..aE.."  [E-304 ERR_TRASH_REFUSED]",d.error)
aq("It is still there. Delete it for good with:  rm ".. (as and"-r "or"")..
"--hard "..z.quoteWord(ar),d.dim)return end end end end
if not aw then local az,aA=e.remove(au)
if az and e.exists(au)then k()
aq("Not removed: "..ar..
" is still there, because its disk would not let it go.",d.error)elseif az then k()aq("Removed: "..ar,d.highlight)else
aq(tostring(aA or
"Could not remove "..ar),d.error)end else k()end;return aw end
b.rm=function(ar,aq)local au="Usage: rm [-r] [--hard] <path...>"
local as,av=z.getopt(ar,{["-r"]=U,["-rf"]=U,["-R"]=U,["--hard"]="hard",["-H"]="hard"},aq,d,au)if not as then return end
local ax,ay=as.recursive or false,as.hard or false;if#av==0 then aq(au,d.dim)return end;local at=false;for aA,az in ipairs(av)do at=
ai(az,ax,ay,aq)or at end
local aw=at and z.trashFull(e)if aw then aq(aw,d.warning)end end
b.trash=function(ar,aq)local av,as=pcall(require,"kernel.trash")if not av or not as then
aq(z.loadFailure("trash",as),d.error)return end;local at=ar[1]or"list"
local au=z.sessionOf(a)
if at=="list"or at=="ls"then local ax=as.list(au)if#ax==0 then
aq("Trash is empty.",d.dim)return end
aq(string.format(" %-20s %-8s %s","name","size","origin"),d.title)for az,ay in ipairs(ax)do
aq(string.format(" %-20s %-8d %s",ay.name:sub(1,20),ay.size,ay.origin),d.fg)end;local aw=as.usage(au)if
aw then
aq(string.format(" %d/%d items, %d/%d bytes used",aw.count,aw.max_count,aw.bytes,aw.max_bytes),d.dim)end elseif at=="empty"then
local ax,aw=as.empty(au)if ax then
aq("Emptied "..
tostring(aw).. (aw==1 and" item."or" items."),d.highlight)else
aq(tostring(aw or"empty failed"),d.error)end elseif
at=="restore"then if not ar[2]then
aq("Usage: trash restore <name> [dest] [--force]",d.dim)return end;local ax,aw=false,nil;for aA=3,#ar do
if
ar[aA]=="--force"or ar[aA]=="-f"then ax=true else aw=ar[aA]end end;aw=aw and g(aw)if aw and
e.isDirectory(aw)then
aw=e.join(aw,ar[2]:match(C)or ar[2])end
local az,ay=as.restore(ar[2],{session=au,dest=aw,force=ax})if az then k()
aq("Restored to "..tostring(ay),d.highlight)else
aq(tostring(ay or"restore failed"),d.error)end else
aq("Usage: trash [list|empty|restore <name> [dest] [--force]]",d.dim)end end
o("vault","vaultcmd",{cannotRead=p,mayWriteResult=u})
b.keychain=function(ar,aq)local as=_G._TOS and _G._TOS.keychain
if
not as or not as.isUnlocked then aq("keychain module unavailable",d.error)return end;local at=z.sessionOf(a)local au=ar[1]or"status"
if au=="status"then
aq(
as.isUnlocked(at)and"unlocked"or"locked",d.fg)elseif au=="unlock"then if not j then
aq("interactive prompt unavailable",d.error)return end
local av=j("Master password: ",64,"*")or""
if#av==0 then aq("(empty — cancelled)",d.dim)return end
if as.exists and not as.exists(at)then
aq("This makes a new keychain. Use your login password, and type it again.",d.dim)local ay=j("Again, to confirm: ",64,"*")if ay~=av then
aq(ay and
"The two did not match; no keychain was made."or"Cancelled.",d.error)return end end;local aw,ax=as.unlock(av,at)if aw then
aq("Keychain unlocked.",d.highlight)else
aq("Unlock failed: "..tostring(ax),d.error)end elseif au=="lock"then as.lock(at)
aq("Keychain locked.",d.highlight)elseif au=="list"then
if not as.isUnlocked(at)then aq(P,d.warning)return end;local av=as.list(at)
if#av==0 then aq("(empty)",d.dim)return end;for ax,aw in ipairs(av)do aq("  "..aw,d.fg)end elseif au=="set"then
if
not ar[2]then aq("Usage: keychain set <name>",d.dim)return end;if not as.isUnlocked(at)then
aq("Keychain is locked. Run 'keychain unlock' first.",d.warning)return end;if not j then
aq("interactive prompt unavailable",d.error)return end;local av=
j("Passphrase for '"..ar[2].."': ",256,"*")or""if#av==0 then
aq("(empty — cancelled)",d.dim)return end;local aw,ax=as.set(ar[2],av,at)if aw then
aq("Slot '"..
ar[2].."' saved.",d.highlight)else
aq("Save failed: "..tostring(ax),d.error)end elseif au=="get"then if not ar[2]then
aq("Usage: keychain get <name>",d.dim)return end;if not as.isUnlocked(at)then
aq(P,d.warning)return end;local av,aw=as.get(ar[2],at)if av then
aq(av,d.fg)else
aq(tostring(aw or"no such slot"),d.error)end elseif au=="remove"or au=="rm"then if not ar[2]then
aq("Usage: keychain remove <name>",d.dim)return end;if not as.isUnlocked(at)then
aq(P,d.warning)return end;local av,aw=as.remove(ar[2],at)
if av then aq("Removed '"..
ar[2].."'.",d.highlight)else aq(
"Remove failed: "..tostring(aw),d.error)end else
aq("Usage: keychain [status|unlock|lock|list|set|get|remove] ...",d.dim)end end;o("profile","profilecmd")
local function _(as,aq,ar)
local ax,aC=ar and"mv"or"cp",ar and"moved"or"copied"local aA="Usage: "..ax.." [-f] <src...> <dst>"
local ay,at=z.getopt(as,{["-r"]="r",["-R"]="r",["-f"]="force"},aq,d,aA)if not ay then return end;if#at<2 then aq(aA,d.dim)return end
local au=table.remove(at)local av=g(au)local az=e.isDirectory(av)
if#at>1 and not az then
aq(
"With several files, the last name must be a folder that exists, and "..au.." is not. Nothing was "..aC..".",d.error)return end;if not az and au:sub(-1)=="/"then
aq("No such directory: "..av,d.error)return end
local aD,aB=pcall(require,"shell.filemove")if not aD then
aq("Cannot "..ax..": "..tostring(aB),d.error)return end;local aw=false
for aF,aE in ipairs(at)do local aG=g(aE)
local aH=az and e.join(av,
aG:match(C)or"")or av
if not h(aG,aq)then aw=aw elseif not e.exists(aG)then aq(G..aE,d.error)elseif
(not ar or m(aG,aq))and m(aH,aq)then
local aI,aJ,aK=aB.put(e,aG,aH,{move=ar,force=ay.force})
if aI then aw=true
aq((ar and"Moved: "or"Copied: ")..aE.." -> "..aH,d.highlight)else aq(tostring(aJ),d.error)if
aK=="exists"and not ay.force and not e.isDirectory(aH)then
aq("To replace it:  "..
ax.." -f "..
z.quoteWord(aE).." "..z.quoteWord(au),d.dim)end end end end;if aw then k()end end;b.cp=function(aq,ar)_(aq,ar,false)end;b.mv=function(aq,ar)
_(aq,ar,true)end
b.find=function(ar,aq)local aw="/"local as=nil;local at={}local au=1
while au<=#ar do if
ar[au]=="-name"and ar[au+1]then as=ar[au+1]au=au+2 else
at[#at+1]=ar[au]au=au+1 end end
if at[2]then aw=g(at[1])as=as or at[2]elseif at[1]then if
as or e.isDirectory(g(at[1]))then aw=g(at[1])else as=at[1]end end
local az=as and as:find("[%*%?]")and not as:find("%",1,true)
if az then local aD=as:gsub("[%^%$%(%)%.%[%]%+%-]","%%%0")as="^"..
(aD:gsub("%*",".*"):gsub("%?",".")).."$"end
if as then local aD,aE=pcall(string.match,"",as)if not aD then
aq("Invalid pattern: "..tostring(aE),d.error)return end end;if not h(aw,aq)then return end;if not e.isDirectory(aw)then
aq("No such folder: "..aw,d.error)return end
aq("Searching "..aw.." ...",d.dim)local aB=16;local ax=1000;local av={}
local function aC(aD)
if not f or not f.canAccessAs then return false end;local aE=z.sessionOf(a)local aF=f.canAccessAs(aE,aD,"r")return aF end
local function aA(aD,aE)if aE>aB then return end;if#av>=ax then return end;if not aC(aD)then return end
local aH,aF=pcall(e.list,aD)if not aH or not aF then return end;local aG={}
if type(aF)=="table"then aG=aF elseif
type(aF)==S then for aI in aF do aG[#aG+1]=aI end end
for aJ,aI in ipairs(aG)do if#av>=ax then break end;L()
local aL=e.join(aD,(aI:gsub("/$","")))local aM=aI:sub(-1)=="/"local aK=false
if az then aK=
(aI:gsub("/$","")):match(as)~=nil elseif as then
local aN,aO=pcall(string.match,aL,as)local aP,aQ=pcall(string.match,aI,as)
aK=(aN and aO)or(aP and aQ)else aK=true end;if aK then
av[#av+1]={aL.. (aM and"/"or""),aM and
(d.dir or d.highlight)or d.fg}end;if aM then aA(aL,aE+1)end end end;aA(aw,0)if#av==0 then aq("No matches found",d.dim)else for aE,aD in ipairs(av)do
aq(aD[1],aD[2])end end;local ay=#av..
" result(s)"if#av>=ax then
ay=ay.." (truncated at "..ax..")"end;aq(ay,d.dim)end
b.grep=function(aq,ar)
local au,aw=z.getopt(aq,{["-i"]="fold"},ar,d,"Usage: grep [-i] <pattern> <file...>   (-- before a pattern that starts with -)")if not au then return end;local av=au.fold;aq=aw;if not aq[2]then
ar("Usage: grep [-i] <pattern> <file...>",d.dim)return end
local ax=av and aq[1]:lower()or aq[1]local ay=aq[3]~=nil;local as,at=0,0
for az=2,#aq do local aA=g(aq[az])
if h(aA,ar)then local aB=0
local aC=z.eachLine(e,aA,function(aD)
aB=aB+1
if
(av and aD:lower()or aD):find(ax,1,true)then
if ay then
ar(aq[az]..":"..aB..": "..aD,d.fg)else ar(string.format("%4d: %s",aB,aD),d.fg)end;as=as+1 end end)if aC then at=at+1 else p(aq[az],aA,nil,ar)end end end;if as>0 then ar(as.." match(es)",d.dim)elseif at>0 then
ar("No matches",d.dim)end end
b.wc=function(ar,aq)local aw,as=z.wcArgs(ar,aq,d)if not aw then return end;if not as then
aq("Usage: wc [-l] [-w] [-c] <file>",d.dim)return end;local at=g(as)
if not h(at,aq)then return end;local au,av=0,0
local ay,ax=z.eachLine(e,at,function(az)au=au+1;av=av+z.wordsIn(az)end)if not ay then p(as,at,ax,aq)return end
aq(z.wcText(aw,"Lines: "..au,"Words: "..av,
"Bytes: "..ax).."  -- "..as,d.fg)end
b.pwd=function(ar,aq)aq(a.cwd or"/",d.fg)end
local function aa(ar,aq)
local as,at=z.getopt(ar,{["-n"]={"n"},number="n"},aq,d)if not as then return false end;if as.n and not tonumber(as.n)then
aq(
"Not a number of lines: "..tostring(as.n),d.error)return false end;local av,au=at[1],
tonumber(as.n)or 10;if at[2]and tonumber(at[2])then
au=tonumber(at[2])end;return av,au end
b.head=function(ar,aq)local as,at=aa(ar,aq)if as==false then return end;if not as then
aq("Usage: head [-n N] <file>",d.dim)return end;local au=g(as)
if not h(au,aq)then return end;local av=0;if not at or at<1 then return end
local aw,ax=z.eachLine(e,au,function(ay)aq(ay,d.fg)av=av+1;if av>=at then return
false end end)if not aw then p(as,au,ax,aq)end end
b.tail=function(ar,aq)local au,as=aa(ar,aq)if au==false then return end;if not au then
aq("Usage: tail [-n N] <file>",d.dim)return end;local av=g(au)
if not h(av,aq)then return end;if not as or as<1 then return end;if as>1000 then as=1000 end;local aw,at={},0
local ax,ay=z.eachLine(e,av,function(az)at=
at+1;aw[(at-1)%as+1]=az end)if not ax then p(au,av,ay,aq)return end
for az=math.max(1,at-as+1),at do aq(aw[
(az-1)%as+1],d.fg)end end
b.which=function(ar,aq)
if not ar[1]then aq("Usage: which <name>",d.dim)return end;local as=ar[1]:lower()local at=false;local av=z.aliases(a)
if av[as]then
aq(as..": alias for '"..
av[as].."'",d.highlight)
aq("  (expanded before dispatch; the expansion is resolved below)",d.dim)
as=tostring(z.tokenizeSimple(av[as])[1]or as):lower()at=true end;local ax=require(D)
local au=ax.entry and ax.entry(as)or nil
if au then local aC=au.tier or 0
aq(as..
": built-in (".. (au.category or"?")..", needs "..
z.tierName(aC)..")",d.title)if au.help then aq("  "..au.help,d.fg)end;if aC>
z.liveTier(a)then
aq("  You do not have the tier to run it — 'why "..as.."'.",d.warning)end;at=true end;local aA,aw=pcall(require,H)
local ay=aA and aw and aw.ownerOfCommand and
aw.ownerOfCommand(as)or nil
if ay then
aq(as..": package command from '"..ay.."'",au and d.dim or d.title)
if au then aq("  (shadowed by the built-in above)",d.dim)end;at=true end;local az,aB=z.resolveProgram(e,as)
if az then
aq(as..": "..az..
(aB=="path"and"  (via PATH)"or""),at and d.dim or
d.title)
if at then aq("  (shadowed by the entry above)",d.dim)end;at=true end
if not at then aq(as..": not found",d.error)
aq("  Not a built-in, an installed package's command, or a program on",d.dim)
aq("  /bin or /usr/bin. 'help' lists what this box has.",d.dim)end end
local function aj(aq)local ar=require(D)
if ar.entry and ar.entry(aq)then return true end;if z.mayHavePackages()then local at,as=pcall(require,H)
if
at and as and as.ownerOfCommand and as.ownerOfCommand(aq)then return true end end;return
z.resolveProgram(e,aq)~=nil end
b.open=function(ar,aq)local as=require("shell.open")local av=z.sessionOf(a)
local aw=av and av.home;local at=ar[1]
local function au()
aq("Usage: open <file>                    in the program that suits it",d.dim)
aq("       open <folder>                  go there, and show what is in it",d.dim)
aq("       open with <file> [program]     every program that could, and why",d.dim)
aq("       open set .<ext> <program> [--system]   choose (--system: every user)",d.dim)
aq("       open unset .<ext> [--system]   forget the choice",d.dim)
aq("       open list                      the choices and what packages declare",d.dim)
aq("       open hints on|off              edit's suggestions",d.dim)end;if not at then au()return end;local function ay(aB)if aB then return as.SYSTEM_FILE end
return aw and(aw..
"/"..as.USER_FILE)or nil end
local function az(aB)
local aC,aD=pcall(e.exists,aB)return
as.parseDefaults(aC and aD and e.readFile(aB)or nil)end
local function ax(aB,aC)
local aD,aE=e.writeFileAtomic(aB,as.serializeDefaults(aC))if not aD then
aq("Not saved: "..tostring(aE or aB),d.error)end;return aD end
local function aA(aB,aC)if not a.execOne then
aq("open: the executor is unavailable",d.error)return end;local aD=a.execOne(aB.." "..as.quote(aC),
nil,true)for aF,aE in ipairs(aD or{})do
aq(aE[1],aE[2])end end
if at=="set"or at=="unset"then local aE=ar[#ar]=="--system"
local aB=(ar[2]or""):gsub("^%.",""):lower()if
aB==""or not aB:match("^[%w]+$")or#aB>8 then au()return end
if aE and not s(aq)then return end;local aC=ay(aE)if not aC then
aq("There is no home directory to keep your choice in.",d.error)return end;local aD=az(aC)
if at=="set"then local aF=ar[3]and
ar[3]:lower()
if not aF or aF=="--system"then au()return end;if not aj(aF)then
aq("'"..
aF.."' is not a command this machine has ('which "..aF.."').",d.error)return end;aD.ext[aB]=aF;if
ax(aC,aD)then
aq("."..
aB.." files now open in "..aF..
(aE and" for every user."or" for you."),d.highlight)end else aD.ext[aB]=nil;if
ax(aC,aD)then
aq("."..aB..": back to the ranking.",d.highlight)end end elseif at=="hints"then local aB=ay(false)if not aB or
(ar[2]~="on"and ar[2]~="off")then au()return end;local aC=az(aB)aC.hints=(
ar[2]=="on")if ax(aB,aC)then
aq("edit's suggestions are "..ar[2]..".",d.highlight)end elseif at=="list"then
local aB=as.gather(e,aw,nil,"")
local function aC(aE,aD)local aF={}for aG in pairs(aD.ext)do aF[#aF+1]=aG end
table.sort(aF)
aq(aE.. (#aF==0 and"  (none)"or""),d.title)for aH,aG in ipairs(aF)do
aq(string.format("  .%-8s %s",aG,aD.ext[aG]),d.fg)end end
aC("Your choices (~/"..as.USER_FILE.."):",aB.user)
aC("This machine's ("..as.SYSTEM_FILE.."):",aB.system)
aq("What installed packages open:"..
(#aB.decls==0 and"  (none)"or""),d.title)
for aE,aD in ipairs(aB.decls)do local aF={}
for aH in pairs(aD.exts)do aF[#aF+1]="."..aH end;table.sort(aF)
local aG=aD.markers and
("when a line starts "..table.concat(aD.markers," "))or(aD.as=="native"and"its own format"or
"can open")
aq(string.format("  %-8s %s  %s",aD.cmd,table.concat(aF," "),aG),d.fg)end;if aB.user.hints==false then
aq("edit's suggestions are off ('open hints on').",d.dim)end else local aC=at=="with"local aE=at;if aC then
aE=ar[2]end;if not aE then au()return end;local aB=g(aE)
local aG,aH=pcall(e.exists,aB)if not h(aB,aq)then return end;if not aG or not aH then
aq("open: no such file: "..aB,d.error)return end
if
e.isDirectory and e.isDirectory(aB)then b.cd({aB},aq)if a.isCLI then aq(a.cwd,d.fg)return end
for aJ,aK in
ipairs(a.tabs)do if aK.type=="shell"then a.activeTab=aJ;break end end;local aI,B=pcall(require,"shell.panels.home")if aI then
B.setView(a,"files")end;return end;local aD=as.rank(aB,as.gather(e,aw,aB))
if aC and not ar[3]then if#
aD==0 then
aq("Nothing here opens "..aB..".",d.warning)return end
aq("Programs that could open "..aB..", best first:",d.title)for aJ,aI in ipairs(aD)do
aq(string.format("  %-8s %3d  %s",aI.cmd,aI.score,aI.why),aJ==1 and
d.highlight or d.fg)end
aq("To use another:  open with "..
z.quoteWord(aE).." <program>",d.dim)
aq("To make it yours:  open set .".. (as.ext(aB)or"ext").." <program>",d.dim)return end
local aF=aC and ar[3]:lower()or(aD[1]and aD[1].cmd)if not aF then
aq("Nothing here opens "..aB.." ('open with' lists what could).",d.warning)return end;if

aF==as.EDITOR and not aC and(tonumber(av and av.tier)or 0)<2 then aq("Showing it: 'edit' needs ADMIN.",d.dim)
aA("more",aB)return end;if
not aC then
aq("Opening in "..aF..": "..aD[1].why..".",d.dim)end;aA(aF,aB)end end
b.alias=function(ar,aq)local au=_G._TOS and _G._TOS.profile;if not au then
aq("profile module unavailable",d.error)return end;local av=z.sessionOf(a)
if not ar[1]then
local aD=au.load(av)local aC={}
for aE in pairs(aD.aliases or{})do aC[#aC+1]=aE end;table.sort(aC)if#aC==0 then aq("(no aliases)",d.dim)
aq("Define one:  alias ll ls -l",d.dim)return end;for aF,aE in ipairs(aC)do
aq(string.format(" %-12s %s",aE,aD.aliases[aE]),d.fg)end;return end;local ax,ay=ar[1]:match("^([%w_%-]+)=(.+)$")if ax then
ar={ax,ay,table.unpack(ar,2)}end;local as=ar[1]:lower()if
not as:match("^[%w_%-]+$")then aq("Bad alias name: "..ar[1],d.error)
aq("Letters, digits, underscore and hyphen only.",d.dim)return end
local at=au.load(av)
if not ar[2]then
if at.aliases and at.aliases[as]then
aq(string.format(" %-12s %s",as,at.aliases[as]),d.fg)else aq(as..": not aliased",d.dim)end;return end
if#ar>2 then
for aC=2,#ar do if tostring(ar[aC]):find("%s")then
aq(
"An alias cannot hold a name with a space in it: "..ar[aC],d.error)return end end end;local aw=table.concat(ar," ",2)
local az=tostring(z.tokenizeSimple(aw)[1]or""):lower()if az==as then aq("An alias cannot expand to itself.",d.error)
aq("To add default flags, alias to a different name.",d.dim)return end;at.aliases=
at.aliases or{}at.aliases[as]=aw;local aA,aB=au.save(at,av)if
not aA then
aq(tostring(aB or"save failed"),d.error)return end;z.invalidateAliases(a)aq("alias "..as..
" -> "..aw,d.highlight)end
b.unalias=function(ar,aq)local au=_G._TOS and _G._TOS.profile;if not au then
aq("profile module unavailable",d.error)return end;if not ar[1]then
aq("Usage: unalias <name>",d.dim)return end;local av=z.sessionOf(a)
local as=ar[1]:lower()local at=au.load(av)
if not at.aliases or not at.aliases[as]then aq(
as..": not aliased",d.dim)return end;at.aliases[as]=nil;local aw,ax=au.save(at,av)if not aw then
aq(tostring(ax or"save failed"),d.error)return end;z.invalidateAliases(a)aq(
"Removed alias '"..as.."'.",d.highlight)end
b.du=function(ar,aq)local as=g(ar[1]or(a.cwd or"/"))if not h(as,aq)then
return end;if not e.exists(as)then
aq("No such file or directory: "..tostring(ar[1]),d.error)return end
local au,at=e.isDirectory(as)and e.list(as),0
if type(au)=="table"then for aw,av in ipairs(au)do local ax=av:gsub("/$","")
local ay=z.treeSize(e,e.join(as,ax))at=at+ay
aq(string.format(" %8s  %s",l(ay),ax),d.fg)end else
at=z.treeSize(e,as)end
aq(string.format(" %8s  %s (total)",l(at),as),d.title)end
b.df=function(ar,aq)local av,au=pcall(require,"kernel.monitor")local at=
e.mounts and e.mounts()or{}local as=16
for ax,aw in ipairs(at)do as=math.max(as,#
(aw.mountPoint or"?"))end
aq(string.format(" %-"..as.."s %8s %8s %8s  %s","Mount","Total","Used","Free","Use%"),d.title)
aq(string.rep("-",math.min(a.W,40+as)),d.dim)
if#at==0 then aq("(mount info unavailable)",d.dim)else
for ax,aw in ipairs(at)do
local ay=aw.total or 0;local az=aw.used or 0;local aB=ay-az;local aA=
ay>0 and math.floor(az*100/ay)or 0;local aC=(av and au.memBar)and
au.memBar(az,ay,8)or""
local aD=aA<80 and
d.fg or(aA<95 and d.warning or d.error)
aq(string.format(" %-"..as.."s %8s %8s %8s  [%s] %3d%%",aw.mountPoint or"?",l(ay),l(az),l(aB),aC,aA),aD)end end
if _G._TOS_ROOT_READONLY then aq("",d.dim)
aq("WARNING: the root filesystem is READ-ONLY.",d.error)
aq("Nothing TOS writes will survive a reboot — users, logs, packages,",d.dim)
aq("settings. Install to a writable drive, or unprotect this one.",d.dim)end
aq("A path's own size: 'du <path>'.  Removable media + pools: 'disk'.",d.dim)end
b.mem=function(ar,aq)
if ar and ar[1]=="--boot"then
local aE=_G._TOS and _G._TOS.bootMem
if type(aE)~="table"or#aE==0 then
aq("This boot was not profiled.",d.warning)
aq("Add  memprofile = true  to /etc/boot.cfg and reboot.",d.dim)return end;aq("=== Memory each boot stage used ===",d.title)
for aG,aF in
ipairs(aE)do local aH=aE[aG+1]
if aH then
aq(string.format(" %-30s %4dK  (%dK free after)",tostring(aF.stage),math.floor((
(aF.free or 0)- (aH.free or 0))/1024),math.floor((
aH.free or 0)/1024)),d.fg)else
aq(string.format(" %-30s %5dK free",tostring(aF.stage),math.floor((aF.free or 0)/1024)),d.dim)end end;return end
local aw,as=require("kernel.hal").freeMemory(),K.totalMemory()local ax=as-aw
local at=as>0 and math.floor(ax*100/as)or 0;local aA,az=pcall(require,"kernel.monitor")
local av=math.min(24,math.max(8,a.W-36))
local aB=(aA and az.memBar)and az.memBar(ax,as,av)or
(string.rep("#",math.floor(
at/100*av))..string.rep("-",av-
math.floor(at/100*av)))aq("=== Memory ===",d.title)
aq(string.format(" RAM:  %dK used / %dK total   (%d%% used, %dK free)",math.floor(
ax/1024),math.floor(as/1024),at,math.floor(aw/1024)),d.fg)
local aC=at<75 and d.highlight or(at<90 and d.warning or d.error)aq(" ["..aB.."]",aC)
local aD,au=pcall(function()
return i.getHAL().systemInfo()end)if aD and au and(au.memTierName or au.memTier)then
aq(
" Tier: ".. (au.memTierName or("T"..au.memTier)),d.dim)end
local ay=i.getSwap and i.getSwap()
if ay and ay.usage then local aF,aE=pcall(ay.usage)
if aF and type(aE)=="table"then
aq(string.format(" Swap: %dK / %dK on /var/swap   ('slow RAM' overflow)",math.floor((
aE.bytes or 0)/1024),math.floor((aE.max or 0)/1024)),d.dim)end else
aq(" Swap: off   (enable in Boot Settings for low-RAM overflow)",d.dim)end;if aw<16*1024 then
aq(" ! Low memory — near the ~16K danger zone.",d.warning)end
aq("Live usage: 'monitor'.  Hardware tiers: 'hw'.",d.dim)end
b.hw=function(ar,aq)local as=i.getHAL().systemInfo()
aq("=== Hardware ===",d.title)
aq(string.format(" CPU T%d    GPU T%d    RAM %s",as.cpuTier or 0,as.gpuTier or 0,as.memTierName or("T"..
(as.memTier or 0))),d.fg)local au,at=pcall(require,"kernel.datacard")if
au and at and at.detect then local av=at.detect()
aq(" Data card: "..
(av.present and av.name or"none"),av.present and d.fg or d.dim)end
aq(string.format(" Components: %d    Network: %s    Tunnel: %s",
as.components or 0,as.canNetwork and"yes"or"no",as.hasTunnel and"yes"or"no"),d.dim)
aq("Full component list: 'devices'.  Memory detail: 'mem'.  Live: 'monitor'.",d.dim)end;b.hardware=b.hw
b.ps=function(ar,aq)local az=n.getForeground(a.displayIdx)
local au=z.sessionOf(a)local av=(au and au.tier)or 0
local aA=au and au.user or"?"local as,aw,ax=false,false,nil
for aD,aC in ipairs(ar)do
if aC=="--verbose"then as=true elseif aC=="--tree"then aw=true elseif
aC:match("^%-[tv]+$")then
as,aw=as or aC:find("v")~=nil,aw or aC:find("t")~=nil elseif aC:match("^%d+$")then ax=math.tointeger(tonumber(aC))else
aq("Usage: ps [-t] [-v] [pid]",d.dim)return end end;local aB=package.loaded[T]local ay,at=true,nil;if aw or ax then
ay,at=pcall(require,T)end;if not ay then
aq(" The tree is not on this system, or there is no memory for it.",d.dim)end
if ay and at then
local aC=n.current and n.current()
local aD=at.gather({all=true,seat=a.displayIdx,session=au,shell=aC and aC.pid,small=a.H<22,tabs=not a.isCLI and a.tabs or nil,activeTab=a.activeTab})
if ax then local aE={"No such process."}
for aG,aF in ipairs(aD)do if aF.pid==ax then
aE=at.detail(aF)aE.label=aF.label end end;if aE.label then aq(aE.label,d.title)end
for aG,aF in ipairs(aE)do aq(" "..aF,
aE.label and d.fg or d.error)end else local aE=a.W-
((a.tier or 1)>=2 and not a.isCLI and 6 or 0)
aq(at.head(aE,true),d.title)
for aG,aF in ipairs(at.fold(aD,as and at.OPEN or nil))do
aq(at.line(aF,aE),
aF.isFg and d.highlight or
aF.kind=="proc"and not aF.tsr and d.fg or d.dim)end;if not as then
aq(" ps -t -v: open every +   ps <pid>: about one",d.dim)end end;if not aB then package.loaded[T]=nil end;return end;as=as and av>=2
if as then
aq(string.format(" %-4s %-14s %-8s %-3s %-10s %-6s %s","PID","Name","State","DSP","Owner","CPU","Caps"),d.title)else
aq(string.format(" %-4s %-16s %-8s %-3s %-10s %s","PID","Name","State","DSP","Owner","CPU"),d.title)end
aq(string.rep("-",as and 70 or 50),d.border)
for aD,aC in ipairs(n.list())do local aE=aC.user or"?"
if aE=="_kernel_"then aE="kernel"end;local aF=false
if av>=2 then aF=true elseif av>=1 and aE==aA then aF=true elseif av>=1 then aF="redacted"end
if aF==true then local aH=d.fg;local aG=aC.state;if aC.tsr then aG="TSR"end;if aC.pid==az then
aH=d.highlight;aG=aG.." *"elseif aC.tsr then aH=d.dim end
if as then local aI={}if
aC.caps then for aJ in pairs(aC.caps)do aI[#aI+1]=aJ end
table.sort(aI)end
aq(string.format(" %-4d %-14s %-8s %-3s %-10s %-6.1f %s",aC.pid,aC.name:sub(1,14),aG,tostring(
aC.display or"-"),(aE):sub(1,10),aC.cpuTime or 0,#aI>0 and
table.concat(aI,",")or"-"),aH)else
aq(string.format(" %-4d %-16s %-8s %-3s %-10s %.1fs",aC.pid,aC.name:sub(1,16),aG,tostring(aC.display or"-"),(aE):sub(1,10),
aC.cpuTime or 0),aH)end elseif aF=="redacted"then
aq(string.format(" %-4d %-16s %-8s %-3s %-10s   ",aC.pid,"(other user)","?","?","?"),d.dim)end end;aq("",d.dim)
aq(" * = foreground  |  -t: a tree  |  -v: caps (admin+)  |  live: 'monitor'",d.dim)end
b.monitor=function(ar,aq)
if z.needsTabs(a,aq,"monitor")then aq("The processes now:",d.dim)
b.ps({"-t"},aq)if e.exists("/tos/kernel/taskview.lua")then
aq(" Ctrl+T shows them live, on the whole screen.",d.dim)end;return end;local at,as=pcall(require,"shell.panels.monitorapp")if not at then
aq(
"Monitor unavailable: "..tostring(as),d.error)return end;as.open(a)end;b.top=b.monitor
local function ab(ar,aq)
aq("sudo runs a command once, and a live view runs it again every second.",d.warning)
aq("For a live one: sudo -s, then "..ar..". sudo -k ends it.",d.fg)end
local function ac(ar,as,aq)
local at=n and n.current and n.current()or nil;local av=at and at.printTo;if at then at.printTo=aq end
local aw,au=pcall(ar,as,aq)if at then at.printTo=av end;if aw then return end;if au=="interrupted"then
a.interrupted=true;aq("^C",d.dim)else
aq("Error: "..tostring(au),d.error)end end
b.watch=function(ar,aq)
if not ar[1]then
aq("Usage: watch [seconds] <command ...>",d.dim)
aq("  Opens a self-updating tab. e.g.  watch ps  ·  watch 2 df  ·  watch mem",d.dim)return end;local aw,at=1,tonumber(ar[1])if at then aw=2 else at=1 end;if at<1 then at=1 end;if not
ar[aw]then
aq("Usage: watch [seconds] <command ...>",d.dim)return end;local ax=z.lineArg(a,ar,aw)
local as=z.splitLine(ax)local au=(as[1]or""):lower()
local ay={edit=true,lua=true,monitor=true,top=true,watch=true,launcher=true,launch=true,apps=true,kiosk=true,chat=true,more=true,man=true,vault=true,keychain=true,passwd=true,tutorial=true,bootsettings=true,useradd=true,["tape-auth"]=true,mail=true,web=true,pic=true,write=true,calc=true,warhead=true,tetris=true,snake=true,ttt=true}if au=="sudo"and as[2]then
ab(ax:gsub("^%S+","watch",1),aq)return end;if ay[au]then
aq("Can't watch '"..
au.."' — it's interactive/screen-driven.",d.error)return end;do
local aA,aB,aC=z.tierRefusal(a,au)
if aA then aq(aA,d.error)a.lastDenial={cmd=au,need=aB,have=aC}return end end;if not c.openLiveTab then
aq("Live tabs aren't available in this shell.",d.error)return end;local av
local function az()if av then return av end
local aA={}if#as==0 then return aA end;local aB=as[1]:lower()local aD={}for aH=2,#as do
aD[#aD+1]=as[aH]end;local aE=z.tierRefusal(a,aB)if aE then
aA[#aA+1]={aE,d.error}return aA end;local aC=c.command(aB)if not aC then
local aI,aH=pcall(require,H)
if aI and aH and aH.getCommand then aC=aH.getCommand(aB,a.cwd)end end;if not aC then
aA[#aA+1]={
"Unknown command: "..aB.."  [E-801 ERR_UNKNOWN_CMD]",d.error}return aA end
local aF=function(aH,aI)aA[#aA+1]={tostring(aH),
aI or d.fg}end;a.unattended,a.interrupted=true,nil;ac(aC,aD,aF)
local aG=a.unattended=="asked"a.unattended=nil
if aG then
av={{"'"..aB..
"' asks a question, and a live tab has nobody to answer it.".." It was run once, and the answer was no.",d.error}}return av end;if a.interrupted then a.interrupted=nil
aF("Stopped. 'watch' starts it again.",d.warning)av=aA end;return aA end;c.openLiveTab("watch: "..ax,az,at)end
b.why=function(ar,aq)local az=require(D)local av=z.liveTier(a)
local as={title=d.title or d.highlight or d.fg,ok=
d.success or d.highlight or d.fg,err=d.error,fix=d.highlight or d.fg,dim=d.dim}local function at(aA)
for aC,aB in ipairs(aA)do aq(aB.text,as[aB.tone]or d.fg)end end
local aw=ar and ar[1]and ar[1]:lower()
if not aw then local aA=a.lastDenial
if aA and aA.cmd then
at(z.whyExplain(aA.cmd,aA.need,aA.have or av,true))return elseif aA then
aq("Your last blocked action needed "..z.tierName(aA.need).."; you are "..
z.tierName(aA.have or av)..".",d.error)
aq("Fix: run it on an admin/root account, or have an admin grant access.",as.fix)return end;local aB=a.lastFailure
if aB then
aq((aB.cmd and(aB.cmd.." failed:")or
"The last action failed:"),as.title)aq("  "..aB.text,d.error)
local aC,aE,aD=z.explainFailure(aB.text)if aD then aq("  "..aD,as.dim)end
if aC then at(aC)else
aq("No canned explanation for that one.",d.dim)
aq("`log` has the kernel's own record of it, and `doctor` checks",d.dim)
aq("memory, disks, services and security for a cause.",d.dim)end;return end
aq("Nothing has failed since the last command ran.",d.dim)
aq("why            — explain the last refusal or error.",d.dim)
aq("why <code>     — explain an error code: E-402, ERR_PATH_PROTECTED, K4.",d.dim)
aq("why <command>  — explain what a command needs and whether you can run it.",d.dim)return end;local ay=z.explainCode(ar[1])if ay then at(ay)return end
local au=tostring(ar[1]):upper()if
au:match("^E%-%d+$")or au:match("^ERR_")or au:match("^K%d+$")then
aq("TOS has no error code "..au..".",d.error)return end
local ax=az.entry(aw)
at(z.whyExplain(aw,ax and ax.tier or 0,av,ax~=nil))end;o("screendump","screendumpcmd")
b.crash=function(ar,aq)if not s(aq)then return end
local at=z.sessionOf(a)
if ar and ar[1]then local aw=ar[1]:find("/")and g(ar[1])or
("/var/crash/"..ar[1])
local az,ax,ay=pcall(e.readFile,aw,at)
if not az or not ax then
if tostring(ay):find("denied",1,true)then
aq(tostring(ay),d.error)else aq("No such crash report: "..aw,d.error)end;return end;for aA in(tostring(ax).."\n"):gmatch("(.-)\n")do
aq(aA,d.fg)end;return end;local av,au=pcall(e.list,"/var/crash",at)local as={}if
av and type(au)=="table"then
for ax,aw in ipairs(au)do aw=tostring(aw):gsub("/$","")if
aw~=""and aw~="NEW"then as[#as+1]=aw end end end
if#as==0 then
aq("No crash reports — clean so far.",d.dim)
aq("(TOS saves one here on a panic or an unrecoverable shell, so you",d.dim)aq(" can read it after rebooting.)",d.dim)return end
aq("Crash reports in /var/crash:",d.title or d.highlight or d.fg)for ax,aw in ipairs(as)do aq("  "..aw,d.fg)end
aq("Read one with:  crash <name>",d.dim)end
b.history=function(aq,ar)
local as=aq[1]and tonumber(aq[1])or#a.cmdHistory;if aq[1]and not tonumber(aq[1])then
ar("Not a number: "..aq[1],d.error)return end
for at,au in ipairs(a.cmdHistory)do if at>
#a.cmdHistory-as then
ar(string.format(" %3d  %s",at,au),d.dim)end end
if#a.cmdHistory==0 then ar("(no history)",d.dim)end end
b.uptime=function(ar,aq)local as=i.uptime()local at=math.floor(as/3600)local au=math.floor(
(as%3600)/60)local av=math.floor(as%60)
aq(string.format("Uptime: %dh %dm %ds (%.1fs total)",at,au,av,as),d.fg)end
b.date=function(ar,aq)
local as=i.getConfig and i.getConfig()or nil
if ar[1]=="tz"or ar[1]==J or ar[1]=="set"then local aB=(as and as.get and
as.get(J))or 0
local aA=tonumber(ar[2])
if not aA then aq("Timezone offset: "..aB.."h",d.fg)
aq("Usage: date tz <hours>   e.g. 'date tz -5'",d.dim)
aq("OpenComputers has no settable clock; this only shifts the",d.dim)
aq("DISPLAYED time relative to the world/host clock.",d.dim)return end;if aA<-23 or aA>23 then
aq("Offset must be between -23 and 23.",d.error)return end;if not s(aq)then return end;if not
(as and as.set)then aq("No writable config available.",d.error)
return end;as.set(J,aA)
local aC,aD=z.saveConfig(as)
aq("Timezone offset set to "..aA.."h. (was "..aB.."h)",d.highlight)if not aC then aq(aD,d.warning)end;return end;local av=ar[1]or"%Y-%m-%d %H:%M:%S"local aw=
(as and as.get and as.get(J))or 0
local at=_G._TOS and _G._TOS.fs;local ax=at and at.hostTime and at.hostTime()local ay=(ax or
os.time())+ (aw*3600)
local az,au=pcall(os.date,av,ay)if az and au then aq(tostring(au),d.fg)else
aq(tostring(au or"date error"),d.error)end end;b.time=b.date;o("keys","keyscmd")o("menu","menucmd")
b.tree=function(ar,aq)local as=g(
ar[1]or a.cwd)if not h(as,aq)then return end;if not
e.isDirectory(as)then
aq(
(e.exists(as)and"Not a folder: "or"No such folder: ")..ar[1],d.error)return end
local ax=tonumber(ar[2])or 3;local av=400;local at,au=0,false
local function aw(ay,az,aA)if au then return end;if aA>ax then return end
local aB=e.list(ay)or{}
table.sort(aB,function(aC,aD)
local aE=e.isDirectory(ay.."/".. (aC:gsub("/$","")))
local aF=e.isDirectory(ay.."/".. (aD:gsub("/$","")))if aE~=aF then return aE end;return aC<aD end)
for aC,aD in ipairs(aB)do if at>=av then au=true;return end;local aE=aD:gsub("/$","")
local aG=ay=="/"and(
"/"..aE)or(ay.."/"..aE)local aF=e.isDirectory(aG)local aH=(aC==#aB)
local aI=aH and"`-- "or"|-- "local aJ=aF and d.dir or d.fg;aq(az..
aI..aE.. (aF and"/"or""),aJ)at=at+1;if aF then
aw(aG,az.. (aH and"    "or
"|   "),aA+1)end end end;aq(as,d.title)aw(as,"",1)if au then
aq(string.format("(truncated at %d entries; raise the limit or narrow the path)",av),d.dim)end end
b.whoami=function(ar,aq)local as=f and f.getSession(a.st)
aq(
(as and as.user or a.who).." ("..z.tierName(z.liveTier(a))..")",d.fg)end
b.passwd=function(ar,aq)
if not f then aq("No user system",d.error)return end;local ax=f.getSession(a.st)local at=ax and ax.user or"root"local as=
ar and ar[1]or at
local ay=as==at and f.getUser and f.getUser(at)if ay and ay.isGuest then
aq("The guest account has no password to change.",d.error)return end
if as~=at then if
(a.userTier or 0)<2 then
aq("Only an admin can change another account's password.",d.error)return end
if f.exists and
not f.exists(as)then aq("No such user: "..as,d.error)return end end;local av;if as==at then
av=j("Current password for "..as..": ",64,true)if not av then return end end;local au=j("New password for "..
as..": ",64,true)if not au then
return end
local aB=j("Confirm new password for "..as..": ",64,true)if aB~=au then
a.lastOut={"Passwords do not match — unchanged.",d.error}return end;if au==""then
a.lastOut={"Password cannot be empty.",d.error}return end
local az,aw=f.changePassword(at,as,av,au)local aA="Password changed for "..as.."."
if az and aw then a.lastOut={aA.." "..
tostring(aw),d.warning}elseif az then
a.lastOut={aA,d.highlight}else a.lastOut={tostring(aw),d.error}end end
local function ak(aq,ar,as)local aw=a.st
local au=f.registerSession and f.registerSession(aq)or nil;local ax,av=pcall(require,I)
local at=ax and av.current and av.current()local ay=at and at.principal;if au then a.st=au end
if at then at.principal=aq end;local az,aA=pcall(ar)a.st=aw;if at then at.principal=ay end;if au and f.logout then
pcall(f.logout,au)end;if not az then
as("sudo: "..tostring(aA),d.error)end end
local function v()if not a._sudo then return false end;a.st=a._sudo.origSt
local as,aq=pcall(require,I)local ar=as and aq.current and aq.current()if ar then
ar.principal=a._sudo.origPrincipal end;if a._sudo.token and f.logout then
pcall(f.logout,a._sudo.token)end;a._sudo=nil;return true end;a.sudoDrop=v
b.sudo=function(ar,aq)
if not f then aq("No user system",d.error)return end;local au=z.sessionOf(a)local as=ar[1]
if as=="setup"then if not x(aq)then return end
local aD=2;if ar[2]=="root"then aD=3 elseif ar[2]and ar[2]~="admin"then
aq("Usage: sudo setup [admin|root]",d.dim)return end
local aC=j("New elevation password: ",64,true)
if not aC or aC==""then aq("Aborted.",d.dim)return end;if j("Confirm: ",64,true)~=aC then
aq("Passwords do not match.",d.error)return end
local aE,aF=f.setElevation(au,aC,aD)
if aE then
aq("Elevation configured (cap: "..z.tierName(aD)..").",d.highlight)else aq(tostring(aF),d.error)end;return elseif as=="off"then if not x(aq)then return end
local aC,aD=f.clearElevation and f.clearElevation(au)if aC then aq("Elevation disabled.",d.highlight)else
aq(tostring(aD or"unavailable"),d.error)end;return elseif as=="-k"then
aq(
v()and"Elevated session dropped."or"No active elevation.",d.dim)return end;if not as then
aq("Usage: sudo <command> | sudo -s | sudo -k | sudo setup [admin|root] | sudo off",d.dim)return end
if
z.liveTier(a)<1 then aq("sudo: guests cannot elevate.",d.error)return end;local aw=as:lower()local av=aw=="watch"local ay=(
package.loaded["shell.panels.executor"]or{}).LIVE_SHORT or
{}for aC=2,#ar do
av=av or
ar[aC]=="--live"or(ar[aC]=="-f"and ay[aw])end;if av then
ab(z.lineArg(a,ar,1),aq)return end;local az=f.elevationInfo and f.elevationInfo()or
{configured=false}if
not az.configured then
aq("sudo: elevation is not configured. Root: sudo setup [admin|root]",d.warning)return end
local aA=z.lineArg(a,ar,1)local ax=j("[sudo] elevation password: ",64,true)if ax==nil then
aq("Aborted.",d.dim)return end;local at,aB=f.elevate(au,ax)if not at then
aq("sudo: "..tostring(aB or
"elevation failed"),d.error)return end
if as=="-s"then v()
local aD=f.registerSession and
f.registerSession(at)or nil;local aF,aE=pcall(require,I)
local aC=aF and aE.current and aE.current()
a._sudo={origSt=a.st,origPrincipal=aC and aC.principal,token=aD}if aD then a.st=aD end;if aC then aC.principal=at end
aq("Elevated to "..
z.tierName(at.tier)..". 'sudo -k' or 'logout' drops it.",d.highlight)return end
ak(at,function()if not a.execOne then aq("sudo: executor unavailable",d.error)
return end;local aC=a.execOne(aA)if
type(aC)=="table"then
for aE,aD in ipairs(aC)do if type(aD)=="table"then aq(aD[1],aD[2]or d.fg)else
aq(tostring(aD),d.fg)end end end end,aq)end
local function w()local aq=package.loaded["shell.panels.dialogs"]return
a.isCLI or not aq or aq.mayLeave(a)end
b.logout=function(aq,ar)if w()then z.logout(a)end end
b.cli=function(ar,aq)if a.isCLI then
aq("You are already at the command line. Type 'tui' for the full interface.",d.dim)return end;a._exitTo="cli"end
b.tui=function(ar,aq)if a.isCLI then aq("Returning to the full interface…",d.dim)
a._exitTo="tui"return end
aq("You are already in the full interface. Type 'cli' for the command line.",d.dim)end
b.reboot=function(ar,aq)local as,at=z.canPowerOff(a)
if not as then aq(at,d.error)return end;if w()then i.reboot()end end
b.shutdown=function(ar,aq)local as,at=z.canPowerOff(a)
if not as then aq(at,d.error)return end;if w()then i.shutdown()end end
b.env=function(aq,ar)local av,as=pcall(require,"kernel.env")if not av then
ar("Env module unavailable",d.error)return end;local au=i.getProc()local at=
au and au.current()or nil
if aq[1]then
local aw,ax=aq[1]:match("^([%w_]+)=(.*)$")if not aw and aq[2]and aq[1]:match("^[%w_]+$")then
aw,ax=aq[1],table.concat(aq," ",2)end
if aw then as.write(at,aw,ax)ar(aw.."="..
ax,d.highlight)local ay=nil
for az in
(aw=="PATH"and ax or""):gmatch("[^:]+")do local aA=false;for aC,aB in ipairs(z.SYSTEM_BIN_DIRS)do
aA=aA or e.normalize(az)==aB end;if not aA then ay=ay or az end end
if ay then
ar("Programs can read it, but the shell does not look in "..
ay..
": it looks for "..
"commands only in "..

table.concat(z.SYSTEM_BIN_DIRS,", ").."."..
(z.liveTier(a)>=2 and
" To run one from there: 'run "..e.join(ay,"NAME.lua").."'."or""),d.dim)end else local ay=as.read(at,aq[1])
ar(aq[1].."="..tostring(ay or""),d.fg)end else local ax,aw=as.list(at),{}for ay in pairs(ax)do aw[#aw+1]=ay end
table.sort(aw)for az,ay in ipairs(aw)do
ar("  "..ay.."="..tostring(ax[ay]),d.fg)end end end;b.export=b.env;b.set=b.env
b["tape-menu"]=function(ar,aq)
local ay,at=pcall(require,"shell.launcher")if not ay or not at then
aq("Menu engine unavailable (low RAM?)",d.error)return end;if not q or not q.getSize then
aq("tape-menu needs a screen.",d.error)return end
local function az(aF)local aG={}
local aH=z.splitLine(aF)if#aH==0 then return aG end;local aI=aH[1]local aK={}
for aN=2,#aH do aK[#aK+1]=aH[aN]end;local aL=z.tierRefusal(a,aI:lower())if aL then
aG[#aG+1]={aL,d.error}return aG end;local aJ=c.command(aI:lower())if not aJ then
local aO,aN=pcall(require,H)
if aO and aN and aN.getCommand then aJ=aN.getCommand(aI,a.cwd)end end
if not aJ then aG[#aG+1]={
"Unknown command: "..aI,d.error}return aG end
local aM=function(aN,aO)aG[#aG+1]={tostring(aN),aO or d.fg}end;ac(aJ,aK,aM)return aG end;local av=E.list and E.list("tape_drive")()
if
not av then aq("No tape drive found.",d.error)return end;local as=E.proxy(av)
local aA,aB=pcall(function()return as.isReady()end)
if not aA or not aB then aq("No tape inserted.",d.warning)return end
local aC=(as.getSize and as.getSize())or 0
if aC<=0 then aq("Tape is empty.",d.warning)return end
local au=j and j("Tape menu passphrase: ",64,true)or nil
if not au or au==""then aq("Cancelled.",d.dim)return end;local aD,aw=pcall(require,"kernel.vault")if not aD or not aw then
aq("vault unavailable",d.error)return end
local ax,aE=at.readTapeMenuFromDrive(as,au,aw)if not ax then aq(tostring(aE),d.error)return end
at.run({display=q,profile=ax,runLine=az,title="Tape toolbox"})if c.drawAll then pcall(c.drawAll)end end
b.clip=function(ar,aq)local av,as=pcall(require,"kernel.clipboard")if not av or not as then
aq(
"Clipboard unavailable: "..tostring(as),d.error)return end;local at=a.displayIdx;local au=ar[1]
if not
au then
aq("Clipboard: "..as.describe(at),d.title)local aw=as.get(at)
if aw and not as.isEmpty(at)then
local ax=math.min(#aw,10)for ay=1,ax do aq("  "..aw[ay],d.fg)end;if#aw>ax then
aq("  ... "..
(#aw-ax).." more line(s)",d.dim)end end
aq("Usage: clip [set <text> | clear]   Copy: "..
(function()local ay,ax=pcall(require,V)
return(ay and ax)and
ax.label("copy",a.who)or"Ctrl+Insert"end)(),d.dim)return end;if au=="clear"then as.clear(at)
aq("Clipboard cleared.",d.highlight)return end
if au=="set"then
local aw=table.concat(ar," ",2)
if aw==""then aq("Usage: clip set <text>",d.warning)return end;local ay,ax=as.set(aw,at)if not ay then
aq("Could not set clipboard: "..tostring(ax),d.error)return end;if ax then
aq("Clipboard set, TRUNCATED at the cap: "..
as.describe(at),d.warning)else
aq("Clipboard: "..as.describe(at),d.highlight)end;return end;aq("Usage: clip [set <text> | clear]",d.warning)end;o("desktop","desktopcmd")o("actions","actionscmd")
b.settings=function(ar,aq)if
z.needsTabs(a,aq,"settings")then return end
local at,as=pcall(require,"shell.panels.settingsapp")if not at then
aq("Settings unavailable: "..tostring(as),d.error)return end;as.open(a)end
b.lang=function(ar,aq)local aw,as=pcall(require,"kernel.i18n")if not aw or not as then
aq(z.loadFailure("lang",as),d.error)return end;local at=ar[1]
if not at then
aq(Q..as.language().."  ("..
as.languageName()..")",d.title)aq("Installed catalogs:",d.fg)for aB,aA in ipairs(as.available())do
local aC=(
aA.code==as.language())and" * "or"   "
aq(aC..string.format("%-8s %s",aA.code,aA.name),d.fg)end
aq("Usage: lang <code> | lang system <code> | lang dump [path]",d.dim)
aq("Catalogs are DATA files at /usr/lang/<code>.lang: MANUAL.md, 10.2.",d.dim)return end
if at=="system"then if not s(aq)then return end;local aA=ar[2]if not aA then
aq("Usage: lang system <code|en>",d.dim)return end;local aB,aC=as.setLanguage(aA)
if not aB then aq(
"Cannot set: "..tostring(aC),d.error)return end
aq("System language: "..as.language(),d.highlight)if r and r.set then r.set("language",aA)local aD,aE=z.saveConfig(r)if not aD then
aq(aE,d.warning)end end;return end
if at=="dump"then
local aB=g(ar[2]or"/tmp/lang-template.lang")local aC=as.keysSeen()if#aC==0 then
aq("No keys seen yet — visit a few screens first (log out/in, open the Desktop).",d.warning)return end
local aA={"-- TOS language catalog template (every t() key seen this session).","-- Translate the values, set meta.code/name, save as /usr/lang/<code>.lang,","-- then run `lang <code>`. Untranslated keys keep their English default.","-- An admin can write there directly, or ship the catalog as a package.","return {",'  meta = { code = "xx", name = "Language name" },',"  strings = {"}for aG,aF in ipairs(aC)do
aA[#aA+1]=string.format("    [%q] = %q,",aF.key,aF.default)end;aA[#aA+1]="  },"
aA[#aA+1]="}"
if not m(aB)then aq("Cannot write: "..aB,d.error)return end
local aE,aD=e.writeFile(aB,table.concat(aA,"\n").."\n")if aE then
aq("Template with "..#aC.." key(s) -> "..aB,d.highlight)k()else aq(R..aB,d.error)
if aD then aq(tostring(aD),d.dim)end end;return end;local ax,ay=as.setLanguage(at)if not ax then
aq("Cannot set '"..tostring(at)..
"': "..tostring(ay),d.error)aq("Run 'lang' to list installed catalogs.",d.dim)
return end
local av=z.sessionOf(a)local az,au=pcall(require,"kernel.profile")
if az and au and au.load and
au.save then local aA=au.load(av)aA.lang=as.language()
local aB,aC=au.save(aA,av)
if aB then
aq(Q..as.language().."  (saved to your profile)",d.highlight)else
aq("Language set for this session (profile save failed: "..tostring(aC)..")",d.warning)end else
aq(Q..as.language().."  (this session)",d.highlight)end end end