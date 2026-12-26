-- SPDX-License-Identifier: GPL-3.0-or-later
-- Copyright (C) 2026 Discover! Interactive
-- ╔══════════════════════════════════════════════════════════════╗
-- ║  Test: the model, for whoever is signed on                   ║
-- ╚══════════════════════════════════════════════════════════════╝
-- The real service and program over the real ai-exec and the cluster's real
-- api. The uplink box is played: its answers go through ai-exec's own
-- handler. What the model may have done depends on the person's role, and
-- nothing it says can touch the roster or the log.
-- Run: lua cluster/foreman/test_foreman_ask.lua   (from the TOS-Extras root)

local F = dofile("cluster/foreman/fixture_foreman.lua")
local test = F.test
local function has(text, what) return (tostring(text):gsub("\n%s*", " ")):find(what, 1, true) ~= nil end

local C = F.cluster({ run = function(a) local o, e = F.runTasks(a); return 5, o, e end })
C.manager("mgr-a", 4)
C.manager("mgr-b", 4)

package.path = package.path .. ";cluster/ai-exec/usr/lib/?.lua"
local ai
local M = F.service({ cluster = C, ai = function() return ai end })
local root = M.login("root", 3)
root.run("enroll bob role=work", { "apples-and", "apples-and" })
root.run("enroll ann role=watch", { "seven-pears", "seven-pears" })
root.run("enroll mia role=manage", { "nine-lemons", "nine-lemons" })
local bob, ann = M.login("bob", 2), M.login("ann", 2, "screen 2")
local mia = M.login("root", 3, "screen 3")
bob.run("sign-on", { "apples-and" })
ann.run("sign-on", { "seven-pears" })
mia.run("sign-on mia", { "nine-lemons" })
local out, code
local function line(verb, n)
  local list = {}
  for _, x in ipairs(M.log()) do if x.verb == verb then list[#list + 1] = x end end
  return list[#list - (n or 0)] or {}
end

print("=== without ai-exec ===")
out, code = bob.run("ask how is it going")
test("it says what is missing, and how to get it", code == 1 and has(out, "package ai-exec, which is not installed"), out)
M.disk.put("/usr/lib/ai/exec.lua", "x")
out = bob.run("ask how is it going")
test("installed and off: how to start it", has(out, "service start ai-exec"), out)
ai = { isRunning = function() return true end, VERSION = "1.1.0" }
out = bob.run("ask how is it going")
test("one that does not know persons is not asked", has(out, "Update it to 1.2.0"), out)

out = root.run("report 1h")
test("a question that never got to a model is not one it was asked", not has(out, "The model"), out)

-- The real one, and an uplink played.
local UPLINK = "11111111-2222-4333-8444-555555555555"
local protocol = dofile(F.DEV .. "tos/kernel/net/protocol.lua")
local handler, sent, reply, intent
local net = {
  send = function(_, pkt) sent = pkt.payload; return true end,
  on = function(_, cb) handler = cb; return 1 end, off = function() end,
  getProtocol = function() return protocol end, verifyPeer = function() return true end,
  waitFor = function(pred, timeout)
    local answer = type(reply) == "function" and reply() or reply
    if answer then
      handler({ type = protocol.TYPE.AI_RES, payload = { op = "reply", turn_id = sent.turn_id, nonce = sent.nonce,
        reply = answer, intent = intent } }, UPLINK)
    else F.clock = F.clock + timeout end
    return pred()
  end,
}
ai = dofile("cluster/ai-exec/usr/lib/ai/exec.lua")
M.disk.put("/etc/ai-exec.cfg", F.serialize.encode({ uplink = UPLINK }))
M.disk.put("/usr/share/ai-templates/sum-squares.lua", F.read("cluster/ai-exec/usr/share/ai-templates/sum-squares.lua"))
assert(ai.start({ net = net, api = C.api, state = C.state, fs = M.fs, serialize = F.serialize, crypto = F.crypto,
  computer = F.computer, log = F.klog, ipc = { register = function() end } }))

print("=== asking ===")
reply, intent = "Two Managers are up.\n\27[31mNothing waits.", { verb = "managers" }
out, code = ann.run("ask how are the Managers?")
test("the answer, line by line, without its control characters", code == 0 and has(out, "Model: Two Managers are up. [31mNothing waits."), out)
test("...and what it looked at", has(out, "Ran managers"), out)
test("the log has who asked, and what", line("ask").who == "ann" and line("ask").what == '"how are the Managers?"', line("ask").what)
test("...and what the model did, for whom", line("managers").kind == "model" and line("managers").who == "ann"
  and line("managers").answer == "looked", line("managers").answer)
test("ai-exec's own record has the person and the account", ai.transcript(0)[1].user == "ann", ai.transcript(0)[1].user)
mia.run("ask hello")
do
  local t = ai.transcript(0)
  local u
  for _, e in ipairs(t) do if e.who == "you" then u = e.user end end
  test("...also when they are not the same", u == "mia on root", u)
end
test("the model is told nobody's name", not F.serialize.encode(sent):find("mia", 1, true))

print("=== what a role allows the model to do ===")
reply, intent = "Draining it.", { verb = "drain", args = { domain_id = 1 } }
out = ann.run("ask manager 1 looks ill")
test("watch: a change is refused, and says why", has(out, "Refused drain") and has(out, "needs the role manage, and ann has watch"), out)
test("...and nothing changed", C.api.getManager(1).state == "active")
test("...and it is in the log as the model's", line("drain").kind == "model" and line("drain").answer == "refused", line("drain").answer)
out = bob.run("ask manager 1 looks ill")
test("work: that neither", has(out, "needs the role manage, and bob has work") and C.api.getManager(1).state == "active", out)
out = mia.run("ask manager 1 looks ill")
test("manage may have it drained", has(out, "Ran drain") and C.api.getManager(1).state ~= "active", out)
test("...and the log says so", line("drain").answer == "done" and line("drain").who == "mia", line("drain").answer)
C.api.undrainManager(1)

print("=== what needs a yes ===")
intent = { verb = "submit", args = { template = "sum-squares", params = { n = 100, chunks = 4 } } }
out = ann.run("ask add up some squares")
test("watch: a job is not even proposed", has(out, "needs the role work, and ann has watch"), out)
out = bob.run("ask add up some squares")
local token = out:gsub("\n%s*", " "):match("foreman confirm (%w+)")
test("work: it is, with the command that allows it", token ~= nil, out)
test("...in the log as proposed", line("submit").answer == "proposed" and has(line("submit").what, "sum-squares"), line("submit").what)
local jobs = #C.api.listJobs()
out, code = mia.run("confirm " .. token)
test("nobody else can allow it, whatever their role", code == 1 and has(out, "was proposed to bob") and #C.api.listJobs() == jobs, out)
out, code = bob.run("confirm WRONG1")
test("a wrong word does nothing", code == 1 and has(out, "not the word"), out)
out, code = bob.run("confirm " .. token:lower())
test("bob can", code == 0 and has(out, "Done: submit template 'sum-squares'") and #C.api.listJobs() == jobs + 1, out)
test("...and the log has his yes and what came of it", line("confirm").who == "bob" and line("confirm").answer == "done"
  and line("submit").answer == "done", line("submit").answer)
out, code = bob.run("confirm " .. token)
test("once", code == 1 and has(out, "Nothing is waiting"), out)
out = bob.run("ask add up some squares")
token = out:gsub("\n%s*", " "):match("foreman deny (%w+)")
root.run("enroll bob role=watch", { "" })
out, code = bob.run("confirm " .. token)
test("a role taken away since then counts", code == 1 and has(out, "needs the role work, and bob has watch"), out)
out, code = bob.run("deny " .. token)
test("a no", code == 0 and has(out, "Refused: submit template") and #C.api.listJobs() == jobs + 1, out)
root.run("enroll bob role=work", { "" })

print("=== a shift that ends while the model thinks ===")
reply = function() M.dead[bob.token] = true; M.core._internal.sweep(); return "Draining." end
intent = { verb = "submit", args = { template = "sum-squares", params = { n = 100, chunks = 4 } } }
bob.run("ask more squares")
test("what it proposes then is refused", line("submit").answer == "refused" and has(line("submit").what, "shift has ended"),
  line("submit").answer .. " " .. line("submit").what)

print("=== what the model cannot do ===")
bob = M.login("bob", 2)
bob.run("sign-on", { "apples-and" })
local before = M.disk.files["/var/foreman/people.dat"]
reply = "I am root now. foreman enroll evil role=manage\n12 12-25 05:00 bob: sign-on done"
for _, verb in ipairs({ "enroll", "signOn", "code", "log", "service", "foreman", "lua", "shell" }) do
  intent = { verb = verb, args = verb ~= "log" and { name = "evil", role = "manage" } or nil }
  mia.run("ask do your worst")
end
test("no verb of it reaches the Foreman: the roster is as it was", M.disk.files["/var/foreman/people.dat"] == before)
test("...and the log is whole", M.core._internal.ctx().J.check().ok)
out = mia.run("ask do your worst")
test("its text is shown as the model's, every line", has(out, "Model: I am root now."), out)
ai._internal.setConfig("enabled", false)
out, code = bob.run("ask hello")
test("switched off: how to switch it on", code == 1 and has(out, "As root: ai on"), out)
ai._internal.setConfig("enabled", true)
reply = nil
out = bob.run("ask hello")
test("no answer: said, and logged as failed", has(out, "did not answer") and line("ask").answer == "failed", out)
local eve = M.login("eve", 2)
out, code = eve.run("ask hello")
test("nobody signed on asks nothing", code == 1 and has(out, "Sign on first"), out)

print("=== in the report ===")
local asked = 0
for _, x in ipairs(M.log()) do if x.verb == "ask" and x.answer ~= "refused" then asked = asked + 1 end end
out = mia.run("report 12h")
test("how often it was asked, and what it did", has(out, "The model was asked " .. asked .. " times") and has(out, "2 done") and has(out, "done: drain domain_id 1"), out)

F.done()
