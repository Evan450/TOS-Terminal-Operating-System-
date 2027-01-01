local ax,aT,am,an="formula","manual","number","string"local ae={}ae.MAX_COLS=26*3
ae.MAX_ROWS=512;ae.MAX_DEPTH,ae.MAX_NEST,ae.MAX_TOKENS=200,60,1200;ae.DEFAULT_WIDTH=9
ae.MIN_WIDTH,ae.MAX_WIDTH=1,60;local function af(a)return{e=a}end;local function ah(a)
return type(a)=="table"and a.e~=nil end;ae.err,ae.isErr=af,ah;ae.E_CYCLE="#CYCLE!"
ae.E_DIV="#DIV/0!"ae.E_NAME="#NAME?"ae.E_REF="#REF!"ae.E_VALUE="#VALUE!"
ae.E_SYNTAX="#SYNTAX!"ae.E_DEPTH="#DEPTH!"ae.E_MEM="#MEM!"ae.E_NA="#N/A"ae.E_ERR="#ERR!"local function ay(a)return not
a:find("[\128-\255]")end
function ae.ulen(a)
if ay(a)then return#a end;return select(2,a:gsub("[^\128-\191]",""))end
function ae.usub(c,d,e)d,e=math.max(1,d),e or#c;if ay(c)then
return c:sub(d,math.max(0,e))end;local a,b,f=0,nil,#c
for g in c:gmatch("()[^\128-\191]")do a=a+1
if a==d then b=g end;if a==e+1 then f=g-1;break end end;return b and e>=d and c:sub(b,f)or""end
function ae.typed(a)
if type(a)~=am or a<32 or a>=127 and a<160 or
a>=0xD800 and a<0xF900 then return nil end;return utf8.char(a)end;local aU,ao=pcall(require,"unicode")if
not(aU and type(ao)=="table"and
ao.upper and ao.lower)then ao=nil end
function ae.upper(a)return
ao and not ay(a)and ao.upper(a)or a:upper()end;function ae.lower(a)return
ao and not ay(a)and ao.lower(a)or a:lower()end
function ae.colName(a)if
type(a)~=am or a<1 then return"?"end;local b=""
while a>0 do local c=(a-1)%26;b=
string.char(65+c)..b;a=math.floor((a-1)/26)end;return b end
function ae.colIndex(a)if type(a)~=an or a==""then return nil end;a=a:upper()
local b=0;for c=1,#a do local d=a:byte(c)if d<65 or d>90 then return nil end
b=b*26+ (d-64)end;return b end
function ae.parseRef(a)if type(a)~=an then return nil end
local f,e,g,h=a:match("^(%$?)(%a+)(%$?)(%d+)$")if not e then return nil end;local d=ae.colIndex(e)local b=tonumber(h)if
not d or not b or b<1 then return nil end;if
d>ae.MAX_COLS or b>ae.MAX_ROWS then return nil end;return d,b,f=="$",g=="$"end;function ae.refName(a,b,c,d)
return(c and"$"or"")..ae.colName(a)..
(d and"$"or"")..tostring(b)end
function ae.parseRange(a)
if type(a)~=an then return nil end;a=a:gsub("%s","")
local c,d=a:match("^([%$%w]+)%.%.([%$%w]+)$")
if not c then c,d=a:match("^([%$%w]+)[:%.]([%$%w]+)$")end;if not c then c,d=a,a end;local e,g=ae.parseRef(c)local f,h=ae.parseRef(d)if
not e or not f then return nil end;return math.min(e,f),math.min(g,h),
math.max(e,f),math.max(g,h)end
function ae.rangeName(a,b,c,d)local e=ae.refName(a,b)
if a==c and b==d then return e..".."..e end;return e..".."..ae.refName(c,d)end;local function al(a,b)return a..":"..b end;ae._key=al
function ae.unkey(a)
local b,c=a:match("^(%d+):(%d+)$")return tonumber(b),tonumber(c)end
function ae.new()return
{cells={},fmt={},colw={},names={},gfmt="G",gwidth=ae.DEFAULT_WIDTH,gprefix="'",recalc="auto",graph={},print={},sort={},cols=8,rows=20}end
function ae.set(a,b,c,d)if
b<1 or c<1 or b>ae.MAX_COLS or c>ae.MAX_ROWS then return a end;local e=al(b,c)
if d==nil or d==""then a.cells[e]=
nil else a.cells[e]=tostring(d)if b>a.cols then a.cols=b end;if
c>a.rows then a.rows=c end end;return a end;function ae.raw(a,b,c)return a.cells[al(b,c)]or""end
function ae.width(a,b)return
a.colw[b]or a.gwidth or ae.DEFAULT_WIDTH end
function ae.cellFmt(a,b,c)return a.fmt[al(b,c)]or a.gfmt or"G"end;local aq={["'"]="L",['"']="R",["^"]="C",["\\"]="REP"}
ae.PREFIX_ALIGN=aq
function ae.classify(a)if a==nil or a==""then return"empty"end;local b=a:sub(1,1)
local c=aq[b]if c then return"label",a:sub(2),c end
if b=="="then return ax,a:sub(2)end;local d=tonumber(a)
if d and a:find("^[%d%.%-%+]")then return am,d end
if

b=="+"or b=="@"or b=="("or b=="-"or b=="#"or b=="."or b:find("%d")or b=="$"then return ax,a end;return"label",a,nil end;local aV={["<="]=true,[">="]=true,["<>"]=true}
local aW={["+"]=true,["-"]=true,["*"]=true,["/"]=true,["%"]=true,["^"]=true,["="]=true,["<"]=true,[">"]=true,["&"]=true}local aX={["#AND#"]=true,["#OR#"]=true,["#NOT#"]=true}
local function aH(b,a)
local c=b:match("^%$?%a+%$?%d+",a)if not c then return nil end;local d=b:sub(a+#c,a+#c)if d:match("[%w_]")then
return nil end;if not ae.parseRef(c)then return nil end;return c end
function ae.tokenize(a)local c,b,d={},1,#a
while b<=d do local e=a:sub(b,b)
if#c>ae.MAX_TOKENS then return nil,ae.E_DEPTH end
if e==" "or e=="\t"then b=b+1 elseif e=='"'then local g,f={},b+1
while f<=d do local h=a:sub(f,f)if h=='"'then if
a:sub(f+1,f+1)=='"'then g[#g+1]='"'f=f+2 else break end else
g[#g+1]=h;f=f+1 end end;if f>d then return nil,ae.E_SYNTAX end
c[#c+1]={t="str",v=table.concat(g)}b=f+1 elseif e:match("%d")or
(e=="."and a:sub(b+1,b+1):match("%d"))then
local f=a:match("^%d*%.?%d+",b)or a:match("^%d+",b)local g=a:match("^[eE][%+%-]?%d+",b+#f)if g then f=f..g end
c[#c+1]={t="num",v=tonumber(f)}b=b+#f elseif e=="#"then local f=a:match("^#%a+#",b)
if f and aX[f:upper()]then
c[#c+1]={t="op",v=f:upper()}b=b+#f elseif a:sub(b,b+4):upper()=="#REF!"then
c[#c+1]={t="err",v=ae.E_REF}b=b+5 else return nil,ae.E_SYNTAX end elseif e=="$"or e:match("%a")then local f=aH(a,b)
if f then local g=b+#f;local h=0
if
a:sub(g,g+1)==".."then h=2 elseif a:sub(g,g)==":"or a:sub(g,g)=="."then h=1 end;local i=h>0 and aH(a,g+h)or nil
if i then
local j,k,n,o=ae.parseRef(f)local l,m,p,q=ae.parseRef(i)
c[#c+1]={t="range",c1=j,r1=k,c2=l,r2=m}b=g+h+#i elseif h==1 and a:sub(g,g)==":"then return nil,ae.E_REF else
local j,k=ae.parseRef(f)c[#c+1]={t="ref",c=j,r=k}b=g end elseif e=="$"then return nil,ae.E_SYNTAX else local g=a:match("^%a[%w_]*",b)
c[#c+1]={t="name",v=g:upper()}b=b+#g end elseif e=="@"then local f=a:match("^@(%a[%w_]*)",b)
if not f then return nil,ae.E_SYNTAX end;c[#c+1]={t="name",v=f:upper(),at=true}b=b+1+#f else
local f=a:sub(b,b+1)
if aV[f]then c[#c+1]={t="op",v=f}b=b+2 elseif aW[e]then c[#c+1]={t="op",v=e}b=b+1 elseif
e=="("or e==")"or e==","then c[#c+1]={t=e}b=b+1 else return nil,ae.E_SYNTAX end end end;return c end
local function aY(a)local b={toks=a,i=1,nest=0}
function b:peek()return self.toks[self.i]end
function b:next()local c=self.toks[self.i]self.i=self.i+1;return c end
function b:accept(d,c)local e=self:peek()if
e and e.t==d and(c==nil or e.v==c)then return self:next()end end;return b end;local az
local function ar(a,b)a.nest=a.nest+1
if a.nest>ae.MAX_NEST then return nil,ae.E_DEPTH end;local c,d=b(a)a.nest=a.nest-1;return c,d end
local function aI(a)local b=a:next()if not b then return nil,ae.E_SYNTAX end;if b.t=="num"then return
{k="num",v=b.v}end
if b.t=="str"then return{k="str",v=b.v}end;if b.t=="err"then return{k="err",v=b.v}end;if b.t=="ref"then return
{k="ref",c=b.c,r=b.r}end;if b.t=="range"then return
{k="range",c1=b.c1,r1=b.r1,c2=b.c2,r2=b.r2}end;if b.t=="("then
local c,d=ar(a,az)if not c then return nil,d end
if not a:accept(")")then return nil,ae.E_SYNTAX end;return c end
if
b.t=="name"then
if a:accept("(")then local c={}
if not a:accept(")")then
while true do local d,f=ar(a,az)
if not d then return nil,f end;c[#c+1]=d
if a:accept(",")then elseif a:accept(")")then break else return nil,ae.E_SYNTAX end end end;return{k="call",name=b.v,args=c}end;if b.at then return{k="call",name=b.v,args={}}end;if b.v=="TRUE"then return
{k="num",v=1}end
if b.v=="FALSE"then return{k="num",v=0}end;return{k="name",v=b.v}end
if b.t=="op"and(b.v=="-"or b.v=="+")then
local c,d=ar(a,aI)if not c then return nil,d end;return{k="unary",op=b.v,a=c}end;return nil,ae.E_SYNTAX end
local function aJ(a)local b,d=aI(a)if not b then return nil,d end;local c=a:peek()
if c and c.t=="op"and
c.v=="^"then a:next()local e,f=ar(a,aJ)if not e then return nil,f end;return
{k="bin",op="^",a=b,b=e}end;return b end
local function aK(a)local b=a:peek()if
b and b.t=="op"and(b.v=="-"or b.v=="+")then a:next()local c,d=ar(a,aK)if not c then return nil,d end
return{k="unary",op=b.v,a=c}end
return aJ(a)end
local function aA(a,c,b)local d,f=b(a)if not d then return nil,f end
while true do local e=a:peek()if e and e.t=="op"and
c[e.v]then a:next()local g,h=b(a)if not g then return nil,h end
d={k="bin",op=e.v,a=d,b=g}else return d end end end;local aZ={["*"]=true,["/"]=true,["%"]=true}
local a_={["+"]=true,["-"]=true}
local ba={["="]=true,["<>"]=true,["<"]=true,[">"]=true,["<="]=true,[">="]=true}local bb={["#AND#"]=true,["#OR#"]=true,["&"]=true}local function bc(a)
return aA(a,aZ,aK)end;local function bd(a)return aA(a,a_,bc)end;local function be(a)
return aA(a,ba,bd)end
local function aL(a)local b=a:peek()
if
b and b.t=="op"and b.v=="#NOT#"then a:next()local c,d=ar(a,aL)if not c then return nil,d end;return{k="not",a=c}end;return be(a)end;az=function(a)return aA(a,bb,aL)end
function ae.parse(a)
local b,f=ae.tokenize(a)if not b then return nil,f end;if#b==0 then return nil,ae.E_SYNTAX end
local c=aY(b)local d,g=az(c)if not d then return nil,g end
if c:peek()then return nil,ae.E_SYNTAX end;return d end
local function ai(a)if type(a)==am then return a+0.0 end;if type(a)=="boolean"then return
a and 1.0 or 0.0 end;if type(a)==an then if a==""then return 0.0 end
local b=tonumber(a)return b and b+0.0 end;if a==nil then
return 0.0 end;return nil end;ae.toNum=ai
local function ap(a)if a==nil then return""end
if type(a)==am then
if a==math.floor(a)and
math.abs(a)<1e15 then return string.format("%d",a)end;return tostring(a)end;return tostring(a)end;ae.toStr=ap
local function av(a,b)
if a.k=="range"then return math.min(a.c1,a.c2),math.min(a.r1,a.r2),
math.max(a.c1,a.c2),math.max(a.r1,a.r2)end;if a.k=="name"and b.names then local c=b.names[a.v]
if c then return c[1],c[2],c[3],c[4]end end;return nil end;ae.rangeOf=av
local function as(a,b,c)local d={}
for f,e in ipairs(b)do local g,h,i,j=av(e,a)
if g then
for k=g,i do for l=h,j do local m=a.get(k,l)if ah(m)then
return nil,m end;local o=ai(m)
if
o~=nil and not(m==nil or m=="")and type(m)~=an then d[#d+1]=o end end end else local k=c(e)if ah(k)then return nil,k end;local l=ai(k)if l==nil then
return nil,af(ae.E_VALUE)end;d[#d+1]=l end end;return d end;local ag={}
local function aM(c,d,b,a)
ag[c]=function(e,f,g)local h,j=as(e,f,g)if not h then return j end;if#h==0 then
return a and a(b,0)or b end;local i=b;for l,k in ipairs(h)do i=d(i,k)end;return
a and a(i,#h)or i end end;aM("SUM",function(c,d)return c+d end,0)
aM("AVERAGE",function(c,d)
return c+d end,0,function(b,a)if a==0 then return af(ae.E_DIV)end;return b/a end)ag.AVG=function(...)return ag.AVERAGE(...)end
ag.MIN=function(a,b,c)
local d,g=as(a,b,c)if not d then return g end;if#d==0 then return 0 end;local f=d[1]
for h,e in ipairs(d)do if e<f then f=e end end;return f end
ag.MAX=function(a,b,c)local d,g=as(a,b,c)if not d then return g end;if#d==0 then return 0 end;local f=d[1]for h,e in
ipairs(d)do if e>f then f=e end end;return f end
ag.COUNT=function(a,b,c)local d,f=as(a,b,c)if not d then return f end;return#d end
local function aN(a,b,c)local d,h=as(a,b,c)if not d then return nil,h end
if#d==0 then return nil,af(ae.E_DIV)end;local f=0;for j,e in ipairs(d)do f=f+e end;local i=f/#d;local g=0;for j,e in ipairs(d)do
g=g+ (e-i)^2 end;return g/#d end
ag.VAR=function(a,b,c)local d,f=aN(a,b,c)return d or f end
ag.STD=function(a,b,c)local d,f=aN(a,b,c)return d and math.sqrt(d)or f end
local function aj(a,b)
ag[a]=function(e,c,d)if#c~=1 then return af(ae.E_VALUE)end;local f=d(c[1])
if ah(f)then return f end;local g=ai(f)if g==nil then return af(ae.E_VALUE)end;return b(g)end end;aj("ABS",math.abs)
aj("SQRT",function(a)
if a<0 then return af(ae.E_VALUE)end;return math.sqrt(a)end)aj("FLOOR",math.floor)aj("CEIL",math.ceil)ag.CEILING=function(...)return
ag.CEIL(...)end;aj("INT",function(a)
return math.floor(a)end)
aj("EXP",math.exp)
aj("LN",function(a)if a<=0 then return af(ae.E_VALUE)end;return math.log(a)end)
aj("LOG",function(a)if a<=0 then return af(ae.E_VALUE)end;return math.log(a,10)end)aj("SIN",math.sin)aj("COS",math.cos)
aj("TAN",math.tan)
aj("ASIN",function(a)if a<-1 or a>1 then return af(ae.E_VALUE)end;return
math.asin(a)end)
aj("ACOS",function(a)if a<-1 or a>1 then return af(ae.E_VALUE)end;return
math.acos(a)end)aj("ATAN",math.atan)
local function at(d,a,c,b)
if#a~=b then return nil,af(ae.E_VALUE)end;local e={}
for f=1,b do local g=c(a[f])if ah(g)then return nil,g end;local h=ai(g)if h==nil then return nil,
af(ae.E_VALUE)end;e[f]=h end;return e end
ag.PI=function(b,a)if#a~=0 then return af(ae.E_VALUE)end;return math.pi end
ag.ATAN2=function(a,b,c)local d,f=at(a,b,c,2)if not d then return f end;if d[1]==0 and d[2]==0 then return
af(ae.E_DIV)end;return math.atan(d[2],d[1])end
ag.ROUND=function(c,a,b)if#a<1 or#a>2 then return af(ae.E_VALUE)end
local d=b(a[1])if ah(d)then return d end;local f=ai(d)
if f==nil then return af(ae.E_VALUE)end;local g=0
if a[2]then local j=b(a[2])if ah(j)then return j end;g=ai(j)or 0 end;local h=10^g;local e=f*h;local i=(e>=0)and math.floor(e+0.5)or
math.ceil(e-0.5)return i/h end
ag.POWER=function(a,b,c)local d,f=at(a,b,c,2)if not d then return f end;return d[1]^d[2]end
ag.MOD=function(a,b,c)local d,f=at(a,b,c,2)if not d then return f end
if d[2]==0 then return af(ae.E_DIV)end;return d[1]%d[2]end
ag.PMT=function(a,b,c)local d,i=at(a,b,c,3)if not d then return i end;local h,f,g=d[1],d[2],d[3]if g<=0 then return
af(ae.E_VALUE)end;if f==0 then return h/g end;return h*f/
(1- (1+f)^-g)end
ag.PV=function(a,b,c)local d,i=at(a,b,c,3)if not d then return i end;local g,f,h=d[1],d[2],d[3]if f==0 then
return g*h end;return g* (1- (1+f)^-h)/f end
ag.FV=function(a,b,c)local d,i=at(a,b,c,3)if not d then return i end;local g,f,h=d[1],d[2],d[3]if f==0 then
return g*h end;return g* ((1+f)^h-1)/f end
ag.NPV=function(c,a,b)if#a<2 then return af(ae.E_VALUE)end;local g=ai(b(a[1]))if g==
nil then return af(ae.E_VALUE)end;local d={}
for e=2,#a do d[#d+1]=a[e]end;local h,i=as(c,d,b)if not h then return i end;local f=0;for e,j in ipairs(h)do
f=f+j/ (1+g)^e end;return f end
ag.IF=function(c,a,b)if#a<2 or#a>3 then return af(ae.E_VALUE)end
local d=b(a[1])if ah(d)then return d end;local e;if type(d)=="boolean"then e=d else local f=ai(d)
e=(f~=nil and f~=0)end;if e then return b(a[2])end;if a[3]then
return b(a[3])end;return 0 end
ag.AND=function(c,a,b)for e,d in ipairs(a)do local f=b(d)if ah(f)then return f end;local g=ai(f)
if g==nil or g==0 then return 0 end end;return 1 end
ag.OR=function(c,a,b)for e,d in ipairs(a)do local f=b(d)if ah(f)then return f end;local g=ai(f)
if g~=nil and g~=0 then return 1 end end;return 0 end
ag.NOT=function(c,a,b)if#a~=1 then return af(ae.E_VALUE)end;local d=b(a[1])
if ah(d)then return d end;local e=ai(d)return(e==nil or e==0)and 1 or 0 end
ag.TRUE=function(b,a)if#a~=0 then return af(ae.E_VALUE)end;return 1 end
ag.FALSE=function(b,a)if#a~=0 then return af(ae.E_VALUE)end;return 0 end;ag.NA=function(a,b)return af(ae.E_NA)end;ag.ERR=function(a,b)return
af(ae.E_ERR)end;local function aB(a,b)
ag[a]=function(e,c,d)if#c~=1 then
return af(ae.E_VALUE)end;return b(d(c[1]))and 1 or 0 end end
aB("ISERR",function(a)return ah(a)end)
aB("ISNA",function(a)return ah(a)and a.e==ae.E_NA end)
aB("ISNUMBER",function(a)return type(a)==am or a==nil end)
aB("ISSTRING",function(a)return type(a)==an end)
ag.CHOOSE=function(c,a,b)if#a<2 then return af(ae.E_VALUE)end;local d=ai(b(a[1]))if
d==nil then return af(ae.E_VALUE)end;d=math.floor(d)
if not(d>=0 and d<=
#a-2)then return af(ae.E_VALUE)end;return b(a[d+2])end
local function aO(a)
return
function(b,c,d)if#c~=3 then return af(ae.E_VALUE)end;local h=d(c[1])
if ah(h)then return h end;local e,g,j,k=av(c[2],b)if not e then return af(ae.E_VALUE)end
local f=ai(d(c[3]))if f==nil then return af(ae.E_VALUE)end;f=math.floor(f)local l=a and
(k-g+1)or(j-e+1)
local m=a and(j-e)or(k-g)if not(f>=0 and f<=m)then return af(ae.E_REF)end
local i
for n=0,l-1 do local p,q=a and e or(e+n),a and(g+n)or g
local o=b.get(p,q)
if type(h)==an then if
type(o)==an and ae.lower(o)==ae.lower(h)then i=n;break end else
local r=type(o)==am and o or nil;if r~=nil then if r<=ai(h)then i=n else break end end end end;if not i then return af(ae.E_NA)end
if a then return b.get(e+f,g+i)end;return b.get(e+i,g+f)end end;ag.VLOOKUP=aO(true)ag.HLOOKUP=aO(false)local function ak(d,a,b,c)local e=b(a[c])
if ah(e)then return nil,e end;return ap(e)end;local function aC(d,a,b,c)local e=b(a[c])if ah(e)then
return nil,e end;local f=ai(e)
if f==nil then return nil,af(ae.E_VALUE)end;return f end
local function au(a,b,c,d)
local f,g=aC(a,b,c,d)if not f then return nil,g end
if f~=f then return nil,af(ae.E_VALUE)end
return math.floor(math.max(-1e6,math.min(1e6,f)))end
ag.LEN=function(b,a,c)if#a~=1 then return af(ae.E_VALUE)end;local d,f=ak(b,a,c,1)return d and
ae.ulen(d)or f end;ag.LENGTH=function(...)return ag.LEN(...)end
ag.UPPER=function(b,a,c)if#a~=1 then return
af(ae.E_VALUE)end;local d,f=ak(b,a,c,1)return
d and ae.upper(d)or f end
ag.LOWER=function(b,a,c)if#a~=1 then return af(ae.E_VALUE)end;local d,f=ak(b,a,c,1)return d and
ae.lower(d)or f end
ag.PROPER=function(b,a,c)if#a~=1 then return af(ae.E_VALUE)end;local d,f=ak(b,a,c,1)if not d then return
f end;return
(ae.lower(d):gsub("[%a\128-\255]+",function(e)return ae.upper(ae.usub(e,1,1))..
ae.usub(e,2)end))end
ag.TRIM=function(b,a,c)if#a~=1 then return af(ae.E_VALUE)end;local d,f=ak(b,a,c,1)if not d then
return f end;return
(d:gsub("^%s+",""):gsub("%s+$",""):gsub("%s+"," "))end
ag.LEFT=function(b,a,c)if#a~=2 then return af(ae.E_VALUE)end;local f,g=ak(b,a,c,1)if not f then
return g end;local d,h=au(b,a,c,2)if not d then return h end;if d<0 then
return af(ae.E_VALUE)end;return ae.usub(f,1,d)end
ag.RIGHT=function(b,a,c)if#a~=2 then return af(ae.E_VALUE)end;local f,g=ak(b,a,c,1)if not f then
return g end;local d,h=au(b,a,c,2)if not d then return h end;if d<0 then
return af(ae.E_VALUE)end;if d==0 then return""end;return
ae.usub(f,ae.ulen(f)-d+1)end
ag.MID=function(b,a,c)if#a~=3 then return af(ae.E_VALUE)end;local g,h=ak(b,a,c,1)if not g then
return h end;local d,i=au(b,a,c,2)if not d then return i end;local f,j=au(b,a,c,3)if not f then
return j end;if d<0 or f<0 then return af(ae.E_VALUE)end;return ae.usub(g,d+1,
d+f)end
ag.FIND=function(b,a,c)if#a<2 or#a>3 then return af(ae.E_VALUE)end
local g,i=ak(b,a,c,1)if not g then return i end;local d,j=ak(b,a,c,2)if not d then return j end;local f=0;if a[3]then
local e,k=au(b,a,c,3)if not e then return k end;f=e end;local h=d:find(g,
#ae.usub(d,1,f)+1,true)if not h or f<0 or
f>ae.ulen(d)then return af(ae.E_VALUE)end;return ae.ulen(d:sub(1,
h-1))end
ag.EXACT=function(b,a,c)if#a~=2 then return af(ae.E_VALUE)end;local d,g=ak(b,a,c,1)if not d then
return g end;local f,h=ak(b,a,c,2)if not f then return h end
return d==f and 1 or 0 end
ag.REPEAT=function(b,a,c)if#a~=2 then return af(ae.E_VALUE)end;local d,g=ak(b,a,c,1)if not d then return
g end;local f,h=au(b,a,c,2)if not f then return h end
if d==""then return""end;if f<0 or#d*f>512 then return af(ae.E_VALUE)end
return d:rep(f)end
ag.STRING=function(b,a,c)if#a~=2 then return af(ae.E_VALUE)end;local g,h=aC(b,a,c,1)if not g then return
h end;local f,i=aC(b,a,c,2)if not f then return i end
f=math.max(0,math.min(15,math.floor(f)))return string.format("%."..f.."f",g)end
ag.VALUE=function(b,a,c)if#a~=1 then return af(ae.E_VALUE)end;local d,g=ak(b,a,c,1)if not d then
return g end
local f=tonumber((d:gsub("^%s+",""):gsub("%s+$","")))if f==nil then return af(ae.E_VALUE)end;return f end
ag.CONCAT=function(a,b,c)local d={}
for f,e in ipairs(b)do local g,h,i,j=av(e,a)
if g then
for k=g,i do for l=h,j do local m=a.get(k,l)
if ah(m)then return m end;d[#d+1]=ap(m)end end else local k=c(e)if ah(k)then return k end;d[#d+1]=ap(k)end end;return table.concat(d)end;ae.FUNCS=ag
function ae.evalAst(a,b,c)c=(c or 0)+1;if c>ae.MAX_DEPTH then
return af(ae.E_DEPTH)end;local function e(f)return ae.evalAst(f,b,c)end
local d=a.k;if d=="num"or d=="str"then return a.v end
if d=="err"then return af(a.v)end;if d=="ref"then return b.get(a.c,a.r)end;if d=="range"then
return af(ae.E_VALUE)end;if d=="name"then local f,g,h,i=av(a,b)
if not f then return af(ae.E_NAME)end;if f==h and g==i then return b.get(f,g)end
return af(ae.E_VALUE)end
if d==
"unary"then local f=e(a.a)if ah(f)then return f end;if a.op=="+"and type(f)==an then
return f end;local g=ai(f)
if g==nil then return af(ae.E_VALUE)end;return(a.op=="-")and-g or g end
if d=="not"then local f=e(a.a)if ah(f)then return f end;local g=ai(f)return
(g==nil or g==0)and 1 or 0 end;if d=="call"then local g=ag[a.name]if not g then return af(ae.E_NAME)end;return
g(b,a.args,e)end
if d=="bin"then
local i,j=e(a.a),e(a.b)if ah(i)then return i end;if ah(j)then return j end;local f=a.op;if f=="&"then
return ap(i)..ap(j)end
if f=="="or f=="<>"then local l,m=ai(i),ai(j)local k;if
l~=nil and m~=nil then k=(l==m)else k=(ap(i)==ap(j))end;if f=="="then return
k and 1 or 0 end;return k and 0 or 1 end;local h,g=ai(i),ai(j)
if h==nil or g==nil then return af(ae.E_VALUE)end
if f=="#AND#"then return(h~=0 and g~=0)and 1 or 0 end
if f=="#OR#"then return(h~=0 or g~=0)and 1 or 0 end;if f=="+"then return h+g end;if f=="-"then return h-g end
if f=="*"then return h*g end
if f=="/"then if g==0 then return af(ae.E_DIV)end;return h/g end
if f=="%"then if g==0 then return af(ae.E_DIV)end;return h%g end;if f=="^"then return h^g end
if f=="<"then return(h<g)and 1 or 0 end;if f==">"then return(h>g)and 1 or 0 end;if f=="<="then return
(h<=g)and 1 or 0 end
if f==">="then return(h>=g)and 1 or 0 end;return af(ae.E_SYNTAX)end;return af(ae.E_SYNTAX)end
function ae.evaluator(a)local d,c={},{}local b=a.recalc==aT and{}or nil
local e={names=a.names}
local function g(h,i)local j=al(h,i)local n=d[j]
if n~=nil and
not(b and b[j]~=a.cells[j])then if n=="\0nil"then return nil end;return n end;if c[j]then return af(ae.E_CYCLE)end;local l=a.cells[j]if
l==nil or l==""then return nil end;local k;local p,o=ae.classify(l)
if p==ax then c[j]=true
local m,q=ae.parse(o)
if not m then k=af(q or ae.E_SYNTAX)else k=ae.evalAst(m,e,0)end;c[j]=nil elseif p==am then k=o else k=o end;d[j]=(k==nil)and"\0nil"or k;if b then b[j]=l end;return k end;local f=false
function e.get(h,i)if f then return g(h,i)end;f=true;local k,j=pcall(g,h,i)f=false
if k then return j end;for l in pairs(c)do c[l]=nil end;if tostring(j):find("yielding",1,true)then
error(j,0)end
j=af(tostring(j):find("memory",1,true)and
ae.E_MEM or ae.E_ERR)d[al(h,i)]=j
if b then b[al(h,i)]=a.cells[al(h,i)]end;return j end;e.values=d;return e end
function ae.display(e,a,b,c,d)local f=a.get(b,c)if f==nil then return""end;if ah(f)then return f.e end
if
type(f)==am then if f~=f then return"#NAN!"end;if
f==math.huge or f==-math.huge then return"#INF!"end
if f==math.floor(f)and
math.abs(f)<1e15 then return string.format("%d",f)end
return string.format("%.".. (d or 4).."g",f)end;return tostring(f)end
ae.FORMATS={G="General",F="Fixed",S="Scientific",C="Currency",[","]="Comma",P="Percent",["+"]="+/-",T="Text",H="Hidden"}
local function bf(a)local c=a:sub(1,1)=="-"if c then a=a:sub(2)end
local b=a:reverse():gsub("(%d%d%d)","%1,"):reverse()if b:sub(1,1)==","then b=b:sub(2)end;return
(c and"-"or"")..b end
local function aD(a,b)local d=10^b;local e=math.abs(a)*d;if e>=2^53 then return
string.format("%."..b.."f",a)end
local c=math.floor(e+0.5)/d;if a<0 then c=-c end;return string.format("%."..b.."f",c)end
function ae.formatNumber(a,c,b)c=c or"G"
local e,f=c:sub(1,1),tonumber(c:sub(2))or 2;local d
if a~=a then d="#NAN!"elseif a==math.huge or a==-math.huge then d="#INF!"elseif e=="F"then
d=aD(a,f)elseif e=="S"then d=string.format("%."..f.."E",a)elseif
e=="C"or e==","then
local g,h=aD(math.abs(a),f):match("^(%d+)(.*)$")d=bf(g)..h;if e=="C"then d="$"..d end
if a<0 then d="("..d..")"end elseif e=="P"then d=aD(a*100,f).."%"elseif e=="+"then
local g=math.floor(math.abs(a))
g=math.min(g,(b or ae.MAX_WIDTH)+1)
if g==0 then d="."else d=string.rep(a<0 and"-"or"+",g)end else
if a==math.floor(a)and math.abs(a)<1e15 then
d=string.format("%d",a)else d=string.format("%.10g",a)end
if b and#d>b then for g=9,1,-1 do local h=string.format("%."..g.."g",a)if#h<=b then d=h
break end;d=h end end end;if b and#d>b then return string.rep("*",b),true end;return d end
function ae.cellText(b,f,d,e,a)a=a or ae.width(b,d)local g=b.cells[al(d,e)]if g==nil or
g==""then return"","L"end;local j=ae.cellFmt(b,d,e)if j=="H"then
return"","L"end;local k,h,i=ae.classify(g)
if k=="label"then
if i=="REP"then
if h==""then return"","L"end;return
ae.usub(h:rep(math.ceil(a/ae.ulen(h))+1),1,a),"L"end;i=i or aq[b.gprefix or"'"]or"L"return h,i end;if j=="T"and k==ax then return g,"L"end;local c=f.get(d,e)if c==nil then
return"","L"end;if ah(c)then return c.e,"R"end;if type(c)==am then return
(ae.formatNumber(c,j,a)),"R"end;return tostring(c),"L"end
function ae.spills(a,b,c)local d=a.cells[al(b,c)]if
not d or ae.cellFmt(a,b,c)=="H"then return nil end;local f,g,h=ae.classify(d)if
f~="label"or(h or aq[
a.gprefix or"'"])~="L"then return nil end;local e=ae.ulen(g)return
e>ae.width(a,b)and e or nil end
local function aE(a)return
(a:gsub("\\","\\\\"):gsub("\t","\\t"):gsub("\n","\\n"):gsub("\r",""))end
local function aF(a)local c,b={},1
while b<=#a do local d=a:sub(b,b)
if d=="\\"then local e=a:sub(b+1,b+1)if e=="t"then
c[#c+1]="\t"b=b+2 elseif e=="n"then c[#c+1]="\n"b=b+2 elseif e=="\\"then c[#c+1]="\\"b=b+2 else c[#c+1]=d
b=b+1 end else
c[#c+1]=d;b=b+1 end end;return table.concat(c)end
local function aw(a,b)local c={}for d in pairs(a)do c[#c+1]=d end;table.sort(c,b)return c end
local function aP(c,d)local e,a=ae.unkey(c)local f,b=ae.unkey(d)if a~=b then return a<b end;return e<f end;ae.GRAPH_KEYS={"type","x","a","b","c","title1","title2"}local function aQ(a)return
ae.parseRange(a)~=nil end;local function aR(a)return
ae.parseRef(a)~=nil end;local function aS(a)return#a<=120 end
ae.SETTINGS={print={range=aQ,header=aS,footer=aS,formulas=function(a)return
a=="1"or a=="0"end},sort={range=aQ,k1=aR,k2=aR,o1=function(a)return
a=="A"or a=="D"end,o2=function(a)
return a=="A"or a=="D"end}}
function ae.serialize(a)local b={"TOSCALC2"}for d,c in ipairs(aw(a.cells,aP))do
local e,f=ae.unkey(c)
b[#b+1]=ae.refName(e,f).."\t"..aE(a.cells[c])end;if
(a.gfmt or"G")~="G"then b[#b+1]="#gfmt "..a.gfmt end;if(a.gwidth or
ae.DEFAULT_WIDTH)~=ae.DEFAULT_WIDTH then b[#b+1]="#gwidth "..
a.gwidth end
if(a.gprefix or
"'")~="'"then b[#b+1]="#prefix "..a.gprefix end;if a.recalc==aT then b[#b+1]="#recalc manual"end;for e,d in
ipairs(aw(a.colw))do
b[#b+1]="#width "..ae.colName(d).." "..a.colw[d]end;for d,c in ipairs(aw(a.fmt,aP))do
local e,f=ae.unkey(c)
b[#b+1]="#fmt "..ae.refName(e,f).." "..a.fmt[c]end;for d,c in
ipairs(aw(a.names))do local e=a.names[c]
b[#b+1]="#name "..c..
" "..ae.rangeName(e[1],e[2],e[3],e[4])end;for d,c in
ipairs(ae.GRAPH_KEYS)do local e=a.graph and a.graph[c]
if e~=nil and e~=""then b[#b+1]="#graph "..c.." "..
aE(tostring(e))end end
for d,c in
ipairs({"print","sort"})do local e=a[c]or{}
for d,f in ipairs(aw(ae.SETTINGS[c]))do local g=e[f]if
g~=nil and g~=""and g~=false then if g==true then g="1"end
b[#b+1]="#"..c.." "..f.." "..
aE(tostring(g))end end end;return table.concat(b,"\n")end;local function bg(a)local b=ae.classify(a)
if b==ax and a:sub(1,1)~="="then return"'"..a end;return a end
local function aG(a)if type(a)~=an then
return false end;local b,c=a:sub(1,1),a:sub(2)if
b=="G"or b=="+"or b=="T"or b=="H"then return c==""end
if
b=="F"or b=="S"or b=="C"or b==","or b=="P"then
local e=tonumber(c)return
e~=nil and e>=0 and e<=15 and e==math.floor(e)end;return false end;ae.validFmt=aG
function ae.deserialize(a)local b=ae.new()if type(a)~=an then return b end
a=a:gsub("^\239\187\191","")local e=true;local c=0;local d=not a:find("\n#%l+ %S")
local function f(g)
local j,l=g:match("^(%$?%a+%$?%d+)\t(.*)$")local h,k;if j then h,k=ae.parseRef(j)end;if not h then return false end
local i=aF(l)if d then i=bg(i)end;ae.set(b,h,k,i)return true end
for g in(a.."\n"):gmatch("(.-)\r?\n")do
if e then e=false
if g=="TOSCALC2"then d=false elseif
g~="TOSCALC1"then if g~=""and not f(g)then c=c+1 end end elseif g:sub(1,1)=="#"and not d then
local i,h,k=g:match("^#(%a+) (%S+) ?(.*)$")local j=false
if i=="gfmt"and aG(h)then b.gfmt=h;j=true elseif
i=="gwidth"and tonumber(h)then
b.gwidth=math.max(ae.MIN_WIDTH,math.min(ae.MAX_WIDTH,math.floor(tonumber(h))))j=true elseif i=="prefix"and aq[h]and h~="\\"then b.gprefix=h;j=true elseif
i=="recalc"and(h==aT or h=="auto")then b.recalc=h;j=true elseif i=="width"and
ae.colIndex(h)and tonumber(k)then local l=ae.colIndex(h)if l<=
ae.MAX_COLS then
b.colw[l]=math.max(ae.MIN_WIDTH,math.min(ae.MAX_WIDTH,math.floor(tonumber(k))))j=true end elseif
i=="fmt"and aG(k)then local l,m=ae.parseRef(h)if l then b.fmt[al(l,m)]=k;j=true end elseif
i==
"name"and h:match("^%a[%w_]*$")and not ae.parseRef(h)then local l,m,n,o=ae.parseRange(k)if l then b.names[h:upper()]={l,m,n,o}
j=true end elseif i=="graph"then for m,l in ipairs(ae.GRAPH_KEYS)do if l==h then
b.graph[l]=aF(k)j=true end end elseif(i=="print"or i==
"sort")and ae.SETTINGS[i][h]then
local l=aF(k)
if ae.SETTINGS[i][h](l)then if i=="print"and h=="formulas"then
l=(l=="1")end;b[i][h]=l;j=true end end;if not j then c=c+1 end elseif g~=""then if not f(g)then c=c+1 end end end;b.skipped=c;return b end
function ae.numText(a)if a==math.floor(a)and math.abs(a)<1e15 then return
string.format("%d",a)end;return
string.format("%.15g",a)end
local function bh(c,d,a,b)local f=ae.raw(c,a,b)if
ae.classify(f)==am and f:find("^%-?%d[%d%.]*$")then return f end;local e=d.get(a,b)if
type(e)==am and e==e and math.abs(e)~=math.huge then
return ae.numText(e)end;return ae.display(c,d,a,b)end
function ae.toCSV(a,b)local c={}
for d=1,a.rows do local e={}for f=1,a.cols do local g=bh(a,b,f,d)if g:find('[,"\n]')then g='"'..
g:gsub('"','""')..'"'end
e[#e+1]=g end;while
#e>0 and e[#e]==""do e[#e]=nil end;c[#c+1]=table.concat(e,",")end;while#c>0 and c[#c]==""do c[#c]=nil end
return table.concat(c,"\n")end
function ae.fromCSV(d,a,b,c)b,c=b or 1,c or 1;a=a:gsub("^\239\187\191","")local i,j=0,0
local h=c;local f,n=1,#a;local g,e,k={},{},false
local function l()g[#g+1]=table.concat(e)e={}end
local function m()l()
for p,o in ipairs(g)do
if o~=""then local r=ae.classify(o)if r==ax or aq[o:sub(1,1)]or
o:find("^[%+%-]?0[xX]")then o="'"..o end
local q=b+p-1
if q>ae.MAX_COLS or h>ae.MAX_ROWS then j=j+1 else ae.set(d,q,h,o)i=i+1 end end end;g={}h=h+1 end
while f<=n do local o=a:sub(f,f)
if k then
if o=='"'then if a:sub(f+1,f+1)=='"'then e[#e+1]='"'f=f+1 else
k=false end else e[#e+1]=o end elseif o=='"'and#e==0 then k=true elseif o==","then l()elseif o=="\n"then m()elseif o~="\r"then e[#e+1]=o end;f=f+1 end;if#e>0 or#g>0 then m()end;return i,j end;return ae