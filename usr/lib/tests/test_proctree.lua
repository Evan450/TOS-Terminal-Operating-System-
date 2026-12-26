-- ╔══════════════════════════════════════════════════════════════╗
-- ║  What runs, as a tree (kernel.proctree, kernel.taskview)       ║
-- ║                                                                ║
-- ║  The operator asked for a task manager that shows subprocesses ║
-- ║  under the process they come from, with what the kernel runs.  ║
-- ║  The real process.lua, event.lua and monitor.lua; only the     ║
-- ║  clock, the services' and the jobs' lists are stood in for.    ║
-- ║                                                                ║
-- ║  #SEC: a tree says more than a list -- who started what -- so  ║
-- ║  what an ordinary user is told is checked word by word.        ║
-- ╚══════════════════════════════════════════════════════════════╝
-- Run: lua usr/lib/tests/test_proctree.lua   (from TOS-Dev)

local passed, failed = 0, 0
local function test(name, cond, detail)
  if cond then passed = passed + 1; print("  PASS: " .. name)
  else
    failed = failed + 1
    print("  FAIL: " .. name .. (detail ~= nil and ("  (" .. tostring(detail) .. ")") or ""))
  end
end
local function eq(name, want, got) test(name, want == got, "expected " .. tostring(want) .. ", got " .. tostring(got)) end

package.path = "tos/?.lua;tos/?/init.lua;" .. package.path
local clock, queue = 100, {}
package.loaded["computer"] = {
  uptime = function() return clock end, freeMemory = function() return 512 * 1024 end,
  totalMemory = function() return 1024 * 1024 end,
  pullSignal = function() local s = table.remove(queue, 1); if s then return table.unpack(s) end end,
}
package.loaded["component"] = { list = function() return function() end end, proxy = function() end }
local logged = {}
package.loaded["kernel.log"] = { info = function(_, m) logged[#logged + 1] = m end,
  warn = function(_, m) logged[#logged + 1] = m end, error = function(_, m) logged[#logged + 1] = m end }

local event = require("kernel.event")
local P = require("kernel.process")
local tree = require("kernel.proctree")

-- ── A machine with something on it ─────────────────────────────────
local ROOT  = { user = "root", tier = 3 }
local BOB   = { user = "bob", tier = 1 }
local ALICE = { user = "alice", tier = 1 }
local ADMIN = { user = "eve", tier = 2 }

-- A process that spawns what `kids` says in its first turn, then waits. Each
-- of its later turns runs what is in `todo` for its PID.
local todo, pid = {}, {}
local function body(key, kids)
  return function()
    for _, k in ipairs(kids or {}) do
      pid[k.key] = P.spawn(k.name, body(k.key, k.kids), k.opts)
    end
    while true do
      local f = todo[key]
      todo[key] = nil
      if f then f() end
      coroutine.yield()
    end
  end
end
local function spawn(k) pid[k.key] = P.spawn(k.name, body(k.key, k.kids), k.opts); return pid[k.key] end
local function run(key, f)        -- a program in the background has fewer turns
  todo[key] = f
  for _ = 1, 4 do if todo[key] then P.tick(table.pack(nil)) end end
end

spawn{ key = "rootshell", name = "shell:root@1", opts = { principal = ROOT, display = 1, inherit = false,
         caps = { component = true, net = true, ["peripheral.tape"] = true, ["peripheral.radar"] = true } },
       kids = { { key = "tetris", name = "prog:tetris@1", opts = { background = "drowsy" },
                  kids = { { key = "helper", name = "score", opts = {} } } },
                { key = "bg", name = "bg:mine.lua", opts = { tsr = true } } } }
spawn{ key = "bobshell", name = "shell:bob@2", opts = { principal = BOB, display = 2, inherit = false },
       kids = { { key = "bobprog", name = "prog:calc@2", opts = {} } } }
for _ = 1, 4 do P.tick(table.pack(nil)) end

local fourth
package.loaded["kernel.rc"] = { list = function() return {
  { name = "10-discoveryd", running = true, enabled = true, user = "_kernel_", caps = { net = true },
    path = "/etc/rc.d/10-discoveryd.lua", deps = {}, restartCount = 2, startedAt = 40 },
  { name = "20-rshd", running = false, enabled = false },
  { name = "20-fileshare", running = false, enabled = true, unavailable = "needs network hardware" },
  fourth,
} end, stop = function() return true end, start = function() return false, "no" end }
package.loaded["kernel.cron"] = { list = function() return {
  { id = 1, name = "backup", interval = 300, lastRun = 20, enabled = true, script = "/home/b.lua", user = "root" },
} end }
_G._TOS = { version = "1.5.0" }
P.spawn("cron:backup", body("job"), { source = "cron", principal = ROOT })

event.interval(10, function() end, "kernel:cron")
event.on("component_added", function() end, "kernel")
event.asService("10-discoveryd", function()
  event.interval(60, function() event.on("later", function() end, "discoveryd") end, "discoveryd")
end)

local function gather(o) return tree.gather(o) end
local function shown(rows) -- the text of each line, without the margin
  local out = {}
  for i, r in ipairs(rows) do out[i] = r.prefix .. (r.label or r.name) .. (r.folded and " (" .. r.under .. ")" or "") end
  return out
end
local function find(rows, label)
  for i, r in ipairs(rows) do if (r.label or r.name) == label then return r, i end end
end

print("=== The tree ===")
local rows = tree.fold(gather{ seat = 1, session = ROOT }, {})
local lines = table.concat(shown(rows), "\n")
eq("the kernel, the shell, what it started, and what the kernel runs", table.concat({
  "TOS 1.5.0",
  "├─ Shell — root (seat 1)",
  "│  ├─ tetris",
  "│  │  └─ score",
  "│  └─ mine.lua  (bg)",
  "├─ Services",
  "│  ├─ 10-discoveryd",
  "│  ├─ 20-rshd",
  "│  └─ 20-fileshare",
  "├─ Scheduled jobs",
  "│  └─ backup",
  "│     └─ backup  (scheduled)",
  "├+ Timers (1)",
  "└+ Listeners (1)",
}, "\n"), lines)
test("the other seat's are not on this one", not lines:find("bob", 1, true))
eq("ASCII where the frame is", "|  |  `- score", shown(tree.fold(gather{ seat = 1, session = ROOT }, {}, true))[4])

-- The tabs of the shell that asks. A program's tab is its process.
do
  local o = { seat = 1, session = ROOT, shell = pid.rootshell, activeTab = 2, tabs = {
    { type = "shell", label = "Home" }, { type = "edit", label = "new" }, { type = "edit", label = "new" },
    { type = "program", label = "tetris", pid = pid.tetris } } }
  local r = tree.fold(gather(o), {})
  local home, first = find(r, "Home"), select(2, find(r, "new"))
  test("a tab is under its shell, with its number", home and home.depth == 2 and home.tab == 1)
  test("...the one in front says so", r[first].right == "tab, in front" and r[first + 1].right == "tab")
  test("...two of one name are two rows", r[first + 1].label == "new" and r[first].id ~= r[first + 1].id)
  local t, many = find(r, "tetris"), 0
  for _, x in ipairs(r) do if x.label == "tetris" then many = many + 1 end end
  test("...and a program's is not listed twice", many == 1 and t.kind == "proc" and t.tab == 4)
end

-- Open, closed, and where Left and Right go.
do
  local open = {}
  local all = gather{ seat = 1, session = ROOT }
  local r = tree.fold(all, open)
  local _, at = find(r, "Shell — root (seat 1)")
  local id = tree.step(r, at, open, false)
  r = tree.fold(all, open)
  eq("Left closes a branch, and it says how many it holds", "├+ Shell — root (seat 1) (3)", shown(r)[2])
  eq("...and the selection stays on it", r[2].id, id)
  eq("...what was under it is gone", "├─ Services", shown(r)[3])
  eq("Left again goes to what it hangs from", r[1].id, tree.step(r, 2, open, false))
  eq("Left on the kernel does nothing", r[1].id, tree.step(r, 1, open, false))
  tree.step(r, 2, open, true)
  r = tree.fold(all, open)
  eq("Right opens it", "├─ Shell — root (seat 1)", shown(r)[2])
  eq("Right again goes to the first under it", r[3].id, tree.step(r, 2, open, true))
  eq("Right on a leaf does nothing", r[4].id, tree.step(r, 4, open, true))
  eq("the same thing has the same id on the next look", r[4].id,
    tree.fold(gather{ seat = 1, session = ROOT }, open)[4].id)
end
fourth = { name = "30-web", running = true, enabled = true }
test("four services are shown on a big screen", find(tree.fold(gather{ seat = 1, session = ROOT }, {}), "30-web"))
rows = tree.fold(gather{ seat = 1, session = ROOT, small = true }, {})
eq("...and are a closed line on a small one", "├+ Services (4)", shown(rows)[6])
eq("...with how many run", "2 running", rows[6].right)
fourth = nil

-- ── Whose timer it is ──────────────────────────────────────────────
print("=== Timers and listeners ===")
run("tetris", function()
  event.on("modem_message", function() end, "compat:event")
  event.interval(1, function() end, "compat:timer")
end)
rows = gather{ seat = 1, session = ROOT }
local t = find(rows, "tetris")
eq("a process holds its timers", 1, t.holds and t.holds.timers)
eq("...and its listeners", "modem_message", t.holds and t.holds.signals[1])
eq("the kernel's list has none of it", 1, find(rows, "Timers").under)
local d = find(rows, "10-discoveryd")
eq("a service holds the timer its start() made", 1, d.holds and d.holds.timers)
clock = clock + 61
event.pull(0)
d = find(gather{ seat = 1, session = ROOT }, "10-discoveryd")
eq("...and the listener that timer made later", "later", d.holds and d.holds.signals[1])
run("helper", function() for _ = 1, 200 do event.interval(5, function() end, "x") end end)
for i = 1, 200 do event.interval(7, function() end, "swarm") end
rows = gather{ seat = 1, session = ROOT }
eq("200 timers alike are one line", 2, find(rows, "Timers").under)
test("...with their number", find(rows, "swarm").right:find("x200", 1, true), find(rows, "swarm").right)
eq("...and 200 of a process are a number", 200, find(rows, "score").holds.timers)

for i = 1, 30 do P.spawn("worker", body("w" .. i), { principal = ROOT, display = 1 }) end
rows = tree.fold(gather{ seat = 1, session = ROOT }, {})
local w, wi = find(rows, "worker")
test("30 processes alike are one closed line", w.folded and w.under == 30, w.under)
test("...that opens", #tree.fold(gather{ seat = 1, session = ROOT }, { [w.id] = true }) == #rows + 30)

-- ── In words ───────────────────────────────────────────────────────
print("=== Lines and details ===")
for _, W in ipairs({ 50, 80, 160 }) do
  local worst = 0
  local all = gather{ seat = 1, session = ROOT }
  tree.shares(all, {})
  for _, r in ipairs(tree.fold(all, tree.OPEN)) do worst = math.max(worst, utf8.len(tree.line(r, W))) end
  test("no line is wider than " .. W, worst <= W, worst)
  eq("the heading is " .. W, W, utf8.len(tree.head(W)))
end
rows = tree.fold(gather{ seat = 1, session = ROOT }, tree.OPEN)
test("a process shows its PID and owner", tree.line(find(rows, "tetris"), 80):find(pid.tetris .. " root", 1, true),
  tree.line(find(rows, "tetris"), 80))
P.get(pid.tetris).cmd = "tetris --level 3"
rows = tree.fold(gather{ seat = 1, session = ROOT }, tree.OPEN)
test("a wide screen has the command beside it", tree.line(find(rows, "tetris"), 160):find("%%%s*$") == nil
  and tree.line(find(rows, "tetris"), 160):find("tetris --level 3", 60, true)
  and tree.head(160):find("now  Command", 1, true), tree.line(find(rows, "tetris"), 160))
test("...and not half a screen away from its name", tree.line(find(rows, "tetris"), 160):find(pid.tetris .. " root", 1, true) < 80)
test("a service that could not load says why, on 50 columns too",
  tree.line(find(rows, "20-fileshare"), 50):find("not loaded: needs", 1, true), tree.line(find(rows, "20-fileshare"), 50))
test("a disabled one says so", tree.line(find(rows, "20-rshd"), 50):find("disabled", 1, true))
test("a running one says so", tree.line(find(rows, "10-discoveryd"), 50):find("running", 1, true))
local function said(label, o)
  return table.concat(tree.detail(find(gather(o or { seat = 1, session = ROOT }), label)), " / ")
end
local s = said("tetris")
test("detail: who started it, and when", s:find("Started 1m01s ago by PID " .. pid.rootshell, 1, true), s)
test("detail: the command", s:find("Command: tetris --level 3", 1, true), s)
test("detail: what it holds", s:find("Holds 1 timer; listens for modem_message", 1, true), s)
test("detail: what it may use", s:find("May use: component, net, 2 peripherals", 1, true), s)
test("detail: a program left alone is frozen, in words", (function()
  clock = clock + 100
  P.setForeground(pid.rootshell, 1, { kernel = true })
  for _ = 1, 3 do P.tick(table.pack(nil)); clock = clock + 40 end
  return said("tetris"):find("nobody has looked", 1, true)
end)(), said("tetris"))
s = said("10-discoveryd")
test("detail: a service", s:find("Runs as the kernel, started again 2 times", 1, true)
  and s:find("/etc/rc.d/10-discoveryd.lua", 1, true), s)
s = said("backup")
test("detail: a job", s:find("Runs every 5m00s", 1, true) and s:find("/home/b.lua", 1, true), s)
P.get(pid.bg).programWaits, P.get(pid.rootshell).programWaits = true, true
test("detail: a shell runs what was typed, and a task only waits",
  said("Shell — root (seat 1)"):find("typed at its prompt", 1, true) and said("mine.lua  (bg)"):find("Waits for something", 1, true),
  said("mine.lua  (bg)"))
P.get(pid.bg).tsr = false
test("...and its state in the list is `waiting` as well", find(gather{ seat = 1, session = ROOT }, "mine.lua  (bg)").state == "waiting",
  find(gather{ seat = 1, session = ROOT }, "mine.lua  (bg)").state)
P.get(pid.bg).tsr = true
P.get(pid.bg).programWaits, P.get(pid.rootshell).programWaits = nil, nil
for _, l in ipairs(tree.wrap(tree.detail(find(gather{ seat = 1, session = ROOT }, "tetris")), 30)) do
  if utf8.len(l) > 30 then test("wrapped to 30", false, l) end
end
-- The share of the CPU between two looks.
do
  local memo = {}
  local a = gather{ seat = 1, session = ROOT }
  tree.shares(a, memo)
  eq("no share at the first look", nil, find(a, "tetris").share)
  P.get(pid.tetris).cpuTime = P.get(pid.tetris).cpuTime + 0.5
  clock = clock + 2
  local b = gather{ seat = 1, session = ROOT }
  tree.shares(b, memo)
  eq("half a second in two is 25%", 25, find(b, "tetris").share)
  clock = clock + 0.1
  b = gather{ seat = 1, session = ROOT }
  tree.shares(b, memo)
  eq("a look a moment later keeps it", 25, find(b, "tetris").share)
end

-- ── #SEC — an ordinary user ────────────────────────────────────────
print("=== What an ordinary user is told ===")
-- bob's process, started by one of root's on seat 2 (as sudo -u might).
run("rootshell", function()
  pid.gift = P.spawn("gift", body("gift"), { principal = BOB, display = 2, inherit = false })
end)
P.spawn("sysd", body("sysd"), { principal = { user = "_kernel_", tier = 3 } })
pid.alice = P.spawn("shell:alice@2", body("alice"), { principal = ALICE, display = 2, inherit = false })
local function everything(v, seen, out)
  out, seen = out or {}, seen or {}
  if type(v) == "table" then
    if not seen[v] then seen[v] = true
      for k, x in pairs(v) do everything(k, seen, out); everything(x, seen, out) end end
  else out[#out + 1] = tostring(v) end
  return out
end
rows = tree.fold(gather{ seat = 2, session = BOB }, tree.OPEN)
eq("bob sees his own and the kernel's, and nothing the kernel does", table.concat({
  "TOS 1.5.0", "├─ Shell — bob (seat 2)", "│  └─ calc", "├─ gift", "└─ sysd  (kernel)" }, "\n"),
  table.concat(shown(rows), "\n"))
local all = "\n" .. table.concat(everything(rows), "\n") .. "\n"
test("nobody else's name is anywhere in it", not all:find("alice") and not all:find("root"), all)
local pids = {}
for _, r in ipairs(rows) do pids[#pids + 1] = tostring(r.pid); pids[#pids + 1] = r.by end
test("nor the PID of what started his", not (" " .. table.concat(pids, " ") .. " "):find(" " .. pid.rootshell .. " ")
  and rows[4].pid == pid.gift and rows[4].by == nil and not rows[4].byKernel)
test("his detail does not hint at it", not table.concat(tree.detail(rows[4])):find("by"), table.concat(tree.detail(rows[4])))
test("no capabilities: they are for admins, as in `ps -v`", rows[2].caps == nil)
test("the kernel's process has no detail for him", rows[5].cwd == nil and rows[5].holds == nil and rows[5].age == nil)
rows = gather{ all = true, seat = 2, session = BOB }
local others, named = 0, {}
for _, r in ipairs(rows) do
  if r.kind == "other" then others = others + 1; named[#named + 1] = r.label
    test("`ps`: another's process hangs from the kernel, whatever started it", r.depth == 1 and r.by == nil) if r.depth ~= 1 then break end
  end
end
test("`ps`: others' are there and not named", others > 5 and not table.concat(named):find("[^%(%) otheruser]"))
all = "\n" .. table.concat(everything(rows), "\n") .. "\n"
test("`ps`: no name of theirs", not all:find("alice") and not all:find("tetris") and not all:find("sysd"))
rows = gather{ all = true, seat = 2, session = { user = "bob", tier = 0 } }
local onlyOwn = #rows > 1
for i = 2, #rows do if rows[i].owner ~= "bob" then onlyOwn = false end end
test("`ps`: a guest sees his own only", onlyOwn)
eq("nobody logged in: nobody's processes", nil, find(gather{ seat = 2 }, "Shell — bob (seat 2)"))
test("an admin of seat 2 sees its people and the services",
  find(gather{ seat = 2, session = ADMIN }, "Shell — alice (seat 2)") and find(gather{ seat = 2, session = ADMIN }, "Services"))
eq("...and not seat 1", nil, find(gather{ seat = 2, session = ADMIN }, "tetris"))

-- ── What is done ───────────────────────────────────────────────────
print("=== Actions ===")
local function dead(key) local p = P.get(pid[key]); return p == nil or p.state == P.STATE.DEAD end
local function ask(key, ...)      -- act() as the process `key`
  local args, r = table.pack(...), nil
  run(key, function() r = table.pack(tree.act(table.unpack(args, 1, args.n))) end)
  return table.unpack(r, 1, r.n)
end
local ok, why = tree.act("kill", pid.bg)
test("no process asking: refused", ok == false and not dead("bg"), why)
ok, why = ask("bobshell", "kill", pid.rootshell)
test("bob cannot end what is on another seat", ok == false and not dead("rootshell"), why)
ok, why = ask("bobshell", "killtree", pid.bobshell)
test("nobody ends the shell he is in", ok == false and tostring(why):find("the shell you are in", 1, true), why)
ok, why = ask("bobprog", "killtree", pid.bobshell)
test("nor a branch that he is in", ok == false and not dead("bobshell"), why)
local q = tree.question(find(gather{ seat = 1, session = ROOT }, "tetris"), 80)
test("a branch is asked about, with its number", q and q:find("tetris and the 1 under it", 1, true), q)
eq("...and a leaf is not", nil, tree.question(find(gather{ seat = 1, session = ROOT }, "score"), 80))
for _, W in ipairs({ 50, 80 }) do
  test("the question fits " .. W, #tree.question(find(gather{ seat = 1, session = ROOT }, "tetris"), W) <= W - 2)
end
local n
ok, n = ask("rootshell", "killtree", pid.tetris)
test("the branch goes, children too", ok and n == 2 and dead("tetris") and dead("helper"), n)
test("...and its neighbour stays", not dead("bg"))
test("...and it is in the log", table.concat(logged, "\n"):find("Killed PID " .. pid.helper .. " (score) from monitor by root", 1, true))
-- One of root's under one of bob's: bob's branch goes, root's process stays.
run("bobprog", function() pid.mixed = P.spawn("theirs", body("mixed"), { principal = ALICE, display = 2, inherit = false }) end)
ok, n = ask("bobshell", "killtree", pid.bobprog)
test("what is not his to kill stays, and the number does not say it was there", ok and n == 1 and dead("bobprog") and not dead("mixed"), n)
-- An admin may act on a process of no seat in the Monitor, and proc.kill says no.
pid.adminshell = P.spawn("shell:eve@2", body("adminshell"), { principal = ADMIN, display = 2, inherit = false })
pid.unbound = P.spawn("unbound", body("unbound"), { principal = ALICE, inherit = false })
ok, why = ask("adminshell", "kill", pid.unbound)
test("a kill that was refused does not say it worked", ok == false and not dead("unbound"), why)

-- `kill -t`, the command for the same.
do
  local C, said = {}, {}
  assert(loadfile("tos/shell/panels/commands/admin.lua"))()(C, {
    T = {}, K = {}, P = P, E = {}, F = {}, D = {}, U = {},
  }, { rootOnly = function() return true end, adminOnly = function() return true end, rp = function(p) return p end })
  local function say(line) said[#said + 1] = line end
  run("rootshell", function()
    pid.parent = P.spawn("parent", body("parent", { { key = "child", name = "child", opts = {} } }), {})
  end)
  for _ = 1, 4 do P.tick(table.pack(nil)) end
  run("rootshell", function() C.kill({ "-t", tostring(pid.parent) }, say) end)
  test("kill -t ends it and what it started", dead("parent") and pid.child and dead("child"))
  eq("...and counts them", "Killed PID " .. pid.parent .. " and 1 under it", said[1])
  run("rootshell", function() C.kill({ "-t", tostring(pid.rootshell) }, say) end)
  test("...and refuses the shell it is typed in", not dead("rootshell") and #said == 2, said[2])
  -- As `kill` does: root ends what is on another seat too, a user does not.
  run("bobshell", function()
    pid.far = P.spawn("far", body("far", { { key = "farchild", name = "child", opts = {} } }), {})
  end)
  for _ = 1, 4 do P.tick(table.pack(nil)) end
  run("alice", function() C.kill({ "-t", tostring(pid.far) }, say) end)
  test("...of another user is refused, children and all", not dead("far") and not dead("farchild"), said[3])
  run("rootshell", function() C.kill({ "-t", tostring(pid.far) }, say) end)
  test("...on another seat goes when root says so", dead("far") and dead("farchild"), said[4])
  C.kill({}, say)
  test("...and kill alone says how", said[5]:find("Usage: kill [-t] <pid>", 1, true))
end
ok, why = ask("rootshell", "svc", "20-rshd")
test("a service that refuses says why", ok == false and why == "no", why)
ok, why = ask("bobshell", "svc", "20-rshd")
test("a service is an admin's", ok == false and why == "admin only", why)
ok, why = ask("rootshell", "switch", pid.sysd or P.spawn("nobody", body("sysd2"), { principal = ROOT, inherit = false }))
test("a process with no screen is not switched to", ok == false and tostring(why):find("no screen", 1, true), why)

-- ── The same at the command line ───────────────────────────────────
print("=== Ctrl+T without tabs ===")
local view = require("kernel.taskview")
local function glass(W, H, mono)
  local cell = {}
  local g = { cell = cell }
  function g.getSize() return W, H end
  function g.getTheme() return setmetatable({}, { __index = function(_, k) return k end }) end
  function g.isMonochrome() return mono end
  function g.dbox() end
  function g.set(x, y, s) cell[y] = s; if x - 1 + utf8.len(s) > W - 1 then g.over = s end end
  function g.text() local o = {}; for y = 1, H do o[y] = cell[y] or "" end return table.concat(o, "\n") end
  return g
end
local function drive(g, sess, keys, seat, fg)
  local i, snaps = 0, {}
  local r = view.run(g, seat, sess, { fgPID = fg, pull = function()
    i = i + 1
    local k = keys[i]
    if k == nil then return "key_down", "kb", 17, 16 end
    if k == "snap" then snaps[#snaps + 1] = g.text(); return "other" end
    if type(k) == "function" then k(); return "other" end
    if type(k) == "string" then return "key_down", "kb", k:byte(), 0 end
    return "key_down", "kb", 0, k
  end })
  return r, snaps
end
spawn{ key = "prog2", name = "prog:web@1", opts = { principal = ROOT, display = 1 },
       kids = { { key = "tab2", name = "loader", opts = {} } } }
P.tick(table.pack(nil))
for _, size in ipairs({ { 50, 16, true }, { 80, 25, false }, { 160, 50, false } }) do
  local g = glass(size[1], size[2], size[3])
  local _, snaps = drive(g, ROOT, { "snap" }, 1, pid.rootshell)
  test("it draws on " .. size[1] .. "x" .. size[2], snaps[1]:find("Shell — root", 1, true), snaps[1])
  test("...within its frame", g.over == nil, g.over)
  test("...in the tree's order", snaps[1]:find((size[3] and "|- " or "├─ ") .. "Shell", 1, true))
  if size[1] == 50 then
    test("...and says what the selected one does", snaps[1]:find("In front, and waits", 1, true), snaps[1])
  end
end
local g = glass(80, 25, false)
-- web is below the shell's own; End and up is not where it is, so look for it.
local order = tree.fold(gather{ seat = 1, session = ROOT, front = pid.rootshell }, {})
local _, from = find(order, "Shell — root (seat 1)")
local _, to = find(order, "web")
local keys = {}
for _ = 1, to - from do keys[#keys + 1] = 208 end
keys[#keys + 1] = "k"; keys[#keys + 1] = "snap"; keys[#keys + 1] = "n"; keys[#keys + 1] = "snap"
local _, snaps = drive(g, ROOT, keys, 1, pid.rootshell)
test("K on a branch asks", snaps[1]:find("Kill web and the 1 under it?", 1, true), snaps[1])
test("N leaves it", not dead("prog2") and not dead("tab2") and not snaps[2]:find("Kill web", 1, true))
keys[#keys - 1] = "y"
drive(g, ROOT, keys, 1, pid.rootshell)
test("Y ends all of it", dead("prog2") and dead("tab2"))
-- The question is up while the machine goes on: what was under it ends, and
-- the list is read again. The rows after it are somebody else's by then.
spawn{ key = "top", name = "prog:top@1", opts = { principal = ROOT, display = 1 },
       kids = { { key = "one", name = "one", opts = {} }, { key = "two", name = "two", opts = {} } } }
spawn{ key = "next1", name = "prog:next@1", opts = { principal = ROOT, display = 1 } }
spawn{ key = "next2", name = "prog:after@1", opts = { principal = ROOT, display = 1 } }
P.tick(table.pack(nil))
order = tree.fold(gather{ seat = 1, session = ROOT, front = pid.rootshell }, {})
_, from = find(order, "Shell — root (seat 1)")
_, to = find(order, "top")
keys = {}
for _ = 1, to - from do keys[#keys + 1] = 208 end
keys[#keys + 1] = "k"; keys[#keys + 1] = "snap"
keys[#keys + 1] = function()
  P.kill(pid.one, { kernel = true }); P.kill(pid.two, { kernel = true })
  clock = clock + 3
end
keys[#keys + 1] = "y"
_, snaps = drive(g, ROOT, keys, 1, pid.rootshell)
test("a branch that got smaller while the question stood", snaps[1]:find("Kill top and the 2 under it?", 1, true), snaps[1])
test("...takes nothing with it that is not under it", dead("top") and not dead("next1") and not dead("next2"))
_, snaps = drive(g, ROOT, { "k", "snap" }, 1, pid.rootshell)
test("the shell it was opened from is not killed", not dead("rootshell") and snaps[1]:find("the shell you came from", 1, true))
eq("with nobody logged in there is nothing to show", nil, (drive(glass(80, 25), nil, { "snap" }, 7)))

print(string.format("\nResults: %d passed, %d failed", passed, failed))
if failed > 0 then print("*** TESTS FAILED ***"); os.exit(1) end
print("All tests passed.")
