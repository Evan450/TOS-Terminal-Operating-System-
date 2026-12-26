-- ╔══════════════════════════════════════════════════════════════╗
-- ║  Test: the menu of a folder in the file list, and its size     ║
-- ║                                                               ║
-- ║  A right-click on a folder brought up the menu of a file:      ║
-- ║  View and Edit came first, and could only answer "Cannot       ║
-- ║  read" and "is a folder, not a file". There was no way in it   ║
-- ║  to open the folder.                                           ║
-- ║                                                               ║
-- ║  Properties adds up what is in it. It never let anybody else   ║
-- ║  have a turn, and `du` added everything up twice: 23 seconds   ║
-- ║  for a whole disk and one more (headless machine, 2026-12-26). ║
-- ╚══════════════════════════════════════════════════════════════╝
-- Run: lua usr/lib/tests/test_folder_menu.lua   (from the TOS-Dev root)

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
local function has(s, w) return tostring(s):find(w, 1, true) ~= nil end

local put = {}
for i = 1, 20 do put[string.format("/home/alice/box/f%02d.txt", i)] = ("x"):rep(100) end
for i = 1, 5 do put[string.format("/home/alice/box/deep/g%02d.txt", i)] = ("x"):rep(1000) end
local b = bench.new({ user = "alice", ui = "panels", put = put })
local S = b.S
b.cmd("cd /home/alice")
if S.tabs[1].view == "tiles" then b.key("f2") end

--- The menu of the row called `name`, as a right-click has it.
local function menuOf(name)
  for i, f in ipairs(S.browser.files) do if f.name == name then S.browser.sel = i end end
  require("shell.panels.context").open(S)
  local by = {}
  for i, it in ipairs(S.ctxItems) do if it.label then by[it.label] = i end end
  return by
end
local function choose(by, label) S.ctxSel = by[label] or 1; b.key("enter") end

print("=== a folder is opened, not viewed ===")
local by = menuOf("box")
test("setup: the row is the folder", S.ctxFile and S.ctxFile.dir, S.ctxFile and S.ctxFile.name)
test("Open is the first thing there", by["Open"] == 1, S.ctxItems[1].label)
test("View and Edit are not offered", not by["View"] and not by["Edit"])
test("the command beside it is the one that goes there", S.ctxItems[1].cmd == "cd FILE", S.ctxItems[1].cmd)
choose(by, "Open")
test("it goes into the folder", S.cwd == "/home/alice/box" and S.browser.path == S.cwd, S.cwd)
by = menuOf("f01.txt")
test("a file has View and Edit as before", by["View"] == 1 and by["Edit"] and not by["Open"])
S.ctxOpen = false

print("\n=== Properties of a folder ===")
b.cmd("cd /home/alice")
local proc = package.loaded["kernel.process"]
local was, turns = proc.yieldCooperative, 0
proc.yieldCooperative = function() turns = turns + 1 end
choose(menuOf("box"), "Properties")
proc.yieldCooperative = was
local front = S.tabs[S.activeTab]
local text = {}
for _, l in ipairs(front.content or {}) do text[#text + 1] = l[1] end
text = table.concat(text, "\n")
test("it says how much is in it, folders and all", has(text, "6K  (25 files)"), text)
test("the others have a turn while it counts", turns >= 25, turns)
b.ctrl("q")

print("\n=== du looks at each file once ===")
local size, asked = S.F.size, 0
S.F.size = function(...) asked = asked + 1; return size(...) end
local out = b.cmd("du box")
S.F.size = size
test("the total is what is in it", has(out, "6K  /home/alice/box (total)"), out)
test("a folder in it has its own line", has(out, "4K  deep"), out)
test("25 files, asked 25 times", asked == 25, asked)
b.ctrl("q")
out = b.cmd("du box/f01.txt")
test("a file by itself", has(out, "100B  /home/alice/box/f01.txt (total)"), out)

print()
print(string.format("Results: %d passed, %d failed", passed, failed))
if failed > 0 then os.exit(1) end
print("All tests passed.")
