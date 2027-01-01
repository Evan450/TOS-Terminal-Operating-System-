
return
function(b,a)local f={}local j,n,e,q,v=a.T_FREE,a.T_FILE,a.T_DIR,a.GONE,a.MOVING
local r,d,s=a.N_DIRECT,a.ROOT_INODE,a.ppb;local o,k,g=a.openVolume,a.writeSuper,a.batched
local h,l,c,m=a.readBlock,a.writeBlock,a.readInode,a.writeInode;local t,i,w,x=a.bitGet,a.bitSet,a.freeBlock,a.freeAll;local y,p=a.noBlocks,a.walkBlocks
local u,z,A=a.dirEntries,a.dirEdit,a.dirAdd
function f.check(F,E)E=E or{}local G,V=o(F,E)if not G then return nil,V end;local I=E.repair
local M=(not I)and
type(E.yield)=="function"and E.yield or nil;local N={}local function H(W,...)N[#N+1]=W:format(...)end;local function R(W)
W.type,W.flags=j,0;y(W)m(G,W)end;if I then local W,X=pcall(k,G)
if not W then return
{ok=false,problems={
"it cannot be repaired: "..tostring(X)},repaired=false}end end
local J,P={},0
local function S(W)if W<G.dataStart or W>=G.totalBlocks then
H("pointer out of range: %d",W)return end;J[W]=(J[W]or 0)+1
if
J[W]>1 then P=P+1;H("block %d double-allocated",W)end end
for W=d,G.inodeCount-1 do if M then M()end;local X=c(G,W)
if X.type==n and X.flags==q then
H("a file deleted while it was open still has its blocks")if I then R(X)else p(G,X,function(Y)S(Y)end)end elseif
X.type==n or X.type==e then p(G,X,function(Y)S(Y)end)end end;local L,O=0,0
for W=G.dataStart,G.totalBlocks-1 do local X=t(G,W)
if X==1 and not J[W]then L=L+1 end;if X==0 and J[W]then O=O+1 end end
if O>0 then H("%d block(s) referenced but marked free",O)end;if L>0 then
H("%d leaked block(s) (used-bit set, unreferenced)",L)end;if not G.clean then
H("volume was not cleanly unmounted")end
if I then local W=0
g(G,function()
for X=0,G.dataStart-1 do i(G,X,1)end
for X=G.dataStart,G.totalBlocks-1 do if J[X]then i(G,X,1)else i(G,X,0)W=W+1 end end end)G.freeBlocks=W end;J=nil;local K={}
local function T(W,X)local Y={{W,X}}
while#Y>0 do if M then M()end;local _=table.remove(Y)
local ab,aa=u(G,c(G,_[1]))if not aa then
H("the listing of %s is damaged: names are missing from it",_[2])end;local Z
for ad,ac in ipairs(ab)do local af=
(_[2]=="/"and""or _[2]).."/"..ac.name
local ae=c(G,ac.inode)
if ae.type==j then H("%s is a name with no file",af)Z=Z or{}
Z[ac.off]=true elseif K[ac.inode]then
H("%s is a second name for %s",af,K[ac.inode])Z=Z or{}Z[ac.off]=true else K[ac.inode]=af;if ae.type==e then
Y[#Y+1]={ac.inode,af}end
if I and ae.flags==v then ae.flags=0;m(G,ae)end end end;if I and(Z or not aa)then
z(G,_[1],function(ac)if not(Z and Z[ac.off])then
return ac.name,ac.inode end end)end end end;K[d]="/"T(d,"/")local Q,U={},{}
for W=d,G.inodeCount-1 do
if not K[W]then local X=c(G,W)
if X.type~=j and
X.flags~=q then Q[#Q+1]=X;if X.type==e then
for Z,Y in ipairs((u(G,X)))do U[Y.inode]=true end end end end end
for X,W in ipairs(Q)do
if not U[W.num]and not K[W.num]then local Z,Y=W.type==e and"a folder"or
"a file","lost-"..W.num
if W.size==0 and
W.blocks==0 then
H("%s that was being made when the power went",Z)if I then R(W)end elseif I and A(G,c(G,d),Y,W.num)then
H("%s without a name (%d bytes) is now /%s",Z,W.size,Y)else H("%s without a name (%d bytes)",Z,W.size)end;K[W.num]="/"..Y;if W.type==e then T(W.num,"/"..Y)end end end;if I and P>0 then
H("a repair cannot tell whose a shared block is: copy the files off and format")end
if I then G.clean=true;k(G)end;return
{ok=(#N==0),problems=N,repaired=I and true or false,leaked=L,referenced=G.totalBlocks-G.dataStart-G.freeBlocks}end
local function B(E,F,G,H)
local I={blocks=F.blocks,direct=F.direct,indirect=F.indirect,double=F.double}local K,J=G,G+H
g(E,function()for N=G,G+F.blocks-1 do i(E,N,1)end end)E.freeBlocks=E.freeBlocks-F.blocks;local function M(N)if N==0 then return 0 end
l(E,J,h(E,N,false))J=J+1;return J-1 end
local function L(O,N)if O==0 then return 0 end
local P,R,Q=K,h(E,O),{}K=K+1;for S=1,s(E)do local T=string.unpack("<I4",R,S*4-3)
Q[S]=string.pack("<I4",
N>1 and L(T,N-1)or N==1 and M(T))end
l(E,P,table.concat(Q))return P end;F.direct={}for N=1,r do F.direct[N]=M(I.direct[N])end
F.indirect,F.double=L(I.indirect,1),L(I.double,2)m(E,F)x(E,I)end
local function C(E,F)local H,G,I,J={},0,nil,nil;for L=0,E.bitmapBlocks-1 do
H[L+1]=h(E,E.bitmapStart+L)end;H=table.concat(H)
local function K(L)return(
H:byte((L>>3)+1)>> (L&7))&1 end
for L=E.dataStart,E.totalBlocks-1 do G=G+K(L)local M=L-F+1
if M>=E.dataStart then
if G==0 then return M end;if not I or G<I then I,J=G,M end;G=G-K(M)end end;return nil,J,I end
local function D(E,F,G)local H,I=E.totalBlocks,{}
local function J(L)if L<F or L>G then return L end
repeat H=H-1;if H<E.dataStart then
error("no free block left",0)end until(H<F or H>G)and t(E,H)==0;i(E,H,1)E.freeBlocks=E.freeBlocks-1;l(E,H,h(E,L,false))I[#
I+1]=L;return H end
local function K(L,M)if L==0 then return end;local O,N,P=h(E,L),{},#I
g(E,function()for Q=1,s(E)do
N[Q]=string.pack("<I4",J((string.unpack("<I4",O,Q*4-3))))end end)if#I>P then l(E,L,table.concat(N))end
if M>1 then for Q=1,#N do K(string.unpack("<I4",N[Q]),
M-1)end end end
for L=d,E.inodeCount-1 do local M=c(E,L)
if M.type~=j then local N=#I
g(E,function()for O=1,r do
M.direct[O]=J(M.direct[O])end
M.indirect,M.double=J(M.indirect),J(M.double)end)if#I>N then m(E,M)end;K(M.indirect,1)K(M.double,2)end end
g(E,function()for M,L in ipairs(I)do w(E,L)end end)end
function f.defrag(F,E)E=E or{}local I=b.stats(F,E)
if not I then return nil,"not a TBFS volume"end;local H,G=0,0
local K,L=pcall(function()local M=o(F,E)
if not M.clean then f.check(F,{repair=true})
local N=f.check(F,E)if not N.ok then
error("the volume is damaged: "..tostring(N.problems[1]),0)end;M=o(F,E)end;M.clean=false;k(M)
for N=1,4 do local O=G;G=0
for Q=d,M.inodeCount-1 do local R=c(M,Q)
if
R.type==n or R.type==e then local T,U,V,S=nil,false,0,0
p(M,R,function(W,X)S=S+1;if X=="meta"then V=V+1 else
U=U or(T~=nil and W~=T+1)T=W end end)
if U then R.blocks=S;local W,X;if S<=M.freeBlocks then W,X=C(M,S)end;if not W and X then
D(M,X,X+S-1)W,R=X,c(M,Q)R.blocks=S end
if W then B(M,R,W,V)H=H+S else G=G+1 end end end end;local P=b.stats(F,E)
if P.fragJumps==0 or G>0 and G==O then break end end;M.clean=true;k(M)end)if not K then return nil,tostring(L)end;local J=b.stats(F,E)
return{moved=H,before=I.fragmentation,left=G,after=
J and J.fragmentation or 0}end;return f end