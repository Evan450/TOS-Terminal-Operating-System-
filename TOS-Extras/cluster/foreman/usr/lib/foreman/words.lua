-- SPDX-License-Identifier: GPL-3.0-or-later
-- Copyright (C) 2026 Discover! Interactive
-- ╔══════════════════════════════════════════════════════════════╗
-- ║  foreman.words — what the Foreman's data says, in lines      ║
-- ╚══════════════════════════════════════════════════════════════╝
-- The service answers with data; this makes text of it, for the command and
-- for any view that comes later. Every function returns a list of lines cut
-- to `words.width` columns.

local words = { width = 50 }

local function lines() return setmetatable({}, { __index = table }) end

--- Add `text` to `out`, broken at spaces; what follows the first line is
--- indented by `hang`.
function words.wrap(out, text, hang)
  local width, pad = words.width, (" "):rep(hang or 0)
  text = tostring(text)
  while #text > width do
    local cut
    for i = width + 1, math.max(#pad + 8, 2), -1 do
      if text:sub(i, i) == " " then cut = i; break end
    end
    cut = cut or width + 1
    out[#out + 1] = text:sub(1, cut - 1)
    text = pad .. text:sub(cut):gsub("^ +", "")
  end
  out[#out + 1] = text
  return out
end
local wrap = words.wrap

function words.many(n, one, more) return n .. " " .. (n == 1 and one or more or one .. "s") end

--- A length of time.
function words.dur(s)
  s = tonumber(s) or 0
  if s < 9.95 then return ("%.1f s"):format(s) end
  if s < 90 then return ("%.0f s"):format(s) end
  if s < 5400 then return ("%.0f min"):format(s / 60) end
  if s < 172800 then
    local h, m = s // 3600, (s % 3600) // 60
    return m > 0 and ("%.0f h %.0f min"):format(h, m) or ("%.0f h"):format(h)
  end
  return ("%.0f days"):format(s / 86400)
end

--- When: the real time if it is known, or the game's.
function words.when(e, tz)
  if e.real then return os.date("%m-%d %H:%M", e.real + (tonumber(tz) or 0) * 3600) end
  return "game " .. os.date("%H:%M", e.game or 0)
end

local SHOWN = { code = "by code", card = "by card", ["code+card"] = "by code and card" }

-- ============================================================
-- Status and people
-- ============================================================

function words.shift(s)
  return ("%s (%s) %s, %s, for %s"):format(s.name, s.role, SHOWN[s.shown] or s.shown, s.seat, words.dur(s.since))
end

function words.status(st)
  local out = lines()
  out:insert("Foreman " .. st.version .. (st.cluster_up and "" or ": clusterd is not running"))
  if st.shift then
    wrap(out, "Signed on: " .. words.shift(st.shift), 2)
    wrap(out, "Ends after " .. words.dur(st.shift.idle_left) .. " without use, or: foreman sign-off", 2)
  else
    out:insert("Nobody is signed on at this seat.")
    if st.people == 0 then
      wrap(out, "Nobody is on the roster yet. As root: foreman enroll NAME", 2)
    else
      wrap(out, "To begin a shift: foreman sign-on (asks for: " .. st.needs .. ")", 2)
    end
  end
  for _, s in ipairs(st.shifts or {}) do
    if not s.here then wrap(out, "Also on: " .. words.shift(s), 2) end
  end
  return out
end

function words.signedOn(s)
  local out = lines()
  wrap(out, ("%s, signed on %s. Role: %s."):format(s.name, SHOWN[s.shown] or s.shown, s.role), 2)
  return out
end

function words.people(list)
  local out = lines()
  if #list == 0 then return wrap(out, "Nobody is on the roster. As root: foreman enroll NAME", 2) end
  for _, p in ipairs(list) do
    local has = p.code and p.card and "code, card" or p.code and "code" or p.card and "card" or "nothing"
    wrap(out, ("%-12s %-6s has %s; asked for %s%s"):format(p.name, p.role, has, p.needs,
      p.out and "; cannot sign on" or ""), 13)
  end
  return out
end

function words.enrolled(p)
  local out = lines()
  wrap(out, ("%s is on the roster%s: role %s, signs on by %s."):format(p.name, p.new and "" or " (changed)", p.role, p.needs), 2)
  if p.label then wrap(out, "The card '" .. p.label .. "' is theirs.", 2) end
  if p.off then wrap(out, p.name .. " has no card now. The one they had lets nobody in.", 2) end
  if p.out then
    wrap(out, "They cannot sign on until they have another. With it in the drive: foreman enroll " .. p.name .. " card", 2)
  end
  return out
end

-- ============================================================
-- The log
-- ============================================================

local function whoText(e)
  if e.kind == "person" or e.kind == "schedule" or e.kind == "model" then
    local name = e.who ~= "-" and e.who or "someone"
    if e.kind == "model" then name = "model, for " .. name end
    if e.kind == "schedule" then name = "schedule of " .. name end
    if e.account ~= "-" and e.account ~= e.who then name = name .. " as " .. e.account end
    return name
  end
  if e.kind == "account" then return "account " .. e.account end
  return "Foreman"
end

function words.entry(e, tz)
  local out = lines()
  local head = ("%d %s %s: %s %s"):format(e.seq, words.when(e, tz), whoText(e), e.verb, e.answer)
  local tail = {}
  if e.what ~= "-" then tail[1] = e.what end
  if SHOWN[e.shown] then tail[#tail + 1] = SHOWN[e.shown] .. (e.seat ~= "-" and ", " .. e.seat or "")
  elseif e.seat ~= "-" then tail[#tail + 1] = e.seat end
  local all = head .. (#tail > 0 and ". " .. table.concat(tail, "; ") or "")
  if #all <= words.width then out:insert(all); return out end
  wrap(out, head, 4)
  if #tail > 0 then wrap(out, "    " .. table.concat(tail, "; "), 4) end
  return out
end

function words.log(r)
  local out = lines()
  if #r.list == 0 then out:insert(r.own and "Nothing of yours there." or "Nothing there."); return out end
  for _, e in ipairs(r.list) do for _, l in ipairs(words.entry(e, r.tz)) do out:insert(l) end end
  if r.own then out:insert("(Your own lines. The role manage sees all.)") end
  return out
end

function words.check(res)
  local out = lines()
  if res.ok then
    return wrap(out, ("The log is whole: %s, %d to %d."):format(words.many(res.entries, "entry", "entries"),
      res.first, res.last), 2)
  end
  wrap(out, "The log was altered, or damaged:", 2)
  for _, p in ipairs(res.problems) do wrap(out, "- " .. p, 2) end
  if (res.more or 0) > 0 then out:insert("- and " .. res.more .. " more") end
  wrap(out, res.entries .. " entries were read. What is listed above is where it stops agreeing with itself.", 2)
  return out
end

-- ============================================================
-- Work orders, jobs, schedules
-- ============================================================

local function paramWords(k, p)
  local t
  if p.type == "choice" then t = table.concat(p.choices, "/")
  elseif p.type == "bool" then t = "yes/no"
  elseif p.type == "text" then t = "text"
  else t = ("%s to %s"):format(p.min, p.max) end
  local def = p.default
  if def == true then def = "yes" elseif def == false then def = "no" end
  return k .. "=" .. t .. (def ~= nil and " (" .. tostring(def) .. ")" or "")
end

function words.orders(list)
  local out = lines()
  if #list == 0 then return wrap(out, "There are no work orders. As root: foreman orders add FILE", 2) end
  for _, o in ipairs(list) do
    if o.bad then wrap(out, o.name .. ": " .. o.bad, 4)
    else
      wrap(out, o.name .. (o.role ~= "work" and " (role " .. o.role .. ")" or "") .. ": " .. o.description, 4)
      local ps = {}
      for k, p in pairs(o.params or {}) do ps[#ps + 1] = paramWords(k, p) end
      table.sort(ps)
      if #ps > 0 then wrap(out, "    " .. table.concat(ps, ", "), 4) end
    end
  end
  return out
end

--- "about 40 s (30 s to 55 s)", or nil when nothing is known yet.
function words.expected(j)
  if not j.est then return nil end
  return "about " .. words.dur(j.est) .. (j.lo and j.hi and (" (%s to %s)"):format(words.dur(j.lo), words.dur(j.hi)) or "")
end

--- "the median of 7 runs", "learned; tested on 40 runs".
local function basis(j)
  if j.from == "model" then return "learned, tested on " .. words.many(j.sure or 0, "run") end
  return "the median of " .. words.many(j.sure or 0, "run")
end

function words.started(j)
  local out = lines()
  local where = j.where and (tostring(j.where):find(",") and "on managers " or "on manager ") .. j.where
  local text = ("Job %d: %s. "):format(j.id, j.what)
  if j.state ~= "running" then return words.job(j, out) end
  if where then text = text .. where:sub(1, 1):upper() .. where:sub(2) .. "." else text = text .. "Waiting for a Manager." end
  wrap(out, text, 2)
  local e = words.expected(j)
  if e then wrap(out, "It should take " .. e .. ": " .. basis(j) .. ".", 2) end
  if (j.fail or 0) >= 0.2 then
    wrap(out, ("Careful: such a run fails about %.0f times in 100."):format(j.fail * 100), 2)
  end
  return out
end

function words.job(j, out)
  out = out or lines()
  local text = ("%d %s: "):format(j.id, j.what)
  if j.state == "running" then
    text = text .. "running for " .. words.dur(j.age) .. (j.where and ", manager " .. j.where or ", waiting for a Manager")
    local e = words.expected(j)
    if j.slow then text = text .. ". Slow: " .. (e or "less") .. " was expected, and none of " .. (j.sure or 0) .. " runs took so long"
    elseif e then text = text .. ", " .. e end
  else
    text = text .. j.state .. (j.took and " after " .. words.dur(j.took) or "") .. (j.where and ", manager " .. j.where or "")
    if j.note then text = text .. ". " .. j.note end
  end
  return wrap(out, text .. ". (" .. j.by .. ")", 4)
end

function words.jobs(list)
  local out = lines()
  if #list == 0 then out:insert("The Foreman has started no jobs yet."); return out end
  for _, j in ipairs(list) do words.job(j, out) end
  return out
end

function words.results(j)
  local out = words.job(j)
  for i, r in ipairs(j.results or {}) do wrap(out, ("  %d: %s"):format(i, r), 5) end
  if j.more then out:insert("  and " .. j.more .. " more: cluster result " .. j.id) end
  if j.gone then wrap(out, ("  Its results are not kept: only the last %s have theirs."):format(words.many(j.gone, "job")), 2) end
  if j.stored then out:insert("  The results are on a Storage Node:"); out:insert("  cluster result " .. j.id) end
  return out
end

function words.schedules(list)
  local out = lines()
  if #list == 0 then return wrap(out, "Nothing is scheduled. foreman schedule ORDER every 30m", 2) end
  for _, s in ipairs(list) do
    local text = ("%d %s, %s, for %s"):format(s.id, s.what, s.when, s.by)
    if s.off then text = text .. ". Off: " .. s.off
    elseif s.left then text = text .. ". Next in " .. words.dur(s.left) end
    wrap(out, text .. ".", 4)
  end
  return out
end

-- ============================================================
-- The model
-- ============================================================

local SPEAKS = { ai = "Model", exec = "ai-exec" }

--- A turn with the model: what it said, and what became of its proposal.
function words.answer(r)
  local out = lines()
  for _, l in ipairs(r.lines or {}) do
    if l.who ~= "you" then
      local first = (SPEAKS[l.who] or "ai-exec") .. ": "
      for part in (tostring(l.text) .. "\n"):gmatch("(.-)\n") do
        if part ~= "" then wrap(out, first .. part, 2); first = "  " end
      end
    end
  end
  if #out == 0 then out:insert("The model said nothing.") end
  return out
end

function words.confirmed(r)
  local out = lines()
  if r.outcome == "declined" then return wrap(out, "Refused: " .. tostring(r.what) .. ".", 2) end
  if r.outcome == "ok" then
    return wrap(out, "Done: " .. tostring(r.what) .. "." .. (r.data and " (" .. tostring(r.data) .. ")" or "")
      .. (r.text and " " .. r.text or ""), 2)
  end
  return wrap(out, "It failed: " .. tostring(r.text or r.err), 2)
end

-- ============================================================
-- The shift report
-- ============================================================

--- "3 done, 1 failed", leaving out what is none.
local function counts(t, names)
  local out = {}
  for _, k in ipairs(names) do if (t[k] or 0) > 0 then out[#out + 1] = t[k] .. " " .. k end end
  return table.concat(out, ", ")
end

local function cameAndWent(out, t)
  local names = {}
  for what in pairs(t) do names[#names + 1] = what end
  table.sort(names)
  for _, what in ipairs(names) do
    local x = t[what]
    local text
    if x.last == "new" and x.gone == 0 then text = "is new"
    elseif x.last == "removed" then text = "was taken off the cluster"
    elseif x.gone == 0 then text = x.last == "restarted" and "started again" or "came back"
    else
      text = "went away" .. (x.gone > 1 and " " .. x.gone .. " times" or "")
        .. (x.last == "gone" and " and is still gone" or " and is back")
    end
    wrap(out, what:sub(1, 1):upper() .. what:sub(2) .. " " .. text .. ".", 2)
  end
end

local function list(out, title, t)
  for _, x in ipairs(t) do wrap(out, "  " .. title .. x, 4) end
  if t.more then out:insert("  and " .. t.more .. " more: foreman log 50") end
end

function words.report(r)
  local out = lines()
  if r.ago then out:insert("The last " .. words.dur(r.ago) .. ":")
  elseif r.firstShift then out:insert("Your first shift. Since the log began:")
  else
    wrap(out, "Since your last shift" .. (r.last and (", %s (%s ago)"):format(words.when({ real = r.last }, r.tz),
      words.dur((r.at or r.last) - r.last)) or "") .. ":", 2)
  end
  local before = #out
  local j = counts(r.jobs, { "done", "failed", "stopped", "lost" })
  if j ~= "" then wrap(out, "Jobs: " .. j .. (r.jobs.slow > 0 and "; " .. r.jobs.slow .. " ran far too long" or "") .. ".", 2) end
  list(out, "failed: ", r.bad)
  local ids = {}
  for id in pairs(r.unstarted) do ids[#ids + 1] = id end
  table.sort(ids)
  for _, id in ipairs(ids) do
    wrap(out, ("Schedule %s could not start its order %s."):format(id, words.many(r.unstarted[id].n, "time")), 2)
  end
  local o = counts(r.others, { "done", "failed", "cancelled" })
  if o ~= "" then wrap(out, "Jobs not started here: " .. o .. ".", 2) end
  cameAndWent(out, r.managers)
  cameAndWent(out, r.storage)
  if r.cluster > 0 then wrap(out, "clusterd stopped" .. (r.cluster > 1 and " " .. r.cluster .. " times" or "") .. ".", 2) end
  if r.starts > 0 then wrap(out, "The Foreman started" .. (r.starts > 1 and " " .. r.starts .. " times" or "") .. ".", 2) end
  if r.refused.n > 0 then
    local seats = {}
    for s in pairs(r.refused.seats) do seats[#seats + 1] = s end
    table.sort(seats)
    wrap(out, words.many(r.refused.n, "refused sign-on") .. (#seats > 0 and ", at " .. table.concat(seats, ", ") or "") .. ".", 2)
  end
  list(out, "roster, ", r.people)
  list(out, "log: ", r.log)
  local m = r.model
  local did = counts(m, { "done", "refused", "failed" })
  if m.asked > 0 or did ~= "" then
    wrap(out, "The model was asked " .. words.many(m.asked, "time") .. (did ~= "" and ": " .. did or "") .. ".", 2)
    list(out, "", m.lines)
  end
  if #out == before then out:insert("Nothing happened.") end

  local now = r.now
  if #now.running > 0 then
    out:insert("Running now:")
    for _, x in ipairs(now.running) do words.job(x, out) end
  end
  local wrong = lines()
  if not now.up then wrong:insert("  clusterd is not running.")
  elseif now.active == 0 then wrong:insert("  No Manager is up.") end
  for _, x in ipairs(now.away) do wrap(wrong, ("  Manager %s is %s."):format(x.id, x.state), 4) end
  for _, x in ipairs(now.nodesGone) do wrong:insert("  Storage Node " .. x .. " does not answer.") end
  for _, x in ipairs(now.running) do if x.slow then wrap(wrong, ("  Job %d runs far too long."):format(x.id), 4) end end
  for _, x in ipairs(now.schedulesOff) do wrap(wrong, ("  Schedule %d has stopped."):format(x.id), 4) end
  if #wrong > 0 then
    out:insert("Wrong now:")
    for _, l in ipairs(wrong) do out:insert(l) end
  else out:insert("Nothing looks wrong now.") end

  if #r.suggest > 0 then out:insert("Suggestions:") end
  for i, s in ipairs(r.suggest) do
    local why = s.why
    if type(why) == "table" then
      why = ("%s has run %s; about %s was expected, and none of %d past runs took so long."):format(why.what,
        words.dur(why.age), words.dur(why.est), why.sure or 0)
    end
    wrap(out, ("%d. %s. %s"):format(i, s.what, why), 3)
  end
  return out
end

-- ============================================================
-- What it has learned
-- ============================================================

--- An error in ln(seconds) as "off by 14 %".
local function pct(e) return ("%.0f %%"):format((math.exp(e) - 1) * 100) end

function words.model(m)
  local out = lines()
  if not m.dur then
    if m.runs < m.least then
      return wrap(out, ("%s known, and learning takes %d. Until then the median of an order's own runs answers."):format(
        words.many(m.runs, "finished run") .. (m.runs == 1 and " is" or " are"), m.least), 2)
    end
    return wrap(out, words.many(m.runs, "finished run") .. " to learn from, and nothing learned yet: foreman train", 2)
  end
  wrap(out, ("Learned %s from %d runs; %d others were kept back to test it."):format(
    words.when({ real = m.at, game = m.game }, m.tz), m.learned, m.kept), 2)
  local t = m.dur
  if t.used ~= "rule" then
    wrap(out, ("How long: what was learned is used%s. On %d runs it never saw it was off by %s; the median of an order's past runs by %s."):format(
      t.used == "old" and " (the earlier one, still the better)" or "", t.n, pct(t.off), pct(t.rule)), 2)
  else
    wrap(out, "How long: the median of an order's past runs is used. " .. (t.new
      and ("On %d runs kept back it was off by %s; what was learned was off by %s, which is not clearly better."):format(t.n, pct(t.rule), pct(t.new))
      or "There was too little to learn from."), 2)
  end
  local f = m.fail
  if f.used ~= "rule" then
    wrap(out, ("Failing: what was learned is used. It judged %d runs (%d failed) better than each order's plain rate."):format(f.n, f.bad), 2)
  else
    wrap(out, "Failing: each order's plain rate is used. " .. (f.new and "What was learned was not clearly better."
      or "Too few runs failed to learn why."), 2)
  end
  for _, x in ipairs(m.managers or {}) do
    if #m.managers > 1 then
      out:insert(x.times < 1.005 and ("  manager %d: the quickest"):format(x.id)
        or ("  manager %d: %.1f times as long"):format(x.id, x.times))
    end
  end
  local w = m.where or {}
  wrap(out, ("%s of %s, %s, in %s."):format(words.many(w.steps or 0, "step"), words.many(w.shards or 0, "part"),
    #(w.managers or {}) > 0 and "on manager " .. table.concat(w.managers, ", ") or "all on the Master" .. (w.why and " (" .. w.why .. ")" or ""),
    words.dur(m.took)), 2)
  if (w.redone or 0) > 0 and #w.managers > 0 then wrap(out, words.many(w.redone, "part") .. " did not come back and were done here.", 2) end
  if m.fresh > 0 then out:insert(words.many(m.fresh, "run") .. " since then.") end
  return out
end

return words
