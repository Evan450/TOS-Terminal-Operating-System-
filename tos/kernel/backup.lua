local L,E,H,M="backup not initialized","backup","entry ","no session"local z={}
local A="TOSBAK1\0"local I=256;local B=1024*1024;local F=4096
local N={[".trash"]=true,["tmp"]=true}local w=nil;local C=nil;local x=nil;local y=nil
function z.init(a)w=a.securefs;C=a.fs;x=a.crypto;y=a.log end;local function O(a)return string.char(a&0xFF)end
local function J(a)return string.char(a&0xFF,(a>>
8)&0xFF)end
local function D(a)a=math.floor(a)return
string.char(a&0xFF,(a>>8)&0xFF,(a>>16)&0xFF,(a>>24)&0xFF)end;local function P(b,a)return b:byte(a),a+1 end;local function K(b,a)return b:byte(a)|
(b:byte(a+1)<<8),a+2 end;local function G(b,a)
return
b:byte(a)| (b:byte(
a+1)<<8)| (b:byte(a+2)<<16)| (b:byte(a+3)<<24),a+4 end
local function Q(d,a,b,c)local f={}b=b or N;local e=0
local function g(h)if e>=F then
return end;local i=(h=="")and d or(d..h)if
not w.exists(i,a)then return end
if w.isDirectory(i,a)then
if h~=""then e=e+1;f[e]={rel=h,isDir=true}end;local j=w.list(i,a)if type(j)=="table"then
for l,k in ipairs(j)do local m=k:gsub("/$","")if
not b[m]then g(h.."/"..m)end end end else e=e+1
local j=w.size(i,a)or 0
if j>B then if y then
y.warn(E,"Skipping oversized file: "..i.." ("..j.." > "..B..")")end;if c then
c[#c+1]={rel=h,why="larger than "..B.." bytes"}end;e=e-1;return end;f[e]={rel=h,isDir=false,size=j}end end;g("")return f end
local function R(a,c,d,b)local h={}local function f(p)h[#h+1]=p end;local i={}local function e(p)i[#i+1]=p end
local g,j,k=0,0,0
for q,p in ipairs(c)do local r,s
if not p.isDir then r,s=w.readFile(a..p.rel,d)if r==nil then
b[#b+1]={rel=p.rel,why=tostring(
s or"cannot be read")}end end
if p.isDir or r~=nil then g=g+1
e(O(p.isDir and 1 or 0))e(J(#p.rel))e(p.rel)if p.isDir then k=k+1;e(D(0))
e(string.rep("0",64))else j=j+1;e(D(#r))e(r)
e(x and x.hash(r)or string.rep("0",64))end end end;local l=table.concat(i)local m=a
local n=math.floor(
(C.hostTime and C.hostTime())or(os.time and os.time())or 0)f(A)f(D(n))f(D(g))f(J(#m))f(m)local o=x and x.hash(l)or
string.rep("0",64)f(o)f(l)return table.concat(h),
{entries=g,files=j,dirs=k,skipped=b,bytes=0,root=a,created=n,hash=o}end
function z.snapshot(a,b,c)if not w or not C then return false,L end;c=c or{}
local d=c.session or
(_G._TOS and
_G._TOS.users and _G._TOS.users.currentSession())or nil;if not d then return false,M end;a=w.normalize(a)
if a=="/"then return false,
"backup of / is not supported (use the tape package for full images)"end
if not w.exists(a,d)then return false,"source not found: "..a end;if not w.isDirectory(a,d)then
return false,"source is not a directory: "..a end;b=w.normalize(b)
if
w.isDirectory(b,d)then return false,"destination is a directory; pass a file path"end
if b:sub(1,#a+1)==a.."/"then return false,"destination must be outside source"end;local g={}local f=Q(a,d,c.exclude,g)if#f==0 then
return false,"no files to back up under "..a end;if#f>=F then
return false,"tree exceeds "..F.." entries"end;local h,e=R(a,f,d,g)
if e.entries==0 then return false,"nothing under "..a..
" could be read"end;e.bytes=#h;local i,j=w.writeFile(b,h,d)if not i then return false,
"write failed: "..tostring(j)end;if y then
y.info(E,string.format("Snapshot %s -> %s (%d entries, %d bytes)",a,b,e.entries,e.bytes))end;return true,e end
function z.inspect(b,a)if not w then return nil,L end;a=a or{}
local f=
a.session or(_G._TOS and _G._TOS.users and
_G._TOS.users.currentSession())or nil;if not f then return nil,M end;local d=w.readFile(b,f)if not d then
return nil,"cannot read: "..b end;if#d<#A+4+4+2+64 then
return nil,"truncated header"end;if d:sub(1,#A)~=A then
return nil,"bad magic (not a TOS backup)"end;local c=#A+1;local g;g,c=G(d,c)local h;h,c=G(d,c)local e
e,c=K(d,c)if e>I then return nil,"header: root path too long"end
local i=d:sub(c,c+e-1)c=c+e;local j=d:sub(c,c+63)c=c+64
return{magic=A,created=g,entries=h,root=i,metaHash=j,bodyOff=c,size=#d}end
function z.restore(b,a)if not w then return false,L end;a=a or{}
local d=a.session or
(
_G._TOS and _G._TOS.users and _G._TOS.users.currentSession())or nil;if not d then return false,M end;local g,m=z.inspect(b,{session=d})if not g then return false,
m end
local e=w.normalize(a.destRoot or g.root)if e=="/"then return false,"refusing to restore to /"end
if
w.exists(e,d)and not w.isDirectory(e,d)then return false,
"the destination is a file, not a directory: "..e end
if w.exists(e,d)and not a.force then local n=w.list(e,d)
if type(n)=="table"and
#n>0 then return false,
"the destination is not empty: "..e.." (--force writes over it)"end end;if not w.exists(e,d)then w.makeDirectory(e,d)end
local l=w.readFile(b,d)if not l then return false,"cannot read: "..b end
local f=l:sub(g.bodyOff)if x then local n=x.hash(f)
if not x.ctEquals(n,g.metaHash)then return false,
"backup integrity check failed (metaHash mismatch)"end end;local c=1
local i,j,k,h=0,0,0,{}
for n=1,g.entries do
if c>#f then return false,"truncated body at entry "..n end;local s;s,c=P(f,c)local q;q,c=K(f,c)if q>I then
return false,H..n..": path too long"end;local o=f:sub(c,c+q-1)c=c+q
if
o:sub(1,1)~="/"then return false,H..n..": unsafe path "..o end;local r;r,c=G(f,c)
if r>B then return false,H..n..": data too large"end;local t=f:sub(c,c+r-1)c=c+r;local u=f:sub(c,c+63)c=c+64
local p=w.normalize(e..o)
if p~=e and p:sub(1,#e+1)~=e.."/"then return false,H..n..
": path escapes destRoot: "..o end;local v=(s&1)==1
if v then k=k+1
if not w.exists(p,d)then w.makeDirectory(p,d)end else j=j+1;local S=true;if x then S=x.ctEquals(x.hash(t),u)end
if not S then
h[
#h+1]={rel=o,why="its contents do not match their hash"}if y then
y.warn(E,"Skipping entry with bad hash: "..o)end else local T=p:match("^(.+)/[^/]+$")if
T and T~=""and not w.exists(T,d)then local W=""
for X in T:gmatch("[^/]+")do
W=W.."/"..X;if not w.exists(W,d)then w.makeDirectory(W,d)end end end
local V,U=w.writeFile(p,t,d)
if V then i=i+1 else
h[#h+1]={rel=o,why="could not be written: "..tostring(U)}if y then
y.warn(E,"Restore write failed: "..p..": "..tostring(U))end end end end end;if y then
y.info(E,string.format("Restored %d of %d files from %s -> %s",i,j,b,e))end;return true,
{entries=g.entries,files=j,dirs=k,restored=i,skipped=h,destRoot=e}end;return z