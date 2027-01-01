
local bn,bo,bp,aL,bq,br,aW,bs,ar="^%s*(.-)%s*$","^[%w%.]+$","drowsy","files[","function","number","requires[","service","string"local aq={}local aX,aB,aC,aH,aw,aY
local aZ={"kernel.pkgops","kernel.pkgsign","kernel.ed25519","kernel.sha512","kernel.pkgremote"}local av="/var/pkg/installed"local aM="/etc/critical.bak"local au=nil;local as=nil;local aD=nil
local ax=nil;local at={}local bF=2
local a_=require("kernel.policyload")("pkg")
local function aN(a)if not ax then return true end;local b=
(type(a)=="table"and a.session)or nil;if not b and ax.currentSession then
b=ax.currentSession()end;if not b then
return false,"Insufficient privileges: admin required"end;if a_.isAdmin(b)then return true end;return
false,"Insufficient privileges: admin required"end
local function bt(a)
local b=(type(a)=="table"and a.session)or nil
if not b and ax and ax.currentSession then b=ax.currentSession()end
if type(b)=="table"and
(b.isKernel or(tonumber(b.tier)or 0)>=3)then return true end;return false,"Insufficient privileges: root required"end
local ba={app=true,command=true,program=true,lib=true,service=true,runtime=true,driver=true,theme=true}
local function aO(a)if type(a)~=ar then return false end
if a==""or#a>64 then return false end;if a=="."or a==".."then return false end;if#a==1 then return
a:match("^[%w]$")~=nil end;return
a:match("^[%w][%w%-]*[%w]$")~=nil end
local function aP(a)if type(a)~=ar then return true end
if a:find("\0",1,true)then return true end;if a:find("\\",1,true)then return true end;for b in a:gmatch("[^/]+")do if
b=="."or b==".."then return true end end;return false end
local function bu(a)
if a:find("//",1,true)or a:sub(-1)=="/"then return false end
for b in a:gmatch("[^/]+")do if
not b:match("^[%w_%.%+%-]+$")or b:sub(-1)=="."then return false end end;return true end
local function aJ(a)return(tostring(a):lower())end;local aQ={"/usr/","/var/pkg/"}
local bv={"/var/pkg/installed","/var/pkg/secrets","/var/pkg/remote","/var/pkg/archive","/var/pkg/undo","/var/pkg/known-repos.cfg","/usr/repo"}
local function bb(a)local b=aJ(a)for d,c in ipairs(bv)do
if b==c or b:sub(1,#c+1)==c.."/"then return true end end;return false end
local function bc(a)if type(a)~=ar or a==""then return false end
if bb(a)then return false end
for c,b in ipairs(aQ)do if a:sub(1,#b)==b and#a>#b then return true end end;return false end
local bw={["10-discoveryd"]=true,["20-chatrelay"]=true,["20-fileshare"]=true,["20-rshd"]=true}
local bx={["tos"]=true,["boot"]=true,["pkg_trust"]=true,["pkg_caps"]=true,["pkg-repos"]=true,["component_caps"]=true,["netfs-exports"]=true,["kiosk"]=true,["menu"]=true,["keys"]=true,["jbod"]=true,["chat-groups"]=true}
local function bd(a)if type(a)~=ar then return false end
local b=a:match("^/etc/rc%.d/([%w_%-]+)%.lua$")if b then return not bw[b:lower()]end
local c=a:match("^/etc/([%w_%-]+)%.cfg$")if c then return not bx[c:lower()]end;return false end
local function by(a)return type(a)==ar and a~=""and#a<=32 and
a:match("^[%w%.%-]+$")~=nil end;local be=4
local function bf(a)if type(a)~=ar or#a>200 then return false end
local c,b=a:match("^https?://([%w%.%-]+)(.*)$")
if not c or c:sub(1,1)=="."or c:sub(1,1)=="-"or
c:find("..",1,true)then return false end;local d,e=b:match("^:(%d+)(.*)$")
if d then if#d>5 then return false end;b=e end;if b==""then return true end;if not b:match("^/[%w%-%._~/%%+]*$")then
return false end;for f in b:gmatch("[^/]+")do
if f=="."or f==".."then return false end end;return true end
function aq.repoHints(a)local b,c={},{}
local function d(e)if type(e)~="table"then return end
for g,f in ipairs(e)do local h=type(f)==ar and
(f:gsub("/+$",""))or nil;if
h and not c[h]then c[h]=true;b[#b+1]=h end end end;if type(a)~="table"then return b end;d(a.repos)
for f,e in
ipairs(type(a.requires)==
"table"and a.requires or{})do if type(e)=="table"then d(e.repos)end end;return b end
local function aR(a)
if type(a)~="table"then return false,"manifest is not a table"end;if not aO(a.name)then
return false,"invalid name: "..tostring(a.name)end
if not by(a.version)then return false,"invalid version: "..
tostring(a.version)end;if not ba[a.kind]then
return false,"invalid kind: "..tostring(a.kind)end;if type(a.files)~="table"then return false,
"missing files array"end
for d,c in ipairs(a.files)do if
type(c)~=ar or c:sub(1,1)~="/"then return false,
aL..d.."] is not an absolute path"end;if aP(c)then
return false,
aL..d.."] contains an unsafe path segment"end
if not bu(c)then return false,
aL..d..
"] must use only letters, digits and _ . + - "..
"with no empty segment or trailing dot (got "..c..")"end
if bb(c)then
return false,
aL..
d..
"] is the package manager's own space ("..
c.."): installed manifests, secrets, archives, remote staging and the local repo "..
"are not a package's to write"end
if not bc(c)and not(a.kind==bs and bd(c))then
return
false,aL..
d.."] must be under "..
table.concat(aQ," or ").." (service packages may also write /etc/rc.d/<f>.lua and /etc/<name>.cfg) (got "..c..
")"end end
if a.fileMap~=nil then if type(a.fileMap)~="table"then
return false,"fileMap must be a table if present"end;local c={}
for e,d in ipairs(a.files)do c[d]=true end
for e,d in pairs(a.fileMap)do if type(e)~=ar or type(d)~=ar then return false,
"fileMap entries must be string -> string"end;if not
c[e]then
return false,"fileMap names a target not in files[]: "..e end
if d==""or d:sub(1,1)=="/"then return false,
"fileMap source must be a relative path: "..d end;if aP(d)then
return false,"fileMap source contains an unsafe path segment: "..d end end end;if a.lua~=nil and
(type(a.lua)~=ar or not a.lua:match("^%d+%.%d+$"))then
return false,'lua must be a Lua version like "5.3" if present'end
if
a.tos~=nil and
(type(a.tos)~=ar or not a.tos:match("^%s*[<>=~%^]*%s*%d"))then
return false,'tos must be a version constraint like ">=1.5.0" if present'end
if a.hashes~=nil then if type(a.hashes)~="table"then
return false,"hashes must be a table if present"end
for d,c in pairs(a.hashes)do
if
type(d)~=ar or
type(c)~=ar or#c~=64 or c:find("[^%x]")then return false,
"hashes['"..tostring(d).."'] is not a 64-hex digest"end end end
if a.critical~=nil then if type(a.critical)~="table"then
return false,"critical must be an array if present"end;for d,c in ipairs(a.critical)do
if type(c)~=ar or
c:sub(1,1)~="/"or aP(c)then return false,"critical["..
d.."] is not a safe absolute path"end end end
if a.commands~=nil and type(a.commands)~="table"then return false,
"commands must be a table if present"end
if a.requires~=nil and type(a.requires)~="table"then return false,
"requires must be an array if present"end
if type(a.requires)=="table"then
for d,c in ipairs(a.requires)do
if type(c)=="table"and
c.key~=nil then
if type(c.key)~=ar or#c.key~=64 or
c.key:find("[^%x]")then return false,
aW..d.."].key is not a 64-hex public key"end
if type(c.name)~=ar or c.name==""then return false,aW..
d.."] pins a key but names no package"end end end end
local function b(c,d)if c==nil then return true end;if type(c)~="table"then return false,
d.." must be an array of repo URLs"end;local e=0
for f,g in pairs(c)do e=
e+1;if type(f)~=br or not bf(g)then
return false,d.."["..
tostring(f).."] is not an http(s) repo URL"end end;if e>be then
return false,d.." names more than "..be.." repos"end;return true end
do local c,d=b(a.repos,"repos")if not c then return false,d end
for f,e in
ipairs(
type(a.requires)=="table"and a.requires or{})do
if type(e)=="table"and e.repos~=nil then if
type(e.name)~=ar or e.name==""then
return false,aW..f.."] names repos but no package"end
local g,h=b(e.repos,aW..f.."].repos")if not g then return false,h end end end end
if a.recommends~=nil then
if type(a.recommends)~="table"then return false,
"recommends must be an array of package names if present"end;for d,c in ipairs(a.recommends)do
if type(c)~=ar or c==""then return false,"recommends["..
d.."] is not a package name"end end end
if a.conflicts~=nil then
if type(a.conflicts)~="table"then return false,
"conflicts must be an array of package names if present"end
for e,d in ipairs(a.conflicts)do
if type(d)~=ar or d==""then return false,"conflicts["..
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
if type(g)~=ar or not g:match("^[%w]+$")or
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
type(g)~=ar or#g<2 or#g>24 or g:find("[%c]")then return false,f..
" has a marker that is not 2-24 plain characters"end end end
if d.cmd~=nil then
if
type(d.cmd)~=ar or type(a.commands)~="table"or not a.commands[d.cmd]then return false,f..
".cmd is not one of the package's commands"end elseif c~=1 then return false,
f.." names no cmd, and the package has "..c.." commands"end end end
if
a.capabilities~=nil and type(a.capabilities)~="table"then return false,"capabilities must be an array if present"end
if a.screen~=nil then if type(a.screen)~="table"then
return false,"screen must be a table { width=, height= } if present"end
local c,d=a.screen.width,a.screen.height;if type(c)~=br or c<1 or c~=math.floor(c)or
type(d)~=br or d<1 or
d~=math.floor(d)then
return false,"screen.width/height must be positive integers"end;if
a.screen.mode~=nil and a.screen.mode~="exact"and
a.screen.mode~="min"then
return false,"screen.mode must be 'exact' or 'min'"end end
if a.provides~=nil then if type(a.provides)~="table"then
return false,"provides must be an array if present"end;for c,d in ipairs(a.provides)do
if not aO(d)then return false,
"provides["..c.."] is not a valid name"end end end
if a.license~=nil then if type(a.license)~="table"then
return false,"license must be a table if present"end
if a.license.requireKey~=nil and
type(a.license.requireKey)~="boolean"then return false,
"license.requireKey must be boolean"end
if a.license.keys~=nil then if type(a.license.keys)~="table"then return false,
"license.keys must be an array"end;for d,c in
ipairs(a.license.keys)do
if type(c)~=ar or#c~=64 or c:find("[^%x]")then return false,"license.keys["..d..
"] is not a 64-hex digest"end end end end;return true end
function aq.parseCap(a)if type(a)~=ar then return nil,"not a string"end
a=a:match(bn)if a==""then return nil,"empty"end;local c=a:find(":",1,true)
if not c then if
a:match(bo)then return{facet=a}end;return nil,"invalid facet: "..a end;local b=a:sub(1,c-1)local d=a:sub(c+1)if b==""then
return nil,"empty facet before ':'"end;if not b:match(bo)then
return nil,"invalid facet: "..b end
if d==""then return nil,"empty scope after ':'"end;return{facet=b,scope=d}end
function aq.init(a)au=a.fs;as=a.log;ax=a.users;aD=require("kernel.serialize")if aB then
aB=false
for b,c in pairs(aH)do if rawget(aq,b)==c then rawset(aq,b,nil)end end end;if not au then
return false,"fs module required"end
if not au.exists(av)then
local b,c=au.makeDirectory(av)if not b and as then
as.warn("pkg","Could not create "..av..": "..tostring(c))end end;aq.scan()if as then local b=0;for c in pairs(at)do b=b+1 end
as.info("pkg","Package manager initialized ("..b..
" installed)")end;return true end
function aq.scan()for c in pairs(at)do at[c]=nil end
if not au.exists(av)then return 0 end;local b=au.list(av)or{}local a=0
for d,c in ipairs(b)do local e=c:gsub("/$","")
if e~=""and
aO(e)then local g=au.join(av,e,"package.lua")
local f,h=aD.loadFile(au,g)
if type(f)=="table"then local i,j=aR(f)
if i then if f.name==e then at[f.name]=f;a=a+1 elseif as then
as.warn("pkg",
"Manifest name '"..f.name.."' does not match dir '"..e.."'")end elseif as then
as.warn("pkg",
"Invalid manifest at "..g..": "..tostring(j))end elseif h and as then
as.warn("pkg","Failed to load "..g..": "..tostring(h))end end end;return a end
function aq.list()local a={}for c,b in pairs(at)do
a[#a+1]={name=b.name,version=b.version,kind=b.kind,description=b.description,enabled=aq.isEnabled(c)}end
table.sort(a,function(c,d)return c.name<
d.name end)return a end;function aq.info(a)return at[a]end
function aq.isEnabled(a)if not at[a]then return false end
local b=au.join(av,a,"state")if not au.exists(b)then return true end;local c=au.readFile(b)if not c then return
true end;return c:sub(1,1)~="d"end
function aq.setEnabled(a,b,c)local d,e=aN(c)if not d then return false,e end;if not at[a]then return false,
"not installed: "..a end
local f=au.join(av,a,"state")return au.writeFile(f,b and"e"or"d")end
function aq.commands()local a={}
for c,b in pairs(at)do
if
aq.isEnabled(c)and type(b.commands)=="table"then for d,e in pairs(b.commands)do
if type(d)==ar and type(e)==ar then a[d]=e end end end end;return a end
function aq.ownerOfCommand(a)if type(a)~=ar then return nil end;for b,c in pairs(at)do
if
type(c.commands)=="table"and type(c.commands[a])==ar and
aq.isEnabled(b)then return b end end;return nil end
function aq.switchedOffCommand(a)if type(a)~=ar then return nil end
for b,c in pairs(at)do
if
type(c.commands)=="table"and type(c.commands[a])==ar and not
aq.isEnabled(b)then
local d=
type(c.service)=="table"and c.service.defaultState=="disabled"and
aq.serviceStems(b)[1]return b,
d and("service start "..d)or("pkg enable "..b)end end;return nil end;local ay={}local bz=2;local bg=48*1024;local az,aE={},0;local aF={}
local function bA()
local a=package.loaded["kernel.hal"]return a and a.freeMemory(bg)<bg end
local function bB(a)local b={}for c in pairs(ay)do b[#b+1]=c end;if#b<=a then return end
table.sort(b,function(c,d)return(az[c]or
0)> (az[d]or 0)end)for c=a+1,#b do ay[b[c]]=nil;az[b[c]]=nil end end;local bh=a_.PKG_RUN_CAPS;local bi="/etc/pkg_caps.cfg"local aK={}local aA={}local aS=false
local function bj()
if aS then return end;aS=true;if
not au or not au.exists or not au.exists(bi)then return end;local b=au.readFile(bi)
if not b or#b==0 or
#b>8192 then if as then
as.warn("pkg","pkg_caps.cfg unreadable or oversized — overrides NOT in force")end;return end;local d=aD or require("kernel.serialize")
local e,a=pcall(d.decode,b,{maxBytes=8192})
if not e or type(a)~="table"then if as then
as.warn("pkg","pkg_caps.cfg did not decode — overrides NOT in force")end;return end;local function c(g)
return type(g)==ar and#g<=64 and g:match(bo)~=nil end;if type(a.allow)=="table"then
for h,g in
ipairs(a.allow)do if c(g)and g~="legacy"then aK[g]=true end end end
if
type(a.deny)=="table"then
for f,g in pairs(a.deny)do if
type(f)==ar and#f<=64 and type(g)=="table"then local h=aA[f]or{}
for j,i in ipairs(g)do if c(i)then h[i]=true end end;aA[f]=h end end end end
function aq.runCaps()local a={}for b in pairs(bh)do a[b]=true end;return a end
function aq.reloadCapConfig()aK,aA,aS={},{},false;bj()return aK,aA end
function aq.capAllowed(b,a)if type(a)~=ar then return false,"invalid facet"end;bj()local c=(
aA["*"]and aA["*"][a])or
(b and aA[b]and aA[b][a])if c then
return false,"denied by /etc/pkg_caps.cfg"end;if bh[a]then return true end
if aK[a]then return true end;return false,"not a package-grantable capability"end
local function bk(a,b)local c={}
if type(b.capabilities)=="table"then
for e,d in ipairs(b.capabilities)do
local f=aq.parseCap(d)
if f and f.facet then local g,h=aq.capAllowed(a,f.facet)
if g then c[f.facet]=true
if
f.facet=="ipc"and f.scope then c["ipc:"..f.scope]=true end elseif as then
as.warn("pkg","capability '"..f.facet..
"' refused for "..a..": "..tostring(h))end end end end;return c end
function aq.capsForFile(a)local b=aq.ownerOfFile(a)if b and aq.isEnabled(b)then
return bk(b,at[b]),b end;return nil end
function aq.ownerOfFile(a)if type(a)~=ar or a==""then return nil end
local b=aJ(au.normalize and
au.normalize(a)or a)for d,c in pairs(at)do
if type(c.files)=="table"then for f,e in ipairs(c.files)do if
type(e)==ar and aJ(e)==b then return d end end end end
return nil end
function aq.noteServiceStarted(a,b)local d=aN(b)if not d then return nil end;if type(a)~=ar or not
a:match("^[%w_%-%.]+$")then return nil end;local c=aq.ownerOfFile(
"/etc/rc.d/"..a..".lua")if not c or
aq.isEnabled(c)then return nil end
if aq.setEnabled(c,true,b)then return c end;return nil end
function aq.serviceStems(a)local c,b=at[a],{}
for e,d in
ipairs(
type(c)=="table"and type(c.files)=="table"and c.files or{})do
local f=type(d)==ar and d:match("^/etc/rc%.d/([^/]+)%.lua$")if f then b[#b+1]=f end end;table.sort(b)return b end;local aT={}
function aq.audit(a,b,c)local e,f=bt(c)if not e then return false,f end;local d=at[a]
if not d then return false,
"not installed: "..tostring(a)end;if d.kind==bs or d.kind=="driver"then
return false,"a "..d.kind..
" runs outside the sandbox, so there is nothing to audit"end;if b then aF[a]=aF[a]or
{uses={}}else aF[a]=nil end;ay[a]=nil
az[a]=nil;if as then
pcall(as.warn,"pkg",
(b and"AUDIT on for "or"AUDIT off for ")..a..
(b and": it runs with every auditable capability until reboot"or""))end;return
true end
function aq.auditReport(a)local c=aF[a]if not c then return nil end;local b={}
for d,e in pairs(c.uses)do
local f,g=d:match("^(%S+) (.+)$")b[#b+1]={cap=f,name=g,count=e}end
table.sort(b,function(d,e)if d.cap~=e.cap then return d.cap<e.cap end;return
d.name<e.name end)return b end;function aq.audited()local a={}for b in pairs(aF)do a[#a+1]=b end;table.sort(a)
return a end;local function aI(a,b)aT[a]=b
if as then as.warn("pkg","cannot load "..a..
": "..b)end;return nil end
local function bC(a,b,c)if ay[a]then aE=aE+1
az[a]=aE;return ay[a]end
bB(bA()and 0 or(bz-1))
if not au.exists(c)then return aI(a,c.." is missing")end;local i=au.readFile(c)if not i then
return aI(a,c.." cannot be read")end;local g=bk(a,b)
local m,d=pcall(require,"kernel.sandbox")
if not m or not d or not d.build then return
aI(a,"the sandbox would not load: "..tostring(d))end;local h;local j=b.cooperative==true or
(b.cooperative==nil and b.kind==bs)local f=aF[a]
if f and
d.buildAudit then
h=d.buildAudit({caps=g,pkgName=a,liveCwd=true,cooperative=j},function(p,q)local r=p.." "..q
local s=f.uses[r]==nil;f.uses[r]=(f.uses[r]or 0)+1;if s and as then
pcall(as.warn,"pkg","AUDIT "..a..
" used "..
q..", which needs '"..p.."' and is not declared")end end)else
h=d.build({caps=g,pkgName=a,liveCwd=true,cooperative=j})end;local k,n=d.load(i,"=pkg:"..a,h)if not k then
return aI(a,tostring(n))end;local o,e=pcall(k)if not o or type(e)~="table"then return
aI(a,tostring(e))end;local l={}
for q,p in
pairs(e.commands or{})do
if type(p)==bq then
l[q]=function(...)local v,u=pcall(require,"kernel.process")
local s=
(v and u and u.current)and u.current()or nil;if not s then return p(...)end;local w=s.caps;s.caps=g
local t=table.pack(pcall(p,...))s.caps=w;if not t[1]then error(t[2],0)end
return table.unpack(t,2,t.n)end end end;e.commands=l;aT[a]=nil;ay[a]=e;aE=aE+1;az[a]=aE;return e end;local aU=true
function aq.setDispatchEnabled(a)aU=a and true or false end;function aq.dispatchEnabled()return aU end
local function bD(a,b)
return
function(...)
local f,e=pcall(require,"kernel.process")
local c=f and type(e)=="table"and e.current and e.current()if not c then return a(...)end;local g=c.cwd;c.cwd=b
local d=table.pack(pcall(a,...))c.cwd=g;if not d[1]then error(d[2],0)end
return table.unpack(d,2,d.n)end end
function aq.getCommand(a,b)if not aU then return nil end;if type(a)~=ar then return nil end
for d,c in
pairs(at)do
if type(c.commands)=="table"then local e=c.commands[a]
if type(e)==ar and
aq.isEnabled(d)then local f=bC(d,c,e)
if
f and type(f.commands)=="table"and type(f.commands[a])==bq then return b and
bD(f.commands[a],b)or f.commands[a]end end end end;return nil end
function aq.commandFailure(a)local b=aq.ownerOfCommand(a)if b then return
aT[b]or"its entry has no such command"end;return nil end
function aq.getCommandScreen(a)if type(a)~=ar then return nil end
for c,b in pairs(at)do
if

type(b.commands)=="table"and b.commands[a]~=nil and
type(b.screen)=="table"and aq.isEnabled(c)then return
{width=b.screen.width,height=b.screen.height,mode=b.screen.mode or"exact"}end end;return nil end
function aq.getCommandFullscreen(a)if type(a)~=ar then return false end;for c,b in pairs(at)do
if
type(b.commands)==
"table"and b.commands[a]~=nil and aq.isEnabled(c)then return b.fullscreen==true end end;return false end;local bE={drowsy=true,always=true,freeze=true}
function aq.getCommandBackground(a)if type(a)~=ar then
return bp end
for c,b in pairs(at)do
if type(b.commands)=="table"and
b.commands[a]~=nil and aq.isEnabled(c)then
local d=b.background;if type(d)==ar and bE[d]then return d end;return bp end end;return bp end
function aq.flushCommandCache(a)if a then ay[a]=nil;az[a]=nil else ay={}az={}end end
function aq.capabilities(a)local b=at[a]if
not b or type(b.capabilities)~="table"then return{}end;local c={}
for e,d in ipairs(b.capabilities)do
local f,g=aq.parseCap(d)if f then c[#c+1]=f elseif as then
as.warn("pkg","Bad capability '"..tostring(d)..
"' in "..a..": "..tostring(g))end end;return c end
local function aG(a)if type(a)~=ar then return nil end
local c,d=a:match("^([%d%.]+)%-?(.*)$")if not c then return nil end;local b={}for e in c:gmatch("[^%.]+")do
b[#b+1]=tonumber(e)or 0 end;return b,d end
function aq.compareVersion(c,d)local e,a=aG(c)local f,b=aG(d)if not e or not f then return 0 end;local g=math.max(#e,#
f)for h=1,g do local i,j=e[h]or 0,f[h]or 0;if i<j then return-1 end;if i>j then
return 1 end end;if a==""and b==""then
return 0 end;if a==""then return 1 end;if b==""then return-1 end
if a<b then return-1 end;if a>b then return 1 end;return 0 end
function aq.satisfiesConstraint(b,a)if not a or a==""then return true end;a=a:match(bn)
local c,d=a:match("^(>=?)(.+)$")if not c then c,d=a:match("^(<=?)(.+)$")end;if not c then
c,d=a:match("^(==?)(.+)$")end
if not c then c,d=a:match("^(%^)(.+)$")end;if not c then c,d=a:match("^(~)(.+)$")end
if not c then c="=="d=a end;d=d:match(bn)local e=aq.compareVersion(b,d)
if c==">"then return e>0 end;if c==">="then return e>=0 end;if c=="<"then return e<0 end
if c=="<="then return e<=0 end;if c=="="or c=="=="then return e==0 end
if c=="^"then
if e<0 then return false end;local f=aG(b)local g=aG(d)if not f or not g then return false end;return(f[1]or 0)== (
g[1]or 0)end
if c=="~"then if e<0 then return false end;local f=aG(b)local g=aG(d)
if not f or not g then return false end;return
(f[1]or 0)== (g[1]or 0)and(f[2]or 0)== (g[2]or 0)end;return false end
local function aV(a)if at[a]then return at[a]end;for c,b in pairs(at)do
if type(b.provides)=="table"then for c,d in
ipairs(b.provides)do if d==a then return b end end end end;return nil end
function aq.checkRequires(a)local c=at[a]if not c then return false,{a}end;if
type(c.requires)~="table"then return true,{}end;local b={}
for e,d in ipairs(c.requires)do local g,f,h
if
type(d)=="table"then g=d.name;f=d.version;h=d.optional elseif type(d)==ar then
local i,j=d:match("^(%S+)%s+(.+)$")if i then g,f=i,j else g,f=d,nil end;h=false end
if g then local i=aV(g)
if not i then if not h then b[#b+1]=g..
(f and(" ("..f..")")or"")end elseif f then if not aq.satisfiesConstraint(
i.version or"0.0.0",f)then
b[#b+1]=g..
" "..f..
" (have "..
(i.version or"?").." via ".. (i.name or"?")..")"end end end end;return#b==0,b end
function aq.resolveInstallOrder(c,a,b)local e={}local f={}local d={}
local function g(j,k,l)if d[j]then return true end;if f[j]then return false,
"dependency cycle through "..j end;local n=a(j,k,l)if not n then return false,
"unknown package: "..j end;f[j]=true
if
type(n.requires)=="table"then
for m,k in ipairs(n.requires)do local p,q
if type(k)=="table"then
p,q=k.name,k.optional elseif type(k)==ar then p=k:match("^(%S+)")end
if p then local r=aV(p)local s=r and b and b[r.name]
if s or not r and not
(q and not a(p,k,j))then
local t,u=g(s and r.name or p,k,j)if not t then return false,u end end end end end;f[j]=nil;d[j]=true
local o=(n.name and n.name~="")and n.name or j;if not d[o]or o==j then d[o]=true;e[#e+1]=o end;return true end;local h,i=g(c)if not h then return nil,i end;return e end
function aq.criticalFiles()local b={}local a={}
for d,c in pairs(at)do
if type(c.critical)=="table"then for d,e in
ipairs(c.critical)do
if type(e)==ar and not b[e]then b[e]=true;a[#a+1]=e end end end end;table.sort(a)return a end
function aq.syncCriticalBackup()local a=aq.criticalFiles()if#a==0 then
return false,"no critical files declared by any package"end;local b=aD.loadFile(au,aM)
if type(b)==
"table"and#b==#a then local e=true
for f=1,#a do if b[f]~=a[f]then e=false;break end end;if e then return true,"already in sync"end end;local c,d=aD.saveFile(au,aM,a)
if c and as then
as.info("pkg","Critical-files backup updated: "..
#a.." entries")elseif not c and as then
as.warn("pkg","Failed to update critical backup: "..tostring(d))end;return c,d end;aq.PKG_ROOT=av;aq.CRITICAL_BACKUP=aM;aq.VALID_KINDS=ba
aq._validateManifest=aR;aq._isUnderPkgWriteRoot=bc;aq._isServiceEtcTarget=bd;aq.PKG_WRITE_ROOTS=aQ
aC={}
for a in
([[
DEFAULT_REPO_ROOTS _loadAnyManifest _protectedTargetRefusal
_serviceInstallGate _settleUndo _signGate
_verificationGate addRepo checkSignature compact computeLicenseHash
describeConflicts describeContradictions discoveredPolicy expand exportDisk
findConflicts findInRepos foreignDefaultCaps forgetModules forgetRepo
install installByName installFromFloppy installRemote installWithDeps
knownRepos listAllAvailable listRemoteAvailable listRepo outdated
outsideSandbox plan
planByName removeRepo repoRoots repos runInstaller runtimeRefusal
runningServices searchRemote signPackage signingKey trustAdd trustDiscovered trustList
trustRemove trustRequire trustRequired uninstall upgrade upgradeRemote
verifyLicenseKey
]]):gmatch("%S+")do aC[a]=true end;aq._OPS_NAMES=aC
local bl=
(debug and debug.getinfo and
(debug.getinfo(1,"S").source or""):match("^@(.*[/\\])"))or nil
function aX()aw={}
for e,d in ipairs(aZ)do aw[d]=package.loaded[d]~=nil end
aw.field=package.loaded["kernel.curve25519field"]~=nil;local b,a=pcall(require,"kernel.pkgops")
if not b and bl and
tostring(a):find("not found",1,true)then
local d=loadfile(bl.."pkgops.lua")if d then b,a=pcall(d)end end;if not b or type(a)~=bq then
error(tostring(a or"kernel.pkgops did not load"),0)end;local c={}for d in pairs(aC)do
c[d]=rawget(aq,d)end
a(aq,{PKG_ROOT=av,adminGate=aN,findProvider=aV,users=ax,targetKey=aJ,validRepoHint=bf,validateManifest=aR,fs=au,log=as,serialize=aD,installed=at,repoNotes=aY})aH={}for d in pairs(aC)do
if c[d]~=nil then rawset(aq,d,c[d])else aH[d]=rawget(aq,d)end end;aB=true end
function aq.release()if not aB then return false end;for b,c in pairs(aH or{})do if rawget(aq,b)==c then
rawset(aq,b,nil)end end;aH,aB=nil,false
local a=package.loaded["kernel.pkgremote"]if type(a)=="table"and a.disagreements then
local b,c=pcall(a.disagreements)aY=b and c or nil end;for c,b in
ipairs(aZ)do
if not(aw and aw[b])then package.loaded[b]=nil end end
if
package.loaded["kernel.x25519"]==nil and not(aw and aw.field)then package.loaded["kernel.curve25519field"]=
nil end;aw=nil;return true end;local bm={}
for a in
([[
listAllAvailable listRemoteAvailable searchRemote outdated repos knownRepos
listRepo repoRoots trustList trustRequired discoveredPolicy outsideSandbox
]]):gmatch("%S+")do bm[a]=true end
setmetatable(aq,{__index=function(b,a)if not aC[a]or aB then return nil end;local d,e=pcall(aX)if d then return
rawget(b,a)end;if a:match("^[%u_]+$")then return nil end
local c=
"the package manager's operations could not load: "..tostring(e)
return function()if bm[a]then error(c,0)end;return false,c end end})
do local a=rawget(_G,"_TOS")
if a and a.fs and not au then if a.pkgDispatchDisabled then
aq.setDispatchEnabled(false)end
if
pcall(aq.init,{fs=a.fs,log=a.logObj,event=a.event,users=a.users})then if a.fs.exists("/var/pkg/undo")then
pcall(function()return aq._settleUndo()end)pcall(aq.release)end
pcall(aq.syncCriticalBackup)end end end;return aq