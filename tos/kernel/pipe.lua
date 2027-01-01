local g,h="^%s*(.-)%s*$","string"local e={}
local function f()
local a=package.loaded["kernel.process"]if a and type(a.inProcess)=="function"then
return a.inProcess()end
return
(coroutine.isyieldable and coroutine.isyieldable())and true or false end
function e.create()local i={}local a=1;local b=0;local d=false;local l=64*1024;local c=0;local function j()return a>b end
local function k()if a>b then return
nil end;local q=i[a]i[a]=nil;a=a+1;if type(q)==h then
c=math.max(0,c-#q)end;if a>b then a=1;b=0 end;return q end
local function m(q)b=b+1;i[b]=q;if type(q)==h then c=c+#q end end
local function n(q)a=a-1;i[a]=q;if type(q)==h then c=c+#q end end
local o={read=function(q,r)
while j()and not d do if f()then coroutine.yield()else return nil end end;return k()end,readLine=function(q)local r={}
while true do
while
j()and not d do if f()then coroutine.yield()else
if#r>0 then return table.concat(r)end;return nil end end
if j()then if#r>0 then return table.concat(r)end;return nil end;local s=k()local t=s:find("\n",1,true)if t then r[#r+1]=s:sub(1,t-1)if t<#s then n(s:sub(
t+1))end;return table.concat(r)else
r[#r+1]=s end end end,close=function(q)
d=true end}
local p={write=function(r,q)if d then return false end;local t=tostring(q)
if c+#t>l then return false,"pipe full"end;m(t)return true end,close=function(q)
d=true end}return o,p end
function e.parse(a)local c={}local b={}local i=false;local d=nil;local j=false
for m=1,#a do local n=a:sub(m,m)
if j or
n=="\\"and d~="'"then b[#b+1]=n;j=not j elseif i then b[#b+1]=n;if n==d then i,d=false,nil end elseif n==
'"'or n=="'"then i=true;d=n;b[#b+1]=n elseif n=="|"then
c[#c+1]=table.concat(b)b={}else b[#b+1]=n end end;if#b>0 then c[#c+1]=table.concat(b)end
local function l(m)local p,o=false,nil
local n=1
while n<=#m do local q=m:sub(n,n)
if q=="\\"and o~="'"then n=n+2 elseif p then
if q==o then p,o=false,nil end;n=n+1 elseif q=='"'or q=="'"then p=true;o=q;n=n+1 elseif
q==">"and m:sub(n+1,n+1)==">"then return n,">>"elseif q==">"then return n,">"elseif q=="<"then return n,"<"else n=n+1 end end;return nil end;local k={}
for m,n in ipairs(c)do local o=n;local p=nil;local q=nil
while true do local t,r=l(o)if not t then break end
local w=o:sub(1,t-1)local u=o:sub(t+#r):match(g)or""local s=
u:match("^(%S+)")or""
local v=u:sub(#s+1):match(g)or""
if r==">>"then p={type="file",path=s,append=true}elseif r==">"then
p={type="file",path=s,append=false}elseif r=="<"then q={type="file",path=s}end;o=w.. (v~=""and(" "..v)or"")end;if m>1 and not q then q={type="pipe",index=m-1}end;if
m<#c and not p then p={type="pipe",index=m+1}end
k[#k+1]={cmd=o:match(g),stdin=q,stdout=p}end;return k end;return e