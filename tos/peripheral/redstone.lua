local p,n="bundled not supported","no redstone component"
local q=require("kernel.hal")local r=require("compat.sides")local j={}
local function l()
local b,a=pcall(require,"kernel.process")
if b and a and a.current then local c=a.current()if not c then return true end;if c.caps and
c.caps["peripheral.redstone"]then return true end;return false,
"peripheral.redstone cap required"end;return true end
local function k()local b,a=pcall(require,"kernel.process")
if b and a and a.current then
local c=a.current()if c and
not(c.caps and c.caps["peripheral.redstone"])then return nil end end;return q.proxy("redstone")end
local function m(a)
if type(a)=="string"then local b=r[a:lower()]if not b then
return nil,"unknown side: "..a end;return b elseif
type(a)=="number"and a>=0 and a<=5 then return a end;return nil,"invalid side (expected 0-5 or name)"end
local function o(a)if type(a)=="number"then return a end
if type(a)=="string"then
local c,b=pcall(require,"compat.colors")if c and b[a:lower()]then return b[a:lower()]end;return nil,
"unknown color: "..a end;return nil,"invalid color"end
function j.getInput(a)local d,e=l()if not d then return nil,e end;local b=k()if not b then return nil,n end
local c,f=m(a)if not c then return nil,f end;return b.getInput(c)end
function j.getOutput(a)local d,e=l()if not d then return nil,e end;local b=k()if not b then return nil,n end
local c,f=m(a)if not c then return nil,f end;return b.getOutput(c)end
function j.setOutput(b,a)local f,c=l()if not f then return nil,c end;local d=k()if not d then return nil,n end
local e,c=m(b)if not e then return nil,c end
a=math.max(0,math.min(15,math.floor(a or 0)))d.setOutput(e,a)return true end
function j.getComparatorInput(a)local d,e=l()if not d then return nil,e end;local b=k()
if not b then return nil,n end;local c,f=m(a)if not c then return nil,f end;return b.getComparatorInput(c)end
function j.getBundledInput(a,b)local d,h=l()if not d then return nil,h end;local e=k()
if not e then return nil,n end;local f,i=m(a)if not f then return nil,i end;local g,s=o(b)if not g then return nil,s end
local d,t=pcall(e.getBundledInput,f,g)if not d then return nil,p end;return t end
function j.getBundledOutput(a,b)local d,h=l()if not d then return nil,h end;local e=k()
if not e then return nil,n end;local f,i=m(a)if not f then return nil,i end;local g,s=o(b)if not g then return nil,s end
local d,t=pcall(e.getBundledOutput,f,g)if not d then return nil,p end;return t end
function j.setBundledOutput(b,c,a)local d,h=l()if not d then return nil,h end;local e=k()
if not e then return nil,n end;local f,i=m(b)if not f then return nil,i end;local g,s=o(c)if not g then return nil,s end
a=math.max(0,math.min(255,math.floor(
a or 0)))local d,t=pcall(e.setBundledOutput,f,g,a)
if not d then return nil,p end;return true end
function j.pulse(b,a)local c=30;a=tonumber(a)or 0.5;if a~=a then a=0.5 end;if a<0 then a=0 end;if
a>c then a=c end;local d,e=j.setOutput(b,15)if not d then return nil,e end
if os.sleep then
os.sleep(a)else require("computer").pullSignal(a)end;j.setOutput(b,0)return true end
function j.status()local c,d=l()if not c then return nil,d end;local a=k()if not a then return nil,n end
local e={"bottom","top","back","front","right","left"}local b={}for f=0,5 do
b[#b+1]={name=e[f+1],input=a.getInput(f),output=a.getOutput(f)}end;return b end;function j.available()return k()~=nil end
function j.refresh()return k()~=nil end;return j