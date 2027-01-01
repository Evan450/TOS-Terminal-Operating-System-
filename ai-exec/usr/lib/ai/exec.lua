
local bL,ct,cu,cv,bs,bM,bB,cw,bF,cb,bk,aW,bN,bd="ai-exec","ai_disabled","busy: a proposal is waiting for a person","declined","failed","invalid","invalid_","invalid_verb","mutate","needs_confirm","number","refused","say_tier","string"local aU={}aU.VERSION="1.2.0"local bh=require("ai.guard")local cJ,cK,bO,cc=0,1,2,3
local cd={[0]="GUEST",[1]="USER",[2]="ADMIN",[3]="ROOT"}local bq=bL;local bP="/etc/ai-exec.cfg"
local bC={uplink=nil,guard=nil,guard_timeout=8,guard_silence=30,enabled=true,turn_timeout=120,ping_timeout=8,max_utterance=400,max_reply=1200,max_rationale=200,rate_window=60,rate_max=6,retry_window=600,retry_max=2,confirm_ttl=60,digest_jobs=10,digest_events=10,say_tier=bO,confirm_tier=bO,templates_dir="/usr/share/ai-templates"}local aZ,bf,bi,be,bl,bj,bQ,bn,bG,bx
local function bo(...)for a=1,select("#",...)do
local c,b=pcall(require,(select(a,...)))if c and b then return b end end end;local aT={}local by=false;local bH=nil;local bz=0;local bp=nil;local bt=nil;local bb=nil;local bu={}local bv={}local br={}
local bA,bI={},0;local cx=80;local bw=nil;local bR=nil;local bS=nil;local ce={"uplink","guard"}
local function aX(a,b)
a=tostring(a or""):gsub("%c"," "):gsub("%s+"," "):gsub("^ ",""):gsub(" $","")if b and#a>b then a=a:sub(1,b).."..."end;return a end
local function cy(a,b)
a=tostring(a or""):gsub("\r\n?","\n"):gsub("[%z\1-\9\11-\31\127]"," ")if b and#a>b then a=a:sub(1,b).."..."end;return a end
local function bg(a)if
type(a)~=bd or#a>32 or not a:match("^[a-z][a-z0-9_]*$")then return nil end;return a end
local function a_(a)a=tonumber(a)if not a or a~=a or a==math.huge or
a==-math.huge then return nil end;return math.floor(
a*100+0.5)/100 end;local aV={}aU.VERBS=aV;local function bT()
return{domain_id={type="int",required=true,min=1,max=1e6}}end;local function bU(a)return
{job_id={type="int",required=a,min=1,max=1e9}}end
local function bV(a,b)
local c=
type(a.last_snapshot)=="table"and a.last_snapshot or{}
return
{domain_id=a_(a.domain_id),state=bg(a.state),workers=a_(a.worker_count),busy=a_(c.workers_busy),queue_depth=a_(c.queue_depth),errors_last_min=a_(c.errors_last_min),heartbeat_age=
a.last_heartbeat and a_(b-a.last_heartbeat)or nil}end
local function cf(a,b)
local c,d=string.match(tostring(a.assignments or""),"^(%d+)/(%d+)$")return
{job_id=a_(a.job_id),state=bg(a.state),done=a_(c),assignments=a_(d),age=
a.submitted_at and a_(b-a.submitted_at)or nil}end
local cz={state=true,status=true,to=true,from=true,external_type=true,outcome=true,verb=true}
local function cg(a,b)
local c={kind=bg(a.kind),age=a_(b- (a.time or b))}
if type(a.detail)=="table"then
for d,e in pairs(a.detail)do if
type(d)==bd and d:match("^[a-z_]+$")and#d<=24 then
if type(e)==bk then c[d]=a_(e)elseif cz[d]then c[d]=bg(e)end end end end;return c end;local bJ=15
local function ch(a)local b=#a;if b<=bJ then return a end;return
{total=b,newest=table.move(a,b-bJ+1,b,1,{})}end
aV.none={kind="none",args={},doc="do nothing; the right answer when the cluster is healthy"}
aV.status={kind="read",args={},doc="cluster summary",run=function()local a=aZ.status()return
{managers=a.managers,jobs=a.jobs,storage=a.storage and
{kind=bg(a.storage.kind),members=
a.storage.members and#a.storage.members or nil}or nil}end}
aV.managers={kind="read",args={domain_id={type="int",min=1,max=1e6}},doc="list Managers, or one by domain_id",run=function(b)
local c=be.uptime()
if b.domain_id then local d,e=aZ.getManager(b.domain_id)if not d then
return nil,e or"no_such_domain"end;return bV(d,c)end;local a={}
for e,d in ipairs(aZ.listManagers()or{})do a[#a+1]=bV(d,c)end;return ch(a)end}
aV.jobs={kind="read",args=bU(false),doc="list jobs, or one by job_id",run=function(b)local c=be.uptime()
if b.job_id then
local d,f=aZ.getJob(b.job_id)if not d then return nil,f end;local e={}
for h,g in ipairs(d.assignments_list or{})do local i=
bg(g.state)or"other"e[i]=(e[i]or 0)+1 end;return
{job_id=a_(d.job_id),state=bg(d.state),retry_policy=bg(d.retry_policy),assignments=e,age=
d.submitted_at and a_(c-d.submitted_at)or nil}end;local a={}
for e,d in ipairs(aZ.listJobs()or{})do a[#a+1]=cf(d,c)end;return ch(a)end}
aV.storage={kind="read",args={},doc="the Public storage tier",run=function()local a=aZ.storageStatus()if not a then
return{configured=false}end;local b={}for c,d in ipairs(a.members or{})do
b[c]=a_(d.free_bytes)end
return
{configured=true,kind=bg(a.kind),members=a.members and#a.members or 1,free_bytes=b,used_bytes=a_(a.used_bytes),capacity_bytes=a_(a.capacity_bytes)}end}
aV.log={kind="read",args={n={type="int",min=1,max=20}},doc="recent cluster events (ids and codes only)",run=function(b)
local c,a=be.uptime(),{}for e,d in ipairs(aZ.recentEvents(b.n or 10)or{})do
a[#a+1]=cg(d,c)end;return a end}
aV.config_show={kind="read",args={},doc="the Master's numeric settings",run=function()local b,a=aZ.getConfig()or{},{}
for c,d in pairs(b)do if
type(c)==bd and type(d)==bk then a[c]=a_(d)end end;return a end}
aV.drain={kind=bF,args=bT(),doc="stop new work going to a Manager (undrain reverses it)",run=function(b)
return aZ.drainManager(b.domain_id)end}
aV.undrain={kind=bF,args=bT(),doc="let a drained Manager take work again",run=function(b)
return aZ.undrainManager(b.domain_id)end}
aV.cancel={kind=bF,args=bU(true),doc="cancel a job that is still running",run=function(b)return aZ.cancelJob(b.job_id)end}
aV.retry={kind=bF,args=bU(true),perJob=true,doc="run a failed job again (at most 2 per job per 10 minutes)",run=function(b)
return aZ.retryJob(b.job_id)end}
aV.guard_status={kind="read",args={},guard=true,doc="the reactor, and what its guard allows",run=function()return bh.status()end}
aV.setpoint={kind=bF,args={level={type=bk,required=true,min=0,max=1}},guard=true,tell=true,doc="ask for a rod level: 0 is rods fully in, 1 fully out; the guard at the reactor limits it",urgent=function(b)return
bh.lowers(b.level)end,run=function(b,c)return bh.setpoint(b.level,c)end}
aV.scram={kind="gated",args={},guard=true,doc="shut the reactor down with AZ-5 (a person must confirm)",run=function(b,a)return bh.scram(a)end}
aV.forget={kind="gated",args=bT(),doc="remove an offline Manager's registration (a person must confirm)",run=function(b)
return aZ.forgetManager(b.domain_id)end}
aV.submit={kind="gated",args={template={type="name",required=true},params={type="params"}},doc="submit a job from an operator-written template (a person must confirm)",run=function(b)return aU._submitTemplate(b.template,
b.params or{})end}
local cA={lua=true,component=true,run=true,service=true,pkg=true,internet=true,rs=true,redstone=true,robot=true,pair=true,config_set=true,shell=true,exec=true,eval=true}
local function ci(a,b,c)
if type(a)~=bk or a~=math.floor(a)then return nil,bB..
c..": not a whole number"end
if
(b.min and a<b.min)or(b.max and a>b.max)then return nil,bB..c..": out of range"end;return a end
local function cB(a,b,c)
if
type(a)~=bk or a~=a or a==math.huge or a==-math.huge then return nil,bB..c..": not a number"end
if
(b.min and a<b.min)or(b.max and a>b.max)then return nil,bB..c..": out of range"end;return a end
local function cj(b,a)local d=aV[b].args or{}if a==nil then a={}end;if type(a)~="table"then return nil,
"invalid_args: not a table"end;local c={}
for e,f in pairs(a)do if
type(e)~=bd or not d[e]then
return nil,"invalid_args: "..b..
" takes no '"..aX(tostring(e),24).."'"end end
for e,f in pairs(d)do local g=a[e]
if g==nil then
if f.required then return nil,"missing_argument: "..e end elseif f.type=="int"then local h,i=ci(g,f,e)if not h then return nil,i end;c[e]=h elseif f.type==bk then
local h,i=cB(g,f,e)if not h then return nil,i end;c[e]=h elseif f.type=="name"then
if type(g)~=bd or not
g:match("^[%w][%w_%-]*$")or#g>32 then return nil,bB..e..
": not a template name"end;c[e]=g elseif f.type=="params"then if type(g)~="table"then
return nil,"invalid_params: not a table"end;local i,h={},0
for j,k in pairs(g)do h=h+1;if h>16 then
return nil,"invalid_params: too many"end
if type(j)~=bd or
not j:match("^[%a_][%w_]*$")then return nil,"invalid_params: bad name"end;local l=type(k)if
l~=bk and l~="boolean"and not(l==bd and#k<=64)then
return nil,"invalid_params: "..j.." is not a scalar"end;i[j]=k end;c[e]=i end end;return c end
local cC={bd,"math","table","tostring","tonumber","pairs","ipairs","select","type","error","assert"}
local function bW(a)
local b=(aT.templates_dir or bC.templates_dir).."/"..a..".lua"
if
not(bj and bj.exists and bj.exists(b))then return nil,"no_such_template: "..a end;local d=bj.readFile(b)
if type(d)~=bd then return nil,"read_failed: "..a end;local e={}for j,i in ipairs(cC)do e[i]=_G[i]end
local f,g=load(d,"="..b,"t",e)
if not f then return nil,"template_broken: "..aX(g,120)end;local h,c=pcall(f)
if not h or type(c)~="table"or
type(c.build)~="function"then return nil,"template_broken: "..
a.." does not return { params, build }"end;return c,b end
local function ck(a,b)
local d=type(a.params)=="table"and a.params or{}local c={}
for e in pairs(b)do if not d[e]then
return nil,"invalid_params: the template takes no '"..e.."'"end end
for e,f in pairs(d)do local g=b[e]if g==nil then g=f.default end
if g==nil then if f.required~=false then return nil,
"missing_argument: "..e end elseif f.type=="int"then
local h,i=ci(g,f,e)if not h then return nil,i end;c[e]=h elseif f.type=="bool"then
if type(g)~="boolean"then return nil,bB..e..
": not true/false"end;c[e]=g elseif f.type=="choice"then local h=false;for j,i in ipairs(f.choices or{})do
if g==i then h=true end end;if not h then return nil,
bB..e..": not one of the choices"end;c[e]=g else return nil,"template_broken: param "..e..
" has no usable type"end end;return c end
function aU.templates()local b=aT.templates_dir or bC.templates_dir;local a={}if not
(bj and
bj.list and bj.exists and bj.exists(b))then return a end
for d,c in ipairs(
bj.list(b)or{})do
local e=tostring(c):match("^([%w][%w_%-]*)%.lua$")
if e then local f=bW(e)
if f then local g={}
for i,h in
pairs(type(f.params)=="table"and f.params or{})do g[i]={type=h.type,min=h.min,max=h.max,choices=h.choices}end
a[#a+1]={name=e,description=aX(f.description,100),params=g}end end end
table.sort(a,function(c,d)return c.name<d.name end)return a end
function aU._submitTemplate(a,b)local d,f=bW(a)if not d then return nil,f end;local e,g=ck(d,b)
if not e then return nil,g end;local h,c=pcall(d.build,e)if not h or type(c)~="table"then
return nil,
"template_broken: build failed: "..aX(tostring(c),120)end
c.submitted_by="ai:"..a;return aZ.submit(c)end
local function bc(b,c,a)bI=bI+1;local d={seq=bI,at=be.uptime(),who=b,text=c}if a then
for e,f in pairs(a)do d[e]=f end end;bA[#bA+1]=d
while#bA>cx do table.remove(bA,1)end;return d end
local function ba(f,a,g,b,d,c,e)local h={actor="ai",verb=bg(f)or bM,outcome=g}
if type(e)=="table"and
type(e.applied)==bk then h.applied=e.applied end;for l,j in pairs(type(a)=="table"and a or{})do if type(j)==bk then
h[l]=j end end
if type(a)=="table"and
type(a.template)==bd then h.template=a.template end;if b then h.err=aX(b,80)end;if d and d~=""then
h.rationale=aX(d,aT.max_rationale)end;if c then h.approved_by=c end
if
bG and bG.pushEvent then pcall(bG.pushEvent,"ai_intent",h)end;local i={}for l,j in pairs(type(a)=="table"and a or{})do
if type(j)~=
"table"then i[#i+1]=l.."="..tostring(j)end end;table.sort(i)
bl.info(bq,string.format("ai intent %s{%s}: %s%s%s",tostring(f),table.concat(i,","),g,
b and(" "..aX(b,80))or"",c and
(" (approved by "..c..")")or""))end
local function aY(b,c,d,a,e)
br[#br+1]={turn_id=b,verb=bg(c),outcome=d,err=a and aX(a,120)or nil,data=e}while#br>5 do table.remove(br,1)end end;local function bX(a,b,c)local d={}for f,e in ipairs(a)do if c-e<b then d[#d+1]=e end end
return d end
local function bD(a)
if bb and a>=bb.expires then
bc("exec",
"The proposal "..bb.summary.." expired unconfirmed.")ba(bb.verb,bb.args,"expired",nil,nil,nil)
aY(bb.turn_id,bb.verb,"expired")bb=nil end;return bb end
local function cD(a,c,b)
if aV[a].urgent and aV[a].urgent(c)then return true end;if bD(b)then return false,cu end;bu=bX(bu,aT.rate_window,b)
if#bu>=
aT.rate_max then return false,
string.format("rate_limited: %d changes in %ds",#bu,aT.rate_window)end
if aV[a].perJob then local d=c.job_id
bv[d]=bX(bv[d]or{},aT.retry_window,b)
if#bv[d]>=aT.retry_max then return false,
string.format("rate_limited: job %d retried %d times in %ds",d,#bv[d],aT.retry_window)end end;return true end
local function cE(c,a,b)bu[#bu+1]=b;if aV[c].perJob then bv[a.job_id]=bv[a.job_id]or{}
table.insert(bv[a.job_id],b)end end;local cl="ABCDEFGHJKLMNPQRSTUVWXYZ23456789"
local function bY(b,a)local d={}
for e in pairs(a or{})do d[#d+1]=e end;table.sort(d)local c={b}
for f,e in ipairs(d)do local g=a[e]
if type(g)=="table"then local h={}for j in
pairs(g)do h[#h+1]=j end;table.sort(h)local i={}for f,j in ipairs(h)do
i[#i+1]=j.."="..
type(g[j])..":"..tostring(g[j])end;c[#c+1]=e.."={"..
table.concat(i,",").."}"else c[#c+1]=e.."="..type(g)..":"..
tostring(g)end end;return table.concat(c,"|")end
local function cm(a)
if bn and bn.hmac then local c,b=pcall(bn.hmac,bS,a)if c and b then return b end end;return bS.."|"..a end
local function bE()local a=
(bn and bn.token and select(2,pcall(bn.token)))or nil;local b={}
for c=1,6 do
local e=
type(a)==bd and#a>=c and a:byte(c)or math.random(0,255)local d=(e%#cl)+1;b[c]=cl:sub(d,d)end;return table.concat(b)end
local function cF(a,b)if a=="scram"then return"to shut the reactor down (AZ-5)"end
if
a=="submit"then local d={}for e,f in pairs(b.params or{})do
d[#d+1]=e.."="..tostring(f)end;table.sort(d)return
"submit template '"..b.template..
"'".. (
#d>0 and(
" ("..table.concat(d,", ")..")")or"")end;local c={}
for d,e in pairs(b)do c[#c+1]=d.." "..tostring(e)end;table.sort(c)
return a.. (
#c>0 and(" "..table.concat(c,", "))or"")end
local function bZ(a,b,c)local f,d,g,e=pcall(aV[a].run,b,c)if not f then return nil,
"exec_failed: "..aX(tostring(d),120)end;if
d==nil or d==false then return nil,g or bs,e end
return d==true and{}or d,nil,e end;local function cG(b,a)if aV[b].tell then return a end
return type(a)==bk and{id=a}or nil end
local function cn(a)
local b=a and a.user or"?"local c=a and a.person and aX(a.person,32)if
not c or c==b then return b end;return c.." on "..b end
local function co(a,b)if not(a and a.may)then return true end
local c,d,e=pcall(a.may,b,aV[b].kind)if c and d==true then return true end;return false,"not_permitted: "..
aX(c and e or"nobody could say who may",100)end
function aU.evaluate(c,a,d,b)local k=be.uptime()
if type(c)~="table"then return{outcome="none"}end;local e=c.verb;local g=aX(c.rationale,aT.max_rationale)
if type(e)~=bd then ba(bM,
nil,aW,cw,g)aY(a,bM,aW,cw)return{outcome=aW,err=cw}end;e=e:lower()local j=aV[e]if not j then
local p=cA[e]and("denied_verb: "..e)or(
"unknown_verb: "..aX(e,24))ba(bg(e)or bM,nil,aW,p,g)aY(a,e,aW,p)
return{outcome=aW,err=p}end
if
j.kind=="none"then aY(a,"none","none")return{outcome="none"}end;if not aT.enabled then ba(e,nil,aW,ct,g)aY(a,e,aW,ct)
return{outcome=aW,err=ct}end;local f,l=cj(e,c.args)
if f and j.guard and not
bh.configured()then f,l=nil,"no_guard"end
if not f then ba(e,nil,aW,l,g)aY(a,e,aW,l)return{outcome=aW,err=l}end;local h=cF(e,f)local o,m=co(b,e)if not o then ba(e,f,aW,m,g)aY(a,e,aW,m)return
{outcome=aW,err=m,what=h}end
if j.kind=="read"then
local p,q,r=bZ(e,f,d)
if not p then ba(e,f,bs,q,g)aY(a,e,bs,q)return{outcome=bs,err=q,text=r,what=h}end;ba(e,f,"ok",nil,g)aY(a,e,"ok",nil,p)
return{outcome="ok",data=p,text=r,what=h}end
if j.kind==bF then local t,q=cD(e,f,k)if not t then ba(e,f,aW,q,g)aY(a,e,aW,q)return
{outcome=aW,err=q,what=h}end;cE(e,f,k)
local p,r,s=bZ(e,f,d)
if not p then ba(e,f,bs,r,g)aY(a,e,bs,r)return{outcome=bs,err=r,text=s,what=h}end;ba(e,f,"ok",nil,g,nil,p)aY(a,e,"ok",nil,cG(e,p))return
{outcome="ok",data=p,text=s,what=h}end;local i=bD(k)
if e=="scram"and i and i.verb~="scram"then
bc("exec","The proposal "..
i.summary.." was put aside: a shutdown is asked for.")ba(i.verb,i.args,"superseded",nil,nil,nil)
aY(i.turn_id,i.verb,"superseded")bb,i=nil,nil end
if i then ba(e,f,aW,"busy",g)aY(a,e,aW,cu)return{outcome=aW,err=cu,what=h}end
if e=="submit"then local p,q=bW(f.template)
local r,s=p and ck(p,f.params or{})if not p or not r then local t=q or s;ba(e,f,aW,t,g)aY(a,e,aW,t)
return{outcome=aW,err=t,what=h}end end;local n=bY(e,f)
bb={token=bE(),verb=e,args=f,canon=n,bind=cm(n),expires=k+aT.confirm_ttl,rationale=g,turn_id=a,summary=h,person=b and b.person,via=b and b.via}ba(e,f,cb,nil,g)aY(a,e,cb)return
{outcome=cb,token=bb.token,summary=h,what=h,expires_in=aT.confirm_ttl}end
function aU.confirm(a,c,b)local i=be.uptime()local d=bD(i)if not d then
return false,"no_pending: nothing is waiting for confirmation"end
if
type(c)~=bd or c:upper()~=d.token then return false,"bad_token: that is not the waiting proposal's token"end
if b and d.person and d.verb~="scram"and
d.person~= (a and a.person)then return false,
"not_yours: it was proposed to "..aX(d.person,32)..

", who can allow it with: "..tostring(d.via or"ai").." confirm "..d.token end
if b then local j,k=co(a,d.verb)if not j then return false,k end end;bb=nil;local e=cn(a)
if not b then
bc("exec",e.." declined "..d.summary..".")ba(d.verb,d.args,cv,nil,nil,e)
aY(d.turn_id,d.verb,cv)return true,{outcome=cv,verb=d.verb,what=d.summary}end
if cm(bY(d.verb,d.args))~=d.bind then
ba(d.verb,d.args,aW,"binding_mismatch",nil,e)return false,"binding_mismatch: the proposal changed after it was shown"end;local g,h,f=bZ(d.verb,d.args,e)
if not g then
bc("exec",d.summary.." (approved by "..
e..") failed: "..tostring(h).. (f and
(". "..f)or""))ba(d.verb,d.args,bs,h,nil,e)
aY(d.turn_id,d.verb,bs,h)return true,{outcome=bs,err=h,text=f,verb=d.verb,what=d.summary}end
bc("exec",d.summary.." done (approved by "..
e..").".. (f and(" "..f)or""))ba(d.verb,d.args,"ok",nil,nil,e)aY(d.turn_id,d.verb,"ok",nil,
type(g)==bk and{id=g}or nil)return
true,
{outcome="ok",data=type(g)==bk and g or nil,text=f,verb=d.verb,what=d.summary}end;local function cp()local c,b=pcall(aZ.status)local a=c and type(b)=="table"if a and bR==
false then bw=(bw or 0)+1 end;bR=a
return a and b or nil end
function aU.digest()
local c=cp()local b=be.uptime()
local a={digest_at=math.floor(b),epoch=bw,enabled=aT.enabled and true or false,guard=bh.digest()}if not c then a.cluster="down"return a end
a.managers,a.jobs,a.events={},{},{}local d=aZ.listManagers()or{}for g=1,math.min(#d,bJ)do
a.managers[g]=bV(d[g],b)end;if#d>bJ then a.managers_total=#d end
local e,f={},{}for h,g in ipairs(aZ.listJobs()or{})do local i=cf(g,b)
if g.state=="pending"or g.state==
"running"then e[#e+1]=i else f[#f+1]=i end end;for g=1,math.min(#e,aT.digest_jobs)
do a.jobs[#a.jobs+1]=e[g]end;for g=#f,1,-1 do if#
a.jobs>=aT.digest_jobs then break end
a.jobs[#a.jobs+1]=f[g]end;if c.storage then
a.storage={kind=bg(c.storage.kind),members=
c.storage.members and#c.storage.members or 1}end;for h,g in ipairs(
aZ.recentEvents(aT.digest_events)or{})do
a.events[#a.events+1]=cg(g,b)end;if bD(b)then
a.pending={verb=bb.verb,expires_in=a_(bb.expires-b)}end;return a end;local function bK(b)return tostring(b):sub(1,8)end
local function b_(a)
if not
(
aT.uplink and bi and bi.TYPE and bi.TYPE.AI_REQ)then return false,"no_uplink"end
local c,b,d=pcall(bf.send,aT.uplink,bi.makePacket(bi.TYPE.AI_REQ,a,{to=aT.uplink}))
if not c then return false,"send_failed: "..tostring(b)end
if b==false then return false,"send_failed: "..tostring(d)end;return true end
local function cH(a)local b,c=a.digest,{}
local f={function()
if b.events and b.events[1]then b.events={}return"events"end end,function()
if b.managers and b.managers[6]then b.managers_total=
b.managers_total or#b.managers
b.managers=table.move(b.managers,1,5,1,{})return"managers"end end,function()
local g
for i,h in ipairs(a.results)do if h.data~=nil then
h.data,h.err,g=nil,"too long to send: ask for one id, or fewer",true end end;return g and"what it asked for last"end,function()if
a.templates[1]then a.templates={}return"templates"end end}local d,e=b_(a)
for h,g in ipairs(f)do if d or
not tostring(e):find("too large",1,true)then break end;local i=g()
if i then
c[#c+1]=i;b.left_out=table.concat(c,", ")d,e=b_(a)end end;return d,e,b.left_out end;local bm=nil;local ca=2;local function cq(a,b)
bt=bt or{turn_id=a,had_intent=type(b.intent)=="table"}end
local function cr()local a,b=bp,be.uptime()
if not a then return nil end
if a.answer and b-a.answered>ca then cq(a.turn_id,a.answer)elseif
a.answer or b-a.sent_at<=aT.turn_timeout+ca then return a end;bp=nil end
function aU.handle(b,a)if not by then return end
local c=type(b)=="table"and b.payload or nil;if aT.guard and a==aT.guard then return bh.file(c)end;if a~=
aT.uplink then
bl.warn(bq,"AI_RES from "..bK(a)..", which is not the configured uplink; dropped")return end;if
type(c)~="table"then return end;if c.op=="pong"then
if bm and c.nonce==bm.nonce then bm.answer=c end;return end;local d=bp
if
not d or c.turn_id~=d.turn_id or c.nonce~=d.nonce then if type(c.turn_id)==bk and
c.turn_id<=bz then cq(c.turn_id,c)end;return end
local function e(f)if f then d.answer,d.answered=c,be.uptime()else
bl.warn(bq,"AI_RES from "..
bK(a).." failed verifyPeer; dropped")end end;if bf.whenVerified then return bf.whenVerified(a,e)end
if
bf.verifyPeer then local f,g=pcall(bf.verifyPeer,a)return e(f and g)end;e(true)end
local function cs(a,b)if bf.waitFor then return bf.waitFor(a,b)end
local c=be.uptime()+b
while not a()do if be.uptime()>=c then return false end;if
coroutine.isyieldable()then coroutine.yield()end end;return true end
function aU.say(a,b)if not by then return nil,"not_running"end
if not aT.enabled then return nil,
"ai_disabled: `ai on` (root) to switch the agent on"end
if not aT.uplink then return nil,"no_uplink: set uplink in "..bP end
if cr()then return nil,"busy: a turn is already waiting for the uplink"end;local h=aX(b,aT.max_utterance)
if h==""then return nil,"missing_argument: text"end;local c={}
if bt then
c[#c+1]=bc("exec","The answer to turn "..bt.turn_id..
" arrived after you left".. (
bt.had_intent and"; its proposal was not acted on."or"."))aY(bt.turn_id,"late","not_acted")bt=nil end;bz=bz+1;local i=bz;local k=bE()..bE()local j=cn(a)
c[#c+1]=bc("you",h,{user=j})local l=br;br={}
local q={op="turn",turn_id=i,nonce=k,epoch=bw,text=h,digest=aU.digest(),results=l,templates=aU.templates()}bp={turn_id=i,nonce=k,sent_at=be.uptime(),by=j}local r,m,n=cH(q)
if not r then bp=
nil;br=l
c[#c+1]=bc("exec","Could not reach the uplink: "..tostring(m))return{lines=c,err=m}end;if n then
c[#c+1]=bc("exec","Too much for one message, so left out of what the agent sees: "..n..".")end;local p=bp
local s=cs(function()
return p.answer~=nil end,aT.turn_timeout)bp=nil
if not s then
c[#c+1]=bc("exec","The uplink did not answer in "..aT.turn_timeout.."s.")return{lines=c,err="uplink_timeout"}end;local f=p.answer;if f.op=="error"then
c[#c+1]=bc("exec","The uplink could not get an answer: "..aX(f.err,160))
return{lines=c,err="uplink_error: "..aX(f.err,80)}end;if
f.reply and f.reply~=""then
c[#c+1]=bc("ai",cy(f.reply,aT.max_reply))end;if f.history_reset then
c[#c+1]=bc("exec","The agent's memory was cleared: the cluster restarted since it last spoke.")end
local e=type(f.intent)==
"table"and f.intent or nil;local d=aU.evaluate(e,i,j,a)
if e and d.outcome~="none"then local t=
type(e.verb)==bd and aX(e.verb,24)or"?"
local o=(
e.rationale and e.rationale~="")and
(" Its reason, in its words: \""..
aX(e.rationale,aT.max_rationale).."\"")or""local u=d.text and(" "..d.text)or""
local v=a and a.via or"ai"
if d.outcome=="ok"then
c[#c+1]=bc("exec","Ran "..t.."."..u..o,{data=d.data})elseif d.outcome==cb then
c[#c+1]=bc("exec","The agent proposes: "..d.summary..
"."..o..
" To allow it: "..v..
" confirm "..d.token..
" (within "..d.expires_in..
"s). To refuse: "..v.." deny "..d.token,{token=d.token})else
c[#c+1]=bc("exec","Refused "..
t..": "..tostring(d.err).."."..u..o)end end
local g=e and type(e.verb)==bd and e.verb:lower()or nil;return
{lines=c,outcome=d.outcome,token=d.token,err=d.err,what=d.what,verb=g and(bg(g)or bM),kind=aV[g]and aV[g].kind}end
function aU.ping()if not aT.uplink then return nil,"no_uplink"end
local b=be.uptime()
if bm and b-bm.at<=aT.ping_timeout+ca then return nil,"busy"end;bm={nonce=bE(),at=b}
local c,d=b_({op="ping",nonce=bm.nonce})if not c then bm=nil;return nil,d end;local a=bm
local e=cs(function()return a.answer~=nil end,aT.ping_timeout)bm=nil;if not e then return nil,"uplink_timeout"end
return
{proxy_ok=
a.answer.proxy_ok and true or false,backend=aX(a.answer.backend,40),model=aX(a.answer.model,60),err=
a.answer.err and aX(a.answer.err,120)or nil}end
function aU.status()local b=be.uptime()local a=bD(b)
return
{running=by,version=aU.VERSION,enabled=aT.enabled and true or false,uplink=aT.uplink,cluster_up=
cp()~=nil,epoch=bw,guard=bh.summary(),turns=bz,waiting=cr()~=nil,pending=a and
{summary=a.summary,token=a.token,expires_in=a_(a.expires-b)}or nil,changes_in_window=#
bX(bu,aT.rate_window,b),rate_max=aT.rate_max}end
function aU.transcript(a)a=tonumber(a)or 0;local b={}for d,c in ipairs(bA)do
if c.seq>a then b[#b+1]=c end end;return b end
function aU.setEnabled(a)aT.enabled=a and true or false
bl.info(bq,"agent switched ".. (
aT.enabled and"on"or"off"))
bc("exec","The agent was switched ".. (aT.enabled and"on."or"off."))return true,not a and bh.forget()or nil end
local cI={status=bN,transcript=bN,say=bN,ping=bN,templates=bN,confirm="confirm_tier",deny="confirm_tier",enable=cc,disable=cc}
function aU.endpoint(b,a,...)local c=cI[a]if not c then
return false,"unknown call: "..tostring(a)end;if type(c)==bd then
c=tonumber(aT[c])or bO end
local d=b and tonumber(b.tier)or 0
if d<c then return false,
string.format("permission denied (need %s, have %s)",cd[c]or tostring(c),cd[d]or tostring(d))end;if a=="status"then return true,aU.status()end;if a=="transcript"then return true,
aU.transcript((...))end;if a=="templates"then
return true,aU.templates()end
if a=="say"then return true,aU.say(b,(...))end;if a=="ping"then return true,aU.ping()end;if a=="confirm"then return true,
aU.confirm(b,(...),true)end;if a=="deny"then return true,
aU.confirm(b,(...),false)end;if a=="enable"then return true,
aU.setEnabled(true)end;if a=="disable"then return true,
aU.setEnabled(false)end end
function aU.loadConfig(a)local b={}for c,d in pairs(bC)do b[c]=d end;a=a or bP
if bj and bj.exists and
bj.exists(a)then local d=bj.readFile(a)local c=type(d)==bd and bQ and
bQ.decode(d)
if type(c)=="table"then
for e,f in pairs(c)do if bC[e]~=nil and
type(f)==type(bC[e])then b[e]=f end end;for f,e in ipairs(ce)do b[e]=c[e]end else
bl.warn(bq,a.." did not decode; using defaults (no uplink)")end end
for d,c in ipairs(ce)do
if b[c]~=nil and
(type(b[c])~=bd or not
b[c]:match("^%x%x%x%x%x%x%x%x%-%x%x%x%x%-%x%x%x%x%-%x%x%x%x%-%x%x%x%x%x%x%x%x%x%x%x%x$"))then
bl.warn(bq,c..
" must be a FULL modem address; ignoring "..tostring(b[c]))b[c]=nil end end;if b.guard and b.guard==b.uplink then
bl.warn(bq,"guard and uplink are the same machine; ignoring guard")b.guard=nil end;aT=b
return b end
function aU.start(a)a=a or{}
if by then if not bh.alive()then bh.arm()end;return true end;be=a.computer or require("computer")
bl=a.log or
bo("kernel.log")or{info=function()end,warn=function()end,error=function()end}bj=a.fs or bo("kernel.fs","filesystem")bQ=a.serialize or
require("kernel.serialize")
bn=a.crypto or bo("kernel.crypto")bf=a.net or bo("kernel.net")
aZ=a.api or bo("cluster.api")bG=a.state or bo("cluster.state")
bx=a.ipc or bo("kernel.ipc")if not bf then return false,"no_network"end;if not aZ then return false,
"cluster-master is not installed (no cluster.api)"end
bi=

a.protocol or(bf.getProtocol and bf.getProtocol())or bo("kernel.net.protocol")if not
(bi and bi.TYPE and bi.TYPE.AI_REQ and bi.TYPE.AI_RES)then
return false,"this TOS has no AI_REQ packet type; update TOS first"end
aU.loadConfig(a.config_path)
local b=bn and bn.token and select(2,pcall(bn.token))or nil
bS=type(b)==bd and b or tostring(math.random())..
tostring(be.uptime())bw=bw or 1;bH=bf.on(bi.TYPE.AI_RES,aU.handle)if
bx and bx.register then bx.register(bL,aU.endpoint,bL)end
by=true
if aT.guard then
bh.start({net=bf,protocol=bi,computer=be,log=bl,event=a.event or bo("kernel.event","event"),notify=a.notify or
bo("kernel.notify"),address=aT.guard,timeout=aT.guard_timeout,silence=aT.guard_silence,token=bE,say=function(c)bc("exec",c)end,tell=function(c,d,e)
aY(bz,c,d,e)end})end;if not aT.uplink then
bl.warn(bq,"no uplink configured: set uplink in "..bP.." to the uplink box's full address")end
bl.info(bq,"up: uplink ".. (
aT.uplink and bK(aT.uplink)or"none")..

(aT.guard and(
", reactor guard "..bK(aT.guard))or"")..", agent ".. (aT.enabled and"on"or"off"))return true end
function aU.stop()if bH~=nil and bf and bf.off and bi then
pcall(bf.off,bi.TYPE.AI_RES,bH)end;if bx and bx.unregister then
pcall(bx.unregister,bL,bL)end;bh.stop()bH,by=nil,false;bp,bb,bm=nil,nil,nil;return
true end;function aU.isRunning()return by and bh.alive()end
aU._internal={canonical=bY,checkArgs=cj,line=aX,code=bg,reset=function()bz,bp,bt,bb=0,
nil,nil,nil;bu,bv,br,bA,bI={},{},{},{},0;bw,bR=1,nil end,pending=function()return
bb end,outstanding=function()return bp end,results=function()return br end,setConfig=function(a,b)aT[a]=b end}return aU