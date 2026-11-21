local V,J="cluster.store","no_storage_node"local aa=require("computer")
local B={}local N=10;local O=2101;local S=128;local P=3;local C,D,T,E,K,G;local H;local L={}
local function I(...)for a=1,select("#",...)do
local c,b=pcall(require,(select(a,...)))if c and b then return b end end end
function B.init(a)a=a or{}C=a.net or I("kernel.net")E=a.state or
I("cluster.state")
T=a.serialize or I("kernel.serialize")
K=a.log or I("kernel.log","log")or
{info=function()end,warn=function()end,error=function()end}
D=a.protocol or
(C and C.getProtocol and C.getProtocol())or I("kernel.net.protocol")G=a.placement or I("cluster.placement")
H=
type(a.pool)=="table"and a.pool or nil;L={}if H and#H>0 and not G then
K.error(V,"storage_pool is set but cluster.placement is missing; ".."using storage_node_address only")end;return true end
function B.isPool()return H~=nil and#H>0 and G~=nil end
function B.members()if B.isPool()then return G.members(H)end;local a=E and E._data and
E._data.storage_node
if a and a.address then return{a.address}end;return{}end;function B.address()return B.members()[1]end
function B.available()return
B.address()~=nil and C~=nil and D~=nil end
local function F(a,c,d,b,e)if not a then return nil,J end
if not(C and D)then return nil,"no_network"end;local f,i,h=false,nil,nil;local g={}
local function j(l,m)g[#g+1]={t=l,id=C.on(l,m)}end
j(D.TYPE.STORE_PUT_ACK,function(l,m)if m~=a then return end;local n=l.payload or{}
if n.key~=b then return end;f,i=true,n end)
j(D.TYPE.STORE_ERROR,function(l,m)if m~=a then return end;local n=l.payload or{}if
n.key~=nil and n.key~=b then return end;f,h=true,n.reason or"store_error"end)local k=C.send(a,D.makePacket(c,d,{to=a}),O)
if k==false then for m,l in
ipairs(g)do pcall(C.off,l.t,l.id)end;return nil,"send_failed"end
if C.waitFor then C.waitFor(function()return f end,e or N)end;for m,l in ipairs(g)do pcall(C.off,l.t,l.id)end
if h then return nil,h end;if not f then return nil,"timeout"end;return i end
local function Q(a,b,c,d)if not(C and D)then return nil,"no_network"end;local e,f=false,nil
local h=C.on(D.TYPE.STORE_LIST_RES,function(i,j)if
j~=a then return end;local k=i.payload or{}
if(k.prefix or"")~=b then return end;e,f=true,k end)
local g=C.send(a,D.makePacket(D.TYPE.STORE_LIST,{prefix=b,limit=c or S},{to=a}),O)if g~=false and C.waitFor then
C.waitFor(function()return e end,d or N)end
pcall(C.off,D.TYPE.STORE_LIST_RES,h)if g==false then return nil,"send_failed"end
if not e then return nil,"timeout"end;return f.keys or{},f.truncated end
local function R(c,d)if not d then return c and 1 or 0 end;if not c then return-1 end;local a,b=
tonumber(c.n)or 0,tonumber(d.n)or 0;if a~=b then
return a>b and 1 or-1 end;if c.writer==d.writer then return 0 end;return

tostring(c.writer)>tostring(d.writer)and 1 or-1 end;B.compareVersions=R;local function U(a)
if E and E.sharedRecord then return E.sharedRecord(a)end;return L[a]end
local function M(a,b)if E and E.setSharedRecord then return
E.setSharedRecord(a,b)end;L[a]=b end;local function W()
if E and E.sharedRecords then return E.sharedRecords()end;return L end
local function X()local b=C and C.getAddress and
C.getAddress()return
type(b)=="string"and b~=""and b or"master"end;local function Y(a)return
tonumber(tostring(a):match("^stale_version: have (%d+)"))end
local function Z(a)
local b=B.members()if#b==0 then return nil,J end;if G then return G.targets(a,b)end;return
{addrs={b[1]},need=1,ns="other"}end;local function _(a)return tostring(a):sub(1,8)end
function B.put(a,c,b)
b=b or{}if not B.available()then return nil,J end;local e,o=Z(a)
if not e then return nil,o end
local k=(type(c)=="string")and c or T.encode(c)
local i={key=a,data=k,ttl=b.ttl or 0,overwrite=b.overwrite~=false}local d
if e.ns=="shared"then local p=U(a)
d={n=
((p and tonumber(p.n))or 0)+1,writer=X(),blob=k,ttl=i.ttl,leases={}}i.version={n=d.n,writer=d.writer}end
local function l()local p,q,t,r,s={},{},{},{},0
for v,u in ipairs(e.addrs)do
local w,x=F(u,D.TYPE.STORE_PUT,i,a)
if w then q[#q+1]=u;t[u]=w.lease_id;p[#p+1]=w else r[#r+1]={addr=u,err=x}s=math.max(s,
Y(x)or 0)end end;return p,q,t,r,s end;local m,g,j,f,n=l()if d and#g<e.need and n>=d.n then d.n=n+1
i.version={n=d.n,writer=d.writer}m,g,j,f=l()end
if d then d.leases=j;M(a,d)end
if#g<e.need then
if not d then for q,r in pairs(j)do
pcall(F,q,D.TYPE.STORE_RELEASE,{key=a,lease_id=r},a)end end;if#e.addrs==1 then
return nil,f[1]and f[1].err or"store_error"end
local p=f[1]and(_(f[1].addr)..
": "..tostring(f[1].err))or"?"return nil,
string.format("%s: %d of %d (%s)",d and"no_quorum"or"replicas_short",#g,e.need,p)end;local h={}for p,q in pairs(m[1])do h[p]=q end
h.members,h.leases,h.replicas=g,j,#g
if#f>0 then h.missed={}for p,q in ipairs(f)do h.missed[p]=q.addr end
K.warn(V,string.format("%s: %d of %d members took it; %s will catch up",a,
#g,#e.addrs,d and"the rest"or"none"))end;return h end
function B.release(a,b,c)if not B.available()then return nil,J end;return
F(c or B.address(),D.TYPE.STORE_RELEASE,{key=a,lease_id=b},a)end
function B.releaseAll(a,b)local c,d=0,{}
if not B.available()then return 0,{{err=J}}end
for e,f in pairs(b or{})do
local g,h=F(e,D.TYPE.STORE_RELEASE,{key=a,lease_id=f},a)if g then c=c+1 else d[#d+1]={addr=e,err=h}end end;return c,d end
function B.extend(a,b,c,d)if not B.available()then return nil,J end;return
F(d or B.address(),D.TYPE.STORE_LEASE_EXTEND,{key=a,lease_id=b,extend_by=c},a)end
function B.list(a,b)if not B.available()then return nil,J end;a=a or""
local e,c,f={},{},false
for h,g in ipairs(B.members())do local i,j=Q(g,a,b)
if not i then c[#c+1]=g else f=f or j==true
for h,k in
ipairs(i)do local l=e[k.key]
if not l then
e[k.key]={key=k.key,size=k.size,expires_at=k.expires_at,version=k.version,holders={g}}else l.holders[#l.holders+1]=g
if
R(k.version,l.version)>0 then l.version,l.size,l.expires_at=k.version,k.size,k.expires_at end end end end end;local d={}for h,g in pairs(e)do d[#d+1]=g end
table.sort(d,function(g,h)return g.key<h.key end)return{keys=d,truncated=f,missing=c,incomplete=#c>0}end
function B.repair()local a={repaired=0,failed=0,unreachable={},members=0}if
not B.available()then return a end;local b=W()if next(b)==nil then return a end
for d,c in
ipairs(B.members())do a.members=a.members+1;local e=Q(c,"shared/",S,P)
if not e then a.unreachable[
#a.unreachable+1]=c else local f={}for d,g in ipairs(e)do
f[g.key]=g.version or false end
for h,g in pairs(b)do local j={n=g.n,writer=g.writer}
local i=f[h]or nil;local k=R(j,i)
if k>0 then
local l=F(c,D.TYPE.STORE_PUT,{key=h,data=g.blob,ttl=g.ttl or 0,overwrite=true,version=j},h,P)
if l then a.repaired=a.repaired+1;g.leases=g.leases or{}
g.leases[c]=l.lease_id;M(h,g)else a.failed=a.failed+1 end elseif k<0 and i and
(tonumber(i.n)or 0)> (tonumber(g.n)or 0)then g.n=tonumber(i.n)M(h,g)end end end end
if a.repaired>0 or a.failed>0 then
K.info(V,string.format("repair: %d sent, %d failed, %d member(s) unreachable",a.repaired,a.failed,
#a.unreachable))end;return a end;function B.dropShared(a)local b=U(a)if not b then return 0 end
local c=B.releaseAll(a,b.leases or{})M(a,nil)return c end;function B.tasksKey(a,b)return
string.format("job-%d/tasks/assignment-%d",a,b)end;function B.inputsKey(a,b)return
string.format("job-%d/inputs/assignment-%d",a,b)end;function B.resultsPrefix(a)return
string.format("public://job-%d/results/",a)end
B._internal={WRITE_PORT=O,RPC_TIMEOUT=N,REPAIR_TIMEOUT=P,rpc=function(...)return
F(...)end,listAt=function(...)return Q(...)end}return B