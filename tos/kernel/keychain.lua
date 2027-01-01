local z,v="keychain","no session"local q={}local t=nil;local p=nil;local o=nil;local w=nil;local s=nil
local r=setmetatable({},{__mode="k"})function q.init(a)t=a.vault or require("kernel.vault")
p=a.securefs;o=a.users
w=a.serialize or require("kernel.serialize")s=a.log end
local function u(a)if
not a or a.isKernel or a.isLogin then return nil end
if
not a.home or a.home==""or a.home=="/"then return nil end;return a.home.."/.keychain.vault"end
local function A(a,b)local d=u(a)
if not d or not p or not p.exists(d,a)then return{}end;local c,g=p.readFile(d,a)if not c then return nil,
"the keychain could not be read: "..tostring(g)end;if#c==0 then
return{}end
if not t.isEncrypted(c)then if s then
s.warn(z,"On-disk vault for "..
a.user.." is malformed; ignoring")end;return nil,"keychain file malformed"end;local e,h=t.decrypt(c,b)if not e then return nil,h end
local i,f=pcall(w.decode,e,{maxBytes=65536})if not i or type(f)~="table"then
return nil,"keychain decoded but isn't a table"end;return f end
local function x(a,b,c)local d=u(a)if not d or not p then return false,"no path"end
local e=w.encode(b)
if#e>32768 then return false,"keychain too large (max 32 KB)"end;local f,g=t.encrypt(e,c,{requireStrong=true})if not f then return false,"encrypt failed: "..
tostring(g)end
return(
p.writeFileAtomic or p.writeFile)(d,f,a)end
function q.exists(a)
a=a or(o and o.currentSession())or nil;local b=u(a)
if not b or not p or not p.exists(b,a)then return false end
return# (p.readFile(b,a)or"?")>0 end
function q.unlock(b,a)
a=a or(o and o.currentSession())or nil;if not a then return false,v end;if not t or not p then
return false,"keychain not initialized"end;local c,d=A(a,b)if not c then return false,d end
r[a]={master=b,slots=c}
if s then s.info(z,"Unlocked for "..a.user)end;return true end
function q.lock(a)
a=a or(o and o.currentSession())or nil;if not a then return end
if r[a]then local b=r[a]if b.slots then
for c in pairs(b.slots)do b.slots[c]=nil end end;b.master=nil;r[a]=nil end
if s then s.info(z,"Locked for "..a.user)end end
function q.isUnlocked(a)
a=a or(o and o.currentSession())or nil;if not a then return false end;return r[a]~=nil end
local function y(a)if not r[a]then return nil,"keychain locked"end;return r[a]end
local function B(a,b,c)for d,e in pairs(r)do
if type(d)=="table"and d.user==a then e.slots[b]=c end end end
function q.set(a,c,b)if type(a)~="string"or type(c)~="string"then return false,
"name and passphrase must be strings"end;if not
a:match("^[%w_%-%.]+$")or#a>64 then
return false,"name must be alphanum/_/-/. and <= 64 chars"end;if#c>1024 then
return false,"passphrase too long"end;b=
b or(o and o.currentSession())or nil;if not b then return false,v end
local d,e=y(b)if not d then return false,e end;local f=d.slots[a]d.slots[a]=c
local g,h=x(b,d.slots,d.master)if not g then d.slots[a]=f;return false,h end;B(b.user,a,c)if s then
s.info(z,
"Set slot '"..a.."' for "..b.user)end;return true end
function q.get(b,a)
a=a or(o and o.currentSession())or nil;if not a then return nil,v end;local c,e=y(a)if not c then return nil,e end
local d=c.slots[b]if d==nil then return nil,"no such slot"end;return d end
function q.remove(b,a)
a=a or(o and o.currentSession())or nil;if not a then return false,v end;local c,e=y(a)if not c then return false,e end
local d=c.slots[b]if d==nil then
return false,"there is no '"..tostring(b).."' in it"end;c.slots[b]=nil
local f,g=x(a,c.slots,c.master)if not f then c.slots[b]=d;return false,g end;B(a.user,b,nil)
return true end
function q.list(a)
a=a or(o and o.currentSession())or nil;if not a then return{}end;local c=r[a]if not c then return{}end;local b={}for d in pairs(c.slots)do
b[#b+1]=d end;table.sort(b)return b end
function q.rekey(c,b,a)
a=a or(o and o.currentSession())or nil;if not a then return false,v end;if not t or not p then
return false,"keychain not initialized"end;local d=u(a)if
not d or not p.exists(d,a)then return true end;local e,f=A(a,c)if not e then return false,
"rekey: "..tostring(f)end;local g,h=x(a,e,b)if not g then return false,"rekey: "..
tostring(h)end
for i,j in pairs(r)do if
type(i)=="table"and i.user==a.user then j.master=b end end;return true end;return q