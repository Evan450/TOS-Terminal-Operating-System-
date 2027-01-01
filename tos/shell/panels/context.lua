local e=require("shell.panels.helpers")
local g=require("shell.panels.filebrowser")local h=require("shell.panels.editor")local f={}
function f.openChoices(a,b)if not
e.mayHavePackages()then return{}end
local j,c=pcall(require,"shell.open")if not j then return{}end;local i=e.sessionOf(a)
local k,l=pcall(c.rank,b,c.gather(a.F,i and i.home,b))if not k then return{}end;local d={}for n,m in ipairs(l)do
if m.cmd~=c.EDITOR then d[#d+1]=m end end;return d end
function f.buildItems(a,b,c)local d={}for j,i in ipairs(c or{})do
d[#d+1]={label="Open in "..i.cmd,action="ctx_open:"..i.cmd,cmd=i.cmd..
" FILE"}end
if a.dir then
d[#d+1]={label="Open",action="ctx_into",cmd="cd FILE"}else
d[#d+1]={label="View",action="ctx_view",key="F3",cmd="cat FILE"}d[#d+1]={label="Edit",action="ctx_edit",cmd="edit FILE"}end
d[#d+1]={label="Make Shortcut",action="desk:file",cmd="desktop add NAME open FILE"}if b:match("%.lua$")then
d[#d+1]={label="Run",action="ctx_run",cmd="run FILE"}end;d[#d+1]={sep=true}
d[#d+1]={label="Copy",action="ctx_copy",key="F5",cmd="cp FILE PLACE"}
d[#d+1]={label="Move",action="ctx_move",key="F6",cmd="mv FILE PLACE"}
d[#d+1]={label="Delete",action="ctx_delete",key="F8",cmd="rm FILE"}
d[#d+1]={label="Rename",action="ctx_rename",cmd="mv FILE NEW"}d[#d+1]={sep=true}
d[#d+1]={label="Properties",action="ctx_props"}for j,i in ipairs(d)do i.file=i.cmd~=nil end;return d end
function f.open(a)local b,c=e.selPath(a)if not b or not c then return end
a.ctxItems=f.buildItems(c,b,
(not c.dir)and f.openChoices(a,b)or nil)a.ctxPath=b;a.ctxFile=c;a.ctxSel=1;local d=a.LIST_TOP+
(a.browser.sel-a.browser.scroll)-1;a.ctxX=math.max(1,math.floor(
a.W/2)-10)a.ctxY=math.min(d,a.H-#
a.ctxItems-3)
if a.ctxY<2 then a.ctxY=2 end;a.ctxOpen=true end
function f.execute(a,b,d,c)local i=a.T;local j=a.F;a.ctxOpen=false;local k=b:match("^desk:(.+)$")
if k then
a._overMenu=true;return
select(2,require("shell.panels.home").act(a,k,{exec=c}))end;local l=b:match("^ctx_open:(.+)$")
if l then
local m,n=pcall(require,"shell.open")if c and m then
c(l.." "..n.quote(a.ctxPath))end;return end
if b=="ctx_into"then g.navigateInto(a,a.ctxFile.name)elseif
b=="ctx_view"then if not e.canRead(a,a.ctxPath)then return end
local m={{" Viewing: "..
a.ctxFile.name,i.title}}
local n,o,p=e.readLinesCapped(j,a.ctxPath,function(q)m[#m+1]={q,i.fg}end)if not n then
a.lastOut={"Cannot read: "..a.ctxFile.name,i.error}return end;if p then
m[#m+1]={string.format(e.VIEW_STOPPED,o),i.warning}end
h.openViewTab(a,m,a.ctxFile.name)elseif b=="ctx_edit"then h.openEditTab(a,a.ctxPath)elseif b=="ctx_run"then local n={}local function m(q,r)n[#n+1]={tostring(q),
r or i.fg}end
local o=e.safeModeRefusal(a.ctxPath)local p=not o and j.readFile(a.ctxPath)
if o then
m(o,i.error)elseif not p then
m("Cannot read: "..a.ctxFile.name,i.error)else
local q=d{name=a.ctxFile.name,stdout=function(t)m(t,i.fg)end}
local r,s=require("shell.progenv").load(p,"="..a.ctxFile.name,q)if not r then
m("Compile error: "..tostring(s),i.error)else local t,u=pcall(r)
e.reportProgramEnd(a,m,t,u,"Runtime error: ",q)end end
if#n>0 then local q=e.expandBuf(a,n)if#q==1 then a.lastOut=q[1]else
h.openViewTab(a,q,a.ctxFile.name,true)end end elseif b=="ctx_copy"then if not e.canRead(a,a.ctxPath)then return end
a.clipboard={path=a.ctxPath,name=a.ctxFile.name}
a.lastOut={"Marked: "..a.ctxFile.name.."  -- navigate & F5 to paste",i.highlight}elseif b=="ctx_move"then g.doMove(a,a.ctxPath,a.ctxFile)elseif b=="ctx_delete"then
g.doDelete(a,a.ctxPath,a.ctxFile)elseif b=="ctx_rename"then g.doRename(a,a.ctxPath,a.ctxFile)elseif
b=="ctx_props"then local m;if a.ctxFile.dir then local p,o=e.treeSize(a.F,a.ctxPath)m=e.fmtSz(p)..
"  ("..o.." file".. (
o==1 and""or"s")..")"else
m=e.fmtSz(a.ctxFile.sz)end
local n={{
" Properties: "..a.ctxFile.name,i.title},{"",i.fg},{" Name:  "..
a.ctxFile.name,i.fg},{" Path:  "..a.ctxPath,i.fg},{" Size:  "..
m,i.fg},{" Type:  "..
(a.ctxFile.dir and"Directory"or(
a.ctxFile.name:match("%.(%w+)$")or"File")),i.fg}}
h.openViewTab(a,n,"Props:"..a.ctxFile.name:sub(1,8))end end;return f