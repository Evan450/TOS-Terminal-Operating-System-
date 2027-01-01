local L,H,O="_kernel_","kernel","kernel.process"local I=require("computer")
local E=require("kernel.monitor")local B={}local U=4;local V,W=3,12;local function F(a)return utf8.len(a)or#a end
local function D(a,b)if
b<=0 then return""end;if F(a)<=b then return a end;if not utf8.len(a)then
return a:sub(1,b)end
return a:sub(1,utf8.offset(a,b+1)-1)end
local function J(a,b)a=D(a,b)return a.. (" "):rep(b-F(a))end;B.pad,B.cut=J,D;local C=E.fmtUptime
local function X(a)return
a<10 and a%1 >0 and string.format("%.1fs",a)or C(a)end
function B.wrap(b,a)local c={}
for e,d in ipairs(b)do local f=""
for g in tostring(d):gmatch("%S+")do if f~=""and
F(f)+1+F(g)>a then c[#c+1]=f;f=""end;f=
f==""and D(g,a)or f.." "..g end;c[#c+1]=f end;return c end
local K={["kernel:cron"]={"Job clock","Starts the scheduled jobs that are due."},["kernel:power"]={"Battery check","Watches a tablet's energy."},["kernel:session_sweep"]={"Old logins","Ends logins that have run out."},["kernel:rc_supervise"]={"Service watch","Starts a service again that stopped by itself."},["kernel:log_flush"]={"Log to disk","Writes the newest log lines to the disk."}}local function P(a)a=tostring(a or"?")
return K[a]and K[a][1]or
(a:gsub("^kernel:",""):gsub("^compat:%a+$","a program"):gsub("_"," "))end
local function Y(a,b,c,d)if
a.pid==b.hide then return nil end
if b.all then if
c>=2 or(d~=nil and a.user==d)then return true end;return c>=1 and"other"or nil end
if b.seat and a.display and a.display~=b.seat then return nil end;return
c>=2 or a.user==nil or a.user==d or a.user==L end;local function G(a)local b=package.loaded[a]return
type(b)=="table"and b or nil end
function B.gather(a)a=a or{}
local i=require(O)local j=a.session
local l,o=j and j.tier or 0,j and j.user or nil;local g,k=l>=2,I.uptime()
local x=a.front or
(a.seat and i.getForeground(a.seat))or nil;local p=rawget(_G,"_TOS")or{}local function b(A,ab,ac,ad)local ae=ad or{}
ae.kind,ae.id,ae.label,ae.kids=A,ab,ac,{}return ae end;local function c(A,ab)
A.kids[#A.kids+1]=ab;return ab end
local f=b(H,H,"TOS "..tostring(p.version or""),{right=
"up "..C(k)})local d,q={},i.list()
for ab,A in ipairs(q)do local ac=Y(A,a,l,o)
if ac=="other"then
d[A.pid]=b("other","p"..A.pid,"(other user)",{pid=A.pid})elseif ac then local ad=i.vitals and i.vitals(A.pid)or{}
if
ad.doing=="program"and
not tostring(A.name):find("^shell:")then ad.doing="waiting"end;local af=E.canAct(l,o,a.seat,A)
local ae=b("proc","p"..
A.pid..":"..tostring(ad.gen),E.describe(A),{pid=A.pid,name=A.name,state=A.tsr and"TSR"or ad.doing or A.state,owner=(
A.user or L)==L and H or A.user,tsr=A.tsr or false,cpu=A.cpuTime or 0,isFg=
A.pid==x,canAct=af,seat=A.display,doing=ad.doing,left=ad.left,caps=g and A.caps or nil})if af or g then ae.age=ad.created and k-ad.created
ae.cmd,ae.cwd,ae.ports,ae.wants,ae.queued=ad.cmd,ad.cwd,ad.ports,ad.wants,ad.queued end
d[A.pid]=ae end end;local e={}local r,s={},{}
if g then local ad=G("kernel.rc")
local ag,ab=pcall(ad and ad.list or error)
if ag and type(ab)=="table"and#ab>0 then
local aj=b("group","services","Services")local ak=0
for am,al in ipairs(ab)do if al.running then ak=ak+1 end
r[al.name]=c(aj,b("svc","s:"..al.name,al.name,{name=al.name,running=
al.running or false,enabled=al.enabled~=false,status=E.svcStatus(al),canAct=true,svc=al,age=al.startedAt and k-al.startedAt}))end;aj.right=ak.." running"e[#e+1]=aj end;local ae=G("kernel.cron")
local ah,ac=pcall(ae and ae.list or error)
if ah and type(ac)=="table"and#ac>0 then
local aj=b("group","jobs","Scheduled jobs")
for al,ak in ipairs(ac)do
local am=math.max(0,
(ak.lastRun or 0)+ (ak.interval or 0)-k)
s["cron:"..tostring(ak.name)]=c(aj,b("job","j:"..tostring(ak.id),tostring(ak.name),{job=ak,due=am,right=
ak.enabled and
("every "..C(ak.interval)..", next in "..C(am))or"off"}))end;e[#e+1]=aj end;local af=p.net and G("kernel.net")
local ai,A=pcall(af and af.status or error)if ai and type(A)=="table"then
e[#e+1]=b("net","net","Network",{net=A,right=A.available and"port "..
tostring(A.listenPort)or"off"})end end;local m=b("group","timers","Timers",{shut=true})
local n=b("group","listeners","Listeners",{shut=true})local t=G("kernel.event")
local y,z=pcall(t and t.registered or error)
for ab,A in ipairs(y and z or{})do local ac=A.pid and d[A.pid]if not A.pid then ac=A.service and
r[A.service]end
if ac then
if
ac.kind=="svc"or ac.canAct or g then ac.holds=ac.holds or{timers=0,signals={}}if
A.kind=="timer"then ac.holds.timers=ac.holds.timers+A.n else
ac.holds.signals[
#ac.holds.signals+1]=A.signal end end elseif g and not A.pid then local ad=A.n>1 and"  x"..A.n or""
if A.kind==
"timer"then
c(m,b("timer","t:"..A.source..
":"..tostring(A.every)..tostring(A.service),P(A.source),{reg=A,right=
(A.every and
"every "..X(A.every)..", next"or"once,").." in "..C(A.due)..ad}))else
c(n,b("listener","l:"..
A.signal..":"..A.source..tostring(A.service),A.signal,{reg=A,right="for "..P(A.source)..ad}))end end end
for ab,A in ipairs(q)do local ac=d[A.pid]
if ac then local ad=d[A.parent]if ad and ad.kind=="other"then
ad=nil end;if ac.kind=="proc"then ac.by=ad and ad.pid or nil;ac.byKernel=
A.parent==nil end
c(ad or
(
A.source=="cron"and ac.kind=="proc"and s[A.name])or f,ac)end end;local u=a.shell and d[a.shell]
if u then local A={}
for ac,ab in ipairs(a.tabs or{})do local ad=ab.pid and
d[ab.pid]
if ad then ad.tab,ad.tabType=ac,ab.type else local af=tostring(
ab.label or ab.type or"?")local ae="tab:"..tostring(ab.type)..
":"..af;A[ae]=
(A[ae]or 0)+1
c(u,b("tab",ae..":"..A[ae],af,{tab=ac,right=
ac==a.activeTab and"tab, in front"or"tab"}))end end end;for ab,A in ipairs(e)do c(f,A)end;if#m.kids>0 then c(f,m)end;if
#n.kids>0 then c(f,n)end
local function v(A)local ac={}for af,ae in ipairs(A.kids)do
if
ae.kind=="proc"and#ae.kids==0 then ac[ae.label]=(ac[ae.label]or 0)+1 end end;local ab,ad={},{}
for af,ae in
ipairs(A.kids)do
if
ae.kind=="proc"and#ae.kids==0 and ac[ae.label]>U then local ag=ad[ae.label]
if not ag then
ag=b("group","same:"..A.id..":"..ae.label,ae.label,{shut=true,right="alike"})ad[ae.label]=ag;ab[#ab+1]=ag end;c(ag,ae)else ab[#ab+1]=ae;v(ae)end end;A.kids=ab end;v(f)local h={}
local function w(A,ab,ac)A.depth,A.last=ab,ac;h[#h+1]=A;local ae,ad=#h,0
for af,ag in ipairs(A.kids)do ad=ad+w(ag,ab+1,af==#
A.kids)end;if
A.kind=="group"and#A.kids> (a.small and V or W)then A.shut=true end
A.under,A.procs,A.kids=#h-ae,ad,nil
return ad+ (A.kind=="proc"and 1 or 0)end;w(f,0,true)return h end
B.OPEN=setmetatable({},{__index=function()return true end})
function B.fold(b,a,c)local f,g,h,i="├","└","│  ","─"if c then f,g,h,i="|","`","|  ","-"end;local d,j,e={},{},
nil
for l,k in ipairs(b)do local m=k.depth or 0
if not e or m<=e then j[m]=k.last
local p=a and a[k.id]if p==nil then p=not k.shut end
k.folded=(k.under or 0)>0 and not p;e=k.folded and m or nil;local n={}for o=1,m-1 do
n[o]=j[o]and"   "or h end;if m>0 then n[m]=(k.last and g or f)..
(k.folded and"+"or i).." "elseif k.folded then
n[1]="+ "end
k.prefix=table.concat(n)d[#d+1]=k end end;return d end
function B.step(a,c,d,b)local e=a[c]if not e then return nil end
if(e.under or 0)>0 and
(e.folded and b or not
e.folded and not b and(e.depth or 0)>0)then d[e.id]=b elseif b and
(e.under or 0)>0 then return a[c+1]and a[c+1].id elseif not b then for f=c-1,1,-1 do
if
(a[f].depth or 0)< (e.depth or 0)then return a[f].id end end end;return e.id end
function B.shares(b,a)local c=I.uptime()
if not a.at or c-a.at>=1 then local d,e={},{}
for g,f in ipairs(b)do
if
f.kind=="proc"then d[f.id]=f.cpu;local h=a.cpu and a.cpu[f.id]if h then
e[f.id]=math.min(100,
(f.cpu-h)/ (c-a.at)*100)end end end;a.at,a.cpu,a.share=c,d,e end;for e,d in ipairs(b)do d.share=a.share[d.id]end end;local M=70;local Q,R=120,100
local function N(d,a,e,b,f,c)if d>=M then return
string.format(" %5s %-9s %-8s %7s %4s",a,D(e,9),D(b,8),f,c)end;return
string.format(" %4s %-8s %4s",a,D(b,8),c)end
function B.head(a,b)local c=a>=Q and R or a
local d=N(a,"PID","Owner","State","CPU",b and""or"now")return
J(J(" Name",c-#d)..d.. (c<a and"  Command"or""),a)end
function B.line(a,b)
local c=(a.isFg and"*"or" ").. (a.prefix or"")..
tostring(a.label or a.name)if a.folded then c=c.." ("..a.under..")"end;local d=
b>=Q and R or b
if a.kind=="proc"or a.kind=="other"then
local g=a.kind=="proc"
local h=N(b,tostring(a.pid),g and tostring(a.owner)or"",g and
tostring(a.state)or"",
g and string.format("%.1fs",a.cpu or 0)or"",
g and a.share and string.format("%.0f%%",a.share)or"")
return J(c,d-#h)..h..
(d<b and a.cmd and"  "..D(a.cmd,b-d-2)or"")end;local e=tostring(a.right or a.status or"")if
e==""then return D(c,b)end;local f=math.min(d-#N(b,"","","","","")+1,
b-F(e))f=math.max(f,
math.min(F(c),b-8)+1)return
D(J(c,f-1).." "..e,b)end
local Z={running="It is the one showing you this.",busy="At work on something long.",program="Runs a program that was typed at its prompt.",drowsy="In the background, at half speed.",frozen="In the background and stopped, because nobody has looked at it for a while. It goes on when you switch to it."}
local function S(a)if not a then return nil end;local b={}if a.timers>0 then
b[1]=a.timers.. (a.timers==1 and" timer"or
" timers")end
if#a.signals>0 then b[#b+1]="listens for "..
table.concat(a.signals,", ")end;return
#b>0 and"Holds "..table.concat(b,"; ").."."or nil end
local function T(a)if type(a)~="table"then return nil end;local b,c={},0;for d,e in pairs(a)do
d=tostring(d)
if not e then d=nil elseif d:find("^peripheral%.")then c=c+1 else b[#b+1]=d end end
table.sort(b)
if c>0 then b[#b+1]=c..
(c==1 and" peripheral"or" peripherals")end
return#b>0 and table.concat(b,", ")or nil end
local function _(a,b)local c=Z[a.doing]
if a.doing=="pausing"then c="Pausing, "..
C(math.ceil(a.left or 0)).." left."elseif not c then
c=


a.wants and"Waits for "..table.concat(a.wants,", ").."."or a.isFg and"In front, and waits for a key or a click."or"Waits for something to happen."end
b(c.. (a.tsr and" Marked TSR (resident)."or""))
b("PID "..
a.pid..
", "..
a.owner..

(a.seat and", seat "..a.seat or"")..
(
a.age and". Started "..
C(a.age).." ago"..
(a.by and" by PID "..a.by or
a.byKernel and" by the kernel"or"")or"")..".")if a.cmd then b("Command: "..a.cmd)end
b(S(a.holds))
b(string.format("CPU %.1f s in all%s.",a.cpu or 0,a.share and
string.format(", %.0f%% since the last look",a.share)or""))if a.ports and#a.ports>0 then
b("Open ports: "..table.concat(a.ports,", "))end
if(a.queued or 0)>0 then b(a.queued..
" signals wait for it.")end;local d=T(a.caps)if d then b("May use: "..d)end;if a.cwd then
b("Folder: "..a.cwd)end end
function B.detail(a)local c={}
local function b(d)if d and d~=""then c[#c+1]=d end end
if a.kind=="proc"then _(a,b)elseif a.kind=="other"then b("Another user's.")elseif a.kind==H then
b(
"Everything here runs in it. ".. (a.right or"")..".")local d=rawget(_G,"_TOS")or{}if d.build then
b("Build "..
tostring(d.build)..", "..tostring(
d.variant or"?")..".")end elseif a.kind=="tab"then
b("A tab of this shell. Enter goes to it.")elseif a.kind=="svc"then local d=a.svc or{}local e=tostring(a.status or"")
b(
e:sub(1,1):upper()..
e:sub(2).. (a.age and" for "..C(a.age)or"")..

".".. (d.lastError and" It said: "..tostring(d.lastError)or
""))b(S(a.holds))
b("Runs as "..

(
(d.user or"root")==L and"the kernel"or tostring(d.user or"root"))..
((d.restartCount or 0)>0 and
", started again "..d.restartCount.." times"or"")..".")local f=T(d.caps)if f then b("May use: "..f)end;if d.deps and
#d.deps>0 then
b("Needs: "..table.concat(d.deps,", "))end
if d.path then b("File: "..d.path)end elseif a.kind=="job"then local d=a.job
b(
d.enabled and"Runs every "..C(d.interval)..
", next in "..C(a.due).."."or"Switched off.")
b("As "..tostring(d.user or"root")..
": "..tostring(d.script or""))elseif a.kind=="net"then local d=a.net
b("This machine is "..
tostring(d.hostname).." ("..
tostring(d.address)..
"), port "..tostring(d.listenPort)..
(d.encrypted and", encrypted."or"."))local e=d.peers or{}
b(string.format("Peers: %d trusted, %d known, %d unknown, %d blocked.",e.trusted or 0,e.known or 0,
e.unknown or 0,e.blocked or 0))elseif a.kind=="timer"or a.kind=="listener"then local d=a.reg
local e=d.service and
"service "..d.service or tostring(d.source)
if a.kind=="timer"then
b(K[d.source]and K[d.source][2]or
"A timer of "..e..".")b((d.n>1 and d.n.." of them, "or"")..
a.right..".")else
b(
"Called for every "..
d.signal..", for "..e..
(d.n>1 and", "..d.n.." times"or"")..".")end elseif a.kind=="group"then
b((a.under or 0)..
" in it"..
(a.right and a.right~="alike"and", "..
a.right or"")..". Right opens it, Left closes it.")end;return c end
function B.vitals(a,b)
local e=require("kernel.hal").freeMemory()
local c=I.totalMemory and I.totalMemory()or 0;local f=0;for i,h in ipairs(a)do
if h.kind=="proc"or h.kind=="other"then f=f+1 end end;local g,d=C(I.uptime()),1024;if
(b or 80)<M then
return string.format("up %s · %dK of %dK free · %d proc",g,e//d,c//d,f)end;return
string.format("up %s  ·  mem [%s] %dK/%dK free %dK  ·  %d proc",g,E.memBar(
c-e,c,12),(c-e)//d,c//d,e//d,f)end
function B.question(a,b)local c=a.kind=="proc"and a.procs or 0;if c<1 then
return nil end;if(b or 80)<M then return
"Kill it and "..c.." more?  Y all  O only it  N no"end
return string.format("Kill %s and the %d under it?   Y all %d   O only it   N no",D(a.label,24),c,
c+1)end
local function aa(a,b)local c,d={},{}for g,f in ipairs(a.list())do
if f.parent then
c[f.parent]=c[f.parent]or{}table.insert(c[f.parent],f)end end
local function e(f)for h,g in ipairs(c[f]or{})do
e(g.pid)d[#d+1]=g end end;e(b)return d end
function B.kill(b,c,a)local d,f=require(O),G("kernel.log")
local g,h=d.kill(b,{kernel=true})if not g then return false,h end;local e=d.current and d.current()
a=a or e and
e.principal and e.principal.user or H;if f then
f.warn(H,"Killed PID "..b..
" ("..tostring(c)..") from monitor by "..a)end;return true end
function B.killBranch(a,b)local c=require(O)
local d,e=c.current and c.current(),c.get(a)
if not e or e.state==c.STATE.DEAD then return false,"No such process"end;local g=aa(c,a)
if d then if d.pid==a then return false,
"Refused: PID "..a.." is the shell you are in"end;for k,j in
ipairs(g)do
if j.pid==d.pid then return false,"Refused: the shell you are in is under it"end end end;local h,i=B.kill(a,e.name)if not h then return false,i end;local f=1;for k,j in ipairs(g)do
if(not b or
b(j))and B.kill(j.pid,j.name)then f=f+1 end end;return true,f end
function B.act(a,b)local d=require(O)local k=G("kernel.log")
local f=d.current and d.current()if not f then return false,"no calling process"end
local e,g=f.display,f.principal;local i,j=g and g.user or nil,g and g.tier or 0
if a=="svc"then if j<2 then return
false,"admin only"end
local o,n=pcall(require,"kernel.rc")
if not(o and n and n.list)then return false,"rc unavailable"end;for q,p in ipairs(n.list())do
if p.name==b then return E.svcToggle(n,p,i)end end;return false,"no such service"end;local c=d.get(tonumber(b)or-1)
if not c or
c.state==d.STATE.DEAD then return false,"no such process"end
if e and c.display and c.display~=e then return false,"not on this seat"end
local h=c.principal and c.principal.user or nil
if j<2 and h~=nil and h~=i and h~=L then return false,"not permitted"end;local function l(n)
return
(not e or not n.display or n.display==e)and E.canAct(j,i,e,n)end
local m={pid=c.pid,user=h,display=c.display}
if a=="switch"then
if c.pid==f.pid then return false,"already in front"end
if not c.display then return false,"It has no screen to switch to"end;d.setForeground(c.pid,e,{kernel=true});(d.signalKernel or d.signal)(c.pid,"tos_focus")if
k then
k.info(H,"Switched to PID "..c.pid..
" ("..tostring(c.name)..") from monitor tab")end;return true end
if c.pid==f.pid then return false,
"Refused: PID "..c.pid.." is the shell you are in"end;if not l(m)then return false,"not permitted"end
if a=="kill"then return
B.kill(c.pid,c.name)elseif a=="killtree"then return B.killBranch(c.pid,l)elseif a=="tsr"then if not c.tsr then
local n,o=d.goTSR(c.pid)return n~=false,o end;c.tsr=false
c.state=d.STATE.READY;return true end;return false,"unknown action"end;return B