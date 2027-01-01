local aB,am="kernel.process","string"local at=require("component")
local ad=require("computer")local Z={}local ab=nil;local _=nil;local ac=nil;local aO=8;local aC=256
local function aD(a,d,b,c)if
type(b)~=am or type(c)~="number"then return true end;local e=a[d]
if not e then
a.__order=a.__order or{}if#a.__order>=aC then local f=table.remove(a.__order,1)
if f~=nil then a[f]=nil end end
a.__order[#a.__order+1]=d;a[d]={epoch=b,maxSeq=c,retired={},retiredOrder={}}return true end;if e.epoch==b then
if c<=e.maxSeq then return false,"stale or replayed sequence"end;e.maxSeq=c;return true end
if
e.retired[b]then return false,"replayed packet from a retired epoch"end;e.retired[e.epoch]=true
e.retiredOrder[#e.retiredOrder+1]=e.epoch;if#e.retiredOrder>aO then
local f=table.remove(e.retiredOrder,1)e.retired[f]=nil end;e.epoch=b
e.maxSeq=c;return true end;Z._seqCheck=aD;local af=nil;local ag=nil;local ae=nil;local aj={}local ah=42;local ai=nil
local au={[14]="Ethernet-over-OC",[148]="the GUI service",[4096]="MultICE / Minitel",[4378]="GERTi",[4379]="GERTi",[4662]="short messages",[9100]="the network print service",[9900]="Zorya BIOS LAN boot"}Z.REGISTERED_PORTS=au;function Z.portOwner(a)return au[a]end;function Z.kernelPorts()
local a={[ah]=true}if ai then a[ai]=true end;return a end
local as=true;local ap="tos"local ay=false;local ak={}local aa=nil;local ao=nil;local al=nil;local az;local aq
local av="No network card is in this machine"
local function aE()aj,af,ag={},nil,nil
for a in at.list("modem")do local c,b=pcall(at.proxy,a)
if c and b then
pcall(b.open,ah)if ai then pcall(b.open,ai)end;local d=false
pcall(function()d=b.isWireless()end)
table.insert(aj,a==ae and 1 or#aj+1,{addr=a,proxy=b,wireless=d})if aa then
aa.info("net",string.format("Modem %d: %s [%s]",#aj,d and"wireless"or"wired",a:sub(1,8).."..."))end end end
if aj[1]then af,ae=aj[1].proxy,aj[1].addr;if aa and#aj>1 then
aa.info("net",#aj.." NICs active (multi-modem)")end
if aa then local a=ai and
("ports "..ah..", "..ai)or
("port "..ah.." (single-port mode)")aa.info("net",
"Listening on "..a)end end
for a in at.list("tunnel")do local c,b=pcall(at.proxy,a)if c and b then ag=b;if aa then
aa.info("net","Linked card detected")end end;break end;return af~=nil or ag~=nil end
local function aF(b,b,a)if a~="modem"and a~="tunnel"then return end;local c=ae
if not aE()then if aa then
aa.warn("net","No network card is left. The network goes on when one is in.")end;return end;if Z._meshctl then Z._meshctl.myAddr=ae end
if c and ae~=c and aa then
aa.warn("net",
"This machine goes by "..
ae:sub(1,8).."... on the network now, not "..
c:sub(1,8).."...: whoever trusted the old card has to trust the new one")end end
function Z.init(a)aa=a.log;ao=a.config;al=a.event
ab=require("kernel.net.protocol")_=require("kernel.net.trust")
ac=require("kernel.crypto")_.init({fs=a.fs,crypto=ac,log=aa,config=ao})
Z._trustToken=
_.getBootstrapToken and _.getBootstrapToken()or nil;if _.setHelloSender then
_.setHelloSender(function(g)return Z.hello(g)end)end
if ao then
ah=ao.get("listenPort")or 42;local g=ao.get("broadcastPort")ai=
(type(g)=="number"and g~=ah)and g or nil;as=
ao.get("encryptComms")~=false
ap=ao.get("hostname")or"tos"end
for h,g in ipairs({ah,ai})do local i=g and au[g]
if i and aa then
aa.warn("net",string.format(
"Port %d is registered to %s: TOS traffic will share ".."that network. TOS's own port is 42 (listenPort in /etc/tos.cfg).",g,i))end end;if not aE()then
if aa then aa.warn("net","No network hardware detected")end;return false end
if al then
al.on("modem_message",function(k,l,g,h,i,j)
Z.handleIncoming(g,h,i,j)Z.meshTick()end,"net")al.on("component_added",aF,"net")
al.on("component_removed",aF,"net")end;ay=true;local d,b=pcall(require,"kernel.net.chatpair")
if
d and b and b.init then b.init({crypto=ac,protocol=ab,trust=_,log=aa})
Z._chatpair=b
Z.on(ab.TYPE.CHAT_PAIR_INIT,function(g,h)b.onPairInit(g,h)end)
if aa then aa.info("net","Chat-pair handler registered")end elseif aa then
aa.warn("net","chatpair module unavailable: "..tostring(b))end
local function e(g)local i,h="/var/lib/mesh","/var/lib/mesh/state.dat"
local j=require("kernel.serialize")
return
{load=function()if not(g and g.exists and g.exists(h))then
return nil end;return j.loadFile(g,h)end,save=function(k)if
not g then return end
if not g.exists(i)then g.makeDirectory(i)end;j.saveFile(g,h,k)end}end;local f,c=pcall(require,"kernel.net.meshctl")
if f and c then
c.init({crypto=ac,serialize=require("kernel.serialize"),log=aa,clock=function()return
ad.uptime()end})
Z._meshctl=c.new({myAddr=ae,clock=function()return ad.uptime()end,freeMemory=require("kernel.hal").freeMemory,store=e(
a and a.fs or(_G._TOS and _G._TOS.fs)),broadcast=function(h)
local k=(
h.kind=="ack")and ab.TYPE.MESH_ACK or ab.TYPE.MESH;local j=ab.makePacket(k,h)local i=h.to
if i and i~="*"then
local l=Z._meshctl:routeFor(i)if l and l~=ae then local m=Z.sendToAddress(l,j)if m then return end
Z._meshctl:invalidateRoute(i)end end;Z.broadcast(j)end,secretFor=function(h)return

_._internalGetSecret and _._internalGetSecret(h,Z._trustToken)or nil end,log=aa})
if Z._chatpair and Z._chatpair.setMeshSend then
Z._chatpair.setMeshSend(function(h,i,j)
local k,l=Z._meshctl:send({svc="pair",to=h,allowPlaintext=true,unsealed=true,payload={kind=i,body=j}})if not k then error(l,0)end;return k end)
Z._meshctl:on("pair",function(h)local i=h and h.payload;if type(i)=="table"then
pcall(Z._chatpair.onMeshPair,i.kind,i.body,h.from)end;return true end)end
local function g(h)if type(h.payload)=="table"then
Z._meshctl:onPacket(h.payload)end end;Z.on(ab.TYPE.MESH,g)Z.on(ab.TYPE.MESH_ACK,g)if aa then
aa.info("net","Mesh transport controller registered")end elseif aa then
aa.warn("net","mesh transport unavailable: "..tostring(c))end;if aa then
aa.info("net","Network initialized (zero-trust mode)")
aa.info("net","Encryption: ".. (as and"enabled"or"disabled"))end;return true end;function Z.getChatPair()return Z._chatpair end;function Z.meshAvailable()
return Z._meshctl~=nil end
function Z.meshSend(a)if not Z._meshctl then
return nil,"mesh not available (no network?)"end;a=a or{}
local b=
a.to and a.to~="*"and _ and _.resolveAddress and _.resolveAddress(a.to)
if b and b~=a.to then local e={}for f,g in pairs(a)do e[f]=g end;e.to=b;a=e end;local c,d=Z._meshctl:send(a)
if

(not c or d==false)and
not a.unsealed and type(a.to)==am and
_.getLevel(a.to)>=_.LEVEL.TRUSTED and not _._internalGetSecret(a.to,Z._trustToken)then Z._askForKey(a.to)end;return c,d end
function Z.meshOn(a,b)
if not Z._meshctl then return false,"mesh not available"end;Z._meshctl:on(a,b)return true end
function Z.meshOff(a)if Z._meshctl then Z._meshctl:off(a)end end;function Z.meshHasHandler(a)
return Z._meshctl~=nil and Z._meshctl:hasHandler(a)end
function Z.meshPending()return Z._meshctl and
Z._meshctl:pending()or 0 end
function Z.meshTick()if not Z._meshctl then return end;local a=ad.uptime()if a-
(Z._lastMeshTick or 0)>=5 then Z._lastMeshTick=a
Z._meshctl:tick(a)end end;function Z.isAvailable()return af~=nil or ag~=nil end;function Z.getAddress()
return ae end;function Z.getHostname()return ap end
function Z.setHostname(a)
if
type(a)~=am or a==""or#a>32 or a:find("%c")then return false,
"hostname must be 1-32 printable characters"end;ap=a;return true end;function Z.modemCount()return#aj end
local aG={ping=true,pong=true,hello=true,hello_ack=true,challenge=true,chall_res=true,deny=true,ch_pair_init=true,ch_pair_conf=true,cl_pair_init=true,cl_pair_conf=true}local aP={mesh=true,mesh_ack=true}
local function aH(...)local a={"tosmac2"}
for b=1,select("#",...)do local c=tostring(
(select(b,...))or"")a[#a+1]=#c..":"..c end;return table.concat(a)end
function Z.send(b,a,c)if not af and not ag then return false,av end;c=c or ah;a.from=ae
a.to=b;local g=_.getLevel(b)local h=aG[a.type]
if
as and g>=_.LEVEL.TRUSTED and not h then
local i=_._internalGetSecret(b,Z._trustToken)
if i and a.payload then local l=ab.serialize(a.payload)
local j,k=ac.encrypt(l,i)a.payload=j;a.enc=k
Z._bootEpoch=Z._bootEpoch or ac.salt(12)Z._sendSeq=Z._sendSeq or{}Z._sendSeq[b]=
(Z._sendSeq[b]or 0)+1;a.epoch=Z._bootEpoch;a.seq=Z._sendSeq[b]
a.nonce=ac.salt(16)a.macv=2
a.mac=ac.hmac(i,aH(a.type,a.to,k,a.epoch,a.seq,a.nonce,j))elseif a.payload and not i then
if aa then
aa.warn("net",string.format("Refusing plaintext send to TRUSTED peer %s (%s): no shared secret; "..
"run 'net trust gen %s' as admin to provision one",b:sub(1,8),a.type or"?",b:sub(1,8)))end;Z._askForKey(b)
return false,"TRUSTED peer has no shared secret; refusing plaintext send"end end;local e=ab.serialize(a)if#e>ab.MAX_SIZE-ab.CARD_ADDS then return false,
"Packet too large"end;local f,d;if af then
f,d=pcall(af.send,b,c,e)else f,d=pcall(ag.send,e)end
if not f then if
tostring(d):find("packet too big",1,true)then return false,"Packet too large"end;return false,
"Send failed: "..tostring(d)end;return true end
function Z.broadcast(b,a)if not af and not ag then return false,av end
a=a or ai or ah;b.from=ae;local d=ab.serialize(b)local c=false;for f,e in ipairs(aj)do
local g=pcall(e.proxy.broadcast,a,d)c=c or g end;if ag then local e=pcall(ag.send,d)
c=c or e end
if not c then return false,"Broadcast failed on all NICs"end;return true end
function Z.sendToAddress(c,b,a)if not af and not ag then return false,av end
a=a or ai or ah;b.from=ae;local e=ab.serialize(b)local d=false;for g,f in ipairs(aj)do
local h=pcall(f.proxy.send,c,a,e)d=d or h end;if ag then local f=pcall(ag.send,e)
d=d or f end
if not d then return false,"Send failed on all NICs"end;return true end
function Z.handleIncoming(a,d,b,c)if not ay then return end;local e,i=ab.deserialize(c)
if not e then return end;local h,j=ab.validate(e)if not h then return end;_.seen(a)e.from=a
e._distance=b;local f=_.getLevel(a)
if f==_.LEVEL.BLOCKED then if aa then
aa.debug("net","Dropped (BLOCKED): "..a:sub(1,8))end;return end
if not _.isAllowed(a,e.type)then
if e.type==ab.TYPE.TRUST_REQ then
local k=aq(
type(e.payload)=="table"and e.payload.hostname or nil)_.addPendingRequest(a,k)az(ab.TYPE.TRUST_REQ,e,a)
return end;if f>=_.LEVEL.KNOWN then
if
e.type~=ab.TYPE.DENY and e.type~=ab.TYPE.ERROR then local k=ab.deny("Insufficient trust level")Z.send(a,k)end end;if aa then
aa.debug("net",string.format("Denied %s from %s (level: %s)",e.type,a:sub(1,8),_.levelName(f)))end;return end
if e.enc and f<_.LEVEL.TRUSTED then if aa then
aa.warn("net",string.format("Stripping enc flag on packet from non-TRUSTED peer %s (%s)",a:sub(1,8),
e.type or"?"))end;e.enc=nil;e.payload=
nil;return end;local g=false
if
e.enc and e.enc~=false and f>=_.LEVEL.TRUSTED then local l=_._internalGetSecret(a,Z._trustToken)local k=nil;if
e.enc=="xor"and ac.hasHardware and ac.hasHardware()then
k="refusing XOR packet on AES-capable receiver (downgrade)"end
if not k then local m=e.nonce
local n=e.mac
if type(m)~=am or#m<8 or#m>64 then k="missing or malformed nonce"elseif
type(n)~=am or#n~=64 then k="missing or malformed MAC"elseif not l then k="no shared secret"else
local o
if e.macv==2 then
o=aH(e.type,e.to,e.enc,e.epoch,e.seq,m,e.payload)else
o=table.concat({e.type or"",e.to or"",e.enc or"",tostring(e.epoch or""),tostring(e.seq or""),m,(
e.payload or"")},"\0")end;local p=ac.hmac(l,o)
if not ac.ctEquals(p,n)then k="MAC mismatch"end end end;if not k then Z._recvSeq=Z._recvSeq or{}
local m,n=aD(Z._recvSeq,a,e.epoch,tonumber(e.seq))if not m then k=n end end
if
not k then Z._seenNonces=Z._seenNonces or{}local m=Z._seenNonces[a]
if not m then Z._seenNonces.__order=
Z._seenNonces.__order or{}local n=Z._seenNonces.__order;if
#n>=aC then local o=table.remove(n,1)
if o~=nil then Z._seenNonces[o]=nil end end;n[#n+1]=a
m={order={},set={}}Z._seenNonces[a]=m end
if m.set[e.nonce]then k="replayed nonce"else m.set[e.nonce]=true
m.order[#m.order+1]=e.nonce;local n=512;if#m.order>n then local o=table.remove(m.order,1)
m.set[o]=nil end end end
if not k then
if type(e.payload)~=am then k="enc flag set but payload is not ciphertext"else
local m=ac.decrypt(e.payload,l,e.enc)
if not m then k="decryption failed (tampered or wrong key)"else
local n=ab.deserialize(m,true)
if not n then k="decrypted payload failed to deserialize"else e.payload=n;e.enc=false;g=true end end end end
if k then if aa then
aa.warn("net",string.format("Dropped enc packet from %s (%s): %s",a:sub(1,8),e.type or"?",k))end;return end end
if
not g and as and f>=_.LEVEL.TRUSTED and not aG[e.type]and not aP[e.type]then
local k=_._internalGetSecret(a,Z._trustToken)
if k and k~=""then
if aa then
aa.warn("net",string.format("Dropped unsealed %s from TRUSTED peer %s: we share a secret, so it "..
"must arrive encrypted (a peer with encryptComms off, or a moved modem)",tostring(e.type),a:sub(1,8)))end;return end end
if e.type==ab.TYPE.PING then local k=ab.pong()
if ao and f>=_.LEVEL.KNOWN then k.payload=
k.payload or{}k.payload.device=ao.deviceType()end;Z.send(a,k)Z._recordPeer(a,e.payload)return end
if e.type==ab.TYPE.PONG then Z._recordPeer(a,e.payload)end
if e.type==ab.TYPE.HELLO and f>=_.LEVEL.KNOWN then
local k=_.getPeer(a)
if k and type(e.payload)=="table"then
k.hostname=aq(e.payload.hostname)pcall(_.noteDhPublicKey,a,e.payload.dhPub)end
local l=ab.helloAck(ap,_G._TOS.version,_.getMyDhPublicKey())Z.send(a,l)end
if e.type==ab.TYPE.HELLO_ACK and f>=_.LEVEL.KNOWN then
local k=_.getPeer(a)
if k and type(e.payload)=="table"then
k.hostname=aq(e.payload.hostname)pcall(_.noteDhPublicKey,a,e.payload.dhPub)end end
if e.type==ab.TYPE.CHALLENGE then if f<_.LEVEL.TRUSTED then return end;Z._challengeRate=
Z._challengeRate or{}local n=ad.uptime()local q=Z._challengeRate[a]or-
math.huge;if n-q<1.0 then
if aa then aa.warn("net","CHALLENGE throttled from "..
a:sub(1,8))end;return end
Z._challengeRate[a]=n;local m=
_._internalGetSecret and _._internalGetSecret(a,Z._trustToken)or nil;if
not m or m==""then return end
local k=e.payload and e.payload.nonce
if type(k)~=am or#k<8 or#k>64 then if aa then
aa.warn("net","Bad challenge nonce from "..a:sub(1,8))end;return end;local o=ac.salt(16)local r,p=pcall(ac.hmac,m,k.."|"..o)if
not r or not p then return end;local l=ab.challengeResponse(k,p)
l.payload=l.payload or{}l.payload.serverNonce=o;Z.send(a,l)return end
if e.type==ab.TYPE.CHALLENGE_RES then Z._proofCame(a,e.payload)end;az(e.type,e,a)end;local aw=nil
local function aQ(a)
if aw==nil then if not ab then return end
aw={[ab.TYPE.FILE_REQ]="kernel.net.transfer",[ab.TYPE.REMOTE_EXEC]="kernel.net.remote",[ab.TYPE.NETFS_REQ]="kernel.netfs"}end;local b=aw[a]if not b then return end;aw[a]=nil;local c,d=pcall(require,b)if
not c and aa then
aa.warn("net","Lazy handler load failed ("..b.."): "..tostring(d))end end
az=function(a,b,c)aQ(a)
if ak[a]then
for e,d in ipairs(ak[a])do local f,g=pcall(d.cb,b,c)if not f and aa then
aa.warn("net",
"Listener error for "..tostring(a)..": "..tostring(g))end end end
if ak["*"]then
for e,d in ipairs(ak["*"])do local f,g=pcall(d.cb,b,c)if not f and aa then
aa.warn("net",
"Catch-all listener error: "..tostring(g))end end end end;local aI={}
local aR={fileshare="kernel.net.transfer",rshd="kernel.net.remote",netfsd="kernel.netfs"}
function Z.setServiceArm(a,b)aI[a]=b and true or false;local c=aR[a]
if c and package and
package.loaded and package.loaded[c]then
local d=package.loaded[c]local e=d and(d.arm or d.setEnabled)if e then
e(b and true or false)end end end;function Z.getServiceArm(a)return aI[a]==true end;local aA=1
function Z.on(a,b,c)if not ak[a]then
ak[a]={}end;local e=aA;aA=aA+1
local d=c and package.loaded[aB]
ak[a][#ak[a]+1]={cb=b,id=e,pid=d and d.caller and d.caller()or nil}return e end
function Z.purgeOwner(a)for c,b in pairs(ak)do for d=#b,1,-1 do
if b[d].pid==a then table.remove(b,d)end end end end
function Z.off(a,b)if not ak[a]then return false end;for c,d in ipairs(ak[a])do if d.id==b then
table.remove(ak[a],c)return true end end;return
false end
function Z.onceFrom(a,b,c)local d=false;return
Z.on(a,function(f,e)if d or e~=b then return end;d=true;c(f,e)end)end
function Z.offAll(a)if type(a)~="table"then return end;for c,b in ipairs(a)do
if
type(b)=="table"and b.type and b.id then Z.off(b.type,b.id)end end end
local function aS()local a=package.loaded[aB]if
a and type(a.inProcess)=="function"then return a.inProcess()end;return
(coroutine.isyieldable and
coroutine.isyieldable())and true or false end
function Z.waitFor(a,b)local e=ad.uptime()+ (b or 10)local c;local function f(g,...)
return g,table.pack(...)end
local function d(g)local h=c and package.loaded[aB]if h and
h.unread then h.unread(c)end;return g end
while not a()do if ad.uptime()>=e then return d(false)end
if aS()then
local h=package.loaded[aB]local i,g;if h and h.waitTurn then i,g=f(h.waitTurn())else
g=table.pack(coroutine.yield())end;if
g[1]=="key_down"or g[1]=="clipboard"then c=c or{}c[#c+1]=g end
if i then return d(false)end else
local g=(al and al.pull)and al or package.loaded["kernel.event"]
if type(g)=="table"and type(g.pull)=="function"then if g.keep then
g.keep(g.pull(0.5))else g.pull(0.5)end else ad.pullSignal(0.5)end end end;return d(true)end;local ax={}local aT=60;local ar={}local aJ=1.6;local aU=32
local function aV(c,d,ac)if ac and ac.ctEquals then
return ac.ctEquals(c,d)end
if type(c)~=am or type(d)~=am then return false end;local a,b=#c,#d;local f=a>b and a or b;local e=a~b
for g=1,f do
local h=g<=a and c:byte(g)or 0;local i=g<=b and d:byte(g)or 0;e=e| (h~i)end;return e==0 end
local function aK(a,b,c)if not ab then return false,"protocol unavailable"end;if
not a or a==""then return false,"no address"end;if not _ then
return false,"trust manager unavailable"end;if _.getLevel(a)<_.LEVEL.TRUSTED then return false,
"peer not trusted"end
if not c then local g=ax[a]if g and
ad.uptime()<g then return true end end;local e=
_._internalGetSecret and _._internalGetSecret(a,Z._trustToken)or nil;if
not e or e==""then
return false,"no shared secret with peer  [E-502 ERR_NET_NO_SECRET]"end;local f=ad.uptime()
local d=ar[a]
if
not(d and d.secret==e and f<d.deadline)then local g
if ac.salt then g=ac.salt(16)else local j={}for k=1,16 do
j[k]=string.char(math.random(0,255))end;g=table.concat(j)end;d={secret=e,nonce=g,deadline=f+ (b or 5),again=f+aJ}
local h,i=Z.send(a,ab.challenge(d.nonce))
if not h then return false,"send failed: "..tostring(i)end;ar[a]=d end;return d end
local function aL(b,a)
if not a.got and ad.uptime()>=a.again then
a.again=ad.uptime()+aJ;Z.send(b,ab.challenge(a.nonce))end;return a.got end
local function aM(b,a)local d=a.secret;if ar[b]==a then ar[b]=nil end;if not a.got then
return false,"challenge timeout"end;if _.getLevel(b)<_.LEVEL.TRUSTED or
_._internalGetSecret(b,Z._trustToken)~=d then
return false,"trust changed while asking"end
if a.proven then return true end;local f,g,c=a.nonce,a.proof,a.serverNonce;if
type(c)~=am or#c<8 or#c>64 then return false,"bad server nonce"end;local e;do
local i=f.."|"..c;local j,h=pcall(ac.hmac,d,i)
if not j or not h then return false,"hmac failed"end;e=h end
if not aV(g,e,ac)then if aa then
aa.warn("net",
"Challenge proof mismatch from "..b:sub(1,8))end;return false,"bad proof"end;a.proven=true;ax[b]=ad.uptime()+aT;return true end
function Z.verifyPeer(a,b,c)local d,e=aK(a,b,c)if type(d)~="table"then return d,e end
Z.waitFor(function()return
aL(a,d)end,d.deadline-ad.uptime())return aM(a,d)end
local function aN(b,a)local c=a.waiting;if not c then return end;a.waiting=nil
al.cancelTimer(a.timer)
for e,d in ipairs(c)do local h,f,g=pcall(aM,b,a)if not h then f,g=false,f end
local i,j=pcall(d,f,g)if not i and aa then
aa.warn("net","Request from "..
b:sub(1,8).." failed: "..tostring(j))end end end
function Z.whenVerified(a,b,c)if not(al and al.interval)then
return b(Z.verifyPeer(a,c))end;local d,e=aK(a,c)
if type(d)~="table"then return b(d,e)end;if not d.waiting then d.waiting={}
d.timer=al.interval(0.5,function()aL(a,d)if ad.uptime()>=d.deadline then
aN(a,d)end end,"net-proof")end
if
#d.waiting>=aU then return b(false,"too many requests waiting")end;d.waiting[#d.waiting+1]=b end
function Z._proofCame(b,a)local c=ar[b]if not c or c.got or type(a)~="table"or
a.nonce~=c.nonce then return end
c.proof,c.serverNonce,c.got=a.proof,a.serverNonce,true;aN(b,c)end
function Z.invalidateVerification(a)if a then ax[a],ar[a]=nil,nil else ax,ar={},{}end end
function Z.discover()local a=ab.ping()return Z.broadcast(a,ai)end
function Z._askForKey(a)Z._helloAsked=Z._helloAsked or{}local b=ad.uptime()if
b- (
Z._helloAsked[a]or-math.huge)<30 then return end;Z._helloAsked[a]=b
pcall(Z.hello,a)end
function Z.hello(a)local b=_.getLevel(a)if b<_.LEVEL.KNOWN then
return false,"Peer must be KNOWN to exchange hellos"end
local c=ab.hello(ap,_G._TOS.version,_.getMyDhPublicKey())return Z.send(a,c)end
function Z.sendMessage(a,b)local e=_.getLevel(a)if e<_.LEVEL.TRUSTED then
return false,"Peer must be TRUSTED to send messages"end;local c=ab.message(b,as)
local d,f=Z.send(a,c)return d,f,d and c.seq or nil end
function Z.requestTrust(a)local b=ab.trustRequest(ap)return Z.send(a,b)end;function Z.getTrust()return _ end;local an={}local aW=64;function aq(a)
if type(a)~=am then return nil end;a=a:gsub("%c",""):sub(1,32)
if a==""then return nil end;return a end
function Z._recordPeer(a,b)if
type(a)~=am then return end;local e=ad.uptime()
local f=_ and _.getLevel(a)or 0;local c=nil;local d=nil
if type(b)=="table"then c=aq(b.hostname)d=aq(b.device)end
if _ then local g=_.getPeer(a)if g then c=c or aq(g.hostname)end end
if an[a]==nil then local g,h,i=0,nil,nil
for k,j in pairs(an)do g=g+1
local l=(
((j.trust or 0)>0)and 1e12 or 0)+ (j.lastSeen or 0)if not i or l<i then h,i=k,l end end;if g>=aW and h then an[h]=nil end end;an[a]={addr=a,lastSeen=e,hostname=c,device=d,trust=f}end
function Z.peers()local a={}
for c,b in pairs(an)do
local d=_ and _.getPeer and _.getPeer(c)if d and d.level~=nil then b.trust=d.level end;if d and d.hostname then
b.hostname=d.hostname end;a[#a+1]=b end
table.sort(a,function(c,d)
return(c.hostname or"")< (d.hostname or"")end)return a end
function Z.findPeer(a)if type(a)~=am or a==""then return nil end
if an[a]then return an[a]end
for c,b in pairs(an)do if b.hostname and b.hostname==a then return b end end
for b,c in pairs(an)do if b:sub(1,#a)==a then return c end end;return nil end
function Z.scan(a)if not Z.isAvailable()then return{},av end;a=a or 3;local c={}
local d=Z.on(ab.TYPE.PONG,function(f,e)
Z._recordPeer(e,f.payload)c[e]=an[e]end)Z.discover()
Z.waitFor(function()return false end,a)Z.off(ab.TYPE.PONG,d)local b={}
for f,e in pairs(c)do b[#b+1]=e end;return b end;function Z.getProtocol()return ab end
function Z.status()local a=_.stats()
return
{available=Z.isAvailable(),address=ae and(
ae:sub(1,8).."...")or"none",fullAddress=ae,hostname=ap,listenPort=ah,portOwner=au[ah],encrypted=as,hasModem=af~=nil,hasTunnel=ag~=nil,peers=a}end
function Z.shutdown()ay=false;if af then
pcall(function()af.close(ah)if ai then af.close(ai)end end)end;if aa then
aa.info("net","Network shut down")end end;return Z