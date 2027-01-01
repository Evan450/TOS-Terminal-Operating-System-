
local aN,aO,aY,ax,aZ,aP,a_,ba,aF,aQ="/init.lua","/tos/kernel/init.lua","filesystem","key_down","reboot","screen","silent","splash","string","verbose"local ak=...local an=component;local aj=computer
if not load("return 1<<1")then local a
for c in
an.list("gpu")do local e,d=pcall(an.proxy,c)if e and d then a=d;break end end;local b;for c in an.list(aP)do b=c;break end
if a and b then pcall(a.bind,b)
pcall(a.setBackground,0x000000)pcall(a.setForeground,0xFFFFFF)
pcall(a.fill,1,1,80,25," ")
pcall(a.set,2,2,"TOS needs the Lua 5.3 or 5.4 CPU architecture.")pcall(a.set,2,3,"This CPU is set to Lua 5.2.")
pcall(a.set,2,5,"Fix: take the CPU out, hold it, and sneak +")
pcall(a.set,2,6,"right-click until it says Lua 5.3. Put it back.")pcall(a.set,2,8,"Press any key to power off.")end;pcall(aj.beep,800,0.3)
while true do
local c=aj.pullSignal(math.huge)if c==ax then aj.shutdown()end end end
if not ak and _G._TOS_UNMANAGED_ROOT then ak=_G._TOS_UNMANAGED_ROOT end;if not ak then local a=aj.getBootAddress
if a then local b=a()if b and b~=""then local d,c=pcall(an.proxy,b)if
d and c then ak=c end end end end;local function bb(a,b)
local c,d=pcall(a.exists,b)return c and d end
local function aG(a)if type(a)~="table"or
not a.isReadOnly then return false end
local b,c=pcall(a.isReadOnly)return b and c==true end
local function aR(a)
for c,b in ipairs({true,false})do for d in an.list(aY)do local f,e=pcall(an.proxy,d)
if
f and e and e.exists and bb(e,a)then if not(b and aG(e))then return e end end end end end;if not ak then ak=aR(aO)end;if not ak then ak=aR(aN)end;if not ak then
error("FATAL: Cannot find boot filesystem!")end;_G._TOS_ROOT_READONLY=aG(ak)
if _G._TOS_ROOT_READONLY then
local a=an.list("gpu")()local b=an.list(aP)()
if a and b then local d,c=pcall(an.proxy,a)
if d and c then
pcall(c.bind,b)pcall(c.setBackground,0x000000)
pcall(c.setForeground,0xFF5555)local e,f=pcall(c.getResolution)
pcall(c.fill,1,1,(e and f)or 80,6," ")
pcall(c.set,2,2,"WARNING: the boot filesystem is READ-ONLY.")pcall(c.setForeground,0xAAAAAA)
pcall(c.set,2,3,"Disk "..

tostring(ak.address or"?"):sub(1,8).."...  Nothing TOS writes will survive, and First Boot Setup")
pcall(c.set,2,4,"cannot set a root password at all.")
pcall(c.set,2,5,"Install to a writable drive (run install.lua), or unprotect this one.")pcall(aj.pullSignal,5)end end end
do local a=ak.spaceTotal()local c=524288;local b=_G._TOS_ROOT_READONLY;if _G._BIOS_ONETIME then
a=nil end
if a and(a<=c or b)then local d=nil;local e=0
for f in an.list(aY)do
if f~=ak.address then
local h,g=pcall(an.proxy,f)if h and g and not aG(g)then local i=g.spaceTotal()
if i and i>a and i>e then d=g;e=i end end end end
if d then local f;for h in an.list("gpu")do f=an.proxy(h)break end;local g;for h in
an.list(aP)do g=h;break end
if f and g then pcall(f.bind,g)
f.setBackground(0x000000)f.setForeground(0xFFFFFF)local i,j=f.getResolution()
f.fill(1,1,i,j," ")local function h(n,o,p)f.setForeground(p or 0xFFFFFF)
f.set(2,n,tostring(o))end;local l=math.floor(a/1024)local m=math.floor(
e/1024)
h(2,
(b and"TOS is running from a read-only disk ("or
"TOS is running from a floppy disk (")..l.."KB)",0xFFFF00)
h(3,"A larger drive was detected ("..m.."KB)",0xFFFF00)
h(4,"  source:  "..
(ak.address or"?"):sub(1,12).."...",0xAAAAAA)
h(5,"  target:  ".. (d.address or"?"):sub(1,12).."...",0xAAAAAA)
h(7,"1. Install TOS to the hard drive (recommended)",0x00FF00)
h(8,b and"2. Continue read-only (nothing is saved)"or"2. Continue booting from floppy (limited space)",0xAAAAAA)
local k=b and ak.exists("/tos/kernel/cowfs.lua")if k then
h(9,"3. Run from here, saving to the hard drive",0xAAAAAA)end
h(10,k and"Press 1, 2 or 3:"or"Press 1 or 2:",0xFFFFFF)
while true do local o,p,n=aj.pullSignal(60)
if o==ax then
if n==49 then
if ak.exists("/install.lua")then
f.fill(1,1,i,j," ")h(2,"Starting installer...",0x00AAFF)
f.fill(1,1,i,j," ")h(2,"Copying TOS to hard drive...",0x00AAFF)local q=4;local s=0
local r=nil
local function t(E,F)local G=0;local H=E.list(F)if not H then return G end;for p,I in ipairs(H)do local J=F..I
if E.isDirectory(J)then G=
G+t(E,J)else G=G+ (E.size(J)or 0)end end;return G end
local function u(E,F,G)if r then return end;local H=E.list(G)if not H then return end
for p,I in ipairs(H)do if r then return end
local J=G..I
if E.isDirectory(J)then F.makeDirectory(J)u(E,F,J)else local K=E.open(J,"r")if
not K then r="open-src "..J;return end;local L=F.open(J,"w")if not L then
E.close(K)r="open-dst "..J;return end
while true do
local M=E.read(K,4096)if not M then break end;local N,O=F.write(L,M)if not N then r="write "..
J..": "..tostring(O)break end end;E.close(K)F.close(L)if r then return end;s=s+1 end end end;local v=t(ak,"/")+8192;local w=(d.spaceTotal()or 0)-
(d.spaceUsed()or 0)
if w<v then
h(q,"Target too full: need "..

math.floor(v/1024).."KB, only "..math.floor(w/1024).."KB free",0xFF0000)q=q+1
h(q,"Nothing was written. Free up the disk and retry.",0xFFAA00)while true do local E=aj.pullSignal(1e9)
if E==ax then aj.shutdown(true)end end end
local C={"/tos/","/tos/kernel/","/tos/kernel/net/","/tos/shell/","/tos/compat/","/tos/peripheral/","/etc/","/etc/rc.d/","/home/","/root/","/public/","/usr/","/usr/bin/","/usr/lib/","/usr/modules/","/var/","/var/log/","/var/run/","/tmp/"}for p,E in ipairs(C)do d.makeDirectory(E)end;u(ak,d,"/")
if r then h(q,
"Copy FAILED: "..r,0xFF0000)q=q+1
h(q,"BIOS not updated. Remove disk to try again.",0xFFAA00)while true do local E=aj.pullSignal(1e9)
if E==ax then aj.shutdown(true)end end end;h(q,"Copied "..s.." files",0x00FF00)q=q+1
local x=d.exists(aN)local y=d.exists(aO)local z=x and d.size(aN)or 0;local A=
y and d.size(aO)or 0
if
not(x and y and z>0 and A>0)then
h(q,"Verification FAILED — BIOS not updated",0xFF0000)q=q+1
h(q,"  init.lua="..tostring(z).." kernel="..tostring(A),0xFF6600)while true do local E=aj.pullSignal(1e9)
if E==ax then aj.shutdown(true)end end end
h(q,"Files copied. Update EEPROM to boot from hard drive?",0xFFAA00)q=q+1
h(q,"  [Y] update EEPROM   [N] leave EEPROM alone",0xAAAAAA)q=q+1
h(q,"  Target: "..
(d.address or"?"):sub(1,12).."...",0xAAAAAA)q=q+1;local B=false;local D=aj.uptime()
while aj.uptime()-D<30 do
local F,p,E=aj.pullSignal(30)if F==ax then if E==121 or E==89 then B=true end;break end end
if B then h(q,"Setting boot drive...",0x00AAFF)
aj.setBootAddress(d.address)q=q+1 else
h(q,"EEPROM unchanged — remove floppy and reboot to use HD",0xFFAA00)q=q+1 end;h(q,"",0xFFFFFF)q=q+1
h(q,"TOS installed to hard drive!",0x00FF00)q=q+1;h(q,"Rebooting in 3 seconds...",0xAAAAAA)
aj.pullSignal(3)aj.shutdown(true)else
h(10,"install.lua not found on floppy!",0xFF0000)h(11,"Booting from floppy instead...",0xAAAAAA)
aj.pullSignal(2)end;break elseif n==50 then break elseif n==51 and k then _G._TOS_OVERLAY_DISK=d.address;break end elseif not o then break end end end end end end
_G._TOS={version="1.5.0",codename="Aletheia",build="4ca70048",variant="minified",bootFS=ak,bootAddr=ak and ak.address or nil,bootTime=aj.uptime(),startMem=aj.freeMemory(),totalMem=aj.totalMemory()}local av={}local aH={}local aS={}
local bc={"/tos/?.lua","/tos/?/init.lua","/usr/lib/?.lua","/usr/modules/?.lua","/usr/modules/?/init.lua"}_G.package={loaded=nil}
local function bd(a)if not ak.exists(a)then return nil end
local b=ak.open(a,"r")if not b then return nil end;local c={}while true do local d=ak.read(b,4096)if not d then break end;c[#
c+1]=d end;ak.close(b)return
table.concat(c)end
local function be(a)if not ak.exists(a)then return false end;local c=ak.open(a,"r")if
not c then return false end;local d,e={},0
local g,h=pcall(function()
while true do local k=ak.read(c,4096)
if k==nil then break end;if#k>0 then e=e+1;d[e]=k end end end)ak.close(c)if not g then return true,nil,h,"read"end;local b=0
local i,f,j=pcall(load,function()b=b+1
local k=d[b]d[b]=nil;return k end,"="..a,"t")if not i then return true,nil,f,"compile"end;return true,f,j,"compile"end
local function bf(a,b,c,d)local e=tostring(c)if d=="read"then return
"Read error in '"..a.."' ("..b.."): "..e end;if
e:find("not enough memory",1,true)then
return"Out of memory loading '"..a.."' ("..b.."): "..e end;return"Syntax error in '"..a.."' ("..
b.."): "..e end
local bg={sides=true,colors=true,keyboard=true,text=true,serialization=true,buffer=true,term=true,filesystem=true,event=true,shell=true,io=true,internet=true,robot=true,process=true,note=true}
local function bh(a)
if bg[a]and not av[a]then local d=_G._TOS
if
not(d and d.compatDisabled)then local f,e=pcall(_G.require,"compat")if f and e and e.init then
pcall(e.init,{procSleep=
d and d.proc and d.proc.sleep})end;if av[a]then return av[a]end end end;local c=a:gsub("%.","/")local b={}
for e,d in ipairs(bc)do local f=d:gsub("%?",c)
local h,g,i,j=be(f)
if h then if not g then error(bf(a,f,i,j),2)end;local l,k=pcall(g,a)if not l then
error(
"Runtime error in '"..a.."': "..tostring(k),2)end;if k==nil then k=true end;av[a]=k;aS[a]=f
return k end;b[#b+1]=f end
error("Module not found: "..
a.."\nSearched:\n  "..table.concat(b,"\n  "),2)end
local function bi(a)if av[a]then return av[a]end;if aH[a]then
error("Circular dependency: "..a,2)end;aH[a]=true;local c,b=pcall(bh,a)aH[a]=nil;if not c then
error(b,0)end;return b end;_G.require=bi;av["component"]=an;av["computer"]=aj;if unicode then
av["unicode"]=unicode end;_G.package.loaded=av
_G.package.loadedFrom=aS
if _G._TOS_OVERLAY_DISK or ak.exists("/etc/overlay.cfg")then
local b,c=pcall(require,"kernel.cowfs")local d,a,e;if b then
d,a,e=pcall(c.boot,ak,_G._TOS_OVERLAY_DISK,an.proxy)end
if d then _G._TOS.overlay=e;if a then
ak,_G._TOS.bootFS=a,a;_G._TOS_ROOT_READONLY=false end else
_G._TOS.overlay={missing=
_G._TOS_OVERLAY_DISK or"?",why=tostring(b and a or c)}end end;local ay,as,au
do local b,a=pcall(require,"kernel.bootcfg")
if b and a then ay=a
local c,d=pcall(a.load,{exists=function(e)return
ak.exists(e)end,readFile=function(e)return bd(e)end})as=c and d or nil end
au=(ay and as)and ay.verbosity(as)or"text"_G._TOS.bootcfg=as;_G._TOS.bootcfgMod=ay end;local aI
if ay and ay.echoMinLevel then aI=ay.echoMinLevel(au)else aI=
({silent=4,splash=2,text=1,verbose=0})[au]or 1 end;local aJ;for a in an.list("gpu")do aJ=a;break end;local aK
for a in an.list(aP)do aK=a;break end;local al;if aJ and aK then al=an.proxy(aJ)
if not _G._BIOS_CY then al.bind(aK)end;_G._TOS.gpu=al end;local ao,aq=50,16;if al then
ao,aq=al.getResolution()end;local aD=_G._BIOS_DEPTH or 1;if al then
local b,a=pcall(al.getDepth)if b and a then aD=a end end;local aE=aD<=1;local function am(a)if aE then
return 0xFFFFFF end;return a end;local at=1;local bj=
(_G._TOS and _G._TOS.bootTime)or aj.uptime()
local function ap(a,b)
if not al then return end;a=tostring(a)
if au==aQ then
local c=math.floor((aj.uptime()-bj)*1000)a=string.format("[%6dms] %s",c,a)end;if b then al.setForeground(am(b))end;if at>aq then
al.copy(1,2,ao,aq-1,0,-1)at=aq end;al.fill(1,at,ao,1," ")
al.set(1,at,a)at=at+1 end
local function aw()if not al then return end;al.setBackground(0x000000)
al.setForeground(am(0x00FF00))al.fill(1,1,ao,aq," ")at=1 end
local function az(a)if au~=ba then return"  "..a end;return
string.rep(" ",math.max(0,math.floor((ao-#a)/2)))..a end
if _G._BIOS_CY then at=_G._BIOS_CY;if al then al.setBackground(0x000000)
al.setForeground(am(0x00FF00))end else aw()end;local aL=math.floor(_G._TOS.totalMem/1024)local bk=math.floor(
aj.freeMemory()/1024)local aT=false
local function aA()aT=true
if au~=a_ then
local b,a=pcall(require,"kernel.logo")
if b and a and a.banner then local c={ascii=aE,compact=ao<34}if au==ba then c.width=ao else
c.indent=2 end;for e,d in ipairs(a.banner(c))do
ap(d[1],am(
(a.COLORS and a.COLORS[d[2]])or 0x00AAFF))end else
local c=string.rep(aE and"="or"═",math.min(38,ao))ap(c,am(0x00AAFF))ap("  TOS",am(0x00AAFF))
ap(c,am(0x00AAFF))end
ap(az("TOS v"..
_G._TOS.version.." [".._G._TOS.codename..
"]  "..bk.."K of "..aL.."K free"),am(0x00AAFF))end;if _G._BIOS_ONETIME then
ap(az("ONE-TIME BOOT: EEPROM unchanged, boot config preserved"),am(0xFFAA00))end
if
as and as.profile=="safe"then
ap(az("SAFE MODE: services, cron, packages, net, themes are OFF"),am(0xFFAA00))
ap(az("(Boot Settings -> Profile to leave Safe Mode)"),am(0xAAAAAA))end
if aL<128 then
ap(az("WARNING: Low memory - features limited!"),am(0xFF0000))elseif aL<256 then
ap(az("NOTE: Limited memory - some features may be skipped"),am(0xFFFF00))end end
local aU=((as and as.showConfig)or au==aQ)and al~=nil;if not aU then aA()end
local function bl(a)
if not al or au==a_ then return function()end end;local b,c=nil,a
return function()if not b then ap("",nil)b=at-1 end;c=c.."."
al.setForeground(am(0xAAAAAA))al.set(1,b,c)end end
local function bm(b,c,a,e,d)local function g()
while true do local i,k,j=e()if i==ax then return tonumber(j)or 0 end end end;if type(d)~="function"then
a("Press any key to reboot...")g()return nil end
local function h()local i={}local function j(k,l)
local n,m=pcall(l.getLabel)
i[#i+1]={addr=k,label=(n and type(m)==aF)and m or""}end
for k in b.list(aY)do if not c[k]then
local m,l=pcall(b.proxy,k)
if m and l then local n,o=pcall(l.exists,aN)if n and o then j(k,l)end end end end
for k in b.list("drive",true)do
if not c[k]then local m,l=pcall(b.proxy,k)
if
m and l and l.readSector then local o,n=pcall(l.readSector,1)if o and type(n)==aF and
n:sub(1,4)=="TBFS"then j(k,l)end end end end;return i end
a("Any key reboots. B: boot another disk instead.")local f=g()
while f==66 or f==98 do local i=h()
if#i==0 then
a("No other bootable disk. Insert one (the TOS")a("installer floppy will do), then press B.")else for k=1,math.min(#i,9)
do
a(" "..k..") "..
i[k].addr:sub(1,8).." "..i[k].label:sub(1,30))end
a("Its number boots it from now on. B rescans.")end;a("Any other key reboots.")f=g()local j=f-48
if
j>=1 and j<=9 and i[j]then d(i[j].addr)
a("Boot disk set to "..
i[j].addr:sub(1,8)..". Rebooting.")return i[j].addr end end;return nil end
local function aV()local a={}if ak.address then a[ak.address]=true end;if _G._TBFS_BOOT_DRIVE then
a[_G._TBFS_BOOT_DRIVE]=true end
pcall(function()a[aj.tmpAddress()]=true end)
pcall(bm,an,a,function(b)ap(b,am(0xAAAAAA))end,function()return
aj.pullSignal(math.huge)end,aj.setBootAddress)aj.shutdown(true)end
local function aW(a,b)if not al then return nil end
local e,d=pcall(require,"kernel.recovery")if not e or type(d)~="table"then return nil end
local f={title=0x00FFFF,value=0xFFFFFF,dim=0xAAAAAA,ok=0x00FF00,warn=0xFFAA00}
local g,c=pcall(d.run,{W=ao,H=aq,px=ak,component=an,failed=a,why=b,otherDisk=aV,clear=aw,color=function(h)return am(f[h]or 0xFFFFFF)end,set=function(h,i,j,k)al.setForeground(
k or 0xFFFFFF)al.set(h,i,j)end,tick=function()
aj.pullSignal(0)end,readKey=function()while true do local h,k,i,j=aj.pullSignal(math.huge)
if h==ax then return h,i,j end end end})if not g then aw()
ap("Recovery stopped: "..tostring(c),am(0xFF6600))return nil end;if c==aZ then
aj.shutdown(true)end;if c=="off"then aj.shutdown(false)end;return c end
if aU then
pcall(function()local b=require("kernel.sysinfo")
local function f(l)
local m={bg=0x000000,border=am(0x00AAFF),title=am(0x00FFFF),dim=am(0xAAAAAA),value=am(0xFFFFFF),ok=am(0x00FF00),warn=am(0xFFAA00),section=am(0x00FFFF)}return m[l]or am(0xFFFFFF)end;local function a(m,n,o,p,l)if l then al.setBackground(l)end
al.setForeground(p or 0xFFFFFF)al.set(m,n,o)end
local c;if au==aQ then
c=function(l)ap(l.."...",am(0xAAAAAA))end else c=bl("Hardware")end
local j=b.gather(nil,{cpuTier=as.cpuTier,dataTier=as.dataTier},c)aw()local g="TOS System Configuration"
if ao>=60 then
local m,l=pcall(require,"kernel.logo")if m and l and l.VENDOR then
g=l.VENDOR.."  -  System Configuration"end end;local k=b.render(j,{W=ao,H=aq,color=f,set=a,title=g})
a(2,math.min(aq,(
k or aq)+1),"DEL Boot Settings, S Safe Mode (once), R Recovery...",am(0xFFAA00))local d=false;local e=false;local h=false;local i=aj.uptime()+3
while aj.uptime()<i do local m,o,l,n=aj.pullSignal(
i-aj.uptime())if m==ax then
if n==211 then d=true elseif l==115 or
l==83 then e=true elseif l==114 or l==82 then h=true end;break end end;if h then local l=aW(false)
if l=="safe"then e=true elseif l=="settings"then d=true end end;aw()aA()
if e and as then
as.profile="safe"
ap("  SAFE MODE (one-time): services, cron, packages, net, themes OFF",am(0xFFAA00))
ap("  Boot config untouched - the next boot is normal.",am(0xAAAAAA))end
if d then local m,l=pcall(require,"kernel.bootsettings")
if m and l then
local o={W=ao,H=aq,color=f,set=a,sysinfo=b,clear=aw,readKey=function()while true do
local q,t,r,s=aj.pullSignal()if q==ax then return q,r,s end end end}local n,p=l.run(as,o)
if n=="save"or n==aZ then
local q,s=pcall(require,"kernel.recovery")local r,t=s,nil;if q then
q,r,t=pcall(function()return
require("kernel.bootcfg").save(s.fsOver(ak),p)end)end;aw()
if not(q and r)then
a(2,2,"Not saved: "..tostring(
q and t or r),am(0xFF5555))a(2,3,"The old settings stay.",am(0xAAAAAA))
aj.pullSignal(4)aw()aA()elseif n==aZ then
a(2,2,"Saved. Rebooting to apply...",am(0x00FF00))aj.pullSignal(1)aj.shutdown(true)else
a(2,2,"Saved. Changes apply on next boot. Continuing...",am(0x00FF00))aj.pullSignal(1)aw()aA()end end end end end)end;if not aT then aA()end
local function bn(a)if not ak.exists(a)then return nil end
local b=ak.open(a,"r")if not b then return nil end;local c={}repeat local d=ak.read(b,4096)
if d then c[#c+1]=d end until not d;ak.close(b)
return table.concat(c)end
local function aM(a,b)local c=bn(a)if not c then return nil end;local d=load(c,"="..b,"t")
if not d then return nil end;local f,e=pcall(d)
if not f or type(e)~="table"then return nil end;return e end;local ar={}local aC="(none)"
do
local a=aM("/var/pkg/installed/tos-core/package.lua","tos-core/package")
if a and type(a.critical)=="table"then for c,b in ipairs(a.critical)do if
type(b)==aF then ar[#ar+1]=b end end;if
#ar>0 then aC="tos-core/package.lua"end end end
if#ar==0 then local a=aM("/etc/critical.bak","critical.bak")
if a then for c,b in ipairs(a)do if
type(b)==aF then ar[#ar+1]=b end end;if#ar>
0 then aC="critical.bak"end end end
if#ar==0 then
local a=aM("/tos/system_manifest.lua","system_manifest")if a then for c,b in ipairs(a)do
if b.critical and type(b.path)==aF then ar[#ar+1]=b.path end end
if#ar>0 then aC="system_manifest.lua"end end end
if#ar==0 then
ar={aO,"/tos/kernel/log.lua","/tos/kernel/hal.lua","/tos/kernel/event.lua","/tos/kernel/process.lua","/tos/kernel/fs.lua","/tos/kernel/serialize.lua","/tos/kernel/display.lua","/tos/shell/init.lua"}aC="hardcoded fallback"end;local aB={}
for b,a in ipairs(ar)do if not ak.exists(a)then aB[#aB+1]=a end end
if#aB>0 then
ap("MISSING "..#aB.." FILES:",am(0xFF0000))
for b,a in ipairs(aB)do ap("  "..a,am(0xFF6600))end;aj.beep(400,0.5)
aW(true,#aB.." system file(s) are missing.")aV()end;if au~=a_ then
ap(az("System files "..
#ar.."/"..
#ar.." OK"..
(au==aQ and(" ["..aC.."]")or"")..", loading kernel..."),am(0x00FF00))end;local aX=nil
if
au==ba and al then local h,a=pcall(require,"kernel.bootsteps")local i=at
local b,e,f,c,j;local l=3
local function m()
if h and a and a.splashGeometry then b,e,f,c=a.splashGeometry(ao,aq,i)else e=math.max(10,math.min(40,
ao-6))f=math.max(1,
math.floor((ao- (e+2))/2)+1)
b=math.max(1,math.min(aq-1,i+1))end;c=c or math.max(0,math.min(l,aq-b))j=ao-
f+1;al.setBackground(0x000000)
pcall(al.fill,1,b,ao,c+1," ")end;local g=0;local k=16;local q=aE and"#"or"█"local d={}local n=nil;if
h and a and a.STAGE_COUNT then k=a.STAGE_COUNT end;local function r(t)
if h and a then return a.stageFor(t)end;return nil end
local function s()
local v,t,u=pcall(al.getResolution)if not v or not t or not u then return false end;if
t==ao and u==aq then return false end;ao,aq=t,u;aw()at=1;aA()i=at;m()
at=math.min(aq,b+c+1)return true end
local function o()s()al.setBackground(0x000000)local t=math.floor(e*math.min(1,g/k)+
0.5)
al.setForeground(am(0x00AAFF))
al.set(f,b,"["..
string.rep(q,t)..string.rep(" ",e-t).."]")local u=math.max(0,#d-c)for v=1,c do local w=d[u+v]al.setForeground((w and w[2])or
am(0xAAAAAA))
al.set(f,b+v,((
(w and w[1])or"")..string.rep(" ",j)):sub(1,j))end end
local function p(t,u)d[#d+1]={t,u}while#d>l do table.remove(d,1)end end;m()o()at=math.min(aq,b+c+1)
aX=function(t,u)t=tostring(t or"")
if
u and u>=2 then local v=(u==2)and"! "or"!! "p(v..t,(u==2)and am(0xFFAA00)or
am(0xFF4040))else local v=r(t)if v and
v~=n then n=v;g=g+1;p(v,am(0xAAAAAA))end end;if t:find("Boot complete",1,true)then g=k end;o()end end
local function bo(a,b,c)local e={}
local function d(g,h,i,j)local k=string.rep(" ",j or 2)
local l=math.max(8,b-#k-1)g=tostring(g or"")if g==""then e[#e+1]={"",h,i}return end
for m in(g..
"\n"):gmatch("([^\n]*)\n")do repeat
e[#e+1]={k..m:sub(1,l),h,i}m=m:sub(l+1)until m==""end end;d("","body",1)
d("TOS has stopped to protect your data.","title",6)d("","body",1)
d("*** STOP: "..a.code.."  "..a.sym,"code",9)d(a.hex,"dim",2,6)d("","body",1)local f=true
for g in
(
tostring(a.detail or"").."\n"):gmatch("([^\n]*)\n")do g=g:gsub("\t","  ")if g:find("%S")then
d(g,"body",f and 8 or 4)f=false end end;d("","body",1)
d("1. Reboot."..
(a.report and
(" The crash report is "..a.report)or""),"body",5)
d("2. After boot: crash reads it, why "..a.code.." explains the code,","body",5)
d("   srm repairs. If it repeats, boot another disk and run srm scan.","body",5)d("","body",1)d(a.status,"dim",3)d("","body",1)
d("Press any key to reboot.","title",7)
while#e>c do local g,h=math.huge,nil
for j=#e,1,-1 do if e[j][3]<g then g,h=e[j][3],j end end;table.remove(e,h)end;return e end
local function bp(a,b,e,c,d)local g,f,h=0x0000AA,0xFFFFFF,0xAAAAAA;if d<=1 then g,f,h=0xFFFFFF,0x000000,0x000000 elseif d<=4 then
g,f,h=0x333399,0xFFFFFF,0xCCCCCC end
pcall(a.setBackground,g)pcall(a.setForeground,f)pcall(a.fill,1,1,e,c," ")
for j=1,math.min(
#b,c)do
pcall(a.setForeground,(b[j][2]=="dim")and h or f)pcall(a.set,1,j,b[j][1])end end
local bq,br=xpcall(function()local a=require("kernel")
a.boot({gpu=al,gpuDepth=aD,screenW=ao,screenH=aq,earlyPrint=ap,bootFS=ak,bootcfg=as,bootcfgMod=ay,earlyMinLevel=aI,bootProgress=aX})end,function(a)
return
tostring(a).."\n"..debug.traceback("",2)end)
if not bq then local b=tostring(br)or"Unknown error"
local j={ERR_KERNEL_PANIC={"E-201","0x00020001"},ERR_OUT_OF_MEMORY={"E-202","0x00020002"}}
local a=b:find("not enough memory",1,true)and"ERR_OUT_OF_MEMORY"or
"ERR_KERNEL_PANIC"local d,k=j[a][1],j[a][2]local l,c=pcall(require,"kernel.errors")
local e=
l and type(c)=="table"and c.find(a)if e then d,k=c.code(e),c.hex(e)end
local f="KERNEL PANIC ["..d.." "..a.."]"local g
pcall(function()local m=_G._TOS and _G._TOS.kernel;if m and m.crashDump then
local o,n=pcall(m.crashDump,f,b)if o and n then g=n;return end end
if ak and
ak.open then pcall(ak.makeDirectory,"/var/crash")
local n=ak.open("/var/crash/crash-panic.txt","w")
if n then
ak.write(n,"=== TOS "..f.." ===\n"..
b.."\nFree RAM: "..math.floor(aj.freeMemory()/1024)..
"KB\n")ak.close(n)g="/var/crash/crash-panic.txt"end;local o=ak.open("/var/crash/NEW","w")if o then ak.write(o,f)
ak.close(o)end end end)local h,i=ao,aq
if al then pcall(al.setActiveBuffer,0)
local o,m,n=pcall(al.getResolution)if o and m and n then h,i=m,n end;local p=_G._TOS or{}
bp(al,bo({code=d,sym=a,hex=k,detail=b,report=g,status=string.format("uptime %ds | %d KB free | TOS %s",math.floor(aj.uptime()),math.floor(
aj.freeMemory()/1024),tostring(p.version or"?"))},h,i),h,i,aD)end;aj.beep(400,0.15)aj.pullSignal(0.05)
aj.beep(400,0.15)aj.pullSignal(0.05)aj.beep(400,0.15)while true do
local m=aj.pullSignal(math.huge)if m==ax then break end end
aj.shutdown(true)end