-- SPDX-License-Identifier: GPL-3.0-or-later
-- Copyright (C) 2026 Discover! Interactive
-- ╔══════════════════════════════════════════════════════════════╗
-- ║  rbmk.guard — may this level be set, and when does it end    ║
-- ║                                                              ║
-- ║  Pure: tables in, tables out, no I/O (test_rbmk_guard.lua).  ║
-- ║  The reactor-guard service asks it about every request the   ║
-- ║  operator agent makes, and the controller's poll asks it     ║
-- ║  whether the last one has run out.                           ║
-- ║                                                              ║
-- ║  A LEVEL IS WITHDRAWAL, the mod's own scale: 0 is fully in   ║
-- ║  (what AZ-5 sets), 1 is fully out. So "safe" is LOW, and     ║
-- ║  nothing this module decides without being asked ever        ║
-- ║  raises a level.                                             ║
-- ╚══════════════════════════════════════════════════════════════╝

local G = {}

G.VERSION = "1.0.0"

G.EPS = 0.0005     -- two levels closer than this are the same level
G.TOL = 0.005      -- how far below the setpoint a rod must be to be "moved by hand"

-- ============================================================
-- The config
-- ============================================================

--! What replaces a number that is missing or cannot be used, and the range
--! that can. Not the shipped values: an operator who wrote level_max =
--! "0.4" meant something under 0.8, so a value nobody can read is replaced
--! by one at least as strict as any they are likely to have meant, and the
--! note says so.
local NUMBERS = {
  { "level_min",      0,    0,    1 },
  { "level_max",      0.10, 0,    1 },
  { "safe_level",     0,    0,    1 },
  { "level_rate",     0.01, 0.001, 1 },
  { "raise_interval", 60,   1,    3600 },
  { "setpoint_ttl",   10,   5,    300 },
  { "hold_max",       300,  60,   86400 },
}
local OTHER = { master = true, rods = true, ai_enabled = true, announce = true }
local ADDR = "^%x%x%x%x%x%x%x%x%-%x%x%x%x%-%x%x%x%x%-%x%x%x%x%-%x%x%x%x%x%x%x%x%x%x%x%x$"

local function finite(v)
  return type(v) == "number" and v == v and v > -math.huge and v < math.huge
end

--- The config as it will be used, and a list of what was wrong with it.
--- `raw` is the table /etc/reactor-guard.cfg returned, or anything at all.
function G.mergeConfig(raw)
  local cfg, notes = {}, {}
  local function note(fmt, ...) notes[#notes + 1] = string.format(fmt, ...) end
  local loaded = type(raw) == "table"
  if not loaded then note("the config did not load: nothing is allowed") end
  raw = loaded and raw or {}
  local known = {}
  for _, f in ipairs(NUMBERS) do
    local key, strict, lo, hi = f[1], f[2], f[3], f[4]
    known[key] = true
    local v = raw[key]
    if finite(v) and v >= lo and v <= hi then cfg[key] = v
    else
      cfg[key] = strict
      if loaded then
        note("%s %s; using %s", key, v == nil and "is missing"
          or ("= " .. tostring(v) .. " is not a number from " .. lo .. " to " .. hi), tostring(strict))
      end
    end
  end
  if cfg.level_min > cfg.level_max then
    note("level_min %s is above level_max %s; using 0", tostring(cfg.level_min), tostring(cfg.level_max))
    cfg.level_min = 0
  end
  if cfg.safe_level > cfg.level_max then
    note("safe_level %s is above level_max %s, which is not safe (0 is fully in); using 0",
      tostring(cfg.safe_level), tostring(cfg.level_max))
    cfg.safe_level = 0
  end
  cfg.ai_enabled = raw.ai_enabled == true
  if loaded and raw.ai_enabled ~= true and raw.ai_enabled ~= false then
    note("ai_enabled is not true or false; using false")
  end
  cfg.announce = raw.announce == true
  if raw.master ~= nil then
    if type(raw.master) == "string" and raw.master:match(ADDR) then cfg.master = raw.master:lower()
    else note("master must be the Master's FULL modem address; ignoring %s", tostring(raw.master)) end
  end
  if raw.rods ~= nil then
    if raw.rods == "all" then cfg.rods = "all"
    elseif finite(raw.rods) and raw.rods >= 0 and raw.rods <= 4 and raw.rods == math.floor(raw.rods) then
      cfg.rods = math.floor(raw.rods)
    else note("rods must be a colour group 0 to 4 or \"all\"; ignoring %s", tostring(raw.rods)) end
  end
  for k in pairs(raw) do
    if not known[k] and not OTHER[k] then note("there is no setting called %s", tostring(k)) end
  end
  return cfg, notes
end

-- ============================================================
-- A request
-- ============================================================
-- `view` is what the controller says about the reactor right now:
--   running   the controller is supervising
--   fresh     its last good reading is inside staleAfter
--   level     its last verdict: "ok" | "warn" | "scram"
--   scram     a SCRAM is wanted or done
--   scrammed  it was done: something accepted it
--   unread    how many channels the last scan could not read
--   can_set   the console has the method this rod group needs
--   rods      { n, mean, lo, hi }: the group's MEASURED withdrawal
--   aim       where the group was last sent, while it is still travelling

--- What the guard remembers. `boot` makes this run's setpoint ids
--- different from the last run's. `off`: why the agent is switched off when
--- it is not the config that says so, and `scram`: "wanted" or "done"; those
--- two and `sp` are what G.record() keeps.
function G.newState(cfg, boot)
  return { enabled = cfg.ai_enabled, boot = tostring(boot), seq = 0,
           sp = nil, raised_at = nil, last = nil, off = nil, scram = nil }
end

--- The id the next setpoint will have.
function G.nextId(st) return st.boot .. "-" .. (st.seq + 1) end

-- ============================================================
-- What outlives the power
-- ============================================================

local function finite01(v) return finite(v) and v >= 0 and v <= 1 end

--- One line for the disk, or nil when there is nothing to remember. `sp`
--- stands in for st.sp: a raise is noted before it is made.
function G.record(st, sp)
  sp = sp or st.sp
  local t = {}
  if sp then t[1] = string.format("level=%.4f rods=%s id=%s", sp.level, tostring(sp.rods), tostring(sp.id)) end
  if st.off then t[#t + 1] = "off=" .. st.off end
  if st.scram then t[#t + 1] = "scram=" .. st.scram end
  if #t == 0 then return nil end
  t[#t + 1] = "end"
  return table.concat(t, " ")
end

--! A file that cannot be understood still says that something stood. What,
--! nobody knows, so it is read as the worst it can have been: a level of 1.
--- Read one back: { sp, off, scram, damaged }. A setpoint in it is ending:
--- nobody has renewed it while the machine was down.
function G.readRecord(text)
  local r, n = {}, 0
  local body = type(text) == "string" and text:match("^([%w%._=%- ]+) end$") or ""
  for k, v in body:gmatch("(%w+)=([%w%._%-]+)") do r[k], n = v, n + 1 end
  local ok = n > 0
  local out = { off = r.off, scram = (r.scram == "wanted" or r.scram == "done") and r.scram or nil }
  ok = ok and (r.scram == nil or out.scram ~= nil)
  if ok and (r.level or r.rods or r.id) then
    local level, rods = tonumber(r.level), r.rods == "all" and "all" or tonumber(r.rods)
    ok = finite01(level) and r.id ~= nil and (rods == "all" or finite(rods) and rods >= 0 and rods <= 4 and rods % 1 == 0)
    if ok then out.sp = { id = r.id, level = level, rods = rods } end
  end
  if not ok then out = { damaged = true, off = "damaged", sp = { id = "damaged", level = 1 } } end
  if out.sp then
    out.sp.at, out.sp.hold, out.sp.expires, out.sp.ending = 0, 0, 0, "restart"
  end
  return out
end

local function down(v) return math.floor(v * 1000 + 1e-6) / 1000 end

--- Decide one request. Changes nothing: the caller moves the rods and then
--- calls accept(). Returns { requested, applied, raise, clamped_by } or
--- { requested, refused_by, detail, applied = the setpoint still in force }.
function G.decide(cfg, st, view, level, now)
  local d = { requested = finite(level) and level or nil, applied = st.sp and st.sp.level or nil }
  local function refuse(why, detail) d.refused_by, d.detail = why, detail; return d end

  if not finite(level) or level < 0 or level > 1 then
    return refuse("bad_level", "a level is a number from 0 (rods fully in) to 1 (fully out)")
  end
  if view.scram then
    return refuse("scrammed", "the reactor was scrammed; the operator there restarts the controller")
  end
  if not st.enabled then
    return refuse("ai_disabled", st.off == "scram" and "the reactor was scrammed before its machine restarted"
      or st.off == "damaged" and "its record of the rods was damaged: somebody has to look at them"
      or "switched off at the reactor")
  end
  if st.sp and st.sp.ending then
    return refuse("reverting", "the console refused to put the rods back in; trying again")
  end
  if cfg.rods == nil then
    return refuse("no_setlevel", "no rod group is chosen: rods in /etc/reactor-guard.cfg")
  end
  if not view.running then return refuse("no_reading", "the controller is not running") end
  if not view.can_set then return refuse("no_setlevel", "the console cannot set this rod group's level") end
  if not view.fresh then return refuse("no_reading", "the controller has no fresh reading") end
  local rods = view.rods
  if not rods then return refuse("no_reading", "no manual control rod of that group was found") end

  --! Rods take seconds to travel. One still on its way in counts as where
  --! it is GOING, or a request could turn a revert round half way and call
  --! it "no raise".
  local from = view.aim and math.min(view.aim, rods.mean) or rods.mean
  local low = view.aim and math.min(view.aim, rods.lo) or rods.lo

  local t = level
  if t > cfg.level_max then t, d.clamped_by = cfg.level_max, "level_max" end
  --! The floor stops an insertion; it is not a reason to pull rods out.
  local floor = math.min(cfg.level_min, from)
  if t < floor then t, d.clamped_by = floor, "level_min" end

  if t > low + G.EPS then
    if view.level ~= "ok" then
      return refuse("not_ok", "rods are only withdrawn while the controller reports OK")
    end
    local wait = st.raised_at and (st.raised_at + cfg.raise_interval - now) or 0
    if wait > 0 then
      d.retry_in = wait
      return refuse("rate_limit", string.format("one raise every %gs", cfg.raise_interval))
    end
    if t > from + cfg.level_rate then
      t, d.clamped_by = down(from + cfg.level_rate), "rate_limit"
    end
    d.raise = true
  elseif view.level ~= "ok" and view.level ~= "warn" then
    return refuse("not_ok", "the controller has not judged the reactor safe to touch")
  end
  d.applied = t
  return d
end

--- The rods were sent to d.applied: it is the setpoint now, until its ttl.
function G.accept(cfg, st, view, d, now, by)
  st.seq = st.seq + 1
  local lo = view.rods and view.rods.lo
  st.sp = { id = st.boot .. "-" .. st.seq, level = d.applied, rods = cfg.rods, by = by, at = now,
            hold = now + cfg.hold_max, expires = math.min(now + cfg.setpoint_ttl, now + cfg.hold_max),
            peak = lo and math.min(lo, view.aim or lo) or nil, n = view.rods and view.rods.n or nil }
  if d.raise then st.raised_at = now end
  return st.sp
end

--- Keep the setpoint `id` for another ttl. It can change nothing else, and
--- hold_max after the request it ends whatever is renewed.
--- Returns true, seconds left | false, "no_such_setpoint", why it ended.
function G.renew(cfg, st, id, now)
  local sp = st.sp
  if type(id) == "string" and sp and sp.id == id and st.enabled and not sp.ending
     and now < sp.expires and now < sp.hold then
    sp.expires = math.min(now + cfg.setpoint_ttl, sp.hold)
    return true, sp.expires - now
  end
  return false, "no_such_setpoint", sp and sp.id == id and sp.ending
    or st.last and st.last.id == id and st.last.why or nil
end

-- ============================================================
-- The deadman
-- ============================================================

--- What has to happen to the setpoint now, or nil. Asked on every poll of
--- the controller. Returns { act, why, level }:
---   "revert"  send the rods to `level`, then call ended() or failed()
---   "drop"    a SCRAM took over: forget the setpoint, touch no rod
---   "yield"   a person put the rods in: forget it, touch no rod, and take
---             nothing more until they say so
function G.due(cfg, st, view, now)
  local sp = st.sp
  if not sp then return nil end
  --! AZ-5 sends the rods to 0. A revert after it would be sent to
  --! safe_level, which is further out. But only one that was done: while it
  --! is still being tried the rods are where the agent put them, and to
  --! forget that is to leave them there if the machine restarts now.
  if view.scram then return view.scrammed and { act = "drop", why = "scram" } or nil end
  local rods = view.rods
  --! Rods that were not all read say nothing about the lowest one: with the
  --! laggard's channel missing for one scan, `peak` jumped to the others,
  --! and the laggard's return looked like a hand on the lever.
  if rods and (view.unread or 0) == 0 then
    if sp.n ~= rods.n then sp.n, sp.peak = rods.n, nil end
    --! The console tells where a rod is, never where it was told to go, so
    --! this is how AZ-5 pressed at the block itself is noticed: rods under
    --! the setpoint are either still coming up to it, or were sent in by a
    --! person. `peak` is how far up they have been seen.
    if rods.lo < math.min(sp.level, sp.peak or rods.lo) - G.TOL then
      return { act = "yield", why = "by_hand" }
    end
    sp.peak = math.max(sp.peak or rods.lo, rods.lo)
  end
  local why = sp.ending or (not st.enabled and "off")
    or (now >= sp.hold and "hold_max") or (now >= sp.expires and "silent") or nil
  if not why then return nil end
  return { act = "revert", why = why,
           level = math.min(sp.level, cfg.safe_level, rods and rods.lo or 1) }
end

--- The setpoint is over. `level` is where the rods were sent, nil when they
--- were left alone.
function G.ended(st, why, level, now)
  local sp = st.sp
  st.last = { id = sp and sp.id, why = why, from = sp and sp.level, level = level, at = now }
  st.sp = nil
end

--- The console would not take the revert: it stays wanted.
function G.failed(st, why)
  if st.sp then st.sp.ending = st.sp.ending or why end
end

return G
