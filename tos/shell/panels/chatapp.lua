local G,y="No such group: @","shell.keys"local u=require("computer")
local A=require("shell.panels.ui")local x=require("shell.panels.tabs")
local t=require("shell.chat")local B=require("shell.panels.helpers")
local v=require("shell.panels.textcol")local s={}local C=128;function s.label(a)
if(a or 0)>0 then return"Chat("..a..")"end;return"Chat"end
function s.addMessage(a,b,c)local d=a.messages
d[#d+1]={text=b,color=c,time=
u.uptime and u.uptime()or 0}
if#d>C then local e={}for f=#d-C+1,#d do e[#e+1]=d[f]end;a.messages=e end end;local function D(a)a=math.floor(a or 0)
return string.format("%02d:%02d:%02d",math.floor(a/3600),math.floor((
a%3600)/60),a%60)end
local function w(a)local b={}
for d,c in
ipairs((a and
a.listPeers and a.listPeers())or{})do if(c.level or 0)>=
((a.LEVEL and a.LEVEL.TRUSTED)or 2)then b[#b+1]=c end end;return b end
local function E()local a,b=pcall(require,"kernel.fs")
local c,d=pcall(require,"kernel.serialize")if a and c then return b,d end end;local function z()local a,b=E()return t.loadGroups(a,b)end
local function H(a,b)local g,d=E()
local e=

a.F and a.F.forSession and a.F.forSession(B.sessionOf(a))or a.F or g
if not(e and d)then return false,"filesystem unavailable"end;local f,c=t.saveGroups(e,d,b)
if not f and
tostring(c):find("denied",1,true)then c="Only an admin can change this machine's groups."end;return f,c end
function s.open(a)local g=x.find(a,"chat")
if g then local i=a.tabs[g]a.activeTab=g;return i end
local b=x.create(a,"chat","Chat",{messages={},input="",unread=0,scroll=0,live=true,interval=0.3})local d=a.T;local c=a.NM;if not c then
s.addMessage(b,"Chat unavailable: no network module.",d.error)return b end
s.addMessage(b,"Chat started. Send messages to TRUSTED peers.",d.title)
s.addMessage(b,"  peer:message   to one peer (addr prefix or hostname)",d.dim)
s.addMessage(b,"  message        broadcast to all trusted peers",d.dim)
s.addMessage(b,"  /who  /mail peer text  /clear  /help   "..
require(y).quitHint(a.who).." closes the tab",d.dim)s.addMessage(b,"",d.dim)
local h=w(c.getTrust and c.getTrust())for j,i in ipairs(h)do
s.addMessage(b,"  "..tostring(i.address):sub(1,8).."  "..
(i.hostname or"?"),d.highlight)end;if#h==0 then
s.addMessage(b,"  (no trusted peers)",d.warning)end
local f=c.getProtocol and c.getProtocol()local e=c.getTrust and c.getTrust()
if f and e and c.on then
b._listenerId=c.on(f.TYPE.MSG,function(j,i)
local m=(
e.getLevel and e.getLevel(i))or 0;if m<e.LEVEL.TRUSTED then return end;local k=j.payload or{}
local n=
type(k.text)=="string"and k.text or""local l=e.getPeer and e.getPeer(i)local o=(l and l.hostname)or
tostring(i):sub(1,8)
s.addMessage(b,"["..o.."] "..n,a.T.border)b._dirty=true;if(b.scroll or 0)>0 then
b.below=(b.below or 0)+1 end
if a.tabs[a.activeTab]~=b then b.unread=
(b.unread or 0)+1;b.label=s.label(b.unread)end;if _G._TOS and _G._TOS.audio then
pcall(_G._TOS.audio.chat)end;if c.send and f.makePacket then
pcall(function()
c.send(i,f.makePacket(f.TYPE.MSG_ACK,{ref=j.seq},{to=i}))end)end end,true)end;return b end
function s.onClose(b,a)local c=b.NM
if
a._listenerId and c and c.off and c.getProtocol then local d=c.getProtocol()if d then
pcall(c.off,d.TYPE.MSG,a._listenerId)end;a._listenerId=nil end
if a._ackListenerId and c and c.off and c.getProtocol then
local d=c.getProtocol()
if d then pcall(c.off,d.TYPE.MSG_ACK,a._ackListenerId)end;a._ackListenerId=nil end end
function s.drawInput(a,b)local d,c,f,e=a.D,a.T,a.W,a.H;d.fill(1,e-1,f,1," ",c.fg,c.bg)d.set(1,
e-1,"> ",c.highlight,c.bg)local g=require("shell.panels.dialogs").scrollTail(
b.input or"",f-3)d.set(3,
e-1,g.."_",c.fg,c.bg)end
function s.draw(a,b)local e,c,f,j=a.D,a.T,a.W,a.H;e.fill(1,2,f,j-1," ",c.fg,c.bg)local n=
(a.NM and
a.NM.getHostname and a.NM.getHostname())or"local"
local g=w(a.NM and
a.NM.getTrust and a.NM.getTrust())
A.drawRail(e,c,2,f,{{label="§ Chat — "..n},{text="peers:"..#g}},{labelFg=
c.title or c.fg})local k,o=3,j-2;local h=o-k+1;local l=# (D(0).." ")
local p=math.max(1,f-l)local d={}
for K,r in ipairs(b.messages or{})do local L=D(r.time).." "for M,N in
ipairs(t.wrapLine(r.text,p))do
d[#d+1]={prefix=(M==1)and L or string.rep(" ",l),text=N,color=r.color}end end;local m=math.max(0,#d-h)
if(b.scroll or 0)>m then b.scroll=m end
local q=math.max(1,#d-h+1- (b.scroll or 0))
for r=0,h-1 do local K=d[q+r]if K then local L=k+r;e.set(1,L,K.prefix,c.dim,c.bg)
e.set(#
K.prefix+1,L,K.text,K.color or c.fg,c.bg)end end;s.drawInput(a,b)
if(b.scroll or 0)==0 then b.below=0 end;local i=b.below or 0
A.statusRow(a,{i>0 and i.." new below"or s.names(g),
i>0 and s.names(g)},{"Enter Send","F9 Menus","PgUp Back","/help",
require(y).quitHint(a.who).." Close"})b.unread=0;b.label=s.label(0)b._dirty=false end
function s.names(a)if#a==0 then return"nobody trusted yet"end;local b={}for c=1,math.min(2,#a)do
b[c]=
a[c].hostname or tostring(a[c].address):sub(1,8)end
return"to "..table.concat(b,", ")..
(#a>2 and" and "..
#a-2 .." more"or"")end
local function F(b,a)local c,e=b.T,b.NM;local h=a.input or""a.input=""local d=t.parseInput(h)if d.kind==
"empty"then return end;if not e then
s.addMessage(a,"No network.",c.error)return end
local f=e.getTrust and e.getTrust()
local g=(e.getHostname and e.getHostname())or"local"
if d.kind=="command"then local i,j=d.name,d.arg or""
if i=="quit"or i=="exit"then
x.close(b)elseif i=="clear"then a.messages={}elseif i=="help"or i=="?"then
s.addMessage(a,"Commands:",c.title)
s.addMessage(a,"  peer:msg          send to one peer (addr-prefix or hostname)",c.dim)
s.addMessage(a,"  @group:msg        send to everyone in a group",c.dim)
s.addMessage(a,"  msg               broadcast to all trusted peers",c.dim)
s.addMessage(a,"  /who              list trusted peers",c.dim)
s.addMessage(a,"  /group            list groups (new/add/rm/del to edit)",c.dim)
s.addMessage(a,"  /mail peer text   send a store-and-forward mesh mail",c.dim)
s.addMessage(a,"  /clear  /help  "..
require(y).quitHint(b.who).." closes the tab",c.dim)elseif i=="group"then local k,p=j:match("^(%S*)%s*(.*)$")
k=(k or""):lower()local l,q=p:match("^(%S*)%s*(.*)$")local m=z()
local function o()local r={}for K in
(q or""):gmatch("%S+")do r[#r+1]=K end;return r end
local function n(r)local K,L=H(b,m)if K then s.addMessage(a,r,c.title)else
s.addMessage(a,"Could not save groups: "..
tostring(L),c.error)end end
if k==""or k=="list"then local r={}for K in pairs(m)do r[#r+1]=K end
table.sort(r)
if#r==0 then
s.addMessage(a,"No groups yet.  /group new <name> <peer...>",c.warning)else for L,K in ipairs(r)do local M=m[K]
s.addMessage(a,"  @"..K.."  ("..
#M..")  "..table.concat(M," "),c.highlight)end
s.addMessage(a,"Send to one with  @<name>: your message",c.dim)end elseif not t.validGroupName(l or"")then
s.addMessage(a,"Group names are letters, digits, _ and - (max 24).",c.error)elseif k=="new"then if m[l:lower()]then
s.addMessage(a,"@"..l:lower().." already exists.",c.warning)else m[l:lower()]=o()
n("Created @"..l:lower()..".")end elseif k=="add"or k==
"rm"or k=="remove"then local r=m[l:lower()]
if not r then s.addMessage(a,
G..l:lower(),c.error)else local K=o()
if#K==0 then
s.addMessage(a,
"Usage: /group "..k.." <name> <peer...>",c.warning)else local L=0
for N,M in ipairs(K)do
if k=="add"then local O=false
for N,P in ipairs(r)do if P==M then O=true end end;if not O then r[#r+1]=M;L=L+1 end else for O=#r,1,-1 do if r[O]==M then table.remove(r,O)L=
L+1 end end end end
n(string.format("@%s: %d member(s) %s.",l:lower(),L,k=="add"and"added"or"removed"))end end elseif k=="del"or k=="delete"then if not m[l:lower()]then
s.addMessage(a,G..l:lower(),c.error)else m[l:lower()]=nil
n("Deleted @"..l:lower()..".")end else
s.addMessage(a,"Usage: /group [list|new|add|rm|del] ...",c.warning)end elseif i=="who"then local k=w(f)for m,l in ipairs(k)do
s.addMessage(a,"  "..
tostring(l.address):sub(1,8).."  ".. (l.hostname or"?"),c.highlight)end;if#k==0 then
s.addMessage(a,"  (no trusted peers)",c.warning)end elseif i=="mail"then
local k,m=j:match("^(%S+)%s+(.+)$")
local n=k and f and
t.resolveTarget(f.listPeers(),k,f.LEVEL.TRUSTED,e and e.aliases and e.aliases.resolve)local o,l=pcall(require,"mail")
if not k or not m then
s.addMessage(a,"Usage: /mail <peer> <message>",c.warning)elseif not n then
s.addMessage(a,"Unknown peer: "..tostring(k),c.error)elseif
not(o and type(l)=="table"and l.send)then
s.addMessage(a,"Mail add-on not installed (pkg install mail).",c.error)else
local q,p=l.send({to=n,fromUser=b.who or g,subject="(via chat)",body=m})if q then
s.addMessage(a,"Mail queued to "..k.. (p and""or" (plaintext)"),c.title)else
s.addMessage(a,"Mail failed: "..tostring(p),c.error)end end else
s.addMessage(a,"Unknown command: /"..i.."  (try /help)",c.warning)end elseif d.kind=="group"then local l=z()
local i,j,k=t.resolveGroup(l,d.group,(f and f.listPeers())or{},
f and f.LEVEL.TRUSTED or 2,e and e.aliases and e.aliases.resolve)
if not i then
s.addMessage(a,G..d.group.."  (/group to list)",c.error)elseif#i==0 then
s.addMessage(a,"@"..d.group.." has nobody reachable right now.",c.warning)for o,n in ipairs(j)do
s.addMessage(a,"  unreachable: "..n,c.dim)end else local m={}
s.addMessage(a,"["..g.." -> @"..
d.group.."] "..d.text,c.title)
for p,o in ipairs(i)do
local q=(k and k[o])or tostring(o):sub(1,8)
local r,K,L=e.sendMessage(o,"@"..d.group.." "..d.text)if r then m[#m+1]={addr=o,seq=L,name=q}else
s.addMessage(a,"  not sent to "..
q..": "..tostring(K),c.warning)end end;for p,o in ipairs(j)do
s.addMessage(a,"  unreachable: "..o,c.dim)end;local n=#i+#j
if#m==0 then
s.addMessage(a,string.format("  delivered to 0 of %d member(s)",n),c.warning)else
s.watchAcks(b,a,{group=d.group,sent=m,total=n,deadline=(u.uptime and u.uptime()or 0)+s.ACK_WAIT})end end elseif d.kind=="directed"then
local i=f and t.resolveTarget(f.listPeers(),d.target,f.LEVEL.TRUSTED,e and e.aliases and
e.aliases.resolve)
if i then local j,k=e.sendMessage(i,d.text)if j then
s.addMessage(a,"["..g.." -> "..
d.target.."] "..d.text,c.title)else
s.addMessage(a,"Send failed: "..tostring(k),c.error)end else s.addMessage(a,
"Unknown peer: "..d.target,c.error)end else local i=w(f)
if#i==0 then
s.addMessage(a,"No trusted peers to send to.",c.warning)else local j,k=0,nil
for m,l in ipairs(i)do local n,o=e.sendMessage(l.address,d.text)if n then j=j+1 elseif not
k then k=o end end;if j>0 then
s.addMessage(a,"["..g.."] "..d.text,c.title)end
if j<#i then
s.addMessage(a,string.format("  delivered to %d of %d peer(s)",j,#i),c.warning)
if k then s.addMessage(a,"  "..tostring(k),c.error)if
tostring(k):find("shared secret",1,true)then
s.addMessage(a,"  run: net trust gen <addr>   (as admin)",c.dim)end end end end end end;s.bar={"Chat","To","Groups"}
function s.menus(b,a)local e=b.NM;local l=
not e and"there is no network here"or nil
local n=e and e.getTrust and e.getTrust()
local function h(r)return
function()local K=a.input;a.input=r;F(b,a)a.input=K;a.scroll=0;return 3 end end;local function d(r)
return function()
local K=(a.input or""):gsub("^@?[%w_%-%.]+:%s*",""):gsub("^/%a+%s*%a*%s*","")a.input=r..K;return 3 end end
local c,i={{label="Everybody",run=d("")},{sep=true}},w(n)local o,f=z(),{}for r in pairs(o)do f[#f+1]=r end;table.sort(f)local m=math.max(4,
b.H-8)for K,r in ipairs(f)do if#c<m//2 then
c[#c+1]={label="@"..r,run=d("@"..r..": ")}end end;local j,k={},e and
e.aliases
for K,r in ipairs(i)do if r.hostname then j[r.hostname]=
(j[r.hostname]or 0)+1 end end
for K,r in ipairs(i)do
if#c<m then
local L=k and k.aliasOf and k.aliasOf(r.address)or
j[r.hostname or""]==1 and r.hostname or
tostring(r.address):sub(1,8)c[#c+1]={label=L,run=d(L..": ")}end end;if#i==0 then
c[#c+1]={label="Nobody is trusted yet",off="net scan, then net trust <peer> full"}end
local g=B.liveTier(b)<2 and
"only an administrator can"or nil;local p,q=pcall(require,"mail")
return
{{label="Chat",items={{label="Send",key="Enter",off=l or(a.input or"")==""and
"nothing is typed"or nil},{label="Mail Somebody",run=d("/mail "),off=
l or
not(p and type(q)=="table")and"the 'mail' add-on is not installed"or nil},{sep=true},{label="Older",key="PgUp"},{label="Newer",key="PgDn",off=(
a.scroll or 0)==0 and"it is the newest"or nil},{label="Wipe the Tab",run=h("/clear")},{sep=true},{label="Help",run=h("/help")},{label="Quit",key=require(y).quitHint(b.who),press="quit"}}},{label="To",items=c},{label="Groups",items={{label="List",run=h("/group")},{sep=true},{label="New",run=d("/group new "),off=g},{label="Add Somebody",run=d("/group add "),off=g},{label="Remove Somebody",run=d("/group rm "),off=g},{label="Delete",run=d("/group del "),off=g}}}}end
function s.handleKey(b,a,d,c,e)
if require(y).isQuit(d,c,true,b.who)then x.close(b)return 3 elseif c==28 then
F(b,a)a.scroll=0;return 3 elseif c==14 then local f=a.input or""
a.input=f:sub(1,v.prevCol(f,#f+1)-1)s.drawInput(b,a)return 0 elseif c==201 then a.scroll=(a.scroll or 0)+
math.max(1,b.H-5)return 3 elseif c==209 then
a.scroll=math.max(0,
(a.scroll or 0)-math.max(1,b.H-5))return 3 elseif v.typed(d)then
if v.cells(a.input or"")<200 then a.input=
(a.input or"")..v.typed(d)end;s.drawInput(b,a)return 0 end;return 0 end;function s.paste(b,a,c)
a.input=v.slice((a.input or"")..c,1,200)s.drawInput(b,a)return 0 end
function s.handleScroll(c,a,b)local e=(
b.dir or 0)>0 and 1 or-1;local d=math.max(0,
(a.scroll or 0)+e*2)
if d==a.scroll then return 0 end;a.scroll=d;return 3 end
local I={critical="error",alert="error",warn="warning",notice="highlight",info="dim"}
local function J(b,a)local f,c=pcall(require,"intercom")if not
(f and type(c)=="table"and c.since)then return false end;local e=b.T
if
a._annSeen==nil then local i,j=pcall(c.highWater)a._annSeen=(i and j)or 0;return false end;local g,d,h=pcall(c.since,a._annSeen)if
not g or type(d)~="table"then return false end;if#d==0 then return false end;a._annSeen=h;for j,i in
ipairs(d)do
s.addMessage(a,"*** "..c.formatLine(i),
e[I[i.severity or"info"]or"dim"]or e.fg)end;return true end;s.ACK_WAIT=4
function s.watchAcks(b,a,c)a._acks=a._acks or{}
a._acks[#a._acks+1]=c;local d=b.NM
local e=d and d.getProtocol and d.getProtocol()
if a._ackListenerId or not(e and d.on)then return end
a._ackListenerId=d.on(e.TYPE.MSG_ACK,function(f,g)
local h=
type(f)=="table"and type(f.payload)=="table"and f.payload.ref or nil
for j,i in ipairs(a._acks or{})do for j,k in ipairs(i.sent)do
if k.addr==g and not k.got and(h==nil or
h==k.seq)then k.got=true;a._dirty=true end end end end,true)end
function s.settleAcks(a,b)
if not a._acks or#a._acks==0 then return false end;local c,d,e=a._theme or{},{},false
for g,f in ipairs(a._acks)do local h,i=0,true;for g,j in ipairs(f.sent)do if j.got then h=h+
1 else i=false end end
if i or
b>=f.deadline then
s.addMessage(a,string.format("  @%s: delivered to %d of %d member(s)",f.group,h,f.total),(
h==f.total)and c.highlight or c.warning)
for g,j in ipairs(f.sent)do if not j.got then
s.addMessage(a,"  no answer from "..j.name,c.dim)end end;e=true else d[#d+1]=f end end;a._acks=d;return e end
function s.tick(b,a)local c=J(b,a)a._theme=b.T
local d=s.settleAcks(a,u.uptime and u.uptime()or 0)if a._dirty or c or d then return 3 end;return 0 end;return s