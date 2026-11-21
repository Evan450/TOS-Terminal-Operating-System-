local ai,aj,ak,ae="active","degraded","draining","offline"
local H=require("cluster.state")local af=require("cluster.scheduler")
local N=require("cluster.jobs")local Q=require("cluster.net")local aa=require("cluster.api")
local R=require("cluster.pair")local O=require("cluster.store_client")
local function ab(...)for a=1,select("#",...)do
local c,b=pcall(require,(select(a,...)))if c and b then return b end end end;local P=ab("kernel.event","event")
local M=ab("kernel.fs","filesystem")local ac=require("computer")
do
local b,a=pcall(require,"kernel.ipc")if b and type(a)=="table"then
a.register("cluster",aa.endpoint,"clusterd")end end;local K
do local a=ab("kernel.log","log")
if a and a.info then K=a else
local function b(c,d,e)if io and io.stderr then
io.stderr:write(
"["..c.."]["..d.."] "..e.."\n")end end
K={info=function(c,d)b("I",c,d)end,warn=function(c,d)b("W",c,d)end,error=function(c,d)b("E",c,d)end}end end;local L="clusterd"local I={}local S=false;local T;local U;local V;local W;local ad={}
local X="/etc/cluster-master.cfg"local Y="/var/cluster/state.dat"local Z="/var/cluster/status.dat"
local ag={host_thread_budget=4,heartbeat_interval=5,heartbeat_degraded_after=15,heartbeat_offline_after=30,scheduler_tick_interval=1,status_snapshot_interval=2,heartbeat_sweep_interval=5,encryption={plaintext_types={}},storage_node_address=nil,storage_pool=nil,storage_repair_interval=120,cluster_protocol="1.0",min_supported_protocol="1.0"}local J;I._cfg=nil
local function _(a)local b={}for c,d in pairs(ag)do b[c]=d end;if type(a)=="table"then for c,d in pairs(a)do
b[c]=d end end
if type(a)=="table"and
type(a.encryption)=="table"then b.encryption={}for c,d in
pairs(ag.encryption)do b.encryption[c]=d end;for c,d in pairs(a.encryption)do
b.encryption[c]=d end end;return b end
local function al()if not M.exists or not M.exists(X)then K.info(L,"no config at "..
X.."; using defaults")
return _(nil)end
local b=M.readFile and M.readFile(X)local c,d=b and load(b,"="..X,"t")if not c then
K.error(L,"config load failed: "..
tostring(d).."; falling back to defaults")return _(nil)end
local e,a=pcall(c)
if not e or type(a)~="table"then
K.error(L,"config did not return a table: "..tostring(a)..
"; falling back to defaults")return _(nil)end;return _(a)end
local function ah()local a=Y:match("(.+)/[^/]+$")if not a then return end
if M.exists and
not M.exists(a)then if M.makeDirectory then local b,c=pcall(M.makeDirectory,a)
if not b then K.warn(L,
"mkdir failed: "..tostring(c))end end end end
function I.start()if S then return true end;K.info(L,"starting")J=al()I._cfg=J;ah()
H.init(Y)local a,b=H.load(Y)if not a then
K.error(L,"state load failed: "..tostring(b))end;if
J.storage_node_address and not H._data.storage_node then
H.setStorageNode({address=J.storage_node_address})end
do
local c,d=pcall(require,"kernel.serialize")
O.init({state=H,serialize=c and d or nil,log=K,pool=J.storage_pool})N.setStore(O,c and d or nil)
if O.isPool()then
K.info(L,"public storage: a pool of "..#
O.members().." member(s)")elseif O.available()then
K.info(L,"public storage: "..
tostring(O.address()):sub(1,8))else
K.info(L,"public storage: none configured (assignments stay inline)")end end;do local c,d=pcall(require,"kernel.net.trust")if c then
R.init({trust=d})end end
ad=Q.register({onRegister=function(c,d)
I._onRegister(c,d)end,onHeartbeat=function(c,d)I._onHeartbeat(c,d)end,onResult=function(c,d)
I._onResult(c,d)end,onResultChunk=function(c,d)I._onResultChunk(c,d)end,onAssignAck=function(c,d)
I._onAssignAck(c,d)end,onStatusRes=function(c,d)I._onStatusRes(c,d)end,onRelayFail=function(c,d)
I._onRelayFail(c,d)end,onPairInit=function(c,d)R.onPairInit(c,d)end})
T=P.interval(J.heartbeat_sweep_interval,function()I._onHeartbeatSweep()end,"clusterd.hbsweep")
W=P.interval(J.scheduler_tick_interval,function()I._onSchedulerTick()end,"clusterd.sched")
U=P.interval(J.status_snapshot_interval,function()I._onStatusSnapshot()end,"clusterd.status")
if O.isPool()and
(tonumber(J.storage_repair_interval)or 0)>0 then
V=P.interval(J.storage_repair_interval,function()
pcall(O.repair)end,"clusterd.storerepair")end;aa.bind(H,af,N,I)S=true;K.info(L,"started")return true end
function I.stop()if not S then return true end;K.info(L,"stopping")if T then
P.cancelTimer(T)T=nil end;if W then P.cancelTimer(W)W=nil end;if U then
P.cancelTimer(U)U=nil end;if V then P.cancelTimer(V)V=nil end
Q.unregister(ad)ad={}local a,b=pcall(H.save,Y)if not a then
K.error(L,"final save failed: "..tostring(b))end;aa.unbind()I._cfg=nil;S=false
K.info(L,"stopped")return true end;function I.isRunning()return S end;function I.getConfig()return J end;function I.startPairing()return
R.startWindow()end
function I.closePairing()return R.closeWindow()end;function I.pairingInfo()return R.windowInfo()end;function I.pairingOpen()return
R.windowOpen()end
function I._onHeartbeatSweep()if not J then return end
local a=ac.uptime()
for b,c in pairs(H._data.managers)do
local e=a- (c.last_heartbeat or a)local d=c.state
if e>J.heartbeat_offline_after and d~=ae then
H.setManagerState(b,ae)pcall(N.onManagerOffline,c.domain_id,H)elseif
e>J.heartbeat_degraded_after and d==ai then H.setManagerState(b,aj)elseif
e<=J.heartbeat_degraded_after and d==aj then H.setManagerState(b,ai)end
if d==ak then local f=false
for h,g in pairs(H._data.jobs)do
for h,i in pairs(g.assignments)do if i.state=="running"and
i.assigned_to==b then f=true;break end end;if f then break end end;if not f then H.setManagerState(b,ae)end end end end
function I._onSchedulerTick()H.flush()if not J then return end;local a=ac.uptime()
local c=N.pendingAssignments(H)
local b={compute_bound_in_flight=H.computeBoundInFlight(),host_thread_budget=J.host_thread_budget,uptime=a}
for e,d in ipairs(c)do b.compute_bound_in_flight=H.computeBoundInFlight()
local f,g=af.pickDomain(d,H._data.managers,b)
if f then local h,i=N.dispatch(d,f,H,Q)if not h then
K.warn(L,string.format("dispatch %d failed: %s",d.assignment_id or-1,tostring(i)))end elseif g and
g~="thread_budget_saturated"then end end
for e,d in pairs(H._data.jobs)do
for g,f in pairs(d.assignments)do
if
f.state=="running"and f.deadline and f.deadline>0 then if a>f.deadline then
pcall(N.onAssignmentTimeout,g,H,Q)end end end end end
function I._onStatusSnapshot()
local a={time=ac.uptime(),managers={active=0,degraded=0,draining=0,offline=0},jobs={pending=0,running=0,done=0,failed=0,cancelled=0},storage=nil,host_thread_budget=J and
J.host_thread_budget or nil,compute_bound_in_flight=H.computeBoundInFlight(),recent_events=H.recentEvents(10)}
for h,g in pairs(H._data.managers)do local i=g.state or ae;a.managers[i]=
(a.managers[i]or 0)+1 end;for h,g in pairs(H._data.jobs)do local i=g.state or"pending"a.jobs[i]=
(a.jobs[i]or 0)+1 end
if
H._data.storage_node then local g=H._data.storage_node
a.storage={address=g.address,capacity_bytes=g.capacity,used_bytes=g.used,last_seen=g.last_seen}end;local f=require("kernel.serialize")local e=f.encode(a)
local b=Z..".tmp"ah()local c,d
if M.writeFile then c,d=M.writeFile(b,e)else local g;g,d=M.open(b,"w")if g then
g:write(e)g:close()c=true end end;if not c then
K.warn(L,"status snapshot tmp write failed: "..tostring(d))return end;if M.exists and M.exists(Z)and
M.remove then pcall(M.remove,Z)end
if
M.rename then local g=pcall(M.rename,b,Z)if not g then
K.warn(L,"status snapshot rename failed")end end end
local function am(a)local f=J and J.min_supported_protocol or"1.0"
local function b(h)
local i,j=tostring(
h or""):match("^(%d+)%.(%d+)$")return tonumber(i),tonumber(j)end;local c,d=b(a)local e,g=b(f)
if not c or not d then return false,"version_malformed"end;if not e then return true end
if c~=e then return false,"version_mismatch"end;if d<g then return false,"version_mismatch"end;return true end
function I._onRegister(b,a)local c=b.payload or{}
if not c.hostname or not c.profile or not
c.worker_count then
K.warn(L,"CLUSTER_REGISTER missing required fields from "..tostring(a))
Q.sendRegisterAck(a,nil,false,"incomplete_register")return end;local f,d=am(c.cluster_protocol)
if not f then
K.warn(L,string.format("register rejected from %s: %s (their=%s, ours=%s)",tostring(a),d,tostring(c.cluster_protocol),tostring(
J and J.cluster_protocol)))
Q.sendRegisterAck(a,nil,false,d,{master_protocol=J and J.cluster_protocol,min_supported_protocol=J and J.min_supported_protocol})return end
local e=H.withLock(function()return H.registerManager(a,c)end)
K.info(L,string.format("registered %s@%s as domain %d",c.hostname or"?",tostring(a):sub(1,8),e))
Q.sendRegisterAck(a,e,true,nil,{heartbeat_interval=J and J.heartbeat_interval or 5,master_protocol=
J and J.cluster_protocol or"1.0",min_supported_protocol=J and J.min_supported_protocol or"1.0"})end
function I._onHeartbeat(b,a)local c=b.payload or{}
local e,f=H.updateManagerHeartbeat(a,c)if not e then
K.warn(L,"heartbeat from unknown "..tostring(a)..": "..tostring(f))return end;if c.state==ak then
H.setManagerState(a,ak)end;local d=H.getManager(a)if d and d.state==aj then
H.setManagerState(a,ai)end end
function I._onResult(a,b)local c=a.payload or{}if not c.assignment_id then
K.warn(L,"CLUSTER_RESULT missing assignment_id from "..
tostring(b))return end
H.withLock(function()
N.onResult(c.assignment_id,c,H)end)end
function I._onResultChunk(a,b)local c=a.payload or{}
if
not c.assignment_id or not c.chunk_idx or not c.chunk_total then return end
H.withLock(function()
N.onResultChunk(c.assignment_id,c.chunk_idx,c.chunk_total,c.data,c.final_stats,H)end)end
function I._onAssignAck(a,b)local c=a.payload or{}if not c.assignment_id then return end
if
c.accepted==false then
K.warn(L,string.format("manager %s rejected asn %d: %s",tostring(b):sub(1,8),c.assignment_id,tostring(c.reason)))
for d,e in pairs(H._data.jobs)do
if e.assignments[c.assignment_id]then
H.setAssignmentState(d,c.assignment_id,"pending",{assigned_to=H.CLEAR,retry_reason="manager_rejected"})break end end end end;function I._onStatusRes(b,a)
K.info(L,"status response from "..tostring(a):sub(1,8))end
function I._onRelayFail(a,b)local c=a.payload or{}
H.pushEvent("relay_fail",{reason=c.reason,failed_at=c.failed_at,original_dest=c.original_dest,original_inner_type=c.original_inner_type})
K.warn(L,string.format("RELAY_FAIL reason=%s at=%s (inner=%s)",tostring(c.reason),tostring(c.failed_at),tostring(c.original_inner_type)))end;return I