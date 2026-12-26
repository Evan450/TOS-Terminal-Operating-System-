-- ╔════════════════════════════════════════════════════════════════╗
-- ║  Regression Test: install profiles                             ║
-- ║                                                                ║
-- ║  A full install is 330 KB over a 1 MB drive, and the installer ║
-- ║  could only say so. `minimal` installs the floor, which is     ║
-- ║  proven closed and proven to boot, and writes a trimmed        ║
-- ║  manifest so `verify` does not call the rest missing. Lifts    ║
-- ║  the real functions out of install.lua.                        ║
-- ╚════════════════════════════════════════════════════════════════╝
-- Run: lua usr/lib/tests/test_install_profile.lua   (from TOS-Dev)

local passed, failed = 0, 0
local function test(name, cond, detail)
  if cond then passed = passed + 1; print("  PASS: " .. name)
  else
    failed = failed + 1
    print("  FAIL: " .. name .. (detail ~= nil and ("  (" .. tostring(detail) .. ")") or ""))
  end
end

local h = assert(io.open("install.lua", "rb"))
local src = h:read("a"):gsub("\r\n", "\n"); h:close()
local function lift(name)
  local body = src:match("(local function " .. name .. ".-end)%s*%-%-%[%[/TEST%-EXTRACT%]%]")
  test("found " .. name, body ~= nil)
  return assert(load(body .. "\nreturn " .. name, "=" .. name, "t", _G))()
end
local classifyArgs = lift("classifyArgs")
local forProfile = lift("forProfile")
local manifestText = lift("manifestText")

print("=== asking for one ===")
print()
test("--profile minimal", classifyArgs({ "--profile", "minimal" }).profile == "minimal")
test("--profile full", classifyArgs({ "--profile", "full" }).profile == "full")
test("no flag means no choice yet, so the installer may offer",
  classifyArgs({}).profile == nil)
test("it sits beside a source dir", classifyArgs({ "/mnt/a", "--profile", "minimal" }).positional[1] == "/mnt/a")
test("a word it does not know is refused, and named",
  classifyArgs({ "--profile", "tiny" }).unknown == "--profile tiny")
test("as is no word at all", classifyArgs({ "--profile" }).unknown ~= nil)
test("-h still helps", classifyArgs({ "-h" }).help == true)
test("--configure still configures", classifyArgs({ "--configure" }).configure == true)

print()
print("=== what each installs ===")
print()
local manifest = {
  { path = "/init.lua", critical = true, floor = true, hash = "abc" },
  { path = "/tos/kernel/init.lua", critical = true, floor = true },
  { path = "/tos/shell/panels.lua", critical = false },
}
test("full is the whole manifest", forProfile(manifest, "full") == manifest)
test("so is no profile at all", forProfile(manifest, nil) == manifest)
local kept = forProfile(manifest, "minimal")
test("minimal is the floor", #kept == 2 and kept[1].path == "/init.lua"
  and kept[2].path == "/tos/kernel/init.lua")

do
  local f = assert(io.open("tos/system_manifest.lua", "rb"))
  local real = assert(load(f:read("a"), "=manifest", "t", {}))(); f:close()
  local floor = forProfile(real, "minimal")
  test("on the real manifest it is a small part of the system",
    #floor > 20 and #floor < #real / 2, #floor)
  local paths = {}
  for _, e in ipairs(floor) do paths[e.path] = true end
  test("the boot file is in it", paths["/init.lua"])
  test("the manifest itself is in it, so there is a file to trim",
    paths["/tos/system_manifest.lua"])
  test("so is the security policy", paths["/tos/kernel/policy.lua"]
    and paths["/tos/kernel/policyload.lua"])
end

print()
print("=== the manifest it leaves behind ===")
print()
do
  local text = manifestText(kept)
  local back = assert(load(text, "=written", "t", {}))()
  test("it parses, as data", type(back) == "table" and #back == 2)
  test("paths survive", back[2].path == "/tos/kernel/init.lua")
  test("critical survives", back[1].critical == true)
  test("floor survives", back[1].floor == true)
  test("a digest survives, so `verify` can still check the file", back[1].hash == "abc")
  test("no entry gains a digest it never had", back[2].hash == nil)
  local odd = manifestText({ { path = '/odd"name.lua' } })
  test("an odd path cannot break out of the string",
    assert(load(odd, "=odd", "t", {}))()[1].path == '/odd"name.lua')
end

print()
print("=== the list it leaves behind, on a drive that is full ===")
print()
-- A 1 MB drive with OpenOS on it has about 4 KB left when the copy is done.
do
  local body = src:match("(local function trimManifest.-end)%s*%-%-%[%[/TEST%-EXTRACT%]%]")
  test("found trimManifest", body ~= nil)
  local PATH = "/mnt/a/tos/system_manifest.lua"
  local whole, trimmed = ("w"):rep(24000), ("t"):rep(5400)

  --- Run it on a drive with `room` bytes left beside the whole list, which
  --- never takes `refuse` if that is given. Returns what it answered and what
  --- is on the drive.
  local function run(room, refuse)
    local files = { [PATH] = whole }
    local cap = #whole + 512 + room
    local function used()
      local n = 0
      for _, d in pairs(files) do n = n + #d + 512 end
      return n
    end
    local fsx = {
      exists = function(q) return files[q] ~= nil end,
      size = function(q) return #(files[q] or "") end,
      remove = function(q) local had = files[q] ~= nil; files[q] = nil; return had end,
      rename = function(q, r) files[r], files[q] = files[q], nil; return true end,
    }
    local iox = { open = function(q, mode)
      if mode:sub(1, 1) == "r" then
        if not files[q] then return nil, "file not found" end
        return { read = function() return files[q] end, close = function() end }
      end
      files[q] = ""
      if used() > cap then files[q] = nil; return nil, "not enough space" end
      local held = ""
      -- As OpenOS: write() takes it into a buffer, the flush meets the drive.
      local function flush(self)
        if held == "" then return self end
        if held == refuse or used() + #held > cap then return nil, "not enough space" end
        files[q], held = files[q] .. held, ""
        return self
      end
      return { write = function(self, d) held = held .. d; return self end,
        flush = flush, close = function(self) flush(self) end }
    end }
    local fn = body and assert(load(body .. "\nreturn trimManifest", "=trimManifest", "t",
      setmetatable({ fs = fsx, io = iox }, { __index = _G })))()
    if not fn then return nil, files end
    return fn(PATH, trimmed), files
  end
  local function only(files, want)
    local n = 0
    for _ in pairs(files) do n = n + 1 end
    return n == 1 and files[PATH] == want
  end

  local okR, files = run(100000)
  test("with room for both it is trimmed", okR == true and only(files, trimmed))
  okR, files = run(3700)
  test("with room for only one it is trimmed just the same", okR == true and only(files, trimmed),
    tostring(okR) .. ", " .. #(files[PATH] or ""))
  okR, files = run(3700, trimmed)
  test("a drive that takes neither keeps the whole list, and nothing half written",
    okR == false and only(files, whole), tostring(okR) .. ", " .. #(files[PATH] or ""))
end

print()
print("=== the installer's flow ===")
print()
test("no drive fits: it offers the minimal system",
  src:find('"Try the minimal system instead?"', 1, true) ~= nil)
test("only when nobody chose a profile",
  src:find('chooseWhy == "space" and not profile', 1, true) ~= nil)
test("the trimmed manifest goes through a temp file",
  src:find('path .. ".tmp", "w"', 1, true) ~= nil)
local copied = src:find("copyOk, copyWhy = copyFromDisk", 1, true)
local trimmed = src:find('if copyOk and profile == "minimal"', 1, true)
test("after the copy is verified, which compares that file with the source's",
  copied and trimmed and copied < trimmed)

print()
print(string.format("Results: %d passed, %d failed", passed, failed))
if failed > 0 then print("*** TESTS FAILED ***"); os.exit(1) end
print("All tests passed.")
