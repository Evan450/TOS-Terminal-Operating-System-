local E="key_down"local m,a=component,computer
local q,y,r,u=m.list,0x00ff00,0xaaaaaa,0xff0000;local F=a.uptime()local f=q("eeprom")()local function s(I,...)
local J,K=pcall(m.invoke,f,I,...)if J then return K end end
a.getBootAddress=function()return(
s("getData")or""):match("^[^\n]*")end;a.setBootAddress=function(I)return s("setData",I)end
local e,c=pcall(m.proxy,q("gpu")())local i=q("screen")()if not e or not i then c=nil end;local p,j,v,n=50,16,1,2
if
c then pcall(c.bind,i)local e,I,J=pcall(c.maxResolution)if e and I and J then
p,j=math.min(80,I),math.min(25,J)end;pcall(c.setResolution,p,j)
e,I=pcall(c.getDepth)if e and I then v=I end;pcall(c.setBackground,0)
pcall(c.fill,1,1,p,j," ")end
local function z(J,K,I)if
c and not
pcall(function()c.setForeground(v<2 and 0xffffff or K)
c.fill(1,I,p,1," ")c.set(1,I,J:sub(1,p))end)then c=nil end end;local function g(I,J)z(tostring(I),J,n)n=n+1 end;local t="POST"local function h(I,J)
t=t..I;z(t,J or r,1)end
local function w(e)local f,I,m;repeat
f,I,I,m=a.pullSignal(1e9)until f==E;if e and m==32 then
a.setBootAddress("SKP:"..e)end;a.shutdown(true)end
local function o(I,J,e)
local K=(s("getData")or""):gsub("\nSRM:%S*","")s("setData",K.."\nSRM:"..I)h("FAILED",u)
g("SRM "..I..": "..
tostring(J),0xff6600)g("Any key reboots. Then run 'srm'",r)if e then
g("d: other disk",r)end;a.beep(400,.4)
for L=1,I:byte(2)-48 do a.beep(900,.1)end;w(e)end;h"."if not load("return 1<<1")then
o("C1","Lua 5.3+ CPU: sneak-click it to switch")end;h"."local G=("%s  %.0fK"):format(_VERSION,
a.totalMemory()/1024)h"."
local function A(I)
local e,J=pcall(function()
local K=m.proxy(I)
if K.exists then return K.exists("/init.lua")and K end;local i,L=K.readSector(1),{}if i:sub(1,5)~="TBFS\1"then return end
local M,N=("<I4I4"):unpack(i,32)for O=M+1,M+N do L[#L+1]=K.readSector(O)end
i=("<s4"):unpack(table.concat(L))return i~=""and i end)return e and J end
local function B(I,J)local e,K=pcall(I.getLabel)return e and K or J:sub(1,8)end;local d,k,b=a.getBootAddress(),{}
k[d:match"^SKP:(.+)"or 0]=1;local j
repeat local f,J,K,I=a.pullSignal(0)if f==E then if I==32 then k[d]=1;j=1 else
a.pushSignal(f,J,K,I)end;f=nil end until not f;b=not k[d]and A(d)local x=false
while not b do local I,J;for L,K in
ipairs{"filesystem","drive"}do
for M in q(K,true)do if not I and not k[M]then J=A(M)I=J and M end end end
if I then n=2
g("Boot drive changed: "..
I:sub(1,8).." "..B(J,""),0xffaa00)
g("Y=save Shift+Enter=once d=other disk, else halt",r)local L,K=a.uptime()+30
repeat
local f,O,N,M=a.pullSignal(L-a.uptime())
if f==E then
if M==42 or M==54 then K=1 elseif N==89 or N==121 then a.setBootAddress(I)b=J elseif
M==28 and K then x=true;b=J elseif M==32 then if not j then k[I]=1;I=nil end;j=1 else break end elseif f=="key_up"then if M==32 then j=nil elseif M==42 or M==54 then K=nil end end until b or not I or a.uptime()>=L;n=3
if b then d=I
g(x and"One-time boot"or"Boot drive saved",y)elseif I then g("Boot cancelled",u)w()end elseif next(k)then k={}else
o("D2","Need an /init.lua disk or a TBFS drive")end end;h"."_G._BIOS_DEPTH=v;_G._BIOS_ONETIME=x
local function C(I)
if a.uptime()-F<.5 then t="POST: "end;h("OK  "..G.."  Booting "..I,y)if
a.energy()<a.maxEnergy()/10 then
g("Low power: this machine may stop",0xffaa00)end;pcall(a.beep)_G._BIOS_CY=n end
if not b.open then local I,J=load(b,"=tbfs-boot","t")
if not I then o("B3",J)end;h"."C("raw "..d:sub(1,8))_G._TBFS_BOOT_DRIVE=d;b=nil
I,J=pcall(I)if not I then
g("TBFS boot failed: "..tostring(J),u)end;w()end;local l={}
if
not
pcall(function()local I=b.open("/init.lua")repeat local J=b.read(I,4096)
l[#l+1]=J until not J;b.close(I)end)or#l<1 then o("I5","cannot read /init.lua",d)end;l=table.concat(l)local D,H=load(l,"=init.lua","t")if not D then
o("I6",H,d)end;h"."if l:find("TOS",1,true)and
not b.exists("/tos/kernel/init.lua")then
o("K4","/tos/kernel/init.lua is missing",d)end;h"."
C(B(b,d))return D(b)