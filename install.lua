
local ba,bF,bb,bc,aW,bm,bn,bo,bG,bp,bH,bq,br,bI,bd,aV,be="/etc/tos.cfg","/etc/users.dat","/init.lua","/tos/kernel/init.lua","Cancelled.","Choice","^(.*)/[^/]+$","^(.+)/[^/]+$","computer","delete","filesystem","install.choice","minimal","number","server","string","tablet"local aP=require("component")local aQ=require(bG)
local a_=require("term")local aK=nil
pcall(function()aK=require(bH)end)local aY=aP.gpu;local function aL(a)
if aY and aY.setForeground then pcall(aY.setForeground,a)end end;local function aO(a)aL(0x00FF00)
print("  + "..a)aL(0xFFFFFF)end;local function aM(a)aL(0xFFFF00)
print("  ! "..a)aL(0xFFFFFF)end;local function aR(a)aL(0xFF0000)
print("  X "..a)aL(0xFFFFFF)end;local bs={}
local function aN(a,b)return bs[a]or b end
local function bJ(a,b,c)local e={{code="en",name="English"}}local d={}
for f in b(a)do d[#d+1]=f end;table.sort(d)
for g,f in ipairs(d)do local i=f:match("^(%a+)%.lang$")local j=i and
c(a.."/"..f)local k=j and load(j,"="..f,"t",{})local l,h=false,
nil;if k then l,h=pcall(k)end
if l and type(h)=="table"and
type(h.strings)=="table"then local m=
type(h.meta)=="table"and h.meta or{}
e[#e+1]={code=i,name=tostring(m.name or i),strings=h.strings}end end;return e end
local function bK(b,a,c)if not b or type(a)~=aV then return nil end
a=a:gsub("\r?\n$","")if a==""then return c end;return a end
local bf=setmetatable({},{__tostring=function()return aW end})
local function bt(c,b,a)aL(0xFFFF00)io.write(c)
if b then aL(0xAAAAAA)io.write(" ["..
table.concat(b,"/").."]")end;if a then aL(0x888888)
io.write(" (default: "..a..")")end;aL(0xFFFFFF)io.write(": ")local d,e
if a_ and
a_.read then d,e=pcall(a_.read)else d,e=pcall(io.read)end;local f=bK(d,e,a)if f==nil then print()error(bf,0)end;return f end;local bL={yes="y",no="n"}
local function aU(b,a,c)
while true do local d=bt(b,a,c)if not a then return d end
local e=d:lower():match("^%s*(.-)%s*$")
for g,f in ipairs(a)do if e==f or bL[e]==f then return f end end
aM(aN("install.one_of","Type one of these: ")..table.concat(a,", "))end end
local function bg(c,a,b,d)
while true do local e=tonumber(bt(c,nil,tostring(d)))
if
e and e%1 ==0 and e>=a and e<=b then return math.floor(e)end
aM(aN("install.a_number","Type a whole number:").." "..a.." - "..b)end end
local function aS(a,b)return aU(a,{"y","n"},b or"y")=="y"end;local bh="discover"local aZ=false
local bu="dcdafa5342333048be0ad519911a6bd1ecffefcffde73879a4e246fc20d7fd8b"local bM="1.5.0"
local bv={"/tos","/tos/kernel","/tos/kernel/net","/tos/shell","/tos/compat","/tos/peripheral","/tos/shell/panels","/etc","/etc/rc.d","/home","/public","/root","/usr","/usr/bin","/usr/lib","/usr/modules","/var","/var/log","/var/run","/var/pkg","/var/pkg/installed","/tmp"}
local bN={"████████  ████████  ████████","   ██     ██    ██  ██      ","   ██     ██    ██  ████████","   ██     ██    ██        ██","   ██     ████████  ████████"}
local function bO()aL(0x00AAFF)for b,a in ipairs(bN)do print("   "..a)end
aL(0xFFFFFF)print()aL(0x00FF66)print("   Strata Systems LLC")
aL(0xFFFFFF)aL(0xAAAAAA)
print("   Terminal Operating System — Setup v"..bM)aL(0xFFFFFF)print()end
local function bP(a)if not aK then return nil end;if type(a)==aV and a~=""then local d=a:sub(-1)=="/"and
a:sub(1,-2)or a
if aK.exists(d..bc)then return d end end;local b=
os.getenv and os.getenv("_")or nil
if b then local d=b:match(bn)if d and d~=""and aK.exists(
d..bc)then return d end end;local c=aQ.getBootAddress()
for d in aP.list(bH)do
if d~=c then
local f,e=pcall(aP.proxy,d)if not f then e=nil end
local g,h=pcall(function()return e and e.exists(bc)end)
local i,j=pcall(function()return e and e.exists("/install.lua")end)
if g and i and h and j then
if aK.mounts then local l,k=pcall(aK.mounts)if l and k then
for m,n in k do local o,p=m,n;if type(m)==
aV then o,p=n,m end;if type(o)=="table"and o.address==d then return
tostring(p)end end end end end end end;return nil end
local function bQ()local a={}a.totalMem=aQ.totalMemory()a.freeMem=aQ.freeMemory()a.memKB=math.floor(
a.totalMem/1024)if aY then local d,e=aY.maxResolution()
a.maxW,a.maxH=d,e
if d>=160 then a.gpuTier=3 elseif d>=80 then a.gpuTier=2 else a.gpuTier=1 end end
local c=aQ.getBootAddress()local aO,b=pcall(aP.proxy,c)if not aO or not b then
b={spaceTotal=function()return 0 end,spaceUsed=function()return 0 end}end
a.diskTotal=b.spaceTotal()
a.diskFree=math.max(0,a.diskTotal-b.spaceUsed())a.diskKB=math.floor(a.diskTotal/1024)a.diskFreeKB=math.floor(
a.diskFree/1024)
a.hasModem,a.hasWireless,a.hasTunnel,a.hasDataCard=false,false,false,false;a.hasGPU,a.hasScreen,a.hasKeyboard=false,false,false
for e,d in aP.list()do
if d=="modem"then
a.hasModem=true
pcall(function()a.hasWireless=aP.proxy(e).isWireless()end)elseif d=="tunnel"then a.hasTunnel=true elseif d=="data"then a.hasDataCard=true elseif d=="gpu"then a.hasGPU=true elseif d==
"screen"then a.hasScreen=true elseif d=="keyboard"then a.hasKeyboard=true end end;a.lua53=load("return 1<<1")~=nil;a.luaName=
type(_VERSION)==aV and _VERSION or"Lua"return a end
local function bR(a)aL(0x00AAFF)print("--- Hardware Detected ---")
aL(0xAAAAAA)
print(string.format("  RAM:      %dKB total (%dKB free)",a.memKB,math.floor(a.freeMem/1024)))
print(string.format("  GPU:      Tier %d (%dx%d max)",a.gpuTier or 1,a.maxW or 50,a.maxH or 16))
print(string.format("  Disk:     %dKB total (%dKB free)",a.diskKB,a.diskFreeKB))
print(string.format("  Network:  %s",a.hasModem and
(a.hasWireless and"Wireless"or"Wired")or"None"))
if a.hasTunnel then print("  Tunnel:   Linked card detected")end
print(string.format("  Crypto:   %s",a.hasDataCard and"Hardware (data card)"or"Software"))if a.lua53 ~=nil then
print(string.format("  CPU:      %s%s",a.luaName or"Lua",a.lua53 and""or"  (TOS needs 5.3 or 5.4)"))end
aL(0xFFFFFF)print()local b=a.hasModem or a.hasTunnel
if a.memKB<1024 or
(b and a.memKB<1280)then
if b then
aM("Not enough memory: with a network card TOS needs 1.25 MB (1 MB without one).")else
aM("Not enough memory: TOS needs at least 1 MB (one Tier 3.5 stick).")end
aM("With less its commands do not load, or it does not boot.")elseif a.memKB<1536 then
aM("TOS will start at the command line: the full interface needs 1.5 MB.")end;print()end
local function bw(a)local c=a.."/tos/system_manifest.lua"if not aK.exists(c)then return nil,
"no manifest at "..c end
local d=io.open(c,"r")if not d then return nil,"cannot open manifest"end
local b=d:read("*a")d:close()if not b then return nil,"empty manifest"end
if
#b>256*1024 then return nil,"manifest exceeds 256 KB sanity cap"end;local h,e=pcall(require,"kernel.serialize")
if h and e and e.decode then local k,l=e.decode(b,{maxBytes=
256*1024})
if
k and type(k)=="table"then return k elseif k==nil then
aM("manifest serialize.decode failed ("..
tostring(l).."); falling back to constrained load()")end end;local g,i=load(b,"=manifest","t",{})if not g then return nil,
"manifest parse error: "..tostring(i)end;local j,f=pcall(g)
if
not j then return nil,"manifest run error: "..tostring(f)end
if type(f)~="table"then return nil,"manifest did not return a table"end;return f end
local function bS(b,a)if b then return true end;a=a or""
if aK.exists(a..bF)then
local c=io.open(a..bF,"r")
if c then local d=c:read("*a")c:close()
if d and#d>0 then
aM("Existing TOS install detected (/etc/users.dat is populated).")
aM("Re-installing replaces the system files. Accounts, passwords and")
aM("what is under /home stay; the settings it asks about can change.")aL(0xFFFF00)
io.write("Type FORCE-WIPE to confirm: ")aL(0xFFFFFF)local e=io.read()or""if e~="FORCE-WIPE"then
aR("Install aborted by safety check.")return false end end end end;return true end
local function bT(a,b)local d=io.open(a,"rb")if not d then return false,"open source"end
local c=io.open(b,"wb")if not c then d:close()return false,"open dest"end
while true do
local e=d:read(4096)if not e then break end;local f,g,h=pcall(c.write,c,e)
if not f or not g then d:close()
pcall(c.close,c)return false,
"write: "..tostring(f and(h or"failed")or g)end end;d:close()
if c.flush then local e,f,g=pcall(c.flush,c)
if not e or not f then
pcall(c.close,c)return false,"write: "..
tostring(e and(g or"flush failed")or f)end end;c:close()return true end
local function bU(c,d)local a,b=io.open(c,"rb"),io.open(d,"rb")
local e=a~=nil and b~=nil;while e do local f,g=a:read(4096),b:read(4096)if f~=g then e=false end
if not f then break end end;if a then a:close()end;if b then
b:close()end;return e end
local function bV(c,d,b,a)b=b or""local f,e={},{}
for h,g in ipairs(d)do local i=b..g.path
if not aK.exists(i)then
f[#f+1]=i else
local j=(a and a[g.path])or aK.size(c..g.path)or 0;local k=aK.size(i)or 0
if j~=k then
e[#e+1]=string.format("%s (src=%d dst=%d)",i,j,k)elseif
not(a and a[g.path])and not bU(c..g.path,i)then e[#e+1]=i.." (not the same as on the disk)"end end end;return f,e end;local bx=512
local function by(d,e,b,c,a)a=a or""local f,g=0,{}
for i,h in ipairs(e)do local k=b(d..h.path)or 0;if
c(a..h.path)then
f=f+math.max(0,k- (b(a..h.path)or 0))else f=f+k+bx end
local j=h.path:match(bo)while j and j~=""and not g[j]do g[j]=true;if not c(a..j)then f=f+bx end
j=j:match(bo)end end;return f end
local function bi(c,d)
local e,a=pcall(aK.get,(c==nil or c=="")and"/"or c)
local f,b=pcall(aK.get,(d==nil or d=="")and"/"or d)return
e and f and a and b and a.address==b.address or false end
local function bW(a)
local d,b=pcall(aK.get,(a==nil or a=="")and"/"or a)if not d or not b then return nil end;local e,c=pcall(b.spaceTotal)
local f,g=pcall(b.spaceUsed)
if not(e and f)or type(c)~=bI or c<=0 then return nil end;return c-g end
local function bX(a)local b,c={},nil;for e,d in ipairs(a)do
b[e]=(d.free==nil)or(d.free>=d.need)end;for d,e in ipairs(a)do
if e.isBoot and b[d]then c=d;break end end;if not c then
for d=1,#a do if b[d]then c=d;break end end end;return c,b end
local function bY(a)local b={positional={}}local c=1
while c<=#a do local d=a[c]
if
d=="-h"or d=="--help"or d=="-?"or d=="/?"then b.help=true elseif d=="--configure"then b.configure=true elseif d==
"--temporary"then b.temporary=true elseif d=="--profile"then c=c+1;if a[c]==br or a[c]=="full"then
b.profile=a[c]else
b.unknown=b.unknown or("--profile "..tostring(a[c]))end elseif type(d)==aV and d:sub(1,1)==
"-"then b.unknown=b.unknown or d else
b.positional[#b.positional+1]=d end;c=c+1 end;return b end;local function bz(a,b)if b~=br then return a end;local c={}
for e,d in ipairs(a)do if d.floor then c[#c+1]=d end end;return c end
local function bZ(a)
local b={"-- Written by install.lua: the files this profile installed.","return {"}
for d,c in ipairs(a)do
local e={string.format("path = %q",c.path),"critical = "..
tostring(c.critical==true)}if c.floor then e[#e+1]="floor = true"end;if c.hash then
e[#e+1]=string.format("hash = %q",c.hash)end;b[#b+1]="  { "..
table.concat(e,", ").." },"end;b[#b+1]="}"return table.concat(b,"\n").."\n"end
local function b_(a,b)
local function d(f,g,h)
local i,j=pcall(function()return f:write(h)and f:flush()end)if f then pcall(f.close,f)end;if i and j and aK.size(g)==#h then return
true end;aK.remove(g)return false end;if d(io.open(a..".tmp","w"),a..".tmp",b)then aK.remove(a)
return aK.rename(
a..".tmp",a)and true or false end
local c=io.open(a,"rb")local e=c and c:read("*a")if c then c:close()end
if not e then return false end;aK.remove(a)if d(io.open(a,"wb"),a,b)then return true end
d(io.open(a,"wb"),a,e)return false end
local function ca()local a={}if not(aK and aK.mounts)then return a end
local c,b=pcall(aK.mounts)if not c or type(b)~="function"then return a end
for d,e in b do local g,h=d,e;if
type(d)==aV then g,h=e,d end
local f=type(g)=="table"and g.address or nil
if f and type(h)==aV then a[f]=a[f]or{}a[f][#a[f]+1]=h end end;return a end
local function cb(a)
for c,b in ipairs(a)do if b:sub(1,5)=="/mnt/"then return b end end;for c,b in ipairs(a)do if b~="/"then return b end end;return nil end
local function aX(a)if a>=1024*1024 then
return string.format("%.1f MB",a/1024/1024)end;return
string.format("%d KB",math.floor(a/1024))end
local function bA(a,b)local e=ca()local f=aQ.getBootAddress()local g=
aQ.tmpAddress and aQ.tmpAddress()or nil;local h=
a:sub(-1)=="/"and a:sub(1,-2)or a;local c,d={},0
for i in aP.list(bH)do
local k,j=pcall(aP.proxy,i)local l,m=false,true;if k and j then l,m=pcall(j.isReadOnly)end
if
i~=g and k and j and l and not m then local o=e[i]or{}local p=i==f
local n=p and""or cb(o)local q=false;for s,r in ipairs(o)do if r==h then q=true end end
if q then elseif not n then d=d+1 else
local r={address=i,prefix=n,isBoot=p}local t,u=pcall(j.getLabel)r.label=t and u or nil
local v,s=pcall(j.spaceTotal)local w,x=pcall(j.spaceUsed)if
v and w and type(s)==bI and s>0 then r.total,r.free=s,s-x end
local y,z=pcall(j.exists,bb)local A,B=pcall(j.exists,bc)r.hasInit=y and z or false;r.hasTos=A and B or
false
r.need=b and by(a,b,aK.size,aK.exists,n)or 0;if aZ and bi(a,n)then r.need=0 end;c[#c+1]=r end end end
table.sort(c,function(i,j)if i.isBoot~=j.isBoot then return i.isBoot end;return
i.prefix<j.prefix end)return c,d end
local function bj(a)
local b=a.isBoot and"the boot drive"or("the drive at "..a.prefix)
if a.label and a.label~=""then b=b..' "'..a.label..'"'end;return b end
local function bB(a,b)local c,f=bA(a,b)if#c==0 then
return{address=aQ.getBootAddress(),prefix="",isBoot=true,need=0}end;local d,e=bX(c)
if#c==1 and d==1 then return c[1]end;aL(0x00AAFF)
print(aN("install.where","--- Where should TOS go? ---"))aL(0xFFFFFF)
for h,g in ipairs(c)do if g.isBoot and g.free and g.free<g.need then
aM(string.format("The boot drive has %s free; TOS needs %s.",aX(g.free),aX(g.need)))end end
for h,g in ipairs(c)do
local j=string.format("  %d. %s%s",h,g.isBoot and"Boot drive"or g.prefix,
(g.label and
g.label~="")and('  "'..g.label..'"')or"")if e[h]then aL(0xFFFFFF)else aL(0x888888)end
print(j.. (
h==d and"   <- default"or""))
local k=
g.total and string.format("%s, %s free",aX(g.total),aX(g.free))or"size unknown"local i={}if g.hasTos then i[#i+1]="has TOS"elseif g.hasInit then i[#i+1]="has an OS"else
i[#i+1]="empty"end;if not e[h]then i[#i+1]="too small: needs "..
aX(g.need)end
aL(0xAAAAAA)
print("     "..k.."; "..table.concat(i,", "))end;aL(0xFFFFFF)if f>0 then
aM(f.." more drive(s) are not mounted, so they are not listed.")end
if not d then print()
aR("None of these drives has room for TOS.")
aM("Install onto a bigger drive: a Tier 3 drive (4 MB) holds OpenOS and")
aM("TOS together; a Tier 2 drive (2 MB) only holds TOS on its own.")return nil,"space"end;print()
while true do
local h=aU(aN("install.which_drive","Install on which drive? (0 = cancel)"),nil,tostring(d))local g=tonumber(h)if g==0 then return nil end
if g and c[g]then
if e[g]then return c[g]end
aM("That drive is too small: TOS needs "..aX(c[g].need)..".")else aM("Type a number from the list.")end end end
local function cc()local b=bA("",nil)local a={}
for e,d in ipairs(b)do if d.hasTos then a[#a+1]=d end end;if#a==0 then
aR("No drive holds a TOS installation to configure.")
aM("Insert the TOS install disk to install it first.")return nil end;if
#a==1 then return a[1]end;aL(0x00AAFF)
print("--- Which TOS should be configured? ---")aL(0xFFFFFF)
for e,d in ipairs(a)do
print(string.format("  %d. %s%s",e,d.isBoot and"Boot drive"or d.prefix,
(
d.label and d.label~="")and('  "'..d.label..'"')or""))end;print()
while true do
local d=aU("Configure which drive? (0 = cancel)",nil,"1")local c=tonumber(d)if c==0 then return nil end
if c and a[c]then return a[c]end;aM("Type a number from the list.")end end
local function cd(b,a,c)a=a or""local f,k=c,nil;if not f then f,k=bw(b)end;if not f then
aR("Cannot load install manifest: "..tostring(k))return false end;aO("Manifest loaded: "..
#f.." files declared")
local h=by(b,f,aK.size,aK.exists,a)local j=aZ and bi(b,a)if j then h=0 end;local g=bW(a)
if g and h>g then print()
aR(string.format("Not enough space: TOS needs %d KB on this drive, and %d KB is free.",math.ceil(
h/1024),math.floor(g/1024)))
aM("Nothing was copied. Install onto a bigger drive: a Tier 3 drive")
aM("(4 MB) holds OpenOS and TOS together; a Tier 2 drive (2 MB) only")aM("holds TOS on its own.")return false,"space"end;if g then
aO(string.format("Space: TOS needs %d KB, and %d KB is free",math.ceil(h/1024),math.floor(g/1024)))end;print()
aL(0x00AAFF)
print(aN("install.dirs","--- Creating directories ---"))aL(0xFFFFFF)local l={}
for o,n in ipairs(f)do local p=n.path:match(bo)
while p and p~=""and
not l[p]do l[p]=true;if not aK.isDirectory(a..p)then
aK.makeDirectory(a..p)end;p=p:match(bo)end end;for o,n in ipairs(bv)do if not aK.isDirectory(a..n)then
aK.makeDirectory(a..n)end end
aO("Directory structure created")print()aL(0x00AAFF)
print(aN("install.copying","--- Copying system files ---"))aL(0xFFFFFF)local i,d=0,0;local e={}local m=j and{}or nil
for o,n in ipairs(f)do
local p=b..n.path;local q=a..n.path
if not aK.exists(p)then d=d+1
e[#e+1]="missing on disk: "..n.path elseif(aK.size(p)or 0)==0 then d=d+1
e[#e+1]="empty on the install disk (out of space?): "..n.path else local r,s
if j then m[n.path]=aK.size(p)
if aK.exists(q)then aK.remove(q)end;r=aK.rename(p,q)and aK.exists(q)end;if not r then r,s=bT(p,q)end;if r then i=i+1 else d=d+1
e[#e+1]=n.path..": "..tostring(s)end end end;print()
if d==0 then aO("Copied "..i.." files")else
aR("Copied "..i..
" files, "..d.." FAILED:")for n=1,math.min(5,#e)do aM("  "..e[n])end
if#e>5 then aM("  (+"..
(#e-5).." more)")end end;print()
if d==0 then aL(0x00AAFF)
print(aN("install.verifying","--- Verifying copy ---"))aL(0xFFFFFF)local n,o=bV(b,f,a,m)
if#n==0 and#o==0 then aO("All "..
#f.." files verified")else
if#n>0 then
aR(#n.." files MISSING after copy:")for p=1,math.min(5,#n)do aM("  "..n[p])end;d=d+#n end
if#o>0 then
aR(#o.." files are DAMAGED after copy:")for p=1,math.min(5,#o)do aM("  "..o[p])end;d=d+#o end end;print()end;return d==0 end;local bC={"/bin","/boot","/lib"}local aT="/init.lua.pre-tos"
local function ce(a)a=a or""if
not aK or not aK.exists(
a..bb)or aK.exists(a..aT)then return false end
local c=io.open(a..bb,"r")if not c then return false end;local b=c:read("*a")c:close()if not b or b==""or
b:find("_TOS",1,true)then return false end
local d=io.open(a..aT,"w")if not d then return false end;d:write(b)d:close()
return aK.exists(a..aT)end;local bD="/openos"
local function cf(a)for c,b in
ipairs({"/home","/mnt","/tmp","/dev","/openos",bb})do
if a==b or a:sub(1,#b+1)==b.."/"then return false end end
if
a:find("tos%-netinstall")or a=="/bootstrap.lua"then return false end;return true end
local function cg(a)a=a or""local b={}
local function c(d)
local f,e=pcall(aK.list,(a..d)==""and"/"or(a..d))if not f or not e then return end
for g in e do local h=(d=="/"and""or d).."/"..
tostring(g):gsub("/$","")if cf(h)and bi(a..
h,a)then
if aK.isDirectory(a..h)then c(h)else b[#b+1]=h end end end end;c("/")return b end
local function ch(a,b,c)local e={}for g,f in ipairs(c or{})do e[f.path]=true end;local d={}
for g,f in
ipairs(b or{})do if
not e[f]and aK.exists(a..f)and not aK.isDirectory(a..f)then d[#d+1]=f end end;return d end
local function ci(a,b,c)local e,f=0,{}
for h,g in ipairs(b)do local j
if c=="move"then local l=a..bD..g;local k=l:match(bn)if k and not
aK.exists(k)then aK.makeDirectory(k)end;j=aK.rename(
a..g,l)else j=aK.remove(a..g)end;if j then e=e+1 end;local i=g:match(bn)
while i and i~=""do f[i]=true;i=i:match(bn)end end;local d={}for g in pairs(f)do d[#d+1]=g end
table.sort(d,function(g,h)return#g>#h end)
for h,g in ipairs(d)do local j,i=pcall(aK.list,a..g)
local k=j and i and i()==nil;if k then aK.remove(a..g)end end;return e end
local function cj(a)a=a or""if not aK then return false end;for c,b in ipairs(bC)do
if aK.exists(a..b)then return true end end;return false end
local function ck(a)a=a or""local b={}if not aK then return b end;for d,c in ipairs(bC)do
if aK.exists(a..c)then
local e=pcall(aK.remove,a..c)if e and not aK.exists(a..c)then b[#b+1]=c end end end
if#b>0 and aK.exists(a..
aT)then pcall(aK.remove,a..aT)if not
aK.exists(a..aT)then b[#b+1]=aT end end;return b end
local function cl(a,b)
if aP.isAvailable("data")then local k,j=pcall(aP.data.sha256,a)
if k and
type(j)==aV and#j==32 then return
(j:gsub(".",function(l)
return("%02x"):format(l:byte())end))end end
local c=io.open(b.."/tos/kernel/sha256.lua","r")if not c then return nil end;local e=c:read("*a")c:close()
local f=e and
load(e,"=sha256","t",{string=string,table=table,math=math,tonumber=tonumber,tostring=tostring,type=type,select=select,ipairs=ipairs,pairs=pairs,error=error,assert=assert,setmetatable=setmetatable})if not f then return nil end;local g,d=pcall(f)if not
(g and type(d)=="table"and d.hex)then return nil end
local h,i=pcall(d.hex,a)return h and i or nil end
local function cm(b,a)if type(a)~=bI or a<=0 then return nil end
if b>a then return
string.format(
"This BIOS is %d bytes and the EEPROM holds %d:\n".."it is the unminified source, not a release build.",b,a)end;return nil end
local function cn(a)local e=a.."/bios.lua"if not aK.exists(e)then return end
local d=io.open(e,"r")
if not d then aM("Could not read bios.lua")print()return end;local b=d:read("*a")d:close()if not b or#b==0 then
aM("Empty bios.lua")print()return end
local c=aP.list("eeprom")()local f,g=false,nil
if c then f,g=pcall(aP.invoke,c,"getSize")end;local h=cm(#b,f and g or nil)
if h then
for l in h:gmatch("[^\n]+")do aM(l)end
aM("Skipping the BIOS flash. The BIOS this machine has boots TOS too; flash")
aM("a release's bios.lua later if you want TOS's own (flash /bios.lua).")print()return end;local i=cl(b,a)
local j=i and(i:sub(1,16).."...")or"(unavailable)"aL(0xFFFF00)
print(aZ and"The download includes a TOS BIOS."or
"A TOS BIOS was found on the install disk.")
print("Flashing it replaces your current EEPROM code.")
print("  size:        "..#b.." bytes")print("  SHA-256:     "..j)aL(0xFFFFFF)
aL(0xFFFF00)io.write('Type "flash" to confirm BIOS reflash: ')
aL(0xFFFFFF)local k=io.read()or""if k~="flash"then aO("Skipped BIOS flash")
print()return end
if c then local l=aP.proxy(c)
local m,n=pcall(l.set,b)
if m then pcall(l.setLabel,"TOS BIOS")
aO("BIOS flashed! Label set to 'TOS BIOS'")else
aM("The EEPROM refused the BIOS ("..tostring(n).."); it was left as it was.")end else aM("No EEPROM found")end;print()end
local function co(b,a)local c={}local e=next(a)~=nil;aL(0x00AAFF)
print(aN("install.device","--- Device Setup ---"))aL(0xFFFFFF)print()
print(aN("install.device_q","What type of device is this?"))aL(0xAAAAAA)
print(aN("install.device_1","  1. Computer  (desktop, tower with screen)"))
print(aN("install.device_2","  2. Tablet    (portable, battery-powered)"))
print(aN("install.device_3","  3. Server    (rack blade, typically headless)"))aL(0xFFFFFF)
local d=aU(aN(bq,bm),{"1","2","3"},a.device==be and"2"or
a.device==bd and"3"or"1")
if a.device==
(d=="2"and be or d=="3"and bd or bG)then c.device=a.device
aO("Device type unchanged: "..c.device)elseif d=="2"then c.device=be;c.showBattery=true;c.powerSave=true
if e then c.headless=false end;aO("Tablet mode (battery monitoring on)")elseif d=="3"then
c.device=bd;c.headless=true;c.autoServices=true
aO("Server mode (headless boot, services auto-start)")else c.device=bG;c.showBattery=false;c.powerSave=false
if e then c.headless=false end;aO("Computer mode")end
if c.device==bd then print()aL(0xFFFF00)
print("  Server rack checklist:")aL(0xAAAAAA)
if b.hasModem or b.hasTunnel then
aO("Network card detected")else
aM("No modem or linked card! The server will be unreachable.")
aM("Insert a network card in the rack before rebooting.")end
if not b.hasGPU and not b.hasScreen then
aO("Headless (no GPU/screen) — normal for servers")else
aM("GPU or screen detected — will boot headless anyway.")
aM("Remove them to free rack slots, or choose Computer mode.")end;aL(0xFFFFFF)end;print()
math.randomseed(math.floor(aQ.uptime()*1000)+
aQ.freeMemory())
c.hostname=aU(aN("install.hostname","Hostname"),nil,
type(a.hostname)==aV and a.hostname or
"tos-"..string.format("%04x",math.random(0,0xFFFF)))aO("Hostname: "..c.hostname)print()
aL(0x00AAFF)
print(aN("install.security","--- Security ---"))aL(0xFFFFFF)print()
print(aN("install.security_q","Security level:"))aL(0xAAAAAA)
print(aN("install.security_1","  1. Standard  (login + lockout after 5 failures)"))
print(aN("install.security_2","  2. Relaxed   (login, no lockout)"))
print(aN("install.security_3","  3. Open      (allows guest access)"))aL(0xFFFFFF)local g=e and
(a.guestAccess==true and"3"or
a.autoLockout==false and"2"or"1")local f=aU(aN(bq,bm),{"1","2","3"},
g or"1")
if f==g then c.guestAccess,c.autoLockout=a.guestAccess==true,
a.autoLockout~=false
aO("Security level unchanged")elseif f=="3"then c.guestAccess=true;c.autoLockout=false;c.maxAttempts=999
aO("Security: Open")elseif f=="2"then c.guestAccess=false;c.autoLockout=false;c.maxAttempts=999
aO("Security: Relaxed")else c.guestAccess=false;c.autoLockout=true;c.maxAttempts=5
aO("Security: Standard")end;print()
print(aN("install.accounts_q","Who may add, remove and change user accounts?"))aL(0xAAAAAA)
print(aN("install.accounts_1","  1. Root only"))
print(aN("install.accounts_2","  2. Root, and admins for ordinary accounts"))aL(0xFFFFFF)
c.accountAdmins=aU(aN(bq,bm),{"1","2"},
a.accountAdmins==true and"2"or"1")=="2"
aO(c.accountAdmins and"Accounts: root, and admins for ordinary accounts"or
"Accounts: root only")print()
print(aN("install.trust_1","The Optional Utilities are signed by their publisher. Trusting"))
print(aN("install.trust_2","the key makes them install as trusted; `pkg trust` undoes it."))
c.trustOfficial=aS(aN("install.trust_q","Trust the Optional Utilities publisher?"))
aO(c.trustOfficial and"Optional Utilities key: trusted"or"Optional Utilities key: not trusted")print()
if b.hasModem or b.hasTunnel then aL(0x00AAFF)
print(aN("install.network","--- Network ---"))aL(0xFFFFFF)print()
c.encryptComms=aS(aN("install.encrypt","Encrypt network communications?"),
a.encryptComms==false and"n"or"y")
aO("Encryption: ".. (c.encryptComms and"on"or"off"))
c.listenPort=bg(aN("install.port","Listen port"),1,65535,tonumber(a.listenPort)or 42)aO("Port: "..c.listenPort)print()else c.encryptComms=a.encryptComms~=
false
c.listenPort=tonumber(a.listenPort)or 42 end
if c.device==be then aL(0x00AAFF)print("--- Tablet Options ---")
aL(0xFFFFFF)print()
local h,i=tonumber(a.lowBatWarn)or 15,tonumber(a.critBatWarn)or 5;c.lowBatWarn=bg("Low battery warning %",0,100,h)
c.critBatWarn=bg("Critical battery warning %",0,100,i)
aO("Battery warnings: "..c.lowBatWarn.."% / "..c.critBatWarn.."%")print()end
c.verbose=aS(aN("install.verbose","Verbose boot? (shows debug messages)"),
a.verbose==true and"y"or"n")print()return c end;local function bE(a)local b=io.open(a,"r")if not b then return nil end;local c=b:read("*a")
b:close()return c end
local function cp(a)local b=a..ba;if not(aK and
aK.exists(b))then return{}end;local c=bE(b)local d=c and
load(c,"=tos.cfg","t",{})if not d then return nil end;local f,e=pcall(d)if f and
type(e)=="table"then return e end;return nil end
local function bk(a,b)
if type(a)~="table"then return type(a)==aV and string.format("%q",a)or
tostring(a)end;local d,c={},{"{"}for e in pairs(a)do d[#d+1]=e end
table.sort(d,function(e,f)return tostring(e)<
tostring(f)end)
for f,e in ipairs(d)do c[#c+1]=b.."  ["..
bk(e).."] = "..bk(a[e],b.."  ")..","end;c[#c+1]=b.."}"return table.concat(c,"\n")end
local function cq(a,b)local c=b..ba;local f="return "..bk(a,"")
local e=c.. (
aK and aK.exists(c)and".tos-tmp"or".tos-part")local d=io.open(e,"w")if not(d and aK)then return false end
pcall(d.write,d,f)pcall(d.close,d)
if bE(e)~=f then aK.remove(e)return false end;if aK.exists(c)then aK.remove(c)end;return aK.rename(e,c)and true or
false end
local function cr(...)local i=bY({...})aZ=i.temporary==true;local n,g,h;a_.clear()bO()
if i.help or
i.unknown then if i.unknown and not i.help then
aR("Unknown option: "..tostring(i.unknown))print()end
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
print("            TOS reads as an install disk otherwise.)")return end;local o=bQ()bR(o)
if o.lua53 ==false then
aR("TOS needs the Lua 5.3 or 5.4 CPU architecture.")aR("This CPU is set to Lua 5.2.")
aM("Fix: take the CPU out, hold it, and sneak + right-click")
aM("until it says Lua 5.3. Put it back and run this again.")aM("Nothing was installed or changed.")return end
local d=(not i.configure)and bP(i.positional[1])or nil;local f=d~=nil;local q
if f and aK.exists(d.."/usr/lang")then
local t=bJ(d.."/usr/lang",aK.list,function(u)
local v=io.open(u,"r")if not v then return nil end;local w=v:read("*a")v:close()return w end)
if#t>1 then print()local v={}for w,x in ipairs(t)do
print("  "..w..". "..x.name)v[w]=tostring(w)end
local u=t[tonumber(aU("Language",v,"1"))]if u.strings then bs=u.strings end;q=u.code;print()end end;local a,b="",nil;local j;local e=false;local k=i.profile;local l=false
if f then
aO("Install disk found at: "..d)print()local t=bw(d)j=t and bz(t,k)local u;b,u=bB(d,j)
if
not b and u=="space"and not k and t then print()aL(0x00AAFF)
print("--- A smaller install ---")aL(0xFFFFFF)
print("The minimal system is the command line and the core of TOS, with")print("no panels, and takes about 530 KB.")
if
aS(aN("install.minimal_q","Try the minimal system instead?"))then k=br;j=bz(t,k)print()b,u=bB(d,j)end end
if not b then print()if u~="space"then print(aW)end;return end;a=b.prefix;print()aL(0xFFFF00)
if b.isBoot then
print("TOS will be installed on the current boot drive.")
print("Your /init.lua will be replaced (the current one is kept as")
print("/init.lua.pre-tos; rename it back to boot the old system).")else
print("TOS will be installed on "..bj(b)..".")
print("Its /init.lua will be replaced (the current one, if any, is kept")
print("there as /init.lua.pre-tos). The drive this machine boots from")
print("is not changed unless you choose that at the end.")end;aL(0xFFFFFF)print()if not
aS(aN("install.continue","Continue?"))then print(aW)return end
print()
if not bS(_G._FORCE_WIPE or false,a)then return end;if ce(a)then
aO("Kept the previous /init.lua as "..a..aT)end;if aK and not aK.exists(a..bc)then
n=cg(a)end;local v;e,v=cd(d,a,j)
if v=="space"then print()return end
if e and k==br then
if b_(a.."/tos/system_manifest.lua",bZ(j))then aO("Minimal system: "..#j..
" files")else
aM("Could not trim the manifest, so `verify` will list the rest as missing.")end;print()end
if not e then
aR("Install file copy/verify did NOT fully succeed.")
aM("BIOS flash will be skipped to avoid bricking the boot.")
aM("You can retry installation; the partial files won't conflict.")
if not aS("Continue to questionnaire anyway?")then print(aW)return end;print()end;g=e and n and ch(a,n,j)or nil
if g and#g>0 then
aL(0x00AAFF)
print(aN("install.old","--- The old system ---"))aL(0xFFFFFF)aL(0xAAAAAA)
print(#g..
aN("install.old_n"," of the previous system's files are still on this drive,"))
print(aN("install.old_why","among TOS's own (/etc, /usr, /bin, /lib). Your /home is not counted."))
print(aN("install.old_1","  1. Leave them where they are"))
print(aN("install.old_2","  2. Move them into /openos, out of TOS's way"))
print(aN("install.old_3","  3. Delete them"))aL(0xFFFFFF)local w=aU(aN(bq,bm),{"1","2","3"},"2")
h=(w==
"2"and"move")or(w=="3"and bp)or nil
aO(
h=="move"and"The old system goes into /openos before reboot"or h==bp and
"The old system is deleted before reboot"or"Leaving the old system's files where they are")print()elseif e and cj(a)then aL(0x00AAFF)
print("--- Clean install ---")aL(0xFFFFFF)aL(0xAAAAAA)
print("OpenOS's own files (/bin, /boot, /lib) are still on this drive.")
print("TOS doesn't use them. Removing them gives a pristine TOS tree;")
print("your data (/home, /tmp, /mnt) and config are left untouched.")
print("This happens last, right before reboot — OpenOS won't be")print("bootable afterward, but TOS will be.")
aL(0xFFFFFF)
l=aS("Remove OpenOS leftovers for a clean install?","n")
aO(l and"Will clean OpenOS leftovers before reboot"or"Leaving OpenOS files in place")print()end else aL(0xFFFF00)
print("No install disk detected - running in configuration mode.")aL(0xFFFFFF)b=cc()if not b then print(aW)return end;a=b.prefix;print(
"Configuring the TOS on "..bj(b)..".")
print()if not aS(aN("install.continue","Continue?"))then
print(aW)return end;print()end;local m=cp(a)local r=m==nil;if r then m={}
aM("The settings in "..
a.."/etc/tos.cfg cannot be read. They will be")aM("kept as tos.cfg.bad, and new ones written.")
print()end
local c=co(o,m)c.language=q;aL(0x00AAFF)print("--- Summary ---")
aL(0xAAAAAA)print("  Device:     "..c.device)print("  Hostname:   "..
c.hostname)
print("  Security:   "..
(
c.autoLockout and"Standard"or(c.guestAccess and"Open"or"Relaxed")))
print("  Encryption: ".. (c.encryptComms and"Yes"or"No"))
if c.device==be then
print("  Battery:    Warn at "..
c.lowBatWarn.."% / "..c.critBatWarn.."%")elseif c.device==bd then
print("  Headless:   ".. (c.headless and"Yes"or"No"))
print("  Services:   "..
(c.autoServices and"Auto-start"or"Manual"))end
print("  Verbose:    ".. (c.verbose and"Yes"or"No"))
if f and e and g and#g>0 then
print("  Old system: "..
(h=="move"and"move into /openos"or
h==bp and bp or"leave in place"))elseif f and e then
print("  Clean inst: "..
(l and"Yes (remove /bin, /boot, /lib)"or"No"))end;aL(0xFFFFFF)print()if not aS("Apply these settings?")then
print(aW)return end;print()aL(0x00AAFF)
print("--- Applying configuration ---")aL(0xFFFFFF)
if aK then for u,t in ipairs(bv)do if not aK.isDirectory(a..t)then
aK.makeDirectory(a..t)end end end;local s=c.trustOfficial;c.trustOfficial=nil
if r then
aK.remove(a.."/etc/tos.cfg.bad")aK.rename(a..ba,a.."/etc/tos.cfg.bad")end;for t,u in pairs(c)do m[t]=u end
if cq(m,a)then
aO("Configuration saved to "..a..ba)else local t=aK and aK.exists(a..ba)
aM("Could not save the configuration: is the drive full?")
aM(t and"The settings it had are unchanged."or"TOS will start with its defaults.")if not f then return end end
if s then local t=a.."/etc/pkg_trust.cfg"
if aK and aK.exists(t)then
aM("A trust store is already there; to add the key, once TOS is up:")aM("  pkg trust add "..bh.." "..bu)else
local u=io.open(t,"w")
if u then
u:write("return {\n  keys = {\n    [\""..
bh.."\"] = \""..bu.."\",\n  },\n}\n")u:close()
aO("Trusted the Optional Utilities key as '"..bh.."'")else
aM("Could not write "..t.."; trust it later with pkg trust add")end end end;aO("Device profile: "..c.device)print()
if f then if e then
cn(d)else
aM("Skipping BIOS flash: file copy did not fully verify.")aM("Re-run install.lua to retry before flashing.")
print()end end;local p=false
if f and e and b and not b.isBoot then aL(0x00AAFF)
print("--- Boot drive ---")aL(0xFFFFFF)
print("TOS is on "..bj(b)..", but this machine")
print("boots from a different drive, so it would start that system.")
if aS("Boot from the TOS drive from now on?")then
local t,u=pcall(aQ.setBootAddress,b.address)if t then p=true
aO("Boot drive set to "..b.address:sub(1,8))else
aM("Could not set the boot drive: "..tostring(u))end end
if not p then
aM("The boot drive is unchanged. To switch later, run `lua` and type:")
print("  require('computer').setBootAddress('"..b.address.."')")end;print()end
if f and e and l then aL(0x00AAFF)
print("--- Cleaning OpenOS leftovers ---")aL(0xFFFFFF)local t=ck(a)
if#t>0 then
aO("Removed: "..table.concat(t,", "))
aM("OpenOS is no longer bootable on this drive — reboot into TOS.")else aM("Nothing to remove (already clean).")end;print()end
if f and e and h and g and#g>0 then aL(0x00AAFF)
print(aN("install.old","--- The old system ---"))aL(0xFFFFFF)local t=ci(a,g,h)if a~=nil and aK.exists(a..aT)then
if
h=="move"then aK.rename(a..aT,a..bD..bb)else aK.remove(a..aT)end end
aO(string.format(h=="move"and
"Moved %d file(s) into /openos"or"Deleted %d file(s)",t))if t<#g then
aM((#g-t).." could not be "..
(h=="move"and"moved"or"deleted"))end;print()end
if aZ and f and e and d and d:find("tos%-netinstall")then
local function t(u)
if
aK.isDirectory(u)then local w,v=pcall(aK.list,u)
if w and v then local x={}for y in v do x[#x+1]=y end;for z,y in ipairs(x)do
t(u..
"/"..tostring(y):gsub("/$",""))end end end;pcall(aK.remove,u)end;t(d)
if aK.exists(d)then
aM("Could not remove the download at "..d.."; delete it to reclaim the space.")else aO("Removed the download at "..d)end;print()end;aL(0x00AAFF)print("--- Installation Complete ---")
aL(0xFFFFFF)print()aL(0x00FF00)
if f and e then
if b and not b.isBoot and not p then
print("TOS is installed, but this machine still boots from another drive.")else
print(aN("install.done","TOS is installed! Reboot to start."))end elseif f then
print("Partial install — re-run from the install disk to retry.")else print("Configuration applied!")end;if not aK.exists(a..bF)then
print(aN("install.first_boot","First boot asks you to set the root password before anything else."))end;if l then
aL(0xFFFF00)
print("Clean install: reboot now — OpenOS libraries were removed.")aL(0xFFFFFF)end
aL(0xFFFFFF)print()if aS(aN("install.reboot_q","Reboot now?"))then
aQ.shutdown(true)end end
local cs,bl=xpcall(cr,function(a)if a==bf then return a end;return
(debug and debug.traceback)and
debug.traceback(tostring(a),2)or tostring(a)end,...)if cs then return bl end;if bl~=bf then error(bl,0)end;aL(0xFFFF00)
print(aW)aL(0xFFFFFF)return"cancelled"