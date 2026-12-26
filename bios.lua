-- SPDX-License-Identifier: GPL-3.0-or-later
-- Copyright (C) 2026 Discover! Interactive
-- TOS BIOS
-- Byte budget: the flashable copy is TOS-Release/bios.lua (this file run
-- through build/strip.lua --minify-vars, which removes ALL comments) and must
-- fit a 4 KiB EEPROM. Comments here are free; CODE bytes are not — keep
-- constructs lean (test_bios.lua enforces the budget).
local c,p=component,computer
-- Status colours, named once: ok/green, dim/grey, fail/red.
local l,G,D,R=c.list,0x00ff00,0xaaaaaa,0xff0000
local u=p.uptime()
local e=l("eeprom")()
-- EEPROM invokes can fail (removed mid-boot, hardware glitch). Guard both
-- accessors so the BIOS doesn't crash before we've drawn anything.
local function E(m,...)local o,v=pcall(c.invoke,e,m,...)if o then return v end end
-- The 256-byte EEPROM data field holds the boot address on the FIRST
-- LINE. Anything after a newline belongs to someone else — the kernel
-- anchors its manifest hash there (#SEC C1) — so read only line one, or
-- that anchor would be swallowed into the address and the BIOS would
-- lose its saved boot device on every boot. Old EEPROMs hold a bare
-- address with no newline, which this still reads unchanged.
p.getBootAddress=function()return(E("getData")or""):match("^[^\n]*")end
-- Writing a NEW boot device intentionally drops any trailing anchor: the
-- system it described is no longer the one booting. `doctor` then reports
-- the manifest as un-anchored and the operator re-anchors.
p.setBootAddress=function(a)return E("setData",a)end

-- GPU init. A GPU with NO screen must leave g nil: Q() below calls
-- g.fill/g.set unguarded and an unbound GPU raises "no screen".
local o,g=pcall(c.proxy,l("gpu")())
local s=l("screen")()
if not o or not s then g=nil end
-- y is the next free row. Row 1 is the POST line's own.
local w,h,d,y=50,16,1,2
if g then
 pcall(g.bind,s)
 -- Clamp BOTH axes (init.lua uses the same clamp); some T3 multi-seat
 -- screens report oversize maxResolution.
 local o,a,b=pcall(g.maxResolution)
 if o and a and b then w,h=math.min(80,a),math.min(25,b)end
 pcall(g.setResolution,w,h)
 o,a=pcall(g.getDepth)if o and a then d=a end
 pcall(g.setBackground,0)
 pcall(g.fill,1,1,w,h," ")
end
-- Draw line t on row r. T1 (1-bit) gets white. The body is pcall'd: a
-- screen/GPU pulled MID-BOOT otherwise raises "no screen" out of the BIOS as
-- a raw machine error. On failure the BIOS goes silent (g=nil) but keeps
-- booting. Nothing scrolls: the most this ever prints is row 1, a question
-- of three rows and a fault of three.
local function Q(t,f,r)
 if g and not pcall(function()
  g.setForeground(d<2 and 0xffffff or f)
  g.fill(1,r,w,1," ")g.set(1,r,t:sub(1,w))
 end)then g=nil end
end
local function P(t,f)Q(tostring(t),f,y)y=y+1 end
-- The POST line: one line, filled in as it goes, the way bootstrap.lua's
-- downloads do it. "POST" gets a dot for each thing that is really done --
-- screen, processor, memory, boot disk, /init.lua read and compiled, kernel
-- there -- and ends in OK or FAILED, so a machine that stops in the middle
-- shows how far it came.
local L="POST"
local function N(t,f)L=L..t Q(L,f or D,1)end
-- Wait for an actual KEY (ignore stray touch/component/network signals —
-- #118/#99/#101), then reboot. With `o` (the address of the disk that just
-- failed), d first makes the whole data field "SKP:<o>": no saved address,
-- so the next boot scans, and the scan passes that disk over for any other
-- bootable one, which then goes through the #SEC H1 approval below. K4,
-- I5 and I6 used to reboot onto the same saved disk for good, and the way
-- out was to pull the disk from the case. 32 is the D key, whatever Shift
-- or Caps Lock say. (test_bios.lua)
local function K(o)local e,_,c repeat e,_,_,c=p.pullSignal(1e9)until e=="key_down"if o and c==32 then p.setBootAddress("SKP:"..o)end p.shutdown(true)end

-- SRM Basic — the EEPROM half of System Repair & Maintenance. (Plain `--`,
-- not `--!`: this explanation is worth 62 EEPROM bytes to nobody, and the
-- dev copy you are reading is where it belongs. See the byte-budget note at
-- the top of the file.)
--
-- SRM Basic's remit is exactly the faults SRM Advanced can NEVER observe,
-- because the machine never got far enough to run it — a dead CPU arch, no
-- boot device, an unloadable kernel or init. Everything else (memory
-- headroom, disk usage, services, drifted files) is left to the on-disk half,
-- which has the storage to do it properly. That division is why this stays
-- small enough to fit beside a boot loader.
--
-- Every POST failure below is a NAMED fault with a single exit, F(), which
-- (1) parks the code where the on-disk SRM will find it, (2) names it on
-- screen, (3) beeps it for a box with no working display, and (4) halts.
--
-- Parking is the whole point of the split: the faults SRM Basic catches are
-- exactly the ones SRM Advanced can never observe, because the machine never
-- got far enough to run it. The EEPROM data field is the only storage that
-- survives a box whose disk is the problem, so the code goes on its OWN LINE
-- there — line 1 is the boot address (getBootAddress reads only line 1) and
-- line 2 is the kernel's TOS1 manifest anchor, so appending is safe and
-- neither is disturbed. Any previous SRM line is stripped first so codes
-- replace rather than accumulate. `srm status` reports the parked code on the
-- next successful boot and clears it.
--
-- Code = subsystem letter + beep count. The digit IS the number of short
-- beeps after the long one, so a screenless box still tells you which fault
-- it hit (this is why they aren't all "1"):
--   C1 CPU architecture   D2 no boot device   B3 TBFS boot blob
--   K4 kernel missing     I5 init unreadable  I6 init syntax
local function F(n,t,o)
 -- gsub returns (string,count); the concat below forces the string alone.
 local x=(E("getData")or""):gsub("\nSRM:%S*","")
 E("setData",x.."\nSRM:"..n)
 N("FAILED",R)
 P("SRM "..n..": "..tostring(t),0xff6600)
 P("Any key reboots. Then run 'srm'",D)
 if o then P("d: other disk",D)end
 p.beep(400,.4)
 for _=1,n:byte(2)-48 do p.beep(900,.1)end
 K(o)
end
N"."

-- Lua architecture probe: the kernel needs Lua 5.3 FEATURES (bitwise
-- syntax in kernel modules; string.pack in this BIOS's TBFS reader).
-- This is deliberately a PARSER-FEATURE probe, not a version compare:
-- the 5.4 architecture parses 5.3 syntax and carries every library TOS
-- uses, so it passes and boots (supported). Only a 5.2 CPU fails —
-- stop HERE with the fix instead of booting into a raw syntax-error
-- panic from a healthy disk.
if not load("return 1<<1")then F("C1","Lua 5.3+ CPU: sneak-click it to switch")end
N"."
-- The memory counted, and the interpreter named, for the finished line.
-- %.0f: a stick's size is not always a whole number of KB (OC scales it),
-- and %d refuses a fraction.
local M=("%s  %.0fK"):format(_VERSION,p.totalMemory()/1024)
N"."

-- What address x can boot: its filesystem proxy when it holds an /init.lua,
-- the TBFS boot blob (a string) when it is a raw drive carrying one, or
-- nothing. One pcall round the lot: a floppy yanked mid-scan makes the
-- component call RAISE, which would otherwise kill the BIOS instead of
-- skipping that device.
--
-- A raw drive's superblock is sector 1: "TBFS", ver(1), then fixed
-- little-endian fields — bootStart at 32, bootBlocks at 36 (blockfs
-- packSuper; block == sector, 0-indexed, so block b = sector b+1). The boot
-- region is a CONTIGUOUS sector run holding a 4-byte-LE-length-prefixed Lua
-- chunk (blockfs.writeBoot), so no TBFS parser is needed here — that's the
-- whole point of the design. unpack("<s4") raises on a region shorter than
-- its own length, which the pcall turns into "does not boot".
local function B(x)
 local o,v=pcall(function()
  local z=c.proxy(x)
  if z.exists then return z.exists("/init.lua")and z end
  local s,t=z.readSector(1),{}
  if s:sub(1,5)~="TBFS\1"then return end
  local b,n=("<I4I4"):unpack(s,32)
  for i=b+1,b+n do t[#t+1]=z.readSector(i)end
  s=("<s4"):unpack(table.concat(t))
  return s~=""and s
 end)
 return o and v
end
-- A disk's name for the screen: its label, or the start of its address.
local function V(f,a)
 local o,v=pcall(f.getLabel)
 return o and v or a:sub(1,8)
end

-- Find the boot device. Stored address first (managed FS or TBFS raw
-- drive — an EEPROM-committed target boots without prompting), then scan
-- managed filesystems, then raw drives (list(t,true): an EXACT match, as a
-- bare "drive" also returns tape_drive / disk_drive). Anything the scan
-- finds needs operator approval (#SEC H1 below).
--
-- k is the disks to pass over: the one a fault screen's d marked, the saved
-- one when d is held while the machine starts, and each one d turns down at
-- the question. When everything bootable has been passed over the list starts
-- again, so a machine's only disk is offered again rather than lost to D2.
local a,k,f=p.getBootAddress(),{}
k[a:match"^SKP:(.+)"or 0]=1
-- d held during POST: boot another disk without having to fail first. The
-- queue is read up to the first key and no further, and any other key goes
-- back, so a DEL meant for the System Configuration screen still gets there.
-- h: that d is still down. A key held repeats, and only its first press
-- counts, or it would turn down the question it led to as well.
local h
repeat
 local e,x,b,q=p.pullSignal(0)
 if e=="key_down"then
  if q==32 then k[a]=1 h=1 else p.pushSignal(e,x,b,q)end
  e=nil
 end
until not e
f=not k[a]and B(a)

-- #SEC H1 — fallback boot needs explicit approval: auto-booting (or
-- worse, auto-flashing setBootAddress for) the first bootable media let
-- anyone with a floppy — or now a raw drive — own the box on the next
-- power cycle. Y commits the EEPROM; Shift+Enter boots once (init.lua
-- refuses to parlay a one-time boot into a persistent rebind); d asks about
-- the next disk instead; any other key or the 30s timeout halts. The ADDRESS
-- is always on the question: a label is whatever the disk's owner wrote.
-- Shift is tracked as HELD state because OC delivers key_down(shift) BEFORE
-- key_down(enter) — probing after the fact can never see it. Codes:
-- 42=LShift, 54=RShift, 28=Enter, 32=D.
local one=false
while not f do
 local b,v
 for _,t in ipairs{"filesystem","drive"}do
  for x in l(t,true)do
   if not b and not k[x]then v=B(x)b=v and x end
  end
 end
 if b then
  y=2
  P("Boot drive changed: "..b:sub(1,8).." "..V(v,""),0xffaa00)
  P("Y=save Shift+Enter=once d=other disk, else halt",D)
  local t,sh=p.uptime()+30
  repeat
   local e,_,ch,q=p.pullSignal(t-p.uptime())
   if e=="key_down"then
    if q==42 or q==54 then sh=1
    elseif ch==89 or ch==121 then p.setBootAddress(b)f=v
    elseif q==28 and sh then one=true f=v
    elseif q==32 then if not h then k[b]=1 b=nil end h=1
    else break end
   elseif e=="key_up"then
    if q==32 then h=nil elseif q==42 or q==54 then sh=nil end
   end
  until f or not b or p.uptime()>=t
  -- The answer takes the question's second row.
  y=3
  if f then a=b P(one and"One-time boot"or"Boot drive saved",G)
  elseif b then P("Boot cancelled",R)K()end
 elseif next(k)then k={}
 else F("D2","Need an /init.lua disk or a TBFS drive")end
end
N"."

-- Depth + boot mode are final now; only _BIOS_CY still moves (set at
-- the handoff below).
_G._BIOS_DEPTH=d
_G._BIOS_ONETIME=one

-- The end of a good POST: the line in full. "POST: OK" when it was over in
-- under half a second, too quick for anyone to have seen the dots -- which is
-- the ordinary case: 0.30 s on a Tier 3 CPU and 0.35 s on a Tier 1, measured
-- on the emulator from the BIOS's first instruction to here. A machine that
-- was asked a question, or is that slow, keeps its dots.
-- Under a tenth of its energy the machine may well go out before it is up,
-- and nothing else on a computer says why (the kernel watches a tablet's
-- battery only). Then one beep, the way a 5150 told you the board came up.
-- pcall'd because this is the LAST thing before handing off: a box whose
-- beep() is missing must still boot.
local function O(t)
 if p.uptime()-u<.5 then L="POST: "end
 N("OK  "..M.."  Booting "..t,G)
 if p.energy()<p.maxEnergy()/10 then P("Low power: this machine may stop",0xffaa00)end
 pcall(p.beep)
 _G._BIOS_CY=y
end

-- ── TBFS raw-drive boot ─────────────────────────────────────
-- The blob embeds the blockfs driver + stage-2 bootstrap: it mounts the
-- drive as root, sets _G._TOS_UNMANAGED_ROOT, and runs /init.lua itself.
if not f.open then
 -- Text mode only — no bytecode may enter the boot path (see below).
 local n,r=load(f,"=tbfs-boot","t")
 if not n then F("B3",r)end
 N"."
 O("raw "..a:sub(1,8))
 -- Hand the CHOSEN drive to the bootstrap. getBootAddress may still
 -- point at a managed FS (fresh deploy, EEPROM never committed) and a
 -- blind first-drive scan could mount the wrong volume on a multi-drive
 -- box.
 _G._TBFS_BOOT_DRIVE=a
 -- f is the blob's source, and this frame outlives the whole session.
 f=nil
 n,r=pcall(n)
 if not n then P("TBFS boot failed: "..tostring(r),R)end
 K()
end

-- ── Managed-FS POST + boot ──────────────────────────────────
-- (/init.lua presence was already the selection criterion; the read and the
-- load still catch removal/unreadability/corruption.)
--
-- Chunk list + table.concat, NOT z=z..chunk: repeated concat churns
-- O(n^2) garbage and can OOM a low-RAM box before any of TOS's
-- resilience layers exist.
local z={}
if not pcall(function()
 local q=f.open("/init.lua")
 repeat local x=f.read(q,4096)z[#z+1]=x until not x
 f.close(q)
end)or#z<1 then F("I5","cannot read /init.lua",a)end
z=table.concat(z)
-- Text mode only: reject bytecode so a tampered /init.lua can't smuggle
-- in pre-compiled chunks (bytecode skips Lua's validity checks).
local n,r=load(z,"=init.lua","t")
if not n then F("I6",r,a)end
N"."
-- K4 IS FOR A TOS DISK, AND ONLY A TOS DISK.
--
-- This check used to run before the file was even opened, on any disk the
-- scan had picked -- and the scan picks by /init.lua alone, which OpenOS
-- has too. So flashing this EEPROM made the machine refuse to boot
-- OpenOS: /init.lua found, /tos/kernel/init.lua absent, halt. Operator
-- report, and they were right to blame the BIOS. A BIOS that will not
-- boot a bootable disk is not a BIOS.
--
-- The kernel is owed by the /init.lua that CANNOT run without it, which
-- is ours; naming that fault before it becomes a panic is what SRM Basic
-- is for. Testing the file we just read rather than a /tos directory
-- also survives a half-deleted install, where leftovers would otherwise
-- keep condemning a disk that boots fine.
if z:find("TOS",1,true)and not f.exists("/tos/kernel/init.lua")then F("K4","/tos/kernel/init.lua is missing",a)end
N"."
O(V(f,a))
-- `return`, not a plain call: a tail call gives up this frame, and with it
-- the whole source of /init.lua (z), which a plain call held in memory for as
-- long as the machine ran.
return n(f)
