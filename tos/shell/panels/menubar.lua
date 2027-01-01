local I="shell.panels.draw"local L=require("shell.panels.ui")
local v=require("shell.panels.helpers")local x=require("shell.keys")local t={}
local function u(b,a,...)
local d,c=pcall(require,"kernel.i18n")if d and c and c.t then return c.t(b,a,...)end
return
select("#",...)>0 and string.format(a,...)or a end
local function w(a)local c,b=pcall(require,"kernel.ustr")return
c and b.width and b.width(a)or#a end;local function y(a,b)return a.. (" "):rep(b-w(a))end
local B={}for a in
("lua verify ps mem hw df log logout reboot shutdown help man tutorial about flash"):gmatch("%a+")do B[a]=true end;local function C(a)local b=
a.action or""return
b:match("^run:(.+)$")or B[b]and b or nil end
local function D(a)if
type(a)=="table"then
for e,d in ipairs(a)do if not
require("shell.panels.commands").needMet(d)then return D(d)end end end
local c,b=tostring(a):match("^(%a+):(.+)$")
if a=="net"then return u("off.net","there is no network here")end;if c=="module"then
return u("off.addon","the '%s' add-on is not installed",b)end;return
u("off.part","this machine has no %s",(b or tostring(a)):gsub("_"," "))end
function t.cannot(a,b)local c=require("shell.panels.commands")
local f=tostring(b):match("^%s*(%S+)")local g=c.entry(f)if not g then return nil end;local d=g.tier or 0
if
d>v.liveTier(a)then
return d>=3 and u("off.root","only root can")or d==2 and
u("off.admin","only an administrator can")or
u("off.guest","a guest cannot")end;local h=c.NEEDS[f]if not c.needMet(h)then return D(h)end end
local function E(b,a)local c=a.cmd or C(a)
if not c or t.cannot(b,c)then return nil end
if a.tile then local f=require("shell.panels.home")local d=f.deskTab(b)local e=
d and d.apps and d.apps[d.sel or 1]
if e then
local g=v.quoteWord(e.label)c=c:gsub("NAME",function()return g end,1)end elseif a.file then local e,d=v.selPath(b)if d then local f=v.quoteWord(d.name)
c=c:gsub("FILE",function()return f end,1)end end;return c end
function t.dress(a,b)local d,c=v.selPath(a)
for d,e in ipairs(b)do
for f,g in ipairs(e.items)do local h={}
for j,k in pairs(g)do h[j]=k end;local i=C(h)
h.off=h.off or i and t.cannot(a,i)or nil
if h.file and not h.off then local j=h.action
h.off=
not c and u("off.file","no file is selected")or

c.dir and(j=="viewfile"or j=="editfile")and u("off.folder","it is a folder: Enter opens it")or nil end;if not h.sep then h.typed=E(a,h)end;e.items[f]=h end end end;local J=26
local function F(a,c,d,b,e)local h,f,i=a.T,0,0;local j={}
for r,q in ipairs(b)do if not q.sep then
j[r]=
(q.off and(a.tier or 1)<2)and"("..q.label..")"or q.label
f,i=math.max(f,w(j[r])),math.max(i,w(q.key or""))end end;local g=0
local k=a.W>=80 and math.min(J,a.W-f-i-10)or 0;for r,q in ipairs(b)do local s=q.typed and w(q.typed)or 0;if s<=k then
g=math.max(g,s)end end;local l={}
for r,q in
ipairs(b)do
local s=q.typed and w(q.typed)<=k and q.typed or""
l[r]=q.sep and q or{key=q.key,disabled=q.off and true,label=y(j[r],f)..
(g>0 and"  "..y(s,g)or"")}end;a.D.dropdown(c,d,l,e)
local m,n,o,p=require("shell.panels.mouse").dropdownGeom(a,c,d,l)a._drop={of=b,x=m,y=n,w=o,h=p}
if g>0 and(a.tier or 1)>=2 then for r,q in
ipairs(b)do
if r~=e and q.typed and w(q.typed)<=k then a.D.set(m+2+f+2,n+r,q.typed,h.dim,
h.panel_bg or h.bg)end end end end
local function G(a,b)local d,c=a.T,nil
if b and b.off then c=u("menu.off","Not now: %s",b.off)else
local g=b and(b.typed or not
b.sep and E(a,b))
c=g and u("menu.type","Or type: %s",g)or
u("menu.keys","Arrows/Letter Choose · Enter Do it · %s Leave",x.quitHint(a.who))end;local e,f=pcall(require,"kernel.ustr")c=" "..c;c=
e and f.fit(c,a.W)or c:sub(1,a.W)
a.D.set(1,a.H,y(c,a.W),
d.statusbar_fg or d.bar_fg or d.fg,d.statusbar_bg or d.bar_bg or d.bg)end
function t.draw(a)
local b=require(I).menus(a)[a.menuOpen or 0]G(a,b and b.items[a.menuSel])
if b then F(a,b._x or 2,a.MENU_ROW+
1,b.items,a.menuSel)end end
function t.drawContext(a)if not a.ctxOpen then return end
G(a,a.ctxItems[a.ctxSel])F(a,a.ctxX,a.ctxY,a.ctxItems,a.ctxSel)end
local function H(a,b,c)local d=b+c;while a[d]and a[d].sep do d=d+c end;return a[d]and d or b end
local function z(a,b,c)local e=require("shell.panels.textcol")local d=e.typed(c)if not d or
d==" "then return nil end;d=e.lower(d)local f,g
for h=1,#a do
local j=(b-1+h)%#a+1;local k=a[j].label;if k and e.lower(k):sub(1,#d)==d then f,g=f or j,(
g or 0)+1 end end;return f,g==1 end
function t.open(a,b)local c=require(I).menus(a)if not c[b]then return end
a.menuFocused,a.menuOpen,a.menuIdx,a.menuSel=true,b,b,1;for e,d in ipairs(c[b].items)do
if not d.sep and not d.off then a.menuSel=e;break end end end
function t.choose(b,a,c)if not a or a.sep or a.off then return 3 end;if a.action then return 3,
require("shell.panels.menus").execute(b,a.action,c)end;b.menuOpen,b.menuFocused=
nil,false;if a.run then local d=b.tabs[b.activeTab]
local e,f=require("shell.panels.apps").kept(a.run)(b,d,c)return e or 3,f end;b._press=
a.press or a.key;return 3 end;local K={logout=true,reboot=true,shutdown=true,["run:cli"]=true}
function t.key(a,c,b,d)
local e=require(I).menus(a)
if x.isQuit(c,b,true,a.who,a.mods)or b==a.KEYS.menu then a.menuOpen,a.menuFocused=
nil,false elseif b==203 or b==205 then
a.menuIdx=
(
(a.menuOpen or a.menuIdx)+ (b==203 and-2 or 0))%#e+1;if a.menuOpen then t.open(a,a.menuIdx)end elseif not a.menuOpen then if b==28 or
b==208 then t.open(a,a.menuIdx)else local f=z(e,a.menuIdx-1,c)if f then
t.open(a,f)end end else
local f=e[a.menuOpen].items
if b==200 or b==208 then
a.menuSel=H(f,a.menuSel,b==200 and-1 or 1)elseif b==28 then return t.choose(a,f[a.menuSel],d)else
local g,h=z(f,a.menuSel,c)
if g then a.menuSel=g;if h and not K[f[g].action or""]then return
t.choose(a,f[g],d)end end end end;return 3 end
function t.contextKey(a,c,b,d)local e,f=a.ctxItems,nil
if x.isQuit(c,b,true,a.who,a.mods)then a.ctxOpen=false elseif b==200 or
b==208 then
a.ctxSel=H(e,a.ctxSel,b==200 and-1 or 1)elseif b==28 then local g=e[a.ctxSel]if g and not g.sep then f=d(g)end else
local g,h=z(e,a.ctxSel,c)if g then a.ctxSel=g;if h then f=d(e[g])end end end;return 3,f end
local function A(a,b)local c
for d in
(x.label(b,a.who).." / "):gmatch("(.-) / ")do if d~=""and(not c or#d<#c)then c=d end end;return c or"?"end
function t.text(b,a)
local f={label="Close",key=x.quitHint(b.who),press="quit"}
local g={label="Next Match",key="F3",off=
not a.searchTerm and u("off.term","nothing was searched for yet")or nil}local h=a.selAnchor and""or" Line"
local i={label="Copy"..h,key=A(b,"copy"),press="copy"}
if a.type~="edit"then local o={label="File",items={f}}if a.live then
table.insert(o.items,1,{label="Refresh",key="R"})end
return
{o,{label="Edit",items={i,{label="Select Down",key="Shift+Down"},{label="Select Up",key="Shift+Up"}}},{label="Search",items={{label="Find",key="^F"},g,{sep=true},{label="Top",key="Home"},{label="Bottom",key="End"}}}}end;local c=a.path or""
local m=b.F and b.F.exists and b.F.exists(c)
local j=a.modified and u("off.save","save it first")or nil
local e={label="File",items={{label="Save",key="^S",off=
m and not a.modified and u("off.same","nothing has changed")or nil}}}local function d(o)e.items[#e.items+1]=o end;if a.suggest then
d({label="Open in "..
a.suggest.cmd,key="^O",off=j,cmd=a.suggest.cmd.." "..v.quoteWord(c)})end;if c:match("%.lua$")then local o=
"run "..v.quoteWord(c)
d({label="Run",action="run:"..o,off=j or t.cannot(b,o)})end
d({sep=true})d(f)local n,k=pcall(require,"kernel.clipboard")local l=n and k.get and
k.get(b.displayIdx)
return
{e,{label="Edit",items={{label="Undo",key="^Z",off=

# (a.undoStack or{})==0 and u("off.undo","there is nothing to undo")or nil},{sep=true},{label=
"Cut"..h,key=A(b,"cut"),press="cut"},i,{label="Paste",key=A(b,"paste"),press="paste",off=
not(l and l[1])and u("off.clip","nothing was copied yet")or nil}}},{label="Search",items={{label="Find",key="^F"},g,{label="Replace All",key="^H"},{label="Go to Line",key="^G"}}}}end;return t