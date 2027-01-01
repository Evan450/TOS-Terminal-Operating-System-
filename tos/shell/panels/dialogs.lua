local D,A,w="Message","key_down","number"
local H,t=pcall(require,"kernel.ustr")
t=type(t)=="table"and t or
{width=function(a)return#a end,fit=function(a,b)return a:sub(1,b)end}local s=require("shell.panels.textcol")local r={}
local function u(a,b)if
a and a>=32 and a<127 then return false end
local d,c=pcall(require,"shell.keys")if d and c and c.is then return c.is("quit",a,b)end;return
a==17 or b==1 end;local E=5;local y
local function v()
if coroutine.isyieldable and coroutine.isyieldable()then
local a=package.loaded["kernel.process"]if a and a.promptWait then return a.promptWait()end;return
coroutine.yield()end;y=y or require("computer")return y.pullSignal(E)end
local function x(a)if not a.unattended then return false end;a.unattended="asked"return true end
function r.scrollTail(b,a)a=math.max(0,math.floor(a or 0))
local c=s.cells(b)if c<=a then return b end;return s.slice(b,c-a+1,c)end
function r.fitPrompt(a,b)a=tostring(a or"")
local c=math.max(12,math.floor(b or 80)-10)local d=s.cells(a)if d<=c then return a end;local e=math.min(16,c-8)
local f=c-e-3
return s.slice(a,1,f).."..."..s.slice(a,d-e+1,d)end
function r.promptInput(a,b,d,c)local h,f,g=a.D,a.T,a.W;local i=a.OUT_ROW;if x(a)then return nil end
b=r.fitPrompt(b,g)local e=""
while true do h.fill(1,i,g,1," ",f.fg,f.bg)local m=
c and string.rep("*",#e)or e
local n=r.scrollTail(m,g-s.cells(b)-1)
h.set(1,i,s.slice(b..n.."_",1,g),f.title,f.bg)local l,H,j,k=v()
if l==A then
if k==28 then return e elseif u(j,k)then return nil elseif k==14 then
e=e:sub(1,s.prevCol(e,#e+1)-1)elseif s.typed(j)and(j<127 or not c)and
s.cells(e)< (d or 64)then e=e..s.typed(j)end elseif l=="clipboard"and type(j)=="string"and not c then e=s.slice(
e..j:gsub("\n",""),1,d or 64)end end end
function r.wrapText(b,a)a=math.max(1,math.floor(a or 40))local c={}
for d in(
tostring(b).."\n"):gmatch("(.-)\n")do
if d==""then c[#c+1]=""else
local e=""
for f in d:gmatch("%S+")do
while s.cells(f)>a do if e~=""then c[#c+1]=e;e=""end
c[#c+1]=s.slice(f,1,a)f=f:sub(s.colOf(f,a+1))end;if e==""then e=f elseif s.cells(e)+1+s.cells(f)<=a then e=e.." "..f else c[#c+
1]=e;e=f end end;if e~=""then c[#c+1]=e end end end;if#c==0 then c[1]=""end;return c end
function r.layoutButtons(a)local c,d,b={},{},1
for e,f in ipairs(a)do if e>1 then c[#c+1]="   "b=b+3 end;local g="[ "..
f.." ]"c[#c+1]=g;local h=t.width(g)
d[e]={s=b,e=b+h-1,text=g}b=b+h end;return table.concat(c),d, (b-1)end
function r.boxRect(a,b,c,d)local e=math.min(a,math.max(1,c)+4)local f=math.min(b,
math.max(1,d)+2)
local g=math.max(1,math.floor((a-e)/2)+1)
local h=math.max(1,math.floor((b-f)/2)+1)return{x=g,y=h,w=e,h=f}end
local B={info={frame="title",title="title"},install={frame="title",title="title"},warn={frame="warning",title="warning"},danger={frame="error",title="error"},error={frame="error",title="error"},general={frame="border",title="fg"},plain={frame="border",title="fg"}}
local C={info="Information",install="Install",warn="Warning",danger="Warning",error="Error",general=D,plain=D}
function r.frame(a,c,b,d,e,f)local i,h,n,q=a.D,a.T,a.W,a.H;local o=B[c]or B.general;local m=
h[o.frame]or h.border or h.fg;local I=h[o.title]or h.fg
b=b or""
local k=(b~="")and("╡ "..b.." ╞")or nil;local p=k and t.width(k)or 0
local g=r.boxRect(n,q,math.max(d,p-2),e)local l=g.w-2;local j=h.panel_bg or h.bg
if f~=false and g.x+g.w<=n then
local J=0x1A1A1A
i.set(g.x+1,g.y+g.h,string.rep(" ",g.w),J,J)for K=1,g.h do i.set(g.x+g.w,g.y+K," ",J,J)end end
i.set(g.x,g.y,"╔"..string.rep("═",l).."╗",m,j)for J=1,g.h-2 do
i.set(g.x,g.y+J,"║"..string.rep(" ",l).."║",m,j)end
i.set(g.x,g.y+g.h-1,"╚"..
string.rep("═",l).."╝",m,j)if k then local J=math.max(0,math.floor((l-p)/2))i.set(
g.x+1+J,g.y,k,I,j)end
return g,j end
function r.buttonRow(a,b,c,d,e,f)local j,g=a.D,a.T;local H,k,l=r.layoutButtons(e)
local h=b.x+1+math.max(0,math.floor(
(b.w-2-l)/2))local i={}
for n,m in ipairs(k)do local o=(n==f)
local p=o and(g.selected_fg or d)or g.fg
local q=o and(g.selected_bg or g.highlight)or d;j.set(h+m.s-1,c,m.text,p,q)
i[n]={x1=h+m.s-1,x2=h+m.e-1,y=c,label=e[n]}end;return i end
local function F(a,d,e,b,c,f,g)local H,H,i=r.layoutButtons(c)for H,k in ipairs(b)do
i=math.max(i,t.width(k))end;local h,j=r.frame(a,d,e,i,#b+2,g)
for k,m in ipairs(b)do a.D.set(
h.x+2,h.y+k,t.fit(m,h.w-4),a.T.fg,j)end;return r.buttonRow(a,h,h.y+#b+2,j,c,f)end
function r.inFrame(a,b,...)local c=a.D
local e=c and c.beginFrame and c.beginFrame()if not e then return b(a,...)end;local f,d=pcall(b,a,...)c.endFrame()if
not f then error(d,0)end;return d end;local function z(a,...)return r.inFrame(a,F,...)end
r.pullSignal,r.isQuit,r.nobodyThere=v,u,x
local function G(c,d,e,f,b,a,i,g,h)local j={}for m,n in ipairs(b)do local l=n:sub(1,1):lower()if l~=""and not j[l]then
j[l]=m end end
local k=z(c,d,e,f,b,a,g)
while true do local o=a;local n,H,l,m=v()if h and h()then return nil end
if n==A then
if m==28 then return a elseif u(l,m)then return i elseif m==203 then a=
(a>1)and(a-1)or#b elseif m==205 or m==15 then
a=(a<#b)and(a+1)or 1 elseif l and l>=32 and l<127 then
local p=j[string.char(l):lower()]if p then return p end end elseif n=="touch"and type(l)==w and type(m)==w then
for q,p in ipairs(k)do if
m==p.y and l>=p.x1 and l<=p.x2 then return q end end end;if a~=o then k=z(c,d,e,f,b,a,g)end end end
function r.confirmTyped(c,d,b,a)a=a or{}if x(c)then return false end
local h=a.style or a.severity or"danger"local l=a.title or C[h]or"Confirm"
local g={a.no or"Cancel",a.yes or"Confirm"}
local m=r.wrapText(a.message or d or"",math.max(16,(c.W or 50)-8))local e,f="",1;local i=math.max(#b+8,16)
local function j()local n={}
for H,o in ipairs(m)do n[#n+1]=o end;n[#n+1]=""n[#n+1]='Type  '..b..'  to confirm:'n[
#n+1]="  "..e.."_"
n[#n+1]=(e==b)and
("  the word matches - choose "..g[2])or
("  ("..g[2].." stays inert until it matches)")return z(c,h,l,n,g,f,a.shadow)end;local k=j()
while true do local I,J=f,e;local q=(e==b)local p,H,n,o=v()
if p==A then
if u(n,o)then
if a.redraw then a.redraw()end;return false elseif o==28 then
if f==1 then if a.redraw then a.redraw()end;return false elseif q then if a.redraw then
a.redraw()end;return true end elseif o==203 then f=(f>1)and(f-1)or#g elseif o==205 or o==15 then f=
(f<#g)and(f+1)or 1 elseif o==14 then if#e>0 then e=e:sub(1,-2)end elseif
n and n>=32 and n<127 and#e<i then e=e..string.char(n)end elseif p=="touch"and type(n)==w and type(o)==w then
for L,K in ipairs(k)do
if
o==K.y and n>=K.x1 and n<=K.x2 then
if L==1 then if a.redraw then a.redraw()end;return
false elseif q then if a.redraw then a.redraw()end;return true else f=2 end end end elseif p=="clipboard"and type(n)=="string"then
e=(e..n:gsub("\n","")):sub(1,i)end;if f~=I or e~=J then k=j()end end end
function r.progressLines(c,a,b)
if type(c)~=w or type(a)~=w or a<1 then return{}end;b=math.max(10,math.min(b or 30,40))
local e=math.max(0,math.min(c,a))local d=math.floor((e/a)*b+0.5)return
{"",string.format("%d of %d   [%s%s]",c,a,string.rep("#",d),string.rep("-",
b-d))}end
function r.dialog(b,a)a=a or{}local d=a.style or a.severity or"general"local g=
a.title or C[d]or D;local e=a.buttons or{"OK"}
local c=r.wrapText(
a.message or a.body or"",math.max(16,(b.W or 50)-8))
if a.progress then for H,j in
ipairs(r.progressLines(a.progress.index,a.progress.total,(b.W or 50)-16))do c[#c+1]=j end end;local h=a.default or 1;local f=a.escIndex or#e;if x(b)then return f end
local i=G(b,d,g,c,e,h,f,a.shadow,a.closeIf)if a.redraw and a.redraw~=false then a.redraw()end
return i end
function r.alert(b,c,a)a=a or{}
r.dialog(b,{style=a.style or a.severity or"info",title=a.title,message=a.message or c,buttons={a.ok or
"OK"},default=1,escIndex=1,shadow=a.shadow,redraw=a.redraw})return true end
function r.confirm(b,c,a)a=a or{}
local d=r.dialog(b,{style=a.style or a.severity or"danger",title=a.title,message=a.message or c,buttons={
a.no or"No",a.yes or"Yes"},default=(a.default=="yes")and 2 or 1,escIndex=1,progress=a.progress,shadow=a.shadow,redraw=a.redraw})return d==2 end
function r.mayLeave(a)local c,b={},{}
for H,e in ipairs(a.tabs or{})do
if e.type=="edit"and e.modified then c[#c+1]=tostring(
e.label or"new file")end;if e.type=="program"and e.pid then
b[#b+1]=tostring(e.prog or e.label)end end;if not(c[1]or b[1])then return true end;local d=""
if c[1]then d="Not saved: "..
table.concat(c,", ").."\n"end;if b[1]then
d=d.."Still open: "..table.concat(b,", ").."\n"end
return
r.confirm(a,d..
(b[1]and
"Leaving closes "..
(b[2]and"them"or"it")..". What is not saved is lost."or"Leaving now loses what you changed."),{title=
c[1]and"Unsaved changes"or"Still open",yes="Leave",no="Stay"})end
function r.promptSearch(a,b)local f,d,e,g=a.D,a.T,a.W,a.H;local c=b or""
while true do
f.fill(1,g,e,1," ",d.fg,d.bg)local j=r.scrollTail(c,e-7)
f.set(1,g,s.slice("Find: "..j.."_",1,e),d.title,d.bg)local k,H,h,i=v()
if k==A then
if i==28 then return#c>0 and c or nil elseif u(h,i)then return b,true elseif i==14 then c=c:sub(1,s.prevCol(c,
#c+1)-1)elseif s.typed(h)then
c=c..s.typed(h)end end end end;return r