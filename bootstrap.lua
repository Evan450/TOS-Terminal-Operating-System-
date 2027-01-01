local by,bf,bz,aO=" more)","/bios.lua","/install.lua","string"
local bg=require("component")local aP=require("computer")local aW=require("term")local aC=nil;pcall(function()
aC=require("filesystem")end)
local bh=bg.gpu;local function aA(a)
if bh and bh.setForeground then pcall(bh.setForeground,a)end end;local function aG(a)aA(0x00FF00)
print("  + "..a)aA(0xFFFFFF)end;local function az(a)aA(0xFFFF00)
print("  ! "..a)aA(0xFFFFFF)end;local function aD(a)aA(0xFF0000)
print("  X "..a)aA(0xFFFFFF)end;local function bA(b,a,c)if not b or type(a)~=aO then return
nil end;a=a:gsub("\r?\n$","")
if a==""then return c end;return a end
local function bB(c,b,a)
aA(0xFFFF00)io.write(c)if b then aA(0xAAAAAA)
io.write(" ["..table.concat(b,"/").."]")end;if a then aA(0x888888)
io.write(" (default: "..a..")")end;aA(0xFFFFFF)io.write(": ")local d,e
if aW and
aW.read then d,e=pcall(aW.read)else d,e=pcall(io.read)end;local f=bA(d,e,a)if f==nil then print()end;return f end;local bC={yes="y",no="n"}
local function bD(b,a,c)
while true do local d=bB(b,a,c)
if not a or d==nil then return d end;local e=d:lower():match("^%s*(.-)%s*$")for g,f in ipairs(a)do if e==f or
bC[e]==f then return f end end;az("Type one of these: "..
table.concat(a,", "))end end
local function bo(a,b)return bD(a,{"y","n"},b or"y")=="y"end
local function bi(a)if os.sleep then pcall(os.sleep,a)end end;local bp="1.0.0"
local bE={"████████  ████████  ████████","   ██     ██    ██  ██      ","   ██     ██    ██  ████████","   ██     ██    ██        ██","   ██     ████████  ████████"}
local function bF()aA(0x00AAFF)for b,a in ipairs(bE)do print("   "..a)end
aA(0xFFFFFF)print()aA(0x00FF66)print("   Strata Systems LLC")
aA(0xFFFFFF)aA(0xAAAAAA)
print("   Terminal Operating System — Network Bootstrap v"..bp)aA(0xFFFFFF)print()end;local bj="Evan450"local bk="TOS-Terminal-Operating-System-"
local bG={"main","master"}local bH="dcdafa5342333048be0ad519911a6bd1ecffefcffde73879a4e246fc20d7fd8b"
local bl={["/tos/kernel/sha512.lua"]="434b03d1676e9eb7e02aca53400987a2a7f62a29f0a6d8065b52658af160a65a",["/tos/kernel/curve25519field.lua"]="a615df822af8d4e4cbabda79975352a5dcedc8de0ef576b5d673fbd9bdc4bb40",["/tos/kernel/ed25519.lua"]="e40ecec313398328aa7e20ff8e454660c7b611b91096495edf980e48e23985b1",["/bios.lua"]="2de9acb4900a10d90323bc017a3946d612ec8b4c9303d3418d6bf1b2106a4c86"}local bI={"","TOS-Release"}
local function aX(a)return
type(a)==aO and a~=""and
not a:find("[%c]")and a:match("^[%w%.%-_/]+$")~=nil end
local function bJ()local a=bg.list("internet")()if not a then return nil end
local b,c=pcall(bg.proxy,a)if not b then return nil end;return c end;local bq=256*1024;local bm=20;local bK=3;local br=2
local function aY(c,d,a,b)a=a or bK
local function e()if b then pcall(b)end end
for f=1,a do
local h,g,i=pcall(c.request,d,nil,{["user-agent"]="TOS-Bootstrap/"..bp})
if h and g then local m,n,j={},0,nil;local k,l=false,nil;local o=aP.uptime()+bm
while true do
local r,p,q=pcall(g.read)if not r then k=true;l=tostring(p)break end;if g.response and not j then
local t,s=pcall(g.response)if t and s then j=s end end;if p==nil then if q then k=true
l=tostring(q)end;break end
if#p>0 then n=n+#p
if n>bq then k=true;l=
"response exceeds "..bq.." bytes"break end;m[#m+1]=p;o=aP.uptime()+bm else e()bi(0)end
if aP.uptime()>o then k=true;l="timed out after "..bm.."s"break end end;pcall(function()g.close()end)if not k then if j and j~=200 then return nil,"HTTP "..
tostring(j),j end;return table.concat(m),
nil,j end;if f<a then
bi(1)end else if f<a then bi(1)end end end;return nil,"request failed after "..a.." attempt(s)"end
local function aZ(b,c,d,a,e)local f=(a~=""and("/"..a)or"")return
string.format("https://raw.githubusercontent.com/%s/%s/%s%s%s",b,c,d,f,e)end
local function bL(a)
if#a>256*1024 then return nil,"manifest exceeds 256 KB sanity cap"end;local c,d=load(a,"=manifest","t",{})if not c then return nil,
"manifest parse error: "..tostring(d)end;local e,b=pcall(c)
if
not e then return nil,"manifest run error: "..tostring(b)end
if type(b)~="table"then return nil,"manifest did not return a table"end;return b end
local function bM(a)local b={positional={}}
for d,c in ipairs(a)do
if
c=="-h"or c=="--help"or c=="-?"or c=="/?"then b.help=true elseif c=="--allow-unsigned"then
b.allowUnsigned=true elseif type(c)==aO and c:sub(1,1)=="-"then
b.unknown=b.unknown or c else b.positional[#b.positional+1]=c end end;return b end
local function bN()
print("Downloads TOS over the internet and installs it.")print()print("Usage:")
print("  bootstrap.lua [owner/repo [branch [subdir]]]")print("  bootstrap.lua --help")print()
print("With no arguments it uses the official repo")print("("..bj.."/"..bk..").")
print("A fork or another branch can be named instead.")print()print("You need:")
print("  - an Internet Card in this computer")
print("  - about 1.8 MB free for the download (it picks")print("    the drive with the most room)")print()
print("It checks every file against the release's")
print("digests, then runs the installer. The installer")
print("asks which drive TOS goes on (the boot drive is")
print("only the default), asks a few setup questions,")
print("and offers to flash the TOS BIOS. Nothing is")print("installed until you confirm.")print()
print("Run it by its full path, e.g. /bootstrap.lua.")end;local aM=bM({...})aW.clear()bF()
if aM.help or aM.unknown then if aM.unknown and
not aM.help then
aD("Unknown option: "..tostring(aM.unknown))print()end;bN()return end
if not aC then
aD("OpenOS filesystem library unavailable — cannot stage a download.")
az("Run this from OpenOS, not a bare Lua interpreter.")return end
if not load("return 1<<1")then
aD("TOS needs the Lua 5.3 or 5.4 CPU architecture.")aD("This CPU is set to Lua 5.2.")
az("Fix: take the CPU out, hold it, and sneak + right-click")
az("until it says Lua 5.3. Put it back and run this again.")az("Nothing was downloaded or changed.")return end;local aR=bJ()
if not aR then
aD("No Internet Card found on this computer.")
az("Craft one (Tier 1 is enough) and place it in this computer or")
az("server, or install from a physical disk with install.lua instead.")return end;aG("Internet Card found")print()local aF=aM.positional;local aH,aI=bj,bk
if
aF[1]then local a,b=aF[1]:match("^([^/]+)/(.+)$")if
a and b and aX(a)and aX(b)then aH,aI=a,b else
az("Ignoring malformed owner/repo argument: "..tostring(aF[1]))end end;local a_=bG
if aF[2]then if aX(aF[2])then a_={aF[2]}else
az("Ignoring malformed branch argument: "..tostring(aF[2]))end end;local bs=bI
if aF[3]~=nil then if aF[3]==""or aX(aF[3])then bs={aF[3]}else
az(
"Ignoring malformed subdir argument: "..tostring(aF[3]))end end;aG("Repository: "..aH.."/"..aI)print()
if not
bo("Download TOS from the internet and run the installer?")then print("Cancelled.")return end;print()aA(0x00AAFF)
print("--- Locating release files ---")aA(0xFFFFFF)local aQ,aN,aL
for b,a in ipairs(a_)do
for b,c in ipairs(bs)do local g=a..
(c~=""and("/"..c)or"")
io.write("  probing "..g.." ")local d=0;local f=aP.uptime()local function h()local k=aP.uptime()if k-f>=0.3 and d<40 then f=k;d=d+1
io.write(".")end end
local i=aZ(aH,aI,a,c,"/tos/system_manifest.lua")local e,j=aY(aR,i,br,h)io.write(" ")
if e and#e>0 then aA(0x00FF00)
print("found")aA(0xFFFFFF)aQ,aN,aL=a,c,e;break else aA(0xAAAAAA)print("not there ("..
tostring(j)..")")aA(0xFFFFFF)end end;if aL then break end end;print()
if not aL then
local a=aY(aR,aZ(aH,aI,a_[1],"","/system_manifest.lua"),br)
if a and#a>0 then
aD("This repo has a FLAT layout — no directory structure.")
az("system_manifest.lua is at the root, but the files it declares")
az("(/tos/kernel/init.lua and the rest) have no directories to live")
az("in. That cannot be installed from, and it cannot be repaired by")
az("downloading harder: TOS ships six separate init.lua files, and a")az("flat repo can only hold one of them.")
az("Fix: push the release tree WITH its directories (tos/, etc/,")az("usr/) to the repo, then re-run this script.")
return end
aD("Could not find a TOS release under "..aH.."/"..
aI.." on any of: "..table.concat(a_,", "))
az("If this is a fork or the layout changed, point at it directly:")
az("  bootstrap.lua "..aH.."/"..aI.." <branch> <subdir>")return end;local aS,bO=bL(aL)if not aS then
aD("Cannot parse the downloaded manifest: "..tostring(bO))return end
aG("Using "..
aH.."/"..
aI.."@"..aQ..
(
aN~=""and("/"..aN)or"").." ("..#aS.." files declared)")print()
local bt=assert(load([==[
local function sha256hex(msg)                  --[[TEST-EXTRACT]]
  local K = {
    0x428a2f98, 0x71374491, 0xb5c0fbcf, 0xe9b5dba5, 0x3956c25b, 0x59f111f1, 0x923f82a4, 0xab1c5ed5,
    0xd807aa98, 0x12835b01, 0x243185be, 0x550c7dc3, 0x72be5d74, 0x80deb1fe, 0x9bdc06a7, 0xc19bf174,
    0xe49b69c1, 0xefbe4786, 0x0fc19dc6, 0x240ca1cc, 0x2de92c6f, 0x4a7484aa, 0x5cb0a9dc, 0x76f988da,
    0x983e5152, 0xa831c66d, 0xb00327c8, 0xbf597fc7, 0xc6e00bf3, 0xd5a79147, 0x06ca6351, 0x14292967,
    0x27b70a85, 0x2e1b2138, 0x4d2c6dfc, 0x53380d13, 0x650a7354, 0x766a0abb, 0x81c2c92e, 0x92722c85,
    0xa2bfe8a1, 0xa81a664b, 0xc24b8b70, 0xc76c51a3, 0xd192e819, 0xd6990624, 0xf40e3585, 0x106aa070,
    0x19a4c116, 0x1e376c08, 0x2748774c, 0x34b0bcb5, 0x391c0cb3, 0x4ed8aa4a, 0x5b9cca4f, 0x682e6ff3,
    0x748f82ee, 0x78a5636f, 0x84c87814, 0x8cc70208, 0x90befffa, 0xa4506ceb, 0xbef9a3f7, 0xc67178f2,
  }
  local M = 0xFFFFFFFF
  local function rr(x, n) return ((x >> n) | (x << (32 - n))) & M end
  local len = #msg
  msg = msg .. "\128" .. string.rep("\0", (55 - len) % 64) .. string.pack(">I8", len * 8)
  local h = { 0x6a09e667, 0xbb67ae85, 0x3c6ef372, 0xa54ff53a,
              0x510e527f, 0x9b05688c, 0x1f83d9ab, 0x5be0cd19 }
  local w = {}
  for p = 1, #msg, 64 do
    for i = 0, 15 do w[i + 1] = string.unpack(">I4", msg, p + i * 4) end
    for i = 17, 64 do
      local x, y = w[i - 15], w[i - 2]
      w[i] = (w[i - 16] + (rr(x, 7) ~ rr(x, 18) ~ (x >> 3)) + w[i - 7]
        + (rr(y, 17) ~ rr(y, 19) ~ (y >> 10))) & M
    end
    local a, b, c, d, e, f, g, t = h[1], h[2], h[3], h[4], h[5], h[6], h[7], h[8]
    for i = 1, 64 do
      local t1 = (t + (rr(e, 6) ~ rr(e, 11) ~ rr(e, 25)) + ((e & f) ~ (~e & g)) + K[i] + w[i]) & M
      local t2 = ((rr(a, 2) ~ rr(a, 13) ~ rr(a, 22)) + ((a & b) ~ (a & c) ~ (b & c))) & M
      t, g, f, e, d, c, b, a = g, f, e, (d + t1) & M, c, b, a, (t1 + t2) & M
    end
    h[1], h[2], h[3], h[4] = (h[1] + a) & M, (h[2] + b) & M, (h[3] + c) & M, (h[4] + d) & M
    h[5], h[6], h[7], h[8] = (h[5] + e) & M, (h[6] + f) & M, (h[7] + g) & M, (h[8] + t) & M
  end
  return (string.format("%08x%08x%08x%08x%08x%08x%08x%08x", table.unpack(h)))
end                                            --[[/TEST-EXTRACT]]
return sha256hex
]==],"=sha256hex","t",_ENV))()local ba={}for b,a in ipairs(aS)do
if
type(a)=="table"and type(a.path)==aO and
type(a.hash)==aO and#a.hash==64 then ba[a.path]=a.hash:lower()end end
local bP={string=string,table=table,math=math,tonumber=tonumber,tostring=tostring,type=type,select=select,ipairs=ipairs,pairs=pairs,pcall=pcall,error=error,assert=assert,setmetatable=setmetatable}
local function bQ(aL,a,b,c,d,e,f)if type(c)~="table"then
return nil,"this copy of bootstrap.lua is not from a release build"end
local i=a("/tos/system_manifest.sig")if not i then return nil,"the release has no signature"end
local j=load(i,"=signature","t",{})local k,g=false,nil;if j then k,g=pcall(j)end
if not k or type(g)~="table"or
type(g.sig)~=aO then return nil,"its signature cannot be read"end
if g.key~=b then return nil,"it is signed with a different key"end
local h={["kernel.process"]={yieldCooperative=f or function()end}}
local l={require=function(p)return
h[p]or error("verifier wants "..tostring(p))end}for p,q in pairs(d)do l[p]=q end
for q,p in
ipairs({{"kernel.sha512","/tos/kernel/sha512.lua"},{"kernel.curve25519field","/tos/kernel/curve25519field.lua"},{"kernel.ed25519","/tos/kernel/ed25519.lua"}})do local r=a(p[2])
if not r then return nil,"could not fetch "..p[2]end;if e(r)~=c[p[2]]then
return nil,p[2].." is not the file this bootstrap was built with"end
local t=load(r,"="..p[2],"t",l)local u,s=false,nil;if t then u,s=pcall(t)end;if not u or type(s)~="table"then return nil,
"the verifier did not load"end;h[p[1]]=s end
local function m(p)return
(p:gsub("%x%x",function(q)return string.char(tonumber(q,16))end))end
local n,o=pcall(h["kernel.ed25519"].verify,aL,m(g.sig),m(b))if n and o then return true end
return nil,"its signature does not match its manifest"end;local bu=false
do local b=aH==bj and aI==bk and aQ=="main"
io.write("  checking the publisher's signature... ")
local c,a=bQ(aL,function(d)return aY(aR,aZ(aH,aI,aQ,aN,d))end,bH,bl,bP,bt,function()
aP.pullSignal(0)end)
if c then bu=true;aA(0x00FF00)print("valid")aA(0xFFFFFF)
aG("This release is the one the publisher signed.")elseif b and not aM.allowUnsigned then aA(0xFF0000)print("REFUSED")
aA(0xFFFFFF)
aD("This release cannot be trusted: "..tostring(a)..".")
aD("Nothing was downloaded or installed. Try again later: a release")
aD("is signed by hand. --allow-unsigned goes ahead anyway, and then")aD("nothing vouches for what this machine runs.")
return else aA(0xFFFF00)print("none")aA(0xFFFFFF)
az("Not the publisher's signed release: "..
tostring(a)..".")
az("Nothing vouches for this code but the place it came from.")end;print()end;local bR,bv={hex=bt},next(ba)~=nil
if bv then local a=0;for b in pairs(ba)do a=a+1 end
aG(a..

" of "..#aS.." files carry a digest and will be verified")print()else
az("This release ships no digests, so downloads cannot be verified.")print()end
local function bb(a)local e,b=pcall(aC.get,a)if not e or not b then return nil end
local f,c=pcall(b.spaceTotal)local g,d=pcall(b.spaceUsed)
if
not(f and g)or type(c)~="number"or type(d)~="number"then return nil end;if c<=0 then return nil end;return c-d end
local function aT(a)return string.format("%.0f KB",a/1024)end
local function aU(a)if not aC.exists(a)then return true end
if aC.isDirectory(a)then local c={}
local e,d=pcall(aC.list,a)if e and d then
if type(d)=="function"then for f in d do c[#c+1]=f end elseif type(d)=="table"then for g,f in
ipairs(d)do c[#c+1]=f end end end;for g,f in
ipairs(c)do
local h=a.."/"..tostring(f):gsub("/$","")aU(h)end end;local b=pcall(aC.remove,a)
return b and not aC.exists(a)end;local bn=1792*1024;local aB,aV
do local a={}if aC.isDirectory("/tmp")then
a[#a+1]={"/tmp/tos-netinstall","/tmp"}end;if aC.isDirectory("/home")then
a[#a+1]={"/home/tos-netinstall","/home"}end
a[#a+1]={"/tos-netinstall-tmp","/"}local c,b;for e,d in ipairs(a)do local f=bb(d[2])
if f and(not b or f>b)then c,b=d[1],f end end
aB=c or
((aC.isDirectory("/tmp")and
"/tmp/tos-netinstall")or"/tos-netinstall-tmp")aV=b
if aV then
aG("Staging in "..aB.." ("..aT(aV).." free)")
if aV<bn then
az("That is under the ~"..aT(bn).." the release needs.")
az("The download will likely run out of space partway through.")
az("Free some room, or install from a disk instead.")
if not bo("Download anyway?","n")then print("Cancelled.")return end end end end;if aC.exists(aB)then
az("Removing a stale staging directory from a previous run: "..aB)aU(aB)end;if not
aC.makeDirectory(aB)then
aD("Cannot create staging directory: "..aB)return end;local aJ,bc={},{}for b,a in ipairs(aS)do
if

type(a)=="table"and type(a.path)==aO and not bc[a.path]then bc[a.path]=true;aJ[#aJ+1]=a.path end end;if not bc[bz]then aJ[#
aJ+1]=bz end
if not bc[bf]then aJ[#aJ+1]=bf end
local function bS(a,b,c,d)local e=c(a,"w")if not e then return false,"open"end
local f,g=pcall(e.write,e,b)local h,i=true,true
if f and g and e.flush then h,i=pcall(e.flush,e)end;pcall(e.close,e)if f and g and h and i and d(a)==#b then
return true end;return false,"write"end;aA(0x00AAFF)
print("--- Downloading "..#aJ.." files ---")aA(0xFFFFFF)local bd,aK=0,0;local aE={}local bw=false
for b,a in ipairs(aJ)do
local e=a:match("^(.+)/[^/]+$")if e then local g=""
for h in e:gmatch("[^/]+")do g=g.."/"..h;if not aC.isDirectory(aB..g)then aC.makeDirectory(
aB..g)end end end
local f=aZ(aH,aI,aQ,aN,a)local c,d
if a=="/tos/system_manifest.lua"and aL then c=aL else c,d=aY(aR,f)end
if c then local g=bv and ba[a]or nil;if not g and bu and a==bf and
type(bl)=="table"then g=bl[bf]end;if g and
bR.hex(c)~=g then aK=aK+1
aE[#aE+1]=a..": DIGEST MISMATCH (corrupt or tampered)"c=nil end end
if c then local g=aB..a;local i,h=bS(g,c,io.open,aC.size)
if i then bd=bd+1 else aK=aK+1;if h~="open"then
pcall(aC.remove,g)end;local j=bb(aB)if j and j<#c+512 then bw=true
aE[#aE+1]=a..
": OUT OF SPACE ("..aT(j).." free)"break end
aE[#aE+1]=a..
(h=="open"and
": cannot open staging file for write"or": write did not complete")end elseif d==nil then else
if a==bf then else aK=aK+1;aE[#aE+1]=a..": "..tostring(d)end end;if b%10 ==0 or b==#aJ then
io.write(string.format("\r  %d/%d files (%d failed)   ",b,#aJ,aK))end end;print()print()
if bw then
aD("Ran out of space in "..
aB.." after "..bd.." file(s).")print()
az("The release needs roughly "..aT(bn).." of scratch space, and")
az("this filesystem does not have it. Nothing was written outside")
az(aB..", and the target disk was never touched.")print()az("Options, in the order worth trying:")
az("  - Install from a floppy or install disk: no scratch space needed.")
az("  - Free space on a larger drive; bootstrap stages wherever there")
az("    is the most room, so it will pick it up automatically.")
az("  - On a machine with only a small tmpfs, an installed HDD with")
az("    free space is enough -- it does not have to be the target.")aU(aB)return end
if aK==0 then aG("Downloaded "..bd.." files")else aD(aK..
" file(s) failed to download:")for a=1,math.min(5,#aE)do az(
"  "..aE[a])end;if#aE>5 then
az("  (+".. (#aE-5)..by)end end;print()
do local a={}
for c,b in ipairs(aE)do if not b:find("DIGEST MISMATCH",1,true)then a[#a+
1]=b end end
if#a>0 then
aD(#a.." file(s) never made it into the staging tree:")for b=1,math.min(8,#a)do az("  "..a[b])end;if#a>8 then az("  (+"..
(#a-8)..by)end;print()
aD("Refusing to install an incomplete release.")
az("Installing anyway would produce a machine that boots and is")
az("quietly missing pieces -- that is how a release once shipped")
az("without the file holding most of the shell's commands.")print()
az("Retry: these are usually transient. If the same file fails")
az("every time, the release is broken; install from a disk and")az("report which file.")aU(aB)return end end
do local a={}for c,b in ipairs(aE)do
if b:find("DIGEST MISMATCH",1,true)then a[#a+1]=b end end
if#a>0 then
aD(#a..
" file(s) did not match the digest the manifest declares:")for b=1,math.min(8,#a)do az("  "..a[b])end;if#a>8 then az("  (+"..
(#a-8)..by)end;print()
aD(
"Refusing to install. Nothing was written outside "..aB..".")
az("Most likely: a release was published in the last few minutes and")
az("the download caught it half-updated — the host serves cached files")
az("for a while after a push. Wait five minutes and retry; that fixes")
az("this on its own, and no wait is needed for a disk install.")print()
az("If it repeats after that, treat it as real: a mangling proxy or a")
az("truncated transfer looks the same as tampering from here, and so")
az("does a release that is not what it claims. Install from a disk.")return end end;local be=aB..bz
local bT=aC.exists(be)and(aC.size(be)or 0)>0
if not bT then
aD("install.lua did not download successfully — nothing to hand off to.")
az("Retry, or point at the release directly if the layout is nonstandard:")
az("  bootstrap.lua "..
aH.."/"..aI.." "..
aQ.. (aN~=""and(" "..aN)or" \"\""))return end;aA(0x00AAFF)
print("--- Handing off to install.lua ---")aA(0xFFFFFF)aG("Staged at "..aB)print()
local bx,bU=loadfile(be)
if not bx then
aD("Downloaded install.lua does not parse: "..tostring(bU))
az("The file may have been corrupted in transit — try again.")return end
local function bV(a)if type(a)~=aO or a==""then return nil end;local b=a;if
b:sub(1,1)~="/"then b="/"..b end;if b:find("/",2,true)then return nil end;return b end
do
local a=bV(
(os.getenv and os.getenv("_"))or(arg and arg[0])or nil)
if a and aC.exists(a)and not aC.isDirectory(a)then
if
pcall(aC.remove,a)and not aC.exists(a)then
aG("Removed "..
a.." (re-download it with the same one-liner)")else
az("Could not remove "..a.."; delete it when convenient.")end end end;local bW,bX=pcall(bx,aB,"--temporary")
if not bW then
aD("install.lua exited with an error: "..
tostring(bX))az("You can retry it directly:")
az("  "..be.." "..aB)
az("Leaving the staging tree in place so a retry needs no re-download.")return end
do local a=aV and bb(aB)
if not aC.exists(aB)then elseif aU(aB)then local b=bb("/")if b and a then
aG(
"Removed the staging copy ("..aT(b).." free now)")else
aG("Removed the staging copy from "..aB)end else
az(
"Could not remove the staging copy at "..aB..".")
az("It is a full second copy of the release; delete it to reclaim")az("the space: rm -r "..aB)end end