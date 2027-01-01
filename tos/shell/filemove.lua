local s,t=". Nothing was ","exists"local n={}local function p(a)
return a:match("([^/]+)/*$")or a end
local function q(a)local b=a:match("^(.*)/[^/]+/*$")return(b==nil or b==
"")and"/"or b end
local function o(b,a)local d={}local e,c=b.list(a)for g,f in ipairs(e or{})do
d[(tostring(f):gsub("/$",""))]=true end;if not e or c then
c=p(a).." could not be listed: "..
tostring(c or"no answer")end;return d,c end
function n.same(e,c,d)c,d=e.normalize(c),e.normalize(d)if c==d then return true end
if
not c or not d or c:lower()~=d:lower()then return false end
if not(e.exists(c)and e.exists(d))then return false end;local a=""local b=d:gmatch("[^/]+")
for f in c:gmatch("[^/]+")do local g=b()if f~=g then
local h=o(e,a==""and"/"or a)return not(h[f]and h[g])end;a=a..
"/"..f end;return true end
local function y(a,b)local c=a.open(b,"r")if not c then return nil end;local d=0;while true do local e=c:read(4096)if
not e or e==""then break end;d=d+#e end
c:close()return d end
local function u(c,a,b)b=b or{}
if c.isDirectory(a)then b[a]=0
for d in pairs(o(c,a))do u(c,c.join(a,d),b)end else b[a]=c.size(a)or 0 end;return b end
local function r(a,b,c,d,e)if d and not e and not d[b]then return true end;if
not a.exists(c)then return false,"the copy is not there"end
if
a.isDirectory(b)then
if not a.isDirectory(c)then return false,"the copy is not a folder"end;local j,i=o(a,b)if i then return false,i end
for k in pairs(j)do
local l,m=r(a,a.join(b,k),a.join(c,k),d,e)if not l then return false,m end end;return true end;local h,f=a.size(b)or 0,a.size(c)or 0
local g=d and d[b]or h;if f<math.max(g,h)then f=y(a,c)or f end
if
e and f>=g and f<h then return false,p(b).." changed while it was being moved"end;if f<g then
return false,string.format("only %d of %d bytes of %s fitted",f,g,p(b))end;return true end;local function v(a,b)
for c=1,99 do local d=b..".tos"..c;if not a.exists(d)then return d end end end
local function z(a,b,c)local d=v(a,b)if not d then return false,
"no spare name in that folder"end
local e,f=a.rename(b,d)if not e or not a.exists(d)then return false,
tostring(f or"the disk refused the rename")end
e,f=a.rename(d,c)if e and a.exists(c)then return true end;a.rename(d,b)if
a.exists(b)then
return false,tostring(f or"the disk refused the new name")end;return false,
"the disk refused the new name, and the file is now "..d end
local function w(a,b,c)if not a.isDirectory(b)then return a.copy(b,c)end
local g,f=o(a,b)if f then return false,f end;local e,d=a.makeDirectory(c)if not e and
not a.isDirectory(c)then return false,d end
for h in pairs(g)do
local i=a.join(b,h)e,d=w(a,i,a.join(c,h))
if not e then return false,
a.isDirectory(i)and d or h..": "..tostring(d or
"the copy failed")end end;return true end
local function x(a,b,c,d)local g=u(a,b)local e,f=w(a,b,c)if e then e,f=r(a,b,c,g,d)end
if e then return true end;a.remove(c)
return false,tostring(f or"the copy failed")end
function n.put(a,c,b,d)d=d or{}local e=d.move and"moved"or"copied"
if
not a.exists(c)then return false,"No such file: "..c,"missing"end
if n.same(a,c,b)then if
d.move and a.normalize(c)~=a.normalize(b)then return z(a,c,b)end;return false,
p(c).." is already there: that is the same file.","same"end;local f=a.isDirectory(c)
if f then local j,i=false,q(b)while i~="/"do
if n.same(a,c,i)then j=true end;i=q(i)end
if j or a.normalize(c)=="/"then return false,
"A folder cannot be "..e.." into itself.","inside"end end;local g=q(b)if not a.isDirectory(g)then
return false,"No such directory: "..g,"missing"end;local h=a.exists(b)
if h then
if not d.force then return false,
"Already exists: "..b..s..e..".",t end
if a.isDirectory(b)and not f then return false,
"There is a folder called "..b..s..e..".",t elseif f and not a.isDirectory(b)then return false,
"There is a file called "..b..s..e..".",t elseif f and d.move then
return
false,"There is already a folder called "..b..". Nothing was moved.",t end end
if f and h then local j,k,i={},0,nil;local m,l=o(a,c)if l then k,i=1,l end
for A in pairs(m)do j[#j+1]=A end;table.sort(j)
for B,A in ipairs(j)do
local C,D=n.put(a,a.join(c,A),a.join(b,A),{force=true})if not C then k,i=k+1,i or tostring(D)end end;if k==0 then return true end
if i:find("^Not all of it was copied: ")then return false,i end;return false,"Not all of it was copied: "..i end
if h then local k=v(a,b)
if not k then return false,"No spare name in "..g end;local i,j=x(a,c,k,d.move)
if i then i,j=a.remove(b)
if i==false or a.exists(b)then
a.remove(k)return false,"Could not replace "..
b..": "..tostring(j or"the disk refused")end;local l=not a.exists(c)if
not a.rename(k,b)or not a.exists(b)then
return false,"The new file is complete, but is called "..k end;if l then return true end elseif
j:find("ERR_PATH_PROTECTED",1,true)and a.writeFileAtomic then local l=a.readFile(c)if not l then return false,
"Cannot read "..c end;i,j=a.writeFileAtomic(b,l)if
i then i,j=r(a,c,b)end;if not i then return false,
"Could not replace "..b..": "..tostring(j)end else return false,j..". "..b..
" is unchanged."end else
if d.move and a.rename(c,b)and a.exists(b)and
not a.exists(c)then return true end
if a.exists(b)then return false,
"The disk moved only part of it. Look at both "..c.." and "..b.."."end;local i,j=x(a,c,b,d.move)
if not i then return false,j..s..e.."."end end
if d.move then local i,j=a.remove(c)
if i==false or a.exists(c)then return false,
"Copied to "..b..

", but the original could not be removed: "..tostring(j or"it is still there")end end;return true end;return n