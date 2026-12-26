-- ╔══════════════════════════════════════════════════════════════╗
-- ║  Regression Test: the CLI repaints when a program hands back   ║
-- ║                                                                ║
-- ║  On the headless machine, `calc` started from the CLI and then ║
-- ║  quit with ^Q left a BLANK screen: no prompt, no header. The   ║
-- ║  CLI was alive -- `ls /` typed blind printed fine -- but it    ║
-- ║  never repainted. A full-screen program runs in its own        ║
-- ║  process and, when it ends, sends the shell `tos_focus`; the   ║
-- ║  panels shell repaints on it, the CLI ignored it. The CLI's    ║
-- ║  only repaint ran right after the hand-off, while the program  ║
-- ║  was still STARTING.                                           ║
-- ║                                                                ║
-- ║  Runs the real shell/cli.lua in a coroutine, the way a seat    ║
-- ║  runs it, waits at its prompt, and then sends `tos_focus`.     ║
-- ╚══════════════════════════════════════════════════════════════╝
-- Run: lua usr/lib/tests/test_cli_refocus.lua   (from TOS-Dev)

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
  uptime = function() return 0 end, pullSignal = function() return nil end,
  freeMemory = function() return 1e6 end, totalMemory = function() return 4e6 end,
}
package.loaded["component"] = { list = function() return function() end end, proxy = function() end }

local drawn, clears = {}, 0
local theme = setmetatable({}, { __index = function() return 0xFFFFFF end })
local D = {
  getTheme = function() return theme end, getGpuTier = function() return 2 end,
  getSize = function() return 80, 25 end, getGpu = function() return nil end,
  c = function() return 0xFFFFFF end,
  set = function(_, _, s) drawn[#drawn + 1] = tostring(s) end,
  fill = function() end,
  clear = function() clears = clears + 1 end,
}
local F = {
  exists = function() return true end, list = function() return {} end,
  isDirectory = function() return true end,
  join = function(...) return table.concat({ ... }, "/") end,
  normalize = function(p) return p end,
}
local P = { getForeground = function() return 1 end,
  list = function() return { { pid = 1, name = "shell:root@1", state = "running", user = "root" } } end }
local U = { getSession = function() return { user = "root", tier = 3 } end }
local ctx = { K = {}, E = {}, P = P, F = F, D = D, U = U, SC = nil, NM = nil,
              cwd = "/", who = "root", W = 80, H = 25, st = "tok", displayIdx = 1 }
local front, cols = true, 80
D.getGpu = function() return { getResolution = function() return cols, 25 end } end
_G._TOS = { kernel = { isForeground = function() return front end } }

print("=== the CLI repaints when a program hands the seat back ===")

local okL, cli = pcall(require, "shell.cli")
test("shell.cli loads", okL, cli)
if okL then
  local co = coroutine.create(function() return cli.run(ctx) end)
  local okR, err = coroutine.resume(co)
  test("the CLI starts and waits at its prompt", okR and coroutine.status(co) == "suspended", err)

  -- A full-screen program ran, drew over everything, and handed back.
  drawn, clears = {}, 0
  local okF, errF = coroutine.resume(co, "tos_focus")
  test("tos_focus is taken in stride", okF and coroutine.status(co) == "suspended", errF)
  local text = table.concat(drawn, "\n")
  test("the screen is cleared and redrawn", clears >= 1, clears)
  test("...with the header back", text:find("TOS CLI", 1, true) ~= nil)
  test("...and the prompt back", text:find("root:/$", 1, true) ~= nil, text:sub(1, 120))

  -- Ctrl+T on a system without the Monitor (the minimal one).
  coroutine.resume(co, "key_down", "kb", string.byte("l"), 38)
  drawn = {}
  local okT, errT = coroutine.resume(co, "tos_monitor")
  text = table.concat(drawn, "\n")
  test("tos_monitor prints the processes", okT and text:find("PID", 1, true) ~= nil and text:find("shell:root@1", 1, true) ~= nil,
    errT or text:sub(1, 200))
  test("...and the line typed so far is there again below them", drawn[#drawn - 1]:find("root:/$ l", 1, true) ~= nil
    or drawn[#drawn]:find("root:/$ l", 1, true) ~= nil, drawn[#drawn])
  coroutine.resume(co, "key_down", "kb", 8, 14)

  -- The screen changes size while a program has it: that is the program's to
  -- draw. The empty prompt came up over `stock`, which was still running.
  front, cols, drawn, clears = false, 100, {}, 0
  coroutine.resume(co, "screen_resized", "scr", 100, 25)
  test("behind a program a new size of the screen draws nothing", #drawn == 0 and clears == 0, table.concat(drawn, "|"))
  front = true
  coroutine.resume(co, "tos_focus")
  test("...and the seat is drawn at that size once it is back", clears == 1 and #drawn > 0, clears)
  cols, drawn, clears = 80, {}, 0
  coroutine.resume(co, "screen_resized", "scr", 80, 25)
  test("in front it is drawn at once", clears == 1, clears)

  -- Still a working prompt afterwards.
  drawn = {}
  coroutine.resume(co, "key_down", "kb", string.byte("x"), 45)
  test("typing still reaches the prompt", table.concat(drawn, "\n"):find("root:/$ x", 1, true) ~= nil)
end

print(string.format("\nResults: %d passed, %d failed", passed, failed))
if failed > 0 then print("*** TESTS FAILED ***"); os.exit(1) end
print("All tests passed.")
