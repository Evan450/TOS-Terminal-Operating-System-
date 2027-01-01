local D="shell.keys"local w=require("shell.panels.ui")
local x=require("shell.panels.tabs")local E=require("shell.panels.helpers")local r={}local function u()return
require("kernel.proctree")end;function r.onClose()package.loaded["kernel.proctree"]=
nil end;local function z()local a=_G._TOS;return
a and a.kernel or nil end;local s=5;local function v(b,a)local c=
b.more and math.max(4,a//
3)or a>=40 and 7 or a>=22 and 3 or 0
return math.max(1,
a-s-1- (c>0 and c+1 or 0)),c end
local function F(a,b)
local d=v(a,b)local c=a.scroll or 0;if a.sel<=c then c=a.sel-1 end;if a.sel>c+d then
c=a.sel-d end
a.scroll=math.max(0,math.min(c,#a.rows-d))end
local function y(a,b)a.rows=u().fold(a.all,a.open)
a.sel=math.min(a.sel or 1,#a.rows)
for c,d in ipairs(a.rows)do if d.id==b then a.sel=c;break end end;if a.sel<1 then a.sel=1 end end
function r.refresh(b,a)local d,c=z(),nil
if d and d.monitorList then
local h,g=pcall(d.monitorList,b.displayIdx,E.sessionOf(b),{tabs=b.tabs,activeTab=b.activeTab,W=b.W,small=
b.H<22})if h then c=g else a.msg={tostring(g),b.T.error}end end;local e=a.rows and a.rows[a.sel or 0]a.all,a.vitals=c and c.rows or
{},c and c.vitals or nil;a.open,a.memo=a.open or{},
a.memo or{}
if not c then a.msg=a.msg or
{"System monitor data unavailable.",b.T.error}end;local f=e and e.id;if not e then
for h,g in ipairs(a.all)do if g.kind=="proc"then f=g.id;break end end end
u().shares(a.all,a.memo)y(a,f)end
function r.open(a)local c=x.find(a,"monitor")local b;if c then b=a.tabs[c]a.activeTab=c else
b=x.create(a,"monitor","Monitor",{sel=1,scroll=0,live=true,interval=2})end
r.refresh(a,b)return b end
local function G(a,b)
if a.isFg or a.running then return b.highlight or b.fg end;if a.kind=="proc"then return
(a.tsr or not a.canAct)and b.dim or b.fg end;return
(
a.kind=="kernel"or a.kind=="tab")and b.fg or b.dim end
local function A(a)if not a then return nil end;if a.kind=="svc"then
return a.running and"Stop"or"Start"end;return
(a.kind=="proc"or a.tab)and"Switch"or nil end
function r.draw(b,a)local e,c,d,h=b.D,b.T,b.W,b.H;if not a.rows then r.refresh(b,a)end
F(a,h)local f=u()local l,i=v(a,h)e.fill(1,2,d,h-1," ",c.fg,c.bg)
w.drawRail(e,c,2,d,{{label="§ System Monitor"}},{labelFg=
c.title or c.fg})if a.vitals then
e.set(2,3,f.pad(a.vitals,d-2),c.highlight or c.fg,c.bg)end
e.set(1,4,f.head(d),c.dim,c.bg)
for o=1,l do local q=a.scroll+o;local p=a.rows[q]if not p then break end
if q==a.sel then
e.set(1,s+o-1,f.pad(f.line(p,d),d),
c.sel_fg or c.bg,c.sel_bg or c.highlight)else e.set(1,s+o-1,f.line(p,d),G(p,c),c.bg)end end;local g=a.rows[a.sel]local j=g and f.detail(g)or{}
if
i>0 and g then local o=s+l
w.drawRail(e,c,o,d,{{label=f.cut(tostring(g.label or g.name),d-12)}},{labelFg=
c.title or c.fg})for p,q in ipairs(f.wrap(j,d-2))do if p>i then break end
e.set(2,o+p,q,p==1 and c.fg or c.dim,c.bg)end end
local k=
a.ask and{a.ask.text,c.title or c.fg}or a.msg or(i==0 and j[1]and{j[1],c.dim})if k then
e.set(2,h-1,f.pad(tostring(k[1]),d-2),k[2]or c.dim,c.bg)end;local m,n=g and g.kind,A(g)
w.statusRow(b,{math.min(a.sel,
#a.rows).."/"..#a.rows},{n and
"Enter "..n or false,m=="proc"and"K Kill"or false,
m=="proc"and"T TSR"or false,"D Details","F9 Menus","R Refresh",
require(D).quitHint(b.who).." Close"})end;r.bar={"Process","View"}
function r.menus(b,a)
if not a.rows then r.refresh(b,a)end;local c=a.rows[a.sel]or{}local g,d=c.kind=="svc",A(c)
local e=
c.kind~="proc"and"the selected row is not a process"or
not c.canAct and"you may not act on this one"or nil
local f=(c.under or 0)==0 and"nothing is under this row"or nil
return
{{label="Process",items={{label=d or"Switch",key="Enter",off=not d and"there is nothing to go to"or nil,cmd=
g and"service "..d:lower().." "..c.name or nil},{label="Kill",key="K",cmd=
c.pid and"kill "..c.pid or nil,off=e or c.doing=="running"and
"it is the shell you are in: `exit` ends it"or nil},{label=
c.tsr and"Not Resident"or"Keep Resident (TSR)",key="T",off=e}}},{label="View",items={{label="Open Branch",key="Right",off=
f or not c.folded and"it is open"or nil},{label="Close Branch",key="Left",off=
f or c.folded and"it is closed"or nil},{label=
a.more and"Fewer Details"or"More Details",key="D"},{sep=true},{label="Refresh",key="R"},{label="Close",key=require(D).quitHint(b.who),press="quit"}}}}end
local function t(a,b,c,e,d)local f=z()if not(f and f.monitorAct)then
b.msg={"Monitor actions unavailable.",a.T.error}return 3 end
local i,g,h=pcall(f.monitorAct,c,e)if not i then g,h=false,g end
if g then if c=="killtree"then
d="Killed "..tostring(h)end
b.msg=d and{d,a.T.highlight}or nil;if c=="switch"then a.suspendIdleDraw=true end else
b.msg={tostring(h or"action failed"),a.T.error}end;r.refresh(a,b)return 3 end;local function B(b,a)b.open[a.id]=a.folded and true or false;y(b,a.id)
return 3 end
local function C(b,a)
local c=a.rows and a.rows[a.sel]if not c then return 0 end
if c.kind=="svc"then return
t(b,a,"svc",c.name,
(c.running and"Stopping "or"Starting ")..tostring(c.name))elseif
c.tab and c.tabType~="program"then b.activeTab=c.tab;return 3 elseif c.kind=="proc"then return t(b,a,"switch",c.pid)elseif
(c.under or 0)>0 then return B(a,c)end;a.more=not a.more;return 3 end
local function H(b,c,a)
if a.kind~="proc"then
c.msg={a.kind=="svc"and"Enter stops a service."or a.kind=="tab"and
"Go to the tab and close it there."or
"Not a process: there is nothing to kill.",b.T.warning}elseif not a.canAct then c.msg={"Not permitted.",b.T.warning}elseif
a.doing=="running"then
c.msg={"This is the shell you are in: `exit` ends it.",b.T.warning}else local d=u().question(a,b.W)if not d then return
t(b,c,"kill",a.pid,"Killed PID "..a.pid)end
c.ask={pid=a.pid,text=d}end;return 3 end
function r.handleKey(c,a,b,d,e)if not a.rows then r.refresh(c,a)end;local f=a.rows
local h=v(a,c.H)local g=f[a.sel]b=b or 0
if a.ask then local j=a.ask.pid;a.ask,a.msg=nil,nil;if
b==121 or b==89 then return t(c,a,"killtree",j)end
if b==111 or b==79 then return t(c,a,"kill",j,
"Killed PID "..j)end;return 3 end
if require(D).isQuit(b,d,true,c.who)then x.close(c)return 3 end
local i=({[200]=-1,[208]=1,[201]=-h,[209]=h,[199]=-#f,[207]=#f})[d]
if i then a.sel=math.max(1,math.min(#f,a.sel+i))
a.msg=nil elseif not g then return 0 elseif d==203 or d==205 then
y(a,u().step(f,a.sel,a.open,d==205))elseif b==114 or b==82 then r.refresh(c,a)elseif b==100 or b==68 then a.more=not a.more elseif
d==28 then return C(c,a)elseif b==107 or b==75 then return H(c,a,g)elseif(b==116 or b==84)and
g.kind=="proc"then if g.canAct then return t(c,a,"tsr",g.pid)end
a.msg={"Not permitted.",c.T.warning}else return 0 end;return 3 end
function r.handleClick(c,a,b,d)if not a.rows then r.refresh(c,a)end;local f=(a.scroll or 0)+ (
b.y-s+1)local e=a.rows[f]if b.y<s or b.y>=
s+v(a,c.H)or not e then return 0 end
a.ask=nil;local g=a.sel;a.sel=f;if b.button==1 then return 3 end;if
(e.under or 0)>0 and
b.x and b.x<=1+3* (e.depth or 0)then return B(a,e)end
if f==g then return C(c,a)end;return 3 end
function r.handleScroll(b,a,c)if not a.rows then r.refresh(b,a)end;local e=
(c.dir or 0)>0 and-1 or 1
local d=math.max(1,math.min(#a.rows,a.sel+e))if d==a.sel then return 0 end;a.sel=d;return 3 end;function r.tick(a,b)r.refresh(a,b)return 3 end;return r