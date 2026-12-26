-- ╔══════════════════════════════════════════════════════════════╗
-- ║  Regression Test: cp, mv and the file browser never lose a     ║
-- ║  file they were asked to copy, move or rename                  ║
-- ║                                                                ║
-- ║  Every case here destroyed something, on the headless machine: ║
-- ║   - `mv a b docs` and `cp a b docs` ignored `docs` and         ║
-- ║     replaced b with a;                                         ║
-- ║   - mv and cp replaced an existing file without a word, where  ║
-- ║     the manual documents "destination exists";                 ║
-- ║   - on a Windows server `cp notes.txt NOTES.TXT` left 0 bytes, ║
-- ║     and the browser's Rename to Notes.txt, answered y, removed ║
-- ║     the only copy;                                             ║
-- ║   - `mv keep.txt .` on the copy-on-write root said Moved and   ║
-- ║     removed the file (rename refused, copy onto itself a       ║
-- ║     no-op, remove);                                            ║
-- ║   - a move to a disk that filled up kept the half that fitted  ║
-- ║     and removed the original;                                  ║
-- ║   - File > New File with a name in use emptied that file;      ║
-- ║   - `cp -f` of a folder onto a folder that is there, with the  ║
-- ║     disk full, left every file it was to replace at 0 bytes;   ║
-- ║   - `cp /public/docs/ /public/bak`, as Tab leaves the name,    ║
-- ║     took bak for the copy and not for the folder to copy into. ║
-- ║                                                                ║
-- ║  Types at a real seat (fixture_shell.lua).                     ║
-- ╚══════════════════════════════════════════════════════════════╝
-- Run: lua usr/lib/tests/test_cp_mv_safety.lua   (from TOS-Dev)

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

print("=== cp and mv ===")
do
  local b = bench.new({ put = { [HOME .. "a.txt"] = "AAA", [HOME .. "b.txt"] = "BBB",
    [HOME .. "docs"] = true, [HOME .. "sub/deep/x.txt"] = "deep" } })
  local at = function(p) return b.disk.data(HOME .. p) end

  local out = b.cmd("cp a.txt b.txt docs")
  test("cp of two files into a folder copies both", at("docs/a.txt") == "AAA" and at("docs/b.txt") == "BBB", out)
  test("...and leaves the originals", at("a.txt") == "AAA" and at("b.txt") == "BBB")
  out = b.cmd("cp a.txt b.txt nofolder")
  test("cp of two files to a name that is no folder is refused", has(out, "must be a folder"), out)
  test("...and touches nothing", at("b.txt") == "BBB" and at("nofolder") == nil)
  out = b.cmd("mv a.txt b.txt nofolder")
  test("mv likewise", has(out, "must be a folder") and at("a.txt") == "AAA" and at("b.txt") == "BBB", out)

  out = b.cmd("cp a.txt b.txt")
  test("cp onto a file that exists is refused", at("b.txt") == "BBB" and has(out, "Already exists"), out)
  test("...and says how to mean it", has(out, "cp -f"), out)
  out = b.cmd("mv a.txt b.txt")
  test("mv onto a file that exists is refused", at("b.txt") == "BBB" and at("a.txt") == "AAA", out)
  out = b.cmd("cp -f a.txt b.txt")
  test("cp -f replaces it", at("b.txt") == "AAA" and has(out, "Copied"), out)
  test("...and leaves no work file behind", not has(b.cmd("ls"), ".tos"))
  b.disk.put(HOME .. "b.txt", "BBB")
  out = b.cmd("mv -f a.txt b.txt")
  test("mv -f replaces it", at("b.txt") == "AAA" and at("a.txt") == nil and has(out, "Moved"), out)

  out = b.cmd("mv b.txt c.txt")
  test("a plain rename still works", at("c.txt") == "AAA" and at("b.txt") == nil and has(out, "Moved"), out)
  out = b.cmd("mv c.txt docs")
  test("mv into a folder still works", at("docs/c.txt") == "AAA" and at("c.txt") == nil, out)
  out = b.cmd("mv docs/a.txt docs/b.txt .")
  test("mv of two files into a folder moves both", at("a.txt") == "AAA" and at("b.txt") == "BBB"
    and at("docs/a.txt") == nil, out)
  out = b.cmd("cp -r sub docs")
  test("a folder still copies into a folder", at("docs/sub/deep/x.txt") == "deep", out)
  out = b.cmd("cp -r sub sub/inner")
  test("a folder into itself is refused", at("sub/inner") == nil and has(out, "into itself"), out)
  out = b.cmd("mv nope.txt x.txt")
  test("mv of nothing says so", has(out, "No such file"), out)
  out = b.cmd("cp a.txt missing/")
  test("a folder that is not there is not made into a file", at("missing") == nil and has(out, "No such directory"), out)

  out = b.cmd("mv a.txt .")
  test("mv onto itself keeps the file", at("a.txt") == "AAA", out)
  test("...and does not say Moved", not has(out, "Moved") and has(out, "same file"), out)
  out = b.cmd("cp a.txt a.txt")
  test("cp onto itself keeps the file and does not say Copied", at("a.txt") == "AAA" and not has(out, "Copied"), out)
end

print()
print("=== a server where notes.txt and Notes.txt are one file ===")
do
  local b = bench.new({ nocase = true, put = { [HOME .. "notes.txt"] = "my notes",
    [HOME .. "other.txt"] = "other", [HOME .. "Docs/in.txt"] = "in" } })
  local at = function(p) return b.disk.data(HOME .. p) end
  local out = b.cmd("cp notes.txt NOTES.TXT")
  test("cp onto its own other spelling keeps the text", at("notes.txt") == "my notes", out)
  test("...and does not say Copied", not has(out, "Copied"), out)
  out = b.cmd("cp -f notes.txt NOTES.TXT")
  test("...with -f too", at("notes.txt") == "my notes", out)
  out = b.cmd("mv notes.txt Notes.txt")
  test("mv changes the case of the name", b.disk.nameOf(HOME .. "notes.txt") == HOME .. "Notes.txt",
    b.disk.nameOf(HOME .. "notes.txt"))
  test("...and keeps the text", at("notes.txt") == "my notes", out)
  out = b.cmd("mv notes.txt OTHER.txt")
  test("another file under another spelling is still a file that exists",
    at("other.txt") == "other" and at("notes.txt") == "my notes", out)
  out = b.cmd("cp -r docs DOCS/again")
  test("a folder into itself by another spelling is refused", at("Docs/again") == nil, out)
end

do
  -- Lua's lower() knows a-z only, so an accented letter is the case the check
  -- for "one file" cannot see. The server folds it all the same.
  local fold = function(p) return (p:gsub("\195\137", "\195\169"):lower()) end
  local b = bench.new({ nocase = fold, put = { [HOME .. "\195\169t\195\169.txt"] = "summer" } })
  local FM = require("shell.filemove")
  local from, to = HOME .. "\195\169t\195\169.txt", HOME .. "\195\137t\195\169.txt"
  test("an accented name in the other case is a file that exists", FM.put(b.securefs, from, to, { move = true }) == false)
  FM.put(b.securefs, from, to, { move = true, force = true })
  test("...and moving onto it by force does not lose it", b.disk.data(from) == "summer")
end

print()
print("=== a disk that fills up ===")
do
  local small = bench.newDisk({ room = 10 })
  local b = bench.new({ put = { [HOME .. "big.txt"] = ("x"):rep(100) },
    before = function(B) assert(B.fs.mount("/public/small", small)) end })
  local out = b.cmd("mv big.txt /public/small")
  test("a move that did not fit keeps the original", b.disk.data(HOME .. "big.txt") == ("x"):rep(100), out)
  test("...says how much fitted", has(out, "10 of 100 bytes"), out)
  test("...and takes the half copy away", small.data("/big.txt") == nil)
  small.opts.room = 10
  out = b.cmd("cp big.txt /public/small")
  test("a copy that did not fit is not called Copied", not has(out, "Copied:"), out)
  small.opts.room = nil
  small.put("/big.txt", "the old one")
  small.opts.room = 10
  out = b.cmd("cp -f big.txt /public/small")
  test("replacing a file on a full disk keeps the old one", small.data("/big.txt") == "the old one", out)
  test("...and says so", has(out, "unchanged"), out)
  small.opts.room = nil
  out = b.cmd("mv -f big.txt /public/small")
  test("a move across disks that fits still moves", small.data("/big.txt") == ("x"):rep(100)
    and b.disk.data(HOME .. "big.txt") == nil, out)
end

--! A folder a disk cannot list (a share whose machine is gone, a pool with a
--! disk out) reads as an empty one with a reason beside it, and the reason was
--! dropped here: `mv` made an empty folder, counted nothing missing, said
--! Moved, and deleted the original with all that was in it.
print()
print("=== a folder that cannot be listed ===")
do
  local other = bench.newDisk({})
  other.put("/docs/a.txt", "AAA"); other.put("/docs/sub/b.txt", "BBB")
  local b = bench.new({ user = "root", put = { ["/public/bak"] = true },
    before = function(B) assert(B.fs.mount("/public/other", other)) end })
  local list, short = other.list, "/docs"
  other.list = function(p)
    if p == short then return {}, "timeout" end
    return list(p)
  end
  local out = b.cmd("mv /public/other/docs /public/bak")
  test("mv of it deletes nothing", other.data("/docs/a.txt") == "AAA" and other.data("/docs/sub/b.txt") == "BBB", out)
  test("...does not say Moved", not has(out, "Moved"), out)
  test("...says why", has(out, "timeout"), out)
  test("...and leaves no empty folder behind", b.disk.data("/public/bak/docs") == nil)
  out = b.cmd("cp /public/other/docs /public/bak")
  test("cp of it does not say Copied", not has(out, "Copied:") and has(out, "timeout"), out)
  short = "/docs/sub"
  out = b.cmd("mv /public/other/docs /public/bak")
  test("a folder further in, likewise", other.data("/docs/sub/b.txt") == "BBB" and not has(out, "Moved"), out)
  b.disk.put("/public/bak/docs/a.txt", "old"); b.disk.put("/public/bak/docs/sub/c.txt", "c")
  out = b.cmd("cp -f /public/other/docs /public/bak")
  test("cp -f onto a folder that is there says it is not all", has(out, "Not all of it was copied")
    and has(out, "timeout"), out)
  short = "/docs"
  out = b.cmd("ls /public/other/docs")
  test("ls says that this is not all", has(out, "timeout"), out)
  short = nil
  -- Copied whole, and then the disk will not let the original go.
  local remove = other.remove
  other.remove = function() return nil, "locked" end
  out = b.cmd("mv /public/other/docs/a.txt /public/bak/a.txt")
  other.remove = remove
  test("a move that could only copy says that it copied, and why the rest is not done",
    has(out, "Copied to /public/bak/a.txt") and has(out, "could not be removed: locked")
    and not has(out, "Moved") and b.disk.data("/public/bak/a.txt") == "AAA" and other.data("/docs/a.txt") == "AAA", out)
  out = b.cmd("mv /public/other/docs /public/bak/new")
  test("back again, it moves", b.disk.data("/public/bak/new/sub/b.txt") == "BBB" and other.data("/docs") == nil, out)
end

print()
print("=== the file browser ===")
do
  local b = bench.new({ ui = "panels", nocase = true, put = { [HOME .. "notes.txt"] = "my notes", [HOME .. "keep.txt"] = "keep me",
    [HOME .. "docs"] = true } })
  test("setup: the browser can pick a file", b.select("notes.txt"), b.screen())
  local FB = require("shell.panels.filebrowser")
  local S = b.S
  local function during(fn, ...)          -- run a browser action, answering its prompts
    local co = coroutine.create(fn)
    local args = { ... }
    assert(coroutine.resume(co, S))
    for _, a in ipairs(args) do
      if coroutine.status(co) == "dead" then break end
      for i = 1, #a do
        if coroutine.status(co) ~= "dead" then
          local c = a:byte(i)
          assert(coroutine.resume(co, "key_down", "kb", c == 10 and 13 or c, c == 10 and 28 or 0, "p"))
        end
      end
    end
    return S.lastOut and S.lastOut[1] or ""
  end

  local said = during(FB.doRename, "Notes.txt\n", "y")
  test("Rename to another case keeps the file", b.disk.data(HOME .. "notes.txt") == "my notes", said)
  test("...and renames it", b.disk.nameOf(HOME .. "notes.txt") == HOME .. "Notes.txt", said)

  b.select("Notes.txt")
  said = during(FB.doRename, "keep.txt\n", "n")
  test("Rename onto another file asks, and n leaves both",
    b.disk.data(HOME .. "keep.txt") == "keep me" and b.disk.data(HOME .. "notes.txt") == "my notes", said)
  said = during(FB.doRename, "docs\n", "y")
  test("Rename onto a folder is refused", b.disk.data(HOME .. "docs") == "<dir>"
    and b.disk.data(HOME .. "notes.txt") == "my notes", said)

  said = during(FB.doNewFile, "keep.txt\n")
  test("New File with a name in use leaves that file alone", b.disk.data(HOME .. "keep.txt") == "keep me", said)
  test("...and does not say Created", not has(said, "Created"), said)
  said = during(FB.doNewFile, "fresh.txt\n")
  test("New File still makes one", b.disk.data(HOME .. "fresh.txt") == "" and has(said, "Created"), said)

  b.select("keep.txt")
  during(FB.doCopy)
  said = during(FB.doCopy, "y")
  test("F5 twice in the same folder keeps the file", b.disk.data(HOME .. "keep.txt") == "keep me", said)
  test("...and does not say Pasted", not has(said, "Pasted"), said)

  -- A disk that answers with a reason instead of names.
  local list = b.disk.list
  b.disk.list = function(p) if p == HOME .. "docs" then return {}, "timeout" end return list(p) end
  S.lastOut = nil
  FB.navigateInto(S, "docs")
  test("a folder that cannot be listed does not pass for an empty one", has(S.lastOut and S.lastOut[1], "timeout"),
    S.lastOut and S.lastOut[1])
  b.disk.list = list
  S.lastOut = nil
  FB.navigateUp(S); FB.navigateInto(S, "docs"); FB.navigateUp(S)
  test("...and an empty one says nothing", S.lastOut == nil, S.lastOut and S.lastOut[1])

  b.select("keep.txt")
  said = during(FB.doMove, ".\n", "y")
  test("F6 to the same place keeps the file", b.disk.data(HOME .. "keep.txt") == "keep me", said)
  said = during(FB.doMove, "docs\n", "y")
  test("F6 into a folder still moves", b.disk.data(HOME .. "docs/keep.txt") == "keep me"
    and b.disk.data(HOME .. "keep.txt") == nil, said)
end

print()
print("=== a folder onto a folder that is there ===")
do
  local P = "/public/"
  local b = bench.new({ user = "root", put = { [P .. "docs/a.txt"] = ("A"):rep(300), [P .. "docs/s/b.txt"] = ("B"):rep(300),
    [P .. "docs/x/in.txt"] = "in", [P .. "docs/y"] = "file y",
    [P .. "bak/docs/a.txt"] = "old a", [P .. "bak/docs/s/b.txt"] = "old b", [P .. "bak/docs/keep.txt"] = "keep",
    [P .. "bak/docs/x"] = "a file x", [P .. "bak/docs/y/in.txt"] = "deep" } })
  local at = function(p) return b.disk.data(P .. "bak/docs/" .. p) end
  b.disk.opts.room, b.disk.saysFull = 200, true
  local out = b.cmd("cp -f /public/docs /public/bak")
  test("on a full disk the old files stay", at("a.txt") == "old a" and at("s/b.txt") == "old b",
    tostring(at("a.txt")) .. ", " .. tostring(at("s/b.txt")))
  test("...and it says that it was not all copied", has(out, "Not all of it was copied"), out)
  test("...and why", has(out, "not enough space"), out)
  test("...and leaves no work file", not has(b.cmd("ls /public/bak/docs"), ".tos"))
  b.disk.opts.room = nil
  out = b.cmd("cp -f /public/docs /public/bak")
  test("with room, the files are replaced", at("a.txt") == ("A"):rep(300) and at("s/b.txt") == ("B"):rep(300), out)
  test("...and the others stay", at("keep.txt") == "keep")
  test("a file is not put over a folder, nor a folder over a file", at("x") == "a file x" and at("y/in.txt") == "deep")
  test("...and that is said too", has(out, "Not all of it was copied"), out)
end

print()
print("=== a folder that does not fit ===")
do
  local b = bench.new({ user = "root", put = { ["/public/docs/a/one.txt"] = ("A"):rep(50), ["/public/docs/b/two.txt"] = ("B"):rep(300) } })
  b.disk.opts.room, b.disk.saysFull = 200, true
  local out = b.cmd("cp /public/docs /public/new")
  test("the copy is taken away", b.disk.data("/public/new") == nil, out)
  test("the reason is given, with the file", has(out, "two.txt: not enough space"), out)
  test("...and it does not say that some were copied, and that nothing was",
    has(out, "Nothing was copied") and not has(out, "Copied 1"), out)
end

print()
print("=== a folder named with a / behind it, as Tab leaves it ===")
do
  local b = bench.new({ user = "root", put = { ["/public/docs/a.txt"] = "A", ["/public/bak"] = true } })
  local out = b.cmd("cp /public/docs/ /public/bak")
  test("cp puts it into the folder", b.disk.data("/public/bak/docs/a.txt") == "A", out)
  b.disk.put("/public/docs/a.txt", "A2")
  out = b.cmd("cp -f /public/docs/ /public/bak")
  test("...with -f too", b.disk.data("/public/bak/docs/a.txt") == "A2" and b.disk.data("/public/bak/a.txt") == nil, out)
  b.cmd("rm --hard -r /public/bak/docs"); b.cmd("mkdir /public/bak")
  out = b.cmd("mv /public/docs/ /public/bak")
  test("mv too", b.disk.data("/public/bak/docs/a.txt") == "A2" and b.disk.data("/public/docs") == nil, out)
  out = b.cmd("ls /public/bak/docs/a.txt/")
  test("ls of a file named that way shows the file", has(out, "a.txt") and not has(out, "0 items"), out)
end

print()
print("=== a file that grows while it is copied ===")
do
  local LOG = "/var/log/app.log"
  local b = bench.new({ user = "root", put = { [LOG] = ("line\n"):rep(200) } })
  local copyFile = b.fs.copyFile
  b.fs.copyFile = function(from, to)
    local ok, why = copyFile(from, to)
    if from == LOG then b.disk.put(LOG, b.disk.data(LOG) .. "one more\n") end
    return ok, why
  end
  local out = b.cmd("cp " .. LOG .. " /root/one.log")
  test("the copy is what was there when it began", b.disk.data("/root/one.log") == ("line\n"):rep(200), out)
  out = b.cmd("cp -r /var/log /root/logs")
  test("...in a folder too", has(tostring(b.disk.data("/root/logs/app.log")), "line"), out)
  local small = bench.newDisk({})
  assert(b.fs.mount("/public/small", small))
  out = b.cmd("mv " .. LOG .. " /public/small/app.log")
  test("a move does not throw the new lines away", has(b.disk.data(LOG), "one more"), out)
  test("...and says why it stopped", has(out, "changed while"), out)
  b.fs.copyFile = copyFile
end

print()
print(string.format("Results: %d passed, %d failed", passed, failed))
if failed > 0 then print("*** TESTS FAILED ***"); os.exit(1)
else print("All tests passed."); return true end
