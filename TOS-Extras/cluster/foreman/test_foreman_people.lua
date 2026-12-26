-- SPDX-License-Identifier: GPL-3.0-or-later
-- Copyright (C) 2026 Discover! Interactive
-- ╔══════════════════════════════════════════════════════════════╗
-- ║  Test: signing on to the Foreman                             ║
-- ╚══════════════════════════════════════════════════════════════╝
-- The real service behind the real kernel.ipc, reached through the real
-- `foreman` program; the card is made by the real tape-authenticator on a
-- modelled drive. What is pinned: a TOS account alone gets nobody in, a
-- wrong try says nothing about why, guessing gets slower, a shift belongs to
-- one login, and all of it is in the log.
-- Run: lua cluster/foreman/test_foreman_people.lua   (from the TOS-Extras root)

local F = dofile("cluster/foreman/fixture_foreman.lua")
local test = F.test
local function has(text, what) return tostring(text):find(what, 1, true) ~= nil end

local M = F.service()
test("the service starts", M.started, M.why)
local root = M.login("root", 3)
local bob = M.login("bob", 2)
local out, code

print("=== before it runs ===")
--! A code was asked for twice, and only then came "is not running".
do
  local ipc = M.ipc.call
  M.ipc.call = function() return nil, "not running" end
  for _, line in ipairs({ "enroll bob", "sign-on", "code" }) do
    out, code = root.run(line, { "apples-and", "apples-and", "apples-and" })
    test(line .. ": it says so, and asks for nothing", code == 1 and root.asked == 0 and has(out, "service start foreman"),
      root.asked .. " asked: " .. out)
  end
  M.ipc.call = ipc
end

print("=== the roster ===")
out = bob.run("")
test("nobody there yet, and it says what to do", has(out, "Nobody is on the roster"), out)
out, code = bob.run("enroll bob", { "apples-and", "apples-and" })
test("an admin cannot enroll", code == 1 and has(out, "Only root"), out)
test("...and the try is in the log", M.last().verb == "enroll" and M.last().answer == "refused" and M.last().account == "bob")
out, code = root.run("enroll Bob", { "short", "short" })
test("a short code is refused", code == 1 and has(out, "at least 6"), out)
out, code = root.run("enroll Bob", { "apples-and", "apples-amd" })
test("two that differ change nothing", code == 1 and has(out, "not the same"), out)
out, code = root.run("enroll Bob role=work", { "apples-and", "apples-and" })
test("root enrolls", code == 0 and has(out, "Bob is on the roster: role work"), out)
test("the code is asked for without showing it", root.mask == "*")
out, code = root.run("enroll Bob apples-and")
test("a code on the command line is refused, and not repeated", code == 1 and not has(out, "apples-and"), out)
local stored = M.disk.files["/var/foreman/people.dat"]
test("the code is not on the disk", stored and not has(stored, "apples") and has(stored, "v3$"), stored)
local everything = {}
for p, v in pairs(M.disk.files) do everything[#everything + 1] = p .. v end
test("...in no file at all", not has(table.concat(everything), "apples-and"))
out, code = root.run("enroll 9lives", { "apples-and", "apples-and" })
test("a name has to be one", code == 1, out)
out = root.run("people")
test("the roster is read back", has(out, "Bob") and has(out, "work") and has(out, "code"), out)

print("=== a TOS account is not enough ===")
out, code = bob.run("log")
test("an admin who has not signed on", code == 1 and has(out, "Sign on first"), out)
local guest = M.login("eve", 1)
out, code = guest.run("sign-on Bob", { "apples-and" })
test("nor a code without the account's tier", code == 1 and has(out, "permission denied"), out)
local rootFn = { root.call("code", "whatever-1") }
test("root has to sign on too, to do a person's things", rootFn[1] == false and has(rootFn[2], "Sign on first"), rootFn[2])

print("=== signing on ===")
out, code = bob.run("sign-on", { "apples-and" })
test("by code, the account's own name", code == 0 and has(out, "Bob, signed on by code"), out)
local e = M.last()
test("the log says who, how and where", e.verb == "sign-on" and e.answer == "done" and e.who == "Bob"
  and e.account == "bob" and e.shown == "code" and e.seat == "screen 1", e.verb)
out = bob.run("")
test("the command says who is on", has(out, "Signed on: Bob (work) by code"), out)
local other = M.login("bob", 2, "screen 2")
out, code = other.run("sign-on")                      -- Ctrl+C at the question
test("a question left with Ctrl+C is no sign-on, and says so", code == 1 and has(out, "No code was typed, so nobody")
  and M.last().seat ~= "screen 2", out)
other.width = 80
out = other.run("sign-on bob something")
do
  local most = 0
  for l in out:gmatch("[^\n]+") do most = math.max(most, #l) end
  test("on a wide screen the lines leave room for the numbers the full interface puts before them", most > 60 and most <= 76, most)
end
out = other.run("")
test("another seat of the same account is not", has(out, "Nobody is signed on at this seat"), out)
test("nor may it do a thing", other.call("log") == false)
out, code = bob.run("people")
test("a role is a limit: work does not read the roster", code == 1 and has(out, "needs the role manage"), out)
test("...and that is logged", M.last().answer == "refused" and M.last().who == "Bob")
out = bob.run("log")
test("work sees its own lines only", has(out, "Your own lines") and not has(out, "account root"), out)
out = bob.run("sign-off")
test("signing off", has(out, "Bob signed off") and M.last().verb == "sign-off", out)
test("...ends it", bob.call("log") == false)

print("=== a wrong try says nothing ===")
F.clock = F.clock + 1000
local known, unknown = bob.run("sign-on Bob", { "wrong-code" }), bob.run("sign-on Nobody", { "wrong-code" })
test("a name that is there and one that is not read the same", known == unknown, known .. " / " .. unknown)
test("the log knows better", M.last().what:find("no such name", 1, true) ~= nil and M.last().who == "-", M.last().what)
test("...without writing down what was typed", not has(M.last().what, "Nobody"))
bob.run("sign-on hunter2secret", { "" })
bob.run("sign-on hunter2secret", { "x" })
local all = {}
for p, v in pairs(M.disk.files) do all[#all + 1] = v end
test("a code typed as a name is written nowhere", not has(table.concat(all), "hunter2"))

print("=== guessing gets slower ===")
F.clock = F.clock + 1000
local g = M.login("mallory", 2, "screen 3")
local wait = {}
for i = 1, 8 do
  out = g.run("sign-on Bob", { "guess-" .. i })
  wait[i] = tonumber(out:match("again in (%d+) s")) or 0
  F.clock = F.clock + wait[i]
end
-- One wrong try at this name was made above.
test("two tries free, then 5 s, and twice that each time, up to 5 minutes",
  table.concat(wait, " ") == "0 5 10 20 40 80 160 300", table.concat(wait, " "))
g.run("sign-on Bob", { "guess-9" })
local before = M.core._internal.ctx().J.last()
out = g.run("sign-on Bob", { "apples-and" })
test("the right code does not help while the wait runs", has(out, "Too many wrong tries"), out)
for _ = 1, 20 do g.run("sign-on Bob", { "apples-and" }) end
test("trying during the wait fills no log", M.core._internal.ctx().J.last() == before)
out = other.run("sign-on Bob", { "apples-and" })
test("the wait is the name's as well: another seat has it too", has(out, "Try again in"), out)
F.clock = F.clock + 301
local why
M.core.stop()
local M2 = F.service({ disk = M.disk, fs = M.fs })
out = M2.login("mallory", 2, "screen 3").run("sign-on Bob", { "guess-10" })
test("a restart does not forgive the tries", has(out, "Too many wrong tries"), out)
F.clock = F.clock + 301
out, code = M2.login("bob", 2).run("sign-on", { "apples-and" })
test("the right code after the wait", code == 0, out)
test("the count of tries that were not looked at reached the log", (function()
  for _, x in ipairs(M2.log()) do if x.what:find("22 more tries, during the wait", 1, true) then return true end end
end)() == true)
M2.pass(20)
test("...one try is not `1 more tries`", (function()
  for _, x in ipairs(M2.log()) do if x.what:find("1 more try, during the wait", 1, true) then return true end end
end)() == true)
-- Two wrong ones are free, and a restart in between gave two more: the count
-- was only taken up from the third on.
do
  local given = {}
  for boot = 1, 2 do
    for i = 1, 2 do given[#given + 1] = M2.login("mallory", 2, "screen 3").run("sign-on Bob", { "guess" .. boot .. i }) end
    M2.core.stop()
    M2 = F.service({ disk = M.disk, fs = M.fs })
  end
  test("nor does it give two free tries again", has(given[2], "do not go together") and not has(given[2], "Try again")
    and has(given[3], "Try again in 5 s") and has(given[4], "Too many wrong tries"), table.concat(given, " / "))
  F.clock = F.clock + 301
end
M = M2

print("=== a shift ends ===")
local ann = M.login("ann", 2, "screen 4")
root = M.login("root", 3)
root.run("enroll ann role=manage", { "seven-pears", "seven-pears" })
ann.run("sign-on", { "seven-pears" })
M.pass(600)
test("while it is used it goes on", ann.call("log") == true)
M.pass(600)
test("...from the last use", ann.call("log") == true)
M.pass(960)
test("15 minutes without use end it", ann.call("log") == false)
test("...and the log says why", (function()
  for _, x in ipairs(M.log()) do if x.verb == "sign-off" and x.who == "ann" and x.what:find("not used", 1, true) then return true end end
end)() == true)
ann.run("sign-on", { "seven-pears" })
M.dead[ann.token] = true
M.pass(11)
test("logging out of TOS ends it", next(M.core._internal.shifts()) == nil and M.last().what:find("TOS session ended", 1, true) ~= nil)
M.dead = {}
ann.run("sign-on", { "seven-pears" })
M.core.stop()
M = F.service({ disk = M.disk, fs = M.fs })
test("a restart ends every shift", M.login("ann", 2).call("log") == false)
ann = M.login("ann", 2, "screen 4")
root = M.login("root", 3)
ann.run("sign-on", { "seven-pears" })
root.run("remove ann")
test("taking somebody off the roster ends theirs at once", ann.call("log") == false)
out, code = ann.run("sign-on", { "seven-pears" })
test("...and they cannot come back", code == 1, out)

print("=== roles and tiers ===")
root.run("enroll ann role=manage", { "seven-pears", "seven-pears" })
ann.run("sign-on", { "seven-pears" })
out, code = ann.run("people")
test("manage reads the roster", code == 0 and has(out, "Bob"), out)
out, code = ann.run("enroll carl", { "seven-pears", "seven-pears" })
test("...but only root changes it", code == 1 and has(out, "Only root"), out)
ann.tier = 1
test("a role gives nothing the account has not", ann.call("people") == false)
ann.tier = 2
-- A shift left open at a seat is not leave to take it over for good.
out, code = ann.run("code", { "wrong-plum", "eight-plums", "eight-plums" })
test("changing a code takes the one you have", code == 1 and has(out, "not the code you have now"), out)
test("...the log has the try", M.last().verb == "code" and M.last().answer == "refused", M.last().what)
out, code = ann.run("code", { "", "eight-plums", "eight-plums" })
test("...nothing typed is not it", code == 1 and not has(out, "was changed"), out)
for _ = 1, 3 do out = ann.run("code", { "wrong-plum", "eight-plums", "eight-plums" }) end
test("...and guessing it gets slower, as signing on does", has(out, "Try again in"), out)
F.clock = F.clock + 400
out = ann.run("code", { "seven-pears", "eight-plums", "eight-plums" })
test("a person changes their own code", has(out, "was changed"), out)
ann.run("sign-off")
out, code = ann.run("sign-on", { "seven-pears" })
test("the old one is done with", code == 1)
F.clock = F.clock + 400
out, code = ann.run("sign-on", { "eight-plums" })
test("the new one works", code == 0, out)
out = ann.run("log 5")
test("root has no name on the roster, and its lines are found by its account", has(ann.run("log root"), "account root: enroll"),
  ann.run("log root"))
test("the log reads in lines that fit", (function()
  for l in out:gmatch("[^\n]+") do if #l > 50 then return false, l end end
  return has(out, "ann")
end)())
out = ann.run("log check")
test("the log checks from the command", has(out, "The log is whole"), out)
for i = 1, 200 do ann.call("nonsense" .. i) ; M.login("x", 2).call("log") end
test("a call that does not exist is refused", ann.call("nonsense") == false)

print("=== root changes somebody's code ===")
local ann2 = M.login("ann", 2, "screen 8")
ann2.run("sign-on", { "eight-plums" })
test("(two shifts of one person)", ann.call("log") == true and ann2.call("log") == true)
root.run("enroll ann role=work", { "" })
test("a new role ends no shift", ann.call("log") == true)
root.run("enroll ann role=manage", { "ten-cherries", "ten-cherries" })
test("a new code ends the shifts begun with the old one", ann.call("log") == false and ann2.call("log") == false)
test("...and the log says why", (function()
  for _, l in ipairs(M.log()) do if l.verb == "sign-off" and l.who == "ann" and has(l.what, "root changed") then return true end end
end)() == true)
root.run("enroll ann", { "eight-plums", "eight-plums" })
ann.run("sign-on", { "eight-plums" })

print("=== the same refusal over and over ===")
local x = M.login("bob", 2, "screen 7")
before = M.core._internal.ctx().J.last()
for _ = 1, 50 do x.call("people") end
test("is one line, so it cannot push the rest out", M.core._internal.ctx().J.last() == before + 1)
F.clock = F.clock + 61
x.call("people")
test("...and the next one says how many", M.last().what:find("49 more", 1, true) ~= nil, M.last().what)

print("=== cards ===")
-- The real tape-authenticator makes them, as it does on the machine.
local function makeCard(label, secret)
  local drive = F.drive("")
  local comp = F.components({ d1 = drive })
  local env = setmetatable({
    require = function(m)
      if m == "component" then return setmetatable({ tape_drive = drive.proxy }, { __index = comp }) end
      if m == "computer" then return F.computer end
      return require(m)
    end,
    crypto = { hmac = F.crypto.hmac, ctEquals = F.crypto.ctEquals, secret = function() return secret end },
  }, { __index = _G })
  local mod
  for _, p in ipairs({ "modules/tape-authenticator/init.lua" }) do
    mod = assert(loadfile(p, "t", env))()
  end
  local said = {}
  mod.commands["tape-auth"]({ "init", label }, function(l) said[#said + 1] = tostring(l) end)
  drive.pos = 0
  return drive, table.concat(said, "\n")
end
local SECRET = ("k"):rep(32)
M.disk.put("/var/pkg/secrets/tape-authenticator", SECRET)
local okMake, drive, said = pcall(makeCard, "Bob's card", SECRET)
test("tape-authenticator made a card", okMake and drive.data:sub(1, 6) == "TAUTH2", okMake and said or drive)
if okMake and drive.data:sub(1, 6) == "TAUTH2" then
  M.core.stop()
  local slot = {}
  M = F.service({ disk = M.disk, fs = M.fs, drives = slot })
  root, bob = M.login("root", 3), M.login("bob", 2)
  out, code = root.run("enroll Bob card", { "" })
  test("no card in the drive", code == 1 and has(out, "No card made on this machine"), out)
  slot.d1 = drive
  drive.pos = 100
  out, code = root.run("enroll Bob card", { "" })
  test("the card is bound", code == 0 and has(out, "Bob's card"), out)
  test("...and the tape is where it was", drive.pos == 100, drive.pos)
  out, code = bob.run("sign-on", { "" })
  test("signing on with the card and no code", code == 0 and has(out, "by card"), out)
  test("the log says card", M.last().shown == "card")
  bob.run("sign-off")
  out, code = bob.run("sign-on", { "apples-and" })
  test("with both", code == 0 and M.last().shown == "code+card", out)
  bob.run("sign-off")
  out, code = bob.run("sign-on", { "not-the-code" })
  test("a wrong code is not made good by the card", code == 1, out)
  -- Another machine's card with the same label, and a changed one.
  slot.d1 = makeCard("Bob's card", ("z"):rep(32))
  out, code = bob.run("sign-on", { "" })
  test("a card made elsewhere is refused", code == 1 and has(out, "do not go together"), out)
  slot.d1 = makeCard("Bob's card", SECRET)
  slot.d1.data = slot.d1.data:gsub("Bob's", "Ann's")
  out, code = bob.run("sign-on ann", { "" })
  test("a card whose label was changed is refused", code == 1, out)
  slot.d1 = drive
  F.clock = F.clock + 400
  M.core.stop()
  M = F.service({ disk = M.disk, fs = M.fs, drives = slot, cfg = { needs = "tape" } })
  bob, ann, root = M.login("bob", 2), M.login("ann", 2, "screen 4"), M.login("root", 3)
  out, code = ann.run("sign-on", { "eight-plums" })
  test("needs = tape: a code alone is not enough", code == 1, out)
  out, code = bob.run("sign-on", { "" })
  test("...a card is", code == 0, out)
  bob.run("sign-off")
  out, code = root.run("enroll Bob needs=code", { "" })
  test("asking one person for more adds to it", code == 0 and has(out, "code and card"), out)
  out, code = bob.run("sign-on", { "" })
  test("...so the card alone no longer does", code == 1, out)
  out, code = bob.run("sign-on", { "apples-and" })
  test("...and both do", code == 0, out)
  -- The wait is for guessers: a bound card is not a guess.
  root.run("enroll Bob needs=either", { "" })
  bob.run("sign-off")
  local z = M.login("mallory", 2, "screen 9")
  slot.d1 = nil
  for i = 1, 6 do z.run("sign-on Bob", { "guess-" .. i }); F.clock = F.clock + 1 end
  out = bob.run("sign-on", { "apples-and" })
  test("somebody guessing at a name makes its code wait", has(out, "Try again in"), out)
  slot.d1 = drive
  out, code = bob.run("sign-on", { "" })
  test("...but not its card", code == 0, out)
  drive.state = "PLAYING"
  bob.run("sign-off")
  drive.pos = 5000
  bob.run("sign-on", { "" })
  test("a tape that is playing is left alone", drive.pos == 5000)
  drive.state = "STOPPED"
  F.clock = F.clock + 400

  print("=== a card that is lost ===")
  out, code = bob.run("sign-on", { "" })
  test("(somebody has it, and is in)", code == 0, out)
  out, code = root.run("enroll Bob card=off", { "" })
  test("root takes it off", code == 0 and has(out, "has no card now"), out)
  test("...the log says so", (function()
    for _, l in ipairs(M.log()) do if l.verb == "change" and has(l.what, "card taken off") then return true end end
  end)() == true)
  test("...the shift it began is over", bob.call("log") == false)
  out, code = bob.run("sign-on", { "" })
  test("...and it lets nobody in again", code == 1, out)
  out = root.run("people")
  test("...the roster says that Bob cannot sign on now", has(out, "cannot sign on"), out)
  M.core.stop()
  M = F.service({ disk = M.disk, fs = M.fs, drives = slot, cfg = { needs = "either" } })
  bob, ann, root = M.login("bob", 2), M.login("ann", 2, "screen 4"), M.login("root", 3)
  F.clock = F.clock + 400
  test("...nor after a restart", select(2, bob.run("sign-on", { "" })) == 1)
  slot.d1 = nil
  F.clock = F.clock + 400
  out, code = bob.run("sign-on", { "apples-and" })
  test("the code still does, where a code is enough", code == 0, out)
  out, code = root.run("enroll Bob card=off", { "" })
  test("who has none has none to take", code == 1 and has(out, "has no card"), out)
  slot.d1 = drive
  root.run("enroll cody card", { "" })
  out, code = root.run("enroll cody card=off", { "" })
  test("somebody with only a card is out until they get another, and root is told", code == 0 and has(out, "cannot sign on until"), out)
  out, code = root.run("enroll cody card=maybe", { "" })
  test("card=anything else is no option", code == 1 and has(out, "card=off"), out)
  root.run("enroll cody card", { "" })
  local cody = M.login("cody", 2, "screen 5")
  cody.run("sign-on", { "" })
  slot.d1 = nil
  out, code = cody.run("code", { "", "ten-lemons", "ten-lemons" })
  test("who has only a card sets a code with the card in the drive", code == 1 and has(out, "your card"), out)
  slot.d1 = drive
  out, code = cody.run("code", { "", "ten-lemons", "ten-lemons" })
  test("...and then can", code == 0 and has(out, "was changed"), out)
end

print("=== what goes wrong on the disk ===")
M.core.stop()
M.disk.files["/var/foreman/people.dat"] = "return { people = function() end }"
M = F.service({ disk = M.disk, fs = M.fs })
test("a damaged roster lets nobody on, and is kept", M.started and M.login("ann", 2).run("sign-on", { "eight-plums" }) ~= nil
  and M.disk.files["/var/foreman/people.dat.bad"] ~= nil)
local used = 0
for _, v in pairs(M.disk.files) do used = used + #v end
M.disk.capacity = used + 100
root = M.login("root", 3)
out, code = root.run("enroll dora", { "nine-quinces", "nine-quinces" })
test("nothing is changed that cannot be written down", code == 1 and has(out, "the log cannot be written"), out)

F.done()
