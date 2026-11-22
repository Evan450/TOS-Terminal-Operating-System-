
local bq,br,bs,aM,aX,aY,aZ,a_,as="^%s*(.-)%s*$","^[%w%.]+$","drowsy","files[","function","number","requires[","service","string"local ar={}local ba,aC,aD,aI,ay
local bb={"kernel.pkgops","kernel.pkgsign","kernel.ed25519","kernel.sha512","kernel.pkgremote"}local aw="/var/pkg/installed"local aN="/etc/critical.bak"local au=nil;local at=nil;local aE=nil
local ax=nil;local av={}local bH=2;local bt=3
local bc=require("kernel.policyload")("pkg")
local function aO(a)if not ax then return true end;local b=
(type(a)=="table"and a.session)or nil;if not b and ax.currentSession then
b=ax.currentSession()end;if not b then
return false,"Insufficient privileges: admin required"end;if bc.isAdmin(b)then return true end;return
false,"Insufficient privileges: admin required"end
local function bu(a)
local b=(type(a)=="table"and a.session)or nil
if not b and ax and ax.currentSession then b=ax.currentSession()end
if type(b)=="table"and
(b.isKernel or(tonumber(b.tier)or 0)>=3)then return true end;return false,"Insufficient privileges: root required"end;local bd="/usr/lib/selftest/"
local function bv(a)if
type(a)~="table"or type(a.files)~="table"then return false end;for c,b in ipairs(a.files)do
if type(b)==as and b:lower():sub(1,
#bd)==bd then return true end end;return false end
local function be(a,b)local d=bv(a)if
type(a)~="table"or(a.kind~=a_ and not d)then return true end;if not ax then return true end
local c=(
type(b)=="table"and b.session)or nil
if not c and ax.currentSession then c=ax.currentSession()end;if c and c.isKernel then return true end;if c and type(c.tier)==aY and
c.tier>=bt then return true end
if a.kind~=a_ then return false,

"this package installs a boot self-test check, which runs inside the ".."kernel when the battery is armed; only root may install one"end
return false,
"installing a service package runs its code as root at boot; ".."only root may install a service (this one runs outside the package sandbox)"end;ar._serviceInstallGate=be
local bf={app=true,command=true,program=true,lib=true,service=true,runtime=true,driver=true,theme=true}
local function aP(a)if type(a)~=as then return false end
if a==""or#a>64 then return false end;if a=="."or a==".."then return false end;if#a==1 then return
a:match("^[%w]$")~=nil end;return
a:match("^[%w][%w%-]*[%w]$")~=nil end
local function aQ(a)if type(a)~=as then return true end
if a:find("\0",1,true)then return true end;if a:find("\\",1,true)then return true end;for b in a:gmatch("[^/]+")do if
b=="."or b==".."then return true end end;return false end
local function bw(a)
if a:find("//",1,true)or a:sub(-1)=="/"then return false end
for b in a:gmatch("[^/]+")do if
not b:match("^[%w_%.%+%-]+$")or b:sub(-1)=="."then return false end end;return true end
local function aK(a)return(tostring(a):lower())end;local aR={"/usr/","/var/pkg/"}
local bx={"/var/pkg/installed","/var/pkg/secrets","/var/pkg/remote"}
local function bg(a)local b=aK(a)for d,c in ipairs(bx)do
if b==c or b:sub(1,#c+1)==c.."/"then return true end end;return false end
local function bh(a)if type(a)~=as or a==""then return false end
if bg(a)then return false end
for c,b in ipairs(aR)do if a:sub(1,#b)==b and#a>#b then return true end end;return false end
local by={["10-discoveryd"]=true,["20-chatrelay"]=true,["20-fileshare"]=true,["20-rshd"]=true}
local bz={["tos"]=true,["boot"]=true,["pkg_trust"]=true,["pkg_caps"]=true,["pkg-repos"]=true,["component_caps"]=true,["netfs-exports"]=true,["kiosk"]=true,["menu"]=true,["keys"]=true,["jbod"]=true,["chat-groups"]=true}
local function bi(a)if type(a)~=as then return false end
local b=a:match("^/etc/rc%.d/([%w_%-]+)%.lua$")if b then return not by[b:lower()]end
local c=a:match("^/etc/([%w_%-]+)%.cfg$")if c then return not bz[c:lower()]end;return false end
local function bA(a)return type(a)==as and a~=""and#a<=32 and
a:match("^[%w%.%-]+$")~=nil end;local bj=4
local function bk(a)if type(a)~=as or#a>200 then return false end
local c,b=a:match("^https?://([%w%.%-]+)(.*)$")
if not c or c:sub(1,1)=="."or c:sub(1,1)=="-"or
c:find("..",1,true)then return false end;local d,e=b:match("^:(%d+)(.*)$")
if d then if#d>5 then return false end;b=e end;if b==""then return true end;if not b:match("^/[%w%-%._~/%%+]*$")then
return false end;for f in b:gmatch("[^/]+")do
if f=="."or f==".."then return false end end;return true end
function ar.repoHints(a)local b,c={},{}
local function d(e)if type(e)~="table"then return end
for g,f in ipairs(e)do local h=type(f)==as and
(f:gsub("/+$",""))or nil;if
h and not c[h]then c[h]=true;b[#b+1]=h end end end;if type(a)~="table"then return b end;d(a.repos)
for f,e in
ipairs(type(a.requires)==
"table"and a.requires or{})do if type(e)=="table"then d(e.repos)end end;return b end
local function aS(a)
if type(a)~="table"then return false,"manifest is not a table"end;if not aP(a.name)then
return false,"invalid name: "..tostring(a.name)end
if not bA(a.version)then return false,"invalid version: "..
tostring(a.version)end;if not bf[a.kind]then
return false,"invalid kind: "..tostring(a.kind)end;if type(a.files)~="table"then return false,
"missing files array"end
for d,c in ipairs(a.files)do if
type(c)~=as or c:sub(1,1)~="/"then return false,
aM..d.."] is not an absolute path"end;if aQ(c)then
return false,
aM..d.."] contains an unsafe path segment"end
if not bw(c)then return false,
aM..d..
"] must use only letters, digits and _ . + - "..
"with no empty segment or trailing dot (got "..c..")"end
if bg(c)then
return false,aM..
d.."] is the package manager's own space ("..
c.."): installed manifests, package secrets and remote staging are not a package's to write"end
if not bh(c)and not(a.kind==a_ and bi(c))then
return
false,aM..
d.."] must be under "..
table.concat(aR," or ").." (service packages may also write /etc/rc.d/<f>.lua and /etc/<name>.cfg) (got "..c..
")"end end
if a.fileMap~=nil then if type(a.fileMap)~="table"then
return false,"fileMap must be a table if present"end;local c={}
for e,d in ipairs(a.files)do c[d]=true end
for e,d in pairs(a.fileMap)do if type(e)~=as or type(d)~=as then return false,
"fileMap entries must be string -> string"end;if not
c[e]then
return false,"fileMap names a target not in files[]: "..e end
if d==""or d:sub(1,1)=="/"then return false,
"fileMap source must be a relative path: "..d end;if aQ(d)then
return false,"fileMap source contains an unsafe path segment: "..d end end end;if a.lua~=nil and
(type(a.lua)~=as or not a.lua:match("^%d+%.%d+$"))then
return false,'lua must be a Lua version like "5.3" if present'end
if
a.tos~=nil and
(type(a.tos)~=as or not a.tos:match("^%s*[<>=~%^]*%s*%d"))then
return false,'tos must be a version constraint like ">=1.5.0" if present'end
if a.hashes~=nil then if type(a.hashes)~="table"then
return false,"hashes must be a table if present"end
for d,c in pairs(a.hashes)do
if
type(d)~=as or
type(c)~=as or#c~=64 or c:find("[^%x]")then return false,
"hashes['"..tostring(d).."'] is not a 64-hex digest"end end end
if a.critical~=nil then if type(a.critical)~="table"then
return false,"critical must be an array if present"end;for d,c in ipairs(a.critical)do
if type(c)~=as or
c:sub(1,1)~="/"or aQ(c)then return false,"critical["..
d.."] is not a safe absolute path"end end end
if a.commands~=nil and type(a.commands)~="table"then return false,
"commands must be a table if present"end
if a.requires~=nil and type(a.requires)~="table"then return false,
"requires must be an array if present"end
if type(a.requires)=="table"then
for d,c in ipairs(a.requires)do
if type(c)=="table"and
c.key~=nil then
if type(c.key)~=as or#c.key~=64 or
c.key:find("[^%x]")then return false,
aZ..d.."].key is not a 64-hex public key"end
if type(c.name)~=as or c.name==""then return false,aZ..
d.."] pins a key but names no package"end end end end
local function b(c,d)if c==nil then return true end;if type(c)~="table"then return false,
d.." must be an array of repo URLs"end;local e=0
for f,g in pairs(c)do e=
e+1;if type(f)~=aY or not bk(g)then
return false,d.."["..
tostring(f).."] is not an http(s) repo URL"end end;if e>bj then
return false,d.." names more than "..bj.." repos"end;return true end
do local c,d=b(a.repos,"repos")if not c then return false,d end
for f,e in
ipairs(
type(a.requires)=="table"and a.requires or{})do
if type(e)=="table"and e.repos~=nil then if
type(e.name)~=as or e.name==""then
return false,aZ..f.."] names repos but no package"end
local g,h=b(e.repos,aZ..f.."].repos")if not g then return false,h end end end end
if a.recommends~=nil then
if type(a.recommends)~="table"then return false,
"recommends must be an array of package names if present"end;for d,c in ipairs(a.recommends)do
if type(c)~=as or c==""then return false,"recommends["..
d.."] is not a package name"end end end
if a.conflicts~=nil then
if type(a.conflicts)~="table"then return false,
"conflicts must be an array of package names if present"end
for e,d in ipairs(a.conflicts)do
if type(d)~=as or d==""then return false,"conflicts["..
e.."] is not a package name"end;if d==a.name then
return false,"conflicts["..e.."] lists the package itself"end end end
if a.handles~=nil then
if
type(a.handles)~="table"or#a.handles>8 then return false,"handles must be an array of at most 8 entries if present"end;local c=0;for d in
pairs(type(a.commands)=="table"and a.commands or{})do c=c+1 end
for e,d in ipairs(a.handles)do
local f="handles["..e.."]"
if
type(d)~="table"or type(d.ext)~="table"or#d.ext==0 or#d.ext>8 then return false,
f..".ext must list 1 to 8 extensions"end
for h,g in ipairs(d.ext)do
if type(g)~=as or not g:match("^[%w]+$")or
#g>8 then return false,
f.." names an extension that is not 1-8 letters or digits"end end
if d.as~=nil and d.as~="native"and d.as~="open"then return false,f..
'.as must be "native" or "open"'end
if d.markers~=nil then
if
type(d.markers)~="table"or#d.markers==0 or#d.markers>8 then return false,
f..".markers must list 1 to 8 line prefixes"end;if d.as=="native"then
return false,f.." has markers, so it is not the package's own format"end
for h,g in ipairs(d.markers)do
if
type(g)~=as or#g<2 or#g>24 or g:find("[%c]")then return false,f..
" has a marker that is not 2-24 plain characters"end end end
if d.cmd~=nil then
if
type(d.cmd)~=as or type(a.commands)~="table"or not a.commands[d.cmd]then return false,f..
".cmd is not one of the package's commands"end elseif c~=1 then return false,
f.." names no cmd, and the package has "..c.." commands"end end end
if
a.capabilities~=nil and type(a.capabilities)~="table"then return false,"capabilities must be an array if present"end
if a.screen~=nil then if type(a.screen)~="table"then
return false,"screen must be a table { width=, height= } if present"end
local c,d=a.screen.width,a.screen.height;if type(c)~=aY or c<1 or c~=math.floor(c)or
type(d)~=aY or d<1 or
d~=math.floor(d)then
return false,"screen.width/height must be positive integers"end;if
a.screen.mode~=nil and a.screen.mode~="exact"and
a.screen.mode~="min"then
return false,"screen.mode must be 'exact' or 'min'"end end
if a.provides~=nil then if type(a.provides)~="table"then
return false,"provides must be an array if present"end;for c,d in ipairs(a.provides)do
if not aP(d)then return false,
"provides["..c.."] is not a valid name"end end end
if a.license~=nil then if type(a.license)~="table"then
return false,"license must be a table if present"end
if a.license.requireKey~=nil and
type(a.license.requireKey)~="boolean"then return false,
"license.requireKey must be boolean"end
if a.license.keys~=nil then if type(a.license.keys)~="table"then return false,
"license.keys must be an array"end;for d,c in
ipairs(a.license.keys)do
if type(c)~=as or#c~=64 or c:find("[^%x]")then return false,"license.keys["..d..
"] is not a 64-hex digest"end end end end;return true end
function ar.parseCap(a)if type(a)~=as then return nil,"not a string"end
a=a:match(bq)if a==""then return nil,"empty"end;local c=a:find(":",1,true)
if not c then if
a:match(br)then return{facet=a}end;return nil,"invalid facet: "..a end;local b=a:sub(1,c-1)local d=a:sub(c+1)if b==""then
return nil,"empty facet before ':'"end;if not b:match(br)then
return nil,"invalid facet: "..b end
if d==""then return nil,"empty scope after ':'"end;return{facet=b,scope=d}end
function ar.init(a)au=a.fs;at=a.log;ax=a.users;aE=require("kernel.serialize")if aC then
aC=false
for b,c in pairs(aI)do if rawget(ar,b)==c then rawset(ar,b,nil)end end end;if not au then
return false,"fs module required"end
if not au.exists(aw)then
local b,c=au.makeDirectory(aw)if not b and at then
at.warn("pkg","Could not create "..aw..": "..tostring(c))end end;ar.scan()if at then local b=0;for c in pairs(av)do b=b+1 end
at.info("pkg","Package manager initialized ("..b..
" installed)")end;return true end
function ar.scan()for c in pairs(av)do av[c]=nil end
if not au.exists(aw)then return 0 end;local b=au.list(aw)or{}local a=0
for d,c in ipairs(b)do local e=c:gsub("/$","")
if e~=""and
aP(e)then local g=au.join(aw,e,"package.lua")
local f,h=aE.loadFile(au,g)
if type(f)=="table"then local i,j=aS(f)
if i then if f.name==e then av[f.name]=f;a=a+1 elseif at then
at.warn("pkg",
"Manifest name '"..f.name.."' does not match dir '"..e.."'")end elseif at then
at.warn("pkg",
"Invalid manifest at "..g..": "..tostring(j))end elseif h and at then
at.warn("pkg","Failed to load "..g..": "..tostring(h))end end end;return a end
function ar.list()local a={}for c,b in pairs(av)do
a[#a+1]={name=b.name,version=b.version,kind=b.kind,description=b.description,enabled=ar.isEnabled(c)}end
table.sort(a,function(c,d)return c.name<
d.name end)return a end;function ar.info(a)return av[a]end
function ar.isEnabled(a)if not av[a]then return false end
local b=au.join(aw,a,"state")if not au.exists(b)then return true end;local c=au.readFile(b)if not c then return
true end;return c:sub(1,1)~="d"end
function ar.setEnabled(a,b,c)local d,e=aO(c)if not d then return false,e end;if not av[a]then return false,
"not installed: "..a end
local f=au.join(aw,a,"state")return au.writeFile(f,b and"e"or"d")end
function ar.commands()local a={}
for c,b in pairs(av)do
if
ar.isEnabled(c)and type(b.commands)=="table"then for d,e in pairs(b.commands)do
if type(d)==as and type(e)==as then a[d]=e end end end end;return a end
function ar.ownerOfCommand(a)if type(a)~=as then return nil end;for b,c in pairs(av)do
if
type(c.commands)=="table"and type(c.commands[a])==as and
ar.isEnabled(b)then return b end end;return nil end;local az={}local bB=2;local bC=48*1024;local aA,aF={},0;local aG={}local function bD()
local b,a=pcall(require,"computer")
return
b and type(a)=="table"and type(a.freeMemory)==aX and a.freeMemory()<bC end
local function bE(a)local b={}for c in
pairs(az)do b[#b+1]=c end;if#b<=a then return end
table.sort(b,function(c,d)return(aA[c]or 0)> (
aA[d]or 0)end)for c=a+1,#b do az[b[c]]=nil;aA[b[c]]=nil end end;local bl=bc.PKG_RUN_CAPS;local bm="/etc/pkg_caps.cfg"local aL={}local aB={}local aT=false
local function bn()
if aT then return end;aT=true;if
not au or not au.exists or not au.exists(bm)then return end;local b=au.readFile(bm)
if not b or#b==0 or
#b>8192 then if at then
at.warn("pkg","pkg_caps.cfg unreadable or oversized — overrides NOT in force")end;return end;local d=aE or require("kernel.serialize")
local e,a=pcall(d.decode,b,{maxBytes=8192})
if not e or type(a)~="table"then if at then
at.warn("pkg","pkg_caps.cfg did not decode — overrides NOT in force")end;return end;local function c(g)
return type(g)==as and#g<=64 and g:match(br)~=nil end;if type(a.allow)=="table"then
for h,g in
ipairs(a.allow)do if c(g)and g~="legacy"then aL[g]=true end end end
if
type(a.deny)=="table"then
for f,g in pairs(a.deny)do if
type(f)==as and#f<=64 and type(g)=="table"then local h=aB[f]or{}
for j,i in ipairs(g)do if c(i)then h[i]=true end end;aB[f]=h end end end end
function ar.runCaps()local a={}for b in pairs(bl)do a[b]=true end;return a end
function ar.reloadCapConfig()aL,aB,aT={},{},false;bn()return aL,aB end
function ar.capAllowed(b,a)if type(a)~=as then return false,"invalid facet"end;bn()local c=(
aB["*"]and aB["*"][a])or
(b and aB[b]and aB[b][a])if c then
return false,"denied by /etc/pkg_caps.cfg"end;if bl[a]then return true end
if aL[a]then return true end;return false,"not a package-grantable capability"end
local function bo(a,b)local c={}
if type(b.capabilities)=="table"then
for e,d in ipairs(b.capabilities)do
local f=ar.parseCap(d)
if f and f.facet then local g,h=ar.capAllowed(a,f.facet)
if g then c[f.facet]=true
if
f.facet=="ipc"and f.scope then c["ipc:"..f.scope]=true end elseif at then
at.warn("pkg","capability '"..f.facet..
"' refused for "..a..": "..tostring(h))end end end end;return c end
function ar.capsForFile(a)local b=ar.ownerOfFile(a)if b and ar.isEnabled(b)then
return bo(b,av[b]),b end;return nil end
function ar.ownerOfFile(a)if type(a)~=as or a==""then return nil end
local b=aK(au.normalize and
au.normalize(a)or a)for d,c in pairs(av)do
if type(c.files)=="table"then for f,e in ipairs(c.files)do if
type(e)==as and aK(e)==b then return d end end end end
return nil end
function ar.noteServiceStarted(a,b)local d=aO(b)if not d then return nil end;if type(a)~=as or not
a:match("^[%w_%-%.]+$")then return nil end;local c=ar.ownerOfFile(
"/etc/rc.d/"..a..".lua")if not c or
ar.isEnabled(c)then return nil end
if ar.setEnabled(c,true,b)then return c end;return nil end
function ar.serviceStems(a)local c,b=av[a],{}
for e,d in
ipairs(
type(c)=="table"and type(c.files)=="table"and c.files or{})do
local f=type(d)==as and d:match("^/etc/rc%.d/([^/]+)%.lua$")if f then b[#b+1]=f end end;table.sort(b)return b end;local aU={}
function ar.audit(a,b,c)local e,f=bu(c)if not e then return false,f end;local d=av[a]
if not d then return false,
"not installed: "..tostring(a)end;if d.kind==a_ or d.kind=="driver"then
return false,"a "..d.kind..
" runs outside the sandbox, so there is nothing to audit"end;if b then aG[a]=aG[a]or
{uses={}}else aG[a]=nil end;az[a]=nil
aA[a]=nil;if at then
pcall(at.warn,"pkg",
(b and"AUDIT on for "or"AUDIT off for ")..a..
(b and": it runs with every auditable capability until reboot"or""))end;return
true end
function ar.auditReport(a)local c=aG[a]if not c then return nil end;local b={}
for d,e in pairs(c.uses)do
local f,g=d:match("^(%S+) (.+)$")b[#b+1]={cap=f,name=g,count=e}end
table.sort(b,function(d,e)if d.cap~=e.cap then return d.cap<e.cap end;return
d.name<e.name end)return b end;function ar.audited()local a={}for b in pairs(aG)do a[#a+1]=b end;table.sort(a)
return a end;local function aJ(a,b)aU[a]=b
if at then at.warn("pkg","cannot load "..a..
": "..b)end;return nil end
local function bF(a,c,b)if az[a]then aF=aF+1
aA[a]=aF;return az[a]end
bE(bD()and 0 or(bB-1))
if not au.exists(b)then return aJ(a,b.." is missing")end;local i=au.readFile(b)if not i then
return aJ(a,b.." cannot be read")end;local g=bo(a,c)
local l,d=pcall(require,"kernel.sandbox")
if not l or not d or not d.build then return
aJ(a,"the sandbox would not load: "..tostring(d))end;local h;local f=aG[a]
if f and d.buildAudit then
h=d.buildAudit({caps=g,pkgName=a},function(o,p)local q=o.." "..p;local r=f.uses[q]==
nil;f.uses[q]=(f.uses[q]or 0)+1;if
r and at then
pcall(at.warn,"pkg","AUDIT "..a.." used "..
p..", which needs '"..o.."' and is not declared")end end)else h=d.build({caps=g,pkgName=a})end;local j,m=load(i,"=pkg:"..a,"t",h)if not j then
return aJ(a,tostring(m))end;local n,e=pcall(j)if not n or type(e)~="table"then return
aJ(a,tostring(e))end;local k={}
for p,o in
pairs(e.commands or{})do
if type(o)==aX then
k[p]=function(...)local u,t=pcall(require,"kernel.process")
local q=
(u and t and t.current)and t.current()or nil;if not q then return o(...)end;local v=q.caps;q.caps=g
local s=table.pack(pcall(o,...))q.caps=v;if not s[1]then error(s[2],0)end
return table.unpack(s,2,s.n)end end end;e.commands=k;aU[a]=nil;az[a]=e;aF=aF+1;aA[a]=aF;return e end;local aV=true
function ar.setDispatchEnabled(a)aV=a and true or false end;function ar.dispatchEnabled()return aV end
function ar.getCommand(a)if not aV then return nil end;if type(a)~=
as then return nil end
for c,b in pairs(av)do
if type(b.commands)=="table"then
local d=b.commands[a]
if type(d)==as and ar.isEnabled(c)then local e=bF(c,b,d)if
e and type(e.commands)==
"table"and type(e.commands[a])==aX then return e.commands[a]end end end end;return nil end
function ar.commandFailure(a)local b=ar.ownerOfCommand(a)if b then return
aU[b]or"its entry has no such command"end;return nil end
function ar.getCommandScreen(a)if type(a)~=as then return nil end
for c,b in pairs(av)do
if

type(b.commands)=="table"and b.commands[a]~=nil and
type(b.screen)=="table"and ar.isEnabled(c)then return
{width=b.screen.width,height=b.screen.height,mode=b.screen.mode or"exact"}end end;return nil end
function ar.getCommandFullscreen(a)if type(a)~=as then return false end;for c,b in pairs(av)do
if
type(b.commands)==
"table"and b.commands[a]~=nil and ar.isEnabled(c)then return b.fullscreen==true end end;return false end;local bG={drowsy=true,always=true,freeze=true}
function ar.getCommandBackground(a)if type(a)~=as then
return bs end
for c,b in pairs(av)do
if type(b.commands)=="table"and
b.commands[a]~=nil and ar.isEnabled(c)then
local d=b.background;if type(d)==as and bG[d]then return d end;return bs end end;return bs end
function ar.flushCommandCache(a)if a then az[a]=nil;aA[a]=nil else az={}aA={}end end
function ar.capabilities(a)local b=av[a]if
not b or type(b.capabilities)~="table"then return{}end;local c={}
for e,d in ipairs(b.capabilities)do
local f,g=ar.parseCap(d)if f then c[#c+1]=f elseif at then
at.warn("pkg","Bad capability '"..tostring(d)..
"' in "..a..": "..tostring(g))end end;return c end
local function aH(a)if type(a)~=as then return nil end
local c,d=a:match("^([%d%.]+)%-?(.*)$")if not c then return nil end;local b={}for e in c:gmatch("[^%.]+")do
b[#b+1]=tonumber(e)or 0 end;return b,d end
function ar.compareVersion(c,d)local e,a=aH(c)local f,b=aH(d)if not e or not f then return 0 end;local g=math.max(#e,#
f)for h=1,g do local i,j=e[h]or 0,f[h]or 0;if i<j then return-1 end;if i>j then
return 1 end end;if a==""and b==""then
return 0 end;if a==""then return 1 end;if b==""then return-1 end
if a<b then return-1 end;if a>b then return 1 end;return 0 end
function ar.satisfiesConstraint(b,a)if not a or a==""then return true end;a=a:match(bq)
local c,d=a:match("^(>=?)(.+)$")if not c then c,d=a:match("^(<=?)(.+)$")end;if not c then
c,d=a:match("^(==?)(.+)$")end
if not c then c,d=a:match("^(%^)(.+)$")end;if not c then c,d=a:match("^(~)(.+)$")end
if not c then c="=="d=a end;d=d:match(bq)local e=ar.compareVersion(b,d)
if c==">"then return e>0 end;if c==">="then return e>=0 end;if c=="<"then return e<0 end
if c=="<="then return e<=0 end;if c=="="or c=="=="then return e==0 end
if c=="^"then
if e<0 then return false end;local f=aH(b)local g=aH(d)if not f or not g then return false end;return(f[1]or 0)== (
g[1]or 0)end
if c=="~"then if e<0 then return false end;local f=aH(b)local g=aH(d)
if not f or not g then return false end;return
(f[1]or 0)== (g[1]or 0)and(f[2]or 0)== (g[2]or 0)end;return false end
local function aW(a)if av[a]then return av[a]end;for c,b in pairs(av)do
if type(b.provides)=="table"then for c,d in
ipairs(b.provides)do if d==a then return b end end end end;return nil end
function ar.checkRequires(a)local c=av[a]if not c then return false,{a}end;if
type(c.requires)~="table"then return true,{}end;local b={}
for e,d in ipairs(c.requires)do local g,f,h
if
type(d)=="table"then g=d.name;f=d.version;h=d.optional elseif type(d)==as then
local i,j=d:match("^(%S+)%s+(.+)$")if i then g,f=i,j else g,f=d,nil end;h=false end
if g then local i=aW(g)
if not i then if not h then b[#b+1]=g..
(f and(" ("..f..")")or"")end elseif f then if not ar.satisfiesConstraint(
i.version or"0.0.0",f)then
b[#b+1]=g..
" "..f..
" (have "..
(i.version or"?").." via ".. (i.name or"?")..")"end end end end;return#b==0,b end
function ar.resolveInstallOrder(b,a)local d={}local e={}local c={}
local function f(i,j,k)if c[i]then return true end;if e[i]then return false,
"dependency cycle through "..i end;local l=a(i,j,k)if not l then return false,
"unknown package: "..i end;e[i]=true
if
type(l.requires)=="table"then
for n,j in ipairs(l.requires)do local o,p
if type(j)=="table"then
o,p=j.name,j.optional elseif type(j)==as then o=j:match("^(%S+)")end;if o then
if not aW(o)and not(p and not a(o,j,i))then
local q,r=f(o,j,i)if not q then return false,r end end end end end;e[i]=nil;c[i]=true
local m=(l.name and l.name~="")and l.name or i;if not c[m]or m==i then c[m]=true;d[#d+1]=m end;return true end;local g,h=f(b)if not g then return nil,h end;return d end
function ar.criticalFiles()local b={}local a={}
for d,c in pairs(av)do
if type(c.critical)=="table"then for d,e in
ipairs(c.critical)do
if type(e)==as and not b[e]then b[e]=true;a[#a+1]=e end end end end;table.sort(a)return a end
function ar.syncCriticalBackup()local a=ar.criticalFiles()if#a==0 then
return false,"no critical files declared by any package"end;local b=aE.loadFile(au,aN)
if type(b)==
"table"and#b==#a then local e=true
for f=1,#a do if b[f]~=a[f]then e=false;break end end;if e then return true,"already in sync"end end;local c,d=aE.saveFile(au,aN,a)
if c and at then
at.info("pkg","Critical-files backup updated: "..
#a.." entries")elseif not c and at then
at.warn("pkg","Failed to update critical backup: "..tostring(d))end;return c,d end;ar.PKG_ROOT=aw;ar.CRITICAL_BACKUP=aN;ar.VALID_KINDS=bf
ar._validateManifest=aS;ar._isUnderPkgWriteRoot=bh;ar._isServiceEtcTarget=bi;ar.PKG_WRITE_ROOTS=aR
aD={}
for a in
([[
DEFAULT_REPO_ROOTS _loadAnyManifest _protectedTargetRefusal _signGate
_verificationGate addRepo checkSignature compact computeLicenseHash
describeConflicts describeContradictions discoveredPolicy expand exportDisk
findConflicts findInRepos foreignDefaultCaps forgetModules forgetRepo
install installByName installFromFloppy installRemote installWithDeps
knownRepos listAllAvailable listRemoteAvailable listRepo outdated plan
planByName removeRepo repoRoots repos runInstaller runtimeRefusal
searchRemote signPackage signingKey trustAdd trustDiscovered trustList
trustRemove trustRequire trustRequired uninstall upgrade upgradeRemote
verifyLicenseKey
]]):gmatch("%S+")do aD[a]=true end;ar._OPS_NAMES=aD
local bp=
(debug and debug.getinfo and
(debug.getinfo(1,"S").source or""):match("^@(.*[/\\])"))or nil
function ba()ay={}
for e,d in ipairs(bb)do ay[d]=package.loaded[d]~=nil end
ay.field=package.loaded["kernel.curve25519field"]~=nil;local b,a=pcall(require,"kernel.pkgops")
if not b and bp and
tostring(a):find("not found",1,true)then
local d=loadfile(bp.."pkgops.lua")if d then b,a=pcall(d)end end;if not b or type(a)~=aX then
error(tostring(a or"kernel.pkgops did not load"),0)end;local c={}for d in pairs(aD)do
c[d]=rawget(ar,d)end
a(ar,{PKG_ROOT=aw,adminGate=aO,findProvider=aW,serviceInstallGate=be,targetKey=aK,validRepoHint=bk,validateManifest=aS,fs=au,log=at,serialize=aE,installed=av})aI={}for d in pairs(aD)do
if c[d]~=nil then rawset(ar,d,c[d])else aI[d]=rawget(ar,d)end end;aC=true end
function ar.release()if not aC then return false end;for a,b in pairs(aI or{})do if rawget(ar,a)==b then
rawset(ar,a,nil)end end;aI,aC=nil,false;for b,a in
ipairs(bb)do
if not(ay and ay[a])then package.loaded[a]=nil end end
if
package.loaded["kernel.x25519"]==nil and not(ay and ay.field)then package.loaded["kernel.curve25519field"]=
nil end;ay=nil;return true end
setmetatable(ar,{__index=function(b,a)if not aD[a]or aC then return nil end;local c,d=pcall(ba)if c then return
rawget(b,a)end;if a:match("^[%u_]+$")then return nil end
return function()
return false,
"the package manager's operations could not load: "..tostring(d)end end})
do local a=rawget(_G,"_TOS")
if a and a.fs and not au then if a.pkgDispatchDisabled then
ar.setDispatchEnabled(false)end
if
pcall(ar.init,{fs=a.fs,log=a.logObj,event=a.event,users=a.users})then pcall(ar.syncCriticalBackup)end end end;return ar