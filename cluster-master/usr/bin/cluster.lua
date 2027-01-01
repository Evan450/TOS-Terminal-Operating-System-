local B,D;do local a,b=pcall(require,"term")B=a and b or nil
local c,d=pcall(require,"event")D=c and d or nil end
local z={}local function y(a)
io.stderr:write("cluster: "..tostring(a).."\n")os.exit(1)end
local H="clusterd is not running. Start it with: service start clusterd"
local J=H.." (if it is running, update TOS: this one is too old)"
local function Q(a,...)if type(ipc)~="table"then y(J)end
local b=table.pack(ipc.call("cluster",a,...))
if b[1]==nil then local c=tostring(b[2])if c=="not running"or
c:find("not started",1,true)then y(H)end;y(c)end;if b[1]==false then y(b[2])end;return table.unpack(b,2,b.n)end
local A=setmetatable({},{__index=function(b,a)local c=function(...)return Q(a,...)end;b[a]=c;return c end})local E;local function R()E=E or A.now()return E end
local function K(a)if not a then return"-"end
local c=R()local b=math.floor(c-a)if b<0 then return"-"end
if b<60 then return b.."s ago"end
if b<3600 then return math.floor(b/60).."m ago"end;return math.floor(b/3600).."h ago"end
local function L(a,b)a=tostring(a or"")if#a>=b then return a:sub(1,b)end;return a..string.rep(" ",b-#
a)end
local function M(a,b)a=tostring(a or"")if#a>=b then return a:sub(-b)end;return
string.rep(" ",b-#a)..a end
local function S(a,b)
if b.key=="workers"then local c=a.last_snapshot;if not c then return"-/-"end
return tostring(
a.busy or c.workers_busy or 0).."/"..
tostring(c.workers_active or 0)elseif b.key=="queue"then
return a.last_snapshot and
tostring(a.last_snapshot.queue_depth or 0)or"-"elseif b.key=="storage"then local c=a.storage or{}local d=c.external_type or"-"return
tostring(d):sub(1,6)elseif b.key=="submitted_at"then return K(a.submitted_at)end;return a[b.key]end
local function F(a,b)if not a or#a==0 then print("(no entries)")return end
local c={}for f,e in ipairs(b)do
local g=(e.align=="right")and M or L
c[#c+1]=g(e[2]or e.header,e[3]or e.width or 10)end
print(table.concat(c,"  "))local d={}for f,e in ipairs(b)do
d[#d+1]=string.rep("-",e[3]or e.width or 10)end
print(table.concat(d,"  "))
for f,e in ipairs(a)do local g={}
for f,h in ipairs(b)do
local i={key=h[1]or h.key,align=h[4]or h.align}local j=(i.align=="right")and M or L
g[#g+1]=j(tostring(
S(e,i)or"-"),h[3]or h.width or 10)end;print(table.concat(g,"  "))end end
local function C(a,b)if not a then print("(nil)")return end;local c={}if b then
for e,d in ipairs(b)do if a[d]~=nil then
print(string.format("%-20s %s",
d..":",tostring(a[d])))c[d]=true end end end
for e,d in pairs(a)do if

not c[e]and type(d)~="table"and type(d)~="function"then
print(string.format("%-20s %s",e..":",tostring(d)))end end end
function z.status(a)local b=A.status()
if not b then y("daemon not responding")end
print(string.format("Managers:  %d active   %d degraded   %d draining   %d offline",b.managers.active or 0,
b.managers.degraded or 0,b.managers.draining or 0,b.managers.offline or 0))
print(string.format("Jobs:      %d pending  %d running    %d done       %d failed   %d cancelled",b.jobs.pending or 0,
b.jobs.running or 0,b.jobs.done or 0,b.jobs.failed or 0,b.jobs.cancelled or 0))
if b.storage and b.storage.kind=="pool"then
print(string.format("Storage:   a pool of %d member(s)",
# (b.storage.members or{})))elseif b.storage then local c=b.storage.used_bytes or 0
local d=b.storage.capacity_bytes or 0
print(string.format("Storage:   configured, %d / %d bytes used",c,d))else print("Storage:   not configured")end
print(string.format("Budget:    host_thread_budget=%s, in_flight=%d",tostring(b.host_thread_budget),
b.compute_bound_in_flight or 0))end
function z.managers(a)
if a[1]then
local c=tonumber(a[1])or y("invalid domain_id: "..a[1])local b=A.getManager(c)
if not b then y("no such domain: "..c)end
C(b,{"hostname","domain_id","state","profile","worker_count","master_path","last_heartbeat","cluster_protocol","software_version"})if b.storage then print("storage:")C(b.storage)end
if
b.last_snapshot then print("last snapshot:")C(b.last_snapshot)end else local b=A.listManagers()
F(b,{{"domain_id","DOM",5,"right"},{"hostname","HOSTNAME",16,"left"},{"state","STATE",10,"left"},{"profile","PROFILE",8,"left"},{"workers","WORKERS",10,"left"},{"queue","QUEUE",6,"right"},{"storage","STOR",6,"left"}})end end
local function T(a,b)local d={}local function c(g,f)f=tostring(f):gsub("%s+"," ")if#f>100 then f=f:sub(1,97)..
"..."end
d[#d+1]="  "..g..": "..f end
local function e(f)if
type(f)~="table"then return tostring(f)end;local g=0;for h in pairs(f)do g=g+1 end;return
"(a table, "..g.." entries)"end
for g,f in ipairs(b)do local i=tostring(f.assignment_id)local h=
type(f.result)=="table"and f.result or{}
local k=
type(h.output_inline)=="table"and h.output_inline or{h.output_inline}
local l=type(h.errors)=="table"and h.errors or{h.errors}local m,j={},{}for g,n in ipairs({k,l})do
for o in pairs(n)do if type(o)=="number"and not m[o]then
m[o]=true;j[#j+1]=o end end end
table.sort(j)if h.output_ref then
c(i,("%.1f KB on Public storage; `cluster result %d %s` shows it"):format((
h.output_bytes or 0)/1024,a,i))end;for g,n in ipairs(j)do if
k[n]~=nil then c(i.."."..n,e(k[n]))end
if l[n]~=nil then c(i..
"."..n,"FAILED: "..e(l[n]))end end
if
f.state=="pending"and f.refused_reason then
c(i,"waiting, a Manager said no: "..f.refused_reason)elseif f.state=="pending"and f.waiting then
c(i,"waiting: "..tostring(f.waiting))elseif f.reason and#j==0 then c(i,"gave up: "..f.reason)end end;if#d==0 then return end;print("")print("Results:")
for g,f in ipairs(d)do print(f)end end
function z.jobs(a)
if a[1]then
local c=tonumber(a[1])or y("invalid job_id: "..a[1])local b=A.getJob(c)
if not b then y("no such job: "..c)end
C(b,{"job_id","state","submitted_by","compute_profile","retry_policy","timeout","result_sink","storage_preference"})print("")print("Assignments:")
F(b.assignments_list or{},{{"assignment_id","AID",5,"right"},{"state","STATE",12,"left"},{"attempts","ATT",4,"right"},{"assigned_to","MGR",18,"left"},{"dispatched_at","START",12,"left"}})T(c,b.assignments_list or{})else local b=A.listJobs()
F(b,{{"job_id","JOB",5,"right"},{"state","STATE",11,"left"},{"submitted_by","USER",10,"left"},{"submitted_at","AT",12,"left"},{"assignments","A",7,"left"}})end end
function z.result(a)local e="usage: cluster result <job_id> [assignment]"
local b=tonumber(a[1])or y(e)
local f=a[2]and(tonumber(a[2])or y(e))local g=require("serialization")local c=A.getJob(b)if not c then
y("no such job: "..b)end;local d=0
for i,h in ipairs(c.assignments_list or{})do
local j=h.result
if
type(j)=="table"and(not f or h.assignment_id==f)then local k=j.output_inline
if j.output_ref then
local m,o=A.resultText(b,h.assignment_id)if not m then
y(("the result of assignment %s: %s"):format(tostring(h.assignment_id),tostring(o)))end;local n
k,n=g.unserialize(m)if k==nil then
y("the stored result cannot be read: "..tostring(n))end end;if type(k)~="table"then k={k}end;local l={}
for m in pairs(k)do l[#l+1]=m end
table.sort(l,function(m,n)return
(tonumber(m)or 0)< (tonumber(n)or 0)end)
for i,m in ipairs(l)do
print(("== %s.%s"):format(tostring(h.assignment_id),tostring(m)))
print(type(k[m])=="string"and k[m]or g.serialize(k[m]))d=d+1 end end end;if d==0 then
print("No results yet: job "..b.." is "..tostring(c.state))end end
function z.storage(a)local b=A.storageStatus()if not b then
print("Public storage: not configured")return end
if b.kind=="pool"then
print(string.format("Public storage: a pool of %d member(s)",
# (b.members or{})))local c={}for e,d in ipairs(b.members or{})do
c[#c+1]={address=d.address,free=
d.free_bytes and tostring(d.free_bytes)or"?"}end
F(c,{{"address","MEMBER",36,"left"},{"free","FREE",10,"right"}})return end
C(b,{"address","used_bytes","capacity_bytes","last_seen"})end
function z.submit(a)
local b=a[1]or y("usage: cluster submit <job-file>")if type(ipc)~="table"then y(J)end
local e,h=ipc.call("cluster","may","submit")if e==nil then y(H)end;if not e then y(h)end;local c,i=io.open(b,"r")if not c then
y(
"cannot read "..b..": "..tostring(i))end;local j=c:read("*a")c:close()
local f,k=load(j,"="..b,"t")if not f then
y("job file failed to load: "..tostring(k))end;local l,d=pcall(f)if not l then
y("job file threw: "..tostring(d))end;if type(d)~="table"then
y("job file must return a table")end;local g,m=A.submit(d)if not g then
y(tostring(m))end
print("Submitted job "..tostring(g))end
function z.cancel(a)
local b=tonumber(a[1])or y("usage: cluster cancel <job_id>")local c,d=A.cancelJob(b)if not c then y(tostring(d))end;print(
"Cancelled job "..tostring(b))end
function z.retry(a)
local c=tonumber(a[1])or y("usage: cluster retry <job_id>")local b,d=A.retryJob(c)if not b then y(tostring(d))end;print(
"Retried as job "..tostring(b))end
function z.drain(a)
local b=tonumber(a[1])or y("usage: cluster drain <domain_id>")local c,d=A.drainManager(b)if not c then y(tostring(d))end;print(
"Draining domain "..tostring(b))end
function z.undrain(a)
local b=tonumber(a[1])or y("usage: cluster undrain <domain_id>")local c,d=A.undrainManager(b)
if not c then y(tostring(d))end
print("Domain "..tostring(b).." active")end
function z.forget(a)
local b=tonumber(a[1])or y("usage: cluster forget <domain_id>")local c,d=A.forgetManager(b)if not c then y(tostring(d))end;print(
"Forgot domain "..tostring(b))end
function z.pair(a)local b=a[1]or"start"
if b=="start"then local c,d=A.startPairing()if not c then
y(
"pair start failed: "..tostring(d or"unknown"))end
print("Pairing window open.")print("")print("  Code: "..c.code)print("")
print(string.format("Expires in %d seconds. On each Manager run:",math.floor(c.expires_in)))
print("  cluster-manager pair <master-addr> "..c.code)print("")
print("Use `cluster pair status` to check progress, `cluster pair close` to end.")elseif b=="status"then local c=A.pairingInfo()if not c then
print("No pairing window open.")return end
print(string.format("Pairing window open: %d seconds remaining",math.floor(c.expires_in)))
print(string.format("Managers paired so far: %d",c.paired or 0))elseif b=="close"then if A.closePairing()then print("Pairing window closed.")else
print("No pairing window was open.")end else
print("Usage: cluster pair [start|status|close]")
print("  start   open a 5-minute pairing window and print the code")
print("  status  show remaining time + how many managers paired")print("  close   close the active window early")end end
function z.watch(a)
if not B or not B.clear then y("watch requires a terminal")end;local b=1.0;local d=8;for f=1,#a do
if a[f]=="--interval"and a[f+1]then
b=tonumber(a[f+1])or 1.0 elseif a[f]=="--events"and a[f+1]then d=tonumber(a[f+1])or 8 end end;if
b<0.2 then b=0.2 end;if b>60 then b=60 end;local e=print;print=function(f)
B.write(tostring(f or"").."\n")end;local function c(f)
print(
string.format("── %s ",f)..string.rep("─",56-#f))end
print("Watching cluster. Refresh = "..
b.."s. Press 'q' to quit.")
while true do B.clear()E=nil;local f=A.status()local g=f.managers or{}
local h=f.jobs or{}
print(string.format("Cluster | mgrs: active=%d degr=%d drain=%d off=%d | jobs: pend=%d run=%d done=%d fail=%d | cb_in_flight=%d budget=%s",
g.active or 0,g.degraded or 0,g.draining or 0,g.offline or 0,h.pending or 0,h.running or 0,
h.done or 0,h.failed or 0,f.compute_bound_in_flight or 0,tostring(f.host_thread_budget or"?")))
if f.storage and f.storage.kind=="pool"then local k={}
for m,l in
ipairs(f.storage.members or{})do k[#k+1]=tostring(l.address):sub(1,8)end
print("Storage | pool: "..table.concat(k," "))elseif f.storage then
print(string.format("Storage | %s used=%s/%s last_seen=%s",f.storage.address and
f.storage.address:sub(1,8).."..."or"?",tostring(
f.storage.used_bytes or"?"),tostring(f.storage.capacity_bytes or"?"),tostring(
f.storage.last_seen or"?")))end;print("")c("Managers")z.managers({})print("")
c("Recent jobs")z.jobs({})print("")c("Events (newest last)")local i=
A.recentEvents(d)or{}
if#i==0 then print("  (no recent events)")else
for l,k in
ipairs(i)do local m=""
if type(k.detail)=="table"then local n={}for o,p in pairs(k.detail)do n[#n+1]=o..
"="..tostring(p)end;m=" "..
table.concat(n," ")end
print(string.format("  [%.1fs] %s%s",k.time or 0,tostring(k.kind),m))end end;print("")
print("  q=quit | --interval Ns | --events N")local j=false
if D and D.pull then local l,m,k=D.pull(b,"key_down")if l=="key_down"and
(k==113 or k==81)then j=true end end;if j then break end end;print=e;if B and B.clear then B.clear()end end
function z.config(a)
if a[1]=="set"then local b,d=a[2],a[3]if not b or d==nil then
y("usage: cluster config set <key> <value>")end;local e,c=A.setConfig(b,d)if not e then
y(tostring(c))end
if c and c.restart_required then
print("Set "..
b.."; restart required for the change to take effect.")else print("Set "..b..".")end else local b=A.getConfig()C(b)end end
function z.log(a)local c=tonumber(a[1])or 20;local b=A.recentEvents(c)
if not b or
#b==0 then print("(no recent events)")return end
for e,d in ipairs(b)do local f=""
if type(d.detail)=="table"then local g={}for h,i in pairs(d.detail)do g[#g+1]=h.."="..
tostring(i)end;f=" "..
table.concat(g," ")end
print(string.format("[%s] %s%s",K(d.time),tostring(d.kind),f))end end
local U={status=z.status,managers=z.managers,jobs=z.jobs,result=z.result,storage=z.storage,submit=z.submit,cancel=z.cancel,retry=z.retry,drain=z.drain,undrain=z.undrain,forget=z.forget,watch=z.watch,config=z.config,log=z.log,pair=z.pair}
local function N()print("Usage: cluster <subcommand> [args...]")
print("Subcommands:")print("  status                Cluster summary")
print("  managers [domain_id]  List managers / show one")
print("  jobs [job_id]         List jobs / show one")
print("  result <job_id> [n]   Results in full, of one assignment or all")
print("  storage               Public storage status")print("  submit <file>         Submit a job")
print("  cancel <job_id>       Cancel a running job")
print("  retry <job_id>        Retry a failed job")
print("  drain <domain_id>     Drain a manager (stop new work)")
print("  undrain <domain_id>   Resume a drained manager")
print("  forget <domain_id>    Remove an offline manager")print("  watch                 Live dashboard")
print("  config [set k v]      View or edit config")
print("  log [n]               Show recent cluster events")print("  pair [start|status|close]")
print("                        Trust-bootstrap helper for new Managers")os.exit(0)end;local O={...}local I=table.remove(O,1)if not I then N()end;local P=U[I]
if not P then io.stderr:write(
"unknown subcommand: "..I.."\n")N()end;local V,G=pcall(P,O)
if not V then if type(G)=="table"or G=="interrupted"then
error(G,0)end
io.stderr:write("cluster: "..tostring(G).."\n")os.exit(1)end