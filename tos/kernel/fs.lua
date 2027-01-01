local D,N,T,E,G="No filesystem","Write failed: ","function","invalid path","number"
local X=require("component")local z={}local B={}local J={}local O=nil;function z.init(a)O=a;B["/"]=O end
function z.normalize(a)if
a==nil or a==""then return"/"end;if type(a)~="string"then return nil end;if
a:find("\0",1,true)then return nil end;a=a:gsub("\\","/")if a:sub(1,1)~="/"then
a="/"..a end;local b={}for d in a:gmatch("[^/]+")do
if d==".."then b[#b]=nil elseif d~="."then b[#b+1]=d end end
local c="/"..table.concat(b,"/")return c end
function z.split(a)a=z.normalize(a)if not a then return nil,nil end
local b,c=a:match("^(.-)([^/]+)$")if not b or b==""then b="/"end;return b,c or""end;function z.join(...)local a={...}
return z.normalize(table.concat(a,"/"))end
function z.mount(a,c,b)a=z.normalize(a)if not a then return false,
"invalid mount path"end;if B[a]then
return false,"Already mounted at "..a end
if a~="/"and z.exists(a)and
not(b and b.over)then
if z.isDirectory(a)then local d=z.list(a)if
type(d)=="table"and#d>0 then
return false,"Refusing to mount over non-empty directory: "..a end else return false,
"Mount path is a file, not a directory: "..a end end;B[a],J[a]=c,nil;return true end;function z.rootProxy()return B["/"]end
function z.unmount(a)a=z.normalize(a)if not a then
return false,E end
if a=="/"then return false,"Cannot unmount root"end;local b=B[a]if b==nil then return false,"Not mounted: "..a end;B[a],J[a]=
nil,true;if type(b)=="table"and type(b.unmount)==T then
pcall(b.unmount)end;return true end;function z.sayGoodbye()
for b,a in pairs(B)do if type(a)=="table"and type(a.unmount)==T then
pcall(a.unmount)end end end
local function A(a)
a=z.normalize(a)if not a then return nil end;local c="/"local d=1
for e in pairs(B)do if#e>d then
if e=="/"or
(a:sub(1,#e)==e and(
#a==#e or a:sub(#e+1,#e+1)=="/"))then c=e;d=#e end end end;local b=a:sub(d+1)if b==""then b="/"end
if b:sub(1,1)~="/"then b="/"..b end;return B[c],b,c end
local function C(a)a=z.normalize(a)
local b=a and a:match("^/mnt/[^/]+")if not b then return nil end;local d,d,c=A(a)if c~="/"then return nil end
if J[b]or(a~=b and not
z.exists(b))then return"nothing is mounted at "..
b.." (is the disk in?)"end end
local function U(a)a=tostring(a)return
a:find("no such component",1,true)and"the disk was taken out"or a end
local function K(a)local b=z.normalize(a)if not b then return nil end
local c=b=="/"and"/"or b.."/"local d=nil;for e in pairs(B)do
if e~=b and#e>#c and e:sub(1,#c)==c then
local f=e:sub(#c+1):match("^[^/]+")if f then d=d or{}d[f.."/"]=true end end end;return d end
function z.exists(a)local b,d=A(a)if not b then return false end;local e,c=pcall(b.exists,d)if e and c then return
c end;return K(a)~=nil end
function z.isDirectory(a)local b,d=A(a)if not b then return false end
local e,c=pcall(b.isDirectory,d)if e and c then return c end;return K(a)~=nil end
function z.list(a)local d,e=A(a)if not d then return{},D end;local g,b,c=pcall(d.list,e)if not g then
b,c={},tostring(b)elseif type(b)~="table"then b={}end;local f=K(a)
if f then if c and not
select(2,pcall(d.exists,e))then c=nil end;local h,j={},{}for l,k in
ipairs(b)do h[#h+1]=k
j[(tostring(k):gsub("/$",""))]=true end;local i={}
for k in pairs(f)do if not
j[(k:gsub("/$",""))]then i[#i+1]=k end end;table.sort(i)for l,k in ipairs(i)do h[#h+1]=k end;return h,c end;return b,c end
function z.makeDirectory(a)local c=z.normalize(a)if not c then return false,E end;if c=="/"then return false,
"already exists"end;local e=C(c)if e then return false,e end
local b,d="",false
for f in c:gmatch("[^/]+")do b=b.."/"..f
if z.exists(b)then if not z.isDirectory(b)then return false,
"not a directory: "..b end;d=false else
local g,i=A(b)if not g then return false,D end;local j,h=pcall(g.makeDirectory,i)if not j then return false,
tostring(h)end;if h==false then
return false,"could not create "..b end;d=true end end;if not d then return false,"already exists"end;return true end
function z.remove(a)a=z.normalize(a)if not a then return false,E end;if B[a]then return false,
"Cannot delete a mount point (use umount)"end;local b,d=A(a)if
not b then return false,D end;local e,c,f=pcall(b.remove,d)if not e then
return false,tostring(c)end;return c,f end
function z.sameFile(c,d)local b,e=A(c)local h,f=A(d)if not b or b~=h then return false end;if e==f then
return true end;local a,g="",f:gmatch("[^/]+")
for i in e:gmatch("[^/]+")do local j=g()if not j then return
false end
if i~=j then
for o,n in ipairs({i,j})do
local p,q=pcall(b.exists,a.."/"..n)if not(p and q)then return false end end;local m,l=pcall(b.list,a==""and"/"or a)local k={}for o,n in ipairs(m and type(l)==
"table"and l or{})do
k[(n:gsub("/$",""))]=true end
if k[i]and k[j]then return false end end;a=a.."/"..i end;return g()==nil end
function z.rename(a,b)a=z.normalize(a)b=z.normalize(b)
if not a or not b then return false,E end;if B[a]then return false,"Cannot rename a mount point"end
local d=C(b)if d then return false,d end;local c,f=A(a)local g,h=A(b)
if not c then return false,"Source not found"end
if c~=g then return false,"Cannot rename across filesystems"end;local i,e,j=pcall(c.rename,f,h)
if not i then return false,tostring(e)end;return e,j end;function z.size(a)local b,c=A(a)if not b then return 0 end;local d,e=pcall(b.size,c)
return d and e or 0 end
function z.lastModified(a)local b,c=A(a)if not b then
return 0 end;local d,e=pcall(b.lastModified,c)return d and e or 0 end
function z.hostTime()local a="/tmp/.host-time"
if not z.exists("/tmp")then return nil end;local c=pcall(z.writeFile,a,"")if not c then return nil end
local b=z.lastModified(a)pcall(z.remove,a)if type(b)==G and b>978307200000 then return
math.floor(b/1000)end;return nil end;local H=nil
local function P()if H==nil then local b,a=pcall(require,"kernel.process")
H=(b and a and
a.yieldCooperative)and a or false end;if H then
H.yieldCooperative()end end
local function Q(a)local b,e=A(a)if not b then return nil,D end;local g,h=pcall(b.exists,e)if
not g or not h then return nil,"File not found: "..a end
local d,i=b.open(e,"r")if not d then return nil,i end;local c={}
local j,f=pcall(function()repeat local k=b.read(d,4096)
if k then c[#c+1]=k end until not k;return table.concat(c)end)b.close(d)c=nil;if not j then return nil,tostring(f)end;return f end
function z.readFile(a)local d,b=Q(a)if d or
not tostring(b):find("not enough memory",1,true)then return d,b end
local e,c=pcall(require,"kernel.hal")if
e and type(c)=="table"and c.reclaim and c.reclaim()then return Q(a)end;return nil,b end
local function L(a,b,c)local f,d,e=pcall(a.write,b,c)
if not f then return false,tostring(d)end;if d==false or(d==nil and e~=nil)then return false,
tostring(e or"write refused")end;return true end
local function R(a,b,c)local i,d=pcall(a.spaceTotal)local j,e=pcall(a.spaceUsed)if
not(i and j and type(d)==
G and type(e)==G)or d<=0 then return nil end
local k,f=pcall(a.size,b)
local g=d-e+ (k and type(f)==G and f or 0)
if a.roomFor then local m,l=pcall(a.roomFor,b)if m and type(l)==G then g=l end end;local h=c-g;if h<=0 then return nil end;return
string.format("not enough space (%d bytes short); the old file was kept",math.ceil(h))end
local function S(a,b)local c,d=pcall(a.exists,b)return c and d==true end
local function M(a,b)local e,c,d=pcall(a.close,b)
if not e then return false,tostring(c)end
if c==false or(c==nil and d~=nil)then return false,
tostring(d or"could not finish the file")end;return true end
function z.writeFile(b,a)local c,d=A(b)if not c then return false,D end;local g=C(b)
if g then return false,g end;local e=d:match("^(.+)/[^/]+$")
if e and e~=""then
local o,p=pcall(c.isDirectory,e)if not o or not p then pcall(c.makeDirectory,e)end end;local h=S(c,d)
local i=h and type(a)=="string"and R(c,d,#a)if i then return false,N..i end;local f,j=c.open(d,"w")
if not f then return false,j end;local k,l=L(c,f,a)local m,n=M(c,f)
if not(k and m)then
if not h then pcall(c.remove,d)end;return false,N..tostring(l or n)end;return true end
function z.appendFile(a,b)local c,f=A(a)if not c then return false,D end;local e=C(a)
if e then return false,e end;local d,g=c.open(f,"a")if not d then return false,g end;local h,i=L(c,d,b)
local j,k=M(c,d)
if not(h and j)then return false,N..tostring(i or k)end;return true end;local F,I=".tos-tmp",".tos-part"
function z.writeFileAtomic(a,b)a=z.normalize(a)
if not a then return false,E end
if z.isDirectory(a)then return false,"there is a folder with that name"end;local d=z.exists(a)local c=a.. (d and F or I)
local e,f=z.writeFile(c,b)
if not e then pcall(z.remove,c)return false,f or"temp write failed"end
if d then pcall(z.remove,a)if z.exists(a)then pcall(z.remove,c)
return false,"cannot replace target"end end;local g,h=z.rename(c,a)
if not g then if not d then pcall(z.remove,c)end;return false,
"rename failed: "..tostring(h)end;return true end
function z.recoverAtomic(a)local b,c=0,0
for e,d in ipairs(a or{})do d=z.normalize(d)
if d then local f=d..F
if z.exists(f)then if
z.exists(d)then pcall(z.remove,f)c=c+1 else local g,h=pcall(z.rename,f,d)
if g and h then b=b+1 end end end end end;return b,c end
function z.setAside(a)local b=1
while b<100 do
local c=a..".bad".. (b>1 and b or"")if not z.exists(c)then local d,e=z.rename(a,c)if d then return c end;return nil,
e or"the disk refused"end
b=b+1 end;return nil,"there are too many already"end;local V=300
function z.sweepAtomic(a,b)local d,c,e=0,0,0
local function f(g)e=e+1;if e>V then return end
for i,h in ipairs(z.list(g))do
if h:sub(-1)==
"/"then if b then f(z.join(g,h))end elseif
#h>#F and h:sub(-#F)==F then
local j,k=z.recoverAtomic({z.join(g,h:sub(1,-#F-1))})d,c=d+j,c+k elseif#h>#I and h:sub(-#I)==I then
pcall(z.remove,z.join(g,h))c=c+1 end end end;for h,g in ipairs(a)do f(g)end;return d,c end;local W=4096
function z.copyFile(a,b)a=z.normalize(a)b=z.normalize(b)if not a or not b then
return false,E end;if a==b then return true end;local j=C(b)
if j then return false,j end;local d,h=A(a)local c,e=A(b)if not d or not c then return false,D end
local m,n=pcall(d.exists,h)
if not m or not n then return false,"File not found: "..a end;if z.sameFile(a,b)then return false,
a.." and "..b.." are the same file"end;local k=S(c,e)if k then
local v,t=pcall(d.size,h)local u=v and type(t)==G and R(c,e,t)
if u then return false,u end end
local f=e:match("^(.+)/[^/]+$")
if f and f~=""then local t,u=pcall(c.isDirectory,f)if not t or not u then
pcall(c.makeDirectory,f)end end;local g,o=d.open(h,"r")if not g then return false,o end
local i,p=c.open(e,"w")if not i then pcall(d.close,g)return false,p end
local l,q=pcall(function()while true do
local t=d.read(g,W)if not t then return end;local u,v=L(c,i,t)
if not u then error(tostring(v),0)end;P()end end)pcall(d.close,g)local r,s=M(c,i)
if not(l and r)then if not k then
pcall(c.remove,e)end;return false,U(l and N..s or q)end;return true end
function z.isWithin(b,a)b,a=z.normalize(b),z.normalize(a)
if not b or not a then return false end
if a=="/"or b==a or b:sub(1,#a+1)==a.."/"then return true end;local e,d=a:gsub("/","")
local c=b:match("^".. ("/[^/]+"):rep(d))return c~=nil and z.sameFile(c,a)end
function z.copy(a,b)a=z.normalize(a)b=z.normalize(b)
if not a or not b then return false,E end;if z.isDirectory(a)then return z.copyRecursive(a,b)end;return
z.copyFile(a,b)end
function z.copyRecursive(a,b)a=z.normalize(a)b=z.normalize(b)
if not a or not b then return false,E end
if not z.exists(a)then return false,"Source not found: "..a end;if not z.isDirectory(a)then return z.copy(a,b)end
if
z.isWithin(b,a)then return false,"Cannot copy a directory into itself"end;local e=C(b)if e then return false,e end
if not z.exists(b)then
local h,i=z.makeDirectory(b)if not h then
return false,"Cannot create directory: "..tostring(i)end end;local f,g=z.list(a)if not f or g then return false,
"Cannot list "..a..": "..tostring(g)end;local d,c=0,0
for i,h in
ipairs(f)do P()local j=h:match("^(.-)/?$")or h
if j~=""then local k=z.join(a,j)
local l=z.join(b,j)
if z.isDirectory(k)then local m,n=z.copyRecursive(k,l)
if m then d=d+1 else c=c+1 end else if z.copyFile(k,l)then d=d+1 else c=c+1 end end end end;if c>0 then
return false,string.format("Copied %d items, %d failed",d,c)end;return true end
function z.open(b,a)local c,f=A(b)if not c then return nil,D end;local e=
a and not a:find("r",1,true)and C(b)if e then return nil,e end
local d,g=c.open(f,a or"r")if not d then return nil,g end
return
{handle=d,proxy=c,read=function(i,h)return c.read(d,h or 4096)end,write=function(i,h)return
c.write(d,h)end,close=function(h)return c.close(d)end,seek=function(j,h,i)
return c.seek(d,h,i)end}end
function z.spaceTotal(a)local b=A(a or"/")if not b then return 0 end
local c,d=pcall(b.spaceTotal)return c and d or 0 end
function z.spaceUsed(a)local b=A(a or"/")if not b then return 0 end
local c,d=pcall(b.spaceUsed)return c and d or 0 end
function z.spaceFree(a)return z.spaceTotal(a)-z.spaceUsed(a)end
function z.mounts()local a={}
for c,b in pairs(B)do local d="Unnamed"
pcall(function()d=b.getLabel()or"Unnamed"end)local e,f=0,0
pcall(function()e=b.spaceTotal()end)pcall(function()f=b.spaceUsed()end)
local g=nil
if type(b)=="table"and type(b.openHandles)==T then
local i,h=pcall(b.openHandles)if i and type(h)==G then g=h end end
a[#a+1]={mountPoint=c,label=d,address=b.address,total=e,used=f,openFiles=g}end;return a end;return z