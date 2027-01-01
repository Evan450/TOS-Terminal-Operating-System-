
local D,B,J,E,F,G,K,H,L,M,I,N,O,P,C,y,x="/bios.lua","/install.lua","Cancel","Drive ","Error: ","No removable disks mounted","Status","^(.*)/[^/]+$","component","danger","kernel.log","kernel.pkg","kernel.sandbox","return ","shell.ext","status","string"local z=require("computer")local w=require(L)
local v=require("shell.panels.helpers")local A=function()end
do local b,a=pcall(require,"kernel.process")if b and a and
a.yieldCooperative then A=a.yieldCooperative end end
return
function(b,a,c)local o,s,t,e,f,Y=a.K,a.E,a.P,a.F,a.D,a.U;local _,k=a.SC,a.NM;local d=a.T;local aa=a.tier;local Q=c.rp
local ab=c.openViewTab;local ac=c.openEditTab;local p=c.refreshBrowser;local ad=c.canRead;local ae=c.canWrite
local af=c.canAccess;local n=c.rootOnly;local R=c.dialog;local h=c.adminOnly;local S=c.makeProgramEnv;local g=v.fmtSz;local ag=function(U)return
v.expandBuf(a,U)end;local i=c.promptInput
local j=c.confirm;local T=c.confirmTyped
local function q(ah,U)
local ak,aj=pcall(require,"shell.panels.diskprobe")if not ak or type(aj)~="table"then return nil end
local al,ai=pcall(aj.probe,ah)if not al or type(ai)~="table"then return nil end
if
ai.kind=="tbfs"and U and U.stats then local an,am=pcall(U.stats,ah)
if an and
type(am)=="table"then
local ao=tostring(am.label or""):gsub("%c","?"):sub(1,24)return
('a TBFS volume labelled "%s": %d file(s), %d dir(s)'):format(ao,
tonumber(am.files)or 0,tonumber(am.dirs)or 0)end end;return ai.text end;local function l(U)
for ai,ah in ipairs(e.mounts and e.mounts()or{})do if ah.address==U then return
ah.mountPoint end end end
local function m(U)U=U or""
local ah={}for am in w.list("drive",true)do
if am:sub(1,#U)==U then ah[#ah+1]=am end end
local ai=#ah==0 and U~=""and v.findMount(a,U)if ai then
for am in w.list("drive",true)do if am==ai.address then ah[1]=am end end end;local aj=
U~=""and" for '"..U.."'"or""if#ah==0 then
return nil,"no unmanaged drive found"..aj end
if#ah>1 then return nil,
"There are "..#ah.." raw drives"..
aj..": say which one ('drive' lists them)."end;local al,ak=pcall(w.proxy,ah[1])if not al or not ak then
return nil,"cannot proxy drive"end;return ak,ah[1]end
local function u(ah,U)if l(ah)~="/"then return false end
U("That is the drive TOS is running from. Nothing was changed.",d.error)
U("Start this machine from another disk, and do it there.",d.dim)return true end
b.redstone=function(U,ah)local aj,ai=pcall(require,"peripheral.redstone")if not aj then
ah("No redstone module",d.error)return end
if not U[1]then local al,ak=ai.status()
if not al then
if ak==nil or ak==
"no redstone component"then
ah("No redstone card is attached.  [E-701 ERR_NO_DEVICE]",d.error)else
ah((tostring(ak):gsub("^%l",string.upper)),d.error)end;return end;ah(" Side      In  Out",d.title)for an,am in ipairs(al)do
ah(string.format(" %-9s %2d  %2d",am.name,am.input,am.output),d.fg)end elseif
U[1]=="set"and U[2]and U[3]then local ak=tonumber(U[3])
if
not ak or ak~=math.floor(ak)or ak<0 or ak>15 then
ah("A level is a whole number from 0 to 15, not '"..tostring(U[3])..
"'. Nothing was set.",d.error)return end;local al,am=ai.setOutput(U[2],ak)
ah(al and
("Set "..U[2].." = "..ak)or tostring(am),al and d.highlight or d.error)elseif U[1]=="pulse"and U[2]then local ak=0.5
if U[3]then ak=tonumber(U[3])if
not ak or ak~=ak or ak<0 or ak>30 then
ah("A pulse lasts 0 to 30 seconds, not '"..tostring(U[3])..
"'. Nothing was sent.",d.error)return end end;local al,am=ai.pulse(U[2],ak)
ah(al and
("Pulsed "..U[2].." for "..ak.." s")or tostring(am),
al and d.highlight or d.error)else
ah("Usage: redstone [set <side> <0-15>|pulse <side> [duration]]",d.dim)end end;b.rs=b.redstone
b["cluster-setup"]=function(ah,U)if not n(U)then return end
local am,ak=pcall(require,"shell.clustersetup")if not am or not ak then
U("cluster setup module unavailable",d.error)return end
local aj=_G._TOS and _G._TOS.fs
local function al()local aq,ar=pcall(require,N)return aq and ar or nil end
local an={ok=d.highlight,warn=d.warning,err=d.error,title=d.title}local ai={}
ai.say=function(aq,ar)U(aq or"",an[ar or""]or d.fg)end
ai.choose=function(as,aq,ar,at)local au=at or#ar
if not R then ai.say(as,"title")
for aA,az in ipairs(
type(aq)=="table"and aq or{aq})do ai.say(az,nil)end
for az,aA in ipairs(ar)do ai.say("  "..az..". "..aA,nil)end
local ay=tonumber(i and i("Choice ["..au.."]: ",4)or"")return(ay and ar[ay])and ay or au end;local av=type(aq)=="table"and table.concat(aq,"\n")or
tostring(aq or"")
local aw,ax=pcall(R,{title=as,message=av,buttons=ar,style="install",default=at,escIndex=au})return aw and ax or au end
ai.ask=function(ar,aq)local at=ar..
(aq and(" ["..aq.."]")or"")..": "
local as=i and i(at,64)or nil;if as==nil then return aq end
as=tostring(as):gsub("^%s+",""):gsub("%s+$","")if as==""then return aq end;return as end
ai.installed=function(aq)local ar=al()return
(ar and ar.info and ar.info(aq))~=nil end
ai.install=function(aq)local ar=al()if not(ar and ar.installByName)then return false,
"package manager unavailable"end
local as,at=ar.installByName(aq,{session=v.sessionOf(a)})if ar.release then pcall(ar.release)end;return as,at end
ai.writeFile=function(aq,ar)if not aj then return false,"filesystem unavailable"end;if
aj.writeFileAtomic then return aj.writeFileAtomic(aq,ar)end;return
aj.writeFile(aq,ar)end
ai.readConfig=function(aq)
if not(aj and aj.exists(aq))then return nil end;local as,av=aj.readFile(aq)
if not as then return nil,av or"unreadable"end;local at,aw=load(as,"="..aq,"t",{})local au,ar=false,aw
if at then au,ar=pcall(at)end;if not au then return nil,tostring(ar)end;if type(ar)~="table"then return nil,
"it returns no table"end;return ar end
ai.keepOld=function(aq)local ar=aj and aj.readFile(aq)if ar and
ai.writeFile(aq..".old",ar)then return aq..".old"end end
ai.random=function(aq)local as,ar=pcall(require,"kernel.crypto")return as and ar.salt and
ar.salt(aq)or nil end
ai.startService=function(aq)local av,ar=pcall(require,"kernel.rc")if not
(av and ar and ar.start)then return false,"rc unavailable"end
local as,au=ar.start(aq)if
not as and tostring(au):find("Already running",1,true)then return true end;local at=al()if
as and at and at.noteServiceStarted then
at.noteServiceStarted(aq,{session=v.sessionOf(a)})end;return as,au end
ai.setBootStart=function(aq,ar)if not aj then return false,"filesystem unavailable"end;local as=
"/etc/rc.d/"..aq..".disabled"if ar then if aj.exists(as)then return
aj.remove(as)end;return true end;if
aj.exists(as)then return true end;return aj.writeFile(as,"1")end
ai.modemCount=function()local aq,ar=0,0
for as,at in w.list()do if at=="modem"then aq=aq+1;local av,au=pcall(w.proxy,as)
if
av and au and au.isWireless and au.isWireless()then ar=ar+1 end end end;return aq,ar end
ai.myModemAddress=function()return(w.list("modem")())end
ai.hostname=function()local aq=_G._TOS and _G._TOS.net;if aq and aq.getHostname then return
aq.getHostname()end end
ai.startPairing=function()local as,aq=pcall(require,"cluster.api")
if not as or not aq or not
aq.startPairing then return nil,"the Master daemon is not up yet"end;local at,ar,au=pcall(aq.startPairing)
if not at then return nil,tostring(ar)end;return ak.pairingWindow(ar,au)end
ai.pairWith=function(aq,ar)local at,as=pcall(require,"cluster-manager")
if not at or not as or not
as.pair then return false,"cluster-manager library not loadable"end;return as.pair(aq,ar)end
if(ah[1]or""):lower()=="explain"then
U("=== What a cluster is made of ===",d.title)for ar,aq in ipairs(ak.explain())do U(aq,d.fg)end;return end;local ao,ap=pcall(ak.run,ai)if not ao then
U("Setup failed: "..tostring(ap),d.error)end;p()end
b.helper=function(ah,U)if a.roomForProgram then a.roomForProgram()end
local aj,ai=pcall(require,"helper.command")
if not aj and tostring(ai):find("memory",1,true)then
U(v.loadFailure("HELPER",ai),d.error)return elseif not aj then
U("HELPER is an add-on and isn't installed on this machine.",d.error)
U("Install it from the Optional Utilities disk:  pkg install helper",d.dim)return end;return ai(a,ah,U,j)end
b.intercom=function(ah,U)local aq,ai=pcall(require,"intercom")
if
not aq or type(ai)~="table"or not ai.announce then
U("The Intercom is an add-on and isn't installed on this machine.",d.error)
U("Install it from the Optional Utilities disk:  pkg install intercom",d.dim)
U("(then `service start intercom` so this box will HEAR announcements)",d.dim)return end;local am=_G._TOS and _G._TOS.fs
local aj=(ah[1]or""):lower()local al,ak={},{}
do local ar
for as=2,#ah do local av=tostring(ah[as])
local at,au=av:match("^%-%-([%w%-]+)=?(.*)$")
if as==ar then elseif at then if at~="severity"and at~="to"and at~="drive"then
U(
"No such option: --"..at..". There are --severity, --to and --drive.",d.error)return end
if
au==""then au,ar=tostring(ah[as+1]or""),as+1 end;if au==""or au:sub(1,2)=="--"then
U("--"..at.." needs a value after it.",d.error)return end;al[at]=au else
ak[#ak+1]=av end end end
local function an(ar)ar=tostring(ar or""):lower()if
ai.validSeverity(ar)then return ar end
U("Unknown severity: "..
(ar==""and"(none)"or ar),d.error)
U("Use one of: "..table.concat(ai.SEVERITIES," "),d.dim)end
local function ao()local ar,as=ai.loadCatalog(am)for au,at in ipairs(as)do
U(string.format("  catalog line %d: %s",at.line,at.why),d.warning)end;return ar end
local function ap(ar)
for at,as in ipairs(ar.errors or{})do U("  "..as,d.warning)end;if ar.played then
U(string.format("Playing on the tape (%.1fs).",ar.seconds or 0),d.highlight)end
if ar.sent then
U(al.to and
"Sent to "..al.to.."."or"Broadcast to the network.",d.highlight)elseif not ar.localOnly then U("Nothing was broadcast.",d.warning)end end
if aj==""then
local as,ar=pcall(a.isCLI and error or require,"intercomapp")if as and ar and ar.open then ar.open(a)return end;aj=y end
if aj==y then U("=== Intercom ===",d.title)local ar,at=ai.findDrive()
if ar then
local aw=(
ar.getSize and ar.getSize())or 0;local av=(ar.isReady and ar.isReady())and"tape loaded"or
"NO TAPE"
U(string.format("  tape drive : %s, %d bytes",av,aw),
av=="NO TAPE"and d.warning or d.fg)else
U("  tape drive : none ("..tostring(at)..") — text-only announcements",d.warning)end;local au=ao()
U("  catalog    : "..#au.." cue(s) in "..ai.CUES_PATH,d.fg)local as=ai.loadCfg(am)
U("  receiving  : ".. (ai.running()and"listening"or
"STOPPED (service start intercom)"),
ai.running()and d.highlight or d.warning)
U(string.format("  popups     : at %s and above, at most one per %ds",as.popupLevel,as.popupCooldown),d.fg)
U(string.format("  filter     : ignore anything below %s",as.minLevel),d.dim)U("",d.dim)
U("  intercom say \"...\" [--severity warn]   speak now, text only",d.dim)
U("  intercom play <cue>                     tape + text",d.dim)
U("  intercom test <cue>                     play it here, tell nobody",d.dim)U("  intercom cues | log | set <k> <v>",d.dim)elseif
aj=="cues"or aj=="list"then local ar=ao()
if#ar==0 then
U("No cues catalogued yet.",d.warning)
U("Say what is on the tape and where, here or in "..ai.CUES_PATH..":",d.dim)
U('  intercom cue add fuel-low 1 "Warning: Reactor fuel low." 5 warn',d.dim)return end
U(string.format(" %-16s %-7s %-7s %-8s %s","name","start","end","severity","says"),d.title)for at,as in ipairs(ar)do
U(string.format(" %-16s %-7d %-7d %-8s %s",as.name,as.start,as.stop,as.severity,as.text),d.fg)end elseif aj=="cue"then if
not h(U)then return end;local at,ar=(ak[1]or""):lower(),ak[2]
if
not ar or(at~="add"and at~="rm")then
U('Usage: intercom cue add <name> <start> "<what it says>" <end> [severity]',d.dim)U("       intercom cue rm <name>",d.dim)
U(
"Positions count bytes on the tape. Severities: "..table.concat(ai.SEVERITIES," "),d.dim)return end;local as=""
if am.exists(ai.CUES_PATH)then local ay,az=am.readFile(ai.CUES_PATH)if not
ay then
U("Cannot read "..ai.CUES_PATH..": "..tostring(az),d.error)return end;as=ay end;ar=ar:lower()
local av=ai.findCue((ai.parseCatalog(as)),ar)local au
if at=="add"then if av then
U("There is a cue '"..ar..
"' already. To change it: intercom cue rm "..ar..", then add it.",d.error)return end;local function aC(aG)return
tonumber((tostring(aG or""):gsub("^%[(.*)%]$","%1")))end;local ay,az,aA,aE=aC(ak[3]),ak[4],aC(ak[5]),(
ak[6]or"info"):lower()
if
not(
ay and az and aA)or ay%1 ~=0 or aA%1 ~=0 or ay<0 or ak[7]then
U('Usage: intercom cue add <name> <start> "<what it says>" <end> [severity]',d.dim)return end
local aD=ai.formatCueLine({name=ar,start=ay,text=az,stop=aA,severity=aE})local aB,aF=ai.parseCueLine(aD)
if
not aB or aB.text~=az or aB.name~=ar then
U("Cannot add that: "..
(aF or"the file has no way to write that text or name")..".",d.error)return end
if as~=""and as:sub(-1)~="\n"then as=as.."\n"end
as,au=as..aD.."\n","Added. Check it with: intercom test "..ar else
if not av then U("No such cue: "..ar,d.error)return end;local ay,az={},false;for aA,aB in as:gmatch("([^\n]*)(\n?)")do
local aC=not az and ai.parseCueLine(aA)
if aC and aC.name==ar then az=true else ay[#ay+1]=aA..aB end end;as,au=table.concat(ay),
"Removed "..ar.."."end
local aw,ax=(am.writeFileAtomic or am.writeFile)(ai.CUES_PATH,as)if aw then U(au,d.highlight)else
U("Cannot write "..
ai.CUES_PATH..": "..tostring(ax),d.error)end elseif aj=="say"then
local ar=table.concat(ak," ")
if ar==""then
U('Usage: intercom say "your announcement" [--severity warn] [--to <peer>]',d.dim)
U("Severities: "..table.concat(ai.SEVERITIES," "),d.dim)return end;local as=an(al.severity or"info")if not as then return end
U(
"Announcing ("..as.."): "..ar,d.title)
ap(ai.announce({text=ar,severity=as,to=al.to}))elseif aj=="play"or aj=="test"then local as=ak[1]if not as then
U("Usage: intercom "..
aj.." <cue>   (intercom cues to list them)",d.dim)return end
local ar=ai.findCue(ao(),as)
if not ar then U("No such cue: "..as,d.error)return end;local at=al.severity and an(al.severity)if
al.severity and not at then return end
if aj=="test"then
U("Testing cue '"..
ar.name.."' — playing locally, sending nothing.",d.title)U("  should say: "..ar.text,d.dim)
U("  tape "..ar.start..
" -> "..ar.stop,d.dim)else
U("Announcing cue '"..
ar.name.."' (".. (at or ar.severity)..")",d.title)U("  "..ar.text,d.fg)end
ap(ai.announce({cue=ar,severity=at,localOnly=(aj=="test"),driveAddr=al.drive,to=al.to}))elseif aj=="log"then local ar=ai.loadSpool(am)if#ar==0 then
U("Nothing heard yet.",d.dim)return end;local as=tonumber(ak[1])or 20
for at=math.max(1,
#ar-as+1),#ar do local av=ar[at]local au=av.severity or"info"
U("  "..
ai.formatLine(av),
(au=="critical"or au=="alert")and d.error or(au=="warn")and d.warning or d.fg)end elseif aj=="set"then if not h(U)then return end;local as,ar=ak[1],ak[2]
local at=ai.loadCfg(am)
if not as then
U("Usage: intercom set <popuplevel|minlevel|cooldown|echotape> <value>",d.dim)
U("  popuplevel <sev>   interrupt with a message box at this and above",d.dim)
U("  minlevel   <sev>   ignore anything quieter than this",d.dim)
U("  cooldown   <secs>  minimum quiet between message boxes",d.dim)
U("  echotape   on|off  also play received cues on this box's tape",d.dim)return end;as=as:lower()
if as=="popuplevel"or as=="minlevel"then ar=an(ar)if
not ar then return end
at[as=="popuplevel"and"popupLevel"or"minLevel"]=ar elseif as=="cooldown"then local aw=tonumber(ar)if not aw or aw<0 or aw>3600 then
U("cooldown: 0-3600 seconds",d.error)return end;at.popupCooldown=aw elseif
as=="echotape"then ar=tostring(ar):lower()
local aw=ar=="on"or ar=="true"or ar=="1"
if
not aw and ar~="off"and ar~="false"and ar~="0"then U("echotape: on or off",d.error)return end;at.echoToTape=aw else
U("Unknown setting: "..as,d.error)return end;local au,av=ai.saveCfg(at,am)
if au then U("Saved.",d.highlight)else U("Save failed: "..
tostring(av),d.error)end else
U("Usage: intercom [status|cues|cue|say|play|test|log|set] ...",d.title)
U("  intercom say \"text\" [--severity <lvl>]  announce text right now",d.dim)
U("  intercom play <cue>                      play a tape cue AND announce it",d.dim)
U("  intercom test <cue>                      play it here only, to check it",d.dim)
U("  intercom cues                            what's catalogued on the tape",d.dim)
U("  intercom cue add|rm <name> ...           change that list (admin)",d.dim)
U("  intercom log [N]                         what this box has heard",d.dim)
U("  intercom set <key> <value>               receive policy (admin)",d.dim)end end
b.mail=function(ah,U)local al,ai=pcall(require,"mail")
if
not al or type(ai)~="table"or not ai.send then
U("Mail is an add-on and isn't installed on this machine.",d.error)
U("Install it from the Optional Utilities disk:  pkg install mail",d.dim)
U("(then `service start mail` so this box can RECEIVE mail)",d.dim)return end;if not ai.available()then
U("Mail unavailable (no network hardware?)",d.error)return end;ai.tick()
local ak=a.who or"user"local aj=ah[1]
if a.isCLI and(aj=="ui"or aj=="tui")then
local an,am=pcall(require,"mailui")
if an and type(am)=="table"and am.run then
am.run({display=f,event=s,me=ak,aliases=k and k.aliases})if c.drawAll then c.drawAll()end;return end;if v.needsTabs(a,U,"mail")then return end end
if not aj or aj=="ui"or aj=="tui"then
local an,am=pcall(a.isCLI and error or require,"mailapp")if an and am and am.open then am.open(a)return end end
if not ai.running()then
U("Note: the mail service is stopped — this box won't RECEIVE mail.",d.warning)
U("      Start it with:  service start mail",d.dim)end
if aj=="send"then local ao=ah[2]if not ao then
U("Usage: mail send <peer|alias|user@peer|*> [subject] [body...]",d.dim)return end
local aq,ar=ai.resolveRecipient(ao,
k and k.aliases and k.aliases.resolve)local as=ah[3]or""local am;if ah[4]then am=table.concat(ah," ",4)elseif i then
am=i("Body: ",200)end
if not am then U("Cancelled",d.dim)return end
local ap,an=ai.send({to=aq,user=ar,fromUser=ak,subject=as,body=am})
if ap then
U("Queued "..tostring(ap):sub(1,18)..
(an and"  (sealed)"or"  (PLAINTEXT bulletin)"),
an and d.highlight or d.warning)else
U("Send failed: "..tostring(an),d.error)end elseif aj=="read"then local an=tonumber(ah[2])local ao,ap=ai.inboxBox(ak)if not ao then
U(tostring(ap),d.error)return end;local am=an and ao:get(an)
if not am then U("No message #"..
tostring(ah[2]),d.error)return end;ao:markRead(an)
U(string.rep("-",math.min(a.W,50)),d.dim)
U("From:    "..

(am.fromUser and(am.fromUser.." @ ")or"")..tostring(am.from):sub(1,12),d.fg)
U("Subject: "..
(am.subject~=""and am.subject or"(no subject)")..
(ai.strayNote and ai.strayNote(am,ak)or""),d.title)if not am.readable then
U("[sealed - no shared secret to open this]",d.warning)end
U(string.rep("-",math.min(a.W,50)),d.dim)for aq in
(tostring(am.body).."\n"):gmatch("(.-)\n")do U(aq,d.fg)end elseif
aj=="delete"or aj=="rm"then local am=tonumber(ah[2])local ao,aq=ai.inboxBox(ak)if not ao then
U(tostring(aq),d.error)return end;local ap,an;if am then ap,an=ao:delete(am)end;if
ap then U("Deleted #"..am,d.highlight)elseif an then
U("Not deleted: "..tostring(an),d.error)else
U("No message #"..tostring(ah[2]),d.error)end elseif aj and not
({list=1,ls=1,inbox=1,ui=1,tui=1})[aj]then
U("Usage: mail [ui | send <to> [subject] [body...] | list | read <n> | delete <n>]",d.warning)else local am,ao=ai.inbox(ak)
if not am then U(tostring(ao),d.error)return end
if#am==0 then U("(inbox empty)",d.dim)else
U("Inbox for "..ak..":",d.title)for aq,ap in ipairs(am)do
U(ai.inboxRow(ap,aq,a.W-1),ap.read and d.dim or d.fg)end end;local an=ai.pending()if an and an>0 then
U(an.." outbound awaiting delivery",d.dim)end
U("Commands: mail send <peer> [subj] [body] | read <n> | delete <n>",d.dim)end end
b.rbmk=function(ah,U)local aj,ai=pcall(require,"rbmk-cmd")
if
not aj or type(ai)~="table"or not ai.run then
U("The RBMK controller add-on isn't installed on this machine.",d.error)
U("Install it from the Optional Utilities disk:  pkg install rbmk-control",d.dim)
U("Then:  rbmk survey   (identifies the console's real API)",d.dim)return end;local ak,al=pcall(require,"kernel.screen")
ai.run(ah,U,{display=f,event=s,screen=ak and al or nil,session=v.sessionOf(a)})end
b.robot=function(ah,U)local ak,ai=pcall(require,"peripheral.robot")if not ak then
U("No robot module",d.error)return end;if not ai.available()then
U("Not a robot.  [E-701 ERR_NO_DEVICE]",d.error)return end;local aj=ah[1]
if aj=="forward"or
aj=="fwd"then local al,am=ai.forward()
U(al and"Moved forward"or tostring(am),
al and d.highlight or d.error)elseif aj=="back"then local al,am=ai.back()
U(al and"Moved back"or tostring(am),al and
d.highlight or d.error)elseif aj=="up"then local al,am=ai.up()
U(al and"Moved up"or tostring(am),
al and d.highlight or d.error)elseif aj=="down"then local al,am=ai.down()
U(al and"Moved down"or tostring(am),al and
d.highlight or d.error)elseif aj=="left"then ai.turnLeft()U("Turned left",d.highlight)elseif
aj=="right"then ai.turnRight()U("Turned right",d.highlight)elseif aj=="swing"then
local al,am=ai.swing(ah[2])
U(al and"Swing!"or tostring(am),al and d.highlight or d.error)elseif aj=="use"then local al,am=ai.use(ah[2])
U(al and"Used!"or tostring(am),al and
d.highlight or d.error)elseif aj=="detect"then local al,am=ai.detect(ah[2])
U(
al and"Block: "..tostring(am)or"Nothing",d.fg)elseif aj=="inv"then local al=ai.inventory()if al then
for an,am in ipairs(al)do if am.count>0 then
U(string.format(" [%2d] %dx %s",am.slot,am.count,
am.name or"?"),d.fg)end end end else
U("Usage: robot <forward|back|up|down|left|right|swing|use|detect|inv>",d.dim)end end
b.inventory=function(ah,U)local ak,ai=pcall(require,"peripheral.inventory")if not ak then
U("No inventory module",d.error)return end;if not ai.available()then
U("No inventory controller or transposer is attached.  [E-701 ERR_NO_DEVICE]",d.error)return end
if not ah[1]then
local an=ai.sides()if#an==0 then
U("Nothing beside the "..
tostring(ai.getMode and ai.getMode()or"controller").." has an inventory.",d.warning)return end
local ao=b.inventory
for aq,ap in ipairs(an)do if aq>1 then U("",d.fg)end
U(string.format("%s (%d slots):",ap.name,ap.size),d.dim)ao({tostring(ap.side)},U)end;return end;local al=tonumber(ah[1])or ah[1]local aj,am=ai.list(al)
if aj then
local an=24;for aq,ap in ipairs(aj)do if ap.count>0 then
an=math.max(an,# (ap.name or"?"))end end
an=math.min(an,math.max(24,(
tonumber(a.W)or 80)-14))
local function ao(ap)if#ap<=an then return ap end;return ap:sub(1,an-1).."~"end
U(string.format(" %-4s %-"..an.."s %s","Slot","Item","Count"),d.title)
for aq,ap in ipairs(aj)do if ap.count>0 then
U(string.format(" %-4d %-"..an.."s %d",ap.slot,ao(ap.name or"?"),ap.count),d.fg)end end else
U("Cannot read inventory: "..tostring(am or"unknown reason"),d.error)end end;b.inv=b.inventory
b.component=function(ah,U)if not h(U)then return end
if not ah[1]then
U("Usage: component <type> [method] [args...]",d.dim)
U("  component list            List all component types",d.dim)
U("  component gpu             Show GPU methods",d.dim)
U("  component gpu getDepth    Call gpu.getDepth()",d.dim)
U("  component reload-caps     Reload the cap configs (see below)",d.dim)return end
if ah[1]=="reload-caps"then local ao,an=pcall(require,O)if not ao or
not an.reloadComponentConfig then
U("Sandbox doesn't support reload-caps",d.error)return end
local ap,aq=an.reloadComponentConfig()local ak,al=0,0;for as in pairs(ap or{})do ak=ak+1 end
for as in pairs(aq or{})do al=al+1 end
U(string.format("Reloaded: %d extra base, %d extra gated types",ak,al),d.highlight)local ar,am=pcall(require,N)
if ar and am and am.reloadCapConfig then
local au,av=am.reloadCapConfig()local as,at=0,0;for aw in pairs(au or{})do as=as+1 end;for aw,ax in pairs(av or{})do for az in pairs(ax)do at=
at+1 end;local ay=aw end
U(string.format("Reloaded: %d extra package caps, %d denials",as,at),d.highlight)if as>0 or at>0 then
U("Packages already loaded this boot keep their old caps.",d.dim)end end;return end
if ah[1]=="list"then local ak={}for am,al in w.list()do if not ak[al]then ak[al]=0 end
ak[al]=ak[al]+1 end;for al,am in pairs(ak)do
U(string.format("  %-20s x%d",al,am),d.fg)end;return end;if not n(U)then return end;local ai=ah[1]
local aj=w.proxy(w.list(ai)()or"")
if not aj then U("No component: "..ai,d.error)return end
if not ah[2]then local ak={}
for am,al in pairs(aj)do
local an=type(al)=="table"and getmetatable(al)
if type(al)=="function"or
(type(an)=="table"and an.__call)then ak[#ak+1]=am end end;table.sort(ak)
for am,al in ipairs(ak)do U("  "..al.."()",d.fg)end else
if
ai=="eeprom"and(ah[2]=="set"or ah[2]=="setData"or
ah[2]=="makeReadonly")then
U("Denied: use the 'flash' command to write EEPROM",d.error)return end;local am=aj[ah[2]]if not am then
U("Unknown method: "..ah[2],d.error)return end;local ak={}
for an=3,#ah do local ao=ah[an]
if ao=="true"then
ak[#ak+1]=true elseif ao=="false"then ak[#ak+1]=false elseif tonumber(ao)then ak[#ak+1]=tonumber(ao)else ak[
#ak+1]=ao end end
local al=table.pack(pcall(am,table.unpack(ak)))
if al[1]then
for an=2,al.n do U("  "..tostring(al[an]),d.fg)end else U(F..tostring(al[2]),d.error)end end end
b.internet=function(ah,U)local ak,aj=pcall(require,"kernel.internet")if not ak or not aj then
U("internet module unavailable",d.error)return end
local ai=(ah[1]or y):lower()
if ai==y then local al=aj.status()
if not al.present then
U("No internet card installed.",d.warning)
U("An Internet Card goes in a card slot; the machine needs no",d.dim)
U("other change. TOS uses it for 'pkg fetch' and nothing else",d.dim)
U("unless a package asks for the 'internet' capability.",d.dim)return end
U("Internet card "..tostring(al.addr),d.title)
U("  HTTP:    "..
(al.http and"available"or"DISABLED by the server"),al.http and d.highlight or d.warning)
U("  TCP:     "..
(al.tcp and"available"or"disabled by the server"),al.tcp and d.fg or d.dim)
U("  Machine: "..
(al.enabled and"enabled"or"DISABLED (config: internet)"),al.enabled and d.highlight or d.warning)
if al.reason then U("  -> "..al.reason,d.warning)end
if not al.http and al.present then U("",d.dim)
U("HTTP is switched off in the SERVER's OpenComputers config,",d.dim)
U("not in TOS. Only the server owner can change it.",d.dim)end elseif ai=="on"or ai=="off"then if not h(U)then return end
local am,al=pcall(require,"kernel.config")
if not am then U("config unavailable",d.error)return end;al.set("internet",ai=="on")local an,ao=v.saveConfig(al)
U(
"Internet access "..
(ai=="on"and"enabled"or"disabled").." on this machine.",d.highlight)if not an then U(ao,d.warning)end elseif ai=="get"then if not ah[2]then
U("Usage: internet get <url>",d.dim)return end;local al,ao,am=aj.get(ah[2])if not al then
U(tostring(ao),d.error)return end
U(string.format("%d bytes%s",#al,
(am and am.status)and("  (HTTP "..
tostring(am.status)..")")or""),d.dim)local an=0
for ap in al:gmatch("([^\n]*)\n?")do
if an>=20 then U("... (truncated)",d.dim)break end;U(ap,d.fg)an=an+1 end else
U("Usage: internet [status|get <url>|on|off]",d.dim)end end
b.compat=function(ah,U)local ai,aj=pcall(require,"compat")if not ai then
U("Compat layer not loaded",d.error)return end;local ak=aj.list()
U(" OpenOS Compatibility Layer",d.title)
U(string.format(" %-16s %s","Module",K),d.dim)for am,al in ipairs(ak)do
U(string.format(" %-16s %s",al.name,al.loaded and"loaded"or"not loaded"),
al.loaded and d.highlight or d.dim)end end
b.disk=function(ah,U)local ai=ah[1]
if not ai or ai=="list"then
local aj=e.mounts and e.mounts()or nil
if aj and type(aj)=="table"and#aj>0 then local ak={}
for am,al in ipairs(aj)do if
al.mountPoint~="/"then ak[#ak+1]=al end end
if#ak==0 then U(G,d.dim)else local al,am=16,10
for ap,ao in ipairs(ak)do
al=math.max(al,#ao.mountPoint)am=math.max(am,# (ao.label or""))end;local an=" %-"..al.."s %-"..am.."s %s"
U(string.format(an,"Mount","Label",K),d.title)U(string.rep("-",al+am+16),d.dim)
for ap,ao in
ipairs(ak)do local aq=ao.mountPoint;local ar=v.classifyDisk(e,aq)
U(string.format(an,aq,ao.label or"",ar.desc),
ar.kind~="data"and d.highlight or d.fg)end end elseif e.exists("/mnt")then local ak=e.list("/mnt")
if ak and#ak==0 then U(G,d.dim)elseif ak then local al=16;for ao,an in
ipairs(ak)do
al=math.max(al,# ("/mnt/"..an:gsub("/$","")))end
local am=" %-"..al.."s %-8s %s"
U(string.format(am,"Mount","Type",K),d.title)U(string.rep("-",al+26),d.dim)
for ao,an in ipairs(ak)do local ap="/mnt/"..
an:gsub("/$","")local aq=v.classifyDisk(e,ap)
U(string.format(am,ap,"disk",aq.desc),
aq.kind~="data"and d.highlight or d.fg)end else U(G,d.dim)end else U(G,d.dim)end
do local al,ak={},0;for an,am in ipairs(e.mounts and e.mounts()or{})do al[
am.address or""]=true end;for am in
w.list("drive",true)do if not al[am]then ak=ak+1 end end
if ak>0 then
U("",d.dim)
U(ak.." unmanaged (raw) drive(s) attached — not filesystems, so",d.warning)
U("they cannot appear above until formatted and mounted.",d.dim)
U("  drive list          see them, with address and capacity",d.dim)
U("  drive format <addr> make one a TBFS filesystem",d.dim)end end
U("disk info <mnt> for details  ·  df for space  ·  jbod to pool disks",d.dim)elseif ai=="info"then if not ah[2]then
U("Usage: disk info <mount-point>",d.dim)return end;local am=v.findMount(a,ah[2])
local aj=am and
am.mountPoint or e.normalize(ah[2])
if not e.exists(aj)or not e.isDirectory(aj)then U(
"Not a valid mount point: "..aj,d.error)return end;local al=e.spaceTotal(aj)local an=e.spaceFree(aj)
U(" Mount: "..aj,d.title)if al and al>0 then
U(string.format(" Space: %dK free / %dK total",math.floor(an/1024),math.floor(al/1024)),d.fg)end
local ak=v.classifyDisk(e,aj)
U(" Contains: "..ak.desc,ak.kind~="data"and d.highlight or d.dim)if ak.hint then U("   -> "..ak.hint,d.dim)end elseif ai==
"install"then
U("'disk install' folded into the package manager:",d.warning)
U("  pkg install              scan all mounts, confirm per package",d.dim)
U("  pkg install <mnt>        install one specific directory",d.dim)elseif ai=="export"then
U("'disk export' was removed with the legacy module system.",d.warning)
U("To build an install disk for add-ons, use the Optional Utilities",d.dim)
U("builder: TOS-Extras/build/build-disk.lua.",d.dim)
U("For a full TOS image, use 'deploy <mount>' instead.",d.dim)elseif ai=="eject"then if not ah[2]then
U("Usage: disk eject <mount-point>",d.dim)return end;local aj=v.findMount(a,ah[2])
local ak=aj and
aj.mountPoint or e.normalize(ah[2])local al,am=e.unmount(ak)if al then
U("Ejected: "..ak,d.highlight)else
U("Eject failed: "..tostring(am),d.error)end else
U("Usage: disk [list|info <mnt>|eject <mnt>]",d.dim)
U("  Removable disks + what's on them.  Install packages: 'pkg'.",d.dim)
U("  Pool several disks into one: 'jbod'.   Free space per mount: 'df'.",d.dim)end end
local function r()local ah,U
return
function()local ai=o.uptime and o.uptime()or 0
if not U or
ai-U>3600 then U=ai;local aj=_G._TOS and _G._TOS.fs;ah=aj and aj.hostTime and
aj.hostTime()end;return ah and math.floor(ah+ai-U)or 0 end end
b.drive=function(ah,U)local ai=ah[1]local function ak()local an,ao=pcall(require,"blockfs")
return an and ao or nil end
if
tostring(ah[2]or""):sub(1,2)=="--"then ah={ai,"",table.unpack(ah,2)}end
if not ai or ai=="list"then
U("Unmanaged drives (raw block devices):",d.title)local an,ao=0,ak()
for ap in w.list("drive",true)do local ar,aq=pcall(w.proxy,ap)
if ar and aq then
an=an+1
local ax=(aq.getSectorSize and aq.getSectorSize())or 0
local ay=(aq.getCapacity and aq.getCapacity())or 0
local az=(aq.getPlatterCount and aq.getPlatterCount())or 1;local as=ao and ao.stats(aq)
local aw=not as and q(aq)or"unformatted"
local au=
as and
string.format('TBFS "%s"  %s used  %d%% frag',as.label,g(as.usedBlocks*as.sectorSize),math.floor(
as.fragmentation*100+0.5))or
aw:find("^nothing in")and"unformatted"or"holds "..aw;local av=l(ap)
if av then au=au..
(av=="/"and"  (TOS runs from it)"or"  at "..av)end
U(string.format("  %s  %s  %dB/sector  %d platter(s)  %s",ap:sub(1,8).."...",g(ay),ax,az,au),d.fg)end end
if an==0 then U("  (none attached)",d.dim)
U("  Managed disks appear under 'disk' / 'df'; this is for raw drives.",d.dim)elseif not ao then
U("  Install 'blockfs' to format/mount them:  pkg install blockfs",d.dim)else
U("  format | mount | check [--repair] | defrag [--if-over N] | read | write",d.dim)end;return end
if ai=="info"then local an,ao=m(ah[2])
if not an then U(tostring(ao),d.error)return end;U(E..ao:sub(1,8).."...",d.title)
U(string.format("  capacity   %s",g((
an.getCapacity and an.getCapacity())or 0)),d.fg)
U(string.format("  sector     %d bytes",
(an.getSectorSize and an.getSectorSize())or 0),d.fg)
U(string.format("  platters   %d",
(an.getPlatterCount and an.getPlatterCount())or 1),d.fg)local ap=ak()
if ap then local aq=ap.stats(an)
if aq then
U("  TBFS volume:",d.highlight)
U(string.format('    label "%s"   %s / %s used   %d file(s), %d dir(s)',aq.label,g(aq.usedBlocks*aq.sectorSize),g(
aq.dataBlocks*aq.sectorSize),aq.files,aq.dirs),d.fg)
U(string.format("    fragmentation %d%%   %s",math.floor(aq.fragmentation*100+0.5),
aq.clean and"clean"or"DIRTY (mounted or unclean)"),d.fg)else
U("  Not a TBFS volume. It holds "..
(q(an)or"something unreadable")..".",d.dim)end else
U("  It holds ".. (q(an)or"something unreadable")..".",d.dim)
U("  (install 'blockfs' to format or mount it)",d.dim)end;return end;local aj=ak()if not aj then
U("The 'blockfs' package is required:  pkg install blockfs",d.error)return end
local function am(an)local ao,ap={},false
for au,at in ipairs(e.mounts and
e.mounts()or{})do
if at.mountPoint==an then if
at.openFiles==nil then ap=true elseif at.openFiles>0 then
ao[#ao+1]=string.format("%d open file handle(s)",at.openFiles)end end end
local aq=(an:sub(-1)=="/")and an or(an.."/")
local ar,as=pcall(function()return t and t.list and t.list()or{}end)
for au,at in ipairs(ar and as or{})do local av=at.cwd
if type(av)==x and(av==an or
av:sub(1,#aq)==aq)then
ao[#ao+1]=string.format("%s (pid %s) is in %s",tostring(
at.name or"?"),tostring(at.pid or"?"),av)end end;return ao,ap end
local function al(an,aq,ao,ap)local ar=l(an)if not ar then return ap()end;local as,aw=am(ar)
if#as>0 or aw then
local aD=
(#as>0)and(
"\n  "..table.concat(as,"\n  "))or"\n  (the driver cannot say what is open)"
local aC=string.format("'%s' has to take %s out of the mount table while it works.\n"..
"Something is using it right now:%s\n\n"..
"Continuing will pull the volume out from under it. It is\n".."remounted at %s afterwards.",ao,ar,aD,ar)local aB
if j then
aB=j(aC,{title="Unmount "..ar.."?",severity=M,yes="Unmount and continue",no=J})else U(aC,d.warning)
local aE=i and
i("Unmount "..ar.." and continue? [y/N]: ",4)or"n"aB=(aE or""):lower()=="y"end;if not aB then
U("Cancelled; the drive is still mounted.",d.dim)return false end else
U(string.format("Nothing is using %s — unmounting for the %s.",ar,ao),d.dim)end;local at=v.sessionOf(a)local ax,ay=e.unmount(ar,at)if ax==false then
U("Could not unmount "..ar..
": "..tostring(ay or"?"),d.error)return false end;local az,au=pcall(ap)
local av,aA=aj.mount(aq,{now=r()})
if av then local aB,aC=e.mount(ar,av,at)
if aB==false then
U("Remount FAILED at "..ar..
": "..tostring(aC or"?"),d.error)
U("  Mount it by hand:  drive mount "..an:sub(1,8).." "..ar,d.dim)else U("Remounted at "..ar..".",d.dim)pcall(p)end else
U("Remount FAILED ("..tostring(aA).."); the drive is detached.",d.error)
U("  Mount it by hand:  drive mount "..an:sub(1,8).." "..ar,d.dim)end;if not az then error(au,0)end;return au end
if ai=="unmount"or ai=="umount"then if not h(U)then return end
local ap,an=m(ah[2])if not ap then U(tostring(an),d.error)return end
local ao=l(an)if not ao then
U(E..an:sub(1,8).."... is not mounted.",d.dim)return end;local aq=v.sessionOf(a)
local ar,as=e.unmount(ao,aq)if ar==false then
U(tostring(as or"unmount failed"),d.error)return end
U("Unmounted "..ao.." (volume marked clean).",d.highlight)pcall(p)return end
if ai=="format"then if not h(U)then return end;local ao,an=m(ah[2])if not ao then
U(tostring(an),d.error)return end;if u(an,U)then return end;local ar=ah[3]or
("disk"..an:sub(1,4))local ap=q(ao,aj)local aq
if j then
aq=j("Format drive "..
an:sub(1,8)..

"... as TBFS?"..
"\n\n"..
(ap and("It holds "..ap..".\n")or"")..
"Every file on it is destroyed. There is no undo and no\n".."recovery tool in TOS that can bring it back.",{title="Format drive",severity=M,yes="Format",no=J})else if ap then
U(E..an:sub(1,8).."... holds "..ap..".",d.warning)end
local as=
i and i("FORMAT "..
an:sub(1,8).."... as TBFS? destroys all data [y/N]: ",4)or"n"aq=(as or""):lower()=="y"end;if not aq then U("Cancelled.",d.dim)return end
al(an,ao,"format",function()
local as,at=aj.format(ao,{label=ar,now=r()})if as then
U('Formatted as TBFS "'..ar..'".',d.highlight)else
U("Format failed: "..tostring(at),d.error)end end)if not l(an)then
U("Mount it with: drive mount "..an:sub(1,8),d.dim)end;return end
if ai=="mount"then if not h(U)then return end;local aq,ap=m(ah[2])if not aq then
U(tostring(ap),d.error)return end;local ar=aj.stats(aq)
local ao,au=aj.mount(aq,{now=r()})if not ao then
U("Mount failed: "..tostring(au),d.error)return end
local av=v.safeMountName(ao.getLabel and ao.getLabel(),ap)local an=ah[3]or("/mnt/"..av)if an:sub(1,1)~="/"then
an="/mnt/"..an end;if not e.exists("/mnt")then
pcall(e.makeDirectory,"/mnt")end;if not e.exists(an)then
pcall(e.makeDirectory,an)end;local aw=v.sessionOf(a)
local ax,ay=e.mount(an,ao,aw)if ax==false then
U(tostring(ay or"mount failed"),d.error)return end
local at=ao.isReadOnly and ao.isReadOnly()
U("Mounted TBFS at "..an..
(at and", to read only: the drive is locked"or""),d.highlight)
if ar and not ar.clean and not at then
U(
"  It was not unmounted cleanly, as after a power cut. To look it over: drive check "..ap:sub(1,8).." --repair",d.warning)end;local as=ar
if as and as.fragmentation>0.30 then
U(string.format("  Note: %d%% fragmented — 'drive defrag %s' to compact.",math.floor(
as.fragmentation*100+0.5),ap:sub(1,8)),d.warning)end;pcall(p)return end
if ai=="check"or ai=="fsck"then if not h(U)then return end;local ap,ao=m(ah[2])if
not ap then U(tostring(ao),d.error)return end;local aq=
ah[3]=="--repair"or ah[3]=="-r"
if aq and u(ao,U)then return end;local an
if aq then
local as=al(ao,ap,"check --repair",function()an=aj.check(ap,{repair=true,yield=A})end)if as==false then return end else
an=aj.check(ap,{repair=false,yield=A})end
if not an then U("Not a TBFS volume.",d.error)return end;local ar=l(ao)
if ar and not aq then local as={}
for au,at in ipairs(an.problems)do if
at~="volume was not cleanly unmounted"then as[#as+1]=at end end;an.problems=as;an.ok=(#as==0)
U("(mounted at "..
ar..": the dirty flag is expected and not counted)",d.dim)end
if an.ok then U("TBFS clean: no problems.",d.highlight)else
U((an.repaired and
"Repaired. Findings:"or"Problems found:"),
an.repaired and d.highlight or d.warning)
for at,as in ipairs(an.problems)do U("  - "..as,d.dim)end;if not aq and not an.ok then
U("  Run 'drive check "..ao:sub(1,8).." --repair' to fix.",d.dim)end end;return end
if ai=="defrag"then if not h(U)then return end;local ao,ap=m(ah[2])if not ao then
U(tostring(ap),d.error)return end;local an=nil
if ah[3]then
an=ah[3]=="--if-over"and tonumber(ah[4])if not an or ah[5]then
U("Usage: drive defrag <addr> [--if-over <percent>]",d.error)return end end
if an then local aq=aj.stats(ao)
if
aq and(aq.fragmentation*100)<an then
U(string.format("Fragmentation %d%% below %d%% — skipped.",math.floor(aq.fragmentation*100+0.5),an),d.dim)return end end;if u(ap,U)then return end;U("Defragmenting...",d.title)
al(ap,ao,"defrag",function()
local aq,ar=aj.defrag(ao,{now=r()})if not aq then
U("Defrag failed: "..tostring(ar),d.error)return end
U(string.format("Defragmented %d block(s): %d%% -> %d%% fragmented.",aq.moved,math.floor(
aq.before*100+0.5),math.floor(aq.after*100+0.5)),d.highlight)end)return end
if ai=="read"then if not h(U)then return end;local aq,ar=m(ah[2])if not aq then
U(tostring(ar),d.error)return end;local an=tonumber(ah[3])if not an then
U("Usage: drive read <addr> <sector>",d.dim)return end
local as,ao=pcall(aq.readSector,an+1)if not as then
U("Read failed: "..tostring(ao),d.error)return end;local ap={}for at=1,math.min(64,# (ao or""))
do
ap[#ap+1]=string.format("%02X",(ao):byte(at))end
U("Sector "..an.." (first 64 bytes):",d.title)U("  "..table.concat(ap," "),d.dim)
return end
if ai=="write"then if not h(U)then return end
U("'drive write' is intentionally not exposed as a one-liner (a stray",d.warning)
U("sector write corrupts a filesystem). Use the blockfs API from 'lua'",d.dim)
U("for deliberate raw writes. Format/mount/defrag cover normal use.",d.dim)return end
U("Usage: drive [list | info <addr> | format <addr> [label] | mount <addr> [path]",d.dim)
U("             | unmount <addr> | check <addr> [--repair] | defrag <addr> [--if-over N]",d.dim)
U("             | read <addr> <sec>]   (format/repair/defrag need the drive unmounted)",d.dim)end
b.tape=function(ah,U)local aj,ai=pcall(require,N)
if aj and ai and ai.getCommand then
local ak=ai.getCommand("tape",a.cwd)if ak then ak(ah,U)return end
if ai.info and ai.info("tape")then
U("The tape package is installed but not enabled.",d.warning)U("Enable it with:  pkg enable tape",d.highlight)
return end end;U("Tape Storage",d.title)U("",d.fg)
U("The 'tape' package isn't installed. To use Computronics tapes:",d.fg)U("",d.fg)
U(" Install from the Optional Utilities disk:",d.highlight)
U("    pkg install              (with the disk inserted)",d.dim)U("  or, if it's in a configured repo:",d.dim)
U("    pkg install tape",d.dim)U("",d.fg)
U(" Build your own: a /usr/modules/<name>/init.lua returning",d.dim)
U("   { commands = { tape = function(args, o) ... end } }",d.dim)
U(" plus a package.lua manifest (kind=\"command\"). See the TOS Manual.",d.dim)end
local function V(ah,U)if#U==0 then return end
ah(string.format("%d of TOS's files %s not on this machine, so %s not on the new disk: %s%s",#U,
#U==1 and"is"or"are",#U==1 and"it is"or"they are",U[1],
#U>1 and" and others ('verify' lists them)."or"."),d.warning)end
b.deploy=function(ah,U)if not n(U)then return end
if ah[1]=="drive"then
local aM,av=pcall(require,"blockfs")
if not aM or not av then
U("Cannot deploy to a raw drive: TOS doesn't have the 'blockfs' package.",d.error)
U("blockfs is the filesystem that makes a raw drive usable + bootable.",d.dim)U("Install it first, then retry:",d.dim)
U("    pkg install blockfs",d.highlight)return end
local aI=e.exists("/usr/lib/blockfs.lua")and e.readFile("/usr/lib/blockfs.lua")
if not aI then
U("blockfs is loadable but /usr/lib/blockfs.lua is missing — reinstall it:",d.error)U("    pkg install blockfs",d.highlight)return end;local ax,aw=m(ah[2])
if not ax then U(tostring(aw),d.error)return end;if u(aw,U)then return end;if l(aw)then
U("That drive is in use at "..l(aw)..
". Take it out first: drive unmount "..aw:sub(1,8),d.error)return end
local aD=av.bootBlob(aI)local aE=#aD+4096;local az={}
local aN,aJ=pcall(require,"system_manifest")
if aN and type(aJ)=="table"then for aT,aS in ipairs(aJ)do
if type(aS)=="table"and
type(aS.path)==x then az[#az+1]=aS.path end end end;if#az==0 then
U("system_manifest not loadable — aborting.",d.error)return end;local aF=nil
if av.plan and av.blocksFor then
local aS,aW=av.plan(ax,{bootBytes=aE})if not aS then
U("This drive cannot hold TOS: "..tostring(aW)..". Nothing was erased.",d.error)return end
local function aX(aY)local aZ,a_=0,1
local bb,bc={["/"]=0},{}
local function bd(be,bf)bb[be]=(bb[be]or 0)+5+#bf end;local function ba(be)local bf=be:match(H)return
(bf==nil or bf=="")and"/"or bf end
for bf,be in ipairs(az)do
local bh,bi=pcall(e.size,be)aZ=aZ+
av.blocksFor((bh and tonumber(bi))or 0,aY)a_=a_+1
bd(ba(be),be:match("([^/]+)$"))local bg=ba(be)while bg~="/"and not bc[bg]do bc[bg]=true;a_=a_+1
bd(ba(bg),bg:match("([^/]+)$"))bg=ba(bg)end end
for bf,be in pairs(bb)do aZ=aZ+av.blocksFor(be,aY)end;return aZ,a_ end;local aU,aT=aX(aS.ss)
if aT>aS.inodeCount then local aZ=math.ceil(aT*1.25)
aF=math.max(512,math.floor(
aS.ss*aS.totalBlocks/aZ))local aY=av.plan(ax,{bootBytes=aE,inodeRatio=aF})
if not aY or
aY.inodeCount<aT then
U(string.format("TOS needs %d inodes and this drive cannot hold that many. ".."Nothing was erased.",aT),d.error)return end
U(string.format("Sizing the inode table for this install: %d inodes (the default ".."would give %d, and TOS needs %d).",aY.inodeCount,aS.inodeCount,aT),d.dim)aS=aY end
if aU>aS.dataBlocks then
U(string.format("TOS will not fit on this drive: it needs %s, and the drive holds "..
"%s once the boot region and metadata are laid out.  [E-306 ERR_DRIVE_TOO_SMALL]",g(
aU*aS.ss),g(aS.dataBlocks*aS.ss)),d.error)
U("Nothing was erased. Use a larger drive, or a managed disk: deploy <mount-point>",d.dim)return end;local aV=(aS.dataBlocks-aU)*aS.ss
U(string.format("Fits: %s of %s, leaving %s spare; %d of %d inodes.",g(
aU*aS.ss),g(aS.dataBlocks*aS.ss),g(aV),aT,aS.inodeCount),d.dim)if aV<64*1024 then
U("Under 64 KB will be free after the install — logs, trash and swap fill that fast.",d.warning)end else
U("(This blockfs cannot check capacity before erasing — 'pkg upgrade blockfs' adds it.)",d.warning)end;local aG;local aA=q(ax,av)
if j then
aG=j("Install TOS onto raw drive "..
aw:sub(1,8)..
"...?".."\n\n"..
(aA and
("It holds "..aA..".\n")or"")..
"The drive is erased and reformatted as bootable TBFS.\n".."Anything on it now is gone.",{title="Erase and install",severity=M,yes="Erase",no=J})else if aA then
U(E..aw:sub(1,8).."... holds "..aA..".",d.warning)end
local aS=
i and i("Install TOS onto raw drive "..
aw:sub(1,8).."...? ERASES it [y/N]: ",4)or"n"aG=(aS or""):lower()=="y"end;if not aG then U("Cancelled.",d.dim)return end;local aK=r()
U(
"Formatting "..aw:sub(1,8).."... as bootable TBFS...",d.title)
local aO,aP=av.format(ax,{label="tos",bootBytes=aE,now=aK,inodeRatio=aF})if not aO then
U("Format failed: "..tostring(aP).." (drive too small?)",d.error)return end
local ay,aQ=av.mount(ax,{now=aK})if not ay then
U("Mount failed: "..tostring(aQ),d.error)return end;local aB,aC,aH=0,0,{}
for aT,aS in ipairs(az)do A()
local aU=e.open(aS,"r")
if aU then local aX=aS:match(H)
if aX and aX~=""then local aZ=""for a_ in aX:gmatch("[^/]+")do
aZ=aZ.."/"..a_
if not ay.exists(aZ)then ay.makeDirectory(aZ)end end end;local aW=ay.open(aS,"w")local aV,aY=aW~=nil,0;while aV do local aZ=aU:read(4096)
if not aZ then break end;aY=aY+#aZ
aV=ay.write(aW,aZ)and true or false end
aV=aV and aY==e.size(aS)pcall(aU.close,aU)if aW then ay.close(aW)end;if aV then aB=aB+1 else
aC=aC+1;U("  FAIL "..aS,d.error)end else
aH[#aH+1]=aS end end;local aL,aR=av.writeBoot(ax,aD)ay.unmount()U("",d.fg)V(U,aH)
if
aL and aC==0 then
U(string.format("TBFS install written: %d files + boot blob (%s).",aB,g(#aD)),d.highlight)
U("The TOS BIOS boots TBFS drives directly. If this box runs an older",d.dim)
U("EEPROM, reflash first: 'flash <file>' with a release's bios.lua.",d.dim)
U("The disk also mounts like any volume: 'drive mount "..aw:sub(1,8).."'.",d.dim)else
U(string.format("Wrote %d files, %d failed; boot blob: %s.",aB,aC,aL and"ok"or
("FAILED ("..tostring(aR)..")")),d.error)end;return end;local ai=ah[1]
if not ai then
U("Usage: deploy <mount-point>   |   deploy drive <addr>  (raw disk, needs blockfs)",d.dim)
U("  Creates a TOS install disk on a mounted drive (Tier 2, 2 MB, or larger).",d.dim)U("  e.g. deploy /mnt/disk_ab12",d.dim)
U("  Insert the disk on another OpenOS computer and run:",d.dim)U("    # /mnt/<disk>/install.lua",d.dim)return end;local aq=v.findMount(a,ai)
ai=aq and aq.mountPoint or e.normalize(ai)
if#ai>1 and ai:sub(-1)=="/"then ai=ai:sub(1,-2)end
local at={"/","/tos","/etc","/var","/usr","/home","/root","/public"}
for aw,av in ipairs(at)do
if ai==av or ai:sub(1,#av+1)==av.."/"then
U(
"Refusing to deploy onto '"..ai.."' (would overwrite system).",d.error)
U("Deploy only to an external mount, such as a second drive under /mnt.",d.dim)return end end;if not e.exists(ai)or not e.isDirectory(ai)then
U(
"Target does not exist or is not a directory: "..ai,d.error)return end
U(
"Creating TOS install disk on "..ai.." ...",d.title)local an={}
do local ay,aw=pcall(require,"system_manifest")
local ax=function()return false end
if e.exists("/etc/stripped.cfg")then
local aA,az=pcall(require,"kernel.strip")if aA and type(az)=="table"then ax=az.isStripped end end;local av=0
if ay and type(aw)=="table"then
for aA,az in ipairs(aw)do
if type(az)=="table"and
type(az.path)==x then if
ax(az.path)and not e.exists(az.path)then av=av+1 else an[#an+1]=az.path end end end end;if av>0 then
U(string.format("  %d stripped file(s) are not copied (`strip list`).",av),d.dim)end
if#an==0 then
U("  WARN: system_manifest not loadable, using minimal file list",d.warning)
an={"/init.lua","/tos/kernel/init.lua","/tos/kernel/hal.lua","/tos/kernel/event.lua","/tos/kernel/process.lua","/tos/kernel/fs.lua","/tos/kernel/display.lua","/tos/kernel/log.lua","/tos/kernel/serialize.lua","/tos/shell/init.lua"}end end;local ar=512;local aj,as=0,{}local am={}for aw,av in ipairs(an)do am[#am+1]=av end;am[#am+
1]=D;am[#am+1]=B
for aw,av in ipairs(am)do
if e.exists(av)then
local az,aA=pcall(e.size,av)
aj=aj+ ((az and tonumber(aA))or 0)local ay=ai..av
if e.exists(ay)then local aB,aC=pcall(e.size,ay)aj=aj- (
(aB and tonumber(aC))or 0)else aj=aj+ar end;local ax=av:match(H)
while ax and ax~=""and not as[ax]do as[ax]=true;if not e.exists(ai..
ax)then aj=aj+ar end;ax=ax:match(H)end end end;local ao=e.spaceFree and e.spaceFree(ai)
if ao then
if aj>ao then
U(string.format(
"TOS will not fit on %s: it needs %s, and %s is free.  ".."[E-306 ERR_DRIVE_TOO_SMALL]",ai,g(aj),g(ao)),d.error)
U("Nothing was copied. A Tier 2 drive (2 MB) holds an install disk; a floppy ".."(512 KB) does not.",d.dim)return end
U(string.format(" Needs %s; %s free on the target",g(math.max(0,aj)),g(ao)),d.dim)end
local au={"/tos/","/tos/kernel/","/tos/kernel/net/","/tos/shell/","/tos/compat/","/tos/peripheral/"}for aw,av in ipairs(au)do e.makeDirectory(ai..av)end
local ak,al,ap=0,0,{}
for aw,av in ipairs(an)do
if e.exists(av)then local ax,ay=e.copy(av,ai..av)if ax then ak=ak+1 else
U("  FAIL "..av..": "..
tostring(ay),d.error)al=al+1 end else ap[#ap+1]=av end end
if e.exists(D)then if e.copy(D,ai..D)then ak=ak+1 else al=al+1 end end
if e.exists(B)then
do local av,aw=e.copy(B,ai..B)
if av then ak=ak+1
U("  Copied install.lua (automated installer)",d.highlight)else
U("  FAIL writing install.lua: "..tostring(aw),d.error)al=al+1 end end else
U("  WARNING: /install.lua not found on boot drive",d.error)
U("  The install disk will not have an automated installer.",d.dim)end;U("",d.fg)V(U,ap)
if al==0 then
U("Install disk created: "..ak.." files",d.highlight)U("",d.fg)
U("On the target machine (OpenOS), run:",d.dim)U("  # "..ai..B,d.fg)
U("Or insert the disk and run: /mnt/<disk>/install.lua",d.dim)else
U(ak.." files copied, "..al.." failed",d.error)end end
b.chat=function(ah,U)if v.needsTabs(a,U,"chat")then return end;if not k then
U(require(C).noNetwork(),d.error)return end
local aj,ai=pcall(require,"shell.panels.chatapp")if not aj then
U("Chat unavailable: "..tostring(ai),d.error)return end;ai.open(a)end
local function W(U)local aj,ah=pcall(require,C)if
aj and type(ah)=="table"and ah.resolvePeer then return ah.resolvePeer(U)end
local ai=_G._TOS and
_G._TOS.net and _G._TOS.net.aliases;if type(U)==x and ai and ai.resolve then local ak=ai.resolve(U)
if ak then return ak end end;return U end
local X={["fs.read"]=true,["fs.write"]=true,["compat.io"]=true,[L]=true,["load"]=true,["net"]=true,["peripheral.modem"]=true,["peripheral.redstone"]=true,["peripheral.robot"]=true,["peripheral.inventory"]=true,["peripheral.tape"]=true}
b.lua=function(ah,U)if not n(U)then return end
pcall(function()local av=require(I)if av and av.info then
av.info("repl",
"REPL session opened by "..tostring(a.who or"?"))end end)
if ah[1]then local ax=v.codeArg(a,ah,1)
pcall(function()local aD=require(I)if aD and aD.info then
aD.info("repl","["..tostring(
a.who or"?").."] "..ax:sub(1,120))end end)
local az=S{name="lua",caps=X,stdout=function(aD)U(aD,d.fg)end}local aA=require("shell.progenv").load
local aw,aB=aA(P..ax,"=lua",az)if not aw then aw,aB=aA(ax,"=lua",az)end;if not aw then
U(F..tostring(aB),d.error)return end;local av=table.pack(pcall(aw))
local aC,ay=pcall(require,O)
if not av[1]then if not
(aC and type(ay)=="table"and ay.exitStatus and
ay.exitStatus(av[2])~=nil)then
U(tostring(av[2]),d.error)end;return end
if av.n>1 then local aD={}
for aE=2,av.n do aD[#aD+1]=tostring(av[aE])end;U(table.concat(aD,"  "),d.highlight)end;return end;local ar=z.uptime()local aj,ak=a.W,a.H
f.fill(1,1,aj,ak," ",d.fg,d.bg)f.fill(1,1,aj,1," ",d.bar_fg,d.bar_bg)
f.set(1,1," Lua REPL  type 'exit' to quit",d.bar_fg,d.bar_bg)
f.set(1,1," Lua REPL  'exit' to quit | blank line runs/cancels a block",d.bar_fg,d.bar_bg)local ai=2;local al={}local ao=require("shell.panels.textcol")
local function an(av,aw)
for ax in
v.linesOf(tostring(av))do
for az,ay in ipairs(v.wrapLine(ax,aj))do if ai>ak-1 then local aA=f.getGpu()if aA and aA.copy then aA.copy(1,3,aj,
ak-3,0,-1)end
f.fill(1,ak-1,aj,1," ",d.fg,d.bg)ai=ak-1 end;f.set(1,ai,ay,
aw or d.fg,d.bg)ai=ai+1 end end end;local function as(av)
return type(av)==x and av:find("<eof>",1,true)~=nil end;local am={}local ap
local at,au=pcall(require,"shell.quitkey")local aq=false
while true do
if ai>ak-1 then
f.getGpu().copy(1,3,aj,ak-3,0,-1)f.fill(1,ak-1,aj,1," ",d.fg,d.bg)ai=ak-1 end;local ax=#am>0;local az=ax and">> "or"> "
f.fill(1,ai,aj,1," ",d.fg,d.bg)f.set(1,ai,az,d.highlight,d.bg)local av=""local aw=#al+1
local ay=#az+1
while true do f.fill(ay,ai,aj-ay+1,1," ",d.fg,d.bg)
local aC=ao.cells(av)
f.set(ay,ai,ao.slice(av,math.max(1,aC+ay+1-aj),aC).."_",d.fg,d.bg)local aD,aE,aB,aA=c.pullSignal()
if aD=="key_down"then
if at and au.is(aB,aA,true)then
aq=true;break elseif aA==28 then break elseif aA==14 then if#av>0 then
av=av:sub(1,ao.prevCol(av,#av+1)-1)end elseif aA==200 then
if aw>1 then aw=aw-1;av=al[aw]or""end elseif aA==208 then
if aw<#al then aw=aw+1;av=al[aw]or""else aw=#al+1;av=""end else av=av.. (ao.typed(aB)or"")end elseif aD=="clipboard"and type(aB)==x then
av=av..aB:gsub("\r","")local aF=av:find("\n",1,true)
if aF then av=av:gsub("\n"," ")end end end;ai=ai+1;if aq or
((av=="exit"or av=="quit")and not ax)then break end
if av==""and not ax then elseif
av==""and ax then am={}an("(cancelled)",d.dim)else am[#am+1]=av
local aA=table.concat(am,"\n")local aC,aD=load(P..aA,"=repl","t")if not aC then
aC,aD=load(aA,"=repl","t")end;if not aC and as(aD)then goto repl_continue end
am={}al[#al+1]=aA
pcall(function()local aG=require(I)if aG and aG.info then
aG.info("repl","["..

tostring(a.who or"?").."] "..aA:gsub("\n"," ; "):sub(1,120))end end)ap=ap or
S{name="repl",caps=X,stdout=function(aG)an(aG,d.fg)end}
local aE=require("shell.progenv").load;local aB,aF=aE(P..aA,"=repl",ap)
if not aB then aB,aF=aE(aA,"=repl",ap)end
if aB then local aI,aG=pcall(aB)local aJ,aH=pcall(require,O)
local aK=not aI and aJ and
type(aH)=="table"and aH.exitStatus and
aH.exitStatus(aG)~=nil;if aK then break end
if aI then
if aG~=nil then an(tostring(aG),d.highlight)end else an(tostring(aG),d.error)end else an(F..tostring(aF),d.error)end end::repl_continue::end
pcall(function()local av=require(I)if av and av.info then
av.info("repl",string.format("REPL session closed by %s (%.1fs, %d cmds)",tostring(
a.who or"?"),z.uptime()-ar,#al))end end)if c.drawAll then pcall(c.drawAll)end end
b.rsh=function(ah,U)if not h(U)then return end
if not ah[1]or not ah[2]then
U("Usage: rsh <peer> <lua>   e.g. rsh two print(1+2)",d.dim)
U("  Code with | < or > in it: rsh two 'print(6 | 1)'",d.dim)return end
if not k then U(require(C).noNetwork(),d.error)return end;local al,am=pcall(require,"kernel.net.remote")if not al then
U("Remote module unavailable",d.error)return end;local ai,aj=W(ah[1])
local an=v.codeArg(a,ah,2)
U("Executing on "..ai:sub(1,8).."...",d.dim)local ak,ao=am.execute(ai,an)
if ak then U(ak,d.fg)else
U(F..tostring(ao),d.error)if aj then U(aj,d.warning)end end end;b.ssh=b.rsh
b.scp=function(ah,U)if not h(U)then return end
if not ah[1]or not ah[2]then
U("Usage: scp <peer>:<remote_path> <local_path>",d.dim)
U("  Copies a file from a TRUSTED peer's /public.",d.dim)return end
if not k then U(require(C).noNetwork(),d.error)return end;local ak,al=pcall(require,"kernel.net.transfer")if not ak then
U("Transfer module unavailable",d.error)return end
local ai,aj=ah[1]:match("^([^:]+):(.+)$")
if ai then local am,an=W(ai)local ao=Q(ah[2])
U("Downloading "..
aj.." from "..ai..
(am~=ai and
(" ("..am:sub(1,8)..")")or"").."...",d.dim)local ap,aq=al.request(am,aj,ao)
if ap then p()
U("Downloaded: "..aj.." -> "..ao,d.highlight)else
U("Transfer failed: "..tostring(aq),d.error)if an then U(an,d.warning)end end else
U("Usage: scp <peer>:<remote_path> <local_path>",d.dim)end end;b.share=b.scp
b.overlay=function(ah,U)if not n(U)then return end
local an,ak=pcall(require,"kernel.cowfs")
if not an then U("Overlays are not on this install.",d.error)return end;local al=(ah[1]or y):lower()local ai=_G._TOS.overlay;local am=ai and
ai.root;local aj=am and ai.lower or
require("kernel.fs").rootProxy()
if al==y then
if am then
local ar=ai.root.changes()
U(string.format("Root overlay: writes land on %s%s",ai.disk:sub(1,8),
ai.reset and", forgotten at every boot"or""),d.highlight)
U(#ar.." change(s) so far. 'overlay changes' lists them.",d.dim)elseif ai and ai.missing then
U("The overlay's disk "..tostring(ai.missing):sub(1,8)..
" is not here.",d.error)
U("This is the real root, and every write is permanent.",d.warning)else
U("No overlay: writes land on the real root.",d.fg)
U("Usage: overlay on <disk> [--reset] | off | changes | merge | drop",d.dim)end;local ao,ap=ak.config(aj)local aq=
am and ai.disk or(ai and ai.missing)or nil;if
aj.isReadOnly and aj.isReadOnly()then aq=ao end
if
ao~=aq or(ao and am and(ap or false)~=
(ai.reset or false))then
U(not ao and"From the next boot: no overlay."or
string.format("From the next boot: writes land on %s%s.",ao:sub(1,8),
ap and" and are forgotten at every boot"or""),d.highlight)end elseif al=="on"then local ap,aq
for au=2,#ah do
if ah[au]=="--reset"then aq=true elseif ah[au]:sub(1,1)=="-"then
U(
"Unknown option '"..ah[au].."'. Nothing was done.",d.error)return else ap=ah[au]end end
if not ap then U("Usage: overlay on <disk> [--reset]",d.dim)return end;local ao,ar,as=v.findDisk(a,ap)if not ao then
U(
as and
("Several disks match: "..ap)or ar:find("is a pool",1,true)and ar.."."or("No disk matches: "..ap),d.error)return end
local at=w.proxy(ao)
if ao==aj.address or ao==z.tmpAddress()then
U("That disk cannot hold the writes: it is what they would change, or it is tmpfs.",d.error)elseif at.isReadOnly()then U("That disk is read-only.",d.error)elseif
aj.isReadOnly and aj.isReadOnly()then
U("The real root is read-only, so this is chosen at each boot instead.",d.warning)else local au,av=ak.saveConfig(aj,ao,aq)if not au then
U(tostring(av),d.error)return end
U("From the next boot, writes land on "..
ao:sub(1,8).. (
aq and" and are forgotten at every boot."or"."),d.highlight)
U("It is no longer mounted from then on: whoever can write it can change the kernel.",d.dim)end elseif al=="off"then if not aj.exists(ak.CONFIG)then
U("No overlay is set.",d.dim)return end;aj.remove(ak.CONFIG)
U("From the next boot this is the real root. What is in the layer stays there.",d.highlight)elseif not am then U("There is no overlay running.",d.dim)elseif al=="changes"then
local ao=ai.root.changes()for aq,ap in ipairs(ao)do
U((ap.removed and"- "or"+ ")..ap.path,d.fg)end
U(#ao.." change(s).",d.dim)elseif al=="merge"then
if ai.lower.isReadOnly and ai.lower.isReadOnly()then
U("The real root is read-only, so there is nothing to merge into.",d.error)
U("Install to a writable disk from the boot offer instead.",d.dim)return end;local ap,aq=ak.merge(ai)if not ap then
U("Stopped: "..
tostring(aq)..". Nothing was lost, and this can be run again.",d.error)return end
ak.drop(ai)
U(ap.." change(s) written to the real root.",d.highlight)local ao=0;for ar in pairs(ai.left or{})do ao=ao+1 end;if ao>0 then
U(ao..
" of them in use and still in the layer too. Run this again when nothing has them open.",d.dim)end elseif al=="drop"then
local ao,ap=ak.drop(ai)if not ao then U(tostring(ap),d.error)return end
U("Everything in the layer goes at the next boot.",d.highlight)else
U("Usage: overlay on <disk> [--reset] | off | changes | merge | drop",d.dim)end end
b.strip=function(ah,U)if not n(U)then return end;local an,ak=pcall(require,"kernel.strip")
if not
an then U("Stripping is not on this install.",d.error)return end;local al=(ah[1]or"list"):lower()local ai,am={},{}local aj=2
while
aj<=#ah do local ao=tostring(ah[aj])
if ao=="--from"then ai.from=ah[aj+1]
aj=aj+1 elseif ao:sub(1,2)=="--"then ai[ao:sub(3)]=true else am[#am+1]=ao end;aj=aj+1 end
if al=="list"then local ao=ak.list()if#ao==0 then
U("This install defines no feature groups.",d.dim)return end
U(string.format(" %-10s %5s %9s  %s","Group","Files","On disk","State"),d.title)
for aq,ap in ipairs(ao)do
local ar=ap.stripped and"stripped"or
(ap.present==ap.files and"here"or
string.format("%d of %d here",ap.present,ap.files))
U(string.format(" %-10s %5d %8dK  %s",ap.name,ap.files,math.ceil(ap.bytes/1024),ar),
ap.stripped and d.dim or d.fg)end
U("'strip <group>' takes one off; 'strip restore <group>' puts it back.",d.dim)elseif al=="restore"then local ap=am[1]if not ap then
U("Usage: strip restore <group> [--from <mount>] [--online [--unanchored]]",d.dim)return end;if ai.from==true or
ai.from==""then
U("--from needs the mount of a TOS disk, e.g. --from /mnt/disk_5e55",d.error)return end;local aq=ai.from and
v.findMount(a,ai.from)
local ar,ao=ak.restore(nil,ap,{online=ai.online,unanchored=ai.unanchored,from=
aq and aq.mountPoint or ai.from and Q(ai.from)or nil,unverified=ai.unverified})
if ar==false and type(ao)==x then U(ao,d.error)return end
for at,as in ipairs(ao.lines or{})do U(tostring(as.text),d.dim)end
if ar then
U(string.format("'%s' is back: %d file(s).",ap,ao.restored),d.highlight)else
U(string.format("%d file(s) of '%s' are still not here:",#ao.missing,ap),d.warning)for aj=1,math.min(#ao.missing,8)do
U("  "..ao.missing[aj],d.warning)end
U("Bring them from a TOS disk with 'strip restore "..
ap.." --from <mount>',",d.dim)
U("or from the published release with '--online' (an internet card).",d.dim)end else local ao=al;local ar=ak.groups()if not ar[ao]then
U("No feature group called '"..
ao.."'. 'strip list' shows them.",d.error)return end;local at=#ar[ao]local au,av=ak.check(
nil,ao,{noCopy=ai["no-copy"]})if
not au then U(tostring(av),d.error)return end
local as=string.format(
"Strip '%s': delete its %d file(s) from this machine.\n\n"..
"This is destructive. It comes back only from a TOS disk ('strip restore %s ".."--from <mount>') or the network ('--online').",ao,at,ao)local aq
if T then
aq=T(as,"strip",{title="Strip a feature group",style="warning",yes="Strip",no="Keep"})elseif j then
aq=j(as,{title="Strip a feature group",yes="Strip",no="Keep"})end
if not aq then U("Nothing was stripped.",d.dim)return end
local aw,ap=ak.strip(nil,ao,{noCopy=ai["no-copy"]})if not aw then U(tostring(ap),d.error)return end
U(string.format("Stripped '%s': %d file(s), about %dK freed.",ao,ap.removed,math.ceil(
ap.freed/1024)),d.highlight)if#ap.failed>0 then
U(#ap.failed..
" file(s) could not be removed: "..table.concat(ap.failed,", "),d.warning)end
U(
"Reboot to run without it. 'strip restore "..ao.."' puts it back.",d.dim)end end
b.screen=function(ah,U)local aj,ai=pcall(require,"kernel.screen")if not aj then
U("Screen module unavailable",d.error)return end
if ah[1]=="res"then
local am=f.getGpu and f.getGpu()local an,ao=f.getSize()local aq,ar=an,ao
if am then
local aC,aB,aD=pcall(am.maxResolution)if aC and aB then aq,ar=aB,aD end end;local ak=o.getConfig and o.getConfig()local as=ah[2]
if not as then
U("=== Screen Resolution ===",d.title)
U(string.format("Current : %dx%d",an or 0,ao or 0),d.fg)
U(string.format("Maximum : %dx%d",aq or 0,ar or 0),d.dim)
if am and am.getScreen then local aC,aB=pcall(am.getScreen)
if aC and type(aB)==x then
local aE,aD,aF=pcall(require(L).invoke,aB,"getAspectRatio")if aE and aD then
U(string.format("Blocks  : %dx%d (physical)",aD,aF),d.dim)end end end
U("Policy  : ".. ((ak and ak.get and ak.get("screenRes"))or
"auto"),d.fg)
U("Set: screen res <auto|max|WxH>   (e.g. screen res 80x25)",d.dim)return end;if not h(U)then return end;local al=tostring(as):lower()
if

al~="auto"and al~="max"and not al:match("^%d+%s*[x×]%s*%d+$")then U("Usage: screen res <auto|max|WxH>",d.error)return end;local at,ax=al:match("^(%d+)%D+(%d+)$")
if
at and(tonumber(at)<ai.MIN_W or
tonumber(ax)<ai.MIN_H)then
U(string.format("%s is too small for TOS to draw on. The smallest is %dx%d.",al,ai.MIN_W,ai.MIN_H),d.error)return end;local au,av=true,nil;if ak and ak.set then ak.set("screenRes",al)
au,av=v.saveConfig(ak)end
ai.setPolicy(ai.specFromConfig(ak))local ay,az,aw=ai.fitDisplay(a.displayIdx)
local aA,ap=pcall(require,"shell.panels.state")
if aA and ap and ap.recomputeLayout then ap.recomputeLayout(a)end;if c.drawAll then pcall(c.drawAll)end
U(string.format("Resolution -> %dx%d (policy '%s')",
ay or an or 0,az or ao or 0,al),d.highlight)if aw then U(aw,d.warning)end;if au then
U("Applied now and saved for next boot.",d.dim)else
U("Applied now. "..tostring(av),d.warning)end;return end
if ah[1]=="list"or not ah[1]then local ak=ai.list()if#ak==0 then
U("No displays",d.dim)return end
for am,al in ipairs(ak)do
local an=al.active and" * "or"   "
U(string.format("%s%d: %s (%dx%d %d-bit)",an,al.index,al.label,al.w,al.h,al.depth),d.fg)end elseif ah[1]=="next"then ai.next()
U("Switched to: "..ai.active().label,d.highlight)elseif tonumber(ah[1])then
if ai.setActive(tonumber(ah[1]))then
U("Switched to screen "..ah[1],d.highlight)else U("Invalid screen index",d.error)end else
U("Usage: screen [list|next|<index>|res [auto|max|WxH]]",d.dim)end end
local function Z(U)
return
function(ai,ah)local ak,aj=pcall(require,C)
if ak and aj[U]then
aj[U](ai,{K=o,E=s,P=t,F=e,D=f,U=Y,o=ah,st=a.st,computer=z,cwd=a.cwd})else if U=="logout"then s.push("tos_logout",a.displayIdx)else
ah("Extension unavailable (low RAM?)",d.error)end end end end;for ah,U in
ipairs({"net","ping","hostname","config","battery","audio"})do b[U]=Z(U)end end