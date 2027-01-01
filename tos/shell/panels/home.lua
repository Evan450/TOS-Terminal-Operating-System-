local B=" \194\183 "local v=require("shell.panels.ui")local p={}local u=nil
local function q()if
u==nil then local a,b=pcall(require,"shell.panels.desktop")
u=(a and b)or false end;return u or nil end;function p._forgetDesktop()u=nil end;local w=nil;local function x()if w==nil then
local a,b=pcall(require,"kernel.ustr")w=(a and b)or false end
return w or nil end;local function C(a,b)local c=x()if c and c.fit then return
c.fit(a,b)end
return tostring(a or""):sub(1,b)end
local function t(a)local b=x()if b and b.width then return
b.width(a)end;return#tostring(a or"")end
function p.markToggle(a,d,b,c)a._viewToggleSpans=a._viewToggleSpans or{}a._viewToggleSpans[d]=(
b and c)and{s=b,e=c}or nil end
function p.hitToggle(a,b,c)
local d=a._viewToggleSpans and a._viewToggleSpans[c]return d~=nil and b>=d.s and b<=d.e end
local function r(b,a,...)local d,c=pcall(require,"kernel.i18n")if d and c and c.t then
return c.t(b,a,...)end;if select("#",...)>0 then
return string.format(a,...)end;return a end;function p.enabled(a)return a and not a.uiSplit end
local function s(a)local b=a.tabs and
a.tabs[a.activeTab]if b and
(b.type==nil or b.type=="shell")then return b end;for d,c in ipairs(a.tabs or{})do if
c.type=="shell"then return c end end
return nil end;p.tab=s
function p.view(b,a)if not p.enabled(b)then return"files"end;a=a or s(b)return
(a and
a.view=="tiles")and"tiles"or"files"end;function p.isTiles(a,b)return p.view(a,b)=="tiles"end
function p.setView(b,c,a)if not
p.enabled(b)then return false end;a=a or s(b)
if not a then return false end;local d=(c=="tiles")and"tiles"or"files"if
a.view==d then return false end
if d=="tiles"and not q()then
b.lastOut={"Tiles unavailable: not enough memory to load the app list",(
b.T or{}).error}return false end;a.view=d;if d=="tiles"then p.refresh(b,a)end;return true end;function p.toggle(b,a)a=a or s(b)return
p.setView(b,p.isTiles(b,a)and"files"or"tiles",a)end
function p.viewKeyLabel(a)
local c,b=pcall(require,"shell.keys")
if c and b and b.label then
local d=b.label("view",a and a.who or nil)if d and d~=""then return
(d:match("^[^/]+")or d):gsub("%s+$","")end end;return"F2"end
function p.cycleKeyLabel(a)return p.enabled(a)and"Tab"or"F2"end
function p.isViewKey(a,c,b)local e,d=pcall(require,"shell.keys")
if e and d and d.is then return d.is("view",c,b,
a and a.who or nil)end;return b==
(a and a.KEYS and a.KEYS.homeView or 60)end
function p.refresh(b,a)a=a or s(b)if not a then return end;local c=q()
if not c then a.apps=a.apps or{}return end;c.refresh(b,a,{home=p.enabled(b)})end
function p.apps(b,a)a=a or s(b)if not a then return{}end
if not a.apps then p.refresh(b,a)end;if a.base then q().place(b,a)end;return a.apps or{}end;function p.listMode(a)return
(a.tier or 1)<2 or a.W<46 or a.TILE_H<4 end
function p.grid(a)
local b={x=2,y=a.TILE_TOP,w=a.W-2,h=math.max(3,a.TILE_H)}local c=(a.W>=120)and 18 or 14
local d=(a.H>=40)and 5 or 4;return v.tileGrid(b,{tileW=c,tileH=d})end
function p.perPage(a)
if p.listMode(a)then return math.max(1,a.TILE_H)end;return p.grid(a).perPage end
function p.field(a)if p.listMode(a)then
return{list=true,top=a.TILE_TOP,per=p.perPage(a),cols=1}end;local b=p.grid(a)return
{g=b,per=b.perPage,cols=b.cols}end
function p.pageOf(b,a)local c,e=p.perPage(b),q()p.apps(b,a)
if not(e and a)then return 1,1,0,c,0 end;local f,g,h,i=e.page(a,c)return f,g,h,c,i end
function p.drawHeader(a,b)local g,c,e=a.D,a.T,a.W;local h=
(a.SC and a.SC.get and a.SC.get("hostname"))or"tos"local f="--:--"
local i,d=pcall(os.date,"*t")
if i and d then f=string.format("%02d:%02d",d.hour,d.min)end
v.drawRail(g,c,a.RAIL_ROW,e,{{label="\226\140\130 ".. (a.who or"?").."@"..h},{text=
a.cwd or"/"},{text=f,at=e-8}},{labelFg=c.title or
c.fg})end
function p.drawBand(a,b)local i,e,j=a.D,a.T,a.W;local k=p.apps(a,b)local h,c,m,m,l=p.pageOf(a,b)local d={}a._homeBand=
nil;if c>1 then
d[#d+1]={label="\226\128\185 page "..h.."/"..c.." \226\128\186"}end
local f=r("home.band","%d tiles \194\183 %d shown",#k,l)if c>1 then
f=f..B..
((h<c)and r("home.band.next","PgDn next page")or
r("home.band.back","PgUp back"))end;d[#d+1]={text=f}
local g=v.drawRail(i,e,a.BAND_ROW,j,d,{labelFg=
e.title or e.fg})if c>1 and g[1]then
a._homeBand={row=a.BAND_ROW,prev=g[1].s,next=g[1].e,pages=c}end end
function p.drawTiles(a,b)local f,c,g=a.D,a.T,a.W
f.fill(1,a.TILE_TOP,g,math.max(0,a.TILE_H)," ",c.fg,c.bg)p.apps(a,b)local e=q()
if e then e.drawField(a,b,p.field(a))end end
function p.summaryText(a,b)local d=p.apps(a,b)local f,f,f,f,e=p.pageOf(a,b)
local c=r("home.sum","%d tiles \194\183 %d shown",#d,e)if a.browser and a.browser.freeStr then c=c..
B..a.browser.freeStr.." free"end
return c end
function p.sumKeys(a,b)local e=q()if not e or b.carry then return nil end
local f,c=e.keyNames(),0;for g,d in ipairs(f)do c=c+t(d[1])+3 end
if
t(p.summaryText(a,b))+c+9 >a.W then return nil end;return f,c end
function p.markKeys(a,b,c)a._keySpans=a._keySpans or{}a._keySpans[b]=c end;function p.hitKey(a,b,c)
for e,d in
ipairs(a._keySpans and a._keySpans[c]or{})do if b>=d[1]and b<=d[2]then return d[3]end end end
function p.hintText(b,a)
local k=p.apps(b,a)local d=k[a.sel or 1]local l=p.viewKeyLabel(b)
local m,h=p.pageOf(b,a)if a.carry then return
require("shell.panels.deskedit").legend(b,a)end;local i=l.." "..
r("home.key.files","Files")local c={i}local f
if not
p.sumKeys(b,a)then
f=d and d.label or r("desk.key.open","Enter Open")for o,n in ipairs(q()and q().keyNames()or{})do
c[#c+1]=n[1]end elseif d and d.hint and d.hint~=""then f=
(d.label or"").." \226\128\148 "..d.hint else
f=r("home.keys","Enter Open \194\183 Arrows Move \194\183 Alt+1-9 Quick")end;if h>1 then
c[#c+1]=((m<h)and"PgDn"or"PgUp").." "..
r("home.key.page","Page")end;c[#c+1]="F9 "..
r("desk.key.menus","Menus")
c[#c+1]="F10 "..r("home.key.quit","Quit")local e=" "..f;local g,j=nil,nil
for o,n in ipairs(c)do local E=e..B..n
if t(E)>b.W-2 then break end;if n==i then g=t(e)+4;j=g+t(n)-1 end;e=E end
if a.dropped and a.dropped>0 then local n=e..
r("home.more","   (+%d more via the prompt)",a.dropped)if
t(n)<=b.W-2 then e=n end end;return C(e,b.W-1),g,j end
function p.activate(b,a,c,d)local e=q()if not e then return 0 end;if
e.resolveApp(a.apps,c).type=="tab"then p.setView(b,"files",a)return 3 end;return
e.activate(b,a,c,d)end
function p.deskTab(a)local b=a.tabs and a.tabs[a.activeTab]if b and
b.type=="desktop"then return b end;if p.enabled(a)then return s(a)end
for d,c in ipairs(
a.tabs or{})do if c.type=="desktop"then return c end end end
local function y(a)local c,b=false,nil
if q()then c,b=pcall(require,"shell.panels.deskedit")end;if c then return b end
a.lastOut={"The Desktop cannot be changed now: "..
tostring(b or"there is no memory left for it"),(a.T or{}).error}end
local function z()for b,a in ipairs({"deskedit","deskmodel","form"})do package.loaded["shell.panels."..a]=
nil end end
function p.act(b,c,d,a)a=a or p.deskTab(b)local e=y(b)if not e then return 3 end
local f,g=e.run(b,a,c,d)b._overMenu=nil;if not(a and a.carry)then z()end;return f,g end
function p.fill(a,b,c)local d=y(a)local e=d and d.fill(a,b,c)z()return e end;local D=1
local function A(b,a)
if type(a)~="number"or a<2 or a>10 then return nil end;if b~=nil and b~=0 then return nil end;return a-D end;p._altDigit=A
function p.handleKey(a,b,e,c,d)local k=p.apps(a,b)local g,i=q(),p.field(a)
if not g then return nil end
if
c==28 and(a.cmdline==""or a.cmdline==nil)then return p.activate(a,b,b.sel or 1,d)end;local j=A(e,c)
if j then local m,m,l=p.pageOf(a,b)local f=g.atPlace(b,l+j)if f then b.sel=f;return
p.activate(a,b,f,d)end;return 0 end
if g.verbFor(c)then return p.act(a,g.verbFor(c),d,b)end;if
(c==199 or c==207)and a.cmdline~=""and a.cmdline~=nil then return nil end
local h=g.step(b,c,i.cols,i.per)if not h then return nil end;if h==b.sel then return 0 end;b.sel=h;if a._deskSaid and
a.lastOut==a._deskSaid then a.lastOut=nil end;return 3 end
function p.handleClick(a,c,b,d)local f=q()if not f then return 0 end;local i,i,i,h=p.pageOf(a,c)
local e=a._homeBand
if e and b.y==e.row then
local j=b.x==e.prev and 201 or b.x==e.next and 209;if not j then return 0 end
c.sel=f.step(c,j,p.field(a).cols,h)return 3 end;local g=p.hitKey(a,b.x,b.y)
if g and b.button~=1 then return p.act(a,g,d,c)end
if b.y<a.TILE_TOP or b.y>=a.TILE_TOP+a.TILE_H then return 0 end;return f.handleClick(a,c,b,d)end
function p.pointer(a,b,c,d,e)local f=q()if not f then return 0 end;return f[b](a,c,d,e)end;function p.handleScroll(a,b,c)p.apps(a,b)local e=q()return
e and e.handleScroll(a,b,c)or 0 end;return p