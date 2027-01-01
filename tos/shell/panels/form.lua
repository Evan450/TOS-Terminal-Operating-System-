local f=require("shell.panels.dialogs")
local e=require("shell.panels.textcol")local g={}local h=60
function g.ask(a,b)if f.nobodyThere(a)then return nil end;local o,d=a.D,a.T
local q=b.fields;local j=#q;local y=b.buttons or{"Save","Cancel"}local i,k={},{}local r=0
for J,K in
ipairs(q)do i[J]=tostring(K.value or"")if K.choices then local L;for N,M in ipairs(K.choices)do L=L or
M==i[J]end
if not L then i[J]=K.choices[1]or""end end
k[J]=#i[J]+1;r=math.max(r,e.cells(K.label))end;local u=math.min(h,a.W-4)
r=math.min(r,math.floor(u/2))local v=u-r-2;local C,x
local function D()local J=b.note;if type(J)=="function"then J=J(i)end;if J==C then return
false end
C,x=J,J and f.wrapText(J,u)or{}return true end;D()x=x or{}local z=math.max(b.noteH or#x,2)local s=math.max(1,math.min(j,
a.H-z-6))
local c,p,t=b.focus or 1,0,nil;local l,m,E
local function n(J)local M=l.y+1+J-p;if J<=p or J>p+s then return end
local N,K=q[J],J==c;local L=l.x+2
o.set(L,M,e.slice(N.label..a.padW,1,r),
K and(d.title or d.fg)or d.fg,m)L=L+r+2
if N.signs then
local S=i[J]~=""and i[J]or N.own or" "
o.set(L,M,"‹ ",K and d.fg or d.dim or d.fg,m)
o.set(L+2,M,S,K and(d.sel_fg or d.bg)or d.fg,K and
(d.sel_bg or d.highlight)or m)
o.set(L+3,M," ›",K and d.fg or d.dim or d.fg,m)
o.set(L+7,M,e.slice((K and"Left/Right, or type one"or"")..
a.padW,1,v-7),d.dim or d.fg,m)return end;local O=i[J]
if N.choices then local T=1
for W,X in ipairs(N.choices)do if X==O then T=W end end;local S=N.says and N.says[T]or O;local U=
K and#N.choices>1 and("   %d/%d"):format(T,#N.choices)or
""
S=e.slice(S,1,v-4-#U)local V=e.cells(S)
o.set(L,M,"‹ ",K and d.fg or d.dim or d.fg,m)
o.set(L+2,M,S,K and(d.sel_fg or d.bg)or d.fg,K and
(d.sel_bg or d.highlight)or m)
o.set(L+2+V,M,e.slice(" ›"..U..a.padW,1,v-2-V),
K and d.fg or d.dim or d.fg,m)return end;local P=e.cellOf(O,k[J])
local Q=math.max(1,K and P-v+1 or 1)local R=e.slice(O,Q,Q+v-1)o.set(L,M,R..
string.rep("_",v-e.cells(R)),d.fg,m)if K then
local S=e.slice(O,P,P)
o.set(L+P-Q,M,S~=""and S or" ",d.sel_fg or d.bg,d.sel_bg or d.highlight)end end
local function A()local J=t and f.wrapText(t,u)or x;for K=1,z do
o.set(l.x+2,l.y+s+2+K,e.slice((
J[K]or"")..a.padW,1,u),
t and(d.warning or d.fg)or d.dim or d.fg,m)end end;local function F()
E=f.buttonRow(a,l,l.y+s+z+4,m,y,c>j and c-j or nil)end;local function I()
l,m=f.frame(a,b.style or"info",b.title,u,s+z+4)for J=1,j do n(J)end;A()F()end
f.inFrame(a,I)
local function w(J)local K=c;c=(J-1)% (j+#y)+1
if
c<=j and(c<=p or c>p+s)then p=c<=p and c-1 or c-s;for L=1,j do n(L)end end;if K<=j then n(K)end;if c<=j then n(c)end;if K>j or c>j then F()end end
local function G(J)if J==#y then return true,nil end;if J==1 and b.check then local K,L,M=b.check(i)
if not K then t=tostring(
L or"that is not possible")A()w(
M or c>j and 1 or c)return false end end;return
true,i,J end
local function B(J,L,K)local M,O,N=q[J].choices,q[J].says,1
for P,Q in ipairs(M)do if Q==i[J]then N=P end end
if not K then N=(N-1+L)%#M+1 else K=e.lower(K)
for P=1,#M do
local j=(N-1+P)%#M+1;if
e.lower(O and O[j]or M[j]):sub(1,#K)==K then N=j;break end end end;i[J]=M[N]or""n(J)end
local function H(J,K)if q[J].choices then return B(J,0,K)end
if q[J].signs then i[J]=e.slice(K,1,1)k[J]=
#i[J]+1 else local L=i[J]
K=e.slice(K,1,math.max(0,(q[J].max or 64)-e.cells(L)))i[J]=L:sub(1,k[J]-1)..K..L:sub(k[J])k[J]=
k[J]+#K end;n(J)end
while true do if D()and not t then A()end;local M,Q,K,J=f.pullSignal()local L=q[c]local N,O,P;if t and M==
"key_down"then t=nil;A()end
if M=="key_down"then local R=
not f.isQuit(K,J)and e.typed(K)
if f.isQuit(K,J)then return nil elseif J==28 then if c<j then
w(c+1)else N,O,P=G(math.max(1,c-j))end elseif J==200 then w(
c>j and j or c-1)elseif J==208 or J==15 then w(c+1)elseif not L then
if
J==203 or J==205 then w(j+1+
(c-j-1+ (J==203 and-1 or 1))%#y)end elseif L.choices then if J==203 or J==205 or R==" "then
B(c,J==203 and-1 or 1)elseif R then B(c,0,R)end elseif L.signs and
(J==203 or J==205)then local S=0
for T,U in ipairs(L.signs)do if U==i[c]then S=T end end
S=S==0 and J==203 and#L.signs or
(S+ (J==203 and-2 or 0))%#L.signs+1;i[c]=L.signs[S]n(c)elseif J==203 then k[c]=e.prevCol(i[c],k[c])n(c)elseif
J==205 then k[c]=e.nextCol(i[c],k[c])n(c)elseif J==199 then k[c]=1;n(c)elseif J==207 then
k[c]=#i[c]+1;n(c)elseif J==14 or J==211 then local S,T=i[c],k[c]local U,V=T,T;if L.signs then U,V=1,#S+1 elseif J==14 then
U=e.prevCol(S,T)else V=e.nextCol(S,T)end;i[c]=
S:sub(1,U-1)..S:sub(V)k[c]=U;n(c)elseif R then H(c,R)end elseif M=="clipboard"and type(K)=="string"and L then
H(c,(K:gsub("%c+"," ")))elseif
M=="touch"and type(K)=="number"and type(J)=="number"then for T,S in ipairs(E)do
if J==S.y and K>=S.x1 and K<=S.x2 then N,O,P=G(T)end end;local R=J-l.y-1+p
if
not N and R>p and R<=p+
s and K>l.x and K<l.x+l.w-1 then if R==c and L and L.choices then
B(R,K>l.x+r+4 and 1 or-1)else w(R)end end end;if N then return O,P end end end;return g