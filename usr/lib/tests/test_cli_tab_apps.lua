-- ╔══════════════════════════════════════════════════════════════╗
-- ║  Regression Test: a tab app typed at the command line says so  ║
-- ║                                                                ║
-- ║  monitor, settings, desktop and chat are full-screen tabs. The ║
-- ║  CLI has one pseudo-tab and draws none, so typed there each    ║
-- ║  made a tab nobody would ever see, printed nothing and gave    ║
-- ║  the prompt back. The local worker found it with `monitor` on  ║
-- ║  the headless machine: "monitor" then "root:/$", against a     ║
-- ║  help line that promises a live monitor.                       ║
-- ║                                                                ║
-- ║  Runs the real core.lua and extras.lua with the apps stubbed,  ║
-- ║  at the command line and in the full interface.                ║
-- ╚══════════════════════════════════════════════════════════════╝
-- Run: lua usr/lib/tests/test_cli_tab_apps.lua   (from TOS-Dev)

local passed, failed = 0, 0
local function test(name, cond, detail)
  if cond then passed = passed + 1; print("  PASS: " .. name)
  else
    failed = failed + 1
    print("  FAIL: " .. name .. (detail ~= nil and ("  (" .. tostring(detail) .. ")") or ""))
  end
end

package.path = "tos/?.lua;tos/?/init.lua;TOS-Dev/tos/?.lua;TOS-Dev/tos/?/init.lua;" .. package.path
package.loaded["computer"] = {
  uptime = function() return 10 end,
  totalMemory = function() return 2048 * 1024 end,
  freeMemory = function() return 1024 * 1024 end,
}
package.loaded["component"] = { list = function() return function() end end, proxy = function() end }

-- One process, on the real scheduler: `monitor` asks the kernel, not the shell.
local proc = require("kernel.process")
proc.spawn("shell:root@1", function() coroutine.yield() end, { principal = { user = "root", tier = 3 }, display = 1, inherit = false })

local opened = {}
for mod, name in pairs({ ["shell.panels.monitorapp"] = "monitor", ["shell.panels.settingsapp"] = "settings",
                         ["shell.panels.desktop"] = "desktop", ["shell.panels.chatapp"] = "chat" }) do
  package.loaded[mod] = { open = function() opened[name] = true end }
end

local onDisk = false
local function machine(isCLI)
  local S = {
    T = setmetatable({}, { __index = function(_, k) return k end }),
    F = { exists = function() return onDisk end, join = function(a, b) return a .. "/" .. b end },
    K = {}, E = {}, D = {}, W = 80, H = 25, st = "tok", isCLI = isCLI,
    NM = {},  -- a network, so chat gets as far as its tab
    P = proc,
    U = { getSession = function() return { user = "root", tier = 3 } end },
    tabs = { { type = "shell", label = "CLI" } },
  }
  local deps = setmetatable({ rp = function(p) return p end }, {
    __index = function() return function() return true end end })
  local C = {}
  assert(loadfile("tos/shell/panels/commands/core.lua"))()(C, S, deps)
  assert(loadfile("tos/shell/panels/commands/extras.lua"))()(C, S, deps)
  return function(name, ...)
    onDisk = ... == "all there"
    local out = {}
    C[name]({ ... }, function(line) out[#out + 1] = tostring(line) end)
    return table.concat(out, "\n")
  end
end

print("=== at the command line ===")
local cli = machine(true)
for _, name in ipairs({ "monitor", "settings", "desktop", "chat" }) do
  opened = {}
  local out = cli(name)
  test(name .. " says it is a full-screen app", out:find("full-screen app", 1, true) ~= nil, out)
  test(name .. " says how to reach it", out:find("Type 'tui' for the full interface, then '" .. name .. "'", 1, true) ~= nil, out)
  test(name .. " makes no tab nobody will see", not opened[name])
end
local mon = cli("monitor")
test("monitor shows the processes instead", mon:find("PID", 1, true) ~= nil and mon:find("Shell — root", 1, true) ~= nil, mon)
test("...and says what shows them live, where it is on the disk",
  not mon:find("Ctrl+T", 1, true) and cli("monitor", "all there"):find("Ctrl+T shows them live", 1, true) ~= nil)
local widest = 0
for line in mon:gmatch("[^\n]+") do widest = math.max(widest, utf8.len(line)) end
test("no line of it is wider than 80 columns", widest <= 80, widest)

-- The two add-ons whose bare command is a tab have a text form, which the
-- command line never got to: it opened the tab and printed nothing.
package.loaded["intercomapp"] = { open = function() opened.intercom = true end }
package.loaded["intercom"] = {
  announce = function() end, CUES_PATH = "/etc/intercom.cues",
  findDrive = function() return nil, "none attached" end,
  loadCatalog = function() return {}, {} end, running = function() return false end,
  loadCfg = function() return { popupLevel = "alert", popupCooldown = 60, minLevel = "info" } end,
}
package.loaded["mailapp"] = { open = function() opened.mail = true end }
package.loaded["mail"] = {
  send = function() end, available = function() return true end, tick = function() end,
  running = function() return true end,
  inbox = function() return {} end, pending = function() return 0 end,
}
opened = {}
local ic = cli("intercom")
test("intercom prints its status instead", ic:find("receiving", 1, true) ~= nil, ic)
test("...and makes no tab nobody will see", not opened.intercom)
local ml = cli("mail")
test("mail lists the inbox instead", ml:find("inbox", 1, true) ~= nil, ml)
test("...and makes no tab nobody will see", not opened.mail)
local mu = cli("mail", "ui")
test("mail ui, which asks for the tab, says it is a full-screen app",
  mu:find("Type 'tui' for the full interface, then 'mail'", 1, true) ~= nil and not opened.mail, mu)

--! The minimal system has no `tui` to type: `edit` sent people to it, and it
--! sent them back ("the full interface is not on this disk").
print("=== on the minimal system ===")
do
  local minimal = true
  local kernel = _G._TOS
  _G._TOS = { fs = { exists = function(p) return not (minimal and p == "/tos/shell/panels.lua") end } }
  for _, name in ipairs({ "settings", "monitor" }) do
    local out = cli(name)
    test(name .. " does not send anybody to `tui`", not out:find("'tui'", 1, true), out)
    test("..." .. name .. " says the minimal system leaves it out", out:find("minimal system", 1, true) ~= nil, out)
  end
  local h = assert(io.open("tos/shell/cli.lua", "rb"))
  local src = h:read("a"):gsub("\r\n", "\n"); h:close()
  local from = src:find("openEditTab    = function(path)", 1, true)
  local to = from and src:find("\n    end,\n", from, true)
  test("(found the command line's editor answer)", to ~= nil)
  local function edit()
    local out = {}
    local env = { o = function(s) out[#out + 1] = s end, D = { c = function() return 0 end },
                  helpers = require("shell.panels.helpers"), tostring = tostring }
    assert(load("return " .. src:sub(from, to + 7):gsub("^openEditTab%s*=%s*", ""):gsub(",%s*$", ""),
      "=openEditTab", "t", env))()("/root/a.txt")
    return table.concat(out, "\n")
  end
  local out = edit()
  test("nor does edit", not out:find("'tui'", 1, true) and out:find("minimal system", 1, true) ~= nil, out)
  minimal = false
  test("the full system still says to type tui", edit():find("Type 'tui', then:  edit /root/a.txt", 1, true) ~= nil, edit())
  _G._TOS = kernel
end

print("=== in the full interface ===")
local tui = machine(false)
for _, name in ipairs({ "intercom", "mail" }) do
  opened = {}
  tui(name)
  test(name .. " opens its tab", opened[name] == true)
end
for _, name in ipairs({ "monitor", "settings", "desktop", "chat" }) do
  opened = {}
  local out = tui(name)
  test(name .. " opens its tab", opened[name] == true, out)
  test(name .. " says nothing about the command line", out:find("full-screen app", 1, true) == nil, out)
end

print(string.format("\nResults: %d passed, %d failed", passed, failed))
if failed > 0 then print("*** TESTS FAILED ***"); os.exit(1) end
print("All tests passed.")
