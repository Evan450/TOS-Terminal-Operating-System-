local am,ar,as,an="active","degraded","draining","offline"
local L=require("cluster.state")local ao=require("cluster.scheduler")
local R=require("cluster.jobs")local S=require("cluster.net")local ag=require("cluster.api")
local V=require("cluster.pair")local U=require("cluster.store_client")
local function ah(...)for a=1,select("#",...)do
local c,b=pcall(require,(select(a,...)))if c and b then return b end end end;local T=ah("kernel.event","event")
local Q=ah("kernel.fs","filesystem")local W=require("computer")
do
local b,a=pcall(require,"kernel.ipc")if b and type(a)=="table"then
a.register("cluster",ag.endpoint,"clusterd")end end;local O
do local a=ah("kernel.log","log")
if a and a.info then O=a else
local function b(c,d,e)if io and io.stderr then
io.stderr:write(
"["..c.."]["..d.."] "..e.."\n")end end
O={info=function(c,d)b("I",c,d)end,warn=function(c,d)b("W",c,d)end,error=function(c,d)b("E",c,d)end}end end;local P="clusterd"local N={}local X=false;local Z;local _;local aa;local ab;local ac;local ai={}local aj={}local ak={}
local ad="/etc/cluster-master.cfg"local Y="/var/cluster/state.dat"local ae="/var/cluster/status.dat"
local ap={host_thread_budget=4,heartbeat_interval=5,heartbeat_degraded_after=15,heartbeat_offline_after=30,scheduler_tick_interval=1,status_snapshot_interval=2,heartbeat_sweep_interval=5,encryption={plaintext_types={}},storage_node_address=nil,storage_pool=nil,storage_repair_interval=120,cluster_protocol="1.0",min_supported_protocol="1.0"}local M;N._cfg=nil
local function af(a)local b={}for c,d in pairs(ap)do b[c]=d end;if type(a)=="table"then for c,d in pairs(a)do
b[c]=d end end
if type(a)=="table"and
type(a.encryption)=="table"then b.encryption={}for c,d in
pairs(ap.encryption)do b.encryption[c]=d end;for c,d in pairs(a.encryption)do
b.encryption[c]=d end end;return b end
local function at()if not Q.exists or not Q.exists(ad)then O.info(P,"no config at "..
ad.."; using defaults")return
af(nil)end;local b=Q.readFile and
Q.readFile(ad)
local c,d=b and load(b,"="..ad,"t")if not c then
O.error(P,"config load failed: "..tostring(d).."; falling back to defaults")return af(nil)end
local e,a=pcall(c)
if not e or type(a)~="table"then
O.error(P,"config did not return a table: "..tostring(a)..
"; falling back to defaults")return af(nil)end;return af(a)end
local function aq()local a=Y:match("(.+)/[^/]+$")if not a then return end
if Q.exists and
not Q.exists(a)then if Q.makeDirectory then local b,c=pcall(Q.makeDirectory,a)
if not b then O.warn(P,
"mkdir failed: "..tostring(c))end end end end
function N.start()if X then return true end;O.info(P,"starting")M=at()N._cfg=M
aj,ak={},{}aq()L.init(Y)local a,b=L.load(Y)if not a then
O.error(P,"state load failed: "..tostring(b))
if L.blocked()then return false,"cannot use "..
Y..": "..tostring(L.blocked())end end;if
M.storage_node_address and not L._data.storage_node then
L.setStorageNode({address=M.storage_node_address})end
do
local c,d=pcall(require,"kernel.serialize")
U.init({state=L,serialize=c and d or nil,log=O,pool=M.storage_pool})R.setStore(U,c and d or nil)
if U.isPool()then
O.info(P,"public storage: a pool of "..#
U.members().." member(s)")elseif U.available()then
O.info(P,"public storage: "..
tostring(U.address()):sub(1,8))else
O.info(P,"public storage: none configured (assignments stay inline)")end end;do local c,d=pcall(require,"kernel.net.trust")if c then
V.init({trust=d})end end
ai=S.register({onRegister=function(c,d)
N._onRegister(c,d)end,onHeartbeat=function(c,d)N._onHeartbeat(c,d)end,onResult=function(c,d)
N._onResult(c,d)end,onResultChunk=function(c,d)N._onResultChunk(c,d)end,onAssignAck=function(c,d)
N._onAssignAck(c,d)end,onStatusRes=function(c,d)N._onStatusRes(c,d)end,onRelayFail=function(c,d)
N._onRelayFail(c,d)end,onPairInit=function(c,d)V.onPairInit(c,d)end})
Z=T.interval(M.heartbeat_sweep_interval,function()N._onHeartbeatSweep()end,"clusterd.hbsweep")
ac=T.interval(M.scheduler_tick_interval,function()N._onSchedulerTick()end,"clusterd.sched")
_=T.interval(M.status_snapshot_interval,function()N._onStatusSnapshot()end,"clusterd.status")
if U.isPool()and
(tonumber(M.storage_repair_interval)or 0)>0 then
aa=T.interval(M.storage_repair_interval,function()
pcall(U.repair)end,"clusterd.storerepair")end
L.onForget=function(c,d)R.releaseStored(c,d,true)end;R.keepStored(L)
ab=T.interval(1800,function()pcall(R.keepStored,L)end,"clusterd.storekeep")ag.bind(L,ao,R,N)X=true;O.info(P,"started")return true end
function N.stop()if not X then return true end;O.info(P,"stopping")if Z then
T.cancelTimer(Z)Z=nil end;if ac then T.cancelTimer(ac)ac=nil end;if _ then
T.cancelTimer(_)_=nil end;if ab then T.cancelTimer(ab)ab=nil end;if aa then
T.cancelTimer(aa)aa=nil end;S.unregister(ai)ai={}
local a,b,c=pcall(L.save,Y)if not a or b==false then
O.error(P,"final save failed: "..tostring(a and c or b))end;ag.unbind()N._cfg=nil
X=false;O.info(P,"stopped")return true end;function N.isRunning()return X end;function N.getConfig()return M end;function N.startPairing()return
V.startWindow()end
function N.closePairing()return V.closeWindow()end;function N.pairingInfo()return V.windowInfo()end;function N.pairingOpen()return
V.windowOpen()end
function N._onHeartbeatSweep()if not M then return end
local a=W.uptime()
for b,c in pairs(L._data.managers)do
local d=a- (c.last_heartbeat or a)local e=c.state
if d>M.heartbeat_offline_after and e~=an then
L.setManagerState(b,an)pcall(R.onManagerOffline,c.domain_id,L)elseif
d>M.heartbeat_degraded_after and e==am then L.setManagerState(b,ar)elseif
d<=M.heartbeat_degraded_after and e==ar then L.setManagerState(b,am)end end end
local function al(a)local c=R.pendingAssignments(L)
local b={compute_bound_in_flight=L.computeBoundInFlight(),host_thread_budget=M.host_thread_budget,uptime=a}
for e,d in ipairs(c)do b.compute_bound_in_flight=L.computeBoundInFlight()local f,g
if
d.state=="pending"then f,g=ao.pickDomain(d,L._data.managers,b)end
if f then local h,i=R.dispatch(d,f,L,S)if not h then
O.warn(P,string.format("dispatch %d failed: %s",d.assignment_id or-1,tostring(i)))end end;d.waiting=not f and g or nil end end
function N._onSchedulerTick()L.flush()if not M then return end;local a=W.uptime()al(a)
for c,b in
pairs(L._data.jobs)do
for e,d in pairs(b.assignments)do
if

d.state=="running"and(d.timeout or 0)>0 and a- (d.dispatched_at or a)>d.timeout then pcall(R.onAssignmentTimeout,e,L,S)end end end end
function N._onStatusSnapshot()
local a={time=W.uptime(),managers={active=0,degraded=0,draining=0,offline=0},jobs={pending=0,running=0,done=0,failed=0,cancelled=0},storage=nil,host_thread_budget=M and
M.host_thread_budget or nil,compute_bound_in_flight=L.computeBoundInFlight(),recent_events=L.recentEvents(10)}
for h,g in pairs(L._data.managers)do local i=g.state or an;a.managers[i]=
(a.managers[i]or 0)+1 end;for h,g in pairs(L._data.jobs)do local i=g.state or"pending"a.jobs[i]=
(a.jobs[i]or 0)+1 end
if
L._data.storage_node then local g=L._data.storage_node
a.storage={address=g.address,capacity_bytes=g.capacity,used_bytes=g.used,last_seen=g.last_seen}end;local f=require("kernel.serialize")local e=f.encode(a)
local b=ae..".tmp"aq()local c,d
if Q.writeFile then c,d=Q.writeFile(b,e)else local g;g,d=Q.open(b,"w")if g then
g:write(e)g:close()c=true end end;if not c then
O.warn(P,"status snapshot tmp write failed: "..tostring(d))return end
if Q.exists and Q.exists(ae)and
Q.remove then pcall(Q.remove,ae)end
if Q.rename then local g=pcall(Q.rename,b,ae)if not g then
O.warn(P,"status snapshot rename failed")end end end
local function au(a)local f=M and M.min_supported_protocol or"1.0"
local function b(h)
local i,j=tostring(
h or""):match("^(%d+)%.(%d+)$")return tonumber(i),tonumber(j)end;local c,d=b(a)local e,g=b(f)
if not c or not d then return false,"version_malformed"end;if not e then return true end
if c~=e then return false,"version_mismatch"end;if d<g then return false,"version_mismatch"end;return true end
function N._onRegister(b,a)local c=b.payload or{}
if not c.hostname or not c.profile or not
c.worker_count then
O.warn(P,"CLUSTER_REGISTER missing required fields from "..tostring(a))
S.sendRegisterAck(a,nil,false,"incomplete_register")return end;local f,d=au(c.cluster_protocol)
if not f then
O.warn(P,string.format("register rejected from %s: %s (their=%s, ours=%s)",tostring(a),d,tostring(c.cluster_protocol),tostring(
M and M.cluster_protocol)))
S.sendRegisterAck(a,nil,false,d,{master_protocol=M and M.cluster_protocol,min_supported_protocol=M and M.min_supported_protocol})return end
local e=L.withLock(function()return L.registerManager(a,c)end)
O.info(P,string.format("registered %s@%s as domain %d",c.hostname or"?",tostring(a):sub(1,8),e))N._welcome(a,e)end
function N._welcome(a,b)aj[a]=true
S.sendRegisterAck(a,b,true,nil,{heartbeat_interval=M and M.heartbeat_interval or 5,master_protocol=M and
M.cluster_protocol or"1.0",min_supported_protocol=M and M.min_supported_protocol or"1.0"})end
function N._onHeartbeat(b,a)local d=b.payload or{}
local e,f=L.updateManagerHeartbeat(a,d)
if not e then local g=W.uptime()
if
g- (ak[a]or-math.huge)>=60 then ak[a]=g
O.warn(P,"heartbeat from unknown "..tostring(a)..": "..
tostring(f).."; asking it to register")
pcall(S.sendRegisterAck,a,nil,false,"register_again")end;return end;local c=L.getManager(a)if c and not aj[a]then
N._welcome(a,c.domain_id)end
L.withLock(function()R.onHeartbeat(a,d,L)end)
if d.state==as and c and c.state~=as then
if
L.recentlyUndrained(a,3* (
tonumber(M and M.heartbeat_interval)or 5))then pcall(S.sendUndrain,a)else L.setManagerState(a,as)end elseif c and c.state==an then L.setManagerState(a,am)
L.pushEvent("manager_returned",{domain_id=c.domain_id})
O.info(P,"domain "..tostring(c.domain_id).." is heartbeating again; active")end;c=L.getManager(a)if c and c.state==ar then
L.setManagerState(a,am)end end
function N._onResult(b,a)local c=b.payload or{}if not c.assignment_id then
O.warn(P,"CLUSTER_RESULT missing assignment_id from "..
tostring(a))return end
L.withLock(function()
R.onResult(c.assignment_id,c,L,a)end)pcall(S.sendResultAck,a,c.assignment_id)if M then
al(W.uptime())end end
function N._onResultChunk(b,a)local c=b.payload or{}
if
not c.assignment_id or not c.chunk_idx or not c.chunk_total then return end;local d,e=true,nil
if R.wantsResult(c.assignment_id,L)then
d,e=L.withLock(function()return
R.onResultChunk(c.assignment_id,c.chunk_idx,c.chunk_total,c.data,c.final_stats,L,c.whole,a,c.attempt)end)end
if d or e~="incomplete"then
pcall(S.sendResultAck,a,c.assignment_id)if M then al(W.uptime())end end end
function N._onAssignAck(b,a)local c=b.payload or{}if not c.assignment_id then return end
if
c.accepted==false then
O.warn(P,string.format("manager %s rejected asn %s: %s",tostring(a):sub(1,8),tostring(c.assignment_id),tostring(c.reason)))
L.withLock(function()R.onRefused(c.assignment_id,a,c.reason,L)end)end end;function N._onStatusRes(b,a)
O.info(P,"status response from "..tostring(a):sub(1,8))end
function N._onRelayFail(a,b)local c=a.payload or{}
L.pushEvent("relay_fail",{reason=c.reason,failed_at=c.failed_at,original_dest=c.original_dest,original_inner_type=c.original_inner_type})
O.warn(P,string.format("RELAY_FAIL reason=%s at=%s (inner=%s)",tostring(c.reason),tostring(c.failed_at),tostring(c.original_inner_type)))end;return N