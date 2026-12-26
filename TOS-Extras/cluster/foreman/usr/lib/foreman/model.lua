-- SPDX-License-Identifier: GPL-3.0-or-later
-- Copyright (C) 2026 Discover! Interactive
-- ╔══════════════════════════════════════════════════════════════╗
-- ║  foreman.model — how long, and how likely it fails           ║
-- ╚══════════════════════════════════════════════════════════════╝
-- Two answers to "how long will this take", from the history of runs:
--
--   the rule   the median of that order's runs, of about this size when
--              there are three such. There once an order has run a little.
--   the model  a ridge regression on ln(seconds), and a logistic one for
--              failing, over what is known before a run ends. Used only when
--              it has beaten the rule on runs it never saw (foreman.train).
--
-- Loaded for one call and let go.

local model = {}

model.MIN_RUNS = 3               -- of an order, before the rule says anything
model.LEAST = 40                 -- runs in all, before there is any learning
model.SLOPES, model.MANAGERS, model.ORDERS = 5, 6, 12     -- how many get a weight of their own
local NEAR = math.log(2)         -- "about this size": within a factor of two

-- ============================================================
-- History
-- ============================================================

--- Each run in `text` (foreman.watch writes it): calls fn(n, key, manager,
--- tasks, size, inhand, hour, seconds, ok, seen).
function model.each(text, fn, yield)
  local at, count = 1, 0
  while true do
    local nl = text:find("\n", at, true)
    if not nl then return end
    local line = text:sub(at, nl - 1)
    at = nl + 1
    local n, key, m, tasks, size, inhand, hour, secs, ok, seen =
      line:match("^(%d+) (%S+) (%d+) (%d+) (%S+) (%d+) (%d+) (%S+) ([01]) (%d+)$")
    size, secs = tonumber(size), tonumber(secs)
    if n and size and secs then
      fn(tonumber(n), key, tonumber(m), math.max(1, tonumber(tasks)), size, tonumber(inhand), tonumber(hour),
        math.max(secs, 0.05), ok == "1", tonumber(seen))
    end
    count = count + 1
    if yield and count % 32 == 0 then yield() end
  end
end

function model.history(ctx) return ctx.d.fs.readFile(ctx.W.HISTORY) or "" end

--- An order's good runs: three lists side by side, oldest first. z is
--- ln(size), false when there is none; y is ln(seconds).
function model.runs() return { n = {}, z = {}, y = {} } end
function model.addRun(r, n, size, secs)
  local i = #r.n + 1
  r.n[i], r.z[i], r.y[i] = n, size > 0 and math.log(size), math.log(secs)
end

--- The value `q` (0 to 1) of the way through a sorted list.
function model.quantile(list, q)
  local at = 1 + q * (#list - 1)
  local lo = math.floor(at)
  return list[lo] + (list[math.min(lo + 1, #list)] - list[lo]) * (at - lo)
end

--- The rule: the median of the runs `pick(i)` allows, of about this size if
--- three are, else of all. Returns ln(seconds) or nil, the runs it is from,
--- sorted, and whether any was of about this size.
function model.rule(runs, lnSize, pick)
  local near, all = {}, {}
  for i, y in ipairs(runs.y) do
    if not pick or pick(runs.n[i]) then
      all[#all + 1] = y
      if lnSize and runs.z[i] and math.abs(runs.z[i] - lnSize) <= NEAR then near[#near + 1] = y end
    end
  end
  local fits = not lnSize or #near > 0
  if #near >= 3 then all = near end
  if #all < model.MIN_RUNS then return nil, all, fits end
  table.sort(all)
  return model.quantile(all, 0.5), all, fits
end

-- ============================================================
-- What the model sees
-- ============================================================
-- A run as the model is given it: { the order's number, the Manager's, z,
-- lt, lh, hour, trend }. z is how far ln(size) is from the order's usual, lt
-- and lh how far ln(tasks) and ln(1 + in hand) are from theirs, trend how the
-- order's last three runs differed from what their size would say. The
-- order's usual ln(seconds) is taken off before and put back after, so the
-- weights hold what makes a run differ from its order's usual.
--
-- This text runs in three places: in the cluster tasks that train, on the
-- Master when it trains by itself, and here to predict. One text, so the
-- three agree.

model.EXPAND = [[
local function expand(r, K, M, mu, sd)
  local x = { 1, r[3], r[4], r[5], math.sin(r[6] * math.pi / 12), math.cos(r[6] * math.pi / 12), r[7] }
  for i = 1, K do x[7 + i] = r[1] == i and r[3] or 0 end
  for i = 1, M do x[7 + K + i] = r[2] == i and 1 or 0 end
  if mu then for j = 2, #x do x[j] = sd[j] > 0 and (x[j] - mu[j]) / sd[j] or 0 end end
  return x
end
]]

function model.expander()
  return assert(load(model.EXPAND .. "return expand", "=expand", "t", { math = math }))()
end

--- Everything here that is sent to a Manager or saved passes through ten
--- digits first, so that the same numbers are used on every machine.
function model.round(v) return tonumber(("%.10g"):format(v)) end

local PATH = "/model.dat"
function model.load(ctx)
  local raw = ctx.d.fs.readFile(ctx.dir .. PATH)
  local t = raw and ctx.d.serialize.decode(raw, { maxBytes = 65536 })
  return type(t) == "table" and t.v == 1 and type(t.orders) == "table" and type(t.managers) == "table" and t or nil
end
function model.save(ctx, t)
  return ctx.d.fs.writeFileAtomic(ctx.dir .. PATH, ctx.d.serialize.encode(t))
end

--- One run under a scheme (the orders and usual values training wrote down):
--- its raw numbers and its order there, or nil when the order was not in it.
function model.raw(s, key, m, tasks, size, inhand, hour, trend)
  local o = s.orders[key]
  if not o then return nil end
  local z = o.sized and size > 0 and math.log(size) - o.size or 0
  return { o.no, s.managers[m] or 0, z, math.log(tasks) - s.lt, math.log(1 + inhand) - s.lh, hour, trend }, o
end

function model.dot(w, x)
  local s = 0
  for j = 1, #w do s = s + w[j] * x[j] end
  return s
end

--- How the order's last three runs that had ended by `seen` differed from
--- its usual at their size.
function model.trend(o, runs, seen)
  local n, s = 0, 0
  for i = #runs.n, 1, -1 do
    if not seen or runs.n[i] <= seen then
      n, s = n + 1, s + runs.y[i] - o.y - (o.sized and runs.z[i] and o.slope * (runs.z[i] - o.size) or 0)
      if n == 3 then break end
    end
  end
  return n > 0 and s / n or 0
end

-- ============================================================
-- Asking
-- ============================================================

--- How long one run will take, and how likely it fails.
--- `q`: { key, m, tasks, size, inhand, hour }.
--- @return { runs, fail, est, lo, hi, late, from, sure }: seconds, and `sure`
---   the number of runs that stand behind it. est is nil when there is
---   nothing to go by; nil when the order never ran.
function model.predict(ctx, q, text, s)
  local runs, fails, all = model.runs(), 0, 0
  model.each(text or model.history(ctx), function(n, key, _, _, size, _, _, secs, ok)
    if key ~= q.key then return end
    all = all + 1
    if ok then model.addRun(runs, n, size, secs) else fails = fails + 1 end
  end, ctx.d.proc.yieldCooperative)
  if all == 0 then return nil end
  local out = { runs = all, fail = all >= 8 and fails / all or nil }
  s = s or model.load(ctx) or { orders = {}, managers = {} }
  if s.dur or s.fail then
    local r, o = nil, s.orders[q.key]
    if o then
      r = model.raw(s, q.key, q.m, q.tasks or 1, q.size or 0, q.inhand or 0, q.hour or 0, model.trend(o, runs))
      local x = model.expander()(r, s.K, s.M, s.mu, s.sd)
      if s.fail then out.fail = 1 / (1 + math.exp(-(o.odds + model.dot(s.fail.w, x)))) end
      if s.dur then
        local y = o.y + model.dot(s.dur.w, x)
        out.est, out.lo, out.hi = math.exp(y), math.exp(y + s.dur.lo), math.exp(y + s.dur.hi)
        -- A quarter longer than any of the runs it was tried on turned out.
        out.late = math.exp(y + math.max(s.dur.worst, 0) + 0.22)
        out.from, out.sure = "model", s.dur.n
        return out
      end
    end
  end
  local y, near, fits = model.rule(runs, (q.size or 0) > 0 and math.log(q.size) or nil)
  if not y or not fits then return out end
  out.est, out.from, out.sure = math.exp(y), "rule", #near
  if #near >= 5 then
    out.lo, out.hi = math.exp(model.quantile(near, 0.1)), math.exp(model.quantile(near, 0.9))
  end
  -- Three or four runs say little about the longest there can be.
  out.late = (#near >= 5 and 1.5 or 4) * math.exp(near[#near])
  return out
end

--- Work out how long a job will take, now that its assignments are out, and
--- keep it with the job. The slowest of them decides.
function model.estimate(ctx, r)
  local text, s, best
  for _, a in pairs(ctx.W._out) do
    if a.job == r.id and not a.cut and r.key then
      text, s = text or model.history(ctx), s or model.load(ctx) or { orders = {}, managers = {} }
      local tasks = a.tasks or 1
      local p = model.predict(ctx, { key = r.key, m = a.m, tasks = tasks, inhand = a.inhand, hour = a.hour,
        size = r.size and r.size * tasks / math.max(1, r.tasks or 1) or 0 }, text, s)
      if p then
        local fail = math.max(best and best.fail or 0, p.fail or 0)
        if not best or (p.est or 0) > (best.est or 0) then best = p end
        best.fail = fail > 0 and fail or nil
      end
    end
  end
  if not best then return end
  for _, k in ipairs({ "est", "lo", "hi", "late", "from", "sure", "fail" }) do r[k] = best[k] end
end

--- What the Foreman has learned, for `foreman model`.
function model.model(ctx)
  local s = model.load(ctx)
  local rows, rowNo = ctx.W.rows()
  local out = { runs = rows, least = model.LEAST, tz = ctx.d.tz() }
  if not s then return out end
  out.at, out.game, out.learned, out.kept, out.where, out.took = s.at, s.game, s.learned, s.kept, s.where, s.took
  out.fresh = math.max(0, rowNo - (s.upto or 0))
  out.dur, out.fail = s.durSaid, s.failSaid
  out.managers = s.dur and model.managers(s) or {}
  return out
end

--- How the Managers compare: how many times as long as the quickest each
--- takes for the same work, quickest first. Only of those it has a weight for.
function model.managers(s)
  local list, least = {}, nil
  for id, i in pairs(s.managers) do
    local j = 7 + s.K + i
    if s.sd[j] and s.sd[j] > 0 then
      local w = s.dur.w[j] / s.sd[j]
      list[#list + 1] = { id = id, times = w }
      least = math.min(least or w, w)
    end
  end
  for _, m in ipairs(list) do m.times = math.exp(m.times - least) end
  table.sort(list, function(a, b) return a.times < b.times end)
  return list
end

return model
