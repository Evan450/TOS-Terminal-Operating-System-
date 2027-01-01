local M="recent"local v={}
local w,x,N,D,y,z=math.exp,math.log,math.cos,math.floor,math.max,math.min;v.KEEP=400;local O=30*1440/x(2)local A=3;local G=20;local H=5
v.FEATURES={"clock","daytime","after","folder","spot","start",M,"often","picked","refused"}
v.START={clock=0.7,daytime=0.3,after=0.8,folder=0.6,spot=0.3,start=0.6,recent=0.4,often=1,picked=0.8,refused=-0.8}
local function B(c,d,e)return w(e*
(N(2*math.pi* (c-d)/1440)-1))end
local function I(a)local b=0;for c=0,95 do b=b+B(c*15,0,a)end;return b/96 end;local J,E=21,5;local P,K=I(J),I(E)local function F(a,b)a=a+ (b or 0)*60;return a%1440,
(D(a/1440)+3)%7 >=5 end
v.when=F
function v.new()return{n=0,line={},t={},g={},folder={},spot={},kind={}}end
function v.add(a,b,c,d,e,f,g)local h=a.n+1;a.n,a.line[h],a.t[h],a.g[h]=h,b,c,d;a.folder[h],a.spot[h],a.kind[h]=
e or"",f or"",g or"-"end
function v.write(a,b,c,d,e,f)local function g(h)
return(tostring(h or""):gsub("[%c]"," "))end;return
("%d %d %s %s\t%s\t%s"):format(D(b),D(c),
f or"-",g(e):gsub("%s","")..".",g(d),g(a))end
function v.read(a,b)
local c,f,g,h,d,e=b:match("^(%d+) (%d+) ([fpn%-]) (%S*)%.\t([^\t]*)\t(.+)$")if not c or#e>200 or#d>200 then return nil end;v.add(a,e,tonumber(c),
tonumber(f)%1440,d,h,g)return true end;local function C(c,b,a)if b<=0 or a<=0 then return 0 end;return
x((c+2*a)/ ((b+2)*a))end
function v.look(b,a,c)
c=z(c or b.n,b.n)local k,l=F(a.t,a.tz)local d,m={},{}local e,g,h,i,j=0,0,0,0,0;local f=nil
for o=1,c do
local s,q,r=b.line[o],b.t[o],b.kind[o]local p=m[s]
if not p then
p={line=s,n=0,clock=0,day=0,first=0,here=0,there=0,after=0,picked=0,refused=0,last=-1}m[s],d[#d+1]=p,p end;local t=y(0,a.t-q)local u,Q=F(q,a.tz)
if r=="n"then p.refused=p.refused+
w(-t/2880)*B(k,u,E)else local R=w(-t/O)e,p.n=e+R,p.n+R
p.clock=
p.clock+R*B(k,u,J)* (l==Q and 1 or 0.15)p.day=p.day+R*B(a.g,b.g[o],E)if r=="f"then
g,p.first=g+R,p.first+R end;if r=="p"then p.picked=p.picked+R end;if
b.folder[o]==a.folder then h,p.here=h+R,p.here+R end;if
b.spot[o]==a.spot then i,p.there=i+R,p.there+R end;if

f and r~="f"and b.line[f]==a.prev and q-b.t[f]<=G then j,p.after=j+R,p.after+R end;f=o;if q>
p.last then p.last=q end end end
local n=l and(2+5*0.15)/7 or(5+2*0.15)/7
for p,o in ipairs(d)do local q=e>0 and o.n/e or 0;local s=P*n
local r={o.n>0 and x(
(o.clock+A*s)/ ((o.n+A)*s))or 0,

o.n>0 and x((o.day+A*K)/ ((o.n+A)*K))or 0,a.prev and C(o.after,j,q)or 0,C(o.here,h,q),C(o.there,i,q),
a.start and C(o.first,g,q)or 0,o.last>=0 and w(
-y(0,a.t-o.last)/360)or 0,x(1+o.n),x(1+
o.picked),o.refused}for t=1,#r do r[t]=y(-H,z(H,r[t]))end;o.f=r end;return d end
function v.rank(c,a,b)local d={}
for g,f in ipairs(v.FEATURES)do d[g]=a and a[f]or v.START[f]end;local e={}for g,f in ipairs(c)do
if f.n>0 and not(b and b[f.line])then local h=0;for i=1,#d
do h=h+d[i]*f.f[i]end;f.score,e[#e+1]=h,f end end
table.sort(e,function(f,g)if
f.score~=g.score then return f.score>g.score end;return
f.line<g.line end)return e,d end
function v.reason(a,c,b)local d,e=0.05,nil
for f=1,#b-1 do local g=0;for j,i in ipairs(a)do g=g+i.f[f]end;local h=b[f]* (
a[c].f[f]-g/#a)if
b[f]*a[c].f[f]>0.05 and h>d then d,e=h,v.FEATURES[f]end end;return e or"often"end
function v.prefer(c,d,e,f)local a=0
for g,h in ipairs(v.FEATURES)do a=a+ (c[h]or v.START[h])*
(d.f[g]-e.f[g])end
local b=1-1/ (1+w(-y(-30,z(30,a))))for h,g in ipairs(v.FEATURES)do local i=c[g]or v.START[g]
c[g]=i+0.08*f*
(b*
(d.f[h]-e.f[h])-0.01* (i-v.START[g]))end end
function v.learn(b,a,c)local d,e={},0;for f=1,#a do d[f]=w(a[f].score-a[1].score)
e=e+d[f]end
for h,g in ipairs(v.FEATURES)do local f=0;for j=1,#a do
f=f+d[j]*a[j].f[h]end;local i=b[g]or v.START[g]b[g]=i+
0.05* (c.f[h]-f/e-0.01* (i-
v.START[g]))end end
local function L(a,b,c)local d=b-1;while d>0 and a.kind[d]=="n"do d=d-1 end;local e=
d>0 and a.kind[b]~=
"f"and a.t[b]-a.t[d]<=G and a.line[d]or nil
return{t=a.t[b],g=a.g[b],tz=c,folder=a.folder[b],spot=a.spot[b],prev=e,start=
a.kind[b]=="f"}end
function v.catchUp(a,b,d,e,c)
for f=y(d,10),a.n do
if a.kind[f]=="-"or a.kind[f]=="f"then local h=v.rank(v.look(a,L(a,f,e),
f-1),b)local g;for j,i in ipairs(h)do if
i.line==a.line[f]then g=i end end
if g then v.learn(b,h,g)end end;if c then c()end end end
function v.trial(a,c,b)local e,d={},{n=0,helper={0,0},often={0,0},recent={0,0}}
local function f(h,i,g)if g then
table.sort(h,function(j,k)if
j[g]~=k[g]then return j[g]>k[g]end;return j.line<k.line end)end;for j=1,z(3,#h)do if h[j].line==i then
return j end end end
for g=11,a.n do
if a.kind[g]~="n"then
local i=v.rank(v.look(a,L(a,g,c),g-1),e)local h
for k,j in ipairs(i)do if j.line==a.line[g]then h=j end end
if h then d.n=d.n+1;v.learn(e,i,h)
for k,j in ipairs({"helper","often",M})do
local l=f(i,h.line,
j=="often"and"n"or j==M and"last"or nil)if l==1 then d[j][1]=d[j][1]+1 end;if l then
d[j][2]=d[j][2]+1 end end end end;if b then b()end end;return d,e end;return v