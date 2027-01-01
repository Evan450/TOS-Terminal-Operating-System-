local O=require("computer")local D={}
local E={DEBUG=0,INFO=1,WARN=2,ERROR=3,FATAL=4}local V={[0]="DBG",[1]="INF",[2]="WRN",[3]="ERR",[4]="FTL"}
local _={[0]=0x666666,[1]=0xAAAAAA,[2]=0xFFFF00,[3]=0xFF6600,[4]=0xFF0000}local H=64;local I={}local G=0;local P=E.INFO;local K=0;local Q=nil;local W=false;local U=E.INFO;local L=nil
function D.init(a)
a=a or{}Q=a.earlyPrint;L=a.bootProgress;W=a.verbose or false;if
type(a.earlyMinLevel)=="number"then U=a.earlyMinLevel end;if W or
U<=E.DEBUG then P=E.DEBUG else P=E.INFO end;if
O.totalMemory()<131072 then H=16 elseif O.totalMemory()<262144 then H=32 end end;function D.setLevel(a)
if type(a)=="string"then a=E[a:upper()]or E.INFO end;P=a end;local R={}
function D.setSourceLevel(b,a)
local d,c=pcall(require,"kernel.users")
if d and c and c.currentSession then local e=c.currentSession()if
e and not e.isKernel and
(e.tier or 0)< (c.TIER and c.TIER.ADMIN or 2)then
return false,"admin required to change source-level filtering"end end;if a==nil then R[b]=nil;return true end;if type(a)=="string"then
local e=E[a:upper()]
if not e then return false,
"Unknown level '"..a.."': use debug, info, warn or error"end;a=e end
if
math.tointeger(a)==nil or a<E.DEBUG or a>E.FATAL then return
false,
"Unknown level '"..tostring(a).."': use debug, info, warn or error"end;R[b]=a;return true end
local X={auth=true,users=true,repl=true,crypto=true,trust=true,securefs=true}
local function aa(a,b)if not a then return false end;local c=a.tier or 0;local d=3;local e=2;local f=1
if c>=d then return true end;if c>=e then return true end;if c<f then return false end;if X[b]then return false end;return
true end;function D.adminOnly(a)return X[a]==true end;local M,S,T={},0,false
function D.tap(a)
if type(a)~=
"function"then return nil,"a tap must be a function"end;if T then return nil,"not from inside a tap"end;S=S+1;M[S]=a;return S end
function D.untap(a)if a==nil or M[a]==nil then return false end;M[a]=nil;return true end
local function Y(a)a=tostring(a)return
(a:gsub("[%c]",function(b)local c=string.byte(b)if c==9 then return b end;return
string.format("\\x%02x",c)end))end
local function N(a,b,c)local f=R[b]or P;if a<f then return end
local d={time=O.uptime(),level=a,source=Y(b or"kernel"),msg=Y(c)}G=G+1;local e=((G-1)%H)+1;if I[e]then K=K+1 end;I[e]=d;if
Q and not L and a>=U then local g=string.format("[%s] ",V[a]or"???")
Q(g..d.msg,_[a])end;if L and a>=E.INFO then
pcall(L,d.msg,a)end
if not T and next(M)~=nil then T=true;for h,g in pairs(M)do
pcall(g,{time=d.time,level=a,source=d.source,msg=d.msg})end;T=false end end;function D.debug(a,b)N(E.DEBUG,a,b)end
function D.info(a,b)N(E.INFO,a,b)end;function D.warn(a,b)N(E.WARN,a,b)end
function D.error(a,b)N(E.ERROR,a,b)end;function D.fatal(a,b)N(E.FATAL,a,b)end
function D.recent(a,b)
a=math.min(a or 20,H,G)local c={}if K>0 then
c[#c+1]={time=O.uptime(),level=E.WARN,source="log",msg="["..K.." entries lost since last read]"}K=0 end;local d=G-a+1;if d<1 then
d=1 end;for e=d,G do local f=((e-1)%H)+1
if I[f]then if
b and not aa(b,I[f].source)then else c[#c+1]=I[f]end end end;return c end
function D.getSourceLevels()local a={}for b,c in pairs(R)do a[b]=c end;return a end
function D.format(a)return
string.format("[%7.1f][%s][%s] %s",a.time,V[a.level]or"???",a.source,a.msg)end;function D.detachEarlyPrint()Q=nil;L=nil end;local C=nil;local F=nil;local Z=16384;local J=0
function D.attachFile(b,c,a)
C=b;F=c;if a and tonumber(a.rotateBytes)then
Z=tonumber(a.rotateBytes)end;J=0 end;function D.detachFile()C=nil;F=nil;J=0 end
local function ab()if not C or not F then return end
if not
C.exists or not C.size or not C.rename then return end;if not C.exists(F)then return end;local b=C.size(F)or 0
if b<Z then return end;local a=F..".1"
if C.exists(a)and C.remove then pcall(C.remove,a)end;pcall(C.rename,F,a)end
function D.flush()
if not C or not F then return false,"no log file attached"end;if G<=J then return true,"nothing to flush"end;ab()local c=J+1
local d=G-H+1;if c<d then c=d end;local a={}for e=c,G do local f=((e-1)%H)+1;if I[f]then
a[#a+1]=D.format(I[f])end end;if#a==0 then J=G;return true,
"no entries in window"end;a[#a+1]=""
local b=table.concat(a,"\n")
if C.appendFile then local e,f=C.appendFile(F,b)if not e then return false,f end elseif C.open then
local e,g=C.open(F,"a")
if not e then return false,g or"open(append) failed"end;local f
if C.write then f=C.write(e,b)elseif e.write then f=e:write(b)end;if C.close then C.close(e)elseif e.close then e:close()end;if f==false then return false,
"append write failed"end elseif C.writeFile then local e=""
if C.exists==nil or
C.exists(F)then local h,i=nil,nil;if C.readFile then h,i=C.readFile(F)end;if
h==nil and C.exists then
return false,"cannot read the log to append to it: "..tostring(i)end;e=h or""end;local f,g=C.writeFile(F,e..b)if not f then return false,g end else return false,
"fs supports neither appendFile, open, nor writeFile"end;J=G;return true end;local ac=D.fatal
function D.fatal(a,b)ac(a,b)if C and F then pcall(D.flush)end end;D.LEVELS=E;return D