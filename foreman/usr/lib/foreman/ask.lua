local k="refused"local j={}local q={scram="watch",submit="work"}
local function l(a)
local b=a.d.ai()
if
type(b)=="table"and b.isRunning and b.isRunning()then
local c,d=tostring(b.VERSION):match("^(%d+)%.(%d+)")
if
(tonumber(c)or 0)*1000+ (tonumber(d)or 0)<1002 then return nil,
"This ai-exec ("..tostring(b.VERSION)..
") does not know who asks. Update it to 1.2.0."end;return b end;if a.d.fs.exists("/usr/lib/ai/exec.lua")then
return nil,"ai-exec is not running. As root: service start ai-exec"end;return nil,

"The model is reached through the package ai-exec, which is not installed. ".."It also needs a box with ai-uplink. See: pkg info ai-exec"end
local function m(b,a)
return
{user=a.account,tier=a.tier,person=a.name,via="foreman",may=function(c,d)local e=b.shiftOf(a.token)if not e or e.key~=a.key then return
false,"your shift has ended"end;local f=
d=="read"and"watch"or q[c]or"manage"
if
b.roles[e.role]<b.roles[f]then return false,
("it needs the role %s, and %s has %s"):format(f,e.name,e.role)end;return true end}end
local r={ai_disabled="The model is switched off. As root: ai on",no_uplink="No uplink box is set. See uplink in /etc/ai-exec.cfg.",busy="It is answering somebody already. Try again in a minute.",no_pending="Nothing is waiting for a yes.",bad_token="That is not the word the proposal came with."}
local function n(a)a=tostring(a)return r[a:match("^[%l_]+")]or a end
local o={ok="done",failed="failed",refused=k,needs_confirm="proposed"}
function j.ask(b,a,c)c=tostring(c or""):gsub("%c"," ")
local f,e=l(b)if not f then b.note(a,"ask",k,e)return nil,e end
local g,d,h=f.endpoint(m(b,a),"say",c)if not g or not d then e=n(g and h or d)b.note(a,"ask",k,e)
return nil,e end
b.note(a,"ask",d.outcome and"done"or"failed",
'"'..c:sub(1,120)..'"'..
(not d.outcome and" "..tostring(d.err)or""))
if d.verb and d.outcome~="none"then
local i=
d.kind=="read"and d.outcome=="ok"and"looked"or o[d.outcome]or
tostring(d.outcome)
b.note({kind="model",name=a.name,account=a.account,seat=a.seat},d.verb,i,(d.what or d.verb)..
(
d.err and": "..tostring(d.err)or""))end;return{lines=d.lines,outcome=d.outcome,token=d.token}end
local function p(b,a,d,c)local g,f=l(b)if not g then return nil,f end
local h=c and"confirm"or"deny"local i,s,e=g.endpoint(m(b,a),h,tostring(d or""))if not i or
not s then
f=n(i and e or s):gsub("^%l+_%l+: ","")b.note(a,h,k,f)return nil,f end
if
c then b.note(a,"confirm","done",e.what)
b.note({kind="model",name=a.name,account=a.account,seat=a.seat},e.verb,
o[e.outcome]or e.outcome,e.what..
(e.err and": "..tostring(e.err)or""))else b.note(a,"deny","done",e.what)end
return{outcome=e.outcome,what=e.what,data=e.data,text=e.text,err=e.err}end;function j.confirm(a,b,c)return p(a,b,c,true)end
function j.deny(a,b,c)return p(a,b,c,false)end;return j