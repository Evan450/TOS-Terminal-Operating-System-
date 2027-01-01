local V,Q,W="cold_start","no_such_key","string"local B={}local H=3600;local R=86400;local X=".index"
local S=192;local Y=8;local C,M,K,N;local G,L;local I=0;local O;local D={}local E=0;local J=false
function B.init(a)a=a or{}C=a.fs or
require("kernel.fs")
M=a.computer or require("computer")
K=a.serialize or require("kernel.serialize")
N=a.log or{info=function()end,warn=function()end,error=function()end}
G=(a.root or"/var/cluster-store"):gsub("/+$","")L=a.capacity or 0;O=a.leaseFn;D,E,I,J={},0,0,false;if C.makeDirectory then
pcall(C.makeDirectory,G)end;local b,c=B.loadIndex()
if not b then return false,
c.." ("..B.indexPath()..
"; to start empty, move that file away)"end;return true end;local function F()return M and M.uptime()or 0 end
function B.validateKey(a)
if
type(a)~=W or a==""then return nil,"invalid_key: empty"end;if#a>S then return nil,"invalid_key: too long"end;if
a:sub(1,1)=="/"then return nil,"invalid_key: absolute"end;if
a:sub(-1)=="/"then return nil,"invalid_key: trailing separator"end;if
a:find("//")then return nil,"invalid_key: empty segment"end;local b={}
for c in
a:gmatch("[^/]+")do
if c==".."or c=="."then return nil,"invalid_key: relative segment"end;if not c:match("^[%w_%-%.]+$")then return nil,
"invalid_key: bad character in '"..c.."'"end
b[#b+1]=c end
if#b<2 then return nil,"invalid_key: needs <namespace>/<path>"end;if#b>Y then return nil,"invalid_key: too deep"end;return b end
function B.pathFor(a)local b,c=B.validateKey(a)if not b then return nil,c end;return G.."/"..
table.concat(b,"/")end;function B.indexPath()return G.."/"..X end
local function T()if
not(C and C.hostTime)then return nil end;local a,b=pcall(C.hostTime)return
a and tonumber(b)or nil end
local function Z(a,b)local c=T()
local d=(c and b)and math.max(0,c-b)or 0
if not a then a=0;for g,f in pairs(D)do
a=math.max(a,tonumber(f.last_access)or 0,tonumber(f.created)or 0)end end;local e=F()-d-a;for g,f in pairs(D)do
for g,h in
ipairs({"expires_at","created","last_access"})do if tonumber(f[h])then f[h]=f[h]+e end end end end
function B.saveIndex()if not(C and K)then return false,"not_initialized"end
local d=K.encode({index=D,used=E,saved_at=F(),saved_real=T()})local b,a=B.indexPath(),B.indexPath()..".tmp"local c,e;if C.writeFile then
c,e=C.writeFile(a,d)else local f=C.open(a,"w")
if f then f:write(d)f:close()c=true end end;if not c then if C.remove then
pcall(C.remove,a)end
return false,"write_failed: index: "..tostring(e)end
if
C.exists and C.exists(b)and C.remove then pcall(C.remove,b)end
if C.rename then local f,g=C.rename(a,b)if not f then
return false,"rename_failed: "..tostring(g)end end;return true end
function B.loadIndex()D,E={},0;local a=B.indexPath()
if not(C and C.exists)then return true,V end
if
C.rename and not C.exists(a)and C.exists(a..".tmp")then pcall(C.rename,a..".tmp",a)end;if not C.exists(a)then return true,V end;local c,d;if C.readFile then
c,d=C.readFile(a)end
if not c then
N.error("cluster.store","cannot read "..a..": "..tostring(d))return false,"read_failed: index: "..tostring(d)end;if c==""then return true,V end
local e,b,f=pcall(K.decode,c,{maxBytes=#c})
if
not e or type(b)~="table"or type(b.index)~="table"then
N.error("cluster.store","index unreadable; refusing to run with an empty one: "..tostring(e and f or b))return false,"decode_failed: index"end;D=b.index;E=tonumber(b.used)or 0
Z(tonumber(b.saved_at),tonumber(b.saved_real))return true,"loaded"end
function B.capacity()if L and L>0 then return L end;if C and C.spaceTotal then
return C.spaceTotal(G)or 0 end;return 0 end;function B.used()return E end;function B.free()
return math.max(0,B.capacity()-E)end
local function _()if O then return O()end;I=I+1;return
string.format("%04x%02x",(math.floor(F()*
100)+I)%0xFFFF,I%0xFF)end
local function P(a,b)local c=a+ (b or H)local d=F()+R;return c>d and d or c end
function B.evict(a)local b=0;local d=F()for f,e in pairs(D)do
if e.expires_at and e.expires_at<=d then
local g=e.size or 0;if B._delete(f)then b=b+g end end end;if b>= (a or 0)then
return b end;local c={}for f,e in pairs(D)do
c[#c+1]={key=f,at=e.last_access or e.created or 0}end
table.sort(c,function(e,f)
if e.at~=f.at then return e.at<f.at end;return e.key<f.key end)
for f,e in ipairs(c)do if b>= (a or 0)then break end
local g=(D[e.key]or{}).size or 0;if B._delete(e.key)then b=b+g end end;return b end
function B._delete(a)local c=D[a]if not c then return false end;local b=B.pathFor(a)if b and C.exists and
C.exists(b)then pcall(C.remove,b)end;E=math.max(0,
E- (c.size or 0))D[a]=nil;return true end
function B.sweep()local b,a=F(),0
for d,c in pairs(D)do if c.expires_at and c.expires_at<=b then
if B._delete(d)then a=a+1 end end end;if a>0 or J then J=not B.saveIndex()end;return a end
local function aa(a)if type(a)~="table"then return nil end
local b=math.tointeger(a.n)if
not b or b<1 or type(a.writer)~=W or a.writer==""then return nil end;return{n=b,writer=a.writer}end
function B.compareVersions(c,d)if not d then return c and 1 or 0 end;if not c then return-1 end;if c.n~=
d.n then return c.n>d.n and 1 or-1 end;if
c.writer==d.writer then return 0 end
return c.writer>d.writer and 1 or-1 end
function B.versionOf(a)local b=D[a]return b and b.version or nil end
function B.put(a,c,b)b=b or{}local e,o=B.pathFor(a)if not e then return nil,o end;if type(c)~=W then return nil,
"invalid_data: not a string"end;local g;if b.version~=nil then
g=aa(b.version)
if not g then return nil,"invalid_version: needs an integer n >= 1 and a writer"end end;local d=D[a]
if
d and g and d.version then local r=B.compareVersions(g,d.version)
if r<0 then return nil,
string.format("stale_version: have %d from %s",d.version.n,tostring(d.version.writer):sub(1,8))elseif r==0 then return
{key=a,lease_id=d.lease_id,expires_at=d.expires_at,size_bytes=d.size,version=d.version,unchanged=true}end end
if d and b.overwrite==false then return nil,"exists: "..a end;local h=#c;local f=h- ((d and d.size)or 0)
if f>
B.free()then B.evict(f-B.free())
if d and not D[a]then d,f=nil,h end;if f>B.free()then return nil,
"out_of_space: need "..f..", free "..B.free()end end;local l=e:match("(.+)/[^/]+$")if l and C.makeDirectory then
pcall(C.makeDirectory,l)end;local i=e..".tmp"local j,m;if C.writeFile then
j,m=C.writeFile(i,c)else local r=C.open(i,"w")
if r then r:write(c)r:close()j=true end end
if not j then if C.remove then
pcall(C.remove,i)end;return nil,
"write_failed: "..a..": "..tostring(m)end
if C.exists and C.exists(e)and C.remove then pcall(C.remove,e)end
if C.rename then local r,s=C.rename(i,e)if not r then
return nil,"rename_failed: "..tostring(s)end end;local k=F()
local n=(d and b.keep_lease)and d.lease_id or _()
D[a]={lease_id=n,expires_at=P(k,b.ttl and b.ttl>0 and b.ttl or H),size=h,created=(
d and d.created)or k,last_access=k,version=g}E=E+f;local p,q=B.saveIndex()if not p then J=true;if not d then B._delete(a)end
return nil,q end;return
{key=a,lease_id=n,expires_at=D[a].expires_at,size_bytes=h,version=D[a].version}end
function B.get(a)local c,e=B.pathFor(a)if not c then return nil,e end;local b=D[a]
if not b then return nil,Q end
if not(C.exists and C.exists(c))then D[a]=nil;E=math.max(0,E-
(b.size or 0))return nil,Q end
if not b.expires_at or b.expires_at>F()then b.last_access=F()end;local d=C.readFile and C.readFile(c)if d==nil then
return nil,"read_failed: "..a end;return d end;function B.exists(a)return D[a]~=nil end
function B.list(a,b)a=a or""local c={}
for e,d in pairs(D)do if
e:sub(1,#a)==a then
c[#c+1]={key=e,size=d.size,expires_at=d.expires_at,version=d.version}end end
table.sort(c,function(d,e)return d.key<e.key end)
if b and#c>b then local d={}for e=1,b do d[e]=c[e]end;return d,true end;return c,false end
function B.extend(a,b,c)local d=D[a]if not d then return nil,Q end
if d.lease_id~=b then return nil,"lease_mismatch"end;d.expires_at=P(F(),c or H)d.last_access=F()B.saveIndex()return
{key=a,expires_at=d.expires_at}end
function B.release(a,b)local c=D[a]if not c then return nil,Q end;if c.lease_id~=b then
return nil,"lease_mismatch"end;B._delete(a)B.saveIndex()return
{key=a,released=true}end
local function U(a,b)local c={}
for d in pairs(D)do if d:sub(1,#a)==a then c[#c+1]=d end end;for e,d in ipairs(c)do b(d,D[d])end
if#c>0 then J=not B.saveIndex()end;return#c end;function B.releasePrefix(a)return U(a,B._delete)end
function B.extendPrefix(a,b)
local c=P(F(),b or H)return
U(a,function(e,d)d.expires_at=math.max(d.expires_at or 0,c)end)end
function B.stats()local a=0;for b in pairs(D)do a=a+1 end;return
{keys=a,used_bytes=E,capacity_bytes=B.capacity(),free_bytes=B.free(),root=G}end
B._internal={DEFAULT_TTL=H,MAX_LEASE=R,MAX_KEY=S,index=function()return D end,setUsed=function(a)E=a end}return B