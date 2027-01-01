local ai,P,aj,ak,al="cluster.store","no_storage_node","send_failed","string","timeout"
local as=require("computer")local K={}local Z=10;local T=2101;local ae=128;local am=8;local an=5;local _=3;local M,L,af,N,U,R;local S;local V={}
local function Q(...)for a=1,select("#",...)
do local c,b=pcall(require,(select(a,...)))
if c and b then return b end end end
function K.init(a)a=a or{}M=a.net or Q("kernel.net")N=a.state or
Q("cluster.state")
af=a.serialize or Q("kernel.serialize")
U=a.log or Q("kernel.log","log")or
{info=function()end,warn=function()end,error=function()end}
L=a.protocol or
(M and M.getProtocol and M.getProtocol())or Q("kernel.net.protocol")R=a.placement or Q("cluster.placement")
S=
type(a.pool)=="table"and a.pool or nil;V={}if S and#S>0 and not R then
U.error(ai,"storage_pool is set but cluster.placement is missing; ".."using storage_node_address only")end;return true end
function K.isPool()return S~=nil and#S>0 and R~=nil end
function K.members()if K.isPool()then return R.members(S)end;local a=N and N._data and
N._data.storage_node
if a and a.address then return{a.address}end;return{}end;function K.address()return K.members()[1]end
function K.available()return
K.address()~=nil and M~=nil and L~=nil end
local function O(a,c,d,b,e)if not a then return nil,P end
if not(M and L)then return nil,"no_network"end;local f,i,h=false,nil,nil;local g={}
local function j(m,n)g[#g+1]={t=m,id=M.on(m,n)}end
j(L.TYPE.STORE_PUT_ACK,function(m,n)if n~=a then return end;local o=m.payload or{}
if o.key~=b then return end;f,i=true,o end)
j(L.TYPE.STORE_ERROR,function(m,n)if n~=a then return end;local o=m.payload or{}if
o.key~=nil and o.key~=b then return end;f,h=true,o.reason or"store_error"end)local k,l=M.send(a,L.makePacket(c,d,{to=a}),T)if
k==false then for n,m in ipairs(g)do pcall(M.off,m.t,m.id)end
return nil,
tostring(l):find("too large",1,true)and"too_large"or aj end
if M.waitFor then M.waitFor(function()return
f end,e or Z)end;for n,m in ipairs(g)do pcall(M.off,m.t,m.id)end
if h then return nil,h end;if not f then return nil,al end;return i end
local function aa(a,b,c,d)if not(M and L)then return nil,"no_network"end;local e,f=false,nil
local h=M.on(L.TYPE.STORE_LIST_RES,function(i,j)if
j~=a then return end;local k=i.payload or{}
if(k.prefix or"")~=b then return end;e,f=true,k end)
local g=M.send(a,L.makePacket(L.TYPE.STORE_LIST,{prefix=b,limit=c or ae},{to=a}),T)if g~=false and M.waitFor then
M.waitFor(function()return e end,d or Z)end
pcall(M.off,L.TYPE.STORE_LIST_RES,h)if g==false then return nil,aj end;if not e then return nil,al end;return f.keys or{},
f.truncated end
local function ab(c,d)if not d then return c and 1 or 0 end;if not c then return-1 end;local a,b=
tonumber(c.n)or 0,tonumber(d.n)or 0;if a~=b then
return a>b and 1 or-1 end;if c.writer==d.writer then return 0 end;return

tostring(c.writer)>tostring(d.writer)and 1 or-1 end;K.compareVersions=ab;local function ag(a)
if N and N.sharedRecord then return N.sharedRecord(a)end;return V[a]end
local function W(a,b)if
N and N.setSharedRecord then return N.setSharedRecord(a,b)end;V[a]=b end;local function ao()
if N and N.sharedRecords then return N.sharedRecords()end;return V end
local function ap()local b=M and M.getAddress and
M.getAddress()return
type(b)==ak and b~=""and b or"master"end
local function aq(a)return
tonumber(tostring(a):match("^stale_version: have (%d+)"))end
local function ac(a)local b=K.members()if#b==0 then return nil,P end
if R then return R.targets(a,b)end;return{addrs={b[1]},need=1,ns="other"}end;local function X(a)return tostring(a):sub(1,8)end
function K.put(a,c,b)
b=b or{}if not K.available()then return nil,P end;local e,o=ac(a)
if not e then return nil,o end
local k=(type(c)==ak)and c or af.encode(c)
local i={key=a,data=k,ttl=b.ttl or 0,overwrite=b.overwrite~=false}local d
if e.ns=="shared"then local p=ag(a)
d={n=
((p and tonumber(p.n))or 0)+1,writer=ap(),blob=k,ttl=i.ttl,leases={}}i.version={n=d.n,writer=d.writer}end
local function l()local p,q,t,r,s={},{},{},{},0
for v,u in ipairs(e.addrs)do
local w,x=O(u,L.TYPE.STORE_PUT,i,a)
if w then q[#q+1]=u;t[u]=w.lease_id;p[#p+1]=w else r[#r+1]={addr=u,err=x}s=math.max(s,
aq(x)or 0)end end;return p,q,t,r,s end;local m,g,j,f,n=l()if d and#g<e.need and n>=d.n then d.n=n+1
i.version={n=d.n,writer=d.writer}m,g,j,f=l()end
if d then d.leases=j;W(a,d)end
if#g<e.need then
if not d then for q,r in pairs(j)do
pcall(O,q,L.TYPE.STORE_RELEASE,{key=a,lease_id=r},a)end end;if#e.addrs==1 then
return nil,f[1]and f[1].err or"store_error"end
local p=f[1]and(X(f[1].addr)..
": "..tostring(f[1].err))or"?"return nil,
string.format("%s: %d of %d (%s)",d and"no_quorum"or"replicas_short",#g,e.need,p)end;local h={}for p,q in pairs(m[1])do h[p]=q end
h.members,h.leases,h.replicas=g,j,#g
if#f>0 then h.missed={}for p,q in ipairs(f)do h.missed[p]=q.addr end
U.warn(ai,string.format("%s: %d of %d members took it; %s will catch up",a,
#g,#e.addrs,d and"the rest"or"none"))end;return h end
function K.release(a,b,c)if not K.available()then return nil,P end;return
O(c or K.address(),L.TYPE.STORE_RELEASE,{key=a,lease_id=b},a)end
function K.releaseAll(a,b)local c,d=0,{}
if not K.available()then return 0,{{err=P}}end
for e,f in pairs(b or{})do
local g,h=O(e,L.TYPE.STORE_RELEASE,{key=a,lease_id=f},a)if g then c=c+1 else d[#d+1]={addr=e,err=h}end end;return c,d end
function K.extend(a,b,c,d)if not K.available()then return nil,P end;return
O(d or K.address(),L.TYPE.STORE_LEASE_EXTEND,{key=a,lease_id=b,extend_by=c},a)end
function K.list(a,b)if not K.available()then return nil,P end;a=a or""
local e,c,f={},{},false
for h,g in ipairs(K.members())do local i,j=aa(g,a,b)
if not i then c[#c+1]=g else
f=f or j==true
for h,k in ipairs(i)do local l=e[k.key]
if not l then
e[k.key]={key=k.key,size=k.size,expires_at=k.expires_at,version=k.version,holders={g}}else l.holders[#l.holders+1]=g
if
ab(k.version,l.version)>0 then l.version,l.size,l.expires_at=k.version,k.size,k.expires_at end end end end end;local d={}for h,g in pairs(e)do d[#d+1]=g end
table.sort(d,function(g,h)return g.key<h.key end)return{keys=d,truncated=f,missing=c,incomplete=#c>0}end
function K.repair()local a={repaired=0,failed=0,unreachable={},members=0}if
not K.available()then return a end;local b=ao()if next(b)==nil then return a end
for d,c in
ipairs(K.members())do a.members=a.members+1;local e=aa(c,"shared/",ae,_)
if not e then a.unreachable[
#a.unreachable+1]=c else local f={}for d,g in ipairs(e)do
f[g.key]=g.version or false end
for h,g in pairs(b)do local j={n=g.n,writer=g.writer}
local i=f[h]or nil;local k=ab(j,i)
if k>0 then
local l=O(c,L.TYPE.STORE_PUT,{key=h,data=g.blob,ttl=g.ttl or 0,overwrite=true,version=j},h,_)
if l then a.repaired=a.repaired+1;g.leases=g.leases or{}
g.leases[c]=l.lease_id;W(h,g)else a.failed=a.failed+1 end elseif k<0 and i and
(tonumber(i.n)or 0)> (tonumber(g.n)or 0)then g.n=tonumber(i.n)W(h,g)end end end end
if a.repaired>0 or a.failed>0 then
U.info(ai,string.format("repair: %d sent, %d failed, %d member(s) unreachable",a.repaired,a.failed,
#a.unreachable))end;return a end
function K.dropShared(a)local b=ag(a)if not b then return 0 end
local c=K.releaseAll(a,b.leases or{})W(a,nil)return c end;local ad=4*3600;local ar=3600
local function Y(a,b)return string.format("job-%d/%s",a,b)end
function K.putJob(b,c,a)if not K.available()then return nil,P end
local h,i=ac(Y(b,"all"))if not h then return nil,i end;local d,e,f,g=Y(b,c),0,1,ar
repeat local j=a:sub(f,f+g-1)
local k=
e==0 and#j==#a and d or(d.."/"..e+1)local l,m=false,{}
for o,n in ipairs(h.addrs)do
local p,q=O(n,L.TYPE.STORE_PUT,{key=k,data=j,ttl=ad,overwrite=true},k)l=q=="too_large"and g>400;if l then break end;if not p then return nil,X(n)..
": "..tostring(q)end;m[n]=p.lease_id end
if l then g=g//2;if k==d then K.releaseAll(d,m)end else e,f=e+1,f+#j end until f>#a;return{ref="public://"..d,parts=e,addrs=h.addrs}end
function K.grantResults(a)local b=Q("kernel.crypto")
if not b then return nil,"no_crypto"end;local c=b.salt(32)local d,e=K.putJob(a,"pass",c)
if not d then return nil,e end;return{pass=c,addrs=d.addrs}end
local function ah(b,a,c,d)if not K.available()then return false end
local e=ac(Y(a,"all"))for g,f in ipairs(e and e.addrs or{})do local h={key=Y(a,c),prefix=true}for i,j in pairs(d or
{})do h[i]=j end
M.send(f,L.makePacket(b,h,{to=f}),T)end;return
true end
function K.releaseJob(a,b)return ah(L and L.TYPE.STORE_RELEASE,a,b)end;function K.extendJob(a)return
ah(L and L.TYPE.STORE_LEASE_EXTEND,a,"",{extend_by=ad})end
function K.get(b,a,c)if
not K.available()then return nil,P end;a=a or 1;local g,e,d={},{},a;for h=1,a do g[h]=a>
1 and b.."/"..h or b end
local f="no_such_key"
for i,h in ipairs(c or K.members())do local k,j={},0
while d>0 and j<2 do local o,l={},{}for r=1,a do
if not e[r]and
not k[r]and#l<am then l[#l+1],o[g[r]]=r,r end end;if#l==0 then break end;local n,m=#l,0
local q=M.on(L.TYPE.STORE_LIST_RES,function(r,s)local t=
r.payload or{}local u=s==h and o[t.prefix]
if not u then return end;o[t.prefix],n,m=nil,n-1,m+1
if type(t.data)==ak then e[u],d=t.data,d-1 else k[u],f=true,
X(h)..": no_such_key"end end)
local p=M.send(h,L.makePacket(L.TYPE.STORE_LIST,{prefix=b,data=true,parts=a>1 and l or nil},{to=h}),T)
while p~=false and n>0 do local r=m;if
not M.waitFor(function()return m>r end,an)then break end end;pcall(M.off,L.TYPE.STORE_LIST_RES,q)if n>0 then
f=X(h)..": ".. (
p==false and aj or al)end;j=m==0 and j+1 or 0 end;if d==0 then break end end;if d>0 then return nil,f end;return table.concat(e)end
K._internal={WRITE_PORT=T,RPC_TIMEOUT=Z,JOB_TTL=ad,REPAIR_TIMEOUT=_,rpc=function(...)return O(...)end,listAt=function(...)return aa(...)end}return K