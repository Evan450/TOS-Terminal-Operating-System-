local J,P="string","write refused"local z={}z._VERSION="1.0.2"
local B=require("kernel.net")local A=require("kernel.fs")
local K=require("kernel.serialize")local E;do local b,a=pcall(require,"kernel.log")
if b and a and a.info then E=a else E={info=function()end,warn=function()end,error=function()
end}end end
z.MAX_BODY=4096;z.MAX_SUBJECT=120;z.MAX_BOX=200;z.MAX_BOX_BYTES=200*1024
function z.senderName(a)if
type(a)~="table"then return"?"end;if
type(a.fromUser)==J and a.fromUser~=""then return a.fromUser end;return
(tostring(a.from or"?")):sub(1,8)end
function z.replyTo(a)local b=tostring(a.from or"")
local d=B.getTrust and B.getTrust()if
d and d.resolveAddress and d.resolveAddress(b:sub(1,8))==b then b=b:sub(1,8)end;local e=
type(a.fromUser)==J and a.fromUser or""
local c=a.subject or""
if c~=""and not c:match("^[Rr][Ee]:")then c="Re: "..c end
return(e~=""and b~="")and(e.."@"..b)or b,c end;function z.strayNote(a,b)
return
(a.user and a.user~=b)and("  (for "..
tostring(a.user)..", who has no account here)")or""end
function z.formatTs(a)if type(a)~=
"number"then return"--:--:--"end;a=math.max(0,a)local b=math.floor(a/
3600)
local c=math.floor((a%3600)/60)local d=math.floor(a%60)
return string.format("%02d:%02d:%02d",b,c,d)end
local function F()return require("shell.panels.textcol")end;function z.typed(a)local b=F()if b.typed then return b.typed(a)end
return
a and a>=32 and a<127 and string.char(a)or nil end
function z.shorter(a)return a:sub(1,F().prevCol(a,
#a+1)-1)end;function z.tail(a,b)local d=F()local c=d.cells(a)return
c>b and d.slice(a,c-b+1,c)or a end
function z.fold(a,b)
local d,c=F(),{}for e in
(tostring(a or"").."\n"):gmatch("(.-)\n")do
repeat local f=d.colOf(e,b+1)c[#c+1]=e:sub(1,f-1)e=e:sub(f)until e==""end;return c end
function z.inboxRow(a,c,b)
local f=(type(a)=="table"and a.read)and" "or"*"local g=z.senderName(a):sub(1,12)
local h=
(type(a)=="table"and
a.subject~=""and a.subject)or"(no subject)"
local i=z.formatTs(type(a)=="table"and a.ts or nil)local d=string.format(" %s %2d %s %-12s  %s",f,c,i,g,h)b=b or
60;local e=F()
if e.cells(d)>b then d=e.slice(d,1,b-1).."~"end;return d end
function z.resolveRecipient(a,b)if not a or a==""then return nil end
local e,c=a:match("^([^@]+)@(.+)$")c=c or a;local d=c;if c=="*"then d="*"elseif b then d=b(c)or c end;return d,e end;local L,S="not enough memory","too long without yielding"
local function T(a,b)
local c,e,d,g,f,h,i="",1,0,false,nil,nil,false
local function j(l,m,k)
local n=math.min(c:find(l,e,true)or math.huge,c:find(m,e,true)or math.huge,
k and c:find(k,e,true)or math.huge)return n<math.huge and n or nil end
while true do local k=a()if not k then break end;c=c..k
while true do local l;if g then l=j('"',"\\")else
l=j('"',"{","}")end;if not l then e=#c+1;break end;local m=c:sub(l,l)
if
m=="\\"then if l==#c then e=l;break end;l=l+1 elseif m=='"'then g=not g elseif m=="{"then d=d+1;if d==2 then
h,f=tonumber(c:sub(1,l-1):match("%[(%d+)%]%s*=%s*$")),l end else d=d-1
if d==1 then
if b(h,c:sub(f,l))then return end;c,l,f=c:sub(l+1),0,nil elseif d==0 then i=true elseif d<0 then error("it ends twice",0)end end;e=l+1 end
if not f and#c>4096 then error("it is not a list of mails",0)end end
if not i or d~=0 then error("it stops in the middle",0)end end
local function M(a,b)
local function e()local g,f,h=pcall(a)if not g then return false,tostring(f)end;return f,h end;local c,d=e()
if
not c and not b and tostring(d):find(L,1,true)then local g,f=pcall(require,"kernel.hal")
if g and type(f)=="table"and
f.reclaim and f.reclaim()then c,d=e()end end;return c,d end
local function U()local c,a=pcall(require,"computer")
local b=c and type(a)=="table"and
a.totalMemory and a.totalMemory()
return math.min(z.MAX_BOX_BYTES,b and b//16 or z.MAX_BOX_BYTES)end;local C={}C.__index=C;function z.newMailbox(a,b)
return setmetatable({store=a,path=b,_cache=nil},C)end
function C:_each(a,b,c)a()if not
self.store.exists(self.path)then return true end;local e
local f,d=M(function()a()e=nil;local g,i,j
if
self.store.open then g,i,j=self.store.open(self.path)else local m
m,i=self.store.read(self.path)
if m then g=function()local n=m;m=nil;return n end end end;local h
if g then local n,m=pcall(g)if n then h=m else g,i=nil,m end end;local k,l=true,nil
if not g then e=true
k,l=false,tostring(i or"no reason given")elseif h~=nil and h~=""then
k,l=pcall(T,function()local m=h;h=nil;if m then return m end;local o,n=pcall(g)if not o then e=true
error(n,0)end;return n end,b)end;if j then pcall(j)end;return k,l end,c)if f then return true end;d=tostring(d)if e or d:find(L,1,true)or
d:find(S,1,true)then
return nil,"the inbox file cannot be read: "..d,false end;return nil,
"the inbox file is damaged: "..d,true end;local function N(a)local b,c=K.decode(a,{maxBytes=#a})
if type(b)~="table"then error(c,0)end;return b end
local function H(a)return
tostring(a.id or
table.concat({tostring(a.from),tostring(a.ts),tostring(a.subject)},"|"))end
function C:_index()local a,b
local c={__index=function(g,h)if h=="body"then return self:_body(g)end end}
local d,e,f=self:_each(function()a,b={},{}end,function(h,g)local j,i=N(g),#a+1;j.body=nil
a[i],b[i]={size=#g,key=h or i,mail=setmetatable(j,c)},i end)if not d then return nil,e,f end
table.sort(b,function(g,h)return a[g].key<a[h].key end)return a,b end
function C:_body(a)local c,b=H(a),nil
local d,e=self:_each(function()b=nil end,function(g,f)local h=N(f)if H(h)==c then
b=tostring(h.body or"")end;return b~=nil end)return
b or"("..
(d and"this mail is no longer in the inbox"or tostring(e))..")"end
function C:load()if self._cache then return self._cache end;local b,c,d=self:_index()if not
b then return{},c,d end;local a={}
for e,f in ipairs(c)do a[e]=b[f].mail end;self._cache=a;return a end
function C:_store(a)
if self.store.save then return self.store.save(self.path,a)end;local b={}
local c,d=a(function(e)b[#b+1]=e;return true end)if not c then return false,d end;return
self.store.write(self.path,table.concat(b))end
function C:_with(d,a,b,c)
return
function(e)local g
local function f(...)for i,h in ipairs({...})do local j,k=e(h)
if not j then g=tostring(k or P)error(g,0)end end end
return
pcall(function()f("return {\n")local h,i,j=0,0,""
if next(a)then
local k,l=self:_each(function()h=0 end,function(n,m)h=h+1;if a[h]then
f(j.."["..
a[h].."]=",b and b(h,m)or m)j,i=",\n",math.max(i,a[h])end end,true)if not k then error(g or l,0)end;if h~=d then
error("the inbox file changed while it was copied",0)end end;if c then f(j.."["..i+1 .."]=",c)end
f("\n}")end)end end
function C:_change(a,b)local d=self:load()local c=d[a]if not c then return false end
local e,f=M(function()
local h,j=self:_index()if not h then return false,j end;local g;for l,m in ipairs(h)do
if H(m.mail)==H(c)then g=l end end
if not g then return false,"that mail is no longer there"end;local k,i={},0
for m,l in ipairs(j)do if l~=g or not b then i=i+1;k[l]=i end end;return
self:_store(self:_with(#h,k,function(m,l)if m~=g then return l end;local n=N(l)n.read=true
return K.compact(n)end))end)if not e then return false,tostring(f or P)end;if b then
table.remove(d,a)else c.read=true end;return true end
function C:_joined(a)local f,g=K.compact(a),a.id;local d,c,i=self:_index()if not d then
return nil,false,c,i end;for l,k in ipairs(d)do
if g~=nil and k.mail.id==g then return nil,true end end;local j,e,h,b=U(),20+#f+10,{},#c+1;while
b>1 and#c-b+2 <z.MAX_BOX do
e=e+d[c[b-1]].size+10;if e>j then break end;b=b-1 end;for k=b,#c do h[c[k]]=
k-b+1 end;return self:_with(#d,h,nil,f)end
function C:add(a)a.read=false;self._cache=nil
local c,b=M(function()local d,f,e,g=self:_joined(a)if f then
return true,"duplicate"end
if g then
local h=self.store.setAside and self.store.setAside(self.path)
if h then
E.warn("mail",e..
"; kept it as "..tostring(h).." and started a new inbox")d,f,e=self:_joined(a)end end;if not d then return false,e end;return self:_store(d)end)if not c then return false,tostring(b or P)end
return b~="duplicate"end;function C:list()return self:load()end;function C:get(a)
return self:load()[a]end
function C:unread()local a=0;for c,b in ipairs(self:load())do
if not b.read then a=a+1 end end;return a end
function C:markRead(a)local b=self:get(a)if not b then return false end
if b.read then return true end;return self:_change(a,false)end;function C:delete(a)return self:_change(a,true)end
local function V(a)
return
function(b)local c=""
local d,e=a(function(f)
c=c..f;if#c<4096 then return true end;f,c=c,""return b(f)end)if d and c~=""then return b(c)end;return d,e end end
local function Q(a,b)local c,g=A.open(a,"w")if not c then return false,tostring(g)end;local function e(l,k,m)
if l and
k~=false and not(k==nil and m)then return true end
return false,tostring(m or(not l and k)or P)end
local h,d,f=pcall(b,function(k)return
e(pcall(c.write,c,k))end)if not h then d,f=false,tostring(d)end
local i,j=e(pcall(c.close,c))if not d then return false,f end;return i,j end;local O=0
local function I(a)
a=(type(a)==J and a~="")and a or"_node"a=a:gsub("[^%w%._%-]","_")local b="/var/mail/"..a
return
z.newMailbox({exists=function(c)if not
A.exists(c)then A.recoverAtomic({c})end
return A.exists(c)end,stamp=function(c)return
table.concat({O,tostring(A.size(c)),tostring(A.lastModified(c)),""}," ")end,open=function(c)
local d,e=A.open(c,"r")if not d then return nil,e end
return function()local f,g,h=pcall(d.read,d,2048)
if f and g then return g end
if not f or h then error(tostring(f and h or g),0)end end,nil,function()
d:close()end end,save=function(c,d)O=
O+1
if not A.exists(b)then pcall(A.makeDirectory,b)end
local g=c.. (A.exists(c)and".tos-tmp"or".tos-part")d=V(d)local e,f=Q(g,d)if e then if A.exists(c)and not A.remove(c)then
e,f=false,"the old inbox file cannot be replaced"end
if e then return A.rename(g,c)end end
pcall(A.remove,g)if not A.exists(c)or tostring(f):find(L,1,true)then
return e,f end;local h,i={},0
local j,k=d(function(l)h[#h+1],i=l,i+#l;return true end)if not j then return j,k end;if
i> (tonumber(A.size(c))or 0)then return e,f end;return
Q(c,function(l)
for n,m in ipairs(h)do local o,p=l(m)if not o then return o,p end end;return true end)end,setAside=function(c)local d,e=
c..".damaged",1
while A.exists(d)do e=e+1;d=c..".damaged"..e end;return A.rename(c,d)and d or nil end},
b.."/inbox.dat")end;z._mailboxFor=I
local function W()local c,b=pcall(require,"kernel.users")if not
(c and b and b.currentSession)then return nil,3,true end
local a=b.currentSession()if not a then return nil,0,false end
return a.user,a.tier or 0,a.isKernel or false end;local D={}D.__index=D
function D:rows()local a={}for b,c in ipairs(self.own:list())do
a[#a+1]={box=self.own,i=b,m=c}end;for c,b in
ipairs(self.machine:list())do
if self.all or b.to=="*"then a[#a+1]={box=self.machine,i=c,m=b}end end;return a end;function D:list()local a={}for c,b in ipairs(self:rows())do a[#a+1]=b.m end
return a end;function D:get(a)
local b=self:rows()[a]return b and b.m or nil end
function D:unread()local a=0;for c,b in
ipairs(self:rows())do if not b.m.read then a=a+1 end end;return a end;function D:markRead(a)local b=self:rows()[a]return
b~=nil and b.box:markRead(b.i)end
function D:delete(a)
local b=self:rows()[a]if not b then return false end
if
b.box==self.machine and not self.all then return false,"it is the machine's mail, so only an admin can"end;return b.box:delete(b.i)end
function z.inboxBox(a)
a=(type(a)==J and a~="")and a or"_node"local c,f,g=W()
if
not(g or f>=2 or(c~=nil and c==a))then return nil,
"access denied: inbox '"..tostring(a).."' is owner-or-admin only (you are "..
tostring(c or"nobody")..")"end;local b,d=I(a),I("_node")local function h()return
b.store.stamp(b.path)..d.store.stamp(d.path)end;local j=h()
local k,i=b:load()if i then return nil,i end;local e=b
if a~="_node"and c==a then
local l=setmetatable({own=b,machine=d,all=g or f>=2},D)if#l:rows()>#b:list()then e=l end end;e.changed=function()return h()~=j end;return e end
function z.inbox(a)local b,c=z.inboxBox(a)if not b then return nil,c end;return b:list()end;function z.available()
return B.meshAvailable and B.meshAvailable()or false end
local function X(a)
if type(a)~=J or a==""then return nil,
"no recipient: name a machine, user@machine, or * for every machine you trust"end;if a=="*"then return a end;local b=B.getTrust and B.getTrust()
if not(b and
b.listPeers)or b.resolveAddress(a)then return a end;local c
for e,d in ipairs(b.listPeers())do
if d.hostname==a and
(d.level or 0)>=b.LEVEL.TRUSTED then
if c then return nil,
"more than one machine you trust is called "..a..
". Use the start of its address instead (`net peers` shows it)"end;c=d.address end end;return c or a end
function z.send(a)a=a or{}local b,c=X(a.to)if not b then return nil,c end
return
B.meshSend({svc="mail",to=b,user=a.user,fromUser=a.fromUser,payload={subject=tostring(
a.subject or""):sub(1,z.MAX_SUBJECT),body=tostring(a.body or""):sub(1,z.MAX_BODY)},allowPlaintext=
a.allowPlaintext or(a.to=="*")or nil})end;function z.pending()
return B.meshPending and B.meshPending()or 0 end;function z.tick()
if B.meshTick then pcall(B.meshTick)end end;local G=false
local function R(a)local c=a.payload
local g={id=a.id,from=a.from,fromUser=a.fromUser,to=a.to,user=a.user,subject=(c and
c.subject)or"(unreadable)",body=(c and c.body)or"",ts=a.ts,sealed=a.sealed,readable=a.readable,how=a.how}local b=a.user;local h,d=pcall(require,"kernel.users")if
b and h and
type(d)=="table"and d.getUser and not d.getUser(b)then b=nil end;local i=I(b)local f,e=i:add(g)
if f then
E.info("mail",
"Mail delivered to "..tostring(b or"_node")..
" from "..tostring(a.from):sub(1,8))elseif e then
E.warn("mail","Mail for "..tostring(b or"_node")..
" from "..
tostring(a.from):sub(1,8)..
" could not be kept: "..e..". It will be offered again for a while.")end;return f or not e end;z._onMeshMail=R
function z.start()if G then return true end
if
not(B.meshOn and B.meshAvailable and
B.meshAvailable())then return false,"mesh transport not available (no network?)"end;B.meshOn("mail",R)G=true
E.info("mail","Mail service up (mesh kind 'mail' registered)")return true end
function z.stop()if not G then return true end
if B.meshOff then B.meshOff("mail")end;G=false;E.info("mail","Mail service stopped")return true end;function z.running()return G end;return z