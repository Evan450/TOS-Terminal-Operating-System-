-- SPDX-License-Identifier: GPL-3.0-or-later
-- Copyright (C) 2026 Discover! Interactive
-- ╔══════════════════════════════════════════════════════════════╗
-- ║  ai — talk to the cluster's operator agent                   ║
-- ╚══════════════════════════════════════════════════════════════╝
-- The operator's end of ai-operator-spec-draft.md, on the Master. Every
-- call goes to ai-exec's ipc endpoint, which holds the tier checks and
-- does the work: this program has no network and no cluster access of its
-- own. `ai say` waits for the agent's answer; anything it proposes is
-- decided while you wait, and a proposal that needs a person (forget,
-- submit, scram) prints a token for `ai confirm`.

local function die(msg)
  io.stderr:write("ai: " .. tostring(msg) .. "\n")
  os.exit(1)
end

local NOT_RUNNING = "ai-exec is not running. Start it with: service start ai-exec"

local function call(fn, ...)
  if type(ipc) ~= "table" then
    die(NOT_RUNNING .. " (if it is running, update TOS: this one is too old)")
  end
  local res = table.pack(ipc.call("ai-exec", fn, ...))
  if res[1] == nil then
    if res[2] == "not running" then die(NOT_RUNNING) end
    die(res[2])
  end
  if res[1] == false then die(res[2]) end
  return table.unpack(res, 2, res.n)
end

local WHO = { you = "you", ai = "agent", exec = "ai-exec" }

local function show(e)
  local who = WHO[e.who] or tostring(e.who)
  if e.who == "you" and e.user then who = e.user end
  local first = true
  for l in (tostring(e.text) .. "\n"):gmatch("(.-)\n") do
    print((first and string.format("%-8s ", who .. ":") or "         ") .. l)
    first = false
  end
end

local function sayOnce(text)
  local r, err = call("say", text)
  if not r then die(err) end
  for _, e in ipairs(r.lines or {}) do show(e) end
  return r
end

local function confirm(token, approve)
  local ok, res = call(approve and "confirm" or "deny", token)
  if not ok then die(res) end
  if not approve then print("Declined."); return end
  if res.outcome == "ok" then
    print("Done." .. (res.data and (" (" .. tostring(res.data) .. ")") or "") .. (res.text and (" " .. res.text) or ""))
  else
    print("It failed: " .. tostring(res.text or res.err))
  end
end

local function status()
  local s = call("status")
  print(string.format(" ai-exec %s   agent: %s", tostring(s.version), s.enabled and "on" or "OFF"))
  print(" uplink:   " .. (s.uplink or "(none: set uplink in /etc/ai-exec.cfg)"))
  print(" cluster:  " .. (s.cluster_up and "up" or "clusterd is not running"))
  print(string.format(" turns:    %d   changes in the last window: %d of %d",
    s.turns or 0, s.changes_in_window or 0, s.rate_max or 0))
  -- What ai-exec knows already. Asking a guard that is off would make this
  -- wait for it.
  if s.guard then
    print(string.format(" reactor:  %s (%s%s)", s.guard.text, s.guard.address:sub(1, 8),
      s.guard.heard_ago and string.format(", %ds ago", s.guard.heard_ago) or ""))
  end
  if s.pending then
    print(string.format(" waiting:  %s  (ai confirm %s, %ss left)",
      s.pending.summary, s.pending.token, tostring(s.pending.expires_in)))
  end
  if s.uplink then
    local p, perr = call("ping")
    if not p then
      print(" link:     no answer from the uplink (" .. tostring(perr) .. ")")
    elseif p.proxy_ok then
      print(" link:     uplink up, model proxy up (" .. tostring(p.backend)
        .. (p.model ~= "" and (", " .. p.model) or "") .. ")")
    else
      print(" link:     uplink up, model proxy NOT reachable: " .. tostring(p.err))
    end
  end
end

local function usage()
  print("Usage: ai [say <text> | status | log [n] | confirm <token> | deny <token>")
  print("          | templates | on | off]")
  print("  ai                 talk to the agent (empty line or 'quit' to leave)")
  print("  say <text>         one turn: what you say, its answer, what it did")
  print("  status             the agent, its uplink, the model proxy, the reactor")
  print("  log [n]            the last n lines of the conversation (20)")
  print("  confirm <token>    allow a proposal that needs a person")
  print("  deny <token>       refuse it")
  print("  templates          the job templates it may propose")
  print("  on | off           switch the agent on or off (root)")
end

local args = { ... }
local sub = args[1]

if sub == nil then
  if type(io) ~= "table" or type(io.read) ~= "function" then
    usage(); return
  end
  for _, e in ipairs(call("transcript", 0) or {}) do show(e) end
  print("(talk to the agent; 'confirm <token>', 'deny <token>', or an empty line to leave)")
  while true do
    io.write("ai> ")
    local l = io.read()
    if type(l) ~= "string" then break end
    l = l:gsub("^%s+", ""):gsub("%s+$", "")
    if l == "" or l == "quit" or l == "exit" then break end
    local verb, tok = l:match("^(%a+)%s+(%w+)$")
    if verb == "confirm" or verb == "deny" then
      confirm(tok, verb == "confirm")
    else
      sayOnce(l)
    end
  end
elseif sub == "say" then
  local text = table.concat(args, " ", 2)
  if text == "" then die("usage: ai say <text>") end
  sayOnce(text)
elseif sub == "status" then
  status()
elseif sub == "log" then
  local n = tonumber(args[2]) or 20
  local all = call("transcript", 0) or {}
  for i = math.max(1, #all - n + 1), #all do show(all[i]) end
  if #all == 0 then print("(nothing said yet)") end
elseif sub == "confirm" or sub == "deny" then
  if not args[2] then die("usage: ai " .. sub .. " <token>") end
  confirm(args[2], sub == "confirm")
elseif sub == "templates" then
  local list = call("templates") or {}
  if #list == 0 then print("No templates in /usr/share/ai-templates."); return end
  for _, t in ipairs(list) do
    local ps = {}
    for k, d in pairs(t.params or {}) do
      ps[#ps + 1] = k .. ((d.min and d.max) and string.format(" %s..%s", d.min, d.max) or "")
    end
    table.sort(ps)
    print(string.format(" %-16s %s", t.name, t.description))
    if #ps > 0 then print(string.format(" %-16s params: %s", "", table.concat(ps, ", "))) end
  end
elseif sub == "on" or sub == "off" then
  local _, level = call(sub == "on" and "enable" or "disable")
  print("The agent is " .. sub .. "." .. (level and (" " .. level) or ""))
elseif sub == "help" or sub == "--help" or sub == "-h" then
  usage()
else
  io.stderr:write("ai: unknown subcommand: " .. tostring(sub) .. "\n")
  usage()
  os.exit(1)
end
