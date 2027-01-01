local l,o="Cancelled","delete"local j=require("shell.panels.helpers")
local m=require("shell.panels.dialogs")local k={}
local function q()
if coroutine.isyieldable and coroutine.isyieldable()then
local a=package.loaded["kernel.process"]if a and a.promptWait then return a.promptWait()end;return
coroutine.yield()end;return require("computer").pullSignal(0.05)end
local function p(a)if a.browser.short then
a.lastOut={"This may not be all of it: "..a.browser.short,a.T.warning}end end
function k.navigateUp(a)
local b=a.browser.path:match("^(.*)/[^/]+/?$")or"/"if b==""then b="/"end
a.browser.path=a.F.normalize and a.F.normalize(b)or b;a.browser.sel=1;a.browser.scroll=0
j.loadFiles(a,a.browser)a.cwd=a.browser.path;p(a)end
function k.navigateInto(a,b)local c=a.F.join(a.browser.path,b)if
not j.canRead(a,c)then return end;a.browser.path=c;a.browser.sel=1
a.browser.scroll=0;j.loadFiles(a,a.browser)a.cwd=a.browser.path;p(a)end
local function r(a,b)local d,c,e=a.D,a.T,a.W;d.fill(1,a.OUT_ROW,e,1," ",c.fg,c.bg)
d.set(1,a.OUT_ROW,(
b.." (y/n)"):sub(1,e),c.warning,c.bg)
while true do local g,h,f=q()if g=="key_down"and f~=0 then
if f==121 or f==89 then return true end;return false end end end
local function n(a,c,b,d)local s,g=pcall(require,"shell.filemove")if not s then
return false,tostring(g)end;local e,f,t=g.put(a.F,c,b,{move=d})if
e or t~="exists"then return e,f end;local h=b:match("[^/]+$")or b
local i=a.F.isDirectory(b)if
i and(d or not a.F.isDirectory(c))then return false,f end
if not
r(a,i and
("Copy into the folder '"..h.."' that is there?")or("Overwrite '"..h.."'?"))then return nil end;e,f=g.put(a.F,c,b,{move=d,force=true})return e,f end
function k.doCopy(a)local b=a.T
if a.clipboard then
local d=a.F.join(a.browser.path,a.clipboard.name)local c,e=n(a,a.clipboard.path,d,false)
j.refreshBrowser(a)
if c then
a.lastOut={"Pasted: "..a.clipboard.name.." -> "..a.browser.path,b.highlight}elseif c==nil then a.lastOut={l,b.dim}else
a.lastOut={"Paste failed: "..tostring(e or"unknown"),b.error}end;a.clipboard=nil else local c,d=j.selPath(a)if not c then
a.lastOut={"Select a file or folder to copy",b.warning}return end
if not j.canRead(a,c)then return end;a.clipboard={path=c,name=d.name}
a.lastOut={"Marked: "..
d.name.."  -- navigate & F5 to paste",b.highlight}end end
function k.doMove(a,b,c)local e=a.T
if not b then b,c=j.selPath(a)if not b or c.dir then
a.lastOut={"Select a file to move",e.warning}return end end;if not j.canWrite(a,b)then return end
local f=m.promptInput(a,"Move to: ",60)if not f or#f==0 then a.lastOut={l,e.dim}return end
local d=j.resolvePath(a,f)if a.F.isDirectory(d)then d=a.F.join(d,c.name)end;if not
j.canWrite(a,d)then return end;local g,h=n(a,b,d,true)
j.refreshBrowser(a)
if g then
a.lastOut={"Moved: "..c.name.." -> "..d,e.highlight}elseif g==nil then a.lastOut={l,e.dim}else
a.lastOut={"Move failed: "..tostring(h),e.error}end end
function k.doDelete(a,b,c)local d=a.T;j.clearFailure(a)
if not b then b,c=j.selPath(a)if not b then
a.lastOut={"Nothing selected",d.warning}return end end
if b=="/"then return j.fail(a,"Cannot delete root",nil,o)end;if not j.canWrite(a,b)then return end
local h=b:match("^/tos")or
b:match("^/etc")or b:match("^/var")or
b:match("^/usr")local e
if not h then local t,s=pcall(require,"kernel.trash")if
t and s and s.put and not(s.has and not
s.has(j.sessionOf(a)))then e=s end end
local i=m.confirm(a,"Delete '"..
c.name.."'?\n"..
(e and"It goes to the trash; 'trash restore' brings it back."or
"This cannot be undone."),{title="Delete File",severity="danger",yes="Delete",no="Cancel",default="no"})if not i then a.lastOut={l,d.dim}return end
if e then
local s,u=e.put(b,j.sessionOf(a))
if s and a.F.exists(b)then j.refreshBrowser(a)
j.fail(a,"Not removed: "..
c.name..
" is still there, because its disk would not ".."let it go. A copy is in the trash.",nil,o)return elseif s then j.refreshBrowser(a)local v=j.trashFull(a.F)
a.lastOut={"Trashed: "..
c.name..
" (use 'trash restore' to undo)".. (v and". "..v or""),d.highlight}return end;local t=tostring(u or"unknown reason")
if not
t:find("no trash",1,true)then
j.fail(a,"Not trashed: "..
t.." — still there; use  rm --hard  to force  [E-304 ERR_TRASH_REFUSED]",nil,o)return end end;local f,g=a.F.remove(b)if f and a.F.exists(b)then
f,g=false,c.name.." is still there"end;j.refreshBrowser(a)if f then
a.lastOut={"Deleted: "..c.name,d.highlight}else
j.fail(a,"Delete failed: "..tostring(g or"is the directory non-empty?"),
nil,o)end end
function k.doMkdir(a)local c=a.T
if not j.canWrite(a,a.browser.path)then return end;local b=m.promptInput(a,"New directory name: ",40)if
not b or#b==0 then a.lastOut={l,c.dim}return end
local d,e=a.F.makeDirectory(a.F.join(a.browser.path,b))
if d then j.refreshBrowser(a)
a.lastOut={"Created: "..b,c.highlight}else
a.lastOut={"Could not create "..b..
": "..tostring(e or"the disk refused"),c.error}end end
function k.doRename(a,b,c)local d=a.T
if not b then b,c=j.selPath(a)if not b then
a.lastOut={"Nothing selected",d.warning}return end end;if not j.canWrite(a,b)then return end
local e=m.promptInput(a,"Rename to: ",60)if not e or#e==0 then a.lastOut={l,d.dim}return end
local f=a.F.join(a.browser.path,e)if f==b then a.lastOut={l,d.dim}return end;if not j.canWrite(a,f)then
return end;local g,h=n(a,b,f,true)j.refreshBrowser(a)
if g then
a.lastOut={
"Renamed: "..c.name.." -> "..e,d.highlight}elseif g==nil then a.lastOut={l,d.dim}else
a.lastOut={"Rename failed: "..tostring(h),d.error}end end
function k.doNewFile(a)local c=a.T
if not j.canWrite(a,a.browser.path)then return end;local b=m.promptInput(a,"New file name: ",40)if not b or#b==0 then
a.lastOut={l,c.dim}return end
local d=a.F.join(a.browser.path,b)if a.F.exists(d)then
a.lastOut={"There is already a file called "..b..". It was not changed.",c.warning}return end
local e,f=a.F.writeFile(d,"")
if e then j.refreshBrowser(a)
a.lastOut={"Created: "..b,c.highlight}else
a.lastOut={"Could not create "..b..
": "..tostring(f or"the disk refused"),c.error}end end;return k