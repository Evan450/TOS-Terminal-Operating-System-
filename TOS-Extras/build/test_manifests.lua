-- ╔══════════════════════════════════════════════════════════╗
-- ║  Lint: Optional Utilities package manifests are well-formed ║
-- ║                                                            ║
-- ║  Guards two real regressions found in review:              ║
-- ║   1. cluster packages declared `commands = { "cluster" }`  ║
-- ║      (array) instead of a name->path map, so pkg.commands  ║
-- ║      silently dropped them.                                ║
-- ║   2. rc-pilot used crypto but did not declare the "crypto" ║
-- ║      capability, so the sandbox left `crypto` nil and the  ║
-- ║      command died on first use.                            ║
-- ║  Also: service packages must ship an /etc/rc.d/<n>.lua,    ║
-- ║  and every command path must point at a file the package   ║
-- ║  actually ships.                                           ║
-- ╚══════════════════════════════════════════════════════════╝
-- Run: lua build/test_manifests.lua   (from the TOS-Extras root)

package.path = package.path .. ";../TOS-Dev/tos/?.lua;tos/?.lua"  -- kernel.policy
local passed, failed = 0, 0
local function test(name, cond)
  if cond then passed = passed + 1; print("  PASS: " .. name)
  else failed = failed + 1; print("  FAIL: " .. name) end
end

local function readFile(p)
  local h = io.open(p, "rb"); if not h then return nil end
  local s = h:read("*a"); h:close(); return s
end

-- Enumerate SOURCE manifests (never the generated dist/ tree).
--! POSIX `find` is not available from cmd.exe, where `find` is a text
--! search utility instead -- and native Lua's io.popen goes through
--! cmd.exe whichever shell launched the suite. This passed from Git Bash
--! and failed from cmd, surfacing as "found source manifests to lint"
--! rather than as a shell problem. `dir /b /s` is a cmd builtin; it
--! prints absolute paths, which is fine here because every use below
--! only needs a path it can open.
local WINDOWS = package.config:sub(1, 1) == "\\"
-- Same roots build-disk.lua's DISCOVERY_ROOTS scans (kept as an
-- independent list rather than requiring the builder, so this lint
-- doesn't depend on build-disk.lua loading cleanly to run at all).
-- "rbmk" and "web" were missing here -- rbmk-control (a real, shipped
-- package) went unlinted, and web's new browser package would have too.
local manifests = {}
for _, root in ipairs({ "modules", "cluster", "rbmk", "web" }) do
  local cmd = WINDOWS
    and ('dir /b /s "' .. root .. '\\package.lua" 2>nul')
    or  ('find "' .. root .. '" -name package.lua 2>/dev/null')
  local fh = io.popen(cmd)
  if fh then
    for line in fh:lines() do
      line = line:gsub("\\", "/"):gsub("%s+$", "")
      if line:match("/package%.lua$") and not line:match("/dist/") then
        manifests[#manifests + 1] = line
      end
    end
    fh:close()
  end
end
test("found source manifests to lint", #manifests > 0)

--! Every `requires` must name a package that EXISTS. cluster-storage asked
--! for "cluster-protocol", which has never been the name of anything --
--! `pkg install cluster-storage` would have failed resolution on a
--! dependency nobody could satisfy. It never bit because that package is
--! 0.1.0 and the pack excludes anything below 1.0.0, so the manifest was
--! wrong in a place no test looked and no install reached.
local knownPkg, versionOf = {}, {}
for _, mpath in ipairs(manifests) do
  local okN, mm = pcall(dofile, mpath)
  if okN and type(mm) == "table" and type(mm.name) == "string" then
    knownPkg[mm.name], versionOf[mm.name] = true, mm.version
    for _, alias in ipairs(mm.provides or {}) do knownPkg[tostring(alias)] = true end
  end
end

-- Capabilities the package sandbox actually offers. A manifest asking for
-- anything else has its request dropped at load, so flag it.
--
-- ASKED OF pkg.lua ITSELF rather than mirrored here. The mirror that used
-- to live at this spot had already drifted: it never learned `internet`,
-- granted since the internet-card round, so a correct manifest declaring
-- it would have failed this lint. `pkg.runCaps()` returns the real table
-- and needs no pkg.init — it is a plain copy of a static allowlist.
--
-- The literal below is only a FALLBACK for a checkout with no TOS-Dev
-- beside it, and the lint says out loud which of the two it used, because
-- "the fallback passed" and "the real allowlist passed" are different
-- amounts of assurance.
local FALLBACK_CAPS = {
  ["fs.read"]=true, ["fs.write"]=true, component=true, ["compat.io"]=true,
  load=true, net=true, swap=true, vault=true, crypto=true, notify=true,
  internet=true,
  ["peripheral.modem"]=true, ["peripheral.redstone"]=true,
  ["peripheral.robot"]=true, ["peripheral.inventory"]=true,
  ["peripheral.tape"]=true, ["peripheral.tractor"]=true,
  ["peripheral.piston"]=true, ["peripheral.hologram"]=true,
  ["peripheral.printer"]=true, ipc=true,
}

--! On the published dev branch TOS-Extras sits INSIDE the source tree, so the
--! kernel is ../tos/, not ../TOS-Dev/tos/. package.path named only the
--! monorepo's layout, so pkg.lua's require("kernel.policy") failed there,
--! pcall swallowed it, and the lint fell back to the list above -- which
--! had no `ipc`, added on 2026-11-01 for the cluster CLIs. CI on dev was red
--! from then on (manager- and master-skeleton "not sandbox-grantable") for
--! five days. Both layouts are on the path now, and a kernel that is THERE
--! but will not load is a failure, not a quiet fallback.
package.path = package.path .. ";../tos/?.lua"
local KNOWN_CAPS, capSource = FALLBACK_CAPS, "the fallback list in this file"
local kernelLoadError = nil
local satisfies                      -- pkg.satisfiesConstraint, with the kernel here
do
  for _, p in ipairs({ "../TOS-Dev/tos/kernel/pkg.lua", "../tos/kernel/pkg.lua",
                       "TOS-Dev/tos/kernel/pkg.lua" }) do
    local chunk, loadErr = loadfile(p)
    if chunk then
      local okLoad, pkgMod = pcall(chunk)
      if okLoad and type(pkgMod) == "table" and type(pkgMod.runCaps) == "function" then
        satisfies = pkgMod.satisfiesConstraint
        local okCaps, caps = pcall(pkgMod.runCaps)
        if okCaps and type(caps) == "table" and next(caps) then
          KNOWN_CAPS, capSource = caps, "kernel/pkg.lua's own PKG_RUN_CAPS"
          kernelLoadError = nil
          break
        end
        kernelLoadError = p .. ": runCaps() gave nothing usable"
      else
        kernelLoadError = p .. ": " .. tostring(pkgMod)
      end
    elseif loadErr and not tostring(loadErr):find("No such file", 1, true)
        and not tostring(loadErr):find("cannot open", 1, true) then
      kernelLoadError = p .. ": " .. tostring(loadErr)
    end
  end
end
print("  (capability list from: " .. capSource .. ")")
test("the kernel's capability list loads when the kernel is here"
  .. (kernelLoadError and ("  (" .. kernelLoadError .. ")") or ""), kernelLoadError == nil)

--! pkg does not run a manifest, it DECODES one, with kernel/serialize's
--! data-only decoder -- and dofile() is happy with expressions that decoder
--! refuses. selftest's description was `"..." .. "..."`: every check in
--! this file passed, the pack built and was signed, and only
--! make-repo-index (which decodes the same way) refused it, at publish
--! time. On a machine it would have been "package.lua parse error" at
--! install. So each manifest is decoded the way pkg's readManifestFile
--! decodes it, with the same caps.
local decoder
for _, p in ipairs({ "../TOS-Dev/tos/kernel/serialize.lua", "../tos/kernel/serialize.lua",
                     "TOS-Dev/tos/kernel/serialize.lua" }) do
  local chunk = loadfile(p)
  if chunk then
    local okS, mod = pcall(chunk)
    if okS and type(mod) == "table" and type(mod.decode) == "function" then decoder = mod; break end
  end
end
test("found the kernel's manifest decoder", decoder ~= nil)
local PKG_DECODE_CAPS = { maxBytes = 64 * 1024, maxCost = 64 * 1024, maxKeys = 1024 }

for _, mpath in ipairs(manifests) do
  local dir = mpath:gsub("/package%.lua$", "")
  local label = dir:gsub("^%./", "")
  local ok, m = pcall(dofile, mpath)
  test(label .. ": manifest loads to a table", ok and type(m) == "table")
  if decoder then
    local d, dErr = decoder.decode(readFile(mpath) or "", PKG_DECODE_CAPS)
    test(label .. ": manifest is data pkg can decode"
      .. (type(d) == "table" and "" or ("  (" .. tostring(dErr) .. ")")), type(d) == "table")
  end
  if ok and type(m) == "table" then
    -- (1) commands must be nil or a string->string MAP (no array entries).
    local cmdsOk = true
    if m.commands ~= nil then
      if type(m.commands) ~= "table" then cmdsOk = false
      else
        for k, v in pairs(m.commands) do
          if type(k) ~= "string" or type(v) ~= "string" then cmdsOk = false end
        end
      end
    end
    test(label .. ": commands is a name->path map", cmdsOk)

    -- (2) crypto/vault capability is declared if the package's SANDBOXED code
    -- uses it. Only `commands` entrypoints run in the package sandbox (where
    -- the cap injects the `crypto`/`vault` global); service daemons and
    -- /usr/bin CLIs run with full kernel `require`, so their crypto use needs
    -- no package cap. Scan ONLY the command entrypoint source files.
    local capSet = {}
    if type(m.capabilities) == "table" then
      for _, c in ipairs(m.capabilities) do capSet[(tostring(c):gsub(":.*$", ""))] = true end
    end
    local entryBlob = {}
    if type(m.commands) == "table" then
      for _, cmdPath in pairs(m.commands) do
        -- Source is flat in the package dir; map by basename (current packages
        -- ship a single init.lua entrypoint).
        local base = tostring(cmdPath):match("[^/]+$")
        local src = base and readFile(dir .. "/" .. base)
        if src then entryBlob[#entryBlob + 1] = src end
      end
    end
    local blob = table.concat(entryBlob, "\n")
    local usesCrypto = blob:match("crypto%.%a") or blob:match("kernel%.crypto")
    local usesVault  = blob:match("vault%.%a")  or blob:match("kernel%.vault")
    if usesCrypto then test(label .. ": declares 'crypto' cap (entrypoint uses crypto)", capSet["crypto"] == true) end
    if usesVault  then test(label .. ": declares 'vault' cap (entrypoint uses vault)",   capSet["vault"]  == true) end

    -- All declared caps must be ones the sandbox actually grants.
    local capsValid = true
    if type(m.capabilities) == "table" then
      for _, c in ipairs(m.capabilities) do
        if not KNOWN_CAPS[(tostring(c):gsub(":.*$", ""))] then capsValid = false end
      end
    end
    test(label .. ": all capabilities are sandbox-grantable", capsValid)

    -- (3a) dependencies must name a package that exists (or an alias some
    -- package `provides`). See the note beside knownPkg above. One with a
    -- version ("cluster-manager >=1.5.0") must be met by the package here,
    -- or the two could not be installed off one disk.
    for _, req in ipairs(m.requires or {}) do
      local dep, want = tostring(req):match("^(%S+)%s*(.*)$")
      test(label .. ": dependency '" .. tostring(req) .. "' names a real package",
        knownPkg[dep] == true)
      if want ~= "" and satisfies then
        test(label .. ": dependency '" .. tostring(req) .. "' is met by the one here",
          versionOf[dep] ~= nil and satisfies(versionOf[dep], want))
      end
    end

    -- (3) service packages must ship an /etc/rc.d/<name>.lua to start.
    if m.kind == "service" then
      local hasRc = false
      for _, f in ipairs(m.files or {}) do
        if tostring(f):match("^/etc/rc%.d/.+%.lua$") then hasRc = true end
      end
      test(label .. ": service package ships an /etc/rc.d script", hasRc)
    end

    --! (4) EVERY SIBLING MODULE A SHIPPED FILE REQUIRES MUST ITSELF SHIP.
    --!
    --! cluster-master's clusterd.lua opens with an unguarded
    --! `require("cluster.store_client")`, and store_client.lua was in
    --! neither the manifest nor the builder's source map. The file sits
    --! right beside the six that ARE listed, so everything worked in the
    --! source tree; the INSTALLED package was missing it, and the Master
    --! daemon died at load on the machine that installed it. Nothing
    --! noticed, because every test loads the daemon from source.
    --!
    --! So: read each shipped Lua file, find what it requires from its own
    --! package namespace, and check the manifest ships that too. Static,
    --! which is the point -- it catches the file that is present here and
    --! absent there without needing to install anything.
    local declared, sourceOf = {}, {}
    for _, f in ipairs(m.files or {}) do declared[tostring(f)] = true end
    -- Where each declared target's source lives (mirror, then flat, then
    -- the two skeleton layouts the builder also knows).
    local function sourceFor(target)
      for _, cand in ipairs({
        dir .. target,
        dir .. "/" .. target:match("([^/]+)$"),
        dir .. "/lib/" .. (target:match("^/usr/lib/(.+)$") or "\1"),
        dir .. "/usr/lib/" .. (target:match("^/usr/lib/(.+)$") or "\1"),
      }) do
        if readFile(cand) then return cand end
      end
      return nil
    end
    for _, f in ipairs(m.files or {}) do
      local target = tostring(f)
      if target:match("%.lua$") then
        local src = sourceFor(target)
        sourceOf[target] = src
        if src then
          local body = readFile(src) or ""
          for req in body:gmatch('require%s*%(?%s*"([%w_%.%-]+)"') do
            -- Only the package's OWN namespace: "cluster.store_client"
            -- from a package whose files live under /usr/lib/cluster/.
            local ns, leaf = req:match("^([%w_%-]+)%.([%w_%-]+)$")
            if ns and leaf then
              local wanted = "/usr/lib/" .. ns .. "/" .. leaf .. ".lua"
              -- Only judge it when the package clearly OWNS that namespace
              -- (it already ships at least one file under it) and the file
              -- really is sitting in this package's source tree.
              local ownsNs = false
              for d in pairs(declared) do
                if d:match("^/usr/lib/" .. ns .. "/") then ownsNs = true; break end
              end
              if ownsNs and sourceFor(wanted) then
                test(label .. ": " .. target:match("([^/]+)$") .. " requires '"
                  .. req .. "', so the manifest must ship " .. wanted,
                  declared[wanted] == true)
              end
            end
          end
        end
      end
    end
  end
end

print()
print(string.format("Results: %d passed, %d failed", passed, failed))
if failed > 0 then print("*** TESTS FAILED ***"); os.exit(1)
else print("All tests passed.") end
