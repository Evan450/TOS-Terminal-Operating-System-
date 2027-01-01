
local G,H,w,x,z,A,B,I,C,D,J,K,v,y,E,L,M,N="  %-20s FAILED: %s","(--dry-run: nothing was changed)","--allow-unsigned","--allow-unverified","--dry-run","--dryrun","--force","From repos nobody configured: ","Refused: ","compact","enable","floppy","install","kernel.pkgsign","remove","string","uninstall","version"local F=require("computer")
local u=require("shell.panels.helpers")
return
function(c,a,b)local h,d=a.P,a.T;local i=b.rp;local m=b.adminOnly;local e=b.promptInput;local f=b.confirm
local k=b.confirmTyped;local l=1280
local g={tofu="trusted keys, or a new key you approve; never unsigned.",trusted="trusted keys only.",off="nothing; configured repos only."}
local function j(q,p,r)local o=tostring(q)
if not
(o:find("not enough memory",1,true)or
o:find("not enough free memory",1,true)or o:find("Out of memory",1,true))then return end
local s=math.floor(
(F.totalMemory and F.totalMemory()or 0)/1024)
if s<l then
p(string.format("%s needs %d KB of RAM; this machine has %d KB.",r,l,s),d.dim)else
p("Something else is holding the memory it needs: close other tabs or ".."programs, or reboot, and try again.",d.dim)end end;local n={list=true,search=true,available=true,info=true}
c.pkg=function(q,p)if q[1]and
not n[q[1]]and not m(p)then return end
local V,o=u.requireRoomy(a,"kernel.pkg","pkg")if not V or not o then local X=u.loadFailure("pkg",o)p(X,d.error)
j(X,p,"The package manager")return end;local r=q[1]
if

(
r==M or r==E or r==J or r=="disable")and q[3]and tostring(q[3]):sub(1,1)~="-"then local X=c.pkg;for Y=2,#q do X({r,q[Y]},p)end;return end
local function t(X)
for Z,Y in ipairs(X or{})do local _=o.info and o.info(Y)
if type(_)=="table"and _.kind==
"service"then local aa={}
for Z,ac in ipairs(_.files or{})do
local ad=tostring(ac):match("^/etc/rc%.d/(.+)%.lua$")if ad then aa[#aa+1]=ad end end
local ab=type(_.service)=="table"and _.service.defaultState=="disabled"
for Z,ac in ipairs(aa)do
p(string.format(
ab and"  %s's service is installed switched off. To start it: service start %s"or"  %s runs as a service from the next boot. To start it now: service start %s",Y,ac),d.dim)end end end end
local function O(X,Y)local Z=X.usedBy or{}
local _=#Z>1 and
table.concat(Z,", ",1,#Z-1).." and "..Z[#Z]or Z[1]return
string.format("%s %s -> %s%s",Y or X.name,tostring(X.from),tostring(X.to),_ and
(", which ".._.." also use".. (
#Z==1 and"s"or""))or"")end
local function T(X,Y)local Z={}for ab,aa in ipairs(X)do Z[#Z+1]="  "..O(aa)end;return
"'"..
tostring(Y)..
"' needs a newer copy of what is installed:\n\n"..table.concat(Z,"\n")end
local function U(X)if X then return true end;if not(f or e)then return nil end
return
function(Z,Y)local _=T(Z,Y)
if f then return
f(_..
"\n\nUpgrade, and install '"..tostring(Y).."'?",{title="Upgrade a shared package?",severity=v,yes="Upgrade",no="Cancel"})end;p(_,d.warning)
local aa=(e("Upgrade and install? [y/N]: ",4)or""):lower()return aa=="y"or aa=="yes"end end
local function P(X,Y)
for aa,Z in ipairs(X and X.upgraded or{})do
p(Y.."Upgraded: "..
Z.name.." "..tostring(Z.from).." -> "..
tostring(Z.to),d.highlight)for aa,_ in
ipairs(o.serviceStems and o.serviceStems(Z.name)or{})do
p(Y.."  Restart it to run the new code: service restart ".._,d.dim)end end end
local function Q(X)
for Z,Y in ipairs(X or{})do if Z>8 then
p(string.format("...and %d more.",#X-8),d.dim)break end
p(string.format("repo '%s' is behind: it has %s %s, and '%s' has %s",tostring(Y.repo),tostring(Y.name),tostring(Y.version),tostring(Y.newestRepo),tostring(Y.newest)),d.warning)end end
local function R(X)local Z,Y=pcall(require,"shell.panels.commands")
if not(Z and
type(Y)=="table"and Y.entry)then return end
for ab,aa in ipairs(X or{})do local ac=o.info and o.info(aa)local ad=
type(ac)=="table"and
type(ac.commands)=="table"and ac.commands or{}
local _={}for ae in pairs(ad)do
if type(ae)==L and Y.entry(ae)and(Y.NEEDS or{})[ae]~=
"module:"..aa then _[#_+1]=ae end end
table.sort(_)for ab,ae in ipairs(_)do
p(string.format("  '%s' is a built-in's name, so typing it runs the built-in.",ae),
d.warning or d.fg)end end end
local function s()local X={}
for Z,Y in ipairs((o.list and o.list())or{})do local _=
type(Y)=="table"and Y.name or Y;if
type(_)==L then X[_]=true end end;return X end
local function W(X,Y)
local Z=((X.name or"").." ".. (X.description or"")..
" ".. (X.category or"")):lower()return Z:find(Y:lower(),1,true)~=nil end
local function S(X,Y)local Z=2
while Z<=#q do local _=tostring(q[Z])
if X[_]=="value"then Z=Z+1 elseif _:sub(1,2)=="--"and
not X[_]then
p(string.format("pkg %s: unknown option '%s' -- nothing was done.",tostring(r),_),d.error)p("Options: "..Y,d.dim)return true end;Z=Z+1 end;return false end
if not r or r=="list"then local X=o.list()if#X==0 then
p("No packages installed.",d.dim)return end
p(string.format(" %-24s %-10s %s","name",N,"kind"),d.title)
for Z,Y in ipairs(X)do
p(string.format(" %-24s %-10s %s%s",Y.name:sub(1,24),(Y.version or"?"):sub(1,10),
Y.kind or"?",Y.enabled==false and"  (disabled)"or""),
Y.enabled==false and d.dim or d.fg)end elseif r=="search"or r=="available"then
local X=o.listAllAvailable({includeRemote=true})
if#X==0 then p("No packages available.",d.dim)
p("Looked on disk under /usr/repo, /var/repo and /mnt/*",d.dim)local _=o.repos and o.repos()or{}
if#_==0 then
p("No remote repos are configured — add one with:",d.dim)
p("  pkg repo add <name> <https://host/path>",d.dim)else
p(#_.." remote repo(s) configured but none answered.",d.dim)
p("That usually means no internet card, or the host is",d.dim)
p("unreachable. `pkg repo list` shows what is configured.",d.dim)end;return end;local Y=q[2]
if Y then local _={}
for ab,aa in ipairs(X)do if W(aa,Y)then _[#_+1]=aa end end;if#_==0 then
p("Nothing available matches '"..Y.."'. `pkg search` lists everything.",d.dim)return end;X=_ end
table.sort(X,function(_,aa)
if
(_.category or"misc")~= (aa.category or"misc")then return
(_.category or"misc")< (aa.category or"misc")end;return(_.name or"")< (aa.name or"")end)
p(string.format(" %-20s %-10s %s","name",N,"source"),d.title)local Z=nil
for ab,aa in ipairs(X)do local _=aa.category or"misc"if _~=Z then Z=_
p("  [".._.."]",d.dim)end
local ac=aa.remote and
("repo:"..tostring(aa.repo or"?"))or tostring(aa.root or"?")
p(string.format(" %-20s %-10s %s",(aa.name or"?"):sub(1,20),(aa.version or"?"):sub(1,10),ac),d.fg)end elseif r=="trust"then local X=(q[2]or"list"):lower()
if X=="list"then
local Y=o.trustList()
if#Y==0 then
p("No publisher keys are trusted on this machine.",d.dim)
p("Every package therefore reads as unsigned or as signed-by-an-",d.dim)
p("unknown-key, and your admin privilege is the only gate.",d.dim)
p("Add one:  pkg trust add <name> <64-hex-key>",d.dim)else local Z=16
for ab,aa in ipairs(Y)do Z=math.max(Z,#aa.label)end;local _=" %-"..Z.."s %s"
p(string.format(_,"name","fingerprint"),d.title)for ab,aa in ipairs(Y)do
p(string.format(_,aa.label,aa.fingerprint),d.fg)end;p("",d.dim)
p("Compare a fingerprint with the publisher over a channel that is",d.dim)
p("NOT the disk it came on. A key that arrives with the package it",d.dim)p("signs proves nothing at all.",d.dim)end
p(string.format("Unsigned packages are currently %s.",o.trustRequired()and"REFUSED"or
"allowed (admin gate only)"),
o.trustRequired()and d.highlight or d.dim)
p(I..g[o.discoveredPolicy()].."  (pkg trust discovered)",d.dim)elseif X=="discovered"then local Y=(q[3]or""):lower()if Y==""then p(I..
g[o.discoveredPolicy()],d.fg)
p("Usage: pkg trust discovered tofu|trusted|off",d.dim)return end
if not g[Y]then
p("Usage: pkg trust discovered tofu|trusted|off",d.dim)p("  tofu     "..g.tofu,d.dim)
p("  trusted  "..g.trusted,d.dim)p("  off      "..g.off,d.dim)return end
local Z,_=o.trustDiscovered(Y,{session=u.sessionOf(a)})
if not Z then p(C..tostring(_),d.error)return end;p(I..g[Y],d.highlight)elseif X=="add"then
if not(q[3]and q[4])then
p("Usage: pkg trust add <name> <64-hex-public-key>",d.dim)
p("<name> is YOUR label for the publisher — it is how you will",d.dim)
p("refer to them locally, and has nothing to do with whatever",d.dim)p("name their disk claims.",d.dim)return end
local Y,Z=o.trustAdd(q[3],q[4],{session=u.sessionOf(a)})
if not Y then p(C..tostring(Z),d.error)return end;p("Trusted '"..q[3].."'.",d.highlight)
p("Packages signed by this key will now install without a fresh",d.dim)
p("judgement call. That is the point, and the cost.",d.dim)elseif X==E or X=="rm"then if not q[3]then
p("Usage: pkg trust remove <name>",d.dim)return end
local Y,Z=o.trustRemove(q[3],{session=u.sessionOf(a)})
if not Y then p(C..tostring(Z),d.error)return end
p("Removed '"..q[3].."'. Already-installed packages are",d.highlight)
p("unaffected — this changes what will be accepted from now on.",d.dim)elseif X=="require"then local Y=(q[3]or""):lower()
if
Y~="on"and Y~="off"then p("Usage: pkg trust require on|off",d.dim)
p("`on` refuses unsigned packages outright. Consider what is on",d.dim)
p("your Optional Utilities disks before turning it on.",d.dim)return end
local Z,_=o.trustRequire(Y=="on",{session=u.sessionOf(a)})
if not Z then p(C..tostring(_),d.error)return end
p("Unsigned packages are now ".. (Y=="on"and"REFUSED."or"allowed."),d.highlight)elseif X=="key"then
if not q[3]then
p("Usage: pkg trust key <publisher-label>",d.dim)
p("Prints the public key you sign as under that label, and asks",d.dim)
p("for the passphrase without echoing it. Publish the key; never",d.dim)
p("the passphrase. The label is part of the key: the same",d.dim)
p("passphrase under a different label is a different identity.",d.dim)return end
if q[4]then
p("Too many arguments. Only the publisher label goes here — the",d.error)
p("passphrase is asked for separately, and must never be typed",d.dim)
p("on the command line where it is echoed and recalled.",d.dim)return end;if not e then
p("This needs an interactive prompt for the passphrase.",d.error)return end
local Y=e("Signing passphrase: ",96,true)if not Y or Y==""then p("Aborted.",d.dim)return end
local Z,aa=o.signingKey(Y,q[3])if not Z then p(tostring(aa),d.error)return end
p(Z,d.highlight)local ab,_=pcall(require,y)if ab and _ then
p("fingerprint ".._.fingerprint(Z),d.dim)
p("signing as '"..tostring(_.normalizeLabel(q[3])).."'",d.dim)end else
p("Usage: pkg trust [list|add|remove|require|key] ...",d.dim)end elseif r=="verify-sig"or r=="checksig"then if not q[2]then
p("Usage: pkg verify-sig <directory>",d.dim)
p("Says who signed a package WITHOUT installing it.",d.dim)return end
local X,Y=o.checkSignature(i(q[2]))if not X then p(tostring(Y),d.error)return end
p("Package: "..tostring(
Y and Y.name or"?"),d.title)local _,Z=pcall(require,y)
if _ and Z then for ab,aa in ipairs(Z.describe(X))do
p(aa,
X.state=="trusted"and d.highlight or
(X.state=="invalid"and d.error or d.warning))end end elseif r=="sign"then
if not q[2]then
p("Usage: pkg sign <directory> --as <publisher-name>",d.dim)
p("Signs the package's manifest with a key derived from a",d.dim)
p("passphrase you will be asked for. The signature covers the",d.dim)
p("MANIFEST, which covers the file hashes, which cover the files —",d.dim)
p("so sign AFTER the hashes are final, not before.",d.dim)return end;local X;for ac=3,#q do if q[ac]=="--as"then X=q[ac+1]end end
if
not X or X==""then
p("Usage: pkg sign <directory> --as <publisher-name>",d.error)
p("--as is required: the label salts your signing key, so the same",d.dim)
p("passphrase under a different label is a different identity.",d.dim)
p("Use the same label every time — it is part of who you are.",d.dim)return end;if not e then
p("Signing needs an interactive prompt for the passphrase.",d.error)return end
local Y=e("Signing passphrase: ",96,true)
if not Y or Y==""then local ad,ac=pcall(require,y)
p(string.format("Aborted. A signing passphrase is required (%d+ characters).",
ad and ac and ac.KDF_MIN_PASS or 20),d.dim)
p("It IS the private key — the same passphrase always produces the",d.dim)
p("same key, on any machine, so make it long and keep it.",d.dim)return end
local Z,_=o.signPackage(i(q[2]),Y,{session=u.sessionOf(a),signer=X})if not Z then
p("Signing failed: "..tostring(_),d.error)return end
p("Signed. Wrote "..tostring(_),d.highlight)p("public key "..Z,d.fg)local ab,aa=pcall(require,y)if
ab and aa then
p("fingerprint "..aa.fingerprint(Z),d.dim)end elseif r=="repo"or r=="repos"then
local X=(q[2]or"list"):lower()
if X=="list"then local Y=o.repos()
if#Y==0 then
p("No remote repositories configured.",d.dim)
p("Add one:  pkg repo add <name> <https://host/path>",d.dim)
p("The URL is the directory holding the repo's programs.cfg.",d.dim)else local _=14
for ac,ab in ipairs(Y)do _=math.max(_,#ab.name)end;local aa=" %-".._.."s %s"
p(string.format(aa,"name","url"),d.title)
for ac,ab in ipairs(Y)do
p(string.format(aa,ab.name,ab.url),d.fg)if ab.description then
p(string.rep(" ",_+2)..ab.description,d.dim)end end;p("",d.dim)
p("This list is the allowlist: what these serve installs like a disk.",d.dim)end;local Z=o.knownRepos()
if#Z>0 then p("",d.dim)
p("Known (named by installed packages; not trusted):",d.title)
for aa,_ in ipairs(Z)do
p(string.format(" %2d %s",aa,_.url),d.fg)if#_.from>0 then
p("      from "..table.concat(_.from,", "),d.dim)end end
p("Read only for what configured repos lack (pkg trust",d.dim)
p("discovered). Forget:  pkg repo forget <number|url|all>",d.dim)end elseif X=="add"then
if not q[3]or not q[4]then
p("Usage: pkg repo add <name> <url> [description]",d.dim)
p("  url = the directory containing programs.cfg",d.dim)return end
local Y=#q>=5 and table.concat(q," ",5)or nil
local Z,_=o.addRepo(q[3],q[4],Y,{session=u.sessionOf(a)})
if Z then
p("Repo '"..q[3].."' added.",d.highlight)
p("It is now an accepted source of executable code for this",d.warning)
p("machine. 'pkg repo remove "..q[3].."' undoes that.",d.warning)else p(tostring(_),d.error)end elseif X==E or X=="rm"then if not q[3]then
p("Usage: pkg repo remove <name>",d.dim)return end
local Y,Z=o.removeRepo(q[3],{session=u.sessionOf(a)})
if Y then
p("Repo '"..q[3].."' removed.",d.highlight)else p(tostring(Z),d.error)end elseif X=="forget"then if not q[3]then
p("Usage: pkg repo forget <number|url|all>",d.dim)return end
local Z,Y=o.forgetRepo(q[3],{session=u.sessionOf(a)})
if Z then
p(("Forgot %d known repo(s)."):format(Y or 0),d.highlight)else p(tostring(Y),d.error)end else
p("Usage: pkg repo [list|add <name> <url>|remove <name>|forget <n|url|all>]",d.dim)end elseif r=="remote"then local X=_G._TOS and _G._TOS.internet
if X and
not X.available()then
p(X.status().reason or"internet is not available",d.warning)p("'internet' shows the details.",d.dim)return end;p("Contacting configured repositories...",d.dim)
local Y=o.searchRemote({refresh=
q[2]=="--refresh"})if#Y==0 then
p("Nothing available. Check 'pkg repo list'.",d.dim)return end
p(string.format(" %-22s %-10s %s","name",N,"repo"),d.title)
for aa,Z in ipairs(Y)do
p(string.format(" %-22s %-10s %s",(Z.name or"?"):sub(1,22),(Z.version or"-"):sub(1,10),tostring(Z.repo)),d.fg)if Z.description then
p("   "..tostring(Z.description):sub(1,60),d.dim)end end;p("",d.dim)
p("Install one with:  pkg fetch <name>",d.dim)elseif r=="fetch"then if
S({[x]=true,[w]=true,["--yes"]=true},"--yes/-y --allow-unverified --allow-unsigned")then return end
local Y,Z,_,aa=nil,false,false,false
for ad=2,#q do local ae=tostring(q[ad])if ae==x then Z=true elseif ae==w then _=true elseif
ae=="--yes"or ae=="-y"then aa=true elseif not Y then Y=ae end end
if not Y then
p("Usage: pkg fetch <name> [--yes] [--allow-unverified] [--allow-unsigned]",d.dim)
p("Downloads from a configured repo, then installs it.",d.dim)return end;p("Fetching '"..Y.."'...",d.dim)
local function ab(ad)if
not(k and e)then return nil end
local af="'"..
tostring(ad.name)..
"' is only in a repo this machine was not "..
"configured with:\n  "..

tostring(ad.repo)..
"\n"..
(
ad.by and(tostring(ad.by).." requires it.\n")or"")..

"\nIts signature is valid, but its key is not trusted here:\n  key "..
tostring(ad.fingerprint)..
"\n"..

(ad.signer and
('It calls its publisher "'..tostring(ad.signer)..
'" -- its own word, not proof.\n')or"")..
"\nCompare the fingerprint with the publisher somewhere that is NOT this repo. ".."Trusted, anything signed with this key installs from now on."
if not
k(af,"trust",{title="A new publisher key",style="warning",yes="Trust",no="Refuse"})then
p("Refused the key "..

tostring(ad.fingerprint).." for '"..tostring(ad.name).."'.",d.dim)return nil end;local ae=e("Name this publisher (Enter refuses): ",48)if ae and
ae~=""then
p("Trusted the key "..
tostring(ad.fingerprint).." as '"..ae.."' (from "..
tostring(ad.repo)..").",d.highlight)end;return ae end
local ac,X=o.installRemote(Y,{session=u.sessionOf(a),allowUnverified=Z,allowUnsigned=_,confirmKey=ab,upgradeShared=U(aa)})
if ac then
local ad=X and X.discovered and
(tostring(X.discovered)..", a repo nobody configured")or("repo '"..
tostring(X and X.repo).."'")
p(string.format("Installed '%s' from %s (%d files, %d bytes).",Y,ad,(X and X.files)or 0,
(X and X.bytes)or 0),d.highlight)local b=X and X.dependencies;if type(b)=="table"and#b>0 then
p(
"  ...and what it requires: "..table.concat(b,", "),d.highlight)end;P(X,"  ")
Q(X and X.behind)else p(tostring(X),d.error)
if
tostring(X):find("E-607",1,true)then p("",d.dim)
p("That repo ships no file hashes, so TOS cannot check what it",d.dim)
p("sent. Re-run with --allow-unverified if you trust it.",d.dim)end end elseif r=="outdated"or r=="updates"then local X,Y=o.outdated()
if#X==0 then
p("Everything is up to date, against what's mounted and the repos you added.",d.highlight)Q(Y)
p("Insert another disk and re-run to check against it too.",d.dim)return end
p(string.format(" %-20s %-10s %-10s %s","name","installed","available","from"),d.title)
for aa,Z in ipairs(X)do
p(string.format(" %-20s %-10s %-10s %s",Z.name:sub(1,20),tostring(Z.from):sub(1,10),tostring(Z.to):sub(1,10),
Z.remote and("repo "..tostring(Z.repo))or
tostring(Z.root or"?")),d.fg)end;Q(Y)p("",d.dim)
p("pkg upgrade <name>   or   pkg upgrade --all",d.dim)elseif r=="upgrade"then
if
S({["--all"]=true,["--yes"]=true,[B]=true,[z]=true,[A]=true,[x]=true,[w]=true},"--all --yes/-y --force --dry-run --allow-unverified --allow-unsigned")then return end;local ac,ad,ae,af=false,false,false,false;local ag,ah=false,false;local aa={}
for ak=2,#q do
local al=tostring(q[ak])
if al=="--all"then ac=true elseif al=="--yes"or al=="-y"then ad=true elseif al==B then ae=true elseif
al==z or al==A then af=true elseif al==x then ag=true elseif al==w then ah=true elseif al:sub(1,2)~="--"then aa[#aa+1]=al end end;local X={}
if ac then for al,ak in ipairs(o.outdated())do X[#X+1]=ak end elseif
#aa>0 then local ak={}
for am,al in ipairs(o.outdated())do ak[al.name]=al end;for am,al in ipairs(aa)do
X[#X+1]=ak[al]or{name=al,from="?",to="?"}end else
p("Usage: pkg upgrade <name>… | --all [--yes] [--force] [--dry-run]",d.dim)
p("                   [--allow-unverified] [--allow-unsigned]",d.dim)
p("       pkg outdated   shows what has a newer version available",d.dim)return end
if#X==0 then p("Nothing to upgrade.",d.highlight)return end
if af then
p(string.format("Would upgrade %d package(s):",#X),d.title)for al,ak in ipairs(X)do
p(string.format("  %-20s %s -> %s",ak.name,tostring(ak.from),tostring(ak.to)),d.fg)end;p(H,d.dim)return end
if ac and not ad then
local an=string.format("Upgrade %d package(s)?",#X)local am=
f and math.min(8,math.max(3,(a.H or 25)-10))or#X;local ak={}
for ao,ap in ipairs(X)do
if ao>am then ak[#
ak+1]="  and ".. (#X-am).." more"break end;ak[#ak+1]="  "..O(ap)end;local al
if f then
al=f(table.concat(ak,"\n"),{title=an,severity=v,yes="Upgrade",no="Cancel"})else
p(string.format("--all would upgrade %d package(s):",#X),d.warning)for aq,ap in ipairs(ak)do p(ap,d.fg)end;if not e then
p("Add --yes to proceed.",d.dim)return end
local ao=(e("Upgrade them? [y/N]: ",4)or""):lower()al=ao=="y"or ao=="yes"end
if not al then p("Nothing was changed.",d.dim)return end end;local Z,Y=0,0;local ab,ai,_={},0,{}
local function aj(ak)
local am=ak.remote and o.upgradeRemote or o.upgrade
local an,al=am(ak.name,{session=u.sessionOf(a),force=ae,allowUnverified=ag,allowUnsigned=ah})
if an then Z=Z+1
p(string.format("  %-20s %s -> %s",ak.name,tostring(al.from),tostring(al.to)),d.highlight)if al.dropped and#al.dropped>0 then
p(string.format("      %d file(s) no longer shipped, removed",#
al.dropped),d.dim)end
if
al.enabled==false then p("      (was disabled; left disabled)",d.dim)end;for ap,ao in ipairs(al.running or{})do _[#_+1]=ao end;for ap,ao in ipairs(
al.kept or{})do
p("      kept your "..
ao.path.. (
ao.new and"; this version's default is "..ao.new or""),d.fg)end;for ap,ao in ipairs(
al.settings or{})do
p("      no longer uses "..ao.path..
", which you had changed. It is now "..ao.now,d.fg)end elseif
tostring(al):find("refusing to upgrade",1,true)then ak.why=al;ab[#ab+1]=ak else Y=Y+1
p(string.format(G,ak.name,tostring(al)),d.error)end end
repeat ai,ab=Z,{}for al,ak in ipairs(X)do aj(ak)end;X=ab until Z==ai or#X==0;for al,ak in ipairs(X)do Y=Y+1
p(string.format(G,ak.name,tostring(ak.why)),d.error)end
p(string.format("%d upgraded, %d failed.",Z,Y),
Y>0 and d.warning or d.highlight)
if#_>0 then
p("Still running the old version, until you restart ".. (#_>1 and"them:"or"it:"),d.warning)
for al,ak in ipairs(_)do p("  service restart "..ak,d.fg)end end elseif r=="audit"then local X,Y=q[2],q[3]
if not X then
local ab=o.audited and o.audited()or{}if#ab==0 then p("No package is under audit.",d.fg)else
p("Under audit until reboot: "..
table.concat(ab,", "),d.warning)end
p("Usage: pkg audit <name> on|off   (root)   pkg audit <name>   (the report)",d.dim)return end
if Y=="on"or Y=="off"then
local ab,ac=o.audit(X,Y=="on",{session=u.sessionOf(a)})if not ab then p(tostring(ac),d.error)return end
if
Y=="on"then
p(X.." runs with every auditable capability until reboot.",d.warning)
p("Use it, then read what it needed: pkg audit "..X,d.dim)
p("Not seen this way: the peripheral capabilities and ipc.",d.dim)else
p(X.." runs with what it declared again.",d.highlight)end;return end
if Y then p("Usage: pkg audit <name> on|off",d.dim)return end;local _=o.auditReport and o.auditReport(X)if not _ then
p(X..
" is not under audit. Root: pkg audit "..X.." on",d.dim)return end;if#_==0 then
p(X.." has used nothing it did not declare, so far.",d.highlight)return end
p(string.format(" %-12s %-34s %s","needs","used","times"),d.title)local aa={}
for ac,ab in ipairs(_)do
p(string.format(" %-12s %-34s %d",ab.cap,ab.name:sub(1,34),ab.count),d.fg)aa[ab.cap]=true end;local Z={}for ab in pairs(aa)do Z[#Z+1]=ab end;table.sort(Z)
p(
"To grant them, the manifest would declare: "..table.concat(Z,", "),d.dim)elseif r=="info"then
if not q[2]then p("Usage: pkg info <name>",d.dim)return end;local X=o.info(q[2])if not X then
p("Not installed: "..q[2],d.error)return end
p(string.format(" name:        %s",X.name),d.title)
p(string.format(" version:     %s",X.version or"?"),d.fg)
p(string.format(" kind:        %s",X.kind or"?"),d.fg)local Y=o.outsideSandbox and o.outsideSandbox(X)if Y then
p(
" runs:        outside the sandbox: "..tostring(Y),d.warning)end
if X.lua or X.tos then
p(string.format(" needs:       %s%s%s",
X.lua and("Lua "..X.lua.."+")or"",
(X.lua and X.tos)and", "or"",X.tos and("TOS "..X.tos)or""),d.fg)end;if X.category then
p(string.format(" category:    %s",X.category),d.fg)end;if X.description then
p(string.format(" description: %s",X.description),d.fg)end;if X.author then
p(string.format(" author:      %s",X.author),d.fg)end
p(string.format(" status:      %s",o.isEnabled(X.name)and
"enabled"or"disabled"),
o.isEnabled(X.name)and d.highlight or d.dim)
if type(X.commands)=="table"then local Z={}
for _ in pairs(X.commands)do Z[#Z+1]=_ end;if#Z>0 then table.sort(Z)
p(" commands:    "..table.concat(Z,", "),d.fg)end end
if X.requires and#X.requires>0 then p(" requires:",d.fg)
for aa,Z in
ipairs(X.requires)do local _,ab;if type(Z)=="table"then _,ab=Z.name,Z.version else
_,ab=Z:match("^(%S+)%s*(.*)$")end
p(string.format("   %s %s",_,ab or""),d.dim)end end;if X.provides and#X.provides>0 then
p(" provides:    "..
table.concat(X.provides,", "),d.fg)end;if
X.recommends and#X.recommends>0 then
p(" recommends:  "..table.concat(X.recommends,", "),d.dim)end;if X.conflicts and
#X.conflicts>0 then
p(" conflicts:   "..table.concat(X.conflicts,", "),d.warning)end
if X.origin=="openos"then
p(" origin:      OpenOS/OPPM package (runs on the compat layer)",d.warning)if X.capsFromCompat then
p("              declared no capabilities — granted: "..
table.concat(X.capabilities or{},", "),d.warning)end end
do local Z=X._sigState or"unsigned"
if Z=="trusted"then
p(string.format(" signature:   signed by trusted publisher '%s'",tostring(X._sigLabel)),d.highlight)elseif Z=="unknown"then
p(" signature:   valid, but the key was not trusted at install time",d.warning)else p(" signature:   none (unsigned)",d.dim)end
if X._sigKey then local aa,_=pcall(require,y)
local ab=(aa and _ and _.fingerprint)and
_.fingerprint(X._sigKey)or X._sigKey:sub(1,16)p("              key "..ab,d.dim)end
p(string.format(" integrity:   %s",
X._unverified and"NOT verified (installed with --allow-unverified)"or"all files matched their declared hashes"),
X._unverified and d.warning or d.dim)end elseif r==v or r=="install-dir"or r=="from-floppy"or
r=="fromfloppy"then
if
S({[x]=true,[w]=true,[B]=true,["--all"]=true,["--yes"]=true,[z]=true,[A]=true,["--key"]="value",["--prompts"]=true,["--classic"]=true},
"--all --yes/-y --dry-run --force --allow-unverified --allow-unsigned ".."--key <key> --prompts")then return end;local Z,ag,ad,ab=false,false,false,false;local _,Y=false,false;local ac={}
for ak=2,#q do
local al=tostring(q[ak])
if al==x then Z=true elseif al==w then _=true elseif al==B then Y=true elseif al=="--all"then ag=true elseif al=="--yes"or al=="-y"then
ad=true elseif al==z or al==A then ab=true elseif al=="--key"then elseif q[ak-1]=="--key"then elseif al:sub(1,2)~="--"then ac[#ac+
1]=al end end;local aa=ac[1]local function ah(ak)return
type(ak)==L and ak:find("/",1,true)~=nil end;local X
if ag then X="all"elseif r==
"install-dir"then X="dir"elseif r=="from-floppy"or r=="fromfloppy"then X=K elseif not aa then X=K elseif
#ac>1 then X="many"elseif ah(aa)then X="dir"else X="name"end
local function ai(al,ak)if ad or not(f or e)then return nil end
for am=2,#ak do local an
if f then
an=f("Two copies of '"..

tostring(al)..
"' tie: the same "..
"trust, version and size, but different contents.\n\nKept:\n  "..tostring(ak[1])..
"\nOther:\n  "..
tostring(ak[am]).."\n\nInstall the other copy instead?",{title="Which copy?",severity=v,yes="Use other",no="Keep"})else
local ao=
e("Use "..tostring(ak[am])..
" for "..tostring(al).." instead of "..
tostring(ak[1]).."? [y/N]: ",4)or""
an=ao:lower()=="y"or ao:lower()=="yes"end;if an then return ak[am]end end;return ak[1]end
local function ae(al,ak,am)local an={}for ao in pairs(al or{})do an[#an+1]=ao end
table.sort(an)
for ap,ao in ipairs(an)do local aq=al[ao]
p(ak.."tie: "..
ao.." from "..
tostring(aq.chosen).. (
aq.asked and" (your choice)"or" (the earliest)"),d.dim)for ap,ar in ipairs(aq.over or{})do
p(ak.."     over "..tostring(ar),d.dim)end end;if am and#an>0 then
p(ak.."(a real install asks which copy to use; --yes keeps the earliest)",d.dim)end end;local aj=U(ad)
local function af(ak)
if#ak==0 then p("Nothing to install.",d.dim)return end
if ab then
p(string.format("Would install %d package(s):",#ak),d.title)local ao=0
for aq,ap in ipairs(ak)do local ar,as
if o.planByName then ar,as=o.planByName(ap)end
if not ar then p("  "..ap,d.fg)if as then ao=ao+1
p("    would fail: "..tostring(as),d.error)end else p("  "..ap,d.fg)local at={}
local au=ar.upgrades or{}for aq,av in ipairs(ar.order or{})do
at[#at+1]=
(o.info and o.info(av)and not au[av])and(av.." (installed)")or av end
if#at>1 then p("    order: "..
table.concat(at,", "),d.dim)end
for aq,av in ipairs(ar.order or{})do if au[av]then
p("    upgrades "..O(au[av],av),d.warning)end end;ae(ar.ties,"    ",true)for aq,av in ipairs(ar.contradictions or{})do
p(
"    ! "..tostring(av.text),d.warning)end
if#
(ar.contradictions or{})>0 then
if Y then
p("    --force: would install past "..
#ar.contradictions.." contradiction(s)",d.warning)else ao=ao+1
p("    would be refused (--force overrides)",d.error)end end end end;if ao>0 then
p(string.format("%d of %d would not install as things stand.",ao,#ak),d.warning)end;p(H,d.dim)return end;local an,al,am=0,0,0
for ap,ao in ipairs(ak)do
local as={session=u.sessionOf(a),allowUnverified=Z,allowUnsigned=_,force=Y,chooseCopy=ai,upgradeShared=aj}local ar,aq
if ah(ao)then local at=s()ar,aq=o.install(i(ao),as)
if ar then
aq={installed={},skipped={}}for au in pairs(s())do if not at[au]then
aq.installed[#aq.installed+1]=au end end end else ar,aq=o.installByName(ao,as)end
if ar and#aq.installed==0 then am=am+1
p(string.format("  %-20s already installed",ao),d.dim)elseif ar then an=an+1
p(string.format("  %-20s installed%s",ao,
(#aq.skipped>0)and(" (deps present: "..
table.concat(aq.skipped,", ")..")")or""),d.highlight)ae(aq.ties,"    ")P(aq,"    ")t(aq.installed)
R(aq.installed)else al=al+1
p(string.format(G,ao,tostring(aq)),d.error)end end
p(string.format("%d installed, %s%d failed.",an,
am>0 and(am.." already here, ")or"",al),
al>0 and d.warning or d.highlight)end
if ab and(X=="name"or X=="dir")then af({aa})return elseif
ab and X==K then local ak={}for am,al in ipairs(o.listAllAvailable()or{})do
if not(o.info and
o.info(al.name))then ak[#ak+1]=al.name end end
table.sort(ak)
if#ak==0 then p("Nothing to install.",d.dim)return end
p(string.format("Would offer %d package(s) to choose from:",#ak),d.title)for am,al in ipairs(ak)do p("  "..al,d.fg)end;p(H,d.dim)return end
if X=="all"then
if not(ad or ab)then
p("--all installs EVERY package on every inserted disk and repo.",d.warning)
p("Add --yes to confirm, or --dry-run to see the list first.",d.dim)return end;local ak={}for am,al in ipairs(o.listAllAvailable()or{})do
if not(o.info and
o.info(al.name))then ak[#ak+1]=al.name end end
table.sort(ak)af(ak)return elseif X=="many"then af(ac)return end
if X=="name"then local al;for an=3,#q do
if q[an]=="--key"and q[an+1]then al=q[an+1]end end
local am,ak=o.installByName(aa,{licenseKey=al,session=u.sessionOf(a),allowUnverified=Z,allowUnsigned=_,force=Y,chooseCopy=ai,upgradeShared=aj})
if am then if#ak.installed==0 then
p("Already installed: "..table.concat(ak.skipped,", "),d.dim)return end
p(string.format("Installed: %s",table.concat(ak.installed,", ")),d.highlight)ae(ak.ties,"  ")P(ak,"  ")t(ak.installed)
R(ak.installed)if#ak.skipped>0 then
p(string.format("Skipped (already present): %s",table.concat(ak.skipped,", ")),d.dim)end else
p("Install failed: "..tostring(ak),d.error)j(ak,p,"Installing packages")end elseif X=="dir"then
if not aa then p("Usage: pkg install <dir>",d.dim)return end;local al=s()
local am,ak=o.install(i(aa),{session=u.sessionOf(a),allowUnverified=Z,allowUnsigned=_,force=Y})
if am then local an={}
for ao in pairs(s())do if not al[ao]then an[#an+1]=ao end end;table.sort(an)
ak=tostring(ak):gsub(" %(unmet requires:.*","")
p("Installed: ".. (
#an>0 and(table.concat(an,", ").." (")or"")..ak..
(#an>0 and")"or""),d.highlight)
for ap,ao in ipairs(an)do local as,ar=o.checkRequires(ao)local aq={install={},upgrade={}}
for ap,at in
ipairs(ar)do
local au=at:find("(have ",1,true)and aq.upgrade or aq.install;au[#au+1]=at:match("^%S+")end;if not as then
p("  "..ao..
" needs "..table.concat(ar,", ")..". To get it:",d.warning)end
for ap,at in ipairs({v,"upgrade"})do if
aq[at][1]then
p("    pkg "..at.." "..table.concat(aq[at]," "),d.warning)end end end;t(an)R(an)else
p("Install failed: "..tostring(ak),d.error)j(ak,p,"Installing packages")end else local al=false;for ao=2,#q do
if q[ao]=="--prompts"or q[ao]=="--classic"then al=true end end;local am=false
if not al and o.runInstaller then
local ap,ao=o.runInstaller({session=u.sessionOf(a),allowUnverified=Z,allowUnsigned=_,force=Y,report=true,describeUpgrades=T})
if ap then am=true
if a.D and a.D.invalidate then pcall(a.D.invalidate)end;if b.drawAll then pcall(b.drawAll)end;for ar,aq in ipairs(
type(ao)=="table"and ao.failed or{})do
p("  "..aq.name..": "..aq.why,d.error)end elseif ao then
p("Menu installer unavailable ("..
tostring(ao)..") — using prompts.",d.dim)end end;if am then return end
local an,ak=o.installFromFloppy({session=u.sessionOf(a),allowUnverified=Z,allowUnsigned=_,force=Y,confirm=function(ar,aq,ap,ao)
if f then
local av={title="Install from media",severity=v,yes="Install",no="Skip",progress=
(ap and ao and ao>1)and{index=ap,total=ao}or nil}if ap and ao and ap<ao then av.redraw=false end;return
f("Install  "..ar.."?".."\n\n".."From:"..
"\n  "..aq,av)end;if not e then return false end
local at=aq:match("^(/mnt/[^/]+)")or aq;local au=
(ap and ao and ao>1)and string.format(" (%d/%d)",ap,ao)or""local as=
e("Install "..ar..
" from "..at..au.."? [y/N]: ",4)or""return
as:lower()=="y"or as:lower()=="yes"end})
if an then if#ak.installed>0 then
p(string.format("Installed from media: %s",table.concat(ak.installed,", ")),d.highlight)end;if
#ak.skipped>0 then
p(string.format("Skipped: %s",table.concat(ak.skipped,", ")),d.dim)end;if#ak.installed==0 and
#ak.skipped==0 then
p("No packages found on mounted media. Insert a package disk and retry.",d.dim)end else p("Media scan failed: "..
tostring(ak),d.error)end end elseif r=="license-hash"then if not q[2]or not q[3]then
p("Usage: pkg license-hash <package-name> <license-key>",d.dim)return end
local X,Y=o.computeLicenseHash(q[2],q[3])if X then p(X,d.fg)else
p("Error: "..tostring(Y),d.error)end elseif r==M or r==E then if not q[2]then
p("Usage: pkg uninstall <name>",d.dim)return end
local Y,X=o.uninstall(q[2],{session=u.sessionOf(a)})
if Y then p("Uninstalled: "..q[2],d.highlight)else p("Uninstall failed: "..
tostring(X),d.error)return end;for aa,Z in
ipairs(type(X)=="table"and X.running or{})do
p("Its service "..Z.." would not stop, and runs until the next reboot.",d.warning)end;for aa,Z in ipairs(
type(X)=="table"and X.settings or{})do
p(
"You had changed "..Z.path..". It is now "..Z.now..".",d.fg)end elseif
r=="make-disk"or r=="export-disk"then
if not q[2]then
p("Usage: pkg make-disk <mount> [name ...]",d.dim)
p("  Builds an Optional Utilities disk from your INSTALLED add-ons so",d.dim)
p("  you can install them on another TOS machine without a dev box.",d.dim)
p("  Name args limit the export; omit to include every add-on.",d.dim)p("  e.g. pkg make-disk /mnt/floppy",d.dim)return end;if not o.exportDisk then
p("This TOS build has no make-disk support.",d.error)return end;local Y=nil;if q[3]then Y={}for _=3,#q do
Y[#Y+1]=q[_]end end
local Z,X=o.exportDisk(q[2],{only=Y,session=u.sessionOf(a)})
if Z then
p(string.format("Built add-on disk on %s: %d package(s), %d file(s)",X.target,#X.packages,X.files),d.highlight)if#X.packages>0 then
p("  "..table.concat(X.packages,", "),d.fg)end;if#X.problems>0 then
p("  Warnings:",d.warning)
for ab,aa in ipairs(X.problems)do p("   ! "..aa,d.warning)end end
p("On the target machine, insert the disk and run 'pkg install'.",d.dim)else
p("make-disk failed: "..tostring(X),d.error)end elseif r==D or r=="expand"then
if not q[2]then
p("Usage: pkg "..r.." <name>"..
(r==D and" | pkg compact --all"or""),d.dim)local h=package.loaded["kernel.pkgfs"]if
h and#h.list()>0 then
p("Compact now: "..table.concat(h.list(),", "),d.dim)end;return end;local X={q[2]}if r==D and q[2]=="--all"then X={}for aa,Z in ipairs(o.list()or{})do
X[#X+1]=Z.name end end
local Y=0
for aa,Z in ipairs(X)do local ac=r==D and o.compact or o.expand
local ab,_=ac(Z,{session=u.sessionOf(a)})
if ab and r=="expand"then p("Expanded: "..Z,d.highlight)elseif ab then local ad=
_.before-_.after;Y=Y+ad
p(string.format("Compact: %s, %d files, %.1f KB -> %.1f KB%s",Z,_.files,_.before/
1024,_.after/1024,_.packed and"  (needs this data card to read)"or""),d.highlight)else
p(Z..": "..tostring(_),#X>1 and d.dim or d.error)end end;if#X>1 then
p(string.format("Saved %.1f KB.",Y/1024),d.highlight)end elseif r==J or r=="disable"then
if not q[2]then p("Usage: pkg "..r..
" <name>",d.dim)return end;local Y=(r==J)
local aa,ab=o.setEnabled(q[2],Y,{session=u.sessionOf(a)})
if aa then
p((Y and"Enabled: "or"Disabled: ")..q[2],d.highlight)else p("Failed: "..tostring(ab),d.error)return end
local Z=o.serviceStems and o.serviceStems(q[2])or{}local _,X=true,nil
if#Z>0 then _,X=u.requireRoomy(a,"kernel.rc","pkg")end;if#Z>0 and not _ then
p(u.loadFailure("service",X),d.error)return end
for ad,ac in ipairs(Z)do
if Y then local ae;for ad,af in ipairs(X.list())do if
af.name==ac then ae=af.running end end;if not ae then
p(
"Its service "..ac.." is off: `service start "..ac.."` runs it.",d.dim)end else local af,ae=X.stop(ac)
local ag,ah=X.setBootEnabled(ac,false)
if af then p("Stopped service "..ac..".",d.dim)elseif
tostring(ae)~="Not running"and
tostring(ae):sub(1,15)~="Unknown service"then
p("Service "..ac..
" is still running: "..tostring(ae),d.warning)end;if not ag then
p("Service "..ac..": "..tostring(ah),d.warning)end end end elseif r=="commands"then local Y=o.commands()local X={}
for Z in pairs(Y)do X[#X+1]=Z end;if#X==0 then
p("No commands provided by installed packages.",d.dim)return end;table.sort(X)
p("Commands provided by packages:",d.title)for aa,Z in ipairs(X)do p("  "..Z,d.fg)end else
p("Usage: pkg [list | search | info <name> | install [name|dir] | uninstall <name>",d.dim)
p("           | enable <name> | disable <name> | commands | make-disk <mnt>]",d.dim)
p("  install: a name installs by name; a path installs that dir; no arg",d.dim)
p("           scans mounted media. Shortcuts: 'install <name>', 'uninstall <name>'.",d.dim)
p("  signing: trust [list|add|remove|require|key] · verify-sig <dir> · sign <dir>",d.dim)end end
do local o=c.pkg
c.pkg=function(p,q)local s=table.pack(pcall(o,p,q))
local h=package.loaded["kernel.pkg"]if type(h)=="table"and type(h.release)=="function"then
pcall(h.release)end
if not s[1]then error(s[2],0)end;return table.unpack(s,2,s.n)end end
c.install=function(p,q)local o={v}for r=1,# (p or{})do o[#o+1]=p[r]end
return c.pkg(o,q)end
c.uninstall=function(p,q)local o={M}for r=1,# (p or{})do o[#o+1]=p[r]end
return c.pkg(o,q)end end