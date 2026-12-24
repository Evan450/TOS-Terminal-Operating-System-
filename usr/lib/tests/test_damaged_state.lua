-- ╔══════════════════════════════════════════════════════════════╗
-- ║  Regression Test: a damaged state file is kept, not replaced    ║
-- ║                                                                ║
-- ║   * /etc/users.dat that could not be read at boot was written   ║
-- ║     over in that same boot: every account gone for good, and    ║
-- ║     a machine short of memory "cannot read" a perfectly good    ║
-- ║     file.                                                       ║
-- ║   * /etc/tos.cfg with one typing mistake in it (the manual says ║
-- ║     to edit it) meant defaults without a word, and the next     ║
-- ║     command that saved a setting wrote those over all the rest. ║
-- ║   * ~/.profile.cfg the same, with a user's aliases and login    ║
-- ║     commands in it.                                             ║
-- ║                                                                ║
-- ║  Drives the REAL kernel.fs, users, securefs, config and profile ║
-- ║  over an in-memory disk.                                        ║
-- ╚══════════════════════════════════════════════════════════════╝
-- Run: lua usr/lib/tests/test_damaged_state.lua   (from TOS-Dev)

local passed, failed = 0, 0
local function eq(name, expected, actual)
  if expected == actual then passed = passed + 1; print("  PASS: " .. name)
  else
    failed = failed + 1
    print("  FAIL: " .. name .. "  (expected " .. tostring(expected):sub(1, 70)
      .. ", got " .. tostring(actual):sub(1, 70) .. ")")
  end
end

package.path = "tos/?.lua;" .. package.path
package.loaded["computer"] = { uptime = function() return 0 end, freeMemory = function() return 1e6 end }
package.loaded["component"] = { list = function(kind)
  return function() return kind == "gpu" and "g" or nil end end }
local CURRENT = nil
package.loaded["kernel.process"] = {
  currentSession = function() return CURRENT end, currentToken = function() end,
  yieldCooperative = function() end,
}
local crypto = {
  init = function() end, salt = function() return "SALT" end,
  hashPassword = function(pw, salt) return "H:" .. tostring(salt) .. "|" .. tostring(pw) end,
  verifyPassword = function(pw, salt, hash)
    return hash == "H:" .. tostring(salt) .. "|" .. tostring(pw), false
  end,
  token = (function() local n = 0; return function() n = n + 1; return "tok" .. n end end)(),
  hasHardware = function() return false end,
}
package.loaded["kernel.crypto"] = crypto

local files, dirs, handles, nextH, sick = {}, { ["/"] = true, ["/etc"] = true }, {}, 1, nil
local disk = {
  address = "disk0",
  exists = function(p) return files[p] ~= nil or dirs[p] == true end,
  isDirectory = function(p) return dirs[p] == true end,
  makeDirectory = function(p) dirs[p] = true return true end,
  list = function() return {} end, size = function(p) return files[p] and #files[p] or 0 end,
  lastModified = function() return 0 end,
  spaceTotal = function() return 1e6 end, spaceUsed = function() return 0 end,
  remove = function(p) files[p] = nil return true end,
  rename = function(a, b)
    if not files[a] or files[b] then return false end
    files[b], files[a] = files[a], nil
    return true
  end,
  open = function(p, mode)
    if mode == "r" and not files[p] then return nil, p end
    if mode == "w" then files[p] = "" end
    handles[nextH] = { p = p, at = 0 }; nextH = nextH + 1
    return nextH - 1
  end,
  read = function(h, n)
    local st = handles[h]
    if sick == st.p then error("not enough memory for buffer allocation", 0) end
    local s = files[st.p]:sub(st.at + 1, st.at + n)
    st.at = st.at + #s
    if s == "" then return nil end
    return s
  end,
  write = function(h, d) files[handles[h].p] = files[handles[h].p] .. d return true end,
  close = function() return true end,
}
local logged = {}
local function note(level) return function(_, m) logged[#logged + 1] = level .. " " .. tostring(m) end end
local LOG = { info = function() end, debug = function() end, warn = note("WARN"), error = note("ERROR") }
local function said(what) return table.concat(logged, "\n"):find(what, 1, true) ~= nil end

-- A boot: fresh modules, the same disk.
local fs, users, securefs, config
local function boot()
  for _, m in ipairs({ "kernel.fs", "kernel.users", "kernel.securefs", "kernel.config" }) do
    package.loaded[m] = nil
  end
  logged = {}
  fs, users = require("kernel.fs"), require("kernel.users")
  securefs, config = require("kernel.securefs"), require("kernel.config")
  fs.init(disk)
  config.init(fs)
  users.init({ fs = fs, crypto = crypto, log = LOG, config = config })
  securefs.init({ fs = fs, users = users })
  CURRENT = users.kernelSession()
end

print("=== /etc/users.dat ===")
boot()
eq("nothing is set aside on a first boot", nil, files["/etc/users.dat.bad"])
assert(users.changePassword("root", "root", "root", "rootpw12"))
assert(users.create("root", "bob", "bobpass1", 1))
local good = files["/etc/users.dat"]
boot()
eq("nor when the file is fine", nil, files["/etc/users.dat.bad"])

sick = "/etc/users.dat"
boot()
sick = nil
eq("one that cannot be read is kept", good, files["/etc/users.dat.bad"])
eq("...and the log says where", true, said("/etc/users.dat.bad"))
eq("...the machine starts over, as the manual says", false, files["/etc/users.dat"] == good)
eq("bob may not read it: it is still the password file", false,
  users.canAccessAs({ user = "bob", tier = 1, home = "/home/bob" }, "/etc/users.dat.bad", "r") == true)
sick = "/etc/users.dat"
boot()
sick = nil
eq("a second time does not write over the first", good, files["/etc/users.dat.bad"])
eq("...", true, files["/etc/users.dat.bad2"] ~= nil)
files["/etc/users.dat"], files["/etc/users.dat.bad"] = good, nil
boot()
eq("put back, everyone is there again", true, (users.login("bob", "bobpass1") ~= nil))

print("=== /etc/tos.cfg ===")
do
  files["/etc/tos.cfg"] = 'return {\n  ["hostname"] = "vault,\n  ["internet"] = false,\n  ["timezone"] = -7,\n}'
  local broken = files["/etc/tos.cfg"]
  boot()
  eq("a typing mistake is noticed", "string", type(config.damaged))
  eq("...and the file is left for whoever made it", broken, files["/etc/tos.cfg"])
  config.set("listenPort", 77)
  eq("a setting can still be saved", true, (config.save()))
  eq("...and what was there is kept", broken, files["/etc/tos.cfg.bad"])
  eq("...once: the new file is a good one", nil, config.damaged)
  config.save()
  eq("...", nil, files["/etc/tos.cfg.bad2"])
  boot()
  eq("the setting is there after a restart", 77, config.get("listenPort"))
  eq("...", nil, config.damaged)
end

print("=== ~/.profile.cfg ===")
do
  files["/etc/users.dat"], files["/etc/tos.cfg"] = good, nil
  dirs["/home"], dirs["/home/bob"] = true, true
  boot()
  package.loaded["kernel.profile"] = nil
  local profile = require("kernel.profile")
  profile.init({ fs = fs, securefs = securefs, users = users, log = LOG })
  local bob = { user = "bob", tier = 1, home = "/home/bob" }
  local at = "/home/bob/.profile.cfg"
  local p = profile.load(bob)
  p.name = "Bob"
  eq("a first save", true, (profile.save(p, bob)))
  eq("...leaves nothing beside it", nil, files[at .. ".bad"])
  p.name = "Bobby"
  eq("nor does the next", true, (profile.save(p, bob)))
  eq("...", nil, files[at .. ".bad"])
  local broken = 'return { ["name"] = "Bob, ["startup"] = { "todo" } }'
  files[at] = broken
  p = profile.load(bob)
  p.name = "Rob"
  eq("one with a mistake in it can be saved over", true, (profile.save(p, bob)))
  eq("...and is kept", broken, files[at .. ".bad"])
  eq("...the new one is there", "Rob", profile.load(bob).name)
  local fine = files[at]
  sick = at
  p = profile.load(bob)
  sick = nil
  eq("one that could not be read just then", true, (profile.save(p, bob)))
  eq("...is kept too", fine, files[at .. ".bad2"])
  eq("...and does not replace the first", broken, files[at .. ".bad"])
  profile.save(p, bob)
  eq("...once", nil, files[at .. ".bad3"])
end

print(string.format("\nResults: %d passed, %d failed", passed, failed))
if failed > 0 then print("*** TESTS FAILED ***"); os.exit(1) end
print("All tests passed.")
