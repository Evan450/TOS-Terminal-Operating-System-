-- SPDX-License-Identifier: GPL-3.0-or-later
-- Copyright (C) 2026 Discover! Interactive
-- ╔══════════════════════════════════════════════════════════════╗
-- ║  Regression Test: a key typed while the kernel waits is kept    ║
-- ║                                                                ║
-- ║  A service that checks who is asking (net.verifyPeer, in the    ║
-- ║  file sharing, remote shell and reactor handlers) waits inside  ║
-- ║  a listener, with the kernel loop stopped underneath it. The    ║
-- ║  wait pumps event.pull and threw away what came back, so what   ║
-- ║  was typed meanwhile reached nobody. On the headless machines a ║
-- ║  password typed as the cluster Master came back lost all but    ║
-- ║  its first letter.                                              ║
-- ║  The REAL event.lua, process.lua and net.waitFor; the kernel    ║
-- ║  loop is init.lua's two lines, and the last check looks there.  ║
-- ╚══════════════════════════════════════════════════════════════╝
-- Run: lua usr/lib/tests/test_keys_during_kernel_wait.lua   (from TOS-Dev)

local passed, failed = 0, 0
local function test(name, cond, detail)
  if cond then passed = passed + 1; print("  PASS: " .. name)
  else
    failed = failed + 1
    print("  FAIL: " .. name .. (detail ~= nil and ("  (" .. tostring(detail) .. ")") or ""))
  end
end

local function readSrc(path)
  local h = assert(io.open(path, "rb"))
  local s = h:read("*a"); h:close()
  return (s:gsub("\r\n", "\n"))
end

local clock, machine = 0, {}
local computer = {
  uptime = function() return clock end,
  freeMemory = function() return 1e6 end,
  -- Every pull takes a moment; an empty one takes its whole timeout.
  pullSignal = function(t)
    local s = table.remove(machine, 1)
    if s then clock = clock + 0.01; return table.unpack(s) end
    clock = clock + (t or 0.5)
  end,
}
computer.pushSignal = function(...) machine[#machine + 1] = { ... } end
package.loaded["computer"] = computer

local event = assert(load(readSrc("tos/kernel/event.lua"), "=event.lua"))()
package.loaded["kernel.event"] = event
local proc = assert(load(readSrc("tos/kernel/process.lua"), "=process.lua"))()
package.loaded["kernel.process"] = proc

local src = readSrc("tos/kernel/net/init.lua")
local helper = src:match("\n(local function inProcess%(%).-\nend)\n") or ""
local body = assert(src:match("\n(function net%.waitFor%(predicate, timeout%).-\nend)\n"), "net.waitFor")
local net = assert(load("local net = {}\n" .. helper .. "\n" .. body .. "\nreturn net", "=waitFor", "t",
  { computer = computer, event = event, coroutine = coroutine, package = package, type = type, table = table }))()

-- The seat's program, and one behind it.
local typed, heard = {}, {}
local shell = proc.spawn("shell", function()
  while true do
    local s, _, char = coroutine.yield()
    if s == "key_down" then typed[#typed + 1] = string.char(char)
    elseif s then heard[#heard + 1] = s end
  end
end)
proc.setForeground(shell, nil, { kernel = true })

local ended = false
local function loop(n)
  for _ = 1, n do
    local signal = event.takeKept and event.takeKept() or table.pack(event.pull(proc.hasQueued() and 0 or 0.1))
    if signal[1] == "tos_shutdown" then ended = true end
    proc.tick(signal.n > 0 and signal or nil)
  end
end
local function key(c) machine[#machine + 1] = { "key_down", "kbd", c:byte(), 0 } end
local function keys(s) for c in s:gmatch(".") do key(c) end end

-- verifyPeer's shape: a request arrives, and its handler asks for a proof
-- and waits for it.
local answered, listened = false, 0
event.on("modem_message", function(_, what)
  if what == "request" then net.waitFor(function() return answered end, 5)
  elseif what == "proof" then answered = true end
end)
event.on("key_down", function() listened = listened + 1 end)

print("=== the answer comes while somebody types ===")
loop(2)
keys("he")
machine[#machine + 1] = { "modem_message", "request" }
keys("adle")
machine[#machine + 1] = { "component_added", "addr", "tape_drive" }
machine[#machine + 1] = { "modem_message", "proof" }
keys("ss1")
loop(20)
test("the wait saw its answer", answered)
test("every key reached the program, in order", table.concat(typed) == "headless1", table.concat(typed))
test("...and each reached a listener once", listened == 9, listened)
local n = 0
for _, s in ipairs(heard) do if s == "component_added" then n = n + 1 end end
test("...so did a disk or drive put in meanwhile, once", n == 1, table.concat(heard, " "))

print()
print("=== the answer never comes ===")
typed, answered = {}, false
machine[#machine + 1] = { "modem_message", "request" }
keys("rbmk scram")
loop(20)
test("what was typed is there when the wait gives up", table.concat(typed) == "rbmk scram", table.concat(typed))
machine[#machine + 1] = { "modem_message", "request" }
machine[#machine + 1] = { "tos_shutdown" }
loop(5)
test("a shutdown asked for meanwhile happens", ended)

print()
print("=== a kernel sleep ===")
typed = {}
event.timer(0, function() proc.sleep(1) end)
keys("ab")
loop(8)
test("keeps them too", table.concat(typed) == "ab", table.concat(typed))

print()
print("=== a command that waits on the network ===")
--! `net scan` waits in the shell's own process, and took the keys itself:
--! `net trust 1 full`, typed while it listened, ran as ` 1 full`.
do
  local got, scanned = {}, false
  local seat = proc.spawn("shell2", function()
    coroutine.yield()
    net.waitFor(function() return false end, 3)
    scanned = true
    while true do
      local s, _, char = coroutine.yield()
      if s == "key_down" then got[#got + 1] = string.char(char)
      elseif s == "clipboard" then got[#got + 1] = "<" .. char .. ">" end
    end
  end)
  proc.setForeground(seat, nil, { kernel = true })
  loop(3)
  keys("net tru")
  machine[#machine + 1] = { "clipboard", "kbd", "st 1" }
  loop(12)
  test("(it is still waiting)", not scanned)
  keys(" fu")
  while not scanned do loop(1); if clock > 1000 then break end end
  keys("ll")
  loop(30)
  test("what was typed meanwhile is there afterwards, in order",
    table.concat(got) == "net tru<st 1> full", table.concat(got))
  got, scanned = {}, false
  proc.kill(seat, { kernel = true })
  proc.setForeground(shell, nil, { kernel = true })
end

print()
print("=== how much is kept ===")
typed, answered = {}, false
machine[#machine + 1] = { "modem_message", "request" }
for _ = 1, 400 do machine[#machine + 1] = { "modem_message", "noise", ("x"):rep(4000) } end
keys("still here")
heard = {}
loop(20)
test("the network's traffic is not: its listeners have had it, and it can be large",
  table.concat(typed) == "still here", table.concat(typed))
typed = {}
machine[#machine + 1] = { "modem_message", "request" }
for _ = 1, 480 do key("k") end                    -- more than fits, inside one wait
machine[#machine + 1] = { "modem_message", "proof" }
loop(700)
test("a flood of keys is bounded", #typed == 256, #typed)

print()
print("=== handing them out while a program works ===")
do
  -- OpenComputers stops a machine that has not pulled for 5 seconds.
  typed, heard, answered = {}, {}, false
  local ticks, last, longest = 0, nil, 0
  local pull = computer.pullSignal
  computer.pullSignal = function(t)
    if last then longest = math.max(longest, clock - last) end
    local s = table.pack(pull(t))
    last = clock
    return table.unpack(s, 1, s.n)
  end
  event.interval(0.5, function() ticks = ticks + 1 end)
  local worker = proc.spawn("worker", function()
    for _ = 1, 400 do clock = clock + 0.05; proc.yieldCooperative() end
  end)
  machine[#machine + 1] = { "modem_message", "request" }
  for _ = 1, 150 do key("k") end
  machine[#machine + 1] = { "modem_message", "proof" }
  key("a"); key("b")
  machine[#machine + 1] = { "modem_message", "hello" }
  loop(12)                                         -- the wait, and the first of them
  last, longest, ticks = clock, 0, 0
  loop(120)                                        -- the middle: 6 s of work
  longest = math.max(longest, clock - last)
  test("the host is given its turn all the time", longest < 1, longest .. " s without one")
  test("...and timers run", ticks >= 8, ticks)
  loop(60)
  test("every key is there, those of meanwhile behind the others",
    table.concat(typed) == ("k"):rep(150) .. "ab", #typed .. " " .. table.concat(typed):sub(-4))
  n = 0
  for _, s in ipairs(heard) do if s == "modem_message" then n = n + 1 end end
  test("...and no packet is lost to the programs", n == 2, n)
  proc.kill(worker, { kernel = true })
  computer.pullSignal = pull
end

print()
do
  local init = readSrc("tos/kernel/init.lua")
  n = 0
  for _ in init:gmatch("local signal = event%.takeKept%(%) or table%.pack%(event%.pull%(") do n = n + 1 end
  test("the screen loop and the headless loop both hand them out", n == 2, n)
end

print()
print(string.format("Results: %d passed, %d failed", passed, failed))
if failed > 0 then print("*** TESTS FAILED ***"); os.exit(1) end
print("All tests passed.")
