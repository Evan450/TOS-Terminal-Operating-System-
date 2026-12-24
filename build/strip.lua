#!/usr/bin/env lua
-- ╔═════════════════════════════════════════════════╗
-- ║  TOS Build Tool — Comment Stripper                                 ║
-- ║                                                                    ║
-- ║  Takes the heavily-commented source tree (the "dev" copy) and      ║
-- ║  emits a parallel tree with comments stripped (the "dist" copy).   ║
-- ║                                                                    ║
-- ║  Why two copies:                                                   ║
-- ║    • The source tree's comments are doing real work — #SEC blocks  ║
-- ║      explain attack mitigations, design decisions, etc. They       ║
-- ║      should never be lost.                                         ║
-- ║    • The deployed tree pays for those comments in RAM and disk     ║
-- ║      pressure on tight machines, and the BIOS specifically is      ║
-- ║      already over the 4 KiB EEPROM limit (5046 bytes; ~1700 of     ║
-- ║      that is comments).                                            ║
-- ║                                                                    ║
-- ║  Marker convention:                                                ║
-- ║    --!  Preserve this comment in dist. Use it for:                 ║
-- ║          • #SEC notes that document an active mitigation           ║
-- ║          • Cross-file invariants future-you will need              ║
-- ║          • License / attribution headers                           ║
-- ║    --   Strip in dist. Use this for ordinary explanation,          ║
-- ║          rationale, dev notes, TODOs.                              ║
-- ║                                                                    ║
-- ║  Block comments work the same way — `--[[!` keeps, `--[[` strips.  ║
-- ║                                                                    ║
-- ║  --minify-vars writes no comments at all, `--!` ones included,     ║
-- ║  EXCEPT notices: a `--!` paragraph whose first word is             ║
-- ║  PROVENANCE., Copyright or SPDX-License-Identifier: goes back at   ║
-- ║  the top of the file (minify_vars.noticesOf). Start a licence or   ║
-- ║  attribution credit that way or the release loses it.              ║
-- ║                                                                    ║
-- ║  Usage:                                                            ║
-- ║    lua build/strip.lua <src-dir> <dist-dir>                        ║
-- ║                              [--minify]                            ║
-- ║                              [--exclude PAT]...                    ║
-- ║                                                                    ║
-- ║    --minify    Additionally collapses runs of blank lines, useful  ║
-- ║                for the BIOS where every byte counts. Off by        ║
-- ║                default because it shifts line numbers in stack     ║
-- ║                traces.                                             ║
-- ║                                                                    ║
-- ║    --exclude   Skip any source path whose relative-to-src form     ║
-- ║                contains this substring. Repeatable. Use to drop    ║
-- ║                dev-only trees (build/, tests, .claude, etc.)       ║
-- ║                from a Release build.                               ║
-- ║                                                                    ║
-- ║  After walking, if `<dst>/tos/system_manifest.lua` exists, the     ║
-- ║  driver re-reads it and rewrites it with any entries dropped       ║
-- ║  whose target path no longer exists in the dist tree. That keeps   ║
-- ║  the Release manifest in sync with what was actually emitted —     ║
-- ║  e.g. excluding /usr/modules/foo from the build automatically      ║
-- ║  drops the foo entry from the manifest too. The Dev tree's         ║
-- ║  manifest is never touched.                                        ║
-- ║                                                                    ║
-- ║  Strings are preserved verbatim, including their content. A `--`   ║
-- ║  inside a string literal is NOT a comment and is left alone.       ║
-- ╚═════════════════════════════════════════════════╝

local M = {}

-- ============================================================
-- Tokenizer
-- ============================================================
-- Walks a source string, emitting token records:
--   { type = "code"|"line_comment"|"block_comment"|"string"|"long_string",
--     text = <verbatim source>, marked = bool (comments only) }
--
-- The tokenizer is byte-oriented and handles:
--   • Single- and double-quoted strings with backslash escapes
--   • Long strings/comments with any number of `=` signs
--   • Line comments (-- to end-of-line)
--   • Block comments (--[[ ... ]])
--   • The `--!` and `--[[!` marker variants
--
-- It is NOT a Lua parser — it doesn't care about syntactic validity,
-- only about partitioning bytes into "this is a comment" vs "this
-- isn't". That's enough for what we need.

function M.tokenize(src)
  local tokens = {}
  local i, n = 1, #src

  -- Helper: append a token. Coalesces consecutive code tokens so the
  -- emitter doesn't have to.
  local function emit(kind, text, marked)
    if kind == "code" and tokens[#tokens] and tokens[#tokens].type == "code" then
      tokens[#tokens].text = tokens[#tokens].text .. text
    else
      tokens[#tokens + 1] = { type = kind, text = text, marked = marked }
    end
  end

  while i <= n do
    local c  = src:sub(i, i)
    local c2 = src:sub(i, i + 1)

    -- ── Line comment / block comment ───────────────────────
    if c2 == "--" then
      -- Distinguish block from line. `--[==[` opens a long comment.
      local afterDash = i + 2
      if src:sub(afterDash, afterDash) == "[" then
        local eqs = src:match("^=*", afterDash + 1) or ""
        if src:sub(afterDash + 1 + #eqs, afterDash + 1 + #eqs) == "[" then
          -- Block comment. Marker is `--[[!` (the `!` directly after the
          -- second `[`, before any text).
          local close = "]" .. eqs .. "]"
          local startContent = afterDash + 2 + #eqs
          local marked = src:sub(startContent, startContent) == "!"
          local closeAt = src:find(close, startContent, true)
          -- #SEC M-13 — an unterminated block comment must HARD ERROR, not
          -- silently consume to EOF. Producing a truncated release is
          -- especially dangerous here: this tool guards the `--!`/`#SEC`
          -- security invariants, and a swallowed tail could drop a guard.
          if not closeAt then
            local lineNo = select(2, src:sub(1, i):gsub("\n", "")) + 1
            error(string.format(
              "strip: unterminated block comment (opened at line %d)", lineNo), 0)
          end
          local endIdx = closeAt + #close - 1
          emit("block_comment", src:sub(i, endIdx), marked)
          i = endIdx + 1
          goto cont
        end
      end
      -- Line comment.
      local marked = src:sub(afterDash, afterDash) == "!"
      local nl = src:find("\n", afterDash, true)
      local endIdx = nl and (nl - 1) or n
      emit("line_comment", src:sub(i, endIdx), marked)
      i = endIdx + 1
      goto cont
    end

    -- ── Long string ────────────────────────────────────────
    -- `[[...]]` or `[=[...]=]` etc. We deliberately accept this
    -- everywhere even though Lua only allows it as an expression —
    -- it's simpler than tracking grammatical context, and the worst
    -- case is we keep a non-string verbatim, which is harmless.
    if c == "[" then
      local eqs = src:match("^=*", i + 1) or ""
      if src:sub(i + 1 + #eqs, i + 1 + #eqs) == "[" then
        local close = "]" .. eqs .. "]"
        local startContent = i + 2 + #eqs
        local closeAt = src:find(close, startContent, true)
        -- #SEC M-13 — unterminated long string: hard error rather than
        -- swallow to EOF and emit a truncated release.
        if not closeAt then
          local lineNo = select(2, src:sub(1, i):gsub("\n", "")) + 1
          error(string.format(
            "strip: unterminated long string (opened at line %d)", lineNo), 0)
        end
        local endIdx = closeAt + #close - 1
        emit("long_string", src:sub(i, endIdx))
        i = endIdx + 1
        goto cont
      end
    end

    -- ── Quoted string ──────────────────────────────────────
    if c == '"' or c == "'" then
      local quote = c
      local j = i + 1
      while j <= n do
        local cc = src:sub(j, j)
        if cc == "\\" then
          j = j + 2  -- skip the escape and the next byte
        elseif cc == quote then
          j = j + 1; break
        elseif cc == "\n" then
          -- Unterminated single-line string. Lua would error; we just
          -- bail out of the string and let the next pass treat the rest
          -- as code. Keeps the stripper from consuming the rest of the
          -- file on a malformed source.
          break
        else
          j = j + 1
        end
      end
      emit("string", src:sub(i, j - 1))
      i = j
      goto cont
    end

    -- ── Plain code byte ────────────────────────────────────
    emit("code", c)
    i = i + 1

    ::cont::
  end

  return tokens
end

-- ============================================================
-- Emit
-- ============================================================
-- Walks the token list and produces the stripped output. Preserves
-- newlines from inside stripped comments so line numbers shift as
-- little as possible (a stripped `-- ordinary` becomes empty but the
-- following newline is still there).

function M.emit(tokens, opts)
  opts = opts or {}
  -- The output as pieces. A FREE piece is code, or what a stripped comment
  -- left behind (nothing, or its newlines); its whitespace means nothing to
  -- Lua. Strings, long strings and kept (--!) comments are verbatim, and
  -- adjacent free pieces are merged so a rule can see across a stripped
  -- comment.
  local pieces = {}
  local function put(text, free)
    local last = pieces[#pieces]
    if free and last and last.free then last.text = last.text .. text
    else pieces[#pieces + 1] = { text = text, free = free } end
  end
  for _, tok in ipairs(tokens) do
    if tok.type == "code" then
      put(tok.text, true)
    elseif tok.type == "line_comment" and not tok.marked then
      -- Drop the comment text; its trailing newline is in the next code
      -- token, so the line count is kept.
    elseif tok.type == "block_comment" and not tok.marked then
      -- Keep the newlines a multi-line block comment spanned.
      put(string.rep("\n", select(2, tok.text:gsub("\n", ""))), true)
    else
      put(tok.text, false)
    end
  end

  if opts.minify then
    for k, piece in ipairs(pieces) do
      --! Line endings go to LF everywhere, strings included: the repo is
      --! checked out CRLF on Windows, every rule below is written against
      --! "\n", and the BIOS once shipped ~150 bytes of carriage returns
      --! against its 4 KiB budget. Lua reads a long string's line ends as
      --! "\n" anyway, and a quoted string cannot hold a raw CR.
      local t = piece.text:gsub("\r\n", "\n"):gsub("\r", "\n")
      if piece.free then
        --! Whitespace is rewritten in FREE pieces only, never in a string:
        --! leading indentation (~194 KB of the release when it first went
        --! over a 2 MB drive, 2026-10-09), trailing spaces, inner runs of
        --! spaces collapsed to one (~13 KB: column-aligned tables and
        --! assignments), and blank lines. The blank-line and trailing rules
        --! used to run over the whole OUTPUT, long strings included, so a
        --! long string with a trailing space or a run of blank lines would
        --! have shipped changed. (test_strip_minify.lua)
        t = t:gsub("[ \t]+\n", "\n")
        t = t:gsub("\n[ \t]+", "\n")
        if k == 1 then t = t:gsub("^[ \t]+", "") end
        t = t:gsub("[ \t][ \t]+", " ")
        t = t:gsub("\n\n+", "\n")
      end
      piece.text = t
    end
  end

  local out = {}
  for i, piece in ipairs(pieces) do out[i] = piece.text end
  local result = table.concat(out)
  if opts.minify then result = result:gsub("^\n+", "") end
  return result
end

-- ============================================================
-- Convenience: strip a single source string
-- ============================================================

function M.strip(src, opts)
  return M.emit(M.tokenize(src), opts)
end

--! Files the kernel reads as TEXT before it runs them, by install path
--! (`/etc/rc.d/x.lua`). These get the whitespace pass and never
--! --minify-vars. rc.lua decides a service's caps, user, restart and
--! needs by pattern-matching its source (peekServiceMeta), never by
--! running it at root to ask. Renaming locals breaks that for a service
--! that writes `local caps = { "net" }` and returns `{ caps = caps }`, and
--! string dedup breaks it for one whose cap or user name (6+ characters)
--! appears three times: `user = "_kernel_"` becomes `user = d`, the peek
--! finds no user, and the service quietly runs at the wrong tier or
--! without its network. No service did either when this was written (the
--! peek read every one the same before and after); this makes it true by
--! construction rather than by luck, for 2.2 KB in the release and 204
--! bytes across the add-ons. Shared with TOS-Extras/build/build-disk.lua.
function M.kernelReadsSource(installPath)
  return installPath:match("^/etc/rc%.d/") ~= nil
end

-- ============================================================
-- File-tree driver (only runs when invoked as a script, not when
-- required as a library)
-- ============================================================

if arg and arg[0] and arg[0]:match("strip%.lua$") then
  local lfs_ok, lfs = pcall(require, "lfs")  -- LuaFileSystem if available

  -- OpenOS path: use the `filesystem` module. Standalone path: use lfs.
  -- Detect which one we're in by attempting to require both.
  local fs_ok, fs = pcall(require, "filesystem")

  --! NEITHER is the usual case on Linux: a stock Lua has no lfs, and only
  --! this Windows box had LuaFileSystem installed, so `tos.py build` died
  --! with "need either openos filesystem or lfs" on a CI runner or a Linux
  --! contributor's machine, which nothing documented (found adding the
  --! release build to CI, audit of dev 1183c69 D4). On a POSIX system the
  --! shell does the walk instead, listing the same names (`ls -A`).
  local posix = package.config:sub(1, 1) == "/"
  local function q(p) return "'" .. (tostring(p):gsub("'", "'\\''")) .. "'" end
  local NEED = "need LuaFileSystem (lfs) or OpenOS to traverse directories on this system"

  local function isDir(path)
    if fs_ok then return fs.isDirectory(path) end
    if lfs_ok then return lfs.attributes(path, "mode") == "directory" end
    if posix then
      local r = os.execute("test -d " .. q(path))
      return r == true or r == 0
    end
    error(NEED)
  end

  local function listDir(path)
    if fs_ok then
      local out = {}
      for name in fs.list(path) do out[#out + 1] = name:gsub("/$", "") end
      return out
    end
    if lfs_ok then
      local out = {}
      for name in lfs.dir(path) do
        if name ~= "." and name ~= ".." then out[#out + 1] = name end
      end
      return out
    end
    if posix then
      local out = {}
      local p = assert(io.popen("ls -A " .. q(path)))
      for name in p:lines() do out[#out + 1] = name end
      p:close()
      return out
    end
    error(NEED)
  end

  local function makeDir(path)
    if fs_ok then return fs.makeDirectory(path) end
    if lfs_ok then return lfs.mkdir(path) end
    os.execute("mkdir -p " .. q(path))
  end

  --! ONE seam for line endings, applied to every file the walk copies.
  --!
  --! The .lua branch already came out LF because the tokenizer discards
  --! carriage returns, so this looked handled. It was not: non-Lua files
  --! were copied byte-for-byte, and on Windows that means CRLF. The
  --! release digests are then computed over CRLF bytes, git stores the
  --! blob as LF, and GitHub serves LF -- so 21 files (every .man, the
  --! .disabled rc script, the .cfg examples, ru.lang) failed their digest
  --! on a real network install while verifying perfectly from a floppy,
  --! where manifest and files travel together unnormalised.
  --!
  --! This is the SAME bug that broke `pkg fetch` for 39 of 59 files in
  --! the Optional Utilities pack, fixed there with a normalizeEOL at
  --! build-disk.lua's single content-read seam. It was not fixed here,
  --! because nothing connected the two: the pack grew a "no CRLF in the
  --! published pack" test and the release never got one. It has one now.
  --!
  --! Every file in this tree is text. Adding a binary would need this to
  --! learn an exception -- check before you add one.
  local function normalizeEOL(s)
    if s == nil then return nil end
    return (s:gsub("\r\n", "\n"):gsub("\r", "\n"))
  end

  local function readAll(path)
    local h = io.open(path, "rb")
    if not h then return nil end
    local s = h:read("*a")
    h:close()
    return s
  end

  local function writeAll(path, content)
    local h = io.open(path, "wb")
    if not h then return false end
    h:write(content)
    h:close()
    return true
  end

  local function joinPath(a, b)
    if a:sub(-1) == "/" then return a .. b end
    return a .. "/" .. b
  end

  -- Parse args. Positional: src, dst. Optional: --minify, --exclude PAT.
  local src, dst
  local minify = false
  local minifyVars = false
  local excludes = {}
  local stampOverride
  local i_arg = 1
  while i_arg <= #arg do
    local v = arg[i_arg]
    if v == "--minify" then
      minify = true
    elseif v == "--minify-vars" then
      --! Local-variable renaming on top of --minify, via the vendored,
      --! patched copy of stravant/LuaMinify in build/vendor/luaminify/ --
      --! see its README.md for exactly what was patched and why. An
      --! ADDITIONAL 33.8% off the already-stripped-and-whitespace-
      --! minified tree (1,673,425 -> 1,108,109 bytes on the real release,
      --! measured 2026-10-17), because the dev source's descriptive local
      --! names (and this project's are long and plentiful -- clarity was
      --! never rationed in TOS-Dev) cost real bytes that a machine
      --! reading the shipped code never benefits from. Separate flag from
      --! --minify, not folded into it: this is a bigger, newer piece of
      --! machinery than the whitespace pass, and keeping it optional
      --! means a build can drop straight back to the well-worn path by
      --! omitting one flag, no code change, if it ever needs to.
      minify = true
      minifyVars = true
    elseif v == "--stamp" then
      i_arg = i_arg + 1
      stampOverride = arg[i_arg]
      if not stampOverride then
        io.stderr:write("--stamp requires a value\n"); os.exit(1)
      end
    elseif v == "--exclude" then
      i_arg = i_arg + 1
      local pat = arg[i_arg]
      if not pat then
        io.stderr:write("--exclude requires a pattern argument\n"); os.exit(1)
      end
      excludes[#excludes + 1] = pat
    elseif not src then src = v
    elseif not dst then dst = v
    else
      io.stderr:write("Unexpected argument: " .. tostring(v) .. "\n"); os.exit(1)
    end
    i_arg = i_arg + 1
  end

  if not src or not dst then
    io.stderr:write("Usage: lua strip.lua <src-dir> <dist-dir> [--minify] [--minify-vars] "
      .. "[--stamp S] [--exclude PAT]...\n")
    os.exit(1)
  end

  local minifyVarsMod = nil
  if minifyVars then
    -- Loaded here, once, rather than from inside the per-file walk: a
    -- missing/broken vendor tree should fail the WHOLE build loudly and
    -- immediately, not silently fail-closed per file deep in the walk.
    local HERE = arg[0]:gsub("[^/\\]*$", "")
    local chunk, err = loadfile(HERE .. "minify_vars.lua")
    if not chunk then
      io.stderr:write("strip: --minify-vars requested but build/minify_vars.lua would not load: "
        .. tostring(err) .. "\n")
      os.exit(1)
    end
    minifyVarsMod = chunk()
  end

  -- Normalize: strip a single trailing slash so excludes match cleanly.
  local function noTrailSlash(p) return (p:gsub("/+$", "")) end
  src = noTrailSlash(src)
  dst = noTrailSlash(dst)

  local function isExcluded(srcPath)
    --! Exclusion is substring-matched against the path *relative to src*,
    --! prefixed with `/` so patterns like "/build/" match a directory boundary
    --! without hitting "rebuild" or similar substrings elsewhere. We also
    --! match against rel with a trailing slash appended so a pattern like
    --! "/build/" matches the directory `/build` itself (otherwise we'd
    --! create an empty dir in dst before excluding its children).
    local rel = srcPath:sub(#src + 1)
    if rel == "" then rel = "/" end
    local relSlash = rel .. "/"
    for _, pat in ipairs(excludes) do
      if rel:find(pat, 1, true) or relSlash:find(pat, 1, true) then
        return true
      end
    end
    return false
  end

  -- ── Build stamp ─────────────────────────────────────────
  --! A screenshot, a selftest.log or a crash dump from a box that had been
  --! up a week could not say which tree built it, and "the boot disk was
  --! eleven files behind" once reported a stale answer as a real one
  --! (it is why sync-emulator.py exists). The release's root init.lua
  --! gets _TOS.build = the commit it was built from (short hash, plus
  --! "-dirty" if a file this build ships had uncommitted changes) and
  --! _TOS.variant = the strip mode. Done on the EMITTED bytes, before the digests below, so
  --! the manifest covers the stamped file. A placeholder that is missing or
  --! doubled STOPS the build: a stamp that silently did not happen is the
  --! very failure this is for. (test_build_stamp.lua)
  local WINDOWS = package.config:sub(1, 1) == "\\"
  local function buildStamp()
    if stampOverride then return stampOverride end
    local function run(cmd)
      local p = io.popen(cmd)
      if not p then return "" end
      local out = p:read("*a") or ""
      p:close()
      return out
    end
    local nul = WINDOWS and "nul" or "/dev/null"
    local q = '"' .. src .. '"'
    local hash = run("git -C " .. q .. " rev-parse --short HEAD 2>" .. nul):match("^%s*(%x+)%s*$")
    if not hash then return "unknown" end
    --! Dirty means the SHIPPED bytes differ from the commit. An edit to a test
    --! or a doc this build excludes cannot make the stamp lie, and counting
    --! one stamped every build -dirty for a week, which also stopped
    --! publish.ps1 tagging any of them. Porcelain paths are from the repo
    --! root; TOS-Dev is a folder inside it.
    local prefix = run("git -C " .. q .. " rev-parse --show-prefix 2>" .. nul):gsub("%s+$", "")
    local dirty = false
    for line in run("git -C " .. q .. " status --porcelain -- . 2>" .. nul):gmatch("[^\r\n]+") do
      local path = line:sub(4)
      path = path:match(" %-> (.+)$") or path        -- a rename's new name
      path = path:gsub('^"', ""):gsub('"$', "")
      if path:sub(1, #prefix) == prefix then path = path:sub(#prefix + 1) end
      if not isExcluded(src .. "/" .. path) then dirty = true; break end
    end
    return hash .. (dirty and "-dirty" or "")
  end
  local function stampInit(code)
    local function count(pat) return select(2, code:gsub(pat, "")) end
    local B, V = 'build%s*=%s*"source"', 'variant%s*=%s*"source"'
    if count(B) ~= 1 or count(V) ~= 1 then
      io.stderr:write(string.format("error: init.lua must carry build = \"source\" and "
        .. "variant = \"source\" exactly once each (found %d and %d); the build stamp "
        .. "would not land\n", count(B), count(V)))
      os.exit(1)
    end
    local stamp = buildStamp()
    code = code:gsub(B, function() return string.format("build = %q", stamp) end)
    code = code:gsub(V, function()
      return string.format("variant = %q", minify and "minified" or "stripped")
    end)
    io.write(string.format("  build stamp: %s (%s)\n", stamp, minify and "minified" or "stripped"))
    return code
  end

  local processed, total, skipped = 0, 0, 0

  local function walk(srcPath, dstPath)
    if isExcluded(srcPath) then
      skipped = skipped + 1
      io.write(string.format("  SKIP  %s\n", srcPath))
      return
    end
    if isDir(srcPath) then
      makeDir(dstPath)
      for _, name in ipairs(listDir(srcPath)) do
        walk(joinPath(srcPath, name), joinPath(dstPath, name))
      end
    elseif srcPath:sub(-4) == ".lua" then
      total = total + 1
      local content = normalizeEOL(readAll(srcPath))
      if content then
        local stripped = M.strip(content, { minify = minify })
        if srcPath == src .. "/init.lua" then stripped = stampInit(stripped) end
        --! system_manifest.lua is EXCLUDED from --minify-vars: it is one
        --! flat data table with no `local` in it anywhere, so identifier
        --! renaming has nothing to shrink there -- but the manifest
        --! auto-prune and digest-injection logic below this walk is
        --! LINE-BASED ("a line-level filter rather than a Lua parser, to
        --! keep the build tool standalone"), and the vendored formatter
        --! does not preserve source line breaks at all: it collapsed the
        --! whole manifest onto one line, which is indistinguishable from
        --! the file being empty to that line-based reader -- 0 entries
        --! hashed instead of every real one. No benefit to weigh against
        --! that, so this file skips the pass entirely rather than teach
        --! the manifest reader to tolerate it.
        --! /etc/rc.d/ is excluded too: see M.kernelReadsSource.
        if minifyVarsMod and srcPath ~= src .. "/tos/system_manifest.lua"
            and not M.kernelReadsSource(srcPath:sub(#src + 1)) then
          --! Runs AFTER stampInit, never before: string literals (which
          --! is all the build/variant stamp ever touches) are never
          --! renamed by this pass regardless of order, but running it
          --! after keeps this in the same relative order as everything
          --! else here -- strip, then stamp, then shrink further.
          local out, mvErr = minifyVarsMod.minify(stripped, dstPath, content)
          if not out then
            io.stderr:write(string.format(
              "strip: %s failed --minify-vars: %s\n", dstPath, tostring(mvErr)))
            os.exit(1)
          end
          stripped = out
        end
        --! VALIDATE before writing. The tokenizer is byte-oriented, not a
        --! real parser (see the module header) — on a pathological input
        --! it could in principle emit bytes that no longer form valid Lua
        --! while looking fine on a skim. More mundanely: a SOURCE file
        --! that was already broken (an uncommitted syntax slip, a stray
        --! merge-conflict marker) strips just as happily as a good one
        --! today, because stripping never looks at syntax either — so a
        --! broken dev file ships as a broken release file, silently.
        --! load() is the real Lua compiler frontend — the same front end
        --! that will load this exact file on the target machine — so this
        --! is a stronger check than eyeballing a diff, and it costs
        --! nothing extra beyond what load() already has to do before it
        --! would run anything. Hard error, matching the #SEC M-13
        --! precedent above: a release that silently shipped a file it
        --! could not parse is worse than a build that refuses to finish.
        --! (test_strip_validates_output.lua)
        local chunk, syntaxErr = load(stripped, "=" .. dstPath, "t")
        if not chunk then
          io.stderr:write(string.format(
            "strip: %s does not compile after stripping: %s\n", dstPath, tostring(syntaxErr)))
          os.exit(1)
        end
        if writeAll(dstPath, stripped) then
          processed = processed + 1
          local saved = #content - #stripped
          io.write(string.format("  %s  -%dB\n", dstPath, saved))
        end
      end
    else
      -- Non-Lua file: content unchanged, but line endings normalized.
      -- The deploy chain still needs the non-Lua bits (manifests,
      -- configs, themes, man pages) intact.
      local content = normalizeEOL(readAll(srcPath))
      if content then writeAll(dstPath, content) end
    end
  end

  walk(src, dst)
  io.write(string.format("\nStripped %d/%d Lua files (skipped %d entries)\n", processed, total, skipped))

  -- ── Manifest auto-prune ──────────────────────────────────
  --! After the walk, if a system_manifest.lua landed in the dist tree, drop
  --! any entries whose target path doesn't exist on disk in the dist. This
  --! keeps the Release manifest honest: excluding /usr/modules/foo from the
  --! build (via --exclude) automatically prunes its manifest entry, so the
  --! manifest-completeness test won't fail in the deployed image.
  local manifestPath = dst .. "/tos/system_manifest.lua"
  local manifestSrc = readAll(manifestPath)
  if manifestSrc then
    local function distHas(ocPath)
      --! ocPath is the absolute path on the OC filesystem (e.g. /tos/foo.lua).
      --! Source/dist trees mirror that layout, so the dist file lives at dst..ocPath.
      local h = io.open(dst .. ocPath, "rb")
      if h then h:close(); return true end
      return false
    end
    local kept, dropped = {}, {}
    --! Match `{ path = "/...", critical = ... }` entries line-by-line. The
    --! manifest is a flat return-table of these; this is intentionally a
    --! line-level filter rather than a Lua parser to keep the build tool
    --! standalone (no dependency on a Lua interpreter for parsing).
    for line in manifestSrc:gmatch("([^\n]*)\n?") do
      local p = line:match('path%s*=%s*"([^"]+)"')
      if p and not distHas(p) then
        dropped[#dropped + 1] = p
      else
        kept[#kept + 1] = line
      end
    end
    if #dropped > 0 then
      writeAll(manifestPath, table.concat(kept, "\n"))
      io.write(string.format("\nPruned %d manifest entr%s with no file in dist:\n",
        #dropped, #dropped == 1 and "y" or "ies"))
      for _, p in ipairs(dropped) do io.write("  - " .. p .. "\n") end
    end

    -- ── Content digests ──────────────────────────────────────
    --! `verify` and the boot self-check have been able to check a
    --! per-entry `hash` field since #SEC C1 -- kernel.verifySystem reads
    --! `file.hash`, compares it against the file on disk and counts a
    --! mismatch as damage. Nothing ever WROTE those hashes, so both were
    --! confirming that files exist rather than that they are unmodified,
    --! and an edited kernel module passed. Meanwhile pkg has required a
    --! SHA-256 for every file in a third-party package all along: add-on
    --! code was held to a higher standard than the OS carrying it.
    --!
    --! Injected HERE, over the EMITTED bytes, because that is what gets
    --! installed -- the source file differs from the stripped one, so a
    --! hash taken in TOS-Dev would be wrong for every release. Only the
    --! Release manifest gets them; the Dev tree's is deliberately left
    --! alone, so editing a source file does not dirty the manifest on
    --! every save.
    --!
    --! These are integrity, NOT authenticity: anyone who can rewrite a
    --! file can rewrite its hash beside it. What they give is a checkable
    --! chain when the manifest itself is trusted -- anchored in the
    --! EEPROM by kernel.anchorManifestHash, or fetched over a verified
    --! channel by bootstrap.lua.
    local sha = nil
    do
      local chunk = loadfile(src .. "/tos/kernel/sha256.lua")
        or loadfile(dst .. "/tos/kernel/sha256.lua")
      if chunk then local okS, m = pcall(chunk); if okS then sha = m end end
    end
    if not sha or not sha.hex then
      io.write("\nWARNING: kernel/sha256.lua not loadable - manifest ships WITHOUT\n")
      io.write("         digests, so `verify` will only check that files exist.\n")
    else
      --! bootstrap.lua carries the digests of the code that checks a release
      --! signature, because that code comes from the same server as the
      --! release. Taken here, over what actually ships. Before the manifest
      --! pass, so that bootstrap's own digest is of the finished file.
      local boot = readAll(dst .. "/bootstrap.lua")
      if boot then
        local pins = {}
        for _, p in ipairs({ "/tos/kernel/sha512.lua", "/tos/kernel/curve25519field.lua",
                             "/tos/kernel/ed25519.lua" }) do
          local data = readAll(dst .. p)
          if data then pins[#pins + 1] = string.format("[%q]=%q", p, sha.hex(data)) end
        end
        local verifiers = #pins
        --! And the BIOS. It is not in the manifest -- the running system has
        --! no /bios.lua, it lives on the EEPROM -- so the signed manifest never
        --! covered it, and a network install downloaded it with no check at
        --! all and then offered to flash it, the one file of a release that
        --! runs before anything else on every boot. Pinned here, over the
        --! minified bytes main serves; bootstrap checks it whenever the
        --! release's signature verified.
        local biosData = readAll(dst .. "/bios.lua")
        if biosData then pins[#pins + 1] = string.format("[%q]=%q", "/bios.lua", sha.hex(biosData)) end
        local n
        boot, n = boot:gsub('"@VERIFIER_PINS@"', function() return "{" .. table.concat(pins, ",") .. "}" end)
        if n == 1 and verifiers == 3 then
          writeAll(dst .. "/bootstrap.lua", boot)
        else
          io.write("\nWARNING: could not pin the verifier into bootstrap.lua\n")
        end
      end

      local body = readAll(manifestPath)
      local out, hashed, absent = {}, 0, 0
      for line in body:gmatch("([^\n]*)\n?") do
        local p = line:match('path%s*=%s*"([^"]+)"')
        --! The manifest cannot carry its own digest: injecting one changes
        --! the bytes the digest was taken over, so it can never match and
        --! `verify` would report the manifest as damaged on every install.
        --! Left hash-free deliberately -- the manifest's own integrity is
        --! the EEPROM anchor's job (kernel.anchorManifestHash), which is
        --! what makes the chain work: EEPROM vouches for the manifest, the
        --! manifest vouches for everything else.
        if p == "/tos/system_manifest.lua" then
          out[#out + 1] = line
        elseif p and not line:match('hash%s*=') then
          local data = readAll(dst .. p)
          if data then
            --! Close the entry on the SAME line the path is on: the
            --! manifest is read by a data-only parser, so this must stay
            --! a flat `{ ... }` literal, and appending before the closing
            --! brace keeps it one.
            --! The comma matters. Lua table fields need a separator, and
            --! `critical = false hash = "..."` is a syntax error -- but
            --! serialize.decode's permissive parser accepts it, so the
            --! manifest read back fine while every REAL consumer
            --! (init.lua, install.lua, bootstrap.lua all use load()) would
            --! have refused to boot. Caught by parsing the output with
            --! plain Lua instead of with the forgiving reader.
            local injected, n = line:gsub("}%s*,%s*$",
              string.format(', hash = %q },', sha.hex(data)))
            if n == 1 then out[#out + 1] = injected; hashed = hashed + 1
            else out[#out + 1] = line end   -- unusual shape: leave it be
          else
            out[#out + 1] = line; absent = absent + 1
          end
        else
          out[#out + 1] = line
        end
      end
      writeAll(manifestPath, table.concat(out, "\n"))
      io.write(string.format("\nManifest digests: %d entr%s hashed", hashed,
        hashed == 1 and "y" or "ies"))
      if absent > 0 then io.write(string.format(", %d with no file in dist", absent)) end
      io.write("\n")
    end
  end
end

return M
