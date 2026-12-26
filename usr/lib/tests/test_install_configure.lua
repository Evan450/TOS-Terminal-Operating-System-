-- ╔══════════════════════════════════════════════════════════════╗
-- ║  Regression Test: the installer keeps the settings it has not  ║
-- ║  asked about                                                   ║
-- ║                                                                ║
-- ║  `install.lua --configure` ("only change the settings of a TOS ║
-- ║  that is already installed") wrote /etc/tos.cfg from its own   ║
-- ║  questions alone. The language, internet = false, the session  ║
-- ║  timeout, the timezone, the power profile and the screen size  ║
-- ║  were gone, and Enter at each question renamed the machine and ║
-- ║  put its security level back to Standard. Installing again     ║
-- ║  over a TOS did the same.                                      ║
-- ║                                                                ║
-- ║  Runs the REAL install.lua over a machine with a TOS on its    ║
-- ║  boot drive, and reads what it wrote with the kernel's own     ║
-- ║  serialize.                                                    ║
-- ╚══════════════════════════════════════════════════════════════╝
-- Run: lua usr/lib/tests/test_install_configure.lua   (from TOS-Dev)

local passed, failed = 0, 0
local function eq(name, expected, actual)
  if expected == actual then passed = passed + 1; print("  PASS: " .. name)
  else
    failed = failed + 1
    print("  FAIL: " .. name .. "  (expected " .. tostring(expected)
      .. ", got " .. tostring(actual) .. ")")
  end
end

package.path = "tos/?.lua;" .. package.path
local serialize = require("kernel.serialize")
local h = assert(io.open("install.lua", "rb"))
local source = h:read("a"); h:close()

-- One run of the installer. `replies` answers by what the question says;
-- everything else gets Enter. Returns the files after it, and the screen.
local function run(before, replies, opts)
  opts = opts or {}
  local files = { ["/tos/kernel/init.lua"] = "x", ["/init.lua"] = "_TOS", ["/etc/tos.cfg"] = before,
                  ["/etc/users.dat"] = opts.users }
  local screen, asking = {}, ""
  local disk = {
    address = "boot-1", isReadOnly = function() return false end,
    getLabel = function() return "tos" end, spaceTotal = function() return 4e6 end,
    spaceUsed = function() return 1e6 end, exists = function(p) return files[p] ~= nil end,
  }
  local gpu = { maxResolution = function() return 160, 50 end, setForeground = function() end }
  local parts = { { "boot-1", "filesystem" }, { "g", "gpu" }, { "s", "screen" }, { "k", "keyboard" } }
  if opts.modem then parts[#parts + 1] = { "m", "modem" } end
  local mods = {
    component = {
      gpu = gpu, isAvailable = function() return false end,
      proxy = function(a) return a == "boot-1" and disk or gpu end,
      list = function(kind)
        local i = 0
        return setmetatable({}, { __call = function()
          while true do
            i = i + 1
            local e = parts[i]
            if not e then return nil end
            if not kind or e[2] == kind then return e[1], e[2] end
          end
        end })
      end,
    },
    computer = {
      totalMemory = function() return 2097152 end, freeMemory = function() return 1000000 end,
      getBootAddress = function() return "boot-1" end, tmpAddress = function() return "tmp" end,
      uptime = function() return 5 end, shutdown = function() end,
      getArchitecture = function() return "Lua 5.3" end,
    },
    term = {
      clear = function() end,
      read = function()
        local q = asking
        asking = ""
        for want, reply in pairs(replies or {}) do
          if q:find(want, 1, true) then
            -- A list is what is typed the first time, the second, ...
            if type(reply) == "table" then reply = table.remove(reply, 1) or "" end
            return reply .. "\n"
          end
        end
        return "\n"
      end,
    },
    filesystem = {
      exists = function(p) return files[p] ~= nil end,
      isDirectory = function() return true end, makeDirectory = function() return true end,
      mounts = function()
        local done = false
        return function() if not done then done = true return disk, "/" end end
      end,
      get = function() return disk, "/" end,
      size = function(p) return files[p] and #files[p] or 0 end,
      remove = function(p) local had = files[p] ~= nil files[p] = nil return had end,
      rename = function(a, b)
        if not files[a] then return nil, "no such file" end
        files[b], files[a] = files[a], nil
        return true
      end,
    },
  }
  local env = setmetatable({
    require = function(n) return assert(mods[n], "no module " .. n) end,
    print = function(...)
      local t = table.pack(...)
      for i = 1, t.n do t[i] = tostring(t[i]) end
      screen[#screen + 1] = table.concat(t, " ")
      asking = table.concat(t, " ")
    end,
    io = {
      write = function(...) asking = asking .. table.concat({ ... }) end,
      read = function() return "" end,
      open = function(p, m)
        if m == "w" then
          local buf = {}
          files[p] = ""      -- opening for writing empties the file
          return {
            write = function(self, s)
              if opts.full then return nil, "not enough space" end
              buf[#buf + 1] = s
              return self
            end,
            close = function() if not opts.full then files[p] = table.concat(buf) end return true end,
          }
        end
        local s = files[p]
        if not s then return nil, p end
        return { read = function() return s end, close = function() return true end }
      end,
    },
  }, { __index = _G })
  local ok, err = pcall(assert(load(source, "=install.lua", "t", env)), "--configure")
  if not ok then screen[#screen + 1] = "ERROR " .. tostring(err) end
  return files, table.concat(screen, "\n")
end
local function settings(files) return serialize.decode(files["/etc/tos.cfg"]) or {} end

local BEFORE = serialize.encode({
  hostname = "vault", language = "de", internet = false, sessionTimeout = 300,
  timezone = -7, powerProfile = "save", screenRes = "80x25", device = "computer",
  autoLockout = true, maxAttempts = 3, guestAccess = false, accountAdmins = true,
  encryptComms = false, listenPort = 77, verbose = true,
  mine = { "a", b = { 1.5, "two\nlines" }, ["odd key"] = true },
})

print("=== Enter at every question changes nothing ===")
do
  local files, screen = run(BEFORE, {}, { modem = true })
  eq("it ran to the end", true, screen:find("Configuration applied", 1, true) ~= nil)
  local now, was = settings(files), serialize.decode(BEFORE)
  for _, k in ipairs({ "language", "internet", "sessionTimeout", "timezone", "powerProfile",
                       "screenRes", "hostname", "maxAttempts", "autoLockout", "guestAccess",
                       "accountAdmins", "encryptComms", "listenPort", "verbose" }) do
    eq(k .. " is as it was", was[k], now[k])
  end
  local mine = type(now.mine) == "table" and now.mine or {}
  eq("a setting that is a table is still one", "a", mine[1])
  eq("...all the way down", "two\nlines", type(mine.b) == "table" and mine.b[2])
  eq("...", true, mine["odd key"])
end

print("=== what it says comes next ===")
do
  local _, screen = run(BEFORE, {}, { users = "return { root = {} }" })
  eq("a TOS with accounts is not told that it will ask for root's password", nil,
    screen:find("root password", 1, true))
  _, screen = run(BEFORE, {})
  eq("one that has never started is", true, screen:find("root password", 1, true) ~= nil)
end

print("=== an answer changes what it is about ===")
do
  local files = run(BEFORE, { ["Hostname"] = "annex" })
  local now = settings(files)
  eq("the hostname", "annex", now.hostname)
  eq("the language is left alone", "de", now.language)
  eq("...and so is internet = false", false, now.internet)
end
do
  -- A choice is asked under its list, whose last line says which it is.
  local files = run(BEFORE, { ["allows guest"] = "3" })
  local now = settings(files)
  eq("Open: a guest may log in", true, now.guestAccess)
  eq("...and nothing locks", false, now.autoLockout)
  eq("...with its own number of tries", 999, now.maxAttempts)
end
do
  -- A "y" meant for the question after it is not a choice.
  local files, screen = run(BEFORE, { ["Server"] = "y", ["Type one of these"] = { "7", "2" } })
  eq("an answer that is not on the list is not 1", "tablet", settings(files).device)
  eq("...it is asked for again each time", 2, select(2, screen:gsub("Type one of these: 1, 2, 3", "")))
end
do
  local served = serialize.encode({ device = "server", headless = true, autoServices = true,
    hostname = "rack", language = "ru" })
  local now = settings((run(served, {})))
  eq("a server stays headless", true, now.headless)
  now = settings((run(served, { ["Server"] = "1" })))
  eq("a server made a computer gets its login screen back", false, now.headless)
  eq("...and keeps the rest", "ru", now.language)
end

print("=== what there was to read ===")
do
  local now = settings((run(nil, {})))
  eq("a TOS with no settings yet gets the usual ones", 42, now.listenPort)
  eq("...Standard security", 5, now.maxAttempts)
  eq("...a quiet boot", false, now.verbose)
  eq("...and a name of its own", "tos-", tostring(now.hostname):sub(1, 4))
end
do
  local broken = "return { hostname = \"vault\", internet = fal"
  local files, screen = run(broken, {})
  eq("settings that cannot be read are kept beside the new ones", broken, files["/etc/tos.cfg.bad"])
  eq("...and it says so", true, screen:find("tos.cfg.bad", 1, true) ~= nil)
  eq("...and new ones are written", 42, settings(files).listenPort)
end
do
  local files, screen = run(BEFORE, { ["Hostname"] = "annex" }, { full = true })
  eq("a drive with no room keeps the settings it has", BEFORE, files["/etc/tos.cfg"])
  eq("...and it does not say they were saved", nil, screen:find("Configuration saved", 1, true))
  eq("...nor that they were applied", nil, screen:find("Configuration applied", 1, true))
end

print("=== over a TOS that has accounts ===")
do
  -- It asked for FORCE-WIPE with "Re-installing will overwrite users,
  -- configuration": it does neither, and nobody types that for an update.
  local body = source:gsub("\r\n", "\n"):match("(local function preInstallSafetyCheck%(.-\nend)\n")
  local shown = {}
  local env = setmetatable({
    fs = { exists = function(p) return p == "/etc/users.dat" end },
    io = {
      open = function() return { read = function() return "return {}" end, close = function() end } end,
      write = function() end, read = function() return "" end,
    },
    warn = function(s) shown[#shown + 1] = s end, fail = function() end, color = function() end,
  }, { __index = _G })
  local check = assert(load(body .. "\nreturn preInstallSafetyCheck", "=lifted", "t", env))()
  eq("Enter alone does not go on", false, check(false, ""))
  local text = table.concat(shown, " ")
  eq("it does not say the accounts will be overwritten", nil, text:find("overwrite users", 1, true))
  eq("...but that they stay", true, text:find("Accounts, passwords and", 1, true) ~= nil)
end

print(string.format("\nResults: %d passed, %d failed", passed, failed))
if failed > 0 then print("*** TESTS FAILED ***"); os.exit(1) end
print("All tests passed.")
