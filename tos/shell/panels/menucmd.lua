local c,d="rename","shell.panels.draw"
return
function(e,f,b,a)local g=e.T
local h=(b[1]or"list"):lower()local o=false;for r=2,#b do
if b[r]=="--system"then o=true;table.remove(b,r)e.curRest=nil;break end end
local q=
(e.who=="root")and"/root"or("/home/".. (e.who or""))
local i=o and"/etc/menu.cfg"or(q.."/.menu.cfg")
local function j()local r,s=f.loadOwnList(e,i)if not r then
a("Nothing changed: "..i..": "..
s..". 'menu reset' starts it over.",g.error)end;return r end;local function k(r)return f.saveOwnList(e,i,r,a)end;local function l()
local s,r=pcall(require,d)
if s and r and r.buildMenuDefs then e.menuDefs=r.buildMenuDefs(e)end end
local function m(r,s,t)
local y,w=pcall(require,d)
if not y or not w or not w.buildMenuDefs then return r,s end;local x,v,u=tostring(r):lower(),nil,nil
for A,z in
ipairs(w.buildMenuDefs(e,o))do if z.label:lower()==x then v=v or z.label end;for A,B in
ipairs(z.items)do
if B.label and B.label:lower()==x then u=u or B.label end end end;if s then u=nil end;if v and(t or not u)then return v,true end
return u,false end;local function n(r,s)
a("There is no "..s..
" '"..tostring(r).."' on the bar ('menu show').",g.error)end
local function p(r)
if r.remove then return"remove "..

tostring(r.remove).. (r.menu==true and" (whole menu)"or"")end;if r.rename then return
"rename "..tostring(r.rename).." -> "..tostring(r.to)end;if r.move then return

"move "..tostring(r.move).." -> "..tostring(r.menu)end
if r.menu and
not r.cmd then return"new menu "..tostring(r.menu)end;return
string.format("[%s] %s -> %s",r.menu or"Tools",r.add or r.label or"?",r.cmd or"?")end
if h=="list"or h=="ls"then local r=j()if not r then return end
if#r==0 then
a("No menu edits in "..i..".",g.dim)
a("Add one:  menu add <label> <command...> [in <Menu>]",g.dim)
a("Machine-wide instead of just you:  menu add ... --system",g.dim)return end;a("Menu edits ("..i.."):",g.title)for s,t in ipairs(r)do
a(string.format("  %d. %s",s,p(t)),g.fg)end elseif h=="show"then local s,r=pcall(require,d)if
not s or not r or not r.buildMenuDefs then
a("Menu system unavailable.",g.error)return end
for u,t in
ipairs(r.buildMenuDefs(e))do a(t.label,g.title)
for u,v in ipairs(t.items)do if v.sep then a("    ---",g.dim)else
a(string.format("    %-20s %s",v.label,(
v.action or""):match("^run:(.+)$")or(v.action or"")),g.fg)end end end
a("Change it with: menu add|remove|rename|move  (add --system for everyone)",g.dim)elseif h==c or h=="move"then local r,s=b[2],b[3]if not(r and s)then
a("Usage: menu "..
h.." <name> <".. (
h==c and"new name"or"Menu")..">",g.dim)return end
if h==c then
r=m(r,false,true)if not r then n(b[2],"menu or item")return end
if
#s==0 or#s>24 then a("A name is 1 to 24 characters.",g.error)return end else local u;r,u=m(r)if not r or u then n(b[2],"item")return end
s=m(s,true)if not s then n(b[3],"menu")return end end;local t=j()if not t then return end
t[#t+1]=(h==c)and{rename=r,to=s}or{move=r,menu=s}
if k(t)then l()a("Saved. "..p(t[#t]),g.highlight)end elseif h=="hide"then local s=b[2]if not s then
a("Usage: menu hide <item or Menu name>",g.dim)
a("Hides a built-in entry. 'menu reset' brings everything back.",g.dim)return end;local t,u=m(s,
b[3]=="menu")if not t then
n(s,b[3]=="menu"and"menu"or"menu or item")return end;local r=j()if not r then return end
r[#r+1]={remove=t,menu=u or nil}if k(r)then l()
a("Hidden: "..
t.. (u and" (the whole menu)"or""),g.highlight)end elseif h=="reset"then if k({})then l()
a("Menu reset to the built-in bar ("..i..
" cleared).",g.highlight)end elseif h=="add"then local s=b[2]
if
not s or not b[3]then
a("Usage: menu add <label> <command...> [in <Menu>]",g.dim)
a("  e.g. menu add Tetris tetris   |   menu add Disk df in System",g.dim)return end;local r=f.lineArg(e,b,3)local t=r:match("%s+in%s+(%S+)%s*$")if t then
r=r:gsub("%s+in%s+%S+%s*$","")end;if#s>24 then
a("Label too long (max 24).",g.error)return end;if#r==0 or#r>200 then
a("Command empty or too long.",g.error)return end;local u=j()if not u then return end;u[#u+1]={label=s,cmd=r,menu=t or
"Tools"}
if k(u)then l()
local v=m(t or"Tools",true)
a(string.format("Added '%s' -> %s  (menu: %s)",s,r,v or"Custom"),g.highlight)if not v then
a("There is no menu '".. (t or"Tools").."' on the bar.",g.warning)end end elseif h=="remove"or h=="rm"or h=="del"then local s=tonumber(b[2])
local r=j()if not r then return end;if not s or not r[s]then
a("Usage: menu remove <#>   (see 'menu list')",g.error)return end
local t=table.remove(r,s)
if k(r)then l()a("Undone: "..p(t),g.highlight)end else a("menu — adjust the menu bar",g.title)
a("  menu show                     The bar as it is right now",g.fg)
a("  menu list                     Your edits to it",g.fg)a("  menu add <label> <cmd...> [in <Menu>]",g.fg)
a("  menu hide <item|Menu> [menu]  Hide a built-in entry",g.fg)
a("  menu rename <name> <new>      Rename a menu or an item",g.fg)
a("  menu move <item> <Menu>       Move an item to another menu",g.fg)
a("  menu remove <#>               Undo one of your edits",g.fg)
a("  menu reset                    Back to the built-in bar",g.fg)
a("Add --system to any of these to change the bar for EVERY user",g.dim)
a("(/etc/menu.cfg, admin-only) instead of just yourself.",g.dim)end end