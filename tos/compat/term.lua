local A=require("kernel.display")
local function G()
local b,a=pcall(require,"kernel.glass")return
b and type(a)=="table"and a.behind()and a or nil end
local function E()if G()then return end;local b,a=pcall(require,"kernel.screen")
if b and a and
a.invalidateAll then pcall(a.invalidateAll)end;if A.invalidateColors then pcall(A.invalidateColors)end end;local T=require("computer")local F=require("component")local z={}
local U={x=1,y=1,blink=false}local K={}local H=nil
local function L()if H==nil then local b,a=pcall(require,"kernel.screen")
H=(b and type(a)==
"table")and a or false end;return H or nil end
local function M()local a=L()if not(a and a.callerSeat)then return nil end
local b,c=pcall(a.callerSeat)return b and c or nil end;local function B()local b=M()if b==nil then return U end;local a=K[b]
if not a then a={x=1,y=1,blink=false}K[b]=a end;return a end;local function I()
local a=M()if a==nil then return nil end;local c=L()local d,b=pcall(c.seatDevices,a)
return(d and
type(b)=="table")and b or{}end
local N={}
local function O(a)local b={}
function b.getSize()local d,c,e=pcall(a.getResolution)if
d and type(c)=="number"then return c,e end;return A.getSize()end;function b.set(c,d,e)pcall(a.set,c,d,e)end;function b.fill(c,d,e,f,g)
pcall(a.fill,c,d,e,f,g or" ")end
function b.clear()local d,e=b.getSize()
local c=A.getTheme and A.getTheme()
pcall(a.setBackground,c and c.bg or 0x000000)pcall(a.fill,1,1,d,e," ")end
function b.scrollUp(c,d)local e,f=b.getSize()c,d=c or 1,d or f;if d-c<1 then return end;pcall(a.copy,1,c+1,e,d-c,0,
-1)
pcall(a.setBackground,0x000000)pcall(a.setForeground,0xFFFFFF)
pcall(a.fill,1,d,e,1," ")end;function b.getGpu()return a end;return b end
local function C()local a=I()if not(a and a.gpu)then return A end;local c=G()
if c then
local g,f=pcall(F.proxy,a.gpu)if g and f then return O(c.over(f))end end
local d,e=pcall(function()return A.getGpu().address end)if d and e==a.gpu then return A end;local b=N[a.gpu]
if not b then
local g,f=pcall(F.proxy,a.gpu)if not(g and f)then return A end;b=O(f)N[a.gpu]=b end;return b end;function z.isAvailable()return true end
function z.getViewport()return C().getSize()end;function z.clear()C().clear()local a=B()a.x,a.y=1,1;if not G()then a.taken=true end
E()end;function z._screenTaken()local a=B()
local b=a.taken==true;a.taken=nil;return b end;function z.setCursor(a,b)local d=B()d.x=math.floor(
tonumber(a)or 1)
d.y=math.floor(tonumber(b)or 1)end;function z.getCursor()local a=B()
return a.x,a.y end
function z.setCursorBlink(a)B().blink=not not a end;function z.getCursorBlink()return B().blink end;local J=".[\128-\191]*"
local function P(a)local b=#a>1 and
rawget(_G,"unicode")return
b and b.charWidth and b.charWidth(a)or 1 end
local function D(a,b)local d,c=b.getSize()a.x,a.y=1,a.y+1;while type(c)=="number"and a.y>c do
b.scrollUp(1,c)a.y=a.y-1 end end
function z.write(a,b)a=tostring(a)local f=C()local i,k=f.getSize()local d=B()local j=nil;local e=nil;local function g()
if e and
#e>0 then f.set(j,d.y,table.concat(e))e=nil;j=nil end end
for c in a:gmatch(J)do
if c=="\n"then g()D(d,f)elseif
c=="\r"then g()d.x=1 elseif c=="\t"then g()local l=8- ((d.x-1)%8)local h=string.rep(" ",math.min(l,
i-d.x+1))if#h>0 and d.x<=i then
f.set(d.x,d.y,h)d.x=d.x+#h end else local h=P(c)if d.x+h-1 >i and b then
g()D(d,f)end;if d.x+h-1 <=i and d.y<=k then
if not e then j=d.x;e={}end;e[#e+1]=c;d.x=d.x+h end end end;g()E()end;function z.clearLine()local a=C()local c=a.getSize()local b=B()a.fill(1,b.y,c,1," ")
b.x=1;E()end
local Q={set=true,fill=true,copy=true,bitblt=true,setBackground=true,setForeground=true,setPaletteColor=true,setResolution=true,setViewport=true,setDepth=true,bind=true,setActiveBuffer=true,allocateBuffer=true,freeBuffer=true,freeAllBuffers=true}
local function R()local b=nil
pcall(function()b=C().getGpu()end)if b then return b end;local c=I()local a
if c then a=c.gpu else a=F.list("gpu")()end;if not a then return nil end;local d,e=pcall(F.proxy,a)if d then return e end;return nil end
local function V(a)if type(a)=="function"then return true end;local b=type(a)=="table"and
getmetatable(a)return
type(b)=="table"and b.__call~=nil end
local function S(a)if not R()then return nil end
return
setmetatable({},{__index=function(c,b)
if Q[b]and not a then return
function()return false,"gpu."..
b.." requires a display capability"end end;local d=R()if not d then return nil end;local e=d[b]
if V(e)then
if Q[b]then return
function(...)local f=G()if f then return
f.over(d)[b](...)end;local g=table.pack(d[b](...))
E()return table.unpack(g,1,g.n)end end;return function(...)return d[b](...)end end;return e end,__newindex=function()
error("term.gpu() proxy is read-only",2)end,__metatable=false})end;function z.gpu()return S(false)end;function z._gpuForCaps(a)
local b=(a and
(a["gpu"]or a["display"]))and true or false;return S(b)end
function z.screen()local a=I()if a then
return a.screen end;local b=F.list("screen")()return b end
local function W()
if coroutine.isyieldable and coroutine.isyieldable()then
local a=package.loaded["kernel.process"]
if a and a.asProgram then return a.asProgram(coroutine.yield)end;return coroutine.yield()end;return T.pullSignal(0.5)end
local function X(c,a,d,b)if a==nil then a=true end;local e=""local f=B()local h,i=f.x,f.y;local g=C()
local l=g.getSize()
local function j()f.x=h;f.y=i;local n,m=e,0
if b then local q,p=e:gsub(J,"")n,m=string.rep(b,p),p else for p in
e:gmatch(J)do m=m+P(p)end end;local o=l-h+1;if o>0 then g.fill(h,i,o,1," ")end;g.set(h,i,n)f.x=
h+m end;local k=nil
while true do if k~=e then j()k=e end;local m=table.pack(W())local n=m[1]
if
n=="key_down"then local o=m[3]or 0;local p=m[4]or 0
if o==13 or o==10 then if a then D(f,g)end;if b then
local q=e.."\n"e=""
pcall(function()if type(collectgarbage)=="function"then
collectgarbage("collect")end end)return q end;return
e.."\n"elseif o==8 or p==14 then
e=e:gsub("[^\128-\191][\128-\191]*$","")elseif o==3 then if a then D(f,g)end;return nil elseif o==4 then if#e==0 then return nil end elseif o>=32 and o~=127 and o<=
0x10FFFF then e=e..utf8.char(o)end elseif n=="tos_interrupt"then if a then D(f,g)end;return nil elseif n=="clipboard"then local o=m[3]
if o then
o=o:gsub("\0","")local p=o:find("\n",1,true)if p then e=e..o:sub(1,p-1)j()
if a then D(f,g)end;return e.."\n"else e=e..o end end end end end;function z.read(a,b,c,d)local e=X(a,b,c,d)E()return e end;return z