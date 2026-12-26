-- SPDX-License-Identifier: GPL-3.0-or-later
-- Copyright (C) 2026 Discover! Interactive
-- ╔══════════════════════════════════════════════════════════╗
-- ║  TOS Shell - `pkg`, and its shortcuts install, uninstall ║
-- ║                                                          ║
-- ║  In admin.lua until 2026-12-23, where it was a third of  ║
-- ║  the file. Every machine compiled it to run `verify`,    ║
-- ║  and the minimal system carried it with no kernel.pkg to ║
-- ║  run it on, which is what took that system past a 1 MB   ║
-- ║  drive.                                                  ║
-- ╚══════════════════════════════════════════════════════════╝

local computer   = require("computer")
local helpers    = require("shell.panels.helpers")

return function(C, S, deps)
  local P, T        = S.P, S.T
  local rp          = deps.rp
  local adminOnly   = deps.adminOnly
  local promptInput = deps.promptInput
  -- The framed yes/no box, and the one where yes is typing an exact word.
  local confirmBox   = deps.confirm
  local confirmTyped = deps.confirmTyped

  -- FEAT-7 / FEAT-9 — package manager command.
  -- Subcommands:
  --   pkg list                         installed packages
  --   pkg search                       packages available in any repo / mount
  --   pkg info <name>                  manifest details
  --   pkg outdated                     installed packages with a newer version
  --   pkg upgrade <name>… | --all      replace with the newer version, keeping
  --                                    enable state + the rc boot marker
  --   pkg install <name> [<name>…]     resolve deps + install across all sources
  --   pkg install-dir <dir>            install a single source dir explicitly
  --   pkg install (no arg)             open the full-screen picker (menu);
  --                                    add --prompts for the classic y/N scan
  --   pkg from-floppy                  alias for the no-arg install
  --   ── automation (no picker, no prompts) ──
  --   pkg install --all --yes          every package on inserted media/repos
  --   pkg install <names…> --dry-run   print the plan, change nothing
  --   (--yes is REQUIRED by --all: a script must not hang on a question,
  --    and --all pulls in every package on whatever disk happens to be in)
  --   pkg make-disk <mount> [name…]    build an Optional Utilities disk from
  --                                    installed add-ons (parity with deploy)
  --   pkg uninstall <name>             remove an installed package
  -- The smallest machine the package manager loads on, measured on the
  -- headless OpenComputers machine (T1 CPU, 2026-10-03): at 1024 KB the
  -- shell is up with ~200 KB free and compiling kernel.pkg runs out;
  -- 1024 + 256 KB lists, verifies, signs and installs.
  local PKG_MIN_KB = 1280
  -- `pkg trust discovered`, in words (kernel.pkgsign, DISCOVERED).
  local DISCOVERED_SAYS = {
    tofu    = "trusted keys, or a new key you approve; never unsigned.",
    trusted = "trusted keys only.",
    off     = "nothing; configured repos only.",
  }
  -- Out of memory is said in those words, and with what the machine needs:
  -- loading the manager, and installing (which reads, hashes and verifies
  -- every file), both run out on a machine under PKG_MIN_KB. When the RAM
  -- is there, what is short is FREE memory -- "needs 1280 KB; this machine
  -- has 1280 KB" contradicted itself.
  local function memoryHint(why, o, what)
    local s = tostring(why)
    if not (s:find("not enough memory", 1, true) or s:find("not enough free memory", 1, true)
            or s:find("Out of memory", 1, true)) then return end
    local total = math.floor((computer.totalMemory and computer.totalMemory() or 0) / 1024)
    if total < PKG_MIN_KB then
      o(string.format("%s needs %d KB of RAM; this machine has %d KB.", what, PKG_MIN_KB, total), T.dim)
    else
      o("Something else is holding the memory it needs: close other tabs or "
        .. "programs, or reboot, and try again.", T.dim)
    end
  end
  -- Looking changes nothing, so a user may, the way `srm` and `optimize` gate
  -- only what changes something. Named here rather than the other way round,
  -- so a verb added later is admin until someone says otherwise.
  local PKG_READ_ONLY = { list = true, search = true, available = true, info = true }
  C.pkg = function(args, o)
    if args[1] and not PKG_READ_ONLY[args[1]] and not adminOnly(o) then return end
    local okP, pkgMod = helpers.requireRoomy(S, "kernel.pkg", "pkg")
    if not okP or not pkgMod then
      local line = helpers.loadFailure("pkg", pkgMod)
      o(line, T.error)
      memoryHint(line, o, "The package manager")
      return
    end
    local sub = args[1]
    --! One after another. `install` and `upgrade` take several names, and
    --! these did the first and ignored the rest. (test_package_print.lua)
    --! `again` is taken first: while one is being removed the shell may give
    --! this file back, which empties C. (test_release_while_running.lua)
    if (sub == "uninstall" or sub == "remove" or sub == "enable" or sub == "disable")
       and args[3] and tostring(args[3]):sub(1, 1) ~= "-" then
      local again = C.pkg
      for i = 2, #args do again({ sub, args[i] }, o) end
      return
    end

    --! A service package's daemon starts at the NEXT boot: rc runs
    --! /etc/rc.d when the machine starts, and an install only copies the
    --! script there. That was never said. On the headless runner
    --! (2026-10-26) mail installed with "Installed: mail", then its inbox
    --! read "service stopped -- receive off" while a mail sent to it sat
    --! unacknowledged. So name the services and the command that starts
    --! them now. (test_pkg_service_hint.lua)
    local function serviceHint(names)
      for _, n in ipairs(names or {}) do
        local m = pkgMod.info and pkgMod.info(n)
        if type(m) == "table" and m.kind == "service" then
          local svcs = {}
          for _, f in ipairs(m.files or {}) do
            local stem = tostring(f):match("^/etc/rc%.d/(.+)%.lua$")
            if stem then svcs[#svcs + 1] = stem end
          end
          --! A line each: `service start` takes one name, and a package can
          --! ship two services that are started for different reasons.
          local off = type(m.service) == "table" and m.service.defaultState == "disabled"
          for _, svc in ipairs(svcs) do
            o(string.format(off and "  %s's service is installed switched off. To start it: service start %s"
              or "  %s runs as a service from the next boot. To start it now: service start %s",
              n, svc), T.dim)
          end
        end
      end
    end
    --- "lib 1.0.0 -> 2.0.0, which mail and calc also use"
    local function upgradeText(u, name)
      local by = u.usedBy or {}
      local who = #by > 1 and table.concat(by, ", ", 1, #by - 1) .. " and " .. by[#by] or by[1]
      return string.format("%s %s -> %s%s", name or u.name, tostring(u.from), tostring(u.to),
        who and (", which " .. who .. " also use" .. (#by == 1 and "s" or "")) or "")
    end
    --! A package can need a newer copy of a library other packages use
    --! (federated slice 3). The operator asked for the package, not for that,
    --! so it is asked, everything in the box itself. --yes agrees; a seat
    --! with no way to ask is refused by the package manager, which says so.
    --! (test_pkg_shared_upgrade.lua)
    local function upgradeQuestion(moving, forName)
      local said = {}
      for _, u in ipairs(moving) do said[#said + 1] = "  " .. upgradeText(u) end
      return "'" .. tostring(forName) .. "' needs a newer copy of what is installed:\n\n"
        .. table.concat(said, "\n")
    end
    --- What goes to the package manager as upgradeShared.
    local function askUpgrades(assumeYes)
      if assumeYes then return true end
      if not (confirmBox or promptInput) then return nil end
      return function(moving, forName)
        local text = upgradeQuestion(moving, forName)
        if confirmBox then
          return confirmBox(text .. "\n\nUpgrade, and install '" .. tostring(forName) .. "'?",
            { title = "Upgrade a shared package?", severity = "install", yes = "Upgrade", no = "Cancel" })
        end
        o(text, T.warning)
        local typed = (promptInput("Upgrade and install? [y/N]: ", 4) or ""):lower()
        return typed == "y" or typed == "yes"
      end
    end
    local function upgradedLines(summary, indent)
      for _, u in ipairs(summary and summary.upgraded or {}) do
        o(indent .. "Upgraded: " .. u.name .. " " .. tostring(u.from) .. " -> " .. tostring(u.to), T.highlight)
        for _, svc in ipairs(pkgMod.serviceStems and pkgMod.serviceStems(u.name) or {}) do
          o(indent .. "  Restart it to run the new code: service restart " .. svc, T.dim)
        end
      end
    end
    --- What the repos' own indexes say about each other. Lines for those that
    --- list an older copy than another one: a mirror nobody updates any more,
    --- which no signature shows.
    local function behindLines(late)
      for i, b in ipairs(late or {}) do
        if i > 8 then o(string.format("...and %d more.", #late - 8), T.dim); break end
        o(string.format("repo '%s' is behind: it has %s %s, and '%s' has %s", tostring(b.repo),
          tostring(b.name), tostring(b.version), tostring(b.newestRepo), tostring(b.newest)), T.warning)
      end
    end
    --! A built-in is looked up before a package, so a package's command with a
    --! built-in's name can never be typed. The install said only "Installed:
    --! backup", and `backup` went on printing the built-in's usage.
    --! (test_package_print.lua)
    local function nameHint(names)
      local okR, reg = pcall(require, "shell.panels.commands")
      if not (okR and type(reg) == "table" and reg.entry) then return end
      for _, n in ipairs(names or {}) do
        local m = pkgMod.info and pkgMod.info(n)
        local cmds = type(m) == "table" and type(m.commands) == "table" and m.commands or {}
        local clash = {}
        for c in pairs(cmds) do
          -- `tape` is the way to the tape package, not in its way.
          if type(c) == "string" and reg.entry(c) and (reg.NEEDS or {})[c] ~= "module:" .. n then
            clash[#clash + 1] = c
          end
        end
        table.sort(clash)
        for _, c in ipairs(clash) do
          o(string.format("  '%s' is a built-in's name, so typing it runs the built-in.",
            c), T.warning or T.fg)
        end
      end
    end
    local function installedNames()
      local set = {}
      for _, e in ipairs((pkgMod.list and pkgMod.list()) or {}) do
        local n = type(e) == "table" and e.name or e
        if type(n) == "string" then set[n] = true end
      end
      return set
    end

    --! What `pkg search <term>` matches on. The term used to be dropped, so
    --! searching for one package answered with every package there was.
    local function searchHit(e, term)
      local hay = ((e.name or "") .. " " .. (e.description or "") .. " "
        .. (e.category or "")):lower()
      return hay:find(term:lower(), 1, true) ~= nil
    end

    --! A `--` word a verb does not know is refused, and nothing happens.
    --! They used to be dropped without a word, which is how
    --! --allow-unsigned -- named in the signature gate's own refusal --
    --! went unparsed by every verb, and why `pkg install x --dry-rn`
    --! installed x for real. Refused rather than warned past, because the
    --! flags these verbs take all change what happens: guessing past a
    --! misspelt one does the thing the operator was trying to prevent.
    --! `known` maps each option to true, or to "value" when the next word
    --! is its argument (--key). Returns true when it refused.
    --! (test_pkg_flags.lua)
    local function unknownOption(known, usage)
      local i = 2
      while i <= #args do
        local a = tostring(args[i])
        if known[a] == "value" then
          i = i + 1                                  -- skip its argument
        elseif a:sub(1, 2) == "--" and not known[a] then
          o(string.format("pkg %s: unknown option '%s' -- nothing was done.", tostring(sub), a),
            T.error)
          o("Options: " .. usage, T.dim)
          return true
        end
        i = i + 1
      end
      return false
    end

    if not sub or sub == "list" then
      local list = pkgMod.list()
      if #list == 0 then o("No packages installed.", T.dim); return end
      o(string.format(" %-24s %-10s %s", "name", "version", "kind"), T.title)
      for _, m in ipairs(list) do
        o(string.format(" %-24s %-10s %s%s",
          m.name:sub(1, 24),
          (m.version or "?"):sub(1, 10),
          m.kind or "?", m.enabled == false and "  (disabled)" or ""),
          m.enabled == false and T.dim or T.fg)
      end

    elseif sub == "search" or sub == "available" then
      --! Search the CONFIGURED REPOS too, not just local disks. Without
      --! this, a machine with a working repo and an internet card
      --! answered "no packages available" -- so the only way to find
      --! something was to already know its name, which is not searching.
      local list = pkgMod.listAllAvailable({ includeRemote = true })
      if #list == 0 then
        o("No packages available.", T.dim)
        o("Looked on disk under /usr/repo, /var/repo and /mnt/*", T.dim)
        local repos = pkgMod.repos and pkgMod.repos() or {}
        if #repos == 0 then
          o("No remote repos are configured — add one with:", T.dim)
          o("  pkg repo add <name> <https://host/path>", T.dim)
        else
          -- Repos exist but produced nothing: almost always no card, or
          -- no route. Say which, rather than leaving a bare empty list.
          o(#repos .. " remote repo(s) configured but none answered.", T.dim)
          o("That usually means no internet card, or the host is", T.dim)
          o("unreachable. `pkg repo list` shows what is configured.", T.dim)
        end
        return
      end
      local term = args[2]
      if term then
        local hits = {}
        for _, e in ipairs(list) do
          if searchHit(e, term) then hits[#hits + 1] = e end
        end
        if #hits == 0 then
          o("Nothing available matches '" .. term .. "'. `pkg search` lists everything.", T.dim)
          return
        end
        list = hits
      end
      -- Group the listing by category so `pkg search` reads the same way
      -- the picker does. listAllAvailable comes name-sorted; bucket it.
      table.sort(list, function(a, b)
        if (a.category or "misc") ~= (b.category or "misc") then
          return (a.category or "misc") < (b.category or "misc")
        end
        return (a.name or "") < (b.name or "")
      end)
      o(string.format(" %-20s %-10s %s", "name", "version", "source"), T.title)
      local lastCat = nil
      for _, e in ipairs(list) do
        local cat = e.category or "misc"
        if cat ~= lastCat then lastCat = cat; o("  [" .. cat .. "]", T.dim) end
        --! Remote entries have no root -- they are not anywhere yet.
        --! Name the repo instead, so the source column always answers
        --! "where would this come from" rather than showing "?".
        local src = e.remote and ("repo:" .. tostring(e.repo or "?"))
          or tostring(e.root or "?")
        o(string.format(" %-20s %-10s %s",
          (e.name or "?"):sub(1, 20),
          (e.version or "?"):sub(1, 10),
          src), T.fg)
      end

    -- ── Publisher signatures ───────────────────────────────────────
    -- The trust store answers "whose packages does this machine accept".
    -- Everything that CHANGES it goes through pkgMod, which owns the
    -- admin gate; this branch is presentation.
    elseif sub == "trust" then
      local act = (args[2] or "list"):lower()
      if act == "list" then
        local keys = pkgMod.trustList()
        if #keys == 0 then
          o("No publisher keys are trusted on this machine.", T.dim)
          o("Every package therefore reads as unsigned or as signed-by-an-", T.dim)
          o("unknown-key, and your admin privilege is the only gate.", T.dim)
          o("Add one:  pkg trust add <name> <64-hex-key>", T.dim)
        else
          --! The name column fits the longest label (pkgsign allows 48),
          --! because `pkg trust remove` needs it whole: it was cut at 16, so
          --! a longer label listed as a name the remove refused.
          local w = 16
          for _, k in ipairs(keys) do w = math.max(w, #k.label) end
          local row = " %-" .. w .. "s %s"
          o(string.format(row, "name", "fingerprint"), T.title)
          for _, k in ipairs(keys) do
            o(string.format(row, k.label, k.fingerprint), T.fg)
          end
          o("", T.dim)
          o("Compare a fingerprint with the publisher over a channel that is", T.dim)
          o("NOT the disk it came on. A key that arrives with the package it", T.dim)
          o("signs proves nothing at all.", T.dim)
        end
        o(string.format("Unsigned packages are currently %s.",
          pkgMod.trustRequired() and "REFUSED" or "allowed (admin gate only)"),
          pkgMod.trustRequired() and T.highlight or T.dim)
        o("From repos nobody configured: " .. DISCOVERED_SAYS[pkgMod.discoveredPolicy()]
          .. "  (pkg trust discovered)", T.dim)

      elseif act == "discovered" then
        local val = (args[3] or ""):lower()
        if val == "" then
          o("From repos nobody configured: " .. DISCOVERED_SAYS[pkgMod.discoveredPolicy()], T.fg)
          o("Usage: pkg trust discovered tofu|trusted|off", T.dim)
          return
        end
        if not DISCOVERED_SAYS[val] then
          o("Usage: pkg trust discovered tofu|trusted|off", T.dim)
          o("  tofu     " .. DISCOVERED_SAYS.tofu, T.dim)
          o("  trusted  " .. DISCOVERED_SAYS.trusted, T.dim)
          o("  off      " .. DISCOVERED_SAYS.off, T.dim)
          return
        end
        local ok2, err = pkgMod.trustDiscovered(val, { session = helpers.sessionOf(S) })
        if not ok2 then o("Refused: " .. tostring(err), T.error); return end
        o("From repos nobody configured: " .. DISCOVERED_SAYS[val], T.highlight)

      elseif act == "add" then
        if not (args[3] and args[4]) then
          o("Usage: pkg trust add <name> <64-hex-public-key>", T.dim)
          o("<name> is YOUR label for the publisher — it is how you will", T.dim)
          o("refer to them locally, and has nothing to do with whatever", T.dim)
          o("name their disk claims.", T.dim)
          return
        end
        --! helpers.sessionOf(S), not S.session -- the latter does not
        --! exist, so these passed nil and worked only because the
        --! kernel fell back to the module-global current session.
        --! That fallback is exactly what other paths disable once
        --! boot completes, and on a multi-seat machine it attributes
        --! one seat's action to whatever the global happens to hold.
        local ok2, err = pkgMod.trustAdd(args[3], args[4], { session = helpers.sessionOf(S) })
        if not ok2 then o("Refused: " .. tostring(err), T.error); return end
        o("Trusted '" .. args[3] .. "'.", T.highlight)
        o("Packages signed by this key will now install without a fresh", T.dim)
        o("judgement call. That is the point, and the cost.", T.dim)

      elseif act == "remove" or act == "rm" then
        if not args[3] then o("Usage: pkg trust remove <name>", T.dim); return end
        local ok2, err = pkgMod.trustRemove(args[3], { session = helpers.sessionOf(S) })
        if not ok2 then o("Refused: " .. tostring(err), T.error); return end
        o("Removed '" .. args[3] .. "'. Already-installed packages are", T.highlight)
        o("unaffected — this changes what will be accepted from now on.", T.dim)

      elseif act == "require" then
        local val = (args[3] or ""):lower()
        if val ~= "on" and val ~= "off" then
          o("Usage: pkg trust require on|off", T.dim)
          o("`on` refuses unsigned packages outright. Consider what is on", T.dim)
          o("your Optional Utilities disks before turning it on.", T.dim)
          return
        end
        local ok2, err = pkgMod.trustRequire(val == "on", { session = helpers.sessionOf(S) })
        if not ok2 then o("Refused: " .. tostring(err), T.error); return end
        o("Unsigned packages are now " .. (val == "on" and "REFUSED." or "allowed."), T.highlight)

      elseif act == "key" then
        -- Print the public key a passphrase signs as, WITHOUT signing
        -- anything: a publisher needs to hand out their key before they
        -- have a package to hand out with it.
        --
        -- #SEC — the ARGUMENT is the publisher label, which is public and
        -- belongs on the command line. The passphrase is read masked,
        -- like `pkg sign`. It used to be argv, where it sat in plain
        -- S.cmdHistory for anyone at this seat to recall with Up-arrow,
        -- and was echoed across the screen as it was typed.
        if not args[3] then
          o("Usage: pkg trust key <publisher-label>", T.dim)
          o("Prints the public key you sign as under that label, and asks", T.dim)
          o("for the passphrase without echoing it. Publish the key; never", T.dim)
          o("the passphrase. The label is part of the key: the same", T.dim)
          o("passphrase under a different label is a different identity.", T.dim)
          return
        end
        if args[4] then
          -- Almost certainly the old form, `pkg trust key <passphrase>`
          -- with a passphrase containing a space. Refuse rather than
          -- guess: deriving from the wrong string prints a key that is
          -- not theirs, and they would publish it.
          o("Too many arguments. Only the publisher label goes here — the", T.error)
          o("passphrase is asked for separately, and must never be typed", T.dim)
          o("on the command line where it is echoed and recalled.", T.dim)
          return
        end
        if not promptInput then
          o("This needs an interactive prompt for the passphrase.", T.error)
          return
        end
        local pass = promptInput("Signing passphrase: ", 96, true)
        if not pass or pass == "" then o("Aborted.", T.dim); return end
        local key, err = pkgMod.signingKey(pass, args[3])
        if not key then o(tostring(err), T.error); return end
        o(key, T.highlight)
        local okS, ps = pcall(require, "kernel.pkgsign")
        if okS and ps then
          o("fingerprint " .. ps.fingerprint(key), T.dim)
          o("signing as '" .. tostring(ps.normalizeLabel(args[3])) .. "'", T.dim)
        end

      else
        o("Usage: pkg trust [list|add|remove|require|key] ...", T.dim)
      end

    elseif sub == "verify-sig" or sub == "checksig" then
      if not args[2] then
        o("Usage: pkg verify-sig <directory>", T.dim)
        o("Says who signed a package WITHOUT installing it.", T.dim)
        return
      end
      local verdict, mOrErr = pkgMod.checkSignature(rp(args[2]))
      if not verdict then o(tostring(mOrErr), T.error); return end
      o("Package: " .. tostring(mOrErr and mOrErr.name or "?"), T.title)
      local okS, ps = pcall(require, "kernel.pkgsign")
      if okS and ps then
        for _, line in ipairs(ps.describe(verdict)) do
          o(line, verdict.state == "trusted" and T.highlight
            or (verdict.state == "invalid" and T.error or T.warning))
        end
      end

    elseif sub == "sign" then
      if not args[2] then
        o("Usage: pkg sign <directory> --as <publisher-name>", T.dim)
        o("Signs the package's manifest with a key derived from a", T.dim)
        o("passphrase you will be asked for. The signature covers the", T.dim)
        o("MANIFEST, which covers the file hashes, which cover the files —", T.dim)
        o("so sign AFTER the hashes are final, not before.", T.dim)
        return
      end
      local signerName
      for i = 3, #args do
        if args[i] == "--as" then signerName = args[i + 1] end
      end
      -- #SEC — `--as` is REQUIRED because it salts the key. It used to be
      -- optional decoration recorded in the signature; omitting it now
      -- would derive a different key from the same passphrase, so a
      -- publisher who forgot the flag once would sign as a second,
      -- untrusted identity and have no way to tell from the output.
      if not signerName or signerName == "" then
        o("Usage: pkg sign <directory> --as <publisher-name>", T.error)
        o("--as is required: the label salts your signing key, so the same", T.dim)
        o("passphrase under a different label is a different identity.", T.dim)
        o("Use the same label every time — it is part of who you are.", T.dim)
        return
      end
      -- The passphrase is read MASKED (promptInput's third argument) and
      -- passed straight through: never written to disk, never logged,
      -- never taken from the command line — an argv passphrase would end
      -- up in shell history, which is a file.
      if not promptInput then
        o("Signing needs an interactive prompt for the passphrase.", T.error)
        return
      end
      local pass = promptInput("Signing passphrase: ", 96, true)
      if not pass or pass == "" then
        local okK2, psK = pcall(require, "kernel.pkgsign")
        o(string.format("Aborted. A signing passphrase is required (%d+ characters).",
          okK2 and psK and psK.KDF_MIN_PASS or 20), T.dim)
        o("It IS the private key — the same passphrase always produces the", T.dim)
        o("same key, on any machine, so make it long and keep it.", T.dim)
        return
      end
      local key, sigPathOrErr = pkgMod.signPackage(rp(args[2]), pass,
        { session = helpers.sessionOf(S), signer = signerName })
      if not key then o("Signing failed: " .. tostring(sigPathOrErr), T.error); return end
      o("Signed. Wrote " .. tostring(sigPathOrErr), T.highlight)
      o("public key " .. key, T.fg)
      local okS2, ps2 = pcall(require, "kernel.pkgsign")
      if okS2 and ps2 then o("fingerprint " .. ps2.fingerprint(key), T.dim) end

    -- ── Remote repositories (internet card) ────────────────────────
    elseif sub == "repo" or sub == "repos" then
      local act = (args[2] or "list"):lower()
      if act == "list" then
        local list = pkgMod.repos()
        if #list == 0 then
          o("No remote repositories configured.", T.dim)
          o("Add one:  pkg repo add <name> <https://host/path>", T.dim)
          o("The URL is the directory holding the repo's programs.cfg.", T.dim)
        else
          -- Whole names (a repo name may be 32), as in `pkg trust list`:
          -- `pkg repo remove` takes the name it lists.
          local w = 14
          for _, r in ipairs(list) do w = math.max(w, #r.name) end
          local row = " %-" .. w .. "s %s"
          o(string.format(row, "name", "url"), T.title)
          for _, r in ipairs(list) do
            o(string.format(row, r.name, r.url), T.fg)
            if r.description then o(string.rep(" ", w + 2) .. r.description, T.dim) end
          end
          o("", T.dim)
          o("This list is the allowlist: what these serve installs like a disk.", T.dim)
        end
        -- What installed packages named. Shown apart, and said plainly,
        -- because "known" must never read as "configured".
        local known = pkgMod.knownRepos()
        if #known > 0 then
          o("", T.dim)
          o("Known (named by installed packages; not trusted):", T.title)
          for i, k in ipairs(known) do
            o(string.format(" %2d %s", i, k.url), T.fg)
            if #k.from > 0 then o("      from " .. table.concat(k.from, ", "), T.dim) end
          end
          o("Read only for what configured repos lack (pkg trust", T.dim)
          o("discovered). Forget:  pkg repo forget <number|url|all>", T.dim)
        end
      elseif act == "add" then
        if not args[3] or not args[4] then
          o("Usage: pkg repo add <name> <url> [description]", T.dim)
          o("  url = the directory containing programs.cfg", T.dim)
          return
        end
        local desc = #args >= 5 and table.concat(args, " ", 5) or nil
        local ok2, err2 = pkgMod.addRepo(args[3], args[4], desc, { session = helpers.sessionOf(S) })
        if ok2 then
          o("Repo '" .. args[3] .. "' added.", T.highlight)
          o("It is now an accepted source of executable code for this", T.warning)
          o("machine. 'pkg repo remove " .. args[3] .. "' undoes that.", T.warning)
        else o(tostring(err2), T.error) end
      elseif act == "remove" or act == "rm" then
        if not args[3] then o("Usage: pkg repo remove <name>", T.dim); return end
        local ok2, err2 = pkgMod.removeRepo(args[3], { session = helpers.sessionOf(S) })
        if ok2 then o("Repo '" .. args[3] .. "' removed.", T.highlight)
        else o(tostring(err2), T.error) end
      elseif act == "forget" then
        if not args[3] then o("Usage: pkg repo forget <number|url|all>", T.dim); return end
        local ok2, n = pkgMod.forgetRepo(args[3], { session = helpers.sessionOf(S) })
        if ok2 then o(("Forgot %d known repo(s)."):format(n or 0), T.highlight)
        else o(tostring(n), T.error) end
      else
        o("Usage: pkg repo [list|add <name> <url>|remove <name>|forget <n|url|all>]", T.dim)
      end

    elseif sub == "remote" then
      -- What the configured repos have to offer.
      local inetOk = _G._TOS and _G._TOS.internet
      if inetOk and not inetOk.available() then
        o(inetOk.status().reason or "internet is not available", T.warning)
        o("'internet' shows the details.", T.dim)
        return
      end
      o("Contacting configured repositories...", T.dim)
      local list = pkgMod.searchRemote({ refresh = args[2] == "--refresh" })
      if #list == 0 then
        o("Nothing available. Check 'pkg repo list'.", T.dim); return
      end
      o(string.format(" %-22s %-10s %s", "name", "version", "repo"), T.title)
      for _, e in ipairs(list) do
        o(string.format(" %-22s %-10s %s",
          (e.name or "?"):sub(1, 22), (e.version or "-"):sub(1, 10),
          tostring(e.repo)), T.fg)
        if e.description then o("   " .. tostring(e.description):sub(1, 60), T.dim) end
      end
      o("", T.dim)
      o("Install one with:  pkg fetch <name>", T.dim)

    elseif sub == "fetch" then
      if unknownOption({ ["--allow-unverified"] = true, ["--allow-unsigned"] = true, ["--yes"] = true },
          "--yes/-y --allow-unverified --allow-unsigned") then return end
      -- Options go anywhere, as they do for install: the name is the first
      -- word that is not one. (It was args[2], so `pkg fetch
      -- --allow-unsigned x` tried to fetch a package called
      -- "--allow-unsigned".)
      local name, allow, allowUnsigned, assumeYes = nil, false, false, false
      for i = 2, #args do
        local a = tostring(args[i])
        if a == "--allow-unverified" then allow = true
        elseif a == "--allow-unsigned" then allowUnsigned = true
        elseif a == "--yes" or a == "-y" then assumeYes = true
        elseif not name then name = a end
      end
      if not name then
        o("Usage: pkg fetch <name> [--yes] [--allow-unverified] [--allow-unsigned]", T.dim)
        o("Downloads from a configured repo, then installs it.", T.dim)
        return
      end
      o("Fetching '" .. name .. "'...", T.dim)
      -- Trust on first use (pkg trust discovered tofu): a package found only
      -- in a repo nobody configured, signed by a key this machine does not
      -- know.
      --! #SEC The fingerprint goes IN the confirmation box: the panels shell
      --! draws a command's output only when it ends, so an o() line above the
      --! question was not on screen when the admin answered it.
      local function confirmKey(info)
        if not (confirmTyped and promptInput) then return nil end
        local msg = "'" .. tostring(info.name) .. "' is only in a repo this machine was not "
          .. "configured with:\n  " .. tostring(info.repo) .. "\n"
          .. (info.by and (tostring(info.by) .. " requires it.\n") or "")
          .. "\nIts signature is valid, but its key is not trusted here:\n  key "
          .. tostring(info.fingerprint) .. "\n"
          .. (info.signer and ('It calls its publisher "' .. tostring(info.signer)
               .. '" -- its own word, not proof.\n') or "")
          .. "\nCompare the fingerprint with the publisher somewhere that is NOT this repo. "
          .. "Trusted, anything signed with this key installs from now on."
        if not confirmTyped(msg, "trust", { title = "A new publisher key", style = "warning",
            yes = "Trust", no = "Refuse" }) then
          o("Refused the key " .. tostring(info.fingerprint) .. " for '" .. tostring(info.name) .. "'.", T.dim)
          return nil
        end
        local label = promptInput("Name this publisher (Enter refuses): ", 48)
        if label and label ~= "" then
          o("Trusted the key " .. tostring(info.fingerprint) .. " as '" .. label .. "' (from "
            .. tostring(info.repo) .. ").", T.highlight)
        end
        return label
      end
      local ok2, res = pkgMod.installRemote(name, {
        session = helpers.sessionOf(S), allowUnverified = allow,
        allowUnsigned = allowUnsigned, confirmKey = confirmKey,
        upgradeShared = askUpgrades(assumeYes),
      })
      if ok2 then
        local from = res and res.discovered
          and (tostring(res.discovered) .. ", a repo nobody configured")
          or ("repo '" .. tostring(res and res.repo) .. "'")
        o(string.format("Installed '%s' from %s (%d files, %d bytes).",
          name, from, (res and res.files) or 0, (res and res.bytes) or 0), T.highlight)
        local deps = res and res.dependencies
        if type(deps) == "table" and #deps > 0 then
          o("  ...and what it requires: " .. table.concat(deps, ", "), T.highlight)
        end
        upgradedLines(res, "  ")
        behindLines(res and res.behind)
      else
        o(tostring(res), T.error)
        -- The single most likely refusal, and the one worth explaining
        -- rather than leaving as a bare error string.
        --! It looked for the word "hash", so a damaged or altered file
        --! ("hash mismatch") was explained as a repo with no hashes, and the
        --! operator told how to go past the check. (test_pkg_mirrors.lua)
        if tostring(res):find("E-607", 1, true) then
          o("", T.dim)
          o("That repo ships no file hashes, so TOS cannot check what it", T.dim)
          o("sent. Re-run with --allow-unverified if you trust it.", T.dim)
        end
      end

    elseif sub == "outdated" or sub == "updates" then
      local list, late = pkgMod.outdated()
      if #list == 0 then
        o("Everything is up to date, against what's mounted and the repos you added.", T.highlight)
        behindLines(late)
        o("Insert another disk and re-run to check against it too.", T.dim)
        return
      end
      o(string.format(" %-20s %-10s %-10s %s", "name", "installed", "available", "from"), T.title)
      for _, u in ipairs(list) do
        o(string.format(" %-20s %-10s %-10s %s", u.name:sub(1, 20),
          tostring(u.from):sub(1, 10), tostring(u.to):sub(1, 10),
          u.remote and ("repo " .. tostring(u.repo)) or tostring(u.root or "?")), T.fg)
      end
      behindLines(late)
      o("", T.dim)
      o("pkg upgrade <name>   or   pkg upgrade --all", T.dim)

    elseif sub == "upgrade" then
      if unknownOption({ ["--all"] = true, ["--yes"] = true, ["--force"] = true,
          ["--dry-run"] = true, ["--dryrun"] = true,
          ["--allow-unverified"] = true, ["--allow-unsigned"] = true },
          "--all --yes/-y --force --dry-run --allow-unverified --allow-unsigned") then
        return
      end
      local wantAll, assumeYes, force, dryRun = false, false, false, false
      -- The two gate overrides, because an upgrade runs both gates and its
      -- refusals name both flags.
      local allowUnverified, allowUnsigned = false, false
      local names = {}
      for i = 2, #args do
        local a = tostring(args[i])
        if a == "--all" then wantAll = true
        elseif a == "--yes" or a == "-y" then assumeYes = true
        elseif a == "--force" then force = true
        elseif a == "--dry-run" or a == "--dryrun" then dryRun = true
        elseif a == "--allow-unverified" then allowUnverified = true
        elseif a == "--allow-unsigned" then allowUnsigned = true
        elseif a:sub(1, 2) ~= "--" then names[#names + 1] = a end
      end

      local todo = {}
      if wantAll then
        for _, u in ipairs(pkgMod.outdated()) do todo[#todo + 1] = u end
      elseif #names > 0 then
        -- Named packages are upgraded even when `outdated` didn't list
        -- them, so `--force` can still drive a re-install or a downgrade.
        local avail = {}
        for _, u in ipairs(pkgMod.outdated()) do avail[u.name] = u end
        for _, n in ipairs(names) do
          todo[#todo + 1] = avail[n] or { name = n, from = "?", to = "?" }
        end
      else
        o("Usage: pkg upgrade <name>… | --all [--yes] [--force] [--dry-run]", T.dim)
        o("                   [--allow-unverified] [--allow-unsigned]", T.dim)
        o("       pkg outdated   shows what has a newer version available", T.dim)
        return
      end

      if #todo == 0 then
        o("Nothing to upgrade.", T.highlight); return
      end
      if dryRun then
        o(string.format("Would upgrade %d package(s):", #todo), T.title)
        for _, u in ipairs(todo) do
          o(string.format("  %-20s %s -> %s", u.name, tostring(u.from), tostring(u.to)), T.fg)
        end
        o("(--dry-run: nothing was changed)", T.dim)
        return
      end
      -- An upgrade REPLACES running code, so --all is not enough by itself.
      --! It is asked where there is somebody to ask. It only said to add
      --! --yes, and "Bring the add-ons up to date" on the Actions page, which
      --! runs this line, never upgraded anything. (test_pkg_shared_upgrade.lua)
      if wantAll and not assumeYes then
        local title = string.format("Upgrade %d package(s)?", #todo)
        local most = confirmBox and math.min(8, math.max(3, (S.H or 25) - 10)) or #todo
        local said = {}
        for i, u in ipairs(todo) do
          if i > most then said[#said + 1] = "  and " .. (#todo - most) .. " more"; break end
          said[#said + 1] = "  " .. upgradeText(u)
        end
        local yes
        if confirmBox then
          yes = confirmBox(table.concat(said, "\n"),
            { title = title, severity = "install", yes = "Upgrade", no = "Cancel" })
        else
          o(string.format("--all would upgrade %d package(s):", #todo), T.warning)
          for _, line in ipairs(said) do o(line, T.fg) end
          if not promptInput then o("Add --yes to proceed.", T.dim); return end
          local typed = (promptInput("Upgrade them? [y/N]: ", 4) or ""):lower()
          yes = typed == "y" or typed == "yes"
        end
        if not yes then o("Nothing was changed.", T.dim); return end
      end

      local okN, failN = 0, 0
      --! They come sorted by name, so one that needs another's new version
      --! ("app" and "lib") was tried first and refused, and stayed behind
      --! until the command was typed again. A refusal waits for the next
      --! round now, and there is one as long as something went in.
      --! (test_pkg_shared_upgrade.lua)
      local refused, before, running = {}, 0, {}
      local function upgradeOne(u)
        local how = u.remote and pkgMod.upgradeRemote or pkgMod.upgrade
        local ok2, res = how(u.name,
          { session = helpers.sessionOf(S), force = force,
            allowUnverified = allowUnverified, allowUnsigned = allowUnsigned })
        if ok2 then
          okN = okN + 1
          o(string.format("  %-20s %s -> %s", u.name, tostring(res.from), tostring(res.to)),
            T.highlight)
          if res.dropped and #res.dropped > 0 then
            o(string.format("      %d file(s) no longer shipped, removed", #res.dropped), T.dim)
          end
          if res.enabled == false then
            o("      (was disabled; left disabled)", T.dim)
          end
          for _, svc in ipairs(res.running or {}) do running[#running + 1] = svc end
          for _, s in ipairs(res.kept or {}) do
            o("      kept your " .. s.path .. (s.new and "; this version's default is " .. s.new or ""), T.fg)
          end
          for _, s in ipairs(res.settings or {}) do
            o("      no longer uses " .. s.path .. ", which you had changed. It is now " .. s.now, T.fg)
          end
        elseif tostring(res):find("refusing to upgrade", 1, true) then
          u.why = res
          refused[#refused + 1] = u
        else
          failN = failN + 1
          o(string.format("  %-20s FAILED: %s", u.name, tostring(res)), T.error)
        end
      end
      repeat
        before, refused = okN, {}
        for _, u in ipairs(todo) do upgradeOne(u) end
        todo = refused
      until okN == before or #todo == 0
      for _, u in ipairs(todo) do
        failN = failN + 1
        o(string.format("  %-20s FAILED: %s", u.name, tostring(u.why)), T.error)
      end
      o(string.format("%d upgraded, %d failed.", okN, failN),
        failN > 0 and T.warning or T.highlight)
      if #running > 0 then
        o("Still running the old version, until you restart " .. (#running > 1 and "them:" or "it:"), T.warning)
        for _, svc in ipairs(running) do o("  service restart " .. svc, T.fg) end
      end

    elseif sub == "audit" then
      --! Root runs one package with every auditable capability and reads
      --! what it used that it never declared (kernel/sandbox.lua, buildAudit).
      --! It ends at reboot. Reading the report is an admin's, like the rest.
      local name, onoff = args[2], args[3]
      if not name then
        local list = pkgMod.audited and pkgMod.audited() or {}
        if #list == 0 then o("No package is under audit.", T.fg)
        else o("Under audit until reboot: " .. table.concat(list, ", "), T.warning) end
        o("Usage: pkg audit <name> on|off   (root)   pkg audit <name>   (the report)", T.dim)
        return
      end
      if onoff == "on" or onoff == "off" then
        local ok2, err2 = pkgMod.audit(name, onoff == "on", { session = helpers.sessionOf(S) })
        if not ok2 then o(tostring(err2), T.error); return end
        if onoff == "on" then
          o(name .. " runs with every auditable capability until reboot.", T.warning)
          o("Use it, then read what it needed: pkg audit " .. name, T.dim)
          o("Not seen this way: the peripheral capabilities and ipc.", T.dim)
        else
          o(name .. " runs with what it declared again.", T.highlight)
        end
        return
      end
      if onoff then o("Usage: pkg audit <name> on|off", T.dim); return end
      local rep = pkgMod.auditReport and pkgMod.auditReport(name)
      if not rep then o(name .. " is not under audit. Root: pkg audit " .. name .. " on", T.dim); return end
      if #rep == 0 then
        o(name .. " has used nothing it did not declare, so far.", T.highlight)
        return
      end
      o(string.format(" %-12s %-34s %s", "needs", "used", "times"), T.title)
      local caps = {}
      for _, r in ipairs(rep) do
        o(string.format(" %-12s %-34s %d", r.cap, r.name:sub(1, 34), r.count), T.fg)
        caps[r.cap] = true
      end
      local names = {}
      for c in pairs(caps) do names[#names + 1] = c end
      table.sort(names)
      o("To grant them, the manifest would declare: " .. table.concat(names, ", "), T.dim)

    elseif sub == "info" then
      if not args[2] then o("Usage: pkg info <name>", T.dim); return end
      local m = pkgMod.info(args[2])
      if not m then o("Not installed: " .. args[2], T.error); return end
      o(string.format(" name:        %s", m.name), T.title)
      o(string.format(" version:     %s", m.version or "?"), T.fg)
      o(string.format(" kind:        %s", m.kind or "?"), T.fg)
      local outside = pkgMod.outsideSandbox and pkgMod.outsideSandbox(m)
      if outside then o(" runs:        outside the sandbox: " .. tostring(outside), T.warning) end
      if m.lua or m.tos then
        o(string.format(" needs:       %s%s%s", m.lua and ("Lua " .. m.lua .. "+") or "",
          (m.lua and m.tos) and ", " or "", m.tos and ("TOS " .. m.tos) or ""), T.fg)
      end
      if m.category then o(string.format(" category:    %s", m.category), T.fg) end
      if m.description then o(string.format(" description: %s", m.description), T.fg) end
      if m.author then o(string.format(" author:      %s", m.author), T.fg) end
      o(string.format(" status:      %s", pkgMod.isEnabled(m.name) and "enabled" or "disabled"),
        pkgMod.isEnabled(m.name) and T.highlight or T.dim)
      if type(m.commands) == "table" then
        local cnames = {}
        for cn in pairs(m.commands) do cnames[#cnames + 1] = cn end
        if #cnames > 0 then table.sort(cnames); o(" commands:    " .. table.concat(cnames, ", "), T.fg) end
      end
      if m.requires and #m.requires > 0 then
        o(" requires:", T.fg)
        for _, r in ipairs(m.requires) do
          local n, c
          if type(r) == "table" then n, c = r.name, r.version
          else n, c = r:match("^(%S+)%s*(.*)$") end
          o(string.format("   %s %s", n, c or ""), T.dim)
        end
      end
      if m.provides and #m.provides > 0 then
        o(" provides:    " .. table.concat(m.provides, ", "), T.fg)
      end
      if m.recommends and #m.recommends > 0 then
        o(" recommends:  " .. table.concat(m.recommends, ", "), T.dim)
      end
      if m.conflicts and #m.conflicts > 0 then
        o(" conflicts:   " .. table.concat(m.conflicts, ", "), T.warning)
      end
      -- Provenance. A package written for OpenOS runs here on the compat
      -- layer, and if its manifest declared no capabilities it was granted
      -- the compat surface at install time — a real privilege grant the
      -- operator is entitled to SEE rather than infer.
      if m.origin == "openos" then
        o(" origin:      OpenOS/OPPM package (runs on the compat layer)", T.warning)
        if m.capsFromCompat then
          o("              declared no capabilities — granted: "
            .. table.concat(m.capabilities or {}, ", "), T.warning)
        end
      end
      -- Who signed it, recorded at install time from a real verification.
      -- Two separate facts, deliberately shown separately: `signature`
      -- says whether the bytes are attributable to a key, `integrity`
      -- says whether the files matched their declared hashes. A package
      -- can have either without the other and an operator should be able
      -- to see which they have.
      do
        local st = m._sigState or "unsigned"
        if st == "trusted" then
          o(string.format(" signature:   signed by trusted publisher '%s'", tostring(m._sigLabel)), T.highlight)
        elseif st == "unknown" then
          o(" signature:   valid, but the key was not trusted at install time", T.warning)
        else
          o(" signature:   none (unsigned)", T.dim)
        end
        if m._sigKey then
          local okS, ps = pcall(require, "kernel.pkgsign")
          local fp = (okS and ps and ps.fingerprint) and ps.fingerprint(m._sigKey) or m._sigKey:sub(1, 16)
          o("              key " .. fp, T.dim)
        end
        o(string.format(" integrity:   %s", m._unverified
          and "NOT verified (installed with --allow-unverified)"
          or "all files matched their declared hashes"),
          m._unverified and T.warning or T.dim)
      end

    elseif sub == "install" or sub == "install-dir" or sub == "from-floppy" or sub == "fromfloppy" then
      -- One smart verb (v1.4.0): `pkg install` reads what you gave it.
      --   • no argument            → scan mounted media, confirm each
      --                              (the old `from-floppy`)
      --   • a path (has a "/")      → install that directory
      --                              (the old `install-dir`)
      --   • a bare name             → install by name, resolving deps
      -- `install-dir` / `from-floppy` still work as hidden aliases so no
      -- muscle memory or saved menu entry breaks.
      -- #SEC — packages without a full hash set are rejected unless the
      -- operator passes --allow-unverified (runs untrusted code with no
      -- integrity check). Scan for the flag once; `target` skips it.
      --! --allow-unsigned is the other gate's override: with `pkg trust
      --! require on`, an unsigned (or untrusted-key) package is refused and
      --! the refusal says to use it. It used to be dropped here like any
      --! unknown `--` word, so following that advice got the same refusal
      --! again. Every mode below passes BOTH flags on, the picker and the
      --! media scan included. (test_pkg_flags.lua)
      --
      -- AUTOMATION FLAGS. The picker is for a person at a keyboard; a
      -- startup script, a `bg` job or a cluster provisioning step needs to
      -- install without one, and needs to be able to find out what WOULD
      -- happen first. All of them are position-independent, and names may
      -- be given in any number:
      --   --all           every package available on inserted media/repos
      --   --yes / -y      never prompt (required by --all, since the
      --                   alternative is a script that hangs on a question
      --                   nobody is there to answer)
      --   --dry-run       print the plan, change nothing
      if unknownOption({ ["--allow-unverified"] = true, ["--allow-unsigned"] = true,
          ["--force"] = true, ["--all"] = true, ["--yes"] = true,
          ["--dry-run"] = true, ["--dryrun"] = true, ["--key"] = "value",
          ["--prompts"] = true, ["--classic"] = true },
          "--all --yes/-y --dry-run --force --allow-unverified --allow-unsigned "
          .. "--key <key> --prompts") then
        return
      end
      local allowUnverified, wantAll, assumeYes, dryRun = false, false, false, false
      -- --force: past another package's files and the plan's contradictions
      -- (MANUAL 7.3). Dropped here too until test_pkg_flags.lua.
      local allowUnsigned, force = false, false
      local names = {}
      for i = 2, #args do
        local a = tostring(args[i])
        if a == "--allow-unverified" then allowUnverified = true
        elseif a == "--allow-unsigned" then allowUnsigned = true
        elseif a == "--force" then force = true
        elseif a == "--all" then wantAll = true
        elseif a == "--yes" or a == "-y" then assumeYes = true
        elseif a == "--dry-run" or a == "--dryrun" then dryRun = true
        elseif a == "--key" then                       -- consumed with its value
        elseif args[i - 1] == "--key" then             -- the value itself
        elseif a:sub(1, 2) ~= "--" then names[#names + 1] = a end
      end
      local target = names[1]
      local function looksLikePath(s)
        return type(s) == "string" and s:find("/", 1, true) ~= nil
      end
      local mode
      if wantAll then mode = "all"
      elseif sub == "install-dir" then mode = "dir"
      elseif sub == "from-floppy" or sub == "fromfloppy" then mode = "floppy"
      elseif not target then mode = "floppy"
      --! Before the path: `pkg install /mnt/d/a /mnt/d/b` installed the first,
      --! said "Installed: a", and never mentioned the second.
      --! (test_package_print.lua)
      elseif #names > 1 then mode = "many"
      elseif looksLikePath(target) then mode = "dir"
      else mode = "name" end

      --! A TIE between copies of a dependency (federated slice 3: equal
      --! trust, version and size, different contents) is the operator's
      --! to answer, so pkg.plan asks this. One box per other copy, each
      --! naming both whole paths in the box itself, since the panels shell
      --! draws o() lines only when the command ends; the first yes wins.
      --! No, Esc, --yes and a seat with no way to ask all keep the
      --! earliest copy, and the install says which copy went in either
      --! way. (test_pkg_winner_order.lua, test_pkg_tie_shell.lua)
      local function chooseCopy(name, dirs)
        if assumeYes or not (confirmBox or promptInput) then return nil end
        for i = 2, #dirs do
          local yes
          if confirmBox then
            yes = confirmBox("Two copies of '" .. tostring(name) .. "' tie: the same "
              .. "trust, version and size, but different contents.\n\nKept:\n  "
              .. tostring(dirs[1]) .. "\nOther:\n  " .. tostring(dirs[i])
              .. "\n\nInstall the other copy instead?",
              { title = "Which copy?", severity = "install", yes = "Use other", no = "Keep" })
          else
            local typed = promptInput("Use " .. tostring(dirs[i]) .. " for " .. tostring(name)
              .. " instead of " .. tostring(dirs[1]) .. "? [y/N]: ", 4) or ""
            yes = typed:lower() == "y" or typed:lower() == "yes"
          end
          if yes then return dirs[i] end
        end
        return dirs[1]
      end
      local function tieLines(ties, indent, planned)
        local tn = {}
        for n in pairs(ties or {}) do tn[#tn + 1] = n end
        table.sort(tn)
        -- One path per line: two /mnt paths and the words between them
        -- overrun 80 columns, and a wrapped path is hard to read back.
        for _, n in ipairs(tn) do
          local t = ties[n]
          o(indent .. "tie: " .. n .. " from " .. tostring(t.chosen)
            .. (t.asked and " (your choice)" or " (the earliest)"), T.dim)
          for _, d in ipairs(t.over or {}) do o(indent .. "     over " .. tostring(d), T.dim) end
        end
        if planned and #tn > 0 then
          o(indent .. "(a real install asks which copy to use; --yes keeps the earliest)", T.dim)
        end
      end

      local upgradeShared = askUpgrades(assumeYes)

      -- Shared driver for the non-interactive modes.
      local function installList(list)
        if #list == 0 then o("Nothing to install.", T.dim); return end
        if dryRun then
          --! Each name gets the plan the install would make: what goes
          --! in, dependencies first, and every contradiction pkg.plan
          --! finds -- the refusal a real install would have hit, said
          --! before anything is changed. (test_pkg_flags.lua)
          o(string.format("Would install %d package(s):", #list), T.title)
          local refused = 0
          for _, n in ipairs(list) do
            local plan, perr
            if pkgMod.planByName then plan, perr = pkgMod.planByName(n) end
            if not plan then
              o("  " .. n, T.fg)
              if perr then
                refused = refused + 1
                o("    would fail: " .. tostring(perr), T.error)
              end
            else
              o("  " .. n, T.fg)
              local steps = {}
              local moves = plan.upgrades or {}
              for _, pn in ipairs(plan.order or {}) do
                steps[#steps + 1] = (pkgMod.info and pkgMod.info(pn) and not moves[pn])
                  and (pn .. " (installed)") or pn
              end
              if #steps > 1 then o("    order: " .. table.concat(steps, ", "), T.dim) end
              for _, pn in ipairs(plan.order or {}) do
                if moves[pn] then o("    upgrades " .. upgradeText(moves[pn], pn), T.warning) end
              end
              tieLines(plan.ties, "    ", true)
              for _, c in ipairs(plan.contradictions or {}) do
                o("    ! " .. tostring(c.text), T.warning)
              end
              if #(plan.contradictions or {}) > 0 then
                if force then
                  o("    --force: would install past " .. #plan.contradictions
                    .. " contradiction(s)", T.warning)
                else
                  refused = refused + 1
                  o("    would be refused (--force overrides)", T.error)
                end
              end
            end
          end
          if refused > 0 then
            o(string.format("%d of %d would not install as things stand.", refused, #list),
              T.warning)
          end
          o("(--dry-run: nothing was changed)", T.dim)
          return
        end
        local okN, failN, hereN = 0, 0, 0
        for _, n in ipairs(list) do
          local how = { session = helpers.sessionOf(S), allowUnverified = allowUnverified,
            allowUnsigned = allowUnsigned, force = force, chooseCopy = chooseCopy,
            upgradeShared = upgradeShared }
          local ok2, summary
          if looksLikePath(n) then
            local before = installedNames()
            ok2, summary = pkgMod.install(rp(n), how)
            if ok2 then
              summary = { installed = {}, skipped = {} }
              for new in pairs(installedNames()) do
                if not before[new] then summary.installed[#summary.installed + 1] = new end
              end
            end
          else
            ok2, summary = pkgMod.installByName(n, how)
          end
          if ok2 and #summary.installed == 0 then
            hereN = hereN + 1
            o(string.format("  %-20s already installed", n), T.dim)
          elseif ok2 then
            okN = okN + 1
            o(string.format("  %-20s installed%s", n,
              (#summary.skipped > 0)
                and (" (deps present: " .. table.concat(summary.skipped, ", ") .. ")")
                or ""), T.highlight)
            tieLines(summary.ties, "    ")
            upgradedLines(summary, "    ")
            serviceHint(summary.installed)
            nameHint(summary.installed)
          else
            failN = failN + 1
            o(string.format("  %-20s FAILED: %s", n, tostring(summary)), T.error)
          end
        end
        o(string.format("%d installed, %s%d failed.", okN,
          hereN > 0 and (hereN .. " already here, ") or "", failN),
          failN > 0 and T.warning or T.highlight)
      end

      --! --dry-run was only ever read by installList, i.e. by --all and by
      --! several names. One name, a path, and the no-argument scan never
      --! looked at it, so `pkg install tetris --dry-run` installed tetris
      --! and `pkg install --dry-run` opened the picker and installed what
      --! was ticked: the one flag whose whole promise is "change nothing".
      --! Every mode stops here now. (test_pkg_flags.lua)
      if dryRun and (mode == "name" or mode == "dir") then
        installList({ target })
        return
      elseif dryRun and mode == "floppy" then
        local list = {}
        for _, e in ipairs(pkgMod.listAllAvailable() or {}) do
          if not (pkgMod.info and pkgMod.info(e.name)) then list[#list + 1] = e.name end
        end
        table.sort(list)
        if #list == 0 then o("Nothing to install.", T.dim); return end
        o(string.format("Would offer %d package(s) to choose from:", #list), T.title)
        for _, n in ipairs(list) do o("  " .. n, T.fg) end
        o("(--dry-run: nothing was changed)", T.dim)
        return
      end

      if mode == "all" then
        -- #SEC — --all installs every package it can see, which on a
        -- machine with unknown media inserted is a lot of third-party code.
        -- Require the explicit --yes so it can never happen from a typo.
        if not (assumeYes or dryRun) then
          o("--all installs EVERY package on every inserted disk and repo.", T.warning)
          o("Add --yes to confirm, or --dry-run to see the list first.", T.dim)
          return
        end
        local list = {}
        for _, e in ipairs(pkgMod.listAllAvailable() or {}) do
          if not (pkgMod.info and pkgMod.info(e.name)) then list[#list + 1] = e.name end
        end
        table.sort(list)
        installList(list)
        return
      elseif mode == "many" then
        installList(names)
        return
      end

      if mode == "name" then
        -- FEAT-14 — pick up an optional --key arg.
        local licenseKey
        for i = 3, #args do
          if args[i] == "--key" and args[i + 1] then licenseKey = args[i + 1] end
        end
        local ok2, summary = pkgMod.installByName(target,
          { licenseKey = licenseKey, session = helpers.sessionOf(S),
            allowUnverified = allowUnverified,    -- #SEC CR-5 + hash gate
            allowUnsigned = allowUnsigned,        -- + signature gate
            force = force, chooseCopy = chooseCopy, upgradeShared = upgradeShared })
        if ok2 then
          if #summary.installed == 0 then
            o("Already installed: " .. table.concat(summary.skipped, ", "), T.dim)
            return
          end
          o(string.format("Installed: %s", table.concat(summary.installed, ", ")), T.highlight)
          tieLines(summary.ties, "  ")
          upgradedLines(summary, "  ")
          serviceHint(summary.installed)
          nameHint(summary.installed)
          if #summary.skipped > 0 then
            o(string.format("Skipped (already present): %s",
              table.concat(summary.skipped, ", ")), T.dim)
          end
        else
          o("Install failed: " .. tostring(summary), T.error)
          memoryHint(summary, o, "Installing packages")
        end

      elseif mode == "dir" then
        if not target then o("Usage: pkg install <dir>", T.dim); return end
        local before = installedNames()
        local ok2, info = pkgMod.install(rp(target),
          { session = helpers.sessionOf(S), allowUnverified = allowUnverified,  -- #SEC CR-5
            allowUnsigned = allowUnsigned, force = force })
        if ok2 then
          -- pkg.install answers with a file count; say WHICH package too.
          local new = {}
          for n in pairs(installedNames()) do if not before[n] then new[#new + 1] = n end end
          table.sort(new)
          info = tostring(info):gsub(" %(unmet requires:.*", "")
          o("Installed: " .. (#new > 0 and (table.concat(new, ", ") .. " (") or "")
            .. info .. (#new > 0 and ")" or ""), T.highlight)
          -- A path is that one package: what it needs is not looked for.
          for _, n in ipairs(new) do
            local met, missing = pkgMod.checkRequires(n)
            local get = { install = {}, upgrade = {} }
            for _, m in ipairs(missing) do
              local t = m:find("(have ", 1, true) and get.upgrade or get.install
              t[#t + 1] = m:match("^%S+")
            end
            if not met then o("  " .. n .. " needs " .. table.concat(missing, ", ") .. ". To get it:", T.warning) end
            for _, verb in ipairs({ "install", "upgrade" }) do
              if get[verb][1] then o("    pkg " .. verb .. " " .. table.concat(get[verb], " "), T.warning) end
            end
          end
          serviceHint(new)
          nameHint(new)
        else
          o("Install failed: " .. tostring(info), T.error)
          memoryHint(info, o, "Installing packages")
        end

      else  -- floppy / no-arg: prefer the full-screen picker, fall back to prompts
        -- Prefer the Optional Utilities TUI picker (the same installer
        -- that ships on the disk) over the sequential y/N prompts —
        -- unless the operator forces the classic path with --prompts, or
        -- the picker can't run (no GPU / load error), in which case we
        -- drop through to installFromFloppy below.
        local forcePrompts = false
        for i = 2, #args do
          if args[i] == "--prompts" or args[i] == "--classic" then forcePrompts = true end
        end
        local ranPicker = false
        if not forcePrompts and pkgMod.runInstaller then
          local okR, why = pkgMod.runInstaller({ session = helpers.sessionOf(S),
            allowUnverified = allowUnverified, allowUnsigned = allowUnsigned,
            force = force, report = true, describeUpgrades = upgradeQuestion })
          if okR then
            ranPicker = true
            -- #FIX (emulator round 7) — DROP THE SHADOW FIRST. The picker
            -- draws through a raw GPU proxy, straight past this seat's
            -- dirty-cell shadow buffer, so the shadow still believes the
            -- old shell screen is on the GPU. drawAll then elides every
            -- cell it thinks is unchanged and the operator is left with a
            -- half-painted shell — observed as a file list of icons with
            -- no filenames or sizes. Same hazard executor.lua already
            -- handles for sandboxed package commands (`foreignDraw`);
            -- `pkg install` is a BUILT-IN, so it never went through that.
            if S.D and S.D.invalidate then pcall(S.D.invalidate) end
            if deps.drawAll then pcall(deps.drawAll) end  -- picker owned the screen
            for _, f in ipairs(type(why) == "table" and why.failed or {}) do
              o("  " .. f.name .. ": " .. f.why, T.error)
            end
          elseif why then
            -- Not fatal: fall back to the prompt scan. Say why once so a
            -- headless/GPU-less operator understands the downgrade.
            o("Menu installer unavailable (" .. tostring(why)
              .. ") — using prompts.", T.dim)
          end
        end
        if ranPicker then return end

        -- Classic path: scan every mount, prompt per package (y/N).
        local ok2, summary = pkgMod.installFromFloppy({
          session = helpers.sessionOf(S),  -- #SEC CR-5
          allowUnverified = allowUnverified,
          allowUnsigned = allowUnsigned,
          force = force,
          confirm = function(name, dir, index, total)
            --! The box wins when there is one, and it is strictly more
            --! informative: the one-line prompt had to name only the
            --! DISK because an over-long path pushed the "[y/N]:"
            --! affordance off an 80-column screen. A wrapped box has
            --! room for the whole path, so the operator can actually see
            --! WHERE a package is coming from before allowing it.
            --!
            --! `redraw = false` keeps the box up across the run instead
            --! of repainting the shell between every question -- a box
            --! that vanishes and reappears reads as a new interruption
            --! each time rather than one sequence.
            if confirmBox then
              local boxOpts = { title = "Install from media", severity = "install",
                yes = "Install", no = "Skip",
                progress = (index and total and total > 1)
                  and { index = index, total = total } or nil }
              --! Set, not `(index < total) and false or nil`: that is
              --! always nil (`x and false or y` is y), so the wrapper put
              --! its full repaint back between EVERY question and the
              --! sequence flickered exactly as the note above says it must
              --! not. (test_andor_lint.lua)
              if index and total and index < total then boxOpts.redraw = false end
              return confirmBox(
                "Install  " .. name .. "?" .. "\n\n" ..
                "From:" .. "\n  " .. dir, boxOpts)
            end
            --! Kept, and not only for old shells: a screen too small for
            --! a framed box, a headless seat, or a GPU-less boot all end
            --! up here. Name the DISK rather than the path for the same
            --! 80-column reason as before.
            if not promptInput then return false end
            local disk = dir:match("^(/mnt/[^/]+)") or dir
            local pos = (index and total and total > 1)
              and string.format(" (%d/%d)", index, total) or ""
            local typed = promptInput("Install " .. name .. " from " .. disk ..
              pos .. "? [y/N]: ", 4) or ""
            return typed:lower() == "y" or typed:lower() == "yes"
          end,
        })
        if ok2 then
          if #summary.installed > 0 then
            o(string.format("Installed from media: %s",
              table.concat(summary.installed, ", ")), T.highlight)
          end
          if #summary.skipped > 0 then
            o(string.format("Skipped: %s", table.concat(summary.skipped, ", ")), T.dim)
          end
          if #summary.installed == 0 and #summary.skipped == 0 then
            o("No packages found on mounted media. Insert a package disk and retry.", T.dim)
          end
        else
          o("Media scan failed: " .. tostring(summary), T.error)
        end
      end

    elseif sub == "license-hash" then
      -- FEAT-14 — helper for package authors. Pass <name> + <key>;
      -- print the 64-hex string they should put in license.keys[].
      if not args[2] or not args[3] then
        o("Usage: pkg license-hash <package-name> <license-key>", T.dim); return
      end
      local h, lhErr = pkgMod.computeLicenseHash(args[2], args[3])
      if h then o(h, T.fg)
      else o("Error: " .. tostring(lhErr), T.error) end

    elseif sub == "uninstall" or sub == "remove" then
      if not args[2] then o("Usage: pkg uninstall <name>", T.dim); return end
      local ok2, info = pkgMod.uninstall(args[2], { session = helpers.sessionOf(S) })  -- #SEC CR-5
      if ok2 then o("Uninstalled: " .. args[2], T.highlight)
      else o("Uninstall failed: " .. tostring(info), T.error); return end
      for _, svc in ipairs(type(info) == "table" and info.running or {}) do
        o("Its service " .. svc .. " would not stop, and runs until the next reboot.", T.warning)
      end
      for _, s in ipairs(type(info) == "table" and info.settings or {}) do
        o("You had changed " .. s.path .. ". It is now " .. s.now .. ".", T.fg)
      end

    elseif sub == "make-disk" or sub == "export-disk" then
      -- In-TOS Optional Utilities builder: assemble installed add-ons into a
      -- pick-and-choose disk (parity with `deploy`, which builds a whole-OS
      -- image). No dev box / TOS-Extras source tree required.
      if not args[2] then
        o("Usage: pkg make-disk <mount> [name ...]", T.dim)
        o("  Builds an Optional Utilities disk from your INSTALLED add-ons so", T.dim)
        o("  you can install them on another TOS machine without a dev box.", T.dim)
        o("  Name args limit the export; omit to include every add-on.", T.dim)
        o("  e.g. pkg make-disk /mnt/floppy", T.dim)
        return
      end
      if not pkgMod.exportDisk then o("This TOS build has no make-disk support.", T.error); return end
      local only = nil
      if args[3] then only = {}; for i = 3, #args do only[#only + 1] = args[i] end end
      local ok2, summary = pkgMod.exportDisk(args[2],
        { only = only, session = helpers.sessionOf(S) })  -- #SEC CR-5
      if ok2 then
        o(string.format("Built add-on disk on %s: %d package(s), %d file(s)",
          summary.target, #summary.packages, summary.files), T.highlight)
        if #summary.packages > 0 then
          o("  " .. table.concat(summary.packages, ", "), T.fg)
        end
        if #summary.problems > 0 then
          o("  Warnings:", T.warning)
          for _, p in ipairs(summary.problems) do o("   ! " .. p, T.warning) end
        end
        -- Not "<target>/install.lua": the picker left the disks when it
        -- moved into the base image, and exportDisk writes none.
        o("On the target machine, insert the disk and run 'pkg install'.", T.dim)
      else
        o("make-disk failed: " .. tostring(summary), T.error)
      end

    elseif sub == "compact" or sub == "expand" then
      --! One archive instead of a file each: OC charges 512 bytes per file, and
      --! with a data card the content shrinks too. Packages under /usr only, so
      --! anything in /etc stays loose. `expand` puts it back.
      if not args[2] then
        o("Usage: pkg " .. sub .. " <name>" .. (sub == "compact" and " | pkg compact --all" or ""), T.dim)
        local P = package.loaded["kernel.pkgfs"]
        if P and #P.list() > 0 then o("Compact now: " .. table.concat(P.list(), ", "), T.dim) end
        return
      end
      local names = { args[2] }
      if sub == "compact" and args[2] == "--all" then
        names = {}
        for _, e in ipairs(pkgMod.list() or {}) do names[#names + 1] = e.name end
      end
      local saved = 0
      for _, n in ipairs(names) do
        local fn = sub == "compact" and pkgMod.compact or pkgMod.expand
        local ok2, r = fn(n, { session = helpers.sessionOf(S) })
        if ok2 and sub == "expand" then
          o("Expanded: " .. n, T.highlight)
        elseif ok2 then
          local kept = r.before - r.after
          saved = saved + kept
          o(string.format("Compact: %s, %d files, %.1f KB -> %.1f KB%s", n, r.files,
            r.before / 1024, r.after / 1024, r.packed and "  (needs this data card to read)" or ""),
            T.highlight)
        else
          o(n .. ": " .. tostring(r), #names > 1 and T.dim or T.error)
        end
      end
      if #names > 1 then o(string.format("Saved %.1f KB.", saved / 1024), T.highlight) end

    elseif sub == "enable" or sub == "disable" then
      -- Folded in from the retired `mod` command (the legacy module manager was
      -- replaced by pkg in v1.3.1): toggle an installed package on/off without
      -- uninstalling it. A disabled package's commands/services stay dormant.
      if not args[2] then o("Usage: pkg " .. sub .. " <name>", T.dim); return end
      local on = (sub == "enable")
      local ok2, err = pkgMod.setEnabled(args[2], on, { session = helpers.sessionOf(S) })  -- #SEC CR-5
      if ok2 then o((on and "Enabled: " or "Disabled: ") .. args[2], T.highlight)
      else o("Failed: " .. tostring(err), T.error); return end
      --! The package byte gates commands only; kernel.rc never reads it.
      --! So `pkg disable mail` left the mail service receiving, and it
      --! started again at the next boot (audit 2026-11-15 A3, Ocelot),
      --! while man pkg says "its commands and its service stop". Disabling
      --! stops each service the package ships and keeps it off at boot;
      --! enabling leaves them off and says how to start them.
      local stems = pkgMod.serviceStems and pkgMod.serviceStems(args[2]) or {}
      local okR, rcMod = true, nil
      if #stems > 0 then okR, rcMod = helpers.requireRoomy(S, "kernel.rc", "pkg") end
      if #stems > 0 and not okR then o(helpers.loadFailure("service", rcMod), T.error); return end
      for _, stem in ipairs(stems) do
        if on then
          local running
          for _, s in ipairs(rcMod.list()) do if s.name == stem then running = s.running end end
          if not running then
            o("Its service " .. stem .. " is off: `service start " .. stem .. "` runs it.", T.dim)
          end
        else
          local okS, errS = rcMod.stop(stem)
          local okB, errB = rcMod.setBootEnabled(stem, false)
          if okS then o("Stopped service " .. stem .. ".", T.dim)
          elseif tostring(errS) ~= "Not running" and tostring(errS):sub(1, 15) ~= "Unknown service" then
            o("Service " .. stem .. " is still running: " .. tostring(errS), T.warning)
          end
          if not okB then o("Service " .. stem .. ": " .. tostring(errB), T.warning) end
        end
      end

    elseif sub == "commands" then
      -- Which shell commands the installed packages currently provide.
      local cmds = pkgMod.commands()
      local names = {}
      for n in pairs(cmds) do names[#names + 1] = n end
      if #names == 0 then o("No commands provided by installed packages.", T.dim); return end
      table.sort(names)
      o("Commands provided by packages:", T.title)
      for _, n in ipairs(names) do o("  " .. n, T.fg) end

    else
      o("Usage: pkg [list | search | info <name> | install [name|dir] | uninstall <name>", T.dim)
      o("           | enable <name> | disable <name> | commands | make-disk <mnt>]", T.dim)
      o("  install: a name installs by name; a path installs that dir; no arg", T.dim)
      o("           scans mounted media. Shortcuts: 'install <name>', 'uninstall <name>'.", T.dim)
      o("  signing: trust [list|add|remove|require|key] · verify-sig <dir> · sign <dir>", T.dim)
    end
  end

  -- #MEM — whatever the subcommand did, the operations half and its signing
  -- modules go back when it is done (kernel.pkg's release says why: one
  -- install held 280 KB for the rest of the boot). The next operation loads
  -- them again. Wrapped here rather than at each return above, so no path
  -- out of the command can keep them.
  do
    local pkgCommand = C.pkg
    C.pkg = function(args, o)
      local r = table.pack(pcall(pkgCommand, args, o))
      local P = package.loaded["kernel.pkg"]
      if type(P) == "table" and type(P.release) == "function" then pcall(P.release) end
      if not r[1] then error(r[2], 0) end
      return table.unpack(r, 2, r.n)
    end
  end

  -- Top-level shortcuts that imply the package manager, so a new operator
  -- can type `install <name>` without knowing the manager is called `pkg`.
  -- They just prepend the subcommand and route through C.pkg (which does
  -- the admin gate + all the work). Registered as aliases of `pkg` so they
  -- collapse onto its help row rather than adding their own.
  C.install = function(args, o)
    local a = { "install" }
    for i = 1, #(args or {}) do a[#a + 1] = args[i] end
    return C.pkg(a, o)
  end
  C.uninstall = function(args, o)
    local a = { "uninstall" }
    for i = 1, #(args or {}) do a[#a + 1] = args[i] end
    return C.pkg(a, o)
  end
end
