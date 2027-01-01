local c,d="key_down","term.read in a coroutine"
return
function(a)
local C,b=pcall(require,"compat.term")
if not C or type(b)~="table"then return
a.skip("compat.term","does not load here: "..tostring(b))end
local j=coroutine.isyieldable and coroutine.isyieldable()
a.ok("coroutine.isyieldable() in kernel context is a boolean",type(j)=="boolean")
if a.note then
a.note("isyieldable() in kernel context: "..
tostring(j).." -- term.read at boot "..
(j and
"yields to the host; its bounded raw-pull branch is unreachable here"or"takes the bounded raw pull"))end;local o=b.screen()
a.ok("term.screen() is a real screen address",o~=nil and
component.type(o)=="screen")local D,p=pcall(b.gpu)
local q,r=pcall(function()return p.getResolution()end)
a.ok("term.gpu() answers with a usable proxy"..
(q and""or(" ("..tostring(r)..")")),
D and type(p)=="table"and q and type(r)=="number")local s=component.list("gpu")()
local k=s and component.proxy(s)
local t=k and type(k.set)=="table"and getmetatable(k.set)
a.ok("a raw GPU method here is a callable table, not a function",type(t)=="table"and t.__call~=nil)local E,u=pcall(b._gpuForCaps,{gpu=true})
a.ok("a display-cap term.gpu() wraps setBackground (marks the glass dirty)",
E and type(u)=="table"and type(u.setBackground)=="function")local v,w=b.getCursor()b.setCursor(7,3)local F,G=b.getCursor()
a.ok("setCursor/getCursor round-trip with no caller seat",
F==7 and G==3)b.setCursor(v,w)
if not(a.cfg and a.cfg.screen)then return
a.skip(d,"it draws: add screen=true to selftest.on")end
if type(coroutine.isyieldable)~="function"then return
a.skip(d,"this Lua has no coroutine.isyieldable, so term.read would wait for a real key")end;local I,i=pcall(require,"kernel.display")
local e=
I and type(i)=="table"and i.getGpu and i.getGpu()if not e or not e.get then
return a.skip(d,"no GPU, or gpu.get unavailable")end;local x,J=e.getResolution()local f=math.max(2,
J-6)local y={}for H=1,x do local O,P,Q,R=pcall(e.get,H,f)y[H]=
O and{ch=P,fg=Q,bg=R}or nil end
b.setCursor(1,f)
local g=coroutine.create(function()return b.read(nil,false)end)local z,K=coroutine.resume(g)
a.ok("term.read hands control back to its resumer while it waits (H-04)"..
(
z and""or(" (raised: "..tostring(K)..")")),z and
coroutine.status(g)=="suspended")
local l=component.list("keyboard")()or"selftest"local L={{c,l,104,35},{c,l,105,23},{c,l,13,28}}local h,m
for O,H in
ipairs(L)do if coroutine.status(g)~="suspended"then break end
local Q,P=coroutine.resume(g,table.unpack(H))if not Q then m=P;break end
if coroutine.status(g)=="dead"then h=P end end;if type(h)=="string"then h=h:gsub("\n$","")end
a.eq(
"term.read returns the line it was fed".. (
m and(" (raised: "..tostring(m)..")")or""),"hi",h)local N,A=pcall(e.get,1,f)local N,B=pcall(e.get,2,f)
a.ok(
"...and the glass shows what was typed (got "..tostring(A)..tostring(B)..")",
A=="h"and B=="i")b.setCursor(v,w)for H=1,x do local O=y[H]if O then
pcall(i.set,H,f,O.ch or" ",O.fg,O.bg)end end
local M,n=pcall(require,"kernel.screen")
if M and n and n.invalidateAll then pcall(n.invalidateAll)end end