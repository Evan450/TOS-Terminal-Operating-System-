local s="string"local t=require("component")
local p=require("computer")local q
do local a,b=pcall(require,"shell.keys")q=a and b or nil end;local function v(b,a)if q and q.is then return q.is("quit",b,a)end;return
b==17 or a==68 or a==1 end;local function w()
if
q and q.label then local a=q.label("quit")if a~=""then return a end end;return"^Q"end;local u={}local o=7777
local x="RCPILOT1"local r=crypto;if not(r and r.hmac)then
local a,b=pcall(require,"kernel.crypto")if a then r=b end end;local function y(a)return
(r.random or r.salt)(a)end
local function z()return
(y(16):gsub(".",function(a)return
("%02x"):format(a:byte())end))end
local function A(b,a,c)local d=z()
local e=b.."|"..tostring(a or"").."|"..d;local f=r.hmac(c,e)local g=
a and("arg="..tostring(a)..",")or""return
string.format('{magic="%s",op="%s",%snonce="%s",mac="%s"}',x,b,g,d,f)end
local function B(b,a)local c=_G._TOS and _G._TOS.keychain
if c and c.isUnlocked and
c.isUnlocked(a)then local e="rc:".. (b or""):sub(1,8)
local d=c.get(e,a)if d then return d end end;return nil end
u.commands={rc=function(b,a)a=a or print;local h=b[1]
if not h then
a("Usage: rc <robot-address> | rc scan")
a("  `rc scan` lists the robots in range, with their addresses.")
a("  The robot must be running the rc-pilot EEPROM. rc asks for the")
a("  shared secret, or takes it from 'rc <addr> --secret <secret>'.")
a("  The robot's chip image is /usr/share/rc-pilot/eeprom-rc-pilot.lua:")
a("  swap a blank EEPROM in, `flash` that file, and swap yours back.")return end;local c,n
for G in t.list("modem")do local I,H=pcall(t.proxy,G)n=true;if
I and H and H.isWireless and H.isWireless()then c=H;break end end;if not n then a("No modem")return end;if not c then
a("Modem is not wireless. RC pilot needs a wireless modem.")return end
local function C()local G,H=c.open(o)if G==nil then
a(
"Cannot listen on port "..o..": "..tostring(H))return false end;return true end
if h=="scan"then if not C()then return end
c.broadcast(o,'{magic="RCPILOT1",op="who"}')a("Asking who is in range...")local H,G={},0
local I=p.uptime()+3
while true do local K=I-p.uptime()if K<=0 then break end
local M,O,J,N,O,L=p.pullSignal(K)
if
M=="modem_message"and N==o and type(L)==s and not H[J]then local P,Q=L:match('op="here",keyed=(%a+),kind="(%a+)"')if P then
H[J]=true;G=G+1
a("  "..
J.."  "..Q..
(P=="true"and""or"  (no secret on its chip: it will ignore you)"))end end end;c.close(o)if G==0 then
a("Nothing answered. Is the robot on, in range, and running the rc-pilot chip?")end;return end;local d=nil;local g=_G._TOS or{}
local k=g.trust or(g.net and g.net.trust)
if k and k.listPeers then local G,H=pcall(k.listPeers)
for J,I in ipairs(G and H or{})do local K=
I.address or I.addr;if type(K)==s and K:sub(1,#h)==h then d=K
break end end end;d=d or h;if#d<16 then
a("Target address looks too short. Give the robot's full modem address.")return end;local e
for G=2,#b do
if b[G]=="--secret"and
b[G+1]then e=b[G+1]
a("Note: --secret puts the shared secret in this seat's command history.")
a("      Leave --secret off and rc asks for it, without showing it.")end end;if not e then
local G=g.users and g.users.currentSession and g.users.currentSession()e=B(d,G)end
if not e then
local H,G=pcall(require,"compat.term")
if
H and type(G)=="table"and type(G.read)=="function"then
a("Shared secret for "..d:sub(1,8).."... (not echoed): ")local J,I=pcall(G.read,nil,false,nil,"*")if J and type(I)==s then
e=I:gsub("[\r\n]+$","")end end end
if not e or#e<16 then
a("No shared secret (16+ characters). Run rc again and type it when")
a("asked, or, for a script only:  rc <addr> --secret <secret>")return end;if not C()then return end
a("RC pilot active. Target: "..d:sub(1,12).."...")
a("Keys: WASD/arrows | Q/E turn | Space/Shift up/down | F use | X break | B place | 1-9 slot | P ping | "..w().." quit")
local function F(H,G)if G==17 or G==200 then return"move:f"end;if G==31 or G==208 then
return"move:b"end;if G==30 or G==203 then return"move:l"end;if G==32 or
G==205 then return"move:r"end;if G==16 then return"turn:l"end;if G==18 then return
"turn:r"end;if G==57 then return"up"end
if G==42 then return"down"end;if G==33 then return"use:f"end;if G==45 then return"swing:f"end;if G==48 then
return"place:f"end;if G==25 then return"ping"end
if G>=2 and G<=10 then return"select",G-1 end;return nil end;local i,l={},nil;local f={}local j=false;local D=5
local function m(G,H)local I,J=pcall(c.send,d,o,A(G,H,e))if
not I then
a("The wireless card is gone: "..tostring(J))end;return I end
local function E(G)f[#f+1]={at=p.uptime(),show=G}return m("ping")end
while true do
if f[1]and p.uptime()-f[1].at>D then local L=f[1].show;f={}
if L or
not j then
a("  No answer in "..D.." s. Is it on, in range, at that address, and is the")
a("  secret the one on its chip? (`rc scan` lists who can hear you.)")end;j=true end;local G,K,I,H,K,J=p.pullSignal(0.5)
if G=="key_down"then local N,L=I,H;if v(N,L)then c.close(o)
a("RC pilot exited.")return end;local M,O=F(N,L)
if M then local P,Q=true,p.uptime()local R=i[L]and
Q-i[L]<1.5;i[L]=Q
if not R then l=nil
if M=="ping"then P=E(true)else P=m(M,O)end elseif M~="ping"and#f==0 then if l==L then P=m(M,O)end;l=L;P=P and E(false)end;if not P then return end end elseif G=="key_up"then i[H]=nil elseif G=="tos_focus"then i={}elseif G=="interrupted"then c.close(o)
a("RC pilot exited.")return elseif G=="modem_message"then local L=J
if type(L)==s then
local M=L:match('op="pong",arg=(%d+)')if M then local N=table.remove(f,1)
if N and N.show then
a("  pong @ uptime="..M)elseif j then a("  It answers again.")end;j=false end end end end end}return u