
return
function(a)local b=_G._TOS
a.ok("_TOS global exists",type(b)=="table")if type(b)~="table"then return end
a.ok("filesystem is up",type(b.fs)=="table")
a.ok("log is up",type(b.log)=="function"or type(b.log)=="table")local d=computer.freeMemory()
a.ok("free memory > 32K after boot ("..
math.floor(d/1024).."K)",d>32*1024)local f,c=pcall(require,"kernel.hal")
if f and type(c)=="table"and
c.freeMemory then local h,i=c.freeMemory(),0;for l=1,1000 do i=i+
# ("y"):rep(60+l%8)end
local j=computer.freeMemory()local k=c.freeMemory()
a.ok(string.format("free memory is read without the garbage (%dK, %dK littered, %dK)",h//1024,
j//1024,k//1024),j<
h-32*1024 and k>h-16*1024)end;local g,e=pcall(require,"component")
if g and e then local h=false;for i in e.list("gpu")do h=true
break end
if h then local i,j=pcall(require,"kernel.screen")
a.ok("screen module loaded",
i and type(j)=="table")else a.skip("seat binding","no GPU on this machine")end end
a.ok("uptime is positive",computer.uptime()>0)end