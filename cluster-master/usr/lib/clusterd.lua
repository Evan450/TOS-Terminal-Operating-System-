local ae,aj,ak,af="active","degraded","draining","offline"
local H=require("cluster.state")local ag=require("cluster.scheduler")
local N=require("cluster.jobs")local O=require("cluster.net")local aa=require("cluster.api")
local R=require("cluster.pair")local P=require("cluster.store_client")
local function ab(...)for a=1,select("#",...)do
local c,b=pcall(require,(select(a,...)))if c and b then return b end end end;local Q=ab("kernel.event","event")
local M=ab("kernel.fs","filesystem")local ac=require("computer")
do
local b,a=pcall(require,"kernel.ipc")if b and type(a)=="table"then
a.register("cluster",aa.endpoint,"clusterd")end end;local K
do local a=ab("kernel.log","log")
if a and a.info then K=a else
local function b(c,d,e)if io and io.stderr then
io.stderr:write(
"["..c.."]["..d.."] "..e.."\n")end end
K={info=function(c,d)b("I",c,d)end,warn=function(c,d)b("W",c,d)end,error=function(c,d)b("E",c,d)end}end end;local L="clusterd"local J={}local S=false;local T;local U;local V;local W;local ad={}
local X="/etc/cluster-master.cfg"local Y="/var/cluster/state.dat"local Z="/var/cluster/status.dat"
local ah={host_thread_budget=4,heartbeat_interval=5,heartbeat_degraded_after=15,heartbeat_offline_after=30,scheduler_tick_interval=1,status_snapshot_interval=2,heartbeat_sweep_interval=5,encryption={plaintext_types={}},storage_node_address=nil,storage_pool=nil,storage_repair_interval=120,cluster_protocol="1.0",min_supported_protocol="1.0"}local I;J._cfg=nil
local function _(a)local b={}for c,d in pairs(ah)do b[c]=d end;if type(a)=="table"then for c,d in pairs(a)do
b[c]=d end end
if type(a)=="table"and
type(a.encryption)=="table"then b.encryption={}for c,d in
pairs(ah.encryption)do b.encryption[c]=d end;for c,d in pairs(a.encryption)do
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
local function ai()local a=Y:match("(.+)/[^/]+$")if not a then return end
if M.exists and
not M.exists(a)then if M.makeDirectory then local b,c=pcall(M.makeDirectory,a)
if not b then K.warn(L,
"mkdir failed: "..tostring(c))end end end end
function J.start()if S then return true end;K.info(L,"starting")I=al()J._cfg=I;ai()
H.init(Y)local a,b=H.load(Y)if not a then
K.error(L,"state load failed: "..tostring(b))end;if
I.storage_node_address and not H._data.storage_node then
H.setStorageNode({address=I.storage_node_address})end
do
local c,d=pcall(require,"kernel.serialize")
P.init({state=H,serialize=c and d or nil,log=K,pool=I.storage_pool})N.setStore(P,c and d or nil)
if P.isPool()then
K.info(L,"public storage: a pool of "..#
P.members().." member(s)")elseif P.available()then
K.info(L,"public storage: "..
tostring(P.address()):sub(1,8))else
K.info(L,"public storage: none configured (assignments stay inline)")end end;do local c,d=pcall(require,"kernel.net.trust")if c then
R.init({trust=d})end end
ad=O.register({onRegister=function(c,d)
J._onRegister(c,d)end,onHeartbeat=function(c,d)J._onHeartbeat(c,d)end,onResult=function(c,d)
J._onResult(c,d)end,onResultChunk=function(c,d)J._onResultChunk(c,d)end,onAssignAck=function(c,d)
J._onAssignAck(c,d)end,onStatusRes=function(c,d)J._onStatusRes(c,d)end,onRelayFail=function(c,d)
J._onRelayFail(c,d)end,onPairInit=function(c,d)R.onPairInit(c,d)end})
T=Q.interval(I.heartbeat_sweep_interval,function()J._onHeartbeatSweep()end,"clusterd.hbsweep")
W=Q.interval(I.scheduler_tick_interval,function()J._onSchedulerTick()end,"clusterd.sched")
U=Q.interval(I.status_snapshot_interval,function()J._onStatusSnapshot()end,"clusterd.status")
if P.isPool()and
(tonumber(I.storage_repair_interval)or 0)>0 then
V=Q.interval(I.storage_repair_interval,function()
pcall(P.repair)end,"clusterd.storerepair")end;aa.bind(H,ag,N,J)S=true;K.info(L,"started")return true end
function J.stop()if not S then return true end;K.info(L,"stopping")if T then
Q.cancelTimer(T)T=nil end;if W then Q.cancelTimer(W)W=nil end;if U then
Q.cancelTimer(U)U=nil end;if V then Q.cancelTimer(V)V=nil end
O.unregister(ad)ad={}local a,b=pcall(H.save,Y)if not a then
K.error(L,"final save failed: "..tostring(b))end;aa.unbind()J._cfg=nil;S=false
K.info(L,"stopped")return true end;function J.isRunning()return S end;function J.getConfig()return I end;function J.startPairing()return
R.startWindow()end
function J.closePairing()return R.closeWindow()end;function J.pairingInfo()return R.windowInfo()end;function J.pairingOpen()return
R.windowOpen()end
function J._onHeartbeatSweep()if not I then return end
local a=ac.uptime()
for b,c in pairs(H._data.managers)do
local d=a- (c.last_heartbeat or a)local e=c.state
if d>I.heartbeat_offline_after and e~=af then
H.setManagerState(b,af)pcall(N.onManagerOffline,c.domain_id,H)elseif
d>I.heartbeat_degraded_after and e==ae then H.setManagerState(b,aj)elseif
d<=I.heartbeat_degraded_after and e==aj then H.setManagerState(b,ae)end end end
function J._onSchedulerTick()H.flush()if not I then return end;local a=ac.uptime()
local c=N.pendingAssignments(H)
local b={compute_bound_in_flight=H.computeBoundInFlight(),host_thread_budget=I.host_thread_budget,uptime=a}
for e,d in ipairs(c)do b.compute_bound_in_flight=H.computeBoundInFlight()
local f,g=ag.pickDomain(d,H._data.managers,b)
if f then local h,i=N.dispatch(d,f,H,O)if not h then
K.warn(L,string.format("dispatch %d failed: %s",d.assignment_id or-1,tostring(i)))end elseif g and
g~="thread_budget_saturated"then end end
for e,d in pairs(H._data.jobs)do
for g,f in pairs(d.assignments)do
if
f.state=="running"and f.deadline and f.deadline>0 then if a>f.deadline then
pcall(N.onAssignmentTimeout,g,H,O)end end end end end
function J._onStatusSnapshot()
local a={time=ac.uptime(),managers={active=0,degraded=0,draining=0,offline=0},jobs={pending=0,running=0,done=0,failed=0,cancelled=0},storage=nil,host_thread_budget=I and
I.host_thread_budget or nil,compute_bound_in_flight=H.computeBoundInFlight(),recent_events=H.recentEvents(10)}
for h,g in pairs(H._data.managers)do local i=g.state or af;a.managers[i]=
(a.managers[i]or 0)+1 end;for h,g in pairs(H._data.jobs)do local i=g.state or"pending"a.jobs[i]=
(a.jobs[i]or 0)+1 end
if
H._data.storage_node then local g=H._data.storage_node
a.storage={address=g.address,capacity_bytes=g.capacity,used_bytes=g.used,last_seen=g.last_seen}end;local f=require("kernel.serialize")local e=f.encode(a)
local b=Z..".tmp"ai()local c,d
if M.writeFile then c,d=M.writeFile(b,e)else local g;g,d=M.open(b,"w")if g then
g:write(e)g:close()c=true end end;if not c then
K.warn(L,"status snapshot tmp write failed: "..tostring(d))return end;if M.exists and M.exists(Z)and
M.remove then pcall(M.remove,Z)end
if
M.rename then local g=pcall(M.rename,b,Z)if not g then
K.warn(L,"status snapshot rename failed")end end end
local function am(a)local f=I and I.min_supported_protocol or"1.0"
local function b(h)
local i,j=tostring(
h or""):match("^(%d+)%.(%d+)$")return tonumber(i),tonumber(j)end;local c,d=b(a)local e,g=b(f)
if not c or not d then return false,"version_malformed"end;if not e then return true end
if c~=e then return false,"version_mismatch"end;if d<g then return false,"version_mismatch"end;return true end
function J._onRegister(b,a)local c=b.payload or{}
if not c.hostname or not c.profile or not
c.worker_count then
K.warn(L,"CLUSTER_REGISTER missing required fields from "..tostring(a))
O.sendRegisterAck(a,nil,false,"incomplete_register")return end;local f,d=am(c.cluster_protocol)
if not f then
K.warn(L,string.format("register rejected from %s: %s (their=%s, ours=%s)",tostring(a),d,tostring(c.cluster_protocol),tostring(
I and I.cluster_protocol)))
O.sendRegisterAck(a,nil,false,d,{master_protocol=I and I.cluster_protocol,min_supported_protocol=I and I.min_supported_protocol})return end
local e=H.withLock(function()return H.registerManager(a,c)end)
K.info(L,string.format("registered %s@%s as domain %d",c.hostname or"?",tostring(a):sub(1,8),e))
O.sendRegisterAck(a,e,true,nil,{heartbeat_interval=I and I.heartbeat_interval or 5,master_protocol=
I and I.cluster_protocol or"1.0",min_supported_protocol=I and I.min_supported_protocol or"1.0"})end
function J._onHeartbeat(b,a)local d=b.payload or{}
local e,f=H.updateManagerHeartbeat(a,d)if not e then
K.warn(L,"heartbeat from unknown "..tostring(a)..": "..tostring(f))return end;local c=H.getManager(a)
if
d.state==ak and c and c.state~=ak then
if
H.recentlyUndrained(a,3* (
tonumber(I and I.heartbeat_interval)or 5))then pcall(O.sendUndrain,a)else H.setManagerState(a,ak)end elseif c and c.state==af then H.setManagerState(a,ae)
H.pushEvent("manager_returned",{domain_id=c.domain_id})
K.info(L,"domain "..tostring(c.domain_id).." is heartbeating again; active")end;c=H.getManager(a)if c and c.state==aj then
H.setManagerState(a,ae)end end
function J._onResult(a,b)local c=a.payload or{}if not c.assignment_id then
K.warn(L,"CLUSTER_RESULT missing assignment_id from "..
tostring(b))return end
H.withLock(function()
N.onResult(c.assignment_id,c,H)end)end
function J._onResultChunk(a,b)local c=a.payload or{}
if
not c.assignment_id or not c.chunk_idx or not c.chunk_total then return end
H.withLock(function()
N.onResultChunk(c.assignment_id,c.chunk_idx,c.chunk_total,c.data,c.final_stats,H)end)end
function J._onAssignAck(a,b)local c=a.payload or{}if not c.assignment_id then return end
if
c.accepted==false then
K.warn(L,string.format("manager %s rejected asn %d: %s",tostring(b):sub(1,8),c.assignment_id,tostring(c.reason)))
for d,e in pairs(H._data.jobs)do
if e.assignments[c.assignment_id]then
H.setAssignmentState(d,c.assignment_id,"pending",{assigned_to=H.CLEAR,retry_reason="manager_rejected"})break end end end end;function J._onStatusRes(b,a)
K.info(L,"status response from "..tostring(a):sub(1,8))end
function J._onRelayFail(a,b)local c=a.payload or{}
H.pushEvent("relay_fail",{reason=c.reason,failed_at=c.failed_at,original_dest=c.original_dest,original_inner_type=c.original_inner_type})
K.warn(L,string.format("RELAY_FAIL reason=%s at=%s (inner=%s)",tostring(c.reason),tostring(c.failed_at),tostring(c.original_inner_type)))end;return J