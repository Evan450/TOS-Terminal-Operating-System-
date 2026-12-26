-- SPDX-License-Identifier: GPL-3.0-or-later
-- Copyright (C) 2026 Discover! Interactive
-- ╔══════════════════════════════════════════════════════════════╗
-- ║  Test: `why` after a line the shell itself turned down         ║
-- ║                                                                ║
-- ║  `why` reads one record, S.lastFailure, and only a command's   ║
-- ║  own red line filled it. What the executor refuses, and what a ║
-- ║  command reports through the status row, failed as well: `cat  ║
-- ║  < nofile`, then `why`, said that nothing had failed.          ║
-- ╚══════════════════════════════════════════════════════════════╝
-- Run: lua usr/lib/tests/test_why_refused_lines.lua   (from the TOS-Dev root)

local passed, failed = 0, 0
local function test(name, cond, detail)
  if cond then passed = passed + 1; print("  PASS: " .. name)
  else
    failed = failed + 1
    print("  FAIL: " .. name .. (detail ~= nil and ("  (" .. tostring(detail) .. ")") or ""))
  end
end

local here = ((arg and arg[0]) or ""):gsub("[^/\\]*$", "")
local bench = assert(loadfile(here .. "fixture_shell.lua") or loadfile("usr/lib/tests/fixture_shell.lua"))()

print("=== `why` after a line that was turned down ===")
local b = bench.new({ ui = "cli", user = "root" })
b.disk.put("/root/src"); b.cmd("cd /root")

for _, c in ipairs({
  { "cat < nofile",      "No such file: nofile", "cat" },
  { "whoami &&",         "nothing after &&",     "whoami" },
  { "echo hi >",         "no file name after >", "echo" },
  { "echo hi > src",     "src is a folder",      "echo" },
  { "umount /mnt/none",  "/mnt/none",            "umount" },
}) do
  b.cmd("whoami")
  local said = b.cmd(c[1])
  test("`" .. c[1] .. "` says why not", said:find(c[2], 1, true), said)
  local out = b.cmd("why")
  test("and `why` knows it, by its command", out:find(c[3] .. " failed", 1, true) and out:find(c[2], 1, true), out)
end

b.cmd("cat gone.txt")
b.cmd("cat < nofile")
local out = b.cmd("why")
test("it is the last line that is explained, not the one before", out:find("nofile", 1, true)
     and not out:find("gone.txt", 1, true), out)
b.cmd("whoami")
out = b.cmd("why")
test("after a line that worked there is nothing to explain", out:find("Nothing has failed", 1, true), out)
out = b.cmd("cat < nofile || echo rescued")
test("|| still sees the failure", out:find("rescued", 1, true), out)
out = b.cmd("why")
test("and one that was rescued is not the last word", out:find("Nothing has failed", 1, true), out)
out = b.cmd("cat < nofile && echo went on")
test("&& stops there", not out:find("went on\n?$"), out)

local p = bench.new({ ui = "panels", user = "root" })
p.cmd("whoami &&")
test("the full interface shows the refusal", p.screen():find("nothing after &&", 1, true), p.screen())
p.cmd("why")
test("and explains it", p.screen():find("whoami failed", 1, true), p.screen())

print()
print(("Results: %d passed, %d failed"):format(passed, failed))
if failed == 0 then print("All tests passed.") end
os.exit(failed == 0 and 0 or 1)
