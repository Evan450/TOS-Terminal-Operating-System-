local j,n,k,o="cancelled","failed","foreman","string"local l={}local m=128;local p=30;local q=300
local r=600
function l.new(a)local c,w,P,i,s=a.d,a.cfg,a.J,a.note,a.SYSTEM
local b={jobs={},sched={next=1,list={}},store={},up=nil,training={}}
local C,D,t=a.dir.."/jobs.dat",a.dir.."/schedules.dat",a.dir.."/history"b.HISTORY=t;local d={}local u;local e={n=0,done=0,failed=0,cancelled=0}local g,h=0,0;local A,E,x=0,-math.huge,
nil
local function F(J)local X=c.fs.readFile(J)if not X then return nil end
local Y=c.serialize.decode(X,{maxBytes=65536})
if type(Y)~="table"then
local Z=c.fs.setAside and c.fs.setAside(J)
i(s,"files",n,J..
" was damaged".. (Z and"; kept as "..Z or""))return nil end;return Y end
function b.saveJobs()local J,X=pcall(c.serialize.encode,b.jobs)b.unsaved=not(J and
c.fs.writeFileAtomic(C,X))return not
b.unsaved end;function b.saveSched()return
c.fs.writeFileAtomic(D,c.serialize.encode(b.sched))end
function b.age(J)if
J.ended then return J.took end
if J.boot==b.boot then return c.uptime()-J.up end;local X,Y=c.clock()
if X and J.real then return math.max(0,X-J.real)end
return math.max(0,(Y- (J.game or Y))/72)end
local function y(J)for Y,X in ipairs(c.api.listManagers())do
if X.address==J then return X.domain_id end end end;local function Q()local J,X=c.clock()
return math.floor(
(J and J+c.tz()*3600 or X)/3600)%24 end
local function G(X,J,Y,Z)local _=
X.size and
X.size* (J.tasks or 1)/math.max(1,X.tasks or 1)or 0;h=h+1
local aa=("%d %s %d %d %.6g %d %d %.2f %d %d\n"):format(h,X.key,
J.m or 0,J.tasks or 1,_,J.inhand or 0,J.hour or 0,Y,Z and 1 or 0,J.seen or 0)if not c.fs.appendFile(t,aa)then h=h-1;return end;g=g+1;if g>
w.history*1.25 then b.trim()end end
function b.trim()local Y=c.fs.readFile(t)or""local J,X=g-w.history,1;while J>0 do
local Z=Y:find("\n",X,true)if not Z then break end;X,J=Z+1,J-1 end;if X>1 and
c.fs.writeFileAtomic(t,Y:sub(X))then g=w.history+J end end
local function R()local J=c.fs.readFile(t)g,h=0,0;if not J then return end;local X,Y=1,1;while true do
local Z=J:find("\n",X,true)if not Z then break end;g,Y,X=g+1,X,Z+1 end
if X<=
#J then c.fs.writeFileAtomic(t,J:sub(1,X-1))end
h=tonumber(J:sub(Y,Y+12):match("^%d+"))or g end;function b.rows()return g,h end
local function H(J)local Y,X=pcall(c.api.getJob,J.id)return
Y and X~=nil and X.submitted_by==J.by end
local function I()local J={}
for X,Y in pairs(b.jobs)do if Y.ended then J[#J+1]=X end end;table.sort(J)for X=1,#J-p do b.jobs[J[X]]=nil end;for X=1,#J-w.results
do local Y=b.jobs[J[X]]
if Y and not Y.gone and c.api.forgetJob then Y.gone=
not H(Y)or pcall(c.api.forgetJob,Y.id)end end end
local function S(J)local Z,Y,X=0,0,nil
for ab,aa in pairs(J.assignments or{})do
local _=aa.result and aa.result.errors
local ac=aa.task_count or
type(aa.tasks_inline)=="table"and#aa.tasks_inline or 1;Z=Z+ac
if type(_)=="table"and next(_)~=nil then for ab,ad in pairs(_)do Y=Y+1
X=X or ad end elseif aa.state~="completed"then Y=Y+ac;X=X or aa.reason end end;if Y==0 then return nil end;if type(X)=="table"then
X=X.error or X.message or X[1]end
X=tostring(X or"no reason given"):gsub("%c"," ")return
("%d of %d tasks failed: %s"):format(Y,math.max(Z,Y),X:sub(1,100))end;local K={done="done",failed=n,cancelled="stopped"}
local function z(J,X,Y)if J.ended then return end
J.took=b.age(J)J.ended=true;J.state=K[X]or X;local _,Z=pcall(c.api.getJob,J.id)if _ and
Z and Z.completed_at and Z.submitted_at and
Z.completed_at>=Z.submitted_at then
J.took=Z.completed_at-Z.submitted_at end
J.note=Y or(
X~=j and _ and Z and S(Z))or nil;J.endReal,J.endGame=c.clock()for aa,ab in pairs(d)do
if ab.job==J.id then d[aa]=nil end end
i({kind="system",name=J.name,account=J.account},"job",J.state,("%d %s, %.0f s%s%s"):format(J.id,J.what,J.took,
J.where and", manager "..J.where or"",
J.note and"; "..J.note or""))I()b.saveJobs()end
function b.add(J)J.boot,J.up=b.boot,c.uptime()J.real,J.game=c.clock()local X=false
for Y,Z in
pairs(b.jobs)do if Y>=J.id and not H(Z)then b.jobs[Y],X=nil,true end end
if X then for Z,Y in ipairs(b.sched.list)do Y.job=nil end end;b.jobs[J.id]=J;I()return b.saveJobs()end;local T="foreman:training"
local function L()
for J,X in pairs(b.training)do
if not c.api.getJob(J)then b.training[J]=
nil elseif c.uptime()-X>180 then pcall(c.api.cancelJob,J)if
c.api.forgetJob then pcall(c.api.forgetJob,J)end end end end
local function B()local J={}
for Y,X in
ipairs(c.api.listJobs(function(X)
return X.state=="pending"or X.state=="running"end))do local Z=c.api.getJob(X.job_id)
for Y,_ in
ipairs(Z and Z.assignments_list or{})do
if _.state=="running"then J[_.assignment_id]=true;if
not d[_.assignment_id]then
d[_.assignment_id]={t=c.uptime(),m=y(_.assigned_to),job=X.job_id,cut=true}end end end end;for X in pairs(d)do if not J[X]then d[X]=nil end end;for Y,X in
ipairs(c.api.listJobs(function(X)return
X.submitted_by==T end))do
b.training[X.job_id]=b.training[X.job_id]or-math.huge end;L()
for Y,X in
pairs(b.jobs)do
if not X.ended then local Z=c.api.getJob(Y)
if
not Z or Z.submitted_by~=X.by then z(X,"lost","the Master does not have it any more")elseif
K[Z.state]then z(X,Z.state)end end end end;local f={}
function f.assignment_dispatched(J,X)local ac=y(J.manager)local ab=0
d[J.assignment_id]=nil;for ag,af in pairs(d)do if af.m==ac then ab=ab+1 end end
local _={t=X,m=ac,inhand=ab,job=J.job_id}d[J.assignment_id]=_;local ad=b.jobs[J.job_id]
if not ad then return end;_.hour,_.seen=Q(),h;local Y=c.api.getJob(J.job_id)
local aa=
Y and Y.assignments and Y.assignments[J.assignment_id]
_.tasks=
aa and(aa.task_count or
type(aa.tasks_inline)=="table"and#aa.tasks_inline)or 1;local Z,ae={},{}
for ag,af in pairs(Y and Y.assignments or{})do local ah=af.assigned_to and
y(af.assigned_to)if ah and not ae[ah]then ae[ah]=true
Z[#Z+1]=ah end end;table.sort(Z)
ad.where=#Z>0 and table.concat(Z,", ")or nil end
function f.assignment_result(J,X)local Y=d[J.assignment_id]d[J.assignment_id]=nil
local Z=b.jobs[J.job_id]
if Y and J.manager and y(J.manager)~=Y.m then return end
if Y and Z and Z.key and not Y.cut and J.status~=j then G(Z,Y,math.max(0,
X-Y.t),J.status=="ok")end end
function f.assignment_timeout(J,X)local Y=d[J.assignment_id]d[J.assignment_id]=nil
local Z=b.jobs[J.job_id]
if Y and Z and Z.key and not Y.cut then G(Z,Y,X-Y.t,false)end end;function f.assignment_missing(J)d[J.assignment_id]=nil end
function f.job_state_change(J)
if
J.to==j then
for Y,Z in pairs(d)do if Z.job==J.job_id then d[Y]=nil end end;local X=b.jobs[J.job_id]
if X then z(X,j)elseif not b.training[J.job_id]then e.n,e.cancelled=
e.n+1,e.cancelled+1 end end end
function f.job_finalized(J)local X=b.jobs[J.job_id]if X then z(X,J.state)return end;if
J.state==j then return end;if b.training[J.job_id]then return end
e.n=e.n+1;e[J.state]=(e[J.state]or 0)+1 end
local function M(J)local X=c.api.getJob(J.id)if not X then return false end
for Z,Y in
pairs(X.assignments or{})do if Y.state=="pending"then return false end end;return next(X.assignments or{})~=nil end
function b.estimate(J)if J.asked or J.ended or not M(J)then return end
J.asked,J.waited=true,b.age(J)
local X,Y=pcall(function()a.use("model").estimate(a,J)end)if not X then
c.log.warn(k,"estimating job "..J.id..": "..tostring(Y))end;b.saveJobs()end;local N={}local function v(J,X)N[X or 0]=J=="gone"or nil
i(s,"manager",J,"manager "..tostring(X))end
function f.manager_state_change(J)
if J.to=="offline"then
v("gone",J.domain_id)
for X,Y in pairs(d)do if Y.m==J.domain_id then d[X]=nil end end elseif J.from=="offline"then v("back",J.domain_id)end end;function f.manager_registered(J)v("new",J.domain_id)end;function f.manager_reregistered(J)
v(N[
J.domain_id or 0]and"back"or"restarted",J.domain_id)end;function f.manager_forgotten(J)
v("removed",J.domain_id)end
local function O()
local J,Z=pcall(c.api.recentEvents,1)
if J~=b.up then if b.up~=nil then
i(s,"cluster",J and"back"or"gone","clusterd "..
(J and"runs"or"has stopped"))end;b.up=J
if J then u=Z[1]B()end;return end;if not J or Z[1]==u then return end
local X=c.api.recentEvents(m)local Y=#X;for aa,ab in ipairs(X)do if ab==u then Y=aa-1;break end end;local _=
u~=nil and Y==#X and#X>=m;u=X[1]
for aa=Y,1,-1 do local ab=X[aa]if
f[ab.kind]then
f[ab.kind](ab.detail or{},ab.time or c.uptime())end end;if _ then B()end end
local function U()
for X,J in pairs(b.jobs)do
if
not J.ended and J.late and not J.slow and b.age(J)- (
J.waited or 0)>J.late+10 then J.slow=true
i(s,"job","slow",("%d %s has run %.0f s; about %.0f s was expected, and none of %d runs took so long"):format(J.id,J.what,b.age(J),
J.est or 0,J.sure or 0))b.saveJobs()end end end
local function V(J)if J.off then return false end
if J.every then
if not J.nextUp then local _,ab=c.clock()
local ac=_ and J.last and
_-J.last or J.lastGame and ab>=J.lastGame and
(ab-J.lastGame)/72 or 0;J.nextUp=c.uptime()+
math.max(30,math.min(J.every-ac,J.every))end;if c.uptime()<J.nextUp then return false end
J.nextUp=c.uptime()+J.every;return true end;local aa,Z=c.clock()local X=J.seen;J.seen=Z
if not X or Z<X then return false end;local Y=(X//86400)*86400+J.at*60
if Y<=X then Y=Y+86400 end;return Y<=Z end
local function W(J,X)if X then b.probe()end
for Z,Y in pairs(b.jobs)do b.estimate(Y)end
for Z,Y in ipairs(J)do
local aa,_=pcall(function()a.use("orders").fire(a,Y)end)if not aa then
c.log.warn(k,"schedule "..Y..": "..tostring(_))
i(s,"schedule",n,Y..": "..tostring(_))end end end
function b.probe()E=c.uptime()local J=c.store and c.store()
if not J then return end;local Z,_=pcall(J.available)
if not Z or not _ then b.store={}return end;local aa,X=pcall(J.list,"foreman/",1)if
not aa or type(X)~="table"then return end;local Y={}
for ac,ab in ipairs(X.missing or{})do Y[ab]=true end
for ac,ab in ipairs(J.members())do local ae,ad=b.store[ab],not Y[ab]if
ae~=nil and ae~=ad or(ae==nil and not ad)then
i(s,"storage",ad and"back"or"gone",
"Storage Node "..ab:sub(1,8))end
b.store[ab]=ad end end
function b.tick()local _,X=pcall(O)
if not _ then if b.lastErr~=X then
c.log.warn(k,"watching the cluster: "..tostring(X))end;b.lastErr=X;pcall(B)end;if b.unsaved then b.saveJobs()end;A=A+1;if A%5 ~=0 then return end;U()
pcall(L)
if e.n>0 then e.since=e.since or c.uptime()
if
c.uptime()-e.since>=r then
i(s,"others","done",("%d jobs that were not started here ended: %d done, %d failed, %d cancelled"):format(e.n,e.done,e.failed,e.cancelled))e={n=0,done=0,failed=0,cancelled=0}end end;if x and c.uptime()-x<600 then return end;local J={}for ab,aa in
ipairs(b.sched.list)do if V(aa)then J[#J+1]=aa.id end end;local Z=b.up and
c.uptime()-E>=q;local Y=false;for ab,aa in pairs(b.jobs)do
Y=Y or
not aa.ended and not aa.asked and M(aa)end
if#J==0 and not Z and not Y then return end;x=c.uptime()
c.spawn(k,function()local aa,ab=pcall(W,J,Z)x=nil;if not aa then
c.log.warn(k,tostring(ab))end end)end
function b.open()
b.boot=("%d-%d"):format(math.floor(c.uptime()),P.last())b.jobs={}
for Y,X in pairs(F(C)or{})do if

type(Y)=="number"and type(X)=="table"and type(X.what)==o and type(X.name)==o then X.id=Y;b.jobs[Y]=X end end;local J=F(D)
if J and type(J.list)=="table"then
b.sched={next=tonumber(J.next)or 1,list={}}
for Y,X in ipairs(J.list)do
if type(X)=="table"and tonumber(X.id)and
type(X.order)==o and
(tonumber(X.every)or tonumber(X.at))then X.nextUp,X.seen=nil,nil;b.sched.list[
#b.sched.list+1]=X end end end;R()pcall(O)end;b._out=d;return b end;return l