local g={}local i=24
local j={{id="files",label="Files",glyph="≡",kind="tab",hint="File browser and command prompt"},{id="monitor",label="Monitor",glyph="▒",cmd="monitor",hint="Live processes, services, memory"},{id="chat",label="Chat",glyph="»",cmd="chat",hint="Network chat"},{id="mail",label="Mail",glyph="@",cmd="mail",hint="Mesh email inbox"},{id="helper",label="Helper",glyph="*",cmd="helper",hint="What you usually do now"},{id="settings",label="Settings",glyph="§",kind="settings",hint="Theme, status bar, desktop, system"},{id="tapemenu",label="Tape Menu",glyph="▓",cmd="tape-menu",hint="Personal command menu from your identity tape"},{id="help",label="Help",glyph="?",cmd="help",hint="Command reference"},{id="tutorial",label="Tutorial",glyph="¶",cmd="tutorial",hint="Replay the welcome walkthrough"},{id="logout",label="Log Out",glyph="«",kind="logout",hint="End this session"},{id="actions",label="Actions",glyph="►",cmd="actions",hint="What can be done, without knowing the command"}}
function g.buildApps(a)a=a or{}
local p=a.entry or function()return nil end;local q=a.needMet or function()return true end
local r=a.needs or{}local s=a.userTier or 0
local e=a.translate or function(v,u)return u end;local b={}local n={}
for v,u in ipairs(j)do local w=true
if a.home and u.kind=="tab"then w=false end;if w and u.cmd then n[u.cmd]=true;local x=p(u.cmd)if x and(x.tier or 0)>s then
w=false end
if w and not q(r[u.cmd])then w=false end end;if w then
b[#b+1]={id=u.id,kind=u.kind,cmd=u.cmd,glyph=u.glyph,label=e(
"desktop."..u.id,u.label),hint=e("desktop."..u.id..".hint",u.hint)}end end;local o={}
for v,u in ipairs(a.personal or{})do if v>12 then break end
local w="my:"..u.label;while o[w]do w=w.."'"end;o[w]=true
b[#b+1]={id=w,label=tostring(u.label),glyph="◆",cmd=u.run,personal=true,hint=e("desktop.my.hint","From your ~/.launcher.cfg menu")}end;local c={}
for u in pairs(a.pkgCommands or{})do if
type(u)=="string"and not n[u]then c[#c+1]=u end end;table.sort(c)local t,f,d=a.known or{},{},0
for v,u in ipairs(c)do
local w=t["pkg:"..u]if w and(w.hidden or w.at)then f[u]=true
if not w.hidden then d=d+1 end end end;local m=0
for v,u in ipairs(c)do
if not f[u]then if d<i then f[u]=true;d=d+1 else m=m+1 end end;if f[u]then
b[#b+1]={id="pkg:"..u,label=u:sub(1,24),glyph="•",cmd=u,pkg=true,hint=e("desktop.pkg.hint","Installed package command")}end end;return b,m end;local function h()local a,b=pcall(require,"shell.panels.helpers")
return a and b or nil end
local function k(a)
local b={userTier=a.userTier or 0}local n,c=pcall(require,"shell.panels.commands")if n and c then
b.entry=c.entry;b.needMet=c.needMet;b.needs=c.NEEDS end
local o,e=pcall(require,"kernel.i18n")if o and e and e.t then b.translate=e.t end;b.personal={}
pcall(function()local s=
h().homeOf(a).."/.launcher.cfg"
if not(a.F and a.F.exists and
a.F.exists(s))then return end;local p=a.F.readFile and a.F.readFile(s)if not p or#p==0 or
#p>8192 then return end
local t,q=pcall(require,"kernel.serialize")local u,r=pcall(require,"shell.launcher")if not
(
t and q and q.decode and u and r and r.normalizeMenu)then return end
local v,w=pcall(q.decode,p,{maxBytes=8192})if not v then return end;local x=r.normalizeMenu(w)
for z,y in ipairs(x.items or{})do if
y.run then
b.personal[#b.personal+1]={label=y.label,run=y.run}end end end)b.pkgCommands={}local f=h()local m,d=false,nil;if
not(f and f.mayHavePackages)or f.mayHavePackages()then
m,d=pcall(require,"kernel.pkg")end
if m and d and d.commands then
local q,p=pcall(d.commands)if q and type(p)=="table"then b.pkgCommands=p end end;return b end
local function l(a)
local b,c=pcall(function()
return a.F.exists(h().homeOf(a).."/.desktop.cfg")or
a.F.exists("/etc/desktop.cfg")end)if not(b and c)then return nil end
local d,e=pcall(require,"shell.panels.deskmodel")
if not d then return nil,"there is no memory left to read it"end;return e.read(a)end
function g.gather(a,b)local c=k(a)c.home=b or false;local d,e=l(a)if d then c.known={}for o,n in ipairs(d.tiles)do
c.known[n.id]=n end end
local f,m=g.buildApps(c)return f,m,d,e end
function g.shape(a,b)local c=a.TILE_H or a.H-7
if
(a.tier or 1)<2 or a.W<46 or c< (b and 7 or 4)then return nil end
local d,e=a.W>=120 and 18 or 14,a.H>=40 and 5 or 4
return{math.max(1,math.floor(a.W/ (d+2))),math.max(1,math.floor((c+1)/
(e+1)))}end;return g