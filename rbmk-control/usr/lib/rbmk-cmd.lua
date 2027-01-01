
local I,J,K,L,M,N,E="    - "," failed (","SCRAM fired (","console.","setpoint","status","string"local w=require("rbmk.core")local v={}
local function B(...)for a=1,select("#",...)do
local c,b=pcall(require,(select(a,...)))if c and b then return b end end end;local x=B("component")local A=B("kernel.fs","filesystem")
local z="/etc/rbmk.cfg"
local function C(a)a=a or z;if not
(A and A.exists and A.exists(a)and A.readFile)then return{}end
local c=A.readFile(a)if type(c)~=E then return{},"it cannot be read"end
local d,f=load(c,"="..a,"t",{})if not d then return{},tostring(f)end;local e,b=pcall(d)if e and
type(b)=="table"then return b end;return{},
e and"it returns no table"or tostring(b)end;v.loadCfg=C
local function F(a)
if type(a.profile)=="table"then return a.profile end;return
w.PROFILES[a.profileName or"hbm-ntm"]or w.PROFILES["hbm-ntm"]end;v.activeProfile=F
local function G(a)local b={}if not(x and x.list)then return b end
local c={}for e,d in ipairs((a and a.componentTypes)or{})do
c[d:lower()]=true end
for e,d in x.list()do
local f=tostring(d):lower()local g=c[f]if not g then
g=
f:find("rbmk",1,true)or f:find("reactor",1,true)or f:find("nuclear",1,true)or
f:find("ntm",1,true)end;if g then
b[#b+1]={address=e,type=d,exact=c[f]==true}end end
table.sort(b,function(d,e)if d.exact~=e.exact then return d.exact end;return tostring(d.address)<
tostring(e.address)end)return b end;v.candidates=G
function v.console(a,b)local c=G(b)
local d=a.address~=nil and
tostring(a.address):lower()or""
if d~=""then
for g,f in ipairs(c)do if
tostring(f.address):lower():sub(1,#d)==d then return f end end;return nil,
"the console "..d.." that "..z.." names is not here"end;if#c==0 then return nil,"no console found"end;local e=0;for g,f in ipairs(c)do
if f.exact then e=e+1 end end;if e>0 then return c[1],nil,e end;for g,f in ipairs(c)do if
v.readable(f,b)then return f,nil,0 end end
return c[1],nil,0 end
function v.readable(a,b)return
(w.bindingUsable(w.bind(b,v.methodsOf(a.address)),false))end
local function D(a)local b={}
if x and x.methods then local d,c=pcall(x.methods,a)
if
d and type(c)=="table"then for e,f in pairs(c)do
if type(e)==E then b[#b+1]=e elseif type(f)==E then b[#b+1]=f end end end end
if#b==0 and x and x.proxy then local d,c=pcall(x.proxy,a)
if
d and type(c)=="table"then
for f,e in pairs(c)do
local g=type(e)=="table"and getmetatable(e)if
type(f)==E and(type(e)=="function"or
(type(g)=="table"and g.__call))then b[#b+1]=f end end end end;table.sort(b)return b end;v.methodsOf=D
function v.read(b,a)
if a and a.driver=="ntm-console"then
local d=b and b[a.columns]if not d then return w.normalize({}),{}end
local e,f=w.scanCore(function(g,h)return d(g,h)end)return w.normalize(e),f end;local c={}
if a.bulk then local e,d=pcall(b[a.bulk])if e and type(d)=="table"then for f,g in
pairs(d)do c[f]=g end end end
for d,e in pairs(a.bound or{})do if d~="scram"and b[e]then local g,f=pcall(b[e])if
g and f~=nil then c[d]=f end end end;return w.normalize(c)end
function v.readColumns(b,a,c)
if not(b and a and a.columns)then return{}end;local d=b[a.columns]if not d then return{}end;local f,e=pcall(d)if not f or
type(e)~="table"then return{}end
return w.normalizeColumns(e,c)end;local function H(a)
return(tostring(a):gsub("^[^\n]-:%d+: ",""))end
function v.setRods(c,b,a,d)
local g=b and(a=="all"and b.setAll or
a~="all"and b.setColor)local h=g and c and c[g]if not h then
return false,"the console has no method to set a rod level"end;local f,e;if a=="all"then f,e=pcall(h,d)else
f,e=pcall(h,a,d)end;if f and e==nil then return true end
return false,g..
(f and" refused ("..
tostring(e)or J..H(e))..")"end
function v.az5(a)local b=a and a.az5RedstoneSide;if b==nil then return nil end
local e=B("compat.sides","sides")local c=tonumber(b)or
(type(b)==E and e and e[b:lower()])
if type(c)~="number"or
c%1 ~=0 or c<0 or c>5 then return nil,
"az5RedstoneSide = "..
tostring(b)..
" in "..z.." is not a side (0 to 5, or a name such as \"back\")"end
local f=x and x.list and x.list("redstone")()local g,d=pcall(x.proxy,f or"")
if not
(f and g and d and d.setOutput)then return nil,"no redstone card or I/O block for the AZ-5 line"end;return math.floor(c),nil,d end
function v.scram(b,a,c)local f,d=false,{}
if a and a.bound and a.bound.scram and b then
local i=b[a.bound.scram]
if i then local k,j=pcall(i,true)
if k and(j==nil or j==true)then f=true;d[#d+1]=
L..a.bound.scram elseif k then
d[#d+1]=L..a.bound.scram.." refused ("..
tostring(j)..")"else
d[#d+1]=L..a.bound.scram..J..H(j)..")"end end end;local e,g,h=v.az5(c)
if e then local i,j=pcall(h.setOutput,e,15)if i then f=true;d[#d+1]=
"redstone side "..e else
d[#d+1]="redstone side "..e..J..H(j)..")"end elseif g then d[#d+1]=g end
if#d==0 then d[1]="no console method and no redstone AZ-5 line"end;return f,table.concat(d," + ")end
function v.scramNow()local b=C()local c=F(b)local a,d=v.console(b,c)local e,f;if a then
e,f=pcall(x.proxy,a.address)end
local g,h=v.scram(e and f or nil,a and w.bind(c,D(a.address)),b)
return g, (d and not g)and d.."; "..h or h end
function v.service()
local a=package and package.loaded and package.loaded["rbmk-controld"]
local b=type(a)=="table"and a.state and a.state()return type(b)=="table"and b or{}end
function v.scrammed(a)return
K..tostring(a.scramWhy).."); restart the service to clear it"end
local function y(a)return
string.format("%d%%",math.floor((tonumber(a)or 0)*100+0.5))end
local function O(a)local b=a.session
if type(b)~="table"then local c=B("kernel.users")
local d,e=pcall(function()return
c.currentSession()end)b=d and e or nil end
return
type(b)=="table"and(tonumber(b.tier)or 0)>=2,type(b)=="table"and b.user or nil end
local function P(b,a,c)local h,j,n,o,p=0xAAAAAA,0xFFAA00,0xFF0000,0x00FF00,0x00AAFF
local i=
package and package.loaded and package.loaded["reactor-guard"]
local q=type(i)=="table"and i.running and i.running()
local k=b[2]and tostring(b[2]):lower()or nil
if k=="on"or k=="off"then if not q then
a("reactor-guard is not running: there is nothing to switch.",j)return end;local g,r=O(c)if not g then
a("Switching the guard needs an admin. Anybody may run `rbmk scram`.",n)return end
i.setEnabled(k=="on",r)local d=i.status()
if k=="on"then
a("The operator agent may ask for rod levels again.",o)elseif d.setpoint then
a("Off, but the console would not take the rods back. Trying again every poll: see `log`.",n)else
a("The operator agent is off at this reactor"..
(d.last and d.last.why=="off"and
(
", and its rods are going in to "..y(d.last.level).." out.")or"."),o)end
if k=="off"then
a("It stays off, across a restart too, until `rbmk guard on`.",h)else
a("With ai_enabled = false in /etc/reactor-guard.cfg this lasts until the service is started again.",h)end;return elseif k and k~=N then
a("Usage: rbmk guard | rbmk guard on | rbmk guard off",h)return end
if not q then
a("Reactor guard: not running. Nothing that arrives over the network can move a rod.",p)local g,d=C("/etc/reactor-guard.cfg")
if d then
a("It cannot start, because /etc/reactor-guard.cfg is damaged:",j)a("  "..d,j)
a("Mend the file, then: service start reactor-guard",h)return end
a("It lets the cluster's operator agent ask for a rod level inside limits you write in",h)
a("/etc/reactor-guard.cfg. To use it, fill that in, then: service start reactor-guard",h)return end;local e,m=i.status(),i.detail()local function f(d,g,r)
a(string.format("  %-9s %s",d,g),r or 0xFFFFFF)end
a("Reactor guard: ".. (e.enabled and"on"or
"OFF (`rbmk guard on` to switch it on)"),
e.enabled and p or j)if not e.enabled then
f("why",e.off and(i.OFF[e.off]or e.off)or
"ai_enabled is false in /etc/reactor-guard.cfg",j)end
f("master",
tostring(m.master):sub(1,8).." may ask for "..w.rodsName(e.rods))if e.rods==nil then
a("            Every request is refused until you choose rods in /etc/reactor-guard.cfg.",j)end
f("levels",
y(e.level_min)..
" to "..y(e.level_max)..
" out (0% is fully in), up "..y(e.level_rate).." at most every "..
string.format("%gs",e.raise_interval))
f("deadman",string.format("%gs without the Master: rods in to %s",e.setpoint_ttl,y(e.safe_level)))if e.rods_now then
f("rods","now "..y(e.rods_now).." out")end
if not e.controller then
f("state","the controller is not running: every request is refused",j)elseif e.scram~="none"then
f("state",
e.scram=="done"and"scrammed: nothing is accepted until you restart rbmk-controld"or"a SCRAM is being tried on every poll",n)end;local l=e.setpoint
if not l then f(M,"none",h)elseif l.ending then
f(M,y(l.level)..
" out, and the console will not take the rods back",n)else
f(M,string.format("%s out, asked for by %s",y(l.level),l.by or"the agent"))
f("",string.format("goes back in %ds unless renewed, and in %ds however often it is",l.reverts_in,l.hold_in))end;if e.last then
f("last",string.format("%s out ended %ds ago: %s",y(e.last.from),e.last.ago,i.WHY[e.last.why]or
e.last.why),h)end
for d=#m.refusals,1,
-1 do local g=m.refusals[d]
f(d==#m.refusals and"refused"or"",string.format("%s, %ds ago: %s",
g.requested and y(g.requested)or"?",g.ago,tostring(g.detail or g.why)),h)end;for g,d in ipairs(m.notes)do f("config",d,j)end end
function v.run(c,a,b)a=a or print;c=c or{}b=b or{}
local d=(c[1]or N):lower()local e,l=C()local j=F(e)
if l and(d==N or d=="limits"or d=="survey"or
d=="scram")then
a(z..
" is damaged, so your limits and AZ-5 line are NOT in force:",0xFF0000)a("  "..l,0xFF0000)end
if d=="skala"or d=="panel"then if not b.display then
a("The panel needs a screen; run `rbmk skala` from the shell.",0xFF6600)return end
local T,Q=pcall(require,"rbmk-skala")if not T or type(Q)~="table"or not Q.run then
a(
"The panel renderer is missing: "..tostring(Q),0xFF0000)return end
local R,S="auto",false
for U=2,#c do local V=tostring(c[U]):lower()if
V=="--wall"or V=="wall"then S=true elseif V=="--net"or V=="net"then R="net"elseif V=="--local"or V=="local"then
R="local"end end
Q.run({display=b.display,event=b.event,cfg=e,mode=R,wallMode=S,o=a})return end
if d=="wall"then local S,R=pcall(require,"rbmk.wall")
local T,U=pcall(require,"rbmk.skala")if not(S and T)then
a("The panel libraries are missing.",0xFF0000)return end;local Q=1;if b.screen and b.screen.list then Q=#
b.screen.list()end
local V=R.plan(Q,e.wall,function(W)
return U.param(W)~=nil end)
a("Display wall on this machine ("..Q..
" screen".. (Q==1 and""or"s").."):",0x00AAFF)
for X,W in ipairs(V)do local Y=R.page(W.page)
a(string.format("  seat %d  %-9s %s%s%s",W.seat,Y and Y.label or W.page,(
W.page=="map"or W.page=="trend")and
("["..W.param.."] ")or"",
W.pinned and"pinned "or"",W.rejected and"(config rejected -- using the default)"or""),
W.rejected and 0xFFAA00 or 0xFFFFFF)end;a("")
a("Run `rbmk skala --wall` to drive them all; plain `rbmk skala`",0xAAAAAA)
a("uses only the seat you are sitting at, so other operators keep",0xAAAAAA)
a("their screens. Set `wall = { [2] = { page = \"trend\" } }` in",0xAAAAAA)
a(z.." to change the assignment.",0xAAAAAA)a("")
a("Satellites are NOT listed: displays never register with the",0xAAAAAA)
a("controller. Each one picks its own page from its own config,",0xAAAAAA)
a("so no display can ask the machine that owns SCRAM for anything.",0xAAAAAA)return end;if d=="guard"then return P(c,a,b)end
if d=="survey"then local Q,R=v.az5(e)
a("RBMK component survey",0x00AAFF)a("")local S=G(j)
if#S==0 then
a("No candidate components found.",0xFF6600)
a("Looked for the profile's types plus anything matching",0xAAAAAA)
a("rbmk / reactor / nuclear / ntm. Is the console adapter linked?",0xAAAAAA)return end
for U,T in ipairs(S)do
a(string.format("%s  %s",tostring(T.address):sub(1,8),tostring(T.type)),0xFFFFFF)local X=D(T.address)
if#X==0 then
a("    (no methods visible)",0xAAAAAA)else local Q="    "for U,_ in ipairs(X)do
if#Q+#_+2 >76 then a(Q,0xAAAAAA)Q="    "end;Q=Q.._.."  "end;if#Q>4 then
a(Q,0xAAAAAA)end end;local V=w.bind(j,X)local W={}
for _,aa in pairs(V.bound)do W[#W+1]=_.."="..aa end;table.sort(W)
a("    bound:   "..
(#W>0 and table.concat(W,"  ")or"(nothing)"),#W>0 and 0x00FF00 or 0xFF6600)if#V.missing>0 then
a("    missing: "..table.concat(V.missing,"  "),0xFFAA00)end;if V.bulk then
a("    bulk:    "..V.bulk,0x00FF00)end
if V.columns then
a("    columns: "..
V.columns.."  (SKALA core map available)",0x00FF00)else
a("    columns: (none) -- the panel will show reactor-wide",0xAAAAAA)
a("             readings only, no per-channel core map",0xAAAAAA)end
if V.driver and V.columns then local aa,_=pcall(x.proxy,T.address)
if aa and _ then local ah=V.pos and
_[V.pos]local ai,ac=false,nil;if ah then ai,ac=pcall(ah)end
if ai and
type(ac)=="table"then
a(string.format("    core:    linked, centre %s, %s, %s",tostring(ac.rbmkCenterX),tostring(ac.rbmkCenterY),tostring(ac.rbmkCenterZ)),0x00FF00)else
a("    core:    NOT LINKED -- the console reports no reactor",0xFF6600)end;local ab,ad=v.read(_,V)local ae,af={},{}for U,aj in ipairs(ad or{})do local ak=aj.kind or"?"if not
ae[ak]then af[#af+1]=ak end
ae[ak]=(ae[ak]or 0)+1 end
table.sort(af)local ag={}
for U,aj in ipairs(af)do ag[#ag+1]=ae[aj].." "..aj end
a(string.format("    scan:    %d channel%s%s",# (ad or{}),# (ad or{})==1 and""or
"s",#ag>0 and
(" ("..table.concat(ag,", ")..")")or""),
# (ad or{})>0 and 0xFFFFFF or 0xFF6600)
if ab.temp then
a(string.format("    hottest: hull %.0f C%s",ab.temp,ab.melt and
string.format(", fuel at %.0f%% of melting point",ab.melt)or""),0xAAAAAA)end;if ab.unread and ab.unread>0 then
a("    unread:  "..
ab.unread.." channel(s) raised an error",0xFFAA00)end end end;local Y,Z=w.bindingUsable(V,Q~=nil)
a("    usable:  ".. (Y and"YES"or
("NO — "..tostring(Z))),
Y and 0x00FF00 or 0xFF0000)a("")end;if R then a("AZ-5 line: NOT WORKING. "..R,0xFF0000)
a("")end
a("Default profile is hbm-ntm (the mod's real rbmk_console API). A console",0xAAAAAA)
a("with per-reading getters instead: profileName = \"hbm-generic\", or add",0xAAAAAA)
a("profile = { temp = { \"theRealName\" }, ... } to "..z.." and re-run.",0xAAAAAA)return end
if d=="limits"then local S=w.mergeLimits(e.limits)
a("Active safety limits:",0x00AAFF)local Q={}for U in pairs(S)do Q[#Q+1]=U end;table.sort(Q)for V,U in ipairs(Q)do
a(string.format("  %-12s %s",U,tostring(S[U])),0xFFFFFF)end;local T,R=v.az5(e)
a("AZ-5 redstone line: "..
(T and
"side "..T or R and"NOT WORKING. "..R or"none"),R and 0xFF0000 or 0xFFFFFF)
a("Edit "..z.." (admin) to change them.",0xAAAAAA)return end
if d=="scram"then
local Q=package and package.loaded and package.loaded["rbmk-controld"]
if
type(Q)=="table"and Q.requestScram and Q.running()then local S,R=Q.requestScram("somebody ran `rbmk scram`")
if S then a(K..
tostring(R)..")",0xFF0000)
a("Latched: restart the service to clear it.",0xAAAAAA)else
a("SCRAM FAILED: nothing has been shut down. Trying again every poll.",0xFF0000)a("  "..tostring(R),0xFF0000)end;return end end
if d=="scram"then local R,Q=v.scramNow()
if R then a(K..Q..")",0xFF0000)else
a("SCRAM FAILED: nothing has been shut down.",0xFF0000)a("  "..Q,0xFF0000)end;return end;local h,p=v.console(e,j)if not h then
a("No RBMK console: "..p..". Run `rbmk survey`.",0xFF6600)return end
local q=w.bind(j,D(h.address))local r,m=pcall(x.proxy,h.address)if not r or not m then
a("Cannot open the console proxy.",0xFF0000)return end;local f=v.read(m,q)
local s=w.mergeLimits(e.limits)local k,t=w.evaluate(f,s,0)
a("RBMK "..tostring(h.type).."  "..
tostring(h.address):sub(1,8),0x00AAFF)
local function g(Q,R,S)if R==nil then
a(string.format("  %-10s (not reported)",Q),0xAAAAAA)else
a(string.format("  %-10s %s%s",Q,tostring(R),S or""),0xFFFFFF)end end;g("core",f.temp," C")
g("melt",f.melt and string.format("%.0f",f.melt)," % of fuel melting point")g("flux",f.flux)g("rods",f.rodDepth)
g("steam",f.steam)g("water",f.water," %")g("fuel",f.fuel)
local n=
(k=="scram")and 0xFF0000 or(k=="warn")and 0xFFAA00 or 0x00FF00;a("  state      "..k:upper(),n)for R,Q in ipairs(t)do
a(I..Q,n)end;local i=v.service()
if not i.running then
a("  service    not running: nothing shuts this reactor down by itself",0xFFAA00)elseif i.scramFailed then
a("  service    SCRAM FAILED, trying again every poll",0xFF0000)
a(I..tostring(i.scramError),0xFF0000)elseif i.scrammed then
a("  service    SCRAM fired; restart the service to clear it",0xFF0000)a(I..tostring(i.scramWhy),0xFF0000)else
a("  service    supervising",0x00FF00)end;local u,o=v.az5(e)if o then
a("  AZ-5 line  NOT WORKING: "..o,0xFF0000)end end;return v