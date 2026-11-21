local y=require("component")local F=require("computer")
local G=require("web.render")local v=internet
if
type(v)~="table"or type(v.get)~="function"then local b,a=pcall(require,"internet")v=
(b and type(a)=="table"and
type(a.get)=="function")and a or nil end;local C=256*1024
local function H(a,b,c)local k=y.list and y.list("gpu")()if not k then
a("No GPU found.",0xFF0000)return nil end;local l,d=pcall(y.proxy,k)if not l or not d then
a("Cannot open the GPU.",0xFF0000)return nil end;local f,g=d.getResolution()
if not f or not
g then a("Cannot detect screen size.",0xFF0000)return nil end;if f<b or g<c then
a(string.format("Screen too small: need %dx%d, have %dx%d.",b,c,f,g),0xFF6600)return nil end
local m,i=pcall(d.getDepth)
local e=(m and type(i)=="number")and(i<=1 and 1 or
(i<=4 and 2 or 3))or 1
local j=(e==1)and
{fg=0xFFFFFF,dim=0xFFFFFF,border=0xFFFFFF,title=0xFFFFFF,hi=0xFFFFFF,warn=0xFFFFFF,bg=0x000000}or
{fg=0xFFFFFF,dim=0xAAAAAA,bg=0x000000,border=
e==2 and 0x55FFFF or 0x00FFFF,title=e==2 and 0xFFFF55 or 0xFFFF00,hi=e==2 and 0x55FF55 or 0x00FF00,warn=
e==2 and 0xFF5555 or 0xFF4040}local h={W=f,H=g,tier=e,T=j,gpu=d}function h.set(p,q,r,n,o)
if n then pcall(d.setForeground,n)end;if o then pcall(d.setBackground,o)end
pcall(d.set,p,q,r)end
function h.fill(p,q,r,s,t,n,o)if n then
pcall(d.setForeground,n)end;if o then pcall(d.setBackground,o)end;pcall(d.fill,p,q,r,s,
t or" ")end;function h.clear()h.fill(1,1,f,g," ",j.fg,j.bg)end;return h end
local function z(a,b)a=tostring(a or"")if#a>b then return
a:sub(1,math.max(1,b-1)).."~"end;return a..
string.rep(" ",math.max(0,b-#a))end
local u={ESC=1,ENTER=28,BACK=14,UP=200,DOWN=208,LEFT=203,RIGHT=205,PGUP=201,PGDN=209,HOME=199,END=207,F10=68}local D=17;local x
do local a,b=pcall(require,"shell.keys")x=a and b or nil end
local function A(b,a)if x and x.is then return x.is("quit",b,a)end;return a==u.F10 or b==D or
a==u.ESC end
local function B(a)local b={F.pullSignal(a)}
if b[1]=="key_down"then return b[3],b[4]end;if b[1]=="interrupted"then return D,nil end;return nil,nil end;local w="/etc/web.cfg"
local function E()
if
not(fs and fs.exists and fs.readFile)or not fs.exists(w)then return nil end;local a=fs.readFile(w)or""
local b=a:match('proxy%s*=%s*"([%w%-]+)"')return b end
local function I(a)a=tonumber(a)or 0;if a<90 then return"just now"end
if a<5400 then return math.floor(
a/60+0.5).."m ago"end;if a<129600 then
return math.floor(a/3600+0.5).."h ago"end;return
math.floor(a/86400+0.5).."d ago"end
local function J(a)
if not v then return nil,"this package was not granted the internet capability"end;local f,b=pcall(v.status)
local h=f and b and b.present and b.http and b.enabled
if h then local j,k=v.get(a,{maxBytes=C})if not j then return nil,
tostring(k or"fetch failed")end;return j end;local d=E()
if not d or not v.viaProxy then
local j=f and b and b.reason or"unavailable"
return nil,"no internet card: "..
tostring(j).."; and no proxy set (web proxy list, then web proxy set)"end;local g,i,c=v.viaProxy(d,a,{maxBytes=C})if not g then return nil,
tostring(i or"fetch failed")end
local e="via "..d:sub(1,8)if c and c.cached then
e=e..", cached "..
I(c.age).. (c.stale and" (stale)"or"")end;return g,e end
local function K(a)
a=tostring(a or""):gsub("^%s+",""):gsub("%s+$","")if a==""then return a end
if not a:match("^%a+://")then a="http://"..a end;return a end
local function L(a,b)local d=H(b,40,10)if not d then return end;local e=d.T
local c={url=nil,lines={},links={},status=nil,statusColor=e.fg,scroll=0,hscroll=0,history={}}local g,h=2,d.H-1
local function i(l,m)l=K(l)if l==""then return end
c.status="Loading "..l.." ..."c.statusColor=e.dim;d.fill(1,d.H,d.W,1," ",e.fg,e.bg)d.set(2,d.H,z(c.status,
d.W-2),c.statusColor,e.bg)
local o,p=J(l)local n=o and p or nil;if not o then c.lines,c.links={},{}
c.status="Failed: "..tostring(p)c.statusColor=e.warn;return end
if m and
c.url then c.history[#c.history+1]=c.url end;c.url=l;local q=G.render(o,d.W)c.lines,c.links=q.lines,q.links
c.scroll,c.hscroll=0,0
c.status=n and(l.."  ["..n.."]")or l;c.statusColor=
(n and n:find("stale",1,true))and e.warn or e.dim end
local function f()
d.fill(1,1,d.W,1," ",e.menubar_fg or e.bg,e.title)
d.set(2,1,z("web -- ".. (c.url or"(no page loaded)"),d.W-2),
e.menubar_fg or e.bg,e.title)d.fill(1,g,d.W,h-g+1," ",e.fg,e.bg)local l=h-g+1;local m=math.max(0,#
c.lines-l)if c.scroll>m then c.scroll=m end;if
c.scroll<0 then c.scroll=0 end
for n=0,l-1 do
local o=c.lines[c.scroll+n+1]if o then local p=o:sub(c.hscroll+1,c.hscroll+d.W)
d.set(1,g+n,p,e.fg,e.bg)end end;d.fill(1,d.H,d.W,1," ",e.fg,e.bg)
d.set(2,d.H,z(c.status or"",d.W-2),c.statusColor,e.bg)end
local function k(l)d.fill(1,d.H,d.W,1," ",e.fg,e.bg)
d.set(2,d.H,l,e.hi,e.bg)local m=""local n=2+#l
while true do d.fill(n,d.H,d.W-n,1," ",e.fg,e.bg)
d.set(n,d.H,m,e.fg,e.bg)local o,p=B(nil)
if p==u.ENTER then return m elseif A(o,p)then return nil elseif p==u.BACK then
if#m>0 then m=m:sub(1,-2)end elseif o and o>=32 and o<127 then
if n+#m<d.W then m=m..string.char(o)end end end end
if a and a~=""then i(a,false)else c.status="o = open a URL   |   F10/^Q = quit"end;d.clear()f()local j=true
while j do local l,m=B(nil)
if A(l,m)then j=false elseif m==u.UP then
c.scroll=math.max(0,c.scroll-1)f()elseif m==u.DOWN then c.scroll=c.scroll+1;f()elseif m==u.PGUP then
c.scroll=math.max(0,c.scroll- (h-g))f()elseif m==u.PGDN then c.scroll=c.scroll+ (h-g)f()elseif m==u.HOME then c.scroll=0;f()elseif m==
u["END"]then
c.scroll=math.max(0,#c.lines- (h-g+1))f()elseif m==u.LEFT then c.hscroll=math.max(0,c.hscroll-8)f()elseif
m==u.RIGHT then c.hscroll=c.hscroll+8;f()elseif l==111 or l==79 then local n=k("Open: ")if
n and n~=""then i(n,true)end;d.clear()f()elseif l==98 or l==66 then
local n=table.remove(c.history)if n then i(n,false)end;d.clear()f()elseif l and l>=48 and l<=57 then
local o=string.char(l)
while true do d.fill(1,d.H,d.W,1," ",e.fg,e.bg)
d.set(2,d.H,"Go to link: "..o,e.hi,e.bg)local n,r=B(nil)
if r==u.ENTER then break elseif A(n,r)then o=nil;break elseif n and n>=48 and n<=57 then o=o..
string.char(n)elseif r==u.BACK then o=o:sub(1,-2)if o==""then break end end end;local p=o and tonumber(o)local q=p and c.links[p]
if q then
i(q.url,true)elseif p then c.status="No such link: ["..p.."]"c.statusColor=e.warn end;d.clear()f()end end;d.clear()end
local function M(b,a)
local c=b[2]and tostring(b[2]):lower()or"show"if not(v and v.proxies)then
a("This TOS has no proxy support in kernel.internet; update TOS.",0xFF5555)return end
if c=="list"then
a("Asking every TRUSTED peer whether it runs webproxyd ...",0xAAAAAA)local d,e=v.proxies()if not d then
a("Cannot list: "..tostring(e),0xFF5555)return end;if#d==0 then
a("No TRUSTED peer answered as a proxy.",0xAAAAAA)return end
for g,f in ipairs(d)do
a(string.format("  %s  %-12s %s, %d host(s), %d cached%s",f.address:sub(1,8),tostring(
f.hostname or"?"),f.has_card and"card"or"NO CARD",f.allow_count or 0,
f.cache_entries or 0,f.public and", PUBLIC CACHE"or""),0xFFFFFF)end
a("Choose one with: web proxy set <address or name>",0xAAAAAA)elseif c=="set"then local d=b[3]and tostring(b[3])or""if#d<3 then
a("Usage: web proxy set <address (or its first characters) or name>",0xFF6600)return end
local f=v.proxies()or{}local e
for j,i in ipairs(f)do
if
i.address:sub(1,#d)==d or i.hostname==d then if e then
a("'"..d.."' matches more than one proxy; give more of the address.",0xFF6600)return end;e=i end end;if not e then
a("No TRUSTED peer answering as a proxy matches '"..d.."' (web proxy list).",0xFF5555)return end
local g,h=fs.writeFile(w,
"-- web: the proxy this machine borrows a card from\n"..'{ proxy = "'..e.address..'" }\n')if not g then
a("Cannot write "..
w..": "..tostring(h).." (admin only).",0xFF5555)return end
a("Pages now come through "..
e.address:sub(1,8).." when this machine has no card.",0x55FF55)elseif c=="clear"then
if fs.exists(w)then local d,e=fs.remove(w)if not d then
a("Cannot remove "..w..": "..tostring(e)..
" (admin only).",0xFF5555)return end end;a("No proxy set.",0x55FF55)else local d=E()
a(d and("Proxy: "..d)or
"No proxy set (web proxy list, then web proxy set).",0xFFFFFF)end end
local function N(b,a)b=b or{}local c=b[1]if c=="proxy"then return M(b,a)end
if not c or c=="help"then
a("web -- a text-mode browser",0xFFFF55)
a("  web <url>        Fetch and read a page",0xFFFFFF)
a("  web proxy list   TRUSTED peers that will fetch for this machine",0xFFFFFF)
a("  web proxy set <peer> | clear   Use one when there is no card here",0xFFFFFF)a("",0xFFFFFF)
a("Uses this machine's internet card, or the proxy you set.",0xAAAAAA)
a("Inside: o open a url, digits+Enter follow a numbered link,",0xAAAAAA)
a("b back, arrows scroll (left/right for a wide <pre> block),",0xAAAAAA)a("F10/^Q quit.",0xAAAAAA)return end;L(c,a)end;return{commands={web=N}}