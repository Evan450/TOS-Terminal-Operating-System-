local H="stopped"local y={}local v;local z={one=1,slope=3,trend=3}local I=6;local J=1500;local B=90
local K=0.95
local C=[[
local I = _input
local K, M, w = I.K, I.M, I.w
local p = 7 + K + M
local A, g = {}, {}
for i = 1, p * (p + 1) / 2 do A[i] = 0 end
for i = 1, p do g[i] = 0 end
for no, line in ipairs(I.rows) do
  local r = {}
  for v in line:gmatch("%S+") do r[#r + 1] = tonumber(v) end
  local x = expand(r, K, M, I.mu, I.sd)
  local c, e = 1, r[8]
  if w then
    local t = r[8]
    for i = 1, p do t = t + w[i] * x[i] end
    local q = 1 / (1 + math.exp(-t))
    c, e = q * (1 - q), r[9] - q
  end
  local at = 0
  for i = 1, p do
    g[i] = g[i] + e * x[i]
    for j = 1, i do at = at + 1; A[at] = A[at] + c * x[i] * x[j] end
  end
  if no % 8 == 0 then pause() end
end
local out = { I.part }
for i = 1, #A do out[#out + 1] = tonumber(string.format("%.10g", A[i])) end
for i = 1, p do out[#out + 1] = tonumber(string.format("%.10g", g[i])) end
return out
]]
local function L(a,b)
local c={_input=a,math=math,string=string,tonumber=tonumber,ipairs=ipairs,pause=b}return
assert(load(v.EXPAND..C,"=shard","t",c))()end
local function M(c,a,b,d)local e,f,h=c.d,{},false;local function i(j)local k={part=j,rows=b[j]}for l,m in pairs(d)do k[l]=m end
return k end
if a.far then local k={}for m=1,#b do
k[m]={code=v.EXPAND..C,input=i(m),via_bridge=true}end
local l,j=pcall(e.api.submit,{tasks=k,retry_policy="safe",timeout=60,priority=6,submitted_by="foreman:training"})
if l and j then c.W.training[j]=e.uptime()local o,m=e.uptime()+B,nil
repeat a.stopped=
not e.pause(0.25)m=e.api.getJob(j)until
a.stopped or not m or m.completed_at or e.uptime()>o
if m and not m.completed_at then pcall(e.api.cancelJob,j)h=true end;local n={}
for q,p in ipairs(m and m.assignments_list or{})do
for q,r in
pairs(
p.result and
type(p.result.output_inline)=="table"and p.result.output_inline or{})do local t=1+a.p* (a.p+1)/2+a.p;local s=
type(r)=="table"and b[r[1]]and#r==t;for u=1,s and t or 0
do
s=s and type(r[u])=="number"and r[u]==r[u]end;if s then f[r[1]]=r
n[p.assigned_to or"?"]=true end end end;for p in pairs(n)do a.by[p]=true end;if e.api.forgetJob then
pcall(e.api.forgetJob,j)end;if a.stopped then error(H,0)end else a.far=false
a.why=l and
"no Manager took it"or"clusterd did not take it"end end;local g
for j=1,#b do if not f[j]then if a.far then a.redone=a.redone+1 end
f[j]=L(i(j),a.yield)end;if not g then g=f[j]else for k=2,#g do
g[k]=g[k]+f[j][k]end end;f[j]=nil end
if h then a.far,a.why=false,"no Manager answered in time"end;a.steps=a.steps+1;return g end
local function D(c,d,a)local e={}local function b(g,h)return g* (g-1)//2+h end
for g=1,a do
for h=1,g do
local i=c[b(g,h)]for j=1,h-1 do i=i-e[b(g,j)]*e[b(h,j)]end
if
g==h then if not(i>1e-12)then return nil end
e[b(g,g)]=math.sqrt(i)else e[b(g,h)]=i/e[b(h,h)]end end end;local f={}for g=1,a do local h=d[g]for i=1,g-1 do h=h-e[b(g,i)]*f[i]end;f[g]=
h/e[b(g,g)]end;for g=a,1,-1 do
local h=f[g]for i=g+1,a do h=h-e[b(i,g)]*f[i]end
f[g]=h/e[b(g,g)]end;return f end
local function E(a,b)
if a==1 then return 0 elseif a==7 then return z.trend elseif a>7 and a<=7+b then return z.slope end;return z.one end
local function F(d,b,a,e,c)local g,i={{}},0;for k,j in ipairs(e)do if i>J then g[#g+1],i={},0 end;local l=g[#g]l[#l+1],i=j,i+
#j+4 end;b.shards=math.max(b.shards,
#g)local h,f=b.p,nil
if c then f={}for j=1,h do f[j]=0 end end
for j=1,c and I or 1 do
local o=M(d,b,g,{K=a.K,M=a.M,mu=a.mu,sd=a.sd,w=f})local n,p,l={},{},1
for q=1,h do for r=1,q do l=l+1;n[#n+1]=o[l]+
(q==r and E(q,a.K)+1e-6 or 0)end end;for q=1,h do
p[q]=o[l+q]- (f and E(q,a.K)*f[q]or 0)end;local k=D(n,p,h)if not k then return nil end;if not f then for q=1,h do
k[q]=v.round(k[q])end;return k end;local m=0
for q=1,h do
f[q]=v.round(f[q]+k[q])m=math.max(m,math.abs(k[q]))end;if m<1e-3 then return f end;if m>1e3 then return nil end end;return f end;local function x(a)return a%4 ==0 end
local function N(a,b)local e,f,h={},{},{}
local c={n=0,bad=0,lt=0,lh=0,all=0,upto=0}
v.each(a,function(o,k,p,s,l,t,u,q,r)c.all,c.upto=c.all+1,o;h[k]=h[k]or v.runs()if r then
v.addRun(h[k],o,l,q)end;if x(o)then return end
local m=e[k]or{n=0,good=0,bad=0,y=0,z=0,zz=0,zy=0,sized=true}e[k]=m;m.n,c.n=m.n+1,c.n+1
if r then
local Q,n=math.log(q),l>0 and math.log(l)or 0;if l<=0 then m.sized=false end;m.good,m.y,m.z,m.zz,m.zy=m.good+1,m.y+Q,m.z+n,m.zz+n*n,m.zy+
n*Q else m.bad,c.bad=m.bad+1,c.bad+1 end;f[p]=(f[p]or 0)+1;c.lt,c.lh=c.lt+math.log(s),c.lh+
math.log(1+t)end,b)local d={v=1,orders={},managers={},K=0,M=0,upto=c.upto}
if c.n==0 then return d,h,c end;d.lt,d.lh=v.round(c.lt/c.n),v.round(c.lh/c.n)local j=
(c.bad+0.5)/ (c.n+1)local g={}for k,l in pairs(e)do
if l.good>=4 then g[#g+1]=k end end
table.sort(g,function(k,l)if e[k].n~=e[l].n then
return e[k].n>e[l].n end;return k<l end)
for k=1,math.min(#g,v.ORDERS)do local l=e[g[k]]local o,m=l.y/l.good,l.z/l.good;local p=
l.zz/l.good-m*m;local n=l.sized and p>0.01;if n and
d.K<v.SLOPES then d.K=d.K+1;l.no=d.K end;local q=(l.bad+2*j)/
(l.n+2)
d.orders[g[k]]={no=l.no or 0,sized=n,y=v.round(o),size=v.round(m),slope=n and v.round((l.zy/
l.good-m*o)/p)or 0,odds=v.round(math.log(
q/ (1-q)))}end;d.usual=v.round(math.log(j/ (1-j)))local i={}for k,l in
pairs(f)do if k>0 and l>=4 then i[#i+1]=k end end
table.sort(i,function(k,l)if
f[k]~=f[l]then return f[k]>f[l]end;return k<l end)
for k=1,math.min(#i,v.MANAGERS)do d.managers[i[k]]=k;d.M=k end;return d,h,c end
local function O(b,a,c,d)local f,g,j={},{},v.expander()local h,i,e={},{},0
v.each(b,function(n,k,o,p,q,r,s,t,l,u)if
x(n)or not a.orders[k]then return end
local m,R=v.raw(a,k,o,p,q,r,s,v.trend(a.orders[k],c[k],u))
for T=3,7 do m[T]=tonumber(("%.5g"):format(m[T]))end;local Q=j(m,a.K,a.M)e=e+1;for T=1,#Q do h[T],i[T]=(h[T]or 0)+Q[T],(i[T]or 0)+Q[T]*
Q[T]end
local S=("%d %d %.5g %.5g %.5g %d %.5g "):format(m[1],m[2],m[3],m[4],m[5],m[6],m[7])if l then
f[#f+1]=S.. ("%.5g"):format(math.log(t)-R.y)end;g[#g+1]=S..
("%.5g %d"):format(R.odds,l and 0 or 1)end,d)a.mu,a.sd={},{}
for k=1,7+a.K+a.M do local l=e>0 and h[k]/e or 0;local m=e>0 and i[k]/e-
l*l or 0;a.mu[k],a.sd[k]=v.round(l),m>1e-8 and
v.round(math.sqrt(m))or 0 end;return f,g end
local function w(a)local b=0;for d,c in ipairs(a)do b=b+c end;return#a>0 and b/#a or 0 end
local function A(c,d)local a,b=w(c),w(d)if#c<8 or a>K*b then return false end;local e=0;for f=1,#c do local g=
d[f]-c[f]- (b-a)e=e+g*g end;return b-a>2*math.sqrt(e/
(#c-1)/#c)end
local function P(c,a,b,d)local f={dur={first={},past={}},fail={rule={}},off={},bad=0}for e in
pairs(b)do f.dur[e],f.fail[e],f.off[e]={},{},{}end
local h=v.expander()local g=b.new
v.each(c,function(l,e,n,o,i,p,q,r,j,k)if not x(l)then return end
local s,Q=math.log(r),i>0 and math.log(i)or nil;local m,u
if j then
m=v.rule(a[e],Q,function(S)return not x(S)end)u=m and
(v.rule(a[e],Q,function(S)return S<=k end)or m)
if m then f.dur.first[
#f.dur.first+1],f.dur.past[#f.dur.past+1]=math.abs(m-s),math.abs(
u-s)end else f.bad=f.bad+1 end;local t=g.orders[e]
local function R(S)
local T=math.max(1e-6,math.min(1-1e-6,1/ (1+math.exp(-S))))return-math.log(j and 1-T or T)end
f.fail.rule[#f.fail.rule+1]=R(t and t.odds or g.usual)
for T,S in pairs(b)do local V,U=S.orders[e],nil;if V then
U=h(v.raw(S,e,n,o,i,p,q,v.trend(V,a[e],k)),S.K,S.M,S.mu,S.sd)end
if m then local W=U and S.dur and
V.y+v.dot(S.dur.w,U)if W then f.off[T][#f.off[T]+1]=
s-W end;f.dur[T][#f.dur[T]+1]=math.abs((
W or u)-s)end
f.fail[T][#f.fail[T]+1]=R(U and S.fail and
V.odds+v.dot(S.fail.w,U)or t and t.odds or g.usual)end end,d)f.dur.rule=
w(f.dur.first)<w(f.dur.past)and f.dur.first or f.dur.past
return f end
local function G(a,b,c)local d=b and A(a.new,a.rule)
local e=c and A(a.old,a.rule)if d and e then
return w(a.new)<=w(a.old)and"new"or"old"end;return
d and"new"or e and"old"or"rule"end
function y.train(a,b,c)local f,h=a.d,a.W;c=type(c)=="table"and c or{}
v=a.use("model")local i=h.rows()
if i<v.LEAST then
a.note(b,"train","refused",i.." runs so far")return nil,
("There are %d finished runs to learn from so far. It takes %d."):format(i,v.LEAST)end
if a.learning and f.uptime()-a.learning<2*B then return nil,
"It is learning already. Look again in a minute."end;a.learning=f.uptime()h.training=h.training or{}
local l=f.uptime()local m=f.proc.yieldCooperative or function()end;local j=false;if not
c.here then
local d,n=pcall(f.api.listManagers,function(o)return o.state=="active"end)j=d and#n>0 end
local e={far=j,by={},steps=0,shards=0,redone=0}
function e.yield()a.learning=f.uptime()m()if
f.proc.stopAsked and f.proc.stopAsked()then e.stopped=true;error(H,0)end end
local k,g=pcall(function()local Q=v.history(a)local o,T,p=N(Q,e.yield)if p.all<v.LEAST then
error(("Only %d of the %d runs in %s can be read. It takes %d."):format(p.all,i,h.HISTORY,v.LEAST),0)end
f.reclaim()local R,S=O(Q,o,T,e.yield)e.p=7+o.K+o.M;local q=v.load(a)if#R>=24 then
local Y=F(a,e,o,R)o.dur=Y and{w=Y}end;R=nil
local U=p.bad>=6 and#S-p.bad>=6;if U then local Y=F(a,e,o,S,true)o.fail=Y and{w=Y}end
S=nil;local n=P(Q,T,{new=o,old=q},e.yield)local V=o.dur~=nil
local u=G(n.dur,o.dur,q and q.dur)
local s=n.bad>=3 and G(n.fail,o.fail,q and q.fail)or"rule"local d=u=="old"and q or o;local t=d==o and"new"or"old"
if
s~="rule"and s~=t then s=
d.fail and A(n.fail[t],n.fail.rule)and t or"rule"end;local r=n.off[t]table.sort(r)if u=="rule"then d.dur=nil else
d.dur.n,d.dur.lo,d.dur.hi,d.dur.worst=
#r,v.round(v.quantile(r,0.1)),v.round(v.quantile(r,0.9)),v.round(r[#r])end;if s==
"rule"then d.fail=nil end
d.durSaid={used=u,n=#n.dur.rule,rule=w(n.dur.rule),off=u~="rule"and
w(n.dur[t])or nil,new=V and w(n.dur.new)or nil}
d.failSaid={used=s,n=#n.fail.rule,bad=n.bad,rule=w(n.fail.rule),new=U and w(n.fail.new)or nil}d.upto,d.learned,d.kept=p.upto,p.n,p.all-p.n;d.at,d.game=f.clock()d.took=
f.uptime()-l
d.where={shards=e.shards,steps=e.steps,redone=next(e.by)and e.redone or nil,why=e.why,managers={}}
for Y in pairs(e.by)do for aa,Z in ipairs(f.api.listManagers())do
if Z.address==Y then d.where.managers[#
d.where.managers+1]=Z.domain_id end end end;table.sort(d.where.managers)local W,X=v.save(a,d)if not W then
error(
"it could not be saved: "..tostring(X),0)end;return d end)a.learning=nil
if not k and e.stopped then
a.note(b,"train",H,"with Ctrl+C, after "..e.steps.. (
e.steps==1 and" step"or" steps"))return nil,"Learning was stopped. What it knew before stays in use."end
if not k then a.note(b,"train","failed",tostring(g))return nil,"Learning failed: "..
tostring(g)end
a.note(b,"train","done",("%d runs, %d kept back; time by %s, failing by %s; %d steps %s"):format(g.learned,g.kept,g.durSaid.used,g.failSaid.used,e.steps,
#g.where.managers>0 and"on manager "..
table.concat(g.where.managers,", ")or"on the Master"))return v.model(a)end;y._solve=D;return y