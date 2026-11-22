
return
{description="sum of the squares of 1..n, split into chunks",params={n={type="int",min=1,max=100000,default=1000},chunks={type="int",min=1,max=40,default=4}},build=function(a)local b,c={},math.ceil(
a.n/a.chunks)
for d=1,a.chunks do
local e,f=(d-1)*c+1,math.min(d*c,a.n)if e<=f then
b[#b+1]={code=string.format("local s = 0 for k = %d, %d do s = s + k * k end return s",e,f)}end end;return{tasks=b,retry_policy="safe"}end}