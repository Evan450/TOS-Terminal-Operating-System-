local g=require("shell.panels.helpers")
local h=require("shell.panels.tabs")local i=require("shell.panels.selection")local f={}
function f.openViewTab(b,c,a,d)local e=d and c or
g.expandBuf(b,c)if#e==0 then return end;a=a or"Output"if#a>16 then a=
a:sub(1,15).."~"end
h.create(b,"view",a,{content=e,offset=0,searchTerm=nil})end
function f.refreshLiveTab(b,a)
if not a or type(a.refresh)~="function"then return end;local d=b.T or{}local l,c=pcall(a.refresh)if
not l or type(c)~="table"then
c={{"(refresh error: "..tostring(c)..")",d.error}}end;a.refreshCount=
(a.refreshCount or 0)+1
local e={{"\226\151\143 LIVE  "..

(a.liveLabel or a.label or"").."   ~"..
(a.interval or 1).."s  \194\183  \226\134\187 "..
a.refreshCount.."  \194\183  r refresh  \194\183  q/F4 close",d.dim},{"",d.fg}}for o,n in ipairs(c)do e[#e+1]=n end;a.content=g.expandBuf(b,e)local m=
(b.H or 25)-2;local k=math.max(0,#a.content-m)if
(a.offset or 0)>k then a.offset=k end end
function f.openLiveTab(c,a,d,b)if type(d)~="function"then return end;a=a or"Live"
b=tonumber(b)or 1;if b<1 then b=1 end
local k=(#a>13)and(a:sub(1,12).."~")or a
local e=h.create(c,"view","\226\151\143"..k,{content={},offset=0,searchTerm=nil,live=true,refresh=d,interval=b,liveLabel=a,lastRefresh=0})f.refreshLiveTab(c,e)return e end
function f.splitLines(a)a=tostring(a or"")local c=a:sub(-1)=="\n"local b={}for d in
g.linesOf(a)do b[#b+1]=d end;if c then b[#b]=nil end;return b,c end
local function j(a,b)if not a.open then local o,p=a.readFile(b)if o==nil then return nil,p end;return
f.splitLines(o)end
local e,l=a.open(b,"r")if not e then return nil,l end;local d,c,k={},{},false
local m,n=pcall(function()
while true do local o,p=e:read(4096)if not o then if p then
error(p,0)end;return end
if o~=""then k=true;local q
for r in g.linesOf(o)do if q then
c[#c+1]=q;d[#d+1]=#c==1 and q or table.concat(c)if#c>1 then
c={}else c[1]=nil end end;q=r end;if q~=""then c[#c+1]=q end end end end)pcall(e.close,e)if not m then return nil,n end;if#c>0 or not k then
d[#d+1]=table.concat(c)return d,false end;return d,true end
function f.textOf(a)return table.concat(a.lines,"\n")..
(a.finalNewline and"\n"or"")end
function f.save(a,b,c)
local d=a.spaceFree and tonumber((a.spaceFree(b)))or nil;local e,k
if a.writeFileAtomic and(d==nil or d>=#c+1024)then
e,k=a.writeFileAtomic(b,c)else local l=0;if a.exists and a.exists(b)and a.size then l=
tonumber((a.size(b)))or 0 end;if
d and d+l<#c then
return false,string.format("not enough room: %d bytes short",#c-d-l)end;e,k=a.writeFile(b,c)end;if e then return true end;return false,
(tostring(k or"the write was refused"):gsub("^Write failed: ",""))end
function f.saveTab(b,c,a)local e,k=pcall(f.textOf,a)if not e then g.lowMemory(math.huge)
e,k=pcall(f.textOf,a)end;if not e then
return false,"not enough memory. Close another tab and save again"end;local l,d=f.save(b,c,k)
if not l and
d:find("E-402",1,true)then
d=
(
d:find("You own",1,true)and"`protect off` on Home lifts the guard on this folder"or"only root can write in this folder, after `protect off`").."  [E-402 ERR_PATH_PROTECTED]"end;return l,d end
function f.pushUndo(a)local c,d=a.undoStack or{},a.lines;a.undoStack=c;local e,b=c[#c],nil
if e then
b=e.lines;local k,m,l=1,#b,#d
while k<=m and k<=l and b[k]==d[k]do k=k+1 end;while m>=k and l>=k and b[m]==d[l]do m,l=m-1,l-1 end
local n={}for o=k,m do n[#n+1]=b[o]end;e.lines,e.at,e.was,e.now=nil,k,n,l-k+1;if m==l then for o=k,l
do b[o]=d[o]end else for o=k,#d do b[o]=d[o]end
for o=#b,#d+1,-1 do b[o]=nil end end else b={}
for k=1,#d do b[k]=d[k]end end;c[#c+1]={lines=b,row=a.curRow,col=a.curCol}while#c>
(a.undoMax or 32)do table.remove(c,1)end;while
#c>1 and#c%8 ==0 and g.lowMemory(64*1024)do
for k=1,#c//2 do table.remove(c,1)end end end
function f.popUndo(a)local d=a.undoStack or{}local c=table.remove(d)local b=d[#d]
if b then
local e={}for k=1,b.at-1 do e[k]=c.lines[k]end
for l,k in ipairs(b.was)do e[#e+1]=k end;for k=b.at+b.now,#c.lines do e[#e+1]=c.lines[k]end;b.lines,b.at,b.was,b.now=e,
nil,nil,nil end;return c end
function f.replaceIn(a,b,c)local e=a:find(b,1,true)if not e then return a,0 end;local d,k,l={},1,0
while e do d[#d+1]=a:sub(k,
e-1)d[#d+1]=c;l,k=l+1,e+#b;e=a:find(b,k,true)end;d[#d+1]=a:sub(k)return table.concat(d),l end
function f.dropSelection(a)if not a.selAnchor then return end
local e,b,d=i.removeBlock(a.lines,a.selAnchor,{row=a.curRow,col=a.curCol})a.curRow,a.curCol,a.selAnchor=b,d,nil end
function f.pastePlayer(a,b)
if a.run~="paste"or a.selAnchor then f.pushUndo(a)end;a.run="paste"f.dropSelection(a)local c={}for d in
(b:gsub("\r\n?","\n").."\n"):gmatch("([^\n]*)\n")do c[#c+1]=d end
a.curRow,a.curCol=i.insertBlock(a.lines,a.curRow,a.curCol,c)a.modified=true end
function f.openEditTab(b,a)local e=h.find(b,"edit",a)if e then b.activeTab=e;return end
if a and
b.F.exists(a)and not g.canRead(b,a)then return end;local c,d={""},false;if a and b.F.isDirectory(a)then return
g.fail(b,a.." is a folder, not a file.")end
if a and
b.F.exists(a)then local m;c,d=j(b.F,a)m=d
if c==nil then
m=tostring(m or"it could not be read"):gsub("^[^:]*%.lua:%d+: ","")
local n=
m:find("not enough memory",1,true)and"  [E-202 ERR_OUT_OF_MEMORY]"or""return
g.fail(b,"Cannot open "..tostring(a)..": "..
m.." (not opened, so nothing can be saved over it)"..n)end end
local l=(a and a:match("[^/]+$"))or"new file"
local k=h.create(b,"edit",l,{path=a,lines=c,curRow=1,curCol=1,viewTop=1,viewLeft=1,modified=false,finalNewline=d,searchTerm=nil,undoStack={},undoMax=32})
if k and a and g.mayHavePackages()then
local n,m=pcall(require,"shell.open")
if n then
local q=table.concat(c,"\n",1,math.min(#c,200)):sub(1,m.HEAD_BYTES)local p=g.sessionOf(b)
local r,o=pcall(function()return
m.suggestion(a,m.gather(b.F,p and p.home,a,q))end)if r and o then k.suggest={cmd=o.cmd,why=o.why}end end end end;return f