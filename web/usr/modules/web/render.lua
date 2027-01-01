local z={}
local H={amp="&",lt="<",gt=">",quot="\"",apos="'",nbsp=" ",mdash="-",ndash="-",minus="-",hellip="...",copy="(c)",reg="(R)",trade="(TM)",lsquo="'",rsquo="'",ldquo="\"",rdquo="\"",sbquo="'",bdquo="\"",laquo="<<",raquo=">>",middot="*",bull="*",deg=" deg",plusmn="+/-",times="x",divide="/",frac12="1/2",frac14="1/4",frac34="3/4",shy="",zwnj="",zwj=""}
local I={[160]="nbsp",[169]="copy",[171]="laquo",[173]="shy",[174]="reg",[176]="deg",[177]="plusmn",[183]="middot",[187]="raquo",[188]="frac14",[189]="frac12",[190]="frac34",[215]="times",[247]="divide",[8203]="shy",[8204]="zwnj",[8205]="zwj",[8209]="mdash",[8211]="ndash",[8212]="mdash",[8216]="lsquo",[8217]="rsquo",[8218]="sbquo",[8220]="ldquo",[8221]="rdquo",[8222]="bdquo",[8226]="bull",[8230]="hellip",[8482]="trade",[8722]="minus",[133]="hellip",[145]="lsquo",[146]="rsquo",[147]="ldquo",[148]="rdquo",[149]="bull",[150]="ndash",[151]="mdash"}local D={}
do local a=192
for b in
([[Agrave Aacute Acirc Atilde Auml Aring AElig Ccedil Egrave Eacute Ecirc Euml Igrave
    Iacute Icirc Iuml ETH Ntilde Ograve Oacute Ocirc Otilde Ouml times Oslash Ugrave Uacute Ucirc Uuml
    Yacute THORN szlig agrave aacute acirc atilde auml aring aelig ccedil egrave eacute ecirc euml igrave
    iacute icirc iuml eth ntilde ograve oacute ocirc otilde ouml divide oslash ugrave uacute ucirc uuml
    yacute thorn yuml]]):gmatch("%a+")do D[b],a=a,a+1 end end
local function E(a)if a>=32 and a<127 then return string.char(a)end;if I[a]then return
H[I[a]]end;return

(a>=192 and a<0x2000 or a>=0x2E80 and a<0xD800)and utf8.char(a)or"?"end
function z.decodeEntities(a)local c=a:find("&",1,true)if not c then return a end;local b,d={},1
while c do
local g=a:sub(c,c+40)local f,e=g:match("^(&(#?%w+);)")
if f then
local j,h=e:match("^#([xX]?)(%x+)$")
local i=h and tonumber(h,j~=""and 16 or 10)b[#b+1]=a:sub(d,c-1)
if i then b[#b+1]=E(i)elseif D[e]then b[#b+1]=E(D[e])elseif
e:find("^%a")then b[#b+1]=H[e:lower()]or"?"else b[#b+1]=f end;d=c+#f;c=d-1 end;c=a:find("&",c+1,true)end;b[#b+1]=a:sub(d)return table.concat(b)end
local function J(a,b,c)local d={}
for e=1,#a,400 do d[#d+1]=a:sub(e,e+399):gsub(b,c)end;return table.concat(d)end;local function K(a)
return J(a,"[\128-\255]",function(b)return E(b:byte())end)end
local function F(a)local b,c={},""
for d=1,#a,400 do
local e=a:sub(d,d+399):gsub("%s+"," ")if c==" "and e:sub(1,1)==" "then e=e:sub(2)end;if
e~=""then b[#b+1],c=e,e:sub(-1)end end;return table.concat(b)end
local function B(a,b,c)local d=1;while true do local e=a:find(b,d,true)
c(a:sub(d,(e or 0)-1))if not e then return end;d=e+#b end end
function z.resolve(b,a)if a:match("^%a[%w+.-]*:")then return a end
local e,i,g,j=tostring(b):match("^(%a[%w+.-]*):(//[^/?#]*)([^?#]*)(%??[^#]*)")if not e then return a end
if a:sub(1,2)=="//"then return e..":"..a end;local d,f=a:match("^([^?#]*)(.*)$")
if d==""then return
e..":"..i..

(g==""and"/"or g).. (f:sub(1,1)=="?"and f or j..f)end;if d:sub(1,1)~="/"then
d=(g:match("^.*/")or"/")..d end;local c,h={},nil
for k in d:gmatch("/([^/]*)")do if k==".."then c[#c]=nil elseif k~=
"."then c[#c+1]=k end;h=k end;if h=="."or h==".."then c[#c+1]=""end;return
e..":"..i.."/"..
table.concat(c,"/")..f end
function z.address(a)return
(a:gsub("[%c \128-\255]",function(b)return string.format("%%%02X",b:byte())end))end
local function L(a)a=a:gsub("^%s+",""):gsub("%s+$","")
a=a:gsub("&#([xX]?)(%x+);",function(b,c)local d=tonumber(c,
b~=""and 16 or 10)return d and d<0x110000 and
utf8.char(d)or nil end)
a=a:gsub("&(%a+);",{amp="&",lt="<",gt=">",quot="\"",apos="'"})return z.address(a)end
function z.notWeb(a)local b=a:match("^(%a[%w+.-]*):")return
b~=nil and b:lower()~="http"and b:lower()~="https"end;local O={script=true,style=true}
local function P(a,b,c)local d=a:find("</",c,true)while d do if
a:sub(d+2,d+1+#b):lower()==b then return d end
d=a:find("</",d+2,true)end end
local function Q(a,b)local c,d=1,#a
while c<=d do local e=a:find("<",c,true)if not e then return
b({type="text",text=a:sub(c)})end;if e>c then
b({type="text",text=a:sub(c,e-1)})end
if a:sub(e,e+3)=="<!--"then
local f=a:find("-->",e+4,true)c=f and(f+3)or(d+1)elseif a:sub(e,e+1)=="<!"then
local f=a:find(">",e+1,true)c=f and(f+1)or(d+1)else local f=a:find(">",e+1,true)
if not f then
b({type="text",text=a:sub(e)})c=d+1 else local g=a:sub(e+1,f-1)local i=g:sub(1,1)=="/"
if i then g=g:sub(2)end;local j=g:sub(-1)=="/"if j then g=g:sub(1,-2)end
local h=g:match("^%s*([%a][%w%-]*)")if h then
b({type="tag",name=h:lower(),closing=i,selfclose=j,raw=g})end;c=f+1;h=h and h:lower()if
O[h or""]and not i then c=P(a,h,c)or(d+1)end end end end end
local function C(b,a)local d=b:lower()local c=d:find(a,1,true)
while c do local e=b:sub(c-1,c-1)local f=d:sub(c+#a,
c+#a)
if(c==1 or e:match("[%s\"']"))and
f~="-"then local g=b:sub(c+#a)
local h=g:match("^%s*=%s*\"([^\"]*)\"")or
g:match("^%s*=%s*'([^']*)'")or g:match("^%s*=%s*([^%s>]+)")if h then return h end end;c=d:find(a,c+1,true)end;return nil end;z._attrOf=C
local R={script=true,style=true,head=true,title=true,table=true,form=true,select=true}
local M={p=true,div=true,section=true,article=true,header=true,footer=true,nav=true,blockquote=true,main=true,aside=true,figure=true,figcaption=true,dl=true,dt=true,dd=true,address=true,details=true,summary=true,center=true,hr=true,h1=true,h2=true,h3=true,h4=true,h5=true,h6=true}
local S={br=true,hr=true,img=true,input=true,meta=true,link=true,area=true,base=true,col=true,embed=true,source=true,track=true,wbr=true}
local function T()return
{blocks={},links={},buf={},kind="p",skip=nil,skipDepth=0,inPre=false,preLines=nil,preLine=nil,curLinkUrl=nil,listStack={}}end
local function U(a)
if#a.linkText<200 then a.linkText=a.linkText..
" "..table.concat(a.buf,"",a.linkBufStart)end;a.linkBufStart=1 end
local function A(a)local b=table.concat(a.buf)if a.curLinkUrl then U(a)end;b=F(b)
if
b:find("\1",1,true)then local e={}
B(b,"\1",function(f)
if#e>0 and f:sub(1,1)==" "then f=f:sub(2)end;e[#e+1]=f end)for f=1,#e-1 do
if e[f]:sub(-1)==" "then e[f]=e[f]:sub(1,-2)end end;b=table.concat(e,"\n")end;local d,c=1,#b;while d<=c and b:find("^%s",d)do d=d+1 end;while c>=d and
b:sub(c,c):find("%s")do c=c-1 end;b=b:sub(d,c)
if b~=""then
local e,f=nil,a.kind
if a.item=="new"then local g=a.listStack[#a.listStack]if
g and g.kind=="ol"then g.n=g.n+1;e=g.n..". "else e="- "end
e,f=string.rep("  ",math.max(0,
#a.listStack-1))..e,"li"a.item=string.rep(" ",#e)elseif a.item then e=a.item end;a.blocks[#a.blocks+1]={kind=f,text=b,prefix=e}end;a.buf={}end
local function N(a)if a.preLine then
a.preLines[#a.preLines+1]=table.concat(a.preLine)a.preLine=nil end;if a.preLines and
#a.preLines>0 then
a.blocks[#a.blocks+1]={kind="pre",lines=a.preLines}end;a.preLines=nil;a.inPre=false end
local function G(a)if not a.curLinkUrl then return end
local d=table.concat(a.buf,"",a.linkBufStart)
local e=F(a.linkText.." "..d):gsub("^ ",""):gsub(" $","")
a.links[#a.links+1]={url=a.curLinkUrl,text=e~=""and e or a.curLinkUrl}
local b,c=string.format(" [%d] ",#a.links),a.blocks[#a.blocks]
if a.inPre then a.preLine[#a.preLine+1]=b:sub(2,-2)elseif
#a.blocks>
a.linkBlock and c.text and not d:find("%S")then c.text=c.text..b:sub(1,-2)else a.buf[#a.buf+1]=b end;a.curLinkUrl,a.linkBufStart,a.linkText,a.linkBlock=nil,nil,nil,nil end
local function V(a,b)local c=b.name
if c=="base"and not a.base then a.base=C(b.raw,"href")end;if a.skip=="head"and c=="body"then a.skip=nil end;if a.skip then
if c==
a.skip and not b.selfclose then a.skipDepth=a.skipDepth+1 end;return end;if
R[c]and not b.selfclose then a.skip=c;a.skipDepth=1;return end
if S[c]or b.selfclose then
if c==
"hr"then A(a)elseif c=="br"then if a.inPre then if a.preLine then
a.preLines[#a.preLines+1]=table.concat(a.preLine)end;a.preLine={}else
a.buf[#a.buf+1]="\1"end end;return end
if c=="pre"then A(a)a.inPre=true;a.preLines,a.preLine={},{}return end
if c=="ul"or c=="ol"then A(a)local d=c=="ol"and
tonumber(C(b.raw,"start")or"")
a.listStack[#a.listStack+1]={kind=c,n=
d and math.floor(d)-1 or 0}return end;if c=="li"then A(a)a.kind,a.item="p","new"return end
if c=="a"then G(a)local d=L(
C(b.raw,"href")or"")
if

d~=""and not d:match("^#")and not d:lower():match("^javascript:")then a.curLinkUrl=d;a.linkBufStart=#a.buf+1
a.linkText,a.linkBlock="",#a.blocks end;return end
if M[c]then A(a)a.kind=c:match("^h%d$")and c or"p"return end end
local function W(a,b)local c=b.name
if a.skip then if c==a.skip then a.skipDepth=a.skipDepth-1;if a.skipDepth<=0 then
a.skip=nil end end;return end;if c=="pre"then N(a)return end;if c=="a"then return G(a)end;if c=="li"then A(a)a.kind,a.item="p",
nil;return end;if c=="ul"or c=="ol"then A(a)
a.item=nil
if#a.listStack>0 then a.listStack[#a.listStack]=nil end;return end
if M[c]then A(a)a.kind="p"end end
local function X(a,b)if a.skip then return end
b=z.decodeEntities(utf8.len(b)and b or K(b))
if a.inPre then if a.curLinkUrl and#a.linkText<200 then
a.linkText=a.linkText..b end;local c=true
B(b,"\n",function(d)if not c then
a.preLines[#a.preLines+1]=table.concat(a.preLine)a.preLine={}end;c=false
B(d,"\t",function(e)if e~=""then a.preLine[
#a.preLine+1]=e end
a.preLine[#a.preLine+1]="    "end)a.preLine[#a.preLine]=nil end)else a.buf[#a.buf+1]=b end end
function z.toBlocks(a)local b=T()
Q(a,function(c)
if c.type=="text"then X(b,c.text)elseif c.closing then W(b,c)else V(b,c)end end)if not b.inPre then A(b)end;G(b)if b.inPre then N(b)end;return b.blocks,b.links,
b.base and L(b.base)end;function z.cols(a)return utf8.len(a)or#a end
function z.cut(c,d,e)if
#c<=e-d+1 and d==1 then return c end;local a=utf8.len(c)if not a or a==#c then
return c:sub(d,e)end;if d>a then return""end
return c:sub(utf8.offset(c,d),e>=a and#c or utf8.offset(c,
e+1)-1)end
function z.wrapText(b,a)a=math.max(1,a)local c={}
B(b,"\n",function(d)
if d==""then c[#c+1]=""else local e=""
B(F(d)," ",function(f)
if f==""then return end;local g=(e=="")and f or(e.." "..f)
if#g<=a or
z.cols(g)<=a then e=g else if e~=""then c[#c+1]=e end
local h,i,j=1,z.cols(f),utf8.len(f)
while i>a do
local k=j and utf8.offset(f,a+1,h)or h+a;c[#c+1]=f:sub(h,k-1)h,i=k,i-a end;e=f:sub(h)end end)c[#c+1]=e end end)return c end
function z.render(a,b,c)a=type(a)=="string"and a or""b=math.max(10,math.floor(
tonumber(b)or 80))local g=b-1
local h,e,f=z.toBlocks(a)if c then f=f and z.resolve(c,f)or c
for k,j in ipairs(e)do
local l=j.text==j.url;j.url=z.resolve(f,j.url)if l then j.text=j.url end end end
local d={}local i=nil
for k,j in ipairs(h)do
local l=j.kind and j.kind:match("^h%d$")~=nil;if l and#d>0 then d[#d+1]=""end
if j.kind=="pre"then
if#d>0 then d[#d+1]=""end;for k,m in ipairs(j.lines)do d[#d+1]=m end;d[#d+1]=""else
local m=j.prefix or""local n=z.wrapText(j.text,math.max(1,g-#m))for p,o in ipairs(n)do
d[#
d+1]=(p==1)and(m..o)or(string.rep(" ",#m)..o)end;if l then d[#d+1]=""end end;i=j.kind end;while#d>0 and d[#d]==""do d[#d]=nil end
if#e>0 then d[#d+1]=""
d[#d+1]="References:"
for k,j in ipairs(e)do local l="["..
k.."] "..
(j.text~=j.url and j.text.." -- "or"")..j.url;for n,m in
ipairs(z.wrapText(l,g))do d[#d+1]=m end end end;return{lines=d,links=e}end
function z.plain(a,b)
local c,d={},math.max(10,math.floor(tonumber(b)or 80))-1;if not utf8.len(a)then a=K(a)end
B(a,"\n",function(e)if e:sub(-1)=="\r"then
e=e:sub(1,-2)end
if e:find("\t",1,true)then e=J(e,"\t","    ")end;if z.cols(e)<=d then c[#c+1]=e else
for g,f in ipairs(z.wrapText(e,d))do c[#c+1]=f end end end)while#c>0 and c[#c]==""do c[#c]=nil end
return{lines=c,links={}}end;return z