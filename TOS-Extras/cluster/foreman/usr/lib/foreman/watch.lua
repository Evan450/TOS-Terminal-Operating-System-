-- SPDX-License-Identifier: GPL-3.0-or-later
-- Copyright (C) 2026 Discover! Interactive
-- ╔══════════════════════════════════════════════════════════════╗
-- ║  foreman.watch — what happens on the cluster, as it happens  ║
-- ╚══════════════════════════════════════════════════════════════╝
-- Follows clusterd's event ring, the way `cluster log` reads it, and keeps
-- from it: how the Foreman's own jobs are doing, one line of history for
-- each assignment of theirs that ends (what the learning learns from), and
-- log lines for what a person would want to hear at the start of a shift.
-- It also knows when a schedule is due and starts the process that runs it.
--
-- The unit of history is one assignment on one Manager: a job is cut into
-- as many as its tasks need, and only an assignment has one duration, one
-- Manager, and one count of what that Manager had in hand.

local watch = {}

local RING = 128                 -- clusterd's event ring
local KEEP_JOBS = 30             -- ended jobs remembered
local PROBE_EVERY = 300          -- seconds between looks at the Storage Nodes
local OTHERS_EVERY = 600

function watch.new(ctx)
  local d, cfg, J, note, SYSTEM = ctx.d, ctx.cfg, ctx.J, ctx.note, ctx.SYSTEM
  local W = { jobs = {}, sched = { next = 1, list = {} }, store = {}, up = nil, training = {} }
  local JOBS, SCHED, HISTORY = ctx.dir .. "/jobs.dat", ctx.dir .. "/schedules.dat", ctx.dir .. "/history"
  W.HISTORY = HISTORY

  local out = {}                 -- [assignment id] = { t, m, inhand, job, hour, cut }
  local last                     -- the newest event already looked at
  local others = { n = 0, done = 0, failed = 0, cancelled = 0 }
  local rows, rowNo = 0, 0       -- lines in the history, and the last one's number
  local ticks, probed, busy = 0, -math.huge, nil

  local function load(path)
    local raw = d.fs.readFile(path)
    if not raw then return nil end
    local t = d.serialize.decode(raw, { maxBytes = 65536 })
    if type(t) ~= "table" then
      local kept = d.fs.setAside and d.fs.setAside(path)
      note(SYSTEM, "files", "failed", path .. " was damaged" .. (kept and "; kept as " .. kept or ""))
      return nil
    end
    return t
  end
  --- Called from a timer, where nobody can wait for a collection: a text that
  --- does not fit the memory now is written at the next look.
  function W.saveJobs()
    local ok, text = pcall(d.serialize.encode, W.jobs)
    W.unsaved = not (ok and d.fs.writeFileAtomic(JOBS, text))
    return not W.unsaved
  end
  function W.saveSched() return d.fs.writeFileAtomic(SCHED, d.serialize.encode(W.sched)) end

  --- Seconds since a job of ours was started, over restarts too.
  function W.age(r)
    if r.ended then return r.took end
    if r.boot == W.boot then return d.uptime() - r.up end
    local real, game = d.clock()
    if real and r.real then return math.max(0, real - r.real) end
    return math.max(0, (game - (r.game or game)) / 72)
  end

  local function managerNo(addr)
    for _, m in ipairs(d.api.listManagers()) do
      if m.address == addr then return m.domain_id end
    end
  end
  local function hour()
    local real, game = d.clock()
    return math.floor((real and real + d.tz() * 3600 or game) / 3600) % 24
  end

  -- ============================================================
  -- History
  -- ============================================================

  -- One line: its number, the order, the Manager, how many tasks, the size of
  -- the work, how much that Manager had in hand, the hour, the seconds it
  -- took, whether it went well, and which line was the newest when it began.
  -- The last keeps the learning honest: what ended after a run began was not
  -- known when somebody asked how long it would take.
  local function addRow(r, a, dur, ok)
    local size = r.size and r.size * (a.tasks or 1) / math.max(1, r.tasks or 1) or 0
    rowNo = rowNo + 1
    local line = ("%d %s %d %d %.6g %d %d %.2f %d %d\n"):format(rowNo, r.key, a.m or 0, a.tasks or 1, size,
      a.inhand or 0, a.hour or 0, dur, ok and 1 or 0, a.seen or 0)
    if not d.fs.appendFile(HISTORY, line) then rowNo = rowNo - 1; return end
    rows = rows + 1
    if rows > cfg.history * 1.25 then W.trim() end
  end

  --- Drop the oldest lines past the bound.
  function W.trim()
    local text = d.fs.readFile(HISTORY) or ""
    local drop, at = rows - cfg.history, 1
    while drop > 0 do
      local nl = text:find("\n", at, true)
      if not nl then break end
      at, drop = nl + 1, drop - 1
    end
    if at > 1 and d.fs.writeFileAtomic(HISTORY, text:sub(at)) then rows = cfg.history + drop end
  end

  local function countRows()
    local text = d.fs.readFile(HISTORY)
    rows, rowNo = 0, 0
    if not text then return end
    local at, lastAt = 1, 1
    while true do
      local nl = text:find("\n", at, true)
      if not nl then break end
      rows, lastAt, at = rows + 1, at, nl + 1
    end
    if at <= #text then d.fs.writeFileAtomic(HISTORY, text:sub(1, at - 1)) end     -- half a line
    rowNo = tonumber(text:sub(lastAt, lastAt + 12):match("^%d+")) or rows
  end
  function W.rows() return rows, rowNo end

  -- ============================================================
  -- Our jobs
  -- ============================================================

  --- Is the Master's job of that number still the one we started?
  local function ours(r)
    local ok, job = pcall(d.api.getJob, r.id)
    return ok and job ~= nil and job.submitted_by == r.by
  end

  local function trimJobs()
    local ended = {}
    for id, r in pairs(W.jobs) do if r.ended then ended[#ended + 1] = id end end
    table.sort(ended)
    for i = 1, #ended - KEEP_JOBS do W.jobs[ended[i]] = nil end
    --! clusterd remembers a hundred ended jobs, code and results, and writes
    --! all of it down at every change. With 45 small orders that was 119 KB,
    --! on a Master with less than that to spare: its saves failed for want of
    --! memory. What the Foreman needs of a job it has by now.
    for i = 1, #ended - cfg.results do
      local r = W.jobs[ended[i]]
      if r and not r.gone and d.api.forgetJob then r.gone = not ours(r) or pcall(d.api.forgetJob, r.id) end
    end
  end

  --- What went wrong in a job, in a few words, from its results.
  local function troubles(job)
    local tasks, bad, first = 0, 0, nil
    for _, a in pairs(job.assignments or {}) do
      local errs = a.result and a.result.errors
      local n = a.task_count or type(a.tasks_inline) == "table" and #a.tasks_inline or 1
      tasks = tasks + n
      if type(errs) == "table" and next(errs) ~= nil then
        for _, e in pairs(errs) do bad = bad + 1; first = first or e end
      elseif a.state ~= "completed" then bad = bad + n; first = first or a.reason end
    end
    if bad == 0 then return nil end
    if type(first) == "table" then first = first.error or first.message or first[1] end
    first = tostring(first or "no reason given"):gsub("%c", " ")
    return ("%d of %d tasks failed: %s"):format(bad, math.max(tasks, bad), first:sub(1, 100))
  end

  local STATE = { done = "done", failed = "failed", cancelled = "stopped" }

  local function finish(r, state, why)
    if r.ended then return end
    r.took = W.age(r)
    r.ended = true
    r.state = STATE[state] or state
    local ok, job = pcall(d.api.getJob, r.id)
    -- By the Master's clock: it may have ended while the Foreman was off.
    if ok and job and job.completed_at and job.submitted_at and job.completed_at >= job.submitted_at then
      r.took = job.completed_at - job.submitted_at
    end
    -- Every task of a job somebody stopped is unfinished, which is no failure.
    r.note = why or (state ~= "cancelled" and ok and job and troubles(job)) or nil
    r.endReal, r.endGame = d.clock()
    for aid, a in pairs(out) do if a.job == r.id then out[aid] = nil end end
    note({ kind = "system", name = r.name, account = r.account }, "job", r.state,
      ("%d %s, %.0f s%s%s"):format(r.id, r.what, r.took, r.where and ", manager " .. r.where or "",
        r.note and "; " .. r.note or ""))
    trimJobs()
    W.saveJobs()
  end

  --- A job somebody started through the Foreman.
  function W.add(r)
    r.boot, r.up = W.boot, d.uptime()
    r.real, r.game = d.clock()
    --! Numbers only go up, unless the Master lost its file and counts from 1
    --! again. The oldest is the lowest here, so with the old jobs still in the
    --! list every new one was dropped the moment it ended, result and all,
    --! until the numbers were past the old ones. What was done is in the log.
    local anew = false
    for id, old in pairs(W.jobs) do
      if id >= r.id and not ours(old) then W.jobs[id], anew = nil, true end
    end
    if anew then for _, s in ipairs(W.sched.list) do s.job = nil end end
    W.jobs[r.id] = r
    trimJobs()
    return W.saveJobs()
  end

  --- The steps of the learning are jobs too ([id] = since when), and it takes
  --- each back when it has read the answer. This is for those nobody waits for
  --- any more: whoever asked was ended meanwhile, or the machine was.
  local TRAINING = "foreman:training"
  local function dropTraining()
    for id, at in pairs(W.training) do
      if not d.api.getJob(id) then W.training[id] = nil
      elseif d.uptime() - at > 180 then
        pcall(d.api.cancelJob, id)
        if d.api.forgetJob then pcall(d.api.forgetJob, id) end
      end
    end
  end

  --- What the cluster says of our unfinished jobs, and what every Manager
  --- has in hand: at the start, and when events were missed.
  local function resync()
    local seen = {}
    for _, row in ipairs(d.api.listJobs(function(j) return j.state == "pending" or j.state == "running" end)) do
      local job = d.api.getJob(row.job_id)
      for _, a in ipairs(job and job.assignments_list or {}) do
        if a.state == "running" then
          seen[a.assignment_id] = true
          if not out[a.assignment_id] then
            -- When it began and what was in hand then is not known any more.
            out[a.assignment_id] = { t = d.uptime(), m = managerNo(a.assigned_to), job = row.job_id, cut = true }
          end
        end
      end
    end
    for aid in pairs(out) do if not seen[aid] then out[aid] = nil end end
    for _, row in ipairs(d.api.listJobs(function(j) return j.submitted_by == TRAINING end)) do
      W.training[row.job_id] = W.training[row.job_id] or -math.huge
    end
    dropTraining()
    for id, r in pairs(W.jobs) do
      if not r.ended then
        local job = d.api.getJob(id)
        if not job or job.submitted_by ~= r.by then finish(r, "lost", "the Master does not have it any more")
        elseif STATE[job.state] then finish(r, job.state) end
      end
    end
  end

  -- ============================================================
  -- Events
  -- ============================================================

  local on = {}

  function on.assignment_dispatched(e, t)
    local m = managerNo(e.manager)
    local inhand = 0
    out[e.assignment_id] = nil
    for _, a in pairs(out) do if a.m == m then inhand = inhand + 1 end end
    local a = { t = t, m = m, inhand = inhand, job = e.job_id }
    out[e.assignment_id] = a
    local r = W.jobs[e.job_id]
    if not r then return end
    a.hour, a.seen = hour(), rowNo
    local job = d.api.getJob(e.job_id)
    local rec = job and job.assignments and job.assignments[e.assignment_id]
    a.tasks = rec and (rec.task_count or type(rec.tasks_inline) == "table" and #rec.tasks_inline) or 1
    local list, seen = {}, {}
    for _, x in pairs(job and job.assignments or {}) do
      local no = x.assigned_to and managerNo(x.assigned_to)
      if no and not seen[no] then seen[no] = true; list[#list + 1] = no end
    end
    table.sort(list)
    r.where = #list > 0 and table.concat(list, ", ") or nil
  end

  function on.assignment_result(e, t)
    local a = out[e.assignment_id]
    out[e.assignment_id] = nil
    local r = W.jobs[e.job_id]
    -- The first Manager's answer, after the work had gone to a second: how
    -- long that one had it says nothing.
    if a and e.manager and managerNo(e.manager) ~= a.m then return end
    if a and r and r.key and not a.cut and e.status ~= "cancelled" then
      addRow(r, a, math.max(0, t - a.t), e.status == "ok")
    end
  end

  function on.assignment_timeout(e, t)
    local a = out[e.assignment_id]
    out[e.assignment_id] = nil
    local r = W.jobs[e.job_id]
    if a and r and r.key and not a.cut then addRow(r, a, t - a.t, false) end
  end

  -- It went with its Manager, which says nothing about the work.
  function on.assignment_missing(e) out[e.assignment_id] = nil end

  function on.job_state_change(e)
    if e.to == "cancelled" then
      for aid, a in pairs(out) do if a.job == e.job_id then out[aid] = nil end end
      local r = W.jobs[e.job_id]
      if r then finish(r, "cancelled")
      elseif not W.training[e.job_id] then others.n, others.cancelled = others.n + 1, others.cancelled + 1 end
    end
  end

  function on.job_finalized(e)
    local r = W.jobs[e.job_id]
    if r then finish(r, e.state); return end
    if e.state == "cancelled" then return end            -- counted above
    if W.training[e.job_id] then return end
    others.n = others.n + 1
    others[e.state] = (others[e.state] or 0) + 1
  end

  --- Are all of a job's assignments with a Manager? Only then can anybody
  --- say how long it will take.
  local function allOut(r)
    local job = d.api.getJob(r.id)
    if not job then return false end
    for _, a in pairs(job.assignments or {}) do if a.state == "pending" then return false end end
    return next(job.assignments or {}) ~= nil
  end

  --- Work out how long a job will take, once.
  function W.estimate(r)
    if r.asked or r.ended or not allOut(r) then return end
    r.asked, r.waited = true, W.age(r)
    local ok, err = pcall(function() ctx.use("model").estimate(ctx, r) end)
    if not ok then d.log.warn("foreman", "estimating job " .. r.id .. ": " .. tostring(err)) end
    W.saveJobs()
  end

  local away = {}              -- [Manager's number] = true, since it went
  local function manager(answer, no)
    away[no or 0] = answer == "gone" or nil
    note(SYSTEM, "manager", answer, "manager " .. tostring(no))
  end
  function on.manager_state_change(e)
    if e.to == "offline" then
      manager("gone", e.domain_id)
      for aid, a in pairs(out) do if a.m == e.domain_id then out[aid] = nil end end
    elseif e.from == "offline" then manager("back", e.domain_id) end
  end
  function on.manager_registered(e) manager("new", e.domain_id) end
  --! A Manager whose service started again says hello again, and there is no
  --! change of state to go with it: the report had it gone for good.
  function on.manager_reregistered(e) manager(away[e.domain_id or 0] and "back" or "restarted", e.domain_id) end
  function on.manager_forgotten(e) manager("removed", e.domain_id) end

  local function poll()
    local ok, newest = pcall(d.api.recentEvents, 1)
    if ok ~= W.up then
      if W.up ~= nil then note(SYSTEM, "cluster", ok and "back" or "gone", "clusterd " .. (ok and "runs" or "has stopped")) end
      W.up = ok
      if ok then last = newest[1]; resync() end
      return
    end
    if not ok or newest[1] == last then return end
    local list = d.api.recentEvents(RING)
    local from = #list
    for i, e in ipairs(list) do if e == last then from = i - 1; break end end
    local missed = last ~= nil and from == #list and #list >= RING
    last = list[1]
    for i = from, 1, -1 do
      local e = list[i]
      if on[e.kind] then on[e.kind](e.detail or {}, e.time or d.uptime()) end
    end
    if missed then resync() end
  end

  --- A job that runs far longer than its kind does. `r.late` was worked out
  --- when it started. Ten seconds more, because this looks every ten: a job of
  --- one second is not slow at two.
  local function overdue()
    for _, r in pairs(W.jobs) do
      if not r.ended and r.late and not r.slow and W.age(r) - (r.waited or 0) > r.late + 10 then
        r.slow = true
        note(SYSTEM, "job", "slow", ("%d %s has run %.0f s; about %.0f s was expected, and none of %d runs took so long")
          :format(r.id, r.what, W.age(r), r.est or 0, r.sure or 0))
        W.saveJobs()
      end
    end
  end

  -- ============================================================
  -- Schedules, and what has to wait for an answer
  -- ============================================================

  --- Is this schedule due? `s.at` is minutes into the game's day, `s.every`
  --- real seconds.
  local function due(s)
    if s.off then return false end
    if s.every then
      if not s.nextUp then
        -- After a restart it goes on from the last run, or from when it was
        -- set: a machine that restarts often would never get to it.
        local real, game = d.clock()
        local since = real and s.last and real - s.last
          or s.lastGame and game >= s.lastGame and (game - s.lastGame) / 72 or 0
        s.nextUp = d.uptime() + math.max(30, math.min(s.every - since, s.every))
      end
      if d.uptime() < s.nextUp then return false end
      s.nextUp = d.uptime() + s.every
      return true
    end
    local _, game = d.clock()
    local was = s.seen
    s.seen = game
    -- The first look only sets the clock; one put back starts over.
    if not was or game < was then return false end
    local next = (was // 86400) * 86400 + s.at * 60
    if next <= was then next = next + 86400 end
    return next <= game
  end

  local function work(list, probe)
    if probe then W.probe() end
    for _, r in pairs(W.jobs) do W.estimate(r) end
    for _, id in ipairs(list) do
      local ok, err = pcall(function() ctx.use("orders").fire(ctx, id) end)
      if not ok then
        d.log.warn("foreman", "schedule " .. id .. ": " .. tostring(err))
        note(SYSTEM, "schedule", "failed", id .. ": " .. tostring(err))
      end
    end
  end

  --- Ask the Storage Nodes whether they are there. Waits for each that is not.
  function W.probe()
    probed = d.uptime()
    local store = d.store and d.store()
    if not store then return end
    local okA, there = pcall(store.available)
    if not okA or not there then W.store = {}; return end
    local ok, res = pcall(store.list, "foreman/", 1)
    if not ok or type(res) ~= "table" then return end
    local gone = {}
    for _, addr in ipairs(res.missing or {}) do gone[addr] = true end
    for _, addr in ipairs(store.members()) do
      local was, is = W.store[addr], not gone[addr]
      if was ~= nil and was ~= is or (was == nil and not is) then
        note(SYSTEM, "storage", is and "back" or "gone", "Storage Node " .. addr:sub(1, 8))
      end
      W.store[addr] = is
    end
  end

  function W.tick()
    local ok, err = pcall(poll)
    if not ok then
      if W.lastErr ~= err then d.log.warn("foreman", "watching the cluster: " .. tostring(err)) end
      W.lastErr = err
      pcall(resync)
    end
    if W.unsaved then W.saveJobs() end
    ticks = ticks + 1
    if ticks % 5 ~= 0 then return end
    overdue()
    pcall(dropTraining)
    if others.n > 0 then
      others.since = others.since or d.uptime()
      if d.uptime() - others.since >= OTHERS_EVERY then
        note(SYSTEM, "others", "done", ("%d jobs that were not started here ended: %d done, %d failed, %d cancelled")
          :format(others.n, others.done, others.failed, others.cancelled))
        others = { n = 0, done = 0, failed = 0, cancelled = 0 }
      end
    end
    -- One process at a time does what has to wait. One that was killed, or
    -- hangs, is given up after ten minutes.
    if busy and d.uptime() - busy < 600 then return end
    local list = {}
    for _, s in ipairs(W.sched.list) do if due(s) then list[#list + 1] = s.id end end
    local probe = W.up and d.uptime() - probed >= PROBE_EVERY
    local ask = false
    for _, r in pairs(W.jobs) do ask = ask or not r.ended and not r.asked and allOut(r) end
    if #list == 0 and not probe and not ask then return end
    busy = d.uptime()
    d.spawn("foreman", function()
      local okW, why = pcall(work, list, probe)
      busy = nil
      if not okW then d.log.warn("foreman", tostring(why)) end
    end)
  end

  function W.open()
    W.boot = ("%d-%d"):format(math.floor(d.uptime()), J.last())
    W.jobs = {}
    for id, r in pairs(load(JOBS) or {}) do
      if type(id) == "number" and type(r) == "table" and type(r.what) == "string" and type(r.name) == "string" then
        r.id = id
        W.jobs[id] = r
      end
    end
    local s = load(SCHED)
    if s and type(s.list) == "table" then
      W.sched = { next = tonumber(s.next) or 1, list = {} }
      for _, x in ipairs(s.list) do
        if type(x) == "table" and tonumber(x.id) and type(x.order) == "string" and (tonumber(x.every) or tonumber(x.at)) then
          x.nextUp, x.seen = nil, nil
          W.sched.list[#W.sched.list + 1] = x
        end
      end
    end
    countRows()
    pcall(poll)                  -- where the ring stands now
  end

  W._out = out
  return W
end

return watch
