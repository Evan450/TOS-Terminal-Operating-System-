local h=require("computer")local i={}
local function j()local b,a=pcall(h.totalMemory)return
(b and
type(a)=="number")and math.floor(a/1024)or nil end
local function k()local b,a=pcall(require,"kernel.bootcfg")
local c=_G._TOS and _G._TOS.bootcfg;if b and a and a.ui then return a.ui(c,j())end;return"home"end
local function l(a)local b=a.login.cwd
if b and a.F.isDirectory(b)then a.cwd=b end
return
{K=a.K,E=a.E,P=a.P,F=a.F,D=a.D,U=a.U,SC=a.SC,NM=a.NM,cwd=a.cwd,who=a.who,W=a.W,H=a.H,st=a.st,uiSplit=k()=="split",displayIdx=a.displayIdx,login=a.login,autoCLI=a.autoCLI,tuiFailed=a.tuiFailed}end
local function m(a)local b=a.D;local e,d=pcall(require,"shell.cli")
if not e then
b.clear(b.c("bg"))
b.set(1,2,"CLI unavailable: "..tostring(d),b.c("error"),b.c("bg"))
b.set(1,3,"Reboot and hold S at POST for Safe Mode.",b.c("warning"),b.c("bg"))h.pullSignal(5)return"logout"end;local f=l(a)a.tuiFailed=nil;return d.run(f)end
local function n(a)
local b,d=a.D,require("shell.login").roomKeeper()local e,c=pcall(require,"shell.panels")
if e then
local g,f=pcall(c.run,l(a))c=nil;d()if g then return f end;if not
tostring(f):find("not enough memory",1,true)then error(f,0)end
a.tuiFailed="The full interface ran out of memory and was closed."return nil else b.clear(b.c("bg"))
b.set(1,2,"WARNING: TUI unavailable ("..tostring(c)..")",b.c("error"),b.c("bg"))
b.set(1,3,"Falling back to the command line.",b.c("warning"),b.c("bg"))h.pullSignal(2)
a.tuiFailed="The full interface could not start: "..tostring(c)return nil end end
function i.run(a,b)local f,g=a.getProc(),a.getUsers()
local q,s=a.getSecureFS()or a.getFS(),a.getDisplay()
local d={K=a,st=b,E=a.getEvent(),P=f,F=q,D=s,U=g,SC=a.getConfig(),NM=a.getNet(),displayIdx=
a.getDisplayIdx and a.getDisplayIdx()or nil}d.W,d.H=s.getSize()
local o=g and b and g.getSession(b)or{user="root"}
local t,r=o.user,o.user~="root"and o.home or"/home/"..o.user;local u=q.exists(r)and r or"/"
do
local A,z=pcall(require,"kernel.env")if
A and type(z)=="table"and z.write and f and f.current then
z.write(f.current(),"HOME",t=="root"and"/root"or r)end end;local e={notes={}}local v=_G._TOS and _G._TOS.profile
local w,c=pcall(function()return
v.load(g.getSession(b))end)
if w and type(c)=="table"then e.prompt,e.startup=c.prompt,c.startup
if c.cwd and
q.isDirectory(c.cwd)then u=c.cwd elseif c.cwd then e.notes[1]="Your profile starts in "..
c.cwd..", which is not there."end;local z,A=pcall(require,"kernel.env")for B,C in
pairs(z and c.env or{})do A.write(f.current(),B,C)end;if
_G._TOS.pkgDispatchDisabled and# (c.startup or{})>0 then
e.startup=nil
table.insert(e.notes,"Safe Mode: your startup commands were not run.")end end;d.who,d.cwd,d.login=t,u,e;local x,y=k()
local p=(x=="cli")and"cli"or"tui"if p=="cli"and y=="auto"then
local z,A=pcall(require,"kernel.bootcfg")
d.autoCLI={haveKB=j(),needKB=z and A.PANELS_MIN_KB or nil}end;for z=1,64 do local A
if
p=="cli"then A=m(d)if A=="tui"then p="tui"else return end else A=n(d)if A=="cli"or A==nil then
p="cli"else return end end end end;return i