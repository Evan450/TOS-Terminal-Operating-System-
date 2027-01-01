local m=require("shell.panels.filebrowser")
local k=require("shell.panels.dialogs")local r=require("shell.panels.draw")
local n=require("shell.panels.widgets")local o=require("shell.panels.editor")
local j=require("shell.panels.helpers")local l=require("shell.keys")local p={}
local function q()
if coroutine.isyieldable and
coroutine.isyieldable()then
local a=package.loaded["kernel.process"]if a and a.promptWait then return a.promptWait()end;return
coroutine.yield()end;return require("computer").pullSignal(0.05)end
function p.execute(a,b,c)
local s=type(b)=="string"and b:match("^desk:(.+)$")
if s then a.menuOpen,a.menuFocused,a._overMenu=nil,false,true;return
select(2,require("shell.panels.home").act(a,s,{exec=c.exec}))end;local i=a.tabs[a.activeTab]if
i and i.type~=nil and i.type~="shell"then
for w,x in ipairs(a.tabs)do if x.type=="shell"then a.activeTab=w;break end end end;local d=a.T
local f=a.D;local h=a.K;local v=a.E;local g=a.W;local e=c.exec;local t=c.drawAll;local u=c.widgetDefs
a.menuOpen=nil;a.menuFocused=false;if type(b)=="string"then local w=b:match("^run:(.+)$")if w then
e(w)return nil end end
if b=="newfile"then
m.doNewFile(a)elseif b=="mkdir"then m.doMkdir(a)elseif b=="rename"then m.doRename(a)elseif b=="delete"then
m.doDelete(a)elseif b=="refresh"then j.refreshBrowser(a)elseif b=="viewfile"then c.viewFile()elseif
b=="editfile"then local x,w=j.selPath(a)
if not(x and w)then
a.lastOut={"Nothing selected",d.warning}elseif w.dir then
a.lastOut={w.name.." is a folder: Enter opens it in the file list",d.warning}else o.openEditTab(a,x)end elseif b=="logout"then if not k.mayLeave(a)then return nil end;j.logout(a)return
"exit"elseif b=="quit"then t()f.fill(1,a.OUT_ROW,g,1," ",d.fg,d.bg)
f.set(1,a.OUT_ROW,(
" [1]Reboot [2]Shut down [3]Log out [4]CLI Mode ["..l.quitHint(a.who).."]Cancel"):sub(1,g),d.title,d.bg)
while true do local x,z,w,y=q()
if x=="key_down"then
if w==49 or w==50 then local A,B=j.canPowerOff(a)
if not A then
f.fill(1,a.OUT_ROW,g,1," ",d.fg,d.bg)f.set(1,a.OUT_ROW,B:sub(1,g),d.error,d.bg)elseif not
k.mayLeave(a)then return nil elseif w==49 then h.reboot()return"exit"else h.shutdown()return"exit"end elseif(w==51 or w==52)and not k.mayLeave(a)then return nil elseif w==51 then
j.logout(a)return"exit"elseif w==52 then return"cli"elseif l.isQuit(w,y,true,a.who)then a.lastOut=nil;return nil end end end elseif b=="lua"then e("lua")elseif b=="verify"then e("verify")elseif b=="flash"then
local w=k.promptInput(a,"Flash file: ",60)
if w and#w>0 then e("flash "..j.quoteWord(w))end elseif b=="ps"then e("ps")elseif b=="mem"then e("mem")elseif b=="hw"then e("hw")elseif b=="df"then e("df")elseif b=="log"then
e("log")elseif b=="reboot"then local w,x=j.canPowerOff(a)if not w then a.lastOut={x,d.error}elseif
k.mayLeave(a)then h.reboot()end elseif b=="shutdown"then
local w,x=j.canPowerOff(a)
if not w then a.lastOut={x,d.error}elseif k.mayLeave(a)then h.shutdown()end elseif b=="help"then e("help")elseif b=="man"then e("man")elseif b=="tutorial"then e("tutorial")elseif
b=="about"then e("about")elseif b=="keyhelp"then local y=d.title or d.highlight
local x=d.highlight or d.title;local z=d.fg;local F,B=pcall(require,"shell.panels.home")local C=F and B and
B.enabled(a)
local D=C and B.viewKeyLabel(a)or"F2"
local G=(F and B)and B.cycleKeyLabel(a)or"F2"
local function A(b)local I,l=pcall(require,"shell.keys")
if not(I and l)then return"?"end;local H=l.label(b,a.who)return(H~="")and H or"?"end;local E={{" TOS Keyboard Shortcuts",y},{"",z}}local function w(H,I)E[
#E+1]={H,I or z}end
if C then w(" Home",y)
w("   "..D..
string.rep(" ",math.max(1,
17-#D)).."Flip the view: tiles / files",x)
w("   Up/Down/Left/Rt  Move the selection in whichever view is up")
w("   Enter            Open the selection, or run the typed command")
w("   Alt+1-9          Quick-launch a tile on this page")
w("   PgUp / PgDn      Page the tiles / the file list")
w("   F3               What a tile can do: open, move, name, hide")
w("   F6 F7 F8         Move a tile, make a shortcut, hide a tile")
w("   "..G..
string.rep(" ",math.max(1,17-#G)).."Next tab (on an empty command line)",x)w("")
w(" The prompt is always there, in both views. Anything you type")
w(" goes to it — which is why quick-launch is Alt+1-9 and history")
w(" is ^P / ^N rather than the arrows.",d.dim or z)else w(" File browser",y)
w("   Up / Down        Move selection")w("   PgUp / PgDn      Page up / down")
w("   Home / End       Jump to first / last")
w("   Enter            Open folder / run typed command")
w("   Backspace        Go up a directory (empty command line)")end;w("")
w(" The Actions tab (F9, Help, Find an Action)",y)w("   Letters          Search what can be done")
w("   Left / Right     The next subject, or the one before")
w("   Enter            Do it: a box asks for what it needs")w("")w(" Function keys",y)if C then
w(" (F3 and F5 to F8 as here while the file list is up)",d.dim or z)end
w("   F1   Help            "..D..
"   ".. (
C and"Flip view (tiles/files)"or"Next pane / tab"),x)w("   F3   View file       F4   Close tab",x)
w("   F5   Copy a FILE      F6   Move a FILE",x)w("   F7   New directory   F8   Delete",x)
w("   F9   Menu bar        F10  Power menu (reboot/off/logout)",x)w("")
w(" Menus (F9): every tab has its own, then the general ones",y)w("   Arrows           Choose. Enter does it")
w("   A letter         Goes to the entry that begins with it, and does")
w("                    it when it is the only one")
w("   Grey, or in ( )  Cannot be used now. The last row says why, and")
w("                    otherwise what to type for the same")w("")w(" Command line",y)
w("   Type a command, then Enter to run it.")if C then w("   Ctrl+P / Ctrl+N   Recall command history")else
w("   Up / Down         Recall command history")end
w("   Tab               Auto-complete")
w("   Ctrl+Q            Close menu / cancel prompt")w("")w(" Selecting and the clipboard",y)
w("   Shift + arrows   Select text (prompt, editor)")
w("   Shift + Up/Down  Select lines in a view buffer")
w("   "..
A("copy")..
string.rep(" ",math.max(1,17-#A("copy"))).."Copy the selection",x)
w("   "..
A("cut")..
string.rep(" ",math.max(1,17-#A("cut"))).."Cut the selection",x)
w("   "..A("paste")..
string.rep(" ",math.max(1,17-#A("paste"))).."Paste",x)
w("   With nothing selected, copy and cut take the whole line.")
w("   With the mouse driver, click and drag selects.")w("")
w("   Copy is Ctrl+Insert, not Ctrl+C: the kernel takes Ctrl+C to")
w("   interrupt the running program (twice stops it), so the key")
w("   itself reaches nobody. DOS moved copy for the same reason.",d.dim or z)
w("   F5 and F6 in the file list are a separate FILE clipboard:")
w("   they mark and copy files, not text.",d.dim or z)w("")w(" Editor / viewer",y)
w("   Ctrl+S  Save     Ctrl+F  Find     "..
A("quit"):gsub(" /.*","").."  Close",x)w("   Ctrl+Z  Undo     F3      Next match",x)
w("   Ctrl+G  Go to a line             Ctrl+H  Replace all",x)w("   Tab, in the viewer, goes to the next tab.")
w("")
w(" Tip: type 'help' for commands, or 'man <topic>' for detail.",d.dim or z)o.openViewTab(a,E,"Keyboard")elseif b=="statusbar_cfg"then
local w={"memory","disk","clock","user","uptime"}
for A,B in pairs(u)do local C=false
for B,D in ipairs(w)do if D==A then C=true;break end end;if not C then w[#w+1]=A end end;local z=n.getWidgetList(a)local x={}for B,A in ipairs(z)do x[A]=true end
local y=1
while true do f.fill(1,a.OUT_ROW,g,1," ",d.fg,d.bg)local A={}
for G,F in ipairs(w)do local H=
x[F]and"[x]"or"[ ]"if G==y then A[#A+1]=">"..H..F else
A[#A+1]=" "..H..F end end
f.set(1,a.OUT_ROW,table.concat(A," "):sub(1,g),d.title,d.bg)local D,E,C,B=q()
if D=="touch"and type(a._mouseLib)=="table"and B==
a.OUT_ROW then local F=1
for H,G in ipairs(w)do local I=4+#G;if C>=F and C<F+I then
y=H;x[G]=not x[G]break end;F=F+I+1 end elseif D=="key_down"then
if B==203 then y=math.max(1,y-1)elseif B==205 then y=math.min(#w,y+1)elseif
B==28 then local F=w[y]x[F]=not x[F]elseif l.isQuit(C,B,true,a.who)then local F={}for E,G in ipairs(w)do if x[G]then
F[#F+1]=G end end
a.lastOut=n.setWidgetList(a,F)break end end end end;return nil end;return p