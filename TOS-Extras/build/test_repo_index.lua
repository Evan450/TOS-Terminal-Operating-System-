-- ╔══════════════════════════════════════════════════════════════╗
-- ║  Regression Test: the Optional Utilities remote index           ║
-- ║                                                                ║
-- ║  programs.cfg is what `pkg fetch` reads over an internet card,  ║
-- ║  and it is PUBLISHED -- so an index that advertises a file the  ║
-- ║  published tree does not have is a download that fails on       ║
-- ║  someone else's machine, where we cannot see it. Everything     ║
-- ║  here is checkable from the built tree, so it is checked.       ║
-- ╚══════════════════════════════════════════════════════════════╝
-- Run: lua build/test_repo_index.lua   (from the TOS-Extras root)

local passed, failed = 0, 0
local function test(name, cond)
  if cond then passed = passed + 1; print("  PASS: " .. name)
  else failed = failed + 1; print("  FAIL: " .. name) end
end

local root = (arg and arg[0] or ""):match("^(.*)[/\\][^/\\]+$") or "."
root = root .. "/.."
local DIST = root .. "/dist/optional-utilities"

local function readAll(p)
  local fh = io.open(p, "rb"); if not fh then return nil end
  local s = fh:read("*a"); fh:close(); return s
end

print("=== Optional Utilities remote index ===")
print()

-- ── A machine has to be willing to read it ─────────────────────────
--! What a TOS already out there spends on one index before it gives up
--! (pkgremote's MAX_INDEX_COST since 2026-09-11). Written down here and not
--! read from the kernel: raising it there does nothing for a machine that
--! has not updated yet. On 2026-12-31 a pack went out with an index that
--! cost 68,584, and every machine answered "returned an index that is not a
--! table" to `pkg fetch`, `pkg search` and the picker.
local MACHINE_LIMIT = 64 * 1024
local function asAMachine(serialize, src)
  local ok, t = pcall(serialize.decode, src, { maxBytes = 128 * 1024,
    maxCost = MACHINE_LIMIT, maxKeys = 1024 })
  return ok and type(t) == "table" and t or nil
end

-- The generator refuses to write one that is too big, on a pack made up here:
-- the real one cannot be over the limit and published at the same time.
do
  local WINDOWS = package.config:sub(1, 1) == "\\"
  local X = root .. "/dist/.test-index"
  local P = X .. "/dist/optional-utilities"
  local function rmrf()
    if WINDOWS then os.execute('rmdir /s /q "' .. X:gsub("/", "\\") .. '" >nul 2>nul')
    else os.execute('rm -rf "' .. X .. '"') end
  end
  local function put(path, body)
    local dir = path:match("^(.*)/")
    if WINDOWS then os.execute('mkdir "' .. dir:gsub("/", "\\") .. '" >nul 2>nul')
    else os.execute('mkdir -p "' .. dir .. '"') end
    local fh = assert(io.open(path, "wb")); fh:write(body); fh:close()
  end
  -- n packages of 20 files each.
  local function pack(n)
    local set = {}
    for i = 1, n do
      local name, hashes = "made-up-" .. i, {}
      for f = 1, 20 do hashes[f] = ('["/usr/lib/%s/part-%02d.lua"]="00"'):format(name, f) end
      set[i] = ('["%s"]={disk=1}'):format(name)
      put(P .. "/disk1/" .. name .. "/package.lua", ('{name="%s",version="1.0.0",description="made up",hashes={%s}}')
        :format(name, table.concat(hashes, ",")))
    end
    put(P .. "/disk1/optutil-set.lua", "{packages={" .. table.concat(set, ",") .. "}}")
  end
  local lp = root .. "/../TOS-Dev/tos/?.lua;" .. root .. "/../tos/?.lua;;"
  local function generate()
    local cmd = (WINDOWS and 'set "LUA_PATH=%s" && ' or "LUA_PATH='%s' "):format(lp)
      .. 'lua "' .. root .. '/build/make-repo-index.lua" "' .. X .. '"'
      .. (WINDOWS and " >nul 2>nul" or " >/dev/null 2>&1")
    local ok, _, code = os.execute(cmd)
    return ok == true or ok == 0, code
  end
  rmrf()
  pack(2)
  local small, code = generate()
  if code == 127 or code == 9009 then
    print("  SKIP: lua not on PATH for the size check")
  else
    local before = readAll(P .. "/programs.cfg")
    test("an index a machine will read is written", small and before ~= nil)
    pack(60)
    test("one that costs more than a machine spends on it is refused", not generate())
    test("...and the last good index is still there", before ~= nil and readAll(P .. "/programs.cfg") == before)
  end
  rmrf()
  -- On a clone with no pack, dist/ was made for this. Plain rmdir: it takes
  -- an empty directory and nothing else.
  os.execute(WINDOWS and 'rmdir "' .. (root .. "/dist"):gsub("/", "\\") .. '" >nul 2>nul'
    or 'rmdir "' .. root .. '/dist" 2>/dev/null')
end

local idxSrc = readAll(DIST .. "/programs.cfg")
if not idxSrc then
  print("  SKIP: no built pack (run: lua build/build-disk.lua && lua build/make-repo-index.lua)")
  print("Results: 0 passed, 0 failed")
  print("All tests passed.")
  return true
end

package.path = root .. "/../TOS-Dev/tos/?.lua;" .. package.path
local okS, serialize = pcall(require, "kernel.serialize")
-- Same pure SHA-256 the builder used to compute the manifest hashes.
local okH, sha256 = pcall(require, "kernel.sha256")
if not okH then sha256 = nil end
test("kernel.serialize loads from the sibling TOS-Dev tree", okS)
if not okS then
  print("Results: " .. passed .. " passed, " .. (failed + 1) .. " failed")
  print("*** TESTS FAILED ***")
  os.exit(1)
end

-- The decoder pkgremote actually uses. If this cannot read the index,
-- no amount of it looking right in an editor matters.
local index, dErr = serialize.decode(idxSrc, { maxBytes = 512 * 1024 })
test("the real decoder parses programs.cfg" .. (index and "" or " (" .. tostring(dErr) .. ")"),
  type(index) == "table")
if type(index) ~= "table" then
  print("Results: " .. passed .. " passed, " .. (failed + 1) .. " failed")
  print("*** TESTS FAILED ***")
  os.exit(1)
end

do
  local all, read = 0, 0
  for _ in pairs(index) do all = all + 1 end
  for _ in pairs(asAMachine(serialize, idxSrc) or {}) do read = read + 1 end
  test(("a machine already out there reads all of it (%d of %d packages)"):format(read, all), read == all)
end

local setSrc = readAll(DIST .. "/disk1/optutil-set.lua")
local set = setSrc and serialize.decode(setSrc, { maxBytes = 256 * 1024 })
test("the set manifest decodes", type(set) == "table" and type(set.packages) == "table")

-- Every shipped package is fetchable, and nothing else is.
if type(set) == "table" and type(set.packages) == "table" then
  local missing, extra = nil, nil
  for name in pairs(set.packages) do
    if type(index[name]) ~= "table" then missing = missing or name end
  end
  for name in pairs(index) do
    if type(set.packages[name]) ~= "table" then extra = extra or name end
  end
  test("every package on the disks is in the index" ..
    (missing and (" (missing " .. missing .. ")") or ""), missing == nil)
  test("the index advertises nothing that is not on a disk" ..
    (extra and (" (extra " .. extra .. ")") or ""), extra == nil)
end

-- Held back by build-disk.lua's SKIP: pre-1.0 packages must not be
-- reachable by `pkg fetch` either. The disk and the network are two doors
-- to the same set; locking one is not locking the set.
-- (Empty since 2026-10-23: cluster-storage and rbmk-control reached 1.0.0
-- and were published. List a name here when build-disk.lua's SKIP does.)
for _, name in ipairs({}) do
  test("held-back package is not fetchable: " .. name, index[name] == nil)
end

-- Every advertised source path must exist in the published tree, and be
-- fetchable at all: pkgremote REFUSES an OPPM ':' directory-copy entry.
local badPath, ghost, ghostCount = nil, nil, 0
for name, entry in pairs(index) do
  local meta = set and set.packages and set.packages[name]
  local disk = meta and tonumber(meta.disk) or 1
  if type(entry.files) ~= "table" then
    badPath = badPath or (name .. ": no files table")
  else
    for src in pairs(entry.files) do
      if src:sub(1, 1) == ":" then
        badPath = badPath or (name .. ": OPPM dir-copy entry " .. src)
      elseif src:find("%.%.") then
        badPath = badPath or (name .. ": path escape " .. src)
      elseif not readAll(string.format("%s/disk%d/%s", DIST, disk, src)) then
        ghostCount = ghostCount + 1
        ghost = ghost or (name .. ": " .. src)
      end
    end
  end
end
test("no unfetchable path shapes" .. (badPath and (" (" .. badPath .. ")") or ""), badPath == nil)
test("every advertised file exists in the published tree" ..
  (ghost and (" (" .. ghostCount .. " missing, e.g. " .. ghost .. ")") or ""), ghost == nil)

-- ── The bytes must survive the trip through git ────────────────────
--! A CRLF anywhere in the pack silently breaks `pkg fetch`. The build
--! hashes the bytes it writes; publishing puts them through git, which
--! normalises text to LF in the stored blob; raw.githubusercontent.com
--! then serves LF bytes against a manifest hash computed over CRLF ones,
--! and pkg refuses the install. It shipped that way once -- 39 of 59
--! files -- and was invisible locally, because a physical floppy carries
--! the manifest and the files together unnormalised and verifies fine.
--! The disk path passing is exactly why this needs its own assertion.
do
  local crlf = nil
  for name, entry in pairs(index) do
    local meta = set and set.packages and set.packages[name]
    local disk = meta and tonumber(meta.disk) or 1
    if type(entry.files) == "table" then
      for src in pairs(entry.files) do
        local body = readAll(string.format("%s/disk%d/%s", DIST, disk, src))
        if body and body:find("\r") then crlf = crlf or src end
      end
    end
  end
  test("no CRLF in the published pack (git would rewrite it and break the hashes)"
    .. (crlf and (" -- " .. crlf) or ""), crlf == nil)
end

-- ── Manifest hashes describe the bytes actually shipped ────────────
-- The other half of the same guarantee: even with line endings right, a
-- hash recorded over different bytes than the ones on disk fails on the
-- installing machine, where we cannot see it.
do
  local mismatch, checked = nil, 0
  for name, entry in pairs(index) do
    local meta = set and set.packages and set.packages[name]
    local disk = meta and tonumber(meta.disk) or 1
    local manSrc = readAll(string.format("%s/disk%d/%s/package.lua", DIST, disk, name))
    local man = manSrc and serialize.decode(manSrc, { maxBytes = 256 * 1024 })
    if type(man) == "table" and type(man.hashes) == "table" then
      for target, want in pairs(man.hashes) do
        local body = readAll(string.format("%s/disk%d/%s%s", DIST, disk, name, target))
        if body then
          checked = checked + 1
          if sha256 and sha256.hex then
            if sha256.hex(body) ~= want then mismatch = mismatch or (name .. target) end
          end
        end
      end
    end
  end
  if sha256 and sha256.hex then
    test(("every manifest hash matches the shipped bytes (%d checked)"):format(checked)
      .. (mismatch and (" -- " .. mismatch) or ""), mismatch == nil and checked > 0)
  else
    print("  SKIP: kernel.sha256 has no sum(); cannot verify hashes here")
  end
end

-- ── A signature on disk must also be advertised ────────────────────
--! pkgremote downloads only what the index lists, and pkg.install looks
--! for the .sig beside the manifest. So a signature that exists in the
--! built pack but is missing from programs.cfg produces a package that
--! is signed on the floppy and arrives UNSIGNED over the network -- and
--! with `pkg trust require on` that is the difference between installing
--! and being refused, with nothing to tell the operator which half broke.
--! Signing is opt-in, so an unsigned pack is fine; a half-advertised one
--! is not.
do
  local unadvertised, unnamed, sigCount = nil, nil, 0
  for name, entry in pairs(index) do
    local meta = set and set.packages and set.packages[name]
    local disk = meta and tonumber(meta.disk) or 1
    local sigRel = name .. "/package.sig"
    local sigSrc = readAll(string.format("%s/disk%d/%s", DIST, disk, sigRel))
    if sigSrc then
      sigCount = sigCount + 1
      -- Whose signature it is, so a machine with several repos can tell an old
      -- mirror from another publisher (TOS-Dev test_pkg_mirrors.lua).
      local sig = serialize.decode(sigSrc, { maxBytes = 4096 })
      if type(sig) ~= "table" or sig.key == nil or entry.key ~= sig.key then unnamed = unnamed or name end
      if type(entry.files) ~= "table" or entry.files[sigRel] == nil then
        unadvertised = unadvertised or sigRel
      end
    end
  end
  if sigCount > 0 then
    test(("every built signature is advertised (%d signed)"):format(sigCount)
      .. (unadvertised and (" -- " .. unadvertised) or ""), unadvertised == nil)
    test("...and the index says whose key it is"
      .. (unnamed and (" -- " .. unnamed .. " (lua build/make-repo-index.lua)") or ""), unnamed == nil)
  else
    print("  SKIP: pack is unsigned (build with --sign to exercise this)")
  end
end

-- ── What the picker shows has to be in the index ───────────────────
--! Over the network the index is all the picker has. It carried neither
--! list until 2026-10-31, so a machine installing from this repo showed
--! no [+], no Suggests, and an R key that added nothing, while a floppy
--! of the same pack showed them all.
do
  local lost, checked = nil, 0
  local function same(want, got)
    local n = 0
    for _, r in ipairs(want or {}) do
      n = n + 1
      local name = type(r) == "table" and r.name or tostring(r):match("^%S+")
      if not got or got[n] ~= name then return false end
    end
    return n == #(got or {})
  end
  for name, entry in pairs(index) do
    local meta = set and set.packages and set.packages[name]
    local disk = meta and tonumber(meta.disk) or 1
    local manSrc = readAll(string.format("%s/disk%d/%s/package.lua", DIST, disk, name))
    local man = manSrc and serialize.decode(manSrc, { maxBytes = 256 * 1024 })
    if type(man) == "table" then
      checked = checked + 1
      if not same(man.requires, entry.requires) then lost = lost or (name .. " requires") end
      if not same(man.recommends, entry.recommends) then lost = lost or (name .. " recommends") end
      if man.category ~= entry.category then lost = lost or (name .. " category") end
    end
  end
  test(("every manifest's requires, recommends and category reach the index (%d)"):format(checked)
    .. (lost and (" -- " .. lost) or ""), lost == nil and checked > 0)
end

-- Each package must ship its own manifest, or the installer has nothing
-- to verify the download against.
local noManifest = nil
for name, entry in pairs(index) do
  if type(entry.files) == "table" and entry.files[name .. "/package.lua"] == nil then
    noManifest = noManifest or name
  end
end
test("every package advertises its package.lua" ..
  (noManifest and (" (" .. noManifest .. ")") or ""), noManifest == nil)

-- Staleness: the index must match the built disks. Cross-process, which
-- is also what pins the generator's output as deterministic.
--! QUOTE THE PATH. arg[0] is absolute when the harness invokes this, and
--! this repo lives under a directory with a space and parentheses in its
--! name ("Programs (Scripts)"). Unquoted, cmd.exe split the command at the
--! space and reported `cannot open C:/Users/.../Programs` -- a failure that
--! only appeared under the test runner, never when run by hand from here.
local ok, _, code = os.execute('lua "' .. root .. '/build/make-repo-index.lua" --check')
local succeeded = (ok == true) or (ok == 0) or (code == 0)
if code == 127 or code == 126 then
  print("  SKIP: lua not on PATH for the staleness check")
else
  test("programs.cfg matches the built disks "
    .. "(if this fails: lua build/make-repo-index.lua)", succeeded)
end

-- os.exit, never `return false`: lua ignores a main chunk's return value,
-- and `tos.py check` goes by the exit code (TOS-Dev/build/test_tos_py_check.py).
print()
print(string.format("Results: %d passed, %d failed", passed, failed))
if failed > 0 then print("*** TESTS FAILED ***"); os.exit(1)
else print("All tests passed."); return true end
