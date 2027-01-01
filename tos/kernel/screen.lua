local U,Y,C,L,R="kernel.display","kernel.process","number","screen","string"
local H=require("component")local O=require("computer")local A={}local B={}local V={}local F=1;local W=false;local N=nil
local J={}local P={}local S="auto"local K=0;local I,D=0,0;local function M()local a={}for b in pairs(B)do a[#a+1]=b end
table.sort(a)return a end
local function X(a)local b={}
local d,c=pcall(H.invoke,a,"getKeyboards")
if d and type(c)=="table"then for f,e in ipairs(c)do b[#b+1]=e end;return b end;return b end
local function Z(a)if not a then return false end;local c,b=pcall(H.slot,a)
if not c then return true end;return b~=nil and b>=0 end
local function T(a)local b,c={},{}
for d in H.list(a)do if Z(d)then b[#b+1]=d else c[#c+1]=d end end;table.sort(b)table.sort(c)if#b>0 then return b,c end;return c,{}end
function A._pair(a,b)local g={}for i,h in ipairs(b)do g[h]=true end;local f,c={},{}
for j,h in ipairs(a)do if h and g[h]and
not f[h]then f[h]=true;c[j]=h end end;local d={}
for i,h in ipairs(b)do if not f[h]then d[#d+1]=h end end;local e=1
for h=1,#a do if not c[h]and e<=#d then c[h]=d[e]e=e+1 end end;return c end
function A.init()B={}J={}P={}local j,f=T("gpu")local b,g=T(L)local a={}for l,k in ipairs(j)do
a[#a+1]=H.proxy(k)end;local h={}
for k,l in ipairs(a)do local n,m=pcall(l.getScreen)h[k]=(n and
type(m)==R)and m or false end;local i=A._pair(h,b)local c={}for k=1,#a do
if i[k]then c[#c+1]={gpu=a[k],scr=i[k]}end end;if#c==0 then local k=H.list("gpu")()
local l=H.list(L)()
if k and l then c[1]={gpu=H.proxy(k),scr=l,label="Primary"}end end;local e={}
for l,k in
ipairs(c)do local m=V[k.scr]if m and not e[m]then k.idx=m;e[m]=true end end;for l,k in ipairs(c)do
if not k.idx then local m=1;while e[m]do m=m+1 end;k.idx=m;e[m]=true end;V[k.scr]=k.idx end
for l,k in
ipairs(c)do local m,n,o=k.gpu,k.scr,k.idx;pcall(m.bind,n)do
local t,u=A.gpuTarget(m,n,N or{mode="auto"})A.applyResolution(m,t,u)end
local q,r=m.getResolution()local s=m.getDepth()local p=X(n)
B[o]={gpu=m,screen=n,w=q,h=r,depth=s,label=k.label or("Screen "..o),keyboards=p}P[n]=o;for l,t in ipairs(p)do J[t]=o end end;local d=M()
if#d>0 then local l
for o,n in ipairs(d)do if#B[n].keyboards==0 then l=n;break end end
for o,n in ipairs(b)do if not P[n]then
for o,p in ipairs(X(n))do if not(l or J[p])then J[p]=0 end end end end;local k=0;local m=T("keyboard")
for o,n in ipairs(m)do
if not J[n]then k=k+1
local p=d[((k-1)%#d)+1]J[n]=p;B[p].keyboards=B[p].keyboards or{}B[p].keyboards[
#B[p].keyboards+1]=n end end end
do local l,k=pcall(require,"kernel.log")
if l and k and k.info then
k.info(L,string.format("Seat init: %d displays paired from %d GPUs and %d screens (local-only)",
#d,#a,#b))
if#a<#b then
k.warn(L,string.format("Detected %d screens but only %d GPUs — %d screen(s) will sit unused. ".."Add a GPU card per additional seat.",
#b,#a,#b-#a))elseif#b<#a then
k.warn(L,string.format("Detected %d GPUs but only %d screens — %d GPU(s) idle.",#a,#b,#a-#b))end
if#g>0 or#f>0 then
k.warn(L,string.format("Component network is SHARED: %d remote screen(s) and %d remote GPU(s) "..
"belong to another computer cabled to this one.",#g,#f))
k.warn(L,"TOS uses only its own local hardware, but the other machine's OS "..
"may bind to THIS screen — OC has no ownership lock. Symptom: two "..

"systems drawing over each other. Fix: unplug the link, or give ".."each machine its own screen and keyboard.")end end end;if not B[F]then F=d[1]or 1 end;W=true;return#d end;local function E()if not W then A.init()end end
function A.count()E()return#M()end;function A.indices()E()return M()end;function A.active()E()
if not B[F]then F=M()[1]or 1 end;return B[F]end
function A.get(a)E()return B[a]end
function A.setActive(a)E()if B[a]then F=a;return true end;return false end
function A.rebuild()local a={}for e,f in pairs(B)do a[f.screen]=e end;A.init()local b={}for e,f in
pairs(B)do b[f.screen]=e end;local c,d={},{}for e,f in pairs(b)do
if not a[e]then c[#c+1]=f end end
for e,f in pairs(a)do if not b[e]then d[#d+1]=f end end;return c,d end
function A.next()E()local a=M()if#a==0 then return nil end;local b=1
for c,d in ipairs(a)do if d==F then b=c;break end end;F=a[(b%#a)+1]return B[F]end;function A.gpu()local a=A.active()return a and a.gpu end
function A.getResolution()
local a=A.active()if a then return a.w,a.h end;return 50,16 end
function A.onResized(a,b,c)E()local e=false;local d=package.loaded[Y]
for g,f in ipairs(B)do
if
a==nil or f.screen==a then local h,i=b,c;if f.gpu then local l,j,k=pcall(f.gpu.getResolution)
if l and j and k then h,i=j,k end end
if

type(h)==C and type(i)==C and h>0 and i>0 and(h~=f.w or i~=f.h)then f.w,f.h=h,i;e=true
local j=d and d.getForeground and d.getForeground(g)if j then d.signalKernel(j,"tos_focus")end end end end
if e then A.invalidateAll()local g,f=pcall(require,U)if
g and f and f.refreshSize then pcall(f.refreshSize)end end;return e end;local G={colsPerBlock=10,rowsPerBlock=4,prefW=80,prefH=25}
local function Q(a,b,c)if a<b then return b elseif a>c then return c else
return a end end;A.MIN_W,A.MIN_H=50,16
function A.specFromConfig(a)
local b={mode="auto",colsPerBlock=G.colsPerBlock,rowsPerBlock=G.rowsPerBlock,prefW=G.prefW,prefH=G.prefH}if not(a and a.get)then return b end
local e=a.get("screenRes")
if type(e)==R then local f=e:lower()
if f=="max"then b.mode="max"elseif f=="auto"then b.mode="auto"else
local g,i=f:match("^(%d+)%s*[x×]%s*(%d+)$")if g then b.mode="size"b.w=math.max(A.MIN_W,tonumber(g))
b.h=math.max(A.MIN_H,tonumber(i))end end end;local c=tonumber(a.get("screenColsPerBlock"))if
c and c>0 then b.colsPerBlock=c end
local d=tonumber(a.get("screenRowsPerBlock"))if d and d>0 then b.rowsPerBlock=d end;return b end
function A.chooseResolution(a,b,c,d,e)a=a or{mode="auto"}b=
(type(b)==C and b>0)and b or 50;c=
(type(c)==C and c>0)and c or 16;local h=a.mode or"auto"if h=="max"then
return b,c,nil end
if h=="size"then local k,l=a.w or b,a.h or c
local m,n=Q(k,1,b),Q(l,1,c)local o;if k>b or l>c then
o=string.format("requested %dx%d exceeds max %dx%d (using %dx%d)",k,l,b,c,m,n)end;return m,n,o end;local i=math.min(a.prefW or G.prefW,b)
local j=math.min(a.prefH or G.prefH,c)local f,g
if d and e and d>0 and e>0 then
f=math.floor(d*
(a.colsPerBlock or G.colsPerBlock)+0.5)
g=math.floor(e* (a.rowsPerBlock or G.rowsPerBlock)+
0.5)else f=a.prefW or G.prefW;g=a.prefH or G.prefH end;return Q(f,i,b),Q(g,j,c),nil end
function A.gpuTarget(a,b,c)if not a then return 50,16,"no gpu"end;local d,e=50,16
local j,f,g=pcall(a.maxResolution)if j and f and g then d,e=f,g end
if not b and a.getScreen then
local l,k=pcall(a.getScreen)if l and type(k)==R then b=k end end;local h,i
if b then local m,k,l=pcall(H.invoke,b,"getAspectRatio")if
m and type(k)==C and type(l)==C then h,i=k,l end end;return A.chooseResolution(c,d,e,h,i)end
function A.applyResolution(a,b,c)if not a then return false end;local d=(pcall(a.setResolution,b,c))==
true
if d then local f,e=pcall(require,U)if f and e and
e.refreshSize then pcall(e.refreshSize)end end;return d end;function A.setPolicy(a)N=a end;function A.getPolicy()return N end
function A.setBuffer(a)
if
a~="auto"and a~="on"and a~="off"then return false,"mode must be auto, on, or off"end;S=a;K=K+1;return true end;function A.invalidateAll()K=K+1 end;function A.bufferMode()return S end;function A.bufferStats()local a=I+D
return{skipped=I,emitted=D,total=a,ratio=
a>0 and(I/a)or 0}end
function A.resetBufferStats()I,D=0,0 end;function A._shadowWanted(a,b,c,d)if a=="off"then return false end;if a=="on"then
return(b or 0)> (c or 0)end
return(b or 0)> (c or 0)+ (d or 0)end
function A.fitDisplay(b,a)
E()local c=B[b]or A.active()if not c or not c.gpu then
return nil,nil,"no display"end;a=a or N or{mode="auto"}
local d,e,f=A.gpuTarget(c.gpu,c.screen,a)if A.applyResolution(c.gpu,d,e)then c.w,c.h=d,e end;return d,e,f end;function A.fit(a)return A.fitDisplay(F,a)end
function A.restore(a)return A.fitDisplay(a or F,N or
{mode="auto"})end
function A.list()E()local a={}for c,b in ipairs(M())do local e=B[b]
a[#a+1]={index=b,label=e.label,w=e.w,h=e.h,depth=e.depth,screen=e.screen,active=(b==F)}end;return a end
function A.setLabel(a,b)if B[a]then B[a].label=b;return true end;return false end;function A.displayForKeyboard(a)E()return J[a]end
function A.displayForScreen(a)E()return P[a]end
function A.seatDevices(a)E()local b=B[a]if not b then return nil end;local c
if b.gpu then
local e,d=pcall(function()return b.gpu.address end)if e and type(d)==R then c=d end end;return{gpu=c,screen=b.screen,keyboards=b.keyboards or{}}end
function A.callerSeat()local c,a=pcall(require,Y)if not c or type(a)~="table"or
not a.current then return nil end
local d,b=pcall(a.current)if not d or type(b)~="table"then return nil end
return b.display end;function A.callerDevices()local a=A.callerSeat()if not a then return nil end
return A.seatDevices(a)end
function A._spanMatches(b,c,d,e,f,a,g,h,i)
for j=1,#a do local l=f+j-1;if
l<1 or l>i then return false end;local m=e+l;if b[m]~=a[j]or c[m]~=g or
d[m]~=h then return false end end;return true end
function A._diffWindow(b,c,d,e,f,a,g,h,i)local k=#a;local j,l;for m=1,k do local n=f+m-1;if n<1 or n>i then return 1,k end;local o=e+n
if b[o]~=
a[m]or c[o]~=g or d[o]~=h then j=j or m;l=m end end;return j,l end
function A._fillWindow(a,b,c,d,e,f,g,h,i,j,k)local l,o,m,n
for p=e,g do local q=(p-1)*k
for r=d,f do local s=q+r;if
a[s]~=h or b[s]~=i or c[s]~=j then
if not l then l,o,m,n=r,p,r,p else if r<l then l=r end;if r>m then m=r end;n=p end end end end;return l,o,m,n end
function A.displayProxy(a)E()local b=B[a]if not b then return nil end;local d={}local e,f=nil,nil;local aa,ab=nil,nil
local w,o=nil,nil;local c,g=b.w,b.h;local k,m,l={},{},{}local al="[\0-\127\194-\255][\128-\191]*"local function j()k,m,l={},{},{}e,f=nil,
nil;aa,ab=nil,nil;w,o=nil,nil end;b._writerGen=
b._writerGen or 0;local x=b._writerGen;local h=0;local n=true
local function ac()if h==0 then n=true end
if
b._lastWriter~=d then b._lastWriter=d;b._writerGen=b._writerGen+1 end;if x~=b._writerGen then x=b._writerGen;j()end end
local function ae()b._lastWriter=nil;b._writerGen=b._writerGen+1;x=b._writerGen;j()n=true end;local q=function()end;local function u()
if b.w~=c or b.h~=g then c,g=b.w,b.h;j()q()end end;local af=384*1024;local ag=b.w*b.h*128
local ad
do local as,ar=pcall(require,"kernel.hal")
if as and ar and ar.freeMemory then ad=ar.freeMemory(
ag+af)else ad=
(O.freeMemory and O.freeMemory())or 0 end end;local ah=K
local function y()if K~=ah then ah=K;j()end;return A._shadowWanted(S,ad,ag,af)end;local i=nil;local r=false
local function am()local ar=b.gpu;return

not r and ar and ar.allocateBuffer and ar.setActiveBuffer and ar.bitblt and ar.freeBuffer end
q=function()if i then pcall(b.gpu.setActiveBuffer,0)
pcall(b.gpu.freeBuffer,i)i=nil end;h=0;n=true;e,f=nil,nil;w,o=nil,nil end
local function v(ar)if ar~=e then local as=pcall(b.gpu.setForeground,ar)
if as then e=ar else e,f=nil,nil end end end
local function s(ar)if ar~=f then local as=pcall(b.gpu.setBackground,ar)
if as then f=ar else e,f=nil,nil end end end;local ai=0;local z=0;local an=1;local t={}
local function ao(as,ar)return

type(ar)==C and
math.abs((as>>16)- (ar>>16))<=26 and math.abs((as>>8 &255)-
(ar>>8 &255))<=19 and math.abs((as&255)- (ar&255))<=32 end
local function aj(ar,as,at,au)if h>0 then return end;local av=at~=nil and t[at]==nil;local aw=au~=nil and
t[au]==nil;if not(av or aw)then return end;if not
(b.gpu and b.gpu.get)then return end;if
ar<1 or ar>c or as<1 or as>g then return end;local az,aA,ax,ay=pcall(b.gpu.get,ar,as)if not az then
return end;if av and type(ax)==C then t[at]=ax end;if aw and
type(ay)==C then t[au]=ay end end
local function ak(ar,as)if h>0 then return false end;if not(b.gpu and b.gpu.get)then
return false end
if type(ar)~=C or type(as)~=C then return false end
if ar<1 or ar>c or as<1 or as>g then return false end;local av=(as-1)*c+ar;local aw,at=k[av],l[av]if aw==nil or at==nil then
return false end
local ax=(O.uptime and O.uptime())or 0;if ax-ai<an then return false end;ai=ax
local ay,az,aA,au=pcall(b.gpu.get,ar,as)if not ay then return false end;if az==aw and(au== (t[at]or at)or
not t[at]and ao(at,au))then
return false end;j()z=z+1
if z==1 then
local aC,aB=pcall(require,"kernel.log")
if aC and aB and aB.warn then
pcall(aB.warn,L,string.format("Display cache was wrong at col %d row %d (screen=%s, cache=%s) — "..
"dropped it and repainted. Something moved the glass without ".."declaring it.",ar,as,
au and string.format("%06X",au)or"?",at and
string.format("%06X",at)or"?"))end end;return true end;function d.auditHits()return z end;local _=nil
local function ap()if _==nil then local as,ar=pcall(require,Y)
_=(as and ar and
ar.yieldCooperative)and ar or false end;if _ then
_.yieldCooperative()end end
function d.set(ar,as,av,at,au)if
type(ar)~=C or type(as)~=C or type(av)~=R then return end;u()ac()
if not y()or as<1 or as>g then if at then
v(at)end;if au then s(au)end;local aF=pcall(b.gpu.set,ar,as,av)if not aF then e,f=nil,
nil end;D=D+1;return end;local az,aA=at or e,au or f;local ax={}
for aF in av:gmatch(al)do ax[#ax+1]=aF end;local aB=#ax;local aC=(as-1)*c
local aw,ay=A._diffWindow(k,m,l,aC,ar,ax,az,aA,c)if aw~=1 or ay~=aB then local aF=(aw~=1)and ar or(ar+aB-1)
if
ak(aF,as)then aw,ay=A._diffWindow(k,m,l,aC,ar,ax,az,aA,c)end end;if not aw then I=I+1
return end;if at then v(at)end;if au then s(au)end
local aD=
(aw==1 and ay==aB)and av or table.concat(ax,"",aw,ay)local aE=pcall(b.gpu.set,ar+aw-1,as,aD)
if not aE then e,f=nil,nil;j()return end;D=D+1
for aF=aw,ay do local aG=ar+aF-1;if aG>=1 and aG<=c then local aH=aC+aG;k[aH]=ax[aF]m[aH]=az
l[aH]=aA end end;aj(ar+aw-1,as,az,aA)end
function d.fill(au,av,aw,ax,ar,as,at)
if
type(au)~=C or type(av)~=C or type(aw)~=C or type(ax)~=C then return end;u()ac()ar=ar or" "
if not y()then if as then v(as)end;if at then s(at)end
local aJ=pcall(b.gpu.fill,au,av,aw,ax,ar)if not aJ then e,f=nil,nil end;D=D+1;return end;local aE,aF=as or e,at or f;local aA,aB=math.max(1,au),math.max(1,av)local aC,aD=math.min(c,
au+aw-1),math.min(g,av+ax-1)
if aA>aC or aB>
aD then if as then v(as)end;if at then s(at)end
local aJ=pcall(b.gpu.fill,au,av,aw,ax,ar)if not aJ then e,f=nil,nil end;D=D+1;return end;local ay,az,aG,aH=A._fillWindow(k,m,l,aA,aB,aC,aD,ar,aE,aF,c)
if not ay or
ay>aA or az>aB or aG<aC or aH<aD then
local aJ,aK=aC,aD;if not ay or ay>aA or az>aB then aJ,aK=aA,aB end;if ak(aJ,aK)then
ay,az,aG,aH=A._fillWindow(k,m,l,aA,aB,aC,aD,ar,aE,aF,c)end end;if not ay then I=I+1;return end;if as then v(as)end;if at then s(at)end;local aI=pcall(b.gpu.fill,ay,az,
aG-ay+1,aH-az+1,ar)if not aI then
e,f=nil,nil;j()return end;D=D+1
for aJ=az,aH do local aK=(aJ-1)*c;for aL=ay,aG do local aM=aK+aL
k[aM]=ar;m[aM]=aE;l[aM]=aF end end;aj(ay,az,aE,aF)end
function d.clear(ar)u()ac()if ar then s(ar)end
local as=pcall(b.gpu.fill,1,1,c,g," ")if not as then e,f=nil,nil;j()return end;if y()then local at,au=e,ar or f;for av=1,c*g do k[av]=" "
m[av]=at;l[av]=au end end end;function d.getSize()return b.w,b.h end
function d.beginFrame()if not am()then return false end
u()h=h+1;if h>1 then return true end;if not i then
local as,a=pcall(b.gpu.allocateBuffer,c,g)
if not as or type(a)~=C or a<=0 then r=true;h=0;return false end;i=a end
local ar=pcall(b.gpu.setActiveBuffer,i)if not ar then q()r=true;return false end;aa,ab=e,f;e,f=w,o
if n then if
pcall(b.gpu.bitblt,i,1,1,c,g,0,1,1)then n=false else j()end end;return true end
function d.endFrame()if h==0 then return false end;h=h-1;if h>0 then return true end;local ar=false;if i then
ar=pcall(b.gpu.bitblt,0,1,1,c,g,i,1,1)end
local as=pcall(b.gpu.setActiveBuffer,0)w,o=e,f;e,f=aa,ab;if not as then q()r=true end
if not ar then e,f=nil,nil;j()n=true;return false end;n=false;return true end;function d.hasBackbuffer()return i~=nil end
function d.getGpu()ae()q()return b.gpu end
function d.invalidate()if h==0 and b.gpu and b.gpu.setActiveBuffer then
pcall(b.gpu.setActiveBuffer,0)end;j()end;function d.getGpuTier()local ar=b.depth or 1
if ar>=8 then return 3 elseif ar>=4 then return 2 else return 1 end end;function d.getGpuDepth()return
b.depth or 1 end
function d.dump()u()local aB,aC,aw=k,m,l
local au={lastFg=e,lastBg=f,frameDepth=h,pageStale=n,backbuffer=i~=nil,backBroken=r and true or false,writerGen=b._writerGen,myWriterGen=x,lastWriterIsMe=(
b._lastWriter==d),w=c,h=g}au.shadow=y()local as=false
if b.gpu and b.gpu.get then
local aE=pcall(b.gpu.get,1,1)as=aE and true or false end;local ay=(not as)and au.shadow
local function av(aE,aF,aG)local aH=aE[#aE]if aH and aH.c==aG then
aH.to=aF else aE[#aE+1]={from=aF,to=aF,c=aG}end end;local az,ax,aA={},{},{}
for aE=1,g do ap()local aG,aF={},(aE-1)*c;local aH,aI={},{}
for aJ=1,c do local aK,aL,aM;if as then
local aN,aO,aP,aQ=pcall(b.gpu.get,aJ,aE)if aN then aK,aL,aM=aO,aP,aQ end elseif ay then
aK,aL,aM=aB[aF+aJ],aC[aF+aJ],aw[aF+aJ]end
aG[aJ]=(
aK==nil or aK=="")and" "or aK;av(aH,aJ,aM)av(aI,aJ,aL)end
az[aE]=(table.concat(aG):gsub("%s+$",""))ax[aE],aA[aE]=aH,aI end;local at=nil;if au.shadow and next(aw)~=nil then at={}
for aE=1,g do local aG,aF=(aE-1)*c,{}for aH=1,c do av(aF,aH,aw[
aG+aH])end;at[aE]=aF end end
local function aD(aE,aF)if not
(aE and aF)then return nil end;local aG,aH=1,1
for aI=1,c do while aE[aG]and aE[aG].to<aI do aG=
aG+1 end
while aF[aH]and aF[aH].to<aI do aH=aH+1 end;local aK=aE[aG]and aE[aG].c;local aJ=aF[aH]and aF[aH].c;if aJ~=
nil and aK~=aJ then return aI,aK,aJ end end;return nil end;local ar=nil;if at and as then
for aE=1,g do local aF,aG,aH=aD(ax[aE],at[aE])if aF then ar=ar or{}
ar[#ar+1]={row=aE,col=aF,glass=aG,shadow=aH}end end end
local o=nil
if ar and i and as then
if pcall(b.gpu.setActiveBuffer,i)then o={}
for aE=1,math.min(#ar,8)do
local aF=ar[aE].row;local aG={}for aH=1,c do local aI,aK,aK,aJ=pcall(b.gpu.get,aH,aF)
av(aG,aH,aI and aJ or nil)end;o[aF]=aG end
if not pcall(b.gpu.setActiveBuffer,0)then q()r=true end end end;return
{lines=az,w=c,h=g,source=as and"glass"or(ay and"shadow"or"empty"),bg=ax,fg=aA,shadowBg=at,disagree=ar,pageBg=o,state=au}end
d.getTheme=function()local as,ar=pcall(require,U)if as and ar and ar.getTheme then
return ar.getTheme()end;return
setmetatable({},{__index=function()return 0xFFFFFF end})end
d.c=function(ar)local as=d.getTheme()return as[ar]or 0xFFFFFF end;local aq,p=pcall(require,U)
if aq and p and p.withContext then
local ar={"scrollUp","box","dbox","hdivider","menuBar","statusBar","fkeyBar","fit","writeWrapped","dialog","menuBarEx","dropdown","isMonochrome","setTheme"}
for at,as in ipairs(ar)do
if p[as]then
d[as]=function(...)local av=table.pack(...)
local au=table.pack(pcall(p.withContext,b.gpu,b.w,b.h,function()return
p[as](table.unpack(av,1,av.n))end))e,f=nil,nil;ae()if not au[1]then error(au[2],0)end;return
table.unpack(au,2,au.n)end end end;d.contextMenu=d.dropdown;d.BOX=p.BOX;d.THEME=p.THEME end;return d end;return A