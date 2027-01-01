local d={}d.MIN_RUNS=3;d.LEAST=40;d.SLOPES,d.MANAGERS,d.ORDERS=5,6,12
local f=math.log(2)
function d.each(a,c,b)local g,h=1,0
while true do local k=a:find("\n",g,true)if not k then return end
local n=a:sub(g,k-1)g=k+1
local l,o,p,q,i,r,s,j,t,u=n:match("^(%d+) (%S+) (%d+) (%d+) (%S+) (%d+) (%d+) (%S+) ([01]) (%d+)$")i,j=tonumber(i),tonumber(j)if l and i and j then
c(tonumber(l),o,tonumber(p),math.max(1,tonumber(q)),i,tonumber(r),tonumber(s),math.max(j,0.05),
t=="1",tonumber(u))end
h=h+1;if b and h%32 ==0 then b()end end end;function d.history(a)
return a.d.fs.readFile(a.W.HISTORY)or""end
function d.runs()return{n={},z={},y={}}end;function d.addRun(a,c,b,g)local h=#a.n+1
a.n[h],a.z[h],a.y[h]=c,b>0 and math.log(b),math.log(g)end
function d.quantile(a,b)
local g=1+b* (#a-1)local c=math.floor(g)return a[c]+
(a[math.min(c+1,#a)]-a[c])* (g-c)end
function d.rule(a,b,c)local h,g={},{}
for j,k in ipairs(a.y)do if not c or c(a.n[j])then g[#g+1]=k
if b and a.z[j]and math.abs(
a.z[j]-b)<=f then h[#h+1]=k end end end;local i=not b or#h>0;if#h>=3 then g=h end
if#g<d.MIN_RUNS then return nil,g,i end;table.sort(g)return d.quantile(g,0.5),g,i end
d.EXPAND=[[
local function expand(r, K, M, mu, sd)
  local x = { 1, r[3], r[4], r[5], math.sin(r[6] * math.pi / 12), math.cos(r[6] * math.pi / 12), r[7] }
  for i = 1, K do x[7 + i] = r[1] == i and r[3] or 0 end
  for i = 1, M do x[7 + K + i] = r[2] == i and 1 or 0 end
  if mu then for j = 2, #x do x[j] = sd[j] > 0 and (x[j] - mu[j]) / sd[j] or 0 end end
  return x
end
]]
function d.expander()return
assert(load(d.EXPAND.."return expand","=expand","t",{math=math}))()end
function d.round(a)return tonumber(("%.10g"):format(a))end;local e="/model.dat"
function d.load(a)local c=a.d.fs.readFile(a.dir..e)local b=c and
a.d.serialize.decode(c,{maxBytes=65536})
return

type(b)=="table"and b.v==1 and type(b.orders)=="table"and
type(b.managers)=="table"and b or nil end;function d.save(a,b)return
a.d.fs.writeFileAtomic(a.dir..e,a.d.serialize.encode(b))end
function d.raw(a,c,g,h,b,i,j,k)
local l=a.orders[c]if not l then return nil end;local m=
l.sized and b>0 and math.log(b)-l.size or 0
return{l.no,a.managers[g]or 0,m,
math.log(h)-a.lt,math.log(1+i)-a.lh,j,k},l end
function d.dot(a,b)local c=0;for g=1,#a do c=c+a[g]*b[g]end;return c end
function d.trend(b,a,c)local g,h=0,0
for j=#a.n,1,-1 do if not c or a.n[j]<=c then g,h=g+1,h+a.y[j]-b.y-
(
b.sized and a.z[j]and b.slope* (a.z[j]-b.size)or 0)if g==3 then
break end end end;return g>0 and h/g or 0 end
function d.predict(c,b,g,a)local k,l,j=d.runs(),0,0
d.each(g or d.history(c),function(o,p,t,t,q,t,t,r,s)if p~=b.key then return end
j=j+1;if s then d.addRun(k,o,q,r)else l=l+1 end end,c.d.proc.yieldCooperative)if j==0 then return nil end
local h={runs=j,fail=j>=8 and l/j or nil}a=a or d.load(c)or{orders={},managers={}}
if a.dur or
a.fail then local q,p=nil,a.orders[b.key]
if p then
q=d.raw(a,b.key,b.m,b.tasks or 1,b.size or 0,b.inhand or 0,
b.hour or 0,d.trend(p,k))local o=d.expander()(q,a.K,a.M,a.mu,a.sd)if a.fail then
h.fail=1/ (1+
math.exp(- (
p.odds+d.dot(a.fail.w,o))))end
if a.dur then
local r=p.y+d.dot(a.dur.w,o)
h.est,h.lo,h.hi=math.exp(r),math.exp(r+a.dur.lo),math.exp(r+a.dur.hi)
h.late=math.exp(r+math.max(a.dur.worst,0)+0.22)h.from,h.sure="model",a.dur.n;return h end end end
local m,i,n=d.rule(k,(b.size or 0)>0 and math.log(b.size)or nil)if not m or not n then return h end
h.est,h.from,h.sure=math.exp(m),"rule",#i;if#i>=5 then
h.lo,h.hi=math.exp(d.quantile(i,0.1)),math.exp(d.quantile(i,0.9))end;h.late=
(#i>=5 and 1.5 or 4)*math.exp(i[#i])return h end
function d.estimate(b,a)local g,h,c
for j,i in pairs(b.W._out)do
if
i.job==a.id and not i.cut and a.key then
g,h=g or d.history(b),h or d.load(b)or{orders={},managers={}}local l=i.tasks or 1
local k=d.predict(b,{key=a.key,m=i.m,tasks=l,inhand=i.inhand,hour=i.hour,size=a.size and a.size*l/
math.max(1,a.tasks or 1)or 0},g,h)
if k then
local m=math.max(c and c.fail or 0,k.fail or 0)
if not c or(k.est or 0)> (c.est or 0)then c=k end;c.fail=m>0 and m or nil end end end;if not c then return end;for j,i in
ipairs({"est","lo","hi","late","from","sure","fail"})do a[i]=c[i]end end
function d.model(a)local b=d.load(a)local g,h=a.W.rows()
local c={runs=g,least=d.LEAST,tz=a.d.tz()}if not b then return c end
c.at,c.game,c.learned,c.kept,c.where,c.took=b.at,b.game,b.learned,b.kept,b.where,b.took;c.fresh=math.max(0,h- (b.upto or 0))
c.dur,c.fail=b.durSaid,b.failSaid;c.managers=b.dur and d.managers(b)or{}return c end
function d.managers(a)local b,c={},nil
for g,h in pairs(a.managers)do local i=7+a.K+h;if
a.sd[i]and a.sd[i]>0 then local j=a.dur.w[i]/a.sd[i]b[#b+1]={id=g,times=j}
c=math.min(c or j,j)end end
for h,g in ipairs(b)do g.times=math.exp(g.times-c)end
table.sort(b,function(g,h)return g.times<h.times end)return b end;return d