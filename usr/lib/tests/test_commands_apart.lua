-- ╔══════════════════════════════════════════════════════════════╗
-- ║  Regression Test: commands in files of their own               ║
-- ║                                                                ║
-- ║  commands/core.lua is in the minimal system, which has to fit  ║
-- ║  a 1 MB drive beside OpenOS, and it had grown past that. menu, ║
-- ║  keys and profile change things the minimal system does not    ║
-- ║  have, and screendump is for a bug report, so they moved out.  ║
-- ║  `vault` followed: kernel/vault.lua is not there either.       ║
-- ║  They have to work as before in both interfaces, and say why   ║
-- ║  where their files are not.                                    ║
-- ╚══════════════════════════════════════════════════════════════╝
-- Run: lua usr/lib/tests/test_commands_apart.lua   (from TOS-Dev)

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

for _, ui in ipairs({ "cli", "panels" }) do
  print("=== " .. ui .. " ===")
  local b = bench.new({ user = "alice", ui = ui })
  local s = b.cmd("menu list")
  test("menu list", has(s, "No menu edits"), s)
  s = b.cmd("menu add Disk df in System")
  test("menu add writes the person's own list", has(b.disk.data("/home/alice/.menu.cfg"), "Disk"), s)
  s = b.cmd("keys list")
  test("keys list", has(s, "quit"), s)
  if ui == "panels" then b.ctrl("q") end      -- it is long enough for a tab
  s = b.cmd("keys set quit F4")
  test("keys set is kept", has(b.disk.data("/home/alice/.keys.cfg"), "F4"), s)
  s = b.cmd("profile show")
  test("profile show", has(s, "startup"), s)
  s = b.cmd("profile env COLOUR blue")
  test("profile env is kept", has(b.disk.data("/home/alice/.profile.cfg"), "blue"), s)
  s = b.cmd("screendump shot.txt")
  test("screendump writes the screen", has(b.disk.data("/home/alice/shot.txt"), "TOS screendump"), s)
  -- The bench's crypto only hashes; this one needs the real one.
  local stub = package.loaded["kernel.crypto"]
  package.loaded["kernel.crypto"], package.loaded["kernel.vault"] = nil, nil
  require("kernel.crypto").init()
  b.cmd("echo meet at the well > plan.txt")
  s = b.cmd("vault encrypt plan.txt plan.vlt hunter2")
  test("vault encrypt", has(s, "Encrypted") and has(b.disk.data("/home/alice/plan.vlt"), "TVAULT")
    and not has(b.disk.data("/home/alice/plan.vlt"), "well"), s)
  s = b.cmd("vault decrypt plan.vlt plan.txt hunter2")
  test("vault keeps the file that has the name", has(s, "Already exists"), s)
  s = b.cmd("vault decrypt plan.vlt back.txt hunter2")
  test("vault decrypt", has(b.disk.data("/home/alice/back.txt"), "meet at the well"), s)
  s = b.cmd("vault decrypt nothere.vlt x.txt hunter2")
  test("vault says why it cannot read one", has(s, "No such file"), s)
  package.loaded["kernel.crypto"], package.loaded["kernel.vault"] = stub, nil
  test("none of them stays in memory", not package.loaded["shell.panels.menucmd"]
    and not package.loaded["shell.panels.vaultcmd"]
    and not package.loaded["shell.panels.screendumpcmd"]
    and not package.loaded["shell.panels.keyscmd"] and not package.loaded["shell.panels.profilecmd"])
end

print("=== a system without them ===")
do
  local b = bench.new({ user = "alice" })
  for _, m in ipairs({ "menu", "keys", "profile", "screendump", "vault" }) do
    package.preload["shell.panels." .. m .. "cmd"] = function() error("no file for it") end
  end
  for _, c in ipairs({ "menu", "keys", "profile", "screendump", "vault" }) do
    local s = b.cmd(c)
    test(c .. " says it is not there", has(s, "'" .. c .. "' is not on this system"), s)
  end
end

print()
print(string.format("Results: %d passed, %d failed", passed, failed))
if failed > 0 then print("*** TESTS FAILED ***"); os.exit(1) end
print("All tests passed.")
