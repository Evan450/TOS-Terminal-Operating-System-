
local bt,bu,aH,bv,bb,bw,aV,bc,aD,bx,bd,aG,by,aN,bz,aF="access denied","compat.filesystem","compat.io","compat.process","compat.shell_api","compat.term","component","fs.write","function","internet","kernel.fs","kernel.process","legacy","number","sandbox","string"local aE={}local aJ=require("kernel.policyload")(bz)
local be="kernel."local bA=aJ.MODULE_PREFIXES;local bf=aJ.MODULE_NAMES;local bB=aJ.BLOCKED_MODULES
local bg,aW={},0;local bC=128
local function aI(a,b)local d=tostring(a).."|"..tostring(b)if bg[d]or aW>=
bC then return end;bg[d]=true;aW=aW+1
local c=package.loaded["kernel.log"]if c and c.warn then
pcall(c.warn,bz,"denied: "..
tostring(a).." wanted "..tostring(b))end end
local function bh()local a=package.loaded[aG]
local b=a and a.current and a.current()return b and b.name or"?"end
local function bD(a)return type(a)==aF and a:sub(1,#be)==be end;local function bE(a)
for c,b in ipairs(bA)do if a:sub(1,#b)==b then return true end end;return false end;local function bF(a)if
a:find("[^%w_.-]")then return false end
if a:sub(1,1)=="."then return false end;return true end;local function aK(a)local b={}for c,d in
pairs(a)do b[c]=d end;return b end;local aX=nil
do
local b,a=pcall(require,"unicode")if b and type(a)=="table"then aX=a end end
local function bG(b,a,...)a=type(a)
for c=1,select("#",...)do if a==select(c,...)then return end end
error(string.format("bad argument #%d (%s expected, got %s)",b,table.concat({...}," or "),a),3)end;local bi={}local aY=setmetatable({},{__mode="k"})
local bH={__tostring=function(a)return"exit "..
tostring(rawget(a,"code"))end,__metatable=false}
local function bI()
return
{time=os.time,date=os.date,clock=os.clock,difftime=os.difftime,sleep=function(a)local c,b=pcall(require,aG)
if
c and type(b)=="table"and type(b.sleep)==aD then if b.asProgram then return
b.asProgram(b.sleep,tonumber(a)or 0)end;return
b.sleep(tonumber(a)or 0)end
error("os.sleep: the process scheduler is unavailable",2)end,exit=function(a)
error(setmetatable({[bi]=true,code=a},bH),0)end}end;local aO=nil
local function bJ(a)if aO==nil then local c,b=pcall(require,"kernel.event")
aO=(c and
type(b)=="table"and type(b.reservedSignal)==aD and
b.reservedSignal)or
false end;if
not aO then return true end;return aO(a)end
local bK={modem_message=true,tos_shutdown=true,tos_logout=true,tos_login_complete=true,tos_seat_changed=true,tos_shell_exited=true}local bj;local function aP()local a=package.loaded[aG]
return
a and type(a.current)==aD and a.current()or nil end;local function bk(a,b)local d=aP()local c;if d then
c=d.modemPorts else c=bj end;local e=c and c[a]
return e~=nil and e[b]~=nil end
local function bl(a)local b=a[1]if not
bK[b]then return false end;return not
(b=="modem_message"and bk(a[2],a[4]))end
function aE.releasePorts(a)local b=a and a.modemPorts;if not b then return end;a.modemPorts=nil
local c=require(aV)
for e,d in pairs(b)do for f,g in pairs(d)do
if g==a then d[f]=nil;pcall(c.invoke,e,"close",f)end end end end
local function bL()local a=package.loaded[aG]if
a and type(a.inProcess)==aD then return a.inProcess()end;return
(coroutine.isyieldable and
coroutine.isyieldable())and true or false end
local function bm(a)local b=require("computer")local c;if
type(a)==aN and a>=0 and a~=math.huge then c=b.uptime()+a end
if bL()then
local f=package.loaded[aG]
local g=f and f.asProgram or function(h)return h()end
while true do local h=table.pack(g(coroutine.yield))local i=h[1]if i==
"tos_interrupt"then return"interrupted",b.uptime()end
if
i~=nil and not bl(h)then return table.unpack(h,1,h.n)end;if c and b.uptime()>=c then return nil end end end;local d=3
local e=b.uptime()+ (
(type(a)==aN and a>=0 and a<d)and a or d)
while true do local g=e-b.uptime()if g<0 then return nil end
local f=table.pack(b.pullSignal(g))local h=f[1]if h==nil then return nil end;if not bl(f)then
return table.unpack(f,1,f.n)end end end
local function bM()local a=require("computer")
return
{uptime=a.uptime,freeMemory=a.freeMemory,totalMemory=a.totalMemory,address=a.address,pullSignal=bm,pushSignal=function(b,...)if bJ(b)then return end;return
a.pushSignal(b,...)end,energy=a.energy,maxEnergy=a.maxEnergy}end;aE._safePullSignal=bm;aE._hearsPort=bk;local bn=aJ.BASE_COMPONENTS
local bN=aJ.GATED_COMPONENTS;local aQ={}local aR={}local aZ=false
local function bo()if aZ then return end;aZ=true;local e,c=pcall(require,bd)
local f,g=pcall(require,"kernel.serialize")if not(e and f)then return end;local d="/etc/component_caps.cfg"if
not c.exists(d)then return end;local b=c.readFile(d)if not b or#b==0 or#b>8192 then
return end
local h,a=pcall(g.decode,b,{maxBytes=8192})if not h or type(a)~="table"then return end;if
type(a.base)=="table"then
for j,i in ipairs(a.base)do if
type(i)==aF and#i<=64 and i:match("^[%w_]+$")then aQ[i]=true end end end
if
type(a.gated)=="table"then
for i,j in pairs(a.gated)do if
type(i)==aF and#i<=64 and
i:match("^[%w_]+$")and type(j)==aF and#j<=64 and j:match("^[%w_%.]+$")then
aR[i]=j end end end end
function aE.reloadComponentConfig()aQ={}aR={}aZ=false;bo()return aQ,aR end
local function aL(a,b)if not a then return false end;bo()if bn[a]or aQ[a]then return true end;local c=
bN[a]or aR[a]if c and b and b[c]then return true end;return false end;local ce=bn;local a_={gpu=true,screen=true,keyboard=true}
local function ba()
local d,b=pcall(require,"kernel.screen")if not d or type(b)~="table"or not b.callerDevices then return
nil end
local e,a=pcall(b.callerDevices)if not e or type(a)~="table"then return nil end;if not a.gpu then
return nil end;local c={[a.gpu]=true}
if a.screen then c[a.screen]=true end;for g,f in ipairs(a.keyboards or{})do c[f]=true end;return c,a end
local function bO(a)local c,b=ba()if not c then return nil end;if a=="gpu"then return b.gpu end;if
a=="screen"then return b.screen end;if a=="keyboard"then return
(b.keyboards or{})[1]end;return nil end;local bp=aJ.SERVICE_PORTS
local function bP(a)local b=_G._TOS and _G._TOS.net;if b and
type(b.kernelPorts)==aD then
return b.kernelPorts()[a]==true end;return a==42 end
local function bQ(a,b,c)local g=a.address;local d=b[g]if not d then d={}b[g]=d end;local f={}
for h,i in pairs(a)do f[h]=i end
local function e(h,i)aI(bh(),"modem port "..tostring(h))return nil,"port "..
tostring(h).." "..i end
function f.open(h)
if type(h)~=aN then return e(h,"is not a number")end;h=math.floor(h)
if bP(h)then return e(h,"is the kernel's")end
if not c and bp[h]then return e(h,"belongs to "..bp[h])end;if d[h]then return a.open(h)end;if a.isOpen(h)then
return e(h,"is already in use")end;local i,j=a.open(h)
if i then
local k=not c and aP()or nil;d[h]=k or true;if k then k.modemPorts=b elseif not c then bj=b end end;return i,j end
function f.close(h)if h==nil then local i=false
for j in pairs(d)do d[j]=nil;a.close(j)i=true end;return i end;if type(h)~=aN then return
e(h,"is not a number")end;h=math.floor(h)if not d[h]then return
e(h,"is not yours")end;d[h]=nil;return a.close(h)end;return f end
local function bR(a,b)a=a or{}local c=require(aV)local d={}local i,f={},{}
local function g(j)
if not j or not j.address then return j end;local k=f[j.address]if not k then k=bQ(j,i,b and b.service)
f[j.address]=k end;return k end
local function e(k,j)if k=="modem"then return g(j)end
if k=="gpu"then
local m,l=pcall(require,"kernel.glass")if m and type(l)=="table"then return l.over(j)end end;return j end;local function h(j,k)if not a_[k]then return false end;local l=ba()if not l then return false end;return
not l[j]end
function d.list(j,k)
local m=c.list(j,k)local l=ba()
return function()
while true do local n,o=m()if n==nil then return nil end
local p=l and a_[o]and not l[n]if aL(o,a)and not p then return n,o end end end end
function d.proxy(j)local k=c.type(j)if not aL(k,a)then return nil,bt end;if h(j,k)then
return nil,"not your seat"end;return e(k,c.proxy(j))end;function d.type(j)return c.type(j)end
function d.slot(j)return c.slot(j)end;function d.get(j,k)local l=c.get(j,k)
if l then local m=c.type(l)if aL(m,a)then return l end end;return nil,bt end
function d.invoke(k,j,...)
local l=c.type(k)if not aL(l,a)then
aI(bh(),"component "..tostring(l))
error("sandbox: access denied to "..tostring(l))end;if h(k,l)then
error("sandbox: "..tostring(l)..
" belongs to another seat")end
if l=="modem"and
(j=="open"or j=="close")then return g(c.proxy(k))[j](...)end;if l=="gpu"then local m=e(l,c.proxy(k))
if m and m[j]then return m[j](...)end end;return c.invoke(k,j,...)end
function d.isAvailable(j)if not aL(j,a)then return false end;return c.isAvailable(j)end
function d.getPrimary(j)if not aL(j,a)then return nil,bt end;if a_[j]then local k=bO(j)if k then return
e(j,c.proxy(k))end end;return
e(j,c.getPrimary(j))end;return d end
local function bS(a)
local function b(c)local f,d=pcall(a.getPrimary,c)if f and d then return d end
local g,e=pcall(a.list,c,true)
if g and type(e)==aD then local h=e()if h then return(a.proxy(h))end end;return nil end
return
setmetatable({},{__index=function(d,c)local e=a[c]if e~=nil then return e end
if type(c)==aF then return b(c)end;return nil end,__pairs=function()local c;return function()local d
c,d=next(a,c)return c,d end end,__newindex=function()
error("component view is read-only",2)end,__metatable=false})end;local bT={"/usr/lib","/usr/modules"}
local function bU(a)local b=a:gsub("%.","/")return{b..".lua",
b.."/init.lua"}end
local function bq(a)local b=nil;local c,d=pcall(require,bd)if c then b=d end;if not b then return nil end;for f,e in
ipairs(bT)do
for f,g in ipairs(bU(a))do local h=e.."/"..g;if b.exists(h)then return h end end end;return nil end
local function aM(a,b)if type(a)~="table"then return a end;local c=a
if b then c=function(e,d)if b[d]then return nil end
return a[d]end end
return
setmetatable({},{__index=c,__len=function()return#a end,__pairs=function()local d
return function()local e;repeat d,e=next(a,d)until
d==nil or not(b and b[d])return d,e end end,__call=function(d,...)return a(...)end,__metatable=false})end
local bV={[bw]={_gpuForCaps=true},[bv]={_forProgram=true},[bb]={_forProgram=true}}
local bW={"send","broadcast","on","off","onceFrom","offAll","waitFor","sendMessage","requestTrust","discover","getAddress","getHostname","isAvailable","modemCount"}
local function br(a)if type(a)~="table"then return a end;return
{addr=a.addr,lastSeen=a.lastSeen,hostname=a.hostname,device=a.device,trust=a.trust}end
local bX={"PING","PONG","HELLO","HELLO_ACK","INFO_REQ","INFO_RES","MSG","MSG_ACK","DENY","ERROR"}
local function aS(a,b)if type(a)~="table"then return a end;if b>16 then return nil end;local c={}
for d,e in next,a do if
type(d)~="table"then c[d]=aS(e,b+1)end end;return c end
local function bY(a)local b={}
for n,m in ipairs(bW)do if type(a[m])==aD then b[m]=a[m]end end
local k,f=pcall(function()return a.getProtocol and a.getProtocol()end)
local l=
k and type(f)=="table"and type(f.TYPE)=="table"and f.TYPE or{}local d={}
for n,m in ipairs(bX)do d[l[m]or m:lower()]=true end
local function e(m,n)return nil,
"net: programs may not "..n.." '"..tostring(m).."' packets"end;b.on,b.onceFrom,b.off,b.offAll,b.send,b.broadcast=nil,nil,nil,nil,nil,nil
local g=package.loaded[aG]
if b.waitFor and g and g.asProgram then b.waitFor=function(...)
return g.asProgram(a.waitFor,...)end end;local c={}
local function h(m,n)if n~=nil then c[m]=c[m]or{}c[m][n]=true end;return n end
local function i(m)return function(n,o)return m(aS(n,0),o)end end
if type(a.on)==aD then
b.on=function(m,n)
if not d[m]then return e(m,"listen for")end
if type(n)~=aD then return nil,"net.on: callback must be a function"end;return h(m,a.on(m,i(n)))end end
if type(a.onceFrom)==aD then
b.onceFrom=function(m,o,n)
if not d[m]then return e(m,"listen for")end
if type(n)~=aD then return nil,"net.onceFrom: callback must be a function"end;return h(m,a.onceFrom(m,o,i(n)))end end
if type(a.off)==aD then
b.off=function(m,n)
if not(c[m]and c[m][n])then return false end;c[m][n]=nil;return a.off(m,n)end
b.offAll=function(m)if type(m)~="table"then return end;for o,n in ipairs(m)do if type(n)=="table"then
b.off(n.type,n.id)end end end end
if type(a.send)==aD then
b.send=function(n,m,o)local p=aS(m,0)
if
type(p)~="table"or not d[p.type]then return
e(type(p)=="table"and p.type or type(m),"send")end;return a.send(n,p,o)end end
if type(a.broadcast)==aD then
b.broadcast=function(m,n)local o=aS(m,0)
if type(o)~="table"or
not d[o.type]then return
e(type(o)=="table"and o.type or type(m),"broadcast")end;return a.broadcast(o,n)end end
local function j(m)local n={}for o,q in ipairs(type(m)=="table"and m or{})do
n[o]=br(q)end;return n end;if type(a.peers)==aD then
b.peers=function()return j(a.peers())end end;if type(a.scan)==aD then b.scan=function(m)
return j(a.scan(m))end end;if
type(a.findPeer)==aD then
b.findPeer=function(m)return br(a.findPeer(m))end end
if type(a.getProtocol)==aD then b.getProtocol=function()return
aM(a.getProtocol())end end
if type(a.status)==aD then
b.status=function()local m,n=a.status(),{}
for p,o in pairs(
type(m)=="table"and m or{})do if type(o)~="table"then n[p]=o end end;return n end end;return b end;local bZ={[aH]=aH,[bu]=aH,[bb]=aH}
local b_={sides="compat.sides",colors="compat.colors",keyboard="compat.keyboard",text="compat.text",serialization="compat.serialization",buffer="compat.buffer",term=bw,event="compat.event",shell=bb,filesystem=bu,io=aH,internet="compat.internet",robot="compat.robot",process=bv,note="compat.note"}
local function ca(a,c,b)local d={}local e={}if c then for g,h in pairs(c)do d[g]=h end end;local f
f=function(g)if type(g)~=
aF then
error("bad argument #1 to 'require' (string expected)",2)end;if d[g]~=nil then return d[g]end;if
bD(g)then aI(a.pkgName or a.name,"module "..g)
error(
"sandbox: cannot require kernel module '"..g.."'",2)end
if g=="unicode"then local i=
b and b.env and b.env.unicode;if i==nil then
error("sandbox: module 'unicode' is not available",2)end;d[g]=i;return i end;local h=b_[g]
if h then local k=_G._TOS;if k and k.compatDisabled then
error("sandbox: '"..g..
"' is OpenOS's, and the compat layer is off in this boot profile",2)end
local i=b and b.env;if
(g=="io"or g=="filesystem")and i and i[g]~=nil then d[g]=i[g]return i[g]end
local l,j=pcall(f,h)if not l then
error("sandbox: require('"..g..
"'): "..tostring(j):gsub("^sandbox: ",""),2)end;d[g]=j;return j end
if g=="compat.component"then local i=c and c.component;if not i then
aI(a.pkgName or a.name,"capability component")
error("sandbox: 'compat.component' needs the component capability",2)end;d[g]=i
return i end
if
g=="compat.internet"and not(a.caps and a.caps[bx])then aI(a.pkgName or a.name,"capability internet")
error("sandbox: 'compat.internet' needs the internet capability",2)end
do local i=bZ[g]
if i and not
(a.caps and(a.caps[i]or a.caps[by]))then
aI(a.pkgName or a.name,"capability "..i)
error("sandbox: '"..g.."' needs the "..i.." capability",2)end end
if g=="compat"and bf.compat then local k,i=pcall(require,"compat")if not k or type(i)~=
"table"then
error("sandbox: the compat layer is unavailable",2)end
local j={has=i.has,list=i.list}d[g]=j;return j end
if bB[g]then
if
not(a and a.allowUserLibs and bq(g))then
aI(a and(a.pkgName or a.name),"module "..g)
error("sandbox: module '"..g.."' is not available to sandboxed code",2)end end
if bf[g]or bE(g)then local i=require(g)local j=aM(i,bV[g])
if
g==bw and type(i)=="table"and type(i._gpuForCaps)==aD then
local o=a and a.caps;j.gpu=function()return i._gpuForCaps(o)end
local p=i.read;local l=nil
local function m()if a and a.flushForRead then return a.flushForRead end
local q=aP()local r=q and q.beforeRead;return r or nil,r and""or nil end;local function n()return l~=nil and l==m()end
for r,q in
ipairs({"clear","setCursor","clearLine"})do j[q]=function(...)l=m()return i[q](...)end end
j.write=function(q,r)
if a and a.emit and not n()then a.emit(tostring(q))return end;return i.write(q,r)end
j.read=function(...)if not n()then local q,r=m()if q then q(r)end end;return p(...)end end
if
g==bv and type(i)=="table"and type(i._forProgram)==aD then local l=i._forProgram(a and a.name,b and b.env)if type(l)==
"table"then j.info=l.info;j.running=l.running end end;local k=b and b.env and b.env.io;if
g==aH and a and a.place and
type(k)=="table"and not a.caps.legacy then j=k end
if

g==bb and type(i)=="table"and type(i._forProgram)==aD and a and a.place then for l,m in
pairs(i._forProgram(a.place))do j[l]=m end end;d[g]=j;return j end
if bF(g)then local i=bq(g)
if i then local k=_G._TOS and _G._TOS.users
if a.session and k and
k.canAccessAs then local t=k.canAccessAs(a.session,i,"r")if not t then
error(
"sandbox: access denied loading user lib '"..g.."'",2)end end;if a.allowUserLibs then local t=require(g)d[g]=t;return t end
local n=b and b.env;if type(n)~="table"then
error("sandbox: no environment to load user lib '"..g.."' into",2)end;if e[g]then
error("sandbox: circular require of '"..g.."'",2)end;local q,l=pcall(require,bd)local m,o
if q and type(l)==
"table"and l.readFile then m,o=l.readFile(i)end;if type(m)~=aF then
error("sandbox: cannot read user lib '"..g.."': "..tostring(o),2)end
local p,r=aE.load(m,"="..i,n)if not p then
error("sandbox: cannot load user lib '"..g.."': "..tostring(r),2)end;e[g]=true;local s,j=pcall(p,g)
e[g]=nil;if not s then
error("sandbox: user lib '"..g.."' failed: "..tostring(j),2)end;if j==nil then j=true end;d[g]=j;return j end end
error("sandbox: module '"..g.."' is not on the allowed list",2)end;return f end;local aT=nil;local bs=setmetatable({},{__mode="k"})
function aE.load(c,d,a,b)if
b==nil and bs[a]then b=false end;if aT==nil then
local f,e=pcall(require,"kernel.instrument")
aT=f and type(e)=="table"and e or false end;if aT then
return aT.load(c,d,a,b)end;return load(c,d,"t",a)end;local function cb(b,a,...)if b then return a,...end;error(a,2)end
local function cc(a)
local b,c=package.loaded[aG].resume,coroutine.create(a)return function(...)return cb(b(c,...))end end
local function cd()local a=aK(coroutine)local b=package.loaded[aG]if type(b)=="table"and
b.resume then a.resume,a.wrap=b.resume,cc end;return
a end
function aE.build(a)a=a or{}local c=a.caps or{}local j=a.session
local f=_G._TOS and _G._TOS.securefs
if not f then local u,v=pcall(require,"kernel.securefs")if u then f=v end end;local d=nil;if f and(c["fs.read"]or c[bc])then
d=f.forSession(j)end
local function o(u)
local w={"exists","isDirectory","list","readFile","size","lastModified","normalize","split","join","spaceTotal","spaceUsed","spaceFree","mounts","home","resolve"}local v={}
for y,x in ipairs(w)do local z=u[x]if type(z)==aD then
v[x]=function(...)return z(...)end end end
if type(u.open)==aD then
v.open=function(y,x,...)x=x or"r"
if
type(x)~=aF or x:find("[wa+]")then return nil,"fs.write capability required"end;return u.open(y,x,...)end end;return v end
if type(a.stdout)==aD then local u,v=package.loaded[aG],a.stdout;if
u and u.asProgram then
a.stdout=function(...)return u.asProgram(v,...)end end end;local k=nil
local function p(...)local w={}
for x=1,select("#",...)do w[x]=tostring(select(x,...))end;local u=table.concat(w,"\t")local v=not a.stdout and aP()if k then
k(u)elseif a.stdout then a.stdout(u)elseif v and v.printTo then v.printTo(u)elseif type(print)==aD then
print(u)end end;local l=getmetatable("")local q=string;local function g(u)if u==nil then return false end;return
u==l or u==q end
local function r(u)
if type(u)==aF then return nil end;local v=getmetatable(u)if l~=nil and v==l then return nil end;return v end
local function s(v,u)if type(v)~="table"then
error("bad argument #1 to 'setmetatable' (table expected)",2)end
if u~=nil then if type(u)~="table"then
error("bad argument #2 to 'setmetatable' (nil or table expected)",2)end
if

g(u)or
g(rawget(u,"__index"))or g(rawget(u,"__newindex"))or g(rawget(u,"__metatable"))then
error("setmetatable: metatable referencing protected library denied",2)end end;return setmetatable(v,u)end;local t=aK(string)local h,i;if c[aV]then h=bS(bR(c,a))i=bM()end
local m={}if h then m.component=h end;if i then m.computer=i end;local n={}
local b={assert=assert,error=error,pcall=pcall,xpcall=xpcall,type=type,tostring=tostring,tonumber=tonumber,pairs=pairs,ipairs=ipairs,next=next,select=select,unpack=table.unpack,rawequal=rawequal,rawlen=rawlen,setmetatable=s,getmetatable=r,math=aK(math),string=t,table=aK(table),utf8=
utf8 and aK(utf8)or nil,coroutine=cd(),unicode=aX and aK(aX)or nil,checkArg=bG,print=p,require=ca(a,m,n)}n.env=b;if a.cooperative then bs[b]=true end;b._G=b;b._ENV=b
b._VERSION=_VERSION;if d then if c[bc]then b.fs=d else b.fs=o(d)end end
local e={caps=c,session=j}
if a.liveCwd then
local function u()local v=package.loaded[aG]return
v and v.current and v.current()or nil end
setmetatable(e,{__index=function(w,v)if v~="cwd"then return nil end;local x=u()return x and type(x.cwd)==aF and
x.cwd or"/"end,__newindex=function(y,w,x)if
w~="cwd"then rawset(y,w,x)return end;local v=u()if v then v.cwd=x end end})else e.cwd=type(a.cwd)==aF and a.cwd or"/"end;a.place=e
if type(b.fs)=="table"and b.fs.resolve then
local u=b.fs.resolve
b.fs.resolve=function(v)v=u(v)
if v:sub(1,1)~="/"then v=e.cwd.."/"..v end;return b.fs.normalize(v)end end
if c[aH]then local v,u=pcall(require,aH)
if v then b.io=aM(u)
local function y(z)if type(z)~=aF or
z:sub(1,1)=="/"then return z end;return e.cwd.."/"..z end
for z,A in pairs({open=1,lines=1,input=1,output=1})do if type(u)=="table"and
type(u[z])==aD then
b.io[z]=function(...)local B=table.pack(...)B[A]=y(B[A])return
u[z](table.unpack(B,1,B.n))end end end end;b.os=bI()local w,x=pcall(require,bu)if w then b.filesystem=aM(x)end end
if c[by]then b.os=os;b.io=io;local v,u=pcall(require,"kernel.log")if
v and u and u.warn then
u.warn(bz,"Built env with legacy cap — full os/io exposed")end end
if c[aH]and not c[by]and type(a.stdout)==aD and type(b.io)==
"table"then
local v,u=pcall(require,"compat.buffer")
if v and type(u)=="table"and type(u.new)==aD then
local A,w=a.stdout,""
local function y(H)H,w=w..H,""local I=1;while true do local J=H:find("\n",I,true)if not J then break end
A(H:sub(I,J-1))I=J+1 end;w=H:sub(I)end
local function C()return
u.new("w",{write=function(I,H)y(H)end,close=function()end})end;local z=b.io;local B,D=C(),C()local x={input=z.stdin,output=B}local function E(H)return
H==B or H==D or H==z.stdin end
local function F(I,H,J)if type(H)==aF then
local L,M=z.open(H,J)if not L then error(M,3)end;H=L end
local K=x[I]
if K~=H and not E(K)and type(K)=="table"and
type(K.close)==aD then pcall(K.close,K)end;x[I]=H end
b.io=setmetatable({stdout=B,stderr=D,output=function(H)if H then F("output",H,"w")end;return x.output end,input=function(H)if
H then F("input",H,"r")end;return x.input end,write=function(...)return
x.output:write(...)end,read=function(...)return x.input:read(...)end,lines=function(H,...)if
H==nil then return x.input:lines()end
return z.lines(H,...)end,close=function(H)H=H or x.output
if E(H)then return true end;return H:close()end},{__index=z,__metatable=false})k=function(H)y(H.."\n")end;a.emit=y
a.place.child=function()return
{stdout=function(H)
y(H.."\n")end,beforeRead=function(H)if H and H~=""then y(H)end;a.flushForRead()end}end
a.flushForRead=function()local H=w;w=""
if a.beforeRead then a.beforeRead(H)elseif H~=""then A(H)end end;local G=b.io.read
b.io.read=function(...)a.flushForRead()return G(...)end
aY[b]=function()if w~=""then local H=w;w=""A(H)end end end end;if c[aV]then b.component=h;b.computer=i end
if c["load"]then b.load=function(u,v,w,x)
return aE.load(u,v,b)end;b.loadstring=b.load end
if c["notify"]then local v,u=pcall(require,"kernel.notify")
if
v and u and u.post then local w={}
b.notify={post=function(x)
if type(x)~="table"then return nil,"spec must be a table"end;local y={}for C,D in pairs(x)do y[C]=D end;local z=a.pkgName
y.from=(type(z)==aF and
z:match("^[%w][%w%-]*$"))and z or"package"local A,B=u.post(y)if A~=nil then w[A]=true end;return A,B end,result=function(x)if
not w[x]then return nil end;return u.result(x)end}end end
if c["net"]then local v,u=pcall(require,"kernel.net")if v then b.net=
a.allowUserLibs and aM(u)or bY(u)end end
do local u=nil
for x in pairs(c)do
local y=type(x)==aF and x:match("^ipc:(.+)$")if y then u=u or{}u[y]=true end end;local w,v=false,nil
if u then w,v=pcall(require,"kernel.ipc")end
if w and v then
b.ipc={call=function(x,...)if not u[x]then
return nil,"this program may not reach '"..tostring(x).."'"end;local y=j;if y==nil then
local B,A=pcall(require,aG)
y=B and A and A.currentSession and A.currentSession()or nil end
local z=package.loaded[aG]
if z and z.asProgram then return z.asProgram(v.call,x,y,...)end;return v.call(x,y,...)end}end end
if c[bx]then local v,u=pcall(require,"kernel.internet")
if v and u then
b.internet={get=function(w,x)
return u.get(w,x)end,download=function(x,y,w)if not(c[bc]and d)then
return false,"internet.download needs the fs.write capability"end;local z={}
if type(w)=="table"then for B,A in
ipairs({"maxBytes","timeout","headers","method","body"})do z[A]=w[A]end end;z.fs=d;return u.download(x,y,z)end,socket=function(w,x)return
u.socket(w,x)end,status=function()return u.status()end,available=function()
return u.available()end,viaProxy=function(x,y,w)return
u.viaProxy(x,y,{maxBytes=type(w)=="table"and w.maxBytes or nil})end,proxyStatus=function(w)return
u.proxyStatus(w)end,proxies=function()return u.proxies()end}end end
if c["swap"]then local v,u=pcall(require,"kernel.swap")if v and u and u.table then
b.swap={table=function(w)return
u.table(w)end,freeTable=function(w)return u.freeTable(w)end,usage=u.usage}end end
if c["vault"]then local v,u=pcall(require,"kernel.vault")
if
v and u and u.encrypt and u.decrypt then
b.vault={encrypt=function(w,x,y)return u.encrypt(w,x,y)end,decrypt=function(w,x)return
u.decrypt(w,x)end,isEncrypted=function(w)return u.isEncrypted(w)end}end end
if c["crypto"]then local v,u=pcall(require,"kernel.crypto")
if
v and u and u.hmac then
b.crypto={hash=function(x)return u.hash(x)end,hmac=function(x,y)return u.hmac(x,y)end,ctEquals=function(x,y)return
u.ctEquals(x,y)end,random=function(x)return u.salt(x)end}local w=a.pkgName
if type(w)==aF and w:match("^[%w][%w%-]*$")then
b.crypto.secret=function()local x=
nil;local D,z=pcall(require,aG)if D and z and z.currentSession then
x=z.currentSession()end
if not x then
local I=_G._TOS and _G._TOS.users
if not I then local J,K=pcall(require,"kernel.users")if J then I=K end end;if I and I.currentSession then x=I.currentSession()end end
local E=x and(x.isKernel or x.isLogin or
(type(x.tier)==aN and x.tier>=2))
if not E then return nil,"crypto.secret requires an admin session"end;local F,y=pcall(require,bd)
if not F or not y then return nil,"fs unavailable"end;local A="/var/pkg/secrets"local B=A.."/"..w
if y.exists(B)then local I=y.readFile(B)if I and
#I>=16 then return I end;return nil,"secret unreadable"end;if not y.exists(A)then y.makeDirectory(A)end
local C=u.salt(32)local G,H=y.writeFile(B,C)if not G then
return nil,"cannot store secret: "..tostring(H)end;return C end end end end;return b end
function aE.run(a,b,c,...)local e=aE.build(c)local d,f=aE.load(a,b,e)if not d then return false,
"compile error: "..tostring(f)end;return pcall(d,...)end
function aE.finish(a)local b=aY[a]if b then aY[a]=nil;pcall(b)end end
function aE.exitStatus(a)
if type(a)=="table"and rawget(a,bi)==true then
local b=rawget(a,"code")if b==nil then return true end;return b end;return nil end
function aE.describeEnd(b,a)
if b then local d=type(a)if d==aF or d==aN or d=="boolean"then return tostring(a),
false end;return nil end;if a=="interrupted"then return"^C",false end
local c=aE.exitStatus(a)if c==nil then return tostring(a),true end
if c==true or c==0 then return nil end;return"exited with status "..tostring(c),false end
aE.AUDITABLE={"fs.read",bc,aV,aH,"load","net","swap",bx,"vault","crypto","notify"}
local function aU(a,c,d,e,b)
if type(a)==aD then return function(...)e(c,d)return a(...)end end;if type(a)~="table"then return a end;b=b or{}if b[a]then return b[a]end
if
getmetatable(a)==nil then local g={}b[a]=g;for h,i in pairs(a)do
g[h]=aU(i,c,d.."."..tostring(h),e,b)end;return g end
local f=setmetatable({},{__index=function(h,g)local i=a[g]
if type(i)==aD then return function(...)
e(c,d.."."..tostring(g))return i(...)end end;return i end,__newindex=function(i,g,h)a[g]=h end,__pairs=function()return
pairs(a)end,__len=function()return#a end})b[a]=f;return f end;aE._watched=aU
function aE.buildAudit(a,b)local d=a.caps or{}local c=aE.build(a)
for f,e in
ipairs(aE.AUDITABLE)do
if not d[e]then local g,h={},{}for j,k in pairs(d)do g[j]=k end;g[e]=true
for j,k in pairs(a)do h[j]=k end;h.caps=g;local i=aE.build(h)
for j,k in pairs(i)do local l=rawget(c,j)
if l==nil then
rawset(c,j,aU(k,e,tostring(j),b))elseif type(l)=="table"and type(k)=="table"and
getmetatable(l)==nil then local m
for n,o in pairs(k)do
if rawget(l,n)==nil then if not m then m={}for p,q in pairs(l)do
m[p]=q end end;m[n]=aU(o,e,tostring(j)..
"."..tostring(n),b)end end;if m then rawset(c,j,m)end end end end end;return c end;return aE