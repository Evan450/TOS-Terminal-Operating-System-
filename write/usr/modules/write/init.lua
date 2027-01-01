local ab,ac,ad,U,ae=".center",".tos-tmp","[^/]+$","scroll","string"
local R=require("component")local V=require("computer")local I=require("write.doc")
local S=require("printerfmt")local af,J=pcall(require,"printer")if not af then J=nil end
local function ag(a,b,c)local o=R.list and
R.list("gpu")()if not o then a("No GPU found.",0xFF0000)
return nil end;local p,d=pcall(R.proxy,o)if not p or not d then
a("Cannot open the GPU.",0xFF0000)return nil end;local k,j=d.getResolution()
if not k or not
j then a("Cannot detect screen size.",0xFF0000)return nil end;if k<b or j<c then
a(string.format("Screen too small: need %dx%d, have %dx%d.",b,c,k,j),0xFF6600)return nil end
local q,m=pcall(d.getDepth)
local f=(q and type(m)=="number")and(m<=1 and 1 or
(m<=4 and 2 or 3))or 1
local n=(f==1)and
{fg=0xFFFFFF,dim=0xFFFFFF,border=0xFFFFFF,title=0xFFFFFF,hi=0xFFFFFF,warn=0xFFFFFF,bg=0x000000,sel=0xFFFFFF}or
{fg=0xFFFFFF,dim=0xAAAAAA,bg=0x000000,border=f==2 and
0x55FFFF or 0x00FFFF,title=f==2 and 0xFFFF55 or 0xFFFF00,hi=
f==2 and 0x55FF55 or 0x00FF00,warn=f==2 and 0xFF5555 or 0xFF4040,sel=f==2 and 0x336699 or 0x2A4A6A}local e={W=k,H=j,tier=f,T=n,gpu=d}local g,l,h,i=nil,{},0xFFFFFF,0x000000
function e.set(t,r,u,v,w)
h,i=v or h,w or i;if g then local s=g[r]if not s then s={}g[r]=s end;local x=#s
s[x+1],s[x+2],s[x+3],s[x+4]=t,u,h,i;return end;l[r]=nil
pcall(d.setForeground,h)pcall(d.setBackground,i)pcall(d.set,t,r,u)end
function e.fill(t,r,u,s,v,w,x)if g then local y=(v or" "):rep(u)
for z=r,r+s-1 do e.set(t,z,y,w,x)end;return end;h,i=w or h,x or i;for y=r,r+s-1 do
l[y]=nil end;pcall(d.setForeground,h)
pcall(d.setBackground,i)pcall(d.fill,t,r,u,s,v or" ")end
function e.show(r)g={}local u,v=pcall(r)local w,s,t=g,nil,nil;g=nil;if not u then error(v,0)end
for x=1,j do
local y=w[x]local z=y and table.concat(y,"\1")
if z and l[x]~=z then l[x]=z
for A=1,#y,4 do
if y[
A+2]~=s then s=y[A+2]pcall(d.setForeground,s)end
if y[A+3]~=t then t=y[A+3]pcall(d.setBackground,t)end;pcall(d.set,y[A],x,y[A+1])end end end end;function e.forget()l={}end
function e.clear()e.fill(1,1,k,j," ",n.fg,n.bg)end;return e end;local H,K=I.len,I.sub
local function L(a,b)a=tostring(a or"")local c=H(a)if c>b then return
K(a,1,math.max(1,b-1)).."…"end;return a..
string.rep(" ",b-c)end;local function W(a,b)local c=H(a)
return c>b and"…"..K(a,c-b+2)or a end
local G={F1=59,F2=60,F3=61,F4=62,F5=63,F6=64,F7=65,F10=68,ESC=1,ENTER=28,BACK=14,DEL=211,TAB=15,UP=200,DOWN=208,LEFT=203,RIGHT=205,PGUP=201,PGDN=209,HOME=199,END=207}local X=17;local M
do local a,b=pcall(require,"shell.keys")M=a and b or nil end
local function T(b,a)if M and M.is then return M.is("quit",b,a)end;return a==G.F10 or b==X or
a==G.ESC end;local function Y()
if M and M.label then local a=M.label("quit")if a~=""then return a end end;return"F10"end
local function O()
while true do
local a={V.pullSignal()}if a[1]=="key_down"then return"key",a[3],a[4]end;if
a[1]=="interrupted"then return"key",X,nil end;if
a[1]=="clipboard"and type(a[3])==ae then return"paste",a[3]end;if a[1]=="touch"then
return"touch",a[3],a[4]end;if a[1]==U then return U,a[5]end;if a[1]=="tos_focus"then return
"focus"end end end
local function N()return fs and fs.readFile and fs.writeFile end;local P=64*1024;local function Z(a)return
fs and fs.resolve and fs.resolve(a)or a end
local function ah(a)if not N()then return nil,
"no filesystem access"end
if not fs.exists(a)then return nil,nil end;local c,b,d=pcall(fs.readFile,a)if not c or not b then return nil,
tostring(b or d or"cannot read")end
if#b>P then return nil,string.format("%d bytes; the limit is %d",
#b,P)end;return b end
local function Q(b,a)local e,c,f=pcall(fs.writeFile,b,a)if not e then return false,
tostring(c or"write failed")end
if c==false or c==nil then return false,
(tostring(
f or"the write was refused"):gsub("^Write failed: ",""))end;local d=
fs.size and fs.exists(b)and tonumber((fs.size(b)))or#a
if d<#a then return false,string.format("the disk holds only %d of its %d bytes",d,
#a)end;return true end
local function _(a,b)local e,c=pcall(fs.readFile,a)local f,d=Q(a,b)if f then return true end
if
e and
type(c)==ae and fs.readFile(a)~=c and not Q(a,c)then d=d.."; the old file is damaged"end;return false,d end
local function ai(a,b)if not N()then return false,"no filesystem access"end;if
not fs.exists(a)then local e,f=Q(a,b)
if not e and fs.exists(a)then pcall(fs.remove,a)end;return e,f end
local c=fs.spaceFree and
tonumber((fs.spaceFree(a)))or nil
if fs.spaceTotal and
(tonumber((fs.spaceTotal(a)))or 0)<=0 then c=nil end
if c==nil or c>=#b+1024 then local e=a..ac;local f,h=Q(e,b)local g=fs.exists(e)
if
f and g then pcall(fs.remove,a)if fs.exists(a)then pcall(fs.remove,e)return false,
"the old file could not be replaced"end
local i,j,k=pcall(fs.rename,e,a)if i and j then return true end;return false,
"it was written as "..e.." and could not be renamed: "..
tostring(i and k or j)end;pcall(fs.remove,e)if g or f then
return false,h or"the new copy could not be read back"end;return _(a,b)end
local d=fs.size and tonumber((fs.size(a)))or 0;if c+d<#b then
return false,string.format("not enough room: %d bytes short",#b-c-d)end;return _(a,b)end
local function aa(a,c,b)local g=ag(c,46,12)if not g then return end;local e,j,s=g.T,g.W,g.H;local y,E
if b then
y=tostring(b)else y,E=ah(a)if E then
c("Cannot open "..a..": "..E,0xFF5555)return end end;local aq=(y==nil)local f,ay=I.toBuffer(y or"")local d,h=1,1;local m=1
local z=b~=nil
local i=aq and("New document: "..a)or nil
if b then i="Not saved yet: F2 saves it as "..a end;if aq and not b and N()and fs.exists(a..ac)then
i=
"Not here, but a save of it was cut short: open ".. (a:match(ad)or a)..ac end;local u=false
local n,o=1,0;local v,k,ar;local F,az,A=true,{},0;local as,at,au=S.width,S.MAX_WIDTH,"estimated"
if
J and J.available()then as=J.measurer()at=J.maxWidth()local aK,aJ=J.width("M")if
aJ=="component"then au="printer"end end
local function B()if not F then return end;v=I.parse(f)
k=I.layout(v,{measure=as,maxWidth=at,cache=az})ar=I.stats(v,k)A=#f;for aK,aJ in ipairs(f)do A=A+#aJ end;F=false end;local function p()z=true;F=true end
local function C(aJ)if A+aJ<=P then return true end
pcall(V.beep,440,0.05)
i=string.format("Full: a document holds %d KB. Go on in a second one.",P//1024)return false end;local t,al=3,s-2;local l=al-t+1
local function aA()B()
g.fill(1,1,j,1," ",e.bg,e.border)local aO=a:match(ad)or a
local aM="WRITE  "..aO.. (z and" *"or"")g.set(2,1,aM,e.bg,e.border)local aJ="Title: "..
(v.title or"(untitled)")
if H(aM)+H(aJ)+5 <=j then g.set(j-
H(aJ),1,aJ,e.bg,e.border)end;local aP=I.pageFor(k,d)or 1;local aQ,aN=I.locate(k,d)
local aK=I.cost(k,1)local aL
for aQ,aR in
ipairs({"page %d/%d  line %s/%d  %d words  %d sheet(s), %d black, %d colour  [%s widths]","p%d/%d line %s/%d %dw  %dsh %dbk %dcol [%s]"})do
aL=string.format(aR,aP,#k,aN and tostring(aN)or"-",S.MAX_LINES,ar.words,aK.paper,aK.black,aK.color,au)if H(aL)<=j then break end end;g.set(1,2,L(aL,j),e.dim,e.bg)end;local am=j-5;local an={}
local function aB()g.fill(1,t,j,l," ",e.fg,e.bg)an={}local aL={}
for aN=2,#k do
local aO=k[aN][1]if aO and aO.src then aL[aO.src]=aN end end;local aM=0
for aN=m,d do aM=aM+ (aL[aN]and 2 or 1)end
while aM>l and m<d do aM=aM- (aL[m]and 2 or 1)m=m+1 end;local aJ,aK=t,m
while aJ<=al and f[aK]do
if aL[aK]then
g.set(1,aJ,
string.rep("─",math.max(0,j-12))..string.format(" page %d ",aL[aK]),e.border,e.bg)aJ=aJ+1;if aJ>al then break end end;local aN=f[aK]
local aP=aN:sub(1,1)=="."and aN:sub(1,2)~=".."local aQ=aP and e.title or e.fg;local aO=
(aK==d and h>am)and(h-am)or 0
g.set(1,aJ,string.format("%4d ",aK),e.dim,e.bg)g.set(6,aJ,L(K(aN,aO+1),am),aQ,e.bg)
an[aJ]={aK,aO}if aO>0 then g.set(6,aJ,"…",e.dim,e.bg)end
if aK==d then
local aR=K(aN,h,h)if aR==""then aR=" "end;g.set(6+h-1-aO,aJ,aR,e.bg,e.hi)end;aJ,aK=aJ+1,aK+1 end end;local q=l-1
local function ao(aJ)local aK=# (k[n]or{})
if aJ>0 then if o+q<aK then
o=math.min(o+q,aK-q)elseif n<#k then n,o=n+1,0 end elseif o>0 then o=math.max(0,o-q)elseif
n>1 then n=n-1;o=math.max(0,# (k[n]or{})-q)end end
local function aC()g.fill(1,t,j,l," ",e.fg,e.bg)local aJ=k[n]or{}local aK=string.format("── sheet %d of %d ──",n,
#k)if#aJ>q then
aK=aK..string.format(" lines %d to %d of %d",
o+1,math.min(#aJ,o+q),#aJ)end
g.set(2,t,aK,e.title,e.bg)
for aL=1,q do local aP,aM=t+aL,aJ[o+aL]if not aM then break end;local aN=aM.text;local aO=j-4;if
aM.align=="center"then
aN=string.rep(" ",math.max(0,(aO-H(aN))//2))..aN end
g.set(3,aP,L(aN,aO),aM.color and e.warn or e.fg,e.bg)end;if#aJ==0 then
g.set(3,t+1,"(this sheet is empty)",e.dim,e.bg)end end
local function aD()
if i then g.set(1,s-1,L(i,j),e.hi,e.bg)else local aK=v.warnings[1]
if aK then
g.set(1,s-1,L(string.format("line %d: %s",aK.line,aK.text),j),e.warn,e.bg)else g.fill(1,s-1,j,1," ",e.fg,e.bg)end end;local aJ
for aL,aK in
ipairs(u and
{"F5 edit · PgUp/PgDn sheet · F3 print · ","F5 edit · PgUp/PgDn sheet · "}or
{"F1 help · F2 save · F3 print · F4 title · F5 pages · F6 break · F7 centre · ","F1 help · F2 save · F3 print · F5 pages · ","F1 help · F2 save · F3 print · "})do aJ=aK..Y().." quit"if H(aJ)<=j-2 then break end end;g.fill(1,s,j,1," ",e.bg,e.border)
g.set(2,s,L(aJ,j-2),e.bg,e.border)end;local function w()
g.show(function()B()aA()if u then aC()else aB()end;aD()end)end
local function av(aJ,aK)local aL=tostring(aK or"")
local aM=aL~=""
while true do
g.set(1,s-1,L(aJ.." "..W(aL,j-H(aJ)-2).."_",j),e.title,e.bg)local aN,aO,aP=O()local aQ=aN=="paste"and aO:gsub("[%c]","")or
aN=="key"and I.typed(aO)
if aN=="focus"then
g.forget()w()elseif aN=="key"and aP==G.ENTER then return aL elseif aN=="key"and T(aO,aP)then return nil elseif
aN=="key"and aP==G.BACK then aL=K(aL,1,H(aL)-1)aM=false elseif aQ and aQ~=""then if aM then aL=""
aM=false end;aL=aL..aQ end end end
local function ap(aJ,aK,aL)aK="  ".. (aK or"(Y/N)")if aL then
local aM=math.max(8,j-H(aJ)+2-H(aK))
aJ=aJ:gsub("%%s",function()return W(aL,aM)end)end
while true do
g.set(1,s-1,L(aJ..aK,j),e.warn,e.bg)local aN,aM,aO=O()
if aN=="focus"then g.forget()w()elseif aN=="key"and T(aM,aO)then return nil elseif
aN=="key"and aM and aM<128 then
local aP=string.char(aM):lower()if aP=="y"then return true end;if aP=="n"then return false end end end end
local function aE()
local aK={"WRITE — a word processor for TOS","","The line under the name shows which printed","sheet the cursor is on, how full it is, and","what the document costs in paper and ink.","","F2 or ^S  save          F5  the printed pages","F3        print         F6  new page here","F4        title         F7  centre from here","","Formatting is a DOT COMMAND at the start of","a line. The file stays plain text to read,","search and mail:","",".title My Report  the printed item's name",".center / .left   from here on",".color 0xFF0000   from here on; .color off",".page             start a new sheet",".nf / .fi         lines as typed / filled","..text            a line that starts with .","","Colour costs one unit of COLOUR ink a line,","counted by itself in the line at the top."}local aJ=0
while true do g.fill(1,t,j,l," ",e.fg,e.bg)
for aP=1,l do if aK[aJ+aP]then
g.set(2,t+aP-1,L(aK[aJ+aP],
j-2),aJ+aP==1 and e.title or e.fg,e.bg)end end;local aN=math.max(0,#aK-l)
g.set(1,s-1,L(
aN>0 and" PgUp/PgDn: more. Any other key goes back."or" Any key goes back.",j),e.hi,e.bg)local aM,aO,aL=O()if aM==U then aL=(tonumber(aO)or 0)>0 and G.UP or
G.DOWN end
if
aM=="focus"then g.forget()w()elseif aL==G.PGDN or aL==G.DOWN then
aJ=math.min(aN,aJ+l)elseif aL==G.PGUP or aL==G.UP then aJ=math.max(0,aJ-l)elseif aM~="key"or
(aO or 0)~=0 or(aL or 0)>=59 then return end end end;local x=false;local aw=b==nil
local function ax()local aJ=a
if x then aJ=av("Save as:",a)if not aJ or aJ==""then
i="Not saved."return false end;aJ=Z(aJ)if aJ:sub(1,1)~="/"then
i="Not saved: give a full path (e.g. /home/report.txt)."return false end end
if N()and fs.isDirectory(aJ)then x=true;i="NOT SAVED: "..
aJ.." is a folder. F2: another name"return false end;if(aJ~=a or not aw)and N()and fs.exists(aJ)and not ap("Replace %s?",
nil,aJ)then
i="Not saved."x=true;return false end
local aK,aL=ai(aJ,I.serialize(f,ay))if not aK then x=true
i="NOT SAVED: "..tostring(aL)..". F2: another name"return false end;a,x,aw=aJ,false,true
z=false;i="Saved "..a;return true end
local function aF()B()
if not J then i="The printer driver is not available (pkg enable printer)."return end;if not J.available()then
i="No printer: "..tostring(J.unavailableReason())return end;local aK=I.cost(k,1)
if not
ap(string.format("Print %d sheet(s), %d black, %d colour?",aK.paper,aK.black,aK.color))then i="Not printed."return end
local aJ=J.job(v.title or(a:match(ad)or"Document"))
for aQ,aR in ipairs(k)do if aQ>1 then aJ:pageBreak()end;for aT,aS in ipairs(aR)do
local aU,aV=aJ:line(aS.text,aS.color,aS.align)
if not aU then i="Cannot print: "..tostring(aV)return end end end;local aN,aO=aJ:check()
if not aN then i="Refused: "..tostring(aO)return end;local aL,aP,aM=aJ:commit()
if not aL then
i="Print failed: "..tostring(aP)if(aM or 0)>0 then
i=i..string.format(" (%d sheet(s) DID print)",aM)end;return end;i=string.format("Printed %d sheet(s).",aL)end
local function aG()local aJ=av("Title:",v.title or"")if aJ==nil then return end;if aJ~=""and not C(
#aJ+8)then return end
for aK,aL in ipairs(f)do
if
aL:match("^%.title%s")or aL==".title"then if aJ==""and#f>1 then table.remove(f,aK)if
d>aK then d=d-1 elseif d==aK then h=1 end;if d>#f then d=#f end else
f[aK]=".title "..aJ end;p()i=
aJ==""and"No title."or"Title set."return end end;if aJ==""then return end;table.insert(f,1,".title "..aJ)
d=d+1;p()i="Title set."end;local function aH(aJ)if not C(#aJ+1)then return end;table.insert(f,d,aJ)d=d+1;h=1
p()end
local function aI()local aJ=f[d-1]if aJ==ab then
f[d-1]=".left"p()i="Left."return end;if aJ==".left"then f[d-1]=ab;p()
i="Centred."return end;if not C(8)then return end
table.insert(f,d,ab)d=d+1;p()i="Centred."end
local function r()if d<1 then d=1 end;if d>#f then d=#f end
h=math.max(1,math.min(h,H(f[d])+1))if d<m then m=d end;if d>m+l-1 then m=d-l+1 end;if m<1 then m=1 end end
local function D(aJ)
aJ=aJ:gsub("\r\n?","\n"):gsub("\t","    "):gsub("[^\n%C]","")if aJ==""or not C(#aJ)then return end;local aM=K(f[d],h)
local aK=K(f[d],1,h-1)local aL=true
for aN in(aJ.."\n"):gmatch("(.-)\n")do if not aL then d=d+1
table.insert(f,d,"")aK=""end;f[d],aL=aK..aN,false end;h=H(f[d])+1;f[d]=f[d]..aM;p()r()end;w()
while true do local aL,aK,aJ=O()if aL~="focus"then i=nil end
if aL=="paste"then
if not u then D(aK)end elseif aL=="touch"then local aM=not u and an[aJ]
if aM then d,h=aM[1],aK-5+aM[2]r()end elseif aL==U then
local aM=(tonumber(aK)or 0)>0 and-1 or 1;if u then ao(aM)else d=d+3*aM;r()end elseif aL=="focus"then g.forget()elseif T(aK,aJ)then
local aM=true
if z then
local aN=ap("Save %s first?","(Y/N, "..Y():match("^%S+").." to go back)",a)if aN==nil then aM=false elseif aN then aM=ax()end end;if aM then break end elseif aJ==G.F1 then aE()elseif aJ==G.F2 or aK==19 then ax()elseif aJ==G.F3 then aF()elseif aJ==G.F4 then
aG()elseif aJ==G.F5 then B()u=not u;n=math.min(math.max(1,I.pageFor(k,d)or 1),math.max(1,#
k))
local aM,aN=I.locate(k,d)
o=aM==n and aN>q and math.min(aN-1,#k[aM]-q)or 0 elseif u then
if aJ==G.PGDN or aJ==G.DOWN or aJ==G.RIGHT then ao(1)elseif
aJ==G.PGUP or aJ==G.UP or aJ==G.LEFT then ao(-1)end elseif aJ==G.F6 then aH(".page")elseif aJ==G.F7 then aI()elseif aJ==G.UP then d=d-1;r()elseif aJ==G.DOWN then d=d+1;r()elseif
aJ==G.LEFT then if h>1 then h=h-1 elseif d>1 then d=d-1;h=H(f[d])+1 end;r()elseif
aJ==G.RIGHT then if h<=H(f[d])then h=h+1 elseif d<#f then d=d+1;h=1 end;r()elseif aJ==G.HOME then h=1 elseif aJ==
G.END then h=H(f[d])+1 elseif aJ==G.PGUP then d=d-l;r()elseif aJ==G.PGDN then d=d+l;r()elseif aJ==G.ENTER then
D("\n")elseif aJ==G.BACK then
if h>1 then local aM=f[d]f[d]=K(aM,1,h-2)..K(aM,h)h=h-1;p()elseif d>1 then local aM=H(f[
d-1])f[d-1]=f[d-1]..f[d]
table.remove(f,d)d=d-1;h=aM+1;p()end;r()elseif aJ==G.DEL then local aM=f[d]
if h<=H(aM)then
f[d]=K(aM,1,h-1)..K(aM,h+1)p()elseif d<#f then f[d]=aM..f[d+1]table.remove(f,d+1)p()end elseif aJ==G.TAB then D("    ")elseif I.typed(aK)then D(I.typed(aK))end;w()end;g.clear()end
local function aj(b,a)b=b or{}local c=b[1]
if not c or c=="help"then
a("write — a word processor for TOS",0xFFFF55)
a("  write <path>     Open (or create) a document",0xFFFFFF)a("",0xFFFFFF)
a("Unlike `edit`, it knows where the printed page breaks and",0xAAAAAA)
a("what the document will cost in paper and ink. Formatting",0xAAAAAA)
a("uses dot commands (.title .center .color .page), so the",0xAAAAAA)a("file stays plain text.",0xAAAAAA)if
J and not J.available()then a("",0xFFFFFF)
a("No printer attached: composing and pagination still work.",0xAAAAAA)end;return end;c=Z(c)if c:sub(1,1)~="/"then
a("Give a full path (e.g. /home/report.txt).",0xFF5555)return end;aa(c,a)end
local ak={VERSION="1.1.3",open=function(b,c,a)a=a or print;if type(b)~=ae or b:sub(1,1)~="/"then
a("write: a document needs a full path to be saved at.",0xFF5555)return false end
aa(b,a,c or"")return true end}return{commands={write=aj},api=ak}