-- ╔══════════════════════════════════════════════════════════════╗
-- ║  Regression Test: redirects, pipes and && where the error      ║
-- ║  colour is not a colour of its own                             ║
-- ║                                                                ║
-- ║  A command says that it failed by printing in the error        ║
-- ║  colour. On a Tier 1 screen every colour in the theme is white,║
-- ║  so everything a command printed was a complaint: `echo hi >   ║
-- ║  f` wrote no file and said so, a pipe passed nothing on, and   ║
-- ║  `echo a && echo b` never said b. The plasma theme on a Tier 2 ║
-- ║  card is the same (both snap to one red), and solarized makes  ║
-- ║  a warning a failure.                                          ║
-- ║                                                                ║
-- ║  Typed at a real seat; the glass only answers its colour depth.║
-- ╚══════════════════════════════════════════════════════════════╝
-- Run: lua usr/lib/tests/test_one_colour_screen.lua   (from TOS-Dev)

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

for _, case in ipairs({
  { "a Tier 1 screen", 1, 50, 16 },
  { "the plasma theme on a Tier 2 card", 4, 80, 25, "plasma" },
  { "the solarized theme on a Tier 2 card", 4, 80, 25, "solarized" },
  { "a Tier 3 card", 8, 80, 25 },
}) do
  local name, depth, w, h, preset = table.unpack(case)
  print("=== " .. name .. " ===")
  local b = bench.new({ user = "alice", w = w, h = h, put = { ["/home/alice/two.txt"] = "one\ntwo\n" },
    before = function(b)
      b.glass.gpu.getDepth = function() return depth end
      local D = require("kernel.display")
      D.init(b.glass.gpu, w, h)
      if preset then D.setTheme(require("kernel.theme").preset(preset)) end
    end })
  local out = b.cmd("echo hi > f.txt")
  test("a redirect writes the file", b.disk.data("/home/alice/f.txt") == "hi\n", out)
  out = b.cmd("cat two.txt | wc")
  test("a pipe passes the output on", has(out, "2 lines"), out)
  out = b.cmd("echo aa && echo bb")
  test("&& goes on after a command that worked", has(out, "bb"), out)
  out = b.cmd("cat nope && echo bb")
  test("...and stops after one that failed", not has(out, "bb"), out)
  b.cmd("cat nope > f.txt")
  test("a complaint is still kept out of the file", b.disk.data("/home/alice/f.txt") == "hi\n",
    b.disk.data("/home/alice/f.txt"))
  out = b.cmd("echo fine"); out = b.cmd("why")
  test("`why` does not call it a failure", not has(out, "echo failed"), out)
  -- Anything but 0 is white on a one-colour screen, so nothing may go dark.
  local T = b.D.getTheme()
  test("nothing on it turned black", T.error ~= 0 and T.dim ~= 0)
  test("a warning is not a failure", T.error ~= T.warning)
  print()
end

print(string.format("Results: %d passed, %d failed", passed, failed))
if failed > 0 then print("*** TESTS FAILED ***"); os.exit(1)
else print("All tests passed."); return true end
