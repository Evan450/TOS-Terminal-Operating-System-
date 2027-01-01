local e={}e.STATE="/etc/stripped.cfg"local f=nil
function e.deps(a)a=a or{}
local b=rawget(_G,"_TOS")or{}
a.fs=a.fs or b.fs or package.loaded["kernel.fs"]if not a.serialize then local c,d=pcall(require,"kernel.serialize")a.serialize=
c and d or nil end;if
a.manifest==nil then local c,d=pcall(require,"system_manifest")
a.manifest=c and d or nil end;a.log=a.log or(
type(b.log)=="table"and b.log)or
package.loaded["kernel.log"]
return a end
function e.groups(a)a=e.deps(a)local b={}
for d,c in ipairs(
type(a.manifest)=="table"and a.manifest or{})do if
type(c)=="table"and
type(c.group)=="string"and type(c.path)=="string"then b[c.group]=b[c.group]or{}
table.insert(b[c.group],c)end end;return b end
function e.state(a)a=e.deps(a)local b,c=a.fs,a.serialize;local d={groups={}}
if b and c and b.exists and
b.exists(e.STATE)then local j=b.readFile(e.STATE)
local k,i=pcall(c.decode,j or"",{maxBytes=64*1024})if
k and type(i)=="table"and type(i.groups)=="table"then d=i end end;return d end
local function g(a,b)local c,d=a.fs,a.serialize
if not(c and d)then return false,"no filesystem"end;local i=d.encode(b)local j=c.writeFileAtomic or c.writeFile
local k,l=j(e.STATE,i)f=nil;return k,l end
function e.isStripped(a,b)
if f==nil then f={}local c=e.state(b)
for i,d in pairs(c.groups or{})do for k,j in
ipairs(type(d.files)==
"table"and d.files or{})do f[j]=i end end end;return f[a]~=nil,f[a]end;function e.reset()f=nil end
function e.list(a)a=e.deps(a)local c=a.fs;local d=e.state(a)local b={}
for i,j in
pairs(e.groups(a))do local k,l=0,0
for n,m in ipairs(j)do if c.exists(m.path)then l=l+1;k=k+
(tonumber(c.size(m.path))or 0)end end
b[#b+1]={name=i,files=#j,bytes=k,present=l,stripped=d.groups[i]~=nil}end
table.sort(b,function(i,j)return i.name<j.name end)return b end
local function h(a)local j,b=pcall(require,"kernel.srm")if
not j or type(b)~="table"or not b.loadIndex then return{},0 end
local c=b.loadIndex()local i,d={},0
for l,k in ipairs(a)do local m=c and c.files and c.files[k]if
m and m.stored then i[k]=true;d=d+1 end end;return i,d end
function e.check(b,a,c)b=e.deps(b)c=c or{}local i=e.groups(b)[a]
if not i then return nil,"no feature group called '"..
tostring(a).."'"end;local k=e.state(b)if k.groups[a]then
return nil,"'"..a.."' is already stripped"end;local d={}
for n,m in ipairs(i)do
if m.floor or m.critical then return nil,m.path..
" is in the floor, and the floor is never stripped"end;d[#d+1]=m.path end;local l,j=h(d)
if j<#d and not c.noCopy then
return nil,
string.format("SRM holds a copy of %d of %d files in '%s', so the rest "..

"come back only from an install disk ('strip restore %s --from <mount>') or the ".."network ('--online'). Say you accept that with --no-copy.",j,
#d,a,a)end;return d end
function e.strip(a,b,c)a=e.deps(a)c=c or{}local i=a.fs;local j,k=e.check(a,b,c)
if not j then return false,k end;local l=e.state(a)
l.groups[b]={at=math.floor((os.time and os.time())or 0),files=j}local m,n=g(a,l)if not m then
return false,"could not record the strip: "..tostring(n)end;local d={removed=0,freed=0,failed={}}
for p,o in
ipairs(j)do
if i.exists(o)then local q=tonumber(i.size(o))or 0
local r=i.remove(o)
if r and not i.exists(o)then d.removed=d.removed+1
d.freed=d.freed+q+512 else d.failed[#d.failed+1]=o end end end
for p,o in ipairs(j)do local q=o:match("^(.+)/[^/]+$")
if
q and q~=""and i.exists(q)and i.list then local s,r,k=pcall(i.list,q)if
s and type(r)=="table"and#r==0 and not k then i.remove(q)
d.freed=d.freed+512 end end end;if a.log and a.log.info then
pcall(a.log.info,"strip",string.format("Stripped '%s': %d file(s), %d bytes",b,d.removed,d.freed))end;return true,d end
function e.restore(a,c,b)a=e.deps(a)b=b or{}local i=a.fs;local m=e.state(a)
local n=m.groups[c]if not n then
return false,"'"..tostring(c).."' is not stripped"end;local j=
type(n.files)=="table"and n.files or{}
local d={restored=0,missing={},lines={}}local o=h(j)local k={}for r,q in ipairs(j)do
if not i.exists(q)and o[q]then k[#k+1]=q end end
if#k>0 then
local q,p=pcall(require,"kernel.srm")if q and p and p.restore then local s=p.restore(nil,{paths=k})
for t,r in ipairs(
s and s.findings or{})do d.lines[#d.lines+1]=r end end end
if b.from then local r={}for u,t in
ipairs(type(a.manifest)=="table"and a.manifest or{})do
if type(t)=="table"and t.path then r[t.path]=t.hash end end
local s,p=pcall(require,"kernel.crypto")local q=tostring(b.from):gsub("/+$","")
for u,t in ipairs(j)do
if not
i.exists(t)then local v=q..t
local w=i.exists(v)and i.readFile(v)or nil;local x=r[t]
if not w then
d.lines[#d.lines+1]={text="not on "..q..": "..t,sev="warn"}elseif x and
not(s and p and p.hash and
p.hash(w):lower()==tostring(x):lower())then
d.lines[#d.lines+1]={text=
"NOT the release's bytes, left alone: "..v,sev="err"}elseif not x and not b.unverified then
d.lines[#d.lines+1]={text="no digest to check "..t..
" against (--unverified copies it)",sev="warn"}else local y=i.writeFileAtomic or i.writeFile
if y(t,w)then d.lines[#d.lines+1]={text=
"from "..q..": "..t,sev="ok"}end end end end end;local l={}
for r,q in ipairs(j)do if not i.exists(q)then l[#l+1]=q end end
if#l>0 and b.online then local r={}for u,t in ipairs(l)do r[t]=true end;local p={}for u,t in
ipairs(
type(a.manifest)=="table"and a.manifest or{})do
if type(t)=="table"and r[t.path]then p[#p+1]=t end end
local s,q=pcall(require,"kernel.netrepair")
if s and q and q.run then
local t=q.run({manifest=p,stripAware=false},{apply=true,unanchored=b.unanchored,ref=b.ref})
for v,u in ipairs(t and t.lines or{})do d.lines[#d.lines+1]=u end else
d.lines[#d.lines+1]={text="the online repair is not on this machine",sev="err"}end end
for r,q in ipairs(j)do if i.exists(q)then d.restored=d.restored+1 else
d.missing[#d.missing+1]=q end end
if#d.missing==0 then m.groups[c]=nil;local p,q=g(a,m)if not p then
return false,
"files are back, but the record was not updated: "..tostring(q)end;if a.log and a.log.info then
pcall(a.log.info,"strip",
"Restored '"..c.."': "..d.restored.." file(s)")end end;return#d.missing==0,d end;return e