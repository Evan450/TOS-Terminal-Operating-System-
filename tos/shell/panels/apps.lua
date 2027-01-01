local s="program"local n={}local o={}
function n.register(a)
assert(type(a)=="table"and
type(a.type)=="string","app spec needs a string `type`")o[a.type]=a;return a end;local t={}
for b,a in ipairs({"edit","view","output"})do
t[a]={type=a,bar={"File","Edit","Search"},menus=function(c,d)return
require("shell.panels.menubar").text(c,d)end}end;function n.get(a)return o[a]or t[a]end
function n.has(a)return o[a]~=nil end
function n.types()local a={}for b in pairs(o)do a[#a+1]=b end;table.sort(a)return a end
local q={desktop="shell.panels.desktop",settings="shell.panels.settingsapp",actions="shell.panels.actionsapp",monitor="shell.panels.monitorapp",chat="shell.panels.chatapp",mail="mailapp",intercom="intercomapp",helper="helperapp"}local r
local function y(a,b)local c,e,f=a.T,a.D,a.W;local g=require("shell.panels.helpers")e.fill(1,2,f,
a.H-1," ",c.fg,c.bg)
e.set(2,3,(b.label or b.type)..
" stopped:",c.error,c.bg)local d=5
for i,h in ipairs(g.wrapLine(b.stopped,f-3))do if d<a.H-2 then
e.set(2,d,h,c.fg,c.bg)d=d+1 end end
e.set(2,d+1,"The other tabs are as you left them.",c.dim,c.bg)
require("shell.panels.ui").statusRow(a,{"stopped"},{"Enter Try Again","F9 Menus",
require("shell.keys").quitHint(a.who).." Close"})end
local function p(a)
return

a and
function(c,b,...)if b.stopped then return 0 end;local f,e,g=pcall(a,c,b,...)if f then return e,g end
b.stopped=tostring(e)local d=_G._TOS and _G._TOS.logObj;if d and d.warn then
d.warn("tabs",
(b.label or b.type).." stopped: "..b.stopped)end;return 3 end or nil end;n.kept=p
local function z(b,a)local d,c=p(a.draw),p(a.handleKey)
return
n.register({type=b,model="inshell",draw=function(f,e)d(f,e)if e.stopped then
y(f,e)end end,onKey=
c and
function(f,g,e)
if g.stopped then
if
require("shell.keys").isQuit(e.ch,e.co,true,f.who)then
require("shell.panels.tabs").close(f,f.activeTab)elseif e.ch==13 then g.stopped=nil else return 0 end;return 3 end;return c(f,g,e.ch,e.co,{exec=e.exec})end or nil,onMouse=p(a.handleClick),onScroll=p(a.handleScroll),onPaste=p(a.paste),tick=p(a.tick),menuOn=a.menuOn,bar=a.bar,menus=
a.menus and function(f,e)
return not e.stopped and a.menus(f,e)or{}end or nil,onClose=a.onClose,_module=a})end
function n.need(a)local c=o[a]or t[a]if c or not a then return c end;if r and a==r.type then return
n.register(r)end;if not q[a]then return nil end
local d,b=pcall(require,q[a])
return d and b and b.draw and z(a,b)or nil end;local u=false;function n.ensureBuiltins()if u then return end;u=true;n.need(s)
for a in pairs(q)do n.need(a)end end
function n.release(b,a)if a=="desktop"or not
(q[a]and o[a])then return end;for g,f in ipairs(b.tabs)do if
f.type==a then return end end
local d,e=pcall(require,"kernel.hal")
if not d or e.freeMemory(300*1024)>=300*1024 then return end;local c=o[a]._module;if not c or c~=package.loaded[q[a]]then
return end;o[a],package.loaded[q[a]]=nil,nil end
local function v(a)if not a or not a.pid then return nil,nil end
local d,b=pcall(require,"kernel.process")
if not d or type(b)~="table"or not b.get then return nil,nil end;local c=b.get(a.pid)if not c or
(b.STATE and c.state==b.STATE.DEAD)then return b,nil end;return b,c end
local function w(a)
if not(a and a.fitted)or a.suspendIdleDraw then return end;a.fitted=nil;local c,b=pcall(require,"kernel.screen")if c and
type(b)=="table"and b.restore then
pcall(b.restore,a.displayIdx)end end
local function x(a,b)local e,c=v(b)if c then return e,c end
local f,d=pcall(require,"shell.panels.tabs")
if f and d and a and a.tabs then for g,h in ipairs(a.tabs)do
if h==b then d.close(a,g)break end end end;w(a)return nil,nil end
r={type=s,model="process",title=function(a)return a.prog or a.label or s end,draw=function(a,b)

local c,e=x(a,b)if not e then return end;local d=b.seat or a.displayIdx;if not d then return end
a.suspendIdleDraw=true
if a.D and a.D.invalidate then pcall(a.D.invalidate)end;c.setForeground(b.pid,d,{kernel=true});(c.signalKernel or c.signal)(b.pid,"tos_focus")end,refresh=function(b,a)
local c,d=x(b,a)if not d then return end
if c.bgState then local e,f=pcall(c.bgState,a.pid)a.live=
e and f~="frozen"or false end end,onClose=function(b,a)
local c,d=v(a)
if c and d then pcall(c.kill,a.pid,{kernel=true})w(b)end end}n.register(r)
function n.refreshTabs(a)
if not a or type(a.tabs)~="table"then return end;local b={}for c,d in ipairs(a.tabs)do b[c]=d end
for d,c in ipairs(b)do local e=o[c.type]if e and
e.refresh then pcall(e.refresh,a,c)end end end
function n.chipsChanged(a)
if not a or type(a.tabs)~="table"then return false end;local c=false
for f,e in ipairs(a.tabs)do if e.type==s then c=true;break end end
if not c then local e=a._chipSig;a._chipSig=nil;return e~=nil end;n.refreshTabs(a)local b={}for f,e in ipairs(a.tabs)do
if e.type==s then b[#b+1]=tostring(e.pid).. (
e.live and"+"or"-")end end
b=table.concat(b,",")local d=b~=a._chipSig;a._chipSig=b;return d end;function n._reset()o={}u=false end;return n