local d="kernel"local c={}
function c.describe(a)local b=(a and a.name)or"?"
local e=b:match("^login@(%d+)$")if e then return"Login broker — seat "..e end
local f,j=b:match("^shell:(.+)@(%d+)$")
if f then return"Shell — "..f.." (seat "..j..")"end;local g=b:match("^prog:(.+)@%d+$")if g then return g end;if
b:match("^monitor@%d+$")then return"Monitor"end;local h=b:match("^bg:(.+)$")if h then return h..
"  (bg)"end;local i=b:match("^cron:(.+)$")if i then return i..
"  (scheduled)"end
if a and
(a.user=="_kernel_"or a.source==d)then return b.."  (kernel)"end;return b end
function c.memBar(e,b,a)a=math.max(1,math.floor(a or 10))if
not b or b<=0 then return string.rep("?",a)end
local f=(e or 0)/b;if f<0 then f=0 elseif f>1 then f=1 end;local g=math.floor(f*a+0.5)
if g>a then g=a end
return string.rep("#",g)..string.rep("-",a-g)end
function c.fmtUptime(a)a=math.floor(tonumber(a)or 0)if a<0 then a=0 end;local e=math.floor(
a/3600)
local b=math.floor((a%3600)/60)local f=a%60
if e>0 then return string.format("%dh%02dm",e,b)end
if b>0 then return string.format("%dm%02ds",b,f)end;return string.format("%ds",f)end
function c.svcStatus(a)a=a or{}if a.running then return"running"end
if a.unavailable then return"not loaded: "..
tostring(a.unavailable)end;if a.enabled==false then return"disabled"end;return"stopped"end
function c.svcToggle(b,a,e)local k=a.running and"stop"or"start"
local g=b and b[k]local h,f,l;if g then h,f,l=pcall(g,a.name)end;local i=h==true and f~=false and
f~=nil
local m=(not g and"rc unavailable")or(not h and
tostring(f))or tostring(l or"refused")local n,j=pcall(require,"kernel.log")
if n and j and j.info then
j.info(d,
(
i and((a.running and
"Stopped ")or"Started ")or("Could not "..k.." "))..
tostring(a.name).." from monitor by "..tostring(e or d)..
(i and""or(": "..m)))end;if i then return true end;return false,m end
function c.canAct(b,e,f,a)if(b or 0)>=3 then return true end
if a.user=="_kernel_"then return false end;if(b or 0)>=2 then
return(not a.display)or a.display==f end
return a.user~=nil and a.user==e end;return c