local K="Actions"local L=require("shell.panels.ui")
local B=require("shell.panels.tabs")local C=require("shell.keys")
local w=require("shell.panels.textcol")local u={}
local function t(b,a,...)local d,c=pcall(require,"kernel.i18n")if d and c and c.t then return
c.t(b,a,...)end;return select("#",...)>0 and
string.format(a,...)or a end
local function x()return require("shell.panels.actions")end;local function z(a)return a:byte()==35 end;local function D(b,a,c)
while b[a]and z(b[a])do a=a+c end;return b[a]and a or nil end
local function E(a,b)a.query,a.answer=b,
nil;a.rows=x().filter(a.all,b)
a.sel,a.top=b~=""and
x().named(a.rows,b)or D(a.rows,1,1)or 0,0;a.count=0
for d,c in ipairs(a.rows)do if not z(c)then a.count=a.count+1 end end end
function u.open(a,b)local c=B.find(a,"actions")local d=c and a.tabs[c]or
B.create(a,"actions",t("act.title",K),{})if c then
a.activeTab=c end;d.all=x().all(a)
E(d,b or d.query or"")return d end
function u.onClose()package.loaded["shell.panels.actions"]=nil end;local function F(a,b)local c=
b.answer and math.min(#b.answer.lines,a.H-8)+1 or 1;return 3,
math.max(1,a.H-3-c),c end
local function H(a,b,c,d)
local e,f=a.outLines,a.lastOut;a.outLines,a.lastOut=nil,nil;local g,h=pcall(d,c)if not g then
a.lastOut={"Error: "..tostring(h),a.T.error}end
if a.tabs[a.activeTab]==b then
local i=a.outLines or{a.lastOut or
{t("act.done","Done."),a.T.highlight}}
b.answer={cmd=c,lines=require("shell.panels.helpers").expandBuf(a,i)}b.all=x().all(a)a.outLines,a.lastOut=e,f end end
local function I(b,a,c)local d=a.rows[a.sel]if not(d and c)then return 0 end
local e,f=x().ask(b,d)if e then H(b,a,e,c)elseif f then local h,h,g=x().read(d)
a.answer={cmd=g,lines={{t("act.nothing","Nothing to choose: %s.",f),b.T.warning}}}end
return 3 end
local function y(b,c,d,a,e,f)local g=b.W-c+1;a=w.slice(a,1,g)b.D.set(c,d,a..
(" "):rep(g-w.cells(a)),e,f)end
function u.draw(b,a)local m,c,j,n=b.D,b.T,b.W,b.H;if not a.rows then u.open(b)end;local e=x()
y(b,1,2," "..
t("act.search","Search:").." "..a.query.."_",c.title or
c.fg,c.bg)local k,f=F(b,a)local i,d=a.rows,a.sel
if d<=a.top+1 then a.top=math.max(0,d-2)end;if d>a.top+f then a.top=d-f end
a.top=math.max(0,math.min(a.top,#i-f))local g=j>=76 and 43 or nil
for o=1,f do
local p,q,r=k+o-1,i[a.top+o],a.top+o
if not q then
y(b,1,p,o==1 and
"  "..t("act.noneof","Nothing here is called that.")or"",c.dim,c.bg)elseif z(q)then local M,M,s=e.read(q)
y(b,1,p," "..s,c.title or c.fg,c.bg)else local Q,Q,O,P=e.read(q)local M=r==d
local s,N=M and(c.sel_fg or c.bg)or c.fg,
M and(c.sel_bg or c.highlight)or c.bg
if g then
m.set(1,p,w.slice("   "..O..b.padW,1,g-2).." ",s,N)
y(b,g,p,e.shape(P),M and s or c.dim or s,N)else y(b,1,p,"   "..O,s,N)end end end;local h=k+f;local l=i[d]
if a.answer then
y(b,1,h,a.answer.cmd.." ".. ("─"):rep(j),
c.title or c.fg,c.bg)for o=1,n-1-h do local p=a.answer.lines[o]
y(b,1,h+o,p and tostring(p[1])or"",
p and p[2]or c.fg,c.bg)end else
local r,r,r,o,p=e.read(l or"x||||")
local q=not l and""or g and p or t("menu.type","Or type: %s",e.shape(o))y(b,1,h," "..q,c.dim or c.fg,c.bg)end
L.statusRow(b,{a.query~=""and t("act.found","%d found",a.count)or
t("act.count","%d actions",a.count)},{
"Enter "..t("act.do","Do It"),t("act.type","Type to Search"),"F9 Menus",
C.quitHint(b.who).." Close"})end;local function v(a,b,c)local d=#a.rows;b=math.max(1,math.min(d,b))a.sel=
D(a.rows,b,c)or D(a.rows,b,-c)or a.sel
return 3 end;local function G(a,b)a.top=b-1;return
v(a,b+1,1)end
local function J(a,b)local c,d=a.rows,a.sel
if b>0 then for e=d,#c do
if z(c[e])then return G(a,e)end end;return v(a,#c,-1)end;for e=d-2,1,-1 do if z(c[e])then return G(a,e)end end
return v(a,1,1)end;local function A(a,b)E(a,b)return 3 end
function u.handleKey(c,a,d,b,e)if not a.rows then u.open(c)end;if
C.isQuit(d,b,true,c.who,c.mods)then B.close(c)return 3 end;local g,f=F(c,a)
if b==28 then return
I(c,a,e and e.exec)elseif b==200 then return v(a,a.sel-1,-1)elseif b==208 then
return v(a,a.sel+1,1)elseif b==201 then return v(a,a.sel-f,-1)elseif b==209 then return v(a,a.sel+f,1)elseif b==199 then
return v(a,1,1)elseif b==207 then return v(a,#a.rows,-1)elseif b==203 then return J(a,-1)elseif b==205 then return J(a,1)elseif b==14 then if a.query==
""then return 0 end;return
A(a,a.query:sub(1,w.prevCol(a.query,#a.query+1)-1))elseif
w.typed(d)and w.cells(a.query)<40 then return A(a,a.query..w.typed(d))end;return 0 end;function u.paste(b,a,c)if not a.rows then u.open(b)end;return
A(a,w.slice(a.query..c,1,40))end
function u.handleClick(b,a,d,c)
local f,g=F(b,a)local e=d.y-f+1;if e<1 or e>g then return 0 end;e=a.top+e;if not a.rows[e]or
z(a.rows[e])then return 0 end;if e==a.sel then
return I(b,a,c and c.exec)end;a.sel=e;return 3 end;function u.handleScroll(c,a,b)local d=(b.dir or 0)>0 and-1 or 1;return v(a,a.sel+d*
3,d)end
u.bar={K,"Subject"}
function u.menus(b,a)local c=x()local d=a.rows and a.rows[a.sel]
local i,k,j=c.read(d or"x||||")local f=
not d and t("act.noneof","Nothing here is called that.")or nil
local g=require("shell.panels.helpers").quoteWord
local h="desktop add "..g(j or"")..
" "..g("actions open ".. (i or""))local e={}
for k,l in ipairs(c.filter(a.all or{},""))do
if z(l)then local k,k,m=c.read(l)
e[#e+1]={label=m,run=function()
E(a,"")for n,o in ipairs(a.rows)do if o==l then return G(a,n)end end
return 3 end}end end
return
{{label=K,items={{label=t("act.do","Do It"),key="Enter",off=f},{label=t("act.tile","Put on the Desktop"),cmd=
d and h,off=f,run=function(k,k,l)H(b,a,h,l.exec)return 3 end},{sep=true},{label=t("act.clear","Clear the Search"),run=function()return
A(a,"")end,off=
a.query==""and t("act.empty","nothing is searched for")or nil},{label="Close",key=C.quitHint(b.who),press="quit"}}},{label="Subject",items=e}}end;return u