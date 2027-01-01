local S="scroll"local H=require("component")
local T=require("computer")local C=require("web.render")local E=internet
if type(E)~="table"or type(E.get)~=
"function"then local b,a=pcall(require,"internet")
E=
(
b and type(a)=="table"and type(a.get)=="function")and a or nil end;local L=256*1024
local function U(a,b,c)local o=H.list and H.list("gpu")()if not o then
a("No GPU found.",0xFF0000)return nil end;local p,d=pcall(H.proxy,o)if not p or not d then
a("Cannot open the GPU.",0xFF0000)return nil end;local k,i=d.getResolution()
if not k or not
i then a("Cannot detect screen size.",0xFF0000)return nil end;if k<b or i<c then
a(string.format("Screen too small: need %dx%d, have %dx%d.",b,c,k,i),0xFF6600)return nil end
local q,m=pcall(d.getDepth)
local j=(q and type(m)=="number")and(m<=1 and 1 or
(m<=4 and 2 or 3))or 1
local n=(j==1)and
{fg=0xFFFFFF,dim=0xFFFFFF,border=0xFFFFFF,title=0xFFFFFF,hi=0xFFFFFF,warn=0xFFFFFF,bg=0x000000}or
{fg=0xFFFFFF,dim=0xAAAAAA,bg=0x000000,border=
j==2 and 0x55FFFF or 0x00FFFF,title=j==2 and 0xFFFF55 or 0xFFFF00,hi=j==2 and 0x55FF55 or 0x00FF00,warn=
j==2 and 0xFF5555 or 0xFF4040}local e={W=k,H=i,tier=j,T=n,gpu=d}local f,l,g,h=nil,{},0xFFFFFF,0x000000
function e.set(t,r,u,v,w)
g,h=v or g,w or h;if f then local s=f[r]if not s then s={}f[r]=s end;local x=#s
s[x+1],s[x+2],s[x+3],s[x+4]=t,u,g,h;return end;l[r]=nil
pcall(d.setForeground,g)pcall(d.setBackground,h)pcall(d.set,t,r,u)end
function e.fill(t,r,u,s,v,w,x)if f then local y=(v or" "):rep(u)
for z=r,r+s-1 do e.set(t,z,y,w,x)end;return end;g,h=w or g,x or h;for y=r,r+s-1 do
l[y]=nil end;pcall(d.setForeground,g)
pcall(d.setBackground,h)pcall(d.fill,t,r,u,s,v or" ")end
function e.show(r)f={}local u,v=pcall(r)local w,s,t=f,nil,nil;f=nil;if not u then error(v,0)end
for x=1,i do
local y=w[x]local z=y and table.concat(y,"\1")
if z and l[x]~=z then l[x]=z
for A=1,#y,4 do
if y[
A+2]~=s then s=y[A+2]pcall(d.setForeground,s)end
if y[A+3]~=t then t=y[A+3]pcall(d.setBackground,t)end;pcall(d.set,y[A],x,y[A+1])end end end end;function e.forget()l={}end
function e.clear()e.fill(1,1,k,i," ",n.fg,n.bg)end;return e end
local function M(a,b)a=tostring(a or"")local c=C.cols(a)if c>b then return
C.cut(a,1,math.max(1,b-1)).."~"end;return a..string.rep(" ",math.max(0,
b-c))end
local D={ESC=1,ENTER=28,BACK=14,UP=200,DOWN=208,LEFT=203,RIGHT=205,PGUP=201,PGDN=209,HOME=199,END=207,F10=68}local N=17;local G
do local a,b=pcall(require,"shell.keys")G=a and b or nil end
local function I(b,a)if G and G.is then return G.is("quit",b,a)end;return a==D.F10 or b==N or
a==D.ESC end
local function J(a)local b={T.pullSignal(a)}
if b[1]=="key_down"then return b[3],b[4]end;if b[1]=="interrupted"then return N,nil end;if b[1]=="tos_focus"then
return nil,nil,"focus"end;if
b[1]=="clipboard"and type(b[3])=="string"then return nil,nil,"paste",b[3]end;if b[1]==S then return nil,nil,S,
tonumber(b[5])or 0 end;return nil,nil end
local function O(a)
if type(a)~="number"or a<32 or a>=127 and a<160 or a>=
0xD800 and a<0xF900 then return nil end;return utf8.char(a)end;local F="/etc/web.cfg"
local function P()
if
not(fs and fs.exists and fs.readFile)or not fs.exists(F)then return nil end;local a=fs.readFile(F)or""
local b=a:match('proxy%s*=%s*"([%w%-]+)"')return b end
local function V(a)a=tonumber(a)or 0;if a<90 then return"just now"end
if a<5400 then return math.floor(
a/60+0.5).."m ago"end;if a<129600 then
return math.floor(a/3600+0.5).."h ago"end;return
math.floor(a/86400+0.5).."d ago"end
local function Q(a,b)
for d,c in
pairs(type(a)=="table"and type(a.headers)=="table"and
a.headers or{})do if tostring(d):lower()==b then
if type(c)=="table"then c=c[1]end
return type(c)=="string"and c~=""and c or nil end end end
local W={[301]=true,[302]=true,[303]=true,[307]=true,[308]=true}local X=5
local function R(a)if
type(a)~="table"or not W[tonumber(a.status)]then return nil end;return Q(a,"location")end
local function Y(a)
if not E then return nil,"this package was not granted the internet capability"end;local f,c=pcall(E.status)
local h=f and c and c.present and c.http and c.enabled
if h then local j,l,k=E.get(a,{maxBytes=L})if not j then return nil,
tostring(l or"fetch failed"),R(k)end;return j,nil,
Q(k,"content-type")end;local e=P()
if not e or not E.viaProxy then
local j=f and c and c.reason or"unavailable"
return nil,"no internet card: "..
tostring(j).."; and no proxy set (web proxy list, then web proxy set)"end;local g,i,b=E.viaProxy(e,a,{maxBytes=L})if not g then return nil,
tostring(i or"fetch failed"),R(b)end
local d="via "..e:sub(1,8)
if b and b.cached then
d=d..", cached "..
V(b.age).. (b.stale and" (stale)"or"")if b.cache_only then d=d..", not sealed"end end;return g,d,b and b.mime end
local function Z(a,b)a=
tostring(a or""):lower():match("^%s*([%w.+/-]+)")or""if
a:find("html",1,true)then return"html"end
if
a:find("^text/")or a:find("json$")or a:find("xml$")then return"plain"end
if a==""or a=="application/octet-stream"then
if b:find("\0",1,true)then return nil end;return
b:sub(1,400):find("<[%a!]")and"html"or"plain"end;return nil end
local function K(a,...)local b=table.pack(pcall(a,...))if b[1]then
return table.unpack(b,2,b.n)end
if
tostring(b[2]):find("not enough memory",1,true)then return nil,"this machine has not enough memory for that page"end;error(b[2],0)end
local function _(a)
a=tostring(a or""):gsub("^%s+",""):gsub("%s+$","")if a==""then return a end;a=C.address(a)
if a:match("^%a+://")then return a end
if a:match("^[%w.-]+:%d+$")or a:match("^[%w.-]+:%d+/")or not
C.notWeb(a)then a="http://"..a end;return a end
local function aa(a,b)local d=U(b,40,10)if not d then return end;local e=d.T
local c={url=nil,lines={},links={},status=nil,statusColor=e.fg,scroll=0,hscroll=0,wide=0,history={}}local h,g=2,d.H-1
local function j()
local o=
c.statusColor==e.warn and C.wrapText(c.status,d.W-2)or{M(c.status or"",d.W-2)}
local p,m=math.min(#o,math.max(1,math.floor(d.H/3))),g;g=d.H-p;m=math.min(m,g)
d.fill(1,m+1,d.W,d.H-m," ",e.fg,e.bg)
for n=1,p do d.set(2,g+n,o[n],c.statusColor,e.bg)end end
local function i(m,n,o)m=_(m)if m==""then return end;if C.notWeb(m)then
c.status,c.statusColor="That is not a web page: "..m,e.warn;return end;local y,u,p,r,q=m,0,nil,nil,nil
repeat c.status=
"Loading "..m.." ..."c.statusColor=e.dim;j()
p,r,q=K(Y,(m:gsub("#.*$","")))
if not p and q then q=C.resolve(m,q)u=u+1
if C.notWeb(q)then q,r=nil,"it moved to "..
q..", which is not a web page"elseif u>X then
q,r=nil,"it keeps sending us on, last to "..q else m=q end end until p or not q;local t,w=p and r or nil,p and q;local x=p and Z(w,p)if p and not x then
p,r=nil,
"it is no text but ".. (w or"something else")end;local s,v
if p then
local z=x=="html"and C.render or C.plain;s,v=K(z,p,d.W,m)
if not s then c.lines,c.links={},{}s,v=K(z,p,d.W,m)end;if not s then p,r=nil,v end end;if not p then c.status="Failed: "..
(m~=y and m..": "or"")..tostring(r)c.statusColor=e.warn
return end
if n and c.url then c.history[#c.history+
1]={url=c.url,at=c.scroll}end;c.url=m;c.lines,c.links=s.lines,s.links
if#s.lines==0 then
c.lines=C.wrapText(
"There is nothing on this page that can be shown here. ".."Tables, forms, pictures and what scripts would add are left out.",
d.W-1)end;c.wide=0
for A,z in ipairs(c.lines)do c.wide=math.max(c.wide,C.cols(z))end;c.scroll,c.hscroll=o or 0,0;c.status=
t and(m.."  ["..t.."]")or m
c.statusColor=
(t and t:find("stale",1,true))and e.warn or e.dim;return true end
local function f()
d.show(function()
d.fill(1,1,d.W,1," ",e.menubar_fg or e.bg,e.title)
d.set(2,1,M("web -- ".. (c.url or"(no page loaded)"),d.W-2),
e.menubar_fg or e.bg,e.title)j()d.fill(1,h,d.W,g-h+1," ",e.fg,e.bg)local m=g-h+1;local n=math.max(0,
#c.lines-m)
if c.scroll>n then c.scroll=n end;if c.scroll<0 then c.scroll=0 end
for o=0,m-1 do
local p=c.lines[c.scroll+o+1]if p then
d.set(1,h+o,C.cut(p,c.hscroll+1,c.hscroll+d.W),e.fg,e.bg)end end end)end
local function l(m)local n=""local o=2+#m;local p=d.W-o-1
while true do local s=C.cols(n)
d.fill(1,d.H,d.W,1," ",e.fg,e.bg)d.set(2,d.H,m,e.hi,e.bg)
d.set(o,d.H,
C.cut(n,math.max(1,s-p+1),math.max(1,s)).."_",e.fg,e.bg)local t,q,u,r=J(nil)
if q==D.ENTER then return n elseif q~=D.BACK and O(t)then n=n..O(t)elseif I(t,q)then return nil elseif q==
D.BACK then n=C.cut(n,1,s-1)elseif u=="paste"then r=r:gsub("[%c\127]","")if
utf8.len(r)then n=n..r end elseif u=="focus"then d.forget()f()end end end
if a and a~=""then i(a,false)else c.status="o = open a URL   |   F10/^Q = quit"end;d.clear()f()local k=true
while k do local m,n,o,p=J(nil)
if o=="focus"then d.clear()f()elseif o==S then
c.scroll=math.max(0,
c.scroll+ (p>0 and-3 or 3))f()elseif I(m,n)then k=false elseif n==D.UP then c.scroll=math.max(0,c.scroll-1)f()elseif n==
D.DOWN then c.scroll=c.scroll+1;f()elseif n==D.PGUP then
c.scroll=math.max(0,c.scroll- (g-h))f()elseif n==D.PGDN then c.scroll=c.scroll+ (g-h)f()elseif n==D.HOME then c.scroll=0;f()elseif n==
D["END"]then
c.scroll=math.max(0,#c.lines- (g-h+1))f()elseif n==D.LEFT then c.hscroll=math.max(0,c.hscroll-8)f()elseif
n==D.RIGHT then
c.hscroll=math.min(c.hscroll+8,math.max(0,c.wide-d.W+1))f()elseif m==111 or m==79 then local q=l("Open: ")
if q and q~=""then i(q,true)end;d.clear()f()elseif m==98 or m==66 then local q=c.history[#c.history]
if q and
i(q.url,false,q.at)then c.history[#c.history]=nil end;d.clear()f()elseif m and m>=48 and m<=57 then local q=string.char(m)
while true do
d.fill(1,d.H,d.W,1," ",e.fg,e.bg)d.set(2,d.H,"Go to link: "..q,e.hi,e.bg)
local t,u,v=J(nil)
if v=="focus"then d.forget()f()elseif u==D.ENTER then break elseif I(t,u)then q=nil;break elseif t and t>=48 and t<=57 then q=
q..string.char(t)elseif u==D.BACK then q=q:sub(1,-2)
if q==""then break end end end;local r=q and tonumber(q)local s=r and c.links[r]
if s then
i(s.url,true)elseif r then c.status="No such link: ["..r.."]"c.statusColor=e.warn end;d.clear()f()end end;d.clear()end
local function ab(b,a)
local c=b[2]and tostring(b[2]):lower()or"show"if not(E and E.proxies)then
a("This TOS has no proxy support in kernel.internet; update TOS.",0xFF5555)return end
if c=="list"then
a("Asking every TRUSTED and KNOWN peer whether it runs webproxyd ...",0xAAAAAA)local d,e=E.proxies()if not d then
a("Cannot list: "..tostring(e),0xFF5555)return end;if#d==0 then
a("No peer answered as a proxy.",0xAAAAAA)return end
for g,f in ipairs(d)do
a(string.format("  %s  %-12s %s, %d host(s), %d cached%s",f.address:sub(1,8),tostring(
f.hostname or"?"),f.has_card and"card"or"NO CARD",f.allow_count or 0,
f.cache_entries or 0,(f.public and", PUBLIC CACHE"or"")..
(
f.cache_only and"  (KNOWN: its cache only)"or"")),0xFFFFFF)end
a("Choose one with: web proxy set <address or name>",0xAAAAAA)elseif c=="set"then local e=b[3]and tostring(b[3])or""if#e<3 then
a("Usage: web proxy set <address (or its first characters) or name>",0xFF6600)return end
local f=E.proxies()or{}local d
for j,i in ipairs(f)do
if
i.address:sub(1,#e)==e or i.hostname==e then if d then
a("'"..e.."' matches more than one proxy; give more of the address.",0xFF6600)return end;d=i end end;if not d then
a("No peer answering as a proxy matches '"..e.."' (web proxy list).",0xFF5555)return end
local g,h=fs.writeFile(F,
"-- web: the proxy this machine borrows a card from\n"..'{ proxy = "'..d.address..'" }\n')if not g then
a("Cannot write "..
F..": "..tostring(h).." (admin only).",0xFF5555)return end
if d.cache_only then
a(
"With no card here, this machine now reads the pages "..d.address:sub(1,8).." already keeps.",0x55FF55)
a("It is KNOWN, not TRUSTED: it is not asked to fetch, and its pages cross the air unsealed.",0xAAAAAA)else
a("Pages now come through "..
d.address:sub(1,8).." when this machine has no card.",0x55FF55)end elseif c=="clear"then
if fs.exists(F)then local d,e=fs.remove(F)if not d then
a("Cannot remove "..F..": "..tostring(e)..
" (admin only).",0xFF5555)return end end;a("No proxy set.",0x55FF55)else local d=P()
a(d and("Proxy: "..d)or
"No proxy set (web proxy list, then web proxy set).",0xFFFFFF)end end
local function ac(b,a)b=b or{}local c=b[1]if c=="proxy"then return ab(b,a)end
if
not c or c=="help"then a("web -- a text-mode browser",0xFFFF55)
a("  web <url>        Fetch and read a page",0xFFFFFF)
a("  web proxy list   Peers that run a proxy: TRUSTED ones fetch, KNOWN ones share a cache",0xFFFFFF)
a("  web proxy set <peer> | clear   Use one when there is no card here",0xFFFFFF)a("",0xFFFFFF)
a("Uses this machine's internet card, or the proxy you set.",0xAAAAAA)
a("Inside: o open a url, digits+Enter follow a numbered link,",0xAAAAAA)
a("b back, arrows scroll (left/right for a wide <pre> block),",0xAAAAAA)a("F10/^Q quit.",0xAAAAAA)return end;aa(c,a)end;return{commands={web=ac}}