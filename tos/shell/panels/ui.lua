local i={}local l=nil
local function m()if l==nil then local a,b=pcall(require,"kernel.ustr")l=(a and b)or
false end;return l or nil end;local function k(a,b)local c=m()if c then return c.fit(a,b)end;return
tostring(a or""):sub(1,b)end
local function j(a)local b=m()if b then return
b.width(a)end;return#tostring(a or"")end
function i.tileGrid(b,a)a=a or{}local e=math.max(6,a.tileW or 14)
local g=math.max(3,a.tileH or 4)local c=a.gapX or 2;local f=a.gapY or 1
local d=math.max(1,math.floor((b.w+c)/ (e+c)))
local h=math.max(1,math.floor((b.h+f)/ (g+f)))local q=d*e+ (d-1)*c;local r=b.x+
math.max(0,math.floor((b.w-q)/2))return
{cols=d,rows=h,perPage=d*h,tileW=e,tileH=g,gapX=c,gapY=f,ox=r,oy=b.y}end
function i.tileRect(a,b)
if type(b)~="number"or b<1 or b>a.perPage then return nil end;local d=b-1;local e=d%a.cols;local f=math.floor(d/a.cols)return
{x=a.ox+e*
(a.tileW+a.gapX),y=a.oy+f* (a.tileH+a.gapY),w=a.tileW,h=a.tileH}end
function i.tileHit(a,b,c)for d=1,a.perPage do local e=i.tileRect(a,d)
if e and b>=e.x and b<e.x+e.w and c>=
e.y and c<e.y+e.h then return d end end;return nil end
function i.cycle(a,b,c)if type(a)~="table"or#a==0 then return b end;local d=0;for e,f in
ipairs(a)do if f==b then d=e;break end end;if d==0 then return a[1]end;d=d+
(c or 1)if d>#a then d=1 elseif d<1 then d=#a end;return a[d]end
local n={lua="♦",txt="≡",md="≡",log="≡",man="¶",cfg="§",conf="§",json="§",dat="▓",tcz="▓",bak="▓",bin="▓"}
function i.fileGlyph(a,b)
if b then return(a=="..")and"«"or"■"end
local c=type(a)=="string"and a:match("%.(%w+)$")or nil;return(c and n[c:lower()])or"·"end;local o={"┌","─","┐","│","└","┘"}
local p={"╔","═","╗","║","╚","╝"}
function i.drawTile(d,b,a,c)c=c or{}
local f=c.selected and(b.sel_bg or b.highlight)or(
b.panel_bg or b.bg)
local q=c.selected and(b.sel_fg or b.bg)or(
c.dim and(b.dim or b.fg)or b.fg)
local h=c.selected and(b.highlight or b.title)or(b.border or b.dim or
b.fg)local g=a.w-2;local e=c.carried and p or o
d.set(a.x,a.y,e[1]..
string.rep(e[2],g)..e[3],h,f)for v=1,a.h-2 do
d.set(a.x,a.y+v,e[4]..string.rep(" ",g)..e[4],h,f)end
d.set(a.x,a.y+a.h-1,e[5]..
string.rep(e[2],g)..e[6],h,f)local r=a.y+a.h-3;local t=a.y+a.h-2;if r>a.y then
d.set(a.x+math.floor(a.w/2),r,
c.glyph or"•",c.selected and q or(b.title or b.fg),f)end
local s=k(tostring(c.label or""),g)
local u=math.max(0,math.floor((g-j(s))/2))d.set(a.x+1+u,t,s,q,f)end
function i.railText(a,b)local d,e={},{}local c=1;local function f(g)
if g>0 then d[#d+1]=string.rep("─",g)c=c+g end end
for h,g in ipairs(b or{})do local s=g.label~=nil;local q=tostring(
g.label or g.text or"")local r=j(q)if g.at and
g.at>c then f(g.at-c)end;if c==1 then f(1)end;local t=r+
(s and 4 or 2)
if c+t-1 >a then local u=a-c- (s and 4 or 2)if u<
1 then break end;q=k(q,u)r=j(q)t=r+ (s and 4 or 2)end
if s then d[#d+1]="┤ "..q.." ├"
e[#e+1]={s=c+2,e=c+1+r,label=q}else d[#d+1]=" "..q.." "e[#e+1]={s=c+1,e=c+r,label=q}end;c=c+t end;f(a-c+1)return table.concat(d),e end
function i.drawRail(c,b,d,e,f,a)a=a or{}local q,g=i.railText(e,f)local h=a.bg or b.bg;c.set(1,d,q,
a.fg or b.dim or b.fg,h)
local r=a.labelFg or b.fg;for t,s in ipairs(g)do c.set(s.s,d,s.label,r,h)end;return g end
function i.drawRampBar(c,d,e,a,h,g,f,b)
f=f or d.statusbar_fg or d.bar_fg or d.fg
b=b or d.statusbar_bg or d.bar_bg or d.bg;local q=d.dim or f;c.set(1,e,"▓▒░",q,b)if a>6 then
c.set(a-2,e,"░▒▓",q,b)end
local u=k(tostring(h or""),math.max(0,a-9))local r=j(u)local v=3;if r>0 then c.set(5,e," "..u.." ",f,b)v=5+r+1
c.set(4,e,"░",q,b)end
local s=(a>6)and(a-2)or(a+1)
if g and#g>0 then local x=" "..g.." "local y=j(x)local w=a-3-y;if w>5+r+2 then
c.set(w,e,x,f,b)local z=w+y
if z<=a-3 then c.fill(z,e,a-2-z,1,"░",q,b)end;s=w end end;local t=v+1;if t<=s-1 then c.fill(t,e,s-t,1,"░",q,b)end end
function i.rowParts(a,b,c)local d,h={},#b;local e=b[h]local f=e and j(e)+3 or 0
if c-f<12 then e,f=nil,0 end;d[1]=k(a[1]or"",c-f)local g=j(d[1])+f
local function q(s)local t=j(s)+3;if g+t>c then
return false end;d[#d+1],g=s,g+t;return true end;for s=2,#a do if a[s]and not q(a[s])then break end end;local r=
#d+1
for s=1,h-1 do if b[s]and not q(b[s])then break end end;if e then d[#d+1]=e end;return d,r end
function i.statusRow(a,b,d,c)local g,q=a.T,a.W;local e=
not c and q>=100 and a.widgetLine and a.widgetLine()or nil;if e and
j(e)>q-60 then e=nil end;local f,h=c,nil
if not c then f,h=i.rowParts(b,d,q-9-
(e and j(e)+4 or 0))
local r=table.concat(f," · ",1,h-1)if f[h]then
r=r.." │ "..table.concat(f," · ",h)end;f,b.parts,b.firstKey=r,f,h end
a._row={tab=a.tabs and a.tabs[a.activeTab],facts=b,keys=d,wide=e~=nil}
i.drawRampBar(a.D,g,a.H,q,f,e,g.statusbar_fg or g.bar_fg,g.statusbar_bg or g.bar_bg)end
function i.rowKeyAt(a,b)local c=a._row;if not
(c and c.facts.parts and c.tab==a.tabs[a.activeTab])then return nil end
local d=6
for f,e in ipairs(c.facts.parts)do local g=j(e)
if b>=d and b<d+g then return f>=c.facts.firstKey and
e:match("^%S+")or nil end;d=d+g+3 end end
function i.tabChips(b,c,a)a=a or 10;local d={}
for f,e in ipairs(b or{})do
local g=tostring(e.label or"?")g=k(g,a)local h="idle"if f==c then h="active"elseif e.live or
(e.type=="edit"and e.modified)then h="busy"end
local q=
(h=="busy")and("["..g.."]")or(" "..g.." ")d[#d+1]={text=q,state=h,idx=f}end;return d end
function i.chipSpans(c,b,a)a=a or 1;local d={}for q,r in ipairs(c or{})do d[q]=r end;local h=#d;local function f(q)local r=0
for s,t in
ipairs(q)do r=r+j(t.text)+ (s>1 and 1 or 0)end;return r end
while#d>1 and
f(d)> (b-a+1)do if d[1].state=="active"then table.remove(d,2)else
table.remove(d,1)end end;if#d==1 and f(d)> (b-a+1)then return{},h end;local g={}local e=
b-f(d)+1;for r,q in ipairs(d)do if r>1 then e=e+1 end;local s=j(q.text)
g[#g+1]={s=e,e=e+s-1,idx=q.idx,text=q.text,state=q.state}e=e+s end
return g,h-#d end
function i.fitChips(c,d,a,b)local e,f
for h,g in ipairs({10,8,6,5})do local q=i.tabChips(c,d,g)
e,f=i.chipSpans(q,a,b)if f==0 then return e end
if g==5 then local r="«"..f
e,f=i.chipSpans(q,a,b+#r+3)r="«"..f;local t=
((e[1]and e[1].s)or(a-#r+1))-#r-1;if t>=b then
table.insert(e,1,{s=t,e=t+#r-1,idx=0,text=r,state="more"})end;return e end end;return e or{}end
function i.menuSpans(a)local c,b={},2
for d,e in ipairs(a or{})do
local f=" "..tostring(e.label or"").." "c[#c+1]={s=b,e=b+#f-1,idx=d,text=f}b=b+#f+1 end;return c end
function i.drawBar(f,d,g,e,h,a,b,c)b=b or d.bar_fg or d.fg
c=c or d.bar_bg or d.bg;f.fill(1,g,e,1," ",b,c)
if h and#h>0 then f.set(1,g,k(h,e),b,c)end;if a and#a>0 and#a<e then f.set(e-#a,g,a,b,c)end end
function i.drawSettingRow(d,a,e,c,f,b,g)
local h=g and(a.sel_bg or a.highlight)or a.bg;local q=g and(a.sel_fg or a.bg)or a.fg
d.fill(c,e,f,1," ",q,h)
if b.kind=="header"then
d.set(c,e,k(tostring(b.label or""),f),a.title or a.fg,a.bg)elseif b.kind=="info"then
d.set(c+1,e,k(tostring(b.text or""),f-1),a.dim or a.fg,a.bg)elseif b.kind=="toggle"then local r=b.value and"[x] "or"[ ] "
d.set(c+1,e,k(r..tostring(
b.label or""),f-1),q,h)elseif b.kind=="choice"then
d.set(c+1,e,k(tostring(b.label or""),f-1),q,h)
local r="« "..tostring(b.value or"").." »"local s=c+f-#r-1;if s>c+1 then
d.set(s,e,r,g and q or(a.highlight or a.fg),h)end elseif b.kind=="button"then
d.set(c+1,e,k("[ "..
tostring(b.label or"").." ]",f-1),q,h)end end
function i.rowSelectable(a)return a and
(a.kind=="toggle"or a.kind=="choice"or a.kind=="button")end;function i.nextSelectable(a,b,c)local d=b
repeat d=d+c;if d<1 or d>#a then return b end until i.rowSelectable(a[d])return d end;function i.firstSelectable(a)for b,c in
ipairs(a)do if i.rowSelectable(c)then return b end end
return nil end;return i