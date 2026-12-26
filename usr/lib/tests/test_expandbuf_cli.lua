-- ╔══════════════════════════════════════════════════════════════╗
-- ║  Regression Test: the command line wraps at its own width      ║
-- ║                                                                ║
-- ║  expandBuf wraps a command's output 6 columns short on a T2+   ║
-- ║  screen, to leave room for a view tab's line-number gutter.    ║
-- ║  The command line draws no gutter, so everything it showed     ║
-- ║  through the buffer (a pipe, a status line) wrapped at 74 on   ║
-- ║  an 80-column screen: sudo's 78-character usage broke in two   ║
-- ║  on the headless machine. The full interface keeps the room.   ║
-- ╚══════════════════════════════════════════════════════════════╝
-- Run: lua usr/lib/tests/test_expandbuf_cli.lua   (from TOS-Dev)

local passed, failed = 0, 0
local function test(name, cond, detail)
  if cond then passed = passed + 1; print("  PASS: " .. name)
  else
    failed = failed + 1
    print("  FAIL: " .. name .. (detail ~= nil and ("  (" .. tostring(detail) .. ")") or ""))
  end
end

package.path = "tos/?.lua;tos/?/init.lua;" .. package.path
package.loaded["computer"] = { uptime = function() return 0 end, freeMemory = function() return 1e6 end }
package.loaded["component"] = { list = function() return function() end end, proxy = function() end }
local helpers = require("shell.panels.helpers")

local usage = "Usage: sudo <command> | sudo -s | sudo -k | sudo setup [admin|root] | sudo off"
local function rows(S)
  local out = helpers.expandBuf(S, { { usage, 1 } })
  return #out, out
end

print("=== a 78-character line on an 80-column T2 screen ===")
local n = rows({ W = 80, tier = 2, isCLI = true })
test("at the command line it stays one line", n == 1, n)
local n2 = rows({ W = 80, tier = 2 })
test("in the full interface it still leaves the gutter room", n2 == 2, n2)
local n3 = rows({ W = 80, tier = 1, isCLI = true })
test("a T1 screen never reserved any", n3 == 1, n3)

-- A line was measured in bytes. A tree of processes has three for every
-- box-drawing character and Russian two for every letter, so such a line was
-- broken long before the screen's edge, and between the bytes of a letter.
print("=== a line that is not ASCII ===")
local tree = " │  │  └─ tetris" .. string.rep(" ", 45) .. "waiting  2.9s"
test("74 cells in 82 bytes are one line of 74", utf8.len(tree) == 74 and #tree == 82 and #helpers.wrapLine(tree, 74) == 1,
  utf8.len(tree) .. " in " .. #tree)
local entry = { tree, 1 }
local kept = helpers.expandBuf({ W = 80, tier = 2 }, { entry })
test("...and the same entry comes out, not a copy", #kept == 1 and kept[1] == entry)
local ru = string.rep("Команда не найдена, наберите help. ", 5):sub(1, -2)
local wrapped = helpers.wrapLine(ru, 50)
local whole, widest = true, 0
for _, l in ipairs(wrapped) do
  local c = utf8.len(l)
  if not c then whole = false else widest = math.max(widest, c) end
end
test("a Russian text keeps its letters whole", whole)
test("...and uses the width it has", widest > 40 and widest <= 50 and #wrapped == 4, widest .. " in " .. #wrapped)
test("...with nothing lost", table.concat(wrapped, " ") == ru)
test("a word longer than the line is cut between letters",
  table.concat(helpers.wrapLine(string.rep("ы", 70), 30), "|")
    == string.rep("ы", 30) .. "|" .. string.rep("ы", 30) .. "|" .. string.rep("ы", 10))
-- One rule for both: the same words break at the same place.
local same = true
for w = 8, 60 do
  local a = helpers.wrapLine(("a line of words, some of them longish, to break "):rep(4), w)
  local b = helpers.wrapLine(("a line of words, some of them longish, to break "):rep(4):gsub("e", "é"), w)
  if #a ~= #b then same = false end
  for i = 1, #a do if a[i]:gsub("e", "é") ~= b[i] then same = false end end
end
test("accents do not move a break", same)

print(string.format("\nResults: %d passed, %d failed", passed, failed))
if failed > 0 then print("*** TESTS FAILED ***"); os.exit(1) end
print("All tests passed.")
