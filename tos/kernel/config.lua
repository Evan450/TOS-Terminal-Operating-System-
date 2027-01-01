local m,n="computer","tablet"local p=require(m)
local o=require("kernel.serialize")local i={}local k="/etc/tos.cfg"
local l={device=m,hostname="tos",compactUI=false,screenRes="auto",screenColsPerBlock=10,screenRowsPerBlock=4,powerProfile="balanced",lowBatWarn=15,critBatWarn=5,showBattery=false,autoLockout=true,maxAttempts=5,sessionTimeout=0,guestAccess=false,accountAdmins=false,encryptComms=true,listenPort=42,internet=true,internetMaxKB=64,internetTimeout=15,headless=false,rackSlot=0,autoServices=true,timeSlices=true,verbose=false,timezone=0}local j={}
function i.init(a)i._fs=a;for g,h in pairs(l)do j[g]=h end;local b,d=o.loadFile(a,k)
if
b~=nil and type(b)~="table"then b,d=nil,"it is not a table"end
i.damaged=not b and d and tostring(d)or nil;if b then for g,h in pairs(b)do j[g]=h end end
local c=require("component")
local function f()local g=c.list(n)()if g then return n end
local h=c.list("gpu")()~=nil;local q=c.list("screen")()~=nil;local r=
c.list("keyboard")()~=nil
if not h and not q and not r then return"server"end;return m end;local e=f()j.device=e;if e==n then j.showBattery=true;if
b==nil or b.powerProfile==nil then j.powerProfile="save"end elseif e=="server"then
j.headless=true end
return true end
function i.save()local a=i._fs
if
i.damaged and a and a.setAside and a.exists(k)then local d,e=a.setAside(k)
if not d then return false,k..
" cannot be read and could not be kept: "..tostring(e)end end;local b,c=o.saveFile(a,k,j)if b then i.damaged=nil end;return b,c end
function i.get(a)if j[a]~=nil then return j[a]end;return l[a]end;function i.set(a,b)j[a]=b end
function i.getAll()local a={}for b,c in pairs(j)do a[b]=c end;return a end;function i.isTablet()return j.device==n end;function i.isHeadless()
return j.headless==true end
function i.deviceType()return j.device or m end;function i.reset(a)j[a]=l[a]end;i.DEFAULTS=l;return i