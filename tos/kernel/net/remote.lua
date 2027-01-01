local K,L,M,B,R=" bytes)","/public","/public/","remote","string"
local D=require("computer")local z={}local J="remote_exec"local F="remote_res"local S=30;local G=8192;local N=32*1024;local O=2
local P=16*1024;local y=nil;local A=nil;local E=nil;local x=nil;local T=nil;local H=false;function z.setEnabled(a)
H=a and true or false end;function z.isEnabled()return H end;local I=nil;local C=nil
function z.init(a)
y=a.net;A=a.fs;E=a.trust;x=a.log;T=a.event
I=require("kernel.net.protocol")C=require("kernel.net.parts")if y then
y.on(J,function(b,c)z.handleExec(b,c)end)end;if x then
x.info(B,"Remote shell module initialized")end;return true end
function z.execute(a,b)if not y then return nil,"Network not available"end;if not I then return nil,
"Protocol not loaded"end;local h=E.getLevel(a)if h<
E.LEVEL.TRUSTED then return nil,"Peer is not TRUSTED"end;if y.verifyPeer then
local l,m=y.verifyPeer(a)
if not l then return nil,"Peer verification failed: "..tostring(m)end end;if not b or b==""then return
nil,"No command specified"end;if type(b)~=R then return nil,
"Command must be a string"end;if#b>G then return nil,
"Command too large (max "..G..K end
local d=C.newRequest()local c=false;local e=nil;local f=nil
local g={{type=F,id=C.once(y,a,F,"output",d,function(l)e=
type(l.output)==R and l.output or""f=type(l.exitCode)=="number"and
l.exitCode or 0;c=true end)}}local i=I.makePacket(J,{cmd=b,req=d},{to=a})
local j,k=y.send(a,i)
if not j then y.offAll(g)return nil,"Send failed: "..tostring(k)end;if x then
x.info(B,"Sent command to "..a:sub(1,8).."...: "..b:sub(1,40))end
y.waitFor(function()return c end,S)y.offAll(g)
if not c then return nil,"Timeout waiting for response"end;return e,f end;local Q
function z.handleExec(b,a)if not y or not I then return end;if not H then return end
local c=E.getLevel(a)
if c<E.LEVEL.TRUSTED then if x then
x.warn(B,"Remote exec denied from non-trusted peer: "..a:sub(1,8).."...")end;return end
y.whenVerified(a,function(d,e)if d and H then return Q(b,a)end;if not d and x then
x.warn(B,"Refusing remote exec from "..
a:sub(1,8)..": "..tostring(e))end end)end
Q=function(b,a)
local p=type(b.payload)=="table"and b.payload or{}local d=p.cmd;local function e(w,U)
return C.send(y,a,F,{output=w,exitCode=U},"output",p.req)end;if type(d)~=R or d==""then
e("Error: no command provided",1)return end
if#d>G then if x then
x.warn(B,"Oversized remote cmd from "..a:sub(1,8).."... ("..
#d..K)end
e("Error: command too large (max "..G..K,1)return end;local q=require("kernel.hal").freeMemory;if q(N)<N then if x then
x.warn(B,"Refusing remote exec: low memory")end
e("Error: host low on memory, retry later",1)return end;if x then
x.info(B,
"Executing remote command from "..a:sub(1,8).."...: "..d:sub(1,60))end;local c={}local h=0;local t=5120
local i="... (output truncated)"local j=false;local function k(U,w)local V={}
for W,X in pairs(U)do if not(w and w[W])then V[W]=X end end;return V end
local r={print=function(...)if j then return end
local C={}
for V=1,select("#",...)do C[#C+1]=tostring((select(V,...)))end;local w=table.concat(C,"\t")local U=t-h;if#w>U then
w,j=w:sub(1,math.max(0,U)),true end;h=h+#w+1;c[#c+1]=w end,tostring=tostring,tonumber=tonumber,type=type,pairs=pairs,ipairs=ipairs,select=select,pcall=pcall,xpcall=xpcall,error=error,assert=assert,unpack=
table.unpack or unpack,table=k(table),string=k(string,{dump=true}),math=k(math),os={clock=os.clock,time=os.time,date=os.date},computer={uptime=D.uptime,freeMemory=D.freeMemory,totalMemory=D.totalMemory}}
if A then
r.fs={exists=function(w)w=A.normalize(w)
if w==L or w:sub(1,8)==M then return A.exists(w)end;return false end,list=function(w)
w=A.normalize(w)if w==L or w:sub(1,8)==M then return A.list(w)end
return{}end,isDirectory=function(w)w=A.normalize(w)if w==L or
w:sub(1,8)==M then return A.isDirectory(w)end;return
false end,readFile=function(w)
w=A.normalize(w)
if w==L or w:sub(1,8)==M then return A.readFile(w)end;return nil,"Access denied: only /public/ is accessible remotely"end}end;local u=D.uptime()
local function v()
if D.uptime()-u>O then
error("ended: a remote command has "..O.." seconds",0)elseif q(P)<P then
error("ended: this machine is almost out of memory",0)end end
local g,l=require("kernel.instrument").load(d,"=remote",r,v,true)
if g and l~=true then g,l=nil,"it cannot be given a time limit here; make it smaller"end;local f=0;local function s(U,w)w=tostring(w)
if#w>1000 then w=w:sub(1,1000)..i end;return U..w end
if not g then
c[#c+1]=s("Load error: ",l)f=1 else local w,U=pcall(g)if j then c[#c+1]=i end;if not w then
c[#c+1]=s("Runtime error: ",U)f=1 end end;local m=table.concat(c,"\n")if x then
x.info(B,"Command finished (exit="..
f..", output="..#m..K)end;local n,o=e(m,f)
if
not n and o=="Packet too large"then n,o=e(m:sub(1,2000).."\n"..i,f)end;if not n and x then
x.warn(B,"Failed to send result: "..tostring(o))end end;z.TYPE_EXEC=J;z.TYPE_RES=F
do local a=rawget(_G,"_TOS")
if
a and a.net and not y then
local b=pcall(z.init,{net=a.net,fs=a.fs,trust=a.net.getTrust and a.net.getTrust()or nil,log=a.logObj,event=a.event})if
b and a.net.getServiceArm and a.net.getServiceArm("rshd")then z.setEnabled(true)end end end;return z