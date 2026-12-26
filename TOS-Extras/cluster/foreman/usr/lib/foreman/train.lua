-- SPDX-License-Identifier: GPL-3.0-or-later
-- Copyright (C) 2026 Discover! Interactive
-- ╔══════════════════════════════════════════════════════════════╗
-- ║  foreman.train — learning from finished runs, on the cluster ║
-- ╚══════════════════════════════════════════════════════════════╝
-- Two regressions over the same features (foreman.model lists them): ridge
-- on ln(seconds) of the runs that went well, logistic on whether a run
-- failed. Both by Newton's steps: every step needs, over all runs, the
-- gradient and the matrix of second derivatives, and both are plain sums, so
-- the runs are cut into shards, each shard's part is one cluster task, and
-- the Master adds them up and solves for the step.
--
--! Not gradient descent in small steps: every step is a job, clusterd saves
--! its whole state for each change of a job, and it remembers a hundred
--! ended ones. Ridge is done in one of Newton's steps and logistic in about
--! five, where plain descent wants fifty to a hundred.
--
-- Every fourth run is kept back and never trained on. The learned weights
-- are used only if they are better on those than the simple rule and than
-- the weights in use now.

local train = {}

local model                                  -- foreman.model
local PEN = { one = 1, slope = 3, trend = 3 }    -- ridge penalties, in runs
local STEPS = 6                              -- of Newton's, for the logistic part
local SHARD = 1500                           -- characters of rows in one task
local WAIT = 90                              -- seconds for one step's job
local BETTER = 0.95                          -- of the rule's error, at most

-- ============================================================
-- One shard
-- ============================================================
-- The body of the cluster task. With weights in `w` it does a step of the
-- logistic part, without them the one step of the ridge part. It answers
-- with numbers of ten digits: { part, matrix..., gradient... }.

local BODY = [[
local I = _input
local K, M, w = I.K, I.M, I.w
local p = 7 + K + M
local A, g = {}, {}
for i = 1, p * (p + 1) / 2 do A[i] = 0 end
for i = 1, p do g[i] = 0 end
for no, line in ipairs(I.rows) do
  local r = {}
  for v in line:gmatch("%S+") do r[#r + 1] = tonumber(v) end
  local x = expand(r, K, M, I.mu, I.sd)
  local c, e = 1, r[8]
  if w then
    local t = r[8]
    for i = 1, p do t = t + w[i] * x[i] end
    local q = 1 / (1 + math.exp(-t))
    c, e = q * (1 - q), r[9] - q
  end
  local at = 0
  for i = 1, p do
    g[i] = g[i] + e * x[i]
    for j = 1, i do at = at + 1; A[at] = A[at] + c * x[i] * x[j] end
  end
  if no % 8 == 0 then pause() end
end
local out = { I.part }
for i = 1, #A do out[#out + 1] = tonumber(string.format("%.10g", A[i])) end
for i = 1, p do out[#out + 1] = tonumber(string.format("%.10g", g[i])) end
return out
]]

--- The same body, run here.
local function here(input, yield)
  local env = { _input = input, math = math, string = string, tonumber = tonumber, ipairs = ipairs, pause = yield }
  return assert(load(model.EXPAND .. BODY, "=shard", "t", env))()
end

--- One step's sums over all shards: from the cluster if `run.far`, and here
--- for every shard that did not come back.
local function step(ctx, run, shards, base)
  local d, got, late = ctx.d, {}, false
  local function input(i)
    local t = { part = i, rows = shards[i] }
    for k, v in pairs(base) do t[k] = v end
    return t
  end
  if run.far then
    local tasks = {}
    -- via_bridge: an OpenOS worker takes it when one is up.
    for i = 1, #shards do tasks[i] = { code = model.EXPAND .. BODY, input = input(i), via_bridge = true } end
    local ok, id = pcall(d.api.submit, { tasks = tasks, retry_policy = "safe", timeout = 60, priority = 6,
      submitted_by = "foreman:training" })
    if ok and id then
      ctx.W.training[id] = d.uptime()
      local till, job = d.uptime() + WAIT, nil
      repeat
        run.stopped = not d.pause(0.25)
        job = d.api.getJob(id)
      until run.stopped or not job or job.completed_at or d.uptime() > till
      if job and not job.completed_at then
        pcall(d.api.cancelJob, id)
        late = true
      end
      local by = {}
      for _, a in ipairs(job and job.assignments_list or {}) do
        for _, o in pairs(a.result and type(a.result.output_inline) == "table" and a.result.output_inline or {}) do
          local want = 1 + run.p * (run.p + 1) / 2 + run.p
          local good = type(o) == "table" and shards[o[1]] and #o == want
          for j = 1, good and want or 0 do good = good and type(o[j]) == "number" and o[j] == o[j] end
          if good then got[o[1]] = o; by[a.assigned_to or "?"] = true end
        end
      end
      for addr in pairs(by) do run.by[addr] = true end
      -- Its answer is read; the Master's list is for people's jobs.
      if d.api.forgetJob then pcall(d.api.forgetJob, id) end
      if run.stopped then error("stopped", 0) end
    else
      run.far = false
      run.why = ok and "no Manager took it" or "clusterd did not take it"
    end
  end
  local sum
  for i = 1, #shards do
    if not got[i] then
      if run.far then run.redone = run.redone + 1 end
      got[i] = here(input(i), run.yield)
    end
    if not sum then sum = got[i]
    else for j = 2, #sum do sum[j] = sum[j] + got[i][j] end end
    got[i] = nil
  end
  -- The next step would wait as long again for the same Manager.
  if late then run.far, run.why = false, "no Manager answered in time" end
  run.steps = run.steps + 1
  return sum
end

--- Solve A x = b, A given as its lower triangle by rows, by Cholesky.
local function solve(A, b, p)
  local L = {}
  local function at(i, j) return i * (i - 1) // 2 + j end
  for i = 1, p do
    for j = 1, i do
      local s = A[at(i, j)]
      for k = 1, j - 1 do s = s - L[at(i, k)] * L[at(j, k)] end
      if i == j then
        if not (s > 1e-12) then return nil end
        L[at(i, i)] = math.sqrt(s)
      else L[at(i, j)] = s / L[at(j, j)] end
    end
  end
  local x = {}
  for i = 1, p do
    local s = b[i]
    for k = 1, i - 1 do s = s - L[at(i, k)] * x[k] end
    x[i] = s / L[at(i, i)]
  end
  for i = p, 1, -1 do
    local s = x[i]
    for k = i + 1, p do s = s - L[at(k, i)] * x[k] end
    x[i] = s / L[at(i, i)]
  end
  return x
end

--- What a weight costs: a little for each, more where less is expected. None
--- for the first, the level.
local function penalty(i, K)
  if i == 1 then return 0 elseif i == 7 then return PEN.trend
  elseif i > 7 and i <= 7 + K then return PEN.slope end
  return PEN.one
end

--- Fit one of the two. Returns the weights, or nil when it did not settle.
local function fit(ctx, run, s, rows, logistic)
  local shards, size = { {} }, 0
  for _, line in ipairs(rows) do
    if size > SHARD then shards[#shards + 1], size = {}, 0 end
    local sh = shards[#shards]
    sh[#sh + 1], size = line, size + #line + 4
  end
  run.shards = math.max(run.shards, #shards)
  local p, w = run.p, nil
  if logistic then w = {}; for i = 1, p do w[i] = 0 end end
  for _ = 1, logistic and STEPS or 1 do
    local sum = step(ctx, run, shards, { K = s.K, M = s.M, mu = s.mu, sd = s.sd, w = w })
    local A, g, at = {}, {}, 1
    for i = 1, p do
      for j = 1, i do
        at = at + 1
        A[#A + 1] = sum[at] + (i == j and penalty(i, s.K) + 1e-6 or 0)
      end
    end
    for i = 1, p do g[i] = sum[at + i] - (w and penalty(i, s.K) * w[i] or 0) end
    local by = solve(A, g, p)
    if not by then return nil end
    if not w then
      for i = 1, p do by[i] = model.round(by[i]) end
      return by
    end
    local most = 0
    for i = 1, p do w[i] = model.round(w[i] + by[i]); most = math.max(most, math.abs(by[i])) end
    if most < 1e-3 then return w end
    if most > 1e3 then return nil end
  end
  return w
end

-- ============================================================
-- The runs
-- ============================================================

local function kept(n) return n % 4 == 0 end

--- One look over the history: the scheme of what there is to learn (which
--- orders and Managers get weights, and the usual values), from the runs
--- that are trained on, and every order's good runs.
local function survey(text, yield)
  local ord, mgr, runs = {}, {}, {}
  local t = { n = 0, bad = 0, lt = 0, lh = 0, all = 0, upto = 0 }
  model.each(text, function(n, key, m, tasks, size, inhand, _, secs, ok)
    t.all, t.upto = t.all + 1, n
    runs[key] = runs[key] or model.runs()
    if ok then model.addRun(runs[key], n, size, secs) end
    if kept(n) then return end
    local o = ord[key] or { n = 0, good = 0, bad = 0, y = 0, z = 0, zz = 0, zy = 0, sized = true }
    ord[key] = o
    o.n, t.n = o.n + 1, t.n + 1
    if ok then
      local y, z = math.log(secs), size > 0 and math.log(size) or 0
      if size <= 0 then o.sized = false end
      o.good, o.y, o.z, o.zz, o.zy = o.good + 1, o.y + y, o.z + z, o.zz + z * z, o.zy + z * y
    else o.bad, t.bad = o.bad + 1, t.bad + 1 end
    mgr[m] = (mgr[m] or 0) + 1
    t.lt, t.lh = t.lt + math.log(tasks), t.lh + math.log(1 + inhand)
  end, yield)
  local s = { v = 1, orders = {}, managers = {}, K = 0, M = 0, upto = t.upto }
  if t.n == 0 then return s, runs, t end
  s.lt, s.lh = model.round(t.lt / t.n), model.round(t.lh / t.n)
  local usual = (t.bad + 0.5) / (t.n + 1)
  local keys = {}
  for key, o in pairs(ord) do if o.good >= 4 then keys[#keys + 1] = key end end
  table.sort(keys, function(a, b)
    if ord[a].n ~= ord[b].n then return ord[a].n > ord[b].n end
    return a < b
  end)
  for i = 1, math.min(#keys, model.ORDERS) do
    local o = ord[keys[i]]
    local y, z = o.y / o.good, o.z / o.good
    local var = o.zz / o.good - z * z
    local sized = o.sized and var > 0.01
    if sized and s.K < model.SLOPES then s.K = s.K + 1; o.no = s.K end
    local rate = (o.bad + 2 * usual) / (o.n + 2)
    s.orders[keys[i]] = { no = o.no or 0, sized = sized, y = model.round(y), size = model.round(z),
      slope = sized and model.round((o.zy / o.good - z * y) / var) or 0,
      odds = model.round(math.log(rate / (1 - rate))) }
  end
  s.usual = model.round(math.log(usual / (1 - usual)))
  local ms = {}
  for m, n in pairs(mgr) do if m > 0 and n >= 4 then ms[#ms + 1] = m end end
  table.sort(ms, function(a, b)
    if mgr[a] ~= mgr[b] then return mgr[a] > mgr[b] end
    return a < b
  end)
  for i = 1, math.min(#ms, model.MANAGERS) do s.managers[ms[i]] = i; s.M = i end
  return s, runs, t
end

--- The second look: each run that is trained on as a line of numbers for the
--- shards, and the features' means and spreads.
local function lines(text, s, runs, yield)
  local good, all, expand = {}, {}, model.expander()
  local mu, sq, n = {}, {}, 0
  model.each(text, function(no, key, m, tasks, size, inhand, hour, secs, ok, seen)
    if kept(no) or not s.orders[key] then return end
    local r, o = model.raw(s, key, m, tasks, size, inhand, hour, model.trend(s.orders[key], runs[key], seen))
    for j = 3, 7 do r[j] = tonumber(("%.5g"):format(r[j])) end
    local x = expand(r, s.K, s.M)
    n = n + 1
    for j = 1, #x do mu[j], sq[j] = (mu[j] or 0) + x[j], (sq[j] or 0) + x[j] * x[j] end
    local base = ("%d %d %.5g %.5g %.5g %d %.5g "):format(r[1], r[2], r[3], r[4], r[5], r[6], r[7])
    if ok then good[#good + 1] = base .. ("%.5g"):format(math.log(secs) - o.y) end
    all[#all + 1] = base .. ("%.5g %d"):format(o.odds, ok and 0 or 1)
  end, yield)
  s.mu, s.sd = {}, {}
  for j = 1, 7 + s.K + s.M do
    local mean = n > 0 and mu[j] / n or 0
    local var = n > 0 and sq[j] / n - mean * mean or 0
    s.mu[j], s.sd[j] = model.round(mean), var > 1e-8 and model.round(math.sqrt(var)) or 0
  end
  return good, all
end

-- ============================================================
-- The test on what was kept back
-- ============================================================

local function meanOf(t)
  local s = 0
  for _, v in ipairs(t) do s = s + v end
  return #t > 0 and s / #t or 0
end

--- Is `a` better than `b`, run for run: by a twentieth, and by more than
--- chance would do (twice the standard error of the differences)?
local function better(a, b)
  local ma, mb = meanOf(a), meanOf(b)
  if #a < 8 or ma > BETTER * mb then return false end
  local v = 0
  for i = 1, #a do local x = b[i] - a[i] - (mb - ma); v = v + x * x end
  return mb - ma > 2 * math.sqrt(v / (#a - 1) / #a)
end

--- How far off each way of answering is on the runs kept back: | ln(said) -
--- ln(was) | for the time, and the logarithmic loss for failing.
--- `sets`: { new = scheme, old = scheme or nil }.
local function test(text, runs, sets, yield)
  local e = { dur = { first = {}, past = {} }, fail = { rule = {} }, off = {}, bad = 0 }
  for name in pairs(sets) do e.dur[name], e.fail[name], e.off[name] = {}, {}, {} end
  local expand = model.expander()
  local usual = sets.new
  model.each(text, function(no, key, m, tasks, size, inhand, hour, secs, ok, seen)
    if not kept(no) then return end
    local y, lnSize = math.log(secs), size > 0 and math.log(size) or nil
    local first, past
    if ok then
      -- The rule in two ways: from the same runs the weights are learned
      -- from, and from every run that had ended when this one began, which
      -- is what it has in use. The better of the two is what must be beaten.
      first = model.rule(runs[key], lnSize, function(n) return not kept(n) end)
      past = first and (model.rule(runs[key], lnSize, function(n) return n <= seen end) or first)
      if first then
        e.dur.first[#e.dur.first + 1], e.dur.past[#e.dur.past + 1] = math.abs(first - y), math.abs(past - y)
      end
    else e.bad = e.bad + 1 end
    local o0 = usual.orders[key]
    local function loss(odds)
      local p = math.max(1e-6, math.min(1 - 1e-6, 1 / (1 + math.exp(-odds))))
      return -math.log(ok and 1 - p or p)
    end
    e.fail.rule[#e.fail.rule + 1] = loss(o0 and o0.odds or usual.usual)
    for name, s in pairs(sets) do
      local o, x = s.orders[key], nil
      if o then x = expand(model.raw(s, key, m, tasks, size, inhand, hour, model.trend(o, runs[key], seen)), s.K, s.M, s.mu, s.sd) end
      if first then
        local say = x and s.dur and o.y + model.dot(s.dur.w, x)
        if say then e.off[name][#e.off[name] + 1] = y - say end
        e.dur[name][#e.dur[name] + 1] = math.abs((say or past) - y)
      end
      e.fail[name][#e.fail[name] + 1] = loss(x and s.fail and o.odds + model.dot(s.fail.w, x) or o0 and o0.odds or usual.usual)
    end
  end, yield)
  e.dur.rule = meanOf(e.dur.first) < meanOf(e.dur.past) and e.dur.first or e.dur.past
  return e
end

-- ============================================================
-- Training
-- ============================================================

--- Of the new weights, the old ones and none: which are used from now on.
--- "new", "old" or "rule".
local function choose(e, has, old)
  local new = has and better(e.new, e.rule)
  local was = old and better(e.old, e.rule)
  if new and was then return meanOf(e.new) <= meanOf(e.old) and "new" or "old" end
  return new and "new" or was and "old" or "rule"
end

--- Learn from the history. Runs in the process of whoever asked, and waits
--- for the cluster. `o.here`: do it all on the Master.
--- @return what `foreman model` shows, or nil and why not
function train.train(ctx, who, o)
  local d, W = ctx.d, ctx.W
  o = type(o) == "table" and o or {}
  model = ctx.use("model")
  local rows = W.rows()
  if rows < model.LEAST then
    ctx.note(who, "train", "refused", rows .. " runs so far")
    return nil, ("There are %d finished runs to learn from so far. It takes %d."):format(rows, model.LEAST)
  end
  if ctx.learning and d.uptime() - ctx.learning < 2 * WAIT then return nil, "It is learning already. Look again in a minute." end
  ctx.learning = d.uptime()
  W.training = W.training or {}
  local began = d.uptime()
  local yield = d.proc.yieldCooperative or function() end
  local far = false
  if not o.here then
    local ok, up = pcall(d.api.listManagers, function(m) return m.state == "active" end)
    far = ok and #up > 0
  end
  local run = { far = far, by = {}, steps = 0, shards = 0, redone = 0 }
  function run.yield()
    ctx.learning = d.uptime()
    yield()
    if d.proc.stopAsked and d.proc.stopAsked() then run.stopped = true; error("stopped", 0) end
  end

  local ok, res = pcall(function()
    local text = model.history(ctx)
    local s, runs, t = survey(text, run.yield)
    if t.all < model.LEAST then
      error(("Only %d of the %d runs in %s can be read. It takes %d."):format(t.all, rows, W.HISTORY, model.LEAST), 0)
    end
    d.reclaim()
    local good, all = lines(text, s, runs, run.yield)
    run.p = 7 + s.K + s.M
    local old = model.load(ctx)
    if #good >= 24 then
      local w = fit(ctx, run, s, good)
      s.dur = w and { w = w }
    end
    good = nil
    local triedFail = t.bad >= 6 and #all - t.bad >= 6
    if triedFail then
      local w = fit(ctx, run, s, all, true)
      s.fail = w and { w = w }
    end
    all = nil
    local e = test(text, runs, { new = s, old = old }, run.yield)

    -- One file holds one scheme, so where one part's old weights win they
    -- can only stay if both parts do. Time decides; it is asked for more.
    local fitted = s.dur ~= nil
    local dur = choose(e.dur, s.dur, old and old.dur)
    local fail = e.bad >= 3 and choose(e.fail, s.fail, old and old.fail) or "rule"
    local use = dur == "old" and old or s
    local name = use == s and "new" or "old"
    if fail ~= "rule" and fail ~= name then
      fail = use.fail and better(e.fail[name], e.fail.rule) and name or "rule"
    end
    local off = e.off[name]
    table.sort(off)
    if dur == "rule" then use.dur = nil
    else
      use.dur.n, use.dur.lo, use.dur.hi, use.dur.worst = #off, model.round(model.quantile(off, 0.1)),
        model.round(model.quantile(off, 0.9)), model.round(off[#off])
    end
    if fail == "rule" then use.fail = nil end
    use.durSaid = { used = dur, n = #e.dur.rule, rule = meanOf(e.dur.rule),
      off = dur ~= "rule" and meanOf(e.dur[name]) or nil,
      new = fitted and meanOf(e.dur.new) or nil }
    use.failSaid = { used = fail, n = #e.fail.rule, bad = e.bad, rule = meanOf(e.fail.rule),
      new = triedFail and meanOf(e.fail.new) or nil }
    use.upto, use.learned, use.kept = t.upto, t.n, t.all - t.n
    use.at, use.game = d.clock()
    use.took = d.uptime() - began
    use.where = { shards = run.shards, steps = run.steps, redone = next(run.by) and run.redone or nil, why = run.why,
      managers = {} }
    for addr in pairs(run.by) do
      for _, m in ipairs(d.api.listManagers()) do
        if m.address == addr then use.where.managers[#use.where.managers + 1] = m.domain_id end
      end
    end
    table.sort(use.where.managers)
    local saved, why = model.save(ctx, use)
    if not saved then error("it could not be saved: " .. tostring(why), 0) end
    return use
  end)
  ctx.learning = nil
  if not ok and run.stopped then
    ctx.note(who, "train", "stopped", "with Ctrl+C, after " .. run.steps .. (run.steps == 1 and " step" or " steps"))
    return nil, "Learning was stopped. What it knew before stays in use."
  end
  if not ok then
    ctx.note(who, "train", "failed", tostring(res))
    return nil, "Learning failed: " .. tostring(res)
  end
  ctx.note(who, "train", "done", ("%d runs, %d kept back; time by %s, failing by %s; %d steps %s"):format(
    res.learned, res.kept, res.durSaid.used, res.failSaid.used, run.steps,
    #res.where.managers > 0 and "on manager " .. table.concat(res.where.managers, ", ") or "on the Master"))
  return model.model(ctx)
end

-- For the tests.
train._solve = solve
return train
