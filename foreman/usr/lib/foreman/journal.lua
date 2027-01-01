local s,t,q=" missing","entries ","entry "local p={}
local n={"seq","real","game","kind","who","account","shown","seat","verb","answer","what"}local r=32;local u=160;local v=40
local function l(b,a)if b==nil or b==""then return"-"end
local c=tostring(b)if#c>a*2 then c=c:sub(1,a*2)end
c=c:gsub("%c"," "):gsub("|","/"):gsub("  +"," ")if#c>a then c=c:sub(1,a-3).."..."end;return c end
local function m(a)if#a>480 then return nil end;local b,c={},0
for d in(a.."|"):gmatch("([^|]*)|")do
c=c+1;if n[c]then b[n[c]]=d elseif c==#n+1 then b.mac=d end end;if c~=#n+1 then return nil end
b.seq=math.tointeger(tonumber(b.seq))if not b.seq then return nil end
b.real,b.game=tonumber(b.real),tonumber(b.game)or 0;return b end
local function o(a)local b=1;return
function()if b>#a then return nil end;local c=a:find("\n",b,true)local d=a:sub(b,
(c or#a+1)-1)b=(c or#a)+1;return d,c~=nil end end
function p.new(a)local d={}local b,y=a.fs,a.crypto;local j=a.dir;local C=
math.max(32,tonumber(a.max_kb)or 128)*1024
local I=math.floor(C/8)local k;local c,f=0,("0"):rep(r)local g=1;local h,w;local i,z={},0;local A;local function x(O,P)return
y.hmac(k,O.."\n"..P):sub(1,r)end
local function e(O)return j.."/"..
("%09d.log"):format(O)end;local function D()return j.."/head"end
local function E(O)local P=""
for Q in O:gmatch("[^/]+")do P=P.."/"..Q;if not
b.exists(P)then b.makeDirectory(P)end end;return b.exists(O)end
local function B()local O={}for Q,P in ipairs(b.list(j)or{})do
local R=tostring(P):match("^(%d+)%.log$")
if R then O[#O+1]=math.tointeger(tonumber(R))end end
table.sort(O)return O end
local function J(O,P,Q)return("head|%d|%d|%s"):format(O,P,Q)end;local function F()local O=J(g,c,f)return
b.writeFileAtomic(D(),O.."|"..x("head",O).."\n")end
local function G()
local P=b.readFile(D())if not P then return nil,"missing"end
local O,Q,R,S=P:sub(1,200):match("^head|(%d+)|(%d+)|(%x+)|(%x+)")if not O or not
y.ctEquals(S,x("head",("head|%s|%s|%s"):format(O,Q,R)))then
return nil,"altered"end;return
math.tointeger(tonumber(O)),math.tointeger(tonumber(Q)),R end
local function K(O,P)return("seg|%d|%s"):format(O,P)end
local function L()local O=c+1;local P=K(O,f)
local Q=P.."|"..x("seg",P).."\n"local R,S=b.writeFile(e(O),Q)if not R then pcall(b.remove,e(O))
return false,S end;h,w=e(O),#Q;return true end
local function M()local Q=B()local P,R=0,{}
for S,T in ipairs(Q)do R[S]=b.size(e(T))P=P+R[S]end;local O=1;while P>C and O<#Q do P=P-R[O]O=O+1 end;if O==1 then return end
g=Q[O]F()for S=1,O-1 do b.remove(e(Q[S]))end end
local function N(O)
if not h or w>I then local V,W=L()if not V then return false,W end;M()end;local P=c+1;local Q=P.."|"..O;local R=x(f,Q)local S=Q.."|"..R.."\n"
local T,U=b.appendFile(h,S)if not T then h=nil;return false,U end;c,f,w=P,R,w+#S;F()return true end
local function H()
while i[1]do local O,P=N(i[1])if not O then A=tostring(P or"write failed")
return false end;table.remove(i,1)end;A=nil;return true end
function d.append(O)local P,Q=a.clock()
local R=table.concat({P and("%d"):format(P)or"-",("%d"):format(
Q or 0),l(O.kind or"system",8),l(O.who,24),l(O.account,24),l(O.shown,10),l(O.seat,16),l(O.verb,16),l(O.answer,10),l(O.what,u)},"|")if#i>=v then table.remove(i,1)z=z+1 end;i[#i+1]=R
if not H()then if
a.warn then
a.warn("the log could not be written: "..A)end;return nil,A end;if z>0 then local S=z;z=0
d.append({verb="log",answer="failed",what=S.." entries were lost while the disk was full"})end;return c end
function d.ready()if#i>0 and not H()then return false,A end
local O=b.spaceFree and b.spaceFree(j)
if type(O)=="number"and O<1024 then return false,"the disk is full"end;return true end;function d.last()return c end;function d.first()return g end
function d.open()if not E(j)then
return false,"cannot make "..j end;k=b.readFile(a.key_path)local S=not(
type(k)=="string"and#k>=16)
if S then
k=y.salt(32)E(a.key_path:match("^(.*)/[^/]+$"))
local _,aa=b.writeFile(a.key_path,k)if not _ then
return false,"cannot store the log's key: "..tostring(aa)end end
local function Q(_)d.append({verb="log",answer="failed",what=_})end;local O=B()local P,R,Y=G()while P and O[2]and O[1]<P do
b.remove(e(table.remove(O,1)))end
if#O==0 then if P then g,c,f=P,R,Y;Q(t..
P.." to "..R.." are gone")elseif not S then
Q("a log was here before, and it is gone")end;return true end;g=P and math.min(P,O[1])or O[1]local V=O[#O]local Z=
b.readFile(e(V))or""local W,X,T,U=0,false,nil,nil
for _,aa in o(Z)do
if not aa then X=true;break end;local ab=m(_)
if ab then T=ab elseif not U then U=_:match("^seg|%d+|(%x+)|")end;W=W+#_+1 end;if T then c,f=T.seq,T.mac else c,f=V-1,U or f end;if S or X or not U then h=nil else
h,w=e(V),W end
if P and R>c then local _=c;c,f,h=R,Y,nil
Q("the log ended at entry ".._..
" and should go to "..R)elseif X then
Q("a half-written line at the end, as a power cut leaves")end
if S then
Q("the log's key was gone: entries before this one cannot be checked")elseif not P then Q("the log's head file was missing or altered")end;if g<O[1]then
Q(t..g.." to "..O[1]-1 .." are gone")end;return true end
function d.read(O)O=O or{}
local Q=math.max(1,math.min(tonumber(O.n)or 20,100))local P={}local R=B()
for S=#R,1,-1 do
if
not(O.before and R[S]>=O.before)then local U=b.readFile(e(R[S]))or""local T,V={},false
for W in o(U)do local X=m(W)
if X then
local Y=true;if O.since and X.real then Y=X.real>=O.since elseif O.since_game then
Y=X.game>=O.since_game end;if not Y then V=true end
if
Y and(
not O.before or X.seq<O.before)and
(not O.who or
X.who:lower()==O.who or O.accounts and X.who=="-"and
X.account:lower()==O.who)and(
not O.pick or O.pick(X))then X.mac=nil;T[#T+1]=X;if#T>Q then table.remove(T,1)end end end end;U=nil
for W=#T,1,-1 do if#P<Q then table.insert(P,1,T[W])end end;if#P>=Q or V then break end;if a.yield then a.yield()end end end;return P end
function d.scan(O,P)local Q=B()
for R,S in ipairs(Q)do
if not(Q[R+1]and Q[R+1]<=O)then
for T in o(
b.readFile(e(S))or"")do local U=m(T)if U and U.seq>=O then P(U)end end;if a.yield then a.yield()end end end end
function d.check()local P={entries=0,problems={},more=0}local function Q(aa)
if#P.problems<12 then P.problems[
#P.problems+1]=aa else P.more=P.more+1 end end;local function V(aa,ab)return
aa==ab and
(q..aa.." is")or(t..aa.." to "..ab.." are")end
local T,X,U=c,f,g;local Y=h and b.size(h)~=w;local W;local Z,_=G()if not Z and T>0 then
Q("the head file is ".._)end;local R=B()local O,S=U-1,nil;if R[1]and R[1]>U then Q(V(U,R[1]-1)..
s)O=R[1]-1 end
for ab,aa in ipairs(R)do local ad=
b.readFile(e(aa))or""local ac,ae=false,true
for af,ag in o(ad)do if O>=T and ac then break end
if
not ac then ac=true;local ah,ai,aj=af:match("^seg|(%d+)|(%x+)|(%x+)$")
if not ah or not
y.ctEquals(aj,x("seg",("seg|%s|%s"):format(ah,ai)))or
tonumber(ah)~=aa then
Q("the file that begins at entry "..aa..
" cannot be checked: its first line was altered, or the key was replaced")ae=false;break end;if aa>O+1 then Q(V(O+1,aa-1)..s)O=aa-1 elseif S and S~=ai then
Q(
"the file that begins at entry "..aa.." does not go on from the one before it")end
S=ai elseif not ag then else local ah=m(af)
local ai=ah and af:sub(1,#af-#ah.mac-1)
if not ah then
Q("a line after entry "..O.." is not an entry")elseif ah.seq<=O then
Q(q..ah.seq.." is there again after entry "..O)else if ah.seq>O+1 then Q(V(O+1,ah.seq-1)..s)elseif not
y.ctEquals(ah.mac,x(S,ai))then
Q(q..ah.seq.." was altered")W=ah.seq end
O,S=ah.seq,ah.mac;P.entries=P.entries+1 end end;if a.yield then a.yield()end end;ad=nil
if not ae then S=nil
for ab,af in ipairs(R)do if af>aa then O=af-1;break end end;if aa==R[#R]then O=T end end end;if O<T then Q(V(O+1,T).." missing at the end")elseif
S and O==T and S~=X and W~=O then
Q(q..O.." was altered")end;if Y and
#P.problems==0 then
Q("something else has written to the newest file")end
if g>U then return d.check()end;P.first,P.last,P.ok=U,T,#P.problems==0;return P end;return d end;p._split=m;return p