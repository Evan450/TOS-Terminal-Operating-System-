local h="string"local f={}local i={http=80,https=443}local j=2048;local function g(a)return
(a:gsub("%%(%x%x)",function(b)return
"%"..b:upper()end))end
function f.canonical(a,b)b=
b or{http=true,https=true}if type(a)~=h or a==""then return nil,
"bad_url: empty"end
if#a>j then return nil,"bad_url: too long"end
if a:find("[%c%s]")then return nil,"bad_url: spaces or control characters"end;local e,n=a:match("^(%a[%w+.-]*)://(.*)$")if not e then
return nil,"bad_url: no scheme"end;e=e:lower()if not b[e]then
return nil,"scheme_not_allowed: "..e end;n=n:gsub("#.*$","")
local l,o=n:match("^([^/?]*)(.*)$")if l==""then return nil,"bad_url: no host"end;if l:find("@",1,true)then return nil,
"bad_url: credentials in the URL"end
local c,d=l:match("^([^:]+):(%d+)$")if not c then if l:find(":",1,true)then return nil,"bad_url: bad port"end
c=l end;c=c:lower()
if not
c:match("^[%w][%w%.%-]*$")or c:find("..",1,true)or
c:sub(-1)=="-"then return nil,"bad_url: bad host"end;c=c:gsub("%.$","")d=d and tonumber(d)or nil
if d and(d<1 or d>
65535)then return nil,"bad_url: bad port"end;if d==i[e]then d=nil end;local k,m=o:match("^([^?]*)%??(.*)$")local p=
o:find("?",1,true)~=nil;if k==""then k="/"end;k=g(k)m=g(m or"")local q=e..
"://"..c.. (d and(
":"..d)or"")..
k.. (p and("?"..m)or"")return
{key=q,scheme=e,host=c,port=d,path=k,query=p and m or nil}end
function f.allowed(a,b)
if type(a)~=h or a==""or type(b)~="table"then return false end;a=a:lower()
for d,c in ipairs(b)do
if type(c)==h then local k=c:lower()if k:sub(1,2)=="*."then
local e=k:sub(2)
if#e>1 and#a>#e and a:sub(-#e)==e then return true end elseif k==a then return true end end end;return false end;return f