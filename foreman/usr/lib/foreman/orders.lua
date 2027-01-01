local ai,aj,X,K,R,I="failed","job %d: %s","number","refused","schedule","string"local H={}
local S="/usr/share/foreman-orders"local L,Y,Z=16384,12,60;local M,N=200,200;local _,ak=20,300;local O={work=2,manage=3}local function T(a)return
a.dir.."/orders"end
local function U(a)return type(a)==I and#a<=24 and
a:match("^%l[%l%d%-]*$")~=nil end
local function aa(a)local b=1
while true do local d=a:find("[",b,true)if not d then return a,nil end;local c=d+1;while
a:sub(c,c)=="="do c=c+1 end
if a:sub(c,c)=="["and
a:sub(math.max(1,d-24),d-1):match("task%s*=%s*$")then
local e="]".. ("="):rep(c-d-1).."]"local f=a:find(e,c+1,true)if not f then
return nil,"the task has no end ("..e..")"end
local g=a:sub(c+1,f-1):gsub("^\r?\n","")return a:sub(1,d-1)..'""'..a:sub(f+#e),g end;b=d+1 end end;local function J(a)return
type(a)==X and a==a and a~=math.huge and a~=-math.huge end
local function al(b,a)
if

type(b)~=I or not b:match("^%l[%w_]*$")or#b>16 or b=="part"then return
"bad parameter name "..tostring(b)end
if type(a)~="table"then return b.." is not a table"end
if a.type=="int"or a.type==X then
if not
(J(a.min)and J(a.max)and a.min<=a.max)then return b.." needs min and max"end elseif a.type=="choice"then if
type(a.choices)~="table"or#a.choices==0 or#a.choices>20 then
return b.." needs choices"end;for e,d in ipairs(a.choices)do
if type(d)~=I or
#d>40 then return b.." has a choice that is not text"end end elseif a.type=="text"then
if
a.max~=nil and
not(J(a.max)and a.max>=1 and a.max<=N)then return b..": max is 1 to "..N end elseif a.type~="bool"then
return b.." has no type: int, number, bool, choice or text"end end
local function ab(b,a,c)local d=tostring(c)
if a.type=="bool"then if
c==true or d=="yes"or d=="true"or d=="1"then return true end
if c==false or
d=="no"or d=="false"or d=="0"then return false end;return nil,b.." is yes or no"elseif a.type=="choice"then for g,f in ipairs(a.choices)do
if f==d then return f end end;return nil,b..
" is one of: "..table.concat(a.choices,", ")elseif a.type=="text"then if#d>
(a.max or N)then return nil,
b.." has at most ".. (a.max or N).." characters"end
if
d:find("%c")then return nil,b.." cannot hold control characters"end;return d end;local e=#d<=40 and tonumber(d)or nil;if
e and a.type=="int"then e=math.tointeger(e)end
if not J(e)then return nil,b..
" is a ".. (
a.type=="int"and"whole number"or X)end;if e<a.min or e>a.max then return nil,
("%s is %s to %s"):format(b,a.min,a.max)end;return e end
function H.parse(b,a)if type(a)~=I or#a>L then
return nil,"it is over "..L//1024 .." KB"end;local f,g=aa(a)if not f then return nil,g end
local d,i=b.d.serialize.decode(f,{maxBytes=L})if type(d)~="table"then
return nil,"it does not read as data: "..
tostring(i or"not a table"):gsub("^.-:%d+: ","")end
local c={task=g or d.task,params=d.params or{},parts=
d.parts or 1,size=d.size,role=d.role or"work",description=tostring(d.description or""):gsub("%c"," "):sub(1,120),timeout=
d.timeout or 0,priority=d.priority or 5,retry=d.retry or"safe",worker=d.worker==true}if type(c.task)~=I or not c.task:find("%S")then return nil,
"it has no task"end
local j,k=load(c.task,"=task","t",{})
if not j then return nil,"its task: "..tostring(k)end
if type(c.params)~="table"then return nil,"params is not a table"end;local e=0
for m,l in pairs(c.params)do e=e+1;local n=al(m,l)if n then return nil,n end
if l.default~=nil then
local p,o=ab(m,l,l.default)if o then return nil,"the default: "..o end end end;if c.params.parts and c.parts~="parts"then
return nil,"a parameter called parts has to be the order's parts"end
if e>Y then return nil,"it has more than "..Y..
" parameters"end
if not O[c.role]then return nil,"role is work or manage"end
local function h(l)return c.params[l]and
(c.params[l].type=="int"or c.params[l].type==X)end
if

type(c.parts)==I and not(h(c.parts)and
c.params[c.parts].type=="int")or type(c.parts)~=I and
not(
math.type(c.parts)=="integer"and c.parts>=1 and c.parts<=M)then return nil,
"parts is a number up to "..M..", or the name of an int parameter"end;if c.size~=nil and not h(c.size)then
return nil,"size is the name of a number parameter"end
if not J(c.timeout)or
c.timeout<0 then return nil,"timeout is a number of seconds"end;if
not J(c.priority)or c.priority<0 or c.priority>9 then return nil,"priority is 0 to 9"end
if

c.retry~="safe"and c.retry~="once"and c.retry~="none"then return nil,"retry is safe, once or none"end
c.mark=b.d.crypto.hash(c.task.."|"..tostring(c.size)):sub(1,4)return c end
local function ac(a,b)if not U(b)then return nil end
for d,c in ipairs({T(a),S})do
local e=c.."/"..b..".lua"if a.d.fs.exists(e)then return e,c==S end end end
function H.load(b,a)local d=ac(b,a)
if not d then return nil,
"There is no order called '"..
tostring(a):sub(1,24):gsub("%c"," ").."'. See: foreman orders"end;if(b.d.fs.size(d)or 0)>L then return nil,
"The order "..a.." is too big."end
local c,e=H.parse(b,b.d.fs.readFile(d))if not c then return nil,
"The order "..a.." cannot be used: "..tostring(e)end;c.name,c.key=a,
a.."~"..c.mark;return c end
local function ad(a)local c,b={},{}
for e,d in ipairs({T(a),S})do
for e,g in ipairs(
a.d.fs.exists(d)and a.d.fs.list(d)or{})do
local f=tostring(g):match("^(.*)%.lua$")
if f and U(f)and not c[f]then c[f]=true;b[#b+1]=f end end end;table.sort(b)return b end
function H.orders(a)local b={}
for d,c in ipairs(ad(a))do local e,f=H.load(a,c)
if e then
b[#b+1]={name=c,description=e.description,role=e.role,params=e.params}else b[#b+1]={name=c,bad=f}end
if a.d.proc.yieldCooperative then a.d.proc.yieldCooperative()end end;return b end
function H.orderAdd(a,c,b,d)if not U(b)then
return nil,"An order's name is small letters, digits and -, up to 24."end;local h,i=H.parse(a,d)
if not h then
a.note(c,"order add",K,
b..": "..tostring(i))return nil,"That is not an order: "..tostring(i)end;local e,f=a.d.fs,T(a)
if not e.exists(f)then e.makeDirectory(f)end
local g=not e.exists(f.."/"..b..".lua")if g and#ad(a)>=Z then
return nil,"There are "..Z.." orders already."end
local j,k=e.writeFileAtomic(f.."/"..b..".lua",d)
if not j then return nil,"It could not be saved: "..tostring(k)end
a.note(c,"order add","done",("%s (%s%s)"):format(b,g and"new, "or"changed, ",h.mark))return{name=b,new=g}end
function H.orderRemove(a,c,b)local d,e=ac(a,b)
if not d then return nil,"There is no order called that."end;if e then
return nil,"That one came with the package. An order of your own with its name takes its place."end
local f,g=a.d.fs.remove(d)
if not f then return nil,"It could not be removed: "..tostring(g)end;a.note(c,"order remove","done",b)return{name=b}end
local function V(a,b)local c={}
for d in pairs(b)do
if not a.params[d]then local e={}
for f in pairs(a.params)do e[#e+1]=f end;table.sort(e)return nil,
("%s has no parameter '%s'%s"):format(a.name,tostring(d):sub(1,20),
#e>0 and"; it has "..table.concat(e,", ")or"")end end
for d,e in pairs(a.params)do local f=b[d]if f==nil then f=e.default end;if f==nil then return nil,
("%s needs %s=..."):format(a.name,d)end;local h,g=ab(d,e,f)if g then return
nil,g end;c[d]=h end;return c end
local function ae(a,b)local c={}
for e,d in pairs(b)do c[#c+1]=e..
"=".. (d==true and"yes"or d==false and"no"or
tostring(d))end;table.sort(c)
return a.. (#c>0 and" "..table.concat(c," ")or
"")end
local am={no_eligible_manager="no Manager is up (see: cluster managers)",queue_full="too many jobs are waiting already (see: cluster jobs)",task_too_large="its task is too big to send"}
local function af(d,b,a,c,e)
local f=type(a.parts)==I and c[a.parts]or a.parts;if f<1 or f>M then return nil,"parts is 1 to "..M end
local i={}for m=1,f do local n={part=m,parts=f}for o,p in pairs(c)do n[o]=p end
i[m]={code=a.task,input=n,via_bridge=a.worker or nil}end
local j="foreman:"..b.name
local l,h,g=pcall(d.d.api.submit,{tasks=i,retry_policy=a.retry,timeout=a.timeout,priority=a.priority,submitted_by=j})
if not l then return nil,
"the cluster Master did not take it: "..tostring(h):gsub("^.-:%d+: ","")end;if not h then g=tostring(g)
return nil,am[g:match("^[%l_]+")]or g end
local k={id=h,order=a.name,key=a.key,what=e,by=j,name=b.name,who=b.key,account=b.account,size=
a.size and c[a.size]or nil,tasks=f,schedule=b.schedule}d.W.add(k)return k end
local function P(b,a)
return
{id=a.id,what=a.what,by=a.name,state=a.ended and a.state or"running",took=a.ended and a.took or nil,age=
not a.ended and b.W.age(a)or nil,where=a.where,note=a.note,est=a.est,lo=a.lo,hi=a.hi,from=a.from,sure=a.sure,fail=a.fail,slow=a.slow,real=a.real,game=a.game,schedule=a.schedule}end
function H.start(a,b,d,c)c=type(c)=="table"and c or{}
local e,g=H.load(a,d)local h;if e and a.roles[b.role]<O[e.role]then
e,g=nil,("The order %s needs the role %s; yours is %s."):format(d,e.role,b.role)end
if e then h,g=V(e,c)end;if not h then
a.note(b,"start",K,(e and e.name..": "or"")..tostring(g))return nil,g end;local i=ae(e.name,h)
local f,j=af(a,b,e,h,i)if not f then a.note(b,"start",ai,i..": "..j)
return nil,"Not started: "..j end
a.note(b,"start","done",(aj):format(f.id,i))local k=a.d.uptime()+4;while not f.where and not f.ended and
a.d.uptime()<k do
if not a.d.pause(0.25)then break end;a.W.tick()end
a.W.estimate(f)return P(a,f)end
function H.stop(b,c,a)a=math.tointeger(tonumber(a))
local d=a and b.W.jobs[a]if not d then
return nil,"The Foreman started no job of that number. (cluster cancel stops any, as root.)"end
if d.who~=c.key and
b.roles[c.role]<b.roles.manage then
b.note(c,"stop",K,("job %d is %s's"):format(a,d.name))return nil,
("Job %d is %s's. Stopping it needs the role manage."):format(a,d.name)end;if d.ended then return nil,
("Job %d has ended already (%s)."):format(a,d.state)end
local f,g,e=pcall(b.d.api.cancelJob,a)
if not f or not g then e=tostring(f and e or g)
b.note(c,"stop",ai,(aj):format(a,e))return nil,"It could not be stopped: "..e end
b.note(c,"stop","done",(aj):format(a,d.what))b.W.tick()return P(b,d)end;function H.jobs(a)local b={}for d,c in pairs(a.W.jobs)do b[#b+1]=P(a,c)end
table.sort(b,function(c,d)return
c.id<d.id end)return b end
function H.job(a,c,b)
b=math.tointeger(tonumber(b))local e=b and a.W.jobs[b]if not e then
return nil,"The Foreman started no job of that number, or it is too long ago."end;local d=P(a,e)d.results={}
local g,f=pcall(a.d.api.getJob,b)if e.gone then d.gone=a.cfg.results end
for c,h in ipairs(
g and f and f.assignments_list or{})do local i=h.result or{}if i.output_ref then
d.stored=true end
for j=1,
type(i.output_inline)=="table"and 40 or 0 do local k=i.output_inline[j]
if k~=nil then
d.more=
#d.results>=12 and(d.more or 0)+1 or d.more
if#d.results<12 then local l,m=pcall(a.d.serialize.compact,k)if
type(k)~="table"then m,l=tostring(k),true end
d.results[#d.results+1]=(
l and m or"?"):gsub("%c"," "):sub(1,200)end end end end;return d end
local ag={m=60,min=60,minute=60,minutes=60,h=3600,hour=3600,hours=3600}
local function ah(a)
local d=tostring(a or""):sub(1,60):lower()local e,f=d:match("^every%s+(%d+)%s*(%a+)$")
if e and ag[f]then local g=
tonumber(e)*ag[f]if g<ak or g>604800 then
return nil,nil,"Between every 5 minutes and every 168 hours."end;return g end;local b,c=d:match("^at%s+(%d%d?):(%d%d)")
b,c=tonumber(b),tonumber(c)if b and b<24 and c<60 then return nil,b*60+c end;return nil,nil,
"Say when: every 30 minutes, every 2 hours, or at 06:00 (the game's time)."end
local function W(a)if a.at then return
("at %02d:%02d game time"):format(a.at//60,a.at%60)end;return


a.every%3600 ==0 and("every %d h"):format(a.every//3600)or("every %d min"):format(a.every//60)end
function H.schedule(a,b,c,e,d)d=type(d)=="table"and d or{}local k,l,g=ah(e)
local h,i;if not g then h,g=H.load(a,c)end;if
h and a.roles[b.role]<O[h.role]then
h,g=nil,("The order %s needs the role %s."):format(c,h.role)end;if h then i,g=V(h,d)end;if i and#
a.W.sched.list>=_ then
i,g=nil,"There are ".._.." schedules already."end
if not i then a.note(b,R,K,g)return nil,g end;local j=a.W.sched
local f={id=j.next,order=c,params=i,what=ae(c,i),every=k,at=l,name=b.name,who=b.key,account=b.account}f.last,f.lastGame=a.d.clock()j.next=j.next+1
j.list[#j.list+1]=f;local m,n=a.W.saveSched()
if not m then table.remove(j.list)return nil,
"It could not be saved: "..tostring(n)end
a.note(b,R,"done",("%d: %s, %s"):format(f.id,f.what,W(f)))return{id=f.id,what=f.what,when=W(f)}end
function H.schedules(a)local b={}
for d,c in ipairs(a.W.sched.list)do
b[#b+1]={id=c.id,what=c.what,when=W(c),by=c.name,off=c.off,left=c.nextUp and math.max(0,
c.nextUp-a.d.uptime())or nil,runs=
c.runs or 0,job=c.job}end;return b end
function H.unschedule(a,c,b)b=math.tointeger(tonumber(b))
for e,d in
ipairs(a.W.sched.list)do
if d.id==b then
if
d.who~=c.key and a.roles[c.role]<a.roles.manage then
a.note(c,"unschedule",K,("%d is %s's"):format(b,d.name))return nil,
("Schedule %d is %s's. Taking it off needs the role manage."):format(b,d.name)end;table.remove(a.W.sched.list,e)
a.W.saveSched()
a.note(c,"unschedule","done",("%d: %s"):format(b,d.what))return{id=b,what=d.what}end end;return nil,"There is no schedule of that number."end
local function Q(b,a,c)a.off=c
b.note({kind=R,name=a.name,account=a.account},R,K,("%d: %s. Not run again."):format(a.id,c))b.W.saveSched()end;function H.dropFor(a,b,c)
for e,d in ipairs(a.W.sched.list)do if d.who==b and not d.off then
Q(a,d,c.." is no longer on the roster")end end end
function H.fire(a,b)
local c
for m,l in ipairs(a.W.sched.list)do if l.id==b then c=l end end;if not c or c.off then return end;local h=a.P.find(c.who)
if not h then return Q(a,c,c.name..
" is no longer on the roster")end
local i=a.d.users.getUser and a.d.users.getUser(c.account)if not i or i.locked or
(tonumber(i.tier)or 0)<a.cfg.tier then
return Q(a,c,"the account "..
tostring(c.account).." may not do that any more")end
local j={kind=R,key=c.who,name=c.name,account=c.account,role=h.role,schedule=c.id}local k=c.job and a.W.jobs[c.job]if k and not k.ended then
a.note(j,"start",K,("schedule %d: job %d of it is still running"):format(b,c.job))return end
local e,g=H.load(a,c.order)if e and a.roles[h.role]<O[e.role]then return
Q(a,c,c.name.."'s role no longer allows it")end
local f;if e then f,g=V(e,c.params)end;local d;if f and not a.J.ready()then
f,g=nil,"the log cannot be written"end
if f then d,g=af(a,j,e,f,c.what)end;c.last,c.lastGame=a.d.clock()c.runs=(c.runs or 0)+1;c.job=
d and d.id or c.job;a.W.saveSched()
a.note(j,"start",d and"done"or ai,
d and
("job %d (schedule %d): %s"):format(d.id,b,c.what)or
("schedule %d: %s (%s)"):format(b,tostring(g),c.what))end;H._whenOf,H._cutBody=ah,aa;return H