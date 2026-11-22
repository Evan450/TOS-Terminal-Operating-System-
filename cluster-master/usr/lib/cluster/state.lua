
local L,M,N,O,G,P="(.+)/[^/]+$","no_such_job","number","pending","running","unknown_manager"
local function H(...)for a=1,select("#",...)do local c,b=pcall(require,(select(a,...)))if
c and b then return b end end end;local F=require("kernel.serialize")
local z=H("kernel.fs","filesystem")local C=require("computer")local Q=H("kernel.event","event")local A
do
local a=H("kernel.log","log")if a and a.info then A=a else
A={info=function()end,warn=function()end,error=function()end}end end;local D="cluster.state"local y={}
y.CLEAR=setmetatable({},{__tostring=function()return"<clear>"end})
local function R()
return
{managers={},domain_id_counter=1,storage_node=nil,shared_store={},jobs={},job_id_counter=1,assignment_id_counter=1,_runtime={compute_bound_in_flight=0,events={},events_head=1,events_size=0,EVENTS_MAX=128,lock_held=false}}end;y._data=R()
function y.withLock(a,...)local b=y._data._runtime;local c=0
while b.lock_held do
local i,j=pcall(Q.pull,0.05)
if not i then local k=C.uptime()+0.05;while C.uptime()<k do end end;c=c+1;if c>200 then
error("cluster.state: lock wait timed out (held by stuck caller)",2)end end;b.lock_held=true;local e={...}
local f,d,g,h=pcall(function()return a(table.unpack(e))end)b.lock_held=false;if not f then error(d,2)end;return d,g,h end;local E;function y.init(a)E=a end
local function S(a)
if type(a)~="table"then return false,"root not a table"end
if type(a.managers)~="table"then return false,"managers not a table"end
if type(a.jobs)~="table"then return false,"jobs not a table"end;if type(a.domain_id_counter)~=N then
return false,"domain_id_counter not a number"end
if
type(a.job_id_counter)~=N then return false,"job_id_counter not a number"end;if type(a.assignment_id_counter)~=N then
return false,"assignment_id_counter not a number"end;if a.storage_node~=nil and
type(a.storage_node)~="table"then
return false,"storage_node not a table"end;if a.shared_store~=nil and
type(a.shared_store)~="table"then
return false,"shared_store not a table"end;return true end
function y.load(a)a=a or E;if not a then return false,"no_state_path"end
if not z.exists or not
z.exists(a)then
A.info(D,"no persisted state at "..a.."; starting fresh")return true,"cold_start"end;local c
if z.readFile then c=z.readFile(a)else local i,k=z.open(a,"r")if not i then A.error(D,"open failed: "..
tostring(k))return false,
"read_failed: "..tostring(k)end
local l={}local j=0
while true do local m=i:read(4096)if not m or m==""then break end;j=j+1;l[j]=m end;i:close()c=table.concat(l)end;if not c or c==""then
A.warn(D,"state file empty; starting fresh")return true,"cold_start"end
local b,e=F.decode(c)
if not b then
A.error(D,"deserialize failed: "..tostring(e))return false,"decode_failed: "..tostring(e)end;local g,f=S(b)
if not g then
A.error(D,"bad state shape: "..f.."; REFUSING to overwrite in-memory state")return false,"bad_state_shape: "..f end;y._data.managers=b.managers;y._data.jobs=b.jobs
y._data.domain_id_counter=b.domain_id_counter;y._data.job_id_counter=b.job_id_counter
y._data.assignment_id_counter=b.assignment_id_counter;y._data.storage_node=b.storage_node
y._data.shared_store=b.shared_store or{}local h=C.uptime()local d=0
for j,i in pairs(y._data.managers)do i.last_heartbeat=h;d=d+1 end
A.info(D,"loaded state: "..
tostring(d).." manager entries, "..tostring(b.job_id_counter-1)..
" historical jobs")return true,"loaded"end
function y.save(a)a=a or E;if not a then return false,"no_state_path"end;local g={}for h,i in
pairs(y._data)do if h~="_runtime"then g[h]=i end end
local d=F.encode(g)local b=a..".tmp"local e=a:match(L)
if
e and z.exists and not z.exists(e)then if z.makeDirectory then z.makeDirectory(e)end end;local f,c
if z.writeFile then f,c=z.writeFile(b,d)else local i;i,c=z.open(b,"w")if i then
i:write(d)i:close()f=true end end
if not f then
A.error(D,"write tmp failed: "..tostring(c))return false,"write_failed: "..tostring(c)end
if z.exists and z.exists(a)and z.remove then pcall(z.remove,a)end
if z.rename then local i,h=z.rename(b,a)
if not i then
A.error(D,"rename failed: "..tostring(h))return false,"rename_failed: "..tostring(h)end else if z.writeFile then z.writeFile(a,d)end;if z.remove then
pcall(z.remove,b)end end;return true end;local I=false
local function B()if not E then return end;local a,b=pcall(y.save,E)
if not a and not I then A.warn(D,
"save deferred: "..tostring(b))end;I=not a end;function y.flush()if I then B()end end
function y.registerManager(b,a)local e=C.uptime()
local c=y._data.managers[b]local d
if c then d=c.domain_id else d=y._data.domain_id_counter;y._data.domain_id_counter=
y._data.domain_id_counter+1 end
y._data.managers[b]={hostname=a.hostname,domain_id=d,profile=a.profile,worker_count=a.worker_count,storage=a.storage or{external_type="none",external_capacity=0},master_path=
a.master_path or"direct",relay_peer=a.relay_peer,has_console=a.has_console,compute_capable=a.compute_capable,cluster_protocol=a.cluster_protocol,software_version=a.software_version,state="active",last_heartbeat=e,last_snapshot=nil,registered_at=
c and c.registered_at or e}B()
y.pushEvent(c and"manager_reregistered"or"manager_registered",{domain_id=d,hostname=a.hostname})return d end
function y.updateManagerHeartbeat(b,a)local c=y._data.managers[b]
if not c then return false,P end;c.last_snapshot=a;c.last_heartbeat=C.uptime()
if a and a.external_type then
if
not c.storage then c.storage={external_type="none",external_capacity=0}end
if c.storage.external_type~=a.external_type then
c.storage.external_type=a.external_type
y.pushEvent("manager_storage_change",{domain_id=c.domain_id,external_type=a.external_type})B()end end
if a and tonumber(a.external_capacity)then if not c.storage then
c.storage={external_type="none",external_capacity=0}end
c.storage.external_capacity=tonumber(a.external_capacity)end;return true end;local T={active=true,degraded=true,draining=true,offline=true}
function y.noteUndrain(a)
local b=y._data._runtime;b.undrained=b.undrained or{}b.undrained[a]=C.uptime()end
function y.recentlyUndrained(a,b)
local c=y._data._runtime.undrained and y._data._runtime.undrained[a]return c~=nil and(C.uptime()-c)<=b end
function y.runningOn(a)local b=0;for d,c in pairs(y._data.jobs)do
for d,e in pairs(c.assignments)do if e.state==G and
e.assigned_to==a then b=b+1 end end end;return b end
function y.setManagerState(b,a)
if not T[a]then return false,"invalid_state: "..tostring(a)end;local c=y._data.managers[b]if not c then return false,P end;if c.state==a then return
true end;local d=c.state;c.state=a
y.pushEvent("manager_state_change",{domain_id=c.domain_id,from=d,to=a})B()return true end
function y.forgetManager(a)local b=y._data.managers[a]if not b then return false,P end;y._data.managers[a]=
nil
y.pushEvent("manager_forgotten",{domain_id=b.domain_id,hostname=b.hostname})B()return true end
function y.listManagers(a)local b={}for d,c in pairs(y._data.managers)do
if(not a)or a(c)then local e={}for f,g in pairs(c)do
e[f]=g end;e.address=d;b[#b+1]=e end end
table.sort(b,function(c,d)
return(
c.domain_id or 0)< (d.domain_id or 0)end)return b end;function y.getManager(a)return y._data.managers[a]end
function y.getManagerByDomainId(a)for c,b in
pairs(y._data.managers)do
if b.domain_id==a then local d={}for e,f in pairs(b)do d[e]=f end;d.address=c;return d end end;return nil end;local U={tasks=true,inputs=true}local function J(a)local b=E and E:match(L)
return b and
(b.."/specs/"..
tostring(math.floor(a))..".dat")or nil end
local function K()
local a=y._data._runtime;a.specs=a.specs or{}return a.specs end
local function V(a,b)local d=J(a)local e,c=false,false
if d and z.writeFile then c=true
local g,f=pcall(function()
return F.compact and
("return "..F.compact(b))or F.encode(b)end)
if g and type(f)=="string"then local h=d:match(L)if
z.exists and z.makeDirectory and not z.exists(h)then
pcall(z.makeDirectory,h)end
local i,j,k=pcall(z.writeFile,d,f)e=i and j and true or false;if not e then
c=tostring(i and k or j)end else
c="could not serialize: "..tostring(f)end end
if not e then K()[a]=b;if c then
A.warn(D,"job "..
tostring(a)..": spec kept in memory only ("..tostring(c)..
"); a retry after a restart will not have it")end end end
function y.jobSpec(a)local b=y._data.jobs[a]if not b then return nil,M end;local d=K()[a]if d then
return d end;if b.spec and b.spec.tasks then return b.spec end
local c=J(a)
if c and z.exists and z.readFile and z.exists(c)then
local g,e=pcall(z.readFile,c)local f=g and e and F.decode(e)
if type(f)=="table"then return f end;return nil,"decode_failed: spec of job "..tostring(a)end;return nil,
"spec_unavailable: job "..tostring(a).." has no spec on record"end
function y.dropJobSpec(a)K()[a]=nil;local b=y._data.jobs[a]if b and b.spec then b.spec.tasks,b.spec.inputs=
nil,nil end;local c=J(a)
if c and z.exists and
z.remove and z.exists(c)then pcall(z.remove,c)end end
function y.reserveJobId()local a=y._data.job_id_counter;y._data.job_id_counter=a+1;return a end
function y.createJob(a,b)local c=tonumber(b)if not c then c=y.reserveJobId()end
local d={}for e,f in pairs(a)do if not U[e]then d[e]=f end end;V(c,a)
y._data.jobs[c]={job_id=c,submitted_by=
a.submitted_by or"?",submitted_at=C.uptime(),state=O,compute_profile=a.compute_profile or"mixed",retry_policy=a.retry_policy or"safe",storage_preference=a.storage_preference,result_sink=
a.result_sink or"inline",assignments={},spec=d}B()
y.pushEvent("job_submitted",{job_id=c,by=a.submitted_by})return c end
function y.addAssignments(a,b)local d=y._data.jobs[a]if not d then
return nil,"no_such_job: "..tostring(a)end;local c={}
for f,e in ipairs(b or{})do
local g=y._data.assignment_id_counter;y._data.assignment_id_counter=g+1;e.assignment_id=g;e.job_id=a
e.state=e.state or O;e.attempts=e.attempts or 0;d.assignments[g]=e;c[#c+1]=g end;B()return c end
function y.addAssignment(b,a)local d=y._data.jobs[b]if not d then
return nil,"no_such_job: "..tostring(b)end;local c=y._data.assignment_id_counter;y._data.assignment_id_counter=
y._data.assignment_id_counter+1;a.assignment_id=c;a.job_id=b;a.state=
a.state or O;a.attempts=a.attempts or 0;d.assignments[c]=a
B()return c end
function y.setAssignmentState(c,d,a,b)local f=y._data.jobs[c]if not f then return false,M end
local e=f.assignments[d]if not e then return false,"no_such_assignment"end;local g=e.state
e.state=a;if b then
for h,i in pairs(b)do if i==y.CLEAR then e[h]=nil else e[h]=i end end end
if f.compute_profile=="compute_bound"then
if
g~=G and a==G then y._data._runtime.compute_bound_in_flight=
y._data._runtime.compute_bound_in_flight+1 elseif
g==G and a~=G then
y._data._runtime.compute_bound_in_flight=math.max(0,y._data._runtime.compute_bound_in_flight-1)end end;B()return true end
function y.setJobState(b,a)local c=y._data.jobs[b]if not c then return false,M end;c.state=a;if a==
"done"or a=="failed"or a=="cancelled"then
c.completed_at=C.uptime()end;B()
y.pushEvent("job_state_change",{job_id=b,to=a})return true end
function y.listJobs(a)local b={}
for d,c in pairs(y._data.jobs)do
if(not a)or a(c)then local e,f=0,0
for d,g in
pairs(c.assignments)do f=f+1;if g.state=="completed"then e=e+1 end end
b[#b+1]={job_id=c.job_id,state=c.state,submitted_by=c.submitted_by,submitted_at=c.submitted_at,compute_profile=c.compute_profile,assignments=e.."/"..f}end end
table.sort(b,function(c,d)
return(c.job_id or 0)< (d.job_id or 0)end)return b end;function y.getJob(a)return y._data.jobs[a]end;function y.setStorageNode(a)
y._data.storage_node=a;B()
y.pushEvent("storage_configured",{address=a and a.address})end;function y.sharedRecord(a)
local b=y._data.shared_store;return b and b[a]or nil end;function y.setSharedRecord(a,b)y._data.shared_store=
y._data.shared_store or{}
y._data.shared_store[a]=b;B()end;function y.sharedRecords()return
y._data.shared_store or{}end
function y.updateStorageUsage(a)if not
y._data.storage_node then return end
y._data.storage_node.used=a;y._data.storage_node.last_seen=C.uptime()end
function y.pushEvent(a,b)local c=y._data._runtime
c.events[c.events_head]={time=C.uptime(),kind=a,detail=b}
c.events_head=(c.events_head%c.EVENTS_MAX)+1
if c.events_size<c.EVENTS_MAX then c.events_size=c.events_size+1 end end
function y.recentEvents(a)local c=y._data._runtime
a=math.min(a or 20,c.events_size)local d={}local b=c.events_head-1;if b<1 then b=c.EVENTS_MAX end
for e=1,a do
local f=c.events[b]if f then d[#d+1]=f end;b=b-1;if b<1 then b=c.EVENTS_MAX end end;return d end
function y.incrementComputeBoundInFlight(a)
y._data._runtime.compute_bound_in_flight=
y._data._runtime.compute_bound_in_flight+ (a or 1)if y._data._runtime.compute_bound_in_flight<0 then
y._data._runtime.compute_bound_in_flight=0 end end
function y.computeBoundInFlight()return y._data._runtime.compute_bound_in_flight end;return y