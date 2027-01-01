
local A,w,B,y,C="drop failed","no inventory component","no inventory on that side","requires inventory_controller","transposer"local z=require("kernel.hal")local D=require("compat.sides")
local p={}local q;local u;local s
local function r()local b,a=pcall(require,"kernel.process")if
b and a and a.current then local c=a.current()
if c and not
(c.caps and c.caps["peripheral.inventory"])then return nil end end
q=z.proxy("inventory_controller")u=not q and z.proxy(C)or nil
s=q and"ic"or u and C or nil;return s end
local function t(a)
if type(a)=="string"then local b=D[a:lower()]if not b then
return nil,"unknown side: "..a end;return b elseif
type(a)=="number"and a>=0 and a<=5 then return a end;return nil,"invalid side"end
local function x(a)a=tonumber(a)if not a or a~=a then return 64 end;a=math.floor(a)if a<
0 then a=0 end;return a end
local function v(a)a=tonumber(a)
if not a or a~=a then return nil,"invalid slot"end;a=math.floor(a)
if a<1 then return nil,"invalid slot (must be >= 1)"end;return a end
function p.size(a)if not r()then return nil,w end;local b,c=t(a)if not b then return nil,c end
local d=q or u;local e,f=pcall(d.getInventorySize,b)if not e then return nil,B end;return f end
function p.getSlot(a,b)if not r()then return nil,w end;local c,d=t(a)if not c then return nil,d end
local e=q or u;local f,g=pcall(e.getStackInSlot,c,b)
if not f then return nil,"failed to read slot"end;return g end
function p.getInternalSlot(a)if not r()or s~="ic"then return nil,y end
local b,c=pcall(q.getStackInInternalSlot,a)if not b then return nil,"failed to read internal slot"end;return c end
function p.list(a)if not r()then return nil,w end;local b,f=t(a)if not b then return nil,f end
local d=q or u;local g,e=pcall(d.getInventorySize,b)
if not g or not e then return nil,B end;local c={}
for h=1,e do local j,i=pcall(d.getStackInSlot,b,h)if j and i then
c[#c+1]={slot=h,name=
i.label or i.name or"?",count=i.size or i.count or 0}end end;return c end
function p.stacks(a)if not r()then return nil,w end;local b,g=t(a)if not b then return nil,g end
local c=q or u
local function e(j,i)if type(i)~="table"then return nil end;local k=
tonumber(i.size or i.count)or 0;if k<=0 then return nil end;local l=
i.name or i.label or"?"local m=tonumber(i.damage)or 0;return
{slot=j,id=l,label=
i.label or i.name or"?",count=k,max=tonumber(i.maxSize or i.maxDamage)or nil,damage=m,key=
l.."#"..tostring(m)}end
if c.getAllStacks then local j,i=pcall(c.getAllStacks,b)
if j and i then
local l,k=pcall(function()return i.getAll()end)
if l and type(k)=="table"then local m={}local n=k[0]~=nil
for o=n and 0 or 1,#k do local E=e(
n and(o+1)or o,k[o])if E then m[#m+1]=E end end;return m end end end;local h,f=pcall(c.getInventorySize,b)
if not h or not f then return nil,B end;local d={}
for j=1,f do local i,k=pcall(c.getStackInSlot,b,j)if i then local l=e(j,k)if l then
d[#d+1]=l end end end;return d end
function p.sides()if not r()then return{}end;local b=q or u;local a={}
local c={[0]="bottom","top","north","south","west","east"}
for d=0,5 do local f,e=pcall(b.getInventorySize,d)if
f and type(e)=="number"and e>0 then
a[#a+1]={side=d,name=c[d]or tostring(d),size=e}end end;return a end
function p.transfer(e,d,b,c,a)if not r()then return nil,w end;b=x(b)if c~=nil then local f,g=v(c)if not f then
return nil,"fromSlot: "..g end;c=f end
if a~=nil then
local f,g=v(a)if not f then return nil,"toSlot: "..g end;a=f end
if s==C then local f,h=t(e)if not f then return nil,h end;local g,i=t(d)if not g then return nil,i end
local j,k=pcall(u.transferItem,f,g,b,c,a)if not j then return nil,"transfer failed"end;return k end
if s=="ic"then local f,g=t(d)if not f then return nil,g end
if a then
local h,i=pcall(q.dropIntoSlot,f,a,b)if not h then return nil,A end;return i else local h,i=pcall(q.dropIntoSlot,f,1,b)if
not h then return nil,A end;return i end end;return nil,"no transfer method available"end
function p.suckFromSlot(a,b,c)if not r()or s~="ic"then return nil,y end;local d,f=t(a)if not d then
return nil,f end;local e,g=v(b)if not e then return nil,g end
local h,i=pcall(q.suckFromSlot,d,e,x(c))if not h then return nil,"suck failed"end;return i end
function p.dropIntoSlot(a,b,c)if not r()or s~="ic"then return nil,y end;local d,f=t(a)if not d then
return nil,f end;local e,g=v(b)if not e then return nil,g end
local h,i=pcall(q.dropIntoSlot,d,e,x(c))if not h then return nil,A end;return i end
function p.equip()if not r()or s~="ic"then return nil,y end;return q.equip()end;function p.available()return r()~=nil end;function p.getMode()r()return s end;function p.refresh()return
r()~=nil end;return p