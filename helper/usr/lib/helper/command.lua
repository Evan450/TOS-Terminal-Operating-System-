local h="helper"
local i={"helper.command","helper.book","helper.model"}
local j={{h,"the list for this moment"},{"helper 2","run the second line of it"},{"helper add 2","make a tile of it on the Desktop"},{"helper no 2","not now: it goes down for a day or two"},{"helper never 2","never offer it (or give the line itself)"},{"helper again","what is never offered; with its number, offer it again"},{"helper why 2","what put it there"},{"helper forget 2","forget that line; without a number, everything"},{"helper score","how often it would have been right"},{"helper on | off","remember the lines you run, or stop"}}
local g={"HELPER keeps a list of the lines you run and offers the one that fits:","the hour, the folder, the screen, and what you did just before all count.","It learns from what you pick. What it knows is in ~/.helper.log, on this","disk: root can read it too. A line that could hold a password is left","out, and so is anything that deletes or switches off."}
local k={clock="the hour",daytime="the world's time of day",after="what you did before",folder="the folder",spot="the place",start="the start of a session",recent="used lately",often="used often",picked="picked before",refused="turned down"}
local function l(b,d,a,c)local e,p=b.T,require(h)local f=d[1]local m=b._helper or{}
if f=="help"then for t,s in ipairs(g)do
a(s,e.fg)end;for t,s in ipairs(j)do
a(("  %-20s %s"):format(s[1],s[2]),e.dim)end;return end
if f=="on"or f=="off"then local s,t=c.switch(b,f=="on")
if not s then a("Not saved: "..
tostring(t),e.error)elseif f=="off"then
a("HELPER is off. What it knows is kept; `helper forget` deletes it.",e.highlight)elseif not p.clock()then
a("This machine cannot tell the real time (no /tmp), so HELPER has nothing to go by.",e.warning)else
a("HELPER is on. Run things as you always do, and ask `helper` now and then.",e.highlight)end;return end;if not f and not b.isCLI and not b.unattended then
require("helperapp").open(b)return end;if not b.habit then for t,s in ipairs(g)do
a(s,e.fg)end
a("It is off. To switch it on:  helper on",e.highlight)return end
local function n(s)
local t=tonumber(d[s])if not t then return nil end
if not m.rows then m.rows=c.offer(b,9)end;if not m.rows[t]then
a("There is no line "..d[s].." on the list.",e.error)end;return m.rows[t],t end;local function q(s)
a(s.show.." is there because "..s.why..". It goes by itself.",e.dim)end
local function o(s)if tonumber(d[s])then local v=n(s)if v and
not v.stat and f~="add"then q(v)return nil end;return
v and v.line end
local t=require("shell.panels.helpers").lineArg(b,d,s)local u=c.known(b,t)or f=="add"and t or
f=="never"and p.whole(b,t,b.cwd)
if not u then a(
"It does not know that line: "..t,e.error)end;return u end
local function r(s,t,u)if s then a(u,e.highlight)else
a("Not saved: "..tostring(t),e.error)end end
if not f or f=="list"then local t,w,w,v=c.offer(b,9)if#t==0 then
a(v==0 and
"Nothing yet: it has not seen you run anything."or"Nothing fits.",e.dim)return end
local s,u=0,require("shell.panels.textcol")
for w,x in ipairs(t)do s=math.max(s,u.cells(x.show))end
s=math.min(s,math.max(20,(b.W or 80)-32))
for y,x in ipairs(t)do local z=
u.cells(x.show)>s and u.slice(x.show,1,s-1).."~"or x.show;z=z.. (" "):rep(
s-u.cells(z))
a((" %d  %s  %s"):format(y,z,x.why),e.fg)
x.stat=x.stat and{f=x.stat.f,n=x.stat.n,line=x.line}end;m.rows=t
a("`helper 1` runs the first.  `helper no 1`: not now.  `helper help`: more",e.dim)elseif tonumber(f)then local t,u=n(1)if not t then return end;if b.unattended then
a("Nobody is there to run it: watch the command itself.",e.error)return end
local s=c.picked(b,m.rows,u)
if s=="why"and m.failed then b.lastFailure=m.failed.what end;m.rows=nil
if b._plainPath then a("> "..s,e.dim)b._runNext=s;return end;m.picked,m.whole=nil,nil
for w,v in ipairs(b.execLine(s))do a(v[1],v[2])end elseif f=="add"then
if not d[2]then a("Usage: helper add 2",e.dim)return end;local s=o(2)if not s then return end;local t,u=c.shortcut(b,s)
if t then
a(t.." is on the Desktop.",e.highlight)else a("Not done: "..tostring(u),e.error)end elseif f=="no"then local s,t=n(2)
if not d[2]then a("Usage: helper no 2",e.dim)end;if not s then return end;if not s.stat then q(s)return end
c.notNow(b,m.rows,t)m.rows=nil
a("Not now, then: "..s.show,e.highlight)elseif f=="never"or f=="again"then if f=="never"and not d[2]then
a("Usage: helper never 2, or the line itself",e.dim)return end;local s
if f=="never"then s=o(2)else local v={}for x in
pairs(c.settings(b).never)do v[#v+1]=x end;table.sort(v)
if not d[2]then for x,y in ipairs(v)do
a((" %d  %s"):format(x,y),e.fg)end
a(
#v>0 and"Never offered. `helper again 1` undoes the first."or"Nothing is held back.",e.dim)return end
local w=require("shell.panels.helpers").lineArg(b,d,2)s=v[tonumber(w)]for y,x in ipairs(v)do
if x==w or c.here(b,x)==w then s=x end end;if not s then
a("That is not held back: "..
w..". `helper again` lists what is.",e.error)end end;if not s then return end;local t,u=c.never(b,s,f=="never")m.rows=nil
r(t,u,f==
"never"and"Never again: "..s or"It may come up again: "..s)elseif f=="why"then local s=n(2)
if not d[2]then a("Usage: helper why 2",e.dim)end;if not s then return end;if not s.stat then
a(s.show..": "..s.why..".",e.fg)return end
local u,v=require("helper.model"),c.settings(b)local t={}
for x,w in ipairs(u.FEATURES)do local y=s.stat.f[x]*
(v.weights[w]or u.START[w])if math.abs(y)>=0.05 then
t[#t+1]={k[w],y}end end
table.sort(t,function(w,x)return w[2]>x[2]end)a(s.show..": "..s.why..".",e.title)for x,w in
ipairs(t)do
a(("  %+5.1f  %s"):format(w[2],w[1]),e.fg)end elseif f=="forget"then local s
if d[2]then s=o(2)if not s then return end elseif not
(
b.ask and b.ask("Forget everything HELPER knows about you, and switch it off?"))then
a(b.ask and"Kept."or
"Add a line to forget, or run this at a keyboard to forget everything.",e.dim)return end;local t,u=c.forget(b,s)m.rows=nil
if not t then
a("Not done: "..tostring(u),e.error)elseif s then
a(("Forgotten: %s (%d time%s)"):format(s,t,t==1 and""or"s"),e.highlight)else a("Forgotten, and off.",e.highlight)end elseif f=="score"then local s=c.score(b)if s.n<20 then
a(("Too early to tell: %d lines you had run before, 20 are needed."):format(s.n),e.dim)return end
local function t(u,v)return math.floor(
100*s[u][v]/s.n+0.5)end
a(("Each of %d lines, guessed from what came before it:"):format(s.n),e.title)
a("                       first   first three",e.dim)
for v,u in
ipairs({{h,"HELPER"},{"often","the most used"},{"recent","the last used"}})do
a(("  %-18s %5d%%  %8d%%"):format(u[2],t(u[1],1),t(u[1],2)),e.fg)end else
a("No such part: helper "..f..". `helper help` lists them.",e.error)end end
return
function(a,b,c,d)local e=require("helper.book")a.ask=d;local f,m=pcall(l,a,b,c,e)
a.ask=nil;for o,n in ipairs(i)do package.loaded[n]=nil end;if not f then
error(m,0)end end