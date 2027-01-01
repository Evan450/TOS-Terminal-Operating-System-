
local ac,az,Z,ak,aA,aB,ar="foreman","manage","orders","refused","service","sign-on","string"local W={}W.VERSION="1.0.0"local as,ah=2,3
local al={[0]="GUEST",[1]="USER",[2]="ADMIN",[3]="ROOT"}local ad=ac;local at="/etc/foreman.cfg"local ai="/var/foreman"
local am={needs="either",tier=as,idle_minutes=15,log_kb=128,history=400,results=20}
local aC={status={open=true},signOn={open=true,changes=true},signOff={open=true},people={role=az,root=true},enroll={root="only",changes=true},remove={root="only",changes=true},code={role="watch",changes=true},log={role="watch",root=true},logCheck={role=az,root=true},orders={mod=Z,role="watch",root=true},jobs={mod=Z,role="watch",root=true},job={mod=Z,role="watch",root=true},schedules={mod=Z,role="watch",root=true},start={mod=Z,role="work",changes=true},stop={mod=Z,role="work",changes=true},schedule={mod=Z,role="work",changes=true},unschedule={mod=Z,role="work",changes=true},orderAdd={mod=Z,root="only",changes=true},orderRemove={mod=Z,root="only",changes=true},ask={mod="ask",role="watch",changes=true},confirm={mod="ask",role="watch",changes=true},deny={mod="ask",role="watch"},report={mod="report",role="watch",root=true},model={mod="model",role="watch",root=true},train={mod="train",role=az,root=true,changes=true}}local Q={}local T={}local ae=false;local an={}local S={}local af={}local X,R;local au,U;local _={}local Y={}
local function aa(a)
local b="foreman."..a;local c=require(b)package.loaded[b]=nil;return c end
local function V(a,b,c,d)return
X.append({kind=a.kind,who=a.name,account=a.account,shown=a.shown,seat=a.seat,verb=b,answer=c,what=d})end;local ag={kind="system"}local function av()return(Q.clock())end;local function aD(a)return math.floor(
a/60+0.5)end
local function ab(a,b)local c=S[a]
if not c then return end;S[a]=nil
local e=V(c,"sign-off","done",("%s, after %d min"):format(b,aD(Q.uptime()-c.since)))local d=R.find(c.key)if d then d.mark,d.seen=e or X.last(),av()
R.save()end end
local function aj(a)local b=a and S[a]if not b then return nil end;local c=R.find(b.key)if not c then
ab(a,"taken off the roster")return nil end;if
Q.uptime()-b.last>T.idle_minutes*60 then ab(a,"not used")return nil end
b.role=c.role;return b end
local function aw(a)local b=R.unlooked(a)if b>0 then
V(ag,aB,ak,b..
(b==1 and" more try"or" more tries")..", during the wait")end end
local function ax()aw()local a={}for b in pairs(S)do
if not Q.alive(b)then a[#a+1]=b else aj(b)end end;for c,b in ipairs(a)do
ab(b,"the TOS session ended")end end
local function ao(a,b)
return
{name=a.name,role=a.role,account=a.account,shown=a.shown,seat=a.seat,since=Q.uptime()-a.since,idle_left=T.idle_minutes*60-
(Q.uptime()-a.last),here=b~=nil and S[b]==a}end
function Y.status(b,a)local c=S[a or""]local e=false
if Q.api then e=pcall(Q.api.status)end
local d={version=W.VERSION,needs=U.needsText(U.needs(T.needs)),people=R.count(),cluster_up=e,idle_minutes=T.idle_minutes,shifts={},shift=c and ao(c,a),entries=X.last()}
if b.tier>=ah or
(c and U.ROLES[c.role]>=U.ROLES.manage)then for g,f in pairs(S)do
d.shifts[#d.shifts+1]=ao(f,a)end
table.sort(d.shifts,function(f,g)return f.since>g.since end)end;return d end
local function ap()if not Q.component then return{}end;if not
Q.component.list("tape_drive")()then return{}end;return
aa("card").all({component=Q.component,crypto=Q.crypto,secret=Q.fs.readFile("/var/pkg/secrets/tape-authenticator")})end;local ay="Not signed on: that name, code and card do not go together."
function Y.signOn(a,b,c,d)
if not b then return nil,
"This has to be done at a seat somebody is logged in at."end;if c~=nil and type(c)~=ar then c=nil end
if type(d)~=ar then d=""end;local g;for k,j in ipairs(ap())do
if not g or(j.valid and not g.valid)then g=j end end
local f,e=R.try({name=c,account=a.account,seat=a.seat,code=d:sub(1,200),card=g})
if not f then
if not e.unasked then
V({kind="person",name=e.known,account=a.account,seat=a.seat},aB,ak,(e.known and""or
"no such name; ").."tried with "..e.tried)end
if e.wait and e.wait>0 then return nil,

(e.unasked and"Too many wrong tries. "or ay.." ").."Try again in "..e.wait.." s."end
return nil,
e.tried=="nothing"and"Not signed on: no code was typed and no card is in the drive."or ay end
if S[b]then ab(b,"another sign-on at this seat")end;local i=Q.uptime()
local h={kind="person",key=f.name:lower(),name=f.name,role=f.role,account=a.account,shown=e,seat=a.seat,since=i,last=i,mark=f.mark or 0,seen=f.seen}S[b]=h
f.mark,f.seen=V(h,aB,"done","role "..f.role)or X.last(),av()R.save()return ao(h,b)end
function Y.signOff(b,a)
if not S[a or""]then return nil,"Nobody is signed on at this seat."end;local c=S[a].name;ab(a,"signed off")return{name=c}end;function Y.people()return R.list()end
function Y.enroll(b,c,a)if type(a)~="table"then
return nil,"nothing to enroll"end;local f,j;local g=a.card=="off"
local h=R.find(tostring(a.name))local k=h and h.card;if g and not k then
return nil,tostring(a.name).." has no card"end;if g then f=false end
if a.card and not g then
for n,m in
ipairs(ap())do if m.valid then f,j=m.id,m.label;break end end;if not f then
return nil,"No card made on this machine is in a drive. Make one with tape-auth init, then enroll again."end end
local d,i=R.enroll({name=a.name,role=a.role,needs=a.needs,code=a.code,card=f,by=b.name or b.account})if not d then V(b,"enroll",ak,i)return nil,i end
local e={d.name,"role "..d.role}if a.needs then e[#e+1]="needs "..d.needs end;if a.code then
e[#e+1]="new code"end;if f then e[#e+1]="card '"..j.."'"end;if g then e[#
e+1]="card taken off"end
V(b,i and"enroll"or"change","done",table.concat(e,", "))
local l=a.code and h and h.hash and"root changed their code"or
k and d.card~=k and"root changed their card"for m,n in pairs(S)do if l and n.key==d.name:lower()and m~=c then
ab(m,l)end end;return
{name=d.name,role=d.role,new=i,label=j,off=g,out=
R.lacks(d)~=nil,needs=U.needsText(U.needs(T.needs,d.needs))}end
function Y.remove(a,c,b)local d,e=R.remove(tostring(b))if not d then return nil,e end
V(a,"remove","done",d.name)
for f,g in pairs(S)do if g.key==d.name:lower()then aj(f)end end;aa(Z).dropFor(_,d.name:lower(),d.name)return
{name=d.name}end
function Y.code(a,d,b,c)local f
if not R.find(a.key).hash then for d,i in ipairs(ap())do
if i.valid then f=f or i end end end
local e,g,h=R.setCode(a.key,c,{old=b,seat=a.seat,card=f})if not h then
V(a,"code",e and"done"or ak,e and"changed their own code"or g)end;if not e then return nil,g end;return
{name=e.name}end
function Y.log(b,c,a)a=type(a)=="table"and a or{}
local e=
not(b.tier>=ah or
U.ROLES[b.role]>=U.ROLES.manage)and b.key or nil;local f,h=Q.clock()local d=tonumber(a.ago)
local i=X.read({n=a.n,before=tonumber(a.before),who=
e or(
type(a.who)==ar and a.who:lower())or nil,accounts=not e,since=d and f and f-d,since_game=d and(h or 0)-d*72})return{list=i,own=e~=nil,tz=Q.tz(),last=X.last()}end
function Y.logCheck(a)local b=X.check()
V(a,"log check",b.ok and"done"or"failed",b.ok and
(b.entries.." entries, unbroken")or table.concat(b.problems,"; "))return b end
local function aq(b,c,a)local f=tostring(b.token)..c;local d=af[f]local e=Q.uptime()if d and
e-d.at<60 then d.n=d.n+1;return false,a end;for g,h in pairs(af)do if e-h.at>=
600 then af[g]=nil end end
V(b,c,ak,a..
(
d and d.n>0 and(" ("..d.n.." more before)")or""))af[f]={at=e,n=0}return false,a end
function W.endpoint(b,a,...)local d=aC[a]
if not d then return false,"unknown call: "..tostring(a)end;local e=tonumber(b and b.tier)or 0;if e<T.tier then
return false, ("permission denied (need %s, have %s)"):format(
al[T.tier]or T.tier,al[e]or e)end;local g,j=Q.seat()
local c=aj(g)if c then c.tier,c.account,c.token=e,b.user,g else
c={kind="account",account=b.user,seat=j,tier=e,token=g}end
local h=e>=ah and d.root~=nil;if d.root=="only"and not h then
return aq(c,a,"Only root may do that.")end
if not d.open and not h then if not c.key then return
aq(c,a,"Sign on first: foreman sign-on")end
if U.ROLES[c.role]<
U.ROLES[d.role]then return
aq(c,a,("That needs the role %s; yours is %s."):format(d.role,c.role))end end;if d.changes then local f,k=X.ready()
if not f then return false,
"Not done: the log cannot be written ("..tostring(k)..")."end end;if c.key and
a~="status"then c.last=Q.uptime()end;if d.mod and
Q.free()<160*1024 then Q.reclaim()end;local i=
d.mod and aa(d.mod)[a]or Y[a]
if d.mod then return true,i(_,c,...)end;return true,i(c,g,...)end
function W.loadConfig(a)local b={}for e,f in pairs(am)do b[e]=f end
local c=Q.fs.readFile(a or at)
local d=type(c)==ar and Q.serialize.decode(c)or nil
if type(d)=="table"then for e,f in pairs(d)do if
am[e]~=nil and type(f)==type(am[e])then b[e]=f end end elseif c then
Q.log.warn(ad,(
a or at).." did not read; using the defaults")end
if not U.NEEDS[b.needs]then
Q.log.warn(ad,"needs must be code, tape, either or both; asking for both until it is")b.needs="both"end;b.tier=math.max(as,math.min(b.tier,ah))
b.idle_minutes=math.max(1,math.min(b.idle_minutes,600))
b.results=math.floor(math.max(1,math.min(b.results,100)))
b.history=math.floor(math.max(40,math.min(b.history,1000)))return b end
local function aE(a)
return
function()local b=a and a.current and a.current()if
not b or not b.token then return nil,"no seat"end;return b.token,"screen "..
tostring(b.display or 1)end end
function W.start(a)if ae then return true end;a=a or{}
local function b(l,m)if a[l]~=nil then return a[l]end
local n,o=pcall(require,m)return n and o or nil end
Q={fs=b("fs","kernel.fs"),serialize=b("serialize","kernel.serialize"),crypto=b("crypto","kernel.crypto"),log=b("log","kernel.log"),event=b("event","kernel.event"),ipc=b("ipc","kernel.ipc"),proc=b("proc","kernel.process"),users=b("users","kernel.users"),component=b("component","component"),api=b("api","cluster.api")}local g=a.computer or require("computer")
Q.uptime,Q.free=g.uptime,
g.freeMemory or function()return math.huge end
Q.reclaim=function()local m,l=pcall(require,"kernel.hal")
return
m and type(l)=="table"and l.reclaim~=nil and l.reclaim()end
if not Q.api then return false,"cluster-master is not installed (no cluster.api)"end;if not(Q.ipc and Q.users and Q.proc)then return false,
"this TOS is too old; update it"end;Q.seat=a.seat or
aE(Q.proc)
Q.pause=a.pause or function(l)return
Q.proc.pause~=nil and Q.proc.pause(l)end
Q.spawn=a.spawn or
function(l,m)return
Q.proc.spawn(l,m,{inherit=false,source=aA,priority=8,signalInterest={ac},principal=Q.users.kernelSession and Q.users.kernelSession()})end
Q.store=a.store or
function()local m,l=pcall(require,"cluster.store_client")return m and type(l)==
"table"and l or nil end
Q.ai=a.ai or function()return package.loaded["ai.exec"]end;Q.alive=a.alive or
function(l)return Q.users.getSession(l)~=nil end
Q.tz=a.tz or
function()local l=_G._TOS and
_G._TOS.config;return
tonumber(l and l.get and l.get("timezone"))or 0 end;local c,e=nil,nil
local h,i=a.hostTime or Q.fs.hostTime,a.time or os.time
Q.clock=function()local l=Q.uptime()
if not c or l-c>30 then c,e=l,h and h()end
return e and e+math.floor(l-c),math.floor(i())end;au,U=aa("journal"),aa("people")
T=W.loadConfig(a.config_path)
X=au.new({fs=Q.fs,crypto=Q.crypto,dir=ai.."/log",max_kb=T.log_kb,key_path="/var/pkg/secrets/foreman",clock=Q.clock,yield=Q.proc.yieldCooperative,warn=function(l)
Q.log.warn(ad,l)end})local f,d=X.open()if not f then return false,d end
R=U.new({fs=Q.fs,serialize=Q.serialize,crypto=Q.crypto,uptime=Q.uptime,path=ai.."/people.dat",needs=function()return
T.needs end})f,d=R.load()
if not f then
local l=Q.fs.setAside and Q.fs.setAside(ai.."/people.dat")
V(ag,"roster","failed",d.. (l and("; kept as "..l)or""))Q.log.error(ad,d)end;S,af={},{}
_={d=Q,cfg=T,J=X,P=R,note=V,use=aa,dir=ai,SYSTEM=ag,roles=U.ROLES,shiftOf=aj}_.W=aa("watch").new(_)_.W.open()
local j,k=Q.ipc.register(ac,W.endpoint,ac)if not j then return false,k end
an={Q.event.interval(10,ax,ac),Q.event.interval(2,_.W.tick,ac)}ae=true
V(ag,aA,"started",("version %s, needs %s, tier %s, %d on the roster"):format(W.VERSION,T.needs,al[T.tier],R.count()))
Q.log.info(ad,("up: %d people, log at entry %d"):format(R.count(),X.last()))return true end
function W.stop()if not ae then return true end;local a={}for b in pairs(S)do a[#a+1]=b end;for c,b in
ipairs(a)do ab(b,"the Foreman stopped")end
aw(true)V(ag,aA,"stopped")
for c,b in ipairs(an)do Q.event.cancelTimer(b)end;an={}Q.ipc.unregister(ac,ac)ae=false;return true end;function W.isRunning()return ae end
W._internal={ctx=function()return _ end,shifts=function()return S end,sweep=ax}return W