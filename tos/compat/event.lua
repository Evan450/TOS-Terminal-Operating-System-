local w,y,t="function","signal '","string"local q=require("kernel.event")
local u=require("computer")local p={}local r={}setmetatable(r,{__mode="k"})
local z={modem_message=true,key_down=true,key_up=true,clipboard=true,tos_login_complete=true,tos_logout=true,tos_shutdown=true,tos_seat_changed=true,tos_shell_exited=true}local A={key_down=true,key_up=true,clipboard=true}local function v(a)return
type(a)==t and z[a]==true end
local function B(a)local b=q.reservedSignal;if
type(b)~=w then return true end;return b(a)end;local C=3
local function D(a,c,b)if not v(a[1])then return true end;if not c then return false end;return

A[a[1]]==true or(a[1]=="modem_message"and b._hearsPort~=nil and
b._hearsPort(a[2],a[4]))end
local function s(b,a)a=a or math.huge
local e=package.loaded["kernel.process"]local c=package.loaded["kernel.sandbox"]
local d=
e and e.inProcess and
e.inProcess()and c and c._safePullSignal and true or false;if not d then a=math.min(a,C)end;local f=u.uptime()+a
while true do local h=f-
u.uptime()if h<0 then return nil end;local g
if d then
g=table.pack(c._safePullSignal(h))else g=table.pack(q.pull(h))end
if g[1]==nil then if d or u.uptime()>=f then return nil end elseif D(g,d,c)and(not b or
b(table.unpack(g,1,g.n)))then return
table.unpack(g,1,g.n)end end end
local function x(a,...)local b=table.pack(...)if a==nil and b.n==0 then return nil end
return
function(...)
local c=table.pack(...)if a and
not(type(c[1])==t and c[1]:match(a))then return false end
for d=1,b.n do if b[d]~=nil and
b[d]~=c[d+1]then return false end end;return true end end;function p.pull(...)if type((...))==t then return s(x(...))end;return
s(x(select(2,...)),(...))end
function p.pullFiltered(...)
local a,b=...if type(a)==w then return s(a)end;return s(b,a)end
function p.pullMultiple(...)local a,b=table.pack(...),nil;if type(a[1])=="number"then b=a[1]
a=table.pack(select(2,...))end;if a.n==0 then return s(nil,b)end;return
s(function(c)if type(c)~=
t then return false end;for d=1,a.n do if a[d]~=nil and c:match(a[d])then
return true end end;return false end,b)end
function p.listen(a,b)if v(a)then return false,
y..tostring(a).."' is not available to user programs"end;if
type(a)~=t or type(b)~=w then return false end;local c=r[b]if c and
c[a]then return false end
local d=q.on(a,function(...)
if b(...)==false then p.ignore(a,b)end end,"compat:event")if not c then c={}r[b]=c end;c[a]=d;return d end
function p.ignore(a,b)if type(a)~=t or type(b)~=w then return false end
local c=r[b]local d=c and c[a]if not d then return false end;local e=q.off(a,d)c[a]=nil;if
next(c)==nil then r[b]=nil end;return e or false end
function p.listenOnce(a,b)if v(a)then return false,
y..tostring(a).."' is not available to user programs"end
q.once(a,b,"compat:event")return true end
function p.timer(a,b,c)local e,d=c or 1,nil
d=q.interval(a,function()e=e-1;if e<=0 then q.cancelTimer(d)end;if
b()==false then q.cancelTimer(d)end end,"compat:timer")return d end
function p.cancel(a)if
type(a)~="number"or not q.cancelOwn(a,"compat:")then return false end
for c,b in pairs(r)do for d,e in pairs(b)do
if e==a then b[d]=nil;if
next(b)==nil then r[c]=nil end;return true end end end;return true end
function p.push(a,...)
if v(a)or B(a)then return false,
y..tostring(a).."' cannot be pushed by user programs"end;q.push(a,...)return true end;function p.uptime()return u.uptime()end;return p