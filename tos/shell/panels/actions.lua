local w=require("shell.panels.helpers")local u={}
local D=[[
#accounts|Accounts
passwd|1|Change my password|passwd|It asks for the old one first.
password|2|Change somebody's password|passwd {Account@users}|For somebody who has forgotten it.
adduser|a|Add an account|useradd {Name}|It asks for a password, twice.
lock|a|Lock an account|usermod {Account@users} lock|Nobody can log in with it until it is unlocked.
unlock|a|Unlock an account|usermod {Account@locked} unlock|
rank|a|Change what an account may do|usermod {Account@users} {Becomes=user,admin,root}|An admin looks after the machine. Root may do everything.
deluser|a|Delete an account|userdel {Account@users}|Its folder stays.
users|2|See the accounts|users|
manage|3|Say who manages accounts|users manage {Who=root,admins}|Admins then manage ordinary accounts, and no others.
#files|Files
find|0|Find a file|find -name {Name} {In folder:%here}|* stands for anything, as in *.txt
grep|0|Find a word in a file|grep -i {Word} {File:%file}|
size|0|See how big a folder is|du {Folder:%here}|
trash|1|See what is in the trash|trash|
restore|1|Get a file back from the trash|trash restore {File@trash} {To folder*}|It goes back where it was, or to the folder you name.
empty|1!|Empty the trash|trash empty|What is in it cannot be brought back.
encrypt|1|Encrypt a file|vault encrypt-in-place {File:%file}|Forget the passphrase, lose the file. Weak without a Tier 2 data card.
decrypt|1|Decrypt a file|vault decrypt-in-place {File:%file}|
compress|1|Make a file smaller|compress {File:%file}|
decompress|1|Unpack a .tcz file|decompress {File:%file}|
#disks|Disks
space|0|See how full the disks are|df|
disks|2|See the disks that are in|disk|
eject|2|Take a disk out|disk eject {Disk@mounts}|Do this before it leaves the drive.
mount|2|Put a disk into the file system|mount {Disk@disks} {At folder:/mnt/disk}|For one that was taken out and is still in the drive.
format|2@module:blockfs|Format a raw drive|drive format {Drive@drives} {Name*}|Everything on it is destroyed. It asks once more.
attach|2@module:blockfs|Use a raw drive|drive mount {Drive@drives}|It has to be formatted.
pool|2|Make one folder of several disks|jbod create {At folder:/mnt/pool} {First disk@pool} {Second disk@pool}|TOS leaves its own disk out. What is on them stays, and shows in both places.
apart|2|Take such a folder apart|jbod destroy {Folder@pools}|What is on the disks stays on them.
#backup|Backups
backup|2|Back up a folder|backup snapshot {Folder:/home} {Into file}|Best on another disk, as /mnt/disk/home.bak. It replaces an older one.
inspect|2|Look into a backup|backup inspect {Backup file:%file}|
unbackup|2|Bring files back from a backup|backup restore {Backup file:%file} {To folder*} {Replace what is there+--force}|They go back where they were, or to the folder you name.
#net|Network
scan|1|Look for machines|net scan|
peers|1|See the machines that were found|net peers|With what each may do here.
trust|2|Trust a machine|net trust {Machine@strangers} full|It can chat and mail with you, and use what this machine shares.
untrust|2|Stop trusting a machine|net revoke {Machine@trusted}|
asktrust|1|Ask a machine to trust this one|net request {Machine@peers}|Its admin finds that under "See who asks to be trusted".
askers|1|See who asks to be trusted|net requests|
block|2|Block a machine|net block {Machine@peers}|Nothing it sends is listened to.
netname|2|Give a machine a name|net alias add {Name} {Machine@peers}|
code|2|Pair two machines: get a code|net pair start {Machine@trusted}|For two that trust each other and still have no shared secret.
pair|2|Pair two machines: type the code|net pair {Machine@trusted} {Code}|The code is on the other machine.
ping|1|See whether a machine answers|ping {Machine@peers}|
chat|1|Chat|chat|
mail|1|Read and write mail|mail|
notify|1|Tell everybody at this machine|notify {Message}|A box on each of its screens.
hostname|2|Name this machine|hostname {Name}|Other machines see it.
#share|Sharing
shares|2|See what is shared|netfs|
use|2|Use a folder of another machine|netfs mount {Machine@trusted} {Share} {At folder:/mnt/share}|The share has the name its admin gave it.
unuse|2|Stop using a shared folder|netfs umount {Folder@shares}|
exports|3|Change what this machine shares|edit /etc/netfs-exports.cfg|Type "protect off" first, or it will not save. "man netfs" says how.
fetch|2|Copy a file from another machine|scp {Machine@trusted}:{Its file:/public/} {Save as}|Only what is in its /public can be had.
#services|Services and timed jobs
services|1|See the services|service|
start|2|Start a service|service start {Service@stopped}|
stop|2|Stop a service|service stop {Service@running}|It starts again at the next boot.
restart|2|Restart a service|service restart {Service@running}|
enable|2|Let a service start at boot|service enable {Service@services}|
disable|2|Keep a service from starting at boot|service disable {Service@services}|It is stopped now too.
jobs|2|See the timed jobs|cron|
addjob|2|Run a script again and again|cron add {Name} {Seconds between:300} {Script}|A .lua file with its whole path, as /home/bob/tidy.lua.
deljob|2|Stop a timed job|cron rm {Job@jobs}|
monitor|0|See the running programs, or end one|monitor|
#addons|Add-ons
addons|1|See what is installed|pkg list|
search|1|Look for an add-on|pkg search {Word}|
install|2|Install from a disk|pkg install|It looks at every disk that is in, and asks.
download|2@component:internet|Install from the internet|pkg fetch {Name}|
upgrade|2|Bring the add-ons up to date|pkg upgrade --all|From the disks that are in, and over an internet card.
switchon|2|Switch an add-on on|pkg enable {Add-on@packages}|
switchoff|2|Switch an add-on off|pkg disable {Add-on@packages}|
remove|2|Remove an add-on|pkg uninstall {Add-on@packages}|
#mine|For me
settings|0|Set up colours, status bar, Desktop|settings|
theme|1|Change the colours|theme set {Colours@themes}|
lang|0|Change the language|lang {Language@langs}|
shortcut|1|Put a command on the Desktop|desktop add {Name} {Command}|
alias|1|Make a short name for a command|alias {Short name} {Command}|
unalias|1|Forget a short name|unalias {Short name@aliases}|
atlogin|1|Run a command at every login|profile startup add {Command}|
keys|0|See the keys|keys|
tutorial|0|Take the tour|tutorial|
#machine|This machine
about|0|See what this machine is|about|
doctor|1|See whether everything is well|doctor|
log|2|Read what happened|log|
verify|2|Check the files of TOS|verify|
baseline|2|Remember the system as it is now|srm baseline {Keep copies+--full}|The files TOS starts with. "srm scan" shows what changed, copies repair it.
repair|2|Repair the files of TOS|srm repair {Put back what changed+--restore}|What changed comes from the copies that "Remember the system" can keep.
res|2|Change the size of the screen|screen res {Size=auto,max,160x50,80x25,50x16}|
clock|2|Set the clock|date tz {Hours to add:0}|The clock of the world cannot be set, only what is added to it.
power|2|Save power|optimize power {How=balanced,save,off}|
boot|2|Change how it starts|bootsettings|
logout|0|Log out|logout|
reboot|0!|Restart the machine|reboot|It stops for everybody who uses it.
shutdown|0!|Turn the machine off|shutdown|It stops for everybody who uses it.
]]
local function A(b,a,...)local d,c=pcall(require,"kernel.i18n")if d and c and c.t then
return c.t(b,a,...)end;return
select("#",...)>0 and string.format(a,...)or a end;local x,E={},"en"local function s(a,b)return x[a]or b end
local y=require("shell.panels.textcol").lower
function u.read(a)if a:byte()==35 then local g,h=a:match("^#(%w+)|(.*)$")
return nil,nil,s("g."..g,h)end
local b,d,e,f,c=a:match("^(.-)|(.-)|(.-)|(.-)|(.*)$")return b,d,s(b,e),f,c~=""and s("n."..b,c)or""end
local function I(a,b)local j,k=b:match("^.-|(.-)|.-|(.-)|")
local d,l,f=j:match("^(%w)(!?)@?(.*)$")local g=w.liveTier(a)
if d=="a"then
local e=a.SC or(_G._TOS and _G._TOS.config)d=
e and e.get and e.get("accountAdmins")==true and 2 or 3 end;if g<tonumber(d)then return false end
local c=require("shell.panels.commands")local h=k:match("^%S+")local i=c.entry(h)if
i and(i.tier or 0)>g then return false end;return c.needMet(c.NEEDS[h])and
c.needMet(f~=""and f or nil)end
function u.all(a)local f,c=pcall(require,"kernel.i18n")
if f and c.part and
c.language()~=E then E,x=c.language(),c.part("actions")end;local b,d,e={},nil,1
while true do local h=D:find("\n",e,true)if not h then return b end
local g=D:sub(e,h-1)e=h+1
if g:byte()==35 then d=g elseif I(a,g)then if d then b[#b+1]=d;d=nil end;b[#b+1]=g end end end
function u.filter(a,x)local c={}for f in y(x):gmatch("%S+")do c[#c+1]=f end
if#c==0 then return a end;local b,d,e={},nil,""
for g,f in ipairs(a)do local i,g,h,j,k=u.read(f)
if not i then d,e=f,y(h)else
local m=y(table.concat({h,j,k,e}," "))local l=true
for g,n in ipairs(c)do l=l and m:find(n,1,true)~=nil end;if l then if d then b[#b+1]=d;d=nil end;b[#b+1]=f end end end;return b end
function u.named(a,x)x=y(x)for b,c in ipairs(a)do local d,f,e=u.read(c)
if d and y(e):find(x,1,true)then return b end end end;function u.find(a,b)
for d,c in ipairs(u.all(a))do if u.read(c)==b:lower()then return c end end end
function u.shape(a)
return
(a:gsub("{(.-)}",function(b)
local c,d,e=b:match("^([^@=+*:]+)([@=+*:]?)(.*)$")if d=="+"then return"["..e.."]"end;if d=="="and#e<=20 then return
(e:gsub(",","|"))end
c=y(c):upper():gsub(" ","-")return d=="*"and"["..c.."]"or c end))end;local t={}
local function z(a,b)return w.requireRoomy(a,"kernel."..b)end
local function v(a,b)local c,d={},{}for f,e in ipairs(a)do
c[f],d[f]=tostring(e[1]),tostring(e[2]or e[1])end;return c,d,b end
local function F(a,b,c)local d,g={},{[0]="guest","user","admin","root"}local e=a.U;local f=e and e.list and
e.list()or{}
table.sort(f,function(h,i)if h.tier~=i.tier then return h.tier<
i.tier end
return h.username<i.username end)
for i,h in ipairs(f)do
if b(h)and h.tier<=w.liveTier(a)then local j=g[h.tier]
d[#d+1]={h.username,
h.username.. (j~=h.username and" · "..j or"").. (h.locked and
", locked"or"")}end end;return v(d,c)end
function t.users(a)return
F(a,function(b)return b.tier>0 end,s("none.users","there is no account"))end
function t.locked(a)return
F(a,function(b)return b.locked end,s("none.locked","no account is locked"))end
function t.trash(a)local d,b=z(a,"trash")local c={}for f,e in ipairs(
d and b.list and b.list(w.sessionOf(a))or{})do if f>64 then break end
c[f]={e.name,
e.name.." · "..tostring(e.origin)}end;return
v(c,s("none.trash","the trash is empty"))end
local function B(a,b,c)local d,f={},{}local g,e=z(a,"rc")
for i,h in ipairs(g and
{e.list(),e.saved and e.saved()or{}}or{})do
for i,j in
ipairs(h)do
if not f[j.name]then f[j.name]=true;if b(j)then
d[#d+1]={j.name,j.name.." · "..
(j.running and"running"or
"stopped").. (
j.enabled==false and", off at boot"or"")}end end end end;return v(d,c)end
function t.services(a)return
B(a,function()return true end,s("none.services","there is no service"))end
function t.running(a)return
B(a,function(b)return b.running end,s("none.running","no service is running"))end
function t.stopped(a)return
B(a,function(b)return not b.running end,s("none.stopped","no service is stopped"))end
function t.jobs(a)local c,d=z(a,"cron")local b={}for f,e in ipairs(c and d.list()or{})do
b[f]={e.id,
e.name.." · every "..tostring(e.interval).." s"}end;return
v(b,s("none.jobs","there is no timed job"))end
local function G(a,b,c)local d={}
for f,e in
ipairs(a.F.mounts and a.F.mounts()or{})do
local g=tostring(e.address):sub(1,6)=="netfs:"if e.mountPoint~="/"and g==b then
d[#d+1]={e.mountPoint,e.mountPoint.." · "..
tostring(e.label or"")}end end;return v(d,c)end
function t.mounts(a)return
G(a,false,s("none.mounts","no other disk is in the file system"))end;function t.shares(a)return
G(a,true,s("none.shares","no shared folder is in use"))end
local function H(a,b,c)
local f,d,e=require("component"),{},{}for i,h in ipairs(a.F.mounts and a.F.mounts()or{})do e[
h.address or""]=true end
local g=require("computer").tmpAddress;if g then e[g()or""]=true end
for h in f.list(b,true)do
if not e[h]then
local j,i=pcall(f.proxy,h)
local k=j and i and i.getLabel and i.getLabel()
d[#d+1]={h:sub(1,8),h:sub(1,8).." · "..
(k or s("nolabel","no label"))}end end
table.sort(d,function(h,i)return h[1]<i[1]end)return v(d,c)end
function t.disks(a)return
H(a,"filesystem",s("none.disks","every disk that is in is in use already"))end
function t.drives(a)return
H(a,"drive",s("none.drives","there is no raw drive that is not in use"))end
function t.pool(a)local f,b,c=require("component"),{},{}
local d,e=_G._TOS or{},require("computer").tmpAddress
local g={[d.bootAddr or""]=true,[d.overlay and d.overlay.disk or""]=true,[e and e()or""]=true}for i,h in ipairs(a.F.mounts and a.F.mounts()or{})do
if not c[
h.address or""]then c[h.address or""]=h.mountPoint end end
for h in
f.list("filesystem",true)do if not g[h]then
b[#b+1]={h:sub(1,8),h:sub(1,8).." · "..
(c[h]or s("nolabel","no label"))}end end
table.sort(b,function(h,i)return h[1]<i[1]end)return
v(#b>1 and b or{},s("none.pool","it takes two disks besides the one TOS starts from"))end
function t.pools(a)local b,c=a.K.getJBOD and a.K.getJBOD(),{}for e,d in
ipairs(b and(
b.loadConfig(a.F)or{}).pools or{})do
c[e]={d.mount,d.mount.." · "..# (d.members or{})}end;return
v(c,s("none.pools","no folder of several disks was made"))end
local function C(a,b,c,d)local g,i={},{}local f=a.NM
local e=f and f.getTrust and f.getTrust()local h=f and f.aliases
local function j(k,l)
if type(k)~="string"or i[k]then return end;i[k]=true
local m=e and e.getLevel and e.getLevel(k)or 0;if m<b or m>c then return end
local n=h and h.aliasOf and h.aliasOf(k)
g[#g+1]={n or
e and e.getPeer and e.getPeer(k)and k:sub(1,8)or k,(n or l or"?").." · "..
k:sub(1,8)..
(m>=2 and" · trusted"or m<0 and" · blocked"or"")}end;for l,k in ipairs(f and f.peers and f.peers()or{})do
j(k.addr,k.hostname)end;for l,k in ipairs(
e and e.listPeers and e.listPeers()or{})do
j(k.address,k.hostname)end;return v(g,d)end;local J="no machine was heard yet: look for machines first"function t.peers(a)return
C(a,-1,9,s("none.peers",J))end
function t.strangers(a)return
C(a,-1,1,s("none.strangers","every machine that was heard is trusted: look for machines first"))end;function t.trusted(a)return
C(a,2,9,s("none.trusted","no machine is trusted yet"))end
function t.packages(a)
local c={}local b=w.mayHavePackages()and _G._TOS.pkg;for e,d in ipairs(
b and b.list and b.list()or{})do
c[e]={d.name,d.name.." · "..tostring(
d.version or"?")..
(d.enabled==false and" · off"or"")}end;return
v(c,s("none.packages","no add-on is installed"))end
function t.themes(a)local b,c=z(a,"theme")return b and c.list()or{},nil,""end
function t.langs(a)local c,d=z(a,"i18n")local b={}for f,e in
ipairs(c and d.available()or{})do b[f]={e.code,e.name}end;return v(b,"")end
function t.aliases(a)local b={}local c=_G._TOS and _G._TOS.profile;local d=c and
c.load(w.sessionOf(a))for e,f in pairs(d and d.aliases or{})do b[#b+1]={e,
e.." · "..f}end
table.sort(b,function(e,f)return
e[1]<f[1]end)
return v(b,s("none.aliases","there is no short name"))end
function u.fields(a,b)local c,d={},{}
for e in b:gmatch("{(.-)}")do
local j,i,h=e:match("^([^@=+*:]+)([@=+*:]?)(.*)$")local g={label=s("f."..j,j),max=200}
if i=="@"then local f,k,l=t[h](a)if#f==0 then
return nil,l end;d[h]=(d[h]or 0)+1
g.choices,g.says,g.value=f,k,f[d[h]]elseif i=="="then g.choices={}for f in h:gmatch("[^,]+")do
g.choices[#g.choices+1]=f end elseif i=="+"then
g.choices,g.says={"",h},{s("no","no"),s("yes","yes")}elseif i==":"then g.value=h
if h=="%here"then g.value=a.cwd elseif h=="%file"then local k,f=w.selPath(a)g.value=f and not
f.dir and k or""end end;g.free=i=="*"or i=="+"c[#c+1]=g end;return c end
function u.line(a,b,c)local d=0
return
(a:gsub("( ?){(.-)}",function(e,f)d=d+1;local g=b[d]or""
if g==""then if not c or f:find("[*+]")then
return""end;return e..u.shape("{"..f.."}")end;return e..w.quoteWord(g)end))end
function u.ask(a,b)local n,j,f,d,c=u.read(b)local e,k=u.fields(a,d)if not e then return nil,k end
local g,h=A("act.do","Do It"),A("desk.key.cancel","Cancel")
if#e==0 then
if j:find("!",1,true)and
not require("shell.panels.dialogs").confirm(a,c~=""and
c or f,{title=f,yes=g,no=h})then return nil end;return d end;local l=require("shell.panels.form")package.loaded["shell.panels.form"]=
nil
local m=2+
(c~=""and
#require("shell.panels.dialogs").wrapText(c,math.min(60,
a.W-4))or 0)
local i=l.ask(a,{title=f,fields=e,buttons={g,h},noteH=m,note=function(o)return(c~=""and c.."\n"or"")..
A("menu.type","Or type: %s",u.line(d,o,true))end,check=function(o)for p,q in
ipairs(e)do
if not q.free and not o[p]:find("%S")then return nil,
A("desk.needs","%s is needed",q.label),p end end;return true end})return i and u.line(d,i)or nil end;return u