local g={}local h,i=string.unpack,">".. ("I4"):rep(16)
local j={0x428a2f98,0x71374491,0xb5c0fbcf,0xe9b5dba5,0x3956c25b,0x59f111f1,0x923f82a4,0xab1c5ed5,0xd807aa98,0x12835b01,0x243185be,0x550c7dc3,0x72be5d74,0x80deb1fe,0x9bdc06a7,0xc19bf174,0xe49b69c1,0xefbe4786,0x0fc19dc6,0x240ca1cc,0x2de92c6f,0x4a7484aa,0x5cb0a9dc,0x76f988da,0x983e5152,0xa831c66d,0xb00327c8,0xbf597fc7,0xc6e00bf3,0xd5a79147,0x06ca6351,0x14292967,0x27b70a85,0x2e1b2138,0x4d2c6dfc,0x53380d13,0x650a7354,0x766a0abb,0x81c2c92e,0x92722c85,0xa2bfe8a1,0xa81a664b,0xc24b8b70,0xc76c51a3,0xd192e819,0xd6990624,0xf40e3585,0x106aa070,0x19a4c116,0x1e376c08,0x2748774c,0x34b0bcb5,0x391c0cb3,0x4ed8aa4a,0x5b9cca4f,0x682e6ff3,0x748f82ee,0x78a5636f,0x84c87814,0x8cc70208,0x90befffa,0xa4506ceb,0xbef9a3f7,0xc67178f2}
local function f(a)return string.format("%08x",a&0xFFFFFFFF)end
function g.hex(a)local s=#a*8;local q=#a-#a%64;local c=a:sub(q+1).."\128"
c=c.. ("\0"):rep((
56-#c)%64)..string.pack(">I8",s)
local d,e,k,l,m,n,o,p=0x6a09e667,0xbb67ae85,0x3c6ef372,0xa54ff53a,0x510e527f,0x9b05688c,0x1f83d9ab,0x5be0cd19;local b={}
local function r(t,u)
b[1],b[2],b[3],b[4],b[5],b[6],b[7],b[8],b[9],b[10],b[11],b[12],b[13],b[14],b[15],b[16]=h(i,t,u)
for D=17,64 do local E,F=b[D-15],b[D-2]local G,H=E|E<<32,F|F<<32
b[D]=
(

b[D-16]+b[D-7]+ ((G>>7 ~G>>18 ~E>>3)&0xFFFFFFFF)+
((H>>17 ~H>>19 ~F>>10)&0xFFFFFFFF))&0xFFFFFFFF end;local v,x,z,B,w,A,y,C=d,e,k,l,m,n,o,p
for D=1,64 do local E,F=w|w<<32,v|v<<32
local G=C+ (
(E>>6 ~E>>11 ~E>>25)&0xFFFFFFFF)+
(y~w& (A~y))+j[D]+b[D]C,y,A,w=y,A,w,(B+G)&0xFFFFFFFF
B,z,x,v=z,x,v,(G+ (
(F>>2 ~F>>13 ~F>>22)&0xFFFFFFFF)+
(v&x|z& (v|x)))&0xFFFFFFFF end;d=(d+v)&0xFFFFFFFF;e=(e+x)&0xFFFFFFFF
k=(k+z)&0xFFFFFFFF;l=(l+B)&0xFFFFFFFF;m=(m+w)&0xFFFFFFFF
n=(n+A)&0xFFFFFFFF;o=(o+y)&0xFFFFFFFF;p=(p+C)&0xFFFFFFFF end;for t=1,q,64 do r(a,t)end;for t=1,#c,64 do r(c,t)end;return
f(d)..f(e)..f(k)..f(l)..f(m)..
f(n)..f(o)..f(p)end;return g