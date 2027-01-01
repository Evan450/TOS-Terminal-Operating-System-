local m="string"local o={}
local p={allowed={"help","ls","cat","date","time","echo","whoami","logout"},banner="TOS Kiosk Mode",menu={},idleSeconds=60}local n="/etc/kiosk.cfg"local q=8192
local function l(a)local b,c=pcall(require,"kernel.log")if b then pcall(c.error,"kiosk",
n..": "..a)end;return
{allowed={},menu={},idleSeconds=p.idleSeconds,banner="This kiosk is out of order"}end
local function r(a,b)local d={}for h,i in pairs(p)do d[h]=i end;if not a or not a.exists(n,b)then
return d end;local e=a.readFile(n,b)if not e then
return l("cannot be read")end
if#e==0 or#e>q then return l("empty or too large")end;local f=require("kernel.serialize")
local g,c=pcall(f.decode,e,{maxBytes=q})
if not g or type(c)~="table"then return l("not a config table")end;if c.allowed~=nil and type(c.allowed)~="table"then return
l("`allowed` is not a list")end
if
type(c.allowed)=="table"then d.allowed={}
for i,h in ipairs(c.allowed)do if type(h)==m and
h:match("^[%w_%-]+$")and#h<=32 then
d.allowed[#d.allowed+1]=h end end end
if type(c.banner)==m and#c.banner<=200 then d.banner=c.banner end
if type(c.menu)=="table"then d.menu={}
for i,h in ipairs(c.menu)do
if

type(h)=="table"and
type(h.label)==m and#h.label<=60 and
type(h.cmd)==m and#h.cmd<=200 and not h.cmd:find("[\n\r]")then d.menu[#d.menu+1]={label=h.label,cmd=h.cmd}end;if#d.menu>=12 then break end end end;if
type(c.idleSeconds)=="number"and c.idleSeconds>=10 and c.idleSeconds<=3600 then
d.idleSeconds=c.idleSeconds end
if
type(c.start)==m and c.start~=""and#c.start<=200 and not
c.start:find("[\n\r]")then d.start=c.start end;return d end
local function s(a)local b={}for d,c in ipairs(a)do b[c:lower()]=true end;return b end;local function t(a,b)a.clear(b.bg)end
local function u(b,a,c)local d=b.getSize()b.fill(1,1,d,1," ",a.bar_fg or a.fg,
a.bar_bg or a.bg)
b.set(1,1," "..
c:sub(1,d-2),a.bar_fg or a.fg,a.bar_bg or a.bg)end
local function v(b,a,c,d)t(b,a)u(b,a,d)local e=3
b.set(2,e,"Available options:",a.title or a.fg,a.bg)e=e+2;for f,g in ipairs(c)do
b.set(2,e,string.format(" [%d] %s",f,g.label),a.fg,a.bg)e=e+1 end;if#c==0 then
b.set(2,e,"  (no menu items configured — use the prompt below)",
a.dim or a.fg,a.bg)e=e+1 end;e=e+1
b.set(2,e,"Type a command, or press a number for a menu item.",
a.dim or a.fg,a.bg)
b.set(2,e+1,"Press Ctrl+D to log out.",a.dim or a.fg,a.bg)return e+3 end
function o.run(a,b)
local e=a.getDisplay and a.getDisplay()or a.D or _G._TOS.display;local z=_G._TOS.users;local C=_G._TOS.securefs;local k=z.getSession(b)if not k then
return end;local g=r(C,k)local D=s(g.allowed)
local w=require("shell.panels.commands")local h=require("shell.panels.helpers")local c=e.getTheme()
local x,A=e.getSize()local i={}
local function j(K,L)i[#i+1]={tostring(K),L or c.fg}end
local f={K=a,U=z,F=C or _G._TOS.fs,P=_G._TOS.process or _G._TOS.proc,D=e,T=c,W=x,H=A,SC=_G._TOS.config,NM=_G._TOS.net,who=k.user,st=b,cwd=
k.home or"/",browser={},tier=k.tier,userTier=k.tier,cmdHistory={},lastOut=nil}
local G={rp=function(K)return h.resolvePath(f,K)end,canRead=function(K,L)
return h.canAccess(f,K,"r",L)end,canWrite=function(L,K)if K then
K("Kiosk mode is read-only.",c.error or c.fg)end;return false end,canAccess=function(M,L,K)
if
L=="w"then if K then
K("Kiosk mode is read-only.",c.error or c.fg)end;return false end;return h.canAccess(f,M,L,K)end,adminOnly=function()return
false end,rootOnly=function()return false end,refreshBrowser=function()end,loadFiles=function()end,makeProgramEnv=function()return{}end}local H=w.build(f,G)local function E(K)
j("Command not available in kiosk mode: "..K,c.error or c.fg)end
local function I()for L,K in ipairs(g.allowed)do local M=w.entry and
w.entry(K:lower())
j(string.format("  %-12s %s",K,M and M.help or""),c.fg)end end
local function F(K)i={}local L={}if K:find("[\"'\\]")then L=h.splitLine(K)else for V in K:gmatch("%S+")do
L[#L+1]=V end end
if#L==0 then return end;local M=L[1]:lower()if not D[M]then return E(M)end;if M=="help"then if not L[2]then
return I()end
if not D[L[2]:lower()]then return E(L[2])end end
if M=="logout"then return true end;local N,Q=H[M],false;local S=N and w.entry and w.entry(M)local O=S and
tonumber(S.tier)or 0
if
O>0 and(
h.liveTier and h.liveTier(f)or 0)<O then
j("Permission denied: '"..M.."' needs "..
(h.tierName and h.tierName(O)or("tier "..O)),
c.error or c.fg)return end
if not N and h.mayHavePackages and h.mayHavePackages()then
local W,V=pcall(require,"kernel.pkg")
N=W and V and V.getCommand and V.getCommand(M,f.cwd)or nil;Q=N~=nil end;if not N then j("Command unavailable.",c.warning or c.fg)
return end;local R={}for V=2,#L do R[#R+1]=L[V]end
local P=Q and
f.P and f.P.current and f.P.current()or nil;if P then P.printTo=j end;local T,U=pcall(N,R,j)if P then P.printTo=nil end
if not T and
U=="interrupted"then j("^C",c.dim or c.fg)elseif not T then j("Error: "..
tostring(U),c.error or c.fg)end;if Q and e.invalidate then pcall(e.invalidate)end end;local y=require("computer")
local function J()if f.P and f.P.nextInput then
return f.P.nextInput(1)end;return y.pullSignal(1)end;local function B()if z.logout then z.logout(b)end end;if g.start and
F(g.start)then return B()end;local d=""
while true do
local M=v(e,c,g.menu,g.banner)local K,L=math.max(1,A-2-M),0
local function P()
e.fill(1,M,x,K+1," ",c.fg,c.bg)for S=1,K do local T=i[L+S]if not T then break end
e.set(2,M+S-1,T[1]:sub(1,x-3),T[2]or c.fg,c.bg)end;if#i>K then
e.set(2,M+K,string.format("-- lines %d-%d of %d: PgDn, PgUp",
L+1,math.min(L+K,#i),#i),c.dim or c.fg,c.bg)end end;P()local N=A;e.fill(1,N,x,1," ",c.fg,c.bg)
e.set(1,N,"kiosk> ",c.prompt or c.fg,c.bg)local O,Q,R=y.uptime(),false,nil
while true do
if R~=d then
e.fill(8,N,x-8,1," ",c.fg,c.bg)e.set(8,N,d.."_",c.fg,c.bg)R=d end;local U,V,S,T=J()
if U=="tos_focus"then Q=true;break elseif U=="key_down"then O=y.uptime()
if T==28 then break elseif T==14 then if#d>0 then d=d:sub(1,
-2)end elseif S==4 then return B()elseif
(T==209 or T==201)and#i>K then
L=math.max(0,math.min(#i-K,L+ (T==209 and K or-K)))P()elseif
S and S>=49 and S<=57 and d==""and g.menu[S-48]then d=g.menu[S-48].cmd;break elseif
S and S>=32 and S<127 and#d<80 then d=d..string.char(S)end elseif a.isForeground and not a.isForeground()then O=y.uptime()else
if
y.uptime()-O>g.idleSeconds then d=g.start or""i={}break end end end
if not Q then local S=d;d=""if#S>0 and F(S)then return B()end end end end;return o