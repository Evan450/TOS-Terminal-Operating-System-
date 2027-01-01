local B,C="nothing was typed; nothing was changed.","status"
local t=require("foreman.words")
do local b,c=pcall(require,"term")
local d,a=pcall(function()
return b and(c.getViewport())end)if d and type(a)=="number"then
t.width=math.max(40,math.min(a>60 and a-4 or a-1,79))end end
local function r(a)local b=t.wrap({},"foreman: "..tostring(a),2)io.stderr:write(
table.concat(b,"\n").."\n")os.exit(1)end;local function u(a)for c,b in ipairs(a)do print(b)end end
local function q(a,...)local b;if
type(ipc)=="table"then
b=table.pack(ipc.call("foreman",a,...))end;if not b or
(b[1]==nil and b[2]=="not running")then
r("the Foreman is not running. Start it with: service start foreman")end;if not b[1]then
r(b[2])end;if b[2]==nil and b[3]~=nil then r(b[3])end;return
table.unpack(b,2,b.n)end;local y
local function w(a)y=y or q(C)local d,b=pcall(require,"compat.term")if
not d or type(b)~=
"table"or type(b.read)~="function"then return nil end;io.write(a..": ")local e,c=pcall(b.read,
nil,false,nil,"*")if
not e or type(c)~="string"then return nil end
return(c:gsub("[\r\n]+$",""))end
local function z(a,b)local c=w(a)if not c then r(B)end
if c==""then if b then return nil end;r(B)end;if w("Again, to be sure")~=c then
r("the two were not the same; nothing was changed.")end;return c end
local function x(a,b)local d,c={},{}
for e=b,#a do local f,g=a[e]:match("^([%a_][%w_]*)=(.*)$")if f then
d[f]=g else c[#c+1]=a[e]end end;return d,c end
local A={"foreman                    who is signed on","foreman sign-on [NAME]     begin a shift","foreman sign-off           end it","foreman report [12h]       what happened since your last shift","foreman orders             what can be started","foreman start ORDER [x=1]  start one","foreman jobs [ID]          how they are doing","foreman stop ID            stop one","foreman schedule ORDER every 30m [x=1]","foreman schedule ORDER at 06:00 [x=1]","foreman schedules          what is scheduled","foreman unschedule ID      take one off","foreman model              what it has learned","foreman train              learn from the past runs","foreman ask TEXT           talk to the cluster's model","foreman confirm|deny WORD  answer what it proposes","foreman code               change your access code","foreman log [N|NAME|2h]    what was done, by whom","foreman log check          was the log altered?","foreman people             who may sign on","As root:","foreman enroll NAME [role=watch|work|manage]","    [needs=code|tape|either|both]","    [card]                 theirs is in the drive","    [card=off]             theirs is lost","foreman remove NAME","foreman orders add FILE [NAME]","foreman orders remove NAME"}local p={...}local v=p[1]local s={}
function s.signon()local b=p[2]
if p[3]then
r(
"the code is asked for, never typed on the command line: what is typed there stays in the ".."history. If that was your code, change it with: foreman code")end;local a=w("Access code (Enter if you only use a card)")
if
not a then r("No code was typed, so nobody was signed on.")end;local c=q("signOn",b,a)u(t.signedOn(c))
u(t.report(q("report")))end;function s.signoff()
print(q("signOff").name.." signed off.")end
function s.code()
local a=w("The code you have now (Enter if you only use a card)")if not a then r(B)end;local b=z("New access code")
print("The code of "..
q("code",a,b).name.." was changed.")end
function s.people()u(t.people(q("people")))end
function s.enroll()local c=p[2]if not c then
r("usage: foreman enroll NAME [role=...] [needs=...] [card|card=off]")end;local a,d=x(p,3)local b=false
for g,f in ipairs(d)do
if f==
"card"then b=true else
r("'"..
(#f<6 and f or"that word")..
"' is not an option. A code is asked for, never typed here; ".."if that was one, use another.")end end
if a.card then if a.card~="off"or b then
r("card binds the card in the drive, card=off takes theirs off.")end;b="off"end
for f in pairs(a)do if f~="role"and f~="needs"and f~="card"then
r("there is no option "..f)end end
local e=z("Access code for "..c.." (Enter to leave it)",true)
u(t.enrolled(q("enroll",{name=c,role=a.role,needs=a.needs,code=e,card=b})))end;function s.remove()
if not p[2]then r("usage: foreman remove NAME")end
print(q("remove",p[2]).name.." is off the roster.")end
function s.log()local b=p[2]if b==
"check"then local a=q("logCheck")u(t.check(a))
if not a.ok then os.exit(1)end;return end
if b=="since"then b=p[3]end;local c={n=15}
if b then local a,d=b:match("^(%d+)([mhd])$")if a then c.ago,c.n=tonumber(a)*
({m=60,h=3600,d=86400})[d],100 elseif tonumber(b)then
c.n=tonumber(b)else c.who=b end end;u(t.log(q("log",c)))end
function s.orders()
if p[2]=="add"then local a=p[3]if not a then
r("usage: foreman orders add FILE [NAME]")end;local b,d=io.open(a,"r")if not b then
r("cannot read "..a..": "..
tostring(d))end;local e=b:read("*a")b:close()
local f=p[4]or
a:match("([^/]+)%.lua$")or a:match("([^/]+)$")local c=q("orderAdd",f,e)
print(("The order %s was %s."):format(c.name,c.new and
"added"or"changed"))elseif p[2]=="remove"then
print("The order "..
q("orderRemove",p[3]).name.." was removed.")else u(t.orders(q("orders")))end end
function s.start()if not p[2]then
r("usage: foreman start ORDER [name=value ...]")end;local b,a=x(p,3)
if a[1]then r("'"..
a[1].."': values are given as name=value")end;u(t.started(q("start",p[2],b)))end;function s.stop()if not p[2]then r("usage: foreman stop ID")end
local a=q("stop",p[2])
print(("Job %d was stopped."):format(a.id))end
function s.jobs()if p[2]then
u(t.results(q("job",p[2])))else u(t.jobs(q("jobs")))end end
function s.schedule()if not p[2]then return s.schedules()end;local b,c=x(p,3)
local a=q("schedule",p[2],table.concat(c," "),b)
u(t.wrap({},("Schedule %d: %s, %s. It runs under your name."):format(a.id,a.what,a.when),2))end
function s.schedules()u(t.schedules(q("schedules")))end
function s.unschedule()
if not p[2]then r("usage: foreman unschedule ID")end;local a=q("unschedule",p[2])
print(("Schedule %d was taken off."):format(a.id))end
function s.report()
local a,b=tostring(p[2]or""):match("^(%d+)([mhd])$")
if p[2]and not a then r("usage: foreman report [30m|12h|2d]")end
u(t.report(q("report",{ago=a and
tonumber(a)* ({m=60,h=3600,d=86400})[b]})))end
function s.ask()local a=table.concat(p," ",2)if a==""then
r("usage: foreman ask TEXT")end
print("Asking. A local model can take a minute or two.")u(t.answer(q("ask",a)))end;function s.confirm()if not p[2]then
r("usage: foreman confirm WORD (the one the proposal came with)")end
u(t.confirmed(q("confirm",p[2])))end;function s.deny()if not
p[2]then
r("usage: foreman deny WORD (the one the proposal came with)")end
u(t.confirmed(q("deny",p[2])))end;function s.model()
u(t.model(q("model")))end;function s.train()
print("Learning from the finished runs. This can take a minute.")
u(t.model(q("train",{here=p[2]=="here"})))end
local D={["sign-on"]="signon",["sign-off"]="signoff",login="signon",logout="signoff"}
if not v or v==C then u(t.status(q(C)))elseif v=="help"or v=="--help"or v==
"-h"then u(A)else local a=s[D[v]or v]if not a then
io.stderr:write(
"foreman: there is no '"..v.."'\n")u(A)os.exit(1)end;a()end