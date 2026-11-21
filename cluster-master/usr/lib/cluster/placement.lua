local b={}
function b.hash(a)local c=0x811C9DC5;for d=1,#a do c=
((c~a:byte(d))*0x01000193)&0xFFFFFFFF end;c=c~ (c>>
16)c=(c*0x85EBCA6B)&0xFFFFFFFF;c=c~
(c>>13)c=(c*0xC2B2AE35)&0xFFFFFFFF
c=c~ (c>>16)return c end
function b.namespace(a)if type(a)~="string"then return nil end
local c=a:match("^job%-(%d+)/.")if c then return"job",tonumber(c)end
c=a:match("^domain%-(%d+)/.")if c then return"domain",tonumber(c)end;if a:match("^shared/.")then
return"shared"end;return"other"end
function b.members(a)local d,c={},{}
for f,e in ipairs(a or{})do if
type(e)=="string"and e~=""and not d[e]then d[e]=true;c[#c+1]=e end end;table.sort(c)return c end
function b.rank(a,c)local d={}for g,f in ipairs(b.members(c))do
d[#d+1]={addr=f,score=b.hash(a.."\0"..f)}end
table.sort(d,function(f,g)if f.score~=g.score then return
f.score>g.score end;return f.addr<g.addr end)local e={}for f,g in ipairs(d)do e[f]=g.addr end;return e end;b.REPLICAS_JOB=2
function b.targets(c,d,a)a=a or{}local e,h=b.namespace(c)if not e then
return nil,"invalid_key: not a string"end;local f=b.members(d)if#f==0 then
return nil,"no_storage_node"end
if e=="shared"then return{addrs=f,need=#f//2+1,ns=e}end;if e=="domain"then local i=a.domainOwners and a.domainOwners[h]
for k,j in
ipairs(f)do if j==i then return{addrs={j},need=1,ns=e}end end end
local g=b.rank(c,f)
if e=="job"then local i=math.min(b.REPLICAS_JOB,#g)local j={}
for k=1,i do j[k]=g[k]end;return{addrs=j,need=i,ns=e}end;return{addrs={g[1]},need=1,ns=e}end;return b