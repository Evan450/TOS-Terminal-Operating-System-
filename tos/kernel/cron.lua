local F,J,G="kernel.users","number","string"local K=require("computer")
local H=require("kernel.serialize")local w={}local z="/etc/cron.dat"local v={}local C={}local x=1;local y=nil;local u=nil;local A=nil;local B=nil
local D=nil
local L={["fs.read"]=true,["fs.write"]=true,["compat.io"]=true,["component"]=true}
local function M(a)if not a then return nil end;local b=nil;local c,d=pcall(require,F)if c then b=d end
if
a.user and b then
if b.sessionFor then local e=b.sessionFor(a.user)if e then return e end end;if b.getUser and b.createSession then local e=b.getUser(a.user)if e then
return b.createSession(e)end end end
if _G._TOS and _G._TOS.bootSession then return _G._TOS.bootSession end
if b and b.kernelSession then return b.kernelSession()end;return nil end;local function N(a)local b=require("kernel.sandbox")
return b.build({caps=L,session=a})end
local function I(b,a)if math.type(b)~="integer"then return
"its ID is not a whole number"end
if type(a)~="table"then return
"it is a "..type(a)..", not a table"end
if type(a.interval)~=J then return"it has no interval"end;if type(a.script)~=G then return"it has no script"end end
function w.init(a)if B and A then pcall(A.cancelTimer,B)B=nil end;y=a.fs
u=a.log;A=a.event;local b,c=H.loadFile(y,z)D=nil;v,C,x={},{},1;if
b~=nil and type(b)~="table"then b,c=nil,"it is not a table"end;if
b and b.jobs~=nil and type(b.jobs)~="table"then
b,c=nil,"its jobs are not a table"end
if b then
x=math.tointeger(b.nextID)or 1
for e,d in pairs(b.jobs or{})do local f=I(e,d)
if f then C[e]=d;if u then
u.warn("cron","Skipping job "..tostring(e)..
" in "..z..
(
type(d)==
"table"and type(d.name)==G and" ("..d.name..")"or"")..": "..f)end else
v[e]=d;if type(d.name)~=G then d.name="job "..e end;d.lastRun=0 end
if math.type(e)=="integer"and e>=x then x=e+1 end end elseif y and y.exists(z)and c~="empty input"then
D=tostring(c or"damaged")if u then
u.error("cron","Cannot read "..z..": "..D)end end
if A then local function e()
return A.interval(10,function()w.tick()end,"kernel:cron")end
local f,d=pcall(require,"kernel.process")if f and type(d)=="table"and d.detached then B=d.detached(e)else
B=e()end end;if u then local d=0;for e in pairs(v)do d=d+1 end
u.info("cron","Scheduler initialized ("..d.." jobs)")end;return true end
local function E()
if D then
return false,
"the jobs saved in "..z..
" could not be read ("..D..
"), and saving would lose them. Correct that file, or ".."delete it to start again, and reboot"end;local a={}for d,e in pairs(C)do a[d]=e end
for d,e in pairs(v)do local f={}for g,h in pairs(e)do
if g~="lastRun"then f[g]=h end end;a[d]=f end;local b,c=H.saveFile(y,z,{jobs=a,nextID=x})if b then return true end;return
false,"could not save "..
z..": "..tostring(c or"write failed")end
function w.add(d,b,a,c)
local h=type(b)==J and math.tointeger and math.tointeger(b)
if not h or h<1 then return nil,
"Invalid interval: a whole, positive number of seconds ".."(jobs are checked every 10 seconds)"end;b=h
if type(a)~=G or a==""then return nil,"Script must be a non-empty string"end
if#a>16384 then return nil,"cron: script too large (max 16 KB)"end;c=c or{}local e,g=nil,0
do local m,l=pcall(require,F)
if m and l and l.currentSession then
local n=l.currentSession()if n then e=n.user;g=n.tier or 0 end end;if
not e and c.kernelMode and _G._TOS and _G._TOS.bootSession then e=_G._TOS.bootSession.user
g=_G._TOS.bootSession.tier or 3 end end
if not e then return nil,"cron: no identity available; refusing to schedule"end;local f=c.user or e
if f~=e and g<2 then return nil,
"cron: tier "..tostring(g).." cannot schedule jobs as '"..
tostring(f).."'"end
if f~=e then local o,l=pcall(require,F)
local m=o and l and l.getUser and l.getUser(f)local n=type(m)=="table"and m.tier or nil;if
type(n)==J and n>g then
return nil,"cron: tier "..
tostring(g).." cannot schedule jobs as '"..tostring(f)..
"' (that account outranks you)"end end
if a:sub(1,1)~="/"then local l,m=load(a,"=cron","t",{})
if not l then return nil,

"cron: a job is Lua source or a path to a .lua file, not a ".."shell line ("..tostring(m)..")"end end
if a:sub(1,1)=="/"then local m,l=pcall(require,F)
if m and l and l.canAccessAs then local n;if
l.currentSession then n=l.currentSession()end;if n then
local o=l.canAccessAs(n,a,"r")
if not o then return nil,"cron: caller cannot read '"..a.."'"end end end end;local i=x;x=x+1
v[i]={name=d,interval=b,script=a,lastRun=0,enabled=true,user=f}local j,k=E()
if not j then v[i]=nil;return nil,"cron: job not added: "..k end;if u then
u.info("cron",string.format("Added job: %s (every %ds, as %s)",d,b,tostring(f or"?")))end;return i end
function w.remove(a)local c=v[a]and v or C;local b=c[a]
if b==nil then return false,"No such job"end;c[a]=nil;local d,e=E()
if not d then c[a]=b;return false,"job not removed: "..e end;if u then
u.info("cron","Removed job: "..
tostring(type(b)=="table"and b.name or a))end;return true end
function w.setEnabled(a,b)if not v[a]then return false,"No such job"end
local c=v[a].enabled;v[a].enabled=b;local d,e=E()
if not d then v[a].enabled=c;return false,e end;return true end
function w.list()local a={}
for c,b in pairs(v)do
a[#a+1]={id=c,name=b.name,interval=b.interval,lastRun=b.lastRun,enabled=b.enabled,user=b.user,script=(b.script or""):sub(1,60)}end
table.sort(a,function(c,d)return c.id<d.id end)return a end
function w.skipped()local a={}
for b,c in pairs(C)do a[#a+1]={id=b,why=I(b,c)}end
table.sort(a,function(c,d)return tostring(c.id)<tostring(d.id)end)return a end
function w.tick()local c=K.uptime()local d={}
local b=_G._TOS and _G._TOS.securefs;local a
do local e,f=pcall(require,"kernel.process")if e then a=f end end
for f,e in pairs(v)do
if e.enabled and(c-e.lastRun)>=e.interval then
e.lastRun=c;local g=M(e)
if not g then if u then
u.warn("cron","Job '"..e.name..
"' skipped: no session for user '"..tostring(e.user).."'")end else
local l=(e.user or"__boot__")local i=d[l]if not i then i=N(g)d[l]=i end;local h,j;local k
if e.script:match("^/")then k="="..
e.script
if b and b.readFile then h,j=b.readFile(e.script,g)elseif y then
h=y.readFile(e.script)if not h then j="Cannot read: "..e.script end else
j="No filesystem available"end else k="=cron:"..e.name;h=e.script end
if not h then if u then
u.warn("cron","Job '"..e.name.."' read failed: "..tostring(j))end else
local m,n=require("kernel.sandbox").load(h,k,i)
if not m then if u then
u.warn("cron","Job '"..e.name.."' compile error: "..tostring(n))end elseif a and a.spawn then
local o=a.spawn("cron:".. (e.name or"?"),function()
local p,q=pcall(m)if not p and u then
u.warn("cron","Job '"..
e.name.."' runtime error: "..tostring(q))end end,{source="cron",principal=g,priority=8,tsr=false})if u and o then
u.info("cron","Job '"..e.name.."' started as PID "..tostring(o))end else local o,p=pcall(m)if not o and u then
u.warn("cron",
"Job '"..e.name.."' failed: "..tostring(p))end end end end end end end
function w.shutdown()if B and A then A.cancelTimer(B)end end
do local a=rawget(_G,"_TOS")if
a and a.fs and not y and not a.cronDisabled then
pcall(w.init,{fs=a.fs,log=a.logObj,event=a.event})end end;return w