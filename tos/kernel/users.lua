
local aS,ax,aT,aL,aU,aM,aB,az="/public","Insufficient privileges","Invalid username or password","Persist failed: ","User '","User not found","number","string"local av=require("computer")
local aI=require("kernel.serialize")local ap={}local ao={GUEST=0,USER=1,ADMIN=2,ROOT=3}local aq={}local aC="/etc/users.dat"
local bz="/var/run/session"local aD="/etc/elevate.dat"local au={}local at=nil;local as=nil;local ar=nil;local an=nil;local aw=nil;local aV=5
local aW=true;local aE=3600;local aX=6;local aY=64
local function aN(a)
if type(a)~=az or#a<aX then return false,"Password must be at least "..
aX.." characters"end;if#a>aY then
return false,"Password must be at most "..aY.." characters"end
if a:find("[^\32-\126]")then return false,
"Password can only use plain letters, digits, spaces and symbols"end;return true end
local aZ={[ao.GUEST]=true,[ao.USER]=true,[ao.ADMIN]=true,[ao.ROOT]=true}local function aJ(a,b)
return
type(a)=="table"and type(a.tier)==aB and type(b)==aB and a.tier>b end
local function aO(a,b)
for d,c in pairs(aq)do if
d~=a and
type(c.tier)==aB and c.tier>=b.tier and not c.locked then return false end end;return true end
local function aP(a)return
a.tier>=ao.ROOT and"the last usable root account"or"the last usable administrator"end
local function aF(a,b)if a and not a.isKernel and not a.isLogin then return
tonumber(a.tier)or 0 end;return type(b)=="table"and
tonumber(b.tier)or 0 end
local function aG(a)return type(a)=="table"and a.isLogin==true end;local a_=3;local bl=5;local ba=300
local function bb(a)a=tonumber(a)or 0;if a<a_ then return 0 end;local b=bl*
(2^ (a-a_))if b>ba then b=ba end;return b end;local function aH()
return(os.time and os.time())or av.uptime()end
local function bc()return
(_G._TOS and tonumber(_G._TOS.bootCount))or 0 end;local function bd()return{boot=bc(),at=av.uptime()}end
local function be(a)
local b=av.uptime()if type(a)=="table"and a.boot==bc()then local c=tonumber(a.at)if
c and c<=b then return b-c end end
return b end
local function ay()
if not as then
if an then an.error("users","saveDB: fs not initialized")end;return false,"FS not initialized"end;local c,a=pcall(aI.encode,aq)
if not c then if an then
an.error("users","saveDB: serialize failed: "..tostring(a))end;return false,
"serialize failed: "..tostring(a)end
local d,b=(as.writeFileAtomic or as.writeFile)(aC,a)if not d then if an then
an.error("users","saveDB: write failed: "..tostring(b))end
return false,tostring(b or"write failed")end;return true end
local function bm()if not as then return false,"FS not initialized"end;if
not as.exists(aC)then aq={}return true end;local a,c=as.readFile(aC)
if not a then return false,c end;local b,d=aI.decode(a)if not b then return false,d end;aq=b;return true end
local function aQ()if not as or not as.exists(aD)then return nil end
local b=as.readFile(aD)if type(b)~=az or b==""then return nil end
local a=aI.decode(b)if type(a)~="table"or type(a.hash)~=az or
type(a.salt)~=az then return nil end
if
a.cap~=ao.ADMIN and a.cap~=ao.ROOT then a.cap=ao.ADMIN end;return a end
function ap.setElevation(c,b,a)local d=c or(at and au[at])
if not d or(d.tier or 0)<
ao.ROOT then return false,"Only root can configure elevation"end;local f,g=aN(b)if not f then return false,g end;if a~=ao.ADMIN and a~=ao.ROOT then return
false,"cap must be admin or root"end;local h=
aQ()~=nil;local e=ar.salt(16)
local i={hash=ar.hashPassword(b,e),salt=e,cap=a}local j=aI.encode(i)
local k,l=(as.writeFileAtomic or as.writeFile)(aD,j)
if not k then return false,tostring(l or"write failed")end;if an then
an.warn("auth","Elevation password "..
(h and"updated"or"configured").." (cap tier "..a..
") by "..tostring(d.user))end;return true end
function ap.clearElevation(a)local b=a or(at and au[at])
if not b or(b.tier or 0)<
ao.ROOT then return false,"Only root can disable elevation"end
if as and as.exists(aD)then pcall(as.remove,aD)end;if an then
an.warn("auth","Elevation disabled by "..tostring(b.user))end;return true end
function ap.elevationInfo()local a=aQ()if not a then return{configured=false}end;return
{configured=true,cap=a.cap}end
function ap.elevate(a,b)local c=a or(at and au[at])local e=aQ()
local d=c and
type(c.user)==az and aq[c.user]or nil;local f=d and bb(d.elevFailed)or 0
if f>0 then
local m=be(d.elevFailedAt)
if m<f then if an then
an.warn("auth",string.format("Elevation throttled for '%s' (cooldown %ds)",tostring(c.user),f))end;return nil,
string.format("Too many failed attempts; try again in %ds",math.ceil(
f-math.max(m,0)))end end;local g="elevate-timing-dummy"local k=(e and e.salt)or g;local h=
(e and e.hash)or
(ar and ar.hashPassword and ar.hashPassword("x",g))
local i=false;if ar and ar.verifyPassword and h then
i=ar.verifyPassword(b or"",k,h)end
if not c then return nil,"Not logged in"end
if(c.tier or 0)<ao.USER then return nil,"Guests cannot elevate"end;if not e then return nil,"Elevation is not configured"end
if not i then if d then d.elevFailed=(
tonumber(d.elevFailed)or 0)+1
d.elevFailedAt=bd()ay()end;if an then
an.warn("auth","Failed elevation attempt by "..
tostring(c.user))end
return nil,"Incorrect elevation password"end;if d and(d.elevFailed or d.elevFailedAt)then d.elevFailed,d.elevFailedAt=
nil,nil;ay()end;local j=math.max(
c.tier or 0,e.cap)
local l={user=c.user,tier=j,realTier=c.realTier or c.tier,home=c.home,displayName=c.displayName or
c.user,loginTime=c.loginTime,lastActivity=av.uptime(),elevated=true,elevatedFrom=c.tier or 0,elevatedCap=e.cap}if an then
an.warn("auth",aU..tostring(c.user).."' elevated to tier "..j)end;return l end
function ap.registerSession(a)
if type(a)~="table"or not a.user then return nil end;local b=ar.token()au[b]=a;return b end
local function bn(b,a)
for d,c in pairs(au)do
if
type(c)=="table"and c.user==b and not c.isGuest then c.realTier=a
if c.passwordChangeOnly then elseif c.elevated then
if a<ao.USER then c.tier=ao.GUEST else c.tier=math.max(a,
tonumber(c.elevatedCap)or a)end else c.tier=a end end end end
local function bf(a)local b={}for d,c in pairs(au)do
if type(c)=="table"and c.user==a then b[#b+1]=d end end
for d,c in ipairs(b)do local e=au[c]au[c]=nil;if c==at then
at=nil end;e.tier,e.revoked=ao.GUEST,true end;return#b end
function ap.init(a)as=a.fs;ar=a.crypto;an=a.log;aw=a.config
if aw then
local e=aw.get and aw.get("maxAttempts")if type(e)==aB and e>0 then aV=e end
local f=aw.get and aw.get("autoLockout")if f~=nil then aW=f~=false end
local d=aw.get and aw.get("sessionTimeout")
if type(d)==aB and d>0 then aE=d elseif d==0 then aE=math.huge end end;if ar then ar.init()end;local b,c=bm()
if not b then if an then
an.error("users","Could not load user DB: "..tostring(c))end;local d,e=nil,"no way to on this disk"if as and
as.setAside then d,e=as.setAside(aC)end
if an then
an.error("users",d and
(
"The accounts file is kept as "..
d..". If it is good, put it back as "..aC.." and restart")or("The accounts file could not be kept: "..
tostring(e)))end;aq={}end;if not aq["root"]then ap.createFirstBoot()end
if

aw and aw.get and aw.get("guestAccess")and not aq["guest"]then ap.createGuestAccount()end
if not as.exists(aS)then as.makeDirectory(aS)end
if not as.exists("/home")then as.makeDirectory("/home")end
if an then local d=0;for e in pairs(aq)do d=d+1 end
an.info("users","User system initialized ("..d.." accounts)")
an.info("users","Crypto: "..
(ar.hasHardware()and"Hardware (data card)"or"Software"))end;return true end
function ap.createFirstBoot()local a=ar.salt(16)local b=ar.hashPassword("root",a)
aq["root"]={tier=ao.ROOT,salt=a,hash=b,created=aH(),lastLogin=0,locked=false,failedAttempts=0,home="/root",displayName="System Administrator",firstBoot=true}if as and not as.exists("/root")then
as.makeDirectory("/root")end;ay()if an then
an.warn("users","First boot: root account created with default password")
an.warn("users","CHANGE THE ROOT PASSWORD IMMEDIATELY!")end end
function ap.createGuestAccount()
aq["guest"]={tier=ao.GUEST,salt="",hash="",created=aH(),lastLogin=0,locked=false,failedAttempts=0,home=aS,displayName="Guest",isGuest=true}ay()
if an then an.info("users","Guest account created")end end;function ap.guestEnabled()return
aw and aw.get and aw.get("guestAccess")==true end
function ap.guestLogin()
if not
ap.guestEnabled()then return nil,"Guest access is disabled"end
if not aq["guest"]then ap.createGuestAccount()end;local a=aq["guest"]
if a.locked then return nil,"Guest account is locked"end;a.lastLogin=aH()ay()local b=ar.token()
au[b]={user="guest",tier=ao.GUEST,home=a.home,displayName="Guest",loginTime=av.uptime(),lastActivity=av.uptime(),firstBoot=false,isGuest=true}at=b;if an then an.info("auth","Guest login")end;return b end
function ap.nameFree(a)if type(a)~=az or#a<2 or#a>20 then
return false,"Username must be 2-20 characters"end
if a:match("[^%w_%-]")then return false,
"Username can only contain letters, numbers, _ and -"end;local b=a:lower()
for c in pairs(aq)do if type(c)==az and c:lower()==b then return false,
"Username already exists"end end;return true end
function ap.create(a,b,d,c)local e=ap.currentSession()if aG(e)then return false,ax end;if e and
not e.isKernel and not e.isLogin then a=e.user;if e.tier<ao.ADMIN then
return false,ax end end;if
not a then return false,"Creator username is required"end
local g=aq[a]if not g then return false,"Creator not found"end;local i=
(
e and not e.isKernel and not e.isLogin)and(e.tier or 0)or g.tier;if i<
ao.ADMIN then return false,ax end;local j,k=ap.nameFree(b)
if not j then return false,k end;local l,m=aN(d)if not l then return false,m end;c=c or ao.USER;if not aZ[c]then return false,
"Invalid tier"end
if c>=ao.ROOT and
(not a or a~="root")then return false,"Only root can create root-level accounts"end;local h=ar.salt(16)local n=ar.hashPassword(d,h)local f="/home/"..b
aq[b]={tier=c,salt=h,hash=n,created=aH(),lastLogin=0,locked=false,failedAttempts=0,home=f,displayName=b}if not as.exists(f)then as.makeDirectory(f)end
local o,p=ay()
if not o then aq[b]=nil;return false,aL..tostring(p)end;if an then
an.info("users",string.format("User '%s' created (tier %d) by %s",b,c,a or"system"))end;return true end
function ap.delete(b,a)local c=ap.currentSession()if aG(c)then return false,ax end;if c and
not c.isKernel and not c.isLogin then b=c.user;if c.tier<ao.ADMIN then
return false,ax end end
local d=aq[b]local e=aF(c,d)if not d or e<ao.ADMIN then return false,ax end;if
a=="root"then return false,"Cannot delete root account"end;if
not aq[a]then return false,aM end;if aJ(aq[a],e)then
return false,"Cannot delete an account that outranks you"end
if
type(aq[a].tier)==aB and
aq[a].tier>=ao.ADMIN and not aq[a].locked and aO(a,aq[a])then return false,
"Refusing to delete "..aP(aq[a])end;bf(a)local f=aq[a]aq[a]=nil;local g,h=ay()if not g then aq[a]=f
return false,aL..tostring(h)end;if an then
an.info("users",string.format("User '%s' deleted by %s",a,b))end;return true end
local function bo(b,a,c,d,e)
if type(a)~=az or a==""or a=="/"then return nil end
if not
(as and as.exists and as.exists(a.."/.keychain.vault"))then return nil end
if not c then return
"'"..tostring(b)..
"' has a keychain; a reset cannot re-key it, ".."so it still opens with their OLD password."end;local g=_G._TOS and _G._TOS.keychain
local h,f=false,"keychain module unavailable"if g and g.rekey then
local j,i,k=pcall(g.rekey,d,e,ap.sessionFor(b))if j then h,f=i,k else f=i end end;if
h then return nil end;if an then
an.warn("users","Keychain re-key failed for '"..
tostring(b).."': "..tostring(f))end;return
"Your keychain could not be re-keyed ("..
tostring(f).."); it still opens with your OLD password."end
function ap.changePassword(a,b,d,c)local e=aq[b]if not e then return false,aM end
local f=ap.currentSession()
if f and not f.isKernel and not f.isLogin then a=f.user end;if aG(f)and a~=b then return false,ax end;local g=aq[a]
if a~=b then local p=aF(f,g)if not g or p<
ao.ADMIN then return false,ax end
if aJ(e,p)then return false,
"Cannot change the password of an account that outranks you"end else local p=ar.verifyPassword(d,e.salt,e.hash)if not p then return false,
"Current password is incorrect"end end;local i,j=aN(c)if not i then return false,j end;local k,l,m=e.salt,e.hash,e.firstBoot
local h=ar.salt(16)e.salt=h;e.hash=ar.hashPassword(c,h)e.firstBoot=nil;local n,o=ay()if not n then
e.salt,e.hash,e.firstBoot=k,l,m;return false,aL..tostring(o)end;if an then
an.info("users",string.format("Password changed for '%s' by %s",b,a))end
return true,bo(b,e.home,a==b,d,c)end
function ap.setTier(c,b,a)local d=ap.currentSession()if aG(d)then return false,ax end;if d and not
d.isKernel and not d.isLogin then c=d.user;if d.tier<ao.ADMIN then
return false,ax end end
local g=aq[c]if not g then return false,ax end
local f=
(d and not d.isKernel and not d.isLogin)and(d.tier or 0)or g.tier;if f<ao.ADMIN then return false,ax end;if b=="root"then
return false,"Cannot change root tier"end
if not aZ[a]then return false,"Invalid tier"end;local e=aq[b]if not e then return false,aM end
if aJ(e,f)then return false,
"Cannot change the tier of an account that outranks you"end
if a>=ao.ROOT and f<ao.ROOT then return false,"Only root can grant root access"end
if e.tier>=ao.ADMIN and a<e.tier and aO(b,e)then return false,
"Refusing to demote "..aP(e)end;local h=e.tier;e.tier=a;local i,j=ay()
if not i then e.tier=h;return false,aL..tostring(j)end;bn(b,a)if an then
an.info("users",string.format("User '%s' tier set to %d by %s",b,a,c))end;return true end
function ap.setLocked(c,a,b)local e=ap.currentSession()if aG(e)then return false,ax end;if e and not
e.isKernel and not e.isLogin then c=e.user;if e.tier<ao.ADMIN then
return false,ax end end
local f=aq[c]local g=aF(e,f)if not f or g<ao.ADMIN then return false,ax end
local d=aq[a]if not d then return false,aM end;if aJ(d,g)then
return false,"Cannot lock or unlock an account that outranks you"end;if
b and type(d.tier)==aB and
d.tier>=ao.ADMIN and not d.locked and aO(a,d)then
return false,"Refusing to lock "..aP(d)end
local h,i,j=d.locked,d.failedAttempts,d.lastFailedAt;d.locked=b;d.failedAttempts=0;d.lastFailedAt=nil;local k,l=ay()
if not k then
d.locked,d.failedAttempts,d.lastFailedAt=h,i,j;return false,aL..tostring(l)end
if b then local m=bf(a)if m>0 and an then
an.warn("auth",string.format("Locked '%s': ended %d live session(s)",a,m))end end;return true end;local aR="0123456789abcdef"local aK=nil
local function bg()if aK then return aK end;if ar and ar.hashPassword then
aK=ar.hashPassword("dummy-password-for-timing-only",aR)end;return aK end
function ap.login(a,b,c)c=c or{}local e=c.setCurrent;if e==nil then e=true end;local d=aq[a]
if not d then
local j=bg()if j and ar and ar.verifyPassword then
ar.verifyPassword(b or"",aR,j)end;if an then
an.warn("auth","Login attempt for unknown user: "..tostring(a))end;return nil,aT end;local f=bb(d.failedAttempts)
if f>0 then local j=be(d.lastFailedAt)
if j<f then
local k=bg()if k and ar and ar.verifyPassword then
ar.verifyPassword(b or"",aR,k)end;if an then
an.warn("auth",string.format("Login throttled for '%s' (cooldown %ds)",a,f))end;return nil,aT end end;local h,i=ar.verifyPassword(b,d.salt,d.hash)
if not h then d.failedAttempts=(
d.failedAttempts or 0)+1
d.lastFailedAt=bd()if an then
an.warn("auth",string.format("Failed login for '%s' (attempt %d)",a,d.failedAttempts))end
if
aW and d.failedAttempts>=aV and a~="root"then d.locked=true;ay()
if an then an.error("auth","Account '"..
a.."' auto-locked!")end;return nil,aT end;ay()return nil,aT end
if d.locked then if an then
an.warn("auth","Login on locked account (correct password): "..a)end
return nil,"Account is locked. Contact an administrator."end;d.failedAttempts=0;d.lastFailedAt=nil;d.lastLogin=aH()
if i then local j=ar.salt(16)
d.salt=j;d.hash=ar.hashPassword(b,j)if an then
an.info("auth","Rehashed legacy credentials for '"..a.."'")end end;ay()local aF=d.tier;if d.firstBoot then aF=ao.GUEST end;local g=ar.token()
au[g]={user=a,tier=aF,realTier=d.tier,home=d.home,displayName=
d.displayName or a,loginTime=av.uptime(),lastActivity=av.uptime(),firstBoot=d.firstBoot or false,passwordChangeOnly=d.firstBoot or false}if e~=false then at=g end
if an then
if d.firstBoot then
an.info("auth",aU..
a.."' authenticated (firstBoot — restricted token)")else
an.info("auth",aU..a.."' logged in (tier "..d.tier..")")end end;return g end
function ap.promoteAfterFirstBoot(a)local b=au[a]if not b then return false,"Unknown token"end
if not
b.passwordChangeOnly then return false,"Session is not first-boot"end;local c=aq[b.user]if not c then return false,aM end;if c.firstBoot then return false,
"First-boot password still required"end
b.tier=b.realTier or c.tier;b.passwordChangeOnly=nil;b.firstBoot=nil;return true end
function ap.logout(a)a=a or at
if a and au[a]then local c=au[a].user
local b=package.loaded["kernel.keychain"]if b and b.lock then pcall(b.lock,au[a])end;au[a]=nil;if a==at then at=
nil end;if an then
an.info("auth",aU..c.."' logged out")end;return true end;return false end
function ap.currentSession()local b,a=pcall(require,"kernel.process")
if
b and a and a.currentSession then local c=a.currentSession()
if c then if
c.lastActivity and c.lastActivity~=math.huge then c.lastActivity=av.uptime()end
local d=
a.currentToken and a.currentToken()or nil;return c,d end end
if _G._TOS and _G._TOS.bootSession then return _G._TOS.bootSession,nil end
if at and au[at]then local c=au[at]local d=av.uptime()
if
(d- (c.lastActivity or 0))>aE then if an then
an.info("auth","Session expired for '"..c.user.."' (idle timeout)")end;au[at]=nil;at=nil;return nil end;c.lastActivity=d;return c,at end;return nil end
function ap.getSession(a)local b=au[a]
if b then local c=av.uptime()
if
(c- (b.lastActivity or 0))>aE then if an then
an.info("auth","Session expired for '"..b.user.."' (idle timeout)")end;au[a]=nil;if a==at then at=nil end
return nil end end;return b end
function ap.sweepSessions()local b=av.uptime()local a={}for d,c in pairs(au)do
if
(b- (c.lastActivity or 0))>aE then a[#a+1]={token=d,user=c.user}end end;for d,c in ipairs(a)do if an then
an.info("auth",
"Sweeping expired session for '"..c.user.."'")end;au[c.token]=nil
if c.token==at then at=nil end end end
local bp={user="_kernel_",tier=ao.ROOT,home="/",displayName="Kernel",isKernel=true,loginTime=0,lastActivity=math.huge}function ap.kernelSession()return bp end
function ap.loginSession(a)
return
{user="_login_",tier=ao.GUEST,home="/",displayName="Login (seat "..
tostring(a or"?")..")",isLogin=true,display=a,loginTime=0,lastActivity=math.huge}end
function ap.sessionFor(a)if type(a)~=az then return nil end;local b=aq[a]
if not b then return nil end;return
{user=a,tier=b.tier,home=b.home,displayName=b.displayName or a,loginTime=av.uptime(),lastActivity=math.huge,isService=true}end
function ap.createSession(a)local b
if type(a)==az then b=a elseif type(a)=="table"then b=
type(a.name)==az and a.name or nil end;if not b then return nil end;local c=aq[b]if not c then return nil end;return
{user=b,tier=c.tier,home=c.home,displayName=c.displayName or b,loginTime=av.uptime(),lastActivity=math.huge,isService=true}end
local bq={["/etc/motd"]=true,["/etc/hostname"]=true,["/etc/profile"]=true,["/etc/tos.cfg"]=true}
local br={["/etc/users.dat"]=true,["/etc/shadow"]=true,["/var/shadow"]=true}
local bs={["/etc/selftest.on"]=true,["/etc/foreman.cfg"]=true}local bt={"/var/foreman","/var/pkg/secrets/foreman"}
local bh={["/etc/elevate.dat"]=true,["/etc/trust.dat"]=true,["/etc/entropy"]=true,["/etc/cluster-manager.cfg"]=true}
local bu={"/var/log","/var/crash","/var/swap","/var/pkg/secrets","/var/lib/mesh"}local bv="%.tos%-%a+$"local bw="%.bad%d*$"
local function bi(a)if
not a:find("[%u\128-\255]")and not
a:find("[%. ]/")and not a:find("[%. ]$")then return a end
local b=a:gsub("\226\132\170","k"):gsub("\196\176","i"):lower()
b=(b.."/"):gsub("[%. ]+/","/"):gsub("//+","/")if#b>1 then b=b:sub(1,-2)end;return b end;ap.pathKey=bi;local function aA(b,a)
return b==a or b:sub(1,#a+1)==a.."/"end
local bx={"/tos","/etc","/var","/usr"}local by={"%.old%d*$","%.new%d*$"}
local function bj(a,b,c,d)
if c=="r"and bq[b]then return true end;local e=(b:gsub(bv,""):gsub(bw,""))
if br[e]then
if
c=="r"then return a.tier>=ao.ADMIN,"Shadow file (admin required)"end;return a.tier>=ao.ROOT,"Shadow file (root required)"end;if c=="w"and bs[e]then
return a.tier>=ao.ROOT,"Root's to decide (root required)"end
for i,h in ipairs(bt)do if aA(b,h)then return a.tier>=ao.ROOT,
"Root access required"end end
if c=="r"then local h=bh[e]
if not h and aA(e,"/etc")then for j,i in ipairs(by)do h=h or
bh[(e:gsub(i,""))]end end
if h then return a.tier>=ao.ADMIN,"Secret-bearing file (admin required)"end
for j,i in ipairs(bu)do if aA(b,i)then
return a.tier>=ao.ADMIN,"Admin-only area (admin required)"end end end;local f=b:match("^/var/mail/([^/]+)")
if f then
if
d~=f and a.tier<ao.ADMIN then return false,"Access denied: not your mailbox"end
if c=="w"then return a.tier>=ao.ADMIN,"System path (admin required)"end;return true end;for i,h in ipairs(bx)do
if aA(b,h)then if c=="w"then
return a.tier>=ao.ADMIN,"System path (admin required)"end;return true end end;if aA(b,aS)then
if
c=="w"then return a.tier>=ao.USER,"Write requires user account"end;return true end;if aA(b,"/tmp")then
return true end;local g=b:match("^/home/([^/]+)")if g then
if g==d then return true end;if a.tier>=ao.ADMIN then return true end
return false,"Access denied: not your home directory"end
if
aA(b,"/root")then return a.tier>=ao.ROOT,"Root access required"end
if c=="w"then return a.tier>=ao.ADMIN,"Admin privileges required"end;return a.tier>=ao.USER,"User account required"end
local function bk(b,a,c)if not b then return false,"Not logged in"end
if a==nil or a==""then a="/"elseif
type(a)~=az then return false,"Invalid path"elseif as and as.normalize then a=as.normalize(a)elseif
a:find("\0",1,true)then a=nil else a=a:gsub("\\","/")if a:sub(1,1)~="/"then a="/"..a end
local g={}for h in a:gmatch("[^/]+")do
if h==".."then g[#g]=nil elseif h~="."then g[#g+1]=h end end
a="/"..table.concat(g,"/")end;if not a then return false,"Invalid path"end
if b.tier>=ao.ROOT then return true end;local d,e=bj(b,a,c,b.user)if not d then return false,e end;local f=bi(a)
if f~=a then
local g=b.user
d,e=bj(b,f,c,type(g)==az and g:lower()or nil)if not d then return false,e end end;return true end;function ap.canAccessAs(a,b,c)return bk(a,b,c)end;function ap.canAccess(a,b)return
bk(ap.currentSession(),a,b)end
function ap.list(a)
local e=ap.currentSession()local c=(e and e.tier)or ao.GUEST;local d=a or c
if d>c then d=c end;a=d;local b={}
for g,f in pairs(aq)do
local h={username=g,tier=f.tier,displayName=f.displayName or g,locked=f.locked or false}if a>=ao.ADMIN then h.created=f.created;h.lastLogin=f.lastLogin
h.failedAttempts=f.failedAttempts;h.home=f.home end
b[#b+1]=h end
table.sort(b,function(f,g)if f.tier~=g.tier then return f.tier>g.tier end;return f.username<
g.username end)return b end
function ap.getUser(a)local c=aq[a]if not c then return nil end;local b={}
for d,e in pairs(c)do b[d]=e end;b.name=a;b.salt=nil;b.hash=nil;return b end;function ap.exists(a)return aq[a]~=nil end;ap.TIER=ao;return ap