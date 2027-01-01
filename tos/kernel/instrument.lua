local q="repeat"local o=require("computer")local n={}
local r=" _tk=_tk-1 if _tk<0 then _tk=_tY()end "local s="local _tY,_tk=...,0 return function(...)"local t="\nend"local m=440
function n.scan(a,b,c)
local e,d,k=string.find,string.sub,string.match;local y=0;local j=1;local h,g=1,#a;local f=nil;local i=nil;local l=false;local function z(A)
if A>j then b(d(a,j,A-1))end;b(r)j,y=A,y+1 end
while h<=g do if f then local F,E=e(a,f,h,true)if not E then
break end;f,h=nil,E+1 end
local B=e(a,"\n",h,true)or g+1;local A=h;local C=d(a,A,B-1)
local D=


not i and not l and not
(c and e(C,"function",1,true))and not e(C,"do",1,true)and not e(C,q,1,true)and not
e(C,"goto",1,true)and not
e(C,"[[",1,true)and not e(C,"[=",1,true)and not e(C,"\\",1,true)
if not D then local F,E=A,#C<=m and C or d(C,1,m)local function G()
if
A-F>m-60 and F+#E<B then F,E=A,d(a,A,math.min(B-1,A+m-1))end;return A-F+1 end
while A<B do local H=G()
if i then local I=e(E,"[\\"..
i.."]",H)
if not I then A=F+#E;if A>=B then return nil end;F,E=A,d(a,A,math.min(
B-1,A+m-1))else A=F+I
if d(E,I,I)==i then i=nil else
local J=d(a,A,A)A=A+1
if J=="z"then local K=A-1
while K<g and k(d(a,K+1,K+1),"%s")do K=K+1 end;A=K+1;if A>B then B=e(a,"\n",A,true)or g+1 end;F,E=A,d(a,A,math.min(
B-1,A+m-1))end end end else
local I=e(E,l and"[%a_\"'%-%[)]"or"[%a_\"'%-%[]",H)
if not I then A=F+#E
if A<B then F,E=A,d(a,A,math.min(B-1,A+m-1))end else A=F+I-1;local J=d(E,I,I)
if J==")"then l,A=false,A+1;z(A)elseif J=='"'or J=="'"then i,A=J,A+1 elseif
J=="-"then
if d(a,A,A+1)=="--"then local K=k(d(a,A+2,A+60),"^%[(=*)%[")if K then f,A="]"..K..
"]",A+4+#K else A=B end else A=A+1 end elseif J=="["then local K=k(d(a,A,A+58),"^%[(=*)%[")if K then
f,A="]"..K.."]",A+2+#K else A=A+1 end else H=G()local K=k(E,"^[%w_]+",H)
if K=="goto"then z(A)end;A=A+#K
if K=="do"or K==q then z(A)elseif c and K=="function"then l=true end end
if f then local L,K=e(a,f,A,true)if not K then A=g+1;break end;f,A=nil,K+1;if A>B then B=e(a,"\n",A,true)or
g+1 end
F,E=A,d(a,A,math.min(B-1,A+m-1))end end end end else A=B end;h=math.max(A,B+1)end;if j<=g then b(d(a,j))end;return y end;local u=128
local function v(a)local b,c,d,e=1,o.uptime(),false,false
return
function()local f=o.uptime()local g=f-c
if g>=0.1 then b=math.max(1,
b//4)elseif g>0 then if d then b=math.max(1,b//2)end
d,e=true,false else if e and b<u then b=b*2 end;d,e=false,true end;if a()then c=o.uptime()else c=f end;return b end end;local w,x=32*1024,4
local function p()local a=package.loaded["kernel.config"]if

type(a)=="table"and a.get and a.get("timeSlices")==false then return nil end
local b=package.loaded["kernel.process"]return type(b)=="table"and b.turn or nil end;function n.on()return p()~=nil end
function n.load(a,c,d,b,e)if type(a)~="string"then
return load(a,c,"t",d)end
if b==nil and not
a:sub(1,2000):find("tos:cooperative",1,true)then b=p()end;local f=w+x*#a
if b and
require("kernel.hal").freeMemory(f)>=f and a:byte(1)~=27 and
(e or
a:find("do",1,true)or a:find(q,1,true)or a:find("goto",1,true))then
local h=coroutine.wrap(function()
coroutine.yield(s)local i=n.scan(a,coroutine.yield,e)
coroutine.yield(i and t or" = = ")end)local g=load(h,c or a,"t",d)if g then return g(v(b)),true end end;return load(a,c,"t",d)end;return n