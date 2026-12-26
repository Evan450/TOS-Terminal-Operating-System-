-- SPDX-License-Identifier: GPL-3.0-or-later
-- Copyright (C) 2026 Discover! Interactive
-- ╔══════════════════════════════════════════════════════════════╗
-- ║  foreman.ask — the operator's model, for whoever is signed on║
-- ╚══════════════════════════════════════════════════════════════╝
-- The model is reached through ai-exec, the agent's gate on this machine,
-- and in no other way: its fixed list of verbs, its limits and its confirm
-- step hold here as they do for `ai`. What this adds is the person. Their
-- role decides what the model may have done for them, and their name stands
-- beside it in both logs.
--
-- What the model says is shown and nothing else is done with it. No call of
-- the Foreman's can be made by it: ai-exec's verbs are all it has, and none
-- of them signs anybody on, reads the roster or writes the log.
--
-- Loaded for one call. `ctx` is the core's; `who` is the shift that asks.

local ask = {}

-- The least role for what the model may have done. Looking is for everybody,
-- and so is a shutdown, which should wait for as few people as it can. What
-- is not here needs `manage`.
local ROLE = { scram = "watch", submit = "work" }

local function gate(ctx)
  local ai = ctx.d.ai()
  if type(ai) == "table" and ai.isRunning and ai.isRunning() then
    local major, minor = tostring(ai.VERSION):match("^(%d+)%.(%d+)")
    if (tonumber(major) or 0) * 1000 + (tonumber(minor) or 0) < 1002 then
      return nil, "This ai-exec (" .. tostring(ai.VERSION) .. ") does not know who asks. Update it to 1.2.0."
    end
    return ai
  end
  if ctx.d.fs.exists("/usr/lib/ai/exec.lua") then return nil, "ai-exec is not running. As root: service start ai-exec" end
  return nil, "The model is reached through the package ai-exec, which is not installed. "
    .. "It also needs a box with ai-uplink. See: pkg info ai-exec"
end

--- The caller as ai-exec wants it. What this person may is looked up each
--- time it is asked: an answer takes a minute or two, and a shift can end in
--- that time.
local function caller(ctx, who)
  return { user = who.account, tier = who.tier, person = who.name, via = "foreman",
    may = function(verb, kind)
      local s = ctx.shiftOf(who.token)
      if not s or s.key ~= who.key then return false, "your shift has ended" end
      local need = kind == "read" and "watch" or ROLE[verb] or "manage"
      if ctx.roles[s.role] < ctx.roles[need] then
        return false, ("it needs the role %s, and %s has %s"):format(need, s.name, s.role)
      end
      return true
    end }
end

--- ai-exec's answers in plain words, for the ones a person can do something
--- about.
local SAY = {
  ai_disabled = "The model is switched off. As root: ai on",
  no_uplink = "No uplink box is set. See uplink in /etc/ai-exec.cfg.",
  busy = "It is answering somebody already. Try again in a minute.",
  no_pending = "Nothing is waiting for a yes.",
  bad_token = "That is not the word the proposal came with.",
}
local function plain(err)
  err = tostring(err)
  return SAY[err:match("^[%l_]+")] or err
end

local ANSWER = { ok = "done", failed = "failed", refused = "refused", needs_confirm = "proposed" }

--- One question. The answer comes back as ai-exec's lines.
function ask.ask(ctx, who, text)
  text = tostring(text or ""):gsub("%c", " ")
  local ai, why = gate(ctx)
  if not ai then
    ctx.note(who, "ask", "refused", why)
    return nil, why
  end
  local made, r, err = ai.endpoint(caller(ctx, who), "say", text)
  if not made or not r then
    why = plain(made and err or r)
    ctx.note(who, "ask", "refused", why)
    return nil, why
  end
  ctx.note(who, "ask", r.outcome and "done" or "failed", '"' .. text:sub(1, 120) .. '"'
    .. (not r.outcome and " " .. tostring(r.err) or ""))
  if r.verb and r.outcome ~= "none" then
    local answer = r.kind == "read" and r.outcome == "ok" and "looked" or ANSWER[r.outcome] or tostring(r.outcome)
    ctx.note({ kind = "model", name = who.name, account = who.account, seat = who.seat }, r.verb, answer,
      (r.what or r.verb) .. (r.err and ": " .. tostring(r.err) or ""))
  end
  return { lines = r.lines, outcome = r.outcome, token = r.token }
end

local function answer(ctx, who, token, yes)
  local ai, why = gate(ctx)
  if not ai then return nil, why end
  local verb = yes and "confirm" or "deny"
  local made, ok, r = ai.endpoint(caller(ctx, who), verb, tostring(token or ""))
  if not made or not ok then
    why = plain(made and r or ok):gsub("^%l+_%l+: ", "")
    ctx.note(who, verb, "refused", why)
    return nil, why
  end
  if yes then
    ctx.note(who, "confirm", "done", r.what)
    ctx.note({ kind = "model", name = who.name, account = who.account, seat = who.seat }, r.verb,
      ANSWER[r.outcome] or r.outcome, r.what .. (r.err and ": " .. tostring(r.err) or ""))
  else ctx.note(who, "deny", "done", r.what) end
  return { outcome = r.outcome, what = r.what, data = r.data, text = r.text, err = r.err }
end

--- A yes to what the model proposed to this person.
function ask.confirm(ctx, who, token) return answer(ctx, who, token, true) end
function ask.deny(ctx, who, token) return answer(ctx, who, token, false) end

return ask
