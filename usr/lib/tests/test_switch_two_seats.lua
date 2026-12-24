-- ╔══════════════════════════════════════════════════════════════╗
-- ║  Regression Test: `tui` and `cli` keep you at your own seat    ║
-- ║                                                                ║
-- ║  The kernel loads shell/init.lua once and runs it for every    ║
-- ║  seat, and the launcher kept the session, the name, the screen ║
-- ║  and the folder in the module. So they were whoever's had      ║
-- ║  logged in LAST. On a headless machine with two screens, alice ║
-- ║  (USER) typed `tui` after root had logged in on the other one: ║
-- ║  her shell drew on root's screen, her own went blank, and      ║
-- ║  `useradd evil`, typed at her keyboard, asked for the new      ║
-- ║  account's password, as root.                                  ║
-- ║                                                                ║
-- ║  The launcher is the real one; the two interfaces only record  ║
-- ║  what they were handed.                                        ║
-- ╚══════════════════════════════════════════════════════════════╝
-- Run: lua usr/lib/tests/test_switch_two_seats.lua   (from TOS-Dev)

local passed, failed = 0, 0
local function test(name, cond, detail)
  if cond then passed = passed + 1; print("  PASS: " .. name)
  else
    failed = failed + 1
    print("  FAIL: " .. name .. (detail ~= nil and ("  (" .. tostring(detail) .. ")") or ""))
  end
end

package.path = "tos/?.lua;tos/?/init.lua;" .. package.path
package.loaded["computer"] = {
  uptime = function() return 0 end,
  totalMemory = function() return 4096 * 1024 end,
  pullSignal = function() return nil end,
}
package.loaded["kernel.bootcfg"] = { ui = function() return "cli", "cli" end, PANELS_MIN_KB = 1536 }

local who = { t1 = "alice", t2 = "root" }
local folders = { ["/home/alice"] = true, ["/public"] = true, ["/tos"] = true }
_G._TOS = { profile = { load = function(s)
  return s.user == "root"
    and { prompt = "ROOT> ", startup = { "echo root's own" }, env = {}, cwd = "/tos" }
    or { startup = {}, env = {} }
end } }

-- What each interface was handed, by seat; yielding is waiting for a key.
local got = { {}, {} }
local function interface(name)
  return { run = function(ctx)
    local list = got[ctx.D.seat]
    list[#list + 1] = { ui = name, who = ctx.who, st = ctx.st, seat = ctx.displayIdx,
                        kernel = ctx.K, cwd = ctx.cwd, login = ctx.login }
    local go, folder = coroutine.yield()
    if ctx.login then ctx.login.cwd = folder end
    return go
  end }
end
package.loaded["shell.cli"], package.loaded["shell.panels"] = interface("cli"), interface("tui")

local function kernelFor(seat)
  local D = { seat = seat, getSize = function() return 80, 25 end, clear = function() end,
              set = function() end, c = function() return 0 end }
  return {
    getEvent = function() return {} end, getProc = function() return {} end,
    getSecureFS = function() return {
      exists = function(p) return folders[p] == true end,
      isDirectory = function(p) return folders[p] == true end } end,
    getDisplay = function() return D end, getDisplayIdx = function() return seat end,
    getUsers = function() return { getSession = function(t) return { user = who[t] } end } end,
    getConfig = function() return {} end, getNet = function() return nil end,
  }
end

print("=== alice at seat 1, then root at seat 2 ===")
local shell = assert(loadfile("tos/shell/init.lua"))()     -- once, as the kernel does
local k1, k2 = kernelFor(1), kernelFor(2)
local one = coroutine.create(function() return shell.run(k1, "t1") end)
local two = coroutine.create(function() return shell.run(k2, "t2") end)
assert(coroutine.resume(one)); assert(coroutine.resume(two))
test("each starts as itself", got[1][1] and got[1][1].who == "alice" and got[2][1] and got[2][1].who == "root")

assert(coroutine.resume(one, "tui", "/public"))
local after = got[1][2]
test("alice's `tui` opens on alice's own screen", after ~= nil and after.ui == "tui",
  "seat 2 was handed " .. tostring(#got[2]) .. " interfaces")
after = after or got[2][2] or {}
test("...as alice", after.who == "alice", after.who)
test("...with alice's session, not root's", after.st == "t1", after.st)
test("...for seat 1", after.seat == 1 and after.kernel == k1, after.seat)
test("...in the folder alice was in", after.cwd == "/public", after.cwd)
test("...and without root's prompt or startup commands",
  after.login ~= nil and after.login.prompt == nil and #(after.login.startup or {}) == 0)

assert(coroutine.resume(two, "tui", "/tos"))
local r = got[2][#got[2]]
test("root is still root, on seat 2", r.who == "root" and r.st == "t2" and r.seat == 2 and r.cwd == "/tos", r.who)
test("...with root's own prompt", r.login and r.login.prompt == "ROOT> ")

print()
print(string.format("Results: %d passed, %d failed", passed, failed))
if failed > 0 then print("*** TESTS FAILED ***"); os.exit(1)
else print("All tests passed."); return true end
