local m,n,o="damaged","no_reading","string"local k={}k.VERSION="1.0.0"k.EPS=0.0005
k.TOL=0.005
local p={{"level_min",0,0,1},{"level_max",0.10,0,1},{"safe_level",0,0,1},{"level_rate",0.01,0.001,1},{"raise_interval",60,1,3600},{"setpoint_ttl",10,5,300},{"hold_max",300,60,86400}}local q={master=true,rods=true,ai_enabled=true,announce=true}
local r="^%x%x%x%x%x%x%x%x%-%x%x%x%x%-%x%x%x%x%-%x%x%x%x%-%x%x%x%x%x%x%x%x%x%x%x%x$"
local function l(a)return type(a)=="number"and a==a and a>-math.huge and a<
math.huge end
function k.mergeConfig(a)local b,e={},{}
local function c(g,...)e[#e+1]=string.format(g,...)end;local d=type(a)=="table"if not d then
c("the config did not load: nothing is allowed")end;a=d and a or{}local f={}
for h,g in ipairs(p)do
local j,u,v,w=g[1],g[2],g[3],g[4]f[j]=true;local i=a[j]
if l(i)and i>=v and i<=w then b[j]=i else b[j]=u;if d then
c("%s %s; using %s",j,i==nil and
"is missing"or("= "..
tostring(i).." is not a number from "..v.." to "..w),tostring(u))end end end
if b.level_min>b.level_max then
c("level_min %s is above level_max %s; using 0",tostring(b.level_min),tostring(b.level_max))b.level_min=0 end
if b.safe_level>b.level_max then
c("safe_level %s is above level_max %s, which is not safe (0 is fully in); using 0",tostring(b.safe_level),tostring(b.level_max))b.safe_level=0 end;b.ai_enabled=a.ai_enabled==true;if d and a.ai_enabled~=true and
a.ai_enabled~=false then
c("ai_enabled is not true or false; using false")end
b.announce=a.announce==true
if a.master~=nil then
if type(a.master)==o and a.master:match(r)then
b.master=a.master:lower()else
c("master must be the Master's FULL modem address; ignoring %s",tostring(a.master))end end
if a.rods~=nil then
if a.rods=="all"then b.rods="all"elseif
l(a.rods)and a.rods>=0 and a.rods<=4 and a.rods==math.floor(a.rods)then
b.rods=math.floor(a.rods)else
c("rods must be a colour group 0 to 4 or \"all\"; ignoring %s",tostring(a.rods))end end
for g in pairs(a)do if not f[g]and not q[g]then
c("there is no setting called %s",tostring(g))end end;return b,e end
function k.newState(a,b)return
{enabled=a.ai_enabled,boot=tostring(b),seq=0,sp=nil,raised_at=nil,last=nil,off=nil,scram=nil}end
function k.nextId(a)return a.boot.."-".. (a.seq+1)end;local function s(a)return l(a)and a>=0 and a<=1 end
function k.record(b,a)
a=a or b.sp;local c={}if a then
c[1]=string.format("level=%.4f rods=%s id=%s",a.level,tostring(a.rods),tostring(a.id))end;if b.off then
c[#c+1]="off="..b.off end
if b.scram then c[#c+1]="scram="..b.scram end;if#c==0 then return nil end;c[#c+1]="end"return table.concat(c," ")end
function k.readRecord(a)local b,e={},0;local f=
type(a)==o and a:match("^([%w%._=%- ]+) end$")or""for g,h in
f:gmatch("(%w+)=([%w%._%-]+)")do b[g],e=h,e+1 end;local d=e>0
local c={off=b.off,scram=(b.scram=="wanted"or b.scram==
"done")and b.scram or nil}
d=d and(b.scram==nil or c.scram~=nil)
if d and(b.level or b.rods or b.id)then
local h,g=tonumber(b.level),
b.rods=="all"and"all"or tonumber(b.rods)
d=s(h)and b.id~=nil and(g=="all"or
l(g)and g>=0 and g<=4 and g%1 ==0)if d then c.sp={id=b.id,level=h,rods=g}end end
if not d then c={damaged=true,off=m,sp={id=m,level=1}}end
if c.sp then c.sp.at,c.sp.hold,c.sp.expires,c.sp.ending=0,0,0,"restart"end;return c end
local function t(a)return math.floor(a*1000+1e-6)/1000 end
function k.decide(c,b,a,d,e)
local g={requested=l(d)and d or nil,applied=b.sp and b.sp.level or nil}local function f(w,x)g.refused_by,g.detail=w,x;return g end
if not l(d)or d<0 or
d>1 then return
f("bad_level","a level is a number from 0 (rods fully in) to 1 (fully out)")end
if a.scram then return
f("scrammed","the reactor was scrammed; the operator there restarts the controller")end
if not b.enabled then
return
f("ai_disabled",

b.off=="scram"and"the reactor was scrammed before its machine restarted"or
b.off==m and"its record of the rods was damaged: somebody has to look at them"or"switched off at the reactor")end
if b.sp and b.sp.ending then return
f("reverting","the console refused to put the rods back in; trying again")end
if c.rods==nil then return
f("no_setlevel","no rod group is chosen: rods in /etc/reactor-guard.cfg")end
if not a.running then return f(n,"the controller is not running")end;if not a.can_set then
return f("no_setlevel","the console cannot set this rod group's level")end;if not a.fresh then return
f(n,"the controller has no fresh reading")end;local i=a.rods;if not i then return
f(n,"no manual control rod of that group was found")end;local j=a.aim and
math.min(a.aim,i.mean)or i.mean;local v=a.aim and
math.min(a.aim,i.lo)or i.lo;local h=d;if
h>c.level_max then h,g.clamped_by=c.level_max,"level_max"end
local u=math.min(c.level_min,j)if h<u then h,g.clamped_by=u,"level_min"end
if h>v+k.EPS then if
a.level~="ok"then
return f("not_ok","rods are only withdrawn while the controller reports OK")end
local w=b.raised_at and(
b.raised_at+c.raise_interval-e)or 0
if w>0 then g.retry_in=w;return
f("rate_limit",string.format("one raise every %gs",c.raise_interval))end;if h>j+c.level_rate then
h,g.clamped_by=t(j+c.level_rate),"rate_limit"end;g.raise=true elseif a.level~="ok"and
a.level~="warn"then return
f("not_ok","the controller has not judged the reactor safe to touch")end;g.applied=h;return g end
function k.accept(e,a,b,f,c,g)a.seq=a.seq+1;local d=b.rods and b.rods.lo
a.sp={id=a.boot.."-"..a.seq,level=f.applied,rods=e.rods,by=g,at=c,hold=
c+e.hold_max,expires=math.min(c+e.setpoint_ttl,c+e.hold_max),peak=d and math.min(d,
b.aim or d)or nil,n=b.rods and b.rods.n or nil}if f.raise then a.raised_at=c end;return a.sp end
function k.renew(d,a,b,c)local e=a.sp
if

type(b)==o and e and e.id==b and a.enabled and not e.ending and c<e.expires and c<e.hold then
e.expires=math.min(c+d.setpoint_ttl,e.hold)return true,e.expires-c end;return false,"no_such_setpoint",
e and e.id==b and e.ending or a.last and a.last.id==b and
a.last.why or nil end
function k.due(d,b,a,c)local e=b.sp;if not e then return nil end
if a.scram then return
a.scrammed and{act="drop",why="scram"}or nil end;local f=a.rods
if f and(a.unread or 0)==0 then if e.n~=f.n then
e.n,e.peak=f.n,nil end
if f.lo<
math.min(e.level,e.peak or f.lo)-k.TOL then return{act="yield",why="by_hand"}end;e.peak=math.max(e.peak or f.lo,f.lo)end
local g=
e.ending or(not b.enabled and"off")or
(c>=e.hold and"hold_max")or(c>=e.expires and"silent")or nil;if not g then return nil end;return
{act="revert",why=g,level=math.min(e.level,d.safe_level,f and f.lo or 1)}end;function k.ended(a,b,c,d)local e=a.sp
a.last={id=e and e.id,why=b,from=e and e.level,level=c,at=d}a.sp=nil end
function k.failed(a,b)if a.sp then a.sp.ending=
a.sp.ending or b end end;return k