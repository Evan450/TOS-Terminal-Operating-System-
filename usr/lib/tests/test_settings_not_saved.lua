-- ╔══════════════════════════════════════════════════════════════╗
-- ║  Regression Test: a setting that was not saved says so        ║
-- ║                                                                ║
-- ║  `date tz`, `internet off`, `users manage`, `optimize power`,  ║
-- ║  `hostname` and others changed the running machine, tried to   ║
-- ║  write /etc/tos.cfg and never looked at the answer: on a full  ║
-- ║  disk they reported success and the next boot took it back.    ║
-- ║  `optimize power blank 60` never tried to save at all, though  ║
-- ║  the manual says it persists. `keys set` and `menu add` wrote  ║
-- ║  over the old file in place, so a full disk emptied it.        ║
-- ║                                                                ║
-- ║  Typed at a real seat over the real kernel.config.             ║
-- ╚══════════════════════════════════════════════════════════════╝
-- Run: lua usr/lib/tests/test_settings_not_saved.lua   (from TOS-Dev)

local passed, failed = 0, 0
local function test(name, cond, detail)
  if cond then passed = passed + 1; print("  PASS: " .. name)
  else
    failed = failed + 1
    print("  FAIL: " .. name .. (detail ~= nil and ("  (" .. tostring(detail) .. ")") or ""))
  end
end
local function has(s, w) return tostring(s):gsub("%s+", " "):find(w, 1, true) ~= nil end

local here = ((arg and arg[0]) or ""):gsub("[^/\\]*$", "")
local bench = dofile(here .. "fixture_shell.lua")

--- A seat whose settings are the real ones, on /etc/tos.cfg.
local function seat(opts)
  opts.before = function(b)
    local cfg = require("kernel.config")
    cfg.init(b.fs)
    opts.config, _G._TOS.config, b.config = cfg, cfg, cfg
    cfg.save()
  end
  return bench.new(opts)
end
--- What the next boot reads.
local function onDisk(b, key)
  local t = require("kernel.serialize").decode(b.disk.data("/etc/tos.cfg"))
  return t[key]
end

local CHANGES = {
  { "date tz 5",                "timezone",      5 },
  { "internet off",             "internet",      false },
  { "users manage admins",      "accountAdmins", true },
  { "optimize power save",      "powerProfile",  "save" },
  { "optimize power blank 60",  "screenBlankSec", 60 },
  { "optimize power idle 7",    "powerIdleSec",  7 },
  { "optimize slices off",      "timeSlices",    false },
  { "hostname depot",           "hostname",      "depot" },
}

print("=== with room, it is saved ===")
do
  local b = seat({ user = "root" })
  for _, c in ipairs(CHANGES) do
    local out = b.cmd(c[1])
    test(c[1], onDisk(b, c[2]) == c[3] and not has(out, "could not be saved"),
      tostring(onDisk(b, c[2])) .. " / " .. out)
  end
end

print()
print("=== on a full disk, it says so ===")
do
  local b = seat({ user = "root" })
  b.disk.saysFull = true; b.disk.opts.room = 0
  for _, c in ipairs(CHANGES) do
    local out = b.cmd(c[1])
    test(c[1], onDisk(b, c[2]) ~= c[3] and has(out, "/etc/tos.cfg could not be saved"), out)
  end
  test("the old settings are still whole", onDisk(b, "timezone") == 0)
  local out = b.cmd("screen res max")
  test("screen res says it applied, and not that it was saved", has(out, "/etc/tos.cfg could not be saved")
    and has(out, "Applied") and not has(out, "saved for next boot"), out)
end

do
  -- The Settings tab: a checkbox on its Status Bar page.
  local b = seat({ ui = "panels", user = "root" })
  b.type("settings"); b.key("enter")
  local tab = b.S.tabs[b.S.activeTab]
  for i, p in ipairs(tab.pages) do if p.id == "statusbar" or p.label == "Status Bar" then tab.page = i end end
  for i, row in ipairs(tab.pages[tab.page].rows) do
    if type(row.id) == "string" and row.id:find("^widget:") then tab.sel = i; break end
  end
  b.disk.saysFull = true; b.disk.opts.room = 0
  b.key("enter")
  test("a checkbox in Settings", has(tab.msg and tab.msg[1], "could not be saved"),
    tostring(tab.msg and tab.msg[1]) .. b.screen())
end

print()
print("=== the power knobs come back after a reboot ===")
do
  local b = seat({ user = "root" })
  b.cmd("optimize power blank 45"); b.cmd("optimize power idle 9")
  local saved = b.disk.data("/etc/tos.cfg")
  package.loaded["kernel.power"] = nil
  local b2 = seat({ user = "root" })
  b2.disk.put("/etc/tos.cfg", saved); b2.config.init(b2.fs)
  -- As the kernel does at boot.
  _G._TOS.power = require("kernel.power"); _G._TOS.power.init({ config = b2.config })
  _G._TOS.power.applyProfile(b2.config.get("powerProfile"),
    { idle = b2.config.get("powerIdleSec"), blank = b2.config.get("screenBlankSec") })
  local out = b2.cmd("optimize power")
  test("blank", has(out, "after 45s"), out)
  test("idle", has(out, "every 9s"), out)
  test("the profile is not named as if it were untouched", has(out, "custom"), out)
  b2.cmd("optimize power balanced")
  test("a named profile resets both", onDisk(b2, "screenBlankSec") == nil and onDisk(b2, "powerIdleSec") == nil)
  test("...at once", _G._TOS.screenBlankSec ~= 45 and _G._TOS.powerIdleSec ~= 9)
end

print()
print("=== the lists of keys and menu entries ===")
do
  local b = seat({ user = "adam" })
  b.cmd("keys set quit F4"); b.cmd("menu add Backup backup list")
  local keys, menu = b.disk.data("/home/adam/.keys.cfg"), b.disk.data("/home/adam/.menu.cfg")
  test("(both are saved)", has(keys, "quit") and has(menu, "Backup"), tostring(keys) .. tostring(menu))
  b.disk.saysFull = true; b.disk.opts.room = 0
  local out = b.cmd("keys set copy F6")
  test("keys: a full disk does not cost the old file", b.disk.data("/home/adam/.keys.cfg") == keys, out)
  out = b.cmd("menu add Other backup list")
  test("menu: nor here", b.disk.data("/home/adam/.menu.cfg") == menu, out)
  test("...and it says why", has(out, "Not saved") and has(out, "/home/adam/.menu.cfg"), out)
end
do
  local b = seat({ user = "adam", put = { ["/home/adam/.menu.cfg"] = "{ { label = " } })
  local out = b.cmd("menu add Backup backup list")
  test("a damaged list is not saved over", b.disk.data("/home/adam/.menu.cfg") == "{ { label = "
    and has(out, "Nothing changed") and has(out, "menu reset"), out)
  b.cmd("menu reset"); b.cmd("menu add Backup backup list")
  test("...until it is reset", has(b.disk.data("/home/adam/.menu.cfg"), "Backup"), b.screen())
end

print()
print(string.format("Results: %d passed, %d failed", passed, failed))
if failed > 0 then print("*** TESTS FAILED ***"); os.exit(1)
else print("All tests passed."); return true end
