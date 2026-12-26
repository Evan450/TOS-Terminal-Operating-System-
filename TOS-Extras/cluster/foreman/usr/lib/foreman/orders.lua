-- SPDX-License-Identifier: GPL-3.0-or-later
-- Copyright (C) 2026 Discover! Interactive
-- ╔══════════════════════════════════════════════════════════════╗
-- ║  foreman.orders — work orders, their jobs and schedules      ║
-- ╚══════════════════════════════════════════════════════════════╝
-- An order is a file: a table of data and, in `task`, the body of a cluster
-- task. The table is read as data and never run here. The body runs on the
-- Managers, so it is code root installed, as an ai-exec template is. What a
-- person gives when starting one reaches the body in `_input`, as values;
-- it is never put into the code.
--
-- Loaded for one call. `ctx` is the core's; `who` is the shift that asks.

local orders = {}

local SHIPPED = "/usr/share/foreman-orders"
local MAX_FILE, MAX_PARAMS, MAX_ORDERS = 16384, 12, 60
local MAX_PARTS, MAX_TEXT = 200, 200
local MAX_SCHEDULES, LEAST_EVERY = 20, 300
local RANK = { work = 2, manage = 3 }

local function own(ctx) return ctx.dir .. "/orders" end
local function goodName(n) return type(n) == "string" and #n <= 24 and n:match("^%l[%l%d%-]*$") ~= nil end

-- ============================================================
-- Order files
-- ============================================================

--- The body, written between long brackets, which the data reader does not
--- know: cut out before it reads the rest. Plain searches, because a pattern
--- over a long string is slow on OpenComputers.
local function cutBody(text)
  local at = 1
  while true do
    local s = text:find("[", at, true)
    if not s then return text, nil end
    local e = s + 1
    while text:sub(e, e) == "=" do e = e + 1 end
    if text:sub(e, e) == "[" and text:sub(math.max(1, s - 24), s - 1):match("task%s*=%s*$") then
      local close = "]" .. ("="):rep(e - s - 1) .. "]"
      local c = text:find(close, e + 1, true)
      if not c then return nil, "the task has no end (" .. close .. ")" end
      local body = text:sub(e + 1, c - 1):gsub("^\r?\n", "")
      return text:sub(1, s - 1) .. '""' .. text:sub(c + #close), body
    end
    at = s + 1
  end
end

local function finite(v) return type(v) == "number" and v == v and v ~= math.huge and v ~= -math.huge end

--- Check one parameter's declaration. Returns why it is wrong, or nil.
local function badParam(k, p)
  if type(k) ~= "string" or not k:match("^%l[%w_]*$") or #k > 16 or k == "part" then return "bad parameter name " .. tostring(k) end
  if type(p) ~= "table" then return k .. " is not a table" end
  if p.type == "int" or p.type == "number" then
    if not (finite(p.min) and finite(p.max) and p.min <= p.max) then return k .. " needs min and max" end
  elseif p.type == "choice" then
    if type(p.choices) ~= "table" or #p.choices == 0 or #p.choices > 20 then return k .. " needs choices" end
    for _, c in ipairs(p.choices) do if type(c) ~= "string" or #c > 40 then return k .. " has a choice that is not text" end end
  elseif p.type == "text" then
    if p.max ~= nil and not (finite(p.max) and p.max >= 1 and p.max <= MAX_TEXT) then return k .. ": max is 1 to " .. MAX_TEXT end
  elseif p.type ~= "bool" then return k .. " has no type: int, number, bool, choice or text" end
end

--- One value for a parameter, from what was typed. value, or nil and why.
local function value(k, p, v)
  local s = tostring(v)
  if p.type == "bool" then
    if v == true or s == "yes" or s == "true" or s == "1" then return true end
    if v == false or s == "no" or s == "false" or s == "0" then return false end
    return nil, k .. " is yes or no"
  elseif p.type == "choice" then
    for _, c in ipairs(p.choices) do if c == s then return c end end
    return nil, k .. " is one of: " .. table.concat(p.choices, ", ")
  elseif p.type == "text" then
    if #s > (p.max or MAX_TEXT) then return nil, k .. " has at most " .. (p.max or MAX_TEXT) .. " characters" end
    if s:find("%c") then return nil, k .. " cannot hold control characters" end
    return s
  end
  local n = #s <= 40 and tonumber(s) or nil
  if n and p.type == "int" then n = math.tointeger(n) end
  if not finite(n) then return nil, k .. " is a " .. (p.type == "int" and "whole number" or "number") end
  if n < p.min or n > p.max then return nil, ("%s is %s to %s"):format(k, p.min, p.max) end
  return n
end

--- Read an order's text. The order, or nil and why it is not one.
function orders.parse(ctx, text)
  if type(text) ~= "string" or #text > MAX_FILE then return nil, "it is over " .. MAX_FILE // 1024 .. " KB" end
  local rest, body = cutBody(text)
  if not rest then return nil, body end
  local t, err = ctx.d.serialize.decode(rest, { maxBytes = MAX_FILE })
  if type(t) ~= "table" then return nil, "it does not read as data: " .. tostring(err or "not a table"):gsub("^.-:%d+: ", "") end
  local o = { task = body or t.task, params = t.params or {}, parts = t.parts or 1, size = t.size,
    role = t.role or "work", description = tostring(t.description or ""):gsub("%c", " "):sub(1, 120),
    timeout = t.timeout or 0, priority = t.priority or 5, retry = t.retry or "safe",
    worker = t.worker == true }
  if type(o.task) ~= "string" or not o.task:find("%S") then return nil, "it has no task" end
  local fn, why = load(o.task, "=task", "t", {})         -- only to see that it compiles
  if not fn then return nil, "its task: " .. tostring(why) end
  if type(o.params) ~= "table" then return nil, "params is not a table" end
  local n = 0
  for k, p in pairs(o.params) do
    n = n + 1
    local bad = badParam(k, p)
    if bad then return nil, bad end
    if p.default ~= nil then
      local _, no = value(k, p, p.default)
      if no then return nil, "the default: " .. no end
    end
  end
  if o.params.parts and o.parts ~= "parts" then return nil, "a parameter called parts has to be the order's parts" end
  if n > MAX_PARAMS then return nil, "it has more than " .. MAX_PARAMS .. " parameters" end
  if not RANK[o.role] then return nil, "role is work or manage" end
  local function numeric(k) return o.params[k] and (o.params[k].type == "int" or o.params[k].type == "number") end
  if type(o.parts) == "string" and not (numeric(o.parts) and o.params[o.parts].type == "int")
     or type(o.parts) ~= "string" and not (math.type(o.parts) == "integer" and o.parts >= 1 and o.parts <= MAX_PARTS) then
    return nil, "parts is a number up to " .. MAX_PARTS .. ", or the name of an int parameter"
  end
  if o.size ~= nil and not numeric(o.size) then return nil, "size is the name of a number parameter" end
  if not finite(o.timeout) or o.timeout < 0 then return nil, "timeout is a number of seconds" end
  if not finite(o.priority) or o.priority < 0 or o.priority > 9 then return nil, "priority is 0 to 9" end
  if o.retry ~= "safe" and o.retry ~= "once" and o.retry ~= "none" then return nil, "retry is safe, once or none" end
  -- What it learned about one task says nothing about another: the history
  -- goes by the name and what the task is.
  o.mark = ctx.d.crypto.hash(o.task .. "|" .. tostring(o.size)):sub(1, 4)
  return o
end

--- Where an order's file is: root's own comes before the one that shipped.
local function find(ctx, name)
  if not goodName(name) then return nil end
  for _, dir in ipairs({ own(ctx), SHIPPED }) do
    local path = dir .. "/" .. name .. ".lua"
    if ctx.d.fs.exists(path) then return path, dir == SHIPPED end
  end
end

function orders.load(ctx, name)
  local path = find(ctx, name)
  if not path then return nil, "There is no order called '" .. tostring(name):sub(1, 24):gsub("%c", " ") .. "'. See: foreman orders" end
  if (ctx.d.fs.size(path) or 0) > MAX_FILE then return nil, "The order " .. name .. " is too big." end
  local o, why = orders.parse(ctx, ctx.d.fs.readFile(path))
  if not o then return nil, "The order " .. name .. " cannot be used: " .. tostring(why) end
  o.name, o.key = name, name .. "~" .. o.mark
  return o
end

local function names(ctx)
  local seen, list = {}, {}
  for _, dir in ipairs({ own(ctx), SHIPPED }) do
    for _, f in ipairs(ctx.d.fs.exists(dir) and ctx.d.fs.list(dir) or {}) do
      local n = tostring(f):match("^(.*)%.lua$")
      if n and goodName(n) and not seen[n] then seen[n] = true; list[#list + 1] = n end
    end
  end
  table.sort(list)
  return list
end

--- Every order: name, what it does, its parameters, and why one cannot be
--- used.
function orders.orders(ctx)
  local out = {}
  for _, n in ipairs(names(ctx)) do
    local o, why = orders.load(ctx, n)
    if o then out[#out + 1] = { name = n, description = o.description, role = o.role, params = o.params }
    else out[#out + 1] = { name = n, bad = why } end
    if ctx.d.proc.yieldCooperative then ctx.d.proc.yieldCooperative() end
  end
  return out
end

--- root puts an order in place, from the text of a file.
function orders.orderAdd(ctx, who, name, text)
  if not goodName(name) then return nil, "An order's name is small letters, digits and -, up to 24." end
  local o, why = orders.parse(ctx, text)
  if not o then
    ctx.note(who, "order add", "refused", name .. ": " .. tostring(why))
    return nil, "That is not an order: " .. tostring(why)
  end
  local fs, dir = ctx.d.fs, own(ctx)
  if not fs.exists(dir) then fs.makeDirectory(dir) end
  local new = not fs.exists(dir .. "/" .. name .. ".lua")
  if new and #names(ctx) >= MAX_ORDERS then return nil, "There are " .. MAX_ORDERS .. " orders already." end
  local ok, err = fs.writeFileAtomic(dir .. "/" .. name .. ".lua", text)
  if not ok then return nil, "It could not be saved: " .. tostring(err) end
  ctx.note(who, "order add", "done", ("%s (%s%s)"):format(name, new and "new, " or "changed, ", o.mark))
  return { name = name, new = new }
end

function orders.orderRemove(ctx, who, name)
  local path, shipped = find(ctx, name)
  if not path then return nil, "There is no order called that." end
  if shipped then return nil, "That one came with the package. An order of your own with its name takes its place." end
  local ok, err = ctx.d.fs.remove(path)
  if not ok then return nil, "It could not be removed: " .. tostring(err) end
  ctx.note(who, "order remove", "done", name)
  return { name = name }
end

-- ============================================================
-- Starting and stopping
-- ============================================================

--- Values for all of an order's parameters, or nil and why.
local function values(o, given)
  local p = {}
  for k in pairs(given) do
    if not o.params[k] then
      local known = {}
      for n in pairs(o.params) do known[#known + 1] = n end
      table.sort(known)
      return nil, ("%s has no parameter '%s'%s"):format(o.name, tostring(k):sub(1, 20),
        #known > 0 and "; it has " .. table.concat(known, ", ") or "")
    end
  end
  for k, def in pairs(o.params) do
    local v = given[k]
    if v == nil then v = def.default end
    if v == nil then return nil, ("%s needs %s=..."):format(o.name, k) end
    local got, why = value(k, def, v)
    if why then return nil, why end
    p[k] = got
  end
  return p
end

local function paramText(name, p)
  local list = {}
  for k, v in pairs(p) do list[#list + 1] = k .. "=" .. (v == true and "yes" or v == false and "no" or tostring(v)) end
  table.sort(list)
  return name .. (#list > 0 and " " .. table.concat(list, " ") or "")
end

local WHY = {
  no_eligible_manager = "no Manager is up (see: cluster managers)",
  queue_full = "too many jobs are waiting already (see: cluster jobs)",
  task_too_large = "its task is too big to send",
}

--- Submit an order. The job's record, or nil and why.
local function submit(ctx, who, o, p, what)
  local parts = type(o.parts) == "string" and p[o.parts] or o.parts
  if parts < 1 or parts > MAX_PARTS then return nil, "parts is 1 to " .. MAX_PARTS end
  local tasks = {}
  for i = 1, parts do
    local input = { part = i, parts = parts }
    for k, v in pairs(p) do input[k] = v end
    tasks[i] = { code = o.task, input = input, via_bridge = o.worker or nil }
  end
  local by = "foreman:" .. who.name
  local ok, id, why = pcall(ctx.d.api.submit, { tasks = tasks, retry_policy = o.retry, timeout = o.timeout,
    priority = o.priority, submitted_by = by })
  if not ok then return nil, "the cluster Master did not take it: " .. tostring(id):gsub("^.-:%d+: ", "") end
  if not id then
    why = tostring(why)
    return nil, WHY[why:match("^[%l_]+")] or why
  end
  local r = { id = id, order = o.name, key = o.key, what = what, by = by, name = who.name,
    who = who.key, account = who.account, size = o.size and p[o.size] or nil, tasks = parts, schedule = who.schedule }
  ctx.W.add(r)
  return r
end

--- What a job looks like from outside.
local function view(ctx, r)
  return { id = r.id, what = r.what, by = r.name, state = r.ended and r.state or "running",
    took = r.ended and r.took or nil, age = not r.ended and ctx.W.age(r) or nil, where = r.where, note = r.note,
    est = r.est, lo = r.lo, hi = r.hi, from = r.from, sure = r.sure, fail = r.fail, slow = r.slow,
    real = r.real, game = r.game, schedule = r.schedule }
end

--- Start an order. `given`: { name = value }, as typed.
function orders.start(ctx, who, name, given)
  given = type(given) == "table" and given or {}
  local o, why = orders.load(ctx, name)
  local p
  if o and ctx.roles[who.role] < RANK[o.role] then
    o, why = nil, ("The order %s needs the role %s; yours is %s."):format(name, o.role, who.role)
  end
  if o then p, why = values(o, given) end
  if not p then
    ctx.note(who, "start", "refused", (o and o.name .. ": " or "") .. tostring(why))
    return nil, why
  end
  local what = paramText(o.name, p)
  local r, no = submit(ctx, who, o, p, what)
  if not r then
    ctx.note(who, "start", "failed", what .. ": " .. no)
    return nil, "Not started: " .. no
  end
  ctx.note(who, "start", "done", ("job %d: %s"):format(r.id, what))
  -- It goes out within the scheduler's next look, about a second. Waited for
  -- here, so that the answer can say where it went.
  local till = ctx.d.uptime() + 4
  while not r.where and not r.ended and ctx.d.uptime() < till do
    if not ctx.d.pause(0.25) then break end
    ctx.W.tick()
  end
  ctx.W.estimate(r)
  return view(ctx, r)
end

--- One started by somebody else needs the role manage.
function orders.stop(ctx, who, id)
  id = math.tointeger(tonumber(id))
  local r = id and ctx.W.jobs[id]
  if not r then return nil, "The Foreman started no job of that number. (cluster cancel stops any, as root.)" end
  if r.who ~= who.key and ctx.roles[who.role] < ctx.roles.manage then
    ctx.note(who, "stop", "refused", ("job %d is %s's"):format(id, r.name))
    return nil, ("Job %d is %s's. Stopping it needs the role manage."):format(id, r.name)
  end
  if r.ended then return nil, ("Job %d has ended already (%s)."):format(id, r.state) end
  local ok, done, why = pcall(ctx.d.api.cancelJob, id)
  if not ok or not done then
    why = tostring(ok and why or done)
    ctx.note(who, "stop", "failed", ("job %d: %s"):format(id, why))
    return nil, "It could not be stopped: " .. why
  end
  ctx.note(who, "stop", "done", ("job %d: %s"):format(id, r.what))
  ctx.W.tick()
  return view(ctx, r)
end

function orders.jobs(ctx)
  local out = {}
  for _, r in pairs(ctx.W.jobs) do out[#out + 1] = view(ctx, r) end
  table.sort(out, function(a, b) return a.id < b.id end)
  return out
end

--- One job, with what its tasks answered.
function orders.job(ctx, _, id)
  id = math.tointeger(tonumber(id))
  local r = id and ctx.W.jobs[id]
  if not r then return nil, "The Foreman started no job of that number, or it is too long ago." end
  local v = view(ctx, r)
  v.results = {}
  local ok, job = pcall(ctx.d.api.getJob, id)
  if r.gone then v.gone = ctx.cfg.results end
  for _, a in ipairs(ok and job and job.assignments_list or {}) do
    local res = a.result or {}
    if res.output_ref then v.stored = true end
    for i = 1, type(res.output_inline) == "table" and 40 or 0 do
      local x = res.output_inline[i]
      if x ~= nil then
        v.more = #v.results >= 12 and (v.more or 0) + 1 or v.more
        if #v.results < 12 then
          local okS, s = pcall(ctx.d.serialize.compact, x)
          if type(x) ~= "table" then s, okS = tostring(x), true end
          v.results[#v.results + 1] = (okS and s or "?"):gsub("%c", " "):sub(1, 200)
        end
      end
    end
  end
  return v
end

-- ============================================================
-- Schedules
-- ============================================================

local UNIT = { m = 60, min = 60, minute = 60, minutes = 60, h = 3600, hour = 3600, hours = 3600 }

--- "every 30 minutes", "every 2h", "at 06:00". every | nil, at | nil, why.
local function whenOf(words)
  local text = tostring(words or ""):sub(1, 60):lower()
  local n, unit = text:match("^every%s+(%d+)%s*(%a+)$")
  if n and UNIT[unit] then
    local s = tonumber(n) * UNIT[unit]
    if s < LEAST_EVERY or s > 604800 then return nil, nil, "Between every 5 minutes and every 168 hours." end
    return s
  end
  local h, m = text:match("^at%s+(%d%d?):(%d%d)")
  h, m = tonumber(h), tonumber(m)
  if h and h < 24 and m < 60 then return nil, h * 60 + m end
  return nil, nil, "Say when: every 30 minutes, every 2 hours, or at 06:00 (the game's time)."
end

local function whenText(s)
  if s.at then return ("at %02d:%02d game time"):format(s.at // 60, s.at % 60) end
  return s.every % 3600 == 0 and ("every %d h"):format(s.every // 3600) or ("every %d min"):format(s.every // 60)
end

function orders.schedule(ctx, who, name, when, given)
  given = type(given) == "table" and given or {}
  local every, at, why = whenOf(when)
  local o, p
  if not why then o, why = orders.load(ctx, name) end
  if o and ctx.roles[who.role] < RANK[o.role] then o, why = nil, ("The order %s needs the role %s."):format(name, o.role) end
  if o then p, why = values(o, given) end
  if p and #ctx.W.sched.list >= MAX_SCHEDULES then p, why = nil, "There are " .. MAX_SCHEDULES .. " schedules already." end
  if not p then
    ctx.note(who, "schedule", "refused", why)
    return nil, why
  end
  local sc = ctx.W.sched
  local s = { id = sc.next, order = name, params = p, what = paramText(name, p), every = every, at = at,
    name = who.name, who = who.key, account = who.account }
  s.last, s.lastGame = ctx.d.clock()        -- what the time to wait counts from
  sc.next = sc.next + 1
  sc.list[#sc.list + 1] = s
  local ok, err = ctx.W.saveSched()
  if not ok then
    table.remove(sc.list)
    return nil, "It could not be saved: " .. tostring(err)
  end
  ctx.note(who, "schedule", "done", ("%d: %s, %s"):format(s.id, s.what, whenText(s)))
  return { id = s.id, what = s.what, when = whenText(s) }
end

function orders.schedules(ctx)
  local out = {}
  for _, s in ipairs(ctx.W.sched.list) do
    out[#out + 1] = { id = s.id, what = s.what, when = whenText(s), by = s.name, off = s.off,
      left = s.nextUp and math.max(0, s.nextUp - ctx.d.uptime()) or nil, runs = s.runs or 0, job = s.job }
  end
  return out
end

function orders.unschedule(ctx, who, id)
  id = math.tointeger(tonumber(id))
  for i, s in ipairs(ctx.W.sched.list) do
    if s.id == id then
      if s.who ~= who.key and ctx.roles[who.role] < ctx.roles.manage then
        ctx.note(who, "unschedule", "refused", ("%d is %s's"):format(id, s.name))
        return nil, ("Schedule %d is %s's. Taking it off needs the role manage."):format(id, s.name)
      end
      table.remove(ctx.W.sched.list, i)
      ctx.W.saveSched()
      ctx.note(who, "unschedule", "done", ("%d: %s"):format(id, s.what))
      return { id = id, what = s.what }
    end
  end
  return nil, "There is no schedule of that number."
end

local function off(ctx, s, why)
  s.off = why
  ctx.note({ kind = "schedule", name = s.name, account = s.account }, "schedule", "refused",
    ("%d: %s. Not run again."):format(s.id, why))
  ctx.W.saveSched()
end

--- Somebody was taken off the roster: what they had set up ends with them. A
--- person enrolled later under the same name does not get it back.
function orders.dropFor(ctx, key, name)
  for _, s in ipairs(ctx.W.sched.list) do
    if s.who == key and not s.off then off(ctx, s, name .. " is no longer on the roster") end
  end
end

--- Run a schedule that is due, under the name of whoever set it, if they
--- could start it themselves now.
function orders.fire(ctx, id)
  local s
  for _, x in ipairs(ctx.W.sched.list) do if x.id == id then s = x end end
  if not s or s.off then return end
  local p = ctx.P.find(s.who)
  if not p then return off(ctx, s, s.name .. " is no longer on the roster") end
  local u = ctx.d.users.getUser and ctx.d.users.getUser(s.account)
  if not u or u.locked or (tonumber(u.tier) or 0) < ctx.cfg.tier then
    return off(ctx, s, "the account " .. tostring(s.account) .. " may not do that any more")
  end
  local who = { kind = "schedule", key = s.who, name = s.name, account = s.account, role = p.role, schedule = s.id }
  local before = s.job and ctx.W.jobs[s.job]
  if before and not before.ended then
    ctx.note(who, "start", "refused", ("schedule %d: job %d of it is still running"):format(id, s.job))
    return
  end
  local o, why = orders.load(ctx, s.order)
  if o and ctx.roles[p.role] < RANK[o.role] then return off(ctx, s, s.name .. "'s role no longer allows it") end
  local vals
  if o then vals, why = values(o, s.params) end
  local r
  if vals and not ctx.J.ready() then vals, why = nil, "the log cannot be written" end
  if vals then r, why = submit(ctx, who, o, vals, s.what) end
  s.last, s.lastGame = ctx.d.clock()
  s.runs = (s.runs or 0) + 1
  s.job = r and r.id or s.job
  ctx.W.saveSched()
  ctx.note(who, "start", r and "done" or "failed",
    -- The number first: what an order was given can fill the whole line, and
    -- the report goes by it.
    r and ("job %d (schedule %d): %s"):format(r.id, id, s.what) or ("schedule %d: %s (%s)"):format(id, tostring(why), s.what))
end

orders._whenOf, orders._cutBody = whenOf, cutBody
return orders
