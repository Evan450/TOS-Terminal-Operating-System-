local au,ap,aB,ab,ak="REGISTER_ACK","cworker","number","string","unresponsive"
local Z=require("computer")local av=require("component")
local al=require("kernel.serialize")local ae=require("cluster.protocol")local X={}local _,U=nil,nil;local aw="WRK"
local aq=nil;local W=nil;local am=1;local ar=1;local V={}local Y={}local ac=nil;local ad=nil;local as={}local an={}local aC=1024
function X.setSecret(a)if
a==nil then ad=nil;return true end
if type(a)~=ab or#a<16 then return false,
"secret must be a string of at least 16 bytes"end;ad=a;return true end;local ag={}local ah=nil;local ai=nil;local aj=nil;local af={}
local function T(a,b,...)if not _ then return end
local c=string.format(b,...)
if a=="warn"and _.warn then _.warn(ap,c)elseif a=="info"and _.info then
_.info(ap,c)elseif a=="debug"and _.debug then _.debug(ap,c)end end
local function ao(a)local b=type(a)
if b==ab then return"s"..#a..":"..a elseif b==aB then local c=tostring(a)return"n"..#c..
":"..c elseif b=="boolean"then return a and"bT"or"bF"elseif
b=="table"then local c={}for e in pairs(a)do if e~="mac"then c[#c+1]=e end end
table.sort(c,function(e,f)
local g,h=type(e),type(f)if g~=h then return g<h end;return e<f end)local d={}
for f,e in ipairs(c)do d[#d+1]=ao(e)..ao(a[e])end;return"{"..table.concat(d).."}"end;return"z"end
local function aa(b,a)if not W then return false,"domain_id not set"end;a.magic=aw
if ad then
local g,f=pcall(require,"kernel.crypto")if g and f and f.hmac and f.salt then a.nonce=f.salt(16)
a.mac=f.hmac(ad,ao(a))end end;local e=al.compact(a)local c,d=false,nil;for g,f in ipairs(af)do
local h,i=pcall(f.send,b,W,e)c=c or h;if not h then d=i end end
if not c then return false,
"send failed on all NICs: "..tostring(d)end;return true end
local function ax()af={}for a in av.list("modem")do local c,b=pcall(av.proxy,a)
if c and b then af[#af+1]=b end end end
local function ay(a)for c,b in ipairs(af)do pcall(b.open,a)end end
local function az(a)for c,b in ipairs(af)do pcall(b.close,a)end end
local function aA(b,a,c)a.rev=tonumber(c.rev)or 1
if a.rev<2 then
T("warn",
"Worker %s (%s) runs an older cluster-worker.lua: tasks there cannot ".."return a value. Copy the new file to it",b:sub(1,8),tostring(a.hostname))end end
local function aD(a,b)local c=V[a]
if not c then
if not ac or Z.uptime()>ac then
aa(a,{op=au,accepted=false,reason="bootstrap window closed"})
T("warn","Rejected worker %s: bootstrap closed",a:sub(1,8))return end;local d=am;am=am+1
V[a]={id=d,state="idle",hostname=tostring(b.hostname or"worker-"..d),capabilities=
type(b.capabilities)=="table"and b.capabilities or{},last_seen=Z.uptime(),pings_missed=0,current_task=
nil,last_ping_sent=nil}aa(a,{op=au,rev=2,accepted=true,worker_id=d})
aA(a,V[a],b)
T("info","Registered worker %d (%s) at %s",d,V[a].hostname,a:sub(1,8))return end
if c.current_task then
aa(a,{op=au,accepted=false,reason="task in flight; reboot will be honored after timeout"})
T("warn","Refusing re-REGISTER from %s: task %s still in flight",a:sub(1,8),tostring(c.current_task))return end;c.state="idle"c.last_seen=Z.uptime()c.pings_missed=0;c.current_task=nil;c.last_ping_sent=
nil
c.hostname=tostring(b.hostname or c.hostname)
if type(b.capabilities)=="table"then c.capabilities=b.capabilities end
aa(a,{op=au,rev=2,accepted=true,worker_id=c.id})aA(a,c,b)
T("info","Re-registered worker %d at %s",c.id,a:sub(1,8))end
local function at(b,a)a.last_seen=Z.uptime()a.pings_missed=0;if a.state==ak then a.state=
a.current_task and"busy"or"idle"
T("info","Worker %s recovered",b:sub(1,8))end end
local function aE(b,a)local d=V[b]if not d then return end;at(b,d)local c=tonumber(a.task_id)
if not c then return end;local e=Y[c]if not e or e.worker_addr~=b then return end
local f={task_id=c,status=tostring(a.status or
"ok"),err=type(a.err)==ab and a.err or nil}
if d.rev<2 then
f.output=type(a.output)==ab and a.output or""elseif a.value~=nil then local h=e.parts or{}e.parts,e.sent_at=h,Z.uptime()h[
tonumber(a.part)or 1]=tostring(a.value)for k=1,
tonumber(a.parts)or 1 do if not h[k]then return end end;local i,j=al.decode(table.concat(h),{maxBytes=
64*1024})
f.output=i;if i==nil then f.status="fail"
f.err="the worker's result could not be read: "..tostring(j)end end
if d.current_task==c then d.current_task=nil;d.state="idle"end;local g=e.on_result;Y[c]=nil;if g then pcall(g,b,c,f)end;if aj then
pcall(aj,b,c,f)end end
local function aF(a,b)local d=V[a]if not d then return end;at(a,d)
local c=Y[tonumber(b.task_id)]
if c and c.worker_addr==a then c.sent_at=Z.uptime()end
T("debug","Worker %s task %s: progress=%s %s",a:sub(1,8),tostring(b.task_id),tostring(b.progress),tostring(
b.msg or""))end;local function aG(a,b)local c=V[a]if c then at(a,c)end end
local aH={REGISTER=aD,RESULT=aE,PROGRESS=aF,PONG=aG}
local function aI(d,d,a,c,d,b)if c~=W then return end;if type(b)~=ab then return end
if#b>8192 then T("debug","Oversized frame from %s (%d bytes) dropped",a:sub(1,8),
#b)return end;local g,e=pcall(al.decode,b)
if not g or type(e)~="table"then return end;if e.magic~=aw then return end
if ad then local i,k=e.nonce,e.mac;if type(i)~=ab or#i<8 or#i>
64 then
T("warn","WRK frame from %s missing/bad nonce",a:sub(1,8))return end;if
type(k)~=ab or#k~=64 then
T("warn","WRK frame from %s missing/bad mac",a:sub(1,8))return end
local l,j=pcall(require,"kernel.crypto")if not l or not j or not j.hmac then
T("warn","crypto unavailable; dropping WRK frame from %s",a:sub(1,8))return end
local m=j.hmac(ad,ao(e))if not j.ctEquals(m,k)then
T("warn","WRK frame from %s failed MAC",a:sub(1,8))return end;if as[i]then
T("warn","WRK frame from %s replayed nonce",a:sub(1,8))return end;as[i]=true;an[#an+1]=i;if
#an>aC then local n=table.remove(an,1)as[n]=nil end end;local h=e.op;local f=aH[h]if not f then return end;f(a,e)end
local function aJ()local a=Z.uptime()local b=ae.TIMING.WORKER_PING
for d,c in pairs(V)do
if c.state=="idle"or c.state==
ak then if not c.last_ping_sent or
(a-c.last_ping_sent)>=b then
aa(d,{op="PING",time=math.floor(a)})c.last_ping_sent=a end;local e=
a- (c.last_seen or 0)if
e>= (2*b)and c.state~=ak then c.state=ak
c.pings_missed=(c.pings_missed or 0)+1
T("warn","Worker %s unresponsive (%.0fs silent)",d:sub(1,8),e)end end end end
local function aK()local b=Z.uptime()local a={}for d,c in pairs(Y)do if(b-c.sent_at)>c.timeout then
a[#a+1]=d end end
for d,c in ipairs(a)do local e=Y[c]
if e then
aa(e.worker_addr,{op="CANCEL",task_id=c})local f=V[e.worker_addr]if f and f.current_task==c then f.current_task=nil
f.state=ak end;local g=e.on_result;Y[c]=nil
local h={task_id=c,status="timeout",output="",err=string.format("task timed out after %ds",e.timeout)}if g then pcall(g,e.worker_addr,c,h)end;if aj then
pcall(aj,e.worker_addr,c,h)end
T("warn","Task %d on %s timed out",c,e.worker_addr:sub(1,8))end end end;function X.init(a)_=a.log;U=a.event;return true end
function X.setDomainId(a)if
type(a)~=aB or a<0 then return false,"invalid domain_id"end
if ad==nil then return false,

"refusing to bind: cluster shared secret not set ".."(set 'shared_secret' (16+ bytes) in /etc/cluster.cfg)"end
if W and W~=ae.workerPort(a)then az(W)V={}Y={}am=1 end;aq=a;W=ae.workerPort(a)ax()ay(W)
if U and#ag==0 then
ag[1]={"modem_message",U.on("modem_message",aI,ap)}
ag[2]={"component_added",U.on("component_added",function(c,c,b)if b=="modem"and W then ax()ay(W)end end,ap)}end;if U and not ah and U.interval then
ah=U.interval(ae.TIMING.WORKER_PING,aJ,"cworker:ping")end
if
U and not ai and U.interval then ai=U.interval(2,aK,"cworker:timeout")end;T("info","Bound to domain %d on port %d",a,W)return true end
function X.setBootstrap(a)a=a or ae.TIMING.BOOTSTRAP_WINDOW
if
type(a)~=aB or a<=0 then ac=nil;T("info","Bootstrap window closed")return true end;ac=Z.uptime()+a
T("info","Bootstrap window open for %ds",a)return true end
function X.isBootstrapOpen()return ac~=nil and Z.uptime()<=ac end
function X.list()local a={}for c,b in pairs(V)do
a[#a+1]={addr=c,id=b.id,state=b.state,hostname=b.hostname,rev=b.rev,last_seen=b.last_seen,current_task=b.current_task}end
return a end;function X.domainId()return aq end;function X.workerPort()return W end
function X.dispatch(b,c,a)if type(b)~=ab then return
nil,"addr required"end;if type(c)~=ab or c==""then return nil,
"code required"end;a=a or{}local d=V[b]if not d then
return nil,"unknown worker"end;if d.state~="idle"then return nil,
"worker not idle: "..tostring(d.state)end;local f=
tonumber(a.timeout)or ae.TIMING.TASK_TIMEOUT;local e=ar
ar=ar+1
local g,h=aa(b,{op="TASK",task_id=e,code=c,input=
d.rev>=2 and a.input~=nil and al.compact(a.input)or nil,inputs=d.rev<2 and(
type(a.input)=="table"and a.input or{})or nil,timeout=f})if not g then return nil,h end;d.state="busy"d.current_task=e
Y[e]={worker_addr=b,sent_at=Z.uptime(),timeout=f,code=c,on_result=
type(a.on_result)=="function"and a.on_result or nil}return e end
function X.cancel(a)local c=Y[a]if not c then return false,"unknown task"end
aa(c.worker_addr,{op="CANCEL",task_id=a})local b=V[c.worker_addr]if b and b.current_task==a then b.current_task=nil
b.state=ak end;Y[a]=nil;return true end
function X.onResult(a)if type(a)~="function"and a~=nil then
return false,"callback must be function or nil"end;aj=a;return true end
function X.forget(a)local b=V[a]if not b then return false,"unknown worker"end;if b.current_task then Y[b.current_task]=
nil end;V[a]=nil
T("info","Forgot worker %d (%s)",b.id,a:sub(1,8))return true end
function X.stop()if W then az(W)end
if U then if U.off then
for b,a in ipairs(ag)do pcall(U.off,a[1],a[2])end end;ag={}if U.cancelTimer then if ah then
pcall(U.cancelTimer,ah)ah=nil end
if ai then pcall(U.cancelTimer,ai)ai=nil end end end;V={}Y={}W=nil;aq=nil;ac=nil end;return X