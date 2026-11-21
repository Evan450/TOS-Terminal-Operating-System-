local bs,bt,bu,aK=" more)","/bios.lua","/install.lua","string"
local bc=require("component")local aL=require("computer")local aT=require("term")local az=nil;pcall(function()
az=require("filesystem")end)
local bd=bc.gpu;local function ax(a)
if bd and bd.setForeground then pcall(bd.setForeground,a)end end;local function aD(a)ax(0x00FF00)
print("  + "..a)ax(0xFFFFFF)end;local function aw(a)ax(0xFFFF00)
print("  ! "..a)ax(0xFFFFFF)end;local function aA(a)ax(0xFF0000)
print("  X "..a)ax(0xFFFFFF)end;local function bv(b,a,c)if not b or type(a)~=aK then return
nil end;a=a:gsub("\r?\n$","")
if a==""then return c end;return a end
local function bw(c,b,a)
ax(0xFFFF00)io.write(c)if b then ax(0xAAAAAA)
io.write(" ["..table.concat(b,"/").."]")end;if a then ax(0x888888)
io.write(" (default: "..a..")")end;ax(0xFFFFFF)io.write(": ")local d,e
if aT and
aT.read then d,e=pcall(aT.read)else d,e=pcall(io.read)end;local f=bv(d,e,a)if f==nil then print()end;return f end;local function bj(a,b)local c=bw(a,{"y","n"},b or"y")
return c~=nil and(c:lower()=="y"or
c:lower()=="yes")end;local function be(a)if os.sleep then
pcall(os.sleep,a)end end;local bk="1.0.0"
local bx={"████████  ████████  ████████","   ██     ██    ██  ██      ","   ██     ██    ██  ████████","   ██     ██    ██        ██","   ██     ████████  ████████"}
local function by()ax(0x00AAFF)for b,a in ipairs(bx)do print("   "..a)end
ax(0xFFFFFF)print()ax(0x00FF66)print("   Strata Systems LLC")
ax(0xFFFFFF)ax(0xAAAAAA)
print("   Terminal Operating System — Network Bootstrap v"..bk)ax(0xFFFFFF)print()end;local bf="Evan450"local bg="TOS-Terminal-Operating-System-"
local bz={"main","master"}local bA="dcdafa5342333048be0ad519911a6bd1ecffefcffde73879a4e246fc20d7fd8b"
local bB={["/tos/kernel/sha512.lua"]="434b03d1676e9eb7e02aca53400987a2a7f62a29f0a6d8065b52658af160a65a",["/tos/kernel/curve25519field.lua"]="a615df822af8d4e4cbabda79975352a5dcedc8de0ef576b5d673fbd9bdc4bb40",["/tos/kernel/ed25519.lua"]="e40ecec313398328aa7e20ff8e454660c7b611b91096495edf980e48e23985b1"}local bC={"","TOS-Release"}
local function aU(a)return
type(a)==aK and a~=""and
not a:find("[%c]")and a:match("^[%w%.%-_/]+$")~=nil end
local function bD()local a=bc.list("internet")()if not a then return nil end
local b,c=pcall(bc.proxy,a)if not b then return nil end;return c end;local bl=256*1024;local bh=20;local bE=3;local bm=2
local function aV(c,d,a,b)a=a or bE
local function e()if b then pcall(b)end end
for f=1,a do
local h,g,i=pcall(c.request,d,nil,{["user-agent"]="TOS-Bootstrap/"..bk})
if h and g then local m,n,j={},0,nil;local k,l=false,nil;local o=aL.uptime()+bh
while true do
local r,p,q=pcall(g.read)if not r then k=true;l=tostring(p)break end;if g.response and not j then
local t,s=pcall(g.response)if t and s then j=s end end;if p==nil then if q then k=true
l=tostring(q)end;break end
if#p>0 then n=n+#p
if n>bl then k=true;l=
"response exceeds "..bl.." bytes"break end;m[#m+1]=p;o=aL.uptime()+bh else e()be(0)end
if aL.uptime()>o then k=true;l="timed out after "..bh.."s"break end end;pcall(function()g.close()end)if not k then if j and j~=200 then return nil,"HTTP "..
tostring(j),j end;return table.concat(m),
nil,j end;if f<a then
be(1)end else if f<a then be(1)end end end;return nil,"request failed after "..a.." attempt(s)"end
local function aW(b,c,d,a,e)local f=(a~=""and("/"..a)or"")return
string.format("https://raw.githubusercontent.com/%s/%s/%s%s%s",b,c,d,f,e)end
local function bF(a)
if#a>256*1024 then return nil,"manifest exceeds 256 KB sanity cap"end;local c,d=load(a,"=manifest","t",{})if not c then return nil,
"manifest parse error: "..tostring(d)end;local e,b=pcall(c)
if
not e then return nil,"manifest run error: "..tostring(b)end
if type(b)~="table"then return nil,"manifest did not return a table"end;return b end
local function bG(a)local b={positional={}}
for d,c in ipairs(a)do
if
c=="-h"or c=="--help"or c=="-?"or c=="/?"then b.help=true elseif c=="--allow-unsigned"then
b.allowUnsigned=true elseif type(c)==aK and c:sub(1,1)=="-"then
b.unknown=b.unknown or c else b.positional[#b.positional+1]=c end end;return b end
local function bH()
print("Downloads TOS over the internet and installs it.")print()print("Usage:")
print("  bootstrap.lua [owner/repo [branch [subdir]]]")print("  bootstrap.lua --help")print()
print("With no arguments it uses the official repo")print("("..bf.."/"..bg..").")
print("A fork or another branch can be named instead.")print()print("You need:")
print("  - an Internet Card in this computer")
print("  - about 1.5 MB free for the download (it picks")print("    the drive with the most room)")print()
print("It checks every file against the release's")
print("digests, then runs the installer. The installer")
print("asks which drive TOS goes on (the boot drive is")
print("only the default), asks a few setup questions,")
print("and offers to flash the TOS BIOS. Nothing is")print("installed until you confirm.")print()
print("Run it by its full path, e.g. /bootstrap.lua.")end;local aI=bG({...})aT.clear()by()
if aI.help or aI.unknown then if aI.unknown and
not aI.help then
aA("Unknown option: "..tostring(aI.unknown))print()end;bH()return end
if not az then
aA("OpenOS filesystem library unavailable — cannot stage a download.")
aw("Run this from OpenOS, not a bare Lua interpreter.")return end
if not load("return 1<<1")then
aA("TOS needs the Lua 5.3 or 5.4 CPU architecture.")aA("This CPU is set to Lua 5.2.")
aw("Fix: take the CPU out, hold it, and sneak + right-click")
aw("until it says Lua 5.3. Put it back and run this again.")aw("Nothing was downloaded or changed.")return end;local aO=bD()
if not aO then
aA("No Internet Card found on this computer.")
aw("Craft one (Tier 1 is enough) and place it in this computer or")
aw("server, or install from a physical disk with install.lua instead.")return end;aD("Internet Card found")print()local aC=aI.positional;local aE,aF=bf,bg
if
aC[1]then local a,b=aC[1]:match("^([^/]+)/(.+)$")if
a and b and aU(a)and aU(b)then aE,aF=a,b else
aw("Ignoring malformed owner/repo argument: "..tostring(aC[1]))end end;local aX=bz
if aC[2]then if aU(aC[2])then aX={aC[2]}else
aw("Ignoring malformed branch argument: "..tostring(aC[2]))end end;local bn=bC
if aC[3]~=nil then if aC[3]==""or aU(aC[3])then bn={aC[3]}else
aw(
"Ignoring malformed subdir argument: "..tostring(aC[3]))end end;aD("Repository: "..aE.."/"..aF)print()
if not
bj("Download TOS from the internet and run the installer?")then print("Cancelled.")return end;print()ax(0x00AAFF)
print("--- Locating release files ---")ax(0xFFFFFF)local aM,aJ,aN
for b,a in ipairs(aX)do
for b,c in ipairs(bn)do local g=a..
(c~=""and("/"..c)or"")
io.write("  probing "..g.." ")local d=0;local f=aL.uptime()local function h()local k=aL.uptime()if k-f>=0.3 and d<40 then f=k;d=d+1
io.write(".")end end
local i=aW(aE,aF,a,c,"/tos/system_manifest.lua")local e,j=aV(aO,i,bm,h)io.write(" ")
if e and#e>0 then ax(0x00FF00)
print("found")ax(0xFFFFFF)aM,aJ,aN=a,c,e;break else ax(0xAAAAAA)print("not there ("..
tostring(j)..")")ax(0xFFFFFF)end end;if aN then break end end;print()
if not aN then
local a=aV(aO,aW(aE,aF,aX[1],"","/system_manifest.lua"),bm)
if a and#a>0 then
aA("This repo has a FLAT layout — no directory structure.")
aw("system_manifest.lua is at the root, but the files it declares")
aw("(/tos/kernel/init.lua and the rest) have no directories to live")
aw("in. That cannot be installed from, and it cannot be repaired by")
aw("downloading harder: TOS ships six separate init.lua files, and a")aw("flat repo can only hold one of them.")
aw("Fix: push the release tree WITH its directories (tos/, etc/,")aw("usr/) to the repo, then re-run this script.")
return end
aA("Could not find a TOS release under "..aE.."/"..
aF.." on any of: "..table.concat(aX,", "))
aw("If this is a fork or the layout changed, point at it directly:")
aw("  bootstrap.lua "..aE.."/"..aF.." <branch> <subdir>")return end;local aP,bI=bF(aN)if not aP then
aA("Cannot parse the downloaded manifest: "..tostring(bI))return end
aD("Using "..
aE.."/"..
aF.."@"..aM..
(
aJ~=""and("/"..aJ)or"").." ("..#aP.." files declared)")print()
local bo=assert(load([==[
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
]==],"=sha256hex","t",_ENV))()local aY={}for b,a in ipairs(aP)do
if
type(a)=="table"and type(a.path)==aK and
type(a.hash)==aK and#a.hash==64 then aY[a.path]=a.hash:lower()end end
local bJ={string=string,table=table,math=math,tonumber=tonumber,tostring=tostring,type=type,select=select,ipairs=ipairs,pairs=pairs,pcall=pcall,error=error,assert=assert,setmetatable=setmetatable}
local function bK(aN,a,b,c,d,e,f)if type(c)~="table"then
return nil,"this copy of bootstrap.lua is not from a release build"end
local i=a("/tos/system_manifest.sig")if not i then return nil,"the release has no signature"end
local j=load(i,"=signature","t",{})local k,g=false,nil;if j then k,g=pcall(j)end
if not k or type(g)~="table"or
type(g.sig)~=aK then return nil,"its signature cannot be read"end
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
local n,o=pcall(h["kernel.ed25519"].verify,aN,m(g.sig),m(b))if n and o then return true end
return nil,"its signature does not match its manifest"end
do local b=aE==bf and aF==bg and aM=="main"
io.write("  checking the publisher's signature... ")
local c,a=bK(aN,function(d)return aV(aO,aW(aE,aF,aM,aJ,d))end,bA,bB,bJ,bo,function()
aL.pullSignal(0)end)
if c then ax(0x00FF00)print("valid")ax(0xFFFFFF)
aD("This release is the one the publisher signed.")elseif b and not aI.allowUnsigned then ax(0xFF0000)print("REFUSED")
ax(0xFFFFFF)
aA("This release cannot be trusted: "..tostring(a)..".")
aA("Nothing was downloaded or installed. Try again later: a release")
aA("is signed by hand. --allow-unsigned goes ahead anyway, and then")aA("nothing vouches for what this machine runs.")
return else ax(0xFFFF00)print("none")ax(0xFFFFFF)
aw("Not the publisher's signed release: "..
tostring(a)..".")
aw("Nothing vouches for this code but the place it came from.")end;print()end;local bL,bp={hex=bo},next(aY)~=nil
if bp then local a=0;for b in pairs(aY)do a=a+1 end
aD(a..

" of "..#aP.." files carry a digest and will be verified")print()else
aw("This release ships no digests, so downloads cannot be verified.")print()end
local function aZ(a)local e,b=pcall(az.get,a)if not e or not b then return nil end
local f,c=pcall(b.spaceTotal)local g,d=pcall(b.spaceUsed)
if
not(f and g)or type(c)~="number"or type(d)~="number"then return nil end;if c<=0 then return nil end;return c-d end
local function aQ(a)return string.format("%.0f KB",a/1024)end
local function aR(a)if not az.exists(a)then return true end
if az.isDirectory(a)then local c={}
local e,d=pcall(az.list,a)if e and d then
if type(d)=="function"then for f in d do c[#c+1]=f end elseif type(d)=="table"then for g,f in
ipairs(d)do c[#c+1]=f end end end;for g,f in
ipairs(c)do
local h=a.."/"..tostring(f):gsub("/$","")aR(h)end end;local b=pcall(az.remove,a)
return b and not az.exists(a)end;local bi=1536*1024;local ay,aS
do local a={}if az.isDirectory("/tmp")then
a[#a+1]={"/tmp/tos-netinstall","/tmp"}end;if az.isDirectory("/home")then
a[#a+1]={"/home/tos-netinstall","/home"}end
a[#a+1]={"/tos-netinstall-tmp","/"}local c,b;for e,d in ipairs(a)do local f=aZ(d[2])
if f and(not b or f>b)then c,b=d[1],f end end
ay=c or
((az.isDirectory("/tmp")and
"/tmp/tos-netinstall")or"/tos-netinstall-tmp")aS=b
if aS then
aD("Staging in "..ay.." ("..aQ(aS).." free)")
if aS<bi then
aw("That is under the ~"..aQ(bi).." the release needs.")
aw("The download will likely run out of space partway through.")
aw("Free some room, or install from a disk instead.")
if not bj("Download anyway?","n")then print("Cancelled.")return end end end end;if az.exists(ay)then
aw("Removing a stale staging directory from a previous run: "..ay)aR(ay)end;if not
az.makeDirectory(ay)then
aA("Cannot create staging directory: "..ay)return end;local aG,a_={},{}for b,a in ipairs(aP)do
if

type(a)=="table"and type(a.path)==aK and not a_[a.path]then a_[a.path]=true;aG[#aG+1]=a.path end end;if not a_[bu]then aG[#
aG+1]=bu end
if not a_[bt]then aG[#aG+1]=bt end
local function bM(a,b,c,d)local e=c(a,"w")if not e then return false,"open"end
local f,g=pcall(e.write,e,b)local h,i=true,true
if f and g and e.flush then h,i=pcall(e.flush,e)end;pcall(e.close,e)if f and g and h and i and d(a)==#b then
return true end;return false,"write"end;ax(0x00AAFF)
print("--- Downloading "..#aG.." files ---")ax(0xFFFFFF)local ba,aH=0,0;local aB={}local bq=false
for b,a in ipairs(aG)do
local d=a:match("^(.+)/[^/]+$")if d then local g=""
for h in d:gmatch("[^/]+")do g=g.."/"..h;if not az.isDirectory(ay..g)then az.makeDirectory(
ay..g)end end end
local f=aW(aE,aF,aM,aJ,a)local c,e=aV(aO,f)
if c then local g=bp and aY[a]or nil;if
g and bL.hex(c)~=g then aH=aH+1
aB[#aB+1]=a..": DIGEST MISMATCH (corrupt or tampered)"c=nil end end
if c then local g=ay..a;local i,h=bM(g,c,io.open,az.size)
if i then ba=ba+1 else aH=aH+1;if h~="open"then
pcall(az.remove,g)end;local j=aZ(ay)if j and j<#c+512 then bq=true
aB[#aB+1]=a..
": OUT OF SPACE ("..aQ(j).." free)"break end
aB[#aB+1]=a..
(h=="open"and
": cannot open staging file for write"or": write did not complete")end elseif e==nil then else
if a==bt then else aH=aH+1;aB[#aB+1]=a..": "..tostring(e)end end;if b%10 ==0 or b==#aG then
io.write(string.format("\r  %d/%d files (%d failed)   ",b,#aG,aH))end end;print()print()
if bq then
aA("Ran out of space in "..
ay.." after "..ba.." file(s).")print()
aw("The release needs roughly "..aQ(bi).." of scratch space, and")
aw("this filesystem does not have it. Nothing was written outside")
aw(ay..", and the target disk was never touched.")print()aw("Options, in the order worth trying:")
aw("  - Install from a floppy or install disk: no scratch space needed.")
aw("  - Free space on a larger drive; bootstrap stages wherever there")
aw("    is the most room, so it will pick it up automatically.")
aw("  - On a machine with only a small tmpfs, an installed HDD with")
aw("    free space is enough -- it does not have to be the target.")aR(ay)return end
if aH==0 then aD("Downloaded "..ba.." files")else aA(aH..
" file(s) failed to download:")for a=1,math.min(5,#aB)do aw(
"  "..aB[a])end;if#aB>5 then
aw("  (+".. (#aB-5)..bs)end end;print()
do local a={}
for c,b in ipairs(aB)do if not b:find("DIGEST MISMATCH",1,true)then a[#a+
1]=b end end
if#a>0 then
aA(#a.." file(s) never made it into the staging tree:")for b=1,math.min(8,#a)do aw("  "..a[b])end;if#a>8 then aw("  (+"..
(#a-8)..bs)end;print()
aA("Refusing to install an incomplete release.")
aw("Installing anyway would produce a machine that boots and is")
aw("quietly missing pieces -- that is how a release once shipped")
aw("without the file holding most of the shell's commands.")print()
aw("Retry: these are usually transient. If the same file fails")
aw("every time, the release is broken; install from a disk and")aw("report which file.")aR(ay)return end end
do local a={}for c,b in ipairs(aB)do
if b:find("DIGEST MISMATCH",1,true)then a[#a+1]=b end end
if#a>0 then
aA(#a..
" file(s) did not match the digest the manifest declares:")for b=1,math.min(8,#a)do aw("  "..a[b])end;if#a>8 then aw("  (+"..
(#a-8)..bs)end;print()
aA(
"Refusing to install. Nothing was written outside "..ay..".")
aw("Most likely: a release was published in the last few minutes and")
aw("the download caught it half-updated — the host serves cached files")
aw("for a while after a push. Wait five minutes and retry; that fixes")
aw("this on its own, and no wait is needed for a disk install.")print()
aw("If it repeats after that, treat it as real: a mangling proxy or a")
aw("truncated transfer looks the same as tampering from here, and so")
aw("does a release that is not what it claims. Install from a disk.")return end end;local bb=ay..bu
local bN=az.exists(bb)and(az.size(bb)or 0)>0
if not bN then
aA("install.lua did not download successfully — nothing to hand off to.")
aw("Retry, or point at the release directly if the layout is nonstandard:")
aw("  bootstrap.lua "..
aE.."/"..aF.." "..
aM.. (aJ~=""and(" "..aJ)or" \"\""))return end;ax(0x00AAFF)
print("--- Handing off to install.lua ---")ax(0xFFFFFF)aD("Staged at "..ay)print()
local br,bO=loadfile(bb)
if not br then
aA("Downloaded install.lua does not parse: "..tostring(bO))
aw("The file may have been corrupted in transit — try again.")return end
local function bP(a)if type(a)~=aK or a==""then return nil end;local b=a;if
b:sub(1,1)~="/"then b="/"..b end;if b:find("/",2,true)then return nil end;return b end
do
local a=bP(
(os.getenv and os.getenv("_"))or(arg and arg[0])or nil)
if a and az.exists(a)and not az.isDirectory(a)then
if
pcall(az.remove,a)and not az.exists(a)then
aD("Removed "..
a.." (re-download it with the same one-liner)")else
aw("Could not remove "..a.."; delete it when convenient.")end end end;local bQ,bR=pcall(br,ay,"--temporary")
if not bQ then
aA("install.lua exited with an error: "..
tostring(bR))aw("You can retry it directly:")
aw("  "..bb.." "..ay)
aw("Leaving the staging tree in place so a retry needs no re-download.")return end
do local a=aS and aZ(ay)
if not az.exists(ay)then elseif aR(ay)then local b=aZ("/")if b and a then
aD(
"Removed the staging copy ("..aQ(b).." free now)")else
aD("Removed the staging copy from "..ay)end else
aw(
"Could not remove the staging copy at "..ay..".")
aw("It is a full second copy of the release; delete it to reclaim")aw("the space: rm -r "..ay)end end