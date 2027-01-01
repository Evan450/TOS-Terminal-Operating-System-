local t,u=".tos-tmp","shell.panels.helpers"
local o,p=require("computer"),require("component")local m={}m.LOG,m.OFF,m.CFG="/.helper.log","/.helper.off","/.helper.cfg"
m.MOST=24*1024;function m.home(a)return require(u).homeOf(a)end
local v={"pass","secret","token","vault","keychain","trust","crypt","tape-auth","enroll","usermod","://[^%s/]*@"}local w={export=true,set=true,env=true,alias=true,unalias=true}local q={}
for a in
([[rm rmdir del delete remove trash format wipe erase clean reset flash userdel kill
  reclaim strip overlay uninstall reboot shutdown halt logout exit quit cli tui helper cls clear
  history why sudo desktop umount unmount restore merge forget eject stop disable destroy
  scram]]):gmatch("%S+")do q[a]=true end
local function r(a)local b=a:lower()for d,c in ipairs(v)do
if b:find(c,1,c:sub(1,3)~="://")then return false end end;for c in b:gmatch("[%w_%-]+")do
if q[c]then return false end end;return
not w[b:match("^%s*(%S+)%s+%S")]end
function m.worth(b,a)if#a<2 or#a>160 or a:find("%c")or not r(a)then return
false end;local c=require(u)for d in a:gmatch("[^|&]+")do
local e=c.expandAlias(b,c.splitLine(d))
if#e>0 and not r(table.concat(e," "))then return false end end;return true end;local function s(a)
return a:find("[^%w/._~%-]")and'"'..a..'"'or a end
function m.whole(b,a,c)local d=m.home(b)
local function e(g)
if g==d then return"~"end;return
g:sub(1,#d+1)==d.."/"and"~"..g:sub(#d+1)or g end;if a:match("^cd%s+%S")and not a:find("[&|;]")then return"cd "..
s(e(b.cwd))end
local f=require(u).splitLine((a:gsub("[|&<>]+"," %0 ")))
for g=2,#f do local h=f[g]
if
h:match("^%.%.?/")or h=="."or h==".."or
h~=""and not h:find("^[/~%-&|<>]")and
b.F.exists(b.F.join(c,h))then return"cd "..s(e(c)).." && "..a end end;return a end
function m.spot(a)local b=""
pcall(function()b=o.address():sub(1,4)end)
b=b.."-"..tostring(a.displayIdx or 1)
pcall(function()local d=p.list("navigation",true)()
local c,f,e=p.invoke(d,"getPosition")if c then
b=("%s@%d,%d"):format(b,math.floor(c/32),math.floor(e/32))end end)return b end
function m.clock()local a=_G._TOS and _G._TOS.fs
local b=a and a.hostTime and a.hostTime()if not b then return nil end;return math.floor(b/60),
math.floor(os.time()/60)%1440 end
function m.each(a,b,c)local f=m.home(a)..m.LOG;local g=a.F.exists(f)and a.F.size(f)or
0
local e=g>0 and a.F.open(f,"r")if not e then return end;local h=g>b;if h then e:seek("set",g-b)end;local d=""
while true do
local j=e:read(2048)if not j then break end;d=d..j;local i=1
while true do local k=d:find("\n",i,true)
if not k then break end;if h then h=false else c(d:sub(i,k-1))end;i=k+1 end;d=d:sub(i)if#d>4096 then d=""end end;e:close()end
function m.rewrite(a,c,b)local d=m.home(a)..m.LOG;local f=a.F.open(d..t,"w")if not f then return false,
"cannot write "..d end;local e,g={},true;local function h()
if#e>0 then local j,i=pcall(f.write,f,
table.concat(e,"\n").."\n")g,e=
g and j and i~=nil and i~=false,{}end end
m.each(a,c,function(i)if not b or
b(i)then e[#e+1]=i end;if#e>=20 then h()end end)h()f:close()
if not g then a.F.remove(d..t)return false,"the disk is full"end;a.F.remove(d)return a.F.rename(d..t,d)end
function m.note(a,b,c,d)local e=m.home(a)..m.LOG;if not a.F.exists(e)then m.unwatch(a)return
false end;local f,j=m.clock()
if not f then return false end
local function h(g)return(tostring(g):gsub("%c"," "))end
local i=a.F.appendFile(e,("%d %d %s %s.\t%s\t%s\n"):format(f,j,c or"-",m.spot(a),h(d or a.cwd),h(b)))if i and a.F.size(e)>m.MOST then
pcall(m.rewrite,a,math.floor(m.MOST*3/4))end;return i end
local function x(a,b)b=b:match("^%s*(.-)%s*$")local c=a._helper;if
a._sudo or not m.worth(a,b)then return nil end;local e=a.cwd;local f=c.picked==b;local d=f and c.whole or
m.whole(a,b,e)
local g=f and"p"or not c.prev and"f"or"-"c.picked,c.whole=nil,nil
return
function()if a.lastFailure then
c.failed={line=b,at=o.uptime(),what=a.lastFailure}return end;c.failed=nil
if not f and(b:match("^cd%s")or d==
b)then d=m.whole(a,b,e)end;if m.note(a,d,g,e)then c.prev,c.at=d,o.uptime()end end end;local n={}function m.watch(a)local b=a.displayIdx or 1;if not
(n[b]and n[b].token==a.st)then n[b]={token=a.st}end
a._helper=n[b]a.habit=x end;function m.unwatch(a)a.habit=
nil end;return m