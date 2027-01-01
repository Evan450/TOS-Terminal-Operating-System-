local ai,aj,ak,N="crypto","kernel.datacard","kernel.log","string"
local aa=require("component")local S=require("computer")local K={}local M=nil;local Q=false;local T=false
function K.init()
M,Q,T=nil,false,false;local a=package and package.loaded;local c=a and a[aj]~=nil
local d,b=pcall(require,aj)local function e(f,g)if d and b and b.capsOf then return b.capsOf(f,g)end
return{aes=
f.encrypt~=nil and f.decrypt~=nil,random=f.random~=nil}end
pcall(function()
local f=-1
for g in aa.list("data")do local i,h=pcall(aa.proxy,g)
if i and type(h)=="table"then
local j=e(h,g)
local k=(j.aes and 2 or 0)+ (j.random and 1 or 0)if k>f then f=k;M,Q,T=h,j.aes==true,j.random==true end end end end)if a and not c then a[aj]=nil end;return Q end;function K.hasHardware()return Q end
local function al(a)local b=5381;for c=1,#a do b=
((b<<5)+b+a:byte(c))&0xFFFFFFFF end;return b end
local function am(a)local b=0x811C9DC5;for c=1,#a do b=b~a:byte(c)
b=(b*0x01000193)&0xFFFFFFFF end;return b end
local function as(a)local b=al(a)local c=am(a)return string.format("%08x%08x",b,c)end;local O=require("kernel.sha256").hex;local an=8192
function K.hash(a)
if
M and#a<=an then
local c,b=pcall(function()local e=M.sha256(a)local d={}for f=1,#e do
d[#d+1]=string.format("%02x",e:byte(f))end;return table.concat(d)end)if c and b then return b end end;return O(a)end
local function U(c,d)if type(c)~=N or type(d)~=N then return false end
local a,b=#c,#d;local f=a>b and a or b;local e=a~b
for g=1,f do
local h=g<=a and c:byte(g)or 0;local i=g<=b and d:byte(g)or 0;e=e| (h~i)end;return e==0 end;K.ctEquals=U;local X=256;local function ab()return X end;local function ao(b,a)local c=K.hash(a..b)
local d=K.hash(c..a.."tos")return d end
local function ap(b,a,c)
local d=O(a..b.."tos")for e=2,(c or X)do d=O(d..a)end;return d end;local P;local function aq(a,b,c)local e=b.."tos"local d=P(e,a)
for f=2,c do d=P(e,d..
string.char(f&0xFF,(f>>8)&0xFF))end;return d end
local function ac(b,a,c)
local e=a.."\0tos.v3"local d=P(e,b.."\0"..a)for f=2,c do
d=P(e,d.."\0"..
string.char(f&0xFF,(f>>8)&0xFF))end;return d end;function K.hashPassword(a,b)local c=ab()
return"v3$"..tostring(c).."$"..ac(a,b,c)end
function K.verifyPassword(b,c,a)if type(a)~=N then
return false,false end;if type(b)~=N then return false,false end;if
type(c)~=N then return false,false end
local f,d=a:match("^v3%$(%d+)%$(%x+)$")
if f and d and#d==64 then local h=tonumber(f)
if h and h>=1 and h<=100000 then if
U(ac(b,c,h),d)then local i=ab()return true, (h~=i)end end;return false,false end;local g,e=a:match("^v2%$(%d+)%$(%x+)$")
if g and e and#e==64 then
local h=tonumber(g)if h and h>=1 and h<=100000 then
if U(aq(b,c,h),e)then return true,true end end;return false,false end
if#a==64 then if U(ap(b,c,X),a)then return true,true end;if U(ao(b,c),a)then
return true,true end;return false,false end
if#a==16 then
pcall(function()local h=require(ak)if h and h.warn then
h.warn(ai,"Refused legacy 16-hex hash; account must be reset")end end)return false,false end;return false,false end;local L=0;local R=0
local function V()R=R+1
local b=table.concat({tostring(S.uptime()),tostring(S.freeMemory()),tostring(
S.totalMemory and S.totalMemory()or 0),tostring(R),tostring(L),tostring({})},"|")local c=O(b)local a=0
for d=1,16 do a=
((a<<4)|tonumber(c:sub(d,d),16))&0xFFFFFFFFFFFFFFFF end;if a==0 then a=0xDEADBEEFCAFEBABE end;L=a end
local function Y()if L==0 then V()end;local a=L;a=a~ (a>>12)a=a&0xFFFFFFFFFFFFFFFF;a=a~
(a<<25)a=a&0xFFFFFFFFFFFFFFFF;a=a~ (a>>27)
a=a&0xFFFFFFFFFFFFFFFF;L=a
return(a*0x2545F4914F6CDD1D)&0xFFFFFFFFFFFFFFFF end
function K.addEntropy(a)if type(a)~=N or a==""then return false end
local c=O(a.."|"..tostring(L)..
"|"..tostring(R))local b=0
for d=1,16 do b=((b<<4)|tonumber(c:sub(d,d),16))&
0xFFFFFFFFFFFFFFFF end;L=(L~b)&0xFFFFFFFFFFFFFFFF;if L==0 then
L=(b~=0)and b or 0xA5A5A5A5A5A5A5A5 end;R=R+1;return true end
function K.exportEntropy(a)a=
(type(a)=="number"and a>0)and math.floor(a)or 32;V()local b={}for c=1,a do b[c]=string.char(Y()&
0xFF)end
return table.concat(b)end;local ad=false
local function ar()if ad or T then return end;ad=true
pcall(function()local a=require(ak)if a and a.warn then
a.warn(ai,"No Tier 2+ data card — session tokens/salts use the software RNG (degraded; not a CSPRNG)")end end)end
function K.salt(a)a=a or 16
local c="abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789"local b=#c;local function e(h)if h>=248 then return nil end
return c:sub((h%b)+1,(h%b)+1)end;local f=0xFFFFFFFFFFFFFFF0;local function g()
while true do local h=Y()if
math.ult(h,f)then return c:sub((h%b)+1,(h%b)+1)end end end
if T then local i={}local h=1
while h<=a do
local k,j=pcall(M.random,a*2)if not k or not j then break end;for l=1,#j do if h>a then break end;local m=e(j:byte(l))if m then
i[h]=m;h=h+1 end end end;if h>a then return table.concat(i)end end;V()local d={}for h=1,a do d[h]=g()end;return table.concat(d)end;local Z=0
function K.token()ar()Z=Z+1;return
K.hash(K.salt(32)..K.salt(16)..tostring(S.uptime())..
tostring(Z))end
local function ae(a,b)local e=#b;local g={b:byte(1,e)}local c,f={},{}local d=#a
for h=1,d,256 do local k=
(h+255 <d)and(h+255)or d;local i=0;for j=h,k do i=i+1;f[i]=a:byte(j)~
g[((j-1)%e)+1]end
c[#c+1]=string.char(table.unpack(f,1,i))end;return table.concat(c)end;local af=false
local function ag()if T then local c,b=pcall(M.random,16)if
c and type(b)==N and#b==16 then return b end end
V()local a={}for b=1,2 do local c=Y()for d=56,0,-8 do
a[#a+1]=string.char((c>>d)&0xFF)end end;return
table.concat(a)end;K._makeIv16=ag
local function ah(a)local b=O(a)return
(b:sub(1,32):gsub("..",function(c)return
string.char(tonumber(c,16))end))end
function K.encrypt(a,b)
if Q then
local e,d=pcall(function()local f=ag()local g=M.encrypt(a,ah(b),f)return f..g end)if e and d then return d,"aes"end end
if not af then af=true
pcall(function()local d=require(ak)if d then
d.warn(ai,"No working AES data card (Tier 2+) — encryption falling back to XOR (not secure)")end end)end;local c=K.hash(b)return ae(a,c),"xor"end
function K.decrypt(a,b,c)if type(a)~=N or type(b)~=N then return nil end
if
c=="aes"then if not Q then return nil end;if#a<17 then return nil end
local e,d=pcall(function()local f=a:sub(1,16)
local g=a:sub(17)return M.decrypt(g,ah(b),f)end)if e and d then return d end;return nil end;if c=="xor"then local d=K.hash(b)return ae(a,d)end;return nil end;function K.checksum(a)return K.hash(a)end;local W=64;local function _(a)return O(a)end
P=function(a,b)
if
#a>W then local j=_(a)local i={}for k=1,32 do
i[k]=string.char(tonumber(j:sub(k*2-1,k*2),16))end;a=table.concat(i)end;if#a<W then a=a..string.rep("\0",W-#a)end
local c,d={},{}for j=1,W do local i=a:byte(j)c[j]=string.char(i~0x36)
d[j]=string.char(i~0x5C)end
local f,g=table.concat(c),table.concat(d)local h=_(f..b)local e={}for j=1,32 do
e[j]=string.char(tonumber(h:sub(j*2-1,j*2),16))end
return _(g..table.concat(e))end;K.hmac=P;function K.sign(a,b)return P(b or"",a or"")end;return K