-- ╔══════════════════════════════════════════════════════════════╗
-- ║  Regression Test: a screen that changes size under the shell   ║
-- ║                                                                ║
-- ║  `screen res 50x16` applied at once, and both shells went on   ║
-- ║  using the height they had at login. In the command line the   ║
-- ║  prompt and everything printed went to rows below the glass,   ║
-- ║  which looks frozen. In the editor ^Q asked "Save? [y]es [n]o" ║
-- ║  down there too: nothing seemed to happen, and an `n` typed    ║
-- ║  next closed the file without saving it. A broken screen block ║
-- ║  does the same to the command line.                            ║
-- ╚══════════════════════════════════════════════════════════════╝
-- Run: lua usr/lib/tests/test_live_resize.lua   (from TOS-Dev)

local passed, failed = 0, 0
local function test(name, cond, detail)
  if cond then passed = passed + 1; print("  PASS: " .. name)
  else
    failed = failed + 1
    print("  FAIL: " .. name .. (detail ~= nil and ("  (" .. tostring(detail) .. ")") or ""))
  end
end
local function has(s, w) return s:find(w, 1, true) ~= nil end

local bench = dofile("usr/lib/tests/fixture_shell.lua")
local function machine(ui)
  local cfg = {}
  return bench.new({ user = "root", ui = ui, put = { ["/root/n.txt"] = "mine" },
    config = { get = function(k) return cfg[k] end, set = function(k, v) cfg[k] = v end,
               save = function() return true end, deviceType = function() return "computer" end } })
end
local function run(b, line) b.type(line); b.key("enter") end

print("=== the command line ===")
local b = machine("cli")
run(b, "screen res 50x16")
test("the screen is 50 by 16", b.glass.W == 50 and b.glass.H == 16)
run(b, "ls /"); run(b, "whoami")
local rows = b.rows()
test("what the next commands print is on it", has(b.screen(), "root (ROOT)"), b.screen())
test("...with the prompt under it", has(table.concat(rows, "\n", 1, 15), "root:/$"))
test("...and the bar on the last row", has(rows[16], "[exit]"), rows[16])
run(b, "screen res 80x25"); run(b, "whoami")
test("and back up again", has(b.screen(), "root (ROOT)") and has(b.rows()[25], "[exit]"), b.screen())

b.D.getGpu().setResolution(60, 14)
b.send("screen_resized", "screen0", 60, 14)
test("a screen that loses a block keeps its prompt",
  has(table.concat(b.rows(), "\n", 1, 13), "root:/$") and has(b.rows()[14], "[exit]"), b.screen())

print("=== the panels ===")
b = machine("panels")
run(b, "screen res 50x16")
run(b, "edit /root/n.txt")
b.type("xx"); b.ctrl("q")
test("^Q in the editor asks where it can be read", has(b.rows()[16], "Save? [y]es [n]o"), b.screen())
b.type("c")
test("...and c goes back to the file", has(b.screen(), "xxmine"), b.screen())
b.ctrl("q"); b.type("y")
test("...and y saves it", b.disk.data("/root/n.txt") == "xxmine")
run(b, "cli"); run(b, "ls /"); run(b, "whoami")
test("`cli` from there is on the glass as well", has(b.screen(), "root (ROOT)"), b.screen())

print("=== a resolution nobody can read ===")
do
  local saved = {}
  local b2 = bench.new({ user = "root", config = { get = function(k) return saved[k] end,
    set = function(k, v) saved[k] = v; return true end, save = function() return true end } })
  local w, h = b2.D.getSize()
  local s = b2.cmd("screen res 5x5")
  test("5x5 is refused", has(s, "smallest is 50x16") and saved.screenRes == nil, s)
  local w2, h2 = b2.D.getSize()
  test("...and the screen is as it was", w == w2 and h == h2, tostring(w2) .. "x" .. tostring(h2))
  b2.cmd("screen res 50x16")
  test("50x16 is not", saved.screenRes == "50x16", saved.screenRes)
end

print()
print(string.format("Results: %d passed, %d failed", passed, failed))
if failed > 0 then print("*** TESTS FAILED ***"); os.exit(1) end
print("All tests passed.")
