local ah,S="number","string"local L={}L.VERSION="1.0.1"local P="aid"
local ab="/etc/ai-uplink.cfg"
local ai={master=nil,endpoint=nil,token=nil,poll_interval=2,turn_timeout=110,http_timeout=10,max_response=16384,max_reply=2000}local M,Q,N,aj,O,_,U,aa,V
local function W(...)for a=1,select("#",...)do
local c,b=pcall(require,(select(a,...)))if c and b then return b end end end;local K={}local X=false;local ac,ad=nil,nil;local R=nil;local Z=nil;local ae=0;local function ak(b)return
tostring(b):sub(1,8)end
local function an(a)
return
'"'..

a:gsub('[%c"\\]',function(b)
if b=='"'then return'\\"'elseif b=="\\"then
return"\\\\"elseif b=="\n"then return"\\n"elseif b=="\r"then return"\\r"elseif b=="\t"then return"\\t"end;return string.format("\\u%04x",b:byte())end)..'"'end
local function ar(a)local b=0
for c in pairs(a)do if
type(c)~=ah or c<1 or c~=math.floor(c)then return false end;b=b+1 end;return b==#a end
local function af(a,b)b=b or 0;if b>12 then error("too deep for JSON",0)end
local c=type(a)
if a==nil then return"null"elseif c=="boolean"then return a and"true"or"false"elseif c==ah then
if a~=a or
a==math.huge or a==-math.huge then return"null"end;if a==math.floor(a)and math.abs(a)<2^53 then return
string.format("%d",a)end;return
string.format("%.14g",a)elseif c==S then return an(a)elseif c=="table"then local d={}if next(a)~=nil and ar(a)then for f=1,#a do d[f]=af(a[f],
b+1)end;return
"["..table.concat(d,",").."]"end
local e={}for f in pairs(a)do
if type(f)==S or type(f)==ah then e[#e+1]=f end end
table.sort(e,function(f,g)
return tostring(f)<tostring(g)end)for g,f in ipairs(e)do
d[#d+1]=an(tostring(f))..":"..af(a[f],b+1)end;return
"{"..table.concat(d,",").."}"end;return"null"end;L.json=af
local function T(a,b)a=tostring(a or"")if#a>b then a=a:sub(1,b)end;return a end
local function ao(a)local b=type(a)if b==ah then
return
a==a and a<math.huge and a>-math.huge and a or nil end;if b=="boolean"then return a end;if b==S then return
T(a,64)end end
local function ap(a)
if type(a)~="table"or type(a.verb)~=S then return nil end
local b={verb=T(a.verb,32),rationale=
type(a.rationale)==S and T(a.rationale,300)or nil}
if type(a.args)=="table"then b.args={}local c=0
for d,e in pairs(a.args)do c=c+1;if c>16 then break end
if
type(d)==S and#d<=32 then
if type(e)=="table"then local g,f={},0
for h,i in pairs(e)do f=f+1
if f>16 then break end;if type(h)==S and#h<=32 then g[h]=ao(i)end end;b.args[d]=g else b.args[d]=ao(e)end end end end;return b end;L._shapeIntent=ap
local function ag(a)
local b,c,d=pcall(M.send,K.master,Q.makePacket(Q.TYPE.AI_RES,a,{to=K.master}))if not b or c==false then
O.warn(P,"could not answer the Master: "..tostring(b and d or c))end end
local function Y(a,b,c)ag(a)Z={at=_.uptime(),ok=b,err=c,turn_id=a.turn_id}R=nil end
local function al(b,a)if not(N and N.get)then
return nil,"no_internet: this TOS has no kernel.internet"end;if
N.available and not N.available()then return nil,"no_internet_card"end
local c={["Accept"]="text/plain"}if a then c["Content-Type"]="application/json"end
if K.token then c["Authorization"]=
"Bearer "..tostring(K.token)end
local d,f=N.get(K.endpoint..b,{body=a,headers=c,method=a and"POST"or"GET",timeout=K.http_timeout,maxBytes=K.max_response})if not d then return nil,"proxy: "..tostring(f)end
local g,e=pcall(aj.decode,d)
if not g or type(e)~="table"then return nil,"proxy_answer_unreadable"end;return e end
local function am()local a=R;if not a then return end;local c=_.uptime()
if c-a.started>K.turn_timeout then return
Y({op="error",turn_id=a.turn_id,nonce=a.nonce,err=
"proxy_timeout: no answer from the model in "..K.turn_timeout.."s"},false,"proxy_timeout")end;if c< (a.next_at or 0)then return end
a.next_at=c+K.poll_interval
if a.phase=="post"then local h,i=pcall(af,a.turn)
if not h then return
Y({op="error",turn_id=a.turn_id,nonce=a.nonce,err="encode_failed"},false,"encode_failed")end;local e,g=al("/turn",i)
if not e then return
Y({op="error",turn_id=a.turn_id,nonce=a.nonce,err=g},false,g)end
if
type(e.job)~=S or not e.job:match("^[%w%-]+$")or#e.job>64 then
local j=e.err and
("proxy refused the turn: "..T(e.err,120))or"proxy_answer_unreadable"
return Y({op="error",turn_id=a.turn_id,nonce=a.nonce,err=j},false,j)end;a.proxy_job,a.phase=e.job,"poll"return end;local b,d=al("/turn/"..a.proxy_job,nil)if not b then a.misses=
(a.misses or 0)+1
if a.misses>=3 then return
Y({op="error",turn_id=a.turn_id,nonce=a.nonce,err=d},false,d)end;return end
a.misses=0;if b.state=="pending"then return end
if b.state=="done"then ae=ae+1
return
Y({op="reply",turn_id=a.turn_id,nonce=a.nonce,reply=T(b.reply,K.max_reply),intent=ap(b.intent),history_reset=
b.history_reset==true or nil},true)end
local f="model_error: "..T(b.err or b.state or"?",160)
Y({op="error",turn_id=a.turn_id,nonce=a.nonce,err=f},false,f)end;L._step=am;local aq
function L.handle(b,a)if not X then return end;if a~=K.master then
O.warn(P,"AI_REQ from "..ak(a)..
", which is not the configured Master; dropped")return end;local c=
type(b)=="table"and b.payload or nil;if

type(c)~="table"or type(c.nonce)~=S or#c.nonce>32 then return end
local function d(e)
if not X or a~=K.master then return end;if e then return aq(c)end
O.warn(P,"AI_REQ from "..ak(a).." failed verifyPeer; dropped")end;if M.whenVerified then return M.whenVerified(a,d)end;if M.verifyPeer then
local e,f=pcall(M.verifyPeer,a)return d(e and f)end;d(true)end
aq=function(a)
if a.op=="ping"then local b,c
if K.endpoint then b,c=al("/health",nil)else c="no_endpoint"end
ag({op="pong",nonce=a.nonce,proxy_ok=b~=nil and b.ok==true,backend=b and T(b.backend,40)or nil,model=b and
T(b.model,60)or nil,err=c})return end
if a.op~="turn"or type(a.turn_id)~=ah then return end;if not K.endpoint then
ag({op="error",turn_id=a.turn_id,nonce=a.nonce,err="no_endpoint: set endpoint in "..ab})return end;if R then
ag({op="error",turn_id=a.turn_id,nonce=a.nonce,err=
"busy: the uplink is still on turn "..R.turn_id})return end
R={turn_id=a.turn_id,nonce=a.nonce,phase="post",started=_.uptime(),turn={turn_id=a.turn_id,epoch=a.epoch,text=a.text,digest=a.digest,results=a.results,templates=a.templates}}am()end
function L.status()
return
{running=X,version=L.VERSION,master=K.master,endpoint=K.endpoint,busy=R~=nil,turns=ae,internet=N and N.available and N.available()or false,last=

Z and{ago=math.floor(_.uptime()-Z.at),ok=Z.ok,err=Z.err}or nil}end
function L.endpointHandler(a,b)
if
(a and tonumber(a.tier)or 0)<2 then return false,"permission denied (need ADMIN)"end;if b=="status"then return true,L.status()end;return false,
"unknown call: "..tostring(b)end
local as="^%x%x%x%x%x%x%x%x%-%x%x%x%x%-%x%x%x%x%-%x%x%x%x%-%x%x%x%x%x%x%x%x%x%x%x%x$"
function L.loadConfig(a)local b={}for c,d in pairs(ai)do b[c]=d end;a=a or ab
if aa and aa.exists and
aa.exists(a)then
local c=aj.decode(aa.readFile(a)or"")
if type(c)=="table"then
for d,e in pairs(c)do if

(ai[d]~=nil and type(e)==type(ai[d]))or(
(d=="master"or d=="endpoint"or d=="token")and type(e)==S)then b[d]=e end end else
O.warn(P,a.." did not decode; using defaults")end end;if b.master and not b.master:match(as)then
O.warn(P,"master must be a FULL modem address; ignoring it")b.master=nil end
if
b.endpoint then local c=b.endpoint:gsub("/+$","")if not
c:match("^https?://[%w%.%-]+:?%d*[%w%./%-]*$")then
O.warn(P,"endpoint is not an http(s) URL; ignoring it")c=nil end
b.endpoint=c end;K=b;return b end
function L.start(a)a=a or{}if X then return true end
_=a.computer or require("computer")
O=a.log or W("kernel.log")or
{info=function()end,warn=function()end,error=function()end}aa=a.fs or W("kernel.fs","filesystem")aj=a.serialize or
require("kernel.serialize")
M=a.net or W("kernel.net")N=a.internet or W("kernel.internet")U=a.event or
W("kernel.event","event")
V=a.ipc or W("kernel.ipc")if not M then return false,"no_network"end
Q=a.protocol or
(M.getProtocol and M.getProtocol())or W("kernel.net.protocol")if not
(Q and Q.TYPE and Q.TYPE.AI_REQ and Q.TYPE.AI_RES)then
return false,"this TOS has no AI_REQ packet type; update TOS first"end
L.loadConfig(a.config_path)ac=M.on(Q.TYPE.AI_REQ,L.handle)
if U and U.interval then ad=U.interval(1,function()
pcall(am)end,"aid.poll")end
if V and V.register then V.register("aid",L.endpointHandler,"aid")end;X=true;if not K.master then
O.warn(P,"no master configured: set master in "..ab)end;if not K.endpoint then
O.warn(P,
"no endpoint configured: set endpoint in "..ab)end;if not
(N and N.available and N.available())then
O.warn(P,"no internet card: no turn can reach the model")end
O.info(P,"up: master ".. (K.master and
ak(K.master)or"none")..", proxy "..
tostring(K.endpoint or"none"))return true end
function L.stop()if ac~=nil and M and M.off and Q then
pcall(M.off,Q.TYPE.AI_REQ,ac)end;if ad and U and U.cancelTimer then
pcall(U.cancelTimer,ad)end;if V and V.unregister then
pcall(V.unregister,"aid","aid")end;ac,ad,X,R=nil,nil,false,nil;return true end;function L.isRunning()return X end
L._internal={job=function()return R end,reset=function()R,Z,ae=nil,nil,0 end}return L