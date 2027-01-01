local s=require("component")local p=require("computer")
local q=require("snake.logic")
local function u(a,b,c)local l=s.list and s.list("gpu")()if not l then
a("No GPU found.",0xFF0000)return nil end;local m,f=pcall(s.proxy,l)if not m or not f then
a("Cannot open the GPU.",0xFF0000)return nil end;local i,j=f.getResolution()
if not i or not
j then a("Cannot detect screen size.",0xFF0000)return nil end;if i<b or j<c then
a(string.format("Screen too small: need %dx%d, have %dx%d.",b,c,i,j),0xFF6600)return nil end
local n,k=pcall(f.getDepth)
local h=(n and type(k)=="number")and(k<=1 and 1 or
(k<=4 and 2 or 3))or 1
local d=(h==1)and
{fg=0xFFFFFF,dim=0xFFFFFF,border=0xFFFFFF,title=0xFFFFFF,hi=0xFFFFFF,warn=0xFFFFFF,bg=0x000000}or
{fg=0xFFFFFF,dim=0xAAAAAA,bg=0x000000,border=
h==2 and 0x55FFFF or 0x00FFFF,title=h==2 and 0xFFFF55 or 0xFFFF00,hi=h==2 and 0x55FF55 or 0x00FF00,warn=
h==2 and 0xFF5555 or 0xFF4040}
local g=
(h>=2)and{tl="┌",tr="┐",bl="└",br="┘",h="─",v="│"}or{tl="+",tr="+",bl="+",br="+",h="-",v="|"}local e={W=i,H=j,tier=h,T=d,BOX=g,gpu=f}function e.set(F,G,H,o,E)if o then
pcall(f.setForeground,o)end;if E then pcall(f.setBackground,E)end
pcall(f.set,F,G,H)end
function e.fill(F,G,H,I,J,o,E)if o then
pcall(f.setForeground,o)end;if E then pcall(f.setBackground,E)end;pcall(f.fill,F,G,H,I,
J or" ")end;function e.clear()e.fill(1,1,i,j," ",d.fg,d.bg)end
function e.box(o,E,F,H,G)
e.set(o,E,
g.tl..string.rep(g.h,F-2)..g.tr,d.border,d.bg)for I=1,H-2 do e.set(o,E+I,g.v,d.border,d.bg)
e.set(o+F-1,E+I,g.v,d.border,d.bg)end
e.set(o,E+H-1,g.bl..string.rep(g.h,F-2)..
g.br,d.border,d.bg)if G then
e.set(o+math.floor((F-#G-2)/2),E," "..G.." ",d.title,d.bg)end end;function e.centre(E,o,F)
e.set(math.max(1,math.floor((i-#o)/2)+1),E,o,F or d.fg,d.bg)end;return e end;local t=5;local v=".snake_hs"
local function w()
if not(fs and fs.home)then return nil end;local b,a=pcall(fs.home)
if not b or type(a)~="string"then return nil end;if a=="/tmp"then return nil end;return a.."/"..v end
local function x(a)if
not(fs and fs.exists and fs.exists(a))then return{}end;local d,c=pcall(fs.readFile,a)if not d or
type(c)~="string"then return{}end;local b={}
for e in
(c.."\n"):gmatch("(.-)\n")do local f,g=e:match("^(%d+)%s+(.*)$")if f and#f<=9 then
b[#b+1]={score=tonumber(f),when=g}end end;return b end
local function y(a,b)
if not(fs and fs.writeFile)then return nil,"no filesystem"end;local c={}
for h,g in ipairs(b)do if h>t then break end;c[#c+1]=tostring(g.score).." "..
tostring(g.when or"")end
local d,e,f=pcall(fs.writeFileAtomic or fs.writeFile,a,table.concat(c,"\n"))if d and e~=false then return true end
return nil,tostring(d and f or e)end
local function z(a,b)local c=x(a)
c[#c+1]={score=b,when=string.format("up %.0fs",p.uptime())}
table.sort(c,function(d,e)
return(d.score or 0)> (e.score or 0)end)while#c>t do c[#c]=nil end;return c,y(a,c)end;local r
do local a,b=pcall(require,"shell.keys")r=a and b or nil end;local function A(b,a)if r and r.is then return r.is("quit",b,a)end;return
b==17 or a==68 or a==1 end;local function B()
if
r and r.label then local a=r.label("quit")if a~=""then return a end end;return"^Q"end
local function C(b,a)
if a==200 then return"up"elseif
a==208 then return"down"elseif a==203 then return"left"elseif a==205 then return"right"elseif a==28 then return"enter"elseif A(b,a)then return"esc"end;if type(b)=="number"and b>0 and b<256 then return
string.char(b):lower()end;return nil end
local function D(b,a)a=a or print;local g,h=40,16;local e=u(a,g+4,h+6)if not e then return end;local d=e.T
math.randomseed(math.floor((
p.uptime()*1000)%2147483647))local I=function(M)return math.random(M)end;local n=math.floor(
(e.W-g)/2)local j=3;local c=q.newSnake(g,h)
q.placeFood(c,I)local F=(e.tier>=2)and"█"or"@"local G=
(e.tier>=2)and"▒"or"o"
local H=(e.tier>=2)and"♦"or"*"
local function o()e.clear()e.box(n-1,j-1,g+2,h+2,"Snake")
e.centre(1,"SNAKE",d.title)
e.set(2,e.H,"Arrows/WASD move · P pause · "..B().." quit",d.dim,d.bg)end;local function k()local M=string.format(" Score %d ",c.score)
e.set(e.W-#M-1,1,M,d.hi,d.bg)end;local function f(M,N,O,P)
e.set(n+M-1,j+N-1,O,P,d.bg)end;o()k()
for M,N in ipairs(c.body)do f(N.x,N.y,M==1 and F or G,
M==1 and d.hi or d.fg)end
if c.food then f(c.food.x,c.food.y,H,d.warn)end;local i=false;local l=p.uptime()+q.snakeDelay(0)
while true do local N=i and 1 or math.max(0,
l-p.uptime())
local M,Q,O,P=p.pullSignal(N)
if M=="tos_focus"then i=true;o()k()
e.centre(j+math.floor(h/2)," PAUSED ",d.warn)l=p.uptime()+q.snakeDelay(0)elseif M=="key_down"then local R=C(O,P)
if
R=="q"or R=="esc"then e.clear()return elseif R=="p"then i=not i
if i then
e.centre(j+math.floor(h/2)," PAUSED ",d.warn)else o()k()for S,T in ipairs(c.body)do
f(T.x,T.y,S==1 and F or G,S==1 and d.hi or d.fg)end;if c.food then
f(c.food.x,c.food.y,H,d.warn)end end;l=p.uptime()+q.snakeDelay(c.score)elseif
R=="up"or R=="w"then q.turn(c,"up")elseif R=="down"or R=="s"then q.turn(c,"down")elseif R=="left"or
R=="a"then q.turn(c,"left")elseif R=="right"or R=="d"then
q.turn(c,"right")end end
if not i and p.uptime()>=l then local R=c.body[#c.body]
local S=c.body[1]q.step(c,I)if not c.alive then break end;if not c.grew and R then
f(R.x,R.y," ",d.fg)end;if S then f(S.x,S.y,G,d.fg)end
local T=c.body[1]f(T.x,T.y,F,d.hi)
if c.grew then k()if c.food then
f(c.food.x,c.food.y,H,d.warn)end;pcall(p.beep,800,0.05)end;l=p.uptime()+q.snakeDelay(c.score)end end;pcall(p.beep,200,0.4)local J=w()local m,E;if J then m,E=z(J,c.score)else
m,E={{score=c.score}},true end
local function K()
local M=j+math.floor(h/2)-3;e.fill(n+5,M+1,g-10,6," ",d.fg,d.bg)
e.box(n+4,M,g-8,8,"Game Over")
e.centre(M+2,"Score: "..c.score.. (E and""or" (not saved)"),
E and d.hi or d.warn)e.centre(M+3,"Best scores",d.dim)for N=1,math.min(3,#m)do
e.centre(M+3+N,string.format("%d. %d",N,m[N].score),(
m[N].score==c.score)and d.hi or d.fg)end
e.centre(M+7,"Press any key",d.dim)end;K()local L=p.uptime()+1
while true do local N=L-p.uptime()local M;if N>0 then
M=p.pullSignal(N)else M=p.pullSignal()end
if M=="tos_focus"then o()k()K()elseif M==
"key_down"and p.uptime()>=L then break end end;e.clear()end;return{commands={snake=D}}