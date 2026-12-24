-- ╔══════════════════════════════════════════════════════════════╗
-- ║  Regression Test: what `>` writes, and where                   ║
-- ║                                                                ║
-- ║  `echo x > "my file.txt"` was refused: the name was taken as   ║
-- ║  everything up to the first space, quotes and all. And `cat    ║
-- ║  /nope > todo.txt` wrote the words "Cannot read: /nope" over   ║
-- ║  the list and said "Output written": a command's complaints    ║
-- ║  went into the file with its output, and nobody saw them.      ║
-- ║  A command that reports through the status line (useradd)      ║
-- ║  had its refusal replaced by "Output written" altogether.      ║
-- ║                                                                ║
-- ║  Types at a real seat (fixture_shell.lua).                     ║
-- ╚══════════════════════════════════════════════════════════════╝
-- Run: lua usr/lib/tests/test_redirect_names.lua   (from TOS-Dev)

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
local HOME = "/home/alice/"

local b = bench.new({ put = { [HOME .. "todo.txt"] = "buy bread\n", [HOME .. "a.txt"] = "alpha\nbeta\n" } })
local function at(p) return b.disk.data(HOME .. p) end

print("=== the name ===")
local out = b.cmd('echo one > "my file.txt"')
test("a name in quotes is one file", at("my file.txt") == "one\n", out)
test("...and is reported by its name", has(out, "Output written to my file.txt"), out)
b.cmd("echo two >> 'my file.txt'")
test("...and can be added to", at("my file.txt") == "one\ntwo\n", at("my file.txt"))
out = b.cmd('cat < "my file.txt"')
test("...and read back with <", has(out, "one") and has(out, "two"), out)
b.cmd('echo x > my" "own.txt')
test("quotes in the middle of a name", at("my own.txt") == "x\n")
b.cmd("export OUT=there.txt")
b.cmd("echo v > $OUT")
test("a variable names the file", at("there.txt") == "v\n")
out = b.cmd('echo "a > b"')
test("a > inside quotes is still text", has(out, "a > b"), out)
out = b.cmd("cat a.txt | grep be > got.txt")
test("a pipe into a file still works", at("got.txt") == "beta\n", at("got.txt"))
out = b.cmd("echo x >")
test("no name at all is refused", has(out, "no file name"), out)

print()
print("=== what goes in ===")
out = b.cmd("cat /nope > todo.txt")
test("a command that failed does not cost the file", at("todo.txt") == "buy bread\n", at("todo.txt"))
test("...its complaint is shown", has(out, "/nope"), out)
test("...and nothing claims to be written", not has(out, "Output written"), out)
out = b.cmd("cat a.txt /nope > part.txt")
test("half an answer writes the half", at("part.txt") == "alpha\nbeta\n", at("part.txt"))
test("...and shows the complaint", has(out, "/nope"), out)
test("...and says what was written", has(out, "Output written to part.txt"), out)
out = b.cmd("cat /nope >> todo.txt")
test("adding the complaint to a file is no better", at("todo.txt") == "buy bread\n", at("todo.txt"))
out = b.cmd("cat /nope a.txt | grep a > piped.txt")
test("a complaint does not go down a pipe either", at("piped.txt") == "alpha\nbeta\n", at("piped.txt"))
test("...and is still seen", has(out, "/nope"), out)
out = b.cmd("type a.txt /nope > typed.txt")
test("type is cat by its other name", at("typed.txt") == "alpha\nbeta\n", at("typed.txt"))
out = b.cmd("dir a.txt /nope > dir.txt")
test("...and dir is ls", has(at("dir.txt"), "a.txt") and not has(at("dir.txt"), "/nope") and has(out, "/nope"),
  at("dir.txt"))
out = b.cmd("cat /nope > x.txt && echo yes")
test("and the line counts as failed", not has(out, "yes"), out)
out = b.cmd("cat a.txt | cat /nope")
test("the last command in a pipe still says what went wrong", has(out, "/nope"), out)
b.disk.put(HOME .. "none.txt", "")
out = b.cmd("cat none.txt | wc")
test("an empty file down a pipe is no lines", has(out, "0 lines") and has(out, "0 bytes"), out)
b.cmd("cat none.txt > none2.txt")
test("...and into a file is an empty file", at("none2.txt") == "", at("none2.txt"))
b.cmd("mkdir made > log.txt")
test("a report is output like any other", at("made") == "<dir>" and has(at("log.txt"), "Created"), at("log.txt"))

print()
print("=== a command that reports on the status line ===")
do
  local r = bench.new({ user = "root" })
  local said = r.cmd("userdel nobody > /root/log.txt")
  test("its refusal is seen", has(said, "nobody") or has(said, "ser"), said)
  test("...and is not in the file", r.disk.data("/root/log.txt") == nil, r.disk.data("/root/log.txt"))
end

print()
print(string.format("Results: %d passed, %d failed", passed, failed))
if failed > 0 then print("*** TESTS FAILED ***"); os.exit(1)
else print("All tests passed."); return true end
