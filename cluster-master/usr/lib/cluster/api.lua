
local W,X,R,Y,Z,_,L,aa,ab,ac="cancelled","draining","missing_argument: domain_id","missing_argument: job_id","no_such_domain","no_such_job","number","offline","pairing_unsupported","string"local N=require("computer")local G={}local F,O,M,H;local P=false;local function Q()
return
package.loaded["cluster.net"]or require("cluster.net")end
function G.bind(a,b,c,d)F=a;O=b;M=c;H=d;P=true end;function G.unbind()F,O,M,H=nil,nil,nil,nil;P=false end
local function I()if not P then
error("cluster daemon is not running (clusterd not started)",2)end end;local ad={compute_bound=true,io_bound=true,mixed=true}
local ae={safe=true,once=true,none=true}local af={inline=true,public=true}
local function ag(a)if type(a)~="table"then
return false,"invalid_spec: not a table"end
if
a.tasks~=nil and type(a.tasks)~="table"then return false,"invalid_tasks: not a table"end;if a.compute_profile and not ad[a.compute_profile]then
return false,
"invalid_compute_profile: "..tostring(a.compute_profile)end
if a.retry_policy and not
ae[a.retry_policy]then return false,
"invalid_retry_policy: "..tostring(a.retry_policy)end
if a.result_sink and not af[a.result_sink]then return false,"invalid_result_sink: "..
tostring(a.result_sink)end
if a.priority~=nil then local b=tonumber(a.priority)if not b or b<0 or b>9 then return false,
"invalid_priority: must be 0..9"end end;return true end;function G.now()return N.uptime()end
local function S()
local c,b=pcall(require,"cluster.store_client")
if
c and type(b)=="table"and b.isPool and b.isPool()then local e={}
for g,f in pairs(F._data.managers or{})do local h=f.storage and
tonumber(f.storage.external_capacity)if h then e[g]=h end end;local d={}
for g,f in ipairs(b.members())do d[#d+1]={address=f,free_bytes=e[f]}end;return{kind="pool",configured=true,members=d}end;local a=F._data.storage_node;if not a then return nil end;return
{kind="node",configured=true,address=a.address,used_bytes=a.used,capacity_bytes=a.capacity,last_seen=a.last_seen}end
function G.status()I()
local a={managers={active=0,degraded=0,draining=0,offline=0},jobs={pending=0,running=0,done=0,failed=0,cancelled=0},storage=nil,host_thread_budget=H and H.getConfig and
(H.getConfig().host_thread_budget)or nil,compute_bound_in_flight=F.computeBoundInFlight(),uptime=N.uptime()}
for c,b in pairs(F._data.managers)do local d=b.state or aa;a.managers[d]=
(a.managers[d]or 0)+1 end;for c,b in pairs(F._data.jobs)do local d=b.state or"pending"a.jobs[d]=
(a.jobs[d]or 0)+1 end
a.storage=S()return a end;function G.listManagers(a)I()return F.listManagers(a)end;function G.getManager(a)
I()if not a then return nil,R end
return F.getManagerByDomainId(tonumber(a))end;function G.listJobs(a)I()
return F.listJobs(a)end
function G.getJob(a)I()if not a then return nil,Y end
local c=F.getJob(tonumber(a))if not c then return nil,_ end;local d={}for e,f in pairs(c)do d[e]=f end;local b={}for f,e in pairs(
c.assignments or{})do b[#b+1]=e end
table.sort(b,function(e,f)return
(
e.assignment_id or 0)< (f.assignment_id or 0)end)d.assignments_list=b;return d end;function G.storageStatus()I()return S()end;function G.recentEvents(a)I()
return F.recentEvents(a or 20)end
local function T(a)local b=F.withLock(F.reserveJobId)
local d,c=pcall(M.planAssignments,b,a)
if not d then return nil,"submit_failed: "..tostring(c)end
F.withLock(function()F.createJob(a,b)M.addPlanned(b,c,F)end)return b end
function G.submit(a)I()local d,e=ag(a)if not d then return nil,e end;if not
O.hasAnyActiveCapacity(F._data.managers)then
return nil,"no_eligible_manager: no active managers with free workers"end
local c,f,g=M.oversizedTask(a)
if c then return nil,
string.format("task_too_large: task %d is %d bytes; the most one can be is %d",c,f,g)end;local h,b=pcall(require,"users")
if h and b and not a.submitted_by then local i=
b.currentSession and b.currentSession()if i and i.user then
a.submitted_by=i.user end end;return T(a)end
function G.cancelJob(a)I()a=tonumber(a)if not a then return false,Y end
local b=F.getJob(a)if not b then return false,_ end
if
b.state=="done"or b.state=="failed"or b.state==W then return false,
"wrong_state: job already terminal, "..tostring(b.state)end;local c=Q()
F.withLock(function()
for e,d in pairs(b.assignments)do if d.state=="running"and d.assigned_to then
pcall(c.sendCancel,d.assigned_to,e)end;if d.state=="pending"or
d.state=="running"then
F.setAssignmentState(a,e,W,{completed_at=N.uptime()})end end;F.setJobState(a,W)F.dropJobSpec(a)end)return true end
function G.retryJob(a)I()a=tonumber(a)if not a then return nil,Y end;local b=F.getJob(a)if not b then return
nil,_ end;if b.state~="failed"then
return nil,"wrong_state: only failed jobs can be retried (state="..
tostring(b.state)..")"end
local d,e=F.jobSpec(a)if not d then return nil,e end;local c={}for f,g in pairs(d)do c[f]=g end;c.submitted_by=
c.submitted_by or b.submitted_by;return T(c)end
function G.drainManager(a)I()a=tonumber(a)if not a then return false,R end
local b=F.getManagerByDomainId(a)if not b then return false,Z end;if b.state==aa then
return false,"wrong_state: already offline"end;local c=Q()
pcall(c.sendDrain,b.address)F.setManagerState(b.address,X)return true end
function G.undrainManager(a)I()a=tonumber(a)if not a then return false,R end
local b=F.getManagerByDomainId(a)if not b then return false,Z end;if b.state~=X then
return false,"wrong_state: manager is not draining (state="..
tostring(b.state)..")"end;local c=Q()
pcall(c.sendUndrain,b.address)F.noteUndrain(b.address)
F.setManagerState(b.address,"active")return true end
function G.forgetManager(a)I()a=tonumber(a)if not a then return false,R end
local b=F.getManagerByDomainId(a)if not b then return false,Z end
local c=b.state==X and F.runningOn(b.address)==0
if b.state~=aa and not c then return false,
"wrong_state: refusing to forget online manager (state="..tostring(b.state)..
"); drain first, and wait for its work to finish"end
F.withLock(function()M.onManagerOffline(a,F)
F.forgetManager(b.address)end)return true end
local ah={host_thread_budget={type=L,restart_required=false},heartbeat_interval={type=L,restart_required=true},heartbeat_degraded_after={type=L,restart_required=false},heartbeat_offline_after={type=L,restart_required=false},scheduler_tick_interval={type=L,restart_required=true},status_snapshot_interval={type=L,restart_required=true},heartbeat_sweep_interval={type=L,restart_required=true},storage_node_address={type=ac,restart_required=false}}
function G.startPairing()I()
if not H or not H.startPairing then return nil,ab end;local a,b=H.startPairing()
return{code=a,expires_in=b-N.uptime()}end
function G.closePairing()I()
if not H or not H.closePairing then return false,ab end;H.closePairing()return true end
function G.pairingInfo()I()
if not H or not H.pairingInfo then return nil,ab end;return H.pairingInfo()end
function G.getConfig()I()
local b=H and H.getConfig and H.getConfig()or{}local a={}for c,d in pairs(b)do a[c]=d end;return a end
function G.setConfig(b,a)I()local c=ah[b]if not c then return false,
"invalid_key: unknown or read-only, "..tostring(b)end
if
c.type==L then local e=tonumber(a)
if not e then return false,"invalid_value: must be numeric"end;a=e elseif c.type==ac then
if type(a)~=ac then return false,"invalid_value: must be a string"end end;local d=H and H.getConfig and H.getConfig()
if d then d[b]=a end;return true,{restart_required=c.restart_required}end;local K,J=2,3;local U={[0]="GUEST",[1]="USER",[2]="ADMIN",[3]="ROOT"}
local ai={now=K,status=K,listManagers=K,getManager=K,listJobs=K,getJob=K,storageStatus=K,recentEvents=K,getConfig=K,submit=J,cancelJob=J,retryJob=J,drainManager=J,undrainManager=J,forgetManager=J,startPairing=J,closePairing=J,pairingInfo=J,setConfig=J}
local function V(b,a)local c=ai[a]
if not c then return false,"unknown call: "..tostring(a)end;local d=b.tier or 0
if d<c then return false,
string.format("permission denied (need %s, have %s)",U[c],U[d]or tostring(d))end;return true end
function G.endpoint(b,a,...)if a=="may"then return V(b,(...))end;local c,d=V(b,a)
if not c then return false,d end;if a=="submit"and type((...))=="table"then
(...).submitted_by=b.user end;return true,G[a](...)end;return G