
local _,N,ah,P,L,O,ai="cancelled","cluster.state","completed","failed","pending","running","string"local M=require("computer")local H={}local U=4096;local aj=2048;local K,R
function H.setStore(a,b)K,R=a,b end;local aa=40;local ak=5120;local Y=32*1024;local ab=64;local ac={safe=5,once=2,none=1}local function S(a)return
ac[a or"safe"]or 1 end
local ad={completed=true,failed=true,lost=true,cancelled=true}local Q;local I
do local b,a=pcall(require,"kernel.log")if not
(b and a and a.info)then b,a=pcall(require,"log")end;if
b and a and a.info then I=a else
I={info=function()end,warn=function()end,error=function()end}end end;local J="cluster.jobs"
local function Z(a)
local b=R and(R.compact or R.encode)if a==nil or not b then return nil end;local d,c=pcall(b,a)return
d and type(c)==ai and c or nil end;local function W(a)return# (Z(a)or"")end;local function X()
return
K~=nil and K.available~=nil and K.available()and R~=nil end
function H.refusal(b,a)if a==nil then a=X()end
local d=W(b.inputs)local c=a and Y or U;local e=a and""or
(" (with a Storage Node, %d)"):format(Y)
if d>c then return
("inputs_too_large: the job's inputs are %d bytes; the most they can be is %d%s"):format(d,c,e)end;if not a then c=c-d end
for f,g in ipairs(b.tasks or{})do local h=W(g)
if h>c then return
("task_too_large: task %d is %d bytes; the most one can be%s is %d%s"):format(f,h,(
d>0 and not a)and" beside this job's inputs"or"",c,e)end end end
local function ae(b,a,c)local f=a.tasks or{}local j=a.retry_policy or"safe"
local d={job_id=b,priority=a.priority or 5,timeout=
a.timeout or 0,retry_policy=j,compute_profile=a.compute_profile or"mixed",storage_preference=a.storage_preference,inputs_inline=a.inputs,result_sink="inline",state=L,attempts=0,max_attempts=S(j)}local g=U-W(a.inputs)
if c and g<U-aj then
local m,n=K.putJob(b,"inputs",Z(a.inputs))if not m then return nil,n end
d.inputs_inline,d.inputs_ref,d.inputs_parts=nil,m.ref,m.parts;d.store_addrs,g=m.addrs,U end
if a.result_sink=="public"then
if c then local m,n=K.grantResults(b)
if not m then return nil,n end;d.result_sink,d.result_pass="public",m.pass;d.store_addrs=m.addrs else
I.warn(J,(
"job %d asks for its results on Public storage and there is none; ".."they come back to the Master, 32 KB each at most"):format(b))end end;local i={}
local function k(m)local o=#i+1;local n={split_index=o,tasks_inline=m}
for q,r in pairs(d)do n[q]=r end;local p=c and#m>0 and Z(m)
if p and#p>g then
local q,r=K.putJob(b,"tasks/assignment-"..o,p)if not q then return nil,r end
n.tasks_inline,n.tasks_ref,n.tasks_parts=nil,q.ref,q.parts;n.store_addrs=q.addrs end;n.store_addr=n.store_addrs and n.store_addrs[1]
i[o]=n;return true end;local l=c and ak or g;local e,h={},0
for m=1,#f do local o=W(f[m])
if#e>0 and
(h+o>l or#e>=aa)then local n,p=k(e)if not n then return nil,p end;e,h={},0 end;e[#e+1]=f[m]h=h+o end
if#e>0 or#f==0 then local m,n=k(e)if not m then return nil,n end end;return i end
function H.planAssignments(a,b)local e=X()local c,d=ae(a,b,e)if c then return c end;K.releaseJob(a,"")
if
H.refusal(b,false)then return nil,
"storage_failed: the job needs Public storage, and it said: "..tostring(d)end
I.warn(J,("job %d: Public storage did not take it (%s); sending everything inline"):format(a,tostring(d)))return(ae(a,b,false))end
function H.addPlanned(b,c,a)a=a or require(N)
local d=a.addAssignments(b,c)or{}
I.info(J,string.format("job %d split into %d assignment(s)",b,#d))return d end
function H.splitIntoAssignments(a,b,c)return
H.addPlanned(a,assert(H.planAssignments(a,b)),c)end
function H.pendingAssignments(a)a=a or require(N)local b={}for d,c in pairs(a._data.jobs)do
if c.state==L or
c.state==O then for d,e in pairs(c.assignments)do
if e.state==L then b[#b+1]=e end end end end
table.sort(b,function(c,d)local e=
c.priority or 5;local f=d.priority or 5;if e~=f then return e>f end;return
(
c.assignment_id or 0)< (d.assignment_id or 0)end)return b end
function H.dispatch(a,c,b,d)b=b or require(N)
if not d then d=require("cluster.net")end;local i=M.uptime()local f=a.attempts or 0
local j,h=b.setAssignmentState(a.job_id,a.assignment_id,O,{dispatched_at=i,assigned_to=c,attempts=f+1})
if not j then
I.error(J,"dispatch: setAssignmentState failed for "..
tostring(a.assignment_id)..": "..tostring(h))return false,h or"state_update_failed"end;local e=b.getJob(a.job_id)if e and e.state==L then
b.setJobState(a.job_id,O)end;local k,g=d.sendAssignment(c,a)
if not k then
if
tostring(g):find("too large",1,true)then
I.error(J,string.format("asn %d cannot fit in a packet; failing it",a.assignment_id))
b.setAssignmentState(a.job_id,a.assignment_id,P,{assigned_to=b.CLEAR,attempts=f,reason="packet_too_large",completed_at=M.uptime()})if e and Q(e)then H.finalizeJob(a.job_id,b)end;return false,
"packet_too_large"end
I.warn(J,string.format("send failed to %s: %s; requeuing asn %d",tostring(c),tostring(g),a.assignment_id))
b.setAssignmentState(a.job_id,a.assignment_id,L,{assigned_to=b.CLEAR,attempts=f})return false,"send_failed: "..tostring(g)end
b.pushEvent("assignment_dispatched",{job_id=a.job_id,assignment_id=a.assignment_id,manager=c,attempt=a.attempts})return true end;local function V(a,b)
for d,c in pairs(a._data.jobs)do local e=c.assignments[b]if e then return d,e,c end end;return nil end;function H.wantsResult(a,b)local d,c=V(
b or require(N),a)return
c~=nil and not ad[c.state]end
local function al(b,a)
local d,c=a.output_ref,tonumber(a.output_parts)
if

type(d)~=ai or type(a.output_addrs)~="table"or not c or c<1 or c>ab or#
a.output_addrs==0 or
#a.output_addrs>8 or d:sub(1,#
("public://job-%d/results/"):format(b))~=
("public://job-%d/results/"):format(b)then return{}end;return
{ref=d,parts=math.floor(c),addrs=a.output_addrs,bytes=tonumber(a.output_bytes)}end
function H.onResult(b,a,c,d)c=c or require(N)local f,e,h=V(c,b)
if not e then
I.warn(J,"result for unknown assignment "..
tostring(b))return false,"no_such_assignment"end
if ad[e.state]then
I.warn(J,string.format("duplicate result for asn %d, already %s; keeping the first",b,tostring(e.state)))
c.pushEvent("assignment_result_duplicate",{job_id=f,assignment_id=b,kept=e.state,discarded=a.status or"ok"})return false,"duplicate_result"end
if
a.status and a.status~="ok"and a.status~="partial"and((
d and e.assigned_to~=d)or
(a.attempt and a.attempt~=e.attempts))then
I.info(J,string.format("asn %d: %s from an earlier try, ignored",b,tostring(a.status)))return false,"stale_result"end;if e.state~=O then
I.info(J,string.format("result for requeued asn %d in state %s; accepting",b,tostring(e.state)))end
local i=a.status or"ok"local g
if i=="ok"then g=ah elseif i=="partial"then g=ah elseif i==_ then g=_ else g=P end;local j=al(f,a)local k=d or e.assigned_to
local l={completed_at=M.uptime(),assigned_to=d,result={status=i,output_inline=a.output_inline,output_ref=j.ref,output_parts=j.parts,output_addrs=j.addrs,output_bytes=j.bytes,errors=a.errors,stats=a.stats}}c.setAssignmentState(f,b,g,l)
c.pushEvent("assignment_result",{job_id=f,assignment_id=b,status=i,manager=k})
if
g==P and h and h.retry_policy~="none"and not a.final then
if(e.attempts or 0)<S(h.retry_policy)then
c.setAssignmentState(f,b,L,{assigned_to=c.CLEAR,retry_reason="failed_result"})
I.info(J,string.format("retrying asn %d (attempt %d/%d)",b,(e.attempts or 0),S(h.retry_policy)))return true end end;if Q(h)then H.finalizeJob(f,c)end;return true end
Q=function(a)if not a then return false end;for c,b in pairs(a.assignments)do local d=b.state;if d==L or d==O then
return false end end;return true end;local T={}
local function am()local a=M.uptime()
for b,c in pairs(T)do if
a- (c.last_touch or 0)>300 then
I.warn(J,"discarding stale chunk buffer for asn "..tostring(b))T[b]=nil end end end
function H.onResultChunk(b,c,a,f,g,h,i,d,e)am()c,a=tonumber(c),tonumber(a)if type(f)~=ai or not c or
not a or a<1 or a>ab then
return false,"malformed_chunk"end;local j=T[b]if
not j or j.expected~=a or j.from~=d or j.attempt~=e then
j={chunks={},expected=a,from=d,attempt=e,last_touch=M.uptime()}T[b]=j end
j.chunks[c]=f;j.last_touch=M.uptime()if g then j.stats=g end;local k=0;for n=1,j.expected do if
j.chunks[n]~=nil then k=k+1 end end;if k~=j.expected then
return false,"incomplete"end;local m={}
for n=1,j.expected do m[n]=j.chunks[n]end;local l=table.concat(m)T[b]=nil
if i then
local o=R or require("kernel.serialize")local n,p=o.decode(l,{maxBytes=#l})if type(n)~="table"then
n={status=P,final=true,attempt=e,errors={
"the result arrived but could not be read: "..tostring(p)}}end;return
H.onResult(b,n,h,d)end
return H.onResult(b,{status="ok",output_inline=l,stats=j.stats},h,d)end
function H.onRefused(b,c,d,a)a=a or require(N)local g,e=V(a,b)if not e then
return false,"no_such_assignment"end;if e.state~=O or e.assigned_to~=c then return false,
"wrong_state: not running there"end
local f=e.refused or{}f[c]=M.uptime()
a.setAssignmentState(g,b,L,{assigned_to=a.CLEAR,attempts=math.max(0,(e.attempts or 1)-1),refused=f,refused_reason=tostring(
d or"no reason given"):sub(1,120),retry_reason="manager_rejected"})return true end
function H.onAssignmentTimeout(b,a,c)a=a or require(N)
if not c then c=require("cluster.net")end;local e,d,f=V(a,b)
if not d or d.state~=O then return false,"wrong_state: not running"end
if d.assigned_to then pcall(c.sendCancel,d.assigned_to,b,d.attempts)end
a.pushEvent("assignment_timeout",{job_id=e,assignment_id=b})local g=f and f.retry_policy or"safe"local h=S(g)
if g~="none"and(
d.attempts or 0)<h then
a.setAssignmentState(e,b,L,{assigned_to=a.CLEAR,retry_reason="timed_out"})
I.info(J,string.format("asn %d timed out, requeued (attempts=%d/%d)",b,(d.attempts or 0),h))return true end
a.setAssignmentState(e,b,P,{reason="timed_out",completed_at=M.uptime()})if Q(f)then H.finalizeJob(e,a)end;return true end
local function af(b,c,d,f,g,e)local a=g.retry_policy or"safe"
if a~="none"and
(f.attempts or 0)<S(a)then
b.setAssignmentState(c,d,L,{assigned_to=b.CLEAR,retry_reason=e})else
b.setAssignmentState(c,d,"lost",{reason=e,completed_at=M.uptime()})end end
function H.onHeartbeat(b,c,a)a=a or require(N)local d,f=nil,10
if
type(c.assignments_running)=="table"then d={}for i,h in pairs(c.assignments_running)do d[h]=true end elseif
c.workers_busy==0 then d,f={},60 else return 0 end;local g,e=M.uptime(),{}
for i,h in pairs(a._data.jobs)do
for k,j in pairs(h.assignments)do
if j.state==O and
j.assigned_to==b then
if d[k]or
g- (j.dispatched_at or 0)<f then j.missing=nil else
j.missing=(j.missing or 0)+1;if j.missing>=2 then e[#e+1]={i,k,j,h}end end end end end
for i,h in ipairs(e)do local j,k,l,m=table.unpack(h)l.missing=nil
I.warn(J,string.format("asn %d is not on %s any more",k,tostring(b):sub(1,8)))af(a,j,k,l,m,"manager_lost_it")
a.pushEvent("assignment_missing",{job_id=j,assignment_id=k,manager=b})if Q(m)then H.finalizeJob(j,a)end end;return#e end
function H.onManagerOffline(b,a)a=a or require(N)
local d=a.getManagerByDomainId(b)if not d then return end;local e=d.address;local c=0
for g,f in pairs(a._data.jobs)do
for i,h in
pairs(f.assignments)do if h.state==O and h.assigned_to==e then
af(a,g,i,h,f,"manager_offline")c=c+1 end end end
a.pushEvent("manager_offline_reassign",{domain_id=b,affected=c})
for g,f in pairs(a._data.jobs)do if
(f.state==O or f.state==L)and Q(f)then H.finalizeJob(g,a)end end end
local function ag(a)local b,c=false,false
for e,d in pairs(a.assignments or{})do
b=b or d.store_addrs~=nil;c=c or
(d.result~=nil and d.result.output_ref~=nil)end;return b,c end
function H.releaseStored(a,b,c)
if not(X()and K.releaseJob)then return false end;local d,e=ag(b)if not d then return false end;if c or not e then
return K.releaseJob(a,"")end;for g,f in ipairs({"tasks/","inputs","pass"})do
K.releaseJob(a,f)end;return true end
function H.keepStored(a)a=a or require(N)if not(X()and K.extendJob)then
return 0 end;local b=0
for d,c in pairs(a._data.jobs)do local e,f=ag(c)if
f or(e and(c.state==L or
c.state==O))then K.extendJob(d)b=b+1 end end;return b end
function H.finalizeJob(b,a)a=a or require(N)local h=a.getJob(b)if not h then
return false,"no_such_job"end;pcall(H.releaseStored,b,h)local d,e,f,g=0,0,0,0
for j,i in
pairs(h.assignments)do
if i.state==ah then d=d+1 elseif i.state==P then e=e+1 elseif i.state=="lost"then f=f+1 elseif i.state==_ then g=g+1 end end;local c
if g>0 and d==0 and e==0 and f==0 then c=_ elseif e==0 and f==0 then c="done"elseif(
h.retry_policy or"safe")=="none"then c=P else
c=(d>0)and"done"or P end;a.setJobState(b,c)
if c~=P and a.dropJobSpec then a.dropJobSpec(b)end
a.pushEvent("job_finalized",{job_id=b,state=c,completed=d,failed=e,lost=f,cancelled=g})
I.info(J,string.format("job %d finalized: %s (ok=%d fail=%d lost=%d cancel=%d)",b,c,d,e,f,g))return true,c end
H._internal={MAX_TASKS_PER_ASSIGNMENT=aa,INLINE_BUDGET=U,STORED_MOST=Y,POLICY_ATTEMPTS=ac,attemptsFor=S,resolveAssignment=V,allAssignmentsTerminal=function(a)return Q(a)end,chunkBuffer=T}return H