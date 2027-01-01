local ag,M="pair_init from ","string"local O=require("computer")local I={}
local J=nil;local K=nil;local L=nil;local P=nil;local Q=nil;local N=nil;local F=nil;local H="chatpair"local U=300
local V="ABCDEFGHJKMNPQRSTUVWXYZ23456789"local W=24;local X=25;local Y="tos-chat-pair-v1"local G=nil;local Z="root"local _=3
function I.init(a)J=a and a.crypto or
require("kernel.crypto")K=a and a.protocol or
require("kernel.net.protocol")
L=a and a.trust or nil;F=a and a.log or nil;P=a and a.net or nil end;local function aa()if P then return P end;local a,b=pcall(require,"kernel.net")if a then P=b end
return P end
local ah="abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789"
local function ai(a)a=a or W;local b,c={},#V
while#b<a do local d=J.salt(64)
for e=1,#d do if#b>=a then break end
local h=d:sub(e,e)local g=ah:find(h,1,true)local f;if g then f=((g-1)%c)+1 else
local i=d:byte(e)if i<248 then f=(i%c)+1 end end;if f then
b[#b+1]=V:sub(f,f)end end end;return table.concat(b)end;local function ab(a)return J.hashPassword(a,Y)end
local function R(a,b,c,d)local e,f=tostring(b or""),tostring(
c or"")if e>f then e,f=f,e end;return
J.hmac(a,e.."|"..f.."|"..
tostring(d or 0))end;local S=2
local function ac()return
(J.salt(16):gsub(".",function(a)
return string.format("%02x",a:byte())end))end
local function T(a,b,c,d,e,f)local g,h=tostring(b or""),tostring(c or"")if g>h then g,h=h,g end;return
J.hmac(a,table.concat({"v2",g,h,tostring(
d or 0),tostring(e or""),tostring(f or"")},"|"))end
local function ad(a,b,c,d,e)local f,g=tostring(b or""),tostring(c or"")if f>g then f,g=g,f end;return
J.hmac(a,table.concat({Y,"link",f,g,tostring(d),tostring(e)},"|"))end;local function ae(a)return
type(a)==M and#a>=16 and#a<=64 and not a:find("[^%x]")end
local function af(a)if
not L then return false,"trust manager unavailable"end
local b=L.getLevel(a)if
b< (L.LEVEL and L.LEVEL.TRUSTED or 2)then
return false,"peer must be TRUSTED before pairing (run 'net trust <addr> full' first)"end;return true end
function I.startWindow(a)if not J then return nil,"chatpair not initialized"end;if a~=nil and(
type(a)~=M or a=="")then
return nil,"peer address required"end;local c=O.uptime()
local b=ai(a and X or W)
G={code=b,secret=ab(b),opens_at=c,expires_at=c+U,paired_with={},peer=a}if F then
F.info(H,"pairing window opened ("..U.."s)")end;return b,G.expires_at end;function I.closeWindow()G=nil
if F then F.info(H,"pairing window closed")end end
function I.windowOpen()if not G then return false end;if
O.uptime()>G.expires_at then G=nil;return false end;return true end;function I.windowInfo()if not I.windowOpen()then return nil end
return{expires_in=G.expires_at-O.uptime(),paired=
#G.paired_with,peer=G.peer}end;function I.setMeshSend(a)
Q=a end
function I.onMeshPair(c,b,a)
if type(b)~="table"or type(a)~=M then return end
if c=="init"then
if I.windowOpen()and not G.peer then if F then
F.warn(H,"pair_init over the mesh from "..a:sub(1,8)..
" refused: over the mesh, open the window for that peer (net pair start <peer>)")end
return end
I.onPairInit({payload=b},a,function(d)
if Q then pcall(Q,a,"confirm",d.payload)end end)elseif c=="confirm"and N and N.peer==a then N.fn(b)end end
function I.onPairInit(c,a,b)
if not I.windowOpen()then if F then
F.warn(H,ag..
tostring(a):sub(1,8).." but no window open")end;return end;local d=c.payload or{}
if
type(d.mac)~=M or type(d.ts)~="number"then if F then
F.warn(H,"malformed pair_init from "..tostring(a):sub(1,8))end;return end
if G.peer and a~=G.peer then if F then
F.warn(H,ag..tostring(a):sub(1,8).." refused: this window is for "..
tostring(G.peer):sub(1,8))end;return end;for s,r in ipairs(G.paired_with)do
if r==a then if F then
F.warn(H,"duplicate pair_init from "..tostring(a):sub(1,8))end;return end end
local l,m=af(a)
if not l then if F then
F.warn(H,ag..tostring(a):sub(1,8).." refused: "..m)end;return end;local e=aa()
local f=e and e.getAddress and e.getAddress()or nil
if not f then if F then
F.warn(H,"pair_init: no local address; dropping")end;return end;local n=R(G.secret,f,a,d.ts)
if not J.ctEquals(n,d.mac)then if F then
F.warn(H,
"pair_init MAC mismatch from "..tostring(a):sub(1,8))end;return end;local g=(d.v==S)
if
g and not
(ae(d.nonce)and type(d.mac2)==M and J.ctEquals(T(G.secret,f,a,d.ts,d.nonce,
nil),d.mac2))then if F then
F.warn(H,"pair_init v2 MAC mismatch from "..tostring(a):sub(1,8))end;return end;local i=g and ac()or nil
local o=g and ad(G.secret,f,a,d.nonce,i)or G.secret;local p,q=L.setSecret(Z,a,o,_)
if not p then if F then
F.warn(H,"setSecret failed for "..
tostring(a):sub(1,8)..": "..tostring(q))end;return end;G.paired_with[#G.paired_with+1]=a
if F then
F.info(H,"paired with "..
tostring(a):sub(1,12).."...")
if not g then
F.warn(H,tostring(a):sub(1,8)..
" paired with the older (v1) handshake: "..
"it shares this window's secret with any other v1 peer paired in it. ".."Update it and pair again.")end end;local j=O.uptime()local h={mac=R(G.secret,f,a,j),ts=j}
if g then h.v=S
h.nonce=i;h.mac2=T(G.secret,f,a,j,d.nonce,i)end
local k=K.makePacket(K.TYPE.CHAT_PAIR_CONFIRM,h,{to=a})
if b then pcall(b,k)elseif e and e.send then pcall(e.send,a,k)end end
function I.connect(a,b,c)
if not J or not K or not L then return false,"chatpair not initialized"end
if type(a)~=M or a==""then return false,"peer address required"end
if type(b)~=M or#b<4 then return false,"pairing code required"end;local q,r=af(a)if not q then return false,r end;local e=aa()if not e or not e.send or
not e.on or not e.off then
return false,"net module unavailable"end
local m=b:upper():gsub("[^%w]","")local f=ab(m)local n=(#m==X)local j=O.uptime()local g=
e.getAddress and e.getAddress()or nil
if not g then return false,"no local address"end;local h,d=false,nil
local o=e.onceFrom(K.TYPE.CHAT_PAIR_CONFIRM,a,function(w)if not h then d=w.payload;h=true end end)
N=n and
{peer=a,fn=function(w)if not h then d=w;h=true end end}or nil;local i=ac()
local p=K.makePacket(K.TYPE.CHAT_PAIR_INIT,{mac=R(f,g,a,j),ts=j,v=S,nonce=i,mac2=T(f,g,a,j,i,nil)},{to=a})local s,t=e.send(a,p)local k=false;if Q and n then
k=(pcall(Q,a,"init",p.payload))end
if not s and not k then
e.off(K.TYPE.CHAT_PAIR_CONFIRM,o)N=nil;return false,"send failed: "..tostring(t)end
e.waitFor(function()return h end,c or(k and 30 or 10))e.off(K.TYPE.CHAT_PAIR_CONFIRM,o)N=nil;if not h then
return false,
"no confirmation (wrong code, window expired, or peer offline)".."  [E-503 ERR_NET_PAIR_FAILED]"end
if

type(d)~="table"or type(d.mac)~=M or type(d.ts)~="number"then return false,"malformed confirm"end;local l
if d.v==S then
if not
(ae(d.nonce)and type(d.mac2)==M and
J.ctEquals(T(f,g,a,d.ts,i,d.nonce),d.mac2))then
return false,"confirm MAC mismatch (wrong code or attacker on wire)"end;l=ad(f,g,a,i,d.nonce)else local w=R(f,g,a,d.ts)
if
not J.ctEquals(w,d.mac)then return false,"confirm MAC mismatch (wrong code or attacker on wire)"end;l=f
if F then
F.warn(H,a:sub(1,8).." answered with the older (v1) handshake; "..
"the link uses the pairing window's shared secret. Update it and pair again.")end end;local u,v=L.setSecret(Z,a,l,_)if not u then return false,
"local setSecret failed: "..tostring(v)end
if F then F.info(H,"paired with "..
a:sub(1,12).."...")end;return true end;return I