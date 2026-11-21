local h,i,g="bar_bg","bar_fg","warning"local k=require("computer")local j={}
local function l(a)
local b={}b.K,b.E,b.P,b.F=a.K,a.E,a.P,a.F;b.D,b.U,b.SC,b.NM=a.D,a.U,a.SC,a.NM
b.st=a.st
b.displayIdx=a.displayIdx or
(a.K and a.K.getDisplayIdx and a.K.getDisplayIdx())or nil;b.W,b.H=a.W,a.H;b.T=b.D.getTheme()b.tier=b.D.getGpuTier()b.cwd=
a.cwd or"/"b.who=a.who or"root"b.userTier=0;if b.U and b.st then
local c=b.U.getSession(b.st)
if c then b.userTier=c.tier or 0;b.who=c.user or b.who end end
b.MENU_ROW,b.RAIL_ROW,b.LIST_TOP=1,2,3;b.SUM_ROW,b.OUT_ROW,b.CMD_ROW,b.STAT_ROW=b.H,b.H,b.H,b.H
b.LIST_H=math.max(1,b.H-4)b.padW=string.rep(" ",b.W)b.cmdline,b.cmdCursor="",1
b.cmdHistory,b.cmdHistIdx={},0;b.lastOut=nil;b.clipboard=nil
b.browser={path=b.cwd,sel=1,scroll=0,files={}}b.tabs={{type="shell",label="CLI"}}b.activeTab=1
b.KEYS=require("shell.panels.keymap")b.isCLI=true;return b end
function j.run(a)local c=l(a)local b,u,J=c.D,c.F,c.K;local e,m=c.W,c.H
local n=require("shell.panels.helpers")local f=3
local function w()if f<=m-2 then return end;local K=b.getGpu and b.getGpu()
if K then local L=pcall(K.copy,1,4,e,
m-5,0,-1)if L then
pcall(K.fill,1,m-2,e,1," ")f=m-2;return end end;b.fill(1,3,e,m-4," ",b.c("fg"),b.c("bg"))f=3 end;local o=nil;local function C(K,L)if not o then return end;o[#o+1]={K,L}
if#o>m then table.remove(o,1)end end;local y
local function d(K,L)local N=(K==nil)and""or
tostring(K)local M={}
for O in
(N:gsub("\r\n","\n").."\n"):gmatch("([^\n]*)\n")do for Q,P in ipairs(n.wrapLine(O,e))do M[#M+1]=P end end;for P,O in ipairs(M)do w()b.fill(1,f,e,1," ",b.c("fg"),b.c("bg"))
if O~=
""then b.set(1,f,O,L or b.c("fg"),b.c("bg"))end;f=f+1 end end
y=function()if not o then return end;for L,K in ipairs(o)do d(K[1],K[2])end end
local function D()b.fill(1,1,e,1," ",b.c(i),b.c(h))
b.set(2,1,(" TOS CLI  ·  "..c.who..
"  ·  type 'tui' for the full interface"):sub(1,
e-2),b.c(i),b.c(h))b.fill(1,m,e,1," ",b.c(i),b.c(h))
b.set(2,m,(" [tui] TUI   [help] Commands   [exit] Log out"):sub(1,
e-2),b.c(i),b.c(h))end;local function p()b.clear(b.c("bg"))D()f=3 end;local x
local function z()if
coroutine.isyieldable and coroutine.isyieldable()then
return coroutine.yield()end;return k.pullSignal(0.25)end
local function E(K)K=tostring(K or"")local L={}local M=K:match("\n([^\n]*)$")if not M then
return L,K end;for N in K:sub(1,#K-#M):gmatch("([^\n]*)\n")do
L[#L+1]=N end;return L,M end
local function q(L,K,M)local S;S,L=E(L)for U,T in ipairs(S)do d(T)end;M=M or 256;local N,O="",1
local P=#c.cmdHistory+1;local Q=math.min(f,m-1)
local function R()w()Q=math.min(f,m-1)local W=K and
string.rep("*",#N)or N;local U=L..W;local T=0
if#U>=e then T=#U-e+1 end;b.fill(1,Q,e,1," ",b.c("fg"),b.c("bg"))
b.set(1,Q,U:sub(T+1,T+e),b.c("fg"),b.c("bg"))local V=#L+O-T;if V>=1 and V<=e then local X=W:sub(O,O)if X==""then X=" "end
b.set(V,Q,X,b.c("bg"),b.c("highlight"))end end;R()
while true do local V,W,U,T=z()
if V=="key_down"then
if T==28 then
b.fill(1,Q,e,1," ",b.c("fg"),b.c("bg"))
b.set(1,Q,(L.. (K and string.rep("*",#N)or N)):sub(1,e),b.c("dim"),b.c("bg"))f=Q+1;return N elseif
T==1 or require("shell.quitkey").is(U,T,true)then if K then return nil end;N,O="",1 elseif T==14 then if O>1 then N=N:sub(1,O-2)..N:sub(O)O=
O-1 end elseif T==211 then if O<=#N then
N=N:sub(1,O-1)..N:sub(O+1)end elseif T==203 then O=math.max(1,O-1)elseif T==205 then
O=math.min(#N+1,O+1)elseif T==199 then O=1 elseif T==207 then O=#N+1 elseif T==200 and not K then if P>1 then P=P-1
N=c.cmdHistory[P]or""O=#N+1 end elseif T==208 and not K then if P<=#c.cmdHistory then P=P+1;N=
c.cmdHistory[P]or""O=#N+1 end elseif
T==15 and not K then local Y=require("shell.panels.commands")
local X=n.completeCmdline(N,Y.commandNames(),function(Z)return
u.list(Z)end)if X and X~=N then N=X;O=#N+1 end elseif
U and U>=32 and U<127 and#N<M then
N=N:sub(1,O-1)..string.char(U)..N:sub(O)O=O+1 end;R()elseif V=="tos_focus"then p()if x then x()end;R()elseif V=="interrupted"then return nil end end end;local F=require("shell.panels.commands")
local G=require("shell.panels.executor")
local A=require("shell.progenv").builder(c)
local function r(L,K)if K and K~="output"then
d("── "..tostring(K).." ──",b.c("dim"))end
for N,M in ipairs(L or{})do if type(M)=="table"then
d(M[1],M[2])else d(tostring(M))end end end;local v
v={rp=function(K)return n.resolvePath(c,K)end,canRead=function(K,L)
return n.canRead(c,K,L)end,canWrite=function(K,L)return n.canWrite(c,K,L)end,canAccess=function(K,L,M)return
n.canAccess(c,K,L,M)end,rootOnly=function(K)return n.rootOnly(c,K)end,adminOnly=function(K)return
n.adminOnly(c,K)end,makeProgramEnv=A,refreshBrowser=function()return n.refreshBrowser(c)end,loadFiles=function(K)return
n.loadFiles(c,K)end,tabs=c.tabs,pullSignal=z,openViewTab=function(K,L)r(K,L)end,openLiveTab=function(K,L,M)local O,N=pcall(L)if O and type(N)==
"table"then r(N,K)end
d(
"(Once: a live view needs the full interface, 'tui'. Run it again to".." refresh.)",b.c("dim"))end,openEditTab=function(K)
d(
"The editor needs the full interface. Type 'tui' then 'edit "..tostring(K).."'.",b.c(g))end,createTab=function()
d("Tabs need the full interface — type 'tui'.",b.c(g))return nil end,promptInput=function(K,L,M)return q(tostring(K or"> "),M and true or
false,L)end,alert=function(K)
d(tostring(K),b.c(g))return true end,confirm=function(K)
local L=q(tostring(K).." [y/N]: ",false,4)
return L~=nil and L:lower():sub(1,1)=="y"end,confirmTyped=function(K,L)if K then
d(tostring(K),b.c(g))end
local M=q('Type "'..tostring(L)..'" to confirm: ',false,32)return M==L end,dialog=function(K)
K=K or{}
if K.title then d(tostring(K.title),b.c("title"))end;for O,N in ipairs(K.lines or{})do d(tostring(N))end;if
K.text then d(tostring(K.text))end;if K.message then for N in(
tostring(K.message).."\n"):gmatch("(.-)\n")do
d(N)end end
local L=K.buttons
if type(L)=="table"and#L>0 then for O,P in ipairs(L)do
d("  "..O..". "..tostring(P))end
local N=tonumber(q("Choice: ",false,4)or"")return(N and L[N])and N or#L end
local M=q((K.prompt or"OK?").." [y/N]: ",false,4)return
(M~=nil and M:lower():sub(1,1)=="y")and 1 or 2 end,drawAll=function()
p()y()end,drawOutRow=function(K,L)if K then d(K,L)end end}local B=F.build(c,v)v.C=B
local H=G.build(c,{rp=v.rp,makeProgramEnv=A,C=B,showOutput=function(K,L)r(K,nil)end,liveLine=function(K,L)d(K,L)C(K,L)end,repaint=function()
p()end,inputRow=function()w()local K=f;f=f+1;return K end})local s=nil
local I={tui=function()s="tui"end,exit=function()s="logout"end,cls=function()p()end,clear=function()p()end}p()d("TOS CLI",b.c("title"))
d("Every command the full interface has, loaded as you use them.",b.c("dim"))
d("'help' lists them · 'tui' returns to the full interface · 'exit' logs out",b.c("dim"))local t=a.autoCLI
if t and t.haveKB and t.needKB then
d(string.format(
"Started at the command line: this machine has %d KB of memory ".."and the full interface needs %d KB.",t.haveKB,t.needKB),b.c(g))
d("'tui' opens it anyway · 'bootsettings ui panels' makes it the default",b.c("dim"))end
do local M,K=pcall(require,"kernel.bootcfg")
local L=
M and type(K)=="table"and K.belowFloor and K.belowFloor()
if L then
d(string.format("This machine has %d KB of memory and TOS needs at least %d KB "..
"(one Tier 3.5 stick), so most commands will not load. Add memory.",L,K.FLOOR_KB),b.c("error"))end end
if a.tuiFailed then local u=a.F
if u and u.exists and
not u.exists("/tos/shell/panels.lua")then
d("This is a minimal install, so the full interface is not on this disk.",b.c(g))else
d("The full interface could not start: "..tostring(a.tuiFailed),b.c("error"))
d("This is the command line instead · 'tui' tries again",b.c("dim"))end end;d("")
x=function()
if c.outLines then r(c.outLines,nil)c.outLines=nil end
if c.lastOut then
if type(c.lastOut)=="table"then
d(c.lastOut[1],c.lastOut[2])else d(tostring(c.lastOut))end;c.lastOut=nil end end
while true do local L=(c._sudo and"[sudo] "or"")..
c.who..":"..c.cwd.."$ "local K=q(L,false)if K==
nil then K=""end;K=K:match("^%s*(.-)%s*$")
if K~=""then c.cmdHistory[
#c.cmdHistory+1]=K;c.lastOut=nil;c.outLines=nil
local M=I[K]
if M then M()else o={}local N,O=pcall(H,K)o=nil
if not N then
d("Error: "..tostring(O),b.c("error"))else if c.outLines then r(c.outLines,nil)c.outLines=nil end
if
c.lastOut then
if type(c.lastOut)=="table"then
d(c.lastOut[1],c.lastOut[2])else d(tostring(c.lastOut))end;c.lastOut=nil end;if c._exitTo=="tui"then s="tui"end;c._exitTo=nil end end end;if s then if c.sudoDrop then pcall(c.sudoDrop)end
b.clear(b.c("bg"))return s end end end;return j