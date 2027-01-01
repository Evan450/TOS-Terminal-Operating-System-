local I,E,v="^[%w_%-]+$","profile","string"local y={}local t=nil;local w=nil;local F=nil;local z=nil
local u=nil;local A=nil;local J=".profile.cfg"local B=8192;local K=16;local L=48;function y.init(a)t=a.securefs;w=a.users
F=a.theme;z=a.env;u=a.log
A=a.serialize or require("kernel.serialize")end
local function G(a)if not a or a.isKernel then return
nil end;if
not a.home or a.home==""or a.home=="/"then return nil end;return a.home.."/"..J end;local function x()
return{name="default",theme=nil,env={},startup={},cwd=nil,prompt=nil,landing=nil,lang=nil,aliases={}}end
local function H(a)local b=x()if type(a)~=
"table"then return b end
if
type(a.name)==v and#a.name<=32 and a.name:match(I)then b.name=a.name end;if
type(a.theme)==v and#a.theme<=32 and a.theme:match(I)then b.theme=a.theme end
if
type(a.env)=="table"then local c=0
for d,e in pairs(a.env)do
if
type(d)==v and type(e)==v and#d<=32 and#
e<=1024 and d:match("^[%w_]+$")then b.env[d]=e;c=c+1;if c>=32 then break end end end end
if type(a.startup)=="table"then
for d,c in ipairs(a.startup)do if d>K then break end;if type(c)==v and#c<=
200 then if not c:find("[\n\r]")then
b.startup[#b.startup+1]=c end end end end
if type(a.cwd)==v and#a.cwd<=256 then b.cwd=a.cwd end
if type(a.prompt)==v and#a.prompt<=200 then b.prompt=a.prompt end;if
a.landing=="desktop"or a.landing=="shell"or a.landing=="tiles"or a.landing=="files"then
b.landing=a.landing end
if
type(a.aliases)=="table"then local c=0
for d,e in pairs(a.aliases)do
if
type(d)==v and type(e)==v and#d<=32 and#e<=200 and d:match(I)and not
e:find("[\n\r]")then
b.aliases[d:lower()]=e;c=c+1;if c>=L then break end end end end
if type(a.lang)==v then local d,c=pcall(require,"kernel.i18n")
local e=(d and c and
c.validCode)and c.validCode(a.lang)or(
#a.lang>=2 and#a.lang<=8 and
a.lang:match("^%l%l[%l%d_%-]*$")~=nil)if e then b.lang=a.lang end end;return b end;local C=setmetatable({},{__mode="k"})
local function D()local a=x()C[a]=true;return a end
function y.load(a)
a=a or(w and w.currentSession())or nil;if not a then return x(),false end;local c=G(a)
if not c or not t then return x(),false end;if not t.exists(c,a)then return x(),false end
local b,e=t.readFile(c,a)
if not b then if u then
u.warn(E,"Could not read the profile of "..a.user..
" ("..tostring(e).."); using defaults")end;return D(),false end
if#b>B then if u then
u.warn(E,"Profile file too large for "..
a.user.." ("..#b.." bytes); using defaults")end;return D(),false end;local f,d=pcall(A.decode,b,{maxBytes=B})
if
not f or type(d)~="table"then if u then
u.warn(E,"Corrupt profile for "..a.user.."; using defaults")end;return D(),false end;return H(d),true end
function y.save(b,a)
a=a or(w and w.currentSession())or nil;if not a then return false,"no session"end;local c=G(a)if not c then return false,
"no profile path (guest or no home)"end;if not t then return false,
"securefs not available"end;local f=H(b or{})
local d=A.encode(f)
if#d>B then return false,"profile too large after sanitization"end
if C[b]and t.exists(c,a)then local h=1;local function i()return
c..".bad".. (h>1 and h or"")end;while
h<100 and t.exists(i(),a)do h=h+1 end;local j,k=t.rename(c,i(),a)if not j then
return false,c..
" cannot be read and could not be kept: "..tostring(k)end;if u then
u.warn(E,"The old profile is kept as "..i())end end
local e,g=(t.writeFileAtomic or t.writeFile)(c,d,a)if e and b then C[b]=nil end;return e,g end
function y.apply(a,b)b=b or{}local e=
b.session or(w and w.currentSession())or nil;if not a then a=x()end;local c=F or(_G._TOS and
_G._TOS.theme)
if c and c.apply and
a.theme then
local f=c.hasSavedTheme and c.hasSavedTheme(e)or false;if not f then pcall(c.apply,a.theme)end end;local d=_G._TOS and _G._TOS.i18n;if
d and a.lang and a.lang~=""then pcall(d.setLanguage,a.lang)elseif d and d.useSystem then
pcall(d.useSystem)end
if z and z.write then local f
local h,i=pcall(require,"kernel.process")if h then f=i end
local g=f and f.current and f.current()or nil
if g and g.env then for j,k in pairs(a.env or{})do g.env[j]=k end end end;return a.startup or{},a end;return y