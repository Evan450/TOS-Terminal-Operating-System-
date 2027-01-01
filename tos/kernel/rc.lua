
local ab,Q,R,ac,U,V,N="%.lua$",".disabled","Unknown service: ","^[%w_][%w_.%-]*$","_kernel_","function","string"local K={}local L="/etc/rc.d"local M={}local J=nil;local I=nil;local O=nil
local P=require("kernel.policyload")("rc")local ad=P.SERVICE_DEFAULT_CAPS;local ae=P.SERVICE_CAPS;local W=P.KERNEL_REQUIRE_ALLOW
local function X(a)if
type(a)~=N then
error("require: module name must be a string",2)end;if W[a]then return require(a)end
error(
"rc.d kernel service denied require('"..a.."') (#SEC CR-6)",2)end;local af=600;local function Y()local b,a=pcall(require,"computer")
return(
b and type(a)=="table"and type(a.uptime)==V)and
a.uptime()or 0 end
local function Z(b,a)
local c=package.loaded["kernel.event"]if type(c)=="table"and c.asService then local d=a
a=function()return c.asService(b,d)end end;if O and O.detached then return
pcall(O.detached,a)end;return pcall(a)end
local function S(b,a)local e,d,c=Z(b,a.start)
if e and d~=false and not
(d==nil and type(c)==N)then a.running=true;a.startedAt=Y()return true end;a.running=false
if e then c=c or"it refused, and gave no reason"else c=d end;a.lastError=tostring(c)return false,a.lastError end
local function ag(a)
if type(a)~="table"then local c={}for d,e in pairs(ad)do c[d]=e end;return c end;local b={}for c,d in pairs(a)do local e;if type(c)=="number"and type(d)==N then e=d elseif
type(c)==N and d then e=c end
if e and ae[e]then b[e]=true end end
return b end
local function ah(a)local c,b=pcall(require,"kernel.users")if not c or not b then
return nil,"users module unavailable"end
if not a then if _G._TOS and _G._TOS.bootSession then return
_G._TOS.bootSession end;if b.kernelSession then
return b.kernelSession()end;return nil,"no session available"end;if a==U then if b.kernelSession then return b.kernelSession()end;return nil,
"kernelSession unavailable"end
if
b.sessionFor then local d=b.sessionFor(a)if d then return d end end
if b.getUser then local d=b.getUser(a)if d and b.createSession then
local e=b.createSession(d)if e then return e end end end;return nil,"unknown user '"..tostring(a).."'"end;function K.init(a)J=a.fs;I=a.log;O=a.proc end
local function ai(a)local e,c,d={},{},{}
local function f(g)
if e[g]then return end
if d[g]then if I then
I.warn("rc","Circular dependency at '"..g.."' — breaking cycle")end;return end;d[g]=true;local h=a[g]
if h and h.deps then for j,i in ipairs(h.deps)do f(i)end end;d[g]=nil;e[g]=true;c[#c+1]=g end;local b={}for g in pairs(a)do b[#b+1]=g end;table.sort(b)for h,g in ipairs(b)do
f(g)end;return c end
local function aj(a)a=a:gsub("%-%-%[(=*)%[.-%]%1%]","")local b={}
for c in
(a.."\n"):gmatch("([^\n]*)\n")do
local d,e,f,g=c:find("--",1,true)and 1 or#c+1,false,false,#c
while d<=#c do local h=c:sub(d,d)if not e and not f and h=="-"and
c:sub(d+1,d+1)=="-"then g=d-1;break end
if not f and
h=="'"and c:sub(d-1,d-1)~="\\"then e=not e end
if not e and h=='"'and c:sub(d-1,d-1)~="\\"then f=not f end;d=d+1 end;b[#b+1]=c:sub(1,g)end;return table.concat(b,"\n")end
local function ak(a)local b={}local c=aj(a)local d=c:match("caps%s*=%s*(%b{})")
if d then
local i,f=pcall(require,"kernel.serialize")local h,g=false,nil;if i and type(f)=="table"and f.decode then
h,g=pcall(f.decode,d)end
if h and type(g)=="table"then b.caps=g else
b.caps={}
for j in d:gmatch('"([%w%._]+)"')do b.caps[#b.caps+1]=j end
for j in d:gmatch("'([%w%._]+)'")do b.caps[#b.caps+1]=j end end end
b.user=a:match('user%s*=%s*"([%w_-]+)"')or a:match("user%s*=%s*'([%w_-]+)'")if b.user==U then b._kernelClaimed=true end
b.restart=
c:match("restart%s*=%s*true")and true or false
b.needs=c:match('needs%s*=%s*"([%w_]+)"')or c:match("needs%s*=%s*'([%w_]+)'")local e=c:match("maxRestart%s*=%s*(%d+)")if e then
b.maxRestart=tonumber(e)end;return b end
local al={net={met=function()return _G._TOS~=nil and _G._TOS.net~=nil end,reason="needs network hardware",hint="add a network card or linked card and reboot"}}local am=P.KERNEL_SERVICES
local function an(a)
for b in(a.."\n"):gmatch("([^\n]*)\n")do local d={}local c=1
local e,f=false,false
while c<=#b and b:find(U,1,true)do local g=b:sub(c,c)
if
not e and not f and g=="-"and b:sub(c+1,c+1)=="-"then break end
if not f and g=="'"and b:sub(c-1,c-1)~="\\"then e=not e end
if not e and g=='"'and b:sub(c-1,c-1)~="\\"then f=not f end;d[#d+1]=g;c=c+1 end
if table.concat(d):find('"_kernel_"',1,true)or
table.concat(d):find("'_kernel_'",1,true)then return true end end;return false end
local function ao()
local a={assert=assert,error=error,pcall=pcall,xpcall=xpcall,type=type,tostring=tostring,tonumber=tonumber,pairs=pairs,ipairs=ipairs,next=next,select=select,rawequal=rawequal,rawlen=rawlen,setmetatable=setmetatable,getmetatable=getmetatable,math=math,string=string,table=table,utf8=utf8,coroutine=coroutine,print=print,require=X,_VERSION=_VERSION}
if _G._TOS then local b=_G._TOS
a._TOS=setmetatable({},{__index=b,__newindex=function(d,c)
error("_TOS is read-only from rc.d services (key="..tostring(c)..")",2)end,__metatable=false})end;a._G=a;return a end
local function _(a)local f,c;local d=L.."/"..a;local b=a:gsub(ab,"")if I then
I.info("rc","Loading: "..a)end;local e=J.readFile(d)
if e then local g=ak(e)
if g._kernelClaimed then
if not am[b]then if I then
I.warn("rc",
"Refusing kernel-tier service '"..a.."': not in C2 allowlist; demoting to user-tier")end;g.user="root"elseif
not an(e)then if I then
I.warn("rc","Refusing kernel-tier service '"..a.."': _kernel_ token only appears in comments")end;g.user="root"end end;local i=ag(g.caps)local h=g.needs and al[g.needs]
if
h and not h.met()then
M[b]={running=false,unavailable=h.reason,hint=h.hint,disabledAtBoot=J.exists(L.."/"..b..Q),path=d,deps={},restart=false,caps=i,user=g.user,restartCount=0,maxRestart=0}if I then
I.info("rc","Not loading "..a..": "..h.reason)end;return M[b]end;local j,k=ah(g.user)
if not j then
c="Skipping '"..a.."': "..tostring(k)if I then I.warn("rc",c)end else local l;if g.user==U then l=ao()else
l=require("kernel.sandbox").build({caps=i,session=j,allowUserLibs=true,service=true})end
local m,n=load(e,"="..d,"t",l)
if m then local p,o=Z(b,m)
if p then
if type(o)=="table"and o.start then
local q=J.exists(L.."/"..b..Q)
M[b]={start=o.start,stop=o.stop,check=type(o.check)==V and o.check or nil,running=false,disabledAtBoot=q,path=d,deps=
o.deps or{},restart=g.restart or(o.restart and true)or false,caps=i,user=g.user,restartCount=0,maxRestart=
g.maxRestart or o.maxRestart or 5}f=M[b]end else c="Error in "..a..": "..tostring(o)if I then
I.warn("rc",c)end end else
c="Syntax error in "..a..": "..tostring(n)if I then I.warn("rc",c)end end end end;return f,c end
function K.runAll()if not J then return end
if not J.exists(L)then J.makeDirectory(L)return end;local b=J.list(L)if not b then return end;local a={}
if type(b)=="table"then for e,d in ipairs(b)do if
d:match(ab)then a[#a+1]=d end end elseif type(b)==V then for d in b do if
d:match(ab)then a[#a+1]=d end end end;table.sort(a)for e,d in ipairs(a)do _(d)end;local c=ai(M)
for e,d in ipairs(c)do
local f=M[d]
if f and f.unavailable then elseif f and f.disabledAtBoot and not f.running then
if I then I.info("rc",
"Service registered (disabled): "..d)end elseif f and not f.running then local g,h=S(d,f)
if g then if I then
I.info("rc","Service started: "..d)end else if I then
I.warn("rc","Service start failed: "..d..": "..h)end end end end end
function K.stopAll()
for b,a in pairs(M)do
if a.running and a.stop then local c,d=pcall(a.stop)
if c then a.running=false;if I then I.info("rc",
"Service stopped: "..b)end else if I then
I.warn("rc",
"Service stop failed: "..b..": "..tostring(d))end end end end end
local function T(a)if M[a]then return a end
if J and type(a)==N and a:match(ac)and J.exists(L.."/"..a..
".lua")then return a end;local b;for c in pairs(M)do if
c:match("^%d+%-(.+)$")==a and(not b or c<b)then b=c end end;return
b or a end;K.ended={}
local function aa(a)local b=K.ended[a]K.ended[a]=nil;if b then b()end end
function K.start(a)a=T(a)local b=M[a]
if b and b.running then return false,"Already running"end;aa(a)
if
type(a)~=N or not a:match(ac)or a:find("..",1,true)then return false,R..tostring(a)end
if J and J.exists(L.."/"..a..".lua")then
local e,f=_(a..".lua")
if not e then return false,f or("Not a service: "..a)end;b=e
if b.unavailable then return false,a..
" "..b.unavailable.." ("..b.hint..")"end elseif b then M[a]=nil;b=nil end;if not b then return false,R..a end;local c,d=S(a,b)
if c then b.restartCount=0
b.operatorStopped=nil;if b.disabledAtBoot and J then pcall(J.remove,L.."/"..a..Q)
b.disabledAtBoot=false end;return true end;return false,d end
function K.stop(a)a=T(a)local b=M[a]if not b then return false,R..a end;if not b.running then
return false,"Not running"end
if not b.stop then return false,"No stop handler"end;local c,d=pcall(b.stop)if c then b.running=false;aa(a)b.operatorStopped=true
return true end;return false,tostring(d)end
function K.setBootEnabled(a,b)if not J then return false,"No filesystem"end;a=T(a)
if

type(a)~=N or not a:match(ac)or a:find("..",1,true)then return false,R..tostring(a)end;local d=M[a]
if
not d and not J.exists(L.."/"..a..".lua")then local e;for g,f in ipairs(K.saved())do if f.name:match("^%d+%-(.+)$")==a then
e=e or f.name end end;if
not e then return false,R..a end;a=e end;local c=L.."/"..a..Q
if b and J.exists(c)then pcall(J.remove,c)elseif not b and not
J.exists(c)then
pcall(J.writeFile,c,"Written by `service disable "..
a..
"`: the service is registered\n"..

"at boot but not started. `service enable "..
a.."` removes this\n"..
"marker so it starts at boot again; `service start "..a..
"`\n".."starts it now and removes the marker too.\n")end;if J.exists(c)== (b and true or false)then
return false,"Could not ".. (
b and"remove "or"write ")..c end;if d then
d.disabledAtBoot=not b end;return true end
function K.saved()local a={}
for c,b in ipairs(J and J.list(L)or{})do
local d=tostring(type(b)=="table"and
b.name or b):match("^(.+)%.lua$")if d then
a[#a+1]={name=d,enabled=not J.exists(L.."/"..d..Q)}end end
table.sort(a,function(c,d)return c.name<d.name end)return a end
function K.list()local a={}
for c,b in pairs(M)do
a[#a+1]={name=c,running=b.running,enabled=not b.disabledAtBoot,path=b.path,deps=b.deps,restart=b.restart,restartCount=b.restartCount,caps=b.caps,user=b.user,unavailable=b.unavailable,startedAt=
b.running and b.startedAt or nil,lastError=not b.running and b.lastError or nil}end
table.sort(a,function(c,d)return c.name<d.name end)return a end
function K.tryRestart(a)local b=M[a]if not b then return false end
if not b.restart then return false end
if b.startedAt and Y()-b.startedAt>=af then b.restartCount=0 end
if b.restartCount>=b.maxRestart then if I then
I.warn("rc","Service '"..a..
"' exceeded max restarts ("..b.maxRestart..")")end;return false end;b.restartCount=b.restartCount+1;if I then
I.info("rc","Restarting service: "..a.." (attempt "..
b.restartCount..")")end;local c,d=S(a,b)
if c then return true end;if I then
I.warn("rc","Restart failed: "..a..": "..d)end;return false end
function K.supervise()
for b,a in pairs(M)do
if a.running and type(a.check)==V then
local c,d=pcall(a.check)if not c or not d then a.running=false
a.lastError=(not c)and tostring(d)or"check returned false"end end
if a.restart and not a.running and not a.disabledAtBoot and not
a.operatorStopped then K.tryRestart(b)end end end;function K.enable(a,b)if not J then return false end;if not J.exists(L)then
J.makeDirectory(L)end
return J.writeFile(L.."/"..a..".lua",b)end;function K.disable(a)if not
J then return false end;K.stop(a)return
J.remove(L.."/"..a..".lua")end
K._gatedKernelRequire=X;K._KERNEL_REQUIRE_ALLOW=W;return K