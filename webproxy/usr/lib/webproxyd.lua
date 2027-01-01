local ah,ai="string","unknown"local N={}local ae=require("computer")
local function _(...)for a=1,select("#",...)
do local c,b=pcall(require,(select(a,...)))
if c and b then return b end end end;local T="webproxy"local Y=3072;local an=8;local ao="/var/webproxy.status"
local ap="/etc/webproxy.cfg"
local aj={allow_hosts={},max_page=262144,max_per_min=6,cache_ttl=86400,cache_max=524288,cache_read_trust="known",allow_schemes={"http","https"}}N.DEFAULTS=aj;local P,aa,Q,O,U,V,R,ab,S;local L,ac,W=nil,nil,false;local Z={}
function N.loadConfig(a)local b={}for c,d in pairs(aj)do
b[c]=d end;a=a or ap
if P and P.exists and P.exists(a)then
local d=P.readFile(a)local e,c=pcall(aa.decode,d or"",{maxBytes=8192})
if e and type(c)==
"table"then for f,g in pairs(c)do b[f]=g end else
Q.error(T,"webproxy.cfg does not load; serving nothing until it does")b.allow_hosts={}b.cache_read_trust="trusted"end end;if b.cache_read_trust~=ai and b.cache_read_trust~="known"then
b.cache_read_trust="trusted"end;L=b;return b end;function N.config()return L end
local function ak()local a={}for c,b in ipairs(L.allow_schemes or{})do
a[tostring(b):lower()]=true end;return a end;local function aq(a)local b,c=pcall(V.getLevel,a)
return b and tonumber(c)or-1 end
local function ar()local a=V.LEVEL;if L.cache_read_trust==ai then return
a.UNKNOWN end
if L.cache_read_trust=="known"then return a.KNOWN end;return a.TRUSTED end
local function M(a,b)
local c,d,e=pcall(O.send,a,U.makePacket(U.TYPE.WEB_RES,b,{to=a}))if c and d~=false then return true end
return false,tostring(c and e or d)end
local function af(a,b,c)
Q.warn(T,string.format("refused %s: %s",tostring(a):sub(1,8),c))M(a,{req_id=b,err="denied"})end
local function al(a,b)
for d,c in
pairs(type(a)=="table"and type(a.headers)=="table"and
a.headers or{})do
if tostring(d):lower()==b then
if type(c)=="table"then c=c[1]end;return type(c)==ah and c or nil end end end
local function ad(c,a,b)
return
{key=c,size=a.size,mime=a.mime,total_chunks=math.max(1,math.ceil((a.size or 0)/Y)),age=math.floor(
b or 0),stale=(b or 0)> (tonumber(L.cache_ttl)or 0)}end
local function ag()if not(P and P.writeFile)then return end
local a=N.status()pcall(P.writeFile,ao,aa.encode(a))end
function N.status()
local a=S and S.stats()or{entries=0,used=0,max=0}
local b=R and R.available and R.available()or false
return
{running=W,has_card=b==true,allow_count=# (L and L.allow_hosts or{}),cache_entries=a.entries,cache_used=a.used,cache_max=a.max,cache_read_trust=
L and L.cache_read_trust,public=L and L.cache_read_trust==ai or false}end
local function as(a)local c,d,b=ae.uptime(),Z[a]or{},{}for f,e in ipairs(d)do
if c-e<60 then b[#b+1]=e end end;if#b>=
(tonumber(L.max_per_min)or 6)then Z[a]=b;return false end
b[#b+1]=c;Z[a]=b;return true end;local X={}
function X.status(a,b)local c=N.status()
M(b,{req_id=a.req_id,op="status",has_card=c.has_card,allow_count=c.allow_count,cache_entries=c.cache_entries,public=c.public})end
function X.fetch(b,a)local c,l=ab.canonical(b.url,ak())if not c then return
M(a,{req_id=b.req_id,err=l})end
if not
ab.allowed(c.host,L.allow_hosts)then return
M(a,{req_id=b.req_id,err="host_not_allowed: "..c.host})end;local d,g=S.lookup(c.key)if d and g<=
(tonumber(L.cache_ttl)or 0)then local n=ad(c.key,d,g)n.req_id=b.req_id
n.cached=true;return M(a,n)end
if
not as(a)then return
M(a,{req_id=b.req_id,err="rate_limited: "..tostring(L.max_per_min).." fetches a minute"})end
Q.info(T,string.format("fetch %s for %s",c.key,tostring(a):sub(1,8)))local e="/var/webcache/.fetch-"..
tostring(math.floor(ae.uptime()*1000))local j,h,f=false,"no internet card",
nil;if R and R.download then
j,h,f=R.download(c.key,e,{maxBytes=tonumber(L.max_page)})end
if not j then pcall(P.remove,e)pcall(P.remove,
e..".part")
if d then local o=ad(c.key,d,g)
o.req_id=b.req_id;o.cached,o.stale,o.fetch_err=true,true,tostring(h)return M(a,o)end;local n=al(f,"location")return
M(a,{req_id=b.req_id,err="fetch_failed: "..tostring(h),status=n and f.status,location=
n and#n<=2048 and n or nil})end
local k,m=S.adopt(c.key,e,{host=c.host,mime=al(f,"content-type")})
if not k then return M(a,{req_id=b.req_id,err=m})end;ag()local i=ad(c.key,k,0)i.req_id=b.req_id;i.cached=false;return M(a,i)end
function X.cache_get(a,b)local c,f=ab.canonical(a.url,ak())if not c then return
M(b,{req_id=a.req_id,err=f})end;local e,g=S.lookup(c.key)if not e then
return M(b,{req_id=a.req_id,err=
"not_cached: "..c.key})end;local d=ad(c.key,e,g)
d.req_id=a.req_id;d.cached=true;return M(b,d)end
local function at(a,c,b)
if type(a.key)~=ah or not b or b<1 then return
M(c,{req_id=a.req_id,err="bad_request: key and idx"})end;local d=S.lookup(a.key)
if not d then return
M(c,{req_id=a.req_id,key=a.key,idx=b,err="not_cached: "..a.key})end;local e,f=S.read(a.key,(b-1)*Y,Y)
if not e then
Q.error(T,"cannot read "..a.key..
": "..tostring(f))return
M(c,{req_id=a.req_id,key=a.key,idx=b,err="read_failed: "..tostring(f)})end;local g=b*Y>= (d.size or 0)
local h,i=M(c,{req_id=a.req_id,key=a.key,idx=b,data=e,n=a.n,eof=g})
if not h and i:lower():find("too large",1,true)then
M(c,{req_id=a.req_id,key=a.key,idx=b,err="too_big_to_send: this part of the page does not fit one packet"})return end;return not g end
function X.chunk(a,b)local c=math.tointeger(tonumber(a.idx))
a.n=math.tointeger(tonumber(a.n))for d=0,math.min(a.n or 1,an)-1 do
if not at(a,b,c and c+d)then return end end end
function X.cache_list(a,b)
local c,d=S.list(type(a.prefix)==ah and a.prefix or"",a.limit)M(b,{req_id=a.req_id,entries=c,truncated=d})end
local function au(a,b)if O.whenVerified then return O.whenVerified(a,b)end
local c,d=pcall(O.verifyPeer,a)return b(c and d)end
local function am(a,b)local c,d=pcall(X[a.op],a,b)
if not c then
Q.error(T,a.op.." failed: "..tostring(d))M(b,{req_id=a.req_id,err="proxy_error"})end end
function N.handle(b,a)if not W then return end
local c=type(b)=="table"and b.payload;if
type(c)~="table"or type(c.op)~=ah or not X[c.op]then return end;local d=aq(a)
if d<V.LEVEL.UNKNOWN then return end
if c.op=="fetch"then if d<V.LEVEL.TRUSTED then
return af(a,c.req_id,"fetch below TRUSTED")end;return
au(a,function(e)if not W then return end;if not e then return
af(a,c.req_id,"failed verifyPeer")end;am(c,a)end)elseif d<ar()then return
af(a,c.req_id,c.op..
" below cache_read_trust="..L.cache_read_trust)end;am(c,a)end
function N.start(a)a=a or{}if W then return true end
P=a.fs or _("kernel.fs","filesystem")
aa=a.serialize or require("kernel.serialize")
Q=a.log or _("kernel.log")or
{info=function()end,warn=function()end,error=function()end}O=a.net or _("kernel.net")
R=a.internet or _("kernel.internet")ab=a.url or require("webproxy.url")S=a.cache or
require("webproxy.cache")
if not O then return false,"no_network"end
U=a.protocol or(O.getProtocol and O.getProtocol())
V=a.trust or(O.getTrust and O.getTrust())
if not(U and U.TYPE and U.TYPE.WEB_REQ)then return false,
"this TOS has no WEB_REQ packet type; update TOS first"end;if not(V and V.getLevel and V.LEVEL)then
return false,"no_trust_manager"end
N.loadConfig(a.config_path)
S.init({fs=P,serialize=aa,computer=ae,log=Q,root=a.cache_root or"/var/webcache",max_bytes=L.cache_max})Z={}ac=O.on(U.TYPE.WEB_REQ,N.handle)W=true;if#
(L.allow_hosts or{})==0 then
Q.warn(T,"allow_hosts is empty: no fetch will be served (edit /etc/webproxy.cfg)")end;if
L.cache_read_trust==ai then
Q.warn(T,"PUBLIC CACHE: every page this proxy fetched is served to anyone in range")end;if not(R and R.available and
R.available())then
Q.warn(T,"no internet card: serving the cache only")end;ag()
Q.info(T,string.format("up: %d allowed host(s), cache read at %s",
# (L.allow_hosts or{}),L.cache_read_trust))return true end
function N.stop()if ac~=nil and O and O.off then
pcall(O.off,U.TYPE.WEB_REQ,ac)end;ac,W=nil,false;ag()return true end;function N.isRunning()return W end
N._internal={CHUNK=Y,rate=function()return Z end}return N