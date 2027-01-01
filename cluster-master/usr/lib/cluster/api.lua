
local ag,ah,Z,_,ai,aa,R,aj,ak,ab,al,W="cancelled","draining","missing_argument: domain_id","missing_argument: job_id","no_such_domain","no_such_job","number","offline","pairing_unsupported","pending","running","string"local T=require("computer")local M={}local L,V,S,N;local X=false;local function Y()
return
package.loaded["cluster.net"]or require("cluster.net")end
function M.bind(a,b,c,d)L=a;V=b;S=c;N=d;X=true end;function M.unbind()L,V,S,N=nil,nil,nil,nil;X=false end
local function O()if not X then
error("cluster daemon is not running (clusterd not started)",2)end end;local am=100;local an=32
local function U(a)if type(a)==W then return#a+24 end;if type(a)~="table"then
return 16 end;local b=56;for c,d in pairs(a)do b=b+U(d)+
(type(c)==W and 32 or 0)end;return b end
local function ao(a)local c,b=0,0
for e,d in pairs(L._data.jobs)do
if d.state==ab or d.state==al then c=c+1
for e,f in pairs(
d.assignments or{})do if f.state==ab then b=b+U(f.tasks_inline)+
U(f.inputs_inline)end end end end
if c>=am then return nil,
("queue_full: %d jobs are waiting or running; let some of them end"):format(c)end
if
b>1024 and not V.hasAnyActiveCapacity(L._data.managers)then
local e,d=pcall(function()return T.totalMemory()end)
if e and tonumber(d)and
b+U(a.tasks)+U(a.inputs)>d/an then
return nil, ("queue_full: %d KB of work is waiting already, and every worker is busy"):format(
b//1024)end end;return true end;local ap={compute_bound=true,io_bound=true,mixed=true}
local aq={safe=true,once=true,none=true}local ar={inline=true,public=true}
local function as(a)if type(a)~="table"then
return false,"invalid_spec: not a table"end
if
a.tasks~=nil and type(a.tasks)~="table"then return false,"invalid_tasks: not a table"end;if a.compute_profile and not ap[a.compute_profile]then
return false,
"invalid_compute_profile: "..tostring(a.compute_profile)end
if a.retry_policy and not
aq[a.retry_policy]then return false,
"invalid_retry_policy: "..tostring(a.retry_policy)end
if a.result_sink and not ar[a.result_sink]then return false,"invalid_result_sink: "..
tostring(a.result_sink)end;if a.inputs_ref~=nil then
return false,"invalid_spec: inputs_ref is the Master's to set; give the job its inputs"end;if a.priority~=nil then
local b=tonumber(a.priority)
if not b or b<0 or b>9 then return false,"invalid_priority: must be 0..9"end end
if
a.timeout~=nil then local b=a.timeout
if
type(b)~=R or not(b>=0 and b<math.huge)then return false,"invalid_timeout: must be a number of seconds; 0 is no limit"end end
if a.deadline~=nil and a.deadline~=0 then return false,
"invalid_spec: deadline is no more; timeout = <seconds> says how long each try may take"end;return true end;function M.now()return T.uptime()end
local function ac()
local c,b=pcall(require,"cluster.store_client")
if
c and type(b)=="table"and b.isPool and b.isPool()then local e={}
for g,f in pairs(L._data.managers or{})do local h=f.storage and
tonumber(f.storage.external_capacity)if h then e[g]=h end end;local d={}
for g,f in ipairs(b.members())do d[#d+1]={address=f,free_bytes=e[f]}end;return{kind="pool",configured=true,members=d}end;local a=L._data.storage_node;if not a then return nil end;return
{kind="node",configured=true,address=a.address,used_bytes=a.used,capacity_bytes=a.capacity,last_seen=a.last_seen}end
function M.status()O()
local a={managers={active=0,degraded=0,draining=0,offline=0},jobs={pending=0,running=0,done=0,failed=0,cancelled=0},storage=nil,host_thread_budget=N and N.getConfig and
(N.getConfig().host_thread_budget)or nil,compute_bound_in_flight=L.computeBoundInFlight(),uptime=T.uptime()}
for c,b in pairs(L._data.managers)do local d=b.state or aj;a.managers[d]=
(a.managers[d]or 0)+1 end;for c,b in pairs(L._data.jobs)do local d=b.state or ab;a.jobs[d]=
(a.jobs[d]or 0)+1 end
a.storage=ac()return a end;function M.listManagers(a)O()return L.listManagers(a)end;function M.getManager(a)
O()if not a then return nil,Z end
return L.getManagerByDomainId(tonumber(a))end;function M.listJobs(a)O()
return L.listJobs(a)end
function M.getJob(a)O()if not a then return nil,_ end
local c=L.getJob(tonumber(a))if not c then return nil,aa end;local d={}for e,f in pairs(c)do d[e]=f end;local b={}for f,e in pairs(
c.assignments or{})do b[#b+1]=e end
table.sort(b,function(e,f)return
(
e.assignment_id or 0)< (f.assignment_id or 0)end)d.assignments_list=b;return d end
function M.resultText(a,b)O()local d=L.getJob(tonumber(a))
if not d then return nil,aa end;local e=d.assignments[tonumber(b)]if not e then
return nil,"no_such_assignment"end;local c=e.result or{}
if not c.output_ref then return nil,
"wrong_state: its result is not on Public storage"end;local f=c.output_ref:gsub("^public://","")return
require("cluster.store_client").get(f,c.output_parts,c.output_addrs)end;function M.storageStatus()O()return ac()end;function M.recentEvents(a)O()return
L.recentEvents(a or 20)end
local function ad(a)
local b=L.withLock(L.reserveJobId)local d,c,e=pcall(S.planAssignments,b,a)if not d then return nil,
"submit_failed: "..tostring(c)end
if not c then return nil,e end
L.withLock(function()L.createJob(a,b)S.addPlanned(b,c,L)end)return b end
function M.submit(a)O()local d,e=as(a)if not d then return nil,e end;if not
V.hasAnyWorkers(L._data.managers)then
return nil,"no_eligible_manager: no Manager is up, or none has workers"end;local f,g=ao(a)if not f then return
nil,g end;local c=S.refusal(a)if c then return nil,c end
local h,b=pcall(require,"users")
if h and b and not a.submitted_by then
local i=b.currentSession and b.currentSession()if i and i.user then a.submitted_by=i.user end end;return ad(a)end
function M.cancelJob(a)O()a=tonumber(a)if not a then return false,_ end
local b=L.getJob(a)if not b then return false,aa end
if
b.state=="done"or b.state=="failed"or b.state==ag then return false,
"wrong_state: job already terminal, "..tostring(b.state)end;local c=Y()
L.withLock(function()
for e,d in pairs(b.assignments)do if d.state==al and d.assigned_to then
pcall(c.sendCancel,d.assigned_to,e,d.attempts)end;if
d.state==ab or d.state==al then
L.setAssignmentState(a,e,ag,{completed_at=T.uptime()})end end;pcall(S.releaseStored,a,b)L.setJobState(a,ag)
L.dropJobSpec(a)end)return true end
function M.forgetJob(a)O()a=tonumber(a)if not a then return false,_ end;local b,c;L.withLock(function()
b,c=L.forgetJob(a)end)return b,c end
function M.retryJob(a)O()a=tonumber(a)if not a then return nil,_ end;local b=L.getJob(a)if not b then return
nil,aa end;if b.state~="failed"then
return nil,"wrong_state: only failed jobs can be retried (state="..
tostring(b.state)..")"end
local d,e=L.jobSpec(a)if not d then return nil,e end;local c={}for f,g in pairs(d)do c[f]=g end;c.submitted_by=
c.submitted_by or b.submitted_by;return ad(c)end
function M.drainManager(a)O()a=tonumber(a)if not a then return false,Z end
local b=L.getManagerByDomainId(a)if not b then return false,ai end;if b.state==aj then
return false,"wrong_state: already offline"end;local c=Y()
pcall(c.sendDrain,b.address)L.setManagerState(b.address,ah)return true end
function M.undrainManager(a)O()a=tonumber(a)if not a then return false,Z end
local b=L.getManagerByDomainId(a)if not b then return false,ai end;if b.state~=ah then
return false,"wrong_state: manager is not draining (state="..
tostring(b.state)..")"end;local c=Y()
pcall(c.sendUndrain,b.address)L.noteUndrain(b.address)
L.setManagerState(b.address,"active")return true end
function M.forgetManager(a)O()a=tonumber(a)if not a then return false,Z end
local b=L.getManagerByDomainId(a)if not b then return false,ai end;local c=b.state==ah and
L.runningOn(b.address)==0
if b.state~=aj and not c then return false,

"wrong_state: refusing to forget online manager (state="..tostring(b.state).."); drain first, and wait for its work to finish"end
L.withLock(function()S.onManagerOffline(a,L)
L.forgetManager(b.address)end)return true end
local at={host_thread_budget={type=R,restart_required=false},heartbeat_interval={type=R,restart_required=true},heartbeat_degraded_after={type=R,restart_required=false},heartbeat_offline_after={type=R,restart_required=false},scheduler_tick_interval={type=R,restart_required=true},status_snapshot_interval={type=R,restart_required=true},heartbeat_sweep_interval={type=R,restart_required=true},storage_node_address={type=W,restart_required=false}}
function M.startPairing()O()
if not N or not N.startPairing then return nil,ak end;local a,b=N.startPairing()
return{code=a,expires_in=b-T.uptime()}end
function M.closePairing()O()
if not N or not N.closePairing then return false,ak end;N.closePairing()return true end
function M.pairingInfo()O()
if not N or not N.pairingInfo then return nil,ak end;return N.pairingInfo()end
function M.getConfig()O()
local b=N and N.getConfig and N.getConfig()or{}local a={}for c,d in pairs(b)do a[c]=d end;return a end
function M.setConfig(b,a)O()local c=at[b]if not c then return false,
"invalid_key: unknown or read-only, "..tostring(b)end
if
c.type==R then local e=tonumber(a)
if not e then return false,"invalid_value: must be numeric"end;a=e elseif c.type==W then
if type(a)~=W then return false,"invalid_value: must be a string"end end;local d=N and N.getConfig and N.getConfig()
if d then d[b]=a end;return true,{restart_required=c.restart_required}end;local P,Q=2,3;local ae={[0]="GUEST",[1]="USER",[2]="ADMIN",[3]="ROOT"}
local au={now=P,status=P,listManagers=P,getManager=P,listJobs=P,getJob=P,storageStatus=P,recentEvents=P,getConfig=P,resultText=P,submit=Q,cancelJob=Q,retryJob=Q,drainManager=Q,undrainManager=Q,forgetManager=Q,startPairing=Q,closePairing=Q,pairingInfo=Q,setConfig=Q}
local function af(b,a)local c=au[a]
if not c then return false,"unknown call: "..tostring(a)end;local d=b.tier or 0
if d<c then return false,
string.format("permission denied (need %s, have %s)",ae[c],ae[d]or tostring(d))end;return true end
function M.endpoint(b,a,...)
if a=="may"then local e,f=af(b,(...))if e and(...)=="submit"then
local h,g=pcall(require,"kernel.hal")
if h and type(g)=="table"and g.reclaim then pcall(g.reclaim)end end;return e,f end;local c,d=af(b,a)if not c then return false,d end
if a=="submit"and
type((...))=="table"then(...).submitted_by=b.user end;return true,M[a](...)end;return M