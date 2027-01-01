local v,y,w,z,q="Error: ","kernel.pkg","kernel.process","kernel.screen","output"
local p=require("shell.panels.helpers")local s=nil
local function A()if s==nil then local a,b=pcall(require,"shell.panels.editor")s=a and b or
false end;return s or nil end;local t=function()end
do local b,a=pcall(require,w)if b and a and a.yieldCooperative then
t=a.yieldCooperative end end;local r={}
local x={ps=true,df=true,mem=true,uptime=true,log=true,net=true,battery=true,lsdev=true}r.LIVE_SHORT=x
local function B(a,b)if not a:find("$",1,true)then return a end
local e,c,f,d={},1,#a,nil
while c<=f do local g=a:sub(c,c)
if g=="\\"and d~="'"then g=a:sub(c,c+1)elseif g==d then d=nil elseif not d and(
g=='"'or g=="'")then d=g end;local h,i
if g=="$"and d~="'"then h=a:match("^%$([%a_][%w_]*)",c)if h then i=c+#h else
h=a:match("^%${([%a_][%w_]*)}",c)if h then i=c+#h+2 end end end;local j=h and b(h)if j~=nil then e[#e+1]=tostring(j)c=i+1 else e[#e+1]=g
c=c+#g end end;return table.concat(e)end
local function u(a,b)local g,d={},nil;local c,e=1,#a;local function f(i,j)
if j>=i then d=d or{}d[#d+1]=a:sub(i,j)end end;local function h()
if d then g[#g+1]=table.concat(d)d=nil end end
while c<=e do local i=a:sub(c,c)if
b and not d and i~=" "and i~="\t"then b[#g+1]=c end
if
i==" "or i=="\t"then h()c=c+1 elseif i=="'"then d=d or{}c=c+1;local j=a:find("'",c,true)if j then f(c,j-1)
c=j+1 else f(c,e)c=e+1 end elseif i=='"'then d=d or{}c=c+1;local j=c
while c<=e and
a:sub(c,c)~='"'do if a:sub(c,c)=='\\'and c<e then f(j,c-1)f(c+1,c+1)
c=c+2;j=c else c=c+1 end end;f(j,c-1)if c<=e then c=c+1 end elseif i=='\\'and c<e then d=d or{}f(c+1,c+1)
c=c+2 else d=d or{}local j=c;c=c+1;while c<=e do local k=a:sub(c,c)
if
k==" "or k=="\t"or k=="'"or k=='"'or k=="\\"then break end;c=c+1 end;f(j,c-1)end end;h()return g end;r._tokenize=u
local C={"fg","title","highlight","warning","border","dir_color","file_lua"}
local function D(a)
for c,b in ipairs({"error","dim"})do local d=a[b]
for e=1,d and 7 or 0 do
local f=b=="error"and a.dim==a.error;for c,g in ipairs(C)do f=f or a[g]==a[b]end;if not f then break end;a[b]=
d~e end end end
function r.build(a,b)local d=a.F;local c=a.T;local m=b.rp;local G=b.makeProgramEnv;local i=b.C
local function H(P,R,Q,O,S)
local ac,T=pcall(require,w)
if not ac or type(T)~="table"or not T.spawn then return false end;local U=a.displayIdx;if not U then return false end
local _=T.current and T.current()local X=_ and _.pid;if not X then return false end;local ad,V=pcall(require,z)V=
ad and V or nil;local Z=false
if O and V and V.fitDisplay then
local ag=O.mode=="min"and(a.W or 0)>=
O.width and(a.H or 0)>=O.height;if not ag then
local ah=V.fitDisplay(U,{mode="size",w=O.width,h=O.height})Z=ah~=nil end end;local Y={}
local function ae(ag,ah)Y[#Y+1]={tostring(ag),ah or c.fg}end;local W
W=T.spawn("prog:"..P.."@"..U,function()local am,aj=pcall(R,Q,ae)
if
not am and aj~="interrupted"then Y[#Y+1]={v..tostring(aj),c.error}end;local ag=T.getForeground and T.getForeground(U)local ah=
ag and ag~=W and ag~=X and T.get(ag)
local ai=ah and
ah.display==U and ah.state~=T.STATE.DEAD
if
(Z or a.fitted)and not ai and V and V.restore then a.fitted=nil;pcall(V.restore,U)end
if a._program and a._program.pid==W then a._program=nil end;local an,ak=pcall(require,"shell.panels.tabs")if an and ak then
for ap,ao in
ipairs(a.tabs or{})do if ao.type=="program"and ao.pid==W then ao.pid=nil
pcall(ak.close,a,ap)break end end end
if not ai and
a.D and a.D.invalidate then pcall(a.D.invalidate)end;if#Y>0 then a.outLines=p.expandBuf(a,Y)end
local al=T.get and T.get(X)
if not ai and al and al.state~=T.STATE.DEAD then
T.setForeground(X,U,{kernel=true});(T.signalKernel or T.signal)(X,"tos_focus")if
ag==W and T.passOn then T.passOn(X)end end end,{priority=3,source="user",principal=
p.sessionOf and p.sessionOf(a)or nil,token=a.st,display=U,background=S})if not W then if Z and V and V.restore then pcall(V.restore,U)end;return
false end;if Z then a.fitted=true end;local aa=
T.get and T.get(W)if aa then
aa.cmd=(P..
" "..table.concat(Q or{}," ")):sub(1,200)end;a._program={pid=W,name=P,seat=U}
local af,ab=pcall(require,"shell.panels.tabs")if af and ab then
pcall(ab.create,a,"program",P,{pid=W,seat=U,prog=P,live=true})end;a.suspendIdleDraw=true;if
a.D and a.D.invalidate then pcall(a.D.invalidate)end
T.setForeground(W,U,{kernel=true})return true end
local function n()local O=package.loaded["kernel.bootcfg"]
local P=type(O)=="table"and
O.belowFloor and O.belowFloor()
if P then return
string.format("This machine has %d KB and TOS needs %d KB: add memory.",P,O.FLOOR_KB)end;return"Free some memory (close tabs, or reboot) and try again."end
local function o(O)local S,Q=pcall(require,"kernel.env")local T,R=pcall(require,w)if
not(S and
type(Q)=="table"and Q.read)then return O end
local U=
T and type(R)=="table"and R.current and R.current()or nil
return B(O,function(P)return Q.read(U,P)end)end
local function j(P,O,Q)P=o(P)local V=u(P)if#V==0 then return""end;V=p.expandAlias(a,V)
if#V==0 then return""end;local S=V[1]:lower()
local _,ad=P:match("^%s*(%S+)%s*(.-)%s*$")
a.curRest=(_ and _:lower()==S)and ad or nil
if Q and S~="watch"and S~="sudo"then for af=2,#V do
if V[af]=="--live"or
(V[af]=="-f"and x[S])then table.remove(V,af)
table.insert(V,1,"watch")S="watch"a.curRest=nil;break end end end;a.curCmd=S;if S~="why"then p.clearFailure(a)end;local T={}for af=2,#V do
T[#T+1]=V[af]end;a._plainPath=Q or false
local ae,Y=pcall(require,"computer")a.lastCommandAt=
ae and type(Y)=="table"and Y.uptime and Y.uptime()or nil;local U={}
local function R(af,ag)U[#U+1]={tostring(af),
ag or c.fg}if ag==c.error and S~="why"then
p.noteFailure(a,S,af)end;t()end
if O then local ah,af=O.path~=nil,O.lines
local ai=af and(#af==0 or
(#af==1 and af[1][1]==""))
local function ag(aj)
if ah then local am,al=p.eachLine(d,O.path,aj)if am then return al end
R("Cannot read: "..
O.path.. (al and" ("..
tostring(al)..")"or""),c.error)return nil end;local ak=-1
for al=1,#af do local am=tostring(af[al][1])ak=ak+#am+1
if
am:find("\n",1,true)then
for an in p.linesOf(am)do if aj(an)==false then return ak end end elseif aj(am)==false then return ak end end;return math.max(0,ak)end
if S=="cat"and#T==0 then if ai then return U end;if ah and i.cat then i.cat({O.path},R)
return U end
ag(function(aj)R(aj,c.fg)end)return U elseif S=="grep"and#T>=1 and
(not T[2]or(T[1]=="-i"and not T[3]))then local aj=T[1]=="-i"local ak=aj and T[2]:lower()or
T[1]
ag(function(al)if
(aj and al:lower()or al):find(ak,1,true)then R(al,c.fg)end end)return U elseif S=="wc"and not
(" "..table.concat(T," ")):find(" [^-]")then local al=p.wcArgs(T,R,c)if not
al then return U end;local aj,ak,am=0,0,""
local an=ag(function(ao)
aj,ak,am=aj+1,ak+p.wordsIn(ao),ao end)if not an then return U end
if not ah and am==""and aj>0 then aj=aj-1 end
R(p.wcText(al,aj.." lines",ak.." words",an.." bytes"),c.fg)return U elseif S=="head"or S=="tail"then local aj,ak=10,false
for am,al in ipairs(T)do
if al=="-n"then aj=
tonumber(T[am+1])or aj elseif al:match("^%-%d+$")then
aj=tonumber(al:sub(2))elseif T[am-1]~="-n"then ak=true end end
if not ak then aj=math.floor(aj)if ai or aj<1 then return U end;local am,al={},0
ag(function(an)
al=al+1;if S=="head"then R(an,c.fg)return al<aj end
am[(al-1)%aj+1]=an end)if S=="tail"then for an=math.max(1,al-aj+1),al do
R(am[(an-1)%aj+1],c.fg)end end;return U end end end;local W=i[S]
if W then local ai,ag=pcall(require,"shell.panels.commands")local ah=
ai and
type(ag)=="table"and ag.entry and ag.entry(S)or nil;local af=ah and
tonumber(ah.tier)or 0
if af>0 then local aj=
p.liveTier and p.liveTier(a)or 0
if aj<af then
local ak="Permission denied: '"..S..
"' needs "..
(p.tierName and
p.tierName(af)or("tier "..af)).."  [E-403 ERR_TIER_REQUIRED]"if p.fail then p.fail(a,ak,R)else R(ak,c.error)end
a.lastDenial={cmd=S,need=af,have=aj}return U end end end;local X=nil;local Z=false;local aa,ab=false,"drowsy"
if not W then
if a.roomForProgram then a.roomForProgram()end;local ag,af=false,nil
if p.mayHavePackages()then ag,af=pcall(require,y)end
if ag and af and af.getCommand then W=af.getCommand(S,a.cwd)Z=W~=nil
if W and
af.getCommandScreen then X=af.getCommandScreen(S)end
if W and af.getCommandFullscreen then aa=af.getCommandFullscreen(S)if
af.getCommandBackground then ab=af.getCommandBackground(S)end end end end;if W and aa and Q then if H(S,W,T,X,ab)then return{}end end;local function ac()
if
a.D and a.D.invalidate then pcall(a.D.invalidate)end end
if W then local ah=false
if X then
local al=X.mode=="min"and(a.W or 0)>=
X.width and(a.H or 0)>=X.height
if not al then local an,am=pcall(require,z)
if an and am and am.fitDisplay then
local ap,aq,ao=am.fitDisplay(a.displayIdx,{mode="size",w=X.width,h=X.height})if ap then ah=true end;if ao then R(ao,c.warning)end end end end;local ag,ai,af=R,nil,nil
if a._plainPath and a.programIO then ag,ai=a.programIO(R)end
if Z then local am,al=pcall(require,w)
af=
am and type(al)=="table"and al.current and al.current()or nil;if af then af.beforeRead,af.printTo=ai,ag end end;local aj,ak=pcall(W,T,ag)
if af then af.beforeRead,af.printTo=nil,nil end
if not aj and ak=="interrupted"then a.interrupted=true;R("^C",c.dim)elseif not aj then R(
v..tostring(ak),c.error)end;if Z then ac()end
if ah then local an,al=pcall(require,z)if an and al and al.restore then
pcall(al.restore,a.displayIdx)end
local ao,am=pcall(require,"shell.panels.state")
if ao and am and am.recomputeLayout then pcall(am.recomputeLayout,a)end end else local af=p.resolveProgram(d,S)
if af then
local ag=p.safeModeRefusal and p.safeModeRefusal(af)
if ag then if p.fail then p.fail(a,ag,R)else R(ag,c.error)end;return U end;local ah=d.readFile(af)
if ah then local aj,ak=nil,nil;local al,ai=false,nil;if p.mayHavePackages()then
al,ai=pcall(require,y)end;if
al and type(ai)=="table"and ai.capsForFile then aj,ak=ai.capsForFile(af)end
local ao,ap=a.programIO(R)
local am=G{name=af,pkgName=ak,caps=aj,stdout=ao,beforeRead=ap}
local an,aq=require("shell.progenv").load(ah,"="..af,am)if an then local ar,as=pcall(an,table.unpack(T))
p.reportProgramEnd(a,R,ar,as,v,am)ac()else
R("Compile error: "..tostring(aq),c.error)end end else local am,ak=pcall(require,"shell.panels.commands")local ai=am and ak.entry and
ak.entry(S)or nil
local ag,ah,aj,al=nil,nil,nil,nil
if not ai and p.mayHavePackages()then local ao,an=pcall(require,y)
if ao and type(an)==
"table"and an.commandFailure then
ag=an.commandFailure(S)if ag and _G._TOS and _G._TOS.pkgDispatchDisabled then
ah=p.safeModeText("'"..S.."'",an.ownerOfCommand(S))end
if
not ag and an.switchedOffCommand then aj,al=an.switchedOffCommand(S)end end end
if ah then if p.fail then p.fail(a,ah,R)else R(ah,c.error)end elseif aj then
R("'"..
S..
"' belongs to the package "..aj..", which is switched off.",c.error)
R("An administrator turns it on with:  "..al,c.dim)elseif ag then
R("'"..S.."' is installed but could not be loaded.  [E-802 ERR_CMD_UNLOADABLE]",c.error)R(tostring(ag),c.error)R(n(),c.dim)elseif ai then
R("'"..S..
"' could not be loaded.  [E-802 ERR_CMD_UNLOADABLE]",c.error)
local an="/tos/shell/panels/commands/"..ai.category..".lua"local ao=a.lastOut and a.lastOut[1]a.lastOut=nil
if d and d.exists and not
d.exists(an)then
R("It is not on this machine: "..an.." is not there.",c.dim)
R("The minimal system leaves it out. The full one needs a 2 MB drive.",c.dim)else if ao then R(ao,c.error)else
R("Its command group failed to load — check `log` for the reason.",c.dim)end;R(n(),c.dim)end else
R("Unknown command: "..S.."  [E-801 ERR_UNKNOWN_CMD]",c.error)local ap,an=pcall(p.resolvePath,a,V[1])local ao=ap and d and d.exists and
d.exists(an)
if ao and d.isDirectory(an)then
R("It is a folder: 'cd' goes there, 'ls' lists it.",c.dim)elseif ao then
R("There is a file of that name: 'run' runs a Lua program, 'open' opens a file.",c.dim)else R("Type 'help' for available commands.",c.dim)end end
if _G._TOS.audio then _G._TOS.audio.warning()end end end;return U end;local I=8
local f=b.showOutput or
function(O,P)a.lastOut=nil;a.outLines=nil;local Q=p.routeOutput(#O,I)
if
Q=="status"then a.lastOut=O[1]elseif Q=="inline"then a.outLines=O elseif Q=="tab"then local R=A()if R then
R.openViewTab(a,O,P or q,true)else a.outLines=O end end end
local function e(O)local P=a.lastOut
if type(P)=="table"and P[1]then
if P[2]==a.T.error and
a.curCmd~="why"then p.noteFailure(a,a.curCmd,P[1])end;O[#O+1]=P;a.lastOut=nil end;return O end
function a.programIO(O)local P=a._plainPath;local Q=P and b.liveLine or nil;local R=
P and b.echoLine or nil;local W,S=pcall(require,"computer")
local X=W and
type(S)=="table"and S.uptime or os.clock;local T=-1
local function U(Y,Z,_)
if Q then if Z==a.T.error and a.curCmd~="why"then
p.noteFailure(a,a.curCmd,Y)end;Q(Y,Z)t()else O(Y,Z or a.T.fg)
if R then
local aa=X()if _ or aa-T>=0.25 then T=aa;R(Y)end end end end;local V=nil
if P and b.inputRow then
V=function(Y)if Y~=""then U(Y,nil,true)end
local _,Z=pcall(require,"compat.term")
if _ and type(Z)=="table"then Z.setCursor(1,b.inputRow())end end end;return U,V end
local function J(O)local Q,T,R,P,S={},1,nil,1,nil
while P<=#O do local V=O:sub(P,P)
if V=="\\"and R~="'"then P=P+2 elseif R then if V==R then
R=nil end;P=P+1 elseif V=='"'or V=="'"then R=V;P=P+1 else local W=O:sub(P,P+1)
if W=="&&"or
W=="||"then local X=O:sub(T,P-1):match("^%s*(.-)%s*$")if X==
""then return nil,"nothing before "..W end
Q[#Q+1]={op=S,cmd=X}S,T,P=W,P+2,P+2 else P=P+1 end end end;local U=O:sub(T):match("^%s*(.-)%s*$")if S and U==""then return nil,"nothing after "..
S end
Q[#Q+1]={op=S,cmd=U}return Q end
local function K(O)local Q,S,P,R={},{},1,nil
while P<=#O do local T=O:sub(P,P)
if T=="\\"and R~="'"then Q[#Q+1]=T
P=P+1;T=O:sub(P,P)elseif R then if T==R then R=nil end elseif T=='"'or T=="'"then R=T elseif T==">"or T=="<"then local W=
O:match("^>>",P)or T;local X=O:match("^%s*()",P+#W)local U,V=X,nil
while
U<=#O do local Z=O:sub(U,U)
if Z=="\\"and V~="'"then U=U+1 elseif V then if Z==V then V=nil end elseif
Z=='"'or Z=="'"then V=Z elseif Z:find("[%s|<>]")then break end;U=U+1 end
local Y=table.concat(u(o(O:sub(X,U-1)))," ")if Y==""then return nil,W end;S[#S+1]=Y
T=W.." \1"..#S.."\1 "P=U-1 end;Q[#Q+1]=T;P=P+1 end;return table.concat(Q),S end
local L={cat=true,head=true,tail=true,grep=true,find=true,ls=true,wc=true,tree=true,du=true,type=true,dir=true}
local function M(P,O)local S=a.T;local R,Q,T={},{},false
for V,U in ipairs(O)do if type(U)~="table"then
U={tostring(U),S.fg}end
if U[2]==S.error and P~="log"then Q[#Q+1]=U else
R[#R+1]=U;if U[2]~=S.dim then T=true end end end;if#Q==0 then return R,Q,false end;if not T then return{},O,true end;if L[P]then
return R,Q,false end;return O,{},false end
local function g(P,O)a.curCmd=P:match("^%S+")p.clearFailure(a)
p.noteFailure(a,a.curCmd,O)a.lastOut={O,a.T.error}return{},q end
local function k(O,P)local Q=O:find("|",1,true)
local R=O:find("[>]")or O:find("<")
if Q or R then local U,V=pcall(require,"kernel.pipe")
if U then local Z,_=K(O)if not Z then
return g(O,
"Cannot run that line: no file name after ".._..".")end;local X=V.parse(Z)
for ac,ab in ipairs(X)do for ac,ad in ipairs({ab.stdin or
{},ab.stdout or{}})do
if ad.path then ad.path=
_[tonumber(ad.path:match("^\1(%d+)\1$"))]or ad.path end end end;local Y=nil;local aa,W={},{}
for ac,ab in ipairs(X)do
if ab.stdin and ab.stdin.type=="file"then
local ai=m(ab.stdin.path)if not p.canRead(a,ai)then return
g(O,"Cannot read: "..ab.stdin.path)end;if

not d.exists(ai)or(d.isDirectory and d.isDirectory(ai))then
return g(O,"No such file: "..ab.stdin.path)end;Y={path=ai}end
local ae=ab.stdout and ab.stdout.type=="file"and m(ab.stdout.path)local ad=j(ab.cmd,Y)if type(ad)~="table"then ad={}end;if ac==#X and
not ab.stdout then
if#W>0 then for aj,ai in ipairs(ad)do W[#W+1]=ai end;ad=W end;aa=ad;break end
local af,ag,ah=M(a.curCmd,e(ad))if a.interrupted then af,ag,ah={},ad,true end
for aj,ai in ipairs(ag)do W[#W+1]=ai end
if ah then
for ai=ac,#X do local aj=X[ai].stdout;if aj and aj.type=="file"then
W[#W+1]={"Nothing was written to "..
aj.path..".",c.warning}end end;return W,q end;Y={lines=af}
if ae then
if p.canWrite(a,ae)then local aj,ai;local ak={}
for am,an in ipairs(af)do ak[am]=an[1]end;if#af>0 then ak[#af+1]=""end;local al=table.concat(ak,"\n")
if
ab.stdout.append then aj,ai=d.appendFile(ae,al)else aj,ai=d.writeFile(ae,al)end;p.refreshBrowser(a)
if aj then
a.lastOut={"Output written to "..ab.stdout.path,c.highlight}else if d.isDirectory and d.isDirectory(ae)then
ai=ab.stdout.path.." is a folder"end
a.lastOut={"Not written: "..
tostring(ai or ab.stdout.path),c.error}end end;return W,q end end;return aa,q end end;local S=a._program;local T=j(O,nil,P)
if a._program and a._program~=S then return nil end;return T,O:match("^(%S+)")or q end
local function E(O)local P,Q=J(O)if not P then
g(O,"Cannot run that line: "..Q..".")end;return P end
local function F(O)local P,Q,R={},true,nil
for T,S in ipairs(O)do
if T==1 or(S.op=="&&"and Q)or(S.op=="||"and
not Q)then a.lastOut=nil
local U,W=k(S.cmd,false)U=U or{}R=R or W;local V=a.lastOut
Q=a.lastFailure==nil and not(type(V)=="table"and
V[2]==c.error)e(U)for Y,X in ipairs(U)do P[#P+1]=X end;if a.interrupted then break end end end;return P,R or q end;local h=0
local function N(O)a.lastOut=nil;a.interrupted=nil;D(a.T)local Q=E(O)if not Q then return end;local P,R;if#
Q==1 then P,R=k(O,true)else P,R=F(Q)end
if not P or a._runNext then return end;local S=package.loaded["compat.term"]
if
b.repaint and S and S._screenTaken and S._screenTaken()then b.repaint()end;f(p.expandBuf(a,e(P)),R)end
function a.execLine(O)a.lastOut=nil;local P=E(O)if not P then return e({})end;return e(
#P==1 and k(O,false)or F(P))end
local function l(O)a._runNext=nil;local P,Q=nil,nil;if a.habit and not a.notTyped then
P,Q=pcall(a.habit,a,O)end;N(O)if P and Q then pcall(Q)end
local R=a._runNext;a._runNext=nil;if not R then return end;h=h+1;local S;P=true;if h<5 then P,S=pcall(l,R)else
a.lastOut={"Stopped: these shortcuts open one another.",a.T.error}end;h=0
if not P then error(S,0)end end
pcall(function()if a.F.exists(p.homeOf(a).."/.helper.log")then
require("helper").watch(a)end end)
function a.execLines(O)local Q,P=f,{}a.notTyped=true
f=function(R)for T,S in ipairs(R)do P[#P+1]=S end end
for S,R in ipairs(O)do local T,U=pcall(l,R)if not T then
a.lastOut={v..tostring(U),c.error}end;e(P)end;f,a.notTyped=Q,nil;f(P,"login")end;a.execOne=j;return l end;return r