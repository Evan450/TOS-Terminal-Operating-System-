-- ╔══════════════════════════════════════════════════════════════╗
-- ║  Regression Test: a name no peer goes by is said to be one     ║
-- ║                                                                ║
-- ║  On two headless machines, `net request bravo` answered "Trust ║
-- ║  request sent to bravo....", and nothing arrived: a peer has   ║
-- ║  no host name until it is trusted, so `bravo` was passed on    ║
-- ║  as if it were an address. `net pair start alpha` opened a     ║
-- ║  window only alpha could use, `ping bravo` waited 3 seconds,   ║
-- ║  `net alias add x bravostation` made an alias for nobody, and  ║
-- ║  rsh, scp and netfs said "Peer is not TRUSTED".                ║
-- ║  Drives the real commands on the real alias module.            ║
-- ╚══════════════════════════════════════════════════════════════╝
-- Run: lua usr/lib/tests/test_net_no_such_peer.lua   (from TOS-Dev)

local passed, failed = 0, 0
local function test(name, cond, detail)
  if cond then passed = passed + 1; print("  PASS: " .. name)
  else
    failed = failed + 1
    print("  FAIL: " .. name .. (detail ~= nil and ("  (" .. tostring(detail) .. ")") or ""))
  end
end
local function has(s, w) return s:find(w, 1, true) ~= nil end

package.path = "tos/?.lua;tos/?/init.lua;" .. package.path
package.loaded["computer"] = { uptime = function() return 0 end, freeMemory = function() return 1e6 end,
                               totalMemory = function() return 2097152 end, beep = function() end }
package.loaded["component"] = { list = function() return function() end end,
                                isAvailable = function() return false end, proxy = function() end }

local FULL = "c5d0c7b6-ba29-42f0-a5b1-e38ff3bacf63"
local files = {}
local aliases = require("kernel.net.aliases")
aliases.init({ fs = {
  exists = function(p) return files[p] ~= nil end, readFile = function(p) return files[p] end,
  writeFile = function(p, d) files[p] = d; return true end,
} })
assert(aliases.set("two", FULL))
_G._TOS = { net = { aliases = aliases } }

local sent = {}
local NM = {
  requestTrust = function(a) sent[#sent + 1] = a; return true end,
  getProtocol = function() return { TYPE = { PONG = "pong" }, ping = function() return {} end } end,
  send = function(a) sent[#sent + 1] = a; return true end,
  onceFrom = function() return 1 end, off = function() end, waitFor = function() end,
  status = function() return { fullAddress = FULL } end,
  getChatPair = function()
    return { startWindow = function(a) sent[#sent + 1] = a or "anyone"; return "CODE", 300 end }
  end,
  findPeer = function(h) return h == "bravo" and { addr = FULL } or nil end,
}
local X = require("shell.ext")
local function run(fn, ...)
  local said = {}
  sent = {}
  local ok, err = pcall(fn, { ... }, {
    o = function(text) said[#said + 1] = tostring(text) end,
    K = { getNet = function() return NM end }, NM = NM, st = "t",
    U = { getSession = function() return { user = "root", tier = 3 } end },
  })
  if not ok then said[#said + 1] = "ERROR " .. tostring(err) end
  return table.concat(said, "\n")
end

print("=== net and ping ===")
for _, c in ipairs({ { X.net, "request", "nosuch" }, { X.net, "pair", "start", "nosuch" },
                     { X.ping, "nosuch" }, { X.net, "alias", "add", "x", "nosuchstation" } }) do
  local said = run(c[1], table.unpack(c, 2))
  test((c[1] == X.ping and "ping " or "net ") .. table.concat(c, " ", 2) .. " says so and sends nothing",
    has(said, "No machine here goes by 'nosuch") and #sent == 0, said .. " -> " .. table.concat(sent, ","))
end
test("no alias was made", aliases.addressOf("x") == nil)
for _, c in ipairs({ { X.net, "request", "two" }, { X.net, "pair", "start", "two" }, { X.ping, "two" },
                     { X.net, "request", FULL } }) do
  local said = run(c[1], table.unpack(c, 2))
  test(table.concat(c, " ", 2) .. " goes to that peer", sent[1] == FULL, said)
end
run(X.net, "pair", "start")
test("net pair start alone is for anyone", sent[1] == "anyone")

print("=== rsh, scp and netfs ===")
package.loaded["kernel.net.transfer"] = { request = function() return false, "Peer is not TRUSTED" end }
package.loaded["kernel.net.remote"] = { execute = function() return nil, "Peer is not TRUSTED" end }
package.loaded["kernel.net.trust"] = { LEVEL = { TRUSTED = 2 }, getLevel = function(a) return a == FULL and 2 or 0 end }
package.loaded["kernel.netfs"] = { attach = function() return { exists = function() return true end } end }
local S = { K = {}, E = { push = function() end }, P = {}, D = {}, U = {}, NM = NM,
  F = { makeDirectory = function() end, exists = function() return false end, mount = function() return true end },
  T = { fg = 1, dim = 2, error = 3, warning = 4, highlight = 5, title = 6 },
  tier = 3, W = 80, H = 25, cwd = "/", displayIdx = 1, tabs = {} }
local deps = setmetatable({ rp = function(p) return p end, rootOnly = function() return true end,
  adminOnly = function() return true end }, { __index = function() return function() return true end end })
local C = {}
for _, f in ipairs({ "extras", "admin" }) do require("shell.panels.commands." .. f)(C, S, deps) end
local function cmd(fn, ...)
  local said = {}
  local ok, err = pcall(fn, { ... }, function(t) said[#said + 1] = tostring(t) end)
  if not ok then said[#said + 1] = "ERROR " .. tostring(err) end
  return table.concat(said, "\n")
end
for name, args in pairs({ scp = { "nosuch:/public/a", "/tmp/a" }, rsh = { "nosuch", "print(1)" },
                          netfs = { "mount", "nosuch", "pub", "/mnt/x" } }) do
  local said = cmd(C[name], table.unpack(args))
  test(name .. " says the name is the trouble", has(said, "No machine here goes by 'nosuch'"), said)
end
test("scp from a peer that is there and not trusted does not",
  not has(cmd(C.scp, "two:/public/a", "/tmp/a"), "goes by"))
local said = cmd(C.netfs, "mount", "bravo", "pub", "/mnt/x")
test("netfs takes a host name the peer has given", not has(said, "goes by") and not has(said, "ERROR"), said)

print()
print(string.format("Results: %d passed, %d failed", passed, failed))
if failed > 0 then print("*** TESTS FAILED ***"); os.exit(1) end
print("All tests passed.")
