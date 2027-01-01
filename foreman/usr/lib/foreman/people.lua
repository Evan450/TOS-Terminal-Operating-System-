local k="string"local j={}j.ROLES={watch=1,work=2,manage=3}
j.NEEDS={either=true,code=true,tape=true,both=true}local l=40;local m,n=6,64;local o=2;local p,q=5,300;local r=32
function j.needs(a,b)local c=
a=="code"or a=="both"or b=="code"or b=="both"
local d=
a=="tape"or a=="both"or b=="tape"or b=="both"return{code=c,tape=d,either=not c and not d}end
function j.needsText(a)if a.either then return"code or card"end;return

a.code and a.tape and"code and card"or a.code and"code"or"card"end
function j.new(a)local b={}local d={}local c={}local f,s
local function e()return
a.fs.writeFileAtomic(a.path,a.serialize.encode({v=1,people=d}))end;b.save=e
function b.load()d={}local z=a.fs.readFile(a.path)
if not z then return not
a.fs.exists(a.path),"cannot read "..a.path end;local y=a.serialize.decode(z,{maxBytes=65536})
if type(y)~=
"table"or type(y.people)~="table"then return false,a.path..
" is damaged; nobody can sign on until it is put back"end
for B,A in pairs(y.people)do
if
type(B)==k and type(A)=="table"and
type(A.name)==k and A.name:lower()==B and j.ROLES[A.role]then d[B]=A;local C=
tonumber(A.fails)or 0;if C>0 then
c["name:"..B]={n=C,untilUp=a.uptime()+b.waitAfter(C),asked=0}end end end;return true end;function b.waitAfter(y)if y<=o then return 0 end;return
math.min(q,p*2^ (y-o-1))//1 end
function b.find(y)return
type(y)==k and d[y:lower()]or nil end
function b.count()local y=0;for z in pairs(d)do y=y+1 end;return y end
function b.list()local y={}
for A,z in pairs(d)do
y[#y+1]={name=z.name,role=z.role,code=z.hash~=nil,card=z.card~=nil,needs=j.needsText(j.needs(a.needs(),z.needs)),by=z.by,seen=z.seen,out=
b.lacks(z)~=nil}end
table.sort(y,function(z,A)return z.name:lower()<A.name:lower()end)return y end
local function x(z,y)
if type(y)~=k or#y<m then return false,
"an access code has at least "..m.." characters"end;if#y>n then
return false,"an access code has at most "..n.." characters"end;if y:lower()==z.name:lower()then return
false,"the code cannot be the name"end
z.salt=a.crypto.salt(16)z.hash=a.crypto.hashPassword(y,z.salt)return true end
function b.lacks(y)local z=j.needs(a.needs(),y.needs)
if z.code and not y.hash then return
y.name.." needs an access code"end
if z.tape and not y.card then return y.name.." needs a card"end
if not y.hash and not y.card then return"give an access code, a card, or both"end end
function b.enroll(y)local A=y.name;if type(A)~=k or#A>24 or
not A:match("^%a[%w_%-]*$")then
return nil,"a name is letters, digits, - and _, up to 24, and begins with a letter"end;if y.role~=
nil and not j.ROLES[y.role]then
return nil,"a role is watch, work or manage"end
if y.needs~=nil and
not j.NEEDS[y.needs]then return nil,"needs is tape, code, either or both"end;local B=b.find(A)if not B and b.count()>=l then return nil,
"the roster is full ("..l..")"end;local z={}for F,G in pairs(B or
{name=A,role="work",by=y.by})do z[F]=G end;z.role,z.needs=
y.role or z.role,y.needs or z.needs;if y.code~=nil then
local F,G=x(z,y.code)if not F then return nil,G end end
if
y.card==false then z.card=nil elseif y.card~=nil then
for G,F in pairs(d)do if F.card==y.card and F~=B then return nil,"that card is "..
F.name.."'s"end end;z.card=y.card end;local C=b.lacks(z)if C and y.card~=false then return nil,C end
z.fails=nil;d[A:lower()]=z;local D,E=e()
if not D then d[A:lower()]=B;return nil,"the roster could not be saved: "..
tostring(E)end;c["name:"..A:lower()]=nil;return z,B==nil end
function b.remove(y)local z=b.find(y)
if not z then return nil,"nobody of that name is on the roster"end;d[y:lower()]=nil;local A,B=e()
if not A then d[y:lower()]=z;return nil,
"the roster could not be saved: "..tostring(B)end;c["name:"..y:lower()]=nil;return z end
local function t(y,z)local A=c[y]
if not A then
if z then local C,B=0,nil
for E,D in pairs(c)do if D.stranger then C=C+1;if
not B or D.untilUp<c[B].untilUp then B=E end end end;if C>=r then c[B]=nil end end;A={n=0,asked=0,stranger=z}c[y]=A end;A.n=A.n+1;A.untilUp=a.uptime()+b.waitAfter(A.n)
return A end
local function g(y)local z=c[y]
local A=z and z.untilUp-a.uptime()or 0;return A>0 and math.ceil(A)or nil end;local h=0;local function i(y)
h=h+ (c[y]and c[y].asked or 0)c[y]=nil end
function b.unlooked(y)local z=h;h=0
for B,A in pairs(c)do if A.asked>0 and(y or A.untilUp<=
a.uptime())then z=z+A.asked
A.asked=0 end end;return z end;local function u(y,z)
return"name:"..y:lower():sub(1,40),"seat:"..tostring(z)end
local function v(y,z)
local A=math.max(g(y)or 0,g(z)or 0)if A<=0 then return nil end;local B=c[z]or c[y]B.asked=B.asked+1;return A end;local function w(y,z,A)t(A)local B=t(z,y==nil)if y then y.fails=B.n;e()end;return
math.max(g(z)or 0,g(A)or 0)end
function b.setCode(z,A,y)
local B=b.find(z)if not B then return nil,"no such person"end
if not B.hash then
if
not(
y.card and y.card.valid and y.card.id==B.card)then return nil,"you have no code yet. To set one, put your card in the drive"end else if type(y.old)~=k or y.old==""then
return nil,"the code you have now has to be typed first"end
local D,E=u(B.name,y.seat)local C=v(D,E)if C then
return nil,"Too many wrong tries. Try again in "..C.." s.",true end
if
a.crypto.verifyPassword(y.old:sub(1,200),B.salt,B.hash)~=true then C=w(B,D,E)return nil,
"that is not the code you have now.".. (C>0 and" Try again in "..C..
" s."or"")end;i(D)i(E)end;return b.enroll({name=B.name,code=A})end
function b.try(y)local D
if y.card and y.card.valid then for M,L in pairs(d)do
if L.card==y.card.id then D=L;break end end end
local I=y.name or(D and D.name)or y.account or""local z=b.find(I)local A=y.code~=""and y.code or nil
local F,G=u(I,y.seat)local H=j.needs(a.needs(),z and z.needs)
local E=z~=nil and D==z
local B={known=z and z.name,tried=
A and(y.card and"code+card"or"code")or(y.card and"card"or"nothing")}
if not(E and not A and not H.code)then local L=v(F,G)if L then
B.wait,B.unasked=L,true;return nil,B end end;local C=false
if A then
if z and z.hash then
C=a.crypto.verifyPassword(A,z.salt,z.hash)==true else f=f or a.crypto.salt(16)s=s or
a.crypto.hashPassword("nobody",f)
a.crypto.verifyPassword(A,f,s)end end;local J=
C and E and"code+card"or C and"code"or E and"card"or nil;local K=J~=nil and
(not A or C)and(not H.code or C)and
(not H.tape or E)
if K then i(F)
i(G)if z.fails then z.fails=nil;e()end;return z,J end;if A or y.card then B.wait=w(z,F,G)end;return nil,B end;return b end;return j