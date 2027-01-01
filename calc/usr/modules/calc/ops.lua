local y,z="formula","number"local n=require("calc.sheet")local o={}
local p,r=n._key,n.unkey
local function t(b,a)local c=b:match("^%$?%a+%$?%d+",a)if not c then return nil end;if
b:sub(a+#c,a+#c):match("[%w_]")then return nil end
if not n.parseRef(c)then return nil end;return c end
function o.rewrite(a,b,c)local g,d,h,f={},1,#a,false;local function e(i)g[#g+1]=i end
while d<=h do local i=a:sub(d,d)
if i==
'"'then local k=d+1
while k<=h do if a:sub(k,k)=='"'then
if a:sub(k+1,k+1)=='"'then k=k+2 else break end else k=k+1 end end;e(a:sub(d,k))d=k+1 elseif i:match("%d")or(i=="."and
a:sub(d+1,d+1):match("%d"))then local j=
a:match("^%d*%.?%d+",d)or a:match("^%d+",d)local k=a:match("^[eE][%+%-]?%d+",
d+#j)if k then j=j..k end;e(j)d=d+#j elseif i=="@"then local j=
a:match("^@[%a_][%w_]*",d)or"@"e(j)d=d+#j elseif i=="#"then local j=
a:match("^#%a+[#!]",d)or"#"e(j)d=d+#j elseif i=="$"or i:match("%a")then
local j=t(a,d)
if not j then local k=a:match("^[%a_][%w_]*",d)or i;e(k)d=d+#k else
local k=d+#j;local l=""if a:sub(k,k+1)==".."then l=".."elseif
a:sub(k,k)==":"or a:sub(k,k)=="."then l=a:sub(k,k)end;local m=
l~=""and t(a,k+#l)or nil;local C,D,A,B=n.parseRef(j)
if m then
local H,I,E,F=n.parseRef(m)local G,J,K,L=c(C,D,H,I,A,B,E,F)if G==nil then e(n.E_REF)f=true else local M=n.refName(G,J,A,B)..l..
n.refName(K,L,E,F)
if M~=j..l..m then f=true end;e(M)end
d=k+#l+#m else local E,F=b(C,D,A,B)if E==nil then e(n.E_REF)f=true else local G=n.refName(E,F,A,B)if G~=j then
f=true end;e(G)end;d=k end end else e(i)d=d+1 end end;return table.concat(g),f end;local function q(a,b)return
a>=1 and b>=1 and a<=n.MAX_COLS and b<=n.MAX_ROWS end
function o.shift(a,b,c)
local e=n.classify(a)if e~=y then return a end
local function d(f,g,h,i)local j=h and f or f+b;local k=i and g or g+c;if
not q(j,k)then return nil end;return j,k end;return
(o.rewrite(a,d,function(f,g,h,i,j,k,l,m)local A,C=d(f,g,j,k)local B,D=d(h,i,l,m)
if not A or not B then return nil end;return A,C,B,D end))end
local function s(a,b,c)local d=0
for g,f in pairs(a.cells)do if n.classify(f)==y then local h,i=o.rewrite(f,b,c)if i then
a.cells[g]=h;d=d+1 end end end
local function e(f,g,h,i)f,g,h,i=c(f,g,h,i)if f then
return math.min(f,h),math.min(g,i),math.max(f,h),math.max(g,i)end end
for g,f in pairs(a.names)do local h,i,j,k=e(f[1],f[2],f[3],f[4])a.names[g]=
h and{h,i,j,k}or nil end
for f,g in
pairs({print={"range"},sort={"range"},graph={"x","a","b","c"}})do
for i,h in ipairs(g)do local j,k,l,m=n.parseRange(a[f][h]or"")if j then
j,k,l,m=e(j,k,l,m)
a[f][h]=j and n.rangeName(j,k,l,m)or nil end end end
for f,g in pairs({k1="o1",k2="o2"})do
local h,i=n.parseRef(a.sort[f]or"")
if h then h,i=b(h,i)if h then a.sort[f]=n.refName(h,i)else
a.sort[f],a.sort[g]=nil,nil end end end;return d end
local function u(a,b,c,d,e)local f,g={},{}
for h=b,d do for i=c,e do local j=p(h,i)
f[#f+1]={c=h,r=i,raw=a.cells[j],fmt=a.fmt[j]}end end;return f end
function o.copy(e,f,g,h,i,a,b,c,d)c,d=c or a,d or b;local m,A=h-f+1,i-g+1;local B=u(e,f,g,h,i)local j={}
if
m==1 and A==1 then for C=a,c do for D=b,d do j[#j+1]={C,D}end end elseif A==1 then for C=b,d do
j[#j+1]={a,C}end elseif m==1 then for C=a,c do j[#j+1]={C,b}end else j[1]={a,b}end;local k,l=0,0
for D,C in ipairs(j)do local E,F=C[1]-f,C[2]-g
for D,G in ipairs(B)do local H,I=G.c+E,G.r+F
if q(H,I)then local J=
G.raw and o.shift(G.raw,E,F)or nil
n.set(e,H,I,J)e.fmt[p(H,I)]=G.fmt;k=k+1 elseif G.raw then l=l+1 end end end;return k,l end
function o.move(a,b,c,f,g,d,e)local i,j=d-b,e-c;if i==0 and j==0 then return 0 end;local m,A=f-b+1,g-c+1
if not q(
d+m-1,e+A-1)then return nil,"the block would fall off the sheet"end
local function B(h,D)return h>=b and h<=f and D>=c and D<=g end
local function C(h,D)return h>=d and h<d+m and D>=e and D<e+A end
local function k(h,D)if B(h,D)then return h+i,D+j end;if C(h,D)then return nil end;return h,D end;local l=u(a,b,c,f,g)
s(a,k,function(h,D,E,F)local G,I=k(h,D)local H,J=k(E,F)
if not G or not H then return nil end;return G,I,H,J end)for D,h in ipairs(l)do local E=p(h.c,h.r)h.raw=a.cells[E]a.cells[E]=nil
a.fmt[E]=nil end
for D,h in ipairs(l)do
n.set(a,h.c+i,h.r+j,h.raw)a.fmt[p(h.c+i,h.r+j)]=h.fmt end;return#l end
local function v(a,c,b)local d,e=a.cells,a.fmt;a.cells,a.fmt={},{}for f,g in pairs(d)do local h,i=b(r(f))if h then
n.set(a,h,i,g)end end
for g,h in pairs(e)do local i,j=r(g)
local f,k=b(i,j)if f then a.fmt[p(f,k)]=h end end;if c=="col"then local f={}
for g,h in pairs(a.colw)do local i=b(g,1)if i then f[i]=h end end;a.colw=f end end
local function w(a)local function b(f,g)if a=="row"then return g end;return f end;local function c(g,h,f)
if a=="row"then return g,f end;return f,h end
local function d(g,h,f)f=f or 1;local k,i=a=="row"and n.MAX_ROWS or
n.MAX_COLS,nil
for l in pairs(g.cells)do local m=b(r(l))if
m>=h and m+f>k and m< (i or k+1)then i=m end end
if i then local function l(m)return
a=="row"and"row "..m or"column "..n.colName(m)end;return nil,
string.format("No room: %s is in use, and the sheet ends at %s.",l(i),l(k))end;local function j(l,m)local A=b(l,m)if A>=h then A=A+f end;local B,C=c(l,m,A)
if not q(B,C)then return nil end;return B,C end
s(g,j,function(A,B,l,m)
local D,F=j(A,B)local C,E=j(l,m)if not D then return nil end;if not C then
C,E=c(l,m,a=="row"and n.MAX_ROWS or n.MAX_COLS)end;return D,F,C,E end)v(g,a,j)return true end
local function e(h,f,g)g=g or 1;local i=f+g-1
local function j(k,l)local m=b(k,l)if m>=f and m<=i then return nil end;if m>i then
m=m-g end;return c(k,l,m)end
s(h,j,function(k,l,m,A)local B,C=b(k,l),b(m,A)if B>C then B,C=C,B end;local D=(B>=f and B<=i)and f or(B>i and B-
g or B)
local E=(
C>=f and C<=i)and(f-1)or(C>i and C-g or C)if D>E then return nil end;local F,G=c(k,l,D)local H,I=c(m,A,E)return F,G,H,I end)v(h,a,j)end;return d,e end;o.insertRows,o.deleteRows=w("row")o.insertCols,o.deleteCols=w("col")
local function x(c,d,e)local a=(c==
nil or c=="")and 3 or
(type(c)==z and 1 or 2)
local f=
(d==nil or d=="")and 3 or(type(d)==z and 1 or 2)if a~=f then return(a<f)and-1 or 1 end;if a==3 then return 0 end;if a==2 then
c,d=n.lower(tostring(c)),n.lower(tostring(d))end;if c==d then return 0 end;local b=c<d
if not e then b=not b end;return b and-1 or 1 end
function o.sort(a,c,d,e,f,g,h,b,i)local l=n.evaluator(a)local j={}for m=d,f do local A=l.get(g,m)
local B=b and l.get(b,m)or nil;if n.isErr(A)then A=A.e end;if n.isErr(B)then B=B.e end
j[#j+1]={r=m,k1=A,k2=B}end
for m=2,#j do
local B=j[m]local A=m-1
while A>=1 do local C=x(B.k1,j[A].k1,h~=false)if C==0 and b then C=x(B.k2,j[A].k2,i~=
false)end;if C<0 then j[A+1]=j[A]
A=A-1 else break end end;j[A+1]=B end;local k={}
for A,m in ipairs(j)do local B={}for C=c,e do local D=p(C,m.r)
B[C]={raw=a.cells[D],fmt=a.fmt[D]}end;k[#k+1]={from=m.r,cells=B}end
for A,m in ipairs(k)do local B=d+A-1;for C=c,e do local D=m.cells[C]local E=
D.raw and o.shift(D.raw,0,B-m.from)or nil;n.set(a,C,B,E)
a.fmt[p(C,B)]=D.fmt end end;return#j end
function o.fill(c,d,e,f,g,h,a,b)a=a or 1;local i,j=0,math.abs(a)*1e-6
for k=d,f do for l=e,g do local m=h+i*a;if
b and(
(a>=0 and m>b+j)or(a<0 and m<b-j))then return i end;n.set(c,k,l,n.toStr(m))
i=i+1 end end;return i end
function o.values(a,b,c,d,e,f,g)local j=n.evaluator(a)local h={}
for k=b,d do
for l=c,e do local m=a.cells[p(k,l)]
if
n.classify(m)==y then local A=j.get(k,l)
if type(A)==z and A==A and
math.abs(A)~=math.huge then m=n.numText(A)elseif type(A)=="string"then m="'"..A else
m=
A~=nil and"'"..n.display(a,j,k,l)or nil end end;h[#h+1]={c=f+ (k-b),r=g+ (l-c),raw=m}end end;local i=0;for l,k in ipairs(h)do
if q(k.c,k.r)then n.set(a,k.c,k.r,k.raw)elseif k.raw then i=i+1 end end;return#h-i,i end;function o.erase(a,b,c,d,e)local f=0
for g=b,d do for h=c,e do
if a.cells[p(g,h)]then a.cells[p(g,h)]=nil;f=f+1 end end end;return f end
function o.format(a,b,c,d,e,f)for g=b,d
do for h=c,e do a.fmt[p(g,h)]=f end end end
function o.label(a,b,c,d,e,f)local g=0
for h=b,d do
for i=c,e do local j=a.cells[p(h,i)]if j then local k,l,m=n.classify(j)
if k=="label"and m~=
"REP"then a.cells[p(h,i)]=f..l;g=g+1 end end end end;return g end
function o.validName(a)
if
type(a)~="string"or not a:match("^%a[%w_]*$")or#a>15 then return false end;if n.parseRef(a)then return false end
if n.FUNCS[a:upper()]then return false end
if a:upper()=="TRUE"or a:upper()=="FALSE"then return false end;return true end;return o