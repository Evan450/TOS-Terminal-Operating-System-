
local aP,aQ,aK,aW,aX,aY,aZ,bm,a_,ba,bn,aJ,bo="/init.lua","/tos/kernel/init.lua","Cancelled.","Choice","^(.*)/[^/]+$","^(.+)/[^/]+$","delete","filesystem","install.choice","minimal","number","string","tablet"local aD=require("component")local aE=require("computer")
local aO=require("term")local az=nil
pcall(function()az=require(bm)end)local aM=aD.gpu;local function ay(a)
if aM and aM.setForeground then pcall(aM.setForeground,a)end end;local function aC(a)ay(0x00FF00)
print("  + "..a)ay(0xFFFFFF)end;local function aA(a)ay(0xFFFF00)
print("  ! "..a)ay(0xFFFFFF)end;local function aF(a)ay(0xFF0000)
print("  X "..a)ay(0xFFFFFF)end;local bb={}
local function aB(a,b)return bb[a]or b end
local function bp(a,b,c)local e={{code="en",name="English"}}local d={}
for f in b(a)do d[#d+1]=f end;table.sort(d)
for g,f in ipairs(d)do local i=f:match("^(%a+)%.lang$")local j=i and
c(a.."/"..f)local k=j and load(j,"="..f,"t",{})local l,h=false,
nil;if k then l,h=pcall(k)end
if l and type(h)=="table"and
type(h.strings)=="table"then local m=
type(h.meta)=="table"and h.meta or{}
e[#e+1]={code=i,name=tostring(m.name or i),strings=h.strings}end end;return e end
local function bq(b,a,c)if not b or type(a)~=aJ then return nil end
a=a:gsub("\r?\n$","")if a==""then return c end;return a end
local aR=setmetatable({},{__tostring=function()return aK end})
local function aG(c,b,a)ay(0xFFFF00)io.write(c)
if b then ay(0xAAAAAA)io.write(" ["..
table.concat(b,"/").."]")end;if a then ay(0x888888)
io.write(" (default: "..a..")")end;ay(0xFFFFFF)io.write(": ")local d,e
if aO and
aO.read then d,e=pcall(aO.read)else d,e=pcall(io.read)end;local f=bq(d,e,a)if f==nil then print()error(aR,0)end;return f end
local function aH(a,b)local c=aG(a,{"y","n"},b or"y")return c:lower()=="y"or
c:lower()=="yes"end;local aS="discover"local aN=false
local bc="dcdafa5342333048be0ad519911a6bd1ecffefcffde73879a4e246fc20d7fd8b"local br="1.5.0"
local bd={"/tos","/tos/kernel","/tos/kernel/net","/tos/shell","/tos/compat","/tos/peripheral","/tos/shell/panels","/etc","/etc/rc.d","/home","/public","/root","/usr","/usr/bin","/usr/lib","/usr/modules","/var","/var/log","/var/run","/var/pkg","/var/pkg/installed","/tmp"}
local bs={"████████  ████████  ████████","   ██     ██    ██  ██      ","   ██     ██    ██  ████████","   ██     ██    ██        ██","   ██     ████████  ████████"}
local function bt()ay(0x00AAFF)for b,a in ipairs(bs)do print("   "..a)end
ay(0xFFFFFF)print()ay(0x00FF66)print("   Strata Systems LLC")
ay(0xFFFFFF)ay(0xAAAAAA)
print("   Terminal Operating System — Setup v"..br)ay(0xFFFFFF)print()end
local function bu(a)if not az then return nil end;if type(a)==aJ and a~=""then local d=a:sub(-1)=="/"and
a:sub(1,-2)or a
if az.exists(d..aQ)then return d end end;local b=
os.getenv and os.getenv("_")or nil
if b then local d=b:match(aX)if d and d~=""and az.exists(
d..aQ)then return d end end;local c=aE.getBootAddress()
for d in aD.list(bm)do
if d~=c then
local f,e=pcall(aD.proxy,d)if not f then e=nil end
local g,h=pcall(function()return e and e.exists(aQ)end)
local i,j=pcall(function()return e and e.exists("/install.lua")end)
if g and i and h and j then
if az.mounts then local l,k=pcall(az.mounts)if l and k then
for m,n in k do local o,p=m,n;if type(m)==
aJ then o,p=n,m end;if type(o)=="table"and o.address==d then return
tostring(p)end end end end end end end;return nil end
local function bv()local a={}a.totalMem=aE.totalMemory()a.freeMem=aE.freeMemory()a.memKB=math.floor(
a.totalMem/1024)if aM then local d,e=aM.maxResolution()
a.maxW,a.maxH=d,e
if d>=160 then a.gpuTier=3 elseif d>=80 then a.gpuTier=2 else a.gpuTier=1 end end
local c=aE.getBootAddress()local aC,b=pcall(aD.proxy,c)if not aC or not b then
b={spaceTotal=function()return 0 end,spaceUsed=function()return 0 end}end
a.diskTotal=b.spaceTotal()
a.diskFree=math.max(0,a.diskTotal-b.spaceUsed())a.diskKB=math.floor(a.diskTotal/1024)a.diskFreeKB=math.floor(
a.diskFree/1024)
a.hasModem,a.hasWireless,a.hasTunnel,a.hasDataCard=false,false,false,false;a.hasGPU,a.hasScreen,a.hasKeyboard=false,false,false
for e,d in aD.list()do
if d=="modem"then
a.hasModem=true
pcall(function()a.hasWireless=aD.proxy(e).isWireless()end)elseif d=="tunnel"then a.hasTunnel=true elseif d=="data"then a.hasDataCard=true elseif d=="gpu"then a.hasGPU=true elseif d==
"screen"then a.hasScreen=true elseif d=="keyboard"then a.hasKeyboard=true end end;a.lua53=load("return 1<<1")~=nil;a.luaName=
type(_VERSION)==aJ and _VERSION or"Lua"return a end
local function bw(a)ay(0x00AAFF)print("--- Hardware Detected ---")
ay(0xAAAAAA)
print(string.format("  RAM:      %dKB total (%dKB free)",a.memKB,math.floor(a.freeMem/1024)))
print(string.format("  GPU:      Tier %d (%dx%d max)",a.gpuTier or 1,a.maxW or 50,a.maxH or 16))
print(string.format("  Disk:     %dKB total (%dKB free)",a.diskKB,a.diskFreeKB))
print(string.format("  Network:  %s",a.hasModem and
(a.hasWireless and"Wireless"or"Wired")or"None"))
if a.hasTunnel then print("  Tunnel:   Linked card detected")end
print(string.format("  Crypto:   %s",a.hasDataCard and"Hardware (data card)"or"Software"))if a.lua53 ~=nil then
print(string.format("  CPU:      %s%s",a.luaName or"Lua",a.lua53 and""or"  (TOS needs 5.3 or 5.4)"))end
ay(0xFFFFFF)print()local b=a.hasModem or a.hasTunnel
if a.memKB<1024 or
(b and a.memKB<1280)then
if b then
aA("Not enough memory: with a network card TOS needs 1.25 MB (1 MB without one).")else
aA("Not enough memory: TOS needs at least 1 MB (one Tier 3.5 stick).")end
aA("With less its commands do not load, or it does not boot.")elseif a.memKB<1536 then
aA("TOS will start at the command line: the full interface needs 1.5 MB.")end;print()end
local function be(a)local c=a.."/tos/system_manifest.lua"if not az.exists(c)then return nil,
"no manifest at "..c end
local d=io.open(c,"r")if not d then return nil,"cannot open manifest"end
local b=d:read("*a")d:close()if not b then return nil,"empty manifest"end
if
#b>256*1024 then return nil,"manifest exceeds 256 KB sanity cap"end;local h,e=pcall(require,"kernel.serialize")
if h and e and e.decode then local k,l=e.decode(b,{maxBytes=
256*1024})
if
k and type(k)=="table"then return k elseif k==nil then
aA("manifest serialize.decode failed ("..
tostring(l).."); falling back to constrained load()")end end;local g,i=load(b,"=manifest","t",{})if not g then return nil,
"manifest parse error: "..tostring(i)end;local j,f=pcall(g)
if
not j then return nil,"manifest run error: "..tostring(f)end
if type(f)~="table"then return nil,"manifest did not return a table"end;return f end
local function bx(b,a)if b then return true end;a=a or""
if az.exists(a.."/etc/users.dat")then local c=io.open(a..
"/etc/users.dat","r")
if c then local d=c:read("*a")
c:close()
if d and#d>0 then
aA("Existing TOS install detected (/etc/users.dat is populated).")
aA("Re-installing will overwrite users, configuration, and the")
aA("system tree but will NOT delete user data under /home or /tmp.")ay(0xFFFF00)
io.write("Type FORCE-WIPE to confirm: ")ay(0xFFFFFF)local e=io.read()or""if e~="FORCE-WIPE"then
aF("Install aborted by safety check.")return false end end end end;return true end
local function by(a,b)local d=io.open(a,"r")if not d then return false,"open source"end
local c=io.open(b,"w")if not c then d:close()return false,"open dest"end
while true do
local e=d:read(4096)if not e then break end;local f,g,h=pcall(c.write,c,e)
if not f or not g then d:close()
pcall(c.close,c)return false,
"write: "..tostring(f and(h or"failed")or g)end end;d:close()
if c.flush then local e,f,g=pcall(c.flush,c)
if not e or not f then
pcall(c.close,c)return false,"write: "..
tostring(e and(g or"flush failed")or f)end end;c:close()return true end
local function bz(c,d,a,b)a=a or""local e,f={},{}
for h,g in ipairs(d)do local i=a..g.path
if not az.exists(i)then
e[#e+1]=i else
local j=(b and b[g.path])or az.size(c..g.path)or 0;local k=az.size(i)or 0;if j~=k then
f[#f+1]=string.format("%s (src=%d dst=%d)",i,j,k)end end end;return e,f end;local bf=512
local function bg(d,e,b,c,a)a=a or""local f,g=0,{}
for i,h in ipairs(e)do local k=b(d..h.path)or 0;if
c(a..h.path)then
f=f+math.max(0,k- (b(a..h.path)or 0))else f=f+k+bf end
local j=h.path:match(aY)while j and j~=""and not g[j]do g[j]=true;if not c(a..j)then f=f+bf end
j=j:match(aY)end end;return f end
local function aT(c,d)
local e,a=pcall(az.get,(c==nil or c=="")and"/"or c)
local f,b=pcall(az.get,(d==nil or d=="")and"/"or d)return
e and f and a and b and a.address==b.address or false end
local function bA(a)
local d,b=pcall(az.get,(a==nil or a=="")and"/"or a)if not d or not b then return nil end;local e,c=pcall(b.spaceTotal)
local f,g=pcall(b.spaceUsed)
if not(e and f)or type(c)~=bn or c<=0 then return nil end;return c-g end
local function bB(a)local b,c={},nil;for e,d in ipairs(a)do
b[e]=(d.free==nil)or(d.free>=d.need)end;for d,e in ipairs(a)do
if e.isBoot and b[d]then c=d;break end end;if not c then
for d=1,#a do if b[d]then c=d;break end end end;return c,b end
local function bC(a)local b={positional={}}local c=1
while c<=#a do local d=a[c]
if
d=="-h"or d=="--help"or d=="-?"or d=="/?"then b.help=true elseif d=="--configure"then b.configure=true elseif d==
"--temporary"then b.temporary=true elseif d=="--profile"then c=c+1;if a[c]==ba or a[c]=="full"then
b.profile=a[c]else
b.unknown=b.unknown or("--profile "..tostring(a[c]))end elseif type(d)==aJ and d:sub(1,1)==
"-"then b.unknown=b.unknown or d else
b.positional[#b.positional+1]=d end;c=c+1 end;return b end;local function bh(a,b)if b~=ba then return a end;local c={}
for e,d in ipairs(a)do if d.floor then c[#c+1]=d end end;return c end
local function bD(a)
local b={"-- Written by install.lua: the files this profile installed.","return {"}
for d,c in ipairs(a)do
local e={string.format("path = %q",c.path),"critical = "..
tostring(c.critical==true)}if c.floor then e[#e+1]="floor = true"end;if c.hash then
e[#e+1]=string.format("hash = %q",c.hash)end;b[#b+1]="  { "..
table.concat(e,", ").." },"end;b[#b+1]="}"return table.concat(b,"\n").."\n"end
local function bE()local a={}if not(az and az.mounts)then return a end
local c,b=pcall(az.mounts)if not c or type(b)~="function"then return a end
for d,e in b do local g,h=d,e;if
type(d)==aJ then g,h=e,d end
local f=type(g)=="table"and g.address or nil
if f and type(h)==aJ then a[f]=a[f]or{}a[f][#a[f]+1]=h end end;return a end
local function bF(a)
for c,b in ipairs(a)do if b:sub(1,5)=="/mnt/"then return b end end;for c,b in ipairs(a)do if b~="/"then return b end end;return nil end
local function aL(a)if a>=1024*1024 then
return string.format("%.1f MB",a/1024/1024)end;return
string.format("%d KB",math.floor(a/1024))end
local function bi(a,b)local e=bE()local f=aE.getBootAddress()local g=
aE.tmpAddress and aE.tmpAddress()or nil;local h=
a:sub(-1)=="/"and a:sub(1,-2)or a;local c,d={},0
for i in aD.list(bm)do
local k,j=pcall(aD.proxy,i)local l,m=false,true;if k and j then l,m=pcall(j.isReadOnly)end
if
i~=g and k and j and l and not m then local o=e[i]or{}local p=i==f
local n=p and""or bF(o)local q=false;for s,r in ipairs(o)do if r==h then q=true end end
if q then elseif not n then d=d+1 else
local r={address=i,prefix=n,isBoot=p}local t,u=pcall(j.getLabel)r.label=t and u or nil
local v,s=pcall(j.spaceTotal)local w,x=pcall(j.spaceUsed)if
v and w and type(s)==bn and s>0 then r.total,r.free=s,s-x end
local y,z=pcall(j.exists,aP)local A,B=pcall(j.exists,aQ)r.hasInit=y and z or false;r.hasTos=A and B or
false
r.need=b and bg(a,b,az.size,az.exists,n)or 0;if aN and aT(a,n)then r.need=0 end;c[#c+1]=r end end end
table.sort(c,function(i,j)if i.isBoot~=j.isBoot then return i.isBoot end;return
i.prefix<j.prefix end)return c,d end
local function aU(a)
local b=a.isBoot and"the boot drive"or("the drive at "..a.prefix)
if a.label and a.label~=""then b=b..' "'..a.label..'"'end;return b end
local function bj(a,b)local c,f=bi(a,b)if#c==0 then
return{address=aE.getBootAddress(),prefix="",isBoot=true,need=0}end;local d,e=bB(c)
if#c==1 and d==1 then return c[1]end;ay(0x00AAFF)
print(aB("install.where","--- Where should TOS go? ---"))ay(0xFFFFFF)
for h,g in ipairs(c)do if g.isBoot and g.free and g.free<g.need then
aA(string.format("The boot drive has %s free; TOS needs %s.",aL(g.free),aL(g.need)))end end
for h,g in ipairs(c)do
local j=string.format("  %d. %s%s",h,g.isBoot and"Boot drive"or g.prefix,
(g.label and
g.label~="")and('  "'..g.label..'"')or"")if e[h]then ay(0xFFFFFF)else ay(0x888888)end
print(j.. (
h==d and"   <- default"or""))
local k=
g.total and string.format("%s, %s free",aL(g.total),aL(g.free))or"size unknown"local i={}if g.hasTos then i[#i+1]="has TOS"elseif g.hasInit then i[#i+1]="has an OS"else
i[#i+1]="empty"end;if not e[h]then i[#i+1]="too small: needs "..
aL(g.need)end
ay(0xAAAAAA)
print("     "..k.."; "..table.concat(i,", "))end;ay(0xFFFFFF)if f>0 then
aA(f.." more drive(s) are not mounted, so they are not listed.")end
if not d then print()
aF("None of these drives has room for TOS.")
aA("Install onto a bigger drive: a Tier 3 drive (4 MB) holds OpenOS and")
aA("TOS together; a Tier 2 drive (2 MB) only holds TOS on its own.")return nil,"space"end;print()
while true do
local h=aG(aB("install.which_drive","Install on which drive? (0 = cancel)"),nil,tostring(d))local g=tonumber(h)if g==0 then return nil end
if g and c[g]then
if e[g]then return c[g]end
aA("That drive is too small: TOS needs "..aL(c[g].need)..".")else aA("Type a number from the list.")end end end
local function bG()local b=bi("",nil)local a={}
for e,d in ipairs(b)do if d.hasTos then a[#a+1]=d end end;if#a==0 then
aF("No drive holds a TOS installation to configure.")
aA("Insert the TOS install disk to install it first.")return nil end;if
#a==1 then return a[1]end;ay(0x00AAFF)
print("--- Which TOS should be configured? ---")ay(0xFFFFFF)
for e,d in ipairs(a)do
print(string.format("  %d. %s%s",e,d.isBoot and"Boot drive"or d.prefix,
(
d.label and d.label~="")and('  "'..d.label..'"')or""))end;print()
while true do
local d=aG("Configure which drive? (0 = cancel)",nil,"1")local c=tonumber(d)if c==0 then return nil end
if c and a[c]then return a[c]end;aA("Type a number from the list.")end end
local function bH(b,a,c)a=a or""local f,k=c,nil;if not f then f,k=be(b)end;if not f then
aF("Cannot load install manifest: "..tostring(k))return false end;aC("Manifest loaded: "..
#f.." files declared")
local h=bg(b,f,az.size,az.exists,a)local j=aN and aT(b,a)if j then h=0 end;local g=bA(a)
if g and h>g then print()
aF(string.format("Not enough space: TOS needs %d KB on this drive, and %d KB is free.",math.ceil(
h/1024),math.floor(g/1024)))
aA("Nothing was copied. Install onto a bigger drive: a Tier 3 drive")
aA("(4 MB) holds OpenOS and TOS together; a Tier 2 drive (2 MB) only")aA("holds TOS on its own.")return false,"space"end;if g then
aC(string.format("Space: TOS needs %d KB, and %d KB is free",math.ceil(h/1024),math.floor(g/1024)))end;print()
ay(0x00AAFF)
print(aB("install.dirs","--- Creating directories ---"))ay(0xFFFFFF)local l={}
for o,n in ipairs(f)do local p=n.path:match(aY)
while p and p~=""and
not l[p]do l[p]=true;if not az.isDirectory(a..p)then
az.makeDirectory(a..p)end;p=p:match(aY)end end;for o,n in ipairs(bd)do if not az.isDirectory(a..n)then
az.makeDirectory(a..n)end end
aC("Directory structure created")print()ay(0x00AAFF)
print(aB("install.copying","--- Copying system files ---"))ay(0xFFFFFF)local i,d=0,0;local e={}local m=j and{}or nil
for o,n in ipairs(f)do
local p=b..n.path;local q=a..n.path
if not az.exists(p)then d=d+1
e[#e+1]="missing on disk: "..n.path elseif(az.size(p)or 0)==0 then d=d+1
e[#e+1]="empty on the install disk (out of space?): "..n.path else local r,s
if j then m[n.path]=az.size(p)
if az.exists(q)then az.remove(q)end;r=az.rename(p,q)and az.exists(q)end;if not r then r,s=by(p,q)end;if r then i=i+1 else d=d+1
e[#e+1]=n.path..": "..tostring(s)end end end;print()
if d==0 then aC("Copied "..i.." files")else
aF("Copied "..i..
" files, "..d.." FAILED:")for n=1,math.min(5,#e)do aA("  "..e[n])end
if#e>5 then aA("  (+"..
(#e-5).." more)")end end;print()
if d==0 then ay(0x00AAFF)
print(aB("install.verifying","--- Verifying copy ---"))ay(0xFFFFFF)local n,o=bz(b,f,a,m)
if#n==0 and#o==0 then aC("All "..
#f.." files verified")else
if#n>0 then
aF(#n.." files MISSING after copy:")for p=1,math.min(5,#n)do aA("  "..n[p])end;d=d+#n end
if#o>0 then
aF(#o.." files have WRONG SIZE after copy:")for p=1,math.min(5,#o)do aA("  "..o[p])end;d=d+#o end end;print()end;return d==0 end;local bk={"/bin","/boot","/lib"}local aI="/init.lua.pre-tos"
local function bI(a)a=a or""if
not az or not az.exists(
a..aP)or az.exists(a..aI)then return false end
local c=io.open(a..aP,"r")if not c then return false end;local b=c:read("*a")c:close()if not b or b==""or
b:find("_TOS",1,true)then return false end
local d=io.open(a..aI,"w")if not d then return false end;d:write(b)d:close()
return az.exists(a..aI)end;local bl="/openos"
local function bJ(a)for c,b in
ipairs({"/home","/mnt","/tmp","/dev","/openos",aP})do
if a==b or a:sub(1,#b+1)==b.."/"then return false end end
if
a:find("tos%-netinstall")or a=="/bootstrap.lua"then return false end;return true end
local function bK(a)a=a or""local b={}
local function c(d)
local f,e=pcall(az.list,(a..d)==""and"/"or(a..d))if not f or not e then return end
for g in e do local h=(d=="/"and""or d).."/"..
tostring(g):gsub("/$","")if bJ(h)and aT(a..
h,a)then
if az.isDirectory(a..h)then c(h)else b[#b+1]=h end end end end;c("/")return b end
local function bL(a,b,c)local e={}for g,f in ipairs(c or{})do e[f.path]=true end;local d={}
for g,f in
ipairs(b or{})do if
not e[f]and az.exists(a..f)and not az.isDirectory(a..f)then d[#d+1]=f end end;return d end
local function bM(a,b,c)local e,f=0,{}
for h,g in ipairs(b)do local j
if c=="move"then local l=a..bl..g;local k=l:match(aX)if k and not
az.exists(k)then az.makeDirectory(k)end;j=az.rename(
a..g,l)else j=az.remove(a..g)end;if j then e=e+1 end;local i=g:match(aX)
while i and i~=""do f[i]=true;i=i:match(aX)end end;local d={}for g in pairs(f)do d[#d+1]=g end
table.sort(d,function(g,h)return#g>#h end)
for h,g in ipairs(d)do local j,i=pcall(az.list,a..g)
local k=j and i and i()==nil;if k then az.remove(a..g)end end;return e end
local function bN(a)a=a or""if not az then return false end;for c,b in ipairs(bk)do
if az.exists(a..b)then return true end end;return false end
local function bO(a)a=a or""local b={}if not az then return b end;for d,c in ipairs(bk)do
if az.exists(a..c)then
local e=pcall(az.remove,a..c)if e and not az.exists(a..c)then b[#b+1]=c end end end
if#b>0 and az.exists(a..
aI)then pcall(az.remove,a..aI)if not
az.exists(a..aI)then b[#b+1]=aI end end;return b end
local function bP(a,b)
if aD.isAvailable("data")then local k,j=pcall(aD.data.sha256,a)
if k and
type(j)==aJ and#j==32 then return
(j:gsub(".",function(l)
return("%02x"):format(l:byte())end))end end
local c=io.open(b.."/tos/kernel/sha256.lua","r")if not c then return nil end;local e=c:read("*a")c:close()
local f=e and
load(e,"=sha256","t",{string=string,table=table,math=math,tonumber=tonumber,tostring=tostring,type=type,select=select,ipairs=ipairs,pairs=pairs,error=error,assert=assert,setmetatable=setmetatable})if not f then return nil end;local g,d=pcall(f)if not
(g and type(d)=="table"and d.hex)then return nil end
local h,i=pcall(d.hex,a)return h and i or nil end
local function bQ(b,a)if type(a)~=bn or a<=0 then return nil end
if b>a then return
string.format(
"This BIOS is %d bytes and the EEPROM holds %d:\n".."it is the unminified source, not a release build.",b,a)end;return nil end
local function bR(a)local e=a.."/bios.lua"if not az.exists(e)then return end
local d=io.open(e,"r")
if not d then aA("Could not read bios.lua")print()return end;local b=d:read("*a")d:close()if not b or#b==0 then
aA("Empty bios.lua")print()return end
local c=aD.list("eeprom")()local f,g=false,nil
if c then f,g=pcall(aD.invoke,c,"getSize")end;local h=bQ(#b,f and g or nil)
if h then
for l in h:gmatch("[^\n]+")do aA(l)end
aA("Skipping the BIOS flash. The BIOS this machine has boots TOS too; flash")
aA("a release's bios.lua later if you want TOS's own (flash /bios.lua).")print()return end;local i=bP(b,a)
local j=i and(i:sub(1,16).."...")or"(unavailable)"ay(0xFFFF00)
print(aN and"The download includes a TOS BIOS."or
"A TOS BIOS was found on the install disk.")
print("Flashing it replaces your current EEPROM code.")
print("  size:        "..#b.." bytes")print("  SHA-256:     "..j)ay(0xFFFFFF)
ay(0xFFFF00)io.write('Type "flash" to confirm BIOS reflash: ')
ay(0xFFFFFF)local k=io.read()or""if k~="flash"then aC("Skipped BIOS flash")
print()return end
if c then local l=aD.proxy(c)
local m,n=pcall(l.set,b)
if m then pcall(l.setLabel,"TOS BIOS")
aC("BIOS flashed! Label set to 'TOS BIOS'")else
aA("The EEPROM refused the BIOS ("..tostring(n).."); it was left as it was.")end else aA("No EEPROM found")end;print()end
local function bS(a)local b={}ay(0x00AAFF)
print(aB("install.device","--- Device Setup ---"))ay(0xFFFFFF)print()
print(aB("install.device_q","What type of device is this?"))ay(0xAAAAAA)
print(aB("install.device_1","  1. Computer  (desktop, tower with screen)"))
print(aB("install.device_2","  2. Tablet    (portable, battery-powered)"))
print(aB("install.device_3","  3. Server    (rack blade, typically headless)"))ay(0xFFFFFF)local c=aG(aB(a_,aW),{"1","2","3"},"1")
if
c=="2"then b.device=bo;b.showBattery=true;b.powerSave=true
aC("Tablet mode (battery monitoring on)")elseif c=="3"then b.device="server"b.headless=true;b.autoServices=true
aC("Server mode (headless boot, services auto-start)")print()ay(0xFFFF00)print("  Server rack checklist:")
ay(0xAAAAAA)
if a.hasModem or a.hasTunnel then aC("Network card detected")else
aA("No modem or linked card! The server will be unreachable.")
aA("Insert a network card in the rack before rebooting.")end
if not a.hasGPU and not a.hasScreen then
aC("Headless (no GPU/screen) — normal for servers")else
aA("GPU or screen detected — will boot headless anyway.")
aA("Remove them to free rack slots, or choose Computer mode.")end;ay(0xFFFFFF)else b.device="computer"b.showBattery=false;b.powerSave=false
aC("Computer mode")end;print()
math.randomseed(math.floor(aE.uptime()*1000)+
aE.freeMemory())
b.hostname=aG(aB("install.hostname","Hostname"),nil,"tos-"..
string.format("%04x",math.random(0,0xFFFF)))aC("Hostname: "..b.hostname)print()
ay(0x00AAFF)
print(aB("install.security","--- Security ---"))ay(0xFFFFFF)print()
print(aB("install.security_q","Security level:"))ay(0xAAAAAA)
print(aB("install.security_1","  1. Standard  (login + lockout after 5 failures)"))
print(aB("install.security_2","  2. Relaxed   (login, no lockout)"))
print(aB("install.security_3","  3. Open      (allows guest access)"))ay(0xFFFFFF)local d=aG(aB(a_,aW),{"1","2","3"},"1")
if
d=="3"then b.guestAccess=true;b.autoLockout=false;b.maxAttempts=999
aC("Security: Open")elseif d=="2"then b.guestAccess=false;b.autoLockout=false;b.maxAttempts=999
aC("Security: Relaxed")else b.guestAccess=false;b.autoLockout=true;b.maxAttempts=5
aC("Security: Standard")end;print()
print(aB("install.accounts_q","Who may add, remove and change user accounts?"))ay(0xAAAAAA)
print(aB("install.accounts_1","  1. Root only"))
print(aB("install.accounts_2","  2. Root, and admins for ordinary accounts"))ay(0xFFFFFF)
b.accountAdmins=aG(aB(a_,aW),{"1","2"},"1")=="2"
aC(b.accountAdmins and"Accounts: root, and admins for ordinary accounts"or
"Accounts: root only")print()
print(aB("install.trust_1","The Optional Utilities are signed by their publisher. Trusting"))
print(aB("install.trust_2","the key makes them install as trusted; `pkg trust` undoes it."))
b.trustOfficial=aH(aB("install.trust_q","Trust the Optional Utilities publisher?"))
aC(b.trustOfficial and"Optional Utilities key: trusted"or"Optional Utilities key: not trusted")print()
if a.hasModem or a.hasTunnel then ay(0x00AAFF)
print(aB("install.network","--- Network ---"))ay(0xFFFFFF)print()
b.encryptComms=aH(aB("install.encrypt","Encrypt network communications?"))
aC("Encryption: ".. (b.encryptComms and"on"or"off"))
local e=aG(aB("install.port","Listen port"),nil,"42")b.listenPort=tonumber(e)or 42
aC("Port: "..b.listenPort)print()else b.encryptComms=true;b.listenPort=42 end
if b.device==bo then ay(0x00AAFF)print("--- Tablet Options ---")
ay(0xFFFFFF)print()b.lowBatWarn=
tonumber(aG("Low battery warning %",nil,"15"))or 15
b.critBatWarn=tonumber(aG("Critical battery warning %",
nil,"5"))or 5
aC("Battery warnings: "..b.lowBatWarn.."% / "..b.critBatWarn.."%")print()end
b.verbose=aH(aB("install.verbose","Verbose boot? (shows debug messages)"),"n")print()return b end
local function bT(a,b)local c={"return {"}local d={}for f in pairs(a)do d[#d+1]=f end
table.sort(d)
for g,f in ipairs(d)do local h=a[f]if type(h)==aJ then
c[#c+1]=string.format('  [%q] = %q,',f,h)else
c[#c+1]=string.format('  [%q] = %s,',f,tostring(h))end end;c[#c+1]="}"
local e=io.open((b or"").."/etc/tos.cfg","w")
if e then e:write(table.concat(c,"\n"))e:close()return true end;return false end
local function bU(...)local i=bC({...})aN=i.temporary==true;local m,f,h;aO.clear()bt()
if i.help or
i.unknown then if i.unknown and not i.help then
aF("Unknown option: "..tostring(i.unknown))print()end
print("Copies TOS onto a drive, asks a few setup questions, and")print("offers to flash the TOS BIOS.")print()
print("Usage:")
print("  install.lua [source-dir] [--profile minimal|full]")print("  install.lua --configure")
print("  install.lua --help")print()
print("Run it from an install disk (/mnt/<disk>/install.lua), or")
print("let bootstrap.lua stage a download for it.")print()
print("With more than one writable drive it asks which one TOS")
print("goes on; the boot drive is only the default. If the boot")
print("drive is too small it offers the others. TOS can then be")print("made the boot drive at the end.")print()
print("source-dir  a directory holding a TOS release, for")
print("            scripted installs. Normally found by itself.")print()
print("--profile   full is everything. minimal is the command line")
print("            and the core, for a small drive. If no drive")
print("            can hold the full system it offers this anyway.")print()
print("--configure  only change the settings of a TOS that")
print("            is already installed, on whichever drive")
print("            holds it. Also what happens with no")
print("            install disk. (A second drive that holds")
print("            TOS reads as an install disk otherwise.)")return end;local n=bv()bw(n)
if n.lua53 ==false then
aF("TOS needs the Lua 5.3 or 5.4 CPU architecture.")aF("This CPU is set to Lua 5.2.")
aA("Fix: take the CPU out, hold it, and sneak + right-click")
aA("until it says Lua 5.3. Put it back and run this again.")aA("Nothing was installed or changed.")return end
local d=(not i.configure)and bu(i.positional[1])or nil;local g=d~=nil;local p
if g and az.exists(d.."/usr/lang")then
local r=bp(d.."/usr/lang",az.list,function(s)
local t=io.open(s,"r")if not t then return nil end;local u=t:read("*a")t:close()return u end)
if#r>1 then print()for t,u in ipairs(r)do
print("  "..t..". "..u.name)end;local s=
r[tonumber(aG("Language",nil,"1"))or 1]or r[1]if s.strings then bb=s.strings
p=s.code end;print()end end;local a,b="",nil;local j;local e=false;local k=i.profile;local l=false
if g then
aC("Install disk found at: "..d)print()local r=be(d)j=r and bh(r,k)local s;b,s=bj(d,j)
if
not b and s=="space"and not k and r then print()ay(0x00AAFF)
print("--- A smaller install ---")ay(0xFFFFFF)
print("The minimal system is the command line and the core of TOS, with")print("no panels, and takes about 520 KB.")
if
aH(aB("install.minimal_q","Try the minimal system instead?"))then k=ba;j=bh(r,k)print()b,s=bj(d,j)end end
if not b then print()if s~="space"then print(aK)end;return end;a=b.prefix;print()ay(0xFFFF00)
if b.isBoot then
print("TOS will be installed on the current boot drive.")
print("Your /init.lua will be replaced (the current one is kept as")
print("/init.lua.pre-tos; rename it back to boot the old system).")else
print("TOS will be installed on "..aU(b)..".")
print("Its /init.lua will be replaced (the current one, if any, is kept")
print("there as /init.lua.pre-tos). The drive this machine boots from")
print("is not changed unless you choose that at the end.")end;ay(0xFFFFFF)print()if not
aH(aB("install.continue","Continue?"))then print(aK)return end
print()
if not bx(_G._FORCE_WIPE or false,a)then return end;if bI(a)then
aC("Kept the previous /init.lua as "..a..aI)end;if az and not az.exists(a..aQ)then
m=bK(a)end;local t;e,t=bH(d,a,j)
if t=="space"then print()return end
if e and k==ba then local u=a.."/tos/system_manifest.lua"
local v=io.open(u..".tmp","w")local w=v and v:write(bD(j))if v then v:close()end
if w and
az.size(u..".tmp")>0 then az.remove(u)
az.rename(u..".tmp",u)aC("Minimal system: "..#j.." files")else
aA("Could not trim the manifest, so `verify` will list the rest as missing.")end;print()end
if not e then
aF("Install file copy/verify did NOT fully succeed.")
aA("BIOS flash will be skipped to avoid bricking the boot.")
aA("You can retry installation; the partial files won't conflict.")
if not aH("Continue to questionnaire anyway?")then print(aK)return end;print()end;f=e and m and bL(a,m,j)or nil
if f and#f>0 then
ay(0x00AAFF)
print(aB("install.old","--- The old system ---"))ay(0xFFFFFF)ay(0xAAAAAA)
print(#f..
aB("install.old_n"," of the previous system's files are still on this drive,"))
print(aB("install.old_why","among TOS's own (/etc, /usr, /bin, /lib). Your /home is not counted."))
print(aB("install.old_1","  1. Leave them where they are"))
print(aB("install.old_2","  2. Move them into /openos, out of TOS's way"))
print(aB("install.old_3","  3. Delete them"))ay(0xFFFFFF)local u=aG(aB(a_,aW),{"1","2","3"},"2")
h=(u==
"2"and"move")or(u=="3"and aZ)or nil
aC(
h=="move"and"The old system goes into /openos before reboot"or h==aZ and
"The old system is deleted before reboot"or"Leaving the old system's files where they are")print()elseif e and bN(a)then ay(0x00AAFF)
print("--- Clean install ---")ay(0xFFFFFF)ay(0xAAAAAA)
print("OpenOS's own files (/bin, /boot, /lib) are still on this drive.")
print("TOS doesn't use them. Removing them gives a pristine TOS tree;")
print("your data (/home, /tmp, /mnt) and config are left untouched.")
print("This happens last, right before reboot — OpenOS won't be")print("bootable afterward, but TOS will be.")
ay(0xFFFFFF)
l=aH("Remove OpenOS leftovers for a clean install?","n")
aC(l and"Will clean OpenOS leftovers before reboot"or"Leaving OpenOS files in place")print()end else ay(0xFFFF00)
print("No install disk detected - running in configuration mode.")ay(0xFFFFFF)b=bG()if not b then print(aK)return end;a=b.prefix;print(
"Configuring the TOS on "..aU(b)..".")
print()if not aH(aB("install.continue","Continue?"))then
print(aK)return end;print()end;local c=bS(n)c.language=p;ay(0x00AAFF)print("--- Summary ---")
ay(0xAAAAAA)print("  Device:     "..c.device)print("  Hostname:   "..
c.hostname)
print("  Security:   "..
(
c.autoLockout and"Standard"or(c.guestAccess and"Open"or"Relaxed")))
print("  Encryption: ".. (c.encryptComms and"Yes"or"No"))
if c.device==bo then
print("  Battery:    Warn at "..
c.lowBatWarn.."% / "..c.critBatWarn.."%")elseif c.device=="server"then
print("  Headless:   ".. (c.headless and"Yes"or"No"))
print("  Services:   "..
(c.autoServices and"Auto-start"or"Manual"))end
print("  Verbose:    ".. (c.verbose and"Yes"or"No"))
if g and e and f and#f>0 then
print("  Old system: "..
(h=="move"and"move into /openos"or
h==aZ and aZ or"leave in place"))elseif g and e then
print("  Clean inst: "..
(l and"Yes (remove /bin, /boot, /lib)"or"No"))end;ay(0xFFFFFF)print()if not aH("Apply these settings?")then
print(aK)return end;print()ay(0x00AAFF)
print("--- Applying configuration ---")ay(0xFFFFFF)
if az then for s,r in ipairs(bd)do if not az.isDirectory(a..r)then
az.makeDirectory(a..r)end end end;local q=c.trustOfficial;c.trustOfficial=nil;if bT(c,a)then
aC("Configuration saved to "..a.."/etc/tos.cfg")else
aA("Could not save config (defaults will be used)")end
if q then
local r=a.."/etc/pkg_trust.cfg"
if az and az.exists(r)then
aA("A trust store is already there; to add the key, once TOS is up:")aA("  pkg trust add "..aS.." "..bc)else
local s=io.open(r,"w")
if s then
s:write("return {\n  keys = {\n    [\""..
aS.."\"] = \""..bc.."\",\n  },\n}\n")s:close()
aC("Trusted the Optional Utilities key as '"..aS.."'")else
aA("Could not write "..r.."; trust it later with pkg trust add")end end end;aC("Device profile: "..c.device)print()
if g then if e then
bR(d)else
aA("Skipping BIOS flash: file copy did not fully verify.")aA("Re-run install.lua to retry before flashing.")
print()end end;local o=false
if g and e and b and not b.isBoot then ay(0x00AAFF)
print("--- Boot drive ---")ay(0xFFFFFF)
print("TOS is on "..aU(b)..", but this machine")
print("boots from a different drive, so it would start that system.")
if aH("Boot from the TOS drive from now on?")then
local r,s=pcall(aE.setBootAddress,b.address)if r then o=true
aC("Boot drive set to "..b.address:sub(1,8))else
aA("Could not set the boot drive: "..tostring(s))end end
if not o then
aA("The boot drive is unchanged. To switch later, run `lua` and type:")
print("  require('computer').setBootAddress('"..b.address.."')")end;print()end
if g and e and l then ay(0x00AAFF)
print("--- Cleaning OpenOS leftovers ---")ay(0xFFFFFF)local r=bO(a)
if#r>0 then
aC("Removed: "..table.concat(r,", "))
aA("OpenOS is no longer bootable on this drive — reboot into TOS.")else aA("Nothing to remove (already clean).")end;print()end
if g and e and h and f and#f>0 then ay(0x00AAFF)
print(aB("install.old","--- The old system ---"))ay(0xFFFFFF)local r=bM(a,f,h)if a~=nil and az.exists(a..aI)then
if
h=="move"then az.rename(a..aI,a..bl..aP)else az.remove(a..aI)end end
aC(string.format(h=="move"and
"Moved %d file(s) into /openos"or"Deleted %d file(s)",r))if r<#f then
aA((#f-r).." could not be "..
(h=="move"and"moved"or"deleted"))end;print()end
if aN and g and e and d and d:find("tos%-netinstall")then
local function r(s)
if
az.isDirectory(s)then local u,t=pcall(az.list,s)
if u and t then local v={}for w in t do v[#v+1]=w end;for x,w in ipairs(v)do
r(s..
"/"..tostring(w):gsub("/$",""))end end end;pcall(az.remove,s)end;r(d)
if az.exists(d)then
aA("Could not remove the download at "..d.."; delete it to reclaim the space.")else aC("Removed the download at "..d)end;print()end;ay(0x00AAFF)print("--- Installation Complete ---")
ay(0xFFFFFF)print()ay(0x00FF00)
if g and e then
if b and not b.isBoot and not o then
print("TOS is installed, but this machine still boots from another drive.")else
print(aB("install.done","TOS is installed! Reboot to start."))end elseif g then
print("Partial install — re-run from the install disk to retry.")else print("Configuration applied!")end
print(aB("install.first_boot","First boot asks you to set the root password before anything else."))if l then ay(0xFFFF00)
print("Clean install: reboot now — OpenOS libraries were removed.")ay(0xFFFFFF)end
ay(0xFFFFFF)print()if aH(aB("install.reboot_q","Reboot now?"))then
aE.shutdown(true)end end
local bV,aV=xpcall(bU,function(a)if a==aR then return a end;return
(debug and debug.traceback)and
debug.traceback(tostring(a),2)or tostring(a)end,...)if bV then return aV end;if aV~=aR then error(aV,0)end;ay(0xFFFF00)
print(aK)ay(0xFFFFFF)return"cancelled"