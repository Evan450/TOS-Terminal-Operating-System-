
local aC,aD,aE,aF,as,ae,ai,al,at="Cannot scan: ","Custom Nuke","\226\150\146","blast damage","config","custom","design","shelter","string"local au=require("component")local aG=require("computer")
local aa=require("warhead.model")local ad=require("warhead.report")local Z=aa.D;local ag=aa.num;local X={}local ah;do
local a,b=pcall(require,"shell.keys")ah=a and b or nil end;local function ao(b,a)if ah and ah.is then return
ah.is("quit",b,a)end
return b==17 or a==68 or a==1 end
local function ap()if ah and ah.label then
local a=ah.label("quit")if a~=""then return a end end;return"^Q"end
local _={ENTER=28,BACK=14,DEL=211,TAB=15,UP=200,DOWN=208,LEFT=203,RIGHT=205,PGUP=201,PGDN=209,HOME=199,END=207}local function ac(a)local b=0
for c=1,#a do local d=a:byte(c)if d<0x80 or d>=0xC0 then b=b+1 end end;return b end
local function am(c,d,e)local b,a={},0
for f=1,#c do
local g=c:byte(f)if g<0x80 or g>=0xC0 then a=a+1;b[a]=f end end;b[a+1]=#c+1;d,e=math.max(1,d),math.min(a,e)
if d>e then return""end;return c:sub(b[d],b[e+1]-1)end
local function ab(a,b)a=tostring(a or"")local c=ac(a)if c>b then return am(a,1,b)end;return a..string.rep(" ",
b-c)end;X.ulen,X.pad=ac,ab
function X.fitKeys(b,a,c)local e=" \194\183 "local d={}for g,f in ipairs(b)do d[#d+1]=f
if ac(
table.concat(d,e)..e..a)>c then d[#d]=nil;break end end;if#d==0 then return a end;return
table.concat(d,e)..e..a end
function X.wrap(a,b,c)if ac(a)<=b then return{a}end;local h,i=0,a;local e=
not c and a:match("^(%u%l+ +)%S")or nil;if e and#e<=12 then
h=math.min(#e,math.floor(b/4))i=a:sub(#e+1)else e=nil end
local f,d={},e or""local g=true
for j in i:gmatch("%S+")do
local k=g and(d..j)or(d.." "..j)if ac(k)>b and not g then f[#f+1]=d;d=string.rep(" ",h)..j else
d=k end;g=false end;if d~=""then f[#f+1]=d end;return f end;local aH=".warhead"
function X.newSettings()return{cfg={},designs={},order={},places={}}end
function X.parseSettings(a)local b=X.newSettings()if type(a)~=at then return b end
for c in
(a.."\n"):gmatch("(.-)\r?\n")do local d,f=c:match("^cfg (%S+) (%S+)$")if
d and Z.CONFIG[d]~=nil then
if Z.CONFIG_BOOL[d]then b.cfg[d]=(f=="true")else b.cfg[d]=tonumber(f)end end
local e,h=c:match("^design ([^\t]+)\t(.*)$")
if e then local l={}local k=0
for m in(h..","):gmatch("([^,]*),")do k=k+1
if k>Z.CUSTOM_SLOTS then break end;if m~="-"and m~=""and
(aa.byKey[m]or m==Z.DROP_UPGRADE.key)then l[k]=m end end
if not b.designs[e]then b.order[#b.order+1]=e end;b.designs[e]=l end;local g,i,j=c:match("^place (%-?%d+) (%-?%d+) (.+)$")if g then
b.places[#
b.places+1]={dx=tonumber(g),dz=tonumber(i),name=j}end end;return b end
function X.serializeSettings(a)local b={"WARHEAD1"}local c={}
for d in pairs(a.cfg)do c[#c+1]=d end;table.sort(c)for e,d in ipairs(c)do b[#b+1]="cfg "..
d.." "..tostring(a.cfg[d])end
for e,d in
ipairs(a.order)do local f=a.designs[d]
if f then local g={}
for h=1,Z.CUSTOM_SLOTS do local i=f[h]g[h]=
(type(i)=="table"and i.key)or i or"-"end
b[#b+1]="design "..d.."\t"..table.concat(g,",")end end;for e,d in ipairs(a.places)do
b[#b+1]=string.format("place %d %d %s",d.dx,d.dz,d.name)end;return
table.concat(b,"\n").."\n"end
local function ax()if not(fs and fs.home)then return nil end
local b,a=pcall(fs.home)
if not b or type(a)~=at or a=="/tmp"then return nil end;return a.."/"..aH end;local an
local function av()local a=ax()an=nil
if a and fs.exists and fs.exists(a)then
local c,b,d=pcall(fs.readFile,a)
if c and type(b)==at then return X.parseSettings(b)end;an=tostring(c and d or b)end;return X.newSettings()end
local function aw(a)local c=ax()if not c or not fs.writeFile then
return false,"no home directory to save in"end;if an then return false,
"the settings already there cannot be read ("..an..")"end
local d,b,e=pcall(
fs.writeFileAtomic or fs.writeFile,c,X.serializeSettings(a))if not d then return false,tostring(b)end
if b==false or b==nil then return false,tostring(
e or"the write was refused")end;return true end;X.MOST=100000;function X.whole(a,b)local c=tonumber(a or"")
c=c and math.tointeger(c)
return c and c>=b and c<=X.MOST and c or nil end;local function ay(a)return

a and a>0 and a<256 and string.char(a):lower()or""end
function X.cleanName(a)
a=tostring(
a or""):gsub("[%c]"," "):gsub("^%s+",""):gsub("%s+$","")if ac(a)>24 then a=am(a,1,24)end;return a end
function X.catalogue()
local a={{group=aD,kind=ae,key=ae,name="Custom Nuke (designer)"}}for d,c in ipairs(Z.BOMBS)do
a[#a+1]={group="Bombs",kind="bomb",key=c.key,name=c.name,ref=c}end;for c,b in ipairs(Z.MISSILES)do
a[#a+1]={group="Missiles",kind="missile",key=b.key,name=b.name,ref=b}end;for c,b in ipairs(Z.WARHEADS)do
a[#a+1]={group="Missile warheads",kind="missile",key=b.key,name=b.name,ref=b}end;return a end
function X.find(a)if type(a)~=at or a==""then return nil end;local b=a:lower()
local c=X.catalogue()for e,d in ipairs(c)do if d.key==b then return d end end;for e,d in ipairs(c)do if
d.name:lower()==b then return d end end;for e,d in ipairs(c)do if
d.name:lower():find(b,1,true)then return d end end;return nil end
function X.outcome(a,b,c)
if a.kind==ae then local e,f=aa.stages(c or{},b)
local d=aa.customOutcome(e,b)d.name=aD;d.fall=f.fall;return d,e,f elseif a.kind=="bomb"then
return aa.bombOutcome(a.ref,b)end;return aa.missileOutcome(a.ref,b)end
local function aq()local b,a=pcall(require,"peripheral.inventory")if not b or
type(a)~="table"or not a.sides then
return nil,"no transposer or inventory controller attached"end
if a.available and
not a.available()then return nil,"no transposer or inventory controller attached"end;return a end;local aI={bottom=0,down=0,top=1,up=1,north=2,south=3,west=4,east=5}
local function ar(a,b)
local c,e=a.stacks(b)if not c then return nil,e end;local d={}for g,f in ipairs(c)do
d[f.slot]={id=f.id,dmg=f.damage,count=f.count,label=f.label}end;return d end
function X.identify(b,a)if b==Z.CUSTOM_SLOTS then return X.find(ae)end;local c,d
for f,e in
ipairs(Z.BOMBS)do
if e.slots==b then local g=0;for h,i in ipairs(e.parts or{})do
if aa.partMatches(i,a[h])then g=g+1 end end;for h,i in pairs(e.filled or{})do if
aa.partMatches(i,a[h])then g=g+1 end end
if e.perCharge then for h=1,e.slots do if
aa.partMatches(e.perCharge,a[h])then g=g+1 end end end;if not d or g>d then c,d=e,g end end end;if not c then return nil end;return X.find(c.key)end
function X.slotsFromContents(a)local b,c={},{}
for d=1,Z.CUSTOM_SLOTS do local e=a[d]
if e then local f=aa.lookup(e.id,e.dmg)
if f then
b[d]=f.key elseif e.id==Z.DROP_UPGRADE.id then b[d]=Z.DROP_UPGRADE.key else c[#c+1]={slot=d,label=e.label or
e.id}end end end;return b,c end
function X.stockFromContents(a)local b,c={},0;for e,d in pairs(a)do local f=aa.lookup(d.id,d.dmg)
if f then b[f.key]=(
b[f.key]or 0)+ (d.count or 1)c=c+1 end end;return b,c end
local function az(b,a)local c=b.sides()
if#c==0 then return nil,"nothing to read on any side"end;if a then local d=aI[a:lower()]or tonumber(a)for f,e in ipairs(c)do if e.side==d then
return e end end
return nil,"no inventory on side "..a end
return c end
local Y={title=0xFFFF55,fg=0xFFFFFF,dim=0xAAAAAA,hi=0x55FF55,warn=0xFF5555}local function aj(a,b)
for d,c in ipairs(b)do a(c[1],Y[c[2]]or 0xFFFFFF)end end;local function aJ()
local b=require("warhead.best")local a={}for d,c in ipairs(b.ORDER)do a[#a+1]=c end;a[#a+1]="euph"
return a,b end
local function aK(a)local b={}
local c,d={},{}
for f,e in ipairs(a.slots)do
local g=type(e)=="table"and e.key or e;if not c[g]then d[#d+1]=g end;c[g]=(c[g]or 0)+1 end;for f,e in ipairs(d)do local g=aa.byKey[e]
local h=g and g.name or Z.DROP_UPGRADE.name
b[#b+1]={string.format("  %2d x %s",c[e],h),"fg"}end
b[#b+1]={string.format("  %d of %d slots. One item per slot is enough; stacks count once.",
#a.slots,Z.CUSTOM_SLOTS),"dim"}return b end
local function aA(a)
a("warhead — HBM Nuclear Tech nuke designer and simulator ("..Z.SOURCE..")",Y.title)
a("  warhead                         the full-screen simulator",Y.fg)
a("  warhead list                    every warhead it knows",Y.fg)
a("  warhead sim <name>              what one would do (e.g. warhead sim tsar)",Y.fg)
a("  warhead best <kind> [radius N] [salt] [stock <side>]",Y.fg)
a("                                  design the best custom nuke",Y.dim)
a("        kinds: tnt nuke hydro bale schrab sol euph",Y.dim)
a("  warhead scan [side]             read a bomb next to a transposer",Y.fg)
a("  warhead shelter <name> <dist> <material> [thick]",Y.fg)
a("  warhead materials               what a shelter can be built from",Y.fg)
a("  warhead config [set K V | reset [K]]   your server's hbm.cfg values",Y.fg)end
local function aL(b,c,a)local e=b[2]
if e=="set"then local g,h=b[3],b[4]if not g or Z.CONFIG[g]==nil then
c("Unknown key: "..
tostring(
g or"(none given)").." (warhead config lists them)",Y.warn)return end
if
Z.CONFIG_BOOL[g]then if h~="true"and h~="false"then
c(g.." is true or false.",Y.warn)return end;a.cfg[g]=(h=="true")else
local k=X.whole(h,0)if not k then
c(g.." needs a number, whole and at most "..X.MOST..".",Y.warn)return end;a.cfg[g]=k end;local i,j=aw(a)
c(i and
("Set "..g.." = "..tostring(a.cfg[g]))or("Not saved: "..tostring(j)),
i and Y.hi or Y.warn)return elseif e=="reset"then if b[3]and Z.CONFIG[b[3]]==nil then
c("Unknown key: "..b[3]..
" (warhead config lists them)",Y.warn)return end;if b[3]then
a.cfg[b[3]]=nil else a.cfg={}end;local g,h=aw(a)
c(g and"Reset."or
("Not saved: "..tostring(h)),g and Y.hi or Y.warn)return end;local f=aa.config(a.cfg)local d={}
for g in pairs(Z.CONFIG)do d[#d+1]=g end;table.sort(d)
c("Config ("..Z.SOURCE.." defaults; * = yours):",Y.title)for h,g in ipairs(d)do
c(string.format("  %-22s %-8s%s",g,tostring(f[g]),a.cfg[g]~=nil and" *"or""),
a.cfg[g]~=nil and Y.hi or Y.fg)end end
local function aM(c,a,b)local e,g=aq()if not e then a(aC..g..".",Y.warn)return end
local d,h=az(e,c[2])if not d then a(aC..h..".",Y.warn)return end
if d.side then d={d}end;local f=0
for j,i in ipairs(d)do local l=ar(e,i.side)
local k=l and X.identify(i.size,l)
if k then f=f+1
a(string.format("%s side (%d slots): %s",i.name,i.size,k.name),Y.title)local m
if k.kind==ae then local n,o=X.slotsFromContents(l)local p
m,p=X.outcome(k,b,n)if m.fall then
a("  Has the Drop Upgrade: it falls, then goes off where it lands.",Y.dim)end;for j,q in ipairs(o)do
a(string.format("  slot %d holds %s, which adds nothing",q.slot,q.label),Y.dim)end else
m=aa.bombOutcome(k.ref,b,l)end;aj(a,ad.lines(m,b))a("",Y.fg)end end;if f==0 then
a("No HBM bomb found next to the transposer.",Y.warn)end end
local function aN(b,a,c)local k,h=aJ()local i=b[2]local l=false
for n,d in ipairs(k)do if d==i then l=true end end
if not l then
a("Which kind of blast? "..table.concat(k," "),Y.warn)for n,d in ipairs(h.ORDER)do
a(string.format("  %-7s %s",d,h.GOALS[d].name),Y.dim)end
a("  euph    Anti Mass (beams)",Y.dim)return end;local f={}local e=3
while b[e]do local d=b[e]
if d=="radius"then f.radius=X.whole(b[e+1],1)if
not f.radius then
a("radius needs a whole number: warhead best "..i.." radius 80",Y.warn)return end;e=e+1 elseif d=="salt"then
f.salt=true elseif d=="stock"then local p,r=aq()if not p then
a("Cannot read stock: "..r..".",Y.warn)return end;local o,t=az(p,b[e+1])
if
not o or not o.side then a("Name the chest's side: stock <side>.",Y.warn)return end;local s=ar(p,o.side)local q
f.stock,q=X.stockFromContents(s or{})
a(string.format("Designing from the %s chest (%d ingredient stacks).",o.name,q),Y.dim)e=e+1 else
a("What is \""..d.."\"? It takes: radius N, salt, stock <side>.",Y.warn)return end;e=e+1 end;local g,j
if i=="euph"then g,j=h.designEuph(c,f)else g,j=h.design(i,c,f)end;if not g then
a("No design: "..tostring(j)..".",Y.warn)return end
a("Best "..
g.goal.name:lower().." custom nuke:",Y.title)aj(a,aK(g))if g.short then
a("It cannot reach radius "..f.radius.."; this is the most it can do.",Y.warn)end;local m=g.outcome;m.name=nil
aj(a,ad.lines(m,c))end
local function aO(b,a,c,d)local g=X.find(b[2]or"")
local h,i,j=X.whole(b[3],0),b[4],X.whole(b[5]or"3",0)
if not g or not h or not i or not j then
a("Usage: warhead shelter <name> <distance> <material> [thickness], in whole blocks",Y.warn)
a("  e.g. warhead shelter tsar 120 concrete 4      (materials: warhead materials)",Y.dim)return end;local f=ad.mat(i)if not f then
a("Unknown material: "..i.." (see warhead materials).",Y.warn)return end
local k=X.outcome(g,c,d.designs[d.order[1]or""])local l=aa.effects(k,c)
a(string.format("%s, %s wall %d thick at %d blocks:",g.name,f.name,j,h),Y.title)
aj(a,ad.shelterLines(aa.shelter(k,l,f,h,j),f,l))end
local function aP(b,a)local e=av()local d=aa.config(e.cfg)local c=b[1]
if c=="help"or c=="-h"or
c=="--help"then aA(a)elseif c=="list"then local f
for h,g in ipairs(X.catalogue())do if g.group~=f then
a(g.group,Y.title)f=g.group end
local i=string.format("  %-18s %s",g.key,g.name)
if g.kind~=ae then local j=X.outcome(g,d)
i=i..
"  -  "..
(ad.ENGINE[j.engine]or j.engine)..
(j.radius and(" r"..j.radius)or(j.power and
(" power "..ag(j.power))or""))end;a(i,Y.fg)end elseif c=="sim"then local f=table.concat(b," ",2)
if
f:match("^design ")or e.designs[f]then
local h=e.designs[f]and f or f:gsub("^design ","")local i=e.designs[h]if not i then
a("No saved design called "..h..".",Y.warn)return true end
local j=X.outcome(X.find(ae),d,i)j.name="Custom Nuke \""..h.."\""
aj(a,ad.lines(j,d))return true end;local g=X.find(f)
if not g or g.kind==ae then
a("Which warhead? `warhead list` shows them; a saved design is `warhead sim design <name>`.",Y.warn)return true end;aj(a,ad.lines(X.outcome(g,d),d))elseif c=="best"then
aN(b,a,d)elseif c=="scan"then aM(b,a,d)elseif c==al then aO(b,a,d,e)elseif c=="materials"then
a("Material             nuke  radiation   (resistance; see README)",Y.title)for g,f in ipairs(Z.MATERIALS)do
a(string.format("  %-10s %-24s %8s %8s",f.key,f.name,ag(f.nuke),ag(f.rad)),Y.fg)end elseif c==as then aL(b,a,e)else return
false end;return true end
local function aQ(a)local l=au.list and au.list("gpu")()if not l then
return nil,"no GPU"end;local m,b=pcall(au.proxy,l)if not m or not b then
return nil,"cannot open the GPU"end;local h,i=b.getResolution()
if not h or h<80 or
i<24 then return nil,
string.format("the full screen needs 80x24 (this one is %sx%s)",tostring(h),tostring(i))end;local n,k=pcall(b.getDepth)local c=
(n and type(k)=="number")and(
k<=1 and 1 or(k<=4 and 2 or 3))or 1
local o=

(c==1)and
{fg=0xFFFFFF,dim=0xFFFFFF,bg=0x000000,border=0xFFFFFF,title=0xFFFFFF,hi=0xFFFFFF,warn=0xFFFFFF,selfg=0x000000,selbg=0xFFFFFF,r1=0xFFFFFF,r2=0xFFFFFF,r3=0xFFFFFF,r4=0xFFFFFF}or
{fg=0xFFFFFF,dim=0xAAAAAA,bg=0x000000,border=c==2 and 0x55FFFF or 0x00FFFF,title=c==2 and 0xFFFF55 or 0xFFFF00,hi=
c==2 and 0x55FF55 or 0x00FF00,warn=c==2 and 0xFF5555 or 0xFF4040,selfg=0x000000,selbg=
c==2 and 0x55FFFF or 0x00FFFF,r1=c==2 and 0xFF5555 or 0xFF3030,r2=
c==2 and 0xFFAA00 or 0xFF8000,r3=c==2 and 0xFFFF55 or 0xFFE040,r4=c==2 and 0x55FF55 or 0x80C040}local g={W=h,H=i,tier=c,T=o,gpu=b,mono=c==1}local d,j,e,f=nil,{},0xFFFFFF,0x000000
function g.set(q,p,r,s,t)e,f=
s or e,t or f
if d then local u=d[p]if not u then u={}d[p]=u end;local v=#u;u[v+1],u[v+2],u[v+3],u[
v+4]=q,r,e,f;return end;j[p]=nil;pcall(b.setForeground,e)
pcall(b.setBackground,f)pcall(b.set,q,p,r)end
function g.fill(r,p,s,q,t,u,v)if d then local w=(t or" "):rep(s)
for x=p,p+q-1 do g.set(r,x,w,u,v)end;return end;e,f=u or e,v or f;for w=p,p+q-1 do
j[w]=nil end;pcall(b.setForeground,e)
pcall(b.setBackground,f)pcall(b.fill,r,p,s,q,t or" ")end
function g.show(p)d={}local s,t=pcall(p)local u,q,r=d,nil,nil;d=nil;if not s then error(t,0)end
for v=1,i do
local w=u[v]local x=w and table.concat(w,"\1")
if x and j[v]~=x then j[v]=x
for y=1,#w,4 do
if w[
y+2]~=q then q=w[y+2]pcall(b.setForeground,q)end
if w[y+3]~=r then r=w[y+3]pcall(b.setBackground,r)end;pcall(b.set,w[y],v,w[y+1])end end end end;return g end
local function ak(a)local b={aG.pullSignal()}
if b[1]=="tos_focus"and a then a()end;if b[1]=="key_down"then return b[3],b[4],b[1]end;if
b[1]=="interrupted"then return 17,nil,b[1]end;return nil,nil,b[1],
b[1]=="clipboard"and
type(b[3])==at and utf8.len(b[3])and
b[3]:gsub("%c","")or nil end
local function af(a)
if type(a)~="number"or a<32 or a>=127 and a<160 or a>=
0xD800 and a<0xF900 then return nil end;return utf8.char(a)end
local function aB(a)
if not a:find("[\128-\255]")then return a:lower()end;local c,b=pcall(require,"unicode")
return
c and type(b)=="table"and b.lower and b.lower(a)or a:lower()end
local function aR(a)local c,aU=aQ(a)if not c then
a("warhead: "..aU..". The commands still work: warhead help",0xFF6600)return end;local b,d,p=c.T,c.W,c.H
local i=av()local l=aa.config(i.cfg)local x;local q=X.catalogue()local m,E=1,1;local f="list"
local r,L=nil,"hi"local j={}local n=nil;local s=false;local h=1;local o,y,z=50,11,3;for bk,bl in ipairs(Z.MATERIALS)do if
bl.key=="concrete"then y=bk end end
local function k(bk,bl)r,L=bk,bl or"hi"end;local R=true
local function M()if R then local bk=av()if not an then i=bk end end end
local function F(bk)M()bk(i)l=aa.config(i.cfg)local bl,bm=aw(i)R=bl;return bl,bm end;local function H(bk)return b[bk]or b.fg end;local e,g=3,p-2;local A="list"
local function I()
local bm=f==ai or((f=="map"or
f==al)and A==ai)local bk=bm and q[1]or q[m]local bl,bn,bo=X.outcome(bk,l,j)if
bk.kind==ae then
bl.name=n and("Custom Nuke \""..n.."\"")or aD end;return bl,aa.effects(bl,l),bn,bo,bk end
local function B(bk)c.fill(1,1,d,1," ",b.bg,b.border)
c.set(2,1,ab("WARHEAD  "..bk,d-30),b.bg,b.border)
local bl=Z.SOURCE.. (next(i.cfg)and" +config"or"")c.set(d-ac(bl),1,bl,b.bg,b.border)
c.fill(1,2,d,1,c.mono and"-"or"─",b.dim,b.bg)end
local function C(bk)c.fill(1,p-1,d,1," ",b.fg,b.bg)if r then
c.set(2,p-1,ab(r,d-2),H(L),b.bg)end;c.fill(1,p,d,1," ",b.bg,b.border)
c.set(2,p,ab(X.fitKeys(bk,
ap().." ".. (f=="list"and"Quit"or"Back"),
d-2),d-2),b.bg,b.border)end
local function t(bm,bn,bk,bl,bo)
for bq,bp in ipairs(bm)do for bq,br in ipairs(X.wrap(bp[1],bl))do if bk>bo then return bk end
c.set(bn,bk,ab(br,bl),H(bp[2]),b.bg)bk=bk+1 end end;return bk end;local v
local function S(bo,bk,bl,bm,bn)local bp=c.mono;local bt,bq=bp and"="or"═",bp and"|"or"║"
if
not bp then
c.set(bk+1,bl+bn,string.rep(" ",bm),b.bg,0x1A1A1A)c.fill(bk+bm,bl+1,1,bn," ",b.bg,0x1A1A1A)end;local br=string.rep(bt,bm-2)
c.set(bk,bl,(bp and"+"or"╔")..br.. (
bp and"+"or"╗"),b.border,b.bg)
c.set(bk,bl+bn-1,(bp and"+"or"╚")..
br.. (bp and"+"or"╝"),b.border,b.bg)c.fill(bk,bl+1,1,bn-2,bq,b.border,b.bg)c.fill(bk+bm-1,bl+1,1,
bn-2,bq,b.border,b.bg)
c.fill(bk+1,bl+1,bm-2,bn-2," ",b.fg,b.bg)local bs=ab(bo,math.min(ac(bo),bm-6))
c.set(bk+math.floor((bm-
ac(bs)-4)/2),bl,
(bp and"[ "or"╡ ")..bs.. (bp and" ]"or" ╞"),b.title,b.bg)end
local function N(bl,bm,bn,bo,bk)v()local bp=math.min(d-12,60)local bu=X.wrap(bm,bp-4,true)local bs=math.min(
#bu,p-8-bk)local bt=bs+bk+4
local bq,br=
math.floor((d-bp)/2)+1,math.floor((p-bt)/2)+1;S(bl,bq,br,bp,bt)for bv=1,bs do
c.set(bq+2,br+bv,ab(bu[bv],bp-4),H(bn),b.bg)end
c.set(bq+2,br+bt-2,ab(bo,bp-4),b.dim,b.bg)return bq,br+bs+1,bp end
local function J(bk,bl,bm)local bn=tostring(bm or"")local bo=bn~=""local bq,br,bp
local function bs()bq,br,bp=N(bk,bl,"fg","Enter OK · "..
ap().." cancel",1)end;bs()
while true do local bt=bn.."_"local bv=ac(bt)- (bp-4)if bv>0 then
bt=am(bt,bv+1,ac(bt))end
c.set(bq+2,br,ab(bt,bp-4),b.title,b.bg)local bw,bu,by,bx=ak(bs)if bu==_.ENTER then return bn end
if ao(bw,bu)then return nil end
if bu==_.BACK then bn,bo=am(bn,1,ac(bn)-1),false else local bz=bx or af(bw)if bz then bn,bo=(
bo and""or bn)..bz,false end end end end
local function K(bk)
local function bl()N("Confirm",bk,"warn","Y Yes · N No",0)end;bl()
while true do local bm,bo=ak(bl)if ao(bm,bo)then return false end;local bn=ay(bm)if bn=="y"then
return true end;if bn=="n"then return false end end end
local function aV(bk,bl)r=nil
local function bm()N("Warhead",bk,bl,"Any key to go on",0)end;bm()local bn,bo;repeat bn,bo=ak(bm)until bn or bo end
local function D(bk,bl,bm)local bo=bm or""local bn,bp=1,1;local bq,br,bs,bt=6,4,d-12,p-7;local function bu()v()S(bk,bq,br,bs,bt)
c.set(bq+2,
br+bt-2,ab("Type to filter · Enter pick · "..ap().." cancel",bs-4),b.dim,b.bg)end;bu()
while true do
local bv={}
for bD,bC in ipairs(bl)do if bo==""or aB(bC[1]):find(aB(bo),1,true)then bv[#bv+
1]=bC end end;if bn>#bv then bn=math.max(1,#bv)end;local bx=bt-4
if bn<bp then bp=bn end;if bn>bp+bx-1 then bp=bn-bx+1 end;local bz=
(#bv==0 and 0 or bn).."/"..#bv
c.set(bq+2,br+1,ab("Filter: "..bo.."_",
bs-5-ac(bz)).." "..bz,b.title,b.bg)c.fill(bq+1,br+2,bs-2,bx," ",b.fg,b.bg)if#bv==0 then
c.set(bq+2,br+2,"Nothing matches.",b.dim,b.bg)end
for bC=0,bx-1 do local bD=bv[bp+bC]if bD then
local bE=(bp+bC==bn)
c.set(bq+1,br+2+bC,ab(" "..bD[1],bs-2),bE and b.selfg or H(bD[2]),bE and
b.selbg or b.bg)end end;local by,bw,bB,bA=ak(bu)if ao(by,bw)then return nil end;if bw==_.ENTER then return
bv[bn]and bv[bn][3]end
if bw==_.UP then bn=math.max(1,bn-1)elseif bw==
_.DOWN then bn=math.min(#bv,bn+1)elseif bw==_.PGUP then
bn=math.max(1,bn-bx)elseif bw==_.PGDN then bn=math.min(#bv,bn+bx)elseif bw==_.BACK then
bo=am(bo,1,ac(bo)-1)bn=1 elseif bA or af(by)then bo=bo.. (bA or af(by))bn=1 end end end;local G=30
local function aW()local bk,bl={},nil
for bn,bm in ipairs(q)do if bm.group~=bl then
bk[#bk+1]={header=bm.group}bl=bm.group end;bk[#bk+1]={index=bn}end;return bk end
local function aX()B("simulator")local bn=aW()local bk=1
for bq,br in ipairs(bn)do if br.index==m then bk=bq end end;local bm=g-e+1;if bk<E then E=bk end;if bk>E+bm-1 then E=bk-bm+1 end
c.fill(1,e,d,bm," ",b.fg,b.bg)
for bq=0,bm-1 do local br=bn[E+bq]local bs=e+bq
if br then
if br.header then
c.set(1,bs,ab(" "..br.header,G),b.title,b.bg)else local bu=q[br.index]local bt=br.index==m
c.set(1,bs,ab("   "..bu.name,G),bt and
b.selfg or b.fg,bt and b.selbg or b.bg)end end end;for bq=e,g do
c.set(G+1,bq,c.mono and"|"or"│",b.dim,b.bg)end;local bo,bp=I()local bl=ad.lines(bo,l,bp)if
q[m].kind==ae then bl[#bl+1]={"","fg"}
bl[#bl+1]={"Enter opens the designer.","dim"}end;t(bl,G+3,e,d-G-3,g)
C({"\226\134\145\226\134\147 Select","Enter Design","M Map","S Shelter","K Scan","C Config"})end;local O=16
local function aY(bk)
if bk==Z.DROP_UPGRADE.key then return"Drop Upgrade"end;local bl=aa.byKey[bk]return bl and bl.name or""end
local function aZ()
B("custom nuke designer".. (n and(" - "..n)or""))c.fill(1,e,d,g-e+1," ",b.fg,b.bg)
c.set(2,e,"Slots (one item each; a stack counts once)",b.dim,b.bg)
for bs=1,Z.CUSTOM_SLOTS do local bv=(bs-1)%3;local bw=math.floor((bs-1)/3)
local bx=2+bv*O;local by=e+1+bw;local bz=j[bs]and aY(j[bs])or"."
local bt=(bs==h)local bu=j[bs]and aa.byKey[j[bs]]local bA=bu and
(bu.m and b.title or b.fg)or b.dim
c.set(bx,by,ab(string.format("%2d %s",bs,bz),
O-1),bt and b.selfg or bA,bt and b.selbg or b.bg)end;local bl=2+3*O+1;for bs=e,g do
c.set(bl-1,bs,c.mono and"|"or"│",b.dim,b.bg)end;local bp,bq,br,bo=I()local bm=e
c.set(bl+1,bm,"Stages",b.dim,b.bg)
bm=t(ad.stageLines(br,bo,l),bl+1,bm+1,d-bl-1,g)bm=bm+1;local bk=ad.summary(bp,l,bq)if bo.fall then
bk[#bk+1]={"Drop Upgrade: falls first, then goes off.","dim"}end
if bo.unknown>0 then bk[#bk+1]={bo.unknown..
" slot(s) add nothing","dim"}end;bk[#bk+1]={"","fg"}
bk[#bk+1]={"M map, S shelter, ^Q back to the full report.","dim"}t(bk,bl+1,bm,d-bl-1,g-1)
local bn=j[h]and aa.byKey[j[h]]if bn then
c.set(2,g,ab(string.format("Slot %d: %s, %s %s%s",h,bn.name,Z.STAGE_NAME[bn.stage],bn.m and"x"or"+",ag(bn.v)),
bl-3),b.dim,b.bg)end
C({"Enter Pick","Del Clear","B Best","G Save","L Load","K Scan","M Map","S Shelter"})end
local function T(bk)local bl={{"(empty slot)","dim",false}}
for bn,bm in
ipairs(Z.INGREDIENTS)do
bl[#bl+1]={string.format("%-30s %-11s %s%s",bm.name,Z.STAGE_NAME[bm.stage],bm.m and"x"or"+",ag(bm.v)),
bm.m and"title"or"fg",bm.key}end
bl[#bl+1]={string.format("%-30s %-11s %s",Z.DROP_UPGRADE.name,"(any)","falls first"),"dim",Z.DROP_UPGRADE.key}return D("ingredient for slot "..h,bl,bk)end;local function U()return s and next(j)~=nil end
local function P()return not U()or
K("The design on the screen is not saved. Replace it?")end
local function a_()if not P()then return end;x=x or require("warhead.best")
local bl={}for br,bq in ipairs(x.ORDER)do
bl[#bl+1]={x.GOALS[bq].name,"fg",bq}end
bl[#bl+1]={"Anti Mass (beams)","fg","euph"}local bm=D("best design: which kind of blast?",bl)
if not bm then return end;local bn={}local bo=aq()
if bo and
K("Design from the materials in a chest on the transposer?")then local bt=bo.sides()local bq={}for bw,bv in ipairs(bt)do
bq[#bq+1]={
bv.name.." ("..bv.size.." slots)","fg",bv.side}end
local br=D("which chest?",bq)if br==nil then return end;local bu=ar(bo,br)or{}local bs
bn.stock,bs=X.stockFromContents(bu)if bs==0 then
k("That chest holds no custom nuke ingredients.","warn")return end end;if bm=="nuke"or bm=="hydro"then
bn.salt=K("Fill the spare slots with Salted material (longer fallout)?")end;local bk,bp;if bm=="euph"then
bk,bp=x.designEuph(l,bn)else bk,bp=x.design(bm,l,bn)end
if not bk then k(
"No design: "..tostring(bp),"warn")return end;j={}for bq,br in ipairs(bk.slots)do j[bq]=br.key end;n,s=nil,false;h=1
k(string.format("Best %s: %d slots.",bk.goal.name:lower(),
#bk.slots),"hi")end
local function ba()local bk=J("Save design","Save design as:",n or"")bk=bk and
X.cleanName(bk)if not bk or bk==""then return end;M()if

i.designs[bk]and bk~=n and not
K("There is a design called "..bk.." already. Write over it?")then return end;local bm={}for bo=1,Z.CUSTOM_SLOTS do
bm[bo]=j[bo]end
local bl,bn=F(function(bo)if not bo.designs[bk]then
bo.order[#bo.order+1]=bk end;bo.designs[bk]=bm end)n=bk;if bl then s=false end
k(bl and("Saved \""..bk.."\".")or(
"NOT saved: "..tostring(bn)),
bl and"hi"or"warn")end
local function bb()M()if#i.order==0 then
k("No saved designs yet (G saves one).","warn")return end;if not P()then return end;local bl={}
for bn,bm in
ipairs(i.order)do local bp=X.outcome(q[1],l,i.designs[bm])
local bo=aa.effects(bp,l)
bl[#bl+1]={string.format("%s %s %s",ab(bm,24),ad.ENGINE[bo.kind]or bo.kind,
bo.radius and("r"..bo.radius)or""),"fg",bm}end;local bk=D("load design",bl)if not bk then return end;j={}for bm=1,Z.CUSTOM_SLOTS do
j[bm]=i.designs[bk][bm]end;n,s=bk,false
k("Loaded \""..bk.."\".")end
local function V()local bm,bn=aq()
if not bm then k(aC..bn..".","warn")return end;local bl={}
for bp,bo in ipairs(bm.sides())do local bq=ar(bm,bo.side)local br=bq and
X.identify(bo.size,bq)if br then
bl[#bl+1]={entry=br,contents=bq,side=bo}end end;if#bl==0 then k("No HBM bomb next to the transposer.","warn")
return end;local bk=bl[1]
if#bl>1 then local bo={}for br,bq in ipairs(bl)do
bo[#bo+1]={
bq.side.name..": "..bq.entry.name,"fg",br}end;local bp=D("which bomb?",bo)if
not bp then return end;bk=bl[bp]end
if bk.entry.kind==ae then if not P()then return end;s=false;local bo
j,bo=X.slotsFromContents(bk.contents)n="scanned "..bk.side.name;f=ai
k(
#bo>0 and string.format("Read it. %d slot(s) hold things that add nothing.",
#bo)or"Read the custom nuke on the "..bk.side.name.." side.",
#bo>0 and"warn"or"hi")else local br=aa.bombOutcome(bk.entry.ref,l,bk.contents)
local bs=ad.lines(br,l)
local function bo()
B("scan - "..bk.side.name.." side")c.fill(1,e,d,g-e+1," ",b.fg,b.bg)t(bs,3,e,d-4,g)
k("As loaded. Any key to go back.")C({})end;bo()local bp,bq;repeat bp,bq=ak(bo)until bp or bq;r=nil end end
local function W(bk)local bl={}
if bk.kind=="mk5"then
bl[#bl+1]={r=bk.radius,ch="\226\150\136",mono="#",c="r1",label="destroyed"}
bl[#bl+1]={r=bk.lethal,ch="\226\150\147",mono="%",c="r2",label="one tick kills"}bl[#bl+1]={r=bk.blast,ch=aE,mono="+",c="r3",label=aF}if
bk.fallout and bk.fallout>bk.blast then
bl[#bl+1]={r=bk.fallout,ch="\226\150\145",mono=".",c="r4",label="fallout"}end elseif bk.radius then
bl[#bl+1]={r=bk.radius,ch="\226\150\136",mono="#",c="r1",label=
bk.rinse and"rinsed"or"destroyed"}
if bk.blast then
bl[#bl+1]={r=bk.lethal,ch="\226\150\147",mono="%",c="r2",label="one tick kills"}bl[#bl+1]={r=bk.blast,ch=aE,mono="+",c="r3",label=aF}end elseif bk.blast then bl[#bl+1]={r=bk.blast,ch=aE,mono="+",c="r3",label=aF}end;return bl end
local function bc(bk,bl)
for bn,bm in ipairs(W(bk))do if bl<=bm.r then return bm.label,bm.c end end;return"untouched","fg"end
local function bd()local bu,bs=I()B("map - ".. (bu.name or""))c.fill(1,e,d,
g-e+1," ",b.fg,b.bg)local bp=W(bs)local bn=d-34
local bt=g-e+1;local bm=1;for bw,bv in ipairs(bp)do if bv.r>bm then bm=bv.r end end;for bw,bv in
ipairs(i.places)do
local bx=math.sqrt(bv.dx*bv.dx+bv.dz*bv.dz)if bx>bm then bm=bx end end;bm=bm*
1.05
local bq,br=math.floor(bn/2)+1,e+math.floor(bt/2)local bo=math.max(bm/ (bn/2),bm/bt)
for bv=e,g do local by,bx,bw=1,false,{}
local function bz()if
#bw>0 then
c.set(by,bv,table.concat(bw),bx and b[bx]or b.fg,b.bg)end end
for bA=1,bn do local bC=(bA-bq)*bo;local bD=(bv-br)*bo*2
local bF=math.sqrt(bC*bC+bD*bD)local bE,bB=" ",nil
for bH,bG in ipairs(bp)do if bF<=bG.r then
bE=c.mono and bG.mono or bG.ch;bB=bG.c;break end end;if bB~=bx then bz()by,bx,bw=bA,bB,{}end;bw[#bw+1]=bE end;bz()end;c.set(bq,br,"X",b.bg,b.fg)
for bw,bv in ipairs(i.places)do local bx=bq+
math.floor(bv.dx/bo+0.5)local by=br+
math.floor(bv.dz/ (bo*2)+0.5)if bx>=1 and bx<=bn and by>=e and
by<=g then
c.set(bx,by,tostring(bw%10),b.bg,b.title)end end;local bl=bn+3;local bk=e
c.set(bl,bk,string.format("1 column = %s blocks",ag(bo)),b.dim,b.bg)bk=bk+1
c.set(bl,bk,"north is up; X is ground zero",b.dim,b.bg)bk=bk+2
for bw,bv in ipairs(bp)do
c.set(bl,bk,c.mono and bv.mono or bv.ch,b[bv.c]or b.fg,b.bg)
c.set(bl+2,bk,ab(string.format("%-15s %d",bv.label,math.floor(bv.r)),d-bl-
2),b.fg,b.bg)bk=bk+1 end;bk=bk+1
if#i.places==0 then
t({{"A adds a place (your base, a farm) by its offset from ground zero.","dim"}},bl,bk,
d-bl,g)else
for bw,bv in ipairs(i.places)do if bk>g then break end
local bx=math.sqrt(bv.dx*bv.dx+bv.dz*bv.dz)local by,bz=bc(bs,bx)
c.set(bl,bk,ab(string.format("%d %s",bw%10,bv.name),d-bl),b.title,b.bg)bk=bk+1
c.set(bl+2,bk,ab(string.format("%s out: %s",ag(bx),by),d-bl-2),
b[bz]or b.fg,b.bg)bk=bk+1 end end;C({"A Add place","X Remove place"})end
local function be()local bk=J("New place","Place name:","")
bk=bk and X.cleanName(bk)if not bk or bk==""then return end;local bl={}
for bo,bp in
ipairs({"Blocks east of ground zero (west is negative):","Blocks south of ground zero (north is negative):"})do local af=J("New place",bp,"0")if not af then return end;local bq=tonumber(af)if not
bq or math.abs(bq)>X.MOST then
k("Not added: \""..af.."\" is no distance.","warn")return end
bl[bo]=math.floor(bq)end
local bm,bn=F(function(bo)
bo.places[#bo.places+1]={name=bk,dx=bl[1],dz=bl[2]}end)
k(bm and("Added "..bk..".")or
("Added, but NOT saved: "..tostring(bn)),bm and"hi"or"warn")end
local function bf()if#i.places==0 then return end;local bk={}for bp,bq in ipairs(i.places)do
bk[#bk+1]={bq.name,"fg",bp}end;local bm=D("remove which place?",bk)if not
bm then return end;local bl=i.places[bm]
local bn,bo=F(function(bp)
for br,bq in ipairs(bp.places)do if bq.name==bl.name and
bq.dx==bl.dx and bq.dz==bl.dz then
table.remove(bp.places,br)return end end end)
k(bn and"Removed."or
("Removed, but NOT saved: "..tostring(bo)),bn and"hi"or"warn")end
local function bg()local bn,bl=I()local bm=Z.MATERIALS[y]
B("shelter - ".. (bn.name or""))c.fill(1,e,d,g-e+1," ",b.fg,b.bg)local bk=e
c.set(3,bk,string.format("Distance  %-6d  (Up/Down 1, PgUp/PgDn 10)",o),b.fg,b.bg)bk=bk+1
c.set(3,bk,string.format("Material  %-26s  (Left/Right)",bm.name),b.fg,b.bg)bk=bk+1
c.set(3,bk,string.format("Thickness %-6d  (+ / -)",z),b.fg,b.bg)bk=bk+2;local bo=aa.shelter(bn,bl,bm,o,z)
bk=t(ad.shelterLines(bo,bm,bl),3,bk,d-6,g)
if bl.kind=="mk5"then bk=bk+1
c.set(3,bk,"Blocks of "..bm.name.." that stop it, by distance:",b.dim,b.bg)bk=bk+1;local bp={}
for br,bq in ipairs({0.05,0.1,0.25,0.5,0.75,0.9})do local bs=math.max(1,math.floor(
bl.radius*bq))
local bt,bu=aa.wallStop(bl.radius,bm.nuke,bs)
bp[#bp+1]=string.format("%d: %s",bs,bu and"never"or tostring(bt))end
t({{table.concat(bp,"   "),"fg"}},3,bk,d-6,g)bk=bk+2
t({{"A straight-on ray is the blast's shortest path through a wall; every slanted ray "..

"loses more. Radiation counts each block's own resistance, so obsidian shields it far ".."better than it stops the blast.","dim"}},3,bk,
d-6,g)end
C({"\226\134\145\226\134\147 Distance","\226\134\144\226\134\146 Material","+/- Thickness"})end;local u=1;local w={}for bk in pairs(Z.CONFIG)do w[#w+1]=bk end
table.sort(w)
local function bh()B(as)c.fill(1,e,d,g-e+1," ",b.fg,b.bg)
c.set(3,e,"Your server's hbm.cfg values (sections 03_nukes and 06_explosions).",b.dim,b.bg)local bk=g-e-1;local bl=math.max(1,u-bk+1)
for bm=0,bk-1 do local bn=w[bl+bm]
if bn then local bo=(
bl+bm==u)local bp=i.cfg[bn]~=nil
local bq=string.format("%-24s %-8s %s",bn,tostring(l[bn]),
bp and
("(default "..tostring(Z.CONFIG[bn])..")")or"")
c.set(3,e+2+bm,ab(bq,d-6),bo and b.selfg or(bp and b.hi or b.fg),
bo and b.selbg or b.bg)end end;C({"Enter Change","R Reset"})end
local function bi()local bk=w[u]local bl
if Z.CONFIG_BOOL[bk]then bl=not l[bk]else
local af=J("Config",bk..":",tostring(l[bk]))if not af then return end;bl=X.whole(af,0)if not bl then
k(bk..
" needs a number, whole and at most "..X.MOST..".","warn")return end end;if bl==Z.CONFIG[bk]then bl=nil end
local bm,bn=F(function(bo)bo.cfg[bk]=bl end)
k(bm and"Saved."or("NOT saved: "..tostring(bn)),
bm and"hi"or"warn")end;local function bj()
local bk,bl=F(function(bm)bm.cfg[w[u]]=nil end)
k(bk and"Reset."or("Reset, but NOT saved: "..tostring(bl)),
bk and"hi"or"warn")end
v=function()
if
f=="list"then aX()elseif f==ai then aZ()elseif f=="map"then bd()elseif f==al then bg()elseif f==as then bh()end end;local function aT(bk)if bk==nil then return end;j[h]=bk or nil;s=true
h=math.min(Z.CUSTOM_SLOTS,h+1)end;v()local Q=false
while true do
local bl,bk,bm=ak()
if bm=="tos_focus"then v()elseif bl or bk then r=nil;local bn=ay(bl)local bo=Q;Q=false
if ao(bl,bk)then
if f~="list"then f=(
f=="map"or f==al)and A or"list"elseif U()and
not bo then Q=true
k("Your design is not saved: Enter opens it, G saves. "..ap().." again leaves.","warn")m=1 else break end elseif f=="list"then
if bk==_.UP then m=math.max(1,m-1)elseif bk==_.DOWN then
m=math.min(#q,m+1)elseif bk==_.PGUP then m=math.max(1,m-10)elseif bk==_.PGDN then
m=math.min(#q,m+10)elseif bk==_.ENTER and q[m].kind==ae then f=ai elseif bn=="m"then A="list"f="map"elseif bn=="s"then
A="list"f=al elseif bn=="c"then f=as elseif bn=="k"then V()end elseif f==ai then
if bk==_.LEFT then h=math.max(1,h-1)elseif bk==_.RIGHT then
h=math.min(Z.CUSTOM_SLOTS,h+1)elseif bk==_.UP then if h>3 then h=h-3 end elseif bk==_.DOWN then
if h<=Z.CUSTOM_SLOTS-3 then h=h+3 end elseif bk==_.DEL or bk==_.BACK then s=s or j[h]~=nil;j[h]=nil elseif bk==_.ENTER then
aT(T())elseif bn=="b"then a_()elseif bn=="g"then ba()elseif bn=="l"then bb()elseif bn=="k"then V()elseif bn=="m"then A=ai;f="map"elseif bn=="s"then A=ai;f=al elseif
af(bl)and bl<128 then aT(T(af(bl)))end elseif f=="map"then if bn=="a"then be()elseif bn=="x"then bf()end elseif f==al then
if bk==_.UP then o=o+1 elseif
bk==_.DOWN then o=math.max(1,o-1)elseif bk==_.PGUP then o=o+10 elseif bk==_.PGDN then
o=math.max(1,o-10)elseif bk==_.LEFT then y=(y-2)%#Z.MATERIALS+1 elseif bk==_.RIGHT then y=y%
#Z.MATERIALS+1 elseif bn=="+"or bn=="="then z=math.min(64,z+1)elseif bn==
"-"then z=math.max(1,z-1)end elseif f==as then
if bk==_.UP then u=math.max(1,u-1)elseif bk==_.DOWN then u=math.min(#w,u+1)elseif bk==
_.ENTER then bi()elseif bn=="r"then bj()end end;c.show(v)if r and ac(r)>d-2 then aV(r,L)v()end end end;c.fill(1,1,d,p," ",b.fg,b.bg)end;local function aS(a,b)a=a or{}b=b or print;if a[1]and aP(a,b)then return end
if a[1]then aA(b)return end;aR(b)end;return
{commands={warhead=aS},text=X}