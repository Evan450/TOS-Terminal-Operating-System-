local aq,ar,aI,aw,ax,as="bridge","cancelled","draining","inline","refuse","string"
local function au(...)for a=1,select("#",...)
do local c,b=pcall(require,(select(a,...)))
if c and b then return b end end end;local av=au("kernel.fs","filesystem")
local ao=require("computer")local ap=au("kernel.event","event")
local an=require("kernel.net")local al=require("kernel.net.protocol")local ai
do
local a=au("kernel.log","log")if a and a.info then ai=a else
ai={info=function()end,warn=function()end,error=function()end}end end;local ak="cluster.mgr"local am={}local ay=false;local ah=nil;local ag=nil;local az={}local aA={}local at={}
local aj=nil;local aE=0;local aF="/etc/cluster-manager.cfg"
local aU={master_address=nil,hostname=nil,compute_profile="mixed",worker_count=4,storage_type=nil,storage_capacity=nil,cluster_protocol="1.0",register_retry_seconds=10,min_heartbeat_seconds=2,max_heartbeat_seconds=30,worker_bridge_address=nil,worker_bridge_enabled=false,worker_bridge_domain=0,worker_bridge_secret=nil,worker_bridge_bootstrap=180,worker_bridge_mode="opt-in",task_timeout_seconds=30,task_execution=aw}
local function aV()
return
{registered=false,domain_id=nil,master_addr=nil,heartbeat_interval=5,last_register_try=0,workers_active=0,workers_busy=0,queue_depth=0,storage_used=0,errors_last_min=0,state="active",started_at=ao.uptime()}end
local function aW()if not av.exists("/etc/hostname")then return nil end
local a=
av.readFile and av.readFile("/etc/hostname")if not a then return nil end;local b=a:match("[^\r\n]*")return b and
b:match("^%s*(.-)%s*$")or nil end
local function aX()local a={}for b,c in pairs(aU)do a[b]=c end
if av.exists(aF)then
local b=av.readFile and av.readFile(aF)local c,d=b and load(b,"="..aF,"t")
if c then local f,e=pcall(c)if f and type(e)==
"table"then for g,h in pairs(e)do a[g]=h end else
ai.error(ak,"config did not return a table: "..
tostring(e))end else
ai.error(ak,
"config load failed: "..tostring(d))end end;if not a.hostname then a.hostname=aW()or"manager"end
return a end
local function aJ(a,b)
return
{hostname=a.hostname,profile=a.compute_profile,worker_count=a.worker_count,storage={external_type=a.storage_type or"none",external_capacity=a.storage_capacity or 0},cluster_protocol=a.cluster_protocol,started_at=b.started_at}end;am._registerPayload=aJ
local function aK()if not ah.master_address then
ai.error(ak,"no master_address configured; cannot register")return false end
local a=aJ(ah,ag)
local b=al.makePacket(al.TYPE.CLUSTER_REGISTER,a,{to=ah.master_address})local c,d=an.send(ah.master_address,b)if not c then ai.warn(ak,"register send failed: "..
tostring(d))
return false end
ag.last_register_try=ao.uptime()
ai.info(ak,"CLUSTER_REGISTER sent to "..ah.master_address:sub(1,8).."...")return true end
local function aY(b,a)local d=b.payload or{}if a~=ah.master_address then
ai.warn(ak,"register_ack from unexpected sender "..
tostring(a))return end;if not d.accepted then
ai.error(ak,
"register rejected: "..tostring(d.reason))return end;ag.registered=true
ag.domain_id=d.domain_id;ag.master_addr=a
local c=tonumber(d.heartbeat_interval)or 5
if c<ah.min_heartbeat_seconds then c=ah.min_heartbeat_seconds end
if c>ah.max_heartbeat_seconds then c=ah.max_heartbeat_seconds end;ag.heartbeat_interval=c
ai.info(ak,string.format("registered as domain %d (hb=%ds)",d.domain_id or-1,c))end;local aZ=6;local aL,aB=nil,0
local function aM()local a=package.loaded["cluster-storaged"]if
type(a)~="table"or
not(a.isRunning and a.isRunning())or not a.stats then
return nil end;local c,b=pcall(a.stats)return
c and
type(b)=="table"and tonumber(b.free_bytes)or nil end;am._localStoreFree=aM
local function a_()if not ag.registered or not ag.master_addr then
return end
local b={state=ag.state,workers_active=ah.worker_count,workers_busy=ag.workers_busy,queue_depth=ag.queue_depth,storage_used=ag.storage_used,errors_last_min=ag.errors_last_min,uptime=
ao.uptime()-ag.started_at}if ah.storage_type then b.external_type=ah.storage_type end
local a=aM()if a then aB=aB+1
if a~=aL or aB>=aZ then b.external_capacity=a;aL,aB=a,0 end end
local c=al.makePacket(al.TYPE.CLUSTER_HEARTBEAT,b,{to=ag.master_addr})local d=pcall(an.send,ag.master_addr,c)
if d then ag.errors_last_min=0 end end
local function ba(a)
if type(a)~="table"then return false,"payload not a table"end
if not a.assignment_id then return false,"missing assignment_id"end;if not a.job_id then return false,"missing job_id"end;if
a.tasks_inline~=nil and type(a.tasks_inline)~="table"then return false,
"tasks_inline not a list"end;if
a.tasks_inline and#a.tasks_inline>100 then
return false,"too many tasks_inline (>100)"end
if a.tasks_ref~=nil and
(
type(a.tasks_ref)~=as or type(a.store_addr)~=as)then return false,"tasks_ref needs a store_addr"end
if a.store_addrs~=nil then
if type(a.store_addrs)~="table"or
#a.store_addrs>8 then return false,"store_addrs not a short list"end;for c,b in ipairs(a.store_addrs)do
if type(b)~=as then return false,"store_addrs holds a non-address"end end end;return true end
local function aC(a,b,c)if not ag.master_addr then return end
local d=al.makePacket(al.TYPE.CLUSTER_ASSIGN_ACK,{assignment_id=a,accepted=b and true or false,reason=c},{to=ag.master_addr})pcall(an.send,ag.master_addr,d)end
local function aD(a,b,c,d,e)if not ag.master_addr then return end
local f=al.makePacket(al.TYPE.CLUSTER_RESULT,{assignment_id=a,status=b,output_inline=c,errors=d,stats=e},{to=ag.master_addr})pcall(an.send,ag.master_addr,f)end
local function aG(a,b)if type(a)~="table"or type(a.code)~=as then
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
local i=tostring(e)if i:find(ar,1,true)then return nil,ar end;return nil,"runtime: "..i end;return e end
local function aN(a,b,c)if c>0 then return ar end;if b==0 then return"ok"end
if a>0 and b==a then return"failed"end;return"partial"end;am._aggregateStatus=aN
local function aO(a,b,d,c)local e=aw
if b then if
type(a)=="table"and a.via_bridge==true then e=aq elseif d=="prefer"then e=aq end end
if e==aw then if c==ax then return ax end;if c==aq then return b and aq or ax end end;return e end;am._routeTask=aO
local function aP(b,a,c)if(b or 0)==0 then return true end;if a==ax then
return false,"task_execution=refuse"end;if a==aq and not c then
return false,"task_execution=bridge and no worker bridge is up"end;return true end;am._canAcceptTasks=aP
local function bb()if
not aj or not aj.mod or not aj.mod.list then return nil end;local a={}
for c,b in ipairs(aj.mod.list())do if
b.state=="idle"then a[#a+1]=b.addr end end;if#a==0 then return nil end;aE=(aE%#a)+1;return a[aE]end
local function aQ(a,b)
local d={total=a,done=0,errorCount=0,cancelledCount=0,outputs={},errors={},recorded={},finished=false}
local function e()if d.finished or d.done<d.total then return end
d.finished=true
b(aN(d.total,d.errorCount,d.cancelledCount),d.outputs,
d.errorCount>0 and d.errors or nil,{errorCount=d.errorCount,cancelledCount=d.cancelledCount})end
function d.record(c,g,f)if d.recorded[c]then return end;d.recorded[c]=true
d.outputs[c]=g
if f==ar then d.cancelledCount=d.cancelledCount+1 elseif f then d.errors[c]=f;d.errorCount=
d.errorCount+1 end;d.done=d.done+1;e()end;if a<=0 then e()end;return d end;am._newCollector=aQ
local function bc(a)local b=a.status;if b=="ok"then return a.output,nil end;if
b==ar then return a.output,ar end
if b=="timeout"then return a.output,"timeout: "..
tostring(a.err or"")end;return a.output,a.err or b or"worker error"end;local bd=15
local function be(c,b,a)local j=au("cluster.protocol")
local e=au("kernel.serialize")local f=au("component")
local o=f and f.list and f.list("modem")()local d=o and f.proxy(o)if not(j and e and d)then
return a(nil,"no_modem")end;local g=j.PORT.PUBLIC_READ
local p=c.tasks_ref:gsub("^public://","")local q=c.assignment_id
for t in f.list("modem")do
if t==b then local u=au("cluster.store")if not u then return
a(nil,"no local store")end;local v,x=u.get(p)if not v then return
a(nil,"store: "..tostring(x))end;local y,w=pcall(e.decode,v)if y and
type(w)=="table"then return a(w)end;return
a(nil,"tasks did not decode")end end;local l=false
if d.isOpen and not d.isOpen(g)then l=d.open(g)end;local m,n,k,h={},0,nil,nil
local function i(t,u)
if k then ap.off("modem_message",k)k=nil end;if h then ap.cancelTimer(h)h=nil end;if l then pcall(d.close,g)
l=false end;a(t,u)end
k=ap.on("modem_message",function(w,w,t,u,w,v)if u~=g or t~=b then return end
local z,x=pcall(e.decode,v,{maxBytes=8192})if

not z or type(x)~="table"or x.magic~=j.PUB_MAGIC or x.op~="RES"or x.req_id~=q then return end
if x.err then return i(nil,"store: "..
tostring(x.err))end
if type(x.data)~=as or m[x.chunk or 1]then return end;m[x.chunk or 1]=x.data;n=n+1
if n< (x.total or 1)then return end;local A,y=pcall(e.decode,table.concat(m))if A and
type(y)=="table"then return i(y)end
i(nil,"tasks did not decode")end,"cluster-mgr.tasks")
h=ap.timer(bd,function()h=nil;i(nil,"timed out")end)
local r,s=pcall(d.send,b,g,e.encode(j.pubGet(p,q)))if not r then i(nil,tostring(s))end end
local function bf(a,b)local c,e={},{}local function f(h)
if type(h)==as and not e[h]then e[h]=true;c[#c+1]=h end end;f(a.store_addr)for i,h in
ipairs(
type(a.store_addrs)=="table"and a.store_addrs or{})do f(h)end;local d={}
local function g(h)
if h>#c then return
b(nil,#c==1 and d[1]or(
"no member had it: "..table.concat(d,"; ")))end
be(a,c[h],function(i,j)if i then return b(i)end
d[#d+1]=(#c==1)and tostring(j)or(
c[h]:sub(1,8).." "..tostring(j))g(h+1)end)end;g(1)end
local function aR(a)local c=a.assignment_id;local e=a.tasks_inline or{}local f=ao.uptime()
local b=at[c]
if not b then b={id=c,p=a,cancelled=false,bridgeTids={}}at[c]=b end;b.pending=nil;if b.cancelled then at[c]=nil
aD(c,ar,nil,nil,{duration=0,task_count=#e,error_count=0,cancelled_count=#e})return end;ag.workers_busy=
ag.workers_busy+1
b.collector=aQ(#e,function(h,i,j,g)
ag.workers_busy=math.max(0,ag.workers_busy-1)
ag.errors_last_min=ag.errors_last_min+ (g.errorCount or 0)at[c]=nil
aD(c,h,i,j,{duration=ao.uptime()- (a.dispatched_at or f),task_count=#e,error_count=g.errorCount,cancelled_count=g.cancelledCount})end)if#e==0 then return end;local d=b.collector.record
for g,h in ipairs(e)do
if b.cancelled then
d(g,nil,ar)else
local i=aO(h,aj~=nil,ah.worker_bridge_mode,ah.task_execution)local j=(i==aq)and bb()or nil
if i==ax then
d(g,nil,"refused by task_execution="..
tostring(ah.task_execution))elseif j then
local k=aj.mod.dispatch(j,h.code,{inputs=h.input,timeout=ah.task_timeout_seconds,on_result=function(m,n,l)b.bridgeTids[g]=nil;d(g,bc(l))end})
if k then b.bridgeTids[g]=k elseif ah.task_execution==aq then
d(g,nil,"no idle worker and task_execution=bridge")else d(g,aG(h,b))end elseif i==aq then d(g,aG(h,b))else d(g,aG(h,b))end end end end
local function bg(b,a)if a~=ag.master_addr then
ai.warn(ak,"assign from non-master "..tostring(a):sub(1,8))return end;local c=b.payload or{}
local e,f=ba(c)if not e then aC(c.assignment_id,false,f)return end
if
ag.state==aI then aC(c.assignment_id,false,aI)return end
local g,d=aP(c.tasks_inline and#c.tasks_inline or 0,ah.task_execution,aj~=nil)if not g then aC(c.assignment_id,false,d)
ai.info(ak,"assignment refused: "..tostring(d))return end
aC(c.assignment_id,true)
at[c.assignment_id]={id=c.assignment_id,p=c,cancelled=false,pending=true,bridgeTids={}}
ap.timer(0.1,function()if not c.tasks_ref then return pcall(aR,c)end
bf(c,function(h,i)if h then
c.tasks_inline=h;return pcall(aR,c)end
ai.warn(ak,"assignment "..

tostring(c.assignment_id)..": cannot read its tasks: "..tostring(i))at[c.assignment_id]=nil
aD(c.assignment_id,"failed",nil,{"cannot read tasks: "..tostring(i)},{duration=0,task_count=0,error_count=1,cancelled_count=0})end)end)end
local function bh(b,a)local d=b.payload or{}if a and a~=ag.master_addr then
ai.warn(ak,"cancel from non-master "..
tostring(a):sub(1,8).." ignored")return end
local c=at[d.assignment_id]if not c then
aD(d.assignment_id,ar,nil,nil,{reason="cancel_for_unknown_inflight"})return end;c.cancelled=true;if c.pending then
ai.info(ak,string.format("cancel before dispatch for assignment %s",tostring(d.assignment_id)))return end
if c.bridgeTids and
c.collector then for e,f in pairs(c.bridgeTids)do if aj and aj.mod and aj.mod.cancel then
pcall(aj.mod.cancel,f)end
c.collector.record(e,nil,ar)end end
ai.info(ak,string.format("cancel flagged for assignment %d",d.assignment_id))end;local function bi(b,a)if a~=ag.master_addr then return end
ai.info(ak,"drain requested")ag.state=aI end
local function bj()
if ag.registered then return end;if
ao.uptime()-ag.last_register_try<ah.register_retry_seconds then return end;aK()end
local function bk()if not ag.registered then return end;local a=ao.uptime()if
a-
(ag.last_heartbeat or 0)< (ag.heartbeat_interval or 0)then return end;ag.last_heartbeat=a;a_()end
function am.start()if ay then return true end;ah=aX()ag=aV()
if not ah.master_address then
ai.error(ak,"no master_address in /etc/cluster-manager.cfg; refusing to start")return false,"no master_address"end
local function a(b,c)local d=an.on(b,c)az[#az+1]={type=b,id=d}end;a(al.TYPE.CLUSTER_REGISTER_ACK,aY)
a(al.TYPE.CLUSTER_ASSIGN,bg)a(al.TYPE.CLUSTER_CANCEL,bh)
a(al.TYPE.CLUSTER_DRAIN,bi)
aA.register=ap.interval(ah.register_retry_seconds,bj,"cluster-mgr.register")
aA.heartbeat=ap.interval(ah.min_heartbeat_seconds,bk,"cluster-mgr.heartbeat")
if ah.worker_bridge_enabled then local c,b=pcall(require,"cluster.worker")
if
not c or not b then
ai.warn(ak,"worker_bridge_enabled but cluster.worker module unavailable; running inline")else
if b.init then pcall(b.init,{log=ai,event=ap})end;local d,e=b.setSecret(ah.worker_bridge_secret)
if not d then
ai.error(ak,
"worker bridge disabled: "..tostring(e))else
local f,g=b.setDomainId(ah.worker_bridge_domain or 0)
if not f then
ai.error(ak,"worker bridge bind failed: "..tostring(g))else pcall(b.setBootstrap,ah.worker_bridge_bootstrap)
aj={mod=b}
ai.info(ak,string.format("worker bridge up (domain %d, mode '%s', %ds bootstrap)",ah.worker_bridge_domain or 0,ah.worker_bridge_mode,
ah.worker_bridge_bootstrap or 0))end end end end
do local b=ah.task_execution
if b~=aw and b~=aq and b~=ax then
ai.warn(ak,"task_execution="..
tostring(b).." is not a known policy; treating it as 'inline'")ah.task_execution=aw;b=aw end
if b==aw then
if not
(type(debug)=="table"and type(debug.sethook)=="function")then
ai.warn(ak,"task_execution=inline and mid-task cancellation is "..

"UNAVAILABLE here (OpenComputers withholds debug.sethook): a task "..
"that never returns cannot be stopped, and OC's watchdog will "..
"reboot this whole computer, every seat included. Set "..

"task_execution='bridge' (run tasks on an OpenOS worker) or ".."'refuse' (run none) in /etc/cluster-manager.cfg to bound it.")end elseif b==aq and not aj then
ai.warn(ak,"task_execution=bridge but no worker bridge is up: "..
"every assignment carrying tasks will be refused until one is.")elseif b==ax then
ai.info(ak,"task_execution=refuse: assignments carrying task code ".."are rejected; this Manager contributes presence and storage only.")end end;aK()ay=true
ai.info(ak,"started (master="..
ah.master_address:sub(1,8).."...)")return true end
function am.stop()if not ay then return true end;for b,a in pairs(az)do
pcall(an.off,a.type,a.id)end;az={}
for b,a in pairs(aA)do pcall(ap.cancelTimer,a)end;aA={}
if aj and aj.mod and aj.mod.stop then pcall(aj.mod.stop)end;aj=nil;ay=false;ag.registered=false;ai.info(ak,"stopped")return true end
function am.workers()
if not aj or not aj.mod or not aj.mod.list then return{}end;return aj.mod.list()end
function am.status()if not ay then return{running=false}end;local a=0;if aj and aj.mod and
aj.mod.list then a=#aj.mod.list()end
return
{running=true,registered=ag.registered,domain_id=ag.domain_id,master_addr=ag.master_addr,state=ag.state,bridge_enabled=
aj~=nil,bridge_workers=a,cancel_midtask=(type(debug)=="table"and type(debug.sethook)=="function"),task_execution=ah.task_execution,workers_active=ah.worker_count,workers_busy=ag.workers_busy,queue_depth=ag.queue_depth,errors_last_min=ag.errors_last_min,uptime=
ao.uptime()-ag.started_at,inflight_assignments=(function()local b=0;for c in pairs(at)do b=b+1 end;return b end)()}end;local aS,aH=2,3;local aT={[0]="GUEST",[1]="USER",[2]="ADMIN",[3]="ROOT"}
local bl={status=aS,workers=aS,drain=aH,undrain=aH,pair=aH}
function am.endpoint(b,a,...)local c=bl[a]if not c then
return false,"unknown call: "..tostring(a)end;local d=b.tier or 0;if d<c then
return false,string.format("permission denied (need %s, have %s)",aT[c],
aT[d]or tostring(d))end
return true,am[a](...)end
do local b,a=pcall(require,"kernel.ipc")if b and type(a)=="table"then
a.register("cluster-manager",am.endpoint,"cluster-manager")end end;function am.drain()ag.state=aI;return true end;function am.undrain()ag.state="active"
return true end
function am.pair(a,b,c)c=c or{}if type(a)~=as or#a<16 then return false,
"invalid master address"end
if
type(b)~=as or#b<12 then return false,"pairing code looks too short"end;local d=require("kernel.crypto")
local f=require("kernel.net.trust")local g=d.hashPassword(b,"tos-cluster-pair-v1")local j=3
local m=pcall(f.setLevel,"root",a,f.LEVEL.TRUSTED,j)local n=pcall(f.setSecret,"root",a,g,j)
if not(m and n)then return false,
"could not update local trust DB (admin tier required?)"end
local e=an.getAddress and an.getAddress()or nil;if type(e)~=as or#e<16 then
return false,"cannot determine this machine's modem address (no modem?)"end;local k=ao.uptime()
local o=d.hmac(g,
tostring(e).."|"..tostring(k))
local p=al.makePacket(al.TYPE.CLUSTER_PAIR_INIT,{mac=o,ts=k},{to=a})local h=false;local i=nil
local l=an.on(al.TYPE.CLUSTER_PAIR_CONFIRM,function(t,u)if u~=a then return end
local v=t.payload or{}if type(v.mac)~=as or type(v.ts)~="number"then
i="malformed confirm"return end;local w=d.hmac(g,tostring(e)..
"|"..tostring(v.ts))if
d.ctEquals(w,v.mac)then h=true else i="MAC mismatch"end end)local q,r=pcall(an.send,a,p)
if not q then
an.off(al.TYPE.CLUSTER_PAIR_CONFIRM,l)return false,"send failed: "..tostring(r)end;local s=ao.uptime()+10;while not h and ao.uptime()<s do
ap.pull(0.25)end
an.off(al.TYPE.CLUSTER_PAIR_CONFIRM,l)
if h then if ag then ag.master_addr=a end;return true,"paired"end;return false,
"no confirm received within 10s (local trust DB still updated; check net link). ".. (i or"")end;return am