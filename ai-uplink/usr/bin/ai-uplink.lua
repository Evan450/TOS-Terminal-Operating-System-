local j="status"local function h(a)
io.stderr:write("ai-uplink: "..tostring(a).."\n")os.exit(1)end;local g=(...)or j
if g==
"help"or g=="--help"or g=="-h"then
print("Usage: ai-uplink [status]")
print("  status   the uplink service, its Master, its proxy, the last turn")return end;if g~=j then
h("unknown subcommand: "..tostring(g))end;if type(ipc)~="table"then
h("aid is not running. Start it with: service start aid")end;local i,f=ipc.call("aid",j)if i==
nil then
h(
f=="not running"and"aid is not running. Start it with: service start aid"or f)end;if i==false then h(f)end
print(string.format(" aid %s   %s",tostring(f.version),
f.running and"running"or"stopped"))
print(" master:   "..
(f.master or"(none: set master in /etc/ai-uplink.cfg)"))
print(" proxy:    "..
(f.endpoint or"(none: set endpoint in /etc/ai-uplink.cfg)"))
print(" internet: "..
(f.internet and"card present"or"NO internet card"))
print(string.format(" turns:    %d answered%s",f.turns or 0,f.busy and", one in progress"or""))if f.last then
print(string.format(" last:     %ds ago, %s",f.last.ago,f.last.ok and"answered"or("failed: "..
tostring(f.last.err))))end