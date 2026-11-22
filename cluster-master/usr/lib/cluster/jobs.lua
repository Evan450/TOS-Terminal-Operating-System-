local O,K,T,F,C,G="cancelled","cluster.state","completed","failed","pending","running"
local D=require("computer")local y={}local L=4096;local z,E;function y.setStore(a,b)z,E=a,b end;local P=40;local M=5120
local Q={safe=5,once=2,none=1}local function H(a)return Q[a or"safe"]or 1 end
local U={completed=true,failed=true,lost=true,cancelled=true}local I;local A
do local b,a=pcall(require,"kernel.log")if not
(b and a and a.info)then b,a=pcall(require,"log")end;if
b and a and a.info then A=a else
A={info=function()end,warn=function()end,error=function()end}end end;local B="cluster.jobs"local function R(a)if not(E and E.encode)then return nil end
local c,b=pcall(E.encode,a)
return c and type(b)=="string"and#b or nil end
function y.oversizedTask(a)
if
type(a)~="table"or type(a.tasks)~="table"then return nil end
for b,c in ipairs(a.tasks)do local d=R(c)if d and d>M then return b,d,M end end end
function y.planAssignments(b,a)local d=a.tasks or{}local e=#d
local i=a.compute_profile or"mixed"local f=a.retry_policy or"safe"local j=a.deadline or 0
local k=a.priority or 5;local l=a.storage_preference;local g=a.result_sink or"inline"
local function m(n,o)if#n==0 then
return n,nil,nil end;if not
(z and z.available and z.available())then return n,nil,nil end;if not
(E and E.encode)then return n,nil,nil end;local s,p=pcall(E.encode,n)
if not
s or type(p)~="string"or#p<=L then return n,nil,nil end;local q=z.tasksKey(b,o)local r,t=z.put(q,p)
if not r then
A.warn(B,string.format("job %d slice %d: %d bytes but Public write failed (%s); staying inline",b,o,
#p,tostring(t)))return n,nil,nil end
A.info(B,string.format("job %d slice %d: %d bytes -> %s",b,o,#p,q))return nil,"public://"..q,r end
local function h(o,n)local s,q,p=m(o,n)local r=p and p.members
return
{job_id=b,priority=k,deadline=j,retry_policy=f,compute_profile=i,storage_preference=l,tasks_inline=s,tasks_ref=q,tasks_lease=p and p.lease_id,tasks_leases=p and p.leases,store_addr=q and
(
(r and r[1])or(z.address and z.address()))or nil,store_addrs=q and r or nil,inputs_inline=a.inputs,inputs_ref=a.inputs_ref,result_sink=g,result_prefix=

g=="public"and string.format("public://job-%d/results/",b)or nil,split_index=n,state=C,attempts=0,max_attempts=H(f)}end;local c={}
if e==0 then c[1]=h({},1)else
local r=z and z.available and z.available()local s=r and M or L;local n,o={},0;local p=1
local function q()c[#c+1]=h(n,p)n,o={},0;p=p+1 end;for t=1,e do local u=R(d[t])or 0;if#n>0 and o+u>s then q()end;n[#n+1]=d[t]o=
o+u;if#n>=P then q()end end;if#
n>0 then q()end end;return c end
function y.addPlanned(b,c,a)a=a or require(K)
local d=a.addAssignments(b,c)or{}
A.info(B,string.format("job %d split into %d assignment(s)",b,#d))return d end;function y.splitIntoAssignments(a,b,c)
return y.addPlanned(a,y.planAssignments(a,b),c)end
function y.pendingAssignments(a)
a=a or require(K)local b={}for d,c in pairs(a._data.jobs)do
if c.state==C or c.state==G then for d,e in
pairs(c.assignments)do if e.state==C then b[#b+1]=e end end end end
table.sort(b,function(c,d)local e=
c.priority or 5;local f=d.priority or 5;if e~=f then return e>f end
local g=(c.deadline and
c.deadline>0)and c.deadline or math.huge;local h=(d.deadline and d.deadline>0)and d.deadline or
math.huge
if g~=h then return g<h end;return
(c.assignment_id or 0)< (d.assignment_id or 0)end)return b end
function y.dispatch(a,c,b,d)b=b or require(K)
if not d then d=require("cluster.net")end;local i=D.uptime()local f=a.attempts or 0
local j,h=b.setAssignmentState(a.job_id,a.assignment_id,G,{dispatched_at=i,assigned_to=c,attempts=f+1})
if not j then
A.error(B,"dispatch: setAssignmentState failed for "..
tostring(a.assignment_id)..": "..tostring(h))return false,h or"state_update_failed"end;local e=b.getJob(a.job_id)if e and e.state==C then
b.setJobState(a.job_id,G)end;local k,g=d.sendAssignment(c,a)
if not k then
if
tostring(g):find("too large",1,true)then
A.error(B,string.format("asn %d cannot fit in a packet; failing it",a.assignment_id))
b.setAssignmentState(a.job_id,a.assignment_id,F,{assigned_to=b.CLEAR,attempts=f,reason="packet_too_large",completed_at=D.uptime()})if e and I(e)then y.finalizeJob(a.job_id,b)end;return false,
"packet_too_large"end
A.warn(B,string.format("send failed to %s: %s; requeuing asn %d",tostring(c),tostring(g),a.assignment_id))
b.setAssignmentState(a.job_id,a.assignment_id,C,{assigned_to=b.CLEAR,attempts=f})return false,"send_failed: "..tostring(g)end
b.pushEvent("assignment_dispatched",{job_id=a.job_id,assignment_id=a.assignment_id,manager=c,attempt=a.attempts})return true end;local function N(a,b)
for d,c in pairs(a._data.jobs)do local e=c.assignments[b]if e then return d,e,c end end;return nil end
function y.onResult(a,c,b)b=b or
require(K)local f,d,g=N(b,a)
if not d then
A.warn(B,"result for unknown assignment "..tostring(a))return false,"no_such_assignment"end
if U[d.state]then
A.warn(B,string.format("duplicate result for asn %d, already %s; keeping the first",a,tostring(d.state)))
b.pushEvent("assignment_result_duplicate",{job_id=f,assignment_id=a,kept=d.state,discarded=c.status or"ok"})return false,"duplicate_result"end;if d.state~=G then
A.info(B,string.format("result for requeued asn %d in state %s; accepting",a,tostring(d.state)))end
local h=c.status or"ok"local e;if h=="ok"then e=T elseif h=="partial"then e=T elseif h==O then e=O else e=F end
local i={completed_at=D.uptime(),result={status=h,output_inline=c.output_inline,output_ref=c.output_ref,errors=c.errors,stats=c.stats}}b.setAssignmentState(f,a,e,i)
b.pushEvent("assignment_result",{job_id=f,assignment_id=a,status=h})
if e==F and g and g.retry_policy~="none"then
if(d.attempts or 0)<
H(g.retry_policy)then
b.setAssignmentState(f,a,C,{assigned_to=b.CLEAR,retry_reason="failed_result"})
A.info(B,string.format("retrying asn %d (attempt %d/%d)",a,(d.attempts or 0),H(g.retry_policy)))return true end end;if I(g)then y.finalizeJob(f,b)end;return true end
I=function(a)if not a then return false end;for c,b in pairs(a.assignments)do local d=b.state;if d==C or d==G then
return false end end;return true end;local J={}
local function V()local a=D.uptime()
for b,c in pairs(J)do if
a- (c.last_touch or 0)>300 then
A.warn(B,"discarding stale chunk buffer for asn "..tostring(b))J[b]=nil end end end
function y.onResultChunk(a,c,d,e,b,f)V()local g=J[a]if not g then
g={chunks={},expected=d,last_touch=D.uptime()}J[a]=g end;g.chunks[c]=e
g.last_touch=D.uptime()if b then g.stats=b end;local h=0
for k=1,g.expected do if g.chunks[k]~=nil then h=h+1 end end;if h~=g.expected then return false,"incomplete"end;local i={}for k=1,g.expected do
i[k]=g.chunks[k]end;local j=table.concat(i)J[a]=nil;return
y.onResult(a,{status="ok",output_inline=j,stats=g.stats},f)end
function y.onAssignmentTimeout(b,a,c)a=a or require(K)
if not c then c=require("cluster.net")end;local e,d,f=N(a,b)
if not d or d.state~=G then return false,"wrong_state: not running"end
if d.assigned_to then pcall(c.sendCancel,d.assigned_to,b)end
a.pushEvent("assignment_timeout",{job_id=e,assignment_id=b})local g=f and f.retry_policy or"safe"local h=H(g)
if g~="none"and(
d.attempts or 0)<h then
a.setAssignmentState(e,b,C,{assigned_to=a.CLEAR,retry_reason="deadline_exceeded"})
A.info(B,string.format("asn %d timed out, requeued (attempts=%d/%d)",b,(d.attempts or 0),h))return true end
a.setAssignmentState(e,b,F,{reason="deadline_exceeded",completed_at=D.uptime()})if I(f)then y.finalizeJob(e,a)end;return true end
function y.onManagerOffline(b,a)a=a or require(K)
local d=a.getManagerByDomainId(b)if not d then return end;local e=d.address;local c=0
for f,g in pairs(a._data.jobs)do
for i,h in
pairs(g.assignments)do
if h.state==G and h.assigned_to==e then
local j=g.retry_policy or"safe"local k=H(j)
if j~="none"and(h.attempts or 0)<k then
a.setAssignmentState(f,i,C,{assigned_to=a.CLEAR,retry_reason="manager_offline"})else
a.setAssignmentState(f,i,"lost",{reason="manager_offline",completed_at=D.uptime()})end;c=c+1 end end end
a.pushEvent("manager_offline_reassign",{domain_id=b,affected=c})
for g,f in pairs(a._data.jobs)do if
(f.state==G or f.state==C)and I(f)then y.finalizeJob(g,a)end end end
local function S(a,b)if
not(z and z.available and z.available())then return 0 end;local c=0
for e,d in pairs(b.assignments or{})do
if
d.tasks_ref and d.tasks_lease then
local g=d.tasks_ref:gsub("^public://","")local f
if type(d.tasks_leases)=="table"and z.releaseAll then
f=pcall(z.releaseAll,g,d.tasks_leases)else f=pcall(z.release,g,d.tasks_lease,d.store_addr)end;if f then c=c+1 end end end;if c>0 then
A.info(B,string.format("job %d: released %d Public key(s)",a,c))end;return c end
function y.finalizeJob(b,a)a=a or require(K)local h=a.getJob(b)if not h then
return false,"no_such_job"end;pcall(S,b,h)local d,e,f,g=0,0,0,0
for j,i in pairs(h.assignments)do
if
i.state==T then d=d+1 elseif i.state==F then e=e+1 elseif i.state=="lost"then f=f+1 elseif i.state==O then g=g+1 end end;local c
if g>0 and d==0 and e==0 and f==0 then c=O elseif e==0 and f==0 then c="done"elseif(
h.retry_policy or"safe")=="none"then c=F else
c=(d>0)and"done"or F end;a.setJobState(b,c)
if c~=F and a.dropJobSpec then a.dropJobSpec(b)end
a.pushEvent("job_finalized",{job_id=b,state=c,completed=d,failed=e,lost=f,cancelled=g})
A.info(B,string.format("job %d finalized: %s (ok=%d fail=%d lost=%d cancel=%d)",b,c,d,e,f,g))return true,c end
y._internal={MAX_TASKS_PER_ASSIGNMENT=P,INLINE_TASK_BUDGET=L,releasePublicKeys=function(...)return S(...)end,POLICY_ATTEMPTS=Q,attemptsFor=H,resolveAssignment=N,allAssignmentsTerminal=function(a)return I(a)end,chunkBuffer=J}return y