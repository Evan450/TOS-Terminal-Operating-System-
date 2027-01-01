local n=require("component")local q=require("computer")
local o=require("logwall.view")local r=1
local function p(...)
if type(ipc)~="table"then return nil,"this TOS has no ipc; update TOS"end;return ipc.call("logwall",...)end;local m
do local a,b=pcall(require,"shell.keys")m=a and b or nil end
local function s(a,b)if m and m.is and m.is("quit",a,b)then return true end;return
a==17 or a==113 or b==68 or b==1 end
local function t()
local a=m and m.label and m.label("quit")or""return a~=""and a or"^Q"end
local function u(a)local e=n.list and n.list("gpu")()if not e then
a("No GPU found.",0xFF0000)return nil end;local f,b=pcall(n.proxy,e)if not f or not b then
a("Cannot open the GPU.",0xFF0000)return nil end;local c,d=b.getResolution()if not c or
c<40 or d<6 then
a(string.format("Screen too small: need 40x6, have %sx%s.",tostring(c),tostring(d)),0xFF6600)return nil end
local g,h=pcall(b.getDepth)local i=g and h==1;return b,c,d,i end
local function v(a)local b,c=p("status")
if not b then
a("logwalld: "..tostring(c),0xFF6600)if c=="not running"then
a("Start it with: service start logwalld  (admin)",0xAAAAAA)end;return end
a("logwalld: running, "..b.lines.." line(s) held",0x55FF55)
a("  this machine's log at "..tostring(b.min).." and up",0xFFFFFF)
a("  other machines' lines: "..
tostring(b.accept).." ("..b.peers.." heard)",0xFFFFFF)if b.walls>0 then
a("  feeding "..b.walls..
" wall(s), "..b.waiting.." line(s) waiting",0xFFFFFF)end
if b.problem then a("  problem: "..
tostring(b.problem),0xFF6600)end end
local function w(a)local c,e,h,k=u(a)if not c then return end;local d,f=0xFFFFFF,0x000000;local l=k and{d,d,d,d}or
{0xAAAAAA,0xFFFF55,0xFF5555,0xFF55FF}
local A=k and d or 0x55FFFF
local function y(C,D)pcall(c.setBackground,d)pcall(c.setForeground,f)
pcall(c.set,1,C,(
D..string.rep(" ",e)):sub(1,e))pcall(c.setBackground,f)end;local i=o.stream(c,e,2,h-2,f)local b,g
local function z()i.clear()y(1," LOG WALL")y(h,
" "..t().." or Q closes")b,g=nil,nil end;z()local function j(C)local D={}
for F,E in ipairs(o.wrap("-- "..C,e,3))do D[#D+1]={E,A}end;i.put(D)end
local function B(C)local D={}
for F,E in
ipairs(C)do for F,G in ipairs(o.rows(E,e))do
D[#D+1]={G,l[E.level]or l[1]}end end;i.put(D)end
while true do local C,E=p("since",b or 0,60)
if not C then if not g then
j("the logwalld service is "..tostring(E)..
(
E=="not running"and". An admin starts it with: service start logwalld"or""))end;g=true else
if
b and C.seq<b then j("the service was restarted")b=0;C=p("since",0,60)or
{lines={},seq=0,first=1}end;g=false;local F=C.lines[1]and C.lines[1].seq;if
b and b>0 and F and F>b+1 then
j((F-b-1).." lines went by too fast to show")end;B(C.lines)b=C.seq end;local D={q.pullSignal(r)}
if D[1]=="interrupted"or(D[1]=="key_down"and
s(D[3],D[4]))then break end;if D[1]=="tos_focus"then z()end end;pcall(c.setForeground,d)pcall(c.setBackground,f)
pcall(c.fill,1,1,e,h," ")end
local function x(a,b)local c=b or function(e)print(e)end;local d=a and a[1]if d==
"status"then return v(c)end
if d~=nil then
c("logwall           The log, scrolling, on the whole screen",0xFFFFFF)
c("logwall status    What the service shows and sends",0xFFFFFF)
c("Settings: /etc/logwall.cfg, then: service restart logwalld",0xAAAAAA)return end;return w(c)end;return{commands={logwall=x}}