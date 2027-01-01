
local cq,cr,bp,bq,cs,bH,bB,bx,bT,bU,by,bm="active","assignment ","bridge","cancelled","cluster.protocol","draining","failed","inline","kernel.serialize","number","refuse","string"
local function bi(...)for a=1,select("#",...)do local c,b=pcall(require,(select(a,...)))if
c and b then return b end end end;local bI=bi("kernel.fs","filesystem")
local bh=require("computer")local bj=bi("kernel.event","event")
local bl=require("kernel.net")local bg=require("kernel.net.protocol")local bc
do
local a=bi("kernel.log","log")if a and a.info then bc=a else
bc={info=function()end,warn=function()end,error=function()end}end end;local bd="cluster.mgr"local bf={}local bz=false;local bb=nil;local ba=nil;local bC={}local bu={}local bo={}local bn={}
local be=nil;local bJ=0;local bk={}local br={}local bv=nil;local bs=nil;local bK="/etc/cluster-manager.cfg"
local ct={master_address=nil,hostname=nil,compute_profile="mixed",worker_count=4,storage_type=nil,storage_capacity=nil,cluster_protocol="1.0",register_retry_seconds=10,min_heartbeat_seconds=2,max_heartbeat_seconds=30,worker_bridge_address=
nil,worker_bridge_enabled=false,worker_bridge_domain=0,worker_bridge_secret=nil,worker_bridge_bootstrap=180,worker_bridge_mode="opt-in",task_timeout_seconds=30,task_execution=bx}
local function cu()
return
{registered=false,domain_id=nil,master_addr=nil,heartbeat_interval=5,last_register_try=0,workers_active=0,workers_busy=0,storage_used=0,errors_last_min=0,state=cq,started_at=bh.uptime()}end
local function cv()
local b,a=pcall(function()return bl.getHostname and bl.getHostname()end)
if b and type(a)==bm and a~=""and a~="tos"then return a end end
local function cw()local a={}for b,c in pairs(ct)do a[b]=c end
if bI.exists(bK)then
local b=bI.readFile and bI.readFile(bK)local c,d=b and load(b,"="..bK,"t")
if c then local f,e=pcall(c)if f and type(e)==
"table"then for g,h in pairs(e)do a[g]=h end else
bc.error(bd,"config did not return a table: "..
tostring(e))end else
bc.error(bd,
"config load failed: "..tostring(d))end end;if not a.hostname then a.hostname=cv()or"manager"end
return a end
local function bV(a,b)
return
{hostname=a.hostname,profile=a.compute_profile,worker_count=a.worker_count,storage={external_type=a.storage_type or"none",external_capacity=a.storage_capacity or 0},cluster_protocol=a.cluster_protocol,started_at=b.started_at,reads_parts=true}end;bf._registerPayload=bV
local function bL()if not bb.master_address then
bc.error(bd,"no master_address configured; cannot register")return false end
local a=bV(bb,ba)
local b=bg.makePacket(bg.TYPE.CLUSTER_REGISTER,a,{to=bb.master_address})local c,d=bl.send(bb.master_address,b)if not c then bc.warn(bd,"register send failed: "..
tostring(d))
return false end
ba.last_register_try=bh.uptime()
bc.info(bd,"CLUSTER_REGISTER sent to "..bb.master_address:sub(1,8).."...")return true end;bf._sendRegister=bL
local function cx(b,a)local c=b.payload or{}if a~=bb.master_address then
bc.warn(bd,
"register_ack from unexpected sender "..tostring(a))return end
if not c.accepted then
if ba.registered then
bc.warn(bd,
"the Master does not know this machine ("..tostring(c.reason).."); registering again")ba.registered=false;return bf._sendRegister()end
bc.error(bd,"register rejected: "..tostring(c.reason))return end;ba.result_acks=c.result_acks==true;ba.registered=true
ba.domain_id=c.domain_id;ba.master_addr=a
local d=tonumber(c.heartbeat_interval)or 5
if d<bb.min_heartbeat_seconds then d=bb.min_heartbeat_seconds end
if d>bb.max_heartbeat_seconds then d=bb.max_heartbeat_seconds end;ba.heartbeat_interval=d
bc.info(bd,string.format("registered as domain %d (hb=%ds)",c.domain_id or-1,d))for f,e in pairs(bn)do e.next_at=0 end;bf._resendResults()end;local cy=6;local bW,bD=nil,0
local function bX()local a=package.loaded["cluster-storaged"]if
type(a)~="table"or
not(a.isRunning and a.isRunning())or not a.stats then
return nil end;local c,b=pcall(a.stats)return
c and
type(b)=="table"and tonumber(b.free_bytes)or nil end;bf._localStoreFree=bX
local function cz()local a,b={},{}
for d,c in ipairs({bo,bn})do for e in pairs(c)do if not b[e]then b[e]=true
a[#a+1]=e end end end;return#a<=200 and a or nil end
local function cA()
if not ba.registered or not ba.master_addr then return end
local b={state=ba.state,workers_active=bb.worker_count,workers_busy=ba.workers_busy,queue_depth=#bk,storage_used=ba.storage_used,errors_last_min=ba.errors_last_min,uptime=bh.uptime()-ba.started_at,assignments_running=cz(),reads_parts=true}if bb.storage_type then b.external_type=bb.storage_type end
local a=bX()if a then bD=bD+1
if a~=bW or bD>=cy then b.external_capacity=a;bW,bD=a,0 end end
local c=bg.makePacket(bg.TYPE.CLUSTER_HEARTBEAT,b,{to=ba.master_addr})local d=pcall(bl.send,ba.master_addr,c)
if d then ba.errors_last_min=0 end end
local function cB(a)
if type(a)~="table"then return false,"payload not a table"end
if not a.assignment_id then return false,"missing assignment_id"end;if not a.job_id then return false,"missing job_id"end;if
a.tasks_inline~=nil and type(a.tasks_inline)~="table"then return false,
"tasks_inline not a list"end;if
a.tasks_inline and#a.tasks_inline>100 then
return false,"too many tasks_inline (>100)"end
for c,b in
ipairs({"tasks","inputs"})do local e,d=a[b.."_ref"],a[b.."_parts"]
if e~=nil and(type(e)~=bm or
type(a.store_addr)~=bm)then return
false,b.."_ref needs a store_addr"end;if d~=nil and
(math.type(d)~="integer"or d<1 or d>64)then
return false,b.."_parts is not a number of parts"end end
if a.store_addrs~=nil then
if type(a.store_addrs)~="table"or
#a.store_addrs>8 then return false,"store_addrs not a short list"end;for c,b in ipairs(a.store_addrs)do
if type(b)~=bm then return false,"store_addrs holds a non-address"end end end;return true end
local function bE(a,b,c)if not ba.master_addr then return end
local d=bg.makePacket(bg.TYPE.CLUSTER_ASSIGN_ACK,{assignment_id=a,accepted=b and true or false,reason=c},{to=ba.master_addr})pcall(bl.send,ba.master_addr,d)end;local bY=5*1024;local bF=32*1024;local bZ=1000;local cC=0.5;local function bM(a)local b={}
for c,d in pairs(a)do b[c]=d end;return b end
local function cD(a)local b,c,d={},0,false
local e=bh.uptime()
local f={_input=a,inputs=type(a)=="table"and a or{},print=function(...)if d then return end;local h={}
for j=1,select("#",...)
do h[j]=tostring((select(j,...)))end;local g=table.concat(h,"\t")if c+#g>bY then
g,d=g:sub(1,math.max(0,bY-c)),true end;b[#b+1]=g;c=c+#g+1 end,pause=function()if
bh.uptime()-e<cC then return end;coroutine.yield()
e=bh.uptime()end,tostring=tostring,tonumber=tonumber,type=type,pairs=pairs,ipairs=ipairs,next=next,select=select,pcall=pcall,xpcall=xpcall,error=error,assert=assert,unpack=table.unpack,table=bM(table),string=bM(string),math=bM(math),os={clock=os.clock,time=os.time,date=os.date}}f.string.dump=nil
return f,function()
if d then b[#b+1]="... (cut: a task may print 5 KB)"end
return#b>0 and table.concat(b,"\n")or nil end end
local function b_(b,a)local d=type(a)=="table"and getmetatable(a)
if
type(d)=="table"and d.__tostring then a=tostring(a)end
if a=="too long without yielding"then
a=
"it computed for longer than the machine allows without a pause (5 seconds unless the server says ".."otherwise); call pause() in its loops, or split it into smaller tasks"end
local c=
(type(a)==bm or type(a)==bU)and tostring(a)or"the error is a "..type(a)..", not a message"if#c>bZ then c=c:sub(1,bZ).."..."end;return b..": "..c end
local function bN(a,c,b)local d=type(a)if
d=="function"or d=="thread"or d=="userdata"then return"a "..d end
if
d==bU and(
a~=a or a==math.huge or a==-math.huge)then return"a number that is "..
(a~=a and"not a number (0/0)"or"infinite")end;if d~="table"then return nil end
if b[a]then return"a table that holds itself"end;if c>40 then return"tables more than 40 deep"end;b[a]=true
for e,f in pairs(a)do
if

type(e)~=bm and type(e)~=bU and type(e)~="boolean"then return"a table with a "..type(e).." as a key"end;local g=bN(e,c+1,b)or bN(f,c+1,b)if g then return g end end;b[a]=nil;return nil end
local function cE(a,b)local d=bN(a,1,{})if d then
return nil,"result: "..d.." cannot be sent back"end;local c=b(a)
if#c>bF then return nil,
("result: too big to send back: %d KB of at most %d. Return less, or split the job"):format(math.ceil(
#c/1024),bF//1024)end;return c end;local ca=1500;local bt=2000;local cb,cF=10,60;local function bO(a)local c=bi(bT)local d,b=pcall(c.compact,a)return d and b or
nil,b end
local function bP(a,b)
local d=bg.makePacket(a,b,{to=ba.master_addr})local e,c,f=pcall(bl.send,ba.master_addr,d)if not e then
return false,tostring(c)end;return c~=false,f end
local function cc(a)
if#a.blob<=ca or not ba.result_acks then
local c,d=bP(bg.TYPE.CLUSTER_RESULT,a.payload)
if not c and not ba.result_acks and
tostring(d):find("too large",1,true)then
bc.error(bd,"the result of assignment "..tostring(a.id)..
" does not fit one packet, and this Master takes only one")
bP(bg.TYPE.CLUSTER_RESULT,{assignment_id=a.id,status=bB,errors={"the result is too big for one packet: update cluster-master"},stats=a.payload.stats,attempt=a.payload.attempt,final=true})end;return end;local b=math.ceil(#a.blob/bt)
for c=1,b do
bP(bg.TYPE.CLUSTER_RESULT_CHUNK,{assignment_id=a.id,chunk_idx=c,chunk_total=b,whole=true,attempt=a.payload.attempt,data=a.blob:sub((
c-1)*bt+1,c*bt)})end end;local cd=64*bt;local ce=4*3600;local cG=10
local function cf(a)for b in bi("component").list("modem")do if
b==a then return true end end;return false end
local function cg(b,a,d,e,f,c)local l=bi(cs)local m=bi(bT)local j=bi("component")local p=j and j.list and
j.list("modem")()local g=p and j.proxy(p)if not
(l and m and g)then return c(nil,"no_modem")end
local h=l.PORT.PUBLIC_READ;local n=false
if g.isOpen and not g.isOpen(h)then n=g.open(h)end;local k,i;local function o(s,t)if k then bj.off("modem_message",k)k=nil end;if i then
bj.cancelTimer(i)i=nil end;if n then pcall(g.close,h)n=false end
c(s,t)end
k=bj.on("modem_message",function(v,v,s,t,v,u)if
t~=h or s~=b then return end
local z,w=pcall(m.decode,u,{maxBytes=8192})
if

not z or type(w)~="table"or w.magic~=l.PUB_MAGIC or w.op~=d or w.req_id~=a.req_id or w.key~=a.key then return end;local x,y=f(w)if x~=nil or y then o(x,y)end end,"cluster-mgr.store")
i=bj.timer(e,function()i=nil;o(nil,"timed out")end)local q,r=pcall(g.send,b,h,m.compact(a))if not q then
o(nil,tostring(r))end end
local function cH(c,a,b,e,f,d)
if cf(c)then local g=bi("cluster.store")local h,i=nil,"no local store"if g then
h,i=g.put(a,b,{ttl=ce,overwrite=true})end
bj.timer(0,function()d(h and true,i)end)return end
cg(c,{magic=bi(cs).PUB_MAGIC,op="PUT",key=a,data=b,ttl=ce,req_id=f,sig=bi("kernel.crypto").hmac(e,a.."\0"..b)},"PUT_RES",cG,function(g)if
g.err then return nil,tostring(g.err)end;return true end,d)end
local function cI(a,b,c,d,e,f)local h,i,j=math.max(1,math.ceil(#b/bt)),{},nil
local function g(l,k,m)local n=c[l]if not
n then return f(i,h,j)end
if k>h then i[#i+1]=n;return g(l+1,1,1)end
cH(n,h==1 and a or a.."/"..k,b:sub((k-1)*bt+1,k*bt),d,e,function(p,o)if p then
return g(l,k+1,1)end
if o=="timed out"and m<2 then return g(l,k,m+1)end;j=n:sub(1,8)..": "..tostring(o)g(l+1,1,1)end)end;g(1,1,1)end;local bw
local function cJ(b,a)local c={id=a.assignment_id,storing=true}
local d,f=bO(a.output_inline)
if not d or#d>cd then a.status,a.output_inline,a.final=bB,nil,true
a.errors={d and
string.format("the result is too big for Public storage: %d KB of at most %d. Return less, or split the job",math.ceil(
#d/1024),cd//1024)or
"the result cannot be stored: "..tostring(f)}return bw(a)end;if#d<=ca then return bw(a)end;bn[c.id]=c;local e=("job-%d/results/%d-%d"):format(b.job_id,c.id,
b.attempt or 1)
cI(e,d,b.store_addrs,b.result_pass,c.id,function(g,i,h)if
bn[c.id]~=c then return end
if g[1]then a.output_inline=nil
a.output_ref,a.output_parts="public://"..e,i;a.output_addrs,a.output_bytes=g,#d;return bw(a)end
bc.warn(bd,cr..tostring(c.id)..
": Public storage did not take its result: "..tostring(h))bw(a,h)end)end
local function bA(c,d,b,e,f,g,h,a)if not ba.master_addr then return end
local i={assignment_id=c,status=d,output_inline=b,errors=e,stats=f,attempt=g,final=h}if

a and a.result_pass and type(a.store_addrs)=="table"and ba.result_acks and type(b)=="table"and next(b)~=nil then
return cJ(a,i)end;bw(i)end
function bw(a,b)local d=a.assignment_id;local c,f=bO(a)
if not c or#c>bF then
local g=

c and b and string.format("the result is %d KB, and Public storage did not take it: %s",math.ceil(
#c/1024),b)or
c and string.format("the result is too big to send back: %d KB of at most %d. Return less, or split the job",math.ceil(#c/1024),
bF//1024)or"the result cannot be sent back: "..tostring(f)a.status,a.output_inline,a.errors=bB,nil,{g}a.final=not b;c=bO(a)end
local e={id=d,payload=a,blob=c,wait=cb,next_at=bh.uptime()+cb}bn[d]=ba.result_acks and e or nil;cc(e)end
function bf._resendResults()if not ba.registered then return end;local a=bh.uptime()
for c,b in pairs(bn)do if not
b.storing and a>=b.next_at then cc(b)
b.next_at,b.wait=a+b.wait,math.min(b.wait*2,cF)end end end
local function cK(a,b)local c=a.payload or{}
if b~=ba.master_addr or c.result~=true then return end
local d=c.assignment_id~=nil and bn[c.assignment_id]
if d and not d.storing then bn[c.assignment_id]=nil end end;local bG=bi("kernel.instrument")
local function cL(a,b)if a==nil then return nil,b end
local c=bi(bT)local d,e=cE(a,c.compact)if d then return a,b end;return nil,b or e end
local function cM(a,c,b)local e,h=cD(c)local i,f=e.pause,nil;local d,g
if bG then
d,g=bG.load(a.code,"=cluster:task",e,function()if b and b.cancelled then
error("cancelled by CLUSTER_CANCEL",0)end;if coroutine.running()==f and
coroutine.isyieldable()then i()end end,true)else d,g=load(a.code,"=cluster:task","t",e)end;if not d then return nil,b_("compile",g)end
f=coroutine.create(d)return{co=f,printed=h}end
local function cN(a,b)local d,e=a.co,a.printed;local f,c=coroutine.resume(d)if f and
coroutine.status(d)~="dead"then return true end;if not f then if b and
b.cancelled then return false,nil,bq end
return false,e(),b_("runtime",c)end;if c==nil then c=e()end
return false,c end
local function cO(a)local b,d,c=a.todo[a.at],nil,bq
if not a.inflight.cancelled then if not a.now then
a.now,c=cM(b.task,b.input,a.inflight)end;if a.now then local e;e,d,c=cN(a.now,a.inflight)
if e then return end end end;a.now,a.at=nil,a.at+1;a.record(b.i,d,c)end
local function ch()bv=nil;local a=table.remove(br,1)
if a then local b,c=pcall(cO,a)if not b then
a.inflight.broke(c)elseif a.todo[a.at]then br[#br+1]=a end end;if br[1]and not bv then bv=bj.timer(0,ch)end end
local function ci(a,b,c)if c>0 then return bq end;if b==0 then return"ok"end
if a>0 and b==a then return bB end;return"partial"end;bf._aggregateStatus=ci
local function cj(a,b,d,c)local e=bx
if b then if
type(a)=="table"and a.via_bridge==true then e=bp elseif d=="prefer"then e=bp end end
if e==bx then if c==by then return by end;if c==bp then return b and bp or by end end;return e end;bf._routeTask=cj
local function ck(b,a,c)if(b or 0)==0 then return true end;if a==by then
return false,"task_execution=refuse"end;if a==bp and not c then
return false,"task_execution=bridge and no worker bridge is up"end;return true end;bf._canAcceptTasks=ck
local function cl()if
not be or not be.mod or not be.mod.list then return nil end;local a={}
for c,b in ipairs(be.mod.list())do if
b.state=="idle"then a[#a+1]=b.addr end end;if#a==0 then return nil end;bJ=(bJ%#a)+1;return a[bJ]end
local function cm(a,b)
local d={total=a,done=0,errorCount=0,cancelledCount=0,outputs={},errors={},recorded={},finished=false,unsent=0}
local function e()if d.finished or d.done<d.total then return end
d.finished=true
b(ci(d.total,d.errorCount,d.cancelledCount),d.outputs,
d.errorCount>0 and d.errors or nil,{errorCount=d.errorCount,cancelledCount=d.cancelledCount,final=
d.unsent>0 and d.unsent==d.errorCount or nil})end
function d.record(f,g,c)if d.recorded[f]then return end;d.recorded[f]=true;g,c=cL(g,c)
d.outputs[f]=g
if c==bq then d.cancelledCount=d.cancelledCount+1 elseif c then d.errors[f]=c;d.errorCount=
d.errorCount+1;if tostring(c):find("^result: ")then
d.unsent=d.unsent+1 end end;d.done=d.done+1;e()end;if a<=0 then e()end;return d end;bf._newCollector=cm
local function cP(a)local b=a.status;if b=="ok"then return a.output,nil end;if
b==bq then return a.output,bq end
if b=="timeout"then return a.output,"timeout: "..
tostring(a.err or"")end;return a.output,a.err or b or"worker error"end;local cQ=15
local function cR(b,d,c,a)
if cf(c)then local g=bi("cluster.store")if not g then
return a(nil,"no local store")end;local h,i=g.get(b)if not h then return
a(nil,"store: "..tostring(i))end;return a(h)end;local e,f={},0
cg(c,bi(cs).pubGet(b,d),"RES",cQ,function(g)if g.err then
return nil,"store: "..tostring(g.err)end;if
type(g.data)~=bm or e[g.chunk or 1]then return end;e[g.chunk or 1]=g.data;f=f+1;if f>=
(g.total or 1)then return table.concat(e)end end,a)end
local function cS(a,d,b,c)local e,f={},{}local function g(k)
if type(k)==bm and not f[k]then f[k]=true;e[#e+1]=k end end;g(a.store_addr)for l,k in
ipairs(
type(a.store_addrs)=="table"and a.store_addrs or{})do g(k)end
local h,i=d:gsub("^public://",""),{}b=b or 1
local function j(k)
if k>b then local o=table.concat(i)
local q,p=pcall(bi(bT).decode,o,{maxBytes=#o})if q and p~=nil then return c(p)end
return c(nil,"it did not decode")end;local n,l=b==1 and h or(h.."/"..k),{}
local function m(o)
if o>#e then return
c(nil,
#e==1 and l[1]or("no member had it: "..table.concat(l,"; ")))end
cR(n,a.assignment_id,e[o],function(p,q)if p then i[k]=p;return j(k+1)end
l[#l+1]=
(#e==1)and tostring(q)or(e[o]:sub(1,8).." "..tostring(q))m(o+1)end)end;m(1)end;j(1)end;local cT=60
local function cn()for b,a in
ipairs(be and be.mod and be.mod.list()or{})do
if a.state=="idle"or a.state=="busy"then return true end end;return false end
local function bQ()if#bk==0 then bs=nil;return end
if cn()then bs=nil else bs=bs or bh.uptime()
if
bh.uptime()-bs>=cT then local a=bk;bk,bs={},nil;for c,b in ipairs(a)do
b.record(b.i,nil,
"no worker has answered for a minute, and task_execution=bridge ".."keeps tasks off the Manager")end end;return end
while bk[1]do local a=bk[1]
if not a.inflight.cancelled then local b=cl()if not b then break end
local c,d=a.send(b)if not c then
a.record(a.i,nil,"could not be handed to a worker: "..tostring(d))end end;table.remove(bk,1)end end
local function cU(b,a)local e=b.assignment_id;local c=b.tasks_inline or{}local g=bh.uptime()if
a.superseded then return end;a.pending=nil;if a.cancelled then bo[e]=nil
bA(e,bq,nil,nil,{duration=0,task_count=#c,error_count=0,cancelled_count=#c},b.attempt)return end;ba.workers_busy=
ba.workers_busy+1
a.collector=cm(#c,function(i,j,k,h)
ba.workers_busy=math.max(0,ba.workers_busy-1)
ba.errors_last_min=ba.errors_last_min+ (h.errorCount or 0)if a.superseded then return end;bo[e]=nil
bA(e,i,j,k,{duration=bh.uptime()-
(b.dispatched_at or g),task_count=#c,error_count=h.errorCount,cancelled_count=h.cancelledCount},b.attempt,h.final,b)end)if#c==0 then return end;local d=a.collector.record;local f={}
for h,i in ipairs(c)do local k=
type(i)=="table"and type(i.code)==bm;local j
if k then j=i.input end;if j==nil then j=b.inputs_inline end
local function l(m)
local n,o=be.mod.dispatch(m,i.code,{input=j,timeout=bb.task_timeout_seconds,on_result=function(q,r,p)a.bridgeTids[h]=
nil;d(h,cP(p))if#bk>0 then bj.timer(0,bQ)end end})if n then a.bridgeTids[h]=n end;return n~=nil,o end
if a.cancelled then d(h,nil,bq)elseif not k then d(h,nil,"malformed task")else
local m=cj(i,be~=nil,bb.worker_bridge_mode,bb.task_execution)
if m==by then
d(h,nil,"refused by task_execution="..tostring(bb.task_execution))elseif m==bp and bb.task_execution==bp then
bk[#bk+1]={i=h,inflight=a,record=d,send=l}else local n=m==bp and cl()if not(n and l(n))then
f[#f+1]={i=h,task=i,input=j}end end end end;bQ()if f[1]then br[#br+1]={inflight=a,record=d,todo=f,at=1}if not bv then
bv=bj.timer(0,ch)end end end
local function bR(a)
if not(a.bridgeTids and a.collector)then return end;for b,c in pairs(a.bridgeTids)do if be and be.mod and be.mod.cancel then
pcall(be.mod.cancel,c)end
a.collector.record(b,nil,bq)end;for b=#bk,1,-1 do
local c=bk[b]
if c.inflight==a then table.remove(bk,b)c.record(c.i,nil,bq)end end end
local function cV(b,a)if a~=ba.master_addr then
bc.warn(bd,"assign from non-master "..tostring(a):sub(1,8))return end;local c=b.payload or{}
local j,k=cB(c)if not j then bE(c.assignment_id,false,k)return end
if
ba.state==bH then bE(c.assignment_id,false,bH)return end;local h=
c.tasks_ref and 1 or c.tasks_inline and#c.tasks_inline or 0;local f,g=ck(h,bb.task_execution,
be~=nil)if
f and h>0 and bb.task_execution==bp and not cn()then
f,g=false,"task_execution=bridge and no worker is here"end;if not f then
bE(c.assignment_id,false,g)
bc.info(bd,"assignment refused: "..tostring(g))return end
bE(c.assignment_id,true)local e=bo[c.assignment_id]
if e then e.superseded,e.cancelled=true,true;bR(e)end;bn[c.assignment_id]=nil
local d={id=c.assignment_id,p=c,cancelled=false,pending=true,bridgeTids={}}bo[c.assignment_id]=d
function d.broke(m)
bc.error(bd,cr..tostring(c.assignment_id)..": "..
tostring(m))local n=d.collector
if n and not n.finished then n.finished,d.cancelled=true,true;ba.workers_busy=math.max(0,
ba.workers_busy-1)bR(d)end;if d.superseded then return end;bo[c.assignment_id]=nil
bA(c.assignment_id,bB,nil,{
"the Manager could not run it: "..tostring(m)},nil,c.attempt)end
local function l()local m,n=pcall(cU,c,d)if not m then d.broke(n)end end
local function i(m,n)local o=c[m.."_ref"]if not o then return n()end
cS(c,o,c[m.."_parts"],function(p,q)if d.superseded then
return end;if
m=="tasks"and p~=nil and type(p)~="table"then p,q=nil,"it is not a list"end;if p~=nil then
c[m.."_inline"]=p;return n()end
bc.warn(bd,cr..
tostring(c.assignment_id)..": cannot read its "..m..": "..
tostring(q))bo[c.assignment_id]=nil
bA(c.assignment_id,bB,nil,{"cannot read "..
m..": "..tostring(q)},{duration=0,task_count=0,error_count=1,cancelled_count=0},c.attempt)end)end
bj.timer(0.1,function()
i("tasks",function()i("inputs",l)end)end)end
local function cW(b,a)local c=b.payload or{}if a and a~=ba.master_addr then
bc.warn(bd,"cancel from non-master "..
tostring(a):sub(1,8).." ignored")return end
local d=bo[c.assignment_id]if not d then if bn[c.assignment_id]then return end
bA(c.assignment_id,bq,nil,nil,{reason="cancel_for_unknown_inflight"},c.attempt)return end
d.cancelled=true;if d.pending then
bc.info(bd,string.format("cancel before dispatch for assignment %s",tostring(c.assignment_id)))return end;bR(d)
bc.info(bd,string.format("cancel flagged for assignment %d",c.assignment_id))end
local function cX(a,b)if b~=ba.master_addr then return end;local c=type(a)=="table"and a.payload or
nil;if
type(c)=="table"and c.undrain==true then
if ba.state==bH then bc.info(bd,"undrain requested")ba.state=cq end;return end
bc.info(bd,"drain requested")ba.state=bH end;local function cY()if ba.registered then return end;if bh.uptime()-ba.last_register_try<
bb.register_retry_seconds then return end
bL()end
local function cZ()if not
ba.registered then return end;local a=bh.uptime()if
a-
(ba.last_heartbeat or 0)< (ba.heartbeat_interval or 0)then return end;ba.last_heartbeat=a;cA()end
function bf.start()if bz then return true end;bb=cw()ba=cu()bo,bn,bk,bs={},{},{},nil;br,bv={},nil
if not
bb.master_address then
bc.error(bd,"no master_address in /etc/cluster-manager.cfg; refusing to start")return false,"no master_address"end
local function a(b,c)local d=bl.on(b,c)bC[#bC+1]={type=b,id=d}end;a(bg.TYPE.CLUSTER_REGISTER_ACK,cx)
a(bg.TYPE.CLUSTER_ASSIGN,cV)a(bg.TYPE.CLUSTER_CANCEL,cW)
a(bg.TYPE.CLUSTER_DRAIN,cX)a(bg.TYPE.CLUSTER_ASSIGN_ACK,cK)
bu.register=bj.interval(bb.register_retry_seconds,cY,"cluster-mgr.register")
bu.heartbeat=bj.interval(bb.min_heartbeat_seconds,cZ,"cluster-mgr.heartbeat")
bu.results=bj.interval(5,bf._resendResults,"cluster-mgr.results")bu.waiting=bj.interval(1,bQ,"cluster-mgr.waiting")
if
bb.worker_bridge_enabled then local c,b=pcall(require,"cluster.worker")
if not c or not b then
bc.warn(bd,"worker_bridge_enabled but cluster.worker module unavailable; running inline")else
if b.init then pcall(b.init,{log=bc,event=bj})end;local d,e=b.setSecret(bb.worker_bridge_secret)
if not d then
bc.error(bd,
"worker bridge disabled: "..tostring(e))else
local f,g=b.setDomainId(bb.worker_bridge_domain or 0)
if not f then
bc.error(bd,"worker bridge bind failed: "..tostring(g))else pcall(b.setBootstrap,bb.worker_bridge_bootstrap)
be={mod=b}
bc.info(bd,string.format("worker bridge up (domain %d, mode '%s', %ds bootstrap)",bb.worker_bridge_domain or 0,bb.worker_bridge_mode,
bb.worker_bridge_bootstrap or 0))end end end end
do local b=bb.task_execution
if b~=bx and b~=bp and b~=by then
bc.warn(bd,"task_execution="..
tostring(b).." is not a known policy; treating it as 'inline'")bb.task_execution=bx;b=bx end
if b==bx then
if not bG then
bc.warn(bd,"task_execution=inline, and this TOS is too old to end a "..

"task that never pauses: one holds every seat until OpenComputers "..
"stops it, or the whole computer. Update TOS, or set ".."task_execution='bridge' (run tasks on an OpenOS worker) or "..
"'refuse' (run none) in /etc/cluster-manager.cfg to bound it.")end elseif b==bp and not be then
bc.warn(bd,"task_execution=bridge but no worker bridge is up: "..
"every assignment carrying tasks will be refused until one is.")elseif b==by then
bc.info(bd,"task_execution=refuse: assignments carrying task code ".."are rejected; this Manager contributes presence and storage only.")end end;bL()bz=true
bc.info(bd,"started (master="..
bb.master_address:sub(1,8).."...)")return true end
function bf.stop()if not bz then return true end;for b,a in pairs(bC)do
pcall(bl.off,a.type,a.id)end;bC={}
for b,a in pairs(bu)do pcall(bj.cancelTimer,a)end;bu={}
if be and be.mod and be.mod.stop then pcall(be.mod.stop)end;be=nil;bz=false;ba.registered=false;bc.info(bd,"stopped")return true end
function bf.workers()
if not be or not be.mod or not be.mod.list then return{}end;return be.mod.list()end
function bf.status()if not bz then return{running=false}end;local a=0;if be and be.mod and
be.mod.list then a=#be.mod.list()end
return
{running=true,registered=ba.registered,domain_id=ba.domain_id,master_addr=ba.master_addr,state=ba.state,bridge_enabled=
be~=nil,bridge_workers=a,cancel_midtask=bG~=nil,task_execution=bb.task_execution,workers_active=bb.worker_count,workers_busy=ba.workers_busy,queue_depth=#bk,errors_last_min=ba.errors_last_min,uptime=bh.uptime()-ba.started_at,inflight_assignments=(function()
local b=0;for c in pairs(bo)do b=b+1 end;return b end)()}end;local co,bS=2,3;local cp={[0]="GUEST",[1]="USER",[2]="ADMIN",[3]="ROOT"}
local c_={status=co,workers=co,drain=bS,undrain=bS,pair=bS}
function bf.endpoint(b,a,...)local c=c_[a]if not c then
return false,"unknown call: "..tostring(a)end;local d=b.tier or 0;if d<c then
return false,string.format("permission denied (need %s, have %s)",cp[c],
cp[d]or tostring(d))end
return true,bf[a](...)end
do local b,a=pcall(require,"kernel.ipc")if b and type(a)=="table"then
a.register("cluster-manager",bf.endpoint,"cluster-manager")end end;function bf.drain()ba.state=bH;return true end
function bf.undrain()ba.state=cq;return true end
function bf.pair(a,b,c)c=c or{}
if type(a)~=bm or#a<16 then return false,"invalid master address"end
if type(b)~=bm or#b<12 then return false,"pairing code looks too short"end;local d=require("kernel.crypto")
local f=require("kernel.net.trust")local g=d.hashPassword(b,"tos-cluster-pair-v1")local j=3
local m=pcall(f.setLevel,"root",a,f.LEVEL.TRUSTED,j)local n=pcall(f.setSecret,"root",a,g,j)
if not(m and n)then return false,
"could not update local trust DB (admin tier required?)"end
local e=bl.getAddress and bl.getAddress()or nil;if type(e)~=bm or#e<16 then
return false,"cannot determine this machine's modem address (no modem?)"end;local k=bh.uptime()
local o=d.hmac(g,
tostring(e).."|"..tostring(k))
local p=bg.makePacket(bg.TYPE.CLUSTER_PAIR_INIT,{mac=o,ts=k},{to=a})local h=false;local i=nil
local l=bl.on(bg.TYPE.CLUSTER_PAIR_CONFIRM,function(t,u)if u~=a then return end
local v=t.payload or{}if type(v.mac)~=bm or type(v.ts)~=bU then i="malformed confirm"
return end;local w=d.hmac(g,tostring(e)..
"|"..tostring(v.ts))if
d.ctEquals(w,v.mac)then h=true else i="MAC mismatch"end end)local q,r=pcall(bl.send,a,p)
if not q then
bl.off(bg.TYPE.CLUSTER_PAIR_CONFIRM,l)return false,"send failed: "..tostring(r)end;local s=bh.uptime()+10;while not h and bh.uptime()<s do
bj.pull(0.25)end
bl.off(bg.TYPE.CLUSTER_PAIR_CONFIRM,l)
if h then if ba then ba.master_addr=a end;return true,"paired"end;return false,
"no confirm received within 10s (local trust DB still updated; check net link). ".. (i or"")end;return bf