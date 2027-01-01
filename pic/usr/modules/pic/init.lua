local ab,ai="^https?://","number"local X=require("component")
local V=require("computer")local K=require("pic.ocif")local W=require("pic.png")
local ac=require("pic.convert")local Y=internet;local L={}local Z,M=string.byte,math.floor;local R,S=255,0
local aj=2*1024*1024;local O
do local a,b=pcall(require,"shell.keys")O=a and b or nil end;local function ak(b,a)if O and O.is then return O.is("quit",b,a)end;return
b==17 or a==68 or a==1 end;local function ad()
if
O and O.label then local a=O.label("quit")if a~=""then return a end end;return"^Q"end;local function N(a)return
utf8.len(a)or#a end
local function T(a,b)if N(a)<=b then return a end;return
(utf8.len(a)and a:sub(1,
utf8.offset(a,b)-1)or a:sub(1,b-1)).."~"end
local P={UP=200,DOWN=208,LEFT=203,RIGHT=205,PGUP=201,PGDN=209,HOME=199}local al={0,8,2,10,12,4,14,6,3,11,1,9,15,7,13,5}local function ae(a,b,c)return
c>= (al[
(b%4)*4+ (a%4)+1]+0.5)*16 end
local function af(c,b,a,d,e)local f=K.LUMA
if
a==K.UPPER or
a==K.LOWER or a==K.FULL or a==" "then local g,h=c,c
if a==K.FULL then g,h=b,b elseif a==K.UPPER then g=b elseif a==K.LOWER then h=b end;local i,j=ae(d,e*2,f[g]),ae(d,e*2+1,f[h])
if i and j then return R,R," "end;if i then return S,R,K.UPPER end;if j then return S,R,K.LOWER end;return S,S," "end;if f[c]>=128 then return R,S,a end;return S,R,a end;L.monoCell=af
function L.paint(a,b,f,c,g,i,d,j,k,e)local h,n=K.PALETTE,b.syms;local l,m
for o=0,j-1 do local p=b.rows[c+o]
if p then
local u,v,w=p.bg,p.fg,p.sym
local function t(x)local y=f+x;local z=Z(w,y)if not z then return nil end;local A,B,C=Z(u,y),Z(v,y),n[z]if k then return
af(A,B,C,y,c+o)end;return A,B,C end;local s,r={},{}local q=0
while q<d do local z,D,C=t(q)if not z then break end;local E,A=q,{C}
local y=C~=" "and D or nil;q=q+1
while q<d do local H,F,G=t(q)if H~=z then break end;if G~=" "then
if y==nil then y=F elseif F~=y then break end end;A[#A+1]=G;q=q+1 end;local B=z*512+ (y or 256)local x=s[B]
if not x then x={}s[B]=x;r[#r+1]=B end;x[#x+1]=E;x[#x+1]=table.concat(A)end;table.sort(r)
for y,x in ipairs(r)do local z=x%512;local A=M((x-z)/512)if A~=m then
a.setBackground(h[A])m=A end
if z~=256 and z~=l then a.setForeground(h[z])l=z end;local B=s[x]for C=1,#B,2 do a.set(g+B[C],i+o,B[C+1])end end end;if e then e()end end end;local function _(a)
if not(fs and fs.resolve)or a:match(ab)then return a end;return fs.resolve(a)end
local function U(a)if
a:sub(1,1)=="/"then return nil end;return
"Give the full path, like ".. (
fs and fs.home and fs.home()or"").."/"..a end
local function aa(a)
if a:match(ab)then
if
type(Y)~="table"or type(Y.get)~="function"then return nil,"no internet here: this needs an internet card"end;local e,f=Y.get(a,{maxBytes=aj})
if not e then return nil,tostring(f)end;return e end;a=_(a)if U(a)then return nil,U(a)end
if not
(fs and fs.exists and fs.exists(a))then return nil,"no such file: "..a end
if fs.isDirectory and fs.isDirectory(a)then return nil,a.." is a folder"end;local c,b,d=pcall(fs.readFile,a)
if not c or type(b)~="string"then return nil,

"cannot read "..a..": "..
tostring(not c and b or d or"the read was refused")end;return b end
function L.decode(a,b)if K.method(a)then return K.decode(a)end;if W.is(a)then return
ac.fromPNG(a,b)end
return nil,"not a picture this can read (.pic or .png)"end
local function am(a)if a:match(ab)or not(fs and fs.isDirectory)then return
nil end;local c,d=pcall(fs.isDirectory,a)if not
c or not d then return nil end;local b={}for f,e in
ipairs(fs.list(a)or{})do local g=e:lower()
if g:match("%.pic$")or g:match("%.png$")then b[#b+1]=
(a:gsub("/+$","")).."/"..e end end
table.sort(b)return b end
local function an()local d=X.list and X.list("gpu")()
if not d then return nil,"no GPU"end;local g,a=pcall(X.proxy,d)
if not g or not a then return nil,"cannot open the GPU"end;local c,e=a.getResolution()if not c or c<20 or e<5 then
return nil,"this screen is too small"end;local h,b=pcall(a.getDepth)b=(h and
type(b)==ai)and b or 1
local f={gpu=a,W=c,H=e,depth=b,mono=b<=1}
if b==4 and a.getPaletteColor then local i={}
for j=0,15 do
local l,k=pcall(a.getPaletteColor,j)if l and type(k)==ai then i[#i+1]=k end end;if#i==16 then f.palette=i end end;return f end
local function Q(a)return a:match("([^/]+)/*$")or a end
local function ag()local a=V.uptime()return function()local b=V.uptime()
if b-a>=1 then V.pullSignal(0)a=b end end end
local function ao()local a={V.pullSignal()}
if a[1]=="key_down"then return a[3],a[4],a[1]end;if a[1]=="interrupted"then return 17,nil,a[1]end;return nil,nil,a[1]end
local function ah(b,a,c)local j,u=an()if not j then b("pic: "..u,0xFF6600)return end
local e,f,k=j.gpu,j.W,j.H;local h=c or 1;local r=true;local m=false;local g,d,i;local n,o=1,1;local v=ag()local function t(x)
e.setBackground(0xFFFFFF)e.setForeground(0x000000)e.fill(1,k,f,1," ")
e.set(2,k,T(x,f-2))end
local function w(x,y)
local B={(m and"F Fit"or"F Full"),"B Bar",
#a>1 and"N Next"or nil}if#a>1 then B[4]="P Prev"end;local C=ad().." Quit"
local z=f-2-N(C)-2-15;local D={}for F,E in ipairs({3,1,4,2})do local G=B[E]if G and N(G)+3 <=z then
D[E],z=true,z-N(G)-3 end end
local A=""for E=1,4 do if D[E]then A=A..B[E].." · "end end
A=A..C;z=f-2-N(A)-2;if N(x)>z then x=y(z)end;t(x.."  "..A)end;local function s()return f,r and k-1 or k end
local function p()local y,z=s()local A=Q(a[h])t(
"Reading "..A)g,d,i=nil,nil,nil;local x,B=aa(a[h])i=B
if x then
local C=m and 2 or 1;local D=-1
local F,E,u=pcall(L.decode,x,{maxW=y*C,maxH=z*C,depth=j.depth,palette=j.palette,progress=function(G,H)local I=M(G*100/H)if I~=D and I%5 ==0 then D=I
t(string.format("Reading %s  %d%%",A,I))end;v()end})if F then g,i=E,u else i=E end;x=nil end;d=g
if g and not m then local C,D=K.fit(g.w,g.h,y,z)if C~=g.w or D~=g.h then
local F,E=pcall(K.scale,g,C,D)if F then d=E else d,i=nil,E end end end
if tostring(i):find("not enough memory",1,true)then
i=
"This picture needs more memory than this machine has free. A smaller one, or a .pic of it".." made on a bigger machine with `pic convert`, may do."end;n,o=1,1 end
local function l()local y,z=s()e.setBackground(0x000000)
e.setForeground(0xFFFFFF)e.fill(1,1,f,k," ")local x=Q(a[h])
if not d then
e.set(2,2,T("Cannot show "..x,f-2))local B,A=3,""
for C in tostring(i):gmatch("%S+")do if
A~=""and N(A)+1+N(C)>f-2 then e.set(2,B,T(A,f-2))B,A=B+1,""end;A=A.. (
A~=""and" "or"")..C end;if B<k then e.set(2,B,T(A,f-2))end else
local A,B=math.min(d.w,y),math.min(d.h,z)local C=math.max(0,M((y-d.w)/2))
local D=math.max(0,M((z-d.h)/2))L.paint(e,d,n,o,C+1,D+1,A,B,j.mono,v)end;if r then local A=#a>1 and"  "..h.."/"..#a or""
w(x..
(d and
"  "..d.w.."x"..d.h or"")..A,function(B)return T(x,B-#A)..A end)end end
local function q(x,y)if not d then return end;local B,C=s()
local z=math.max(1,math.min(n+x,d.w-B+1))local A=math.max(1,math.min(o+y,d.h-C+1))if z~=n or A~=
o then n,o=z,A;l()end end;p()l()
while true do local y,x,z=ao()
if z=="tos_focus"then l()elseif y or x then
local A=y and y>0 and y<128 and
string.char(y):lower()or""local B,C=s()
if ak(y,x)or A=="q"then break elseif x==P.LEFT then
q(-math.max(1,M(B/4)),0)elseif x==P.RIGHT then q(math.max(1,M(B/4)),0)elseif x==P.UP then q(0,-
math.max(1,M(C/4)))elseif x==P.DOWN then
q(0,math.max(1,M(C/4)))elseif x==P.HOME then
q(- (d and d.w or 0),- (d and d.h or 0))elseif A=="f"then m=not m;p()l()elseif A=="b"then r=not r;p()l()elseif
(A=="n"or x==P.PGDN)and#a>1 then h=h%#a+1;p()l()elseif(A=="p"or x==P.PGUP)and#a>1 then h=(h-2)%
#a+1;p()l()end end end;e.setBackground(0x000000)e.setForeground(0xFFFFFF)
e.fill(1,1,f,k," ")end
local function ap(a)a("pic — pictures on a text screen",0xFFFF55)
a("  pic <file>                  show a .pic or a .png",0xFFFFFF)
a("  pic <directory>             show the pictures in it, N and P to move",0xFFFFFF)
a("  pic <http://...>            fetch one and show it",0xFFFFFF)
a("  pic info <file>             its format and size",0xFFFFFF)
a("  pic convert <in.png> <out.pic> [--width N] [--height N] [--tier 1|2|3] [--no-dither] [--force]",0xFFFFFF)
a("  Keys: F full size or fit, arrows pan, B bar, "..ad().." quit",0xAAAAAA)end
local function aq(b,a)local d=b[2]
if not d then a("Which file?",0xFF5555)return end;local c,e=aa(d)if not c then a(e,0xFF5555)return end
if K.method(c)then
local f,g,h=K.size(c)if not f then
a(Q(d)..": a .pic that stops early, or of a kind this cannot read.",0xFF5555)return end
a(string.format("%s: MineOS .pic (OCIF %d), %sx%s cells, %d bytes",Q(d),h,tostring(f),tostring(g),
#c),0xFFFFFF)elseif W.is(c)then local f,g=W.size(c)if not f then
a(Q(d)..": a PNG that stops early.",0xFF5555)return end
a(string.format("%s: PNG, %sx%s pixels, %d bytes",Q(d),tostring(f),tostring(g),
#c),0xFFFFFF)else
a("Not a picture this can read (.pic or .png).",0xFF5555)end end
function L.parseConvert(a)local c={maxW=160,maxH=50,depth=8,dither=true}local d={}local b=2
while b<=#a do
local e=a[b]
if e=="--width"or e=="--height"or e=="--tier"then
local f=tonumber(a[b+1])if not f or f<1 then return nil,e.." needs a number"end
if
e=="--width"then c.maxW=f elseif e=="--height"then c.maxH=f elseif f<=1 then c.depth=1 elseif f==2 then c.depth=4 else c.depth=8 end;b=b+2 elseif e=="--no-dither"then c.dither=false;b=b+1 elseif e=="--force"then c.force=true;b=b+1 elseif
e:sub(1,2)=="--"then return nil,"unknown option "..e else d[#d+1]=e;b=b+1 end end;if#d~=2 then return nil,"pic convert <in.png> <out.pic>"end;return c,
d[1],d[2]end
local function ar(b,a)local e,f,c=L.parseConvert(b)if not e then a(f,0xFF5555)return end
c=_(c)if U(c)then a(U(c),0xFF5555)return end
if
not e.force and fs and fs.exists and fs.exists(c)then
a("Already exists: "..
c..". Nothing was written (--force replaces it).",0xFF5555)return end;local g,h=aa(f)if not g then a(h,0xFF5555)return end
if not W.is(g)then a(Q(f)..
" is not a PNG.",0xFF5555)return end;local m=ag()e.progress=function()m()end;local d;d,h=ac.fromPNG(g,e)if not d then a(
"Cannot convert: "..tostring(h),0xFF5555)
return end;local i=K.encode(d)if not
(fs and fs.writeFile)then
a("Nothing here can write a file.",0xFF5555)return end
local k=fs.spaceFree and fs.spaceFree(c)
if type(k)==ai and fs.spaceTotal(c)>0 then
local o=#i-k- (fs.exists(c)and
fs.size(c)or 0)if o>0 then
a(string.format("Not saved: not enough room: %d bytes short.",o),0xFF5555)return end end;local l,j,n=pcall(fs.writeFile,c,i)if
not l or j==false or j==nil then
a("Not saved: "..
tostring(l and(n or"the write was refused")or j),0xFF5555)return end
a(string.format("Wrote %s: %dx%d cells, %d bytes.",c,d.w,d.h,
#i),0x55FF55)end
local function as(b,a)b=b or{}a=a or print;local c=b[1]if
not c or c=="help"or c=="--help"or c=="-h"then ap(a)return end;if
c=="info"then aq(b,a)return end;if c=="convert"then ar(b,a)return end
c=_(c)local d=am(c)
if d then if#d==0 then
a("No .pic or .png files in "..c,0xFF5555)return end;ah(a,d)return end;if not c:match(ab)and not
(fs and fs.exists and fs.exists(c))then
a(U(c)or"No such file: "..c,0xFF5555)return end;ah(a,{c})end;return{commands={pic=as},text=L}