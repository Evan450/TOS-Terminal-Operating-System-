local i="/etc/webproxy.cfg"local j="/var/webproxy.status"
local l={trusted=true,known=true,unknown=true}
local function k(a)local d,b=pcall(require,"serialization")if not(
d and type(b)=="table"and b.unserialize)then
return nil end;local e,c=pcall(b.unserialize,a)
return e and
type(c)=="table"and c or nil end
local function m(a,b)local e,c=pcall(require,"compat.term")
if
not e or type(c)~="table"or type(c.read)~="function"then return nil end;a(b,0xFFFF55)local f,d=pcall(c.read)return

(f and type(d)=="string")and d:gsub("[\r\n]+$","")or nil end
local function n(a)
local c=fs and fs.exists and fs.exists(j)and fs.readFile(j)local b=c and k(c)
if not b then
a("webproxyd has not run on this machine (no "..j..").",0xAAAAAA)a("  service start webproxyd",0xFFFFFF)return end
a(string.format("webproxyd: %s",b.running and"running"or"stopped"),
b.running and 0x55FF55 or 0xAAAAAA)
a(string.format("  internet card   %s",b.has_card and"yes"or"NO: serving the cache only"),0xFFFFFF)
a(string.format("  allowed hosts   %d%s",b.allow_count or 0,
(b.allow_count or 0)==0 and"  (no fetch is served: edit "..i..")"or""),0xFFFFFF)
a(string.format("  cache           %d page(s), %d of %d KB",b.cache_entries or 0,math.floor(
(b.cache_used or 0)/1024),math.floor((b.cache_max or 0)/1024)),0xFFFFFF)
if b.public then
a("  cache readable  by ANYONE IN RANGE: PUBLIC CACHE",0xFF5555)else
a("  cache readable  by "..tostring(b.cache_read_trust).." peers and up",0xFFFFFF)end end
local function o(a,b)a=a and a:lower()if not l[a]then
b("Usage: webproxy trust <trusted|known|unknown>",0xFF6600)return end;local c=fs and fs.exists(i)and
fs.readFile(i)if not c then
b("No "..
i..": install the webproxy package first.",0xFF5555)return end
local h=(k(c)or{}).cache_read_trust;if h==a then
b("cache_read_trust is already "..a..".",0xAAAAAA)return end
if a=="unknown"then
b("This serves every page this proxy has fetched to ANY machine in radio",0xFF5555)
b("range, trusted or not. Nothing on this screen will look different.",0xFF5555)local s=m(b,"Type 'public' to make the cache public:")if s~=
"public"then b("Not changed.",0xAAAAAA)return end end;local d='cache_read_trust = "'..a..'",'
local e,f=c:gsub('cache_read_trust%s*=%s*"[%a]*"%s*,?',d,1)if f==0 then e,f=c:gsub("{","{\n  "..d,1)end
local q,r=fs.writeFile(i,e)if not q then
b("Cannot write "..
i..": "..tostring(r).." (admin only).",0xFF5555)return end
local g=k(fs.readFile(i)or"")if not g or g.cache_read_trust~=a then
b("The edit did not take: "..i.." no longer reads as "..
a..". Restore it by hand.",0xFF5555)return end
b(
"cache_read_trust is now "..a..". Apply it with:",0x55FF55)b("  service restart webproxyd",0xFFFFFF)end
local function p(b,a)
local c=b and b[1]and tostring(b[1]):lower()or"status"if c=="status"then return n(a)end
if c=="trust"then return o(b[2],a)end
a("webproxy — the fetch proxy (browser-spec §3)",0xFFFF55)
a("  webproxy status                         what the proxy reports",0xFFFFFF)
a("  webproxy trust <trusted|known|unknown>  who may read its cache",0xFFFFFF)
a("The allowlist is "..i.."'s allow_hosts, edited by hand.",0xAAAAAA)end;return{commands={webproxy=p}}