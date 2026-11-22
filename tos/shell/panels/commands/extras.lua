
local C,B,I,D,E,J,F,K,G,L,M,H,N,O,P,y,x="/bios.lua","/install.lua","Cancel","Drive ","Error: ","No network available","No removable disks mounted","Status","^(.*)/[^/]+$","component","danger","kernel.log","kernel.pkg","kernel.sandbox","return ","status","string"local z=require("computer")local v=require(L)
local w=require("shell.panels.helpers")local A=function()end
do local b,a=pcall(require,"kernel.process")if b and a and
a.yieldCooperative then A=a.yieldCooperative end end
return
function(b,a,c)local i,t,r,e,f,W=a.K,a.E,a.P,a.F,a.D,a.U;local Y,o,g=a.SC,a.NM,a.st;local d=a.T;local Z=a.tier
local j,m=a.W,a.H;local u=c.rp;local _=c.openViewTab;local aa=c.openEditTab;local q=c.refreshBrowser
local ab=c.canRead;local ac=c.canWrite;local ad=c.canAccess;local p=c.rootOnly;local Q=c.dialog;local k=c.adminOnly
local R=c.makeProgramEnv;local h=w.fmtSz
local ae=function(U)return w.expandBuf(a,U)end;local l=c.promptInput;local n=c.confirm;local S=c.confirmTyped
local function s(af,U)
local ai,ah=pcall(require,"shell.panels.diskprobe")if not ai or type(ah)~="table"then return nil end
local aj,ag=pcall(ah.probe,af)if not aj or type(ag)~="table"then return nil end
if
ag.kind=="tbfs"and U and U.stats then local ak,g=pcall(U.stats,af)
if ak and
type(g)=="table"then
local al=tostring(g.label or""):gsub("%c","?"):sub(1,24)return
('a TBFS volume labelled "%s": %d file(s), %d dir(s)'):format(al,
tonumber(g.files)or 0,tonumber(g.dirs)or 0)end end;return ag.text end
b.redstone=function(U,af)local ah,ag=pcall(require,"peripheral.redstone")if not ah then
af("No redstone module",d.error)return end
if not U[1]then local aj,ai=ag.status()
if not aj then
if ai==nil or ai==
"no redstone component"then
af("No redstone card is attached.  [E-701 ERR_NO_DEVICE]",d.error)else
af((tostring(ai):gsub("^%l",string.upper)),d.error)end;return end;af(" Side      In  Out",d.title)for al,ak in ipairs(aj)do
af(string.format(" %-9s %2d  %2d",ak.name,ak.input,ak.output),d.fg)end elseif
U[1]=="set"and U[2]and U[3]then local ai=tonumber(U[3])
if
not ai or ai~=math.floor(ai)or ai<0 or ai>15 then
af("A level is a whole number from 0 to 15, not '"..tostring(U[3])..
"'. Nothing was set.",d.error)return end;local aj,ak=ag.setOutput(U[2],ai)
af(aj and
("Set "..U[2].." = "..ai)or tostring(ak),aj and d.highlight or d.error)elseif U[1]=="pulse"and U[2]then local ai=0.5
if U[3]then ai=tonumber(U[3])if
not ai or ai~=ai or ai<0 or ai>30 then
af("A pulse lasts 0 to 30 seconds, not '"..tostring(U[3])..
"'. Nothing was sent.",d.error)return end end;local aj,ak=ag.pulse(U[2],ai)
af(aj and
("Pulsed "..U[2].." for "..ai.." s")or tostring(ak),
aj and d.highlight or d.error)else
af("Usage: redstone [set <side> <0-15>|pulse <side> [duration]]",d.dim)end end;b.rs=b.redstone
b["cluster-setup"]=function(af,U)if not p(U)then return end
local ak,ai=pcall(require,"shell.clustersetup")if not ak or not ai then
U("cluster setup module unavailable",d.error)return end
local ah=_G._TOS and _G._TOS.fs
local function aj()local ao,ap=pcall(require,N)return ao and ap or nil end
local al={ok=d.highlight,warn=d.warning,err=d.error,title=d.title}local ag={}
ag.say=function(ao,ap)U(ao or"",al[ap or""]or d.fg)end
ag.choose=function(aq,ao,ap)
if not Q then ag.say(aq,"title")for aw,av in
ipairs(type(ao)=="table"and ao or{ao})do ag.say(av,nil)end
for av,aw in ipairs(ap)do ag.say("  "..av..
". "..aw,nil)end
local au=tonumber(l and l("Choice: ",4)or"")return(au and ap[au])and au or#ap end;local ar=type(ao)=="table"and table.concat(ao,"\n")or
tostring(ao or"")
local as,at=pcall(Q,{title=aq,message=ar,buttons=ap,style="install"})return as and at or#ap end
ag.ask=function(ap,ao)local ar=ap..
(ao and(" ["..ao.."]")or"")..": "
local aq=l and l(ar,64)or nil;if aq==nil then return ao end
aq=tostring(aq):gsub("^%s+",""):gsub("%s+$","")if aq==""then return ao end;return aq end
ag.installed=function(ao)local ap=aj()return
(ap and ap.info and ap.info(ao))~=nil end
ag.install=function(ao)local ap=aj()if not(ap and ap.installByName)then return false,
"package manager unavailable"end
local aq,ar=ap.installByName(ao,{session=w.sessionOf(a)})if ap.release then pcall(ap.release)end;return aq,ar end
ag.writeFile=function(ao,ap)if not ah then return false,"filesystem unavailable"end;if
ah.writeFileAtomic then return ah.writeFileAtomic(ao,ap)end;return
ah.writeFile(ao,ap)end
ag.startService=function(ao)local at,ap=pcall(require,"kernel.rc")if not
(at and ap and ap.start)then return false,"rc unavailable"end
local aq,as=ap.start(ao)if
not aq and tostring(as):find("Already running",1,true)then return true end;local ar=aj()if
aq and ar and ar.noteServiceStarted then
ar.noteServiceStarted(ao,{session=w.sessionOf(a)})end;return aq,as end
ag.setBootStart=function(ao,ap)if not ah then return false,"filesystem unavailable"end;local aq=
"/etc/rc.d/"..ao..".disabled"if ap then if ah.exists(aq)then return
ah.remove(aq)end;return true end;if
ah.exists(aq)then return true end;return ah.writeFile(aq,"1")end
ag.modemCount=function()local ao,ap=0,0
for aq,ar in v.list()do if ar=="modem"then ao=ao+1;local at,as=pcall(v.proxy,aq)
if
at and as and as.isWireless and as.isWireless()then ap=ap+1 end end end;return ao,ap end
ag.myModemAddress=function()return(v.list("modem")())end
ag.hostname=function()local ao=_G._TOS and _G._TOS.net;if ao and ao.getHostname then return
ao.getHostname()end end
ag.startPairing=function()local aq,ao=pcall(require,"cluster.api")
if not aq or not ao or not
ao.startPairing then return nil,"the Master daemon is not up yet"end;local ar,ap,as=pcall(ao.startPairing)
if not ar then return nil,tostring(ap)end;return ai.pairingWindow(ap,as)end
ag.pairWith=function(ao,ap)local ar,aq=pcall(require,"cluster-manager")
if not ar or not aq or not
aq.pair then return false,"cluster-manager library not loadable"end;return aq.pair(ao,ap)end
if(af[1]or""):lower()=="explain"then
U("=== What a cluster is made of ===",d.title)for ap,ao in ipairs(ai.explain())do U(ao,d.fg)end;return end;local am,an=pcall(ai.run,ag)if not am then
U("Setup failed: "..tostring(an),d.error)end;q()end
b.intercom=function(af,U)local an,ag=pcall(require,"intercom")
if
not an or type(ag)~="table"or not ag.announce then
U("The Intercom is an add-on and isn't installed on this machine.",d.error)
U("Install it from the Optional Utilities disk:  pkg install intercom",d.dim)
U("(then `service start intercom` so this box will HEAR announcements)",d.dim)return end;local ak=_G._TOS and _G._TOS.fs
local ah=(af[1]or""):lower()local ai,aj={},{}
do local ao
for ap=2,#af do local aq=tostring(af[ap])
if ap==ao then elseif aq:sub(1,2)=="--"then
local ar,as=aq:match("^%-%-([%w%-]+)=?(.*)$")
if ar then
if as~=""then ai[ar]=as elseif
(ar=="severity"or ar=="to"or ar=="drive")and af[ap+1]and
tostring(af[ap+1]):sub(1,2)~="--"then ai[ar]=tostring(af[
ap+1])ao=ap+1 else ai[ar]=true end end else aj[#aj+1]=aq end end end
local function al()local ao,ap=ag.loadCatalog(ak)for ar,aq in ipairs(ap)do
U(string.format("  catalog line %d: %s",aq.line,aq.why),d.warning)end;return ao end
local function am(ao)
for aq,ap in ipairs(ao.errors or{})do U("  "..ap,d.warning)end;if ao.played then
U(string.format("Playing on the tape (%.1fs).",ao.seconds or 0),d.highlight)end
if ao.sent then
U("Broadcast to the network.",d.highlight)elseif not ao.localOnly then U("Nothing was broadcast.",d.warning)end end
if ah==""then local ap,ao=pcall(require,"intercomapp")if ap and ao and ao.open then
ao.open(a)return end;ah=y end
if ah==y then U("=== Intercom ===",d.title)local ao,aq=ag.findDrive()
if ao then
local at=(
ao.getSize and ao.getSize())or 0;local as=(ao.isReady and ao.isReady())and"tape loaded"or
"NO TAPE"
U(string.format("  tape drive : %s, %d bytes",as,at),
as=="NO TAPE"and d.warning or d.fg)else
U("  tape drive : none ("..tostring(aq)..") — text-only announcements",d.warning)end;local ar=al()
U("  catalog    : "..#ar.." cue(s) in "..ag.CUES_PATH,d.fg)local ap=ag.loadCfg(ak)
U("  receiving  : ".. (ag.running()and"listening"or
"STOPPED (service start intercom)"),
ag.running()and d.highlight or d.warning)
U(string.format("  popups     : at %s and above, at most one per %ds",ap.popupLevel,ap.popupCooldown),d.fg)
U(string.format("  filter     : ignore anything below %s",ap.minLevel),d.dim)U("",d.dim)
U("  intercom say \"...\" [--severity warn]   speak now, text only",d.dim)
U("  intercom play <cue>                     tape + text",d.dim)
U("  intercom test <cue>                     play it here, tell nobody",d.dim)U("  intercom cues | log | set <k> <v>",d.dim)elseif
ah=="cues"or ah=="list"then local ao=al()
if#ao==0 then
U("No cues catalogued yet.",d.warning)
U("Edit "..ag.CUES_PATH.." and describe what is on the tape:",d.dim)
U('  fuel-low  [0001] "Warning: Reactor fuel low." [0005]  warn',d.dim)return end
U(string.format(" %-16s %-7s %-7s %-8s %s","name","start","end","severity","says"),d.title)for aq,ap in ipairs(ao)do
U(string.format(" %-16s %-7d %-7d %-8s %s",ap.name,ap.start,ap.stop,ap.severity,ap.text),d.fg)end elseif ah=="say"then
local ap=table.concat(aj," ")
if ap==""then
U('Usage: intercom say "your announcement" [--severity warn] [--to <peer>]',d.dim)
U("Severities: "..table.concat(ag.SEVERITIES," "),d.dim)return end
local ao=type(ai.severity)==x and ai.severity or"info"if not ag.validSeverity(ao)then
U("Unknown severity: "..ao,d.error)
U("Use one of: "..table.concat(ag.SEVERITIES," "),d.dim)return end
U(
"Announcing ("..ao.."): "..ap,d.title)
am(ag.announce({text=ap,severity=ao,to=type(ai.to)==x and ai.to or nil}))elseif ah=="play"or ah=="test"then local ap=aj[1]if not ap then
U("Usage: intercom "..
ah.." <cue>   (intercom cues to list them)",d.dim)return end
local ao=ag.findCue(al(),ap)
if not ao then U("No such cue: "..ap,d.error)return end
if ah=="test"then
U("Testing cue '"..ao.name.."' — playing locally, sending nothing.",d.title)U("  should say: "..ao.text,d.dim)
U("  tape "..ao.start..
" -> "..ao.stop,d.dim)else
U("Announcing cue '"..ao.name.."' ("..ao.severity..")",d.title)U("  "..ao.text,d.fg)end
am(ag.announce({cue=ao,localOnly=(ah=="test"),driveAddr=type(ai.drive)==x and ai.drive or nil,to=
type(ai.to)==x and ai.to or nil}))elseif ah=="log"then local ao=ag.loadSpool(ak)if#ao==0 then
U("Nothing heard yet.",d.dim)return end;local ap=tonumber(aj[1])or 20
for aq=math.max(1,
#ao-ap+1),#ao do local as=ao[aq]local ar=as.severity or"info"
U("  "..
ag.formatLine(as),
(ar=="critical"or ar=="alert")and d.error or(ar=="warn")and d.warning or d.fg)end elseif ah=="set"then if not k(U)then return end;local ao,ap=aj[1],aj[2]
local aq=ag.loadCfg(ak)
if not ao then
U("Usage: intercom set <popuplevel|minlevel|cooldown|echotape> <value>",d.dim)
U("  popuplevel <sev>   interrupt with a message box at this and above",d.dim)
U("  minlevel   <sev>   ignore anything quieter than this",d.dim)
U("  cooldown   <secs>  minimum quiet between message boxes",d.dim)
U("  echotape   on|off  also play received cues on this box's tape",d.dim)return end;ao=ao:lower()
if ao=="popuplevel"or ao=="minlevel"then if not
ag.validSeverity(ap)then
U("Severities: "..table.concat(ag.SEVERITIES," "),d.error)return end
aq[
ao=="popuplevel"and"popupLevel"or"minLevel"]=ap elseif ao=="cooldown"then local at=tonumber(ap)if not at or at<0 or at>3600 then
U("cooldown: 0-3600 seconds",d.error)return end;aq.popupCooldown=at elseif
ao=="echotape"then
aq.echoToTape=(ap=="on"or ap=="true"or ap=="1")else U("Unknown setting: "..ao,d.error)return end;local ar,as=ag.saveCfg(aq,ak)
if ar then U("Saved.",d.highlight)else U("Save failed: "..
tostring(as),d.error)end else
U("Usage: intercom [status|cues|say|play|test|log|set] ...",d.title)
U("  intercom say \"text\" [--severity <lvl>]  announce text right now",d.dim)
U("  intercom play <cue>                      play a tape cue AND announce it",d.dim)
U("  intercom test <cue>                      play it here only, to check it",d.dim)
U("  intercom cues                            what's catalogued on the tape",d.dim)
U("  intercom log [N]                         what this box has heard",d.dim)
U("  intercom set <key> <value>               receive policy (admin)",d.dim)end end
b.mail=function(af,U)local aj,ag=pcall(require,"mail")
if
not aj or type(ag)~="table"or not ag.send then
U("Mail is an add-on and isn't installed on this machine.",d.error)
U("Install it from the Optional Utilities disk:  pkg install mail",d.dim)
U("(then `service start mail` so this box can RECEIVE mail)",d.dim)return end;if not ag.available()then
U("Mail unavailable (no network hardware?)",d.error)return end;ag.tick()
local ai=a.who or"user"local ah=af[1]
if not ah or ah=="ui"or ah=="tui"then
local al,ak=pcall(require,"mailapp")if al and ak and ak.open then ak.open(a)return end end
if not ag.running()then
U("Note: the mail service is stopped — this box won't RECEIVE mail.",d.warning)
U("      Start it with:  service start mail",d.dim)end
if ah=="send"then local am=af[2]if not am then
U("Usage: mail send <peer|alias|user@peer|*> [subject] [body...]",d.dim)return end
local ao,ap=ag.resolveRecipient(am,
o and o.aliases and o.aliases.resolve)local aq=af[3]or""local ak;if af[4]then ak=table.concat(af," ",4)elseif l then
ak=l("Body: ",200)end
if not ak then U("Cancelled",d.dim)return end
local an,al=ag.send({to=ao,user=ap,fromUser=ai,subject=aq,body=ak})
if an then
U("Queued "..tostring(an):sub(1,18)..
(al and"  (sealed)"or"  (PLAINTEXT bulletin)"),
al and d.highlight or d.warning)else
U("Send failed: "..tostring(al),d.error)end elseif ah=="read"then local al=tonumber(af[2])local am=ag.inboxBox(ai)local ak=am and al and
am:get(al)if not ak then
U("No message #"..tostring(af[2]),d.error)return end;am:markRead(al)
U(string.rep("-",math.min(j,50)),d.dim)
U("From:    "..

(ak.fromUser and(ak.fromUser.." @ ")or"")..tostring(ak.from):sub(1,12),d.fg)
U("Subject: "..
(ak.subject~=""and ak.subject or"(no subject)"),d.title)if not ak.readable then
U("[sealed - no shared secret to open this]",d.warning)end
U(string.rep("-",math.min(j,50)),d.dim)for an in
(tostring(ak.body).."\n"):gmatch("(.-)\n")do U(an,d.fg)end elseif
ah=="delete"or ah=="rm"then local ak=tonumber(af[2])local al=ag.inboxBox(ai)if
al and ak and al:delete(ak)then U("Deleted #"..ak,d.highlight)else
U("No message #"..tostring(af[2]),d.error)end else
local ak,am=ag.inbox(ai)if not ak then U(tostring(am),d.error)return end
if
#ak==0 then U("(inbox empty)",d.dim)else
U("Inbox for "..ai..":",d.title)for ao,an in ipairs(ak)do
U(ag.inboxRow(an,ao,j-1),an.read and d.dim or d.fg)end end;local al=ag.pending()if al and al>0 then
U(al.." outbound awaiting delivery",d.dim)end
U("Commands: mail send <peer> [subj] [body] | read <n> | delete <n>",d.dim)end end
b.rbmk=function(af,U)local ah,ag=pcall(require,"rbmk-cmd")
if
not ah or type(ag)~="table"or not ag.run then
U("The RBMK controller add-on isn't installed on this machine.",d.error)
U("Install it from the Optional Utilities disk:  pkg install rbmk-control",d.dim)
U("Then:  rbmk survey   (identifies the console's real API)",d.dim)return end;local ai,aj=pcall(require,"kernel.screen")
ag.run(af,U,{display=f,event=t,screen=ai and aj or nil})end
b.robot=function(af,U)local ai,ag=pcall(require,"peripheral.robot")if not ai then
U("No robot module",d.error)return end;if not ag.available()then
U("Not a robot.  [E-701 ERR_NO_DEVICE]",d.error)return end;local ah=af[1]
if ah=="forward"or
ah=="fwd"then local aj,ak=ag.forward()
U(aj and"Moved forward"or tostring(ak),
aj and d.highlight or d.error)elseif ah=="back"then local aj,ak=ag.back()
U(aj and"Moved back"or tostring(ak),aj and
d.highlight or d.error)elseif ah=="up"then local aj,ak=ag.up()
U(aj and"Moved up"or tostring(ak),
aj and d.highlight or d.error)elseif ah=="down"then local aj,ak=ag.down()
U(aj and"Moved down"or tostring(ak),aj and
d.highlight or d.error)elseif ah=="left"then ag.turnLeft()U("Turned left",d.highlight)elseif
ah=="right"then ag.turnRight()U("Turned right",d.highlight)elseif ah=="swing"then
local aj,ak=ag.swing(af[2])
U(aj and"Swing!"or tostring(ak),aj and d.highlight or d.error)elseif ah=="use"then local aj,ak=ag.use(af[2])
U(aj and"Used!"or tostring(ak),aj and
d.highlight or d.error)elseif ah=="detect"then local aj,ak=ag.detect(af[2])
U(
aj and"Block: "..tostring(ak)or"Nothing",d.fg)elseif ah=="inv"then local aj=ag.inventory()if aj then
for al,ak in ipairs(aj)do if ak.count>0 then
U(string.format(" [%2d] %dx %s",ak.slot,ak.count,
ak.name or"?"),d.fg)end end end else
U("Usage: robot <forward|back|up|down|left|right|swing|use|detect|inv>",d.dim)end end
b.inventory=function(af,U)local ai,ag=pcall(require,"peripheral.inventory")if not ai then
U("No inventory module",d.error)return end;if not ag.available()then
U("No inventory controller or transposer is attached.  [E-701 ERR_NO_DEVICE]",d.error)return end
if not af[1]then
local al=ag.sides()if#al==0 then
U("Nothing beside the "..
tostring(ag.getMode and ag.getMode()or"controller").." has an inventory.",d.warning)return end
for an,am in
ipairs(al)do if an>1 then U("",d.fg)end
U(string.format("%s (%d slots):",am.name,am.size),d.dim)b.inventory({tostring(am.side)},U)end;return end;local aj=tonumber(af[1])or af[1]local ah,ak=ag.list(aj)
if ah then
local al=24;for ao,an in ipairs(ah)do if an.count>0 then
al=math.max(al,# (an.name or"?"))end end
al=math.min(al,math.max(24,(
tonumber(j)or 80)-14))
local function am(an)if#an<=al then return an end;return an:sub(1,al-1).."~"end
U(string.format(" %-4s %-"..al.."s %s","Slot","Item","Count"),d.title)
for ao,an in ipairs(ah)do if an.count>0 then
U(string.format(" %-4d %-"..al.."s %d",an.slot,am(an.name or"?"),an.count),d.fg)end end else
U("Cannot read inventory: "..tostring(ak or"unknown reason"),d.error)end end;b.inv=b.inventory
b.component=function(af,U)if not k(U)then return end
if not af[1]then
U("Usage: component <type> [method] [args...]",d.dim)
U("  component list            List all component types",d.dim)
U("  component gpu             Show GPU methods",d.dim)
U("  component gpu getDepth    Call gpu.getDepth()",d.dim)
U("  component reload-caps     Reload the cap configs (see below)",d.dim)return end
if af[1]=="reload-caps"then local am,al=pcall(require,O)if not am or
not al.reloadComponentConfig then
U("Sandbox doesn't support reload-caps",d.error)return end
local an,ao=al.reloadComponentConfig()local ai,aj=0,0;for aq in pairs(an or{})do ai=ai+1 end
for aq in pairs(ao or{})do aj=aj+1 end
U(string.format("Reloaded: %d extra base, %d extra gated types",ai,aj),d.highlight)local ap,ak=pcall(require,N)
if ap and ak and ak.reloadCapConfig then
local as,at=ak.reloadCapConfig()local aq,ar=0,0;for au in pairs(as or{})do aq=aq+1 end;for au,av in pairs(at or{})do for ax in pairs(av)do ar=
ar+1 end;local aw=au end
U(string.format("Reloaded: %d extra package caps, %d denials",aq,ar),d.highlight)if aq>0 or ar>0 then
U("Packages already loaded this boot keep their old caps.",d.dim)end end;return end
if af[1]=="list"then local ai={}for ak,aj in v.list()do if not ai[aj]then ai[aj]=0 end
ai[aj]=ai[aj]+1 end;for aj,ak in pairs(ai)do
U(string.format("  %-20s x%d",aj,ak),d.fg)end;return end;if not p(U)then return end;local ag=af[1]
local ah=v.proxy(v.list(ag)()or"")
if not ah then U("No component: "..ag,d.error)return end
if not af[2]then local ai={}
for ak,aj in pairs(ah)do
local al=type(aj)=="table"and getmetatable(aj)
if type(aj)=="function"or
(type(al)=="table"and al.__call)then ai[#ai+1]=ak end end;table.sort(ai)
for ak,aj in ipairs(ai)do U("  "..aj.."()",d.fg)end else
if
ag=="eeprom"and(af[2]=="set"or af[2]=="setData"or
af[2]=="makeReadonly")then
U("Denied: use the 'flash' command to write EEPROM",d.error)return end;local ak=ah[af[2]]if not ak then
U("Unknown method: "..af[2],d.error)return end;local ai={}
for al=3,#af do local am=af[al]
if am=="true"then
ai[#ai+1]=true elseif am=="false"then ai[#ai+1]=false elseif tonumber(am)then ai[#ai+1]=tonumber(am)else ai[
#ai+1]=am end end
local aj=table.pack(pcall(ak,table.unpack(ai)))
if aj[1]then
for al=2,aj.n do U("  "..tostring(aj[al]),d.fg)end else U(E..tostring(aj[2]),d.error)end end end
b.internet=function(af,U)local ai,ah=pcall(require,"kernel.internet")if not ai or not ah then
U("internet module unavailable",d.error)return end
local ag=(af[1]or y):lower()
if ag==y then local g=ah.status()
if not g.present then
U("No internet card installed.",d.warning)
U("An Internet Card goes in a card slot; the machine needs no",d.dim)
U("other change. TOS uses it for 'pkg fetch' and nothing else",d.dim)
U("unless a package asks for the 'internet' capability.",d.dim)return end
U("Internet card "..tostring(g.addr),d.title)
U("  HTTP:    "..
(g.http and"available"or"DISABLED by the server"),g.http and d.highlight or d.warning)
U("  TCP:     "..
(g.tcp and"available"or"disabled by the server"),g.tcp and d.fg or d.dim)
U("  Machine: "..
(g.enabled and"enabled"or"DISABLED (config: internet)"),g.enabled and d.highlight or d.warning)
if g.reason then U("  -> "..g.reason,d.warning)end
if not g.http and g.present then U("",d.dim)
U("HTTP is switched off in the SERVER's OpenComputers config,",d.dim)
U("not in TOS. Only the server owner can change it.",d.dim)end elseif ag=="on"or ag=="off"then if not k(U)then return end
local ak,aj=pcall(require,"kernel.config")
if not ak then U("config unavailable",d.error)return end;aj.set("internet",ag=="on")
if aj.save then pcall(aj.save)end
U("Internet access ".. (ag=="on"and"enabled"or"disabled")..
" on this machine.",d.highlight)elseif ag=="get"then
if not af[2]then U("Usage: internet get <url>",d.dim)return end;local aj,am,ak=ah.get(af[2])
if not aj then U(tostring(am),d.error)return end
U(string.format("%d bytes%s",#aj,(ak and ak.status)and("  (HTTP "..
tostring(ak.status)..")")or""),d.dim)local al=0
for an in aj:gmatch("([^\n]*)\n?")do
if al>=20 then U("... (truncated)",d.dim)break end;U(an,d.fg)al=al+1 end else
U("Usage: internet [status|get <url>|on|off]",d.dim)end end
b.compat=function(af,U)local ag,ah=pcall(require,"compat")if not ag then
U("Compat layer not loaded",d.error)return end;local ai=ah.list()
U(" OpenOS Compatibility Layer",d.title)
U(string.format(" %-16s %s","Module",K),d.dim)for ak,aj in ipairs(ai)do
U(string.format(" %-16s %s",aj.name,aj.loaded and"loaded"or"not loaded"),
aj.loaded and d.highlight or d.dim)end end
b.disk=function(af,U)local ag=af[1]
if not ag or ag=="list"then
local ah=e.mounts and e.mounts()or nil
if ah and type(ah)=="table"and#ah>0 then local ai={}
for ak,aj in ipairs(ah)do if
aj.mountPoint~="/"then ai[#ai+1]=aj end end
if#ai==0 then U(F,d.dim)else local aj,ak=16,10
for an,am in ipairs(ai)do
aj=math.max(aj,#am.mountPoint)ak=math.max(ak,# (am.label or""))end;local al=" %-"..aj.."s %-"..ak.."s %s"
U(string.format(al,"Mount","Label",K),d.title)U(string.rep("-",aj+ak+16),d.dim)
for an,am in
ipairs(ai)do local ao=am.mountPoint;local ap=w.classifyDisk(e,ao)
U(string.format(al,ao,am.label or"",ap.desc),
ap.kind~="data"and d.highlight or d.fg)end end elseif e.exists("/mnt")then local ai=e.list("/mnt")
if ai and#ai==0 then U(F,d.dim)elseif ai then local aj=16;for am,al in
ipairs(ai)do
aj=math.max(aj,# ("/mnt/"..al:gsub("/$","")))end
local ak=" %-"..aj.."s %-8s %s"
U(string.format(ak,"Mount","Type",K),d.title)U(string.rep("-",aj+26),d.dim)
for am,al in ipairs(ai)do local an="/mnt/"..
al:gsub("/$","")local ao=w.classifyDisk(e,an)
U(string.format(ak,an,"disk",ao.desc),
ao.kind~="data"and d.highlight or d.fg)end else U(F,d.dim)end else U(F,d.dim)end
do local aj,ai={},0;for al,ak in ipairs(e.mounts and e.mounts()or{})do aj[
ak.address or""]=true end;for ak in
v.list("drive",true)do if not aj[ak]then ai=ai+1 end end
if ai>0 then
U("",d.dim)
U(ai.." unmanaged (raw) drive(s) attached — not filesystems, so",d.warning)
U("they cannot appear above until formatted and mounted.",d.dim)
U("  drive list          see them, with address and capacity",d.dim)
U("  drive format <addr> make one a TBFS filesystem",d.dim)end end
U("disk info <mnt> for details  ·  df for space  ·  jbod to pool disks",d.dim)elseif ag=="info"then if not af[2]then
U("Usage: disk info <mount-point>",d.dim)return end;local ah=e.normalize(af[2])if not
e.exists(ah)or not e.isDirectory(ah)then
U("Not a valid mount point: "..ah,d.error)return end
local aj=e.spaceTotal(ah)local ak=e.spaceFree(ah)U(" Mount: "..ah,d.title)if
aj and aj>0 then
U(string.format(" Space: %dK free / %dK total",math.floor(ak/1024),math.floor(aj/1024)),d.fg)end
local ai=w.classifyDisk(e,ah)
U(" Contains: "..ai.desc,ai.kind~="data"and d.highlight or d.dim)if ai.hint then U("   -> "..ai.hint,d.dim)end elseif ag==
"install"then
U("'disk install' folded into the package manager:",d.warning)
U("  pkg install              scan all mounts, confirm per package",d.dim)
U("  pkg install <mnt>        install one specific directory",d.dim)elseif ag=="export"then
U("'disk export' was removed with the legacy module system.",d.warning)
U("To build an install disk for add-ons, use the Optional Utilities",d.dim)
U("builder: TOS-Extras/build/build-disk.lua.",d.dim)
U("For a full TOS image, use 'deploy <mount>' instead.",d.dim)elseif ag=="eject"then if not af[2]then
U("Usage: disk eject <mount-point>",d.dim)return end;local ah=e.normalize(af[2])
local ai,aj=e.unmount(ah)if ai then U("Ejected: "..ah,d.highlight)else
U("Eject failed: "..tostring(aj),d.error)end else
U("Usage: disk [list|info <mnt>|eject <mnt>]",d.dim)
U("  Removable disks + what's on them.  Install packages: 'pkg'.",d.dim)
U("  Pool several disks into one: 'jbod'.   Free space per mount: 'df'.",d.dim)end end
b.drive=function(af,U)local ag=af[1]local function ak()local an,ao=pcall(require,"blockfs")
return an and ao or nil end
local function ai(an)local ao={}for as in v.list("drive",true)do
if not an or as:sub(1,
#an)==an then ao[#ao+1]=as end end;table.sort(ao)
if#ao==0 then return nil,

"no unmanaged drive found".. (an and(" for '"..an.."'")or"")end;if an and#ao>1 then return nil,
"ambiguous prefix '"..an.."' ("..#ao.." drives)"end
local ap=ao[1]local ar,aq=pcall(v.proxy,ap)
if not ar or not aq then return nil,"cannot proxy drive"end;return aq,ap end
if not ag or ag=="list"then
U("Unmanaged drives (raw block devices):",d.title)local an,ao=0,ak()
for ap in v.list("drive",true)do local ar,aq=pcall(v.proxy,ap)
if ar and aq then
an=an+1
local at=(aq.getSectorSize and aq.getSectorSize())or 0
local au=(aq.getCapacity and aq.getCapacity())or 0
local av=(aq.getPlatterCount and aq.getPlatterCount())or 1;local as="unformatted"
if ao then local aw=ao.stats(aq)if aw then
as=string.format('TBFS "%s"  %s used  %d%% frag',aw.label,h(
aw.usedBlocks*aw.sectorSize),math.floor(aw.fragmentation*100+0.5))end end
U(string.format("  %s  %s  %dB/sector  %d platter(s)  %s",ap:sub(1,8).."...",h(au),at,av,as),d.fg)end end
if an==0 then U("  (none attached)",d.dim)
U("  Managed disks appear under 'disk' / 'df'; this is for raw drives.",d.dim)elseif not ao then
U("  Install 'blockfs' to format/mount them:  pkg install blockfs",d.dim)else
U("  format | mount | check [--repair] | defrag [--if-over N] | read | write",d.dim)end;return end
if ag=="info"then local an,ao=ai(af[2])
if not an then U(tostring(ao),d.error)return end;U(D..ao:sub(1,8).."...",d.title)
U(string.format("  capacity   %s",h((
an.getCapacity and an.getCapacity())or 0)),d.fg)
U(string.format("  sector     %d bytes",
(an.getSectorSize and an.getSectorSize())or 0),d.fg)
U(string.format("  platters   %d",
(an.getPlatterCount and an.getPlatterCount())or 1),d.fg)local ap=ak()
if ap then local aq=ap.stats(an)
if aq then
U("  TBFS volume:",d.highlight)
U(string.format('    label "%s"   %s / %s used   %d file(s), %d dir(s)',aq.label,h(aq.usedBlocks*aq.sectorSize),h(
aq.dataBlocks*aq.sectorSize),aq.files,aq.dirs),d.fg)
U(string.format("    fragmentation %d%%   %s",math.floor(aq.fragmentation*100+0.5),
aq.clean and"clean"or"DIRTY (mounted or unclean)"),d.fg)else
U("  Not a TBFS volume. It holds "..
(s(an)or"something unreadable")..".",d.dim)end else
U("  It holds ".. (s(an)or"something unreadable")..".",d.dim)
U("  (install 'blockfs' to format or mount it)",d.dim)end;return end;local ah=ak()if not ah then
U("The 'blockfs' package is required:  pkg install blockfs",d.error)return end
local function aj(an)for ap,ao in ipairs(
e.mounts and e.mounts()or{})do
if ao.address==an then return ao.mountPoint,ao end end;return nil end
local function am(an)local ao,ap={},false
for au,at in ipairs(e.mounts and e.mounts()or{})do
if
at.mountPoint==an then if at.openFiles==nil then ap=true elseif at.openFiles>0 then
ao[#ao+1]=string.format("%d open file handle(s)",at.openFiles)end end end
local aq=(an:sub(-1)=="/")and an or(an.."/")
local ar,as=pcall(function()return r and r.list and r.list()or{}end)
for au,at in ipairs(ar and as or{})do local av=at.cwd
if type(av)==x and(av==an or
av:sub(1,#aq)==aq)then
ao[#ao+1]=string.format("%s (pid %s) is in %s",tostring(
at.name or"?"),tostring(at.pid or"?"),av)end end;return ao,ap end
local function al(an,aq,ao,ap)local ar=aj(an)if not ar then return ap()end;local as,aw=am(ar)
if#as>0 or aw then
local aE=
(#as>0)and(
"\n  "..table.concat(as,"\n  "))or"\n  (the driver cannot say what is open)"
local aD=string.format("'%s' has to take %s out of the mount table while it works.\n"..
"Something is using it right now:%s\n\n"..
"Continuing will pull the volume out from under it. It is\n".."remounted at %s afterwards.",ao,ar,aE,ar)local aC
if n then
aC=n(aD,{title="Unmount "..ar.."?",severity=M,yes="Unmount and continue",no=I})else U(aD,d.warning)
local aF=l and
l("Unmount "..ar.." and continue? [y/N]: ",4)or"n"aC=(aF or""):lower()=="y"end;if not aC then
U("Cancelled; the drive is still mounted.",d.dim)return false end else
U(string.format("Nothing is using %s — unmounting for the %s.",ar,ao),d.dim)end;local at=w.sessionOf(a)local ax,ay=e.unmount(ar,at)if ax==false then
U("Could not unmount "..ar..
": "..tostring(ay or"?"),d.error)return false end;local az,au=pcall(ap)local aA=function()
return math.floor(
i.uptime and i.uptime()or 0)end
local av,aB=ah.mount(aq,{now=aA})
if av then local aC,aD=e.mount(ar,av,at)
if aC==false then
U("Remount FAILED at "..ar..
": "..tostring(aD or"?"),d.error)
U("  Mount it by hand:  drive mount "..an:sub(1,8).." "..ar,d.dim)else U("Remounted at "..ar..".",d.dim)pcall(q)end else
U("Remount FAILED ("..tostring(aB).."); the drive is detached.",d.error)
U("  Mount it by hand:  drive mount "..an:sub(1,8).." "..ar,d.dim)end;if not az then error(au,0)end;return au end
if ag=="unmount"or ag=="umount"then if not k(U)then return end
local ap,an=ai(af[2])if not ap then U(tostring(an),d.error)return end
local ao=aj(an)if not ao then
U(D..an:sub(1,8).."... is not mounted.",d.dim)return end;local aq=w.sessionOf(a)
local ar,as=e.unmount(ao,aq)if ar==false then
U(tostring(as or"unmount failed"),d.error)return end
U("Unmounted "..ao.." (volume marked clean).",d.highlight)pcall(q)return end
if ag=="format"then if not k(U)then return end;local ao,an=ai(af[2])if not ao then
U(tostring(an),d.error)return end
local ar=af[3]or("disk"..an:sub(1,4))local ap=s(ao,ah)local aq
if n then
aq=n("Format drive "..
an:sub(1,8)..
"... as TBFS?"..
"\n\n".. (ap and
("It holds "..ap..".\n")or"")..

"Every file on it is destroyed. There is no undo and no\n".."recovery tool in TOS that can bring it back.",{title="Format drive",severity=M,yes="Format",no=I})else if ap then
U(D..an:sub(1,8).."... holds "..ap..".",d.warning)end
local as=
l and l("FORMAT "..
an:sub(1,8).."... as TBFS? destroys all data [y/N]: ",4)or"n"aq=(as or""):lower()=="y"end;if not aq then U("Cancelled.",d.dim)return end
al(an,ao,"format",function()
local as,at=ah.format(ao,{label=ar,now=function()
return math.floor(
i.uptime and i.uptime()or 0)end})if as then
U('Formatted as TBFS "'..ar..'".',d.highlight)else
U("Format failed: "..tostring(at),d.error)end end)if not aj(an)then
U("Mount it with: drive mount "..an:sub(1,8),d.dim)end;return end
if ag=="mount"then if not k(U)then return end;local ap,aq=ai(af[2])if not ap then
U(tostring(aq),d.error)return end
local as=function()return
math.floor(i.uptime and i.uptime()or 0)end;local ao,at=ah.mount(ap,{now=as})if not ao then
U("Mount failed: "..tostring(at),d.error)return end
local au=w.safeMountName(ao.getLabel and ao.getLabel(),aq)local an=af[3]or("/mnt/"..au)if an:sub(1,1)~="/"then
an="/mnt/"..an end;if not e.exists("/mnt")then
pcall(e.makeDirectory,"/mnt")end;if not e.exists(an)then
pcall(e.makeDirectory,an)end;local av=w.sessionOf(a)
local aw,ax=e.mount(an,ao,av)if aw==false then
U(tostring(ax or"mount failed"),d.error)return end
U("Mounted TBFS at "..an,d.highlight)local ar=ah.stats(ap)
if ar and ar.fragmentation>0.30 then
U(string.format("  Note: %d%% fragmented — 'drive defrag %s' to compact.",math.floor(
ar.fragmentation*100+0.5),aq:sub(1,8)),d.warning)end;pcall(q)return end
if ag=="check"or ag=="fsck"then if not k(U)then return end;local ao,ap=ai(af[2])if
not ao then U(tostring(ap),d.error)return end;local aq=
af[3]=="--repair"or af[3]=="-r"local an
if aq then
local as=al(ap,ao,"check --repair",function()
an=ah.check(ao,{repair=true,yield=A})end)if as==false then return end else
an=ah.check(ao,{repair=false,yield=A})end
if not an then U("Not a TBFS volume.",d.error)return end;local ar=aj(ap)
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
U("  Run 'drive check "..ap:sub(1,8).." --repair' to fix.",d.dim)end end;return end
if ag=="defrag"then if not k(U)then return end;local an,ap=ai(af[2])if not an then
U(tostring(ap),d.error)return end;local ao=nil
for aq=3,#af do if
af[aq]=="--if-over"and af[aq+1]then ao=tonumber(af[aq+1])end end
if ao then local aq=ah.stats(an)
if
aq and(aq.fragmentation*100)<ao then
U(string.format("Fragmentation %d%% below %d%% — skipped.",math.floor(aq.fragmentation*100+0.5),ao),d.dim)return end end;U("Defragmenting...",d.title)
al(ap,an,"defrag",function()
local aq,ar=ah.defrag(an,{now=function()return math.floor(i.uptime and
i.uptime()or 0)end})if not aq then
U("Defrag failed: "..tostring(ar),d.error)return end
U(string.format("Defragmented %d block(s): %d%% -> %d%% fragmented.",aq.moved,math.floor(
aq.before*100+0.5),math.floor(aq.after*100+0.5)),d.highlight)end)return end
if ag=="read"then if not k(U)then return end;local aq,ar=ai(af[2])if not aq then
U(tostring(ar),d.error)return end;local an=tonumber(af[3])if not an then
U("Usage: drive read <addr> <sector>",d.dim)return end
local as,ao=pcall(aq.readSector,an+1)if not as then
U("Read failed: "..tostring(ao),d.error)return end;local ap={}for at=1,math.min(64,# (ao or""))
do
ap[#ap+1]=string.format("%02X",(ao):byte(at))end
U("Sector "..an.." (first 64 bytes):",d.title)U("  "..table.concat(ap," "),d.dim)
return end
if ag=="write"then if not k(U)then return end
U("'drive write' is intentionally not exposed as a one-liner (a stray",d.warning)
U("sector write corrupts a filesystem). Use the blockfs API from 'lua'",d.dim)
U("for deliberate raw writes. Format/mount/defrag cover normal use.",d.dim)return end
U("Usage: drive [list | info <addr> | format <addr> [label] | mount <addr> [path]",d.dim)
U("             | unmount <addr> | check <addr> [--repair] | defrag <addr> [--if-over N]",d.dim)
U("             | read <addr> <sec>]   (format/repair/defrag need the drive unmounted)",d.dim)end
b.tape=function(af,U)local ah,ag=pcall(require,N)
if ah and ag and ag.getCommand then
local ai=ag.getCommand("tape")if ai then ai(af,U)return end
if ag.info and ag.info("tape")then
U("The tape package is installed but not enabled.",d.warning)U("Enable it with:  pkg enable tape",d.highlight)
return end end;U("Tape Storage",d.title)U("",d.fg)
U("The 'tape' package isn't installed. To use Computronics tapes:",d.fg)U("",d.fg)
U(" Install from the Optional Utilities disk:",d.highlight)
U("    pkg install              (with the disk inserted)",d.dim)U("  or, if it's in a configured repo:",d.dim)
U("    pkg install tape",d.dim)U("",d.fg)
U(" Build your own: a /usr/modules/<name>/init.lua returning",d.dim)
U("   { commands = { tape = function(args, o) ... end } }",d.dim)
U(" plus a package.lua manifest (kind=\"command\"). See the TOS Manual.",d.dim)end
b.deploy=function(af,U)if not p(U)then return end
if af[1]=="drive"then
local aJ,as=pcall(require,"blockfs")
if not aJ or not as then
U("Cannot deploy to a raw drive: TOS doesn't have the 'blockfs' package.",d.error)
U("blockfs is the filesystem that makes a raw drive usable + bootable.",d.dim)U("Install it first, then retry:",d.dim)
U("    pkg install blockfs",d.highlight)return end
local aF=e.exists("/usr/lib/blockfs.lua")and e.readFile("/usr/lib/blockfs.lua")
if not aF then
U("blockfs is loadable but /usr/lib/blockfs.lua is missing — reinstall it:",d.error)U("    pkg install blockfs",d.highlight)return end;local at={}
for aQ in v.list("drive",true)do if
not af[2]or aQ:sub(1,#af[2])==af[2]then at[#at+1]=aQ end end;table.sort(at)if#at==0 then
U("No unmanaged drive"..
(af[2]and
(" matching '"..af[2].."'")or"").." found.",d.error)return end;if af[2]and#at>1 then
U(
"Ambiguous prefix '"..af[2].."' ("..#at.." drives).",d.error)return end;local au=at[1]
local aK,av=pcall(v.proxy,au)if not aK or not av then
U("Cannot proxy drive "..au:sub(1,8),d.error)return end;local aB=as.bootBlob(aF)
local aC=#aB+4096;local ax={}local aL,aG=pcall(require,"system_manifest")if aL and
type(aG)=="table"then
for aR,aQ in ipairs(aG)do if
type(aQ)=="table"and type(aQ.path)==x then ax[#ax+1]=aQ.path end end end;if#ax==0 then
U("system_manifest not loadable — aborting.",d.error)return end;local aD=nil
if as.plan and as.blocksFor then
local aQ,aU=as.plan(av,{bootBytes=aC})if not aQ then
U("This drive cannot hold TOS: "..tostring(aU)..". Nothing was erased.",d.error)return end
local function aV(aW)local aX,aY=0,1
local a_,ba={["/"]=0},{}
local function bb(bc,bd)a_[bc]=(a_[bc]or 0)+5+#bd end;local function aZ(bc)local bd=bc:match(G)return
(bd==nil or bd=="")and"/"or bd end
for bd,bc in ipairs(ax)do
local bf,bg=pcall(e.size,bc)aX=aX+
as.blocksFor((bf and tonumber(bg))or 0,aW)aY=aY+1
bb(aZ(bc),bc:match("([^/]+)$"))local be=aZ(bc)while be~="/"and not ba[be]do ba[be]=true;aY=aY+1
bb(aZ(be),be:match("([^/]+)$"))be=aZ(be)end end
for bd,bc in pairs(a_)do aX=aX+as.blocksFor(bc,aW)end;return aX,aY end;local aS,aR=aV(aQ.ss)
if aR>aQ.inodeCount then local aX=math.ceil(aR*1.25)
aD=math.max(512,math.floor(
aQ.ss*aQ.totalBlocks/aX))local aW=as.plan(av,{bootBytes=aC,inodeRatio=aD})
if not aW or
aW.inodeCount<aR then
U(string.format("TOS needs %d inodes and this drive cannot hold that many. ".."Nothing was erased.",aR),d.error)return end
U(string.format("Sizing the inode table for this install: %d inodes (the default ".."would give %d, and TOS needs %d).",aW.inodeCount,aQ.inodeCount,aR),d.dim)aQ=aW end
if aS>aQ.dataBlocks then
U(string.format("TOS will not fit on this drive: it needs %s, and the drive holds "..
"%s once the boot region and metadata are laid out.  [E-306 ERR_DRIVE_TOO_SMALL]",h(
aS*aQ.ss),h(aQ.dataBlocks*aQ.ss)),d.error)
U("Nothing was erased. Use a larger drive, or a managed disk: deploy <mount-point>",d.dim)return end;local aT=(aQ.dataBlocks-aS)*aQ.ss
U(string.format("Fits: %s of %s, leaving %s spare; %d of %d inodes.",h(
aS*aQ.ss),h(aQ.dataBlocks*aQ.ss),h(aT),aR,aQ.inodeCount),d.dim)if aT<64*1024 then
U("Under 64 KB will be free after the install — logs, trash and swap fill that fast.",d.warning)end else
U("(This blockfs cannot check capacity before erasing — 'pkg upgrade blockfs' adds it.)",d.warning)end;local aE;local ay=s(av,as)
if n then
aE=n("Install TOS onto raw drive "..
au:sub(1,8)..
"...?".."\n\n"..
(ay and
("It holds "..ay..".\n")or"")..
"The drive is erased and reformatted as bootable TBFS.\n".."Anything on it now is gone.",{title="Erase and install",severity=M,yes="Erase",no=I})else if ay then
U(D..au:sub(1,8).."... holds "..ay..".",d.warning)end
local aQ=
l and l("Install TOS onto raw drive "..
au:sub(1,8).."...? ERASES it [y/N]: ",4)or"n"aE=(aQ or""):lower()=="y"end;if not aE then U("Cancelled.",d.dim)return end;local aH=function()
return math.floor((i.uptime and
i.uptime())or 0)end
U("Formatting "..
au:sub(1,8).."... as bootable TBFS...",d.title)
local aM,aN=as.format(av,{label="tos",bootBytes=aC,now=aH,inodeRatio=aD})if not aM then
U("Format failed: "..tostring(aN).." (drive too small?)",d.error)return end
local aw,aO=as.mount(av,{now=aH})if not aw then
U("Mount failed: "..tostring(aO),d.error)return end;local az,aA=0,0
for aR,aQ in ipairs(ax)do A()
local aS=e.open(aQ,"r")
if aS then local aU=aQ:match(G)
if aU and aU~=""then local aW=""for aX in aU:gmatch("[^/]+")do
aW=aW.."/"..aX
if not aw.exists(aW)then aw.makeDirectory(aW)end end end;local aT=aw.open(aQ,"w")local aV=aT~=nil
while aV do local aW=aS:read(4096)
if not aW then break end;aV=aw.write(aT,aW)and true or false end;pcall(aS.close,aS)if aT then aw.close(aT)end;if aV then az=az+1 else
aA=aA+1;U("  FAIL "..aQ,d.error)end end end;local aI,aP=as.writeBoot(av,aB)aw.unmount()U("",d.fg)
if
aI and aA==0 then
U(string.format("TBFS install written: %d files + boot blob (%s).",az,h(#aB)),d.highlight)
U("The TOS BIOS boots TBFS drives directly. If this box runs an older",d.dim)
U("EEPROM, reflash first: 'flash /bios.lua'.",d.dim)
U("The disk also mounts like any volume: 'drive mount "..au:sub(1,8).."'.",d.dim)else
U(string.format("Wrote %d files, %d failed; boot blob: %s.",az,aA,aI and"ok"or
("FAILED ("..tostring(aP)..")")),d.error)end;return end;local ag=af[1]
if not ag then
U("Usage: deploy <mount-point>   |   deploy drive <addr>  (raw disk, needs blockfs)",d.dim)
U("  Creates a TOS install disk on a mounted drive (Tier 2, 2 MB, or larger).",d.dim)U("  e.g. deploy /mnt/disk_ab12",d.dim)
U("  Insert the disk on another OpenOS computer and run:",d.dim)U("    # /mnt/<disk>/install.lua",d.dim)return end;ag=e.normalize(ag)if#ag>1 and ag:sub(-1)=="/"then
ag=ag:sub(1,-2)end
local aq={"/","/tos","/etc","/var","/usr","/home","/root","/public"}
for at,as in ipairs(aq)do
if ag==as or ag:sub(1,#as+1)==as.."/"then
U(
"Refusing to deploy onto '"..ag.."' (would overwrite system).",d.error)
U("Deploy only to an external mount, such as a second drive under /mnt.",d.dim)return end end;if not e.exists(ag)or not e.isDirectory(ag)then
U(
"Target does not exist or is not a directory: "..ag,d.error)return end
U(
"Creating TOS install disk on "..ag.." ...",d.title)local al={}
do local av,at=pcall(require,"system_manifest")
local au=function()return false end
if e.exists("/etc/stripped.cfg")then
local ax,aw=pcall(require,"kernel.strip")if ax and type(aw)=="table"then au=aw.isStripped end end;local as=0
if av and type(at)=="table"then
for ax,aw in ipairs(at)do
if type(aw)=="table"and
type(aw.path)==x then if
au(aw.path)and not e.exists(aw.path)then as=as+1 else al[#al+1]=aw.path end end end end;if as>0 then
U(string.format("  %d stripped file(s) are not copied (`strip list`).",as),d.dim)end
if#al==0 then
U("  WARN: system_manifest not loadable, using minimal file list",d.warning)
al={"/init.lua","/tos/kernel/init.lua","/tos/kernel/hal.lua","/tos/kernel/event.lua","/tos/kernel/process.lua","/tos/kernel/fs.lua","/tos/kernel/display.lua","/tos/kernel/log.lua","/tos/kernel/serialize.lua","/tos/shell/init.lua"}end end;local an=512;local ah,ao=0,{}local ak={}for at,as in ipairs(al)do ak[#ak+1]=as end;ak[#ak+
1]=C;ak[#ak+1]=B
for at,as in ipairs(ak)do
if e.exists(as)then
local aw,ax=pcall(e.size,as)
ah=ah+ ((aw and tonumber(ax))or 0)local av=ag..as
if e.exists(av)then local ay,az=pcall(e.size,av)ah=ah- (
(ay and tonumber(az))or 0)else ah=ah+an end;local au=as:match(G)
while au and au~=""and not ao[au]do ao[au]=true;if not e.exists(ag..
au)then ah=ah+an end;au=au:match(G)end end end;local am=e.spaceFree and e.spaceFree(ag)
if am then
if ah>am then
U(string.format(
"TOS will not fit on %s: it needs %s, and %s is free.  ".."[E-306 ERR_DRIVE_TOO_SMALL]",ag,h(ah),h(am)),d.error)
U("Nothing was copied. A Tier 2 drive (2 MB) holds an install disk; a floppy ".."(512 KB) does not.",d.dim)return end
U(string.format(" Needs %s; %s free on the target",h(math.max(0,ah)),h(am)),d.dim)end
local ar={"/tos/","/tos/kernel/","/tos/kernel/net/","/tos/shell/","/tos/compat/","/tos/peripheral/"}for at,as in ipairs(ar)do e.makeDirectory(ag..as)end
local ai,aj,ap=0,0,0
for at,as in ipairs(al)do
if e.exists(as)then local au,av=e.copy(as,ag..as)if au then ai=ai+1 else
U("  FAIL "..as..": "..
tostring(av),d.error)aj=aj+1 end else ap=ap+1 end end
if e.exists(C)then if e.copy(C,ag..C)then ai=ai+1 else aj=aj+1 end end
if e.exists(B)then
do local as,at=e.copy(B,ag..B)
if as then ai=ai+1
U("  Copied install.lua (automated installer)",d.highlight)else
U("  FAIL writing install.lua: "..tostring(at),d.error)aj=aj+1 end end else
U("  WARNING: /install.lua not found on boot drive",d.error)
U("  The install disk will not have an automated installer.",d.dim)end;U("",d.fg)
if aj==0 then
U("Install disk created: "..ai.." files",d.highlight)U("",d.fg)
U("On the target machine (OpenOS), run:",d.dim)U("  # "..ag..B,d.fg)
U("Or insert the disk and run: /mnt/<disk>/install.lua",d.dim)else
U(ai.." files copied, "..aj.." failed",d.error)end end
b.chat=function(af,U)if w.needsTabs(a,U,"chat")then return end
if not o then U(J,d.error)return end;local ah,ag=pcall(require,"shell.panels.chatapp")
if not ah then U("Chat unavailable: "..
tostring(ag),d.error)return end;ag.open(a)end
local function T(U)local ah,af=pcall(require,"shell.ext")
if
ah and type(af)=="table"and af.resolvePeer then return af.resolvePeer(U)end
local ag=_G._TOS and _G._TOS.net and _G._TOS.net.aliases;if type(U)==x and ag and ag.resolve then local ai=ag.resolve(U)
if ai then return ai end end;return U end
local V={["fs.read"]=true,["fs.write"]=true,["compat.io"]=true,[L]=true,["load"]=true,["net"]=true,["peripheral.modem"]=true,["peripheral.redstone"]=true,["peripheral.robot"]=true,["peripheral.inventory"]=true,["peripheral.tape"]=true}
b.lua=function(af,U)if not p(U)then return end
pcall(function()local aq=require(H)if aq and aq.info then
aq.info("repl",
"REPL session opened by "..tostring(a.who or"?"))end end)
if af[1]then local as=w.codeArg(a,af,1)
pcall(function()local ax=require(H)if ax and ax.info then
ax.info("repl","["..tostring(
a.who or"?").."] "..as:sub(1,120))end end)
local au=R{name="lua",caps=V,stdout=function(ax)U(ax,d.fg)end}local ar,av=load(P..as,"=lua","t",au)if not ar then
ar,av=load(as,"=lua","t",au)end;if not ar then
U(E..tostring(av),d.error)return end;local aq=table.pack(pcall(ar))
local aw,at=pcall(require,O)
if not aq[1]then if not
(aw and type(at)=="table"and at.exitStatus and
at.exitStatus(aq[2])~=nil)then
U(tostring(aq[2]),d.error)end;return end
if aq.n>1 then local ax={}
for ay=2,aq.n do ax[#ax+1]=tostring(aq[ay])end;U(table.concat(ax,"  "),d.highlight)end;return end;local am=z.uptime()f.fill(1,1,j,m," ",d.fg,d.bg)
f.fill(1,1,j,1," ",d.bar_fg,d.bar_bg)
f.set(1,1," Lua REPL  type 'exit' to quit",d.bar_fg,d.bar_bg)
f.set(1,1," Lua REPL  'exit' to quit | blank line runs/cancels a block",d.bar_fg,d.bar_bg)local ag=2;local ah={}
local function aj(aq,ar)if ag>m-1 then local as=f.getGpu()if as and as.copy then
as.copy(1,3,j,m-3,0,-1)end;f.fill(1,m-1,j,1," ",d.fg,d.bg)
ag=m-1 end;f.set(1,ag,tostring(aq):sub(1,j),
ar or d.fg,d.bg)ag=ag+1 end;local function an(aq)
return type(aq)==x and aq:find("<eof>",1,true)~=nil end;local ai={}local ak
local ao,ap=pcall(require,"shell.quitkey")local al=false
while true do
if ag>m-1 then f.getGpu().copy(1,3,j,m-3,0,-1)f.fill(1,
m-1,j,1," ",d.fg,d.bg)ag=m-1 end;local as=#ai>0;local au=as and">> "or"> "
f.fill(1,ag,j,1," ",d.fg,d.bg)f.set(1,ag,au,d.highlight,d.bg)local aq=""local ar=#ah+1
local at=#au+1
while true do f.fill(at,ag,j-at+1,1," ",d.fg,d.bg)
f.set(at,ag,aq.."_",d.fg,d.bg)local ax,ay,av,aw=c.pullSignal()
if ax=="key_down"then
if ao and ap.is(av,aw,true)then
al=true;break elseif aw==28 then break elseif aw==14 then if#aq>0 then aq=aq:sub(1,-2)end elseif aw==200 then if ar>1 then ar=ar-1;aq=
ah[ar]or""end elseif aw==208 then if ar<#ah then ar=ar+1;aq=ah[ar]or""else ar=#ah+
1;aq=""end elseif av and av>=32 and av<127 then aq=aq..
string.char(av)end elseif ax=="clipboard"and type(av)==x then
aq=aq..av:gsub("\r","")local az=aq:find("\n",1,true)
if az then aq=aq:gsub("\n"," ")end end end;ag=ag+1;if al or
((aq=="exit"or aq=="quit")and not as)then break end
if aq==""and not as then elseif
aq==""and as then ai={}aj("(cancelled)",d.dim)else ai[#ai+1]=aq
local av=table.concat(ai,"\n")local ax,ay=load(P..av,"=repl","t")if not ax then
ax,ay=load(av,"=repl","t")end;if not ax and an(ay)then goto repl_continue end
ai={}ah[#ah+1]=av
pcall(function()local aA=require(H)if aA and aA.info then
aA.info("repl","["..

tostring(a.who or"?").."] "..av:gsub("\n"," ; "):sub(1,120))end end)ak=ak or
R{name="repl",caps=V,stdout=function(aA)aj(aA,d.fg)end}
local aw,az=load(P..av,"=repl","t",ak)if not aw then aw,az=load(av,"=repl","t",ak)end
if aw then
local aC,aA=pcall(aw)local aD,aB=pcall(require,O)
local aE=
not aC and aD and type(aB)=="table"and aB.exitStatus and aB.exitStatus(aA)~=nil;if aE then break end
if aC then
if aA~=nil then aj(tostring(aA),d.highlight)end else aj(tostring(aA),d.error)end else aj(E..tostring(az),d.error)end end::repl_continue::end
pcall(function()local aq=require(H)if aq and aq.info then
aq.info("repl",string.format("REPL session closed by %s (%.1fs, %d cmds)",tostring(
a.who or"?"),z.uptime()-am,#ah))end end)end
b.rsh=function(af,U)if not k(U)then return end
if not af[1]or not af[2]then
U("Usage: rsh <peer> <lua>   e.g. rsh two print(1+2)",d.dim)
U("  Code with | < or > in it: rsh two 'print(6 | 1)'",d.dim)return end;if not o then U(J,d.error)return end
local ai,aj=pcall(require,"kernel.net.remote")
if not ai then U("Remote module unavailable",d.error)return end;local ag=T(af[1])local ak=w.codeArg(a,af,2)U("Executing on "..
ag:sub(1,8).."...",d.dim)
local ah,al=aj.execute(ag,ak)
if ah then U(ah,d.fg)else U(E..tostring(al),d.error)end end;b.ssh=b.rsh
b.scp=function(af,U)if not k(U)then return end
if not af[1]or not af[2]then
U("Usage: scp <peer>:<remote_path> <local_path>",d.dim)
U("  Copies a file from a TRUSTED peer's /public.",d.dim)return end;if not o then U(J,d.error)return end
local ai,aj=pcall(require,"kernel.net.transfer")
if not ai then U("Transfer module unavailable",d.error)return end;local ag,ah=af[1]:match("^([^:]+):(.+)$")
if ag then local ak=T(ag)
local al=u(af[2])
U("Downloading "..ah.." from "..
ag.. (
ak~=ag and(" ("..ak:sub(1,8)..")")or"").."...",d.dim)local am,an=aj.request(ak,ah,al)if am then q()
U("Downloaded: "..ah.." -> "..al,d.highlight)else
U("Transfer failed: "..tostring(an),d.error)end else
U("Usage: scp <peer>:<remote_path> <local_path>",d.dim)end end;b.share=b.scp
b.overlay=function(af,U)if not p(U)then return end
local al,ah=pcall(require,"kernel.cowfs")
if not al then U("Overlays are not on this install.",d.error)return end;local ai=(af[1]or y):lower()local ag=_G._TOS.overlay;local ak=ag and
ag.root;local aj=ak and ag.lower or
require("kernel.fs").rootProxy()
if ai==y then
if ak then
local am=ag.root.changes()
U(string.format("Root overlay: writes land on %s%s",ag.disk:sub(1,8),
ag.reset and", forgotten at every boot"or""),d.highlight)
U(#am.." change(s) so far. 'overlay changes' lists them.",d.dim)elseif ag and ag.missing then
U("The overlay's disk "..tostring(ag.missing):sub(1,8)..
" is not here.",d.error)
U("This is the real root, and every write is permanent.",d.warning)else
U("No overlay: writes land on the real root.",d.fg)
U("Usage: overlay on <disk> [--reset] | off | changes | merge | drop",d.dim)end elseif ai=="on"then local an,ao
for aq=2,#af do
if af[aq]=="--reset"then ao=true elseif af[aq]:sub(1,1)=="-"then
U(
"Unknown option '"..af[aq].."'. Nothing was done.",d.error)return else an=af[aq]end end
if not an then U("Usage: overlay on <disk> [--reset]",d.dim)return end;local am={}
for aq in v.list("filesystem")do local as,ar=pcall(v.proxy,aq)
if as and ar and
(
aq:sub(1,#an)==an or(ar.getLabel and ar.getLabel()==an))then am[#am+1]=aq end end;if#am~=1 then
U(#am==0 and("No disk matches: "..an)or(
"Several disks match: "..an),d.error)return end
local ap=v.proxy(am[1])
if am[1]==aj.address or am[1]==z.tmpAddress()then
U("That disk cannot hold the writes: it is what they would change, or it is tmpfs.",d.error)elseif ap.isReadOnly()then U("That disk is read-only.",d.error)elseif
aj.isReadOnly and aj.isReadOnly()then
U("The real root is read-only, so this is chosen at each boot instead.",d.warning)else local aq,ar=ah.saveConfig(aj,am[1],ao)if not aq then
U(tostring(ar),d.error)return end
U("From the next boot, writes land on "..
am[1]:sub(1,8).. (ao and
" and are forgotten at every boot."or"."),d.highlight)
U("It is no longer mounted from then on: whoever can write it can change the kernel.",d.dim)end elseif ai=="off"then if not aj.exists(ah.CONFIG)then
U("No overlay is set.",d.dim)return end;aj.remove(ah.CONFIG)
U("From the next boot this is the real root. What is in the layer stays there.",d.highlight)elseif not ak then U("There is no overlay running.",d.dim)elseif ai=="changes"then
local am=ag.root.changes()for ao,an in ipairs(am)do
U((an.removed and"- "or"+ ")..an.path,d.fg)end
U(#am.." change(s).",d.dim)elseif ai=="merge"then
if ag.lower.isReadOnly and ag.lower.isReadOnly()then
U("The real root is read-only, so there is nothing to merge into.",d.error)
U("Install to a writable disk from the boot offer instead.",d.dim)return end;local am,an=ah.merge(ag)if not am then
U("Stopped: "..
tostring(an)..". Nothing was lost, and this can be run again.",d.error)return end
ah.drop(ag)
U(am.." change(s) written to the real root. Reboot to finish.",d.highlight)elseif ai=="drop"then local am,an=ah.drop(ag)if not am then U(tostring(an),d.error)
return end
U("Everything in the layer goes at the next boot.",d.highlight)else
U("Usage: overlay on <disk> [--reset] | off | changes | merge | drop",d.dim)end end
b.strip=function(af,U)if not p(U)then return end;local al,ai=pcall(require,"kernel.strip")
if not
al then U("Stripping is not on this install.",d.error)return end;local aj=(af[1]or"list"):lower()local ag,ak={},{}local ah=2
while
ah<=#af do local am=tostring(af[ah])
if am=="--from"then ag.from=af[ah+1]
ah=ah+1 elseif am:sub(1,2)=="--"then ag[am:sub(3)]=true else ak[#ak+1]=am end;ah=ah+1 end
if aj=="list"then local am=ai.list()if#am==0 then
U("This install defines no feature groups.",d.dim)return end
U(string.format(" %-10s %5s %9s  %s","Group","Files","On disk","State"),d.title)
for ao,an in ipairs(am)do
local ap=an.stripped and"stripped"or
(an.present==an.files and"here"or
string.format("%d of %d here",an.present,an.files))
U(string.format(" %-10s %5d %8dK  %s",an.name,an.files,math.ceil(an.bytes/1024),ap),
an.stripped and d.dim or d.fg)end
U("'strip <group>' takes one off; 'strip restore <group>' puts it back.",d.dim)elseif aj=="restore"then local an=ak[1]if not an then
U("Usage: strip restore <group> [--from <mount>] [--online [--unanchored]]",d.dim)return end;if ag.from==true or
ag.from==""then
U("--from needs the mount of a TOS disk, e.g. --from /mnt/disk_5e55",d.error)return end
local ao,am=ai.restore(nil,an,{online=ag.online,unanchored=ag.unanchored,from=
ag.from and u(ag.from)or nil,unverified=ag.unverified})
if ao==false and type(am)==x then U(am,d.error)return end
for aq,ap in ipairs(am.lines or{})do U(tostring(ap.text),d.dim)end
if ao then
U(string.format("'%s' is back: %d file(s).",an,am.restored),d.highlight)else
U(string.format("%d file(s) of '%s' are still not here:",#am.missing,an),d.warning)for ah=1,math.min(#am.missing,8)do
U("  "..am.missing[ah],d.warning)end
U("Bring them from a TOS disk with 'strip restore "..
an.." --from <mount>',",d.dim)
U("or from the published release with '--online' (an internet card).",d.dim)end else local am=aj;local ap=ai.groups()if not ap[am]then
U("No feature group called '"..
am.."'. 'strip list' shows them.",d.error)return end;local ar=#ap[am]local as,at=ai.check(
nil,am,{noCopy=ag["no-copy"]})if
not as then U(tostring(at),d.error)return end
local aq=string.format(
"Strip '%s': delete its %d file(s) from this machine.\n\n"..
"This is destructive. It comes back only from a TOS disk ('strip restore %s ".."--from <mount>') or the network ('--online').",am,ar,am)local ao
if S then
ao=S(aq,"strip",{title="Strip a feature group",style="warning",yes="Strip",no="Keep"})elseif n then
ao=n(aq,{title="Strip a feature group",yes="Strip",no="Keep"})end
if not ao then U("Nothing was stripped.",d.dim)return end
local au,an=ai.strip(nil,am,{noCopy=ag["no-copy"]})if not au then U(tostring(an),d.error)return end
U(string.format("Stripped '%s': %d file(s), about %dK freed.",am,an.removed,math.ceil(
an.freed/1024)),d.highlight)if#an.failed>0 then
U(#an.failed..
" file(s) could not be removed: "..table.concat(an.failed,", "),d.warning)end
U(
"Reboot to run without it. 'strip restore "..am.."' puts it back.",d.dim)end end
b.screen=function(af,U)local ah,ag=pcall(require,"kernel.screen")if not ah then
U("Screen module unavailable",d.error)return end
if af[1]=="res"then
local aj=f.getGpu and f.getGpu()local al,am=f.getSize()local ao,ap=al,am
if aj then
local aw,av,ax=pcall(aj.maxResolution)if aw and av then ao,ap=av,ax end end;local ai=i.getConfig and i.getConfig()local aq=af[2]
if not aq then
U("=== Screen Resolution ===",d.title)
U(string.format("Current : %dx%d",al or 0,am or 0),d.fg)
U(string.format("Maximum : %dx%d",ao or 0,ap or 0),d.dim)
if aj and aj.getScreen then local aw,av=pcall(aj.getScreen)
if aw and type(av)==x then
local ay,ax,az=pcall(require(L).invoke,av,"getAspectRatio")if ay and ax then
U(string.format("Blocks  : %dx%d (physical)",ax,az),d.dim)end end end
U("Policy  : ".. ((ai and ai.get and ai.get("screenRes"))or
"auto"),d.fg)
U("Set: screen res <auto|max|WxH>   (e.g. screen res 80x25)",d.dim)return end;if not k(U)then return end;local ak=tostring(aq):lower()
if

ak~="auto"and ak~="max"and not ak:match("^%d+%s*[x×]%s*%d+$")then U("Usage: screen res <auto|max|WxH>",d.error)return end;if ai and ai.set then ai.set("screenRes",ak)
if ai.save then ai.save()end end
ag.setPolicy(ag.specFromConfig(ai))local as,at,ar=ag.fitDisplay(a.displayIdx)
local au,an=pcall(require,"shell.panels.state")
if au and an and an.recomputeLayout then an.recomputeLayout(a)end;if c.drawAll then pcall(c.drawAll)end
U(string.format("Resolution -> %dx%d (policy '%s')",
as or al or 0,at or am or 0,ak),d.highlight)if ar then U(ar,d.warning)end
U("Applied now and saved for next boot.",d.dim)return end
if af[1]=="list"or not af[1]then local ai=ag.list()if#ai==0 then
U("No displays",d.dim)return end
for ak,aj in ipairs(ai)do
local al=aj.active and" * "or"   "
U(string.format("%s%d: %s (%dx%d %d-bit)",al,aj.index,aj.label,aj.w,aj.h,aj.depth),d.fg)end elseif af[1]=="next"then ag.next()
U("Switched to: "..ag.active().label,d.highlight)elseif tonumber(af[1])then
if ag.setActive(tonumber(af[1]))then
U("Switched to screen "..af[1],d.highlight)else U("Invalid screen index",d.error)end else
U("Usage: screen [list|next|<index>|res [auto|max|WxH]]",d.dim)end end
local function X(U)
return
function(ag,af)local ai,ah=pcall(require,"shell.ext")
if ai and ah[U]then
ah[U](ag,{K=i,E=t,P=r,F=e,D=f,U=W,o=af,st=g,computer=z,cwd=a.cwd})else if U=="logout"then t.push("tos_logout",a.displayIdx)else
af("Extension unavailable (low RAM?)",d.error)end end end end;for af,U in
ipairs({"net","ping","hostname","config","battery","audio"})do b[U]=X(U)end end