local af=require("rbmk.core")local ai=require("rbmk-cmd")
local a_=require("rbmk.skala")
local function at(...)for a=1,select("#",...)do local c,b=pcall(require,(select(a,...)))if
c and b then return b end end end;local az=at("component")local ao=at("computer")
local an=at("kernel.event","event")local aI=at("kernel.fs","filesystem")local ac
do
local a=at("kernel.log","log")if a and a.info then ac=a else
ac={info=function()end,warn=function()end,error=function()end}end end;local ad="rbmk"local aj={}local ak=false;local au,aA,al,ah,av;local aK,aL,aM;local aB,ap,am,aC=0,nil,false,nil;local ag,aq,aw
local aN;local ba=30;local aD,aJ,aO,aT;local aE,aF,aP,aG,ax;local ae;local aU=60;local aQ,aH;local ar,aV=0,5
local aW="/var/lib/reactor-guard.dat"local as;local aR
local function bb(a)
local b,d={},tonumber(ah and ah.telemetryPort)or af.TELEMETRY_PORT;if az and az.list then
for e in az.list("modem")do local g,f=pcall(az.proxy,e)if
g and f and f.broadcast then b[#b+1]=f end end end
if#b~=aR then
aR=#b
if#b==0 then
ac.warn(ad,"no modem: supervising locally, but no display can see this")else
ac.info(ad,string.format("telemetry on port %d (%d modem%s)",d,#b,#b==1 and""or"s"))end end;if#b==0 then return end;local c=af.encodeWire(a)for f,e in ipairs(b)do
pcall(e.broadcast,d,c[1],c[2],c[3],c[4],c[5],c[6],c[7],c[8],c[9])end end
local function aX(a)local c,b=ai.scram(aA,al,ah)
if c then am,aq,aN=true,nil,a
ac.error(ad,"SCRAM fired ("..tostring(b)..
"): "..ag)else aq=tostring(b)if aw and a-aw<ba then return end;aw=a
ac.error(ad,
"SCRAM FAILED, trying again every poll: "..aq.." (wanted because: "..ag..")")end;if ao and ao.beep then pcall(ao.beep,1400,0.2)
pcall(ao.beep,1000,0.4)end;return c,b end;local function ay()return ao and ao.uptime()or 0 end
function aj.reading(a)
local b=ay()local c=av and av.staleAfter or 0
return
{running=ak,fresh=
ak and ap~=nil and aG~=nil and b-aG<=c and b-ap<=c,level=aP,scram=ag~=nil,scrammed=am,unread=
aE and aE.unread or nil,can_set=al~=nil and a~=nil and
(a=="all"and al.setAll or
a~="all"and al.setColor)~=nil or false,rods=af.rodLevels(aF,a),aim=

ae and ae.travelling and ae.rods==a and ae.level or nil}end
function aj.moveRods(b,a,c)if not ak then return false,"not_running"end
if type(a)~="number"or
a~=a or a<0 or a>1 then return false,"bad_level"end;if ag then return false,"scrammed"end;local d=aj.reading(b)if not d.can_set then return
false,"no_setlevel"end
local e=d.rods and d.rods.lo
if d.aim then e=e and math.min(e,d.aim)or d.aim end;if not e and ae and ae.rods==b then e=ae.level end
if a>
(e or 0)+0.0005 then
if not e or not d.fresh then return false,"no_reading"end;if d.level~="ok"then return false,"not_ok"end end;local f,g=ai.setRods(aA,al,b,a)
if not f then return false,"console_refused",g end;ae={rods=b,level=a,at=ay(),travelling=true}
ac.info(ad,string.format("%s to %.2f: %s",af.rodsName(b),a,tostring(c)))return true end
function aj.requestScram(a)
if not ak then local d,e=ai.scramNow()
ac.error(ad,
(d and"SCRAM fired ("or"SCRAM FAILED (")..
tostring(e).."), without the controller: "..tostring(a))return d,e,false end;ag=ag or tostring(a)am,aw=false,nil;local b,c=aX(ay())return b,c,true end;function aj.setDeadman(a)aQ,aH,ar=a,nil,0 end
local function bc()local a=at("reactor-guard")if not(
a and a.recover)then
error("reactor-guard does not load",0)end;a.recover()as=nil end
local function aS(a,b)local c,d=true,nil;if as then c,d=pcall(bc)end
if c and aQ then c,d=pcall(aQ,a,b)end;if c then ar,aH=0,nil;return end;ar=ar+1
if tostring(d)~=aH then aH=tostring(d)ac.error(ad,
"reactor-guard failed: "..aH)end;if ar<aV then return end;local e
if ae then
e=ae.level>0 and ae.rods or nil elseif as and
(as:find("level=",1,true)or not as:find(" end$"))then e="all"end;if not e then return end
local f,g,h=aj.moveRods(e,0,"reactor-guard keeps failing, so nobody holds them")if not f and ar%30 ==aV then
ac.error(ad,"the agent's rods could NOT be put in ("..tostring(h or g)..
"). Trying again every poll")end end
local function bd()if not ak then return end;local a=ao and ao.uptime()or 0;aG=a
local h,c,e=pcall(ai.read,aA,al)
if not h then if tostring(c)~=aJ then aJ=tostring(c)
ac.error(ad,"the core could not be read: "..aJ)end;if not ag and ap and
a-ap<=av.staleAfter then return aS(a)end;c,e={},{}end;aE,aF=c,e;local f;if c.temp~=nil then ap=a;f=0 else
f=ap and(a-ap)or(av.staleAfter+1)end;local b,d=af.evaluate(c,av,f)
aB=aB+1;if aD then if b=="ok"then b="warn"end
d[#d+1]="/etc/rbmk.cfg is damaged: the built-in limits are in force"end;if
b=="scram"and not ag then ag=table.concat(d,"; ")end
if
am and b=="scram"and a-aN>=aU then local i=af.rodLevels(aF,"all")
if
i and i.hi>0.02 then
ac.error(ad,string.format("over the limit with rods still %d%% out after a SCRAM: pressing AZ-5 again",math.floor(i.hi*100+0.5)))am,aw=false,nil end end
if ag and not am then aX(a)if aq then b="scram"
table.insert(d,1,"SCRAM FAILED, trying again: "..aq)end end;aP=b
if ae and ae.travelling then local i=af.rodLevels(aF,ae.rods)
ae.travelling=
a-ae.at<aU and not
(i and math.abs(i.lo-ae.level)<0.005 and math.abs(
i.hi-ae.level)<0.005)end;aS(a)if a>= (aL or 0)then aL=a+
(tonumber(ah.mapInterval)or 1)
local i=e or ai.readColumns(aA,al,aK)
aM=(#i>0)and af.packColumns(i,aK,a_.PARAMS)or nil end
local g=b;if am then if g=="ok"then g="warn"end
table.insert(d,1,ai.scrammed({scramWhy=ag}))end
bb(af.frame(c,g,aB,a,ah.name,aM,d))
if b=="warn"then if aC~="warn"then
ac.warn(ad,"warning: "..table.concat(d,"; "))end elseif am and b=="ok"and aC~="ok"then
ac.info(ad,"conditions normal (SCRAM latch still set — restart to clear)")end;aC=b end;local function aY()aG=ay()
au=an and an.interval and an.interval(ax,bd,"rbmk.poll")end
local function aZ()return ay()- (aG or 0)>math.max(10,4*
(ax or 1))end
function aj.start()
if ak then
if aZ()then
if au and an and an.cancelTimer then pcall(an.cancelTimer,au)end;aY()
ac.error(ad,"the poll had stopped: nothing was watching the core. Polling again")end;return true end;ah,aD=ai.loadCfg()if aD then
ac.error(ad,
"/etc/rbmk.cfg is damaged: the default limits are in force, without an AZ-5 redstone line ("..aD..")")end
av=af.mergeLimits(ah.limits)aK=af.mergeGrid(ah.grid)aR,aL,aM=nil,0,nil
local d=ai.activeProfile(ah)local a,b,e=ai.console(ah,d)
if not a then if b~=aO then
ac.error(ad,b..": run `rbmk survey`")end;aO=b;return false,b end;aO=nil
if(e or 0)>1 then
ac.warn(ad,e..
" consoles are linked and none is chosen: watching "..
tostring(a.address):sub(1,8)..". Put the right one's address in /etc/rbmk.cfg")end;local h=ai.methodsOf(a.address)al=af.bind(d,h)
local i,c=ai.az5(ah)if c and c~=aT then
ac.error(ad,"the AZ-5 redstone line does not work: "..c)end;aT=c
local j,f=af.bindingUsable(al,i~=nil)if not j then
ac.error(ad,"refusing to start: "..
tostring(f).." (run `rbmk survey` and fix /etc/rbmk.cfg)")return false,f end
local k,g=pcall(az.proxy,a.address)if not k or not g then
ac.error(ad,"cannot open the console proxy")return false,"proxy failed"end;aA=g;aB,am,ap,aC=0,false,
nil,nil;ag,aq,aw,aN,aJ=nil,nil,nil,nil,nil;aE,aF,aP,ae=nil,nil,nil,nil
as,ar=nil,0;if aI and aI.exists and aI.exists(aW)then
local m,l=pcall(aI.readFile,aW)
as=m and type(l)=="string"and l or""end;ax=
tonumber(ah.pollInterval)or 1;if ax<0.25 then ax=0.25 end;aY()ak=true
ac.info(ad,string.format("supervising %s (%s) every %.2fs",tostring(a.type),tostring(a.address):sub(1,8),ax))return true end
function aj.stop()if not ak then return true end;aS(ay(),true)if
au and an and an.cancelTimer then pcall(an.cancelTimer,au)end
au,ak=nil,false
ac.info(ad,"stopped (reactor is NO LONGER SUPERVISED)")return true end;function aj.running()return ak and not aZ()end
function aj.state()return
{running=ak,seq=aB,scrammed=am,scramFailed=aq~=nil,scramError=aq,scramWhy=ag,cfgBad=aD,level=aC,binding=al,snap=aE}end;return aj