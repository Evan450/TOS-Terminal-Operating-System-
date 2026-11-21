local I,N="no_such_key","string"local w={}local D=3600;local J=86400;local O=".index"local K=192;local P=8
local x,G,E,L;local B,F;local C=0;local H;local y={}local z=0
function w.init(a)a=a or{}
x=a.fs or require("kernel.fs")G=a.computer or require("computer")E=a.serialize or
require("kernel.serialize")L=a.log or
{info=function()end,warn=function()end,error=function()end}
B=(a.root or
"/var/cluster-store"):gsub("/+$","")F=a.capacity or 0;H=a.leaseFn;y,z,C={},0,0;if x.makeDirectory then
pcall(x.makeDirectory,B)end;w.loadIndex()return true end;local function A()return G and G.uptime()or 0 end
function w.validateKey(a)
if
type(a)~=N or a==""then return nil,"invalid_key: empty"end;if#a>K then return nil,"invalid_key: too long"end;if
a:sub(1,1)=="/"then return nil,"invalid_key: absolute"end;if
a:sub(-1)=="/"then return nil,"invalid_key: trailing separator"end;if
a:find("//")then return nil,"invalid_key: empty segment"end;local b={}
for c in
a:gmatch("[^/]+")do
if c==".."or c=="."then return nil,"invalid_key: relative segment"end;if not c:match("^[%w_%-%.]+$")then return nil,
"invalid_key: bad character in '"..c.."'"end
b[#b+1]=c end
if#b<2 then return nil,"invalid_key: needs <namespace>/<path>"end;if#b>P then return nil,"invalid_key: too deep"end;return b end
function w.pathFor(a)local b,c=w.validateKey(a)if not b then return nil,c end;return B.."/"..
table.concat(b,"/")end;function w.indexPath()return B.."/"..O end
function w.saveIndex()if not(x and E)then return false,
"not_initialized"end
local d=E.encode({index=y,used=z})local a,b=w.indexPath(),w.indexPath()..".tmp"local c;if x.writeFile then
c=x.writeFile(b,d)else local e=x.open(b,"w")
if e then e:write(d)e:close()c=true end end;if not c then
return false,"write_failed: index"end;if x.exists and x.exists(a)and x.remove then
pcall(x.remove,a)end
if x.rename then local e,f=x.rename(b,a)if not e then return false,"rename_failed: "..
tostring(f)end end;return true end
function w.loadIndex()y,z={},0
if not
(x and x.exists and x.exists(w.indexPath()))then return true,"cold_start"end
local b=x.readFile and x.readFile(w.indexPath())if not b or b==""then return true,"cold_start"end
local c,a=pcall(E.decode,b,{maxBytes=65536})
if
not c or type(a)~="table"or type(a.index)~="table"then
L.error("cluster.store","index unreadable; refusing to run with an empty one")return false,"decode_failed: index"end;y=a.index;z=tonumber(a.used)or 0;return true,"loaded"end
function w.capacity()if F and F>0 then return F end;if x and x.spaceTotal then
return x.spaceTotal(B)or 0 end;return 0 end;function w.used()return z end;function w.free()
return math.max(0,w.capacity()-z)end
local function Q()if H then return H()end;C=C+1;return
string.format("%04x%02x",(math.floor(A()*
100)+C)%0xFFFF,C%0xFF)end
local function M(a,b)local c=a+ (b or D)local d=A()+J;return c>d and d or c end
function w.evict(a)local b=0;local d=A()for f,e in pairs(y)do
if e.expires_at and e.expires_at<=d then
local g=e.size or 0;if w._delete(f)then b=b+g end end end;if b>= (a or 0)then
return b end;local c={}for f,e in pairs(y)do
c[#c+1]={key=f,at=e.last_access or e.created or 0}end
table.sort(c,function(e,f)
if e.at~=f.at then return e.at<f.at end;return e.key<f.key end)
for f,e in ipairs(c)do if b>= (a or 0)then break end
local g=(y[e.key]or{}).size or 0;if w._delete(e.key)then b=b+g end end;return b end
function w._delete(a)local c=y[a]if not c then return false end;local b=w.pathFor(a)if b and x.exists and
x.exists(b)then pcall(x.remove,b)end;z=math.max(0,
z- (c.size or 0))y[a]=nil;return true end
function w.sweep()local b,a=A(),0
for d,c in pairs(y)do if c.expires_at and c.expires_at<=b then
if w._delete(d)then a=a+1 end end end;if a>0 then w.saveIndex()end;return a end
local function R(a)if type(a)~="table"then return nil end
local b=math.tointeger(a.n)if
not b or b<1 or type(a.writer)~=N or a.writer==""then return nil end;return{n=b,writer=a.writer}end
function w.compareVersions(c,d)if not d then return c and 1 or 0 end;if not c then return-1 end;if c.n~=
d.n then return c.n>d.n and 1 or-1 end;if
c.writer==d.writer then return 0 end
return c.writer>d.writer and 1 or-1 end
function w.versionOf(a)local b=y[a]return b and b.version or nil end
function w.put(a,c,b)b=b or{}local e,n=w.pathFor(a)if not e then return nil,n end;if type(c)~=N then return nil,
"invalid_data: not a string"end;local f;if b.version~=nil then
f=R(b.version)
if not f then return nil,"invalid_version: needs an integer n >= 1 and a writer"end end;local d=y[a]
if
d and f and d.version then local o=w.compareVersions(f,d.version)
if o<0 then return nil,
string.format("stale_version: have %d from %s",d.version.n,tostring(d.version.writer):sub(1,8))elseif o==0 then return
{key=a,lease_id=d.lease_id,expires_at=d.expires_at,size_bytes=d.size,version=d.version,unchanged=true}end end
if d and b.overwrite==false then return nil,"exists: "..a end;local h=#c;local g=h- ((d and d.size)or 0)if g>
w.free()then w.evict(g-w.free())
if g>w.free()then return nil,"out_of_space: need "..g..", free "..
w.free()end end
local l=e:match("(.+)/[^/]+$")
if l and x.makeDirectory then pcall(x.makeDirectory,l)end;local i=e..".tmp"local j
if x.writeFile then j=x.writeFile(i,c)else local o=x.open(i,"w")if o then
o:write(c)o:close()j=true end end;if not j then return nil,"write_failed: "..a end
if x.exists and
x.exists(e)and x.remove then pcall(x.remove,e)end
if x.rename then local o,p=x.rename(i,e)if not o then
return nil,"rename_failed: "..tostring(p)end end;local k=A()
local m=(d and b.keep_lease)and d.lease_id or Q()
y[a]={lease_id=m,expires_at=M(k,b.ttl and b.ttl>0 and b.ttl or D),size=h,created=(
d and d.created)or k,last_access=k,version=f}z=z+g;w.saveIndex()return
{key=a,lease_id=m,expires_at=y[a].expires_at,size_bytes=h,version=y[a].version}end
function w.get(a)local c,e=w.pathFor(a)if not c then return nil,e end;local b=y[a]
if not b then return nil,I end
if not(x.exists and x.exists(c))then y[a]=nil;z=math.max(0,z-
(b.size or 0))return nil,I end
if not b.expires_at or b.expires_at>A()then b.last_access=A()end;local d=x.readFile and x.readFile(c)if d==nil then
return nil,"read_failed: "..a end;return d end;function w.exists(a)return y[a]~=nil end
function w.list(a,b)a=a or""local c={}
for e,d in pairs(y)do if
e:sub(1,#a)==a then
c[#c+1]={key=e,size=d.size,expires_at=d.expires_at,version=d.version}end end
table.sort(c,function(d,e)return d.key<e.key end)
if b and#c>b then local d={}for e=1,b do d[e]=c[e]end;return d,true end;return c,false end
function w.extend(a,b,c)local d=y[a]if not d then return nil,I end
if d.lease_id~=b then return nil,"lease_mismatch"end;d.expires_at=M(A(),c or D)d.last_access=A()w.saveIndex()return
{key=a,expires_at=d.expires_at}end
function w.release(a,b)local c=y[a]if not c then return nil,I end;if c.lease_id~=b then
return nil,"lease_mismatch"end;w._delete(a)w.saveIndex()return
{key=a,released=true}end
function w.stats()local a=0;for b in pairs(y)do a=a+1 end;return
{keys=a,used_bytes=z,capacity_bytes=w.capacity(),free_bytes=w.free(),root=B}end
w._internal={DEFAULT_TTL=D,MAX_LEASE=J,MAX_KEY=K,index=function()return y end,setUsed=function(a)z=a end}return w