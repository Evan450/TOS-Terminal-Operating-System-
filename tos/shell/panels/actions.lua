-- SPDX-License-Identifier: GPL-3.0-or-later
-- Copyright (C) 2026 Discover! Interactive
-- ╔══════════════════════════════════════════════════════════╗
-- ║  TOS Shell - Actions: what can be done, in words         ║
-- ║                                                          ║
-- ║  One table of everyday jobs and the command line each    ║
-- ║  is. The form that asks for what a line leaves open is   ║
-- ║  made from the line, so a new job is one more row here   ║
-- ║  and no code. The tab with the list is actionsapp.lua,   ║
-- ║  the command actionscmd.lua. Nothing here does a job:    ║
-- ║  the line that comes out goes through the executor, with ║
-- ║  the tier checks of typing it.                           ║
-- ║                                                          ║
-- ║  A row:  id|who|what it does|command line|good to know   ║
-- ║    who   the least tier (0 guest, 1 user, 2 admin, 3     ║
-- ║          root), or "a" for who may manage accounts. The  ║
-- ║          command's own tier and needs count as well.     ║
-- ║          "!" after it: ask first. "@TOKEN" at the end:   ║
-- ║          what the machine has to have (commands.needMet) ║
-- ║    in the command line                                   ║
-- ║      {Name}          a word, asked for                   ║
-- ║      {Name*}         one that can be left out            ║
-- ║      {Name:/home}    with this in it at first; :%here is ║
-- ║                      the folder, :%file the file that is ║
-- ║                      lit in the file list                ║
-- ║      {Name=a,b}      one of these                        ║
-- ║      {Name@users}    one of a live list (LISTS, below)   ║
-- ║      {Name+--force}  yes or no, and yes adds --force     ║
-- ║  "#id|Subject" starts a subject.                         ║
-- ║                                                          ║
-- ║  Loaded by the tab or the command, and given back.       ║
-- ╚══════════════════════════════════════════════════════════╝

local helpers = require("shell.panels.helpers")

local M = {}

local DATA = [[
#accounts|Accounts
passwd|1|Change my password|passwd|It asks for the old one first.
password|2|Change somebody's password|passwd {Account@users}|For somebody who has forgotten it.
adduser|a|Add an account|useradd {Name}|It asks for a password, twice.
lock|a|Lock an account|usermod {Account@users} lock|Nobody can log in with it until it is unlocked.
unlock|a|Unlock an account|usermod {Account@locked} unlock|
rank|a|Change what an account may do|usermod {Account@users} {Becomes=user,admin,root}|An admin looks after the machine. Root may do everything.
deluser|a|Delete an account|userdel {Account@users}|Its folder stays.
users|2|See the accounts|users|
manage|3|Say who manages accounts|users manage {Who=root,admins}|Admins then manage ordinary accounts, and no others.
#files|Files
find|0|Find a file|find -name {Name} {In folder:%here}|* stands for anything, as in *.txt
grep|0|Find a word in a file|grep -i {Word} {File:%file}|
size|0|See how big a folder is|du {Folder:%here}|
trash|1|See what is in the trash|trash|
restore|1|Get a file back from the trash|trash restore {File@trash} {To folder*}|It goes back where it was, or to the folder you name.
empty|1!|Empty the trash|trash empty|What is in it cannot be brought back.
encrypt|1|Encrypt a file|vault encrypt-in-place {File:%file}|Forget the passphrase, lose the file. Weak without a Tier 2 data card.
decrypt|1|Decrypt a file|vault decrypt-in-place {File:%file}|
compress|1|Make a file smaller|compress {File:%file}|
decompress|1|Unpack a .tcz file|decompress {File:%file}|
#disks|Disks
space|0|See how full the disks are|df|
disks|2|See the disks that are in|disk|
eject|2|Take a disk out|disk eject {Disk@mounts}|Do this before it leaves the drive.
mount|2|Put a disk into the file system|mount {Disk@disks} {At folder:/mnt/disk}|For one that was taken out and is still in the drive.
format|2@module:blockfs|Format a raw drive|drive format {Drive@drives} {Name*}|Everything on it is destroyed. It asks once more.
attach|2@module:blockfs|Use a raw drive|drive mount {Drive@drives}|It has to be formatted.
pool|2|Make one folder of several disks|jbod create {At folder:/mnt/pool} {First disk@pool} {Second disk@pool}|TOS leaves its own disk out. What is on them stays, and shows in both places.
apart|2|Take such a folder apart|jbod destroy {Folder@pools}|What is on the disks stays on them.
#backup|Backups
backup|2|Back up a folder|backup snapshot {Folder:/home} {Into file}|Best on another disk, as /mnt/disk/home.bak. It replaces an older one.
inspect|2|Look into a backup|backup inspect {Backup file:%file}|
unbackup|2|Bring files back from a backup|backup restore {Backup file:%file} {To folder*} {Replace what is there+--force}|They go back where they were, or to the folder you name.
#net|Network
scan|1|Look for machines|net scan|
peers|1|See the machines that were found|net peers|With what each may do here.
trust|2|Trust a machine|net trust {Machine@strangers} full|It can chat and mail with you, and use what this machine shares.
untrust|2|Stop trusting a machine|net revoke {Machine@trusted}|
asktrust|1|Ask a machine to trust this one|net request {Machine@peers}|Its admin finds that under "See who asks to be trusted".
askers|1|See who asks to be trusted|net requests|
block|2|Block a machine|net block {Machine@peers}|Nothing it sends is listened to.
netname|2|Give a machine a name|net alias add {Name} {Machine@peers}|
code|2|Pair two machines: get a code|net pair start {Machine@trusted}|For two that trust each other and still have no shared secret.
pair|2|Pair two machines: type the code|net pair {Machine@trusted} {Code}|The code is on the other machine.
ping|1|See whether a machine answers|ping {Machine@peers}|
chat|1|Chat|chat|
mail|1|Read and write mail|mail|
notify|1|Tell everybody at this machine|notify {Message}|A box on each of its screens.
hostname|2|Name this machine|hostname {Name}|Other machines see it.
#share|Sharing
shares|2|See what is shared|netfs|
use|2|Use a folder of another machine|netfs mount {Machine@trusted} {Share} {At folder:/mnt/share}|The share has the name its admin gave it.
unuse|2|Stop using a shared folder|netfs umount {Folder@shares}|
exports|3|Change what this machine shares|edit /etc/netfs-exports.cfg|Type "protect off" first, or it will not save. "man netfs" says how.
fetch|2|Copy a file from another machine|scp {Machine@trusted}:{Its file:/public/} {Save as}|Only what is in its /public can be had.
#services|Services and timed jobs
services|1|See the services|service|
start|2|Start a service|service start {Service@stopped}|
stop|2|Stop a service|service stop {Service@running}|It starts again at the next boot.
restart|2|Restart a service|service restart {Service@running}|
enable|2|Let a service start at boot|service enable {Service@services}|
disable|2|Keep a service from starting at boot|service disable {Service@services}|It is stopped now too.
jobs|2|See the timed jobs|cron|
addjob|2|Run a script again and again|cron add {Name} {Seconds between:300} {Script}|A .lua file with its whole path, as /home/bob/tidy.lua.
deljob|2|Stop a timed job|cron rm {Job@jobs}|
monitor|0|See the running programs, or end one|monitor|
#addons|Add-ons
addons|1|See what is installed|pkg list|
search|1|Look for an add-on|pkg search {Word}|
install|2|Install from a disk|pkg install|It looks at every disk that is in, and asks.
download|2@component:internet|Install from the internet|pkg fetch {Name}|
upgrade|2|Bring the add-ons up to date|pkg upgrade --all|From the disks that are in, and over an internet card.
switchon|2|Switch an add-on on|pkg enable {Add-on@packages}|
switchoff|2|Switch an add-on off|pkg disable {Add-on@packages}|
remove|2|Remove an add-on|pkg uninstall {Add-on@packages}|
#mine|For me
settings|0|Set up colours, status bar, Desktop|settings|
theme|1|Change the colours|theme set {Colours@themes}|
lang|0|Change the language|lang {Language@langs}|
shortcut|1|Put a command on the Desktop|desktop add {Name} {Command}|
alias|1|Make a short name for a command|alias {Short name} {Command}|
unalias|1|Forget a short name|unalias {Short name@aliases}|
atlogin|1|Run a command at every login|profile startup add {Command}|
keys|0|See the keys|keys|
tutorial|0|Take the tour|tutorial|
#machine|This machine
about|0|See what this machine is|about|
doctor|1|See whether everything is well|doctor|
log|2|Read what happened|log|
verify|2|Check the files of TOS|verify|
baseline|2|Remember the system as it is now|srm baseline {Keep copies+--full}|The files TOS starts with. "srm scan" shows what changed, copies repair it.
repair|2|Repair the files of TOS|srm repair {Put back what changed+--restore}|What changed comes from the copies that "Remember the system" can keep.
res|2|Change the size of the screen|screen res {Size=auto,max,160x50,80x25,50x16}|
clock|2|Set the clock|date tz {Hours to add:0}|The clock of the world cannot be set, only what is added to it.
power|2|Save power|optimize power {How=balanced,save,off}|
boot|2|Change how it starts|bootsettings|
logout|0|Log out|logout|
reboot|0!|Restart the machine|reboot|It stops for everybody who uses it.
shutdown|0!|Turn the machine off|shutdown|It stops for everybody who uses it.
]]

local function tr(key, default, ...)
  local ok, i18n = pcall(require, "kernel.i18n")
  if ok and i18n and i18n.t then return i18n.t(key, default, ...) end
  return select("#", ...) > 0 and string.format(default, ...) or default
end

--- The words of the table, out of usr/lang/<language>/actions.lang, read when
--- the list is made and gone with this module.
--! Not through i18n.t: it remembers every key and its English for `lang dump`,
--! and the ones here would stay in memory after the tab is closed.
local words, wordsFor = {}, "en"
local function say(key, default) return words[key] or default end

local lower = require("shell.panels.textcol").lower

-- ============================================================
-- Rows
-- ============================================================

--- A row in its parts: id, who, label, command line, note; and for the row of
--- a subject: nil, nil, its name.
function M.read(row)
  if row:byte() == 35 then
    local id, name = row:match("^#(%w+)|(.*)$")
    return nil, nil, say("g." .. id, name)
  end
  local id, who, label, run, note = row:match("^(.-)|(.-)|(.-)|(.-)|(.*)$")
  return id, who, say(id, label), run, note ~= "" and say("n." .. id, note) or ""
end

--- Whether the person here can use this row, on this machine.
local function may(S, row)
  local who, run = row:match("^.-|(.-)|.-|(.-)|")
  local least, _, token = who:match("^(%w)(!?)@?(.*)$")
  local tier = helpers.liveTier(S)
  if least == "a" then
    local cfg = S.SC or (_G._TOS and _G._TOS.config)
    least = cfg and cfg.get and cfg.get("accountAdmins") == true and 2 or 3
  end
  if tier < tonumber(least) then return false end
  local commands = require("shell.panels.commands")
  local name = run:match("^%S+")
  local e = commands.entry(name)
  if e and (e.tier or 0) > tier then return false end
  return commands.needMet(commands.NEEDS[name]) and commands.needMet(token ~= "" and token or nil)
end

--- Every row for the person here, each subject's before the first of its own.
function M.all(S)
  local ok, i18n = pcall(require, "kernel.i18n")
  if ok and i18n.part and i18n.language() ~= wordsFor then
    wordsFor, words = i18n.language(), i18n.part("actions")
  end
  local out, subject, at = {}, nil, 1
  while true do
    --! Plain: DATA is long, and OC runs a pattern over a long string in Lua.
    local stop = DATA:find("\n", at, true)
    if not stop then return out end
    local row = DATA:sub(at, stop - 1)
    at = stop + 1
    if row:byte() == 35 then subject = row
    elseif may(S, row) then
      if subject then out[#out + 1] = subject; subject = nil end
      out[#out + 1] = row
    end
  end
end

--- The rows of `all` with every word of `words` in them, or in their subject.
function M.filter(all, words)
  local want = {}
  for w in lower(words):gmatch("%S+") do want[#want + 1] = w end
  if #want == 0 then return all end
  local out, subject, under = {}, nil, ""
  for _, row in ipairs(all) do
    local id, _, label, run, note = M.read(row)
    if not id then subject, under = row, lower(label)
    else
      local text = lower(table.concat({ label, run, note, under }, " "))
      local hit = true
      for _, w in ipairs(want) do hit = hit and text:find(w, 1, true) ~= nil end
      if hit then
        if subject then out[#out + 1] = subject; subject = nil end
        out[#out + 1] = row
      end
    end
  end
  return out
end

--- Which of `rows` is called by `words`, for whom typing "unlock" finds
--- "Lock an account" too, whose note has the word. Nil when none is.
function M.named(rows, words)
  words = lower(words)
  for i, row in ipairs(rows) do
    local id, _, label = M.read(row)
    if id and lower(label):find(words, 1, true) then return i end
  end
end

--- The row called `name`, if the person here can use it.
function M.find(S, name)
  for _, row in ipairs(M.all(S)) do
    if M.read(row) == name:lower() then return row end
  end
end

--- The command line as it is written about: usermod ACCOUNT lock.
function M.shape(run)
  return (run:gsub("{(.-)}", function(blank)
    local label, op, rest = blank:match("^([^@=+*:]+)([@=+*:]?)(.*)$")
    if op == "+" then return "[" .. rest .. "]" end
    if op == "=" and #rest <= 20 then return (rest:gsub(",", "|")) end
    label = lower(label):upper():gsub(" ", "-")
    return op == "*" and "[" .. label .. "]" or label
  end))
end

-- ============================================================
-- What can be chosen from
-- ============================================================
-- Each answers what goes into the line, how each is shown (or nil), and what
-- to say when there is nothing.

local LISTS = {}

local function kernel(S, name) return helpers.requireRoomy(S, "kernel." .. name) end

--- Two lists out of { { value, shown }, ... }.
local function split(rows, none)
  local values, says = {}, {}
  for i, r in ipairs(rows) do values[i], says[i] = tostring(r[1]), tostring(r[2] or r[1]) end
  return values, says, none
end

--- The least first: root is not what a hand should find lit. Not who outranks
--- the person here: the commands refuse those, passwd after two passwords.
local function accounts(S, which, none)
  local rows, names = {}, { [0] = "guest", "user", "admin", "root" }
  local U = S.U
  local all = U and U.list and U.list() or {}
  table.sort(all, function(a, b)
    if a.tier ~= b.tier then return a.tier < b.tier end
    return a.username < b.username
  end)
  for _, u in ipairs(all) do
    if which(u) and u.tier <= helpers.liveTier(S) then
      local rank = names[u.tier]
      rows[#rows + 1] = { u.username, u.username .. (rank ~= u.username and " · " .. rank or "") .. (u.locked and ", locked" or "") }
    end
  end
  return split(rows, none)
end
function LISTS.users(S)
  return accounts(S, function(u) return u.tier > 0 end, say("none.users", "there is no account"))
end
function LISTS.locked(S)
  return accounts(S, function(u) return u.locked end, say("none.locked", "no account is locked"))
end

function LISTS.trash(S)
  local ok, trash = kernel(S, "trash")
  local rows = {}
  for i, t in ipairs(ok and trash.list and trash.list(helpers.sessionOf(S)) or {}) do
    if i > 64 then break end
    rows[i] = { t.name, t.name .. " · " .. tostring(t.origin) }
  end
  return split(rows, say("none.trash", "the trash is empty"))
end

local function services(S, which, none)
  local rows, known = {}, {}
  local ok, rc = kernel(S, "rc")
  for _, list in ipairs(ok and { rc.list(), rc.saved and rc.saved() or {} } or {}) do
    for _, s in ipairs(list) do
      if not known[s.name] then
        known[s.name] = true
        if which(s) then
          rows[#rows + 1] = { s.name, s.name .. " · " .. (s.running and "running" or "stopped")
            .. (s.enabled == false and ", off at boot" or "") }
        end
      end
    end
  end
  return split(rows, none)
end
function LISTS.services(S)
  return services(S, function() return true end, say("none.services", "there is no service"))
end
function LISTS.running(S)
  return services(S, function(s) return s.running end, say("none.running", "no service is running"))
end
function LISTS.stopped(S)
  return services(S, function(s) return not s.running end, say("none.stopped", "no service is stopped"))
end

function LISTS.jobs(S)
  local ok, cron = kernel(S, "cron")
  local rows = {}
  for i, j in ipairs(ok and cron.list() or {}) do
    rows[i] = { j.id, j.name .. " · every " .. tostring(j.interval) .. " s" }
  end
  return split(rows, say("none.jobs", "there is no timed job"))
end

--- The mounts but the root's. A share of another machine is "netfs:...".
local function mounts(S, shares, none)
  local rows = {}
  for _, m in ipairs(S.F.mounts and S.F.mounts() or {}) do
    local far = tostring(m.address):sub(1, 6) == "netfs:"
    if m.mountPoint ~= "/" and far == shares then
      rows[#rows + 1] = { m.mountPoint, m.mountPoint .. " · " .. tostring(m.label or "") }
    end
  end
  return split(rows, none)
end
function LISTS.mounts(S)
  return mounts(S, false, say("none.mounts", "no other disk is in the file system"))
end
function LISTS.shares(S)
  return mounts(S, true, say("none.shares", "no shared folder is in use"))
end

local function devices(S, kind, none)
  local component, rows, used = require("component"), {}, {}
  for _, m in ipairs(S.F.mounts and S.F.mounts() or {}) do used[m.address or ""] = true end
  local tmp = require("computer").tmpAddress
  if tmp then used[tmp() or ""] = true end
  for addr in component.list(kind, true) do
    if not used[addr] then
      local ok, px = pcall(component.proxy, addr)
      local label = ok and px and px.getLabel and px.getLabel()
      rows[#rows + 1] = { addr:sub(1, 8), addr:sub(1, 8) .. " · " .. (label or say("nolabel", "no label")) }
    end
  end
  table.sort(rows, function(a, b) return a[1] < b[1] end)
  return split(rows, none)
end
function LISTS.disks(S)
  return devices(S, "filesystem", say("none.disks", "every disk that is in is in use already"))
end
function LISTS.drives(S)
  return devices(S, "drive", say("none.drives", "there is no raw drive that is not in use"))
end

--! Not `disks`: TOS mounts what is in, and `jbod create` takes a disk from
--! where it is, so that list was empty with two there to pool. Without the
--! disks the command refuses. (test_actions.lua)
function LISTS.pool(S)
  local component, rows, at = require("component"), {}, {}
  local TOS, tmp = _G._TOS or {}, require("computer").tmpAddress
  local out = { [TOS.bootAddr or ""] = true, [TOS.overlay and TOS.overlay.disk or ""] = true, [tmp and tmp() or ""] = true }
  for _, m in ipairs(S.F.mounts and S.F.mounts() or {}) do
    if not at[m.address or ""] then at[m.address or ""] = m.mountPoint end
  end
  for addr in component.list("filesystem", true) do
    if not out[addr] then rows[#rows + 1] = { addr:sub(1, 8), addr:sub(1, 8) .. " · " .. (at[addr] or say("nolabel", "no label")) } end
  end
  table.sort(rows, function(a, b) return a[1] < b[1] end)
  return split(#rows > 1 and rows or {}, say("none.pool", "it takes two disks besides the one TOS starts from"))
end

function LISTS.pools(S)
  local jb, rows = S.K.getJBOD and S.K.getJBOD(), {}
  for i, p in ipairs(jb and (jb.loadConfig(S.F) or {}).pools or {}) do
    rows[i] = { p.mount, p.mount .. " · " .. #(p.members or {}) }
  end
  return split(rows, say("none.pools", "no folder of several disks was made"))
end

--- Machines heard since the start, and those this one knows from before.
local function machines(S, lo, hi, none)
  local rows, seen = {}, {}
  local NM = S.NM
  local trust = NM and NM.getTrust and NM.getTrust()
  local names = NM and NM.aliases
  local function add(addr, host)
    if type(addr) ~= "string" or seen[addr] then return end
    seen[addr] = true
    local level = trust and trust.getLevel and trust.getLevel(addr) or 0
    if level < lo or level > hi then return end
    -- Not the name it gives itself, which any machine can take: what this one
    -- calls it, or its address, of which the start will do once it is on record.
    local alias = names and names.aliasOf and names.aliasOf(addr)
    rows[#rows + 1] = { alias or trust and trust.getPeer and trust.getPeer(addr) and addr:sub(1, 8) or addr,
      (alias or host or "?") .. " · " .. addr:sub(1, 8) .. (level >= 2 and " · trusted" or level < 0 and " · blocked" or "") }
  end
  for _, p in ipairs(NM and NM.peers and NM.peers() or {}) do add(p.addr, p.hostname) end
  for _, p in ipairs(trust and trust.listPeers and trust.listPeers() or {}) do add(p.address, p.hostname) end
  return split(rows, none)
end
local UNHEARD = "no machine was heard yet: look for machines first"
function LISTS.peers(S) return machines(S, -1, 9, say("none.peers", UNHEARD)) end
function LISTS.strangers(S)
  return machines(S, -1, 1, say("none.strangers", "every machine that was heard is trusted: look for machines first"))
end
function LISTS.trusted(S) return machines(S, 2, 9, say("none.trusted", "no machine is trusted yet")) end

function LISTS.packages(S)
  local rows = {}
  local pkg = helpers.mayHavePackages() and _G._TOS.pkg
  for i, p in ipairs(pkg and pkg.list and pkg.list() or {}) do
    rows[i] = { p.name, p.name .. " · " .. tostring(p.version or "?") .. (p.enabled == false and " · off" or "") }
  end
  return split(rows, say("none.packages", "no add-on is installed"))
end

function LISTS.themes(S)
  local ok, theme = kernel(S, "theme")
  return ok and theme.list() or {}, nil, ""
end

function LISTS.langs(S)
  local ok, i18n = kernel(S, "i18n")
  local rows = {}
  for i, l in ipairs(ok and i18n.available() or {}) do rows[i] = { l.code, l.name } end
  return split(rows, "")
end

function LISTS.aliases(S)
  local rows = {}
  local profile = _G._TOS and _G._TOS.profile
  local p = profile and profile.load(helpers.sessionOf(S))
  for name, line in pairs(p and p.aliases or {}) do rows[#rows + 1] = { name, name .. " · " .. line } end
  table.sort(rows, function(a, b) return a[1] < b[1] end)
  return split(rows, say("none.aliases", "there is no short name"))
end

-- ============================================================
-- The form of a row
-- ============================================================

--- What the line leaves open, as fields for form.ask; nil and why, when there
--- is nothing to choose from.
function M.fields(S, run)
  local fields, asked = {}, {}
  for blank in run:gmatch("{(.-)}") do
    local label, op, rest = blank:match("^([^@=+*:]+)([@=+*:]?)(.*)$")
    local f = { label = say("f." .. label, label), max = 200 }
    if op == "@" then
      local values, says, none = LISTS[rest](S)
      if #values == 0 then return nil, none end
      -- The second question with the same list begins at another answer.
      asked[rest] = (asked[rest] or 0) + 1
      f.choices, f.says, f.value = values, says, values[asked[rest]]
    elseif op == "=" then
      f.choices = {}
      for one in rest:gmatch("[^,]+") do f.choices[#f.choices + 1] = one end
    elseif op == "+" then
      f.choices, f.says = { "", rest }, { say("no", "no"), say("yes", "yes") }
    elseif op == ":" then
      f.value = rest
      if rest == "%here" then f.value = S.cwd
      elseif rest == "%file" then
        local path, file = helpers.selPath(S)
        f.value = file and not file.dir and path or ""
      end
    end
    f.free = op == "*" or op == "+"
    fields[#fields + 1] = f
  end
  return fields
end

--- The command line with `values` in it. Each is one word of it, whatever it
--- holds. With `draft`, what is not there yet is named: useradd NAME.
function M.line(run, values, draft)
  local i = 0
  return (run:gsub("( ?){(.-)}", function(space, blank)
    i = i + 1
    local v = values[i] or ""
    if v == "" then
      if not draft or blank:find("[*+]") then return "" end
      return space .. M.shape("{" .. blank .. "}")
    end
    return space .. helpers.quoteWord(v)
  end))
end

--- Ask what `row` needs and answer the command line; nil when the person left,
--- or nil and why there is nothing to ask for.
function M.ask(S, row)
  local _, who, label, run, note = M.read(row)
  local fields, none = M.fields(S, run)
  if not fields then return nil, none end
  local go, leave = tr("act.do", "Do It"), tr("desk.key.cancel", "Cancel")
  if #fields == 0 then
    if who:find("!", 1, true) and not require("shell.panels.dialogs").confirm(S, note ~= "" and note or label,
      { title = label, yes = go, no = leave }) then return nil end
    return run
  end
  local form = require("shell.panels.form")
  package.loaded["shell.panels.form"] = nil
  -- The note as it wraps in the box, and two rows for the command line.
  local noteH = 2 + (note ~= "" and #require("shell.panels.dialogs").wrapText(note, math.min(60, S.W - 4)) or 0)
  local values = form.ask(S, {
    title = label, fields = fields, buttons = { go, leave }, noteH = noteH,
    note = function(v)
      return (note ~= "" and note .. "\n" or "") .. tr("menu.type", "Or type: %s", M.line(run, v, true))
    end,
    check = function(v)
      for i, f in ipairs(fields) do
        if not f.free and not v[i]:find("%S") then
          return nil, tr("desk.needs", "%s is needed", f.label), i
        end
      end
      return true
    end,
  })
  return values and M.line(run, values) or nil
end

return M
