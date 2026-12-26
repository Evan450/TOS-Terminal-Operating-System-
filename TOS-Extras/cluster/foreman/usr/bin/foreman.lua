-- SPDX-License-Identifier: GPL-3.0-or-later
-- Copyright (C) 2026 Discover! Interactive
-- ╔══════════════════════════════════════════════════════════════╗
-- ║  foreman — sign on to the cluster's Foreman, and work        ║
-- ╚══════════════════════════════════════════════════════════════╝
-- Everything goes through the service's ipc endpoint, which checks who asks
-- and writes it down. This program asks for codes and prints.

local words = require("foreman.words")
do
  local ok, term = pcall(require, "term")
  local okW, w = pcall(function() return ok and (term.getViewport()) end)
  -- A wide screen's full interface puts line numbers before what does not fit
  -- under its tiles, and would break each full line once more.
  if okW and type(w) == "number" then words.width = math.max(40, math.min(w > 60 and w - 4 or w - 1, 79)) end
end

local function die(msg)
  local out = words.wrap({}, "foreman: " .. tostring(msg), 2)
  io.stderr:write(table.concat(out, "\n") .. "\n")
  os.exit(1)
end
local function show(list) for _, l in ipairs(list) do print(l) end end

local function call(fn, ...)
  local res
  if type(ipc) == "table" then res = table.pack(ipc.call("foreman", fn, ...)) end
  if not res or (res[1] == nil and res[2] == "not running") then
    die("the Foreman is not running. Start it with: service start foreman")
  end
  if not res[1] then die(res[2]) end
  if res[2] == nil and res[3] ~= nil then die(res[3]) end
  return table.unpack(res, 2, res.n)
end

--- Ask without showing what is typed. nil: left with Ctrl+C, or there is
--- nobody to ask.
--! `status` first, which anybody may call: a code was asked for twice, and
--! only then came "the Foreman is not running". (test_foreman_people.lua)
local there
local function ask(prompt)
  there = there or call("status")
  local okT, term = pcall(require, "compat.term")
  if not okT or type(term) ~= "table" or type(term.read) ~= "function" then return nil end
  io.write(prompt .. ": ")
  local okR, line = pcall(term.read, nil, false, nil, "*")
  if not okR or type(line) ~= "string" then return nil end
  return (line:gsub("[\r\n]+$", ""))
end

local function newCode(prompt, optional)
  local a = ask(prompt)
  if not a then die("nothing was typed; nothing was changed.") end
  if a == "" then
    if optional then return nil end
    die("nothing was typed; nothing was changed.")
  end
  if ask("Again, to be sure") ~= a then die("the two were not the same; nothing was changed.") end
  return a
end

--- "key=value" and bare words from the arguments after `from`.
local function options(args, from)
  local opts, rest = {}, {}
  for i = from, #args do
    local k, v = args[i]:match("^([%a_][%w_]*)=(.*)$")
    if k then opts[k] = v else rest[#rest + 1] = args[i] end
  end
  return opts, rest
end

local USAGE = {
  "foreman                    who is signed on",
  "foreman sign-on [NAME]     begin a shift",
  "foreman sign-off           end it",
  "foreman report [12h]       what happened since your last shift",
  "foreman orders             what can be started",
  "foreman start ORDER [x=1]  start one",
  "foreman jobs [ID]          how they are doing",
  "foreman stop ID            stop one",
  "foreman schedule ORDER every 30m [x=1]",
  "foreman schedule ORDER at 06:00 [x=1]",
  "foreman schedules          what is scheduled",
  "foreman unschedule ID      take one off",
  "foreman model              what it has learned",
  "foreman train              learn from the past runs",
  "foreman ask TEXT           talk to the cluster's model",
  "foreman confirm|deny WORD  answer what it proposes",
  "foreman code               change your access code",
  "foreman log [N|NAME|2h]    what was done, by whom",
  "foreman log check          was the log altered?",
  "foreman people             who may sign on",
  "As root:",
  "foreman enroll NAME [role=watch|work|manage]",
  "    [needs=code|tape|either|both]",
  "    [card]                 theirs is in the drive",
  "    [card=off]             theirs is lost",
  "foreman remove NAME",
  "foreman orders add FILE [NAME]",
  "foreman orders remove NAME",
}

local args = { ... }
local cmd = args[1]
local run = {}

function run.signon()
  local name = args[2]
  if args[3] then
    die("the code is asked for, never typed on the command line: what is typed there stays in the "
      .. "history. If that was your code, change it with: foreman code")
  end
  -- Asked of everybody alike, so the question gives nothing away.
  local code = ask("Access code (Enter if you only use a card)")
  if not code then die("No code was typed, so nobody was signed on.") end
  local s = call("signOn", name, code)
  show(words.signedOn(s))
  show(words.report(call("report")))
end

function run.signoff() print(call("signOff").name .. " signed off.") end

function run.code()
  local old = ask("The code you have now (Enter if you only use a card)")
  if not old then die("nothing was typed; nothing was changed.") end
  local code = newCode("New access code")
  print("The code of " .. call("code", old, code).name .. " was changed.")
end

function run.people() show(words.people(call("people"))) end

function run.enroll()
  local name = args[2]
  if not name then die("usage: foreman enroll NAME [role=...] [needs=...] [card|card=off]") end
  local o, rest = options(args, 3)
  local card = false
  for _, w in ipairs(rest) do
    if w == "card" then card = true
    else
      die("'" .. (#w < 6 and w or "that word") .. "' is not an option. A code is asked for, never typed here; "
        .. "if that was one, use another.")
    end
  end
  if o.card then
    if o.card ~= "off" or card then die("card binds the card in the drive, card=off takes theirs off.") end
    card = "off"
  end
  for k in pairs(o) do if k ~= "role" and k ~= "needs" and k ~= "card" then die("there is no option " .. k) end end
  local code = newCode("Access code for " .. name .. " (Enter to leave it)", true)
  show(words.enrolled(call("enroll", { name = name, role = o.role, needs = o.needs, code = code, card = card })))
end

function run.remove()
  if not args[2] then die("usage: foreman remove NAME") end
  print(call("remove", args[2]).name .. " is off the roster.")
end

function run.log()
  local a = args[2]
  if a == "check" then
    local res = call("logCheck")
    show(words.check(res))
    if not res.ok then os.exit(1) end
    return
  end
  if a == "since" then a = args[3] end
  local q = { n = 15 }
  if a then
    local num, unit = a:match("^(%d+)([mhd])$")
    if num then q.ago, q.n = tonumber(num) * ({ m = 60, h = 3600, d = 86400 })[unit], 100
    elseif tonumber(a) then q.n = tonumber(a)
    else q.who = a end
  end
  show(words.log(call("log", q)))
end

function run.orders()
  if args[2] == "add" then
    local path = args[3]
    if not path then die("usage: foreman orders add FILE [NAME]") end
    local f, err = io.open(path, "r")
    if not f then die("cannot read " .. path .. ": " .. tostring(err)) end
    local text = f:read("*a")
    f:close()
    local name = args[4] or path:match("([^/]+)%.lua$") or path:match("([^/]+)$")
    local r = call("orderAdd", name, text)
    print(("The order %s was %s."):format(r.name, r.new and "added" or "changed"))
  elseif args[2] == "remove" then
    print("The order " .. call("orderRemove", args[3]).name .. " was removed.")
  else show(words.orders(call("orders"))) end
end

function run.start()
  if not args[2] then die("usage: foreman start ORDER [name=value ...]") end
  local given, rest = options(args, 3)
  if rest[1] then die("'" .. rest[1] .. "': values are given as name=value") end
  show(words.started(call("start", args[2], given)))
end

function run.stop()
  if not args[2] then die("usage: foreman stop ID") end
  local j = call("stop", args[2])
  print(("Job %d was stopped."):format(j.id))
end

function run.jobs()
  if args[2] then show(words.results(call("job", args[2]))) else show(words.jobs(call("jobs"))) end
end

function run.schedule()
  if not args[2] then return run.schedules() end
  local given, rest = options(args, 3)
  local s = call("schedule", args[2], table.concat(rest, " "), given)
  show(words.wrap({}, ("Schedule %d: %s, %s. It runs under your name."):format(s.id, s.what, s.when), 2))
end

function run.schedules() show(words.schedules(call("schedules"))) end

function run.unschedule()
  if not args[2] then die("usage: foreman unschedule ID") end
  local s = call("unschedule", args[2])
  print(("Schedule %d was taken off."):format(s.id))
end

function run.report()
  local num, unit = tostring(args[2] or ""):match("^(%d+)([mhd])$")
  if args[2] and not num then die("usage: foreman report [30m|12h|2d]") end
  show(words.report(call("report", { ago = num and tonumber(num) * ({ m = 60, h = 3600, d = 86400 })[unit] })))
end

function run.ask()
  local text = table.concat(args, " ", 2)
  if text == "" then die("usage: foreman ask TEXT") end
  print("Asking. A local model can take a minute or two.")
  show(words.answer(call("ask", text)))
end

function run.confirm()
  if not args[2] then die("usage: foreman confirm WORD (the one the proposal came with)") end
  show(words.confirmed(call("confirm", args[2])))
end

function run.deny()
  if not args[2] then die("usage: foreman deny WORD (the one the proposal came with)") end
  show(words.confirmed(call("deny", args[2])))
end

function run.model() show(words.model(call("model"))) end

function run.train()
  print("Learning from the finished runs. This can take a minute.")
  show(words.model(call("train", { here = args[2] == "here" })))
end

local ALIAS = { ["sign-on"] = "signon", ["sign-off"] = "signoff", login = "signon", logout = "signoff" }

if not cmd or cmd == "status" then show(words.status(call("status")))
elseif cmd == "help" or cmd == "--help" or cmd == "-h" then show(USAGE)
else
  local f = run[ALIAS[cmd] or cmd]
  if not f then
    io.stderr:write("foreman: there is no '" .. cmd .. "'\n")
    show(USAGE)
    os.exit(1)
  end
  f()
end
