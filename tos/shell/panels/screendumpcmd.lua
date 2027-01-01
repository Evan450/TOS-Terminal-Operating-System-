
return
function(a,d,c,b,e)local n,o,m,j=a.K,a.F,a.D,a.T;if not m or not m.dump then
b("Screen capture isn't available on this seat.",j.error)return end;local q,h=pcall(m.dump)if
not q or type(h)~="table"or not h.lines then
b("Screen capture failed.",j.error)return end;local l=
(c and c[1])and e(c[1])or
e("screen-"..math.floor(n.uptime())..".txt")local r=(
d.sessionOf(a)or{}).user or"?"
local p=string.format("TOS screendump — seat %s · user %s · %dx%d · uptime %ds · read from the %s",tostring(
a.displayIdx or"?"),r,h.w or 0,h.h or 0,math.floor(n.uptime()),tostring(h.source or
"?"))local f=string.char(10)
local g=p..f..string.rep("-",#p)..f..
table.concat(h.lines,f)..f
if h.bg then
g=g..f.."--- background colour runs, per row ---"..f
for v=1,(h.h or 0)do local w=h.bg[v]
if w then local x={}for z,y in ipairs(w)do
x[#x+1]=string.format("%d-%d:%s",y.from,y.to,y.c and
string.format("%06X",y.c)or"nil")end
g=g..
string.format("row %2d  %s",v,table.concat(x,"  "))..f end end;local u=a.T or{}
g=g..
f..
"theme: bg="..
string.format("%06X",u.bg or 0).."  statusbar_bg="..
string.format("%06X",
u.statusbar_bg or 0).."  menubar_bg="..
string.format("%06X",u.menubar_bg or u.bar_bg or 0)..f end;local k=function(u)
return u and string.format("%06X",u)or"nil"end;g=g..f..
"--- cache vs glass ---"..f
if h.disagree and#
h.disagree>0 then
g=g.."THE SHADOW DISAGREES WITH THE SCREEN on "..
#h.disagree.." row(s)."..f
for v,u in ipairs(h.disagree)do
g=g..
string.format("  row %2d col %2d  glass=%s  shadow believes=%s",u.row,u.col,k(u.glass),k(u.shadow))..f;local w=h.pageBg and h.pageBg[u.row]
if w then local x={}for v,y in ipairs(w)do
x[#x+1]=string.format("%d-%d:%s",y.from,y.to,k(y.c))end
g=g.."    off-screen page holds: "..
table.concat(x,"  ")..f end end elseif h.shadowBg then
g=g.."none — the shadow matches the glass everywhere."..f else
g=g.."(no shadow active on this seat)"..f end;local i=h.state
if i then
g=g..
f..
"--- display machinery ---"..
f..
"  shadow="..
tostring(i.shadow)..
"  colour cache: fg="..
k(i.lastFg)..
" bg="..

k(i.lastBg)..
f..
"  backbuffer="..
tostring(i.backbuffer)..
"  broken="..
tostring(i.backBroken)..
"  frameDepth="..

tostring(i.frameDepth)..
"  pageStale="..
tostring(i.pageStale)..
f.."  writerGen="..
tostring(i.writerGen).."  mine="..

tostring(i.myWriterGen).."  lastWriterIsMe="..tostring(i.lastWriterIsMe)..f end;local s,t=o.writeFile(l,g,d.sessionOf(a))
if s then
b("Screen captured -> "..l.."  ("..
(h.h or 0).." rows)",
j.success or j.fg)
b("Attach it to a bug report, or 'cat' it to read it back.",j.dim)else
b("Could not write "..l..": "..
(o.isDirectory(l)and"it is a folder"or tostring(t)),j.error)end end