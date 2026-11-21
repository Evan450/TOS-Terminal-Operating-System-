local r={}local x=".index"local D=72;local q,y,z,A;local t,w,s,u,v,B
local function E()return
{info=function()end,warn=function()end,error=function()end}end
function r.init(a)a=a or{}q,y,z=a.fs,a.serialize,a.computer;A=a.log or E()
t=(a.root or"/var/webcache"):gsub("/+$","")w=tonumber(a.max_bytes)or 524288
B=a.bootNumber or function()
return(_G._TOS and
tonumber(_G._TOS.bootCount))or 0 end;s,u,v={},0,0
if q.makeDirectory then pcall(q.makeDirectory,t)end
local b=q.exists(t.."/"..x)and q.readFile(t.."/"..x)
if b and b~=""then local d,c=pcall(y.decode,b,{maxBytes=65536})
if d and type(c)==
"table"and type(c.index)=="table"then s,v=c.index,
tonumber(c.seq)or 0;for f,e in pairs(s)do
if
q.exists(t.."/"..tostring(e.id))then u=u+ (e.size or 0)else s[f]=nil end end else
A.warn("webproxy","cache index unreadable; starting empty (the files stay on disk)")end end;return true end
local function C()local a=t.."/"..x
local b=q.writeFile(a..".tmp",y.encode({index=s,seq=v}))if not b then return false end
if q.exists(a)then pcall(q.remove,a)end;return q.rename(a..".tmp",a)end
function r.stamp()return
{world=os.time and os.time()or 0,boot=B(),up=z and z.uptime()or 0}end
function r.age(a)if type(a)~="table"then return math.huge end;local b=r.stamp()if
a.boot==b.boot and tonumber(a.up)then
return math.max(0,b.up-a.up)end
return math.max(0,((b.world or 0)-
(a.world or 0))/D)end
local function F(a)if a>w then return false end
while u+a>w do local b,c,d
for f,e in pairs(s)do local g=r.age(e.stamp)if
not b or g>b or(g==b and tostring(e.id)<d)then
b,c,d=g,f,tostring(e.id)end end;if not c then return false end;r.drop(c)end;return true end
function r.adopt(b,a,c)
local d=q.size and q.size(a)or# (q.readFile(a)or"")local f=s[b]if f then r.drop(b)end;if not F(d)then pcall(q.remove,a)
return nil,
"too_big_for_cache: "..d.." bytes, cache holds "..w end;v=v+1
local e=string.format("p%05d",v)local g=q.rename(a,t.."/"..e)if not g then pcall(q.remove,a)return nil,
"write_failed: cache"end
s[b]={id=e,size=d,host=c and c.host,mime=c and c.mime,stamp=r.stamp()}u=u+d;C()return s[b]end
function r.lookup(a)local b=s[a]if not b then return nil end;if
not q.exists(t.."/"..b.id)then r.drop(a)return nil end;return b,r.age(b.stamp)end
function r.read(b,a,c)local e=s[b]if not e then return nil end
local d=q.open(t.."/"..e.id,"r")if not d then return nil end;local f=true
if a>0 then f=pcall(d.seek,d,"set",a)end;local g=f and d:read(c)or nil;pcall(d.close,d)
return g or""end;function r.drop(a)local b=s[a]if not b then return false end
pcall(q.remove,t.."/"..b.id)u=math.max(0,u- (b.size or 0))s[a]=nil;C()
return true end
function r.list(a,b)a,b=
a or"",math.min(tonumber(b)or 64,64)local c={}
for e,f in
pairs(s)do if e:sub(1,#a)==a then
c[#c+1]={key=e,size=f.size,age=math.floor(r.age(f.stamp))}end end
table.sort(c,function(e,f)return e.key<f.key end)local d=#c>b;while#c>b do table.remove(c)end;return c,d end
function r.stats()local a=0;for b in pairs(s)do a=a+1 end;return{entries=a,used=u,max=w}end;return r