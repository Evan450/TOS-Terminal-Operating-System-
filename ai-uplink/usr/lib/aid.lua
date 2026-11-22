local ag,R="number","string"local K={}K.VERSION="1.0.0"local O="aid"
local aa="/etc/ai-uplink.cfg"
local ah={master=nil,endpoint=nil,token=nil,poll_interval=2,turn_timeout=110,http_timeout=10,max_response=16384,max_reply=2000}local M,P,L,ai,N,Z,T,_,U
local function V(...)for a=1,select("#",...)do
local c,b=pcall(require,(select(a,...)))if c and b then return b end end end;local J={}local X=false;local ab,ac=nil,nil;local Q=nil;local Y=nil;local ad=0;local function aj(b)return
tostring(b):sub(1,8)end
local function am(a)
return
'"'..

a:gsub('[%c"\\]',function(b)
if b=='"'then return'\\"'elseif b=="\\"then
return"\\\\"elseif b=="\n"then return"\\n"elseif b=="\r"then return"\\r"elseif b=="\t"then return"\\t"end;return string.format("\\u%04x",b:byte())end)..'"'end
local function ap(a)local b=0
for c in pairs(a)do if
type(c)~=ag or c<1 or c~=math.floor(c)then return false end;b=b+1 end;return b==#a end
local function ae(a,b)b=b or 0;if b>12 then error("too deep for JSON",0)end
local c=type(a)
if a==nil then return"null"elseif c=="boolean"then return a and"true"or"false"elseif c==ag then
if a~=a or
a==math.huge or a==-math.huge then return"null"end;if a==math.floor(a)and math.abs(a)<2^53 then return
string.format("%d",a)end;return
string.format("%.14g",a)elseif c==R then return am(a)elseif c=="table"then local d={}if next(a)~=nil and ap(a)then for f=1,#a do d[f]=ae(a[f],
b+1)end;return
"["..table.concat(d,",").."]"end
local e={}for f in pairs(a)do
if type(f)==R or type(f)==ag then e[#e+1]=f end end
table.sort(e,function(f,g)
return tostring(f)<tostring(g)end)for g,f in ipairs(e)do
d[#d+1]=am(tostring(f))..":"..ae(a[f],b+1)end;return
"{"..table.concat(d,",").."}"end;return"null"end;K.json=ae
local function S(a,b)a=tostring(a or"")if#a>b then a=a:sub(1,b)end;return a end;local function an(a)local b=type(a)if b==ag or b=="boolean"then return a end;if b==R then
return S(a,64)end end
local function ao(a)
if
type(a)~="table"or type(a.verb)~=R then return nil end
local b={verb=S(a.verb,32),rationale=
type(a.rationale)==R and S(a.rationale,300)or nil}
if type(a.args)=="table"then b.args={}local c=0
for d,e in pairs(a.args)do c=c+1;if c>16 then break end
if
type(d)==R and#d<=32 then
if type(e)=="table"then local g,f={},0
for h,i in pairs(e)do f=f+1
if f>16 then break end;if type(h)==R and#h<=32 then g[h]=an(i)end end;b.args[d]=g else b.args[d]=an(e)end end end end;return b end;K._shapeIntent=ao
local function af(a)
local b,c,d=pcall(M.send,J.master,P.makePacket(P.TYPE.AI_RES,a,{to=J.master}))if not b or c==false then
N.warn(O,"could not answer the Master: "..tostring(b and d or c))end end
local function W(a,b,c)af(a)Y={at=Z.uptime(),ok=b,err=c,turn_id=a.turn_id}Q=nil end
local function ak(b,a)if not(L and L.get)then
return nil,"no_internet: this TOS has no kernel.internet"end;if
L.available and not L.available()then return nil,"no_internet_card"end
local c={["Accept"]="text/plain"}if a then c["Content-Type"]="application/json"end
if J.token then c["Authorization"]=
"Bearer "..tostring(J.token)end
local d,f=L.get(J.endpoint..b,{body=a,headers=c,method=a and"POST"or"GET",timeout=J.http_timeout,maxBytes=J.max_response})if not d then return nil,"proxy: "..tostring(f)end
local g,e=pcall(ai.decode,d)
if not g or type(e)~="table"then return nil,"proxy_answer_unreadable"end;return e end
local function al()local a=Q;if not a then return end;local c=Z.uptime()
if c-a.started>J.turn_timeout then return
W({op="error",turn_id=a.turn_id,nonce=a.nonce,err=
"proxy_timeout: no answer from the model in "..J.turn_timeout.."s"},false,"proxy_timeout")end;if c< (a.next_at or 0)then return end
a.next_at=c+J.poll_interval
if a.phase=="post"then local h,i=pcall(ae,a.turn)
if not h then return
W({op="error",turn_id=a.turn_id,nonce=a.nonce,err="encode_failed"},false,"encode_failed")end;local e,g=ak("/turn",i)
if not e then return
W({op="error",turn_id=a.turn_id,nonce=a.nonce,err=g},false,g)end
if
type(e.job)~=R or not e.job:match("^[%w%-]+$")or#e.job>64 then
local j=e.err and
("proxy refused the turn: "..S(e.err,120))or"proxy_answer_unreadable"
return W({op="error",turn_id=a.turn_id,nonce=a.nonce,err=j},false,j)end;a.proxy_job,a.phase=e.job,"poll"return end;local b,d=ak("/turn/"..a.proxy_job,nil)if not b then a.misses=
(a.misses or 0)+1
if a.misses>=3 then return
W({op="error",turn_id=a.turn_id,nonce=a.nonce,err=d},false,d)end;return end
a.misses=0;if b.state=="pending"then return end
if b.state=="done"then ad=ad+1
return
W({op="reply",turn_id=a.turn_id,nonce=a.nonce,reply=S(b.reply,J.max_reply),intent=ao(b.intent),history_reset=
b.history_reset==true or nil},true)end
local f="model_error: "..S(b.err or b.state or"?",160)
W({op="error",turn_id=a.turn_id,nonce=a.nonce,err=f},false,f)end;K._step=al
function K.handle(b,a)if not X then return end;if a~=J.master then
N.warn(O,"AI_REQ from "..aj(a)..
", which is not the configured Master; dropped")return end;local c=
type(b)=="table"and b.payload or nil;if

type(c)~="table"or type(c.nonce)~=R or#c.nonce>32 then return end
if M.verifyPeer then
local d,e=pcall(M.verifyPeer,a)if not(d and e)then
N.warn(O,"AI_REQ from "..aj(a).." failed verifyPeer; dropped")return end end
if c.op=="ping"then local d,e
if J.endpoint then d,e=ak("/health",nil)else e="no_endpoint"end
af({op="pong",nonce=c.nonce,proxy_ok=d~=nil and d.ok==true,backend=d and S(d.backend,40)or nil,model=d and
S(d.model,60)or nil,err=e})return end
if c.op~="turn"or type(c.turn_id)~=ag then return end;if not J.endpoint then
af({op="error",turn_id=c.turn_id,nonce=c.nonce,err="no_endpoint: set endpoint in "..aa})return end;if Q then
af({op="error",turn_id=c.turn_id,nonce=c.nonce,err=
"busy: the uplink is still on turn "..Q.turn_id})return end
Q={turn_id=c.turn_id,nonce=c.nonce,phase="post",started=Z.uptime(),turn={turn_id=c.turn_id,epoch=c.epoch,text=c.text,digest=c.digest,results=c.results,templates=c.templates}}al()end
function K.status()
return
{running=X,version=K.VERSION,master=J.master,endpoint=J.endpoint,busy=Q~=nil,turns=ad,internet=L and L.available and L.available()or false,last=

Y and{ago=math.floor(Z.uptime()-Y.at),ok=Y.ok,err=Y.err}or nil}end
function K.endpointHandler(a,b)
if
(a and tonumber(a.tier)or 0)<2 then return false,"permission denied (need ADMIN)"end;if b=="status"then return true,K.status()end;return false,
"unknown call: "..tostring(b)end
local aq="^%x%x%x%x%x%x%x%x%-%x%x%x%x%-%x%x%x%x%-%x%x%x%x%-%x%x%x%x%x%x%x%x%x%x%x%x$"
function K.loadConfig(a)local b={}for c,d in pairs(ah)do b[c]=d end;a=a or aa
if _ and _.exists and
_.exists(a)then local c=ai.decode(_.readFile(a)or"")
if
type(c)=="table"then
for d,e in pairs(c)do if

(ah[d]~=nil and type(e)==type(ah[d]))or(
(d=="master"or d=="endpoint"or d=="token")and type(e)==R)then b[d]=e end end else
N.warn(O,a.." did not decode; using defaults")end end;if b.master and not b.master:match(aq)then
N.warn(O,"master must be a FULL modem address; ignoring it")b.master=nil end
if
b.endpoint then local c=b.endpoint:gsub("/+$","")if not
c:match("^https?://[%w%.%-]+:?%d*[%w%./%-]*$")then
N.warn(O,"endpoint is not an http(s) URL; ignoring it")c=nil end
b.endpoint=c end;J=b;return b end
function K.start(a)a=a or{}if X then return true end
Z=a.computer or require("computer")
N=a.log or V("kernel.log")or
{info=function()end,warn=function()end,error=function()end}_=a.fs or V("kernel.fs","filesystem")ai=a.serialize or
require("kernel.serialize")
M=a.net or V("kernel.net")L=a.internet or V("kernel.internet")T=a.event or
V("kernel.event","event")
U=a.ipc or V("kernel.ipc")if not M then return false,"no_network"end
P=a.protocol or
(M.getProtocol and M.getProtocol())or V("kernel.net.protocol")if not
(P and P.TYPE and P.TYPE.AI_REQ and P.TYPE.AI_RES)then
return false,"this TOS has no AI_REQ packet type; update TOS first"end
K.loadConfig(a.config_path)ab=M.on(P.TYPE.AI_REQ,K.handle)
if T and T.interval then ac=T.interval(1,function()
pcall(al)end,"aid.poll")end
if U and U.register then U.register("aid",K.endpointHandler,"aid")end;X=true;if not J.master then
N.warn(O,"no master configured: set master in "..aa)end;if not J.endpoint then
N.warn(O,
"no endpoint configured: set endpoint in "..aa)end;if not
(L and L.available and L.available())then
N.warn(O,"no internet card: no turn can reach the model")end
N.info(O,"up: master ".. (J.master and
aj(J.master)or"none")..", proxy "..
tostring(J.endpoint or"none"))return true end
function K.stop()if ab~=nil and M and M.off and P then
pcall(M.off,P.TYPE.AI_REQ,ab)end;if ac and T and T.cancelTimer then
pcall(T.cancelTimer,ac)end;if U and U.unregister then
pcall(U.unregister,"aid","aid")end;ab,ac,X,Q=nil,nil,false,nil;return true end;function K.isRunning()return X end
K._internal={job=function()return Q end,reset=function()Q,Y,ad=nil,nil,0 end}return K