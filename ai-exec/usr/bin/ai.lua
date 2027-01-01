local q="confirm"local function n(a)
io.stderr:write("ai: "..tostring(a).."\n")os.exit(1)end
local t="ai-exec is not running. Start it with: service start ai-exec"
local function o(a,...)if type(ipc)~="table"then
n(t.." (if it is running, update TOS: this one is too old)")end
local b=table.pack(ipc.call("ai-exec",a,...))
if b[1]==nil then if b[2]=="not running"then n(t)end;n(b[2])end;if b[1]==false then n(b[2])end;return table.unpack(b,2,b.n)end;local w={you="you",ai="agent",exec="ai-exec"}
local function r(a)
local b=w[a.who]or tostring(a.who)if a.who=="you"and a.user then b=a.user end;local c=true;for d in(
tostring(a.text).."\n"):gmatch("(.-)\n")do
print(
(c and string.format("%-8s ",
b..":")or"         ")..d)c=false end end;local function u(a)local b,c=o("say",a)if not b then n(c)end
for e,d in ipairs(b.lines or{})do r(d)end;return b end
local function v(b,a)
local d,c=o(a and q or"deny",b)if not d then n(c)end;if not a then print("Declined.")return end
if
c.outcome=="ok"then
print("Done."..
(c.data and
(" ("..tostring(c.data)..")")or"").. (c.text and
(" "..c.text)or""))else
print("It failed: "..tostring(c.text or c.err))end end
local function x()local a=o("status")
print(string.format(" ai-exec %s   agent: %s",tostring(a.version),
a.enabled and"on"or"OFF"))
print(" uplink:   "..
(a.uplink or"(none: set uplink in /etc/ai-exec.cfg)"))
print(" cluster:  "..
(a.cluster_up and"up"or"clusterd is not running"))
print(string.format(" turns:    %d   changes in the last window: %d of %d",a.turns or 0,a.changes_in_window or 0,
a.rate_max or 0))
if a.guard then
print(string.format(" reactor:  %s (%s%s)",a.guard.text,a.guard.address:sub(1,8),

a.guard.heard_ago and string.format(", %ds ago",a.guard.heard_ago)or""))end;if a.pending then
print(string.format(" waiting:  %s  (ai confirm %s, %ss left)",a.pending.summary,a.pending.token,tostring(a.pending.expires_in)))end
if
a.uplink then local b,c=o("ping")
if not b then
print(" link:     no answer from the uplink ("..tostring(c)..")")elseif b.proxy_ok then
print(" link:     uplink up, model proxy up ("..
tostring(b.backend).. (b.model~=""and
(", "..b.model)or"")..")")else
print(" link:     uplink up, model proxy NOT reachable: "..tostring(b.err))end end end
local function s()
print("Usage: ai [say <text> | status | log [n] | confirm <token> | deny <token>")print("          | templates | on | off]")
print("  ai                 talk to the agent (empty line or 'quit' to leave)")
print("  say <text>         one turn: what you say, its answer, what it did")
print("  status             the agent, its uplink, the model proxy, the reactor")
print("  log [n]            the last n lines of the conversation (20)")
print("  confirm <token>    allow a proposal that needs a person")print("  deny <token>       refuse it")
print("  templates          the job templates it may propose")
print("  on | off           switch the agent on or off (root)")end;local p={...}local m=p[1]
if m==nil then if
type(io)~="table"or type(io.read)~="function"then s()return end;for b,a in
ipairs(o("transcript",0)or{})do r(a)end
print("(talk to the agent; 'confirm <token>', 'deny <token>', or an empty line to leave)")
while true do io.write("ai> ")local a=io.read()
if type(a)~="string"then break end;a=a:gsub("^%s+",""):gsub("%s+$","")if a==""or
a=="quit"or a=="exit"then break end
local b,c=a:match("^(%a+)%s+(%w+)$")if b==q or b=="deny"then v(c,b==q)else u(a)end end elseif m=="say"then local a=table.concat(p," ",2)if a==""then
n("usage: ai say <text>")end;u(a)elseif m=="status"then x()elseif m=="log"then
local b=tonumber(p[2])or 20;local a=o("transcript",0)or{}for c=math.max(1,#a-b+1),#a do
r(a[c])end
if#a==0 then print("(nothing said yet)")end elseif m==q or m=="deny"then if not p[2]then
n("usage: ai "..m.." <token>")end;v(p[2],m==q)elseif m=="templates"then
local a=o("templates")or{}if#a==0 then
print("No templates in /usr/share/ai-templates.")return end
for c,b in ipairs(a)do local d={}for f,e in
pairs(b.params or{})do
d[#d+1]=f.. (
(e.min and e.max)and string.format(" %s..%s",e.min,e.max)or"")end
table.sort(d)
print(string.format(" %-16s %s",b.name,b.description))if#d>0 then
print(string.format(" %-16s params: %s","",table.concat(d,", ")))end end elseif m=="on"or m=="off"then
local b,a=o(m=="on"and"enable"or"disable")
print("The agent is "..m..".".. (a and(" "..a)or""))elseif m=="help"or m=="--help"or m=="-h"then s()else
io.stderr:write(
"ai: unknown subcommand: "..tostring(m).."\n")s()os.exit(1)end