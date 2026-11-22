local ah,ai,aj,M="crypto","kernel.datacard","kernel.log","string"
local _=require("component")local R=require("computer")local J={}local L=nil;local P=false;local S=false
function J.init()
L,P,S=nil,false,false;local a=package and package.loaded;local c=a and a[ai]~=nil
local d,b=pcall(require,ai)local function e(f,g)if d and b and b.capsOf then return b.capsOf(f,g)end
return{aes=
f.encrypt~=nil and f.decrypt~=nil,random=f.random~=nil}end
pcall(function()
local f=-1
for g in _.list("data")do local i,h=pcall(_.proxy,g)
if i and type(h)=="table"then
local j=e(h,g)
local k=(j.aes and 2 or 0)+ (j.random and 1 or 0)if k>f then f=k;L,P,S=h,j.aes==true,j.random==true end end end end)if a and not c then a[ai]=nil end;return P end;function J.hasHardware()return P end
local function ak(a)local b=5381;for c=1,#a do b=
((b<<5)+b+a:byte(c))&0xFFFFFFFF end;return b end
local function al(a)local b=0x811C9DC5;for c=1,#a do b=b~a:byte(c)
b=(b*0x01000193)&0xFFFFFFFF end;return b end
local function aq(a)local b=ak(a)local c=al(a)return string.format("%08x%08x",b,c)end;local N=require("kernel.sha256").hex
function J.hash(a)
if L then
local c,b=pcall(function()
local e=L.sha256(a)local d={}
for f=1,#e do d[#d+1]=string.format("%02x",e:byte(f))end;return table.concat(d)end)if c and b then return b end end;return N(a)end
local function T(c,d)if type(c)~=M or type(d)~=M then return false end
local a,b=#c,#d;local f=a>b and a or b;local e=a~b
for g=1,f do
local h=g<=a and c:byte(g)or 0;local i=g<=b and d:byte(g)or 0;e=e| (h~i)end;return e==0 end;J.ctEquals=T;local W=256;local function aa()return W end;local function am(b,a)local c=J.hash(a..b)
local d=J.hash(c..a.."tos")return d end
local function an(b,a,c)
local d=N(a..b.."tos")for e=2,(c or W)do d=N(d..a)end;return d end;local O;local function ao(a,b,c)local e=b.."tos"local d=O(e,a)
for f=2,c do d=O(e,d..
string.char(f&0xFF,(f>>8)&0xFF))end;return d end
local function ab(b,a,c)
local e=a.."\0tos.v3"local d=O(e,b.."\0"..a)for f=2,c do
d=O(e,d.."\0"..
string.char(f&0xFF,(f>>8)&0xFF))end;return d end;function J.hashPassword(a,b)local c=aa()
return"v3$"..tostring(c).."$"..ab(a,b,c)end
function J.verifyPassword(b,c,a)if type(a)~=M then
return false,false end;if type(b)~=M then return false,false end;if
type(c)~=M then return false,false end
local f,d=a:match("^v3%$(%d+)%$(%x+)$")
if f and d and#d==64 then local h=tonumber(f)
if h and h>=1 and h<=100000 then if
T(ab(b,c,h),d)then local i=aa()return true, (h~=i)end end;return false,false end;local g,e=a:match("^v2%$(%d+)%$(%x+)$")
if g and e and#e==64 then
local h=tonumber(g)if h and h>=1 and h<=100000 then
if T(ao(b,c,h),e)then return true,true end end;return false,false end
if#a==64 then if T(an(b,c,W),a)then return true,true end;if T(am(b,c),a)then
return true,true end;return false,false end
if#a==16 then
pcall(function()local h=require(aj)if h and h.warn then
h.warn(ah,"Refused legacy 16-hex hash; account must be reset")end end)return false,false end;return false,false end;local K=0;local Q=0
local function U()Q=Q+1
local b=table.concat({tostring(R.uptime()),tostring(R.freeMemory()),tostring(
R.totalMemory and R.totalMemory()or 0),tostring(Q),tostring(K),tostring({})},"|")local c=N(b)local a=0
for d=1,16 do a=
((a<<4)|tonumber(c:sub(d,d),16))&0xFFFFFFFFFFFFFFFF end;if a==0 then a=0xDEADBEEFCAFEBABE end;K=a end
local function X()if K==0 then U()end;local a=K;a=a~ (a>>12)a=a&0xFFFFFFFFFFFFFFFF;a=a~
(a<<25)a=a&0xFFFFFFFFFFFFFFFF;a=a~ (a>>27)
a=a&0xFFFFFFFFFFFFFFFF;K=a
return(a*0x2545F4914F6CDD1D)&0xFFFFFFFFFFFFFFFF end
function J.addEntropy(a)if type(a)~=M or a==""then return false end
local c=N(a.."|"..tostring(K)..
"|"..tostring(Q))local b=0
for d=1,16 do b=((b<<4)|tonumber(c:sub(d,d),16))&
0xFFFFFFFFFFFFFFFF end;K=(K~b)&0xFFFFFFFFFFFFFFFF;if K==0 then
K=(b~=0)and b or 0xA5A5A5A5A5A5A5A5 end;Q=Q+1;return true end
function J.exportEntropy(a)a=
(type(a)=="number"and a>0)and math.floor(a)or 32;U()local b={}for c=1,a do b[c]=string.char(X()&
0xFF)end
return table.concat(b)end;local ac=false
local function ap()if ac or S then return end;ac=true
pcall(function()local a=require(aj)if a and a.warn then
a.warn(ah,"No Tier 2+ data card — session tokens/salts use the software RNG (degraded; not a CSPRNG)")end end)end
function J.salt(a)a=a or 16
local c="abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789"local b=#c;local function e(h)if h>=248 then return nil end
return c:sub((h%b)+1,(h%b)+1)end;local f=0xFFFFFFFFFFFFFFF0;local function g()
while true do local h=X()if
math.ult(h,f)then return c:sub((h%b)+1,(h%b)+1)end end end
if S then local i={}local h=1
while h<=a do
local k,j=pcall(L.random,a*2)if not k or not j then break end;for l=1,#j do if h>a then break end;local m=e(j:byte(l))if m then
i[h]=m;h=h+1 end end end;if h>a then return table.concat(i)end end;U()local d={}for h=1,a do d[h]=g()end;return table.concat(d)end;local Y=0
function J.token()ap()Y=Y+1;return
J.hash(J.salt(32)..J.salt(16)..tostring(R.uptime())..
tostring(Y))end
local function ad(a,b)local e=#b;local g={b:byte(1,e)}local c,f={},{}local d=#a
for h=1,d,256 do local k=
(h+255 <d)and(h+255)or d;local i=0;for j=h,k do i=i+1;f[i]=a:byte(j)~
g[((j-1)%e)+1]end
c[#c+1]=string.char(table.unpack(f,1,i))end;return table.concat(c)end;local ae=false
local function af()if S then local c,b=pcall(L.random,16)if
c and type(b)==M and#b==16 then return b end end
U()local a={}for b=1,2 do local c=X()for d=56,0,-8 do
a[#a+1]=string.char((c>>d)&0xFF)end end;return
table.concat(a)end;J._makeIv16=af
local function ag(a)local b=N(a)return
(b:sub(1,32):gsub("..",function(c)return
string.char(tonumber(c,16))end))end
function J.encrypt(a,b)
if P then
local e,d=pcall(function()local f=af()local g=L.encrypt(a,ag(b),f)return f..g end)if e and d then return d,"aes"end end
if not ae then ae=true
pcall(function()local d=require(aj)if d then
d.warn(ah,"No working AES data card (Tier 2+) — encryption falling back to XOR (not secure)")end end)end;local c=J.hash(b)return ad(a,c),"xor"end
function J.decrypt(a,b,c)if type(a)~=M or type(b)~=M then return nil end
if
c=="aes"then if not P then return nil end;if#a<17 then return nil end
local e,d=pcall(function()local f=a:sub(1,16)
local g=a:sub(17)return L.decrypt(g,ag(b),f)end)if e and d then return d end;return nil end;if c=="xor"then local d=J.hash(b)return ad(a,d)end;return nil end;function J.checksum(a)return J.hash(a)end;local V=64;local function Z(a)return N(a)end
O=function(a,b)
if
#a>V then local j=Z(a)local i={}for k=1,32 do
i[k]=string.char(tonumber(j:sub(k*2-1,k*2),16))end;a=table.concat(i)end;if#a<V then a=a..string.rep("\0",V-#a)end
local c,d={},{}for j=1,V do local i=a:byte(j)c[j]=string.char(i~0x36)
d[j]=string.char(i~0x5C)end
local f,g=table.concat(c),table.concat(d)local h=Z(f..b)local e={}for j=1,32 do
e[j]=string.char(tonumber(h:sub(j*2-1,j*2),16))end
return Z(g..table.concat(e))end;J.hmac=O;function J.sign(a,b)return O(b or"",a or"")end;return J