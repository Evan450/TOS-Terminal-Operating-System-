
return
function(c,d,b,a)local e=c.T;local l,f=pcall(require,"shell.keys")if not l or not f then
a("Keybind module unavailable.",e.error)return end
local g=(b[1]or"list"):lower()local h=false;for n=2,#b do
if b[n]=="--system"then h=true;table.remove(b,n)break end end
local m=(c.who=="root")and"/root"or(
"/home/".. (c.who or""))
local i=h and"/etc/keys.cfg"or(m.."/.keys.cfg")
local function k()local n,o=d.loadOwnList(c,i)if not n then
a("Nothing changed: "..i..": "..
o..". 'keys reset' starts it over.",e.error)end;return n end
local function j(n)local o=d.saveOwnList(c,i,n,a)if o then f.reload()end;return o end
if g=="list"or g=="ls"then
a("TOS standard shortcuts:",e.title)local p,o=f.actions(c.who),14
for r,q in ipairs(p)do o=math.max(o,#q.keys)end;for r,q in ipairs(p)do
a(string.format("  %-9s %-"..o.."s  %s",q.action,q.keys,q.help),
q.isDefault and e.fg or e.highlight)end
a("",e.dim)
a("Reserved by the kernel — these cannot be rebound:",e.dim)for r,q in ipairs(f.reserved())do
a(string.format("  %-9s %s",q.key,q.help),e.dim)end;a("",e.dim)
a("Change one:  keys set quit F4       (add --system for everyone)",e.dim)a("Undo:        keys reset [action]",e.dim)local n={}for q in
pairs(f.UNREAD)do n[#n+1]=q end;table.sort(n)
a("TOS's programs look their keys up here.",e.dim)
a("Not looked up by any program yet: "..table.concat(n,", "),e.dim)elseif g=="set"then local n,q=b[2],b[3]
if not(n and q)then
a("Usage: keys set <action> <key> [<key>...]",e.dim)
a("  e.g. keys set quit F4      keys set find ^F",e.dim)
a("Key names are written the way you say them: ^Q, F10, Ctrl+S, /",e.dim)return end;if not f.DEFAULTS[n]then
a("No such action: "..n.."  (see 'keys list')",e.error)return end;local o={}
for r=3,#b do local s=b[r]if
not f.parse(s)then
a("Not a key name: '"..s.."'  (try ^Q, F10, Ctrl+S, /)",e.error)return end
if f.isReserved(s)then
a(s..
" is reserved by the kernel and never reaches a program.",e.error)a("See 'keys list' for the reserved set.",e.dim)return end;o[#o+1]=s end;local p=k()if not p then return end;p[n]=o
if j(p)then
a(n..
" is now "..table.concat(o," ").. (
h and"  (machine-wide)"or""),e.highlight)if f.UNREAD[n]then
a("But no TOS program looks '"..n.."' up yet: their keys for it stay the same.",e.warning)end end elseif g=="reset"then local n=b[2]
if n then if not f.DEFAULTS[n]then
a("No such action: "..n,e.error)return end;local o=k()if not o then return end;o[n]=nil
if j(o)then a(n..
" is back to the default.",e.highlight)end elseif j({})then
a("All shortcuts back to the defaults.",e.highlight)end else
a("keys — TOS's standard keyboard shortcuts",e.title)
a("  keys list                     Show them",e.fg)
a("  keys set <action> <key>...    Rebind one",e.fg)
a("  keys reset [action]           Back to the default",e.fg)
a("Add --system to change them for every user (/etc/keys.cfg, admin).",e.dim)end end