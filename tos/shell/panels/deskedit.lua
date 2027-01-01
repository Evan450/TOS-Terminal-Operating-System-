local V,al,W,am,ab="Cancel","Delete","desk.key.cancel","desk.save","desktop"
local O=require("shell.panels.desktop")local an=require("shell.panels.dialogs")
local P=require("shell.panels.helpers")local M=require("shell.panels.deskmodel")
local U=require("shell.panels.textcol")local ac=require("shell.panels.ui")local Q={}
local function L(b,a,...)
local d,c=pcall(require,"kernel.i18n")if d and c and c.t then return c.t(b,a,...)end
return
select("#",...)>0 and string.format(a,...)or a end
local function X(a,b,c,d)a.lastOut={c,d or a.T.highlight}a.outLines=nil
a._deskSaid=a.lastOut;if b and b.type==ab then b.flash=c end end;local function T(b,c,a)a=tostring(a)
X(b,c,a:sub(1,1):upper()..a:sub(2),b.T.error)return 3 end
local function R(a,b,c,d)X(a,b,c..
"  \194\183  desktop "..d)return 3 end;local function ad(a)if a._overMenu and a.drawAll then a.drawAll()end
a._overMenu=nil end;local function Z(a,b)ad(a)return
require("shell.panels.form").ask(a,b)end;local function ae(a,b)ad(a)return
an.dialog(a,b)end
local function S(b,a,c)if not a then return end;if a.type==ab then
O.refresh(b,a)else
require("shell.panels.home").refresh(b,a)end;if c then O.select(a,c)end end;local function ao(a,b)
for d,c in ipairs(a and a.apps or{})do if c.id==b then return c.at end end end
local function af(b,c,a,d)
b.lastOut,b.outLines=nil,nil;c.carry={id=a.id,name=a.label,from=a.at,to=d or a.at}return 3 end
local function Y(b,a)local c=b.apps;if a.list then return#c end
local d=#c>0 and c[#c].at or 0;return
math.min(M.PLACES,(math.ceil(d/a.per)+1)*a.per)end
local function ap(a,b)local e,f,d=a.carry,a.apps,{}
if b.list then for c,g in ipairs(f)do d[c]=g end
table.insert(d,e.to,table.remove(d,e.from))else for g,c in ipairs(f)do d[c.at]=c end
d[e.to],d[e.from]=d[e.from],d[e.to]end;return d end
function Q.drawField(b,c,a)local f,f,d=O.page(c,a.per)local e=ap(c,a)
for g=1,a.per do local h=d+g;local i=e[h]
if i then
O.drawOne(b,a,g,i,
h==c.carry.to,h==c.carry.to)elseif not a.list and h<=M.PLACES then local j=ac.tileRect(a.g,g)
b.D.set(j.x+math.floor(
j.w/2)- (h>9 and 1 or 0),j.y+math.floor(
j.h/2),tostring(h),b.T.dim or b.T.fg,b.T.bg)end end end
function Q.legend(a,b)local e,f=b.carry," \194\183 "
local i=require("shell.keys").quitHint(a.who)local g=f..
L("desk.key.put","Enter Drop it")..f..i.." "..L(W,V)local d=" "..
L("desk.moving","Moving %s to %d",e.name,e.to)local h=U.cells(d..g)-
(a.W-1)if h>0 then
d=" "..
L("desk.moving","Moving %s to %d",U.slice(e.name,1,math.max(3,
U.cells(e.name)-h)),e.to)end;d=d..g
for j,c in
ipairs({L("desk.key.arrows","Arrows Move"),L("desk.key.page","PgDn Page"),L("desk.key.digit","1-9 Place")})do if U.cells(d..f..c)>a.W-1 then break end;d=d..f..c end;return d end
local function ag(b,a)local d=a.carry;a.carry=nil;if d.to==d.from then return 3 end
local f=O.shape(b,a)
local h,e,g=M.change(b,function(c)return M.move(c,a.base,f,d.id,d.to)end)if not h then S(b,a,d.id)return T(b,a,e)end;S(b,a,d.id)
return
R(b,a,g and f and
L("desk.swapped","%s and %s changed places",d.name,g.label)or
L("desk.moved","%s is at %d now",d.name,e),"move "..
P.quoteWord(d.name).." "..e)end;local function ah(a,b,c)local d=a.carry
d.to=math.max(1,math.min(Y(a,b),d.to+c*b.per))end
function Q.key(d,b,c,a)
local h,g=b.carry,O.field(d,b)
local i=({[203]=-1,[205]=1,[200]=-g.cols,[208]=g.cols,[201]=-g.per,[209]=g.per})[a]local e
if a==28 or c==32 or a==64 then return ag(d,b)elseif i then e=h.to+i;local f=Y(b,g)if
e<1 or e>f then
e=(g.list or a==201 or a==209)and
math.max(1,math.min(f,e))or h.to end elseif a==199 then e=1 elseif a==207 then e=
g.list and#b.apps or b.apps[#b.apps].at elseif
c and c>=49 and c<=57 or a and a>=2 and a<=10 then
local j,j,f=O.page(b,g.per)
e=math.min(f+
(c and c>=49 and c<=57 and c-48 or a-1),Y(b,g))elseif require("shell.keys").isQuit(c,a,false,d.who)then b.carry=nil
return 3 end;if not e or e==h.to then return 0 end;h.to=e;return 3 end
local function ai(c,b,a)local d=O.field(c,b)local g=O.slotAt(d,a.x,a.y)
local j,j,h=O.page(b,d.per)local e=b.type~=ab and c._homeBand;local i=
e and a.y==e.row and(a.x==e.prev and-
1 or a.x==e.next and 1)or nil;local f=g and
h+g;if f and f>Y(b,d)then f=nil end;return f,i,d end
local function aq(b,a,c)local e,h,j=ai(b,a,c)local g,i=a.carry,b._drag
if not g then if
not(i and e)or e==i.place then return 0 end;local d=a.apps[a.sel]if not
(d and d.id==i.id)then return 0 end;return af(b,a,d,e)end
if h~=g.mark then g.mark=h;if h then ah(a,j,h)return 3 end end;if not e or e==g.to then return 0 end;g.to=e;return 3 end
local function ar(b,a,c)local d,e,g=ai(b,a,c)
if e and not b._drag then ah(a,g,e)return 3 end;if not d then a.carry=nil;return 3 end;a.carry.to=d;return ag(b,a)end
local function _(a,b,c,d)a.ctxItems,a.ctxSel,a.ctxOpen=b,1,true
a.ctxX,a.ctxY=math.max(1,c),math.max(2,d)a.menuOpen,a.menuFocused=nil,false end
local function aj(d,c,a,b)
a[#a+1]={label="New Shortcut",key="F7",action="desk:new".. (b and":"..b or""),cmd="desktop add NAME COMMAND"}
a[#a+1]={label="From Last Command",action="desk:last".. (b and":"..b or""),cmd="desktop last"}if c.hidden and#c.hidden>0 then
a[#a+1]={label="Hidden Tiles ("..#c.hidden..")",action="desk:hidden",cmd="desktop show NAME"}end
a[#a+1]={label="Reset Desktop",action="desk:reset",cmd="desktop reset"}return a end
local function as(b,a,c)local d=a.apps[a.sel]
if not d then return Q.run(b,a,"empty",{ev=c})end;local e=P.quoteWord(d.label)
local f={{label="Open",key="Enter",action="desk:open",cmd=d.cmd},{label="Move",key="F6",action="desk:move",cmd=
"desktop move "..e.." "..d.at},{label=d.shortcut and
"Change"or"Name and Sign",action="desk:edit",cmd=d.shortcut and
"desktop set "..e.." COMMAND"or"desktop rename "..e.." NEW"},{label="Hide",key="F8",action="desk:hide:yes",cmd=
"desktop hide "..e}}if d.shortcut then
f[#f+1]={label=al,action="desk:delete",cmd="desktop rm "..e}end;f[#f+1]={sep=true}local g,h
if c then
g,h=c.x,c.y else local i=O.field(b,a)local k,k,j=O.page(a,i.per)
if i.list then
g,h=12,i.top+d.at-j else local l=ac.tileRect(i.g,d.at-j)g,h=l.x+2,l.y+1 end end;_(b,aj(b,a,f),g,h)return 3 end
local function at(b,c,a)a=tonumber(a)or 1;local d=c.hidden or{}if#d==0 then
X(b,c,L("desk.nohidden","No tile is hidden"),b.T.dim)return 3 end;local e,f={},b.H-6;if a==1 and#d>1 then
e[1]={label=
"Show all "..#d,action="desk:show:*",cmd="desktop show all"}end;for g=a,math.min(#d,a+f-1)do
e[#e+1]={label=d[g].label,action=
"desk:show:"..d[g].id,cmd="desktop show "..P.quoteWord(d[g].label)}end;if a+f<=#d then
e[
#e+1]={label="More...",action="desk:hidden:"..a+f}end;_(b,e,6,4)return 3 end
local ak="{File} in the command is asked for when you open it, as edit {File} or ping {Host}."
local function aa(b,a,d,e,c)local f
local h=Z(b,{title=L("desk.new","New Shortcut"),fields={{label=L("desk.name","Name"),value=d,max=M.NAME_MAX},{label=L("desk.command","Command"),value=e,max=M.RUN_MAX},{label=L("desk.sign","Sign"),signs=M.SIGNS,own=M.PLAIN}},note=L("desk.asks",ak),buttons={L(am,"Save"),L(W,V)},check=function(j)
local k,l
if j[1]==""and j[2]~=""then j[1]=M.nameFor(j[2])end
f,k,l=M.change(b,function(m)local n,o,p=M.add(m,j[1],j[3],j[2])
if n and c and a then
local q,r=M.move(m,a.base,O.shape(b,a),n.id,c)if not q then return nil,r end end;return n,o,p end)return f,k,l end})if not(h and f)then return 3 end;S(b,a,f.id)local g=ao(a,f.id)local i="add "..
P.quoteWord(f.name).." "..f.run;return
R(b,a,g and
L("desk.made.at","%s is on the Desktop, at %d",f.name,g)or L("desk.made","%s is on the Desktop",f.name),i)end
local function au(b,a)local c=a.apps[a.sel]if not c then return 0 end;local e=c.shortcut
local f={{label=L("desk.name","Name"),value=c.label,max=M.NAME_MAX}}if e then
f[2]={label=L("desk.command","Command"),value=c.cmd,max=M.RUN_MAX}end;local h=#f+1
f[h]={label=L("desk.sign","Sign"),signs=M.SIGNS,own=
e and M.PLAIN or c.sign0,value=c.glyph~=c.sign0 and c.glyph or""}local i=L(W,V)
local j,k=Z(b,{title=e and L("desk.change","Change Shortcut")or
L("desk.names","Name and Sign"),fields=f,note=
e and L("desk.asks",ak)or c.personal and
L("desk.personal","What it runs is in ~/.launcher.cfg. Empty is its own name again.")or L("desk.own","Empty is its own again: %s %s",c.sign0,c.was),buttons=
e and{L(am,"Save"),L("desk.delete",al),i}or
{L(am,"Save"),i},check=function(m)
local n=not e and m[1]==c.was and""or m[1]return
M.change(b,function(o)return M.edit(o,c.id,n,m[h],e and m[2]or nil)end)end})if not j then return 3 end;if k==2 then return Q.run(b,a,"delete")end
S(b,a,c.id)local d=a.apps[a.sel]
local l,g=P.quoteWord(c.label),P.quoteWord(d.label)
if d.label~=c.label then
return R(b,a,L("desk.renamed","%s is %s now",c.label,d.label),"rename "..
l.." "..g)elseif d.cmd~=c.cmd then return
R(b,a,L("desk.runs","%s runs %s",d.label,d.cmd),"set "..g.." "..d.cmd)elseif d.glyph~=c.glyph then
return R(b,a,L("desk.signed","%s has the sign %s",d.label,d.glyph),
"sign "..g.." "..d.glyph)end;return 3 end
function Q.fill(b,c,a)local d=M.questions(a)if#d==0 then return a end;local e={}for h,i in ipairs(d)do
e[h]={label=i,max=M.RUN_MAX}end
local f=Z(b,{title=c,fields=e,note=a,buttons={L("desk.run","Run"),L(W,V)},check=function(h)for j,k in ipairs(d)do
if not
h[j]:find("%S")then return nil,L("desk.needs","%s is needed",k),j end end;return true end})if not f then return nil end;local g={}for h,i in ipairs(d)do g[i]=f[h]end;return
M.fill(a,g,P.quoteWord)end;local N={}Q.verbs=N;function N.menu(a,b,d,c)return as(a,b,c.ev)end
function N.empty(a,b,c,d)
local e=d.ev or{x=4,y=4}_(a,aj(a,b,{},tonumber(c)),e.x,e.y)return 3 end;function N.open(b,a,d,c)return O.openTile(b,a,a.sel,c)end;function N.move(b,a)
local c=a.apps[a.sel]return c and af(b,a,c)or 0 end;function N.key(b,c,d,a)return
Q.key(b,c,a.ch,a.co)end
function N.drag(a,b,d,c)return aq(a,b,c.ev)end;function N.drop(a,b,d,c)return ar(a,b,c.ev)end;N.edit=au
function N.hide(a,b,c)
local d=b.apps[b.sel]if not d then return 0 end
if d.shortcut and not c then
local g=ae(a,{title=d.label,message=L("desk.hideordelete","This is a shortcut of yours. It runs: %s",d.cmd),style="general",buttons={L(W,V),L("desk.hide","Hide"),L("desk.delete",al)},default=2,escIndex=1})if g==3 then return N.delete(a,b)elseif g~=2 then return 3 end end
local e,f=M.change(a,function(g)return M.hide(g,d.id)end)if not e then return T(a,b,f)end;S(a,b)return
R(a,b,L("desk.hidden","%s is hidden. To have it back: F3, Hidden Tiles",d.label),
"show "..P.quoteWord(d.label))end
function N.delete(b,a)local d=a.apps[a.sel]if not d then return 0 end;local c,e=M.change(b,function(f)
return M.remove(f,d.id)end)if
not c then return T(b,a,e)end;S(b,a)return
R(b,a,L("desk.deleted","%s is deleted. It ran: %s",c.name,c.run),
"rm "..P.quoteWord(c.name))end;function N.hidden(a,b,c)return at(a,b,c)end
function N.show(b,a,c)local d,e
if c=="*"then
d,e=M.change(b,function(g)for i,h in
ipairs(a.hidden or{})do M.show(g,h.id)end;return true end)else
d,e=M.change(b,function(g)return M.show(g,c)end)end;if not d then return T(b,a,e)end;S(b,a,c)if c=="*"then return
R(b,a,L("desk.allshown","Every tile is shown"),"show all")end
local f=a.apps[a.sel]return
R(b,a,L("desk.shown","%s is back, at %d",f.label,f.at),"show "..P.quoteWord(f.label))end
function N.new(a,b,c)
local d=(a.cmdline or""):match("^%s*(.-)%s*$")return
aa(a,b,d~=""and M.nameFor(d)or"",d,tonumber(c))end
function N.last(a,b,c)local d=M.lastCommand(a.cmdHistory)if not d then
X(a,b,L("desk.nolast","Nothing was typed at the prompt yet"),a.T.dim)return 3 end;return
aa(a,b,M.nameFor(d),d,tonumber(c))end
function N.file(a,b)local d,c=P.selPath(a)if not d or not c or c.name==".."then return
T(a,b,"select a file or a folder first")end
return aa(a,b,U.slice(c.name,1,M.NAME_MAX),
"open "..M.word(d,P.quoteWord))end
function N.reset(a,b)local h,d=M.read(a)local c=0
for m,l in ipairs(h.tiles)do if l.run then c=c+1 end end;local e,i=L(W,V),L("desk.reset.all","Everything")
local f=ae(a,{title=L("desk.reset","Reset Desktop"),style="warn",message=
L("desk.reset.ask","Every tile goes back to the place, the name and the sign it came with, and the hidden ones come back.")..
(c>0 and not d and
"\n"..L("desk.reset.mine","Your shortcuts (%d) can stay.",c)or""),buttons=

c>0 and not d and{e,L("desk.reset.keep","Keep shortcuts"),i}or{e,L("desk.reset.yes","Reset")},default=1,escIndex=1})if f==1 then return 3 end;local g=c>0 and not d and f==2
local j,k=M.reset(a,g)if not j then return T(a,b,k)end;S(a,b)
return R(a,b,L("desk.reset.done","The Desktop is as it came"),
g and"reset"or"reset all")end;function N.files(b,a)
require("shell.panels.home").setView(b,"files",a.type~=ab and a or nil)return 3 end;function Q.run(a,b,c,d)
local g,e=c:match("^(%a+):?(.*)$")local f=N[g]if not f then return 0 end
return f(a,b,e~=""and e or nil,d or{})end;return Q