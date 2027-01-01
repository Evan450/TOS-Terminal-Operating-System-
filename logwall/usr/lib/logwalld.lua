local S,Y,U="logwall","logwalld","string"local Z=require("computer")local E={}
E.SVC=S;E.CFG_PATH="/etc/logwall.cfg"local O=S;E.KEEP=200;E.MAX_TEXT=240;E.BATCH=10
E.SEND_EVERY=5;E.HOLD=40;E.PER_MINUTE=60;E.MESH_ROOM=8;E.MAX_WALLS=4
local _={logwall=true,mesh=true,net=true,notifyd=true}local J={info=1,warn=2,error=3,fatal=4}
E.DEFAULTS={min="warn",notices=true,skip={},admin_sources=false,accept="trusted",forward_to={}}local F={}local G;local L=false;local T,Q;local H,K={},0;local I,M={},0;local R={}local P;local function V(b,c)
return
type(b)==U and#b<=36 and#b>= (c and 8 or 36)and
b:match("^[%x%-]+$")~=nil end
local function W(a,b)if#a<=b then return a end;local c=b-
3;while
c>0 and(a:byte(c+1)or 0)&0xC0 ==0x80 do c=c-1 end;return a:sub(1,c).."..."end
function E.clean(a,b)a=tostring(a)a=W(a,4*E.MAX_TEXT)
a=a:gsub("%c"," ")
if not utf8.len(a)then a=a:gsub("[\128-\255]","?")end
a=a:gsub("\226\128[\139-\143\168-\174]",""):gsub("\226\129[\160-\175]",""):gsub("\239\187\191","")
return W((a:gsub("%s+"," "):gsub("^ ",""):gsub(" $","")),
b or E.MAX_TEXT)end;local function aa()local b,a=pcall(os.date,"%H:%M")return
b and type(a)==U and a or"--:--"end
function E.add(a,b,c,d)K=K+1
H[#
H+1]={seq=K,at=aa(),level=a,source=E.clean(b,24),text=E.clean(c),from=d}if#H>E.KEEP then table.remove(H,1)end;return K end
function E.since(b,a)
b,a=tonumber(b)or 0,math.min(math.tointeger(tonumber(a)or 0)or 60,60)if a<1 then a=60 end;local c={}for d=#H,1,-1 do if H[d].seq<=b or#c>=a then break end
table.insert(c,1,H[d])end;return
{lines=c,seq=K,first=H[1]and H[1].seq or K+1}end
local function ab(a)if G.skipSet[a.source]then return false end;if not G.admin_sources and
F.log.adminOnly(a.source)then return false end;if G.notices and
a.source=="notify"then return true end;return
a.level>=G.minLevel end
local function ac(a)if not ab(a)then return end;E.add(a.level,a.source,a.msg)if
#G.forward_to==0 or _[a.source]then return end
I[#I+1]={l=a.level,s=E.clean(a.source,24),t=E.clean(a.msg)}if#I>E.HOLD then table.remove(I,1)M=M+1 end end
local function ad(b)if#b==36 then return b end
local a=F.net.getTrust and F.net.getTrust()local c
for e,d in ipairs(a and a.listPeers()or{})do
if
d.address:sub(1,#b)==b and d.level>=a.LEVEL.TRUSTED then if c then return nil,
"more than one trusted peer starts with that"end;c=d.address end end;return c,"no trusted peer starts with that"end
function E.flush()if#I==0 or#G.forward_to==0 then return 0 end
local c=F.net;if c.meshPending()>=E.MESH_ROOM then
P="waiting: earlier messages are still undelivered"return 0 end
local b=math.min(#I,E.BATCH)local d={}for e=1,b do d[e]=I[e]end;local a=0
for f,e in ipairs(G.forward_to)do local g,h=ad(e)local i;if g then
i,h=c.meshSend({svc=E.SVC,to=g,payload={v=1,lines=d,lost=
M>0 and M or nil}})end;if i then a=a+1 else P=e:sub(1,8)..
": "..tostring(h)end end;if a==0 then return 0 end;if a==#G.forward_to then P=nil end;M=0;for e=1,b do
table.remove(I,1)end;return b end
local function ae(a)if G.accept=="none"then return false end
local b=F.net.getTrust and F.net.getTrust()if not
(b and b.LEVEL and b.getLevel(a)>=b.LEVEL.TRUSTED)then return false end;if
type(G.accept)~="table"then return true end;for d,c in ipairs(G.accept)do if
a:sub(1,#c)==c then return true end end;return false end
local function af(a)local b=F.net.getTrust and F.net.getTrust()local c=
b and b.getPeer and b.getPeer(a)local d=c and c.hostname and
E.clean(c.hostname,12)or""if
d==""or d=="tos"then return a:sub(1,8)end;return
d.."~"..a:sub(1,4)end
function E.onMesh(a)
if type(a)~="table"or not V(a.from)then return false end
if not a.sealed or type(a.payload)~="table"then return false end;if not ae(a.from)then return false end;local e=a.payload.lines;if type(e)~=
"table"then return false end;local f,c=Z.uptime(),af(a.from)
local b=R[a.from]
if not b or f-b.since>=60 then if b and b.dropped>0 then
E.add(J.warn,S,b.dropped..
" lines not shown: more than "..E.PER_MINUTE.." in a minute",c)end
b={since=f,shown=0,dropped=0}R[a.from]=b end
local d=math.tointeger(tonumber(a.payload.lost))if d and d>0 and b.shown<E.PER_MINUTE then b.shown=b.shown+1
E.add(J.warn,S,
math.min(d,999999).." earlier lines were never sent",c)end
for g=1,E.BATCH do
local h=e[g]if type(h)~="table"then break end
if b.shown>=E.PER_MINUTE then
b.dropped=b.dropped+1 elseif type(h.t)==U then
local i=math.tointeger(tonumber(h.l))or J.info;b.shown=b.shown+1
E.add(math.max(J.info,math.min(J.fatal,i)),tostring(
h.s or"?"),h.t,c)end end;return true end
function E.status()local a=0;for b in pairs(R)do a=a+1 end
return
{running=L,lines=#H,seq=K,peers=a,min=G and G.min,accept=G and(
type(G.accept)=="table"and(#G.accept.." named machines")or
G.accept),walls=
G and#G.forward_to or 0,waiting=#I,problem=P}end
local function ag(d,c,e,f)if type(d.user)~=U then return nil,"log in first"end;if
c=="since"then return E.since(e,f)end
if c=="status"then return E.status()end;return nil,"no such request"end
local function X(a)local b,c={},{}
for e,d in ipairs(type(a)=="table"and a or{})do if
V(d,true)and not c[d]then b[#b+1]=d;c[d]=true end end;return b end
function E.loadConfig(a)local b={}for e,f in pairs(E.DEFAULTS)do b[e]=f end
a=a or E.CFG_PATH;local c=F.fs
if c and c.exists and c.exists(a)then
local f,e=pcall(F.serialize.decode,
c.readFile(a)or"",{maxBytes=8192})
if f and type(e)=="table"then for g in pairs(E.DEFAULTS)do
if e[g]~=nil then b[g]=e[g]end end else
F.log.error(O,a.." does not load: showing this machine's warnings only")b.accept,b.forward_to="none",{}end end;b.min=J[b.min]and b.min or"warn"
b.minLevel=J[b.min]b.skipSet={}
for f,e in
ipairs(type(b.skip)=="table"and b.skip or{})do b.skipSet[tostring(e)]=true end
b.notices,b.admin_sources=b.notices==true,b.admin_sources==true
local d=type(b.forward_to)=="table"and#b.forward_to or 0;b.forward_to=X(b.forward_to)
if#b.forward_to<d then
F.log.warn(O,"forward_to: "..
(d-#
b.forward_to).." entr"..
(d-#b.forward_to==1 and"y is"or
"ies are").." not an address (8 characters of it at least) and left out")end
if#b.forward_to>E.MAX_WALLS then
F.log.warn(O,"forward_to: only the first "..
E.MAX_WALLS.." walls are fed")
for e=#b.forward_to,E.MAX_WALLS+1,-1 do b.forward_to[e]=nil end end;if type(b.accept)=="table"then b.accept=X(b.accept)elseif b.accept~="trusted"then
b.accept="none"end;G=b;return b end
local function N(a)local b,c=pcall(require,a)return b and c or nil end
function E.start(a)if L then return true end;a=a or{}
F={log=a.log or N("kernel.log"),fs=a.fs or
N("kernel.fs"),serialize=a.serialize or N("kernel.serialize"),net=a.net or N("kernel.net"),event=
a.event or N("kernel.event"),ipc=a.ipc or N("kernel.ipc")}
if
not(F.log and F.log.tap and F.log.adminOnly)then return false,"this TOS has no log.tap; update TOS first"end;if not(F.ipc and F.ipc.register)then
return false,"this TOS has no ipc; update TOS first"end;H,I,M,R,P={},{},0,{},nil
E.loadConfig(a.config_path)local c,d=F.ipc.register(E.SVC,ag,Y)if not c then return false,d end
local b=
F.net and F.net.meshAvailable and F.net.meshAvailable()
if b and G.accept~="none"then F.net.meshOn(E.SVC,E.onMesh)end
if#G.forward_to>0 then
if b then
Q=F.event.interval(E.SEND_EVERY,function()pcall(E.flush)end,Y)else
F.log.warn(O,"forward_to is set and there is no network: nothing is sent")G.forward_to={}end end;T=F.log.tap(ac)L=true
E.add(J.info,S,"listening: this machine's log at "..
G.min.." and up"..
((b and
G.accept~="none")and", and other machines' lines"or""))F.log.info(O,"started")return true end
function E.stop()if not L then return true end;F.log.untap(T)if Q then
pcall(F.event.cancelTimer,Q)end;if F.net and F.net.meshOff then
pcall(F.net.meshOff,E.SVC)end;F.ipc.unregister(E.SVC,Y)
T,Q,L=nil,nil,false;return true end;function E.running()return L end;return E