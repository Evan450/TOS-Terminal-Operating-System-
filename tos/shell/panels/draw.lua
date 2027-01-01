local P,K="F9 Menus","shell.panels.menubar"
local y=require("shell.panels.helpers")local L=require("shell.panels.widgets")
local A=require("shell.panels.ui")local B=require("shell.panels.selection")
local x=require("shell.panels.textcol")local w={}local F=nil
local function M()if F==nil then local a,b=pcall(require,"kernel.ustr")F=(a and b)or
false end;return F or nil end;local function Q(a,b)local c=M()if c and c.fit then return c.fit(a,b)end;return
tostring(a or""):sub(1,b)end;local function C(a)
local b=M()if b and b.width then return b.width(a)end
return#tostring(a or"")end;local G=nil;local function z()if G==nil then
local a,b=pcall(require,"shell.panels.home")G=(a and b)or false end;return
G or nil end;local H=nil
local function I()if H==
nil then local a,b=pcall(require,"shell.panels.apps")
H=(a and b)or false end;return H or nil end
local function J(c,a,b)a=tostring(a or"")if x.isAscii(a)then
return(a..c.padW):sub(1,b)end;local d=x.slice(a,1,b)return d..
c.padW:sub(1,math.max(0,b-x.cells(d)))end
function w.buildMenuDefs(a,b)
local c=require("shell.panels.menudefs").build(a,b)package.loaded["shell.panels.menudefs"]=nil;return c end
function w.menuPlace(a)local c=a.tabs and a.tabs[a.activeTab]
local b=c and c.type
if b and b~="shell"then local f=I()local e=f and f.need(b)if e and e.menuOn then
return e.menuOn,true,e end;if e and e.menus then return b,true,e end end;local d=z()return d and d.view(a)or"files",false end
function w.menus(a,b)a.menuDefs=a.menuDefs or w.buildMenuDefs(a)
local h,g,k,f=a.menuDefs,w.menuPlace(a)local e=a._menusNow
local i=e and e.of==h and e.on==g and e.w==a.W;if i and not b then return e end;local c,d={of=h,on=g,w=a.W,live=b},1
if f and f.menus then
local l
if f.bar and not b then l={}
for m,n in ipairs(f.bar)do l[m]={label=n,items={}}end else local m,n=pcall(f.menus,a,a.tabs[a.activeTab])
l=m and n or{}if not m and b then
a.lastOut={"No menus: "..tostring(n),(a.T or{}).error}end end;for k,n in ipairs(l)do c[#c+1]=n;d=d+#n.label+3 end end;local j=#c
for k,l in ipairs(h)do
local m={label=l.label,items={},yields=l.yields or 4}
for k,n in ipairs(l.items)do local p=m.items[#m.items]
local o=(n.on or g)==g;if n.sep then o=p and not p.sep end;if
o and n.action=="desk:files"and z()then
n={label=n.label,action=n.action,key=z().viewKeyLabel(a)}end;if o then
m.items[#m.items+1]=n end end;if#m.items>0 and m.items[#m.items].sep then m.items[#m.items]=
nil end
if#m.items>0 or
#l.items==0 then c[#c+1]=m;d=d+#l.label+3 end end
for l=1,j>0 and 4 or 0 do for m=#c,j+1,-1 do
if d>a.W-24 and c[m].yields==l then d=d-
#c[m].label-3;table.remove(c,m)end end end;if e and not i then a.menuOpen,a.menuIdx=nil,1 end;a._menusNow=c;if b then
require(K).dress(a,c)end;return c end
function w.topBar(a)local d,b,f=a.D,a.T,a.W
local g=b.menubar_fg or b.bar_fg or b.fg;local c=b.menubar_bg or b.bar_bg or b.bg
d.fill(1,1,f,1," ",g,c)
local k=(b.dim and b.dim~=c)and b.dim or g;local h=w.menus(a)local n=a.menuOpen or
(a.menuFocused and a.menuIdx or nil)
if h.live and not n then
a._menusNow=nil;h=w.menus(a)
if
require("kernel.hal").freeMemory(300*1024)<300*1024 then package.loaded[K],package.loaded["shell.panels.menus"]=
nil,nil end end;local i=A.menuSpans(h)
for q,p in ipairs(i)do if h[q]then h[q]._x=p.s end
if q==n then
d.set(p.s,1,p.text,
b.sel_fg or c,b.sel_bg or b.highlight)else d.set(p.s,1,p.text,k,c)end end;a._menuSpans=i;local l=#i>0 and i[#i].e or 1
local e=y.freeShown()if f-#e<=l then e=""end;d.set(f-#e,1,e,k,c)
do local p=I()if
p and p.refreshTabs then pcall(p.refreshTabs,a)end end;local j=A.fitChips(a.tabs,a.activeTab,f-#e-2,l+2)
for q,p in
ipairs(j)do
if p.state=="active"then
d.set(p.s,1,p.text,b.sel_fg or c,b.sel_bg or b.highlight)elseif p.state=="busy"then d.set(p.s,1,p.text,b.title or g,c)elseif p.state==
"more"then
d.set(p.s,1,p.text,b.highlight or b.title or g,c)else d.set(p.s,1,p.text,g,c)end end;a._tabSpans=j;local m=l+2;local o=
((j[1]and j[1].s)or(f-#e-1))-2;if o>=m then
d.set(m,1,string.rep("░",o-m+1),k,c)end end;w.tabBar=w.topBar;function w.menuBar(a)end
function w.rail(a)local f,d=a.T,a.W;local e=7
local g=a.tier>=3 and d>=80;local l=g and 6 or 0
local j=g and(d-e-l-4)or(d-e-3)local k=j+e-3
local b={{label=a.browser.path},{text="Name"}}local c=z()local h=nil;if c and c.enabled(a)then
local m=c.viewKeyLabel(a).." \226\150\184 tiles"local n=k- (C(m)+5)
if n>14 then h={label=m,at=n}b[#b+1]=h end end
b[#b+1]={text="Size",at=k}if g then b[#b+1]={text="Type",at=j+e+2}end
local i=A.drawRail(a.D,f,a.RAIL_ROW,d,b,{labelFg=
f.title or f.fg})if c then c.markToggle(a,a.RAIL_ROW,nil,nil)
for m,n in ipairs(b)do if n==h and i[m]then
c.markToggle(a,a.RAIL_ROW,i[m].s,i[m].e)end end end end
function w.sumRail(a,c,b,d)local e=c
if not e then local m=a.browser.files or{}local l=#m;if m[1]and
m[1].name==".."then l=l-1 end;e=l..
(l==1 and" item"or" items")
if a.browser.freeStr then e=e.." · "..
a.browser.freeStr.." free"end end;local h={{label=e}}local i={}for l,m in ipairs(b or{})do i[l]=m[1]end
if b then h[2]={text=table.concat(i," \194\183 "),at=
a.W-d-1}end;local j=A.drawRail(a.D,a.T,a.SUM_ROW,a.W,h)local g=z()if not
(g and g.markKeys)then return end;local k,f=b and{},j[2]and j[2].s
for m,l in ipairs(b or
{})do local n=C(l[1])k[m]={f,f+n-1,l[2]}f=f+n+3 end;g.markKeys(a,a.SUM_ROW,k)end
local function N(a)local b=a.W;local c=7;local d=a.tier>=3 and b>=80;local e=d and 6 or 0;local f=d and(b-c-e-
4)or(b-c-3)return c,e,f,d end
local function O(a,b,c,f,d,e,g)local l,i,m=a.D,a.T,a.W;if b<1 or b>#a.browser.files then
l.fill(1,c,m,1," ",i.bg,i.bg)return end;local h=a.browser.files[b]
local n=
h.dir and("["..h.name.."]")or h.name
local p=h.dir and" <DIR> "or y.padL(y.fmtSz(h.sz),f)n=n:sub(1,e-2)local q="   "..y.padR(n,e-2)local o
if g then
local r=
h.dir and"dir"or(h.name:match("%.(%w+)$")or"")
o=q.." "..p.." "..y.padR(r:sub(1,d),d)else o=q.." "..p end;local j,k;if b==a.browser.sel then j,k=i.sel_fg,i.sel_bg else
j,k=y.fileColor(a,h),i.bg end;l.set(1,c,J(a,o,m),j,k)
if m>=
4 then l.set(2,c,A.fileGlyph(h.name,h.dir),j,k)end end
function w.fileList(a)local b,c,d,e=N(a)for f=1,a.LIST_H do local g=a.browser.scroll+f
local h=a.LIST_TOP+f-1;O(a,g,h,b,c,d,e)end end
function w.fileListRow(a,b)local c=b-a.browser.scroll
if c<1 or c>a.LIST_H then return end;local d,e,f,g=N(a)O(a,b,a.LIST_TOP+c-1,d,e,f,g)end
function w.outRow(a,b,c)local g,d,e=a.D,a.T,a.W;if a._viewToggleSpans then
a._viewToggleSpans[a.OUT_ROW]=nil end
local f=Q(b and tostring(b)or"",e)
g.set(1,a.OUT_ROW,f..a.padW:sub(1,math.max(0,e-C(f))),c or
d.dim,d.bg)end
local D={"F1 Help","F3 View","F5 Copy","F6 Move","F7 New","F8 Del","F9 Menu","F10 Quit","Tab Complete"}
function w.idleHint(a)local h,f,g=a.D,a.T,a.W;local c=D;local b=z()local d=nil
if b and b.enabled(a)then d=
b.viewKeyLabel(a).." Tiles"c={D[1],d}
for k=2,#D do c[#c+1]=D[k]end;b.markToggle(a,a.OUT_ROW,nil,nil)end;local i,e="  ",""
for l,k in ipairs(c)do
local m=(e=="")and(" "..k)or(e..i..k)if#m>g then break end;if d and k==d then
b.markToggle(a,a.OUT_ROW,#m-#k+1,#m)end;e=m end;local j=(e..a.padW):sub(1,g)
h.set(1,a.OUT_ROW,j,f.dim,f.bg)end
function w.cmdGeom(a)local g=a.W
local h=a.SC and a.SC.get("hostname")or"tos"local f=a._sudo~=nil;local i=f and"[sudo] "or""
local j=f and"# "or"$ "
local d=y.promptText(a,h,i..a.who.."@"..h..":"..a.cwd..j)
if x.cells(d)>math.floor(g/2)then d=i..a.who..j end;local k=x.cells(d)+1;local e=g-k+1;if e<1 then e=1 end;local c=a.cmdline;local b=a.cmdCursor or
(#c+1)if b<1 then b=1 elseif b>#c+1 then b=#c+1 end
local l=y.cmdScroll(x.cells(c),x.cellOf(c,b),e)return d,k,e,l,b,f end
function w.cmdIndexAt(b,a)local f,c,d,e=w.cmdGeom(b)if not a or a<c then return nil end;if
a>c+d-1 then a=c+d-1 end
return x.colOf(b.cmdline,(a-c)+1+e)end
function w.cmdRow(a)local e,b,m=a.D,a.T,a.W;local n,f,g,c,j,o=w.cmdGeom(a)local d=a.cmdline
local k=x.slice(d,c+1,c+g)
local p=a.padW:sub(1,math.max(0,g-x.cells(k)))e.set(1,a.CMD_ROW,n,b.highlight,b.bg)if o then
e.set(1,a.CMD_ROW,"[sudo]",b.warning,b.bg)end
e.set(f,a.CMD_ROW,k..p,b.fg,b.bg)local l,q=B.range(a.cmdSel,j)
if l then
local r=math.max(c+1,x.cellOf(d,l))local s=math.min(c+g,x.cellOf(d,q)-1)if r<=s then
e.set(f+r-1-c,a.CMD_ROW,x.slice(d,r,s),
b.sel_fg or b.bg,b.sel_bg or b.highlight)end end;local h=x.cellOf(d,j)local i=f+ ((h-1)-c)if i>=f and i<=m then
local r=x.slice(d,h,h)if r==""or r==" "then r="_"end
e.set(i,a.CMD_ROW,r,b.bg,b.highlight)end end;function w.statusBar(a,b)local d,c,e=a.D,a.T,a.W
A.drawRampBar(d,c,a.STAT_ROW,e,L.line(a,b),nil,c.statusbar_fg,c.statusbar_bg)end;local function E(a,b,c,d)
if b<=a.W then a.D.fill(b,c,
a.W-b+1,d or 1," ",a.T.fg,a.T.bg)end end
function w.viewTab(b,a)local f,c,j,k=b.D,b.T,b.W,b.H;local e=
a.content or{}local d=
b.tier>=2 and(#tostring(#e)+1)or 0;local g=j-d;local h=k-2
for m=1,h do
local n=a.offset+m;if n>#e then E(b,1,1+m,h-m+1)break end
do local o=e[n]local p=
type(o)=="table"and o[1]or tostring(o)local r=type(o)==
"table"and o[2]or c.fg;if d>0 then
f.set(1,1+m,y.formatLineNum(n,d),c.dim,c.bg)end;local q=x.slice(p,1,g)
f.set(d+1,1+m,q,r,c.bg)E(b,d+x.cells(q)+1,1+m)
if a.searchTerm and
#a.searchTerm>0 then local s=p:find(a.searchTerm,1,true)
if s then
local t=x.cellOf(p,s)local u=p:sub(s,s+#a.searchTerm-1)if t<=g then
f.set(d+t,1+m,x.slice(u,1,
g-t+1),c.sel_fg,c.sel_bg)end end end
if
a.selAnchor and B.lineRange(a.selAnchor,a.selCur or a.selAnchor)then
local s,t=B.lineRange(a.selAnchor,a.selCur or a.selAnchor)if n>=s and n<=t then
f.set(d+1,1+m,J(b,p,g),c.sel_fg or c.bg,c.sel_bg or c.highlight)end end end end;local l=math.min(h,math.max(0,#e-a.offset))
local i=z()
A.statusRow(b,{string.format("%d-%d / %d",a.offset+1,a.offset+l,#e),

a.live and
"every ".. (a.interval or 1).." s"or a.searchTerm and"/"..a.searchTerm or false},{"^F Find",P,(
i and i.cycleKeyLabel(b)or"F2").." Next tab",
require("shell.keys").quitHint(b.who).." Close"},a.flash)end
local function R(a)local b=#a;for c=1,b do b=b+#a[c]end;return y.fmtSz(b)end
function w.editTab(b,a)local f,d,o,p=b.D,b.T,b.W,b.H;local h=a.lines or{""}local k=p-2;local e=
b.tier>=2 and(math.max(#tostring(
#h),2)+1)or 0;local j=o-e;local q=a.path and
a.path:match("%.lua$")local l=q and L.getSyntax(b)local g=x.cellOf(
h[a.curRow]or"",a.curCol)
local c=a.viewLeft or 1;if g<c then c=g end;if g>c+j-1 then c=g-j+1 end;if c<1 then c=1 end;a.viewLeft=c;local i=
c+j-1
for r=1,k do local s=a.viewTop+r-1
if s>#h then E(b,1,1+r,k-r+1)break end
do local v=h[s]local t,u=1+r,e+1
if e>0 then
local S=s==a.curRow and d.title or d.dim;f.set(1,t,y.formatLineNum(s,e),S,d.bg)end
if l then local T=l.tokenize(v)local S=1
for V,U in ipairs(T)do local Y=U.text
local Z=S+x.cells(Y)-1;local W=math.max(S,c)local X=math.min(Z,i)
if X>=W then
local _=x.slice(Y,W-S+1,X-S+1)if#_>0 then
f.set(e+ (W-c)+1,t,_,l.tokenColor(U.type,d),d.bg)u=e+ (X-c)+2 end end;S=Z+1;if S>i then break end end else local S=x.slice(v,c,i)f.set(e+1,t,S,d.fg,d.bg)
u=u+x.cells(S)end;E(b,u,t)if c>1 then f.set(e+1,t,"<",d.dim,d.bg)end;if
x.cells(v)>i then f.set(e+j,t,">",d.dim,d.bg)end end end
if a.selAnchor then local r=d.sel_fg or d.bg;local s=d.sel_bg or d.highlight
local t={row=a.curRow,col=a.curCol}
for u=1,k do local S=a.viewTop+u-1;local v=h[S]
if v then local T,V;if x.isAscii(v)then T=nil else
T,V=x.units(v)end;local W=T and#T or#v
for X=c,math.min(W,i)do
local Y=T and T[X]or X;if B.contains(a.selAnchor,t,S,Y)then
f.set(e+ (X-c)+1,1+u,T and V[X]or v:sub(X,X),r,s)end end;local U=W+1
if
U>=c and U<=i and B.contains(a.selAnchor,t,S,#v+1)then f.set(e+ (U-c)+1,1+u," ",r,s)end end end end;local m=a.curRow-a.viewTop+2
if m>=2 and m<2+k then
local r=e+ (g-c)+1
if r>=e+1 and r<=e+j then
local s=x.slice(h[a.curRow]or"",g,g)if s==""then s=" "end;f.set(r,m,s,d.sel_fg,d.sel_bg)end end;local n=a.flash;if not n and a.suggest and not a.hintSeen then
n=string.format("%s suits this file: %s.  ^O opens it there",a.suggest.cmd,a.suggest.why)end
A.statusRow(b,{string.format("Ln %d, Col %d",a.curRow,g),
a.modified and"changed"or"saved",a.label,R(h),
a.searchTerm and"/"..a.searchTerm or false},{"^S Save",
a.suggest and"^O "..a.suggest.cmd or P,a.suggest and P or
"^F Find","^G Line",require("shell.keys").quitHint(b.who)..
" Close"},n)end
function w.shell(a,b)local c=z()local d=a.tabs[a.activeTab]
local e=c and c.isTiles(a,d)
if e then c.drawHeader(a,d)c.drawBand(a,d)c.drawTiles(a,d)
w.sumRail(a,c.summaryText(a,d),c.sumKeys(a,d))else a._homeBand=nil;w.rail(a)w.fileList(a)w.sumRail(a)end;if c then c.markToggle(a,a.OUT_ROW,nil,nil)end
if
a.outLines and#a.outLines>0 then w.outLines(a)elseif a.lastOut then
w.outMessage(a,a.lastOut[1],a.lastOut[2])elseif e then local f,g,h=c.hintText(a,d)w.outRow(a,f,a.T.dim)
c.markToggle(a,a.OUT_ROW,g,h)else w.idleHint(a)end;w.cmdRow(a)w.statusBar(a,b)end
function w.outMessage(a,c,b)local f=a.W;local d=tostring(c or"")
if C(d)<=f then return w.outRow(a,d,b)end;local g=y.wrapLine(d,f)local e={}
for i,h in ipairs(g)do e[#e+1]={h,b}end;w.outLines(a,e)end
function w.outLines(a,b)local h,d,i=a.D,a.T,a.W;local c=b or a.outLines
if not c or#c==0 then return end;local e=a.LIST_TOP;local f=z()
if f and f.isTiles(a)then e=a.TILE_TOP end;local g=math.min(#c,a.OUT_ROW-e+1)
local e=a.OUT_ROW-g+1;for j=1,g do local k=c[j]or{"",d.fg}
h.set(1,e+j-1,J(a,k[1],i),k[2]or d.fg,d.bg)end end
function w.all(a,b)
local c=a.D and a.D.beginFrame and a.D.beginFrame()if not c then return w._allBody(a,b)end
local d,e=pcall(w._allBody,a,b)a.D.endFrame()if not d then error(e,0)end end
function w._allBody(a,b)w.topBar(a)local c=a.tabs[a.activeTab]
if
not c or c.type=="shell"then w.shell(a,b)elseif c.type=="view"or c.type=="output"then
w.viewTab(a,c)elseif c.type=="edit"then w.editTab(a,c)else local d=I()if d then local e=d.need(c.type)if
e and e.draw then e.draw(a,c)end end end end;function w.menuDropdown(a)require(K).draw(a)end;function w.contextMenu(a)
require(K).drawContext(a)end;return w