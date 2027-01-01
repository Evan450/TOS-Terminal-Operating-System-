
local function g(a,b)local d=require("shell.panels.desktiles")local e=a.uiSplit or
a.isCLI and(
(_G._TOS or{}).bootcfg or{}).ui=="split"
local c={shape=d.shape(a,e)}c.base,c.dropped,c.cfg,c.why=d.gather(a,not e)c.apps,c.hidden=b.arrange(c.cfg or
{tiles={}},c.base,c.shape)if a.isCLI then package.loaded["shell.panels.desktiles"]=
nil end;return c end
local function f(a)if a.isCLI then return end
for c,b in ipairs(a.tabs or{})do
if b.type=="desktop"then
require("shell.panels.desktop").refresh(a,b)elseif b.type=="shell"and b.view=="tiles"then
require("shell.panels.home").refresh(a,b)end end end
local function h(a,b)
a("desktop WORD ...     ('man desktop' has the rest)",b.title)
for d,c in
ipairs({"  list                 the tiles, their places","  open NAME [ANSWERS]  open a tile","  add NAME COMMAND     make a shortcut","  last [NAME]          ...of the last command","  set NAME COMMAND     change what it runs","  rm NAME              delete a shortcut","  move NAME PLACE      put a tile elsewhere","  hide NAME            show NAME|all: it is back","  rename NAME [NEW]    sign NAME [SIGN]","  reset [all] [-y]     the first layout again","  default [clear]      admin: yours for new people"})do a(c,b.fg)end
a("{File} in a COMMAND is asked for: edit {File}",b.dim)end
local function j(b,d,a,c,e)local n=b.T;local k=(a[1]or""):lower()
if k==""then if
d.needsTabs(b,c,"desktop")then
c("Here: 'desktop list', and 'desktop help' for the rest.",n.dim)return end
require("shell.panels.desktop").open(b)return end
if k=="help"or k=="-h"or k=="--help"then return h(c,n)end;local l=require("shell.panels.deskmodel")local v=d.quoteWord;local function o(x)
c(x,n.highlight)end;local function m(x)x=tostring(x)
c(x:sub(1,1):upper()..x:sub(2),n.error)end;local function r(x)
c("Usage: desktop "..k.." "..x,n.dim)end
local function p(x)for A=#a,3,-1 do
local B=table.concat(a," ",2,A):lower()
for D,C in ipairs(x)do if C.label:lower()==B then return C,A+1 end end end
local y,z=l.find(x,a[2])return y,y and 3 or z end
local function t(x)local y=table.pack(l.change(b,x))
if not y[1]then m(y[2])return nil end;f(b)return table.unpack(y,1,y.n)end;local u=g(b,l)local s,q,w=u.apps,u.hidden,u.shape
if k=="list"or k=="ls"then
local B,y,C=l.read(b)if y then
c(y..". The tiles are as they came.",n.warning)end
local z,x=require("shell.panels.textcol").cells,0;for E,D in ipairs({s,q})do
for E,F in ipairs(D)do x=math.max(x,z(F.label))end end;local function A(D,E)
c(string.format("%4s  %s %s%s  %s",E,D.glyph,D.label,(" "):rep(
x-z(D.label)),D.cmd or D.kind or""),
E=="-"and n.dim or n.fg)end;for E,D in
ipairs(s)do A(D,tostring(D.at))end
for E,D in ipairs(q)do A(D,"-")end
if#q>0 then c("   -  is hidden: desktop show NAME",n.dim)end;if u.dropped>0 then
c(u.dropped.." more package commands have no tile.",n.dim)end
c(
#B.tiles>0 and"Kept in "..C..
". 'desktop help' says how to change it."or"As it came. 'desktop help' says how to change it.",n.dim)elseif k=="add"or k=="new"then if not a[3]then return
r("NAME COMMAND     (desktop add Edit edit {File})")end
local x=t(function(z)return l.add(z,a[2],
nil,d.lineArg(b,a,3))end)if not x then return end
for A,z in ipairs(g(b,l).apps)do if z.id==x.id then
o(string.format("%s is on the Desktop, at %d. It runs: %s",x.name,z.at,x.run))end end;local y=l.questions(x.run)if#y>0 then
c("It asks for: "..table.concat(y,", "),n.dim)end elseif k=="last"then
local x=l.lastCommand(b.cmdHistory)
if not x then return m("nothing was typed at the prompt yet")end
local z=a[2]and table.concat(a," ",2)or l.nameFor(x)
local y=t(function(A)return l.add(A,z,nil,x)end)if y then
o(y.name.." is on the Desktop. It runs: "..y.run)end elseif k=="open"or k=="run"then if not a[2]then return
r("NAME [ANSWERS]")end;local x,z=p(s)if not x then x=p(q)end;if not x then
return m(z)end;z=type(z)=="number"and z or 3
local y=
x.cmd or({settings="settings",logout="logout"})[x.kind]
if not y then if not d.needsTabs(b,c,x.label)then
require("shell.panels.home").setView(b,"files")end;return end;local B=x.shortcut and l.questions(y)or{}if
#a-z+1 >0 and#B==0 then return
m("'"..x.label.."' asks for nothing: "..y)end;local C={}
for E,F in
ipairs(B)do local G=
E==#B and table.concat(a," ",z+E-1)or a[z+E-1]or""if G==""then
G=e.promptInput and e.promptInput(F..
": ",l.RUN_MAX)or""end;if not G:find("%S")then return
m(F.." is needed: "..y)end;C[F]=G end;if#B>0 then y=l.fill(y,C,v)end;if
b._plainPath and not b.unattended then b._runNext=y;return end;b._desktopIn=
(b._desktopIn or 0)+1;local D,A=true,nil
if b._desktopIn>4 then
A={{"Stopped: these shortcuts open one another.",n.error}}else D,A=pcall(b.execLine,y)end
b._desktopIn=b._desktopIn>1 and b._desktopIn-1 or nil;if not D then error(A,0)end;for F,E in
ipairs(type(A)=="table"and A or{})do c(E[1],E[2])end elseif k=="move"or k=="mv"then local y=tonumber(a[
#a])if not(a[3]and y)then return
r("NAME PLACE     ('desktop list' has the numbers)")end;a[#a]=
nil;local x,C=p(s)if not x then
return m(
p(q)and"that tile is hidden: desktop show "..a[2]or C)end
local z,A,B=t(function(D)
return l.move(D,u.base,w,x.id,y)end)if z then
o(B and w and
string.format("%s is at %d now, and %s at %d.",x.label,A,B.label,z.at)or
string.format("%s is at %d now.",x.label,A))end elseif k==
"hide"then if not a[2]then return r("NAME")end;local x,y=p(s)if not x then
return m(p(q)and
"that tile is hidden already"or y)end;if
t(function(z)return l.hide(z,x.id)end)then
o(x.label.." is hidden. It is back with: desktop show "..v(x.label))end elseif k=="show"then if not a[2]then return
r("NAME|all")end
if#q==0 then return m("no tile is hidden")end;local y=a[2]:lower()=="all"and not a[3]
local x,z=nil,nil
if not y then x,z=p(q)if not x then return
m(p(s)and"that tile is not hidden"or z)end end;if
t(function(A)for C,B in ipairs(y and q or{x})do l.show(A,B.id)end;return
true end)then
o(y and"Every tile is shown."or x.label.." is back.")end elseif k==
"rename"or k=="sign"or k=="set"then
if not a[2]or
k=="set"and not a[3]then return
r(
k=="set"and"NAME COMMAND"or k=="sign"and"NAME [SIGN]"or"NAME [NEW]")end;local A={}
for C,B in ipairs({s,q})do for C,D in ipairs(B)do A[#A+1]=D end end;local x,z=p(A)if not x then return m(z)end
if k=="set"and not x.shortcut then return
m(x.personal and
"what it runs is in ~/.launcher.cfg"or"that is not a shortcut: only its name and sign can change")end
local y=a[z]and
(k=="set"and d.lineArg(b,a,z)or table.concat(a," ",z))or""if x.shortcut and y==""and k~="sign"then
return r(k=="set"and"NAME COMMAND"or
"NAME NEW     (a shortcut needs a name)")end
if
t(function(B)local C=
l.entry(B,x.id)or{}
if k=="rename"then return l.edit(B,x.id,y,C.sign)elseif k==
"sign"then return l.edit(B,x.id,C.name,y)end;return l.edit(B,x.id,C.name,C.sign,y)end)then
if k=="set"then o(x.label.." runs: "..y)elseif k=="sign"then
o(x.label..
(y==""and
" has its own sign again."or" has the sign "..y.."."))else
o(y==""and x.was.." has its own name again."or x.label..
" is "..y.." now.")end end elseif
k=="rm"or k=="del"or k=="delete"or k=="remove"then if not a[2]then return r("NAME")end;local x,z=p(s)if not x then x=p(q)end;if not x then return
m(z)end
local y=t(function(A)return l.remove(A,x.id)end)if y then
o(y.name.." is deleted. It ran: "..y.run)end elseif k=="reset"then local y,A=false,false;for E=2,#a do
if a[E]=="all"then y=true elseif
a[E]=="-y"or a[E]=="--yes"then A=true else return r("[all] [-y]")end end
local B,z=l.read(b)local x=0;for F,E in ipairs(B.tiles)do if E.run then x=x+1 end end
if z then y=true end
if not A then
local E=e.dialog and
e.dialog({title="Reset Desktop",style="warn",message="Every tile goes back to the place, the name and the sign it came with, and the hidden ones come back."..
(
z and
"\n"..z or x>0 and
(
y and"\nYour shortcuts ("..x..") are deleted."or"\nYour shortcuts ("..x..") stay.")or""),buttons={"Cancel","Reset"},default=1,escIndex=1})
if E~=2 then c("Nothing is changed.",n.dim)return end end;local C,D=l.reset(b,not y)if not C then return m(D)end;f(b)
o("The Desktop is as it came"..
(
x>0 and not y and", with your shortcuts."or"."))elseif k=="default"then if not d.adminOnly(b,c)then return end
local x=a[2]=="clear"if a[2]and not x then return r("[clear]")end;local z,y=l.read(b)if
not x and y then return m(y)end
local A,B=l.publish(b,not x and z or nil)if not A then return m(B)end;f(b)
o(
x and"Everybody starts with the Desktop TOS came with again."or
"Your Desktop is what everybody starts with who has not arranged one ("..l.SYSTEM..").")else m("'desktop' has no '"..a[1].."'")
h(c,n)end end;local i={"deskmodel","desktiles","textcol"}
return
function(a,b,c,d,k,e)local l={}
for k,o in ipairs(i)do l[o]=package.loaded[
"shell.panels."..o]end
if a.isCLI and a.roomForProgram then a.roomForProgram()end;local m,n=pcall(j,a,b,c,d,e or{})
for k,o in ipairs(i)do if not l[o]then package.loaded["shell.panels."..o]=
nil end end;if not m then error(n,0)end end