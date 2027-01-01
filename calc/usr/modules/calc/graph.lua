local h=require("calc.sheet")local g={}g.SERIES={"a","b","c"}
g.BAR={full="\226\150\136",half="\226\150\132"}g.MONO_BAR={a="#",b="=",c="%"}g.POINT={a="*",b="o",c="+"}
local k=math.huge;local function l(a)
return
type(a)=="number"and a==a and a~=k and a~=-k and a or nil end
function g.values(b,c,a,d)
if not a or a==""then return nil end;local f,n,o,p
if b.names[a:upper()]then local q=b.names[a:upper()]
f,n,o,p=q[1],q[2],q[3],q[4]else f,n,o,p=h.parseRange(a)end;if not f then return nil end;local m={}local e=0
if(p-n)>= (o-f)then
for q=n,p do for r=f,o do e=e+1
local s=c.get(r,q)
if d then m[e]=
(s~=nil and not h.isErr(s))and h.toStr(s)or""else m[e]=l(s)end end end else for q=f,o do
for s=n,p do e=e+1;local r=c.get(q,s)if d then
m[e]=
(r~=nil and not h.isErr(r))and h.toStr(r)or""else m[e]=l(r)end end end end;m.n=e;return m end
function g.collect(a,b)local d=a.graph or{}
local c={type=d.type or"bar",title1=d.title1,title2=d.title2,series={}}c.x=g.values(a,b,d.x,true)local e=c.x and c.x.n or 0
for m,f in
ipairs(g.SERIES)do local n=g.values(a,b,d[f])if n then
c.series[#c.series+1]={key=f,v=n}if n.n>e then e=n.n end end end;c.n=e;return c end
local function j(a)if a<=0 then return 0 end
local b=10^math.floor(math.log(a,10))
for d,c in ipairs({1,2,5,10})do if c*b>=a-1e-9 then return c*b end end;return 10*b end;g.niceCeil=j
local function i(a)local b;if math.abs(a)>=1e6 then b=string.format("%.3g",a)elseif a==
math.floor(a)then b=string.format("%d",a)else
b=string.format("%.3g",a)end;return b end
function g.render(a,b,c,d)
if#a.series==0 then return nil,"no data range: set A (and B, C) first"end;if a.n==0 then return nil,"the data ranges are empty"end
local r,w={},{}for C=1,c do r[C]={}w[C]={}for D=1,b do r[C][D]=" "end end;local function f(C,D,E,F)
if
C>=1 and C<=b and D>=1 and D<=c then r[D][C]=E;w[D][C]=F end end
local function s(C,D,E,F)local G=0;for H in
E:gmatch("[%z\1-\127\194-\244][\128-\191]*")do f(C+G,D,H,F)G=G+1 end end;local m=1
for D,C in ipairs({a.title1,a.title2})do if C and C~=""then
s(math.max(1,
(b-h.ulen(C))//2+1),m,h.usub(C,1,b),"title")m=m+1 end end;if m>1 then m=m+1 end;local e,n=0,0;for D,C in ipairs(a.series)do
for E=1,a.n do local F=C.v[E]if F then if F<e then e=F end;if F>n then
n=F end end end end;n=j(n)
e=-j(-e)if n==e then n=e+1 end;local u=math.max(#i(n),#i(e))+1;local o=u+
2;local t=c-2;local y=t-m+1;if y<3 or b-o<a.n then
return nil,"the screen is too small for this graph"end;local B=b-o+1;local function x(C)return t-
(C-e)/ (n-e)* (y-1)end;for C=m,t do
f(o-1,C,"|","axis")end;local p=math.floor(x(0)+0.5)for C=o,b do
f(C,p,"-","axis")end;f(o-1,p,"+","axis")s(1,m,
string.rep(" ",u-#i(n))..i(n),"axis")
s(1,t,string.rep(" ",
u-#i(e))..i(e),"axis")if p~=m and p~=t then
s(1,p,string.rep(" ",u-1).."0","axis")end;local q=math.floor(B/a.n)
local z=#a.series;if a.type~="line"and q<z then
return nil,"too many points for bars: draw lines, or fewer of them"end
if a.type=="line"then
for D,C in
ipairs(a.series)do local E,F
for G=1,a.n do local H=C.v[G]
if H then
local I=o+ (G-1)*q+math.floor(q/2)local J=math.floor(x(H)+0.5)
if E then
local K=math.max(math.abs(I-E),math.abs(J-F))
for L=1,K-1 do
local N=E+math.floor((I-E)*L/K+0.5)local M=F+math.floor((J-F)*L/K+0.5)if
r[M]and r[M][N]==" "then f(N,M,".",C.key)end end end;f(I,J,g.POINT[C.key],C.key)E,F=I,J else E,F=nil,nil end end end else local C=math.max(1,math.floor((q-1)/z))
for E,D in
ipairs(a.series)do
for F=1,a.n do local G=D.v[F]
if G and G~=0 then local I=o+ (F-1)*q+ (E-1)*C
local H=x(G)
local J=d and g.MONO_BAR[D.key]or g.BAR.full
local K=d and g.MONO_BAR[D.key]or g.BAR.half
if G>0 then local L=math.floor(H+0.5)for M=p-1,L,-1 do
for N=I,I+C-1 do f(N,M,J,D.key)end end
if H-math.floor(H)>=0.25 and H-
math.floor(H)<0.75 then for M=I,I+C-1 do
f(M,math.floor(H),K,D.key)end end else
for L=p+1,math.floor(H+0.5)do for M=I,I+C-1 do f(M,L,J,D.key)end end end end end end end;if a.x then
for C=1,a.n do
local D=h.usub(a.x[C]or"",1,math.max(1,q-1))s(o+ (C-1)*q,t+1,D,"axis")end end;local v=o
for D,C in ipairs(a.series)do
local E=
a.type=="line"and g.POINT[C.key]or(d and g.MONO_BAR[C.key]or
g.BAR.full)f(v,c,E,C.key)s(v+2,c,C.key:upper(),"axis")v=v+5 end;local A={}for C=1,c do A[C]=table.concat(r[C])end;return A,w end;return g