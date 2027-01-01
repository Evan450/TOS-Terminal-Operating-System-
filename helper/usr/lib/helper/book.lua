local k=require("computer")local i=require("helper")
local j=require("helper.model")local h={}local function m()return{weights={},never={},upto=0}end
function h.settings(a)
local c=m()local d=a.F.readFile(i.home(a)..i.CFG)
local b=
type(d)=="string"and#d<16384 and
require("kernel.serialize").decode(d)or nil;if type(b)~="table"then return c end
if type(b.weights)=="table"then for e,f in
pairs(j.START)do local g=b.weights[e]
if type(g)=="number"and g==g then c.weights[e]=math.max(f-4,math.min(
f+4,g))end end end
if type(b.never)=="table"then local e=0;for f in pairs(b.never)do
if
type(f)=="string"and#f<=400 and e<100 then c.never[f],e=true,e+1 end end end
if type(b.upto)=="number"and b.upto==b.upto then c.upto=b.upto end;return c end
function h.save(b,a)return
b.F.writeFileAtomic(i.home(b)..i.CFG,require("kernel.serialize").encode({weights=a.weights,never=a.never,upto=a.upto}))end
function h.switch(a,b)local e=i.home(a)local d,c=e..i.OFF,e..i.LOG
if not b then d,c=c,d;if a.F.exists(d)and
a.F.exists(c)then a.F.remove(c)end end
if not a.F.exists(c)then local f,g;if a.F.exists(d)then f,g=a.F.rename(d,c)else
f,g=a.F.writeFile(c,"")end;if not f then return false,g end end;if b then i.watch(a)else i.unwatch(a)end;return true end
local function l()local b,a=pcall(require,"kernel.process")if b and a.yieldCooperative then
a.yieldCooperative()end end
function h.load(a)local d=160*1024
local e=require("kernel.hal").freeMemory(d)>=d;local b,c=j.new(),{}
i.each(a,e and i.MOST or 8*1024,function(f)
if
b.n<j.KEEP*2 and j.read(b,f)then local g=b.n;for p,o in ipairs({b.line,b.folder,b.spot})do local q=o[g]
c[q]=c[q]or q;o[g]=c[q]end end end)return b end
function h.zone()local a=_G._TOS
local b=a and a.getConfig and a.getConfig()return
tonumber(b and b.get and b.get("timezone"))or 0 end
function h.now(a)local c,d=i.clock()local b=a._helper or{}
local e=b.prev and
k.uptime()-b.at<1200 and b.prev or nil;return
{t=c or 0,g=d or 0,tz=h.zone(),folder=a.cwd,spot=i.spot(a),prev=e,start=b.prev==nil},c~=nil end
function h.here(b,a)local c,d=a:match('^cd "([^"]+)" && (.+)$')if not c then
c,d=a:match("^cd (%S+) && (.+)$")end
if c and
require("shell.panels.helpers").resolvePath(b,c)==b.cwd then return d end;return a end
local n={clock="around this time",daytime="at this time of the world's day",folder="in this folder",spot="at this place",start="first thing",recent="lately",often="often",picked="you picked it here"}
function h.why(b,a,c)
if a.reason=="after"then local d=h.here(b,c.prev or"")
local e=require("shell.panels.textcol")return"after "..
(e.cells(d)>18 and e.slice(d,1,17).."~"or d)end
if a.reason=="often"and a.stat.n<1.5 then return"once before"end;return n[a.reason]or a.reason end
function h.offer(a,b)local c,d=h.settings(a),h.load(a)local o,q=h.now(a)
if d.n>0 and q then
local t=d.n+1
while t>1 and d.t[t-1]>c.upto and d.n-t<24 do t=t-1 end
if t<=d.n then j.catchUp(d,c.weights,t,o.tz,l)local u=c.weights
c=h.settings(a)c.weights,c.upto=u,d.t[d.n]h.save(a,c)end end
local g,r=j.look(d,o),require("shell.panels.helpers").resolvePath
for t=#g,1,-1 do local u=g[t].line:match('^cd "([^"]+)"$')or
g[t].line:match("^cd (%S+)$")if u and r(a,u)==
a.cwd then table.remove(g,t)end end;local e,s=j.rank(g,c.weights,c.never)local f={}
local p=a._helper and a._helper.failed
if p and k.uptime()-p.at<300 then
local t=p.line:match("^%S+")f[1]={line="why",show="why",why=t.." just failed"}if
require("shell.panels.commands").entry(t)then
f[2]={line="man "..t,show="man "..t,why="how it is used"}end end
for t=1,math.min(b-#f,#e)do
local u={line=e[t].line,show=h.here(a,e[t].line),stat=e[t],reason=j.reason(e,t,s)}u.why=h.why(a,u,o)f[#f+1]=u end;return f,c,o,d.n,e end
function h.picked(a,b,c)local d=b[c]local e=a._helper
if not(d.stat and e)then return d.show end;local f=h.here(a,d.line)local g=h.settings(a)for o=1,math.min(#b,c+1)do
if o~=c and
b[o].stat then j.prefer(g.weights,d.stat,b[o].stat,1)end end;h.save(a,g)
e.picked,e.whole=f,d.line;return f end
function h.known(b,a)local c,d,e=h.load(b),nil,nil;for f=1,c.n do local g=c.line[f]if g==a then return a end;if
h.here(b,g)==a then d=g end
if g:match("^cd .- && (.+)$")==a then e=g end end
return d or e end
function h.notNow(c,a,b)local d=a[b]if not d.stat then return end;local e=h.settings(c)if a[b+1]and
a[b+1].stat then
j.prefer(e.weights,a[b+1].stat,d.stat,0.5)h.save(c,e)end;return
i.note(c,d.line,"n")end;function h.never(a,b,c)local d=h.settings(a)d.never[b]=c and true or nil;return
h.save(a,d)end
function h.shortcut(a,b)
local e,c=pcall(require,"shell.panels.deskmodel")if not e then return nil,"this system has no Desktop"end
local d,f=c.change(a,function(g)
return c.add(g,c.nameFor(
b:match("^cd .- && (.+)$")or b),nil,b)end)if not d then return nil,f end
for o,g in ipairs(a.tabs or{})do
if g.type=="desktop"then
require("shell.panels.desktop").refresh(a,g)elseif g.type=="shell"and g.view=="tiles"then
require("shell.panels.home").refresh(a,g)end end;return d.name end
function h.forget(a,b)local c=i.home(a)
if b then local d=0;local e=j.new()
local f,g=i.rewrite(a,i.MOST*2,function(o)local p=e.n
if j.read(e,o)and e.line[
p+1]==b then d=d+1;return false end;return true end)if not f then return nil,g end;return d end
for e,d in ipairs({i.LOG,i.OFF,i.CFG})do if a.F.exists(c..d)then
local f,g=a.F.remove(c..d)if f==false then return nil,g end end end;i.unwatch(a)
a._helper.prev,a._helper.failed,a._helper=nil,nil,nil;return true end
function h.score(a)local b=h.load(a)return j.trial(b,h.zone(),l),b.n end;return h