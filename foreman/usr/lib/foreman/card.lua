local i={}local g="TAUTH2\0"local k,h=200,64
local function j(b,a)local d,c={},a
while c>0 do local f,e=pcall(b.read,c)if not f or
type(e)~="string"or e==""then break end;d[
#d+1]=e;c=c-#e end;return table.concat(d),a-c end
local function l(a,b,c)local o,p=pcall(a.isReady)if not o or not p then return nil end
local q,f=pcall(a.getState)
if q and type(f)=="string"and f~="STOPPED"then return nil end;local m=tonumber(a.getSize())or 0
if m<#g+6+h then return nil end
local r=- (tonumber(a.seek(-m))or 0)local d,e=j(a,#g+6)local n
if#d==#g+6 and d:sub(1,#g)==g then local s=
d:byte(#g+5)|d:byte(#g+6)<<8
if s<=k then local t,u=j(a,s+h)e=e+
u
if#t==s+h then local v,w=d..t:sub(1,s),t:sub(s+1)
n={label=t:sub(1,s):gsub("%c"," "),id=b.hash(
"foreman card\0"..v..w),valid=c~=nil and b.ctEquals(b.hmac(c,v),w)}end end end;a.seek(r-e)return n end
function i.all(a)local b={}for c in a.component.list("tape_drive")do
local e=a.component.proxy(c)local f,d=pcall(l,e,a.crypto,a.secret)
if f and d then b[#b+1]=d end end
return b end;return i