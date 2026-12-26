-- ╔══════════════════════════════════════════════════════════════╗
-- ║  Test: Actions, what can be done without knowing the command  ║
-- ║                                                               ║
-- ║  The table (panels/actions.lua), its tab, the box that asks   ║
-- ║  and the `actions` command, at fixture_shell.lua's seat.      ║
-- ║  Every row is run once with an answer from its own lists, as  ║
-- ║  the person who is shown it: a row whose command refuses that ║
-- ║  person, or does not know its own words, fails here.          ║
-- ╚══════════════════════════════════════════════════════════════╝
-- Run: lua usr/lib/tests/test_actions.lua   (from TOS-Dev)

local passed, failed = 0, 0
local function test(name, cond, detail)
  if cond then passed = passed + 1; print("  PASS: " .. name)
  else
    failed = failed + 1
    print("  FAIL: " .. name .. (detail ~= nil and ("  (" .. tostring(detail) .. ")") or ""))
  end
end
local function eq(name, want, got)
  test(name, want == got, "expected " .. tostring(want) .. ", got " .. tostring(got))
end
local function has(s, w) return tostring(s):find(w, 1, true) ~= nil end
local here = ((arg and arg[0]) or ""):gsub("[^/\\]*$", "")
local bench = dofile(here .. "fixture_shell.lua")

local BRAVO, FAR = "aaaaaaaa-1111-4111-8111-111111111111", "bbbbbbbb-2222-4222-8222-222222222222"
local config = {}
local function seat(user, more)
  local o = { user = user, ui = "panels", put = { ["/home/alice/a b.txt"] = "hello\n" },
    net = {
      peers = function() return { { addr = BRAVO, hostname = "bravo" }, { addr = FAR, hostname = "tos" } } end,
      getTrust = function() return require("kernel.net.trust") end,
      scan = function() return {} end, discover = function() end, requestTrust = function() return true end,
      status = function() return { hostname = "x", fullAddress = BRAVO } end,
    },
    config = { get = function(k) return config[k] end, set = function() end, save = function() return true end,
      getAll = function() return {} end, deviceType = function() return "computer" end },
    before = function(B)
      local rc = require("kernel.rc")
      rc.init({ fs = B.fs, users = B.users, process = package.loaded["kernel.process"] })
      require("kernel.log").attachFile(B.fs, "/var/log/kernel.log")
      B.K.getLog = function() return require("kernel.log") end
    end }
  for _, n in ipairs({ "one", "two" }) do
    o.put["/etc/rc.d/" .. n .. ".lua"] = "return { name = '" .. n .. "', start = function() end, stop = function() end }"
  end
  for k, v in pairs(more or {}) do o[k] = v end
  return bench.new(o)
end
local function front(b) return b.S.tabs[b.S.activeTab] end
local function actions() return require("shell.panels.actions") end
local function row(b, id) return actions().find(b.S, id) end
local function last(b) local r = b.rows(); return r[#r] end
local function answer(b)
  local out = {}
  for i, l in ipairs(front(b).answer and front(b).answer.lines or {}) do out[i] = tostring(l[1]) end
  return table.concat(out, "\n")
end
local function locked(b, who)
  for _, u in ipairs(b.users.list()) do if u.username == who then return u.locked end end
end
local function wipe(b) while front(b).query ~= "" do b.key("back") end end
--- F9, the menu with this name, and the entry with this one; Enter on it.
local function choose(b, menu, label)
  b.send("key_down", "kb", 0, 67, "player")
  for i, m in ipairs(require("shell.panels.draw").menus(b.S)) do
    if m.label == menu then
      b.S.menuIdx = i; b.key("enter")
      for k, it in ipairs(m.items) do if it.label == label then b.S.menuSel = k; b.key("enter"); return it end end
    end
  end
end

print("=== a row, and the line it makes ===")
local b = seat("alice")
local act = actions()
do
  local id, who, label, run, note = act.read("lock|a|Lock an account|usermod {Account@users} lock|Nobody can log in.")
  eq("a row in its parts", "lock a Lock an account usermod {Account@users} lock Nobody can log in.",
    table.concat({ id, who, label, run, note }, " "))
  eq("as it is written about", "usermod ACCOUNT lock", act.shape(run))
  eq("...with what may be left out", "backup restore BACKUP-FILE [TO-FOLDER] [--force]",
    act.shape("backup restore {Backup file:%file} {To folder*} {Replace what is there+--force}"))
  eq("...and a short choice", "users manage root|admins", act.shape("users manage {Who=root,admins}"))
  eq("answers are one word each", "alias ll 'ls -l; rm x'", act.line("alias {Short name} {Command}", { "ll", "ls -l; rm x" }))
  eq("what is left out leaves no gap", "a /x --f", act.line("a {One} {Two*} {Yes+--f}", { "/x", "", "--f" }))
  eq("a blank inside a word", "scp bravo:/public/x y", act.line("scp {M}:{F} {S}", { "bravo", "/public/x", "y" }))
  eq("not answered yet: named", "useradd NAME", act.line("useradd {Name}", { "" }, true))
  local f = act.fields(b.S, "x {A=one,two} {B:%here} {C+--now} {D*} {E:%file}")
  eq("a choice of two", "one two", table.concat(f[1].choices, " "))
  eq("the folder that is open", b.S.cwd, f[2].value)
  test("yes or no", f[3].choices[1] == "" and f[3].choices[2] == "--now" and f[3].says[1] == "no")
  test("one that can be left out", f[4].free and not f[1].free)
  b.select("a b.txt")
  eq("the file that is lit", "/home/alice/a b.txt", act.fields(b.S, "x {E:%file}")[1].value)
end

print("=== who sees what ===")
do
  local function count(x)
    local n, heads = 0, 0
    for _, r in ipairs(act.all(x.S)) do if act.read(r) then n = n + 1 else heads = heads + 1 end end
    return n, heads
  end
  local user, heads = count(b)
  test("a user has no account to add, disk to format or service to stop",
    not row(b, "adduser") and not row(b, "format") and not row(b, "stop"))
  test("what a machine shares is for root, who can save it", not row(seat("adam"), "exports") and row(seat("root"), "exports"))
  b = seat("alice"); act = actions()
  test("...and has the files, the trash and their password", row(b, "find") and row(b, "trash") and row(b, "passwd"))
  local empty
  local all = act.all(b.S)
  for i, r in ipairs(all) do if not act.read(r) and (not all[i + 1] or not act.read(all[i + 1])) then empty = r end end
  test("no subject without a row", heads > 3 and empty == nil, empty)
  test("without an internet card nothing is installed from the internet", not row(b, "download"))
  local g = seat("guest")
  test("a guest has less", count(g) < user and not row(g, "trash"), count(g))
  local a = seat("adam")
  test("an admin has more, and not the accounts", count(a) > user and row(a, "stop") and not row(a, "adduser"))
  local f = act.fields(a.S, "passwd {Account@users}")
  eq("...who is offered nobody that outranks them", "alice bob adam", table.concat(f[1].choices, " "))
  config.accountAdmins = true
  test("...unless root let the admins have them", row(a, "adduser") and not row(a, "manage"))
  config.accountAdmins = nil
  local without = seat("adam", { net = false })
  test("without a network there is none of it", not row(without, "scan") and not row(without, "ping"))
end

print("=== in Russian ===")
do
  local fh = assert(io.open(here .. "../../lang/ru/actions.lang", "rb"))
  local text = fh:read("a"); fh:close()
  local x = seat("root", { put = { ["/usr/lang/ru/actions.lang"] = text, ["/usr/lang/ru.lang"] = "return { strings = { a = 'b' } }" } })
  local i18n = require("kernel.i18n")
  i18n.init({ fs = x.fs })
  act = actions()
  local long = {}
  local function fits(rows)       -- a label beside its command, a note on one row
    for _, r in ipairs(rows) do
      local id, _, label, _, note = act.read(r)
      if id and (utf8.len(label) > 38 or utf8.len(note) > 78) then long[#long + 1] = id end
    end
  end
  local missing, ru = {}, require("kernel.serialize").decode(text, { maxBytes = 65536 })
  ru = ru and ru.strings or {}
  local rows, before = act.all(x.S), #i18n.keysSeen()
  for _, r in ipairs(rows) do
    local id, _, _, run, note = act.read(r)
    if id and not ru[id] or id and note ~= "" and not ru["n." .. id] then missing[#missing + 1] = id end
    if not id and not ru["g." .. r:match("^#(%w+)")] then missing[#missing + 1] = r end
    for label in (run or ""):gmatch("{([^@=+*:}]+)") do
      if not ru["f." .. label] then missing[#missing + 1] = label end
    end
  end
  test("every row, subject and question has its words", #missing == 0, table.concat(missing, ", "))
  fits(rows)
  i18n.setLanguage("ru")
  rows = act.all(x.S)
  fits(rows)
  test("...that fit an 80 column screen, in English too", #long == 0, table.concat(long, " "))
  local _, _, label = act.read(act.find(x.S, "search"))
  eq("...which are used", "Найти дополнение", label)
  test("...and searched in", #act.filter(rows, "дополнение") > 1)
  eq("i18n does not keep them", before, #i18n.keysSeen())
  i18n.setLanguage("en"); act.all(x.S)
  _, _, label = act.read(act.find(x.S, "search"))
  eq("English again", "Look for an add-on", label)
end

print("=== every row is run by whoever sees it ===")
do
  -- These end the session, or wait for somebody to take the tour.
  local SKIP = { reboot = 1, shutdown = 1, logout = 1, tutorial = 1 }
  -- What a command says to somebody who may not, or that asked it wrongly.
  local REFUSED = { "ermission denied", "Usage:", "usage:", "No such command", "Unknown", "unknown", "Type 'help'",
    "requires", "Error:", "attempt to" }
  for _, who in ipairs({ "adam", "alice", "guest" }) do
    config.accountAdmins = who == "adam" or nil
    local x = seat(who)
    if who == "adam" then x.cmd("service start two") end
    local tried, bad = 0, {}
    for _, r in ipairs(actions().all(x.S)) do
      local id, _, _, run = actions().read(r)
      if id and not SKIP[id] then
        tried = tried + 1
        local fields = actions().fields(x.S, run)
        local v, i = {}, 0
        for blank in run:gmatch("{(.-)}") do
          i = i + 1
          local f = fields and fields[i] or {}
          v[i] = f.choices and f.choices[1] or f.value ~= "" and f.value or (f.free and "" or "word")
        end
        local line = actions().line(run, v)
        x.S.lastOut, x.S.outLines = nil, nil
        x.type(line); x.key("enter")
        if id == "notify" then x.key("enter") end      -- its box is up
        local out = { x.S.lastOut and x.S.lastOut[1] or "" }
        for _, l in ipairs(x.S.outLines or {}) do out[#out + 1] = tostring(l[1]) end
        local text = table.concat(out, "\n")
        -- A guest's language is theirs until they log out, and lang says why.
        for _, w in ipairs(REFUSED) do if has(text, w) and not has(text, "Language set for this session") then bad[#bad + 1] = line .. " -> " .. text:sub(1, 300); break end end
        -- Leave whatever it opened, or asks.
        for _ = 1, 6 do if #x.S.tabs > 1 or x.S.cmdline ~= "" or x.asking and x.asking() then x.ctrl("q") end end
        x.S.cmdline, x.S.cmdCursor = "", 1
      end
    end
    test(who .. ": none of " .. tried .. " is refused, or a command nobody knows", #bad == 0 and tried > 5, table.concat(bad, "\n    "))
  end
  config.accountAdmins = nil
end

print("=== the tab ===")
b = seat("root")
b.cmd("actions")
eq("it is one", "actions", front(b).type)
local rows = b.rows()
test("the subjects, what each does and its command", has(rows[3], "Accounts") and has(rows[4], "Change my password")
  and has(rows[4], "passwd"), b.screen())
test("the first is lit, and the row under the list says more", front(b).sel == 2 and has(rows[24], "asks for the old one"), rows[24])
test("the bottom row counts them and names the keys", last(b):find("%d+ actions") and has(last(b), "Enter Do It")
  and has(last(b), "Type to Search"), last(b))
b.key("right")
test("Right is the next subject, from the top", front(b).sel > 5 and has(b.rows()[3], "Files") and has(b.rows()[4], "Find a file"), b.screen())
b.key("left"); eq("Left goes back", 2, front(b).sel)
b.key("up"); eq("there is nothing above the first", 2, front(b).sel)
b.key("end"); b.key("down")
test("End is the last", front(b).sel == #front(b).rows and has(b.screen(), "Turn the machine off"), b.screen())
b.key("home"); b.key("pgdn")
test("PgDn goes a screenful", front(b).sel > 15, front(b).sel)

print("=== searching ===")
b.type("lock acc")
test("typing searches: every word, in any order", has(b.rows()[2], "lock acc_") and has(b.screen(), "Unlock an account")
  and not has(b.screen(), "Find a file"), b.screen())
test("...and the bottom row counts what is left", has(last(b), "2 found"), last(b))
wipe(b); b.type("USERMOD")
test("a command finds its rows, in any case", has(b.screen(), "Lock an account") and has(last(b), "3 found"), b.screen())
wipe(b); b.type("unlock")
test("the one called that is lit, not the first that mentions it", has(b.screen(), "Lock an account")
  and actions().read(front(b).rows[front(b).sel]) == "unlock", b.screen())
wipe(b); b.type("disks")
test("so does the name of a subject", has(b.screen(), "Take a disk out"), b.screen())
wipe(b); b.type("zzz")
test("nothing found: it says so, and Enter does nothing", has(b.screen(), "Nothing here is called that"), b.screen())
b.key("enter"); b.key("down"); b.key("left"); b.key("pgdn")
eq("...and nothing breaks", 0, front(b).sel)
wipe(b); eq("an empty search is all of it", 2, front(b).sel)

print("=== one that needs an answer ===")
b.type("lock an"); b.key("enter")
test("a box, with the accounts to choose from, the least first", has(b.screen(), "Lock an account") and has(b.screen(), "alice")
  and has(b.screen(), "1/"), b.screen())
test("...what it means", has(b.screen(), "Nobody can log in with it"), b.screen())
test("...and what to type instead", has(b.screen(), "Or type: usermod alice lock"), b.screen())
b.key("right")
test("Right is the next choice, and the line follows", has(b.screen(), "Or type: usermod bob lock"), b.screen())
b.key("left"); b.key("left")
test("Left from the first is the last", has(b.screen(), "Or type: usermod root lock"), b.screen())
b.type("a")
test("a letter goes to the one that begins with it", has(b.screen(), "Or type: usermod alice lock"), b.screen())
b.type("a")
test("...and again to the next", has(b.screen(), "Or type: usermod adam lock"), b.screen())
b.type("b"); b.S.outLines, b.S.lastOut = nil, { "what Home said" }
b.key("enter")
if not has(answer(b), "bob") then b.key("enter") end
test("done: the answer stands under the list, with the command", has(answer(b), "bob") and has(b.screen(), "usermod bob lock"), b.screen())
test("...bob is locked", locked(b, "bob"), answer(b))
test("...and what Home had to say is still there", b.S.outLines == nil and b.S.lastOut[1] == "what Home said")
test("...the list still shows what is lit", has(b.screen(), "Lock an account"), b.screen())
b.key("down"); b.key("enter")
test("unlocking offers who is locked, and nobody else", has(b.screen(), "Or type: usermod bob unlock")
  and not has(b.screen(), "1/"), b.screen())
b.ctrl("q")
test("the quit key leaves the box and not the tab", front(b).type == "actions" and locked(b, "bob"))

print("=== what is missing, and what there is not ===")
wipe(b); b.type("find a file"); b.key("enter"); b.key("enter"); b.key("enter")
test("an answer that has to be there is asked for again", has(b.screen(), "Name is needed"), b.screen())
b.type("x"); test("...until something is typed", not has(b.screen(), "Name is needed"), b.screen())
b.ctrl("q")
wipe(b); b.type("trash back"); b.key("enter")
test("nothing in the trash: it says so instead of asking", has(answer(b), "the trash is empty"), answer(b))
wipe(b); b.type("restart the machine"); b.key("enter")
test("the machine is not restarted without a question", not b.rebooted and has(b.screen(), "It stops for everybody"), b.screen())
b.key("enter"); test("...whose first answer is no", not b.rebooted and front(b).type == "actions", b.screen())

print("=== disks for a pool ===")
do
  --! TOS mounts every disk that is in, and the box offered only what was not
  --! mounted: "every disk that is in is in use already", with two there to pool.
  local component, was, tos = require("component"), {}, rawget(_G, "_TOS")
  for _, k in ipairs({ "list", "proxy" }) do was[k] = component[k] end
  local at = { ["boot-0000-1111"] = "tos", ["tmpfs0"] = "tmpfs", ["d15c0000-aaaa"] = "one", ["d15c1111-bbbb"] = false }
  component.list = function(kind) if kind ~= "filesystem" then return was.list(kind) end
    local k; return function() k = next(at, k); return k, k and "filesystem" end end
  component.proxy = function(a) return at[a] ~= nil and { address = a, getLabel = function() return at[a] or nil end } or was.proxy(a) end
  local boot, mounts = tos.bootAddr, b.S.F.mounts
  tos.bootAddr = "boot-0000-1111"
  b.S.F.mounts = function() return { { mountPoint = "/", address = "boot-0000-1111", label = "tos" },
    { mountPoint = "/mnt/one", address = "d15c0000-aaaa", label = "one" }, { mountPoint = "/mnt/disk_d15c", address = "d15c1111-bbbb" } } end
  local run = "jbod create {At folder:/mnt/pool} {First disk@pool} {Second disk@pool}"
  local acts = actions()
  local shipped
  for line in assert(io.open(here .. "../../../tos/shell/panels/actions.lua", "rb")):read("a"):gmatch("pool|2|[^\n]*") do shipped = line end
  test("the row asks for disks to pool", has(shipped, run), shipped)
  local ok, f, why = pcall(acts.fields, b.S, run)
  f = ok and f or {}
  eq("the disks that are in and mounted, and not TOS's own or the one in memory", "d15c0000 d15c1111",
    f[2] and table.concat(f[2].choices, " ") or tostring(why or f))
  test("...by the place where they are", f[2] and has(f[2].says[1], "/mnt/one") and has(f[2].says[2], "/mnt/disk_d15c"), f[2] and f[2].says[2])
  test("the second question starts at another disk", f[3] and f[3].value == "d15c1111", f[3] and f[3].value)
  at["d15c1111-bbbb"] = nil
  ok, f, why = pcall(acts.fields, b.S, run)
  test("with one there is nothing to pool, and it says so", ok and f == nil and has(why, "two disks"), why or f)

  -- There was no way back but the command.
  local apart, kernelJBOD = "jbod destroy {Folder@pools}", b.S.K.getJBOD
  for line in assert(io.open(here .. "../../../tos/shell/panels/actions.lua", "rb")):read("a"):gmatch("apart|2|[^\n]*") do shipped = line end
  test("a row takes a pool apart", has(shipped, apart), shipped)
  b.S.K.getJBOD = function() return { loadConfig = function() return { pools = { { mount = "/mnt/pool", members = { "a", "b" } } } } end } end
  ok, f, why = pcall(acts.fields, b.S, apart)
  eq("...one that is there", "/mnt/pool", ok and f and f[1].value or tostring(why or f))
  b.S.K.getJBOD = function() return nil end
  ok, f, why = pcall(acts.fields, b.S, apart)
  test("...and with none it says so", ok and f == nil and has(why, "no folder of several disks"), why or f)
  b.S.K.getJBOD = kernelJBOD
  tos.bootAddr, b.S.F.mounts = boot, mounts
  for k, v in pairs(was) do component[k] = v end
end

print("=== a system that can be repaired ===")
do
  --! "srm repair puts it back": the baseline it made kept no copies, and
  --! `srm repair` without --restore puts nothing back.
  local base, fix
  for _, r in ipairs(actions().all(b.S)) do
    local id, _, _, run, note = actions().read(r)
    if id == "baseline" then base = { run, note } elseif id == "repair" then fix = { run, note } end
  end
  local srm = require("kernel.srm")
  local function flags(run, yes)
    local v = {}
    for i, x in ipairs(actions().fields(b.S, run)) do v[i] = yes and x.choices[2] or x.choices[1] end
    local words = {}
    for w in actions().line(run, v):gmatch("%S+") do words[#words + 1] = w end
    table.remove(words, 1)
    local verb, fl = srm.parseArgs(words)
    return verb, fl
  end
  local v1, f1 = flags(base[1], true)
  local v2, f2 = flags(fix[1], true)
  test("the box can keep copies", v1 == "baseline" and f1.full == true, base[1])
  test("...and the other can put them back", v2 == "repair" and f2.restore == true, fix[1])
  test("the note does not promise it of a plain `srm repair`", not has(base[2], '"srm repair" puts'), base[2])
end

--! "Nobody can read the file without it": without a Tier 2 data card the vault
--! only scrambles, and says so once it is done.
for _, r in ipairs(actions().all(b.S)) do
  local id, _, _, _, note = actions().read(r)
  if id == "encrypt" then test("encrypting names what it takes to be worth it", has(note, "data card"), note) end
end

print("=== a long answer, and a program ===")
wipe(b); b.type("see the keys"); b.key("enter")
test("a long answer has a tab of its own", front(b).type ~= "actions", front(b).type)
b.ctrl("q")
eq("...and leaving that comes back to the list", "actions", front(b).type)
wipe(b); b.type("this machine see what"); b.key("enter")
test("(a short one or a tab, about is run)", has(b.screen(), "TOS"), b.screen())
if front(b).type ~= "actions" then b.ctrl("q") end

print("=== its menus ===")
wipe(b); b.type("unlock")
local it = choose(b, "Actions", "Put on the Desktop")
eq("a row is put on the Desktop", "desktop add 'Unlock an account' 'actions open unlock'", it and it.cmd)
test("...as the command does it", has(answer(b), "Unlock an account is on the Desktop"), answer(b))
test("...and it is there", has(b.disk.data("/root/.desktop.cfg"), "actions open unlock"), b.disk.data("/root/.desktop.cfg"))
choose(b, "Subject", "Network")
test("the other menu goes to a subject", front(b).query == "" and has(b.rows()[3], "Network"), b.screen())
b.type("x"); choose(b, "Actions", "Clear the Search"); eq("the search can be cleared", "", front(b).query)
b.ctrl("q")
test("closed, and given back", front(b).type == "shell" and not package.loaded["shell.panels.actions"])

print("=== the ways in ===")
it = choose(b, "Help", "Find an Action")
eq("the Help menu", "actions", front(b).type); b.ctrl("q")
b.cmd("actions trash")
test("with words, they are searched for", front(b).query == "trash" and has(b.screen(), "Empty the trash"), b.screen())
b.S.activeTab = 1; b.cmd("actions")
test("a second time it is the same tab, with all of it", #b.S.tabs == 2 and front(b).query == "" and front(b).type == "actions")
b.ctrl("q")
local tile = false
for _, a in ipairs(require("shell.panels.desktop").buildApps(b.S)) do tile = tile or a.id == "actions" and a.cmd == "actions" end
test("a tile", tile)

print("=== actions open ===")
b.type("actions open unlock"); b.key("enter")
test("asks where you are", front(b).type == "shell" and has(b.screen(), "Or type: usermod bob unlock"), b.screen())
b.key("enter")
if locked(b, "bob") then b.key("enter") end
test("...and the line is run as a typed one", not locked(b, "bob") and has(b.S.lastOut[1], "bob"), b.S.lastOut and b.S.lastOut[1])
test("nothing is kept for it", b.S._runNext == nil and not package.loaded["shell.panels.actions"]
  and not package.loaded["shell.panels.form"])
b.cmd("actions open nosuch")
test("a name nobody knows", has(b.S.lastOut[1], "There is no 'nosuch' for you here"), b.S.lastOut[1])
b.cmd("actions open lock && echo more")
test("in a longer line it is refused, and nothing is left to run", b.S._runNext == nil and has(b.screen(), "stands by itself"), b.screen())
b.cmd("actions open unlock")
test("nothing to choose", has(b.S.lastOut[1], "no account is locked"), b.S.lastOut[1])

print("=== at the command line ===")
b = seat("alice", { ui = "cli" })
local out = b.cmd("actions trash")
test("it prints what to type", has(out, "Get a file back from the trash: trash restore FILE [TO-FOLDER]"), out)
test("...and draws nothing", not package.loaded["shell.panels.actionsapp"])
out = b.cmd("actions open lock")
test("asking needs the full interface", has(out, "tui"), out)
out = b.cmd("actions zzz")
test("nothing found", has(out, "No action has 'zzz' in it"), out)

print("=== a tier-1 screen, 50 by 16, one colour ===")
b = seat("root", { before = function(B)
  local st = require("shell.panels.state")
  local new = st.new
  st.new = function(...) local S = new(...); S.tier = 1; return S end
end })
b.D.getGpu().setResolution(50, 16)
require("kernel.screen").onResized(nil, 50, 16)
b.send("screen_resized", "screen0", 50, 16)
b.cmd("actions lock acc")
rows = b.rows()
test("the labels have the width, and the row under them what to type", has(rows[4], "Lock an account") and not has(rows[4], "usermod")
  and has(rows[15], "Or type: usermod ACCOUNT lock"), b.screen())
test("the bottom row has the count and the keys that matter", has(last(b), "2 found") and has(last(b), "Enter Do It"), last(b))
b.key("enter")
test("the box fits", has(b.screen(), "Or type: usermod alice lock") and has(b.screen(), "[ Do It ]") and has(b.screen(), "alice"), b.screen())
b.key("enter")
if not locked(b, "alice") then b.key("enter") end
test("the answer is under the list", locked(b, "alice") and has(b.screen(), "usermod alice lock") and has(b.screen(), "Lock an account"), b.screen())

wipe(b); b.type("disks are"); b.key("enter")
test("df is", has(b.screen(), "Mount") and has(b.screen(), "See how full the disks are"), b.screen())
do
  -- The most the executor leaves without a tab of its own, each as wide as the screen; then one that is wider.
  local eight = {}
  for i = 1, 8 do eight[i] = { ("%d"):format(i):rep(49) .. "!" } end
  local app = require("shell.panels.actionsapp")
  app.handleKey(b.S, front(b), 13, 28, { exec = function() b.S.outLines = eight end })
  b.S.drawAll()
  local r = b.rows()
  test("an answer of eight lines is all there, to the last character", r[8] == eight[1][1] and r[15] == eight[8][1], b.screen())
  test("...with the row it is about in sight", has(b.screen(), "See how full the disks are"), b.screen())
  app.handleKey(b.S, front(b), 13, 28, { exec = function() b.S.lastOut = { ("word "):rep(14) .. "end" } end })
  b.S.drawAll()
  r = b.rows()
  test("one that is wider goes on in the next row", has(r[14], "word word") and has(r[15], "end"), b.screen())
end

print("=== the mouse ===")
do
  local fh
  for _, p in ipairs({ here .. "../../../../TOS-Extras/", "../TOS-Extras/", "TOS-Extras/" }) do
    fh = fh or io.open(p .. "modules/mouse/usr/lib/mouse.lua", "rb")
  end
  if not fh then print("  (the mouse driver is not here: its tests were not run)")
  else
    local MOUSE = fh:read("a"); fh:close()
    b = seat("root", { put = { ["/usr/lib/mouse.lua"] = MOUSE } })
    package.loaded["mouse"] = load(MOUSE, "=mouse")()
    local function click(x, y) b.send("touch", "scr", x, y, 0, "player"); b.send("drop", "scr", x, y, 0, "player") end
    b.cmd("actions"); click(10, 7)
    eq("a click lights a row", 5, front(b).sel)
    click(10, 3); eq("...not a subject", 5, front(b).sel)
    click(10, 7)
    test("a second one does it", has(b.screen(), "[ Do It ]"), b.screen())
    local y, x
    for i, r in ipairs(b.rows()) do if r:find("‹", 1, true) then y, x = i, #r:sub(1, r:find("›", 1, true) - 1):gsub("[\128-\191]", "") + 1 end end
    local before = b.rows()[y]
    click(x, y)
    test("a click on the arrow is the next choice", b.rows()[y] ~= before, b.rows()[y])
    b.ctrl("q")
    b.send("scroll", "scr", 10, 10, -1, "player")
    test("the wheel goes down the list", front(b).sel > 5, front(b).sel)
  end
end

print("")
print(string.format("Results: %d passed, %d failed", passed, failed))
if failed > 0 then print("*** TESTS FAILED ***"); os.exit(1) end
print("All tests passed.")
