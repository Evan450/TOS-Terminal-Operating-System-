-- SPDX-License-Identifier: GPL-3.0-or-later
-- Copyright (C) 2026 Discover! Interactive
-- ╔══════════════════════════════════════════════════════════════╗
-- ║  foreman.people — who may sign on, and with what             ║
-- ╚══════════════════════════════════════════════════════════════╝
-- The roster: a name, a role, an access code (salted and stretched, the way
-- TOS keeps passwords) and the card bound to it. try() answers one attempt.
-- Its refusal is the same whatever was wrong, a name nobody has included,
-- and after two wrong tries the next one has to wait, for the name and for
-- the seat, longer each time.

local people = {}

people.ROLES = { watch = 1, work = 2, manage = 3 }
people.NEEDS = { either = true, code = true, tape = true, both = true }

local MAX_PEOPLE = 40
local MIN_CODE, MAX_CODE = 6, 64
local FREE_TRIES = 2
local FIRST_WAIT, LONGEST_WAIT = 5, 300
local MAX_STRANGERS = 32       -- names nobody has, whose tries are counted

--- What must be shown, from the machine's setting and the person's. A
--- person's own can only add to the machine's: "tape" here and "code" there
--- is both.
function people.needs(machine, person)
  local code = machine == "code" or machine == "both" or person == "code" or person == "both"
  local tape = machine == "tape" or machine == "both" or person == "tape" or person == "both"
  return { code = code, tape = tape, either = not code and not tape }
end
function people.needsText(n)
  if n.either then return "code or card" end
  return n.code and n.tape and "code and card" or n.code and "code" or "card"
end

--- @param d { fs, serialize, crypto, uptime, path, needs = fn }
function people.new(d)
  local P = {}
  local roster = {}            -- [name in lower case] = record
  local tries = {}             -- ["name:x"|"seat:x"] = { n, untilUp, asked }
  local dummySalt, dummyHash

  local function save()
    return d.fs.writeFileAtomic(d.path, d.serialize.encode({ v = 1, people = roster }))
  end
  P.save = save

  function P.load()
    roster = {}
    local raw = d.fs.readFile(d.path)
    if not raw then return not d.fs.exists(d.path), "cannot read " .. d.path end
    local t = d.serialize.decode(raw, { maxBytes = 65536 })
    if type(t) ~= "table" or type(t.people) ~= "table" then
      return false, d.path .. " is damaged; nobody can sign on until it is put back"
    end
    for key, p in pairs(t.people) do
      if type(key) == "string" and type(p) == "table" and type(p.name) == "string"
         and p.name:lower() == key and people.ROLES[p.role] then
        roster[key] = p
        -- A restart forgives nobody: the count goes on, and a wait starts over.
        local n = tonumber(p.fails) or 0
        if n > 0 then tries["name:" .. key] = { n = n, untilUp = d.uptime() + P.waitAfter(n), asked = 0 } end
      end
    end
    return true
  end

  function P.waitAfter(n)
    if n <= FREE_TRIES then return 0 end
    return math.min(LONGEST_WAIT, FIRST_WAIT * 2 ^ (n - FREE_TRIES - 1)) // 1
  end

  function P.find(name)
    return type(name) == "string" and roster[name:lower()] or nil
  end
  function P.count()
    local n = 0
    for _ in pairs(roster) do n = n + 1 end
    return n
  end

  --- The roster, without anything secret.
  function P.list()
    local out = {}
    for _, p in pairs(roster) do
      out[#out + 1] = { name = p.name, role = p.role, code = p.hash ~= nil, card = p.card ~= nil,
        needs = people.needsText(people.needs(d.needs(), p.needs)), by = p.by, seen = p.seen,
        out = P.lacks(p) ~= nil }
    end
    table.sort(out, function(a, b) return a.name:lower() < b.name:lower() end)
    return out
  end

  local function setCode(p, code)
    if type(code) ~= "string" or #code < MIN_CODE then
      return false, "an access code has at least " .. MIN_CODE .. " characters"
    end
    if #code > MAX_CODE then return false, "an access code has at most " .. MAX_CODE .. " characters" end
    if code:lower() == p.name:lower() then return false, "the code cannot be the name" end
    p.salt = d.crypto.salt(16)
    p.hash = d.crypto.hashPassword(code, p.salt)
    return true
  end

  --- What `p` would still need before they could sign on, or nil.
  function P.lacks(p)
    local n = people.needs(d.needs(), p.needs)
    if n.code and not p.hash then return p.name .. " needs an access code" end
    if n.tape and not p.card then return p.name .. " needs a card" end
    if not p.hash and not p.card then return "give an access code, a card, or both" end
  end

  --- Put somebody on the roster, or change them. `o`: { name, role, needs,
  --- code, card = id, or false to take it off, by }; what is nil stays as it
  --- was.
  function P.enroll(o)
    local name = o.name
    if type(name) ~= "string" or #name > 24 or not name:match("^%a[%w_%-]*$") then
      return nil, "a name is letters, digits, - and _, up to 24, and begins with a letter"
    end
    if o.role ~= nil and not people.ROLES[o.role] then return nil, "a role is watch, work or manage" end
    if o.needs ~= nil and not people.NEEDS[o.needs] then return nil, "needs is tape, code, either or both" end
    local old = P.find(name)
    if not old and P.count() >= MAX_PEOPLE then return nil, "the roster is full (" .. MAX_PEOPLE .. ")" end
    local p = {}
    for k, v in pairs(old or { name = name, role = "work", by = o.by }) do p[k] = v end
    p.role, p.needs = o.role or p.role, o.needs or p.needs
    if o.code ~= nil then
      local ok, why = setCode(p, o.code)
      if not ok then return nil, why end
    end
    if o.card == false then p.card = nil
    elseif o.card ~= nil then
      for _, q in pairs(roster) do
        if q.card == o.card and q ~= old then return nil, "that card is " .. q.name .. "'s" end
      end
      p.card = o.card
    end
    -- A lost card comes off whatever is left: better that they cannot sign on
    -- for a while than that whoever found it can.
    local lacks = P.lacks(p)
    if lacks and o.card ~= false then return nil, lacks end
    p.fails = nil
    roster[name:lower()] = p
    local ok, why = save()
    if not ok then
      roster[name:lower()] = old
      return nil, "the roster could not be saved: " .. tostring(why)
    end
    tries["name:" .. name:lower()] = nil
    return p, old == nil
  end

  function P.remove(name)
    local p = P.find(name)
    if not p then return nil, "nobody of that name is on the roster" end
    roster[name:lower()] = nil
    local ok, why = save()
    if not ok then
      roster[name:lower()] = p
      return nil, "the roster could not be saved: " .. tostring(why)
    end
    tries["name:" .. name:lower()] = nil
    return p
  end

  local function count(key, stranger)
    local t = tries[key]
    if not t then
      if stranger then
        local n, oldest = 0, nil
        for k, v in pairs(tries) do
          if v.stranger then
            n = n + 1
            if not oldest or v.untilUp < tries[oldest].untilUp then oldest = k end
          end
        end
        if n >= MAX_STRANGERS then tries[oldest] = nil end
      end
      t = { n = 0, asked = 0, stranger = stranger }
      tries[key] = t
    end
    t.n = t.n + 1
    t.untilUp = d.uptime() + P.waitAfter(t.n)
    return t
  end
  local function waiting(key)
    local t = tries[key]
    local left = t and t.untilUp - d.uptime() or 0
    return left > 0 and math.ceil(left) or nil
  end

  --- Whoever has shown who they are clears the count, but not what was tried
  --- meanwhile.
  local cleared = 0
  local function clear(key)
    cleared = cleared + (tries[key] and tries[key].asked or 0)
    tries[key] = nil
  end

  --- Tries that were not looked at because their wait was running, since the
  --- last call: how many. They are kept out of the log one by one, so that
  --- nobody fills it that way.
  function P.unlooked(all)
    local n = cleared
    cleared = 0
    for _, t in pairs(tries) do
      if t.asked > 0 and (all or t.untilUp <= d.uptime()) then n = n + t.asked; t.asked = 0 end
    end
    return n
  end

  local function keysOf(name, seat) return "name:" .. name:lower():sub(1, 40), "seat:" .. tostring(seat) end
  --- Seconds before a code may be tried again, or nil: now. Being asked
  --- meanwhile is counted.
  local function mustWait(nameKey, seatKey)
    local left = math.max(waiting(nameKey) or 0, waiting(seatKey) or 0)
    if left <= 0 then return nil end
    local t = tries[seatKey] or tries[nameKey]
    t.asked = t.asked + 1
    return left
  end
  --- A wrong one, for `p` or for a name nobody has. Seconds until the next.
  local function wrong(p, nameKey, seatKey)
    count(seatKey)
    local n = count(nameKey, p == nil)
    if p then p.fails = n.n; save() end
    return math.max(waiting(nameKey) or 0, waiting(seatKey) or 0)
  end

  --- A new code, for somebody who shows the one they have. `o`: { old, seat,
  --- card = as in try() }. Who has no code yet shows their card.
  --! An open shift was enough: whoever sat down at an empty seat could set a
  --! code of their own and keep getting in as that person.
  --- @return the record; or nil, why, and true when it was not looked at
  function P.setCode(name, code, o)
    local p = P.find(name)
    if not p then return nil, "no such person" end
    if not p.hash then
      if not (o.card and o.card.valid and o.card.id == p.card) then
        return nil, "you have no code yet. To set one, put your card in the drive"
      end
    else
      if type(o.old) ~= "string" or o.old == "" then return nil, "the code you have now has to be typed first" end
      local nameKey, seatKey = keysOf(p.name, o.seat)
      local left = mustWait(nameKey, seatKey)
      if left then return nil, "Too many wrong tries. Try again in " .. left .. " s.", true end
      if d.crypto.verifyPassword(o.old:sub(1, 200), p.salt, p.hash) ~= true then
        left = wrong(p, nameKey, seatKey)
        return nil, "that is not the code you have now." .. (left > 0 and " Try again in " .. left .. " s." or "")
      end
      clear(nameKey)
      clear(seatKey)
    end
    return P.enroll({ name = p.name, code = code })
  end

  --- One attempt. `o`: { name = typed or nil, account, seat, code = typed or
  --- nil, card = { id, valid } or nil }.
  --- @return the record and how it was shown; or nil, and { wait = seconds
  ---   until the next try, known = the name if somebody has it, tried = what
  ---   was tried, unasked = true when it was not looked at }
  function P.try(o)
    local holder
    if o.card and o.card.valid then
      for _, p in pairs(roster) do if p.card == o.card.id then holder = p; break end end
    end
    local name = o.name or (holder and holder.name) or o.account or ""
    local p = P.find(name)
    local code = o.code ~= "" and o.code or nil
    local nameKey, seatKey = keysOf(name, o.seat)
    local need = people.needs(d.needs(), p and p.needs)
    local cardOk = p ~= nil and holder == p
    local refusal = { known = p and p.name, tried = code and (o.card and "code+card" or "code") or (o.card and "card" or "nothing") }

    -- The wait is for guessing codes. A card this machine signed and somebody
    -- bound to this name is not a guess.
    if not (cardOk and not code and not need.code) then
      local left = mustWait(nameKey, seatKey)
      if left then
        refusal.wait, refusal.unasked = left, true
        return nil, refusal
      end
    end

    local codeOk = false
    if code then
      -- The same work whether or not there is a code to compare with, so the
      -- time it takes does not say if the name exists.
      if p and p.hash then codeOk = d.crypto.verifyPassword(code, p.salt, p.hash) == true
      else
        dummySalt = dummySalt or d.crypto.salt(16)
        dummyHash = dummyHash or d.crypto.hashPassword("nobody", dummySalt)
        d.crypto.verifyPassword(code, dummySalt, dummyHash)
      end
    end
    local shown = codeOk and cardOk and "code+card" or codeOk and "code" or cardOk and "card" or nil
    local ok = shown ~= nil and (not code or codeOk)
      and (not need.code or codeOk) and (not need.tape or cardOk)
    if ok then
      clear(nameKey)
      clear(seatKey)
      if p.fails then p.fails = nil; save() end
      return p, shown
    end

    -- Nothing typed and no card in the drive is a question, not a guess.
    if code or o.card then refusal.wait = wrong(p, nameKey, seatKey) end
    return nil, refusal
  end

  return P
end

return people
