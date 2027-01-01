local n,o="active","degraded"local l={}local q=2
local function p(a,b)if not a.storage_preference or
a.storage_preference==""then return true end;local c=
b.storage or{}
return c.external_type==a.storage_preference end;local s=60
local function t(a,b,c)
local d=type(a.refused)=="table"and a.refused[b]if not d then return false end;local e=c.uptime or 0;return e>=d and e-d<s end;local function u(a,b)return 0 end
local function m(a)local b=a.last_snapshot;if not b then return 0 end
local d=b.workers_active or 0;local e=a.busy or b.workers_busy or 0;local c=d-e
if c<0 then c=0 end;return c end
local function r(b,a,c)local e=a.last_snapshot or{}local f=m(a)local d=0;d=d+f*10;d=d+ (
a.state==n and 50 or 0)d=d+
(a.state==o and 10 or 0)if p(b,a)and b.storage_preference and
b.storage_preference~=""then d=d+25 end;local g=
e.storage_used or 0;d=d-g*20;local h=e.queue_depth or 0;d=d-h*2;local i=
e.errors_last_min or 0;d=d-i*5;d=d+u(b,a)return d end
local function v(b)return
(tonumber(b.tasks_parts)or 1)>1 or
b.inputs_ref~=nil or b.result_sink=="public"end
function l.pickDomain(b,c,a)a=a or{}local f=a.host_thread_budget or 4
local g=a.compute_bound_in_flight or 0;if b.compute_profile=="compute_bound"then
if g>=f*q then return nil,"thread_budget_saturated"end end;local d={}local e=false
for i,h in
pairs(c or{})do e=true;local w=h.last_snapshot;local j=true;local k=nil
if h.state~=n and h.state~=o then
j=false;k="state:"..tostring(h.state)elseif not w then j=false;k="no_snapshot"elseif
t(b,i,a)then j=false;k="refused_lately"elseif not h.reads_parts and v(b)then j=false
k="manager_too_old: update cluster-manager to 1.5.0"elseif m(h)<=0 then j=false;k="no_free_workers"elseif
(w.storage_used or 0)>=0.95 then j=false;k="storage_full"elseif not p(b,h)then j=false;k="storage_pref_mismatch"end
if j then d[#d+1]={address=i,manager=h}else d._last_reject=k end end
if#d==0 then if not e then return nil,"no_managers_registered"end;return nil,d._last_reject or
"no_eligible_manager"end;for i,h in ipairs(d)do h.score=r(b,h.manager,a)end
table.sort(d,function(h,i)if
h.score~=i.score then return h.score>i.score end
local j=
(
h.manager.last_snapshot and h.manager.last_snapshot.queue_depth)or 0;local k=
(i.manager.last_snapshot and i.manager.last_snapshot.queue_depth)or 0;if j~=
k then return j<k end;return
tostring(h.address)<tostring(i.address)end)return d[1].address end
function l.hasAnyActiveCapacity(a)
for c,b in pairs(a or{})do if(b.state==n or b.state==o)and
m(b)>0 then return true end end;return false end
function l.hasAnyWorkers(a)
for c,b in pairs(a or{})do if
(b.state==n or b.state==o)and(
(b.last_snapshot or{}).workers_active or 0)>0 then return true end end;return false end
function l.totalFreeCapacity(a)local b=0;for d,c in pairs(a or{})do
if c.state==n or c.state==o then b=b+m(c)end end;return b end
l._internal={scoreDomain=r,storagePreferenceMatches=p,freeCapacity=m,COMPUTE_BOUND_SOFT_MULTIPLIER=q}return l