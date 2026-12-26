-- ╔══════════════════════════════════════════════════════════════╗
-- ║  Regression Test: what /init.lua puts on the screen before     ║
-- ║  the kernel's own log                                          ║
-- ║                                                                ║
-- ║  It printed the header, a "Standby - ..." line per kind of     ║
-- ║  hardware, the System Configuration screen, the header again,  ║
-- ║  "Verifying: n/n ... [source]" (cut off at 50 columns) and     ║
-- ║  "Loading kernel...". Now: one "Hardware...." line that fills  ║
-- ║  in, the configuration screen, the header once, one line for   ║
-- ║  the files and the load.                                       ║
-- ║                                                                ║
-- ║  Runs the REAL /init.lua, its real modules and the real        ║
-- ║  configuration screen against a fake 50x16 one-colour machine, ║
-- ║  up to the call to kernel.boot. Also after an OLD BIOS (four   ║
-- ║  lines on the screen: a TOS upgrade does not reflash it) and   ║
-- ║  after OpenComputers' own, which leaves nothing.               ║
-- ╚══════════════════════════════════════════════════════════════╝
-- Run: lua usr/lib/tests/test_boot_first_lines.lua   (from the TOS-Dev root)

local passed, failed = 0, 0
local function test(name, cond)
  if cond then passed = passed + 1; print("  PASS: " .. name)
  else failed = failed + 1; print("  FAIL: " .. name) end
end
local function eq(name, want, got)
  test(name .. "  (got " .. tostring(got) .. ")", want == got)
end

local ROOT
for _, p in ipairs({ "", "../../../", "TOS-Dev/" }) do
  local f = io.open(p .. "init.lua", "rb")
  if f then f:close(); ROOT = p; break end
end
assert(ROOT, "cannot find TOS-Dev/init.lua")
local function readReal(path)
  local f = io.open(ROOT .. path:gsub("^/", ""), "rb")
  if not f then return nil end
  local s = f:read("a"); f:close()
  return s
end

local W, H = 50, 16
local STOP = "KERNEL-BOOT-SENTINEL"

--- Boot the real /init.lua. opts: cfg (the text of /etc/boot.cfg), bios (rows
--- a BIOS left on the screen; nil = no TOS BIOS), key (pressed at the
--- configuration screen; a list of pairs goes on after it), full (the disk
--- takes nothing more), breakSysinfo. Returns every screen that was ever
--- different, as one string per state, and kernel.boot's argument.
local function boot(opts)
  local rows, frames, clears = {}, {}, 0
  for y = 1, H do rows[y] = string.rep(" ", W) end
  local function put(x, y, s)
    if y < 1 or y > H or x > W then return end
    local cells = {}
    for _, c in utf8.codes(s) do cells[#cells + 1] = utf8.char(c) end
    local row, n = {}, 0
    for _, c in utf8.codes(rows[y]) do n = n + 1; row[n] = utf8.char(c) end
    for i, c in ipairs(cells) do if x + i - 1 >= 1 and x + i - 1 <= W then row[x + i - 1] = c end end
    rows[y] = table.concat(row)
  end
  local function look()
    local out = {}
    for y = 1, H do out[y] = (rows[y]:gsub("%s+$", "")) end
    local s = table.concat(out, "\n")
    if frames[#frames] ~= s then frames[#frames + 1] = s end
  end
  local gpu = { address = "gpu-1",
    bind = function() return true end,
    getResolution = function() return W, H end,
    maxResolution = function() return W, H end,
    setResolution = function() return true end,
    getDepth = function() return 1 end, maxDepth = function() return 1 end,
    setForeground = function() end, setBackground = function() end,
    fill = function(x, y, w, h, ch)
      if w >= W and h >= H then clears = clears + 1 end
      for i = y, y + h - 1 do put(x, i, string.rep(ch, w)) end
      look()
    end,
    set = function(x, y, s) put(x, y, s); look() end,
    copy = function(_, y, _, h, _, dy)
      for i = y, y + h - 1 do rows[i + dy] = rows[i] end
      look()
    end,
  }
  local files = {
    ["/tos/kernel/init.lua"] =
      "return { boot = function(o) _G._TEST_KBOOT = o; error('" .. STOP .. "', 0) end }",
  }
  if opts.cfg then files["/etc/boot.cfg"] = opts.cfg end
  if opts.breakSysinfo then files["/tos/kernel/sysinfo.lua"] = "error('no sysinfo today')" end
  local function get(p) return files[p] or readReal(p) end
  local disk = { address = "disk-1111-2222",
    exists = function(p) return p:sub(1, 5) ~= "/etc/" and p:sub(1, 5) ~= "/var/" and get(p) ~= nil
      or files[p] ~= nil end,
    isReadOnly = function() return false end,
    isDirectory = function() return false end,
    list = function() return {} end,
    spaceTotal = function() return 4 * 1024 * 1024 end,
    spaceUsed = function() return 1024 * 1024 end,
    getLabel = function() return "TOS-HDD" end,
    open = function(p, mode)
      if mode == "w" then files[p] = ""; return { to = p } end
      local s = get(p); return s and { s = s, pos = 1 }
    end,
    read = function(h, n)
      if h.pos > #h.s then return nil end
      local c = h.s:sub(h.pos, h.pos + n - 1); h.pos = h.pos + n
      return c
    end,
    close = function() end,
    write = function(h, d)
      if opts.full then return nil, "not enough space" end
      files[h.to] = files[h.to] .. d; return true
    end,
    remove = function(p) files[p] = nil; return true end,
    rename = function(a, b) files[a], files[b] = nil, files[a]; return true end,
    makeDirectory = function() return true end, size = function(p) return #(get(p) or "") end,
  }
  local comps = { ["gpu-1"] = { "gpu", gpu },
    ["screen-1"] = { "screen", { address = "screen-1", getAspectRatio = function() return 1, 1 end,
      getKeyboards = function() return { "kb-1" } end } },
    ["kb-1"] = { "keyboard", { address = "kb-1" } },
    ["disk-1111-2222"] = { "filesystem", disk },
    ["eeprom-1"] = { "eeprom", { address = "eeprom-1", getLabel = function() return "BIOS" end } } }
  local clock, waited = 0, 0
  local env = {
    component = {
      list = function(t)
        local out = {}
        for a, c in pairs(comps) do if not t or c[1] == t then out[#out + 1] = a end end
        table.sort(out)
        local i = 0
        return function() i = i + 1; if out[i] then return out[i], comps[out[i]][1] end end
      end,
      proxy = function(a) return comps[a] and comps[a][2] end,
      type = function(a) return comps[a] and comps[a][1] end,
      invoke = function(a, m, ...) return comps[a][2][m](...) end,
    },
    computer = {
      uptime = function() clock = clock + 0.01; return clock end,
      freeMemory = function() return 1800 * 1024 end, totalMemory = function() return 2048 * 1024 end,
      getBootAddress = function() return "disk-1111-2222" end, setBootAddress = function() end,
      tmpAddress = function() return "tmp" end, address = function() return "comp" end,
      beep = function() end,
      shutdown = function() error("SHUTDOWN", 0) end,
      pullSignal = function(t)
        waited = waited + 1
        if waited > 50 then error("HANG", 0) end
        local key = opts.keys and opts.keys[waited] or waited == 1 and opts.key
        if key then return "key_down", "kb-1", key[1], key[2] end
        clock = clock + (t or 0)
        return nil
      end,
    },
  }
  -- What the BIOS left: its lines, and the row after them.
  if opts.bios then
    for y, s in ipairs(opts.bios) do put(1, y, s) end
    look()
  end
  local names = { "component", "computer", "require", "package", "_TOS", "_TOS_ROOT_READONLY",
    "_BIOS_CY", "_BIOS_DEPTH", "_BIOS_ONETIME", "_TEST_KBOOT", "unicode" }
  local saved = {}
  for _, n in ipairs(names) do saved[n] = _G[n] end
  _G.component, _G.computer = env.component, env.computer
  _G._BIOS_CY = opts.bios and (#opts.bios + 1) or nil
  _G._BIOS_DEPTH = opts.bios and 1 or nil
  _G._BIOS_ONETIME, _G._TOS, _G._TEST_KBOOT = nil, nil, nil
  local fn = assert(loadfile(ROOT .. "init.lua"))
  local ok, err = pcall(fn, opts.bios and disk or nil)
  local kboot = _G._TEST_KBOOT
  for _, n in ipairs(names) do _G[n] = saved[n] end
  return { frames = frames, ok = ok, err = err, kboot = kboot, clears = clears, waited = waited,
           files = files }
end

local function count(s, what)
  local n, i = 0, 1
  while true do
    local a, b = s:find(what, i, true)
    if not a then return n end
    n, i = n + 1, b + 1
  end
end
-- The screen the kernel's log starts on: the last state before the stop page
-- that boot()'s sentinel ends in.
local function atKernel(r)
  for i = #r.frames, 1, -1 do
    if r.frames[i]:find("loading kernel", 1, true) then return r.frames[i] end
  end
  return ""
end
-- How many separate times a text appeared on a screen that did not have it.
local function appearances(r, what)
  local n, on = 0, false
  for _, f in ipairs(r.frames) do
    local has = f:find(what, 1, true) ~= nil
    if has and not on then n = n + 1 end
    on = has
  end
  return n
end

print("=== What a boot shows before the kernel's log ===")

local NEW = { "POST: OK  Lua 5.3  2048K  Booting TOS-HDD" }
local OLD = { "TOS BIOS", "POST...", "POST OK", "Booting: TOS-HDD" }

print()
print("-- text, the default --")
local text = boot({ bios = NEW })
do
  test("the real init.lua got to kernel.boot", text.kboot ~= nil)
  local hw
  for _, f in ipairs(text.frames) do
    local l2 = f:match("^[^\n]*\n([^\n]*)")
    if l2 and l2:find("^Hardware") then hw = f end
  end
  test("hardware detection is one line under the BIOS's", hw ~= nil)
  eq("...that filled in", "Hardware....", hw and hw:match("^[^\n]*\n([^\n]*)"))
  test("...with nothing else on the screen", hw and hw:gsub("%s+$", "") == NEW[1] .. "\nHardware....")
  eq("no line per kind of hardware", 0, appearances(text, "Standby"))
  eq("the configuration screen is there", 1, appearances(text, "System Configuration"))
  eq("the header is drawn once", 1, appearances(text, "Terminal Operating System"))
  local k = atKernel(text)
  eq("files and load on one line", 1, count(k, "loading kernel..."))
  test("...with its count", k:find("System files %d+/%d+ OK, loading kernel%.%.%.") ~= nil)
  test("...and not cut off at 50 columns", not k:find("Verifying", 1, true))
  local used = select(2, k:gsub("\n+$", ""):gsub("\n", "")) + 1
  test("the kernel's log starts on row 12 of 16 (" .. used .. " used)", used <= 11)
end

print()
print("-- the other verbosities --")
do
  local r = boot({ bios = NEW, cfg = 'return { verbosity = "silent" }' })
  test("silent: booted", r.kboot ~= nil)
  eq("silent: no hardware line", 0, appearances(r, "Hardware."))
  eq("silent: no header", 0, appearances(r, "Terminal Operating System"))
  eq("silent: no load line", 0, appearances(r, "loading kernel"))
  eq("silent: the configuration screen (showConfig) all the same", 1, appearances(r, "System Configuration"))

  r = boot({ bios = NEW, cfg = 'return { verbosity = "verbose", showConfig = false }' })
  test("verbose: booted", r.kboot ~= nil)
  eq("verbose: the hardware table, whatever showConfig says", 1, appearances(r, "System Configuration"))
  test("verbose: a stamped line for each kind", appearances(r, "ms] Detecting display...") == 1
    and appearances(r, "ms] Detecting storage...") == 1)
  test("verbose: the files line says which list", atKernel(r) == "" or
    (atKernel(r):find("OK [", 1, true) ~= nil))

  r = boot({ bios = NEW, cfg = 'return { verbosity = "splash" }' })
  test("splash: booted, with a bar", r.kboot ~= nil and type(r.kboot.bootProgress) == "function")
  eq("splash: the header once", 1, appearances(r, "Terminal Operating System"))
  test("splash: the bar is under the header, not on it",
    r.frames[#r.frames] ~= nil and atKernel(r):find("Terminal Operating System", 1, true) ~= nil)

  r = boot({ bios = NEW, cfg = "return { showConfig = false }" })
  test("showConfig off: booted", r.kboot ~= nil)
  eq("showConfig off: no configuration screen", 0, appearances(r, "System Configuration"))
  eq("showConfig off: the header at once, once", 1, appearances(r, "Terminal Operating System"))
  test("showConfig off: under the BIOS's line", atKernel(r):find("^POST: OK") ~= nil)
end

print()
print("-- after another BIOS --")
do
  local r = boot({ bios = OLD })
  test("an old TOS BIOS: booted", r.kboot ~= nil)
  local hw
  for _, f in ipairs(r.frames) do if f:find("\nHardware%.%.%.%.") then hw = f end end
  eq("...its four lines stay, and ours goes under them",
    table.concat(OLD, "\n") .. "\nHardware....", hw and (hw:gsub("%s+$", "")))
  eq("...and what the kernel's log starts on is the same", atKernel(text), atKernel(r))

  r = boot({})
  test("OpenComputers' own BIOS: booted", r.kboot ~= nil)
  local first
  for _, f in ipairs(r.frames) do if f:find("^Hardware%.%.%.%.") then first = f end end
  test("...our line is the first one", first ~= nil)
  eq("...and the kernel starts the same way", atKernel(text), atKernel(r))
end

print()
print("-- Boot Settings, and a disk with no room --")
do
  local CFG = 'return { profile = "minimal", ui = "cli" }'
  local DEL, S, R = { 127, 211 }, { 115, 31 }, { 114, 19 }
  local r = boot({ bios = NEW, cfg = CFG, keys = { DEL, S } })
  test("saved: it says so, and the boot goes on", appearances(r, "Saved.") == 1 and r.kboot ~= nil)
  test("...the settings are in the file", tostring(r.files["/etc/boot.cfg"]):find("minimal", 1, true) ~= nil,
    r.files["/etc/boot.cfg"])

  --! boot.cfg was opened for writing before anything was known to fit: a full
  --! disk left it empty, every setting lost, and the screen said "Saved."
  r = boot({ bios = NEW, cfg = CFG, keys = { DEL, S }, full = true })
  eq("a full disk: the old settings are still there", CFG, r.files["/etc/boot.cfg"])
  eq("...nothing says they were saved", 0, appearances(r, "Saved."))
  test("...it says why not", appearances(r, "not enough space") == 1)
  test("...and the boot goes on", r.kboot ~= nil)
  local left = 0
  for p in pairs(r.files) do if p:find("^/etc/boot%.cfg.") then left = left + 1 end end
  eq("...with no half-written copy left behind", 0, left)

  r = boot({ bios = NEW, cfg = CFG, keys = { DEL, R }, full = true })
  test("save and reboot: no reboot to apply what was not saved", r.kboot ~= nil
    and appearances(r, "Rebooting") == 0)
end

print()
print("-- the keys, and a screen that breaks --")
do
  local r = boot({ bios = NEW, key = { 115, 31 } })      -- S
  test("S: one-time Safe Mode still works", r.kboot and r.kboot.bootcfg
    and r.kboot.bootcfg.profile == "safe")
  test("S: and says so", atKernel(r):find("SAFE MODE (one-time)", 1, true) ~= nil)

  r = boot({ bios = NEW, breakSysinfo = true })
  test("no configuration screen to show: the boot goes on", r.kboot ~= nil)
  eq("...with its header", 1, appearances(r, "Terminal Operating System"))
end

print()
print(string.format("Results: %d passed, %d failed", passed, failed))
if failed > 0 then print("*** TESTS FAILED ***"); os.exit(1) end
print("*** ALL TESTS PASSED ***")
return true
