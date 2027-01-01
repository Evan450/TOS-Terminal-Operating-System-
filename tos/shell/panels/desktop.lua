local A,B,E,v="desktop","logout","settings","shell.panels.home"
local C=require("shell.panels.desktiles")local u=require("shell.panels.ui")
local D=require("shell.panels.tabs")local s={buildApps=C.buildApps}
function s.resolveApp(a,b)local c=a and a[b]if not c then
return{type="none"}end;if c.kind=="tab"then return{type="tab"}end;if
c.kind==E then return{type=E}end;if c.kind==B then return{type=B}end;if c.cmd then return
{type="cmd",cmd=c.cmd,asks=c.shortcut}end;return{type="none"}end;local x=nil
local function F()if x==nil then local a,b=pcall(require,"kernel.ustr")
x=(a and b)or false end;return x or nil end;local function y(a,b)local c=F()if c and c.fit then return c.fit(a,b)end;return
tostring(a or""):sub(1,b)end
local function t(b,a,...)
local d,c=pcall(require,"kernel.i18n")if d and c and c.t then return c.t(b,a,...)end
return
select("#",...)>0 and string.format(a,...)or a end;function s.shape(a,b)local c=s.field(a,b)return
not c.list and{c.g.cols,c.g.rows}or nil end
function s.place(b,a)
local c=s.shape(b,a)local d=c and c[1]*100+c[2]or 0;if not a.base or
a.placedOn==d then return end;a.placedOn=d;a.carry=nil;local e=a.apps and
a.apps[a.sel or 1]local f,g=false,nil;if a.cfg then
f,g=pcall(require,"shell.panels.deskmodel")end
if f then
a.apps,a.hidden=g.arrange(a.cfg,a.base,c)else a.apps,a.hidden=a.base,nil;for h,i in ipairs(a.apps)do i.at=h end end;package.loaded["shell.panels.deskmodel"]=nil;a.sel=math.max(1,math.min(
a.sel or 1,#a.apps))if e then
s.select(a,e.id)end end;function s.select(a,b)
for c,d in ipairs(a.apps)do if d.id==b then a.sel=c;return true end end end
function s.refresh(a,b,c)local d;b.base,b.dropped,b.cfg,d=C.gather(a,c and
c.home)b.placedOn=nil;s.place(a,b)if d and
a._deskWhy~=d then a._deskWhy=d
a.lastOut={"Your Desktop is as shipped. "..
d..".  desktop reset starts over",(a.T or{}).warning}end end
function s.open(a,b)b=b or{}local f,c=pcall(require,v)
if f and c and c.enabled(a)then
local g=c.tab(a)
if g then
if not b.background then
for h,i in ipairs(a.tabs)do if i==g then a.activeTab=h;break end end;c.setView(a,"tiles",g)end;c.refresh(a,g)return g end end;local e=D.find(a,A)local d
if e then d=a.tabs[e]
if not b.background then a.activeTab=e end else local g=a.activeTab;d=D.create(a,A,"Desktop",{sel=1})if b.background then
a.activeTab=g end end;s.refresh(a,d)return d end;local function z(a)
for b,c in ipairs(a.tabs)do if c.type=="shell"then return b end end;return 1 end
local function G(a)return
(a.tier or 1)<2 or a.W<46 or a.H<14 end
local function H(a)local b={x=2,y=4,w=a.W-2,h=math.max(3,a.H-5-2)}local c=(
a.W>=120)and 18 or 14
local d=(a.H>=40)and 5 or 4;return u.tileGrid(b,{tileW=c,tileH=d})end
function s.field(a,b)
if b.type~=A then return require(v).field(a)end
if G(a)then return{list=true,top=4,per=math.max(1,a.H-6),cols=1}end;local c=H(a)return{g=c,per=c.perPage,cols=c.cols}end
function s.page(a,b)local c,d=a.apps or{},a.sel or 1;local g=a.carry and a.carry.to or
c[d]and c[d].at or d
local i=math.max(g,
#c>0 and c[#c].at or#c,1)
local h=math.floor((math.max(1,g)-1)/b)+1;local e,f=(h-1)*b,0;for j,k in ipairs(c)do local l=k.at or j
if l>e and l<=e+b then f=f+1 end end;return h,math.ceil(i/b),e,f end;function s.atPlace(a,b)
for c,d in ipairs(a.apps or{})do if(d.at or c)==b then return c end end end
function s.step(c,a,b,d)
local g,e=c.apps or{},c.sel or 1;local l=#g;local function h(r)return g[r].at or r end
if a==199 then return 1 elseif a==207 then return
math.max(1,l)elseif a==203 then return math.max(1,e-1)elseif a==205 then return
math.max(1,math.min(l,e+1))end;local i=(a==200 or a==201)and-1 or
(a==208 or a==209)and 1
if not i then return nil end;if not g[e]then return e end
local j=(a==201 or a==209)and d or b;local m=h(e)local p,q=math.floor((m-1)/j),m+i*j;local k,n,o;local f=e+i
while g[f]do local r=math.floor((
h(f)-1)/j)
if r~=p then if k and r~=n then break end
local K=j==b and math.abs((
h(f)-1)%b- (m-1)%b)or math.abs(
h(f)-q)if not k or K<o then k,n,o=f,r,K end end;f=f+i end
return k or a==201 and 1 or a==209 and l or e end
function s.drawHeader(a,b)local g,c,e=a.D,a.T,a.W;local h=
(a.SC and a.SC.get and a.SC.get("hostname"))or"tos"local f="--:--"
local i,d=pcall(os.date,"*t")
if i and d then f=string.format("%02d:%02d",d.hour,d.min)end
u.drawRail(g,c,2,e,{{label="⌂ ".. (a.who or"?").."@"..h},{text=f,at=
e-8}},{labelFg=c.title or c.fg})end
function s.drawOne(d,e,c,a,b,f)local h,g,l=d.D,d.T,d.W
if not e.list then return
u.drawTile(h,g,u.tileRect(e.g,c),{glyph=a.glyph,label=a.label,selected=b,dim=a.pkg,carried=f})end;local i=e.top+c-1
local j=b and(g.sel_fg or g.bg)or g.fg
local k=b and(g.sel_bg or g.highlight)or g.bg;h.fill(1,i,l,1," ",j,k)
h.set(2,i,
f and"↑↓ "or c<=9 and"["..c.."] "or"    ",b and j or(g.dim or g.fg),k)
h.set(6,i,a.glyph or"•",b and j or(g.title or g.fg),k)
h.set(8,i,y(tostring(a.label),l-9),j,k)end
function s.drawField(a,c,b)if c.carry then return
require("shell.panels.deskedit").drawField(a,c,b)end
local d=c.apps or{}
if#d==0 then
a.D.set(3,(b.top or b.g.oy)+1,y(t("desktop.none","Every tile is hidden. F3 has them, and 'desktop show all'."),
a.W-3),a.T.dim or a.T.fg,a.T.bg)end;local f,f,e=s.page(c,b.per)for g,h in ipairs(d)do local i=(h.at or g)-e
if i>=1 and
i<=b.per then s.drawOne(a,b,i,h,g==c.sel)end end end
local I={[61]="menu",[221]="menu",[64]="move",[65]="new",[66]="hide"}function s.verbFor(a)return I[a]end;s.menuOn="tiles"
function s.keyNames()
return
{{t("desk.key.tile","F3 Tile"),"menu"},{t("desk.key.move","F6 Move"),"move"},{t("desk.key.new","F7 New"),"new"},{t("desk.key.hide","F8 Hide"),"hide"}}end
local function J(b,a)local h,i,e,j=b.D,b.T,b.W,b.H;local f=a.apps or{}
local l,k=s.page(a,s.field(b,a).per)if a.carry then u.drawRail(h,i,j-1,e,{})
u.statusRow(b,{},{},require("shell.panels.deskedit").legend(b,a):sub(2))return end
local g=f[a.sel]
local d=g and
((g.label or"").." — ".. (g.hint or""))or""
if a.dropped and a.dropped>0 then d=d..
t("desktop.more","   (+%d more via the prompt)",a.dropped)end;if a.flash then d=a.flash end
local m=(d~="")and{{label=y(d,e-8)}}or{}u.drawRail(h,i,j-1,e,m)
local c={t("desk.key.open","Enter Open")}for o,n in ipairs(s.keyNames())do c[#c+1]=n[1]end;c[#c+1]=
"F9 "..t("desk.key.menus","Menus")c[#c+1]="F2 "..
t("desk.key.tabs","Tabs")
c[#c+1]="1-9 "..t("desk.key.quick","Quick")
c[#c+1]=require("shell.keys").quitHint(b.who).." Shell"
u.statusRow(b,{k>1 and l.."/"..k or#f..
(#f==1 and" tile"or" tiles")},c)end
function s.draw(a,b)local d,c,e,f=a.D,a.T,a.W,a.H;if not b.apps then s.refresh(a,b)end
s.place(a,b)d.fill(1,2,e,f-1," ",c.fg,c.bg)s.drawHeader(a,b)
s.drawField(a,b,s.field(a,b))J(a,b)end
local function w(a,c,d,b)local e=s.resolveApp(c.apps,d)
if e.type=="tab"then a.activeTab=z(a)return 3 elseif
e.type==E then local g,f=pcall(require,"shell.panels.settingsapp")if g and f then
f.open(a)else
a.lastOut={"Settings unavailable: "..tostring(f),a.T.error}end;return 3 elseif e.type==B and not
require("shell.panels.dialogs").mayLeave(a)then return 3 elseif e.type==B then
local g,f=pcall(require,"shell.panels.helpers")if g and f and f.logout then f.logout(a)else if a._sudo and a.sudoDrop then
pcall(a.sudoDrop)end
a.E.push("tos_logout",a.displayIdx)end
return 3,"exit"elseif e.type=="cmd"then local f=e.cmd;if e.asks and f:find("{",1,true)then
f=require(v).fill(a,c.apps[d].label,f)if not f then return 3 end end
a.activeTab=z(a)if b and b.exec then b.exec(f)end;return 3 end;return 0 end;s.activate=w
function s.handleKey(b,a,c,d,e)
if not a.apps or#a.apps==0 then s.refresh(b,a)end;s.place(b,a)local g=s.field(b,a)
if d==28 or c==32 then
return w(b,a,a.sel or 1,e)elseif require("shell.keys").isQuit(c,d,true,b.who)then
b.activeTab=z(b)return 3 elseif c==114 or c==82 then s.refresh(b,a)return 3 elseif c and c>=49 and c<=57 then
local j,j,i=s.page(a,g.per)local f=s.atPlace(a,i+c-48)
if f then a.sel=f;return w(b,a,f,e)end;return 0 elseif s.verbFor(d)then
return require(v).act(b,s.verbFor(d),e,a)end;local h=s.step(a,d,g.cols,g.per)
if not h or h==a.sel then return 0 end;a.sel=h;return 3 end
function s.slotAt(a,c,b)if not a.list then return u.tileHit(a.g,c,b)end
local d=b-a.top+1;return d>=1 and d<=a.per and d or nil end
function s.handleClick(a,b,c,d)local g=s.placeAt(a,b,c)if not g then return 0 end
local e=s.atPlace(b,g)if c.button==1 then if e then b.sel=e end
return require(v).act(a,e and"menu"or"empty:"..g,{exec=
d and d.exec,ev=c},b)end
if not e then return 0 end;local f,h=b.apps[e],a._tap;b.sel=e;a._tap=f.id
if h==f.id then a._noDrop=true end;if a._noDrop then a._tap=nil;return s.openTile(a,b,e,d)end;a._drag={kind="tile",id=f.id,place=
f.at or e}return 3 end
function s.placeAt(c,a,b)local d=s.field(c,a)local e=s.slotAt(d,b.x,b.y)
local g,g,f=s.page(a,d.per)return e and f+e or nil end
function s.drag(a,b,c)if not b.carry then local d=s.placeAt(a,b,c)if not d or d==a._drag.place then
return 0 end end;return
require(v).act(a,"drag",{ev=c},b)end
function s.release(b,a,c,d)
if a.carry then return require(v).act(b,"drop",{ev=c},a)end;local f=s.placeAt(b,a,c)local e=f and s.atPlace(a,f)if not e or
a.apps[e].id~=b._drag.id then return 0 end;return
s.openTile(b,a,e,d)end;function s.openTile(b,a,c,d)if a.type==A then return w(b,a,c,d)end;return
require(v).activate(b,a,c,d)end
function s.handleScroll(c,a,b)
local d=s.step(a,(
b.dir or 0)>0 and 203 or 205,1,1)if d== (a.sel or 1)then return 0 end;a.sel=d;return 3 end;return s