
local z,G,D,I,E,J,K,L,M,N="button","choice","header","kernel.profile","kernel.theme","shell.keys","shell.panels.widgets","string","theme_reset","theme_save"local y=require("shell.panels.ui")
local F=require("shell.panels.tabs")local x={}
function x.buildPages(a)a=a or{}local b={}
local g={{kind=D,label="Appearance"},{kind=G,id="theme",label="Theme preset",values=a.themeNames or{},value=a.themeCurrent},{kind="info",text="Left/Right previews the theme live."},{kind=z,id=N,label="Save as my theme"},{kind=z,id=M,label="Forget my saved theme"}}b[#b+1]={id="appearance",label="Appearance",rows=g}
local d={{kind=D,label="Status Bar"},{kind="info",text="Widgets on the bottom bar. Changes save immediately."}}for k,j in ipairs(a.widgetsAvailable or{})do
d[#d+1]={kind="toggle",id="widget:"..j,label=j,value=
(a.widgetsEnabled or{})[j]or false}end;if
(a.userTier or 0)>=2 then
d[#d+1]={kind=z,id="widgets_all",label="Use mine for everybody who has not picked"}end
b[#b+1]={id="statusbar",label="Status Bar",rows=d}local h={desktop="tiles",shell="files"}
local i=h[a.landing]or a.landing or"tiles"
local e={{kind=D,label="Home"},{kind=G,id="landing",label="After login, show",values={"tiles","files"},value=i}}
if a.canProfile==false then
e[#e+1]={kind="info",text="No home directory — this session can't save a profile."}else
e[#e+1]={kind="info",text="Saved to your profile immediately."}end;b[#b+1]={id="desktop",label="Home",rows=e}
local f={{kind=D,label="Language"},{kind=G,id="uilang",label="UI language",values=
a.langCodes or{"en"},value=a.language or"en"},{kind="info",text="Applies now; saved to your profile. Catalogs live in /usr/lang."}}if a.langName and a.langName~=""then
table.insert(f,3,{kind="info",id="langname",text="Current: "..a.langName})end
b[#b+1]={id="language",label="Language",rows=f}local c={{kind=D,label="System"}}
if
(a.userTier or 0)>=2 then
c[#c+1]={kind=z,id="run:bootsettings",label="Boot Settings"}c[#c+1]={kind=z,id="run:users",label="User Accounts"}end
c[#c+1]={kind=z,id="run:doctor",label="Health Check (doctor)"}c[#c+1]={kind=z,id="run:about",label="About TOS"}
b[#b+1]={id="system",label="System",rows=c}return b end
local function A(a)
if a.U and a.st and a.U.getSession then
local c,b=pcall(a.U.getSession,a.st)if c and b then return b end end;if a.U and a.U.currentSession then local b,c=pcall(a.U.currentSession)
if b then return c end end;return nil end;function x.defaultLanding(a)
return(a=="root")and"shell"or"desktop"end
local function O(a)
local b={userTier=a.userTier or 0}local j,g=pcall(require,E)
if j and g then local p,q=pcall(g.list)
b.themeNames=p and q or{}local r,o=pcall(g.current)b.themeCurrent=
(r and type(o)=="table"and o.preset)or nil end
local k={"memory","disk","clock","user","uptime","battery"}local h,c={},{}for p,o in ipairs(k)do h[o]=true;c[#c+1]=o end
local l,e=pcall(require,K)
if l and e then local r,o=pcall(e.makeWidgetDefs,a)if r and type(o)=="table"then
pcall(e.loadCustomWidgets,a,o)
for t in pairs(o)do if not h[t]then h[t]=true;c[#c+1]=t end end end;local p={}
local s,q=pcall(e.getWidgetList,a)
if s and type(q)=="table"then for u,t in ipairs(q)do p[t]=true end end;b.widgetsEnabled=p end;b.widgetsAvailable=c;local m,f=pcall(require,"kernel.i18n")
if m and f then
local o={}local p,c=pcall(f.available)if p and type(c)=="table"then for v,u in ipairs(c)do
o[#o+1]=u.code end end
if#o==0 then o={"en"}end;b.langCodes=o;local q,r=pcall(f.language)b.language=q and r or"en"
local s,t=pcall(f.languageName)b.langName=s and t or nil end;local d=A(a)
b.canProfile=not not
(d and d.home and d.home~=""and d.home~="/")local n,i=pcall(require,I)if n and i and i.load then local p,o=pcall(i.load,d)
if p and
type(o)=="table"and o.landing then b.landing=o.landing end end;b.landing=b.landing or
x.defaultLanding(a.who)return b end
function x.refresh(b,a)a.pages=x.buildPages(O(b))
a.page=math.max(1,math.min(a.page or 1,#a.pages))local c=a.pages[a.page].rows
a.sel=y.firstSelectable(c)or 1 end
function x.open(a)local c=F.find(a,"settings")local b;if c then b=a.tabs[c]a.activeTab=c else
b=F.create(a,"settings","Settings",{page=1,sel=1})end;x.refresh(a,b)return b end;local function P(a)
for b,c in ipairs(a.tabs)do if c.type=="shell"then return b end end;return 1 end
local function Q(a,b,c)local e=A(a)
local g,d=pcall(require,I)if not(g and d and d.load and d.save)then
b.msg={"Profile module unavailable",a.T.error}return end;local f=d.load(e)
f.landing=c;local h,i=d.save(f,e)
b.msg=
h and{"Landing saved: "..c,a.T.highlight}or{"Save failed: "..tostring(i),a.T.error}end
local function R(a,b,c)local g,d=pcall(require,"kernel.i18n")
if not
(g and d and d.setLanguage)then b.msg={"i18n unavailable",a.T.error}return end;local h,i=d.setLanguage(c)if not h then
b.msg={"Cannot set '"..
tostring(c).."': "..tostring(i),a.T.error}return end;for l,k in
ipairs(b.pages[b.page].rows)do
if k.id=="langname"then k.text="Current: "..d.languageName()end end;local f=A(a)
local j,e=pcall(require,I)
if j and e and e.load and e.save then local k=e.load(f)
k.lang=d.language()local l,m=e.save(k,f)a.langTried=not l
b.msg=
l and{"Language: "..
d.language().." (saved)",a.T.highlight}or
{"Language set (profile save failed: "..tostring(m)..")",a.T.warning}else
b.msg={"Language: "..d.language().." (this session)",a.T.highlight}a.langTried=true end end
local function S(b,a)local d=a.pages[a.page]local c={}for f,e in ipairs(d.rows)do local g=type(e.id)==L and
e.id:match("^widget:(.+)$")
if g and e.value then c[#c+1]=g end end
a.msg=require(K).setWidgetList(b,c)end
local function T(a,b,c)local g,e=pcall(require,E)if not(g and e and e.apply)then
b.msg={"Theme module unavailable",a.T.error}return end;local h,d,f=pcall(e.apply,c)if not
h then d,f=false,d end
if d then a.T=a.D.getTheme()
b.msg={"Previewing: "..c..
"  (use Save to keep it)",a.T.highlight}else b.msg={"Themes: "..tostring(f),a.T.error}end;return d end
local function B(b,c,a,e,d)if not a then return 0 end;if a.kind=="toggle"then a.value=not a.value
if
type(a.id)==L and a.id:match("^widget:")then S(b,c)end;return 3 end
if a.kind==G then
local g,f=a.value,y.cycle(a.values,a.value,e)if f==g then return 0 end;a.value=f
if a.id=="theme"then
if not T(b,c,f)then a.value=g end elseif a.id=="landing"then Q(b,c,f)elseif a.id=="uilang"then R(b,c,f)end;return 3 end
if a.kind==z then
local f=type(a.id)==L and a.id:match("^run:(.+)$")
if f then b.activeTab=P(b)if d and d.exec then d.exec(f)end;return 3 end
if a.id==N then local h,g=pcall(require,E)
if h and g and g.saveForUser then
local k,i,j=pcall(g.saveForUser,A(b))if not k then i,j=false,i end
c.msg=i and
{"Theme saved for ".. (b.who or"?"),b.T.highlight}or
{"Save failed: "..tostring(j),b.T.error}end;return 3 end
if a.id=="widgets_all"then c.msg=require(K).setForAll(b)return 3 end
if a.id==M then local h,g=pcall(require,E)
if h and g and g.clearForUser then
local k,i,j=pcall(g.clearForUser,A(b))if not k then i,j=false,i end
c.msg=
i and{"Saved theme forgotten",b.T.highlight}or{"Reset failed: "..tostring(j),b.T.error}end;return 3 end end;return 0 end
function x.unsaved(a)local c,b=pcall(require,E)if
c and b.current and b.current().tried then return"theme not saved"end;return
a.langTried and"language not saved"or nil end
local function H(a)local c,b={},2;for d,e in ipairs(a)do local f=" "..e.label.." "
c[d]={s=b,e=b+#f-1,cell=f}b=b+#f+1 end;return c end
function x.draw(b,a)local d,c,e,f=b.D,b.T,b.W,b.H;if not a.pages then x.refresh(b,a)end
local h=a.pages;local j=h[a.page]d.fill(1,2,e,f-1," ",c.fg,c.bg)
y.drawRail(d,c,2,e,{{label="§ Settings"}},{labelFg=
c.title or c.fg})
for l,k in ipairs(H(h))do if k.s<=e then
if l==a.page then
d.set(k.s,3,k.cell,c.sel_fg or c.bg,c.sel_bg or c.highlight)else d.set(k.s,3,k.cell,c.dim or c.fg,c.bg)end end end;local i=5;local g=f-i-1;a.scroll=a.scroll or 0;if a.sel-a.scroll>g then
a.scroll=a.sel-g end;if a.sel-a.scroll<1 then
a.scroll=math.max(0,a.sel-1)end
for k=1,g do local l=a.scroll+k;local m=j.rows[l]
if not m then break end;y.drawSettingRow(d,c,i+k-1,2,e-2,m,l==a.sel)end;if a.msg then d.fill(1,f-1,e,1," ",c.fg,c.bg)
d.set(2,f-1,tostring(a.msg[1]):sub(1,
e-2),a.msg[2]or c.dim,c.bg)end
y.statusRow(b,{x.unsaved(b)or
"saved"},{"Enter Apply","Left/Right Change","Tab Page","F9 Menus","Arrows Move",
require(J).quitHint(b.who).." Close"})end
local function C(c,a,b)a.page=a.page+b;if a.page>#a.pages then a.page=1 end;if a.page<1 then a.page=
#a.pages end;a.scroll=0;a.msg=nil;a.sel=
y.firstSelectable(a.pages[a.page].rows)or 1 end;x.bar={"Page","Theme"}
function x.menus(b,a)
if not a.pages then x.refresh(b,a)end;local c={}for h,i in ipairs(a.pages)do
c[h]={label=i.label,off=h==a.page and"it is the page you see"or nil,run=function()C(b,a,
h-a.page)return 3 end}end
c[#c+1]={sep=true}
c[#c+1]={label="Close",key=require(J).quitHint(b.who),press="quit"}local g,e=a.pages[1].rows,{}
for i,h in ipairs(g)do if h.id then e[h.id]=h end end;local function d(h,i)return
function()C(b,a,1-a.page)return B(b,a,e[h],i or 1)end end
local f=

b.D.isMonochrome and b.D.isMonochrome()and"this screen has one colour"or nil
return
{{label="Page",items=c},{label="Theme",items={{label="Next",run=d("theme",1),off=f},{label="Previous",run=d("theme",-1),off=f},{sep=true},{label="Save as My Theme",run=d(N),cmd=
"theme set "..tostring(e.theme.value),off=
x.unsaved(b)~="theme not saved"and"the theme is as it was saved"or nil},{label="Forget My Theme",run=d(M),cmd="theme clear"},{sep=true},{label="List",action="run:theme list"}}}}end
function x.handleKey(c,a,e,b,d)if not a.pages then x.refresh(c,a)end
local f=a.pages[a.page].rows;local g=f[a.sel]
if require(J).isQuit(e,b,true,c.who)then F.close(c)return 3 elseif b==
15 or b==209 then C(c,a,1)return 3 elseif b==201 then C(c,a,-1)return 3 elseif b==200 then
a.sel=y.nextSelectable(f,a.sel,-1)return 3 elseif b==208 then a.sel=y.nextSelectable(f,a.sel,1)return 3 elseif b==203 then
return B(c,a,g,-1,d)elseif b==205 then return B(c,a,g,1,d)elseif b==28 then return B(c,a,g,1,d)end;return 0 end
function x.handleClick(c,a,b,d)if not a.pages then x.refresh(c,a)end
if b.y==3 then
for j,k in
ipairs(H(a.pages))do if b.x>=k.s and b.x<=k.e then
if j~=a.page then a.page=j;a.scroll=0;a.msg=nil;a.sel=
y.firstSelectable(a.pages[j].rows)or 1 end;return 3 end end;return 0 end;local f=5;local g=(a.scroll or 0)+ (b.y-f+1)
local h=a.pages[a.page].rows;local e=h[g]
if b.y>=f and e and y.rowSelectable(e)then a.sel=g;if b.button==1 then
return 3 end;return B(c,a,e,1,d)end;return 0 end
function x.handleScroll(b,a,c)if not a.pages then x.refresh(b,a)end
local e=a.pages[a.page].rows;local f=(c.dir or 0)>0 and-1 or 1
local d=y.nextSelectable(e,a.sel,f)if d==a.sel then return 0 end;a.sel=d;return 3 end;return x