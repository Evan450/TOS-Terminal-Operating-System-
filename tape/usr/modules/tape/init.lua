
local bI,aQ,bd,bJ,bK,bL,aW,bM,bN,bO,bv,bP=" %-6s  %-8s  %s","No tape inserted.","archive","cannot be read","decrypt","encrypt","encrypted","tape_drive","the write was refused","vault module unavailable","volume","write failed: "local aX=require("component")local aR=require("computer")local aI=fs
local aY={}local aZ="TOS\x01"local aT="TOS\x00"local bi=1;local bQ=1;local aM=8192;local bw="TVAULT1\0"
local bx="TVAULT2\0"local bj=114;local by=47
local function aN(a)if a then for c in aX.list(bM)do
if c:sub(1,#a)==a then return aX.proxy(c)end end
return nil,"No tape drive matching: "..a end
local b=aX.list(bM)()if b then return aX.proxy(b)end;return nil,"No tape drive found"end;local be={}local function bz(a,b,c)local d=a and a.address;if not d then return end;be[d]=be[d]or{}
be[d][b]=c end
local function bf(a,b)
local c=a and a.address;local d=c and be[c]return d and d[b]or nil end;local function bR(a)
return string.char(math.floor(a/256)%256,a%256)end;local function bk(a)
return a:byte(1)*256+a:byte(2)end
local function bA(a)
local b=math.floor(a/16777216)%256;local c=math.floor(a/65536)%256
local d=math.floor(a/256)%256;local e=a%256;return string.char(b,c,d,e)end
local function bg(a)return
a:byte(1)*16777216+a:byte(2)*65536+a:byte(3)*256+a:byte(4)end;local function bl(a)local b=0
for c=1,#a do b=(b+a:byte(c))%4294967296 end;return b end
local function aK(b,a)local d={}local c=a;while c>0 do
local e=b.read(math.min(c,aM))if not e or#e==0 then return nil end;if#e==a then return e end;d[#d+1]=e;c=c-
#e end;return
table.concat(d)end;local function a_(b,a)local c=0
while c<#a do local d=a:sub(c+1,c+aM)b.write(d)c=c+#d end end;local function aL(a)
a.seek(-a.getSize())end
local function aS(a,b)aL(a)if b>0 then a.seek(b)end end;local ba="The tape was taken out while it was being written."local function aU(a,b)
local c,d=pcall(a.getPosition)return not c or d==b end;local function bm(a)return
(a.getSize()or 0)-1 end;local function bB(b,a,c)
local d=c+#a>=b.getSize()a_(b,d and a:sub(1,-2)or a)if d then
b.write(a:byte(-1))end end
local function bn(a,b)
local d,f=aI.open(a,"r")if not d then return nil,f end;local c=0
local g,e,h=pcall(function()
while true do local i,j="",true;while j and#i<aM do
local k,l=d:read(aM-#i)if not k and l then return nil,l end;j=k~=nil and k~=""
if j then i=i..k end end
if i~=""then
local k,l=b(i)if k==false then return nil,l end;c=c+#i;if c% (aM*8)==0 then
aR.pullSignal(0)end end;if not j then return c end end end)d:close()if not g then error(e,0)end;return e,h end
local function aV(a,b,c)if#a<=b then return false end
c('Nothing was done: "'..a[b+1]..
'" is one word too many. A name or a passphrase with a space goes in quotes.',0xFF0000)return true end
local function aJ(a)
if a>=1048576 then return string.format("%.1fMB",a/1048576)elseif a>=1024 then return string.format("%.1fKB",
a/1024)end;return a.."B"end;local function bC(a)return a/262144 end
local function bb(a)local b=bC(a)if b>=1 then
return string.format("%s (%d-minute tape)",aJ(a),math.floor(
b+0.5))end;return aJ(a)end;local bo=16;local aO=4;local function bp(a,b)return bo+a+b end
local function bh(b,a)if
#b>1 and a:sub(1,#b)==b then a=a:sub(#b+1)end;a=a:gsub("^/+","")if a==""then
a="."end;return a end
local function bc(a)a.stop()aL(a)local b=
aK(a,math.min(aM,a.getSize()or 0))or""aL(a)
if b:sub(1,4)==aZ then return bd end;if b:sub(1,4)==aT then return"empty"end;local c=b:sub(1,8)if
c==bw or c==bx then return aW end
return b:find("[^%z]")and"other"or"blank"end
local function bD(b,a)local c=bc(b)if c==bd or c=="empty"then return false end
if c==aW then
a("This tape is encrypted. Read it with: tape decrypt <passphrase>",0xFF6600)elseif c=="blank"then a("This tape is blank.",0xAAAAAA)else
a("This tape holds something that is not a TOS archive (music, or raw data).",0xFF6600)a("Use 'tape dump 0 64' to look at it.",0xAAAAAA)end;return true end
local function aP(a,b)if aI.resolve then a=aI.resolve(a)end
if a:sub(1,1)=="/"then return a end
b("Give a full path (e.g. ".. (aI.home and aI.home()or"/home").."/"..a..
").",0xFF0000)end
local function bq(a,b)local c=aI.spaceFree and aI.spaceFree(a)
if
type(c)~="number"or aI.spaceTotal(a)<=0 then return nil end
local d=b-c- (aI.exists(a)and aI.size(a)or 0)return
d>0 and("not enough room, "..aJ(d).." short")or nil end
local function bS(a,b,c)local f=bq(a,b)if f then return false,f end;local e,i=aI.open(a,"w")if not e then
return false,i end;local d
local j=c(function(k)local l,m=e:write(k)if not l then d=tostring(m or bN)
return false end end)local g,h=e:close()if g==false or(g==nil and h)then
d=d or tostring(h)end;if j and not d then return true end
aI.remove(a)return false,d or"the tape was taken out"end
local function br(a,b)local c=bq(a,#b)if c then return false,c end;local d=aI.exists(a)
local e,f=aI.writeFile(a,b)if e then return true end
if not d and aI.exists(a)then aI.remove(a)end;return false,
(tostring(f or bN):gsub("^Write failed: ",""))end
local function bT(a,b)local c=a..".tos-tmp"local d,e=br(c,b)if not d then
return false,e.."; the file is as it was"end;aI.remove(a)if aI.exists(a)then
aI.remove(c)return false,"it cannot be replaced"end;return
aI.rename(c,a)end
local function bE(a,b)if not aI.exists(a)then return false end
b("Already exists: "..a..
". Nothing was written: give another name, or rm it first.",0xFF0000)return true end
local function bs(a,b)aL(a)local c={used=0,files=0,dirs=0,dataBytes=0,clashes=0}
while true do local d=aK(a,4)if
not d or#d<4 then break end
if d==aT then c.used=c.used+aO;c.ended=true;break end;if d~=aZ then break end;local f=aK(a,2)if not f then break end;local l=f:byte(2)
local g=aK(a,2)if not g then break end;local h=bk(g)local i=aK(a,h)if not i then break end;local j=aK(a,4)if not j then
break end;local e=bg(j)aK(a,4)local m=(l%2)==1;local k=bo+h
if m then
c.dirs=c.dirs+1;c.used=c.used+k else c.files=c.files+1;if b and b[i]then
c.clashes=c.clashes+1 end;c.dataBytes=c.dataBytes+e
c.used=c.used+k+e end;if e>0 then a.seek(e)end;if(c.files+c.dirs)%10 ==0 then
aR.pullSignal(0)end end;aL(a)return c end
local function bU(b,a)local c=0
for d in aX.list(bM)do c=c+1;local e=aX.proxy(d)local f=e.isReady()
local g=f and(e.getLabel()or
"(unlabeled)")or"(no tape)"local h=e.getState()
a(string.format(" %d. %s",c,d:sub(1,8)),0xFFFF00)
if f then local i=e.getSize()
a(string.format("    Label: %s  Capacity: %s  State: %s",g,bb(i),h),0xFFFFFF)else
a(string.format("    %s  State: %s",g,h),0xFFFFFF)end end;if c==0 then a("No tape drives found.",0xFF6600)
a("Install a Computronics Tape Drive to use this module.",0xAAAAAA)end end
local function bV(b,a)local c,g=aN(b[2])if not c then a(g,0xFF0000)return end;if
not c.isReady()then
a("No tape inserted in drive "..c.address:sub(1,8),0xFF6600)return end;local d=c.getSize()
local i=bC(d)a(" Tape Drive Info",0xFFFF00)
a("  Address:  "..c.address:sub(1,8),0xFFFFFF)
a("  Label:    ".. (c.getLabel()or"(none)"),0xFFFFFF)a("  Capacity: "..bb(d),0xFFFFFF)
a("  Bytes:    "..d,0xAAAAAA)local f=c.getState()a("  State:    "..f,0xFFFFFF)if f==
"PLAYING"then
a("  Format:   not read while it plays (tape stop)",0xAAAAAA)return end;local h=c.getPosition()
local e=bc(c)
if e==bd then a("  Format:   TOS archive",0x00FF00)local j=bs(c)
local k=d-j.used;local l=j.used*100/d;a("",0xFFFFFF)
a("  Archive:",0xFFFF00)
a(string.format("    Files:    %d files, %d directories",j.files,j.dirs),0xFFFFFF)
a(string.format("    Data:     %s (file content)",aJ(j.dataBytes)),0xFFFFFF)
a(string.format("    Overhead: %s (headers + index)",aJ(j.used-j.dataBytes)),0xAAAAAA)
a(string.format("    Used:     %s (%.1f%%)",aJ(j.used),l),0xFFFFFF)
a(string.format("    Free:     %s (%.1f%%)",aJ(k),100-l),
k<d*0.1 and 0xFF6600 or 0x00FF00)elseif e==aW then a("  Format:   Encrypted TOS archive",0x00FF00)
a("  Read it with: tape decrypt <passphrase>",0xAAAAAA)elseif e=="empty"then a("  Format:   TOS archive (empty)",0xAAAAAA)local j=
d-aO
a(string.format("  Free:     %s (entire tape)",aJ(j)),0x00FF00)elseif e=="other"then a("  Format:   Unknown / raw data",0xAAAAAA)
a("  Use 'tape dump 0 64' to inspect contents.",0xAAAAAA)else a("  Format:   Blank",0xAAAAAA)
a(string.format("  Free:     %s (entire tape)",aJ(d)),0x00FF00)end;aS(c,h)end
local function bW(b,a)local c,d=aN(nil)if not c then a(d,0xFF0000)return end;if not c.isReady()then
a(aQ,0xFF6600)return end
if b[2]then local e=table.concat(b," ",2)
c.setLabel(e)a("Label set: "..e,0x00FF00)else local e=c.getLabel()if
e and e~=""then a("Current label: "..e,0xFFFFFF)else
a("Tape has no label. Use: tape label <name>",0xAAAAAA)end end end
local function bX(b,a)local d=b[2]
if not d then
a("Usage: tape store <path> [--overwrite]",0xAAAAAA)
a("  Archives a file or directory to the tape.",0xAAAAAA)
a("  Appends after existing archive data by default.",0xAAAAAA)
a("  Use --overwrite to replace the entire archive.",0xAAAAAA)return end;local r=false;local n={}for B=2,#b do
if b[B]=="--overwrite"then r=true else n[#n+1]=b[B]end end;if aV(n,1,a)then return end;d=n[1]if
not d or d==""then
a("Usage: tape store <path> [--overwrite]",0xAAAAAA)return end;d=aP(d,a)if not d then return end
local c,A=aN(nil)if not c then a(A,0xFF0000)return end;if not c.isReady()then
a(aQ,0xFF6600)return end;c.stop()d=aI.normalize(d)
if
not aI.exists(d)then a("Path not found: "..d,0xFF0000)return end;local f={}local l=d;local h={}
local function s(B,C)h[#h+1]=bh(l,B)..
"  ("..tostring(C or bJ)..")"end
local function t(B)f[#f+1]={path=B,isDir=true}local C,D=aI.list(B)
if not C or D then s(B,D)return end
for F,E in ipairs(C)do local G=aI.join(B,E)if aI.isDirectory(G)then t(G)else
f[#f+1]={path=G,isDir=false}end end end;if aI.isDirectory(d)then t(d)else f[#f+1]={path=d,isDir=false}
l=aI.split(d)or"/"end;local m=c.getSize()local p=0;local j=0
if not r then
local B=bc(c)
if B==bd then local D={}for F,E in ipairs(f)do
if not E.isDir then D[bh(l,E.path)]=true end end;local C=bs(c,D)j=C.used-
(C.ended and aO or 0)p=j
a(string.format("Existing archive: %d files, %d dirs (%s)",C.files,C.dirs,aJ(C.used)),0x00AAFF)a("Appending after existing entries...",0xAAAAAA)
if
C.clashes>0 then
a(C.clashes.." of these names are already on this tape. A restore gives the name to the newest"..
" and keeps an older one that differs as <name>.older.",0xFF6600)end elseif B==aW or B=="other"then
a(
B==aW and"This tape is encrypted, so nothing was stored."or"This tape holds something that is not a TOS archive (music, or raw data), so nothing was stored.",0xFF0000)if B==aW then
a("To add to it: tape decrypt <passphrase>",0xAAAAAA)end
a("To replace what is on it: tape store "..d.." --overwrite",0xAAAAAA)return end end;local g=aO;local u=0;local o=0;for C,B in ipairs(f)do local D=bh(l,B.path)
if B.isDir then g=g+bp(#D,0)else local E=
aI.size(B.path)or 0;g=g+bp(#D,E)o=o+E;u=u+1 end end
local q=bm(c)-j
a(string.format("Archiving %d entries from %s",#f,d),0x00AAFF)
a(string.format("  New data size:  %s (%s data + %s overhead)",aJ(g),aJ(o),aJ(g-o-aO)),0xAAAAAA)if j>0 then
a(string.format("  Existing data:  %s",aJ(j)),0xAAAAAA)end
a(string.format("  Tape capacity:  %s",bb(m)),0xAAAAAA)
if g>q then local B=g-q
a(string.format("  WARNING: Data exceeds available space by %s!",aJ(B)),0xFF6600)
a("  Some files will not fit. Writing what we can...",0xFF6600)else local B=q-g;local C=j+g
a(string.format("  After write:    %s free (%.1f%% used)",aJ(B),C*100/m),0x00FF00)end;a("",0xFFFFFF)local e,v=p,bm(c)aS(c,e)a_(c,aT)local i=aU(c,e+aO)c.seek(-
aO)local k=0
local function w(C,B,D,E)return
aZ..string.char(bi,C.isDir and bQ or 0)..bR(#B)..B..
bA(D)..bA(E)end
for C,B in ipairs(f)do if not i then break end;local G=bh(l,B.path)local D=B.isDir and 0 or
(aI.size(B.path)or 0)local E=bp(#G,0)local F
if
e+E+D+aO>v then F="no room on the tape"elseif D<=aM then local H=""
if not B.isDir then H,F=aI.readFile(B.path)end
if not H then F=F or bJ else D,F=#H,nil
c.write(w(B,G,D,bl(H))..H..aT)i=aU(c,e+E+D+aO)c.seek(-aO)end else local H;D,H=0,0;aS(c,e+E)
local I,J=bn(B.path,function(K)if e+E+D+#K+aO>v then
return false,"no room on the tape"end;c.write(K)
D,H=D+#K,(H+bl(K))%4294967296;i=aU(c,e+E+D)return i end)if I then a_(c,aT)i=aU(c,e+E+D+aO)end;if i then aS(c,e)
if I then
a_(c,w(B,G,D,H))i=aU(c,e+E)aS(c,e+E+D)else F=J or bJ end end end;if F then s(B.path,F)elseif i then e=e+E+D;if not B.isDir then k=k+1 end;if k%5 ==0 then
aR.pullSignal(0)end end end
if not i then a(ba,0xFF0000)
a(string.format("%d file%s of this store %s on it whole. With that tape back in, store it again.",k,
k==1 and""or"s",k==1 and"was"or"were"),0xFF6600)return end;local x=e-p+aO;aL(c)local y=j+x;local z=m-y
a(string.format("Done: %d files, %s written",k,aJ(x)),
#h>0 and 0xFF6600 or 0x00FF00)
if#h>0 then
a(string.format("%d file(s) NOT on the tape:",#h),0xFF0000)
for B=1,math.min(#h,10)do a("  "..h[B],0xFF6600)end;if#h>10 then
a(string.format("  ... and %d more",#h-10),0xFF6600)end end
a(string.format("Tape: %s free (%.1f%% used)",aJ(z),y*100/m),z<m*0.1 and
0xFF6600 or 0x00FF00)end
local function bY(b,a)if aV(b,2,a)then return end;local e=
b[2]or(aI.home and aI.home())or"/home"e=aP(e,a)if not e then return end
e=aI.normalize(e)local c,r=aN(nil)if not c then a(r,0xFF0000)return end;if not c.isReady()then
a(aQ,0xFF6600)return end;c.stop()if bD(c,a)then return end
a("Restoring from tape to "..e..
" ...",0x00AAFF)local j=0;local k=0;local f=0;local h,i,l=0,nil,0;local m,n={},{}local o={}local d
local g="the tape was taken out, or ended"local p=c.getSize()
while true do local v=aK(c,4)if not v or#v<4 then d=g;break end;if v==aT then
break end;if v~=aZ then
d="the archive has no end marker, so a store was cut off here"break end;local w=aK(c,2)
if not w then d=g;break end;local x=w:byte(1)local D=w:byte(2)if x>bi then
d="archive version "..x..
" is newer than this command ("..bi..")"break end;local y=aK(c,2)
if not y then d=g;break end;local z=bk(y)local s=aK(c,z)if not s then d=g;break end;local A=aK(c,4)
if not A then d=g;break end;local t=bg(A)local B=aK(c,4)if not B then d=g;break end;local C=bg(B)f=
f+4+2+2+z+4+4;local E=(D%2)==1;if type(s)~="string"or s==""then
d="an entry there has no name"break end
if s:find("\0",1,true)then
a("REFUSING tainted path from tape: "..s,0xFF0000)d="a path that is not one"break end;s=s:gsub("^/+","")if s==""then s="."end
do local F=false;for G in s:gmatch("[^/\\]+")do if
G==".."then F=true;break end end
if F then
a(
"REFUSING traversal path from tape: "..s,0xFF0000)d="a path that leads out of the folder"break end end;local aP=aI.join(e,s)local u=e;if u:sub(-1)~="/"then u=u.."/"end
if aP~=e and aP:sub(1,
#u)~=u then
a("REFUSING path that escapes destBase: "..aP,0xFF0000)d="a path that leads out of the folder"break end
if E then if aI.exists(aP)or aI.makeDirectory(aP)then k=k+1 else h=h+1;i=i or
("cannot make "..aP)end else if
f+t>p then
d="the length given for "..s.." runs past the end of the tape"break end;local O,G=f,nil;if t<=aM then
G=t==0 and""or aK(c,t)if not G then d=g;break end end
local function P(Q)if G then
return Q(G)~=false end;aS(c,O)local R=t
while R>0 do local S=aK(c,math.min(R,aM))if
not S then return nil end;if Q(S)==false then return false end;R=R-#S;if(t-R)%
(aM*8)==0 then aR.pullSignal(0)end end;return true end;f=f+t;local K=0;if not
P(function(Q)K=(K+bl(Q))%4294967296 end)then d=g;break end;local F=aP;if K~=C then a(
"CHECKSUM MISMATCH: "..s,0xFF6600)a("  Expected: "..
C.." Got: "..K,0xFF6600)
F=aP..".damaged"l=l+1 end
local L=aI.split(aP)if L and L~="/"and not aI.exists(L)then
aI.makeDirectory(L)end;local M=not m[F]and aI.exists(F)and not
aI.isDirectory(F)
local J,I,N,H=false,true,nil,nil
if m[F]or M then if G then J=aI.readFile(F)==G elseif aI.size(F)==t then aS(c,O)
J=bn(F,function(Q)return
aK(c,#Q)==Q end)==t end
if not J then local R=F.. (M and".before"or
".older")local Q=1;H=R;while
aI.exists(H)do Q=Q+1;H=R..Q end;I,N=aI.rename(F,H)end end;if I and not J then if G then I,N=br(F,G)else I,N=bS(F,t,P)end;if not I and H then
aI.rename(H,F)end end;if I then
m[F]=true;if H then local Q=M and o or n;Q[#Q+1]=H end
if M or not J then j=j+1 end else h=h+1;i=i or N end;if
not G then aS(c,O+t)end end;if(j+k)%5 ==0 then aR.pullSignal(0)end end;aL(c)
a(string.format("Restored: %d files, %d dirs (%s read from %s tape)",j,k,aJ(f),bb(p)),(
h>0 or d)and 0xFF6600 or 0x00FF00)if d then
a("It stopped at byte "..f..": "..d..".",0xFF0000)end;if h>0 then
a(string.format("%d NOT restored: %s",h,tostring(i)),0xFF0000)
a("Name a folder you can write to: tape restore <path>",0xAAAAAA)end;if l>0 then
a(l..
" damaged on the tape, kept as <name>.damaged. Nothing was replaced by them.",0xFF6600)end
local function q(s,t)if#s==0 then return end;a(#s..
t,0xFF6600)for u=1,math.min(#s,10)do
a("  "..s[u],0xFF6600)end;if#s>10 then
a(string.format("  ... and %d more",#s-10),0xFF6600)end end
q(n," on the tape twice, and not the same. The newer has the name; the older is")
q(o," were there already and not the same. The tape's has the name; yours is")end
local function bZ(b,a)local c,l=aN(nil)if not c then a(l,0xFF0000)return end;if not c.isReady()then
a(aQ,0xFF6600)return end;local e=c.getSize()c.stop()aL(c)
local j=aK(c,4)
if j==aT then a("Tape archive is empty.",0xAAAAAA)
a(string.format("Tape: %s available (%s)",aJ(
e-aO),bb(e)),0x00FF00)aL(c)return end;if j~=aZ then bD(c,a)return end;aL(c)
a(string.format(bI,"Type","Size","Path"),0xFFFF00)a(string.rep("-",40),0xAAAAAA)local f=0;local g=0;local h=0;local d=0
local i=false
while true do local p=aK(c,4)if not p or p==aT then d=d+aO;i=p==aT;break end;if p~=aZ then
break end;local r=aK(c,2)if not r then break end;local w=r:byte(2)local s=aK(c,2)if not s then
break end;local t=bk(s)local q=aK(c,t)if not q then break end;local u=aK(c,4)
if not u then break end;local o=bg(u)aK(c,4)local x=(w%2)==1;local v=bo+t
if x then
a(string.format(bI,"DIR","",q),0x55FF55)g=g+1;d=d+v else
a(string.format(bI,"FILE",aJ(o),q),0xFFFFFF)f=f+1;h=h+o;d=d+v+o end;if o>0 then c.seek(o)end
if(f+g)%10 ==0 then aR.pullSignal(0)end end;aL(c)local k=e-d;local m=d*100/e
local n=d-h- (i and aO or 0)a("",0xFFFFFF)
a(string.format(" %d files, %d dirs | %s data + %s overhead",f,g,aJ(h),aJ(n)),0xAAAAAA)
a(string.format(" Tape: %s used (%.1f%%) | %s free",aJ(d),m,aJ(k)),
k<e*0.1 and 0xFF6600 or 0x00FF00)if not i then
a(" The archive has no end marker: a store was cut off after what is listed.",0xFF6600)end end
local function b_(b,a)local c,d=aN(nil)if not c then a(d,0xFF0000)return end;if not c.isReady()then
a(aQ,0xFF6600)return end;local e=b[2]=="full"c.stop()aL(c)
if e then
a(
"Full erase: wiping "..aJ(c.getSize()).." ...",0x00AAFF)local h=string.rep("\0",aM)local g=c.getSize()local f=0
while f<g do
local i=math.min(aM,g-f)bB(c,i<aM and h:sub(1,i)or h,f)f=f+i
if not
aU(c,f)then a(ba.." It is not erased.",0xFF0000)return end;if f% (aM*16)==0 then aR.pullSignal(0)end end;aL(c)
a("Tape erased ("..aJ(g).." zeroed)",0x00FF00)else a_(c,aT)if not aU(c,aO)then
a(ba.." It is not erased.",0xFF0000)return end;aL(c)
a("Tape quick-erased (archive header cleared)",0x00FF00)
a("Use 'tape erase full' to zero all bytes",0xAAAAAA)end end
local function ca(b,a)local e=tonumber(b[2])or 0
local f=tonumber(b[3])or 128
if f>1024 then f=1024;a("(clamped to 1024 bytes)",0xAAAAAA)end;local c,g=aN(nil)if not c then a(g,0xFF0000)return end;if not c.isReady()then
a(aQ,0xFF6600)return end;c.stop()aS(c,e)local d=aK(c,f)if not d then a(
"Could not read tape at offset "..e,0xFF0000)
aL(c)return end
a(string.format(" Tape dump: offset %d, %d bytes",e,#d),0xFFFF00)a("",0xFFFFFF)
for h=0,#d-1,16 do local i={}local j={}
for l=0,15 do local m=h+l+1
if m<=#d then local n=d:byte(m)
i[#i+1]=string.format("%02X",n)
j[#j+1]=(n>=32 and n<127)and string.char(n)or"."else i[#i+1]="  "j[#j+1]=" "end end;local k=e+h
a(string.format(" %06X  %s  %s",k,table.concat(i," "),table.concat(j)),0xFFFFFF)end;aL(c)end
local function cb(b,a)local d=tonumber(b[2])if not d then
a("Usage: tape seek <position>",0xAAAAAA)
a("  Moves the tape head to the given byte position.",0xAAAAAA)return end
local c,e=aN(nil)if not c then a(e,0xFF0000)return end;if not c.isReady()then
a(aQ,0xFF6600)return end;aS(c,d)local f,g=pcall(c.getPosition)
a(
"Tape head at byte "..tostring(f and g or d),0x00FF00)end
local function cc(b,a)local e=tonumber(b[3])local f=tonumber(b[4])local c=b[5]
if
not e or not f or not c or e<0 or f<0 then
a("Usage: tape raw read <offset> <length> <file>",0xAAAAAA)
a("  Read raw bytes from tape and save to a file.",0xAAAAAA)return end;if aV(b,5,a)then return end;e,f=math.floor(e),math.floor(f)
c=aP(c,a)if not c then return end;local d,n=aN(nil)if not d then a(n,0xFF0000)return end;if not
d.isReady()then a(aQ,0xFF6600)return end;local h=d.getSize()if
e>=h then
a("Nothing to read: the tape ends at byte "..h..".",0xFF0000)return end;local o=f
f=math.min(f,h-e)d.stop()aS(d,e)
a("Reading "..
aJ(f).." from tape at "..e.." ...",0x00AAFF)local m=bq(c,f)if m then
a("Cannot write "..c..": "..m..".",0xFF0000)aL(d)return end;if bE(c,a)then aL(d)return end
local k,p=aI.open(c,"w")if not k then
a("Cannot open file: "..tostring(p),0xFF0000)aL(d)return end;local i=f;local g=0;local j,l=true,nil
while i>0 do local q;if
e+g==h-1 then q=d.read()q=
type(q)=="number"and string.char(q%256)or q else
q=d.read(math.min(i,aM,h-1-e-g))end;if not q or#q==0 then
j,l=false,"the tape was taken out"break end;j,l=k:write(q)if not j then break end
g=g+#q;i=i-#q;if g% (aM*8)==0 then aR.pullSignal(0)end end;k:close()aL(d)if not j then aI.remove(c)
a(string.format("%s NOT saved: %s",c,tostring(l or bN)),0xFF0000)return end;if o>g then
a("Tape ended after "..aJ(g),0xFF6600)end
a("Saved "..aJ(g).." to "..c,0x00FF00)end
local function bF(b,c,a)local d=false
local e,f=bn(c,function(g)
if a+#g>b.getSize()then return false,"it no longer fits"end;bB(b,g,a)a=a+#g;d=not aU(b,a)return not d end)if d then return nil,ba end;if not e then return nil,
"Cannot read "..c..": "..tostring(f)end;return e end
local function cd(b,a)local c=tonumber(b[3])local d=b[4]
if not c or not d or c<0 then
a("Usage: tape raw write <offset> <file>",0xAAAAAA)
a("  Write raw file contents to tape at the given offset.",0xAAAAAA)return end;if aV(b,4,a)then return end;c=math.floor(c)d=aP(d,a)if not d then return end
local e,h=aN(nil)if not e then a(h,0xFF0000)return end;if not e.isReady()then
a(aQ,0xFF6600)return end;if not aI.exists(d)then
a("File not found: "..d,0xFF0000)return end;local f=aI.size(d)or 0
if c+f>
e.getSize()then
a(string.format("It does not fit: %s from byte %d ends past the end of the tape (%s).",aJ(f),c,aJ(e.getSize())),0xFF0000)return end;e.stop()aS(e,c)
a("Writing "..aJ(f).." to tape at "..c.." ...",0x00AAFF)local g,i=bF(e,d,c)if not g then a(i,0xFF0000)return end;aL(e)
a("Wrote "..aJ(g)..
" from "..d,0x00FF00)end
local function ce(b,a)local c,d=aN(nil)if not c then a(d,0xFF0000)return end;if not c.isReady()then
a(aQ,0xFF6600)return end;local e,f=pcall(c.isEnd)if e and f==true then
a("The tape is at its end, so there is nothing to play. To hear it again: tape rewind",0xFF6600)return end
local g,h=pcall(c.play)if not g then
a("Play failed: "..tostring(h),0xFF0000)return end;a("Playing.",0x00FF00)end
local function cf(b,a)local c,d=aN(nil)if not c then a(d,0xFF0000)return end
pcall(c.stop)a("Stopped.",0x00FF00)end
local function cg(b,a)local c,j=aN(nil)if not c then a(j,0xFF0000)return end;if not c.isReady()then
a("State: NO_TAPE",0xFF6600)return end;local f="?"local k,g=pcall(c.getState)if k and g then
f=g end;local l,e=pcall(c.getPosition)local m,d=pcall(c.getSize)a(
"State:    "..f,0xFFFFFF)if
l and m and e and d and d>0 then
a(string.format("Position: %s / %s (%d%%)",aJ(e),aJ(d),math.floor(e*100/d)),0xFFFFFF)end
local h=bf(c,"speed")
if h then
a(string.format("Speed:    %.2fx (set here)",h),0xFFFFFF)else a("Speed:    not reported by the drive",0xAAAAAA)end;local i=bf(c,bv)
if i then
a(string.format("Volume:   %.2f (set here)",i),0xFFFFFF)else a("Volume:   not reported by the drive",0xAAAAAA)end end
local function ch(b,a)local d,e=aN(nil)if not d then a(e,0xFF0000)return end
if not b[2]then
local h=bf(d,"speed")if h then
a(string.format("Speed set here: %.2fx",h),0xFFFFFF)else
a("The drive does not report its speed (setter only).",0xAAAAAA)end;return end;local c=tonumber(b[2])if not c or c<0.25 or c>2.0 then
a("Speed must be 0.25..2.0 (got "..
tostring(b[2])..")",0xFF0000)return end
local f,g=pcall(d.setSpeed,c)if not f then
a("setSpeed failed: "..tostring(g),0xFF0000)return end;bz(d,"speed",c)
a(string.format("Speed set to %.2fx",c),0x00FF00)end
local function ci(b,a)local d,e=aN(nil)if not d then a(e,0xFF0000)return end
if not b[2]then
local h=bf(d,bv)if h then
a(string.format("Volume set here: %.2f",h),0xFFFFFF)else
a("The drive does not report its volume (setter only).",0xAAAAAA)end;return end;local c=tonumber(b[2])if not c or c<0 or c>1 then
a("Volume must be 0..1 (got "..
tostring(b[2])..")",0xFF0000)return end
local f,g=pcall(d.setVolume,c)if not f then
a("setVolume failed: "..tostring(g),0xFF0000)return end;bz(d,bv,c)
a(string.format("Volume set to %.2f",c),0x00FF00)end
local function cj(b,a)local c,e=aN(nil)if not c then a(e,0xFF0000)return end;if not c.isReady()then
a(aQ,0xFF6600)return end;pcall(c.stop)
local d=c.getSize()or 0;if d>0 then pcall(c.seek,-d)end;a("Rewound.",0x00FF00)end
local function ck(b,a)local c,h=b[2],b[3]=="--overwrite"if not c then
a("Usage: tape load <file.dfpwm> [--overwrite]",0xAAAAAA)return end;c=aP(c,a)if not c then return end
if
not aI or not aI.exists or not aI.exists(c)then a("Cannot read: "..
tostring(c),0xFF0000)return end;if aV(b,h and 3 or 2,a)then return end;local i=aI.size(c)or 0
local d,j=aN(nil)if not d then a(j,0xFF0000)return end;if not d.isReady()then
a(aQ,0xFF6600)return end;local e=d.getSize()or 0;if i>e then
a(string.format("File too large for tape (%s > %s)",aJ(i),aJ(e)),0xFF0000)return end;local g=bc(d)
if not h and
(g==bd or g==aW)then
a("This tape holds "..
(g==aW and"an encrypted archive"or"an archive of files")..", so nothing was loaded.",0xFF0000)
a("To replace it: tape load "..c.." --overwrite",0xAAAAAA)return end;pcall(d.stop)pcall(d.seek,-e)local f,k=bF(d,c,0)if not f then
a(k,0xFF0000)return end;local l=
f<e-1 and aK(d,math.min(aM,e-1-f))or""pcall(d.seek,-e)
a(string.format("Loaded %s onto tape. Run `tape play` to listen.",aJ(f)),0x00FF00)if l:find("[^%z]")then
a("What was longer than this is still on the tape, and plays on after it. To clear a tape first: tape erase full",0xFF6600)end end
local function bt()if
type(vault)=="table"and vault.encrypt and vault.decrypt then return vault end
local b,a=pcall(require,"kernel.vault")if b and a then return a end;return nil end
local function bG()
local a=aR.freeMemory and aR.freeMemory()or 0;if a<=0 then return math.huge end;return math.floor(a/3)end
local function bu(b,a)local d,c,e={},0,0
while c<a do local g,f=pcall(b.read,math.min(aM,a-c))if not g or
type(f)~="string"or#f==0 then break end;d[
#d+1]=f;c=c+#f;e=e+1
if(e%8)==0 then aR.pullSignal(0)end end;if c<a then return nil end;return table.concat(d)end
function aY.readArchiveFromDrive(a)
if not
(a and a.read and a.seek and a.getSize)then return nil,"no tape drive"end;local c=a.getSize()or 0
if c<=0 then return nil,"No tape data."end;if a.stop then pcall(a.stop)end;local f=bs(a)local b=f.used or 0
if
b<=0 or b>c then return nil,"No TOS data archive found on this tape."end;local d=bG()
if b>d then return nil,
string.format("Archive is %s but only ~%s of RAM is safely usable. Free memory first.",aJ(b),aJ(d))end;aL(a)local e=bu(a,b)
if not e then return nil,"Short read while loading the archive."end;return e,nil end
function aY.readVaultBlobFromDrive(a)
if not
(a and a.read and a.seek and a.getSize)then return nil,"no tape drive"end;local c=a.getSize()or 0
if c<=0 then return nil,"No tape data."end;if a.stop then pcall(a.stop)end;aL(a)
local b=c>=bj and bu(a,bj)or nil
if not b then return nil,"Tape is not encrypted (no TOS vault header)."end;local f=b:sub(1,8)if f~=bw and f~=bx then
return nil,"Tape is not encrypted (no TOS vault header)."end;local i,j,k,l=b:byte(by,by+3)local d=i|
(j<<8)| (k<<16)| (l<<24)local e=bj+d
if
d<=0 or e>c then return nil,"Vault blob is truncated or its length field is corrupt."end;local g=bG()
if e>g then return nil,
string.format("Encrypted blob is %s but only ~%s of RAM is safely usable.",aJ(e),aJ(g))end;local h=bu(a,d)
if not h then return nil,"Short read while loading the encrypted blob."end;return b..h,nil end
local function bH(a,b)
if#b>bm(a)then return false,
string.format("Nothing was changed: the result is %s, and the tape holds %s.",aJ(#b),aJ(a.getSize()or 0))end;a.stop()
a.seek(- (a.getSize()or 0))local e,f=pcall(a.write,b)
if not e then return false,bP..tostring(f)end;local d=#b
if not aU(a,d)then return false,ba.." It is as it was."end;local c=(a.getSize()or 0)-d
if c>0 then
local g=string.rep("\0",math.min(c,aM))
while c>0 do local h=math.min(#g,c)pcall(a.write,g:sub(1,h))c=c-h;if(c/
aM)%8 ==0 then aR.pullSignal(0)end end end;a.stop()
a.seek(- (a.getSize()or 0))return true end
local function cl(b,a)local d=b[2]
if not d or#d<1 then
a("Usage: tape encrypt <passphrase>",0xAAAAAA)
a("  Encrypts the tape's data archive in place. Refuses if the",0xAAAAAA)
a("  tape doesn't start with a TOS archive header (we don't want",0xAAAAAA)
a("  to encrypt an audio tape by accident).",0xAAAAAA)return end;if aV(b,2,a)then return end;local g=bt()
if not g then a(bO,0xFF0000)return end;local c,j=aN(nil)if not c then a(j,0xFF0000)return end;if not c.isReady()then
a(aQ,0xFF6600)return end;local h=bc(c)if h==aW then
a("Tape is already encrypted. Use 'tape decrypt' first.",0xFF6600)return end
if h~=bd then
a("Tape does not start with a TOS data archive header.",0xFF6600)
a("Refusing to encrypt — audio tapes would become unplayable.",0xFF6600)a("Use 'tape store' first, then encrypt.",0xAAAAAA)
return end;local e,k=aY.readArchiveFromDrive(c)if not e then
a(tostring(k),0xFF0000)return end;local f,i=g.encrypt(e,d)if not f then
a("encrypt failed: "..tostring(i),0xFF0000)return end;local l,m=bH(c,f)if not l then
a(tostring(m),0xFF0000)return end
a(string.format("Encrypted %s -> %s on tape (algo=%s).",aJ(#e),aJ(#f),i.algo),0x00FF00)end
local function cm(b,a)local d=b[2]if not d or#d<1 then
a("Usage: tape decrypt <passphrase>",0xAAAAAA)return end;if aV(b,2,a)then
a("(It used to take the first word and drop the rest. A tape locked that way opens with that word.)",0xAAAAAA)return end
local g=bt()if not g then a(bO,0xFF0000)return end;local c,h=aN(nil)if not c then
a(h,0xFF0000)return end
if not c.isReady()then a(aQ,0xFF6600)return end;local e,i=aY.readVaultBlobFromDrive(c)if not e then
a(tostring(i),0xFF6600)return end;local f,j=g.decrypt(e,d)if not f then
a("Decrypt failed: "..tostring(j),0xFF0000)return end;local k,l=bH(c,f)if not k then
a(tostring(l),0xFF0000)return end
a(string.format("Decrypted %s -> %s on tape.",aJ(#e),aJ(#f)),0x00FF00)end
local function cn(b,a)local f=b[2]
if f~=bL and f~=bK then
a("Usage: tape vault encrypt <src> <dst> <passphrase>",0xAAAAAA)
a("       tape vault decrypt <src> <dst> <passphrase>",0xAAAAAA)
a("  Encrypt or decrypt a file (works on /mnt/<floppy>/ paths too).",0xAAAAAA)return end;local c,d,h=b[3],b[4],b[5]if not c or not d or not h then
a("Need src, dst, and passphrase.",0xFF0000)return end
if aV(b,5,a)then if f==bK then
a("(It used to take the first word and drop the rest. A file locked that way opens with that word.)",0xAAAAAA)end;return end;c=aP(c,a)d=c and aP(d,a)if not d then return end;local g=bt()if not g then
a(bO,0xFF0000)return end;if not aI.exists(c)then
a("No such file: "..c,0xFF0000)return end;if
aI.normalize(d)~=aI.normalize(c)and bE(d,a)then return end
local e,j=aI.readFile(c)if not e then
a("Cannot read "..c..": "..tostring(j),0xFF0000)return end;local i=
aI.normalize(d)==aI.normalize(c)and bT or br
if f==bL then
local k,l=g.encrypt(e,h)if not k then
a("encrypt failed: "..tostring(l),0xFF0000)return end;local m,n=i(d,k)if not m then
a(bP..tostring(n),0xFF0000)return end
a(string.format("Encrypted %s -> %s (algo=%s).",aJ(#e),aJ(#k),l.algo),0x00FF00)else if not g.isEncrypted(e)then
a("Source is not a TOS vault blob.",0xFF6600)return end;local k,l=g.decrypt(e,h)if not k then a(
"Decrypt failed: "..tostring(l),0xFF0000)
return end;local m,n=i(d,k)if not m then
a(bP..tostring(n),0xFF0000)return end
a(string.format("Decrypted %s -> %s.",aJ(#e),aJ(#k)),0x00FF00)end end
local function co(b,a)local c=b[1]
if not c or c=="help"then
a("=== Tape Module ===",0xFFFF00)a("",0xFFFFFF)a(" Discovery & Info",0x00FF00)
a("  tape detect           List tape drives and status",0xFFFFFF)
a("  tape info             Tape details (label, size, format)",0xFFFFFF)
a("  tape state            Current head position, speed, volume",0xFFFFFF)
a("  tape label [name]     Get or set tape label",0xFFFFFF)a("",0xFFFFFF)a(" Archive Operations",0x00FF00)
a("  tape store <path>     Archive file/directory to tape",0xFFFFFF)
a("  tape restore [path]   Restore archive to path (default: your home)",0xFFFFFF)
a("  tape list             List entries in tape archive",0xFFFFFF)a("",0xFFFFFF)a(" Audio Playback (EXP-1)",0x00FF00)
a("  tape play             Start playback from current position",0xFFFFFF)a("  tape stop             Stop playback",0xFFFFFF)
a("  tape rewind           Stop and seek to start of tape",0xFFFFFF)
a("  tape speed [0.25-2.0] Get or set playback speed",0xFFFFFF)
a("  tape volume [0-1]     Get or set playback volume",0xFFFFFF)
a("  tape load <file>      Rewind, write file (DFPWM) to tape",0xFFFFFF)a("",0xFFFFFF)a(" Low-Level Tools",0x00FF00)
a("  tape dump [off] [len] Hex dump (default: 0, 128)",0xFFFFFF)
a("  tape seek <pos>       Move tape head to byte position",0xFFFFFF)
a("  tape erase [full]     Quick-erase or full zero-wipe",0xFFFFFF)a("",0xFFFFFF)a(" Raw I/O",0x00FF00)
a("  tape raw read <off> <len> <file>",0xFFFFFF)
a("     Read raw bytes from tape into a file",0xAAAAAA)a("  tape raw write <off> <file>",0xFFFFFF)
a("     Write raw file bytes to tape at offset",0xAAAAAA)a("",0xFFFFFF)a(" Encryption (FEAT-10)",0x00FF00)
a("  tape encrypt <passphrase>      Encrypt the tape's data archive",0xFFFFFF)
a("  tape decrypt <passphrase>      Decrypt the tape's data archive",0xFFFFFF)
a("  tape vault encrypt <src> <dst> <passphrase>",0xFFFFFF)
a("     Encrypt any file (works on floppy paths too)",0xAAAAAA)
a("  tape vault decrypt <src> <dst> <passphrase>",0xFFFFFF)a("     Decrypt any vault file",0xAAAAAA)return end
if c=="detect"then bU(b,a)elseif c=="info"then bV(b,a)elseif c=="state"then cg(b,a)elseif c=="label"then bW(b,a)elseif c==
"store"then bX(b,a)elseif c=="restore"then bY(b,a)elseif c=="list"then bZ(b,a)elseif c=="erase"then b_(b,a)elseif
c=="dump"then ca(b,a)elseif c=="seek"then cb(b,a)elseif c=="play"then ce(b,a)elseif c=="stop"then cf(b,a)elseif c=="rewind"then
cj(b,a)elseif c=="speed"then ch(b,a)elseif c==bv then ci(b,a)elseif c=="load"then ck(b,a)elseif c==bL then cl(b,a)elseif c==bK then cm(b,a)elseif c==
"vault"then cn(b,a)elseif c=="raw"then local d=b[2]
if d=="read"then cc(b,a)elseif d=="write"then cd(b,a)else
a("Usage: tape raw read|write ...",0xAAAAAA)
a("  tape raw read <offset> <length> <file>",0xAAAAAA)a("  tape raw write <offset> <file>",0xAAAAAA)end else
a("Unknown subcommand: "..tostring(c),0xFF6600)a("Type 'tape help' for usage.",0xAAAAAA)end end;aY.commands={tape=co}return aY