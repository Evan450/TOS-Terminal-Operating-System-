local s={}local C=".index"local F=72;local r,z,A,D;local u,x,t,v,w,E
local function G()return
{info=function()end,warn=function()end,error=function()end}end
function s.init(a)a=a or{}r,z,A=a.fs,a.serialize,a.computer;D=a.log or G()
u=(a.root or"/var/webcache"):gsub("/+$","")x=tonumber(a.max_bytes)or 524288
E=a.bootNumber or function()
return(_G._TOS and
tonumber(_G._TOS.bootCount))or 0 end;t,v,w={},0,0
if r.makeDirectory then pcall(r.makeDirectory,u)end;local b=u.."/"..C
if
not r.exists(b)and r.exists(b..".tmp")then pcall(r.rename,b..".tmp",b)end;local c=r.exists(b)and r.readFile(b)
if c and c~=""then
local e,d=pcall(z.decode,c,{maxBytes=#c})
if
e and type(d)=="table"and type(d.index)=="table"then t,w=d.index,tonumber(d.seq)or 0;for g,f in pairs(t)do
if r.exists(u..
"/"..tostring(f.id))then v=v+ (f.size or 0)else t[g]=nil end end else
D.warn("webproxy","cache index unreadable; starting empty")end end
if r.list then local d={}for f,e in pairs(t)do d[e.id]=true end
for f,e in
ipairs(r.list(u)or{})do if e:match("^p%d+$")and not d[e]then
pcall(r.remove,u.."/"..e)end end end;return true end
local function y()local a=u.."/"..C
local b=r.writeFile(a..".tmp",z.encode({index=t,seq=w}))
if not b then pcall(r.remove,a..".tmp")return false end;if r.exists(a)then pcall(r.remove,a)end;return
r.rename(a..".tmp",a)end
function s.stamp()return
{world=os.time and os.time()or 0,boot=E(),up=A and A.uptime()or 0}end
function s.age(a)if type(a)~="table"then return math.huge end;local b=s.stamp()if
a.boot==b.boot and tonumber(a.up)then
return math.max(0,b.up-a.up)end
return math.max(0,((b.world or 0)-
(a.world or 0))/F)end;local function B(a)local b=t[a]if not b then return false end
pcall(r.remove,u.."/"..b.id)v=math.max(0,v- (b.size or 0))t[a]=nil
return true end
local function H(a)if a>x then return
false end
while v+a>x do local b,c,d
for f,e in pairs(t)do local g=s.age(e.stamp)if not b or g>b or(g==
b and tostring(e.id)<d)then
b,c,d=g,f,tostring(e.id)end end;if not c then return false end;B(c)end;return true end
function s.adopt(c,a,b)
local d=r.size and r.size(a)or# (r.readFile(a)or"")local f=B(c)if not H(d)then pcall(r.remove,a)if f then y()end
return nil,"too_big_for_cache: "..d..
" bytes, cache holds "..x end;w=w+1
local e=string.format("p%05d",w)local g=r.rename(a,u.."/"..e)if not g then pcall(r.remove,a)y()return nil,
"write_failed: cache"end
t[c]={id=e,size=d,host=b and b.host,mime=b and b.mime,stamp=s.stamp()}v=v+d;y()return t[c]end
function s.lookup(a)local b=t[a]if not b then return nil end;local c=u.."/"..b.id;if

not r.exists(c)or(r.size and r.size(c)~=b.size)then s.drop(a)return nil end
return b,s.age(b.stamp)end
function s.read(b,a,c)local g=t[b]if not g then return nil,"not_cached"end
local d,k=r.open(u.."/"..g.id,"r")if not d then return nil,tostring(k)end
local j=math.max(0,math.min(c,(g.size or 0)-a))local h,e={},0;local f,i=true,nil
if a>0 then f,i=pcall(d.seek,d,"set",a)end
while f and e<j do local m,l,n=pcall(d.read,d,j-e)if not m or not l or l==""then
f,i=false,m and(n or
"the file ends early")or l else h[#h+1],e=l,e+#l end end;pcall(d.close,d)if not f then return nil,tostring(i)end;return
table.concat(h)end
function s.drop(a)if not B(a)then return false end;y()return true end
function s.list(a,b)a,b=a or"",math.min(tonumber(b)or 64,64)
local c={}
for e,f in pairs(t)do if e:sub(1,#a)==a then
c[#c+1]={key=e,size=f.size,age=math.floor(s.age(f.stamp))}end end
table.sort(c,function(e,f)return e.key<f.key end)local d=#c>b;while#c>b do table.remove(c)end;return c,d end
function s.stats()local a=0;for b in pairs(t)do a=a+1 end;return{entries=a,used=v,max=x}end;return s