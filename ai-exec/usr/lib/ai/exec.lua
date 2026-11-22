
local bu,bZ,b_,ca,bc,bL,bv,cb,bw,bM,bj,aJ,bx,aR="ai-exec","ai_disabled","busy: a proposal is waiting for a person","declined","failed","invalid","invalid_","invalid_verb","mutate","needs_confirm","number","refused","say_tier","string"local aI={}aI.VERSION="1.0.0"local cl,cm,by,bN=0,1,2,3
local bO={[0]="GUEST",[1]="USER",[2]="ADMIN",[3]="ROOT"}local bd=bu;local bz="/etc/ai-exec.cfg"
local bo={uplink=nil,enabled=true,turn_timeout=120,ping_timeout=8,max_utterance=400,max_reply=1200,max_rationale=200,rate_window=60,rate_max=6,retry_window=600,retry_max=2,confirm_ttl=60,digest_jobs=10,digest_events=10,say_tier=by,confirm_tier=by,templates_dir="/usr/share/ai-templates"}local aK,aV,aW,aX,ba,aT,bA,aY,bq,bk
local function be(...)for a=1,select("#",...)do
local c,b=pcall(require,(select(a,...)))if c and b then return b end end end;local aH={}local bl=false;local br=nil;local bm=0;local aZ=nil;local bf=nil;local aP=nil;local bg={}local bh={}local bb={}
local bn,bs={},0;local cc=80;local bi=nil;local bB=nil;local bC=nil
local function aL(a,b)
a=tostring(a or""):gsub("%c"," "):gsub("%s+"," "):gsub("^ ",""):gsub(" $","")if b and#a>b then a=a:sub(1,b).."..."end;return a end
local function cd(a,b)
a=tostring(a or""):gsub("\r\n?","\n"):gsub("[%z\1-\9\11-\31\127]"," ")if b and#a>b then a=a:sub(1,b).."..."end;return a end
local function aU(a)if
type(a)~=aR or#a>32 or not a:match("^[a-z][a-z0-9_]*$")then return nil end;return a end
local function aM(a)a=tonumber(a)if not a or a~=a or a==math.huge or
a==-math.huge then return nil end;return math.floor(
a*100+0.5)/100 end;local aN={}aI.VERBS=aN;local function bD()
return{domain_id={type="int",required=true,min=1,max=1e6}}end;local function bE(a)return
{job_id={type="int",required=a,min=1,max=1e9}}end
local function bF(a,b)
local c=
type(a.last_snapshot)=="table"and a.last_snapshot or{}
return
{domain_id=aM(a.domain_id),state=aU(a.state),workers=aM(a.worker_count),busy=aM(c.workers_busy),queue_depth=aM(c.queue_depth),errors_last_min=aM(c.errors_last_min),heartbeat_age=
a.last_heartbeat and aM(b-a.last_heartbeat)or nil}end
local function bP(a,b)
local c,d=string.match(tostring(a.assignments or""),"^(%d+)/(%d+)$")return
{job_id=aM(a.job_id),state=aU(a.state),done=aM(c),assignments=aM(d),age=
a.submitted_at and aM(b-a.submitted_at)or nil}end
local ce={state=true,status=true,to=true,from=true,external_type=true,outcome=true,verb=true}
local function bQ(a,b)
local c={kind=aU(a.kind),age=aM(b- (a.time or b))}
if type(a.detail)=="table"then
for d,e in pairs(a.detail)do if
type(d)==aR and d:match("^[a-z_]+$")and#d<=24 then
if type(e)==bj then c[d]=aM(e)elseif ce[d]then c[d]=aU(e)end end end end;return c end
aN.none={kind="none",args={},doc="do nothing; the right answer when the cluster is healthy"}
aN.status={kind="read",args={},doc="cluster summary",run=function()local a=aK.status()return
{managers=a.managers,jobs=a.jobs,storage=a.storage and
{kind=aU(a.storage.kind),members=
a.storage.members and#a.storage.members or nil}or nil}end}
aN.managers={kind="read",args={domain_id={type="int",min=1,max=1e6}},doc="list Managers, or one by domain_id",run=function(b)
local c=aX.uptime()
if b.domain_id then local d,e=aK.getManager(b.domain_id)if not d then
return nil,e or"no_such_domain"end;return bF(d,c)end;local a={}
for e,d in ipairs(aK.listManagers()or{})do a[#a+1]=bF(d,c)end;return a end}
aN.jobs={kind="read",args=bE(false),doc="list jobs, or one by job_id",run=function(b)local c=aX.uptime()
if b.job_id then
local d,f=aK.getJob(b.job_id)if not d then return nil,f end;local e={}
for h,g in ipairs(d.assignments_list or{})do local i=
aU(g.state)or"other"e[i]=(e[i]or 0)+1 end;return
{job_id=aM(d.job_id),state=aU(d.state),retry_policy=aU(d.retry_policy),assignments=e,age=
d.submitted_at and aM(c-d.submitted_at)or nil}end;local a={}
for e,d in ipairs(aK.listJobs()or{})do a[#a+1]=bP(d,c)end;return a end}
aN.storage={kind="read",args={},doc="the Public storage tier",run=function()local a=aK.storageStatus()if not a then
return{configured=false}end;local b={}for c,d in ipairs(a.members or{})do
b[c]=aM(d.free_bytes)end
return
{configured=true,kind=aU(a.kind),members=a.members and#a.members or 1,free_bytes=b,used_bytes=aM(a.used_bytes),capacity_bytes=aM(a.capacity_bytes)}end}
aN.log={kind="read",args={n={type="int",min=1,max=20}},doc="recent cluster events (ids and codes only)",run=function(b)
local c,a=aX.uptime(),{}for e,d in ipairs(aK.recentEvents(b.n or 10)or{})do
a[#a+1]=bQ(d,c)end;return a end}
aN.config_show={kind="read",args={},doc="the Master's numeric settings",run=function()local b,a=aK.getConfig()or{},{}
for c,d in pairs(b)do if
type(c)==aR and type(d)==bj then a[c]=aM(d)end end;return a end}
aN.drain={kind=bw,args=bD(),doc="stop new work going to a Manager (undrain reverses it)",run=function(b)
return aK.drainManager(b.domain_id)end}
aN.undrain={kind=bw,args=bD(),doc="let a drained Manager take work again",run=function(b)
return aK.undrainManager(b.domain_id)end}
aN.cancel={kind=bw,args=bE(true),doc="cancel a job that is still running",run=function(b)return aK.cancelJob(b.job_id)end}
aN.retry={kind=bw,args=bE(true),perJob=true,doc="run a failed job again (at most 2 per job per 10 minutes)",run=function(b)
return aK.retryJob(b.job_id)end}
aN.forget={kind="gated",args=bD(),doc="remove an offline Manager's registration (a person must confirm)",run=function(b)
return aK.forgetManager(b.domain_id)end}
aN.submit={kind="gated",args={template={type="name",required=true},params={type="params"}},doc="submit a job from an operator-written template (a person must confirm)",run=function(b)return aI._submitTemplate(b.template,
b.params or{})end}
local cf={lua=true,component=true,run=true,service=true,pkg=true,internet=true,rs=true,redstone=true,robot=true,pair=true,config_set=true,shell=true,exec=true,eval=true}
local function bR(a,b,c)
if type(a)~=bj or a~=math.floor(a)then return nil,bv..
c..": not a whole number"end
if
(b.min and a<b.min)or(b.max and a>b.max)then return nil,bv..c..": out of range"end;return a end
local function bS(b,a)local d=aN[b].args or{}if a==nil then a={}end;if type(a)~="table"then return nil,
"invalid_args: not a table"end;local c={}
for e,f in pairs(a)do if
type(e)~=aR or not d[e]then
return nil,"invalid_args: "..b..
" takes no '"..aL(tostring(e),24).."'"end end
for e,f in pairs(d)do local g=a[e]
if g==nil then
if f.required then return nil,"missing_argument: "..e end elseif f.type=="int"then local h,i=bR(g,f,e)if not h then return nil,i end;c[e]=h elseif f.type=="name"then
if

type(g)~=aR or not g:match("^[%w][%w_%-]*$")or#g>32 then return nil,bv..e..": not a template name"end;c[e]=g elseif f.type=="params"then if type(g)~="table"then
return nil,"invalid_params: not a table"end;local i,h={},0
for j,k in pairs(g)do h=h+1;if h>16 then
return nil,"invalid_params: too many"end
if type(j)~=aR or
not j:match("^[%a_][%w_]*$")then return nil,"invalid_params: bad name"end;local l=type(k)if
l~=bj and l~="boolean"and not(l==aR and#k<=64)then
return nil,"invalid_params: "..j.." is not a scalar"end;i[j]=k end;c[e]=i end end;return c end
local cg={aR,"math","table","tostring","tonumber","pairs","ipairs","select","type","error","assert"}
local function bG(a)
local b=(aH.templates_dir or bo.templates_dir).."/"..a..".lua"
if
not(aT and aT.exists and aT.exists(b))then return nil,"no_such_template: "..a end;local d=aT.readFile(b)
if type(d)~=aR then return nil,"read_failed: "..a end;local e={}for j,i in ipairs(cg)do e[i]=_G[i]end
local f,g=load(d,"="..b,"t",e)
if not f then return nil,"template_broken: "..aL(g,120)end;local h,c=pcall(f)
if not h or type(c)~="table"or
type(c.build)~="function"then return nil,"template_broken: "..
a.." does not return { params, build }"end;return c,b end
local function bT(a,b)
local d=type(a.params)=="table"and a.params or{}local c={}
for e in pairs(b)do if not d[e]then
return nil,"invalid_params: the template takes no '"..e.."'"end end
for e,f in pairs(d)do local g=b[e]if g==nil then g=f.default end
if g==nil then if f.required~=false then return nil,
"missing_argument: "..e end elseif f.type=="int"then
local h,i=bR(g,f,e)if not h then return nil,i end;c[e]=h elseif f.type=="bool"then
if type(g)~="boolean"then return nil,bv..e..
": not true/false"end;c[e]=g elseif f.type=="choice"then local h=false;for j,i in ipairs(f.choices or{})do
if g==i then h=true end end;if not h then return nil,
bv..e..": not one of the choices"end;c[e]=g else return nil,"template_broken: param "..e..
" has no usable type"end end;return c end
function aI.templates()local b=aH.templates_dir or bo.templates_dir;local a={}if not
(aT and
aT.list and aT.exists and aT.exists(b))then return a end
for d,c in ipairs(
aT.list(b)or{})do
local e=tostring(c):match("^([%w][%w_%-]*)%.lua$")
if e then local f=bG(e)
if f then local g={}
for i,h in
pairs(type(f.params)=="table"and f.params or{})do g[i]={type=h.type,min=h.min,max=h.max,choices=h.choices}end
a[#a+1]={name=e,description=aL(f.description,100),params=g}end end end
table.sort(a,function(c,d)return c.name<d.name end)return a end
function aI._submitTemplate(a,b)local d,f=bG(a)if not d then return nil,f end;local e,g=bT(d,b)
if not e then return nil,g end;local h,c=pcall(d.build,e)if not h or type(c)~="table"then
return nil,
"template_broken: build failed: "..aL(tostring(c),120)end
c.submitted_by="ai:"..a;return aK.submit(c)end
local function aS(b,c,a)bs=bs+1;local d={seq=bs,at=aX.uptime(),who=b,text=c}if a then
for e,f in pairs(a)do d[e]=f end end;bn[#bn+1]=d
while#bn>cc do table.remove(bn,1)end;return d end
local function aQ(e,a,f,b,d,c)local g={actor="ai",verb=aU(e)or bL,outcome=f}
for j,i in pairs(
type(a)=="table"and a or{})do if type(i)==bj then g[j]=i end end;if type(a)=="table"and type(a.template)==aR then
g.template=a.template end;if b then g.err=aL(b,80)end;if
d and d~=""then g.rationale=aL(d,aH.max_rationale)end;if c then
g.approved_by=c end;if bq and bq.pushEvent then
pcall(bq.pushEvent,"ai_intent",g)end;local h={}for j,i in
pairs(type(a)=="table"and a or{})do
if type(i)~="table"then h[#h+1]=j.."="..tostring(i)end end;table.sort(h)
ba.info(bd,string.format("ai intent %s{%s}: %s%s%s",tostring(e),table.concat(h,","),f,
b and(" "..aL(b,80))or"",c and
(" (approved by "..c..")")or""))end
local function aO(b,c,d,a,e)
bb[#bb+1]={turn_id=b,verb=aU(c),outcome=d,err=a and aL(a,120)or nil,data=e}while#bb>5 do table.remove(bb,1)end end;local function bH(a,b,c)local d={}for f,e in ipairs(a)do if c-e<b then d[#d+1]=e end end
return d end
local function bp(a)
if aP and a>=aP.expires then
aS("exec",
"The proposal "..aP.summary.." expired unconfirmed.")aQ(aP.verb,aP.args,"expired",nil,nil,nil)
aO(aP.turn_id,aP.verb,"expired")aP=nil end;return aP end
local function ch(b,c,a)if bp(a)then return false,b_ end;bg=bH(bg,aH.rate_window,a)
if#bg>=
aH.rate_max then return false,
string.format("rate_limited: %d changes in %ds",#bg,aH.rate_window)end
if aN[b].perJob then local d=c.job_id
bh[d]=bH(bh[d]or{},aH.retry_window,a)
if#bh[d]>=aH.retry_max then return false,
string.format("rate_limited: job %d retried %d times in %ds",d,#bh[d],aH.retry_window)end end;return true end
local function ci(c,a,b)bg[#bg+1]=b;if aN[c].perJob then bh[a.job_id]=bh[a.job_id]or{}
table.insert(bh[a.job_id],b)end end;local bU="ABCDEFGHJKLMNPQRSTUVWXYZ23456789"
local function bI(b,a)local d={}
for e in pairs(a or{})do d[#d+1]=e end;table.sort(d)local c={b}
for f,e in ipairs(d)do local g=a[e]
if type(g)=="table"then local h={}for j in
pairs(g)do h[#h+1]=j end;table.sort(h)local i={}for f,j in ipairs(h)do
i[#i+1]=j.."="..
type(g[j])..":"..tostring(g[j])end;c[#c+1]=e.."={"..
table.concat(i,",").."}"else c[#c+1]=e.."="..type(g)..":"..
tostring(g)end end;return table.concat(c,"|")end
local function bV(a)
if aY and aY.hmac then local c,b=pcall(aY.hmac,bC,a)if c and b then return b end end;return bC.."|"..a end
local function bt()local a=
(aY and aY.token and select(2,pcall(aY.token)))or nil;local b={}
for c=1,6 do
local e=
type(a)==aR and#a>=c and a:byte(c)or math.random(0,255)local d=(e%#bU)+1;b[c]=bU:sub(d,d)end;return table.concat(b)end
local function cj(b,a)
if b=="submit"then local d={}for e,f in pairs(a.params or{})do
d[#d+1]=e.."="..tostring(f)end;table.sort(d)return
"submit template '"..a.template..
"'".. (
#d>0 and(
" ("..table.concat(d,", ")..")")or"")end;local c={}
for d,e in pairs(a)do c[#c+1]=d.." "..tostring(e)end;table.sort(c)
return b.. (
#c>0 and(" "..table.concat(c,", "))or"")end
local function bJ(a,b)local d,c,e=pcall(aN[a].run,b)if not d then return nil,
"exec_failed: "..aL(tostring(c),120)end;if
c==nil or c==false then return nil,e or bc end;return c==true and{}or c end
function aI.evaluate(b,a)local f=aX.uptime()
if type(b)~="table"then return{outcome="none"}end;local c=b.verb;local e=aL(b.rationale,aH.max_rationale)
if type(c)~=aR then aQ(bL,
nil,aJ,cb,e)aO(a,bL,aJ,cb)return{outcome=aJ,err=cb}end;c=c:lower()local g=aN[c]if not g then
local k=cf[c]and("denied_verb: "..c)or(
"unknown_verb: "..aL(c,24))aQ(aU(c)or bL,nil,aJ,k,e)aO(a,c,aJ,k)
return{outcome=aJ,err=k}end
if
g.kind=="none"then aO(a,"none","none")return{outcome="none"}end;if not aH.enabled then aQ(c,nil,aJ,bZ,e)aO(a,c,aJ,bZ)
return{outcome=aJ,err=bZ}end;local d,h=bS(c,b.args)if not d then
aQ(c,nil,aJ,h,e)aO(a,c,aJ,h)return{outcome=aJ,err=h}end
if
g.kind=="read"then local k,l=bJ(c,d)if not k then aQ(c,d,bc,l,e)aO(a,c,bc,l)
return{outcome=bc,err=l}end;aQ(c,d,"ok",nil,e)
aO(a,c,"ok",nil,k)return{outcome="ok",data=k}end
if g.kind==bw then local n,l=ch(c,d,f)if not n then aQ(c,d,aJ,l,e)aO(a,c,aJ,l)
return{outcome=aJ,err=l}end;ci(c,d,f)local k,m=bJ(c,d)if not k then
aQ(c,d,bc,m,e)aO(a,c,bc,m)return{outcome=bc,err=m}end;aQ(c,d,"ok",
nil,e)
aO(a,c,"ok",nil,type(k)==bj and{id=k}or nil)return{outcome="ok",data=k}end
if bp(f)then aQ(c,d,aJ,"busy",e)aO(a,c,aJ,b_)return{outcome=aJ,err=b_}end
if c=="submit"then local k,l=bG(d.template)
local m,n=k and bT(k,d.params or{})if not k or not m then local o=l or n;aQ(c,d,aJ,o,e)aO(a,c,aJ,o)
return{outcome=aJ,err=o}end end;local i=bI(c,d)local j=cj(c,d)
aP={token=bt(),verb=c,args=d,canon=i,bind=bV(i),expires=f+aH.confirm_ttl,rationale=e,turn_id=a,summary=j}aQ(c,d,bM,nil,e)aO(a,c,bM)return
{outcome=bM,token=aP.token,summary=j,expires_in=aH.confirm_ttl}end
function aI.confirm(a,b,c)local h=aX.uptime()local d=bp(h)if not d then
return false,"no_pending: nothing is waiting for confirmation"end
if
type(b)~=aR or b:upper()~=d.token then return false,"bad_token: that is not the waiting proposal's token"end;aP=nil;local e=a and a.user or"?"
if not c then aS("exec",e..
" declined "..d.summary..".")
aQ(d.verb,d.args,ca,nil,nil,e)aO(d.turn_id,d.verb,ca)return true,{outcome=ca}end
if bV(bI(d.verb,d.args))~=d.bind then
aQ(d.verb,d.args,aJ,"binding_mismatch",nil,e)return false,"binding_mismatch: the proposal changed after it was shown"end;local f,g=bJ(d.verb,d.args)
if not f then
aS("exec",d.summary.." (approved by "..e..
") failed: "..tostring(g))aQ(d.verb,d.args,bc,g,nil,e)
aO(d.turn_id,d.verb,bc,g)return true,{outcome=bc,err=g}end
aS("exec",d.summary.." done (approved by "..e..").")aQ(d.verb,d.args,"ok",nil,nil,e)aO(d.turn_id,d.verb,"ok",nil,
type(f)==bj and{id=f}or nil)
return
true,{outcome="ok",data=type(f)==bj and f or nil}end;local function bW()local c,b=pcall(aK.status)local a=c and type(b)=="table"if a and bB==
false then bi=(bi or 0)+1 end;bB=a
return a and b or nil end
function aI.digest()
local c=bW()local b=aX.uptime()
local a={digest_at=math.floor(b),epoch=bi,enabled=aH.enabled and true or false}if not c then a.cluster="down"return a end
a.managers,a.jobs,a.events={},{},{}for g,f in ipairs(aK.listManagers()or{})do
a.managers[#a.managers+1]=bF(f,b)end;local d,e={},{}
for g,f in
ipairs(aK.listJobs()or{})do local h=bP(f,b)if f.state=="pending"or f.state=="running"then
d[#d+1]=h else e[#e+1]=h end end
for f=1,math.min(#d,aH.digest_jobs)do a.jobs[#a.jobs+1]=d[f]end;for f=#e,1,-1 do if#a.jobs>=aH.digest_jobs then break end
a.jobs[#a.jobs+1]=e[f]end;if c.storage then
a.storage={kind=aU(c.storage.kind),members=
c.storage.members and#c.storage.members or 1}end;for g,f in ipairs(
aK.recentEvents(aH.digest_events)or{})do
a.events[#a.events+1]=bQ(f,b)end;if bp(b)then
a.pending={verb=aP.verb,expires_in=aM(aP.expires-b)}end;return a end;local function bK(b)return tostring(b):sub(1,8)end
local function bX(a)
if not
(
aH.uplink and aW and aW.TYPE and aW.TYPE.AI_REQ)then return false,"no_uplink"end
local c,b,d=pcall(aV.send,aH.uplink,aW.makePacket(aW.TYPE.AI_REQ,a,{to=aH.uplink}))
if not c then return false,"send_failed: "..tostring(b)end
if b==false then return false,"send_failed: "..tostring(d)end;return true end;local a_=nil
function aI.handle(b,a)if not bl then return end;if a~=aH.uplink then
ba.warn(bd,"AI_RES from "..bK(a)..
", which is not the configured uplink; dropped")return end;local c=
type(b)=="table"and b.payload or nil;if
type(c)~="table"then return end;if c.op=="pong"then
if a_ and c.nonce==a_.nonce then a_.answer=c end;return end;local d=aZ
if
not d or c.turn_id~=d.turn_id or c.nonce~=d.nonce then if
bf==nil and type(c.turn_id)==bj and c.turn_id<=bm then
bf={turn_id=c.turn_id,had_intent=type(c.intent)=="table"}end;return end
if aV.verifyPeer then local e,f=pcall(aV.verifyPeer,a)if not(e and f)then
ba.warn(bd,"AI_RES from "..
bK(a).." failed verifyPeer; dropped")return end end;d.answer=c end
local function bY(a,b)if aV.waitFor then return aV.waitFor(a,b)end
local c=aX.uptime()+b
while not a()do if aX.uptime()>=c then return false end;if
coroutine.isyieldable()then coroutine.yield()end end;return true end
function aI.say(a,b)if not bl then return nil,"not_running"end
if not aH.enabled then return nil,
"ai_disabled: `ai on` (root) to switch the agent on"end
if not aH.uplink then return nil,"no_uplink: set uplink in "..bz end
if aZ then return nil,"busy: a turn is already waiting for the uplink"end;local g=aL(b,aH.max_utterance)
if g==""then return nil,"missing_argument: text"end;local c={}
if bf then
c[#c+1]=aS("exec","The answer to turn "..bf.turn_id..
" arrived after you left".. (
bf.had_intent and"; its proposal was not acted on."or"."))aO(bf.turn_id,"late","not_acted")bf=nil end;bm=bm+1;local h=bm;local i=bt()..bt()local j=a and a.user or"?"
c[#c+1]=aS("you",g,{user=j})local k=bb;bb={}
local n={op="turn",turn_id=h,nonce=i,epoch=bi,text=g,digest=aI.digest(),results=k,templates=aI.templates()}aZ={turn_id=h,nonce=i,sent_at=aX.uptime(),by=j}local o,l=bX(n)if not o then
aZ=nil;bb=k
c[#c+1]=aS("exec","Could not reach the uplink: "..tostring(l))return{lines=c,err=l}end
local m=aZ
local p=bY(function()return m.answer~=nil end,aH.turn_timeout)aZ=nil
if not p then
c[#c+1]=aS("exec","The uplink did not answer in "..aH.turn_timeout.."s.")return{lines=c,err="uplink_timeout"}end;local e=m.answer;if e.op=="error"then
c[#c+1]=aS("exec","The uplink could not get an answer: "..aL(e.err,160))
return{lines=c,err="uplink_error: "..aL(e.err,80)}end;if
e.reply and e.reply~=""then
c[#c+1]=aS("ai",cd(e.reply,aH.max_reply))end;if e.history_reset then
c[#c+1]=aS("exec","The agent's memory was cleared: the cluster restarted since it last spoke.")end
local f=type(e.intent)==
"table"and e.intent or nil;local d=aI.evaluate(f,h)
if f and d.outcome~="none"then local r=
type(f.verb)==aR and aL(f.verb,24)or"?"
local q=(
f.rationale and f.rationale~="")and
(" Its reason, in its words: \""..
aL(f.rationale,aH.max_rationale).."\"")or""
if d.outcome=="ok"then
c[#c+1]=aS("exec","Ran "..r.."."..q,{data=d.data})elseif d.outcome==bM then
c[#c+1]=aS("exec","The agent proposes: "..d.summary..
"."..q..
" To allow it: ai confirm "..d.token..
" (within "..d.expires_in..
"s). To refuse: ai deny "..d.token,{token=d.token})else
c[#c+1]=aS("exec","Refused "..
r..": "..tostring(d.err).."."..q)end end;return{lines=c,outcome=d.outcome,token=d.token}end
function aI.ping()if not aH.uplink then return nil,"no_uplink"end
if a_ then return nil,"busy"end;a_={nonce=bt()}local b,c=bX({op="ping",nonce=a_.nonce})if
not b then a_=nil;return nil,c end;local a=a_
local d=bY(function()return a.answer~=nil end,aH.ping_timeout)a_=nil;if not d then return nil,"uplink_timeout"end
return
{proxy_ok=
a.answer.proxy_ok and true or false,backend=aL(a.answer.backend,40),model=aL(a.answer.model,60),err=
a.answer.err and aL(a.answer.err,120)or nil}end
function aI.status()local b=aX.uptime()local a=bp(b)
return
{running=bl,version=aI.VERSION,enabled=aH.enabled and true or false,uplink=aH.uplink,cluster_up=
bW()~=nil,epoch=bi,turns=bm,waiting=aZ~=nil,pending=
a and{summary=a.summary,token=a.token,expires_in=aM(a.expires-b)}or nil,changes_in_window=#bH(bg,aH.rate_window,b),rate_max=aH.rate_max}end
function aI.transcript(a)a=tonumber(a)or 0;local b={}for d,c in ipairs(bn)do
if c.seq>a then b[#b+1]=c end end;return b end
function aI.setEnabled(a)aH.enabled=a and true or false
ba.info(bd,"agent switched ".. (
aH.enabled and"on"or"off"))
aS("exec","The agent was switched ".. (aH.enabled and"on."or"off."))return true end
local ck={status=bx,transcript=bx,say=bx,ping=bx,templates=bx,confirm="confirm_tier",deny="confirm_tier",enable=bN,disable=bN}
function aI.endpoint(b,a,...)local c=ck[a]if not c then
return false,"unknown call: "..tostring(a)end;if type(c)==aR then
c=tonumber(aH[c])or by end
local d=b and tonumber(b.tier)or 0
if d<c then return false,
string.format("permission denied (need %s, have %s)",bO[c]or tostring(c),bO[d]or tostring(d))end;if a=="status"then return true,aI.status()end;if a=="transcript"then return true,
aI.transcript((...))end;if a=="templates"then
return true,aI.templates()end
if a=="say"then return true,aI.say(b,(...))end;if a=="ping"then return true,aI.ping()end;if a=="confirm"then return true,
aI.confirm(b,(...),true)end;if a=="deny"then return true,
aI.confirm(b,(...),false)end;if a=="enable"then return true,
aI.setEnabled(true)end;if a=="disable"then return true,
aI.setEnabled(false)end end
function aI.loadConfig(a)local b={}for c,d in pairs(bo)do b[c]=d end;a=a or bz
if aT and aT.exists and
aT.exists(a)then local c=aT.readFile(a)local d=type(c)==aR and bA and
bA.decode(c)
if type(d)=="table"then
for e,f in pairs(d)do if bo[e]~=nil or e==
"uplink"then if type(f)==type(bo[e])or e=="uplink"then
b[e]=f end end end else
ba.warn(bd,a.." did not decode; using defaults (no uplink)")end end
if b.uplink~=nil and
(type(b.uplink)~=aR or not
b.uplink:match("^%x%x%x%x%x%x%x%x%-%x%x%x%x%-%x%x%x%x%-%x%x%x%x%-%x%x%x%x%x%x%x%x%x%x%x%x$"))then
ba.warn(bd,
"uplink must be a FULL modem address; ignoring "..tostring(b.uplink))b.uplink=nil end;aH=b;return b end
function aI.start(a)a=a or{}if bl then return true end
aX=a.computer or require("computer")
ba=a.log or be("kernel.log")or
{info=function()end,warn=function()end,error=function()end}aT=a.fs or be("kernel.fs","filesystem")bA=a.serialize or
require("kernel.serialize")
aY=a.crypto or be("kernel.crypto")aV=a.net or be("kernel.net")
aK=a.api or be("cluster.api")bq=a.state or be("cluster.state")
bk=a.ipc or be("kernel.ipc")if not aV then return false,"no_network"end;if not aK then return false,
"cluster-master is not installed (no cluster.api)"end
aW=

a.protocol or(aV.getProtocol and aV.getProtocol())or be("kernel.net.protocol")if not
(aW and aW.TYPE and aW.TYPE.AI_REQ and aW.TYPE.AI_RES)then
return false,"this TOS has no AI_REQ packet type; update TOS first"end
aI.loadConfig(a.config_path)
local b=aY and aY.token and select(2,pcall(aY.token))or nil
bC=type(b)==aR and b or tostring(math.random())..
tostring(aX.uptime())bi=bi or 1;br=aV.on(aW.TYPE.AI_RES,aI.handle)if
bk and bk.register then bk.register(bu,aI.endpoint,bu)end
bl=true;if not aH.uplink then
ba.warn(bd,"no uplink configured: set uplink in "..bz.." to the uplink box's full address")end
ba.info(bd,"up: uplink "..
(
aH.uplink and bK(aH.uplink)or"none")..", agent ".. (
aH.enabled and"on"or"off"))return true end
function aI.stop()if br~=nil and aV and aV.off and aW then
pcall(aV.off,aW.TYPE.AI_RES,br)end;if bk and bk.unregister then
pcall(bk.unregister,bu,bu)end;br,bl=nil,false;aZ,aP,a_=nil,nil,nil;return true end;function aI.isRunning()return bl end
aI._internal={canonical=bI,checkArgs=bS,line=aL,code=aU,reset=function()bm,aZ,bf,aP=0,nil,nil,nil
bg,bh,bb,bn,bs={},{},{},{},0;bi,bB=1,nil end,pending=function()return aP end,outstanding=function()return aZ end,results=function()return
bb end,setConfig=function(a,b)aH[a]=b end}return aI