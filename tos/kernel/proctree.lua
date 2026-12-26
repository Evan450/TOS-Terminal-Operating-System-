-- SPDX-License-Identifier: GPL-3.0-or-later
-- Copyright (C) 2026 Discover! Interactive
-- ╔══════════════════════════════════════════════════════════╗
-- ║  TOS Kernel - What runs, as a tree                         ║
-- ║                                                            ║
-- ║  One tree for the Monitor tab, the CLI's Ctrl+T and        ║
-- ║  `ps -t`: the kernel at the root, and under it what it     ║
-- ║  runs. gather() reads the machine and leaves out what the  ║
-- ║  viewer may not see, fold() closes and opens branches,     ║
-- ║  line() and detail() put a row into words, act() does what ║
-- ║  was asked.                                                ║
-- ║                                                            ║
-- ║  Loaded when one of the three is opened, and dropped when  ║
-- ║  it is closed: nothing here is needed to run the machine.  ║
-- ╚══════════════════════════════════════════════════════════╝

local computer = require("computer")
local mon = require("kernel.monitor")

local M = {}

-- More of the same than this and they are one closed line with a count.
local ALIKE = 4
-- A group of more than this starts closed: on a small screen, and on a big one.
local SMALL, MANY = 3, 12

-- ── Text ─────────────────────────────────────────────────────────

local function cells(s) return utf8.len(s) or #s end
local function cut(s, n)
  if n <= 0 then return "" end
  if cells(s) <= n then return s end
  if not utf8.len(s) then return s:sub(1, n) end
  return s:sub(1, utf8.offset(s, n + 1) - 1)
end
local function pad(s, n)
  s = cut(s, n)
  return s .. (" "):rep(n - cells(s))
end
M.pad, M.cut = pad, cut
local span = mon.fmtUptime
local function every(s) return s < 10 and s % 1 > 0 and string.format("%.1fs", s) or span(s) end

--- `lines` broken at spaces to at most `W` cells.
function M.wrap(lines, W)
  local out = {}
  for _, line in ipairs(lines) do
    local cur = ""
    for word in tostring(line):gmatch("%S+") do
      if cur ~= "" and cells(cur) + 1 + cells(word) > W then
        out[#out + 1] = cur
        cur = ""
      end
      cur = cur == "" and cut(word, W) or cur .. " " .. word
    end
    out[#out + 1] = cur
  end
  return out
end

-- The kernel's own timers: what they are called, and what for.
local ABOUT = {
  ["kernel:cron"]          = { "Job clock", "Starts the scheduled jobs that are due." },
  ["kernel:power"]         = { "Battery check", "Watches a tablet's energy." },
  ["kernel:session_sweep"] = { "Old logins", "Ends logins that have run out." },
  ["kernel:rc_supervise"]  = { "Service watch", "Starts a service again that stopped by itself." },
  ["kernel:log_flush"]     = { "Log to disk", "Writes the newest log lines to the disk." },
}
local function sourceName(s)
  s = tostring(s or "?")
  return ABOUT[s] and ABOUT[s][1] or (s:gsub("^kernel:", ""):gsub("^compat:%a+$", "a program"):gsub("_", " "))
end

-- ── The tree ─────────────────────────────────────────────────────

--! #SEC — who sees which process. `ps` and the Monitor never had the same
--! rule: `ps` tells a user that others' processes are there and no more, and
--! the Monitor names what is theirs, the kernel's and nobody's, on their seat.
--! Neither may show more here than it did as a list. A parent that is not
--! seen is not mentioned either: its children hang from the kernel.
--! (test_proctree.lua)
local function sees(p, o, tier, user)
  if p.pid == o.hide then return nil end
  if o.all then
    if tier >= 2 or (user ~= nil and p.user == user) then return true end
    return tier >= 1 and "other" or nil
  end
  if o.seat and p.display and p.display ~= o.seat then return nil end
  return tier >= 2 or p.user == nil or p.user == user or p.user == "_kernel_"
end

local function loaded(name)
  local m = package.loaded[name]
  return type(m) == "table" and m or nil
end

--- What runs, as rows in the order of the tree, the kernel first. o:
---   seat     the display asking; session = who asks (tier and user)
---   all      `ps`: every seat, and others' processes as "(other user)"
---   front    the process in front, when that is not the seat's foreground
---   hide     a PID to leave out (the Monitor's own, at the CLI)
---   shell    the PID that `tabs` (the panels' tabs) belong to
---   small    a small screen: groups start closed sooner
--- A row has id (the same on every call), kind, depth, last (of its siblings),
--- under (how many rows are beneath it), procs (how many of them are
--- processes), shut (starts closed), label, and what its kind needs.
function M.gather(o)
  o = o or {}
  local proc = require("kernel.process")
  local sess = o.session
  local tier, user = sess and sess.tier or 0, sess and sess.user or nil
  local admin, now = tier >= 2, computer.uptime()
  local front = o.front or (o.seat and proc.getForeground(o.seat)) or nil
  local TOS = rawget(_G, "_TOS") or {}

  local function node(kind, id, label, extra)
    local n = extra or {}
    n.kind, n.id, n.label, n.kids = kind, id, label, {}
    return n
  end
  local function hang(parent, n) parent.kids[#parent.kids + 1] = n; return n end

  local root = node("kernel", "kernel", "TOS " .. tostring(TOS.version or ""),
    { right = "up " .. span(now) })

  -- Processes.
  local byPid, list = {}, proc.list()
  for _, p in ipairs(list) do
    local how = sees(p, o, tier, user)
    if how == "other" then
      byPid[p.pid] = node("other", "p" .. p.pid, "(other user)", { pid = p.pid })
    elseif how then
      local v = proc.vitals and proc.vitals(p.pid) or {}
      -- Only a shell has something to say about the program that it runs.
      if v.doing == "program" and not tostring(p.name):find("^shell:") then v.doing = "waiting" end
      local mine = mon.canAct(tier, user, o.seat, p)
      local n = node("proc", "p" .. p.pid .. ":" .. tostring(v.gen), mon.describe(p), {
        pid = p.pid, name = p.name, state = p.tsr and "TSR" or v.doing or p.state,
        owner = (p.user or "_kernel_") == "_kernel_" and "kernel" or p.user,
        tsr = p.tsr or false, cpu = p.cpuTime or 0, isFg = p.pid == front,
        canAct = mine, seat = p.display, doing = v.doing, left = v.left,
        caps = admin and p.caps or nil,
      })
      -- What the lists never said is for whoever may act on it.
      if mine or admin then
        n.age = v.created and now - v.created
        n.cmd, n.cwd, n.ports, n.wants, n.queued = v.cmd, v.cwd, v.ports, v.wants, v.queued
      end
      byPid[p.pid] = n
    end
  end

  -- Services, scheduled jobs, the network and the kernel's own.
  local groups = {}
  local svcs, jobs = {}, {}
  if admin then
    local rc = loaded("kernel.rc")
    local okS, all = pcall(rc and rc.list or error)
    if okS and type(all) == "table" and #all > 0 then
      local g = node("group", "services", "Services")
      local up = 0
      for _, s in ipairs(all) do
        if s.running then up = up + 1 end
        svcs[s.name] = hang(g, node("svc", "s:" .. s.name, s.name, {
          name = s.name, running = s.running or false, enabled = s.enabled ~= false,
          status = mon.svcStatus(s), canAct = true, svc = s,
          age = s.startedAt and now - s.startedAt }))
      end
      g.right = up .. " running"
      groups[#groups + 1] = g
    end
    local cron = loaded("kernel.cron")
    local okC, cronJobs = pcall(cron and cron.list or error)
    if okC and type(cronJobs) == "table" and #cronJobs > 0 then
      local g = node("group", "jobs", "Scheduled jobs")
      for _, j in ipairs(cronJobs) do
        local due = math.max(0, (j.lastRun or 0) + (j.interval or 0) - now)
        jobs["cron:" .. tostring(j.name)] = hang(g, node("job", "j:" .. tostring(j.id), tostring(j.name), {
          job = j, due = due, right = j.enabled and ("every " .. span(j.interval) .. ", next in " .. span(due)) or "off" }))
      end
      groups[#groups + 1] = g
    end
    local net = TOS.net and loaded("kernel.net")
    local okN, st = pcall(net and net.status or error)
    if okN and type(st) == "table" then
      groups[#groups + 1] = node("net", "net", "Network",
        { net = st, right = st.available and "port " .. tostring(st.listenPort) or "off" })
    end
  end

  -- Whose timers and listeners they are; the kernel's own get a line each.
  local timers = node("group", "timers", "Timers", { shut = true })
  local listeners = node("group", "listeners", "Listeners", { shut = true })
  local ev = loaded("kernel.event")
  local okE, regs = pcall(ev and ev.registered or error)
  for _, e in ipairs(okE and regs or {}) do
    local n = e.pid and byPid[e.pid]
    if not e.pid then n = e.service and svcs[e.service] end
    if n then
      if n.kind == "svc" or n.canAct or admin then
        n.holds = n.holds or { timers = 0, signals = {} }
        if e.kind == "timer" then n.holds.timers = n.holds.timers + e.n
        else n.holds.signals[#n.holds.signals + 1] = e.signal end
      end
    elseif admin and not e.pid then
      local many = e.n > 1 and "  x" .. e.n or ""
      if e.kind == "timer" then
        hang(timers, node("timer", "t:" .. e.source .. ":" .. tostring(e.every) .. tostring(e.service),
          sourceName(e.source), { reg = e, right = (e.every and "every " .. every(e.every) .. ", next" or "once,")
            .. " in " .. span(e.due) .. many }))
      else
        hang(listeners, node("listener", "l:" .. e.signal .. ":" .. e.source .. tostring(e.service),
          e.signal, { reg = e, right = "for " .. sourceName(e.source) .. many }))
      end
    end
  end

  -- Each process under the one that started it, a job's under the job.
  for _, p in ipairs(list) do
    local n = byPid[p.pid]
    if n then
      local up = byPid[p.parent]
      if up and up.kind == "other" then up = nil end
      if n.kind == "proc" then
        n.by = up and up.pid or nil
        n.byKernel = p.parent == nil
      end
      hang(up or (p.source == "cron" and n.kind == "proc" and jobs[p.name]) or root, n)
    end
  end

  -- The tabs of the panels asking. A program's tab is its process.
  local shell = o.shell and byPid[o.shell]
  if shell then
    local had = {}
    for i, t in ipairs(o.tabs or {}) do
      local n = t.pid and byPid[t.pid]
      if n then n.tab, n.tabType = i, t.type
      else
        local label = tostring(t.label or t.type or "?")
        local id = "tab:" .. tostring(t.type) .. ":" .. label
        had[id] = (had[id] or 0) + 1       -- two tabs may have one name
        hang(shell, node("tab", id .. ":" .. had[id], label,
          { tab = i, right = i == o.activeTab and "tab, in front" or "tab" }))
      end
    end
  end

  for _, g in ipairs(groups) do hang(root, g) end
  if #timers.kids > 0 then hang(root, timers) end
  if #listeners.kids > 0 then hang(root, listeners) end

  -- A dozen processes alike under one parent are one line.
  local function bundle(n)
    local count = {}
    for _, k in ipairs(n.kids) do
      if k.kind == "proc" and #k.kids == 0 then count[k.label] = (count[k.label] or 0) + 1 end
    end
    local kids, made = {}, {}
    for _, k in ipairs(n.kids) do
      if k.kind == "proc" and #k.kids == 0 and count[k.label] > ALIKE then
        local g = made[k.label]
        if not g then
          g = node("group", "same:" .. n.id .. ":" .. k.label, k.label, { shut = true, right = "alike" })
          made[k.label] = g
          kids[#kids + 1] = g
        end
        hang(g, k)
      else
        kids[#kids + 1] = k
        bundle(k)
      end
    end
    n.kids = kids
  end
  bundle(root)

  local rows = {}
  local function walk(n, depth, last)
    n.depth, n.last = depth, last
    rows[#rows + 1] = n
    local at, procs = #rows, 0
    for i, k in ipairs(n.kids) do
      procs = procs + walk(k, depth + 1, i == #n.kids)
    end
    if n.kind == "group" and #n.kids > (o.small and SMALL or MANY) then n.shut = true end
    n.under, n.procs, n.kids = #rows - at, procs, nil
    return procs + (n.kind == "proc" and 1 or 0)
  end
  walk(root, 0, true)
  return rows
end

--- Everything open, for fold().
M.OPEN = setmetatable({}, { __index = function() return true end })

--- The rows to show, given which branches were opened or closed by hand
--- (open[id] = true or false). Sets each one's prefix (its lines) and folded.
--- `ascii` for a screen whose frames are drawn with + and - too.
function M.fold(rows, open, ascii)
  local mid, fin, bar, dash = "├", "└", "│  ", "─"
  if ascii then mid, fin, bar, dash = "|", "`", "|  ", "-" end
  local out, last, inside = {}, {}, nil
  for _, r in ipairs(rows) do
    local d = r.depth or 0
    if not inside or d <= inside then
      last[d] = r.last
      local o = open and open[r.id]
      if o == nil then o = not r.shut end
      r.folded = (r.under or 0) > 0 and not o
      inside = r.folded and d or nil
      local pre = {}
      for i = 1, d - 1 do pre[i] = last[i] and "   " or bar end
      if d > 0 then pre[d] = (r.last and fin or mid) .. (r.folded and "+" or dash) .. " "
      elseif r.folded then pre[1] = "+ " end
      r.prefix = table.concat(pre)
      out[#out + 1] = r
    end
  end
  return out
end

--- Left and Right on row `i`: open or close its branch in `open`, or go to the
--- row it hangs from or the first one under it. Returns the id to select.
function M.step(rows, i, open, right)
  local r = rows[i]
  if not r then return nil end
  if (r.under or 0) > 0 and (r.folded and right or not r.folded and not right and (r.depth or 0) > 0) then
    open[r.id] = right
  elseif right and (r.under or 0) > 0 then return rows[i + 1] and rows[i + 1].id
  elseif not right then
    for j = i - 1, 1, -1 do
      if (rows[j].depth or 0) < (r.depth or 0) then return rows[j].id end
    end
  end
  return r.id
end

--- Each process's share of the CPU since the last look (r.share, percent).
--- `memo` is a table the caller keeps between looks. The clock of a computer
--- has steps of 0.05 s, so looks less than a second apart are not compared.
function M.shares(rows, memo)
  local now = computer.uptime()
  if not memo.at or now - memo.at >= 1 then
    local cpu, share = {}, {}
    for _, r in ipairs(rows) do
      if r.kind == "proc" then
        cpu[r.id] = r.cpu
        local was = memo.cpu and memo.cpu[r.id]
        if was then share[r.id] = math.min(100, (r.cpu - was) / (now - memo.at) * 100) end
      end
    end
    memo.at, memo.cpu, memo.share = now, cpu, share
  end
  for _, r in ipairs(rows) do r.share = memo.share[r.id] end
end

-- ── A row in words ───────────────────────────────────────────────

local WIDE = 70
-- On a screen this wide the columns stay near the names, and what each process
-- was started with is right of them.
local VERY, LIST = 120, 100
-- The columns right of the name: PID, owner, state, CPU seconds, share.
local function columns(W, pid, owner, state, cpu, share)
  if W >= WIDE then
    return string.format(" %5s %-9s %-8s %7s %4s", pid, cut(owner, 9), cut(state, 8), cpu, share)
  end
  return string.format(" %4s %-8s %4s", pid, cut(state, 8), share)
end

--- The heading of the list, for a line of `W` cells. `once`: for a list that is
--- shown once, and so has no share to show.
function M.head(W, once)
  local C = W >= VERY and LIST or W
  local right = columns(W, "PID", "Owner", "State", "CPU", once and "" or "now")
  return pad(pad(" Name", C - #right) .. right .. (C < W and "  Command" or ""), W)
end

--- One row as a line of `W` cells at most. "*" marks what is in front.
function M.line(r, W)
  local title = (r.isFg and "*" or " ") .. (r.prefix or "") .. tostring(r.label or r.name)
  if r.folded then title = title .. " (" .. r.under .. ")" end
  local C = W >= VERY and LIST or W
  if r.kind == "proc" or r.kind == "other" then
    local own = r.kind == "proc"
    local right = columns(W, tostring(r.pid), own and tostring(r.owner) or "", own and tostring(r.state) or "",
      own and string.format("%.1fs", r.cpu or 0) or "",
      own and r.share and string.format("%.0f%%", r.share) or "")
    return pad(title, C - #right) .. right .. (C < W and r.cmd and "  " .. cut(r.cmd, W - C - 2) or "")
  end
  -- Words instead of columns: in the columns' place, or as far left as they need.
  local right = tostring(r.right or r.status or "")
  if right == "" then return cut(title, W) end
  local at = math.min(C - #columns(W, "", "", "", "", "") + 1, W - cells(right))
  at = math.max(at, math.min(cells(title), W - 8) + 1)
  return cut(pad(title, at - 1) .. " " .. right, W)
end

local DOING = {
  running = "It is the one showing you this.",
  busy    = "At work on something long.",
  program = "Runs a program that was typed at its prompt.",
  drowsy  = "In the background, at half speed.",
  frozen  = "In the background and stopped, because nobody has looked at it for a while. It goes on when you switch to it.",
}

local function held(h)
  if not h then return nil end
  local parts = {}
  if h.timers > 0 then parts[1] = h.timers .. (h.timers == 1 and " timer" or " timers") end
  if #h.signals > 0 then parts[#parts + 1] = "listens for " .. table.concat(h.signals, ", ") end
  return #parts > 0 and "Holds " .. table.concat(parts, "; ") .. "." or nil
end

local function names(set)
  if type(set) ~= "table" then return nil end
  local out, blocks = {}, 0
  for k, on in pairs(set) do
    k = tostring(k)
    if not on then k = nil
    elseif k:find("^peripheral%.") then blocks = blocks + 1    -- one for each kind of block
    else out[#out + 1] = k end
  end
  table.sort(out)
  if blocks > 0 then out[#out + 1] = blocks .. (blocks == 1 and " peripheral" or " peripherals") end
  return #out > 0 and table.concat(out, ", ") or nil
end

local function procDetail(r, add)
  local doing = DOING[r.doing]
  if r.doing == "pausing" then doing = "Pausing, " .. span(math.ceil(r.left or 0)) .. " left."
  elseif not doing then
    doing = r.wants and "Waits for " .. table.concat(r.wants, ", ") .. "."
      or r.isFg and "In front, and waits for a key or a click."
      or "Waits for something to happen."
  end
  add(doing .. (r.tsr and " Marked TSR (resident)." or ""))
  add("PID " .. r.pid .. ", " .. r.owner .. (r.seat and ", seat " .. r.seat or "")
    .. (r.age and ". Started " .. span(r.age) .. " ago" .. (r.by and " by PID " .. r.by
      or r.byKernel and " by the kernel" or "") or "") .. ".")
  if r.cmd then add("Command: " .. r.cmd) end
  add(held(r.holds))
  add(string.format("CPU %.1f s in all%s.", r.cpu or 0,
    r.share and string.format(", %.0f%% since the last look", r.share) or ""))
  if r.ports and #r.ports > 0 then add("Open ports: " .. table.concat(r.ports, ", ")) end
  if (r.queued or 0) > 0 then add(r.queued .. " signals wait for it.") end
  local caps = names(r.caps)
  if caps then add("May use: " .. caps) end
  if r.cwd then add("Folder: " .. r.cwd) end
end

--- Row `r` in sentences, the most telling first.
function M.detail(r)
  local out = {}
  local function add(s) if s and s ~= "" then out[#out + 1] = s end end
  if r.kind == "proc" then procDetail(r, add)
  elseif r.kind == "other" then add("Another user's.")
  elseif r.kind == "kernel" then
    add("Everything here runs in it. " .. (r.right or "") .. ".")
    local TOS = rawget(_G, "_TOS") or {}
    if TOS.build then add("Build " .. tostring(TOS.build) .. ", " .. tostring(TOS.variant or "?") .. ".") end
  elseif r.kind == "tab" then add("A tab of this shell. Enter goes to it.")
  elseif r.kind == "svc" then
    local s = r.svc or {}
    local st = tostring(r.status or "")
    add(st:sub(1, 1):upper() .. st:sub(2) .. (r.age and " for " .. span(r.age) or "") .. "."
      .. (s.lastError and " It said: " .. tostring(s.lastError) or ""))
    add(held(r.holds))
    add("Runs as " .. ((s.user or "root") == "_kernel_" and "the kernel" or tostring(s.user or "root"))
      .. ((s.restartCount or 0) > 0 and ", started again " .. s.restartCount .. " times" or "") .. ".")
    local caps = names(s.caps)
    if caps then add("May use: " .. caps) end
    if s.deps and #s.deps > 0 then add("Needs: " .. table.concat(s.deps, ", ")) end
    if s.path then add("File: " .. s.path) end
  elseif r.kind == "job" then
    local j = r.job
    add(j.enabled and "Runs every " .. span(j.interval) .. ", next in " .. span(r.due) .. "."
      or "Switched off.")
    add("As " .. tostring(j.user or "root") .. ": " .. tostring(j.script or ""))
  elseif r.kind == "net" then
    local s = r.net
    add("This machine is " .. tostring(s.hostname) .. " (" .. tostring(s.address) .. "), port "
      .. tostring(s.listenPort) .. (s.encrypted and ", encrypted." or "."))
    local p = s.peers or {}
    add(string.format("Peers: %d trusted, %d known, %d unknown, %d blocked.",
      p.trusted or 0, p.known or 0, p.unknown or 0, p.blocked or 0))
  elseif r.kind == "timer" or r.kind == "listener" then
    local e = r.reg
    local whose = e.service and "service " .. e.service or tostring(e.source)
    if r.kind == "timer" then
      add(ABOUT[e.source] and ABOUT[e.source][2] or "A timer of " .. whose .. ".")
      add((e.n > 1 and e.n .. " of them, " or "") .. r.right .. ".")
    else
      add("Called for every " .. e.signal .. ", for " .. whose .. (e.n > 1 and ", " .. e.n .. " times" or "") .. ".")
    end
  elseif r.kind == "group" then
    add((r.under or 0) .. " in it" .. (r.right and r.right ~= "alike" and ", " .. r.right or "")
      .. ". Right opens it, Left closes it.")
  end
  return out
end

--- The line above the list: uptime, memory, processes.
function M.vitals(rows, W)
  local free  = require("kernel.hal").freeMemory()     -- garbage is not in use
  local total = computer.totalMemory and computer.totalMemory() or 0
  local n = 0
  for _, r in ipairs(rows) do if r.kind == "proc" or r.kind == "other" then n = n + 1 end end
  local up, k = span(computer.uptime()), 1024
  if (W or 80) < WIDE then
    return string.format("up %s · %dK of %dK free · %d proc", up, free // k, total // k, n)
  end
  return string.format("up %s  ·  mem [%s] %dK/%dK free %dK  ·  %d proc", up,
    mon.memBar(total - free, total, 12), (total - free) // k, total // k, free // k, n)
end

-- ── What can be done to a row ────────────────────────────────────

--- The question before a branch goes, or nil when there is no branch.
function M.question(r, W)
  local n = r.kind == "proc" and r.procs or 0
  if n < 1 then return nil end
  if (W or 80) < WIDE then
    return "Kill it and " .. n .. " more?  Y all  O only it  N no"
  end
  return string.format("Kill %s and the %d under it?   Y all %d   O only it   N no", cut(r.label, 24), n, n + 1)
end

--- The PIDs of what `pid` started, and what they started, the last first.
local function branch(proc, pid)
  local kids, out = {}, {}
  for _, p in ipairs(proc.list()) do
    if p.parent then
      kids[p.parent] = kids[p.parent] or {}
      table.insert(kids[p.parent], p)
    end
  end
  local function walk(at)
    for _, k in ipairs(kids[at] or {}) do walk(k.pid); out[#out + 1] = k end
  end
  walk(pid)
  return out
end

--- End one process and log who asked. False and why when it was refused.
--! proc.kill has the last word, by who the calling process is, and it was not
--! heard: an admin was told "Killed PID 7" about a process that went on.
function M.kill(pid, name, who)
  local proc, log = require("kernel.process"), loaded("kernel.log")
  local ok, err = proc.kill(pid, { kernel = true })
  if not ok then return false, err end
  local caller = proc.current and proc.current()
  who = who or caller and caller.principal and caller.principal.user or "kernel"
  if log then log.warn("kernel", "Killed PID " .. pid .. " (" .. tostring(name) .. ") from monitor by " .. who) end
  return true
end

--- `kill -t`: end `pid` and all that it started. `may(entry)` can say no to one
--- of them. True and how many went, or false and why.
function M.killBranch(pid, may)
  local proc = require("kernel.process")
  local caller, p = proc.current and proc.current(), proc.get(pid)
  if not p or p.state == proc.STATE.DEAD then return false, "No such process" end
  local under = branch(proc, pid)
  if caller then
    if caller.pid == pid then return false, "Refused: PID " .. pid .. " is the shell you are in" end
    for _, k in ipairs(under) do
      if k.pid == caller.pid then return false, "Refused: the shell you are in is under it" end
    end
  end
  -- The top one first: where that is refused, its children are left alone.
  local ok, err = M.kill(pid, p.name)
  if not ok then return false, err end
  local n = 1
  for _, k in ipairs(under) do
    if (not may or may(k)) and M.kill(k.pid, k.name) then n = n + 1 end
  end
  return true, n
end

--- For the Monitor tab: "switch", "kill", "killtree" and "tsr"
--- (id = PID) and "svc" (id = the service, started or stopped). True, or false
--- and why; "killtree" also returns how many it killed.
--! #SEC — who asks is the calling PROCESS, as the kernel stamped it, and never
--! an argument: no made-up session can act above the seat it runs on. The rule
--! is monitor.canAct for each process, also for each one of a branch.
function M.act(action, id)
  local proc = require("kernel.process")
  local log = loaded("kernel.log")
  local caller = proc.current and proc.current()
  if not caller then return false, "no calling process" end
  local seat, sess = caller.display, caller.principal
  local user, tier = sess and sess.user or nil, sess and sess.tier or 0

  if action == "svc" then
    if tier < 2 then return false, "admin only" end
    local okRC, rc = pcall(require, "kernel.rc")
    if not (okRC and rc and rc.list) then return false, "rc unavailable" end
    for _, s in ipairs(rc.list()) do
      if s.name == id then return mon.svcToggle(rc, s, user) end
    end
    return false, "no such service"
  end

  local p = proc.get(tonumber(id) or -1)
  if not p or p.state == proc.STATE.DEAD then return false, "no such process" end
  if seat and p.display and p.display ~= seat then return false, "not on this seat" end
  local owner = p.principal and p.principal.user or nil
  --! Below admin another user's process cannot even be named: "no such
  --! process" for one that is there would say so too.
  if tier < 2 and owner ~= nil and owner ~= user and owner ~= "_kernel_" then
    return false, "not permitted"
  end
  local function may(q)      -- q: an entry of proc.list(), or alike
    return (not seat or not q.display or q.display == seat) and mon.canAct(tier, user, seat, q)
  end
  local entry = { pid = p.pid, user = owner, display = p.display }

  if action == "switch" then
    if p.pid == caller.pid then return false, "already in front" end
    -- A scheduled job, a service's helper: the seat would sit there with
    -- nothing drawing and nothing reading its keys.
    if not p.display then return false, "It has no screen to switch to" end
    proc.setForeground(p.pid, seat, { kernel = true })
    ;(proc.signalKernel or proc.signal)(p.pid, "tos_focus")
    if log then log.info("kernel", "Switched to PID " .. p.pid .. " (" .. tostring(p.name) .. ") from monitor tab") end
    return true
  end
  --! Suspending or ending the caller would freeze the seat: it is the shell
  --! that shows the Monitor.
  if p.pid == caller.pid then
    return false, "Refused: PID " .. p.pid .. " is the shell you are in"
  end
  if not may(entry) then return false, "not permitted" end
  if action == "kill" then return M.kill(p.pid, p.name)
  elseif action == "killtree" then return M.killBranch(p.pid, may)
  elseif action == "tsr" then
    if not p.tsr then
      local ok, err = proc.goTSR(p.pid)
      return ok ~= false, err
    end
    p.tsr = false; p.state = proc.STATE.READY
    return true
  end
  return false, "unknown action"
end

return M
