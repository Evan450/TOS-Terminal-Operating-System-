
return
function(a,d,c,b)local e=a.T;local f=require("shell.panels.actions")if not
require("shell.panels.tabs").find(a,"actions")then
package.loaded["shell.panels.actions"]=nil end
if
c[1]=="open"and c[2]then if d.needsTabs(a,b,"actions open")then return end;if not a._plainPath then
b("'actions open' stands by itself, not in a longer line.",e.error)return end
local k=not c[3]and f.find(a,c[2])if not k then
b("There is no '"..
table.concat(c," ",2).."' for you here. The names: actions list",e.error)return end
local l,m=f.ask(a,k)if l then a._runNext=l elseif m then
b("Nothing to choose: "..m..".",e.warning)end;return end;local h=c[1]=="list"
local g=table.concat(c," ",h and 2 or 1)if not(h or a.isCLI)then
require("shell.panels.actionsapp").open(a,g)return end
local i=f.filter(f.all(a),g)if#i==0 then
b("No action has '"..g.."' in it.",e.warning)return end
local j=require("kernel.ustr").padR
for l,k in ipairs(i)do local m,l,n,o=f.read(k)if not m then b(n,e.title)else
b((
a.W and a.W<76 and"  "or"  "..j(m,11))..
n..": "..f.shape(o),e.fg)end end
b("Type the command, or in the full interface: actions open NAME",e.dim)end