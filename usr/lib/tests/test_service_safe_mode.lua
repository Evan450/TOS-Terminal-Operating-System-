-- ╔══════════════════════════════════════════════════════════════════╗
-- ║  Regression Test: `service` in a boot that starts no services      ║
-- ║                                                                    ║
-- ║  Safe Mode is the boot for "something I added spoils the start",   ║
-- ║  and there `service` said "No services registered" and `service    ║
-- ║  disable` said "No filesystem": the services were never loaded, so ║
-- ║  their module had no disk either (headless machine, 2026-12-24).   ║
-- ║                                                                    ║
-- ║  The real command and the real rc on a fake disk.                  ║
-- ╚══════════════════════════════════════════════════════════════════╝
-- Run: lua usr/lib/tests/test_service_safe_mode.lua   (from TOS-Dev)

local passed, failed = 0, 0
local function test(name, cond, detail)
  if cond then passed = passed + 1; print("  PASS: " .. name)
  else
    failed = failed + 1
    print("  FAIL: " .. name .. (detail ~= nil and ("  (" .. tostring(detail) .. ")") or ""))
  end
end

package.path = "tos/?.lua;tos/?/init.lua;" .. package.path
local bench = dofile("usr/lib/tests/fixture_shell.lua")
local function has(s, t) return tostring(s):find(t, 1, true) ~= nil end

local b = bench.new({ user = "root", put = {
  ["/etc/rc.d/20-shipped.lua"] = "return { start = function() RAN = true end }",
  ["/etc/rc.d/mine.lua"] = "return { start = function() RAN = true end }",
  ["/etc/rc.d/old.lua"] = "return {}",
  ["/etc/rc.d/old.disabled"] = "x",
} })
_G._TOS.servicesOff = true          -- what kernel/init.lua leaves in such a boot

print("=== `service` in a boot that starts no services ===")
print()
local s = b.cmd("service")
test("it says they are off", has(s, "off in this boot") and not has(s, "No services registered"), s)
test("...and lists what is on the disk", has(s, "20-shipped") and has(s, "mine"), s)
test("...and which would not start anyway", s:match("old%s+disabled") ~= nil, s)

for _, verb in ipairs({ "start", "restart", "stop" }) do
  s = b.cmd("service " .. verb .. " mine")
  test(verb .. " starts nothing, and says why", has(s, "off in this boot") and not has(s, "Started"), s)
end
test("nothing ran", RAN == nil)

s = b.cmd("service disable mine")
test("one can be turned off", has(s, "Disabled: mine") and b.disk.data("/etc/rc.d/mine.disabled") ~= nil, s)
s = b.cmd("service disable shipped")
test("...by its short name too", b.disk.data("/etc/rc.d/20-shipped.disabled") ~= nil, s)
s = b.cmd("service enable mine")
test("...and on again", has(s, "next normal boot") and b.disk.data("/etc/rc.d/mine.disabled") == nil, s)
s = b.cmd("service disable nosuch")
test("a name that is no service is said to be one", has(s, "Unknown service: nosuch"), s)

-- The flag, where the boot profile keeps the services out.
do
  local f = assert(io.open("tos/kernel/init.lua", "rb")); local src = f:read("*a"):gsub("\r\n", "\n"); f:close()
  local at = src:find('log.warn("kernel", "Startup services skipped (boot profile)")', 1, true)
  local from = src:find('if wants("services"', 1, true)
  test("the kernel sets the flag when it skips them", at and from
    and src:sub(from, at):find("_G._TOS.servicesOff = true", 1, true) ~= nil)
end

print("=== a service installed since the boot ===")
_G._TOS.servicesOff = nil
b.disk.put("/etc/rc.d/logwalld.lua", "return {}")
b.disk.put("/etc/rc.d/logwalld.disabled", "x")
s = b.cmd("service")
test("one that no boot has seen yet is in the list", s:match("logwalld%s+disabled") ~= nil, s)
b.cmd("service start old"); s = b.cmd("service list")
test("...and one that has been started is there once", select(2, s:gsub("\n%s*old ", "")) == 1, s)

print()
print(string.format("Results: %d passed, %d failed", passed, failed))
if failed > 0 then print("*** TESTS FAILED ***"); os.exit(1) end
print("All tests passed.")
