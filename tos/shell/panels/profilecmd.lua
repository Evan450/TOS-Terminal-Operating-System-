
return
function(c,d,b,a,e)local f,k=c.T,c.F;local h=_G._TOS and _G._TOS.profile;if not h then
a("profile module unavailable",f.error)return end;local g=d.sessionOf(c)
local i=b[1]or"show"
local function j(l,m)local n,o=h.save(l,g)if n then a(m,f.highlight)else
a("Not saved: "..
tostring(o or"the write failed"),f.error)end end
if i=="show"then local l,n=h.load(g)
a(string.format(" name:    %s",l.name),f.title)
a(string.format(" theme:   %s",l.theme or"(unset — uses `theme set` choice or default)"),f.fg)
a(string.format(" cwd:     %s",l.cwd or"(unset)"),f.fg)
a(string.format(" prompt:  %s",l.prompt or"(default)"),f.fg)local m=0;for o in pairs(l.env)do m=m+1 end
a(string.format(" env:     %d entries",m),f.fg)
a(string.format(" startup: %d commands",#l.startup),f.fg)if not n then
a(" (no profile file — showing defaults)",f.dim)end elseif i=="set"then
if not b[2]or not b[3]then
a("Usage: profile set <field> <value>",f.dim)a("  fields: name, theme, cwd, prompt",f.dim)return end;local m,l=b[2],b[3]
if m=="prompt"then l=table.concat(b," ",3)if
l:find("[^\32-\126]")or#l>200 then
a("A prompt is plain keyboard characters, 200 at most.",f.error)return end elseif m=="name"and(#l>32 or not
l:match("^[%w_%-]+$"))then
a("A name is letters, digits, - and _, 32 at most.",f.error)return elseif m=="cwd"then l=e(l)if not k.isDirectory(l)then
a("No such directory: "..l,f.error)return end;if#l>256 then
a("That path is too long to keep, 256 characters at most.",f.error)return end end;local n=h.load(g)
if m=="name"or m=="theme"or m=="cwd"or
m=="prompt"then
if m=="theme"then
local o=_G._TOS and _G._TOS.theme
if o and o.preset and not o.preset(l)then
a("Unknown theme preset: "..l,f.error)if o.list then
a("Available: "..table.concat(o.list(),", "),f.dim)end;return end end;n[m]=l;j(n,"Profile updated. Re-login to apply.")else a(
"Unknown field: "..m,f.error)end elseif i=="env"then if not b[2]then
a("Usage: profile env <KEY> [VALUE]",f.dim)return end;local l=h.load(g)
if b[3]then
local m,n=0,table.concat(b," ",3)for o in pairs(l.env)do m=m+1 end
if
not b[2]:match("^[%a_][%w_]*$")or#b[2]>32 then
a("A variable's name is letters, digits and _, 32 at most.",f.error)return elseif
#n>1024 or(m>=32 and not l.env[b[2]])then
a("A profile holds 32 variables of up to 1024 characters.",f.error)return end;l.env[b[2]]=n
j(l,"env["..b[2].."] set. Re-login to apply.")else l.env[b[2]]=nil
j(l,"env["..b[2].."] cleared")end elseif i=="startup"then local m=b[2]or"list"local l=h.load(g)
if m=="add"then
local o=d.lineArg(c,b,3)
if#o==0 then a("Usage: profile startup add <cmd>",f.dim)return end;local n=o:match("^%S+"):lower()
if#l.startup>=16 or
#o>200 then
a("A profile holds 16 startup commands of up to 200 characters.",f.error)return elseif
n=="logout"or n=="exit"or n=="reboot"or n=="shutdown"then
a("'"..n.."' would run every time you log in, and you could not stay.",f.error)return end;l.startup[#l.startup+1]=o
j(l,"Added. It runs at your next login.")elseif m=="clear"then l.startup={}j(l,"Startup commands cleared.")else
for n,o in
ipairs(l.startup)do a(string.format(" %d. %s",n,o),f.fg)end
if#l.startup==0 then a("(no startup commands)",f.dim)end end elseif i=="reset"then local m=_G._TOS and _G._TOS.securefs
local l=g and g.home and
g.home~="/"and g.home.."/.profile.cfg"
if m and l then m.remove(l,g)if m.exists(l,g)then
a("Cannot remove "..l..".",f.error)return end end;a("Profile reset to defaults.",f.highlight)else
a("Usage: profile [show|set|env|startup|reset]",f.dim)end end