
local function B(a,b,c)if c and a and a>=32 and a<127 then return false end
local e,d=pcall(require,"shell.keys")if e and d and d.is then return d.is("quit",a,b)end;return
a==17 or b==1 end
local function u()local c,b=pcall(require,"shell.keys")local a=c and b and b.label and
b.label("quit")or""
a=a:gsub(" / .*","")return a~=""and a or"^Q"end;local F=require("computer")local w=require("shell.panels.ui")
local y=require("shell.panels.tabs")local s=require("mail")local r={}local t=4
local function z(a)return math.max(1,(a-1)-t)end
function r.label(a)if(a or 0)>0 then return"Mail("..a..")"end;return"Mail"end
local function G(a,b)return s.inboxBox(a.who or"user")end
function r.refresh(b,a)s.tick()
if not(a._box and a._box.changed)or
a._box.changed()then a._box=nil;a._box,a._err=G(b,a)end;local c=a._box
local d=(c and c.unread and c:unread())or 0;a.unread=d;if b.tabs[b.activeTab]==a then a.label=r.label(0)else
a.label=r.label(d)end end;local function v(a)local c=a._box
return(c and c.list and c:list())or{}end
function r.open(a)local c=y.find(a,"mail")local b;if c then
b=a.tabs[c]a.activeTab=c else
b=y.create(a,"mail","Mail",{mode="list",sel=1,scroll=0,readScroll=0,live=true,interval=2})end
r.refresh(a,b)return b end
local function C(b,a,c)
local d,e,f=pcall(function()return a._box:delete(c)end)if not(d and e)then
a.note="Not deleted: "..
tostring(f or(not d and e)or"that mail is no longer there")end;r.refresh(b,a)end
local function D(b,a,c)local f=a._box;local d=f and f.get and f:get(c)
if not d then return false end
if f.markRead then pcall(function()f:markRead(c)end)end;local e=b.T;a.openIdx=c
a.bodyLines={{"From:    "..
s.senderName(d).. (
d.from and("  ("..
tostring(d.from):sub(1,12)..")")or""),e.fg},{
"Subject: "..
(d.subject~=""and d.subject or"(no subject)")..s.strayNote(d,b.who),e.title},{
"Sent:    "..s.formatTs(d.ts).." (sender's uptime)",e.dim}}if not d.readable then
a.bodyLines[#a.bodyLines+1]={"[sealed — no shared secret to open this]",e.warning}end
a.bodyLines[#a.bodyLines+1]={"",e.fg}for h,g in ipairs(s.fold(d.body,b.W-1))do
a.bodyLines[#a.bodyLines+1]={g,e.fg}end;a.readScroll=0;a.mode="read"return true end
local function H()
if coroutine.isyieldable and coroutine.isyieldable()then
local a=package.loaded["kernel.process"]if a and a.promptWait then return a.promptWait()end;return
coroutine.yield()end;return F.pullSignal(0.1)end
local function A(a,b,d,e,c)local h,g,i=a.D,a.T,a.W;local f=d or""
while true do h.fill(1,c,i,1," ",g.fg,g.bg)
h.set(1,c,b,g.highlight,g.bg)local m=math.max(1,i-#b-1)
h.set(#b+1,c,s.tail(f,m).."_",g.fg,g.bg)local k,n,j,l=H()
if k=="key_down"then
if l==28 then return f elseif B(j,l,true)then return nil elseif l==14 then f=s.shorter(f)elseif
s.typed(j)and#f< (e or 256)then f=f..s.typed(j)end elseif k=="tos_interrupt"then return nil elseif k=="clipboard"and type(j)=="string"then f=f..
j:gsub("\n","")end end end
local function x(a,b,c,d)local i,e,p,n,j=a.D,a.T,a.W,a.H,a.NM
local k=not c and b.draft or{to=c,subject=d}i.fill(1,2,p,n-1," ",e.fg,e.bg)
i.set(1,2," Compose mail   (Enter = next field/line, "..u()..
" = cancel)",e.title,e.bg)
local g=A(a," To (peer / alias / user@peer / * = all): ",k.to,64,4)if not g or g==""then return end
local l=A(a," Subject: ",k.subject,100,6)if l==nil then return end
i.set(1,8," Body — Enter for a new line, a blank line sends, "..u().." cancels:",e.dim,e.bg)local f,h={},10
while#f<64 and h<=n-1 do local J=A(a,"  ",k[#f+1],200,h)if J==nil then
return end;if J==""then break end;f[#f+1]=J;h=h+1 end
local q,I=s.resolveRecipient(g,j and j.aliases and j.aliases.resolve)
local o,m=s.send({to=q,user=I,fromUser=a.who or"user",subject=l,body=table.concat(f,"\n")})
if o then b.draft=nil
b.note="Queued "..
tostring(o):sub(1,18).. (m and"  (sealed)"or
"  (PLAINTEXT bulletin)")b.noteColor=m and e.highlight or e.warning else
f.to,f.subject=g,l;b.draft=f
b.note="Not sent (C has your text): "..tostring(m)end end
local function E(a,c,b)if w.statusRow then return w.statusRow(a,c,b)end;local d=a.T
w.drawRampBar(a.D,d,a.H,a.W,table.concat(b," \194\183 "),
nil,d.statusbar_fg or d.bar_fg,d.statusbar_bg or d.bar_bg)end;r.bar={"Mail"}
function r.menus(b,a)local c=a.mode=="read"local d=not c and#v(a)==0 and
"there is no mail"or nil
return
{{label="Mail",items={{label="Write",key=
not c and"C"or nil,run=function()x(b,a)a.mode="list"r.refresh(b,a)return 3 end},{sep=true},{label="Read",key="Enter",off=
d or c and"it is open"or nil},{label="Reply",key="r",off=d},{label="Delete",key="D",off=d},{label="Back to the List",press="q",off=
not c and"this is the list"or nil},{sep=true},{label="Look for New Mail",run=function()
r.refresh(b,a)return 3 end},{label="Close",key=u(),press="quit"}}}}end
function r.draw(b,a)local d,c,e,k=b.D,b.T,b.W,b.H;if not a._box then r.refresh(b,a)end;d.fill(1,2,e,
k-1," ",c.fg,c.bg)
w.drawRail(d,c,2,e,{{label="§ Mail — "..
(b.who or"user")}},{labelFg=c.title or c.fg})local f=v(a)local g=a._box
local l=(g and g.unread and g:unread())or 0;local h=s.pending()
local j=s.running()and""or"  [service stopped — receive off]"
d.set(2,3,string.format("%d message(s), %d unread%s%s",#f,l,
h>0 and(", "..h.." sending")or"",j),
j~=""and c.warning or c.dim,c.bg)
local m={l.." unread",#f.. (#f==1 and" mail"or" mails"),
h>0 and h.." sending",j~=""and"service stopped"}if a.note then d.fill(1,3,e,1," ",c.fg,c.bg)
d.set(2,3,tostring(a.note):sub(1,e-
2),a.noteColor or c.error,c.bg)end;local i=z(k)
if
a.mode=="read"then local n=a.bodyLines or{}
for o=0,i-1 do
local p=n[(a.readScroll or 0)+o+1]if p then
d.set(1,t+o,s.fold(p[1],e)[1],p[2]or c.fg,c.bg)end end
E(b,m,{"q Back","r Reply","D Delete","Arrows Scroll",u().." Close"})else
if#f==0 then local n=not g and a._err
d.set(2,t,
n and tostring(n):sub(1,e-2)or"(inbox empty)",n and c.error or c.dim,c.bg)else if a.sel>#f then a.sel=#f end;if a.sel<1 then a.sel=1 end;if a.sel<=a.scroll then a.scroll=
a.sel-1 end;if a.sel>a.scroll+i then
a.scroll=a.sel-i end;if a.scroll<0 then a.scroll=0 end
for n=0,i-1 do
local o=a.scroll+n+1;local p=f[o]
if p then local I=s.inboxRow(p,o,e-1)local q=t+n
if o==a.sel then
d.fill(1,q,e,1," ",c.sel_fg or c.bg,
c.sel_bg or c.highlight)
d.set(1,q,I,c.sel_fg or c.bg,c.sel_bg or c.highlight)else
d.set(1,q,I,p.read and c.dim or c.fg,c.bg)end end end end
E(b,m,{"Enter Read","C Write","r Reply","D Delete",u().." Close"})end;a.label=r.label(0)end
function r.handleKey(b,a,d,c,e)a.note,a.noteColor=nil,nil
if not a._box then r.refresh(b,a)end;local g=z(b.H)if B(d,c,true)then y.close(b)return 3 end
if a.mode=="read"then
local h=math.max(0,
# (a.bodyLines or{})-g)
if c==1 or d==113 then a.mode="list"return 3 elseif c==200 then a.readScroll=math.max(0,
(a.readScroll or 0)-1)return 3 elseif c==208 then a.readScroll=math.min(h,(
a.readScroll or 0)+1)
return 3 elseif c==201 then
a.readScroll=math.max(0,(a.readScroll or 0)-g)return 3 elseif c==209 then
a.readScroll=math.min(h,(a.readScroll or 0)+g)return 3 elseif d==114 or d==82 then local i=a._box;local j=a.openIdx and i and i.get and
i:get(a.openIdx)if j then local k,l=s.replyTo(j)
x(b,a,k,l)a.mode="list"r.refresh(b,a)end;return 3 elseif d==
100 or d==68 then local i=a._box;if a.openIdx and i and i.delete then a.mode="list"
C(b,a,a.openIdx)end;return 3 end;return 0 end;local f=v(a)
if c==200 then a.sel=math.max(1,a.sel-1)return 3 elseif c==208 then a.sel=math.min(math.max(1,
#f),a.sel+1)return 3 elseif c==201 then
a.sel=math.max(1,a.sel-g)return 3 elseif c==209 then
a.sel=math.min(math.max(1,#f),a.sel+g)return 3 elseif c==199 then a.sel=1;return 3 elseif c==207 then a.sel=math.max(1,#f)return 3 elseif c==28 then if#f>0 then
D(b,a,a.sel)end;return 3 elseif d==99 or d==67 then x(b,a)r.refresh(b,a)return 3 elseif d==114 then
local h=f[a.sel]
if h then local i,j=s.replyTo(h)x(b,a,i,j)r.refresh(b,a)end;return 3 elseif d==82 then r.refresh(b,a)return 3 elseif d==100 or d==68 then local h=a._box;if
#f>0 and h and h.delete then C(b,a,a.sel)end;return 3 end;return 0 end
function r.handleClick(c,a,b,d)if a.mode~="list"then return 0 end;local f=v(a)local e=(a.scroll or 0)+ (b.y-t+
1)
if b.y>=t and f[e]then if
e==a.sel and b.button~=1 then D(c,a,e)else a.sel=e end;return 3 end;return 0 end
function r.handleScroll(b,a,c)local d=(c.dir or 0)>0 and-1 or 1
if a.mode==
"read"then
local f=math.max(0,# (a.bodyLines or{})-z(b.H))
local e=math.max(0,math.min(f,(a.readScroll or 0)+d))if e==a.readScroll then return 0 end;a.readScroll=e else local f=v(a)
local e=math.max(1,math.min(math.max(1,
#f),(a.sel or 1)+d))if e==a.sel then return 0 end;a.sel=e end;return 3 end
function r.tick(b,a)r.refresh(b,a)if a.mode=="list"then return 3 end;return 0 end;return r