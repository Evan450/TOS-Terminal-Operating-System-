local h,g="shell.quitkey","string"local f=require("computer")local e={}
function e.parseInput(a)
a=a or""if a:match("^%s*$")then return{kind="empty"}end
local b,k=a:match("^/(%S+)%s*(.*)$")
if b then return{kind="command",name=b:lower(),arg=k}end;local c,d=a:match("^@([%w_%-]+):%s*(.+)$")if c and d then return
{kind="group",group=c:lower(),text=d}end
local i,j=a:match("^([^:%s]+):%s*(.+)$")
if i and j then return{kind="directed",target=i,text=j}end;return{kind="broadcast",text=a}end;e.GROUPS_PATH="/etc/chat-groups.cfg"e.MAX_GROUPS=32;e.MAX_MEMBERS=32
function e.validGroupName(a)return
type(a)==g and a~=""and#a<=24 and
a:match("^[%w_%-]+$")~=nil end
function e.normalizeGroups(a)local b={}if type(a)~="table"then return b end;local c=0
for d,i in pairs(a)do
if
type(d)==g and type(i)=="table"and c<e.MAX_GROUPS then
local j=d:lower()
if e.validGroupName(j)then local k,l={},{}for o,n in ipairs(i)do
if
type(n)==g and n~=""and not l[n]and#k<e.MAX_MEMBERS then l[n]=true;k[#k+1]=n end end;b[j]=k;c=c+1 end end end;return b end
function e.resolveGroup(a,b,c,d,i)local l=a and a[(b or""):lower()]if not l then
return nil end;local j,k,m,n={},{},{},{}for p,o in ipairs(l)do
local q=e.resolveTarget(c,o,d,i)
if q and not m[q]then m[q]=true;j[#j+1]=q;n[q]=o elseif not q then k[#k+1]=o end end
return j,k,n end
function e.loadGroups(a,c,b)b=b or e.GROUPS_PATH;if not
(a and c and a.exists and a.exists(b))then return{}end
local d=a.readFile(b)if type(d)~=g then return{}end
local i,j=pcall(c.decode,d,{maxBytes=16*1024})if not i then return{}end;return e.normalizeGroups(j)end
function e.saveGroups(b,c,d,a)a=a or e.GROUPS_PATH;if not(b and c)then
return false,"fs/serialize unavailable"end
return c.saveFile(b,a,e.normalizeGroups(d))end
function e.wrapLine(b,a)local c={}a=math.max(1,a or 1)
local d,i=pcall(require,"shell.panels.textcol")
for j in
(tostring(b or"").."\n"):gmatch("(.-)\n")do if j==""then c[#c+1]=""else
while#j>0 do
local k=d and i.colOf(j,a+1)or a+1;c[#c+1]=j:sub(1,k-1)j=j:sub(k)end end end;return c end
function e.resolveTarget(c,a,b,d)if not a or a==""then return nil end;b=b or 0;if d then local j,i=pcall(d,a)
if j and
type(i)==g then for l,k in ipairs(c or{})do if
k.address==i and(k.level or 0)>=b then return i end end end end
for j,i in ipairs(
c or{})do
if(i.level or 0)>=b then if i.address and
i.address:sub(1,#a)==a then return i.address end;if i.hostname and
i.hostname==a then return i.address end end end;return nil end
function e.run(a,b)local i=a.getDisplay()local q=a.getEvent()local j=a.getNet()
if not j then
if i then
local O,P=i.getSize()local K=i.getTheme()i.clear(K.bg)
i.set(2,2,"Chat unavailable: no network module",K.error,K.bg)i.set(2,4,"Press any key to return.",K.dim,K.bg)
local L=package.loaded["kernel.process"]local N=L and L.nextInput or f.pullSignal
local M=f.uptime()+10;while f.uptime()<M do local Q=N(M-f.uptime())if
Q=="key_down"or not Q then break end end end;return end;local r=j.getProtocol()local k=j.getTrust()
local p=require("shell.panels.textcol")local n,z=i.getSize()local c=i.getTheme()
local s=j.getHostname()or"local"local u=1;local A=2;local F=z-1;local t=z;local B=F-A+1;local C=128;local m={}local l=""local v=nil
local function D(K)
local L=math.floor(K/3600)local M=math.floor((K%3600)/60)
local N=math.floor(K%60)return string.format("%02d:%02d:%02d",L,M,N)end;local function d(K,L)m[#m+1]={text=K,color=L or c.fg,time=f.uptime()}
if#m>C then
local M={}for N=#m-C+1,#m do M[#M+1]=m[N]end;m=M end end;local function G()local K=0
for M,L in
ipairs(k.listPeers())do if L.level>=k.LEVEL.TRUSTED then K=K+1 end end;return K end
local function H()
i.fill(1,u,n,1," ",c.menubar_fg,c.menubar_bg)local L=" TOS Chat - "..s.." "
local K=" peers:"..G().."  /help  "..require(h).hint()..
"=Exit "i.set(1,u,L,c.menubar_fg,c.menubar_bg)
i.set(n-#K+1,u,K,c.dim,c.menubar_bg)end
local function E()local L=# (D(0).." ")local M=math.max(1,n-L)local K={}
for P,O in ipairs(m)do local Q=
D(O.time).." "for R,S in ipairs(e.wrapLine(O.text,M))do
K[#K+1]={prefix=
(R==1)and Q or string.rep(" ",L),text=S,color=O.color}end end;local N=math.max(1,#K-B+1)
for O=0,B-1 do local P=A+O;local Q=N+O
i.fill(1,P,n,1," ",c.fg,c.bg)
if Q>=1 and Q<=#K then local R=K[Q]i.set(1,P,R.prefix,c.dim,c.bg)i.set(
#R.prefix+1,P,R.text,R.color,c.bg)end end end
local function o()i.fill(1,t,n,1," ",c.fg,c.bg)
i.set(1,t,"> ",c.highlight,c.bg)local L,K=n-3,p.cells(l)
i.set(3,t,p.slice(l,K-L+1,K),c.fg,c.bg)
i.set(3+math.min(K,L),t,"_",c.highlight,c.bg)end;local function w()i.clear(c.bg)H()E()o()end
local function I(L,K)local O=
(k.getLevel and k.getLevel(K))or 0
if O<k.LEVEL.TRUSTED then return end;local M=L.payload or{}
local P=type(M.text)==g and M.text or""local N=k.getPeer(K)
local Q=(N and N.hostname)or K:sub(1,8)d("["..Q.."] "..P,c.border)E()o()if
_G._TOS and _G._TOS.audio then _G._TOS.audio.chat()end
local R=r.makePacket(r.TYPE.MSG_ACK,{ref=L.seq},{to=K})j.send(K,R)end;if q then v=j.on(r.TYPE.MSG,I)end
d("Chat started. Send messages to TRUSTED peers.",c.title)
d("  peer:message   to one peer (addr prefix or hostname)",c.dim)
d("  message        broadcast to all trusted peers",c.dim)
d("  /who  /mail peer text  /clear  /help   "..require(h).hint().."=exit",c.dim)d("",c.dim)local J=k.listPeers()local x=0
for L,K in ipairs(J)do
if
K.level>=k.LEVEL.TRUSTED then x=x+1;local M=K.hostname or"?"local N=K.address:sub(1,8)d("  "..N..
"  "..M,c.highlight)end end
if x==0 then d("  (no trusted peers)",c.warning)end;w()local y=true
while y do local L,N,K,M;if q and q.pull then L,N,K,M=q.pull(0.2)else
L,N,K,M=f.pullSignal(0.2)end
if L=="key_down"then
if
require(h).is(K,M,true)then y=false elseif M==28 then
if l~=""then local O=e.parseInput(l)
if O.kind=="command"then
local P,Q=O.name,O.arg or""
if P=="quit"or P=="exit"then y=false elseif P=="clear"then m={}elseif P=="help"or P=="?"then
d("Commands:",c.title)
d("  peer:msg          send to one peer (addr-prefix or hostname)",c.dim)
d("  msg               broadcast to all trusted peers",c.dim)d("  /who              list trusted peers",c.dim)
d("  /mail peer text   send a store-and-forward mesh mail",c.dim)
d("  /clear  /help  "..require(h).hint().." exit",c.dim)elseif P=="who"then local R=0
for N,S in ipairs(k.listPeers())do if S.level>=k.LEVEL.TRUSTED then R=R+1
d("  "..
S.address:sub(1,8).."  ".. (S.hostname or"?"),c.highlight)end end
if R==0 then d("  (no trusted peers)",c.warning)end elseif P=="mail"then local R,T=Q:match("^(%S+)%s+(.+)$")
local U=R and
e.resolveTarget(k.listPeers(),R,k.LEVEL.TRUSTED,
j and j.aliases and j.aliases.resolve)local V,S=pcall(require,"mail")
if not R or not T then
d("Usage: /mail <peer> <message>",c.warning)elseif not U then
d("Unknown peer: "..tostring(R),c.error)elseif
not(V and type(S)=="table"and S.send)then
d("Mail add-on not installed (pkg install mail).",c.error)else
local X,W=S.send({to=U,fromUser=s,subject="(via chat)",body=T})
if X then
d("Mail queued to "..R.. (W and""or" (plaintext)"),c.title)else d("Mail failed: "..tostring(W),c.error)end end else
d("Unknown command: /"..P.."  (try /help)",c.warning)end elseif O.kind=="directed"then
local P=e.resolveTarget(k.listPeers(),O.target,k.LEVEL.TRUSTED,j and j.aliases and
j.aliases.resolve)
if P then local Q,R=j.sendMessage(P,O.text)
if Q then
d("["..s.."] "..O.text,c.title)else d("Send failed: "..tostring(R),c.error)end else d("Unknown peer: "..O.target,c.error)end elseif O.kind=="broadcast"then local P=0;for N,Q in ipairs(k.listPeers())do
if
Q.level>=k.LEVEL.TRUSTED then j.sendMessage(Q.address,O.text)P=P+1 end end;if P>0 then d("["..
s.."] "..O.text,c.title)else
d("No trusted peers to send to.",c.warning)end end;l=""w()end;o()elseif M==14 then l=l:sub(1,p.prevCol(l,#l+1)-1)o()elseif
p.typed(K)then l=l..p.typed(K)o()end elseif L=="clipboard"then local O=K
if type(O)==g then l=l..O:gsub("\n","")o()end elseif L=="tos_focus"then w()end end;if v and j.off then j.off(r.TYPE.MSG,v)end
d("Chat ended.",c.dim)end;return e