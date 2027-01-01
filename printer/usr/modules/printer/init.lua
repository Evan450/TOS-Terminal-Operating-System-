local M,N="No printer available: ","center"local B=require("printer")
local H=require("printerfmt")local z=0xFF5555;local F=0xFF9900;local D=0x55FF55;local A=0xAAAAAA;local E=0xFFFF55;local C=0xFFFFFF
local function O(a)
local b,c={},{}
for d=1,#a do local e=tostring(a[d])
local f,g=e:match("^%-%-([%w%-]+)=(.*)$")
if f then c[f]=g elseif e:match("^%-%-[%w%-]+$")then c[e:sub(3)]=true else b[#b+1]=e end end;return b,c end
local function P()return fs and fs.readFile and fs.exists end
local function I(a,b)if fs and fs.resolve then a=fs.resolve(a)end;if
a:sub(1,1)=="/"then return a end
b("Give a full path (e.g. "..
(fs and fs.home and fs.home()or"/home").."/"..a..").",z)end
local function Q(a)local b,e=B.status()
if not b then a(M..tostring(e),z)
if
tostring(e):find("cap")then
a("This program was not granted the peripheral.printer capability.",A)else
a("Place an OpenPrinter next to (or on the network with) this computer.",A)end;return end
a("Printer "..tostring(b.address):sub(1,8).."...",E)
local function d(g,f,h)if f==nil then
a(string.format("  %-12s %s",g,"(not reported by this printer)"),A)else
a(string.format("  %-12s %d",g,f),f<=h and F or C)end end;d("paper",b.paper,4)d("black ink",b.black,10)
d("colour ink",b.color,10)
a(string.format("  %-12s %d px x %d lines","page",b.maxWidth,b.maxLines),C)local c={}
for g,f in
ipairs({"width","maxWidth","scan","scanBook","printTag"})do if not b.features[f]then c[#c+1]=f end end;if#c>0 then
a("  older build: no "..table.concat(c,", "),A)end end;local J=64*1024
local function K(a,b)
if not P()then b("No filesystem access.",z)return nil end;a=I(a,b)if not a then return nil end;if not fs.exists(a)then
b("No such file: "..a,z)return nil end;local d,c=pcall(fs.readFile,a)if not d or not
c then
b("Cannot read "..a..
(d and""or(": "..tostring(c))),z)return nil end
if#c>J then
b(string.format("%s is %d bytes; the limit is %d.",a,
#c,J),z)
b("Split it, or print the part you want with `head`/`tail` into a file.",A)return nil end;return c end
local function L(a)
local b={title=a.title~=true and a.title or nil,align=a.center and N or"left",wrap=not
a["no-wrap"],force=a.force==true}
if a.copies then
local c=a.copies~=true and tonumber(a.copies)
if not(c and c>=1 and c<2^31)then return nil,
"--copies needs a number, 1 or more: --copies=2"end;b.copies=math.floor(c)end
if a.color then local c=a.color~=true and a.color or""
local d=
c:match("^%x%x%x%x%x%x$")and tonumber(c,16)or tonumber(c)or
c~=""and tonumber(c,16)if not(d and d>=0 and d<=0xFFFFFF)then return nil,
"--color needs a colour: --color=0xFF0000"end
b.color=math.floor(d)end;return b end;local function G(a,b)
b(string.format("  %d sheet(s), %d black, %d colour",a.paper,a.black,a.color),A)end
local function R(c,b,a)local e=c[2]if not e then
a("Usage: printer file <path> [--title=T] [--copies=N] [--center]",A)return end;local g=K(e,a)
if not g then return end;local d,k=L(b)if not d then a(tostring(k),z)return end;d.title=d.title or
e:match("[^/]+$")if not B.available()then a(M..
tostring(B.unavailableReason()),z)
a("`printer preview "..e..
"` still works without one.",A)return end
local f=B.job(d.title)local l,m=f:text(g,d)if not l then a(tostring(m),z)return end;if
d.copies then local q,r=f:copies(d.copies)
if not q then a(tostring(r),z)return end end;local h=f:cost()if b["dry-run"]then
a("Would print:",E)G(h,a)return end;local n,o=f:check()if
not n and not d.force then a("Refused: "..tostring(o),z)G(h,a)
a("Load more, or pass --force to try anyway.",A)return end
local i,p,j=f:commit(d)
if not i then a("Print failed: "..tostring(p),z)if
(j or 0)>0 then
a(string.format("%d page(s) DID print — check the output slots before reprinting.",j),F)end;return end
a(string.format("Printed %d page(s) of %s.",i,e),D)end
local function S(b,c,a)local f=b[2]if not f then
a("Usage: printer preview <path> [--center] [--no-wrap]",A)return end;local g=K(f,a)if not g then return end
local d,j=L(c)if not d then a(tostring(j),z)return end
local h,i=H.width,"estimated widths"
if B.available()then local n,m=B.width("M")h=B.measurer()if m=="component"then
i="the attached printer's own metrics"end;d.maxWidth=B.maxWidth()end;d.measure=h;local e,k=H.layout(g,d)
if not e then a(tostring(k),z)return end
for m,n in ipairs(e)do
a(string.format("── page %d/%d ─────────────────",m,#e),E)for p,o in ipairs(n)do
a("  ".. (o.text~=""and o.text or"~"),
o.text~=""and C or A)end end;local l=H.cost(e,d.copies or 1)
a(string.format("%d page(s), laid out using %s.",#e,i),A)G(l,a)end
local function T(b,a)if not B.available()then
a(M..tostring(B.unavailableReason()),z)return end
local c=B.job("TOS test page")c:line("TOS PRINTER TEST",nil,N)c:blank()
c:line("If you are reading this off a printed page, the")
c:line("driver, the capability and the printer all work.")c:blank()c:line("Left aligned.")
c:line("Centred.",nil,N)c:blank()c:line("Widest line the page will hold:")
local e,d=B.maxWidth(),""
for j=1,e do local k=(B.width(d.."#"))if k>e then break end;d=d.."#"end;c:line(d)local f=c:cost()if b["dry-run"]then
a("Would print the test page:",E)G(f,a)return end;local g,h,i=c:commit(b)if not g then a(
"Test print failed: "..tostring(h),z)
if
(i or 0)>0 then a("(some pages did come out)",F)end;return end
a("Test page printed. Check the output slots.",D)end
local function U(b,c,a)local d=b[2]
if d then d=I(d,a)if not d then return end;if
fs and fs.exists and fs.exists(d)and not c.force then
a("Already exists: "..
d..". Nothing was written (--force replaces it).",z)return end end;local e,f=B.scan()if not e then
a("Scan failed: "..tostring(f),z)return end;if type(e)~="table"then
a("Nothing in the input slot.",F)return end
if d then
if
not(fs and fs.writeFile)then a("No filesystem access.",z)return end;local g=table.concat(e,"\n")
local h=fs.spaceFree and fs.spaceFree(d)
local j=fs.exists(d)and fs.size and fs.size(d)or 0
if
type(h)=="number"and fs.spaceTotal(d)>0 and h+j<#g then
a(string.format("Cannot write %s: not enough room, %d bytes short.",d,#g-h-j),z)return end;local k,i,l=pcall(fs.writeFile,d,g)if
not k or i==false or i==nil then
a("Cannot write "..d..": "..
tostring(k and(l or"the write was refused")or i),z)return end
a(string.format("Scanned %d line(s) into %s.",
#e,d),D)return end;for g,h in ipairs(e)do
a(string.format("%3d  %s",g,tostring(h)),C)end;if#e==0 then
a("(the page is blank)",A)end end
local function V(b,a)
local c=table.concat({table.unpack(b,2)}," ")
if c==""then a("Usage: printer tag <text>",A)return end;local d,e=B.tag(c)if not d then
a("Tag failed: "..tostring(e),z)return end;a("Name tag printed.",D)end
local function W(a)a("printer — OpenPrinter driver",E)
a("  printer                    Attached printer and its levels",C)
a("  printer test               Print one test page",C)
a("  printer file <path>        Print a text file",C)
a("  printer preview <path>     Paginate it without printing",C)
a("  printer scan [<path>]      Read the page in the input slot",C)
a("  printer tag <text>         Print a name tag",C)
a("  printer clear              Empty the printer's buffer",C)a("Flags for file/preview:",A)
a("  --title=T  --copies=N  --center  --color=0xRRGGBB",A)a("  --no-wrap  --dry-run   --force",A)
a("scan --force writes over a file that is there.",A)
a("Colour costs one unit of colour ink PER LINE; leave it off for black.",A)end
local function X(b,a)b=b or{}local d,e=O(b)local c=d[1]
if c==nil or c=="status"then Q(a)elseif c=="help"then W(a)elseif
c=="test"then T(e,a)elseif c=="file"or c=="print"then R(d,e,a)elseif c=="preview"then S(d,e,a)elseif c=="scan"then
U(d,e,a)elseif c=="tag"then V(d,a)elseif c=="clear"then local g,f=B.clear()
if g==nil and f then
a("Clear failed: "..tostring(f),z)else a("Printer buffer cleared.",D)end else
a("Unknown subcommand: "..tostring(c),z)a("Try 'printer help'.",A)end end;return{commands={printer=X}}