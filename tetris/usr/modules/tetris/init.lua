local R=require("component")local I=require("computer")local K;do
local a,b=pcall(require,"shell.keys")K=a and b or nil end
local function S(b,a)if K and K.is then
return K.is("quit",b,a)end;return b==17 or a==68 or a==1 end;local function ab()
if K and K.label then local a=K.label("quit")if a~=""then return a end end;return"^Q"end;local Q={}local H=10
local J=20;local L=2;local P=18;local N=H*L+2;local M=J+2;local T=N+1+P;local U=M+2
local O={{{{0,1},{1,1},{2,1},{3,1}},{{2,0},{2,1},{2,2},{2,3}},{{0,2},{1,2},{2,2},{3,2}},{{1,0},{1,1},{1,2},{1,3}}},{{{1,0},{2,0},{1,1},{2,1}},{{1,0},{2,0},{1,1},{2,1}},{{1,0},{2,0},{1,1},{2,1}},{{1,0},{2,0},{1,1},{2,1}}},{{{1,0},{0,1},{1,1},{2,1}},{{1,0},{1,1},{2,1},{1,2}},{{0,1},{1,1},{2,1},{1,2}},{{1,0},{0,1},{1,1},{1,2}}},{{{1,0},{2,0},{0,1},{1,1}},{{1,0},{1,1},{2,1},{2,2}},{{1,1},{2,1},{0,2},{1,2}},{{0,0},{0,1},{1,1},{1,2}}},{{{0,0},{1,0},{1,1},{2,1}},{{2,0},{1,1},{2,1},{1,2}},{{0,1},{1,1},{1,2},{2,2}},{{1,0},{0,1},{1,1},{0,2}}},{{{0,0},{0,1},{1,1},{2,1}},{{1,0},{2,0},{1,1},{1,2}},{{0,1},{1,1},{2,1},{2,2}},{{1,0},{1,1},{0,2},{1,2}}},{{{2,0},{0,1},{1,1},{2,1}},{{1,0},{1,1},{1,2},{2,2}},{{0,1},{1,1},{2,1},{0,2}},{{0,0},{1,0},{1,1},{1,2}}}}
local V={[3]={0x00FFFF,0xFFFF00,0xFF00FF,0x00FF00,0xFF0000,0x5555FF,0xFF8800},[2]={0x55FFFF,0xFFFF55,0xFF55FF,0x55FF55,0xFF5555,0x5555FF,0xFFAA00},[1]={0xFFFFFF,0xFFFFFF,0xFFFFFF,0xFFFFFF,0xFFFFFF,0xFFFFFF,0xFFFFFF}}
local G={LEFT=203,RIGHT=205,UP=200,DOWN=208,SPACE=57,ESC=1,ENTER=28,Q=16,W=17,A=30,S=31,D=32,P=25,R=19,Z=44,X=45}local ac={{0,0},{-1,0},{1,0},{-2,0},{2,0},{0,-1}}
local W={100,300,500,800}
local function ad(a)return math.max(0.05,0.75- (a-1)*0.07)end
local function X(a,b,c)local d={}
for e=1,c do local f=true
for g=1,b do if a[e][g]==0 then f=false;break end end;if f then d[#d+1]=e end end;return d end
local function Y(b,c,a)if#a==0 then return end;local d={}for e,f in ipairs(a)do d[e]=f end
table.sort(d,function(e,f)return e>f end)for f,e in ipairs(d)do table.remove(b,e)end;for e=1,#a do local f={}
for g=1,c do f[g]=0 end;table.insert(b,1,f)end end;Q._test={fullRows=X,removeRows=Y}local ae=".tetris_hs"local af=5
local function Z()if type(fs)~="table"or not
fs.home then return nil end
local b,a=pcall(fs.home)if not b or type(a)~="string"then return nil end;if a=="/tmp"then
return nil end;return a.."/"..ae end
local function _()local b,a=pcall(require,"compat.serialization")if b and
type(a)=="table"then return a end;return nil end
local function aa(a)if not a or type(fs)~="table"then return{}end;if
not fs.exists(a)then return{}end;local c=fs.readFile(a)if not c then return{}end
local d=_()if not d then return{}end;local e=d.unserialize(c)local b={}
for g,f in ipairs(
type(e)=="table"and e or{})do
local function h(i)return
type(i)=="number"and math.tointeger(i)or nil end;if type(f)=="table"and h(f.score)then
b[#b+1]={score=h(f.score),lines=h(f.lines)or 0,level=
h(f.level)or 1,t=f.t}end end;return b end
local function ag(a,b)local c=_()if not a or type(fs)~="table"or not c then
return false,"nowhere to keep it"end;return
(fs.writeFileAtomic or fs.writeFile)(a,c.serialize(b))end
local function ah(a,b,c,d)local e=aa(a)
e[#e+1]={score=b,lines=c,level=d,t=math.floor(I.uptime())}
table.sort(e,function(f,g)return f.score>g.score end)while#e>af do e[#e]=nil end;return e,ag(a,e)end
local function ai(a)local A=R.list("gpu")()if not A then a("No GPU found.",0xFF0000)
return end;local b=R.proxy(A)local o,p=b.getResolution()
if
not o or not p then a("Cannot detect screen size.",0xFF0000)return end;local aq,s=pcall(b.getDepth)
if not aq or type(s)~="number"then s=1 end;local e=s<=1 and 1 or(s<=4 and 2 or 3)
if
o<T or p<U then
a(string.format("Screen too small: need %dx%d, have %dx%d.",T,U,o,p),0xFF6600)
a("A Tier 2+ screen (80×24 minimum) is required.",0xAAAAAA)return end
local i=
(e==1)and{fg=0xFFFFFF,dim=0xFFFFFF,border=0xFFFFFF,title=0xFFFFFF,highlight=0xFFFFFF}or
{fg=0xFFFFFF,dim=0xAAAAAA,border=e==2 and 0x55FFFF or 0x00FFFF,title=e==2 and 0xFFFF55 or 0xFFFF00,highlight=
e==2 and 0x55FF55 or 0x00FF00}
local g=e>=2 and
{tl="┌",tr="┐",bl="└",br="┘",h="─",v="│",DTL="╔",DTR="╗",DBL="╚",DBR="╝",DH="═",DV="║"}or
{tl="+",tr="+",bl="+",br="+",h="-",v="|",DTL="+",DTR="+",DBL="+",DBR="+",DH="=",DV="|"}local c={}
function c.set(az,aA,aB,ax,ay)if ax then b.setForeground(ax)end;if ay then
b.setBackground(ay)end;b.set(az,aA,aB)end
function c.fill(az,aA,aB,aC,aD,ax,ay)if ax then b.setForeground(ax)end;if ay then
b.setBackground(ay)end;b.fill(az,aA,aB,aC,aD or" ")end
function c.clear()c.fill(1,1,o,p," ",i.fg,0x000000)end;function c.fit(ax,ay)ax=tostring(ax or"")if#ax>ay then
return ax:sub(1,ay-1).."…"end
return ax..string.rep(" ",ay-#ax)end
local function B(ax,ay,aA,aC,aD,aB,az)aB=aB or{}local aF=
aB.border or i.border;local aE=aB.bg or 0x000000
local aI=az and g.DTL or g.tl;local aJ=az and g.DTR or g.tr;local aK=az and g.DBL or g.bl;local aL=az and
g.DBR or g.br;local aG=az and g.DH or g.h;local aH=
az and g.DV or g.v;c.fill(ax,ay,aA,aC," ",i.fg,aE)
c.set(ax,ay,aI..string.rep(aG,
aA-2)..aJ,aF,aE)
c.set(ax,ay+aC-1,aK..string.rep(aG,aA-2)..aL,aF,aE)for aM=ay+1,ay+aC-2 do c.set(ax,aM,aH,aF,aE)
c.set(ax+aA-1,aM,aH,aF,aE)end;if aD then local aM=" "..aD.." "
c.set(ax+math.floor((aA-
#aM)/2),ay,aM,aB.title or i.title,aE)end end;function c.box(ax,ay,az,aA,aB,aC)B(ax,ay,az,aA,aB,aC,false)end;function c.dbox(ax,ay,az,aA,aB,aC)
B(ax,ay,az,aA,aB,aC,true)end
local x={pull=function(ax)return I.pullSignal(ax)end}local q=V[e]or V[1]
local d={ghost=e>=3 and 0x1A1A3A or
(e==2 and 0x222255 or 0x555555),empty=0x000000,border=e>=2 and i.border or 0xFFFFFF,title=
e>=2 and i.title or 0xFFFFFF,text=i.fg,dim=i.dim,hi=e>=2 and i.highlight or 0xFFFFFF,score=
e==3 and 0xFFFF00 or(e==2 and 0xFFFF55 or 0xFFFFFF),danger=
e>=2 and 0xFF5555 or 0xFFFFFF}local ar=N+1+P
local r=math.max(1,math.floor((o-ar)/2)+1)
local k=math.max(1,math.floor((p-M)/2)+1)local C=r+1;local D=k+1;local E=r+N+1;local f=E+1;local h=k+1;local l=P-2;local F=Z()local function al(ax,ay)
return C+ax*L,D+ay end
local function t(ay,az,ax)local aA,aB=al(ay,az)
if e==1 then
b.setForeground(ax~=0 and 0xFFFFFF or 0x000000)b.setBackground(0x000000)
b.set(aA,aB,ax~=0 and"[]"or"  ")else b.setBackground(ax)b.fill(aA,aB,L,1," ")end end
local function as(ax,ay)local az,aA=al(ax,ay)if e==1 then b.setForeground(d.dim)
b.setBackground(d.empty)b.set(az,aA,"::")else b.setBackground(d.ghost)
b.fill(az,aA,L,1," ")end end;local function am(ax)
for ay=1,J do for az=1,H do t(az-1,ay-1,ax[ay][az])end end end
local function u(ax,ay,az,aA,aB)
for aD,aC in ipairs(O[ax][ay])do local aE,aF=az+aC[1],aA+
aC[2]if aF>=0 and aF<J and aE>=0 and aE<H then t(aE,aF,aB[aF+1][
aE+1])end end end
local function m(ax,ay,az,aA,aB,aC)
for aE,aD in ipairs(O[ax][ay])do local aF,aG=az+aD[1],aA+aD[2]
if
aG>=0 and aG<J and aF>=0 and aF<H then if aC then as(aF,aG)else t(aF,aG,aB)end end end end
local function an()c.clear()
c.box(r,k,N,M,"TETRIS",{border=d.border,bg=d.empty,title=d.title})
c.box(E,k,P,M,nil,{border=d.border,bg=d.empty})b.setBackground(d.empty)b.setForeground(d.score)
b.set(f,h,"SCORE")b.set(f,h+3,"LINES")b.set(f,h+6,"LEVEL")
b.set(f,h+9,"NEXT")local ax=h+14
if ax+5 <=k+M-1 then b.setForeground(d.dim)
b.set(f,ax,"LR/AD: move")b.set(f,ax+1,"U/W/X: rot")
b.set(f,ax+2,"Z: rot CCW")b.set(f,ax+3,"S/dn: soft")
b.set(f,ax+4,"SPC: drop")local az=ab()local ay="P:pause "..az..":quit"if#ay>l then
ay="P:pause ".. (
az:match("^(.-) / ")or az)..":quit"end
if#ay>l then ay="P:pause Q:quit"end;b.set(f,ax+5,ay)end end
local function v(ay,az,aA,ax)b.setBackground(d.empty)b.setForeground(d.text)
b.set(f,h+1,c.fit(tostring(ay),l))b.set(f,h+4,c.fit(tostring(az),l))
b.set(f,h+7,c.fit(tostring(aA),l))for aB=0,3 do b.setBackground(d.empty)
b.fill(f,h+10+aB,l,1," ")end
if ax then
for aC,aB in ipairs(O[ax][1])do
local aD=f+aB[1]*L;local aE=h+10+aB[2]if e==1 then b.setForeground(0xFFFFFF)
b.setBackground(d.empty)b.set(aD,aE,"[]")else b.setBackground(q[ax])
b.fill(aD,aE,L,1," ")end end end end;local function at()local ax={}
for ay=1,J do ax[ay]={}for az=1,H do ax[ay][az]=0 end end;return ax end
local function w(ax,ay,az,aA,aB)
for aD,aC in
ipairs(O[ay][az])do local aE,aF=aA+aC[1],aB+aC[2]if aE<0 or aE>=H then return false end;if aF>=
J then return false end;if aF>=0 and ax[aF+1][aE+1]~=0 then
return false end end;return true end
local function y(ax,ay,az,aA,aB)local aC=aB;while w(ax,ay,az,aA,aC+1)do aC=aC+1 end;return aC end;local j,n={},0
local function ao()
if n>=#j then j={1,2,3,4,5,6,7}for ax=#j,2,-1 do local ay=math.random(ax)
j[ax],j[ay]=j[ay],j[ax]end;n=0 end;n=n+1;return j[n]end
local function au()local aB=at()local aD,aE,aF=0,0,1;j,n={},0
math.randomseed(
math.floor(I.uptime()*7331)%2147483647)local ay,aA,az,ax,aC;local aI=ao()local aJ;local function aN()local aR=14
local aS=r+math.floor((N-aR)/2)local aT=k+math.floor(M/2)-1
c.dbox(aS,aT,aR,3,"PAUSED",{border=d.title,bg=d.empty})end;local function aL()
an()am(aB)v(aD,aE,aF,aI)
if ay then
if aC~=ax then m(ay,aA,az,aC,nil,true)end;m(ay,aA,az,ax,q[ay],false)end end
local function aO(aR,aS,aT,aU,aV)if aV~=aU then
u(aR,aS,aT,aV,aB)end;u(aR,aS,aT,aU,aB)if aC~=ax then
m(ay,aA,az,aC,nil,true)end;m(ay,aA,az,ax,q[ay],false)end
local function aP()ay=aI;aI=ao()aA=1;az=math.floor(H/2)-2;ax=-2
aC=y(aB,ay,aA,az,ax)return w(aB,ay,aA,az,ax)end
local function aM()local aS=q[ay]local aT=false
for aV,aU in ipairs(O[ay][aA])do local aW,aX=az+aU[1],ax+aU[2]if aX<
0 then aT=true elseif aX<J and aW>=0 and aW<H then aB[aX+1][aW+1]=aS
t(aW,aX,aS)end end;if aT then return false end;local aR=X(aB,H,J)
if#aR>0 then
for aW,aV in ipairs(aR)do
b.setBackground(0xFFFFFF)b.fill(C,D+aV-1,H*L,1," ")end;aJ=table.pack(x.pull(0.07))Y(aB,H,aR)local aU=#aR;aD=aD+ (W[aU]or
W[4])*aF;aE=aE+aU;aF=
math.floor(aE/10)+1;am(aB)end;if not aP()then return false end;v(aD,aE,aF,aI)if aC~=ax then
m(ay,aA,az,aC,nil,true)end;m(ay,aA,az,ax,q[ay],false)return true end
local function aK(aR,aS)if not w(aB,ay,aA,az+aR,ax+aS)then return false end
local aT,aU,aV,aW,aX=ay,aA,az,ax,aC;az=az+aR;ax=ax+aS;aC=y(aB,ay,aA,az,ax)aO(aT,aU,aV,aW,aX)
return true end
local function aQ(aR)local aS=((aA-1+aR)%4)+1
for aU,aT in ipairs(ac)do
if
w(aB,ay,aS,az+aT[1],ax+aT[2])then local aV,aW,aX,aY,aZ=ay,aA,az,ax,aC;aA=aS;az=az+aT[1]ax=ax+aT[2]
aC=y(aB,ay,aA,az,ax)aO(aV,aW,aX,aY,aZ)return true end end;return false end;if not aP()then return 0,0,1,false end;aL()local aG=I.uptime()local aH=false
while true do
local aV=ad(aF)local aS=I.uptime()
local aX=aH and 1.0 or math.max(0,aV- (aS-aG))local aT,aW,aU,aR;if aJ and aJ[1]then aT,aW,aU,aR=table.unpack(aJ,1,4)else
aT,aW,aU,aR=x.pull(aX)end;aJ=nil
if aT=="tos_focus"then aH=true;aL()
aN()aG=I.uptime()elseif aT=="key_down"then
if aR==G.Q or S(aU,aR)then return aD,aE,aF,true elseif aR==G.P then aH=not
aH;if aH then aN()else aL()end elseif not aH then
if aR==G.LEFT or aR==G.A then aK(-1,0)elseif aR==
G.RIGHT or aR==G.D then aK(1,0)elseif
aR==G.UP or aR==G.W or aR==G.X then aQ(1)elseif aR==G.Z then aQ(-1)elseif aR==G.DOWN or aR==G.S then if aK(0,1)then aD=aD+1
v(aD,aE,aF,aI)aG=I.uptime()else if not aM()then return aD,aE,aF,false end
aG=I.uptime()end elseif aR==G.SPACE then if aC~=ax then
u(ay,aA,az,aC,aB)end;u(ay,aA,az,ax,aB)
aD=aD+2*math.max(0,aC-ax)ax=aC;if not aM()then return aD,aE,aF,false end;aG=I.uptime()end end end;if not aH then aS=I.uptime()
if aS-aG>=aV then aG=aS;if not aK(0,1)then
if not aM()then return aD,aE,aF,false end end end end end end
local function ap(ay,az,aA,ax,aB)local aF=N;local aG=10;local aE=aF-4;local aC=r
local aD=k+math.floor((M-aG)/2)
c.dbox(aC,aD,aF,aG,"GAME OVER",{border=d.danger,bg=d.empty})b.setBackground(d.empty)b.setForeground(d.text)
b.set(aC+2,
aD+2,c.fit(string.format("Score: %d",ay),aE))
b.set(aC+2,aD+3,c.fit(string.format("Ln: %d  Lv: %d",az,aA),aE))
if ax and#ax>0 then b.setForeground(d.score)
b.set(aC+2,aD+4,c.fit(string.format("Best: %d",ax[1].score),aE))local aH=ay>0 and ay==ax[1].score and
(#ax==1 or ay>ax[2].score)if aH then
b.setForeground(d.hi)
b.set(aC+2,aD+5,c.fit("*NEW HIGH SCORE!*",aE))end end;if not aB then b.setForeground(d.danger)
b.set(aC+2,aD+6,c.fit("(score not saved)",aE))end
b.setForeground(d.dim)
b.set(aC+2,aD+7,c.fit("[R] Play Again",aE))b.set(aC+2,aD+8,c.fit("[Q] Quit",aE))end
local function av(...)ap(...)
while true do local ay,aA,az,ax=x.pull(120)
if ay=="tos_focus"then local aB,aC,aD=...an()
v(aB,aC,aD)ap(...)elseif ay=="key_down"then
if ax==G.R or ax==G.ENTER then return true end;if ax==G.Q or S(az,ax)then return false end elseif not ay then return false end end end
local aw,z=pcall(function()local ax=true
while ax do local ay,az,aA,aB=au()if aB then ax=false else local aC,aD=ah(F,ay,az,aA)
ax=av(ay,az,aA,aC,aD or not F)end end end)c.clear()if z=="interrupted"then error(z,0)end
if not aw then a("Tetris crashed: "..
tostring(z),0xFF0000)end end
local function aj(a)local b=Z()if not b then
a("Not logged in — no personal score file to read.",0xFF6600)return end
local c=b:match("^/home/([^/]+)/")or
b:match("^/([^/]+)/")or"?"local d=aa(b)
if#d==0 then
a("No high scores yet for "..c..".",0xAAAAAA)a("Play your first game:  tetris",0x555555)return end
a(string.format("  High scores — %s",c),0xFFFF00)a(string.rep("─",42),0x444444)
a(string.format("  %-3s  %-12s  %-8s  %s","#","SCORE","LINES","LEVEL"),0xAAAAAA)
for e,f in ipairs(d)do local g=(e==1)and" ★"or"  "
a(string.format("  %-3d  %-12d  %-8d  %d%s",e,f.score,f.lines,f.level,g),
e==1 and 0xFFFF00 or 0xFFFFFF)end end
local function ak(b,a)local c=b[1]
if c==nil then ai(a)elseif c=="scores"or c=="hs"then aj(a)elseif
c=="help"or c=="--help"or c=="-h"then a("=== Tetris ===",0xFFFF00)
a("",0xFFFFFF)
a("  tetris           Launch the game (requires T2+ screen, 80×24+)",0xFFFFFF)
a("  tetris scores    Show your personal high-score table",0xFFFFFF)a("",0xFFFFFF)a(" In-game controls:",0xAAAAAA)
a("  ← → / A D       Move left / right",0xFFFFFF)a("  ↑ / W / X       Rotate clockwise",0xFFFFFF)
a("  Z               Rotate counter-clockwise",0xFFFFFF)
a("  ↓ / S           Soft drop  (+1 pt per row)",0xFFFFFF)
a("  Space           Hard drop  (+2 pts per row)",0xFFFFFF)a("  P               Pause / unpause",0xFFFFFF)
a("  Q / Esc         Quit to shell",0xFFFFFF)a("",0xFFFFFF)a(" Scoring:",0xAAAAAA)
a("  1 line  = 100 × level    2 lines = 300 × level",0xFFFFFF)
a("  3 lines = 500 × level    4 lines = 800 × level  (Tetris!)",0xFFFFFF)
a("  Level increases every 10 lines; speed increases with level.",0xAAAAAA)a("",0xFFFFFF)
a(" High scores are stored in ~/.tetris_hs (one file per user).",0x555555)else
a("Unknown subcommand: "..tostring(c),0xFF6600)a("Usage: tetris [scores | help]",0xAAAAAA)end end;Q.commands={tetris=ak}return Q