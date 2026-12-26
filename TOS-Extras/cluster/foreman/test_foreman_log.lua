-- SPDX-License-Identifier: GPL-3.0-or-later
-- Copyright (C) 2026 Discover! Interactive
-- ╔══════════════════════════════════════════════════════════════╗
-- ║  Test: the Foreman's log says when it was altered            ║
-- ╚══════════════════════════════════════════════════════════════╝
-- The real kernel.fs and crypto on a modelled disk. Every way somebody with
-- the disk in their hands could change the file is tried, and what check()
-- says is read.
-- Run: lua cluster/foreman/test_foreman_log.lua   (from the TOS-Extras root)

local F = dofile("cluster/foreman/fixture_foreman.lua")
local test = F.test
local journal = require("foreman.journal")
local DIR = "/var/foreman/log"

local function open(disk, fs, kb)
  local J = journal.new({ fs = fs, crypto = F.crypto, dir = DIR, max_kb = kb,
    key_path = "/var/pkg/secrets/foreman", clock = F.now,
    warn = function(m) F.klog.warn("foreman", m) end })
  assert(J.open())
  return J
end
local function entry(i, who)
  F.clock = F.clock + 10
  return { kind = "person", who = who or "bob", account = "bob", shown = "code", seat = "1",
           verb = "start", answer = "done", what = "sum n=" .. i }
end
local function fresh(n, kb)
  local disk, fs = F.disk()
  local J = open(disk, fs, kb)
  for i = 1, n do assert(J.append(entry(i))) end
  return disk, fs, J
end
local function files(disk)
  local out = {}
  for p in pairs(disk.files) do if p:match("^" .. DIR .. "/%d+%.log$") then out[#out + 1] = p end end
  table.sort(out)
  return out
end
--- Change the log file's lines by hand, as somebody with the disk could.
local function edit(disk, fn, which)
  local fsn = files(disk)
  local p = fsn[which or #fsn]
  local lines = {}
  for l in disk.files[p]:gmatch("[^\n]+") do lines[#lines + 1] = l end
  fn(lines)
  disk.files[p] = table.concat(lines, "\n") .. "\n"
end
local function says(res, text)
  for _, p in ipairs(res.problems) do if p:find(text, 1, true) then return true end end
  return false
end
local function all(res) return table.concat(res.problems, "; ") end

print("=== written and read back ===")
do
  local disk, fs, J = fresh(5)
  local got = J.read({ n = 3 })
  test("the last three, oldest first", #got == 3 and got[1].seq == 3 and got[3].seq == 5)
  local e = got[3]
  test("an entry says who, how, where and what", e.who == "bob" and e.account == "bob"
    and e.shown == "code" and e.seat == "1" and e.verb == "start" and e.what == "sum n=5", e.what)
  test("real and game time", e.real == F.REAL0 + math.floor(F.clock - 1000) and e.game > F.GAME0, e.real)
  J.append(entry(6, "ann"))
  test("by name", #J.read({ n = 20, who = "ann" }) == 1)
  test("since a moment", #J.read({ n = 20, since = (F.now()) - 15 }) == 2, #J.read({ n = 20, since = (F.now()) - 15 }))
  test("only what the reader may see", #J.read({ n = 20, pick = function(x) return x.who ~= "bob" end }) == 1)
  F.haveReal = false
  J.append(entry(7))
  local last = J.read({ n = 1 })[1]
  test("without a real clock the game's is kept", last.real == nil and last.game > 0)
  test("...and a time in the past still finds it", #J.read({ n = 20, since_game = last.game - 1 }) == 1)
  F.haveReal = true
  J.append({ verb = "x|y", what = "one\ntwo|three" .. ("z"):rep(400) })
  last = J.read({ n = 1 })[1]
  test("text cannot end its field or its line", last.verb == "x/y" and last.what:find("one two/three", 1, true) == 1, last.what)
  test("...and is cut", #last.what <= 160)
  local res = J.check()
  test("a log nobody touched checks", res.ok and res.entries == 8, all(res))
end

print("=== altered by hand ===")
do
  local disk, fs, J = fresh(9)
  edit(disk, function(l) l[5] = l[5]:gsub("|bob|", "|ann|", 1) end)
  local res = J.check()
  test("a changed name is found, by its number", not res.ok and says(res, "entry 4 was altered"), all(res))
  test("...and only that one", #res.problems == 1, all(res))
end
do
  local disk, fs, J = fresh(9)
  edit(disk, function(l) table.remove(l, 5); table.remove(l, 5) end)
  local res = J.check()
  test("lines taken out", says(res, "entries 4 to 5 are missing") and #res.problems == 1, all(res))
end
do
  local disk, fs, J = fresh(9)
  edit(disk, function(l) for _ = 1, 3 do table.remove(l) end end)
  test("the end cut off", says(J.check(), "entries 7 to 9 are missing at the end"), all(J.check()))
end
do
  local disk, fs, J = fresh(9)
  edit(disk, function(l) l[6], l[7] = l[7], l[6] end)
  test("two lines swapped", not J.check().ok)
end
do
  local disk, fs, J = fresh(9)
  edit(disk, function(l) l[#l] = l[#l]:gsub("n=9", "n=1") end)
  test("the newest line changed", says(J.check(), "entry 9 was altered") and #J.check().problems == 1, all(J.check()))
  J.append(entry(10))
  test("...also once there are newer ones", says(J.check(), "entry 9 was altered"))
end
do
  local disk, fs, J = fresh(4)
  edit(disk, function(l) l[#l + 1] = l[#l]:gsub("^4|", "5|") end)
  test("a line put in at the end", not J.check().ok, all(J.check()))
  J.append(entry(5))
  test("...is still found when the log has gone on", not J.check().ok, all(J.check()))
end
do
  -- Everything rewritten with another key: the numbers and MACs all agree
  -- with each other, and not with the key this machine has.
  local disk, fs, J = fresh(6)
  local d2, fs2, J2 = fresh(6)
  disk.files[files(disk)[1]] = d2.files[files(d2)[1]]
  disk.files[DIR .. "/head"] = d2.files[DIR .. "/head"]
  test("a whole log made elsewhere", not J.check().ok, all(J.check()))
end
do
  local disk, fs, J = fresh(5)
  disk.files[DIR .. "/head"] = nil
  test("the head file taken", says(J.check(), "head file is missing"), all(J.check()))
end

print("=== while the service was off ===")
do
  local disk, fs = fresh(9)
  local J = open(disk, fs)
  test("a restart goes on counting", J.last() == 9 and J.append(entry(10)) == 10)
  test("...and it still checks", J.check().ok, all(J.check()))
  edit(disk, function(l) for _ = 1, 3 do table.remove(l) end end)
  J = open(disk, fs)
  local last = J.read({ n = 1 })[1]
  test("a cut end is noticed at the start and written down", last.verb == "log"
    and last.what:find("should go to 10", 1, true) ~= nil, last.what)
  test("...and check says which are gone", says(J.check(), "entries 8 to 10 are missing"), all(J.check()))
end
do
  local disk, fs = fresh(5)
  for p in pairs(disk.files) do if p:match("^" .. DIR) then disk.files[p] = nil end end
  local J = open(disk, fs)
  test("the whole log deleted: its key says there was one", J.last() == 1
    and J.read({ n = 1 })[1].what:find("was here before", 1, true) ~= nil)
end
do
  local disk, fs = fresh(5)
  for _, p in ipairs(files(disk)) do disk.files[p] = nil end
  local J = open(disk, fs)
  test("all but the head deleted", says(J.check(), "entries 1 to 5 are missing"), all(J.check()))
end
do
  local disk, fs = fresh(5)
  disk.files["/var/pkg/secrets/foreman"] = nil
  local J = open(disk, fs)
  local res = J.check()
  test("the key gone: the old entries cannot be checked, and it says so",
    says(res, "cannot be checked") and J.read({ n = 1 })[1].what:find("key was gone", 1, true) ~= nil, all(res))
  J.append(entry(6))
  test("...and the new ones can", #J.check().problems == #res.problems)
end
do
  local disk, fs = fresh(5)
  local p = files(disk)[1]
  disk.files[p] = disk.files[p]:sub(1, -30)             -- the power went
  local J = open(disk, fs)
  test("a half-written last line loses that entry and says so", not J.check().ok
    and says(J.check(), "entry 5 is missing"), all(J.check()))
  disk, fs = fresh(5)
  p = files(disk)[1]
  local fp = DIR .. "/head"
  local before = disk.files[fp]
  J = open(disk, fs)
  J.append(entry(6)); disk.files[fp] = before            -- line written, head not
  J = open(disk, fs)
  test("a power cut between the line and the head is no alarm", J.last() == 6 and J.check().ok, all(J.check()))
end

print("=== bounded ===")
do
  local disk, fs, J = fresh(700, 32)
  local n = 0
  for _, p in ipairs(files(disk)) do n = n + #disk.files[p] end
  test("the log stays inside its bound", n <= 32 * 1024 + 8192, n)
  test("the oldest entries are the ones gone", J.first() > 1 and J.last() == 700, J.first())
  test("what is left checks, from its new beginning", J.check().ok and J.check().first == J.first(), all(J.check()))
  test("reading goes across files", #J.read({ n = 100 }) == 100 and J.read({ n = 100 })[1].seq == 601)
  local page = J.read({ n = 10, before = 601 })
  test("...and further back", page[10].seq == 600, page[10] and page[10].seq)
  local f = files(disk)
  disk.files[f[1]] = nil
  test("the oldest file taken by hand", says(J.check(), "missing"), all(J.check()))
  J = open(disk, fs)
  test("...also after a restart", says(J.check(), "missing"), all(J.check()))
  local d2, fs2, J2 = fresh(700, 32)
  d2.files[files(d2)[3]] = nil
  test("a file taken out of the middle", says(J2.check(), "missing") and #J2.check().problems == 1, all(J2.check()))
end

print("=== a disk that is full ===")
do
  local disk, fs, J = fresh(3)
  local used = 0
  for _, v in pairs(disk.files) do used = used + #v end
  disk.capacity = used + 60
  test("nothing may start that cannot be written down", J.ready() == false)
  local n, why = J.append(entry(4))
  test("the entry is refused, with why", n == nil and why ~= nil, why)
  disk.capacity = 1e9
  test("with room again it is written after all", J.ready() and J.last() == 4 and J.check().ok, all(J.check()))
end

F.done()
