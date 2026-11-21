local W,X,Y,N="internet","no internet card installed","proxy ","string"
local O=require("component")local G=require("computer")local C={}local H=nil;local D=nil;local P=64*1024
local Q=512*1024;local R=15;local ac=3;local S=8;C.DEFAULT_MAX_BYTES=P;C.DEFAULT_TIMEOUT=R;function C.init(a)a=a or{}
H=a.log;D=a.config end;local Z={http=true,https=true}
function C.parseUrl(a)if
type(a)~=N or a==""then return false,"empty URL"end;if#a>2048 then return
false,"URL too long"end;if a:find("[%c]")then return false,
"URL contains control characters"end
local b,d=a:match("^(%a[%w+.-]*)://(.+)$")
if not b then return false,"URL must start with http:// or https://"end;b=b:lower()
if not Z[b]then return false,
"unsupported scheme '"..b.."' (http and https only)"end;local c=d:match("^([^/?#]+)")or""if c==""then
return false,"URL has no host"end;if c:find("@",1,true)then
return false,"URL must not contain credentials"end
local e=c:match("^([^:]+)")or c;return true,b,e:lower()end
function C.hostOf(a)local b,d,c=C.parseUrl(a)if not b then return nil end;return c end
local function I()local a=O.list(W)()if not a then return nil end;local b,c=pcall(O.proxy,a)if not
b then return nil end;return c,a end
function C.status()
local a={present=false,http=false,tcp=false,enabled=C.isEnabled(),addr=nil,reason=nil}local b,c=I()if not b then a.reason=X;return a end;a.present=true;a.addr=
c and c:sub(1,8)or nil
a.http=(b.isHttpEnabled and
select(2,pcall(b.isHttpEnabled)))==true;a.tcp=
(b.isTcpEnabled and select(2,pcall(b.isTcpEnabled)))==true
if
not a.enabled then a.reason="disabled on this machine (config: internet = false)"elseif not a.http then
a.reason="the server has HTTP disabled for internet cards"end;return a end;function C.available()local a=C.status()
return a.present and a.http and a.enabled end
function C.isEnabled()if not D or not D.get then
return true end;local a=D.get(W)if a==nil then return true end
return a~=false and
a~="false"and a~="off"and a~=0 end
local function T(a)
local b=(a and tonumber(a.maxBytes))or
(D and D.get and tonumber(
D.get("internetMaxKB")or 0)*1024)or nil;if not b or b<=0 then b=P end;if b>Q then b=Q end;return math.floor(b)end
local function _(a)
local b=(a and tonumber(a.timeout))or
(D and D.get and tonumber(
D.get("internetTimeout")or 0))if not b or b<=0 then b=R end;return b end
local function J()local b,a=pcall(require,"kernel.process")if
b and a and a.yieldCooperative then a.yieldCooperative()end end
local function U(b,c,a)a=a or{}local n,o=C.parseUrl(b)if not n then return false,o end
local g=C.status()if not g.present then return false,X end
if not g.enabled then return false,g.reason end
if not g.http then return false,g.reason or"HTTP is not available"end;local h=I()if not h or not h.request then
return false,"internet card has no HTTP support"end;local k=T(a)local i=_(a)
local p,e,q=pcall(h.request,b,a.body,a.headers,a.method)
if not p then return false,"request failed: "..tostring(e)end
if not e then return false,tostring(q or"request refused")end;local d={bytes=0}local l=false;local function f()if not l then l=true
pcall(function()e.close()end)end end
local function r()if d.status or
not e.response then return end;local t,s,u,v=pcall(e.response)
if t and s then d.status=
tonumber(s)or s;d.message=u;d.headers=v end end;local m=G.uptime()+i;local j=0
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
if not c(s)then f()return false,"write failed while saving the response",d end;m=G.uptime()+i else J()end;j=j+1;if j%S==0 then J()end;if G.uptime()>m then f()return false,
"timed out after "..i.."s with no data",d end end end
function C.get(a,b)local c={}
local e,f,d=U(a,function(g)c[#c+1]=g;return true end,b)if not e then return nil,f,d end;return table.concat(c),nil,d end
function C.download(c,a,b)
local d=
(type(b)=="table"and type(b.fs)=="table"and b.fs)or(_G._TOS and _G._TOS.fs)or
require("kernel.fs")
if type(a)~=N or a==""then return false,"no destination path"end;local e=a..".part"pcall(d.remove,e)local h,f={},0;local m=8*1024;local j=false
local function k()if
f==0 then return true end;local p=table.concat(h)h,f={},0;local o=false;if d.appendFile then
o=d.appendFile(e,p)end;if not o then j=true end;return o and true or false end
local i,l,g=U(c,function(o)h[#h+1]=o;f=f+#o;if f>=m then return k()end;return true end,b)
if i then if not k()then i,l=false,"write failed"end end
if not i or j then pcall(d.remove,e)return false,l or"write failed",g end;pcall(d.remove,a)local n=d.rename and d.rename(e,a)
if not n then
local o=d.readFile(e)
if not o or not d.writeFile(a,o)then pcall(d.remove,e)return false,
"could not finalize "..a,g end;pcall(d.remove,e)end;if H then
H.info(W,string.format("Downloaded %d bytes to %s",(g and g.bytes)or 0,a))end;return true,nil,g end
function C.socket(b,a)local c=C.status()if not c.present then return nil,X end;if not c.enabled then return nil,
c.reason end;if not c.tcp then
return nil,"the server has TCP sockets disabled for internet cards"end;local d=I()
if
not d or not d.connect then return nil,"internet card has no TCP support"end;local f=tostring(b)..
(a and(":"..tostring(a))or"")
local g,e,h=pcall(d.connect,f)if not g then return nil,tostring(e)end;if not e then return nil,
tostring(h or"connection refused")end;return e end;local V=15;local aa=2;local ab=192;local K=0
local function L()local d,a=pcall(require,"kernel.net")
if not
(d and type(a)==
"table"and a.send and a.on)then return nil,"no network"end;local b=a.getProtocol and a.getProtocol()if not(b and b.TYPE and
b.TYPE.WEB_REQ)then
return nil,"this TOS has no WEB_REQ packet type"end
local c=a.getTrust and a.getTrust()if not(c and c.getLevel and c.LEVEL)then
return nil,"no trust manager"end;return a,b,c end;local function E(b)return tostring(b):sub(1,8)end
local function F(a,c,b,d,e,f)K=K+1
d.req_id=K;local g
local i=a.on(c.TYPE.WEB_RES,function(j,k)if k~=b or g then return end
local l=type(j)=="table"and j.payload;if
type(l)=="table"and l.req_id==d.req_id and(not e or e(l))then g=l end end)
local h=a.send(b,c.makePacket(c.TYPE.WEB_REQ,d,{to=b}))if h~=false and a.waitFor then
a.waitFor(function()return g~=nil end,f or V)end
pcall(a.off,c.TYPE.WEB_RES,i)
if h==false then return nil,"could not send to proxy "..E(b)end
if not g then return nil,Y..E(b).." did not answer"end;return g end
local function M(b,a)a=tostring(a)
if a=="denied"then return Y..
E(b).." refused this machine (does it trust this one?)"end;if a:find("^host_not_allowed")then return
a.." (allowlist of proxy "..E(b)..")"end;return a end
function C.proxyStatus(a,b)local d,e,f=L()if not d then return nil,e end
local c,g=F(d,e,a,{op="status"},nil,b or V)if not c then return nil,g end;if c.err then return nil,M(a,c.err)end;c.trusted=
f.getLevel(a)>=f.LEVEL.TRUSTED;return c end
function C.proxies(a)local d,e,b=L()if not d then return nil,e end;local c={}
for g,f in ipairs(
b.listPeers and b.listPeers()or{})do
if
(tonumber(f.level)or-1)>=b.LEVEL.TRUSTED then
local h=C.proxyStatus(f.address,a or 2)
if h then
c[#c+1]={address=f.address,hostname=f.hostname,has_card=h.has_card,allow_count=h.allow_count,cache_entries=h.cache_entries,public=h.public}end end end;return c end
function C.viaProxy(a,b,c)
if type(a)~=N or a==""then return nil,"no proxy given"end;local e,f,j=L()if not e then return nil,f end
if j.getLevel(a)<j.LEVEL.TRUSTED then return
nil,
Y..E(a).." is not TRUSTED here (net trust it first)"end;local i=T(c)local d,m=F(e,f,a,{op="fetch",url=b})
if

d and d.err and not
tostring(d.err):find("^host_not_allowed")and
tostring(d.err)~="denied"and not
tostring(d.err):find("^bad_url")and
not tostring(d.err):find("^scheme_not_allowed")then local n=F(e,f,a,{op="cache_get",url=b})if n and not n.err then
n.stale,n.fetch_err=true,d.err;d=n end end;if not d then return nil,m end;if d.err then return nil,M(a,d.err)end
local k,g=
tonumber(d.size)or 0,math.tointeger(tonumber(d.total_chunks))or 0
if k>i then return nil,
string.format("the page is %d KB, over the %d KB limit",k//1024,i//1024)end
if g<1 or g>ab then return nil,"proxy sent a bad chunk count"end;local l,h={},0
for n=1,g do local o,p;for q=0,aa do
o,p=F(e,f,a,{op="chunk",key=d.key,idx=n},function(r)return r.idx==n end)if o then break end end
if not o then return nil,

"page incomplete at chunk "..n.." of "..g..": "..tostring(p)end;if o.err then return nil,M(a,o.err)end;if type(o.data)~=N then return nil,
"proxy sent a chunk with no data"end
h=h+#o.data
if h>i then return nil,"the page grew past the limit while it arrived"end;l[n]=o.data;if n%S==0 then J()end end
return table.concat(l),nil,
{status=200,bytes=h,proxy=a,cached=d.cached==true,stale=d.stale==true,age=tonumber(d.age)or 0,mime=d.mime,fetch_err=d.fetch_err}end;return C