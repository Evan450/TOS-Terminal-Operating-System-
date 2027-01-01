local w,x=" times","failed"local o={width=50}local function q()
return setmetatable({},{__index=table})end
function o.wrap(b,a,c)
local d,e=o.width,(" "):rep(c or 0)a=tostring(a)
while#a>d do local f;for g=d+1,math.max(#e+8,2),-1 do
if a:sub(g,g)==" "then f=g;break end end;f=f or d+1
b[#b+1]=a:sub(1,f-1)a=e..a:sub(f):gsub("^ +","")end;b[#b+1]=a;return b end;local p=o.wrap;function o.many(a,b,c)return a..
" ".. (a==1 and b or c or b.."s")end
function o.dur(a)a=
tonumber(a)or 0
if a<9.95 then return("%.1f s"):format(a)end;if a<90 then return("%.0f s"):format(a)end;if a<5400 then return("%.0f min"):format(
a/60)end;if a<172800 then local b,c=a//3600,
(a%3600)//60
return
c>0 and("%.0f h %.0f min"):format(b,c)or("%.0f h"):format(b)end;return("%.0f days"):format(
a/86400)end
function o.when(a,b)if a.real then return
os.date("%m-%d %H:%M",a.real+ (tonumber(b)or 0)*3600)end;return"game "..os.date("%H:%M",
a.game or 0)end
local r={code="by code",card="by card",["code+card"]="by code and card"}
function o.shift(a)return
("%s (%s) %s, %s, for %s"):format(a.name,a.role,r[a.shown]or a.shown,a.seat,o.dur(a.since))end
function o.status(a)local b=q()
b:insert("Foreman "..a.version..
(a.cluster_up and""or": clusterd is not running"))
if a.shift then
p(b,"Signed on: "..o.shift(a.shift),2)
p(b,"Ends after "..
o.dur(a.shift.idle_left).." without use, or: foreman sign-off",2)else b:insert("Nobody is signed on at this seat.")
if
a.people==0 then
p(b,"Nobody is on the roster yet. As root: foreman enroll NAME",2)else
p(b,"To begin a shift: foreman sign-on (asks for: "..a.needs..")",2)end end;for d,c in ipairs(a.shifts or{})do if not c.here then
p(b,"Also on: "..o.shift(c),2)end end
return b end;function o.signedOn(a)local b=q()
p(b,("%s, signed on %s. Role: %s."):format(a.name,
r[a.shown]or a.shown,a.role),2)return b end
function o.people(a)
local b=q()if#a==0 then
return p(b,"Nobody is on the roster. As root: foreman enroll NAME",2)end
for d,c in ipairs(a)do
local e=

c.code and c.card and"code, card"or c.code and"code"or c.card and"card"or"nothing"
p(b,("%-12s %-6s has %s; asked for %s%s"):format(c.name,c.role,e,c.needs,c.out and
"; cannot sign on"or""),13)end;return b end
function o.enrolled(a)local b=q()
p(b,("%s is on the roster%s: role %s, signs on by %s."):format(a.name,
a.new and""or" (changed)",a.role,a.needs),2)if a.label then
p(b,"The card '"..a.label.."' is theirs.",2)end;if a.off then
p(b,a.name.." has no card now. The one they had lets nobody in.",2)end;if a.out then
p(b,
"They cannot sign on until they have another. With it in the drive: foreman enroll "..a.name.." card",2)end;return b end
local function y(a)
if
a.kind=="person"or a.kind=="schedule"or a.kind=="model"then local b=a.who~="-"and a.who or"someone"if
a.kind=="model"then b="model, for "..b end;if a.kind=="schedule"then
b="schedule of "..b end;if a.account~="-"and a.account~=a.who then b=b.." as "..
a.account end;return b end
if a.kind=="account"then return"account "..a.account end;return"Foreman"end
function o.entry(a,b)local d=q()
local e=("%d %s %s: %s %s"):format(a.seq,o.when(a,b),y(a),a.verb,a.answer)local c={}if a.what~="-"then c[1]=a.what end
if r[a.shown]then
c[#c+1]=r[a.shown].. (
a.seat~="-"and", "..a.seat or"")elseif a.seat~="-"then c[#c+1]=a.seat end;local f=e..
(#c>0 and". "..table.concat(c,"; ")or"")if#f<=o.width then d:insert(f)return
d end;p(d,e,4)if#c>0 then
p(d,"    "..table.concat(c,"; "),4)end;return d end
function o.log(a)local b=q()if#a.list==0 then
b:insert(a.own and"Nothing of yours there."or"Nothing there.")return b end
for d,c in ipairs(a.list)do for d,e in
ipairs(o.entry(c,a.tz))do b:insert(e)end end;if a.own then
b:insert("(Your own lines. The role manage sees all.)")end;return b end
function o.check(a)local b=q()
if a.ok then return
p(b,("The log is whole: %s, %d to %d."):format(o.many(a.entries,"entry","entries"),a.first,a.last),2)end;p(b,"The log was altered, or damaged:",2)for d,c in
ipairs(a.problems)do p(b,"- "..c,2)end
if(a.more or 0)>0 then b:insert(
"- and "..a.more.." more")end
p(b,a.entries.." entries were read. What is listed above is where it stops agreeing with itself.",2)return b end
local function z(b,a)local d
if a.type=="choice"then d=table.concat(a.choices,"/")elseif
a.type=="bool"then d="yes/no"elseif a.type=="text"then d="text"else
d=("%s to %s"):format(a.min,a.max)end;local c=a.default;if c==true then c="yes"elseif c==false then c="no"end
return b.."="..d..
(c~=nil and" ("..
tostring(c)..")"or"")end
function o.orders(a)local b=q()
if#a==0 then return
p(b,"There are no work orders. As root: foreman orders add FILE",2)end
for d,c in ipairs(a)do
if c.bad then p(b,c.name..": "..c.bad,4)else
p(b,c.name..
(
c.role~="work"and" (role "..c.role..")"or"")..": "..c.description,4)local e={}
for f,g in pairs(c.params or{})do e[#e+1]=z(f,g)end;table.sort(e)if#e>0 then
p(b,"    "..table.concat(e,", "),4)end end end;return b end
function o.expected(a)if not a.est then return nil end;return
"about "..o.dur(a.est)..
(a.lo and a.hi and
(" (%s to %s)"):format(o.dur(a.lo),o.dur(a.hi))or"")end
local function A(a)if a.from=="model"then return
"learned, tested on "..o.many(a.sure or 0,"run")end;return
"the median of "..o.many(a.sure or 0,"run")end
function o.started(a)local b=q()
local d=a.where and
(
tostring(a.where):find(",")and"on managers "or"on manager ")..a.where;local c=("Job %d: %s. "):format(a.id,a.what)if
a.state~="running"then return o.job(a,b)end;if d then c=c..
d:sub(1,1):upper()..d:sub(2).."."else c=c..
"Waiting for a Manager."end
p(b,c,2)local f=o.expected(a)if f then
p(b,"It should take "..f..": "..A(a)..".",2)end;if(a.fail or 0)>=0.2 then
p(b,("Careful: such a run fails about %.0f times in 100."):format(
a.fail*100),2)end;return b end
function o.job(a,b)b=b or q()local c=("%d %s: "):format(a.id,a.what)
if
a.state=="running"then
c=c.."running for "..
o.dur(a.age).. (a.where and", manager "..a.where or
", waiting for a Manager")local d=o.expected(a)
if a.slow then
c=c..". Slow: "..
(d or"less").." was expected, and none of "..
(a.sure or 0).." runs took so long"elseif d then c=c..", "..d end else
c=c..
a.state..
(a.took and" after "..o.dur(a.took)or"")..
(a.where and", manager "..a.where or"")if a.note then c=c..". "..a.note end end;return p(b,c..". ("..a.by..")",4)end
function o.jobs(a)local b=q()if#a==0 then
b:insert("The Foreman has started no jobs yet.")return b end
for d,c in ipairs(a)do o.job(c,b)end;return b end
function o.results(a)local b=o.job(a)for c,d in ipairs(a.results or{})do
p(b,("  %d: %s"):format(c,d),5)end;if a.more then
b:insert("  and "..a.more..
" more: cluster result "..a.id)end;if a.gone then
p(b,("  Its results are not kept: only the last %s have theirs."):format(o.many(a.gone,"job")),2)end
if a.stored then
b:insert("  The results are on a Storage Node:")b:insert("  cluster result "..a.id)end;return b end
function o.schedules(a)local b=q()
if#a==0 then return
p(b,"Nothing is scheduled. foreman schedule ORDER every 30m",2)end
for d,c in ipairs(a)do
local e=("%d %s, %s, for %s"):format(c.id,c.what,c.when,c.by)
if c.off then e=e..". Off: "..c.off elseif c.left then e=e..
". Next in "..o.dur(c.left)end;p(b,e..".",4)end;return b end;local B={ai="Model",exec="ai-exec"}
function o.answer(a)local b=q()
for d,c in ipairs(a.lines or{})do
if
c.who~="you"then local e=(B[c.who]or"ai-exec")..": "for f in(
tostring(c.text).."\n"):gmatch("(.-)\n")do if f~=""then
p(b,e..f,2)e="  "end end end end
if#b==0 then b:insert("The model said nothing.")end;return b end
function o.confirmed(a)local b=q()if a.outcome=="declined"then return
p(b,"Refused: "..tostring(a.what)..".",2)end
if
a.outcome=="ok"then return
p(b,"Done: "..tostring(a.what)..
".".. (
a.data and" ("..tostring(a.data)..")"or"")..
(a.text and" "..a.text or""),2)end;return
p(b,"It failed: "..tostring(a.text or a.err),2)end
local function u(a,b)local c={}for e,d in ipairs(b)do
if(a[d]or 0)>0 then c[#c+1]=a[d].." "..d end end;return table.concat(c,", ")end
local function v(b,a)local c={}for d in pairs(a)do c[#c+1]=d end;table.sort(c)
for e,d in ipairs(c)do
local f=a[d]local g
if f.last=="new"and f.gone==0 then g="is new"elseif f.last=="removed"then
g="was taken off the cluster"elseif f.gone==0 then
g=f.last=="restarted"and"started again"or"came back"else
g="went away"..
(f.gone>1 and" "..f.gone..w or"")..
(f.last=="gone"and" and is still gone"or" and is back")end
p(b,d:sub(1,1):upper()..d:sub(2).." "..g..".",2)end end
local function s(b,c,a)for e,d in ipairs(a)do p(b,"  "..c..d,4)end;if a.more then
b:insert("  and "..a.more..
" more: foreman log 50")end end
function o.report(a)local b=q()
if a.ago then
b:insert("The last "..o.dur(a.ago)..":")elseif a.firstShift then
b:insert("Your first shift. Since the log began:")else
p(b,"Since your last shift"..
(a.last and
(", %s (%s ago)"):format(o.when({real=a.last},a.tz),o.dur((
a.at or a.last)-a.last))or"")..":",2)end;local j=#b
local h=u(a.jobs,{"done",x,"stopped","lost"})if h~=""then
p(b,"Jobs: "..h..
(a.jobs.slow>0 and
"; "..a.jobs.slow.." ran far too long"or"")..".",2)end
s(b,"failed: ",a.bad)local e={}for k in pairs(a.unstarted)do e[#e+1]=k end
table.sort(e)for l,k in ipairs(e)do
p(b,("Schedule %s could not start its order %s."):format(k,o.many(a.unstarted[k].n,"time")),2)end
local i=u(a.others,{"done",x,"cancelled"})if i~=""then
p(b,"Jobs not started here: "..i..".",2)end;v(b,a.managers)v(b,a.storage)if
a.cluster>0 then
p(b,"clusterd stopped"..
(a.cluster>1 and" "..a.cluster..w or"")..".",2)end;if a.starts>0 then
p(b,"The Foreman started"..
(
a.starts>1 and" "..a.starts..w or"")..".",2)end
if a.refused.n>0 then local k={}for l in
pairs(a.refused.seats)do k[#k+1]=l end;table.sort(k)
p(b,
o.many(a.refused.n,"refused sign-on")..
(#k>0 and", at "..table.concat(k,", ")or"")..".",2)end;s(b,"roster, ",a.people)s(b,"log: ",a.log)local f=a.model
local g=u(f,{"done","refused",x})
if f.asked>0 or g~=""then
p(b,"The model was asked "..o.many(f.asked,"time")..
(g~=""and": "..g or"")..".",2)s(b,"",f.lines)end;if#b==j then b:insert("Nothing happened.")end
local c=a.now;if#c.running>0 then b:insert("Running now:")for l,k in ipairs(c.running)do
o.job(k,b)end end
local d=q()if not c.up then d:insert("  clusterd is not running.")elseif c.active==0 then
d:insert("  No Manager is up.")end;for l,k in ipairs(c.away)do
p(d,("  Manager %s is %s."):format(k.id,k.state),4)end;for l,k in ipairs(c.nodesGone)do
d:insert("  Storage Node "..k..
" does not answer.")end
for l,k in ipairs(c.running)do if k.slow then
p(d,("  Job %d runs far too long."):format(k.id),4)end end;for l,k in ipairs(c.schedulesOff)do
p(d,("  Schedule %d has stopped."):format(k.id),4)end;if#d>0 then
b:insert("Wrong now:")for l,k in ipairs(d)do b:insert(k)end else
b:insert("Nothing looks wrong now.")end;if#a.suggest>0 then
b:insert("Suggestions:")end
for l,k in ipairs(a.suggest)do local m=k.why
if type(m)=="table"then
m=("%s has run %s; about %s was expected, and none of %d past runs took so long."):format(m.what,o.dur(m.age),o.dur(m.est),
m.sure or 0)end
p(b,("%d. %s. %s"):format(l,k.what,m),3)end;return b end;local function t(a)return
("%.0f %%"):format((math.exp(a)-1)*100)end
function o.model(a)local b=q()
if
not a.dur then
if a.runs<a.least then
return
p(b,("%s known, and learning takes %d. Until then the median of an order's own runs answers."):format(
o.many(a.runs,"finished run").. (a.runs==1 and" is"or" are"),a.least),2)end;return
p(b,o.many(a.runs,"finished run").." to learn from, and nothing learned yet: foreman train",2)end
p(b,("Learned %s from %d runs; %d others were kept back to test it."):format(o.when({real=a.at,game=a.game},a.tz),a.learned,a.kept),2)local c=a.dur
if c.used~="rule"then
p(b,("How long: what was learned is used%s. On %d runs it never saw it was off by %s; the median of an order's past runs by %s."):format(
c.used=="old"and" (the earlier one, still the better)"or"",c.n,t(c.off),t(c.rule)),2)else
p(b,"How long: the median of an order's past runs is used. "..
(c.new and
("On %d runs kept back it was off by %s; what was learned was off by %s, which is not clearly better."):format(c.n,t(c.rule),t(c.new))or
"There was too little to learn from."),2)end;local e=a.fail
if e.used~="rule"then
p(b,("Failing: what was learned is used. It judged %d runs (%d failed) better than each order's plain rate."):format(e.n,e.bad),2)else
p(b,"Failing: each order's plain rate is used. "..
(e.new and"What was learned was not clearly better."or
"Too few runs failed to learn why."),2)end
for g,f in ipairs(a.managers or{})do
if#a.managers>1 then
b:insert(f.times<1.005 and
("  manager %d: the quickest"):format(f.id)or
("  manager %d: %.1f times as long"):format(f.id,f.times))end end;local d=a.where or{}
p(b,("%s of %s, %s, in %s."):format(o.many(d.steps or 0,"step"),o.many(
d.shards or 0,"part"),# (d.managers or{})>0 and"on manager "..
table.concat(d.managers,", ")or
"all on the Master".. (d.why and" ("..d.why..
")"or""),o.dur(a.took)),2)if(d.redone or 0)>0 and#d.managers>0 then
p(b,
o.many(d.redone,"part").." did not come back and were done here.",2)end
if a.fresh>0 then b:insert(
o.many(a.fresh,"run").." since then.")end;return b end;return o