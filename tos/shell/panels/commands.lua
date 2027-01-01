local n,j,o,p,r="computer","extras","inventory","kernel.hal","shell.panels.commands."
local k={}
local l={help={category="core",tier=0,help="Quick help (install-aware); 'man' for detail"},man={category="core",tier=0,help="Detailed manual page for a command/topic"},why={category="core",tier=0,help="Explain the last error, an error code (E-402, K4), or what a command needs"},screendump={category="core",tier=1,help="Capture this screen to a text file (for bug reports)"},crash={category="core",tier=2,help="List/read crash post-mortems saved in /var/crash"},about={category="core",tier=0,help="OS info: version, codename, hardware summary"},ver={category="core",tier=0,help="TOS version info",alias="about"},echo={category="core",tier=0,help="Print arguments"},notify={category="core",tier=1,help="Raise a dialog box on every seat (the intrusive 'echo')"},tutorial={category="core",tier=0,help="Replay the welcome walkthrough (--reset to see it again at login)"},cls={category="core",tier=0,help="Clear the screen"},clear={category="core",tier=0,help="Clear the screen",alias="cls"},cd={category="core",tier=0,help="Change directory"},ls={category="core",tier=0,help="List directory entries"},dir={category="core",tier=0,help="List directory entries",alias="ls"},pwd={category="core",tier=0,help="Print working directory"},cat={category="core",tier=0,help="Print file contents"},type={category="core",tier=0,help="Print file contents",alias="cat"},more={category="core",tier=0,help="Page through a file"},head={category="core",tier=0,help="Print the first lines of a file"},tail={category="core",tier=0,help="Print the last lines of a file: tail [-n N] <file> (watch tail to follow it)"},mkdir={category="core",tier=1,help="Make a directory"},touch={category="core",tier=1,help="Create an empty file"},compress={category="core",tier=1,help="Compress a file with the data card (-> .tcz)"},decompress={category="core",tier=1,help="Restore a .tcz file compressed by 'compress'"},rm={category="core",tier=1,help="Remove a file (--hard skips trash)"},trash={category="core",tier=1,help="Per-user trash: list/empty/restore"},vault={category="core",tier=1,help="Encrypt/decrypt files, tapes, or in-place (passphrase-based)"},keychain={category="core",tier=1,help="Per-user passphrase stash (unlocked with login password)"},cp={category="core",tier=1,help="Copy a file"},mv={category="core",tier=1,help="Move/rename a file"},find={category="core",tier=0,slow=true,help="Find files by name"},grep={category="core",tier=0,help="Search a file for a pattern"},wc={category="core",tier=0,help="Count lines/words/bytes"},df={category="core",tier=0,help="Disk space per mount (with usage bars)"},du={category="core",tier=0,slow=true,help="Size of a path on disk (recursive)"},mem={category="core",tier=0,help="Memory report: RAM + swap usage, tier, danger zone"},hw={category="core",tier=0,help="Hardware inventory: tiers, data card, components"},hardware={category="core",tier=0,help="Hardware inventory",alias="hw"},ps={category="core",tier=0,help="List processes (-t as a tree, -v for caps, or one PID)"},monitor={category="core",tier=0,help="Live System Monitor: processes, services, memory (also Ctrl+T)"},top={category="core",tier=0,help="Live System Monitor",alias="monitor"},watch={category="core",tier=0,help="Open a live, self-updating tab for a command (e.g. watch ps)"},history={category="core",tier=0,help="Show command history"},uptime={category="core",tier=0,help="Show kernel uptime"},date={category="core",tier=0,help="Show date/time (date tz <h> to set offset)"},time={category="core",tier=0,help="Show date/time",alias="date"},menu={category="core",tier=1,help="Adjust the menu bar (show/add/hide/rename/move/reset)"},keys={category="core",tier=0,help="Show or change TOS's standard keyboard shortcuts"},["tape-menu"]={category="core",tier=1,help="Personal command menu from your identity tape (keycard)"},desktop={category="core",tier=0,help="The Desktop: open it, make shortcuts, arrange the tiles ('desktop help')"},clip={category="core",tier=0,help="Show, set or clear the text clipboard"},settings={category="core",tier=0,help="Open the Settings app (theme, status bar, desktop, system)"},actions={category="core",tier=0,help="Find what can be done and do it, without knowing the command"},lang={category="core",tier=0,help="Show or set the UI language (data catalogs in /usr/lang)"},tree={category="core",tier=0,help="Show directory tree"},whoami={category="core",tier=0,help="Show current user"},passwd={category="core",tier=0,help="Change your password, or (admin) another's"},sudo={category="core",tier=1,help="Run a command with elevated privileges (sudo <cmd> | -s | -k | setup)"},logout={category="core",tier=0,help="Log out of this session"},cli={category="core",tier=0,help="Drop to the command-line shell (same commands, no panels)"},tui={category="core",tier=0,help="Return to the full panels interface"},reboot={category="core",tier=0,help="Reboot the system"},shutdown={category="core",tier=0,help="Shut the system down"},which={category="core",tier=0,help="Show what a command name resolves to (built-in, package, or program)"},open={category="core",tier=0,help="Open a file in the program that suits it ('open with' says why)"},alias={category="core",tier=0,help="Per-user command aliases: 'alias' lists, 'alias ll ls -l' defines"},unalias={category="core",tier=0,help="Remove a command alias"},env={category="core",tier=0,help="Show environment variables"},export={category="core",tier=0,help="Set an environment variable"},set={category="core",tier=0,help="Set an environment variable",alias="export"},kill={category="admin",tier=2,help="Kill a process by PID (-t: and what it started)"},fg={category="admin",tier=2,help="Bring a process to foreground"},srm={category="admin",tier=1,slow=true,help="System Repair & Maintenance: status/scan/repair/baseline (front door for doctor+verify)"},verify={category="admin",tier=2,slow=true,help="File integrity vs the manifest (vs 'doctor' = runtime health)"},doctor={category="admin",tier=1,slow=true,help="Runtime health: memory/disk/services/power/security ('verify' = files)"},backup={category="admin",tier=2,slow=true,help="Snapshot/inspect/restore a directory tree"},pkg={category="pkg",tier=1,slow=true,help="Package manager: list/search/install/upgrade/outdated/uninstall/enable/disable/make-disk"},install={category="pkg",tier=2,help="Install a package (shortcut for 'pkg install')",alias="pkg"},uninstall={category="pkg",tier=2,help="Remove a package (shortcut for 'pkg uninstall')",alias="pkg"},diag={category="admin",tier=1,help="Runtime health",alias="doctor"},optimize={category="admin",tier=1,help="Optimizations: power profile, display buffer, time slices, disk swap"},swap={category="admin",tier=1,help="Disk swap ('slow RAM' on /var/swap): status/keys/now/clear/on/off/auto"},bootsettings={category="admin",tier=2,help="Edit boot profile/verbosity/toggles (DEL during boot = visual editor)"},kiosk={category="admin",tier=2,help="Kiosk-mode info (log in as 'kiosk' to activate)"},profile={category="core",tier=0,help="Per-user profile (theme, env, startup, prompt)"},programs={category="admin",tier=2,help="List installed executables"},log={category="admin",tier=2,help="Show recent kernel log"},bg={category="admin",tier=2,help="Run a script in the background"},run={category="admin",tier=2,help="Run a Lua file directly"},lua={category=j,tier=3,help="Run Lua code, or open the Lua REPL (root only)"},edit={category="admin",tier=2,help="Open a file in the editor"},flash={category="admin",tier=3,help="Flash a BIOS to EEPROM (root only)"},protect={category="admin",tier=3,help="Stand down protected-path guards for this session (root only)"},reclaim={category="admin",tier=3,help="Remove leftover OpenOS files after installing over it (root only)"},users={category="admin",tier=2,help="List users (tier-filtered)"},useradd={category="admin",tier=2,help="Create a new user (root; admins if allowed)"},userdel={category="admin",tier=2,help="Delete a user (root; admins if allowed)"},usermod={category="admin",tier=2,help="Modify a user (root; admins if allowed)"},lsdev={category="admin",tier=1,help="List connected components (devices)"},devices={category="admin",tier=1,help="List connected components",alias="lsdev"},mount={category="admin",tier=2,help="Mount a disk"},umount={category="admin",tier=2,help="Unmount a path"},jbod={category="admin",tier=2,help="Disk pooling: combine several disks into one mount (opt-in)"},netfs={category="admin",tier=2,help="Remote shares: mount a directory exported by another TOS machine"},theme={category="admin",tier=1,help="Pick a preset theme for yourself (custom colours admin-only)"},colors={category="admin",tier=1,help="Pick a theme",alias="theme"},service={category="admin",tier=1,help="Start/stop/restart/list rc.d services"},cron={category="admin",tier=2,help="Manage cron jobs"},redstone={category=j,tier=1,help="Redstone I/O (requires peripheral.redstone cap)"},rs={category=j,tier=1,help="Redstone I/O",alias="redstone"},robot={category=j,tier=1,help="Robot control (requires peripheral.robot cap)"},inventory={category=j,tier=1,help="Inventory control (requires peripheral.inventory cap)"},inv={category=j,tier=1,help="Inventory control",alias=o},component={category=j,tier=2,help="Generic component invocation"},compat={category=j,tier=0,help="OpenOS compat layer status"},overlay={category=j,tier=3,help="Copy-on-write root: keep writes on another disk, then merge or forget them"},strip={category=j,tier=3,help="Take a feature group (network, internet, jbod, i18n, cluster) off this machine, or put it back"},disk={category=j,tier=2,help="Removable disks: list/info/eject (install from one = 'pkg install', pooling = 'jbod', space = 'df')"},drive={category=j,tier=1,slow=true,help="Unmanaged (raw) drives: list/info/format/mount/check/defrag (needs 'blockfs')"},tape={category=j,tier=1,help="Tape archive (via the tape package)"},deploy={category=j,tier=3,slow=true,help="Create install disk from running system"},chat={category=j,tier=1,help="Network chat"},mail={category=j,tier=1,help="Mesh email (needs the 'mail' add-on): 'mail' opens the inbox; mail send/read/delete"},helper={category=j,tier=0,help="What you usually do now, to run at one key (needs the 'helper' add-on; learns as you use it)"},intercom={category=j,tier=1,help="Announcement system (needs the 'intercom' add-on): say/play a tape cue + broadcast it"},["cluster-setup"]={category=j,tier=3,help="Set this machine up as a cluster Master or Manager (guided; works before anything is installed)"},rbmk={category=j,tier=1,help="RBMK reactor supervisor (needs the 'rbmk-control' add-on): survey/status/limits/scram/skala/wall/guard"},rsh={category=j,tier=2,help="Remote shell client"},scp={category=j,tier=2,help="Network file copy"},ssh={category=j,tier=2,help="Remote shell client",alias="rsh"},share={category=j,tier=2,help="Network file copy",alias="scp"},screen={category=j,tier=1,help="Seat/screen info; 'screen res <auto|max|WxH>' sets resolution"},net={category=j,tier=1,help="Network admin (trust, peers, servers, ports)"},ping={category=j,tier=1,help="Network ping"},hostname={category=j,tier=0,help="Show device type + hostname; 'hostname <name>' sets it (admin)"},config={category=j,tier=2,help="Show /etc/tos.cfg, the machine's settings (read-only)"},battery={category=j,tier=0,help="Power management info"},internet={category=j,tier=1,help="Internet card: status, a test fetch, and the machine-wide on/off"},audio={category=j,tier=1,help="Audio feedback controls"}}
local q={net="net",ping="net",chat="net",rsh="net",scp="net",ssh="net",share="net",mail={"module:mail","net"},helper="module:helper",intercom={"module:intercom","net"},swap="swap",audio="audio",compat="compat",jbod="jbod",netfs="net",compress="component:data",decompress="component:data",redstone="component:redstone",rs="component:redstone",robot="component:robot",inventory=o,inv=o,tape="module:tape",["tape-menu"]="component:tape_drive",internet="component:internet"}k.NEEDS=q
function k.needMet(a)if not a then return true end;if type(a)=="table"then for f,e in ipairs(a)do if not
k.needMet(e)then return false end end
return true end;local b=_G._TOS or{}if
a=="net"then return b.net~=nil end
if a=="swap"then return b.swap~=nil end;if a=="jbod"then return b.jbod~=nil end;if a=="audio"then
return b.audio~=nil end;if a=="compat"then return b.compat~=nil end;if a==
"cluster"then return b.cluster_worker~=nil end
local c=a:match("^component:(.+)$")
if c then local e,f=pcall(require,"component")if not e then return false end;for g in
f.list(c)do return true end;return false end
if a==o then local e,f=pcall(require,"component")if not e then return false end
for h,g in
ipairs({"inventory_controller","transposer","tank_controller"})do for h in f.list(g)do return true end end;return false end;local d=a:match("^module:(.+)$")
if d then
local f,e=pcall(require,"shell.panels.helpers")if
f and e.mayHavePackages and not e.mayHavePackages()then return false end
return(b.pkg and b.pkg.info and
b.pkg.info(d))~=nil end;return true end
function k.helpList(a)a=a or 0;local b={}
for e,d in pairs(l)do if d.alias then b[d.alias]=b[d.alias]or{}
table.insert(b[d.alias],e)end end;local c={core={},admin={},extras={}}
for d,e in pairs(l)do
if not e.alias and
(e.tier or 0)<=a and k.needMet(q[d])then local f=d;if b[d]then
table.sort(b[d])
f=d.." ("..table.concat(b[d],", ")..")"end;local h=
c[e.category=="pkg"and"admin"or e.category]or c.extras
h[#h+1]={name=f,help=e.help,manual=e.manual}end end;for e,d in pairs(c)do
table.sort(d,function(f,g)return f.name<g.name end)end;return c end;function k.entry(a)return a and l[a]or nil end
local m=setmetatable({},{__index=function(b,a)local c=l[a]return c and
c.category or nil end,__pairs=function()
return function(b,a)
local c,d=next(l,a)while c and not d.category do c,d=next(l,c)end;if c then
return c,d.category end end end})
function k.build(a,b)local g={}local c={}
local function h(y)y=tostring(y or""):lower()return

y:find("memory",1,true)~=nil or y:find("buffer alloc",1,true)~=nil end
local function i()local y=_G._TOS and _G._TOS.kernel
if y and y.gc then pcall(y.gc)return end;if type(collectgarbage)=="function"then
pcall(collectgarbage,"collect")end end
local w={"shell.filemove","kernel.monitor","kernel.pipe","shell.tutorial","kernel.sysinfo","kernel.diag","shell.panels.home","shell.panels.ui"}
local function e(y)local z=0
for B in pairs(package.loaded)do
local C=B:match("^shell%.panels%.commands%.(%w+)$")
if C and C~=y then package.loaded[B]=nil;c[C]=c[C]or false end end;for B in pairs(c)do if B~=y then c[B]=nil;z=z+1 end end;if z>0 then
for C,B in
pairs(m)do if B~=y and not c[B]then g[C]=nil end end end;local A=false;for C,B in ipairs(w)do
if
package.loaded[B]and not
(package.loaded["shell.panels"]and B:find("panels"))then package.loaded[B],A=
nil,true end end;if z>0 or
A then i()end;return z end;local s=10
local function t()local A,y=pcall(require,n)if
not(
A and type(y)=="table"and y.freeMemory and y.totalMemory)then return false end
local z=y.totalMemory()/8;return require(p).freeMemory(z)<z end;function a.roomForProgram()return t()and e()or 0 end;local d
local function x()
local y=package.loaded["kernel.event"]
if d or not
(type(y)=="table"and y.interval and y.cancelTimer)then return end
d=y.interval(s,function()
local z=require(n).uptime()- (a.lastCommandAt or 0)if next(c)and z>=s and t()then e()end;if not next(c)then
y.cancelTimer(d)d=nil end end,"shell.commands")end;a.releaseCommands=e
function a.commandsEnd()
local y=package.loaded["kernel.event"]if d and y then y.cancelTimer(d)end;d=nil
local z,A=package.loaded[p],512*1024;if z and z.freeMemory(A)<A then e()end end
local function u(y)if c[y]then return end;local E=_G._TOS and _G._TOS.fs
local F,C=pcall(function()
return E.size(
"/tos/shell/panels/commands/"..y..".lua")end)local B=package.loaded[p]local A,z=true,nil
if F and type(C)=="number"and
B then local I=math.floor(2.4*C)+48*1024
if
B.freeMemory(I)<I then e(y)I=math.floor(1.6*C)if B.freeMemory(I)<I then
A,z=false,"not enough memory"end end end;local D=A;if D then A,z=pcall(require,r..y)end;if
not A and D and h(z)then e(y)A,z=pcall(require,r..y)end;if not A and D and
h(z)then i()A,z=pcall(require,r..y)end
if
not A then local J=h(z)local I=
(a.K and a.K.getLog and a.K.getLog())or nil;if I and I.warn then
I.warn("commands",
"Failed to load category '"..y.."': "..tostring(z))end
if J then local M=""
local O,L=pcall(require,n)if O and L and L.freeMemory then
local Q=B and B.freeMemory()or L.freeMemory()
M=string.format(" (%dKB free)",math.floor(Q/1024))end
local K=package.loaded["kernel.bootcfg"]
local N=type(K)=="table"and K.belowFloor and K.belowFloor()
local P=
N and
string.format(" — this machine has %d KB and TOS needs %d KB: add memory.",N,K.FLOOR_KB)or not a.isCLI and
" — type 'cli': the command line leaves room for them."or" — free RAM (close tabs / reboot) and they'll load on next use."
a.lastOut={"'"..
y.."' commands need more memory than is free"..M..P,(a.T and a.T.error)or nil}else c[y]=true end;return end;local G,H=pcall(z,g,a,b)
if not G then local I=
(a.K and a.K.getLog and a.K.getLog())or nil;if I and I.warn then
I.warn("commands","Category '"..y..
"' register error: "..tostring(H))end end;c[y]=true;x()end;local f={}
do local function y(D,E)
D(E,(a.T and a.T.error)or nil)end;local function z(D,E)
D(E,(a.T and a.T.dim)or nil)end
local function A()
if a and a.U and a.st and a.U.getSession then
local E,D=pcall(a.U.getSession,a.st)if
E and type(D)=="table"and type(D.tier)=="number"then return D.tier end end;return 0 end
local function C(D)local F,E=pcall(require,"shell.panels.helpers")if
F and E and E.canPowerOff then local G,H=E.canPowerOff(a)
if not G then y(D,tostring(H))return false end;return true end;if A()<2 then
y(D,"Admin tier required to power off.")return false end;return true end
local function B(D,E)if not C(D)then return end
z(D,"(rescue: the core commands could not load, using the built-in)")local F=a.K;if F then local I=E and F.reboot or F.shutdown
if I then pcall(I)return end end;local H,G=pcall(require,n)
if H and G and
G.shutdown then
z(D,"(kernel handle missing -- restarting without a clean flush)")pcall(G.shutdown,E and true or false)else
y(D,"Cannot reach the power controls at all.")end end;f.reboot=function(E,D)B(D,true)end
f.cli=function(E,D)if a.isCLI then
z(D,"You are already at the command line.")else a._exitTo="cli"end end;f.shutdown=function(E,D)B(D,false)end
f.help=function(E,D)
y(D,"Command help is running in rescue mode: the full listing needs")
y(D,"memory that is not free. Names only, from the registry.")local F=k.helpList(A())
for E,G in ipairs({"core","admin",j})do local H=F[G]
if
H and#H>0 then local J={}for E,L in ipairs(H)do
J[#J+1]=(L.name:match("^%S+")or L.name)end
local I,K="",(a and a.W or 80)-2
for E,L in ipairs(J)do if#I+#L+2 >K then z(D,I)I=""end;I=
(I=="")and("  "..L)or(I.."  "..L)end;if I~=""then z(D,I)end end end;z(D,"'reboot' and 'shutdown' work from here too.")end
f.mem=function(E,D)local H,F=pcall(require,n)
if
not(H and F and F.freeMemory)then y(D,"Memory figures unavailable.")return end;local G=package.loaded[p]
local I=G and G.freeMemory()or F.freeMemory()
local J=F.totalMemory and F.totalMemory()or 0
D(string.format("Free: %dK of %dK  (rescue reading)",math.floor(I/1024),math.floor(J/1024)),(
a.T and a.T.warning)or nil)end end
local v=setmetatable({},{__index=function(z,y)local A=m[y]if not A then return nil end;u(A)local B=g[y]if B then return B end
return f[y]end,__newindex=function(A,y,z)g[y]=z end,__pairs=function()
local y={}for A,z in pairs(m)do if not y[z]then y[z]=true;u(z)end end;return
pairs(g)end})b.command=function(y)return v[y]end;return v end;function k.commandNames()local a={}for b in pairs(m)do a[#a+1]=b end;table.sort(a)
return a end;return k