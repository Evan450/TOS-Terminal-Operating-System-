-- SPDX-License-Identifier: GPL-3.0-or-later
-- Copyright (C) 2026 Discover! Interactive
-- ╔══════════════════════════════════════════════════════════════╗
-- ║  foreman.report — what happened since somebody's last shift  ║
-- ╚══════════════════════════════════════════════════════════════╝
-- Read from the log, one entry at a time, and from what is so now. What it
-- suggests are plain rules, each with the reason beside it: nothing here is
-- guessed by a model. Loaded for one call; foreman.words makes text of it.

local report = {}

local KEEP = 6                   -- of each kind of line; the rest is counted

local function add(list, x)
  if #list < KEEP then list[#list + 1] = x else list.more = (list.more or 0) + 1 end
end

--- What the log says from entry `from` on, or from a time on: `sinceReal`,
--- and `sinceGame` for an entry written while the real time was not known.
local function past(ctx, from, sinceReal, sinceGame)
  local r = { jobs = { done = 0, failed = 0, stopped = 0, lost = 0, slow = 0 }, bad = {}, orders = {},
    others = { done = 0, failed = 0, cancelled = 0 }, managers = {}, storage = {}, cluster = 0, starts = 0,
    refused = { n = 0, seats = {} }, people = {}, model = { asked = 0, done = 0, refused = 0, failed = 0, lines = {} },
    log = {}, skipped = {}, unstarted = {}, shifts = 0, entries = 0 }
  local function came(t, e)
    local x = t[e.what] or { gone = 0, back = 0 }
    t[e.what] = x
    if e.answer == "gone" then x.gone = x.gone + 1 elseif e.answer == "back" then x.back = x.back + 1 end
    x.last = e.answer
  end
  ctx.J.scan(from, function(e)
    if sinceReal and e.real then if e.real < sinceReal then return end
    elseif sinceGame and e.game < sinceGame then return end
    r.entries = r.entries + 1
    r.first = r.first or { real = e.real, game = e.game }
    if e.kind == "model" then
      -- What it only looked at is in the log.
      if r.model[e.answer] then
        r.model[e.answer] = r.model[e.answer] + 1
        add(r.model.lines, e.answer .. ": " .. e.what)
      end
    elseif e.verb == "ask" then
      if e.answer ~= "refused" then r.model.asked = r.model.asked + 1 end
    elseif e.verb == "job" then
      local j = r.jobs
      if j[e.answer] then j[e.answer] = j[e.answer] + 1 end
      if e.answer == "failed" or e.answer == "lost" then add(r.bad, e.what) end
      local order = e.what:match("^%d+ ([^%s,]+)")
      if order and (e.answer == "done" or e.answer == "failed") then
        local o = r.orders[order] or { done = 0, failed = 0 }
        r.orders[order] = o
        o[e.answer] = o[e.answer] + 1
        if e.answer == "failed" then o.why = e.what:match("tasks failed: (.*)$") end
      end
    elseif e.verb == "others" then
      for n, what in e.what:gmatch("(%d+) (%l+)") do
        if r.others[what] then r.others[what] = r.others[what] + tonumber(n) end
      end
    elseif e.verb == "manager" then came(r.managers, e)
    elseif e.verb == "storage" then came(r.storage, e)
    elseif e.verb == "cluster" then if e.answer == "gone" then r.cluster = r.cluster + 1 end
    elseif e.verb == "service" then if e.answer == "started" then r.starts = r.starts + 1 end
    elseif e.verb == "sign-on" then
      if e.answer == "refused" then
        r.refused.n = r.refused.n + (tonumber(e.what:match("^(%d+) more tr")) or 1)
        if e.seat ~= "-" then r.refused.seats[e.seat] = (r.refused.seats[e.seat] or 0) + 1 end
      else r.shifts = r.shifts + 1 end
    elseif e.verb == "enroll" or e.verb == "remove" or e.verb == "change" then
      if e.answer == "done" then add(r.people, e.verb .. ": " .. e.what) end
    elseif e.verb == "log" and e.answer == "failed" then add(r.log, e.what)
    elseif e.verb == "log check" and e.answer == "failed" then add(r.log, "a check found: " .. e.what)
    elseif e.kind == "schedule" and e.answer == "refused" then
      local id = e.what:match("^schedule (%d+)")
      if id then r.skipped[id] = (r.skipped[id] or 0) + 1 end
    elseif e.kind == "schedule" and e.verb == "start" then
      local id, why = e.what:match("^schedule (%d+): (.*)$")
      if id then
        r.unstarted[id] = { n = (r.unstarted[id] or { n = 0 }).n + 1, why = why }
      else
        id = e.what:match("^job %d+ %(schedule (%d+)%)")
        if r.unstarted[id or ""] then r.unstarted[id].mended = true end
      end
    end
  end)
  return r
end

--- What is so at this moment.
local function present(ctx, r)
  local d, W = ctx.d, ctx.W
  local now = { running = {}, schedulesOff = {}, away = {}, active = 0 }
  for _, j in ipairs(ctx.use("orders").jobs(ctx)) do
    if j.state == "running" then now.running[#now.running + 1] = j end
  end
  local ok, list = pcall(d.api.listManagers)
  now.up = ok
  for _, m in ipairs(ok and list or {}) do
    if m.state == "active" then now.active = now.active + 1
    else now.away[#now.away + 1] = { id = m.domain_id, state = m.state } end
  end
  now.nodesGone = {}
  for addr, there in pairs(W.store) do if not there then now.nodesGone[#now.nodesGone + 1] = addr:sub(1, 8) end end
  for _, s in ipairs(W.sched.list) do
    if s.off then now.schedulesOff[#now.schedulesOff + 1] = { id = s.id, what = s.what, off = s.off } end
  end
  local free = d.fs.spaceFree and d.fs.spaceFree(ctx.dir)
  now.space = type(free) == "number" and free or nil
  r.now = now
  return now
end

--- What to do about it. Each: { what to do, why }.
local function suggest(ctx, r, now, manage)
  local out = {}
  local function say(what, why) out[#out + 1] = { what = what, why = why } end
  if not now.up then say("Start clusterd: service start clusterd", "It is not running, so no work goes out.")
  elseif now.active == 0 then
    say("Look at the Managers: cluster managers", "None of them is up, so no order can be started.")
  end
  if #r.log > 0 then say("Check the log: foreman log check", "It says: " .. r.log[1] .. ".") end
  for _, j in ipairs(now.running) do
    if j.slow then
      say(("Look at job %d: foreman jobs %d, or stop it: foreman stop %d"):format(j.id, j.id, j.id),
        { age = j.age, est = j.est, sure = j.sure, what = j.what })
    end
  end
  for name, o in pairs(r.orders) do
    if o.failed >= 2 and o.failed * 3 >= o.failed + o.done then
      say("Look at the order " .. name, ("It failed %d of %d times%s."):format(o.failed, o.failed + o.done,
        o.why and ", last with: " .. o.why or ""))
    end
  end
  for what, x in pairs(r.managers) do
    if x.gone >= 3 then
      say("Look at the power and the link of " .. what, ("It went away %d times."):format(x.gone))
    end
  end
  for what, x in pairs(r.storage) do
    if x.gone >= 3 then say("Look at " .. what, ("It went away %d times."):format(x.gone)) end
  end
  for _, s in ipairs(now.schedulesOff) do
    r.skipped[tostring(s.id)] = nil
    if r.unstarted[tostring(s.id)] then r.unstarted[tostring(s.id)].mended = true end
    say(("Set schedule %d anew, or take it off: foreman unschedule %d"):format(s.id, s.id),
      ("%s does not run any more: %s."):format(s.what, s.off))
  end
  for id, x in pairs(r.unstarted) do
    local there = false
    for _, s in ipairs(ctx.W.sched.list) do there = there or tostring(s.id) == id end
    if there and not x.mended then
      say(("See that schedule %s can start, or take it off: foreman unschedule %s"):format(id, id), "Last time: " .. x.why)
    end
  end
  for id, n in pairs(r.skipped) do
    if n >= 2 then
      say("Give schedule " .. id .. " more time between runs", ("%d times it was due while its last job still ran."):format(n))
    end
  end
  if r.refused.n >= 3 then
    local most, at = 0, nil
    for seat, n in pairs(r.refused.seats) do if n > most then most, at = n, seat end end
    say("Find out who tried to sign on" .. (at and " at " .. at or ""), r.refused.n .. " tries were refused.")
  end
  if now.space and now.space < 32768 then
    say("Make room on the Master's disk", ("%d KB are free. When it is full the log cannot be written, and the Foreman does nothing."):format(now.space // 1024))
  end
  if manage then
    local model = ctx.use("model")
    local m = model.model(ctx)
    if not m.dur then
      if m.runs >= m.least then say("Let it learn: foreman train", m.runs .. " runs have ended and nothing is learned from them yet.") end
    elseif m.fresh >= 40 then
      say("Let it learn again: foreman train", m.fresh .. " runs have ended since it last did.")
    end
    local least, most
    for _, x in ipairs(m.managers or {}) do
      local ok, there = pcall(ctx.d.api.getManager, x.id)
      if ok and there and there.state == "active" then least = least or x; most = x end
    end
    if most and most.times / least.times >= 2 then
      say(("See what else manager %d does"):format(most.id), ("The same work takes it about %.1f times as long as manager %d, by what was learned.")
        :format(most.times / least.times, least.id))
    end
  end
  return out
end

--- `o.ago`: seconds to look back, in place of "since my last shift".
function report.report(ctx, who, o)
  local ago = type(o) == "table" and tonumber(o.ago) or nil
  if not ago and not who.key then ago = 86400 end
  local real, game = ctx.d.clock()
  local r
  if ago then
    r = past(ctx, 1, real and real - ago, game - ago * 72)
    r.ago = ago
  else
    r = past(ctx, (who.mark or 0) + 1)
    r.last = who.seen
    r.firstShift = (who.mark or 0) == 0
  end
  local manage = who.tier >= 3 or ctx.roles[who.role or "watch"] >= ctx.roles.manage
  r.suggest = suggest(ctx, r, present(ctx, r), manage)
  r.tz, r.at = ctx.d.tz(), real
  r.orders, r.skipped = nil, nil
  return r
end

return report
