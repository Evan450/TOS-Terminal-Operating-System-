local f=require("computer")local h=require("kernel.monitor")
local e=require("kernel.proctree")local g={}
function g.run(a,c,b,d)local o=require("kernel.process")
local G=require("kernel.log")local B,t=a.getSize()local i=a.getTheme()local H=
a.isMonochrome and a.isMonochrome()or false;local z,K=b and b.user or nil,b and
b.tier or 0;local I=d.pull or
function()return f.pullSignal(0.5)end
local w=d.fgPID or o.getForeground(c)local p=B-2
local C=t>=40 and 6 or t>=22 and 3 or 1;local x,q=4,math.max(1,t-5-C)local l,k={},{}local D,J={},{}local u,j,n=nil,1,0;local E=0
local m,r
local function y()k=e.fold(l,D,H)j=math.max(1,math.min(j,#k))for L,M in
ipairs(k)do if M.id==u then j=L;break end end
u=k[j]and k[j].id;if j<=n then n=j-1 end;if j>n+q then n=j-q end
n=math.max(0,math.min(n,#k-q))end
local function v()E=f.uptime()
l=e.gather({seat=c,session=b,front=w,hide=d.selfPid,small=t<22})e.shares(l,J)y()end;v()if#l<2 then return end
for M,L in ipairs(l)do if L.pid==w then u=L.id end end;y()
a.dbox(1,1,B,t,"System Monitor",{border=i.border,bg=i.panel_bg,title=i.title})
local function s(L,M,N,O)a.set(2,L,e.pad(M,p),N,O or i.panel_bg)end
local function A()s(2," "..e.vitals(l,p),i.fg)
s(3,e.head(p),i.dim)
for O=1,q do local P=k[n+O]
if not P then s(x+O-1,"",i.fg)elseif n+O==j then
s(x+O-1,e.line(P,p),i.sel_fg,i.sel_bg)else
s(x+O-1,e.line(P,p),
(P.isFg or P.running)and i.highlight or(
P.kind=="proc"and not P.tsr)and i.fg or i.dim)end end;local L=k[j]
local M=m and{m}or r and{r.text}or e.wrap(e.detail(L),p-2)for O=1,C do
s(x+q+O-1," ".. (M[O]or""),
(m and(i.error or i.fg))or(r and i.title)or i.dim)end
local N=

L.kind=="svc"and"Enter start/stop"or L.kind=="proc"and"Enter go  K kill  T TSR"or""
s(t-1," "..N.."  ←→ fold  ^Q close",i.dim)end
local function F(L,M)local N,O=e.kill(L.pid,L.name,z)
if not N then m=tostring(O)elseif M then
for P=#l,1,-1 do
if
l[P].id==L.id then
for Q=P+l[P].under,P+1,-1 do local R=l[Q]if
R.kind=="proc"and R.canAct and R.pid~=w then e.kill(R.pid,R.name,z)end end;break end end end;v()end;A()
while true do local N,O,L,M=I()
if N=="key_down"then local P=k[j]m=nil
if r then
local Q=
(L==121 or L==89)and"all"or(L==111 or L==79)and"one"local R=r.row;r=nil;if Q then F(R,Q=="all")end elseif L==17 or L==113 then break elseif
M==200 or
M==208 or M==201 or M==209 or M==199 or M==207 then
local Q=({[200]=-1,[208]=1,[201]=-q,[209]=q,[199]=-#k,[207]=#k})[M]j=math.max(1,math.min(#k,j+Q))u=k[j].id;y()elseif M==203 or M==
205 then u=e.step(k,j,D,M==205)y()elseif P.kind=="svc"and(
M==28 or L==115 or L==83)then
local Q,R=pcall(require,"kernel.rc")local S,T=h.svcToggle(Q and R or nil,P.svc,z)
m=not S and T or nil;v()elseif P.kind=="proc"and M==28 then
if not P.seat then m="It has no screen to switch to."else
o.setForeground(P.pid,c,{kernel=true});(o.signalKernel or o.signal)(P.pid,"tos_focus")
G.info("kernel",
"Switched to PID "..P.pid.." ("..tostring(P.name)..")")return P.pid end elseif P.kind=="proc"and
(L==107 or L==75 or L==116 or L==84)then
if not P.canAct then m="Not permitted."elseif P.pid==w then
m="That is the shell you came from."elseif L==116 or L==84 then local Q=o.get(P.pid)if Q and Q.tsr then Q.tsr=false
Q.state=o.STATE.READY elseif Q then o.goTSR(P.pid)end;v()else
local Q=e.question(P,p)if Q then r={row=P,text=Q}else F(P)end end elseif L==107 or L==75 then
m=P.kind=="svc"and"Enter stops a service."or
"Not a process: there is nothing to kill."end;A()elseif f.uptime()-E>=2 then v()A()end end end;return g