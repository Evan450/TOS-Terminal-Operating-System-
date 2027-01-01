local v=require("component")local u=require("computer")local s={}
local t={}
local function E(a)local c,b=pcall(a.maxResolution)if not c or not b then return 1 end;if
b>=160 then return 3 elseif b>=80 then return 2 else return 1 end end
local function F()local a={}for c in v.list("computer")do a[#a+1]=c end
local b=u.totalMemory()if b>=786432 then return 3 elseif b>=262144 then return 2 else return 1 end end
local z={[192]={name="T1",num=1},[256]={name="T1.5",num=1},[384]={name="T2",num=2},[512]={name="T2.5",num=2},[768]={name="T3",num=3},[1024]={name="T3.5",num=3}}
function s.stickTier(a)
local b=z[math.floor(tonumber(a)or-1)]return b and b.name or nil end
local G={["500"]={192,256},["1000"]={384,512},["1500"]={768,1024}}
local function x(a)if type(a)~="table"then return nil end;local b={}
for d,c in pairs(a)do if
type(c)=="table"and
c.class=="memory"and c.description=="Memory bank"then b[#b+1]=c end end;return b end;local w,A;local function B()
local a,b=pcall(function()return u.totalMemory()end)return a and b or nil end;function s.noteDeviceInfo(a)
w,A=x(a),B()end
local function C()local a=B()if w and a and A==a then return w end
local b,c=pcall(function()return
u.getDeviceInfo()end)if not b then return nil end;s.noteDeviceInfo(c)return w end;function s.ramBanks(a)local b=(a==nil)and C()or x(a)
return b and#b or nil end
function s.ramSticks(a)
local c=(a==nil)and C()or x(a)if not c or#c==0 then return nil end;local b={}for j,k in ipairs(c)do
b[j]=G[tostring(k.clock)]if not b[j]then return nil end end
local h,e=pcall(function()return
u.totalMemory()end)
local f=h and tonumber(e)and tonumber(e)/1024;if not f then return nil end;local g,d
for i=0,2^#b-1 do local j,k,l={},0,i;for m,n in ipairs(b)do j[m]=n[l%2+1]k=
k+j[m]l=math.floor(l/2)end
if math.abs(
k-f)<1 then
table.sort(j,function(n,o)return n>o end)local m=table.concat(j,",")if d and d~=m then return nil end;g,d=j,m end end;return g end
function s.ramSummary(b,a,c)if b==nil then b=s.ramSticks()end
if
type(b)=="table"and#b>0 then local f={}for j=1,#b do f[j]=b[j]end
table.sort(f,function(i,j)return i>j end)local g,e,d={},nil,0;local function h()if e then
g[#g+1]=(d>1 and(d.."x ")or"")..e end end
for j,i in ipairs(f)do local k=
s.stickTier(i)or(i.."K")if k==e then d=d+1 else h()e,d=k,1 end end;h()return table.concat(g," + ")end
if a==nil then
local e,d=pcall(function()return u.totalMemory()end)if e and tonumber(d)then
a=math.floor(tonumber(d)/1024)end end;a=math.floor(tonumber(a)or 0)c=tonumber(c)or
s.ramBanks()or 0;if a<=0 then return"?"end;if c==1 then return
s.stickTier(a)or(a.."K")end;if c>1 then return c..
" sticks, "..a.."K"end;return a.."K"end
local function H()local a=s.ramSticks()
if a and#a>0 then local c=1;for e,d in ipairs(a)do local f=z[d]
if f and f.num>c then c=f.num end end;return c end;local b=u.totalMemory()
if b>=786432 then return 3 elseif b>=262144 then return 2 else return 1 end end
local function I(a)local c,b=pcall(a.spaceTotal)if not c or not b then return 1 end;if
b>=4194304 then return 3 elseif b>=2097152 then return 2 else return 1 end end
function s.scan()t={}
for b,a in v.list()do local c={address=b,type=a,proxy=nil,tier=nil,label=nil}
if
a=="gpu"then c.proxy=v.proxy(b)c.tier=E(c.proxy)elseif a=="filesystem"then
c.proxy=v.proxy(b)c.tier=I(c.proxy)local d,e=pcall(c.proxy.getLabel)c.label=
(d and e)or"Unnamed"local f,g=pcall(c.proxy.spaceTotal)c.spaceTotal=(
f and g)or 0;local h,i=pcall(c.proxy.spaceUsed)c.spaceUsed=(
h and i)or 0 elseif a=="drive"then c.proxy=v.proxy(b)
c.unmanaged=true;local d,e=pcall(c.proxy.getCapacity)
c.capacity=(d and e)or 0;local f,g=pcall(c.proxy.getSectorSize)
c.sectorSize=(f and g)or 0;local h,i=pcall(c.proxy.getPlatterCount)
c.platters=(h and i)or 1 end;if not t[a]then t[a]={}end;t[a][#t[a]+1]=c end;t["_cpu_tier"]=F()t["_mem_tier"]=H()end;function s.list(a)return t[a]or{}end
function s.primary(a)local b=t[a]if b and#b>0 then local c=b[1]
if
not c.proxy then local d,e=pcall(v.proxy,c.address)if d then c.proxy=e end end;return c end;return nil end
function s.proxy(a)local b=s.primary(a)return b and b.proxy end;function s.count(a)local b=t[a]return b and#b or 0 end;function s.has(a)return
s.count(a)>0 end
function s.systemInfo()local a=s.primary("gpu")
return
{cpuTier=
t["_cpu_tier"]or 1,memTier=t["_mem_tier"]or 1,memTierName=s.ramSummary(),gpuTier=a and a.tier or 0,totalMem=u.totalMemory(),freeMem=u.freeMemory(),components=s.componentCount(),canEncrypt=
u.totalMemory()>=262144,canMultiUser=u.totalMemory()>=196608,canNetwork=s.has("modem"),hasTunnel=s.has("tunnel"),hasWireless=false,hasScreen=s.has("screen"),hasKeyboard=s.has("keyboard"),isHeadless=
not s.has("gpu")and not s.has("screen")}end;local y
local function J()y=y or
load("local a=... return #(".. ("a.."):rep(159).."a)","=collect")
local b="................................"while#b*160 <2.5*u.totalMemory()do b=b..b end
y(b)end
local function D()if type(collectgarbage)=="function"then return
(pcall(collectgarbage,"collect"))end;if
not u.totalMemory then return false end;pcall(J)return true end
function s.freeMemory(a)local function c()return
(u.freeMemory and u.freeMemory())or 0 end;local b=c()if a and b>=a then
return b,false end;D()local d=c()return(d>b)and d or b,true end;function s.reclaim()return D()end
function s.componentCount()local a=0;for c,b in pairs(t)do
if type(b)=="table"then a=a+#b end end;return a end
function s.checkWireless()local a=s.primary("modem")if a and a.proxy then local b,c=pcall(function()
return a.proxy.isWireless()end)if b then
return c end end;return false end
function s.handleComponentAdded(b,a)if not t[a]then t[a]={}end;for e,d in ipairs(t[a])do
if d.address==b then return end end
local c={address=b,type=a,proxy=nil,tier=nil}t[a][#t[a]+1]=c end;function s.handleComponentRemoved(b,a)
if t[a]then for c,d in ipairs(t[a])do
if d.address==b then table.remove(t[a],c)break end end end end
function s.report()
local a={}a[#a+1]="=== TOS Hardware Report ==="local b=s.systemInfo()
a[#a+1]=string.format("CPU Tier: %d | GPU Tier: %d | RAM: %s",b.cpuTier,b.gpuTier,
b.memTierName or("Tier "..b.memTier))
a[#a+1]=string.format("Memory: %dKB / %dKB",math.floor(b.freeMem/1024),math.floor(b.totalMem/
1024))
a[#a+1]=string.format("Total components: %d",b.components)a[#a+1]=""
for d,c in pairs(t)do
if type(c)=="table"and#c>0 then a[#a+1]=string.format("  %-16s x%d",d,
#c)
for f,e in ipairs(c)do local g=""if e.tier then
g=g.." T"..e.tier end
if e.label then g=g..' "'..e.label..'"'end
a[#a+1]=string.format("    %s%s",e.address:sub(1,8).."...",g)end end end;return table.concat(a,"\n")end;return s