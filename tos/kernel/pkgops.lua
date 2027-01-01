
local P,Q,D,B,J,R,S,T,E,F,K,G,U,V,W,H,L,I,M,C,A,X,Y,Z,N,O="  [E-611 ERR_PKG_WRONG_PUBLISHER]","  [E-613 ERR_PKG_CONFLICT]",".disabled","/etc/rc.d/","^(.*)/[^/]+$","cluster-manager","command","conflicts: ","function","kernel.crypto","kernel.pkgfs","kernel.pkgsign","kernel.rc","no manifest in ","no signature","not installed: ","number","package.lua","refusing to install '","refusing to upgrade '","string","the installed ","tos-core","trusted","unknown","unsigned"
return
function(a,b)local u,f,s=b.PKG_ROOT,b.adminGate,b.findProvider;local ac,o=b.users,b.targetKey
local aG,v=b.validRepoHint,b.validateManifest;local c,d,k,e=b.fs,b.log,b.serialize,b.installed;local h
local function ad(aT)local aU={}if type(aT)~="table"then
return aU end
for aW,aV in pairs(aT)do
if type(aW)==A and aW~=""then local aX=nil
if
type(aV)==A and aV~=""and aV:sub(1,1)~="/"then aX=aV end;aU[#aU+1]={name=aW,version=aX,optional=false}end end;return aU end;local aH="/usr"
local function aI(aT)if type(aT)~=A or aT==""then return nil end
if
aT:sub(1,2)=="//"then return"/"..aT:gsub("^/+","")end;return aH.."/"..aT:gsub("^/+","")end;local function al(aT)return
(tostring(aT):gsub("/+$",""):match("([^/]+)$"))end
local function aJ(aU,aT,aV)
if type(aT)~=
"table"then return nil,"programs.cfg entry is not a table"end
local aW={name=aU,version=aT.version or"0.0.0",kind=aT.kind or S,files={},fileMap={},requires=ad(aT.dependencies),commands=aT.commands,capabilities=aT.capabilities,description=
aT.description or aT.note,author=aT.author or aT.authors,hashes=aT.hashes,_srcBase=aV}
if type(aT.files)~="table"then return nil,"programs.cfg entry '"..
tostring(aU).."' has no files table"end;local aX={}
for aY,aZ in pairs(aT.files)do
if type(aY)==A and type(aZ)==A then
if
aY:sub(1,1)==":"then aX[#aX+1]=aY:sub(2)else local ba=aI(aZ)local a_=al(aY)if
ba and a_ and a_~=""then local bb=(ba:gsub("/+$","")).."/"..a_;aW.files[
#aW.files+1]=bb
aW.fileMap[bb]=aY:gsub("^/+","")end end end end
if#aX>0 then
return nil,
"package '"..tostring(aU)..
"' uses OPPM directory-copy entries ("..table.concat(aX,", ")..
"); TOS installs a declared file list — list the files individually"end
if#aW.files==0 then return nil,"programs.cfg entry '"..
tostring(aU).."' lists no installable files"end;return aW end;local ae=64*1024;local aK=64*1024
local function w(aT)local aU=c.size and c.size(aT)
if
type(aU)==L and aU>ae then return nil,
"manifest too large ("..aU.." bytes; at most "..ae..")"end;local aV,aW=c.readFile(aT)if type(aV)~=A then return nil,aW end
local aX,aY=k.decode(aV,{maxBytes=ae,maxCost=aK,maxKeys=1024})return aX,aY,aV end
local function aL(aT)local aV=al(aT)if not aV then return nil end
local aW=aT:gsub("/+$",""):match(J)local aU={}if aW and aW~=""then
aU[#aU+1]={path=c.join(aW,"programs.cfg"),root=aW}end
aU[#aU+1]={path=c.join(aT,"programs.cfg"),root=aT}
for aY,aX in ipairs(aU)do
if c.exists(aX.path)then local aZ,ba,bb=w(aX.path)
if type(aZ)~="table"then return nil,
"programs.cfg parse error: "..tostring(ba)end;local a_=aZ[aV]
if type(a_)~="table"then local bc,bd=nil,0
for be,bf in pairs(aZ)do if type(be)==A and
type(bf)=="table"then bc,bd=be,bd+1 end end;if bd==1 and aX.root==aT then aV,a_=bc,aZ[bc]end end
if type(a_)=="table"then local bc,bd=aJ(aV,a_,aX.root)
if not bc then return nil,bd end;return bc,nil,aX.path,bb end end end;return nil end
local function g(aT)
local function aV(bb,bc,bd,be)if type(bb)=="table"then bb._srcBase=nil
bb._sigState,bb._sigKey,bb._sigLabel=nil,nil,nil;bb._configNew=nil end;return bb,bc,
bd,be end;local aW=c.join(aT,I)if c.exists(aW)then local bb,bc,bd=w(aW)if bb then
return aV(bb,"native",aW,bd)end
return nil,"package.lua parse error: "..tostring(bc)end
local aX=c.join(aT,"package.oppm.lua")
if c.exists(aX)then local bd,be,bf=w(aX)if not bd then return nil,
"package.oppm.lua parse error: "..tostring(be)end
local bg,bb=next(bd)if not bb or type(bb)~="table"then
return nil,"OPPM manifest has no top-level package entry"end
local bc={name=bg,version=bb.version or"0.0.0",kind=bb.kind or S,files={},requires={},commands=bb.commands,capabilities=bb.capabilities,description=bb.description,author=bb.author,critical=bb.critical,hashes=bb.hashes}
if type(bb.files)=="table"then
for bi,bh in pairs(bb.files)do
if
type(bi)==L and type(bh)==A then bc.files[#bc.files+1]=bh elseif
type(bi)==A and type(bh)==A then bc.files[#bc.files+1]=bh end end end;bc.requires=ad(bb.dependencies)return aV(bc,"oppm",aX,bf)end;local aU=aT:match("([^/]+)/?$")
if aU then
local bb=c.join(aT,aU..".cfg")
if c.exists(bb)then local bd,bg,bh=w(bb)if not bd then return nil,
aU..".cfg parse error: "..tostring(bg)end;local bc,bf=bd,aU
if bd[aU]and
type(bd[aU])=="table"then bc=bd[aU]elseif not bd.files then local bj,bi=next(bd)if
type(bi)=="table"then bf,bc=bj,bi end end
if type(bc)~="table"then return nil,aU..".cfg has no package table"end
local be={name=bc.name or bf,version=bc.version or"0.0.0",kind=bc.kind or S,files={},requires={},commands=bc.commands,capabilities=bc.capabilities,description=bc.description,author=bc.author,hashes=bc.hashes}
if type(bc.files)=="table"then for bi,bj in pairs(bc.files)do
if type(bj)==A then
be.files[#be.files+1]=bj elseif type(bi)==A then be.files[#be.files+1]=bi end end end;be.requires=ad(bc.dependencies)return aV(be,"oppm",bb,bh)end end;local aY,aZ,a_,ba=aL(aT)if aY then return aY,"oppm",a_,ba end
if aZ then return nil,aZ end;return nil,
"no package.lua, package.oppm.lua, <name>.cfg or programs.cfg entry for "..aT end;local aM={"compat.io","fs.read","fs.write","component"}
function a.foreignDefaultCaps()
local aT={}for aU,aV in ipairs(aM)do aT[aU]=aV end;return aT end
function a.findConflicts(aT,aU)local aV={}if type(aT)~="table"then return aV end
for aY,aX in
ipairs(aT.conflicts or{})do if aX~=aU and e[aX]then
aV[#aV+1]={kind="declared",other=aX,detail=tostring(aT.name)..
" declares a conflict with "..aX}end end
for aX,aY in pairs(e)do
if aX~=aT.name and aX~=aU then
for a_,aZ in ipairs(aY.conflicts or{})do if
aZ==aT.name then
aV[#aV+1]={kind="declared",other=aX,detail=aX.." declares a conflict with "..tostring(aT.name)}end end end end;local aW={}
for aX,aY in pairs(e)do if aX~=aT.name and aX~=aU then for a_,aZ in ipairs(aY.files or{})do
aW[o(aZ)]=aX end end end
for aY,aX in ipairs(aT.files or{})do local aZ=aW[o(aX)]if aZ then
aV[#aV+1]={kind="file",other=aZ,detail=aX,path=aX}end end;return aV end;local am="/tos/system_manifest.lua"
local aN={kernel=true,shell=true,compat=true,peripheral=true,system_manifest=true}
local an={mail={mail=true},mailapp={mail=true},mailui={mail=true},intercom={intercom=true},intercomapp={intercom=true},helper={helper=true},helperapp={helper=true},blockfs={blockfs=true},mouse={mouse=true},[R]={[R]=true},cluster={[R]=true,["cluster-master"]=true,["cluster-storage"]=true},["rbmk-cmd"]={["rbmk-control"]=true}}local aO={"/usr/lib/","/usr/modules/"}
local function ao(aT)local aU=o(aT)for aW,aV in ipairs(aO)do
if
aU:sub(1,#aV)==aV then return
((aU:sub(#aV+1):match("^([^/]+)")or""):gsub("%.lua$",""))end end end;local ap="/usr/lib/selftest/"
function a.outsideSandbox(aT)
if type(aT)~="table"then return nil end
if aT.kind=="service"then return"a service, whose code runs as root at boot"end
for aV,aU in
ipairs(type(aT.files)=="table"and aT.files or{})do if o(aU):sub(1,#ap)==ap then
return"a boot self-test check, which runs inside the kernel when the battery is armed"end;local aW=ao(aU)
if aW and
an[aW]then return
"the '"..aW.."' library, which the shell runs with full system authority"end end;return nil end;local aP=3
local function af(aU,aT)local aW=a.outsideSandbox(aU)
if not aW or not ac then return true end
local aV=(type(aT)=="table"and aT.session)or nil
if not aV and ac.currentSession then aV=ac.currentSession()end;if aV and aV.isKernel then return true end;if
aV and type(aV.tier)==L and aV.tier>=aP then return true end
return false,
"only root may install "..aW.." (outside the package sandbox)"end;a._serviceInstallGate=af
local function aq(aT,aU)
local aW=type(aT.hashes)=="table"and aT.hashes[aU]local aY,aV=pcall(require,F)
if
type(aW)~=A or not aY or type(aV)~="table"or not aV.hash then return false end;local aX=c.readFile(aU)
return aX~=nil and aV.hash(aX)==aW end;local function x(aT)return
type(aT)==A and aT:match("^/etc/[^/]+%.cfg$")~=nil end
local function y(aU,aT)return x(aT)and
c.exists(aT)and not aq(aU,aT)end
local function ar(aT)if not c.exists(aT)then return aT end;for aU=2,99 do if not c.exists(aT..aU)then return
aT..aU end end;return nil end
local function as(aT)local aU=ar(aT..".old")if aU then local aV,aW=pcall(c.rename,aT,aU)if aV and aW then
return aU end end;return aT end
local function aQ(aT,aU)local aW=aT..".pkg-tmp"local aV,aX=c.writeFile(aW,aU)
if
aV and c.exists(aT)then pcall(c.remove,aT)if c.exists(aT)then
aV,aX=false,"the file there could not be replaced"end end;if aV then aV,aX=c.rename(aW,aT)end
if not aV then pcall(c.remove,aW)end;return aV,aX end
local function ag(aT,aU)if type(aT)~="table"or type(aT.files)~="table"then
return nil end;local aW={}
local aX=k and k.loadFile(c,am)
if type(aX)=="table"then
for aZ,aY in ipairs(aX)do if
type(aY)=="table"and type(aY.path)==A then aW[o(aY.path)]=true end end elseif d then
d.warn("pkg","cannot read "..am.."; system files are not protected from packages")end;local aV={}for aZ,aY in pairs(e)do
for aZ,a_ in ipairs(aY.files or{})do aV[o(a_)]=true end end;for aZ,aY in ipairs(aU or{})do
aV[o(aY)]=true end
for aZ,aY in ipairs(aT.files)do local ba=o(aY)if aW[ba]then return tostring(aY)..
" is a TOS system file"end
local a_=ao(aY)
if a_ then if aN[a_]then
return tostring(aY)..
" would be loaded by the kernel as its own '"..a_.."' module"end;local bb=an[a_]
if bb and
not bb[aT.name]then local bc={}for bd in pairs(bb)do bc[#bc+1]=bd end
table.sort(bc)
return tostring(aY)..
" is the '"..a_..
"' library, which the shell ".."runs with full system authority; only "..table.concat(bc," / ")..
" may provide it"end end
if
ba:sub(1,5)=="/etc/"and not aV[ba]and c.exists(aY)and not aq(aT,aY)then return tostring(aY)..
" already exists and no installed package owns it"end end;return nil end;a._protectedTargetRefusal=ag
local function q(aT)if
type(aT)~="table"or type(aT.key)~=A then return nil end;if aT.state~=Z and aT.state~=N then
return nil end;return aT.key:lower()end
local function i(aT,aU)if type(aT)~=A then return W end;local aW,aV=pcall(require,G)local aX=(aW and aV and
aV.fingerprint)and aV.fingerprint(aT)or
aT:sub(1,16)if
aW and aV and aV.labelForKey and not aU then
aU=aV.labelForKey(aT)end;return
(aU and("'"..aU.."'")or
"an untrusted key").." ("..aX..")"end
local function m(aT)
if type(aT)=="table"then
local aU=(type(aT.key)==A and#aT.key==64 and not
aT.key:find("[^%x]"))and
aT.key:lower()or nil
return aT.name,aT.version,aT.optional and true or false,aU elseif type(aT)==A then local aU,aV=aT:match("^(%S+)%s+(.+)$")if aU then
return aU,aV,false,nil end;return aT,nil,false,nil end;return nil end
local function p(aT)if type(aT)~=A then return nil end;local aX,aU=pcall(require,G)
if not aX or
type(aU)~="table"or not aU.readSig or
not aU.sigPathFor then return nil end
if aU.init then aU.init({fs=c,serialize=k,log=d})end;local aV=aU.sigPathFor(aT)
local aW=aV and aU.readSig(aV)or nil;return aW and aW.key or nil end;local function l(aT)
return type(aT)=="table"and type(aT._sigKey)==A and
aT._sigKey:lower()or nil end
local function z(aV,aX,aT,aU,aW)local aZ={}local aY,a_,bb,ba=m(aX)if
not aY or type(aT)~="table"then return aZ end
if
a_ and not a.satisfiesConstraint(
aT.version or"0.0.0",a_)then
aZ[#aZ+1]={kind="version",name=aY,id="version|"..aY.."|"..a_,text=string.format("%s requires '%s' %s, and %s is %s",aV,aY,a_,aW,tostring(aT.version))}end
if ba and aU~=ba then
aZ[#aZ+1]={kind="publisher",name=aY,id="publisher|"..aY.."|"..ba,text=string.format("%s requires '%s' signed by %s, and %s has %s",aV,aY,i(ba),aW,
aU and i(aU)or W)}end;return aZ end
local function ah(aT,aU)
for aW,aV in
ipairs(type(aT.provides)=="table"and aT.provides or{})do if aV==aU then return true end end;return false end
local function ai(aT,aV,aU)local aW,aX={},{}local aY={[aT.name]=true}local aZ=e[aT.name]
local function a_(ba)
if aY[ba]or not aZ or not
ah(aZ,ba)or e[ba]then return false end
for bb,bc in pairs(e)do if
bb~=aT.name and ah(aU and aU[bb]or bc,ba)then return false end end;return true end
for bb,ba in
ipairs(type(aT.provides)=="table"and aT.provides or{})do if not e[ba]then aY[ba]=true end end;for ba in pairs(e)do aX[#aX+1]=ba end;table.sort(aX)
for bb,ba in ipairs(aX)do local bc=
aU and aU[ba]or e[ba]
if ba~=aT.name and
type(bc.requires)=="table"then
for bb,bd in ipairs(bc.requires)do local be,bb,bf=m(bd)
if
be and not bf and a_(be)then
aW[#aW+1]={kind="breaks",name=be,id="breaks|"..ba.."|missing|"..be,text=string.format("the installed %s requires '%s', which %s %s does not provide",ba,be,aT.name,tostring(aT.version))}end
if be and aY[be]then for bb,bg in
ipairs(z(X..ba,bd,aT,aV,"the "..tostring(aT.name).." being put in"))do bg.kind,bg.id="breaks","breaks|"..ba.."|"..bg.id
aW[#aW+1]=bg end end end end end;return aW end
local function at(aT,aU)local aW,aV=e[aT],nil;local aX=l(aW)
for aZ,aY in ipairs(aU)do local a_=c.join(aY,aT)
if
c.isDirectory(a_)then local ba,aZ,bb=g(a_)
if ba and ba.name==aT then local bc=ba.version or"0.0.0"
local bd=

a.compareVersion(bc,
aW.version or"0.0.0")<=0 and 0 or(not aX or p(bb)==aX)and 2 or 1;if not aV or bd>aV.rank or bd==aV.rank and
a.compareVersion(bc,aV.version)>0 then
aV={dir=a_,root=aY,version=bc,rank=bd}end end end end;return aV end
function a.outdated(aT)aT=aT or{}local aU,aX={},{}
local function aY(a_,ba)local bb=e[a_.name]if not
(bb and a_.version and bb.version)then return end;if
a.compareVersion(a_.version,bb.version)<=0 then return end
local bc=aX[a_.name]if
bc and a.compareVersion(a_.version,aU[bc].to)<=0 then return end
ba.name,ba.from,ba.to=a_.name,bb.version,a_.version
if bc then aU[bc]=ba else aU[#aU+1]=ba;aX[a_.name]=#aU end end;local aZ=a.repoRoots()
for a_ in pairs(e)do local ba=at(a_,aZ)if ba then
aY({name=a_,version=ba.version},{dir=ba.dir,root=ba.root})end end;local aV=aT.remote~=false and h()or nil;local aW={}
if aV and
aV.online and aV.online()then
for ba,a_ in
ipairs(a.listRemoteAvailable()or{})do aY(a_,{repo=a_.repo,remote=true})end;for a_ in pairs(e)do
for bb,ba in ipairs(aV.behind(a_))do ba.name=a_;aW[#aW+1]=ba end end
table.sort(aW,function(a_,ba)
return a_.repo<ba.repo or a_.repo==
ba.repo and a_.name<ba.name end)end
table.sort(aU,function(a_,ba)return a_.name<ba.name end)return aU,aW end
function a.upgradeRemote(aT,aU)aU=aU or{}local ba,bb=f(aU)if not ba then return false,bb end;if not e[aT]then return false,
H..tostring(aT)end;local aW,bc=h()if not aW then
return false,bc end;local aZ=e[aT]local aX,aV=l(aZ),{}
local function a_(bd)return
a.compareVersion(bd or"0.0.0",aZ.version or"0.0.0")>0 end;for be,bd in ipairs(aW.listed(aT))do
if a_(bd.version)and not
(aX and bd.key and bd.key~=aX)then bd.at=be;aV[#aV+1]=bd end end
table.sort(aV,function(bd,be)
local bf=a.compareVersion(bd.version,be.version)return bf>0 or bf==0 and bd.at<be.at end)if#aV==0 then aV[1]={}end;local aY
for be,bd in ipairs(aV)do
local bg,bj=aW.fetch(aT,{repo=bd.repo})
local bh,bf=false,"could not fetch "..tostring(aT)..": "..tostring(bj)local bi=not bg
if bg then local bk,bm,bl=g(bg)
bi=bd.repo and
(not bk or bk.name~=aT or
not a_(bk.version)or aX and p(bl)~=aX)
if not bi or not aY and be==#aV then local bn={}
for bo,bp in pairs(aU)do bn[bo]=bp end;bn._candidate={dir=bg,root=bg:match(J)}
bh,bf=a.upgrade(aT,bn)
bi=e[aT]==aZ and tostring(bf):find("%[E%-60[89]")~=nil else
bf="the copy in repo '"..bd.repo..
"' is not a newer "..aT.." by the same publisher"aW.disbelieve(bd.repo,aT)end;aW.cleanup(bg)end;if bh then return bh,bf end;aY=aY or bf;if not bi then return bh,bf end;if d then
d.warn("pkg",
"upgrade of "..aT..
" from "..tostring(bd.repo)..": "..tostring(bf))end end;return false,aY end
function a.compact(aT,aU)local aY,aZ=f(aU)if not aY then return false,aZ end;local aW=e[aT]if not aW then return false,H..
tostring(aT)end;local aV={}for bb,ba in
ipairs(aW.files or{})do
if ba:sub(1,5)=="/usr/"and c.exists(ba)then aV[#aV+1]=ba end end
if#aV==0 then return false,"nothing of "..
aT.." is under /usr"end;local a_,aX=pcall(require,K)if not a_ then
return false,"package archives are not on this install"end;aX.init({fs=c,log=d})return
aX.compact(aT,aV)end
function a.expand(aT,aU)local aW,aX=f(aU)if not aW then return false,aX end
local aV=package.loaded[K]if not(aV and aV.has(aT))then return false,
"not compact: "..tostring(aT)end
return aV.expand(aT)end;local au;local r="/var/pkg/undo"
local function t(aT)
if c.isDirectory(aT)then for aV,aU in ipairs(c.list(aT)or{})do
t(c.join(aT,(aU:gsub("/$",""))))end end;pcall(c.remove,aT)end;local function aj()local aT,aU=c.list(r)
if aT and#aT==0 and not aU then pcall(c.remove,r)end end
local function aR(aT)local aW=e[aT]
local aV=c.join(r,aT)
local aU={m=aW,at={},off={},state=c.readFile(c.join(u,aT,"state"))}
for a_,aZ in ipairs(aW.files or{})do aU.at[#aU.at+1]=aZ end
for a_,aZ in
pairs(type(aW._configNew)=="table"and aW._configNew or{})do aU.at[#aU.at+1]=aZ end;for a_,aZ in ipairs(a.serviceStems(aT))do
aU.off[aZ]=c.exists(B..aZ..D)end;t(aV)c.makeDirectory(aV)
local aX,aY=true,nil
for a_,aZ in ipairs(aU.at)do if aX and c.exists(aZ)and not y(aW,aZ)then
aX,aY=c.copyFile(aZ,c.join(aV,tostring(a_)))end end
if aX then aX,aY=k.saveFile(c,c.join(aV,"record.lua"),aU)end;if not aX then t(aV)return nil,tostring(aY)end;aU.dir=aV;return aU end
local function av(aT,aU)local aV,aY=aT.m,aT.dir;local ba={}for bc,bd in ipairs(aT.at)do
ba[bd]=c.exists(c.join(aY,tostring(bc)))end;local aX,aZ=e[aV.name]and
e[aV.name].version==aV.version,{}
if
e[aV.name]and not aX then local bc={}
for be,bd in ipairs(e[aV.name].files or{})do if
x(bd)and ba[bd]==false then bc[bd]={}end end
a.uninstall(aV.name,{session=aU.session,_internalUpgrade=true,_keep=bc})end
for bd,bc in ipairs(aT.moved or{})do if not c.exists(bc.path)then
pcall(c.rename,bc.now,bc.path)end end;for bd,bc in ipairs(aT.at)do
aZ[bc]=ba[bc]and not
(aX and c.exists(bc)and(x(bc)or c.size(bc)==
c.size(c.join(aY,tostring(bd)))))end
for bc,bd in
pairs(aT.off)do local be=B..bc..D;if aX and not aZ[B..bc..".lua"]then elseif bd then
c.writeFile(be,"1")else pcall(c.remove,be)end end;local a_=c.join(u,aV.name)c.makeDirectory(a_)
if
aT.state and not(aX and
c.exists(c.join(a_,"state")))then c.writeFile(c.join(a_,"state"),aT.state)end;local aW={}
for bd,bc in ipairs(aT.at)do
if aZ[bc]then local be=c.join(aY,tostring(bd))
c.makeDirectory(bc:match("^(.+)/[^/]*$"))if c.exists(bc)then pcall(c.remove,bc)end
if
not c.rename(be,bc)and not c.copyFile(be,bc)then aW[#aW+1]=bc end;pcall(c.remove,be)end end;if not aX and not k.saveFile(c,c.join(a_,I),aV)then aW[
#aW+1]="its manifest"end
e[aV.name]=aV;a.flushCommandCache()
a.forgetModules(aV.files,a.serviceStems(aV.name))a.syncCriticalBackup()t(aY)local bb=not aX
for bd,bc in pairs(aZ)do bb=bb or bc end;if d and bb then
d.warn("pkg","Put "..aV.name..
" "..tostring(aV.version).." back"..
(#aW>0 and(", without "..
table.concat(aW,", "))or""))end
return

#aW==0 and
(aV.name.." is back at "..tostring(aV.version))or
("could not put back all of "..
aV.name.." "..tostring(aV.version)..": "..
table.concat(aW,", "))end
local function _(aT)if not c.exists(r)then return end
for aV,aU in ipairs(c.list(r)or{})do
local aX=aU:gsub("/$","")local aY=c.join(r,aX)
local aW,aZ=k.loadFile(c,c.join(aY,"record.lua"))
if type(aW)=="table"and type(aW.m)=="table"and
aW.m.name==aX and
(not e[aX]or e[aX].version==aW.m.version)then aW.dir=aY;av(aW,aT)elseif aW==
nil and aZ then if d then
d.warn("pkg","Cannot read what was kept of "..aX..": "..tostring(aZ))end else t(aY)end end;aj()end;function a._settleUndo()_({})end
function a.upgrade(aU,aT)aT=aT or{}local bq,br=f(aT)
if not bq then return false,br end;if not aT._undo then _(aT)end;local aV=e[aU]if not aV then
return false,H..tostring(aU)end;local aY,be
if type(aT._candidate)=="table"then
aY,be=aT._candidate.dir,aT._candidate.root else local bE=a.repoRoots()
for bH,bG in ipairs(aT.extraRoots or{})do bE[#bE+1]=bG end;local bF=at(aU,bE)if bF then aY,be=bF.dir,bF.root end end;if not aY then
return false,"no source for "..aU.." on any repo or inserted disk"end;local aW,bs,bf,bt=g(aY)if not aW then return false,
"unreadable manifest for "..aU end;if aW.name~=
aU then
return false,C..
aU.."': the copy in "..tostring(aY)..
" is '"..tostring(aW.name).."'"end
local bg=a.compareVersion(aW.version or"0.0.0",
aV.version or"0.0.0")
if bg==0 and not aT.force then return false,
string.format("%s is already at %s",aU,tostring(aV.version))end
if bg<0 and not aT.force then return false,
string.format("%s on the disk is OLDER (%s < %s) — pass force to downgrade",aU,tostring(aW.version),tostring(aV.version))end;local bu,bv=a._verificationGate(aW,aT.allowUnverified)if not bu then return
false,bv end
local bw,bx=a.verifyLicenseKey(aW,aT.licenseKey)
if not bw then return false,"license check failed: "..tostring(bx)end;local bh=a.findConflicts(aW,aU)
if#bh>0 and not aT.force then return false,T..
a.describeConflicts(bh)..Q end;local by,bz=v(aW)if not by then
return false,"invalid manifest: "..tostring(bz)end;local bA,bB=af(aW,aT)if not bA then return false,
C..aU.."': "..bB end;local bi=ag(aW)
if bi then return false,
C..aU.."': "..bi..
"  [E-612 ERR_PKG_PROTECTED_TARGET]"end;local bj=a.runtimeRefusal(aW)if bj and not aT.force then return false,
C..aU.."': "..bj end
local bc,bk=a._signGate(bf,aT,bt)if bk then return false,C..aU.."': "..bk end
local aZ=aT.expectKey
if aZ and q(bc)~=aZ then return false,C..
aU.."': it must be signed by "..i(aZ)..P end
local a_=type(aV._sigKey)==A and aV._sigKey:lower()or nil
if a_ then local bE=q(bc)
if bE~=a_ then
if not aT.force then
return false,

string.format(
"refusing to upgrade '%s': the installed version is signed by %s, and the "..
"candidate in %s has %s. An upgrade does not change who publishes a package; "..

"if the publisher really changed keys, confirm the new fingerprint with them ".."over another channel, then use --force.",aU,i(a_,aV._sigLabel),tostring(aY),
bE and("a different key: "..i(bE))or"no valid signature")..P end;if d then
d.warn("pkg","Upgrading '"..
aU.."' to a different publisher (--force): "..
i(a_,aV._sigLabel).." -> "..i(bE))end else aZ=a_ end end
do
local function bF(bH,bI)local bJ={}
for bL,bK in
ipairs(type(bH.requires)=="table"and bH.requires or{})do local bM,bL,bN=m(bK)
if bM and bM~=aU then local bO=s(bM)
if bO then for bL,bP in
ipairs(z(aU..
" "..tostring(bH.version),bK,bO,l(bO),X..tostring(bO.name)))do bJ[#bJ+1]=bP end elseif not bN then
bJ[
#bJ+1]={kind="missing",name=bM,id="missing|"..bM,text=string.format("%s %s requires '%s', which is not installed (install it first)",aU,tostring(bH.version),bM)}end end end
for bL,bK in ipairs(ai(bH,bI,aT._instead))do bJ[#bJ+1]=bK end;return bJ end;local bG={}
for bI,bH in ipairs(bF(aV,l(aV)))do bG[bH.id]=true end;local bE={}for bI,bH in ipairs(bF(aW,q(bc)))do
if not bG[bH.id]then bE[#bE+1]=bH end end
if#bE>0 then
local bH=a.describeContradictions(bE)
if not aT.force then return false,C..aU.."': "..bH end;if d then
d.warn("pkg","Upgrading '"..aU.."' past contradictions (--force): "..bH)end end end;local bl=a.isEnabled(aU)local bm={}
for bF,bE in ipairs(aV.files or{})do
local bG=tostring(bE):match("^/etc/rc%.d/(.+)%.lua$")if bG then bm[bG]=c.exists(B..bG..D)end end;local aX={}for bF,bE in ipairs(aW.files or{})do aX[bE]=true end
local bb={}
for bF,bE in ipairs(aV.files or{})do if not aX[bE]then bb[#bb+1]=bE end end;local aX={}
for bF,bE in ipairs(aW.files or{})do
if y(aV,bE)then local bG=
type(aV._configNew)=="table"and aV._configNew[bE]local bH=bG and
c.exists(bG)
aX[bE]={was=
not bH and type(aV.hashes)=="table"and aV.hashes[bE]or nil}end end;local bn=au(aV,aW,aY,bf,aX)
if bn then return false,C..aU.."': "..bn end
local bC,bo=a.uninstall(aU,{session=aT.session,_internalUpgrade=true,_keep=aX,_keepMarkers=true})if not bC then
return false,"could not remove the old version: "..tostring(bo)end;local ba=bo.settings;if aT._undo then
aT._undo.moved=ba end
local bD,bp=a.install(aY,{session=aT.session,upgrading=true,force=aT.force,allowUnverified=aT.allowUnverified,licenseKey=aT.licenseKey,allowUnsigned=aT.allowUnsigned,expectKey=aZ,_priorFiles=aV.files,_keep=aX})
if not bD then if aT._undo then return false,bp end;for bF in pairs(aX)do
ba[#ba+1]={path=bF,now=as(bF)}end;local bE={}
for bG,bF in ipairs(ba)do bE[#bE+1]=bF.now end
return false,
"upgrade FAILED after removing "..
aU..": "..
tostring(bp).." — reinstall it from the disk"..
(#bE>0 and". Your settings are in "..
table.concat(bE,", ")or"")end;local bd={}for bF,bE in ipairs(aW.files)do if aX[bE]then
bd[#bd+1]={path=bE,new=aX[bE].new}end end
pcall(a.setEnabled,aU,bl,{session=aT.session})
for bF,bE in pairs(bm)do local bG=B..bF..D;if not c.exists(B..bF..".lua")then
bE=false end
if bE and not c.exists(bG)then
pcall(c.writeFile,bG,"1")elseif not bE and c.exists(bG)then pcall(c.remove,bG)end end;if d then
d.info("pkg",string.format("Upgraded %s %s -> %s (%d file(s) dropped)",aU,tostring(aV.version),tostring(aW.version),
#bb))end;return true,
{name=aU,from=aV.version,to=aW.version,dropped=bb,origin=bs,enabled=bl,kept=bd,settings=ba,running=a.runningServices(a.serviceStems(aU))}end
function a.forgetModules(aT,aU)local aV=package and package.loadedFrom;if
type(aV)~="table"or type(aT)~="table"then return end;local aW={}for ba,a_ in
ipairs(aT)do aW[a_]=true end
local function aX()for a_,ba in pairs(aV)do if aW[ba]then
package.loaded[a_],aV[a_]=nil,nil end end;aW={}end;local aY=a.runningServices(aU)if#aY==0 then return aX()end
local aZ=package.loaded[U]for ba,a_ in ipairs(aY)do aZ.ended[a_]=aX end end
function a.runningServices(aT)local aU,aV,aW=package.loaded[U],{},{}
if not(aT and aU and aU.list and
aU.ended)then return aV end
for aY,aX in ipairs(aU.list())do aW[aX.name]=aX.running end
for aY,aX in ipairs(aT)do if aW[aX]then aV[#aV+1]=aX end end;return aV end
function a.describeConflicts(aT)local aU={}
for aW,aV in ipairs(aT or{})do
if aV.kind=="file"then
aU[#aU+1]=string.format("%s is already installed by %s",aV.path,aV.other)else aU[#aU+1]=aV.detail end end;return table.concat(aU,"; ")end
function a.verifyLicenseKey(aT,aU)if
type(aT)~="table"or type(aT.license)~="table"then return true end;if not aT.license.requireKey then
return true end;if type(aU)~=A or aU==""then
return false,"license key required"end;local aV;do local aY,aZ=pcall(require,F)
if aY then aV=aZ end end
if
not aV or not aV.hash or not aV.ctEquals then return false,"crypto unavailable for license verification"end;local aW=aV.hash(aT.name.."|"..aU)
local aX=aT.license.keys or{}
for aZ,aY in ipairs(aX)do if aV.ctEquals(aW,aY)then return true end end;return false,"license key rejected (no matching hash)"end
local function aw(aT,aU,aV)
if not aT then return{state=O,reason="manifest path unknown"},nil end;local aY,aX=pcall(require,G)if not aY or not aX then return
{state=O,reason="signature support unavailable"},nil end
aX.init({fs=c,serialize=k,log=d})local aW=aX.verifyManifest(aT,aV)
if aW.state=="invalid"then
return aW,
M..
tostring(aT)..

"': its signature does not verify ("..
tostring(aW.reason).."). This is tampering or corruption, not a missing signature, and there is no override."..
"  [E-609 ERR_PKG_SIGNATURE_INVALID]"end
if aX.requiresSignature()and not aU.allowUnsigned then
if aW.state==O then
return
aW,
"refusing to install an unsigned package: this machine is set to ".."require signatures (pkg trust require off, or --allow-unsigned for one install)."..
"  [E-610 ERR_PKG_SIGNATURE_REQUIRED]"end
if aW.state==N then
return aW,
M..
tostring(aT)..
"': its signature is valid but the key is not trusted here, and this machine "..

"is set to require signatures. Trust the publisher with 'pkg trust add <name> "..
tostring(aW.key)..
"' (fingerprint "..
tostring(aW.fingerprint)..

" -- compare it with the publisher over a channel that is NOT this package), "..
"or use --allow-unsigned for one install.".."  [E-610 ERR_PKG_SIGNATURE_REQUIRED]"end end;return aW,nil end;a._signGate=aw
function a._verificationGate(aT,aU)local aX=(aT and aT.files)or{}local aV=type(
aT and aT.hashes)=="table"local aW=aV;if aV then
for a_,aZ in
ipairs(aX)do if type(aT.hashes[aZ])~=A then aW=false;break end end end
if aW then return true,nil,true end;if aU then return true,nil,false end
local aY=
aV and"manifest is missing hashes for some files"or"manifest declares no file hashes"
return false,
"refusing to install unverified package '"..
tostring(aT and aT.name).."' ("..
aY..
"). Re-run with --allow-unverified to override.".."  [E-607 ERR_PKG_UNVERIFIED]",false end
local function ax()local aU,aT=pcall(require,"kernel.hal")return

aU and type(aT)=="table"and aT.reclaim and aT.reclaim()or false end;local function ay()local aU,aT=pcall(require,"computer")
if aU and aT and aT.freeMemory and
aT.freeMemory()<256*1024 then ax()end end
local function az(aT,aW,aU,aV)
local bc,aZ=pcall(require,"kernel.process")
if bc and aZ and aZ.yieldCooperative then aZ.yieldCooperative()end;local a_=aT.fileMap and aT.fileMap[aU]local aX
if a_ then aX=c.normalize(
(aT._srcBase or aW).."/"..a_)
if aT._srcBase and not
c.exists(aX)then local bd=a_:match("^[^/]+/(.+)$")if bd then local be=c.normalize(
aT._srcBase.."/"..bd)
if c.exists(be)then aX=be end end end else aX=c.normalize(aW..aU)end;local aY,ba=c.readFile(aX)
if not aY and
tostring(ba):find("not enough memory",1,true)and ax()then
aY,ba=c.readFile(aX)if d then
d.info("pkg","reading "..
tostring(aU).." ran out of memory; collected and "..
(aY and"read it"or"it failed again"))end end
if not aY then if c.exists(aX)then
return nil,"cannot read source file "..
aX..": "..tostring(ba or"read failed")..
"  [E-605 ERR_PKG_FILE_UNREADABLE]"end
return nil,
"missing source file: "..aX.."  [E-604 ERR_PKG_FILE_MISSING]"end;local bb=aV and aT.hashes[aU]
if bb and
not aV.ctEquals(aV.hash(aY),bb)then return nil,
"hash mismatch on "..aU.."  [E-608 ERR_PKG_HASH_MISMATCH]"end;return aY end
local function aA(aT)if type(aT.hashes)~="table"then return nil end
local aV,aU=pcall(require,F)
if
not aV or not aU or not aU.hash or not aU.ctEquals then return false,"crypto unavailable; cannot verify install hashes"end;return aU end
function au(aT,aU,aV,aW,aX)local bd,bb=aA(aU)if bb then return bb end;ay()
local function a_(bf)return
c.size and tonumber((c.size(bf)))or 0 end;local aZ=a_(aW)+1024;for bg,bf in ipairs(aU.files)do local bh,bi=az(aU,aV,bf,bd)
if not bh then return bi end;aZ=aZ+#bh+512 end;local be,aY=pcall(
c.spaceFree or error,"/usr")if
not be or type(aY)~=L or not c.size then return nil end
local ba=package.loaded[K]local bc=ba and ba.has(aT.name)if bc then
aY=aY+ba.size(aT.name)+512 end
aY=aY+a_(c.join(u,aT.name,I))+1024
for bg,bf in ipairs(aT.files or{})do if
c.exists(bf)and not aX[bf]and not(bc and bf:sub(1,5)==
"/usr/")then aY=aY+a_(bf)+512 end end
if aZ>aY then return
string.format("not enough room: it needs %d bytes, and %d are free once the ".."installed version is out of the way",aZ,math.max(0,aY))end;return nil end
function a.install(aU,aT)aT=aT or{}local bh,bi=f(aT)if not bh then return false,bi end
if type(aU)~=A or aU==
""then return false,"invalid source directory"end;aU=c.normalize(aU)local aV,bb,bj,bk=g(aU)if not aV then return false,V..
aU..": "..tostring(bb)end
if bb=="oppm"then
aV.origin="openos"
if
type(aV.capabilities)~="table"or#aV.capabilities==0 then aV.capabilities=a.foreignDefaultCaps()aV.capsFromCompat=true
if d then
d.warn("pkg",
"Foreign (OpenOS/OPPM) package '"..
tostring(aV.name).."' declared no capabilities — granting the compat surface: "..
table.concat(aV.capabilities,", "))end end;if d then
d.info("pkg","Loaded OPPM-compat manifest for "..tostring(aV.name))end end;local bl,bm=a.verifyLicenseKey(aV,aT.licenseKey)
if not bl then return false,
"license check failed: "..tostring(bm)end;local bn,bo=v(aV)
if not bn then return false,"invalid manifest: "..bo end;local bp,bq=af(aV,aT)if not bp then return false,bq end
do
local bu=a.runtimeRefusal(aV)if bu and not aT.force then return false,bu end;if bu and d then
d.warn("pkg",
"Installing past a runtime requirement (force): "..bu)end end
if e[aV.name]and not aT.upgrading then local bu=e[aV.name].version
local bv=a.compareVersion(
aV.version or"0.0.0",bu or"0.0.0")
if bv>0 then return false,
string.format("%s %s is already installed and %s is newer — use `pkg upgrade %s`",aV.name,tostring(bu),tostring(aV.version),aV.name)end
return false,"already installed (uninstall first): "..aV.name end
do local bu=ag(aV,aT._priorFiles)if bu then
return false,M..
tostring(aV.name).."': "..bu..
"  [E-612 ERR_PKG_PROTECTED_TARGET]"end end
local aZ=a.findConflicts(aV,aT.upgrading and aV.name or nil)if#aZ>0 and not aT.force then return false,
T..a.describeConflicts(aZ)..Q end;if#aZ>0 and d then
d.warn("pkg",
"Installing "..tostring(aV.name)..
" over conflicts (--force): "..a.describeConflicts(aZ))end
do
local bu,bv,bw=a._verificationGate(aV,aT.allowUnverified)if not bu then return false,bv end
if
not bw and aT.allowUnverified and d then
d.warn("pkg","Installing UNVERIFIED package '"..
tostring(aV.name).."' (no/partial hashes) — operator override")end end;local aW
do local bu,bv=aw(bj,aT,bk)if bv then return false,bv end
if
type(aT.expectKey)==A and q(bu)~=aT.expectKey:lower()then
return false,

string.format(
"refusing to install '%s': it must be signed by %s, ".."and this copy has %s",tostring(aV.name),i(aT.expectKey),
q(bu)and i(q(bu))or"no valid signature")..P end;aW=bu
if d then
if bu.state==Z then
d.info("pkg","'"..
tostring(aV.name).."' signed by trusted publisher '"..
tostring(bu.label)..
"' ("..tostring(bu.fingerprint)..")")elseif bu.state==N then
d.warn("pkg","'"..
tostring(aV.name).."' is signed by an UNTRUSTED key "..

tostring(bu.fingerprint).." — 'pkg trust add <name> "..tostring(bu.key).."'")else
d.warn("pkg","'"..
tostring(aV.name).."' is UNSIGNED — installed on admin privilege alone")end end end;local br,bc=aA(aV)if bc then return false,bc end;ay()
local bd=
type(aV.service)=="table"and aV.service.defaultState=="disabled"local a_={}
for bv,bu in ipairs(bd and aV.files or{})do
local bx=tostring(bu):match("^/etc/rc%.d/(.+)%.lua$")local bw=bx and B..bx..D;if bw and not c.exists(bw)then
a_[#a_+1]=bw;pcall(c.writeFile,bw,"1")end end;local aX={}
local function ba(bu)if bu then pcall(c.remove,bu)end;for bw,bv in ipairs(aX)do
pcall(c.remove,bv)end
for bw,bv in ipairs(a_)do pcall(c.remove,bv)end end
for bv,bu in ipairs(aV.files)do local bx,bC=az(aV,aU,bu,br)
if not bx then ba()return false,bC end;local bw,by=bu,aT._keep and aT._keep[bu]
if by then
local bD=
(by.was and
type(aV.hashes)=="table"and aV.hashes[bu]==by.was)or bx==c.readFile(bu)bw=not bD and ar(bu..".new")or nil
if bw then
by.new=bw;aV._configNew=aV._configNew or{}aV._configNew[bu]=bw end end;local bz,bA=true,nil;local bB=
bw and c.size and c.exists(bw)and c.size(bw)or nil;if bw and
bw:sub(1,5)=="/etc/"and c.rename then bz,bA=aQ(bw,bx)elseif bw then
bz,bA=c.writeFile(bw,bx)end
if not bz then
ba(not(bB and
c.size(bw)==bB)and bw or nil)return false,
"write failed for "..bw..": "..
(tostring(bA):gsub("^Write failed: ",""))end;if bw then aX[#aX+1]=bw end end;local aY=c.join(u,aV.name)if not c.exists(aY)then
c.makeDirectory(aY)end;aV._unverified=(type(aV.hashes)~="table")and
true or nil
do
local bu=aV.files or{}if type(aV.hashes)=="table"then
for bw,bv in ipairs(bu)do if
type(aV.hashes[bv])~=A then aV._unverified=true;break end end end end;aV._installedFrom=tostring(aU)
aV._sigState=aW and aW.state or O;aV._sigKey=aW and aW.key or nil
aV._sigLabel=aW and aW.label or nil;local bs,bt=k.saveFile(c,c.join(aY,I),aV)
if not bs then ba(aY)return false,
"manifest write failed: "..tostring(bt)end
c.writeFile(c.join(aY,"state"),bd and"d"or"e")e[aV.name]=aV;a.flushCommandCache()local be=a.repoHints(aV)if#
be>0 then local bu=h()
if bu and bu.learn then pcall(bu.learn,be,aV.name)end end;a.syncCriticalBackup()if d then
d.info("pkg",string.format("Installed %s v%s (%d files)",aV.name,aV.version,
#aX))end
local bf,bg=a.checkRequires(aV.name)if not bf and d then
d.warn("pkg",string.format("%s installed with unmet requires: %s",aV.name,table.concat(bg,", ")))end
if not bf then return true,
#aX..
" files (unmet requires: "..table.concat(bg,", ")..")"end;return true,#aX.." files"end
function a.runtimeRefusal(aT)if type(aT)~="table"then return nil end
local aU=tostring(aT.name or"this package")
if type(aT.lua)==A then local aV=aT.lua:match("^(%d+%.%d+)$")
local aW=tostring(
_VERSION or""):match("(%d+%.%d+)")
if aV and aW and a.compareVersion(aW,aV)<0 then
return
string.format(
"'%s' needs the Lua %s architecture; this CPU runs Lua %s. ".."Sneak-right-click the CPU (or APU) to switch its architecture, then reboot.",aU,aV,aW)end end
if type(aT.tos)==A then local aW=rawget(_G,"_TOS")
local aV=aW and aW.version
if aV and not a.satisfiesConstraint(aV,aT.tos)then return
string.format("'%s' needs TOS %s; this is TOS %s.",aU,aT.tos,aV)end end;return nil end
function a.describeContradictions(aT)local aU={}for aW,aV in ipairs(aT or{})do
aU[#aU+1]=tostring(aV.text)end;return table.concat(aU,"; ")end
local function aB(aV,aT,aU)
local aW={order=aV,dirs={},expectKey={},contradictions={},ties={},upgrades={},instead={}}local function aX(aZ,a_,ba)
aW.contradictions[#aW.contradictions+1]={kind=aZ,name=a_,text=ba,id=aZ..
"|"..tostring(a_)}end;for a_,aZ in ipairs(aV)do
if aT[aZ]then
aW.dirs[aZ]=aT[aZ].dir;if aU[aZ]then aW.instead[aZ]=aT[aZ].m end end end;local aY={}
for a_,aZ in ipairs(aV)do
local bb=aT[aZ]local ba=bb and bb.m
for a_,bc in
ipairs(ba and type(ba.requires)=="table"and
ba.requires or{})do local bd,a_,a_,bf=m(bc)
if bd and bf then local bh=aY[bd]
if not bh then aY[bd]={key=bf,by=aZ}elseif bh.key~=bf then
aX("pins",bd,string.format("%s requires '%s' signed by %s, but %s requires it signed by %s",bh.by,bd,i(bh.key),aZ,i(bf)))end end;local be=bd and s(bd)local bg={}
if be and not aU[be.name]then bg=z(aZ,bc,be,l(be),X..
tostring(be.name))else
bd=be and be.name or bd;local bh=bd and aT[bd]
if bh then local bi=p(bh.path)
bg=z(aZ,bc,bh.m,bi,"the copy in "..tostring(bh.dir))if bf and bi==bf and not aW.expectKey[bd]then
aW.expectKey[bd]=bf end end end;for a_,bh in ipairs(bg)do bh.of=be and be.name
aW.contradictions[#aW.contradictions+1]=bh end end
if ba then local bc,bd=aU[aZ]and e[aZ],{}
if bc then
aW.upgrades[aZ]={from=bc.version,to=ba.version,dir=bb.dir,usedBy={}}for a_,be in ipairs(ai(bc,l(bc)))do bd[be.id]=true end end;for a_,be in ipairs(ai(ba,p(bb.path),aW.instead))do
if not bd[be.id]then aW.contradictions[
#aW.contradictions+1]=be end end
if
bc or not e[aZ]then local bf=a.runtimeRefusal(ba)
if bf then aX("runtime",aZ,bf)end;local be={}
for a_,bg in ipairs(a.findConflicts(ba,bc and aZ or nil))do if not
aU[bg.other]then be[#be+1]=bg end end;if#be>0 then
aX("conflict",aZ,T..a.describeConflicts(be)..Q)end end end end
for a_,aZ in pairs(aW.upgrades)do
for ba,bb in pairs(e)do
for bd,bc in
ipairs(
ba~=a_ and type(bb.requires)=="table"and bb.requires or{})do local be=m(bc)if be and s(be)==e[a_]then
aZ.usedBy[#aZ.usedBy+1]=ba;break end end end;table.sort(aZ.usedBy)end;return aW end
function a.plan(aT,aV,aU)aU=aU or{}
if type(aT)~=A or aT==""then return nil,"invalid repo dir"end
if type(aV)~=A or aV==""then return nil,"invalid target name"end;aT=c.normalize(aT)
if
not c.exists(aT)or not c.isDirectory(aT)then return nil,"repo dir not found: "..aT end;local ba,bk={},{}
local function bf(bx)if type(bx)~=A or bx==""then return end
bx=c.normalize(bx)if not bk[bx]then bk[bx]=true;ba[#ba+1]=bx end end;bf(aT)if type(aU.extraRoots)=="table"then
for by,bx in ipairs(aU.extraRoots)do bf(bx)end end;if not aU._only then
local by,bx=pcall(a.repoRoots)
if by and type(bx)=="table"then for bA,bz in ipairs(bx)do bf(bz)end end end;local aX,aZ,a_,bd
local bb={}local aW={}local bg;local bl={}local bq,bh=pcall(require,G)
local function bm(bx)
if bx.trust==nil then
bx.key=p(bx.path)
local by=
bx.key and bq and type(bh)=="table"and bh.labelForKey and bh.labelForKey(bx.key)~=nil;bx.trust=by and 2 or(bx.key and 1 or 0)end;return bx.trust end
local function bi(bx,by)
local function bz(bA,bB,bC)if bC>6 then return end;local bE,bD=pcall(c.list,bA)if
not bE or type(bD)~="table"then return end
for bG,bF in ipairs(bD)do local bH=bF:gsub("/$","")
local bI=c.join(bA,bH)if bF:sub(-1)=="/"then bz(bI,bB..bH.."/",bC+1)else
by(bB..bH,bI)end end end;bz(bx,"",0)end;local function bn(bx)if bx.size==nil then local by=0
bi(bx.dir,function(bA,bz)
by=by+ (tonumber(c.size(bz))or 0)end)bx.size=by end
return bx.size end
local function br(bx,by)if
bx.bytes~=by.bytes then return false end
if
type(bx.m.hashes)=="table"and next(bx.m.hashes)~=nil then return true end;local bC,bz={},0
bi(bx.dir,function(bD,bE)bC[bD]=c.readFile(bE)or false;bz=bz+1 end)local bA,bB=true,0
bi(by.dir,function(bD,bE)bB=bB+1;if bA and
bC[bD]~= (c.readFile(bE)or false)then bA=false end end)return bA and bz==bB end
local function bs(bx,by)local bz,bA=bm(bx),bm(by)if bz~=bA then return bz-bA end
local bB=a.compareVersion(bx.m.version or"0.0.0",
by.m.version or"0.0.0")if bB~=0 then return bB end;local bC,bD=bn(bx),bn(by)
if bC~=bD then return bD-bC end;return 0 end
local function bo(by,bx)local bz,bA=bx[1],{}for bB=2,#bx do local bC=bs(bx[bB],bz)
if bC>0 then bz,bA=bx[bB],{}elseif bC==0 and not
br(bx[bB],bz)then bA[#bA+1]=bx[bB]end end
if#bA>0 then
local bB={bz}for bF,bE in ipairs(bA)do bB[#bB+1]=bE end;local bC=nil
if
type(aU.chooseCopy)==E then local bE={}for bI,bH in ipairs(bB)do bE[#bE+1]=bH.dir end;local bG=by.."\0"..
table.concat(bE,"\0")local bF=bl[bG]if bF==nil then
local bI,bH=pcall(aU.chooseCopy,by,bE)
bF=(bI and type(bH)==A)and bH or false;bl[bG]=bF end;for bI,bH in ipairs(bB)do if
bH.dir==bF then bC=bH end end end;bz=bC or bz;local bD={}
for bF,bE in ipairs(bB)do if bE~=bz then bD[#bD+1]=bE.dir end end;bg[by]={chosen=bz.dir,over=bD,asked=bC~=nil}end;return bz end
local function bt(bz,bx,by)
if by and not a.satisfiesConstraint(bx,by)then return false end;for bA in pairs(bb[bz]or{})do
if not a.satisfiesConstraint(bx,bA)then return false end end;return true end
local function bu(bx,bz,by)if aX[bx]then return aX[bx]end;if aW[bx]then
aX[bx],aZ[bx],a_[bx]=aW[bx].m,aW[bx].dir,aW[bx].path;return aW[bx].m end
if e[bx]then return e[bx]end;local bE,bD,bE,bB=m(bz)local bA;local bC={}
for bE,bF in ipairs(ba)do local bG=c.join(bF,bx)
if c.exists(bG)then
local bH,bE,bI,bJ=g(bG)
if bH and bH.name==bx then local bK=bB and p(bI)or nil
if bB and bK~=bB then bd[bx]=
bd[bx]or{dir=bG,have=bK,want=bB,by=by}if d then
d.warn("pkg",
"Passing over '"..
bx.."' in "..bF..
": "..tostring(by).." requires it signed by another key")end elseif not
bt(bx,bH.version or"0.0.0",bD)then local bL=not bD or
a.satisfiesConstraint(bH.version or"0.0.0",bD)if not bA or(bL and
not bA.meetsThis)then
bA={m=bH,dir=bG,path=bI,meetsThis=bL}end elseif bx==aV or bF==ba[1]then
aX[bx],aZ[bx],a_[bx]=bH,bG,bI;return bH else bC[#bC+1]={m=bH,dir=bG,path=bI,bytes=bJ}end elseif bH and d then
d.warn("pkg","Ignoring '"..tostring(bx)..
"' in "..bF..": manifest name '"..
tostring(bH.name).."' does not match directory")end end end;if#bC>0 then local bF=bo(bx,bC)aX[bx],aZ[bx],a_[bx]=bF.m,bF.dir,bF.path
return bF.m end;if bA then
aX[bx],aZ[bx],a_[bx]=bA.m,bA.dir,bA.path;return bA.m end;return nil end
local function bv(bx,by)if bx.name==Y then return nil end;local bB,bC=l(bx),{}
local function bD(bF,bG)
for bI,bH in ipairs(
bF.name~=bx.name and
type(bF.requires)=="table"and bF.requires or{})do
local bK,bJ,bI,bL=m(bH)
if bK and s(bK)==bx then
if bG and bJ and not
a.satisfiesConstraint(bx.version or"0.0.0",bJ)then bJ=nil end;if bG and bL~=bB then bL=nil end
bC[#bC+1]={dep=bK,c=bJ,key=bL,by=bF.name,there=bG}end end end;for bG,bF in ipairs(by)do if aX[bF]then bD(aX[bF])end end;for bF,bG in
pairs(e)do if not aW[bF]then bD(bG,true)end end;local bz
local function bE(bF,bG,bH)if
a.compareVersion(
bF.version or"0.0.0",bx.version or"0.0.0")<=0 then return false end;local bJ=p(bG)
local bK=bF.name.." "..
bF.version.." in "..bH
for bM,bL in ipairs({false,true})do
if bL and bB and bJ~=bB then bz=bz or
(bK.." is signed by another key")return false end
for bM,bN in ipairs(bC)do
if
(bN.there or false)==bL and not
(
(bN.dep==bF.name or
ah(bF,bN.dep))and(not bN.c or
a.satisfiesConstraint(bF.version,bN.c))and(not bN.key or bJ==bN.key))then if bL then
bz=bz or
(bK..
" would do, but the installed "..bN.by.." needs "..bN.dep..
(bN.c and" "..bN.c or""))end;return false end end end;local bI=a.runtimeRefusal(bF)if bI then bz=bz or bI end;return
not bI and v(bF)end;local bA={}
for bF,bG in ipairs(ba)do local bH=c.join(bG,bx.name)
if c.exists(bH)then local bI,bL,bJ,bK=g(bH)
if bI and
bI.name==bx.name and type(bI.version)==A and
bE(bI,bJ,bH)then
bA[#bA+1]={m=bI,dir=bH,path=bJ,bytes=bK}if bF==1 then break end end end end;if#bA==0 then return nil,bz end;return bo(bx.name,bA)end
local function bj()local bx,by
for bB=1,16 do aX,aZ,a_,bd,bg={},{},{},{},{}
bx,by=a.resolveInstallOrder(aV,bu,aW)if not bx then break end;local bC=false
for bB,bD in ipairs(bx)do local bE=aX[bD]or e[bD]
if
type(bE)=="table"and type(bE.requires)=="table"then
for bB,bF in
ipairs(bE.requires)do local bG,bH=m(bF)
if bG and type(bH)==A and bH~=""then
bb[bG]=bb[bG]or{}if not bb[bG][bH]then bb[bG][bH]=true;bC=true end end end end end;if not bC then break end end
if not bx then
local bC=tostring(by):match("^unknown package: (.+)$")local bB=bC and bd[bC]
if bB then
return nil,
string.format("%s requires '%s' signed by %s; no copy signed by that "..
"key was found (the one in %s has %s)",tostring(bB.by),bC,i(bB.want),bB.dir,
bB.have and i(bB.have)or W)end;return nil,"resolve failed: "..tostring(by)end
for bC,bB in ipairs(bx)do local bD=aX[bB]if bD then local bE,bF=v(bD)
if not bE then return nil,"invalid manifest for '"..bB..
"': "..tostring(bF)end end end;local bz={}
for bB,bC in pairs(aX)do bz[bB]={m=bC,dir=aZ[bB],path=a_[bB]}end;local bA=aB(bx,bz,aW)bA.ties=bg;return bA end;local aY,bc=bj()local bp,bw=aY,bc;local be={}
for bx=1,8 do local by=false
for bx,bz in
ipairs(aY and aY.contradictions or{})do local bA=bz.of and e[bz.of]if bA then local bB,bC=bv(bA,aY.order)
be[bz.of]=bC
if bB and
not(aW[bz.of]and aW[bz.of].dir==bB.dir)then aW[bz.of],by=bB,true end end end;if not by then break end;aY,bc=bj()end
if bp and next(aW)and
(not aY or#aY.contradictions>=
math.max(1,#bp.contradictions))then local by,bx=next(aW)if not aY then
be[by]=bx.m.name..
" "..
bx.m.version.." in "..bx.dir..": "..tostring(bc)end;aW={}aY,bc=bj()end;if not aY then return nil,bc or bw end;for by,bx in ipairs(aY.contradictions)do
if bx.of and
be[bx.of]and not aW[bx.of]then bx.text=bx.text..
" ("..be[bx.of]..")"end end;return aY end;local ak
function a.installWithDeps(aV,aU,aT)aT=aT or{}local aX,aY=f(aT)if not aX then return false,aY end
_(aT)local aW,aZ=a.plan(aV,aU,aT)if not aW then return false,aZ end
if
#aW.contradictions>0 then
local a_=a.describeContradictions(aW.contradictions)
if not aT.force then return false,M..aU.."': "..a_ end;if d then
d.warn("pkg","Installing '"..aU.."' past contradictions (force): "..a_)end end;return ak(aW,aV,aU,aT)end
function ak(aU,aW,aV,aT)local aX={}
for bc,bb in ipairs(aU.order)do local bd=aU.upgrades[bb]if bd then
aX[#aX+1]={name=bb,from=bd.from,to=bd.to,dir=bd.dir,usedBy=bd.usedBy}end end
if#aX>0 and aT.upgradeShared~=true then local bb={}
for bd,bc in ipairs(aX)do bb[#bb+1]=bc.name..

" "..tostring(bc.from).." -> "..tostring(bc.to)end
if type(aT.upgradeShared)~=E then
return false,
"installing '"..
aV..
"' would also upgrade "..

table.concat(bb,", ")..
(", which nobody agreed to. `pkg %s %s` asks; `pkg %s %s --yes` agrees"):format(
aT._verb or"install",aV,aT._verb or"install",aV)end
if not aT.upgradeShared(aX,aV)then local bc={}
for be,bd in ipairs(aX)do bc[#bc+1]=bd.name.." stays at "..
tostring(bd.from)end;return false,H..table.concat(bc,", ")end end;local aZ,a_={},{}local aY={}
local function ba(bb,bc)local bd={}
for be=#aY,1,-1 do local bf=aY[be]
if type(bf)=="table"then
local bh,bg=pcall(av,bf,aT)
table.insert(bd,1,bh and bg or("could not put "..
bf.m.name.." back: "..tostring(bg)))else pcall(a.uninstall,bf,{session=aT.session})end end;aj()return false,bb.. (
#bd>0 and" ("..table.concat(bd,"; ")..")"or""),
bc end
for bc,bb in ipairs(aU.order)do local bd=aU.upgrades[bb]
if e[bb]and not bd then
a_[#a_+1]=bb else
local bh=aU.dirs[bb]or c.join(c.normalize(aW),bb)local bi=aT.licenseKey;if aT.licenseKeys and aT.licenseKeys[bb]then
bi=aT.licenseKeys[bb]elseif bb~=aV then bi=nil end
local bf={licenseKey=bi,session=aT.session,allowUnverified=aT.allowUnverified,allowUnsigned=aT.allowUnsigned,force=aT.force,expectKey=aU.expectKey[bb]}local bg,be
if bd then local bj,bk=aR(bb)
if bj then aY[#aY+1]=bj
bf._candidate={dir=bh,root=bh:match(J)}bf._undo,bf._instead=bj,aU.instead;bg,be=a.upgrade(bb,bf)else be=bk end
if
not bg and(tostring(be):find("space",1,true)or
tostring(be):find("room",1,true))then
be=tostring(be)..". Its old version is kept until all of this is done; `pkg upgrade "..
bb.."` on its own does not need that room"end else bg,be=a.install(bh,bf)end
if not bg then return
ba((bd and"upgrade of "or"install of ")..bb.." failed: "..
tostring(be),bb)end;if not bd then aY[#aY+1]=bb;aZ[#aZ+1]=bb end end end;for bc,bb in ipairs(aX)do t(c.join(r,bb.name))end
aj()
return true,{installed=aZ,skipped=a_,ties=aU.ties or{},upgraded=aX}end
function a.uninstall(aT,aU)local bb,bc=f(aU)if not bb then return false,bc end;if aT==Y then
return false,"refusing to uninstall tos-core"end;local aV=e[aT]
if not aV then return false,H..aT end
if not aU or not aU._internalUpgrade then
for bf,bg in pairs(e)do
if bf~=aT and
type(bg.requires)=="table"then
for bi,bh in ipairs(bg.requires)do local bj,bi,bl=m(bh)
local bk=bj and not bl and s(bj)
if bk and bk.name==aT then return false,"required by "..bf end end end end end;local aX={}local aZ=a.serviceStems(aT)local aW=package.loaded[U]
local aY={}
if
aW and aW.list and not(aU and aU._internalUpgrade)then for bg,bf in ipairs(aW.list())do aY[bf.name]=bf end
for bg,bf in ipairs(aZ)do if
aY[bf]and aY[bf].running and not aW.stop(bf)then
aX[#aX+1]=bf end end end;do local bf=package.loaded[K]
if bf and bf.has(aT)then bf.drop(aT)end end
local bd=aU and aU._keep or{}local a_={}
for bg,bf in ipairs(aV.files or{})do
if bd[bf]then elseif y(aV,bf)then
a_[#a_+1]={path=bf,now=as(bf)}else local bh,bi=pcall(c.remove,bf)if not bh and d then
d.warn("pkg","Could not remove "..bf..
": "..tostring(bi))end end end
for bf,bg in
pairs(type(aV._configNew)=="table"and aV._configNew or{})do if
x(bf)and tostring(bg):sub(1,#bf+4)==bf..".new"then pcall(c.remove,bg)end end
for bg,bf in ipairs(aZ)do if not(aU and aU._keepMarkers)then
pcall(c.remove,B..bf..D)end
if aY[bf]and#aX==0 and not
c.exists(B..bf..".lua")then pcall(aW.start,bf)end end
for bg,bf in ipairs(aV.files or{})do
local bh=tostring(bf):match("^(.*)/[^/]*$")
while bh and select(2,bh:gsub("/",""))>2 do
local bi,bj={},"not a directory"if c.isDirectory(bh)then bi,bj=c.list(bh)end
if bj or#bi>0 then break end;pcall(c.remove,bh)bh=bh:match("^(.*)/[^/]*$")end end;a.forgetModules(aV.files,aZ)local be=c.join(u,aT)
local function ba(bf)
if
c.isDirectory(bf)then local bg=c.list(bf)or{}for bi,bh in ipairs(bg)do local bj=bh:gsub("/$","")if bj~=""then
ba(c.join(bf,bj))end end end;pcall(c.remove,bf)end;ba(be)e[aT]=nil;a.flushCommandCache()
a.syncCriticalBackup()
if d then d.info("pkg","Uninstalled "..aT)end;return true,{running=aX,settings=a_}end;local aa={"/usr/repo","/var/repo"}
local function ab()local aT,aV={},{}local function aW(aZ)
if
aZ and aZ~=""and aZ~="/"and not aV[aZ]then aV[aZ]=true;aT[#aT+1]=aZ end end
if c.mounts then
local a_,aZ=pcall(c.mounts)if a_ and type(aZ)=="table"then
for bb,ba in ipairs(aZ)do aW(ba.mountPoint)end end end;if c.exists("/mnt")then
for a_,aZ in ipairs(c.list("/mnt")or{})do
local ba=aZ:gsub("/$","")if ba~=""then aW("/mnt/"..ba)end end end
local aU,aX={},{}local function aY(aZ)
if aZ and not aX[aZ]then aX[aZ]=true;aU[#aU+1]=aZ end end
for a_,aZ in ipairs(aT)do aY(aZ)
for a_,ba in
ipairs(c.list(aZ)or{})do local bb=ba:gsub("/$","")
if bb~=""and not bb:find("[/\\]")then
local bc=c.join(aZ,bb)
local bd,be=pcall(function()return c.isDirectory(bc)end)if bd and be then aY(bc)end end end end;return aU end
function a.repoRoots()local aT={}for aV,aU in ipairs(aa)do aT[#aT+1]=aU end;for aV,aU in ipairs(ab())do aT[
#aT+1]=aU end;return aT end
function a.listRepo(aT)if type(aT)~=A or aT==""then return{}end
aT=c.normalize(aT)
if not c.exists(aT)or not c.isDirectory(aT)then return{}end;local aU={}local aV=c.list(aT)or{}
for aX,aW in ipairs(aV)do local aY=aW:gsub("/$","")
if
aY~=""then local aZ=c.join(aT,aY)
if c.isDirectory(aZ)then local a_,ba=g(aZ)
if a_ then
aU[#aU+1]={name=a_.name,version=a_.version,description=a_.description,category=
(
type(a_.category)==A and a_.category~="")and a_.category or"misc",author=a_.author,kind=a_.kind,source=ba,dir=aZ,requires=a_.requires,recommends=a_.recommends}end end end end
table.sort(aU,function(aW,aX)
return(aW.name or"")< (aX.name or"")end)return aU end
function a.findInRepos(aT,aU)local aV={}for aX,aW in ipairs(aa)do aV[#aV+1]=aW end
if
type(aU)=="table"then for aX,aW in ipairs(aU)do aV[#aV+1]=aW end end;for aX,aW in ipairs(ab())do aV[#aV+1]=aW end
for aX,aW in ipairs(aV)do
local aY=c.join(aW,aT)
if c.exists(aY)and c.isDirectory(aY)then local aZ=g(aY)if
aZ and aZ.name==aT then return aY,aW end;if aZ and d then
d.warn("pkg","Ignoring '"..
tostring(aT).."' in "..
aW..": manifest name '"..
tostring(aZ.name).."' does not match directory")end end end;return nil end
local function aC(aT,aU)
if type(aT)==A and aT:find("/")then
local aX=c.normalize(aT:gsub("/$",""))local aY=aX:match("[^/]+$")
if
aY and c.exists(aX)and c.isDirectory(aX)then local aZ=g(aX)if aZ and aZ.name==aY then local a_=aX:match(J)if a_==""then a_="/"end;return
a_,aY end;return nil,"not a package directory (or name mismatch): "..
aT end;return nil,"package not found in any repo: "..aT end;local aV,aW=a.findInRepos(aT,aU)if not aV then return nil,
"package not found in any repo: "..tostring(aT)end
return aW,aT end
function a.planByName(aU,aT)aT=aT or{}local aX,aV=aC(aU,aT.extraRoots)
if not aX then return nil,aV end;local aW,aY=a.plan(aX,aV,{extraRoots=aT.extraRoots})if
not aW then return nil,aY end;aW.target=aV;return aW end
function a.installByName(aU,aT)aT=aT or{}local aX,aY=f(aT)if not aX then return false,aY end
local aV,aW=aC(aU,aT.extraRoots)if not aV then return false,aW end;aU=aW
return
a.installWithDeps(aV,aU,{licenseKey=aT.licenseKey,licenseKeys=aT.licenseKeys,session=aT.session,allowUnverified=aT.allowUnverified,allowUnsigned=aT.allowUnsigned,extraRoots=aT.extraRoots,force=aT.force,chooseCopy=aT.chooseCopy,upgradeShared=aT.upgradeShared})end
function a.computeLicenseHash(aT,aU)if type(aT)~=A or type(aU)~=A then
return nil,"package name and key must be strings"end;local aW,aV=pcall(require,F)
if
not aW or not aV or not aV.hash then return nil,"crypto unavailable"end;return aV.hash(aT.."|"..aU)end
function a.listAllAvailable(aT)aT=aT or{}local aV={}local aU={}
local function aW(aX)if not c.exists(aX)or
not c.isDirectory(aX)then return end;for aZ,aY in
ipairs(a.listRepo(aX))do
if not aV[aY.name]then aV[aY.name]=true;aY.root=aX;aU[#aU+1]=aY end end end;for aY,aX in ipairs(aa)do aW(aX)end;for aY,aX in ipairs(ab())do aW(aX)end
if
aT.includeRemote then local aX,aY={},h()
for a_,aZ in ipairs(a.listRemoteAvailable(aT))do
if not aV[aZ.name]then aV[aZ.name],aX[aZ.name]=true,
#aU+1;aU[#aU+1]=aZ elseif aX[aZ.name]and aY.answers(aZ.name)==
aZ.repo then aU[aX[aZ.name]]=aZ end end end;return aU end
function a.listRemoteAvailable(aT)local aU=h()
if not aU or type(aU.search)~=E then return{}end;local aX,aW=pcall(aU.search,aT or{})if
not aX or type(aW)~="table"then return{}end;local aV={}
for aZ,aY in ipairs(aW)do
if type(aY)=="table"and
type(aY.name)==A then
aV[#aV+1]={name=aY.name,version=aY.version,description=aY.description,category=aY.category or"remote",kind=aY.kind,author=aY.author,requires=aY.requires,recommends=aY.recommends,repo=aY.repo,remote=true}end end;return aV end
function a.installFromFloppy(aT)aT=aT or{}local aX,aY=f(aT)if not aX then return false,aY end
local aZ=(
type(aT.confirm)==E)and aT.confirm or function()return false end;local aW={}local aU={}local aV={}
for bb,ba in ipairs(ab())do for bb,bc in ipairs(a.listRepo(ba))do
aV[#aV+1]={name=bc.name,dir=bc.dir,mount=ba}end end;local a_=#aV
for bb,ba in ipairs(aV)do
if aZ(ba.name,ba.dir,bb,a_)then
local bc,bd=a.installByName(ba.name,{extraRoots={ba.mount},session=aT.session,allowUnverified=aT.allowUnverified,allowUnsigned=aT.allowUnsigned,force=aT.force})if bc then aW[#aW+1]=ba.name else
aU[#aU+1]=ba.name.." ("..tostring(bd)..")"end else
aU[#aU+1]=ba.name.." (declined)"end end;return true,{installed=aW,skipped=aU}end
function a.runInstaller(aT)pcall(require,"io")
local aW,aU=pcall(require,"shell.pkgpicker")
if not aW or type(aU)~="table"or not aU.run then return false,
"picker unavailable: "..tostring(aU)end;local aX,aV,aY=pcall(aU.run,aT)if not aX then
return false,"installer error: "..tostring(aV)end;if aV==false then return false,
aY or"no installable packages found"end;return true,
type(aV)=="table"and aV or nil end;local aD={[Y]=true}
function a.exportDisk(aT,aU)aU=aU or{}local bc,bd=f(aU)
if not bc then return false,bd end
if type(aT)~=A or aT==""then return false,"invalid target directory"end;aT=c.normalize(aT)
if not aT then return false,"invalid target path"end
local be={"/","/tos","/etc","/var","/usr","/home","/root","/public","/init.lua","/bios.lua"}for bi,bh in ipairs(be)do
if aT==bh or aT:sub(1,#bh+1)==bh.."/"then return false,
"refusing to export into a system path: "..aT end end
if not
c.exists(aT)or not c.isDirectory(aT)then return false,
"target does not exist or is not a directory: "..aT end;local aW=nil
if type(aU.only)=="table"and#aU.only>0 then aW={}for bi,bh in
ipairs(aU.only)do aW[bh]=true end end;local aX,aY,aV,ba={},0,{},0;local bf,bb=pcall(require,F)local aZ=
bf and type(bb)=="table"and bb.hash or nil
local function bg(bi,bh)
local bj,bk={},true;for bl,bm in pairs(bh)do
if bl=="fileMap"or
(type(bl)==A and bl:sub(1,1)=="_")then bk=false else bj[bl]=bm end end
for bm,bl in
ipairs(aZ and
type(bh.hashes)=="table"and bh.files or{})do
if bh.hashes[bl]and y(bh,bl)then local bn={}
for bo,bp in pairs(bj.hashes)do bn[bo]=bp end;bn[bl]=aZ(c.readFile(bl)or"")
bj.hashes,bk=bn,false;aV[#aV+1]=bi..
": "..bl.." goes as you have it, not as it was shipped"end end;return bk and bh or bj end;local a_={}for bh in pairs(e)do a_[#a_+1]=bh end;table.sort(a_)
for bi,bh in
ipairs(a_)do local bj=e[bh]
if not aD[bh]and(not aW or aW[bh])then ba=ba+1
local bl=c.join(aT,bh)local bk=bg(bh,bj)local bm,bn=k.saveFile(c,c.join(bl,I),bk)
if not bm then
aV[#
aV+1]=bh..": manifest write failed ("..tostring(bn)..")"else local bo=true
for bi,bp in ipairs(bj.files or{})do local bq,br=c.readFile(bp)
if not bq then
aV[#aV+1]=
bh..
(c.exists(bp)and
(": cannot read installed file "..bp..
": "..tostring(br or"read failed"))or
(": missing installed file "..bp))bo=false else local bs,bu=c.writeFile(c.join(bl,bp),bq)
local bt=aZ and
type(bk.hashes)=="table"and bk.hashes[bp]
if bs and bt and aZ(bq)~=bt then
aV[#aV+1]=bh..
": "..
bp..
" has been changed since it was "..
"installed, so the copy on this disk will be refused (upgrade it with --force ".."to get the shipped one back)"bo=false elseif not bs then aV[#aV+1]=bh..": write "..
bp.." ("..tostring(bu)..")"
bo=false else aY=aY+1 end end end;if bo then aX[#aX+1]=bh end end end end
if aW then
for bh in pairs(aW)do if not e[bh]then
aV[#aV+1]=bh..": not installed (skipped)"elseif aD[bh]then
aV[#aV+1]=bh..": is the OS core, not an add-on (skipped)"end end end
if ba==0 then return false,
#aV>0 and table.concat(aV,"; ")or"no add-ons are installed on this machine"end
do
local bh={"-- Optional Utilities set manifest — generated by `pkg make-disk`.","return {","  set = \"optional-utilities\",","  disks = 1,","  packages = {"}
for bl,bk in ipairs(aX)do local bm=e[bk]or{}local bn,bo={},{}
for bl,bp in ipairs(bm.requires or{})do local bq=(
type(bp)=="table")and bp.name or
tostring(bp):match("^(%S+)")if bq then
bn[#bn+1]=string.format("%q",bq)end end;for bl,bp in ipairs(bm.recommends or{})do
bo[#bo+1]=string.format("%q",tostring(bp))end
bh[#bh+1]=string.format("    [%q] = { disk = 1, version = %q, category = %q, kind = %q,",bk,tostring(
bm.version or"?"),tostring(bm.category or"misc"),tostring(bm.kind or"?"))
bh[#bh+1]=string.format("      description = %q,",tostring(bm.description or""))
bh[#bh+1]=string.format("      requires = { %s }, recommends = { %s } },",table.concat(bn,", "),table.concat(bo,", "))end;bh[#bh+1]="  },"bh[#bh+1]="}"bh[#bh+1]=""
local bi,bj=c.writeFile(c.join(aT,"optutil-set.lua"),table.concat(bh,"\n"))
if not bi then aV[#aV+1]="optutil-set.lua: "..tostring(bj)end end
do
local bh=table.concat({"TOS Optional Utilities","","Insert this disk on a TOS machine and run, as admin:","","    pkg install","","That opens the picker: tick what you want, press Enter.","","Non-interactive (scripts):","    pkg install <name> [<name>...]","    pkg install --all --yes",""},"\n")local bi,bj=c.writeFile(c.join(aT,"README.txt"),bh)
if
not bi then aV[#aV+1]="README.txt: "..tostring(bj)end end;if d then
d.info("pkg",string.format("Exported %d package(s), %d file(s) to %s",#aX,aY,aT))end
return true,{packages=aX,files=aY,problems=aV,target=aT}end;a.DEFAULT_REPO_ROOTS=aa;a._loadAnyManifest=g
function h()
local aU,aT=pcall(require,"kernel.pkgremote")if not aU or type(aT)~="table"then
return nil,"remote package support unavailable"end;if aT.init then
pcall(aT.init,{log=d,validRepoHint=aG,compareVersion=a.compareVersion,noted=b.repoNotes})end;return aT end;function a.knownRepos()local aT=h()if not aT or not aT.known then return{}end;return
aT.known()end
function a.forgetRepo(aT,aU)
local aW,aX=f(aU)if not aW then return false,aX end;local aV,aY=h()if not aV then return false,aY end;return
aV.forget(aT)end
local function j()local aU,aT=pcall(require,G)if not aU or not aT then
return nil,"signature support unavailable"end
aT.init({fs=c,serialize=k,log=d})return aT end
function a.trustList()local aT=j()if not aT then return{}end;return aT.listKeys()end
function a.trustAdd(aT,aU,aV)local aX,aY=f(aV)if not aX then return false,aY end;local aW,aZ=j()
if not aW then return false,aZ end;return aW.addKey(aT,aU)end
function a.trustRemove(aT,aU)local aW,aX=f(aU)if not aW then return false,aX end;local aV,aY=j()if not aV then
return false,aY end;return aV.removeKey(aT)end
function a.trustRequire(aT,aU)local aW,aX=f(aU)if not aW then return false,aX end;local aV,aY=j()if not aV then
return false,aY end;return aV.setRequireSignature(aT)end;function a.trustRequired()local aT=j()if not aT then return false end
return aT.requiresSignature()end
function a.discoveredPolicy()local aT=j()if not aT or not
aT.discoveredPolicy then return"off"end;return
aT.discoveredPolicy()end
function a.trustDiscovered(aT,aU)local aW,aX=f(aU)if not aW then return false,aX end;local aV,aY=j()if not aV then
return false,aY end;return aV.setDiscoveredPolicy(aT)end
function a.checkSignature(aT)
if type(aT)~=A or aT==""then return nil,"invalid directory"end;local aU,aW=j()if not aU then return nil,aW end
local aV,aX,aY,aZ=g(c.normalize(aT))
if not aV then return nil,V..aT..": "..tostring(aX)end;return aU.verifyManifest(aY,aZ),aV end
function a.signPackage(aU,aV,aT)aT=aT or{}local aY,aZ=f(aT)if not aY then return nil,aZ end;local aW,a_=j()if not aW then return nil,
a_ end;if type(aU)~=A or aU==""then
return nil,"invalid directory"end;local ba,bb,bc=g(c.normalize(aU))
if
not ba then return nil,V..aU..": "..tostring(bb)end;local aX,bd=aW.seedFromPassphrase(aV,aT.signer)
if not aX then return nil,bd end;return
aW.signManifest(bc,aX,{signer=aW.normalizeLabel(aT.signer)})end
function a.signingKey(aT,aU)local aV,aZ=j()if not aV then return nil,aZ end
local aW,a_=aV.seedFromPassphrase(aT,aU)if not aW then return nil,a_ end
local ba,aX=pcall(require,"kernel.ed25519")
if not ba or not aX then return nil,"ed25519 support unavailable"end;local aY=aX.publickey(aW)
if not aY then return nil,"cannot derive the key"end;return aV.binToHex(aY)end
function a.repos()local aT=h()if not aT then return{}end;return aT.repos()end
function a.addRepo(aT,aU,aV,aW)local aY,aZ=f(aW)if not aY then return false,aZ end;local aX,a_=h()
if not aX then return false,a_ end;return aX.addRepo(aT,aU,aV)end
function a.removeRepo(aT,aU)local aW,aX=f(aU)if not aW then return false,aX end;local aV,aY=h()if not aV then
return false,aY end;return aV.removeRepo(aT)end
function a.searchRemote(aT)local aU=h()if not aU then return{}end;return aU.search(aT)end;local aE,aF=8,16;local function n(aT)
return
(tostring(aT):gsub("%s*%[E%-%d%d%d ERR_[%w_]+%]","")).."  [E-603 ERR_PKG_DEPENDENCY]"end
local function aS(aT)
if
type(aT)=="table"then return aT.name,aT.version,aT.optional==true end;if type(aT)==A then local aU,aV=aT:match("^(%S+)%s+(.+)$")
if aU then return aU,aV,false end;return aT,nil,false end end
function a.installRemote(aT,aU)aU=aU or{}local bm,bn=f(aU)if not bm then return false,bn end;local aV,bo=h()if
not aV then return false,bo end;_(aU)
if e[aT]then return false,
aT.." "..
tostring(e[aT].version)..
" is already installed. `pkg upgrade "..aT.."` takes a newer one"end;local function bd(bt)local bu={}for bv,bw in pairs(aU)do bu[bv]=bw end
for bv,bw in pairs(bt)do bu[bv]=bw end;return bu end
local a_=a.discoveredPolicy()local aW="  [E-606 ERR_PKG_UNTRUSTED_SOURCE]"
local function bp(bt,bu,bw,bx,bv,bz)local bC=j()
local bA="'"..bt.."' is only in an unconfigured repo ("..
tostring(bv)..")"if not bC then return false,
bA..", and signatures cannot be checked here"..aW end
local by=bC.verifyManifest(bw,bx)if by.state==Z then return true end
if by.state=="invalid"then return false,
bA..
", and its signature does not verify ("..tostring(by.reason)..")"..aW end
if by.state~=N then return false,
bA..", and it is unsigned. An unsigned package installs only from a "..
"repo an admin added (pkg repo add)"..aW end;local bD="pkg trust add <name> "..tostring(by.key)
local bE=
a.outsideSandbox(bu)or
(bu.kind=="driver"and"a driver, which reaches raw hardware")or nil
if bE then
return false,
bA..
". It runs outside the sandbox ("..bE..
"), and ".."its key ("..
tostring(by.fingerprint)..
") is not trusted here: trust it first, ".."with  "..bD..aW end
if a_~="tofu"or type(aU.confirmKey)~=E then
return false,
bA..
", and its key ("..

tostring(by.fingerprint)..") is not trusted "..
"here"..
(a_~="tofu"and
(" (pkg trust discovered is "..a_..")")or"")..". To trust it:  "..bD..aW end
local bB=aU.confirmKey({name=bt,repo=bv,by=bz,kind=bu.kind,key=by.key,fingerprint=by.fingerprint,signer=by.signer})if type(bB)~=A or bB==""then
return false,"not installed: the key of '"..
bt.."' ("..tostring(by.fingerprint)..
") was not trusted"..aW end
local bF,bG=a.trustAdd(bB,by.key,aU)
if not bF then return false,
"could not trust the key of '"..bt.."': "..tostring(bG)..aW end;if d then
d.info("pkg","Trusted key "..
tostring(by.fingerprint).." as '"..
bB.."' (first use, for '"..bt.."' from "..
tostring(bv)..")")end
return true end;local ba,aY,bi={},{},{}local bj,bb={},{}local function bc()
for bu,bt in ipairs(ba)do aV.cleanup(bt.dir)end end
local function be(bt,bx,bv,bw,bz,by,bu)if bi[bt]then return true end
local bD=bw and
("dependency '"..
tostring(bt).."' of '"..bw.."': ")or""if bx>aE then return false,
n(bD.."dependencies nest deeper than "..aE)end;if#ba>=aF then
return false,n(
"the fetch would bring in more than "..aF.." packages")end;bi[bt]=true
local function bH(bL)return

(not bv or a.satisfiesConstraint(bL or
"0.0.0",bv))and(not bu or
a.compareVersion(bL or"0.0.0",bu.version or"0.0.0")>0)end
local bE=bu and{wants=bH,key=l(bu)}or{hints=bz,discoveredPolicy=a_,wants=bH,key=by}local bC,bF,bA=aV.fetch(bt,bd(bE))
if bC and bA.passed then local bO,bO,bM,bN=g(bC)
local bL=j()
if
not bL or q(bL.verifyManifest(bM,bN))~=bA.signer then
if d then
d.warn("pkg","repo '"..
tostring(bA.repo).."' says it has a newer '"..
bt.."' by the same publisher, and it is not; taking the one in '"..
bA.passed.."'")end;aV.cleanup(bC)aV.disbelieve(bA.repo,bt)
bE.repo=bA.passed;bC,bF,bA=aV.fetch(bt,bd(bE))end end
if not bC then
if bw then return false,
n(bD..tostring(bF)..
" (if you have it on a disk, `pkg install "..tostring(bt).."` it first)")end;return false,bF end;local bI={name=bt,dir=bC,meta=bA,expectKey=by}ba[#ba+1]=bI
local bB,bK,bG,bJ=g(bC)
if type(bB)~="table"then return false,bD.."no readable manifest"end;if bB.name~=bt then
return false,bD..
"repo "..tostring(bA and bA.repo)..
" sent '"..tostring(bB.name)..
"' when it was asked for '"..bt.."'"end
if bA and
bA.discovered then local bM,bL=bp(bt,bB,bG,bJ,bA.discovered,bw)if not bM then return false,bw and
n(bD..bL)or bL end end
if bu and l(bu)and p(bG)~=l(bu)then return false,
n(bD..
"the copy in "..
tostring(bA and bA.repo).." is signed by another key than the installed one")end;bj[bt],bb[bt]={m=bB,dir=bC,path=bG},bu
if bv and not
a.satisfiesConstraint(bB.version or"0.0.0",bv)then return false,
n(bD.."needs "..
bv..", and the repo has "..tostring(
bB.version or"no version"))end
for bK,bL in
ipairs(type(bB.requires)=="table"and bB.requires or{})do local bN,bM,bO=aS(bL)
if bN and not bO then local bP=s(bN)
if bP then
if
bM and not
a.satisfiesConstraint(bP.version or"0.0.0",bM)and not bb[bP.name]then local bQ,bR=be(bP.name,bx+1,bM,bt,nil,nil,bP)
if not bQ then
return false,
n((
"'%s' needs %s %s, and %s is installed; no repo an admin added ".."has one to take its place (%s). If a disk does, `pkg upgrade %s` first"):format(bt,bN,bM,tostring(
bP.version or"?"),tostring(bR),bP.name))end end else local bQ=
type(bL)=="table"and type(bL.repos)=="table"and bL.repos or nil;local bR=

type(bL)=="table"and type(bL.key)==A and bL.key:lower()or nil
local bS,bT=be(bN,bx+1,bM,bt,bQ,bR)if not bS then return false,bT end end end end;aY[#aY+1]=bI;return true end;local bq,br=be(aT,0)if not bq then bc()return false,br end;local bk={}for bt,bu in ipairs(aY)do
bk[bt]=bu.name end;local aZ=aB(bk,bj,bb)
for bu,bt in ipairs(aY)do aZ.expectKey[bt.name]=
bt.expectKey or aZ.expectKey[bt.name]end
if#aZ.contradictions>0 and not aU.force then bc()return false,
n(
"refusing to fetch '"..
aT.."': "..a.describeContradictions(aZ.contradictions))end;local bs,bf,bl=ak(aZ,nil,aT,bd({_verb="fetch"}))
if not bs then
bc()return false,bl and bl~=aT and n(bf)or bf end;local bg,aX,bh={},nil,{}
for bu,bt in ipairs(aY)do for bu,bv in ipairs(aV.behind(bt.name))do
bv.name=bt.name;bh[#bh+1]=bv end
if d then
d.info("pkg","Installed '"..

tostring(bt.name)..
"' from "..

(
bt.meta and bt.meta.discovered and(tostring(bt.meta.discovered)..
", a repo nobody configured")or
("repo '"..tostring(bt.meta and bt.meta.repo).."'")).. (
bt.name~=aT and(" as a dependency of '"..aT.."'")or""))end
if bt.name==aT then aX=bt.meta elseif not bb[bt.name]then bg[#bg+1]=bt.name end end;bc()aX=aX or{}aX.dependencies,aX.upgraded,aX.behind=bg,bf.upgraded,bh;return true,
aX end end