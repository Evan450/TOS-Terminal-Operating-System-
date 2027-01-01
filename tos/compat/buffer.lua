local p="closed"local o={}
local function k(a)return#a.readBuf-a.readPos+1 end
local function m(a,b)local c,d=a.stream:read(b or 4096)if not c then return nil,d end
a.readBuf=
k(a)>0 and a.readBuf:sub(a.readPos)..c or c;a.readPos=1;return true end
local function l(a,b)local c=a.readPos;a.readPos=math.min(c+b,#a.readBuf+1)return a.readBuf:sub(c,
c+b-1)end
local function n(a,b)local c=0
while true do local f,g=a.readBuf,a.readPos;local d=f:find("\n",g+c,true)
local e=f:find("\r",g+c,true)if e and d and e>d then e=nil end
if d or(e and e<#f)then d=e or d
local j=(e and
f:byte(d+1)==10)and d+1 or d;a.readPos=j+1;return f:sub(g,b and j or d-1)end;c=e and e-g or#f-g+1;local i,h=m(a)
if not i then if h then return nil,h end;if
k(a)==0 then return nil end;local j=l(a,k(a))if not b and j:byte(-1)==13 then j=j:sub(1,
-2)end;return j end end end
local function q(a)
while true do local c=a.readBuf:find("%S",a.readPos)
if c then a.readPos=c;break end;a.readBuf,a.readPos="",1;local d,e=m(a,256)if not d then return nil,e end end;local b=0
while true do if b==k(a)then local d,c=m(a,256)
if not d then if c then return nil,c end;break end end;if
not tonumber(
a.readBuf:sub(a.readPos,a.readPos+b).."0")then break end;b=b+1 end;return tonumber(l(a,b))end
local function r(a)local b={l(a,k(a))}
while true do local c,d=a.stream:read(4096)if not c then
if d then return nil,d end;return table.concat(b)end;b[#b+1]=c end end
local function s(a,b)b=math.max(b,0)local c,d,e=nil,k(a),nil
while d<math.max(b,1)do local f;f,e=a.stream:read(math.max(
b-d,1))if not f then break end
c=c or{l(a,d)}c[#c+1]=f;d=d+#f end;if c then a.readBuf,a.readPos=table.concat(c),1 end;if e then
return nil,e end;if d==0 then return nil end;return l(a,b)end
local function t(a,b,c)if type(b)=="number"then return s(a,b)end
local d=b==nil and"l"or
type(b)=="string"and b:match("^%*?(.)")if d=="l"then return n(a,false)end
if d=="L"then return n(a,true)end;if d=="a"then return r(a)end;if d=="n"then return q(a)end
error("bad argument #"..c..
" to 'read' (invalid format)",0)end
function o.new(a,b)local c={mode=a or"r",stream=b,readBuf="",readPos=1,closed=false}
function c:read(...)if
self.closed then return nil,p end;if not self.stream.read then
return nil,"read mode was not enabled for this stream"end;local d=select("#",...)if d==0 then return
n(self,false)end;local e={}for f=1,d do
local g,h=t(self,(select(f,...)),f)
if g==nil then if h then return nil,h end;return table.unpack(e,1,f)end;e[f]=g end;return
table.unpack(e,1,d)end
function c:write(...)if self.closed then return nil,p end;if not self.stream.write then return nil,
"write mode was not enabled for this stream"end
for d=1,select("#",...)
do
local e,f=self.stream:write(tostring((select(d,...))))if e==false or(e==nil and f~=nil)then
return nil,f or"write failed"end end;return self end
function c:lines(...)local d=table.pack(...)
if d.n==0 then return
function()local e,f=self:read()if
e==nil and f~=nil then error(f,2)end;return e end end;return
function()
local e=table.pack(self:read(table.unpack(d,1,d.n)))if e[1]==nil and e[2]~=nil then error(e[2],2)end;return
table.unpack(e,1,e.n)end end
function c:close()if self.closed then return nil,p end;self.closed=true
if self.stream.close then
local d,e=self.stream:close()if d==false or(d==nil and e~=nil)then
return nil,e or"close failed"end end;return true end
function c:seek(d,e)
if not self.stream.seek then return nil,"not seekable"end;d,e=d or"cur",e or 0;if d~="set"and d~="cur"and d~="end"then
error(
"bad argument #1 (set, cur or end expected, got "..tostring(d)..")",2)end;if d=="cur"then
e=e-k(self)end;local f,g=self.stream:seek(d,e)
if not f then return nil,g end;self.readBuf,self.readPos="",1;return f end;function c:flush()return self end;function c:setvbuf()return true end;return c end;return o