local j,k,h="bar_bg","bar_fg","warning"local i=require("computer")local l={}
local function m(a,c,b)
a.W,a.H=c,b;a.MENU_ROW,a.RAIL_ROW,a.LIST_TOP=1,2,3
a.SUM_ROW,a.OUT_ROW,a.CMD_ROW,a.STAT_ROW=b,b,b,b;a.LIST_H=math.max(1,b-4)end
local function n(a)local b={}b.K,b.E,b.P,b.F=a.K,a.E,a.P,a.F;b.D,b.U,b.SC,b.NM=a.D,a.U,a.SC,a.NM
b.st=a.st
b.displayIdx=a.displayIdx or
(a.K and a.K.getDisplayIdx and a.K.getDisplayIdx())or nil;m(b,a.W,a.H)b.T=b.D.getTheme()b.tier=b.D.getGpuTier()b.cwd=
a.cwd or"/"b.who=a.who or"root"
b.prompt=a.login and a.login.prompt;b.userTier=0
if b.U and b.st then local c=b.U.getSession(b.st)if c then
b.userTier=c.tier or 0;b.who=c.user or b.who end end;b.padW=string.rep(" ",b.W)b.cmdline,b.cmdCursor="",1
b.cmdHistory,b.cmdHistIdx={},0;b.lastOut=nil;b.clipboard=nil
b.browser={path=b.cwd,sel=1,scroll=0,files={}}b.tabs={{type="shell",label="CLI"}}b.activeTab=1
b.KEYS=require("shell.panels.keymap")b.isCLI=true;return b end
function l.run(a)local b=n(a)local c,y,T=b.D,b.F,b.K;local e,o=b.W,b.H
local g=require("shell.panels.helpers")local f=3
local function z()if f<=o-2 then return end;local C=c.getGpu and c.getGpu()
if C then local K=pcall(C.copy,1,4,e,
o-5,0,-1)if K then
pcall(C.fill,1,o-2,e,1," ")f=o-2;return end end;c.fill(1,3,e,o-4," ",c.c("fg"),c.c("bg"))f=3 end;local p=nil;local function L(C,K)if not p then return end;p[#p+1]={C,K}
if#p>o then table.remove(p,1)end end;local F
local function d(C,K)local W=(C==nil)and""or
tostring(C)local U={}local V=0
for X in g.linesOf(W)do V=V+#X+1;if V<=#W and
X:byte(-1)==13 then X=X:sub(1,-2)end;for Z,Y in
ipairs(g.wrapLine(X,e))do U[#U+1]=Y end end;for Y,X in ipairs(U)do z()c.fill(1,f,e,1," ",c.c("fg"),c.c("bg"))
if X~=
""then c.set(1,f,X,K or c.c("fg"),c.c("bg"))end;f=f+1 end end
F=function()if not p then return end;for K,C in ipairs(p)do d(C[1],C[2])end end
local function M()c.fill(1,1,e,1," ",c.c(k),c.c(j))
c.set(2,1,(" TOS CLI  ·  "..b.who..
"  ·  type 'tui' for the full interface"):sub(1,
e-2),c.c(k),c.c(j))c.fill(1,o,e,1," ",c.c(k),c.c(j))
c.set(2,o,(" [tui] TUI   [help] Commands   [exit] Log out"):sub(1,
e-2),c.c(k),c.c(j))end
local function G()local C=c.getGpu and c.getGpu()
if C and C.getResolution then
local V,K,U=pcall(C.getResolution)if
V and tonumber(K)and tonumber(U)and K>0 and U>0 then return K,U end end;return e,o end
local function q()e,o=G()m(b,e,o)c.clear(c.c("bg"))M()f=3 end;local A,B
local function H()
if coroutine.isyieldable and coroutine.isyieldable()then
local C=package.loaded["kernel.process"]if C and C.promptWait then return C.promptWait()end;return
coroutine.yield()end;return i.pullSignal(0.25)end
local function N(C)C=tostring(C or"")local K={}local U=C:match("\n([^\n]*)$")if not U then
return K,C end;for V in C:sub(1,#C-#U):gmatch("([^\n]*)\n")do
K[#K+1]=V end;return K,U end
local I={cells=string.len,slice=string.sub,cellOf=function(K,C)return C end,prevCol=function(K,C)return math.max(1,C-1)end,nextCol=function(C,K)return math.min(
#C+1,K+1)end}
local function r(C)if not C:find("[\128-\255]")then return I end
local K,U=pcall(require,"shell.panels.textcol")return K and U or I end
local function s(K,C,U,V,W)local ad;ad,K=N(K)for af,ae in ipairs(ad)do d(ae)end;U=U or math.huge
local X,Y="",1;local Z=#b.cmdHistory+1;local _=math.min(f,o-1)
local function aa()z()
_=math.min(f,o-1)local aj=C and string.rep("*",#X)or X
local ae=K..aj;local af=r(ae)local ag=af.cellOf(ae,#K+Y)
local ah=g.cmdScroll(af.cells(ae),ag,e)c.fill(1,_,e,1," ",c.c("fg"),c.c("bg"))
c.set(1,_,af.slice(ae,ah+1,
ah+e),c.c("fg"),c.c("bg"))local ai=ag-ah
if ai>=1 and ai<=e then local ak=af.slice(ae,ag,ag)
if ak==""then ak=" "end;c.set(ai,_,ak,c.c("bg"),c.c("highlight"))end end;local function ab()f=_
d(K.. (C and string.rep("*",#X)or X),c.c("dim"))end;local function ac(ae)if#X+#ae>U then
ae=ae:sub(1,math.max(0,U-#X))end
X=X:sub(1,Y-1)..ae..X:sub(Y)Y=Y+#ae end;aa()
while true do
local ag,ah,af,ae=H()if W and W()then ab()return nil end
if not ag and V then f=_;if V()then aa()end elseif
ag=="key_down"then
if ae==28 then ab()return X elseif ae==1 or
require("shell.quitkey").is(af,ae,true)then if C then return nil end;X,Y="",1 elseif ae==14 then
local ai=r(X).prevCol(X,Y)X,Y=X:sub(1,ai-1)..X:sub(Y),ai elseif ae==211 then X=X:sub(1,Y-1)..
X:sub(r(X).nextCol(X,Y))elseif ae==203 then Y=r(X).prevCol(X,Y)elseif
ae==205 then Y=r(X).nextCol(X,Y)elseif ae==199 then Y=1 elseif ae==207 then Y=#X+1 elseif ae==200 and not C then if
Z>1 then Z=Z-1;X=b.cmdHistory[Z]or""Y=#X+1 end elseif ae==
208 and not C then if Z<=#b.cmdHistory then Z=Z+1
X=b.cmdHistory[Z]or""Y=#X+1 end elseif ae==15 and not C then
local aj,ai=g.completeCmdlineIn(b,X)if#ai>1 then ab()
d(#ai.." matches: "..table.concat(ai,"  "),c.c("dim"))end;if aj~=X then X=aj;Y=#X+1 end elseif
af and af>=32 and af<127 then ac(string.char(af))elseif
af and af>159 and not C then local ai=r("\255").typed;ac(ai and ai(af)or"")end;aa()elseif ag=="clipboard"and type(af)=="string"then
local ai=af:gsub("[\r\n]+$","")
ai=C and ai:gsub("[^\32-\126]","")or ai:gsub("[\r\n]+"," ")ac(ai)aa()elseif ag=="tos_focus"then if c.invalidate then c.invalidate()end
q()if A then A()end;aa()elseif ag=="tos_monitor"and V and B then f=_;B()aa()elseif ag==
"screen_resized"then local ai=_G._TOS and _G._TOS.kernel;local aj,ak=G()
if
(aj~=e or ak~=o)and not
(ai and ai.isForeground and not ai.isForeground())then q()aa()end elseif ag=="tos_interrupt"then ab()return nil end end end;local O=require("shell.panels.commands")
local P=require("shell.panels.executor")
local J=require("shell.progenv").builder(b)
local function u(K,C)if C and C~="output"then
d("── "..tostring(C).." ──",c.c("dim"))end
for V,U in ipairs(K or{})do if type(U)=="table"then
d(U[1],U[2])else d(tostring(U))end end end;local v
v={rp=function(C)return g.resolvePath(b,C)end,canRead=function(C,K)
return g.canRead(b,C,K)end,canWrite=function(C,K)return g.canWrite(b,C,K)end,canAccess=function(C,K,U)return
g.canAccess(b,C,K,U)end,rootOnly=function(C)return g.rootOnly(b,C)end,adminOnly=function(C)return
g.adminOnly(b,C)end,makeProgramEnv=J,refreshBrowser=function()return g.refreshBrowser(b)end,loadFiles=function(C)return
g.loadFiles(b,C)end,tabs=b.tabs,pullSignal=H,openViewTab=function(C,K)u(C,K)end,openLiveTab=function(C,K,U)local W,V=pcall(K)if W and type(V)==
"table"then u(V,C)end
d(
"(Once: a live view needs the full interface, 'tui'. Run it again to".." refresh.)",c.c("dim"))end,openEditTab=function(C)if
g.noPanels(d,"The editor",c.c(h))then return end
d("The editor needs the full interface. Type 'tui', then:  edit "..g.quoteWord(C),c.c(h))end,createTab=function()
d("Tabs need the full interface — type 'tui'.",c.c(h))return nil end,promptInput=function(C,K,U)return s(tostring(C or"> "),U and true or
false,K)end,alert=function(C)
d(tostring(C),c.c(h))return true end,confirm=function(C)
local K=s(tostring(C).." [y/N]: ",false,4)
return K~=nil and K:lower():sub(1,1)=="y"end,confirmTyped=function(C,K)if C then
d(tostring(C),c.c(h))end
local U=s('Type "'..tostring(K)..'" to confirm: ',false,32)return U==K end,dialog=function(C)
C=C or{}
if C.title then d(tostring(C.title),c.c("title"))end;for W,V in ipairs(C.lines or{})do d(tostring(V))end;if
C.text then d(tostring(C.text))end;if C.message then for V in(
tostring(C.message).."\n"):gmatch("(.-)\n")do
d(V)end end
local K=C.buttons
if type(K)=="table"and#K>0 then for X,Y in ipairs(K)do
d("  "..X..". "..tostring(Y))end
local W=s("Choice".. (
C.default and" ["..C.default.."]"or"")..": ",false,4,
nil,C.closeIf)if W==""and C.default then return C.default end
local V=tonumber(W or"")
return(V and K[V])and V or C.escIndex or#K end
local U=s((C.prompt or"OK?").." [y/N]: ",false,4)return
(U~=nil and U:lower():sub(1,1)=="y")and 1 or 2 end,drawAll=function()
q()F()end,drawOutRow=function(C,K)if C then d(C,K)end end}
local function D()return package.loaded["kernel.notify"]end;b._noticeSeen=D()and D().highWater()or 0
local function Q()
local V=i.uptime()
if V- (b._lastNotice or 0)<1 then return false end;b._lastNotice=V;local K,U=D(),_G._TOS and _G._TOS.kernel
if not K or
(U and
U.isForeground and not U.isForeground())then return false end;K.sweep()
local C=K.nextToShow(K.pending(b._noticeSeen),b._noticeShownAt)if not C then return false end;b._noticeSeen=C.seq;local function W()
return K.result(C.id)~=nil end
local X=v.dialog({title="*** "..C.title.." ***",buttons=C.buttons,message=C.message.."\nFrom: "..
C.from,closeIf=W})if W()then d("(Answered at another seat.)",c.c("dim"))else
K.settle(C.id,X)end;b._noticeShownAt=i.uptime()
return true end;local E=O.build(b,v)v.C=E
local R=P.build(b,{rp=v.rp,makeProgramEnv=J,C=E,showOutput=function(C,K)u(C,nil)end,liveLine=function(C,K)d(C,K)L(C,K)end,repaint=function()
q()end,inputRow=function()z()local C=f;f=f+1;return C end})local t=nil
local S={tui=function()t="tui"end,exit=function()t="logout"end,logout=function()t="logout"end,cls=function()q()end,clear=function()
q()end}q()d("TOS CLI",c.c("title"))
d("Every command the full interface has, loaded as you use them.",c.c("dim"))
d("'help' lists them · 'tui' returns to the full interface · 'exit' logs out",c.c("dim"))local w=a.autoCLI
if w and w.haveKB and w.needKB then
d(string.format(
"Started at the command line: this machine has %d KB of memory ".."and the full interface needs %d KB.",w.haveKB,w.needKB),c.c(h))
d("'tui' opens it anyway · 'bootsettings ui panels' makes it the default",c.c("dim"))end
do local U,C=pcall(require,"kernel.bootcfg")
local K=
U and type(C)=="table"and C.belowFloor and C.belowFloor()
if K then
d(string.format("This machine has %d KB of memory and TOS needs at least %d KB "..
"(one Tier 3.5 stick), so most commands will not load. Add memory.",K,C.FLOOR_KB),c.c("error"))end end
if a.tuiFailed then local y=a.F
if y and y.exists and
not y.exists("/tos/shell/panels.lua")then
d("This is a minimal install, so the full interface is not on this disk.",c.c(h))else d(tostring(a.tuiFailed),c.c("error"))
d("This is the command line instead · 'tui' tries again",c.c("dim"))end end;d("")B=function()E.ps({},d)end
A=function()if b.outLines then
u(b.outLines,nil)b.outLines=nil end
if b.lastOut then if
type(b.lastOut)=="table"then d(b.lastOut[1],b.lastOut[2])else
d(tostring(b.lastOut))end;b.lastOut=nil end end;local x=a.login or{}
for K,C in ipairs(x.notes or{})do d(C,c.c(h))end;x.notes=nil
while true do
local K=g.promptText(b,b.SC and b.SC.get("hostname")or"tos",(
b._sudo and"[sudo] "or"")..
b.who..":"..b.cwd.."$ ")local C=x.startup and table.remove(x.startup,1)b.notTyped=
C and true or nil;if C then d(K..C,c.c("dim"))else
C=s(K,false,nil,Q)end;if C==nil then C=""end
C=C:match("^%s*(.-)%s*$")
if C~=""then b.cmdHistory[#b.cmdHistory+1]=C;b.lastOut=nil;b.outLines=
nil;local U=S[C]
if U then U()else p={}local V,W=pcall(R,C)p=nil
if not V then
d("Error: "..tostring(W),c.c("error"))else if b.outLines then u(b.outLines,nil)b.outLines=nil end
if
b.lastOut then
if type(b.lastOut)=="table"then
d(b.lastOut[1],b.lastOut[2])else d(tostring(b.lastOut))end;b.lastOut=nil end;if b._exitTo=="tui"then t="tui"end;b._exitTo=nil end end end
if t then if b.sudoDrop then pcall(b.sudoDrop)end;if b.commandsEnd then
pcall(b.commandsEnd)end;x.cwd=b.cwd;c.clear(c.c("bg"))return t end end end;return l