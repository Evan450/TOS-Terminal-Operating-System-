local d={}local e=2000;local f=16
function d.newRequest()return math.random(1,0x7FFFFFFF)end
function d.send(h,a,i,b,c,g)local l=require("kernel.net.protocol")local k=b[c]
local j=g~=nil and math.max(1,math.ceil(
#k/e))or 1
for m=1,j do local n={}for q,r in pairs(b)do n[q]=r end;n.req=g;if j>1 then n.part,n.parts,n[c]=m,j,k:sub((m-1)*e+1,m*
e)end
local o,p=h.send(a,l.makePacket(i,n,{to=a}))if not o then return false,p end end;return true end
function d.once(b,c,g,a,h,i)local j,k={},false
return
b.on(g,function(l,m)if k or m~=c then return end;local n=type(l.payload)=="table"and
l.payload or{}if n.req~=nil and
n.req~=h then return end
if n.parts~=nil then
if

type(n.parts)~="number"or n.parts>f or type(n.part)~="number"or type(n[a])~="string"then return end;j[n.part]=n[a]for o=1,n.parts do if not j[o]then return end end
n[a]=table.concat(j,"",1,n.parts)end;k=true;i(n)end)end;return d