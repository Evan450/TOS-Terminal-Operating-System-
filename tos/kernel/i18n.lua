local s="string"local q={}local r,u,B,w;local z="/usr/lang"local A=64*1024;local C=64;local D=512;local E=2048
local t=nil;local x=nil;local v=nil;local y={}function q.validCode(a)
return type(a)==s and#a>=2 and#a<=8 and
a:match("^%l%l[%l%d_%-]*$")~=nil end;local function F(a)return
z.."/"..a..".lang"end
function q.init(a)a=a or{}r=a.fs;u=a.log;B=a.serialize or
require("kernel.serialize")w=a.config;q.useSystem()end
function q.useSystem()local a=w and w.get and w.get("language")if
type(a)~=s or a==""then a="en"end
if a==q.language()then return end;local b,c=q.setLanguage(a)
if not b then q.setLanguage("en")if u then
u.warn("i18n",
"System language '"..tostring(a).."' not applied: "..tostring(c))end end end
function q.loadCatalog(a,b)
if not q.validCode(a)then return nil,"invalid language code"end;if not r then return nil,"i18n not initialized"end;local d=F(
b and a.."/"..b or a)if not r.exists(d)then return nil,
"no catalog at "..d end;local f=r.readFile(d)if not f then return nil,
"cannot read "..d end;if#f>A then return nil,
"catalog too large (>"..A.." bytes)"end
local h,c=pcall(B.decode,f,{maxBytes=A})
if not h or type(c)~="table"then return nil,"corrupt catalog (parse failed)"end
if type(c.strings)~="table"then return nil,"corrupt catalog (no strings table)"end;local g,e={},0
for j,k in pairs(c.strings)do if
type(j)==s and type(k)==s and#j>0 and#j<=C and#k<=D then g[j]=k;e=e+1
if e>=E then break end end end
local i=(type(c.meta)=="table")and c.meta or{}return{meta=i,strings=g,count=e}end
function q.setLanguage(a)
if a==nil or a==""or a=="en"then t,x,v=nil,nil,nil;return true end;local b,c=q.loadCatalog(a)if not b then return false,c end
t,x,v=a,b.strings,b.meta;if u then
u.info("i18n","Language set: "..
a.." ("..tostring(b.count).." strings)")end;return true end;function q.part(a)local b=t and q.loadCatalog(t,a)
return b and b.strings or{}end
function q.language()return t or"en"end
function q.languageName()if not t then return"English"end;return
(v and type(v.name)==s and v.name)or t end
function q.available()
local a={{code="en",name="English (built-in)"}}
if not r or not r.exists or not r.exists(z)then return a end;local d,b=pcall(r.list,z)if not d or not b then return a end;local c={}
if type(b)==
"table"then c=b elseif type(b)=="function"then for e in b do c[#c+1]=e end end;table.sort(c)
for f,e in ipairs(c)do local g=e:match("^(.+)%.lang$")
if g and
q.validCode(g)then local i=g;local j,h=pcall(q.loadCatalog,g)if j and h and
type(h.meta.name)==s then i=h.meta.name end
a[#a+1]={code=g,name=i}end end;return a end
function q.t(a,b,...)
if type(a)==s and type(b)==s then y[a]=y[a]or b end
local c=(x and type(a)==s and x[a])or b or a;if select("#",...)==0 then return c end
local d,e=pcall(string.format,c,...)if d then return e end
local f,g=pcall(string.format,b or tostring(a),...)if f then return g end;return b or tostring(a)end
function q.keysSeen()local a={}for c in pairs(y)do a[#a+1]=c end;table.sort(a)local b={}for d,c in
ipairs(a)do b[#b+1]={key=c,default=y[c]}end;return b end;return q