local k=require("computer")
local function j(a)
local b=package.loaded["kernel.process"]if b and b.nextInput then return b.nextInput(a)end;return
k.pullSignal(a)end;local g={}local h="/etc/.tutorial_done"local l=".tutorial_done"
function g.markerFor(a)if type(a)~="table"then return
nil end
if a.isGuest or a.user=="guest"then return nil end;local b=a.home
if type(b)~="string"or b==""or b=="/"then return nil end;return(b:gsub("/+$","")).."/"..l end
local i={{title="Welcome to TOS",minTier=0,lines={"","Welcome to TOS v"..
tostring(_G._TOS and _G._TOS.version or"?").."!","","TOS is a Terminal Operating System for OpenComputers.","It features a tabbed file browser, built-in editor,","networking, and more.","","This tutorial will walk you through the basics.","Let's get started!"}},{title="Navigation Basics",minTier=0,lines={"","The screen layout (top to bottom):","","  Top row       - menus, then the open tabs","  Path bar      - current directory","  File list     - files and folders","  Output line   - command results","  Command prompt - type commands here","  Status bar    - system info at the bottom","","Use arrow keys to browse files.","Press Enter for a context menu.","Type commands at the prompt like a terminal.","Press F1 anytime for command help."}},{title="Essential Commands",minTier=0,lines={"","File operations:","  ls  cd  cat  mkdir  cp  mv  rm","","Open the built-in editor (admins):","  edit <file>","","Get help:","  help      or press F1","  actions   find what can be done, in words","","These work just like a standard terminal."}},{title="Home: two views, one prompt",minTier=0,lines={"","  F2       - Flip the view: tiles / files","","Home is ONE tab. The tile grid and the file","list are two ways of looking at it, and the","prompt sits on the same row in both -- so it","is never somewhere else, and what you run","prints where the last thing printed.","","  Arrows   - Move the selection, either view","  Enter    - Open it (or run what you typed)","  Alt+1-9  - Launch a tile by its number","","Anything you type goes to the prompt, which","is why quick-launch is Alt+1-9 and history","is Ctrl+P / Ctrl+N."}},{title="Tabs & Multitasking",minTier=0,lines={"","  F2       - Back to Home from another tab","  Tab      - Next tab (on an empty prompt)","  F4       - Close the current tab","  Ctrl+T   - System Monitor: switch, stop programs","  tui, cli - The full interface, the command line","","The editor opens in its own tab so you can","switch back and forth between files and code.","","  ps       - Show running processes"}},{title="Editor",minTier=0,lines={"","The built-in editor supports:","","  Ctrl+S           Save","  Ctrl+Q           Close","  Ctrl+F           Find","  Ctrl+H           Find & replace","  Ctrl+Z           Undo","  Ctrl+Insert      Copy the line","  Ctrl+X, Ctrl+V   Cut, paste"}},{title="Your Account",minTier=1,lines={"","  whoami   - Shows your username","  passwd   - Changes your password","","Your home directory is /home/<username>","","Permissions:","  Read:   /public","  Write:  /home/<you>, /public, /tmp"}},{title="Administration",minTier=2,lines={"","User management:","  useradd  userdel  usermod","","Services & scheduling:","  service  - Manage startup services in /etc/rc.d/","  cron     - Manage scheduled tasks","","System control:","  shutdown   reboot   flash (write BIOS to EEPROM)"}},{title="Networking & Security",minTier=2,lines={"","Zero-trust model: peers start UNKNOWN and","must be elevated to TRUSTED before data flows.","","  net    - Show network status","  net scan - Look for other machines","  chat   - Messaging","  rsh    - Run Lua on a TRUSTED peer","  scp    - Secure file transfer","","All comms are encrypted between TRUSTED peers."}},{title="System Internals",minTier=3,lines={"","  verify     - Check system file integrity","  log        - Show kernel log","  component <type> [method]","             - Call any OC component directly","  compat     - Show OpenOS compatibility status","","Startup scripts:  /etc/rc.d/","Scheduled tasks:  /etc/cron.dat","","  deploy     - Copy TOS to another disk"}},{title="Pipes & Extras",minTier=0,lines={"","Piping and redirection:","  cmd1 | cmd2    - Pipe output between commands","  cmd > file     - Redirect output to file","  cmd >> file    - Append output to file","","Peripherals:","  redstone   robot   inventory   tape","","  env        - View environment variables"}},{title="Ready!",minTier=0,lines={"","You're ready to use TOS!","","Remember:","  Press F1 anytime for command help.","","  Run 'tutorial' to see this again -- it won't","  interrupt you a second time on its own.","","Press Enter to begin."}}}
function g.shouldShow(b,a)if not(b and b.exists)then return false end;if a and
a.user=="kiosk"then return false end;local c=g.markerFor(a)if not c then return not
b.exists(h,a)end
if b.exists(c,a)then return false end
if a.user=="root"and b.exists(h,a)then return false end;return true end
function g.run(a)local c=a.D;local s=a.F;local t=a.U;local u=a.st;local p=a.W or 80;local m=a.H or 25;local v=0
local q=nil;local w=nil;if t and u then local C=t.getSession(u)
if C then v=C.tier or 0;q=C;w=C end end
local x=g.markerFor(w)or h
local function y()local C,D
if q then C,D=s.writeFile(x,"1",q)else C,D=s.writeFile(x,"1")end;if not C then
pcall(function()local E=require("kernel.log")
if E and E.warn then E.warn("tutorial","markDone failed: "..
tostring(D))end end)end
return C,D end;local d={}
for C=1,#i do if v>=i[C].minTier then d[#d+1]=i[C]end end;if#d==0 then pcall(y)return end;local function z()pcall(y)end
local function A(C,D)
if#C<=D then return{C}end;local E={}
while#C>D do local F=D;local G=false;for H=D,math.max(1,D-20),-1 do if C:sub(H,H)==" "then F=H-1;G=true
break end end
E[#E+1]=C:sub(1,F)C=C:sub(F+ (G and 2 or 1))end;if#C>0 then E[#E+1]=C end;return E end;local e=math.min(p-2,60)local n=math.min(m-2,20)local B=n-4;local r={}
for D,C in
ipairs(d)do local E
for D,F in ipairs(C.lines)do
for D,G in ipairs(A(F,e-4))do if not E or#E.lines==B then
E={title=C.title,lines={}}r[#r+1]=E end
if G~=""or#E.lines>0 or
m>=25 then E.lines[#E.lines+1]=G end end end end;d=r;local o=#d;local b=1
local function f()local C=c.getTheme()local I=d[b]
local E=math.floor((p-e)/2)+1;local G=math.floor((m-n)/2)+1;c.clear(C.bg)
c.dbox(E,G,e,n,I.title,{bg=C.panel_bg,border=C.border,title=C.title})local J=E+2;local K=G+2;for M,N in ipairs(I.lines)do
c.set(J,K+ (M-1),N,C.fg,C.panel_bg)end;local F=e-4
local H=require("shell.quitkey").hint()local D
if F>=44 then D=b..
"/"..o.." Enter:next Bksp:prev "..H..":skip"elseif F>=28 then
D=b.."/"..o..
" Ent/Bksp:nav "..H..":skip"else D=b.."/"..o.." Ent/Bk/"..H end;if#D>F then D=D:sub(1,F)end
local L=E+math.floor((e-#D)/2)
c.set(math.max(E+1,L),G+n-1,D,C.dim,C.panel_bg)end;f()
while true do local D,F,E,C=j(0.5)
if D=="key_down"then
if
require("shell.quitkey").is(E,C,false)then local G=c.getTheme()local H="Skip tutorial? [y/N]"
local J=math.max(1,math.floor((p-#H)/2))c.set(J,m,H,G.warning or G.fg,G.bg)local I=false
repeat
local L,F,K=j(10)if L=="key_down"then if K==121 or K==89 then I=true;break elseif K~=0 then break end elseif L==
nil then break end until false;if I then z()return else f()end end;if C==28 or C==208 then if b>=o then z()return end;b=b+1;f()elseif C==14 or C==200 then if b>1 then b=b-1
f()end end elseif D==
"tos_focus"then f()end end end;return g