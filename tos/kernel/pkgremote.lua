
local ag,at,X,Z,Q="could not write ","internet module unavailable","package '","pkgremote","string"local O=require("kernel.fs")
local R=require("kernel.serialize")local N={}local P=nil;local U="/etc/pkg-repos.cfg"local S="/var/pkg/known-repos.cfg"local ah=32
local au=8;local ai="/var/pkg/remote"local ac=128*1024;local av=128*1024;local am=512*1024
local an=64;local ad=function()return false end;local V=nil;local T={}
function N.init(a)a=a or{}P=a.log;if
type(a.validRepoHint)=="function"then ad=a.validRepoHint end;V=
a.compareVersion or V;T=a.noted or T end
local function _()local a,b=pcall(require,"kernel.internet")if a then return b end;return nil end;local function ao(a)return
type(a)==Q and#a<=32 and a:match("^[%w_%-]+$")~=nil end
local function aa(a)if
type(a)~=Q or a==""or#a>64 then return false end;if
#a==1 then return a:match("^%w$")~=nil end;return
a:match("^%w[%w%-]*%w$")~=nil end;N.validPkgName=aa;function N.online()local a=_()
return a~=nil and a.available()==true end
function N.repos()local a={}
if not O.exists(U)then return a end;local b=O.readFile(U)if not b then return a end
local e,c=pcall(R.decode,b,{maxBytes=16384})
if not e or type(c)~="table"then if P then
P.warn(Z,"Corrupt "..U.."; ignoring")end;return a end;local d=_()
for g,f in ipairs(c)do
if type(f)=="table"and ao(f.name)and
type(f.url)==Q then
local h=d and d.hostOf(f.url)or nil
if h then
a[#a+1]={name=f.name,url=(f.url:gsub("/+$","")),host=h,description=type(f.description)==Q and
f.description or nil}elseif P then
P.warn(Z,"Repo '"..tostring(f.name).."' has an unusable URL")end end end;return a end
local function ap(a)local b={}for d,c in ipairs(a)do
b[#b+1]={name=c.name,url=c.url,description=c.description}end;return
O.writeFileAtomic and
O.writeFileAtomic(U,R.encode(b))or O.writeFile(U,R.encode(b))end
function N.addRepo(a,b,c)
if not ao(a)then return false,"invalid repo name (letters, digits, _ and - only)"end;local e=_()if not e then return false,at end;local g,h=e.parseUrl(b)
if not g then return false,h end;local d=N.repos()local f=false
for k,j in ipairs(d)do if j.name==a then
j.url,j.description,f=(b:gsub("/+$","")),c,true end end;if not f then
d[#d+1]={name=a,url=(b:gsub("/+$","")),description=c}end;local i=ap(d)
if not i then return false,ag..U end
if P then P.info(Z,"Repo '"..a.."' -> "..b)end;return true end
function N.removeRepo(a)local d,b,c=N.repos(),{},false;for f,e in ipairs(d)do
if e.name==a then c=true else b[#b+1]=e end end;if not c then
return false,"no such repo: "..tostring(a)end;if not ap(b)then return false,ag..U end
return true end
local function ae()local a={}if not O.exists(S)then return a end;local b=O.readFile(S)if not b then
return a end;local d,c=pcall(R.decode,b,{maxBytes=16384})
if not d or
type(c)~="table"then if P then
P.warn(Z,"Corrupt "..S.."; ignoring")end;return a end
for g,f in ipairs(c)do
if type(f)=="table"and ad(f.url)then local e={}for g,h in ipairs(
type(f.from)=="table"and f.from or{})do if aa(h)then
e[#e+1]=h end end
a[#a+1]={url=(f.url:gsub("/+$","")),from=e}end end;while#a>ah do table.remove(a,1)end;return a end
local function aj(a)local b={}
for e,d in ipairs(a)do b[#b+1]={url=d.url,from=d.from}end;local c=R.encode(b)
if O.writeFileAtomic then return O.writeFileAtomic(S,c)end;return O.writeFile(S,c)end;function N.known()return ae()end
function N.learn(b,a)if type(b)~="table"then return 0 end
local c=ae()local e={}for h,g in ipairs(N.repos())do e[g.url]=true end;local d=0
for h,g in
ipairs(b)do
if ad(g)then local i=(g:gsub("/+$",""))
if not e[i]then local j;for h,k in ipairs(c)do
if k.url==i then j=k;break end end
if not j then j={url=i,from={}}c[#c+1]=j;d=d+1 end;if aa(a)then local k=false;for h,l in ipairs(j.from)do if l==a then k=true end end
if
not k and#j.from<8 then j.from[#j.from+1]=a end end end end end;while#c>ah do table.remove(c,1)end;local f=aj(c)
if not f then return 0,ag..S end;if d>0 and P then
P.info(Z,("Learned %d repo(s) from '%s' (known, not trusted)"):format(d,tostring(a)))end;return d end
function N.forget(a)local b=ae()if a=="all"then if not aj({})then return false,ag..S end
return true,#b end;local c=tonumber(a)
if not c then local d=type(a)==Q and
(a:gsub("/+$",""))or nil;for f,g in ipairs(b)do if
g.url==d then c=f end end end
if not c or not b[c]then return false,
"no known repo "..tostring(a).." (see 'pkg repo list')"end;table.remove(b,c)if not aj(b)then return false,ag..S end
return true,1 end
local function aw(a)if not ad(a)then return nil end;a=(a:gsub("/+$",""))
local f,b=pcall(require,"kernel.crypto")local c=_()
if
not f or type(b)~="table"or type(b.hash)~="function"or not c then return nil end;local e=c.hostOf and c.hostOf(a)
local d=tostring(b.hash(a)or"")
if not e or not d:match("^%x+$")or#d<12 then return nil end
return{name="k"..d:sub(1,12),url=a,host=e,discovered=true}end
local function ax(b,a)local d,e,c={},{},{}for h,g in ipairs(b)do d[g.url]=true end
local function f(g)if
#c>=au or type(g)~=Q then return end;local h=(g:gsub("/+$",""))
if d[h]or e[h]then return end;e[h]=true;local i=aw(h)if i then c[#c+1]=i end end
for h,g in ipairs(type(a)=="table"and a or{})do f(g)end;for h,g in ipairs(ae())do f(g.url)end;return c end
local function aq(a)if type(a)~=Q or a==""then return nil end
if#a>256 then return nil end;if a:find("[%c]")then return nil end
if a:find("\\",1,true)then return nil end;if a:sub(1,1)=="/"then return nil end
if a:find("://",1,true)then return nil end
if a:find("?",1,true)or a:find("#",1,true)then return nil end;if a:find("@",1,true)then return nil end;for b in a:gmatch("[^/]+")do if
b=="."or b==".."then return nil end end;return
(a:gsub("/+","/"))end;local W={}local af={}local ar=64*1024
function N.index(a,b)b=b or{}local d=_()if not d then return nil,at end
if not
b.refresh and W[a.name]then return W[a.name].index end;local e=a.url.."/programs.cfg"local f,g=d.get(e,{maxBytes=ac})if
not f then
return nil,"could not fetch "..e..": "..tostring(g)end
local h,c=pcall(R.decode,f,{maxBytes=ac,maxCost=ar,maxKeys=1024})
if not h or type(c)~="table"then return nil,"repo '"..
a.name.."' returned an index that is not a table"end;W[a.name]={index=c}return c end
function N.clearCache()W={}af={}for a in pairs(T)do T[a]=nil end end;local ak=4096
local function ay(b,a,c)
if not c.refresh and af[a.name]~=nil then return af[a.name]end
local f,g,d=b.get(a.url.."/programs.sig",{maxBytes=ak})local e
if type(f)==Q then local h,i=pcall(R.decode,f,{maxBytes=ak})
e=(h and type(i)==
"table")and f or false else d=type(d)=="table"and d or{}local h=tonumber(d.status)or
tonumber(tostring(g):match("^HTTP (%d%d%d)"))
if
(h and
h>=400 and h<500)or(d.bytes or 0)>ak then e=false else
return nil,"could not ask repo '"..
a.name.."' whether it signs its index: "..
tostring(g).."  [E-501 ERR_NET_NO_ANSWER]"end end;af[a.name]=e;return e end;local function Y(a)return type(a)==Q and a or nil end
local function as(a)
local b={}
for d,c in ipairs(type(a)=="table"and a or{})do local e=
type(c)=="table"and c.name or c;e=type(e)==Q and
e:match("^%S+")if e and aa(e)then b[#b+1]=e end end;return b end
function N.search(a)local b={}
for d,c in ipairs(N.repos())do local e,f=N.index(c,a)
if e then
for h,g in pairs(e)do
if type(h)==Q and
type(g)=="table"and not g.hidden then
local i=as(g.requires)
for j in
pairs(type(g.dependencies)=="table"and g.dependencies or{})do if aa(j)then i[#i+1]=j end end
b[#b+1]={name=h,repo=c.name,description=g.description or g.note,version=g.version,category=Y(g.category),kind=Y(g.kind),author=Y(g.author),requires=i,recommends=as(g.recommends)}end end elseif P then P.warn(Z,tostring(f))end end
table.sort(b,function(c,d)return(c.name or"")< (d.name or"")end)return b end
local function ab(a)
local b=type(a.key)==Q and a.key:lower()or""return
#b==64 and not b:find("[^%x]")and b or nil end
local function al(b,a)local e=W[b.name]
if not e then return T[a]and T[a][b.url]end;local d=e.index[a]return
type(d)=="table"and{version=Y(d.version),key=ab(d)}or nil end
function N.disagreements()local c,a,d,b={},0,N.repos(),{}for e in pairs(T)do b[e]=true end
for f,e in
ipairs(d)do for g in
pairs(W[e.name]and W[e.name].index or{})do b[g]=true end end
for e in pairs(b)do local h,f,g={},nil,false
for j,i in ipairs(d)do local k=al(i,e)if k and k.version then
h[i.url],f=k,f or k.version;g=g or k.version~=f end end;if g and a<64 then c[e],a=h,a+1 end end;return c end
function N.listed(a)local b={}
for d,c in ipairs(N.repos())do local e=al(c,a)if e then
b[#b+1]={repo=c.name,version=e.version,key=e.key}end end;return b end
function N.behind(a)local b,c={},N.listed(a)
for e,d in ipairs(c)do local f;for e,g in ipairs(c)do
if
V and d.version and g.version and
not(d.key and g.key and d.key~=g.key)and
V(g.version,(f or d).version)>0 then f=g end end;if f then
b[
#b+1]={repo=d.repo,version=d.version,newest=f.version,newestRepo=f.repo}end end;return b end
function N.answers(a)local c=N.listed(a)local b=c[1]for e,d in ipairs(c)do
if
V and b.key and d.key==b.key and d.version and
V(d.version,b.version or"0.0.0")>0 then b=d end end
return b and b.repo end
function N.disbelieve(b,a)local d=W[b]if d then d.index[a]=nil end
for e,c in
ipairs(T[a]and N.repos()or{})do if c.name==b then T[a][c.url]=nil end end end
function N.fetch(a,b)b=b or{}if not aa(a)then
return nil,"not a package name: "..tostring(a):sub(1,64)..
"  [E-602 ERR_PKG_BAD_NAME]"end;local g=_()
if not g then return nil,at end;if not g.available()then local t=g.status()return nil,
t.reason or"internet is not available"end
local k=N.repos()
local s=b.discoveredPolicy~=nil and b.discoveredPolicy~="off"local l=s and ax(k,b.hints)or{}
if#k==0 and#l==0 then return nil,
"no remote repositories configured (see 'pkg repo add')"end;local d,c,m;local h={}
local function q(t)local u=ab(t)return

(not b.key or not u or u==b.key)and(not b.wants or b.wants(Y(t.version)))end
for u,t in ipairs(k)do
if not b.repo or t.name==b.repo then local v,x=N.index(t,b)
local w=v and v[a]if type(w)=="table"then local y=q(w)if y or not c then d,c=t,w end;if y then break end elseif not v then
h[#h+1]=tostring(x)end end end
if c and ab(c)and V and not b.repo then
local function v(x,y)return

type(x)=="table"and ab(x)==ab(c)and q(x)and Y(x.version)and V(x.version,
Y(y.version)or"0.0.0")>0 end;local w,t=c,nil
for y,x in ipairs(k)do local z=al(x,a)if v(z,w)then w,t=z,x end end;local u=t and N.index(t,b)
if u and v(u[a],c)then m,d,c=d.name,t,u[a]end end
if not c then for u,t in ipairs(l)do local v,w=N.index(t,b)
if v and type(v[a])=="table"then
d,c=t,v[a]break elseif not v then h[#h+1]=tostring(w)end end end;local n,r
if c then local t,u=ay(g,d,b)if t==nil then return nil,u end
if t then
local w,y=g.get(d.url.."/programs.cfg",{maxBytes=ac})local x,v=false,nil;if type(w)==Q then
x,v=pcall(R.decode,w,{maxBytes=ac,maxCost=ar,maxKeys=1024})end
if not
(x and type(v)=="table")then
return nil,"repo '"..
d.name.."' signs its index, and re-reading it failed: "..
tostring(y or"it did not decode")end;if type(v[a])~="table"then
return nil,X..tostring(a)..
"' is no longer in repo '"..d.name.."''s signed index"end;n,r,c=w,t,v[a]end end
if not c then
local t=X..tostring(a)..
"' is not in any configured repo".. (
#l>0 and(", nor in the "..
#l.." other repo(s) it was pointed to")or"")if#h>0 then
t=t.." ("..table.concat(h,"; ")..")"end
return nil,t.."  [E-601 ERR_PKG_NOT_FOUND]"end;if type(c.files)~="table"then
return nil,X..a.."' declares no files"end
for t,u in pairs(c.files)do
if
type(t)~=Q or type(u)~=Q then
return nil,
X..a..
"' in repo '"..d.name..
"' has a malformed file list (expected { [\"source/path\"] = \"/dest/dir\" }, got "..type(t).." -> "..
type(u)..")"end end;local e=O.join(ai,d.name.."."..a)local o=O.join(e,a)
pcall(O.remove,e)
if
not O.makeDirectory(e)or not O.makeDirectory(o)then return nil,"could not create staging directory "..o end;local function f(t)pcall(O.remove,e)return nil,t end;local p
if n then
p=
O.writeFile(O.join(e,"programs.cfg"),n)and O.writeFile(O.join(e,"programs.sig"),r)else
p=O.writeFile(O.join(e,"programs.cfg"),R.encode({[a]=c}))end
if not p then return f("could not stage the package index")end;local i,j=0,0
for t in pairs(c.files)do local u=aq(t:gsub("^:",""))
if
t:sub(1,1)==":"then return
f(X..
a.."' uses an OPPM directory-copy entry ("..
tostring(t).."); TOS installs a declared file list")end
if not u then if P then
P.warn(Z,"Refused unsafe source path from repo '"..d.name.."': "..tostring(t))end;return
f(X..a..
"' declares an unsafe file path: "..tostring(t))end;i=i+1;if i>an then return
f(X..a.."' exceeds the "..an.."-file limit")end
local y=d.url.."/"..u;local w=O.join(e,u)local v=w:match("^(.*)/[^/]+$")if v and v~=""then
O.makeDirectory(v)end;local z,A,x=g.download(y,w,{maxBytes=av})if not z then
return f(
"downloading "..u..": "..tostring(A))end
j=j+ ((x and x.bytes)or 0)
if j>am then return
f(X..a..
"' exceeds the "..math.floor(am/1024).." KB total limit")end end;if i==0 then return
f(X..a.."' listed no installable files")end;if P then
P.info(Z,string.format("Fetched %s from %s (%d files, %d bytes)",a,d.name,i,j))end;return o,nil,
{repo=d.name,url=d.url,files=i,bytes=j,discovered=
d.discovered and d.url or nil,passed=m,signer=m and ab(c)}end
function N.cleanup(a)if type(a)~=Q then return end;local b=a:match("^("..
ai:gsub("%-","%%-").."/[^/]+)")if b then
pcall(O.remove,b)end end;N.STAGE_ROOT=ai;N.REPO_CFG=U;N.KNOWN_CFG=S;N.MAX_KNOWN=ah;N._safeRepoPath=aq
return N