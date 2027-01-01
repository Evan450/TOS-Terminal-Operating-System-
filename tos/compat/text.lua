local b={}
function b.trim(a)local d,c=a:find("%S"),#a;if not d then return""end
while a:find("^%s",c)do c=c-1 end;return a:sub(d,c)end
function b.wrap(a,c)c=c or 80;local d={}local e=1
while e do local h=a:find("\n",e,true)
local j=h and h-1 or#a;local f,g="",{}
local function i()if#g==0 then return end;local k=table.concat(g)g={}if f==""then f=k elseif
#f+1+#k<=c then f=f.." "..k else d[#d+1]=f;f=k end end
for k=e,j,400 do local l=a:sub(k,math.min(k+399,j))local m=1;while m<=#l do
local n,o=l:find("%S+",m)if n~=m then i()end;if not n then break end;g[#g+1]=l:sub(n,o)
if o<#l then i()end;m=o+1 end end;i()d[#d+1]=f;e=h and h+1 end;return d end;function b.padRight(a,c)local d=#a;if d>=c then return a end
return a..string.rep(" ",c-d)end
function b.padLeft(a,c)local d=#a
if d>=c then return a end;return string.rep(" ",c-d)..a end
function b.detab(c,a)a=a or 8;local e=0;local d={}
for f=1,#c do local g=c:sub(f,f)
if g=="\t"then local h=a- (e%a)
d[#d+1]=string.rep(" ",h)e=e+h elseif g=="\n"then d[#d+1]=g;e=0 else d[#d+1]=g;e=e+1 end end;return table.concat(d)end
function b.tokenize(a)local d={}local c=1;local e=#a
while c<=e do local g=a:match("^%s+",c)if g then c=c+#g end;if c>e then
break end;local f=a:sub(c,c)
if f=='"'or f=="'"then local i=f;c=c+1;local h={}while c<=e do
local j=a:sub(c,c)
if j=="\\"and c<e then c=c+1;h[#h+1]=a:sub(c,c)elseif j==i then break else h[#h+1]=j end;c=c+1 end
d[#d+1]=table.concat(h)c=c+1 else local h=a:match("^[^%s'\"]+",c)
if h then d[#d+1]=h;c=c+#h else c=c+1 end end end;return d end;return b