local W,X,Y,L,Z="Copied","Not found: ","clipboard","key_down","scroll"
local F=require("computer")local E=require("shell.panels.helpers")
local S=require("shell.panels.tabs")local M=require("shell.panels.dialogs")
local D=require("shell.panels.draw")local N=require("shell.panels.filebrowser")
local J=require("shell.panels.editor")local T=require("shell.panels.context")
local _=require("shell.panels.mouse")local aa=require("shell.panels.ui")
local ab=require("shell.panels.widgets")local O=require("shell.panels.apps")
local H=require("shell.panels.home")local P=require("shell.keys")
local I=require("shell.panels.selection")local G=require("shell.panels.textcol")
local K=require("kernel.clipboard")local U=nil;local function ac()if U==nil then local a,b=pcall(require,"shell.panels.desktop")U=
a and b or false end
return U or nil end;local V={}local Q
local function ad()if
Q~=nil then return Q or nil end;local a=_G._TOS
if not(a and
(a.powerIdleSec or a.screenBlankSec))then return nil end;local c,b=pcall(require,"kernel.power")Q=
(c and type(b)=="table")and b or false;return Q or nil end
local ae={[200]=true,[208]=true,[203]=true,[205]=true,[199]=true,[207]=true,[201]=true,[209]=true}
local function R()
if coroutine.isyieldable and coroutine.isyieldable()then
local a=package.loaded["kernel.process"]if a and a.promptWait then return a.promptWait()end;return
coroutine.yield()end;return F.pullSignal(0.1)end
function V.run(a,b)local f,c,d=a.D,a.T,a.F;local s,aH=a.K,a.E;local i,j=a.W,a.H;local h=a.KEYS;local aI=a.tier;local x=b.C
local k=b.exec;local ah=b.makeProgramEnv;local t=b.widgetDefs;a._lastInputAt=F.uptime()
a._blanked=nil;local function g()D.all(a,t)end;a.drawAll=g;local function o()D.topBar(a)end;local function ar()
D.rail(a)end;local function as()D.sumRail(a)end
local function at()D.fileList(a)end;local function y(aJ,aK)D.outRow(a,aJ,aK)end
local function au()D.outLines(a)end
local function ai()
if a.outLines and#a.outLines>0 then au()elseif a.lastOut then
D.outMessage(a,a.lastOut[1],a.lastOut[2])elseif H.isTiles(a)then local aJ=a.tabs[a.activeTab]local aK,aL,aM=H.hintText(a,aJ)
y(aK,a.T.dim)H.markToggle(a,a.OUT_ROW,aL,aM)else y(nil)end end;local function aj()D.cmdRow(a)end;local function z()D.statusBar(a,t)end;local function av(aJ)
D.viewTab(a,aJ)end;local function aw(aJ)D.editTab(a,aJ)end;local function ax()
D.menuDropdown(a)end;local function ay()D.contextMenu(a)end
a.widgetLine=function()
local aJ=F.uptime()if not a._wLine or aJ-a._wLineAt>=1 then
a._wLine,a._wLineAt=ab.line(a,t,"view"),aJ end;return a._wLine end;local function l(aJ)return S.close(a,aJ)end
local function A(aJ)return S.cycle(a,aJ)end;local function ak()return E.selPath(a)end
local function az(aJ,aK)return E.canRead(a,aJ,aK)end;local function al(aJ,aK)return E.canWrite(a,aJ,aK)end;local function u()return
E.refreshBrowser(a)end
local function am(aJ,aK)return J.openViewTab(a,aJ,aK)end;local function an()return T.open(a)end
local function B()local aL,aJ=ak()if not(aL and aJ)then
a.lastOut={"Nothing selected",c.warning}return end;if aJ.dir then
a.lastOut={aJ.name..
" is a folder: Enter opens it in the file list",c.warning}return end
if not az(aL)then return end
local aK={{" Viewing: "..aJ.name,c.title}}
local aM,aN,aO=E.readLinesCapped(d,aL,function(aP)aK[#aK+1]={aP,c.fg}end)if not aM then
a.lastOut={"Cannot read: "..aJ.name,c.error}return end;if aO then
aK[#aK+1]={string.format(E.VIEW_STOPPED,aN),c.warning}end;am(aK,aJ.name)end;local function C()return N.navigateUp(a)end;local function ao(aJ)
return N.navigateInto(a,aJ)end;local function aA()return N.doCopy(a)end;local function aB()return
N.doMove(a)end;local function aC()return N.doMkdir(a)end;local function aD()return
N.doDelete(a)end
local function af(aJ,aK,aL)return M.promptInput(a,aJ,aK,aL)end;local function ap(aJ)return M.promptSearch(a,aJ)end;local function aE(aJ)
return E.expandBuf(a,aJ)end;local function q()
return P.modDown(a.mods,"shift",F.uptime())end
local function m(aJ,aK,aL)return P.is(aJ,aK,aL,a.who,a.mods)end
local function v(aJ,aK,aL)return P.isQuit(aJ,aK,aL,a.who,a.mods)end;local function e()return a.displayIdx end;local function r(aJ)
a.lastOut={aJ..": "..K.describe(e()),c.dim}end
local function n(aJ)
local aK=a.cmdCursor or(#a.cmdline+1)
aJ=math.max(1,math.min(#a.cmdline+1,aJ))if q()then if not a.cmdSel then a.cmdSel=aK end
if a.cmdSel==aJ then a.cmdSel=nil end else a.cmdSel=nil end
a.cmdCursor=aJ end
local function p()local aJ,aL,aK=I.remove(a.cmdline,a.cmdSel,a.cmdCursor)
a.cmdline=aJ;a.cmdCursor=aK or a.cmdCursor;a.cmdSel=nil;return a.cmdCursor end
local function aF(aJ,aK)
if m("copy",aJ,aK)then local aL=I.text(a.cmdline,a.cmdSel,a.cmdCursor)if not
aL and a.cmdline~=""then aL=a.cmdline end
if not aL then local aM=(not
H.isTiles(a))and ak()or nil
if aM then
K.set(aM,e())a.lastOut={"Copied path: "..aM,c.dim}return 1 end;a.lastOut={"Nothing to copy",c.dim}return 1 end;K.set(aL,e())r(W)return 1 elseif m("cut",aJ,aK)then
local aL=I.text(a.cmdline,a.cmdSel,a.cmdCursor)
if aL then p()elseif a.cmdline~=""then aL=a.cmdline;a.cmdline,a.cmdCursor,a.cmdSel="",1,nil else
a.lastOut={"Nothing to cut",c.dim}return 1 end;K.set(aL,e())r("Cut")return 1 elseif m("paste",aJ,aK)then local aL=K.line(e())
if not aL or aL==
""then a.lastOut={"Clipboard empty",c.dim}return 1 end;local aM=p()a.cmdline,a.cmdCursor=I.insert(a.cmdline,aM,aL)if
K.count(e())>1 then
a.lastOut={"Pasted "..K.count(e()).." lines joined with spaces",c.warning}end;return 1 end;return nil end;local aq={exec=k,drawAll=g,widgetDefs=t,viewFile=B}local function w()return
require("shell.panels.menubar")end
local aG={menus=function()return D.menus(a)end,ownMenus=function()return
select(2,D.menuPlace(a))end,openMenu=function(aJ)D.menus(a,true)
w().open(a,aJ)end,menuExecute=function(aJ)
return select(2,w().choose(a,aJ,aq))end,ctxExecute=function(aJ)return T.execute(a,aJ,ah,k)end,openContextMenu=an,viewFile=B,navigateUp=C,navigateInto=ao,closeTab=l,drawFileListRow=function(aJ)
D.fileListRow(a,aJ)end,cmdColAt=function(aJ)return D.cmdIndexAt(a,aJ)end,exec=k}E.loadFiles(a,a.browser)
pcall(function()local aJ=E.scanMountedMedia(d)
if aJ then
local aK=string.format('%s: "%s" -> %s',aJ.desc,
aJ.label or"disk",aJ.mountPoint)if aJ.hint then aK=aK.."   "..aJ.hint end
a.lastOut={aK,c.highlight}end end)g()
local function ag(aJ)if aJ<=0 then return end;if a.suspendIdleDraw then return end
local aK=a.tabs[a.activeTab]
if not aK or aK.type=="shell"then
if aJ==1 then o()ai()aj()z()elseif aJ==2 then if H.isTiles(a,aK)then
g()else o()ar()at()as()ai()aj()z()end elseif aJ>=3 then g()end elseif aK.type=="view"or aK.type=="output"then o()av(aK)elseif
aK.type=="edit"then o()aw(aK)else local aL=O.need(aK.type)
if aL and aL.draw then o()aL.draw(a,aK)end end;if a.suspendIdleDraw then return end
if a.menuOpen or a.menuFocused then ax()end;if a.ctxOpen then ay()end end
do local aK=a.login or{}local aJ,aL=aK.startup,aK.notes or{}
aK.startup,aK.notes=nil,nil
if aL[1]then a.lastOut={table.concat(aL,"  "),c.warning}end;if aJ and aJ[1]then a.execLines(aJ)end;if
aL[1]or aJ and aJ[1]then ag(3)end end
while true do i,j=a.W,a.H;if a._exitTo then local a_=a._exitTo;a._exitTo=nil
if M.mayLeave(a)then return a_ end;g()end;local aN,aT,aM,aL,aU,aQ
if a._press then
aM,aL,aQ=P.press(a._press,a.who)a._press=nil;if aM then aN,aQ,a.mods=L,a.mods,aQ end end;if not aN then aN,aT,aM,aL,aU=R()end;local aK=0
do
local a_=
aN==L or aN=="key_up"or
aN=="touch"or aN=="drag"or aN=="drop"or aN==Z or aN==Y
if a_ then a._lastInputAt=F.uptime()if a._blanked then a._blanked=nil;g()
aN,aT,aM,aL,aU=nil,nil,nil,nil,nil end end end;local aW=false;if aN==L or aN=="key_up"then
aW=P.trackMods(a.mods,aN,aM,aL,F.uptime())end;local aX=a.outLines~=nil
local aY,aZ=a.outLines,a.lastOut;local aR=a.browser and a.browser.sel
local aV=a.browser and a.browser.scroll;local aJ=a.tabs[a.activeTab]
if a.suspendIdleDraw and
(

aN==L or aN=="touch"or aN=="drag"or aN=="drop"or aN==Z or aN==Y or aN=="tos_focus"or aN=="tos_monitor")then
a.suspendIdleDraw=nil end
if aN==L and not aW then
if aJ and aJ.carry then
aK=H.act(a,"key",{ch=aM,co=aL},aJ)elseif a.ctxOpen then local a_
aK,a_=w().contextKey(a,aM,aL,function(ba)return T.execute(a,ba.action,ah,k)end)if a_ then return a_ end elseif a.menuOpen or a.menuFocused then local a_
aK,a_=w().key(a,aM,aL,aq)if a_ then return a_ end else local a_=false
if H.isViewKey(a,aM,aL)then
if H.enabled(a)then
if aJ and(aJ.type==nil or
aJ.type=="shell")then
H.toggle(a,aJ)else
for ba,bb in ipairs(a.tabs)do if bb.type=="shell"then a.activeTab=ba;break end end end else A(1)end;aK=3;a_=true elseif aL==h.tabClose and
not(aJ and aJ.type=="shell")then
if aJ and aJ.type~="shell"then
if
aJ.type=="edit"and aJ.modified then f.fill(1,j,i,1," ",c.fg,c.bg)
f.set(1,j," Unsaved! [y]Close [n]Cancel",c.warning,c.bg)
while true do local bb,bc,ba=R()if bb==L and ba~=0 then
if ba==121 or ba==89 then l()break else break end end end else l()end;aK=3 end;a_=true elseif aL==h.menu then
if aJ and aJ.type~="shell"and
not select(2,D.menuPlace(a))then a.activeTab=1 end;a.menuFocused=true
a.menuIdx=math.min(a.menuIdx or 1,#D.menus(a,true))aK=3;a_=true elseif aL==h.quit then a.activeTab=1;g()
f.fill(1,a.OUT_ROW,i,1," ",c.fg,c.bg)
f.set(1,a.OUT_ROW,(" [1]Reboot [2]Shut down [3]Log out [4]CLI Mode ["..P.quitHint(a.who).."]Cancel"):sub(1,i),c.title,c.bg)
while true do local bb,bd,ba,bc=R()
if bb==L then
if ba==49 or ba==50 then local be,bf=E.canPowerOff(a)
if not be then
f.fill(1,a.OUT_ROW,i,1," ",c.fg,c.bg)f.set(1,a.OUT_ROW,bf:sub(1,i),c.error,c.bg)elseif not
M.mayLeave(a)then break else
if _G._TOS.audio then _G._TOS.audio.shutdown()end;if ba==49 then s.reboot()else s.shutdown()end;return"exit"end elseif(ba==51 or ba==52)and not M.mayLeave(a)then break elseif ba==51 then if
_G._TOS.audio then _G._TOS.audio.shutdown()end
E.logout(a)return"exit"elseif ba==52 then return"cli"elseif v(ba,bc,true)then a.lastOut=nil;break end end end;aK=3;a_=true end
if not a_ and aJ then local ba=a.lastOut;aJ.flash=nil
if aJ.type=="shell"then
local bb=H.isTiles(a,aJ)local bd=aF(aM,aL)local bc=nil
if not bd and q()and a.cmdline~=""then local bg=a.cmdCursor or(#
a.cmdline+1)
if aL==203 then
n(G.prevCol(a.cmdline,bg))bc=1 elseif aL==205 then n(G.nextCol(a.cmdline,bg))bc=1 elseif aL==199 then n(1)
bc=1 elseif aL==207 then n(#a.cmdline+1)bc=1 end end;local be,bf;if not bd and not bc and bb then
be,bf=H.handleKey(a,aJ,aM,aL,{exec=k})end
if bd then aK=bd elseif bc then aK=bc elseif be~=nil then
if bf=="exit"then return bf end;aK=be elseif aL==h.help then local bh={}local function bi(bj,bk)bh[#bh+1]={bj,bk}end
x.help({},bi)local bg=nil;for bk,bj in ipairs(a.tabs)do if bj.label=="Help"and bj.type=="view"then bg=bk
break end end;if
bg then a.tabs[bg].content=aE(bh)a.tabs[bg].offset=0
a.activeTab=bg else am(bh,"Help")end;aK=3 elseif not bb and aL==
h.viewFile then B()aK=3 elseif not bb and aL==h.copy then aA()aK=3 elseif
not bb and aL==h.move then aB()aK=3 elseif not bb and aL==h.mkdir then aC()aK=3 elseif not bb and aL==h.delete then aD()
aK=3 elseif aL==200 and not bb then
if a.browser.sel>1 then local aR=a.browser.sel
local aV=a.browser.scroll;a.browser.sel=aR-1;if a.browser.sel<=a.browser.scroll then a.browser.scroll=
a.browser.sel-1 end;if
a.browser.scroll==aV then D.fileListRow(a,aR)
D.fileListRow(a,a.browser.sel)aK=0 else aK=2 end else aK=0 end elseif aL==208 and not bb then
if a.browser.sel<#a.browser.files then
local aR=a.browser.sel;local aV=a.browser.scroll;a.browser.sel=aR+1;if a.browser.sel>a.browser.scroll+
a.LIST_H then
a.browser.scroll=a.browser.sel-a.LIST_H end
if a.browser.scroll==aV then
D.fileListRow(a,aR)D.fileListRow(a,a.browser.sel)aK=0 else aK=2 end else aK=0 end elseif aL==201 then
a.browser.sel=math.max(1,a.browser.sel-a.LIST_H)
a.browser.scroll=math.max(0,a.browser.scroll-a.LIST_H)aK=2 elseif aL==209 then
a.browser.sel=math.min(#a.browser.files,a.browser.sel+a.LIST_H)
a.browser.scroll=math.min(math.max(0,#a.browser.files-a.LIST_H),
a.browser.scroll+a.LIST_H)aK=2 elseif aL==203 then if a.cmdline~=""then
n(G.prevCol(a.cmdline,a.cmdCursor or(#a.cmdline+1)))aK=1 end elseif aL==205 then if a.cmdline~=""then
n(G.nextCol(a.cmdline,
a.cmdCursor or(#a.cmdline+1)))aK=1 end elseif aL==199 then if a.cmdline~=""then n(1)aK=1 else
a.browser.sel=1;a.browser.scroll=0;aK=2 end elseif aL==207 then if
a.cmdline~=""then n(#a.cmdline+1)aK=1 else
a.browser.sel=#a.browser.files
a.browser.scroll=math.max(0,#a.browser.files-a.LIST_H)aK=2 end elseif
aL==14 then local bg=a.cmdCursor or(#a.cmdline+1)
if a.cmdSel then p()aK=1 elseif
bg>1 then local bh=G.prevCol(a.cmdline,bg)a.cmdline=a.cmdline:sub(1,bh-1)..
a.cmdline:sub(bg)a.cmdCursor=bh;aK=1 elseif
a.cmdline==""and not bb then C()aK=3 end elseif aL==211 and a.cmdSel then p()aK=1 elseif aL==211 then
local bg=a.cmdCursor or(#a.cmdline+1)
if bg<=#a.cmdline then a.cmdline=a.cmdline:sub(1,bg-1)..
a.cmdline:sub(G.nextCol(a.cmdline,bg))aK=1 end elseif aL==28 then
if a.cmdline~=""then local bh=a.cmdline;a.cmdline=""a.cmdCursor=1;a.cmdHistIdx=0
a.cmdSel=nil;local bg=bh:lower()
local bj=

bg:find("trust setsecret",1,true)or
bg:find("trust generatesecret",1,true)or bg:find("trust key ",1,true)or bg:find("changepass ",1,true)or bg:find("usermod ",1,true)and bg:find(" pass",1,true)
if not bj then local bm=200
if#a.cmdHistory==0 or
a.cmdHistory[#a.cmdHistory]~=bh then
a.cmdHistory[#a.cmdHistory+1]=bh
if#a.cmdHistory>bm then table.remove(a.cmdHistory,1)end end end;a.outLines=nil
local bi=(bh:match("^(%S+)")or""):lower()local d=a.F
local function bk(bm)if bm==""or(x and x[bm])then return false end
if
E.mayHavePackages()then local bo,bn=pcall(require,"kernel.pkg")if bo and bn and bn.getCommand and
bn.getCommand(bm)then return true end end
if d and d.exists and d.join then for bo,bn in ipairs(E.SYSTEM_BIN_DIRS)do
if
d.exists(d.join(bn,bm..".lua"))or d.exists(d.join(bn,bm))then return true end end end;return false end
local function bl(bm)local bp,bn=pcall(require,"shell.panels.commands")local bo=
bp and bn and bn.entry and bn.entry(bm)return
type(bo)=="table"and bo.slow==true end;if bk(bi)or bl(bi)then
y("Running "..bi.."\226\128\166",c.dim)end;k(bh)else
local bg=a.browser.files[a.browser.sel]if bg then
if bg.name==".."then C()elseif bg.dir then ao(bg.name)else an()end end end;aK=3 elseif v(aM,aL,true)then a.cmdline=""a.cmdCursor=1;a.cmdSel=nil;if a.clipboard then a.clipboard=nil
a.lastOut={"Copy cancelled",c.dim}aK=3 else a.lastOut=nil;aK=1 end elseif
aM==16 and aL~=200 then
if a.cmdHistIdx==0 then a.cmdHistIdx=#a.cmdHistory elseif
a.cmdHistIdx>1 then a.cmdHistIdx=a.cmdHistIdx-1 end
if a.cmdHistIdx>0 then a.cmdline=a.cmdHistory[a.cmdHistIdx]end;a.cmdCursor=#a.cmdline+1;a.cmdSel=nil;aK=1 elseif aM==14 and aL~=14 then
if a.cmdHistIdx<#
a.cmdHistory then a.cmdHistIdx=a.cmdHistIdx+1
a.cmdline=a.cmdHistory[a.cmdHistIdx]else a.cmdHistIdx=0;a.cmdline=""end;a.cmdCursor=#a.cmdline+1;a.cmdSel=nil;aK=1 elseif
aL==15 and a.cmdline==""and H.enabled(a)then A(1)aK=3 elseif aL==15 then
local bh,bg=E.completeCmdlineIn(a,a.cmdline)if bh~=a.cmdline then a.cmdline=bh;a.cmdHistIdx=0 end;a.cmdCursor=#
a.cmdline+1;if#bg>1 then a.outLines=nil
a.lastOut={(#bg.." matches: "..
table.concat(bg,"  ")):sub(1,i),c.dim}end;aK=1 elseif G.typed(aM)then
local bg=
a.cmdSel and p()or(a.cmdCursor or(#a.cmdline+1))
a.cmdline,a.cmdCursor=I.insert(a.cmdline,bg,G.typed(aM))a.cmdHistIdx=0;aK=1 end elseif aJ.type=="view"or aJ.type=="output"then
local bb=aJ.content or{}local bc=j-2
local function bd(be)local bg=aJ.selCur or(aJ.offset+1)local bf=math.max(1,math.min(#bb,
bg+be))if not aJ.selAnchor then
aJ.selAnchor=bg end;aJ.selCur=bf
if bf<=aJ.offset then
aJ.offset=math.max(0,bf-1)elseif bf>aJ.offset+bc then aJ.offset=bf-bc end end
if v(aM,aL)or aM==113 then l()aK=3 elseif m("copy",aM,aL)then
local be=I.lines(bb,aJ.selAnchor,aJ.selCur)
if not be then be=I.lines(bb,aJ.offset+1,aJ.offset+1)end
if be then K.set(be,e())r(W)else a.lastOut={"Nothing to copy",c.dim}end;aK=3 elseif q()and aL==200 then bd(-1)aK=3 elseif q()and aL==208 then bd(1)aK=3 elseif

aL==200 or aL==208 or aL==201 or aL==209 or aL==199 or aL==207 then aJ.selAnchor,aJ.selCur=nil,nil
if aL==200 and
aJ.offset>0 then aJ.offset=aJ.offset-1;aK=1 elseif aL==208 and
aJ.offset+bc<#bb then aJ.offset=aJ.offset+1;aK=1 elseif aL==201 then
aJ.offset=math.max(0,aJ.offset-bc)aK=1 elseif aL==209 then
aJ.offset=math.min(math.max(0,#bb-bc),aJ.offset+bc)aK=1 elseif aL==199 then aJ.offset=0;aK=1 elseif aL==207 then aJ.offset=math.max(0,#bb-bc)
aK=1 else aK=1 end elseif aL==15 then A(1)aK=3 elseif aJ.live and(aM==114 or aM==82)then
J.refreshLiveTab(a,aJ)aJ.lastRefresh=F.uptime()aK=3 elseif aM==6 or aL==61 then local be,bg=aJ.searchTerm,nil;if
aM==6 or not be then be,bg=ap(be)end;if bg then be=nil end
local bf=aJ.offset+1
if be and be==aJ.searchTerm and aJ.foundAt==bf then bf=bf+1 end;if not bg then aJ.searchTerm,aJ.foundAt=be,nil end
for bh=0,be and#bb-1 or-1
do local bi=(bf-1+bh)%#bb+1;local bj=bb[bi]local bk=type(bj)=="table"and
bj[1]or tostring(bj)
if
bk:find(be,1,true)then aJ.offset,aJ.foundAt=bi-1,bi;if bi<bf then
a.lastOut={"No more below: on from the top",c.dim}end;break end end
if be and not aJ.foundAt then a.lastOut={X..be,c.warning}end;aK=3 end elseif aJ.type=="edit"then local bb=aJ.lines;local bf=j-2
local function bc()
aJ.curRow=math.max(1,math.min(#bb,aJ.curRow))
aJ.curCol=math.max(1,math.min(# (bb[aJ.curRow]or"")+1,aJ.curCol))if aJ.curRow<aJ.viewTop then aJ.viewTop=aJ.curRow end
if aJ.curRow>
aJ.viewTop+bf-1 then aJ.viewTop=aJ.curRow-bf+1 end end;local function bd()J.pushUndo(aJ)end;local bj=aJ.run;aJ.run=nil;local function bg()
if bj~="type"then bd()end;aJ.run="type"end;if aJ.suggest and aM~=15 then
aJ.hintSeen=true end;local be=nil
local bh={row=aJ.curRow,col=aJ.curCol}
if m("copy",aM,aL)then
local bk=I.extract(bb,aJ.selAnchor,bh)or{bb[aJ.curRow]}K.set(bk,e())r(W)be=1 elseif m("cut",aM,aL)then bd()
local bk=I.extract(bb,aJ.selAnchor,bh)
if bk then local bn,bl,bm=I.removeBlock(bb,aJ.selAnchor,bh)
aJ.curRow,aJ.curCol=bl,bm;aJ.selAnchor=nil else bk={bb[aJ.curRow]}if#bb>1 then
table.remove(bb,aJ.curRow)else bb[1]=""end end;K.set(bk,e())aJ.modified=true;bc()r("Cut")be=1 elseif m("paste",aM,aL)then
local bk=K.get(e())
if bk and#bk>0 then bd()
if aJ.selAnchor then
local bn,bl,bm=I.removeBlock(bb,aJ.selAnchor,bh)aJ.curRow,aJ.curCol=bl,bm;aJ.selAnchor=nil end
aJ.curRow,aJ.curCol=I.insertBlock(bb,aJ.curRow,aJ.curCol,bk)aJ.modified=true;bc()
a.lastOut={"Pasted "..#bk.." line(s)",c.dim}else a.lastOut={"Clipboard empty",c.dim}end;be=1 end;if ae[aL]then
if q()then if not aJ.selAnchor then
aJ.selAnchor={row=aJ.curRow,col=aJ.curCol}end else aJ.selAnchor=nil end end
local function bi(bk)local bl=G.cellOf(
bb[aJ.curRow]or"",aJ.curCol)aJ.curRow=math.max(1,math.min(
#bb,bk))
aJ.curCol=G.colOf(bb[aJ.curRow]or"",bl)bc()end
if be then aK=be elseif aL==200 then bi(aJ.curRow-1)aK=1 elseif aL==208 then
bi(aJ.curRow+1)aK=1 elseif aL==203 then if aJ.curCol>1 then
aJ.curCol=G.prevCol(bb[aJ.curRow],aJ.curCol)elseif aJ.curRow>1 then aJ.curRow=aJ.curRow-1
aJ.curCol=#bb[aJ.curRow]+1 end;bc()
aK=1 elseif aL==205 then
if aJ.curCol<=#bb[aJ.curRow]then
aJ.curCol=G.nextCol(bb[aJ.curRow],aJ.curCol)elseif aJ.curRow<#bb then aJ.curRow=aJ.curRow+1;aJ.curCol=1 end;bc()aK=1 elseif aL==199 then aJ.curCol=1;aK=1 elseif aL==207 then
aJ.curCol=#bb[aJ.curRow]+1;aK=1 elseif aL==201 then bi(aJ.curRow-bf)aK=1 elseif aL==209 then
bi(aJ.curRow+bf)aK=1 elseif(aL==14 or aL==211)and aJ.selAnchor then bd()
local bm,bk,bl=I.removeBlock(bb,aJ.selAnchor,{row=aJ.curRow,col=aJ.curCol})aJ.curRow,aJ.curCol=bk,bl;aJ.selAnchor=nil;aJ.modified=true;bc()aK=1 elseif aL==14 then
if
aJ.curCol>1 then bg()local bk=bb[aJ.curRow]local bl=G.prevCol(bk,aJ.curCol)bb[aJ.curRow]=bk:sub(1,
bl-1)..bk:sub(aJ.curCol)
aJ.curCol=bl;aJ.modified=true;aK=1 elseif aJ.curRow>1 then bd()
aJ.curCol=#bb[aJ.curRow-1]+1
bb[aJ.curRow-1]=bb[aJ.curRow-1]..bb[aJ.curRow]table.remove(bb,aJ.curRow)aJ.curRow=aJ.curRow-1
aJ.modified=true;bc()aK=1 end elseif aL==211 then local bk=bb[aJ.curRow]
if aJ.curCol<=#bk then bg()
bb[aJ.curRow]=
bk:sub(1,aJ.curCol-1)..bk:sub(G.nextCol(bk,aJ.curCol))aJ.modified=true;aK=1 elseif aJ.curRow<#bb then bd()
bb[aJ.curRow]=bk..bb[aJ.curRow+1]table.remove(bb,aJ.curRow+1)aJ.modified=true;aK=1 end elseif aL==28 then bd()aJ.run="type"local bn=bb[aJ.curRow]
local bm=bn:sub(1,aJ.curCol-1)local bo=bn:sub(aJ.curCol)bb[aJ.curRow]=bm
local bl=bm:match("^(%s*)")or""local bk=bm:match("^%s*(.-)%s*$")or""
if

bk:match("then$")or
bk:match("do$")or bk:match("repeat$")or
bk:match("else$")or bk:match("function%s*%(.*%)%s*$")or bk:match("{%s*$")then bl=bl.."  "end;table.insert(bb,aJ.curRow+1,bl..bo)
aJ.curRow=aJ.curRow+1;aJ.curCol=#bl+1;aJ.modified=true;bc()aK=1 elseif aL==15 then bg()
local bk=bb[aJ.curRow]
bb[aJ.curRow]=bk:sub(1,aJ.curCol-1).."  "..bk:sub(aJ.curCol)aJ.curCol=aJ.curCol+2;aJ.modified=true;aK=1 elseif v(aM,aL,true)then
if aJ.modified then
f.fill(1,j,i,1," ",c.fg,c.bg)
f.set(1,j," Save? [y]es [n]o [c]ancel",c.warning,c.bg)local bl,bk=nil,nil;repeat local aN,bm,aM=R()
if aN==L and aM and aM~=0 then bl,bk=aN,aM end until bl
if bl==L then
if bk==121 or bk==89 then
local bm=not aJ.path
if aJ.path then
local bn=(d.normalize and d.normalize(aJ.path))or aJ.path
if al(bn)then local bp,bo=J.saveTab(d,bn,aJ)
if bp then bm=true;u()else
E.fail(a,"Save failed: "..tostring(bo)..
" -- not closed, your text is still here",nil,"edit "..aJ.path)aJ.flash="NOT SAVED, not closed: "..tostring(bo)end end end;if bm then l()aK=3 else aK=1 end elseif bk==110 or bk==78 then l()aK=3 else aK=1 end end else l()aK=3 end elseif aM==15 and aJ.suggest then
if aJ.modified then aJ.flash="Save first (^S): "..
aJ.suggest.cmd.." reads the file from disk."aK=1 elseif
aJ.path then local bk,bl=aJ.path,aJ.suggest.cmd;l()
local bm,bn=pcall(require,"shell.open")
if bm then k(bl.." "..bn.quote(bk))end;aK=3 end elseif aM==19 then
if aJ.path then local bk=(d.normalize and d.normalize(aJ.path))or
aJ.path
if al(bk)then
local bm,bl=J.saveTab(d,bk,aJ)
if bm then aJ.path=bk;aJ.modified=false
a.lastOut={"Saved: "..aJ.label,c.highlight}u()else
E.fail(a,"Save failed: "..tostring(bl),nil,"edit "..aJ.path)aJ.flash="NOT SAVED: "..tostring(bl)end end elseif not aJ.path then a.lastOut={"No path set",c.error}end;aK=1 elseif aM==6 or aL==61 then local bk,bl=aJ.searchTerm,nil
if aM==6 or not bk then bk,bl=ap(bk)end
if bl then elseif bk and#bk>0 then aJ.searchTerm=bk;local bm=false
for bn=aJ.curRow,#bb do local bp=
bn==aJ.curRow and aJ.curCol+1 or 1
local bo=bb[bn]:find(bk,bp,true)if bo then aJ.curRow=bn;aJ.curCol=bo;bm=true;break end end;if not bm then
for bn=1,aJ.curRow do local bo=bb[bn]:find(bk,1,true)if bo then aJ.curRow=bn
aJ.curCol=bo;bm=true;break end end end;if not bm then a.lastOut={X..
bk,c.warning}end;bc()else
aJ.searchTerm=nil end;aK=1 elseif aM==7 then local bk=af("Go to line: ",8)if tonumber(bk)then
aJ.curRow,aJ.curCol=math.floor(tonumber(bk)),1;bc()elseif bk and bk~=""then
a.lastOut={"Not a line number: "..bk,c.warning}end
aK=1 elseif aM==8 then local bk=af("Find: ",40)
if bk and#bk>0 then
local bl=af("Replace with: ",40)
if bl then local bm=0;bd()local bn=true
for bo=1,#bb do
local bq,br,bp=pcall(J.replaceIn,bb[bo],bk,bl)if not bq then bn=false;break end;if bp>0 then bb[bo]=br;bm=bm+bp end end
if not bn then
a.lastOut={"Not replaced: not enough memory",c.error}aJ.lines=J.popUndo(aJ).lines;bb=aJ.lines elseif bm>0 then aJ.modified=true
a.lastOut={
"Replaced "..bm.." occurrence(s)",c.highlight}else a.lastOut={X..bk,c.warning}J.popUndo(aJ)end end end;aK=1 elseif aM==26 then
if aJ.undoStack and#aJ.undoStack>0 then
local bk=J.popUndo(aJ)aJ.lines=bk.lines;bb=aJ.lines;aJ.curRow=bk.row;aJ.curCol=bk.col
aJ.modified=true;bc()a.lastOut={"Undo",c.dim}else
a.lastOut={"Nothing to undo",c.dim}end;aK=1 elseif G.typed(aM)then
if aJ.selAnchor then bd()aJ.run="type"J.dropSelection(aJ)else bg()end
bb[aJ.curRow],aJ.curCol=I.insert(bb[aJ.curRow],aJ.curCol,G.typed(aM))aJ.modified=true;aK=1 end else local bb=O.need(aJ.type)
if
bb and bb.onPaste and m("paste",aM,aL)then aK=bb.onPaste(a,aJ,K.line(e())or"")elseif bb and bb.onKey then
local bd,bc=bb.onKey(a,aJ,{ch=aM,co=aL,exec=k})if bc then return bc end;aK=bd or 0 end end
if
(aJ.type=="edit"or aJ.type=="view")and
a.tabs[a.activeTab]==aJ and a.lastOut and a.lastOut~=ba then aJ.flash=aJ.flash or
a.lastOut[1]end end end elseif
aN=="touch"or aN=="drag"or aN=="drop"or aN==Z then if aJ then aJ.run=nil end;local ba,a_=_.handle(a,aG,aN,aT,aM,aL,aU)if a_ then
return a_ end;aK=ba or 0 elseif aN==Y and type(aM)=="string"then
if aJ and
aJ.type=="shell"then local ba=aM:gsub("[\r\n]+"," ")
local a_=a.cmdSel and p()or(a.cmdCursor or(
#a.cmdline+1))
a.cmdline=a.cmdline:sub(1,a_-1)..ba..a.cmdline:sub(a_)a.cmdCursor=a_+#ba;aK=1 elseif aJ and aJ.type=="edit"then
J.pastePlayer(aJ,aM)aK=1
aJ.viewTop=math.max(aJ.viewTop,aJ.curRow- (j-2)+1)else local a_=aJ and O.need(aJ.type)if a_ and a_.onPaste then
aK=a_.onPaste(a,aJ,(aM:gsub("[\r\n]+$",""):gsub("[\r\n]+"," ")))end end elseif aN=="tos_focus"then c=f.getTheme()a.T=c;aK=3
local a_=a.tabs and a.tabs[a.activeTab]
if a_ and a_.type=="program"then local ba=1
for bc,bb in ipairs(a.tabs)do if bb.type=="shell"or
bb.type==nil then ba=bc;break end end;a.activeTab=ba end elseif aN=="tos_monitor"then
local ba,a_=pcall(require,"shell.panels.monitorapp")
if ba and a_ then a.menuOpen=nil;a.menuFocused=false;a.ctxOpen=false;a_.open(a)aK=3 end elseif aN=="tos_interrupt"then if aJ and aJ.type=="shell"then
if a.cmdline~=""then a.cmdline=""
a.cmdCursor=1;a.cmdSel=nil;a.lastOut={"^C",c.dim}end;aK=1 end elseif aN==
"tos_disk_added"or aN=="tos_disk_removed"then if
E.announceDisk(a,d,
aN=="tos_disk_added"and"added"or"removed",aM,aL)then pcall(u)end;aK=3 elseif
aN=="component_added"or aN=="component_removed"then
if
aN=="component_added"and(
aL=="modem"or aL=="tunnel")and not(s.getNet and
s.getNet())then
a.lastOut={"A network card is in. It is used from the next `reboot` on.",c.highlight}end;aK=3 elseif aN=="screen_resized"then
local ba,a_=pcall(require,"shell.panels.state")
if ba and a_ and a_.recomputeLayout then pcall(a_.recomputeLayout,a)end;pcall(u)aK=3 end;if aQ then a.mods=aQ end
if
aX and a.outLines and a.browser and(
a.browser.sel~=aR or a.browser.scroll~=aV)then a.outLines=nil;if aK<2 then aK=2 end end
if
aY and a.outLines==aY and a.lastOut and a.lastOut~=aZ then a.outLines=nil;if aK<2 then aK=2 end end;if aX and not a.outLines and aK<2 then aK=2 end
ag(aK)do local a_=F.uptime()
if
a_- (a._lastSwapSweep or 0)>=1 then a._lastSwapSweep=a_;pcall(S.sweepCold,a)end end
do local a_=F.uptime()
if

a_- (
a._lastNotice or 0)>=1 and not a.suspendIdleDraw and not a.menuOpen and not a.ctxOpen then a._lastNotice=a_;local bb,ba=pcall(require,"kernel.notify")
if bb and type(ba)==
"table"then
if a._noticeSeen==nil then a._noticeSeen=ba.highWater()end;ba.sweep()local bd=ba.pending(a._noticeSeen)
local bc=ba.nextToShow(bd,a._noticeShownAt)
if bc then a._noticeSeen=bc.seq
local be,bf=pcall(M.dialog,a,{style=bc.style,title=bc.title,message=bc.message.."\n\nFrom: "..bc.from,buttons=bc.buttons,closeIf=function()return
ba.result(bc.id)~=nil end})if not(be and bf==nil)then
ba.settle(bc.id,be and bf or 1)end;a._noticeShownAt=F.uptime()
a._lastInputAt=a._noticeShownAt;a._blanked=nil;g()end end end end;local aP=ad()
if
aP and not a.suspendIdleDraw and not a.menuOpen and not a.ctxOpen and
aP.shouldBlank(F.uptime(),a._lastInputAt,a._blanked)then
a._blanked=true;pcall(f.fill,1,1,a.W,a.H," ",c.fg,0x000000)end;local aO=a.tabs[a.activeTab]
if a._blanked then elseif a.suspendIdleDraw then
local a_=_G._TOS and _G._TOS.kernel
if a_ and a_.isForeground then local ba,bb=pcall(a_.isForeground)if ba and bb then
a.suspendIdleDraw=nil;g()end end elseif a.menuFocused then elseif

aO and(aO.type==nil or aO.type=="shell")and not a.menuOpen and not a.ctxOpen then local a_=F.uptime()
if
a_- (a._lastStatusT or 0)>= ((aP and
aP.idleSeconds())or 1)then a._lastStatusT=a_;z()
if O.chipsChanged and O.chipsChanged(a)then o()end;if H.isTiles(a,aO)then H.drawHeader(a,aO)end end elseif aO and aO.type=="desktop"and not a.menuOpen and
not a.ctxOpen then local a_=F.uptime()
if a_-
(a._lastStatusT or 0)>=
((aP and aP.idleSeconds())or 1)then a._lastStatusT=a_;local ba=ac()if ba then
ba.drawHeader(a,aO)end end elseif
aO and aO.type=="view"and aO.live and not a.menuOpen and not a.ctxOpen then local a_=F.uptime()
if
a_- (aO.lastRefresh or
0)>= (aO.interval or 1)then aO.lastRefresh=a_;J.refreshLiveTab(a,aO)D.viewTab(a,aO)end elseif aO and not a.menuOpen and not a.ctxOpen then
local a_=O.get(aO.type)
if a_ and a_.tick then local ba=F.uptime()
if ba- (aO.lastRefresh or 0)>= (
aO.interval or 2)then aO.lastRefresh=ba
local bb=a_.tick(a,aO)if bb and bb>0 then ag(bb)end end end end;local aS=a._row
if



aS and aS.wide and aS.tab==aO and not a.menuFocused and not a.menuOpen and not a.ctxOpen and not a._blanked and not
a.suspendIdleDraw and F.uptime()- (a._wLineAt or 0)>= (
(aP and aP.idleSeconds())or 1)then aa.statusRow(a,aS.facts,aS.keys)end end end;return V