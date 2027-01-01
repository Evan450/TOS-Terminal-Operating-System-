
local ae,Z,_,af,N,ag="(.+)/[^/]+$","no_such_job","number","pending","running","unknown_manager"
local function T(...)for a=1,select("#",...)do local c,b=pcall(require,(select(a,...)))if
c and b then return b end end end;local R=require("kernel.serialize")
local J=T("kernel.fs","filesystem")local K=require("computer")local ah=T("kernel.event","event")
local L
do local a=T("kernel.log","log")if a and a.info then L=a else
L={info=function()end,warn=function()end,error=function()end}end end;local O="cluster.state"local I={}
I.CLEAR=setmetatable({},{__tostring=function()return"<clear>"end})
local function ai()
return
{managers={},domain_id_counter=1,storage_node=nil,shared_store={},jobs={},finished_counter=0,job_id_counter=1,assignment_id_counter=1,_runtime={compute_bound_in_flight=0,events={},events_head=1,events_size=0,EVENTS_MAX=128,lock_held=false}}end;I._data=ai()
function I.withLock(a,...)local b=I._data._runtime;local c=0
while b.lock_held do
local i,j=pcall(ah.pull,0.05)
if not i then local k=K.uptime()+0.05;while K.uptime()<k do end end;c=c+1;if c>200 then
error("cluster.state: lock wait timed out (held by stuck caller)",2)end end;b.lock_held=true;local e={...}
local f,d,g,h=pcall(function()return a(table.unpack(e))end)b.lock_held=false;if not f then error(d,2)end;return d,g,h end;local P;local Q;function I.init(a)P,Q=a,nil end
local function aa(a,b)local c,d=a..".damaged",1;while J.exists(c)do d=d+1;c=
a..".damaged"..d end
local e,f=pcall(J.rename,a,c)
if e and f then
L.error(O,b.."; kept it as "..c.." and starting empty")else Q=b
L.error(O,b.."; it could not be moved out of the way, so nothing will be saved")end end;function I.blocked()return Q end
local function aj(a)
if type(a)~="table"then return false,"root not a table"end
if type(a.managers)~="table"then return false,"managers not a table"end
if type(a.jobs)~="table"then return false,"jobs not a table"end;if type(a.domain_id_counter)~=_ then
return false,"domain_id_counter not a number"end
if
type(a.job_id_counter)~=_ then return false,"job_id_counter not a number"end;if type(a.assignment_id_counter)~=_ then
return false,"assignment_id_counter not a number"end
if a.saved_at~=nil and
type(a.saved_at)~=_ then return false,"saved_at not a number"end
if
a.storage_node~=nil and type(a.storage_node)~="table"then return false,"storage_node not a table"end
if
a.shared_store~=nil and type(a.shared_store)~="table"then return false,"shared_store not a table"end;return true end;local S={done=true,failed=true,cancelled=true}
local function ab(a)
for c,b in
pairs(
type(a.assignments)=="table"and a.assignments or{})do
if type(b.tasks_inline)=="table"then b.task_count=#b.tasks_inline end;b.tasks_inline,b.inputs_inline=nil,nil end end
function I.load(a)a=a or P;if not a then return false,"no_state_path"end
if

J.exists and J.rename and not J.exists(a)and J.exists(a..".tmp")then pcall(J.rename,a..".tmp",a)end
if not J.exists or not J.exists(a)then
L.info(O,"no persisted state at "..
a.."; starting fresh")return true,"cold_start"end;local c
if J.readFile then local l;c,l=J.readFile(a)if not c then
Q="read_failed: "..tostring(l)
L.error(O,"cannot read "..a..": "..tostring(l))return false,Q end else
local l,n=J.open(a,"r")
if not l then
L.error(O,"open failed: "..tostring(n))return false,"read_failed: "..tostring(n)end;local o={}local m=0;while true do local p=l:read(4096)if not p or p==""then break end;m=m+1
o[m]=p end;l:close()
c=table.concat(o)end;if not c or c==""then
L.warn(O,"state file empty; starting fresh")return true,"cold_start"end
local b,d=R.decode(c,{maxBytes=#c})c=nil
if not b then d="decode_failed: "..tostring(d)if
d:find("not enough memory",1,true)then Q=d
L.error(O,"no memory to load "..a..": "..d)else
aa(a,a.." cannot be read ("..d..")")end
return false,d end;local i,e=aj(b)if not i then e="bad_state_shape: "..e
aa(a,a.." is damaged ("..e..")")return false,e end
I._data.managers=b.managers;I._data.jobs=b.jobs;I._data.domain_id_counter=b.domain_id_counter
I._data.job_id_counter=b.job_id_counter;I._data.assignment_id_counter=b.assignment_id_counter
I._data.storage_node=b.storage_node;I._data.shared_store=b.shared_store or{}I._data.finished_counter=
tonumber(b.finished_counter)or 0;local j=b.saved_at and
K.uptime()-b.saved_at or 0;local function f(l)return tonumber(l)and
l+j or l end;local g=0
for m,l in
pairs(I._data.jobs)do
l.submitted_at,l.completed_at=f(l.submitted_at),f(l.completed_at)if S[l.state]then ab(l)end
for m,n in pairs(
type(l.assignments)=="table"and l.assignments or{})do
n.completed_at=f(n.completed_at)
n.dispatched_at=n.state==N and K.uptime()or f(n.dispatched_at)n.refused,n.missing=nil,nil;if
n.state==N and l.compute_profile=="compute_bound"then g=g+1 end end end;I._data._runtime.compute_bound_in_flight=g;I.pruneJobs()
local k=K.uptime()local h=0
for m,l in pairs(I._data.managers)do l.last_heartbeat=k;l.busy=nil;h=h+1 end
L.info(O,"loaded state: "..
tostring(h).." manager entries, "..tostring(b.job_id_counter-1)..
" historical jobs")return true,"loaded"end;local function U(a)return
R.compact and("return "..R.compact(a))or R.encode(a)end
function I.save(a)
a=a or P;if not a then return false,"no_state_path"end
if Q and a==P then return false,Q end;local c={}
for h,i in pairs(I._data)do if h~="_runtime"then c[h]=i end end;c.saved_at=K.uptime()local d=U(c)local b=a..".tmp"local e=a:match(ae)if e and
J.exists and not J.exists(e)then if J.makeDirectory then
J.makeDirectory(e)end end;local f,g
if
J.writeFile then f,g=J.writeFile(b,d)else local i;i,g=J.open(b,"w")if i then i:write(d)
i:close()f=true end end;if not f then if J.remove then pcall(J.remove,b)end;return false,
"write_failed: "..tostring(g)end
if J.exists and
J.exists(a)and J.remove then pcall(J.remove,a)end
if J.rename then local i,h=J.rename(b,a)
if not i then
L.error(O,"rename failed: "..tostring(h))return false,"rename_failed: "..tostring(h)end else if J.writeFile then J.writeFile(a,d)end;if J.remove then
pcall(J.remove,b)end end;return true end
local function V(a,...)local d,b,c=pcall(a,...)if not d then b,c=false,b end
if b or not
tostring(c):find("not enough memory",1,true)then return b,c end;local f,e=pcall(require,"kernel.hal")
if not
(f and type(e)=="table"and
e.reclaim and pcall(e.reclaim))then return b,c end;d,b,c=pcall(a,...)if not d then b,c=false,b end;return b,c end;local W=false
local function M()if not P then return end;local a,b=V(I.save,P)
if not a and not W then L.warn(O,"save deferred: "..
tostring(b))end;W=not a end;function I.flush()if W then M()end end
function I.registerManager(b,a)local e=K.uptime()
local c=I._data.managers[b]local d
if c then d=c.domain_id else d=I._data.domain_id_counter;I._data.domain_id_counter=
I._data.domain_id_counter+1 end
I._data.managers[b]={hostname=a.hostname,domain_id=d,profile=a.profile,worker_count=a.worker_count,storage=a.storage or{external_type="none",external_capacity=0},master_path=
a.master_path or"direct",relay_peer=a.relay_peer,has_console=a.has_console,compute_capable=a.compute_capable,cluster_protocol=a.cluster_protocol,software_version=a.software_version,reads_parts=a.reads_parts==true,state="active",last_heartbeat=e,last_snapshot=
nil,registered_at=c and c.registered_at or e}M()
I.pushEvent(c and"manager_reregistered"or"manager_registered",{domain_id=d,hostname=a.hostname})return d end
function I.updateManagerHeartbeat(b,a)local c=I._data.managers[b]
if not c then return false,ag end;c.last_snapshot=a;c.last_heartbeat=K.uptime()
if a then local d=0;for f,e in
pairs(I._data.jobs)do
if e.state==N then for f,g in pairs(e.assignments)do
if g.state==N and g.assigned_to==b then d=d+1 end end end end;c.busy=math.max(
tonumber(a.workers_busy)or 0,d)end
if a and a.external_type then if not c.storage then
c.storage={external_type="none",external_capacity=0}end
if
c.storage.external_type~=a.external_type then c.storage.external_type=a.external_type
I.pushEvent("manager_storage_change",{domain_id=c.domain_id,external_type=a.external_type})M()end end
if a and a.reads_parts==true then c.reads_parts=true end
if a and tonumber(a.external_capacity)then if not c.storage then
c.storage={external_type="none",external_capacity=0}end
c.storage.external_capacity=tonumber(a.external_capacity)end;return true end;local ak={active=true,degraded=true,draining=true,offline=true}
function I.noteUndrain(a)
local b=I._data._runtime;b.undrained=b.undrained or{}b.undrained[a]=K.uptime()end
function I.recentlyUndrained(a,b)
local c=I._data._runtime.undrained and I._data._runtime.undrained[a]return c~=nil and(K.uptime()-c)<=b end
function I.runningOn(a)local b=0;for d,c in pairs(I._data.jobs)do
for d,e in pairs(c.assignments)do if e.state==N and
e.assigned_to==a then b=b+1 end end end;return b end
function I.setManagerState(b,a)
if not ak[a]then return false,"invalid_state: "..tostring(a)end;local c=I._data.managers[b]if not c then return false,ag end;if
c.state==a then return true end;local d=c.state;c.state=a
I.pushEvent("manager_state_change",{domain_id=c.domain_id,from=d,to=a})M()return true end
function I.forgetManager(a)local b=I._data.managers[a]if not b then return false,ag end;I._data.managers[a]=
nil
I.pushEvent("manager_forgotten",{domain_id=b.domain_id,hostname=b.hostname})M()return true end
function I.listManagers(a)local b={}for d,c in pairs(I._data.managers)do
if(not a)or a(c)then local e={}for f,g in pairs(c)do
e[f]=g end;e.address=d;b[#b+1]=e end end
table.sort(b,function(c,d)
return(
c.domain_id or 0)< (d.domain_id or 0)end)return b end;function I.getManager(a)return I._data.managers[a]end
function I.getManagerByDomainId(a)for c,b in
pairs(I._data.managers)do
if b.domain_id==a then local d={}for e,f in pairs(b)do d[e]=f end;d.address=c;return d end end;return nil end;local al={tasks=true,inputs=true}local function X(a)local b=P and P:match(ae)
return b and
(b.."/specs/"..
tostring(math.floor(a))..".dat")or nil end
local function Y()
local a=I._data._runtime;a.specs=a.specs or{}return a.specs end
local function am(a,b)local d=X(a)local e,c=false,false
if d and J.writeFile then c=true
local f,g=V(function()return U(b)end)
if type(f)=="string"then local h=d:match(ae)
if J.exists and J.makeDirectory and not
J.exists(h)then pcall(J.makeDirectory,h)end;local i,j=V(J.writeFile,d,f)e=i and true or false;if not e then
c=tostring(j)end else c="could not serialize: "..tostring(g)end end
if not e then Y()[a]=b;if c then
L.warn(O,"job "..
tostring(a)..": spec kept in memory only ("..tostring(c)..
"); a retry after a restart will not have it")end end end
function I.jobSpec(a)local b=I._data.jobs[a]if not b then return nil,Z end;local d=Y()[a]if d then
return d end;if b.spec and b.spec.tasks then return b.spec end
local c=X(a)
if c and J.exists and J.readFile and J.exists(c)then
local g,e=pcall(J.readFile,c)local f=g and e and R.decode(e)
if type(f)=="table"then return f end;return nil,"decode_failed: spec of job "..tostring(a)end;return nil,
"spec_unavailable: job "..tostring(a).." has no spec on record"end
function I.dropJobSpec(a)Y()[a]=nil;local b=I._data.jobs[a]if b and b.spec then b.spec.tasks,b.spec.inputs=
nil,nil end;local c=X(a)
if c and J.exists and
J.remove and J.exists(c)then pcall(J.remove,c)end end
function I.reserveJobId()local a=I._data.job_id_counter;I._data.job_id_counter=a+1;return a end
function I.createJob(a,b)local c=tonumber(b)if not c then c=I.reserveJobId()end
local d={}for e,f in pairs(a)do if not al[e]then d[e]=f end end;am(c,a)
I._data.jobs[c]={job_id=c,submitted_by=
a.submitted_by or"?",submitted_at=K.uptime(),state=af,compute_profile=a.compute_profile or"mixed",retry_policy=a.retry_policy or"safe",timeout=(
a.timeout or 0)>0 and a.timeout or nil,storage_preference=a.storage_preference,result_sink=
a.result_sink or"inline",assignments={},spec=d}M()
I.pushEvent("job_submitted",{job_id=c,by=a.submitted_by})return c end
function I.addAssignments(a,b)local d=I._data.jobs[a]if not d then
return nil,"no_such_job: "..tostring(a)end;local c={}
for f,e in ipairs(b or{})do
local g=I._data.assignment_id_counter;I._data.assignment_id_counter=g+1;e.assignment_id=g;e.job_id=a
e.state=e.state or af;e.attempts=e.attempts or 0;d.assignments[g]=e;c[#c+1]=g end;M()return c end
function I.addAssignment(b,a)local d=I._data.jobs[b]if not d then
return nil,"no_such_job: "..tostring(b)end;local c=I._data.assignment_id_counter;I._data.assignment_id_counter=
I._data.assignment_id_counter+1;a.assignment_id=c;a.job_id=b;a.state=
a.state or af;a.attempts=a.attempts or 0
d.assignments[c]=a;M()return c end
function I.setAssignmentState(c,d,a,b)local g=I._data.jobs[c]if not g then return false,Z end
local e=g.assignments[d]if not e then return false,"no_such_assignment"end
local f,i=e.state,e.assigned_to;e.state=a;if b then
for j,k in pairs(b)do if k==I.CLEAR then e[j]=nil else e[j]=k end end end;local h=a==N and f~=N and 1 or
f==N and a~=N and-1
if h then
local j=I._data.managers[h==1 and
e.assigned_to or i or""]local k=j and j.last_snapshot;if k then
j.busy=math.max(0,(
j.busy or tonumber(k.workers_busy)or 0)+h)end end
if g.compute_profile=="compute_bound"then
if f~=N and a==N then I._data._runtime.compute_bound_in_flight=
I._data._runtime.compute_bound_in_flight+1 elseif
f==N and a~=N then
I._data._runtime.compute_bound_in_flight=math.max(0,I._data._runtime.compute_bound_in_flight-1)end end;M()return true end;local an,ac=100,128*1024
local function ao()
local b,a=pcall(function()return K.totalMemory()end)return
b and tonumber(a)and math.min(ac,a//48)or ac end
local function ad(a)I.dropJobSpec(a)if I.onForget then
pcall(I.onForget,a,I._data.jobs[a])end;I._data.jobs[a]=nil
local b=I._data._runtime.sizes;if b then b[a]=nil end end
function I.forgetJob(a)local b=I._data.jobs[a]if not b then return false,Z end;if
not S[b.state]then
return false,"wrong_state: job is "..tostring(b.state)end;ad(a)M()return true end
function I.pruneJobs()local b={}
for g,f in pairs(I._data.jobs)do if S[f.state]then
b[#b+1]={id=g,no=f.finished_no or 0}end end
table.sort(b,function(f,g)if f.no~=g.no then return f.no>g.no end;return f.id>g.id end)local a=I._data._runtime;a.sizes=a.sizes or{}local c,d,e=0,0,ao()
for g,f in ipairs(b)do
if not
a.sizes[f.id]then local h,i=pcall(U,I._data.jobs[f.id])a.sizes[f.id]=
h and#i or 1024 end;c=c+a.sizes[f.id]if g>1 and(g>an or c>e)then ad(f.id)
d=d+1 end end;return d end
function I.setJobState(a,b)local c=I._data.jobs[a]if not c then return false,Z end;c.state=b
if
S[b]then ab(c)c.completed_at=K.uptime()I._data.finished_counter=
(I._data.finished_counter or 0)+1
c.finished_no=I._data.finished_counter
if I._data._runtime.sizes then I._data._runtime.sizes[a]=nil end;I.pruneJobs()end;M()I.pushEvent("job_state_change",{job_id=a,to=b})return
true end
function I.listJobs(a)local b={}
for d,c in pairs(I._data.jobs)do
if(not a)or a(c)then local e,f=0,0
for d,g in
pairs(c.assignments)do f=f+1;if g.state=="completed"then e=e+1 end end
b[#b+1]={job_id=c.job_id,state=c.state,submitted_by=c.submitted_by,submitted_at=c.submitted_at,compute_profile=c.compute_profile,assignments=e.."/"..f}end end
table.sort(b,function(c,d)
return(c.job_id or 0)< (d.job_id or 0)end)return b end;function I.getJob(a)return I._data.jobs[a]end;function I.setStorageNode(a)
I._data.storage_node=a;M()
I.pushEvent("storage_configured",{address=a and a.address})end;function I.sharedRecord(a)
local b=I._data.shared_store;return b and b[a]or nil end;function I.setSharedRecord(a,b)I._data.shared_store=
I._data.shared_store or{}
I._data.shared_store[a]=b;M()end;function I.sharedRecords()return
I._data.shared_store or{}end
function I.updateStorageUsage(a)if not
I._data.storage_node then return end
I._data.storage_node.used=a;I._data.storage_node.last_seen=K.uptime()end
function I.pushEvent(a,b)local c=I._data._runtime
c.events[c.events_head]={time=K.uptime(),kind=a,detail=b}
c.events_head=(c.events_head%c.EVENTS_MAX)+1
if c.events_size<c.EVENTS_MAX then c.events_size=c.events_size+1 end end
function I.recentEvents(a)local c=I._data._runtime
a=math.min(a or 20,c.events_size)local d={}local b=c.events_head-1;if b<1 then b=c.EVENTS_MAX end
for e=1,a do
local f=c.events[b]if f then d[#d+1]=f end;b=b-1;if b<1 then b=c.EVENTS_MAX end end;return d end
function I.incrementComputeBoundInFlight(a)
I._data._runtime.compute_bound_in_flight=
I._data._runtime.compute_bound_in_flight+ (a or 1)if I._data._runtime.compute_bound_in_flight<0 then
I._data._runtime.compute_bound_in_flight=0 end end
function I.computeBoundInFlight()return I._data._runtime.compute_bound_in_flight end;return I