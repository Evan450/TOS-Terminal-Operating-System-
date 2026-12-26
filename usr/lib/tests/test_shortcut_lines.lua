-- SPDX-License-Identifier: GPL-3.0-or-later
-- Copyright (C) 2026 Discover! Interactive
-- ╔══════════════════════════════════════════════════════════════╗
-- ║  Test: a shortcut's whole line runs, wherever it is opened     ║
-- ║                                                                ║
-- ║  `desktop open G` hands its line to the shell. Inside a chain, ║
-- ║  a pipe or a live tab it ran the first command of it and       ║
-- ║  dropped what came after && or |; and what a live tab named    ║
-- ║  was run in place of the next line a person typed.             ║
-- ╚══════════════════════════════════════════════════════════════╝
-- Run: lua usr/lib/tests/test_shortcut_lines.lua   (from the TOS-Dev root)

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

local put = { ["/home/alice/src/gate.txt"] = "one\ntwo\n" }

print("=== A shortcut's line, in a chain and in a pipe ===")
do
  local b = bench.new({ ui = "cli", put = put })
  b.cmd('desktop add G "cd ~/src && cat gate.txt"')
  b.cmd("cd ~")
  local out = b.cmd("desktop open G")
  test("on a line of its own", out:find("one", 1, true), out)
  b.cmd("cd ~")
  out = b.cmd("desktop open G && echo after")
  test("before &&: all of it runs, and then the rest", out:find("one.*after"), out)
  b.cmd("cd ~")
  out = b.cmd("desktop open G | grep two")
  test("into a pipe: its output, all of it", out:find("two", 1, true) and not out:find("one", 1, true), out)
  b.cmd("cd ~")
  b.cmd("desktop open G > got.txt")
  test("into a file", (b.disk.data("/home/alice/got.txt") or ""):find("one\ntwo", 1, true) == 1,
       b.disk.data("/home/alice/got.txt"))
  b.cmd('desktop add P "cat src/gate.txt | grep two"')
  b.cmd("cd ~")
  out = b.cmd("desktop open P || echo no")
  test("a shortcut that is a pipe itself", out:find("two", 1, true) and not out:find("one", 1, true)
       and not out:find("no", 1, true), out)
end

print("\n=== In a live tab ===")
do
  local b = bench.new({ ui = "panels", put = put })
  b.cmd('desktop add G "cat src/gate.txt"')
  b.cmd("watch desktop open G")
  for _ = 1, 40 do b.send(); b.glass.clock = b.glass.clock + 0.1 end
  local shown = b.screen()
  test("`watch desktop open G` shows what it prints", shown:find("one", 1, true), shown)
  b.S.activeTab = 1
  b.cmd("echo typed by hand")
  test("and the next line typed is the one that runs", b.screen():find("typed by hand", 1, true), b.screen())
end

print()
print(("Results: %d passed, %d failed"):format(passed, failed))
if failed == 0 then print("All tests passed.") end
os.exit(failed == 0 and 0 or 1)
