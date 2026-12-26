-- ╔══════════════════════════════════════════════════════════════╗
-- ║  Regression Test: a package's command run by something else    ║
-- ║                                                                ║
-- ║  Typed at the prompt, a script wrapped as a command shows what ║
-- ║  it says with `print`. `watch`, the tape menu and the kiosk    ║
-- ║  run commands themselves and gave the print nowhere to go: an  ║
-- ║  empty tab, "(no output)", a kiosk that did nothing. The kiosk ║
-- ║  did not hand it the folder either, so `cat`-like tools looked ║
-- ║  in the root, and it called Ctrl+C an error.                   ║
-- ║                                                                ║
-- ║  The tape menu also made itself a second command table, which  ║
-- ║  took the first one's place: after one use the shell's own     ║
-- ║  command files were no longer given back before a program.     ║
-- ║                                                                ║
-- ║  Real kernel.pkg, sandbox, command files and kiosk.            ║
-- ╚══════════════════════════════════════════════════════════════╝
-- Run: lua usr/lib/tests/test_run_by_others.lua   (from TOS-Dev)

local passed, failed = 0, 0
local function test(name, cond, detail)
  if cond then passed = passed + 1; print("  PASS: " .. name)
  else
    failed = failed + 1
    print("  FAIL: " .. name .. (detail ~= nil and ("  (" .. tostring(detail) .. ")") or ""))
  end
end
local function has(s, w) return tostring(s):find(w, 1, true) ~= nil end

local bench = dofile("usr/lib/tests/fixture_shell.lua")
local GREET = [[return { commands = { greet = function(args, o)
  print("printed for", args[1])
  if args[1] == "file" then
    local f = io.open("note.txt")
    print(f and "found the note" or "no note here")
  end
  if args[1] == "stop" then error("interrupted", 0) end
end } }]]
local put = {
  ["/usr/modules/greet/.keep"] = "",
  ["/mnt/d/greet/package.lua"] = 'return { name = "greet", version = "1.0.0", kind = "command",'
    .. ' files = { "/usr/modules/greet/init.lua" }, commands = { greet = "/usr/modules/greet/init.lua" },'
    .. ' capabilities = { "fs.read", "compat.io" } }',
  ["/mnt/d/greet/usr/modules/greet/init.lua"] = GREET,
}
local real = print
local function quietly(fn, ...)          -- OpenComputers has no print of its own
  _G.print = function() end
  local r = table.pack(pcall(fn, ...))
  _G.print = real
  if not r[1] then error(r[2], 0) end
  return table.unpack(r, 2, r.n)
end

print("=== watch ===")
do
  local b = bench.new({ user = "root", ui = "panels", put = put })
  b.cmd("pkg install /mnt/d/greet --allow-unverified")
  local s = quietly(b.cmd, "watch greet you")
  local tab = {}
  for _, t in ipairs(b.S.tabs) do
    if has(t.label or "", "watch") then
      for _, l in ipairs(t.content or {}) do tab[#tab + 1] = l[1] end
    end
  end
  test("the tab shows what the command printed", has(table.concat(tab, "\n"), "printed for"),
    #tab .. " lines\n" .. s)
end

print("=== the tape menu ===")
do
  local b = bench.new({ user = "root", put = put })
  b.cmd("pkg install /mnt/d/greet --allow-unverified")
  local comp = package.loaded["component"]
  local list, proxy = comp.list, comp.proxy
  comp.list = function(kind, ...)
    if kind == "tape_drive" then
      local done; return function() if not done then done = true; return "tape0" end end
    end
    return list(kind, ...)
  end
  comp.proxy = function(a, ...)
    if a == "tape0" then return { isReady = function() return true end, getSize = function() return 9 end } end
    return proxy(a, ...)
  end
  local got, builds = {}, 0
  local cmds = require("shell.panels.commands")
  local build = cmds.build
  cmds.build = function(...) builds = builds + 1; return build(...) end
  package.loaded["shell.launcher"] = {
    readTapeMenuFromDrive = function() return { items = {} } end,
    run = function(opts)
      for _, line in ipairs({ "greet you", "echo hello", "greet stop" }) do
        local t = {}
        for _, l in ipairs(opts.runLine(line)) do t[#t + 1] = l[1] end
        got[line] = table.concat(t, "\n")
      end
    end,
  }
  quietly(function()
    b.type("tape-menu"); b.key("enter"); b.type("pw"); b.key("enter")
  end)
  test("an item shows what the command printed", has(got["greet you"], "printed for"), got["greet you"])
  test("...and a built-in runs as before", got["echo hello"] == "hello", got["echo hello"])
  test("one stopped with Ctrl+C is not an error", has(got["greet stop"], "^C")
    and not has(got["greet stop"], "Error"), got["greet stop"])
  test("the shell keeps its one command table", builds == 0, builds)
end

print("=== the kiosk ===")
do
  local b = bench.new({ user = "root", put = put })
  b.cmd("pkg install /mnt/d/greet --allow-unverified")
  b.disk.put("/public/note.txt", "hello\n")
  b.disk.put("/etc/kiosk.cfg", require("kernel.serialize").encode({ allowed = { "greet" } }))
  assert(b.users.create("root", "kiosk", "kioskpw1", 1))
  _G._TOS.process, _G._TOS.display = package.loaded["kernel.process"], b.D
  local keys = {}
  package.loaded["computer"].pullSignal = function()
    local k = table.remove(keys, 1) or { 4, 32 }                 -- Ctrl+D when done
    if k == "look" then keys.seen = b.screen(); k = { 0, 0 } end
    return "key_down", "kb", k[1], k[2]
  end
  local function kiosk(line)
    for i = 1, #line do keys[#keys + 1] = { line:byte(i), 0 } end
    keys[#keys + 1] = { 13, 28 }; keys[#keys + 1] = "look"
    local sess = b.users.sessionFor("kiosk")
    sess.home = "/public"
    local token = b.users.registerSession(sess)
    b.proc.session, b.proc.token, b.proc.principal = sess, token, nil
    quietly(require("shell.kiosk").run, b.K, token)
    return keys.seen
  end
  local s = kiosk("greet file")
  test("it shows what the command printed", has(s, "printed for"), s)
  test("...and the command is in the kiosk's folder", has(s, "found the note"), s)
  s = kiosk("greet stop")
  test("Ctrl+C is not an error there", has(s, "^C") and not has(s, "Error"), s)
end

print(string.format("\n  Results: %d passed, %d failed\n", passed, failed))
if failed > 0 then print("*** TESTS FAILED ***"); os.exit(1) end
print("All tests passed.")
