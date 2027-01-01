local d={}
function d.behind()local b=package.loaded["kernel.process"]local a=
b and b.current and b.current()if not
(a and a.background and a.display)then return false end
local c=b.getForeground(a.display)return c~=nil and c~=a.pid end
local f={set=true,fill=true,copy=true,bitblt=true,bind=true,setForeground="getForeground",setBackground="getBackground",setPaletteColor="getPaletteColor",setDepth="getDepth",setResolution="getResolution",setViewport="getViewport",setActiveBuffer="getActiveBuffer"}local e=setmetatable({},{__mode="k"})
function d.over(a)
if type(a)~="table"then return a end;local b=e[a]if b then return b end;b=setmetatable({},{__index=a})for c,g in pairs(a)do
b[c]=g end
for c,g in pairs(f)do local h=a[c]if h then
b[c]=function(...)
if not d.behind()then return h(...)end;if g==true then return true end;return a[g](...)end end end;e[a]=b;return b end;return d