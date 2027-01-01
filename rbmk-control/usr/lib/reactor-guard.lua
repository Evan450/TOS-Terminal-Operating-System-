local aL,aw,aM="danger","string","wanted"local Y=require("rbmk.guard")
local aB=require("rbmk.core")local X={}local aa="reactor-guard"local ak="/etc/reactor-guard.cfg"
local aj="/var/lib/reactor-guard.dat"local aN,aO=30,10;local aE=30;local aF=60;local ad,af,ab,_,ac;local Z,aC,W=nil,{},nil;local ag,ax=false,nil
local al,ay,am={},nil,nil;local an=0;local ao={}local az,as,aG;local aD=false;local ap=nil
local function aq(...)for a=1,select("#",...)do
local c,b=pcall(require,(select(a,...)))if c and b then return b end end end;local function aA(b)return tostring(b):sub(1,8)end
local at={silent="the operator agent went silent",hold_max="the setpoint had stood for its longest time",off="the agent was switched off here",stopped="reactor-guard was stopped",controller="the controller was stopped",restart="this machine restarted under a setpoint",scram="the reactor was scrammed",by_hand="somebody put the rods in by hand",no_rods="no rod of that group is left"}
X.OFF={switch="switched off here",by_hand="somebody put the rods in by hand",scram="the reactor was scrammed before this machine restarted",damaged=aj..
" could not be read: look at the rods first"}X.WHY=at;local aH
local function ar()
local a=package.loaded["rbmk-controld"]or aq("rbmk-controld")
if type(a)~="table"or not a.moveRods then return nil end;if aH~=a then
a.setDeadman(function(b,c)X.poll(b,c)end)aH=a end;return a end
local function au(a,b)local c=aq("kernel.notify")if c and c.post then
pcall(c.post,{from="reactor",title="Reactor",message=a,style=b,ttl=600})end end
local function aI(a)if not(Z and Z.announce)then return end
local c,b=pcall(require,"intercom")if c and type(b)=="table"and b.announce then
pcall(b.announce,{text=a,severity="warn"})end end;local function ah(a)
return string.format("%d%%",math.floor(a*100+0.5))end
local function ai(a)local c=W and Y.record(W,a)if
c==az and not as then return true end;local e,d,b=true,true,nil
if c then if ac.exists and not
ac.exists("/var/lib")and ac.makeDirectory then
pcall(ac.makeDirectory,"/var/lib")end
e,d,b=pcall(ac.writeFileAtomic or ac.writeFile,aj,c)elseif ac.exists(aj)then e,d,b=pcall(ac.remove,aj)end;if e and d then az,as=c,nil;return true end;b=tostring(b or d)if as~=b then
_.warn(aa,
"could not write "..
aj.." ("..
b.."): if this machine restarts now, the rods stay where the agent put them")end
as,aG=b,ab.uptime()return false,b end
local function aJ(a)if not ac.exists(aj)then return end
local d,e=pcall(ac.readFile,aj)az=d and e or""local c=Y.readRecord(az)
local b=Y.newState(a,"0")b.sp,b.off=c.sp,c.off or c.scram and"scram"
if b.sp then b.sp.rods=
b.sp.rods or a.rods or"all"end;aD=c.scram==aM;if c.damaged then
_.error(aa,aj..
" could not be read: the agent may have had rods out, so they go in. It is off until `rbmk guard on`")end;return b end
function X.poll(a,b)local g=ar()if not(g and W)then return end;if aD and not b then aD=false
g.requestScram("a SCRAM from before this machine restarted had not been carried out")end;local e=W.sp;local f=g.reading(e and
e.rods)local h=f.scram and
(f.scrammed and"done"or aM)or nil;if
h~=W.scram and not b then W.scram=h;ai()end
if as and a-aG>=aE then ai()end;if ap then X.checkIn(g,a)end;if not e then return end;if b then
Y.failed(W,"controller")end;local d=Y.due(Z,W,f,a)if not d then return end
if d.act=="revert"then
local i,c,j=g.moveRods(e.rods,d.level,
"putting the agent's rods back: ".. (at[d.why]or d.why))
if c=="no_reading"and
(not f.fresh or(f.unread or 0)>0)then d.level=0
i,c,j=g.moveRods(e.rods,0,"putting the agent's rods in, unseen: ".. (at[d.why]or
d.why))end
if i then Y.ended(W,d.why,d.level,a)
ap={rods=e.rods,level=d.level,due=a+aF,times=0}am,an=nil,0;ai()
local l="Control rods going in to "..ah(d.level).." out: "..
(at[d.why]or d.why).."."_.warn(aa,l)if d.why~="off"and d.why~="stopped"then
au(l,"warn")end;aI(l)return end;Y.failed(W,d.why)an=
(f.fresh and not f.rods and
(f.unread or 0)==0)and an+1 or 0
if an>=10 then Y.ended(W,"no_rods",
nil,a)am,an=nil,0;ai()
local l="The agent had "..aB.rodsName(e.rods)..
" at "..
ah(e.level).." out, and no such rod is left to put back. Look at the rods."_.error(aa,l)au(l,aL)return end;if am and a-am<aE then return end;am=a
local k="The rods could NOT be put back in ("..tostring(j or c)..
"). Trying again every poll."_.error(aa,k)au(k,aL)if ab.beep then pcall(ab.beep,1400,0.2)
pcall(ab.beep,1000,0.4)end;return end;Y.ended(W,d.why,nil,a)am,an=nil,0;if d.act=="yield"then
W.enabled,W.off=false,"by_hand"end;ai()
if d.act=="yield"then
local c="Somebody put the rods in by hand. The operator agent is off at this reactor until `rbmk guard on`."_.warn(aa,c)au(c,"warn")else
_.warn(aa,"the setpoint is dropped: "..
(at[d.why]or d.why))end end
function X.checkIn(a,b)local c=ap;local e=a.reading(c.rods)
if e.scram or W.sp then ap=nil;return end;if
not(e.fresh and e.rods)or(e.unread or 0)>0 then return end;local d=e.rods.hi
if d<=c.level+0.02 or d>
(c.low or d)+0.02 then ap=nil;return end;c.low=math.min(c.low or d,d)if b<c.due then return end;c.due,c.times=b+aF,
c.times+1
a.moveRods(c.rods,c.level,"they are still "..ah(d).." out")
local f="The rods were told to go in to "..ah(c.level)..
" and are still at "..ah(d).." out. Do they have power?"_.error(aa,f)if c.times%10 ==1 then au(f,aL)end end;local function aP(a)
if W and W.sp then Y.failed(W,a)X.poll(ab.uptime())end end;local function ae(a,b)local c=10^ (b or 0)
return a and math.floor(a*c+
0.5)/c or nil end
function X.status()local h=ab.uptime()
local f=ar()
local a=f and f.reading(Z and Z.rods)or{}local i=f and f.state()or{}local g=i.snap or{}
local b={ticket=W and Y.nextId(W),running=ag,enabled=
W~=nil and W.enabled==true,off=W and W.off,controller=a.running==true,fresh=a.fresh==true,level=a.level,scram=
i.scrammed and"done"or a.scram and aM or"none",temp=ae(g.temp),melt=ae(g.melt),flux=ae(g.flux),water=ae(g.water)}if Z then
for j,c in
ipairs({"rods","level_min","level_max","level_rate","raise_interval","setpoint_ttl","safe_level","hold_max"})do b[c]=Z[c]end end;if
a.rods then
b.rods_now,b.rods_lo,b.rods_hi=ae(a.rods.mean,3),ae(a.rods.lo,3),ae(a.rods.hi,3)end
local d,e=W and W.sp,W and W.last;if d then
b.setpoint={id=d.id,level=d.level,by=d.by,ending=d.ending,reverts_in=ae(math.max(0,d.expires-h)),hold_in=ae(math.max(0,d.hold-h))}end
if e then b.last={why=e.why,from=e.from,level=e.level,ago=ae(
h-e.at)}end;return b end
function X.detail()local b,a=ab and ab.uptime()or 0,{}for d,c in ipairs(ao)do
a[d]={requested=c.requested,why=c.why,detail=c.detail,ago=ae(
b-c.at)}end;return
{master=Z and Z.master,notes=aC,refusals=a}end;local av={}function av.guard_status()return{status=X.status()}end
function av.setpoint(a)
local d=ab.uptime()
if a.ticket~=Y.nextId(W)then
return
{ok=false,refused_by="stale",detail="the order is from before the last one, or from before a restart",applied=
W.sp and W.sp.level or nil,ticket=Y.nextId(W)}end;local e=ar()local f=e and e.reading(Z.rods)or{}
local b=Y.decide(Z,W,f,a.level,d)
local g=type(a.by)==aw and
a.by:gsub("[^%w_%-%.]",""):sub(1,24)or nil
if not b.refused_by then
local c,h=ai({id=Y.nextId(W),rods=Z.rods,level=math.max(b.applied,W.sp and W.sp.level or 0)})
if b.raise and not c then
b.refused_by,b.detail="no_record","the disk there will not take a note of it: "..tostring(h)
b.applied,b.clamped_by,b.raise=W.sp and W.sp.level or nil,nil,nil end end
if not b.refused_by then if b.raise then
aI("Control rods coming out to "..
ah(b.applied)..", asked for by the operator agent.")end
local h,c,i=e.moveRods(Z.rods,b.applied,"asked for by ".. (g or
"the agent").." at "..aA(Z.master))
if h then local j=Y.accept(Z,W,f,b,d,g)ap=nil;ai()
b.id,b.reverts_in,b.hold_in=j.id,j.expires-d,j.hold-d else
b.refused_by,b.detail=c,i or("the controller said "..c)
b.applied,b.clamped_by,b.raise=W.sp and W.sp.level or nil,nil,nil;ai()end end
if b.refused_by then
ao[#ao+1]={at=d,requested=b.requested,why=b.refused_by,detail=b.detail}while#ao>5 do table.remove(ao,1)end
_.info(aa,"refused a level of "..
tostring(a.level):sub(1,12)..": "..
b.refused_by.." ("..tostring(b.detail)..")")end;b.ok,b.raise,b.ticket=b.refused_by==nil,nil,Y.nextId(W)return b end
function av.renew(a)local c,b,d=Y.renew(Z,W,a.id,ab.uptime())if c then return
{ok=true,id=a.id,reverts_in=b}end
return{ok=false,id=type(a.id)==aw and
a.id:sub(1,32)or nil,err=b,ended=d}end
function av.scram(a)
local e=type(a.by)==aw and
a.by:gsub("[^%w_%-%.]",""):sub(1,24)or"somebody"local b=ar()if not b then
return{ok=false,how="no controller on this machine"}end
local c,f,g=b.requestScram(e..
" asked for it at the cluster Master "..aA(Z.master))
local d={ok=c==true,how=tostring(f):sub(1,200)}if not c then d.retried=g==true end;return d end
local function aQ(a,b)if ad.whenVerified then return ad.whenVerified(a,b)end
local c,d=pcall(ad.verifyPeer,a)return b(c and d)end
function X.handle(b,a)if not ag then return end;local d=ab.uptime()local function e(g)
if ay and d-ay<60 then return end;ay=d
_.warn(aa,"a request from "..aA(a).." was dropped: "..g)end
if a~=Z.master then return e(
"it is not the master in "..ak)end
local c=type(b)=="table"and b.payload or nil
local f=type(c)=="table"and type(c.op)==aw and av[c.op]
if not f or type(c.nonce)~=aw or#c.nonce==0 or#
c.nonce>32 then return end;if c.op~="scram"then
while al[1]and d-al[1]>=aO do table.remove(al,1)end;if#al>=aN then return e("too many of them")end
al[#al+1]=d end
aQ(a,function(g)if not ag or a~=
Z.master then return end;if not g then return
e("it could not prove it is the Master")end;local h=f(c)
h.op,h.asked,h.nonce="guard",c.op,c.nonce
local i,j,k=pcall(ad.send,a,af.makePacket(af.TYPE.AI_RES,h,{to=a}))if not i or j==false then
_.warn(aa,"could not answer the Master: "..tostring(i and k or j))end end)end
function X.setEnabled(a,b)
if not ag then return false,"reactor-guard is not running"end;W.enabled=a and true or false
W.off=not a and"switch"or nil;ai()
_.warn(aa,"the operator agent was switched ".. (a and"on"or"off").." at this reactor by "..
tostring(b or"?"))if not a then X.poll(ab.uptime())end;return true end
function X.loadConfig()
if not ac.exists(ak)then return Y.mergeConfig(nil)end;local d=ac.readFile(ak)local c,b,e,a=nil,"it cannot be read",nil,nil;if
type(d)==aw then c,b=load(d,"="..ak,"t",{})end;if c then e,a=pcall(c)
if not
e then a,b=nil,tostring(a)elseif type(a)~="table"then a,b=nil,"it returns no table"end end
local f,g=Y.mergeConfig(a)return f,g,b end
local function aK(a)ab=a.computer or require("computer")ac=a.fs or
aq("kernel.fs","filesystem")
_=a.log or aq("kernel.log")or{info=function()end,warn=function()end,error=function()
end}end
function X.recover()if W then return end;aK({})local a,c=X.loadConfig()local b=aJ(a)
if not b then return end;Z,aC,W=a,c,b;ar()end
function X.start(a)if ag then return true end;a=a or{}aK(a)
ad=a.net or aq("kernel.net")if not ad then return false,"this machine has no network"end
af=

a.protocol or(ad.getProtocol and ad.getProtocol())or aq("kernel.net.protocol")if not
(af and af.TYPE and af.TYPE.AI_REQ and af.TYPE.AI_RES)then
return false,"this TOS has no AI_REQ packet type; update TOS first"end
local b,e,f=X.loadConfig()if f then return false,ak.." is damaged: "..f end;for i,c in
ipairs(e)do _.warn(aa,ak..": "..c)end
if not b.master then return
false,
"no master: set master in "..ak..
" to the cluster Master's full modem address".." (`net status` there shows it)"end;local g=ar()
if not g then return false,"rbmk-controld is missing or too old"end;local d=W or aJ(b)
local h=type(os)=="table"and os.time and
math.floor(os.time())or 0
Z,aC,W=b,e,Y.newState(b,string.format("%x.%x",h%0x7fffffff,math.random(0,0xffff)))
if d then W.sp,W.off,W.scram,W.last=d.sp,d.off,d.scram,d.last;if W.sp then
W.sp.ending=W.sp.ending or"restart"end;if W.off then W.enabled=false
_.warn(aa,"the agent stays off until `rbmk guard on`: ".. (
X.OFF[W.off]or W.off))end end;al,ao,ay,am,an={},{},nil,nil,0
ax=ad.on(af.TYPE.AI_REQ,X.handle)ag=true
_.info(aa,string.format("up: %s may ask for %s, %s to %s out",aA(b.master),aB.rodsName(b.rods),ah(b.level_min),ah(b.level_max)))
if not g.state().running then
_.warn(aa,"rbmk-controld is not running: every request is refused until it is"..
(W.sp and
", and the agent's rods are still out until it puts them in"or""))end;return true end
function X.stop()if not ag then return true end;aP("stopped")if ax~=nil and ad.off then
pcall(ad.off,af.TYPE.AI_REQ,ax)end;ax,ag=nil,false
if W.sp then
_.error(aa,"stopped, with "..

aB.rodsName(W.sp.rods).." still at "..
ah(W.sp.level).." out: the controller keeps trying to put them back for as long as it runs")else
_.info(aa,"stopped: nothing over the network can move a rod")end;return true end;function X.running()return ag end;return X