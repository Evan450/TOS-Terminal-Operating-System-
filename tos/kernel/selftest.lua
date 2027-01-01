local v="function"local m={}m.MARKER="/etc/selftest.on"
m.RESULTS="/var/selftest.log"m.DIRS={"/usr/lib/selftest"}local o,q,p
function m.init(a)a=a or{}o=a.fs or nil;q=
a.computer or nil
p=a.log or{info=function()end,warn=function()end,error=function()end}return true end
local function r(a)local b,c={},{}
local function d(e)if e and e~=""and e~="/"and not c[e]then c[e]=true
b[#b+1]=e end end;if a and a.mounts then local f,e=pcall(a.mounts)
if f and type(e)=="table"then for h,g in
ipairs(e)do d(g.mountPoint)end end end
if
a and a.exists and a.list and a.exists("/mnt")then for f,e in
ipairs(a.list("/mnt")or{})do local g=tostring(e):gsub("/$","")if g~=""then
d("/mnt/"..g)end end end;return b end
function m.markerPaths(a)a=a or o;local b={m.MARKER}
for d,c in ipairs(r(a))do
b[#b+1]=c.."/selftest.on"b[#b+1]=c.."/selftest/selftest.on"end;return b end
function m.diskMarkers(a)a=a or o;local b={}if not(a and a.exists)then return b end
for d,c in
ipairs(m.markerPaths(a))do if c~=m.MARKER and a.exists(c)then b[#b+1]=c end end;return b end
function m.enabled(a)a=a or o;if not(a and a.exists)then return false end;return
a.exists(m.MARKER)and true or false end
function m.activeMarker(a)return m.enabled(a)and m.MARKER or nil end
function m.readMarker(a)a=a or o;local b={shutdown=false,only=nil,screen=false}if not
(a and a.exists)then return b end;local c={}
for e,d in ipairs(m.markerPaths(a))do
if
a.exists(d)then local g=a.readFile and a.readFile(d)or""local f={}
for h in tostring(
g or""):gmatch("[^\r\n]+")do
local i,j=h:match("^%s*([%w_]+)%s*=%s*(.-)%s*$")
if i=="shutdown"or i=="screen"then
f[i]=(j=="true"or j=="1")elseif i=="only"and j~=""then f[i]=j end end
for h,i in pairs(f)do if not c[h]then b[h]=i;c[h]=true end end end end;return b end
function m.discover(a)a=a or o;local c={}if
not(a and a.exists and a.list)then return c end;local b={}
for f,e in ipairs(m.DIRS)do b[#b+1]=e end
for e,d in ipairs(r(a))do if
not a.exists(d.."/selftest/package.lua")then b[#b+1]=d.."/selftest"end;if a.exists(d..
"/selftest.on")then b[#b+1]=d end end
for e,d in ipairs(b)do if a.exists(d)then
for e,f in ipairs(a.list(d)or{})do
local g=tostring(f):gsub("/$","")if g:match("%.lua$")then c[#c+1]=d.."/"..g end end end end;table.sort(c)return c end
local function s(a)local b={}b.cfg=a.cfg or{}
function b.ok(d,c)a.n=a.n+1
if c then a.pass=a.pass+1 else
a.fail=a.fail+1;a.failures[#a.failures+1]=d end;return c and true or false end
function b.eq(c,d,e)local f=(d==e)if not f then
c=c.." (expected "..
tostring(d)..", got "..tostring(e)..")"end;return b.ok(c,f)end
function b.skip(c,d)a.n=a.n+1;a.skip=a.skip+1;a.skips[#a.skips+1]=c.." :: "..
tostring(d or"n/a")return true end
function b.note(c)a.notes[#a.notes+1]=tostring(c)return true end;return b end
local function t(a)local b={}for e,f in pairs(package.loaded)do b[e]=f end;local c,d=pcall(a)
for e in
pairs(package.loaded)do if b[e]==nil then package.loaded[e]=nil end end;for e,f in pairs(b)do package.loaded[e]=f end;return c,d end;local w=0.5
local function u(a)local b,c={},a.uptime()
local function d()
local e=table.pack(a.pullSignal(0))if e[1]==nil then return false end;b[#b+1]=e;return true end
return
{slice=function()if a.uptime()-c<w then return false end;d()c=a.uptime()
return true end,finish=function()if#b==0 then return end;for e=1,256 do
if not d()then break end end;for f,e in ipairs(b)do
pcall(a.pushSignal,table.unpack(e,1,e.n))end;b={}end}end
local function n(a,b)if not a then return end
if a.appendFile then
pcall(a.appendFile,m.RESULTS,b.."\n")elseif a.writeFile then
local c=(a.readFile and a.readFile(m.RESULTS))or""pcall(a.writeFile,m.RESULTS,c..b.."\n")end end
local function x(a)local c=a.fs or o;local d=a.computer or q
local e=a.cfg or m.readMarker(c)local g=a.files or m.discover(c)
local b={n=0,pass=0,fail=0,skip=0,failures={},skips={},notes={},cfg=e}local h=s(b)local i=d and d.uptime()or 0;if c and c.writeFile then
pcall(c.writeFile,m.RESULTS,"")end;local f=rawget(_G,"_TOS")or{}
n(c,string.format("SELFTEST BEGIN at=%.1f files=%d version=%s build=%s variant=%s",i,
#g,tostring(f.version or"?"),tostring(f.build or"?"),tostring(f.variant or"?")))if d and d.freeMemory then
n(c,string.format("ENV mem_free=%dK",math.floor(d.freeMemory()/1024)))end;local j=a._pause
for y,l in ipairs(g)do
if j then j()end;local z=l:match("([^/]+)%.lua$")or l
if e.only and
z:sub(1,#e.only)~=e.only then n(c,"SKIPFILE "..z)else
n(c,"RUN  "..z)local A={b.pass,b.fail,b.skip}
local B=c and c.readFile and c.readFile(l)local C,D;if type(B)~="string"or B==""then D="unreadable or empty"else
C,D=load(B,"="..l,"t")end
if not C then b.fail=b.fail+1
n(c,"FAIL "..z..
" :: could not load: "..tostring(D))else
local E,F=t(function()local G=C()
if type(G)==v then G(h)elseif
type(G)=="table"and type(G.run)==v then G.run(h)else
error("check file returned neither a function nor { run = f }",0)end end)
if not E then b.fail=b.fail+1
n(c,"FAIL "..z.." :: "..tostring(F))else local H=b.pass-A[1]local G=b.fail-A[2]local I=b.skip-A[3]
n(c,string.format("%s %s  pass=%d fail=%d skip=%d",
G>0 and"FAIL"or"PASS",z,H,G,I))end end end end;for y,l in ipairs(b.failures)do n(c,"  - "..l)end;for y,l in
ipairs(b.skips)do n(c,"  ~ "..l)end;for y,l in ipairs(b.notes)do
n(c,"  i "..l)end
local k=(d and d.uptime()or 0)-i
n(c,string.format("SELFTEST END pass=%d fail=%d skip=%d checks=%d secs=%.1f",b.pass,b.fail,b.skip,b.n,k))if p and p.info then
p.info("selftest",string.format("battery: %d passed, %d failed, %d skipped",b.pass,b.fail,b.skip))end
if e.shutdown and d and
d.shutdown then n(c,"SHUTDOWN requested by marker")
local l=_G._TOS and
_G._TOS.kernel and _G._TOS.kernel.shutdown
if type(l)==v then pcall(l,false)else pcall(d.shutdown,false)end end;return b end
function m.run(a)local d={}for i,j in pairs(a or{})do d[i]=j end;local b=d.computer or q
local g,c=pcall(require,"kernel.process")local e
if

g and type(c)=="table"and c.setKernelSlice and b and b.uptime and b.pullSignal and b.pushSignal then e=u(b)
c.setKernelSlice(e.slice)d._pause=c.yieldCooperative end;local h,f=pcall(x,d)
if e then c.setKernelSlice(nil)e.finish()end;if not h then error(f,0)end;return f end;m._internal={newSlicer=u,makeT=s,withIsolatedModules=t}return m