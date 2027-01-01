local v,w="Intercom","intercom"
local function x(a,b,c)
if c and a and a>=32 and a<127 then return false end;local e,d=pcall(require,"shell.keys")if e and d and d.is then
return d.is("quit",a,b)end;return a==17 or b==1 end
local function q()local c,b=pcall(require,"shell.keys")local a=c and b and b.label and
b.label("quit")or""
a=a:gsub(" / .*","")return a~=""and a or"^Q"end;local r=require("shell.panels.tabs")
local o=require("shell.panels.ui")local n=require(w)local m={}
local function s()return _G._TOS and _G._TOS.fs end;function m.label()return v end
function m.fitLine(a,b)a=tostring(a or"")b=b or 40
local c=utf8.len(a)if not c then a=a:gsub("[\128-\255]","?")c=#a end
if c>b then return
a:sub(1,utf8.offset(a,math.max(1,
b-1)+1)-1).."~"end;return a end
function m.cueRow(a,b)b=b or 40
local d=(a.severity or"info"):sub(1,4):upper()local c=m.fitLine(a.name,14)
local e=string.format(" %-4s %s%s %s",d,c,(" "):rep(14-utf8.len(c)),a.text)return m.fitLine(e,b)end
function m.open(a)local b=r.find(a,w)if b then a.activeTab=b;return a.tabs[b]end
local c={type=w,label=m.label(),sel=1,scroll=0,interval=2,cues={},errors={},log={},status=
nil}m.refresh(c)a.tabs[#a.tabs+1]=c;a.activeTab=#a.tabs
return c end
function m.refresh(a)local b=s()a.cues,a.errors=n.loadCatalog(b)
a.log=n.loadSpool(b)a.cfg=n.loadCfg(b)
a.sel=math.max(1,math.min(a.sel or 1,#a.cues))end;local function t(a)return a.H-5 end
local function p(b,a)local c,d=t(b),a.scroll or 0;a.sel=math.max(1,math.min(
a.sel or 1,#a.cues))a.scroll=math.max(
a.sel-c,math.min(d,a.sel-1))end
function m.draw(b,a)local d,c,g,l=b.D,b.T,b.W,b.H;local e=2;local j=l-1
d.fill(1,e,g,j-e+1," ",c.fg,c.bg)local f=math.max(24,math.floor(g*0.55))
local h=n.findDrive()local k=h and h.isReady and h.isReady()
local y=k and"TAPE READY"or(h and
"NO TAPE"or"NO DRIVE — text only")d.set(2,e,"Announcements",c.title,c.bg)
d.set(math.max(2,f-#y-1),e,y,
k and c.highlight or c.warning,c.bg)d.set(f,e,"| Heard",c.title,c.bg)local i=t(b)local z=1+
(a.scroll or 0)
for E=0,i-1 do local F=a.cues[z+E]
if F then local G=(z+E)==a.sel;local H=G and(
c.sel_fg or c.bg)or c.fg
local I=G and(c.sel_bg or
c.highlight)or c.bg;if G then d.fill(1,e+1+E,f-1,1," ",H,I)end;d.set(1,e+1+E,m.cueRow(F,
f-2),H,I)end end
if#a.cues==0 then
d.set(2,e+1,"No cues catalogued.",c.warning,c.bg)
d.set(2,e+2,"Describe the tape in "..n.CUES_PATH..":",c.dim,c.bg)
d.set(2,e+3,'fuel-low [0001] "Reactor fuel low." [0005] warn',c.dim,c.bg)end
for E,F in ipairs(a.errors)do if e+i-E>=e+1 then
d.set(2,e+i-E+1,m.fitLine(("line %d: %s"):format(F.line,F.why),
f-3),c.error,c.bg)end end;local A=i;local C=math.max(1,#a.log-A+1)
for E=0,A-1 do
local F=a.log[C+E]
if F then local G=F.severity or"info"
local H=

(G=="critical"or G=="alert")and c.error or(G=="warn")and c.warning or c.dim
d.set(f+2,e+1+E,m.fitLine(n.formatLine(F),g-f-2),H,c.bg)end end;d.fill(1,j,g,1," ",c.fg,c.bg)if a.status then
d.set(2,j,m.fitLine(a.status,g-2),
a.statusColor or c.dim,c.bg)end
local D={
k and"tape ready"or h and"no tape"or"no drive",#a.cues..
(#a.cues==1 and" cue"or" cues")}
local B={"Enter Announce","T Test here","R Reload",q().." Close"}
if o.statusRow then o.statusRow(b,D,B)else
o.drawRampBar(d,c,l,g,table.concat(B," \194\183 "),nil,
c.statusbar_fg or c.bar_fg,c.statusbar_bg or c.bar_bg)end end;m.bar={v}
function m.menus(b,a)local c=a.cues[a.sel]
local e=not c and"there are no cues"or nil;local d=n.findDrive()
local f=d and d.isReady and d.isReady()
return
{{label=v,items={{label="Announce",key="Enter",off=e,cmd=c and"intercom play "..c.name},{label="Test Here",key="T",cmd=
c and"intercom test "..c.name,off=
e or not f and"there is no tape to play"or nil},{sep=true},{label="What Was Heard",action="run:intercom log"},{label="Reload the Cues",key="R"},{sep=true},{label="Close",key=q(),press="quit"}}}}end;local function u(a)return a.cues[a.sel]end
function m.handleKey(b,a,c,d)local e=b.T
if x(c,d,true)then
r.close(b)return 3 elseif d==200 then a.sel=(a.sel or 1)-1;p(b,a)return 3 elseif d==208 then a.sel=
(a.sel or 1)+1;p(b,a)return 3 elseif c==114 or c==82 then m.refresh(a)p(b,a)a.status=
"Catalog reloaded ("..#a.cues.." cues)."
a.statusColor=e.highlight;return 3 elseif c==116 or c==84 then local f=u(a)if not f then return 0 end
local g=n.announce({cue=f,localOnly=true})
a.status=g.played and
("Testing '"..f.name.."' — playing here, nobody told.")or
("Test failed: ".. (g.errors[1]or"?"))
a.statusColor=g.played and e.highlight or e.error;return 3 elseif d==28 then local f=u(a)if not f then return 0 end;local g=n.announce({cue=f})
if g.sent then
a.status=
"Announced '"..f.name..
"' ("..f.severity..")"..
(g.played and" + tape"or" — text only")a.statusColor=e.highlight else a.status="Not announced: "..
(g.errors[#g.errors]or"?")a.statusColor=e.error end;m.refresh(a)return 3 end;return 0 end
function m.handleScroll(c,a,b)local e=(b.dir or 0)>0 and-1 or 1
local d=math.max(0,math.min(math.max(0,
#a.cues-1),(a.scroll or 0)+e))if d==a.scroll then return 0 end;a.scroll=d;return 3 end
function m.tick(b,a)
local function c()local e=a.log and a.log[#a.log]return e and e.rxSeq end;local d=c()a.log=n.loadSpool(s())if c()~=d then return 3 end;return 0 end;return m