local x="shell.panels.helpers"
local t=require("shell.panels.textcol")local n={}n.VERSION=1;n.FILE=".desktop.cfg"n.SYSTEM="/etc/desktop.cfg"
n.NAME_MAX=24;n.RUN_MAX=200;n.PLACES=240;n.SHORTCUTS=32;n.PLAIN="◆"
n.SIGNS={"◆","●","■","▲","►","○","□","♦","♥","♠","♣","♪","☼","☺","⌂","§","¶","≡","▓","»","@","#","$","%","&","*","+","!","?"}local y,z,u=128,96,8192
local function o(a,b)
if type(a)~="string"or#a>b*4 then return nil end;a=a:match("^%s*(.-)%s*$")if a==""or a:find("%c")or
t.cells(a)>b then return nil end;return a end;local function q(a,b)
if type(a)=="number"and a>=1 and a<=b and
a==math.floor(a)then return math.floor(a)end end
function n.clean(a)a=
type(a)=="table"and a or{}
local b={tiles={},newer=type(a.version)=="number"and
a.version>n.VERSION or nil}
local d=type(a.grid)=="table"and a.grid or{}local e,f=q(d[1],40),q(d[2],40)if e and f then b.grid={e,f}end
local g,c={},0
local h=type(a.tiles)=="table"and a.tiles or{}
for j=1,math.min(#h,y)do local i=h[j]
if type(i)=="table"then local k=o(i.id,64)local m=k and
tonumber(k:match("^sc:(%d+)$"))
local l={id=k,at=q(i.at,n.PLACES),name=o(i.name,n.NAME_MAX),sign=o(i.sign,1),hidden=
i.hidden==true or nil}if m or not k then l.run=o(i.run,n.RUN_MAX)if not(l.run and l.name)then l=
nil end end;if m and m>c then
c=m end;if l and not(k and g[k])then if k then g[k]=true end;b.tiles[
#b.tiles+1]=l end end end
for j,i in ipairs(b.tiles)do if not i.id then c=c+1;i.id="sc:"..c end end;return b end
function n.encode(a)local c=require("kernel.serialize").compact
local b={
"return {\n  version = "..n.VERSION..","}if a.grid then
b[#b+1]=string.format("  grid = { %d, %d },",a.grid[1],a.grid[2])end;b[#b+1]="  tiles = {"for e,d in
ipairs(a.tiles)do b[#b+1]="    "..c(d)..","end
b[#b+1]="  },\n}\n"return table.concat(b,"\n")end
function n.arrange(a,c,b)local A,B,d={},{},{}for F,E in ipairs(a.tiles)do A[E.id]=E;B[E]=F end
local function C()
for F,E in
ipairs(a.tiles)do if E.run then
d[#d+1]={id=E.id,label=E.name,glyph=n.PLAIN,cmd=E.run,hint=E.run,shortcut=true}end end end;local k=false
for F,E in ipairs(c)do if E.pkg and not k then k=true;C()end;d[#d+1]=E end;if not k then C()end;local l,h,i,e,f={},{},{},{},0
for F,E in ipairs(d)do local G=A[E.id]E.was,E.sign0=E.was or E.label,
E.sign0 or E.glyph;E.label,E.glyph=G and G.name or E.was,
G and G.sign or E.sign0
if G and G.hidden then l[#l+1]=E elseif
G and G.at then h[#h+1]={E,G.at,B[G]}else i[#i+1]=E end end
table.sort(h,function(E,F)if E[2]~=F[2]then return E[2]<F[2]end;return E[3]<F[3]end)local m=0
for F,E in ipairs(h)do if e[E[2]]then m=m+1;table.insert(i,m,E[1])else
e[E[2]]=E[1]f=math.max(f,E[2])end end;local g=1
for F,E in ipairs(i)do while e[g]do g=g+1 end;e[g]=E;f=math.max(f,g)end
local D=b and a.grid and b[1]==a.grid[1]and b[2]==a.grid[2]local j={}for E=1,f do local F=e[E]
if F then j[#j+1]=F;F.place,F.at=E,D and E or#j end end;return j,l end
local function p(a,b)for d,c in ipairs(a.tiles)do if c.id==b then return c,d end end end;n.entry=p;local function r(a,b)local c=p(a,b)
if not c then c={id=b}a.tiles[#a.tiles+1]=c end;return c end
function n.move(b,d,c,e,a)
local f=n.arrange(b,d,c)local g;for k,l in ipairs(f)do if l.id==e then g=k end end;if not g then return nil,
"that tile is not on the Desktop"end;local i,j=f[g],nil;local h={}
if c then if not
q(a,n.PLACES)then
return nil,"a place is a number from 1 to "..n.PLACES end;local k=i.at
for m,l in ipairs(f)do local A=l.at;if l==i then A=a elseif A==a then
A=k;j=l end;r(b,l.id).at=A;h[A]=l.id end;b.grid={c[1],c[2]}else local k={}for l,m in ipairs(f)do k[l]=m.place end;a=math.floor(math.max(1,math.min(
#f,a)))
table.insert(f,a,table.remove(f,g))
for l,m in ipairs(f)do r(b,m.id).at=k[l]h[k[l]]=m.id end end;for l,k in ipairs(b.tiles)do
if k.at and h[k.at]and h[k.at]~=k.id then k.at=nil end end;n.tidy(b,f)return i,a,j end
function n.tidy(a,b)for f=#a.tiles,1,-1 do local g=a.tiles[f]
if not
(g.at or g.name or g.sign or g.hidden)then table.remove(a.tiles,f)end end
if not b then return end;local e={}for g,f in ipairs(b)do e[f.id]=true end;local c,d=1,#a.tiles-z
while
d>0 and a.tiles[c]do local f=a.tiles[c]if f.run or e[f.id]then c=c+1 else
table.remove(a.tiles,c)d=d-1 end end end;function n.hide(a,b)r(a,b).hidden=true;return true end
function n.show(a,b)local c=p(a,b)
if not(
c and c.hidden)then return nil,"that tile is not hidden"end;c.hidden=nil;n.tidy(a)return true end
function n.check(a,b,c,d)local e,f,g=o(a,n.NAME_MAX),o(b,1),o(c,n.RUN_MAX)
if not e and
tostring(a or""):find("%S")then return nil,
"a name is up to "..n.NAME_MAX.." characters",1 end;if not f and tostring(b or""):find("%S")then return nil,
"a sign is one character",3 end
if d then if not e then return nil,
"it needs a name",1 end;if not g then
return nil,

tostring(c or""):find("%S")and"a command is up to "..n.RUN_MAX.." characters"or"it needs a command to run",2 end end;return{name=e,sign=f,run=g}end;local function s(a,b,c)
for e,d in ipairs(a.tiles)do if
d.run and d.id~=c and d.name:lower()==b:lower()then return true end end end
local function v(a)local b,c=0,0
for e,d in
ipairs(a.tiles)do if d.run then b=b+1
c=math.max(c,tonumber(d.id:match("%d+$"))or 0)end end;return"sc:".. (c+1),b end
function n.add(a,b,c,d)local e,g,h=n.check(b,c,d,true)if not e then return nil,g,h end;local i,f=v(a)
if f>=
n.SHORTCUTS then return nil,
"there are "..f.." shortcuts, which is the most: delete one"end;if s(a,e.name)then
return nil,"there is a shortcut '"..e.name.."' already",1 end;e.id=i
a.tiles[#a.tiles+1]=e;return e end
function n.edit(a,b,c,d,e)local f=p(a,b)local h=b:find("^sc:")~=nil;if h and not f then
return nil,"that shortcut is gone"end
local g,i,j=n.check(c,d,e or h and f.run,h)if not g then return nil,i,j end
if h and s(a,g.name,b)then return nil,"there is a shortcut '"..
g.name.."' already",1 end;f=r(a,b)f.name,f.sign=g.name,g.sign;if h then f.run=g.run end;n.tidy(a)return
true end
function n.remove(a,b)local c,d=p(a,b)if not(c and c.run)then
return nil,"only a shortcut can be deleted: hide this one"end
table.remove(a.tiles,d)return c end
function n.find(b,a)local d=tostring(a or""):lower()if d==""then
return nil,"which tile?"end;local function e(g)local h,i=nil,0
for k,j in ipairs(b)do if g(j)then h=h or j;i=i+1 end end;return h,i end
local f,c=e(function(g)return
g.label:lower()==d end)if c==0 then
f,c=e(function(g)
return g.id:lower()==d or g.was:lower()==d end)end;if c==0 and tonumber(d)then
f,c=e(function(g)return g.at==
tonumber(d)end)end;if c==0 then
f,c=e(function(g)return
g.label:lower():sub(1,#d)==d end)end;if c==1 then return f end
if c==0 then return nil,"there is no tile '"..
tostring(a).."'"end;return nil,
c.." tiles go by '"..tostring(a).."': give its number"end
function n.nameFor(a)local b=t.slice(a,1,n.NAME_MAX)if b~=a then
b=b:match("^(.+)%s%S*$")or b end;return b end;function n.lastCommand(a)
for b=# (a or{}),1,-1 do local c=a[b]:match("^%s*(.-)%s*$")if c~=""and
c:match("^%S+")~="desktop"then return c end end end
local function w(b,a)if

b:byte(a)~=123 or(a>1 and b:byte(a-1)==36)then return nil end
if#
b:sub(1,a-1):match("\\*$")%2 ==1 then return nil end;local d=b:find("}",a,true)local c=d and b:sub(a+1,d-1)return
c and
c:find("%S")and not c:find("{",1,true)and c or nil end
function n.questions(a)local c,d,b={},{},1
while true do b=a:find("{",b,true)if not b then return c end
local e=w(a,b)if e and not d[e]then d[e]=true;c[#c+1]=e end;b=b+1 end end
function n.word(a,b)if not a:find("{",1,true)then return b(a)end;return'"'..
a:gsub('[\\"${]',"\\%0")..'"'end
function n.fill(a,b,c)local f,d,e={},1,nil
while d<=#a do local g=w(a,d)
if g and b[g]then f[#f+1]=(e or"")..
c(b[g]).. (e or"")d=d+#g+2 else local h=a:sub(d,d)if h==e then e=nil elseif not e and(h==
"'"or h=='"')then e=h elseif e~="'"and h=="\\"then
h=a:sub(d,d+1)end;f[#f+1]=h;d=d+#h end end;return table.concat(f)end
function n.read(a)local d=require(x)local b=d.homeOf(a).."/"..n.FILE
if
d.liveTier(a)<1 or not a.F.exists(b)then b=n.SYSTEM end;local e,c
local h,f=pcall(function()return a.F.exists(b)and a.F.size(b)end)
if h and f and f>u then c="it is over 8 KB"else e,c=d.loadOwnList(a,b)end;local g=n.clean(e)if g.newer then c="a newer TOS wrote it"end
return g,c and
b~=n.SYSTEM and b..": "..c or nil,b end
function n.write(a,b)local c=require(x)if c.liveTier(a)<1 then
return nil,"a guest has no folder to keep it in"end;local d=n.encode(b)
if#d>u then return nil,
"that is more than ~/"..
n.FILE.." can hold (8 KB): delete a shortcut"end
local e,f=a.F.writeFileAtomic(c.homeOf(a).."/"..n.FILE,d)if not e then return nil,
"not saved: "..tostring(f or"the write was refused")end
return true end
function n.change(a,b)local d,e=n.read(a)if e then
return nil,e..". 'desktop reset' starts it over"end;local c=table.pack(b(d))if not c[1]then return nil,c[2],
c[3]end;local f,g=n.write(a,d)
if not f then return nil,g end;return table.unpack(c,1,c.n)end
function n.publish(a,b)local c,d
if b then
c,d=a.F.writeFileAtomic(n.SYSTEM,n.encode(b))elseif not a.F.exists(n.SYSTEM)then
return nil,"there is no "..n.SYSTEM else c,d=a.F.remove(n.SYSTEM)end;if c then return true end;return nil,"not saved: "..
tostring(d or"the write was refused")end
function n.reset(a,b)local c=require(x)if c.liveTier(a)<1 then
return nil,"a guest has no Desktop of their own"end
local d=c.homeOf(a).."/"..n.FILE;if not a.F.exists(d)then return true end
if b then local i=n.read(a)
local g=n.clean(
a.F.exists(n.SYSTEM)and c.loadOwnList(a,n.SYSTEM)or nil)local h=false
for k,j in ipairs(i.tiles)do if j.run and not s(g,j.name)then h=true
g.tiles[#g.tiles+1]={id=v(g),name=j.name,sign=j.sign,run=j.run}end end;if h then return n.write(a,g)end end;local e,f=a.F.remove(d)
if not e then return nil,"not reset: "..
tostring(f or"the file cannot be removed")end;return true end;return n