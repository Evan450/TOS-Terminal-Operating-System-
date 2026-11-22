
local ai,aj,ak,S,T,Y,Z,W,al,U,_,am,an,ao,aa,V,ap,ab,aq,ac,ar,as,ad,at,ae,af,X,ag,ah,au,av,aw,ax,P,Q,ay="  %-20s %s -> %s"," from ","(--dry-run: nothing was changed)","--allow-unsigned","--allow-unverified","--dry-run","--dryrun","--force","A count is a whole number, 1 or more, not '","Aborted.","Cancel","Cannot read: ","From repos nobody configured: ","Mount failed","No user system","Refused: ","admins","compact","computer","danger","disabled","enable","filesystem","floppy","install","kernel.pkg","kernel.pkgsign","number","remove","repair","service","setTier unavailable","shell.panels.tabs","status","string","version"local R=require(aq)local O=require("component")
local N=require("shell.panels.helpers")
return
function(b,a,c)local i,K,j,e,L,g=a.K,a.E,a.P,a.F,a.D,a.U;local M,l,m=a.SC,a.NM,a.st;local d=a.T;local az=a.tier
local aA,C=a.W,a.H;local r=c.rp;local s=c.openViewTab;local F=c.openEditTab;local G=c.refreshBrowser
local aB=c.canRead;local aC=c.canWrite;local aD=c.canAccess;local p=c.rootOnly;local f=c.adminOnly
local t=c.makeProgramEnv;local q=N.fmtSz
local aE=function(D)return N.expandBuf(a,D)end;local h=c.promptInput;local k=c.confirm;local o=c.confirmTyped
b.kill=function(E,D)
if not f(D)then return end
if not E[1]then D("Usage: kill <pid>",d.dim)return end;local aF=tonumber(E[1])
if aF then local aG,aH=j.kill(aF)
if aG then
D("Killed PID "..aF,d.highlight)else D(tostring(aH),d.error)end else D("Invalid PID",d.error)end end
b.fg=function(E,D)if not f(D)then return end
if not E[1]then D("Usage: fg <pid>",d.dim)return end;local aF=tonumber(E[1])if not aF or not j.get(aF)then
D("No such process",d.error)return end
local aG,aH=j.setForeground(aF,a.displayIdx)if not aG then
D(tostring(aH or"Cannot foreground that process"),d.error)return end
D("Foreground: PID "..aF,d.highlight)end
b.verify=function(E,D)if not f(D)then return end
local aF=E and E[1]and tostring(E[1]):lower()
if aF=="anchor"then local aI=false
for aL=2,#E do
local aM=tostring(E[aL]):lower()if aM=="--clear"or aM=="clear"then aI=true end end
if aI then if not i.clearManifestAnchor then
D("This TOS build cannot clear the anchor.",d.error)return end
local aL,aM=i.clearManifestAnchor()
if aL then
D("Manifest anchor cleared. `doctor` will report it un-anchored.",d.highlight)else
D("Could not clear the anchor: "..tostring(aM),d.error)end;return end;if not i.anchorManifestHash then
D("This TOS build has no manifest anchoring.",d.error)return end
D("Anchoring records THIS system's manifest hash in the EEPROM.",d.dim)
D("Only do it on a system you trust (fresh install, or verified).",d.dim)local aK,aJ=i.anchorManifestHash()
if aK then
D("Anchored: "..
tostring(aJ):sub(1,32).."...",d.highlight)
D("Your boot address was preserved; changing the boot device clears it.",d.dim)else
D("Anchor failed: "..tostring(aJ),d.error)end;return end
D("=== File integrity (every system file vs the manifest) ===",d.title)
D("Checking presence, syntax, and declared hashes...",d.dim)D("")
local aG,aH=pcall(i.verifySystem,function(aI,aJ)D(aI,aJ)end)
if not aG then D("verify: "..tostring(aH),d.error)end;D("")
D("This checks FILES. For runtime health (memory/power/services), run 'doctor'.",d.dim)
D("It compares against the MANIFEST. To catch a file that changed since you",d.dim)
D("knew the system was good — and to put it back — use 'srm scan' / 'srm repair'.",d.dim)end;local x=1280
local n={tofu="trusted keys, or a new key you approve; never unsigned.",trusted="trusted keys only.",off="nothing; configured repos only."}
local function u(E,D,aF)local aG=tostring(E)
if not
(aG:find("not enough memory",1,true)or
aG:find("not enough free memory",1,true)or aG:find("Out of memory",1,true))then return end
local aH=math.floor(
(R.totalMemory and R.totalMemory()or 0)/1024)
if aH<x then
D(string.format("%s needs %d KB of RAM; this machine has %d KB.",aF,x,aH),d.dim)else
D("Something else is holding the memory it needs: close other tabs or ".."programs, or reboot, and try again.",d.dim)end end;local H={list=true,search=true,available=true,info=true}
b.pkg=function(E,D)if E[1]and
not H[E[1]]and not f(D)then return end
local aK,aF=N.requireRoomy(a,af,"admin")if not aK or not aF then local aM=N.loadFailure("pkg",aF)D(aM,d.error)
u(aM,D,"The package manager")return end;local aG=E[1]
local function aI(aM)
for aO,aN in
ipairs(aM or{})do local aP=aF.info and aF.info(aN)
if
type(aP)=="table"and aP.kind==av then local aQ={}
for aO,aR in ipairs(aP.files or{})do
local aS=tostring(aR):match("^/etc/rc%.d/(.+)%.lua$")if aS then aQ[#aQ+1]=aS end end
if#aQ>0 then
local aR=type(aP.service)=="table"and aP.service.defaultState==ar
D(string.format(
aR and"  %s's service is installed switched off. To start it: service start %s"or"  %s runs as a service from the next boot. To start it now: service start %s",aN,table.concat(aQ,", ")),d.dim)end end end end
local function aJ()local aM={}
for aO,aN in
ipairs((aF.list and aF.list())or{})do
local aP=type(aN)=="table"and aN.name or aN;if type(aP)==Q then aM[aP]=true end end;return aM end
local function aL(aM,aN)
local aO=((aM.name or"").." ".. (aM.description or"")..
" ".. (aM.category or"")):lower()return aO:find(aN:lower(),1,true)~=nil end
local function aH(aM,aN)local aO=2
while aO<=#E do local aP=tostring(E[aO])
if aM[aP]=="value"then aO=aO+1 elseif
aP:sub(1,2)=="--"and not aM[aP]then
D(string.format("pkg %s: unknown option '%s' -- nothing was done.",tostring(aG),aP),d.error)D("Options: "..aN,d.dim)return true end;aO=aO+1 end;return false end
if not aG or aG=="list"then local aM=aF.list()if#aM==0 then
D("No packages installed.",d.dim)return end
D(string.format(" %-24s %-10s %s","name",ay,"kind"),d.title)
for aO,aN in ipairs(aM)do
D(string.format(" %-24s %-10s %s%s",aN.name:sub(1,24),(aN.version or"?"):sub(1,10),
aN.kind or"?",aN.enabled==false and"  (disabled)"or""),
aN.enabled==false and d.dim or d.fg)end elseif aG=="search"or aG=="available"then
local aM=aF.listAllAvailable({includeRemote=true})
if#aM==0 then D("No packages available.",d.dim)
D("Looked on disk under /usr/repo, /var/repo and /mnt/*",d.dim)local aP=aF.repos and aF.repos()or{}
if#aP==0 then
D("No remote repos are configured — add one with:",d.dim)
D("  pkg repo add <name> <https://host/path>",d.dim)else
D(#aP.." remote repo(s) configured but none answered.",d.dim)
D("That usually means no internet card, or the host is",d.dim)
D("unreachable. `pkg repo list` shows what is configured.",d.dim)end;return end;local aN=E[2]
if aN then local aP={}
for aR,aQ in ipairs(aM)do if aL(aQ,aN)then aP[#aP+1]=aQ end end;if#aP==0 then
D("Nothing available matches '"..aN.."'. `pkg search` lists everything.",d.dim)return end;aM=aP end
table.sort(aM,function(aP,aQ)
if
(aP.category or"misc")~= (aQ.category or"misc")then return
(aP.category or"misc")< (aQ.category or"misc")end;return(aP.name or"")< (aQ.name or"")end)
D(string.format(" %-20s %-10s %s","name",ay,"source"),d.title)local aO=nil
for aQ,aP in ipairs(aM)do local aR=aP.category or"misc"if aR~=aO then aO=aR
D("  ["..aR.."]",d.dim)end
local aS=aP.remote and
("repo:"..tostring(aP.repo or"?"))or tostring(aP.root or"?")
D(string.format(" %-20s %-10s %s",(aP.name or"?"):sub(1,20),(aP.version or"?"):sub(1,10),aS),d.fg)end elseif aG=="trust"then local aM=(E[2]or"list"):lower()
if aM=="list"then
local aN=aF.trustList()
if#aN==0 then
D("No publisher keys are trusted on this machine.",d.dim)
D("Every package therefore reads as unsigned or as signed-by-an-",d.dim)
D("unknown-key, and your admin privilege is the only gate.",d.dim)
D("Add one:  pkg trust add <name> <64-hex-key>",d.dim)else local aO=16
for aR,aQ in ipairs(aN)do aO=math.max(aO,#aQ.label)end;local aP=" %-"..aO.."s %s"
D(string.format(aP,"name","fingerprint"),d.title)for aR,aQ in ipairs(aN)do
D(string.format(aP,aQ.label,aQ.fingerprint),d.fg)end;D("",d.dim)
D("Compare a fingerprint with the publisher over a channel that is",d.dim)
D("NOT the disk it came on. A key that arrives with the package it",d.dim)D("signs proves nothing at all.",d.dim)end
D(string.format("Unsigned packages are currently %s.",aF.trustRequired()and"REFUSED"or
"allowed (admin gate only)"),
aF.trustRequired()and d.highlight or d.dim)
D(an..n[aF.discoveredPolicy()].."  (pkg trust discovered)",d.dim)elseif aM=="discovered"then local aN=(E[3]or""):lower()if aN==""then D(an..
n[aF.discoveredPolicy()],d.fg)
D("Usage: pkg trust discovered tofu|trusted|off",d.dim)return end
if not n[aN]then
D("Usage: pkg trust discovered tofu|trusted|off",d.dim)D("  tofu     "..n.tofu,d.dim)
D("  trusted  "..n.trusted,d.dim)D("  off      "..n.off,d.dim)return end
local aO,aP=aF.trustDiscovered(aN,{session=N.sessionOf(a)})
if not aO then D(V..tostring(aP),d.error)return end;D(an..n[aN],d.highlight)elseif aM=="add"then
if
not(E[3]and E[4])then
D("Usage: pkg trust add <name> <64-hex-public-key>",d.dim)
D("<name> is YOUR label for the publisher — it is how you will",d.dim)
D("refer to them locally, and has nothing to do with whatever",d.dim)D("name their disk claims.",d.dim)return end
local aN,aO=aF.trustAdd(E[3],E[4],{session=N.sessionOf(a)})
if not aN then D(V..tostring(aO),d.error)return end;D("Trusted '"..E[3].."'.",d.highlight)
D("Packages signed by this key will now install without a fresh",d.dim)
D("judgement call. That is the point, and the cost.",d.dim)elseif aM==ah or aM=="rm"then if not E[3]then
D("Usage: pkg trust remove <name>",d.dim)return end
local aN,aO=aF.trustRemove(E[3],{session=N.sessionOf(a)})
if not aN then D(V..tostring(aO),d.error)return end
D("Removed '"..E[3].."'. Already-installed packages are",d.highlight)
D("unaffected — this changes what will be accepted from now on.",d.dim)elseif aM=="require"then local aN=(E[3]or""):lower()
if
aN~="on"and aN~="off"then D("Usage: pkg trust require on|off",d.dim)
D("`on` refuses unsigned packages outright. Consider what is on",d.dim)
D("your Optional Utilities disks before turning it on.",d.dim)return end
local aO,aP=aF.trustRequire(aN=="on",{session=N.sessionOf(a)})
if not aO then D(V..tostring(aP),d.error)return end
D("Unsigned packages are now "..
(aN=="on"and"REFUSED."or"allowed."),d.highlight)elseif aM=="key"then
if not E[3]then
D("Usage: pkg trust key <publisher-label>",d.dim)
D("Prints the public key you sign as under that label, and asks",d.dim)
D("for the passphrase without echoing it. Publish the key; never",d.dim)
D("the passphrase. The label is part of the key: the same",d.dim)
D("passphrase under a different label is a different identity.",d.dim)return end
if E[4]then
D("Too many arguments. Only the publisher label goes here — the",d.error)
D("passphrase is asked for separately, and must never be typed",d.dim)
D("on the command line where it is echoed and recalled.",d.dim)return end;if not h then
D("This needs an interactive prompt for the passphrase.",d.error)return end
local aN=h("Signing passphrase: ",96,true)if not aN or aN==""then D(U,d.dim)return end
local aO,aQ=aF.signingKey(aN,E[3])if not aO then D(tostring(aQ),d.error)return end
D(aO,d.highlight)local aR,aP=pcall(require,X)if aR and aP then
D("fingerprint "..aP.fingerprint(aO),d.dim)
D("signing as '"..tostring(aP.normalizeLabel(E[3])).."'",d.dim)end else
D("Usage: pkg trust [list|add|remove|require|key] ...",d.dim)end elseif aG=="verify-sig"or aG=="checksig"then if not E[2]then
D("Usage: pkg verify-sig <directory>",d.dim)
D("Says who signed a package WITHOUT installing it.",d.dim)return end
local aM,aN=aF.checkSignature(E[2])if not aM then D(tostring(aN),d.error)return end
D(
"Package: "..tostring(aN and aN.name or"?"),d.title)local aP,aO=pcall(require,X)
if aP and aO then for aR,aQ in ipairs(aO.describe(aM))do
D(aQ,aM.state==
"trusted"and d.highlight or(aM.state=="invalid"and d.error or
d.warning))end end elseif aG=="sign"then
if not E[2]then
D("Usage: pkg sign <directory> --as <publisher-name>",d.dim)
D("Signs the package's manifest with a key derived from a",d.dim)
D("passphrase you will be asked for. The signature covers the",d.dim)
D("MANIFEST, which covers the file hashes, which cover the files —",d.dim)
D("so sign AFTER the hashes are final, not before.",d.dim)return end;local aM
for aS=3,#E do if E[aS]=="--as"then aM=E[aS+1]end end
if not aM or aM==""then
D("Usage: pkg sign <directory> --as <publisher-name>",d.error)
D("--as is required: the label salts your signing key, so the same",d.dim)
D("passphrase under a different label is a different identity.",d.dim)
D("Use the same label every time — it is part of who you are.",d.dim)return end;if not h then
D("Signing needs an interactive prompt for the passphrase.",d.error)return end
local aN=h("Signing passphrase: ",96,true)
if not aN or aN==""then local aT,aS=pcall(require,X)
D(string.format("Aborted. A signing passphrase is required (%d+ characters).",
aT and aS and aS.KDF_MIN_PASS or 20),d.dim)
D("It IS the private key — the same passphrase always produces the",d.dim)
D("same key, on any machine, so make it long and keep it.",d.dim)return end
local aO,aP=aF.signPackage(E[2],aN,{session=N.sessionOf(a),signer=aM})if not aO then
D("Signing failed: "..tostring(aP),d.error)return end
D("Signed. Wrote "..tostring(aP),d.highlight)D("public key "..aO,d.fg)local aR,aQ=pcall(require,X)if
aR and aQ then
D("fingerprint "..aQ.fingerprint(aO),d.dim)end elseif aG=="repo"or aG=="repos"then
local aM=(E[2]or"list"):lower()
if aM=="list"then local aN=aF.repos()
if#aN==0 then
D("No remote repositories configured.",d.dim)
D("Add one:  pkg repo add <name> <https://host/path>",d.dim)
D("The URL is the directory holding the repo's programs.cfg.",d.dim)else local aP=14
for aS,aR in ipairs(aN)do aP=math.max(aP,#aR.name)end;local aQ=" %-"..aP.."s %s"
D(string.format(aQ,"name","url"),d.title)
for aS,aR in ipairs(aN)do
D(string.format(aQ,aR.name,aR.url),d.fg)if aR.description then
D(string.rep(" ",aP+2)..aR.description,d.dim)end end;D("",d.dim)
D("This list is the allowlist: what these serve installs like a disk.",d.dim)end;local aO=aF.knownRepos()
if#aO>0 then D("",d.dim)
D("Known (named by installed packages; not trusted):",d.title)
for aQ,aP in ipairs(aO)do
D(string.format(" %2d %s",aQ,aP.url),d.fg)if#aP.from>0 then
D("      from "..table.concat(aP.from,", "),d.dim)end end
D("Read only for what configured repos lack (pkg trust",d.dim)
D("discovered). Forget:  pkg repo forget <number|url|all>",d.dim)end elseif aM=="add"then
if not E[3]or not E[4]then
D("Usage: pkg repo add <name> <url> [description]",d.dim)
D("  url = the directory containing programs.cfg",d.dim)return end
local aN=#E>=5 and table.concat(E," ",5)or nil
local aO,aP=aF.addRepo(E[3],E[4],aN,{session=N.sessionOf(a)})
if aO then
D("Repo '"..E[3].."' added.",d.highlight)
D("It is now an accepted source of executable code for this",d.warning)
D("machine. 'pkg repo remove "..E[3].."' undoes that.",d.warning)else D(tostring(aP),d.error)end elseif aM==ah or aM=="rm"then if not E[3]then
D("Usage: pkg repo remove <name>",d.dim)return end
local aN,aO=aF.removeRepo(E[3],{session=N.sessionOf(a)})
if aN then
D("Repo '"..E[3].."' removed.",d.highlight)else D(tostring(aO),d.error)end elseif aM=="forget"then if not E[3]then
D("Usage: pkg repo forget <number|url|all>",d.dim)return end
local aO,aN=aF.forgetRepo(E[3],{session=N.sessionOf(a)})
if aO then
D(("Forgot %d known repo(s)."):format(aN or 0),d.highlight)else D(tostring(aN),d.error)end else
D("Usage: pkg repo [list|add <name> <url>|remove <name>|forget <n|url|all>]",d.dim)end elseif aG=="remote"then local aM=_G._TOS and _G._TOS.internet
if aM and not
aM.available()then
D(aM.status().reason or"internet is not available",d.warning)D("'internet' shows the details.",d.dim)return end;D("Contacting configured repositories...",d.dim)
local aN=aF.searchRemote({refresh=
E[2]=="--refresh"})if#aN==0 then
D("Nothing available. Check 'pkg repo list'.",d.dim)return end
D(string.format(" %-22s %-10s %s","name",ay,"repo"),d.title)
for aP,aO in ipairs(aN)do
D(string.format(" %-22s %-10s %s",(aO.name or"?"):sub(1,22),(
aO.version or"-"):sub(1,10),tostring(aO.repo)),d.fg)if aO.description then
D("   "..tostring(aO.description):sub(1,60),d.dim)end end;D("",d.dim)
D("Install one with:  pkg fetch <name>",d.dim)elseif aG=="fetch"then if aH({[T]=true,[S]=true},"--allow-unverified --allow-unsigned")then
return end;local aN,aO,aP=nil,false,false
for aS=2,#E do
local aT=tostring(E[aS])if aT==T then aO=true elseif aT==S then aP=true elseif not aN then aN=aT end end
if not aN then
D("Usage: pkg fetch <name> [--allow-unverified] [--allow-unsigned]",d.dim)
D("Downloads from a configured repo, then installs it.",d.dim)return end;D("Fetching '"..aN.."'...",d.dim)
local function aQ(aS)if
not(o and h)then return nil end
local aU="'"..
tostring(aS.name)..
"' is only in a repo this machine was not "..
"configured with:\n  "..

tostring(aS.repo)..
"\n"..
(
aS.by and(tostring(aS.by).." requires it.\n")or"")..

"\nIts signature is valid, but its key is not trusted here:\n  key "..
tostring(aS.fingerprint)..
"\n"..

(aS.signer and
('It calls its publisher "'..tostring(aS.signer)..
'" -- its own word, not proof.\n')or"")..
"\nCompare the fingerprint with the publisher somewhere that is NOT this repo. ".."Trusted, anything signed with this key installs from now on."
if not
o(aU,"trust",{title="A new publisher key",style="warning",yes="Trust",no="Refuse"})then
D("Refused the key "..

tostring(aS.fingerprint).." for '"..tostring(aS.name).."'.",d.dim)return nil end;local aT=h("Name this publisher (Enter refuses): ",48)if aT and
aT~=""then
D("Trusted the key "..
tostring(aS.fingerprint).." as '"..aT.."' (from "..
tostring(aS.repo)..").",d.highlight)end;return aT end
local aR,aM=aF.installRemote(aN,{session=N.sessionOf(a),allowUnverified=aO,allowUnsigned=aP,confirmKey=aQ})
if aR then
local aS=aM and aM.discovered and
(tostring(aM.discovered)..", a repo nobody configured")or("repo '"..
tostring(aM and aM.repo).."'")
D(string.format("Installed '%s' from %s (%d files, %d bytes).",aN,aS,(aM and aM.files)or 0,
(aM and aM.bytes)or 0),d.highlight)local c=aM and aM.dependencies;if type(c)=="table"and#c>0 then
D(
"  ...and what it requires: "..table.concat(c,", "),d.highlight)end else
D(tostring(aM),d.error)
if tostring(aM):find("hash",1,true)or
tostring(aM):find("unverified",1,true)then D("",d.dim)
D("That repo ships no file hashes, so TOS cannot check what it",d.dim)
D("sent. Re-run with --allow-unverified if you trust it.",d.dim)end end elseif aG=="outdated"or aG=="updates"then local aM=aF.outdated()
if#aM==0 then
D("Everything is up to date, against what's mounted and the repos you added.",d.highlight)
D("Insert another disk and re-run to check against it too.",d.dim)return end
D(string.format(" %-20s %-10s %-10s %s","name","installed","available","from"),d.title)
for aO,aN in ipairs(aM)do
D(string.format(" %-20s %-10s %-10s %s",aN.name:sub(1,20),tostring(aN.from):sub(1,10),tostring(aN.to):sub(1,10),
aN.remote and("repo "..tostring(aN.repo))or tostring(
aN.root or"?")),d.fg)end;D("",d.dim)
D("pkg upgrade <name>   or   pkg upgrade --all --yes",d.dim)elseif aG=="upgrade"then
if
aH({["--all"]=true,["--yes"]=true,[W]=true,[Y]=true,[Z]=true,[T]=true,[S]=true},"--all --yes/-y --force --dry-run --allow-unverified --allow-unsigned")then return end;local aQ,aR,aS,aT=false,false,false,false;local aU,aV=false,false;local aN={}
for aW=2,#E do
local aX=tostring(E[aW])
if aX=="--all"then aQ=true elseif aX=="--yes"or aX=="-y"then aR=true elseif aX==W then aS=true elseif
aX==Y or aX==Z then aT=true elseif aX==T then aU=true elseif aX==S then aV=true elseif aX:sub(1,2)~="--"then aN[#aN+1]=aX end end;local aM={}
if aQ then
for aX,aW in ipairs(aF.outdated())do aM[#aM+1]=aW end elseif#aN>0 then local aW={}
for aY,aX in ipairs(aF.outdated())do aW[aX.name]=aX end;for aY,aX in ipairs(aN)do
aM[#aM+1]=aW[aX]or{name=aX,from="?",to="?"}end else
D("Usage: pkg upgrade <name>… | --all [--yes] [--force] [--dry-run]",d.dim)
D("                   [--allow-unverified] [--allow-unsigned]",d.dim)
D("       pkg outdated   shows what has a newer version available",d.dim)return end
if#aM==0 then D("Nothing to upgrade.",d.highlight)return end
if aT then
D(string.format("Would upgrade %d package(s):",#aM),d.title)for aX,aW in ipairs(aM)do
D(string.format(ai,aW.name,tostring(aW.from),tostring(aW.to)),d.fg)end;D(ak,d.dim)return end
if aQ and not aR then
D(string.format("--all would upgrade %d package(s):",#aM),d.warning)for aX,aW in ipairs(aM)do
D(string.format(ai,aW.name,tostring(aW.from),tostring(aW.to)),d.fg)end
D("Add --yes to proceed.",d.dim)return end;local aO,aP=0,0
for aX,aW in ipairs(aM)do
local aZ=aW.remote and aF.upgradeRemote or aF.upgrade
local a_,aY=aZ(aW.name,{session=N.sessionOf(a),force=aS,allowUnverified=aU,allowUnsigned=aV})
if a_ then aO=aO+1
D(string.format(ai,aW.name,tostring(aY.from),tostring(aY.to)),d.highlight)if aY.dropped and#aY.dropped>0 then
D(string.format("      %d file(s) no longer shipped, removed",#
aY.dropped),d.dim)end
if
aY.enabled==false then D("      (was disabled; left disabled)",d.dim)end else aP=aP+1
D(string.format("  %-20s FAILED: %s",aW.name,tostring(aY)),d.error)end end
D(string.format("%d upgraded, %d failed.",aO,aP),aP>0 and d.warning or d.highlight)
if aO>0 then
D("Services keep their enabled/disabled state; restart them to run the",d.dim)
D("new code ('service stop <svc>' then 'service start <svc>').",d.dim)end elseif aG=="audit"then local aM,aN=E[2],E[3]
if not aM then
local aR=aF.audited and aF.audited()or{}if#aR==0 then D("No package is under audit.",d.fg)else
D("Under audit until reboot: "..
table.concat(aR,", "),d.warning)end
D("Usage: pkg audit <name> on|off   (root)   pkg audit <name>   (the report)",d.dim)return end
if aN=="on"or aN=="off"then
local aR,aS=aF.audit(aM,aN=="on",{session=N.sessionOf(a)})if not aR then D(tostring(aS),d.error)return end
if
aN=="on"then
D(aM.." runs with every auditable capability until reboot.",d.warning)
D("Use it, then read what it needed: pkg audit "..aM,d.dim)
D("Not seen this way: the peripheral capabilities and ipc.",d.dim)else
D(aM.." runs with what it declared again.",d.highlight)end;return end
if aN then D("Usage: pkg audit <name> on|off",d.dim)return end;local aP=aF.auditReport and aF.auditReport(aM)if not aP then
D(aM..
" is not under audit. Root: pkg audit "..aM.." on",d.dim)return end;if#aP==0 then
D(aM..
" has used nothing it did not declare, so far.",d.highlight)return end
D(string.format(" %-12s %-34s %s","needs","used","times"),d.title)local aQ={}
for aS,aR in ipairs(aP)do
D(string.format(" %-12s %-34s %d",aR.cap,aR.name:sub(1,34),aR.count),d.fg)aQ[aR.cap]=true end;local aO={}for aR in pairs(aQ)do aO[#aO+1]=aR end;table.sort(aO)
D(
"To grant them, the manifest would declare: "..table.concat(aO,", "),d.dim)elseif aG=="info"then
if not E[2]then D("Usage: pkg info <name>",d.dim)return end;local aM=aF.info(E[2])if not aM then
D("Not installed: "..E[2],d.error)return end
D(string.format(" name:        %s",aM.name),d.title)
D(string.format(" version:     %s",aM.version or"?"),d.fg)
D(string.format(" kind:        %s",aM.kind or"?"),d.fg)
if aM.lua or aM.tos then
D(string.format(" needs:       %s%s%s",
aM.lua and("Lua "..aM.lua.."+")or"",(aM.lua and aM.tos)and", "or"",
aM.tos and("TOS "..aM.tos)or""),d.fg)end;if aM.category then
D(string.format(" category:    %s",aM.category),d.fg)end;if aM.description then
D(string.format(" description: %s",aM.description),d.fg)end;if aM.author then
D(string.format(" author:      %s",aM.author),d.fg)end
D(string.format(" status:      %s",
aF.isEnabled(aM.name)and"enabled"or ar),
aF.isEnabled(aM.name)and d.highlight or d.dim)
if type(aM.commands)=="table"then local aN={}for aO in pairs(aM.commands)do
aN[#aN+1]=aO end
if#aN>0 then table.sort(aN)D(" commands:    "..
table.concat(aN,", "),d.fg)end end
if aM.requires and#aM.requires>0 then D(" requires:",d.fg)
for aO,aN in
ipairs(aM.requires)do local aP,aQ;if type(aN)=="table"then aP,aQ=aN.name,aN.version else
aP,aQ=aN:match("^(%S+)%s*(.*)$")end
D(string.format("   %s %s",aP,aQ or""),d.dim)end end;if aM.provides and#aM.provides>0 then
D(" provides:    "..
table.concat(aM.provides,", "),d.fg)end;if aM.recommends and
#aM.recommends>0 then
D(" recommends:  "..table.concat(aM.recommends,", "),d.dim)end;if aM.conflicts and
#aM.conflicts>0 then
D(" conflicts:   "..table.concat(aM.conflicts,", "),d.warning)end
if aM.origin=="openos"then
D(" origin:      OpenOS/OPPM package (runs on the compat layer)",d.warning)if aM.capsFromCompat then
D("              declared no capabilities — granted: "..
table.concat(aM.capabilities or{},", "),d.warning)end end
do local m=aM._sigState or"unsigned"
if m=="trusted"then
D(string.format(" signature:   signed by trusted publisher '%s'",tostring(aM._sigLabel)),d.highlight)elseif m=="unknown"then
D(" signature:   valid, but the key was not trusted at install time",d.warning)else D(" signature:   none (unsigned)",d.dim)end
if aM._sigKey then local aO,aN=pcall(require,X)
local aP=
(aO and aN and aN.fingerprint)and aN.fingerprint(aM._sigKey)or
aM._sigKey:sub(1,16)D("              key "..aP,d.dim)end
D(string.format(" integrity:   %s",
aM._unverified and"NOT verified (installed with --allow-unverified)"or"all files matched their declared hashes"),
aM._unverified and d.warning or d.dim)end elseif aG==ae or aG=="install-dir"or aG=="from-floppy"or aG==
"fromfloppy"then
if
aH({[T]=true,[S]=true,[W]=true,["--all"]=true,["--yes"]=true,[Y]=true,[Z]=true,["--key"]="value",["--prompts"]=true,["--classic"]=true},
"--all --yes/-y --dry-run --force --allow-unverified --allow-unsigned ".."--key <key> --prompts")then return end;local aO,aW,aT,aR=false,false,false,false;local aP,aN=false,false;local aS={}
for aZ=2,#E do
local a_=tostring(E[aZ])
if a_==T then aO=true elseif a_==S then aP=true elseif a_==W then aN=true elseif a_=="--all"then aW=true elseif
a_=="--yes"or a_=="-y"then aT=true elseif a_==Y or a_==Z then aR=true elseif a_=="--key"then elseif E[aZ-1]=="--key"then elseif
a_:sub(1,2)~="--"then aS[#aS+1]=a_ end end;local aQ=aS[1]local function aY(aZ)return
type(aZ)==Q and aZ:find("/",1,true)~=nil end;local aM
if aW then aM="all"elseif aG==
"install-dir"then aM="dir"elseif aG=="from-floppy"or aG=="fromfloppy"then aM=at elseif not aQ then
aM=at elseif aY(aQ)then aM="dir"elseif#aS>1 then aM="many"else aM="name"end
local function aX(a_,aZ)if aT or not(k or h)then return nil end
for ba=2,#aZ do local bb
if k then
bb=k("Two copies of '"..

tostring(a_)..
"' tie: the same "..
"trust, version and size, but different contents.\n\nKept:\n  "..tostring(aZ[1])..
"\nOther:\n  "..
tostring(aZ[ba]).."\n\nInstall the other copy instead?",{title="Which copy?",severity=ae,yes="Use other",no="Keep"})else
local bc=
h("Use "..tostring(aZ[ba])..
" for "..tostring(a_).." instead of "..
tostring(aZ[1]).."? [y/N]: ",4)or""
bb=bc:lower()=="y"or bc:lower()=="yes"end;if bb then return aZ[ba]end end;return aZ[1]end
local function aU(a_,aZ,ba)local bb={}for bc in pairs(a_ or{})do bb[#bb+1]=bc end
table.sort(bb)
for bd,bc in ipairs(bb)do local be=a_[bc]
D(aZ.."tie: "..
bc..aj..
tostring(be.chosen).. (be.asked and" (your choice)"or
" (the earliest)"),d.dim)for bd,bf in ipairs(be.over or{})do
D(aZ.."     over "..tostring(bf),d.dim)end end;if ba and#bb>0 then
D(aZ.."(a real install asks which copy to use; --yes keeps the earliest)",d.dim)end end
local function aV(aZ)
if#aZ==0 then D("Nothing to install.",d.dim)return end
if aR then
D(string.format("Would install %d package(s):",#aZ),d.title)local bb=0
for bd,bc in ipairs(aZ)do local be,bf
if aF.planByName then be,bf=aF.planByName(bc)end
if not be then D("  "..bc,d.fg)if bf then bb=bb+1
D("    would fail: "..tostring(bf),d.error)end else D("  "..bc,d.fg)local bg={}for bd,bh in
ipairs(be.order or{})do
bg[#bg+1]=(aF.info and aF.info(bh))and
(bh.." (installed)")or bh end
if#bg>1 then D("    order: "..
table.concat(bg,", "),d.dim)end;aU(be.ties,"    ",true)for bd,bh in ipairs(be.contradictions or{})do
D(
"    ! "..tostring(bh.text),d.warning)end
if#
(be.contradictions or{})>0 then
if aN then
D("    --force: would install past "..
#be.contradictions.." contradiction(s)",d.warning)else bb=bb+1
D("    would be refused (--force overrides)",d.error)end end end end;if bb>0 then
D(string.format("%d of %d would not install as things stand.",bb,#aZ),d.warning)end;D(ak,d.dim)return end;local ba,a_=0,0
for bc,bb in ipairs(aZ)do
local be,bd=aF.installByName(bb,{session=N.sessionOf(a),allowUnverified=aO,allowUnsigned=aP,force=aN,chooseCopy=aX})
if be then ba=ba+1
D(string.format("  %-20s installed%s",bb,
(#bd.skipped>0)and(" (deps present: "..
table.concat(bd.skipped,", ")..")")or""),d.highlight)aU(bd.ties,"    ")else a_=a_+1
D(string.format("  %-20s FAILED: %s",bb,tostring(bd)),d.error)end end
D(string.format("%d installed, %d failed.",ba,a_),a_>0 and d.warning or d.highlight)end
if aR and(aM=="name"or aM=="dir")then aV({aQ})return elseif aR and
aM==at then local aZ={}for ba,a_ in ipairs(aF.listAllAvailable()or{})do
if not(aF.info and
aF.info(a_.name))then aZ[#aZ+1]=a_.name end end
table.sort(aZ)
if#aZ==0 then D("Nothing to install.",d.dim)return end
D(string.format("Would offer %d package(s) to choose from:",#aZ),d.title)for ba,a_ in ipairs(aZ)do D("  "..a_,d.fg)end;D(ak,d.dim)
return end
if aM=="all"then
if not(aT or aR)then
D("--all installs EVERY package on every inserted disk and repo.",d.warning)
D("Add --yes to confirm, or --dry-run to see the list first.",d.dim)return end;local aZ={}for ba,a_ in ipairs(aF.listAllAvailable()or{})do
if not(aF.info and
aF.info(a_.name))then aZ[#aZ+1]=a_.name end end
table.sort(aZ)aV(aZ)return elseif aM=="many"then aV(aS)return end
if aM=="name"then local a_;for bb=3,#E do
if E[bb]=="--key"and E[bb+1]then a_=E[bb+1]end end
local ba,aZ=aF.installByName(aQ,{licenseKey=a_,session=N.sessionOf(a),allowUnverified=aO,allowUnsigned=aP,force=aN,chooseCopy=aX})
if ba then
D(string.format("Installed: %s",table.concat(aZ.installed,", ")),d.highlight)aU(aZ.ties,"  ")aI(aZ.installed)if#aZ.skipped>0 then
D(string.format("Skipped (already present): %s",table.concat(aZ.skipped,", ")),d.dim)end else
D("Install failed: "..tostring(aZ),d.error)u(aZ,D,"Installing packages")end elseif aM=="dir"then
if not aQ then D("Usage: pkg install <dir>",d.dim)return end;local a_=aJ()
local ba,aZ=aF.install(aQ,{session=N.sessionOf(a),allowUnverified=aO,allowUnsigned=aP,force=aN})
if ba then local bb={}
for bc in pairs(aJ())do if not a_[bc]then bb[#bb+1]=bc end end;table.sort(bb)
D("Installed: "..
(#bb>0 and
(table.concat(bb,", ").." (")or"")..
tostring(aZ).. (#bb>0 and")"or""),d.highlight)aI(bb)else
D("Install failed: "..tostring(aZ),d.error)u(aZ,D,"Installing packages")end else local a_=false;for bc=2,#E do
if E[bc]=="--prompts"or E[bc]=="--classic"then a_=true end end;local ba=false
if not a_ and aF.runInstaller then
local bd,bc=aF.runInstaller({session=N.sessionOf(a),allowUnverified=aO,allowUnsigned=aP,force=aN})
if bd then ba=true
if a.D and a.D.invalidate then pcall(a.D.invalidate)end;if c.drawAll then pcall(c.drawAll)end elseif bc then
D("Menu installer unavailable ("..tostring(bc)..
") — using prompts.",d.dim)end end;if ba then return end
local bb,aZ=aF.installFromFloppy({session=N.sessionOf(a),allowUnverified=aO,allowUnsigned=aP,force=aN,confirm=function(bf,be,bd,bc)
if k then
local bj={title="Install from media",severity=ae,yes="Install",no="Skip",progress=
(bd and bc and bc>1)and{index=bd,total=bc}or nil}if bd and bc and bd<bc then bj.redraw=false end;return
k("Install  "..bf.."?".."\n\n".."From:"..
"\n  "..be,bj)end;if not h then return false end
local bh=be:match("^(/mnt/[^/]+)")or be;local bi=
(bd and bc and bc>1)and string.format(" (%d/%d)",bd,bc)or""local bg=
h("Install "..bf..aj..bh..bi..
"? [y/N]: ",4)or""return bg:lower()=="y"or
bg:lower()=="yes"end})
if bb then if#aZ.installed>0 then
D(string.format("Installed from media: %s",table.concat(aZ.installed,", ")),d.highlight)end;if
#aZ.skipped>0 then
D(string.format("Skipped: %s",table.concat(aZ.skipped,", ")),d.dim)end;if#aZ.installed==0 and
#aZ.skipped==0 then
D("No packages found on mounted media. Insert a package disk and retry.",d.dim)end else D("Media scan failed: "..
tostring(aZ),d.error)end end elseif aG=="license-hash"then if not E[2]or not E[3]then
D("Usage: pkg license-hash <package-name> <license-key>",d.dim)return end
local aM,aN=aF.computeLicenseHash(E[2],E[3])if aM then D(aM,d.fg)else
D("Error: "..tostring(aN),d.error)end elseif aG=="uninstall"or aG==ah then if not E[2]then
D("Usage: pkg uninstall <name>",d.dim)return end
local aM,aN=aF.uninstall(E[2],{session=N.sessionOf(a)})
if aM then D("Uninstalled: "..E[2],d.highlight)else D("Uninstall failed: "..
tostring(aN),d.error)end elseif aG=="make-disk"or aG=="export-disk"then
if not E[2]then
D("Usage: pkg make-disk <mount> [name ...]",d.dim)
D("  Builds an Optional Utilities disk from your INSTALLED add-ons so",d.dim)
D("  you can install them on another TOS machine without a dev box.",d.dim)
D("  Name args limit the export; omit to include every add-on.",d.dim)D("  e.g. pkg make-disk /mnt/floppy",d.dim)return end;if not aF.exportDisk then
D("This TOS build has no make-disk support.",d.error)return end;local aN=nil;if E[3]then aN={}for aP=3,#E do
aN[#aN+1]=E[aP]end end
local aO,aM=aF.exportDisk(E[2],{only=aN,session=N.sessionOf(a)})
if aO then
D(string.format("Built add-on disk on %s: %d package(s), %d file(s)",aM.target,#aM.packages,aM.files),d.highlight)if#aM.packages>0 then
D("  "..table.concat(aM.packages,", "),d.fg)end;if#aM.problems>0 then
D("  Warnings:",d.warning)
for aQ,aP in ipairs(aM.problems)do D("   ! "..aP,d.warning)end end
D("On the target machine, insert the disk and run 'pkg install'.",d.dim)else
D("make-disk failed: "..tostring(aM),d.error)end elseif aG==ab or aG=="expand"then
if not E[2]then
D("Usage: pkg "..
aG.." <name>".. (
aG==ab and" | pkg compact --all"or""),d.dim)local j=package.loaded["kernel.pkgfs"]if
j and#j.list()>0 then
D("Compact now: "..table.concat(j.list(),", "),d.dim)end;return end;local aM={E[2]}
if aG==ab and E[2]=="--all"then aM={}for aP,aO in
ipairs(aF.list()or{})do aM[#aM+1]=aO.name end end;local aN=0
for aP,aO in ipairs(aM)do
local aS=aG==ab and aF.compact or aF.expand;local aR,aQ=aS(aO,{session=N.sessionOf(a)})
if aR and
aG=="expand"then D("Expanded: "..aO,d.highlight)elseif aR then
local aT=aQ.before-aQ.after;aN=aN+aT
D(string.format("Compact: %s, %d files, %.1f KB -> %.1f KB%s",aO,aQ.files,aQ.before/1024,aQ.after/1024,
aQ.packed and"  (needs this data card to read)"or""),d.highlight)else
D(aO..": "..tostring(aQ),#aM>1 and d.dim or d.error)end end;if#aM>1 then
D(string.format("Saved %.1f KB.",aN/1024),d.highlight)end elseif aG==as or aG=="disable"then
if not E[2]then D(
"Usage: pkg "..aG.." <name>",d.dim)return end;local aN=(aG==as)
local aQ,aR=aF.setEnabled(E[2],aN,{session=N.sessionOf(a)})
if aQ then
D((aN and"Enabled: "or"Disabled: ")..E[2],d.highlight)else D("Failed: "..tostring(aR),d.error)return end
local aO=aF.serviceStems and aF.serviceStems(E[2])or{}local aP,aM=true,nil;if#aO>0 then
aP,aM=N.requireRoomy(a,"kernel.rc","admin")end;if#aO>0 and not aP then
D(N.loadFailure(av,aM),d.error)return end
for aT,aS in ipairs(aO)do
if aN then local aU
for aT,aV in ipairs(aM.list())do if aV.name==
aS then aU=aV.running end end;if not aU then
D("Its service "..
aS.." is off: `service start "..aS.."` runs it.",d.dim)end else local aV,aU=aM.stop(aS)
local aW,aX=aM.setBootEnabled(aS,false)
if aV then D("Stopped service "..aS..".",d.dim)elseif
tostring(aU)~="Not running"and
tostring(aU):sub(1,15)~="Unknown service"then
D("Service "..aS..
" is still running: "..tostring(aU),d.warning)end;if not aW then
D("Service "..aS..": "..tostring(aX),d.warning)end end end elseif aG=="commands"then local aN=aF.commands()local aM={}
for aO in pairs(aN)do aM[#aM+1]=aO end;if#aM==0 then
D("No commands provided by installed packages.",d.dim)return end;table.sort(aM)
D("Commands provided by packages:",d.title)for aP,aO in ipairs(aM)do D("  "..aO,d.fg)end else
D("Usage: pkg [list | search | info <name> | install [name|dir] | uninstall <name>",d.dim)
D("           | enable <name> | disable <name> | commands | make-disk <mnt>]",d.dim)
D("  install: a name installs by name; a path installs that dir; no arg",d.dim)
D("           scans mounted media. Shortcuts: 'install <name>', 'uninstall <name>'.",d.dim)
D("  signing: trust [list|add|remove|require|key] · verify-sig <dir> · sign <dir>",d.dim)end end
do local D=b.pkg
b.pkg=function(E,aF)local aG=table.pack(pcall(D,E,aF))
local j=package.loaded[af]if type(j)=="table"and type(j.release)=="function"then
pcall(j.release)end
if not aG[1]then error(aG[2],0)end;return table.unpack(aG,2,aG.n)end end
b.install=function(D,E)local aF={ae}for aG=1,# (D or{})do aF[#aF+1]=D[aG]end;return
b.pkg(aF,E)end
b.uninstall=function(D,E)local aF={"uninstall"}
for aG=1,# (D or{})do aF[#aF+1]=D[aG]end;return b.pkg(aF,E)end
b.backup=function(E,D)if not f(D)then return end;local aF=_G._TOS and _G._TOS.backup
if
not aF then D("backup module unavailable",d.error)return end;local aG=E[1]local aH=N.sessionOf(a)
local function aI(aK,aL)
if type(aK)~="table"or#aK==0 then return end
D(string.format("%d file(s) %s:",#aK,aL),d.warning)for aM=1,math.min(#aK,10)do
D("  "..tostring(aK[aM].rel).."  ("..
tostring(aK[aM].why)..")",d.warning)end;if#aK>10 then
D(string.format("  ... and %d more (see 'log')",
#aK-10),d.warning)end end
local function aJ(aK)return
string.format("%d file(s), %d director%s",aK.files or 0,aK.dirs or 0,(aK.dirs==1)and"y"or"ies")end
if aG=="snapshot"or aG=="create"then if not E[2]or not E[3]then
D("Usage: backup snapshot <src> <dest.bak>",d.dim)return end
local aL,aK=aF.snapshot(E[2],E[3],{session=aH})
if aL then
local aM=type(aK.skipped)=="table"and#aK.skipped>0
D(string.format("Snapshot %s: %s, %d bytes -> %s",aM and"INCOMPLETE"or"OK",aJ(aK),aK.bytes,E[3]),
aM and d.warning or d.highlight)aI(aK.skipped,"NOT in the backup")
D("  metaHash: "..
aK.hash:sub(1,16).."...",d.dim)else
D("Snapshot failed: "..tostring(aK),d.error)end elseif aG=="inspect"then if not E[2]then
D("Usage: backup inspect <file.bak>",d.dim)return end
local aK,aL=aF.inspect(E[2],{session=aH})if not aK then
D("Inspect failed: "..tostring(aL),d.error)return end
D(string.format(" magic:    %s",aK.magic),d.fg)
D(string.format(" created:  %s",aK.created>978307200 and
os.date("%Y-%m-%d %H:%M:%S UTC",aK.created)or tostring(aK.created)),d.fg)
D(string.format(" entries:  %d",aK.entries),d.fg)
D(string.format(" root:     %s",aK.root),d.fg)
D(string.format(" metaHash: %s...",aK.metaHash:sub(1,24)),d.fg)
D(string.format(" size:     %d bytes",aK.size),d.fg)elseif aG=="restore"then if not E[2]then
D("Usage: backup restore <file.bak> [destRoot] [--force]",d.dim)return end;local aL,aM=nil,false
for aO=3,#E do if E[aO]==W or
E[aO]=="-f"then aM=true else aL=E[aO]end end
local aN,aK=aF.restore(E[2],{session=aH,destRoot=aL,force=aM})
if aN then
local aO=(aK.restored or 0)< (aK.files or 0)
D(string.format("Restore %s: %d of %s -> %s",aO and"INCOMPLETE"or"OK",aK.restored or 0,aJ(aK),aK.destRoot),
aO and d.warning or d.highlight)aI(aK.skipped,"NOT restored")G()else
D("Restore failed: "..tostring(aK),d.error)end else
D("Usage: backup [snapshot|inspect|restore] ...",d.dim)D("  backup snapshot <src> <dest.bak>",d.dim)
D("  backup inspect  <file.bak>",d.dim)
D("  backup restore  <file.bak> [destRoot] [--force]",d.dim)end end
b.kiosk=function(E,D)if not f(D)then return end
local aG,aF=N.requireRoomy(a,"shell.kiosk","admin")if not aG or not aF then
D(N.loadFailure("kiosk",aF),d.error)return end
D("Kiosk = the LOCKED, guest-facing menu (allow-list + read-only).",d.title)
D("To test: log out, log in as the 'kiosk' user.",d.dim)D("Config: /etc/kiosk.cfg",d.dim)D("",d.fg)
D("Looking for the OPERATOR menu? Run 'desktop': the same kind of",d.highlight)
D("clickable menu, but it runs real commands at YOUR tier (no allow-list).",d.dim)end
b.doctor=function(E,D)local aH,aG=N.requireRoomy(a,"kernel.diag","admin")if not aH or
not aG then D(N.loadFailure("doctor",aG),d.error)
return end
local aI={ok=d.highlight or d.fg,info=d.dim or d.fg,warn=d.warning or d.fg,err=
d.error or d.fg}local aJ=E[1]
D("=== TOS doctor \226\128\148 runtime health ===",d.title)
local aF=aG.run(function(aM,aN)D(aM,aI[aN]or d.fg)end,{only=aJ})D("",d.dim)
local aK=string.format("Summary: %d ok, %d info, %d warn, %d err",aF.ok,aF.info,aF.warn,aF.err)local aL=aF.err>0 and d.error or aF.warn>0 and d.warning or
d.highlight
D(aK,aL)
D("This checks RUNTIME health. For a full file-integrity check, run 'verify'.",d.dim)
D("'srm' runs both, plus the known-good baseline check.",d.dim)end;b.diag=b.doctor
b.srm=function(E,D)
local aM,aG=N.requireRoomy(a,"kernel.srm","admin")if not aM or not aG then
D(N.loadFailure("srm",aG),d.error)return end
local aJ={ok=d.highlight or d.fg,info=d.dim or d.fg,warn=d.warning or d.fg,err=
d.error or d.fg}local function aI(aN)
for aP,aO in ipairs(aN.findings)do D(aO.text,aJ[aO.sev]or d.fg)end;return aN end
local function aK(aN)local aO=aN.counts
D("",d.dim)
D(string.format("%d ok, %d info, %d warn, %d err%s",aO.ok,aO.info,aO.warn,aO.err,(aN.fixed or 0)>0 and(
"  |  "..aN.fixed.." fixed")or""),
aJ[aG.worst(aN)]or d.fg)end;local aH,aF,aL=aG.parseArgs(E)if aF.source==true then
D("--source needs a mount point, e.g. --source /mnt/floppy",d.error)return end
if aH==P then
D("=== SRM \226\128\148 System Repair & Maintenance ===",d.title)aK(aI(aG.status()))D("",d.dim)
D("scan = compare files to the baseline   health = runtime   verify = manifest",d.dim)
D("repair = fix what is safe             baseline = record a known-good system",d.dim)elseif aH=="health"then return b.doctor(aL,D)elseif aH=="verify"then return b.verify(aL,D)elseif
aH=="scan"then
D("=== SRM scan \226\128\148 files vs the known-good baseline ===",d.title)
D("Hashing every baselined file; this takes a moment.",d.dim)aK(aI(aG.scan()))elseif aH=="baseline"then if not f(D)then return end
D("Recording what THIS system looks like right now as the known-good",d.title)
D("baseline. Only do that on a system you trust — a fresh install, or",d.dim)
D("one that just passed 'srm verify'. Anything already wrong becomes",d.dim)D("the new definition of correct.",d.dim)
D("",d.dim)local aO=aF.full and true or false
local aP,aN=aG.baseline(nil,{content=aO})if not aP then
D("Baseline failed: "..tostring(aN),d.error)return end
D(string.format("Baseline captured from %s: %d file(s) hashed.",tostring(aN.source),aN.hashed),d.highlight)
if aO then
D(string.format("  %d copy(ies) stored, %.1f KB of disk.",aN.stored,aN.bytes/1024),d.fg)
D("  Local repair is now possible: 'srm repair --restore'.",d.fg)else
D("  Hashes only — drift is detectable, but repair will need",d.fg)
D("  '--source <mount>' (e.g. the install floppy). Use --full to",d.dim)
D("  store verified copies locally instead.",d.dim)end
if aN.skipped>0 then
D(string.format("  %d file(s) skipped (over the %d KB store cap or unreadable).",aN.skipped,aG.MAX_STORE_BYTES/1024),d.warning)end;if aN.pruned>0 then
D(string.format("  %d stale copy(ies) from the previous baseline removed.",aN.pruned),d.fg)end
for aR,aQ in ipairs(aN.missing)do D(
"  MISSING at capture time: "..aQ,d.warning)end elseif aH=="restore"then if not f(D)then return end
D("=== SRM restore ===",d.title)
aK(aI(aG.restore(nil,{source=type(aF.source)==Q and aF.source or nil,unverified=
aF.unverified and true or false,paths=#aL>0 and aL or nil})))elseif aH==au and aF.online then if not f(D)then return end
if aF.apply and not p(D)then return end;if aF.ref==true then
D("--ref needs a value, e.g. --ref=build-2603a5b or --ref=main",d.error)return end
local aP,aO=pcall(require,"kernel.netrepair")if not aP or not aO then
D("online repair unavailable: "..tostring(aO),d.error)return end
D("=== SRM repair --online ===",d.title)
local aN=aO.run(nil,{apply=aF.apply and true or false,unanchored=aF.unanchored and true or false,ref=
type(aF.ref)==Q and aF.ref or nil})
for aR,aQ in ipairs(aN.lines)do D(aQ.text,aJ[aQ.sev]or d.fg)end;if aF.apply then D("",d.dim)
D(string.format("%d repaired, %d rejected.",aN.fixed,aN.rejected),
aN.ok and aJ.ok or aJ.warn)end elseif aH==au then if not f(D)then
return end;D("=== SRM repair ===",d.title)
if not aF.restore then
D("Fixing what is mechanically safe (interrupted writes, stale state,",d.dim)
D("oversized logs). Add --restore to also put back system files that",d.dim)
D("are missing or have changed since the baseline.",d.dim)end;D("",d.dim)
aK(aI(aG.repair(nil,{restore=aF.restore and true or false,source=
type(aF.source)==Q and aF.source or nil,unverified=aF.unverified and true or false})))D("",d.dim)
D("Some fixes only apply at boot: 'bootsettings repair on' runs this",d.dim)
D("pass before anything reads the files it repairs.",d.dim)elseif aH=="full"then D("=== SRM full report ===",d.title)
D("",d.dim)D("-- status --",d.title)aI(aG.status())
D("",d.dim)D("-- health --",d.title)b.doctor({},D)D("",d.dim)
D("-- integrity --",d.title)b.verify({},D)D("",d.dim)D("-- baseline --",d.title)
aK(aI(aG.scan()))else
D("Usage: srm [status|scan|health|verify|repair|baseline|restore|full]",d.title)
D("  srm                      what SRM knows right now (instant)",d.dim)
D("  srm scan                 compare files to the known-good baseline",d.dim)
D("  srm health               runtime health  (same as 'doctor')",d.dim)
D("  srm verify               files vs the manifest  (same as 'verify')",d.dim)
D("  srm full                 all of the above, in one report",d.dim)
D("  srm baseline [--full]    record a known-good system (--full stores copies)",d.dim)
D("  srm repair [--restore]   fix what is safe; --restore puts files back",d.dim)
D("  srm repair --online [--apply] [--unanchored] [--ref=<tag>]",d.dim)
D("                           put back broken system files from the published release",d.dim)
D("  srm restore [--source <mount>] [--unverified] [path...]",d.dim)D("",d.dim)
D("SRM has two halves. The EEPROM one runs at POST and catches the",d.dim)
D("faults that stop a boot; this one catches everything the EEPROM has",d.dim)
D("no room for. 'srm status' reports what the EEPROM half saw.",d.dim)end end
b.bootsettings=function(E,D)if not f(D)then return end
local aL,aJ=pcall(require,"kernel.bootcfg")
if not aL or not aJ then D("bootcfg unavailable",d.error)return end;local aK=_G._TOS and _G._TOS.fs;if not aK then
D("fs unavailable",d.error)return end;local aF=aJ.load(aK)
local aH=(E[1]or""):lower()
if aH==""or aH=="show"then
D("=== Boot Settings (/etc/boot.cfg) ===",d.title)
D("  profile    : "..aF.profile..
(aF.profile=="safe"and"   (SAFE MODE)"or"   (what loads)"),d.fg)
D("  verbosity  : ".. (aF.verbosity or"auto").."   (what it says)",d.fg)
local aO=
aF.ui=="cli"and"cli"or aF.ui=="split"and"panels (split)"or aF.ui=="home"and"panels"or
(
"auto (panels from "..aJ.PANELS_MIN_KB.." KB, else cli)")
D("  interface  : "..aO.."   (all seats)",d.fg)
D("  repair     : "..
(aF.repair and"RUN on next boot"or"off"),d.fg)
D("  showConfig : ".. (aF.showConfig and"on"or"off"),d.fg)
D("  cpuTier    : "..
(aF.cpuTier and("Tier "..aF.cpuTier)or"auto"),d.fg)
D("  dataTier   : "..
(aF.dataTier and("Tier "..aF.dataTier)or"auto"),d.fg)
D("  ramGate    : "..
(aF.ramGate==nil and"auto (measure)"or
(
aF.ramGate and"always load the extras"or"never load the extras")),d.fg)local aN=false
for aR,aQ in ipairs(aJ.FEATURES)do
local aS=aF.advanced and aF.advanced[aQ]if aS~=nil then
D("    +"..aQ.." : ".. (aS and"on"or"off"),d.dim)aN=true end end
if not aN then D("    (no advanced overrides)",d.dim)end
D("Profiles: "..
table.concat(aJ.PROFILE_ORDER or{"minimal","normal","full","diagnostic"}," | "),d.dim)
D("Verbosity: silent | splash | text | verbose | auto",d.dim)
D("Set: bootsettings <profile|verbosity|ui|repair|show|cputier|datatier|ramgate|"..table.concat(aJ.FEATURES,"/")..
"> <value>",d.dim)
D("DEL during boot opens the full visual editor; S = Safe Mode once.",d.dim)local aP,aM=pcall(require,"kernel.sysinfo")
if aP and aM then D("",d.dim)
for aR,aQ in
ipairs(aM.rows(aM.gather(
nil,{cpuTier=aF.cpuTier,dataTier=aF.dataTier})))do if aQ.role=="section"then D(aQ.value..":",d.title)else
D("  ".. (aQ.label~=""and(
aQ.label..": ")or"")..
aQ.value,d.dim)end end end;return end;local aG=(E[2]or""):lower()local aI=false
if aH=="profile"then
if
aJ.PROFILES[aG]then aF.profile=aG;aI=true else
D("profiles: "..table.concat(aJ.PROFILE_ORDER or
{"minimal","normal","full","diagnostic"}," "),d.error)return end elseif aH=="verbosity"then
if aG=="auto"then aF.verbosity=nil;aI=true else local aM=false;for aO,aN in
ipairs(aJ.VERBOSITY)do if aN==aG then aM=true end end;if aM then aF.verbosity=aG
aI=true else
D("verbosity: silent splash text verbose (or auto)",d.error)return end end elseif aH=="show"or aH=="showconfig"then aF.showConfig=(aG=="on"or aG=="true"or
aG=="1")aI=true elseif aH=="cputier"or aH==
"cpu"then
if aG=="auto"then aF.cpuTier=nil;aI=true elseif
aG=="1"or aG=="2"or aG=="3"then aF.cpuTier=tonumber(aG)aI=true else
D("cputier: auto | 1 | 2 | 3",d.error)return end elseif aH=="datatier"or aH=="data"then
if aG=="auto"then aF.dataTier=nil;aI=true elseif aG=="1"or
aG=="2"or aG=="3"then aF.dataTier=tonumber(aG)aI=true else
D("datatier: auto | 1 | 2 | 3",d.error)return end elseif aH=="ui"or aH=="interface"then
if
aG=="panels"or aG=="tui"or aG=="home"then aF.ui="home"aI=true elseif aG=="cli"or aG=="split"then aF.ui=aG;aI=true elseif aG=="auto"then aF.ui=
nil;aI=true else
D("ui: auto (by memory) | panels | split | cli",d.error)return end elseif aH==au then
if aG=="on"or aG=="once"or aG=="1"then aF.repair=true;aI=true elseif aG==
"off"or aG=="0"then aF.repair=false;aI=true else
D("repair: on (runs once next boot, then clears) | off",d.error)return end elseif aH=="ramgate"or aH=="ram"then
if aG=="auto"then aF.ramGate=nil;aI=true elseif aG=="always"or aG==
"plenty"or aG=="on"then aF.ramGate=true;aI=true elseif
aG=="never"or aG=="tight"or aG=="off"then aF.ramGate=false;aI=true else
D("ramgate: auto (measure free RAM) | always | never  (load the optional extras)",d.error)return end elseif aH=="reset"then aF=aJ._normalize({})aI=true else local aM=false;for aO,aN in ipairs(aJ.FEATURES)do if
aN==aH then aM=true end end
if aM then
aF.advanced=aF.advanced or{}
if aG=="auto"then aF.advanced[aH]=nil elseif aG=="on"then aF.advanced[aH]=true elseif
aG=="off"then aF.advanced[aH]=false else
D(aH..": auto | on | off",d.error)return end;aI=true else
D("Unknown setting: "..aH.." (try: bootsettings show)",d.error)return end end
if aI then local aM,aN=aJ.save(aK,aF)if aM then
D("Saved. Applies on next boot (reboot to apply now).",d.highlight)else
D("Save failed: "..tostring(aN),d.error)end end end
local function y()local aF,D=pcall(require,"kernel.bootcfg")
local E=_G._TOS and _G._TOS.fs;if aF and D and E then return D,E end end
local function z(E,D)local aF=i.getSwap and i.getSwap()
if E=="now"then
local aM,aL=pcall(require,ax)if not aM or not aL.sweepCold then
D("tab paging unavailable",d.error)return end;if not aF then
D("Swap not available",d.error)return end;local aN=aL.sweepCold(a,true)
local aO,aP=aL.pagedStats(a)
D(string.format("Paged out %d view tab(s) now.",aN),d.highlight)
D(string.format("%d tab(s) on disk, %d lines held there.",aO,aP),d.dim)
D("They page back transparently the next time you open them.",d.dim)return end
if E==""or E==P or E=="keys"or E=="clear"then if not aF then
D("Swap not available",d.error)return end
if E=="clear"then if not f(D)then return end
local aO,aN=pcall(require,ax)
if aO and aN.isPaged then for aQ,aP in ipairs(a.tabs or{})do
if aN.isPaged(aP)then local aQ=aP.content end end end;aF.clear()D("Swap cleared.",d.highlight)return end;local aL=aF.usage()
local aM=(aL.max and aL.max>0)and math.floor(aL.bytes*100/
aL.max)or 0;D("=== Disk Swap (/var/swap) ===",d.title)
D(string.format("Used:    %s / %s (%d%%)",q(aL.bytes),q(aL.max),aM),
aM>90 and d.warning or d.fg)
D(string.format("Entries: %d",aL.count),d.dim)if E=="keys"and aF.keys then local aN=aF.keys()
if#aN==0 then
D("(no keys)",d.dim)else for aP,aO in ipairs(aN)do D("  "..aO,d.dim)end end end
do
local aQ,aO=pcall(require,ax)if aQ and aO.pagedStats then local aR,aS=aO.pagedStats(a)
D(string.format("View tabs paged: %d (%d lines)",aR,aS),
aR>0 and d.highlight or d.dim)end;local aP,aN=25,(
i.getConfig and i.getConfig())if
aN and aN.get then
aP=tonumber(aN.get("swapPressurePct"))or 25 end
D(string.format("Cold view buffers page out below %d%% free RAM"..
"  (swapPressurePct)",aP),d.dim)end
D("Volatile: cleared on every boot. 'swap clear' wipes now.",d.dim)
D("'swap now' pages cold tabs immediately (ignores pressure).",d.dim)
D("Paging spends disk writes to save RAM — see 'optimize power'.",d.dim)return end;if not f(D)then return end;local aH,aI=y()if not aH then
D("bootcfg/fs unavailable",d.error)return end;local aG=aH.load(aI)
aG.advanced=aG.advanced or{}
if E=="auto"then aG.advanced.swap=nil elseif E=="on"then aG.advanced.swap=true elseif E=="off"then
aG.advanced.swap=false else
D("swap <status|keys|now|clear|on|off|auto>",d.error)return end;local aJ,aK=aH.save(aI,aG)if aJ then
D("Disk swap set "..E..". Applies on next boot.",d.highlight)else
D("Save failed: "..tostring(aK),d.error)end end
local function I(E,aF,D)local aM,aG=pcall(require,"kernel.power")
if
not aM or type(aG)~="table"or not aG.PROFILES then
D("Power control unavailable: "..tostring(aG),d.error)
D("TOS behaves as profile 'off' — nothing is being conserved.",d.dim)return end;local aL,aI=pcall(require,"kernel.screen")
local aJ=i.getConfig and i.getConfig()
if E==""or E=="show"or E==P then local aR=aG.profile()
D("=== Power ===",d.title)local aS,aO,aP=pcall(aG.energy)
if
aS and type(aO)==ag and type(aP)==ag and aP>0 then
local aX=math.floor(aO*100/aP+0.5)
D(string.format("  Stored     %d / %d  (%d%%)",math.floor(aO),math.floor(aP),aX),
aX<25 and d.warning or d.fg)local aV=a._pwrSample
local aW=aV and aV.t and(i.uptime()-aV.t)or 0
if aW>=1 then local aY=(aV.e-aO)/aW
if aY>0.05 then
D(string.format("  Draw       %.1f/s over the last %ds",aY,math.floor(aW)),d.fg)if aO>0 then
D(string.format("             ~%d s of buffer left at that rate",math.floor(aO/aY)),d.dim)end elseif aY<-0.05 then
D(string.format("  Draw       charging (+%.1f/s)",
-aY),d.highlight)else
D(string.format("  Draw       level over the last %ds — supply is keeping up",math.floor(aW)),d.fg)end else
D("  Draw       run 'optimize power' again in a few seconds for a rate",d.dim)end;a._pwrSample={t=i.uptime(),e=aO}else
D("  Stored     (this machine reports no energy buffer)",d.dim)end;D("",d.dim)D("  Profile    "..aR,d.highlight)
local aT,aQ=aG.idleSeconds(),aG.blankSeconds()
D(string.format("  Idle clock every %ds",aT),d.fg)
D("    a status-bar repaint is a GPU write, which OC bills per cell",d.dim)
D("  Screen blank "..
(aQ>0 and("after "..aQ.."s idle")or"never"),d.fg)
D("    OC bills a screen per tick per NON-BLANK cell; blank costs ~0",d.dim)local aU=(aL and aI.bufferMode and aI.bufferMode())or
"?"
D("  Display buffer "..aU,d.fg)
D("    unchanged cells skip the GPU write entirely ('optimize buffer')",d.dim)D("",d.dim)
D("optimize power <off|balanced|save>   off = no conservation",d.dim)
D("optimize power blank <secs|off>      screen blank timeout",d.dim)
D("optimize power idle <secs>           idle repaint cadence",d.dim)return end
if E=="blank"or E=="idle"then if not f(D)then return end
local aP=
(aF=="off"or aF=="never")and 0 or tonumber(aF)local aO,aQ=aG.setKnob(E,aP)if not aO and aO~=0 then
D(tostring(aQ),d.error)return end
if E=="blank"then
D(aO>0 and
("Screen blanks after "..aO.."s idle.")or"Screen blanking off.",d.highlight)else
D("Idle repaint every "..aO.."s.",d.highlight)end
D("Profile is now custom (a named profile resets both knobs).",d.dim)return end;if not f(D)then return end;local aK,aN=aG.applyProfile(E)if not aK then
D(tostring(aN),d.error)
D("Profiles: "..table.concat(aG.PROFILE_ORDER,", "),d.dim)return end
local aH=aG.PROFILES[aK]
if aL and aI.setBuffer then pcall(aI.setBuffer,aH.buffer)end
if aJ and aJ.set then aJ.set("powerProfile",aK)local aO=pcall(aJ.save)if
not aO then
D("(profile applied, but /etc/tos.cfg could not be saved)",d.warning)end end;D("Power profile: "..aK,d.highlight)
D(string.format("  idle repaint %ds · screen blank %s · display buffer %s",aH.idleSec,
aH.blankSec>0 and(aH.blankSec.."s")or"never",aH.buffer),d.dim)
D("Applies now, on every seat, and persists across reboots.",d.dim)end
b.swap=function(D,E)return z((D[1]or""):lower(),E)end
b.optimize=function(E,D)local aF=(E[1]or""):lower()
local aH=(E[2]or""):lower()local aI,aG=pcall(require,"kernel.screen")
if aF==""or aF=="show"or
aF==P then D("=== Optimizations ===",d.title)
local aK="auto (profile)"local aL,aM=y()
if aL and aM then local aP=aL.load(aM)
local aQ=aP.advanced and aP.advanced.swap;if aQ~=nil then aK=aQ and"on"or"off"end end;local aJ=i.getSwap and i.getSwap()local aN="inactive"
if aJ then
local aP=aJ.usage()
local aQ=(aP.max and aP.max>0)and
math.floor(aP.bytes*100/aP.max)or 0
aN=string.format("active %s/%s (%d%%)",q(aP.bytes),q(aP.max),aQ)end
D(string.format("  Disk swap      %-14s [%s]",aK,aN),aJ and d.fg or d.dim)
D("    extends usable memory onto /var/swap (boot feature)",d.dim)local aO=(aI and aG.bufferMode and aG.bufferMode())or
"?"
D(string.format("  Display buffer %-14s",aO),d.fg)
D("    skips GPU writes for unchanged cells (auto = memory-gated)",d.dim)
if aI and aG.bufferStats then local m=aG.bufferStats()
if m.total>0 then
D(string.format("    this session: %d of %d cell-draws skipped (%d%%)",m.skipped,m.total,math.floor(
m.ratio*100+0.5)),
m.ratio>0 and d.highlight or d.dim)else D("    (no draws measured yet)",d.dim)end end
do local aQ,aP=pcall(require,"kernel.power")
if
aQ and type(aP)=="table"and aP.profile then local aR=aP.blankSeconds()
D(string.format("  Power          %-14s [idle %ds, blank %s]",aP.profile(),aP.idleSeconds(),
aR>0 and(aR.."s")or"never"),d.fg)
D("    fewer wake-ups and a blank screen are what OC bills less for",d.dim)else D("  Power          not loaded",d.dim)end end;D("",d.dim)
D("swap [status|keys|now|clear|on|off|auto]  boot toggle needs reboot",d.dim)
D("optimize power  <off|balanced|save>       conservation profile",d.dim)
D("optimize buffer <on|off|auto>             display; applies immediately",d.dim)return end;if aF=="swap"then return z(aH,D)end;if aF=="power"then return
I(aH,(E[3]or""):lower(),D)end
if
aF=="buffer"or aF=="display"then if not f(D)then return end;if not(aI and aG.setBuffer)then
D("display buffer control unavailable",d.error)return end
local aJ,aK=aG.setBuffer(aH)
if aJ then
D("Display buffer set "..aH.." (applied now).",d.highlight)else D(tostring(aK)or"invalid",d.error)end;return end
D("Usage: optimize [show | power <off|balanced|save> | buffer <on|off|auto>".." | swap <on|off|auto>]",d.dim)
D("       `swap` on its own is the same as `optimize swap`.",d.dim)end
b.programs=function(E,D)local aG={"/bin","/usr/bin","/home/"..a.who}
D("Executables:",d.title)local aF=false
for aI,aH in ipairs(aG)do
if e.isDirectory(aH)then local aK,aJ=pcall(e.list,aH)
if aK and aJ then
local aL={}if type(aJ)=="table"then aL=aJ elseif type(aJ)=="function"then
for aN in aJ do aL[#aL+1]=aN end end;local aM={}for aI,aN in ipairs(aL)do if
aN:match("%.lua$")then aM[#aM+1]=aN end end
if#
aM>0 then aF=true;D(" "..aH..":",d.dim)for aI,aN in ipairs(aM)do
D("   "..aN,d.file_lua or
d.file_exec or d.highlight)end end end end end;if not aF then
D(" None yet. `help` lists the built-in commands.",d.dim)end end
b.log=function(D,E)if not f(E)then return end;local aF=i.getLog()if not aF then
E("Logger unavailable",d.error)return end
local aG=

(D[1]==nil)or(D[1]=="file")or(D[1]=="f")or(D[1]=="all")or(tonumber(D[1])~=nil)
if aG then local aL="/var/log/kernel.log"
local aK=tonumber(D[1])and D[1]or D[2]local aI=aK and N.wholeArg(aK)if aK and not aI then
E(al..tostring(aK).."'.",d.error)return end;pcall(aF.flush)
if
not e.exists(aL)then
E("No /var/log/kernel.log yet — showing in-memory ring.",d.dim)local aO=aF.recent(aI or 20)if#aO==0 then
E("(log is empty)",d.dim)return end
local aP={{" in-memory log ring ("..#aO.." entries)",d.title}}
for aR,aQ in ipairs(aO)do local aS=d.fg;if aQ.level>=3 then aS=d.error elseif aQ.level>=2 then aS=d.warning elseif aQ.level<1 then
aS=d.dim end
aP[#aP+1]={aF.format(aQ),aS}end;s(aP,"log (ring)")return end;local aN=e.readFile(aL)if not aN then
E("Cannot read "..aL,d.error)return end;local aH={}for aO in aN:gmatch("([^\n]*)\n?")do if aO~=""then
aH[#aH+1]=aO end end;local aM=
(aI and aI>0 and#aH-aI+1)or 1;if aM<1 then aM=1 end;local aJ={}
aJ[#aJ+1]={
" /var/log/kernel.log  ("..#aH.." lines)",d.title}
for aO=aM,#aH do local aP=aH[aO]local aQ=d.fg
if
aP:find("%[FTL%]")or aP:find("%[ERR%]")then aQ=d.error elseif aP:find("%[WRN%]")then aQ=d.warning elseif aP:find("%[DBG%]")then aQ=d.dim end;aJ[#aJ+1]={aP,aQ}end;s(aJ,"kernel.log")return end
if D[1]=="denied"then pcall(aF.flush)
local aK=e.readFile("/var/log/kernel.log")
if not aK then E("No log on disk yet.",d.dim)return end;local aH={}
for aM in aK:gmatch("([^\n]*)\n?")do aM=aM:gsub("\r$","")
if

aM:find("%[sandbox%]")and aM:find("denied: ",1,true)or aM:find("%[securefs%]")and
aM:find(" denied: ",1,true)then aH[#aH+1]={aM,d.warning}end end;if#aH==0 then
E("Nothing has been refused since the log began.",d.dim)return end
local aI=D[2]and N.wholeArg(D[2])if D[2]and not aI then
E(al..tostring(D[2]).."'.",d.error)return end;local aL=(aI and aI>0)and
math.max(1,#aH-aI+1)or 1
local aJ={{string.format(" refusals in /var/log/kernel.log  (%d)",
#aH),d.title}}for aM=aL,#aH do aJ[#aJ+1]=aH[aM]end;s(aJ,"log denied")return end
if D[1]=="filter"then local aH,aI=D[2],D[3]
if not aH then
local aK={[0]="DEBUG","INFO","WARN","ERROR"}local aJ=0;for aM,aL in pairs(aF.getSourceLevels())do aJ=aJ+1
E(string.format("  %-12s %s+",aM,aK[aL]or
tostring(aL)),d.fg)end;if aJ==0 then
E("(no per-source filters; global level applies)",d.dim)end
E("Usage: log filter <source> <debug|info|warn|error|off>",d.dim)return end
if aI=="off"or aI=="clear"then aF.setSourceLevel(aH,nil)E(
"Filter cleared for '"..aH.."'.",d.fg)elseif aI then
local aJ,aK=aF.setSourceLevel(aH,aI)
if aJ then
E("Source '"..aH.."' now logs at "..aI:upper().."+.",d.fg)else E(aK or"Filter update failed",d.error)end else
E("Usage: log filter <source> <debug|info|warn|error|off>",d.dim)end;return end
if D[1]=="clear"then pcall(aF.flush)
aF.info("log","--- ring cleared on operator request ---")
E("Ring marker recorded; old entries still on disk.",d.dim)return end
if D[1]=="ring"or D[1]=="r"or D[1]=="tail"then local aI=D[2]and
N.wholeArg(D[2])or 20;if D[2]and
not N.wholeArg(D[2])then
E(al..tostring(D[2]).."'.",d.error)return end;local aH=aF.recent(aI)if#aH==0 then
E("(no log entries in ring)",d.dim)return end
for aK,aJ in ipairs(aH)do local aL=d.dim
if aJ.level>=3 then aL=d.error elseif
aJ.level>=2 then aL=d.warning elseif aJ.level>=1 then aL=d.fg end;E(aF.format(aJ),aL)end
E(#aH.." ring entries (use 'log' for full on-disk history)",d.dim)return end
E("Usage: log [N] | log denied [N] | log ring [N] | log clear | log filter ...",d.dim)
E("  log        Open the full on-disk log (last N lines if given)",d.dim)
E("  log ring   Quick peek at the in-memory ring",d.dim)end
b.bg=function(D,E)if not f(E)then return end;if not D[1]then
E("Usage: bg <script.lua> [args...]",d.dim)
E("  Runs a Lua script in a background tab.",d.dim)return end
local aM=r(D[1])local aN=N.safeModeRefusal(aM)if aN then E(aN,d.error)return end
local aG=e.readFile(aM)if not aG then E(am..D[1],d.error)return end
local aP,aQ=load(aG,"="..D[1],"t",t{name=D[1]})if not aP then
E("Compile error: "..tostring(aQ),d.error)return end;local aK={}
for aU=2,#D do aK[#aK+1]=D[aU]end;local aH=D[1]:match("[^/]+$")or D[1]
local aF=c.createTab("output","bg:"..aH,{content={
"Background task: "..aH,"PID: (starting...)",""},offset=0,pid=nil})local aT=#c.tabs;local aI=500
local function aL(...)local aU={}for aX=1,select("#",...)do
aU[#aU+1]=tostring(select(aX,...))end;local aW=table.concat(aU,"\t")aF.content[#
aF.content+1]=aW
if#aF.content>aI then
local aX=#aF.content-aI
for aY=1,aI do aF.content[aY]=aF.content[aY+aX]end;for aY=aI+1,#aF.content do aF.content[aY]=nil end;aF.offset=math.max(0,
aF.offset-aX)end;local aV=C-3
if aF.offset>=#aF.content-aV-2 then aF.offset=math.max(0,
#aF.content-aV)end end
local aJ=j.spawn("bg:"..aH,function()local aU=t{name=D[1],stdout=aL}
local aV=load(aG,"="..D[1],"t",aU)aG=nil;if aV then local aW,aX=pcall(aV,table.unpack(aK))
N.reportProgramEnd(a,function(aY)
aL(aY)end,aW,aX,"Error: ",aU)end
aL("","--- Task finished ---")end,{priority=8,source="user",tsr=true})aF.pid=aJ;aF.content[2]="PID: "..aJ
E("Started background task: "..aH..
" (PID "..aJ..")",d.highlight)local aR,aO=pcall(require,"shell.panels.home")local aS=(aR and aO)and
aO.cycleKeyLabel(a)or"F2"
E(
"Switch to its tab with "..aS..", or use 'kill "..aJ.."' to stop.",d.dim)end
b.run=function(E,D)if not f(D)then return end;if not E[1]then
D("Usage: run <file.lua>",d.dim)return end;local aG=r(E[1])
local aH=N.safeModeRefusal(aG)if aH then D(aH,d.error)return end;local aI=e.readFile(aG)if not aI then
D(am..E[1],d.error)return end;local aJ,aK=function(aQ)D(aQ,d.fg)end,nil;if
a.programIO then aJ,aK=a.programIO(D)end
local aL=t{name=E[1],stdout=aJ,beforeRead=aK}local aM,aN=load(aI,"="..E[1],"t",aL)if not aM then
D("Compile error: "..tostring(aN),d.error)return end;local aF={}
for aQ=2,#E do aF[#aF+1]=E[aQ]end;local aO,aP=pcall(aM,table.unpack(aF))
N.reportProgramEnd(a,D,aO,aP,"Runtime error: ",aL)end
b.edit=function(D,E)if not f(E)then return end;if not D[1]then
E("Usage: edit <file>",d.dim)return end;local aF=r(D[1])F(aF)end
b.protect=function(E,D)if not p(D)then return end
local aJ,aF=pcall(require,"kernel.securefs")if not aJ or not aF or not aF.setOperatorOverride then
D("This build has no protected-path override.",d.error)return end
local aG=N.sessionOf(a)
if not aG then
D("Could not identify your session, so there is nothing to arm.",d.error)
D("This is a bug rather than a permission problem — `whoami` should",d.dim)
D("say who you are; if it does, please report it.",d.dim)return end
local aH=aF.operatorOverride and aF.operatorOverride(aG)local aI=(E[1]or""):lower()
if aI==""or aI==P then
D("Protected-path guards are ".. (aH and
"STOOD DOWN for this session."or"active."),
aH and d.warning or d.highlight)D("",d.dim)
D("They stop even root from writing under /tos, /etc, /usr and",d.dim)
D("/var through securefs — a line against a tampered admin",d.dim)
D("session, not an ACL. You own this machine, so you can stand",d.dim)
D("them down; nobody below root can, and it ends with this",d.dim)D("session.",d.dim)D("",d.dim)
D("  protect off    stand the guards down for this session",d.dim)D("  protect on     put them back",d.dim)return end
if aI=="off"then if aH then
D("Already stood down for this session.",d.dim)return end
local aK,aL=aF.setOperatorOverride(aG,true)
if not aK then D(V..tostring(aL),d.error)return end
D("Protected-path guards STOOD DOWN for this session.",d.warning)
D("You can now write and remove under /tos, /etc, /usr and /var.",d.dim)
D("Every path allowed this way is written to the kernel log.",d.dim)
D("Deleting the wrong thing here is how a machine stops booting —",d.dim)D("`protect on` when you are done.",d.dim)elseif aI=="on"then if not aH then
D("Guards are already active.",d.dim)return end
local aK,aL=aF.setOperatorOverride(aG,false)
if not aK then D(V..tostring(aL),d.error)return end
D("Protected-path guards active again.",d.highlight)else D("Usage: protect [status|off|on]",d.dim)end end
b.reclaim=function(E,D)if not p(D)then return end;local aO=false;for aT,aS in ipairs(E or{})do
if aS=="--apply"then aO=true end end
local aR,aF=pcall(require,"kernel.fs")
if not aR or not aF then D("Filesystem unavailable.",d.error)return end;local aH=aF.readFile("/init.lua")if not aH then
D("Cannot read /init.lua — refusing to guess what this machine boots.",d.error)return end
if not
(
aH:find("_TOS",1,true)or aH:find("TOS Kernel",1,true)or
aH:find("tos/kernel",1,true))then
D("/init.lua is not TOS's — this machine boots OpenOS.",d.error)
D("Those files are the operating system here, not leftovers.",d.dim)D("Refusing.",d.dim)return end;local aI={"/bin","/boot","/lib"}local aJ={}local aL="/init.lua.pre-tos"for aT,aS in
ipairs(aI)do
if aF.exists(aS)then if aF.exists(aL)then aJ[#aJ+1]=aL end;break end end
local function aP(aS,aT)
if not aF.exists(aS)then return end
if aF.isDirectory(aS)then
for aV,aU in ipairs(aF.list(aS)or{})do aP(aS.."/"..
(aU:gsub("/$","")),aT)end;aT.dirs[#aT.dirs+1]=aS else
aT.files[#aT.files+1]=aS;aT.bytes=aT.bytes+ (aF.size(aS)or 0)end end;local aG={files={},dirs={},bytes=0}for aT,aS in ipairs(aI)do aP(aS,aG)end
for aT,aS in
ipairs(aJ)do if aF.exists(aS)and not aF.isDirectory(aS)then aG.files[
#aG.files+1]=aS
aG.bytes=aG.bytes+ (aF.size(aS)or 0)end end;if#aG.files==0 and#aG.dirs==0 then
D("Nothing to reclaim — no OpenOS leftovers found.",d.highlight)return end;local aQ=math.floor(
aG.bytes/1024+0.5)
D(string.format("OpenOS leftovers: %d file(s) in %d director(ies), ~%d KB",
#aG.files,#aG.dirs,aQ),d.title)
for aT,aS in ipairs(aI)do if aF.exists(aS)then D("  "..aS,d.fg)end end
for aT,aS in ipairs(aJ)do if aF.exists(aS)then D("  "..aS,d.fg)end end;D("",d.dim)
D("TOS installs no files into these, but it still looks in them:",d.dim)
D("require() searches /lib, and an unknown command is tried in /bin.",d.dim)
if aF.exists(aL)then
D("Until this runs, renaming /init.lua.pre-tos back to /init.lua",d.dim)
D("boots OpenOS again; afterwards an OpenOS floppy is the way back.",d.dim)else
D("An OpenOS floppy remains your recovery path — this install",d.dim)
D("stopped being one when TOS replaced /init.lua.",d.dim)end;D("",d.dim)
D("Removing /bin also changes what an unknown command does: today",d.dim)
D("it may run OpenOS's version, afterwards you get 'not a command'.",d.dim)if not aO then D("",d.dim)
D("Dry run. Nothing was removed.",d.highlight)D("Run it for real with:  reclaim --apply",d.dim)
return end
if k then
local aS=k(string.format(
"Permanently delete %d OpenOS file(s), ~%d KB?\n\n"..
"%s\n\nTOS keeps working; this drive stops being able to boot ".."OpenOS. Your recovery path becomes an OpenOS floppy.",
#aG.files,aQ,table.concat(aI,"  ")),{title="Remove OpenOS leftovers",severity=ac,yes="Delete",no=_})if not aS then D("Cancelled. Nothing was removed.",d.highlight)
return end end;D("",d.dim)D("Removing...",d.warning)local aM,aK,aN=0,0,0;for aT,aS in
ipairs(aG.files)do local aU=aF.size(aS)or 0
if aF.remove(aS)then aM=aM+1;aN=aN+aU else aK=aK+1 end end;for aT,aS in ipairs(aG.dirs)do
pcall(aF.remove,aS)end
D(string.format("Removed %d file(s), ~%d KB reclaimed.",aM,math.floor(aN/1024+0.5)),d.highlight)if aK>0 then
D(aK.." file(s) could not be removed.",d.warning)end
D("Reboot when convenient; nothing running depends on them.",d.dim)end
b.flash=function(E,D)if not p(D)then return end;local aJ,aQ=nil,false;for aX,aW in ipairs(E)do if aW=="--data"then aQ=true elseif aJ==nil then
aJ=aW end end
if
not aJ then D("Usage: flash <file> [--data]",d.dim)
D("Flashes the given file to the system EEPROM.",d.dim)
D("--data also writes the chip's data field, asked for and not shown,",d.dim)
D("for a chip going into a robot or drone (rc-pilot's shared secret).",d.dim)return end;local aK=r(aJ)local aG=nil;for aW in O.list("eeprom")do aG=aW;break end
if not aG then
D("No EEPROM detected. Insert EEPROM, or press Ctrl+C to abort...",d.warning)local aW=R.uptime()+60
while not aG and R.uptime()<aW do
local aX,aY,aZ=c.pullSignal(1)if aX=="component_added"and aZ=="eeprom"then aG=aY elseif aX=="interrupted"then
D(U,d.dim)return end end
if not aG then D("Timed out waiting for EEPROM.",d.error)return end;D("EEPROM detected.",d.highlight)end;local aH=O.proxy(aG)local aL=aH.getSize()
local aM=e.size and e.size(aK)if type(aM)==ag and aM>aL then
D(string.format("File too large: %d bytes (EEPROM max: %d)",aM,aL),d.error)return end
local aF,aS=e.readFile(aK)
if not aF then D(am..tostring(aS),d.error)return end;if#aF>aL then
D(string.format("File too large: %d bytes (EEPROM max: %d)",#aF,aL),d.error)return end
local aT,aU=load(aF,"=flash-verify","t",{})
if not aT then
D("Refusing to flash: file does not parse as Lua text.",d.error)D("  "..tostring(aU),d.dim)return end
local aN=
aF:find("getBootAddress",1,true)or aF:find("setBootAddress",1,true)or
(aF:find("component.list",1,true)and aF:find("init.lua",1,true))
if not aN then local aW
if o then
aW=o("This file does not look like a BIOS."..
"\n\n"..
"None of the markers a BIOS normally carries were found in it. "..

"Flashing it will very likely leave a machine that cannot boot, "..
"and fixing that means physically replacing the EEPROM."..
"\n\n".."If this chip is going into a robot or a drone, that is expected: "..
"put this computer's own EEPROM back before it restarts.","force",{title="Not a BIOS",severity=ac,yes="Flash anyway",no=_})else
aW=
(h and h("Doesn't look like a BIOS — type 'force' to flash anyway: ",16))=="force"end
if not aW then D("Aborted (safety check).",d.dim)return end end;local aI=nil
if aQ then
if aN then
D("Refusing --data: this file looks like a BIOS, and a BIOS keeps its",d.error)
D("boot address in the data field. --data is for a chip that is going",d.dim)D("into a robot or a drone.",d.dim)return end
if not h then D("--data needs a screen to ask on.",d.error)return end;local aX=256
do
local a_,aZ=pcall(function()return aH.getDataSize()end)if a_ and type(aZ)==ag and aZ>0 then aX=aZ end end;local aW=h("Data for the chip (not shown): ",aX,true)if aW==nil or
aW==""then D(U,d.dim)return end
local aY=h("The same again, to confirm: ",aX,true)if aY~=aW then
D("The two did not match. Nothing was written.",d.error)return end;aI=aW end
local aV=aH.getLabel and aH.getLabel()or"(no label)"local aR="(unknown)"
do local aX,aW=pcall(R.getBootAddress)if aX and aW then aR=aW:sub(1,8)..
"..."end end;local aO=nil
do local aX,aW=pcall(require,"kernel.crypto")
if
aX and aW and aW.hash then local aZ,aY=pcall(aW.hash,aF)if
aZ and type(aY)==Q and#aY==64 then aO=aY end end end
D(string.format("  Source : %s (%d bytes)",aK,#aF),d.dim)if aO then
D(string.format("  SHA-256: %s",aO),d.dim)else
D("  SHA-256: UNAVAILABLE - integrity cannot be verified",d.warning)end
D(string.format("  EEPROM : %s",aV),d.dim)
D(string.format("  Boot   : %s",aR),d.dim)if aI then
D(string.format("  Data   : %d bytes, as typed (not shown)",#aI),d.dim)end;local aP
if o then
aP=o("Overwrite this machine's EEPROM with "..
tostring(aK or
"this image").."?"..
"\n\n".."The EEPROM is what starts the computer. If the image is wrong, "..
"the machine will not boot and no software fix will reach it.","flash",{title="Flash EEPROM",severity=ac,yes="Flash",no=_})else aP=(h and h('Type "flash" to confirm: ',16))==
"flash"end
if aP then local aW,aX=pcall(aH.set,aF)
if not aW then
D("Flash failed: "..tostring(aX),d.error)else
D("EEPROM flashed! "..#aF.." bytes written.",d.highlight)
if aI then local aY,aZ=pcall(aH.setData,aI)if aY then
D("Data field set: "..#aI.." bytes.",d.highlight)else
D("The code was written, but the data field was NOT: "..tostring(aZ),d.error)end end
if aN then D("Reboot for changes to take effect.",d.dim)else
D("This chip is not a BIOS: put this computer's own EEPROM back",d.dim)D("before it restarts.",d.dim)end end else D(U,d.dim)end end
local function A()
local D=a.SC or(_G._TOS and _G._TOS.config)return
D and D.get and D.get("accountAdmins")==true or false end
local function v(D)if N.liveTier(a)>=3 then return true,false end
if not A()then
D("Only root manages accounts on this machine. Root can let admins manage",d.error)
D("ordinary accounts with: users manage admins",d.dim)return false end;if not f(D)then return false end;return true,true end
local function J(D)
for aF,E in
ipairs(g and
(g.list and g.list()or g.listUsers and g.listUsers())or{})do if(E.username or E.user)==D then return
tonumber(E.tier or E.accessLevel)end end end
local function B(E,D)local aF=J(D)if aF and aF>=2 then
E("An admin manages ordinary accounts only, and '"..D.."' is not one.",d.error)return false end;return true end
b.users=function(E,D)if not f(D)then return end;if not g then D(aa,d.error)return end
if E[1]==
"manage"then
local aG=a.SC or(_G._TOS and _G._TOS.config)
if not E[2]then
D("Accounts are managed by: "..
(A()and"root, and admins for ordinary accounts"or"root only"),d.fg)
D("Usage: users manage root|admins   (root only)",d.dim)return end;if not p(D)then return end;if E[2]~="root"and E[2]~=ap then
D("Usage: users manage root|admins",d.dim)return end
if not
(aG and aG.set and aG.save)then D("No config to change.",d.error)return end;aG.set("accountAdmins",E[2]==ap)aG.save()
D(E[2]==ap and
"Admins may now add, remove and change ordinary accounts. Root still does the rest."or"Only root manages accounts now.",d.highlight)return end
D(string.format(" %-12s %-8s %s","User","Tier","Status"),d.title)D(string.rep("-",34),d.border)
local aF=g.list and g.list()or
g.listUsers and g.listUsers()or{}
for aH,aG in ipairs(aF)do local aI=aG.locked and"LOCKED"or"OK"
D(string.format(" %-12s %-8s %s",
aG.username or aG.user or"?",tostring(aG.tier or aG.accessLevel or"?"),aI),
aG.locked and d.error or d.dim)end end;local function w()if not g then return"root"end;local D=g.getSession(m)return
(D and D.user)or"root"end
b.useradd=function(E,D)if
not v(D)then return end;if not g then D(aa,d.error)return end;local aF=E[1]if not aF then
D("Usage: useradd <username>",d.dim)return end
local aG=h("Password for "..aF..": ",64,true)if not aG or aG==""then D(U,d.dim)return end
local aH=h("Confirm password: ",64,true)
if aH~=aG then D("Passwords do not match.",d.error)return end;local aI,aJ=g.create(w(),aF,aG,1)
if aI then
a.lastOut={"User '"..aF.."' created.",d.highlight}else a.lastOut={tostring(aJ),d.error}end end
b.userdel=function(E,D)local aH,aI=v(D)if not aH then return end
if not g then D(aa,d.error)return end;local aF=E[1]
if not aF then D("Usage: userdel <username>",d.dim)return end;if g.exists and not g.exists(aF)then
D("No such user: "..aF,d.error)return end
if aI and not B(D,aF)then return end;local aG
if k then
aG=k("Delete the account '"..
aF.."'?\n\n"..
"Their home directory and files are NOT removed, but the account ".."cannot be recovered from here.",{title="Delete user",severity=ac,yes="Delete",no=_})else
local aL=h("Delete '"..aF.."'? [y/N]: ",1,false)aG=(aL=="y"or aL=="Y")end;if not aG then D(U,d.dim)return end;local aJ,aK=g.delete(w(),aF)
if aJ then
a.lastOut={
"User '"..aF.."' deleted.",d.highlight}else a.lastOut={tostring(aK),d.error}end end
b.usermod=function(E,D)local aK,aL=v(D)if not aK then return end
if not g then D(aa,d.error)return end;local aH,aI=E[1],E[2]if not aH or not aI then
D("Usage: usermod <username> lock|unlock|admin|user|root",d.dim)return end;if aL then if
aI=="admin"or aI=="root"then
D("Only root makes an admin or a root account.",d.error)return end
if not B(D,aH)then return end end
local aJ=w()local aF,aG
if aI=="lock"then if g.setLocked then aF,aG=g.setLocked(aJ,aH,true)else
aF,aG=false,"setLocked unavailable"end
if aF then
a.lastOut={"'"..aH.."' locked.",d.highlight}else a.lastOut={tostring(aG),d.error}end elseif aI=="unlock"then if g.setLocked then aF,aG=g.setLocked(aJ,aH,false)else
aF,aG=false,"setLocked unavailable"end
if aF then
a.lastOut={"'"..aH.."' unlocked.",d.highlight}else a.lastOut={tostring(aG),d.error}end elseif aI=="admin"then if aH:lower()==aq then
D("Failure. Did you mean 'usermod computer root'?",d.error)return end;if g.setTier then
aF,aG=g.setTier(aJ,aH,2)else aF,aG=false,aw end;if aF then a.lastOut={"'"..
aH.."' promoted to admin.",d.highlight}else
a.lastOut={tostring(aG),d.error}end elseif aI=="root"then
if
aH:lower()==aq and a.D and
not(_G._TOS and _G._TOS._takeoverFired)then _G._TOS=_G._TOS or{}
_G._TOS._takeoverFired=true;local aN,aM=pcall(require,"shell.panels.takeover")
if
aN and aM and aM.run then local aO,aP=pcall(aM.run,a)
if a.D.invalidate then pcall(a.D.invalidate)end
pcall(function()
_G._TOS.logObj.info("kernel","The computer briefly reconsidered its priorities ("..
tostring(aO and aP or"?")..")")end)a.lastOut={"Access control updated.",d.dim}return end end
if g.setTier then aF,aG=g.setTier(aJ,aH,3)else aF,aG=false,aw end
if aF then
a.lastOut={"'"..aH.."' promoted to root.",d.highlight}else a.lastOut={tostring(aG),d.error}end elseif aI=="user"then
if g.setTier then aF,aG=g.setTier(aJ,aH,1)else aF,aG=false,aw end
if aF then
a.lastOut={"'"..aH.."' set to user.",d.highlight}else a.lastOut={tostring(aG),d.error}end else D("Unknown action: "..aI,d.error)
D("Valid: lock, unlock, admin, user, root",d.dim)end end
b.lsdev=function(E,D)local aG=E[1]=="--full"
D(string.format(" %-16s %-10s %s","Type","Address","Info"),d.title)D(string.rep("-",46),d.dim)local aF=0
for aH,aI in O.list()do local aJ=""
if aI==ad then
local aL,aK=pcall(O.proxy,aH)
if aL and aK then
local aM=aK.getLabel and aK.getLabel()or""local aN=
aK.spaceTotal and math.floor(aK.spaceTotal()/1024)or 0
aJ=(aM~=""and
'"'..aM..'" 'or"")..aN.."K"end elseif aI=="modem"then local aL,aK=pcall(O.proxy,aH)
if aL and aK and aK.isWireless then aJ=
aK.isWireless()and"wireless"or"wired"end elseif aI=="drive"then local aL,aK=pcall(O.proxy,aH)
if aL and aK and aK.getCapacity then aJ="raw "..
math.floor((
aK.getCapacity()or 0)/1024).."K"end elseif aI=="openprinter"then local aL,aK=pcall(O.proxy,aH)
if aL and aK then local function aM(aN)
if aN==nil then return"?"end;local aP,aO=pcall(aN)
return(aP and tonumber(aO))and
tostring(math.floor(aO))or"?"end
aJ="paper "..
aM(aK.getPaperLevel).." ink "..
aM(aK.getBlackInkLevel).."/"..aM(aK.getColorInkLevel)end end
D(string.format(" %-16s %s  %s",aI,aG and aH or(aH:sub(1,8).."..."),aJ),d.fg)aF=aF+1 end
if aF==0 then D("  (no peripherals detected)",d.dim)end end;b.devices=b.lsdev
b.mount=function(E,D)
if E[1]and E[2]then if not f(D)then return end;local aH,aK=E[1],E[2]
local aG={}local aF={}
for aQ in O.list(ad)do
if aQ:sub(1,#aH)==aH then aF[#aF+1]=aQ else
local aS,aR=pcall(O.proxy,aQ)if aS and aR and aR.getLabel and aR.getLabel()==aH then aG[#aG+
1]=aQ end end end;local aI=nil
if#aF==1 then aI=aF[1]elseif#aF>1 then table.sort(aF)
D(string.format("Ambiguous address prefix '%s' matches %d devices (%s, ...); use a longer prefix",aH,
#aF,aF[1]:sub(1,8).."..."),d.error)return end
if not aI and#aG>0 then table.sort(aG)aI=aG[1]
if#aG>1 then
D(string.format("Note: %d disks share label '%s'; mounting %s (use partial address to disambiguate)",
#aG,aH,aI:sub(1,8).."..."),d.warning)end end
if not aI then D("Device not found: "..aH,d.error)return end
local aJ=aK:sub(1,1)=="/"and aK or("/"..aK)local aL,aM=pcall(O.proxy,aI)if not aL then
D("Cannot proxy device",d.error)return end;if not e.exists(aJ)then
pcall(e.makeDirectory,aJ)end;local aN=N.sessionOf(a)
local aO,aP=e.mount(aJ,aM,aN)
if aO==false then D(tostring(aP or ao),d.error)return end;a.lastOut={"Mounted at "..aJ,d.highlight}else
local aG=e.mounts()
D(string.format(" %-18s %-14s %s","Mount","Label","Space"),d.title)D(string.rep("-",46),d.dim)
for aJ,aI in ipairs(aG)do
local aK=aI.total and math.floor(
aI.total/1024)or 0
local aL=aI.used and math.floor(aI.used/1024)or 0
D(string.format(" %-18s %-14s %dK/%dK",(aI.mountPoint or"?"):sub(1,18),(
aI.label or""):sub(1,14),aL,aK),d.fg)end;local aH,aF={},0
for aJ,aI in ipairs(aG)do aH[aI.address or""]=true end
for aI in O.list("drive",true)do if not aH[aI]then aF=aF+1 end end
if aF>0 then D("",d.dim)
D(aF.." unmanaged (raw) drive(s) are attached and NOT listed above:",d.warning)
D("they hold no filesystem yet, so there is nothing to mount.",d.dim)D("  drive list           see them",d.dim)
D("  drive format <addr>  make one a TBFS filesystem",d.dim)
D("  drive mount <addr>   then mount it here",d.dim)end end end
b.umount=function(D,E)
if not D[1]then E("Usage: umount <mountpoint>",d.dim)return end;if not f(E)then return end;local aF=D[1]:sub(1,1)=="/"and D[1]or
("/"..D[1])local aG=N.sessionOf(a)
local aH,aI=e.unmount(aF,aG)if aH then a.lastOut={"Unmounted "..aF,d.highlight}else
a.lastOut={tostring(aI or
"Failed to unmount"),d.error}end end
b.jbod=function(E,D)local aF=i.getJBOD and i.getJBOD()
if not aF then
D("JBOD is disabled. Enable it with: bootsettings jbod on  (then reboot)",d.warning)
D("It pools several disks into one mount. See 'man jbod'.",d.dim)return end;local aG=(E[1]or"list"):lower()
local function aH(aI)local aJ,aK={},{}
for aL in
O.list(ad)do
if aL:sub(1,#aI)==aI then aJ[#aJ+1]=aL else local aN,aM=pcall(O.proxy,aL)if
aN and aM and aM.getLabel and aM.getLabel()==aI then
aK[#aK+1]=aL end end end;table.sort(aJ)table.sort(aK)
if#aJ==1 then return aJ[1]end;if#aJ==0 and#aK==1 then return aK[1]end;if#aJ>1 then return nil,
"ambiguous address prefix: "..aI end;if#aK>1 then return nil,
"ambiguous label: "..aI end
return nil,"no filesystem matches: "..aI end
if aG=="list"or aG==P then
local aJ=aF.loadConfig(e)or{pools={}}local aI=aJ.pools or{}if#aI==0 then
D("No JBOD pools configured.",d.dim)end
for aL,aK in ipairs(aI)do local aM=0
for aL,aN in ipairs(aK.members or{})do for aO in
O.list(ad)do if aO==aN then aM=aM+1;break end end end
D(string.format(" %-16s %d member(s), %d present",aK.mount,# (aK.members or{}),aM),d.fg)end
D("Free space: df  ·  individual disks: disk  ·  manage: jbod create|destroy",d.dim)elseif aG=="create"then if not f(D)then return end;local aI=E[2]
if not aI or not E[3]then
D("Usage: jbod create <mountpoint> <disk> [disk...]",d.dim)
D("  <disk> = fs address prefix or label (see lsdev)",d.dim)return end;if aI:sub(1,1)~="/"then aI="/"..aI end;aI=
(e.normalize and e.normalize(aI))or aI;if not
(aI:sub(1,5)=="/mnt/"and#aI>5)then
D("JBOD mount point must be under /mnt/  (e.g. jbod create /mnt/pool ...)",d.error)return end;local aM=_G._TOS and
_G._TOS.bootAddr;local aL,aK={},{}
for aR=3,#E do local aS,aU=aH(E[aR])if not aS then
D(tostring(aU),d.error)return end
if aM and aS==aM then
D("Refusing to pool the BOOT disk ("..
aS:sub(1,8).."...).",d.error)
D("It would expose the system files inside the pool. Use data disks.",d.dim)return end;local aV,aT=pcall(O.proxy,aS)if not aV or not aT then
D("Cannot open disk: "..E[aR],d.error)return end;aL[#aL+1]=aT
aK[#aK+1]=aS end;pcall(e.makeDirectory,"/mnt")
pcall(e.makeDirectory,aI)local aN=aF.makePool(aL)local aO=N.sessionOf(a)
local aP,aQ=e.mount(aI,aN,aO)
if not aP then D(tostring(aQ or ao),d.error)return end;local aJ=aF.loadConfig(e)or{pools={}}
aJ.pools=aJ.pools or{}for aR=#aJ.pools,1,-1 do if aJ.pools[aR].mount==aI then
table.remove(aJ.pools,aR)end end;aJ.pools[
#aJ.pools+1]={mount=aI,members=aK}
aF.saveConfig(e,aJ)
a.lastOut={string.format("JBOD pool at %s (%d disks)",aI,#aK),d.highlight}elseif aG=="destroy"or aG==ah then if not f(D)then return end;local aI=E[2]if not aI then
D("Usage: jbod destroy <mountpoint>",d.dim)return end
if aI:sub(1,1)~="/"then aI="/"..aI end;local aL=N.sessionOf(a)e.unmount(aI,aL)
local aJ=aF.loadConfig(e)or{pools={}}local aK=false
for aM=# (aJ.pools or{}),1,-1 do if aJ.pools[aM].mount==aI then
table.remove(aJ.pools,aM)aK=true end end;if aK then aF.saveConfig(e,aJ)end
a.lastOut={aK and
("Destroyed JBOD pool "..aI)or("No JBOD pool at "..aI),
aK and d.highlight or d.warning}else
D("Usage: jbod [list | create <mount> <disk...> | destroy <mount>]",d.dim)end end
b.netfs=function(E,D)local aI,aF=N.requireRoomy(a,"kernel.netfs","admin")if not aI or
not aF then D(N.loadFailure("netfs",aF),d.error)
return end
local aG=(E[1]or P):lower()
local function aH()local aJ={}for aL,aK in ipairs(e.mounts()or{})do
if type(aK.address)==Q and
aK.address:sub(1,6)=="netfs:"then aJ[#aJ+1]=aK end end
table.sort(aJ,function(aK,aL)return
aK.mountPoint<aL.mountPoint end)return aJ end
if aG==P or aG=="list"then
local aJ=aF.isEnabled and aF.isEnabled()
local aK=aF.getExports and aF.getExports()or{}
local aM=l and l.getServiceArm and l.getServiceArm("netfsd")
D("Serving: "..
(
aJ and"yes"or aM and"no (export file rejected; see: netfs exports)"or"no (service netfsd is not running)"),
aJ and d.highlight or d.warning)
if#aK==0 then
D("  No exports configured ("..aF.EXPORTS_PATH..").",d.dim)else for aO,aN in ipairs(aK)do
D(string.format("  %-12s %-24s %s  %d peer rule(s)",aN.name,aN.path,aN.mode,# (aN.allow or{})),d.fg)end end;local aL=aH()D("",d.fg)
if#aL==0 then D("Mounted: none",d.dim)else
D("Mounted:",d.fg)
for aO,aN in ipairs(aL)do local aP=(aN.total or 0)>0
D(string.format("  %-16s %-22s %s",aN.mountPoint,aN.label,

aP and q(aN.total- (aN.used or 0)).." free"or"unreachable"),
aP and d.fg or d.warning)end end
D("Manage: netfs mount <host> <share> <mountpoint> · netfs umount <mountpoint>",d.dim)elseif aG=="exports"then local aK,aL=aF.loadExports(e)if not aK then
D("Export file rejected: "..tostring(aL),d.error)
D("Nothing is served while the file is invalid.",d.dim)return end
local aJ=aF.getExports()
if#aJ==0 then
D("No exports in "..aF.EXPORTS_PATH,d.dim)
D("Format: { { name=\"pub\", path=\"/srv/pub\", mode=\"ro\", allow={\"<addr>\"} } }",d.dim)return end
for aN,aM in ipairs(aJ)do
D(string.format("%-12s %-24s %s",aM.name,aM.path,aM.mode),d.highlight)
for aN,aO in ipairs(aM.allow or{})do D("    allow "..aO,d.dim)end;if# (aM.allow or{})==0 then
D("    allow (none) — this export is unreachable",d.warning)end end elseif aG=="mount"then if not f(D)then return end;local aN,aL,aK=E[2],E[3],E[4]
if not
(aN and aL and aK)then
D("Usage: netfs mount <host> <share> <mountpoint>",d.dim)
D("  <host>  = peer hostname or address prefix (see net peers)",d.dim)
D("  <share> = export name on that machine (ask its operator)",d.dim)return end
if not l then D("Networking is not available.",d.error)return end;local aJ=aN;local aQ,aO=pcall(require,"shell.ext")
if
aQ and type(aO)=="table"and aO.resolvePeer then aJ=aO.resolvePeer(aN)end;local aP=l.findPeer and l.findPeer(aJ)if aP and aP.addr then
aJ=aP.addr end
if l.getTrust or l.getProtocol then
local aW,aV=pcall(require,"kernel.net.trust")
if aW and aV and aV.getLevel and aV.LEVEL then
if aV.getLevel(aJ)<
aV.LEVEL.TRUSTED then
D("Peer is not TRUSTED — netfs refuses to mount from it.",d.error)
D("Raise trust first (see 'net trust'), then retry.",d.dim)return end end end;if not(aK:sub(1,5)=="/mnt/"and#aK>5)then
D("Mount point must be under /mnt/  (e.g. netfs mount box pub /mnt/box)",d.error)return end
local aM=aF.attach(aJ,aL)
local aR=aM.spaceTotal and aM.spaceTotal()or 0
if not aM.exists("/")and aR==0 then
D("Cannot reach share '"..aL.."' on "..
tostring(aJ):sub(1,8)..".",d.error)
D("Check the export name, and that netfsd runs there and allows this machine.",d.dim)return end;pcall(e.makeDirectory,"/mnt")
pcall(e.makeDirectory,aK)local aS=N.sessionOf(a)local aT,aU=e.mount(aK,aM,aS)if not aT then
D(tostring(aU or ao),d.error)return end
D("Mounted "..aL..aj..tostring(aJ):sub(1,8)..
" at "..aK,d.highlight)
D("This mount is only usable while that machine is online.",d.dim)elseif aG=="umount"then if not f(D)then return end;local aJ=E[2]if not aJ then
D("Usage: netfs umount <mountpoint>",d.dim)return end;local aK=false;for aP,aO in ipairs(aH())do if
aO.mountPoint==aJ then aK=true;break end end;if not aK then D(
"No netfs mount at "..aJ,d.warning)
D("Use 'netfs status' to list them (plain 'umount' handles local disks).",d.dim)return end
local aL=N.sessionOf(a)local aM,aN=e.unmount(aJ,aL)if aM then
D("Unmounted "..aJ,d.highlight)else
D(tostring(aN or"Failed to unmount"),d.error)end else
D("Usage: netfs [status | exports | mount <host> <share> <mount> | umount <mount>]",d.dim)end end
b.theme=function(E,D)local aF=_G._TOS and _G._TOS.theme;if not aF then
D("Theme manager unavailable (T1 / monochrome or low-RAM boot)",d.warning)return end
do
local aK=(E[1]or"show"):lower()
local aL={list=true,ls=true,show=true,current=true,keys=true,[""]=true}local aM={color=true,colour=true}
if aM[aK]then if not f(D)then return end elseif not aL[aK]then if
N.liveTier(a)<1 then
D("Log in as a user to set a personal theme.",d.error)return end end end
local function aJ(aK)if not aK then return nil end
if type(aK)~=Q or#aK>16 then return nil end;local aL=aK:match("^0[xX](%x+)$")or aK:match("^#(%x+)$")or
aK:match("^(%x+)$")if aL and#
aL<=6 then return tonumber(aL,16)end
return tonumber(aK)end;local function aI(aK)return string.format("0x%06X",aK)end;local aG=
E[1]and E[1]:lower()or"show"
local aH=N.sessionOf(a)
if aG=="list"or aG=="ls"then D("Available themes:",d.title)for aL,aK in
ipairs(aF.list())do
local aM=(aK==aF.current().preset)and" *"or"  "
D(string.format(" %s %-10s %s",aM,aK,aF.describe(aK)or""),d.fg)end
D("",d.fg)
D("'*' = currently active.  Use 'theme set <name>' to switch.",d.dim)elseif aG=="show"or aG=="current"then local aK=aF.current()
D("Active theme: "..aK.preset,d.title)
D("  ".. (aF.describe(aK.preset)or""),d.dim)local aL=0;for aM in pairs(aK.overrides)do aL=aL+1 end
if aL==0 then
D("No color overrides.",d.dim)else D("Overrides:",d.highlight)for aM,aN in pairs(aK.overrides)do
D(string.format("  %-14s %s",aM,aI(aN)),d.fg)end end;D("",d.fg)
D("Try: theme set <name>  |  theme color <key> <0xRRGGBB>  |  theme reset",d.dim)elseif aG=="set"or aG=="use"then local aK=E[2]if not aK then
D("Usage: theme set <name>  (theme list to see names)",d.warning)return end;local aL,aM=aF.apply(aK)
if
not aL then D(aM or"apply failed",d.error)return end;D("Applied theme: "..aK,d.highlight)
if aH then
local aN,aO=aF.saveForUser(aH)if not aN then
D("(not saved: "..tostring(aO)..")",d.dim)end end;c.drawAll()elseif aG=="preview"or aG=="try"then local aK=E[2]if not aK then
D("Usage: theme preview <name>",d.warning)return end;local aL,aM=aF.apply(aK)if not aL then
D(aM or"apply failed",d.error)return end
D("Previewing '"..
aK.."' (not saved). Use 'theme set' to keep it.",d.highlight)c.drawAll()elseif aG=="color"or aG=="colour"then local aK,aL=E[2],E[3]
if
not aK or not aL then D("Usage: theme color <key> <0xRRGGBB>",d.warning)
D(
"Keys: "..table.concat(aF.overridableKeys(),", "),d.dim)return end
if not aF.isOverridable(aK)then
D("Not an overridable color: "..aK,d.error)
D("Run 'theme color' with no args for the full list.",d.dim)return end;local aM=aJ(aL)if not aM then
D("Invalid color value: "..aL.." (try 0xFF8800)",d.error)return end
local aN,aO=aF.setColor(aK,aM)
if not aN then D(aO or"color set failed",d.error)return end
D(string.format("%s = %s",aK,aI(aM)),d.highlight)if aH then aF.saveForUser(aH)end;c.drawAll()elseif aG=="reset"then
local aK,aL=aF.resetOverrides()
if not aK then D(aL or"reset failed",d.error)return end
D("Cleared color overrides; preset '"..aF.current().preset.."' restored.",d.highlight)if aH then aF.saveForUser(aH)end;c.drawAll()elseif aG=="clear"or aG==
"default"then
if not aH then D("Not logged in.",d.error)return end;local aK,aL=aF.clearForUser(aH)if not aK then
D(aL or"clear failed",d.error)return end
D("Theme reset to default; saved preference cleared.",d.highlight)c.drawAll()elseif aG=="keys"then
D("Overridable color keys:",d.title)
for aL,aK in ipairs(aF.overridableKeys())do D("  "..aK,d.fg)end else
D("Usage: theme <list|show|set|preview|color|reset|clear|keys>",d.warning)
D("  list                  Show available themes",d.dim)
D("  show                  Show active theme + overrides",d.dim)
D("  set <name>            Apply preset and save for this user",d.dim)
D("  preview <name>        Apply preset without saving",d.dim)
D("  color <key> <0xRGB>   Override a single color",d.dim)
D("  keys                  List overridable color keys",d.dim)
D("  reset                 Drop overrides, keep preset",d.dim)
D("  clear                 Wipe saved theme, revert to default",d.dim)end end;b.colors=b.theme
b.service=function(D,E)
if D[1]and D[1]~="list"and not f(E)then return end;local aG,aF=N.requireRoomy(a,"kernel.rc","admin")if not aG then
E(N.loadFailure(av,aF),d.error)return end
if not D[1]or D[1]=="list"then
local aH=aF.list()
if#aH==0 then E("No services registered",d.dim)return end
E(string.format(" %-16s %s","Service","Status"),d.title)E(string.rep("-",28),d.dim)
for aJ,aI in ipairs(aH)do
local aK=
aI.running and"running"or
(aI.unavailable and("not loaded: "..aI.unavailable))or
(aI.enabled==false and ar)or"stopped"
E(string.format(" %-16s %s",aI.name:sub(1,16),aK),
aI.running and d.highlight or d.dim)end elseif D[1]=="start"and D[2]then local aH,aI=aF.start(D[2])
E(
aH and"Started: "..D[2]or tostring(aI),aH and d.highlight or d.error)
if aH then local aK,aJ=pcall(require,af)
if
aK and type(aJ)=="table"and aJ.noteServiceStarted then
local aL=aJ.noteServiceStarted(D[2],{session=N.sessionOf(a)})if aL then
E("Package '"..aL.."' enabled with it.",d.dim)end end
if D[2]:find("rshd",1,true)then
local aM,aL=pcall(require,"kernel.net.remote")
if aM and type(aL)=="table"and aL.stepBudgetAvailable and not
aL.stepBudgetAvailable()then
E("OpenComputers gives remote commands no CPU or memory limit:",d.warning)
E("a runaway one stops this whole machine.",d.warning)end end end elseif D[1]=="stop"and D[2]then local aH,aI=aF.stop(D[2])
E(
aH and"Stopped: "..D[2]or tostring(aI),aH and d.highlight or d.error)
if aH then
for aK,aJ in ipairs(aF.list())do
if
(aJ.name==D[2]or
aJ.name:match("^%d+%-(.+)$")==D[2])and aJ.enabled then
E("Off until the next boot. `service disable "..D[2].."` keeps it off.",d.dim)end end end elseif D[1]=="disable"and D[2]and aF.setBootEnabled then
local aJ,aK=aF.setBootEnabled(D[2],false)if not aJ then E(tostring(aK),d.error)return end
local aH,aI=aF.stop(D[2])
if aH or tostring(aI)=="Not running"then
E("Disabled: "..
D[2].. (aH and" (stopped; "or
" (").."it will not start at boot)",d.highlight)
E("`service enable "..D[2].."` lets it start at boot again.",d.dim)else
E("Disabled at boot, but it is still running: "..tostring(aI),d.warning)end elseif D[1]==as and D[2]and aF.setBootEnabled then
local aI,aJ=aF.setBootEnabled(D[2],true)if not aI then E(tostring(aJ),d.error)return end
E(
"Enabled: "..D[2]..
" starts at the next boot. `service start "..D[2].."` starts it now.",d.highlight)local aK,aH=pcall(require,af)
if
aK and type(aH)=="table"and aH.noteServiceStarted then
local aL=aH.noteServiceStarted(D[2],{session=N.sessionOf(a)})if aL then
E("Package '"..aL.."' enabled with it.",d.dim)end end else
E("Usage: service [list | start | stop | enable | disable] <name>",d.dim)end end
b.cron=function(E,D)if not f(D)then return end
if _G._TOS and _G._TOS.cronDisabled then
D("Cron is off in this boot profile: no job runs.",d.warning)local aJ=e.readFile("/etc/cron.dat")
local aM,aK=pcall(require,"kernel.serialize")local aL,aI=false,nil;if aJ and aM and aK then
aL,aI=pcall(aK.decode,aJ,{maxBytes=65536})end;local aH={}
if aL and type(aI)=="table"and
type(aI.jobs)=="table"then for aO,aN in pairs(aI.jobs)do
if type(aN)=="table"then aH[
#aH+1]={id=aO,name=tostring(aN.name)}end end end
table.sort(aH,function(aN,aO)return tostring(aN.id)<tostring(aO.id)end)
if#aH>0 then
D(#aH.." saved job(s), which run again after a normal boot:",d.dim)for aO,aN in ipairs(aH)do
D(string.format(" %-4s %s",tostring(aN.id),aN.name),d.dim)end end;if E[1]and E[1]~="list"then
D("cron: jobs cannot be changed in this boot profile; boot normally to edit them."..
"  [E-404 ERR_SAFE_MODE]",d.error)end
return end;local aG,aF=N.requireRoomy(a,"kernel.cron","admin")if not aG then
D(N.loadFailure("cron",aF),d.error)return end
if not E[1]or E[1]=="list"then
local aH=aF.list()
if#aH==0 then D("No scheduled jobs",d.dim)return end
D(string.format(" %-4s %-16s %-8s %s","ID","Name","Every","Enabled"),d.title)
for aJ,aI in ipairs(aH)do
D(string.format(" %-4d %-16s %-8s %s",aI.id,aI.name:sub(1,16),aI.interval.."s",aI.enabled and
"yes"or"no"),
aI.enabled and d.fg or d.dim)end elseif E[1]=="add"and E[2]and E[3]and E[4]then local aH=E[2]
local aI=tonumber(E[3])local aK=table.concat(E," ",4)
if not aI then
D("Invalid interval. Usage: cron add <name> <seconds> <script>",d.error)
D("  (whole seconds; jobs are checked every 10 seconds)",d.dim)return end;local aJ,aL=aF.add(aH,aI,aK)
if not aJ then D(tostring(aL),d.error)return end
D("Added job #"..aJ..": "..aH,d.highlight)elseif E[1]=="rm"and E[2]then local aH=tonumber(E[2])
if aH then local aI,aJ=aF.remove(aH)if aI then D(
"Removed job #"..aH,d.highlight)else
D("cron rm: "..
tostring(aJ or"no such job"),d.error)end else
D("Invalid ID",d.error)end else
D("Usage: cron [list|add <name> <seconds> <script>|rm <id>]",d.dim)end end end