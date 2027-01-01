local S="unknown"local D=require("computer")local A={}local C={}local B={}local E=1;local J,L=0,0;local O,P=nil,
nil
local function V(a,b)J=J+1;L=L+1;O=tostring(b)P=a and a.source or S end;function A.timerErrors()return L,O,P end;local Q=nil
local function K()if not Q then
local a,b=pcall(require,"kernel.process")if a then Q=b end end;return Q end
local function M()local a=K()if not a then return nil,nil end;local b
if a.caller then b=a.caller()else local c=a.current and
a.current()b=c and c.pid end;if not b then return nil,nil end
return b,a.genOf and a.genOf(b)or nil end;local F=nil
function A.asService(a,b)local d=F;F=a;local c=table.pack(pcall(b))F=d;if not c[1]then
error(c[2],0)end;return table.unpack(c,2,c.n)end
local function T(a,b,...)local e=F;F=a.service;local c,d
if b and b.withListener and a.regPid then
c,d=pcall(b.withListener,a.regPid,a.callback,...)else c,d=pcall(a.callback,...)end;F=e;return c,d end
function A.on(a,b,c)if not C[a]then C[a]={}end;local e,f=M()
local d={callback=b,source=c or S,id=E,regPid=e,regGen=f,service=F}E=E+1;C[a][#C[a]+1]=d;return d.id end;function A.once(a,b,c)local d
d=A.on(a,function(...)A.off(a,d)return b(...)end,c)return d end
function A.off(a,b)
if not C[a]then return end;for c,d in ipairs(C[a])do
if d.id==b then table.remove(C[a],c)return true end end;return false end;function A.removeSource(a)
for c,b in pairs(C)do for d=#b,1,-1 do
if b[d].source==a then table.remove(b,d)end end end end
function A.purgeOwner(a)if a==nil then
return 0 end;local b=0;for d,c in pairs(C)do for e=#c,1,-1 do if c[e].regPid==a then table.remove(c,e)
b=b+1 end end
if#c==0 then C[d]=nil end end
for c=#B,1,-1 do if
B[c].regPid==a then table.remove(B,c)b=b+1 end end;return b end
function A.timer(a,b,c)local d=E;E=E+1;local e,f=M()
B[#B+1]={deadline=D.uptime()+a,callback=b,source=c or S,id=d,interval=nil,regPid=e,regGen=f,service=F}return d end
function A.interval(a,b,c)local d=E;E=E+1;local e,f=M()
B[#B+1]={deadline=D.uptime()+a,callback=b,source=c or S,id=d,interval=a,regPid=e,regGen=f,service=F}return d end
function A.cancelOwn(b,a)local e=M()
local function d(f)for h,g in ipairs(f)do
if g.id==b then if
g.regPid~=e or g.source:sub(1,#a)~=a then return false end;table.remove(f,h)return true end end end;local c=d(B)if c~=nil then return c end
for g,f in pairs(C)do c=d(f)if c~=nil then return c end end;return false end
function A.cancelTimer(a)for b,c in ipairs(B)do
if c.id==a then table.remove(B,b)return true end end;return false end
function A.registered()local b=K()local a,c={},{}
local function d(f,g,h,i)
if
f.regPid and f.regGen and b and b.genOf and b.genOf(f.regPid)~=f.regGen then return end
local j=table.concat({g,tostring(h),f.source,tostring(f.regPid),tostring(f.service)},"\0")local e=c[j]
if not e then
e={kind=g,source=f.source,pid=f.regPid,service=f.service,n=0,signal=g=="listener"and h or nil,every=i}c[j]=e;a[#a+1]=e end;e.n=e.n+1
if f.deadline then
local k=math.max(0,f.deadline-D.uptime())if not e.due or k<e.due then e.due=k end end end
for f,e in ipairs(B)do d(e,"timer",e.interval,e.interval)end
for e,f in pairs(C)do for h,g in ipairs(f)do d(g,"listener",e)end end
table.sort(a,function(e,f)if e.kind~=f.kind then return e.kind=="timer"end;return
(
e.signal or e.source)< (f.signal or f.source)end)return a end;local N,I,H={},1,0;local W=256
function A.keep(...)local a=...if
a==nil or a=="modem_message"or H-I+1 >=W then return end;H=H+1;N[H]=table.pack(...)end
function A.takeKept()local a=N[I]if not a then return nil end;N[I]=nil;I=I+1
if I%8 ==0 then
local b=table.pack(A.pull(0))if b[1]~=nil then H=H+1;N[H]=b end end;return a end;local G={}local X=64;local function R(a)local b=a.regPid and K()return
b and b.midWork and b.midWork(a.regPid)end
local function U(a,...)
local b=K()if b and b.withListener and a.regPid then
if a.regGen~=nil and b.genOf and
b.genOf(a.regPid)~=a.regGen then return false end end
return T(a,b,...)end
local function Y()local a=G;G={}
for c,b in ipairs(a)do local d,e=b[1],b[2]
if R(d)then G[#G+1]=b else for c,f in ipairs(C[e[1]]or{})do
if
f==d then U(d,table.unpack(e,1,e.n))break end end end end end
function A.pull(a)a=a or 0.5
if J>0 then
local h=package.loaded and package.loaded["kernel.log"]if h and h.warn then
pcall(h.warn,"event","timer callback errors: +"..J..
" (total "..L.."), last ["..tostring(P)..
"]: "..tostring(O))J=0 end end;local f=D.uptime()local d=f+a;local e=K()if G[1]then Y()end;local c=nil;for h=1,#B do local i=B[h]
if
f>=i.deadline then if not R(i)then c=c or{}c[#c+1]=i end elseif i.deadline<d then d=i.deadline end end
if c then
for i,h in ipairs(c)do
local j=nil;for k=1,#B do if B[k]==h then j=k;break end end
if j then
local k=h.regPid~=nil and
h.regGen~=nil and e and e.genOf and(
e.genOf(h.regPid)~=h.regGen)
if k or not h.interval then table.remove(B,j)else
h.deadline=f+h.interval;if h.deadline<d then d=h.deadline end end;if not k then local l,m=T(h,e)if not l then V(h,m)end end end end end
local g=math.max(0,math.min(a,d-D.uptime()))local b=table.pack(D.pullSignal(g))
if b[1]then local h=b[1]if C[h]then
local i={table.unpack(C[h])}
for k,j in ipairs(i)do if not R(j)then U(j,table.unpack(b,1,b.n))elseif#G<X then
G[#G+1]={j,b}end end end end;return table.unpack(b,1,b.n)end
function A.pullFiltered(a,b)local c=D.uptime()+ (b or math.huge)
while true do local e=c-
D.uptime()if e<=0 then return nil end
local d=table.pack(A.pull(e))
if
d[1]and(not a or a(table.unpack(d,1,d.n)))then return table.unpack(d,1,d.n)end end end
local Z={key_down=true,key_up=true,clipboard=true,touch=true,drag=true,drop=true,scroll=true,walk=true,modem_message=true,component_added=true,component_removed=true,component_available=true,component_unavailable=true,screen_resized=true,interrupted=true}
function A.reservedSignal(a)if type(a)~="string"then return false end;return Z[a]==true or a:sub(1,4)==
"tos_"end;function A.push(...)D.pushSignal(...)end;return A