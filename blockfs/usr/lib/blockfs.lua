local a_="bad handle"local ae={}ae._VERSION="1.2.3"local aN="TBFS"local aO=1;local am=64;local al=8
local at,an,af=0,1,2;local aP=48;local ao=1
local function ba(a)
local b=a.getSectorSize and a.getSectorSize()or 512
local c=a.getCapacity and a.getCapacity()or(b*1024)b=math.max(64,math.floor(b))
local d=math.floor(c/b)return b,d end;local bb=4
local function aE(d,a,b,c)local f=d.cache;if not f then return end;local g=f.map[a]f.tick=f.tick+1;if g then
g.data,g.used=b,f.tick;if c then g.dirty=true end;return end
if f.n>=bb then local e,h;for j,i in
pairs(f.map)do
if not i.dirty and(not h or i.used<h)then e,h=j,i.used end end
if e then f.map[e]=nil;f.n=f.n-1 end end;f.map[a]={data=b,used=f.tick,dirty=c or nil}f.n=f.n+1 end
local function ai(a,c,d)if c<0 or c>=a.totalBlocks then
error("readBlock out of range: "..tostring(c),2)end;local e=a.cache
if e then local f=e.map[c]if f then e.tick=
e.tick+1;f.used=e.tick;return f.data end end;local b=a.drive.readSector(c+1)
if type(b)~="string"then b=""end
if#b<a.ss then b=b..string.rep("\0",a.ss-#b)end;b=b:sub(1,a.ss)if d~=false then aE(a,c,b)end;return b end
local function aQ(a,c,d)local e,b=a.drive.writeSector(c+1,d)if b then error(b,0)end end
local function bc(a)local b=a.cache;if
not b or not b.dirtyCount or b.dirtyCount==0 then return end;local c={}for d,e in pairs(b.map)do
if e.dirty then c[#c+1]=d end end;table.sort(c)for e,d in ipairs(c)do local f=b.map[d]
aQ(a,d,f.data)f.dirty=nil end;b.dirtyCount=0 end
local function ax(a,b)a.batchDepth=(a.batchDepth or 0)+1
local d,c,e=pcall(b)a.batchDepth=a.batchDepth-1
if a.batchDepth<=0 then a.batchDepth=0;bc(a)end;if not d then error(c,0)end;return c,e end
local function ah(a,c,d,e)if c<0 or c>=a.totalBlocks then
error("writeBlock out of range: "..tostring(c),2)end
if#d<a.ss then d=d..
string.rep("\0",a.ss-#d)elseif#d>a.ss then d=d:sub(1,a.ss)end;local b=a.cache
if e and b and(a.batchDepth or 0)>0 then local f=
b.map[c]and b.map[c].dirty;aE(a,c,d,true)if not f then b.dirtyCount=(
b.dirtyCount or 0)+1 end
return end;aQ(a,c,d)
if b and
(c<a.dataStart or(b.map[c]~=nil))then local f=b.map[c]if f and f.dirty then f.dirty=nil
b.dirtyCount=b.dirtyCount-1 end;aE(a,c,d)end end
local function bd(a)local b=(a.label or""):sub(1,32)
return
string.pack("<c4 I1 I2 I4 I4 I4 I4 I4 I4 I4 I4 I4 I4 I1 s2",aN,aO,a.ss,a.totalBlocks,a.bitmapStart,a.bitmapBlocks,a.inodeStart,a.inodeCount,a.inodeBlocks,
a.bootStart or 0,a.bootBlocks or 0,a.dataStart,a.freeBlocks,a.clean and 1 or 0,b)end
local function be(a)
local c,d,b,e,f,g,h,i,j,k,l,m,n,o,p,q=pcall(string.unpack,"<c4 I1 I2 I4 I4 I4 I4 I4 I4 I4 I4 I4 I4 I1 s2",a)if not c or d~=aN then return nil,"not a TBFS volume"end
if b~=aO then return nil,
"unsupported TBFS version "..tostring(b)end
return
{ss=e,totalBlocks=f,bitmapStart=g,bitmapBlocks=h,inodeStart=i,inodeCount=j,inodeBlocks=k,bootStart=l,bootBlocks=m,dataStart=n,freeBlocks=o,clean=(p==1),label=q}end
local function aj(a)
ah(a,0,bd({ss=a.ss,totalBlocks=a.totalBlocks,bitmapStart=a.bitmapStart,bitmapBlocks=a.bitmapBlocks,inodeStart=a.inodeStart,inodeCount=a.inodeCount,inodeBlocks=a.inodeBlocks,bootStart=a.bootStart,bootBlocks=a.bootBlocks,dataStart=a.dataStart,freeBlocks=a.freeBlocks,clean=a.clean,label=a.label}))a.superDirty=false end;local function aF(a)if a.superDirty then aj(a)end end
local function aR(a,b)local c=b;local d=c>>3;local e=a.bitmapStart+ (
d//a.ss)local f=d%a.ss;return e,f, (c&7)end;local function aG(a,b)local c,d,e=aR(a,b)local f=ai(a,c)local g=f:byte(d+1)or 0
return(g>>e)&1 end
local function ay(a,b,c)local g,e,h=aR(a,b)
local f=ai(a,g)local d=f:byte(e+1)or 0;if c==1 then d=d| (1 <<h)else d=d&
(~ (1 <<h)&0xFF)end
ah(a,g,f:sub(1,e)..string.char(d)..f:sub(
e+2),true)end
local function bf(a,b)if a.freeBlocks<=0 then return nil end
local c,e=a.dataStart,a.totalBlocks-1
local function d(g)
if g>=c and g<=e and aG(a,g)==0 then ay(a,g,1)
a.freeBlocks=a.freeBlocks-1;a.allocHint=g;a.superDirty=true;return g end;return nil end;if b and d(b+1)then return b+1 end;local f=a.allocHint or c;for g=f,e do local h=d(g)if h then
return h end end
for g=c,f-1 do local h=d(g)if h then return h end end;return nil end
local function aH(a,c)if c==0 then return end;if aG(a,c)==1 then ay(a,c,0)a.freeBlocks=a.freeBlocks+1
a.superDirty=true end end;local function aS(a,b)local c=a.ss//am;local d=b;local e=a.inodeStart+ (d//c)local f=(d%c)*am;return
e,f end
local function ak(a,b)local g,e=aS(a,b)
local h=ai(a,g)local d=h:sub(e+1,e+am)
local i,j,k,l,m=string.unpack("<I1 I1 I4 I4 I4",d)local f={}local c=15
for p=1,al do f[p]=string.unpack("<I4",d,c)c=c+4 end;local n=string.unpack("<I4",d,c)c=c+4
local o=string.unpack("<I4",d,c)
return{num=b,type=i,flags=j,size=k,mtime=l,blocks=m,direct=f,indirect=n,double=o}end
local function ag(b,a)
local c={string.pack("<I1 I1 I4 I4 I4",a.type,a.flags or 0,a.size or 0,a.mtime or 0,a.blocks or 0)}for h=1,al do
c[#c+1]=string.pack("<I4",a.direct[h]or 0)end
c[#c+1]=string.pack("<I4",a.indirect or 0)c[#c+1]=string.pack("<I4",a.double or 0)
local d=table.concat(c)d=d..string.rep("\0",am-#d)local e,f=aS(b,a.num)
local g=ai(b,e)
ah(b,e,g:sub(1,f)..d:sub(1,am)..g:sub(f+am+1))end;local function au(a)a.blocks,a.size,a.indirect,a.double=0,0,0,0;a.direct={}
for b=1,al do a.direct[b]=0 end end
local function aT(a,b)
for c=ao,a.inodeCount-1 do
local d=ak(a,c)if d.type==at then local e={num=c,type=b,flags=0,mtime=a.now()}au(e)ag(a,e)
return e end end;return nil end;local function aI(a)return a.ss//4 end;local function ar(a,b,c)local d=ai(a,b)return
(string.unpack("<I4",d,c*4+1))end;local function az(a,b,c,d)local e=ai(a,b)
local f=c*4
ah(a,b,e:sub(1,f)..string.pack("<I4",d)..e:sub(f+5),true)end;local function ap(c,d,e,f)local a=c.journal;if a then
a[#a+1]={d,e,f}end end
local function aU(a,b,c,d)local e=aI(a)local function g()
return a.allocHint end
local function f(h)local i=bf(a,h)if i then
b.blocks=(b.blocks or 0)+1;b._dirty=true;ap(a,"blk",i)end;return i end
if c<al then
if b.direct[c+1]==0 and d then
local i=f(c>0 and b.direct[c]~=0 and
b.direct[c]or g())if not i then return nil end;b.direct[c+1]=i;ap(a,"direct",c+1)
return i,true end;local h=b.direct[c+1]return h~=0 and h or nil end;c=c-al
if c<e then
if b.indirect==0 then if not d then return nil end;local i=f(g())
if not i then return nil end;ah(a,i,string.rep("\0",a.ss),true)b.indirect=i
ap(a,"ind")end;local h=ar(a,b.indirect,c)
if h==0 and d then h=f(b.indirect)
if not h then return nil end;az(a,b.indirect,c,h)ap(a,"ptr",b.indirect,c)return h,true end;return h~=0 and h or nil end;c=c-e
if c<e*e then
if b.double==0 then if not d then return nil end;local l=f(g())
if not l then return nil end;ah(a,l,string.rep("\0",a.ss),true)b.double=l
ap(a,"dbl")end;local j,k=c//e,c%e;local h=ar(a,b.double,j)
if h==0 then if not d then return nil end
h=f(b.double)if not h then return nil end
ah(a,h,string.rep("\0",a.ss),true)az(a,b.double,j,h)ap(a,"ptr",b.double,j)end;local i=ar(a,h,k)if i==0 and d then i=f(h)if not i then return nil end;az(a,h,k,i)
ap(a,"ptr",h,k)return i,true end;return
i~=0 and i or nil end;return nil end
local function bg(c,a,b)
for d=#b,1,-1 do local e,f,g=b[d][1],b[d][2],b[d][3]
if e=="blk"then aH(c,f)
a.blocks=a.blocks-1 elseif e=="direct"then a.direct[f]=0 elseif e=="ind"then a.indirect=0 elseif e=="dbl"then a.double=0 else
az(c,f,g,0)end end end
local function aJ(c,a,b)local d=aI(c)local e=a.blocks;local f=0;for g=1,al do if a.direct[g]~=0 then
b(a.direct[g],"data")end end;if a.indirect~=0 then
b(a.indirect,"meta")
for g=0,d-1 do local h=ar(c,a.indirect,g)if h~=0 then b(h,"data")end end end
if a.double~=0 then
b(a.double,"meta")for g=0,d-1 do local h=ar(c,a.double,g)
if h~=0 then b(h,"meta")for i=0,d-1 do local j=ar(c,h,i)if j~=0 then
b(j,"data")end end end end end;return e,f end;local function aK(a,b)
ax(a,function()aJ(a,b,function(c)aH(a,c)end)end)end
local function aV(b,a)
local c={blocks=a.blocks,direct=a.direct,indirect=a.indirect,double=a.double}au(a)ag(b,a)aK(b,c)end
local function aW(b,c,d,a)if d>=c.size then return""end;a=math.min(a,c.size-d)local f={}local e=d;local g=(
c.type==af)
while a>0 do local l=e//b.ss;local h=e%b.ss
local k=aU(b,c,l,false)local i
if k then
i=ai(b,k,g):sub(h+1,h+math.min(a,b.ss-h))else i=string.rep("\0",math.min(a,b.ss-h))end;f[#f+1]=i;local j=#i;if j==0 then break end;e=e+j;a=a-j end;return table.concat(f)end
local function aA(a,b,c,d)local g=#d;local e=a.ss;local f=c;local h={}
local i,j=ax(a,function()a.journal=h
local k,l,m=pcall(function()local o=c//e;local p,q={},{}if g>0 then
for r=o,(c+g-1)//e
do local s,t=aU(a,b,r,true)if not s then return false,"out of space"end;p[r-o+1],q[
r-o+1]=s,t end end;local n=1
while n<=g do local s=f%
e;local u=f//e-o+1;local v=p[u]local r=d:sub(n,n+e-s-1)local t;if
#r==e then t=r elseif q[u]then
t=string.rep("\0",s)..r..string.rep("\0",e-s-#r)else local w=ai(a,v,b.type==af)
t=w:sub(1,s)..r..w:sub(s+#r+1)end
ah(a,v,t)f=f+#r;n=n+#r end;return true end)a.journal=nil;if k and l then return true end;bg(a,b,h)
if not k then error(l,0)end;return false,m end)if not i then return false,j end;if f>b.size then b.size=f end
b.mtime=a.now()return true end
local function aq(a,b)local d=aW(a,b,0,b.size)local e,c,f={},1,0
while c+5 <=#d+1 do local g=d:byte(c)
if g>0 then
local h=
c+g+4 <=#d and string.unpack("<I4",d,c+1+g)
if not h or h<ao or h>=a.inodeCount then return e,false,f end;e[#e+1]={name=d:sub(c+1,c+g),inode=h,off=c-1}
f=c+g+4 end;c=c+1+g+4 end;return e,true,f end;local function aX(a,b)
return string.char(#a)..a..string.pack("<I4",b)end
local function aY(a,b,c)for e,d in ipairs((aq(a,b)))do if d.name==c then
return d.inode,d.off end end;return nil end
local function aB(b,a,c,d)a=ak(b,a.num)if#c>aP then return false,"name too long"end;if aY(b,a,c)then return
false,"exists"end;local h,h,e=aq(b,a)
local f,g=aA(b,a,e,aX(c,d))if not f then return false,g end;a.size=e+#c+5;ag(b,a)return true end
local function av(a,b,c)local d=ak(a,b)local h={}for l,k in ipairs((aq(a,d)))do local m,n=c(k)
if m then h[#h+1]=aX(m,n)end end;local e=table.concat(h)
local f=d.size
if#e>0 and#e<=f and f<=a.ss and d.direct[1]~=0 then
ah(a,d.direct[1],e)d.size,d.mtime=#e,a.now()ag(a,d)return true end
local g={blocks=d.blocks,direct=d.direct,indirect=d.indirect,double=d.double}au(d)local i,j=aA(a,d,0,e)if i then ag(a,d)aK(a,g)return true end;if#e>f then return
false,j end
d.blocks,d.direct,d.indirect,d.double=g.blocks,g.direct,g.indirect,g.double;d.size=f
i,j=aA(a,d,0,e..string.rep("\0",f-#e))if not i then return false,j end;d.size=#e;ag(a,d)return true end
local function aC(a)local b={}
for c in tostring(a or""):gmatch("[^/]+")do if c==".."then b[#b]=nil elseif c~="."and
c~=""then b[#b+1]=c end end;return b end
local function as(a,b)local f=aC(b)local c=ak(a,ao)local d,e=c,nil
for h,g in ipairs(f)do if c.type~=af then
return nil,nil,nil,"not a directory"end;d=c;e=g;local i=aY(a,c,g)if not i then
if h==#f then return nil,d,e end;return nil,nil,nil,"no such path"end
c=ak(a,i)end;return c,d,e end
function ae.plan(b,a)a=a or{}local d,c=ba(b)
if c<8 then return nil,"drive too small for TBFS"end;local i=math.max(1,math.ceil(c/ (d*8)))local n=d*c
local e=math.max(16,math.floor(
n/ (a.inodeRatio or 4096)))local j=d//am;local f=math.max(1,math.ceil(e/j))e=f*j;local g=0
if
a.bootBytes and a.bootBytes>0 then g=math.ceil(a.bootBytes/d)end;local k=1;local l=k+i;local m=l+f;local h=m+g;if h>=c then
return nil,"drive too small for metadata + boot region"end;return
{ss=d,totalBlocks=c,bitmapStart=k,bitmapBlocks=i,inodeStart=l,inodeCount=e,inodeBlocks=f,bootStart=m,bootBlocks=g,dataStart=h,dataBlocks=c-h}end
function ae.blocksFor(b,a)a=a or 512
local c=math.ceil((tonumber(b)or 0)/a)if c<=al then return c end;local e=a//4;local d,f=1,c-al-e;if f>0 then
d=d+1+math.ceil(f/e)end;return c+d end
function ae.format(b,a)a=a or{}local c,f=ae.plan(b,a)if not c then return false,f end
local j,g,d=c.ss,c.totalBlocks,c.dataStart;c.drive,c.freeBlocks,c.clean=b,0,true
c.label=(a.label or"tbfs"):sub(1,32)c.now=a.now or function()return 0 end;c.allocHint=d
c.cache={map={},n=0,tick=0}local h,i=pcall(ah,c,0,"")if not h then return false,i end
for k=1,d-1 do ah(c,k,"")end;c.freeBlocks=g-d
ax(c,function()for k=0,d-1 do ay(c,k,1)end end)local e={num=ao,type=af,flags=0,mtime=c.now()}au(e)ag(c,e)aj(c)
return true end
local function aw(b,a)a=a or{}local d=b.readSector(1)if type(d)~="string"then
return nil,"cannot read drive"end;local c,e=be(d)if not c then return nil,e end
local f={cache={map={},n=0,tick=0},drive=b,ss=c.ss,totalBlocks=c.totalBlocks,bitmapStart=c.bitmapStart,bitmapBlocks=c.bitmapBlocks,inodeStart=c.inodeStart,inodeCount=c.inodeCount,inodeBlocks=c.inodeBlocks,bootStart=c.bootStart,bootBlocks=c.bootBlocks,dataStart=c.dataStart,freeBlocks=c.freeBlocks,clean=c.clean,label=c.label,now=
a.now or function()return 0 end,allocHint=c.dataStart}return f end;local aD,aL=1,2
local function bh(a)local b=0;for c=a.bitmapStart,a.bitmapStart+a.bitmapBlocks-1 do
for d in
ai(a,c):gmatch("[^%z]")do local e=d:byte()while e>0 do e,b=e& (e-1),b+1 end end end;return
a.totalBlocks-b end
function ae.mount(a,b)local c,e=aw(a,b)if not c then return nil,e end
if not c.clean then c.freeBlocks=bh(c)end;c.clean=false;local n,i=pcall(aj,c)
if not n then if not
tostring(i):find("read only",1,true)then return nil,i end;c.locked=i end;local f,j={},1;local g={}local function k(o)o.type,o.flags=at,0;aV(c,o)end
local function l(o)
local p=g[o.num]if p then p.node.flags=aD;ag(c,p.node)else k(o)end end
local function m(o)if o.flags~=aL then return 1 end;local r,q,p=o.num,0,{ao}
while#p>0 do for t,s in
ipairs((aq(c,ak(c,table.remove(p)))))do
if s.inode==r then q=q+1 elseif ak(c,s.inode).type==af then p[#p+1]=s.inode end end end;return q end;local function h(o)local p=select(1,as(c,o))return p end;local d={}
d.address=a.address;d.type="filesystem"function d.getLabel()return c.label end
function d.setLabel(o)if c.locked then
return nil,c.locked end
c.label=tostring(o or""):sub(1,32)aj(c)return c.label end;function d.isReadOnly()return c.locked~=nil end;function d.spaceTotal()return
(c.totalBlocks-c.dataStart)*c.ss end
function d.spaceUsed()return
((
c.totalBlocks-c.dataStart)-c.freeBlocks)*c.ss end;function d.exists(o)return h(o)~=nil end;function d.isDirectory(o)local p=h(o)return
p~=nil and p.type==af end
function d.size(o)local p=h(o)return
(p and p.type==an)and p.size or 0 end
function d.lastModified(o)local p=h(o)return
p and p.mtime>978307200 and p.mtime*1000 or 0 end
function d.list(o)local p=h(o)if not p or p.type~=af then return{}end;local q={}
for s,r in
ipairs((aq(c,p)))do local t=ak(c,r.inode)q[#q+1]=r.name..
(t.type==af and"/"or"")end;return q end
function d.makeDirectory(o)local q=aC(o)if#q==0 then return true end
if c.locked then return false,c.locked end;local p=""
for s,r in ipairs(q)do p=p.."/"..r;local t,u,v=as(c,p)
if t then
if t.type~=af then return false end else if not u or not v then return false end;local w=aT(c,af)if not w then
return false,"no inodes"end;local x,e=aB(c,u,v,w.num)if not x then w.type=at;ag(c,w)
return false,e end end end;aF(c)return true end
function d.remove(o)if c.locked then return false,c.locked end;local p,q,r=as(c,o)if
not p or not q or not r then return false end;local s=m(p)==1
if
p.type==af and s then for v,u in ipairs((aq(c,p)))do
d.remove((o:gsub("/+$","")).."/"..u.name)end end
local t,e=av(c,q.num,function(u)if u.name~=r then return u.name,u.inode end end)if not t then return false,e end;if s then l(p)end;aj(c)return true end
function d.rename(o,p)if c.locked then return false,c.locked end;local q,v,w=as(c,o)if
not q or not w then return false end
if q.type==af then local y,z=aC(o),aC(p)local A=#z>=#y;for B=1,#y do if z[B]~=
y[B]then A=false;break end end;if A and#z==#y then
return true end;if A then return false end end;local r,u,t=as(c,p)if not u or not t then return false end;if
r and r.num==q.num then return true end
if r and r.type==af then return false end;if#t>aP then return false,"name too long"end
local x=r and m(r)==1;local s,e
if u.num==v.num then
s,e=av(c,v.num,function(y)if y.name==w then return t,y.inode end;if y.name~=t then return y.name,
y.inode end end)if not s then return false,e end else
local y=g[q.num]and g[q.num].node or q;y.flags=aL;ag(c,y)
if r then
s,e=av(c,u.num,function(z)
return z.name,z.name==t and q.num or z.inode end)else s,e=aB(c,u,t,q.num)end;if s then
s,e=av(c,v.num,function(z)if z.name~=w then return z.name,z.inode end end)end;y.flags=0;ag(c,y)
if not s then return false,e end end;if x then l(r)end;aj(c)return true end
function d.open(p,o)o=(o or"r"):gsub("b","")if o~="r"and c.locked then
return nil,c.locked end;local q,s,t=as(c,p)
if o=="r"then if not q or q.type~=an then return nil,
"no such file"end else
if not q then
if not s or not t then return nil,"bad path"end;q=aT(c,an)if not q then return nil,"no inodes"end
local v,e=aB(c,s,t,q.num)if not v then q.type=at;ag(c,q)return nil,e end elseif q.type~=an then
return nil,"is a directory"end end;local r=g[q.num]if not r then r={node=q,n=0}g[q.num]=r end
r.n=r.n+1;q=r.node;if o=="w"then aV(c,q)end;local u=j;j=j+1;f[u]={node=q,mode=o,pos=(o=="a")and q.size or 0,atEnd=
o=="a"}return u end
function d.read(o,p)local q=f[o]if not q then return nil,a_ end
if q.pos>=q.node.size then return nil end
local r=aW(c,q.node,q.pos,math.min(p,q.node.size-q.pos))q.pos=q.pos+#r;return r end
function d.write(p,o)local q=f[p]if not q then return false,a_ end;if q.mode=="r"then
return false,"read-only handle"end;if q.atEnd then q.pos=q.node.size end
local r,e=aA(c,q.node,q.pos,o)if not r then aF(c)return false,e end;q.pos=q.pos+#o;ag(c,q.node)
aF(c)return true end
function d.seek(q,p,o)local r=f[q]if not r then return nil,a_ end;o=o or 0
if p=="set"then r.pos=o elseif p=="cur"then r.pos=
r.pos+o elseif p=="end"then r.pos=r.node.size+o end;if r.pos<0 then r.pos=0 end
r.atEnd=r.mode=="a"and r.pos==r.node.size;return r.pos end
function d.close(o)
if o==nil or f[o]==nil then return false,"bad file descriptor"end;local p=f[o].node;f[o]=nil;local q=g[p.num]q.n=q.n-1;if q.n==0 then g[p.num]=nil;if
p.flags==aD then k(p)aj(c)end end;return true end
function d.openHandles()local o=0;for p in pairs(f)do o=o+1 end;return o end
function d.sync()if c.locked then return end;c.clean=true;aj(c)c.clean=false;aj(c)end
function d.unmount()if c.locked then return end;for p,o in pairs(g)do
if o.node.flags==aD then k(o.node)end end;g,f={},{}c.clean=true;aj(c)end;return d,c end
function ae.stats(a,b)local c,h=aw(a,b)if not c then return nil,h end;local f,g=0,0;local d,e=0,0
for j=ao,c.inodeCount-1 do
local k=ak(c,j)
if k.type==an or k.type==af then if k.type==an then f=f+1 else g=g+1 end
local l=nil
aJ(c,k,function(m,n)
if n=="data"then if l~=nil then d=d+1;if m~=l+1 then e=e+1 end end;l=m end end)end end;local i=(d>0)and(e/d)or 0
return
{label=c.label,sectorSize=c.ss,totalBlocks=c.totalBlocks,freeBlocks=c.freeBlocks,usedBlocks=
(c.totalBlocks-c.dataStart)-c.freeBlocks,dataBlocks=c.totalBlocks-c.dataStart,inodeCount=c.inodeCount,files=f,dirs=g,clean=c.clean,fragmentation=i,fragJumps=e,fragSteps=d}end;local aM
local function aZ()
if not aM then local b,a=pcall(require,"blockfs.repair")if not b then
error(
"/usr/lib/blockfs/repair.lua does not load (install blockfs again): "..tostring(a),0)end
aM=a(ae,{T_FREE=at,T_FILE=an,T_DIR=af,GONE=aD,MOVING=aL,N_DIRECT=al,ROOT_INODE=ao,openVolume=aw,writeSuper=aj,batched=ax,readBlock=ai,writeBlock=ah,readInode=ak,writeInode=ag,bitGet=aG,bitSet=ay,freeBlock=aH,freeAll=aK,noBlocks=au,walkBlocks=aJ,dirEntries=aq,dirEdit=av,dirAdd=aB,ppb=aI})end;return aM end;function ae.check(a,b)return aZ().check(a,b)end;function ae.defrag(a,b)return
aZ().defrag(a,b)end
ae.BOOTSTRAP=[==[
-- TBFS stage-2 bootstrap (loaded from the boot region by the EEPROM).
local component = component or require("component")
local computer  = computer  or require("computer")
-- The TOS BIOS hands us the exact drive it read this blob from — trust it
-- first: getBootAddress may still point at a managed FS (fresh deploy) and
-- a blind first-drive scan could mount the wrong volume on a multi-drive box.
local addr = _G._TBFS_BOOT_DRIVE
_G._TBFS_BOOT_DRIVE = nil
if not addr then addr = computer.getBootAddress and computer.getBootAddress() end
local drive
if addr and component.type and component.type(addr) == "drive" then
  drive = component.proxy(addr)
else
  for a in component.list("drive") do drive = component.proxy(a); break end
end
if not drive then error("TBFS boot: no drive component") end
local root, mErr = blockfs.mount(drive)
if not root then error("TBFS boot: mount failed: " .. tostring(mErr)) end
-- init.lua prefers this global over proxying a managed boot filesystem,
-- so the unmanaged root reaches the kernel unchanged.
_G._TOS_UNMANAGED_ROOT = root
local h = root.open("/init.lua", "r")
if not h then error("TBFS boot: /init.lua not found on root") end
local parts = {}
while true do local c = root.read(h, 8192); if not c then break end; parts[#parts + 1] = c end
root.close(h)
local fn, lErr = load(table.concat(parts), "=/init.lua", "t")
if not fn then error("TBFS boot: init load error: " .. tostring(lErr)) end
return fn()
]==]
function ae.bootBlob(b,a)a=a or ae.BOOTSTRAP;return
"local blockfs = (function()\n"..b.."\nend)()\n"..a end
function ae.writeBoot(b,a)local c,g=aw(b)if not c then return false,g end
if
(c.bootBlocks or 0)==0 then return false,"volume has no boot region (format with bootBytes)"end;local e=c.bootBlocks*c.ss-4
if#a>e then return false,string.format("boot blob too large (%d > %d bytes)",
#a,e)end;local f=string.pack("<I4",#a)..a;local d=1;for h=c.bootStart,
c.bootStart+c.bootBlocks-1 do ah(c,h,f:sub(d,d+c.ss-1))d=d+c.ss;if d>
#f then break end end
return true end
function ae.readBoot(a)local b,f=aw(a)if not b then return nil,f end;if
(b.bootBlocks or 0)==0 then return nil,"no boot region"end;local c={}
for g=b.bootStart,b.bootStart+
b.bootBlocks-1 do c[#c+1]=ai(b,g)end;local d=table.concat(c)local e=string.unpack("<I4",d)if e==0 or
e>#d-4 then return nil,"no boot blob written"end;return
d:sub(5,4+e)end
function ae.isBootable(a)local b=ae.readBoot(a)return b~=nil and#b>0 end;return ae