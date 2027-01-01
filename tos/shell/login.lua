local t,o,p,n,q="kernel.fs","key_down","password","string","username"
local l=require("computer")
local function m(a)
if coroutine.isyieldable and coroutine.isyieldable()then
local b=package.loaded["kernel.process"]if b and b.promptWait then return b.promptWait()end;return
coroutine.yield()end;return l.pullSignal(a or 0.5)end;local function k(a)local b=l.uptime()+a
while l.uptime()<b do m(b-l.uptime())end end
local function r()local x={}local a,C,b,D,h;local c,f;local u,i
do
local G,H=pcall(require,"kernel.i18n")if G then u=H end;local I,J=pcall(require,"kernel.ustr")if I then i=J end end
local function d(H,G,...)if u and u.t then return u.t(H,G,...)end;if select("#",...)>0 then
local I,J=pcall(string.format,G,...)if I then return J end end;return G end
local function g(G)if i then return i.width(G)end;return#tostring(G or"")end;local function v(G,H)if i then return i.fit(G,H)end
return tostring(G or""):sub(1,H)end
local function z(H,G)
local J=d("login.username","Username:")local K=d("login.password","Password:")
local I=math.max(g(J),g(K))local L=G-13;if I>L then I=L end;local M=H+2+I+1;local N=G- (2+I+1)-2
return J,K,I,M,N end
local function e(G,H)local K=a.getTheme()local J=K.bg;local _=K.fg;local P=K.border;local R=K.title;local N=K.dim
a.clear(J)local I=2
local U=a.fit((_G._TOS and _G._TOS.version)or"?",9)local X,L=pcall(require,"kernel.logo")
if
X and L and L.MARK and f>=20 and c>= (L.MARK_W+2)then local ab=
math.floor((c-L.MARK_W)/2)+1;for ac,ad in ipairs(L.MARK)do
a.set(ab,I+ac-1,ad,R,J)end;I=I+#L.MARK
local aa=L.TAGLINE.."  v"..U
a.set(math.floor((c-#aa)/2)+1,I,aa,N,J)I=I+2 elseif f>=20 then
a.set(math.floor(c/2)-12,I,"========================",P,J)
a.set(math.floor(c/2)-12,I+1,"    T O S  Login        ",R,J)
a.set(math.floor(c/2)-12,I+2,"  Terminal OS v"..U,N,J)
a.set(math.floor(c/2)-12,I+3,"========================",P,J)I=I+5 else
a.set(math.floor(c/2)-8,I,"=== TOS Login ===",P,J)I=I+2 end;local Q=math.min(40,c-4)local S=8
local O=math.floor((c-Q)/2)+1;local M=I+1;local T=K.panel_bg
a.dbox(O,M,Q,S,d("login.title","Authentication"),{bg=T,border=P,title=R})local Y,Z,V=z(O,Q)a.set(O+2,M+2,v(Y,V),N,T)
a.set(O+2,M+4,v(Z,V),N,T)
if G then local aa=H and K.error or K.highlight
local ab=math.floor((c-g(G))/2)a.set(math.max(1,ab),M+S+1,v(G,c-2),aa,J)end
if _G._TOS and _G._TOS.unsafeShutdown then
local aa=v(d("login.unsafe","! Last shutdown was unsafe (power loss) - data verified"),
c-2)local ab=K.warning or K.error
local ac=math.floor((c-g(aa))/2)a.set(math.max(1,ac),M+S+2,aa,ab,J)end
local W=d("login.hint","Enter credentials (Ctrl+Q to cancel)")
a.set(math.max(1,math.floor((c-g(W))/2)),f-1,W,N,J)return O,M,Q end
local function j(K,I,L,J,G,H)local M=a.getTheme()local O=(J==q)and(I+2)or(I+4)
local T,T,T,P,Q=z(K,L)local R=H and M.input_bg or M.panel_bg
local S=H and M.input_fg or M.dim;a.fill(P,O,Q,1," ",S,R)local N=G
if J==p then N=string.rep("*",#G)end;N=a.fit(N,Q-1)a.set(P,O,N,S,R)if H then
local U=P+math.min(#G,Q-1)a.set(U,O,"_",M.highlight,R)end end;local w=64
local function A(H,I,J,K,G)G=G or 20;local L=""
while true do j(H,I,J,K,L,true)local O,P,M,N=m(0.5)
if O==o then
if N==28 then return L elseif
N==14 then if#L>0 then L=L:sub(1,-2)end elseif
require("shell.quitkey").is(M,N,true)then return nil elseif M and M>=32 and M<127 and#L<G then
L=L..string.char(M)end elseif O=="clipboard"then local Q=M;if type(Q)==n then
L=(L..Q:gsub("[^\32-\126]","")):sub(1,G)end end end end
local function B(G,H)
G=(type(G)==n and G~="")and G or"root"H=type(H)==n and H or""local I=a.getTheme()local V=I.bg
local K=I.panel_bg;a.clear(V)local Q=math.min(50,c-4)local T=12;local M=
math.floor((c-Q)/2)+1
local J=math.floor((f-T)/2)+1
a.dbox(M,J,Q,T,"First Boot Setup",{bg=K,border=I.title,title=I.title})a.set(M+2,J+2,"Welcome to TOS!",I.highlight,K)
a.set(M+2,J+
3,"Please set a new password for "..G..".",I.dim,K)a.set(M+2,J+5,"New password:",I.dim,K)
a.set(M+2,J+7,"Confirm:",I.dim,K)local N=M+16;local P=Q-18;local L,O;local U=0
local function R(W)local X=l.uptime()
if not W and X<U then return false end;U=X+1;local Y=b.getUser and b.getUser(G)return
Y~=nil and not Y.firstBoot end
local function S()a.fill(M+2,J+9,Q-4,2," ",I.dim,K)
a.set(M+2,J+9,("Set at another screen. Log in with it."):sub(1,
Q-4),I.highlight,K)k(2)return false end
while true do a.fill(N,J+5,P,1," ",I.input_fg,I.input_bg)
a.set(N,J+5,"_",I.highlight,I.input_bg)L=""
while true do a.fill(N,J+5,P,1," ",I.input_fg,I.input_bg)local Z=math.min(#L,
P-1)
a.set(N,J+5,string.rep("*",Z),I.input_fg,I.input_bg)a.set(N+Z,J+5,"_",I.highlight,I.input_bg)
local ab,ac,Y,aa=m(0.5)if R()then return S()end
if ab==o then
if aa==28 then break elseif aa==14 then if#L>0 then L=L:sub(1,-2)end elseif Y and
Y>=32 and Y<127 and#L<w then L=L..string.char(Y)end end end;O=""
while true do a.fill(N,J+7,P,1," ",I.input_fg,I.input_bg)local Z=math.min(#O,
P-1)
a.set(N,J+7,string.rep("*",Z),I.input_fg,I.input_bg)a.set(N+Z,J+7,"_",I.highlight,I.input_bg)
local ab,ac,Y,aa=m(0.5)if R()then return S()end
if ab==o then
if aa==28 then break elseif aa==14 then if#O>0 then O=O:sub(1,-2)end elseif Y and
Y>=32 and Y<127 and#O<w then O=O..string.char(Y)end end end;local X=Q-4
local function W(Y,Z)local aa,_={},""
for ab in tostring(Y):gmatch("%S+")do local ac=(_=="")and ab or
(_.." "..ab)
if#ac<=X then _=ac else
if _~=""then aa[#aa+1]=_ end;_=(#ab<=X)and ab or ab:sub(1,X)end end;if _~=""then aa[#aa+1]=_ end;for ab=0,1 do
a.fill(M+2,J+9+ab,X,1," ",I.dim,K)
if aa[ab+1]then a.set(M+2,J+9+ab,aa[ab+1],Z,K)end end end
if#L<6 then W("Password must be 6+ characters!",I.error)elseif L~=O then
W("Passwords don't match! Try again.",I.error)elseif R(true)then return S()else local Y,Z=b.changePassword(G,G,H,L)
if Y then
W("Password set! Starting TOS...",I.highlight)k(1.5)return true else local _=tostring(Z)
if _:lower():find("read%-only")or
_G._TOS_ROOT_READONLY then
W("Disk is READ-ONLY — install to a writable drive (install.lua).",I.error)k(4)else W("Error: ".._,I.error)end end end;a.fill(N,J+5,P,1," ",I.input_fg,K)
a.fill(N,J+7,P,1," ",I.input_fg,K)k(1.5)end end
local function E(G,H,I)local J=a.getTheme()
local K=d("login.guest","F2: Guest access")local L=G+math.floor((I-g(K))/2)a.set(math.max(1,L),
H+9,K,J.dim,J.bg)end
local function y(G)
local H=(_G._TOS and _G._TOS.securefs)or nil
if not H then pcall(function()H=require(t)end)end;if not H then return end;local I=nil;if b and b.getSession and G then
I=b.getSession(G)end
local K,J=pcall(require,"shell.tutorial")if K and J.shouldShow(H,I)then
J.run({D=a,F=H,U=b,st=G,W=c,H=f})end end
function x.roomKeeper()local G={}for H in pairs(package.loaded)do G[H]=true end
return
function()local I,J,H=package.loaded["kernel.hal"],
512*1024,0;if not I or I.freeMemory(J)>=J then
return end;for K in
pairs(_G._TOS and _G._TOS.shellPIDs or{})do H=H+1 end;for K in pairs(package.loaded)do
if
H<2 and not G[K]and K:find("^shell%.")then package.loaded[K]=nil end end end end
local function F()
if next(_G._TOS and _G._TOS.shellPIDs or{})then return end;local G,H=package.loaded["kernel.hal"],256*1024;local I=G and
G.freeMemory(H)<H
for J in pairs(package.loaded)do if
J:find("^shell%.panels%.commands%.")or I and J:find("^shell%.panels")then package.loaded[J]=
nil end end end
function x.run(G)F()a=G.display;C=G.event;b=G.users;D=G.proc;h=G.log;c,f=a.getSize()
local L=b.getUser("root")
if L and L.firstBoot then
local P=b.login("root","root",{setCurrent=false})
if P then local Q=B("root","root")
if Q then
if b.promoteAfterFirstBoot then
local R,S=b.promoteAfterFirstBoot(P)if not R and h then
h.warn("auth","First-boot promotion refused: "..tostring(S))end else local R=b.getSession(P)if R then
R.firstBoot=nil end end;y(P)return P end;if b.logout then pcall(b.logout,P)end end end
local M=b.guestEnabled and b.guestEnabled()or false;local I={2,5,15,60}local K="/var/lib/login_backoff.dat"local H={}local J={}
do
local Q,P=pcall(require,t)local R,S=pcall(require,"kernel.serialize")
if
Q and R and P.exists(K)then local T=P.readFile(K)
if T then
local V,U=pcall(S.decode,T,{maxBytes=8192})
if
V and type(U)=="table"and type(U.fails)=="table"then
for X,W in pairs(U.fails)do if
type(X)==n and type(W)=="number"and W>=0 then H[X]=math.floor(W)end end;if type(U.lastFailTs)=="table"then
for W,d in pairs(U.lastFailTs)do if type(W)==n and
type(d)=="number"then J[W]=d end end end end end end end
local function N()local Q,P=pcall(require,t)
local R,S=pcall(require,"kernel.serialize")if not(Q and R)then return end;if not P.exists("/var/lib")then
pcall(P.makeDirectory,"/var/lib")end
pcall(P.writeFile,K,S.encode({fails=H,lastFailTs=J}))end
local function O(P)local Q=H[P]or 0;return I[math.min(Q,#I)]or I[#I]end
while true do local R,S,T=e()if M then E(R,S,T)end;j(R,S,T,p,"",false)local P=nil;local U=false
local V=false;local Q=""
while true do j(R,S,T,q,Q,true)local Y,Z,W,X=m(0.5)
if Y==o then
if X==28 then P=Q;break elseif X==14 then if#Q>0 then
Q=Q:sub(1,-2)end elseif require("shell.quitkey").is(W,X,true)then
V=true;break elseif X==60 and M then U=true;break elseif W and W>=32 and W<127 and#Q<20 then Q=Q..
string.char(W)end elseif Y=="clipboard"then
if type(W)==n then Q=Q..W:sub(1,20-#Q)end end end
if U then
e(d("login.guest_auth","Logging in as Guest..."),false)local W,X=b.guestLogin()
if W then local Y=b.getSession(W)
e(d("login.welcome_guest","Welcome, Guest!"),false)
if _G._TOS and _G._TOS.audio then _G._TOS.audio.confirm()end;k(1)y(W)return W else e(X or"Guest login failed",true)
if
_G._TOS and _G._TOS.audio then _G._TOS.audio.error()end;k(2)end elseif V then
e(d("login.retry","Enter to retry, F10 to shut down"),false)
while true do local X,Y,Y,W=m(1)if X==o then
if W==28 then break elseif W==68 then return nil,"shutdown"end end end elseif P==""then j(R,S,T,q,P,false)local X=A(R,S,T,p,w)
local Y,W=pcall(require,"shell.colophon")
if Y and W and W.isTrigger(P,X)then
pcall(W.run,{W=c,H=f,theme=a.getTheme(),clear=function(Z)a.clear(Z)end,set=function(Z,_,aa,ab,ac)
a.set(Z,_,aa,ab,ac)end,pull=function(Z)return(m(Z))end,sleep=k,uptime=l.uptime,width=g})end elseif P and P~=""then j(R,S,T,q,P,false)local W=A(R,S,T,p,w)
if W then
e(d("login.authenticating","Authenticating..."),false)local X,Y=b.login(P,W,{setCurrent=false})
if X then H[P]=0;J[P]=nil;N()
local Z=b.getSession(X)
if not Z then
e(d("login.session_error","Session error - please retry"),true)k(2)else
local _=d("login.welcome","Welcome, %s!",Z.displayName or P)e(_,false)if _G._TOS and _G._TOS.audio then
_G._TOS.audio.confirm()end;k(1)if Z.firstBoot then B(P,W)end;y(X)return X end else H[P]=(H[P]or 0)+1;J[P]=l.uptime()N()local Z=O(P)
local _=(Y or
d("login.failed","Login failed")).. (
Z>2 and d("login.wait"," — wait %ds",Z)or"")e(_,true)if _G._TOS and _G._TOS.audio then
_G._TOS.audio.error()end;if h and h.warn then
h.warn("auth",string.format("Failed login for %q (consecutive %d, backoff %ds)",P,H[P],Z))end;k(Z)end end end end end;return x end;local s=r()s.new=r;return s