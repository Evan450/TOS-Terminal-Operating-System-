-- SPDX-License-Identifier: GPL-3.0-or-later
-- Copyright (C) 2026 Discover! Interactive
-- ╔══════════════════════════════════════════════════════════╗
-- ║  TOS Kernel - Package manager: the operations              ║
-- ║                                                            ║
-- ║  Install, upgrade, plan, uninstall, repos, disks, trust    ║
-- ║  and remote fetch. kernel.pkg loads this on first use and  ║
-- ║  callers never see the seam: see the #MEM note at the top  ║
-- ║  of tos/kernel/pkg.lua.                                    ║
-- ╚══════════════════════════════════════════════════════════╝
-- A factory, not a module table: kernel.pkg calls it with itself and what
-- the two halves share, and it defines its functions on that table. These
-- are the only names it takes from the core.
return function(pkg, C)
local PKG_ROOT, adminGate, findProvider = C.PKG_ROOT, C.adminGate, C.findProvider
local users, targetKey = C.users, C.targetKey
local validRepoHint, validateManifest = C.validRepoHint, C.validateManifest
local fs, log, serialize, installed = C.fs, C.log, C.serialize, C.installed
-- Forward-declared: defined with the remote helpers below, and called
-- from pkg.install and pkg.listAllAvailable before that.
local remoteMod

--- Translate an OPPM `dependencies` table into TOS `requires` entries.
--
-- OPPM's dependency VALUE is an install PATH, not a version constraint:
--   dependencies = { ["libGUI"] = "/" }
-- means "install libGUI, at /". TOS's requires entries carry a version
-- constraint in that slot, and the old translator copied the value across
-- verbatim — so `pkg info` showed operators `libGUI /` as though a path
-- were a version. (It never failed an install: satisfiesConstraint can't
-- parse "/" as a version, compareVersion returns 0, and the implicit "=="
-- passes. Working by accident is still worth fixing.)
--
-- A value starting with "/" is therefore treated as OPPM's path and
-- dropped; anything else is kept, since a repo that really does write a
-- version constraint there should keep it.
local function translateDeps(dependencies)
  local out = {}
  if type(dependencies) ~= "table" then return out end
  for depName, value in pairs(dependencies) do
    if type(depName) == "string" and depName ~= "" then
      local constraint = nil
      if type(value) == "string" and value ~= "" and value:sub(1, 1) ~= "/" then
        constraint = value
      end
      out[#out + 1] = { name = depName, version = constraint, optional = false }
    end
  end
  return out
end

-- ── Real OPPM repo indexes (`programs.cfg`) ──────────────────
--! OPPM's actual index format, which loadAnyManifest's own header has
--! described since FEAT-7 without anything ever reading it: a repo-root
--! `programs.cfg` holding EVERY package, keyed by name. A genuine OPPM
--! repo checkout therefore read as "no manifest here" and the operator was
--! told the disk was empty.
--
-- The shape:
--   { ["pkgname"] = {
--       files = { ["master/pkgname/foo.lua"] = "/bin" },
--       dependencies = { ["libGUI"] = "/" },
--       description = "...", authors = "...", note = "...", hidden = false,
--     }, ... }
--
-- The FILES table is the part that needs real translation, and is why TOS
-- manifests grew a source→target map (see `fileMap` in validateManifest).
-- In OPPM the KEY is the source path relative to the repo root and the
-- VALUE is the destination DIRECTORY — the installed filename is the
-- source's basename. TOS's own manifests use one absolute path for both
-- roles, so the old translator (which pushed the VALUE into the files
-- array) produced `files = {"/bin"}`: a directory, in the slot where a
-- file path belongs, rejected by validateManifest as outside the write
-- roots. Nothing shaped like a real OPPM manifest could install.
--
-- Destination rules, matching oppm.lua:
--   "//bin"  → absolute /bin          (usually refused: outside the write
--                                      roots, which is the boundary working)
--   "/bin"   → prefix-relative /usr/bin
local OPPM_PREFIX = "/usr"

local function oppmDestDir(value)
  if type(value) ~= "string" or value == "" then return nil end
  if value:sub(1, 2) == "//" then return "/" .. value:gsub("^/+", "") end
  return OPPM_PREFIX .. "/" .. value:gsub("^/+", "")
end

local function basenameOf(p)
  return (tostring(p):gsub("/+$", ""):match("([^/]+)$"))
end

--- Translate one programs.cfg entry into a TOS manifest.
--- Returns manifest, err. `srcBase` (the repo root the sources are
--- relative to) is carried on the returned manifest as `_srcBase`, which
--- is INTERNAL: nothing read off disk may set it (loadAnyManifest strips
--- it from every on-disk form), so a manifest file can never point the
--- installer's reads at an arbitrary directory.
local function translateProgramsEntry(name, inner, srcBase)
  if type(inner) ~= "table" then return nil, "programs.cfg entry is not a table" end
  local m = {
    name        = name,
    version     = inner.version or "0.0.0",
    kind        = inner.kind or "command",
    files       = {},
    fileMap     = {},
    requires    = translateDeps(inner.dependencies),
    commands    = inner.commands,
    capabilities = inner.capabilities,
    -- programs.cfg spells it `authors`; `note` is its long description.
    description = inner.description or inner.note,
    author      = inner.author or inner.authors,
    hashes      = inner.hashes,
    _srcBase    = srcBase,
  }
  if type(inner.files) ~= "table" then
    return nil, "programs.cfg entry '" .. tostring(name) .. "' has no files table"
  end
  local dirCopies = {}
  for src, dest in pairs(inner.files) do
    if type(src) == "string" and type(dest) == "string" then
      --! OPPM's ":" key prefix means "copy this whole DIRECTORY". TOS
      --! installs a declared file list — each path validated, hashed and
      --! owned — and cannot honour a wildcard without giving up the
      --! ownership map that conflict detection and uninstall depend on.
      --! Refuse LOUDLY: silently dropping the entry would install a
      --! package that is quietly missing its data files.
      if src:sub(1, 1) == ":" then
        dirCopies[#dirCopies + 1] = src:sub(2)
      else
        local destDir = oppmDestDir(dest)
        local leaf = basenameOf(src)
        if destDir and leaf and leaf ~= "" then
          local target = (destDir:gsub("/+$", "")) .. "/" .. leaf
          m.files[#m.files + 1] = target
          m.fileMap[target] = src:gsub("^/+", "")
        end
      end
    end
  end
  if #dirCopies > 0 then
    return nil, "package '" .. tostring(name) ..
      "' uses OPPM directory-copy entries (" .. table.concat(dirCopies, ", ") ..
      "); TOS installs a declared file list — list the files individually"
  end
  if #m.files == 0 then
    return nil, "programs.cfg entry '" .. tostring(name) .. "' lists no installable files"
  end
  return m
end

--! #SEC (pentest, Sep 2026) — a manifest is READ ONCE. The signature
--! layer verifies raw bytes and used to re-read the file for them, after
--! this reader had parsed its own copy. On storage that answers each read
--! afresh (a network mount, which repo discovery walks like any other
--! mount) the far end could hand the parser its own files and hashes and
--! the verifier a trusted publisher's signed manifest, and the package
--! installed as "trusted", past `pkg trust require on`. The bytes parsed
--! here are returned with the table, and signGate verifies exactly those.
--!
--! #SEC / #MEM (pentest, Sep 2026) — and bounded. A manifest comes off a
--! floppy or a network mount and is parsed before any signature is
--! checked. It was read whole and decoded with only the default 256 KB
--! byte cap, so a package.lua of "{{{}},{{}},...}" made `pkg list` build
--! 1.5 MB of tables before the per-table entry cap refused it. The largest
--! real manifest (Optional Utilities' programs.cfg, 8.6 KB) is charged 26
--! KB of the budget below. (test_untrusted_index_budget.lua)
local MANIFEST_MAX_BYTES = 64 * 1024
local MANIFEST_MAX_COST  = 64 * 1024
local function readManifestFile(path)
  local sz = fs.size and fs.size(path)
  if type(sz) == "number" and sz > MANIFEST_MAX_BYTES then
    return nil, "manifest too large (" .. sz .. " bytes; at most " .. MANIFEST_MAX_BYTES .. ")"
  end
  local bytes, err = fs.readFile(path)
  if type(bytes) ~= "string" then return nil, err end
  local m, dErr = serialize.decode(bytes, { maxBytes = MANIFEST_MAX_BYTES,
    maxCost = MANIFEST_MAX_COST, maxKeys = 1024 })
  return m, dErr, bytes
end

--- Look for a programs.cfg describing `srcDir`'s package. Checked in the
--- PARENT directory first, because that is where a real repo keeps it:
--- one index at the root, one subdirectory per package. Falling back to
--- srcDir itself covers a single package carried on a floppy with its
--- index beside it.
local function loadFromProgramsCfg(srcDir)
  local base = basenameOf(srcDir)
  if not base then return nil end
  local parent = srcDir:gsub("/+$", ""):match("^(.*)/[^/]+$")
  local candidates = {}
  if parent and parent ~= "" then
    candidates[#candidates + 1] = { path = fs.join(parent, "programs.cfg"), root = parent }
  end
  candidates[#candidates + 1] = { path = fs.join(srcDir, "programs.cfg"), root = srcDir }

  for _, cand in ipairs(candidates) do
    if fs.exists(cand.path) then
      local raw, err, bytes = readManifestFile(cand.path)
      if type(raw) ~= "table" then
        return nil, "programs.cfg parse error: " .. tostring(err)
      end
      local entry = raw[base]
      if type(entry) ~= "table" then
        -- An index beside a single package: accept it when there is
        -- exactly one entry and no ambiguity about which is meant.
        local only, count = nil, 0
        for k, v in pairs(raw) do
          if type(k) == "string" and type(v) == "table" then only, count = k, count + 1 end
        end
        if count == 1 and cand.root == srcDir then
          base, entry = only, raw[only]
        end
      end
      if type(entry) == "table" then
        -- The index path travels with the manifest: a repo signs its
        -- programs.cfg as programs.sig, and only this loop knows which
        -- of the candidate paths actually answered.
        local tm, tErr = translateProgramsEntry(base, entry, cand.root)
        if not tm then return nil, tErr end
        return tm, nil, cand.path, bytes
      end
    end
  end
  return nil
end

--! Returns (manifest, kind, manifestPath). The THIRD value is what the
--! signature layer needs: a signature covers the raw bytes of the file
--! the manifest was read from, and there are four possible files, so the
--! only honest way to know which one to check is for the reader to say.
local function loadAnyManifest(srcDir)
  --! `_srcBase` redirects where the installer READS a package's files
  --! from. It is set only by the programs.cfg translator, to a directory
  --! this function chose itself. Clearing it on every on-disk form is what
  --! keeps that true — otherwise a hand-written package.lua could declare
  --! one and have its files sourced from anywhere on the machine.
  local function fromDisk(m, kind, path, bytes)
    if type(m) == "table" then
      m._srcBase = nil
      --! Same rule, and for a sharper reason: `_sigState`/`_sigKey`/
      --! `_sigLabel` are what `pkg info` reads to tell an operator who
      --! signed a package. A manifest that could set them itself would
      --! be a package that declares itself trusted — the shortest
      --! possible forgery. They are computed at install time from an
      --! actual verification and are stripped from every on-disk form.
      m._sigState, m._sigKey, m._sigLabel = nil, nil, nil
      m._configNew = nil     -- names files an uninstall deletes
    end
    return m, kind, path, bytes   -- bytes: see readManifestFile
  end

  local nativePath = fs.join(srcDir, "package.lua")
  if fs.exists(nativePath) then
    local m, err, bytes = readManifestFile(nativePath)
    if m then return fromDisk(m, "native", nativePath, bytes) end
    return nil, "package.lua parse error: " .. tostring(err)
  end
  local oppmPath = fs.join(srcDir, "package.oppm.lua")
  if fs.exists(oppmPath) then
    local raw, err, oppmBytes = readManifestFile(oppmPath)
    if not raw then return nil, "package.oppm.lua parse error: " .. tostring(err) end
    -- OPPM-style shape: { ["pkgname"] = { files = {...}, dependencies = {...}, ... } }
    -- Pick the first top-level package and translate field names.
    local outerName, inner = next(raw)
    if not inner or type(inner) ~= "table" then
      return nil, "OPPM manifest has no top-level package entry"
    end
    -- "command"/"program" are now first-class VALID_KINDS (see pkg's
    -- VALID_KINDS table), so OPPM manifests pass through unchanged; default
    -- a kind-less OPPM entry to "command" (its runnable-script idiom).
    local translated = {
      name        = outerName,
      version     = inner.version or "0.0.0",
      kind        = inner.kind or "command",
      files       = {},
      requires    = {},
      commands    = inner.commands,
      capabilities = inner.capabilities,
      description = inner.description,
      author      = inner.author,
      critical    = inner.critical,
      hashes      = inner.hashes,
    }
    -- OPPM `files = { ["repo/path"] = "/install/path", ... }` form
    if type(inner.files) == "table" then
      for k, v in pairs(inner.files) do
        if type(k) == "number" and type(v) == "string" then
          translated.files[#translated.files + 1] = v
        elseif type(k) == "string" and type(v) == "string" then
          translated.files[#translated.files + 1] = v
        end
      end
    end
    -- OPPM `dependencies = { ["pkgname"] = "<install path>", ... }`
    translated.requires = translateDeps(inner.dependencies)
    return fromDisk(translated, "oppm", oppmPath, oppmBytes)
  end
  -- 3. /<dirname>.cfg — the flat OPPM-style config many community repos
  -- ship. This form was DOCUMENTED in the header above for a long time
  -- without ever being implemented, so a disk carrying one read as "no
  -- manifest" and the operator was told the disk was empty.
  local base = srcDir:match("([^/]+)/?$")
  if base then
    local cfgPath = fs.join(srcDir, base .. ".cfg")
    if fs.exists(cfgPath) then
      local raw, err, cfgBytes = readManifestFile(cfgPath)
      if not raw then return nil, base .. ".cfg parse error: " .. tostring(err) end
      -- Either the OPPM outer-table shape or a bare package table.
      local inner, outerName = raw, base
      if raw[base] and type(raw[base]) == "table" then
        inner = raw[base]
      elseif not raw.files then
        local n, v = next(raw)
        if type(v) == "table" then outerName, inner = n, v end
      end
      if type(inner) ~= "table" then return nil, base .. ".cfg has no package table" end
      local translated = {
        name        = inner.name or outerName,
        version     = inner.version or "0.0.0",
        kind        = inner.kind or "command",
        files       = {},
        requires    = {},
        commands    = inner.commands,
        capabilities = inner.capabilities,
        description = inner.description,
        author      = inner.author,
        hashes      = inner.hashes,
      }
      if type(inner.files) == "table" then
        for k, v in pairs(inner.files) do
          if type(v) == "string" then translated.files[#translated.files + 1] = v
          elseif type(k) == "string" then translated.files[#translated.files + 1] = k end
        end
      end
      translated.requires = translateDeps(inner.dependencies)
      return fromDisk(translated, "oppm", cfgPath, cfgBytes)
    end
  end

  -- 4. A real OPPM repo index. Checked LAST so a package that ships its
  -- own manifest keeps using it — the index is the fallback for a repo
  -- checkout whose packages carry no per-directory metadata at all.
  local m, cfgErr, cfgPath2, idxBytes = loadFromProgramsCfg(srcDir)
  if m then return m, "oppm", cfgPath2, idxBytes end
  if cfgErr then return nil, cfgErr end

  return nil, "no package.lua, package.oppm.lua, <name>.cfg or programs.cfg entry for "
    .. srcDir
end

-- ============================================================
-- Foreign packages (OpenOS / OPPM)
-- ============================================================
--! A package written for OpenOS is not written for TOS's sandbox. Its code
--! reaches for `io`, `term`, `filesystem`, `component` — the OpenOS
--! userland — which TOS provides through its compat layer, but ONLY to a
--! sandbox that was granted the capabilities for it. An OPPM manifest has
--! no TOS capabilities to declare, so translating one produced a package
--! that installed cleanly and then could not run a single line.
--!
--! Recognising the package as foreign is therefore not a label, it is the
--! thing that makes it work: a foreign package is granted the compat
--! surface by default. That is a REAL privilege grant, so it is recorded on
--! the installed manifest (`origin`) and surfaced by `pkg info`/`pkg list`
--! — an operator should be able to see which of their packages arrived
--! trusting an OpenOS-shaped world.
--!
--! It is deliberately NOT a blank cheque: the foreign default is the
--! OpenOS-userland surface, not `legacy` (raw os/io, which no manifest can
--! ever request) and not the peripheral caps. A package needing a modem or
--! a robot still has to say so.
local FOREIGN_DEFAULT_CAPS = { "compat.io", "fs.read", "fs.write", "component" }

--- Capabilities a foreign package gets when its manifest declares none.
--- Pure; exposed for the tests.
function pkg.foreignDefaultCaps()
  local out = {}
  for i, c in ipairs(FOREIGN_DEFAULT_CAPS) do out[i] = c end
  return out
end

-- ============================================================
-- Conflicts
-- ============================================================
--! Two kinds, and the second is the one that actually bites.
--!
--! DECLARED — a manifest's `conflicts = { "other" }`. Checked both ways:
--! we refuse if the incoming package names an installed one, AND if an
--! installed one names the incoming. A conflict is symmetric in fact even
--! when only one author wrote it down.
--!
--! FILE OWNERSHIP — two packages shipping the SAME install target. Nothing
--! checked this: install copied its files over whatever was there, so the
--! second package silently clobbered the first's, and uninstalling either
--! then deleted files the other still needed. No manifest has to declare
--! anything for this to happen; it is the default outcome of two authors
--! picking the same path.
--!
--! `ignoreName` lets an UPGRADE skip its own previous version's files,
--! which are exactly the ones it is entitled to replace.

--- Conflicts between `m` and what is installed.
--- @return list of { kind = "declared"|"file", other = name, detail = ... }
function pkg.findConflicts(m, ignoreName)
  local out = {}
  if type(m) ~= "table" then return out end

  for _, c in ipairs(m.conflicts or {}) do
    if c ~= ignoreName and installed[c] then
      out[#out + 1] = { kind = "declared", other = c,
        detail = tostring(m.name) .. " declares a conflict with " .. c }
    end
  end
  for otherName, other in pairs(installed) do
    if otherName ~= m.name and otherName ~= ignoreName then
      for _, c in ipairs(other.conflicts or {}) do
        if c == m.name then
          out[#out + 1] = { kind = "declared", other = otherName,
            detail = otherName .. " declares a conflict with " .. tostring(m.name) }
        end
      end
    end
  end

  -- File ownership. Build the owner map once; a package with 200 files
  -- against a dozen installed packages is still trivial here.
  local owner = {}
  for otherName, other in pairs(installed) do
    if otherName ~= m.name and otherName ~= ignoreName then
      for _, f in ipairs(other.files or {}) do owner[targetKey(f)] = otherName end
    end
  end
  for _, f in ipairs(m.files or {}) do
    local o = owner[targetKey(f)]   -- case-folded: see targetShapeOk
    if o then
      out[#out + 1] = { kind = "file", other = o, detail = f, path = f }
    end
  end
  return out
end

-- ============================================================
-- Protected targets
-- ============================================================
--! #SEC (pentest, Sep 2026) — findConflicts protects one PACKAGE's files
--! from another. Nothing protected the SYSTEM's: no package owns
--! /usr/man/boot.man or /etc/rc.d/20-netfsd.lua, so writing over them was
--! not a conflict at all and needed no --force. This refusal has no
--! --force; an admin who means to replace a system file has an editor.
--! Refused, for every target:
--!   * any path /tos/system_manifest.lua lists (read as DATA);
--!   * a module the KERNEL would load. require() searches /tos and then
--!     /usr/lib and /usr/modules, and runs what it finds in the kernel's
--!     own _G. /usr/lib/kernel/* etc. would answer any kernel.* or shell.*
--!     name /tos lacks, and the add-on names the SHELL requires in kernel
--!     context (KERNEL_CONTEXT_LIBS) run unsandboxed at shell start, so
--!     only the first-party package of that name may ship them.
--!     test_pkg_protected_targets rescans the shell for new ones;
--!   * an existing /etc file no installed package owns: an operator's own
--!     rc.d script or config is not a package's to replace.
local SYSTEM_MANIFEST = "/tos/system_manifest.lua"
local RESERVED_LIB_NAMESPACES = {
  kernel = true, shell = true, compat = true, peripheral = true,
  system_manifest = true,
}
local KERNEL_CONTEXT_LIBS = {   -- module (first segment) -> packages that may ship it
  mail = { mail = true }, mailapp = { mail = true }, mailui = { mail = true },
  intercom = { intercom = true }, intercomapp = { intercom = true },
  helper = { helper = true }, helperapp = { helper = true },
  blockfs = { blockfs = true }, mouse = { mouse = true },
  ["cluster-manager"] = { ["cluster-manager"] = true },
  cluster = { ["cluster-manager"] = true, ["cluster-master"] = true,
              ["cluster-storage"] = true },
  ["rbmk-cmd"] = { ["rbmk-control"] = true },
}
local KERNEL_LIB_ROOTS = { "/usr/lib/", "/usr/modules/" }
-- The module a target would answer require() for, or nil.
local function kernelModuleOf(target)
  local key = targetKey(target)
  for _, root in ipairs(KERNEL_LIB_ROOTS) do
    if key:sub(1, #root) == root then
      return ((key:sub(#root + 1):match("^([^/]+)") or ""):gsub("%.lua$", ""))
    end
  end
end

--- Why a package runs outside the capability sandbox, or nil when it runs
--- inside it with only the capabilities it declares.
--! #SEC The KIND does not answer this alone. Three things run with the
--! machine's own authority:
--!   * a service: rc.d runs it as the principal it declares and as ROOT when
--!     it declares none, through the KERNEL loader (allowUserLibs);
--!   * a boot SELF-TEST CHECK: kernel/selftest.lua runs every check in
--!     /usr/lib/selftest/ inside the kernel whenever the machine is armed;
--!   * a library the SHELL loads by name (KERNEL_CONTEXT_LIBS): it runs in
--!     the shell's process, in the kernel's _G. mouse is a "command" and
--!     blockfs a "lib", so a package of either name passed for a sandboxed
--!     one: an ADMIN could install it, and `pkg fetch` offered it on a
--!     stranger's key.
--! Compared case-folded (targetKey), as every target is.
local SELFTEST_ROOT = "/usr/lib/selftest/"
function pkg.outsideSandbox(m)
  if type(m) ~= "table" then return nil end
  if m.kind == "service" then
    return "a service, whose code runs as root at boot"
  end
  for _, t in ipairs(type(m.files) == "table" and m.files or {}) do
    if targetKey(t):sub(1, #SELFTEST_ROOT) == SELFTEST_ROOT then
      return "a boot self-test check, which runs inside the kernel when the battery is armed"
    end
    local mod = kernelModuleOf(t)
    if mod and KERNEL_CONTEXT_LIBS[mod] then
      return "the '" .. mod .. "' library, which the shell runs with full system authority"
    end
  end
  return nil
end

--! #SEC (pentest, Sep 2026) — installing any of those is a ROOT act, not
--! merely ADMIN. An ADMIN who could install one could run code as root,
--! which made every ROOT-only line elsewhere (the shadow file's write, root
--! accounts, `protect off`, mounting over a protected path) a courtesy an
--! ADMIN could walk around. Everything else stays ADMIN: it runs sandboxed
--! with only its declared capabilities, and a `driver` reaches raw hardware
--! but only the component types its caps name, still inside the sandbox. A
--! kernel/boot session (the installer) is exempt; the login principal,
--! which adminGate lets through, is NOT -- it is guest-tier and has no
--! business installing anything. (test_pkg_service_root.lua)
local ROOT_TIER = 3
local function serviceInstallGate(m, opts)
  local why = pkg.outsideSandbox(m)
  if not why or not users then return true end
  local session = (type(opts) == "table" and opts.session) or nil
  if not session and users.currentSession then session = users.currentSession() end
  if session and session.isKernel then return true end
  if session and type(session.tier) == "number" and session.tier >= ROOT_TIER then return true end
  return false, "only root may install " .. why .. " (outside the package sandbox)"
end
pkg._serviceInstallGate = serviceInstallGate   -- test hook

--- Is the file at `target` exactly what `m` ships there? Only its recorded
--- hash can say, so a manifest without one answers no.
local function isShipped(m, target)
  local want = type(m.hashes) == "table" and m.hashes[target]
  local okC, c = pcall(require, "kernel.crypto")
  if type(want) ~= "string" or not okC or type(c) ~= "table" or not c.hash then return false end
  local data = fs.readFile(target)
  return data ~= nil and c.hash(data) == want
end

-- ============================================================
-- The operator's settings
-- ============================================================
--! /etc/<name>.cfg is the one file a package ships for its user to EDIT, and
--! an upgrade put the shipped one over it without a word: webproxy's allow
--! list came back empty. So: a file that is still exactly what the installed
--! version shipped is the package's, and follows it; anything else is the
--! operator's. An upgrade leaves that where it is and puts a CHANGED default
--! beside it as <name>.cfg.new; whatever takes the package away moves it to
--! <name>.cfg.old, because left under its own name, owned by nobody, it would
--! refuse the next install. (test_pkg_config_kept.lua)
local function isSettings(target)
  return type(target) == "string" and target:match("^/etc/[^/]+%.cfg$") ~= nil
end
--- Has the operator changed `target` since `m` put it there? With no hash on
--- record nobody can say, and that counts as changed.
local function isEdited(m, target)
  return isSettings(target) and fs.exists(target) and not isShipped(m, target)
end
--- `path`, or the first of path2, path3 ... that nothing has yet.
local function freeName(path)
  if not fs.exists(path) then return path end
  for i = 2, 99 do
    if not fs.exists(path .. i) then return path .. i end
  end
  return nil
end
--- Move edited settings out of the way. Returns where they are now.
local function setAside(target)
  local to = freeName(target .. ".old")
  if to then
    local ok, moved = pcall(fs.rename, target, to)
    if ok and moved then return to end
  end
  return target
end

--- Write `dest` so that it has its name only once it is whole.
--! Under /etc a file nobody owns stops the next install, so a power cut must
--! not leave a part of one there. Not fs.writeFileAtomic: boot takes what
--! that was writing for whole, and gives it the name if no file has it.
local function writeStaged(dest, data)
  local tmp = dest .. ".pkg-tmp"
  local ok, why = fs.writeFile(tmp, data)
  if ok and fs.exists(dest) then
    pcall(fs.remove, dest)
    if fs.exists(dest) then ok, why = false, "the file there could not be replaced" end
  end
  if ok then ok, why = fs.rename(tmp, dest) end
  if not ok then pcall(fs.remove, tmp) end
  return ok, why
end

--- nil, or why `m` may not write one of its targets. `prior` is the file
--- list of the version being upgraded, which it may of course replace.
local function protectedTargetRefusal(m, prior)
  if type(m) ~= "table" or type(m.files) ~= "table" then return nil end
  local sys = {}
  local list = serialize and serialize.loadFile(fs, SYSTEM_MANIFEST)
  if type(list) == "table" then
    for _, e in ipairs(list) do
      if type(e) == "table" and type(e.path) == "string" then sys[targetKey(e.path)] = true end
    end
  elseif log then
    log.warn("pkg", "cannot read " .. SYSTEM_MANIFEST .. "; system files are not protected from packages")
  end
  local owned = {}
  for _, other in pairs(installed) do
    for _, f in ipairs(other.files or {}) do owned[targetKey(f)] = true end
  end
  for _, f in ipairs(prior or {}) do owned[targetKey(f)] = true end
  for _, target in ipairs(m.files) do
    local key = targetKey(target)
    if sys[key] then return tostring(target) .. " is a TOS system file" end
    local mod = kernelModuleOf(target)
    if mod then
      if RESERVED_LIB_NAMESPACES[mod] then
        return tostring(target) .. " would be loaded by the kernel as its own '"
          .. mod .. "' module"
      end
      local owners = KERNEL_CONTEXT_LIBS[mod]
      if owners and not owners[m.name] then
        local names = {}
        for n in pairs(owners) do names[#names + 1] = n end
        table.sort(names)
        return tostring(target) .. " is the '" .. mod .. "' library, which the shell "
          .. "runs with full system authority; only " .. table.concat(names, " / ")
          .. " may provide it"
      end
    end
    --! Unless it is, byte for byte, the file this package would put there:
    --! what an install that a power cut stopped leaves behind, which nothing
    --! owned and which then refused every install after it, --force included.
    if key:sub(1, 5) == "/etc/" and not owned[key] and fs.exists(target)
       and not isShipped(m, target) then
      return tostring(target) .. " already exists and no installed package owns it"
    end
  end
  return nil
end
pkg._protectedTargetRefusal = protectedTargetRefusal

-- ============================================================
-- Publisher identity
-- ============================================================
--! A package is its name PLUS the key that signs it
--! (docs/FEDERATED-REPOS.md). These are the one place a key is compared
--! and the one place it is described to an operator.

--- The key a verified verdict proves, lowercased; nil for unsigned or invalid.
local function verifiedKey(verdict)
  if type(verdict) ~= "table" or type(verdict.key) ~= "string" then return nil end
  if verdict.state ~= "trusted" and verdict.state ~= "unknown" then return nil end
  return verdict.key:lower()
end

--- "alice (ABCD 1234 …)", "an untrusted key (ABCD …)", or "no signature".
--- The label is the one the OPERATOR gave the key, never the disk's.
local function describeKey(key, label)
  if type(key) ~= "string" then return "no signature" end
  local okS, ps = pcall(require, "kernel.pkgsign")
  local fp = (okS and ps and ps.fingerprint) and ps.fingerprint(key) or key:sub(1, 16)
  if okS and ps and ps.labelForKey and not label then label = ps.labelForKey(key) end
  return (label and ("'" .. label .. "'") or "an untrusted key") .. " (" .. fp .. ")"
end

--- One `requires` entry as name, constraint, optional, key -- from either
--- shape: { name=, version=, optional=, key= } or "name [constraint]".
--- A key that is not 64 hex is not a pin; validateManifest refuses the
--- manifest that carries it (pkg.plan runs it before anything installs).
local function parseRequire(req)
  if type(req) == "table" then
    local key = (type(req.key) == "string" and #req.key == 64 and not req.key:find("[^%x]"))
      and req.key:lower() or nil
    return req.name, req.version, req.optional and true or false, key
  elseif type(req) == "string" then
    local n, c = req:match("^(%S+)%s+(.+)$")
    if n then return n, c, false, nil end
    return req, nil, false, nil
  end
  return nil
end

--- The key a package's signature file CLAIMS, unverified. Enough to choose
--- between candidates without curve arithmetic per disk; install() is what
--- verifies it (opts.expectKey).
local function claimedKey(manifestPath)
  if type(manifestPath) ~= "string" then return nil end
  local okS, ps = pcall(require, "kernel.pkgsign")
  if not okS or type(ps) ~= "table" or not ps.readSig or not ps.sigPathFor then return nil end
  if ps.init then ps.init({ fs = fs, serialize = serialize, log = log }) end
  local sigPath = ps.sigPathFor(manifestPath)
  local rec = sigPath and ps.readSig(sigPath) or nil
  return rec and rec.key or nil
end

--- The key an INSTALLED package was verified as at install time.
local function installedKey(m)
  return type(m) == "table" and type(m._sigKey) == "string" and m._sigKey:lower() or nil
end

-- ============================================================
-- Contradictions
-- ============================================================
--! The four kinds are in docs/FEDERATED-REPOS.md; slice 1 finds the ones
--! local sources can have. Each is { kind=, name=, text=, id= }: `text` is
--! for the operator and names who needs what, `id` is stable across
--! versions so an upgrade can tell a contradiction it INTRODUCES from one
--! that was already there.

--- What `pname`'s requirement `req` makes of `provider` -- the manifest
--- that would answer it, signed by `providerKey` -- as contradictions.
--- `where` names the copy for the operator ("the installed lib",
--- "the copy in /mnt/disk2/lib").
local function requirementContradictions(pname, req, provider, providerKey, where)
  local out = {}
  local dep, constraint, _, pin = parseRequire(req)
  if not dep or type(provider) ~= "table" then return out end
  if constraint and not pkg.satisfiesConstraint(provider.version or "0.0.0", constraint) then
    out[#out + 1] = { kind = "version", name = dep,
      id = "version|" .. dep .. "|" .. constraint,
      text = string.format("%s requires '%s' %s, and %s is %s",
        pname, dep, constraint, where, tostring(provider.version)) }
  end
  if pin and providerKey ~= pin then
    out[#out + 1] = { kind = "publisher", name = dep,
      id = "publisher|" .. dep .. "|" .. pin,
      text = string.format("%s requires '%s' signed by %s, and %s has %s",
        pname, dep, describeKey(pin), where,
        providerKey and describeKey(providerKey) or "no signature") }
  end
  return out
end

local function providesName(m, name)
  for _, p in ipairs(type(m.provides) == "table" and m.provides or {}) do
    if p == name then return true end
  end
  return false
end

--- Installed packages whose requirements `m` would not meet if it were
--- installed as it stands, signed by `key`: the reverse of the check above.
--- Sorted by the dependent's name, so a refusal reads the same every time.
--- `instead` maps installed names to the manifests the same install puts in
--- their place: those are the ones that count.
local function brokenDependents(m, key, instead)
  local out, names = {}, {}
  local answers = { [m.name] = true }
  --! A name the installed version provided and this one does not, with nobody
  --! else to answer it. An upgrade that dropped one went in, and left what
  --! needed it without. (test_pkg_plan.lua)
  local cur = installed[m.name]
  local function dropped(dep)
    if answers[dep] or not cur or not providesName(cur, dep) or installed[dep] then return false end
    for n, other in pairs(installed) do
      if n ~= m.name and providesName(instead and instead[n] or other, dep) then return false end
    end
    return true
  end
  -- A name m `provides` counts only while no package of that name is
  -- installed, the same rule findProvider applies.
  for _, p in ipairs(type(m.provides) == "table" and m.provides or {}) do
    if not installed[p] then answers[p] = true end
  end
  for dname in pairs(installed) do names[#names + 1] = dname end
  table.sort(names)
  for _, dname in ipairs(names) do
    local d = instead and instead[dname] or installed[dname]
    if dname ~= m.name and type(d.requires) == "table" then
      for _, req in ipairs(d.requires) do
        local dep, _, optional = parseRequire(req)
        if dep and not optional and dropped(dep) then
          out[#out + 1] = { kind = "breaks", name = dep, id = "breaks|" .. dname .. "|missing|" .. dep,
            text = string.format("the installed %s requires '%s', which %s %s does not provide",
              dname, dep, m.name, tostring(m.version)) }
        end
        if dep and answers[dep] then
          for _, c in ipairs(requirementContradictions("the installed " .. dname, req, m, key,
              "the " .. tostring(m.name) .. " being put in")) do
            c.kind, c.id = "breaks", "breaks|" .. dname .. "|" .. c.id
            out[#out + 1] = c
          end
        end
      end
    end
  end
  return out
end

-- ============================================================
-- Upgrades
-- ============================================================
--! There was no update path at all: `pkg.install` refused over an existing
--! package ("uninstall first"), and nothing ever compared what is installed
--! against what a disk is offering. The version machinery
--! (compareVersion / satisfiesConstraint) already existed — it was only
--! being used to satisfy dependency constraints, never to notice that the
--! floppy in the drive has something newer.
--!
--! An upgrade is deliberately NOT "install over the top". It is:
--!   1. verify the candidate (hash gate, licence, conflicts) FIRST
--!   2. remember the enable state and the rc boot marker
--!   3. remove the old version's files, INCLUDING the ones the new version
--!      no longer ships (an install-over would strand those forever)
--!   4. install the new one
--!   5. put the enable state and boot marker back
--! Step 3 is why this cannot be a flag on install: the set of files to
--! delete is the difference between two manifests.

--! The first place that had the package used to answer for it. With last
--! month's disk and this month's both in, `pkg upgrade --all` had "Nothing to
--! upgrade". (test_pkg_shared_upgrade.lua)
--- The copy on a disk that an upgrade of `name` takes: a newer one of its own
--- publisher, else a newer one (which is refused, and why), else any. Of
--- those the newest, and of equals the first found.
--- Returns { dir=, root=, version= }, or nil.
local function copyFor(name, roots)
  local cur, best = installed[name], nil
  local key = installedKey(cur)
  for _, root in ipairs(roots) do
    local dir = fs.join(root, name)
    if fs.isDirectory(dir) then
      local m, _, path = loadAnyManifest(dir)
      if m and m.name == name then
        local v = m.version or "0.0.0"
        local rank = pkg.compareVersion(v, cur.version or "0.0.0") <= 0 and 0
          or (not key or claimedKey(path) == key) and 2 or 1
        if not best or rank > best.rank
           or rank == best.rank and pkg.compareVersion(v, best.version) > 0 then
          best = { dir = dir, root = root, version = v, rank = rank }
        end
      end
    end
  end
  return best
end

--- Packages with a newer version available: on a mounted disk, or, with an
--- internet card, in a configured repo (`opts.remote = false` skips repos).
--- A repo's copy carries remote = true and its repo's name. Pure w.r.t. side
--- effects, the repo indexes aside. The second result is the configured repos
--- that list an older version of an installed package than another one does
--- (pkgremote.behind, each with name =).
--- @return { { name=, from=, to=, dir=, root= | repo=, remote= }, ... }, by name
function pkg.outdated(opts)
  opts = opts or {}
  local out, at = {}, {}
  local function offer(e, entry)
    local cur = installed[e.name]
    if not (cur and e.version and cur.version) then return end
    if pkg.compareVersion(e.version, cur.version) <= 0 then return end
    local i = at[e.name]
    if i and pkg.compareVersion(e.version, out[i].to) <= 0 then return end
    entry.name, entry.from, entry.to = e.name, cur.version, e.version
    if i then out[i] = entry else out[#out + 1] = entry; at[e.name] = #out end
  end
  local roots = pkg.repoRoots()
  for name in pairs(installed) do
    local c = copyFor(name, roots)
    if c then offer({ name = name, version = c.version }, { dir = c.dir, root = c.root }) end
  end
  --! A package fetched from a repo was never offered an update: this looked
  --! at mounted disks only, and `pkg upgrade` could not fetch. Configured
  --! repos only, the same ones `pkg remote` lists.
  local rm = opts.remote ~= false and remoteMod() or nil
  local late = {}
  if rm and rm.online and rm.online() then
    for _, e in ipairs(pkg.listRemoteAvailable() or {}) do
      offer(e, { repo = e.repo, remote = true })
    end
    for name in pairs(installed) do
      for _, b in ipairs(rm.behind(name)) do b.name = name; late[#late + 1] = b end
    end
    table.sort(late, function(a, b)
      return a.repo < b.repo or a.repo == b.repo and a.name < b.name
    end)
  end
  table.sort(out, function(a, b) return a.name < b.name end)
  return out, late
end

--- Upgrade from a configured repo: fetch to staging, then the ordinary upgrade
--- on exactly that copy, with every gate it runs (signature first, the same
--- publisher, contradictions), and the staging gone afterwards. Configured
--- repos only: one nobody configured is held to the floor in installRemote,
--- which an upgrade does not have, so fetch is not given discoveredPolicy.
--! `pkg outdated` offers the newest copy any configured repo lists, and this
--! fetched from the first repo that had the package at all: with an old
--! mirror first in the list the answer was "already at 1.0.0", for good. The
--! repos whose index has been read are tried newest first now. One whose copy
--! is not what its index says, not this publisher's, or damaged gives way to
--! the next, so it can not keep the others' update from arriving.
--! (test_pkg_mirrors.lua)
--- @tier admin
function pkg.upgradeRemote(name, opts)
  opts = opts or {}
  local g, gErr = adminGate(opts)
  if not g then return false, gErr end
  if not installed[name] then return false, "not installed: " .. tostring(name) end
  local rm, rmErr = remoteMod()
  if not rm then return false, rmErr end
  local cur = installed[name]
  local key, from = installedKey(cur), {}
  local function newer(v) return pkg.compareVersion(v or "0.0.0", cur.version or "0.0.0") > 0 end
  for i, l in ipairs(rm.listed(name)) do
    if newer(l.version) and not (key and l.key and l.key ~= key) then
      l.at = i; from[#from + 1] = l
    end
  end
  table.sort(from, function(a, b)
    local d = pkg.compareVersion(a.version, b.version)
    return d > 0 or d == 0 and a.at < b.at
  end)
  if #from == 0 then from[1] = {} end        -- the first repo that has it, as a fetch does
  local first
  for i, l in ipairs(from) do
    local dir, err = rm.fetch(name, { repo = l.repo })
    local ok, res = false, "could not fetch " .. tostring(name) .. ": " .. tostring(err)
    local unfit = not dir
    if dir then
      local m, _, mpath = loadAnyManifest(dir)
      unfit = l.repo and (not m or m.name ~= name or not newer(m.version) or key and claimedKey(mpath) ~= key)
      if not unfit or not first and i == #from then
        local o = {}
        for k, v in pairs(opts) do o[k] = v end
        o._candidate = { dir = dir, root = dir:match("^(.*)/[^/]+$") }
        ok, res = pkg.upgrade(name, o)
        -- E-608 a damaged file, E-609 a bad signature: the copy's own fault.
        unfit = installed[name] == cur and tostring(res):find("%[E%-60[89]") ~= nil
      else
        res = "the copy in repo '" .. l.repo .. "' is not a newer " .. name .. " by the same publisher"
        rm.disbelieve(l.repo, name)
      end
      rm.cleanup(dir)
    end
    if ok then return ok, res end
    first = first or res
    if not unfit then return ok, res end
    if log then log.warn("pkg", "upgrade of " .. name .. " from " .. tostring(l.repo) .. ": " .. tostring(res)) end
  end
  return false, first
end

--- Turn a package's files under /usr into one archive (kernel/pkgfs.lua).
--- Reversible with pkg.expand. Nothing about the package changes: its signed
--- manifest is untouched, because the files read back the same.
--- @tier admin
function pkg.compact(name, opts)
  local g, gErr = adminGate(opts)
  if not g then return false, gErr end
  local m = installed[name]
  if not m then return false, "not installed: " .. tostring(name) end
  local targets = {}
  for _, t in ipairs(m.files or {}) do
    if t:sub(1, 5) == "/usr/" and fs.exists(t) then targets[#targets + 1] = t end
  end
  if #targets == 0 then return false, "nothing of " .. name .. " is under /usr" end
  local okP, pkgfs = pcall(require, "kernel.pkgfs")
  if not okP then return false, "package archives are not on this install" end
  pkgfs.init({ fs = fs, log = log })
  return pkgfs.compact(name, targets)
end

--- Back to loose files. An edit made since stays, and so does a removal.
--- @tier admin
function pkg.expand(name, opts)
  local g, gErr = adminGate(opts)
  if not g then return false, gErr end
  local pkgfs = package.loaded["kernel.pkgfs"]
  if not (pkgfs and pkgfs.has(name)) then return false, "not compact: " .. tostring(name) end
  return pkgfs.expand(name)
end

local upgradeRefusal   -- below, beside the reader install() shares with it

-- ============================================================
-- The old version, until the new one has proved itself
-- ============================================================
--! pkg.upgrade checks what it can before it removes anything, and that is
--! enough when the upgrade is the whole job. When it is one step of an
--! install (pkg.plan moved a shared library up), a LATER step can still
--! fail: the application's own files are damaged, the disk fills up. Then a
--! library nobody asked about would have changed for nothing. So its old
--! files are copied to /var/pkg/undo/<name> first and go back if anything
--! after that does not work out. A power cut in between leaves them there,
--! and the next use of the package manager puts back what is missing.
--! (test_pkg_shared_upgrade.lua)
local UNDO_ROOT = "/var/pkg/undo"

local function dropTree(path)
  if fs.isDirectory(path) then
    for _, n in ipairs(fs.list(path) or {}) do dropTree(fs.join(path, (n:gsub("/$", "")))) end
  end
  pcall(fs.remove, path)
end

-- Only when it is empty: the disk removes a folder with all that is in it.
local function dropUndoRoot()
  local left, why = fs.list(UNDO_ROOT)
  if left and #left == 0 and not why then pcall(fs.remove, UNDO_ROOT) end
end

--- Keep installed package `name` as it is now. Returns what putBack wants,
--- or nil and why. Settings somebody edited are not copied: an upgrade
--- leaves them where they are, or moves them and says where.
local function keepOld(name)
  local cur = installed[name]
  local dir = fs.join(UNDO_ROOT, name)
  local rec = { m = cur, at = {}, off = {}, state = fs.readFile(fs.join(PKG_ROOT, name, "state")) }
  for _, t in ipairs(cur.files or {}) do rec.at[#rec.at + 1] = t end
  for _, t in pairs(type(cur._configNew) == "table" and cur._configNew or {}) do rec.at[#rec.at + 1] = t end
  for _, stem in ipairs(pkg.serviceStems(name)) do
    rec.off[stem] = fs.exists("/etc/rc.d/" .. stem .. ".disabled")
  end
  dropTree(dir)
  fs.makeDirectory(dir)
  local ok, why = true, nil
  for i, t in ipairs(rec.at) do
    if ok and fs.exists(t) and not isEdited(cur, t) then
      ok, why = fs.copyFile(t, fs.join(dir, tostring(i)))
    end
  end
  if ok then ok, why = serialize.saveFile(fs, fs.join(dir, "record.lua"), rec) end
  if not ok then dropTree(dir); return nil, tostring(why) end
  rec.dir = dir
  return rec
end

--- Undo an upgrade: the version `rec` holds is installed again, with its
--- files, state, boot markers and settings as keepOld found them.
local function putBack(rec, opts)
  local m, dir = rec.m, rec.dir
  local held = {}         -- its files: true with a copy here, false for an edited setting
  for i, t in ipairs(rec.at) do held[t] = fs.exists(fs.join(dir, tostring(i))) end
  -- Installed as this very version, it never went, or only some of its files
  -- did: those come back, and nothing else is touched.
  local half, gone = installed[m.name] and installed[m.name].version == m.version, {}
  if installed[m.name] and not half then
    local keep = {}
    for _, t in ipairs(installed[m.name].files or {}) do
      if isSettings(t) and held[t] == false then keep[t] = {} end
    end
    pkg.uninstall(m.name, { session = opts.session, _internalUpgrade = true, _keep = keep })
  end
  for _, s in ipairs(rec.moved or {}) do
    if not fs.exists(s.path) then pcall(fs.rename, s.now, s.path) end
  end
  for i, t in ipairs(rec.at) do
    gone[t] = held[t] and not (half and fs.exists(t)
      and (isSettings(t) or fs.size(t) == fs.size(fs.join(dir, tostring(i)))))
  end
  -- What says that a service stays off goes back before the service does.
  for stem, off in pairs(rec.off) do
    local marker = "/etc/rc.d/" .. stem .. ".disabled"
    if half and not gone["/etc/rc.d/" .. stem .. ".lua"] then -- it is as it was
    elseif off then fs.writeFile(marker, "1") else pcall(fs.remove, marker) end
  end
  local home = fs.join(PKG_ROOT, m.name)
  fs.makeDirectory(home)
  if rec.state and not (half and fs.exists(fs.join(home, "state"))) then
    fs.writeFile(fs.join(home, "state"), rec.state)
  end
  local lost = {}
  for i, t in ipairs(rec.at) do
    if gone[t] then
      local from = fs.join(dir, tostring(i))
      fs.makeDirectory(t:match("^(.+)/[^/]*$"))
      if fs.exists(t) then pcall(fs.remove, t) end
      -- /usr is a layer of its own once a package is compact, and a rename
      -- does not cross that. One at a time, so it never needs much room.
      if not fs.rename(from, t) and not fs.copyFile(from, t) then lost[#lost + 1] = t end
      pcall(fs.remove, from)
    end
  end
  if not half and not serialize.saveFile(fs, fs.join(home, "package.lua"), m) then
    lost[#lost + 1] = "its manifest"
  end
  installed[m.name] = m
  pkg.flushCommandCache()
  pkg.forgetModules(m.files, pkg.serviceStems(m.name))
  pkg.syncCriticalBackup()
  dropTree(dir)
  local any = not half
  for _, back in pairs(gone) do any = any or back end
  if log and any then
    log.warn("pkg", "Put " .. m.name .. " " .. tostring(m.version) .. " back"
      .. (#lost > 0 and (", without " .. table.concat(lost, ", ")) or ""))
  end
  return #lost == 0 and (m.name .. " is back at " .. tostring(m.version))
    or ("could not put back all of " .. m.name .. " " .. tostring(m.version) .. ": "
        .. table.concat(lost, ", "))
end

--! The manifest is the last thing an uninstall removes, so a package that is
--! still listed can have lost any of its files. Taken for a finished one, its
--! copies here were thrown away, and they were the only ones left.
--! (test_pkg_shared_upgrade.lua)
--- What a power cut left in UNDO_ROOT: a package that is gone, or still at its
--- old version, gets back what it lost. At the new one it had finished moving.
local function settleUndo(opts)
  if not fs.exists(UNDO_ROOT) then return end
  for _, n in ipairs(fs.list(UNDO_ROOT) or {}) do
    local name = n:gsub("/$", "")
    local dir = fs.join(UNDO_ROOT, name)
    local rec, why = serialize.loadFile(fs, fs.join(dir, "record.lua"))
    if type(rec) == "table" and type(rec.m) == "table" and rec.m.name == name
       and (not installed[name] or installed[name].version == rec.m.version) then
      rec.dir = dir
      putBack(rec, opts)
    elseif rec == nil and why then       -- short of memory, perhaps: another time
      if log then log.warn("pkg", "Cannot read what was kept of " .. name .. ": " .. tostring(why)) end
    else dropTree(dir) end
  end
  dropUndoRoot()
end

-- For kernel.pkg, when it is first used after a boot.
function pkg._settleUndo()
  settleUndo({})
end

--- Upgrade one installed package to the newest version on offer.
--- opts.force            proceed past conflicts / allow a downgrade
--- opts.allowUnverified  same meaning as install's
--- @return ok, summary | false, err
--- @tier admin
function pkg.upgrade(name, opts)
  opts = opts or {}
  local g, gErr = adminGate(opts)  -- #SEC CR-5
  if not g then return false, gErr end
  if not opts._undo then settleUndo(opts) end
  local cur = installed[name]
  if not cur then return false, "not installed: " .. tostring(name) end

  -- upgradeRemote hands over the copy it staged.
  local pkgDir, root
  if type(opts._candidate) == "table" then
    pkgDir, root = opts._candidate.dir, opts._candidate.root
  else
    local roots = pkg.repoRoots()
    for _, r in ipairs(opts.extraRoots or {}) do roots[#roots + 1] = r end
    local c = copyFor(name, roots)
    if c then pkgDir, root = c.dir, c.root end
  end
  if not pkgDir then
    return false, "no source for " .. name .. " on any repo or inserted disk"
  end
  local m, source, manifestPath, manifestBytes = loadAnyManifest(pkgDir)
  if not m then return false, "unreadable manifest for " .. name end
  --! findInRepos holds a disk to this. A repo's copy (_candidate) was not,
  --! and one of another name removed this package and put that in.
  --! (test_pkg_fetch_identity.lua)
  if m.name ~= name then
    return false, "refusing to upgrade '" .. name .. "': the copy in " .. tostring(pkgDir)
      .. " is '" .. tostring(m.name) .. "'"
  end

  local cmp = pkg.compareVersion(m.version or "0.0.0", cur.version or "0.0.0")
  if cmp == 0 and not opts.force then
    return false, string.format("%s is already at %s", name, tostring(cur.version))
  end
  if cmp < 0 and not opts.force then
    return false, string.format(
      "%s on the disk is OLDER (%s < %s) — pass force to downgrade",
      name, tostring(m.version), tostring(cur.version))
  end

  -- Verify BEFORE touching anything: a failed gate must not leave the
  -- machine with the old version already deleted.
  local vOk, vErr = pkg._verificationGate(m, opts.allowUnverified)
  if not vOk then return false, vErr end
  local licOk, licErr = pkg.verifyLicenseKey(m, opts.licenseKey)
  if not licOk then return false, "license check failed: " .. tostring(licErr) end
  local conflicts = pkg.findConflicts(m, name)
  if #conflicts > 0 and not opts.force then
    return false, "conflicts: " .. pkg.describeConflicts(conflicts) .. "  [E-613 ERR_PKG_CONFLICT]"
  end
  --! #SEC (pentest, Sep 2026) — refusals install() would make AFTER the old
  --! version is gone are made here, while it is still installed. A candidate
  --! that fails validation or targets a protected path otherwise costs the
  --! operator the working version it was meant to replace.
  local vmOk, vmErr = validateManifest(m)
  if not vmOk then return false, "invalid manifest: " .. tostring(vmErr) end
  -- #SEC (pentest, Sep 2026) — upgrading INTO one needs ROOT too, so an ADMIN
  -- cannot turn a command package they may upgrade into a root service.
  local svcOk, svcErr = serviceInstallGate(m, opts)
  if not svcOk then return false, "refusing to upgrade '" .. name .. "': " .. svcErr end
  local prot = protectedTargetRefusal(m)
  if prot then return false, "refusing to upgrade '" .. name .. "': " .. prot .. "  [E-612 ERR_PKG_PROTECTED_TARGET]" end
  -- And what it needs to run, which only install() asked.
  local rt = pkg.runtimeRefusal(m)
  if rt and not opts.force then return false, "refusing to upgrade '" .. name .. "': " .. rt end
  --! The signature gate, too. It lived only in install(), which runs AFTER
  --! the old version is removed, so a candidate whose signature did not
  --! verify -- or an unsigned one under `pkg trust require on` -- deleted
  --! the working package and was then refused, leaving neither. (federated
  --! repos slice 1, finding 3; test_pkg_upgrade_identity.lua)
  local sigVerdict, sigRefusal = pkg._signGate(manifestPath, opts, manifestBytes)
  if sigRefusal then return false, "refusing to upgrade '" .. name .. "': " .. sigRefusal end

  --! An upgrade does not change who publishes a package. The candidate
  --! was chosen by NAME (findInRepos is first-match), so a trusted
  --! package upgraded silently to one signed by a stranger, or to an
  --! unsigned one, and `pkg info` said so only afterwards. Signed by K
  --! stays signed by K; gaining a signature is fine; --force is the way
  --! through for a publisher that really did change keys, until rotation
  --! notices exist (federated repos slice 4). expectKey makes install()
  --! hold the same line against the bytes IT reads. (finding 2;
  --! test_pkg_upgrade_identity.lua)
  local expectKey = opts.expectKey     -- a pin of the package it is upgraded for
  if expectKey and verifiedKey(sigVerdict) ~= expectKey then
    return false, "refusing to upgrade '" .. name .. "': it must be signed by "
      .. describeKey(expectKey) .. "  [E-611 ERR_PKG_WRONG_PUBLISHER]"
  end
  local curKey = type(cur._sigKey) == "string" and cur._sigKey:lower() or nil
  if curKey then
    local newKey = verifiedKey(sigVerdict)
    if newKey ~= curKey then
      if not opts.force then
        return false, string.format(
          "refusing to upgrade '%s': the installed version is signed by %s, and the "
          .. "candidate in %s has %s. An upgrade does not change who publishes a package; "
          .. "if the publisher really changed keys, confirm the new fingerprint with them "
          .. "over another channel, then use --force.",
          name, describeKey(curKey, cur._sigLabel), tostring(pkgDir),
          newKey and ("a different key: " .. describeKey(newKey)) or "no valid signature")
          .. "  [E-611 ERR_PKG_WRONG_PUBLISHER]"
      end
      if log then
        log.warn("pkg", "Upgrading '" .. name .. "' to a different publisher (--force): "
          .. describeKey(curKey, cur._sigLabel) .. " -> " .. describeKey(newKey))
      end
    else
      expectKey = curKey
    end
  end

  --! What this upgrade would contradict, found before anything is removed:
  --! the candidate's requirements against what is installed, and installed
  --! packages whose requirements the candidate would stop meeting (a
  --! dependent that needs lib <2 while lib goes to 2.1). Both used to pass
  --! unremarked. Only contradictions the upgrade INTRODUCES count: one the
  --! installed version already had is not made worse by replacing it, and
  --! refusing on it would leave a machine unable to upgrade its way out.
  --! (federated repos slice 1, finding 4; test_pkg_plan.lua)
  do
    local function problemsOf(pm, key)
      local out = {}
      for _, req in ipairs(type(pm.requires) == "table" and pm.requires or {}) do
        local dep, _, optional = parseRequire(req)
        if dep and dep ~= name then
          local have = findProvider(dep)
          if have then
            for _, c in ipairs(requirementContradictions(name .. " " .. tostring(pm.version),
                req, have, installedKey(have), "the installed " .. tostring(have.name))) do
              out[#out + 1] = c
            end
          elseif not optional then
            out[#out + 1] = { kind = "missing", name = dep, id = "missing|" .. dep,
              text = string.format("%s %s requires '%s', which is not installed (install it first)",
                name, tostring(pm.version), dep) }
          end
        end
      end
      for _, c in ipairs(brokenDependents(pm, key, opts._instead)) do out[#out + 1] = c end
      return out
    end
    local already = {}
    for _, c in ipairs(problemsOf(cur, installedKey(cur))) do already[c.id] = true end
    local introduced = {}
    for _, c in ipairs(problemsOf(m, verifiedKey(sigVerdict))) do
      if not already[c.id] then introduced[#introduced + 1] = c end
    end
    if #introduced > 0 then
      local why = pkg.describeContradictions(introduced)
      if not opts.force then return false, "refusing to upgrade '" .. name .. "': " .. why end
      if log then log.warn("pkg", "Upgrading '" .. name .. "' past contradictions (--force): " .. why) end
    end
  end

  -- Remember what to restore. `state` is the package-enable byte;
  -- the rc `.disabled` marker is the SEPARATE boot-start flag (they are
  -- different things — see the cluster-setup notes).
  local wasEnabled = pkg.isEnabled(name)
  local markers = {}
  for _, f in ipairs(cur.files or {}) do
    local stem = tostring(f):match("^/etc/rc%.d/(.+)%.lua$")
    if stem then
      markers[stem] = fs.exists("/etc/rc.d/" .. stem .. ".disabled")
    end
  end

  -- Files the new version drops. An install-over would leave these behind
  -- forever, owned by nothing.
  local keep = {}
  for _, f in ipairs(m.files or {}) do keep[f] = true end
  local orphaned = {}
  for _, f in ipairs(cur.files or {}) do
    if not keep[f] then orphaned[#orphaned + 1] = f end
  end

  -- Settings the operator has edited: target -> { was = the hash of the
  -- default they have seen }. install() adds `new`, where it put this
  -- version's default. One still beside them from the last upgrade counts as
  -- not seen, so it is put back.
  local keep = {}
  for _, t in ipairs(m.files or {}) do
    if isEdited(cur, t) then
      local beside = type(cur._configNew) == "table" and cur._configNew[t]
      local unseen = beside and fs.exists(beside)
      keep[t] = { was = not unseen and type(cur.hashes) == "table" and cur.hashes[t] or nil }
    end
  end

  local cannot = upgradeRefusal(cur, m, pkgDir, manifestPath, keep)
  if cannot then return false, "refusing to upgrade '" .. name .. "': " .. cannot end

  local upOk, upErr = pkg.uninstall(name, { session = opts.session,
                                            _internalUpgrade = true, _keep = keep,
                                            _keepMarkers = true })
  if not upOk then return false, "could not remove the old version: " .. tostring(upErr) end
  local movedAway = upErr.settings
  if opts._undo then opts._undo.moved = movedAway end

  local inOk, inErr = pkg.install(pkgDir, {
    session = opts.session, upgrading = true, force = opts.force,
    allowUnverified = opts.allowUnverified, licenseKey = opts.licenseKey,
    allowUnsigned = opts.allowUnsigned,  -- the gate above let it through on this
    expectKey = expectKey,
    _priorFiles = cur.files,   -- its own files, should their removal have failed
    _keep = keep,
  })
  if not inOk then
    if opts._undo then return false, inErr end      -- the caller puts it all back
    for t in pairs(keep) do movedAway[#movedAway + 1] = { path = t, now = setAside(t) } end
    local where = {}
    for _, s in ipairs(movedAway) do where[#where + 1] = s.now end
    return false, "upgrade FAILED after removing " .. name .. ": " .. tostring(inErr)
      .. " — reinstall it from the disk"
      .. (#where > 0 and ". Your settings are in " .. table.concat(where, ", ") or "")
  end
  local kept = {}
  for _, t in ipairs(m.files) do
    if keep[t] then kept[#kept + 1] = { path = t, new = keep[t].new } end
  end

  -- Restore the operator's choices.
  pcall(pkg.setEnabled, name, wasEnabled, { session = opts.session })
  for stem, wasDisabled in pairs(markers) do
    local marker = "/etc/rc.d/" .. stem .. ".disabled"
    if not fs.exists("/etc/rc.d/" .. stem .. ".lua") then wasDisabled = false end   -- dropped
    if wasDisabled and not fs.exists(marker) then pcall(fs.writeFile, marker, "1")
    elseif not wasDisabled and fs.exists(marker) then pcall(fs.remove, marker) end
  end

  if log then
    log.info("pkg", string.format("Upgraded %s %s -> %s (%d file(s) dropped)",
      name, tostring(cur.version), tostring(m.version), #orphaned))
  end
  return true, { name = name, from = cur.version, to = m.version,
                 dropped = orphaned, origin = source, enabled = wasEnabled,
                 kept = kept, settings = movedAway,
                 running = pkg.runningServices(pkg.serviceStems(name)) }
end

--- Drop from the module cache every module the kernel loader read from
--- one of `paths` (package.loadedFrom, kept by /init.lua), so the next
--- require reads the file on disk. Code still running keeps the table it
--- already holds.
---
--- An rc.d service loads its package's library through the kernel loader
--- (sandbox.lua, allowUserLibs), which keeps it for the whole boot. On the
--- headless machine a service restarted after `pkg upgrade` ran its new
--- script against the OLD library ("2.0.0/1.0.0") until a reboot.
--- Only modules recorded as coming from those exact files are dropped,
--- never a name: a package shipping /usr/lib/computer.lua cannot make the
--- real `computer` be forgotten. (test_pkg_lifecycle.lua)
--!
--! `stems` are the services those files belong to. While one of them runs it
--! waits: the package's commands got a second copy of the library, which
--! knew of no service. `mail` said its service was stopped, and `rbmk scram`
--! pressed AZ-5 behind the back of a controller that was running, so nothing
--! latched it. (test_pkg_running_service.lua)
function pkg.forgetModules(paths, stems)
  local from = package and package.loadedFrom
  if type(from) ~= "table" or type(paths) ~= "table" then return end
  local gone = {}
  for _, p in ipairs(paths) do gone[p] = true end
  --! It holds nothing of this file: rc keeps it, and the operations are let
  --! go after use (pkg.release).
  local function forget()
    for modName, path in pairs(from) do
      if gone[path] then package.loaded[modName], from[modName] = nil, nil end
    end
    gone = {}       -- once: the second service must not drop what the first loaded
  end
  local running = pkg.runningServices(stems)
  if #running == 0 then return forget() end
  local rc = package.loaded["kernel.rc"]
  for _, stem in ipairs(running) do rc.ended[stem] = forget end
end

--- Those of `stems` (rc.d names) that run now.
function pkg.runningServices(stems)
  local rc, out, is = package.loaded["kernel.rc"], {}, {}
  if not (stems and rc and rc.list and rc.ended) then return out end
  for _, s in ipairs(rc.list()) do is[s.name] = s.running end
  for _, stem in ipairs(stems) do if is[stem] then out[#out + 1] = stem end end
  return out
end

--- One-line summary of a conflict list, for an error message.
function pkg.describeConflicts(list)
  local parts = {}
  for _, c in ipairs(list or {}) do
    if c.kind == "file" then
      parts[#parts + 1] = string.format("%s is already installed by %s",
        c.path, c.other)
    else
      parts[#parts + 1] = c.detail
    end
  end
  return table.concat(parts, "; ")
end

-- FEAT-14 — soft-DRM key verification helper.
-- Returns (true) iff `userKey` hashes (with the package name as salt)
-- to one of the manifest's `license.keys` entries.
function pkg.verifyLicenseKey(manifest, userKey)
  if type(manifest) ~= "table" or type(manifest.license) ~= "table" then
    return true  -- no license attached → no check needed
  end
  if not manifest.license.requireKey then
    return true
  end
  if type(userKey) ~= "string" or userKey == "" then
    return false, "license key required"
  end
  local cryptoMod
  do local okC, c = pcall(require, "kernel.crypto"); if okC then cryptoMod = c end end
  if not cryptoMod or not cryptoMod.hash or not cryptoMod.ctEquals then
    return false, "crypto unavailable for license verification"
  end
  local actual = cryptoMod.hash(manifest.name .. "|" .. userKey)
  local keys = manifest.license.keys or {}
  for _, expected in ipairs(keys) do
    if cryptoMod.ctEquals(actual, expected) then return true end
  end
  return false, "license key rejected (no matching hash)"
end

-- #SEC (review, Jul 2026) — the reject-unverified-by-default decision.
-- Pure + exposed so it's unit-tested directly. A package passes when it
-- declares a SHA-256 for EVERY file in m.files. Returns
-- (ok, reason, complete): `complete` is whether the hash set was full
-- (false + allowUnverified = installed-but-flagged).
-- ============================================================
-- Publisher signatures
-- ============================================================
--! The hash gate below and this one answer DIFFERENT questions, and
--! collapsing them was the whole bug. `hashes` prove the bytes on the
--! disk are the bytes the manifest describes — i.e. the disk is not
--! corrupt. They cannot prove anything about WHO wrote the disk, because
--! whoever wrote the files also wrote the digests. A signature over the
--! manifest is what makes the digests attributable, and then the chain
--! runs signature → manifest → hashes → files.
--!
--! So: a signed package with no hashes is NOT verified (the signature
--! vouches for a manifest that promises nothing about the code), and a
--! hashed package with no signature is NOT attributed. Both gates run.
--!
--! `pkgsign` is required lazily. A machine that never meets a signed
--! package never loads the signature layer, and never loads the several
--! hundred lines of field arithmetic underneath it.
local function signGate(manifestPath, opts, manifestBytes)
  if not manifestPath then
    return { state = "unsigned", reason = "manifest path unknown" }, nil
  end
  local okS, ps = pcall(require, "kernel.pkgsign")
  if not okS or not ps then
    return { state = "unsigned", reason = "signature support unavailable" }, nil
  end
  ps.init({ fs = fs, serialize = serialize, log = log })
  -- manifestBytes: the bytes the caller PARSED (see readManifestFile).
  local verdict = ps.verifyManifest(manifestPath, manifestBytes)

  -- An INVALID signature is refused outright and has no override. It is
  -- not the absence of a signature; it is evidence that something
  -- rewrote a package that was signed. If this were overridable, or if
  -- it degraded to "unsigned", then corrupting a signature would be a
  -- way to reach the permissive path — which hands the gate away.
  if verdict.state == "invalid" then
    return verdict, "refusing to install '" .. tostring(manifestPath)
      .. "': its signature does not verify (" .. tostring(verdict.reason)
      .. "). This is tampering or corruption, not a missing signature, and there is no override."
      .. "  [E-609 ERR_PKG_SIGNATURE_INVALID]"
  end

  --! `pkg trust require on` has to mean signed BY SOMEONE THIS MACHINE
  --! TRUSTS, not merely "carries a signature".
  --!
  --! It used to refuse only `unsigned`, so a package signed by a key
  --! nobody had ever heard of installed with a warning. Anyone can
  --! generate a key in seconds and sign anything with it, so that gate
  --! stopped honest unsigned packages and nothing an attacker would
  --! actually do -- while reading, to an operator who had switched it
  --! on, like a guarantee of provenance.
  --!
  --! The two refusals are worded separately because the remedies are
  --! different: an unsigned package needs the publisher to sign it, an
  --! untrusted one needs a decision from the person at the keyboard.
  if ps.requiresSignature() and not opts.allowUnsigned then
    if verdict.state == "unsigned" then
      return verdict, "refusing to install an unsigned package: this machine is set to "
        .. "require signatures (pkg trust require off, or --allow-unsigned for one install)."
        .. "  [E-610 ERR_PKG_SIGNATURE_REQUIRED]"
    end
    if verdict.state == "unknown" then
      return verdict, "refusing to install '" .. tostring(manifestPath)
        .. "': its signature is valid but the key is not trusted here, and this machine "
        .. "is set to require signatures. Trust the publisher with 'pkg trust add <name> "
        .. tostring(verdict.key) .. "' (fingerprint " .. tostring(verdict.fingerprint)
        .. " -- compare it with the publisher over a channel that is NOT this package), "
        .. "or use --allow-unsigned for one install." .. "  [E-610 ERR_PKG_SIGNATURE_REQUIRED]"
    end
  end

  return verdict, nil
end

pkg._signGate = signGate

function pkg._verificationGate(m, allowUnverified)
  local files = (m and m.files) or {}
  local haveHashes = type(m and m.hashes) == "table"
  local complete = haveHashes
  if haveHashes then
    for _, target in ipairs(files) do
      if type(m.hashes[target]) ~= "string" then complete = false; break end
    end
  end
  if complete then return true, nil, true end
  if allowUnverified then return true, nil, false end
  local why = haveHashes and "manifest is missing hashes for some files"
    or "manifest declares no file hashes"
  return false, "refusing to install unverified package '" .. tostring(m and m.name)
    .. "' (" .. why .. "). Re-run with --allow-unverified to override." .. "  [E-607 ERR_PKG_UNVERIFIED]", false
end

--! #MEM — a file read builds its string in a Lua buffer, and a buffer
--! allocation fails on a full heap without the collection an ordinary
--! allocation gets first (hal.reclaim says why). Loading this module and
--! checking the package leaves plenty of garbage, and on a 2 MB machine a
--! 12 KB read then failed one install in five. So: collect before copying
--! when the heap reads low (a reading counts garbage as used, so a high
--! one costs nothing), and collect once more and retry a read that runs
--! out of memory. A failure that survives the retry is a real one.
local function reclaim()
  local okH, halMod = pcall(require, "kernel.hal")
  return okH and type(halMod) == "table" and halMod.reclaim and halMod.reclaim() or false
end
local function reclaimIfLow()
  local okCm, compMod = pcall(require, "computer")
  if okCm and compMod and compMod.freeMemory and compMod.freeMemory() < 256 * 1024 then reclaim() end
end

--- The content of one of `m`'s files as `srcDir` has it, checked against its
--- declared hash; or nil and why, with the error code.
local function readSource(m, srcDir, target, cryptoMod)
  -- Cooperative slice between files (#REV multi-seat freeze): each
  -- file's read→hash-verify→write stays atomic within its resume;
  -- other seats get a turn between files (hashing is the slow part
  -- on software-crypto boxes). No-op outside a yieldable process.
  local okP, procMod = pcall(require, "kernel.process")
  if okP and procMod and procMod.yieldCooperative then procMod.yieldCooperative() end
  -- Source path. Native packages lay their files out AT their install
  -- paths, so source and target are the same and this is `srcDir .. target`
  -- exactly as it always was. A translated OPPM manifest carries a
  -- fileMap (target → repo-relative source) and, for a repo index, the
  -- _srcBase those sources are relative to; both are produced by
  -- loadAnyManifest and validated by the installer.
  local mapped = m.fileMap and m.fileMap[target]
  local src
  if mapped then
    src = fs.normalize((m._srcBase or srcDir) .. "/" .. mapped)
    --! An OPPM key's first segment is the BRANCH ("master/gui/gui.lua"):
    --! OPPM appends the key to a raw URL, where that is right, and `pkg
    --! fetch` stages files the same way, so the literal path is tried
    --! first and still wins when it exists. A git CHECKOUT of that branch
    --! has no such directory -- the file is gui/gui.lua -- so a cloned
    --! OPPM repo on a floppy read as "missing source file". Only for a
    --! translated programs.cfg (_srcBase), and the hash check below
    --! applies to whichever copy is read. (test_oppm_index.lua)
    if m._srcBase and not fs.exists(src) then
      local rest = mapped:match("^[^/]+/(.+)$")
      if rest then
        local alt = fs.normalize(m._srcBase .. "/" .. rest)
        if fs.exists(alt) then src = alt end
      end
    end
  else
    -- Unchanged from before fileMap existed: a native package's files
    -- sit at their install paths under the package directory. Kept as
    -- the literal old expression so the common path cannot regress.
    src = fs.normalize(srcDir .. target)
  end
  local data, readErr = fs.readFile(src)
  if not data and tostring(readErr):find("not enough memory", 1, true) and reclaim() then
    data, readErr = fs.readFile(src)
    if log then
      log.info("pkg", "reading " .. tostring(target) .. " ran out of memory; collected and "
        .. (data and "read it" or "it failed again"))
    end
  end
  if not data then
    -- readFile says WHY, and "missing" is only one answer. At 1 MB the
    -- read of a 14 KB file on the floppy ran out of memory, and the
    -- install said "missing source file" for a file that was there --
    -- which sends a player looking for a damaged disk.
    -- (test_pkg_read_reason.lua)
    if fs.exists(src) then
      return nil, "cannot read source file " .. src .. ": " .. tostring(readErr or "read failed")
        .. "  [E-605 ERR_PKG_FILE_UNREADABLE]"
    end
    return nil, "missing source file: " .. src .. "  [E-604 ERR_PKG_FILE_MISSING]"
  end
  -- #SEC CR-4 — verify when a hash is declared for this file.
  local expected = cryptoMod and m.hashes[target]
  if expected and not cryptoMod.ctEquals(cryptoMod.hash(data), expected) then
    return nil, "hash mismatch on " .. target .. "  [E-608 ERR_PKG_HASH_MISMATCH]"
  end
  return data
end

--- kernel.crypto when `m` declares hashes; nil when it does not; false and
--- why when it does and there is nothing to check them with.
local function hashChecker(m)
  if type(m.hashes) ~= "table" then return nil end
  local okC, c = pcall(require, "kernel.crypto")
  if not okC or not c or not c.hash or not c.ctEquals then
    return false, "crypto unavailable; cannot verify install hashes"
  end
  return c
end

--! What an upgrade can find out about the new files BEFORE the old ones go:
--! that each is there, readable and undamaged, and that they fit. It used to
--! remove the working version first and meet a bad floppy or a full disk
--! after, which left neither. Every file is read twice for this; that is a
--! second or two on a big package. (test_pkg_half_done.lua)
--- nil when `cur` can give way to `m` from `srcDir`, or why not.
function upgradeRefusal(cur, m, srcDir, manifestPath, keep)
  local cryptoMod, cErr = hashChecker(m)
  if cErr then return cErr end
  reclaimIfLow()
  local function size(p) return fs.size and tonumber((fs.size(p))) or 0 end
  local need = size(manifestPath) + 1024
  for _, target in ipairs(m.files) do
    local data, why = readSource(m, srcDir, target, cryptoMod)
    if not data then return why end
    need = need + #data + 512          -- OC charges a file 512 bytes besides
  end
  local okF, free = pcall(fs.spaceFree or error, "/usr")
  if not okF or type(free) ~= "number" or not fs.size then return nil end
  local P = package.loaded["kernel.pkgfs"]
  local compact = P and P.has(cur.name)
  if compact then free = free + P.size(cur.name) + 512 end
  free = free + size(fs.join(PKG_ROOT, cur.name, "package.lua")) + 1024
  for _, t in ipairs(cur.files or {}) do
    if fs.exists(t) and not keep[t] and not (compact and t:sub(1, 5) == "/usr/") then
      free = free + size(t) + 512
    end
  end
  if need > free then
    return string.format("not enough room: it needs %d bytes, and %d are free once the "
      .. "installed version is out of the way", need, math.max(0, free))
  end
  return nil
end

--- @tier admin
function pkg.install(srcDir, opts)
  opts = opts or {}
  local g, gErr = adminGate(opts)  -- #SEC CR-5
  if not g then return false, gErr end
  if type(srcDir) ~= "string" or srcDir == "" then
    return false, "invalid source directory"
  end
  srcDir = fs.normalize(srcDir)

  local m, source, manifestPath, manifestBytes = loadAnyManifest(srcDir)
  if not m then return false, "no manifest in " .. srcDir .. ": " .. tostring(source) end
  if source == "oppm" then
    -- Provenance is recorded ON THE MANIFEST, so it survives into the
    -- installed registry (`installed[m.name] = m` below) and can be shown
    -- by `pkg info`. It used to be logged once at install time and then
    -- thrown away, which meant nothing downstream could ever act on it.
    m.origin = "openos"
    if type(m.capabilities) ~= "table" or #m.capabilities == 0 then
      m.capabilities = pkg.foreignDefaultCaps()
      m.capsFromCompat = true      -- shown by `pkg info`, not a manifest field
      if log then
        log.warn("pkg", "Foreign (OpenOS/OPPM) package '" .. tostring(m.name)
          .. "' declared no capabilities — granting the compat surface: "
          .. table.concat(m.capabilities, ", "))
      end
    end
    if log then
      log.info("pkg", "Loaded OPPM-compat manifest for " .. tostring(m.name))
    end
  end

  -- FEAT-14 — soft-DRM gate. Run before the on-disk side effects.
  local licOk, licErr = pkg.verifyLicenseKey(m, opts.licenseKey)
  if not licOk then
    return false, "license check failed: " .. tostring(licErr)
  end
  local ok, vErr = validateManifest(m)
  if not ok then return false, "invalid manifest: " .. vErr end

  -- #SEC (pentest, Sep 2026) — a package that runs outside the sandbox needs
  -- ROOT, not just ADMIN (see serviceInstallGate). Checked after the manifest is known and before
  -- any file is written; a dependency that is a service hits this too, via
  -- the nested pkg.install installWithDeps makes.
  local svcOk, svcErr = serviceInstallGate(m, opts)
  if not svcOk then return false, svcErr end

  -- What the package says it needs to run. --force goes past it, loudly,
  -- like any other contradiction.
  do
    local rt = pkg.runtimeRefusal(m)
    if rt and not opts.force then return false, rt end
    if rt and log then log.warn("pkg", "Installing past a runtime requirement (force): " .. rt) end
  end

  -- `opts.upgrading` is set by pkg.upgrade, which has already removed the
  -- old version's files and is entitled to reuse its paths.
  if installed[m.name] and not opts.upgrading then
    local cur = installed[m.name].version
    local cmp = pkg.compareVersion(m.version or "0.0.0", cur or "0.0.0")
    if cmp > 0 then
      return false, string.format(
        "%s %s is already installed and %s is newer — use `pkg upgrade %s`",
        m.name, tostring(cur), tostring(m.version), m.name)
    end
    return false, "already installed (uninstall first): " .. m.name
  end

  -- #SEC (pentest, Sep 2026) — system files, kernel-loaded module names and
  -- unowned /etc files. No --force: see protectedTargetRefusal.
  do
    local why = protectedTargetRefusal(m, opts._priorFiles)
    if why then return false, "refusing to install '" .. tostring(m.name) .. "': " .. why .. "  [E-612 ERR_PKG_PROTECTED_TARGET]" end
  end

  -- #SEC/#SAFETY — conflicts. Checked BEFORE any file is written, because
  -- the failure this prevents is a half-overwritten pair of packages.
  local conflicts = pkg.findConflicts(m, opts.upgrading and m.name or nil)
  if #conflicts > 0 and not opts.force then
    return false, "conflicts: " .. pkg.describeConflicts(conflicts) .. "  [E-613 ERR_PKG_CONFLICT]"
  end
  if #conflicts > 0 and log then
    log.warn("pkg", "Installing " .. tostring(m.name) .. " over conflicts (--force): "
      .. pkg.describeConflicts(conflicts))
  end

  -- #SEC (review, Jul 2026) — REJECT unverified packages by default (see
  -- pkg._verificationGate). A package is executable code; installing one
  -- with no declared file hashes means running untrusted code with no
  -- integrity check. First-party Extras ship build-generated hashes, so
  -- the default path is unaffected; --allow-unverified is the escape hatch.
  do
    local ok2, reason, complete = pkg._verificationGate(m, opts.allowUnverified)
    if not ok2 then return false, reason end
    if not complete and opts.allowUnverified and log then
      log.warn("pkg", "Installing UNVERIFIED package '" .. tostring(m.name)
        .. "' (no/partial hashes) — operator override")
    end
  end

  -- Publisher signature. Runs AFTER the hash gate and before a single
  -- byte is written, so a package that fails either one has changed
  -- nothing on this machine.
  local sigVerdict
  do
    local verdict, refusal = signGate(manifestPath, opts, manifestBytes)
    if refusal then return false, refusal end
    --! opts.expectKey: the caller already decided WHICH publisher this
    --! must be (an upgrade keeping its publisher; a pinned dependency),
    --! having looked at the disk once. This is the check that counts,
    --! because it is made on the bytes this install parsed and is about to
    --! copy from. It only ever narrows: every gate above still applied.
    if type(opts.expectKey) == "string" and verifiedKey(verdict) ~= opts.expectKey:lower() then
      return false, string.format("refusing to install '%s': it must be signed by %s, "
        .. "and this copy has %s", tostring(m.name), describeKey(opts.expectKey),
        verifiedKey(verdict) and describeKey(verifiedKey(verdict)) or "no valid signature")
        .. "  [E-611 ERR_PKG_WRONG_PUBLISHER]"
    end
    sigVerdict = verdict
    if log then
      if verdict.state == "trusted" then
        log.info("pkg", "'" .. tostring(m.name) .. "' signed by trusted publisher '"
          .. tostring(verdict.label) .. "' (" .. tostring(verdict.fingerprint) .. ")")
      elseif verdict.state == "unknown" then
        -- Deliberately a WARNING and not an error. The signature is
        -- real and checks out; what is missing is the operator's
        -- decision about the key, and `pkg trust add` is one command.
        log.warn("pkg", "'" .. tostring(m.name) .. "' is signed by an UNTRUSTED key "
          .. tostring(verdict.fingerprint) .. " — 'pkg trust add <name> " .. tostring(verdict.key) .. "'")
      else
        log.warn("pkg", "'" .. tostring(m.name)
          .. "' is UNSIGNED — installed on admin privilege alone")
      end
    end
  end

  -- Copy each declared file. We track copied/failed and abort on any
  -- write failure rather than partially install — a half-installed
  -- package is worse than no install because a later run might assume
  -- enabled = files-on-disk and skip a fresh deploy.
  -- #SEC CR-4 — integrity gate. When the manifest declares hashes, every
  -- file is verified against m.hashes[target] with a constant-time compare
  -- BEFORE it is written. A mismatch (tamper or transport corruption)
  -- aborts the whole install. Mirrors the kernel.modules C3 path.
  local cryptoMod, cErr = hashChecker(m)
  if cErr then return false, cErr end
  reclaimIfLow()

  -- Default state. Services with defaultState="disabled" start off;
  -- everything else defaults to enabled.
  -- #SVC — enforce "disabled by default" at the rc layer too. The package
  -- `state` byte below is pkg-internal; the rc.d loader (kernel.rc) never
  -- reads it, so without this it would auto-START the freshly installed
  -- daemon on the very next boot — exactly what defaultState=disabled is
  -- meant to prevent. Drop a sibling `<svc>.disabled` marker next to each
  -- rc.d script; rc.runAll registers but does NOT start a marked service,
  -- and `service start <svc>` clears the marker to persist the enable.
  --! Before the script, not at the end: after a power cut in between, the
  --! next boot started a daemon nobody had switched on. (test_pkg_half_done.lua)
  local startsOff = type(m.service) == "table" and m.service.defaultState == "disabled"
  local marked = {}
  for _, target in ipairs(startsOff and m.files or {}) do
    local stem = tostring(target):match("^/etc/rc%.d/(.+)%.lua$")
    local marker = stem and "/etc/rc.d/" .. stem .. ".disabled"
    if marker and not fs.exists(marker) then
      marked[#marked + 1] = marker
      pcall(fs.writeFile, marker, "1")
    end
  end

  local copied = {}
  --! The file being written counts too. It is on the disk from the moment it
  --! is opened, and one left under /etc made every later install refuse:
  --! nobody owned it. (test_pkg_half_done.lua)
  local function rollBack(partial)
    if partial then pcall(fs.remove, partial) end
    for _, p in ipairs(copied) do pcall(fs.remove, p) end
    for _, p in ipairs(marked) do pcall(fs.remove, p) end
  end
  for _, target in ipairs(m.files) do
    local data, why = readSource(m, srcDir, target, cryptoMod)
    if not data then
      rollBack()
      return false, why
    end
    -- Settings being kept: this version's default goes beside them, unless
    -- it is the one they were made from, or what they already say.
    local dest, mine = target, opts._keep and opts._keep[target]
    if mine then
      local same = (mine.was and type(m.hashes) == "table" and m.hashes[target] == mine.was)
        or data == fs.readFile(target)
      dest = not same and freeName(target .. ".new") or nil
      if dest then
        mine.new = dest
        m._configNew = m._configNew or {}
        m._configNew[target] = dest
      end
    end
    local writeOk, writeErr = true, nil
    local was = dest and fs.size and fs.exists(dest) and fs.size(dest) or nil
    if dest and dest:sub(1, 5) == "/etc/" and fs.rename then
      writeOk, writeErr = writeStaged(dest, data)
    elseif dest then
      writeOk, writeErr = fs.writeFile(dest, data)
    end
    if not writeOk then
      --! With --force it may be another package's file, and a write that was
      --! refused before it began has left that one whole.
      rollBack(not (was and fs.size(dest) == was) and dest or nil)
      return false, "write failed for " .. dest .. ": "
        .. (tostring(writeErr):gsub("^Write failed: ", ""))
    end
    if dest then copied[#copied + 1] = dest end
  end

  -- Write the metadata directory.
  local destDir = fs.join(PKG_ROOT, m.name)
  if not fs.exists(destDir) then fs.makeDirectory(destDir) end

  -- Record provenance in the installed DB: whether this package was
  -- verified against declared hashes, and where it came from. `pkg info`
  -- surfaces `_unverified` so an operator can see a package installed via
  -- the --allow-unverified escape hatch.
  m._unverified = (type(m.hashes) ~= "table") and true or nil
  do
    local files = m.files or {}
    if type(m.hashes) == "table" then
      for _, target in ipairs(files) do
        if type(m.hashes[target]) ~= "string" then m._unverified = true break end
      end
    end
  end
  m._installedFrom = tostring(srcDir)

  -- The signature verdict is recorded ON the installed manifest, the same
  -- way `origin` is, so `pkg info` can answer "where did this come from"
  -- months later. Only the verdict and the key are kept — re-verifying at
  -- read time would mean re-running the whole scalar multiplication every
  -- time somebody typed `pkg list`.
  m._sigState = sigVerdict and sigVerdict.state or "unsigned"
  m._sigKey   = sigVerdict and sigVerdict.key or nil
  m._sigLabel = sigVerdict and sigVerdict.label or nil

  local saveOk, saveErr = serialize.saveFile(fs, fs.join(destDir, "package.lua"), m)
  if not saveOk then
    -- Roll back the file copies, and the metadata dir with them.
    rollBack(destDir)
    return false, "manifest write failed: " .. tostring(saveErr)
  end

  fs.writeFile(fs.join(destDir, "state"), startsOff and "d" or "e")

  installed[m.name] = m
  pkg.flushCommandCache()     -- a loaded command may use what just arrived

  -- The repos it names become KNOWN: learned, not configured, not
  -- trusted (federated repos slice 2). Best-effort -- the package is
  -- installed either way, and a machine that cannot load the remote
  -- module has nothing to fetch with.
  local hints = pkg.repoHints(m)
  if #hints > 0 then
    local rm = remoteMod()
    if rm and rm.learn then pcall(rm.learn, hints, m.name) end
  end

  -- Critical-files set may have grown; sync the backup.
  pkg.syncCriticalBackup()

  if log then
    log.info("pkg", string.format("Installed %s v%s (%d files)",
      m.name, m.version, #copied))
  end

  -- Verify declared dependency constraints now that the package is
  -- registered. resolveInstallOrder only orders by NAME; this is the
  -- one place version constraints ("tape-storage >=1.0") are actually
  -- enforced. Unmet constraints don't fail the install (the files are
  -- already down and may still work) but the operator gets told.
  local reqOk, missing = pkg.checkRequires(m.name)
  if not reqOk and log then
    log.warn("pkg", string.format("%s installed with unmet requires: %s",
      m.name, table.concat(missing, ", ")))
  end
  if not reqOk then
    return true, #copied .. " files (unmet requires: "
      .. table.concat(missing, ", ") .. ")"
  end
  return true, #copied .. " files"
end

-- ============================================================
-- Planning an install  (federated repos slice 1)
-- ============================================================
--! An install used to be worked out one question at a time -- which
--! packages, in what order -- and everything else was found out while
--! files were being written, or after (checkRequires only WARNS, once the
--! package is down). pkg.plan answers it all first and touches nothing:
--! what goes in and in what order, which copy of each, which publisher
--! each pinned package must be signed by, and every contradiction found
--! on the way. installWithDeps refuses a plan with contradictions unless
--! forced, so a refusal costs nothing. (docs/FEDERATED-REPOS.md)

--- Does THIS machine run what the package says it needs? nil when it
--- does (or when the package declares nothing), else a sentence for the
--- operator.
--! A package written for a newer Lua than the CPU runs used to fail at
--! LOAD, as a syntax error naming a line of someone else's code. The
--! manifest can say what it needs (`lua = "5.4"`, `tos = ">=1.5.0"`), and
--! the refusal then says what to do about it. (test_pkg_runtime.lua)
function pkg.runtimeRefusal(m)
  if type(m) ~= "table" then return nil end
  local name = tostring(m.name or "this package")
  if type(m.lua) == "string" then
    local want = m.lua:match("^(%d+%.%d+)$")
    local have = tostring(_VERSION or ""):match("(%d+%.%d+)")
    if want and have and pkg.compareVersion(have, want) < 0 then
      return string.format("'%s' needs the Lua %s architecture; this CPU runs Lua %s. "
        .. "Sneak-right-click the CPU (or APU) to switch its architecture, then reboot.",
        name, want, have)
    end
  end
  if type(m.tos) == "string" then
    local T = rawget(_G, "_TOS")
    local have = T and T.version
    if have and not pkg.satisfiesConstraint(have, m.tos) then
      return string.format("'%s' needs TOS %s; this is TOS %s.", name, m.tos, have)
    end
  end
  return nil
end

--- Contradictions as one line for a refusal.
function pkg.describeContradictions(list)
  local out = {}
  for _, c in ipairs(list or {}) do out[#out + 1] = tostring(c.text) end
  return table.concat(out, "; ")
end

--- What putting `going` in would run into: every requirement of every package
--- in it, in `order`, against whatever would answer it, then the reverse --
--- installed packages that the one going in would no longer satisfy.
--- `going` maps names to { m =, dir =, path = the manifest's }; `up` holds the
--- ones among them that take an installed package's place. Returns a plan (see
--- pkg.plan).
local function examine(order, going, up)
  local plan = { order = order, dirs = {}, expectKey = {}, contradictions = {},
                 ties = {}, upgrades = {}, instead = {} }
  local function contradiction(kind, name, text)
    plan.contradictions[#plan.contradictions + 1] =
      { kind = kind, name = name, text = text, id = kind .. "|" .. tostring(name) }
  end
  for _, n in ipairs(order) do
    if going[n] then
      plan.dirs[n] = going[n].dir
      if up[n] then plan.instead[n] = going[n].m end
    end
  end
  local pinned = {}   -- dependency -> { key =, by = } (the first pin met)
  for _, pname in ipairs(order) do
    local it = going[pname]
    local pm = it and it.m
    for _, req in ipairs(pm and type(pm.requires) == "table" and pm.requires or {}) do
      local dep, _, _, key = parseRequire(req)
      if dep and key then
        local first = pinned[dep]
        if not first then
          pinned[dep] = { key = key, by = pname }
        elseif first.key ~= key then
          contradiction("pins", dep, string.format(
            "%s requires '%s' signed by %s, but %s requires it signed by %s",
            first.by, dep, describeKey(first.key), pname, describeKey(key)))
        end
      end
      local have = dep and findProvider(dep)
      local found = {}
      if have and not up[have.name] then
        found = requirementContradictions(pname, req, have, installedKey(have),
          "the installed " .. tostring(have.name))
      else
        dep = have and have.name or dep
        local new = dep and going[dep]
        if new then
          local ck = claimedKey(new.path)
          found = requirementContradictions(pname, req, new.m, ck, "the copy in " .. tostring(new.dir))
          if key and ck == key and not plan.expectKey[dep] then plan.expectKey[dep] = key end
        end
      end
      for _, c in ipairs(found) do
        c.of = have and have.name
        plan.contradictions[#plan.contradictions + 1] = c
      end
    end
    if pm then
      local cur, already = up[pname] and installed[pname], {}
      if cur then
        plan.upgrades[pname] = { from = cur.version, to = pm.version, dir = it.dir, usedBy = {} }
        for _, c in ipairs(brokenDependents(cur, installedKey(cur))) do already[c.id] = true end
      end
      for _, c in ipairs(brokenDependents(pm, claimedKey(it.path), plan.instead)) do
        if not already[c.id] then plan.contradictions[#plan.contradictions + 1] = c end
      end
      if cur or not installed[pname] then
        local rt = pkg.runtimeRefusal(pm)
        if rt then contradiction("runtime", pname, rt) end
        --! Only install() asked, once what this one needs was in already, and
        --! `--dry-run` never heard of it. One the plan replaces gives way.
        --! (test_pkg_plan.lua)
        local clash = {}
        for _, c in ipairs(pkg.findConflicts(pm, cur and pname or nil)) do
          if not up[c.other] then clash[#clash + 1] = c end
        end
        if #clash > 0 then
          contradiction("conflict", pname, "conflicts: " .. pkg.describeConflicts(clash) .. "  [E-613 ERR_PKG_CONFLICT]")
        end
      end
    end
  end
  for n, u in pairs(plan.upgrades) do
    for dname, d in pairs(installed) do
      for _, req in ipairs(dname ~= n and type(d.requires) == "table" and d.requires or {}) do
        local dep = parseRequire(req)
        if dep and findProvider(dep) == installed[n] then u.usedBy[#u.usedBy + 1] = dname; break end
      end
    end
    table.sort(u.usedBy)
  end
  return plan
end

--- Work out an install of `targetName` without doing any of it. Sources
--- are searched as installWithDeps describes. No side effects.
--- @return plan | nil, err
---   plan.order           names, dependencies first (resolveInstallOrder's)
---   plan.dirs            name -> the package directory chosen for it
---   plan.expectKey       name -> the publisher key install() must verify
---   plan.contradictions  { { kind=, name=, text= }, ... } in the order met
---   plan.upgrades        installed name -> { from=, to=, dir=, usedBy= }: a
---                        shared library a newer copy takes the place of
function pkg.plan(repoDir, targetName, opts)
  opts = opts or {}
  if type(repoDir) ~= "string" or repoDir == "" then
    return nil, "invalid repo dir"
  end
  if type(targetName) ~= "string" or targetName == "" then
    return nil, "invalid target name"
  end
  repoDir = fs.normalize(repoDir)
  if not fs.exists(repoDir) or not fs.isDirectory(repoDir) then
    return nil, "repo dir not found: " .. repoDir
  end

  -- Where a package may come from. The target's own root is first, so a
  -- self-contained disk resolves exactly as it always has.
  local roots, seenRoot = {}, {}
  local function addRoot(r)
    if type(r) ~= "string" or r == "" then return end
    r = fs.normalize(r)
    if not seenRoot[r] then seenRoot[r] = true; roots[#roots + 1] = r end
  end
  addRoot(repoDir)
  if type(opts.extraRoots) == "table" then
    for _, r in ipairs(opts.extraRoots) do addRoot(r) end
  end
  -- Enumerating the other roots walks the mount table. If that fails,
  -- resolution falls back to repoDir alone, which is what it always was.
  if not opts._only then
    local okR, known = pcall(pkg.repoRoots)
    if okR and type(known) == "table" then
      for _, r in ipairs(known) do addRoot(r) end
    end
  end

  -- Cache loaded manifests so the resolver can call lookup() many
  -- times without re-reading the same package.lua. chosenDir remembers
  -- WHICH root answered, so the install reads the same copy.
  local manifestCache, chosenDir, chosenPath, pinMiss

  --! THE WINNER ORDER (federated repos slice 3). With several acceptable
  --! copies of a dependency the first root to have one used to win, so
  --! which disk was mounted first decided what installed. Now every root is
  --! read and the copies are ranked as docs/FEDERATED-REPOS.md decided:
  --!   1. one copy that satisfies EVERY requirer (the passes below re-choose
  --!      once all the constraints are known);
  --!   2. higher trust: signed by a trusted key, then by any key, then not;
  --!   3. newer version;
  --!   4. less disk.
  --! Still equal is a tie: opts.chooseCopy(name, copies) answers it, and
  --! without one the earliest root keeps it and the plan says so. The
  --! signer read here is the one the .sig CLAIMS; install verifies it, so a
  --! false claim can lose an install but never win one. The target itself
  --! comes from repoDir, the copy the operator pointed at, and so does a
  --! dependency shipped beside it there.
  --! (test_pkg_winner_order.lua)
  local wantedBy = {}         -- dependency -> { constraint = true, ... }
  local up = {}               -- installed name -> the copy that replaces it
  local ties                  -- dependency -> { chosen = dir, over = { dirs } }
  --! The passes below re-run lookup, so without this the operator would be
  --! asked the same question once per pass. Kept across passes on purpose:
  --! the same name between the same copies is the same question.
  local answered = {}         -- name \0 dir \0 dir ... -> the dir chosen, or false
  local okSign, signMod = pcall(require, "kernel.pkgsign")
  local function trustOf(c)
    if c.trust == nil then
      c.key = claimedKey(c.path)
      local trusted = c.key and okSign and type(signMod) == "table" and signMod.labelForKey
        and signMod.labelForKey(c.key) ~= nil
      c.trust = trusted and 2 or (c.key and 1 or 0)
    end
    return c.trust
  end
  -- Every file under a package directory, as (path below dir, full path).
  local function eachFile(dir, fn)
    local function walk(d, rel, depth)
      if depth > 6 then return end
      local okL, list = pcall(fs.list, d)
      if not okL or type(list) ~= "table" then return end
      for _, n in ipairs(list) do
        local bare = n:gsub("/$", "")
        local p = fs.join(d, bare)
        if n:sub(-1) == "/" then walk(p, rel .. bare .. "/", depth + 1)
        else fn(rel .. bare, p) end
      end
    end
    walk(dir, "", 0)
  end
  local function sizeOf(c)
    if c.size == nil then
      local total = 0
      eachFile(c.dir, function(_, p) total = total + (tonumber(fs.size(p)) or 0) end)
      c.size = total
    end
    return c.size
  end
  --! Identical copies are not a tie. Different manifest bytes settle it at
  --! once. The same manifest settles it only when the manifest carries
  --! hashes, because install checks every file against them; without, two
  --! hand-made copies with one package.lua and different files were found
  --! "identical" on the headless runner, and the operator was never asked.
  --! So those are compared file by file -- only ever between two copies
  --! already equal on trust, version and size, which is rare and small.
  local function sameCopy(a, b)
    if a.bytes ~= b.bytes then return false end
    if type(a.m.hashes) == "table" and next(a.m.hashes) ~= nil then return true end
    local fa, nA = {}, 0
    eachFile(a.dir, function(rel, p) fa[rel] = fs.readFile(p) or false; nA = nA + 1 end)
    local same, nB = true, 0
    eachFile(b.dir, function(rel, p)
      nB = nB + 1
      if same and fa[rel] ~= (fs.readFile(p) or false) then same = false end
    end)
    return same and nA == nB
  end
  -- >0 when a is the better copy, <0 when b is, 0 for a tie.
  local function better(a, b)
    local ta, tb = trustOf(a), trustOf(b)
    if ta ~= tb then return ta - tb end
    local v = pkg.compareVersion(a.m.version or "0.0.0", b.m.version or "0.0.0")
    if v ~= 0 then return v end
    local sa, sb = sizeOf(a), sizeOf(b)
    if sa ~= sb then return sb - sa end
    return 0
  end
  local function pick(name, cands)
    local best, tied = cands[1], {}
    for i = 2, #cands do
      local d = better(cands[i], best)
      if d > 0 then best, tied = cands[i], {}
      elseif d == 0 and not sameCopy(cands[i], best) then tied[#tied + 1] = cands[i] end
    end
    if #tied > 0 then
      local all = { best }
      for _, c in ipairs(tied) do all[#all + 1] = c end
      local chosen = nil
      if type(opts.chooseCopy) == "function" then
        local dirs = {}
        for _, c in ipairs(all) do dirs[#dirs + 1] = c.dir end
        local key = name .. "\0" .. table.concat(dirs, "\0")
        local answer = answered[key]
        if answer == nil then
          local okC, a = pcall(opts.chooseCopy, name, dirs)
          answer = (okC and type(a) == "string") and a or false
          answered[key] = answer
        end
        -- Only one of the offered copies counts as an answer; anything
        -- else keeps the earliest, as if nobody had been asked.
        for _, c in ipairs(all) do if c.dir == answer then chosen = c end end
      end
      best = chosen or best
      local over = {}
      for _, c in ipairs(all) do if c ~= best then over[#over + 1] = c.dir end end
      ties[name] = { chosen = best.dir, over = over, asked = chosen ~= nil }
    end
    return best
  end
  local function satisfiesAll(name, version, constraint)
    if constraint and not pkg.satisfiesConstraint(version, constraint) then return false end
    for c in pairs(wantedBy[name] or {}) do
      if not pkg.satisfiesConstraint(version, c) then return false end
    end
    return true
  end

  local function lookup(name, req, requirer)
    if manifestCache[name] then return manifestCache[name] end
    if up[name] then
      manifestCache[name], chosenDir[name], chosenPath[name] = up[name].m, up[name].dir, up[name].path
      return up[name].m
    end
    if installed[name] then return installed[name] end
    local _, constraint, _, want = parseRequire(req)
    -- A copy of the right publisher at the wrong version is kept as a
    -- fallback: if nothing better turns up it is chosen, and the plan
    -- reports the version contradiction rather than "unknown package".
    local fallback
    local cands = {}
    for _, root in ipairs(roots) do
      local pkgSrc = fs.join(root, name)
      if fs.exists(pkgSrc) then
        local m, _, mPath, mBytes = loadAnyManifest(pkgSrc)
        -- #SEC H-20 — the directory name is the identity that was asked
        -- for; the manifest's `name` is whatever the disk says. With more
        -- than one root in play, a disk could otherwise answer for any
        -- package by naming a directory after it. Same rule findInRepos
        -- applies; a mismatch is skipped and the next root is tried.
        if m and m.name == name then
          -- A pinned dependency must come from its publisher. A copy
          -- signed by anyone else is passed over, so an impostor on an
          -- earlier disk cannot win by being found first.
          local have = want and claimedKey(mPath) or nil
          if want and have ~= want then
            pinMiss[name] = pinMiss[name] or { dir = pkgSrc, have = have, want = want, by = requirer }
            if log then
              log.warn("pkg", "Passing over '" .. name .. "' in " .. root .. ": "
                .. tostring(requirer) .. " requires it signed by another key")
            end
          elseif not satisfiesAll(name, m.version or "0.0.0", constraint) then
            -- Satisfying whoever asked now beats satisfying nobody, when no
            -- copy satisfies everyone; the plan names the rest.
            local meetsThis = not constraint or pkg.satisfiesConstraint(m.version or "0.0.0", constraint)
            if not fallback or (meetsThis and not fallback.meetsThis) then
              fallback = { m = m, dir = pkgSrc, path = mPath, meetsThis = meetsThis }
            end
          elseif name == targetName or root == roots[1] then
            -- The target is the copy the operator pointed at, and so is a
            -- dependency shipped beside it on that disk: a self-contained
            -- disk installs what it was built and tested with, as slice 1
            -- promised. The ranking decides among the OTHER disks.
            manifestCache[name], chosenDir[name], chosenPath[name] = m, pkgSrc, mPath
            return m
          else
            cands[#cands + 1] = { m = m, dir = pkgSrc, path = mPath, bytes = mBytes }
          end
        elseif m and log then
          log.warn("pkg", "Ignoring '" .. tostring(name) .. "' in " .. root ..
            ": manifest name '" .. tostring(m.name) .. "' does not match directory")
        end
      end
    end
    if #cands > 0 then
      local best = pick(name, cands)
      manifestCache[name], chosenDir[name], chosenPath[name] = best.m, best.dir, best.path
      return best.m
    end
    if fallback then
      manifestCache[name], chosenDir[name], chosenPath[name] = fallback.m, fallback.dir, fallback.path
      return fallback.m
    end
    return nil
  end

  --! THE SHARED COPY MOVES UP (federated repos slice 3). An installed
  --! library at the wrong version used to end the plan, though a newer copy
  --! that suits everybody was on the next disk. One takes its place when it
  --! is newer, answers every name and every constraint of the installed
  --! packages that use it AND of the ones going in, comes from the same
  --! publisher, and runs here. Only then, only for a library that does not
  --! do as it is, and installWithDeps asks first. Ranked like any other
  --! copy. (test_pkg_shared_upgrade.lua)
  --- The copy that can take the place of installed `cur`, or nil and why a
  --- newer one cannot.
  local function upgradeFor(cur, going)
    if cur.name == "tos-core" then return nil end
    local curKey, needs = installedKey(cur), {}
    local function lean(pm, there)
      for _, req in ipairs(pm.name ~= cur.name and type(pm.requires) == "table" and pm.requires or {}) do
        local dep, c, _, key = parseRequire(req)
        if dep and findProvider(dep) == cur then
          -- What the installed copy does not give an installed package is
          -- not the new one's to repair.
          if there and c and not pkg.satisfiesConstraint(cur.version or "0.0.0", c) then c = nil end
          if there and key ~= curKey then key = nil end
          needs[#needs + 1] = { dep = dep, c = c, key = key, by = pm.name, there = there }
        end
      end
    end
    for _, n in ipairs(going) do if manifestCache[n] then lean(manifestCache[n]) end end
    for n, pm in pairs(installed) do if not up[n] then lean(pm, true) end end
    local why
    local function fits(m, path, dir)
      if pkg.compareVersion(m.version or "0.0.0", cur.version or "0.0.0") <= 0 then return false end
      local key = claimedKey(path)
      local copy = m.name .. " " .. m.version .. " in " .. dir
      for _, there in ipairs({ false, true }) do
        if there and curKey and key ~= curKey then
          why = why or (copy .. " is signed by another key")
          return false
        end
        for _, n in ipairs(needs) do
          if (n.there or false) == there and not ((n.dep == m.name or providesName(m, n.dep))
              and (not n.c or pkg.satisfiesConstraint(m.version, n.c))
              and (not n.key or key == n.key)) then
            if there then
              why = why or (copy .. " would do, but the installed " .. n.by .. " needs "
                .. n.dep .. (n.c and " " .. n.c or ""))
            end
            return false
          end
        end
      end
      local rt = pkg.runtimeRefusal(m)
      if rt then why = why or rt end
      return not rt and validateManifest(m)
    end
    local cands = {}
    for i, root in ipairs(roots) do
      local dir = fs.join(root, cur.name)
      if fs.exists(dir) then
        local m, _, path, bytes = loadAnyManifest(dir)
        if m and m.name == cur.name and type(m.version) == "string" and fits(m, path, dir) then
          cands[#cands + 1] = { m = m, dir = dir, path = path, bytes = bytes }
          if i == 1 then break end        -- beside the target: what it was built with
        end
      end
    end
    if #cands == 0 then return nil, why end
    return pick(cur.name, cands)
  end

  local function resolve()
    -- The first pass learns every constraint on every dependency; the next
    -- re-chooses with all of them known, so one copy that satisfies everyone
    -- beats the first that satisfied whoever asked first. Another whenever the
    -- re-chosen copies brought requirements of their own.
    --! It stopped after three and threw the third's choices away, leaving a
    --! plan that named no copy and had checked nothing. What is left when the
    --! passes run out has to be the last answer. (test_pkg_winner_order.lua)
    local order, resolveErr
    for _ = 1, 16 do
      manifestCache, chosenDir, chosenPath, pinMiss, ties = {}, {}, {}, {}, {}
      order, resolveErr = pkg.resolveInstallOrder(targetName, lookup, up)
      if not order then break end
      local changed = false
      for _, pname in ipairs(order) do
        local pm = manifestCache[pname] or installed[pname]
        if type(pm) == "table" and type(pm.requires) == "table" then
          for _, req in ipairs(pm.requires) do
            local dep, c = parseRequire(req)
            if dep and type(c) == "string" and c ~= "" then
              wantedBy[dep] = wantedBy[dep] or {}
              if not wantedBy[dep][c] then wantedBy[dep][c] = true; changed = true end
            end
          end
        end
      end
      if not changed then break end
    end
    if not order then
      local missing = tostring(resolveErr):match("^unknown package: (.+)$")
      local miss = missing and pinMiss[missing]
      if miss then
        return nil, string.format("%s requires '%s' signed by %s; no copy signed by that "
          .. "key was found (the one in %s has %s)", tostring(miss.by), missing,
          describeKey(miss.want), miss.dir, miss.have and describeKey(miss.have) or "no signature")
      end
      return nil, "resolve failed: " .. tostring(resolveErr)
    end

    -- Everything this plan would install must be a valid manifest. install()
    -- checks each one again, but only when its turn comes: a bad manifest
    -- third in line used to be found after the first two were written.
    for _, pname in ipairs(order) do
      local pm = manifestCache[pname]
      if pm then
        local okV, vErr = validateManifest(pm)
        if not okV then return nil, "invalid manifest for '" .. pname .. "': " .. tostring(vErr) end
      end
    end
    local going = {}
    for n, m in pairs(manifestCache) do going[n] = { m = m, dir = chosenDir[n], path = chosenPath[n] } end
    local plan = examine(order, going, up)
    plan.ties = ties
    return plan
  end

  local plan, err = resolve()
  local first, firstErr = plan, err
  local why = {}              -- installed name -> why no newer copy will do
  for _ = 1, 8 do
    local moved = false
    for _, c in ipairs(plan and plan.contradictions or {}) do
      local cur = c.of and installed[c.of]
      if cur then
        local cand, no = upgradeFor(cur, plan.order)
        why[c.of] = no
        if cand and not (up[c.of] and up[c.of].dir == cand.dir) then up[c.of], moved = cand, true end
      end
    end
    if not moved then break end
    plan, err = resolve()
  end
  -- Upgrades that do not get the install any further are not made.
  if first and next(up) and (not plan or #plan.contradictions >= math.max(1, #first.contradictions)) then
    local copy, n = next(up)
    if not plan then why[copy] = n.m.name .. " " .. n.m.version .. " in " .. n.dir .. ": " .. tostring(err) end
    up = {}
    plan, err = resolve()
  end
  if not plan then return nil, err or firstErr end
  for _, c in ipairs(plan.contradictions) do
    if c.of and why[c.of] and not up[c.of] then c.text = c.text .. " (" .. why[c.of] .. ")" end
  end
  return plan
end

local runPlan              -- below: does what a plan says

--- FEAT-7 — install a package and all its dependencies in resolved
--- order. `repoDir` is a directory containing one subdir per package
--- (each with its own package.lua). For a target package "foo", we
--- look at repoDir/foo/, read its manifest, resolve its dep graph,
--- and install everything in topological order — skipping packages
--- that are already installed at a satisfying version.
---
--- A dependency is looked for in `repoDir` first, then in
--- opts.extraRoots, then in every root pkg.repoRoots() knows. The whole
--- install is planned first (pkg.plan); a plan with contradictions is
--- refused before anything is written, unless opts.force. One that upgrades
--- an installed library needs opts.upgradeShared (see runPlan).
---
--- Returns (true, { installed = {names}, skipped = {names}, upgraded =
--- { { name=, from=, to= }, ... } }) on success, or (false, err) on
--- resolution / install failure.
--! Dependencies used to be looked for in `repoDir` ONLY. A package on one
--! floppy that needed a library on another could not be installed, even
--! with both disks in and `pkg.findInRepos` finding the library, and
--! installByName's own comment claimed the opposite. (federated repos
--! slice 1, finding 1; test_pkg_cross_source.lua)
--- @tier admin
function pkg.installWithDeps(repoDir, targetName, opts)
  opts = opts or {}
  local g, gErr = adminGate(opts)  -- #SEC CR-5
  if not g then return false, gErr end

  settleUndo(opts)
  local plan, planErr = pkg.plan(repoDir, targetName, opts)
  if not plan then return false, planErr end
  if #plan.contradictions > 0 then
    local why = pkg.describeContradictions(plan.contradictions)
    if not opts.force then
      return false, "refusing to install '" .. targetName .. "': " .. why
    end
    if log then log.warn("pkg", "Installing '" .. targetName .. "' past contradictions (force): " .. why) end
  end
  return runPlan(plan, repoDir, targetName, opts)
end

--- Do what `plan` says, all of it or nothing.
--! A shared library is not upgraded on the quiet: other packages use it, and
--! the operator asked for this one. opts.upgradeShared(list, target) is asked
--! and answers yes or no; `true` is a yes given beforehand. A caller with
--! neither is refused, and told how to agree.
function runPlan(plan, repoDir, targetName, opts)
  local moving = {}
  for _, n in ipairs(plan.order) do
    local u = plan.upgrades[n]
    if u then moving[#moving + 1] = { name = n, from = u.from, to = u.to, dir = u.dir, usedBy = u.usedBy } end
  end
  if #moving > 0 and opts.upgradeShared ~= true then
    local what = {}
    for _, u in ipairs(moving) do what[#what + 1] = u.name .. " " .. tostring(u.from) .. " -> " .. tostring(u.to) end
    if type(opts.upgradeShared) ~= "function" then
      return false, "installing '" .. targetName .. "' would also upgrade " .. table.concat(what, ", ")
        .. (", which nobody agreed to. `pkg %s %s` asks; `pkg %s %s --yes` agrees"):format(
          opts._verb or "install", targetName, opts._verb or "install", targetName)
    end
    if not opts.upgradeShared(moving, targetName) then
      local stays = {}
      for _, u in ipairs(moving) do stays[#stays + 1] = u.name .. " stays at " .. tostring(u.from) end
      return false, "not installed: " .. table.concat(stays, ", ")
    end
  end

  local installedList, skippedList = {}, {}
  local steps = {}            -- what was done, for undoing: a name, or keepOld's record
  --! Undo: the last one first. In the order they went in, every one but the
  --! last is still required by the next and its uninstall is refused.
  local function undo(err, at)
    local back = {}
    for i = #steps, 1, -1 do
      local s = steps[i]
      if type(s) == "table" then
        local okB, said = pcall(putBack, s, opts)
        table.insert(back, 1, okB and said or ("could not put " .. s.m.name .. " back: " .. tostring(said)))
      else
        pcall(pkg.uninstall, s, { session = opts.session })
      end
    end
    dropUndoRoot()
    return false, err .. (#back > 0 and " (" .. table.concat(back, "; ") .. ")" or ""), at
  end
  for _, name in ipairs(plan.order) do
    local isUp = plan.upgrades[name]
    if installed[name] and not isUp then
      skippedList[#skippedList + 1] = name
    else
      local pkgSrc = plan.dirs[name] or fs.join(fs.normalize(repoDir), name)
      -- FEAT-14 — only the target package consumes the supplied key;
      -- dependencies that ALSO require keys must be pre-installed
      -- separately (or the caller can pass `licenseKeys = { [name] = key, ... }`).
      local perPkgKey = opts.licenseKey
      if opts.licenseKeys and opts.licenseKeys[name] then
        perPkgKey = opts.licenseKeys[name]
      elseif name ~= targetName then
        perPkgKey = nil  -- don't reuse the target's key on deps
      end
      -- #SEC CR-5 — forward the authorized session to the nested install
      -- so the per-dep gate sees the same admin principal. expectKey: a
      -- pinned dependency is verified as its publisher's on the bytes
      -- install reads, not only on what the plan saw. allowUnsigned was
      -- not forwarded, so `pkg install <name> --allow-unsigned` could not
      -- have worked even had the shell parsed it. Nor was force, which
      -- is what install's conflict check reads: `--force overrides
      -- either` (MANUAL 7.3) held for a path install and never for one by
      -- name. (test_pkg_flags.lua)
      local how = { licenseKey = perPkgKey, session = opts.session,
        allowUnverified = opts.allowUnverified, allowUnsigned = opts.allowUnsigned,
        force = opts.force, expectKey = plan.expectKey[name] }
      local ok, err
      if isUp then
        local rec, why = keepOld(name)
        if rec then
          steps[#steps + 1] = rec
          how._candidate = { dir = pkgSrc, root = pkgSrc:match("^(.*)/[^/]+$") }
          how._undo, how._instead = rec, plan.instead
          ok, err = pkg.upgrade(name, how)
        else
          err = why
        end
        if not ok and (tostring(err):find("space", 1, true) or tostring(err):find("room", 1, true)) then
          err = tostring(err) .. ". Its old version is kept until all of this is done; `pkg upgrade "
            .. name .. "` on its own does not need that room"
        end
      else
        ok, err = pkg.install(pkgSrc, how)
      end
      if not ok then
        return undo((isUp and "upgrade of " or "install of ") .. name .. " failed: " .. tostring(err), name)
      end
      if not isUp then
        steps[#steps + 1] = name
        installedList[#installedList + 1] = name
      end
    end
  end
  for _, u in ipairs(moving) do dropTree(fs.join(UNDO_ROOT, u.name)) end
  dropUndoRoot()

  -- ties: a dependency more than one copy could have answered, equal on
  -- every rule, and which one went in (pkg.plan's plan.ties).
  return true, { installed = installedList, skipped = skippedList, ties = plan.ties or {},
                 upgraded = moving }
end

--- Uninstall a package by name.
--
-- Refuses if anything else still depends on it (transitive checks
-- left to phase 2). Refuses unconditionally for tos-core — that's
-- the only package whose removal can brick the boot path.
--
-- @return true, { running = services that would not stop, settings = edited
--         config that was moved, { path =, now = } each } | false, err
--- @tier admin
function pkg.uninstall(name, opts)
  local g, gErr = adminGate(opts)  -- #SEC CR-5
  if not g then return false, gErr end
  if name == "tos-core" then
    return false, "refusing to uninstall tos-core"
  end
  local m = installed[name]
  if not m then return false, "not installed: " .. name end

  -- Reverse-dependency check: if any OTHER installed package lists
  -- `name` as a non-optional require, we refuse.
  --
  -- `_internalUpgrade` is pkg.upgrade removing the OLD version a moment
  -- before installing the new one. Refusing there would make every
  -- depended-upon package permanently un-upgradable — the dependency is
  -- satisfied again before control returns to the operator, and upgrade
  -- has already verified the replacement (hashes, licence, conflicts)
  -- before it removed anything.
  if not opts or not opts._internalUpgrade then
    --! Both shapes of a requirement. Only the table one was looked at, and
    --! our own packages write the other ("printer"), so uninstalling printer
    --! took the driver from under write. findProvider answers for a package
    --! that only `provides` the name. (test_pkg_half_done.lua)
    for otherName, other in pairs(installed) do
      if otherName ~= name and type(other.requires) == "table" then
        for _, req in ipairs(other.requires) do
          local dep, _, optional = parseRequire(req)
          local by = dep and not optional and findProvider(dep)
          if by and by.name == name then return false, "required by " .. otherName end
        end
      end
    end
  end

  --! A service goes on running after its files are gone, and `service list`
  --! went on showing it. An upgrade leaves it running, because the operator
  --! restarts it when it suits. (test_pkg_half_done.lua)
  local stillRunning = {}
  local stems = pkg.serviceStems(name)
  local rc = package.loaded["kernel.rc"]
  local known = {}                -- the services rc has, by their full names
  if rc and rc.list and not (opts and opts._internalUpgrade) then
    for _, s in ipairs(rc.list()) do known[s.name] = s end
    for _, stem in ipairs(stems) do
      if known[stem] and known[stem].running and not rc.stop(stem) then
        stillRunning[#stillRunning + 1] = stem
      end
    end
  end

  -- A compact package's files are one archive.
  do
    local P = package.loaded["kernel.pkgfs"]
    if P and P.has(name) then P.drop(name) end
  end

  -- Remove the files this package owns. Best-effort: failures are
  -- logged but don't abort the uninstall, because the manifest is
  -- removed at the end and a half-removed package is still better
  -- than a manifest pointing at files we can't delete.
  local keep = opts and opts._keep or {}
  local settings = {}       -- edited settings that had to move: { path=, now= }
  for _, target in ipairs(m.files or {}) do
    if keep[target] then
      -- An upgrade: they stay where they are.
    elseif isEdited(m, target) then
      settings[#settings + 1] = { path = target, now = setAside(target) }
    else
      local rmOk, rmErr = pcall(fs.remove, target)
      if not rmOk and log then
        log.warn("pkg", "Could not remove " .. target .. ": " .. tostring(rmErr))
      end
    end
  end
  for target, new in pairs(type(m._configNew) == "table" and m._configNew or {}) do
    if isSettings(target) and tostring(new):sub(1, #target + 4) == target .. ".new" then
      pcall(fs.remove, new)
    end
  end
  for _, stem in ipairs(stems) do
    -- The installer's own marker. An upgrade leaves it for the new script.
    if not (opts and opts._keepMarkers) then pcall(fs.remove, "/etc/rc.d/" .. stem .. ".disabled") end
    --! Starting a service whose file is gone is how rc is told to forget it.
    --! Only one it has by this very name: rc takes "rshd" for "20-rshd", and
    --! would start that.
    if known[stem] and #stillRunning == 0
       and not fs.exists("/etc/rc.d/" .. stem .. ".lua") then
      pcall(rc.start, stem)
    end
  end
  -- The directories they emptied, which cost what a file does. Two levels
  -- down and no further up: /usr/modules and /etc/rc.d are the system's.
  for _, target in ipairs(m.files or {}) do
    local d = tostring(target):match("^(.*)/[^/]*$")
    while d and select(2, d:gsub("/", "")) > 2 do
      --! With a reason beside it an empty listing is one that failed, and the
      --! disk removes a folder with all that is in it. (test_pkg_half_done.lua)
      local list, why = {}, "not a directory"
      if fs.isDirectory(d) then list, why = fs.list(d) end
      if why or #list > 0 then break end
      pcall(fs.remove, d)
      d = d:match("^(.*)/[^/]*$")
    end
  end
  -- And forget the modules the kernel loader read from them. An upgrade is
  -- this uninstall plus an install, so it is how a restarted service gets
  -- its new library instead of the cached old one.
  pkg.forgetModules(m.files, stems)

  -- Remove the metadata directory recursively. We could end up with
  -- subdirs (state file is at the top, but future versions might
  -- store more), so walk the tree.
  local destDir = fs.join(PKG_ROOT, name)
  local function rmrf(path)
    if fs.isDirectory(path) then
      local entries = fs.list(path) or {}
      for _, n in ipairs(entries) do
        local clean = n:gsub("/$", "")
        if clean ~= "" then rmrf(fs.join(path, clean)) end
      end
    end
    pcall(fs.remove, path)
  end
  rmrf(destDir)

  installed[name] = nil
  --! Every loaded command, not only this package's: one keeps the libraries
  --! it required. Nobody called this, so a command ran its old code after an
  --! upgrade, until a reboot. (test_pkg_fresh_code.lua)
  pkg.flushCommandCache()

  -- Critical-files set may have shrunk; sync the backup.
  pkg.syncCriticalBackup()

  if log then log.info("pkg", "Uninstalled " .. name) end
  return true, { running = stillRunning, settings = settings }
end

-- ============================================================
-- FEAT-9 — repository helpers (multi-source install)
-- ============================================================
-- A "repository" is any directory containing one subdirectory per
-- package, each with a `package.lua` (or `package.oppm.lua`) at its
-- root. Three real-world cases all reduce to this shape:
--
--   1. The bundled Extras tree on disk (/usr/repo/ when an admin
--      copies TOS-Extras there).
--   2. A floppy disk auto-mounted at /mnt/<label>/ that contains
--      one or more packages. The H26 floppy gate already restricts
--      auto-mount of the boot disk; this code happily mounts data
--      floppies as repositories.
--   3. An OPPM-style remote checkout placed locally — same layout.
--
-- This unification is the answer to the user's "package manager needs
-- to handle floppies AND OPPM AND our own format" goal: as long as
-- the floppy has a package.lua at /mnt/<label>/<pkgname>/, the
-- existing install path Just Works.

local DEFAULT_REPO_ROOTS = {
  "/usr/repo",          -- conventional local repo
  "/var/repo",          -- alternative, sometimes used by sysadmins
}

-- Candidate repo roots from removable media. #FIX — a disk mounted by the
-- KERNEL at boot is a virtual mount point: fs.mount records it in the mount
-- table but does NOT create a real /mnt/<label> directory, so it never shows
-- up in fs.list("/mnt"). Discovery that scanned only /mnt therefore found
-- single-package installs (explicit path works) but MISSED every package on a
-- multi-package Optional Utilities disk. Enumerate the authoritative mount
-- table instead, and still fold in any real /mnt subdir (shell-side
-- auto-mounts DO create those). Deduped; "/" excluded.
local function mountedRepoRoots()
  -- Step 1: candidate mount points (authoritative mount table + real /mnt
  -- subdirs; boot-time mounts are virtual and don't appear in fs.list).
  local mountPts, seenM = {}, {}
  local function addMount(p)
    if p and p ~= "" and p ~= "/" and not seenM[p] then
      seenM[p] = true; mountPts[#mountPts + 1] = p
    end
  end
  if fs.mounts then
    local ok, list = pcall(fs.mounts)
    if ok and type(list) == "table" then
      for _, m in ipairs(list) do addMount(m.mountPoint) end
    end
  end
  if fs.exists("/mnt") then
    for _, label in ipairs(fs.list("/mnt") or {}) do
      local clean = label:gsub("/$", "")
      if clean ~= "" then addMount("/mnt/" .. clean) end
    end
  end
  -- Step 2: each mount root is a candidate, AND so is each of its immediate
  -- subdirectories — so a disk whose packages sit under one folder (the whole
  -- dist/optional-utilities FOLDER copied on, instead of its contents) is
  -- still found. listRepo() filters non-repo dirs (returns empty), so handing
  -- it the extra roots is harmless; no separate "is this a repo?" probe (that
  -- coupled discovery to fs internals the package mocks don't implement).
  local roots, seen = {}, {}
  local function add(p) if p and not seen[p] then seen[p] = true; roots[#roots + 1] = p end end
  for _, m in ipairs(mountPts) do
    add(m)
    for _, name in ipairs(fs.list(m) or {}) do
      local clean = name:gsub("/$", "")
      if clean ~= "" and not clean:find("[/\\]") then
        local sub = fs.join(m, clean)
        local okD, isDir = pcall(function() return fs.isDirectory(sub) end)
        if okD and isDir then add(sub) end
      end
    end
  end
  return roots
end

--- Every directory `pkg` will look in for installable packages: the
--- default repo roots plus every mounted disk and its immediate
--- subdirectories.
--- Exported because the PICKER needs the identical enumeration and had
--- written its own — which is how it came to miss boot-time mounts (see
--- the note in mountedRepoRoots) and therefore never found the set
--- manifest that tells it about the OTHER floppy. Two implementations of
--- "where are the packages" is one too many.
function pkg.repoRoots()
  local roots = {}
  for _, r in ipairs(DEFAULT_REPO_ROOTS) do roots[#roots + 1] = r end
  for _, r in ipairs(mountedRepoRoots()) do roots[#roots + 1] = r end
  return roots
end

--- List packages available in a repository directory. Returns an
--- array of { name, version, description, source } entries.
function pkg.listRepo(repoDir)
  if type(repoDir) ~= "string" or repoDir == "" then return {} end
  repoDir = fs.normalize(repoDir)
  if not fs.exists(repoDir) or not fs.isDirectory(repoDir) then return {} end
  local out = {}
  local entries = fs.list(repoDir) or {}
  for _, name in ipairs(entries) do
    local clean = name:gsub("/$", "")
    if clean ~= "" then
      local pkgDir = fs.join(repoDir, clean)
      if fs.isDirectory(pkgDir) then
        local m, source = loadAnyManifest(pkgDir)
        if m then
          out[#out + 1] = {
            name        = m.name,
            version     = m.version,
            description = m.description,
            -- Surface the grouping + provenance the installer shows.
            -- category is the pick-list bucket ("games", "network", …);
            -- default "misc" so an uncategorised package still lists.
            category    = (type(m.category) == "string" and m.category ~= "")
                          and m.category or "misc",
            author      = m.author,
            kind        = m.kind,
            source      = source,
            dir         = pkgDir,
            -- The installer shows both, and auto-selects `requires` so the
            -- operator sees what is coming along rather than discovering it
            -- in the install log.
            requires    = m.requires,
            recommends  = m.recommends,
          }
        end
      end
    end
  end
  table.sort(out, function(a, b) return (a.name or "") < (b.name or "") end)
  return out
end

--- Search every configured repo root + every mounted floppy for a
--- package by name. Returns the first match's directory (or nil).
function pkg.findInRepos(targetName, extraRoots)
  local roots = {}
  for _, r in ipairs(DEFAULT_REPO_ROOTS) do roots[#roots + 1] = r end
  if type(extraRoots) == "table" then
    for _, r in ipairs(extraRoots) do roots[#roots + 1] = r end
  end
  -- Mounted media: reuse the SAME enumeration as listing (mountedRepoRoots),
  -- which includes each mount AND its immediate subdirectories — so a disk
  -- whose packages sit under one folder (e.g. /mnt/<disk>/optional-utilities/)
  -- is found by `pkg install <name>` exactly as it is by `pkg list`. Before
  -- this, install scanned only /mnt/<label> (one level) and could not find a
  -- package that listing happily showed — the bundled disk's whole failure.
  for _, root in ipairs(mountedRepoRoots()) do roots[#roots + 1] = root end
  for _, root in ipairs(roots) do
    local pkgDir = fs.join(root, targetName)
    if fs.exists(pkgDir) and fs.isDirectory(pkgDir) then
      local m = loadAnyManifest(pkgDir)
      -- #SEC H-20 — dependency confusion. The directory name is the
      -- requested identity; the manifest's self-declared `name` is
      -- attacker-controlled (a floppy package can claim to be "tos-core").
      -- Require them to match, exactly as pkg.scan() does, instead of
      -- trusting the manifest's claim. A mismatch is skipped, not accepted.
      if m and m.name == targetName then return pkgDir, root end
      if m and log then
        log.warn("pkg", "Ignoring '" .. tostring(targetName) .. "' in " .. root ..
          ": manifest name '" .. tostring(m.name) .. "' does not match directory")
      end
    end
  end
  return nil
end

--- Where an install by name starts: (root, name), or (nil, err).
--- Accepts a full PATH to a package directory as well as a bare name, so
--- `pkg install /mnt/<disk>/optional-utilities/tetris` works too. A path
--- is normalized to (repoRoot=parent, name); H-20 still requires the
--- manifest's name to match the directory base name.
local function resolveTarget(targetName, extraRoots)
  if type(targetName) == "string" and targetName:find("/") then
    local cand = fs.normalize(targetName:gsub("/$", ""))
    local base = cand:match("[^/]+$")
    if base and fs.exists(cand) and fs.isDirectory(cand) then
      local m = loadAnyManifest(cand)
      if m and m.name == base then
        local root = cand:match("^(.*)/[^/]+$"); if root == "" then root = "/" end
        return root, base
      end
      return nil, "not a package directory (or name mismatch): " .. targetName
    end
    return nil, "package not found in any repo: " .. targetName
  end
  local pkgDir, root = pkg.findInRepos(targetName, extraRoots)
  if not pkgDir then
    return nil, "package not found in any repo: " .. tostring(targetName)
  end
  return root, targetName
end

--- What `pkg install <name>` would do, worked out and not done: the
--- plan pkg.plan makes from the same starting point installByName uses.
--- Touches nothing, so it needs no admin gate; the install it describes
--- still does.
--- @return plan | nil, err   (plan.target is the bare package name)
--! `pkg install --dry-run` used to answer with the names it was given and
--! nothing else, so a version or publisher contradiction -- the thing a
--! dry run is for -- was found by the real install, as a refusal. Same
--! resolver as installByName, so the dry run and the install cannot
--! disagree about where a package comes from. (test_pkg_flags.lua)
function pkg.planByName(targetName, opts)
  opts = opts or {}
  local root, name = resolveTarget(targetName, opts.extraRoots)
  if not root then return nil, name end
  local plan, err = pkg.plan(root, name, { extraRoots = opts.extraRoots })
  if not plan then return nil, err end
  plan.target = name
  return plan
end

--- Install one or more packages by name, looking them up in
--- configured repos + mounted media + extraRoots. Resolves deps
--- across all available sources. Returns (true, summary) or (false, err).
--- @tier admin
function pkg.installByName(targetName, opts)
  opts = opts or {}
  local g, gErr = adminGate(opts)  -- #SEC CR-5
  if not g then return false, gErr end
  local root, name = resolveTarget(targetName, opts.extraRoots)
  if not root then return false, name end
  targetName = name
  -- Use the directory containing pkgDir as the repo for dep resolution
  -- (so siblings of targetName are reachable via installWithDeps).
  -- FEAT-14 — forward license key + per-package keys.
  return pkg.installWithDeps(root, targetName, {
    licenseKey      = opts.licenseKey,
    licenseKeys     = opts.licenseKeys,
    session         = opts.session,  -- #SEC CR-5 — carry the authorized principal
    allowUnverified = opts.allowUnverified,  -- #SEC — hash-requirement escape hatch
    allowUnsigned   = opts.allowUnsigned,    -- `pkg trust require on`'s, for one install
    extraRoots      = opts.extraRoots,  -- deps are searched for here too
    force           = opts.force,       -- past the plan's contradictions and file conflicts
    chooseCopy      = opts.chooseCopy,  -- asks which copy wins a tie (pkg.plan)
    upgradeShared   = opts.upgradeShared,  -- asks before an installed library moves up
  })
end

-- FEAT-14 helper — compute the hash an author should publish in a
-- manifest's license.keys[] for a chosen key. Saves authors from
-- having to figure out the construction themselves.
function pkg.computeLicenseHash(packageName, userKey)
  if type(packageName) ~= "string" or type(userKey) ~= "string" then
    return nil, "package name and key must be strings"
  end
  local okC, cryptoMod = pcall(require, "kernel.crypto")
  if not okC or not cryptoMod or not cryptoMod.hash then
    return nil, "crypto unavailable"
  end
  return cryptoMod.hash(packageName .. "|" .. userKey)
end

--- List packages across every configured repo + mounted media. Useful
--- for `pkg search` UI: shows what's installable right now.
--! (remoteMod is forward-declared above validRepoHint: pkg.install
--! calls it too, and that is earlier still.)

--! `opts.includeRemote` also lists what the CONFIGURED REPOS advertise,
--! not just what is on a disk right now.
--!
--! Without it `pkg search` answered "no packages available" on a machine
--! with a working repo and an internet card, because it only ever looked
--! at local roots -- so the operator had to already know a package's name
--! to fetch it, which is the opposite of searching.
--!
--! Remote entries are marked `remote = true` and carry `repo`; they have
--! no `root`, because they are not anywhere yet. Callers that INSTALL
--! must branch on that: a remote entry needs pkg.installRemote (fetch,
--! verify, then the ordinary local install), not installByName.
--!
--! A local copy always wins the dedup. If a package is already on a disk
--! there is no reason to make the operator wait on the network for it.
--!
--! No internet card, or no repos configured, means the remote pass
--! contributes nothing and says nothing: pkgremote.index returns an
--! error, search logs it and skips. The listing is simply shorter, which
--! is the correct behaviour for a machine that cannot reach a network --
--! not an error, and not an empty screen where a list should be.
function pkg.listAllAvailable(opts)
  opts = opts or {}
  local seen = {}
  local out = {}
  local function addFrom(root)
    if not fs.exists(root) or not fs.isDirectory(root) then return end
    for _, e in ipairs(pkg.listRepo(root)) do
      if not seen[e.name] then
        seen[e.name] = true
        e.root = root
        out[#out + 1] = e
      end
    end
  end
  for _, r in ipairs(DEFAULT_REPO_ROOTS) do addFrom(r) end
  for _, root in ipairs(mountedRepoRoots()) do addFrom(root) end

  if opts.includeRemote then
    local at, m = {}, remoteMod()
    for _, e in ipairs(pkg.listRemoteAvailable(opts)) do
      if not seen[e.name] then
        seen[e.name], at[e.name] = true, #out + 1
        out[#out + 1] = e
      elseif at[e.name] and m.answers(e.name) == e.repo then
        out[at[e.name]] = e          -- the repo pkg fetch would take it from
      end
    end
  end
  return out
end

--- What the configured remote repos advertise. Empty when there is no
--- internet card, no repos, or nothing reachable -- never an error.
function pkg.listRemoteAvailable(opts)
  local m = remoteMod()
  if not m or type(m.search) ~= "function" then return {} end
  local okS, list = pcall(m.search, opts or {})
  if not okS or type(list) ~= "table" then return {} end
  local out = {}
  for _, e in ipairs(list) do
    if type(e) == "table" and type(e.name) == "string" then
      out[#out + 1] = {
        name        = e.name,
        version     = e.version,
        description = e.description,
        category    = e.category or "remote",
        kind        = e.kind,
        author      = e.author,
        requires    = e.requires,
        recommends  = e.recommends,
        repo        = e.repo,
        remote      = true,
      }
    end
  end
  return out
end

--- One-shot helper: scan every mount under /mnt/ for packages, and
--- prompt the caller via a `confirm(pkgName, dir)` callback before
--- installing each. Used by the floppy-detection panel command.
--- @tier admin
function pkg.installFromFloppy(opts)
  opts = opts or {}
  local g, gErr = adminGate(opts)  -- #SEC CR-5
  if not g then return false, gErr end
  -- #SEC H-20 — never default-accept. Inserting a disk must not silently
  -- install (unverified) code. Without an explicit confirm callback every
  -- candidate is declined.
  local confirm = (type(opts.confirm) == "function") and opts.confirm
    or function() return false end
  local installed_pkgs = {}
  local skipped_pkgs = {}

  --! ENUMERATE FIRST, then ask. The loop used to prompt as it walked, so
  --! the callback could not know how many questions were coming -- and a
  --! UI cannot show progress it has not been told about. An operator
  --! being asked a fifth yes/no with no idea whether it is the last one
  --! gives up and starts pressing whatever ends it soonest, which is the
  --! opposite of what a confirmation is for.
  --!
  --! Two passes over listRepo would be wasteful, so the candidates are
  --! collected once and reused.
  -- #FIX — enumerate mounted filesystems (incl. boot-time virtual mount
  -- points that fs.list("/mnt") can't see), not just real /mnt subdirs.
  local candidates = {}
  for _, mountPath in ipairs(mountedRepoRoots()) do
    for _, entry in ipairs(pkg.listRepo(mountPath)) do
      candidates[#candidates + 1] =
        { name = entry.name, dir = entry.dir, mount = mountPath }
    end
  end

  --! The callback signature GREW rather than changed: (name, dir) still
  --! mean what they did, and index/total are extra trailing arguments an
  --! older callback simply ignores.
  local total = #candidates
  for i, c in ipairs(candidates) do
    if confirm(c.name, c.dir, i, total) then
      -- The operator's overrides are theirs to pass on: the shell handed
      -- them over and they were dropped here. (test_pkg_flags.lua)
      local ok, err = pkg.installByName(c.name,
        { extraRoots = { c.mount }, session = opts.session,
          allowUnverified = opts.allowUnverified, allowUnsigned = opts.allowUnsigned,
          force = opts.force })
      if ok then installed_pkgs[#installed_pkgs + 1] = c.name
      else skipped_pkgs[#skipped_pkgs + 1] = c.name .. " (" .. tostring(err) .. ")" end
    else
      skipped_pkgs[#skipped_pkgs + 1] = c.name .. " (declined)"
    end
  end
  return true, { installed = installed_pkgs, skipped = skipped_pkgs }
end

-- ============================================================
-- In-TOS Optional Utilities disk builder (parity with `deploy`)
-- ============================================================
-- `deploy` builds a whole-OS install image from the running system; this
-- builds the ADD-ON counterpart from the running system's INSTALLED
-- packages, so an operator can replicate their add-on set onto another TOS
-- machine without a dev box (and without the TOS-Extras source tree). The
-- emitted layout is exactly what pkg.install/listAllAvailable expect:
--   <target>/optutil-set.lua        the set manifest
--   <target>/<name>/package.lua     each package's manifest
--   <target>/<name>/<install path>  each file, mirrored at its abs path
-- No installer: `pkg install` runs the base image's picker on any TOS.

-- The pick-and-choose installer used to be embedded here as a ~40 KB
-- PICKER_SRC string, byte-identical to a copy on every Optional Utilities
-- floppy. It now lives once, at tos/shell/pkgpicker.lua -- see
-- pkg.runInstaller below.

--- Run the Optional Utilities TUI picker (tos/shell/pkgpicker.lua), so
--- `pkg install` (no argument) offers the full-screen category menu instead
--- of a sequence of y/N prompts.
---
--- The picker is part of the base image, never read from the disk: it is
--- always present and, unlike arbitrary code on untrusted media, safe to
--- run at the shell's full privilege. A corrupt or malicious disk cannot
--- hijack this path; a third-party disk that ships its OWN installer is a
--- future question (running untrusted install code at full priv is exactly
--- what we don't want to do implicitly).
---
--- The picker requires a reachable GPU for its TUI; on a GPU-less machine
--- it degrades to its own line mode, which needs io.read (absent in the
--- panels shell). The caller (`pkg install`) treats ANY failure — load
--- error, no usable front-end — as a signal to fall back to the
--- prompt-based installFromFloppy path. Returns (true) if the picker ran,
--- with { failed = { { name =, why = }, ... } } if it installed anything, or
--- (false, reason).
function pkg.runInstaller(opts)
  -- #MEM — the OpenOS compat layer now loads on first use rather than at
  -- boot, and the picker reads the `io` GLOBAL (compat.init is what sets
  -- it) to choose between its io.write path and bare print. Touch `io`
  -- through require so compat is up before the chunk's own top-level
  -- `local hasIO = io and ...` runs; without this the picker would always
  -- take the print fallback. Guarded: on a compat-disabled (Safe Mode)
  -- boot this is a no-op and the picker degrades exactly as documented.
  pcall(require, "io")
  -- One copy, required like any other module. This used to load a ~40 KB
  -- PICKER_SRC string embedded right here, kept byte-identical to a copy on
  -- every Optional Utilities floppy — two duplicates of a program whose
  -- first act is require("kernel.pkg"), i.e. which can only ever run on a
  -- machine that already has it. The floppies got their 40 KB back and the
  -- sync test that policed the duplication is gone with it.
  local okM, picker = pcall(require, "shell.pkgpicker")
  if not okM or type(picker) ~= "table" or not picker.run then
    return false, "picker unavailable: " .. tostring(picker)
  end
  -- It draws through a raw GPU proxy and restores nothing — the caller
  -- repaints the shell afterwards.
  local ok, res, why = pcall(picker.run, opts)
  if not ok then return false, "installer error: " .. tostring(res) end
  -- A picker that declined because it had nothing to show must not read as
  -- success. The shell returns early when the picker "ran", so reporting
  -- success here is what turned an empty disk into no output at all.
  if res == false then return false, why or "no installable packages found" end
  return true, type(res) == "table" and res or nil
end

-- tos-core is the OS itself (shipped by `deploy`), never an add-on; always
-- skip it so a make-disk never tries to bundle the kernel as a package.
local SELF_PKG = { ["tos-core"] = true }

--- Build an Optional Utilities (add-on) disk from the installed packages.
--- opts.only = { "tetris", ... } restricts to named packages (default: all).
--- @return ok, summary | false, err
--- @tier admin
function pkg.exportDisk(targetDir, opts)
  opts = opts or {}
  local g, gErr = adminGate(opts)  -- #SEC CR-5 — admin-gated like install
  if not g then return false, gErr end
  if type(targetDir) ~= "string" or targetDir == "" then
    return false, "invalid target directory"
  end
  targetDir = fs.normalize(targetDir)
  if not targetDir then return false, "invalid target path" end  -- #SEC M-1
  -- #SEC — refuse to scribble a package repo into a system root (mirrors the
  -- deploy command's FORBIDDEN guard). Export targets removable media only.
  local FORBIDDEN = { "/", "/tos", "/etc", "/var", "/usr", "/home",
                      "/root", "/public", "/init.lua", "/bios.lua" }
  for _, p in ipairs(FORBIDDEN) do
    if targetDir == p or targetDir:sub(1, #p + 1) == p .. "/" then
      return false, "refusing to export into a system path: " .. targetDir
    end
  end
  if not fs.exists(targetDir) or not fs.isDirectory(targetDir) then
    return false, "target does not exist or is not a directory: " .. targetDir
  end

  local only = nil
  if type(opts.only) == "table" and #opts.only > 0 then
    only = {}
    for _, n in ipairs(opts.only) do only[n] = true end
  end

  local exported, fileCount, problems, tried = {}, 0, {}, 0
  local okC, crypto = pcall(require, "kernel.crypto")
  local hashOf = okC and type(crypto) == "table" and crypto.hash or nil
  --! The manifest that goes on the disk. The installed one says where each
  --! file came FROM (`fileMap`, a programs.cfg repo's own layout), and on this
  --! disk the files sit at their install paths, so a disk with it could not be
  --! installed from: "missing source file". What the installer noted about
  --! this machine (the `_` fields) stays here too. (test_pkg_half_done.lua)
  --! Settings go as the operator has them, with a hash to match: with the
  --! shipped one's the disk refused to install.
  local function forDisk(name, m)
    local out, asIs = {}, true
    for k, v in pairs(m) do
      if k == "fileMap" or (type(k) == "string" and k:sub(1, 1) == "_") then asIs = false
      else out[k] = v end
    end
    for _, t in ipairs(hashOf and type(m.hashes) == "table" and m.files or {}) do
      if m.hashes[t] and isEdited(m, t) then
        local hashes = {}
        for k, v in pairs(out.hashes) do hashes[k] = v end
        hashes[t] = hashOf(fs.readFile(t) or "")
        out.hashes, asIs = hashes, false
        problems[#problems + 1] = name .. ": " .. t .. " goes as you have it, not as it was shipped"
      end
    end
    return asIs and m or out
  end
  -- Deterministic order so the build output is stable across runs.
  local names = {}
  for name in pairs(installed) do names[#names + 1] = name end
  table.sort(names)

  for _, name in ipairs(names) do
    local m = installed[name]
    if not SELF_PKG[name] and (not only or only[name]) then
      tried = tried + 1
      local pkgDir = fs.join(targetDir, name)
      local onDisk = forDisk(name, m)
      local okM, mErr = serialize.saveFile(fs, fs.join(pkgDir, "package.lua"), onDisk)
      if not okM then
        problems[#problems + 1] = name .. ": manifest write failed (" .. tostring(mErr) .. ")"
      else
        local clean = true
        for _, target in ipairs(m.files or {}) do
          local data, readErr = fs.readFile(target)  -- read the live installed file
          if not data then
            -- As in install: a file that is there but cannot be read is not
            -- "missing" (test_pkg_read_reason.lua).
            problems[#problems + 1] = name .. (fs.exists(target)
              and (": cannot read installed file " .. target .. ": " .. tostring(readErr or "read failed"))
              or (": missing installed file " .. target))
            clean = false
          else
            -- Mirror at <pkgDir><target>: fs.join normalises the doubled
            -- slash so the file lands at its absolute path under the pkg
            -- dir — exactly where pkg.install(srcDir) reads it from.
            local wOk, wErr = fs.writeFile(fs.join(pkgDir, target), data)
            local want = hashOf and type(onDisk.hashes) == "table" and onDisk.hashes[target]
            if wOk and want and hashOf(data) ~= want then
              problems[#problems + 1] = name .. ": " .. target .. " has been changed since it was "
                .. "installed, so the copy on this disk will be refused (upgrade it with --force "
                .. "to get the shipped one back)"
              clean = false
            elseif not wOk then
              problems[#problems + 1] = name .. ": write " .. target .. " (" .. tostring(wErr) .. ")"
              clean = false
            else
              fileCount = fileCount + 1
            end
          end
        end
        if clean then exported[#exported + 1] = name end
      end
    end
  end

  -- Surface names the operator asked for that aren't actually installed.
  if only then
    for n in pairs(only) do
      if not installed[n] then
        problems[#problems + 1] = n .. ": not installed (skipped)"
      elseif SELF_PKG[n] then
        problems[#problems + 1] = n .. ": is the OS core, not an add-on (skipped)"
      end
    end
  end

  --! Nothing went on it, so its list stays as it was: a misspelt name put an
  --! empty one over a full disk's and said "Built add-on disk".
  --! (test_package_print.lua)
  if tried == 0 then
    return false, #problems > 0 and table.concat(problems, "; ")
      or "no add-ons are installed on this machine"
  end

  -- The disk carries a SET MANIFEST (what's on it, and where) and a short
  -- README — not a copy of the picker. The picker is in the base image of
  -- every machine that could run it, so shipping one was 40 KB of floppy
  -- spent proving a machine has software it must already have.
  --
  -- The manifest is what makes this an "Optional Utilities disk" rather than
  -- a loose pile of packages: the media detector keys on it, and the picker
  -- reads it to list packages that live on a disk which isn't inserted.
  do
    local lines = {
      "-- Optional Utilities set manifest — generated by `pkg make-disk`.",
      "return {",
      "  set = \"optional-utilities\",",
      "  disks = 1,",
      "  packages = {",
    }
    for _, n in ipairs(exported) do
      local m = installed[n] or {}
      local reqs, recs = {}, {}
      for _, r in ipairs(m.requires or {}) do
        local rn = (type(r) == "table") and r.name or tostring(r):match("^(%S+)")
        if rn then reqs[#reqs + 1] = string.format("%q", rn) end
      end
      for _, r in ipairs(m.recommends or {}) do
        recs[#recs + 1] = string.format("%q", tostring(r))
      end
      lines[#lines + 1] = string.format(
        "    [%q] = { disk = 1, version = %q, category = %q, kind = %q,",
        n, tostring(m.version or "?"), tostring(m.category or "misc"),
        tostring(m.kind or "?"))
      lines[#lines + 1] = string.format("      description = %q,",
        tostring(m.description or ""))
      lines[#lines + 1] = string.format(
        "      requires = { %s }, recommends = { %s } },",
        table.concat(reqs, ", "), table.concat(recs, ", "))
    end
    lines[#lines + 1] = "  },"
    lines[#lines + 1] = "}"
    lines[#lines + 1] = ""
    local sOk, sErr = fs.writeFile(fs.join(targetDir, "optutil-set.lua"),
      table.concat(lines, "\n"))
    if not sOk then
      problems[#problems + 1] = "optutil-set.lua: " .. tostring(sErr)
    end
  end
  do
    local readme = table.concat({
      "TOS Optional Utilities",
      "",
      "Insert this disk on a TOS machine and run, as admin:",
      "",
      "    pkg install",
      "",
      "That opens the picker: tick what you want, press Enter.",
      "",
      "Non-interactive (scripts):",
      "    pkg install <name> [<name>...]",
      "    pkg install --all --yes",
      "",
    }, "\n")
    local rOk, rErr = fs.writeFile(fs.join(targetDir, "README.txt"), readme)
    if not rOk then problems[#problems + 1] = "README.txt: " .. tostring(rErr) end
  end

  if log then
    log.info("pkg", string.format("Exported %d package(s), %d file(s) to %s",
      #exported, fileCount, targetDir))
  end
  return true, { packages = exported, files = fileCount,
                 problems = problems, target = targetDir }
end

pkg.DEFAULT_REPO_ROOTS = DEFAULT_REPO_ROOTS
pkg._loadAnyManifest     = loadAnyManifest

-- ============================================================
-- Remote repositories (internet card)
-- ============================================================
-- Thin front on kernel.pkgremote, which is required LAZILY: a machine that
-- never fetches anything never parses it.
--
-- The division of labour is the point. pkgremote DOWNLOADS a repo into a
-- staging directory shaped exactly like a repo on a floppy; this then runs
-- the ORDINARY install against it. Manifest validation, write-root
-- confinement, hash verification, conflict and file-ownership checks,
-- dependency resolution and the unverified-package gate are the same code
-- for a remote package as for a local one, because it IS the same code.

function remoteMod()
  local ok, m = pcall(require, "kernel.pkgremote")
  if not ok or type(m) ~= "table" then return nil, "remote package support unavailable" end
  -- validRepoHint goes with it: the store of learned repos reads back
  -- through the rule a manifest was held to, not a second copy of it.
  if m.init then
    pcall(m.init, { log = log, validRepoHint = validRepoHint, compareVersion = pkg.compareVersion,
      noted = C.repoNotes })
  end
  return m
end

--- Repos this machine has LEARNED of from what it installed: never
--- configured, never trusted. { {url=, from={pkg,...}}, ... }
function pkg.knownRepos()
  local m = remoteMod()
  if not m or not m.known then return {} end
  return m.known()
end

--- Forget learned repos: a number from `pkg repo list`, a URL, or "all".
--- @tier admin
function pkg.forgetRepo(which, opts)
  local g, gErr = adminGate(opts)
  if not g then return false, gErr end
  local m, mErr = remoteMod()
  if not m then return false, mErr end
  return m.forget(which)
end

--- Configured remote repos.
-- ============================================================
-- Publisher trust store (admin API)
-- ============================================================
--! The gate lives HERE and the storage lives in kernel.pkgsign, so there
--! is exactly one implementation of "may this caller change what this
--! machine trusts". Adding a publisher key is a standing decision about
--! where code comes from — the same class of decision as `pkg repo add`,
--! and gated the same way.

local function withSign()
  local okS, ps = pcall(require, "kernel.pkgsign")
  if not okS or not ps then return nil, "signature support unavailable" end
  ps.init({ fs = fs, serialize = serialize, log = log })
  return ps
end

--- Trusted publisher keys: { {label=, key=, fingerprint=}, ... }
function pkg.trustList()
  local ps = withSign(); if not ps then return {} end
  return ps.listKeys()
end

--- @tier admin
function pkg.trustAdd(label, pubHex, opts)
  local g, gErr = adminGate(opts); if not g then return false, gErr end
  local ps, e = withSign(); if not ps then return false, e end
  return ps.addKey(label, pubHex)
end

--- @tier admin
function pkg.trustRemove(label, opts)
  local g, gErr = adminGate(opts); if not g then return false, gErr end
  local ps, e = withSign(); if not ps then return false, e end
  return ps.removeKey(label)
end

--- @tier admin
function pkg.trustRequire(on, opts)
  local g, gErr = adminGate(opts); if not g then return false, gErr end
  local ps, e = withSign(); if not ps then return false, e end
  return ps.setRequireSignature(on)
end

function pkg.trustRequired()
  local ps = withSign(); if not ps then return false end
  return ps.requiresSignature()
end

--- What may be taken from a repo nobody configured: "tofu", "trusted" or
--- "off" (kernel.pkgsign, DISCOVERED). "off" when signatures are unavailable.
function pkg.discoveredPolicy()
  local ps = withSign(); if not ps or not ps.discoveredPolicy then return "off" end
  return ps.discoveredPolicy()
end

--- @tier admin
function pkg.trustDiscovered(v, opts)
  local g, gErr = adminGate(opts); if not g then return false, gErr end
  local ps, e = withSign(); if not ps then return false, e end
  return ps.setDiscoveredPolicy(v)
end

--- Verify (without installing) whatever is in `srcDir`. This is the
--- `pkg verify-sig <dir>` path: an operator should be able to ask who
--- signed a floppy BEFORE deciding to install from it.
function pkg.checkSignature(srcDir)
  if type(srcDir) ~= "string" or srcDir == "" then return nil, "invalid directory" end
  local ps, e = withSign(); if not ps then return nil, e end
  local m, source, manifestPath, bytes = loadAnyManifest(fs.normalize(srcDir))
  if not m then return nil, "no manifest in " .. srcDir .. ": " .. tostring(source) end
  return ps.verifyManifest(manifestPath, bytes), m
end

--- Sign the manifest in `srcDir` with a passphrase-derived key.
-- Admin-gated because it writes into a package directory, and because
-- being able to sign as a publisher on this machine is a privilege in
-- its own right.
--! `opts.signer` is REQUIRED: it is the KDF salt, not decoration. Signing
--! without it would derive a different key than signing with it, so the
--! same passphrase would produce two identities depending on whether a
--! flag was typed.
--- @tier admin
function pkg.signPackage(srcDir, passphrase, opts)
  opts = opts or {}
  local g, gErr = adminGate(opts); if not g then return nil, gErr end
  local ps, e = withSign(); if not ps then return nil, e end
  if type(srcDir) ~= "string" or srcDir == "" then return nil, "invalid directory" end
  local m, source, manifestPath = loadAnyManifest(fs.normalize(srcDir))
  if not m then return nil, "no manifest in " .. srcDir .. ": " .. tostring(source) end
  local seed, sErr = ps.seedFromPassphrase(passphrase, opts.signer)
  if not seed then return nil, sErr end
  --! Record the NORMALIZED label, so what the signature says its
  --! publisher is matches the string that actually salted the key.
  return ps.signManifest(manifestPath, seed, { signer = ps.normalizeLabel(opts.signer) })
end

--- The public key a passphrase would sign as — so a publisher can print
--- their own key to hand out without signing anything.
function pkg.signingKey(passphrase, label)
  local ps, e = withSign(); if not ps then return nil, e end
  local seed, sErr = ps.seedFromPassphrase(passphrase, label)
  if not seed then return nil, sErr end
  local okE, ed = pcall(require, "kernel.ed25519")
  if not okE or not ed then return nil, "ed25519 support unavailable" end
  local pub = ed.publickey(seed)
  if not pub then return nil, "cannot derive the key" end
  return ps.binToHex(pub)
end

function pkg.repos()
  local m = remoteMod()
  if not m then return {} end
  return m.repos()
end

--- Add/remove a repo. #SEC CR-5 — same admin gate as install: a repo entry
--- is a standing decision about where this machine will accept code from,
--- which is at least as consequential as one install.
--- @tier admin
function pkg.addRepo(name, url, description, opts)
  local g, gErr = adminGate(opts)
  if not g then return false, gErr end
  local m, mErr = remoteMod()
  if not m then return false, mErr end
  return m.addRepo(name, url, description)
end

--- @tier admin
function pkg.removeRepo(name, opts)
  local g, gErr = adminGate(opts)
  if not g then return false, gErr end
  local m, mErr = remoteMod()
  if not m then return false, mErr end
  return m.removeRepo(name)
end

--- Everything available across the configured repos.
function pkg.searchRemote(opts)
  local m = remoteMod()
  if not m then return {} end
  return m.search(opts)
end

--- Fetch `name` from a configured repo and install it.
--
-- Returns ok, err. The staging tree is removed either way — a failed
-- install must not leave a stranger's source files sitting on the disk,
-- and a successful one has no further use for them.
--! `pkg fetch` installs what a package REQUIRES, too (the first part of
--! slice 2 in docs/FEDERATED-REPOS.md; it used to install the package with
--! its requirements unmet). Dependencies come only from the CONFIGURED
--! repos -- the admin's allowlist, the design's floor for anything
--! unsigned -- and each goes through the same door a hand-typed fetch
--! does: same hashes, same signature policy, same service gate, and the
--! --allow-* flags the operator gave for this fetch. The whole set is
--! staged and every requirement resolved BEFORE anything is installed, so
--! a dependency no repo has refuses the fetch instead of leaving half of
--! it on disk. Installed and satisfying: left alone. Installed but too
--! old: a newer one is staged to take its place, from a configured repo
--! only, because an upgrade has no floor. The set is then checked as a plan
--! for disks is (examine) and done as one is (runPlan): asked before an
--! installed library moves, and undone as a whole. Optional requirements
--! are not fetched. Bounded in depth and count; a cycle is not followed
--! twice. (test_pkgremote_deps.lua, test_pkg_fetch_upgrade.lua)
local MAX_FETCH_DEPTH, MAX_FETCH_PACKAGES = 8, 16

-- A dependency refusal carries ONE code, its own: the inner message's tag
-- (E-601 for a requirement no repo has, say) is dropped so `why` explains
-- the fetch that stopped, not the lookup inside it.
local function depRefusal(msg)
  return (tostring(msg):gsub("%s*%[E%-%d%d%d ERR_[%w_]+%]", "")) .. "  [E-603 ERR_PKG_DEPENDENCY]"
end

local function requirementParts(req)
  if type(req) == "table" then return req.name, req.version, req.optional == true end
  if type(req) == "string" then
    local n, c = req:match("^(%S+)%s+(.+)$")
    if n then return n, c, false end
    return req, nil, false
  end
end

--- @tier admin
function pkg.installRemote(name, opts)
  opts = opts or {}
  local g, gErr = adminGate(opts)   -- #SEC CR-5
  if not g then return false, gErr end
  local m, mErr = remoteMod()
  if not m then return false, mErr end
  settleUndo(opts)
  if installed[name] then
    return false, name .. " " .. tostring(installed[name].version)
      .. " is already installed. `pkg upgrade " .. name .. "` takes a newer one"
  end

  -- opts plus a few fields for one call, without changing the caller's.
  local function with(extra)
    local o = {}
    for k, v in pairs(opts) do o[k] = v end
    for k, v in pairs(extra) do o[k] = v end
    return o
  end
  local policy = pkg.discoveredPolicy()

  --! #SEC THE FLOOR, for a package found only in a repo nobody configured,
  --! checked on the staged bytes before anything installs: a key trusted
  --! here installs; an unknown key only under `tofu`, when the admin names
  --! the publisher there and then (that is pkg trust add), and never for a
  --! driver or anything pkg.outsideSandbox names; unsigned or invalid never, whatever --allow-* says.
  --! pkg.install then verifies again, on the bytes IT reads.
  local TAG = "  [E-606 ERR_PKG_UNTRUSTED_SOURCE]"
  local function floor(n, man, mpath, mbytes, url, by)
    local ps = withSign()
    local where = "'" .. n .. "' is only in an unconfigured repo ("
      .. tostring(url) .. ")"
    if not ps then return false, where .. ", and signatures cannot be checked here" .. TAG end
    local v = ps.verifyManifest(mpath, mbytes)
    if v.state == "trusted" then return true end
    if v.state == "invalid" then
      return false, where .. ", and its signature does not verify (" .. tostring(v.reason) .. ")" .. TAG
    end
    if v.state ~= "unknown" then
      return false, where .. ", and it is unsigned. An unsigned package installs only from a "
        .. "repo an admin added (pkg repo add)" .. TAG
    end
    local add = "pkg trust add <name> " .. tostring(v.key)
    local outside = pkg.outsideSandbox(man)
      or (man.kind == "driver" and "a driver, which reaches raw hardware") or nil
    if outside then
      return false, where .. ". It runs outside the sandbox (" .. outside .. "), and "
        .. "its key (" .. tostring(v.fingerprint) .. ") is not trusted here: trust it first, "
        .. "with  " .. add .. TAG
    end
    if policy ~= "tofu" or type(opts.confirmKey) ~= "function" then
      return false, where .. ", and its key (" .. tostring(v.fingerprint) .. ") is not trusted "
        .. "here" .. (policy ~= "tofu" and (" (pkg trust discovered is " .. policy .. ")") or "")
        .. ". To trust it:  " .. add .. TAG
    end
    local label = opts.confirmKey({ name = n, repo = url, by = by, kind = man.kind,
      key = v.key, fingerprint = v.fingerprint, signer = v.signer })
    if type(label) ~= "string" or label == "" then
      return false, "not installed: the key of '" .. n .. "' (" .. tostring(v.fingerprint)
        .. ") was not trusted" .. TAG
    end
    local okT, tErr = pkg.trustAdd(label, v.key, opts)
    if not okT then
      return false, "could not trust the key of '" .. n .. "': " .. tostring(tErr) .. TAG
    end
    if log then
      log.info("pkg", "Trusted key " .. tostring(v.fingerprint) .. " as '" .. label
        .. "' (first use, for '" .. n .. "' from " .. tostring(url) .. ")")
    end
    return true
  end

  local staged, order, seen = {}, {}, {}
  local going, up = {}, {}       -- what examine() takes
  local function cleanupAll()
    for _, s in ipairs(staged) do m.cleanup(s.dir) end
  end
  -- hints: the repos the requirement names; pin: the key it pins; cur: the
  -- installed package this copy is to take the place of.
  local function stage(n, depth, wanted, by, hints, pin, cur)
    if seen[n] then return true end
    local who = by and ("dependency '" .. tostring(n) .. "' of '" .. by .. "': ") or ""
    if depth > MAX_FETCH_DEPTH then
      return false, depRefusal(who .. "dependencies nest deeper than " .. MAX_FETCH_DEPTH)
    end
    if #staged >= MAX_FETCH_PACKAGES then
      return false, depRefusal("the fetch would bring in more than " .. MAX_FETCH_PACKAGES .. " packages")
    end
    seen[n] = true
    local function wants(v)
      return (not wanted or pkg.satisfiesConstraint(v or "0.0.0", wanted))
        and (not cur or pkg.compareVersion(v or "0.0.0", cur.version or "0.0.0") > 0)
    end
    local how = cur and { wants = wants, key = installedKey(cur) }
      or { hints = hints, discoveredPolicy = policy, wants = wants, key = pin }
    local dir, err, meta = m.fetch(n, with(how))
    if dir and meta.passed then
      -- A newer copy than the first repo's, on the word of an index.
      local _, _, mpath, mbytes = loadAnyManifest(dir)
      local ps = withSign()
      if not ps or verifiedKey(ps.verifyManifest(mpath, mbytes)) ~= meta.signer then
        if log then
          log.warn("pkg", "repo '" .. tostring(meta.repo) .. "' says it has a newer '" .. n
            .. "' by the same publisher, and it is not; taking the one in '" .. meta.passed .. "'")
        end
        m.cleanup(dir)
        m.disbelieve(meta.repo, n)
        how.repo = meta.passed
        dir, err, meta = m.fetch(n, with(how))
      end
    end
    if not dir then
      if by then
        return false, depRefusal(who .. tostring(err) .. " (if you have it on a disk, `pkg install "
          .. tostring(n) .. "` it first)")
      end
      return false, err
    end
    local entry = { name = n, dir = dir, meta = meta, expectKey = pin }
    staged[#staged + 1] = entry
    local man, _, mpath, mbytes = loadAnyManifest(dir)
    if type(man) ~= "table" then return false, who .. "no readable manifest" end
    if man.name ~= n then     -- see pkg.upgrade
      return false, who .. "repo " .. tostring(meta and meta.repo) .. " sent '" .. tostring(man.name)
        .. "' when it was asked for '" .. n .. "'"
    end
    if meta and meta.discovered then
      local okF, fErr = floor(n, man, mpath, mbytes, meta.discovered, by)
      if not okF then return false, by and depRefusal(who .. fErr) or fErr end
    end
    if cur and installedKey(cur) and claimedKey(mpath) ~= installedKey(cur) then
      return false, depRefusal(who .. "the copy in " .. tostring(meta and meta.repo)
        .. " is signed by another key than the installed one")
    end
    going[n], up[n] = { m = man, dir = dir, path = mpath }, cur
    if wanted and not pkg.satisfiesConstraint(man.version or "0.0.0", wanted) then
      return false, depRefusal(who .. "needs " .. wanted .. ", and the repo has "
        .. tostring(man.version or "no version"))
    end
    for _, req in ipairs(type(man.requires) == "table" and man.requires or {}) do
      local rn, rc, optional = requirementParts(req)
      if rn and not optional then
        local have = findProvider(rn)
        if have then
          if rc and not pkg.satisfiesConstraint(have.version or "0.0.0", rc) and not up[have.name] then
            local ok, e = stage(have.name, depth + 1, rc, n, nil, nil, have)
            if not ok then
              return false, depRefusal(("'%s' needs %s %s, and %s is installed; no repo an admin added "
                .. "has one to take its place (%s). If a disk does, `pkg upgrade %s` first"):format(
                n, rn, rc, tostring(have.version or "?"), tostring(e), have.name))
            end
          end
        else
          local rHints = type(req) == "table" and type(req.repos) == "table" and req.repos or nil
          local rPin = type(req) == "table" and type(req.key) == "string" and req.key:lower() or nil
          local ok, e = stage(rn, depth + 1, rc, n, rHints, rPin)
          if not ok then return false, e end
        end
      end
    end
    order[#order + 1] = entry          -- after its dependencies
    return true
  end

  local okS, sErr = stage(name, 0)
  if not okS then cleanupAll(); return false, sErr end

  --! Each package -- the dependencies first -- reaches install through the
  --! SAME door as a floppy. In particular the hash gate is unchanged: an
  --! index that ships no hashes is unverified code, and installing it still
  --! requires the operator to have said --allow-unverified. Remote
  --! provenance is not a reason to relax that — it is the reason it exists.
  --! A requirement's key pin goes to install as expectKey.
  local names = {}
  for i, s in ipairs(order) do names[i] = s.name end
  local plan = examine(names, going, up)
  for _, s in ipairs(order) do plan.expectKey[s.name] = s.expectKey or plan.expectKey[s.name] end
  if #plan.contradictions > 0 and not opts.force then
    cleanupAll()
    return false, depRefusal("refusing to fetch '" .. name .. "': " .. pkg.describeContradictions(plan.contradictions))
  end
  local ok, res, at = runPlan(plan, nil, name, with({ _verb = "fetch" }))
  if not ok then
    cleanupAll()
    return false, at and at ~= name and depRefusal(res) or res
  end
  local done, meta, late = {}, nil, {}
  for _, s in ipairs(order) do
    for _, b in ipairs(m.behind(s.name)) do b.name = s.name; late[#late + 1] = b end
    if log then
      log.info("pkg", "Installed '" .. tostring(s.name) .. "' from "
        .. (s.meta and s.meta.discovered and (tostring(s.meta.discovered) .. ", a repo nobody configured")
            or ("repo '" .. tostring(s.meta and s.meta.repo) .. "'"))
        .. (s.name ~= name and (" as a dependency of '" .. name .. "'") or ""))
    end
    if s.name == name then meta = s.meta elseif not up[s.name] then done[#done + 1] = s.name end
  end
  cleanupAll()
  meta = meta or {}
  meta.dependencies, meta.upgraded, meta.behind = done, res.upgraded, late
  return true, meta
end
end
