local I,J,z=" bytes)","string","transfer"local N=require("computer")local y={}
local A=6144;local K=30;local v=nil;local x=nil;local B=nil;local L=nil;local u=nil;local M=nil;local w=nil;local D=nil;local E=nil
local C=nil;local F=false;function y.setEnabled(a)F=a and true or false end;function y.isEnabled()return
F end
function y.init(a)v=a.net;x=a.fs;B=a.trust;L=a.crypto;u=a.log;M=a.event
D=a.securefs;E=a.users;w=require("kernel.net.protocol")
C=require("kernel.net.parts")if v then
v.on(w.TYPE.FILE_REQ,function(b,c)y.handleRequest(b,c)end)end;if u then
u.info(z,"File transfer module initialized")end;return true end
function y.request(a,b,c,d)if not v then return false,"Network not available"end;if not w then return false,
"Protocol not loaded"end;d=d or{}local h=d.session
local o=B.getLevel(a)
if o<B.LEVEL.TRUSTED then return false,"Peer is not TRUSTED"end
if v.verifyPeer then local t,O=v.verifyPeer(a)if not t then return false,
"Peer verification failed: "..tostring(O)end end;local e=x.normalize and x.normalize(c)or c
if
type(e)~=J or e==""or e=="/"then return false,"Invalid local path"end;local f=nil
if h and h.user then f=h.user elseif E and E.currentSession then
local t=E.currentSession()if t then f=t.user end end
if f and not f:match("^[%w_%-]+$")then f=nil end;local function j(O,t)return O:sub(1,#t)==t end;local i=false;if j(e,"/tmp/")then
i=true end;if j(e,"/public/")then i=true end;if f and
j(e,"/home/"..f.."/")then i=true end;if f=="root"and
(e=="/root"or j(e,"/root/"))then i=true end
if not i then return false,
"Refusing to write outside /tmp, /public, or /home/<you>: "..e end;local l=C.newRequest()
local p=x.normalize and x.normalize(b)or b;local k=false;local m=false;local g="Timeout waiting for response"
local n={{type=w.TYPE.FILE_RES,id=C.once(v,a,w.TYPE.FILE_RES,"data",l,function(t)
k=true
if type(t.data)~=J then g="Invalid response: data not a string"elseif
t.path and t.path~=b and t.path~=p then
g="Invalid response: path mismatch ("..tostring(t.path).." ~= "..
tostring(b)..")"elseif#t.data>A then
g="Response too large: "..#t.data.." bytes (max "..A..")"else local O,P;if D and h and D.writeFile then O,P=D.writeFile(c,t.data,h)else
O,P=x.writeFile(c,t.data)end
if O then m=true;if u then
u.info(z,"Received file: "..
b.." ("..tostring(t.size or#
t.data)..I)end else
g="Failed to write local file: "..tostring(P or c)end end end)},{type=w.TYPE.FILE_DENY,id=C.once(v,a,w.TYPE.FILE_DENY,"reason",l,function(t)
k=true;g=t.reason or"File request denied"end)}}
local q=w.makePacket(w.TYPE.FILE_REQ,{path=b,req=l},{to=a})local r,s=v.send(a,q)if not r then v.offAll(n)
return false,"Send failed: "..tostring(s)end;if u then
u.info(z,"Requested file: "..b..
" from "..a:sub(1,8).."...")end
v.waitFor(function()return k end,K)v.offAll(n)if not k then return false,g end;if m then return true end
return false,g end;local function G(a)
return"File too large: "..
a.." bytes, and at most "..
A.." can be copied this way. Mount the folder with netfs for more"end
local H
function y.handleRequest(b,a)if not v or not w then return end;if not F then return end
local d=type(b.payload)==
"table"and b.payload or{}local function c(f)
v.send(a,w.makePacket(w.TYPE.FILE_DENY,{reason=f,req=d.req},{to=a}))end;local e=B.getLevel(a)
if e<
B.LEVEL.TRUSTED then if u then
u.warn(z,"FILE_REQ denied from non-trusted peer: "..a:sub(1,8).."...")end
c("Insufficient trust level")return end
v.whenVerified(a,function(f,g)if f and F then return H(d,a,c)end;if not f and u then
u.warn(z,"Refusing FILE_REQ from "..
a:sub(1,8)..": "..tostring(g))end
c("Insufficient trust level")end)end
H=function(c,b,a)local g=c.path
if not g or g==""then a("No file path specified")return end;local d=x.normalize(g)if type(d)~=J or
(d:sub(1,8)~="/public/"and d~="/public")then
a("Access restricted to /public/")return end;if not x.exists(d)then if u then
u.info(z,
"FILE_REQ for missing file: "..d.." from "..b:sub(1,8))end
a("File not found: "..d)return end;local f=x.size and
x.size(d)or nil
if type(f)=="number"and f>A then if u then
u.info(z,
"FILE_REQ denied (too large): "..d.." ("..f..I)end;a(G(f))return end;local e=x.readFile(d)if not e then a("Cannot read file: "..d)
return end
if#e>A then if u then
u.info(z,"FILE_REQ denied post-read (too large): "..d.." ("..#e..I)end;a(G(#e))return end;if u then
u.info(z,"Sending file: "..d.." ("..
#e.." bytes) to "..b:sub(1,8).."...")end
local i,h=C.send(v,b,w.TYPE.FILE_RES,{path=d,data=e,size=#e},"data",c.req)
if not i then if u then
u.warn(z,"Failed to send file response: "..tostring(h))end
a(h=="Packet too large"and
"the file does not fit one packet, and your TOS takes only one: update it"or
"The file could not be sent: "..tostring(h))end end
do local a=rawget(_G,"_TOS")
if a and a.net and not v then
local b,c=pcall(require,"kernel.crypto")
local d=pcall(y.init,{net=a.net,fs=a.fs,trust=a.net.getTrust and a.net.getTrust()or nil,crypto=
b and c or nil,log=a.logObj,event=a.event,securefs=a.securefs,users=a.users})if
d and a.net.getServiceArm and a.net.getServiceArm("fileshare")then y.setEnabled(true)end end end;return y