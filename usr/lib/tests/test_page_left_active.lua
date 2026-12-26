-- ╔══════════════════════════════════════════════════════════════╗
-- ║  Regression Test: the shell draws where one can see it         ║
-- ║                                                                ║
-- ║  A graphics card has pages beside the one on the screen, and   ║
-- ║  a program may draw on one of them. One that was stopped, or   ║
-- ║  put behind the shell with Ctrl+B, while it did left the card  ║
-- ║  on that page. The shell got the seat back, painted itself     ║
-- ║  where nobody could see it, and the screen stayed as it was.   ║
-- ╚══════════════════════════════════════════════════════════════╝
-- Run: lua usr/lib/tests/test_page_left_active.lua   (from TOS-Dev)

local passed, failed = 0, 0
local function test(name, cond, detail)
  if cond then passed = passed + 1; print("  PASS: " .. name)
  else
    failed = failed + 1
    print("  FAIL: " .. name .. (detail ~= nil and ("  (" .. tostring(detail) .. ")") or ""))
  end
end
local here = ((arg and arg[0]) or ""):gsub("[^/\\]*$", "")
local bench = dofile(here .. "fixture_shell.lua")

for _, ui in ipairs({ "panels", "cli" }) do
  for _, mode in ipairs({ "off", "on" }) do
    print(("=== %s, TOS's own screen buffer %s ==="):format(ui, mode))
    local b = bench.new({ user = "root", ui = ui })
    require("kernel.screen").setBuffer(mode)
    b.key("back")
    local gpu = b.D.getGpu()
    -- What a program does that is cut off in the middle of a picture.
    gpu.set(1, 5, "the program")
    gpu.setActiveBuffer(gpu.allocateBuffer(80, 25))
    gpu.set(1, 6, "half of the next picture")
    b.send("tos_focus")
    b.type("echo here")
    test("the seat is back: the card shows what the shell draws", gpu.getActiveBuffer() == 0, gpu.getActiveBuffer())
    local s = b.screen()
    test("...so the prompt and what is typed can be seen", s:find("echo here", 1, true) ~= nil, s)
    test("...and nothing of the program", s:find("the program", 1, true) == nil, s)
  end
end

print()
print(string.format("Results: %d passed, %d failed", passed, failed))
if failed > 0 then print("*** TESTS FAILED ***"); os.exit(1) end
print("All tests passed.")
