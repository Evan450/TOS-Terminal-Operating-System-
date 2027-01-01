local w,E="the compressed data is damaged","the file stops early"local v={}
local u,F,x=string.byte,string.char,math.floor;local G=table.unpack;v.MAX_SIDE=8192
local function y(a,b)local d,c,e={},{},{}for f=0,15 do d[f]=0 end;for f=0,b-1 do d[a[f]]=
d[a[f]]+1 end;c[1]=0
for f=1,14 do c[f+1]=c[f]+d[f]end
for f=0,b-1 do local g=a[f]if g~=0 then e[c[g]]=f;c[g]=c[g]+1 end end;return{count=d,symbol=e}end
local H={3,4,5,6,7,8,9,10,11,13,15,17,19,23,27,31,35,43,51,59,67,83,99,115,131,163,195,227,258}
local I={0,0,0,0,0,0,0,0,1,1,1,1,2,2,2,2,3,3,3,3,4,4,4,4,5,5,5,5,0}
local J={1,2,3,4,5,7,9,13,17,25,33,49,65,97,129,193,257,385,513,769,1025,1537,2049,3073,4097,6145,8193,12289,16385,24577}
local K={0,0,0,0,1,1,2,2,3,3,4,4,5,5,6,6,7,7,8,8,9,9,10,10,11,11,12,12,13,13}local L={16,17,18,0,8,7,9,6,10,5,11,4,12,3,13,2,14,1,15}local B,C
local function D(c,a,d,b)
local g,f=0,0;local k,l=#c,1;if b then k=a-1 end;local function h()while a>k do local O=b and b[l]if not O then error(E,0)end;a,k,l=O[1],O[2],
l+1 end;local t=u(c,a)a=a+1
return t end;local function e(t)local O,P=0,1
for Q=1,t
do if f==0 then g,f=h(),8 end;local R=g%2;g=(g-R)/2;f=f-1;O=O+R*P;P=P*2 end;return O end
local function m(t)
local O,P,Q=0,0,0;local R,S=t.count,t.symbol
for T=1,15 do if f==0 then g,f=h(),8 end;local V=g%2;g=(g-V)/2;f=f-1;O=
O+V;local U=R[T]if O-U<P then return S[Q+ (O-P)]end;Q=Q+U
P=(P+U)*2;O=O*2 end;error(w,0)end;local q,j,n,i,o={},0,{},0,0
local function p(t)i=i+1;n[i]=t;o=o+1;if i==128 then q[j]=F(G(n,1,128))
j,i=(j+1)%257,0 end;return d(t)end
local function s(t)local O=i-t;if O>=0 then return n[O+1]end;local P=O%128;return u(q[(j+ (O-P)/128)%
257],P+1)end
local function r(t,O)
while true do local P=m(t)
if P<256 then if p(P)then return true end elseif P==256 then return false else P=P-256;local Q=H[P]if not Q then
error(w,0)end;local U=Q+e(I[P])local R=m(O)+1;local S=J[R]
if not S then error(w,0)end;local T=S+e(K[R])if T>o then error(w,0)end;for V=1,U do
if p(s(T))then return true end end end end end
while true do local O=e(1)local t=e(2)
if t==0 then f=0;local P=h()+h()*256;h()h()for Q=1,P do
if p(h())then return end end elseif t==1 then
if not B then local P={}for R=0,143 do P[R]=8 end
for R=144,255 do P[R]=9 end;for R=256,279 do P[R]=7 end;for R=280,287 do P[R]=8 end;B=y(P,288)local Q={}
for R=0,29 do Q[R]=5 end;C=y(Q,30)end;if r(B,C)then return end elseif t==2 then local Q,S,W=e(5)+257,e(5)+1,e(4)+4;local T={}
for Y=0,18 do T[Y]=0 end;for Y=1,W do T[L[Y]]=e(3)end;local X=y(T,19)local R,P={},0
while P<Q+S do local Y=m(X)
if Y<16 then
R[P]=Y;P=P+1 else local _,Z=0,0;if Y==16 then if P==0 then error(w,0)end;_=R[P-1]Z=3+e(2)elseif Y==17 then Z=3+
e(3)else Z=11+e(7)end;if P+Z>
Q+S then error(w,0)end;for aa=1,Z do R[P]=_;P=P+1 end end end;local U,V={},{}for Y=0,Q-1 do U[Y]=R[Y]end;for Y=0,S-1 do V[Y]=R[Q+Y]end;if
r(y(U,Q),y(V,S))then return end else error(w,0)end;if O==1 then return end end end;v.inflate=D
local function z(b,a)local f,g,h,e=u(b,a,a+3)if not e then error(E,0)end;return f*16777216+
g*65536+h*256+e end;function v.is(a)return
type(a)=="string"and a:sub(1,8)=="\137PNG\r\n\26\n"end
function v.size(a)if
v.is(a)and#a>=24 then return z(a,17),z(a,21)end end;local A={[0]=1,[2]=3,[3]=1,[4]=2,[6]=4}
local function M(d,e,f)local g=d+e-f;local a,b,c=g-d,g-e,g-f;if a<0 then
a=-a end;if b<0 then b=-b end;if c<0 then c=-c end
if a<=b and a<=c then return d end;if b<=c then return e end;return f end
local function N(c,d,e,b,a)local h=A[c]
if d<8 then local i=8/d;local j=2^d;local l=j-1
local function k(m)local o=m-1;local p=o%i
local n=a[(o-p)/i+1]n=x(n/2^ ((i-1-p)*d))%j;return n end
if c==3 then return
function(m)local n=e[k(m)]if not n then return 0,0,0,255 end;return n[1],n[2],n[3],n[4]end end
return function(m)local o=k(m)if b and b.grey==o then return 0,0,0,0 end
local n=x(o*255/l)return n,n,n,255 end end;local f=d==16 and 2 or 1;local g=h*f
if c==3 then
return function(i)local j=e[a[i]]
if not j then return 0,0,0,255 end;return j[1],j[2],j[3],j[4]end elseif c==0 then
return function(i)local j=a[(i-1)*g+1]
if b and b.grey==j then return 0,0,0,0 end;return j,j,j,255 end elseif c==4 then return
function(i)local k=(i-1)*g;local j=a[k+1]return j,j,j,a[k+f+1]end elseif c==2 then
return
function(i)local j=(i-1)*g;local k,l,m=a[j+1],a[j+f+1],a[
j+2*f+1]if
b and b.r==k and b.g==l and b.b==m then return 0,0,0,0 end;return k,l,m,255 end end
return function(i)local j=(i-1)*g
return a[j+1],a[j+f+1],a[j+2*f+1],a[j+3*f+1]end end
function v.read(a,b,d,c)if not v.is(a)then return nil,"not a PNG file"end;local i,g,l,e
local j,r=nil,nil;local m={}local n=9
local Q,R=pcall(function()
while true do local W=z(a,n)local X=a:sub(n+4,n+7)local V=n+8;if V+W-1 >#a then
error(E,0)end
if X=="IHDR"then i,g=z(a,V),z(a,V+4)local Z,_,aa,ab,Y=u(a,V+8,V+12)
l,e=Z,_;if not Y or aa~=0 or ab~=0 then
error("this PNG uses a method nothing writes",0)end;if Y~=0 then
error("interlaced PNGs are not supported: save it without interlacing",0)end
if not A[e]or i<1 or g<1 or i>
v.MAX_SIDE or g>v.MAX_SIDE then
error(string.format("a %dx%d PNG of colour type %d is not one this can read",i,g,e),0)end elseif X=="PLTE"then j={}for Y=0,x(W/3)-1 do local Z,_,aa=u(a,V+Y*3,V+Y*3+2)
j[Y]={Z,_,aa,255}end elseif X=="tRNS"then
if e==3 and j then for Y=0,W-1 do if j[Y]then
j[Y][4]=u(a,V+Y)end end elseif e==0 and W>=2 then r={grey=l==16 and u(a,V)or
u(a,V+1)}elseif e==2 and W>=6 then
local Y=l==16 and 0 or 1;r={r=u(a,V+Y),g=u(a,V+2+Y),b=u(a,V+4+Y)}end elseif X=="IDAT"then if W>0 then m[#m+1]={V,V+W-1}end elseif X=="IEND"then return end;n=V+W+4 end end)if not Q then return nil,tostring(R)end;if not i then
return nil,"this PNG has no header"end
if e==3 and not j then return nil,"this PNG has no palette"end;if#m==0 then return nil,"this PNG has no picture in it"end;local o=math.max(1,x(
A[e]*l/8))
local s=math.ceil(i*A[e]*l/8)local P=b and b(i,g)if u(a,m[1][1])%16 ~=8 then return nil,
"this PNG is not compressed the usual way"end;local t=2
for W,V in
ipairs(m)do local X=math.min(t,V[2]-V[1]+1)V[1],t=V[1]+X,t-X end;local p,q={},{}for V=1,s do q[V]=0 end;local S=N(e,l,j,r,p)local k,f,h=1,0,nil
local function T(V)
if not h then h=V;return false end;f=f+1;local W=f>o and p[f-o]or 0;local X=q[f]
if h==1 then V=(V+W)%256 elseif
h==2 then V=(V+X)%256 elseif h==3 then V=(V+x((W+X)/2))%256 elseif h==4 then
V=(V+M(W,X,f>
o and q[f-o]or 0))%256 elseif h~=0 then error(w,0)end;p[f]=V
if f==s then if not P or P[k]then d(k,S)end;if c then c(k,g)end
for Y=1,s do q[Y]=p[Y]end;k,f,h=k+1,0,nil;if k>g then return true end end;return false end;local U,O=pcall(D,a,1,T,m)
if not U then
if type(O)=="string"and
O:find("not enough memory",1,true)then return nil,"not enough memory to unpack this PNG"end;return nil,tostring(O)end;if k<=g then return nil,"the picture ends early"end;return true end;return v