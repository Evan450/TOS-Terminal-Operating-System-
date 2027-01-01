local c,d="pkg signing","string"
return
function(a)
local p,b=pcall(require,"kernel.pkgsign")if not p or type(b)~="table"then
return a.skip(c,"kernel.pkgsign unavailable")end
local q,h=pcall(require,"kernel.pkg")local e=_G._TOS and _G._TOS.fs;if not e then
return a.skip(c,"no filesystem")end;local r,i=pcall(require,"kernel.ed25519")if
not r or not i or not i.sign or not i.publickey then return
a.skip(c,"kernel.ed25519 unavailable")end
local s,m=pcall(require,"kernel.serialize")
if not s then return a.skip(c,"kernel.serialize unavailable")end;local t,u=pcall(require,"kernel.log")local n=t and u or nil
local j="tos-selftest-probe"local v="/etc/pkg_trust.cfg"local g="/tmp/pkgsign-selftest-"..
tostring(math.floor(computer.uptime()*100))local f=g..
"/package.lua"local o=setmetatable({},{__index=e})
for z,y in
ipairs({"exists","readFile","writeFile","writeFileAtomic"})do local A=e[y]if A then
o[y]=function(B,...)return
A(B==v and g.."/trust.cfg"or B,...)end end end;local k=b.init;b.init=function(y)
return k({fs=o,serialize=y.serialize,log=y.log})end
b.init({serialize=m,log=n})b.reloadTrust()local l
local w,x=pcall(function()e.makeDirectory(g)
e.writeFile(f,"return { name = 'selftest-probe', version = '1.0.0' }\n")local A=string.rep("\7",32)local B=i.publickey(A)
a.ok("ed25519 derives a public key on this machine",
type(B)==d and#B==32)local y,D=b.signManifest(f,A,{signer="selftest"})l=y
a.ok(
"signManifest succeeds ("..tostring(D)..")",type(y)==d)
a.ok("a .sig file lands beside the manifest",e.exists(b.sigPathFor(f)))local E=b.verifyManifest(f)
a.eq("a real signature from an untrusted key verifies as unknown","unknown",E.state)local F,G=b.addKey(j,y)
a.ok("trust add succeeds ("..tostring(G)..")",
F and true or false)b.reloadTrust()local C=b.verifyManifest(f)
a.eq("once trusted, the same bytes verify as trusted","trusted",C.state)a.eq("...under the label we just added",j,C.label)
local H=b.removeKey(j)
a.ok("trust remove succeeds",H and true or false)b.reloadTrust()local I=b.verifyManifest(f)
a.eq("removing the key drops it back to unknown","unknown",I.state)local J=e.readFile(f)
e.writeFile(f,(J:gsub("selftest%-probe","tampered!!!!!")))local z=b.verifyManifest(f)
a.eq("a hand-edited manifest is INVALID, not unsigned and not silently accepted","invalid",z.state)
a.ok("...and the reason says so",type(z.reason)==d and#z.reason>0)
if q and h and h._signGate then local K=g.."/unsigned.lua"
e.writeFile(K,"return { name = 'unsigned-probe', version = '1.0.0' }\n")b.setRequireSignature(true)local M,L=h._signGate(K,{})
a.eq("require=on: an unsigned manifest is refused","unsigned",M.state)
a.ok("...and the refusal names the require-signature setting",type(L)==d and
L:find("require signatures",1,true)~=nil)local N,O=h._signGate(K,{allowUnsigned=true})
a.eq("--allow-unsigned still reads as unsigned...","unsigned",N.state)a.eq("...but is NOT refused",nil,O)
b.setRequireSignature(false)local Q,P=h._signGate(K,{})
a.eq("require=off: the same unsigned manifest passes through",nil,P)else
a.skip("require-signature gate","kernel.pkg._signGate unavailable")end end)b.init=k;k({fs=e,serialize=m,log=n})b.reloadTrust()
pcall(function()
for z,y in
ipairs({f,b.sigPathFor(f),
g.."/unsigned.lua",g.."/trust.cfg"})do if y and e.exists(y)then e.remove(y)end end;if e.exists(g)then e.remove(g)end end)
a.eq("the probe key is not one this machine trusts",nil,l and b.labelForKey(l))if not w then
a.ok("pkg signing check body: "..tostring(x),false)end end