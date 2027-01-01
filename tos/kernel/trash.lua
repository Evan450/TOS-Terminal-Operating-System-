local D,F,E="no session","string","trash not initialized"local v={}local s=nil;local G=nil
local t=nil;local u=nil;local z=nil;local w=4*1024*1024;local B=256;local x=".trashmeta"
function v.init(a)s=a.securefs
G=a.fs;t=a.users;u=a.log
z=a.serialize or require("kernel.serialize")
if a.config and a.config.get then local b=a.config.get("trashMaxMB")
if
type(b)=="number"and b>0 then w=math.floor(b*1024*1024)end;local c=a.config.get("trashMaxItems")if
type(c)=="number"and c>0 then B=math.floor(c)end end end
local function y(a)if not a then return nil end;if
a.isKernel or a.isGuest or a.user=="guest"then return nil end;local b=a.home;if type(b)~=F or b==""or b==
"/"then return nil end;return b.."/.trash"end;function v.has(a)return y(a)~=nil end;local function H(a)local b=y(a)
if not b or not s then return nil end;if not s.exists(b,a)then s.makeDirectory(b,a)end
return b end
local function C(a,b,c)if not(s.isDirectory and
s.isDirectory(a,b))then return
s.size(a,b)or 0 end;local d=0
if(c or 0)>=32 then return d end;local e=s.list(a,b)for g,f in
ipairs(type(e)=="table"and e or{})do
d=d+C(a.."/"..f:gsub("/$",""),b,(c or 0)+1)end;return d end
local function A(b,a)local d=s.list(b,a)if type(d)~="table"then return{}end;local c={}
for f,e in ipairs(d)do
local g=e:gsub("/$","")
if not g:find(x,1,true)then local h={name=g,path=b.."/"..g}
local i=h.path..x;if s.exists(i,a)then local j=s.readFile(i,a)
if j then
local l,k=pcall(z.decode,j,{maxBytes=4096})if l and type(k)=="table"then h.meta=k end end end
h.size=
h.meta and tonumber(h.meta.size)or 0;if h.size<=0 then h.size=C(h.path,a)end;c[#c+1]=h end end;return c end
local function I(b,a,c,d)local f=A(b,a)
table.sort(f,function(h,i)
local j=h.meta and h.meta.deletedAt or 0;local k=i.meta and i.meta.deletedAt or 0;if j==k then return
h.name<i.name end;return j<k end)local e=0;for i,h in ipairs(f)do e=e+h.size end;local g=#f
for i,h in ipairs(f)do if
e+c<=w and g+d<=B then break end;s.remove(h.path..x,a)
s.remove(h.path,a)e=e-h.size;g=g-1;if u then
u.info("trash","Auto-purged: "..
(h.meta and h.meta.origin or h.name))end end end
function v.put(b,a)if not s then return false,E end;a=a or
(t and t.currentSession())or nil
if not a then return false,D end;local e=H(a)
if not e then return false,"no trash for this session"end;local c=s.normalize(b)if not s.exists(c,a)then
return false,"source not found: "..c end;local function m(r)
return r:match("([^/]+)/?$")or"unnamed"end;local n=m(c)local j=
(os.time and os.time())or 0
local k=n.."~"..tostring(j)local d=e.."/"..k;local g=1;while s.exists(d,a)do d=e.."/"..k.."~"..g
g=g+1 end;local f=C(c,a)
if f>w then return false,"too large for the trash ("..
f.." > "..w..")"end;I(e,a,f,1)local h,l=s.rename(c,d,a)local i=nil
if not h then
local K=s.isDirectory and s.isDirectory(c,a)h,l=s.copy(c,d,a)
if not h then if s.exists(d,a)then s.remove(d,a)end;return
false,"trash move failed: "..tostring(l)end;local L,r=s.remove(c,a)
if not L and s.exists(c,a)then
r=tostring(r or
"the disk refused; is it write-protected?")
if not K then s.remove(d,a)return false,"it could not be removed: "..r end
i="it could not all be removed: "..r.." (a copy is in the trash)"end end;local o={origin=c,deletedAt=j,deletedBy=a.user,size=f}
local p,q=s.writeFile(d..x,z.encode(o),a)if not p and u then
u.warn("trash","Couldn't write metadata for "..d..": "..tostring(q))end;if i then return false,i end
if u then u.info("trash",
"Trashed "..c.." -> "..d)end;return true,d end
function v.list(a)if not s then return{},E end;a=
a or(t and t.currentSession())or nil;if not a then return{},D end;local b=y(a)if not b or not
s.exists(b,a)then return{}end;local c=A(b,a)
table.sort(c,function(e,f)local g=e.meta and
e.meta.deletedAt or 0;local h=
f.meta and f.meta.deletedAt or 0;return g>h end)local d={}
for g,f in ipairs(c)do
d[g]={name=f.name,path=f.path,size=f.size,origin=f.meta and f.meta.origin or"?",deletedAt=f.meta and
f.meta.deletedAt or 0,deletedBy=f.meta and f.meta.deletedBy or"?"}end;return d end
local function J(b,a,c)if s.exists(b.."/"..a,c)then return a end;local d={}
for g,f in ipairs(A(b,c))do local e=f.meta and
f.meta.origin;if
type(e)==F and e:match("[^/]+$")==a then d[#d+1]=f.name end end;if#d==1 then return d[1]end;if#d==0 then
return nil,"no such trash entry: "..a end;table.sort(d)
return nil,"several trash entries are named "..a..": "..
table.concat(d,", ")end
function v.restore(a,b)if not s then return false,E end;b=b or{}local c=b.session or
(t and t.currentSession())or nil;if not c then return
false,D end;local f=y(c)
if not f then return false,"no trash for this session"end;local i,l=J(f,a,c)if not i then return false,l end;a=i;local e=f.."/"..a;local g=e..x
local d=b.dest
if not d then
if not s.exists(g,c)then return false,"metadata missing for "..
a.." — pass an explicit dest to restore"end;local n=s.readFile(g,c)
local o,m=pcall(z.decode,n,{maxBytes=4096})
if
not o or type(m)~="table"or type(m.origin)~=F then return false,"metadata corrupt for "..a end;d=m.origin end;d=s.normalize(d)local j=s.exists(d,c)
if j and not b.force then return false,
"destination exists; pass force=true to overwrite: "..d end;local h,k=s.rename(e,d,c)
if not h then h,k=s.copy(e,d,c)
if not h then if
not j and s.exists(d,c)then s.remove(d,c)end;return false,
"restore failed: "..tostring(k)end;s.remove(e,c)end;if not s.exists(e,c)then s.remove(g,c)end
if u then u.info("trash","Restored "..a..
" -> "..d)end;return true,d end
function v.empty(a)if not s then return false,E end;a=a or
(t and t.currentSession())or nil
if not a then return false,D end;local c=y(a)
if not c or not s.exists(c,a)then return true,0 end;local d=A(c,a)local b=0;for g,f in ipairs(d)do s.remove(f.path..x,a)if
s.remove(f.path,a)then b=b+1 end end
if u then u.info("trash",
"Emptied trash ("..b.." items)")end;return true,b end
function v.usage(a)if not s then return nil end;a=
a or(t and t.currentSession())or nil;if not a then return nil end;local b=y(a)
if not b or not
s.exists(b,a)then return{count=0,bytes=0,max_count=B,max_bytes=w}end;local d=A(b,a)local c=0;for g,f in ipairs(d)do c=c+f.size end;return
{count=#d,bytes=c,max_count=B,max_bytes=w}end
do local a=rawget(_G,"_TOS")if a and a.securefs and not s then
pcall(v.init,{securefs=a.securefs,fs=a.fs,users=a.users,log=a.logObj,serialize=z,config=a.config})end end;return v