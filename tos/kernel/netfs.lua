local ad,V,ae,S="Packet too large","invalid_export: ","invalid_path","string"local J={}
local Q=4096;local af=10;local ag=30;local Z=16;local _=120;local ah=256;local aa=256;local ab=256;local ai=3;local L,K,O,M,N,T
function J.init(a)a=a or{}
L=a.net;K=a.fs;O=a.trust;M=a.log
T=a.computer or require("computer")N=a.protocol or
(L and L.getProtocol and L.getProtocol())if not N then
local b,c=pcall(require,"kernel.net.protocol")if b then N=c end end;if L and N then
L.on(N.TYPE.NETFS_REQ,function(b,c)
J.handleRequest(b,c)end)end;if M and M.info then
M.info("netfs","netfs module initialized")end;return true end;local R=false;function J.setEnabled(a)R=a and true or false end;function J.isEnabled()return
R end;J.EXPORTS_PATH="/etc/netfs-exports.cfg"local U={}
function J._validateExports(a)
if
type(a)~="table"then return nil,"invalid_config: not a table"end;local b,c={},{}
for e,d in ipairs(a)do local h="entry "..e;if type(d)~="table"then return nil,
V..h.." not a table"end;if type(d.name)~=S or not
d.name:match("^[%w_%-]+$")then return nil,
V..h.." needs a [%w_-] name"end
if
c[d.name]then return nil,"invalid_export: duplicate name "..d.name end;if type(d.path)~=S or d.path==""then return nil,
V..d.name.." needs a path"end
local g=d.mode or"ro"if g~="ro"and g~="rw"then
return nil,V..d.name.." mode must be ro or rw"end;if d.allow~=nil and
type(d.allow)~="table"then
return nil,V..d.name.." allow must be a list"end
local f=K and K.normalize and
K.normalize(d.path)or d.path;if type(f)~=S or f==""then return nil,
V..d.name.." path does not normalize"end
f=f:gsub("/+$","")if f==""then f="/"end;if f=="/"then
return nil,V..d.name.." refuses to export /"end;c[d.name]=true
b[#b+1]={name=d.name,path=f,mode=g,allow=d.allow or{}}end;return b end;function J.setExports(a)U=a or{}end;function J.getExports()return U end
function J.loadExports(a,b)
a=a or K;U={}
local f=L and L.getServiceArm and L.getServiceArm("netfsd")if f then R=true end
if not
(a and a.exists and a.exists(J.EXPORTS_PATH))then return true,"no_exports"end;local c,g=a.readFile(J.EXPORTS_PATH)
if c==""then return true,"no_exports"end;local d,e=nil,"read_failed: "..tostring(g)
if c then local i=b or
require("kernel.serialize")
local j,h=pcall(i.decode,c,{maxBytes=8192})if j and type(h)=="table"then d,e=J._validateExports(h)else
e="decode_failed: netfs-exports.cfg"end end;if not d then if f then R=false end;return false,e end;U=d;return true end
function J.arm(a)local b,c=true,nil;if a then b,c=J.loadExports(K)
if not b and M and M.warn then M.warn("netfs",
"not serving: "..tostring(c))end end;R=
(a and b)and true or false;if not R then U={}end;return b,c end;function J._findExport(a)for c,b in ipairs(U)do if b.name==a then return b end end
return nil end
function J._accessOk(a,b,c)if not a then
return false,"no_such_export"end
if c and a.mode~="rw"then return false,"read_only_export"end;local d=false
for f,e in ipairs(a.allow)do if e==b then d=true;break end
if e=="*paired*"then if
O and O.getLevel and
O.LEVEL and O.getLevel(b)>=O.LEVEL.TRUSTED then d=true;break end end end;if not d then return false,"not_allowed"end;return true end
function J._confine(b,a)if type(a)~=S or#a>ah then return nil,ae end
if a==""then a="/"end;if a:sub(1,1)~="/"then a="/"..a end
local c=K and K.normalize and
K.normalize(b.path..a)or nil;if type(c)~=S or c==""then return nil,ae end
if c~=b.path and c:sub(1,#b.path+
1)~=b.path.."/"then return nil,ae end;return c end;local P={}local W=math.random(1,0x3FFFFFFF)
local function aj(a)
for c,b in pairs(P)do
for e,d in pairs(b)do if a-
(d.last or 0)>_ then
pcall(function()if d.h and d.h.close then d.h:close()end end)b[e]=nil end end;if next(b)==nil then P[c]=nil end end end
local function ak(a)local b=0;for c in pairs(P[a]or{})do b=b+1 end;return b end
local function X(a,b,...)local e,c,d=pcall(a[b],a,...)
if not e then return nil,tostring(c)end;if not c and d~=nil then return nil,tostring(d)end;return c end
local function al(b,a)local f,g=K.list(b)if type(f)~="table"or g then
return{err="cannot list it: "..
tostring(g or"no answer from the disk")}end;local e={}
for j,k in ipairs(f)do e[j]=k end;table.sort(e)local c,d=1,{}
if a then while e[c]and e[c]<=a do c=c+1 end end;while e[c]and#d<aa do d[#d+1]=e[c]c=c+1 end
local h={entries=d,truncated=e[c]~=nil,paged=a~=nil or nil}return h,
function()if not a or#d<2 then return false end
for i=#d,#d//2+1,-1 do d[i]=nil end;h.truncated=true;return true end end
local function am(c,b,a,d)
if c=="read"then local i=tonumber(b.n)or Q;if i>Q then i=Q end;local h,j=a.back,nil
a.back=nil;if not h then h,j=X(a.h,"read",i)end;if j then
return{err="read failed: "..j}end;if h==nil then return{eof=true}end
local g={data=h,eof=false}return g,
function()local k=#g.data//2;if k<ab then return false end;a.back=g.data:sub(k+1)..
(a.back or"")g.data=g.data:sub(1,k)return true end end
if c=="write"then
if a.export.mode~="rw"then return{err="read_only_export"}end;local g=b.data
if type(g)~=S then return{err="invalid_data"}end;if#g>Q then return{err="chunk_too_large"}end
local h,i=X(a.h,"write",g)
if not h then return{ok=false,err=i or"write refused"}end;return{ok=true,written=#g}end
if c=="seek"then
local h,g=b.whence or"set",tonumber(b.offset)or 0;if h=="cur"and a.back then g=g-#a.back end;a.back=nil
local i,j=X(a.h,"seek",h,g)if not i then
return{err="seek failed: ".. (j or"refused")}end;return{pos=i}end;local f,e=X(a.h,"close")if f==false or e then return
{err="close failed: ".. (e or"refused")}end;P[d][b.handle_id]=
nil;return{ok=true}end;local an={read=true,write=true,seek=true,close=true}
function J._dispatch(c,a,b)a=a or{}local f=T and
T.uptime()or 0;aj(f)
if c=="space"then
local i=J._findExport(a.share)local j,k=J._accessOk(i,b,false)if not j then return{err=k}end;return
{total=K.spaceTotal and
K.spaceTotal(i.path)or 0,used=
K.spaceUsed and K.spaceUsed(i.path)or 0,read_only=i.mode~="rw"}end
if c=="stat"then local j=J._findExport(a.share)
local k,l=J._accessOk(j,b,false)if not k then return{err=l}end;local i,m=J._confine(j,a.path)if not i then
return{err=m}end
if not K.exists(i)then return{exists=false}end;return
{exists=true,is_dir=K.isDirectory(i)and true or false,size=K.size and K.size(i)or 0,mtime=
K.lastModified and K.lastModified(i)or 0}end
if c=="list"then local i=J._findExport(a.share)
local k,l=J._accessOk(i,b,false)if not k then return{err=l}end;local j,m=J._confine(i,a.path)if not j then
return{err=m}end;return
al(j,type(a.after)==S and a.after or nil)end
if c=="mkdir"then local i=J._findExport(a.share)
local k,l=J._accessOk(i,b,true)if not k then return{err=l}end;local j,m=J._confine(i,a.path)if not j then
return{err=m}end;return
{ok=K.makeDirectory(j)and true or false}end
if c=="remove"then local i=J._findExport(a.share)
local k,l=J._accessOk(i,b,true)if not k then return{err=l}end;local j,m=J._confine(i,a.path)if not j then
return{err=m}end
return{ok=K.remove(j)and true or false}end
if c=="rename"then local i=J._findExport(a.share)
local l,m=J._accessOk(i,b,true)if not l then return{err=m}end;local j,n=J._confine(i,a.path)if not j then
return{err=n}end;local k,o=J._confine(i,a.to)if not k then return{err=o}end;return{ok=
K.rename(j,k)and true or false}end
if c=="open"then local i=a.mode or"r"local o={r=true,rb=true}
local k={w=true,wb=true,a=true,ab=true}if type(i)~=S or not(o[i]or k[i])then
return{err="bad_mode"}end;local p=k[i]==true
local j=J._findExport(a.share)local q,r=J._accessOk(j,b,p)if not q then return{err=r}end
local l,s=J._confine(j,a.path)if not l then return{err=s}end
if ak(b)>=Z then return{err="too_many_handles"}end;local m,t=K.open(l,i)if not m then
return{err="open_failed: "..tostring(t)}end;local n=W;W=W+1;P[b]=P[b]or{}
P[b][n]={h=m,export=j,mode=i,last=f}return{handle_id=n,numbered=true}end;if not an[c]then return{err="unknown_op"}end;local d=
a.handle_id and P[b]and P[b][a.handle_id]
if not d then if
c=="close"then return{ok=true}end;return{err="no_such_handle"}end;d.last=f;local e=tonumber(a.seq)
if e and d.seq then
if e==d.seq then return d.reply,d.cut end;if e<d.seq then return{err="stale"}end end;local g,h=am(c,a,d,b)if e then d.seq,d.reply,d.cut=e,g,h end;return g,h end;local ac
function J.handleRequest(b,a)if not(L and N)then return end;if not R then return end
local function c()
local d=N.makePacket(N.TYPE.NETFS_RES,{req_id=
b and b.payload and b.payload.req_id,err="denied"},{to=a})L.send(a,d)end
if not(O and O.getLevel and O.LEVEL)then return c()end
if O.getLevel(a)<O.LEVEL.TRUSTED then if M and M.warn then
M.warn("netfs","request from non-trusted peer "..
tostring(a):sub(1,8))end;return c()end
L.whenVerified(a,function(d)if d and R then return ac(b,a)end;if not d and M and M.warn then
M.warn("netfs",
"verification failed for "..tostring(a):sub(1,8))end;c()end)end
ac=function(b,a)
local d=type(b.payload)=="table"and b.payload or{}local i,c,e=pcall(J._dispatch,d.op,d,a)
if not i then
if M and M.warn then M.warn("netfs","request failed: "..
tostring(c))end;c,e={err="failed"},nil end
local function f(j)j.req_id=d.req_id;return
L.send(a,N.makePacket(N.TYPE.NETFS_RES,j,{to=a}))end;local g,h=f(c)
while not g and h==ad and e and e()do g,h=f(c)end;if not g and h==ad then
f({err="the answer does not fit one packet"})end end;local Y=math.random(1,0x3FFFFFFF)
local ao={space=true,stat=true,list=true}
local function ap(a)
return
function(c,b)if not(L and N)then return nil,"no_network"end;Y=Y+1;local e=Y;b.op=c
b.req_id=e;local d,f=false,nil
local i=L.on(N.TYPE.NETFS_RES,function(j,k)if k~=a then return end;local l=j.payload or{}if
l.req_id~=e then return end;d,f=true,l end)local g=(b.seq or ao[c])and ai or 1;local h=nil
for j=1,g do
local k,l=L.send(a,N.makePacket(N.TYPE.NETFS_REQ,b,{to=a}))
if not k then h=l==ad and"too_big"or"send_failed"break end;if L.waitFor(function()return d end,af/g)then break end end;L.off(N.TYPE.NETFS_RES,i)if d then return f end
return nil,h or"timeout"end end
local aq={timeout="no answer from the other machine",send_failed="could not send to the other machine",no_network="no network",denied="the other machine refused",no_such_handle="the other machine has closed the file"}
function J.attach(c,a,b)b=b or{}local n=b.transport or ap(c)local d={}
d.address="netfs:"..
tostring(c):sub(1,8)..":"..tostring(a)
function d.getLabel()return"netfs("..tostring(a)..")"end
local function e(p,o)o=o or{}o.share=a;local r,q=n(p,o)
q=not r and(q or"timeout")or r and r.err;if q then return nil,aq[q]or tostring(q)end;return r end;d._call=e;local m,g=-math.huge,nil
local function j()
local o=T and T.uptime()or 0;if o<m then return g end;g=e("space")o=T and T.uptime()or 0;m=
o+ (g and ag or 5)return g end
function d.spaceTotal()local o=j()return o and o.total or 0 end;function d.spaceUsed()local o=j()return o and o.used or 0 end
function d.isReadOnly()
local o=j()return o and o.read_only or false end;local function h(o)local p=e("stat",{path=o})return p end
function d.exists(o)
local p=h(o)return p~=nil and p.exists==true end
function d.isDirectory(o)local p=h(o)return p~=nil and p.is_dir==true end;function d.size(o)local p=h(o)return p and p.size or 0 end;function d.lastModified(o)
local p=h(o)return p and p.mtime or 0 end
function d.list(o)
local p,q={},""
while true do local r,t=e("list",{path=o,after=q})local s=r and r.entries
if
type(s)~="table"then return{},t or"no listing in the answer"end
if r.truncated and not(r.paged and s[1])then return{},
"too many files to list from that version of TOS"end;for v,u in ipairs(s)do p[#p+1]=u end;if not r.truncated then return p end;q=s[
#s]end end;function d.makeDirectory(o)local p=e("mkdir",{path=o})
return p~=nil and p.ok==true end
function d.remove(o)
local p=e("remove",{path=o})return p~=nil and p.ok==true end;function d.rename(o,p)local q=e("rename",{path=o,to=p})if not q then return false end;return q.ok==
true end
local f,k={},1
function d.open(p,o)o=o or"r"local q,s=e("open",{path=p,mode=o})
if not q then return nil,s end;local r=k;k=k+1
f[r]={remote=q.handle_id,writes=o:find("[wa]")~=nil,seq=q.numbered and 0 or nil,buf="",pos=1,eof=false,wbuf={},wlen=0,size=Q,failed=
nil}return r end;local function i(o,q,p)p.handle_id=o.remote;if o.seq then o.seq=o.seq+1;p.seq=o.seq end;return
e(q,p)end
function d.read(p,o)local q=f[p]if not q then return
nil end;o=tonumber(o)or Q
while
(#q.buf-q.pos+1)<o and not q.eof do local u,v=i(q,"read",{n=Q})
if not u then error(
"cannot read the rest of the file: "..v,0)end;if u.eof or not u.data then q.eof=true;break end;q.buf=
q.buf:sub(q.pos)..u.data;q.pos=1 end;local r=#q.buf-q.pos+1;if r<=0 then return nil end
local s=o<r and o or r;local t=q.buf:sub(q.pos,q.pos+s-1)q.pos=q.pos+s;return t end
local function l(o)if o.failed then return false,o.failed end
if o.wlen==0 then return true end;local q,p=table.concat(o.wbuf),1;o.wbuf,o.wlen={},0
while p<=#q do
local r=q:sub(p,p+o.size-1)local s,t=i(o,"write",{data=r})
if s and s.ok==true then p=p+#r elseif t=="too_big"and o.size>
ab then o.size=o.size//2 else o.failed=t or"write refused"return
false,o.failed end end;return true end
function d.write(p,o)local q=f[p]if not q then return false end
if type(o)~=S then return false end;q.wbuf[#q.wbuf+1]=o;q.wlen=q.wlen+#o
if q.wlen>=Q then return l(q)end;return true end
function d.close(o)local p=f[o]if not p then return true end;local q,r=l(p)local s,t=i(p,"close",{})f[o]=
nil;if q and not s and p.writes then return false,t end;return q,r end
function d.seek(q,p,o)local r=f[q]if not r then return nil,"bad file descriptor"end
local t,u=l(r)if not t then return nil,u end;o=tonumber(o)or 0;if p=="cur"then o=o- (
#r.buf-r.pos+1)end
local s,v=i(r,"seek",{whence=p,offset=o})
if not(s and s.pos)then return nil,v or"seek refused"end;r.buf,r.pos,r.eof="",1,false;return s.pos end;return d end
J._internal={BLOCK=Q,MAX_HANDLES=Z,MAX_LIST=aa,HANDLE_IDLE=_,handles=function()return P end,resetHandles=function()P={}W=1 end}
do local a=rawget(_G,"_TOS")
if a and a.net and not L then
local b=pcall(J.init,{net=a.net,fs=a.fs,trust=a.net.getTrust and
a.net.getTrust()or nil,log=a.logObj})if
b and a.net.getServiceArm and a.net.getServiceArm("netfsd")then J.arm(true)end end end;return J