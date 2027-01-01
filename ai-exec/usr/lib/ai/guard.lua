local aJ,aZ,aD,a_,bh,bi="ai-exec","guard_status","silent","string","unknown","waiting"
local al={}local ba=10;local aK=2;local bj=60;local ar,aL,ak,as,az,aE,bb;local am,aM,bc;local aF,bd;local ap,aN={},0;local aq,at,be=nil,nil,0
local aj=nil;local aG=nil;local au=nil;local an,ax=0,nil;local aA=nil;local ay,aO,aB,aH;local function aI(b)
return tostring(b):sub(1,8)end;local function av(a)
return
type(a)=="number"and a==a and a<math.huge and a>-math.huge end
local function ao(a,b)
if not av(a)then return nil end;local c=10^ (b or 0)return math.floor(a*c+0.5)/c end
local function aC(a)return
type(a)==a_ and#a<=32 and a:match("^[a-z][a-z0-9_]*$")or nil end;local function aP(a,b)return
(tostring(a or""):gsub("%c"," "):sub(1,b or 160))end
local function aw(a)return
av(a)and string.format("%d%%",math.floor(
a*100+0.5))or"?"end
local function aQ(a)return
not av(a)and"?"or a>=120 and
string.format("%d min",math.floor(a/60+0.5))or string.format("%ds",math.floor(
a+0.5))end
local bk={scrammed="The reactor was scrammed. Whoever is there restarts rbmk-controld first.",ai_disabled="The agent is switched off at the reactor (`rbmk guard on` there).",no_reading="The controller there has no fresh reading of the core.",not_running="rbmk-controld is not running at the reactor.",not_ok="The controller there does not say OK, so no rod comes out.",no_setlevel="No rods are chosen there: `rods` in /etc/reactor-guard.cfg.",bad_level="The guard did not take that for a level.",reverting="The rods are on their way back in already.",rate_limit="The last raise was too recent.",console_refused="The console refused.",no_record="The disk at the reactor will not take a note of it, so no rod comes out.",stale="The reactor is not where this order thought it was. Ask again."}
local bl={level_max="that is the most this reactor allows",level_min="that is the least this reactor allows",rate_limit="power goes up one step at a time"}
local bm={silent="the reactor had not heard from here",hold_max="it had stood for its longest time",off="the agent was switched off at the reactor",stopped="reactor-guard was stopped",controller="rbmk-controld was stopped",restart="the reactor's machine restarted",scram="the reactor was scrammed",by_hand="somebody there put the rods in by hand",no_rods="no rod of that group is left"}
local function aR(a,b,c)local d={op=b,nonce=a}for h,i in pairs(c or{})do d[h]=i end
local f,e,g=pcall(ar.send,am,aL.makePacket(aL.TYPE.AI_REQ,d,{to=am}))if not f then return false,tostring(e)end;if e==false then
return false,tostring(g)end;return true end;local function aS(a)aN=aN+1;local b="g"..aN.."x"..bb()
local c={op=a,at=ak.uptime()}ap[b]=c;return b,c end
local function bn(a,b)if ar.waitFor then return
ar.waitFor(a,b)end;local c=ak.uptime()+b
while not a()do if
ak.uptime()>=c then return false end;if coroutine.isyieldable()then
coroutine.yield()end end;return true end
local function aT(b,c,a)local e,d=aS(b)local f=ak.uptime()+aM
repeat local h,i=aR(e,b,c)
if not h and not a then ap[e]=
nil;return nil,"send_failed: "..aP(i,60)end;local g=f-ak.uptime()
bn(function()return d.answer~=nil end,a and
math.min(a,g)or g)until d.answer or not a or ak.uptime()>=f;ap[e]=nil;if not d.answer then return nil,"guard_timeout"end
return d.answer end
local function aU(a,b)local d=aj;if not d then return end;aj=nil
local c="The reactor level of "..
aw(d.level).." is no longer held: "..b..
". The rods go back in by themselves."aF(c)bd("setpoint","ended",a)az.info(aJ,c)return c end
local function aV(a,b)if aE and aE.post then
pcall(aE.post,{from=aJ,title="Reactor",message=a,style=b,ttl=600})end end;local function bo(a)if type(a.status)~="table"then return end;aq=a.status
aG=
type(a.status.ticket)==a_ and a.status.ticket or nil end
local function bp(b,c)if not(aj and
c.id==aj.id)then return end
if b.ok==true and
av(b.reverts_in)then aj.expires=ak.uptime()+b.reverts_in;return end;if au and ak.uptime()<au then return end;local a=aC(b.ended)
local d=aU(a or
bh,bm[a]or"the guard does not hold it any more")if d then aV(d,"warn")end end
function al.file(a)if
type(a)~="table"or a.op~="guard"or type(a.nonce)~=a_ then return end;local b=ap[a.nonce]if not b or b.answer or
a.asked~=b.op then return end
local function c(d)if ap[a.nonce]~=b or
b.answer then return end
if not d then local e=ak.uptime()if
not aH or e-aH>=60 then aH=e
az.warn(aJ,"an answer from the reactor guard "..
aI(am).." was dropped: it could not prove who it is")end;return end;at=ak.uptime()b.answer=a;if b.op==aZ then bo(a)end;if b.op=="renew"then
bp(a,b)end;if b.quiet then ap[a.nonce]=nil end end;if ar.whenVerified then return ar.whenVerified(am,c)end
if
ar.verifyPeer then local d,e=pcall(ar.verifyPeer,am)return c(d and e)end;c(true)end
local function aW(a)local b=a- (at or be)if b>bc then return aD end;if not aq then return bi end;if
aq.controller~=true then return"no_controller"end;if aq.scram~="none"then return
"scram"end;return aC(aq.level)or bh end
local function bq(a)local b=aW(a)local c=
(b==aD or b=="no_controller")and b or nil
if c and not aA then
local d=
c==aD and"The reactor guard at "..

aI(am).." does not answer. The reactor may have lost its interlocks: go and look at it."or"rbmk-controld is not running at the reactor "..
aI(am)..". Nothing is watching the core: it has lost its interlocks."az.error(aJ,d)aF(d)aV(d,"danger")aA=c elseif aA and not c and b~=bi then
local d=
"The reactor guard at "..aI(am).." answers again, and its controller is running."az.warn(aJ,d)aF(d)aV(d,"success")aA=nil end end
function al.tick()if not am then return end;local a=ak.uptime()aO=a;for b,c in pairs(ap)do if a-c.at>bj then
ap[b]=nil end end
if aj and
a>=aj.expires+aj.every then aU(aD,"the guard has not answered")end
if aj and a>=aj.next then aj.next=a+aj.every;local c,b=aS("renew")
b.quiet,b.id=true,aj.id;aR(c,"renew",{id=aj.id})end
if a>=aB then aB=a+ba;local b,c=aS(aZ)c.quiet=true;aR(b,aZ)end;bq(a)end
function al.forget()an,ax=an+1,"ai_disabled"if not aj then return end;return
aU("off","the agent was switched off")end
function al.lowers(a)
local b=aj and aj.level or
aq and aW(ak.uptime())~=aD and aq.rods_lo or nil;return av(a)and av(b)and a<b end
local function aX(a)local d,c=aW(a),aq or{}
local b={state=d,age=at and ao(a-at)or nil}if d==aD or d==bi then return b end
b.enabled,b.scram=c.enabled==true,aC(c.scram)b.level=ao(c.rods_now,3)for f,e in
ipairs({"level_min","level_max","level_rate"})do b[e]=ao(c[e],3)end;for f,e in
ipairs({"raise_interval","temp","melt","flux","water"})do b[e]=ao(c[e])end;if
type(c.setpoint)=="table"then b.setpoint=ao(c.setpoint.level,3)
b.hold_in=ao(c.setpoint.hold_in)end;return b end
local bf={waiting="no answer yet",silent="NO ANSWER: the reactor may have lost its interlocks",no_controller="the guard answers, but rbmk-controld is not running there"}
local function bg(a)if bf[a.state]then return bf[a.state]end
local b={"the controller says "..
tostring(a.state):upper()}
if a.level then b[#b+1]="rods "..aw(a.level).." out"end;if a.setpoint then
b[#b+1]="held at "..aw(a.setpoint)..
" for "..aQ(a.hold_in).." more"end;if a.level_max then
b[#b+1]="allowed "..
aw(a.level_min).." to "..aw(a.level_max)end;if a.temp then
b[#b+1]=string.format("hull %d C",a.temp)end;if a.melt then
b[#b+1]=string.format("fuel at %d%% of melting",a.melt)end;if not a.enabled then
b[#b+1]="the agent is switched off there"end;return table.concat(b,", ")end;local aY="The reactor guard did not answer. "
function al.status()local c,d=aT(aZ)
if not c then return nil,d,aY..
"The reactor may have lost its interlocks: go and look at it."end;local b=aX(ak.uptime())
return b,nil,"Reactor: "..bg(b).."."end
local br={ai_disabled="The agent was switched off",scrammed="A shutdown was asked for"}
function al.setpoint(b,a)local d=ak.uptime()if au and d<au then
return nil,"busy","Another level is on its way to the reactor."end;local h,c,i=an,nil,nil
au=d+2*aM+1
local j,f=pcall(function()
for k=1,2 do c,i=aT("setpoint",{level=b,by=a,ticket=aG})if c and
type(c.ticket)==a_ then aG=c.ticket end;if not c or
c.refused_by~="stale"or h~=an then return end end end)au=nil;if not j then error(f,0)end
if h~=an then aj=nil;return nil,ax,

(br[ax]or"ai-exec was stopped").." while this was on its way. Nobody renews it, so if the rods moved they go back in by themselves."end
if not c then aj=nil;return nil,i,
aY.."Whatever it did, nobody renews it now, and the rods go back in by themselves."end
if c.ok~=true then local f=aC(c.refused_by)or bh
local k=ao(c.retry_in)
return nil,"guard_refused: "..f..
(k and
(", retry in "..string.format("%d",k).."s")or""), (bk[f]or
"The guard refused.").. (
k and(" Again in "..aQ(k)..".")or"")end;d=ak.uptime()local g=
av(c.reverts_in)and c.reverts_in>0 and c.reverts_in or aK;aj={id=c.id,level=c.applied,by=a,expires=d+g,every=g/
3,next=d+g/3}
aB=d;local e=aC(c.clamped_by)
return
{requested=ao(c.requested,3),applied=ao(c.applied,3),clamped_by=e,hold_in=ao(c.hold_in)},nil,
"The rods go to "..
aw(c.applied)..
" out"..

(e and(", not "..
aw(c.requested)..": ".. (bl[e]or e))or"")..
". They go back in when the agent is switched off or goes silent, and in "..aQ(c.hold_in).." at the latest."end
function al.scram(a)aj,an,ax=nil,an+1,"scrammed"local b,c=aT("scram",{by=a},2)
if not b then return nil,c,aY..
"The reactor may NOT be shut down: press AZ-5 there."end;aB=ak.uptime()
if b.ok~=true then
return nil,"scram_failed",
"NO shutdown path took it ("..
aP(b.how)..
"). "..
(

b.retried==true and"The controller there tries again on every poll. Go and look, or press AZ-5 at the console."or"rbmk-controld is not running there, so NOBODY tries again. Press AZ-5 at the console.")end
return{},nil,"The reactor accepted the shutdown ("..aP(b.how)..")."end;function al.configured()return am~=nil end;function al.digest()return
am and aX(ak.uptime())or nil end
function al.summary()if not am then
return nil end;local b=ak.uptime()local a=aX(b)
return{address=am,state=a.state,setpoint=a.setpoint,text=bg(a),heard_ago=
at and ao(b-at)or nil}end;function al.alive()
return am==nil or ak.uptime()-aO<5*aK end;function al.arm()if ay and as.cancelTimer then
pcall(as.cancelTimer,ay)end;aO,aB=ak.uptime(),0
ay=as.interval(aK,al.tick)end
function al.start(a)
ar,aL,ak,as,az,aE=a.net,a.protocol,a.computer,a.event,a.log,a.notify;bb,aF,bd=a.token,a.say,a.tell
am,aM,bc=a.address,a.timeout,math.max(a.silence,2*ba)ap,aq,at,aj,aA,aH={},nil,nil,nil,nil,nil;aG,au,an,ax=nil,nil,an+1,"stopped"
be=ak.uptime()al.arm()end
function al.stop()
if ay and as and as.cancelTimer then pcall(as.cancelTimer,ay)end;ay,am,aj,ap,an,ax=nil,nil,nil,{},an+1,"stopped"end;return al