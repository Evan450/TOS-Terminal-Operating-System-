local e=require("computer")local f=require("component")local d={}
function d.run(a)
local p=require("shell.panels.state")local b=p.new(a)local c=require("shell.panels.helpers")
local m=require("shell.panels.widgets")local j=require("shell.panels.dialogs")
local g=require("shell.panels.draw")local k=require("shell.panels.editor")
local q=require("shell.panels.executor")local r=require("shell.panels.commands")
local s=require("shell.panels.events")
local l=require("shell.progenv").builder(b)b.menuDefs=g.buildMenuDefs(b)
pcall(function()local v=nil
local y,w=pcall(require,"kernel.profile")
if y and w and w.load then local B=
(b.U and b.st and b.U.getSession and b.U.getSession(b.st))or nil
local C,A=pcall(w.load,B)if C and type(A)=="table"then v=A.landing end end;if not v then
v=(b.who=="root")and"shell"or"desktop"end
local x=(v=="desktop"or v=="tiles")
if not b.uiSplit then
if x and
require("kernel.hal").freeMemory(300*1024)>=300*1024 then
local A=require("shell.panels.home")A.setView(b,"tiles")end;return end;if not x and
require("kernel.hal").freeMemory(300*1024)<300*1024 then return end
local z=require("shell.panels.desktop")z.open(b,{background=not x})end)local h=m.makeWidgetDefs(b)
pcall(m.loadCustomWidgets,b,h)
local n=r.build(b,{rp=function(v)return c.resolvePath(b,v)end,openViewTab=function(v,w)
return k.openViewTab(b,v,w)end,openLiveTab=function(v,w,x)return k.openLiveTab(b,v,w,x)end,openEditTab=function(v)return
k.openEditTab(b,v)end,refreshBrowser=function()return c.refreshBrowser(b)end,canRead=function(v,w)return
c.canRead(b,v,w)end,canWrite=function(v,w)return c.canWrite(b,v,w)end,canAccess=function(v,w,x)return
c.canAccess(b,v,w,x)end,rootOnly=function(v)return c.rootOnly(b,v)end,adminOnly=function(v)return
c.adminOnly(b,v)end,makeProgramEnv=l,promptInput=function(v,w,x)return j.promptInput(b,v,w,x)end,dialog=function(v)v=
v or{}
v.redraw=v.redraw or function()g.all(b,h)end;return j.dialog(b,v)end,alert=function(w,v)
v=v or{}v.redraw=v.redraw or function()g.all(b,h)end;return
j.alert(b,w,v)end,confirm=function(w,v)v=v or{}if
v.redraw==nil then v.redraw=function()g.all(b,h)end end;return
j.confirm(b,w,v)end,confirmTyped=function(w,x,v)v=v or{}v.redraw=
v.redraw or function()g.all(b,h)end;return
j.confirmTyped(b,w,x,v)end,drawAll=function()
return g.all(b,h)end,drawOutRow=function(v,w)return g.outRow(b,v,w)end,loadFiles=function(v)
return c.loadFiles(b,v)end,createTab=function(v,w,x)return
require("shell.panels.tabs").create(b,v,w,x)end,tabs=b.tabs,pullSignal=function()
if
coroutine.isyieldable and coroutine.isyieldable()then
local v=package.loaded["kernel.process"]if v and v.promptWait then return v.promptWait()end;return
coroutine.yield()end;return e.pullSignal(0.05)end})
local t=q.build(b,{echoLine=function(v)g.outRow(b,v)end,inputRow=function()return b.CMD_ROW end,repaint=function()
g.all(b,h)end,rp=function(v)return c.resolvePath(b,v)end,makeProgramEnv=l,C=n})local i=_G._TOS and _G._TOS.kernel;if i and i.setMonitorHost then
pcall(i.setMonitorHost,true)end
local u,o=pcall(s.run,b,{C=n,exec=t,makeProgramEnv=l,widgetDefs=h})if b.sudoDrop then pcall(b.sudoDrop)end;if b.commandsEnd then
pcall(b.commandsEnd)end;if b.login then b.login.cwd=b.cwd end;if
i and i.setMonitorHost then pcall(i.setMonitorHost,false)end;for v=#
b.tabs,1,-1 do
pcall(require("shell.panels.tabs").close,b,v)end;if not u then error(o,0)end;return o end;return d