-- SPDX-License-Identifier: GPL-3.0-or-later
-- Copyright (C) 2026 Discover! Interactive
-- ╔══════════════════════════════════════════════════════════════════╗
-- ║  Regression Test: a shell that ran out of memory gives the login    ║
-- ║  screen back                                                       ║
-- ║                                                                    ║
-- ║  The kernel starts the login again when the last process dies, if  ║
-- ║  64 KB are free "after GC". OpenComputers gives no collectgarbage,  ║
-- ║  so there was no GC: the dead shell's megabyte was still counted   ║
-- ║  as used, 56 KB looked free, and the machine went to the emergency  ║
-- ║  shell. Seen on the headless machine after an editor ran out of    ║
-- ║  memory. And 670 KB of that shell was not garbage: the command     ║
-- ║  module still held it. (The clipboard: test_clipboard.lua.)        ║
-- ║  The kernel's own forceGC with the REAL hal.lua, event.lua and     ║
-- ║  process.lua, on a machine that collects when memory runs out.     ║
-- ╚══════════════════════════════════════════════════════════════════╝
-- Run: lua usr/lib/tests/test_crash_recovers_login.lua   (from TOS-Dev)

local passed, failed = 0, 0
local function test(name, cond, detail)
  if cond then passed = passed + 1; print("  PASS: " .. name)
  else failed = failed + 1; print("  FAIL: " .. name .. (detail ~= nil and ("  (" .. tostring(detail) .. ")") or "")) end
end
local function readSrc(path)
  local h = assert(io.open(path, "rb"))
  local s = h:read("*a"); h:close()
  return (s:gsub("\r\n", "\n"))
end

local clock, machine, resumes, garbage = 0, {}, 0, 1000
local computer = {
  uptime = function() return clock end,
  freeMemory = function() return (1056 - garbage) * 1024 end,
  totalMemory = function() return 2048 * 1024 end,
  pullSignal = function(t)
    resumes = resumes + 1
    if resumes % 10 == 0 then garbage = 0 end
    local s = table.remove(machine, 1)
    if s then return table.unpack(s) end
    clock = clock + (t or 0.5)
  end,
  getDeviceInfo = function() return {} end,
}
package.loaded["computer"] = computer
package.loaded["component"] = { list = function() return function() end end, type = function() end,
  proxy = function() end, invoke = function() end, isAvailable = function() return false end }
-- As on OpenComputers, for what runs below.
local realGC, realLoad = collectgarbage, load
_G.collectgarbage = nil
_G.load = function(src, name, ...)
  if name ~= "=collect" then return realLoad(src, name, ...) end
  return function() garbage = 0; error("not enough memory", 0) end
end

local event = assert(load(readSrc("tos/kernel/event.lua"), "=event.lua"))()
package.loaded["kernel.event"] = event
local proc = assert(load(readSrc("tos/kernel/process.lua"), "=process.lua"))()
package.loaded["kernel.process"] = proc
local hal = assert(load(readSrc("tos/kernel/hal.lua"), "=hal.lua"))()

local src = readSrc("tos/kernel/init.lua")
local body = src:match("\n(  local function forceGC%(.-%).-\n  end)\n")
test("forceGC can be lifted out of the kernel", body ~= nil)
local forceGC = assert(load("local hal, event, computer = ...\n" .. (body or "local function forceGC() end")
  .. "\nreturn forceGC", "=forceGC"))(hal, event, computer)

print("=== what the dead shell held is let go ===")
do
  local gc = realGC
  _G.collectgarbage = gc
  local saved = {}
  for k, v in pairs(package.loaded) do saved[k] = v end
  local here = ((arg and arg[0]) or ""):gsub("[^/\\]*$", "")
  local bench = dofile(here .. "fixture_shell.lua")
  local function ends(how)
    local b = bench.new({ ui = "panels", user = "adam", put = { ["/home/adam/n.txt"] = "a\nb\n" } })
    b.cmd("edit n.txt")
    local held = setmetatable({ S = b.S, tab = b.S.tabs[b.S.activeTab], text = b.S.tabs[b.S.activeTab].lines },
      { __mode = "v" })
    test("(an editor is open)", held.tab and held.tab.type == "edit")
    local dropped = false
    b.S.sudoDrop = function() dropped = true end
    local ok, err = how(b)
    b.S, b.co = nil, nil          -- the bench's own hold on it
    gc(); gc()
    return held, ok, err, dropped
  end
  local held, ok, err, dropped = ends(function(b)
    b.S.tabs[b.S.activeTab].lines = nil
    return pcall(b.key, "down")
  end)
  test("the shell crashed, and the error is the first one", not ok and tostring(err):find("nil value", 1, true) ~= nil, err)
  test("its state and its tabs can be collected", held.S == nil and held.tab == nil and held.text == nil)
  test("and a sudo that was still on is dropped", dropped)

  -- The other way out: `cli` in the full interface, then `exit`.
  held = ends(function(b)
    b.cmd("cli")
    pcall(b.cmd, "exit")
    return coroutine.status(b.co) == "dead"
  end)
  test("nor does the full interface stay after `cli` and `exit`", held.S == nil and held.tab == nil and held.text == nil)
  for k in pairs(package.loaded) do if saved[k] == nil then package.loaded[k] = nil end end
  for k, v in pairs(saved) do package.loaded[k] = v end
  _G.collectgarbage = nil
end

print("=== how often ===")
do
  local fn = src:match("\n(local function loginAgain%(.-%).-\nend)\n")
  local again = fn and assert(load(fn .. "\nreturn loginAgain", "=loginAgain"))() or function() end
  local K = 1024
  local noRoom = "Out of memory loading 'shell.panels.commands' (/tos/shell/panels/commands.lua): not enough memory"
  test("a crash: the login, three times", again(1, "attempt to index a nil value", 200 * K)
    and again(3, "attempt to index a nil value", 200 * K) and not again(4, "attempt to index a nil value", 200 * K))
  -- 768 KB: a login, "Shell crashed", a login... four times over.
  test("a shell that does not fit: once", again(1, noRoom, 131 * K) and not again(2, noRoom, 131 * K))
  test("not with less than the login takes", again(1, nil, 63 * K) == false)
end

print("=== in the kernel loop, with no process left ===")
machine = { { "key_down", "kb", 120, 45, "p" }, { "modem_message", "a", "b", 1, 0, "x" } }
local heard = 0
event.on("key_down", function() heard = heard + 1 end)
garbage = 1000
forceGC()
test("the dead shell's memory is back when the kernel looks", computer.freeMemory() >= 64 * 1024,
  computer.freeMemory() // 1024 .. " KB")
test("a key pressed meanwhile still waits for the login", #machine == 2 and heard == 0, #machine)
machine = {}

print("=== in a process, before it loads the shell ===")
garbage, resumes = 1000, 0
local got
proc.spawn("login", function() forceGC(); got = computer.freeMemory() end)
proc.tick(nil)
test("it has it back at once", got and got >= 1000 * 1024, got and got // 1024 .. " KB")
garbage, got = 5, nil
proc.spawn("login", function() forceGC(1024 * 1024); got = garbage end)
proc.tick(nil)
test("with room enough it does not collect", got == 5, got)

print("=== which login a machine starts with ===")
--! A 2 MB machine with 1.4 MB really free read 29 KB when it got this far, on
--! every boot of one configuration, and asked for root's password under "Low
--! memory mode": nobody else could log in. (Headless machine, 2026-12-25.)
do
  local first = src:match("\n(  local freeMem = [^\n]*)") or ""
  local decide = src:match("\n(  local useMinimalAuth = false\n.-\n  end)\n")
  test("the choice can be lifted out of the kernel", decide ~= nil)
  local function minimal(junk, all)
    resumes, garbage = 0, junk
    local machine2 = computer
    computer.freeMemory = function() return (all - garbage) * 1024 end
    local force = assert(load("local hal, event, computer = ...\n" .. (body or "") .. "\nreturn forceGC"))(
      hal, event, machine2)
    return assert(load("local forceGC, computer, log, require, loginScreen = ...\n" .. first .. "\n"
      .. tostring(decide) .. "\nreturn useMinimalAuth", "=decide"))(
      force, machine2, { warn = function() end }, function() return {} end)
  end
  test("the boot's garbage does not lock everybody but root out", minimal(1420, 1449) == false)
  test("nor when just over the line is free", minimal(1410, 1449) == false)
  test("a machine that really has no room still gets the small one", minimal(0, 20) == true)
end

print()
print(string.format("Results: %d passed, %d failed", passed, failed))
if failed > 0 then print("*** TESTS FAILED ***"); os.exit(1)
else print("All tests passed.") end
