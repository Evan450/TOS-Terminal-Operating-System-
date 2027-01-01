
local H,I,J,K,L,M,N,O,D,P,Q,B="%.%w+$",".tos-tmp","Cannot read ","Enter name of file to save:","Not written: ","[\r\n\t]","[^/]+$","calc.print","printer","printerfmt","scroll","string"local E=require("component")local C=require("computer")
local w=require("calc.sheet")local z
do local a,b=pcall(require,"shell.keys")z=a and b or nil end;local function A(b,a)if z and z.is then return z.is("quit",b,a)end;return
b==17 or a==68 or a==1 end;local function G()
if
z and z.label then local a=z.label("quit")if a~=""then return a end end;return"^Q"end;local x={}local F=5
local y=".calc"x.ulen,x.usub=w.ulen,w.usub;function x.pad(a,b)a=tostring(a or"")local c=x.ulen(a)if
c>b then return x.usub(a,1,b)end
return a..string.rep(" ",b-c)end
function x.padLeft(a,b)
a=tostring(a or"")local c=x.ulen(a)if c>b then return x.usub(a,1,b)end;return
string.rep(" ",b-c)..a end
function x.fitHints(c,b,a)
local function e(f)return(#f==0)and""or
(" "..table.concat(f," · ").." ")end;local d={}for g,f in ipairs(c)do d[#d+1]=f
if x.ulen(e(d))>b then d[#d]=nil;break end end
if a then local f=false;for h,g in ipairs(d)do
if g==a then f=true end end;while not f do d[#d+1]=a
if x.ulen(e(d))<=b then f=true else
d[#d]=nil;if#d==0 then return e({a})end;d[#d]=nil end end end;return e(d)end
function x.entryMode(a)if type(a)~=B or a==""then return nil end;if
a:match("[%d%+%-%.%(@#%$=]")then return"VALUE"end;return"LABEL"end
function x.wantsRef(a)if a==""then return false end;local b=a:sub(-1)return
b:match("[%+%-%*/%^%(,=<>&#%.]")~=nil end
function x.cycleAbs(a,b)local i=a:sub(1,b)local f,j=i:match("()(%$?%a+%$?%d+)$")if not f then
return a,b end;local g,d,h,e=j:match("^(%$?)(%a+)(%$?)(%d+)$")local c
if
g==""and h==""then c="$"..d.."$"..e elseif g=="$"and h=="$"then c=d.."$"..e elseif
g==""and h=="$"then c="$"..d..e else c=d..e end;local k=a:sub(1,f-1)..c..a:sub(b+1)
return k,f-1+#c end
local function R(b,a)a=a or print;local aP=E.list and E.list("gpu")()if not aP then
a("No GPU found.",0xFF0000)return end;local bb,T=pcall(E.proxy,aP)if not bb or not T then
a("Cannot open the GPU.",0xFF0000)return end;local h,t=T.getResolution()if
not h or not t or h<40 or t<12 then
a("calc needs at least a 40x12 screen.",0xFF6600)return end
local bc,aE=pcall(T.getDepth)
local W=(bc and type(aE)=="number")and(aE<=1 and 1 or
(aE<=4 and 2 or 3))or 1;local aw=(W==1)
local d=
aw and
{bg=0x000000,fg=0xFFFFFF,dim=0xFFFFFF,title=0xFFFFFF,selfg=0x000000,selbg=0xFFFFFF,err=0xFFFFFF,hi=0xFFFFFF,framefg=0x000000,framebg=0xFFFFFF,modefg=0x000000,modebg=0xFFFFFF,range=0xFFFFFF,s1=0xFFFFFF,s2=0xFFFFFF,s3=0xFFFFFF}or
{bg=0x000000,fg=0xFFFFFF,dim=0xAAAAAA,title=W==2 and 0xFFFF55 or 0xFFFF00,selfg=0x000000,selbg=W==2 and 0x55FFFF or 0x00FFFF,err=
W==2 and 0xFF5555 or 0xFF4040,hi=W==2 and 0x55FF55 or 0x00FF00,framefg=0x000000,framebg=
W==2 and 0xAAAAAA or 0x9A9A9A,modefg=0x000000,modebg=W==2 and 0xFFFF55 or 0xFFFF00,range=W==2 and
0x336699 or 0x2A4A6A,s1=W==2 and 0x55FFFF or 0x00C0FF,s2=
W==2 and 0xFF55FF or 0xFF60C0,s3=W==2 and 0x55FF55 or 0x80E040}local ah,ao=nil,{}
local function p(bD,bA,bE,bB,bC)
if ah then local bF=ah[bA]if not bF then bF={}ah[bA]=bF end;local bG=#bF
bF[bG+1],bF[
bG+2],bF[bG+3],bF[bG+4]=bD,bE,bB or d.fg,bC or d.bg;return end;ao[bA]=nil;if bB then pcall(T.setForeground,bB)end;if bC then
pcall(T.setBackground,bC)end;pcall(T.set,bD,bA,bE)end
local function af(bE,bA,bF,bB,bG,bC,bD)if ah then for bH=bA,bA+bB-1 do
p(bE,bH,(bG or" "):rep(bF),bC,bD)end;return end;for bH=bA,
bA+bB-1 do ao[bH]=nil end
if bC then pcall(T.setForeground,bC)end;if bD then pcall(T.setBackground,bD)end
pcall(T.fill,bE,bA,bF,bB,bG or" ")end
local function bd(bA)ah={}local bD,bE=pcall(bA)local bF,bB,bC=ah,nil,nil;ah=nil
if not bD then error(bE,0)end
for bG=1,t do local bH=bF[bG]local bI=bH and table.concat(bH,"\1")
if bI and ao[bG]~=
bI then ao[bG]=bI
for bJ=1,#bH,4 do if bH[bJ+2]~=bB then bB=bH[bJ+2]
pcall(T.setForeground,bB)end;if bH[bJ+3]~=bC then bC=bH[bJ+3]
pcall(T.setBackground,bC)end
pcall(T.set,bH[bJ],bG,bH[bJ+1])end end end end;local U,m=x.pad,x.ulen;local function X()pcall(C.beep,880,0.05)end
local aF,ac,ax,ai
local function S()aF=aF or require("calc.ops")return aF end;local c=w.new()local Y=w.evaluator(c)local ap=false;local e={c=1,r=1}
local r={c=1,r=1}local n={rows=0,cols=0}local i=b and b[1]or nil;if i and fs and fs.resolve then
i=fs.resolve(i)end;local ag=false;local k="READY"local l=nil;local q,Z=nil,nil;local am=false
local _=nil;local aa;local function j()ag=true end
local function o(bA)
if c.recalc=="manual"and not bA then ap=true;return end;Y=w.evaluator(c)ap=false end;local function f(bA,bB)q,Z=bA,bB end;local function aQ(bA)return
fs and fs.exists and fs.exists(bA)or false end
local function aG()return
{printer=aQ("/usr/lib/printer.lua"),write=aQ("/usr/modules/write/init.lua")}end;local aR,ay,aq,ar=4,5,t-1,t;local function ab(bA)return w.width(c,bA)end
local function az()local bB,bA={},F+1
local function bD(bE)if bA>
h then return false end;local bF=math.min(ab(bE),h-bA+1)bB[#bB+
1]={c=bE,x=bA,w=bF}bA=bA+ab(bE)return true end;for bE=1,n.cols do if not bD(bE)then return bB end end
local bC=math.max(r.c,n.cols+1)while bC<=w.MAX_COLS and bD(bC)do bC=bC+1 end;return bB end
local function aS()local bB,bA={},ay
for bD=1,n.rows do if bA>aq then return bB end;bB[#bB+1]={r=bD,y=bA}bA=bA+1 end;local bC=math.max(r.r,n.rows+1)
while bA<=aq and bC<=w.MAX_ROWS do bB[#
bB+1]={r=bC,y=bA}bA=bA+1;bC=bC+1 end;return bB end
local function aH(bA,bB)for bD,bC in ipairs(az())do
if bA>=bC.x and bA<bC.x+bC.w then for bD,bE in ipairs(aS())do if bE.y==bB then return bC.c,
bE.r end end end end end
local function aj(bA)bA=bA or e;if bA.r>n.rows then if bA.r<r.r then r.r=bA.r end
local bB=aq-ay+1-n.rows;if bB<1 then bB=1 end
if bA.r>r.r+bB-1 then r.r=bA.r-bB+1 end end;if
r.r<=n.rows then r.r=n.rows+1 end
if bA.c>n.cols then
if bA.c<r.c then r.c=bA.c end
while true do local bB=az()local bD=bB[#bB]local bC=false;for bF,bE in ipairs(bB)do if
bE.c==bA.c and bE.w==ab(bE.c)then bC=true end end;if
bC or not bD or r.c>=bA.c then break end;r.c=r.c+1 end end;if r.c<=n.cols then r.c=n.cols+1 end end
local function be()local bB=w.raw(c,e.c,e.r)local bA=w.refName(e.c,e.r)..":"
local bC=c.fmt[w._key(e.c,e.r)]if bC then bA=bA.." ("..bC..")"end
if c.colw[e.c]then bA=bA.." [W"..
c.colw[e.c].."]"end;if bB~=""then bA=bA.." "..bB end;return bA end
local function bf()af(1,1,h,3," ",d.fg,d.bg)
p(1,1,U(be(),h-9),d.fg,d.bg)local bA=" "..k.." "
p(h-m(bA)+1,1,bA,d.modefg,d.modebg)if l then
if type(l)=="table"then for bC,bB in ipairs(l)do
p(bB.x,2,bB.text,bB.fg or d.fg,bB.bg or d.bg)end else p(1,2,U(l,h),d.fg,d.bg)end end;if q then
p(1,3,U(q,h),
Z=="err"and d.err or(Z=="hi"and d.hi or d.dim),d.bg)end end
local function bg(bA)af(1,aR,h,1," ",d.framefg,d.framebg)
for bC,bB in ipairs(bA)do
local bD=w.colName(bB.c)
local bF=math.max(0,math.floor((bB.w-#bD)/2))local bE=bB.c==e.c
p(bB.x,aR,U(string.rep(" ",bF)..bD,bB.w),bE and
d.selfg or d.framefg,bE and d.selbg or d.framebg)end end
local function bh(bA,bB)local bC=_;return
bC and bA>=bC[1]and bA<=bC[3]and bB>=bC[2]and bB<=bC[4]end
local function bi(bB,bC,bA)local bD=c.cells[w._key(bB,bC)]if not bD then
return string.rep(" ",bA),d.fg end;local bI=w.classify(bD)
if bI=="label"then
local bK,bM=w.cellText(c,Y,bB,bC,ab(bB))local bN=m(bK)if bN>bA then bK=x.usub(bK,1,bA)end;local bL=bA-m(bK)
if bM==
"R"then local bO=math.max(0,math.min(bA,ab(bB)-1))
if
m(bK)<=bO then
bK=x.padLeft(bK,bO)..string.rep(" ",bA-bO)else bK=string.rep(" ",bL)..bK end elseif bM=="C"then local bO=math.floor(bL/2)bK=string.rep(" ",bO)..bK..
string.rep(" ",bL-bO)else bK=bK..
string.rep(" ",bL)end;return bK,d.fg end
local bE,bJ=w.cellText(c,Y,bB,bC,math.max(1,ab(bB)-1))local bF=Y.get(bB,bC)
local bG=w.isErr(bF)and d.err or d.fg;if bJ=="L"then
return U(" "..bE,bA), (type(bF)==B)and d.fg or bG end;local bH=
x.padLeft(bE,math.max(1,ab(bB)-1)).." "
return x.usub(bH,1,bA)..string.rep(" ",math.max(0,
bA-m(bH))),bG end
local function bj(bD,bB,bA,bC)local bG=w.spills(c,bD,bB)if not bG then return nil end;local bF=bA[bC].w
local bE=bC+1;while bE<=#bA and bF<bG do local bH=bA[bE]
if bH.c~=bA[bE-1].c+1 then break end;if c.cells[w._key(bH.c,bB)]then break end;bF=bF+bH.w
bE=bE+1 end;return bF,
bE-1 end
local function bk(bA,bB)
for bD,bC in ipairs(bB)do local bE,bF=bC.r,bC.y;af(1,bF,h,1," ",d.fg,d.bg)
local bH=bE==e.r
p(1,bF,U(tostring(bE),F),bH and d.selfg or d.framefg,bH and d.selbg or d.framebg)local bG=1
while bG<=#bA do local bI=bA[bG]local bJ,bN=bj(bI.c,bE,bA,bG)
local bK,bO=bi(bI.c,bE,bJ or bI.w)local bP=bI.c==e.c and bE==e.r;local bL,bM=bO,d.bg;if bh(bI.c,bE)then
bL,bM=d.fg,d.range end
if bP then
p(bI.x,bF,x.usub(bK,1,bI.w),d.selfg,d.selbg)if bJ and bJ>bI.w then
p(bI.x+bI.w,bF,x.usub(bK,bI.w+1,bJ),bL,bM)end else p(bI.x,bF,bK,bL,bM)end;bG=(bN or bG)+1 end end end
local function bl()local bA={}if ap then bA[#bA+1]="CALC"end;for bC,bB in pairs(Y.values or{})do
if
w.isErr(bB)and bB.e==w.E_CYCLE then bA[#bA+1]="CIRC"break end end
if am then bA[#bA+1]="END"end;return table.concat(bA," ")end
local function bm()af(1,ar,h,1,aw and" "or"░",d.dim,d.bg)
if not aw then
p(1,ar,"▓▒░",d.dim,d.bg)if h>6 then p(h-2,ar,"░▒▓",d.dim,d.bg)end end;local bB=(i and i:match(N)or"(unsaved)")..
(ag and" *"or"")local bA=bl()local bC=h-9-m(bB)-
m(bA)-2
local bD=x.fitHints({"/ Menu","F1 Help","F2 Edit","F5 Goto","F9 Calc"},math.max(0,bC),
nil)local bE=" "..bB..bD
p(4,ar,U(bE,h-8-m(bA)),d.fg,d.bg)if bA~=""then
p(h-4-m(bA),ar," "..bA.." ",d.modefg,d.modebg)end end;local function ad()
bd(function()local bA,bB=az(),aS()bf()bg(bA)bk(bA,bB)bm()end)end;local function aT()return
fs and fs.writeFile and fs.readFile end
local function aA(bB,bA)
local bE,bC,bF=pcall(fs.writeFile,bB,bA)if not bE then return false,tostring(bC)end
if
bC==false or bC==nil then return false,
(tostring(bF or"the write was refused"):gsub("^Write failed: ",""))end;local bD=
fs.size and fs.exists(bB)and tonumber((fs.size(bB)))or#bA
if bD<#bA then return false,string.format("the disk holds only %d of its %d bytes",bD,
#bA)end;return true end
local function aU(bA,bB)local bE,bC=pcall(fs.readFile,bA)local bF,bD=aA(bA,bB)
if bF then return true end;if bE and type(bC)==B and fs.readFile(bA)~=bC and not
aA(bA,bC)then
bD=bD.."; the old file is damaged"end;return false,bD end
local function aI(bA,bB)
if not fs.exists(bA)then local bE,bF=aA(bA,bB)if not bE and fs.exists(bA)then
pcall(fs.remove,bA)end;return bE,bF end
local bC=fs.spaceFree and tonumber((fs.spaceFree(bA)))or nil
if fs.spaceTotal and
(tonumber((fs.spaceTotal(bA)))or 0)<=0 then bC=nil end
if bC==nil or bC>=#bB+1024 then local bE=bA..I;local bF,bH=aA(bE,bB)
local bG=fs.exists(bE)
if bF and bG then pcall(fs.remove,bA)
if fs.exists(bA)then
pcall(fs.remove,bE)return false,"the old file could not be replaced"end;local bI,bJ,bK=pcall(fs.rename,bE,bA)if bI and bJ then return true end
return false,
"it was written as "..
bE.." and could not be renamed: "..tostring(bI and bK or bJ)end;pcall(fs.remove,bE)if bG or bF then return false,
bH or"the new copy could not be read back"end
return aU(bA,bB)end
local bD=fs.size and tonumber((fs.size(bA)))or 0
if bC+bD<#bB then return false,
string.format("not enough room: %d bytes short",#bB-bC-bD)end;return aU(bA,bB)end;local function bn()
if fs and fs.home then local bB,bA=pcall(fs.home)if
bB and type(bA)==B and bA~=""then return bA end end;return"/"end
aa=bn()
local function u(bA)if not bA or bA==""then return nil end
if bA:sub(1,1)=="/"then return bA end;return
(aa:sub(-1)=="/"and aa or aa.."/")..bA end
local function aJ(bB,bA)local bC={}if not(fs and fs.list)then return bC end
local bE,bD=pcall(fs.list,bB)if not bE or type(bD)~="table"then return bC end
for bG,bF in ipairs(bD)do if
not
bF:match("/$")and(not bA or bF:sub(-#bA)==bA)then bC[#bC+1]=bF end end;table.sort(bC)return bC end
local function aV(bA,bB)
f(string.format("Imported %d cell(s); %d did not fit (%d rows by %d columns is the most).",bA,bB,w.MAX_ROWS,w.MAX_COLS),"err")end;local as
local function aK(bA)if not fs.exists(bA)then return true end
if fs.isDirectory(bA)then f(L..bA..
" is a folder.","err")return false end
local bB=as({{label="Cancel",desc="Leave the file on disk as it is"},{label="Replace",desc="Write over the file on disk"}},
bA.." exists.")if bB==2 then return true end
f(L..bA.." is as it was.",nil)return false end;local at
local function aB(bA)
if not aT()then f("No filesystem access.","err")return false end;bA=u(bA or i)if not bA then return false end;if
not bA:match("[^/]+%.[^/]*$")then bA=bA..y end
if bA~=at and not aK(bA)then return false end;local bB,bC=aI(bA,w.serialize(c))if bB then i,ag,at=bA,false,bA
f("Saved "..bA,"hi")return true end
f("Save failed: "..tostring(bC),"err")return false end
local function aW(bA)
if not aT()then f("No filesystem access.","err")return end;bA=u(bA)if not bA then return end;if not fs.exists(bA)and
not bA:match("[^/]+%.[^/]*$")then bA=bA..y end
if not
fs.exists(bA)then f("No such file: "..bA,"err")return end;local bD,bC=pcall(fs.readFile,bA)if not bD or type(bC)~=B then
f(J..bA,"err")return end;c=w.deserialize(bC)
Y=w.evaluator(c)ap=false;i,ag,at=bA,false,bA
if(c.skipped or 0)>0 then at=nil end;e.c,e.r,r.c,r.r=1,1,1,1;n.rows,n.cols=0,0;local bB="Retrieved "..bA
if
(c.skipped or 0)>0 then bB=bB..
"  ("..c.skipped.." unreadable line(s) skipped)"end
f(bB,(c.skipped or 0)>0 and"err"or"hi")end;local au=nil
local function ae()
while true do local bA,bE,bB,bC,bD=C.pullSignal()
if bA=="key_down"then return"key",bB,bC end;if bA=="interrupted"then return"key",17,16 end
if bA=="tos_focus"then
ao={};(au or ad)()elseif bA=="clipboard"and type(bB)==B then return"paste",bB elseif
bA=="touch"or bA=="drag"then return"touch",bB,bC,bD elseif bA==Q then return Q,bB,bC,bD end end end
local function v(bB,bC,bA,bD)local bE=tostring(bC or"")local bF=bE~=""and not bD;local bG=0;local bH=k
k="EDIT"
while true do local bM=math.max(8,h-m(bB)-2)local bK=m(bE)-bM
l=bB.." "..
(bK>0 and"…"..x.usub(bE,
bK+2,m(bE))or bE).."_"
if bA and#bA>0 then q=table.concat(bA,"  ")Z=nil end;ad()local bL,bJ,bI=ae()
if bL=="paste"then
bE=(bF and""or bE)..bJ:gsub(M," ")bF=false elseif bL=="key"then if bI==28 then k=bH;l=nil;q=nil;return bE end;if A(bJ,bI)then k=bH
l=nil;q=nil;return nil end
if bI==14 then bE=x.usub(bE,1,m(bE)-1)elseif(
bI==200 or bI==208)and bA and#bA>0 then
bG=
(bI==208)and(bG%#bA+1)or((bG-2)%#bA+1)bE=bA[bG]elseif w.typed(bJ)then
bE=(bF and""or bE)..w.typed(bJ)end
if bJ and bJ~=0 or bI==200 or bI==208 then bF=false end end end end
local function an(bC,bD,bA,bB,bE)
while true do local bG=v(bC,tostring(bD),nil,bE)if bG==nil then return nil end
local bF=tonumber(bG)if
bF and(not bA or bF>=bA)and(not bB or bF<=bB)then return bF end;X()
f("Enter a number"..
(bA and
(" from "..bA.." to "..bB)or"")..".","err")end end
local function ak(bA,bB,bC)
if bB==200 then bA.r=math.max(1,bA.r-1)elseif bB==208 then
bA.r=math.min(w.MAX_ROWS,bA.r+1)elseif bB==203 then bA.c=math.max(1,bA.c-1)elseif bB==205 then
bA.c=math.min(w.MAX_COLS,bA.c+1)elseif bB==201 then bA.r=math.max(1,bA.r-bC)elseif bB==209 then
bA.r=math.min(w.MAX_ROWS,bA.r+bC)elseif bB==199 then bA.c,bA.r=1,1 else return false end;return true end
local function al()return math.max(1,aq-ay+1-n.rows)end
local function s(bB,bA)bA=bA or{}
local bD=not bA.free and{c=e.c,r=e.r}or nil;local bC={c=e.c,r=e.r}
if bA.start then local bK,bL,bM,bN=w.parseRange(bA.start)if bK then
bD={c=bK,r=bL}bC={c=bM,r=bN}end end;local bE,bF=nil,nil;local bJ,bG=k,{c=e.c,r=e.r}k="POINT"
local function bI()if bE then return bE end
if bD then return
w.rangeName(math.min(bD.c,bC.c),math.min(bD.r,bC.r),math.max(bD.c,bC.c),math.max(bD.r,bC.r))end;return w.refName(bC.c,bC.r)end
local function bH(bK)k=bJ;_=nil;l,q=nil,nil;e.c,e.r=bG.c,bG.r;aj()return bK end
while true do
if not bE then
if bD then
_={math.min(bD.c,bC.c),math.min(bD.r,bC.r),math.max(bD.c,bC.c),math.max(bD.r,bC.r)}else _={bC.c,bC.r,bC.c,bC.r}end;e.c,e.r=bC.c,bC.r;aj(bC)else _=nil end
l=bB.." "..bI().. (bE and"_"or"")
q=bF or bE and"Enter accepts"or"Arrows point · . anchors · Backspace lets go · type an address or a name"Z=bF and"err"or nil;bF=nil;ad()local bM,bK,bL=ae()
if bM=="touch"then
local bN,bO=aH(bK,bL)if bN then bC.c,bC.r=bN,bO end elseif bM=="key"then
if bL==28 then local bO=bI()
local bN=c.names[bO:upper()]
if bN then return bH({bN[1],bN[2],bN[3],bN[4]})end;local bP,bQ,bR,bS=w.parseRange(bO)
if bP then return bH({bP,bQ,bR,bS})end;X()bF="Invalid cell or range address: "..bO elseif A(bK,bL)then
return bH(nil)elseif bE then
if bL==14 then bE=x.usub(bE,1,m(bE)-1)if bE==""then bE=nil end elseif w.typed(bK)then bE=
bE..w.typed(bK)end elseif bL==14 then
if bD then bD=nil;bC.c,bC.r=bG.c,bG.r else return bH(nil)end elseif bK==46 then if not bD then bD={c=bC.c,r=bC.r}end elseif ak(bC,bL,al())then elseif w.typed(bK)then
bE=w.typed(bK)end end end end
local function V(bA)if not bA then return nil end;return bA[1],bA[2],bA[3],bA[4]end
local function aL(bA,bC,bB)local bD,bE={},1;local bG=-2
for bJ,bI in ipairs(bA)do bG=bG+m(bI.label)+2 end
if bB then local bJ=math.max(10,h-bG-2)local bI=m(bB)if bI>bJ then bB="…"..
x.usub(bB,bI-bJ+2,bI)end
bD[1]={x=1,text=bB,fg=d.title,bg=d.bg}bE=m(bB)+3 end;local bF,bH=1,#bA
if bE+bG-1 >h then local function bI(bJ)local bL,bK=3,bJ;while bA[bK]and
bL+m(bA[bK].label)-1 <=h-2 do
bL=bL+m(bA[bK].label)+2;bK=bK+1 end
return math.max(bJ,bK-1)end;while
bI(bF)<bC do bF=bF+1 end;bH=bI(bF)if bF>1 then
bD[#bD+1]={x=1,text="<",fg=d.dim,bg=d.bg}end;if bH<#bA then
bD[#bD+1]={x=h,text=">",fg=d.dim,bg=d.bg}end;bE=3 end
for bI=bF,bH do local bJ=bA[bI].label
bD[#bD+1]={x=bE,text=bJ,fg=(bI==bC)and d.selfg or d.fg,bg=(
bI==bC)and d.selbg or d.bg,index=bI}bE=bE+m(bJ)+2 end;return bD end
local function bo(bA)
if bA.items then local bB={}
for bD,bC in ipairs(bA.items)do bB[#bB+1]=bC.label end;return table.concat(bB,"  ")end;return bA.desc end
function as(bA,bB)local bC=1;local bD=k;k="MENU"
while true do l=aL(bA,bC,bB)q,Z=bA[bC].desc,nil;ad()
local bG,bE,bF=ae()
if bG=="key"then
if A(bE,bF)or bF==14 then k=bD;l,q=nil,nil;return nil end;if bF==28 then k=bD;l,q=nil,nil;return bC end
if bF==203 then
bC=(bC-2)%#bA+1 elseif bF==205 or bF==57 then bC=bC%#bA+1 elseif bE and bE>32 and bE<127 then ai=ai or
require("calc.menu")
local bH=ai.byKey(bA,string.char(bE))if bH then k=bD;l,q=nil,nil;return bH end end elseif bG=="touch"and bF==2 then for bI,bH in ipairs(aL(bA,bC,bB))do
if bH.index and bE>=bH.x and bE<bH.x+
m(bH.text)then k=bD;l,q=nil,nil;return bH.index end end end end end
local function aM(bA,bB,bC)return
as({{label="No",desc=bB},{label="Yes",desc=bC}},bA)==2 end
local function aC(bA,bB,bC)local bD=1;local bG=k;k=bC or"HELP"local bE={}
for bI,bH in ipairs(bB)do local bJ,bK=bH,nil;if type(bH)=="table"then
bJ,bK=bH[1],bH[2]end;local bL=bJ:match("^ *")
while m(bJ)>h-2 do local bM=h-2
for bN=h-2,#bL+8,
-1 do if x.usub(bJ,bN,bN)==" "then bM=bN;break end end;bE[#bE+1]={x.usub(bJ,1,bM),bK}bJ=bL..
x.usub(bJ,bM+1,m(bJ)):gsub("^ +","")end;bE[#bE+1]={bJ,bK}end
local function bF()af(1,1,h,t," ",d.fg,d.bg)
p(1,1,U(" "..bA,h-9),d.title,d.bg)p(h-7,1," "..k.." ",d.modefg,d.modebg)
for bH=0,t-3 do
local bI=bE[bD+bH]if bI then
p(2,2+bH,U(bI[1],h-2),bI[2]=="title"and d.title or(
bI[2]=="dim"and d.dim or d.fg),d.bg)end end
p(1,t,U(" PgUp/PgDn scroll · any other key returns",h),d.dim,d.bg)end
while true do bF()au=bF;local bI,bJ,bH=ae()au=nil
if bI=="key"then
if bH==201 then
bD=math.max(1,bD- (t-3))elseif bH==209 then
bD=math.min(math.max(1,#bE- (t-3)),bD+ (t-3))elseif bH==200 then bD=math.max(1,bD-1)elseif bH==208 then bD=math.min(math.max(1,#bE- (t-3)),
bD+1)else break end end end;k=bG end
local function bp()local bC={}for bD in pairs(w.FUNCS)do bC[#bC+1]="@"..bD end
table.sort(bC)
local bB={{"calc - a spreadsheet, the 1-2-3 way","title"},"",{"Moving","title"},"  arrows, PgUp/PgDn      one cell, one screen","  Home                   to A1","  End, then an arrow     to the edge of the data that way","  F5                     go to a cell or a range name","",{"Entering","title"},"  Just type. A digit or + - . ( @ # $ = starts a VALUE (a number or a","  formula); anything else starts a LABEL. Enter keeps the pointer where","  it is; an arrow enters and moves.","  While typing a formula, after an operator, ( or , the arrows POINT","  at the cell to put in; . anchors a range; F4 makes it absolute ($).","  F2 edits the cell. Backspace and ^Q (not Esc: Minecraft takes it).","  Label prefixes:  ' left   \" right   ^ centre   \\ repeat (\\- fills)","",{"Formulas","title"},"  +A1*2   @SUM(A1..A9)   @IF(B2>100,\"over\",\"ok\")   +A1&\" \"&B1","  Operators: + - * / % ^, = <> < > <= >=, #AND# #OR# #NOT#, & (text)","  $A$1 is absolute: Copy keeps it, where A1 moves with the copy.","  A range name stands for its range: @SUM(SALES).","  1-2-3 counts from 0 in @CHOOSE, @MID, @FIND and the lookups' offset.","",{"Keys","title"},"  /   the menu (first letters pick; Backspace goes back a level)","  F1 help   F2 edit   F3 names   F4 absolute   F5 go to   F9 recalc",
"  Del clears the cell   ^S saves   ^B to the background   "..G().." quits","",{"@functions","title"}}local bA="  "for bE,bD in ipairs(bC)do
if#bA+#bD+1 >h-4 then bB[#bB+1]=bA;bA="  "end;bA=bA..bD.." "end
bB[#bB+1]=bA;return bB end
local function bq()local bB,bC=0,0;for bH,bG in pairs(c.cells)do bB=bB+1
if w.classify(bG)=="formula"then bC=bC+1 end end;local bA={}for bG in pairs(c.names)do
bA[#bA+1]=bG end;table.sort(bA)local bD
for bH,bG in pairs(Y.values or{})do if
w.isErr(bG)and bG.e==w.E_CYCLE then local bI,bJ=w.unkey(bH)
bD=w.refName(bI,bJ)break end end
local bE=(C.freeMemory and C.freeMemory())or nil
local bF={{"Worksheet status","title"},"","  Cells in use:        "..
bB.."  ("..bC.." formulas)","  Extent:              A1.."..w.refName(c.cols,c.rows),
"  Global format:       ".. (w.FORMATS[c.gfmt:sub(1,1)]or c.gfmt)..
" ("..c.gfmt..")",
"  Label prefix:        "..c.gprefix,"  Column width:        "..c.gwidth,"  Recalculation:       "..
(c.recalc==
"manual"and"Manual"or"Automatic"),"  Titles:              "..n.rows..
" rows, "..n.cols.." columns","  Range names:         ".. (#bA>0 and
table.concat(bA," ")or"(none)"),
"  Circular reference:  ".. (bD or"(none)"),"  Memory free:         "..
(bE and(
math.floor(bE/1024).." KB")or"?"),"  Printer driver:      ".. (
aG().printer and"installed"or"not installed"),
"  write:               "..
(aG().write and"installed (Print Document)"or"not installed")}aC("Status",bF,"STAT")end;local br={F=true,S=true,C=true,[","]=true,P=true}
local function aX(bA)
if not br[bA]then return bA end
local bB=an("Enter number of decimal places (0..15):",2,0,15)if bB==nil then return nil end;return bA..math.floor(bB)end
local function bs()ax=ax or require("calc.graph")
local bD=ax.collect(c,Y)local bA,bB=ax.render(bD,h,t-1,aw)if not bA then
f("Cannot draw: "..bB,"err")return end
local function bC()af(1,1,h,t," ",d.fg,d.bg)
local bE={a=d.s1,b=d.s2,c=d.s3,axis=d.dim,title=d.title}
for bF,bG in ipairs(bA)do local bI,bK,bJ,bH=1,1,nil,{}
for bL in bG:gmatch("[%z\1-\127\194-\244][\128-\191]*")do local bM=
bE[bB[bF][bI]]or d.fg;if bM~=bJ and#bH>0 then
p(bK,bF,table.concat(bH),bJ,d.bg)bH={}bK=bI end;bJ=bM;bH[#bH+1]=bL;bI=bI+1 end
if#bH>0 then p(bK,bF,table.concat(bH),bJ,d.bg)end end;p(1,t,U(" Any key returns",h),d.dim,d.bg)end;bC()au=bC;ae()au=nil end;local function bt()local bA,bB,bC,bD=w.parseRange(c.print.range or"")
return bA,bB,bC,bD end
local function aD(bA,bB,bC)ac=ac or require(O)
local bD,bE,bF,bG=bt()
if not bD then return nil,"Set a print range first (Range)."end;o(true)
return
ac.pages(c,Y,bD,bE,bF,bG,{target=bA,measure=bB,maxWidth=bC,perPage=(bA=="file")and 0 or 20,header=c.print.header,footer=c.print.footer,formulas=c.print.formulas})end
local function aY()local bG,bA=pcall(require,D)if not bG or type(bA)~="table"then return nil,
"the printer driver is not installed"end
local bB,bC=pcall(require,P)
local bD,bE,bF=bB and bC.width or nil,bB and bC.MAX_WIDTH or 164,"estimated"
if bA.available and bA.available()then
bD,bE=bA.measurer(),bA.maxWidth()local bI,bH=bA.width("M")if bH=="component"then bF=D end end;return bA,bD,bE,bF,bB and bC or nil end
local function bu(bA)local bE,bG,bF,bC
if bA~="file"then local bJ;bJ,bE,bG,bF,bC=aY()if not bJ and bA==D then
f("Cannot preview: "..bE,"err")return end
if not bJ then local bL,bK=pcall(require,P)if bL then
bC,bE,bG,bF=bK,bK.width,bK.MAX_WIDTH,"estimated"end end end;local bD,bI=aD(bA,bE,bG)if not bD then f(bI,"err")return end;local bB={}local bH=
bC and bC.cost and bC.cost(bD,1)
bB[1]={string.format("%d page(s) for %s%s",#bD,bA,

bH and string.format(" - %d sheet(s), %d black ink%s",bH.paper,bH.black,
bF and(", "..bF.." widths")or"")or""),"title"}
for bJ,bK in ipairs(bD)do bB[#bB+1]=""
bB[#bB+1]={string.format("-- page %d of %d --",bJ,#bD),"dim"}for bM,bL in ipairs(bK)do bB[#bB+1]=bL end end;aC("Print preview",bB,"PREV")end
local function bv(bA)
if bA=="file"then local bC,bD=aD("file")if not bC then f(bD,"err")return end;ac=ac or
require(O)local bE=
(i and i:gsub(H,"")or u("sheet"))..".prn"
local bB=v("Enter print file name:",bE)if not bB or bB==""then return end;bB=u(bB)if not aK(bB)then return end
local bF,bG=aI(bB,ac.toText(bC))
if bF then
f("Printed "..#bC.." page(s) to "..bB,"hi")else f(L..tostring(bG),"err")end elseif bA==D then local bB,bE,bJ,bO,bF=aY()if not bB then f("Cannot print: "..bE,"err")
return end;if not bB.available()then
f("No printer: "..
tostring(bB.unavailableReason()),"err")return end;local bC,bK=aD(D,bE,bJ)if not bC then
f(bK,"err")return end
local bD=bB.job(
(i and i:match("([^/]+)%.%w+$"))or"Worksheet")
for bP,bQ in ipairs(bC)do if bP>1 then bD:pageBreak()end
for bO,bR in ipairs(bQ)do
local bS,bT=bD:line(bR)if not bS then
f("Cannot print: "..tostring(bT),"err")return end end end;local bL,bM=bD:check()if not bL then
f("Refused: "..tostring(bM),"err")return end
local bG=bF and bF.cost(bC,1)or{paper=#bC,black=0}if not
aM(string.format("Print %d sheet(s), %d black ink?",bG.paper,bG.black),"Do not print","Print it")then
f("Not printed.",nil)return end
local bH,bN,bI=bD:commit()
if not bH then
f("Print failed: "..tostring(bN)..
((bI or 0)>0 and
string.format(" (%d sheet(s) DID print)",bI)or""),"err")else f("Printed "..bH.." sheet(s).","hi")end elseif bA=="write"then local bF,bB=pcall(require,"write")if
not bF or type(bB)~="table"then
f("Cannot open write: "..tostring(bB),"err")return end;if
not bB.api or not bB.api.open then
f("This write is too old (1.1.0 adds the way in).","err")return end
local bC,bD=pcall(require,P)
local bE,bG=aD("write",bC and bD.width or nil,bC and bD.MAX_WIDTH or nil)if not bE then f(bG,"err")return end;ac=ac or require(O)
local bH=(i and
i:match("([^/]+)%.%w+$"))or"Worksheet"
local bI=(i and i:gsub(H,"")or u("sheet"))..".txt"
local bJ,bK=pcall(bB.api.open,bI,".nf\n"..ac.toWrite(bE,bH),a)af(1,1,h,t," ",d.fg,d.bg)
if not bJ then
f("write stopped: "..tostring(bK),"err")else f("Back from write.",nil)end end end;local g={}
local function bw(bA)local bC,bD=bA:match("^([%w%.]+):?(.*)$")local bB=g[bC]if not bB then f(
"Not done yet: "..bA,"err")return end;return
bB(bD)end
g["global.format"]=function(bA)local bB=aX(bA)if not bB then return end;c.gfmt=bB;j()o()end;g["global.prefix"]=function(bA)c.gprefix=bA;j()end
g["global.width"]=function()
local bA=an("Enter global column width (1..60):",c.gwidth,1,60)if bA then c.gwidth=math.floor(bA)j()end end
g["global.recalc"]=function(bA)c.recalc=bA;j()o(true)end
g["range.format"]=function(bA)local bB=false
if bA~="reset"then bB=aX(bA)if bB==nil then return end end;local bC,bD,bE,bF=V(s("Enter range to format:"))
if not bC then return end;S().format(c,bC,bD,bE,bF,bB or nil)j()end
g["range.label"]=function(bA)
local bB,bC,bD,bE=V(s("Enter range of labels:"))if bB then S().label(c,bB,bC,bD,bE,bA)j()o()end end
g["range.erase"]=function()
local bA,bB,bC,bD=V(s("Enter range to erase:"))if bA then S().erase(c,bA,bB,bC,bD)j()o()end end
local function aZ(bA)if bA>0 then
f(bA.." cell(s) had no place: the sheet ends at "..
w.refName(w.MAX_COLS,w.MAX_ROWS)..".","err")end end
g["range.value"]=function()
local bA,bC,bD,bE=V(s("Enter range to copy FROM:"))if not bA then return end
local bB,bF=V(s("Enter range to copy TO:",{free=true}))if not bB then return end;local bH,bG=S().values(c,bA,bC,bD,bE,bB,bF)j()
o()aZ(bG)end
g["name.create"]=function()local bA=v("Enter name:","")
if not bA or bA==""then return end;if not S().validName(bA)then X()
f("Not a usable name: letters, digits and _, and not like a cell or @function.","err")return end
local bB,bC,bD,bE=V(s("Enter range:"))if not bB then return end;c.names[bA:upper()]={bB,bC,bD,bE}j()
o()
f("Named "..
bA:upper().." = "..w.rangeName(bB,bC,bD,bE),"hi")end;local function a_()local bA={}for bB in pairs(c.names)do bA[#bA+1]=bB end
table.sort(bA)return bA end
g["name.delete"]=function()
local bA=a_()
if#bA==0 then f("There are no range names.","err")return end;local bB=v("Enter name to delete:",bA[1],bA)
if bB and
c.names[bB:upper()]then c.names[bB:upper()]=nil;j()o()end end
g["name.reset"]=function()if
aM("Forget every range name?","Keep the names","Forget them all")then c.names={}j()o()end end
g["name.table"]=function()
local bA,bB=V(s("Enter range for table:",{free=true}))if not bA then return end;for bC,bD in ipairs(a_())do local bE=c.names[bD]
w.set(c,bA,bB+bC-1,"'"..bD)
w.set(c,bA+1,bB+bC-1,"'"..w.rangeName(bE[1],bE[2],bE[3],bE[4]))end;j()
o()end
g["copy"]=function()
local bB,bC,bD,bE=V(s("Enter range to copy FROM:"))if not bB then return end
local bA=s("Enter range to copy TO:",{free=true})if not bA then return end
local bG,bF=S().copy(c,bB,bC,bD,bE,bA[1],bA[2],bA[3],bA[4])j()o()aZ(bF)end
g["move"]=function()
local bB,bC,bD,bE=V(s("Enter range to move FROM:"))if not bB then return end
local bA=s("Enter range to move TO:",{free=true})if not bA then return end
local bF,bG=S().move(c,bB,bC,bD,bE,bA[1],bA[2])if bF==nil then f(bG,"err")else j()o()end end
g["ws.insert"]=function(bA)
local bB,bE,bF,bG=V(s(bA=="col"and"Enter column insert range:"or"Enter row insert range:"))if not bB then return end;local bC,bD
if bA=="col"then
bC,bD=S().insertCols(c,bB,bF-bB+1)else bC,bD=S().insertRows(c,bE,bG-bE+1)end;if bC then j()o()else X()f(bD,"err")end end
g["ws.delete"]=function(bA)
local bB,bC,bD,bE=V(s(bA=="col"and"Enter range of columns to delete:"or
"Enter range of rows to delete:"))if not bB then return end
if bA=="col"then S().deleteCols(c,bB,bD-bB+1)else S().deleteRows(c,bC,
bE-bC+1)end;j()o()end
g["col.width"]=function()local bA,bD=ab(e.c),c.colw[e.c]local bB=k;k="EDIT"local function bC()
c.colw[e.c]=bD;k=bB;l,q=nil,nil end
while true do c.colw[e.c]=bA;l=
"Enter column width (1..60): "..bA
q,Z="Left/Right change it as you watch · Enter keeps it · "..
G().." cancels",nil;ad()local bG,bE,bF=ae()
if bG=="key"then if bF==28 then break end;if A(bE,bF)then return bC()end
if
bF==203 then bA=math.max(1,bA-1)elseif bF==205 then bA=math.min(60,bA+1)elseif bE and
bE>=48 and bE<=57 then
local bH=an("Enter column width (1..60):",string.char(bE),1,60,true)if not bH then return bC()end;bA=math.floor(bH)break end end end;k=bB;l,q=nil,nil
if bA==c.gwidth then c.colw[e.c]=nil else c.colw[e.c]=bA end;j()end
g["col.reset"]=function()c.colw[e.c]=nil;j()end
g["ws.erase"]=function()c=w.new()Y=w.evaluator(c)i,at=nil,nil;ag=false;ap=false
e.c,e.r,r.c,r.r=1,1,1,1;n.rows,n.cols=0,0 end
g["titles"]=function(bA)if bA=="clear"then n.rows,n.cols=0,0;return end
local bC,bB=n.rows,n.cols
if bA=="both"or bA=="h"then bC=math.max(0,e.r-1)end
if bA=="both"or bA=="v"then bB=math.max(0,e.c-1)end;local bD=F;for bE=1,bB do bD=bD+ab(bE)end;if bC>aq-ay-2 or
bD+ab(bB+1)>h then X()
f("Too much to freeze: it would leave no room for the rest of the sheet.","err")return end
n.rows,n.cols=bC,bB;aj()end;g["ws.status"]=function()bq()end
g["file.retrieve"]=function()if
ag and not
aM("Discard unsaved changes?","Keep this worksheet","Discard its unsaved changes")then return end;local bB=aJ(aa,y)local bA=v("Name of file to retrieve:",
bB[1]or"",bB)if bA and bA~=""then
aW(bA)end end
g["file.save"]=function()local bB=i or u("sheet"..y)local bA=v(K,bB)if
not bA or bA==""then return end;aB(bA)end
g["file.import"]=function()local bC=aJ(aa,".csv")
local bA=v("Name of CSV file to import:",bC[1]or"",bC)if not bA or bA==""then return end;local bB=u(bA)
local bG,bD=pcall(fs.readFile,bB)
if not bG or type(bD)~=B then f(J..bB,"err")return end;local bE,bF=w.fromCSV(c,bD,e.c,e.r)j()o()if bF>0 then aV(bE,bF)else
f(string.format("Imported %d cell(s) from %s at %s.",bE,bB,w.refName(e.c,e.r)),"hi")end end
g["file.export"]=function()local bC=
(i and i:gsub(H,"")or u("sheet"))..".csv"
local bA=v("Export CSV as:",bC)if not bA or bA==""then return end;o(true)local bB=u(bA)
if not aK(bB)then return end;local bD,bE=aI(bB,w.toCSV(c,Y))if bD then
f("Exported "..bB,"hi")else
f("Export failed: "..tostring(bE),"err")end end
g["file.list"]=function()
local bA={{"Worksheets in "..aa,"title"},""}for bC,bB in ipairs(aJ(aa,y))do bA[#bA+1]="  "..bB end;if
#bA==2 then bA[3]="  (none)"end;aC("File list",bA,"FILES")end
g["file.dir"]=function()local bA=v("Enter current directory:",aa)
if
bA and bA~=""then if bA:sub(1,1)~="~"then bA=u(bA)end;if fs.resolve then
bA=fs.resolve(bA)end
if
fs.isDirectory and not fs.isDirectory(bA)then f("Not a directory: "..bA,"err")return end;aa=bA end end
g["print.range"]=function()
local bA=s("Enter print range:",{start=c.print.range})if bA then
c.print.range=w.rangeName(bA[1],bA[2],bA[3],bA[4])j()end end
g["print.header"]=function()
local bA=v("Enter header line:",c.print.header or"")
if bA then c.print.header=bA~=""and bA or nil;j()end end
g["print.footer"]=function()
local bA=v("Enter footer line:",c.print.footer or"")
if bA then c.print.footer=bA~=""and bA or nil;j()end end
g["print.displayed"]=function()c.print.formulas=nil;j()end
g["print.formulas"]=function()c.print.formulas=true;j()end;g["print.preview"]=function(bA)bu(bA)end;g["print.go"]=function(bA)
bv(bA)end;g["print.clear"]=function()c.print={}j()
f("Print settings cleared.")end;g["graph.type"]=function(bA)
c.graph.type=bA;j()end
g["graph.range"]=function(bA)
local bB=s("Enter "..
bA:upper().." range:",{start=c.graph[bA]})if bB then
c.graph[bA]=w.rangeName(bB[1],bB[2],bB[3],bB[4])j()end end
g["graph.title"]=function(bA)
local bB=v(bA=="title1"and"Enter first title:"or"Enter second title:",
c.graph[bA]or"")
if bB then c.graph[bA]=bB~=""and bB or nil;j()end end;g["graph.reset"]=function()c.graph={}j()end;g["graph.view"]=function()
o(true)bs()end
g["data.fill"]=function()
local bD,bE,bF,bG=V(s("Enter fill range:"))if not bD then return end;local bA=an("Start:",0)if not bA then return end
local bB=an("Step:",1)if not bB then return end
local bC=an("Stop:",bB<0 and-8191 or 8191)if not bC then return end;local bH=S().fill(c,bD,bE,bF,bG,bA,bB,bC)if bH==0 then
X()
f("Nothing filled: "..w.toStr(bA)..
" is already past the stop, "..w.toStr(bC)..".","err")return end;j()o()end
g["sort.range"]=function()
local bA=s("Enter data range:",{start=c.sort.range})if bA then c.sort.range=w.rangeName(bA[1],bA[2],bA[3],bA[4])
j()end end
local function ba(bA,bB)local bD=s(bB,{free=true})if not bD then return end
local bC=v("Sort order (A or D):",bA=="k1"and(
c.sort.o1 or"A")or(c.sort.o2 or"A"))if not bC then return end;bC=bC:upper():sub(1,1)
if
bC~="A"and bC~="D"then X()f("A for ascending, D for descending.","err")return end;c.sort[bA]=w.refName(bD[1],bD[2])
c.sort[bA=="k1"and"o1"or"o2"]=bC;j()end
g["sort.key1"]=function()ba("k1","Primary sort key:")end
g["sort.key2"]=function()ba("k2","Secondary sort key:")end;g["sort.reset"]=function()c.sort={}j()end
g["sort.go"]=function()local bA,bB,bE,bC=w.parseRange(
c.sort.range or"")local bD=c.sort.k1 and
w.parseRef(c.sort.k1)if not bA or not bD then X()
f("Set the Data-Range and the Primary-Key first.","err")return end;local bF=c.sort.k2 and
w.parseRef(c.sort.k2)or nil
S().sort(c,bA,bB,bE,bC,bD,
c.sort.o1 ~="D",bF,c.sort.o2 ~="D")j()o()
f("Sorted ".. (bC-bB+1).." rows.","hi")end;local av=false
g["app.quit"]=function()
if ag then
local bA=as({{label="No",desc="Stay in calc"},{label="Yes",desc="Leave without saving"},{label="Save",desc="Save, then leave"}},"Worksheet changes not saved! Leave anyway?")if bA==2 then av=true elseif bA==3 then
if aB(i or v(K,u("sheet"..y)))then av=true end end else av=true end end
local function bx()ai=ai or require("calc.menu")
local bA={{items=ai.root(aG()),sel=1}}local bC=k;k="MENU"local bB
while#bA>0 and not av do local bD=bA[#bA]local bF=bD.items
l=aL(bF,bD.sel)
if bB then q,Z=bB[1],bB[2]else q,Z=bo(bF[bD.sel]),nil end;ad()local bI,bG,bE=ae()local bH;bB=nil
if bI=="key"then if A(bG,bE)then break end
if bE==14 then
table.remove(bA)elseif bE==28 then bH=bD.sel elseif bE==203 then bD.sel=(bD.sel-2)%#bF+1 elseif bE==205 or bE==
57 then bD.sel=bD.sel%#bF+1 elseif bE==199 then bD.sel=1 elseif bE==207 then
bD.sel=#bF elseif bG and bG>32 then bH=bG<127 and ai.byKey(bF,string.char(bG))or
nil;if not bH then X()end end elseif bI=="touch"and bE==2 then
for bK,bJ in ipairs(l)do if
bG>=bJ.x and bG<bJ.x+m(bJ.text)then bH=bJ.index end end end
if bH then local bJ=bF[bH]bD.sel=bH
if bJ.items then bA[#bA+1]={items=bJ.items,sel=1}elseif
bJ.cmd=="menu.up"then table.remove(bA)elseif bJ.cmd=="menu.quit"then break else l,q=nil,nil
k="WAIT"bw(bJ.cmd)k="MENU"bB=q and{q,Z}or nil
if not bJ.stay then break end end end end;k=bC;l=nil;if not bB then f(nil)end end
local function aN(bA,bB)
if bA==""then w.set(c,e.c,e.r,nil)j()o()return true end;local bC=bA
if
bB=="LABEL"and not w.PREFIX_ALIGN[bA:sub(1,1)]then bC=(c.gprefix or"'")..bA end;local bD,bE=w.classify(bC)
if bD=="formula"then local bF,bG=w.parse(bE)if not bF then X()
f(
"Not a valid formula ("..tostring(bG).."): fix it, or put ' in front for a label.","err")return false end end;w.set(c,e.c,e.r,bC)j()o()return true end
local function aO(bA,bB,bC)local bE=bC or#bA
local function bK()return#
x.usub(bA:sub(1,bE),1,m(bA:sub(1,bE))-1)end
local function bI()return bE+#x.usub(bA:sub(bE+1),1,1)end;local bF=bB;local bD=nil
local function bJ()
if bD.anchor then return
w.rangeName(math.min(bD.anchor.c,bD.c),math.min(bD.anchor.r,bD.r),math.max(bD.anchor.c,bD.c),math.max(bD.anchor.r,bD.r))end;return w.refName(bD.c,bD.r)end
local function bH()if bD then local bL=bJ()
bA=bA:sub(1,bD.at)..bL..bA:sub(bD.at+1)bE=bD.at+#bL;bD=nil;_=nil end end;local bG={c=e.c,r=e.r}
while true do k=bD and"POINT"or bF;local bR=
bD and(bA:sub(1,bD.at)..bJ()..bA:sub(
bD.at+1))or bA;local bS=bD and
(bD.at+#bJ())or bE;local bN=bR:sub(1,bS)
local bP=bR:sub(bS+1)local bT=h-2;bN=x.usub(bN,m(bN)-bT+10)
l={{x=1,text=U(bN,h),fg=d.fg,bg=d.bg}}local bO=m(bN)+1
if bO<=h then
l[2]={x=bO,text=bP==""and" "or x.usub(bP,1,1),fg=d.selfg,bg=d.selbg}if bO+1 <=h then
l[3]={x=bO+1,text=x.usub(bP,2,h-bO),fg=d.fg,bg=d.bg}end end
if bD then
_=bD.anchor and
{math.min(bD.anchor.c,bD.c),math.min(bD.anchor.r,bD.r),math.max(bD.anchor.c,bD.c),math.max(bD.anchor.r,bD.r)}or
{bD.c,bD.r,bD.c,bD.r}e.c,e.r=bD.c,bD.r;aj()else e.c,e.r=bG.c,bG.r end;ad()local bQ,bM,bL=ae()
if bQ=="paste"then bH()local bU=bM:gsub(M," ")bA=bA:sub(1,bE)..bU..bA:sub(
bE+1)bE=bE+#bU elseif bQ=="touch"and
(bD or bF==
"VALUE"and x.wantsRef(bA:sub(1,bE)))then local bU,bV=aH(bM,bL)if bU then bD=bD or{at=bE}
bD.c,bD.r=bU,bV end elseif bQ=="key"then
local bU=bL==200 or bL==208 or bL==203 or
bL==205 or bL==201 or bL==209
if A(bM,bL)then
if bD then bD=nil;_=nil else e.c,e.r=bG.c,bG.r;_=nil;l=nil;return"cancel"end elseif bL==28 then bH()e.c,e.r=bG.c,bG.r;if
aN(bA,bF=="LABEL"and"LABEL"or"VALUE")then l=nil;f(nil)return"commit"end;bF="EDIT"elseif bL==60 and
not bD then bF="EDIT"elseif bL==62 then bH()bA,bE=x.cycleAbs(bA,bE)elseif
bL==61 and bF~="LABEL"then local bV={}for bW in pairs(c.names)do bV[#bV+1]=bW end
table.sort(bV)
if#bV>0 then
local bW=as((function()local bX={}for bZ,bY in ipairs(bV)do
bX[#bX+1]={label=bY,desc="Insert this range name"}end;return bX end)())if bW then bH()
bA=bA:sub(1,bE)..bV[bW]..bA:sub(bE+1)bE=bE+#bV[bW]end end elseif bD then
if bL==14 then if bD.anchor then bD.anchor=nil else bD=nil;_=nil end elseif bM==46 then if
not bD.anchor then bD.anchor={c=bD.c,r=bD.r}end elseif bU or bL==199 then
ak(bD,bL,al())elseif w.typed(bM)then bH()
bA=bA:sub(1,bE)..w.typed(bM)..bA:sub(bE+1)bE=bI()end elseif bU and bF=="VALUE"and x.wantsRef(bA:sub(1,bE))then
bD={at=bE,c=bG.c,r=bG.r}ak(bD,bL,al())elseif bU and bF~="EDIT"then e.c,e.r=bG.c,bG.r
if aN(bA,
bF=="LABEL"and"LABEL"or"VALUE")then l=nil;f(nil)return"move",bL end;bF="EDIT"elseif bF=="EDIT"and(bL==200 or bL==208)then
e.c,e.r=bG.c,bG.r;if aN(bA,"VALUE")then l=nil;f(nil)return"move",bL end elseif bF=="EDIT"and
bL==203 then bE=bK()elseif bF=="EDIT"and bL==205 then bE=bI()elseif
bF=="EDIT"and bL==199 then bE=0 elseif bF=="EDIT"and bL==207 then bE=#bA elseif bL==14 then if bE>0 then local bV=bK()bA=bA:sub(1,bV)..
bA:sub(bE+1)bE=bV end;if bA==""and
bF~="EDIT"then l=nil;return"cancel"end elseif bL==211 then bA=bA:sub(1,bE)..bA:sub(
bI()+1)elseif w.typed(bM)then bA=bA:sub(1,bE)..
w.typed(bM)..bA:sub(bE+1)
bE=bI()end end end end
local function by(bA)local bD,bE=0,0
if bA==200 then bE=-1 elseif bA==208 then bE=1 elseif bA==203 then bD=-1 elseif bA==205 then bD=1 else return false end
local function bF(bI,bJ)return c.cells[w._key(bI,bJ)]~=nil end;local bB,bC=e.c,e.r;local bG=bF(bB,bC)local bH=bF(bB+bD,bC+bE)
if bG and bH then
while
bB+bD>=1 and
bC+bE>=1 and bB+bD<=w.MAX_COLS and
bC+bE<=w.MAX_ROWS and bF(bB+bD,bC+bE)do bB,bC=bB+bD,bC+bE end else
repeat bB,bC=bB+bD,bC+bE until
bB<1 or bC<1 or bB>w.MAX_COLS or bC>w.MAX_ROWS or bF(bB,bC)if
bB<1 or bC<1 or bB>w.MAX_COLS or bC>w.MAX_ROWS then bB=math.max(1,math.min(w.MAX_COLS,bB))
bC=math.max(1,math.min(w.MAX_ROWS,bC))end end;e.c,e.r=bB,bC;return true end
local function bz()
local bA=v("Enter address to go to:",w.refName(e.c,e.r))if not bA then return end;local bB=c.names[bA:upper()]if bB then
e.c,e.r=bB[1],bB[2]return end;local bC,bD=w.parseRef(bA:upper())
if bC then
e.c,e.r=bC,bD else X()f("Invalid cell address: "..bA,"err")end end
if
i and i:lower():match("%.csv$")and fs and fs.exists and fs.exists(u(i))then local bA=u(i)
local bC,bB=pcall(fs.readFile,bA)
if bC and type(bB)==B then local bD,bE=w.fromCSV(c,bB,1,1)o(true)
i=bA:gsub("%.[Cc][Ss][Vv]$",y)ag=true;if bE>0 then aV(bD,bE)else
f(string.format("Imported %d cell(s) from %s; ^S saves it as %s.",bD,bA,i:match(N)),"hi")end else
f(J..bA,"err")i=nil end elseif i then
if fs and fs.exists and
(fs.exists(u(i))or fs.exists(u(i)..y))then aW(i)else i=u(i)
f("New worksheet: "..i,nil)
for bB,bA in ipairs({i..I,i..y..I})do if
fs and fs.exists and fs.exists(bA)then
f("Not here, but a save of it was cut short: retrieve "..bA:match(N),"err")end end end end;ad()
while not av do k="READY"ad()local bC,bB,bA,bD=ae()
if bC=="touch"then local bE,bF=aH(bB,bA)if bE then
e.c,e.r=bE,bF end;f(nil)elseif bC==Q then
local bE=(bD or 0)>0 and-3 or 3
e.r=math.max(1,math.min(w.MAX_ROWS,e.r+bE))aj()elseif bC=="paste"then local bE=bB:gsub(M," ")
local bF,bG=aO(bE,x.entryMode(bE:sub(1,1))or"LABEL")if bF=="move"then ak(e,bG,al())end;aj()elseif bC=="key"then
if bA~=207 and not
(bA==200 or
bA==208 or bA==203 or bA==205)then am=false end;if Z~="err"or(bB and bB>=32)then f(nil)end
if A(bB,bA)then
g["app.quit"]()elseif bB==47 or bB==60 then bx()elseif bB==19 then
if i then aB(i)else local bE=v(K,u("sheet"..y))if
bE and bE~=""then aB(bE)end end elseif bA==59 then aC("Help",bp())elseif bA==60 then local bE=w.raw(c,e.c,e.r)
local bF,bG=aO(bE,"EDIT",#bE)if bF=="move"then ak(e,bG,al())end elseif bA==61 then local bE={}for bF in pairs(c.names)do
bE[#bE+1]=bF end;table.sort(bE)
if#bE==0 then
f("There are no range names.",nil)else local bF=v("Go to range name:",bE[1],bE)
if
bF and c.names[bF:upper()]then local bG=c.names[bF:upper()]e.c,e.r=bG[1],bG[2]end end elseif bA==63 then bz()elseif bA==67 then o(true)elseif bA==207 then am=not am elseif am and by(bA)then am=false elseif bA==199 then e.c,e.r=n.cols+1,
n.rows+1 elseif bA==211 then if w.raw(c,e.c,e.r)~=""then
w.set(c,e.c,e.r,nil)j()o()end elseif bA==15 then local bE=az()
e.c=math.min(w.MAX_COLS,e.c+math.max(1,#bE-
n.cols))elseif ak(e,bA,al())then elseif w.typed(bB)then local bE=w.typed(bB)
local bF,bG=aO(bE,x.entryMode(bE))if bF=="move"then ak(e,bG,al())end end;aj()end end;af(1,1,h,t," ",d.fg,d.bg)end;return{commands={calc=R},text=x}