local m,j,n,p,q="bad handle","exists","isDirectory","spaceTotal","spaceUsed"
local o=require("kernel.serialize")local k={}local function r(a)local b=0x811C9DC5
for c=1,#a do b=(b~a:byte(c))&0xFFFFFFFF;b=(b*
0x01000193)&0xFFFFFFFF end;return b end
function k.makePool(a)
local c={}c.address=a[1]and a[1].address or"jbod"
function c.getLabel()return"JBOD("..tostring(
#a)..")"end
local function b(s,t,...)local u,v=pcall(s[t],...)if u then return v end end
local function f(s)local t,u=pcall(s.isReadOnly)return t and not u end
local function g(s)return(b(s,p)or 0)- (b(s,q)or 0)end
function c.isReadOnly()for t,s in ipairs(a)do if f(s)then return false end end;return true end;function c.spaceTotal()local s=0;for u,t in ipairs(a)do s=s+ (b(t,p)or 0)end
return s end
function c.spaceUsed()local s=0;for u,t in ipairs(a)do s=s+
(b(t,q)or 0)end;return s end;function c.exists(s)for u,t in ipairs(a)do if b(t,j,s)then return true end end
return false end
function c.isDirectory(s)for u,t in ipairs(a)do if
b(t,j,s)and b(t,n,s)then return true end end;return false end
function c.size(s)for u,t in ipairs(a)do
if b(t,j,s)and not b(t,n,s)then return b(t,"size",s)or 0 end end;return 0 end
function c.lastModified(s)local t=0
for v,u in ipairs(a)do if b(u,j,s)then local w=b(u,"lastModified",s)or 0;if
w>t then t=w end end end;return t end
function c.list(s)local v={}local u={}local t=nil
for x,w in ipairs(a)do local y;local B,A,z=pcall(w.list,s)if B and
type(A)=="table"then y=A else z=z or A end
if z or not y then
local C,D=pcall(w.exists,s)
if not C then
t=t or
string.format("disk %s of the pool does not answer",tostring(w.address or"?"):sub(1,8))elseif D then
t=t or tostring(z or"a disk in the pool could not list it")end end
if y then for x,C in ipairs(y)do local D=C:gsub("/$","")
if not v[D]then v[D]=true;u[#u+1]=C end end end end;return u,t end;local function e(s,t)local u=t:match("^(.+)/[^/]+/?$")if not u or b(s,j,u)or
not c.isDirectory(u)then return end;e(s,u)
pcall(s.makeDirectory,u)end
function c.makeDirectory(s)
local t=false
for v,u in ipairs(a)do if not b(u,j,s)and f(u)then e(u,s)
local w,x=pcall(u.makeDirectory,s)if w and x then t=true end end end;return t end
local function h(s)
for w,v in ipairs(a)do if b(v,j,s)and not b(v,n,s)then return v end end;local t,u=nil,-1;for w,v in ipairs(a)do
if f(v)then local x=g(v)if x>u then u=x;t=v end end end;return t end
function c.roomFor(s)local t=h(s)if not t then return 0 end;return g(t)+
(b(t,j,s)and b(t,"size",s)or 0)end
local function i(s,t)local u={member=s,h=t}
function u:read(v)return self.member.read(self.h,v)end
function u:write(v)return self.member.write(self.h,v)end
function u:close()return self.member.close(self.h)end
function u:seek(v,w)return self.member.seek(self.h,v,w)end;return u end
function c.open(s,t)t=t or"r"
if t:find("[wa]")or t:find("%+")then local u=h(s)if not u then return nil,
"no writable pool member"end;e(u,s)local v,w=u.open(s,t)if
not v then return nil,w end;return i(u,v)end
for v,u in ipairs(a)do if b(u,j,s)and not b(u,n,s)then local w,x=u.open(s,t)
if not w then return nil,x end;return i(u,w)end end;return nil,"file not found in pool"end
function c.read(s,t)if not s then return nil,m end;return s.member.read(s.h,t)end
function c.write(s,t)if not s then return nil,m end;return s.member.write(s.h,t)end
function c.close(s)if not s then return nil,m end;return s.member.close(s.h)end
function c.seek(s,t,u)if not s then return nil,m end;return s.member.seek(s.h,t,u)end
function c.remove(s)local t=false;local u=true;for w,v in ipairs(a)do
if b(v,j,s)then t=true;local x=pcall(v.remove,s)if not x or
b(v,j,s)then u=false end end end
if not t then return false end;return u end
function c.rename(s,t)if s==t then return c.exists(s)end;local u={}for w,v in ipairs(a)do if b(v,j,s)then
u[#u+1]=v end end;if#u==0 then
return false,"source not found in pool"end;if
s:lower()~=t:lower()and c.exists(t)then return false,"destination exists"end
for w,v in
ipairs(u)do e(v,t)local x,y=pcall(v.rename,s,t)
if not(x and y)then for z=1,w-1 do
pcall(u[z].rename,t,s)end;return false,"a disk in the pool refused the move"end end;return true end;local d={}function d.members()return a end;function d.addMember(s)a[#a+1]=s end;function d.removeMember(s)
for t,u in
ipairs(a)do if u.address==s then table.remove(a,t)return true end end;return false end
function d.stats()
local t={members=#a,total=0,used=0,free=0}for u,s in ipairs(a)do t.total=t.total+ (b(s,p)or 0)t.used=t.used+
(b(s,q)or 0)end;t.free=t.total-
t.used;return t end;return c,d end;local l="/etc/jbod.cfg"
function k.loadConfig(a)if not a.exists(l)then return nil end
local b=a.readFile(l)if not b then return nil end
local d,c=pcall(o.decode,b,{maxBytes=8192})if not d or type(c)~="table"then return nil end;return c end;function k.saveConfig(a,b)return
(a.writeFileAtomic or a.writeFile)(l,o.encode(b))end
k.CONFIG_PATH=l;return k