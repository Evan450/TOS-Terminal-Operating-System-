local o="string"
local function j()return(_G._TOS and _G._TOS.securefs)or
require("kernel.securefs")end;local k=require("kernel.env")
local p={"/mnt/","/tmp/","/public/","/home/"}
local function q(a)local c=k.read(a,"PATH")or"/usr/bin:/bin"local b={}for d in
c:gmatch("[^:]+")do b[#b+1]=d end;return b end
local function l(a)local e,b,d,c={},nil,nil,1
while c<=#a do local f=a:sub(c,c)
if d then
if f==d then d=nil elseif
f=="\\"and d=='"'and c<#a then c=c+1;b=b..a:sub(c,c)else b=b..f end elseif f=="'"or f=='"'then d,b=f,b or""elseif f=="\\"and c<#a then c=c+1
b=(b or"")..a:sub(c,c)elseif f:match("%s")then if b then e[#e+1]=b;b=nil end elseif f:match("[|<>;&]")then
return nil,
"shell.execute runs one program at a time: no '"..f.."' here"else b=(b or"")..f end;c=c+1 end;if d then return nil,"Unclosed quote in: "..a end;if b then
e[#e+1]=b end;return e end
local function r(...)local c=table.pack(...)local a={}local b={}local d=false
for e=1,c.n do local f=c[e]
if
d or type(f)~=o then a[#a+1]=f elseif f=="--"then d=true elseif f:sub(1,2)=="--"then
local g,h=f:match("^%-%-(.-)=(.*)")if g then b[g]=h else b[f:sub(3)]=true end elseif
f:sub(1,1)=="-"and f~="-"then
for g in f:sub(2):gmatch(".[\128-\191]*")do b[g]=true end else a[#a+1]=f end end;return a,b end
local function m(a)local b={}a.cwd=a.cwd or"/"local c={}
function b.getWorkingDirectory()return a.cwd end;local function d(e)if e:sub(1,1)~="/"then e=a.cwd.."/"..e end;return
j().normalize(e)end
function b.setWorkingDirectory(e)local f=
type(e)==o and d(e)if
not f or not j().isDirectory(f)then return nil,"not a directory"end;a.cwd=f;return true end
function b.resolve(e,f)if type(e)~=o then
error("bad argument #1 (string expected, got "..type(e)..")",2)end;local h=j()local i=d(e)if not f or not i then
return i end
f="."..tostring(f):gsub("^%.","")local g={i}
if not e:find("/",1,true)and e~=""then g={}for t,s in ipairs(q())do
g[#g+1]=h.join(s,e)end;g[#g+1]=i end
for t,s in ipairs(g)do if not h.exists(s)then s=s..f end;if h.exists(s)and
not h.isDirectory(s)then return s end end;return nil,"file not found"end
function b.execute(f,e,...)local g,F=l(tostring(f))if not g then return false,F end;for L=1,8 do
local N=g[1]and c[g[1]]local M=N and l(N)if not M then break end;table.move(g,2,#g,#M+1,M)
g=M end
local u=table.remove(g,1)if not u then return true end
local s=table.pack(table.unpack(g))local function A(L)s.n=s.n+1;s[s.n]=L end;if
e~=nil and type(e)~="table"then A(e)end;for L=1,select("#",...)do
A((select(L,...)))end;local h=b.resolve(u,"lua")if not h then return false,
"Program not found: "..u end
local G=(u:sub(1,1)~="/")
if G then local L=_G._TOS and _G._TOS.users;local M=(L and L.pathKey)and
L.pathKey(h)or h:lower()
for O,N in
ipairs(p)do
if M:sub(1,#N)==N then return false,
"Refusing to run "..h..
" by name, because other ".."users may write there: give its full path"end end end;local B=j().readFile(h)
if not B then return false,"Cannot read: "..h end;local w=a.session;local x=a.caps;local H,y=pcall(require,"kernel.users")
if
not w and H and y and y.currentSession then w=y.currentSession()end;local I,z=pcall(require,"kernel.process")
if
not x and I and z and z.current then local L=z.current()if L and L.caps then x=L.caps end end;local J,i=pcall(require,"kernel.sandbox")if not J or not i then return false,
"Sandbox unavailable"end;local C={}
for L,M in pairs(x or
{["fs.read"]=true,["compat.io"]=true})do C[L]=M end;local t=a.child and a.child()or{}
t.name,t.session,t.caps,t.cwd=h,w,C,a.cwd;local D=i.build(t)local E,K=i.load(B,"="..h,D)if not E then return false,
"Compile error: "..tostring(K)end
local v=table.pack(pcall(E,table.unpack(s,1,s.n)))if i.finish then i.finish(D)end
if not v[1]and i.exitStatus then
local L=i.exitStatus(v[2])if L==true or L==0 then return true end;if L~=nil then return false,
"exited with status "..tostring(L)end end;return table.unpack(v,1,v.n)end;b.parse=r;function b.getAlias(e)return c[e]end;function b.setAlias(e,f)c[e]=f end
function b.aliases()
local e={}for f,g in pairs(c)do e[f]=g end;return pairs(e)end
function b.getPath()return k.read(nil,"PATH")or"/usr/bin:/bin"end;function b.setPath(e)k.setDefault("PATH",e)end;return b end;local n=m({})n._forProgram=m;return n