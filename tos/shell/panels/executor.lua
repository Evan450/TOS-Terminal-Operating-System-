
local w,x,y,t,z,p="Error: ","compat.term","kernel.pkg","kernel.process","kernel.screen","output"local o=require("shell.panels.helpers")local r=nil;local function A()if r==nil then
local a,b=pcall(require,"shell.panels.editor")r=a and b or false end
return r or nil end
local s=function()end
do local b,a=pcall(require,t)if b and a and a.yieldCooperative then
s=a.yieldCooperative end end;local q={}
local u={ps=true,df=true,mem=true,uptime=true,log=true,net=true,battery=true,lsdev=true}q.LIVE_SHORT=u
local function B(a,b)if not a:find("$",1,true)then return a end
local d,c,f,e={},1,#a,false
while c<=f do local h=a:sub(c,c)if h=="'"then e=not e end;local g,i
if h=="$"and not e then
g=a:match("^%$([%a_][%w_]*)",c)if g then i=c+#g else g=a:match("^%${([%a_][%w_]*)}",c)
if g then i=c+#g+2 end end end;local j=g and b(g)
if j~=nil then d[#d+1]=tostring(j)c=i+1 else d[#d+1]=h;c=c+1 end end;return table.concat(d)end
local function v(a)local f,c={},nil;local b,d=1,#a;local function e(h,i)
if i>=h then c=c or{}c[#c+1]=a:sub(h,i)end end;local function g()
if c then f[#f+1]=table.concat(c)c=nil end end
while b<=d do local h=a:sub(b,b)
if h==" "or h=="\t"then
g()b=b+1 elseif h=="'"then c=c or{}b=b+1;local i=a:find("'",b,true)if i then e(b,i-1)b=i+1 else
e(b,d)b=d+1 end elseif h=='"'then c=c or{}b=b+1;local i=b;while
b<=d and a:sub(b,b)~='"'do
if a:sub(b,b)=='\\'and b<d then e(i,b-1)e(b+1,b+1)b=b+2;i=b else b=b+1 end end;e(i,b-1)if b<=d then
b=b+1 end elseif h=='\\'and b<d then c=c or{}e(b+1,b+1)b=b+2 else c=c or{}local i=b
b=b+1
while b<=d do local j=a:sub(b,b)if
j==" "or j=="\t"or j=="'"or j=='"'or j=="\\"then break end;b=b+1 end;e(i,b-1)end end;g()return f end;q._tokenize=v
function q.build(a,b)local d=a.F;local c=a.T;local f=b.rp;local k=b.makeProgramEnv;local l=b.C
local function m(F,G,H,E,I)
local S,J=pcall(require,t)
if not S or type(J)~="table"or not J.spawn then return false end;local L=a.displayIdx;if not L then return false end
local Q=J.current and J.current()local O=Q and Q.pid;if not O then return false end;local T,K=pcall(require,z)K=
T and K or nil;local P=false
if E and K and K.fitDisplay then
local W=E.mode=="min"and(a.W or 0)>=
E.width and(a.H or 0)>=E.height;if not W then
local X=K.fitDisplay(L,{mode="size",w=E.width,h=E.height})P=X~=nil end end;local N={}
local function U(W,X)N[#N+1]={tostring(W),X or c.fg}end;local M
M=J.spawn("prog:"..F.."@"..L,function()local Y,Z=pcall(G,H,U)if not Y then
N[#N+1]={w..tostring(Z),c.error}end
if P and K and K.restore then pcall(K.restore,L)end
if a._program and a._program.pid==M then a._program=nil end;local _,W=pcall(require,"shell.panels.tabs")if _ and W then
for ab,aa in
ipairs(a.tabs or{})do if aa.type=="program"and aa.pid==M then aa.pid=nil
pcall(W.close,a,ab)break end end end;if a.D and
a.D.invalidate then pcall(a.D.invalidate)end;if#N>0 then
a.outLines=o.expandBuf(a,N)end;local X=J.get and J.get(O)if X and
X.state~=J.STATE.DEAD then
J.setForeground(O,L,{kernel=true});(J.signalKernel or
J.signal)(O,"tos_focus")end end,{priority=3,source="user",principal=
o.sessionOf and o.sessionOf(a)or nil,token=a.st,display=L,background=I})if not M then if P and K and K.restore then pcall(K.restore,L)end;return
false end
a._program={pid=M,name=F,seat=L}local V,R=pcall(require,"shell.panels.tabs")if V and R then
pcall(R.create,a,"program",F,{pid=M,seat=L,prog=F,live=true})end;a.suspendIdleDraw=true;if
a.D and a.D.invalidate then pcall(a.D.invalidate)end
J.setForeground(M,L,{kernel=true})return true end
local function g()local E=package.loaded["kernel.bootcfg"]
local F=type(E)=="table"and
E.belowFloor and E.belowFloor()
if F then return
string.format("This machine has %d KB and TOS needs %d KB: add memory.",F,E.FLOOR_KB)end;return"Free some memory (close tabs, or reboot) and try again."end
local function e(F,E,G)
do local W,U=pcall(require,"kernel.env")local X,V=pcall(require,t)
if W and
type(U)=="table"and U.read then
local Y=X and type(V)=="table"and
V.current and V.current()or nil;F=B(F,function(Z)return U.read(Y,Z)end)end end;local K=v(F)if#K==0 then return""end;K=o.expandAlias(a,K)
if#K==0 then return""end;local H=K[1]:lower()local P,T=F:match("^%s*(%S+)%s*(.-)%s*$")
a.curRest=(
P and P:lower()==H)and T or nil
if G and H~="watch"then
for U=2,#K do if
K[U]=="--live"or(K[U]=="-f"and u[H])then table.remove(K,U)table.insert(K,1,"watch")H="watch"a.curRest=
nil;break end end end;a.curCmd=H;if H~="why"then o.clearFailure(a)end;local J={}for U=2,#K do
J[#J+1]=K[U]end;a._plainPath=G;local M={}local function I(U,V)
M[#M+1]={tostring(U),V or c.fg}
if V==c.error and H~="why"then o.noteFailure(a,H,U)end;s()end
if E and#E>0 then
if
H=="cat"and#J==0 then
for U in(E.."\n"):gmatch("(.-)\n")do I(U,c.fg)end;return M elseif H=="grep"and#J>=1 and
(not J[2]or(J[1]=="-i"and not J[3]))then local U=J[1]=="-i"
local V=U and J[2]:lower()or J[1]
for W in E:gmatch("([^\n]*)\n?")do if
(U and W:lower()or W):find(V,1,true)then I(W,c.fg)end end;return M elseif H=="wc"and#J==0 then local U,V,W=0,0,#E;for X in E:gmatch("\n")do U=U+1 end;if
E:sub(-1)~="\n"then U=U+1 end;for X in E:gmatch("%S+")do V=V+1 end
I(string.format(" %d lines  %d words  %d bytes",U,V,W),c.fg)return M elseif H=="head"or H=="tail"then local U,V=10,false;for X,W in ipairs(J)do
if W=="-n"then U=
tonumber(J[X+1])or U elseif W:match("^%-%d+$")then U=tonumber(W:sub(2))elseif
J[X-1]~="-n"then V=true end end
if not
V then local W={}
for Y in(E.."\n"):gmatch("(.-)\n")do W[#W+1]=Y end
local X=H=="head"and 1 or math.max(1,#W-U+1)for Y=X,math.min(#W,X+U-1)do I(W[Y],c.fg)end;return M end end end;local L=l[H]
if L then local X,V=pcall(require,"shell.panels.commands")local W=
X and
type(V)=="table"and V.entry and V.entry(H)or nil;local U=W and
tonumber(W.tier)or 0
if U>0 then local Y=
o.liveTier and o.liveTier(a)or 0
if Y<U then
local Z="Permission denied: '"..
H.."' needs "..
(
o.tierName and o.tierName(U)or("tier "..U)).."  [E-403 ERR_TIER_REQUIRED]"if o.fail then o.fail(a,Z,I)else I(Z,c.error)end
a.lastDenial={cmd=H,need=U,have=Y}return M end end end;local N=nil;local O=false;local Q,R=false,"drowsy"
if not L then local V,U=false,nil;if o.mayHavePackages()then
V,U=pcall(require,y)end
if V and U and U.getCommand then L=U.getCommand(H)
O=L~=nil
if L and U.getCommandScreen then N=U.getCommandScreen(H)end
if L and U.getCommandFullscreen then Q=U.getCommandFullscreen(H)if
U.getCommandBackground then R=U.getCommandBackground(H)end end end end;if L and Q and G then if m(H,L,J,N,R)then return{}end end
local function S()if a.D and
a.D.invalidate then pcall(a.D.invalidate)end end
if L then local V=false
if N then
local Z=N.mode=="min"and(a.W or 0)>=N.width and
(a.H or 0)>=N.height
if not Z then local aa,_=pcall(require,z)
if aa and _ and _.fitDisplay then
local ac,ad,ab=_.fitDisplay(a.displayIdx,{mode="size",w=N.width,h=N.height})if ac then V=true end;if ab then I(ab,c.warning)end end end end;local W,U=I,nil
if a._plainPath and a.programIO then local Z,_=a.programIO(I)W=Z
if O then
local ab,aa=pcall(require,t)U=
ab and type(aa)=="table"and aa.current and aa.current()or nil;if U then
U.beforeRead=_ end end end;local X,Y=pcall(L,J,W)if U then U.beforeRead=nil end;if not X then
I(w..tostring(Y),c.error)end;if O then S()end
if V then local aa,Z=pcall(require,z)if
aa and Z and Z.restore then pcall(Z.restore,a.displayIdx)end
local ab,_=pcall(require,"shell.panels.state")
if ab and _ and _.recomputeLayout then pcall(_.recomputeLayout,a)end end else local U=o.resolveProgram(d,H)
if U then
local V=o.safeModeRefusal and o.safeModeRefusal(U)
if V then if o.fail then o.fail(a,V,I)else I(V,c.error)end;return M end;local W=d.readFile(U)
if W then local Y,Z=nil,nil;local _,X=false,nil;if o.mayHavePackages()then
_,X=pcall(require,y)end;if
_ and type(X)=="table"and X.capsForFile then Y,Z=X.capsForFile(U)end
local ac,ad=a.programIO(I)
local aa=k{name=U,pkgName=Z,caps=Y,stdout=ac,beforeRead=ad}local ab,ae=load(W,"="..U,"t",aa)if ab then
local af,ag=pcall(ab,table.unpack(J))o.reportProgramEnd(a,I,af,ag,w,aa)S()else
I("Compile error: "..tostring(ae),c.error)end end else local Y,W=pcall(require,"shell.panels.commands")local X=Y and W.entry and
W.entry(H)or nil;local V=nil;if not X and
o.mayHavePackages()then local _,Z=pcall(require,y)
if _ and type(Z)=="table"and
Z.commandFailure then V=Z.commandFailure(H)end end
if V then
I("'"..H..
"' is installed but could not be loaded.  [E-802 ERR_CMD_UNLOADABLE]",c.error)I(tostring(V),c.error)I(g(),c.dim)elseif X then
I("'"..H..
"' could not be loaded.  [E-802 ERR_CMD_UNLOADABLE]",c.error)
if a.lastOut and a.lastOut[1]then I(a.lastOut[1],c.error)
a.lastOut=nil else
I("Its command group failed to load — check `log` for the reason.",c.dim)end;I(g(),c.dim)else
I("Unknown command: "..H.."  [E-801 ERR_UNKNOWN_CMD]",c.error)I("Type 'help' for available commands.",c.dim)end
if _G._TOS.audio then _G._TOS.audio.warning()end end end;return M end;local n=8
local h=b.showOutput or
function(E,F)a.lastOut=nil;a.outLines=nil;local G=o.routeOutput(#E,n)
if
G=="status"then a.lastOut=E[1]elseif G=="inline"then a.outLines=E elseif G=="tab"then local H=A()if H then
H.openViewTab(a,E,F or p,true)else a.outLines=E end end end;local function i(E)local F=a.lastOut
if type(F)=="table"and F[1]then E[#E+1]=F;a.lastOut=nil end;return E end
function a.programIO(E)
local F=a._plainPath;local G=F and b.liveLine or nil
local H=F and b.echoLine or nil;local M,I=pcall(require,"computer")local N=
M and type(I)=="table"and I.uptime or os.clock;local J=-1
local function K(O,P,Q)
if G then
if
P==a.T.error and a.curCmd~="why"then o.noteFailure(a,a.curCmd,O)end;G(O,P)s()else E(O,P or a.T.fg)if H then local R=N()
if Q or R-J>=0.25 then J=R;H(O)end end end end;local L=nil
if F and b.inputRow then
L=function(O)if O~=""then K(O,nil,true)end
local Q,P=pcall(require,x)
if Q and type(P)=="table"then P.setCursor(1,b.inputRow())end end end;return K,L end
local function C(E)local G,J,I,F,H={},1,nil,1,nil
while F<=#E do local L=E:sub(F,F)
if I then if L==I then I=nil end;F=F+1 elseif L=='"'or
L=="'"then I=L;F=F+1 else local M=E:sub(F,F+1)
if M=="&&"or M=="||"then
local N=E:sub(J,F-1):match("^%s*(.-)%s*$")if N==""then return nil,"nothing before "..M end
G[#G+1]={op=H,cmd=N}H,J,F=M,F+2,F+2 else F=F+1 end end end;local K=E:sub(J):match("^%s*(.-)%s*$")if H and K==""then return nil,"nothing after "..
H end
G[#G+1]={op=H,cmd=K}return G end
local function j(E,F)local G=E:find("|",1,true)
local H=E:find("[>]")or E:find("<")
if G or H then local K,L=pcall(require,"kernel.pipe")
if K then local N=L.parse(E)
local M=nil;local O={}
for Q,P in ipairs(N)do
if P.stdin and P.stdin.type=="file"then
local T=f(P.stdin.path)if not o.canRead(a,T)then
a.lastOut={"Cannot read: "..P.stdin.path,c.error}return{},p end;M=
d.exists(T)and d.readFile(T)or nil;if not M then
a.lastOut={"No such file: "..P.stdin.path,c.error}return{},p end;M=M:gsub("\n$","")end;local S=e(P.cmd,M)local R={}
for U,T in ipairs(S)do R[#R+1]=type(T)=="table"and T[1]or
tostring(T)end;M=table.concat(R,"\n")
if
P.stdout and P.stdout.type=="file"then local T=f(P.stdout.path)
if o.canWrite(a,T)then local U,V
if P.stdout.append then
U,V=d.appendFile(T,M.."\n")else U,V=d.writeFile(T,M.."\n")end;o.refreshBrowser(a)if U then
a.lastOut={"Output written to "..P.stdout.path,c.highlight}else
a.lastOut={"Not written: "..tostring(V or P.stdout.path),c.error}end end;return{},p end;if Q==#N then O=S end end;return O,p end end;local I=a._program;local J=e(E,nil,F)
if a._program and a._program~=I then return nil end;return J,E:match("^(%S+)")or p end
local function D(E)a.lastOut=nil;local F,K=C(E)if not F then
a.lastOut={"Cannot run that line: "..K..".",c.error}return end
if#F==1 then local M,N=j(E,true)
if not M then return end;local L=package.loaded[x]
if b.repaint and L and L._screenTaken and
L._screenTaken()then b.repaint()end;h(o.expandBuf(a,i(M)),N)return end;local G,H,I={},true,nil
for M,L in ipairs(F)do
if M==1 or(L.op=="&&"and H)or(L.op=="||"and
not H)then a.lastOut=nil
local N,P=j(L.cmd,false)N=N or{}I=I or P;local O=a.lastOut
H=a.lastFailure==nil and not(type(O)=="table"and
O[2]==c.error)i(N)for R,Q in ipairs(N)do G[#G+1]=Q end end end;local J=package.loaded[x]
if b.repaint and J and J._screenTaken and
J._screenTaken()then b.repaint()end;h(o.expandBuf(a,G),I or p)end;a.execOne=e;return D end;return q