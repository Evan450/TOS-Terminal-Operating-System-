local e=require("shell.panels.helpers")
local f=require("shell.panels.tabs")local d={}
function d.openViewTab(b,c,a,g)local h=g and c or e.expandBuf(b,c)
if#h==0 then return end;a=a or"Output"if#a>16 then a=a:sub(1,15).."~"end
f.create(b,"view",a,{content=h,offset=0,searchTerm=
nil})end
function d.refreshLiveTab(b,a)
if not a or type(a.refresh)~="function"then return end;local g=b.T or{}local j,c=pcall(a.refresh)if
not j or type(c)~="table"then
c={{"(refresh error: "..tostring(c)..")",g.error}}end;a.refreshCount=
(a.refreshCount or 0)+1
local h={{"\226\151\143 LIVE  "..

(a.liveLabel or a.label or"").."   ~"..
(a.interval or 1).."s  \194\183  \226\159\179 "..
a.refreshCount.."  \194\183  r refresh  \194\183  q/F4 close",g.dim},{"",g.fg}}for n,m in ipairs(c)do h[#h+1]=m end;a.content=e.expandBuf(b,h)local k=
(b.H or 25)-2;local i=math.max(0,#a.content-k)if
(a.offset or 0)>i then a.offset=i end end
function d.openLiveTab(c,a,g,b)if type(g)~="function"then return end;a=a or"Live"
b=tonumber(b)or 1;if b<1 then b=1 end
local i=(#a>13)and(a:sub(1,12).."~")or a
local h=f.create(c,"view","\226\151\143"..i,{content={},offset=0,searchTerm=nil,live=true,refresh=g,interval=b,liveLabel=a,lastRefresh=0})d.refreshLiveTab(c,h)return h end
function d.splitLines(a)a=tostring(a or"")local c=a:sub(-1)=="\n"local g=
c and a:sub(1,-2)or a;local b={}for h in(g.."\n"):gmatch("([^\n]*)\n")do
b[#b+1]=h end;if#b==0 then b[1]=""end;return b,c end
function d.textOf(a)return table.concat(a.lines,"\n")..
(a.finalNewline and"\n"or"")end
function d.save(a,b,c)
local g=a.spaceFree and tonumber((a.spaceFree(b)))or nil;local h,i
if a.writeFileAtomic and(g==nil or g>=#c+1024)then
h,i=a.writeFileAtomic(b,c)else local j=0;if a.exists and a.exists(b)and a.size then j=
tonumber((a.size(b)))or 0 end;if
g and g+j<#c then
return false,string.format("not enough room: %d bytes short",#c-g-j)end;h,i=a.writeFile(b,c)end;if h then return true end;return false,
(tostring(i or"the write was refused"):gsub("^Write failed: ",""))end
function d.openEditTab(b,a)local g=f.find(b,"edit",a)if g then b.activeTab=g;return end
if a and
b.F.exists(a)and not e.canRead(b,a)then return end;local c,h={""},false
if a and b.F.exists(a)then local l,k=b.F.readFile(a)
if l==nil then
k=tostring(
k or"it could not be read"):gsub("^[^:]*%.lua:%d+: ","")
local m=
k:find("not enough memory",1,true)and"  [E-202 ERR_OUT_OF_MEMORY]"or""return
e.fail(b,"Cannot open "..tostring(a)..": "..
k.." (not opened, so nothing can be saved over it)"..m)end;c,h=d.splitLines(l)end
local j=(a and a:match("[^/]+$"))or"new file"
local i=f.create(b,"edit",j,{path=a,lines=c,curRow=1,curCol=1,viewTop=1,viewLeft=1,modified=false,finalNewline=h,searchTerm=nil,undoStack={},undoMax=32})
if i and a and e.mayHavePackages()then
local l,k=pcall(require,"shell.open")
if l then
local o=table.concat(c,"\n",1,math.min(#c,200)):sub(1,k.HEAD_BYTES)local n=e.sessionOf(b)
local p,m=pcall(function()return
k.suggestion(a,k.gather(b.F,n and n.home,a,o))end)if p and m then i.suggest={cmd=m.cmd,why=m.why}end end end end;return d