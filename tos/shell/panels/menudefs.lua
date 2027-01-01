local j={}
local function m()
return
{{label="Desktop",on="tiles",items={{label="Open",action="desk:open",key="Enter",cmd="desktop open NAME",tile=true},{label="Move",action="desk:move",key="F6",cmd="desktop move NAME PLACE",tile=true},{label="Name and Sign",action="desk:edit",cmd="desktop rename NAME NEW",tile=true},{label="Hide",action="desk:hide",key="F8",cmd="desktop hide NAME",tile=true},{sep=true},{label="New Shortcut",action="desk:new",key="F7",cmd="desktop add NAME COMMAND"},{label="From Last Command",action="desk:last",cmd="desktop last"},{label="Hidden Tiles",action="desk:hidden",cmd="desktop show NAME"},{sep=true},{label="Reset Desktop",action="desk:reset",cmd="desktop reset"},{label="File List",action="desk:files",key="F2"}}},{label="File",on="files",items={{label="New File",action="newfile",cmd="touch NAME"},{label="New Directory",action="mkdir",key="F7",cmd="mkdir NAME"},{label="Rename",action="rename",cmd="mv FILE NEW",file=true},{label="Delete",action="delete",key="F8",cmd="rm FILE",file=true},{sep=true},{label="Make Shortcut",action="desk:file",cmd="desktop add NAME open FILE",file=true},{label="Refresh",action="refresh"}}},{label="View",on="files",items={{label="View File",action="viewfile",key="F3",cmd="cat FILE",file=true},{label="Edit File",action="editfile",cmd="edit FILE",file=true}}},{label="Tools",yields=1,items={{label="Lua REPL",action="lua"},{label="Verify System",action="verify"},{label="Flash EEPROM",action="flash",cmd="flash FILE"},{sep=true},{label="Packages",action="run:pkg"},{label="Repair (SRM)",action="run:srm"},{label="Diagnostics",action="run:doctor"}}},{label="System",yields=3,items={{label="Desktop",action="run:desktop",on="files"},{label="Processes",action="ps"},{label="Memory",action="mem"},{label="Hardware",action="hw"},{label="Disk Usage",action="df"},{label="System Log",action="log"},{sep=true},{label="CLI Mode",action="run:cli"},{sep=true},{label="Log Out",action="logout"},{label="Reboot",action="reboot"},{label="Shut Down",action="shutdown"}}},{label="Settings",yields=2,items={{label="Settings App",action="run:settings"},{label="Theme",action="run:theme list"},{label="Status Bar",action="statusbar_cfg",cmd="settings"},{label="Menu Bar",action="run:menu"},{label="Boot Settings",action="run:bootsettings"}}},{label="Help",yields=0,items={{label="Find an Action",action="run:actions"},{label="Quick Help",action="help",key="F1"},{label="Keyboard Shortcuts",action="keyhelp",cmd="keys"},{label="Manual Pages",action="man"},{sep=true},{label="Tutorial",action="tutorial"},{label="About TOS",action="about"}}}}end
local function k()local a=m()for c,b in ipairs(a)do
for c,d in ipairs(b.items)do d.on=d.on or b.on end end;return a end
local function h(a,b)for d,c in ipairs(a)do if c.label==b then return c,d end end end
local function i(a,b)for d,c in ipairs(a)do
for f,e in ipairs(c.items)do if e.label==b then return e,f,c end end end end
local function n(b,a)if type(a)~="table"then return end
local function c(r,s)return(type(r)=="string"and#r>0 and#r<=
(s or 24))and r or
nil end
if a.remove~=nil then local r=c(a.remove,32)if not r then return end
if a.menu==true then
local t,s=h(b,r)if s then table.remove(b,s)end else local u,t,s=i(b,r)if s then
table.remove(s.items,t)end end;return end
if a.rename~=nil then local r,s=c(a.rename,32),c(a.to,24)
if not(r and s)then return end;local t=h(b,r)if t then t.label=s;return end;local u=i(b,r)if u then u.label=s end;return end
if a.move~=nil then local s,t=c(a.move,32),c(a.menu,24)
if not(s and t)then return end;local u,w,v=i(b,s)local r=h(b,t)if u and v and r then table.remove(v.items,w)r.items[
#r.items+1]=u end;return end
if a.menu~=nil and a.cmd==nil and a.label==nil and
a.add==nil then local r=c(a.menu,24)
if not r or h(b,r)then return end;local s={label=r,items={}}local u,t=h(b,c(a.after,24)or"")if t then table.insert(b,
t+1,s)else
table.insert(b,math.max(1,#b),s)end;return end;local e=c(a.add,24)or c(a.label,24)
local f=
(
type(a.cmd)=="string"and#a.cmd>0 and#a.cmd<=200)and a.cmd or nil;if not(e and f)then return end;local d=h(b,a.menu or"")
if not d then
d=h(b,"Custom")if not d then d={label="Custom",items={}}
table.insert(b,math.max(1,#b),d)end end;local g={label=e,action="run:"..f}
local q,o,p=i(b,c(a.after,32)or"")if o and p==d then table.insert(d.items,o+1,g)else
d.items[#d.items+1]=g end end
local function l(c,a,b)if not
(a and a.F and a.F.exists and a.F.exists(b))then return end
local e=a.F.readFile(b)local g,d=pcall(require,"kernel.serialize")if not
(e and g and d and d.decode)then return end
local o,f=pcall(d.decode,e,{maxBytes=8192})if not o or type(f)~="table"then return end
for q,p in ipairs(f)do n(c,p)end end
function j.build(a,b)local c=k()l(c,a,"/etc/menu.cfg")
if a and a.who and not b then
local d=
(a.who=="root")and"/root"or("/home/"..a.who)l(c,a,d.."/.menu.cfg")end;for e,d in ipairs(c)do if d.on~="tiles"then return c end end
return k()end;return j