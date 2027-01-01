local p,l="invalid tank","no robot component"local q=require("kernel.hal")
local r=require("compat.sides")local j={}
local function k()local b,a=pcall(require,"kernel.process")if
b and a and a.current then local c=a.current()
if c and not
(c.caps and c.caps["peripheral.robot"])then return nil end end;return
q.proxy("robot")end
local function m(a)if a==nil then return 3 end
if type(a)=="string"then local b=r[a:lower()]if not b then return nil,
"unknown side: "..a end;return b elseif type(a)=="number"and
a>=0 and a<=5 then return a end;return nil,"invalid side"end
local function n(a)a=tonumber(a)
if not a or a~=a then return nil,"invalid slot"end;a=math.floor(a)
if a<1 then return nil,"invalid slot (must be >= 1)"end;return a end
function j.forward()local a=k()if not a then return nil,l end;return a.move(3)end
function j.back()local a=k()if not a then return nil,l end;return a.move(2)end
function j.up()local a=k()if not a then return nil,l end;return a.move(1)end
function j.down()local a=k()if not a then return nil,l end;return a.move(0)end
function j.turnLeft()local a=k()if not a then return nil,l end;return a.turn(false)end
function j.turnRight()local a=k()if not a then return nil,l end;return a.turn(true)end;local function o(a)if a==nil then return nil end;return m(a)end
function j.swing(c,a,b)
local e=k()if not e then return nil,l end;local d,h=m(c)if not d then return nil,h end;local g,i=o(a)if
a~=nil and not g then return nil,i end;if g or b then return
e.swing(d,g or d,b and true or false)end;return e.swing(d)end
function j.use(d,a,b,c)local g=k()if not g then return nil,l end;local e,i=m(d)if not e then return nil,i end
local h,s=o(b)if b~=nil and not h then return nil,s end
if c~=nil then local f=tonumber(c)if
not f or f~=f or f<0 then return nil,"invalid duration"end;return g.use(e,h or e,
a and true or false,f)end
if h or a then return g.use(e,h or e,a and true or false)end;return g.use(e)end
function j.place(c,a,b)local e=k()if not e then return nil,l end;local d,h=m(c)if not d then return nil,h end
local g,i=o(a)if a~=nil and not g then return nil,i end;if g or b then return
e.place(d,g or d,b and true or false)end;return e.place(d)end;function j.detect(a)local b=k()if not b then return nil,l end;local c,d=m(a)if not c then return nil,d end;return
b.detect(c)end
function j.drop(a,b)
local c=k()if not c then return nil,l end;local d,e=m(a)if not d then return nil,e end;return
c.drop(d,b or 64)end
function j.suck(a,b)local c=k()if not c then return nil,l end;local d,e=m(a)if not d then return nil,e end;return c.suck(d,
b or 64)end
function j.select(a)local b=k()if not b then return nil,l end
if a==nil then return b.select()end;local c,d=n(a)if not c then return nil,d end;return b.select(c)end
function j.count(a)local b=k()if not b then return nil,l end;if a~=nil then local c,d=n(a)
if not c then return nil,d end;return b.count(c)end;return
b.count(b.select())end
function j.space(a)local b=k()if not b then return nil,l end;if a~=nil then local c,d=n(a)
if not c then return nil,d end;return b.space(c)end;return
b.space(b.select())end
function j.inventorySize()local a=k()if not a then return nil,l end;return a.inventorySize()end
function j.inventory()local a=k()if not a then return nil,l end;local c=a.inventorySize()local b={}for d=1,c
do local e=a.count(d)if e>0 then
b[#b+1]={slot=d,count=e,space=a.space(d)}end end
return b end
function j.durability()local a=k()if not a then return nil,l end;if a.durability==nil then return nil,
"robot component has no durability()"end
local c,b,d=pcall(a.durability)if not c then return nil,tostring(b)end;if b==nil then
return nil,d or"no tool equipped"end;return b end;function j.compare(a)local b=k()if not b then return nil,l end;local c,d=m(a)if not c then return nil,d end;return
b.compare(c)end
function j.compareTo(a)
local b=k()if not b then return nil,l end;local c,d=n(a)if not c then return nil,d end;return
b.compareTo(c)end
function j.transferTo(b,a)local c=k()if not c then return nil,l end;local d,f=n(b)
if not d then return nil,f end
if a~=nil then local e=tonumber(a)
if not e or e~=e or e<0 then return nil,"invalid count"end;return c.transferTo(d,math.floor(e))end;return c.transferTo(d)end
function j.tankCount()local a=k()if not a then return nil,l end;return a.tankCount()end
function j.selectTank(a)local b=k()if not b then return nil,l end;local c,d=n(a)
if not c then return nil,p end;return b.selectTank(c)end
function j.tankLevel(a)local b=k()if not b then return nil,l end;if a~=nil then local c=n(a)
if not c then return nil,p end;return b.tankLevel(c)end;return
b.tankLevel()end
function j.tankSpace(a)local b=k()if not b then return nil,l end;if a~=nil then local c=n(a)
if not c then return nil,p end;return b.tankSpace(c)end;return
b.tankSpace()end
function j.getLightColor()local a=k()if not a then return nil,l end;return a.getLightColor()end
function j.setLightColor(a)local c=k()if not c then return nil,l end;local b=tonumber(a)if not b or b~=b then return nil,
"invalid colour"end;return
c.setLightColor(math.floor(b))end
function j.name()local a=k()if not a then return nil,l end;return a.name()end;function j.available()return k()~=nil end
function j.refresh()return k()~=nil end;return j