local t,q="bad file handle","reserved name"local l={}local m=".cfsdel."l.WHITEOUT=m
local function n(a)
local b,c=a:match("^(.*)/([^/]*)$")if not b then return"",a end;return b,c end;local function o(a)
for b in a:gmatch("[^/]+")do if b:sub(1,#m)==m then return true end end;return false end
function l.new(b,a,c)c=c or{}
local d={}local f,j={},1;d.type="filesystem"
d.address=c.address or("cowfs:"..
tostring(b.address or"?"):sub(1,8))function d.getLabel()return c.label or"overlay"end;function d.spaceTotal()return
a.spaceTotal()end
function d.spaceUsed()return a.spaceUsed()end;function d.isReadOnly()
return a.isReadOnly and a.isReadOnly()or false end
local function g(z)local A,B=n(z)return A.."/"..m..B end;local function y(z)local A=z
while A~=""and A~="/"do if a.exists(g(A))then return true end;A=n(A)end;return false end;local function e(z)return not y(z)and
b.exists(z)==true end
function d.exists(z)if
z=="/"or z==""then return true end;if o(z)then return false end;return
a.exists(z)==true or e(z)end;function d.isDirectory(z)if z=="/"or z==""then return true end;if a.exists(z)then
return a.isDirectory(z)end
return e(z)and b.isDirectory(z)==true end
function d.size(z)if
a.exists(z)then return a.size(z)end;if e(z)then return b.size(z)end;return 0 end;function d.roomFor(z)
return a.spaceTotal()-a.spaceUsed()+ (
a.exists(z)and a.size(z)or 0)end;function d.lastModified(z)if a.exists(z)then return
a.lastModified(z)end
if e(z)then return b.lastModified(z)end;return 0 end
function d.list(z)if not
d.exists(z)then return nil,"no such directory"end;local C
local function D(F)
local G,H=F.list(z)if H or not G then
C=tostring(H or"a disk of the overlay could not list it")end;return ipairs(G or{})end;local B,A,E={},{},{}
if a.exists(z)and a.isDirectory(z)then
for G,F in D(a)do
local H=F:gsub("/$","")if H:sub(1,#m)==m then E[H:sub(#m+1)]=true elseif not B[H]then B[H]=true
A[#A+1]=F end end end;if e(z)and b.isDirectory(z)then
for G,F in D(b)do local H=F:gsub("/$","")if
not E[H]and not B[H]then B[H]=true;A[#A+1]=F end end end
table.sort(A)return A,C end;local function i(z)if a.exists(g(z))and not b.isDirectory(z)then
a.remove(g(z))end end
local function h(z)
local A=n(z)if A==""or A=="/"or a.exists(A)then return end;h(A)if
a.makeDirectory(A)then i(A)end end
local function k(z)local A=n(z)while A~=""and A~="/"do
if d.exists(A)then return not d.isDirectory(A)end;A=n(A)end;return false end
local function w(z)h(z)local A,B=a.open(g(z),"w")if not A then
return false,B or"the overlay's disk is full"end;a.close(A)return true end
function d.makeDirectory(z)if o(z)then return false,q end
if d.exists(z)or k(z)then return false end;h(z)if not a.makeDirectory(z)then return false end;i(z)
return true end
local function x(z)if a.exists(z)or not e(z)then return true end
local A,E=b.open(z,"r")if not A then return nil,E end;h(z)local B,F=a.open(z,"w")if not B then b.close(A)
return nil,F end;local C,D=true,nil;while C do local G=b.read(A,4096)if not G then break end
C,D=a.write(B,G)end;b.close(A)a.close(B)
if not C then
a.remove(z)return nil,D or"the overlay's disk is full"end;return true end
function d.open(z,A)A=A or"r"if o(z)then return nil,q end;local B,C,D
if A:sub(1,1)=="r"then if a.exists(z)then
B=a elseif e(z)then B=b else return nil,z end;C,D=B.open(z,A)else if
d.isDirectory(z)or k(z)then return nil,z end;if A:sub(1,1)=="a"then local F,G=x(z)if
not F then return nil,G end end;h(z)B=a
C,D=a.open(z,A)if C then i(z)end end;if not C then return nil,D end;local E=j;j=j+1;f[E]={fs=B,h=C,path=z}return E end
function d.read(z,A)local B=f[z]if not B then return nil,t end;return B.fs.read(B.h,A)end
function d.write(z,A)local B=f[z]if not B then return nil,t end;return B.fs.write(B.h,A)end
function d.seek(z,A,B)local C=f[z]if not C then return nil,t end;return C.fs.seek(C.h,A,B)end;function d.close(z)local A=f[z]if not A then return false end;f[z]=nil
return A.fs.close(A.h)end
function d.openHandles(z)local A=0;for C,B in pairs(f)do if not z or
B.path==z then A=A+1 end end;return A end
function d.remove(z)if z=="/"or z==""then return false end
if o(z)then return false,q end;local A,B=e(z),a.exists(z)
if A and B and not a.isDirectory(z)then if not
a.rename(z,g(z))then return false end;local C=a.open(g(z),"w")if C then
a.close(C)end;return true end;if A then local C,D=w(z)if not C then return false,D end end;if not B then
return A end;if a.isDirectory(z)then l.wipe(a,z)end;return a.remove(z)==
true end
function d.rename(z,A)if o(z)or o(A)then return false,q end
if not d.exists(z)then return false end;if z==A then return true end
if d.exists(A)or k(A)then return false end
if d.isDirectory(z)then
if e(z)then return false,"cannot rename a directory on the lower layer"end;h(A)return a.rename(z,A)end;local B,C=x(z)if not B then return false,C end;h(A)local D=e(z)if D then B,C=w(z)
if not B then return false,C end end;if not a.rename(z,A)then
if D then a.remove(g(z))end;return false end;i(A)return true end
function d.changes()local z={}
local function A(B)local C=0
for E,D in ipairs(a.list(B)or{})do local G=D:gsub("/$","")
local F=(
B=="/"and""or B:gsub("/$","")).."/"..G;C=C+1
if G:sub(1,#m)==m then local H=n(F)
z[#z+1]={path=H.."/"..G:sub(#m+1),removed=true}elseif a.isDirectory(F)then
if A(F)==0 and not e(F)then z[#z+1]={path=F,dir=true}end else z[#z+1]={path=F}end end;return C end;A("/")
table.sort(z,function(B,C)if B.path==C.path then
return B.removed==true and not C.removed end;return B.path<C.path end)return z end;return d end
function l.wipe(b,a)a=a or"/"
for d,c in ipairs(b.list(a)or{})do local f=c:gsub("/$","")
local e=(
a=="/"and""or a:gsub("/$","")).."/"..f;if b.isDirectory(e)then l.wipe(b,e)end;b.remove(e)end end
function l.unhide(a,b)local c=b;while c~=""and c~="/"do local d,f=n(c)local e=d.."/"..m..f;if a.exists(e)then
a.remove(e)end;c=d end end
function l.sweep(b,c,a)a=a or"/"
for e,d in ipairs(b.list(a)or{})do local f=d:gsub("/$","")
local g=(a=="/"and
""or a:gsub("/$","")).."/"..f
if f:sub(1,#m)==m then local h=(a=="/"and""or a:gsub("/$","")).."/"..f:sub(
#m+1)if not
c.exists(h)then b.remove(g)end elseif b.isDirectory(g)then
l.sweep(b,c,g)end end end
function l.sub(a,b)
local function d(e)if e=="/"or e==""then return b end;return b..
(e:sub(1,1)=="/"and""or"/")..e end
local c={address=tostring(a.address)..":"..b}function c.exists(e)return a.exists(d(e))end;function c.isDirectory(e)return
a.isDirectory(d(e))end
function c.size(e)return a.size(d(e))end;function c.lastModified(e)return a.lastModified(d(e))end;function c.list(e)return
a.list(d(e))end
function c.makeDirectory(e)return a.makeDirectory(d(e))end;function c.remove(e)return a.remove(d(e))end;function c.rename(e,f)return
a.rename(d(e),d(f))end
function c.open(e,f)return a.open(d(e),f)end;c.read,c.write,c.seek,c.close=a.read,a.write,a.seek,a.close
c.spaceTotal,c.spaceUsed=a.spaceTotal,a.spaceUsed;function c.isReadOnly()
return a.isReadOnly and a.isReadOnly()or false end;return c end;l.CONFIG="/etc/overlay.cfg"local u="/tos-overlay"
local function v(a)return u.."/"..
tostring(a.address):sub(1,8)end
local function r(a,b)local c=a.open(b,"r")if not c then return nil end;local d={}while true do
local e=a.read(c,4096)if not e then break end;d[#d+1]=e end
a.close(c)return table.concat(d)end
function l.parseConfig(a)if type(a)~="string"then return nil end
local b=a:match("disk=([%x%-]+)")return b,b~=nil and a:match("reset=1")~=nil end
function l.config(a)return l.parseConfig(r(a,l.CONFIG))end
function l.saveConfig(a,b,c)local d=l.CONFIG..".tmp"local e,f=a.open(d,"w")
if not e then return nil,f end
local g=a.write(e,"disk="..
b.."\n".. (c and"reset=1\n"or""))a.close(e)
if not g then a.remove(d)return nil,"disk full"end;if a.exists(l.CONFIG)then a.remove(l.CONFIG)end;if not
a.rename(d,l.CONFIG)then a.remove(d)
return nil,"could not write "..l.CONFIG end;return true end
function l.boot(a,b,c)local e,f=b,false;if not e then e,f=l.config(a)end
if not e then return nil end;local k,d=pcall(c,e)
if not k or not d then return nil,{missing=e,reset=f}end;local g=v(a)
if not d.exists(g)then d.makeDirectory(g)end;local h=l.sub(d,g)local i=g..".drop"local w=f or d.exists(i)if w then
l.wipe(h)d.remove(i)end
local j=l.new(a,h,{address=a.address,label=a.getLabel and a.getLabel()or nil})return j,{disk=e,reset=f,lower=a,upper=h,root=j,layerDisk=d,mark=i}end
function l.drop(a)local b=a.left
if b then local e=false;for g,f in ipairs(a.root.changes())do
if f.removed or b[f.path]~=
a.upper.size(f.path)then e=true end end
if not e then return true end end;local c,d=a.layerDisk.open(a.mark,"w")
if not c then return nil,d end;a.layerDisk.close(c)return true end
local function s(a,b)local d,c=a.list(b or"/"),0;if not d then return 1 end
for f,e in ipairs(d)do local g=(b or"").."/"..
e:gsub("/$","")if not a.isDirectory(g)or
s(a,g)>0 then c=c+1 else a.remove(g)end end;return c end
local function p(b,a)if a==""or b.isDirectory(a)then return true end;if
not p(b,(n(a)))then return false end;if b.exists(a)then b.remove(a)end
b.makeDirectory(a)return b.isDirectory(a)==true end
function l.merge(a)local b,c,e=a.lower,a.upper,a.root;local d=e.changes()
for g,f in ipairs(d)do
if f.removed then if
b.isDirectory(f.path)then l.wipe(b,f.path)end;if b.exists(f.path)then
b.remove(f.path)end;if b.exists(f.path)then
return nil,"cannot remove "..f.path end elseif f.dir then if not p(b,f.path)then
return nil,"cannot make "..f.path end else local j=r(c,f.path)if not j then return nil,
"cannot read "..f.path end
if
not p(b,(n(f.path)))then return nil,"cannot make the directory of "..f.path end;local i=f.path..
(b.exists(f.path)and".tos-tmp"or".tos-part")
local k,w=b.open(i,"w")if not k then return nil,tostring(w)end;local x=b.write(k,j)
b.close(k)if not x or b.size(i)~=#j then b.remove(i)
return nil,"disk full at "..f.path end;if b.exists(f.path)then
b.remove(f.path)end;if not b.rename(i,f.path)then return nil,
"cannot replace "..f.path end end end;a.left={}
for f=#d,1,-1 do local g=d[f]
if g.removed then local h,i=n(g.path)
c.remove(h.."/"..m..i)elseif e.openHandles(g.path)==0 then c.remove(g.path)end;if not g.removed and c.exists(g.path)then
a.left[g.path]=c.size(g.path)end end;s(c)return#d end;return l