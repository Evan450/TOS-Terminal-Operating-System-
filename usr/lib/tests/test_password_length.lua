-- ╔══════════════════════════════════════════════════════════════╗
-- ║  Regression Test: any password TOS accepts can be typed       ║
-- ║                                                               ║
-- ║  passwd and useradd took 64 characters and the login screen   ║
-- ║  stopped at 30 without a word, so a longer password locked    ║
-- ║  its owner out: the first 30 stars, "invalid", and five of    ║
-- ║  those lock the account. A password with a character the      ║
-- ║  login fields skip did the same. Drives the real users        ║
-- ║  module and the real shell/login.lua in front of it.          ║
-- ╚══════════════════════════════════════════════════════════════╝
-- Run: lua usr/lib/tests/test_password_length.lua   (from TOS-Dev)

local passed, failed = 0, 0
local function test(name, cond, detail)
  if cond then passed = passed + 1; print("  PASS: " .. name)
  else
    failed = failed + 1
    print("  FAIL: " .. name .. (detail ~= nil and ("  (" .. tostring(detail) .. ")") or ""))
  end
end

package.path = "tos/?.lua;tos/?/init.lua;TOS-Dev/tos/?.lua;TOS-Dev/tos/?/init.lua;" .. package.path
local clock = 0
package.loaded["computer"] = { uptime = function() return clock end, beep = function() end,
  freeMemory = function() return 1e6 end, pullSignal = function() return nil end }
package.loaded["component"] = { list = function() return function() end end }
package.loaded["kernel.crypto"] = {
  init = function() end,
  salt = function() return "SALT" end,
  hashPassword = function(pw, salt) return "H:" .. salt .. "|" .. tostring(pw) end,
  verifyPassword = function(pw, salt, hash) return hash == "H:" .. salt .. "|" .. tostring(pw), false end,
  token = (function() local n = 0; return function() n = n + 1; return "tok" .. n end end)(),
  hasHardware = function() return false end,
}
package.loaded["shell.tutorial"] = { shouldShow = function() return false end }
local store = {}
local users = require("kernel.users")
users.init({ crypto = package.loaded["kernel.crypto"], fs = {
  exists = function(p) return store[p] ~= nil end,
  readFile = function(p) return store[p] end,
  writeFile = function(p, d) store[p] = d; return true end,
  writeFileAtomic = function(p, d) store[p] = d; return true end,
  remove = function(p) store[p] = nil; return true end,
  makeDirectory = function(p) store[p .. "/"] = ""; return true end,
  isDirectory = function(p) return store[p .. "/"] ~= nil end,
  list = function() return {} end,
} })
if not users.getUser("root") then users.createFirstBoot() end

local LONG = ("correct horse battery staple, and then some more of the same"):sub(1, 60)
local MAX = ("x"):rep(63) .. "y"

print("=== What may be a password ===")
test("six characters", (users.create("root", "six", "abcdef", 1)))
test("sixty", (users.create("root", "alice", LONG, 1)))
test("sixty-four", (users.create("root", "max", MAX, 1)))
local ok, why = users.create("root", "over", MAX .. "z", 1)
test("one more is refused, with the limit named", ok == false and tostring(why):find("64", 1, true) ~= nil, why)
ok, why = users.create("root", "accent", "motdepass\195\169", 1)
test("a character the login fields cannot take is refused", ok == false and why ~= nil, why)
ok, why = users.create("root", "newline", "abcdef\n", 1)
test("so is a line break", ok == false, why)
ok, why = users.changePassword("root", "root", "root", MAX .. "z")
test("changing one keeps to the same rule", ok == false and tostring(why):find("64", 1, true) ~= nil, why)
test("...and leaves the old one working", (users.login("root", "root", { setCurrent = false })) ~= nil)

print("=== The login screen takes all of it ===")
local L = assert(loadfile("tos/shell/login.lua") or loadfile("TOS-Dev/tos/shell/login.lua"))()
local W = 50
local wide
local theme = setmetatable({}, { __index = function() return 0 end })
local display = setmetatable({
  getSize = function() return W, 16 end,
  getTheme = function() return theme end,
  fit = function(s, w) return tostring(s):sub(1, w) end,
  set = function(x, _, s)
    s = tostring(s)
    if s:find("^%*+$") then wide = math.max(wide or 0, x + #s - 1) end
  end,
}, { __index = function() return function() end end })

local function seat()
  local inst = L.new and L.new() or L
  local co = coroutine.create(function()
    return inst.run({ display = display, users = users, event = {}, proc = {} })
  end)
  local got
  local function feed(...)
    if coroutine.status(co) == "dead" then return end
    local okR, r = coroutine.resume(co, ...)
    assert(okR, r)
    if coroutine.status(co) == "dead" then got = r end
  end
  feed()
  return {
    line = function(text)
      for c in text:gmatch(".") do feed("key_down", "kb", c:byte(), 30) end
      feed("key_down", "kb", 13, 28)
    end,
    paste = function(text) feed("clipboard", "kb", text); feed("key_down", "kb", 13, 28) end,
    idle = function(secs) for _ = 1, secs * 4 do clock = clock + 0.25; feed() end end,
    token = function() return got end,
  }
end
local function whoIs(tok) local s = tok and users.getSession(tok); return s and s.user end

-- First Boot Setup: it is asked on a fresh machine before anyone logs in.
local s = seat()
wide = 0
s.line(LONG); s.line(LONG); s.idle(6)
test("First Boot Setup keeps all sixty characters",
  (users.login("root", LONG, { setCurrent = false })) ~= nil)
test("...drawn inside its box", wide > 0 and wide <= W - 2, wide)

local function logIn(name, pw, how)
  clock = clock + 1000
  local st = seat()
  wide = 0
  st.line(name)
  st[how or "line"](pw)
  st.idle(6)
  return whoIs(st.token()), wide
end
local who, col = logIn("alice", LONG)
test("an account with a sixty-character password logs in", who == "alice", who)
test("...drawn inside the screen", col > 0 and col <= W, col)
test("sixty-four works too", logIn("max", MAX) == "max")
test("a short one still does", logIn("six", "abcdef") == "six")
test("a pasted one does, the line break after it left out", logIn("alice", LONG .. "\n", "paste") == "alice")
test("a wrong one does not", logIn("alice", LONG:sub(1, 30)) == nil)

print()
print(string.format("Results: %d passed, %d failed", passed, failed))
if failed > 0 then print("*** TESTS FAILED ***"); os.exit(1) end
print("All tests passed.")
