local w=require("computer")local r={}local u=false;local x=100;local D=0;local G=5
local v={low=false,critical=false}local y=15;local z=5;local A=nil;local B=nil;local t=nil;local s=nil
function r.init(a)t=a.log;s=a.config;u=
s and s.isTablet()or false
if s then
y=tonumber(s.get("lowBatWarn"))or 15;z=tonumber(s.get("critBatWarn"))or 5 end
if u then if t then
t.info("power","Tablet mode: battery monitoring active")end else if t then
t.debug("power","Computer mode: power monitor idle")end end;return true end
function r.level()if not u then return 100 end;local a=w.uptime()
if a-D>=G then local c=w.energy()
local b=w.maxEnergy()if b>0 then x=math.floor((c/b)*100)else x=100 end;D=a end;return x end;function r.energy()return w.energy(),w.maxEnergy()end;function r.isActive()
return u end
function r.check()if not u then return end;local a=r.level()
if
a<=z and not v.critical then v.critical=true;if t then
t.error("power","CRITICAL: Battery at "..a.."%!")end;if B then B(a)end elseif a<=y and not v.low then v.low=true
if t then t.warn("power",
"Low battery: "..a.."%")end;if A then A(a)end end;if a>z+5 then v.critical=false end;if a>y+5 then v.low=false end end;function r.onLow(a)A=a end;function r.onCritical(a)B=a end
function r.statusString()if not u then return nil end
local b=r.level()local a
if b>75 then a="█"elseif b>50 then a="▓"elseif b>25 then a="▒"else a="░"end;return string.format("%s%d%%",a,b)end
r.PROFILES={off={idleSec=1,blankSec=0,buffer="auto"},balanced={idleSec=1,blankSec=600,buffer="auto"},save={idleSec=5,blankSec=120,buffer="on"}}local H={"off","balanced","save"}r.PROFILE_ORDER=H
function r.normalizeProfile(a)
a=tostring(a or""):lower()
if a=="none"or a=="performance"or a=="full"then a="off"end;if a=="default"or a=="normal"then a="balanced"end
if
a=="saver"or a=="low"or a=="conserve"then a="save"end;return r.PROFILES[a]and a or nil end;local C=nil
local function E(b,a)a=tonumber(a)
if not a or a<0 then return nil,"expected a number of seconds"end
if b=="idle"then
if a<1 then return nil,"idle cadence must be at least 1 second"end elseif b=="blank"then if a>0 and a<10 then
return nil,"blank timeout must be 0 (off) or at least 10 seconds"end else return nil,
"unknown knob: "..tostring(b)end;return a end;local F={idle="powerIdleSec",blank="screenBlankSec"}
function r.applyProfile(b,a)
local c=r.normalizeProfile(b)
if not c then return nil,"unknown power profile: "..tostring(b)end;local d=r.PROFILES[c]C=c;local e={idle=d.idleSec,blank=d.blankSec}for f,g in
pairs(F)do
local h=a and a[f]~=nil and E(f,a[f])or nil;if _G._TOS then _G._TOS[g]=h or e[f]end
if s and s.set then s.set(g,h)end end;if t then
local f=r.blankSeconds()
t.info("power","Profile '"..r.profile()..
"': idle "..r.idleSeconds().."s, blank "..
(f>0 and(f.."s")or"never"))end;return
c end
function r.profile()local a,b=r.PROFILES[C],_G._TOS;if not a then return"off"end
if b and
((b.powerIdleSec or
a.idleSec)~=a.idleSec or
(b.screenBlankSec or a.blankSec)~=a.blankSec)then return"custom"end;return C end
function r.idleSeconds()
local a=tonumber(_G._TOS and _G._TOS.powerIdleSec)return(a and a>0)and a or 1 end
function r.blankSeconds()
local a=tonumber(_G._TOS and _G._TOS.screenBlankSec)return(a and a>0)and a or 0 end
function r.shouldBlank(b,c,d,a)if d then return false end;a=a or r.blankSeconds()if a<=0 then
return false end;b=tonumber(b)or 0;return
(b- (tonumber(c)or 0))>=a end
function r.setKnob(a,b)local c,e=E(a,b)if not c then return nil,e end;local d=F[a]
if
s and s.set and s.save then local f=s.get(d)s.set(d,c)local g,h=s.save()if not g then s.set(d,f)
return nil,
"not changed: /etc/tos.cfg could not be saved ("..tostring(h)..")"end end;if _G._TOS then _G._TOS[d]=c end;return c end;return r