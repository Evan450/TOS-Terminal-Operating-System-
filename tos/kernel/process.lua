
local aF,aG,aH,aj,aI,au,av,ao="Permission denied","interrupted","kernel.event","key_down","key_up","number","string","suspended"local aa=require("computer")local X={}
local _={RUNNING="running",READY="ready",SLEEPING="sleeping",TSR="tsr",DEAD="dead"}local Y={}local ak=0;local ap=0;local Z=nil;local ab=nil;local ac={}
local aJ={key_down=true,key_up=true,clipboard=true,touch=true,drag=true,drop=true,scroll=true}local aq=15;local aK=16;local ai={}local al=0
local function aL(d,a,b,c)if type(a)~=av then return end;local e=ai[a]
if not e then if al>=aK then
ai,al={},0 end;e={codes={},chars={},at=0}ai[a]=e;al=al+1 end;local f=aa.uptime()
if e.at>0 and f-e.at>aq then e.codes,e.chars={},{}end;e.at=f;local g=(d==aj)or nil
if type(c)==au then e.codes[c]=g end;if type(b)==au and b>0 then e.chars[b]=g end end
function X.keyDown(a,b)local c,d
if type(a)==au then c=a elseif type(a)==av and a~=""then
local g,h=pcall(utf8.codepoint,a,1)if not g then return false end;c,d=h,true else return false end;local f=aa.uptime()
local function e(g)if
not g or(g.at>0 and f-g.at>aq)then return false end;return
(d and g.chars or g.codes)[c]==true end;if type(b)=="table"then
for h,g in ipairs(b)do if e(ai[g])then return true end end;return false end;for h,g in pairs(ai)do if e(g)then
return true end end;return false end;X.KEY_STALE=aq;local ar=nil;local function aM()if ar==nil then
local a,b=pcall(require,"kernel.screen")ar=a and b or false end
return ar or nil end;local aw=nil
local as=true;local function ae()as=true end;local ad=nil
function X.withListener(a,b,...)local f=ad;ad=a;local g,e,h,i,j=pcall(b,...)ad=f;if
not g then error(e,0)end;return e,h,i,j end
function X.detached(a,...)local c,d=Z,ad;Z,ad=nil,nil;local b=table.pack(pcall(a,...))
Z,ad=c,d;if not b[1]then error(b[2],0)end
return table.unpack(b,2,b.n)end;function X.genOf(a)local b=Y[a]return b and b.gen or nil end
local function am()if
Z then return Z end;if ad then return ad end;return nil end;function X.caller()return am()end
local function aN()local a={}for c,d in pairs(Y)do
if d.state~=_.DEAD then a[#a+1]=c end end;local b={}for d,c in ipairs(a)do
b[c]=Y[c].priority or 5 end
table.sort(a,function(c,d)return b[c]<b[d]end)aw=a;as=false end
local function ax(a)if type(a)~="table"then return nil end;local b={}local c=false
for d,e in pairs(a)do if
type(d)==au and type(e)==av then b[e]=true;c=true elseif type(d)==av and e==true then
b[d]=true;c=true end end;return c and b or nil end
function X.spawn(b,c,a)a=a or{}repeat ak=ak+1 until Y[ak]==nil;local f=ak;ap=ap+1;local o=ap
local p=coroutine.create(c)local d=Z and Y[Z]or nil;local g=(a.inherit~=false)
local h=a.principal;local i=a.token;local j=a.cwd;local k=a.stdin;local l=a.stdout;local m=a.stderr;local n=a.display
if
g and d then h=h or d.principal;i=i or d.token;j=j or d.cwd;k=k or d.stdin;l=
l or d.stdout;m=m or d.stderr;n=n or d.display end;local e={}
if a.caps then for q,r in pairs(a.caps)do e[q]=r end elseif g and d and d.caps then for q,r in
pairs(d.caps)do e[q]=r end end;if g and d then local q=d.caps or{}
for r in pairs(e)do if not q[r]then e[r]=nil end end end
Y[f]={pid=f,gen=o,name=b or("proc_"..f),coroutine=p,state=_.READY,tsr=
a.tsr or false,priority=a.priority or 5,source=a.source or"user",created=aa.uptime(),lastRun=0,cpuTime=0,signalInterest=ax(a.signalInterest),background=a.background,bgSince=
nil,bgTicks=0,signals={},sigHead=1,sigTail=0,_coopYield=true,env={},parent=Z,principal=h,token=i,caps=e,cwd=j or"/",stdin=k,stdout=l,stderr=m,display=n}ae()return f end;local ay=0.05
local function af()
if coroutine.isyieldable then return coroutine.isyieldable()end;local a,b=coroutine.running()if b==true then return false end
return a~=nil end;local at=nil;function X.setKernelSlice(a)at=a end
function X.yieldCooperative()local a=Z and Y[Z]
if not a then return at~=nil and
af()and at()or false end;if not af()then return false end;if
aa.uptime()- (a._resumeStart or 0)<ay then return false end
a._coopYield,a._pausedTo=true,nil;coroutine.yield()return true end;X._canYield=af;local az={}local aO=8;local ag=nil
function X.turn()local a=Z and Y[Z]if a and a.stops==2 and
not ad then error(aG,0)end
if
not a or ad or aa.uptime()- (
a._resumeStart or 0)<ay or not af()then return false end;local b=coroutine.running()
if b~=a.coroutine then
if b~=ag then return false end;coroutine.yield(az)return true end;a._coopYield,a._pausedTo,a.midWork=true,nil,true
a.slices=(a.slices or 0)+1;local c=a.programWaits;a.programWaits=true;coroutine.yield()a.programWaits,a.midWork=c,
nil
if a.stopProgram then a.stopProgram=nil;error(aG,0)end;return true end
local function aA(b,a,c,d,...)ag=b
if c and d==az and coroutine.status(a)==ao then
X.turn()b,ag=ag,a;return aA(b,a,coroutine.resume(a))end;return c,d,...end;function X.resume(a,...)local b=ag;ag=a
return aA(b,a,coroutine.resume(a,...))end;function X.midWork(a)local b=Y[a]return
b~=nil and b.midWork==true end;function X.inProcess()return
Z~=nil and Y[Z]~=nil and af()end
function X.pause(a)
local b=Z and Y[Z]if not b or not af()then return false end;local c=aa.uptime()+
(tonumber(a)or 0)
repeat b._coopYield,b._pausedTo=true,c;if
X.waitTurn()then return false end until aa.uptime()>=c;return true end;function X.stopAsked()local a=Z and Y[Z]
return a~=nil and a.stopProgram==true end
function X.waitTurn()local a=Z and Y[Z]if not a then return false,
coroutine.yield()end;local b=a.programWaits
a.programWaits=true;local c=table.pack(coroutine.yield())
a.programWaits=b;local d=a.stopProgram==true
if d and not b then a.stopProgram=nil end;return d,table.unpack(c,1,c.n)end
function X.setSignalInterest(a)local b=Z and Y[Z]
if not b then return false,"no current process"end;b.signalInterest=ax(a)return true end
function X.currentSession()local a=X.current()return a and a.principal or nil end
function X.currentToken()local a=X.current()return a and a.token or nil end;function X.current()return Z and Y[Z]or nil end
function X.get(a)return Y[a]end
function X.list()local a={}
for c,b in pairs(Y)do
if b.state~=_.DEAD then
a[#a+1]={pid=b.pid,name=b.name,state=b.state,tsr=b.tsr,priority=b.priority,cpuTime=b.cpuTime,source=b.source,parent=b.parent,user=
b.principal and b.principal.user or nil,caps=(function()if
type(b.caps)~="table"then return nil end;local d={}for e,f in pairs(b.caps)do d[e]=f end
return d end)(),cwd=b.cwd,display=b.display,sigDropped=
b.sigDropped or 0}end end
table.sort(a,function(c,d)return c.pid<d.pid end)return a end
local function an(a,b)
local c=a.principal and a.principal.tier or 0;if c>=3 then return true end
local d=a.principal and a.principal.user;local e=b.principal and b.principal.user;if d==nil or e==nil then
return
c>=2 and a.display~=nil and a.display==b.display end;if c>=2 then return
d==e or a.display==b.display end;return d==e end
local function aB(b,a)if a._purged then return end;a._purged=true;local c=a.modemPorts and
package.loaded["kernel.sandbox"]
if type(c)=="table"and
c.releasePorts then pcall(c.releasePorts,a)end;local f,d=pcall(require,aH)if
f and type(d)=="table"and d.purgeOwner then d.purgeOwner(b)end
local e=package.loaded["kernel.net"]
if type(e)=="table"and e.purgeOwner then e.purgeOwner(b)end end
function X.kill(a,b)local c=Y[a]if not c then return false,"No such process"end;local d=am()
if
not d then if not(type(b)=="table"and b.kernel)then return false,
"Permission denied (no caller)"end else
local g=Y[d]if g and not an(g,c)then return false,aF end end;local e=c.state==_.DEAD;c.state=_.DEAD;ae()
if a==ab then if
c.parent and Y[c.parent]and Y[c.parent].state~=_.DEAD then ab=c.parent else
X.cycleForeground()end end
for g,h in pairs(ac)do
if h==a then if
c.parent and Y[c.parent]and Y[c.parent].state~=_.DEAD and Y[c.parent].display==g then
ac[g]=c.parent else ac[g]=nil end end end;local f=require(aH)f.removeSource("proc:"..a)aB(a,c)if e then return false,
"No such process (it had already ended)"end;return true end
function X.goTSR(a)local d=a or Z;local b=Y[d]if not b then return false end;local c=am()
if a and c and a~=c then
local e=Y[c]if e and not an(e,b)then return false,aF end end;b.tsr=true;b.state=_.TSR;return true end;local aC=256
local function aD(a)return a.sigTail-a.sigHead+1 end
local function ah(a,...)
if a.sigHead==nil then a.sigHead,a.sigTail=1,#a.signals end
if aD(a)>=aC then a.signals[a.sigHead]=nil;a.sigHead=a.sigHead+1;a.sigDropped=(
a.sigDropped or 0)+1 end;a.sigTail=a.sigTail+1
a.signals[a.sigTail]=table.pack(...)
if a.sigHead>256 and a.sigHead<=a.sigTail+1 then local c={}local b=1;for d=a.sigHead,a.sigTail
do c[b]=a.signals[d]b=b+1 end;a.signals=c
a.sigTail=b-1;a.sigHead=1 elseif a.sigHead>a.sigTail then a.signals={}a.sigHead,a.sigTail=1,0 end end
function X.signal(a,...)local b=Y[a]
if not b or b.state==_.DEAD then return false end;local c=am()
if not c then return false,"Permission denied (no caller)"end
if a~=c then local d=Y[c]if d and not an(d,b)then return false,aF end end;ah(b,...)return true end
function X.signalKernel(a,...)local b=Y[a]
if not b or b.state==_.DEAD then return false end;ah(b,...)return true end;local aP=1.5;local aQ=5
function X.interrupt(a)local b=Y[a]
if not b or b.state==_.DEAD then return nil end;local c=aa.uptime()
local d=b.interruptAt and c-b.interruptAt<aP;b.interruptAt=c
if not d then ah(b,"tos_interrupt")return"signal"end;b.interruptAt=nil
if b.programWaits and not b.stopProgram then
b.stops=b.stops and
c-b.stoppedAt<aQ and b.stops+1 or 1;b.stoppedAt=c
if b.stops<3 then b.stopProgram=true;return"program"end end;X.kill(a,{kernel=true})return"killed"end
function X.promptWait()local a=Z and Y[Z]if a then a.interruptAt,a.stops=nil,nil end
local function b(c,...)if c==
"tos_interrupt"and a then a.interruptAt=nil end;return c,...end;return b(coroutine.yield())end
function X.nextInput(a)
if not X.inProcess()then return aa.pullSignal(a)end;local b=aa.uptime()+ (a or math.huge)
repeat
local c=table.pack(X.promptWait())if c[1]==aj or c[1]=="touch"or c[1]=="tos_focus"then return
table.unpack(c,1,c.n)end until aa.uptime()>=b end;function X.unread(a)local b=Z and Y[Z]
for c=#a,1,-1 do if not b or aD(b)>=aC then return end;b.sigHead=
b.sigHead-1;b.signals[b.sigHead]=a[c]end end
function X.passOn(a)
local b,c=Y[Z],Y[a]if not(b and c)or b.readKeys then return end;for d=b.sigHead,b.sigTail do
local e=b.signals[d]
if e and
(e[1]==aj or e[1]==aI or e[1]=="clipboard")then ah(c,table.unpack(e,1,e.n))end end end
function X.asProgram(a,...)local b=Z and Y[Z]if not b then return a(...)end;local d=b.programWaits
b.programWaits=true;local c=table.pack(pcall(a,...))b.programWaits=d
if b.stopProgram then if not d then b.stopProgram=
nil end;error(aG,0)end;if not c[1]then error(c[2],0)end
return table.unpack(c,2,c.n)end
function X.setForeground(a,b,c)
if c and c.kernel then if b then ac[b]=a else ab=a end;return true end;local d=Z and Y[Z]or nil;if d and b then
local e=d.principal and d.principal.tier or 0
if e<3 and d.display~=b then return false,"Permission denied (wrong seat)"end end
if
d and a then local e=Y[a]
local f=e~=nil and e.parent==Z and d.display~=nil and e.display==
d.display;if e and not f and not an(d,e)then
return false,"Permission denied (not your process)"end end;if b then ac[b]=a else ab=a end;return true end
function X.getForeground(a)if a then return ac[a]or ab end;return ab end
function X.cycleForeground()local a={}
for c,d in pairs(Y)do if d.state~=_.DEAD then a[#a+1]=c end end;table.sort(a)if#a==0 then ab=nil;return end;local b=1;for c,d in ipairs(a)do
if d==ab then b=c;break end end;b=(b%#a)+1;ab=a[b]return ab end;X.BG_DIVISOR=2;X.BG_GRACE=30
function X.bgShouldResume(c,a,b)a=a or 0;b=b or 0;if c=="freeze"then
return false,"frozen"end
if c~="always"and a>=X.BG_GRACE then return false,"frozen"end;return(b%X.BG_DIVISOR)==0,"drowsy"end
local function aE(a,b,c)if not a or not a.background then return end
if b then
a.bgSince,a.bgTicks=nil,0 elseif not a.bgSince then a.bgSince,a.bgTicks=c or aa.uptime(),0 end end
function X.bgState(a,b)local c=Y[a]if
not c or not c.background or not c.bgSince then return"live"end
local e,d=X.bgShouldResume(c.background,
(b or aa.uptime())-c.bgSince,c.bgTicks)return d end
function X.endPrograms(a)local b=0;for d,c in pairs(Y)do
if
c.background and c.display==a and c.state~=_.DEAD then X.kill(d,{kernel=true})b=b+1 end end;return b end
local function aR(a,b,c)if not a.background then return false end;local d=a.display and ac[a.display]or
nil
if b==d or
(not a.display and b==ab)or b==c then aE(a,true)return false end
if(a.sigTail or 0)>= (a.sigHead or 1)then return false end;aE(a,false)
local e=X.bgShouldResume(a.background,aa.uptime()- (a.bgSince or 0),a.bgTicks)a.bgTicks=a.bgTicks+1;return not e end
local function aS(a,b,c)if not a.signalInterest then return false end
if a._coopYield then return false end;if c or not b or b[1]==nil then return false end;if a.sigHead==nil then a.sigHead,a.sigTail=1,
#a.signals end;if
a.sigTail>=a.sigHead then return false end
return not a.signalInterest[b[1]]end
function X.hasQueued()local a=aa.uptime()
for c,b in pairs(Y)do
if
b.state~=_.DEAD and
type(b.signals)=="table"and not
(b._coopYield and b._pausedTo and b._pausedTo>a)then local d=b.sigHead or 1;local e=b.sigTail or#b.signals
if e>=d then return true end end end;return false end
function X.restFor(a)local b=aa.uptime()
for d,c in pairs(Y)do
if c._coopYield and c.state~=_.DEAD and
not c.bgSince then local e=(c._pausedTo or 0)-b;if
e<=0 then return 0 end;if e<a then a=e end end end;return a end
function X.tick(a)if as then aN()end;local e=aw;local b=a and a[1]and aJ[a[1]]if b and(
a[1]==aj or a[1]==aI)then
aL(a[1],a[2],a[3],a[4])end;local c=ab
if b and a[2]then local f=aM()
if f then local h;local g=a[1]
if g==aj or
g==aI or g=="clipboard"then
h=f.displayForKeyboard(a[2])elseif
g=="touch"or g=="drag"or g=="drop"or g=="scroll"then h=f.displayForScreen(a[2])end;if h then c=ac[h]or ab end end end
for g,f in ipairs(e)do local h=Y[f]
if h and h.state~=_.DEAD then local j=h.coroutine
local i=coroutine.status(j)
if i=="dead"then h.state=_.DEAD;ae()elseif i==ao and aS(h,a,b)then elseif

i==ao and b and h.midWork and f~=c and(h.letBy or 0)<aO then h.letBy=(h.letBy or 0)+1 elseif i==ao and aR(h,f,c)then elseif i==ao then Z=f
h.state=_.RUNNING;h.letBy=nil;local n=aa.uptime()h._resumeStart=n;local k=nil;if h.sigHead==nil then h.sigHead,h.sigTail=1,
#h.signals end
if h._coopYield then
h._coopYield=false
if a and a[1]~=nil then local o;if b then o=(f==c)else
o=not(h.signalInterest and
not h.signalInterest[a[1]])end;if o then
ah(h,table.unpack(a,1,a.n))end end elseif h.sigTail>=h.sigHead then
if a and a[1]~=nil then local o;if b then o=(f==c)else
o=not(h.signalInterest and not
h.signalInterest[a[1]])end;if o then
ah(h,table.unpack(a,1,a.n))end end;k=h.signals[h.sigHead]h.signals[h.sigHead]=nil;h.sigHead=h.sigHead+
1 elseif b then if f==c then k=a end else k=a end;local l,m
if k then if k[1]==aj then h.readKeys=true end
l,m=coroutine.resume(j,table.unpack(k,1,k.n or#k))else l,m=coroutine.resume(j)end;h.cpuTime=h.cpuTime+ (aa.uptime()-n)
h.lastRun=aa.uptime()
if not l then h.state=_.DEAD;h.error=tostring(m)ae()elseif
coroutine.status(j)=="dead"then h.state=_.DEAD;ae()elseif h.state==_.DEAD then ae()else
h.state=h.tsr and _.TSR or _.READY end;Z=nil end end end;for g,f in pairs(Y)do
if f.state==_.DEAD then if f.coroutine then f.coroutine=nil end;aB(g,f)end end;local d={}for f,g in pairs(Y)do if
g.state==_.DEAD then d[#d+1]=f end end;if#d>3 then
table.sort(d)for f=1,#d-3 do Y[d[f]]=nil end end
for f,g in pairs(ac)do
if
not Y[g]or Y[g].state==_.DEAD then local h=Y[g]if
h and h.parent and Y[h.parent]and Y[h.parent].state~=_.DEAD and
Y[h.parent].display==f then ac[f]=h.parent else
ac[f]=nil end end end end
function X.yield()if X.inProcess()then return coroutine.yield()end end
function X.sleep(a)
local b=aa.uptime()+ (tonumber(a)or 0)
if X.inProcess()then
if b<=aa.uptime()then X.yieldCooperative()return end;local c=Y[Z]while aa.uptime()<b and not c.stopProgram do
coroutine.yield()end;return end
while aa.uptime()<b do
local d=math.min(0.05,b-aa.uptime())local c=package.loaded[aH]
if type(c)=="table"and
type(c.pull)=="function"then
if c.keep then c.keep(c.pull(d))else c.pull(d)end else aa.pullSignal(d)end end end;function X.count()local a=0
for c,b in pairs(Y)do if b.state~=_.DEAD then a=a+1 end end;return a end
function X.vitals(a)local b=Y[a]if not b or b.state==
_.DEAD then return nil end;local d=aa.uptime()
local function e(g)if
type(g)~="table"then return nil end;local h={}for i,j in pairs(g)do
if j then h[#h+1]=i end end
table.sort(h,function(i,j)
return tostring(i)<tostring(j)end)return h end
local c=b._coopYield and b._pausedTo and b._pausedTo-d or 0;local f=X.bgState(a,d)
return
{gen=b.gen,created=b.created,cmd=b.cmd,cwd=b.cwd,queued=math.max(0,
(b.sigTail or#b.signals)- (b.sigHead or 1)+1),ports=e(b.modemPorts),wants=e(b.signalInterest),left=
c>0 and c or nil,doing=
(a==Z and"running")or(f~="live"and f)or(c>0 and"pausing")or
(b._coopYield and"busy")or
(b.programWaits and"program")or"waiting"}end;X.STATE=_;return X