-- ╔══════════════════════════════════════════════════════════════╗
-- ║  Regression Test: a name put on a command line stays a name    ║
-- ║                                                                ║
-- ║  The menus, the Desktop, Actions and `open` build command      ║
-- ║  lines, with a file's name or an answer in quotes. The parts   ║
-- ║  of the shell that look for && || | > and $ did not know that  ║
-- ║  \" inside "..." does not end it, so the rest of a name with   ║
-- ║  both quotes in it was read as commands: a file somebody left  ║
-- ║  in /public ran what it was called, as whoever opened it.      ║
-- ║                                                                ║
-- ║  Types at a real seat (fixture_shell.lua).                     ║
-- ╚══════════════════════════════════════════════════════════════╝
-- Run: lua usr/lib/tests/test_name_on_a_line.lua   (from TOS-Dev)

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
local b = bench.new({ user = "root", ui = "panels" })
local quoteWord = require("shell.panels.helpers").quoteWord

--- What the line prints.
local function given(line)
  b.S.lastOut, b.S.outLines = nil, nil
  b.paste(line); b.key("enter")
  local one = b.S.lastOut and b.S.lastOut[1]
  if not one and b.S.outLines then one = b.S.outLines[1] and b.S.outLines[1][1] end
  while #b.S.tabs > 1 do b.ctrl("q") end
  return one
end

print("=== a word in quotes ===")
for _, word in ipairs({ "plain", "a b", "it's", 'say "hi"', "$HOME", "it's $HOME", "it's '$HOME", "a&&b", "back\\slash",
  [[it's "&& mkdir /pwned && echo "]], [[it's "|| mkdir /pwned || "]], [[it's "| mkdir /pwned | "]],
  [[it's "> /pwned "]], [[it's "< /pwned "]] }) do
  local out = given("echo " .. quoteWord(word))
  test(word, out == word, quoteWord(word) .. " -> " .. tostring(out))
end
do
  math.randomseed(58)
  local parts = { "'", '"', "\\", "$HOME", "${HOME}", "&&", "||", "|", ">", "<", " ", "a", "b", ";", "{x}", "я" }
  local bad
  for _ = 1, 300 do
    local t = { "w" }
    for i = 1, math.random(1, 8) do t[#t + 1] = parts[math.random(#parts)] end
    t[#t + 1] = "z"
    local word = table.concat(t)
    local out = given("echo " .. quoteWord(word))
    if out ~= word then bad = bad or (quoteWord(word) .. " -> " .. tostring(out)) end
  end
  test("300 mixed ones", bad == nil, bad)
end
test("nothing was made on the way", not b.disk.exists("/pwned"))

print("=== a file somebody named so ===")
for _, name in ipairs({ '"|| mkdir pwned.txt', "a&&mkdir pwned.txt", "$HOME.txt", "it's a.txt", "x&y.txt" }) do
  local s = bench.new({ user = "root", ui = "panels", put = { ["/public/" .. name] = "hello\n" } })
  s.S.ctxPath, s.S.ctxFile = "/public/" .. name, { name = name }
  local line
  require("shell.panels.context").execute(s.S, "ctx_open:cat", nil, function(l) line = l end)
  s.type("cd /tmp"); s.key("enter")
  s.S.lastOut = nil
  s.paste(line); s.key("enter")
  test("opened from its menu: " .. name, s.S.lastOut and s.S.lastOut[1] == "hello", s.S.lastOut and s.S.lastOut[1])
  test("...and nothing else done", not s.disk.exists("/tmp/pwned.txt"))
end

print("=== a line it tells you to type ===")
do
  local name = "a&&mkdir pwned.txt"
  local s = bench.new({ user = "root", ui = "cli", put = { ["/public/" .. name] = "hello\n" } })
  local said = s.cmd("open " .. quoteWord("/public/" .. name)):gsub("%s+", " ")
  test("the editor's", said:find("edit '/public/" .. name .. "'", 1, true), said)
  s = bench.new({ user = "root", ui = "panels", put = { ["/public/" .. name] = "hello\n" } })
  s.S.lastOut, s.S.outLines = nil, nil
  s.type("cd /public"); s.key("enter")
  s.type("open with " .. quoteWord(name)); s.key("enter")
  said = s.screen():gsub("%s+", " ")
  test("another program for a file", said:find("open with '" .. name .. "' ", 1, true), said)
end

print("=== as it is typed ===")
test("a bar after a backslash is a bar", given("echo a\\|b") == "a|b", b.S.lastOut and b.S.lastOut[1])
test("...and so are two", given("echo a\\|\\|b \\&\\& c") == "a||b && c")
test("a dollar after a backslash is a dollar", given('echo "\\$HOME"') == "$HOME" and given("echo \\$HOME") == "$HOME")
test("a name in double quotes is looked up, apostrophe or not", given([[echo "it's $HOME"]]) == "it's /root")
test("...and not in single ones", given("echo 'a $HOME'") == "a $HOME")
test("a line that ends in a backslash", given("echo a\\") == "a\\")

print()
print(string.format("Results: %d passed, %d failed", passed, failed))
if failed > 0 then print("*** TESTS FAILED ***"); os.exit(1)
else print("All tests passed."); return true end
