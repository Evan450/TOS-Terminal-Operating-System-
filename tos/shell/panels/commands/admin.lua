
local I,J,K,L,C,E,M,N,F,O,P,Q,G,R,S,H,T,U,V,A,B=" %-16s %s","/home/","/var/log/kernel.log","A count is a whole number, 1 or more, not '","Aborted.","Cancel","Cannot read: ","Mount failed","No user system","Not running","admins","computer","danger","filesystem","kernel.proctree","number","repair","setTier unavailable","shell.panels.tabs","status","string"local D=require(Q)local z=require("component")
local y=require("shell.panels.helpers")
return
function(b,a,c)local h,aa,j,e,q,f=a.K,a.E,a.P,a.F,a.D,a.U;local ab,l=a.SC,a.NM;local d=a.T;local ac=a.tier;local k=c.rp
local r=c.openViewTab;local X=c.openEditTab;local Y=c.refreshBrowser;local ad=c.canRead;local ae=c.canWrite
local af=c.canAccess;local m=c.rootOnly;local g=c.adminOnly;local s=c.makeProgramEnv;local n=y.fmtSz;local ag=function(ah)return
y.expandBuf(a,ah)end;local i=c.promptInput
local o=c.confirm;local p=c.confirmTyped
b.kill=function(ai,ah)if not g(ah)then return end;local ak=ai[1]=="-t"local aj=tonumber(ai[
ak and 2 or 1])if
not ai[ak and 2 or 1]then
ah("Usage: kill [-t] <pid>    -t: and what it started",d.dim)return end
if aj and ak then
local am=package.loaded[S]local an,ao=pcall(require,S)if not an then
ah("-t is not on this system, or there is no memory for it. 'ps' has the PIDs.",d.error)return end
local ap,al=ao.killBranch(aj)if not am then package.loaded[S]=nil end
if ap then
ah("Killed PID "..aj..
(al>1 and" and "..
(al-1).." under it"or""),d.highlight)else ah(tostring(al),d.error)end elseif aj then local al,am=j.kill(aj)
if al then
ah("Killed PID "..aj,d.highlight)else ah(tostring(am),d.error)end else ah("Invalid PID",d.error)end end
b.fg=function(ai,ah)if not g(ah)then return end;if not ai[1]then
ah("Usage: fg <pid>",d.dim)return end;local aj=tonumber(ai[1])
local ak=aj and j.get(aj)
if not ak then ah("No such process",d.error)return end;if not ak.display then
ah("It has no screen to switch to.",d.error)return end
local am,an=j.setForeground(aj,a.displayIdx)if not am then
ah(tostring(an or"Cannot foreground that process"),d.error)return end
local al=j.current and j.current()if al and al.pid==aj then
ah("PID "..aj.." is this shell.",d.dim)return end;a.suspendIdleDraw=true;if
q and q.invalidate then pcall(q.invalidate)end
j.signalKernel(aj,"tos_focus")end
b.verify=function(ai,ah)if not g(ah)then return end;local aj=ai and ai[1]and
tostring(ai[1]):lower()
if aj=="anchor"then local am=false
for ap=2,#ai do
local aq=tostring(ai[ap]):lower()if aq=="--clear"or aq=="clear"then am=true end end
if am then if not h.clearManifestAnchor then
ah("This TOS build cannot clear the anchor.",d.error)return end
local ap,aq=h.clearManifestAnchor()
if ap then
ah("Manifest anchor cleared. `doctor` will report it un-anchored.",d.highlight)else
ah("Could not clear the anchor: "..tostring(aq),d.error)end;return end;if not h.anchorManifestHash then
ah("This TOS build has no manifest anchoring.",d.error)return end
ah("Anchoring records THIS system's manifest hash in the EEPROM.",d.dim)
ah("Only do it on a system you trust (fresh install, or verified).",d.dim)local ao,an=h.anchorManifestHash()
if ao then
ah("Anchored: "..
tostring(an):sub(1,32).."...",d.highlight)
ah("Your boot address was preserved; changing the boot device clears it.",d.dim)else
ah("Anchor failed: "..tostring(an),d.error)end;return end
ah("=== File integrity (every system file vs the manifest) ===",d.title)
ah("Checking presence, syntax, and declared hashes...",d.dim)ah("")
local ak,al=pcall(h.verifySystem,function(am,an)ah(am,an)end)
if not ak then ah("verify: "..tostring(al),d.error)end;ah("")
ah("This checks FILES. For runtime health (memory/power/services), run 'doctor'.",d.dim)
ah("It compares against the MANIFEST. To catch a file that changed since you",d.dim)
ah("knew the system was good — and to put it back — use 'srm scan' / 'srm repair'.",d.dim)end
b.backup=function(ai,ah)if not g(ah)then return end
local aj=_G._TOS and _G._TOS.backup;if not aj or not aj.snapshot then
ah("backup module unavailable",d.error)return end;local ak=ai[1]
local al=y.sessionOf(a)
local function am(ao,ap)if type(ao)~="table"or#ao==0 then return end
ah(string.format("%d file(s) %s:",
#ao,ap),d.warning)for aq=1,math.min(#ao,10)do
ah("  "..tostring(ao[aq].rel).."  ("..
tostring(ao[aq].why)..")",d.warning)end;if#ao>10 then
ah(string.format("  ... and %d more (see 'log')",
#ao-10),d.warning)end end
local function an(ao)return
string.format("%d file(s), %d director%s",ao.files or 0,ao.dirs or 0,(ao.dirs==1)and"y"or"ies")end
if ak=="snapshot"or ak=="create"then if not ai[2]or not ai[3]then
ah("Usage: backup snapshot <src> <dest.bak>",d.dim)return end
if ai[4]then
ah("One folder goes into one backup file. Nothing was written.",d.error)
ah("Usage: backup snapshot <src> <dest.bak>   (quote a name with a space in it)",d.dim)return end;local ap=k(ai[3])
if e.exists(ap)and not e.isDirectory(ap)then
local ar=e.open(ap,"r")local as=ar and ar:read(6)if ar then ar:close()end
if as~="TOSBAK"then
ah(
"Not written: "..ai[3]..
" is there already, and it is not a backup. ".."Give the backup another name.",d.error)return end end;local aq,ao=aj.snapshot(k(ai[2]),ap,{session=al})
if aq then
local ar=
type(ao.skipped)=="table"and#ao.skipped>0
ah(string.format("Snapshot %s: %s, %d bytes -> %s",ar and"INCOMPLETE"or"OK",an(ao),ao.bytes,ai[3]),
ar and d.warning or d.highlight)am(ao.skipped,"NOT in the backup")
ah("  metaHash: "..
ao.hash:sub(1,16).."...",d.dim)else
ah("Snapshot failed: "..tostring(ao),d.error)end elseif ak=="inspect"then if not ai[2]then
ah("Usage: backup inspect <file.bak>",d.dim)return end
local ao,ap=aj.inspect(k(ai[2]),{session=al})if not ao then
ah("Inspect failed: "..tostring(ap),d.error)return end
ah(string.format(" magic:    %s",ao.magic),d.fg)
ah(string.format(" created:  %s",ao.created>978307200 and
os.date("%Y-%m-%d %H:%M:%S UTC",ao.created)or tostring(ao.created)),d.fg)
ah(string.format(" entries:  %d",ao.entries),d.fg)
ah(string.format(" root:     %s",ao.root),d.fg)
ah(string.format(" metaHash: %s...",ao.metaHash:sub(1,24)),d.fg)
ah(string.format(" size:     %d bytes",ao.size),d.fg)elseif ak=="restore"then if not ai[2]then
ah("Usage: backup restore <file.bak> [destRoot] [--force]",d.dim)return end;local ap,aq=nil,false;for as=3,#ai do
if ai[as]==
"--force"or ai[as]=="-f"then aq=true else ap=ai[as]end end
local ar,ao=aj.restore(k(ai[2]),{session=al,destRoot=ap and k(ap),force=aq})
if ar then
local as=(ao.restored or 0)< (ao.files or 0)
ah(string.format("Restore %s: %d of %s -> %s",as and"INCOMPLETE"or"OK",ao.restored or 0,an(ao),ao.destRoot),
as and d.warning or d.highlight)am(ao.skipped,"NOT restored")Y()else
ah("Restore failed: "..tostring(ao),d.error)end else
ah("Usage: backup [snapshot|inspect|restore] ...",d.dim)ah("  backup snapshot <src> <dest.bak>",d.dim)
ah("  backup inspect  <file.bak>",d.dim)
ah("  backup restore  <file.bak> [destRoot] [--force]",d.dim)end end
b.kiosk=function(ai,ah)if not g(ah)then return end
local ak,aj=y.requireRoomy(a,"shell.kiosk","admin")if not ak or not aj then
ah(y.loadFailure("kiosk",aj),d.error)return end
ah("Kiosk = the LOCKED, guest-facing menu (allow-list + read-only).",d.title)
ah("To test: 'useradd kiosk' if there is no such account, then log in as it.",d.dim)ah("Config: /etc/kiosk.cfg",d.dim)ah("",d.fg)
ah("Looking for the OPERATOR menu? Run 'desktop': the same kind of",d.highlight)
ah("clickable menu, but it runs real commands at YOUR tier (no allow-list).",d.dim)end
b.doctor=function(ai,ah)local am,ak=y.requireRoomy(a,"kernel.diag","admin")if not am or
not ak then
ah(y.loadFailure("doctor",ak),d.error)return end
local an={ok=d.highlight or d.fg,info=d.dim or d.fg,warn=d.warning or
d.fg,err=d.error or d.fg}local al=ai[1]and ai[1]:lower()
if al then
local ar,aq=ak.sections(),false;for at,as in ipairs(ar)do aq=aq or as==al end;if not aq then
ah("No section '"..ai[1]..
"'. There are: "..table.concat(ar,", "),d.error)return end end
ah("=== TOS doctor \226\128\148 runtime health ===",d.title)
local aj=ak.run(function(aq,ar)ah(aq,an[ar]or d.fg)end,{only=al})ah("",d.dim)
local ao=string.format("Summary: %d ok, %d info, %d warn, %d err",aj.ok,aj.info,aj.warn,aj.err)local ap=aj.err>0 and d.error or aj.warn>0 and d.warning or
d.highlight
ah(ao,ap)
ah("This checks RUNTIME health. For a full file-integrity check, run 'verify'.",d.dim)
ah("'srm' runs both, plus the known-good baseline check.",d.dim)end;b.diag=b.doctor
b.srm=function(ai,ah)
local aq,ak=y.requireRoomy(a,"kernel.srm","admin")if not aq or not ak then
ah(y.loadFailure("srm",ak),d.error)return end
local an={ok=d.highlight or d.fg,info=d.dim or d.fg,warn=d.warning or
d.fg,err=d.error or d.fg}local function am(ar)
for at,as in ipairs(ar.findings)do ah(as.text,an[as.sev]or d.fg)end;return ar end
local function ao(ar)local as=ar.counts
ah("",d.dim)
ah(string.format("%d ok, %d info, %d warn, %d err%s",as.ok,as.info,as.warn,as.err,(ar.fixed or 0)>0 and(
"  |  "..ar.fixed.." fixed")or""),
an[ak.worst(ar)]or d.fg)end;local al,aj,ap=ak.parseArgs(ai)if aj.source==true then
ah("--source needs a mount point, e.g. --source /mnt/floppy",d.error)return end
if al==A then
ah("=== SRM \226\128\148 System Repair & Maintenance ===",d.title)ao(am(ak.status()))ah("",d.dim)
ah("scan = compare files to the baseline   health = runtime   verify = manifest",d.dim)
ah("repair = fix what is safe             baseline = record a known-good system",d.dim)elseif al=="health"then return b.doctor(ap,ah)elseif al=="verify"then return b.verify(ap,ah)elseif al==
"scan"then
ah("=== SRM scan \226\128\148 files vs the known-good baseline ===",d.title)
ah("Hashing every baselined file; this takes a moment.",d.dim)ao(am(ak.scan()))elseif al=="baseline"then if not g(ah)then return end
ah("Recording what THIS system looks like right now as the known-good",d.title)
ah("baseline. Only do that on a system you trust — a fresh install, or",d.dim)
ah("one that just passed 'srm verify'. Anything already wrong becomes",d.dim)ah("the new definition of correct.",d.dim)
ah("",d.dim)local as=aj.full and true or false
local at,ar=ak.baseline(nil,{content=as})if not at then
ah("Baseline failed: "..tostring(ar),d.error)return end
ah(string.format("Baseline captured from %s: %d file(s) hashed.",tostring(ar.source),ar.hashed),d.highlight)
if as then
ah(string.format("  %d copy(ies) stored, %.1f KB of disk.",ar.stored,ar.bytes/1024),d.fg)
ah("  Local repair is now possible: 'srm repair --restore'.",d.fg)else
ah("  Hashes only — drift is detectable, but repair will need",d.fg)
ah("  '--source <mount>' (e.g. the install floppy). Use --full to",d.dim)
ah("  store verified copies locally instead.",d.dim)end
if ar.skipped>0 then
ah(string.format("  %d file(s) skipped (over the %d KB store cap or unreadable).",ar.skipped,ak.MAX_STORE_BYTES/1024),d.warning)end;if ar.pruned>0 then
ah(string.format("  %d stale copy(ies) from the previous baseline removed.",ar.pruned),d.fg)end;for av,au in
ipairs(ar.missing)do
ah("  MISSING at capture time: "..au,d.warning)end elseif al=="restore"then
if not g(ah)then return end;ah("=== SRM restore ===",d.title)
ao(am(ak.restore(nil,{source=
type(aj.source)==B and aj.source or nil,unverified=aj.unverified and true or false,paths=
#ap>0 and ap or nil})))elseif al==T and aj.online then if not g(ah)then return end
if aj.apply and not m(ah)then return end;if aj.ref==true then
ah("--ref needs a value, e.g. --ref=build-2603a5b or --ref=main",d.error)return end
local at,as=pcall(require,"kernel.netrepair")if not at or not as then
ah("online repair unavailable: "..tostring(as),d.error)return end
ah("=== SRM repair --online ===",d.title)
local ar=as.run(nil,{apply=aj.apply and true or false,unanchored=aj.unanchored and true or false,ref=
type(aj.ref)==B and aj.ref or nil})
for av,au in ipairs(ar.lines)do ah(au.text,an[au.sev]or d.fg)end;if aj.apply then ah("",d.dim)
ah(string.format("%d repaired, %d rejected.",ar.fixed,ar.rejected),
ar.ok and an.ok or an.warn)end elseif al==T then if
not g(ah)then return end;ah("=== SRM repair ===",d.title)
if
not aj.restore then
ah("Fixing what is mechanically safe (interrupted writes, stale state,",d.dim)
ah("oversized logs). Add --restore to also put back system files that",d.dim)
ah("are missing or have changed since the baseline.",d.dim)end;ah("",d.dim)
ao(am(ak.repair(nil,{restore=aj.restore and true or false,source=type(aj.source)==
B and aj.source or nil,unverified=aj.unverified and true or
false})))ah("",d.dim)
ah("Some fixes only apply at boot: 'bootsettings repair on' runs this",d.dim)
ah("pass before anything reads the files it repairs.",d.dim)elseif al=="full"then local ar,as=b.doctor,b.verify
ah("=== SRM full report ===",d.title)ah("",d.dim)ah("-- status --",d.title)
am(ak.status())ah("",d.dim)ah("-- health --",d.title)ar({},ah)
ah("",d.dim)ah("-- integrity --",d.title)as({},ah)ah("",d.dim)
ah("-- baseline --",d.title)ao(am(ak.scan()))else
ah("Usage: srm [status|scan|health|verify|repair|baseline|restore|full]",d.title)
ah("  srm                      what SRM knows right now (instant)",d.dim)
ah("  srm scan                 compare files to the known-good baseline",d.dim)
ah("  srm health               runtime health  (same as 'doctor')",d.dim)
ah("  srm verify               files vs the manifest  (same as 'verify')",d.dim)
ah("  srm full                 all of the above, in one report",d.dim)
ah("  srm baseline [--full]    record a known-good system (--full stores copies)",d.dim)
ah("  srm repair [--restore]   fix what is safe; --restore puts files back",d.dim)
ah("  srm repair --online [--apply] [--unanchored] [--ref=<tag>]",d.dim)
ah("                           put back broken system files from the published release",d.dim)
ah("  srm restore [--source <mount>] [--unverified] [path...]",d.dim)ah("",d.dim)
ah("SRM has two halves. The EEPROM one runs at POST and catches the",d.dim)
ah("faults that stop a boot; this one catches everything the EEPROM has",d.dim)
ah("no room for. 'srm status' reports what the EEPROM half saw.",d.dim)end end
b.bootsettings=function(ai,ah)if not g(ah)then return end
local ap,an=pcall(require,"kernel.bootcfg")
if not ap or not an then ah("bootcfg unavailable",d.error)return end;local ao=_G._TOS and _G._TOS.fs;if not ao then
ah("fs unavailable",d.error)return end;local ak=an.load(ao)
local am=(ai[1]or""):lower()
if am==""or am=="show"then
ah("=== Boot Settings (/etc/boot.cfg) ===",d.title)
ah("  profile    : "..ak.profile..
(ak.profile=="safe"and"   (SAFE MODE)"or"   (what loads)"),d.fg)
ah("  verbosity  : ".. (ak.verbosity or"auto").."   (what it says)",d.fg)
local as=
ak.ui=="cli"and"cli"or ak.ui=="split"and"panels (split)"or ak.ui=="home"and"panels"or
(
"auto (panels from "..an.PANELS_MIN_KB.." KB, else cli)")
ah("  interface  : "..as.."   (all seats)",d.fg)
ah("  repair     : "..
(ak.repair and"RUN on next boot"or"off"),d.fg)
ah("  showConfig : ".. (ak.showConfig and"on"or"off"),d.fg)
ah("  cpuTier    : "..
(ak.cpuTier and("Tier "..ak.cpuTier)or"auto"),d.fg)
ah("  dataTier   : "..
(ak.dataTier and("Tier "..ak.dataTier)or"auto"),d.fg)
ah("  ramGate    : "..
(ak.ramGate==nil and"auto (measure)"or
(
ak.ramGate and"always load the extras"or"never load the extras")),d.fg)local ar=false
for av,au in ipairs(an.FEATURES)do
local aw=ak.advanced and ak.advanced[au]if aw~=nil then
ah("    +"..au.." : ".. (aw and"on"or"off"),d.dim)ar=true end end
if not ar then ah("    (no advanced overrides)",d.dim)end
ah("Profiles: "..
table.concat(an.PROFILE_ORDER or{"minimal","normal","full","diagnostic"}," | "),d.dim)
ah("Verbosity: silent | splash | text | verbose | auto",d.dim)
ah("Set: bootsettings <profile|verbosity|ui|repair|showconfig|cputier|datatier|ramgate|"..table.concat(an.FEATURES,"/")..
"> <value>",d.dim)
ah("DEL during boot opens the full visual editor; S = Safe Mode once.",d.dim)local at,aq=pcall(require,"kernel.sysinfo")
if at and aq then ah("",d.dim)
for av,au in
ipairs(aq.rows(aq.gather(
nil,{cpuTier=ak.cpuTier,dataTier=ak.dataTier})))do if au.role=="section"then ah(au.value..":",d.title)else
ah("  "..
(
au.label~=""and(au.label..": ")or"")..au.value,d.dim)end end end;return end;local aj=(ai[2]or""):lower()local al=false
if am=="profile"then
if
an.PROFILES[aj]then ak.profile=aj;al=true else
ah("profiles: "..table.concat(an.PROFILE_ORDER or
{"minimal","normal","full","diagnostic"}," "),d.error)return end elseif am=="verbosity"then
if aj=="auto"then ak.verbosity=nil;al=true else local aq=false;for as,ar in
ipairs(an.VERBOSITY)do if ar==aj then aq=true end end;if aq then ak.verbosity=aj
al=true else
ah("verbosity: silent splash text verbose (or auto)",d.error)return end end elseif am=="show"or am=="showconfig"then
if
aj=="on"or aj=="true"or aj=="1"then ak.showConfig=true;al=true elseif
aj=="off"or aj=="false"or aj=="0"then ak.showConfig=false;al=true else
ah("showconfig: on | off   (the boot screen, with its DEL, S and R keys)",d.error)return end elseif am=="cputier"or am=="cpu"then
if aj=="auto"then ak.cpuTier=nil;al=true elseif
aj=="1"or aj=="2"or aj=="3"then ak.cpuTier=tonumber(aj)al=true else
ah("cputier: auto | 1 | 2 | 3",d.error)return end elseif am=="datatier"or am=="data"then
if aj=="auto"then ak.dataTier=nil;al=true elseif aj=="1"or
aj=="2"or aj=="3"then ak.dataTier=tonumber(aj)al=true else
ah("datatier: auto | 1 | 2 | 3",d.error)return end elseif am=="ui"or am=="interface"then
if
aj=="panels"or aj=="tui"or aj=="home"then ak.ui="home"al=true elseif aj=="cli"or aj=="split"then ak.ui=aj;al=true elseif aj=="auto"then ak.ui=
nil;al=true else
ah("ui: auto (by memory) | panels | split | cli",d.error)return end elseif am==T then
if aj=="on"or aj=="once"or aj=="1"then ak.repair=true;al=true elseif aj==
"off"or aj=="0"then ak.repair=false;al=true else
ah("repair: on (runs once next boot, then clears) | off",d.error)return end elseif am=="ramgate"or am=="ram"then
if aj=="auto"then ak.ramGate=nil;al=true elseif aj=="always"or aj==
"plenty"or aj=="on"then ak.ramGate=true;al=true elseif
aj=="never"or aj=="tight"or aj=="off"then ak.ramGate=false;al=true else
ah("ramgate: auto (measure free RAM) | always | never  (load the optional extras)",d.error)return end elseif am=="reset"then ak=an._normalize({})al=true else local aq;for as,ar in ipairs(an.FEATURES)do if
ar:lower()==am then aq=ar end end
if aq then ak.advanced=
ak.advanced or{}
if aj=="auto"then ak.advanced[aq]=nil elseif aj=="on"then
ak.advanced[aq]=true elseif aj=="off"then ak.advanced[aq]=false else
ah(am..": auto | on | off",d.error)return end;al=true else
ah("Unknown setting: "..am.." (try: bootsettings show)",d.error)return end end
if al then local aq,ar=an.save(ao,ak)if aq then
ah("Saved. Applies on next boot (reboot to apply now).",d.highlight)else
ah("Save failed: "..tostring(ar),d.error)end end end
local function v()local aj,ah=pcall(require,"kernel.bootcfg")
local ai=_G._TOS and _G._TOS.fs;if aj and ah and ai then return ah,ai end end
local function w(ai,ah)local aj=h.getSwap and h.getSwap()
if ai=="now"then
local aq,ap=pcall(require,V)if not aq or not ap.sweepCold then
ah("tab paging unavailable",d.error)return end;if not aj then
ah("Swap not available",d.error)return end;local ar=ap.sweepCold(a,true)
local as,at=ap.pagedStats(a)
ah(string.format("Paged out %d view tab(s) now.",ar),d.highlight)
ah(string.format("%d tab(s) on disk, %d lines held there.",as,at),d.dim)
ah("They page back transparently the next time you open them.",d.dim)return end
if ai==""or ai==A or ai=="keys"or ai=="clear"then if not aj then
ah("Swap not available",d.error)return end
if ai=="clear"then if not g(ah)then return end
local as,ar=pcall(require,V)
if as and ar.isPaged then for au,at in ipairs(a.tabs or{})do
if ar.isPaged(at)then local au=at.content end end end;aj.clear()ah("Swap cleared.",d.highlight)return end;local ap=aj.usage()
local aq=(ap.max and ap.max>0)and math.floor(ap.bytes*100/
ap.max)or 0;ah("=== Disk Swap (/var/swap) ===",d.title)
ah(string.format("Used:    %s / %s (%d%%)",n(ap.bytes),n(ap.max),aq),
aq>90 and d.warning or d.fg)
ah(string.format("Entries: %d",ap.count),d.dim)if ai=="keys"and aj.keys then local ar=aj.keys()
if#ar==0 then
ah("(no keys)",d.dim)else for at,as in ipairs(ar)do ah("  "..as,d.dim)end end end
do
local au,as=pcall(require,V)if au and as.pagedStats then local av,aw=as.pagedStats(a)
ah(string.format("View tabs paged: %d (%d lines)",av,aw),
av>0 and d.highlight or d.dim)end;local at,ar=25,(
h.getConfig and h.getConfig())if
ar and ar.get then
at=tonumber(ar.get("swapPressurePct"))or 25 end
ah(string.format("Cold view buffers page out below %d%% free RAM"..
"  (swapPressurePct)",at),d.dim)end
ah("Volatile: cleared on every boot. 'swap clear' wipes now.",d.dim)
ah("'swap now' pages cold tabs immediately (ignores pressure).",d.dim)
ah("Paging spends disk writes to save RAM — see 'optimize power'.",d.dim)return end;if not g(ah)then return end;local al,am=v()if not al then
ah("bootcfg/fs unavailable",d.error)return end;local ak=al.load(am)
ak.advanced=ak.advanced or{}
if ai=="auto"then ak.advanced.swap=nil elseif ai=="on"then ak.advanced.swap=true elseif
ai=="off"then ak.advanced.swap=false else
ah("swap <status|keys|now|clear|on|off|auto>",d.error)return end;local an,ao=al.save(am,ak)if an then
ah("Disk swap set "..ai..". Applies on next boot.",d.highlight)else
ah("Save failed: "..tostring(ao),d.error)end end
local function Z(ai,aj,ah)local as,ak=pcall(require,"kernel.power")
if
not as or type(ak)~="table"or not ak.PROFILES then
ah("Power control unavailable: "..tostring(ak),d.error)
ah("TOS behaves as profile 'off' — nothing is being conserved.",d.dim)return end;local ap,an=pcall(require,"kernel.screen")
local al=h.getConfig and h.getConfig()if
al and al.isTablet and not(_G._TOS and _G._TOS.power)then ak.init({config=al})end
if
ai==""or ai=="show"or ai==A then local ax=ak.profile()
ah("=== Power ===",d.title)local ay,au,av=pcall(ak.energy)
if
ay and type(au)==H and type(av)==H and av>0 then
local aD=math.floor(au*100/av+0.5)
ah(string.format("  Stored     %d / %d  (%d%%)",math.floor(au),math.floor(av),aD),
aD<25 and d.warning or d.fg)local aB=a._pwrSample
local aC=aB and aB.t and(h.uptime()-aB.t)or 0
if aC>=1 then local aE=(aB.e-au)/aC
if aE>0.05 then
ah(string.format("  Draw       %.1f/s over the last %ds",aE,math.floor(aC)),d.fg)if au>0 then
ah(string.format("             ~%d s of buffer left at that rate",math.floor(au/aE)),d.dim)end elseif aE<-0.05 then
ah(string.format("  Draw       charging (+%.1f/s)",
-aE),d.highlight)else
ah(string.format("  Draw       level over the last %ds — supply is keeping up",math.floor(aC)),d.fg)end else
ah("  Draw       run 'optimize power' again in a few seconds for a rate",d.dim)end;a._pwrSample={t=h.uptime(),e=au}else
ah("  Stored     (this machine reports no energy buffer)",d.dim)end;ah("",d.dim)local az,aw=ak.idleSeconds(),ak.blankSeconds()ah(
"  Profile    "..ax,d.highlight)
ah(string.format("  Idle clock every %ds",az),d.fg)
ah("    a status-bar repaint is a GPU write, which OC bills per cell",d.dim)
ah("  Screen blank "..
(aw>0 and("after "..aw.."s idle")or"never"),d.fg)
ah("    OC bills a screen per tick per NON-BLANK cell; blank costs ~0",d.dim)local aA=(ap and an.bufferMode and an.bufferMode())or
"?"
ah("  Display buffer "..aA,d.fg)
ah("    unchanged cells skip the GPU write entirely ('optimize buffer')",d.dim)ah("",d.dim)
ah("optimize power <off|balanced|save>   off = no conservation",d.dim)
ah("optimize power blank <secs|off>      screen blank timeout",d.dim)
ah("optimize power idle <secs>           idle repaint cadence",d.dim)return end
if ai=="blank"or ai=="idle"then if not g(ah)then return end
local av=
(aj=="off"or aj=="never")and 0 or tonumber(aj)local au,aw=ak.setKnob(ai,av)if not au and au~=0 then
ah(tostring(aw),d.error)return end
if ai=="blank"then
ah(au>0 and
("Screen blanks after "..au.."s idle.")or"Screen blanking off.",d.highlight)else
ah("Idle repaint every "..au.."s.",d.highlight)end
ah("Profile is now custom (a named profile resets both knobs).",d.dim)return end;if not g(ah)then return end;local ao,at=ak.applyProfile(ai)if not ao then
ah(tostring(at),d.error)
ah("Profiles: "..table.concat(ak.PROFILE_ORDER,", "),d.dim)return end
local am=ak.PROFILES[ao]
if ap and an.setBuffer then pcall(an.setBuffer,am.buffer)end
local aq,ar=false,"There is no config to save it in, so this lasts until the next reboot."if al and al.set then al.set("powerProfile",ao)
aq,ar=y.saveConfig(al)end
ah("Power profile: "..ao,d.highlight)
ah(string.format("  idle repaint %ds · screen blank %s · display buffer %s",am.idleSec,am.blankSec>0 and
(am.blankSec.."s")or"never",am.buffer),d.dim)if aq then
ah("Applies now, on every seat, and persists across reboots.",d.dim)else
ah("Applies now, on every seat. "..ar,d.warning)end end
b.swap=function(ah,ai)return w((ah[1]or""):lower(),ai)end
b.optimize=function(ai,ah)local ak=(ai[1]or""):lower()
local aj=(ai[2]or""):lower()local am,al=pcall(require,"kernel.screen")
if ak==""or ak=="show"or
ak==A then ah("=== Optimizations ===",d.title)
local ao="auto (profile)"local ap,aq=v()
if ap and aq then local at=ap.load(aq)
local au=at.advanced and at.advanced.swap;if au~=nil then ao=au and"on"or"off"end end;local an=h.getSwap and h.getSwap()local ar="inactive"
if an then
local at=an.usage()
local au=(at.max and at.max>0)and
math.floor(at.bytes*100/at.max)or 0
ar=string.format("active %s/%s (%d%%)",n(at.bytes),n(at.max),au)end
ah(string.format("  Disk swap      %-14s [%s]",ao,ar),an and d.fg or d.dim)
ah("    extends usable memory onto /var/swap (boot feature)",d.dim)local as=(am and al.bufferMode and al.bufferMode())or
"?"
ah(string.format("  Display buffer %-14s",as),d.fg)
ah("    skips GPU writes for unchanged cells (auto = memory-gated)",d.dim)
if am and al.bufferStats then local at=al.bufferStats()
if at.total>0 then
ah(string.format("    this session: %d of %d cell-draws skipped (%d%%)",at.skipped,at.total,math.floor(
at.ratio*100+0.5)),
at.ratio>0 and d.highlight or d.dim)else ah("    (no draws measured yet)",d.dim)end end
do local au,at=pcall(require,"kernel.power")
if
au and type(at)=="table"and at.profile then local av=at.blankSeconds()
ah(string.format("  Power          %-14s [idle %ds, blank %s]",at.profile(),at.idleSeconds(),
av>0 and(av.."s")or"never"),d.fg)
ah("    fewer wake-ups and a blank screen are what OC bills less for",d.dim)else ah("  Power          not loaded",d.dim)end end
do local au,at=pcall(require,"kernel.instrument")local av=au and
type(at)=="table"and at.on()
ah("  Time slices    ".. (
av and"on"or"off"),d.fg)
ah("    a program that computes gives the others a turn every 50 ms",d.dim)end;ah("",d.dim)
ah("swap [status|keys|now|clear|on|off|auto]  boot toggle needs reboot",d.dim)
ah("optimize power  <off|balanced|save>       conservation profile",d.dim)
ah("optimize buffer <on|off|auto>             display; applies immediately",d.dim)
ah("optimize slices <on|off>                  for programs started from now on",d.dim)return end;if ak=="swap"then return w(aj,ah)end;if ak=="power"then return
Z(aj,(ai[3]or""):lower(),ah)end
if
ak=="buffer"or ak=="display"then if not g(ah)then return end;if not(am and al.setBuffer)then
ah("display buffer control unavailable",d.error)return end
local an,ao=al.setBuffer(aj)
if an then
ah("Display buffer set "..aj.." (applied now).",d.highlight)else ah(tostring(ao)or"invalid",d.error)end;return end
if ak=="slices"then if not g(ah)then return end
local an=h.getConfig and h.getConfig()if aj~="on"and aj~="off"then
ah("Usage: optimize slices <on|off>",d.dim)return end;if not(an and an.set)then
ah("No writable config available.",d.error)return end
an.set("timeSlices",aj=="on")local ao,ap=y.saveConfig(an)
ah("Time slices are "..
aj.." for programs started from now on.",d.highlight)if aj=="off"then
ah("A program that computes without a pause holds every seat until it is done.",d.dim)end;if not ao then
ah(ap,d.warning)end;return end
ah("Usage: optimize [show | power <off|balanced|save> | buffer <on|off|auto>".." | slices <on|off> | swap <on|off|auto>]",d.dim)
ah("       `swap` on its own is the same as `optimize swap`.",d.dim)end
b.programs=function(ai,ah)local ak={"/bin","/usr/bin",J..a.who}
ah("Executables:",d.title)local aj=false
for am,al in ipairs(ak)do
if e.isDirectory(al)then local ao,an=pcall(e.list,al)
if ao and an then
local ap={}if type(an)=="table"then ap=an elseif type(an)=="function"then
for ar in an do ap[#ap+1]=ar end end;local aq={}for am,ar in ipairs(ap)do if
ar:match("%.lua$")then aq[#aq+1]=ar end end
if#
aq>0 then aj=true;ah(" "..al..":",d.dim)for am,ar in ipairs(aq)do
ah("   "..ar,d.file_lua or
d.file_exec or d.highlight)end end end end end;if not aj then
ah(" None yet. `help` lists the built-in commands.",d.dim)end end
b.log=function(ah,ai)if not g(ai)then return end;local aj=h.getLog()if not aj then
ai("Logger unavailable",d.error)return end
local ak=

(ah[1]==nil)or(ah[1]=="file")or(ah[1]=="f")or(ah[1]=="all")or(tonumber(ah[1])~=nil)
if ak then local ap=K
local ao=tonumber(ah[1])and ah[1]or ah[2]local am=ao and y.wholeArg(ao)if ao and not am then
ai(L..tostring(ao).."'.",d.error)return end;pcall(aj.flush)
if
not e.exists(ap)then
ai("No /var/log/kernel.log yet — showing in-memory ring.",d.dim)local as=aj.recent(am or 20)if#as==0 then
ai("(log is empty)",d.dim)return end
local at={{" in-memory log ring ("..#as.." entries)",d.title}}
for av,au in ipairs(as)do local aw=d.fg;if au.level>=3 then aw=d.error elseif au.level>=2 then aw=d.warning elseif au.level<1 then
aw=d.dim end
at[#at+1]={aj.format(au),aw}end;r(at,"log (ring)")return end;local ar=e.readFile(ap)if not ar then
ai("Cannot read "..ap,d.error)return end;local al={}for as in ar:gmatch("([^\n]*)\n?")do if as~=""then
al[#al+1]=as end end;local aq=
(am and am>0 and#al-am+1)or 1;if aq<1 then aq=1 end;local an={}
an[#an+1]={
" /var/log/kernel.log  ("..#al.." lines)",d.title}
for as=aq,#al do local at=al[as]local au=d.fg
if
at:find("%[FTL%]")or at:find("%[ERR%]")then au=d.error elseif at:find("%[WRN%]")then au=d.warning elseif at:find("%[DBG%]")then au=d.dim end;an[#an+1]={at,au}end;r(an,"kernel.log")return end
if ah[1]=="denied"then pcall(aj.flush)local ao=e.readFile(K)if not ao then
ai("No log on disk yet.",d.dim)return end;local al={}
for aq in ao:gmatch("([^\n]*)\n?")do
aq=aq:gsub("\r$","")
if
aq:find("%[sandbox%]")and aq:find("denied: ",1,true)or
aq:find("%[securefs%]")and aq:find(" denied: ",1,true)then al[#al+1]={aq,d.warning}end end;if#al==0 then
ai("Nothing has been refused since the log began.",d.dim)return end
local am=ah[2]and y.wholeArg(ah[2])if ah[2]and not am then
ai(L..tostring(ah[2]).."'.",d.error)return end;local ap=(am and am>0)and
math.max(1,#al-am+1)or 1
local an={{string.format(" refusals in /var/log/kernel.log  (%d)",
#al),d.title}}for aq=ap,#al do an[#an+1]=al[aq]end;r(an,"log denied")return end
if ah[1]=="filter"then local al,am=ah[2],ah[3]
if not al then
local ao={[0]="DEBUG","INFO","WARN","ERROR"}local an=0;for aq,ap in pairs(aj.getSourceLevels())do an=an+1
ai(string.format("  %-12s %s+",aq,ao[ap]or
tostring(ap)),d.fg)end;if an==0 then
ai("(no per-source filters; global level applies)",d.dim)end
ai("Usage: log filter <source> <debug|info|warn|error|off>",d.dim)return end
if am=="off"or am=="clear"then aj.setSourceLevel(al,nil)ai(
"Filter cleared for '"..al.."'.",d.fg)elseif am then
local an,ao=aj.setSourceLevel(al,am)
if an then
ai("Source '"..al.."' now logs at "..am:upper().."+.",d.fg)else ai(ao or"Filter update failed",d.error)end else
ai("Usage: log filter <source> <debug|info|warn|error|off>",d.dim)end;return end
if ah[1]=="clear"then pcall(aj.flush)local al=K;local am=nil
if e.exists(al)then if
e.exists(al..".1")then e.remove(al..".1")end
local ao,ap=e.rename(al,al..".1")if not ao or e.exists(al)then
am=tostring(ap or"it would not move")end end
if am then ai("Not cleared: "..am,d.error)return end;local an=y.sessionOf(a)
aj.warn("log","The log was cleared by "..
tostring(an and an.user or a.who))pcall(aj.flush)
ai("Log cleared. The old lines are in "..al..".1 until the next time.",d.highlight)return end
if ah[1]=="ring"or ah[1]=="r"or ah[1]=="tail"then local am=
ah[2]and y.wholeArg(ah[2])or 20;if ah[2]and not
y.wholeArg(ah[2])then
ai(L..tostring(ah[2]).."'.",d.error)return end;local al=aj.recent(am)if#al==0 then
ai("(no log entries in ring)",d.dim)return end
for ao,an in ipairs(al)do local ap=d.dim
if an.level>=3 then ap=d.error elseif
an.level>=2 then ap=d.warning elseif an.level>=1 then ap=d.fg end;ai(aj.format(an),ap)end
ai(#al.." ring entries (use 'log' for full on-disk history)",d.dim)return end
ai("Usage: log [N] | log denied [N] | log ring [N] | log clear | log filter ...",d.dim)
ai("  log        Open the full on-disk log (last N lines if given)",d.dim)
ai("  log ring   Quick peek at the in-memory ring",d.dim)end
b.bg=function(ah,ai)if not g(ai)then return end;if not ah[1]then
ai("Usage: bg <script.lua> [args...]",d.dim)
ai("  Runs a Lua script in a background tab.",d.dim)return end;if
y.needsTabs(a,ai,"bg")then return end;local al=k(ah[1])
local ar=y.safeModeRefusal(al)if ar then ai(ar,d.error)return end;local am=e.readFile(al)if not am then
ai(
(
not
e.exists(al)and"No such file: "or e.isDirectory(al)and"Is a folder: "or M)..ah[1],d.error)return end
local au,av=load(am,"="..ah[1],"t",s{name=ah[1]})if not au then
ai("Compile error: "..tostring(av),d.error)return end;local ap={}
for az=2,#ah do ap[#ap+1]=ah[az]end;local an=ah[1]:match("[^/]+$")or ah[1]
local aj=c.createTab("output","bg:"..an,{content={
"Background task: "..an,"PID: (starting...)",""},offset=0,pid=nil})local ay=#c.tabs;local ao=500
local function aq(...)local az={}for aC=1,select("#",...)do
az[#az+1]=tostring(select(aC,...))end;local aB=table.concat(az,"\t")aj.content[#
aj.content+1]=aB
if#aj.content>ao then
local aC=#aj.content-ao
for aD=1,ao do aj.content[aD]=aj.content[aD+aC]end;for aD=ao+1,#aj.content do aj.content[aD]=nil end;aj.offset=math.max(0,
aj.offset-aC)end;local aA=a.H-3
if aj.offset>=#aj.content-aA-2 then aj.offset=math.max(0,#
aj.content-aA)end end
local ak=j.spawn("bg:"..an,function()local az=s{name=ah[1],stdout=aq}local aA=require("shell.progenv").load(am,
"="..ah[1],az)am=nil;if aA then
local aB,aC=pcall(aA,table.unpack(ap))
y.reportProgramEnd(a,function(aD)aq(aD)end,aB,aC,"Error: ",az)end
aq("","--- Task finished ---")end,{priority=8,source="user",tsr=true})aj.pid=ak;local as=j.get and j.get(ak)if as then
as.cmd=y.lineArg(a,ah,1)end;aj.content[2]="PID: "..ak
ai("Started background task: "..an.." (PID "..ak..
")",d.highlight)local aw,at=pcall(require,"shell.panels.home")local ax=(aw and at)and
at.cycleKeyLabel(a)or"F2"
ai(
"Switch to its tab with "..ax..", or use 'kill "..ak.."' to stop.",d.dim)end
b.run=function(ai,ah)if not g(ah)then return end;if not ai[1]then
ah("Usage: run <file.lua>",d.dim)return end;local aj=k(ai[1])
local al=y.safeModeRefusal(aj)if al then ah(al,d.error)return end;local am=e.readFile(aj)if not am then
ah(
(
not
e.exists(aj)and"No such file: "or e.isDirectory(aj)and"Is a folder: "or M)..ai[1],d.error)return end;local an,ao=function(au)
ah(au,d.fg)end,nil
if a.programIO then an,ao=a.programIO(ah)end;local ap=s{name=ai[1],stdout=an,beforeRead=ao}local aq,ar=require("shell.progenv").load(am,
"="..ai[1],ap)if not aq then ah(
"Compile error: "..tostring(ar),d.error)
return end;local ak={}
for au=2,#ai do ak[#ak+1]=ai[au]end;local as,at=pcall(aq,table.unpack(ak))
y.reportProgramEnd(a,ah,as,at,"Runtime error: ",ap)end
b.edit=function(ah,ai)if not g(ai)then return end;if not ah[1]then
ai("Usage: edit <file>",d.dim)return end;if ah[2]then
ai('One file, please: put a name that has a space in it in quotes, edit "my file.txt"',d.error)return end
local aj=k(ah[1])X(aj)end
b.protect=function(ai,ah)if not m(ah)then return end
local an,aj=pcall(require,"kernel.securefs")if not an or not aj or not aj.setOperatorOverride then
ah("This build has no protected-path override.",d.error)return end
local ak=y.sessionOf(a)
if not ak then
ah("Could not identify your session, so there is nothing to arm.",d.error)
ah("This is a bug rather than a permission problem — `whoami` should",d.dim)
ah("say who you are; if it does, please report it.",d.dim)return end
local al=aj.operatorOverride and aj.operatorOverride(ak)local am=(ai[1]or""):lower()
if am==""or am==A then
ah(
"Protected-path guards are "..
(al and"STOOD DOWN for this session."or"active."),al and d.warning or d.highlight)ah("",d.dim)
ah("They stop even root from writing under /tos, /etc, /usr and",d.dim)
ah("/var through securefs — a line against a tampered admin",d.dim)
ah("session, not an ACL. You own this machine, so you can stand",d.dim)
ah("them down; nobody below root can, and it ends with this",d.dim)ah("session.",d.dim)ah("",d.dim)
ah("  protect off    stand the guards down for this session",d.dim)ah("  protect on     put them back",d.dim)return end
if am=="off"then if al then
ah("Already stood down for this session.",d.dim)return end
local ao,ap=aj.setOperatorOverride(ak,true)if not ao then ah("Refused: "..tostring(ap),d.error)
return end
ah("Protected-path guards STOOD DOWN for this session.",d.warning)
ah("You can now write and remove under /tos, /etc, /usr and /var.",d.dim)
ah("Every path allowed this way is written to the kernel log.",d.dim)
ah("Deleting the wrong thing here is how a machine stops booting —",d.dim)ah("`protect on` when you are done.",d.dim)elseif am=="on"then if not al then
ah("Guards are already active.",d.dim)return end
local ao,ap=aj.setOperatorOverride(ak,false)if not ao then ah("Refused: "..tostring(ap),d.error)
return end
ah("Protected-path guards active again.",d.highlight)else ah("Usage: protect [status|off|on]",d.dim)end end
b.reclaim=function(ai,ah)if not m(ah)then return end;local as=false;for ax,aw in ipairs(ai or{})do
if aw=="--apply"then as=true end end
local av,aj=pcall(require,"kernel.fs")
if not av or not aj then ah("Filesystem unavailable.",d.error)return end;local al=aj.readFile("/init.lua")if not al then
ah("Cannot read /init.lua — refusing to guess what this machine boots.",d.error)return end
if not
(
al:find("_TOS",1,true)or al:find("TOS Kernel",1,true)or
al:find("tos/kernel",1,true))then
ah("/init.lua is not TOS's — this machine boots OpenOS.",d.error)
ah("Those files are the operating system here, not leftovers.",d.dim)ah("Refusing.",d.dim)return end;local am={"/bin","/boot","/lib"}local an={}local ap="/init.lua.pre-tos"for ax,aw in
ipairs(am)do
if aj.exists(aw)then if aj.exists(ap)then an[#an+1]=ap end;break end end
local function at(aw,ax)
if not aj.exists(aw)then return end
if aj.isDirectory(aw)then
for az,ay in ipairs(aj.list(aw)or{})do at(aw.."/"..
(ay:gsub("/$","")),ax)end;ax.dirs[#ax.dirs+1]=aw else
ax.files[#ax.files+1]=aw;ax.bytes=ax.bytes+ (aj.size(aw)or 0)end end;local ak={files={},dirs={},bytes=0}for ax,aw in ipairs(am)do at(aw,ak)end
for ax,aw in
ipairs(an)do if aj.exists(aw)and not aj.isDirectory(aw)then ak.files[
#ak.files+1]=aw
ak.bytes=ak.bytes+ (aj.size(aw)or 0)end end;if#ak.files==0 and#ak.dirs==0 then
ah("Nothing to reclaim — no OpenOS leftovers found.",d.highlight)return end;local au=math.floor(
ak.bytes/1024+0.5)
ah(string.format("OpenOS leftovers: %d file(s) in %d director(ies), ~%d KB",
#ak.files,#ak.dirs,au),d.title)
for ax,aw in ipairs(am)do if aj.exists(aw)then ah("  "..aw,d.fg)end end
for ax,aw in ipairs(an)do if aj.exists(aw)then ah("  "..aw,d.fg)end end;ah("",d.dim)
ah("TOS installs no files into these, but it still looks in them:",d.dim)
ah("require() searches /lib, and an unknown command is tried in /bin.",d.dim)
if aj.exists(ap)then
ah("Until this runs, renaming /init.lua.pre-tos back to /init.lua",d.dim)
ah("boots OpenOS again; afterwards an OpenOS floppy is the way back.",d.dim)else
ah("An OpenOS floppy remains your recovery path — this install",d.dim)
ah("stopped being one when TOS replaced /init.lua.",d.dim)end;ah("",d.dim)
ah("Removing /bin also changes what an unknown command does: today",d.dim)
ah("it may run OpenOS's version, afterwards you get 'not a command'.",d.dim)if not as then ah("",d.dim)
ah("Dry run. Nothing was removed.",d.highlight)ah("Run it for real with:  reclaim --apply",d.dim)
return end
if o then
local aw=o(string.format(
"Permanently delete %d OpenOS file(s), ~%d KB?\n\n"..
"%s\n\nTOS keeps working; this drive stops being able to boot ".."OpenOS. Your recovery path becomes an OpenOS floppy.",
#ak.files,au,table.concat(am,"  ")),{title="Remove OpenOS leftovers",severity=G,yes="Delete",no=E})if not aw then
ah("Cancelled. Nothing was removed.",d.highlight)return end end;ah("",d.dim)ah("Removing...",d.warning)local aq,ao,ar=0,0,0;for ax,aw in
ipairs(ak.files)do local ay=aj.size(aw)or 0
if aj.remove(aw)then aq=aq+1;ar=ar+ay else ao=ao+1 end end;for ax,aw in ipairs(ak.dirs)do
pcall(aj.remove,aw)end
ah(string.format("Removed %d file(s), ~%d KB reclaimed.",aq,math.floor(ar/1024+0.5)),d.highlight)if ao>0 then
ah(ao.." file(s) could not be removed.",d.warning)end
ah("Reboot when convenient; nothing running depends on them.",d.dim)end
b.flash=function(ai,ah)if not m(ah)then return end;local an,au=nil,false
for aB,aA in ipairs(ai)do if aA=="--data"then au=true elseif
an==nil then an=aA end end
if not an then ah("Usage: flash <file> [--data]",d.dim)
ah("Flashes the given file to the system EEPROM.",d.dim)
ah("--data also writes the chip's data field, asked for and not shown,",d.dim)
ah("for a chip going into a robot or drone (rc-pilot's shared secret).",d.dim)return end;local ao=k(an)local ak=nil;for aA in z.list("eeprom")do ak=aA;break end
if not ak then
ah("No EEPROM detected. Insert EEPROM, or press Ctrl+C to abort...",d.warning)local aA=D.uptime()+60
while not ak and D.uptime()<aA do
local aB,aC,aD=c.pullSignal(1)if aB=="component_added"and aD=="eeprom"then ak=aC elseif aB=="tos_interrupt"then
ah(C,d.dim)return end end
if not ak then ah("Timed out waiting for EEPROM.",d.error)return end;ah("EEPROM detected.",d.highlight)end;local al=z.proxy(ak)local ap=al.getSize()
local aq=e.size and e.size(ao)if type(aq)==H and aq>ap then
ah(string.format("File too large: %d bytes (EEPROM max: %d)",aq,ap),d.error)return end
local aj,aw=e.readFile(ao)
if not aj then ah(M..tostring(aw),d.error)return end;if#aj>ap then
ah(string.format("File too large: %d bytes (EEPROM max: %d)",#aj,ap),d.error)return end
local ax,ay=load(aj,"=flash-verify","t",{})
if not ax then
ah("Refusing to flash: file does not parse as Lua text.",d.error)ah("  "..tostring(ay),d.dim)return end
local ar=
aj:find("getBootAddress",1,true)or aj:find("setBootAddress",1,true)or
(aj:find("component.list",1,true)and aj:find("init.lua",1,true))
if not ar then local aA
if p then
aA=p("This file does not look like a BIOS."..
"\n\n"..
"None of the markers a BIOS normally carries were found in it. "..

"Flashing it will very likely leave a machine that cannot boot, "..
"and fixing that means physically replacing the EEPROM."..
"\n\n".."If this chip is going into a robot or a drone, that is expected: "..
"put this computer's own EEPROM back before it restarts.","force",{title="Not a BIOS",severity=G,yes="Flash anyway",no=E})else
aA=
(i and i("Doesn't look like a BIOS — type 'force' to flash anyway: ",16))=="force"end
if not aA then ah("Aborted (safety check).",d.dim)return end end;local am=nil
if au then
if ar then
ah("Refusing --data: this file looks like a BIOS, and a BIOS keeps its",d.error)
ah("boot address in the data field. --data is for a chip that is going",d.dim)ah("into a robot or a drone.",d.dim)return end
if not i then ah("--data needs a screen to ask on.",d.error)return end;local aB=256
do
local aE,aD=pcall(function()return al.getDataSize()end)if aE and type(aD)==H and aD>0 then aB=aD end end;local aA=i("Data for the chip (not shown): ",aB,true)if aA==nil or
aA==""then ah(C,d.dim)return end
local aC=i("The same again, to confirm: ",aB,true)if aC~=aA then
ah("The two did not match. Nothing was written.",d.error)return end;am=aA end
local az=al.getLabel and al.getLabel()or"(no label)"local av="(unknown)"
do local aB,aA=pcall(D.getBootAddress)if aB and aA then av=aA:sub(1,8)..
"..."end end;local as=nil
do local aB,aA=pcall(require,"kernel.crypto")
if
aB and aA and aA.hash then local aD,aC=pcall(aA.hash,aj)if
aD and type(aC)==B and#aC==64 then as=aC end end end
ah(string.format("  Source : %s (%d bytes)",ao,#aj),d.dim)if as then
ah(string.format("  SHA-256: %s",as),d.dim)else
ah("  SHA-256: UNAVAILABLE - integrity cannot be verified",d.warning)end
ah(string.format("  EEPROM : %s",az),d.dim)
ah(string.format("  Boot   : %s",av),d.dim)if am then
ah(string.format("  Data   : %d bytes, as typed (not shown)",#am),d.dim)end;local at
if p then
at=p("Overwrite this machine's EEPROM with "..
tostring(ao or
"this image").."?"..
"\n\n".."The EEPROM is what starts the computer. If the image is wrong, "..
"the machine will not boot and no software fix will reach it.","flash",{title="Flash EEPROM",severity=G,yes="Flash",no=E})else at=(i and i('Type "flash" to confirm: ',16))==
"flash"end
if at then local aA,aB=pcall(al.set,aj)
if not aA then
ah("Flash failed: "..tostring(aB),d.error)else
ah("EEPROM flashed! "..#aj.." bytes written.",d.highlight)
if am then local aC,aD=pcall(al.setData,am)if aC then
ah("Data field set: "..#am.." bytes.",d.highlight)else
ah("The code was written, but the data field was NOT: "..tostring(aD),d.error)end end
if ar then ah("Reboot for changes to take effect.",d.dim)else
ah("This chip is not a BIOS: put this computer's own EEPROM back",d.dim)ah("before it restarts.",d.dim)end end else ah(C,d.dim)end end
local function x()
local ah=a.SC or(_G._TOS and _G._TOS.config)return ah and ah.get and ah.get("accountAdmins")==true or
false end
local function t(ah)if y.liveTier(a)>=3 then return true,false end
if not x()then
ah("Only root manages accounts on this machine. Root can let admins manage",d.error)
ah("ordinary accounts with: users manage admins",d.dim)return false end;if not g(ah)then return false end;return true,true end
local function _(ah)
for aj,ai in
ipairs(f and
(f.list and f.list()or f.listUsers and f.listUsers())or{})do if(ai.username or ai.user)==ah then return
tonumber(ai.tier or ai.accessLevel)end end end
local function W(ai,ah)local aj=_(ah)if aj and aj>=2 then
ai("An admin manages ordinary accounts only, and '"..ah.."' is not one.",d.error)return false end;return true end
b.users=function(ai,ah)if not g(ah)then return end;if not f then ah(F,d.error)return end
if
ai[1]=="manage"then
local ak=a.SC or(_G._TOS and _G._TOS.config)
if not ai[2]then
ah("Accounts are managed by: "..
(x()and"root, and admins for ordinary accounts"or"root only"),d.fg)
ah("Usage: users manage root|admins   (root only)",d.dim)return end;if not m(ah)then return end;if ai[2]~="root"and ai[2]~=P then
ah("Usage: users manage root|admins",d.dim)return end
if not
(ak and ak.set and ak.save)then ah("No config to change.",d.error)return end;ak.set("accountAdmins",ai[2]==P)
local al,am=y.saveConfig(ak)
ah(
ai[2]==P and"Admins may now add, remove and change ordinary accounts. Root still does the rest."or"Only root manages accounts now.",d.highlight)if not al then ah(am,d.warning)end;return end
ah(string.format(" %-12s %-8s %s","User","Tier","Status"),d.title)ah(string.rep("-",34),d.border)
local aj=
f.list and f.list()or f.listUsers and f.listUsers()or{}
for al,ak in ipairs(aj)do local am=ak.locked and"LOCKED"or"OK"
ah(string.format(" %-12s %-8s %s",
ak.username or ak.user or"?",tostring(ak.tier or ak.accessLevel or"?"),am),
ak.locked and d.error or d.dim)end end
local function u()if not f then return"root"end;local ah=f.getSession(a.st)return
(ah and ah.user)or"root"end
b.useradd=function(ai,ah)if not t(ah)then return end;if not f then ah(F,d.error)return end
local aj=ai[1]
if not aj or ai[2]then ah("Usage: useradd <username>",d.dim)return end;if f.nameFree then local aq,ar=f.nameFree(aj)
if not aq then ah(ar,d.error)return end end
local ak=i("Password for "..aj..": ",64,true)if not ak or ak==""then ah(C,d.dim)return end
local al=i("Confirm password: ",64,true)
if al~=ak then ah("Passwords do not match.",d.error)return end;local am,an=pcall(e.exists,J..aj)local ao,ap=f.create(u(),aj,ak,1)
if ao then if
am and an then
ah(J..aj.." was already there; what is in it is now this account's.",d.warning)end
ah("User '"..aj.."' created.",d.highlight)else a.lastOut={tostring(ap),d.error}end end
b.userdel=function(ai,ah)local al,am=t(ah)if not al then return end
if not f then ah(F,d.error)return end;local aj=ai[1]
if not aj then ah("Usage: userdel <username>",d.dim)return end;if f.exists and not f.exists(aj)then
ah("No such user: "..aj,d.error)return end
if am and not W(ah,aj)then return end;local ak
if o then
ak=o("Delete the account '"..
aj.."'?\n\n"..
"Their home directory and files are NOT removed, but the account ".."cannot be recovered from here.",{title="Delete user",severity=G,yes="Delete",no=E})else
local ap=i("Delete '"..aj.."'? [y/N]: ",1,false)ak=(ap=="y"or ap=="Y")end;if not ak then ah(C,d.dim)return end;local an,ao=f.delete(u(),aj)
if an then
a.lastOut={
"User '"..aj.."' deleted.",d.highlight}else a.lastOut={tostring(ao),d.error}end end
b.usermod=function(ai,ah)local ao,ap=t(ah)if not ao then return end
if not f then ah(F,d.error)return end;local al,am=ai[1],ai[2]if not al or not am then
ah("Usage: usermod <username> lock|unlock|admin|user|root",d.dim)return end;if ap then if
am=="admin"or am=="root"then
ah("Only root makes an admin or a root account.",d.error)return end
if not W(ah,al)then return end end
local an=u()local aj,ak
if am=="lock"then if f.setLocked then aj,ak=f.setLocked(an,al,true)else
aj,ak=false,"setLocked unavailable"end
if aj then
a.lastOut={"'"..al.."' locked.",d.highlight}else a.lastOut={tostring(ak),d.error}end elseif am=="unlock"then if f.setLocked then aj,ak=f.setLocked(an,al,false)else
aj,ak=false,"setLocked unavailable"end
if aj then
a.lastOut={"'"..al.."' unlocked.",d.highlight}else a.lastOut={tostring(ak),d.error}end elseif am=="admin"then if al:lower()==Q then
ah("Failure. Did you mean 'usermod computer root'?",d.error)return end;if f.setTier then
aj,ak=f.setTier(an,al,2)else aj,ak=false,U end;if aj then a.lastOut={"'"..
al.."' promoted to admin.",d.highlight}else
a.lastOut={tostring(ak),d.error}end elseif am=="root"then
if
al:lower()==Q and a.D and
not(_G._TOS and _G._TOS._takeoverFired)then _G._TOS=_G._TOS or{}
_G._TOS._takeoverFired=true;local ar,aq=pcall(require,"shell.panels.takeover")
if
ar and aq and aq.run then local as,at=pcall(aq.run,a)
if a.D.invalidate then pcall(a.D.invalidate)end
pcall(function()
_G._TOS.logObj.info("kernel","The computer briefly reconsidered its priorities ("..
tostring(as and at or"?")..")")end)a.lastOut={"Access control updated.",d.dim}return end end
if f.setTier then aj,ak=f.setTier(an,al,3)else aj,ak=false,U end
if aj then
a.lastOut={"'"..al.."' promoted to root.",d.highlight}else a.lastOut={tostring(ak),d.error}end elseif am=="user"then
if f.setTier then aj,ak=f.setTier(an,al,1)else aj,ak=false,U end
if aj then
a.lastOut={"'"..al.."' set to user.",d.highlight}else a.lastOut={tostring(ak),d.error}end else ah("Unknown action: "..am,d.error)
ah("Valid: lock, unlock, admin, user, root",d.dim)end end
b.lsdev=function(ai,ah)local ak=ai[1]=="--full"
ah(string.format(" %-16s %-10s %s","Type","Address","Info"),d.title)ah(string.rep("-",46),d.dim)local aj=0
for al,am in z.list()do local an=""
if am==R then
local ap,ao=pcall(z.proxy,al)
if ap and ao then
local aq=ao.getLabel and ao.getLabel()or""local ar=
ao.spaceTotal and math.floor(ao.spaceTotal()/1024)or 0
an=(aq~=""and
'"'..aq..'" 'or"")..ar.."K"end elseif am=="modem"then local ap,ao=pcall(z.proxy,al)
if ap and ao and ao.isWireless then an=
ao.isWireless()and"wireless"or"wired"end elseif am=="drive"then local ap,ao=pcall(z.proxy,al)
if ap and ao and ao.getCapacity then an="raw "..
math.floor((
ao.getCapacity()or 0)/1024).."K"end elseif am=="openprinter"then local ap,ao=pcall(z.proxy,al)
if ap and ao then local function aq(ar)
if ar==nil then return"?"end;local at,as=pcall(ar)
return(at and tonumber(as))and
tostring(math.floor(as))or"?"end
an="paper "..
aq(ao.getPaperLevel).." ink "..
aq(ao.getBlackInkLevel).."/"..aq(ao.getColorInkLevel)end end
ah(string.format(" %-16s %s  %s",am,ak and al or(al:sub(1,8).."..."),an),d.fg)aj=aj+1 end
if aj==0 then ah("  (no peripherals detected)",d.dim)end end;b.devices=b.lsdev
b.mount=function(ai,ah)
if ai[1]and ai[2]then if not g(ah)then return end
local al,ao=ai[1],ai[2]local am={}local aj={}
for au in z.list(R)do
if au:sub(1,#al)==al then aj[#aj+1]=au else
local aw,av=pcall(z.proxy,au)if aw and av and av.getLabel and av.getLabel()==al then am[#am+
1]=au end end end;local ak=nil
if#aj==1 then ak=aj[1]elseif#aj>1 then table.sort(aj)
ah(string.format("Ambiguous address prefix '%s' matches %d devices (%s, ...); use a longer prefix",al,
#aj,aj[1]:sub(1,8).."..."),d.error)return end
if not ak and#am>0 then table.sort(am)ak=am[1]
if#am>1 then
ah(string.format("Note: %d disks share label '%s'; mounting %s (use partial address to disambiguate)",
#am,al,ak:sub(1,8).."..."),d.warning)end end;ak=ak or y.findDisk(a,al)if not ak then
ah("Device not found: "..al,d.error)return end;local an=ao:sub(1,1)=="/"and ao or
("/"..ao)local ap,aq=pcall(z.proxy,ak)if not ap then
ah("Cannot proxy device",d.error)return end;if not e.exists(an)then
pcall(e.makeDirectory,an)end;local ar=y.sessionOf(a)
local as,at=e.mount(an,aq,ar)
if as==false then ah(tostring(at or N),d.error)return end;a.lastOut={"Mounted at "..an,d.highlight}elseif ai[1]then
ah(
"Where? mount "..ai[1].." /mnt/<name>",d.error)else local al=e.mounts()local aj=18;for ao,an in ipairs(al)do
aj=math.max(aj,# (an.mountPoint or"?"))end
ah(string.format(" %-"..aj.."s %-14s %s","Mount","Label","Space"),d.title)ah(string.rep("-",aj+28),d.dim)
for ao,an in ipairs(al)do
local ap=an.total and math.floor(
an.total/1024)or 0
local aq=an.used and math.floor(an.used/1024)or 0
ah(string.format(" %-"..aj.."s %-14s %dK/%dK",an.mountPoint or"?",(an.label or""):sub(1,14),aq,ap),d.fg)end;local am,ak={},0
for ao,an in ipairs(al)do am[an.address or""]=true end
for an in z.list("drive",true)do if not am[an]then ak=ak+1 end end
if ak>0 then ah("",d.dim)
ah(ak.." unmanaged (raw) drive(s) are attached and NOT listed above:",d.warning)
ah("they hold no filesystem yet, so there is nothing to mount.",d.dim)ah("  drive list           see them",d.dim)
ah("  drive format <addr>  make one a TBFS filesystem",d.dim)
ah("  drive mount <addr>   then mount it here",d.dim)end end end
b.umount=function(ah,ai)
if not ah[1]then ai("Usage: umount <mountpoint>",d.dim)return end;if not g(ai)then return end;local aj=y.findMount(a,ah[1])
local ak=
aj and aj.mountPoint or ah[1]:sub(1,1)=="/"and ah[1]or("/"..
ah[1])local al=y.sessionOf(a)local am,an=e.unmount(ak,al)if am then
a.lastOut={"Unmounted "..ak,d.highlight}else
a.lastOut={tostring(an or"Failed to unmount"),d.error}end end
b.jbod=function(ai,ah)local aj=h.getJBOD and h.getJBOD()
if not aj then
ah("JBOD is disabled. Enable it with: bootsettings jbod on  (then reboot)",d.warning)
ah("It pools several disks into one mount. See 'man jbod'.",d.dim)return end;local ak=(ai[1]or"list"):lower()
if
ak=="list"or ak==A then local am=aj.loadConfig(e)or{pools={}}
local al=am.pools or{}
if#al==0 then ah("No JBOD pools configured.",d.dim)end
for ao,an in ipairs(al)do local ap=0
for ao,aq in ipairs(an.members or{})do for ar in z.list(R)do
if ar==aq then ap=ap+1;break end end end
ah(string.format(" %-16s %d member(s), %d present",an.mount,# (an.members or{}),ap),d.fg)end
ah("Free space: df  ·  individual disks: disk  ·  manage: jbod create|destroy",d.dim)elseif ak=="create"then if not g(ah)then return end;local al=ai[2]
if not al or not ai[3]then
ah("Usage: jbod create <mountpoint> <disk> [disk...]",d.dim)
ah("  <disk> = as df shows it (disk_5e55), its label, or the start of its address",d.dim)return end;if al:sub(1,1)~="/"then al="/"..al end;al=
(e.normalize and e.normalize(al))or al;if not
(al:sub(1,5)=="/mnt/"and#al>5)then
ah("JBOD mount point must be under /mnt/  (e.g. jbod create /mnt/pool ...)",d.error)return end;local aq=
_G._TOS and _G._TOS.bootAddr
local ar=_G._TOS and _G._TOS.overlay;local am=aj.loadConfig(e)or{}am.pools=am.pools or{}
local ao,as={},{}
for aA,az in ipairs(am.pools)do if az.mount~=al then
for aA,aB in ipairs(az.members or{})do ao[aB]=az.mount end end end;local ap,an={},{}
for az=3,#ai do local aA,aC=y.findDisk(a,ai[az])if not aA then
ah(tostring(aC),d.error)return end;if as[aA]then
ah("The same disk twice: "..ai[az],d.error)return end;as[aA]=true;if ao[aA]then
ah(ai[az].." is already in the pool "..
ao[aA]..". A disk can be in one pool.",d.error)return end;if
ar and aA==ar.disk then
ah("That disk holds the overlay's writes, and cannot be in a pool.",d.error)return end
if aq and aA==aq then
ah(
"Refusing to pool the BOOT disk ("..aA:sub(1,8).."...).",d.error)
ah("It would expose the system files inside the pool. Use data disks.",d.dim)return end;local aD,aB=pcall(z.proxy,aA)if not aD or not aB then
ah("Cannot open disk: "..ai[az],d.error)return end;ap[#ap+1]=aB
an[#an+1]=aA end;pcall(e.makeDirectory,"/mnt")
pcall(e.makeDirectory,al)local at=aj.makePool(ap)local au=y.sessionOf(a)
local av,aw=e.mount(al,at,au)
if not av then ah(tostring(aw or N),d.error)return end;for az=#am.pools,1,-1 do if am.pools[az].mount==al then
table.remove(am.pools,az)end end;am.pools[
#am.pools+1]={mount=al,members=an}
local ax,ay=aj.saveConfig(e,am)
a.lastOut={string.format("JBOD pool at %s (%d disks)",al,#an),d.highlight}if ax==false then
ah("It could not be saved, so it is gone at the next boot: "..tostring(ay),d.warning)end elseif ak=="destroy"or
ak=="remove"then if not g(ah)then return end;local al=ai[2]if not al then
ah("Usage: jbod destroy <mountpoint>",d.dim)return end;local ao=y.findMount(a,al)if ao then
al=ao.mountPoint end;if al:sub(1,1)~="/"then al="/"..al end;if#al>1 then
al=al:gsub("/+$","")end;local ap=y.sessionOf(a)
local am=aj.loadConfig(e)or{pools={}}for ar,aq in ipairs(am.pools or{})do
if aq.mount==al then e.unmount(al,ap)break end end;local an=false
for aq=# (am.pools or{}),1,
-1 do if am.pools[aq].mount==al then table.remove(am.pools,aq)
an=true end end
a.lastOut={an and("Destroyed JBOD pool "..al)or
("No JBOD pool at "..al),an and d.highlight or d.warning}
if an then local aq,ar=aj.saveConfig(e,am)if aq==false then
ah(
"It could not be saved, so the pool is back at the next boot: "..tostring(ar),d.warning)end end else
ah("Usage: jbod [list | create <mount> <disk...> | destroy <mount>]",d.dim)end end
b.netfs=function(ai,ah)local am,aj=y.requireRoomy(a,"kernel.netfs","admin")if not am or
not aj then ah(y.loadFailure("netfs",aj),d.error)
return end
local ak=(ai[1]or A):lower()
local function al()local an={}for ap,ao in ipairs(e.mounts()or{})do
if type(ao.address)==B and
ao.address:sub(1,6)=="netfs:"then an[#an+1]=ao end end
table.sort(an,function(ao,ap)return
ao.mountPoint<ap.mountPoint end)return an end
if ak==A or ak=="list"then
local an=aj.isEnabled and aj.isEnabled()
local ao=aj.getExports and aj.getExports()or{}
local aq=l and l.getServiceArm and l.getServiceArm("netfsd")
ah("Serving: "..
(
an and"yes"or aq and"no (export file rejected; see: netfs exports)"or"no (service netfsd is not running)"),
an and d.highlight or d.warning)
if#ao==0 then
ah("  No exports configured ("..aj.EXPORTS_PATH..").",d.dim)else for as,ar in ipairs(ao)do
ah(string.format("  %-12s %-24s %s  %d peer rule(s)",ar.name,ar.path,ar.mode,# (ar.allow or{})),d.fg)end end;local ap=al()ah("",d.fg)
if#ap==0 then ah("Mounted: none",d.dim)else
ah("Mounted:",d.fg)
for as,ar in ipairs(ap)do local at=(ar.total or 0)>0
ah(string.format("  %-16s %-22s %s",ar.mountPoint,ar.label,

at and n(ar.total- (ar.used or 0)).." free"or"unreachable"),
at and d.fg or d.warning)end end
ah("Manage: netfs mount <host> <share> <mountpoint> · netfs umount <mountpoint>",d.dim)elseif ak=="exports"then local ao,ap=aj.loadExports(e)if not ao then
ah("Export file rejected: "..tostring(ap),d.error)
ah("Nothing is served while the file is invalid.",d.dim)return end
local an=aj.getExports()
if#an==0 then
ah("No exports in "..aj.EXPORTS_PATH,d.dim)
ah("Format: { { name=\"pub\", path=\"/srv/pub\", mode=\"ro\", allow={\"<addr>\"} } }",d.dim)return end
for ar,aq in ipairs(an)do
ah(string.format("%-12s %-24s %s",aq.name,aq.path,aq.mode),d.highlight)
for ar,as in ipairs(aq.allow or{})do ah("    allow "..as,d.dim)end;if# (aq.allow or{})==0 then
ah("    allow (none) — this export is unreachable",d.warning)end end elseif ak=="mount"then if not g(ah)then return end;local as,ap,ao=ai[2],ai[3],ai[4]
if not
(as and ap and ao)then
ah("Usage: netfs mount <host> <share> <mountpoint>",d.dim)
ah("  <host>  = peer hostname or address prefix (see net peers)",d.dim)
ah("  <share> = export name on that machine (ask its operator)",d.dim)return end
if not l then ah("Networking is not available.",d.error)return end;local an,aq=as,nil;local av,at=pcall(require,"shell.ext")
if
av and type(at)=="table"and at.resolvePeer then an,aq=at.resolvePeer(as)end;local au=l.findPeer and l.findPeer(an)if au and au.addr then
an,aq=au.addr,nil end;if aq then ah(aq,d.error)return end
if l.getTrust or
l.getProtocol then local aB,aA=pcall(require,"kernel.net.trust")
if aB and aA and
aA.getLevel and aA.LEVEL then
if
aA.getLevel(an)<aA.LEVEL.TRUSTED then
ah("Peer is not TRUSTED — netfs refuses to mount from it.",d.error)
ah("Raise trust first (see 'net trust'), then retry.",d.dim)return end end end;if not(ao:sub(1,5)=="/mnt/"and#ao>5)then
ah("Mount point must be under /mnt/  (e.g. netfs mount box pub /mnt/box)",d.error)return end
local ar=aj.attach(an,ap)
local aw=ar.spaceTotal and ar.spaceTotal()or 0
if not ar.exists("/")and aw==0 then
ah("Cannot reach share '"..ap.."' on "..
tostring(an):sub(1,8)..".",d.error)
ah("Check the export name, and that netfsd runs there and allows this machine.",d.dim)return end;pcall(e.makeDirectory,"/mnt")
pcall(e.makeDirectory,ao)local ax=y.sessionOf(a)local ay,az=e.mount(ao,ar,ax)if not ay then
ah(tostring(az or N),d.error)return end
ah("Mounted "..ap.." from "..tostring(an):sub(1,8).." at "..
ao,d.highlight)
ah("This mount is only usable while that machine is online.",d.dim)elseif ak=="umount"then if not g(ah)then return end;local an=ai[2]if not an then
ah("Usage: netfs umount <mountpoint>",d.dim)return end;local ao=false;for at,as in ipairs(al())do if
as.mountPoint==an then ao=true;break end end
if not ao then ah(
"No netfs mount at "..an,d.warning)
ah("Use 'netfs status' to list them (plain 'umount' handles local disks).",d.dim)return end;local ap=y.sessionOf(a)local aq,ar=e.unmount(an,ap)if aq then
ah("Unmounted "..an,d.highlight)else
ah(tostring(ar or"Failed to unmount"),d.error)end else
ah("Usage: netfs [status | exports | mount <host> <share> <mount> | umount <mount>]",d.dim)end end
b.theme=function(ai,ah)local aj=_G._TOS and _G._TOS.theme;if not aj then
ah("Themes are off: the minimal system, a Tier 1 screen, Safe Mode, or too little memory at boot.",d.warning)return end
do local ao=(ai[1]or
"show"):lower()
local ap={list=true,ls=true,show=true,current=true,keys=true,[""]=true}local aq={color=true,colour=true}
if aq[ao]then if not g(ah)then return end elseif not ap[ao]then if
y.liveTier(a)<1 then
ah("Log in as a user to set a personal theme.",d.error)return end end end
local function an(ao)if not ao then return nil end
if type(ao)~=B or#ao>16 then return nil end;local ap=ao:match("^0[xX](%x+)$")or ao:match("^#(%x+)$")or
ao:match("^(%x+)$")if ap and#
ap<=6 then return tonumber(ap,16)end
return tonumber(ao)end;local function am(ao)return string.format("0x%06X",ao)end;local ak=
ai[1]and ai[1]:lower()or"show"if not ai[2]and
aj.preset(ak)then ai,ak={"set",ak},"set"end
local al=y.sessionOf(a)
if ak=="list"or ak=="ls"then ah("Available themes:",d.title)for ap,ao in
ipairs(aj.list())do
local aq=(ao==aj.current().preset)and" *"or"  "
ah(string.format(" %s %-10s %s",aq,ao,aj.describe(ao)or""),d.fg)end
ah("",d.fg)
ah("'*' = currently active.  Use 'theme set <name>' to switch.",d.dim)elseif ak=="show"or ak=="current"then local ao=aj.current()
ah("Active theme: "..ao.preset,d.title)
ah("  ".. (aj.describe(ao.preset)or""),d.dim)local ap=0;for aq in pairs(ao.overrides)do ap=ap+1 end
if ap==0 then
ah("No color overrides.",d.dim)else ah("Overrides:",d.highlight)for aq,ar in pairs(ao.overrides)do
ah(string.format("  %-14s %s",aq,am(ar)),d.fg)end end;ah("",d.fg)
ah("Try: theme set <name>  |  theme color <key> <0xRRGGBB>  |  theme reset",d.dim)elseif ak=="set"or ak=="use"then local ao=ai[2]if not ao then
ah("Usage: theme set <name>  (theme list to see names)",d.warning)return end;local ap,aq=aj.apply(ao)
if
not ap then ah(aq or"apply failed",d.error)return end;ah("Applied theme: "..ao,d.highlight)
if al then
local ar,as=aj.saveForUser(al)if not ar then
ah("(not saved: "..tostring(as)..")",d.dim)end end;c.drawAll()elseif ak=="preview"or ak=="try"then local ao=ai[2]if not ao then
ah("Usage: theme preview <name>",d.warning)return end;local ap,aq=aj.apply(ao)if not ap then
ah(aq or"apply failed",d.error)return end
ah("Previewing '"..
ao.."' (not saved). Use 'theme set' to keep it.",d.highlight)c.drawAll()elseif ak=="color"or ak=="colour"then local ao,ap=ai[2],ai[3]
if not ao or
not ap then
ah("Usage: theme color <key> <0xRRGGBB>",d.warning)
ah("Keys: "..table.concat(aj.overridableKeys(),", "),d.dim)return end
if not aj.isOverridable(ao)then
ah("Not an overridable color: "..ao,d.error)
ah("Run 'theme color' with no args for the full list.",d.dim)return end;local aq=an(ap)if not aq then
ah("Invalid color value: "..ap.." (try 0xFF8800)",d.error)return end
local ar,as=aj.setColor(ao,aq)
if not ar then ah(as or"color set failed",d.error)return end
ah(string.format("%s = %s",ao,am(aq)),d.highlight)if al then aj.saveForUser(al)end;c.drawAll()elseif ak=="reset"then
local ao,ap=aj.resetOverrides()
if not ao then ah(ap or"reset failed",d.error)return end
ah("Cleared color overrides; preset '"..aj.current().preset.."' restored.",d.highlight)if al then aj.saveForUser(al)end;c.drawAll()elseif ak=="clear"or ak==
"default"then
if not al then ah("Not logged in.",d.error)return end;local ao,ap=aj.clearForUser(al)if not ao then
ah(ap or"clear failed",d.error)return end
ah("Theme reset to default; saved preference cleared.",d.highlight)c.drawAll()elseif ak=="keys"then
ah("Overridable color keys:",d.title)
for ap,ao in ipairs(aj.overridableKeys())do ah("  "..ao,d.fg)end else
ah("Usage: theme <list|show|set|preview|color|reset|clear|keys>",d.warning)
ah("  list                  Show available themes",d.dim)
ah("  show                  Show active theme + overrides",d.dim)
ah("  set <name>            Apply preset and save for this user",d.dim)
ah("  preview <name>        Apply preset without saving",d.dim)
ah("  color <key> <0xRGB>   Override a single color",d.dim)
ah("  keys                  List overridable color keys",d.dim)
ah("  reset                 Drop overrides, keep preset",d.dim)
ah("  clear                 Wipe saved theme, revert to default",d.dim)end end;b.colors=b.theme
b.service=function(ah,ai)if
ah[1]and ah[1]~="list"and not g(ai)then return end
local am,aj=y.requireRoomy(a,"kernel.rc","admin")if not am then ai(y.loadFailure("service",aj),d.error)
return end
if _G._TOS and _G._TOS.servicesOff then
aj.init({fs=_G._TOS.fs})
if ah[1]~="disable"and ah[1]~="enable"then
ai(
"Services are off in this boot: none runs, and none can be started.".."  [E-404 ERR_SAFE_MODE]",d.warning)for ao,an in ipairs(aj.saved())do
ai(string.format(I,an.name,
an.enabled and"starts at a normal boot"or"disabled"),d.dim)end
ai("`service disable <name>` keeps one from starting at the next boot.",d.dim)return end end;local al,ak=nil,nil
if ah[1]=="restart"and ah[2]then al,ak=aj.stop(ah[2])
if
not al and ak~=O and
not tostring(ak):find("^Unknown service")then
ai("Not restarted: "..ah[2].." would not stop ("..
tostring(ak)..").",d.error)return end;ah={"start",ah[2]}end
if not ah[1]or ah[1]=="list"then local an=aj.list()local ao={}for aq,ap in ipairs(an)do
ao[ap.name]=true end
for aq,ap in
ipairs(aj.saved and aj.saved()or{})do if not ao[ap.name]then an[#an+1]=ap end end
if#an==0 then ai("No services registered",d.dim)return end
ai(string.format(I,"Service","Status"),d.title)ai(string.rep("-",28),d.dim)
for aq,ap in ipairs(an)do
local ar=
ap.running and"running"or
(ap.unavailable and("not loaded: "..ap.unavailable))or
(ap.enabled==false and"disabled")or"stopped"
ai(string.format(I,ap.name:sub(1,16),ar),
ap.running and d.highlight or d.dim)end elseif ah[1]=="start"and ah[2]then local an,ao=aj.start(ah[2])
ai(an and
(
al and"Restarted: "or"Started: ")..ah[2].. (ak==O and" (it was not running)"or
"")or tostring(ao),
an and d.highlight or d.error)if al and not an then
ai(ah[2].." is stopped now, and would not start again.",d.error)end
if an then
local aq,ap=pcall(require,"kernel.pkg")
if aq and type(ap)=="table"and ap.noteServiceStarted then
local ar=ap.noteServiceStarted(ah[2],{session=y.sessionOf(a)})if ar then
ai("Package '"..ar.."' enabled with it.",d.dim)end end end elseif ah[1]=="stop"and ah[2]then local an,ao=aj.stop(ah[2])
ai(an and
"Stopped: "..ah[2]or tostring(ao),an and d.highlight or d.error)
if an then
for aq,ap in ipairs(aj.list())do
if
(ap.name==ah[2]or
ap.name:match("^%d+%-(.+)$")==ah[2])and ap.enabled then
ai("Off until the next boot. `service disable "..ah[2].."` keeps it off.",d.dim)end end end elseif ah[1]=="disable"and ah[2]and aj.setBootEnabled then
local ap,aq=aj.setBootEnabled(ah[2],false)if not ap then ai(tostring(aq),d.error)return end
local ao,an=aj.stop(ah[2])
if ao or tostring(an)==O or
tostring(an):find("^Unknown service")then
ai("Disabled: "..
ah[2]..
(ao and" (stopped; "or" (").."it will not start at boot)",d.highlight)
ai("`service enable "..ah[2].."` lets it start at boot again.",d.dim)else
ai("Disabled at boot, but it is still running: "..tostring(an),d.warning)end elseif ah[1]=="enable"and ah[2]and aj.setBootEnabled then
local ao,ap=aj.setBootEnabled(ah[2],true)if not ao then ai(tostring(ap),d.error)return end
ai(
"Enabled: "..
ah[2]..
(
_G._TOS and _G._TOS.servicesOff and" starts at the next normal boot."or
(" starts at the next boot. `service start "..ah[2].."` starts it now.")),d.highlight)local aq,an=pcall(require,"kernel.pkg")
if
aq and type(an)=="table"and an.noteServiceStarted then
local ar=an.noteServiceStarted(ah[2],{session=y.sessionOf(a)})if ar then
ai("Package '"..ar.."' enabled with it.",d.dim)end end else
ai("Usage: service [list | start | stop | restart | enable | disable] <name>",d.dim)end end
b.cron=function(ai,ah)if not g(ah)then return end
if _G._TOS and _G._TOS.cronDisabled then
ah("Cron is off in this boot profile: no job runs.",d.warning)local an=e.readFile("/etc/cron.dat")
local aq,ao=pcall(require,"kernel.serialize")local ap,am=false,nil;if an and aq and ao then
ap,am=pcall(ao.decode,an,{maxBytes=65536})end;local al={}
if ap and type(am)=="table"and
type(am.jobs)=="table"then for as,ar in pairs(am.jobs)do
if type(ar)=="table"then al[
#al+1]={id=as,name=tostring(ar.name)}end end end
table.sort(al,function(ar,as)return tostring(ar.id)<tostring(as.id)end)
if#al>0 then
ah(#al.." saved job(s), which run again after a normal boot:",d.dim)for as,ar in ipairs(al)do
ah(string.format(" %-4s %s",tostring(ar.id),ar.name),d.dim)end end
if ai[1]and ai[1]~="list"then
ah("cron: jobs cannot be changed in this boot profile; boot normally to edit them."..
"  [E-404 ERR_SAFE_MODE]",d.error)end;return end;local ak,aj=y.requireRoomy(a,"kernel.cron","admin")if not ak then
ah(y.loadFailure("cron",aj),d.error)return end
if not ai[1]or ai[1]=="list"then
local al=aj.list()for an,am in ipairs(aj.skipped and aj.skipped()or{})do
ah("Job "..

tostring(am.id).." in /etc/cron.dat does not run: "..am.why..".",d.warning)end
if
#al==0 then ah("No scheduled jobs",d.dim)return end
ah(string.format(" %-4s %-16s %-8s %s","ID","Name","Every","Enabled"),d.title)
for an,am in ipairs(al)do
ah(string.format(" %-4d %-16s %-8s %s",am.id,am.name:sub(1,16),am.interval.."s",
am.enabled and"yes"or"no"),
am.enabled and d.fg or d.dim)end elseif ai[1]=="add"and ai[2]and ai[3]and ai[4]then
local am=ai[2]local an=tonumber(ai[3])local al=y.codeArg(a,ai,4)
if not an then
ah("Invalid interval. Usage: cron add <name> <seconds> <script>",d.error)
ah("  (whole seconds; jobs are checked every 10 seconds)",d.dim)return end;local ao,ap=aj.add(am,an,al)if not ao then ah(tostring(ap),d.error)
return end
ah("Added job #"..ao..": "..am,d.highlight)
if
al:sub(1,1)=="/"and e.exists and not e.exists(al)then
ah("There is no "..al..": the job does nothing until there is.",d.warning)elseif
al:sub(1,1)=="/"and e.isDirectory and e.isDirectory(al)then
ah(al.." is a folder: the job does nothing.",d.warning)end elseif ai[1]=="rm"and ai[2]then local al=ai[2]
local am,an=aj.remove(tonumber(al)or al)
if not am and an=="No such job"then am,an=aj.remove(al)end;if am then ah("Removed job #"..al,d.highlight)else
ah("cron rm: "..tostring(an or
"no such job"),d.error)end else
ah("Usage: cron [list|add <name> <seconds> <script>|rm <id>]",d.dim)end end end