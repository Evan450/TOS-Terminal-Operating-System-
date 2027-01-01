local j,m="failed","refused"local k={}local n=6;local function i(a,b)if#a<n then a[#a+1]=b else
a.more=(a.more or 0)+1 end end
local function l(c,d,a,b)
local e={jobs={done=0,failed=0,stopped=0,lost=0,slow=0},bad={},orders={},others={done=0,failed=0,cancelled=0},managers={},storage={},cluster=0,starts=0,refused={n=0,seats={}},people={},model={asked=0,done=0,refused=0,failed=0,lines={}},log={},skipped={},unstarted={},shifts=0,entries=0}
local function f(h,g)local q=h[g.what]or{gone=0,back=0}h[g.what]=q
if
g.answer=="gone"then q.gone=q.gone+1 elseif g.answer=="back"then q.back=q.back+1 end;q.last=g.answer end
c.J.scan(d,function(g)
if a and g.real then if g.real<a then return end elseif b and g.game<b then return end;e.entries=e.entries+1
e.first=e.first or{real=g.real,game=g.game}
if g.kind=="model"then if e.model[g.answer]then
e.model[g.answer]=e.model[g.answer]+1
i(e.model.lines,g.answer..": "..g.what)end elseif g.verb=="ask"then if
g.answer~=m then e.model.asked=e.model.asked+1 end elseif g.verb==
"job"then local h=e.jobs
if h[g.answer]then h[g.answer]=h[g.answer]+1 end
if g.answer==j or g.answer=="lost"then i(e.bad,g.what)end;local q=g.what:match("^%d+ ([^%s,]+)")
if q and(g.answer=="done"or
g.answer==j)then
local r=e.orders[q]or{done=0,failed=0}e.orders[q]=r;r[g.answer]=r[g.answer]+1;if g.answer==j then
r.why=g.what:match("tasks failed: (.*)$")end end elseif g.verb=="others"then
for q,h in g.what:gmatch("(%d+) (%l+)")do if e.others[h]then e.others[h]=
e.others[h]+tonumber(q)end end elseif g.verb=="manager"then f(e.managers,g)elseif g.verb=="storage"then f(e.storage,g)elseif
g.verb=="cluster"then
if g.answer=="gone"then e.cluster=e.cluster+1 end elseif g.verb=="service"then
if g.answer=="started"then e.starts=e.starts+1 end elseif g.verb=="sign-on"then
if g.answer==m then
e.refused.n=e.refused.n+ (
tonumber(g.what:match("^(%d+) more tr"))or 1)
if g.seat~="-"then e.refused.seats[g.seat]=
(e.refused.seats[g.seat]or 0)+1 end else e.shifts=e.shifts+1 end elseif
g.verb=="enroll"or g.verb=="remove"or g.verb=="change"then if g.answer=="done"then
i(e.people,g.verb..": "..g.what)end elseif g.verb=="log"and g.answer==j then
i(e.log,g.what)elseif g.verb=="log check"and g.answer==j then
i(e.log,"a check found: "..g.what)elseif g.kind=="schedule"and g.answer==m then
local h=g.what:match("^schedule (%d+)")
if h then e.skipped[h]=(e.skipped[h]or 0)+1 end elseif g.kind=="schedule"and g.verb=="start"then
local h,q=g.what:match("^schedule (%d+): (.*)$")
if h then
e.unstarted[h]={n=(e.unstarted[h]or{n=0}).n+1,why=q}else h=g.what:match("^job %d+ %(schedule (%d+)%)")
if e.unstarted[h or
""]then e.unstarted[h].mended=true end end end end)return e end
local function o(a,b)local e,f=a.d,a.W;local c={running={},schedulesOff={},away={},active=0}for r,d in
ipairs(a.use("orders").jobs(a))do
if d.state=="running"then c.running[#c.running+1]=d end end
local g,q=pcall(e.api.listManagers)c.up=g;for r,d in ipairs(g and q or{})do
if d.state=="active"then c.active=c.active+1 else c.away[#
c.away+1]={id=d.domain_id,state=d.state}end end
c.nodesGone={}for d,r in pairs(f.store)do if not r then
c.nodesGone[#c.nodesGone+1]=d:sub(1,8)end end
for r,d in
ipairs(f.sched.list)do if d.off then
c.schedulesOff[#c.schedulesOff+1]={id=d.id,what=d.what,off=d.off}end end
local h=e.fs.spaceFree and e.fs.spaceFree(a.dir)c.space=type(h)=="number"and h or nil
b.now=c;return c end
local function p(c,a,b,d)local f={}local function e(g,h)f[#f+1]={what=g,why=h}end
if not b.up then
e("Start clusterd: service start clusterd","It is not running, so no work goes out.")elseif b.active==0 then
e("Look at the Managers: cluster managers","None of them is up, so no order can be started.")end;if#a.log>0 then
e("Check the log: foreman log check","It says: "..a.log[1]..".")end
for h,g in ipairs(b.running)do
if g.slow then
e(("Look at job %d: foreman jobs %d, or stop it: foreman stop %d"):format(g.id,g.id,g.id),{age=g.age,est=g.est,sure=g.sure,what=g.what})end end
for h,g in pairs(a.orders)do
if
g.failed>=2 and g.failed*3 >=g.failed+g.done then
e("Look at the order "..h,("It failed %d of %d times%s."):format(g.failed,
g.failed+g.done,g.why and", last with: "..g.why or""))end end
for h,g in pairs(a.managers)do if g.gone>=3 then
e("Look at the power and the link of "..h,("It went away %d times."):format(g.gone))end end
for h,g in pairs(a.storage)do if g.gone>=3 then
e("Look at "..h,("It went away %d times."):format(g.gone))end end
for h,g in ipairs(b.schedulesOff)do a.skipped[tostring(g.id)]=nil
if
a.unstarted[tostring(g.id)]then a.unstarted[tostring(g.id)].mended=true end
e(("Set schedule %d anew, or take it off: foreman unschedule %d"):format(g.id,g.id),("%s does not run any more: %s."):format(g.what,g.off))end
for g,h in pairs(a.unstarted)do local q=false;for s,r in ipairs(c.W.sched.list)do q=q or
tostring(r.id)==g end;if q and not h.mended then
e(("See that schedule %s can start, or take it off: foreman unschedule %s"):format(g,g),
"Last time: "..h.why)end end
for h,g in pairs(a.skipped)do if g>=2 then
e("Give schedule "..h.." more time between runs",("%d times it was due while its last job still ran."):format(g))end end
if a.refused.n>=3 then local h,g=0,nil
for r,q in pairs(a.refused.seats)do if q>h then h,g=q,r end end
e("Find out who tried to sign on".. (g and" at "..g or""),
a.refused.n.." tries were refused.")end
if b.space and b.space<32768 then
e("Make room on the Master's disk",("%d KB are free. When it is full the log cannot be written, and the Foreman does nothing."):format(
b.space//1024))end
if d then local r=c.use("model")local g=r.model(c)
if not g.dur then if g.runs>=g.least then
e("Let it learn: foreman train",
g.runs.." runs have ended and nothing is learned from them yet.")end elseif g.fresh>=40 then
e("Let it learn again: foreman train",
g.fresh.." runs have ended since it last did.")end;local h,q
for t,s in ipairs(g.managers or{})do
local v,u=pcall(c.d.api.getManager,s.id)if v and u and u.state=="active"then h=h or s;q=s end end
if q and q.times/h.times>=2 then
e(("See what else manager %d does"):format(q.id),("The same work takes it about %.1f times as long as manager %d, by what was learned."):format(
q.times/h.times,h.id))end end;return f end
function k.report(a,b,c)
local e=type(c)=="table"and tonumber(c.ago)or nil;if not e and not b.key then e=86400 end;local f,g=a.d.clock()local d
if e then d=l(a,1,f and
f-e,g-e*72)d.ago=e else
d=l(a,(b.mark or 0)+1)d.last=b.seen;d.firstShift=(b.mark or 0)==0 end
local h=b.tier>=3 or a.roles[b.role or"watch"]>=a.roles.manage;d.suggest=p(a,d,o(a,d),h)d.tz,d.at=a.d.tz(),f
d.orders,d.skipped=nil,nil;return d end;return k