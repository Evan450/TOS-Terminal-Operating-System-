local n="string"local m={}local o=64
local function p(a,d,e,b,c)if d>e then
error("serialization exceeds max depth "..e,0)end;local f=type(a)
if f==n then
return string.format("%q",a)elseif f=="number"then return tostring(a)elseif f=="boolean"then return tostring(a)elseif f=="table"then
c=c or{}
if c[a]then error("cycle detected in table serialization",0)end;c[a]=true;local g={}
local i=b and string.rep("  ",d+1)or""local j=b and string.rep("  ",d)or""
local h=b and",\n"or","
for k,l in pairs(a)do local y
if type(k)==n then
y="["..string.format("%q",k).."]"elseif type(k)=="number"then y="["..k.."]"else y="["..
string.format("%q",tostring(k)).."]"end;local z=b and" = "or"="
g[#g+1]=i..y..z..p(l,d+1,e,b,c)end;c[a]=nil;if b then return
"{\n"..table.concat(g,h).."\n"..j.."}"else
return"{"..table.concat(g,h).."}"end end;return"nil"end;function m.encode(a)return"return "..p(a,0,o,true)end;function m.compact(a)return
p(a,0,o,false)end;local q=o;local r=10000;local t,u,v,s=72,32,48,32
local function w(a,b)local c=1;local d=#a
local h=0;local z=0;local j=b and b.maxCost;local A=b and b.maxKeys;local B,C,k=0,0,nil;local function l(J)B=B+J
if B>j then error(
"Decode budget exceeded ("..j..")")end end
local function e()
while c<=d do local J=a:byte(c)
if
J==32 or J==9 or J==10 or J==13 then c=c+1 elseif
J==45 and a:byte(c+1)==45 then c=c+2;local K
if a:byte(c)==91 then local L,M=c+1,0
while a:byte(L)==61 do M=M+1;L=L+1 end;if a:byte(L)==91 then K=M;c=L+1 end end;if K then local L="]"..string.rep("=",K).."]"
local M=a:find(L,c,true)c=M and(M+#L)or(d+1)else
while c<=d and a:byte(c)~=10 do c=c+1 end end else break end end end
local function E()e()return c<=d and a:sub(c,c)or nil end;local function i(J)e()if c<=d and a:sub(c,c)==J then c=c+1;return true end
return false end;local function y(J)
if not i(J)then error("Expected '"..J..
"' at position "..c)end end
local function f(J)e()
if a:sub(c,c+#J-1)==J then local L=
c+#J;if L>d then c=L;return true end;local K=a:byte(L)if
not(

(K>=48 and K<=57)or(K>=65 and K<=90)or(K>=97 and K<=122)or K==95)then c=L;return true end end;return false end;local g
local function F()e()local K=a:sub(c,c)if K~='"'and K~="'"then
error("Expected string at position "..c)end;c=c+1;local J,L=nil,0
while true do if L<c then
L=a:find(K,c,true)or d+1 end
if z<c then z=a:find("\\",c,true)or d+1 end;local M=math.min(L,z)if M>d then c=d+1;break end;local N=
(M>c)and a:sub(c,M-1)or nil
if a:byte(M)~=92 then c=M+1
if not J then return N or""end;if N then J[#J+1]=N end;return table.concat(J)end;J=J or{}if N then J[#J+1]=N end;c=M
do c=c+1;if c>d then
error("Unterminated escape")end;local O=a:sub(c,c)
if O=="n"then J[#J+1]="\n"elseif O=="t"then
J[#J+1]="\t"elseif O=="r"then J[#J+1]="\r"elseif O=="\\"then J[#J+1]="\\"elseif O=='"'then J[#J+1]='"'elseif O=="'"then
J[#J+1]="'"elseif O=="a"then J[#J+1]="\a"elseif O=="b"then J[#J+1]="\b"elseif O=="f"then J[#J+1]="\f"elseif O=="v"then
J[#J+1]="\v"elseif O=="\n"or O=="\r"then J[#J+1]="\n"elseif O:match("%d")then local P=O
for Q=1,2 do
local R=a:sub(c+1,c+1)if R:match("%d")then P=P..R;c=c+1 else break end end;J[#J+1]=string.char(tonumber(P))elseif O=="x"then
local P=a:sub(c+1,c+2)c=c+2;J[#J+1]=string.char(tonumber(P,16))else
J[#J+1]=O end;c=c+1 end end;error("Unterminated string")end
local function D()e()local L=c;if a:sub(c,c)=="-"then c=c+1 end
if a:sub(c,c+1)=="0x"or a:sub(c,c+
1)=="0X"then c=c+2;while c<=d and
a:sub(c,c):match("[%da-fA-F]")do c=c+1 end else while c<=d and
a:sub(c,c):match("%d")do c=c+1 end;if
c<=d and a:sub(c,c)=="."then c=c+1
while c<=d and a:sub(c,c):match("%d")do c=c+1 end end
if c<=d and(a:sub(c,c)=="e"or
a:sub(c,c)=="E")then c=c+1;if
c<=d and(
a:sub(c,c)=="+"or a:sub(c,c)=="-")then c=c+1 end;while
c<=d and a:sub(c,c):match("%d")do c=c+1 end end end;local K=a:sub(L,c-1)local J=tonumber(K)if not J then
error("Invalid number: "..K)end
if
J~=J or J==math.huge or J==-math.huge then error("non-finite number rejected: "..K)end;return J end
local function G()e()local K=c;if c>d then return nil end;local J=a:byte(c)if not
((J>=65 and J<=90)or(
J>=97 and J<=122)or J==95)then return nil end;c=c+1
while
c<=d do J=a:byte(c)if

(J>=48 and J<=57)or(J>=65 and J<=90)or(J>=97 and J<=122)or J==95 then c=c+1 else break end end;local L=a:sub(K,c-1)e()
if c<=d and a:byte(c)==61 then return L end;c=K;return nil end
local function H()y("{")h=h+1;if h>q then
error("Max table nesting depth exceeded ("..q..")")end;if j then l(t)end;local J={}local K=1;local L=0
while true do if i("}")then
h=h-1;return J end;L=L+1;if L>r then
error("Max table entries exceeded ("..r..")")end;local M,N;local O=false;if E()=="["then i("[")M=g()y("]")
e()y("=")N=g()else local P=G()
if P then y("=")M=P;N=g()else N=g()M=K;K=K+1;O=true end end;if M~=nil and
rawget(J,M)~=nil then
error("Duplicate key in table literal at position "..c)end
if j then l(O and u or v)if
type(N)==n then l(s+#N)end;if type(M)==n then k=k or{}
if not k[M]then k[M]=true;C=C+1;if A and
C>A then
error("Too many distinct keys ("..A..")")end;l(s+32+#M)end end end;J[M]=N;if not i(",")then i(";")end end end
g=function()e()
if c>d then error("Unexpected end of input")end;local J=a:sub(c,c)
if J=="{"then return H()elseif J=='"'or J=="'"then return F()elseif J=="-"then local K=c+1 <=d and
a:sub(c+1,c+1)or""e()if K:match("[%d.]")then return D()elseif
f("-inf")then
error("non-finite number (-inf) rejected at position "..c)else return D()end elseif
J:match("%d")then return D()elseif f("true")then return true elseif f("false")then return false elseif f("nil")then return nil elseif
f("inf")or f("math.huge")then
error("non-finite number (inf) rejected at position "..c)elseif f("nan")then
error("non-finite number (nan) rejected at position "..c)else
error("Unexpected character '"..J.."' at position "..c)end end;local function I()e()f("return")return g()end;return
{parse=I,skipWS=e,pos=function()return c end}end;local x=256*1024
function m.decode(a,b)
if not a or a==""then return nil,"empty input"end;if type(a)~=n then return nil,"input must be a string"end;local c=(b and
b.maxBytes)or x
if#a>c then return nil,"input too large ("..
#a.." > "..c..")"end;if a:match("^%s*$")then return nil,"empty input"end;local e=a
local f,d=pcall(function()
local g=w(e,b)return g.parse()end)if not f then return nil,tostring(d)end;return d end
function m.loadFile(a,b)if not a or not a.exists(b)then return nil end
local c,d=a.readFile(b)if not c then return nil,d end;return m.decode(c)end
function m.saveFile(a,b,c)if not a then return false,"FS not initialized"end
local d=m.encode(c)if a.writeFileAtomic then return a.writeFileAtomic(b,d)end;return
a.writeFile(b,d)end;return m