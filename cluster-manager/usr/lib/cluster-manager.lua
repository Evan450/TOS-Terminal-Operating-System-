
local aV,ar,as,aF,ax,ay,at="active","bridge","cancelled","draining","inline","refuse","string"
local function av(...)for a=1,select("#",...)do local c,b=pcall(require,(select(a,...)))if
c and b then return b end end end;local aw=av("kernel.fs","filesystem")
local ap=require("computer")local aq=av("kernel.event","event")
local ao=require("kernel.net")local am=require("kernel.net.protocol")local aj
do
local a=av("kernel.log","log")if a and a.info then aj=a else
aj={info=function()end,warn=function()end,error=function()end}end end;local ak="cluster.mgr"local an={}local az=false;local ai=nil;local ah=nil;local aA={}local aB={}local au={}
local al=nil;local aG=0;local aH="/etc/cluster-manager.cfg"
local aW={master_address=nil,hostname=nil,compute_profile="mixed",worker_count=4,storage_type=nil,storage_capacity=nil,cluster_protocol="1.0",register_retry_seconds=10,min_heartbeat_seconds=2,max_heartbeat_seconds=30,worker_bridge_address=nil,worker_bridge_enabled=false,worker_bridge_domain=0,worker_bridge_secret=nil,worker_bridge_bootstrap=180,worker_bridge_mode="opt-in",task_timeout_seconds=30,task_execution=ax}
local function aX()
return
{registered=false,domain_id=nil,master_addr=nil,heartbeat_interval=5,last_register_try=0,workers_active=0,workers_busy=0,queue_depth=0,storage_used=0,errors_last_min=0,state=aV,started_at=ap.uptime()}end
local function aY()if not aw.exists("/etc/hostname")then return nil end
local a=
aw.readFile and aw.readFile("/etc/hostname")if not a then return nil end;local b=a:match("[^\r\n]*")return b and
b:match("^%s*(.-)%s*$")or nil end
local function aZ()local a={}for b,c in pairs(aW)do a[b]=c end
if aw.exists(aH)then
local b=aw.readFile and aw.readFile(aH)local c,d=b and load(b,"="..aH,"t")
if c then local f,e=pcall(c)if f and type(e)==
"table"then for g,h in pairs(e)do a[g]=h end else
aj.error(ak,"config did not return a table: "..
tostring(e))end else
aj.error(ak,
"config load failed: "..tostring(d))end end;if not a.hostname then a.hostname=aY()or"manager"end
return a end
local function aK(a,b)
return
{hostname=a.hostname,profile=a.compute_profile,worker_count=a.worker_count,storage={external_type=a.storage_type or"none",external_capacity=a.storage_capacity or 0},cluster_protocol=a.cluster_protocol,started_at=b.started_at}end;an._registerPayload=aK
local function aL()if not ai.master_address then
aj.error(ak,"no master_address configured; cannot register")return false end
local a=aK(ai,ah)
local b=am.makePacket(am.TYPE.CLUSTER_REGISTER,a,{to=ai.master_address})local c,d=ao.send(ai.master_address,b)if not c then aj.warn(ak,"register send failed: "..
tostring(d))
return false end
ah.last_register_try=ap.uptime()
aj.info(ak,"CLUSTER_REGISTER sent to "..ai.master_address:sub(1,8).."...")return true end
local function a_(b,a)local d=b.payload or{}if a~=ai.master_address then
aj.warn(ak,"register_ack from unexpected sender "..
tostring(a))return end;if not d.accepted then
aj.error(ak,
"register rejected: "..tostring(d.reason))return end;ah.registered=true
ah.domain_id=d.domain_id;ah.master_addr=a
local c=tonumber(d.heartbeat_interval)or 5
if c<ai.min_heartbeat_seconds then c=ai.min_heartbeat_seconds end
if c>ai.max_heartbeat_seconds then c=ai.max_heartbeat_seconds end;ah.heartbeat_interval=c
aj.info(ak,string.format("registered as domain %d (hb=%ds)",d.domain_id or-1,c))end;local ba=6;local aM,aC=nil,0
local function aN()local a=package.loaded["cluster-storaged"]if
type(a)~="table"or
not(a.isRunning and a.isRunning())or not a.stats then
return nil end;local c,b=pcall(a.stats)return
c and
type(b)=="table"and tonumber(b.free_bytes)or nil end;an._localStoreFree=aN
local function bb()if not ah.registered or not ah.master_addr then
return end
local b={state=ah.state,workers_active=ai.worker_count,workers_busy=ah.workers_busy,queue_depth=ah.queue_depth,storage_used=ah.storage_used,errors_last_min=ah.errors_last_min,uptime=
ap.uptime()-ah.started_at}if ai.storage_type then b.external_type=ai.storage_type end
local a=aN()if a then aC=aC+1
if a~=aM or aC>=ba then b.external_capacity=a;aM,aC=a,0 end end
local c=am.makePacket(am.TYPE.CLUSTER_HEARTBEAT,b,{to=ah.master_addr})local d=pcall(ao.send,ah.master_addr,c)
if d then ah.errors_last_min=0 end end
local function bc(a)
if type(a)~="table"then return false,"payload not a table"end
if not a.assignment_id then return false,"missing assignment_id"end;if not a.job_id then return false,"missing job_id"end;if
a.tasks_inline~=nil and type(a.tasks_inline)~="table"then return false,
"tasks_inline not a list"end;if
a.tasks_inline and#a.tasks_inline>100 then
return false,"too many tasks_inline (>100)"end
if a.tasks_ref~=nil and
(
type(a.tasks_ref)~=at or type(a.store_addr)~=at)then return false,"tasks_ref needs a store_addr"end
if a.store_addrs~=nil then
if type(a.store_addrs)~="table"or
#a.store_addrs>8 then return false,"store_addrs not a short list"end;for c,b in ipairs(a.store_addrs)do
if type(b)~=at then return false,"store_addrs holds a non-address"end end end;return true end
local function aD(a,b,c)if not ah.master_addr then return end
local d=am.makePacket(am.TYPE.CLUSTER_ASSIGN_ACK,{assignment_id=a,accepted=b and true or false,reason=c},{to=ah.master_addr})pcall(ao.send,ah.master_addr,d)end
local function aE(a,b,c,d,e)if not ah.master_addr then return end
local f=am.makePacket(am.TYPE.CLUSTER_RESULT,{assignment_id=a,status=b,output_inline=c,errors=d,stats=e},{to=ah.master_addr})pcall(ao.send,ah.master_addr,f)end
local function aI(a,b)if type(a)~="table"or type(a.code)~=at then
return nil,"malformed task"end
local f={_input=a.input,math=math,string=string,table=table,pairs=pairs,ipairs=ipairs,next=next,select=select,type=type,tostring=tostring,tonumber=tonumber,error=error,pcall=pcall,xpcall=xpcall}local d,g=load(a.code,"=cluster:task","t",f)if not d then return nil,
"compile: "..tostring(g)end
local c=coroutine.create(d)
if type(debug)=="table"and debug.sethook and b then
pcall(debug.sethook,c,function()
if
b.cancelled then error("cancelled by CLUSTER_CANCEL",0)end end,"",5000)end;local h,e=coroutine.resume(c)if
type(debug)=="table"and debug.sethook then pcall(debug.sethook,c)end
if not h then
local i=tostring(e)if i:find(as,1,true)then return nil,as end;return nil,"runtime: "..i end;return e end
local function aO(a,b,c)if c>0 then return as end;if b==0 then return"ok"end
if a>0 and b==a then return"failed"end;return"partial"end;an._aggregateStatus=aO
local function aP(a,b,d,c)local e=ax
if b then if
type(a)=="table"and a.via_bridge==true then e=ar elseif d=="prefer"then e=ar end end
if e==ax then if c==ay then return ay end;if c==ar then return b and ar or ay end end;return e end;an._routeTask=aP
local function aQ(b,a,c)if(b or 0)==0 then return true end;if a==ay then
return false,"task_execution=refuse"end;if a==ar and not c then
return false,"task_execution=bridge and no worker bridge is up"end;return true end;an._canAcceptTasks=aQ
local function bd()if
not al or not al.mod or not al.mod.list then return nil end;local a={}
for c,b in ipairs(al.mod.list())do if
b.state=="idle"then a[#a+1]=b.addr end end;if#a==0 then return nil end;aG=(aG%#a)+1;return a[aG]end
local function aR(a,b)
local d={total=a,done=0,errorCount=0,cancelledCount=0,outputs={},errors={},recorded={},finished=false}
local function e()if d.finished or d.done<d.total then return end
d.finished=true
b(aO(d.total,d.errorCount,d.cancelledCount),d.outputs,
d.errorCount>0 and d.errors or nil,{errorCount=d.errorCount,cancelledCount=d.cancelledCount})end
function d.record(c,g,f)if d.recorded[c]then return end;d.recorded[c]=true
d.outputs[c]=g
if f==as then d.cancelledCount=d.cancelledCount+1 elseif f then d.errors[c]=f;d.errorCount=
d.errorCount+1 end;d.done=d.done+1;e()end;if a<=0 then e()end;return d end;an._newCollector=aR
local function be(a)local b=a.status;if b=="ok"then return a.output,nil end;if
b==as then return a.output,as end
if b=="timeout"then return a.output,"timeout: "..
tostring(a.err or"")end;return a.output,a.err or b or"worker error"end;local bf=15
local function bg(c,b,a)local j=av("cluster.protocol")
local e=av("kernel.serialize")local f=av("component")
local o=f and f.list and f.list("modem")()local d=o and f.proxy(o)if not(j and e and d)then
return a(nil,"no_modem")end;local g=j.PORT.PUBLIC_READ
local p=c.tasks_ref:gsub("^public://","")local q=c.assignment_id
for t in f.list("modem")do
if t==b then local u=av("cluster.store")if not u then return
a(nil,"no local store")end;local v,x=u.get(p)if not v then return
a(nil,"store: "..tostring(x))end;local y,w=pcall(e.decode,v)if y and
type(w)=="table"then return a(w)end;return
a(nil,"tasks did not decode")end end;local l=false
if d.isOpen and not d.isOpen(g)then l=d.open(g)end;local m,n,k,h={},0,nil,nil
local function i(t,u)
if k then aq.off("modem_message",k)k=nil end;if h then aq.cancelTimer(h)h=nil end;if l then pcall(d.close,g)
l=false end;a(t,u)end
k=aq.on("modem_message",function(w,w,t,u,w,v)if u~=g or t~=b then return end
local z,x=pcall(e.decode,v,{maxBytes=8192})if

not z or type(x)~="table"or x.magic~=j.PUB_MAGIC or x.op~="RES"or x.req_id~=q then return end
if x.err then return i(nil,"store: "..
tostring(x.err))end
if type(x.data)~=at or m[x.chunk or 1]then return end;m[x.chunk or 1]=x.data;n=n+1
if n< (x.total or 1)then return end;local A,y=pcall(e.decode,table.concat(m))if A and
type(y)=="table"then return i(y)end
i(nil,"tasks did not decode")end,"cluster-mgr.tasks")
h=aq.timer(bf,function()h=nil;i(nil,"timed out")end)
local r,s=pcall(d.send,b,g,e.encode(j.pubGet(p,q)))if not r then i(nil,tostring(s))end end
local function bh(a,b)local c,e={},{}local function f(h)
if type(h)==at and not e[h]then e[h]=true;c[#c+1]=h end end;f(a.store_addr)for i,h in
ipairs(
type(a.store_addrs)=="table"and a.store_addrs or{})do f(h)end;local d={}
local function g(h)
if h>#c then return
b(nil,#c==1 and d[1]or(
"no member had it: "..table.concat(d,"; ")))end
bg(a,c[h],function(i,j)if i then return b(i)end
d[#d+1]=(#c==1)and tostring(j)or(
c[h]:sub(1,8).." "..tostring(j))g(h+1)end)end;g(1)end
local function aS(a)local c=a.assignment_id;local e=a.tasks_inline or{}local f=ap.uptime()
local b=au[c]
if not b then b={id=c,p=a,cancelled=false,bridgeTids={}}au[c]=b end;b.pending=nil;if b.cancelled then au[c]=nil
aE(c,as,nil,nil,{duration=0,task_count=#e,error_count=0,cancelled_count=#e})return end;ah.workers_busy=
ah.workers_busy+1
b.collector=aR(#e,function(h,i,j,g)
ah.workers_busy=math.max(0,ah.workers_busy-1)
ah.errors_last_min=ah.errors_last_min+ (g.errorCount or 0)au[c]=nil
aE(c,h,i,j,{duration=ap.uptime()- (a.dispatched_at or f),task_count=#e,error_count=g.errorCount,cancelled_count=g.cancelledCount})end)if#e==0 then return end;local d=b.collector.record
for g,h in ipairs(e)do
if b.cancelled then
d(g,nil,as)else
local i=aP(h,al~=nil,ai.worker_bridge_mode,ai.task_execution)local j=(i==ar)and bd()or nil
if i==ay then
d(g,nil,"refused by task_execution="..
tostring(ai.task_execution))elseif j then
local k=al.mod.dispatch(j,h.code,{inputs=h.input,timeout=ai.task_timeout_seconds,on_result=function(m,n,l)b.bridgeTids[g]=nil;d(g,be(l))end})
if k then b.bridgeTids[g]=k elseif ai.task_execution==ar then
d(g,nil,"no idle worker and task_execution=bridge")else d(g,aI(h,b))end elseif i==ar then d(g,aI(h,b))else d(g,aI(h,b))end end end end
local function bi(b,a)if a~=ah.master_addr then
aj.warn(ak,"assign from non-master "..tostring(a):sub(1,8))return end;local c=b.payload or{}
local e,f=bc(c)if not e then aD(c.assignment_id,false,f)return end
if
ah.state==aF then aD(c.assignment_id,false,aF)return end
local g,d=aQ(c.tasks_inline and#c.tasks_inline or 0,ai.task_execution,al~=nil)if not g then aD(c.assignment_id,false,d)
aj.info(ak,"assignment refused: "..tostring(d))return end
aD(c.assignment_id,true)
au[c.assignment_id]={id=c.assignment_id,p=c,cancelled=false,pending=true,bridgeTids={}}
aq.timer(0.1,function()if not c.tasks_ref then return pcall(aS,c)end
bh(c,function(h,i)if h then
c.tasks_inline=h;return pcall(aS,c)end
aj.warn(ak,"assignment "..

tostring(c.assignment_id)..": cannot read its tasks: "..tostring(i))au[c.assignment_id]=nil
aE(c.assignment_id,"failed",nil,{"cannot read tasks: "..tostring(i)},{duration=0,task_count=0,error_count=1,cancelled_count=0})end)end)end
local function bj(b,a)local d=b.payload or{}if a and a~=ah.master_addr then
aj.warn(ak,"cancel from non-master "..
tostring(a):sub(1,8).." ignored")return end
local c=au[d.assignment_id]if not c then
aE(d.assignment_id,as,nil,nil,{reason="cancel_for_unknown_inflight"})return end;c.cancelled=true;if c.pending then
aj.info(ak,string.format("cancel before dispatch for assignment %s",tostring(d.assignment_id)))return end
if c.bridgeTids and
c.collector then for e,f in pairs(c.bridgeTids)do if al and al.mod and al.mod.cancel then
pcall(al.mod.cancel,f)end
c.collector.record(e,nil,as)end end
aj.info(ak,string.format("cancel flagged for assignment %d",d.assignment_id))end
local function bk(a,b)if b~=ah.master_addr then return end;local c=type(a)=="table"and a.payload or
nil;if
type(c)=="table"and c.undrain==true then
if ah.state==aF then aj.info(ak,"undrain requested")ah.state=aV end;return end
aj.info(ak,"drain requested")ah.state=aF end;local function bl()if ah.registered then return end;if ap.uptime()-ah.last_register_try<
ai.register_retry_seconds then return end
aL()end
local function bm()if not
ah.registered then return end;local a=ap.uptime()if
a-
(ah.last_heartbeat or 0)< (ah.heartbeat_interval or 0)then return end;ah.last_heartbeat=a;bb()end
function an.start()if az then return true end;ai=aZ()ah=aX()
if not ai.master_address then
aj.error(ak,"no master_address in /etc/cluster-manager.cfg; refusing to start")return false,"no master_address"end
local function a(b,c)local d=ao.on(b,c)aA[#aA+1]={type=b,id=d}end;a(am.TYPE.CLUSTER_REGISTER_ACK,a_)
a(am.TYPE.CLUSTER_ASSIGN,bi)a(am.TYPE.CLUSTER_CANCEL,bj)
a(am.TYPE.CLUSTER_DRAIN,bk)
aB.register=aq.interval(ai.register_retry_seconds,bl,"cluster-mgr.register")
aB.heartbeat=aq.interval(ai.min_heartbeat_seconds,bm,"cluster-mgr.heartbeat")
if ai.worker_bridge_enabled then local c,b=pcall(require,"cluster.worker")
if
not c or not b then
aj.warn(ak,"worker_bridge_enabled but cluster.worker module unavailable; running inline")else
if b.init then pcall(b.init,{log=aj,event=aq})end;local d,e=b.setSecret(ai.worker_bridge_secret)
if not d then
aj.error(ak,
"worker bridge disabled: "..tostring(e))else
local f,g=b.setDomainId(ai.worker_bridge_domain or 0)
if not f then
aj.error(ak,"worker bridge bind failed: "..tostring(g))else pcall(b.setBootstrap,ai.worker_bridge_bootstrap)
al={mod=b}
aj.info(ak,string.format("worker bridge up (domain %d, mode '%s', %ds bootstrap)",ai.worker_bridge_domain or 0,ai.worker_bridge_mode,
ai.worker_bridge_bootstrap or 0))end end end end
do local b=ai.task_execution
if b~=ax and b~=ar and b~=ay then
aj.warn(ak,"task_execution="..
tostring(b).." is not a known policy; treating it as 'inline'")ai.task_execution=ax;b=ax end
if b==ax then
if not
(type(debug)=="table"and type(debug.sethook)=="function")then
aj.warn(ak,"task_execution=inline and mid-task cancellation is "..

"UNAVAILABLE here (OpenComputers withholds debug.sethook): a task "..
"that never returns cannot be stopped, and OC's watchdog will "..
"reboot this whole computer, every seat included. Set "..

"task_execution='bridge' (run tasks on an OpenOS worker) or ".."'refuse' (run none) in /etc/cluster-manager.cfg to bound it.")end elseif b==ar and not al then
aj.warn(ak,"task_execution=bridge but no worker bridge is up: "..
"every assignment carrying tasks will be refused until one is.")elseif b==ay then
aj.info(ak,"task_execution=refuse: assignments carrying task code ".."are rejected; this Manager contributes presence and storage only.")end end;aL()az=true
aj.info(ak,"started (master="..
ai.master_address:sub(1,8).."...)")return true end
function an.stop()if not az then return true end;for b,a in pairs(aA)do
pcall(ao.off,a.type,a.id)end;aA={}
for b,a in pairs(aB)do pcall(aq.cancelTimer,a)end;aB={}
if al and al.mod and al.mod.stop then pcall(al.mod.stop)end;al=nil;az=false;ah.registered=false;aj.info(ak,"stopped")return true end
function an.workers()
if not al or not al.mod or not al.mod.list then return{}end;return al.mod.list()end
function an.status()if not az then return{running=false}end;local a=0;if al and al.mod and
al.mod.list then a=#al.mod.list()end
return
{running=true,registered=ah.registered,domain_id=ah.domain_id,master_addr=ah.master_addr,state=ah.state,bridge_enabled=
al~=nil,bridge_workers=a,cancel_midtask=(type(debug)=="table"and type(debug.sethook)=="function"),task_execution=ai.task_execution,workers_active=ai.worker_count,workers_busy=ah.workers_busy,queue_depth=ah.queue_depth,errors_last_min=ah.errors_last_min,uptime=
ap.uptime()-ah.started_at,inflight_assignments=(function()local b=0;for c in pairs(au)do b=b+1 end;return b end)()}end;local aT,aJ=2,3;local aU={[0]="GUEST",[1]="USER",[2]="ADMIN",[3]="ROOT"}
local bn={status=aT,workers=aT,drain=aJ,undrain=aJ,pair=aJ}
function an.endpoint(b,a,...)local c=bn[a]if not c then
return false,"unknown call: "..tostring(a)end;local d=b.tier or 0;if d<c then
return false,string.format("permission denied (need %s, have %s)",aU[c],
aU[d]or tostring(d))end
return true,an[a](...)end
do local b,a=pcall(require,"kernel.ipc")if b and type(a)=="table"then
a.register("cluster-manager",an.endpoint,"cluster-manager")end end;function an.drain()ah.state=aF;return true end
function an.undrain()ah.state=aV;return true end
function an.pair(a,b,c)c=c or{}
if type(a)~=at or#a<16 then return false,"invalid master address"end
if type(b)~=at or#b<12 then return false,"pairing code looks too short"end;local d=require("kernel.crypto")
local f=require("kernel.net.trust")local g=d.hashPassword(b,"tos-cluster-pair-v1")local j=3
local m=pcall(f.setLevel,"root",a,f.LEVEL.TRUSTED,j)local n=pcall(f.setSecret,"root",a,g,j)
if not(m and n)then return false,
"could not update local trust DB (admin tier required?)"end
local e=ao.getAddress and ao.getAddress()or nil;if type(e)~=at or#e<16 then
return false,"cannot determine this machine's modem address (no modem?)"end;local k=ap.uptime()
local o=d.hmac(g,
tostring(e).."|"..tostring(k))
local p=am.makePacket(am.TYPE.CLUSTER_PAIR_INIT,{mac=o,ts=k},{to=a})local h=false;local i=nil
local l=ao.on(am.TYPE.CLUSTER_PAIR_CONFIRM,function(t,u)if u~=a then return end
local v=t.payload or{}if type(v.mac)~=at or type(v.ts)~="number"then
i="malformed confirm"return end;local w=d.hmac(g,tostring(e)..
"|"..tostring(v.ts))if
d.ctEquals(w,v.mac)then h=true else i="MAC mismatch"end end)local q,r=pcall(ao.send,a,p)
if not q then
ao.off(am.TYPE.CLUSTER_PAIR_CONFIRM,l)return false,"send failed: "..tostring(r)end;local s=ap.uptime()+10;while not h and ap.uptime()<s do
aq.pull(0.25)end
ao.off(am.TYPE.CLUSTER_PAIR_CONFIRM,l)
if h then if ah then ah.master_addr=a end;return true,"paired"end;return false,
"no confirm received within 10s (local trust DB still updated; check net link). ".. (i or"")end;return an