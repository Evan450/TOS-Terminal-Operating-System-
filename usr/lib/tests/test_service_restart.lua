-- ╔══════════════════════════════════════════════════════════════╗
-- ║  Regression Test: service restart                             ║
-- ║                                                                ║
-- ║  The web proxy tells you to `service restart webproxyd` after  ║
-- ║  editing its settings, and the cluster guide says the same of  ║
-- ║  cluster-manager. There was no such thing: it printed the      ║
-- ║  usage line and the old settings went on running.              ║
-- ║                                                                ║
-- ║  The real kernel.rc, at a real seat (fixture_shell.lua).       ║
-- ╚══════════════════════════════════════════════════════════════╝
-- Run: lua usr/lib/tests/test_service_restart.lua   (from TOS-Dev)

local passed, failed = 0, 0
local function test(name, cond, detail)
  if cond then passed = passed + 1; print("  PASS: " .. name)
  else
    failed = failed + 1
    print("  FAIL: " .. name .. (detail ~= nil and ("  (" .. tostring(detail) .. ")") or ""))
  end
end
local function has(s, w) return tostring(s):find(w, 1, true) ~= nil end

local here = ((arg and arg[0]) or ""):gsub("[^/\\]*$", "")
local bench = dofile(here .. "fixture_shell.lua")

local rc
local function svc(say)
  return "return { name = 'demo', start = function() print('" .. say .. " up') end, "
    .. "stop = function() print('" .. say .. " down') end }"
end
local b = bench.new({ user = "adam", put = { ["/etc/rc.d/30-demo.lua"] = svc("one") },
  before = function(B)
    rc = require("kernel.rc")
    rc.init({ fs = B.fs, log = nil, users = B.users, process = package.loaded["kernel.process"] })
  end })
local function state(name)
  for _, s in ipairs(rc.list()) do if s.name == name then return s end end
end

print("=== restart ===")
local out = b.cmd("service start 30-demo")
test("(the service starts)", state("30-demo") and state("30-demo").running, out)
b.fs.writeFile("/etc/rc.d/30-demo.lua", svc("two"):gsub("name = 'demo'", "name = 'demo', user = 'alice'"))
out = b.cmd("service restart demo")
test("a running service is stopped and started", has(out, "Restarted: demo"), out)
test("...from the file as it is now", state("30-demo").user == "alice", state("30-demo").user)
test("...and is running", state("30-demo").running == true)

b.cmd("service stop demo")
out = b.cmd("service restart demo")
test("one that was stopped is started, and it says so", has(out, "Started: demo") and has(out, "was not running"), out)

b.fs.writeFile("/etc/rc.d/30-demo.lua", "this is not lua")
out = b.cmd("service restart demo")
test("one that will not start again says it is stopped", has(out, "stopped") and not has(out, "Restarted"), out)
test("...and it is", not (state("30-demo") or {}).running)

out = b.cmd("service restart nosuch")
test("an unknown name is an error", has(out, "Unknown service"), out)
out = b.cmd("service")
test("the usage names it", has(b.cmd("service what"), "restart"))
test("so does the help", has(b.cmd("help service"), "restart <name>"))

print()
print("=== who may ===")
local u = bench.new({ user = "alice" })
test("not a USER", has(u.cmd("service restart demo"), "ermission"), u.cmd("service restart demo"))

print()
print(string.format("Results: %d passed, %d failed", passed, failed))
if failed > 0 then print("*** TESTS FAILED ***"); os.exit(1)
else print("All tests passed."); return true end
