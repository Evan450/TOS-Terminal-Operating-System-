local af,ac="string","unknown"local I={}local _=require("computer")
local function V(...)for a=1,select("#",...)do
local c,b=pcall(require,(select(a,...)))if c and b then return b end end end;local O="webproxy"local T=3072;local ag="/var/webproxy.status"local ah="/etc/webproxy.cfg"
local ad={allow_hosts={},max_page=262144,max_per_min=6,cache_ttl=86400,cache_max=524288,cache_read_trust="known",allow_schemes={"http","https"}}I.DEFAULTS=ad;local K,W,L,J,P,Q,M,X,N;local G,Y,S=nil,nil,false;local U={}
function I.loadConfig(a)local b={}for c,d in pairs(ad)do
b[c]=d end;a=a or ah
if K and K.exists and K.exists(a)then
local d=K.readFile(a)local e,c=pcall(W.decode,d or"",{maxBytes=8192})
if e and
type(c)=="table"then for f,g in pairs(c)do b[f]=g end else
L.error(O,"webproxy.cfg does not load; serving nothing until it does")b.allow_hosts={}b.cache_read_trust="trusted"end end;if b.cache_read_trust~=ac and b.cache_read_trust~="known"then
b.cache_read_trust="trusted"end;G=b;return b end;function I.config()return G end
local function ae()local a={}for c,b in ipairs(G.allow_schemes or{})do
a[tostring(b):lower()]=true end;return a end;local function ai(a)local b,c=pcall(Q.getLevel,a)
return b and tonumber(c)or-1 end
local function aj()local a=Q.LEVEL;if G.cache_read_trust==ac then return
a.UNKNOWN end
if G.cache_read_trust=="known"then return a.KNOWN end;return a.TRUSTED end;local function H(a,b)
J.send(a,P.makePacket(P.TYPE.WEB_RES,b,{to=a}))end
local function aa(a,b,c)
L.warn(O,string.format("refused %s: %s",tostring(a):sub(1,8),c))H(a,{req_id=b,err="denied"})end
local function Z(c,a,b)
return
{key=c,size=a.size,mime=a.mime,total_chunks=math.max(1,math.ceil((a.size or 0)/T)),age=math.floor(
b or 0),stale=(b or 0)> (tonumber(G.cache_ttl)or 0)}end
local function ab()if not(K and K.writeFile)then return end
local a=I.status()pcall(K.writeFile,ag,W.encode(a))end
function I.status()
local a=N and N.stats()or{entries=0,used=0,max=0}
local b=M and M.available and M.available()or false
return
{running=S,has_card=b==true,allow_count=# (G and G.allow_hosts or{}),cache_entries=a.entries,cache_used=a.used,cache_max=a.max,cache_read_trust=
G and G.cache_read_trust,public=G and G.cache_read_trust==ac or false}end
local function ak(a)local c,d,b=_.uptime(),U[a]or{},{}for f,e in ipairs(d)do
if c-e<60 then b[#b+1]=e end end;if#b>=
(tonumber(G.max_per_min)or 6)then U[a]=b;return false end
b[#b+1]=c;U[a]=b;return true end;local R={}
function R.status(a,b)local c=I.status()
H(b,{req_id=a.req_id,op="status",has_card=c.has_card,allow_count=c.allow_count,cache_entries=c.cache_entries,public=c.public})end
function R.fetch(b,a)local c,n=X.canonical(b.url,ae())if not c then return
H(a,{req_id=b.req_id,err=n})end
if
not X.allowed(c.host,G.allow_hosts)then return
H(a,{req_id=b.req_id,err="host_not_allowed: "..c.host})end;local d,g=N.lookup(c.key)if d and g<=
(tonumber(G.cache_ttl)or 0)then local p=Z(c.key,d,g)p.req_id=b.req_id
p.cached=true;return H(a,p)end
if
not ak(a)then return
H(a,{req_id=b.req_id,err="rate_limited: "..tostring(G.max_per_min).." fetches a minute"})end
L.info(O,string.format("fetch %s for %s",c.key,tostring(a):sub(1,8)))
local e="/var/webcache/.fetch-"..tostring(math.floor(_.uptime()*1000))local k,h,i=false,"no internet card",nil;if M and M.download then
k,h,i=M.download(c.key,e,{maxBytes=tonumber(G.max_page)})end
if not k then pcall(K.remove,e)pcall(K.remove,
e..".part")if d then local p=Z(c.key,d,g)p.req_id=b.req_id
p.cached,p.stale,p.fetch_err=true,true,tostring(h)return H(a,p)end;return
H(a,{req_id=b.req_id,err=
"fetch_failed: "..tostring(h)})end;local l=i and i.headers or{}
local f=l["Content-Type"]or l["content-type"]if type(f)=="table"then f=f[1]end
local m,o=N.adopt(c.key,e,{host=c.host,mime=f})
if not m then return H(a,{req_id=b.req_id,err=o})end;ab()local j=Z(c.key,m,0)j.req_id=b.req_id;j.cached=false;return H(a,j)end
function R.cache_get(a,b)local c,f=X.canonical(a.url,ae())if not c then return
H(b,{req_id=a.req_id,err=f})end;local e,g=N.lookup(c.key)if not e then
return H(b,{req_id=a.req_id,err=
"not_cached: "..c.key})end;local d=Z(c.key,e,g)d.req_id=a.req_id
d.cached=true;return H(b,d)end
function R.chunk(a,b)local c=math.tointeger(tonumber(a.idx))
if
type(a.key)~=af or not c or c<1 then return
H(b,{req_id=a.req_id,err="bad_request: key and idx"})end;local d=N.lookup(a.key)
if not d then return
H(b,{req_id=a.req_id,key=a.key,idx=c,err="not_cached: "..a.key})end;local e=N.read(a.key,(c-1)*T,T)or""
H(b,{req_id=a.req_id,key=a.key,idx=c,data=e,eof=c*T>= (d.size or
0)})end
function R.cache_list(a,b)
local c,d=N.list(type(a.prefix)==af and a.prefix or"",a.limit)H(b,{req_id=a.req_id,entries=c,truncated=d})end
function I.handle(b,a)if not S then return end
local c=type(b)=="table"and b.payload;if
type(c)~="table"or type(c.op)~=af or not R[c.op]then return end;local d=ai(a)
if d<Q.LEVEL.UNKNOWN then return end
if c.op=="fetch"then if d<Q.LEVEL.TRUSTED then
return aa(a,c.req_id,"fetch below TRUSTED")end;local g,h=pcall(J.verifyPeer,a)
if not
(g and h)then return aa(a,c.req_id,"failed verifyPeer")end elseif d<aj()then return
aa(a,c.req_id,c.op.." below cache_read_trust="..G.cache_read_trust)end;local e,f=pcall(R[c.op],c,a)
if not e then
L.error(O,c.op.." failed: "..tostring(f))H(a,{req_id=c.req_id,err="proxy_error"})end end
function I.start(a)a=a or{}if S then return true end
K=a.fs or V("kernel.fs","filesystem")
W=a.serialize or require("kernel.serialize")
L=a.log or V("kernel.log")or
{info=function()end,warn=function()end,error=function()end}J=a.net or V("kernel.net")
M=a.internet or V("kernel.internet")X=a.url or require("webproxy.url")N=a.cache or
require("webproxy.cache")
if not J then return false,"no_network"end
P=a.protocol or(J.getProtocol and J.getProtocol())
Q=a.trust or(J.getTrust and J.getTrust())
if not(P and P.TYPE and P.TYPE.WEB_REQ)then return false,
"this TOS has no WEB_REQ packet type; update TOS first"end;if not(Q and Q.getLevel and Q.LEVEL)then
return false,"no_trust_manager"end
I.loadConfig(a.config_path)
N.init({fs=K,serialize=W,computer=_,log=L,root=a.cache_root or"/var/webcache",max_bytes=G.cache_max})U={}Y=J.on(P.TYPE.WEB_REQ,I.handle)S=true;if#
(G.allow_hosts or{})==0 then
L.warn(O,"allow_hosts is empty: no fetch will be served (edit /etc/webproxy.cfg)")end;if
G.cache_read_trust==ac then
L.warn(O,"PUBLIC CACHE: every page this proxy fetched is served to anyone in range")end;if not(M and M.available and
M.available())then
L.warn(O,"no internet card: serving the cache only")end;ab()
L.info(O,string.format("up: %d allowed host(s), cache read at %s",
# (G.allow_hosts or{}),G.cache_read_trust))return true end
function I.stop()
if Y~=nil and J and J.off then pcall(J.off,P.TYPE.WEB_REQ,Y)end;Y,S=nil,false;ab()return true end;function I.isRunning()return S end
I._internal={CHUNK=T,rate=function()return U end}return I