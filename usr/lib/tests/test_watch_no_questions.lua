-- ╔══════════════════════════════════════════════════════════════╗
-- ║  Regression Test: a live tab does not ask questions            ║
-- ║                                                                ║
-- ║  `watch` runs a command again every second. One that asks for  ║
-- ║  something had its question up again as soon as the last was   ║
-- ║  answered, and the seat could do nothing else. The list of     ║
-- ║  commands that cannot be watched did not have them all.        ║
-- ║                                                                ║
-- ║  Types at a real seat (fixture_shell.lua).                     ║
-- ╚══════════════════════════════════════════════════════════════╝
-- Run: lua usr/lib/tests/test_watch_no_questions.lua   (from TOS-Dev)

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

print("=== a command that asks ===")
local b = bench.new({ user = "root", ui = "panels" })
local runs, real = 0, b.users.delete
b.users.delete = function(...) runs = runs + 1; return real(...) end
local out = b.cmd("watch userdel bob")
test("the question does not come up", not has(out, "Delete the account"), out)
test("...the tab says why there is nothing", has(out, "asks a question"), out)
for _ = 1, 100 do b.send() end
test("...and it is not asked later", not has(b.screen(), "Delete the account") and has(b.screen(), "asks a question"), b.screen())
test("...the answer was no", b.users.exists("bob") and runs == 0, runs)

print("=== typed as itself, it still asks ===")
b = bench.new({ user = "root", ui = "panels" })
out = b.cmd("userdel bob")
test("the question is there", has(out, "Delete the account"), out)
b.type("d")
test("...and is answered", not b.users.exists("bob"), b.screen())

print("=== what has nothing to ask ===")
-- `users` is an admin command, and none has been typed here.
b = bench.new({ user = "root", ui = "panels" })
out = b.cmd("watch users")
for _ = 1, 40 do b.send() end
test("is live as before", has(b.screen(), "LIVE") and has(b.screen(), "alice"), b.screen())

print("=== a program that Ctrl+C had to end ===")
--! One that never ends was started again a second after it was stopped, so the
--! seat was free for that second and no key closed the tab in the rest of them.
b = bench.new({ user = "root", ui = "panels", put = {
  ["/root/spin.lua"] = "local f = io.open('/root/n', 'a') f:write('x') f:close() error('interrupted', 0)" } })
out = b.cmd("watch run /root/spin.lua")
test("(it was stopped)", has(out, "^C"), out)
for _ = 1, 100 do b.send() end
test("it is not started again", b.disk.data("/root/n") == "x", b.disk.data("/root/n"))
test("...and the tab says so", has(b.screen(), "Stopped"), b.screen())
b.ctrl("q")
out = b.cmd("watch run /root/spin.lua")
test("...until it is asked for again", b.disk.data("/root/n") == "xx", b.disk.data("/root/n"))

print("=== a full-screen add-on ===")
b = bench.new({ user = "root", ui = "panels" })
test("is refused by name", has(b.cmd("watch tetris"), "Can't watch 'tetris'"))

print()
print(string.format("Results: %d passed, %d failed", passed, failed))
if failed > 0 then print("*** TESTS FAILED ***"); os.exit(1)
else print("All tests passed."); return true end
