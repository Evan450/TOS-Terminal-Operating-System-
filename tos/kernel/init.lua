
local aA,aG,aH,aI,aJ,aK,aL,as,at,aC,au,ap,aB,ac,aM,aN,av,aO,aP,aQ,aw,ax,aR,aS,am,aT,aD,aq,aE,an,aU,aV="  BAD ","  OK  "," (unreadable)","/var/crash","KB free)","Result: %d OK, %s, %d damaged","^[^\n]*","collect","component","eeprom","filesystem","function","hotplug","kernel","kernel.compress","kernel.cron","kernel.crypto","kernel.fs","kernel.log","kernel.proctree","kernel.screen","kernel.serialize","kernel.srm","kernel.taskview","key_down","no EEPROM","raised","repair","screen","string","tos_focus","tos_seat_changed"local af=require("computer")local ak=require(at)local ah={}local al=false
local aW=false;local ab,aj,ai,ad,ae,ag;local ao;local ay={}
local function ar(b,a)a=tostring(a)
local c=a:match("Module not found: ([%w_.]+)")
if c then local d="/tos/"..c:gsub("%.","/")local e=ae and
ae.readFile("/tos/system_manifest.lua")if e and not
e:find('"'..d..'.lua"',1,true)and not
e:find('"'..d..'/init.lua"',1,true)then
ay[#ay+1]=b;return end;a=d..
".lua is missing from this disk"end;ab.warn(ac,b.." not available: "..a)end;local az={}
function ah.boot(a)a=a or{}local q=a.earlyPrint or function()end
local w=a.earlyMinLevel or 1;local function d(A,B)if w<=1 then q(A,B)end end;local e=a.bootcfg;local g=a.bootcfgMod
local function f(B,A)if
g and e and g.wants then return g.wants(e,B,A)end;return A end;local l=40960
local function i()
local B=
(aj and aj.freeMemory and aj.freeMemory(l))or af.freeMemory()local A=B>l;if g and e and g.ramOK then return g.ramOK(e,A)end
return A end
local j=(e and e.memprofile==true)and{}or nil
local function c(A)if not j then return end
if type(collectgarbage)==ap then
pcall(collectgarbage,as)else local B={}
for C=1,10 do local D=table.pack(af.pullSignal(0))if D.n>0 and
D[1]~=nil then B[#B+1]=D end end;for D,C in ipairs(B)do
pcall(af.pushSignal,table.unpack(C,1,C.n))end end
j[#j+1]={stage=A,free=af.freeMemory(),t=af.uptime()}end;c("1 core modules")ab=require(aP)
ab.init({earlyPrint=q,earlyMinLevel=a.earlyMinLevel,bootProgress=a.bootProgress})
ab.info(ac,"TOS Kernel v".._G._TOS.version..
" (build "..tostring(_G._TOS.build or"?")..
", "..tostring(
_G._TOS.variant or"?")..") starting")_G._TOS.log=function(A,B)ab.info(A,B)end
_G._TOS.logObj=ab;c("2 hardware detection")
ab.info(ac,"Scanning hardware...")aj=require("kernel.hal")aj.scan()local h=aj.systemInfo()
ab.info(ac,string.format("CPU T%d | GPU T%d | RAM %s | %d components",h.cpuTier,h.gpuTier,
h.memTierName or("T"..h.memTier),h.components))if h.canNetwork then local A=aj.checkWireless()h.hasWireless=A
ab.info(ac,"Network: ".. (
A and"Wireless"or"Wired").." modem detected")end;if h.hasTunnel then
ab.info(ac,"Linked card (tunnel) detected")end;c("3 filesystem")
ab.info(ac,"Initializing filesystem...")ae=require(aO)ae.init(a.bootFS)
local r=a.bootFS and a.bootFS.address;local x,n=pcall(require,"kernel.diskmount")
if
x and type(n)=="table"then ao=n;local A=_G._TOS.overlay
ao.init({fs=ae,log=ab,bootAddr=r,layerAddr=A and A.disk})
if A and A.missing then
ab.error(ac,"Overlay disk "..tostring(A.missing):sub(1,8)..
" is not here: running on the real root, and every write is permanent")end;for C,B in ipairs(aj.list(au))do
if B.address~=r then if not B.proxy then
B.proxy=ak.proxy(B.address)end;ao.mount(B.address,B.proxy)end end else
ar("Mounting of other disks",n)end
local y={"/tmp","/var","/var/log","/var/run","/var/pkg","/var/pkg/installed","/var/swap","/etc","/usr","/usr/bin","/usr/modules"}for B,A in ipairs(y)do
if not ae.exists(A)then ae.makeDirectory(A)end end
pcall(ab.attachFile,ae,"/var/log/kernel.log",{rotateBytes=16384})local o="/var/run/pwrstate"
do
local A=ae.exists(o)and ae.readFile(o)or nil;local B=0;if type(A)==an and#A>0 then
B=tonumber(A:match("\n(%d+)"))or 0;_G._TOS.unsafeShutdown=A:sub(1,1)~="C"else
_G._TOS.unsafeShutdown=false end;_G._TOS.bootCount=
B+1
do local C=ae.sweepAtomic({"/etc"})
if _G._TOS.unsafeShutdown then C=C+
ae.sweepAtomic({"/var/lib","/var/pkg","/root","/home"},true)end;if C>0 then
ab.warn(ac,"Recovered "..C.." interrupted write(s) from a prior crash")end end
pcall(ae.writeFile,o,"R\n".._G._TOS.bootCount.."\n"..
tostring((os.time and os.time())or 0))
if _G._TOS.unsafeShutdown then
ab.warn(ac,"PREVIOUS SHUTDOWN WAS UNSAFE (power loss / forced off) — state verified on boot")pcall(af.beep,880,0.1)pcall(af.beep,660,0.1)end end
pcall(function()local D=ak.list(aC)()if not D then return end;local B=ak.proxy(D)if not
(B and B.getData)then return end;local E=B.getData()if type(E)~=an or not
E:find("SRM:",1,true)then return end
local G,C=pcall(require,aR)if not(G and C)then
ab.warn("srm","A POST fault is parked in the EEPROM but kernel.srm "..
"would not load: "..tostring(C))return end
local A=C.readFault({eeprom=B})if not A then return end;local F=A.code..
(A.err and(" / "..A.err)or"")
ab.error("srm","LAST BOOT FAILED POST — SRM "..F..
": "..A.why)
d("  SRM "..F..": last boot failed POST",0xFF6600)d("    "..A.why,0xFFAA00)
d("    (run 'srm' for the full report)",0xAAAAAA)local H,I=C.clearFault({eeprom=B})if not H then
ab.warn("srm","could not clear the parked code: "..
tostring(I))end
if _G._TOS then _G._TOS.postFault=A end end)local s=math.floor(ae.spaceFree("/")/1024)local z=math.floor(
ae.spaceTotal("/")/1024)
ab.info(ac,string.format("Boot disk: %dKB free / %dKB total",s,z))
if s<32 then ab.warn(ac,"WARNING: Very low disk space!")end
if e and e.repair then
ab.warn(ac,"SELF-REPAIR requested — checking system state...")e.repair=false
pcall(function()if g and g.save then g.save(ae,e)end end)
local E={fs=ae,log=ab,serialize=(function()local G,H=pcall(require,ax)return G and H or nil end)()}local A,C,B=nil,0,0;local F,D=pcall(require,aR)
if F and type(D)=="table"then
local H,G=pcall(D.repair,E)
if H and type(G)=="table"then A=G.findings;C=G.fixed or 0;B=
(G.counts.warn or 0)+ (G.counts.err or 0)else
ab.warn(aq,
"self-repair failed: "..tostring(G))end else
ab.warn(aq,"kernel.srm unavailable ("..tostring(D)..") — falling back to kernel.repair")local H,G=pcall(require,"kernel.repair")
if H and G then
local J,I=pcall(G.run,E)
if J and type(I)=="table"then A={}for L,K in ipairs(I.lines or{})do
A[#A+1]={text=K,sev=K:sub(1,5)==
"WARN:"and"warn"or"info"}end
C,B=I.fixed or 0,I.warned or 0 else
ab.warn(aq,"self-repair failed: "..tostring(I))end else
ab.warn(aq,"kernel.repair unavailable: "..tostring(G))end end
if A then local H={ok=0x00FF00,info=0xAAAAAA,warn=0xFFAA00,err=0xFF6600}for J,I in
ipairs(A)do ab.info(aq,I.text)
d("  "..I.text,H[I.sev]or 0xAAAAAA)end
local G=string.format("Self-repair: %d fixed, %d warning(s)",C,B)ab.warn(aq,G)
d("  "..G,B>0 and 0xFFAA00 or 0x00FF00)end end
if ae.exists("/var/pkg/archive")then
local B,A=pcall(require,"kernel.pkgfs")
if B and type(A)=="table"then
local C,D=pcall(A.boot,{fs=ae,log=ab})if not C then
ab.error(ac,"Package archives: "..tostring(D))end else
ab.error(ac,"Package archives did not load: "..tostring(A))end end;c("4 system configuration")local b=nil
do
ab.info(ac,"Loading configuration...")local B,A=pcall(require,"kernel.config")
if B then b=A;b.init(ae)
_G._TOS.config=b;if b.damaged then
ab.error(ac,"/etc/tos.cfg cannot be read ("..
b.damaged.."). TOS is running on default settings until it is put right.")end
ab.info(ac,
"Device profile: "..b.deviceType())if b.get("verbose")then ab.setLevel("DEBUG")end else
ab.warn(ac,
"Config module not available: "..tostring(A))end end;c("4b disk swap")
if f("swap",true)then local B
do local E,D=pcall(require,aM)if E and D then
pcall(D.init,{log=ab})_G._TOS.compress=D;B=D end end;local C,A=pcall(require,"kernel.swap")
if C and A then
local D,E=pcall(A.init,{fs=ae,serialize=require(ax),log=ab,config=b,compress=B})if D then _G._TOS.swap=A else
ab.warn(ac,"Swap init failed: "..tostring(E))end else ar("Swap",A)end end;c("4b2 internet card transport")do
local B,A=pcall(require,"kernel.internet")
if B and A then pcall(A.init,{log=ab,config=b})_G._TOS.internet=A end end
c("4c jbod disk pooling")
if f("jbod",false)then local B,A=pcall(require,"kernel.jbod")
if B and A then
_G._TOS.jbod=A;ab.info(ac,"JBOD disk pooling enabled")
local C=A.loadConfig(ae)
if C and type(C.pools)=="table"then
for E,D in ipairs(C.pools)do
if
type(D)=="table"and
type(D.mount)==an and type(D.members)=="table"then local F={}for E,G in ipairs(D.members)do local I,H=pcall(ak.proxy,G)
if I and H then F[#F+1]=H end end
if#F==0 then
ab.warn(ac,"JBOD pool "..D.mount..
": no members present, not mounted")else local G=A.makePool(F)local H,I=ae.mount(D.mount,G)
if H then
ab.info(ac,string.format("JBOD mounted %s (%d/%d members)",D.mount,
#F,#D.members))else
ab.warn(ac,"JBOD mount "..D.mount.." failed: "..tostring(I))end end end end end else
ab.warn(ac,"JBOD enabled but module unavailable: "..tostring(A))end end;c("5 event system")
ab.info(ac,"Starting event system...")ai=require("kernel.event")
local t={screen=true,gpu=true,keyboard=true}
local function u()for B,A in ipairs({av,aM})do local C=package.loaded[A]
if C then pcall(C.init)end end end
ai.on("component_added",function(C,A,B)aj.handleComponentAdded(A,B)
if B=="data"then u()end
ab.info(aB,"Added: "..B.." ["..A:sub(1,8).."]")if t[B]then ai.push(aV,"added",B,A)end
if B==au and ao then
local E,D=pcall(ak.proxy,A)if E and D then local F,G=ao.mount(A,D)
if F then ai.push("tos_disk_added",A,F,G)end end end end,ac)
ai.on("component_removed",function(C,B,A)aj.handleComponentRemoved(B,A)
if A=="data"then u()end
ab.info(aB,"Removed: "..A.." ["..B:sub(1,8).."]")if t[A]then ai.push(aV,"removed",A,B)end
if A==au and ao then
local D,E=ao.unmount(B)if D then ai.push("tos_disk_removed",B,D,E)end end end,ac)
ai.on("screen_resized",function(D,A,B,C)local F,E=pcall(require,aw)if
not(F and E and E.onResized)then return end;if E.onResized(A,B,C)then local G,H=E.getResolution()
ab.info(aE,string.format("Screen resized externally -> %dx%d",
G or 0,H or 0))end end,ac)c("6 process manager")
ab.info(ac,"Starting process manager...")ad=require("kernel.process")c("7 display system")local p=b and
b.isHeadless()
if p then
ab.info(ac,"Headless mode — skipping display init")
ag={init=function()end,clear=function()end,fill=function()end,set=function()end,getSize=function()return 0,0 end,getGpuTier=function()return 0 end,getGpuDepth=function()return 1 end,getTheme=function()
return setmetatable({},{__index=function()return
0xFFFFFF end})end,getGpu=function()return nil end,fit=function(A)return A or""end,c=function()return
0xFFFFFF end}else ab.info(ac,"Initializing display...")
ag=require("kernel.display")local B,C,A=a.screenW,a.screenH
do local G,F=pcall(require,aw)
if
G and F and F.specFromConfig then local H=F.specFromConfig(b)F.setPolicy(H)
local I,J,K=F.gpuTarget(a.gpu,nil,H)if I and J then B,C=I,J end;A=K end end;ag.init(a.gpu,B,C)local D,E=ag.getSize()
ab.info(ac,string.format("Display: %dx%d, GPU Tier %d (%d-bit color)",
D or 0,E or 0,ag.getGpuTier(),ag.getGpuDepth()))if A then ab.warn(aE,A)end end;c("8 power monitor")
do
if f("power",i())then
local B,A=pcall(require,"kernel.power")
if B then A.init({log=ab,config=b})_G._TOS.power=A
local D,E=pcall(A.applyProfile,(b and
b.get("powerProfile"))or"balanced",b and
{idle=b.get("powerIdleSec"),blank=b.get("screenBlankSec")})local C=D and A.PROFILES[E or""]
if C and C.buffer~="auto"then pcall(function()
require(aw).setBuffer(C.buffer)end)end
if b and b.isTablet()then
ai.interval(10,function()A.check()end,"kernel:power")
A.onLow(function(F)if _G._TOS.audio then _G._TOS.audio.warning()else
af.beep(800,0.3)end end)
A.onCritical(function(F)if _G._TOS.audio then _G._TOS.audio.critical()else
af.beep(400,0.5)end
ab.fatal("power","Battery critical!")
if not b or b.get("critBatShutdown")~=false then
ab.warn("power","Critical battery — clean shutdown to protect data")pcall(ab.flush)ah.shutdown(false)end end)
ab.info(ac,"Tablet mode: battery monitoring active")end else ar("Power profiles",A)end else
ab.warn(ac,i()and"Skipping power module (boot profile)"or
("Skipping power module (low memory: "..math.floor(
af.freeMemory()/1024)..aJ))end end
local function k(A,B,C)if not
ae.exists("/tos/"..B:gsub("%.","/")..".lua")then return end;local D,E=nil,false
_G._TOS[A]=setmetatable({},{__index=function(G,F)if
D then return D[F]end;local I,H=pcall(require,B)
if
not I or type(H)~="table"then if not E then E=true
ab.warn(ac,A..": lazy load failed: "..tostring(H))end;return nil end;if H.init and C then pcall(H.init,C())end;D=H;_G._TOS[A]=H;ab.info(ac,
A.." module ready (on demand)")
return H[F]end})end;c("9 security subsystem")
do
if aj.freeMemory(l)>l then
local B,A=pcall(require,av)
if B then A.init()
ab.info(ac,"Crypto: "..
(A.hasHardware()and"Hardware"or"Software"))
pcall(function()if
not(A.addEntropy and A.exportEntropy and ae)then return end;local E="/etc/entropy"
if ae.makeDirectory and not
ae.exists("/etc")then ae.makeDirectory("/etc")end;if ae.exists(E)then local F=ae.readFile(E)if type(F)==an and#F>0 then
A.addEntropy(F)end end
A.addEntropy(
tostring(af.uptime()).."|"..
tostring(af.freeMemory()).."|"..tostring({}))ae.writeFile(E,A.exportEntropy(64))end)local D,C=pcall(require,"kernel.users")
if D then
C.init({fs=ae,crypto=A,log=ab,config=b})_G._TOS.users=C;local F,E=pcall(require,"kernel.securefs")
if F then
E.init({fs=ae,users=C,log=ab,process=ad})_G._TOS.securefs=E;_G._TOS.bootSession=C.kernelSession()
ab.info(ac,"Security: users + securefs ready")k("trash","kernel.trash")
local I,H=pcall(require,"kernel.profile")
if I and H and H.init then
H.init({securefs=E,users=C,log=ab,serialize=require(ax)})_G._TOS.profile=H;ab.info(ac,"Profile module ready")end;local J,G=pcall(require,"kernel.i18n")
if J and G and G.init then
G.init({fs=ae,log=ab,serialize=require(ax),config=_G._TOS.config})_G._TOS.i18n=G;if G.language()~="en"then
ab.info(ac,"Language: "..G.language())end end
k("backup","kernel.backup",function()return{securefs=E,fs=ae,crypto=A,log=ab}end)
k("keychain","kernel.keychain",function()
return{securefs=E,users=C,log=ab,serialize=require(ax)}end)if ai then
ai.interval(300,function()C.sweepSessions()end,"kernel:session_sweep")end else
ab.warn(ac,"SecureFS not available: "..tostring(E))end else
ab.warn(ac,"User system not available: "..tostring(C))_G._TOS.usersFailure=tostring(C)end else
ab.warn(ac,"Crypto not available: "..tostring(A))end else
ab.warn(ac,"Skipping security (low memory: "..
math.floor(af.freeMemory()/1024)..aJ)end end;c("9b theme manager")
if ag and ag.isMonochrome and
not ag.isMonochrome()and f("theme",i())then
local B,A=pcall(require,"kernel.theme")
if B then
A.init({display=ag,securefs=_G._TOS.securefs,log=ab})_G._TOS.theme=A
ab.info(ac,"Theme manager ready ("..#A.list().." presets)")else ar("Themes",A)end end;c("10 network")
if
(aj.has("modem")or aj.has("tunnel"))and f("net",i())then
local B,A=pcall(require,"kernel.net")
if B then
local C=pcall(A.init,{log=ab,config=b,event=ai,fs=ae})
if C then _G._TOS.net=A
ab.info(ac,"Network ready (".. (A.getHostname())..")")local E,D=pcall(require,"kernel.net.aliases")
if E and D and D.init then
D.init({fs=ae,securefs=_G._TOS.securefs,users=_G._TOS.users,log=ab,serialize=require(ax)})_G._TOS.net.aliases=D
ab.info(ac,"Peer aliases ready")end else ab.warn(ac,"Network init failed")end elseif
ae.exists("/etc/stripped.cfg")and
(function()
local D,C=pcall(require,"kernel.strip")return
D and type(C)=="table"and C.isStripped("/tos/kernel/net/init.lua")end)()then
ab.info(ac,"Network: stripped from this machine ('strip restore network' brings it back)")else ar("Network",A)end else
if
not(aj.has("modem")or aj.has("tunnel"))then ab.info(ac,"No network hardware - skipping")elseif i()then
ab.warn(ac,"Skipping network (boot profile)")else
ab.warn(ac,"Skipping network (low memory: "..
math.floor(af.freeMemory()/1024)..aJ)end end;c("11 startup services and compatibility")
if
f("services",i())then local B,A=pcall(require,"kernel.rc")
if B then
A.init({fs=ae,log=ab,proc=ad})A.runAll()_G._TOS.rc=A
ab.info(ac,"Startup services loaded")if ai then
ai.interval(30,function()A.supervise()end,"kernel:rc_supervise")end end else _G._TOS.servicesOff=true
ab.warn(ac,"Startup services skipped (boot profile)")end
if f("cron",i())then
if ae.exists("/etc/cron.dat")then local B,A=pcall(require,aN)if B then
A.init({fs=ae,log=ab,event=ai})_G._TOS.cron=A
ab.info(ac,"Cron scheduler initialized")end else k("cron",aN)end else _G._TOS.cronDisabled=true
ab.warn(ac,"Cron scheduler skipped (boot profile)")end
do if not f("packages",true)then _G._TOS.pkgDispatchDisabled=true
ab.warn(ac,"Package command dispatch disabled (boot profile)")end
k("pkg","kernel.pkg")end;if ai then
ai.interval(30,function()pcall(ab.flush)end,"kernel:log_flush")end
if not f("compat",true)then
_G._TOS.compatDisabled=true
ab.warn(ac,"OpenOS compat disabled (boot profile)")else
ab.info(ac,"OpenOS compat: lazy (loads on first use)")end;c("12 audio feedback system")
if f("audio",true)then
local B,A=pcall(require,"kernel.audio")
if B then A.init(b)_G._TOS.audio=A
ab.info(ac,"Audio feedback: ".. (
A.isEnabled()and"enabled"or"disabled"))else ab.info(ac,"Audio module not available")end end;ah.gc=aj.reclaim;_G._TOS.fs=ae;_G._TOS.kernel=ah;_G._TOS.proc=ad
_G._TOS.event=ai;c("13 boot complete")if type(collectgarbage)==ap then
pcall(collectgarbage,"setpause",120)end
local m=
(aj and aj.freeMemory and aj.freeMemory())or af.freeMemory()local v=af.uptime()-_G._TOS.bootTime
if j then
_G._TOS.bootMem=j
for B,A in ipairs(j)do local C=j[B+1]
ab.info("memprofile",C and
string.format("%-36s used %4dK, %5dK free after",A.stage,math.floor((A.free-
C.free)/1024),math.floor(C.free/1024))or string.format("%-36s %5dK free",A.stage,math.floor(
A.free/1024)))end end
ab.info(ac,"Boot complete! Free memory: "..math.floor(m/1024).."KB")
ab.info(ac,string.format("Boot time: %.1fs",v))if#ay>0 then
ab.info(ac,"Not part of this install: "..table.concat(ay,", "))end
pcall(ah.checkLastCrash)if m<20480 then
ab.warn(ac,"LOW MEMORY: "..math.floor(m/1024).."KB free!")end
do
local A=ah.manifestAnchorWarning()if A then
ab.warn(ac,"Manifest does not match its EEPROM anchor: "..A)end end
d(string.format("  Boot complete: %.1fs, %dK free",v,math.floor(m/1024)),0x00FF00)
if _G._TOS.audio then _G._TOS.audio.bootComplete()end
do
local B,A,C=pcall(function()local D=_G._TOS and _G._TOS.fs;if not(D and D.exists)then
return nil end;if D.exists("/etc/selftest.on")then
return require("kernel.selftest")end
if D.mounts then local F,E=pcall(D.mounts)
if F and type(E)==
"table"then
for H,G in ipairs(E)do local I=G.mountPoint
if I and I~="/"and
(
D.exists(I.."/selftest.on")or D.exists(I.."/selftest/selftest.on"))then return false,I end end end end;return nil end)
if B and A==false and C then
ab.warn(ac,"self-test disk at "..tostring(C)..
" ignored: this machine is not armed (create /etc/selftest.on)")
d("  Self-test disk ignored: create /etc/selftest.on to allow it",0xFFFF00)end
if B and A then
ab.info(ac,"selftest marker present - running boot battery")d("  Running self-test battery...",0xFFFF00)
pcall(A.init,{fs=_G._TOS.fs,computer=af,log=ab})local E,D=pcall(A.run,{fs=_G._TOS.fs,computer=af})
if E and
D then
d(string.format("  Self-test: %d passed, %d failed, %d skipped",D.pass,D.fail,D.skip),
D.fail>0 and 0xFF0000 or 0x00FF00)else
ab.error(ac,"selftest battery errored: "..tostring(D))
d("  Self-test ERRORED (see /var/selftest.log)",0xFF0000)end end end
if not p then local A=0
if b then A=tonumber(b.get("bootPause"))or
(b.get("verbose")and 1.5 or 0)end;if A>0 then af.pullSignal(A)end end;ab.detachEarlyPrint()
c("14 login -> shell / headless loop")ah.boot=nil
if p then ah.headlessMain()else ah.loginAndStartShell()end end
local function aX(a,d,b,c)local e=a.getTheme()a.clear(e.bg)
if type(c)==an and
c:find("Module not found",1,true)then
a.set(2,2,"TOS is damaged and cannot start.",e.error,e.bg)
a.set(2,4,"The user system is missing from this",e.fg,e.bg)
a.set(2,5,"disk, so nobody can log in. More",e.fg,e.bg)a.set(2,6,"memory will not help.",e.fg,e.bg)
a.set(2,8,"Reinstall TOS from a disk or network.",e.dim,e.bg)else
a.set(2,2,"Not enough memory for TOS to start.",e.error,e.bg)
a.set(2,4,"The user system did not fit, so nobody",e.fg,e.bg)
a.set(2,5,"can log in. TOS needs at least 1 MB",e.fg,e.bg)a.set(2,6,"(one Tier 3.5 memory stick).",e.fg,e.bg)
a.set(2,8,"Add memory, then power on again.",e.dim,e.bg)end
a.set(2,10,"Press any key to power off.",e.dim,e.bg)if b then pcall(b)end;repeat until d(math.huge)==am end
local function aY(b,c,d,e,a)local f=c.getUser and c.getUser("root")if not
(f and f.firstBoot)then return nil end
local function g(h,i)
b.fill(2,h,e-3,1," ",a.fg,a.bg)b.set(2,h,i,a.dim,a.bg)local k,j=2+#i,""
while true do
b.set(k,h,
string.rep("*",math.min(#j,e-k-2)).."_ ",a.fg,a.bg)local n,o,l,m=d(0.5)
if n==am then
if m==28 then return j elseif m==14 then if#j>0 then j=j:sub(1,-2)end elseif
l and l>=32 and l<127 and#j<64 then j=j..string.char(l)end end end end
b.set(2,3,"First boot: set a password for root.",a.dim,a.bg)
while true do local h=g(5,"New password: ")local i=g(6,"Confirm:      ")b.fill(2,8,e-
3,1," ",a.fg,a.bg)
if#h<6 then
b.set(2,8,"Password must be 6+ characters.",a.error,a.bg)elseif h~=i then
b.set(2,8,"Passwords don't match. Try again.",a.error,a.bg)else local k=c.login("root","root",{setCurrent=true})
local j,l=false,"the default password was not accepted"
if k then j,l=c.changePassword("root","root","root",h)end
if j and c.promoteAfterFirstBoot then j,l=c.promoteAfterFirstBoot(k)end;if j then
b.set(2,8,"Password set. Starting TOS...",a.success,a.bg)d(1)return k end
b.set(2,8,"Could not set it: "..tostring(l),a.error,a.bg)end;d(1.5)end end
local function aZ(c,d,e,a,b,f)local g={}
for i,h in ipairs(c)do if a(d[h])then b[h]=nil elseif not a(e[h])and(b[h]or 0)<f then g[
#g+1]=h end end;return g end
local function a_(b,a,c,d)return b==0 and d>0 and not(a and c-a<5)end
local function ba(b,a,c)
local d=a and a:find("Out of memory loading",1,true)return b<= (d and 1 or 3)and c>=64*1024 end
function ah.loginAndStartShell()al=true;local a=_G._TOS.users;local q=_G._TOS.securefs;local function i(r)
pcall(aj.freeMemory,r)end
local function l()local s,A=ag.getSize()local r=ag.getTheme()
ag.clear(r.bg)
ag.set(2,2,"TOS - Authentication Required",r.title,r.bg)
if not a then
aX(ag,af.pullSignal,function()if _G._TOS.audio then _G._TOS.audio.critical()else
af.beep(400,0.5)end end,_G._TOS.usersFailure)ah.shutdown()return nil end;local x=aY(ag,a,af.pullSignal,s,r)if x then return x end
ag.set(2,3,"Low memory mode. Enter root password.",r.dim,r.bg)ag.set(2,5,"Password: ",r.dim,r.bg)local v="/var/lockout.dat"
local function z()
local B,C=pcall(require,aO)local ae=(B and C)or nil;if not ae or not ae.exists or
not ae.exists(v)then return 0 end
local D=ae.readFile(v)local E=tonumber(D or"")or 0;return E end
local function y(B)local C,D=pcall(require,aO)local ae=(C and D)or nil;if not ae or
not ae.writeFile then return end
if
ae.exists and not ae.exists("/var")and ae.makeDirectory then ae.makeDirectory("/var")end;pcall(ae.writeFile,v,tostring(B))end;local t=af.uptime()local u=z()
if u>0 and u>t and(u-t)<3600 then local B=u-t
ag.set(2,4,string.format("Locked: wait %ds before retrying.",math.ceil(B)),r.error,r.bg)local C=t+B;while af.uptime()<C do
af.pullSignal(math.min(1,C-af.uptime()))end
ag.fill(2,4,s-3,1," ",r.fg,r.bg)end;local w=5
for B=1,w do ag.fill(12,5,s-13,1," ",r.fg,r.bg)local C=""
while true do
ag.set(12,5,string.rep("*",
#C).."_ ",r.fg,r.bg)local I,J,G,H=af.pullSignal(0.5)if I==am then
if H==28 then break elseif H==14 then
if#C>0 then C=C:sub(1,-2)end elseif G and G>=32 and G<127 then C=C..string.char(G)end end end;local E=a.login("root",C,{setCurrent=true})
if E then y(0)
ag.set(2,7,"Access granted.",r.success,r.bg)af.pullSignal(0.5)return E end;local D=2^B;if ab then
ab.warn("auth",string.format("minimalAuth: bad root password (attempt %d/%d), backoff %ds",B,w,D))end;local F=w-B
if F>0 then
ag.set(2,7,string.format("Wrong password. Wait %ds. (%d attempts left)",D,F),r.error,r.bg)ag.fill(12,5,s-13,1," ",r.fg,r.bg)
local G=af.uptime()+D;while af.uptime()<G do
af.pullSignal(math.min(1,G-af.uptime()))end
ag.fill(2,7,s-3,1," ",r.fg,r.bg)end end;y(af.uptime()+60)
ag.set(2,7,"Too many attempts. Rebooting (locked 60s)...",r.error,r.bg)if _G._TOS.audio then _G._TOS.audio.critical()else
af.beep(400,0.5)end;af.pullSignal(3)
ah.reboot()return nil end;local g=nil;local k=false;i(256*1024)
if af.freeMemory()<32768 then
ab.warn(ac,"Low memory - using minimal auth")k=true else local s,r=pcall(require,"shell.login")if s then g=r else
ab.warn(ac,"Login module not available: "..
tostring(r))k=true end end;local j=nil;do local s,r=pcall(require,"shell.init")
if s then j=r else ab.error(ac,"Shell module failed: "..
tostring(r))end end
local c=require(aw)
local p={["fs.read"]=true,["fs.write"]=true,["compat.io"]=true,[at]=true,["load"]=true,["net"]=true,["peripheral.redstone"]=true,["peripheral.robot"]=true,["peripheral.inventory"]=true,["peripheral.tape"]=true,["peripheral.printer"]=true,["peripheral.modem"]=true,["peripheral.tractor"]=true,["peripheral.piston"]=true,["peripheral.hologram"]=true}local d={}local b={}local h={}local m;local n;local e=0;local o
local function f(r)local t=c.displayProxy(r)
if not t then return nil end;local u=package.loaded["kernel.clipboard"]
if u then u.clear(r)end;ad.endPrograms(r)
if c.count and c.count()==1 then
local w,x=_G._TOS.theme,_G._TOS.i18n;if w and w.useDefault then pcall(w.useDefault)end;if
x and x.useSystem then pcall(x.useSystem)end end
local v=a and a.loginSession and a.loginSession(r)or nil
local s=ad.spawn("login@"..r,function()local w=nil
if k then w=l()elseif g then local y=g.new and g.new()or g
local z,x,A=pcall(y.run,{display=t,event=ai,users=a,proc=ad,log=ab})
if z then
if A=="shutdown"then
ab.info(ac,"Operator chose shutdown at the login screen (display "..r..")")
if ah and ah.shutdown then ah.shutdown()else af.shutdown(false)end;return end;w=x else
ab.error(ac,"Login error on display "..r..": "..tostring(x))w=l()end end;if w then d[r]=w;b[r]=o(r,w)_G._TOS.shellPIDs=b end end,{display=r,priority=2,source=ac,principal=v})if s then pcall(ad.setForeground,s,r)end;h[r]=s;return s end
o=function(r,s)local t=c.displayProxy(r)if not t or not j then return nil end;local u=nil;if s and
a then u=a.getSession(s)end
if not u then if ab then
ab.error(ac,"Refusing to spawn shell on display "..
tostring(r)..": no valid session token")end;return nil end;local v=u.user or"?"
if
_G._TOS.theme and _G._TOS.theme.applyForUser then pcall(_G._TOS.theme.applyForUser,u)end
if _G._TOS.profile and _G._TOS.profile.load and
_G._TOS.profile.apply then
pcall(function()
local B=_G._TOS.profile.load(u)_G._TOS.profile.apply(B,{session=u})end)end
local y=setmetatable({display=t,displayIdx=r,getDisplay=function()return t end,getDisplayIdx=function()return r end},{__index=ah})
ab.info(ac,"Seat "..r..": shell for "..v)local w=j.run
if v=="kiosk"then local C,B=pcall(require,"shell.kiosk")
if
C and B and B.run then w=B.run
ab.info(ac,"Seat "..r..": KIOSK mode")else local D=tostring(B)w=function()
error("kiosk shell would not load: "..D,0)end end end;i(1024*1024)
ab.info(ac,string.format("Seat %d: loading shell (%dKB free)",r,math.floor(
af.freeMemory()/1024)))
local x=ad.spawn("shell:"..v.."@"..r,function()local C=af.uptime()local B,D=pcall(w,y,s)if B or
af.uptime()-C>60 then e=0 end
if not B then local E=tostring(D)n=E
i()
ab.error(ac,"Shell crashed on display "..r..": "..E)
pcall(function()
if t then local G,H=t.getSize()local F=t.getTheme()
t.fill(1,2,G,3," ",F.fg,F.bg)t.set(2,2,"Shell crashed:",F.error,F.bg)
t.set(2,3,t.fit(E,G-2),F.dim,F.bg)af.pullSignal(2)end end)end;if B then m=af.uptime()end;ai.push("tos_shell_exited",r)end,{priority=1,source=ac,tsr=false,principal=u,token=s,cwd=
u and u.home or"/",caps=p,display=r,inherit=false})local z,A=ad.setForeground(x,r)if not z then
ab.error(ac,"Seat "..
r..": foreground handoff FAILED ("..tostring(A)..
") — input will not reach the shell")end;return x end
if j then _G._TOS.bootSession=nil;_G._TOS.bootCompleted=true;local t=c.count()
for z,y in
ipairs(c.indices())do local B=f(y)local A=c.get(y)
ab.info(ac,string.format("Seat %d: gpu=%s screen=%s keyboards=%d login pid=%s",y,tostring(
A and A.gpu and A.gpu.address or"?"):sub(1,8),tostring(
A and A.screen or"?"):sub(1,8),(
A and A.keyboards and#A.keyboards)or 0,tostring(
B or"FAILED")))end;_G._TOS.shellPIDs=b;if t>1 then
ab.info(ac,"Multi-seat: "..t.." displays active")end;local u=0;local r={}local v,s=0,{}local w=
ad.STATE and ad.STATE.DEAD or"dead"local function x(y)local z=y and ad.get(y)return
z~=nil and z.state~=w end
while al do
local y=
ai.takeKept()or
table.pack(ai.pull(
(ad.hasQueued and ad.hasQueued())and 0 or ad.restFor(0.1)))
if

(y[1]==am or y[1]=="key_up"or y[1]=="clipboard")and c.displayForKeyboard(y[2])==0 then y=table.pack(nil)end;if y[1]=="tos_shutdown"then al=false;break end
if y[1]=="tos_logout"then
local A=y[2]
if not A then local C,B=nil,0;for D in pairs(b)do B=B+1;C=D end
if B==1 then A=C
ab.warn(ac,
"tos_logout without a seat index — assuming seat "..C)else
ab.warn(ac,"tos_logout without a seat index ignored ("..B.." seats live)")end end
if A then
if b[A]then ad.kill(b[A],{kernel=true})b[A]=nil end;if a and d[A]then a.logout(d[A])d[A]=nil end;ab.info(ac,"Seat "..A..
": logged out")f(A)e=0 end;y=table.pack(nil)end
if y[1]=="tos_shell_exited"then local A=y[2]
if A and not b[A]then elseif A then b[A]=nil;if a and d[A]then
a.logout(d[A])d[A]=nil end
ab.info(ac,"Seat "..
A..": shell exited, respawning login")f(A)end;y=table.pack(nil)end
if y[1]==am then local A=af.uptime()
if A-u>1 then u=A
local B=package.loaded and package.loaded[av]if B and B.addEntropy then
pcall(B.addEntropy,tostring(A)..
"|"..tostring(af.freeMemory()))end end end
if y[1]==am and y[3]==3 then local A=1;if c.displayForKeyboard then
A=c.displayForKeyboard(y[2])or 1 end;local B=ad.getForeground(A)if B and
ad.interrupt(B)=="killed"then
ab.warn(ac,"Killed PID "..B..
" via double Ctrl+C on display "..A)end
y=table.pack(nil)end
if y[1]==am and y[3]==20 then local A=1;if c.displayForKeyboard then
A=c.displayForKeyboard(y[2])or 1 end;local B=az[A]
local C=B and ad.get and ad.get(B)
if C and C.state~=ad.STATE.DEAD and b[A]==B then
ad.setForeground(B,A,{kernel=true});(ad.signalKernel or ad.signal)(B,"tos_monitor")y=table.pack(
nil)elseif b[A]and not pcall(require,aS)then(ad.signalKernel or
ad.signal)(b[A],"tos_monitor")y=table.pack(
nil)else local D=r[A]
local E=D and ad.get and ad.get(D)
if E and E.state~=ad.STATE.DEAD then y=table.pack(nil)else local H=nil;if a and
d[A]then H=a.getSession(d[A])end;local J=d[A]local I=b[A]local F=I or
ad.getForeground(A)local G
G=ad.spawn("monitor@"..A,function()
local K=ah.taskSwitcher(A,H,{pull=function()return
coroutine.yield()end,fgPID=I,selfPid=G})r[A]=nil
if not(K and ad.get and ad.get(K))then if
F and ad.get and ad.get(F)then

ad.setForeground(F,A,{kernel=true});(ad.signalKernel or ad.signal)(F,aU)end end end,{priority=2,source=ac,principal=H,token=J,display=A})r[A]=G;ad.setForeground(G,A,{kernel=true})
y=table.pack(nil)end end end
if y[1]==am and y[3]==2 then local A=1;if c.displayForKeyboard then
A=c.displayForKeyboard(y[2])or 1 end;local C=ad.getForeground(A)local B=b[A]
if
C and B and C~=B then local D=ad.get and ad.get(B)
if D and
D.state~=ad.STATE.DEAD then ad.setForeground(B,A,{kernel=true});(
ad.signalKernel or ad.signal)(B,aU)
ab.info(ac,
"Backgrounded PID "..tostring(C).." on display "..A.." (Ctrl+B)")end end;y=table.pack(nil)end
if y[1]==aV then local A,B=c.rebuild()
for D,C in ipairs(B)do if b[C]then
ad.kill(b[C],{kernel=true})b[C]=nil end;ad.endPrograms(C)if r[C]then
ad.kill(r[C],{kernel=true})r[C]=nil end;if az[C]then az[C]=nil end;if h[C]then
ad.kill(h[C],{kernel=true})h[C]=nil end;s[C]=nil;if d[C]then
if a then a.logout(d[C])end;d[C]=nil end
ab.warn(aB,"Display "..C.." removed")end;if c.count()==0 then
ab.warn(aB,"No display left: waiting for one")end
for D,C in ipairs(A)do f(C)ab.info(aB,"Display "..
C.." added, spawning login")end;y=table.pack(nil)end;local z=af.uptime()
if z-v>=1 and ad.count()>0 then v=z
for B,A in
ipairs(aZ(c.indices(),b,h,x,s,5))do if d[A]then if a then a.logout(d[A])end;d[A]=nil end;b[A]=
nil;s[A]=(s[A]or 0)+1
ab.warn(ac,"Seat "..A..
": its shell is gone without exiting"..
" (killed?), starting its login again ["..s[A].."/5]")f(A)end end;ad.tick(y.n>0 and y or nil)
if
a_(ad.count(),m,af.uptime(),c.count())then ab.warn(ac,"All processes terminated")for C,B in pairs(d)do if a then
a.logout(B)end end;for B in pairs(d)do d[B]=nil end;for B in
pairs(b)do b[B]=nil end;for B in pairs(package.loaded)do
if B:find("^shell%.")and
B~="shell.login"then package.loaded[B]=nil end end;i()local A=c.count()
if
al and A>0 then e=e+1
if ba(e,n,af.freeMemory())then
ab.warn(ac,string.format("Unexpected shell exit — recovering login on %d seat(s) [try %d, %dKB free]",A,e,math.floor(
af.freeMemory()/1024)))for C,B in ipairs(c.indices())do f(B)end else
ab.error(ac,string.format("Shell unrecoverable (%dKB free after GC) — dropping to emergency shell",math.floor(
af.freeMemory()/1024)))
pcall(ah.crashDump,string.format("shell unrecoverable (%dKB free after GC)",math.floor(af.freeMemory()/1024)))ah.emergencyShell()break end else break end end end else ah.emergencyShell()al=false end;ah.shutdown()end
function ah.crashWriteRaw(b,c,d,a)local f,h,i
pcall(function()f=af.getBootAddress()end)
pcall(function()h=af.tmpAddress()end)pcall(function()i=af.address()end)
local g,j={},{}local function k(m)
if type(m)==an and m~=h and not j[m]then j[m]=true;g[#g+1]=m end end;k(f)pcall(function()
for m in ak.list(au)do k(m)end end)local function e(n,o,...)return
pcall(ak.invoke,n,o,...)end
local function l(m,n,o)local r,p=e(m,"open",n,"w")if
not r or not p then return false end;local s,q,t=e(m,"write",p,o)
e(m,"close",p)
return s and q~=false and not(q==nil and t~=nil)end
for n,m in ipairs(g)do local o,p=e(m,"isReadOnly")
if o and p==false then local q=(m==f)
e(m,"makeDirectory",aI)if l(m,"/var/crash/"..b,q and c or d)then
l(m,"/var/crash/NEW",q and a or(a..
"\nmachine "..tostring(i)))return m,q end end end;return nil end
function ah.crashDump(a,b)local ae=_G._TOS and _G._TOS.fs;local f=math.floor(
(af.uptime and af.uptime())or 0)
local m=math.floor(
((
af.freeMemory and af.freeMemory())or 0)/1024)
local n=math.floor(
((af.totalMemory and af.totalMemory())or 0)/1024)
local c={"=== TOS CRASH REPORT ===","reason : "..tostring(a or"unknown"),"uptime : "..f.."s",
"memory : "..m.."KB free / "..n.."KB"}if b then c[#c+1]="detail :"for q in tostring(b):gmatch("[^\n]+")do
c[#c+1]="  "..q end end;local o=
table.concat(c,"\n").."\n"c[#c+1]=""
c[#c+1]="--- recent log ---"local g,d=pcall(require,aP)
if g and d and d.recent then
local r,q=pcall(d.recent,40)
if r and type(q)=="table"then for t,s in ipairs(q)do
c[#c+1]=string.format("[%8.1f][%s] %s",
tonumber(s.time)or 0,tostring(s.source or"?"),tostring(s.msg or""))end end end;local h="crash-"..f..".txt"local e="/var/crash/"..h;local i=
table.concat(c,"\n").."\n"local j=tostring(a or"unknown")..
" @ uptime "..f.."s"local k=false;if
ae and ae.writeFile then local q,r=pcall(ae.writeFile,e,i)
k=q and r and true or false end
if k then
pcall(ae.writeFile,"/var/crash/NEW",j)if g and d and d.warn then
pcall(d.warn,ac,"Crash report saved: "..e)end;return e end;local l,p=ah.crashWriteRaw(h,i,o,j)if not l then return false end
if p then return e end;return e.." on disk "..l:sub(1,8)end
function ah.checkLastCrash()local ae=_G._TOS and _G._TOS.fs;if
not(ae and ae.exists)then return end;local a={aI}
if ae.mounts then local f,e=pcall(ae.mounts)
if f and type(e)==
"table"then
for h,g in ipairs(e)do
local i,j=pcall(ak.type,type(g)=="table"and g.address)if
i and j==au and type(g.mountPoint)==an and g.mountPoint~="/"then
a[#a+1]=(g.mountPoint:gsub("/+$",""))..aI end end end end;local c;pcall(function()c=af.address()end)
local d,b=pcall(require,aP)
for e,f in ipairs(a)do local g=f.."/NEW"
if ae.exists(g)then local h=""
if ae.readFile then
local k,j=pcall(ae.readFile,g)if k and type(j)==an then h=j end end;local i=h:match("\nmachine (%S+)")
if
e==1 or(i~=nil and i==c)then
local j=(h:match(aL)or""):gsub("%s+$","")if j==""then j="a previous run"end;if d and b and b.warn then
b.warn(ac,"Last run crashed: "..j..

" — see "..f.. (e==1 and" (`crash`)"or""))end;if ae.remove then
pcall(ae.remove,g)end end end end end
function ah.setMonitorHost(a)if not ad then return false end
local b=ad.current and ad.current()
if not(b and b.display and b.pid)then return false end;local c=_G._TOS and _G._TOS.shellPIDs;if not
(c and c[b.display]==b.pid)then return false end;az[b.display]=
(a~=false)and b.pid or nil;return true end
function ah.isForeground()if not ad then return true end
local a=ad.current and ad.current()if not a then return true end
return ad.getForeground(a.display)==a.pid end
function ah.monitorList(b,c,a)if not ad then return{rows={},vitals=nil}end
local g,e=pcall(require,aQ)if not g then return nil end;a=a or{}
local d=ad.current and ad.current()
local f=e.gather({seat=b,session=c,small=a.small,shell=d and d.display==b and d.pid or nil,tabs=a.tabs,activeTab=a.activeTab})return{rows=f,vitals=e.vitals(f,a.W)}end
function ah.monitorAct(a,b)if not ad then return false,"scheduler unavailable"end
local c,d=pcall(require,aQ)if not c then
return false,"The process tree is not on this system, or there is no memory for it."end;return d.act(a,b)end
function ah.taskSwitcher(a,c,b)b=b or{}
local e=a and require(aw).displayProxy(a)or ag;if not e or not ad then return end
local g,d=pcall(function()local i,h=pcall(require,aS)if not i then
error(h,0)end;return h.run(e,a,c,b)end)package.loaded[aS],package.loaded[aQ]=nil,nil
if not g then ab.error(ac,
"Monitor: "..tostring(d))d=nil end;if b.pull then return d end;local f=ad.getForeground(a)if f then
(ad.signalKernel or ad.signal)(f,aU)end;return d end
function ah.emergencyShell()if not ag then return end;local g=_G._TOS.users;local h,q=ag.getSize()
local c=ag.getTheme()ag.clear(c.bg)
ag.set(2,2,"TOS EMERGENCY - Auth Required",c.error,c.bg)
if not g then
ag.set(2,3,"User system unavailable - cannot authenticate.",c.error,c.bg)ag.set(2,4,"Rebooting...",c.dim,c.bg)
af.pullSignal(3)ah.reboot()return end;ag.set(2,3,"Password: ",c.dim,c.bg)local i=false
for r=1,3 do
ag.fill(12,3,h-13,1," ",c.fg,c.bg)local s=""
while true do
ag.set(12,3,string.rep("*",#s).."_ ",c.fg,c.bg)local w,x,u,v=af.pullSignal(0.5)if w==am then
if v==28 then break elseif v==14 then
if#s>0 then s=s:sub(1,-2)end elseif u and u>=32 and u<127 then s=s..string.char(u)end end end;local t=g.login("root",s,{setCurrent=true})
if t then i=true;break end
if r<3 then
ag.set(2,5,"Wrong. ".. (3-r).." left.",c.error,c.bg)af.pullSignal(1.5)ag.fill(2,5,h-3,1," ",c.fg,c.bg)end end;if not i then ag.set(2,5,"Locked. Rebooting...",c.error,c.bg)
af.pullSignal(3)ah.reboot()return end
local e,j=ag.getSize()local a=ag.getTheme()local f={}local k=0;local l=3;local m=j-l-1
local function o()ag.clear(a.bg)
ag.set(2,1,"TOS EMERGENCY SHELL",a.error,a.bg)
ag.set(2,2,"Main shell could not load.",a.warning,a.bg)ag.set(2,3,"'help' for list.",a.dim,a.bg)
local r=#f-m-k+1;if r<1 then r=1 end
for s=1,m do local t=r+s-1;local u=l+s
if t>=1 and t<=#f then local v=f[t]
ag.fill(1,u,e,1," ",a.fg,a.bg)
ag.set(1,u,v[1]:sub(1,e),v[2]or a.dim,a.bg)else ag.fill(1,u,e,1," ",a.fg,a.bg)end end end
local function b(r,s)f[#f+1]={tostring(r),s or a.dim}k=0;o()end
local function p()local s=j;ag.fill(1,s,e,1," ",a.fg,a.bg)
ag.set(1,s,"> ",a.prompt,a.bg)local r=""
while true do ag.fill(3,s,e-3,1," ",a.fg,a.bg)
ag.set(3,s,r,a.fg,a.bg)ag.set(3+#r,s,"_",a.prompt,a.bg)
local v,w,t,u=af.pullSignal(0.5)if v==am then
if u==28 then return r elseif u==14 then if#r>0 then r=r:sub(1,-2)end elseif
t and t>=32 and t<127 then r=r..string.char(t)end end end end;local d=_G._TOS and _G._TOS.securefs;local n=
g.kernelSession and g.kernelSession()or nil
while true do local t=p()local r={}for u in
t:gmatch("%S+")do r[#r+1]=u end
local s=r[1]and r[1]:lower()or""
if s=="help"then b("Emergency commands:",a.title)
b("  ls [path]   - List files")b("  cat <file>  - Show file")
b("  mem         - Memory info")b("  df          - Disks and free space")
b("  log [N]     - Last N kernel log lines")b("  verify      - Check system files")
b("  srm [status|scan|repair [--restore]]")b("              - System Repair & Maintenance")
b("  reboot      - Reboot system")b("  shutdown    - Shut down")elseif s=="df"then local u;pcall(function()
u=af.getBootAddress()end)local v=false
for w in
ak.list(au)do v=true
local function x(B)local C,D=pcall(ak.invoke,w,B)if C then return D end end;local y,z=x("spaceTotal"),x("spaceUsed")local A=x("getLabel")
b(string.format("  %s %-12s %8s used of %8s%s%s",w:sub(1,8),tostring(
A or""):gsub("%c","?"):sub(1,12),
z and(math.floor(z/1024).."K")or"?",
y and(math.floor(y/1024).."K")or"?",
x("isReadOnly")and"  read-only"or"",w==u and"  (boot)"or""))end
if not v then b("No filesystems found.",a.error)end elseif s=="log"then
local v=math.max(1,math.min(tonumber(r[2])or 20,200))
local w,u=pcall(function()return ab.recent(v)end)
if w and type(u)=="table"and#u>0 then for y,x in ipairs(u)do
b(string.format("[%7.1f][%s] %s",
tonumber(x.time)or 0,tostring(x.source or"?"),tostring(x.msg or"")))end else
local y,x=pcall(ae.readFile,"/var/log/kernel.log")
if y and type(x)==an and x~=""then local z={}
for A in x:gmatch("[^\n]+")do
z[#z+1]=A;if#z>v then table.remove(z,1)end end;for B,A in ipairs(z)do b(A)end else
b("No log available (the ring and /var/log/kernel.log are both unreadable).",a.error)end end elseif s=="srm"then local u=(r[2]or"status"):lower()
local w,v=pcall(require,aR)
if not w or type(v)~="table"then
b("srm will not load: "..tostring(v),a.error)elseif u~="status"and u~="scan"and u~=aq then
b("Usage: srm [status | scan | repair [--restore]]",a.dim)else
local y,x=pcall(v[u],nil,{restore=r[3]=="--restore"})
if not y or type(x)~="table"then b("srm "..
u.." failed: "..tostring(x),a.error)else
for A,z in ipairs(
x.findings or{})do
b("  "..tostring(z.text),

(z.sev=="err"and a.error)or(z.sev=="warn"and a.warning)or(
z.sev=="ok"and a.success)or a.dim)end end end elseif s=="ls"then local v=r[2]or"/"local u;if d and d.list then u=d.list(v,n)else
local w,x=pcall(ae.list,v)if w then u=x end end
if u then if type(u)=="table"then for x,w in
ipairs(u)do b("  "..w)end elseif type(u)==ap then
for w in u do b("  "..w)end end else
b("Cannot list: "..v,a.error)end elseif s=="cat"then
if r[2]then local u;if d and d.readFile then u=d.readFile(r[2],n)else
u=ae.readFile(r[2])end
if u then
for v in u:gmatch("[^\n]*")do b(v)end else b("Cannot read: "..r[2],a.error)end end elseif s=="mem"then
b(string.format("Free: %dKB / Total: %dKB",math.floor(af.freeMemory()/1024),math.floor(
af.totalMemory()/1024)))elseif s=="verify"then ah.verifySystem(b)elseif s=="reboot"then ah.reboot()return elseif
s=="shutdown"then ah.shutdown()return elseif s~=""then b("Unknown: "..s,a.warning)end end end
function ah.verifySystem(a)a=a or function()end
local m=ag and ag.c("success")or 0xFFFFFF;local g=ag and ag.c("warning")or 0xFFFFFF;local e=ag and
ag.c("error")or 0xFFFFFF
local h=ag and ag.c("dim")or 0xFFFFFF;local n
do local r,q=pcall(require,"system_manifest")
if
r and type(q)=="table"then n=q else
n={{path="/init.lua",critical=true},{path="/tos/kernel/init.lua",critical=true},{path="/tos/shell/init.lua",critical=true}}
a("  WARN: system_manifest.lua not found, using minimal verify list",g)end end;local c,f,b=0,0,0;local i=0;local j=nil
do local q,r=pcall(require,av)if q then j=r end end;local k=0
local function p(q)local r=ae.open(q,"r")
if not r then return nil,nil,"unreadable"end;local t,u={},0
local w,x=pcall(function()while true do local A=r:read(4096)if A==nil then break end
if#A>0 then u=u+1;t[u]=A end end end)pcall(r.close,r)if not w then return nil,x,aD end;local s=0
local y,v,z=pcall(load,function()s=s+1
local A=t[s]t[s]=nil;return A end,"="..q,"t")if not y then return nil,v,aD end;return v,z,nil end;local l=0;local o=function()return false end
if ae.exists("/etc/stripped.cfg")then
local r,q=pcall(require,"kernel.strip")
if r and type(q)=="table"and q.isStripped then o=function(s)return
(q.isStripped(s))end end end
for r,q in ipairs(n)do
if ae.exists(q.path)then
do
if q.hash and j and j.hash then
if type(q.hash)~=an or
#q.hash~=64 or q.hash:find("[^%x]")then
a(aA..
q.path.." (malformed hash in manifest)",g)b=b+1
if type(collectgarbage)==ap then pcall(collectgarbage,as)end;goto continue_verify end;local s=ae.readFile(q.path)if not s then a(aA..q.path..aH,e)
b=b+1
if type(collectgarbage)==ap then pcall(collectgarbage,as)end;goto continue_verify end
local t=j.hash(s)s=nil
if not j.ctEquals(t,q.hash)then
a("  HASH "..q.path..
" (manifest="..q.hash:sub(1,12).." actual="..
t:sub(1,12)..")",e)k=k+1;b=b+1;if type(collectgarbage)==ap then
pcall(collectgarbage,as)end;goto continue_verify end;a(aG..q.path,m)c=c+1;if type(collectgarbage)==ap then
pcall(collectgarbage,as)end;goto continue_verify end
if not q.path:match("%.lua$")then local t=false
local s=ae.open(q.path,"r")if s then
t=pcall(function()repeat local u=s:read(4096)until u==nil end)pcall(s.close,s)end
if t then
a(aG..q.path,m)c=c+1 else a(aA..q.path..aH,e)b=b+1 end else local u,s,t=p(q.path)
if u then a(aG..q.path,m)c=c+1 elseif t=="unreadable"then a(aA..
q.path..aH,e)b=b+1 else local v
if t==aD then v="OOM"else v="error"if s then if s:find("memory")then
v="low RAM"else v="syntax"end end end;a(aA..q.path.." ("..v..")",g)
if
t~=aD and s then a("      "..tostring(s),h)end;b=b+1 end end end
if type(collectgarbage)==ap then pcall(collectgarbage,as)end else
if o(q.path)then
a("  STRIPPED "..q.path.." (removed on purpose: `strip list`)",h)l=l+1 else local s=q.critical and"MISS"or"GONE"
local t=q.critical and e or g
a("  "..s..
" "..q.path..
(q.critical and" (critical, not installed)"or" (not installed)"),t)f=f+1;if q.critical then i=i+1 end end end::continue_verify::
if ad and ad.yieldCooperative then pcall(ad.yieldCooperative)end end;a("",h)local d=tostring(f)
if i>0 then
d=string.format("%d missing (%d CRITICAL)",f,i)else d=string.format("%d missing",f)end
if l>0 then d=d..string.format(", %d stripped",l)end
if k>0 then
a(string.format("Result: %d OK, %s, %d damaged (incl. %d HASH MISMATCH)",c,d,b,k),e)elseif i>0 or b>0 then a(string.format(aK,c,d,b),e)elseif f>0 then
a(string.format(aK,c,d,b),g)
a("Missing files are absent, not corrupt — reinstall to restore them.",h)else a(string.format(aK,c,d,b),h)end;return f==0 and b==0 end
local function bb()local a="/tos/system_manifest.lua"
if not ae.exists(a)then return nil,"manifest missing"end;return ae.readFile(a)end
function ah.computeManifestHash()local b,c=bb()if not b then return nil,c end
local d,a=pcall(require,av)
if not d or not a or not a.hash then return nil,"crypto unavailable"end;return a.hash(b)end
function ah.anchorManifestHash()local a,e=ah.computeManifestHash()
if not a then return false,e end;local ak=require(at)local c=ak.list(aC)()
if not c then return false,aT end;local b=ak.proxy(c)
if not b.setData then return false,"EEPROM has no setData"end;local f=b.getData()or""local g=f:match(aL)or""
local d=g.."\nTOS1:"..a;if#d>256 then return false,"EEPROM data field too small"end
b.setData(d)return true,a end
function ah.clearManifestAnchor()local ak=require(at)local b=ak.list(aC,true)()if not b then return false,
aT end;local a=ak.proxy(b)
if not
(a.getData and a.setData)then return false,"EEPROM has no data field"end;local c=a.getData()or""
a.setData(c:match(aL)or"")return true end
function ah.verifyManifestHash()local ak=require(at)local d=ak.list(aC)()
if not d then return false,aT end;local e=ak.proxy(d)
if not e.getData then return false,"EEPROM has no getData"end;local f=e.getData()or""
local a=f:match("\nTOS1:(%x+)")or f:match("^TOS1:(%x+)")
if not a then return false,"no anchored hash (run `verify anchor` as admin)"end;a=a:sub(1,64)if#a~=64 or a:find("[^%x]")then
return false,"anchored value malformed"end
local b,g=ah.computeManifestHash()if not b then return false,g end;local h,c=pcall(require,av)
if not h or not c or not
c.ctEquals then return false,"crypto unavailable"end;if c.ctEquals(b,a)then return true end;return false,
"manifest hash mismatch (live="..b:sub(1,12).." anchored="..
a:sub(1,12)..")"end
function ah.manifestAnchorWarning()local b,c,a=pcall(ah.verifyManifestHash)if not b or c then
return nil end;a=tostring(a)if a:find("mismatch",1,true)or
a:find("malformed",1,true)then return a end;return nil end;function ah.getLog()return ab end;function ah.getHAL()return aj end
function ah.getEvent()return ai end;function ah.getProc()return ad end
function ah.getFS()return _G._TOS.securefs or ae end;function ah.getDisplay()return ag end;function ah.getDisplayIdx()return nil end;function ah.getUsers()return
_G._TOS.users end
function ah.getSecureFS()return _G._TOS.securefs end;function ah.getConfig()return _G._TOS.config end;function ah.getPower()
return _G._TOS.power end;function ah.getSwap()return _G._TOS.swap end;function ah.getJBOD()return
_G._TOS.jbod end
function ah.getNet()return _G._TOS.net end
function ah.getCompress()if _G._TOS.compress then return _G._TOS.compress end
local b,a=pcall(require,aM)
if b and a then pcall(a.init,{})_G._TOS.compress=a;return a end;return nil end
function ah.uptime()return af.uptime()-_G._TOS.bootTime end;local aF=false
function ah.shutdown(a)if a then aF=true end;a=aF;al=false;aW=true
if ab then ab.info(ac,a and"Rebooting..."or
"Shutting down...")end
local b=package and package.loaded and package.loaded[aN]
if type(b)=="table"and b.shutdown then pcall(b.shutdown)end
if _G._TOS.rc then pcall(_G._TOS.rc.stopAll)end;if ad then
for d,c in ipairs(ad.list())do pcall(ad.kill,c.pid,{kernel=true})end end;if _G._TOS.net then
pcall(_G._TOS.net.shutdown)end;pcall(ab.flush)
pcall(ab.detachFile)
if ag then
pcall(function()local c=ag.getTheme()ag.clear(c.bg)
ag.set(2,2,a and"Rebooting TOS..."or
"TOS shut down.",c.success,c.bg)ag.set(2,3,"Goodbye!",c.dim,c.bg)end)end
if _G._TOS.audio then pcall(_G._TOS.audio.shutdown)end
pcall(function()local c=_G._TOS.fs;if c and c.writeFile then
c.writeFile("/var/run/pwrstate","C\n"..
tostring(_G._TOS.bootCount or 0)..
"\n"..tostring((os.time and os.time())or 0))end end)
pcall(function()_G._TOS.fs.sayGoodbye()end)af.pullSignal(0.5)af.shutdown(a or false)end;function ah.reboot()ah.shutdown(true)end;function ah.version()return _G._TOS.version,
_G._TOS.codename end
function ah.headlessMain()al=true;_G._TOS.bootSession=
nil;_G._TOS.bootCompleted=true
ab.info(ac,"Entering headless service loop")
if not _G._TOS.net then
ab.warn(ac,"WARNING: headless server has no network!")
ab.warn(ac,"Install a modem or linked card so the server can be reached.")end
while al do
local a=ai.takeKept()or
table.pack(ai.pull(
(ad.hasQueued and ad.hasQueued())and 0 or ad.restFor(0.5)))if a[1]=="tos_shutdown"then al=false;break end
if
a[1]=="component_added"then local b=a[3]
if b==aE or b=="gpu"or b=="keyboard"then
ab.info(ac,"Display hardware detected — checking for interactive switch")local c=require(at)local d=c.list("gpu")()~=nil;local e=
c.list(aE)()~=nil
local f=c.list("keyboard")()~=nil
if d and e and f then
ab.info(ac,"Full display hardware present — switching to interactive mode")al=false;ag=require("kernel.display")
local g=c.proxy(c.list("gpu")())
if g then local j,k=g.maxResolution()local l,i=pcall(require,aw)
if
l and i and i.gpuTarget then
local h=i.getPolicy()or i.specFromConfig(_G._TOS and _G._TOS.config)i.setPolicy(h)local m,n=i.gpuTarget(g,nil,h)
if m and n then j,k=m,n end end;ag.init(g,j,k)end;ah.loginAndStartShell()return end end end;ad.tick(a.n>0 and a or nil)end;ah.shutdown()end;return ah