local t,z="intercom","string"local p={}p._VERSION="1.0.3"local function r(a)local b,c=pcall(require,a)if
b then return c end end;local A=r("component")
local s=r("computer")local q=r("kernel.net")local u=r("kernel.fs")
local x=r("kernel.serialize")local w=r("kernel.event")local v=r("kernel.log")or{}
for b,a in
ipairs({"info","warn","error"})do if type(v[a])~="function"then v[a]=function()end end end;p.SVC=t;p.CUES_PATH="/etc/intercom.cues"p.CFG_PATH="/etc/intercom.cfg"
p.SPOOL_PATH="/var/intercom/log.dat"p.MAX_TEXT=240;p.MAX_CUES=64;p.MAX_SPOOL=100
p.SEVERITIES={"info","notice","warn","alert","critical"}p.RANK={}for a,b in ipairs(p.SEVERITIES)do p.RANK[b]=a end
p.DEFAULT_CFG={popupLevel="alert",popupCooldown=60,minLevel="info",echoToTape=false}
function p.validSeverity(a)return p.RANK[a or""]~=nil end;function p.rank(a)return p.RANK[a or""]or 0 end;function p.atLeast(a,b)return
p.rank(a)>=p.rank(b)end
function p.clean(a,b)a=tostring(a):sub(1,
4*b):gsub("%c"," ")
local e,d=utf8.len(a)
if d and d>b then a=a:sub(1,d-1)elseif d then a=a:gsub("[\128-\255]","?")end;if#a<=b then return a end;local c=b;while
c>0 and a:byte(c+1)&0xC0 ==0x80 do c=c-1 end;return a:sub(1,c)end
function p.parseCueLine(a)if type(a)~=z then return nil,"not a string"end
local d=a:match("^%s*(.-)%s*$")if d==""or d:sub(1,1)=="#"then return nil end
local g,b,i,e,c,h=d:match('^(%S+)%s+%[(%d+)%]%s*(["\'])(.-)%3%s*%[(%d+)%]%s*(.*)$')
if not g then return nil,"expected:  <name> [start] \"text\" [end] [severity]"end;b,c=tonumber(b),tonumber(c)if c<=b then
return nil,"end position must be after the start position"end;if#e==0 then
return nil,"the announcement text is empty"end
if#e>p.MAX_TEXT then return nil,"text is longer than "..
p.MAX_TEXT.." characters"end
local f=(h:match("^(%S+)")or"info"):lower()
if not p.validSeverity(f)then return nil,
"unknown severity '"..f.."' (use: "..
table.concat(p.SEVERITIES," ")..")"end;return{name=g:lower(),start=b,stop=c,text=e,severity=f}end
function p.formatCueLine(a)
local b=a.text:find('"',1,true)and"'"or'"'return
string.format('%-16s [%04d] %s%s%s [%04d]  %s',a.name,a.start,b,a.text,b,a.stop,a.severity)end
function p.parseCatalog(a)local d,b,e={},{},{}local c=0
for f in
tostring(a or""):gmatch("([^\n]*)\n?")do c=c+1;if c>4096 then break end;local g,h=p.parseCueLine(f)
if g then
if e[g.name]then
b[#b+1]={line=c,why=
"duplicate cue name '"..g.name.."' (the earlier one wins)"}elseif#d>=p.MAX_CUES then
b[#b+1]={line=c,why="more than "..p.MAX_CUES.." cues; ignored"}else e[g.name]=true;d[#d+1]=g end elseif h then b[#b+1]={line=c,why=h}end end;return d,b end
function p.formatCatalog(a)
local b={"# TOS Intercom announcement catalog","#","#   <name>  [start] \"what the recording says\" [end]  <severity>","#","# Positions are tape byte offsets. Severity is one of:",
"#   "..table.concat(p.SEVERITIES,"  "),"# Check a cue with:  intercom test <name>   (plays it, sends nothing)",""}
for e,d in ipairs(a or{})do b[#b+1]=p.formatCueLine(d)end;return table.concat(b,"\n").."\n"end
function p.findCue(b,a)a=tostring(a or""):lower()for e,d in ipairs(b or{})do if
d.name==a then return d end end end
function p.loadCatalog(a)a=a or u;if not
(a and a.exists and a.exists(p.CUES_PATH))then return{},{}end
local b=a.readFile(p.CUES_PATH)if type(b)~=z then return{},{}end;return p.parseCatalog(b)end
function p.saveCatalog(b,a)a=a or u;if not a then return false,"no filesystem"end
local c=p.formatCatalog(b)
if a.writeFileAtomic then return a.writeFileAtomic(p.CUES_PATH,c)end;return a.writeFile(p.CUES_PATH,c)end
function p.normalizeCfg(a)local b={}for c,d in pairs(p.DEFAULT_CFG)do b[c]=d end
if
type(a)=="table"then
if p.validSeverity(a.popupLevel)then b.popupLevel=a.popupLevel end
if p.validSeverity(a.minLevel)then b.minLevel=a.minLevel end;if
type(a.popupCooldown)=="number"and a.popupCooldown>=0 and a.popupCooldown<=3600 then
b.popupCooldown=math.floor(a.popupCooldown)end
if
type(a.echoToTape)=="boolean"then b.echoToTape=a.echoToTape end end;return b end
function p.loadCfg(a,b)a,b=a or u,b or x
if not
(a and b and a.exists and a.exists(p.CFG_PATH))then return p.normalizeCfg(nil)end;local c=a.readFile(p.CFG_PATH)if type(c)~=z then
return p.normalizeCfg(nil)end
local d,e=pcall(b.decode,c,{maxBytes=8*1024})return p.normalizeCfg(d and e or nil)end
function p.saveCfg(c,a,b)a,b=a or u,b or x
if not(a and b)then return false,"fs/serialize unavailable"end;return b.saveFile(a,p.CFG_PATH,p.normalizeCfg(c))end
function p.findDrive(a)
if not(A and A.list)then return nil,"no component API"end
for b in A.list("tape_drive")do if not a or b:sub(1,#a)==a then
local c,d=pcall(A.proxy,b)if c then return d end end end;return nil,
a and("no tape drive matching "..a)or"no tape drive attached"end
function p.seekTo(a,b)if not(a and a.seek and a.getSize)then
return false,"no drive"end;if a.stop then pcall(a.stop)end;local c=
a.getSize()or 0
if b<0 or b>c then return false,
string.format("position %d is off the tape (size %d)",b,c)end;a.seek(-c)if b>0 then a.seek(b)end;return true end;p.BYTES_PER_SECOND=4096;local B={}
function p.playCue(a,c,b)b=b or{}
if not a then return false,"no tape drive"end
if a.isReady and not a.isReady()then return false,"no tape in the drive"end;local k,l=p.seekTo(a,c.start)if not k then return false,l end;if
a.setVolume and b.volume then pcall(a.setVolume,b.volume)end
if
a.setSpeed and b.speed then pcall(a.setSpeed,b.speed)end;local m=pcall(a.play)
if not m then return false,"the drive refused to play"end;local n=b.bytesPerSecond or p.BYTES_PER_SECOND;local g=
(c.stop-c.start)/n;local f,d={},a.address or a;B[d]=f
local function h()
if B[d]~=f then return end;B[d]=nil;pcall(a.stop)if b.onDone then pcall(b.onDone)end end
local i=b.interval or(not b.timer and w and w.interval)
local e=b.cancelTimer or(w and w.cancelTimer)local j=b.timer or(w and w.timer)
if i and a.getPosition then
local F=b.clock or(s and
s.uptime)or function()return 0 end
local G=F()+ (c.stop-c.start)/1024+2;local o,E=nil,false
o=i(0.05,function()if E then return end;if B[d]~=f then E=true;if e and o then pcall(e,o)end
return end;local J,H=pcall(a.getPosition)local I=false
if
a.getState then local K,L=pcall(a.getState)I=K and L~="PLAYING"end;if
(J and type(H)=="number"and H>=c.stop)or I or F()>=G then E=true;if e and o then
pcall(e,o)end;h()end end,t)elseif j then j(g,h,t)end;return true,g end
function p.spoolAppend(a,b)a=type(a)=="table"and a or{}
a[#a+1]=b;while#a>p.MAX_SPOOL do table.remove(a,1)end;return a end
function p.loadSpool(a,b)a,b=a or u,b or x;if not
(a and b and a.exists and a.exists(p.SPOOL_PATH))then return{}end
local c=a.readFile(p.SPOOL_PATH)if type(c)~=z then return{}end
local e,d=pcall(b.decode,c,{maxBytes=128*1024})if e and type(d)=="table"then return d end;return{}end
function p.saveSpool(c,a,b)a,b=a or u,b or x
if not(a and b)then return false,"fs/serialize unavailable"end
if
a.makeDirectory and a.exists and not a.exists("/var/intercom")then pcall(a.makeDirectory,"/var/intercom")end;return b.saveFile(a,p.SPOOL_PATH,c)end
function p.since(a,b,c)a=tonumber(a)or 0;local d,e={},a
for g,f in ipairs(p.loadSpool(b,c))do local h=
tonumber(f.rxSeq)or 0;if h>a then d[#d+1]=f end;if h>e then e=h end end;return d,e end;function p.highWater(a,b)local d,c=p.since(0,a,b)return c end
function p.receivePlan(a,b,c,e,d)
a=p.normalizeCfg(a)
local f=(type(b)=="table"and b.severity)or"info"
if
p.validSeverity(f)and not p.atLeast(f,a.minLevel)then return{accept=false,popup=false,why="below minLevel"}end
if not p.atLeast(f,a.popupLevel)then return
{accept=true,popup=false,why="logged (below popupLevel)"}end;local g=(e or 0)- (c or-math.huge)local h=d and p.rank(f)>
p.rank(d)
if
c and g<a.popupCooldown and not h then return
{accept=true,popup=false,why=string.format("popup on cooldown (%ds left)",math.ceil(a.popupCooldown-g))}end;return{accept=true,popup=true,why="interrupting"}end
function p.formatLine(a)
local b=(type(a)=="table"and a.severity)or"info"
local c=(type(a)=="table"and a.from)or"?"
local d=(type(a)=="table"and a.text)or""return string.format("[%s] %s: %s",b:upper(),c,d)end
function p.newAnnouncement(a)
return
{text=p.clean(a.text or"",p.MAX_TEXT),severity=p.validSeverity(a.severity)and
a.severity or"info",from=a.from or"?",cue=a.cue,at=a.at or(
s and s.uptime and s.uptime())or 0}end
function p.announce(a)a=a or{}local b={played=false,sent=false,errors={}}local function d(k)
b.errors[#b.errors+1]=k end;local c=a.cue
local e=a.text or(c and c.text)if not e or e==""then d("nothing to say")return b end
local g=
a.severity or(c and c.severity)or"info"
if c then local k=a.drive
if k==nil then k=p.findDrive(a.driveAddr)end
if not k then d("no tape drive — announcing by text only")else
local m,l=p.playCue(k,c,a)
if m then b.played=true;b.seconds=l else d("tape: "..tostring(l))end end end;if a.localOnly then b.localOnly=true;return b end;if not(q and q.meshAvailable and
q.meshAvailable())then
d("no mesh network — nobody was told")return b end
local f=p.newAnnouncement({text=e,severity=g,cue=
c and c.name or nil,from=(q.getHostname and q.getHostname())or"?"})if#f.text<#e then
d("too long: cut after "..utf8.len(f.text).." letters")end;local h=a.to or"*"
local i,j=q.meshSend({svc=p.SVC,to=h,payload=f,allowPlaintext=(h=="*")or
nil})
if i then b.sent=true;b.id=i;b.announcement=f
v.info(t,"Announced ("..g.."): "..e)else d("send failed: "..tostring(j))end;return b end;local y=false;local C,D=nil,nil
function p.raise(b,a)a=a or r("kernel.notify")if not
(a and a.post)then return nil,"no notify facility"end;local c=tostring(
b.severity or"alert")
return
a.post({from=t,style=(c=="critical")and
"danger"or"warn",title="ANNOUNCEMENT \226\128\148 "..c:upper(),message=tostring(
b.text or"")..
(b.cue and
("\n\n(tape cue: "..tostring(b.cue)..")")or""),buttons={"Acknowledge"},ttl=120})end
function p.deliver(a,c,b)b=b or{}local function f(j,k)
return type(j)==z and p.clean(j,k)or nil end
a={text=f(a.text,p.MAX_TEXT)or"",severity=
f(a.severity,16)or"info",from=f(a.from,32)or"?",cue=f(a.cue,32),at=tonumber(a.at)}local g=b.fs or u;local h=b.serialize or x
local i=b.cfg or p.loadCfg(g,h)
c=c or(s and s.uptime and s.uptime())or 0;local d=p.receivePlan(i,a,b.lastPopupAt or C,c,D)if
not d.accept then return d end;local e=p.loadSpool(g,h)
a.rxSeq=(
tonumber(e[#e]and e[#e].rxSeq)or 0)+1;p.saveSpool(p.spoolAppend(e,a),g,h)
if d.popup then
local j,k=p.raise(a,b.notify)d.raised=j~=nil
if not j then d.why="popup refused: "..tostring(k)else
C,D=c,a.severity;if b.setLastPopup then b.setLastPopup(c)end end end;if i.echoToTape and a.cue then local k=p.loadCatalog(g)
local j=p.findCue(k,a.cue)
if j then pcall(p.playCue,p.findDrive(),j)end end;v.info(t,"Heard "..
p.formatLine(a))return d end
function p.start()if y then return true end
if not(q and q.meshOn)then
v.warn(t,"no mesh transport — the receiver cannot start")return false,"mesh unavailable"end
q.meshOn(p.SVC,function(a,b)if type(a)~="table"then return false end;local c=a.payload
if type(c)~=
"table"or type(c.text)~=z then return false end
c.from=c.from or
(a.from and tostring(a.from):sub(1,8))or
(b and b.from and tostring(b.from):sub(1,8))or"?"local e,d=pcall(p.deliver,c)
return e and d and d.accept or false end)y=true;v.info(t,"Announcement receiver listening")
return true end
function p.stop()if not y then return true end
if q and q.meshOff then q.meshOff(p.SVC)end;y=false;v.info(t,"Announcement receiver stopped")return true end;function p.running()return y end;function p._reset()C,D=nil,nil end;return p