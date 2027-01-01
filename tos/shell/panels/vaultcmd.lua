local d,c="decrypt","encrypt"
return
function(f,g,b,a,e,h,i)local j,o=f.T,h.promptInput
local p,u=i.cannotRead,i.mayWriteResult;local v,m=g.requireRoomy(f,"kernel.vault","core")if not v or not m then
a(g.loadFailure("vault",m),j.error)return end;local k=b[1]local n=g.sessionOf(f)local l=_G._TOS and
_G._TOS.securefs
local function q(w)
if l and l.readFile then return l.readFile(w,n)end;return nil,"securefs unavailable (refusing unchecked read)"end
local function s(w,x)if l and l.writeFile then return l.writeFile(w,x,n)end;return false,
"securefs unavailable (refusing unchecked write)"end
local function r(w,x)
if w~=nil and w~="-"then
a("Note: a typed passphrase stays in this seat's command history;",j.dim)
a("leave it off, or use -, to be asked for it instead.",j.dim)return w end;if not o then
a("Cannot ask for a passphrase here: give it as the last argument.",j.error)return nil end
local y=o("Passphrase: ",256,true)
if not y or y==""then a("Cancelled.",j.dim)return nil end
if x then local z=o("Again, to confirm: ",256,true)if z~=y then
a(z and
"The two did not match; nothing was changed."or"Cancelled.",j.error)return nil end end;return y end
local function t(w)if tostring(w and w.algo)~="xor"then return end
a("No Tier 2 data card here, so this is only scrambled: it hides the",j.warning)
a("contents from a glance, not from anyone who tries.",j.warning)end
if k==c or k==d then local B;for G=#b,2,-1 do if b[G]=="-f"or b[G]=="--force"then B=true
table.remove(b,G)end end
local x,A=b[2],b[3]if not x or not A then
a("Usage: vault "..k.." [-f] <src> <dst> [passphrase | -]",j.dim)return end;local y=q(e(x))if not y then
p(x,e(x),nil,a)return end;if k==d and not m.isEncrypted(y)then
a("Source is not a TOS vault blob.",j.warning)return end;if not u(e(x),e(A),B,a)then
return end;local C=r(b[4],k==c)if not C then return end;local w,z;if k==c then
w,z=m.encrypt(y,C)else w,z=m.decrypt(y,C)end;if not w then
a("Failed: "..tostring(z),j.error)return end
local F=B and l and l.writeFileAtomic;local D,E;if F then D,E=F(e(A),w,n)else D,E=s(e(A),w)end
if not D then a("Write failed: "..
tostring(E),j.error)return end
a(string.format("%s %d -> %d bytes (algo=%s)",k==c and"Encrypted"or"Decrypted",#y,#w,tostring(z.algo)),j.highlight)if k==c then t(z)end elseif
k=="encrypt-in-place"or k=="decrypt-in-place"then local C=b[2]if not C then
a("Usage: vault "..k.." <file> [passphrase | -]",j.dim)return end;local A=e(C)local x=q(A)if not x then
p(C,A,nil,a)return end;local y=k:sub(1,7)==c
if y and m.isEncrypted(x)then
a("Already encrypted — refusing to double-encrypt.",j.warning)return elseif not y and not m.isEncrypted(x)then
a("Not a vault blob — nothing to decrypt.",j.warning)return end;local D=r(b[3],y)if not D then return end;local w,z;if y then w,z=m.encrypt(x,D)else
w,z=m.decrypt(x,D)end;if not w then
a("Failed: "..tostring(z),j.error)return end;local B=l and l.spaceFree and
tonumber((l.spaceFree(A)))local E,F
if
B and B>=#w+1024 and l.writeFileAtomic then E,F=l.writeFileAtomic(A,w,n)elseif B and
B+#x<#w then
a(string.format("Not enough room to write it back: %d bytes short. Nothing was changed.",#w-B-#x),j.error)return else E,F=s(A,w)end;if not E then
a("Write failed: "..tostring(F):gsub("^Write failed: ",""),j.error)return end
a(string.format("%s in place: %d -> %d bytes (algo=%s)",
y and"Encrypted"or"Decrypted",#x,#w,tostring(z and z.algo)),j.highlight)if y then t(z)end elseif k=="info"then local w=b[2]if not w then
a("Usage: vault info <file>",j.dim)return end;local x=q(e(w))
if not x then p(w,e(w),nil,a)return end;if not m.isEncrypted(x)then
a("Not a vault blob (no TVAULT1 magic).",j.warning)return end
a(string.format(" file:     %s",w),j.title)
a(string.format(" size:     %d bytes",#x),j.fg)local y=#m.MAGIC+1
local z=x:sub(y,y+3):gsub("\0+$","")
a(string.format(" algo:     %s",z),j.fg)
a(string.format(" ctLen:    encrypted body inside this blob"),j.dim)
a(" (decrypt with the right passphrase to access contents)",j.dim)elseif k=="tape"then local w=b[2]if w~=c and w~=d then
a("Usage: vault tape encrypt|decrypt [passphrase | -]",j.dim)return end
local x=h.command("tape")if not x then
a("Tape module not installed (run `pkg install tape`).",j.warning)return end;local y=r(b[3],w==c)if not y then
return end;x({w,y},a)else
a("Usage: vault [encrypt|decrypt|encrypt-in-place|decrypt-in-place|info|tape] ...",j.dim)
a("  vault encrypt <src> <dst> [passphrase]",j.dim)
a("  vault decrypt <src> <dst> [passphrase]",j.dim)
a("  vault encrypt-in-place <file> [passphrase]",j.dim)
a("  vault decrypt-in-place <file> [passphrase]",j.dim)a("  vault info <file>",j.dim)
a("  vault tape encrypt|decrypt [passphrase]",j.dim)
a("  Leave the passphrase off (or use -) to be asked for it, unechoed:",j.dim)
a("  a typed one stays in this seat's command history.",j.dim)end end