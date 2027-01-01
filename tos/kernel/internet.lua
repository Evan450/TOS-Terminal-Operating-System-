local Z,_,S,J="internet","no internet card installed","proxy ","string"
local T=require("component")local K=require("computer")local F={}local L=nil;local G=nil;local U=64*1024
local V=512*1024;local M=15;local aa=8;F.DEFAULT_MAX_BYTES=U;F.DEFAULT_TIMEOUT=M;function F.init(a)a=a or{}L=a.log
G=a.config end;local ab={http=true,https=true}
function F.parseUrl(a)if type(a)~=J or
a==""then return false,"empty URL"end;if#a>2048 then
return false,"URL too long"end;if a:find("[%c]")then
return false,"URL contains control characters"end
local b,d=a:match("^(%a[%w+.-]*)://(.+)$")
if not b then return false,"URL must start with http:// or https://"end;b=b:lower()
if not ab[b]then return false,
"unsupported scheme '"..b.."' (http and https only)"end;local c=d:match("^([^/?#]+)")or""if c==""then
return false,"URL has no host"end;if c:find("@",1,true)then
return false,"URL must not contain credentials"end
local e=c:match("^([^:]+)")or c;return true,b,e:lower()end
function F.hostOf(a)local b,d,c=F.parseUrl(a)if not b then return nil end;return c end
local function N()local a=T.list(Z)()if not a then return nil end;local b,c=pcall(T.proxy,a)if not
b then return nil end;return c,a end
function F.status()
local a={present=false,http=false,tcp=false,enabled=F.isEnabled(),addr=nil,reason=nil}local b,c=N()if not b then a.reason=_;return a end;a.present=true;a.addr=
c and c:sub(1,8)or nil
a.http=(b.isHttpEnabled and
select(2,pcall(b.isHttpEnabled)))==true;a.tcp=
(b.isTcpEnabled and select(2,pcall(b.isTcpEnabled)))==true
if
not a.enabled then a.reason="disabled on this machine (config: internet = false)"elseif not a.http then
a.reason="the server has HTTP disabled for internet cards"end;return a end;function F.available()local a=F.status()
return a.present and a.http and a.enabled end
function F.isEnabled()if not G or not G.get then
return true end;local a=G.get(Z)if a==nil then return true end
return a~=false and
a~="false"and a~="off"and a~=0 end
local function W(a)
local b=(a and tonumber(a.maxBytes))or
(G and G.get and tonumber(
G.get("internetMaxKB")or 0)*1024)or nil;if not b or b<=0 then b=U end;if b>V then b=V end;return math.floor(b)end
local function ac(a)
local b=(a and tonumber(a.timeout))or
(G and G.get and tonumber(
G.get("internetTimeout")or 0))if not b or b<=0 then b=M end;return b end
local function O()local b,a=pcall(require,"kernel.process")if
b and a and a.yieldCooperative then a.yieldCooperative()end end
local function X(b,c,a)a=a or{}local n,o=F.parseUrl(b)if not n then return false,o end
local g=F.status()if not g.present then return false,_ end
if not g.enabled then return false,g.reason end
if not g.http then return false,g.reason or"HTTP is not available"end;local h=N()if not h or not h.request then
return false,"internet card has no HTTP support"end;local k=W(a)local i=ac(a)
local p,e,q=pcall(h.request,b,a.body,a.headers,a.method)
if not p then return false,"request failed: "..tostring(e)end
if not e then return false,tostring(q or"request refused")end;local d={bytes=0}local l=false;local function f()if not l then l=true
pcall(function()e.close()end)end end
local function r()if d.status or
not e.response then return end;local t,s,u,v=pcall(e.response)
if t and s then d.status=
tonumber(s)or s;d.message=u;d.headers=v end end;local m=K.uptime()+i;local j=0
while true do local u,s,t=pcall(e.read)if not u then f()return false,"read failed: "..
tostring(s)end;r()
if

type(d.status)=="number"and(d.status<200 or d.status>299)then f()return false,"HTTP "..
d.status.." "..tostring(d.message or""),d end
if s==nil then f()if t then return false,tostring(t),d end;return true,nil,d end
if#s>0 then d.bytes=d.bytes+#s
if d.bytes>k then f()
return false,
string.format(
"response exceeds the %d KB limit (raise it with the maxBytes option ".."or the internetMaxKB config key)",math.floor(
k/1024)),d end
if not c(s)then f()return false,"write failed while saving the response",d end;m=K.uptime()+i else O()end;j=j+1;if j%aa==0 then O()end
if K.uptime()>m then f()return false,"timed out after "..
i.."s with no data",d end end end
function F.get(a,b)local c={}
local e,f,d=X(a,function(g)c[#c+1]=g;return true end,b)if not e then return nil,f,d end;return table.concat(c),nil,d end
function F.download(c,a,b)
local d=
(type(b)=="table"and type(b.fs)=="table"and b.fs)or(_G._TOS and _G._TOS.fs)or
require("kernel.fs")
if type(a)~=J or a==""then return false,"no destination path"end;local e=a..".part"pcall(d.remove,e)local h,f={},0;local m=8*1024;local j=false
local function k()if
f==0 then return true end;local p=table.concat(h)h,f={},0;local o=false;if d.appendFile then
o=d.appendFile(e,p)end;if not o then j=true end;return o and true or false end
local i,l,g=X(c,function(o)h[#h+1]=o;f=f+#o;if f>=m then return k()end;return true end,b)
if i then if not k()then i,l=false,"write failed"end end
if not i or j then pcall(d.remove,e)return false,l or"write failed",g end;pcall(d.remove,a)local n=d.rename and d.rename(e,a)
if not n then
local o=d.readFile(e)
if not o or not d.writeFile(a,o)then pcall(d.remove,e)return false,
"could not finalize "..a,g end;pcall(d.remove,e)end;if L then
L.info(Z,string.format("Downloaded %d bytes to %s",(g and g.bytes)or 0,a))end;return true,nil,g end
function F.socket(b,a)local c=F.status()if not c.present then return nil,_ end;if not c.enabled then return nil,
c.reason end;if not c.tcp then
return nil,"the server has TCP sockets disabled for internet cards"end;local d=N()
if
not d or not d.connect then return nil,"internet card has no TCP support"end;local f=tostring(b)..
(a and(":"..tostring(a))or"")
local g,e,h=pcall(d.connect,f)if not g then return nil,tostring(e)end;if not e then return nil,
tostring(h or"connection refused")end;return e end;local Y=15;local ad=M+5;local ae=2;local af=192;local ag=20;local I=0
local function P()
local d,a=pcall(require,"kernel.net")
if not
(d and type(a)=="table"and a.send and a.on)then return nil,"no network"end;local b=a.getProtocol and a.getProtocol()if not(b and b.TYPE and
b.TYPE.WEB_REQ)then
return nil,"this TOS has no WEB_REQ packet type"end
local c=a.getTrust and a.getTrust()if not(c and c.getLevel and c.LEVEL)then
return nil,"no trust manager"end;return a,b,c end;local function H(b)return tostring(b):sub(1,8)end
local function Q(a,c,b,d,e)I=I+1
d.req_id=I;local f
local h=a.on(c.TYPE.WEB_RES,function(i,j)if j~=b or f then return end
local k=type(i)=="table"and i.payload
if type(k)=="table"and k.req_id==d.req_id then f=k end end)
local g=a.send(b,c.makePacket(c.TYPE.WEB_REQ,d,{to=b}))if g~=false and a.waitFor then
a.waitFor(function()return f~=nil end,e or Y)end
pcall(a.off,c.TYPE.WEB_RES,h)
if g==false then return nil,"could not send to proxy "..H(b)end
if not f then return nil,S..H(b).." did not answer"end;return f end
local function R(b,a)a=tostring(a)
if a=="denied"then return S..
H(b).." refused this machine (does it trust this one?)"end;if a:find("^host_not_allowed")then return
a.." (allowlist of proxy "..H(b)..")"end;return a end;local ah=8
local function ai(a,b,c,g,f,d,e)I=I+1;local k,h,i,j=I,e-d+1,0,nil
local l=a.on(b.TYPE.WEB_RES,function(n,o)local q=
o==c and type(n)=="table"and n.payload;if type(q)~="table"or
q.req_id~=k then return end
local r=tonumber(q.idx)or 0
if q.err then j,h=R(c,q.err),0 elseif r>=d and r<=e and not f[r]then
if type(q.data)~=J then
j,h="proxy sent a chunk with no data",0 else f[r],i,h=q.data,i+#q.data,q.n and h-1 or 0 end end end)
local m=a.send(c,b.makePacket(b.TYPE.WEB_REQ,{op="chunk",key=g,idx=d,n=e-d+1,req_id=k},{to=c}))
while m~=false and h>0 do local n=h;if
not a.waitFor(function()return h<n end,Y)then break end end;pcall(a.off,b.TYPE.WEB_RES,l)return i,j end
function F.proxyStatus(a,b)local d,e,f=P()if not d then return nil,e end
local c,g=Q(d,e,a,{op="status"},b)if not c then return nil,g end;if c.err then return nil,R(a,c.err)end;c.trusted=
f.getLevel(a)>=f.LEVEL.TRUSTED;return c end
function F.proxies(a)local e,f,b=P()if not e then return nil,f end;local c,g={},b.listPeers and b.listPeers()or
{}
local d=require("computer").uptime;local h=d()
for j,i in ipairs({true,false})do
for j,k in ipairs(g)do
local l=tonumber(k.level)or-1
if
(l>=b.LEVEL.TRUSTED)==i and l>=b.LEVEL.KNOWN and(i or d()-h<ag)then
local m=F.proxyStatus(k.address,a or 2)
if m then
c[#c+1]={address=k.address,hostname=k.hostname,has_card=m.has_card,allow_count=m.allow_count,cache_entries=m.cache_entries,public=m.public,cache_only=not i or nil}end end end end;return c end
function F.viaProxy(a,b,c)
if type(a)~=J or a==""then return nil,"no proxy given"end;local h,i,m=P()if not h then return nil,i end;local q=m.getLevel(a)if
q<m.LEVEL.KNOWN then
return nil,S..H(a).." is not known here (net trust it first)"end
local j=q<m.LEVEL.TRUSTED;local n=W(c)
local d,o=Q(h,i,a,{op=j and"cache_get"or"fetch",url=b},not j and ad)
if j then
if not d then
o=tostring(o).." (if it trusts this machine, trust it back)"elseif d.err and tostring(d.err):find("^not_cached")then return
nil,
S..H(a)..
" keeps no copy of that page, and only a TRUSTED ".."proxy is asked to fetch one"end elseif


d and d.err and
not tostring(d.err):find("^host_not_allowed")and tostring(d.err)~="denied"and not tostring(d.err):find("^bad_url")and
not tostring(d.err):find("^scheme_not_allowed")then local r=Q(h,i,a,{op="cache_get",url=b})if r and not r.err then
r.stale,r.fetch_err=true,d.err;d=r end end;if not d then return nil,o end
if d.err then
local r=type(d.location)==J and tonumber(d.status)return nil,R(a,d.err),
r and{proxy=a,status=r,headers={Location=d.location}}or nil end;local k,g=tonumber(d.size)or 0,
math.tointeger(tonumber(d.total_chunks))or 0;if k>n then
return nil,string.format("the page is %d KB, over the %d KB limit",
k//1024,n//1024)end;if g<1 or g>af then return nil,
"proxy sent a bad chunk count"end;local l,f,e,p={},0,1,0
while e<=g do
if l[e]then
e=e+1 else local r=e
while r<g and r<e+ah-1 and not l[r+1]do r=r+1 end;local s,t=ai(h,i,a,d.key,l,e,r)if t then return nil,t end
f,p=f+s,s>0 and 0 or p+1
if f>n then return nil,"the page grew past the limit while it arrived"end
if p>ae then return nil,
"page incomplete at chunk "..e.." of "..
g..": proxy "..H(a).." did not answer"end;O()end end
if f~=k then return nil,
string.format("only %d of the page's %d bytes arrived (update webproxy on %s)",f,k,H(a))end
return table.concat(l),nil,
{status=200,bytes=f,proxy=a,cached=d.cached==true,stale=d.stale==true,age=tonumber(d.age)or 0,mime=d.mime,fetch_err=d.fetch_err,cache_only=
j or nil}end;return F