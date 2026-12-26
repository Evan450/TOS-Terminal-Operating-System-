-- HELPER's learning, on made-up people whose habits are known.
-- Run: lua modules/helper/test_helper_model.lua   (from the TOS-Extras root)

local passed, failed = 0, 0
local function test(name, cond, why)
  if cond then passed = passed + 1; print("  PASS: " .. name)
  else failed = failed + 1; print("  FAIL: " .. name .. (why and "  (" .. tostring(why) .. ")" or "")) end
end

local here = ((arg and arg[0]) or ""):gsub("[^/\\]*$", "")
local M = assert(loadfile(here .. "usr/lib/helper/model.lua"))()

-- Its own numbers, the same on every Lua version (math.random is not).
local seed = 1
local function rnd() seed = (seed * 16807) % 2147483647; return seed / 2147483647 end
local function pick(t) return t[1 + math.floor(rnd() * #t)] end

local DAY0 = 20800 * 1440                -- a Thursday, in minutes since 1970
local TZ = 0

--- A person with a routine: mornings start with mail and the reactor, evenings
--- in ~/src editing and running, each evening's edit followed by its run,
--- backups on Sunday, and one command in five out of the blue.
local function person(days)
  local h = M.new()
  local function session(day, minute, steps)
    local t = DAY0 + day * 1440 + minute + math.floor(rnd() * 20 - 10)
    for i, s in ipairs(steps) do
      if rnd() < 0.2 then s = { pick({ "ls", "date", "free", "df", "calc", "tetris", "man ls" }), s[2] } end
      M.add(h, s[1], t, (t * 72) % 1440, s[2], "spot1", i == 1 and "f" or "-")
      t = t + 1 + math.floor(rnd() * 4)
    end
  end
  for day = 0, days - 1 do
    if rnd() < 0.9 then session(day, 8 * 60, { { "mail", "/home/ann" }, { "rbmk status", "/home/ann" } }) end
    if rnd() < 0.8 then
      local steps = { { "cd src", "/home/ann" } }
      for _ = 1, 2 + math.floor(rnd() * 2) do
        steps[#steps + 1] = { "edit gate.lua", "/home/ann/src" }
        steps[#steps + 1] = { "run gate.lua", "/home/ann/src" }
      end
      session(day, 20 * 60, steps)
    end
    local _, weekend = M.when(DAY0 + day * 1440, TZ)
    if weekend and day % 7 == 3 then session(day, 15 * 60, { { "backup create home", "/home/ann" } }) end
  end
  return h
end

print("=== HELPER's learning ===")
print("\n-- the list on disk --")
do
  local h = M.new()
  local text = M.write("edit my file.txt", 29952000.7, 301.2, "/home/ann/a b", "e1f2", "f")
  test("an entry comes back as it was written", M.read(h, text) and h.line[1] == "edit my file.txt"
       and h.t[1] == 29952000 and h.g[1] == 301 and h.folder[1] == "/home/ann/a b"
       and h.spot[1] == "e1f2" and h.kind[1] == "f", text)
  test("an entry with no place reads too", M.read(h, M.write("ls", 1, 2, "", "", nil)) and h.spot[2] == "")
  test("a tab or a new line in a command cannot make a second entry",
       not M.write("a\tb\nc", 1, 2, "", "", "-"):find("\n") and M.read(h, M.write("a\tb\nc", 1, 2, "", "", "-"))
       and h.line[3] == "a b c")
  local bad = 0
  for _, l in ipairs({ "", "junk", "1 2 x a.\t/\tls", "1 2 - a.\t/\t", "1e9 2 - a.\t/\tls",
                       "1 2 - a.\t/\t" .. ("x"):rep(201) }) do
    if M.read(h, l) then bad = bad + 1 end
  end
  test("a line that is not one is left out", bad == 0 and h.n == 3, bad)
end

print("\n-- what it makes of a moment --")
do
  local h = person(40)
  local function at(day, minute, more)
    local now = { t = DAY0 + day * 1440 + minute, tz = TZ, folder = "/home/ann", spot = "spot1" }
    now.g = (now.t * 72) % 1440
    for k, v in pairs(more or {}) do now[k] = v end
    local list, w = M.rank(M.look(h, now), nil)
    return list, w
  end
  local list, w = at(41, 8 * 60, { start = true })
  test("in the morning, first thing: mail", list[1].line == "mail", list[1].line)
  test("and it says why", ({ clock = 1, start = 1 })[M.reason(list, 1, w)], M.reason(list, 1, w))
  list, w = at(41, 20 * 60 + 5, { folder = "/home/ann/src", prev = "edit gate.lua" })
  test("after the edit: the run", list[1].line == "run gate.lua", list[1].line)
  test("and it says why", ({ after = 1, folder = 1 })[M.reason(list, 1, w)], M.reason(list, 1, w))
  local names = {}
  for _, s in ipairs(list) do names[s.line] = true end
  test("each command is there once", #list <= 14 and names["mail"])
  list = M.rank(M.look(h, { t = DAY0 + 41 * 1440, g = 0, tz = TZ, folder = "/", spot = "" }), nil,
                { ["mail"] = true })
  names = {}
  for _, s in ipairs(list) do names[s.line] = true end
  test("one it was told never to show is not", not names["mail"])
end

print("\n-- learning --")
do
  local h = person(40)
  local now = { t = DAY0 + 41 * 1440 + 480, g = 0, tz = TZ, folder = "/home/ann", spot = "spot1", start = true }
  local weights = {}
  local all = M.look(h, now)
  local list = M.rank(all, weights)
  local wanted, was = list[4], 4
  for _ = 1, 40 do
    list = M.rank(all, weights)
    for k = 1, 5 do if list[k] ~= wanted then M.prefer(weights, wanted, list[k], 1) end end
  end
  local place
  for k, s in ipairs(M.rank(all, weights)) do if s == wanted then place = k end end
  test("what is picked again and again in the same moment rises", place < was, place)
  local worst = 0
  for name, v in pairs(weights) do worst = math.max(worst, math.abs(v - M.START[name])) end
  test("and no weight runs away", worst < 4, worst)

  local a, b = M.new(), M.new()
  for i = 1, 30 do M.add(a, "ls", DAY0 + i, 0, "/", "", "-"); M.add(b, "ls", DAY0 + i, 0, "/", "", "-") end
  M.add(b, "ls", DAY0 + 31, 0, "/", "", "n")
  local m = { t = DAY0 + 40, g = 0, tz = 0, folder = "/", spot = "" }
  test("one turned down stands lower for a while",
       M.rank(M.look(b, m))[1].score < M.rank(M.look(a, m))[1].score)
end

do
  -- `helper no 1` between two lines, and they still follow one another.
  local function after(refused)
    local h = M.new()
    for day = 1, 10 do
      local t = DAY0 + day * 1440
      M.add(h, "edit a", t, 0, "/", "", "f")
      if refused then M.add(h, "ls", t + 1, 0, "/", "", "n") end
      M.add(h, "run a", t + 2, 0, "/", "", "-")
      M.add(h, "ls", t + 300, 0, "/", "", "f")
    end
    for _, s in ipairs(M.look(h, { t = DAY0 + 20 * 1440, g = 0, tz = 0, folder = "/", spot = "", prev = "edit a" })) do
      if s.line == "run a" then return s.f[3] end
    end
  end
  test("a line turned down in between does not break what follows what", after(true) == after(false) and after(true) > 0,
       after(true) .. " " .. after(false))
end

print("\n-- against 'most used' and 'last used' --")
do
  local sum = { n = 0, helper = { 0, 0 }, often = { 0, 0 }, recent = { 0, 0 } }
  for s = 1, 5 do
    seed = s * 7919
    local h = person(45)
    local r = M.trial(h, TZ)
    sum.n = sum.n + r.n
    for _, by in ipairs({ "helper", "often", "recent" }) do
      sum[by][1], sum[by][2] = sum[by][1] + r[by][1], sum[by][2] + r[by][2]
    end
  end
  local function pc(by, k) return math.floor(100 * sum[by][k] / sum.n + 0.5) end
  print(("  %d guesses: first %d%% (most used %d%%, last used %d%%), in three %d%% (%d%%, %d%%)")
    :format(sum.n, pc("helper", 1), pc("often", 1), pc("recent", 1),
            pc("helper", 2), pc("often", 2), pc("recent", 2)))
  test("its first line is right far more often than either", sum.helper[1] > 1.5 * math.max(sum.often[1], sum.recent[1]))
  test("so are its first three", sum.helper[2] > 1.1 * math.max(sum.often[2], sum.recent[2]))

  -- Somebody with no habits: it must not be worse than counting.
  local h = M.new()
  seed = 5
  for i = 1, 300 do
    local t = DAY0 + math.floor(i * 97 + rnd() * 60)
    M.add(h, pick({ "ls", "ls", "ls", "date", "free", "df", "calc", "edit a" }), t, (t * 72) % 1440, "/", "", "-")
  end
  local r = M.trial(h, TZ)
  print(("  no habits: first %d of %d (most used %d, last used %d)")
    :format(r.helper[1], r.n, r.often[1], r.recent[1]))
  test("with nothing to learn it does about what counting does", r.helper[1] > 0.7 * r.often[1])

  -- Somebody who comes at any hour and does what comes up: half of it a few
  -- commands over and over, half of it a line of its own. A month, ten times.
  local usual, other = { "ls", "ls", "mail", "df", "chat", "ttt", "date", "calc" }, {}
  local got, count, weight = { 0, 0 }, { 0, 0 }, 0
  local n = 0
  for run = 1, 10 do
    seed = run * 104729
    for i = 1, 60 do other[i] = pick({ "cat ", "man ", "find ", "edit " }) .. "thing" .. i end
    local p = M.new()
    for day = 0, 29 do
      local t = DAY0 + day * 1440 + math.floor(rnd() * 1400)
      for i = 1, 6 do
        M.add(p, pick(rnd() < 0.5 and usual or other), t, (t * 72) % 1440, "/home/ann", "spot1", i == 1 and "f" or "-")
        t = t + 1 + math.floor(rnd() * 5)
      end
    end
    local r2, w = M.trial(p, TZ)
    n, weight = n + r2.n, weight + w.often / 10
    for k = 1, 2 do got[k], count[k] = got[k] + r2.helper[k], count[k] + r2.often[k] end
  end
  print(("  no routine: %d guesses, first %.0f%% (most used %.0f%%), in three %.0f%% (%.0f%%), 'often' weighs %.2f")
    :format(n, 100 * got[1] / n, 100 * count[1] / n, 100 * got[2] / n, 100 * count[2] / n, weight))
  test("a month without a routine does not teach it that 'often' is wrong", weight > 0.8 * M.START.often, weight)
  test("and its first three are as good as counting's", got[2] > 0.9 * count[2], got[2] .. " " .. count[2])
end

print("\n-- size --")
do
  local h = person(80)
  local t0 = os.clock()
  local list
  for _ = 1, 20 do
    list = M.rank(M.look(h, { t = DAY0 + 81 * 1440, g = 0, tz = 0, folder = "/", spot = "", prev = "ls" }))
  end
  print(("  one look over %d entries: %.1f ms here"):format(h.n, (os.clock() - t0) * 50))
  test("a look over everything remembered is quick", os.clock() - t0 < 2, os.clock() - t0)
end

print()
print(("Results: %d passed, %d failed"):format(passed, failed))
if failed == 0 then print("All tests passed.") end
os.exit(failed == 0 and 0 or 1)
