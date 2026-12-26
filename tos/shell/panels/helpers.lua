-- SPDX-License-Identifier: GPL-3.0-or-later
-- Copyright (C) 2026 Discover! Interactive
-- ╔══════════════════════════════════════════════════════╗
-- ║  TOS Shell - Panels Helpers                          ║
-- ║  Path, file, text, and permission utility functions  ║
-- ╚══════════════════════════════════════════════════════╝

local computer = require("computer")
local M = {}

-- ── Path / file helpers ─────────────────────────────

--- The person's own folder: the one on their account, which for root is /root.
function M.homeOf(S)
  local s = M.sessionOf(S)
  return s and type(s.home) == "string" and s.home ~= "" and s.home
    or (S.who == "root" and "/root" or "/home/" .. tostring(S.who))
end

function M.resolvePath(S, p)
  if not p or p == "" then return S.cwd end
  if p == "~" or p:sub(1, 2) == "~/" then p = M.homeOf(S) .. p:sub(2) end
  if p:sub(1, 1) ~= "/" then return S.F.join(S.cwd, p) end
  -- As join leaves a relative one: Tab puts a / behind a folder, and a
  -- command that takes the last name off the path found an empty one.
  return S.F.normalize and S.F.normalize(p) or p
end

--- The prompt a profile asks for (`profile set prompt`), or `usual`. Plain
--- characters only: the shells count its columns by its length. The [sudo]
--- mark is not the profile's to leave out.
function M.promptText(S, host, usual)
  if type(S.prompt) ~= "string" or S.prompt == "" then return usual end
  local vars = { user = S.who, host = host, cwd = S.cwd }
  return (S._sudo and "[sudo] " or "")
    .. S.prompt:gsub("[^\32-\126]", ""):gsub("%$(%a+)", vars)
end

function M.loadFiles(S, b)
  b.files = {}
  if b.path ~= "/" then
    b.files[1] = { name = "..", dir = true, sz = 0 }
  end
  local ok, list, short = pcall(S.F.list, b.path)
  -- Why the disk could not list all of it, for whoever opens the folder.
  b.short = ok and short and tostring(short) or nil
  if not ok or not list then return end
  local raw = {}
  if type(list) == "table" then
    for _, n in ipairs(list) do raw[#raw + 1] = n end
  elseif type(list) == "function" then
    for n in list do raw[#raw + 1] = n end
  end
  table.sort(raw, function(a, b2)
    local ad, bd = a:sub(-1) == "/", b2:sub(-1) == "/"
    if ad ~= bd then return ad end
    return a < b2
  end)
  for _, n in ipairs(raw) do
    local isDir = n:sub(-1) == "/"
    local name  = isDir and n:sub(1, -2) or n
    local sz    = 0
    if not isDir then
      pcall(function() sz = S.F.size(S.F.join(b.path, name)) end)
    end
    b.files[#b.files + 1] = { name = name, dir = isDir, sz = sz }
  end
  if b.sel > #b.files then b.sel = math.max(1, #b.files) end
  -- Free space on THIS path's mount, cached here so the summary rail
  -- (draw.sumRail) repaints without touching the filesystem per frame.
  b.freeStr = nil
  pcall(function()
    local best, bestLen = nil, -1
    for _, m in ipairs(S.F.mounts() or {}) do
      local mp = m.mountPoint or ""
      if mp ~= "" and b.path:sub(1, #mp) == mp and #mp > bestLen then
        best, bestLen = m, #mp
      end
    end
    if best and best.total then
      b.freeStr = M.fmtSz(math.max(0, (best.total or 0) - (best.used or 0)))
    end
  end)
end

function M.refreshBrowser(S)
  M.loadFiles(S, S.browser)
end

function M.fileColor(S, f)
  local T = S.T
  if f.dir then return T.dir or T.dir_color or T.highlight end
  if f.name:match("%.lua$") then return T.file_lua or T.file_exec or T.highlight end
  if f.name:match("%.cfg$") or f.name:match("%.conf$") then return T.file_cfg or T.warning end
  if f.name:match("%.log$") then return T.file_log or T.dim end
  return T.fg
end

--- In Safe Mode, why the program FILE at `path` may not run -- or nil.
--- Safe Mode runs nothing third-party: no services, no cron, no package
--- commands. Its gate was pkg's dispatch, which a package's own program
--- walks round: on the headless machine a package's /usr/bin/plain.lua ran
--- by name, with its package's caps, after `bootsettings profile safe`.
--- PATH, `run`, `bg` and the file browser's Run all ask this. A file no
--- package owns runs as before. (test_safe_mode_programs.lua)
function M.safeModeRefusal(path)
  local T = _G._TOS
  if not (T and T.pkgDispatchDisabled) then return nil end
  local okP, pkgMod = pcall(require, "kernel.pkg")
  local owner = okP and type(pkgMod) == "table" and pkgMod.ownerOfFile
    and pkgMod.ownerOfFile(path) or nil
  if not owner then return nil end
  return M.safeModeText(path, owner)
end

--- The same words for a package's command, whose gate is pkg's dispatch.
function M.safeModeText(what, owner)
  return "Safe Mode: " .. tostring(what) .. " belongs to the package '" .. tostring(owner)
    .. "', and package code does not run in this boot. Reboot normally to use it."
    .. "  [E-404 ERR_SAFE_MODE]"
end

--- Could any package be installed? One directory listing, never
--- kernel.pkg itself. Every unknown command (a typo), every /usr/bin
--- program, the Home launcher and the mouse driver asked kernel.pkg, and
--- the answer cost the whole package manager: about 116 KB that stayed
--- resident for the session on the headless machine, and at 1 MB a typo
--- took free memory from 63 KB to 22 KB. A machine with no packages -- every
--- fresh install, and the machines at the memory floor -- has no package
--- command to find. Read through the KERNEL's fs, not the seat's: a
--- session that may not list /var must still find its packages' commands.
--- A superset of what pkg.scan accepts, so it can say "maybe" too often,
--- never "no" wrongly; anything it cannot read is a "maybe".
--- (test_no_pkg_for_typos.lua)
function M.mayHavePackages()
  if package.loaded["kernel.pkg"] ~= nil then return true end   -- already paid for
  local kfs = _G._TOS and _G._TOS.fs
  if type(kfs) ~= "table" or not kfs.exists or not kfs.list then return true end
  local okE, there = pcall(kfs.exists, "/var/pkg/installed")
  if not okE then return true end
  if not there then return false end
  local okL, list = pcall(kfs.list, "/var/pkg/installed")
  if not okL then return true end
  if type(list) == "function" then
    for n in list do if tostring(n):gsub("/$", "") ~= "" then return true end end
    return false
  end
  if type(list) ~= "table" then return true end
  for _, n in ipairs(list) do
    if tostring(n):gsub("/$", "") ~= "" then return true end
  end
  return false
end

--- Why a module could not be loaded, as one line a person can act on.
--- `err` is what pcall(require, ...) returned. Running out of memory is
--- said in those words: the loader's own text names a path and a compile,
--- which reads like a broken file when the file is fine and the machine
--- is simply too small. (test_module_load_errors.lua)
function M.loadFailure(what, err)
  local why = tostring(err or "unknown error")
  if why:find("Out of memory", 1, true) or why:find("not enough memory", 1, true) then
    return what .. " cannot load: not enough free memory on this machine."
  end
  -- One that is not there came with the loader's whole search path, seven lines.
  local missing = why:match("^Module not found: ([%w_.]+)")
  if missing then
    return what .. " is not on this machine. The minimal system leaves it out: "
      .. missing
  end
  return what .. " module unavailable: " .. why
end

--- require() a module a command needs, making room for it if memory is
--- short. The dispatcher already gives back the other command categories
--- when a CATEGORY will not load (commands.lua releaseCategories), but a
--- command that then loads a module of its own got no such retry: at
--- 1280 KB with a network card, `pkg list` after `mem` failed with "needs
--- 1280 KB; this machine has 1280 KB" -- the core category `mem` left
--- loaded (~210 KB) was all that stood in kernel.pkg's way. On an
--- out-of-memory failure the other categories go (never `keep`, the one
--- running this command) and the require is tried once more. They reload
--- on their next use. Returns what pcall(require, name) returns.
--- (test_require_roomy.lua)
function M.requireRoomy(S, name, keep)
  local ok, mod = pcall(require, name)
  if not ok and S and type(S.releaseCommands) == "function" then
    local why = tostring(mod)
    if why:find("memory", 1, true) or why:find("buffer alloc", 1, true) then
      S.releaseCommands(keep)
      ok, mod = pcall(require, name)
    end
  end
  return ok, mod
end

--- Report how a sandboxed program ended, through `o(text, colour)`. `ok`
--- and `result` are what pcall returned. An os.exit() is a clean end, not
--- an "Error: exit 0" -- kernel.sandbox knows the difference, and every
--- runner (PATH, run, bg, the file browser) asks it the same way. `env`,
--- when given, is the program's sandbox: its last unterminated line of
--- output is flushed first, so it lands before the end report. One that
--- Ctrl+C stopped is noted in S.interrupted: the line it was on stops there
--- (executor.lua).
function M.reportProgramEnd(S, o, ok, result, errPrefix, env)
  local T = S.T
  if not ok and result == "interrupted" then S.interrupted = true end
  local text, isError
  local okSB, sb = pcall(require, "kernel.sandbox")
  if okSB and type(sb) == "table" and env and sb.finish then sb.finish(env) end
  if okSB and type(sb) == "table" and sb.describeEnd then
    text, isError = sb.describeEnd(ok, result)
  elseif ok then
    text = result ~= nil and tostring(result) or nil
  else
    text, isError = tostring(result), true
  end
  if not text then return end
  if isError then o((errPrefix or "Error: ") .. text, T.error)
  elseif ok then o(text, T.fg)
  else o(text, T.dim) end
end

--- The name to give a disk from a fs.mounts() entry. Once a disk is
--- removed its component is gone, getLabel() fails and the entry reads
--- "Unnamed" -- so an ejected floppy labelled disk1 was announced as
--- `Disk removed: "Unnamed"`. The mount point was named from the label
--- when it mounted (/mnt/disk1), so it still says which disk it was.
function M.diskName(m)
  local label = type(m) == "table" and m.label or nil
  if type(label) == "string" and label ~= "" and label ~= "Unnamed" then return label end
  local mp = type(m) == "table" and m.mountPoint or nil
  local leaf = type(mp) == "string" and mp:match("([^/]+)/*$") or nil
  return leaf or "disk"
end

--- Say on the shell's output row that a disk arrived or left. `kind` is
--- "added" or "removed"; mntPath and label are what the kernel's
--- tos_disk_added / tos_disk_removed carry. Returns true when it said
--- something. An insert is classified (helpers.classifyDisk) so the line
--- names the one useful next step.
--! The disk is newer news than whatever result is up. A multi-line output
--! block (S.outLines) wins over lastOut when the shell draws, so after
--! `pkg make-disk` -- three lines of output -- ejecting and re-inserting
--! the disk said nothing at all (headless machine, 2026-10-09).
--! (test_disk_announce.lua)
function M.announceDisk(S, F, kind, mntPath, label)
  if type(mntPath) ~= "string" then return false end
  local T = S.T
  S.outLines = nil
  if kind == "added" then
    local info = M.classifyDisk(F, mntPath)
    local msg = string.format('%s: "%s" -> %s', info.desc, label or "disk", mntPath)
    if info.hint then msg = msg .. "   " .. info.hint end
    S.lastOut = { msg, T.highlight }
  else
    S.lastOut = { 'Disk removed: "' .. M.diskName({ label = label, mountPoint = mntPath }) .. '"', T.dim }
  end
  return true
end

--- A whole number typed at the command line, at least `lo` (default 1):
--- the number, or nil when `s` is not one.
--! `log 2.5` crashed on lines[2.5] and `cron add job 1.5` failed after
--! saving the job (audit 2026-11-15 C1, C2). redstone set checks its level
--! the same way; this is that check, once.
function M.wholeArg(s, lo)
  local n = tonumber(s)
  n = n and math.tointeger(n)
  if not n or n < (lo or 1) then return nil end
  return n
end

--- The Lua code a command was given, from args[from] on: the line as typed
--- (S.curRest, minus the words before `from`), so its quotes survive --
--- unless the code is ONE shell-quoted word, which is how `|`, `<` and `>`
--- get past the shell (`lua 'print(1|2)'`), and then that word.
--! The tokenizer takes " and ' as shell quotes, so code rebuilt from args
--! lost them: `rsh 1 print("hi")` reached the peer as print(hi) (audit
--! 2026-11-15 C4, C5). (test_code_args.lua)
function M.codeArg(S, args, from)
  local rest = S and S.curRest
  if rest and from > 1 then
    local starts = {}
    M.splitLine(rest, starts)        -- a word before it can be quoted too
    rest = starts[from] and rest:sub(starts[from])
  end
  if not rest or rest == "" or (#args == from and rest:match("^([\"']).*%1$")) then
    return table.concat(args, " ", from)
  end
  return rest
end

--- What to add to "Trashed" on a disk that is nearly full, or nil: the trash
--- is on it too, so nothing was freed yet. (test_rm_still_there.lua)
function M.trashFull(F)
  local total = F.spaceTotal and tonumber((F.spaceTotal("/"))) or 0
  local free = F.spaceFree and tonumber((F.spaceFree("/")))
  if free and total > 0 and free < total / 20 then
    return "The disk is nearly full, and the trash is on it. `trash empty` makes room."
  end
end

--- One word as it has to be typed: with quotes round it when it needs them.
function M.quoteWord(w)
  w = tostring(w)
  if w ~= "" and not w:find("[%s\"'\\|<>&$]") then return w end
  if w:find("'", 1, true) then return '"' .. w:gsub('[\\"$]', "\\%0") .. '"' end
  return "'" .. w .. "'"
end

--- The command line a command was given, from args[from] on, for the ones
--- that run it (sudo, watch) or keep it (a startup command, a menu item).
--! As typed (S.curRest), or put back with quotes round every word that needs
--! them when an alias took the typed line away. Joined with spaces, `sudo rm
--! "my file"` removed two other files, my and file. ONE word is taken as a
--! whole line, so `profile startup add "cd /public"` keeps a cd.
--! (test_command_line_kept.lua)
function M.lineArg(S, args, from)
  if #args <= from then return tostring(args[from] or "") end
  local rest = S and S.curRest
  if rest and from > 1 then
    local starts = {}
    M.splitLine(rest, starts)
    rest = starts[from] and rest:sub(starts[from])
  end
  if rest and rest ~= "" then return rest end
  local words = {}
  for i = from, #args do words[#words + 1] = M.quoteWord(args[i]) end
  return table.concat(words, " ")
end

--- A command line split into words the way the shell splits a typed one.
--- `starts`, if given, is filled with where each word begins.
function M.splitLine(line, starts)
  local okE, ex = pcall(require, "shell.panels.executor")
  if okE and type(ex) == "table" and ex._tokenize then return ex._tokenize(line, starts) end
  return M.tokenizeSimple(line)
end

function M.fmtSz(sz)
  if sz >= 1048576 then return string.format("%.1fM", sz / 1048576) end
  if sz >= 1024    then return string.format("%dK", math.floor(sz / 1024)) end
  return sz .. "B"
end

--- The bytes and the files in `path`, with a turn for the others at each one.
function M.treeSize(F, path)
  if not F.isDirectory(path) then return tonumber(F.size and F.size(path)) or 0, 1 end
  local P, total, n = package.loaded["kernel.process"], 0, 0
  local list = F.list(path)
  for _, name in ipairs(type(list) == "table" and list or {}) do
    if P and P.yieldCooperative then P.yieldCooperative() end
    local s, k = M.treeSize(F, (path .. "/" .. name:gsub("/$", "")):gsub("^//", "/"))
    total, n = total + s, n + k
  end
  return total, n
end

function M.selPath(S)
  if S.browser.sel < 1 or S.browser.sel > #S.browser.files then return nil, nil end
  local f = S.browser.files[S.browser.sel]
  if f.name == ".." then return nil, nil end
  return S.F.join(S.browser.path, f.name), f
end

-- ── Naming a disk ───────────────────────────────────
--! `df` shows /mnt/disk_5e55, and the commands that take a disk wanted the
--! start of its address or its label: typed as shown, `jbod create` and
--! `overlay on` said that there was no such disk. All of them ask here now.
--! (test_disk_names.lua)

--- The mount that goes by `ref`: "/mnt/disk_5e55" or "disk_5e55". Its entry
--- in the mount table, or nil.
function M.findMount(S, ref)
  local list = S.F and S.F.mounts and S.F.mounts() or {}
  local path = tostring(ref or ""):gsub("(.)/+$", "%1")
  for _, want in ipairs({ path, "/" .. path, "/mnt/" .. path }) do
    for _, m in ipairs(list) do
      if path ~= "" and m.mountPoint == want then return m end
    end
  end
  return nil
end

--- The disk a person means by `ref`: the start of its address, its label, or
--- where it is mounted. Its address; or nil, why, and the addresses that match
--- when several do.
function M.findDisk(S, ref)
  local component = require("component")
  ref = tostring(ref or "")
  local byAddr, byLabel, all = {}, {}, {}
  for addr in component.list("filesystem", true) do
    all[addr] = true
    if ref ~= "" and addr:sub(1, #ref) == ref then byAddr[#byAddr + 1] = addr
    else
      local ok, px = pcall(component.proxy, addr)
      if ok and px and px.getLabel and px.getLabel() == ref then byLabel[#byLabel + 1] = addr end
    end
  end
  table.sort(byAddr); table.sort(byLabel)
  if #byAddr == 1 then return byAddr[1] end
  if #byAddr > 1 then return nil, "ambiguous address prefix: " .. ref, byAddr end
  if #byLabel == 1 then return byLabel[1] end
  if #byLabel > 1 then return nil, "ambiguous label: " .. ref, byLabel end
  local m = M.findMount(S, ref)
  if m and tostring(m.label or ""):find("^JBOD%(%d+%)$") then
    -- It answers with the address of its first disk.
    return nil, m.mountPoint .. " is a pool of disks, not a disk"
  end
  if m and all[m.address] then return m.address end
  -- One with no label is shown as disk_ and the start of its address
  -- (kernel/diskmount.lua), and unmounted it is in no table to find that in.
  local stub = ref:match("^disk_(%w+)$") or ref:match("^/mnt/disk_(%w+)$")
  local addr = stub and M.findDisk(S, stub)
  if addr then return addr end
  return nil, "no filesystem matches: " .. ref
end

-- ── Removable-disk classification ──────────────────
-- Identify what an inserted/mounted disk IS so the shell can guide the
-- operator to the right next step (the "auto-detect & guide on insert"
-- feature). Pure F (kernel filesystem) reads, no side effects. Shared by
-- the component_added handler (one-line hint) and the `disk` command
-- (full detail) so the two never describe the same disk differently.
-- Returns { kind, desc, hint } where:
--   kind: "tos-install" | "optional-utilities" | "package-repo"
--       | "package" | "module" | "data"
--   desc: short human label
--   hint: the single most useful next action, or nil
-- Detection order is significant: a TOS install disk also carries a
-- root install.lua, so the whole-OS check must precede the picker check.
function M.classifyDisk(F, mnt)
  if not F or not mnt or mnt == "" then return { kind = "data", desc = "disk" } end
  local function exists(p)
    local ok, r = pcall(F.exists, p)
    return ok and r or false
  end
  local function has(rel) return exists(F.join(mnt, rel)) end
  local function listNames(dir)
    local names = {}
    local ok, list = pcall(F.list, dir)
    if ok and list then
      if type(list) == "table" then for _, n in ipairs(list) do names[#names + 1] = n end
      elseif type(list) == "function" then for n in list do names[#names + 1] = n end end
    end
    return names
  end
  -- Does `dir` directly contain at least one <name>/package.lua? Defence-in-
  -- depth: a list entry is one path component, but skip separators/dot-
  -- segments so the existence probe can't be steered outside the mount.
  local function hasPackageDir(dir)
    for _, n in ipairs(listNames(dir)) do
      local clean = n:gsub("/$", "")
      if clean ~= "" and clean ~= "." and clean ~= ".."
         and not clean:find("[/\\]")
         and exists(F.join(F.join(dir, clean), "package.lua")) then
        return true
      end
    end
    return false
  end

  -- Whole-OS install image (deploy output): the TOS kernel + installer.
  if has("tos/kernel/init.lua") then
    return { kind = "tos-install", desc = "TOS install disk",
      hint = "(install image — run its install.lua on the target machine)" }
  end

  -- Repo layout: one subdirectory per package, each holding a package.lua —
  -- AT the disk root...
  if hasPackageDir(mnt) then
    -- An Optional Utilities disk is now identified by its SET MANIFEST, not
    -- by carrying a copy of the installer. That is both more accurate (the
    -- manifest is what makes it a set rather than a loose pile of packages)
    -- and necessary — the picker moved into the base image, so the disks
    -- stopped shipping install.lua at all.
    if has("optutil-set.lua") then
      return { kind = "optional-utilities", desc = "Optional Utilities disk",
        hint = "pkg install" }
    end
    return { kind = "package-repo", desc = "package repo disk", hint = "pkg install" }
  end
  -- ...or ONE LEVEL DOWN. This covers a disk where the whole
  -- dist/optional-utilities FOLDER was copied on (so the packages sit under
  -- /mnt/<disk>/optional-utilities/) instead of its contents — a very easy
  -- mistake that otherwise reads as a blank "data" disk.
  for _, n in ipairs(listNames(mnt)) do
    local clean = n:gsub("/$", "")
    if clean ~= "" and clean ~= "." and clean ~= ".." and not clean:find("[/\\]") then
      local sub = F.join(mnt, clean)
      if hasPackageDir(sub) then
        if exists(F.join(sub, "optutil-set.lua")) then
          -- Nested layout, same rule as above.
          return { kind = "optional-utilities", desc = "Optional Utilities disk",
            hint = "pkg install" }
        end
        return { kind = "package-repo", desc = "package repo disk", hint = "pkg install" }
      end
    end
  end

  -- Single-package disk: a bare manifest at the root.
  if has("package.lua") then
    return { kind = "package", desc = "single-package disk",
      hint = "disk install " .. mnt }
  end
  -- Legacy module disk (pre-pkg module.cfg format).
  if has("module.cfg") then
    return { kind = "module", desc = "module disk (legacy)",
      hint = "disk install " .. mnt }
  end
  return { kind = "data", desc = "data / blank disk" }
end

-- Scan mounted removable media for the first ACTIONABLE disk (anything
-- classifyDisk recognizes as non-"data" — an install image, package repo,
-- Optional Utilities disk, single package, or legacy module). The hot-plug
-- auto-detect only fires on INSERT, so a disk already in the drive at boot
-- would otherwise never be announced; the shell calls this once at startup
-- to surface it. Returns the classification table (with .mountPoint/.label
-- added) or nil when there's nothing worth surfacing.
function M.scanMountedMedia(F)
  if not F or not F.mounts then return nil end
  local ok, mnts = pcall(F.mounts)
  if not ok or type(mnts) ~= "table" then return nil end
  for _, m in ipairs(mnts) do
    if m.mountPoint and m.mountPoint ~= "/" then
      local info = M.classifyDisk(F, m.mountPoint)
      if info and info.kind ~= "data" then
        info.mountPoint = m.mountPoint
        info.label = m.label
        return info
      end
    end
  end
  return nil
end

-- Decide the LIGHTEST surface for a command's `n` wrapped output lines, so a
-- few lines of result don't open a whole tab the operator has to close:
--   "none"   nothing to show
--   "status" one line on the status row (OUT_ROW)
--   "inline" a transient multi-line region just above the prompt
--   "tab"    a real scrollable view tab (only for genuinely long output)
function M.routeOutput(n, maxInline)
  n = tonumber(n) or 0
  if n <= 0 then return "none" end
  if n == 1 then return "status" end
  if n <= (maxInline or 8) then return "inline" end
  return "tab"
end

-- Tab-completion core. Given a `prefix` and `candidates`, return the longest
-- string all matching candidates share (≥ prefix), plus the list of matches.
-- One match → the full candidate; several → the common prefix (extends the
-- input as far as is unambiguous); none → the prefix unchanged. Pure.
function M.completeToken(prefix, candidates)
  prefix = prefix or ""
  local matches = {}
  for _, c in ipairs(candidates or {}) do
    if c:sub(1, #prefix) == prefix then matches[#matches + 1] = c end
  end
  if #matches == 0 then return prefix, matches end
  if #matches == 1 then return matches[1], matches end
  local cp = matches[1]
  for i = 2, #matches do
    local m, n = matches[i], 0
    while n < #cp and n < #m and cp:sub(n + 1, n + 1) == m:sub(n + 1, n + 1) do n = n + 1 end
    cp = cp:sub(1, n)
  end
  return cp, matches
end

-- Complete the LAST token of a shell `cmdline`. The first word completes
-- against `cmds` (command names); a later word is a path, completed against
-- `listDir(dirPart)` -> array of { name=, dir=bool } (the caller resolves the
-- directory). Returns the new cmdline + the match list (for showing on
-- ambiguity). A lone command match gets a trailing space; a lone directory
-- match gets a trailing "/". A name the shell would split is filled in with
-- quotes round it. Pure given `listDir`.
function M.completeCmdline(cmdline, cmds, listDir)
  cmdline = cmdline or ""
  -- Where the last word starts, and the quote it opens with, if any.
  local from, q = 1, nil
  for at = 1, #cmdline do
    local c = cmdline:sub(at, at)
    if q then if c == q then q = nil end
    elseif c == '"' or c == "'" then q = c
    elseif c:find("%s") then from = at + 1 end
  end
  local before, token = cmdline:sub(1, from - 1), cmdline:sub(from)
  local opened = token:match("^[\"']")
  if opened then token = token:gsub(opened, "") end
  if not before:find("%S") then            -- still on the first word: a command
    local comp, matches = M.completeToken(token, cmds or {})
    if #matches == 1 then comp = comp .. " " end
    return before .. comp, matches
  end
  local dirPart, base = token:match("^(.*/)([^/]*)$")
  dirPart, base = dirPart or "", base or token
  local entries = (listDir and listDir(dirPart)) or {}
  local names = {}
  for _, e in ipairs(entries) do names[#names + 1] = (type(e) == "table" and e.name or e) end
  local comp, matches = M.completeToken(base, names)
  local tail = ""
  if #matches == 1 then
    for _, e in ipairs(entries) do
      local nm = type(e) == "table" and e.name or e
      if nm == comp then tail = (type(e) == "table" and e.dir) and "/" or " "; break end
    end
  end
  local word = dirPart .. comp
  if #matches > 0 and not opened and M.quoteWord(word) ~= word then
    opened = word:find("'", 1, true) and '"' or "'"
  end
  -- Left open after a folder or a part of a name: there is more to type.
  if opened then word = opened .. word .. (tail == " " and opened or "") end
  return before .. word .. tail, matches
end

--- Tab at either prompt: the line completed from the commands there are (the
--- packages' too) and the files in the folder the word names, from S.cwd.
function M.completeCmdlineIn(S, line)
  local okC, commandsMod = pcall(require, "shell.panels.commands")
  local cmds = okC and commandsMod.commandNames and commandsMod.commandNames() or {}
  if M.mayHavePackages() then
    local okP, pkgMod = pcall(require, "kernel.pkg")
    local okL, list = pcall(okP and pkgMod.commands or error)
    for n in pairs(okL and type(list) == "table" and list or {}) do cmds[#cmds + 1] = n end
  end
  return M.completeCmdline(line, cmds, function(dirPart)
    local dir = M.resolvePath(S, dirPart)
    local ok, list = pcall(S.F.list, dir)
    local names, out = {}, {}
    if ok and type(list) == "table" then names = list
    elseif ok and type(list) == "function" then for n in list do names[#names + 1] = n end end
    for _, n in ipairs(names) do
      local clean, isDir = n:gsub("/$", ""), n:sub(-1) == "/"
      if not isDir then
        local okD, dd = pcall(S.F.isDirectory, S.F.join(dir, clean)); isDir = okD and dd
      end
      out[#out + 1] = { name = clean, dir = isDir }
    end
    return out
  end)
end

-- Horizontal scroll for the command line: given the string length, the 1-based
-- cursor index (1 .. len+1, where len+1 means "after the last char") and the
-- number of columns `avail` available for text, return the count of leading
-- chars to hide so the cursor cell stays visible. Pure; unit-tested. Keeps the
-- cursor at the right edge once you type past the visible width, and slides back
-- left when you move the cursor toward the start.
function M.cmdScroll(len, cursor, avail)
  if avail < 1 then avail = 1 end
  local cur0 = (cursor or (len + 1)) - 1      -- 0-based column of the cursor
  if cur0 < 0 then cur0 = 0 elseif cur0 > len then cur0 = len end
  local hs = 0
  if cur0 > avail - 1 then hs = cur0 - (avail - 1) end
  if hs < 0 then hs = 0 end
  return hs
end

-- ── Text helpers ──────────────────────────────────

--! Walked by position. It used to cut the front off the text and keep the
--! rest, a new string for every row: 5 MB of them for one 30 KB line.
--! In CELLS where the text is not ASCII. Bytes broke a Russian line at half
--! the screen, and between the two bytes of a letter. (test_expandbuf_cli.lua)
local function wrapCells(text, width)
  local lines, from, n = {}, 1, #text
  while from <= n do
    local at, space = from, nil
    for i = 1, width do
      if at > n then break end
      if i >= width - 20 and text:byte(at) == 32 then space = at end
      -- A byte that starts no character is drawn too, in a cell of its own.
      at = at + (text:byte(at) > 127 and utf8.len(text, at, at)
        and #utf8.char(utf8.codepoint(text, at)) or 1)
    end
    if at > n then lines[#lines + 1] = text:sub(from); break end
    lines[#lines + 1] = text:sub(from, (space or at) - 1)
    from = space and space + 1 or at
  end
  return lines
end

function M.wrapLine(text, width)
  if #text <= width then return { text } end
  for at = 1, #text, 400 do             -- in pieces: see linesOf
    if text:sub(at, at + 399):find("[\128-\255]") then return wrapCells(text, width) end
  end
  local lines = {}
  local from = 1
  while #text - from + 1 > width do
    local cut, foundSpace = width, false
    for i = width, math.max(1, width - 20), -1 do
      if text:byte(from + i - 1) == 32 then cut = i - 1; foundSpace = true; break end
    end
    lines[#lines + 1] = text:sub(from, from + cut - 1)
    from = from + cut + (foundSpace and 1 or 0)
  end
  if from <= #text then lines[#lines + 1] = text:sub(from) end
  return lines
end

--! OpenComputers runs a pattern on a text of 500 characters or more in Lua,
--! about 540 instructions a character, and gsub there builds its answer a
--! character at a time: `gsub("\n$", "")` on 64 KB takes over a second and on
--! 200 KB gets the machine stopped. A plain find is native at any length, so
--! long text is taken apart with these two. (test_pipe_work.lua)

--- The lines of `text`, split on "\n". What follows the last one is a line
--- too, empty or not: "a\n" is "a" and "".
function M.linesOf(text)
  local at = 1
  return function()
    if not at then return nil end
    local nl = text:find("\n", at, true)
    local line = text:sub(at, nl and nl - 1 or -1)
    at = nl and nl + 1
    return line
  end
end

--- How many words (runs of anything but white space) `text` holds.
function M.wordsIn(text)
  local n, inWord = 0, false
  for at = 1, #text, 400 do
    local piece = text:sub(at, at + 399)
    n = n + select(2, piece:gsub("%S+", ""))
    -- A word across the cut was counted on both sides of it.
    if inWord and piece:find("^%S") then n = n - 1 end
    inWord = piece:find("%S$") ~= nil
  end
  return n
end

function M.expandBuf(S, rawBuf)
  local out = {}
  -- #REV — wrap to the VIEWER's content width, not the full screen width.
  -- A view tab draws a line-number gutter on T2+ (viewW = W - gutterW) and
  -- then truncates each line to viewW. expandBuf used to wrap to the full
  -- S.W, so the rightmost gutter-width characters were clipped at draw
  -- time — the "'or' becomes 'o', 'r' off-screen" bug. Reserve a fixed 6
  -- columns on T2+ (enough for the gutter of any output up to 99,999
  -- lines) so a wrapped line always fits inside viewW without re-clipping.
  --! Not at the command line, which draws no gutter: there the reserve
  --! wrapped everything piped or reported 6 columns short, so sudo's
  --! 78-character usage broke at 74 on an 80-column screen.
  --! (test_expandbuf_cli.lua)
  local reserve = (S.tier and S.tier >= 2 and not S.isCLI) and 6 or 0
  local wrapW = math.max(8, S.W - reserve)
  --! #MEM (pentest, Sep 2026) — a line that already fits is passed through
  --! as the SAME entry, not copied into a fresh { text, colour } table (nor
  --! sent through wrapLine first, which built a one-line table for it too).
  --! The executor wraps every command's output and a view tab then wrapped
  --! it again, so `cat` of a 32 KB file held three tables per line and
  --! peaked at 305 KB. Entries are only read after this -- by the draw
  --! code, search and selection -- so sharing one is safe; only a line
  --! that is actually wrapped costs anything. (test_view_memory.lua)
  for _, e in ipairs(rawBuf) do
    local isT = type(e) == "table"
    local txt = isT and e[1] or e
    if type(txt) ~= "string" then txt = tostring(txt) end
    local col = isT and e[2] or S.T.fg
    if #txt <= wrapW then
      if isT and e[1] == txt and e[2] ~= nil then out[#out + 1] = e
      else out[#out + 1] = { txt, col } end
    else
      local lines = M.wrapLine(txt, wrapW)
      if lines[2] == nil and isT and e[1] == txt and e[2] ~= nil then out[#out + 1] = e
      else for _, l in ipairs(lines) do out[#out + 1] = { l, col } end end
    end
  end
  return out
end

--! #MEM (pentest, Sep 2026) — every "show me this file" (cat, more, the
--! browser's View, the context menu's View) read the whole file into one
--! string and then split it into a { line, colour } per line, so a file was
--! held twice before a view tab kept 100-160 bytes of it per line. A 150 KB
--! log could not be viewed on a 256 KB machine at all; asking ran it out of
--! memory. They stream now, a line at a time, and stop while VIEW_FLOOR of
--! memory is still free, leaving the rest on disk with a note saying how to
--! read it. (test_view_memory.lua)
local VIEW_FLOOR = 32 * 1024
M.VIEW_STOPPED = "-- stopped after %d lines: memory is low. Read the rest with head, tail or grep."

--! Free memory counts garbage as taken, and Lua collects only when what is in
--! use has doubled: on a 2 MB machine the floor was met by the garbage of the
--! reading itself, and a 200 KB file stopped at a third. So ask for a
--! collection before giving up, and give up when that brings back little.
--- Is less than `need` bytes free, even after a collection? Unless there are 32
--- KB more than that, or with `gain`, unless it brought back that much.
function M.lowMemory(need, gain)
  local before = computer.freeMemory and computer.freeMemory() or need
  if before >= need then return false end
  local hal = package.loaded["kernel.hal"]
  if type(hal) ~= "table" or not hal.reclaim or not hal.reclaim() then return true end
  local free = computer.freeMemory()
  if gain then return free < need or free - before < gain end
  return free < need + 32 * 1024
end

--- Free memory as the bars show it, "434K". Looked at once a second, however
--- often they are drawn.
--! Raw, it counted garbage as in use: a 1 MB machine with 434 KB free after
--! its boot said 19K. (test_freemem_gates.lua)
local shown, shownAt
function M.freeShown()
  local now = computer.uptime()
  if not shown or now < shownAt or now - shownAt >= 1 then
    local free = require("kernel.hal").freeMemory(computer.totalMemory() // 4)
    shown, shownAt = math.floor(free / 1024) .. "K", now
  end
  return shown
end

--- Stream `path`'s lines into `add(line)` until the file ends or memory
--- runs short. Returns (true, shown, stopped), or (false, err) when the
--- file cannot be read.
function M.readLinesCapped(F, path, add)
  local shown, stopped = 0, false
  local okR, err = M.eachLine(F, path, function(line)
    -- Every 64 lines. Each line shown will also cost its caller one slot
    -- (16 bytes) when the output is wrapped, so that is kept back too.
    --! The 32 KB on top were asked for here as well, and a 1 MB machine with a
    --! few commands loaded has not got them: `cat` of one line showed none.
    if shown % 64 == 0 and M.lowMemory(VIEW_FLOOR + shown * 16, 4096) then
      stopped = true
      return false
    end
    add(line)
    shown = shown + 1
  end)
  if not okR then return false, err end
  return true, shown, stopped
end

-- Pre-built printf format strings for the line-number gutter, keyed by
-- gutter width. Building "%Nd " from scratch on every visible line on
-- every redraw burns string concatenations; the gutter width changes
-- rarely (only when a file crosses a power of 10), so the cache holds
-- ~3 entries in practice.
local lineNumFmtCache = {}

function M.formatLineNum(n, gutterW)
  local fmt = lineNumFmtCache[gutterW]
  if not fmt then
    fmt = "%" .. (gutterW - 1) .. "d "
    lineNumFmtCache[gutterW] = fmt
  end
  return string.format(fmt, n)
end

-- Safe pad: avoids string.format width limit of 99
function M.padR(s, w)
  s = tostring(s)
  if #s >= w then return s:sub(1, w) end
  return s .. string.rep(" ", w - #s)
end

function M.padL(s, w)
  s = tostring(s)
  if #s >= w then return s:sub(1, w) end
  return string.rep(" ", w - #s) .. s
end

-- ── Permission helpers ────────────────────────────
-- TIER constants: GUEST=0, USER=1, ADMIN=2, ROOT=3

-- #SEC M-7 — resolve the LIVE tier from the seat's session rather than the
-- cached S.userTier snapshot taken at panel construction. Without this, an
-- admin demoted (or whose session expired) mid-session keeps elevated
-- command access until they re-login. Fail closed: if a seat token exists
-- but no live session resolves (expired/revoked), drop to GUEST(0). Only
-- fall back to the cached value for token-less contexts (e.g. kernel REPL).
function M.liveTier(S)
  if S and S.U and S.st then
    -- Resolve ONLY the seat token's session — do NOT fall back to the
    -- module-global currentSession() here. If this seat's token has
    -- expired/been revoked, the seat is no longer authenticated and must
    -- drop to GUEST, regardless of what some other seat's global session
    -- says.
    if S.U.getSession then
      local s = S.U.getSession(S.st)
      if s and type(s.tier) == "number" then return s.tier end
    end
    return 0
  end
  return (S and S.userTier) or 0
end

--! #SEC — the registry tier of the command `name`, enforced. Returns
--! (message, need, have) when this seat may not run it, nil when it may.
--! The executor makes this check at dispatch (Sep 2026 pentest); anything
--! that runs a command by NAME without going through the executor --
--! `watch`, the tape toolbox -- must make it too, or it is a way around
--! it: both used to call C[name] directly, so `watch redstone set ...`
--! ran for a GUEST. Package commands are not in the registry (tier 0) and
--! run sandboxed, as they do from the prompt. (test_watch_tier.lua)
-- Lazy, not top-level: shell.panels.commands (and admin/core/extras
-- under it) require shell.panels.helpers back, so a top-level require
-- here would be the circular load. Cached after first resolution like
-- every other lazy lookup in this tree -- tierRefusal is called by name
-- on every `watch`/tape-toolbox dispatch, not once at module load.
local commandsModCache
local function commandsMod()
  if commandsModCache == nil then
    local ok, m = pcall(require, "shell.panels.commands")
    commandsModCache = (ok and type(m) == "table") and m or false
  end
  return commandsModCache or nil
end

function M.tierRefusal(S, name)
  local cm = commandsMod()
  local meta = cm and cm.entry and cm.entry(name) or nil
  local need = meta and tonumber(meta.tier) or 0
  if need <= 0 then return nil end
  local have = M.liveTier(S)
  if have >= need then return nil end
  return "Permission denied: '" .. tostring(name) .. "' needs "
    .. (M.tierName and M.tierName(need) or ("tier " .. need))
    .. "  [E-403 ERR_TIER_REQUIRED]", need, have
end

--! The minimal system has no full interface. `edit` and `settings` said to
--! type 'tui' for it, and 'tui' that it is not on this disk. True when it has
--! said so. (test_cli_tab_apps.lua)
function M.noPanels(o, what, colour)
  local kfs = _G._TOS and _G._TOS.fs
  if not kfs or kfs.exists("/tos/shell/panels.lua") then return end
  o(what .. " needs the full interface, which the minimal system lacks.", colour)
  return true
end

--! A command whose whole interface is a full-screen tab, typed at the
--! command line, which has one pseudo-tab and draws none: it made a tab
--! nobody would ever see, printed nothing and gave the prompt back, so it
--! looked broken. Found by the local worker with `monitor` on the headless
--! machine; settings, desktop and chat did the same. `edit` and `watch`
--! already said so. True when it has explained, and the caller stops.
--! (test_cli_tab_apps.lua)
function M.needsTabs(S, o, name)
  if not (S and S.isCLI) then return false end
  local T = S.T or {}
  if M.noPanels(o, "'" .. name .. "'", T.warning) then return true end
  o("'" .. name .. "' is a full-screen app, and the command line has no", T.warning)
  o("screen to give it. Type 'tui' for the full interface, then '" .. name .. "'.", T.dim)
  return true
end

function M.rootOnly(S, o)
  if M.liveTier(S) < 3 then
    -- Record the denial so `why` (no args) can explain it after the fact.
    -- Both records: lastDenial carries the tier numbers `why` prefers,
    -- lastFailure is the generic one every other refusal writes.
    local r = M.fail(S, "Permission denied: root only  [E-403 ERR_TIER_REQUIRED]", o)
    S.lastDenial = { cmd = S.curCmd, need = 3, have = M.liveTier(S) }
    return r
  end
  return true
end

function M.adminOnly(S, o)
  if M.liveTier(S) < 2 then
    local r = M.fail(S, "Permission denied: admin access required  [E-403 ERR_TIER_REQUIRED]", o)
    S.lastDenial = { cmd = S.curCmd, need = 2, have = M.liveTier(S) }
    return r
  end
  return true
end

-- Pure: the human name of a tier number (0..3). Used by `why`.
--! Flags and operands, for a command that takes paths. A word starting with
--! `-` that the spec does not know is refused, and nothing happens. It used
--! to fall through and become a file name, so `mkdir --parent a` made a
--! directory called --parent and `rm --hrad x` looked for a file of that name.
--! Refused rather than warned past, as pkg's verbs do: the flag was there to
--! change what happens. `--` ends the flags, for a name that starts with a
--! dash; a lone `-` is an operand.
--!   spec["-r"] = "recursive"          sets opts.recursive
--!   spec["-n"] = { "count" }          takes the next word as opts.count
--!   spec.number = "count"             `-5` sets opts.count to 5
--! Returns opts, operands, or nil when it refused. (test_getopt.lua)
function M.getopt(args, spec, o, T, usage)
  local opts, rest, i = {}, {}, 1
  while i <= #args do
    local a = tostring(args[i])
    local want = spec[a]
    if a == "--" then
      for j = i + 1, #args do rest[#rest + 1] = args[j] end
      break
    elseif type(want) == "table" then
      i = i + 1
      opts[want[1]] = args[i]
    elseif want then
      opts[want] = true
    elseif spec.number and a:match("^%-%d+$") then
      opts[spec.number] = tonumber(a:sub(2))
    elseif a:sub(1, 1) == "-" and #a > 1 then
      o("Unknown option '" .. a .. "'. Nothing was done.", T and T.error)
      if usage then o(usage, T and T.dim) end
      return nil
    else
      rest[#rest + 1] = args[i]
    end
    i = i + 1
  end
  return opts, rest
end

--- What `wc` is to count, then its file; nil when it refused.
function M.wcArgs(args, o, T)
  local opts, words = M.getopt(args, { ["-l"] = 1, ["-w"] = 2, ["-c"] = 3 }, o, T, "Usage: wc [-l] [-w] [-c] <file>")
  return opts, opts and words[1]
end

--- The parts of a `wc` line that were asked for: all three with no option.
function M.wcText(opts, ...)
  local out = {}
  for i, text in ipairs({ ... }) do
    if opts[i] or not next(opts) then out[#out + 1] = text end
  end
  return " " .. table.concat(out, "  ")
end

function M.tierName(n)
  n = tonumber(n) or 0
  return ({ [0] = "GUEST", [1] = "USER", [2] = "ADMIN", [3] = "ROOT" })[n]
    or ("tier " .. n)
end

-- Pure: explain whether a command `cmd` (needing tier `need`) is runnable at the
-- caller's tier `have`. `known` = is it a real command. Returns an array of
-- { text=, tone= } where tone ∈ title/ok/err/fix/dim — the caller maps tone to a
-- theme colour. Unit-tested off-box (test_why.lua); the `why` command renders it.
function M.whyExplain(cmd, need, have, known)
  local out = {}
  local function add(t, tone) out[#out + 1] = { text = t, tone = tone } end
  cmd = cmd or "?"
  if not known then
    add("Unknown command: " .. cmd, "err")
    add("It isn't a built-in. If it came from a package, check `pkg list`;", "dim")
    add("otherwise check the spelling — Tab completes command names.", "dim")
    return out
  end
  need = tonumber(need) or 0
  have = tonumber(have) or 0
  add(cmd .. " — needs " .. M.tierName(need) .. "; you are " .. M.tierName(have) .. ".", "title")
  if have >= need then
    add("You have the access to run this.", "ok")
    add("If it still failed, the cause is something else (a missing", "dim")
    add("resource, file, or capability) — check `doctor` and `log`.", "dim")
  elseif need >= 3 then
    add("This is ROOT-only.", "err")
    add("Fix: log in on the root account to run it (`logout`, then", "fix")
    add("sign in as root).", "fix")
  else
    add("This needs administrator access.", "err")
    add("Fix: have an admin run it, or sign in on an admin account", "fix")
    add("(`logout`, then log in as an admin). An admin can also grant", "fix")
    add("your account admin rights.", "fix")
  end
  return out
end

-- ── `why` for failures that are not tier denials ────────────────────
--
--! `why` had exactly ONE thing it could explain: the last tier gate that
--! fired (rootOnly/adminOnly, which record S.lastDenial). Every other
--! failure fell through to the else-branch and printed the command's own
--! usage -- so the operator who most wanted an explanation got a help
--! line. That is not a rare corner: the guard that refuses `rm -r /tos`
--! is a protected-PATH check, not a tier check, and it is the single
--! most likely thing a new operator runs into.
--!
--! Operator report, real emulator: "I tried deleting the TOS folder
--! again and it correctly stopped me ... but when I tried using the why
--! command on it it just showed its usage."
--!
--! So the shell now remembers the last thing it printed in the error
--! colour (noteFailure, called from the executor's output sink, which
--! every command's output funnels through) and `why` explains THAT.

--- Record the first error-toned line of the command currently running.
--- First only: a command that prints an error and then three lines of
--- advice should be explained by the error, not by the last footnote.
function M.noteFailure(S, cmd, text)
  if not S or S.lastFailure then return end
  text = tostring(text or "")
  if text == "" then return end
  S.lastFailure = { cmd = cmd, text = text }
end

--- Forget the previous command's failure. Called at dispatch, so `why`
--- always describes the LAST thing that happened rather than the last
--- thing that went wrong at some point in the session.
function M.clearFailure(S)
  if not S then return end
  S.lastFailure = nil
  S.lastDenial = nil
end

--- Refuse an operation: say so on whichever surface the caller has (a
--- command's output sink, or the status row for a keypress-driven browser
--- action) and remember it for `why`. This is the shape every refusal
--- already had; routing it through one function is what lets `why`
--- explain the ones that never went through a command at all — F8 in the
--- file browser being the exact case the operator reported.
function M.fail(S, msg, o, cmd)
  msg = tostring(msg or "failed")
  if S then S.lastFailure = nil end
  M.noteFailure(S, cmd or (S and S.curCmd), msg)
  if o then o(msg, S.T.error)
  elseif S then S.lastOut = { msg, S.T.error } end
  return false
end

-- Each entry: the registry symbol it explains (kernel/errors.lua), and --
-- for messages that predate the registry, or that OC writes itself -- a
-- substring the producing code really emits. A TAGGED message is matched
-- by its code alone, so its wording can change freely; the substring is
-- only the fallback. test_why_failure.lua builds each message from the
-- module that produces it and checks both paths.
local FAILURES = {
  { key = "is a protected system path", sym = "ERR_PATH_PROTECTED", lines = {
      { "That is a guard, not a permission problem.", "err" },
      { "TOS keeps its own files (/tos, /etc, /init.lua, /usr) behind a", "dim" },
      { "check that sits ABOVE the user model, so a mistake — or a", "dim" },
      { "tampered admin account — cannot overwrite the kernel and leave", "dim" },
      { "the machine unbootable.", "dim" },
      { "Fix: root can stand it down for one session with  protect off", "fix" },
      { "(it lifts at logout, and every path it allows is logged). To", "fix" },
      { "REMOVE TOS, boot another disk and delete it from there.", "fix" },
    } },
  { key = "Refusing to remove a system path without -r", sym = "ERR_RM_SYSTEM_PATH", lines = {
      { "You named a system path, and rm will not touch one by accident.", "err" },
      { "The protected-path guard has already been asked and allows it:", "dim" },
      { "root has lifted protection, so the delete would really happen.", "dim" },
      { "Fix: add -r to confirm, if you really mean it.", "fix" },
    } },
  { key = "Cannot remove directory without -r", sym = "ERR_NEEDS_RECURSIVE", lines = {
      { "rm removes files; a directory needs the recursive flag.", "err" },
      { "Fix:  rm -r <path>", "fix" },
    } },
  { key = "Not trashed:", sym = "ERR_TRASH_REFUSED", lines = {
      { "The delete was REFUSED, not performed — the file is still there.", "err" },
      { "TOS routes rm through the trash so a delete is undoable. When", "dim" },
      { "the trash will not take a file (too large for its cap, or the", "dim" },
      { "cap is full) the delete stops rather than quietly becoming", "dim" },
      { "permanent.", "dim" },
      { "Fix: empty it (`trash empty`), raise the cap, or delete for good", "fix" },
      { "with  rm --hard <path>", "fix" },
    } },
  { key = "not enough memory", sym = "ERR_OUT_OF_MEMORY", lines = {
      { "The machine ran out of RAM part-way through.", "err" },
      { "Fix: close view tabs, `trash empty`, or reboot. `free` shows", "fix" },
      { "what is left; more RAM sticks raise the ceiling.", "fix" },
    } },
  { key = "could not be loaded", sym = "ERR_CMD_UNLOADABLE", lines = {
      { "The command exists — its command group would not fit in memory.", "err" },
      { "Fix: free RAM (close tabs, reboot) and run it again.", "fix" },
    } },
  { key = "Unknown command:", sym = "ERR_UNKNOWN_CMD", lines = {
      { "No command by that name is registered on this machine.", "err" },
      { "Fix: `help` lists what there is, Tab completes names, and", "fix" },
      { "`pkg list` shows what an add-on would provide.", "fix" },
    } },
  -- Least specific LAST: several messages above also contain a denial
  -- word, and the first match wins.
  { key = "out of space", sym = "ERR_NO_SPACE", lines = {
      { "The disk is full.", "err" },
      { "Fix: `df` shows which disk; `trash empty` and removing files free", "fix" },
      { "it. The write that failed changed nothing, so retry after.", "fix" },
    } },
  -- Code-only: reached by a tag or `why E-403`, never by a prose match. A
  -- tier refusal is already explained in full through lastDenial.
  { sym = "ERR_TIER_REQUIRED", lines = {
      { "Your account's tier is too low for that command.", "err" },
      { "Fix: `why <command>` shows the tier it needs; an admin can run it,", "fix" },
      { "or sign in on an account that has that tier.", "fix" },
    } },
  { sym = "ERR_VAULT_UNLOCK", lines = {
      { "It did not decrypt: the passphrase is wrong, or the encrypted", "err" },
      { "data was changed after it was written.", "err" },
      { "A vault checks its own integrity, so a wrong passphrase is", "dim" },
      { "refused instead of producing garbage. Nothing was changed.", "dim" },
      { "Fix: try the passphrase again (`keychain list` may have it).", "fix" },
      { "If it is right, this copy is damaged; restore it from a backup.", "fix" },
    } },
  { sym = "ERR_DRIVE_TOO_SMALL", lines = {
      { "The install would not fit on that drive, so nothing was erased.", "err" },
      { "Fix: use a larger drive, or install onto a managed disk:", "fix" },
      { "  deploy <mount-point>", "fix" },
    } },
  { sym = "ERR_NET_NO_ANSWER", lines = {
      { "A remote host did not answer: it timed out, refused the", "err" },
      { "connection, or the transfer broke off part-way.", "err" },
      { "Nothing was changed, and the next attempt asks again.", "dim" },
      { "Fix: `internet` shows whether the card can reach the network;", "fix" },
      { "then try again.", "fix" },
    } },
  { sym = "ERR_NO_DEVICE", lines = {
      { "That command drives a device, and this machine has none of that", "err" },
      { "kind attached: a redstone card, an inventory controller or a", "err" },
      { "transposer beside an inventory, or a robot's own body.", "err" },
      { "Fix: fit the card, or place the block touching the case, then", "fix" },
      { "`lsdev` to see it. A device added while the machine runs is", "fix" },
      { "picked up without a reboot.", "fix" },
    } },
  { sym = "ERR_NET_NO_SECRET", lines = {
      { "Nothing goes to a trusted machine unsealed, and this one has no", "err" },
      { "shared secret with it yet, so nothing was sent.", "err" },
      { "Fix: `net trust <address> full` on BOTH machines agrees one by", "fix" },
      { "itself when they can hear each other. For one you reach only", "fix" },
      { "through others, `net pair start` there and the `net pair` line", "fix" },
      { "it prints, here: pairing crosses the mesh.", "fix" },
    } },
  { sym = "ERR_NET_PAIR_FAILED", lines = {
      { "Pairing sent its request and no confirmation came back, so no", "err" },
      { "secret was installed on either side.", "err" },
      { "It is one of: a mistyped code, a window that closed (it lasts", "dim" },
      { "five minutes), or a machine that cannot be reached.", "dim" },
      { "Fix: `net pair start` on the other machine again, then type the", "fix" },
      { "line it prints here. Both must already trust each other.", "fix" },
    } },
  { sym = "ERR_PKG_NOT_FOUND", lines = {
      { "No configured repo lists a package by that name.", "err" },
      { "Fix: `pkg search <word>` lists what the repos offer, and", "fix" },
      { "`pkg repo list` shows which repos this machine uses (an admin", "fix" },
      { "adds one with  pkg repo add <name> <url>).", "fix" },
    } },
  { sym = "ERR_PKG_BAD_NAME", lines = {
      { "A package name is letters, digits and inner dashes, 64 at most.", "err" },
      { "A name that is not one is refused before it is used for", "dim" },
      { "anything -- including one a repo's requirements asked for,", "dim" },
      { "which means that repo is broken or hostile.", "dim" },
      { "Fix: check the spelling; nothing was written.", "fix" },
    } },
  { sym = "ERR_PKG_DEPENDENCY", lines = {
      { "Something the package requires could not be satisfied, so", "err" },
      { "nothing was installed. The message says which requirement,", "err" },
      { "and why: in no configured repo, installed but too old, or the", "dim" },
      { "repo's copy does not meet the version asked for.", "dim" },
      { "Fix: install or upgrade that one first (`pkg install` from a", "fix" },
      { "disk, `pkg upgrade <name>`), or add a repo that has it.", "fix" },
    } },
  { sym = "ERR_PKG_FILE_MISSING", lines = {
      { "A file the package lists is not on the source, so nothing was", "err" },
      { "installed: the copy is incomplete.", "err" },
      { "Fix: copy the package again, or install it from another source.", "fix" },
    } },
  { sym = "ERR_PKG_FILE_UNREADABLE", lines = {
      { "A file the package lists is there but would not read, so nothing", "err" },
      { "was installed. Usually memory: installing needs 1280 KB of RAM.", "err" },
      { "Fix: on \"not enough memory\", close tabs, reboot or add a stick.", "fix" },
    } },
  { sym = "ERR_PKG_UNTRUSTED_SOURCE", lines = {
      { "The package is only in a repo nobody configured, and from there", "err" },
      { "TOS takes only what a trusted key signed, never an unsigned one.", "err" },
      { "Fix: check the fingerprint with the publisher elsewhere, then", "fix" },
      { "pkg trust add <name> <key> -- or pkg repo add <name> <url>.", "fix" },
    } },
  { sym = "ERR_PKG_UNVERIFIED", lines = {
      { "The manifest gives no hashes for its files, so TOS cannot check", "err" },
      { "them. Nothing was installed.", "err" },
      { "Fix: if you trust the source, install again with --allow-unverified.", "fix" },
    } },
  { sym = "ERR_PKG_HASH_MISMATCH", lines = {
      { "A file does not match its hash in the manifest: the copy is", "err" },
      { "damaged or was changed. Nothing was installed.", "err" },
      { "Fix: copy it again; if it happens again, do not install it.", "fix" },
    } },
  { sym = "ERR_PKG_SIGNATURE_INVALID", lines = {
      { "The package's signature does not verify: it was changed after", "err" },
      { "signing. That is tampering or corruption, with no override.", "err" },
      { "Fix: get the package again from its publisher.", "fix" },
    } },
  { sym = "ERR_PKG_SIGNATURE_REQUIRED", lines = {
      { "pkg trust require is on, and this package is unsigned or signed", "err" },
      { "by a key this machine does not trust.", "err" },
      { "Fix: check the fingerprint, then pkg trust add <name> <key>,", "fix" },
      { "or --allow-unsigned for this one install.", "fix" },
    } },
  { sym = "ERR_PKG_WRONG_PUBLISHER", lines = {
      { "Not signed by the publisher it must be: the one its requirer pins,", "err" },
      { "or the one that signed the installed version.", "err" },
      { "Fix: if they really changed keys, confirm it with them, then", "fix" },
      { "pkg upgrade <name> --force.", "fix" },
    } },
  { sym = "ERR_PKG_PROTECTED_TARGET", lines = {
      { "The package would write a path no package may own (the message", "err" },
      { "names it). Nothing was installed; there is no override.", "err" },
      { "Fix: do not install it, and tell its author.", "fix" },
    } },
  { sym = "ERR_PKG_CONFLICT", lines = {
      { "The package conflicts with one already installed (the message", "err" },
      { "names it). Nothing was installed.", "err" },
      { "Fix: uninstall the other one first:  pkg uninstall <name>", "fix" },
    } },
  { sym = "ERR_SAFE_MODE", lines = {
      { "The boot profile has this turned off. Safe Mode runs nothing", "err" },
      { "third-party: no services, cron jobs, package commands or programs.", "err" },
      { "The pkg admin verbs still work, to remove what broke.", "dim" },
      { "Fix: bootsettings profile normal, then reboot.", "fix" },
    } },
  { sym = "ERR_KERNEL_PANIC", lines = {
      { "The kernel hit an error it could not recover from, and stopped.", "err" },
      { "The crash report is in /var/crash — `crash` reads it.", "dim" },
      { "Fix: reboot. If it happens again, run  srm scan  (from another", "fix" },
      { "disk, if this one will not boot).", "fix" },
    } },
  { key = "Permission denied", sym = "ERR_PERM_DENIED", lines = {
      { "Your account is not allowed to touch that path.", "err" },
      { "This one IS the permission model: the file's owner and mode", "dim" },
      { "decide, so it depends on who you are as much as what you ran.", "dim" },
      { "Fix: `whoami` shows your account and tier; an admin can grant", "fix" },
      { "access, or run it for you.", "fix" },
    } },
}

local function errorsMod()
  local ok, errors = pcall(require, "kernel.errors")
  return (ok and type(errors) == "table") and errors or nil
end

local function linesFor(sym)
  for _, f in ipairs(FAILURES) do
    if f.sym == sym then
      local out = {}
      for _, l in ipairs(f.lines) do out[#out + 1] = { text = l[1], tone = l[2] } end
      return out
    end
  end
end

--- Explain a failure MESSAGE. Returns (lines, entry, label): lines is
--- { {text=,tone=}, ... }; entry/label name its registry code when it has
--- one. nil when the message matches nothing known -- callers show the
--- message itself and point at the log rather than inventing a cause.
---
--! A TAGGED message ("... [E-402 ERR_PATH_PROTECTED]") is identified by its
--! code alone, which is the point of having codes: its wording can change
--! without breaking `why`. Prose matching is the fallback, for messages that
--! predate the registry and for the ones OC itself writes.
function M.explainFailure(text)
  if type(text) ~= "string" then return nil end
  local errors = errorsMod()
  local entry = errors and errors.parse(text)
  local lines
  if entry then
    lines = linesFor(entry.sym)
      or { { text = entry.title:sub(1, 1):upper() .. entry.title:sub(2) .. ".", tone = "err" } }
  else
    for _, f in ipairs(FAILURES) do
      if f.key and text:find(f.key, 1, true) then
        lines = linesFor(f.sym)
        entry = errors and errors.find(f.sym)
        break
      end
    end
  end
  if not lines then return nil end
  return lines, entry, entry and errors.label(entry) or nil
end

--- Explain an error CODE an operator typed -- E-402, ERR_PATH_PROTECTED,
--- 0x00040002, 402, or an EEPROM beep code like K4. nil for anything that
--- is not recognisably a code, so `why ls` still means the command.
function M.explainCode(q)
  local errors = errorsMod()
  local e = errors and errors.find(q)
  if not e then return nil end
  local out = { { text = errors.label(e) .. " — " .. e.title, tone = "title" } }
  for _, l in ipairs(linesFor(e.sym) or {}) do out[#out + 1] = l end
  if e.bios then
    out[#out + 1] = { text = string.format("The EEPROM reports this one as %s: a long beep, then %d "
      .. "short. `srm status` shows the last one.", e.bios, e.num % 100), tone = "dim" }
  end
  return out, e
end

--! The ONE way to log a seat out.
--!
--! There were five: the `logout` command, the System menu, the F10 power
--! menu, the ^Q prompt and the Desktop. Only the command dropped an active
--! `sudo -s` elevation first -- and its own comment calls that an invariant
--! ("never carry elevation across logout"). The other four pushed the signal
--! straight out, so the elevated SESSION the sudo path registered was never
--! logged out: the kernel's handler retires sessionTokens[seat], which is the
--! ORIGINAL login token, a different object entirely.
--!
--! What that costs TODAY is small, and worth stating precisely rather than
--! dressing up: the elevated token is discarded with the shell state, so
--! nobody can present it; there is no session cap to exhaust; and nothing
--! enumerates sessions to an operator. It lingers as a phantom entry until
--! sweepSessions retires it, within SESSION_TIMEOUT.
--!
--! It is fixed anyway, and centrally, for two reasons. sudoDrop does not only
--! retire the token -- it also restores the shell process's principal, and
--! that only stays harmless while every logout path also KILLS the process.
--! The kernel's handler does today; a future "switch user" or a CLI handoff
--! that reuses the process would not, and then the elevation rides across.
--! And five copies of a security rule is four chances to update it in the
--! wrong number of places. (test_logout_elevation.lua)
function M.logout(S)
  if S and S._sudo and S.sudoDrop then pcall(S.sudoDrop) end
  if S and S.E and S.E.push then S.E.push("tos_logout", S.displayIdx) end
end

-- #REV (#9) — power-off policy. Reboot/shutdown halt the WHOLE machine,
-- killing every seat's session, so a non-admin may only do it when they are
-- the SOLE active operator. ADMIN+ may always power off. Returns (ok,
-- reason). Logout is per-seat and not gated by this.
--! This is the whole rule, for every route. reboot and shutdown sit at tier 0
--! in the registry so that dispatch cannot stop anyone before they get here:
--! at tier 2 it did, and a lone user on a box too short of RAM to load `core`
--! was told to reboot and then refused, which is the trap the rescue commands
--! exist to prevent. (test_power_off_policy.lua, test_lowmem_rescue.lua)
function M.canPowerOff(S)
  if M.liveTier(S) >= 2 then return true end  -- admin/root always may
  -- Count seats with a live shell (active operators).
  local n = 0
  local pids = _G._TOS and _G._TOS.shellPIDs
  if type(pids) == "table" then
    for _, pid in pairs(pids) do if pid then n = n + 1 end end
  end
  if n <= 1 then return true end  -- sole operator — fine
  return false, n .. " operators are logged in. Ask an admin to power off, "
    .. "or wait for the others to log out."
end

-- #SEC CR-9 — resolve the principal BOUND TO THIS SEAT. The panel state
-- carries the seat's login token (S.st); resolve it to the live session
-- TABLE. We must NOT rely on users.currentSession() for ACL decisions:
-- logins use setCurrent=false, so the module-global is nil (single-seat)
-- or another seat's session (multi-seat) — either way the wrong principal.
-- Falls back to currentSession() only when no seat token is present
-- (e.g. the kernel REPL). Always returns a session table or nil — never a
-- raw token (passing a token where a session is expected silently fails
-- every tier check).
--! #MEM (pentest, Sep 2026) — read a file a LINE at a time through a
--! handle. grep, wc, head and tail each read the whole file into one string
--! first (and readFile held it twice while joining its chunks), so `grep`
--! over a 200 KB file needed ~400 KB on a 256 KB machine and `head` read
--! all of a file to show ten lines. This holds one 4 KB block plus the line
--! being assembled; a line longer than LINE_CAP is handed over in pieces
--! rather than grown without bound. `fn(line)` returning false stops early.
--! Lines split on "\n" only, with no phantom empty line after a final
--! newline. Returns (true, bytesRead) or (false, err).
--! (test_helpers_eachline.lua)
local LINE_CAP = 64 * 1024
function M.eachLine(F, path, fn)
  local h, err = F.open(path, "r")
  if not h then return false, err end
  local bytes, pending = 0, ""
  local ok, perr = pcall(function()
    while true do
      local chunk = h:read(4096)
      if not chunk then break end
      bytes = bytes + #chunk
      local data = (pending ~= "") and (pending .. chunk) or chunk
      local start = 1
      while true do
        local nl = data:find("\n", start, true)
        if not nl then break end
        if fn(data:sub(start, nl - 1)) == false then pending = ""; return end
        start = nl + 1
      end
      pending = data:sub(start)
      if #pending > LINE_CAP then
        if fn(pending) == false then pending = ""; return end
        pending = ""
      end
    end
    if pending ~= "" then fn(pending) end
  end)
  pcall(h.close, h)
  if not ok then return false, tostring(perr) end
  return true, bytes
end

function M.sessionOf(S)
  if S and S.U then
    if S.st and S.U.getSession then
      local s = S.U.getSession(S.st)
      if s then return s end
    end
    if S.U.currentSession then
      local s = S.U.currentSession()
      if s then return s end
    end
  end
  return nil
end

function M.canAccess(S, path, mode, o)
  if S.U then
    -- #SEC C8/CR-9 — check against the seat-bound session, not the global.
    local session = M.sessionOf(S)
    local ok, reason
    if session and S.U.canAccessAs then
      ok, reason = S.U.canAccessAs(session, path, mode)
    elseif S.U.canAccess then
      ok, reason = S.U.canAccess(path, mode)  -- legacy back-compat only
    else
      -- #SEC M-8 — fail CLOSED: the users module is present but exposes no
      -- usable access-check API (or no session resolved). Denying is safer
      -- than granting on a half-initialised auth subsystem.
      ok, reason = false, "access check unavailable"
    end
    if not ok then
      return M.fail(S, "Permission denied: " .. (reason or path) .. "  [E-401 ERR_PERM_DENIED]", o)
    end
    return true
  end
  if mode == "w" then
    for _, sp in ipairs({ "/tos", "/etc", "/var" }) do
      if path == sp or path:sub(1, #sp + 1) == sp .. "/" then
        if S.who ~= "root" then
          return M.fail(S, "Permission denied: system path  [E-401 ERR_PERM_DENIED]", o)
        end
      end
    end
  end
  return true
end

function M.canWrite(S, path, o) return M.canAccess(S, path, "w", o) end
function M.canRead(S, path, o)  return M.canAccess(S, path, "r", o) end

-- ============================================================
-- External program resolution (shared by the executor and `which`)
-- ============================================================
--! #SEC H9 — an unqualified command name resolves only against a fixed set
--! of system bin directories. PATH is honoured only where its entries are
--! also on the safe list: anything under /mnt, /tmp, /public, /home or
--! /root is REJECTED, so an attacker setting PATH=/mnt/floppy:/bin and
--! running `ls` cannot silently shadow the system binary.
--
-- This lived inline in executor.lua until `which` needed the same answer.
-- Two copies of a security rule is one copy too many — the whole point of
-- `which` is to report what the executor WILL run, and it can only do that
-- honestly by asking the same code.
--! /tos/shell was in this list, and what is in there is the shell's own parts,
--! none of which is a program: `login` or `init` ran one and answered "attempt
--! to call a nil value (global 'require')". Worse with memory short, when
--! `tutorial` and `cli` could not load and said that in place of the reason.
--! (test_no_shell_parts_as_programs.lua)
M.SYSTEM_BIN_DIRS  = { "/bin", "/usr/bin" }
M.UNSAFE_PREFIXES  = { "/mnt/", "/tmp/", "/public/", "/home/", "/root/" }

--! #SEC — BUG FOUND WHEN THIS MOVED OUT OF executor.lua (2026-08-04).
--! The prefix list is written with trailing slashes, and the old check
--! compared the PATH entry against them raw. A PATH entry of exactly
--! "/tmp" (or "/mnt", "/home", "/root", "/public") therefore matched
--! NOTHING and was treated as safe — `PATH=/tmp` plus a planted
--! /tmp/<name>.lua would run for any name that isn't a built-in and
--! isn't in a system bin dir. Subdirectories ("/tmp/x") were caught
--! correctly all along, which is why it survived: the shape people
--! actually write in a PATH is the bare root.
--! Normalizing to a trailing slash before comparing closes it.
--!
--! #SEC (pentest, Sep 2026) — the entry is compared as resolveProgram's
--! F.join will resolve it, not as written. "tmp" and "/usr/../tmp" both
--! probe /tmp (join roots a relative entry at "/", not the cwd) and both
--! passed as safe; so did "/TMP" and "/tmp.", which a Windows or macOS
--! host resolves to /tmp. Segments are resolved, case-folded and
--! stripped of a trailing dot or space, as users.pathKey does.
function M.dirIsSafe(dir)
  local d = tostring(dir or "")
  if d == "" then return false end
  local parts = {}
  for seg in d:gsub("\\", "/"):gmatch("[^/]+") do
    if seg == ".." then parts[#parts] = nil
    elseif seg ~= "." then
      seg = seg:gsub("\226\132\170", "k"):gsub("\196\176", "i"):lower():gsub("[%. ]+$", "")
      if seg ~= "" then parts[#parts + 1] = seg end
    end
  end
  d = "/" .. table.concat(parts, "/")
  if d:sub(-1) ~= "/" then d = d .. "/" end
  for _, p in ipairs(M.UNSAFE_PREFIXES) do
    if d:sub(1, #p) == p then return false end
  end
  return true
end

-- ============================================================
-- Settings that are saved
-- ============================================================

--! Save /etc/tos.cfg after a change that is already live. Nobody looked at
--! what config.save answers, so on a full disk `date tz`, `internet off` and
--! the rest reported success and the next boot took it back. Returns true,
--! or false and what to tell the operator. (test_settings_not_saved.lua)
function M.saveConfig(cfg)
  local okC, ok, why = pcall(cfg.save)
  if okC and ok then return true end
  why = tostring((okC and why) or (not okC and ok) or "the write was refused")
  return false, "/etc/tos.cfg could not be saved (" .. why
    .. "), so this lasts until the next reboot."
end

--- One of the operator's own lists (~/.keys.cfg, ~/.menu.cfg), decoded: {}
--- when there is none, nil and why when there is one that cannot be read.
--- Saving over that one would lose it.
function M.loadOwnList(S, path)
  if not S.F.exists(path) then return {} end
  local d, why = S.F.readFile(path)
  if not d then return nil, tostring(why or "it cannot be read") end
  local ok, t = pcall(require("kernel.serialize").decode, d, { maxBytes = 8192 })
  if ok and type(t) == "table" then return t end
  return nil, "it is damaged"
end

--- Save it whole or not at all. Prints why when it did not.
function M.saveOwnList(S, path, t, o)
  local ok, why = S.F.writeFileAtomic(path, require("kernel.serialize").encode(t))
  if not ok then
    o("Not saved: " .. path .. ": " .. tostring(why or "the write was refused"), S.T.error)
  end
  return ok
end

-- ============================================================
-- Command aliases (per-user, stored in ~/.profile.cfg)
-- ============================================================
-- Loaded LAZILY on first dispatch and cached on S, rather than at login:
-- the boot path is the most-tested code in the shell and an alias table is
-- not worth a new step in it. `alias`/`unalias` call M.invalidateAliases so
-- an edit takes effect on the next command, not the next login.
--
--! An alias carries NO privilege. It is expanded before dispatch, so the
--! expansion meets exactly the same tier gates as if it had been typed —
--! aliasing a name to an admin command does not make it runnable. The
--! table is read from the caller's OWN profile through securefs, so one
--! user cannot plant an alias in another user's shell.
function M.aliases(S)
  if S._aliases then return S._aliases end
  local out = {}
  local pmod = _G._TOS and _G._TOS.profile
  if pmod and pmod.load then
    local ok, p = pcall(pmod.load, M.sessionOf(S))
    if ok and type(p) == "table" and type(p.aliases) == "table" then
      for k, v in pairs(p.aliases) do
        if type(k) == "string" and type(v) == "string" then out[k:lower()] = v end
      end
    end
  end
  S._aliases = out
  return out
end

function M.invalidateAliases(S) S._aliases = nil end

--- Expand a leading alias in an already-tokenized command.
--- Returns the (possibly rewritten) parts array.
--
-- Expansion is repeated so `alias ll='ls -l'` + `alias l=ll` works, but a
-- name is only ever expanded ONCE per chain: `alias ls='ls -a'` must run
-- the real `ls`, not recurse until the stack gives out. That self-reference
-- is the single most common alias people write, so it has to be the case
-- that works rather than the case that hangs the seat.
local ALIAS_MAX_DEPTH = 8
function M.expandAlias(S, parts)
  if type(parts) ~= "table" or #parts == 0 then return parts end
  local table_ = M.aliases(S)
  if next(table_) == nil then return parts end
  local seen = {}
  for _ = 1, ALIAS_MAX_DEPTH do
    local head = tostring(parts[1] or ""):lower()
    local expansion = table_[head]
    if not expansion or seen[head] then break end
    seen[head] = true
    local repl = M.tokenizeSimple(expansion)
    if #repl == 0 then break end
    local rest = {}
    for i = 2, #parts do rest[#rest + 1] = parts[i] end
    for _, a in ipairs(rest) do repl[#repl + 1] = a end
    parts = repl
  end
  return parts
end

--- Whitespace tokenizer for alias expansions (quotes are already resolved
--- by the executor's tokenizer when the alias was DEFINED, so the stored
--- string is plain). Deliberately not the executor's full quote-aware
--- tokenizer: re-parsing quotes here would let a stored alias smuggle
--- quoting through a second round of interpretation.
function M.tokenizeSimple(s)
  local t = {}
  for word in tostring(s):gmatch("%S+") do t[#t + 1] = word end
  return t
end

--! A disk's label is chosen by whoever formatted the disk, so it is never a
--! path: only letters, digits, _, - and spaces survive, and "." / ".." or
--! nothing at all become disk_<addr>. The hot-plug auto-mount always did
--! this; `drive mount` joined the raw label onto /mnt/ (#SEC, pentest Sep
--! 2026), so a TBFS volume labelled "../../var/pkg/secrets" went wherever
--! its author said when an admin mounted it. (test_mount_points.lua)
function M.safeMountName(raw, addr)
  -- The kernel mounts every disk by this rule (kernel.diskmount); the copy
  -- below is only for a machine where that module did not load.
  local okD, dm = pcall(require, "kernel.diskmount")
  if okD and type(dm) == "table" and dm.sanitizeLabel then return dm.sanitizeLabel(raw, addr) end
  local fallback = "disk_" .. tostring(addr or "????"):sub(1, 4)
  if type(raw) ~= "string" then return fallback end
  local cleaned = raw:gsub("[^%w_%- ]", "_")
  cleaned = cleaned:gsub("%s+", " "):gsub("^%s+", ""):gsub("%s+$", "")
  if cleaned == "" or cleaned == "." or cleaned == ".." then return fallback end
  if #cleaned > 32 then cleaned = cleaned:sub(1, 32) end
  return cleaned
end

--- Resolve `name` to an executable file path, or nil.
--- Returns (path, source) where source is "system" (a trusted bin dir) or
--- "path" (an allowed PATH entry) — `which` reports the difference because
--- "it came from your PATH" is the interesting half of the answer.
function M.resolveProgram(F, name)
  if type(name) ~= "string" or name == "" then return nil end
  local function probe(dir)
    local full = F.join(dir, name .. ".lua")
    if F.exists(full) then return full end
    full = F.join(dir, name)
    if F.exists(full) then return full end
    return nil
  end
  for _, dir in ipairs(M.SYSTEM_BIN_DIRS) do
    local hit = probe(dir)
    if hit then return hit, "system" end
  end
  local ok, envMod = pcall(require, "kernel.env")
  if ok then
    local pathStr = envMod.read(nil, "PATH") or "/usr/bin:/bin"
    for dir in pathStr:gmatch("[^:]+") do
      if M.dirIsSafe(dir) then
        local hit = probe(dir)
        if hit then return hit, "path" end
      end
    end
  end
  return nil
end

return M
