-- ╔══════════════════════════════════════════════════════════════╗
-- ║  Regression Test: a result does not replace a file in silence ║
-- ║                                                               ║
-- ║  `decompress notes.txt.tcz` wrote over a newer notes.txt and  ║
-- ║  said "restored"; `compress`, `vault encrypt` and             ║
-- ║  `vault decrypt` replaced whatever had the name they were     ║
-- ║  given. cp and mv refuse without -f; so do these now. Told to ║
-- ║  write to the source's own name in another case, on a disk    ║
-- ║  that ignores case, compress wrote the result over the source ║
-- ║  and then deleted it as "the original".                       ║
-- ║                                                               ║
-- ║  Types at a real seat (fixture_shell.lua); only what the data ║
-- ║  card does is stood in for.                                   ║
-- ╚══════════════════════════════════════════════════════════════╝
-- Run: lua usr/lib/tests/test_output_files.lua   (from TOS-Dev)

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
local OLD, NEW = "the old text", "the text I wrote today"
-- The container the command asks for: PACK: and the bytes.
local PACK = {
  available = function() return true end,
  isPacked = function(b) return b:sub(1, 5) == "PACK:" end,
  pack = function(d) return "PACK:" .. d, "stored", #d, #d + 5 end,
  unpack = function(b) return b:sub(6) end,
}
-- And a cipher that names its passphrase, as test_keychain_rekey.lua's does.
local VAULT = {
  MAGIC = "VAULT:",
  isEncrypted = function(d) return d:sub(1, 6) == "VAULT:" end,
  encrypt = function(d, pass) return "VAULT:" .. pass .. "\0" .. d, { algo = "aes" } end,
  decrypt = function(d, pass)
    local p, plain = d:match("^VAULT:(.-)%z(.*)$")
    if p ~= pass then return nil, "MAC mismatch" end
    return plain, { algo = "aes" }
  end,
}
local function seat(put, opts)
  opts = opts or {}
  opts.put = put
  local b = bench.new(opts)
  b.K.getCompress = function() return PACK end
  package.loaded["kernel.vault"] = VAULT
  function b.at(name) return b.disk.data(HOME .. name) end
  return b
end

print("=== decompress ===")
local b = seat({ [HOME .. "n.txt"] = NEW, [HOME .. "n.txt.tcz"] = "PACK:" .. OLD })
local s = b.cmd("decompress n.txt.tcz")
test("a newer file is not replaced", b.at("n.txt") == NEW, b.at("n.txt"))
test("...the archive is still there", b.at("n.txt.tcz") == "PACK:" .. OLD)
test("...and it says why, and the way to do it", has(s, "Already exists") and has(s, "-f"), s)
s = b.cmd("decompress -f n.txt.tcz")
test("-f replaces it", b.at("n.txt") == OLD and b.at("n.txt.tcz") == nil, s)
b = seat({ [HOME .. "n.txt.tcz"] = "PACK:" .. OLD })
s = b.cmd("decompress n.txt.tcz")
test("with the name free it restores as ever", b.at("n.txt") == OLD and has(s, "restored"), s)

print("=== compress ===")
b = seat({ [HOME .. "n.txt"] = NEW, [HOME .. "n.txt.tcz"] = "PACK:" .. OLD })
s = b.cmd("compress n.txt")
test("an older archive is not replaced", b.at("n.txt.tcz") == "PACK:" .. OLD and b.at("n.txt") == NEW, s)
s = b.cmd("compress -f n.txt")
test("-f replaces it", b.at("n.txt.tcz") == "PACK:" .. NEW and b.at("n.txt") == nil, s)
b = seat({ [HOME .. "n.txt"] = NEW }, { nocase = true })
s = b.cmd("compress n.txt N.TXT")
test("the source's own name in the other case is refused", b.at("n.txt") == NEW, s)
b = seat({ [HOME .. "n.txt"] = NEW })
s = b.cmd("compress -f n.txt n.txt")
test("and so is the same name", b.at("n.txt") == NEW, s)

print("=== vault ===")
b = seat({ [HOME .. "n.txt"] = NEW, [HOME .. "keep.txt"] = OLD })
s = b.cmd("vault encrypt n.txt keep.txt opensesame")
test("encrypt does not replace a file", b.at("keep.txt") == OLD and has(s, "Already exists"), s)
s = b.cmd("vault encrypt n.txt n.vlt opensesame")
test("a free name is written", b.at("n.vlt") ~= nil and has(s, "Encrypted"), s)
s = b.cmd("vault decrypt n.vlt keep.txt opensesame")
test("nor does decrypt", b.at("keep.txt") == OLD and has(s, "Already exists"), s)
s = b.cmd("vault decrypt n.vlt keep.txt opensesame -f")
test("-f replaces it, and is not taken for the passphrase", b.at("keep.txt") == NEW, s)

print("")
print(string.format("Results: %d passed, %d failed", passed, failed))
if failed > 0 then print("*** TESTS FAILED ***"); os.exit(1) end
print("All tests passed.")
