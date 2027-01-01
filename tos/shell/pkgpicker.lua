local k,i,o,l,p="cancel","install","installed","key_down","string"local m={}
local function j(a,b,c)if
c and a and a>=32 and a<127 then return false end
local e,d=pcall(require,"shell.keys")if e and d and d.is then return d.is("quit",a,b)end;return
a==17 or b==1 end
local function n()local c,a=pcall(require,"shell.keys")local b=c and a and a.label and
a.label("quit")or""return
b~=""and b or"^Q"end
function m.run(a)a=a or{}local D=io and io.read and io.write;local function b(ak)
if D then io.write(
(ak or"").."\n")else print(ak or"")end end;local function v(ak)
if D then io.write(ak or"")end end
local function E(ak)b("ERROR: "..ak)return end;local V,f=pcall(require,"kernel.pkg")if
not V or not f or not f.installByName then
return E("kernel.pkg unavailable — run this on a TOS machine.")end
local W,y=pcall(require,"kernel.users")if not W or not y then
return E("kernel.users unavailable — run this on a TOS machine.")end
local F=select(1,y.currentSession and
y.currentSession()or nil)local X=(y.TIER and y.TIER.ADMIN)or 2
if not F then return
E("no logged-in session. Log in (admin/root), then re-run.")end;if(F.tier or 0)<X then
return E("installing packages requires admin/root.")end
local Y,L=pcall(require,"kernel.fs")local Z,Q=pcall(require,"kernel.serialize")
local function _()if not
(Y and Z and L and Q)then return nil end
local ak=
(f.repoRoots and f.repoRoots())or{"/usr/repo","/var/repo"}
for am,al in ipairs(ak)do local an=al.."/optutil-set.lua"
if L.exists(an)then
local v=L.readFile(an)
if type(v)==p then
local ap,ao=pcall(Q.decode,v:gsub("^%s*%-%-[^\n]*\n",""),{maxBytes=64*1024})if
ap and type(ao)=="table"and type(ao.packages)=="table"then return ao end end end end end;local R=_()local d=
(f.listAllAvailable and f.listAllAvailable({includeRemote=true}))or{}
local S={}
for al,ak in ipairs(d)do ak.reachable=true;S[ak.name]=true end
if R then
for al,ak in pairs(R.packages)do
if not S[al]then
d[#d+1]={name=al,version=ak.version,description=ak.description,category=
(
type(ak.category)==p and ak.category~="")and ak.category or"misc",kind=ak.kind,requires=ak.requires,recommends=ak.recommends,disk=ak.disk,reachable=false}else
for an,am in ipairs(d)do if am.name==al then am.disk=ak.disk end end end end end
if#d==0 then if not a.report then b("No installable packages found.")
b("Insert the Optional Utilities disk (it auto-mounts under /mnt) and re-run.")end;return false,
"no installable packages found"end
local aa={games=1,productivity=2,network=3,storage=4,security=5,drivers=6,control=7,misc=99}local function T(ak)return aa[ak or"misc"]or 50 end
table.sort(d,function(ak,al)
local am,an=T(ak.category),T(al.category)if am~=an then return am<an end;if(ak.category or"")~=
(al.category or"")then return
(ak.category or"")< (al.category or"")end;return
(ak.name or"")< (al.name or"")end)
local ab={games="Games",productivity="Productivity",network="Network",storage="Storage",security="Security",drivers="Drivers",control="Control",hbm="HBM Nuclear Tech",misc="Other"}
local function z(ak)return ab[ak or"misc"]or
((ak or"misc"):gsub("^%l",string.upper))end;local e={}local q=""
local function ac(al,ak)if ak==""then return true end;ak=ak:lower()
local function am(an)return an and
tostring(an):lower():find(ak,1,true)~=nil end;return
am(al.name)or am(al.description)or am(al.category)end
local function G()e={}local ak=nil
for am,al in ipairs(d)do if ac(al,q)then if al.category~=ak then ak=al.category
e[#e+1]={header=z(al.category),cat=al.category}end
e[#e+1]={ai=am,cat=al.category}end end end;G()local c={}local r={}
local function g(ak)return f.info and f.info(ak)~=nil end
local function M(ak)if type(ak)=="table"then return ak.name end;if type(ak)==p then return
(ak:match("^(%S+)"))end end;local A={}for ak,al in ipairs(d)do A[al.name]=ak end;local w={}
for al,ak in ipairs(d)do for al,am in ipairs(
ak.recommends or{})do w[am]=w[am]or{}
w[am][#w[am]+1]=ak.name end end;for al,ak in pairs(w)do table.sort(ak)end
local function N(am,ak,al)ak,al=ak or{},al or{}
local an=d[am]if not an or al[am]then return ak end;al[am]=true
for ap,ao in
ipairs(an.requires or{})do local ar=M(ao)local aq=ar and A[ar]if aq and not g(d[aq].name)then
ak[aq]=true;N(aq,ak,al)end end;return ak end
local function s()r={}for ak in pairs(c)do
for al in pairs(N(ak))do if not c[al]then r[al]=true end end end end
local function ad(ak)local b={}
for am,al in ipairs(ak.requires or{})do local an=M(al)if
an and not A[an]and not g(an)then b[#b+1]=an end end;return b end
local function ae(ak)local al={}local am=f.info and f.info(ak)
if
am and am.kind=="service"then
for ao,an in ipairs(am.files or{})do
local ap=tostring(an):match("^/etc/rc%.d/(.+)%.lua$")if ap then al[#al+1]=ap end end;if#al==0 then al[1]=ak end end;return al end
local function af()local aY,aK=pcall(require,"component")
local aZ,aP=pcall(require,"computer")
if not(aY and aZ and aK and aP)then return nil end
local function aL()local bi=package.loaded["kernel.process"]if bi and bi.nextInput then return
bi.nextInput()end;return aP.pullSignal()end;local aC
do local bj,bi=pcall(require,"kernel.screen")
if
bj and type(bi)=="table"and bi.callerDevices then local bl,bk=pcall(bi.callerDevices)if bl and
type(bk)=="table"then aC=bk.gpu end end end
aC=aC or(aK.list and aK.list("gpu")())if not aC then return nil end;local a_,av=pcall(aK.proxy,aC)if not a_ or not av or not
av.getResolution then return nil end
local al,ap=av.getResolution()
if not al or not ap or al<40 or ap<12 then return nil end;local aQ=8
pcall(function()aQ=av.getDepth()end)local ar=(aQ or 8)<=1
local ak={bg=0x000000,fg=0xC0C0C0,dim=0x555555,title=0x00AAFF,sel_fg=0x000000,sel_bg=0x00AAFF,ok=0x00FF00,warn=0xFFAA00,err=0xFF0000,panel=0x1A1A1A}local ba,aM=pcall(require,"kernel.display")
if
ba and aM and aM.getTheme then local bi=aM.getTheme()
if type(bi)=="table"then ak.bg=bi.bg or ak.bg;ak.fg=
bi.fg or ak.fg;ak.dim=bi.dim or ak.dim
ak.title=bi.title or ak.title;ak.sel_fg=bi.sel_fg or ak.sel_fg
ak.sel_bg=bi.sel_bg or ak.sel_bg;ak.ok=bi.highlight or ak.ok
ak.warn=bi.warning or ak.warn;ak.err=bi.error or ak.err
ak.panel=bi.panel_bg or ak.panel end end
if ar then
ak={bg=0x000000,fg=0xFFFFFF,dim=0xFFFFFF,title=0xFFFFFF,sel_fg=0x000000,sel_bg=0xFFFFFF,ok=0xFFFFFF,warn=0xFFFFFF,err=0xFFFFFF,panel=0x000000}end
local function am(bk,bl,bm,bi,bj)if bi then pcall(av.setForeground,bi)end;if bj then
pcall(av.setBackground,bj)end;pcall(av.set,bk,bl,bm)end
local function aq(bk,bl,bm,bn,bo,bi,bj)if bi then pcall(av.setForeground,bi)end;if bj then
pcall(av.setBackground,bj)end;pcall(av.fill,bk,bl,bm,bn,bo or" ")end;local aD=nil
do local bi,bj=pcall(require,"unicode")if bi then aD=bj end end
local function bb(bi)local bj=0;for bk=1,#bi do local bl=bi:byte(bk)
if bl<0x80 or bl>=0xC0 then bj=bj+1 end end;return bj end
local function bc(bi,bj,bk)local bm,bl={},0;for bn=1,#bi do local bo=bi:byte(bn)
if bo<0x80 or bo>=0xC0 then bl=bl+1;bm[bl]=bn end end;bm[bl+1]=#bi+1
bj=math.max(1,bj or 1)bk=math.min(bl,bk or bl)if bj>bk then return""end;return bi:sub(bm[bj],
bm[bk+1]-1)end
local function ay(bi)return aD and aD.len(bi)or bb(bi)end;local function aR(bi,bj,bk)
return aD and aD.sub(bi,bj,bk)or bc(bi,bj,bk)end
local function an(bi,bj)bi=tostring(bi or"")if
ay(bi)<=bj then return bi end;if bj<=1 then return aR(bi,1,bj)end;return aR(bi,1,bj-1).. (ar and
">"or"…")end;local aw=4;local az=ap;local aA=al>=60;local ax=
aA and math.max(26,math.floor(al*0.42))or al;local aE=ax+2;local aF=al-aE;local aG=aA and
(ap-1)or(ap-2)local as=math.max(1,aG-aw)
local at=0
local function aH()for bi,bj in ipairs(e)do if bj.ai then return bi end end;return 1 end
local function aI(bi,bj)local bk=bi
while true do local bl=bk+bj;if bl<1 or bl>#e then return bk end;bk=bl;if
e[bk]and e[bk].ai then return bk end end end;local ao=aH()
local function aB()local bi=e[ao]return bi and bi.ai and d[bi.ai]or nil,
bi and bi.ai or nil end
local function bd()local bi=0;for bj in pairs(c)do bi=bi+1 end;for bj in pairs(r)do bi=bi+1 end;return bi end
local function aS()local bi,bj=aB()return bi~=nil and not g(bi.name)and not c[bj]and not
r[bj]end;local function aT()local b={}
for bj,bi in ipairs(e)do if bi.ai then b[#b+1]=bi.ai end end;return b end;local function be(bi)local b={}
for bk,bj in ipairs(e)do if bj.ai and
bj.cat==bi then b[#b+1]=bj.ai end end;return b end
local function bf(bi)
local bj=be(bi)local bk=false;for bm,bl in ipairs(bj)do
if not g(d[bl].name)and not c[bl]then bk=true end end
for bm,bl in ipairs(bj)do if not g(d[bl].name)then c[bl]=
bk and true or nil end end;s()return bk,#bj end;local function bg()local bi=e[ao]return bi and bi.cat end
local function aU()
aq(1,1,al,ap," ",ak.fg,ak.bg)local bm=" TOS Optional Utilities "local br=(ar and"="or"═")
am(1,1,string.rep(br,al),ak.title,ak.bg)
am(math.max(1,math.floor((al-#bm)/2)),1,bm,ak.title,ak.bg)local bj=0;for bu,bt in ipairs(e)do if bt.ai then bj=bj+1 end end;local bi;if q~=""then bi=string.format("%d of %d match '%s'",bj,
#d,q)else
bi=string.format("%d add-ons",#d)end
local bn=string.format("%d selected",bd())local bk=(ar and"-"or"─")local bo,bp=(ar and"|"or"┤"),(ar and"|"or
"├")local bq=bk..
bo.." "..bi.." "..bp
local bl=bo.." "..bn.." "..bp..bk;local bs=al-ay(bq)-ay(bl)
am(1,2,bq..
string.rep(bk,math.max(0,bs))..bl,ak.dim,ak.bg)am(4,2,bi,ak.fg,ak.bg)
am(al-ay(bl)+3,2,bn,ak.fg,ak.bg)
am(2,3,an("[*] installed  [x] selected  [+] needed by one  [ ] available",al-3),ak.dim,ak.bg)end
local function aN()if ao<at+1 then at=ao-1 end;if ao>at+as then at=ao-as end
if at<0 then at=0 end
for bi=0,as-1 do local bl=at+bi+1;local bj=aw+bi;local bk=e[bl]
aq(1,bj,ax,1," ",ak.fg,ak.bg)
if bk and bk.header then local bm=(ar and"-"or"─")
local bn=" "..bk.header.." "
am(1,bj,bm..bm..
bn..string.rep(bm,math.max(0,ax-3-ay(bn))),ak.dim,ak.bg)am(4,bj,bk.header,ak.title,ak.bg)elseif bk and bk.ai then local br=bk.ai
local bn=d[br]local bs=g(bn.name)
local bt=bs and"[*]"or(c[br]and"[x]"or
(r[br]and"[+]"or"[ ]"))local bm=(bl==ao)
local bo=bm and ak.sel_fg or(
(bs or bn.reachable==false)and ak.dim or ak.fg)local bp=bm and ak.sel_bg or ak.bg;if bm then
aq(1,bj,ax,1," ",bo,bp)end
local bu=bm and bo or
(bs and ak.ok or(c[br]and ak.warn or
(r[br]and ak.title or ak.dim)))am(3,bj,bt,bu,bp)local bv=aA and(ax-16)or 17
am(7,bj,an(bn.name or"?",math.max(4,bv)),bo,bp)
local bq=bn.version and tostring(bn.version)or""if bq~=""and ay(bq)<8 then bq="v"..bq end
if aA then am(ax-8,bj,an(bq,8),
bm and bo or ak.dim,bp)else am(25,bj,an(bq,8),bm and bo or
ak.dim,bp)
am(34,bj,an(bn.description or"",math.max(0,
al-35)),bm and bo or ak.dim,bp)end end end
if#e>as then local bi=math.floor(
(at/math.max(1,#e-as))* (as-1)+0.5)for bj=0,as-1 do
am(ax,
aw+bj,(bj==bi)and(ar and"#"or"█")or
(ar and"|"or"│"),ak.dim,ak.bg)end end;if#e==0 then
am(2,aw,an("Nothing matches '"..q.."'.",ax-3),ak.warn,ak.bg)
am(2,aw+1,an("Esc clears the filter, / edits it.",ax-3),ak.dim,ak.bg)end;if aA then for bi=0,
as-1 do
am(ax+1,aw+bi,ar and"|"or"│",ak.dim,ak.bg)end end end
local function aO()if not aA then return end;local bi=aB()for bs=0,as-1 do
aq(aE,aw+bs,aF,1," ",ak.fg,ak.bg)end;if not bi then return end;local bk=aw;local function bl(bt,bu,bs)
if bk>=aw+as then return end
am(aE+ (bs or 0),bk,an(bt or"",aF- (bs or 0)),bu or ak.fg,ak.bg)bk=bk+1 end
local function bj(bt,bs,bu)if bs==
nil or bs==""then return end;if bk>=aw+as then return end
am(aE,bk,an(bt,10),ak.dim,ak.bg)
am(aE+10,bk,an(tostring(bs),aF-10),bu or ak.fg,ak.bg)bk=bk+1 end
local function bo(bu,bt,bs)local bw=aF- (bs or 0)local bv=""
for bx in
tostring(bu or""):gmatch("%S+")do if bv==""then bv=bx elseif ay(bv)+1+ay(bx)<=bw then bv=bv.." "..bx else
bl(bv,bt,bs)bv=bx end end;if bv~=""then bl(bv,bt,bs)end end;bl(bi.name or"?",ak.title)
bl(string.rep(ar and"-"or"─",math.min(aF,40)),ak.dim)
bo(bi.description or"(no description)",ak.fg)bl("",nil)local bq=g(bi.name)local bm=select(2,aB())
local br=
bq and"already installed"or
(c[bm]and"selected to install"or
(r[bm]and"needed by another choice"or"available"))
bj("Status",br,bq and ak.ok or
((c[bm]or r[bm])and ak.warn or ak.dim))bj("Version",bi.version)
bj("Category",z(bi.category))bj("Kind",bi.kind)bj("Author",bi.author)
if bi.remote then
bj("From","repo "..tostring(
bi.repo or"?").."  (downloads on install)")elseif bi.reachable then
bj("From",bi.root or(bi.disk and("disk "..bi.disk)))else
bj("On disk",tostring(bi.disk or"?").."  (not inserted)",ak.warn)
bo("selectable — the installer will ask for it",ak.dim,10)end;local bn={}for bt,bs in ipairs(bi.requires or{})do local bu=M(bs)
if bu then bn[#bn+1]=bu end end
if#bn>0 then
bj("Needs",table.concat(bn,", "))local bs=ad(bi)if#bs>0 then
bo("not on any inserted disk: "..table.concat(bs,", "),ak.err,10)end end;if bi.recommends and#bi.recommends>0 then
bj("Suggests",table.concat(bi.recommends,", "),ak.dim)end;local bp=w[bi.name]if bp and
#bp>0 then
bj("Wanted by",table.concat(bp,", "),ak.dim)end end
local function aV()aq(1,az,al,1,ar and" "or"░",ak.dim,ak.bg)
if
not ar then am(1,az,"▓▒░",ak.dim,ak.bg)if al>6 then
am(al-2,az,"░▒▓",ak.dim,ak.bg)end end end
local function aW()
if not aA then local bk=aB()aq(1,aG,al,1," ",ak.fg,ak.bg)
aq(1,aG+1,al,1," ",ak.fg,ak.bg)
if bk then local bm=bk.description or"(no description)"
am(2,aG,an(bm,al-3),ak.fg,ak.bg)local bl={}if bk.category then bl[#bl+1]=z(bk.category)end;if
g(bk.name)then bl[#bl+1]="already installed"end;if bk.root then
bl[#bl+1]=tostring(bk.root)end
if bk.kind then bl[#bl+1]=tostring(bk.kind)end;if#bl>0 then
am(2,aG+1,an(table.concat(bl,"  ·  "),al-3),ak.dim,ak.bg)end end end;aV()
local bi={n():gsub(" / .*","").." Quit","/ Filter","G Group","A All","N None","R +Suggested"}
if aS()then table.insert(bi,1,"Space/Enter Add")else
table.insert(bi,1,"Enter Install")table.insert(bi,1,"Space")end
local bj=" "..table.concat(bi," · ").." "if ay(bj)>al-9 then bj=table.concat(bi,"·")end;am(5,az,an(bj,
al-9),ak.fg,ak.bg)end;local function au()aU()aN()aO()aW()end;local function aJ(bi)aV()
am(5,az,an(" "..bi.." ",al-9),ak.title,ak.bg)end
local function aX(bi,bj)local bk,bl={},{}for bn in pairs(N(bj))do
bk[#bk+1]=d[bn].name end
for bo,bn in ipairs(bi.recommends or{})do local bp=A[bn]if bp and
not g(bn)and not c[bp]and not r[bp]then
bl[#bl+1]=bn end end;if#bk==0 and#bl==0 then return nil end
local bm=bi.name..
(#bk>0 and(" + "..
table.concat(bk," + "))or"").." selected · Enter installs"if#bl>0 then
bm=bm.." · R adds "..table.concat(bl,", ")end;return bm end
local function bh()local bj=q;local bi=q
while true do G()ao=aH()at=0;aU()aN()aO()
aq(1,az,al,1," ",ak.fg,ak.bg)
am(2,az,an("Filter: "..bi.."_",al-22),ak.title,ak.bg)
local bm="Enter=keep "..n():gsub(" / .*","").."=undo"am(math.max(2,al-#bm),az,bm,ak.dim,ak.bg)
local bn,bo,bk,bl=aL()
if bn==l then
if bl==28 then q=bi;break elseif j(bk,bl,true)then q=bj;break elseif bl==14 then bi=bi:sub(1,-2)q=bi elseif bk and bk>=32 and bk<
127 then bi=bi..string.char(bk)q=bi end end end;G()ao=aH()at=0;au()end;au()
while true do local bk,bl,bi,bj=aL()if bk=="tos_focus"then au()end
if bk==l then local function bm(bn)bn()aN()aO()
aW()end
if bj==200 then
bm(function()ao=aI(ao,-1)end)elseif bj==208 then bm(function()ao=aI(ao,1)end)elseif bj==201 then
bm(function()for bl=1,as do
ao=aI(ao,-1)end end)elseif bj==209 then
bm(function()for bl=1,as do ao=aI(ao,1)end end)elseif bj==199 then bm(function()ao=aH()end)elseif bj==207 then bm(function()
for bl=1,#e do ao=aI(ao,1)end end)elseif bi==32 then
local bo,bn=aB()
if bo and bn and not g(bo.name)then c[bn]=not c[bn]or nil;s()
au()local bp=c[bn]and aX(bo,bn)if bp then aJ(bp)end else au()end elseif bi==103 or bi==71 then local bn=bg()if bn then local bo,bp=bf(bn)au()
aJ(string.format("%s %d in %s",
bo and"Selected"or"Cleared",bp,z(bn)))end elseif bi==47 or bi==63 then
bh()elseif bi==97 or bi==65 then for bl,bn in ipairs(aT())do
if not g(d[bn].name)then c[bn]=true end end;s()au()elseif bi==110 or bi==78 then if q==""then c={}else for bl,bn in
ipairs(aT())do c[bn]=nil end end;s()au()elseif
bi==114 or bi==82 then local bo={}for bp in pairs(c)do
for bl,bq in ipairs(d[bp].recommends or{})do
local br=A[bq]if br and not g(d[br].name)then bo[br]=true end end end;local bn=0;for bp in
pairs(bo)do if not c[bp]then bn=bn+1 end;c[bp]=true end
s()au()
aJ(bn>0 and string.format("Added %d suggested",bn)or
"Your selection suggests nothing more")elseif j(bi,bj)and q~=""then q=""G()ao=aH()at=0;au()elseif
bi==113 or bi==81 or j(bi,bj)then aq(1,1,al,ap," ",ak.fg,ak.bg)return k elseif bj==28 and aS()then local bn,bo=aB()
c[bo]=true;s()au()
aJ(aX(bn,bo)or(bn.name.." selected · Enter installs"))elseif bj==28 and next(c)==nil then
aJ("Nothing selected. Space or Enter adds a package")elseif bj==28 then local bo=0;local bn,bp={},0
return i,
function(bq,br,bs)
local function bt(bv)bp=bv;local bw=ap-1;local bx=math.max(10,al-18)local bz=
(bo>0)and math.min(1,bv/bo)or 0;local by=math.floor(
bx*bz+0.5)
aq(1,bw,al,1," ",ak.fg,ak.bg)
am(2,bw,"["..string.rep(ar and"#"or"█",by)..
string.rep(" ",bx-by).."]",ak.title,ak.bg)
am(bx+5,bw,string.format("%d/%d",bv,bo),ak.dim,ak.bg)end
local function bu()aq(1,1,al,ap," ",ak.fg,ak.bg)
am(2,1,"Installing…",ak.title,ak.bg)
for bw,bv in pairs(bn)do if bv.name then
am(2,bw,an(bv.name,al-20),ak.fg,ak.bg)end;if bv.mark then
am(al-16,bw,bv.mark,bv.color,ak.bg)end end;bt(bp)end
if br=="upgrade"then local bw,bv=pcall(require,"shell.panels.dialogs")
if not(
bw and bv and bv.dialog)then return false end
local bx=bv.dialog({W=al,H=ap,T=ak,D={set=am,fill=aq}},{style=i,title="Upgrade a shared package?",message=bq,buttons={"Upgrade","Leave it"},default=2,escIndex=2})bu()return bx==1 elseif br=="swap"then
local bx,bv=pcall(require,"shell.panels.dialogs")
if bx and bv and bv.dialog then
local bz={W=al,H=ap,T=ak,D={set=am,fill=aq}}
local by=bv.dialog(bz,{style=i,title="Next disk",message=tostring(bq)..
"\n\nSwap the floppy, then choose Continue.".."\nStopping here keeps everything already installed.",buttons={"Continue","Stop (keep)","Undo all"},default=1,escIndex=2})bu()return
(by==3 and"undo")or(by==2 and"abort")or"retry"end;local bw=math.max(2,ap-6)aq(1,bw,al,4," ",ak.fg,ak.bg)am(2,bw,an(tostring(bq),
al-4),ak.warn,ak.bg)
am(2,bw+1,an("Enter = continue   A = stop, keep what's installed   U = undo all",
al-4),ak.fg,ak.bg)
while true do local bA,bl,by,bz=aL()
if bA==l then
local bB=
(bz==28 and"retry")or(
(by==97 or by==65 or bz==1)and"abort")or((by==
117 or by==85)and"undo")or nil;if bB then bu()return bB end end end elseif br=="begin"then bo=bs or 0;bn,bp={},0;aq(1,1,al,ap," ",ak.fg,ak.bg)
am(2,1,"Installing…",ak.title,ak.bg)bt(0)elseif br=="row"then local bv=2+ (bs or 0)if bv<ap-2 then
am(2,bv,an(bq,al-20),ak.fg,ak.bg)bn[bv]={name=bq}end
bt((bs or 1)-1)elseif br=="ok"then local bv=2+ (bs or 0)
if bv<ap-2 then
am(al-16,bv,o,ak.ok,ak.bg)if bn[bv]then bn[bv].mark,bn[bv].color=o,ak.ok end end;bt(bs or 0)elseif br=="fail"then local bv=2+ (bs or 0)
if bv<ap-2 then
local bw=an(tostring(bq),15)am(al-16,bv,bw,ak.err,ak.bg)if bn[bv]then
bn[bv].mark,bn[bv].color=bw,ak.err end end;bt(bs or 0)elseif br=="done"then bt(bo)
am(2,ap,an(tostring(bq).."   Press any key…",
al-4),ak.fg,ak.bg)while true do local bv=aL()if bv==l then break end end
aq(1,1,al,ap," ",ak.fg,ak.bg)end end end end end end
local function ag()
if not D then
b("No GPU for the menu and no interactive input here.")b("Install from the disk with:")
b("  pkg from-floppy        installs the whole disk, with prompts")
b("  pkg install <name>     one package, e.g.  pkg install tetris")return k end
local function ak()b("")b("=== TOS Optional Utilities ===")
b("  [*] already installed   [x] selected   [ ] available")local al=nil
for an,am in ipairs(d)do
if am.category~=al then al=am.category;b("  -- "..
z(am.category).." --")end;local ao
if g(am.name)then ao="[*]"elseif c[an]then ao="[x]"elseif r[an]then ao="[+]"else ao="[ ]"end
b(string.format("   %2d %s %-16s %s",an,ao,am.name or"?",(am.description or""):sub(1,42)))end;b("")
b("  <number> toggle  ·  a all  ·  n none  ·  i install  ·  q quit")end
while true do ak()v("> ")local al=io.read()
if not al then b("")
b("No interactive input here (panels shell). Install from the disk with:")
b("  pkg from-floppy        installs the whole disk, with prompts")
b("  pkg install <name>     one package, e.g.  pkg install tetris")return k end;al=al:gsub("%s+","")
if al=="q"then
b("Cancelled — nothing installed.")return k elseif al=="i"and next(c)==nil then
b("  Nothing selected: enter a package's number first.")elseif al=="i"then return i elseif al=="a"then
for am,an in ipairs(d)do if not g(an.name)then c[am]=true end end;s()elseif al=="n"then c={}s()else local am=tonumber(al)
if am and d[am]then
if g(d[am].name)then
b("  ("..
d[am].name.." is already installed)")else c[am]=not c[am]or nil;s()end else
b("  ? unrecognised — enter a number, or a/n/i/q")end end end end
local function U()local am,ak=pcall(require,"kernel.display")if
am and ak and ak.invalidateColors then pcall(ak.invalidateColors)end
local an,al=pcall(require,"kernel.screen")
if an and al and al.invalidateAll then pcall(al.invalidateAll)end end;local O,h=af()U()if O==nil then O=ag()end;if O~=i then return end;local B={}for ak,al in ipairs(d)do if c[ak]or
r[ak]then B[#B+1]=al end end;if h then h(nil,"begin",
#B)else b("")
b("Installing "..#B.." package(s)...")end;local H,I,x=0,{},{}local J={}local C=0
local function ah(ak)
for am,al in
ipairs(
(
f.listAllAvailable and f.listAllAvailable({includeRemote=true}))or{})do if al.name==ak then return true end end;return false end
local function ai(ak)C=C+1;if h then h(ak.name,"row",C)else
v(string.format("  %-16s ",ak.name))end
local am={session=F,allowUnverified=a.allowUnverified==true,allowUnsigned=a.allowUnsigned==true,force=
a.force==true}
if a.describeUpgrades and(h or D)then
am.upgradeShared=function(ao,ap)
local aq=a.describeUpgrades(ao,ap)if h then return h(aq,"upgrade")end;b("")b(aq)
v("Upgrade? [y/N]: ")return
(io.read()or""):lower():match("^%s*y")~=nil end end;local an,al;if ak.remote then an,al=f.installRemote(ak.name,am)else
an,al=f.installByName(ak.name,am)end
if an then H=H+1;J[#J+1]=ak.name;if h then
h(ak.name,"ok",C)else b(o)end
for ap,ao in ipairs(ae(ak.name))do x[#x+1]=ao end else I[#I+1]={name=ak.name,why=tostring(al)}
if h then
h(tostring(al),"fail",C)else b("FAILED: "..tostring(al))end end end
local function aj()local ak,al=0,{}
for am=#J,1,-1 do local an=J[am]
local ao=f.uninstall and f.uninstall(an,{session=F})if ao then ak=ak+1 else al[#al+1]=an end end;return ak,al end;local t={}for al,ak in ipairs(B)do t[#t+1]=ak end;local P,K=false,nil
while#t>0 do local al={}
for aq,ap in
ipairs(t)do if ah(ap.name)then ai(ap)else al[#al+1]=ap end end;t=al;if#t==0 then break end;local am,an=nil,{}for aq,ap in ipairs(t)do am=am or ap.disk
an[#an+1]=ap.name end
local ao=string.format("Insert disk %s for: %s",tostring(am or"?"),table.concat(an,", "))local ak
if h then ak=h(ao,"swap")else b("")b(ao)
b("  [Enter] continue   [a] stop, keep what's installed   [u] undo everything")v("> ")local ap=io.read()
if ap==nil then ak="abort"else
ap=ap:gsub("%s+",""):lower()ak=(ap=="u"and"undo")or(ap=="a"and"abort")or
"retry"end end
if ak=="undo"then local aq,ap=aj()K=aq;if#ap>0 then
b("Could NOT remove: "..table.concat(ap,", "))end;P=true;break elseif ak=="abort"then P=true;break end end;local u
if K then
u=string.format("Undone: %d package(s) removed, nothing kept.",K)elseif P then
u=string.format("Stopped: %d installed and kept, %d not installed.",H,#t)else
u=string.format("Done: %d installed, %d failed.",H,#I)end;if not K and#x>0 then
u=u.."  Start service(s): "..table.concat(x,", ")end
if h then h(u,"done")U()return{failed=I}else
b("")b(u)
if#x>0 then
b("Service packages installed DISABLED. They register on the next reboot;")b("then enable (and persist) one with:")for al,ak in ipairs(x)do b(
"  service start "..ak)end end end end;return m