local u=require("component")local t=require("computer")
local p=require("stock.stock")
local function z(a,b,c)local k=u.list and u.list("gpu")()if not k then
a("No GPU found.",0xFF0000)return nil end;local l,d=pcall(u.proxy,k)if not l or not d then
a("Cannot open the GPU.",0xFF0000)return nil end;local f,g=d.getResolution()
if not f or not
g then a("Cannot detect screen size.",0xFF0000)return nil end;if f<b or g<c then
a(string.format("Screen too small: need %dx%d, have %dx%d.",b,c,f,g),0xFF6600)return nil end
local m,i=pcall(d.getDepth)
local e=(m and type(i)=="number")and(i<=1 and 1 or
(i<=4 and 2 or 3))or 1
local j=(e==1)and
{fg=0xFFFFFF,dim=0xFFFFFF,border=0xFFFFFF,title=0xFFFFFF,hi=0xFFFFFF,warn=0xFFFFFF,bg=0x000000,sel=0xFFFFFF}or
{fg=0xFFFFFF,dim=0xAAAAAA,bg=0x000000,border=e==2 and
0x55FFFF or 0x00FFFF,title=e==2 and 0xFFFF55 or 0xFFFF00,hi=
e==2 and 0x55FF55 or 0x00FF00,warn=e==2 and 0xFF5555 or 0xFF4040,sel=e==2 and 0x336699 or 0x2A4A6A}
local n=
(e>=2)and{tl="┌",tr="┐",bl="└",br="┘",h="─",v="│"}or{tl="+",tr="+",bl="+",br="+",h="-",v="|"}local h={W=f,H=g,tier=e,T=j,BOX=n,gpu=d}function h.set(F,G,H,o,E)if o then
pcall(d.setForeground,o)end;if E then pcall(d.setBackground,E)end
pcall(d.set,F,G,H)end
function h.fill(F,G,H,I,J,o,E)if o then
pcall(d.setForeground,o)end;if E then pcall(d.setBackground,E)end;pcall(d.fill,F,G,H,I,
J or" ")end;function h.clear()h.fill(1,1,f,g," ",j.fg,j.bg)end;return h end
local function q(a,b)a=tostring(a or"")local c=utf8.len(a)if not c then
a=a:gsub("[\128-\255]","?")c=#a end;if c>b then
return a:sub(1,
utf8.offset(a,math.max(1,b-1)+1)-1).."…"end
return a..string.rep(" ",b-c)end
local function s(a,b)a=tostring(a or"")if#a>b then a=a:sub(1,b)end;return
string.rep(" ",b-#a)..a end
local function w(a)local f,b=pcall(require,"peripheral.inventory")if not f or not b then return nil,
"inventory support unavailable"end
if
not b.available()then return nil,"no inventory controller or transposer attached"end;local e=b.sides()
if#e==0 then return nil,"no inventories found on any side"end;local c,d={},{}
for h,g in ipairs(e)do if a then a(g.name)end;local i=b.stacks(g.side)if i then
d[#d+1]=g.name
for h,j in ipairs(i)do j.sideName=g.name;j.side=g.side;c[#c+1]=j end end end;return c,nil,d end
local function A()return fs and fs.readFile and fs.writeFile end
local function v()return p.readWatches(A()and fs or nil)end;local r
do local a,b=pcall(require,"shell.keys")r=a and b or nil end;local function B(b,a)if r and r.is then return r.is("quit",b,a)end;return
b==17 or a==68 or a==1 end;local function x()
if
r and r.label then local a=r.label("quit")if a~=""then return a end end;return"^Q"end
local function y(b,a)
if a==200 then return"up"elseif
a==208 then return"down"elseif a==201 then return"pgup"elseif a==209 then return"pgdn"elseif a==199 then return"home"elseif a==207 then return"end"elseif a==28 then
return"enter"elseif B(b,a)then return"esc"elseif a==14 then return"back"elseif b and b>=128 then return utf8.char(b)elseif
b and b>=32 and b~=127 then return string.char(b):lower()end;return nil end
local function C(a)local c=z(a,50,16)if not c then return end;local b,e,g=c.T,c.W,c.H;local I,J=v()local G,n,H={},nil,{}
local d,h=1,1;local f,i="",false;local o=false;local K=0;local k=nil;local l,L=5,g-2;local j=L-l+1
local function E(O)
local P,Q,R=w(O and function(V)
c.set(2,g-1,q("Counting "..
V.."...",e-2),b.hi,b.bg)end)if not P then G,n,H={},Q,{}return end;n,H=nil,R or{}local S,T,U=v()
if not U then I,J=S,T end;G=p.applyWatches(p.aggregate(P),I,J)K=t.uptime()end
local function m()local O=p.filter(G,f)if o then O=p.lowStock(O)end;return O end
local function F()local O=m()c.clear()c.fill(1,1,e,1," ",b.bg,b.border)
c.set(2,1,"STOCK",b.bg,b.border)local Q=p.totals(G)
local V=string.format("%d kinds  %s items  %d slots",Q.distinct,p.fmtCount(Q.items),Q.slots)
c.set(math.max(8,e-#V-1),1,V,b.bg,b.border)
local Y=
(#H>0)and("sides: "..table.concat(H,", "))or"no inventories detected"c.set(2,2,q(Y,e-2),b.dim,b.bg)local P={}if f~=""then
P[#P+1]="filter '"..f.."'"end;if o then P[#P+1]="LOW ONLY"end;local W=(#P>0)and
table.concat(P,"  ·  ")or""if i then
W="/"..f.."_"end
c.set(2,3,q(W,e-2),i and b.title or b.hi,b.bg)local R,S,T=9,8,7;local X=e-2-R-S-T-12
c.set(2,4,q("ITEM",X)..s("COUNT",R)..
s("STACKS",S)..s("MIN",T).."  WHERE",b.title,b.bg)
if n then c.set(2,l+1,n,b.warn,b.bg)
c.set(2,l+3,"Attach a transposer or inventory controller",b.dim,b.bg)
c.set(2,l+4,"with a chest next to it, then press R.",b.dim,b.bg)elseif#O==0 then
c.set(2,l+1,(f~=""or o)and"Nothing matches."or"No items found.",b.dim,b.bg)else d=math.min(d,#O)
h=math.min(h,d,math.max(1,#O-j+1))if d>h+j-1 then h=d-j+1 end
for Z=0,j-1 do local ab=h+Z;local _=O[ab]if not _ then break end
local ac=l+Z;local ad=(ab==d)local aa=_.low and b.warn or b.fg
if _.absent then aa=b.warn end;local ae=ad and b.sel or b.bg
if ad then c.fill(1,ac,e,1," ",aa,ae)end
local af=(#_.sides>0)and table.concat(_.sides,",")or"-"if _.absent then af="(none)"end
c.set(2,ac,q(_.label,X)..

s(p.fmtCount(_.total),R)..s(p.fmtStacks(_.total,_.max),S)..
s(_.min and tostring(_.min)or"-",T).."  "..af,aa,ae)end;if#O>j then
c.set(e-10,4,string.format("%d/%d",d,#O),b.dim,b.bg)end end;c.fill(1,g,e,1," ",b.bg,b.border)
local U="Enter=apply  Esc=cancel"
if not i then local Z=x()
for ab,aa in
ipairs({"R refresh · / filter · L low-only · W watch · U unwatch · ^B bg · "..Z,
"R scan · / filter · L low · W watch · U unwatch · ^B bg · "..Z,"R scan · / filter · L low · W/U watch · "..
(Z:match("^%S+")or Z)})do U=aa.." quit"if utf8.len(U)<=e-2 then break end end end;c.set(2,g,q(U,e-2),b.bg,b.border)if k then
c.set(2,g-1,q(k,e-2),b.hi,b.bg)end end
local function M(O,P)local Q,R=tostring(P or""),true
while true do
c.fill(1,g-1,e,1," ",b.fg,b.bg)c.set(2,g-1,O.." "..Q.."_",b.title,b.bg)
local S={t.pullSignal()}
if S[1]=="key_down"then local T=y(S[3],S[4])
if T=="enter"then return tonumber(Q)end;if T=="esc"then return nil end;Q,R=p.numberKey(Q,R,T)elseif
S[1]=="interrupted"then return nil elseif S[1]=="tos_focus"then F()end end end;c.clear()c.fill(1,1,e,1," ",b.bg,b.border)
c.set(2,1,"STOCK",b.bg,b.border)c.set(2,g-1,"Looking for chests...",b.hi,b.bg)
E(true)F()local N=10
while true do local P={t.pullSignal(1)}local O=P[1]
if O=="key_down"then
local Q=y(P[3],P[4])k=nil
if i then
if Q=="enter"then i=false elseif Q=="esc"then i=false;f=""elseif Q=="back"then f=f:sub(1,
(utf8.offset(f,-1)or 1)-1)elseif
Q and utf8.len(Q)==1 then f=f..Q end;d,h=1,1 elseif Q=="q"or Q=="esc"then break elseif Q=="r"then E(true)
k=not n and"Rescanned."or nil elseif Q=="/"then i=true elseif Q=="l"then o=not o;d,h=1,1 elseif Q=="up"then d=math.max(1,d-1)elseif Q=="down"then d=math.min(math.max(1,
#m()),d+1)elseif Q=="pgup"then
d=math.max(1,d-j)elseif Q=="pgdn"then d=math.min(math.max(1,#m()),d+j)elseif Q=="home"then
d=1 elseif Q=="end"then d=math.max(1,#m())elseif Q=="w"then local R=m()[d]
if R then
local S=M("Warn when '"..
R.label.."' drops below:",R.min or 64)
if S then local T,U=p.changeWatch(fs,R.key,S,R.label)
k=
T and("Watching "..R.label..
" (min "..S..").")or("Not saved (needs admin): "..tostring(U))E()end end elseif Q=="u"then local R=m()[d]
if R and I[R.key]then
local S,T=p.changeWatch(fs,R.key,nil)
k=
S and("Stopped watching "..R.label..".")or("Could not save: "..tostring(T))E()end end;F()elseif O=="interrupted"then break elseif O=="tos_focus"then F()elseif O==nil or O=="timer"then if
t.uptime()-K>=N then E()F()end end end;c.clear()pcall(c.gpu.setForeground,0xFFFFFF)
pcall(c.gpu.setBackground,0x000000)end
local function D(b,a)
local c=b and b[1]and tostring(b[1]):lower()or nil
if c=="help"then
a("stock — what is in your base, and what is running short.",0xFFFF55)a("",0xAAAAAA)
a("  stock            Open the live monitor (full screen)",0xFFFFFF)
a("  stock list       One-shot listing to the shell",0xFFFFFF)
a("  stock low        Only what is below its watch threshold",0xFFFFFF)
a("  stock sides      Which inventories are attached",0xFFFFFF)a("",0xAAAAAA)
a("In the monitor: R rescan · / filter · L low-only · W set a",0xAAAAAA)
a("threshold on the highlighted item · U remove it · "..x().." quit.",0xAAAAAA)
a("Thresholds are saved in "..p.WATCH_FILE..".",0xAAAAAA)a("",0xAAAAAA)
a("Needs a transposer or inventory controller with at least one",0xAAAAAA)
a("inventory next to it. Items are totalled by their registry",0xAAAAAA)
a("name, so two mods' identically-named items stay separate.",0xAAAAAA)return end
if c=="sides"then local f,d=pcall(require,"peripheral.inventory")if
not f or not d or not d.available()then
a("No inventory controller or transposer attached.",0xFF5555)return end
local e=d.sides()
if#e==0 then a("No inventories on any side.",0xAAAAAA)return end
a(string.format(" %-8s %s","side","slots"),0xFFFF55)for h,g in ipairs(e)do
a(string.format(" %-8s %d",g.name,g.size),0xFFFFFF)end;return end
if c=="list"or c=="low"then local f,j,g=w()if not f then a(tostring(j),0xFF5555)
return end;local h,k=v()
local d=p.applyWatches(p.aggregate(f),h,k)
if c=="low"then d=p.lowStock(d)
if#d==0 then
a("Nothing is below its threshold.",0x55FF55)local l=0;for m in pairs(h)do l=l+1 end;if l==0 then
a("(No thresholds set — open 'stock' and press W on an item.)",0xAAAAAA)end;return end end
if#d==0 then a("No items found.",0xAAAAAA)return end
a(string.format(" %-30s %9s %8s %6s","item","count","stacks","min"),0xFFFF55)local e=0
for m,l in ipairs(d)do if e>=40 then
a(string.format(" ... and %d more (use 'stock' for the full list)",#d-e),0xAAAAAA)break end
a(string.format(" %s %9s %8s %6s",q(l.label,30),p.fmtCount(l.total),p.fmtStacks(l.total,l.max),
l.min and tostring(l.min)or"-"),
l.low and 0xFF5555 or 0xFFFFFF)e=e+1 end;local i=p.totals(d)
a(string.format(" %d kinds, %s items across %s",i.distinct,p.fmtCount(i.items),(#
(g or{})>0)and table.concat(g,", ")or"?"),0xAAAAAA)return end;if c then a("Unknown subcommand: "..c,0xFF5555)
a("Try 'stock help'.",0xAAAAAA)return end;C(a)end;return{commands={stock=D}}