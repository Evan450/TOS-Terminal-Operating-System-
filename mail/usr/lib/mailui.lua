local l="key_down"
local function j(a,b,c)
if c and a and a>=32 and a<127 then return false end;local e,d=pcall(require,"shell.keys")if e and d and d.is then
return d.is("quit",a,b)end;return a==17 or b==1 end
local function i()local c,b=pcall(require,"shell.keys")local a=c and b and b.label and
b.label("quit")or""
a=a:gsub(" / .*","")return a~=""and a or"^Q"end;local h=require("computer")local g=require("mail")local k={}
function k.run(a)a=a or{}local c=
a.display or a.D;local C=a.event or a.E;local u=a.me or"user"if not c then
return end;local f,v=c.getSize()local b=c.getTheme()
local function z(M)
if coroutine.isyieldable and
coroutine.isyieldable()then
local N=package.loaded["kernel.process"]if N and N.promptWait then return N.promptWait()end;return
coroutine.yield()end;if C and C.pull then return C.pull(M)end;return h.pullSignal(M)end
local function G(M,N)c.clear(b.bg)c.set(2,2,M,N or b.fg,b.bg)
c.set(2,4,"Press any key to return.",b.dim,b.bg)local O=h.uptime()+10;while h.uptime()<O do
local P=z(O-h.uptime())if P==l then break end end end;if not g.available()then
G("Mail unavailable (no network hardware?)",b.error)return end;local d,K=g.inboxBox(u)if not d then
G(
"Cannot open this inbox: "..tostring(K),b.error)return end;local function D()return
(d and d.list and d:list())or{}end
local function t()
g.tick()
if d and d.changed and not d.changed()then return end;d=g.inboxBox(u)or d end;local r="list"local e=1;local s=0;local w=nil;local p={}local m=0;local A=nil;local n=v;local B=3;local x=n-B
local function E(M,O,P,N)local Q=O or""
while
true do c.fill(1,N,f,1," ",b.fg,b.bg)
c.set(1,N,M,b.highlight,b.bg)local U=math.max(1,f-#M-1)
c.set(#M+1,N,g.tail(Q,U).."_",b.fg,b.bg)local S,V,R,T=z()
if S==l then
if T==28 then return Q elseif j(R,T,true)then return nil elseif T==14 then Q=g.shorter(Q)elseif g.typed(R)and#Q<
(P or 256)then Q=Q..g.typed(R)end elseif S=="tos_interrupt"then return nil elseif S=="clipboard"and type(R)=="string"then Q=Q..
R:gsub("\n","")end end end
local function F(M,N)c.clear(b.bg)
c.set(1,1," Compose mail   (Enter = next field/line, "..i().." = cancel)",b.title,b.bg)
local Q=E(" To (peer / alias / user@peer / * = all): ",M,64,3)if not Q or Q==""then return end;local S=E(" Subject: ",N,100,5)if S==nil then
return end
c.set(1,7," Body — Enter for a new line, a blank line sends, "..i().." cancels:",b.dim,b.bg)local O,P={},9
while#O<64 and P<=v-1 do local X=E("  ","",200,P)if X==nil then return end;if
X==""then break end;O[#O+1]=X;P=P+1 end
local V,W=g.resolveRecipient(Q,a.aliases and a.aliases.resolve)
local T,R=g.send({to=V,user=W,fromUser=u,subject=S,body=table.concat(O,"\n")})c.fill(1,v,f,1," ",b.fg,b.bg)
if T then
c.set(1,v,"Queued "..

tostring(T):sub(1,18).. (R and"  (sealed)"or"  (PLAINTEXT bulletin)"),R and b.highlight or b.warning)else
c.set(1,v,"Send failed: "..tostring(R),b.error)end;local U=h.uptime()+1.4;while h.uptime()<U do
z(U-h.uptime())end end
local function H()c.fill(1,1,f,1," ",b.menubar_fg,b.menubar_bg)local O=D()
local P=(d and
d.unread and d:unread())or 0;local M=g.pending()local Q=" TOS Mail — "..u.." "
local N=string.format(" %d msg, %d unread%s%s ",
#O,P,M>0 and(", "..M.." sending")or"",
g.running()and""or", RECEIVE OFF")c.set(1,1,Q,b.menubar_fg,b.menubar_bg)
c.set(math.max(1,f-#N+1),1,N,b.dim,b.menubar_bg)end
local function o()H()c.fill(1,2,f,1," ",b.fg,b.bg)if A then
c.set(2,2,tostring(A):sub(1,f-2),b.error,b.bg)end;local M=D()
if#M==0 then
c.set(2,B,"(inbox empty)",b.dim,b.bg)for N=B+1,n-1 do c.fill(1,N,f,1," ",b.fg,b.bg)end else if e>#M then e=#
M end;if e<1 then e=1 end;if e<=s then s=e-1 end;if e>s+x then s=e-x end;if s<0 then
s=0 end
for N=0,x-1 do local O=s+N+1;local P=B+N
if O<=#M then local R=M[O]
local Q=g.inboxRow(R,O,f-1)if O==e then
c.set(1,P,c.fit and c.fit(Q,f)or Q,b.sel_fg,b.sel_bg)else
c.set(1,P,Q,R.read and b.dim or b.fg,b.bg)end else
c.fill(1,P,f,1," ",b.fg,b.bg)end end end;c.fill(1,n,f,1," ",b.dim,b.menubar_bg)
c.set(1,n,
" [Enter] read  [c] compose  [r] reply  [d] delete  [R] refresh  "..i().." exit",b.dim,b.menubar_bg)end
local function I(M)
local N,O,P=pcall(function()return d:delete(M)end)if not(N and O)then
A="Not deleted: "..
tostring(P or(not N and O)or"that mail is no longer there")end;t()end
local function L(M)local N=d and d.get and d:get(M)if not N then return false end
if
d.markRead then pcall(function()d:markRead(M)end)end;w=M
local O={{"From:    "..g.senderName(N)..
(N.from and("  ("..
tostring(N.from):sub(1,12)..")")or""),b.fg},{
"Subject: "..
(N.subject~=""and N.subject or"(no subject)")..g.strayNote(N,u),b.title},{
"Sent:    "..g.formatTs(N.ts).." (sender's uptime)",b.dim}}if not N.readable then
O[#O+1]={"[sealed — no shared secret to open this]",b.warning}end;p={}
for Q,P in ipairs(O)do p[#p+1]=P end;p[#p+1]={"",b.fg}for Q,P in ipairs(g.fold(N.body,f-1))do
p[#p+1]={P,b.fg}end;m=0;r="read"return true end
local function y()H()local M=n-2
for N=0,M-1 do local P=2+N;local Q=m+N+1
c.fill(1,P,f,1," ",b.fg,b.bg)local O=p[Q]if O then
c.set(1,P,(type(O)=="table"and O[1]or tostring(O)),(
type(O)=="table"and O[2])or b.fg,b.bg)end end;c.fill(1,n,f,1," ",b.dim,b.menubar_bg)
c.set(1,n,
" [q/Esc] back  [r] reply  [d] delete  up/down scroll  "..i().." exit",b.dim,b.menubar_bg)end
local function q()c.clear(b.bg)if r=="read"then y()else o()end end;t()q()local J=h.uptime()
while true do local O,P,N,M=z(0.5)
if O=="tos_interrupt"then break end
if O==l then A=nil
if j(N,M,true)then break elseif r=="list"then local Q=D()
if M==200 then e=math.max(1,e-1)o()elseif M==208 then e=math.min(
#Q,e+1)o()elseif M==201 then e=math.max(1,e-x)o()elseif M==209 then
e=math.min(#Q,e+x)o()elseif M==199 then e=1;o()elseif M==207 then e=#Q;o()elseif M==28 then if#Q>0 and L(e)then q()else o()end elseif N==99 or
N==67 then F()t()q()elseif N==114 or N==82 then local R=Q[e]if R then F(g.replyTo(R))t()
q()end elseif N==100 or N==68 then
if#Q>0 and d and d.delete then I(e)o()end end else local Q=math.max(0,#p- (n-2))
if M==1 or N==113 then r="list"q()elseif M==200 then m=math.max(0,
m-1)y()elseif M==208 then m=math.min(Q,m+1)y()elseif M==201 then
m=math.max(0,m- (n-2))y()elseif M==209 then m=math.min(Q,m+ (n-2))y()elseif N==114 or N==82 then local R=
w and d and d.get and d:get(w)if R then F(g.replyTo(R))
r="list"t()q()end elseif N==100 or N==68 then if w and d and d.delete then I(w)
r="list"q()end end end elseif O=="tos_focus"then q()elseif O==nil then local Q=h.uptime()
if Q-J>=2 then J=Q;t()if r=="list"then o()end end end end end;return k