-- SPDX-License-Identifier: GPL-3.0-or-later
-- Copyright (C) 2026 Discover! Interactive
-- ╔══════════════════════════════════════════════════════════╗
-- ║  TOS Shell - Commands subfile                            ║
-- ║  Auto-extracted from commands.lua during the v1.3 split  ║
-- ║  to bring per-file size under ~500 lines and enable      ║
-- ║  lazy-loading via the dispatcher.                        ║
-- ║                                                          ║
-- ║  Each subfile exports a single registration function     ║
-- ║  that adds its commands to the shared C table. The       ║
-- ║  dispatcher in commands.lua loads each subfile only on   ║
-- ║  first access to one of its commands.                    ║
-- ╚══════════════════════════════════════════════════════════╝

local computer   = require("computer")
local component  = require("component")
local helpers    = require("shell.panels.helpers")

-- Cooperative slice (#REV multi-seat freeze) for the long silent loops
-- here (deploy-drive file copy, drive check scan). Throttled inside
-- kernel.process; no-op off-box / outside a yieldable process.
local coopYield = function() end
do
  local okP, procMod = pcall(require, "kernel.process")
  if okP and procMod and procMod.yieldCooperative then
    coopYield = procMod.yieldCooperative
  end
end

return function(C, S, deps)
  -- Stable references aliased as locals (avoids per-call S/deps lookup).
  local K, E, P, F, D, U = S.K, S.E, S.P, S.F, S.D, S.U
  local SC, NM            = S.SC, S.NM
  local T                 = S.T
  local tier              = S.tier
  local rp                = deps.rp
  local openViewTab       = deps.openViewTab
  local openEditTab       = deps.openEditTab
  local refreshBrowser    = deps.refreshBrowser
  local canRead           = deps.canRead
  local canWrite          = deps.canWrite
  local canAccess         = deps.canAccess
  local rootOnly          = deps.rootOnly
  local dialog            = deps.dialog
  local adminOnly         = deps.adminOnly
  local makeProgramEnv    = deps.makeProgramEnv
  local fmtSz             = helpers.fmtSz
  local expandBuf         = function(buf) return helpers.expandBuf(S, buf) end
  local promptInput       = deps.promptInput
  --! Framed yes/no box; text mode falls back to a [y/N] line.
  --! Both default to no. See dialogs.M.confirm -- the SAFE
  --! choice is the first button, so a click-through cancels.
  local confirmBox        = deps.confirm
  --! The same box, where yes means typing the word: for `strip`, which
  --! deletes part of the base image.
  local confirmTyped      = deps.confirmTyped

  --! What a raw drive holds, said BEFORE it is erased: an OSDI table and a
  --! blank drive are different decisions, and "not a TBFS volume" was all
  --! TOS could say. Read-only (shell/panels/diskprobe.lua), loaded only
  --! when a drive is about to be named. A TBFS volume is named from its own
  --! stats when blockfs can read them. Returns the phrase, or nil.
  --! (test_diskprobe.lua)
  local function driveHolds(px, lib)
    local okD, dp = pcall(require, "shell.panels.diskprobe")
    if not okD or type(dp) ~= "table" then return nil end
    local okP, r = pcall(dp.probe, px)
    if not okP or type(r) ~= "table" then return nil end
    if r.kind == "tbfs" and lib and lib.stats then
      local okS, st = pcall(lib.stats, px)
      if okS and type(st) == "table" then
        local label = tostring(st.label or ""):gsub("%c", "?"):sub(1, 24)
        return ('a TBFS volume labelled "%s": %d file(s), %d dir(s)'):format(
          label, tonumber(st.files) or 0, tonumber(st.dirs) or 0)
      end
    end
    return r.text
  end

  --- Where the raw drive `addr` is mounted, or nil.
  local function driveAt(addr)
    for _, m in ipairs(F.mounts and F.mounts() or {}) do
      if m.address == addr then return m.mountPoint end
    end
  end

  --- The raw drive whose address begins with `prefix`, or that is mounted
  --- where it says: proxy and address, or nil and why. With no prefix it is
  --- the only one: which of two is not for TOS to pick, when what follows may
  --- erase it.
  --! EXACT match (the `true`): OC's component.list filters by SUBSTRING, so a
  --! bare "drive" also returns `tape_drive` and `disk_drive`. What this finds is
  --! formatted and written to -- a tape or a floppy drive offered as a block
  --! device would be a genuinely destructive mistake, not just a mislabel.
  local function pickDrive(prefix)
    prefix = prefix or ""
    local matches = {}
    for addr in component.list("drive", true) do
      if addr:sub(1, #prefix) == prefix then matches[#matches + 1] = addr end
    end
    local at = #matches == 0 and prefix ~= "" and helpers.findMount(S, prefix)
    if at then
      for addr in component.list("drive", true) do
        if addr == at.address then matches[1] = addr end
      end
    end
    local named = prefix ~= "" and " for '" .. prefix .. "'" or ""
    if #matches == 0 then return nil, "no unmanaged drive found" .. named end
    if #matches > 1 then
      return nil, "There are " .. #matches .. " raw drives" .. named .. ": say which one ('drive' lists them)."
    end
    local okP, px = pcall(component.proxy, matches[1])
    if not okP or not px then return nil, "cannot proxy drive" end
    return px, matches[1]
  end

  --- Root cannot be taken out of use, so what has to have the drive to itself
  --- cannot be done to this one. Says so, and true.
  --! Said before anything is asked: `drive format` had two warnings answered
  --! with yes first, and `deploy drive` erased it, with TOS running from it.
  --! (test_drive_unmount_flow.lua, test_deploy_drive_preflight.lua)
  local function runsFrom(addr, o)
    if driveAt(addr) ~= "/" then return false end
    o("That is the drive TOS is running from. Nothing was changed.", T.error)
    o("Start this machine from another disk, and do it there.", T.dim)
    return true
  end

  C.redstone = function(args, o)
    local ok2, rs = pcall(require, "peripheral.redstone")
    if not ok2 then o("No redstone module", T.error); return end
    --! WHAT IS SAID IS WHAT WAS DONE (headless runner, a real redstone card,
    --! 2026-11-07). `set north abc` set 15 and said "= abc"; `set west 99`
    --! set 15 and said "= 99"; `pulse` said "Pulsed" whatever happened,
    --! refusals included; and every refusal of the status read "No redstone
    --! component". A level is a whole number 0-15 and a duration 0-30 s, or
    --! nothing is touched; the module's own reason is shown.
    --! (test_redstone_command.lua)
    if not args[1] then
      local st2, why = rs.status()
      if not st2 then
        if why == nil or why == "no redstone component" then
          o("No redstone card is attached.  [E-701 ERR_NO_DEVICE]", T.error)
        else
          o((tostring(why):gsub("^%l", string.upper)), T.error)
        end
        return
      end
      o(" Side      In  Out", T.title)
      for _, s in ipairs(st2) do
        o(string.format(" %-9s %2d  %2d", s.name, s.input, s.output), T.fg)
      end
    elseif args[1] == "set" and args[2] and args[3] then
      local level = tonumber(args[3])
      if not level or level ~= math.floor(level) or level < 0 or level > 15 then
        o("A level is a whole number from 0 to 15, not '" .. tostring(args[3])
          .. "'. Nothing was set.", T.error)
        return
      end
      local ok3, err = rs.setOutput(args[2], level)
      o(ok3 and ("Set " .. args[2] .. " = " .. level) or tostring(err), ok3 and T.highlight or T.error)
    elseif args[1] == "pulse" and args[2] then
      local secs = 0.5
      if args[3] then
        secs = tonumber(args[3])
        if not secs or secs ~= secs or secs < 0 or secs > 30 then
          o("A pulse lasts 0 to 30 seconds, not '" .. tostring(args[3]) .. "'. Nothing was sent.", T.error)
          return
        end
      end
      local okP, err = rs.pulse(args[2], secs)
      o(okP and ("Pulsed " .. args[2] .. " for " .. secs .. " s") or tostring(err),
        okP and T.highlight or T.error)
    else
      o("Usage: redstone [set <side> <0-15>|pulse <side> [duration]]", T.dim)
    end
  end
  C.rs = C.redstone

  -- cluster-setup — the ONE front door for standing up a cluster.
  --
  -- Lives in the base image so it can answer "what do I install, and where?"
  -- BEFORE anything is installed, which is the question operators actually
  -- get stuck on. Named `cluster-setup`, not `cluster`: a registry command
  -- shadows /usr/bin (executor.lua), so taking `cluster` would break the
  -- Master's own CLI the moment cluster-master was installed.
  --
  -- The flow itself is shell.clustersetup, which touches nothing directly —
  -- this function supplies every side effect, and the tests supply scripted
  -- answers instead.
  C["cluster-setup"] = function(args, o)
    if not rootOnly(o) then return end
    local okW, wiz = pcall(require, "shell.clustersetup")
    if not okW or not wiz then o("cluster setup module unavailable", T.error); return end

    local fsMod = _G._TOS and _G._TOS.fs
    local function pkgMod()
      local okP, p = pcall(require, "kernel.pkg"); return okP and p or nil
    end

    local SEV = { ok = T.highlight, warn = T.warning, err = T.error,
                  title = T.title }
    local ctx = {}

    ctx.say = function(text, kind) o(text or "", SEV[kind or ""] or T.fg) end

    -- Modal for choices (this is a decision, and the operator should not be
    -- able to walk past it), status-row prompt for free text.
    -- deps.dialog (not dialogs.dialog directly): the shell's wrapper repaints
    -- the screen under the box afterwards, so a wizard that raises several in
    -- a row doesn't leave holes behind.
    ctx.choose = function(title, lines, opts, given)
      local fallback = given or #opts
      if not dialog then                      -- CLI shell: no modal available
        ctx.say(title, "title")
        for _, l in ipairs(type(lines) == "table" and lines or { lines }) do
          ctx.say(l, nil)
        end
        for i, label in ipairs(opts) do ctx.say("  " .. i .. ". " .. label, nil) end
        local pick = tonumber(promptInput and promptInput("Choice [" .. fallback .. "]: ", 4) or "")
        return (pick and opts[pick]) and pick or fallback
      end
      local body = type(lines) == "table" and table.concat(lines, "\n") or tostring(lines or "")
      local okD, pick = pcall(dialog, {
        title = title, message = body, buttons = opts, style = "install",
        default = given, escIndex = fallback,
      })
      return okD and pick or fallback
    end
    ctx.ask = function(prompt, default)
      local label = prompt .. (default and (" [" .. default .. "]") or "") .. ": "
      local v = promptInput and promptInput(label, 64) or nil
      if v == nil then return default end          -- Esc with a default = accept it
      v = tostring(v):gsub("^%s+", ""):gsub("%s+$", "")
      if v == "" then return default end
      return v
    end

    ctx.installed = function(name)
      local p = pkgMod()
      return (p and p.info and p.info(name)) ~= nil
    end
    ctx.install = function(name)
      local p = pkgMod()
      if not (p and p.installByName) then return false, "package manager unavailable" end
      local okI, res = p.installByName(name, { session = helpers.sessionOf(S) })
      -- #MEM — the daemon this wizard starts next needs the room the
      -- install used (kernel.pkg's release); a Master was left 239 KB.
      if p.release then pcall(p.release) end
      return okI, res
    end

    -- Atomic: /etc/*.cfg is read at boot by a daemon, and a truncating write
    -- that died halfway would leave an unparseable config on a machine whose
    -- whole job is to come back up on its own.
    ctx.writeFile = function(path, data)
      if not fsMod then return false, "filesystem unavailable" end
      if fsMod.writeFileAtomic then return fsMod.writeFileAtomic(path, data) end
      return fsMod.writeFile(path, data)
    end

    -- The settings a daemon would read from this file: nil when there is
    -- none, nil and why when it could not read it either.
    ctx.readConfig = function(path)
      if not (fsMod and fsMod.exists(path)) then return nil end
      local text, rerr = fsMod.readFile(path)
      if not text then return nil, rerr or "unreadable" end
      local fn, lerr = load(text, "=" .. path, "t", {})
      local okC, t = false, lerr
      if fn then okC, t = pcall(fn) end
      if not okC then return nil, tostring(t) end
      if type(t) ~= "table" then return nil, "it returns no table" end
      return t
    end
    -- Under a name whose secrets kernel.users keeps from others, as pkg's are.
    ctx.keepOld = function(path)
      local text = fsMod and fsMod.readFile(path)
      if text and ctx.writeFile(path .. ".old", text) then return path .. ".old" end
    end
    ctx.random = function(n)
      local okC, crypto = pcall(require, "kernel.crypto")
      return okC and crypto.salt and crypto.salt(n) or nil
    end

    ctx.startService = function(svcName)
      local okR, rc = pcall(require, "kernel.rc")
      if not (okR and rc and rc.start) then return false, "rc unavailable" end
      local okS, err = rc.start(svcName)
      -- "Already running" is success from the operator's point of view.
      if not okS and tostring(err):find("Already running", 1, true) then return true end
      -- As `service start` does: the package follows its service. A disabled
      -- package's programs hold no capabilities, so the CLI could not reach
      -- the daemon the wizard had just started.
      local p = pkgMod()
      if okS and p and p.noteServiceStarted then
        p.noteServiceStarted(svcName, { session = helpers.sessionOf(S) })
      end
      return okS, err
    end

    -- #FIX — the rc BOOT marker is /etc/rc.d/<svc>.disabled, not the
    -- package's `state` byte (that gates command dispatch). rc.start()
    -- already REMOVES the marker to persist an enable, so honouring "no"
    -- means putting it back after starting. The old installer wrote the
    -- wrong file entirely, which is why its "start at boot?" question had
    -- no effect whichever way you answered it.
    ctx.setBootStart = function(svcName, on)
      if not fsMod then return false, "filesystem unavailable" end
      local marker = "/etc/rc.d/" .. svcName .. ".disabled"
      if on then
        if fsMod.exists(marker) then return fsMod.remove(marker) end
        return true
      end
      if fsMod.exists(marker) then return true end
      return fsMod.writeFile(marker, "1")
    end

    ctx.modemCount = function()
      local total, wireless = 0, 0
      for addr, ctype in component.list() do
        if ctype == "modem" then
          total = total + 1
          local okP, prx = pcall(component.proxy, addr)
          if okP and prx and prx.isWireless and prx.isWireless() then
            wireless = wireless + 1
          end
        end
      end
      return total, wireless
    end
    ctx.myModemAddress = function() return (component.list("modem")()) end
    ctx.hostname = function()
      local NMx = _G._TOS and _G._TOS.net
      if NMx and NMx.getHostname then return NMx.getHostname() end
    end

    ctx.startPairing = function()
      local okA, api = pcall(require, "cluster.api")
      if not okA or not api or not api.startPairing then
        return nil, "the Master daemon is not up yet"
      end
      -- The window comes back as a table; wiz.pairingWindow reads it. The
      -- api raises when no daemon is bound, which means "not up", not a
      -- wizard crash.
      local okS, w, err = pcall(api.startPairing)
      if not okS then return nil, tostring(w) end
      return wiz.pairingWindow(w, err)
    end
    ctx.pairWith = function(addr, code)
      local okM, mgr = pcall(require, "cluster-manager")
      if not okM or not mgr or not mgr.pair then
        return false, "cluster-manager library not loadable"
      end
      return mgr.pair(addr, code)
    end

    -- `cluster-setup explain` just prints the topology and stops — for an
    -- operator who wants to know what they're in for before committing.
    if (args[1] or ""):lower() == "explain" then
      o("=== What a cluster is made of ===", T.title)
      for _, line in ipairs(wiz.explain()) do o(line, T.fg) end
      return
    end

    local okRun, res = pcall(wiz.run, ctx)
    if not okRun then o("Setup failed: " .. tostring(res), T.error) end
    refreshBrowser()
  end

  -- HELPER, the add-on that offers what a person usually does now. It is
  -- loaded for one command and given back.
  C.helper = function(args, o)
    -- Its own files want 60 KB beside this one, which has done its part.
    if S.roomForProgram then S.roomForProgram() end
    local ok, run = pcall(require, "helper.command")
    if not ok and tostring(run):find("memory", 1, true) then
      o(helpers.loadFailure("HELPER", run), T.error)
      return
    elseif not ok then
      o("HELPER is an add-on and isn't installed on this machine.", T.error)
      o("Install it from the Optional Utilities disk:  pkg install helper", T.dim)
      return
    end
    return run(S, args, o, confirmBox)
  end

  -- Intercom — thin BASE stub for the intercom ADD-ON (same shape as the
  -- mail stub below). The package owns the catalog, the tape and the mesh
  -- service; this is the privileged glue that gives it the shell's display.
  C.intercom = function(args, o)
    local okLib, ic = pcall(require, "intercom")
    if not okLib or type(ic) ~= "table" or not ic.announce then
      o("The Intercom is an add-on and isn't installed on this machine.", T.error)
      o("Install it from the Optional Utilities disk:  pkg install intercom", T.dim)
      o("(then `service start intercom` so this box will HEAR announcements)", T.dim)
      return
    end
    local fsMod = _G._TOS and _G._TOS.fs
    local sub = (args[1] or ""):lower()

    -- Flags anywhere; the rest are positional words.
    --! One it does not know was dropped, and its value became part of what
    --! everybody was told. (test_intercom_cue_edit.lua)
    local flags, rest = {}, {}
    do
      local skip
      for i = 2, #args do
        local a = tostring(args[i])
        local k, v = a:match("^%-%-([%w%-]+)=?(.*)$")
        if i == skip then                                -- consumed as a value
        elseif k then
          if k ~= "severity" and k ~= "to" and k ~= "drive" then
            o("No such option: --" .. k .. ". There are --severity, --to and --drive.", T.error); return
          end
          if v == "" then v, skip = tostring(args[i + 1] or ""), i + 1 end
          if v == "" or v:sub(1, 2) == "--" then o("--" .. k .. " needs a value after it.", T.error); return end
          flags[k] = v
        else rest[#rest + 1] = a end
      end
    end
    -- One as the library has it, or nil and it has been said.
    local function severity(word)
      word = tostring(word or ""):lower()
      if ic.validSeverity(word) then return word end
      o("Unknown severity: " .. (word == "" and "(none)" or word), T.error)
      o("Use one of: " .. table.concat(ic.SEVERITIES, " "), T.dim)
    end

    local function loadCues()
      local cues, errs = ic.loadCatalog(fsMod)
      for _, e in ipairs(errs) do
        o(string.format("  catalog line %d: %s", e.line, e.why), T.warning)
      end
      return cues
    end
    local function report(rep)
      for _, e in ipairs(rep.errors or {}) do o("  " .. e, T.warning) end
      if rep.played then
        o(string.format("Playing on the tape (%.1fs).", rep.seconds or 0), T.highlight)
      end
      if rep.sent then o(flags.to and "Sent to " .. flags.to .. "." or "Broadcast to the network.", T.highlight)
      elseif not rep.localOnly then o("Nothing was broadcast.", T.warning) end
    end

    -- No subcommand → the announcement-post TAB (cue list + heard log),
    -- mirroring how bare `mail` opens the inbox tab. `intercom status`
    -- always prints the text summary, which is what a script wants.
    if sub == "" then
      -- The command line has no tabs to show it in (test_cli_tab_apps.lua).
      local okA, app = pcall(S.isCLI and error or require, "intercomapp")
      if okA and app and app.open then app.open(S); return end
      sub = "status"   -- no app, or nowhere to show it: the text
    end

    if sub == "status" then
      o("=== Intercom ===", T.title)
      local drive, why = ic.findDrive()
      if drive then
        local sz = (drive.getSize and drive.getSize()) or 0
        local ready = (drive.isReady and drive.isReady()) and "tape loaded" or "NO TAPE"
        o(string.format("  tape drive : %s, %d bytes", ready, sz),
          ready == "NO TAPE" and T.warning or T.fg)
      else
        o("  tape drive : none (" .. tostring(why) .. ") — text-only announcements", T.warning)
      end
      local cues = loadCues()
      o("  catalog    : " .. #cues .. " cue(s) in " .. ic.CUES_PATH, T.fg)
      local cfg = ic.loadCfg(fsMod)
      o("  receiving  : " .. (ic.running() and "listening" or "STOPPED (service start intercom)"),
        ic.running() and T.highlight or T.warning)
      o(string.format("  popups     : at %s and above, at most one per %ds",
        cfg.popupLevel, cfg.popupCooldown), T.fg)
      o(string.format("  filter     : ignore anything below %s", cfg.minLevel), T.dim)
      o("", T.dim)
      o("  intercom say \"...\" [--severity warn]   speak now, text only", T.dim)
      o("  intercom play <cue>                     tape + text", T.dim)
      o("  intercom test <cue>                     play it here, tell nobody", T.dim)
      o("  intercom cues | log | set <k> <v>", T.dim)

    elseif sub == "cues" or sub == "list" then
      local cues = loadCues()
      if #cues == 0 then
        o("No cues catalogued yet.", T.warning)
        o("Say what is on the tape and where, here or in " .. ic.CUES_PATH .. ":", T.dim)
        o('  intercom cue add fuel-low 1 "Warning: Reactor fuel low." 5 warn', T.dim)
        return
      end
      o(string.format(" %-16s %-7s %-7s %-8s %s", "name", "start", "end", "severity", "says"), T.title)
      for _, c in ipairs(cues) do
        o(string.format(" %-16s %-7d %-7d %-8s %s",
          c.name, c.start, c.stop, c.severity, c.text), T.fg)
      end

    elseif sub == "cue" then
      if not adminOnly(o) then return end
      local what, name = (rest[1] or ""):lower(), rest[2]
      if not name or (what ~= "add" and what ~= "rm") then
        o('Usage: intercom cue add <name> <start> "<what it says>" <end> [severity]', T.dim)
        o("       intercom cue rm <name>", T.dim)
        o("Positions count bytes on the tape. Severities: " .. table.concat(ic.SEVERITIES, " "), T.dim)
        return
      end
      -- Line by line, not ic.saveCatalog: that writes the cues it understood,
      -- and the file is somebody's own, with comments and a typo or two.
      local text = ""
      if fsMod.exists(ic.CUES_PATH) then
        local raw, rerr = fsMod.readFile(ic.CUES_PATH)
        if not raw then o("Cannot read " .. ic.CUES_PATH .. ": " .. tostring(rerr), T.error); return end
        text = raw
      end
      name = name:lower()
      local had = ic.findCue((ic.parseCatalog(text)), name)
      local done
      if what == "add" then
        if had then
          o("There is a cue '" .. name .. "' already. To change it: intercom cue rm " .. name .. ", then add it.", T.error)
          return
        end
        local function at(s) return tonumber((tostring(s or ""):gsub("^%[(.*)%]$", "%1"))) end
        local from, says, to, sev = at(rest[3]), rest[4], at(rest[5]), (rest[6] or "info"):lower()
        if not (from and says and to) or from % 1 ~= 0 or to % 1 ~= 0 or from < 0 or rest[7] then
          o('Usage: intercom cue add <name> <start> "<what it says>" <end> [severity]', T.dim); return
        end
        local line = ic.formatCueLine({ name = name, start = from, text = says, stop = to, severity = sev })
        local cue, why = ic.parseCueLine(line)
        -- Read back as it will be: text with both kinds of quote cannot be.
        if not cue or cue.text ~= says or cue.name ~= name then
          o("Cannot add that: " .. (why or "the file has no way to write that text or name") .. ".", T.error)
          return
        end
        if text ~= "" and text:sub(-1) ~= "\n" then text = text .. "\n" end
        text, done = text .. line .. "\n", "Added. Check it with: intercom test " .. name
      else
        if not had then o("No such cue: " .. name, T.error); return end
        local out, gone = {}, false
        for line, nl in text:gmatch("([^\n]*)(\n?)") do
          local cue = not gone and ic.parseCueLine(line)
          if cue and cue.name == name then gone = true       -- the one that counts is the first
          else out[#out + 1] = line .. nl end
        end
        text, done = table.concat(out), "Removed " .. name .. "."
      end
      local okW, werr = (fsMod.writeFileAtomic or fsMod.writeFile)(ic.CUES_PATH, text)
      if okW then o(done, T.highlight)
      else o("Cannot write " .. ic.CUES_PATH .. ": " .. tostring(werr), T.error) end

    elseif sub == "say" then
      local text = table.concat(rest, " ")
      if text == "" then
        o('Usage: intercom say "your announcement" [--severity warn] [--to <peer>]', T.dim)
        o("Severities: " .. table.concat(ic.SEVERITIES, " "), T.dim); return
      end
      local sev = severity(flags.severity or "info")
      if not sev then return end
      o("Announcing (" .. sev .. "): " .. text, T.title)
      report(ic.announce({ text = text, severity = sev, to = flags.to }))

    elseif sub == "play" or sub == "test" then
      local name = rest[1]
      if not name then
        o("Usage: intercom " .. sub .. " <cue>   (intercom cues to list them)", T.dim); return
      end
      local cue = ic.findCue(loadCues(), name)
      if not cue then o("No such cue: " .. name, T.error); return end
      local sev = flags.severity and severity(flags.severity)
      if flags.severity and not sev then return end
      if sub == "test" then
        -- The "check it before you trust it" path the operator asked for:
        -- plays the recording so you can hear whether the positions really
        -- bracket it, and tells nobody at all.
        o("Testing cue '" .. cue.name .. "' — playing locally, sending nothing.", T.title)
        o("  should say: " .. cue.text, T.dim)
        o("  tape " .. cue.start .. " -> " .. cue.stop, T.dim)
      else
        o("Announcing cue '" .. cue.name .. "' (" .. (sev or cue.severity) .. ")", T.title)
        o("  " .. cue.text, T.fg)
      end
      report(ic.announce({ cue = cue, severity = sev, localOnly = (sub == "test"),
        driveAddr = flags.drive, to = flags.to }))

    elseif sub == "log" then
      local spool = ic.loadSpool(fsMod)
      if #spool == 0 then o("Nothing heard yet.", T.dim); return end
      local n = tonumber(rest[1]) or 20
      for i = math.max(1, #spool - n + 1), #spool do
        local a = spool[i]
        local sev = a.severity or "info"
        o("  " .. ic.formatLine(a),
          (sev == "critical" or sev == "alert") and T.error
          or (sev == "warn") and T.warning or T.fg)
      end

    elseif sub == "set" then
      if not adminOnly(o) then return end
      local key, val = rest[1], rest[2]
      local cfg = ic.loadCfg(fsMod)
      if not key then
        o("Usage: intercom set <popuplevel|minlevel|cooldown|echotape> <value>", T.dim)
        o("  popuplevel <sev>   interrupt with a message box at this and above", T.dim)
        o("  minlevel   <sev>   ignore anything quieter than this", T.dim)
        o("  cooldown   <secs>  minimum quiet between message boxes", T.dim)
        o("  echotape   on|off  also play received cues on this box's tape", T.dim)
        return
      end
      key = key:lower()
      if key == "popuplevel" or key == "minlevel" then
        val = severity(val)
        if not val then return end
        cfg[key == "popuplevel" and "popupLevel" or "minLevel"] = val
      elseif key == "cooldown" then
        local n = tonumber(val)
        if not n or n < 0 or n > 3600 then o("cooldown: 0-3600 seconds", T.error); return end
        cfg.popupCooldown = n
      elseif key == "echotape" then
        val = tostring(val):lower()
        local on = val == "on" or val == "true" or val == "1"
        if not on and val ~= "off" and val ~= "false" and val ~= "0" then
          o("echotape: on or off", T.error); return
        end
        cfg.echoToTape = on
      else
        o("Unknown setting: " .. key, T.error); return
      end
      local ok2, err = ic.saveCfg(cfg, fsMod)
      if ok2 then o("Saved.", T.highlight) else o("Save failed: " .. tostring(err), T.error) end

    else
      o("Usage: intercom [status|cues|cue|say|play|test|log|set] ...", T.title)
      o("  intercom say \"text\" [--severity <lvl>]  announce text right now", T.dim)
      o("  intercom play <cue>                      play a tape cue AND announce it", T.dim)
      o("  intercom test <cue>                      play it here only, to check it", T.dim)
      o("  intercom cues                            what's catalogued on the tape", T.dim)
      o("  intercom cue add|rm <name> ...           change that list (admin)", T.dim)
      o("  intercom log [N]                         what this box has heard", T.dim)
      o("  intercom set <key> <value>               receive policy (admin)", T.dim)
    end
  end

  -- Mail — the thin BASE stub for the mail ADD-ON (stage 5). Mail left the
  -- base image: the kernel keeps the generic mesh TRANSPORT (net.meshSend /
  -- net.meshOn, shared with chat and anything else), and mailbox semantics
  -- + the UIs live in the `mail` Optional Utilities package. This stub is
  -- the privileged glue that hands the package the shell's display and
  -- session — exactly how the base `drive` command relates to blockfs.
  -- Not installed → an honest install hint, never a broken command.
  C.mail = function(args, o)
    local okLib, mailLib = pcall(require, "mail")
    if not okLib or type(mailLib) ~= "table" or not mailLib.send then
      o("Mail is an add-on and isn't installed on this machine.", T.error)
      o("Install it from the Optional Utilities disk:  pkg install mail", T.dim)
      o("(then `service start mail` so this box can RECEIVE mail)", T.dim)
      return
    end
    if not mailLib.available() then
      o("Mail unavailable (no network hardware?)", T.error); return
    end
    mailLib.tick()                                 -- pump retries on every look
    local me  = S.who or "user"
    local sub = args[1]

    -- No subcommand → the Mail app TAB: inbox / read / compose in a
    -- persistent tab. The send/list/read/delete subcommands stay for
    -- scripting and the minimal CLI shell. `mail ui`/`mail tui` also open
    -- the tab (kept as spellings operators learned).
    if S.isCLI and (sub == "ui" or sub == "tui") then
      --! The package's own screen for the command line, as the manual says.
      --! It was refused here ("a full-screen app") while nothing opened it.
      --! (test_mail_reply.lua)
      local okU, mailUI = pcall(require, "mailui")
      if okU and type(mailUI) == "table" and mailUI.run then
        mailUI.run({ display = D, event = E, me = me, aliases = NM and NM.aliases })
        if deps.drawAll then deps.drawAll() end
        return
      end
      if helpers.needsTabs(S, o, "mail") then return end
    end
    if not sub or sub == "ui" or sub == "tui" then
      -- The command line has no tabs to show it in (test_cli_tab_apps.lua).
      local okM, mailApp = pcall(S.isCLI and error or require, "mailapp")
      if okM and mailApp and mailApp.open then
        mailApp.open(S)
        return
      end
      -- App unavailable → fall through to the text inbox listing below.
    end

    -- Receiving needs the rc.d service; sending/reading doesn't. Say so
    -- once, up front, instead of letting mail silently never arrive.
    if not mailLib.running() then
      o("Note: the mail service is stopped — this box won't RECEIVE mail.", T.warning)
      o("      Start it with:  service start mail", T.dim)
    end

    if sub == "send" then
      local rcpt = args[2]
      if not rcpt then o("Usage: mail send <peer|alias|user@peer|*> [subject] [body...]", T.dim); return end
      local toAddr, ruser = mailLib.resolveRecipient(rcpt,
        NM and NM.aliases and NM.aliases.resolve)
      local subject = args[3] or ""
      local body
      if args[4] then body = table.concat(args, " ", 4)
      elseif promptInput then body = promptInput("Body: ", 200) end
      if not body then o("Cancelled", T.dim); return end
      local id, sealed = mailLib.send({ to = toAddr, user = ruser, fromUser = me,
        subject = subject, body = body })
      if id then
        o("Queued " .. tostring(id):sub(1, 18) .. (sealed and "  (sealed)"
          or "  (PLAINTEXT bulletin)"),
          sealed and T.highlight or T.warning)
      else
        -- #SEC — refuse-plaintext: an unpaired unicast peer lands here.
        o("Send failed: " .. tostring(sealed), T.error)
      end

    elseif sub == "read" then
      local i   = tonumber(args[2])
      local box, boxErr = mailLib.inboxBox(me)
      if not box then o(tostring(boxErr), T.error); return end
      local m   = i and box:get(i)
      if not m then o("No message #" .. tostring(args[2]), T.error); return end
      box:markRead(i)
      o(string.rep("-", math.min(S.W, 50)), T.dim)
      o("From:    " .. (m.fromUser and (m.fromUser .. " @ ") or "") .. tostring(m.from):sub(1, 12), T.fg)
      o("Subject: " .. (m.subject ~= "" and m.subject or "(no subject)")
        .. (mailLib.strayNote and mailLib.strayNote(m, me) or ""), T.title)
      if not m.readable then o("[sealed - no shared secret to open this]", T.warning) end
      o(string.rep("-", math.min(S.W, 50)), T.dim)
      for line in (tostring(m.body) .. "\n"):gmatch("(.-)\n") do o(line, T.fg) end

    elseif sub == "delete" or sub == "rm" then
      local i   = tonumber(args[2])
      local box, boxErr = mailLib.inboxBox(me)
      if not box then o(tostring(boxErr), T.error); return end
      local gone, why
      if i then gone, why = box:delete(i) end
      if gone then o("Deleted #" .. i, T.highlight)
      elseif why then o("Not deleted: " .. tostring(why), T.error)
      else o("No message #" .. tostring(args[2]), T.error) end

    elseif sub and not ({ list = 1, ls = 1, inbox = 1, ui = 1, tui = 1 })[sub] then
      o("Usage: mail [ui | send <to> [subject] [body...] | list | read <n> | delete <n>]", T.warning)

    else  -- list (default)
      local box, boxErr = mailLib.inbox(me)
      if not box then o(tostring(boxErr), T.error); return end
      if #box == 0 then o("(inbox empty)", T.dim)
      else
        o("Inbox for " .. me .. ":", T.title)
        for i, m in ipairs(box) do
          o(mailLib.inboxRow(m, i, S.W - 1), m.read and T.dim or T.fg)
        end
      end
      local pend = mailLib.pending()
      if pend and pend > 0 then o(pend .. " outbound awaiting delivery", T.dim) end
      o("Commands: mail send <peer> [subj] [body] | read <n> | delete <n>", T.dim)
    end
  end

  -- RBMK reactor controller — thin BASE stub for the add-on (same
  -- relationship `mail` has with its package, and `drive` with blockfs).
  -- The controller's libraries hold raw console access and the SCRAM
  -- path, so they are deliberately unreachable from sandboxed package
  -- code; this stub is the privileged entry point.
  C.rbmk = function(args, o)
    local okLib, rbmk = pcall(require, "rbmk-cmd")
    if not okLib or type(rbmk) ~= "table" or not rbmk.run then
      o("The RBMK controller add-on isn't installed on this machine.", T.error)
      o("Install it from the Optional Utilities disk:  pkg install rbmk-control", T.dim)
      o("Then:  rbmk survey   (identifies the console's real API)", T.dim)
      return
    end
    --! The third argument is the shell context. The full-screen
    --! subcommands (`rbmk skala`, `rbmk wall`) use its screen, and `rbmk
    --! guard on|off` asks whose session this seat is. The line-based ones
    --! ignore it, so `rbmk status` keeps working from a script or an rc
    --! shim where there is no screen to own.
    local okScr, scrMod = pcall(require, "kernel.screen")
    rbmk.run(args, o, {
      display = D, event = E,
      screen  = okScr and scrMod or nil,
      session = helpers.sessionOf(S),
    })
  end

  C.robot = function(args, o)
    local ok2, rob = pcall(require, "peripheral.robot")
    if not ok2 then o("No robot module", T.error); return end
    if not rob.available() then o("Not a robot.  [E-701 ERR_NO_DEVICE]", T.error); return end
    local cmd = args[1]
    if cmd == "forward" or cmd == "fwd" then local ok3, r = rob.forward(); o(ok3 and "Moved forward" or tostring(r), ok3 and T.highlight or T.error)
    elseif cmd == "back" then local ok3, r = rob.back(); o(ok3 and "Moved back" or tostring(r), ok3 and T.highlight or T.error)
    elseif cmd == "up" then local ok3, r = rob.up(); o(ok3 and "Moved up" or tostring(r), ok3 and T.highlight or T.error)
    elseif cmd == "down" then local ok3, r = rob.down(); o(ok3 and "Moved down" or tostring(r), ok3 and T.highlight or T.error)
    elseif cmd == "left" then rob.turnLeft(); o("Turned left", T.highlight)
    elseif cmd == "right" then rob.turnRight(); o("Turned right", T.highlight)
    elseif cmd == "swing" then local ok3, r = rob.swing(args[2]); o(ok3 and "Swing!" or tostring(r), ok3 and T.highlight or T.error)
    elseif cmd == "use" then local ok3, r = rob.use(args[2]); o(ok3 and "Used!" or tostring(r), ok3 and T.highlight or T.error)
    elseif cmd == "detect" then local ok3, r = rob.detect(args[2]); o(ok3 and "Block: " .. tostring(r) or "Nothing", T.fg)
    elseif cmd == "inv" then
      local inv = rob.inventory()
      if inv then
        for _, slot in ipairs(inv) do
          if slot.count > 0 then
            o(string.format(" [%2d] %dx %s", slot.slot, slot.count, slot.name or "?"), T.fg)
          end
        end
      end
    else
      o("Usage: robot <forward|back|up|down|left|right|swing|use|detect|inv>", T.dim)
    end
  end

  C.inventory = function(args, o)
    local ok2, inv = pcall(require, "peripheral.inventory")
    if not ok2 then o("No inventory module", T.error); return end
    if not inv.available() then
      o("No inventory controller or transposer is attached.  [E-701 ERR_NO_DEVICE]", T.error)
      return
    end
    --! WITH NO SIDE, EVERY SIDE THAT HAS AN INVENTORY. It passed nil to
    --! inv.list, which has no default side, so plain `inventory` -- the form
    --! the manual documents -- said "Cannot read inventory" on every machine
    --! (headless runner, a transposer beside a chest, 2026-11-07). The reason
    --! from the module is shown now too. (test_inventory_names.lua)
    if not args[1] then
      local found = inv.sides()
      if #found == 0 then
        o("Nothing beside the " .. tostring(inv.getMode and inv.getMode() or "controller")
          .. " has an inventory.", T.warning)
        return
      end
      local inventory = C.inventory   -- C may be empty by the second side (test_release_while_running.lua)
      for i, sd in ipairs(found) do
        if i > 1 then o("", T.fg) end
        o(string.format("%s (%d slots):", sd.name, sd.size), T.dim)
        inventory({ tostring(sd.side) }, o)
      end
      return
    end
    local side = tonumber(args[1]) or args[1]
    local items, why = inv.list(side)
    if items then
      --! Item names whole where the screen allows, as ls and disk list do:
      --! a fixed 24 cut "minecraft:diamond_pickaxe" to "minecraft:diamond_pickax"
      --! without a mark. Too long for the screen ends in "~".
      --! (test_inventory_names.lua)
      local iw = 24
      for _, item in ipairs(items) do
        if item.count > 0 then iw = math.max(iw, #(item.name or "?")) end
      end
      iw = math.min(iw, math.max(24, (tonumber(S.W) or 80) - 14))
      local function fit(s)
        if #s <= iw then return s end
        return s:sub(1, iw - 1) .. "~"
      end
      o(string.format(" %-4s %-" .. iw .. "s %s", "Slot", "Item", "Count"), T.title)
      for _, item in ipairs(items) do
        if item.count > 0 then
          o(string.format(" %-4d %-" .. iw .. "s %d", item.slot, fit(item.name or "?"), item.count), T.fg)
        end
      end
    else
      o("Cannot read inventory: " .. tostring(why or "unknown reason"), T.error)
    end
  end
  C.inv = C.inventory
  C.component = function(args, o)
    if not adminOnly(o) then return end
    if not args[1] then
      o("Usage: component <type> [method] [args...]", T.dim)
      o("  component list            List all component types", T.dim)
      o("  component gpu             Show GPU methods", T.dim)
      o("  component gpu getDepth    Call gpu.getDepth()", T.dim)
      o("  component reload-caps     Reload the cap configs (see below)", T.dim)
      return
    end
    -- FEAT-5 — admin can refresh the runtime component allowlist after
    -- editing /etc/component_caps.cfg. It also reloads the PACKAGE-cap
    -- overrides in /etc/pkg_caps.cfg: the two files are halves of one
    -- answer ("may this code touch that device?") and reloading one
    -- without the other is how an operator ends up with a component type
    -- allowed and the package that drives it still refused.
    if args[1] == "reload-caps" then
      local okS, sandbox = pcall(require, "kernel.sandbox")
      if not okS or not sandbox.reloadComponentConfig then
        o("Sandbox doesn't support reload-caps", T.error); return
      end
      local base, gated = sandbox.reloadComponentConfig()
      local nBase, nGated = 0, 0
      for _ in pairs(base or {}) do nBase = nBase + 1 end
      for _ in pairs(gated or {}) do nGated = nGated + 1 end
      o(string.format("Reloaded: %d extra base, %d extra gated types",
        nBase, nGated), T.highlight)
      local okP, pkgMod = pcall(require, "kernel.pkg")
      if okP and pkgMod and pkgMod.reloadCapConfig then
        local allow, deny = pkgMod.reloadCapConfig()
        local nAllow, nDeny = 0, 0
        for _ in pairs(allow or {}) do nAllow = nAllow + 1 end
        for pkgName, set in pairs(deny or {}) do
          for _ in pairs(set) do nDeny = nDeny + 1 end
          local _ = pkgName
        end
        o(string.format("Reloaded: %d extra package caps, %d denials",
          nAllow, nDeny), T.highlight)
        -- A package already loaded this boot kept the caps it was built
        -- with; say so rather than letting the operator assume otherwise.
        if nAllow > 0 or nDeny > 0 then
          o("Packages already loaded this boot keep their old caps.", T.dim)
        end
      end
      return
    end
    if args[1] == "list" then
      local seen = {}
      for addr, ctype in component.list() do
        if not seen[ctype] then
          seen[ctype] = 0
        end
        seen[ctype] = seen[ctype] + 1
      end
      for ctype, cnt in pairs(seen) do
        o(string.format("  %-20s x%d", ctype, cnt), T.fg)
      end
      return
    end
    -- #SEC H12 — raw component method calls bypass the capability
    -- system and can drive hardware directly (filesystem.remove,
    -- eeprom.set, ...). Restrict all proxy access to root.
    if not rootOnly(o) then return end
    local ctype = args[1]
    local proxy = component.proxy(component.list(ctype)() or "")
    if not proxy then o("No component: " .. ctype, T.error); return end
    if not args[2] then
      -- List methods
      local methods = {}
      -- A real component method is a CALLABLE TABLE (machine.lua's
      -- componentCallback), not a function; type(v) == "function" listed
      -- nothing on hardware. Plain-table fields (e.g. `fields`) have no __call.
      for k, v in pairs(proxy) do
        local mt = type(v) == "table" and getmetatable(v)
        if type(v) == "function" or (type(mt) == "table" and mt.__call) then
          methods[#methods+1] = k
        end
      end
      table.sort(methods)
      for _, m in ipairs(methods) do o("  " .. m .. "()", T.fg) end
    else
      -- Call method
      -- Never write the EEPROM from here; the verified `flash` command
      -- must remain the only BIOS-write path.
      if ctype == "eeprom" and (args[2] == "set" or args[2] == "setData"
         or args[2] == "makeReadonly") then
        o("Denied: use the 'flash' command to write EEPROM", T.error)
        return
      end
      local method = proxy[args[2]]
      if not method then o("Unknown method: " .. args[2], T.error); return end
      local callArgs = {}
      for i = 3, #args do
        local v = args[i]
        if v == "true" then callArgs[#callArgs+1] = true
        elseif v == "false" then callArgs[#callArgs+1] = false
        elseif tonumber(v) then callArgs[#callArgs+1] = tonumber(v)
        else callArgs[#callArgs+1] = v end
      end
      local results = table.pack(pcall(method, table.unpack(callArgs)))
      if results[1] then
        for i = 2, results.n do o("  " .. tostring(results[i]), T.fg) end
      else
        o("Error: " .. tostring(results[2]), T.error)
      end
    end
  end

  -- ── OpenOS compat info ────────────────────────────────
  -- Internet card status and a bounded fetch. The status half exists
  -- because "it doesn't work" has three completely different causes — no
  -- card, the server has HTTP off, or an admin here switched it off — and
  -- an operator who cannot tell them apart will debug the wrong one.
  C.internet = function(args, o)
    local okI, inet = pcall(require, "kernel.internet")
    if not okI or not inet then o("internet module unavailable", T.error); return end
    local sub = (args[1] or "status"):lower()

    if sub == "status" then
      local st = inet.status()
      if not st.present then
        o("No internet card installed.", T.warning)
        o("An Internet Card goes in a card slot; the machine needs no", T.dim)
        o("other change. TOS uses it for 'pkg fetch' and nothing else", T.dim)
        o("unless a package asks for the 'internet' capability.", T.dim)
        return
      end
      o("Internet card " .. tostring(st.addr), T.title)
      o("  HTTP:    " .. (st.http and "available" or "DISABLED by the server"),
        st.http and T.highlight or T.warning)
      o("  TCP:     " .. (st.tcp and "available" or "disabled by the server"),
        st.tcp and T.fg or T.dim)
      o("  Machine: " .. (st.enabled and "enabled" or "DISABLED (config: internet)"),
        st.enabled and T.highlight or T.warning)
      if st.reason then o("  -> " .. st.reason, T.warning) end
      if not st.http and st.present then
        o("", T.dim)
        o("HTTP is switched off in the SERVER's OpenComputers config,", T.dim)
        o("not in TOS. Only the server owner can change it.", T.dim)
      end

    elseif sub == "on" or sub == "off" then
      if not adminOnly(o) then return end
      local okC, cfg = pcall(require, "kernel.config")
      if not okC then o("config unavailable", T.error); return end
      cfg.set("internet", sub == "on")
      local saved, why = helpers.saveConfig(cfg)
      o("Internet access " .. (sub == "on" and "enabled" or "disabled")
        .. " on this machine.", T.highlight)
      if not saved then o(why, T.warning) end

    elseif sub == "get" then
      if not args[2] then o("Usage: internet get <url>", T.dim); return end
      local body, err, meta = inet.get(args[2])
      if not body then o(tostring(err), T.error); return end
      o(string.format("%d bytes%s", #body,
        (meta and meta.status) and ("  (HTTP " .. tostring(meta.status) .. ")") or ""),
        T.dim)
      -- Print it, but never more than fits a screenful — this is a status
      -- tool, not a pager, and a 64 KB body would bury the shell.
      local shown = 0
      for line in body:gmatch("([^\n]*)\n?") do
        if shown >= 20 then o("... (truncated)", T.dim); break end
        o(line, T.fg); shown = shown + 1
      end

    else
      o("Usage: internet [status|get <url>|on|off]", T.dim)
    end
  end

  C.compat = function(args, o)
    local ok2, compatMod = pcall(require, "compat")
    if not ok2 then o("Compat layer not loaded", T.error); return end
    local mods = compatMod.list()
    o(" OpenOS Compatibility Layer", T.title)
    o(string.format(" %-16s %s", "Module", "Status"), T.dim)
    for _, m in ipairs(mods) do
      o(string.format(" %-16s %s", m.name, m.loaded and "loaded" or "not loaded"),
        m.loaded and T.highlight or T.dim)
    end
  end
  -- (The legacy `mod` command was removed — the module manager it fronted was
  -- retired in v1.3.1. Its unique subcommands, `enable`/`disable`/`commands`,
  -- were folded into `pkg`; use `pkg enable|disable|commands|info` instead.)

  -- ── Disk manager ──────────────────────────────────────
  C.disk = function(args, o)
    local sub = args[1]
    if not sub or sub == "list" then
      -- List all mounted removable disks
      local fsList = F.mounts and F.mounts() or nil
      if fsList and type(fsList) == "table" and #fsList > 0 then
        -- Use mount list from kernel fs
        local removable = {}
        for _, m in ipairs(fsList) do
          if m.mountPoint ~= "/" then
            removable[#removable + 1] = m
          end
        end
        if #removable == 0 then
          o("No removable disks mounted", T.dim)
        else
          --! Mount points whole, as ls now shows names: one is "/mnt/" and
          --! a label of up to 32 (diskmount.sanitizeLabel), and it is what
          --! you `cd` into. It was cut at 16, so a floppy labelled
          --! "Optional Utilities" listed as "/mnt/Optional Ut".
          local mw, lw = 16, 10
          for _, m in ipairs(removable) do
            mw = math.max(mw, #m.mountPoint)
            lw = math.max(lw, #(m.label or ""))
          end
          local row = " %-" .. mw .. "s %-" .. lw .. "s %s"
          o(string.format(row, "Mount", "Label", "Status"), T.title)
          o(string.rep("-", mw + lw + 16), T.dim)
          for _, m in ipairs(removable) do
            local mnt = m.mountPoint
            local info = helpers.classifyDisk(F, mnt)
            o(string.format(row, mnt, m.label or "", info.desc),
              info.kind ~= "data" and T.highlight or T.fg)
          end
        end
      elseif F.exists("/mnt") then
        -- Fallback: scan /mnt/
        local entries = F.list("/mnt")
        if entries and #entries == 0 then
          o("No removable disks mounted", T.dim)
        elseif entries then
          local mw = 16
          for _, name in ipairs(entries) do mw = math.max(mw, #("/mnt/" .. name:gsub("/$", ""))) end
          local row = " %-" .. mw .. "s %-8s %s"
          o(string.format(row, "Mount", "Type", "Status"), T.title)
          o(string.rep("-", mw + 26), T.dim)
          for _, name in ipairs(entries) do
            local mnt = "/mnt/" .. name:gsub("/$", "")
            local info = helpers.classifyDisk(F, mnt)
            o(string.format(row, mnt, "disk", info.desc),
              info.kind ~= "data" and T.highlight or T.fg)
          end
        else
          o("No removable disks mounted", T.dim)
        end
      else
        o("No removable disks mounted", T.dim)
      end
      --! Raw drives are NOT filesystems, so nothing above can list them:
      --! `disk` and `mount` both walk MOUNTED filesystems, and an
      --! unmanaged drive has none until it is formatted and mounted. That
      --! is correct and completely opaque -- an operator with a raw drive
      --! attached sees "No removable disks mounted", concludes the drive
      --! is not being detected, and has no way to learn that `drive` is
      --! the command that sees it. Say so, but only when there is
      --! actually one attached, so the hint never becomes noise.
      do
        local inUse, raw = {}, 0
        for _, m in ipairs(F.mounts and F.mounts() or {}) do inUse[m.address or ""] = true end
        for addr in component.list("drive", true) do
          if not inUse[addr] then raw = raw + 1 end
        end
        if raw > 0 then
          o("", T.dim)
          o(raw .. " unmanaged (raw) drive(s) attached — not filesystems, so", T.warning)
          o("they cannot appear above until formatted and mounted.", T.dim)
          o("  drive list          see them, with address and capacity", T.dim)
          o("  drive format <addr> make one a TBFS filesystem", T.dim)
        end
      end
      o("disk info <mnt> for details  ·  df for space  ·  jbod to pool disks", T.dim)
    elseif sub == "info" then
      if not args[2] then o("Usage: disk info <mount-point>", T.dim); return end
      local at = helpers.findMount(S, args[2])
      local mnt = at and at.mountPoint or F.normalize(args[2])
      if not F.exists(mnt) or not F.isDirectory(mnt) then
        o("Not a valid mount point: " .. mnt, T.error); return
      end
      local total = F.spaceTotal(mnt)
      local free = F.spaceFree(mnt)
      o(" Mount: " .. mnt, T.title)
      if total and total > 0 then
        o(string.format(" Space: %dK free / %dK total",
          math.floor(free / 1024), math.floor(total / 1024)), T.fg)
      end
      local info = helpers.classifyDisk(F, mnt)
      o(" Contains: " .. info.desc, info.kind ~= "data" and T.highlight or T.dim)
      if info.hint then o("   -> " .. info.hint, T.dim) end
    elseif sub == "install" then
      -- (v1.4.0 consolidation: installing is pkg's job — this branch
      -- duplicated `pkg install-dir` / `pkg from-floppy` with a third
      -- syntax. `disk` keeps its real niche: removable media.)
      o("'disk install' folded into the package manager:", T.warning)
      o("  pkg install              scan all mounts, confirm per package", T.dim)
      o("  pkg install <mnt>        install one specific directory", T.dim)
    elseif sub == "export" then
      -- 'disk export' built a module-format disk; that left with the legacy
      -- module system (v1.3.1). Building an install disk is now the Optional
      -- Utilities builder's job.
      o("'disk export' was removed with the legacy module system.", T.warning)
      o("To build an install disk for add-ons, use the Optional Utilities", T.dim)
      o("builder: TOS-Extras/build/build-disk.lua.", T.dim)
      o("For a full TOS image, use 'deploy <mount>' instead.", T.dim)
    elseif sub == "eject" then
      if not args[2] then o("Usage: disk eject <mount-point>", T.dim); return end
      local at = helpers.findMount(S, args[2])
      local mnt = at and at.mountPoint or F.normalize(args[2])
      local ok3, err = F.unmount(mnt)
      if ok3 then o("Ejected: " .. mnt, T.highlight)
      else o("Eject failed: " .. tostring(err), T.error) end
    else
      o("Usage: disk [list|info <mnt>|eject <mnt>]", T.dim)
      o("  Removable disks + what's on them.  Install packages: 'pkg'.", T.dim)
      o("  Pool several disks into one: 'jbod'.   Free space per mount: 'df'.", T.dim)
    end
  end
  -- ── Unmanaged (raw block) drives ─────────────────────────
  -- Managed disks (`disk`, `df`) present a ready-made file API. UNMANAGED
  -- drives are raw `drive` components (readSector/writeSector) with no
  -- filesystem at all. This command is base — detection + raw inspection
  -- always work — but format/mount/check/defrag need the `blockfs`
  -- package (TBFS), which lays a real hierarchical filesystem onto the
  -- bare sectors so the drive mounts like any other TOS disk.

  --! What a volume stamps its files with: the host's clock, read when it is
  --! mounted and once an hour after, carried on by the uptime. It was the
  --! uptime alone, so everything on a TBFS drive was from 1970.
  --! (test_drive_unmount_flow.lua)
  local function hostClock()
    local base, at
    return function()
      local up = K.uptime and K.uptime() or 0
      if not at or up - at > 3600 then
        at = up                        -- first: on a /tmp that IS this volume, asking writes
        local kfs = _G._TOS and _G._TOS.fs    -- F is securefs, which has no such call
        base = kfs and kfs.hostTime and kfs.hostTime()
      end
      return base and math.floor(base + up - at) or 0
    end
  end

  C.drive = function(args, o)
    local sub = args[1]
    local function bf()
      local ok, mod = pcall(require, "blockfs")
      return ok and mod or nil
    end
    -- `drive check --repair`: an option where the address goes, so none is given.
    if tostring(args[2] or ""):sub(1, 2) == "--" then
      args = { sub, "", table.unpack(args, 2) }
    end

    if not sub or sub == "list" then
      o("Unmanaged drives (raw block devices):", T.title)
      local n, lib = 0, bf()
      for addr in component.list("drive", true) do   -- exact: not tape_/disk_drive
        local okP, px = pcall(component.proxy, addr)
        if okP and px then
          n = n + 1
          local ss  = (px.getSectorSize and px.getSectorSize()) or 0
          local cap = (px.getCapacity and px.getCapacity()) or 0
          local pl  = (px.getPlatterCount and px.getPlatterCount()) or 1
          local s = lib and lib.stats(px)
          local holds = not s and driveHolds(px) or "unformatted"
          local fsinfo = s and string.format('TBFS "%s"  %s used  %d%% frag',
              s.label, fmtSz(s.usedBlocks * s.sectorSize), math.floor(s.fragmentation * 100 + 0.5))
            or holds:find("^nothing in") and "unformatted" or "holds " .. holds
          local at = driveAt(addr)
          if at then fsinfo = fsinfo .. (at == "/" and "  (TOS runs from it)" or "  at " .. at) end
          o(string.format("  %s  %s  %dB/sector  %d platter(s)  %s",
            addr:sub(1, 8) .. "...", fmtSz(cap), ss, pl, fsinfo), T.fg)
        end
      end
      if n == 0 then
        o("  (none attached)", T.dim)
        o("  Managed disks appear under 'disk' / 'df'; this is for raw drives.", T.dim)
      elseif not lib then
        o("  Install 'blockfs' to format/mount them:  pkg install blockfs", T.dim)
      else
        o("  format | mount | check [--repair] | defrag [--if-over N] | read | write", T.dim)
      end
      return
    end

    if sub == "info" then
      local px, addr = pickDrive(args[2])
      if not px then o(tostring(addr), T.error); return end
      o("Drive " .. addr:sub(1, 8) .. "...", T.title)
      o(string.format("  capacity   %s", fmtSz((px.getCapacity and px.getCapacity()) or 0)), T.fg)
      o(string.format("  sector     %d bytes", (px.getSectorSize and px.getSectorSize()) or 0), T.fg)
      o(string.format("  platters   %d", (px.getPlatterCount and px.getPlatterCount()) or 1), T.fg)
      local lib = bf()
      if lib then
        local s = lib.stats(px)
        if s then
          o("  TBFS volume:", T.highlight)
          o(string.format('    label "%s"   %s / %s used   %d file(s), %d dir(s)',
            s.label, fmtSz(s.usedBlocks * s.sectorSize), fmtSz(s.dataBlocks * s.sectorSize),
            s.files, s.dirs), T.fg)
          o(string.format("    fragmentation %d%%   %s",
            math.floor(s.fragmentation * 100 + 0.5), s.clean and "clean" or "DIRTY (mounted or unclean)"), T.fg)
        else o("  Not a TBFS volume. It holds " .. (driveHolds(px) or "something unreadable") .. ".", T.dim) end
      else
        o("  It holds " .. (driveHolds(px) or "something unreadable") .. ".", T.dim)
        o("  (install 'blockfs' to format or mount it)", T.dim)
      end
      return
    end

    -- Everything below needs the filesystem driver + admin.
    local lib = bf()
    if not lib then o("The 'blockfs' package is required:  pkg install blockfs", T.error); return end

    --! A mounted volume is being driven by ONE handle: the proxy F.mount
    --! holds, with its own block cache, free count and open files. format,
    --! check --repair and defrag open a SECOND handle on the same sectors
    --! and rewrite the bitmap and inodes underneath the first, whose
    --! cached copies then say things the drive no longer does -- the
    --! next write through the mount allocates from a stale bitmap. That
    --! is silent corruption.
    --!
    --! So the volume comes OUT for the duration. It does not need to be
    --! the operator's problem: with nothing using the mount there is
    --! nothing to decide, so the command unmounts, works, and remounts it
    --! at the same path. It asks only when something would actually be
    --! disturbed -- an open file handle, or a process sitting inside the
    --! mount -- and then it says which. The remount runs on the way out
    --! of a FAILED action too, so a drive is never left detached because
    --! an fsck errored.
    --- What is using the volume at `mp`? A list of human-readable reasons;
    --- empty means nothing noticed. `unknown` is true when the driver
    --- could not report its open handles, which is not the same as idle.
    local function mountUsers(mp)
      local reasons, unknown = {}, false
      for _, mm in ipairs(F.mounts and F.mounts() or {}) do
        if mm.mountPoint == mp then
          if mm.openFiles == nil then unknown = true
          elseif mm.openFiles > 0 then
            reasons[#reasons + 1] = string.format("%d open file handle(s)", mm.openFiles)
          end
        end
      end
      -- A process whose working directory is inside the mount would find
      -- itself standing on nothing.
      local guard = (mp:sub(-1) == "/") and mp or (mp .. "/")
      local okL, list = pcall(function() return P and P.list and P.list() or {} end)
      for _, pr in ipairs(okL and list or {}) do
        local cwd = pr.cwd
        if type(cwd) == "string" and (cwd == mp or cwd:sub(1, #guard) == guard) then
          reasons[#reasons + 1] = string.format("%s (pid %s) is in %s",
            tostring(pr.name or "?"), tostring(pr.pid or "?"), cwd)
        end
      end
      return reasons, unknown
    end

    --- Run `action` with the drive unmounted, then put it back. Returns
    --- false when the operator declined. `action` gets the raw drive proxy.
    local function withUnmounted(addr, px, verb, action)
      local mp = driveAt(addr)
      if not mp then return action() end          -- not mounted: nothing to do

      local reasons, unknown = mountUsers(mp)
      if #reasons > 0 or unknown then
        local detail = (#reasons > 0) and ("\n  " .. table.concat(reasons, "\n  "))
          or "\n  (the driver cannot say what is open)"
        local msg = string.format(
          "'%s' has to take %s out of the mount table while it works.\n"
          .. "Something is using it right now:%s\n\n"
          .. "Continuing will pull the volume out from under it. It is\n"
          .. "remounted at %s afterwards.", verb, mp, detail, mp)
        local go
        if confirmBox then
          go = confirmBox(msg, { title = "Unmount " .. mp .. "?",
            severity = "danger", yes = "Unmount and continue", no = "Cancel" })
        else
          o(msg, T.warning)
          local ans = promptInput and promptInput("Unmount " .. mp .. " and continue? [y/N]: ", 4) or "n"
          go = (ans or ""):lower() == "y"
        end
        if not go then o("Cancelled; the drive is still mounted.", T.dim); return false end
      else
        o(string.format("Nothing is using %s — unmounting for the %s.", mp, verb), T.dim)
      end

      local sess = helpers.sessionOf(S)
      local uok, uerr = F.unmount(mp, sess)
      if uok == false then
        o("Could not unmount " .. mp .. ": " .. tostring(uerr or "?"), T.error)
        return false
      end

      local aok, aerr = pcall(action)

      -- Back in the mount table, whatever happened above.
      local proxy, mErr = lib.mount(px, { now = hostClock() })
      if proxy then
        local rok, rerr = F.mount(mp, proxy, sess)
        if rok == false then
          o("Remount FAILED at " .. mp .. ": " .. tostring(rerr or "?"), T.error)
          o("  Mount it by hand:  drive mount " .. addr:sub(1, 8) .. " " .. mp, T.dim)
        else
          o("Remounted at " .. mp .. ".", T.dim)
          pcall(refreshBrowser)
        end
      else
        o("Remount FAILED (" .. tostring(mErr) .. "); the drive is detached.", T.error)
        o("  Mount it by hand:  drive mount " .. addr:sub(1, 8) .. " " .. mp, T.dim)
      end

      if not aok then error(aerr, 0) end
      return aerr
    end

    if sub == "unmount" or sub == "umount" then
      if not adminOnly(o) then return end
      local px, addr = pickDrive(args[2])
      if not px then o(tostring(addr), T.error); return end
      local mp = driveAt(addr)
      if not mp then o("Drive " .. addr:sub(1, 8) .. "... is not mounted.", T.dim); return end
      local sess = helpers.sessionOf(S)
      local uok, uerr = F.unmount(mp, sess)   -- kernel.fs tells the proxy (clean flag)
      if uok == false then o(tostring(uerr or "unmount failed"), T.error); return end
      o("Unmounted " .. mp .. " (volume marked clean).", T.highlight)
      pcall(refreshBrowser)
      return
    end

    if sub == "format" then
      if not adminOnly(o) then return end
      local px, addr = pickDrive(args[2])
      if not px then o(tostring(addr), T.error); return end
      if runsFrom(addr, o) then return end
      local label = args[3] or ("disk" .. addr:sub(1, 4))
      local holds = driveHolds(px, lib)
      local okFmt
      if confirmBox then
        okFmt = confirmBox(
          "Format drive " .. addr:sub(1, 8) .. "... as TBFS?" .. "\n\n" ..
          (holds and ("It holds " .. holds .. ".\n") or "") ..
          "Every file on it is destroyed. There is no undo and no\n" ..
          "recovery tool in TOS that can bring it back.",
          { title = "Format drive", severity = "danger",
            yes = "Format", no = "Cancel" })
      else
        if holds then o("Drive " .. addr:sub(1, 8) .. "... holds " .. holds .. ".", T.warning) end
        local ans = promptInput and promptInput("FORMAT " .. addr:sub(1, 8) ..
          "... as TBFS? destroys all data [y/N]: ", 4) or "n"
        okFmt = (ans or ""):lower() == "y"
      end
      if not okFmt then o("Cancelled.", T.dim); return end
      withUnmounted(addr, px, "format", function()
        local ok2, err = lib.format(px, { label = label, now = hostClock() })
        if ok2 then o('Formatted as TBFS "' .. label .. '".', T.highlight)
        else o("Format failed: " .. tostring(err), T.error) end
      end)
      if not driveAt(addr) then
        o("Mount it with: drive mount " .. addr:sub(1, 8), T.dim)
      end
      return
    end

    if sub == "mount" then
      if not adminOnly(o) then return end
      local px, addr = pickDrive(args[2])
      if not px then o(tostring(addr), T.error); return end
      local before = lib.stats(px)              -- a mounted one is never clean
      local proxy, fsOrErr = lib.mount(px, { now = hostClock() })
      if not proxy then o("Mount failed: " .. tostring(fsOrErr), T.error); return end
      -- The label belongs to whoever formatted the volume: sanitised the
      -- way the hot-plug mount does it (#SEC — see helpers.safeMountName).
      local label = helpers.safeMountName(proxy.getLabel and proxy.getLabel(), addr)
      local mnt = args[3] or ("/mnt/" .. label)
      if mnt:sub(1, 1) ~= "/" then mnt = "/mnt/" .. mnt end
      if not F.exists("/mnt") then pcall(F.makeDirectory, "/mnt") end
      if not F.exists(mnt) then pcall(F.makeDirectory, mnt) end
      local sess = helpers.sessionOf(S)
      local mok, merr = F.mount(mnt, proxy, sess)
      if mok == false then o(tostring(merr or "mount failed"), T.error); return end
      local locked = proxy.isReadOnly and proxy.isReadOnly()
      o("Mounted TBFS at " .. mnt .. (locked and ", to read only: the drive is locked" or ""), T.highlight)
      if before and not before.clean and not locked then
        o("  It was not unmounted cleanly, as after a power cut. To look it over: drive check "
          .. addr:sub(1, 8) .. " --repair", T.warning)
      end
      -- Auto-defrag advisory: a heavily fragmented volume seeks a lot on
      -- the simulated head. Nudge (don't force) at mount time.
      local s = before
      if s and s.fragmentation > 0.30 then
        o(string.format("  Note: %d%% fragmented — 'drive defrag %s' to compact.",
          math.floor(s.fragmentation * 100 + 0.5), addr:sub(1, 8)), T.warning)
      end
      pcall(refreshBrowser)
      return
    end

    if sub == "check" or sub == "fsck" then
      if not adminOnly(o) then return end
      local px, addr = pickDrive(args[2])
      if not px then o(tostring(addr), T.error); return end
      local repair = args[3] == "--repair" or args[3] == "-r"
      if repair and runsFrom(addr, o) then return end
      local res
      if repair then
        -- A repair rewrites the bitmap: the volume has to come out first.
        local done = withUnmounted(addr, px, "check --repair", function()
          res = lib.check(px, { repair = true, yield = coopYield })
        end)
        if done == false then return end
      else
        res = lib.check(px, { repair = false, yield = coopYield })
      end
      if not res then o("Not a TBFS volume.", T.error); return end
      -- A read-only check of a MOUNTED volume always sees the dirty flag
      -- (mount sets it; unmount clears it). Say so, rather than let it
      -- read as damage.
      local mp = driveAt(addr)
      if mp and not repair then
        local kept = {}
        for _, p in ipairs(res.problems) do
          if p ~= "volume was not cleanly unmounted" then kept[#kept + 1] = p end
        end
        res.problems = kept; res.ok = (#kept == 0)
        o("(mounted at " .. mp .. ": the dirty flag is expected and not counted)", T.dim)
      end
      if res.ok then o("TBFS clean: no problems.", T.highlight)
      else
        o((res.repaired and "Repaired. Findings:" or "Problems found:"), res.repaired and T.highlight or T.warning)
        for _, p in ipairs(res.problems) do o("  - " .. p, T.dim) end
        if not repair and not res.ok then o("  Run 'drive check " .. addr:sub(1, 8) .. " --repair' to fix.", T.dim) end
      end
      return
    end

    if sub == "defrag" then
      if not adminOnly(o) then return end
      local px, addr = pickDrive(args[2])
      if not px then o(tostring(addr), T.error); return end
      -- --if-over N : only defrag when fragmentation ≥ N%, for a line that
      -- runs at every login. No flag = always (manual mode).
      local threshold = nil
      if args[3] then
        threshold = args[3] == "--if-over" and tonumber(args[4])
        if not threshold or args[5] then
          o("Usage: drive defrag <addr> [--if-over <percent>]", T.error); return
        end
      end
      if threshold then
        local s = lib.stats(px)
        if s and (s.fragmentation * 100) < threshold then
          o(string.format("Fragmentation %d%% below %d%% — skipped.",
            math.floor(s.fragmentation * 100 + 0.5), threshold), T.dim)
          return
        end
      end
      if runsFrom(addr, o) then return end
      o("Defragmenting...", T.title)
      withUnmounted(addr, px, "defrag", function()
        local dr, derr = lib.defrag(px, { now = hostClock() })
        if not dr then o("Defrag failed: " .. tostring(derr), T.error); return end
        o(string.format("Defragmented %d block(s): %d%% -> %d%% fragmented.",
          dr.moved, math.floor(dr.before * 100 + 0.5), math.floor(dr.after * 100 + 0.5)), T.highlight)
      end)
      return
    end

    if sub == "read" then
      --! #SEC (pentest, Sep 2026) — admin, like every other subcommand past
      --! `info`. A raw sector read goes under the filesystem, so it goes under
      --! every ACL on it: on a TBFS volume -- a raw-drive boot disk included --
      --! a plain user could page through /etc/users.dat and other homes.
      if not adminOnly(o) then return end
      local px, addr = pickDrive(args[2])
      if not px then o(tostring(addr), T.error); return end
      local sec = tonumber(args[3])
      if not sec then o("Usage: drive read <addr> <sector>", T.dim); return end
      local ok2, data = pcall(px.readSector, sec + 1)   -- OC sectors 1-indexed
      if not ok2 then o("Read failed: " .. tostring(data), T.error); return end
      -- Hex dump the first 64 bytes (a sector is big; keep it readable).
      local bytes = {}
      for i = 1, math.min(64, #(data or "")) do bytes[#bytes + 1] = string.format("%02X", (data):byte(i)) end
      o("Sector " .. sec .. " (first 64 bytes):", T.title)
      o("  " .. table.concat(bytes, " "), T.dim)
      return
    end

    if sub == "write" then
      if not adminOnly(o) then return end
      o("'drive write' is intentionally not exposed as a one-liner (a stray", T.warning)
      o("sector write corrupts a filesystem). Use the blockfs API from 'lua'", T.dim)
      o("for deliberate raw writes. Format/mount/defrag cover normal use.", T.dim)
      return
    end

    o("Usage: drive [list | info <addr> | format <addr> [label] | mount <addr> [path]", T.dim)
    o("             | unmount <addr> | check <addr> [--repair] | defrag <addr> [--if-over N]", T.dim)
    o("             | read <addr> <sec>]   (format/repair/defrag need the drive unmounted)", T.dim)
  end

  C.tape = function(args, o)
    -- Delegate to the tape package's command if it's installed + enabled.
    local ok2, pkgMod = pcall(require, "kernel.pkg")
    if ok2 and pkgMod and pkgMod.getCommand then
      local fn = pkgMod.getCommand("tape", S.cwd)
      if fn then fn(args, o); return end
      -- Installed but disabled?
      if pkgMod.info and pkgMod.info("tape") then
        o("The tape package is installed but not enabled.", T.warning)
        o("Enable it with:  pkg enable tape", T.highlight)
        return
      end
    end
    -- Not installed — show guidance
    o("Tape Storage", T.title)
    o("", T.fg)
    o("The 'tape' package isn't installed. To use Computronics tapes:", T.fg)
    o("", T.fg)
    o(" Install from the Optional Utilities disk:", T.highlight)
    o("    pkg install              (with the disk inserted)", T.dim)
    o("  or, if it's in a configured repo:", T.dim)
    o("    pkg install tape", T.dim)
    o("", T.fg)
    o(" Build your own: a /usr/modules/<name>/init.lua returning", T.dim)
    o("   { commands = { tape = function(args, o) ... end } }", T.dim)
    o(" plus a package.lua manifest (kind=\"command\"). See the TOS Manual.", T.dim)
  end

  -- ── Deploy command ─────────────────────────────────────
  --- The new disk carries what this machine carries: say what it lacks.
  local function sayAbsent(o, absent)
    if #absent == 0 then return end
    o(string.format("%d of TOS's files %s not on this machine, so %s not on the new disk: %s%s",
      #absent, #absent == 1 and "is" or "are", #absent == 1 and "it is" or "they are",
      absent[1], #absent > 1 and " and others ('verify' lists them)." or "."), T.warning)
  end

  C.deploy = function(args, o)
    if not rootOnly(o) then return end

    -- ── Deploy onto an UNMANAGED (raw) drive as a bootable TBFS volume ──
    -- `deploy drive <addr>`: format the raw drive with TBFS + a boot
    -- region, copy the OS onto it, and write the stage-2 boot blob. This
    -- needs the blockfs package (TBFS lives in it); if TOS doesn't have
    -- blockfs, fail LOUDLY with the fix rather than half-writing a disk.
    if args[1] == "drive" then
      local okBF, blockfs = pcall(require, "blockfs")
      if not okBF or not blockfs then
        o("Cannot deploy to a raw drive: TOS doesn't have the 'blockfs' package.", T.error)
        o("blockfs is the filesystem that makes a raw drive usable + bootable.", T.dim)
        o("Install it first, then retry:", T.dim)
        o("    pkg install blockfs", T.highlight)
        return
      end
      -- The driver SOURCE (for embedding in the boot blob). The installed
      -- package puts it here; if it's missing the package is broken.
      local blockfsSrc = F.exists("/usr/lib/blockfs.lua") and F.readFile("/usr/lib/blockfs.lua")
      if not blockfsSrc then
        o("blockfs is loadable but /usr/lib/blockfs.lua is missing — reinstall it:", T.error)
        o("    pkg install blockfs", T.highlight)
        return
      end
      local drive, addr = pickDrive(args[2])
      if not drive then o(tostring(addr), T.error); return end
      if runsFrom(addr, o) then return end
      if driveAt(addr) then
        o("That drive is in use at " .. driveAt(addr) .. ". Take it out first: drive unmount "
          .. addr:sub(1, 8), T.error)
        return
      end

      -- Assemble the boot blob NOW so we can size the boot region for it.
      local blob = blockfs.bootBlob(blockfsSrc)
      local bootBytes = #blob + 4096   -- slack for the length header + growth

      -- What is about to be written: every manifest file. Loaded BEFORE the
      -- erase so the pre-flight below can check it against the drive.
      local files = {}
      local okM, manifest = pcall(require, "system_manifest")
      if okM and type(manifest) == "table" then
        for _, e in ipairs(manifest) do
          if type(e) == "table" and type(e.path) == "string" then files[#files + 1] = e.path end
        end
      end
      if #files == 0 then o("system_manifest not loadable — aborting.", T.error); return end

      --! PRE-FLIGHT, BEFORE THE ERASE.
      --!
      --! This used to format first and discover afterwards: a drive too small
      --! for the OS was wiped, then filled until it ran out, printing one
      --! "FAIL <path>" line per file that didn't make it. An outside review
      --! (2026-09-10) flagged the inode half -- the default one-inode-per-4-KB
      --! gives a 1 MB drive 256, shared between 152 files and their directory
      --! chain. The byte half is the one that actually bites first today
      --! (the OS is ~1.6 MB), and nothing checked it at all.
      --!
      --! Both are knowable before touching the drive: blockfs.plan is the
      --! layout format() will write, blockfs.blocksFor what each file costs
      --! including its indirect pointer blocks. Inodes are FIXABLE -- deploy
      --! knows exactly how many it needs, so it sizes the table for that
      --! instead of guessing -- and bytes are not, so those refuse.
      local inodeRatio = nil
      if blockfs.plan and blockfs.blocksFor then
        local plan, perr = blockfs.plan(drive, { bootBytes = bootBytes })
        if not plan then
          o("This drive cannot hold TOS: " .. tostring(perr) .. ". Nothing was erased.", T.error)
          return
        end
        local function footprint(ss)
          local blocks, inodes = 0, 1                    -- the root directory
          local dirBytes, seen = { ["/"] = 0 }, {}
          local function entry(parent, leaf)             -- nameLen + name + inode#
            dirBytes[parent] = (dirBytes[parent] or 0) + 5 + #leaf
          end
          local function parentOf(p)
            local d = p:match("^(.*)/[^/]+$"); return (d == nil or d == "") and "/" or d
          end
          for _, path in ipairs(files) do
            local okS, sz = pcall(F.size, path)
            blocks = blocks + blockfs.blocksFor((okS and tonumber(sz)) or 0, ss)
            inodes = inodes + 1
            entry(parentOf(path), path:match("([^/]+)$"))
            local d = parentOf(path)
            while d ~= "/" and not seen[d] do             -- each directory once
              seen[d] = true; inodes = inodes + 1
              entry(parentOf(d), d:match("([^/]+)$"))
              d = parentOf(d)
            end
          end
          for _, bytes in pairs(dirBytes) do blocks = blocks + blockfs.blocksFor(bytes, ss) end
          return blocks, inodes
        end
        local needBlocks, needInodes = footprint(plan.ss)
        if needInodes > plan.inodeCount then
          -- A quarter spare for the logs, trash and packages that follow.
          local want = math.ceil(needInodes * 1.25)
          inodeRatio = math.max(512, math.floor(plan.ss * plan.totalBlocks / want))
          local p2 = blockfs.plan(drive, { bootBytes = bootBytes, inodeRatio = inodeRatio })
          if not p2 or p2.inodeCount < needInodes then
            o(string.format("TOS needs %d inodes and this drive cannot hold that many. "
              .. "Nothing was erased.", needInodes), T.error)
            return
          end
          o(string.format("Sizing the inode table for this install: %d inodes (the default "
            .. "would give %d, and TOS needs %d).", p2.inodeCount, plan.inodeCount, needInodes), T.dim)
          plan = p2
        end
        if needBlocks > plan.dataBlocks then
          o(string.format("TOS will not fit on this drive: it needs %s, and the drive holds "
            .. "%s once the boot region and metadata are laid out.  [E-306 ERR_DRIVE_TOO_SMALL]",
            fmtSz(needBlocks * plan.ss), fmtSz(plan.dataBlocks * plan.ss)), T.error)
          o("Nothing was erased. Use a larger drive, or a managed disk: deploy <mount-point>", T.dim)
          return
        end
        local spare = (plan.dataBlocks - needBlocks) * plan.ss
        o(string.format("Fits: %s of %s, leaving %s spare; %d of %d inodes.",
          fmtSz(needBlocks * plan.ss), fmtSz(plan.dataBlocks * plan.ss), fmtSz(spare),
          needInodes, plan.inodeCount), T.dim)
        if spare < 64 * 1024 then
          o("Under 64 KB will be free after the install — logs, trash and swap fill that fast.",
            T.warning)
        end
      else
        o("(This blockfs cannot check capacity before erasing — 'pkg upgrade blockfs' adds it.)",
          T.warning)
      end

      local okInst
      local holds = driveHolds(drive, blockfs)
      if confirmBox then
        okInst = confirmBox(
          "Install TOS onto raw drive " .. addr:sub(1, 8) .. "...?" .. "\n\n" ..
          (holds and ("It holds " .. holds .. ".\n") or "") ..
          "The drive is erased and reformatted as bootable TBFS.\n" ..
          "Anything on it now is gone.",
          { title = "Erase and install", severity = "danger",
            yes = "Erase", no = "Cancel" })
      else
        if holds then o("Drive " .. addr:sub(1, 8) .. "... holds " .. holds .. ".", T.warning) end
        local ans = promptInput and promptInput(
          "Install TOS onto raw drive " .. addr:sub(1, 8) .. "...? ERASES it [y/N]: ", 4) or "n"
        okInst = (ans or ""):lower() == "y"
      end
      if not okInst then o("Cancelled.", T.dim); return end

      local nowfn = hostClock()
      o("Formatting " .. addr:sub(1, 8) .. "... as bootable TBFS...", T.title)
      local okF, ferr = blockfs.format(drive,
        { label = "tos", bootBytes = bootBytes, now = nowfn, inodeRatio = inodeRatio })
      if not okF then o("Format failed: " .. tostring(ferr) .. " (drive too small?)", T.error); return end
      local proxy, mErr = blockfs.mount(drive, { now = nowfn })
      if not proxy then o("Mount failed: " .. tostring(mErr), T.error); return end

      -- Copy the OS: every manifest file (loaded before the pre-flight),
      -- creating parent dirs as we go.
      local copied, failed, absent = 0, 0, {}
      --! #MEM (pentest, Sep 2026) — streamed in 4 KB pieces, not read whole:
      --! the largest OS files are 67-120 KB, more than a 192 KB machine has
      --! free with the shell running. blockfs writes each piece at the
      --! handle's position, and each piece is still all-or-nothing; the
      --! capacity pre-flight above has already checked that everything fits.
      for _, path in ipairs(files) do
        coopYield()   -- whole-OS copy: give other seats a slice per file
        local src = F.open(path, "r")
        if src then
          -- Create the parent directory chain.
          local dir = path:match("^(.*)/[^/]+$")
          if dir and dir ~= "" then
            local acc = ""
            for seg in dir:gmatch("[^/]+") do
              acc = acc .. "/" .. seg
              if not proxy.exists(acc) then proxy.makeDirectory(acc) end
            end
          end
          local h = proxy.open(path, "w")
          local ok, got = h ~= nil, 0
          while ok do
            local chunk = src:read(4096)
            if not chunk then break end
            got = got + #chunk
            ok = proxy.write(h, chunk) and true or false
          end
          -- A read that fails ends the loop as the end of the file does.
          ok = ok and got == F.size(path)
          pcall(src.close, src)
          if h then proxy.close(h) end
          if ok then copied = copied + 1
          else failed = failed + 1; o("  FAIL " .. path, T.error) end
        else absent[#absent + 1] = path end
      end
      -- Write the stage-2 boot blob into the reserved boot region.
      local wok, werr = blockfs.writeBoot(drive, blob)
      proxy.unmount()
      o("", T.fg)
      sayAbsent(o, absent)
      if wok and failed == 0 then
        o(string.format("TBFS install written: %d files + boot blob (%s).", copied, fmtSz(#blob)), T.highlight)
        o("The TOS BIOS boots TBFS drives directly. If this box runs an older", T.dim)
        o("EEPROM, reflash first: 'flash <file>' with a release's bios.lua.", T.dim)
        o("The disk also mounts like any volume: 'drive mount " .. addr:sub(1, 8) .. "'.", T.dim)
      else
        o(string.format("Wrote %d files, %d failed; boot blob: %s.", copied, failed,
          wok and "ok" or ("FAILED (" .. tostring(werr) .. ")")), T.error)
      end
      return
    end

    local target = args[1]
    if not target then
      o("Usage: deploy <mount-point>   |   deploy drive <addr>  (raw disk, needs blockfs)", T.dim)
      o("  Creates a TOS install disk on a mounted drive (Tier 2, 2 MB, or larger).", T.dim)
      o("  e.g. deploy /mnt/disk_ab12", T.dim)
      o("  Insert the disk on another OpenOS computer and run:", T.dim)
      o("    # /mnt/<disk>/install.lua", T.dim)
      return
    end
    local at = helpers.findMount(S, target)
    target = at and at.mountPoint or F.normalize(target)
    if #target > 1 and target:sub(-1) == "/" then
      target = target:sub(1, -2)
    end

    -- Refuse to deploy onto the running system. `/`, `/tos`, `/etc`,
    -- etc. would overwrite live files and most likely brick the host.
    -- Require an external mount (a second drive under /mnt) instead.
    local FORBIDDEN = { "/", "/tos", "/etc", "/var", "/usr", "/home", "/root", "/public" }
    for _, p in ipairs(FORBIDDEN) do
      if target == p or target:sub(1, #p + 1) == p .. "/" then
        o("Refusing to deploy onto '" .. target .. "' (would overwrite system).", T.error)
        o("Deploy only to an external mount, such as a second drive under /mnt.", T.dim)
        return
      end
    end

    if not F.exists(target) or not F.isDirectory(target) then
      o("Target does not exist or is not a directory: " .. target, T.error)
      return
    end

    o("Creating TOS install disk on " .. target .. " ...", T.title)

    -- System files to include on the install disk (#119/#156 —
    -- sourced from /tos/system_manifest.lua so deploy, verify, and
    -- installer all agree on the canonical file list instead of each
    -- carrying its own hand-maintained copy). Any file present in the
    -- manifest gets copied; if the manifest isn't readable we fall
    -- back to a minimal list that at least produces a bootable disk.
    local files = {}
    do
      local ok1, manifest = pcall(require, "system_manifest")
      -- What `strip` removed on purpose is not copied, and not an error: the
      -- new disk carries what this machine carries. (kernel/strip.lua)
      local isStripped = function() return false end
      if F.exists("/etc/stripped.cfg") then
        local okS, stripMod = pcall(require, "kernel.strip")
        if okS and type(stripMod) == "table" then isStripped = stripMod.isStripped end
      end
      local strippedN = 0
      if ok1 and type(manifest) == "table" then
        for _, entry in ipairs(manifest) do
          if type(entry) == "table" and type(entry.path) == "string" then
            if isStripped(entry.path) and not F.exists(entry.path) then
              strippedN = strippedN + 1
            else
              files[#files + 1] = entry.path
            end
          end
        end
      end
      if strippedN > 0 then
        o(string.format("  %d stripped file(s) are not copied (`strip list`).", strippedN), T.dim)
      end
      if #files == 0 then
        o("  WARN: system_manifest not loadable, using minimal file list", T.warning)
        files = {
          "/init.lua",
          "/tos/kernel/init.lua", "/tos/kernel/hal.lua",
          "/tos/kernel/event.lua", "/tos/kernel/process.lua",
          "/tos/kernel/fs.lua", "/tos/kernel/display.lua",
          "/tos/kernel/log.lua", "/tos/kernel/serialize.lua",
          "/tos/shell/init.lua",
        }
      end
    end

    --! FIT CHECK, BEFORE ANYTHING IS WRITTEN. The free space used to be
    --! printed "best-effort" and never compared, while the usage offered
    --! /mnt/floppy: a floppy is 512 KB and the release is ~1.35 MB on a
    --! managed disk, so the copy ran until the disk filled and printed a
    --! FAIL per file that did not make it. Priced the way install.lua's
    --! spaceNeeded does: each file's bytes, less what a file already at
    --! that path takes (a re-deploy overwrites it), plus OpenComputers'
    --! 512 B fileCost for each new file and directory. `deploy drive`
    --! has its own TBFS pre-flight. (test_deploy_mount_fits.lua)
    local FILE_COST = 512
    local need, seenDir = 0, {}
    local writes = {}
    for _, path in ipairs(files) do writes[#writes + 1] = path end
    writes[#writes + 1] = "/bios.lua"
    writes[#writes + 1] = "/install.lua"
    for _, path in ipairs(writes) do
      if F.exists(path) then
        local okS, sz = pcall(F.size, path)
        need = need + ((okS and tonumber(sz)) or 0)
        local dst = target .. path
        if F.exists(dst) then
          local okD, dsz = pcall(F.size, dst)
          need = need - ((okD and tonumber(dsz)) or 0)
        else
          need = need + FILE_COST
        end
        local d = path:match("^(.*)/[^/]+$")
        while d and d ~= "" and not seenDir[d] do
          seenDir[d] = true
          if not F.exists(target .. d) then need = need + FILE_COST end
          d = d:match("^(.*)/[^/]+$")
        end
      end
    end
    local free = F.spaceFree and F.spaceFree(target)
    if free then
      if need > free then
        o(string.format("TOS will not fit on %s: it needs %s, and %s is free.  "
          .. "[E-306 ERR_DRIVE_TOO_SMALL]", target, fmtSz(need), fmtSz(free)), T.error)
        o("Nothing was copied. A Tier 2 drive (2 MB) holds an install disk; a floppy "
          .. "(512 KB) does not.", T.dim)
        return
      end
      o(string.format(" Needs %s; %s free on the target", fmtSz(math.max(0, need)), fmtSz(free)),
        T.dim)
    end

    -- Directories to create on install media
    local dirs = {
      "/tos/", "/tos/kernel/", "/tos/kernel/net/", "/tos/shell/",
      "/tos/compat/", "/tos/peripheral/",
    }
    for _, d in ipairs(dirs) do
      F.makeDirectory(target .. d)
    end

    --! #MEM (pentest, Sep 2026) — copied, not read whole and written back:
    --! F.copy streams 4 KB blocks (fs.copyFile). The largest files this
    --! carries are 67-120 KB (extras, init, pkg, core, admin), and with the
    --! panels shell running a 192 KB machine has less than that free.
    local copied, failed, absent = 0, 0, {}
    for _, path in ipairs(files) do
      if F.exists(path) then
        local ok2, werr = F.copy(path, target .. path)
        if ok2 then copied = copied + 1
        else o("  FAIL " .. path .. ": " .. tostring(werr), T.error); failed = failed + 1 end
      else absent[#absent + 1] = path end
    end

    -- Copy bios.lua
    if F.exists("/bios.lua") then
      if F.copy("/bios.lua", target .. "/bios.lua") then copied = copied + 1
      else failed = failed + 1 end
    end

    -- Copy install.lua — the unified installer that auto-detects
    -- the install disk, copies files, runs the setup questionnaire,
    -- and offers to flash the BIOS on the target machine.
    if F.exists("/install.lua") then
      do   -- streamed, as above
        local ok3, werr = F.copy("/install.lua", target .. "/install.lua")
        if ok3 then
          copied = copied + 1
          o("  Copied install.lua (automated installer)", T.highlight)
        else
          o("  FAIL writing install.lua: " .. tostring(werr), T.error)
          failed = failed + 1
        end
      end
    else
      o("  WARNING: /install.lua not found on boot drive", T.error)
      o("  The install disk will not have an automated installer.", T.dim)
    end

    o("", T.fg)
    sayAbsent(o, absent)
    if failed == 0 then
      o("Install disk created: " .. copied .. " files", T.highlight)
      o("", T.fg)
      o("On the target machine (OpenOS), run:", T.dim)
      o("  # " .. target .. "/install.lua", T.fg)
      o("Or insert the disk and run: /mnt/<disk>/install.lua", T.dim)
    else
      o(copied .. " files copied, " .. failed .. " failed", T.error)
    end
  end
  C.chat = function(args, o)
    if helpers.needsTabs(S, o, "chat") then return end
    if not NM then o(require("shell.ext").noNetwork(), T.error); return end
    -- Chat is an app TAB now (stage 4): it stays open, and messages
    -- keep arriving (unread badge) while you work in other tabs.
    local ok2, chatApp = pcall(require, "shell.panels.chatapp")
    if not ok2 then o("Chat unavailable: " .. tostring(chatApp), T.error); return end
    chatApp.open(S)
  end

  -- A peer named the way `net` takes one: an alias, a full address, or a
  -- prefix that matches exactly one aliased address (net.aliases.resolve,
  -- "used by every network-aware command"). scp and rsh took the word as
  -- typed: on the headless machine `scp two:/public/hello.txt` answered
  -- "Peer is not TRUSTED" for the trusted, paired peer `net alias` had just
  -- named "two", while its full address worked. An unknown name is passed
  -- on unchanged, for the trust check to refuse. (test_scp_rsh_alias.lua)
  local function peerAddress(s)
    -- The numbers `net scan` prints, too: its own tip offers them.
    local okE, ext = pcall(require, "shell.ext")
    if okE and type(ext) == "table" and ext.resolvePeer then return ext.resolvePeer(s) end
    local A = _G._TOS and _G._TOS.net and _G._TOS.net.aliases
    if type(s) == "string" and A and A.resolve then
      local addr = A.resolve(s)
      if addr then return addr end
    end
    return s
  end

  -- `lua` lives here, not in admin.lua, since 2026-11-21: admin.lua had
  -- reached 76% of bootstrap.lua's 256 KB download cap as source, past
  -- test_install_bootstrap.lua's 75% headroom rule. Lazy loading is by
  -- file (commands.lua's category), so nothing else changes.
  -- What a root REPL (or one-liner) program may reach. Root-tier already,
  -- and every line run is logged.
  local REPL_CAPS = {
    ["fs.read"]=true, ["fs.write"]=true, ["compat.io"]=true,
    ["component"]=true, ["load"]=true, ["net"]=true,
    -- #SEC M21 — REPL is a debug tool; not all sessions need
    -- peripheral.modem/redstone/etc. Grant the gated caps too
    -- since this is root-tier already, but the audit log
    -- means each grant is attributable.
    ["peripheral.modem"]=true, ["peripheral.redstone"]=true,
    ["peripheral.robot"]=true, ["peripheral.inventory"]=true,
    ["peripheral.tape"]=true,
  }

  C.lua = function(args, o)
    -- A root debugging tool, sandboxed like any program — restrict to ROOT.
    -- #SEC M-7 — gate on the LIVE seat tier (rootOnly resolves the seat
    -- token's current session), not the cached S.userTier snapshot taken at
    -- panel construction. The cached value goes stale when a session is
    -- demoted/expires mid-session, which would otherwise leave a root REPL
    -- reachable after the principal lost root.
    if not rootOnly(o) then return end
    -- #SEC M21 — audit every REPL session entry. The REPL grants
    -- arbitrary code execution at root tier; operators need a log
    -- entry per session even when the operator IS root (post-hoc
    -- forensics, "who ran ad-hoc code yesterday at 23:14?").
    pcall(function()
      local logMod = require("kernel.log")
      if logMod and logMod.info then
        logMod.info("repl", "REPL session opened by " .. tostring(S.who or "?"))
      end
    end)
    --! `lua <code>`: the manual's one-liner form (§13.1, three examples).
    --! C.lua never read args, so `lua print(math.pi)` opened an empty REPL
    --! and printed nothing (audit 2026-11-15 C4, Ocelot). The code is the
    --! line as typed (S.curRest), so its quotes survive; expression first,
    --! so `lua 2^16` prints 65536, then as a statement.
    if args[1] then
      local src = helpers.codeArg(S, args, 1)
      pcall(function()
        local logMod = require("kernel.log")
        if logMod and logMod.info then
          logMod.info("repl", "[" .. tostring(S.who or "?") .. "] " .. src:sub(1, 120))
        end
      end)
      local env = makeProgramEnv{ name = "lua", caps = REPL_CAPS,
        stdout = function(line) o(line, T.fg) end }
      local compile = require("shell.progenv").load
      local fn, err = compile("return " .. src, "=lua", env)
      if not fn then fn, err = compile(src, "=lua", env) end
      if not fn then o("Error: " .. tostring(err), T.error); return end
      local res = table.pack(pcall(fn))
      local okSb, sbMod = pcall(require, "kernel.sandbox")
      if not res[1] then
        if not (okSb and type(sbMod) == "table" and sbMod.exitStatus
                and sbMod.exitStatus(res[2]) ~= nil) then
          o(tostring(res[2]), T.error)
        end
        return
      end
      if res.n > 1 then
        local vals = {}
        for i = 2, res.n do vals[#vals + 1] = tostring(res[i]) end
        o(table.concat(vals, "  "), T.highlight)
      end
      return
    end
    local replOpenedAt = computer.uptime()
    local W, H = S.W, S.H
    D.fill(1, 1, W, H, " ", T.fg, T.bg)
    D.fill(1, 1, W, 1, " ", T.bar_fg, T.bar_bg)
    D.set(1, 1, " Lua REPL  type 'exit' to quit", T.bar_fg, T.bar_bg)
    D.set(1, 1, " Lua REPL  'exit' to quit | blank line runs/cancels a block",
      T.bar_fg, T.bar_bg)
    local row   = 2
    local hist  = {}
    local tc = require("shell.panels.textcol")
    -- Wrapped: the end of a long answer was cut off at the edge.
    local function reout(text, color)
      for part in helpers.linesOf(tostring(text)) do
        for _, l in ipairs(helpers.wrapLine(part, W)) do
          if row > H - 1 then
            local gpu2 = D.getGpu()
            if gpu2 and gpu2.copy then gpu2.copy(1, 3, W, H-3, 0, -1) end
            D.fill(1, H-1, W, 1, " ", T.fg, T.bg)
            row = H - 1
          end
          D.set(1, row, l, color or T.fg, T.bg)
          row = row + 1
        end
      end
    end
    -- #REV (#13) — multi-line REPL. Lines accumulate into `chunkLines`; the
    -- buffer is run only once it compiles. An "unexpected <eof>" compile
    -- error means the statement is unfinished (open function/if/table/…), so
    -- we keep reading with a ">>" continuation prompt instead of erroring.
    -- A blank line force-runs (or cancels) the pending block.
    local function isIncomplete(err)
      return type(err) == "string" and err:find("<eof>", 1, true) ~= nil
    end
    local chunkLines = {}
    --! One env for the session. This built a new one per line, so `x = 5` was
    --! gone by the next prompt, and a function could never be called once it
    --! was defined. (test_lua_repl.lua)
    local replEnv
    local okQ, quitkey = pcall(require, "shell.quitkey")
    local quitting = false
    while true do
      if row > H - 1 then
        D.getGpu().copy(1, 3, W, H-3, 0, -1)
        D.fill(1, H-1, W, 1, " ", T.fg, T.bg)
        row = H - 1
      end
      local cont = #chunkLines > 0
      local prompt = cont and ">> " or "> "
      D.fill(1, row, W, 1, " ", T.fg, T.bg)
      D.set(1, row, prompt, T.highlight, T.bg)
      local buf  = ""
      local hidx2 = #hist + 1
      local px = #prompt + 1
      while true do
        D.fill(px, row, W - px + 1, 1, " ", T.fg, T.bg)
        local n = tc.cells(buf)
        D.set(px, row, tc.slice(buf, math.max(1, n + px + 1 - W), n) .. "_", T.fg, T.bg)
        local sig, _, ch2, co2 = deps.pullSignal()
        if sig == "key_down" then
          if okQ and quitkey.is(ch2, co2, true) then quitting = true; break
          elseif co2 == 28 then break
          elseif co2 == 14 then if #buf > 0 then buf = buf:sub(1, tc.prevCol(buf, #buf + 1) - 1) end
          elseif co2 == 200 then if hidx2 > 1 then hidx2 = hidx2 - 1 buf = hist[hidx2] or "" end
          elseif co2 == 208 then
            if hidx2 < #hist then hidx2 = hidx2 + 1 buf = hist[hidx2] or ""
            else hidx2 = #hist + 1 buf = "" end
          else buf = buf .. (tc.typed(ch2) or "") end
        elseif sig == "clipboard" and type(ch2) == "string" then
          -- A pasted multi-line block: split on newlines and queue each.
          buf = buf .. ch2:gsub("\r", "")
          local nl = buf:find("\n", 1, true)
          if nl then
            -- keep only the first line here; the rest replay as input below
            -- (simpler: collapse newlines to spaces so it still compiles)
            buf = buf:gsub("\n", " ")
          end
        end
      end
      row = row + 1

      -- Exit only when not mid-block, where the word could be code. The quit
      -- key is not code, so it leaves from anywhere.
      if quitting or ((buf == "exit" or buf == "quit") and not cont) then break end

      if buf == "" and not cont then
        -- blank line at top level: nothing to do
      elseif buf == "" and cont then
        -- blank line cancels the pending block
        chunkLines = {}
        reout("(cancelled)", T.dim)
      else
        chunkLines[#chunkLines + 1] = buf
        local src = table.concat(chunkLines, "\n")
        -- Try as an expression first (so `1+1` prints 2), then as a chunk.
        local fnTry, errExpr = load("return " .. src, "=repl", "t")
        if not fnTry then fnTry, errExpr = load(src, "=repl", "t") end
        if not fnTry and isIncomplete(errExpr) then
          -- Unfinished — keep reading more lines (>> prompt next iteration).
          goto repl_continue
        end
        -- Complete (compiled) or a real syntax error: this block is done.
        chunkLines = {}
        hist[#hist+1] = src
        -- #SEC M21 — log each executed REPL chunk so a compromised root
        -- account leaves a trail (first 120 chars; kernel log sanitizes).
        pcall(function()
          local logMod = require("kernel.log")
          if logMod and logMod.info then
            logMod.info("repl", "[" .. tostring(S.who or "?") .. "] " ..
              src:gsub("\n", " ; "):sub(1, 120))
          end
        end)
        replEnv = replEnv or makeProgramEnv{
          name = "repl",
          caps = REPL_CAPS,
          stdout = function(line) reout(line, T.fg) end,
        }
        -- Compile against the sandbox env (the earlier compile used no env
        -- purely to detect incompleteness). Expression form first so the
        -- value prints; then statement form.
        local compile = require("shell.progenv").load
        local fn3, err3 = compile("return " .. src, "=repl", replEnv)
        if not fn3 then fn3, err3 = compile(src, "=repl", replEnv) end
        if fn3 then
          local ok3, res = pcall(fn3)
          --! os.exit() ends the REPL, as it ends a program. It raises the
          --! sandbox's exit sentinel, which this pcall caught and printed:
          --! "exit nil", and the REPL carried on. (test_repl_os_exit.lua)
          local okSb, sbMod = pcall(require, "kernel.sandbox")
          local exited = not ok3 and okSb and type(sbMod) == "table"
            and sbMod.exitStatus and sbMod.exitStatus(res) ~= nil
          if exited then break end
          if ok3 then
            if res ~= nil then reout(tostring(res), T.highlight) end
          else reout(tostring(res), T.error) end
        else reout("Error: " .. tostring(err3), T.error) end
      end
      ::repl_continue::
    end
    -- #SEC M21 — log session close so the audit trail has matched pairs.
    pcall(function()
      local logMod = require("kernel.log")
      if logMod and logMod.info then
        logMod.info("repl", string.format("REPL session closed by %s (%.1fs, %d cmds)",
          tostring(S.who or "?"), computer.uptime() - replOpenedAt, #hist))
      end
    end)
    --! The command line does not know what was drawn: its prompt came back on
    --! the row it had before, in the middle of it. (test_lua_repl.lua)
    if deps.drawAll then pcall(deps.drawAll) end
  end


  -- ── Remote exec ───────────────────────────────────────
  C.rsh = function(args, o)
    if not adminOnly(o) then return end
    if not args[1] or not args[2] then
      o("Usage: rsh <peer> <lua>   e.g. rsh two print(1+2)", T.dim)
      o("  Code with | < or > in it: rsh two 'print(6 | 1)'", T.dim)
      return
    end
    if not NM then o(require("shell.ext").noNetwork(), T.error); return end
    local ok2, remoteMod = pcall(require, "kernel.net.remote")
    if not ok2 then o("Remote module unavailable", T.error); return end
    local addr, none = peerAddress(args[1])
    --! The Lua as typed (the executor's S.curRest), not args glued back
    --! together: the tokenizer had already taken " and ' as shell quotes,
    --! so `rsh 1 print("RESULT-"..(1+2))` reached the peer as
    --! print(RESULT-..(1+2)) (audit 2026-11-15 C5, Ocelot).
    local cmd = helpers.codeArg(S, args, 2)
    o("Executing on " .. addr:sub(1,8) .. "...", T.dim)
    local result, err = remoteMod.execute(addr, cmd)
    if result then o(result, T.fg)
    else
      o("Error: " .. tostring(err), T.error)
      -- "Peer is not TRUSTED" sends the operator to `net trust`, for a peer
      -- they have trusted and only named wrongly.
      if none then o(none, T.warning) end
    end
  end
  C.ssh = C.rsh

  -- ── File transfer ─────────────────────────────────────
  C.scp = function(args, o)
    if not adminOnly(o) then return end
    if not args[1] or not args[2] then
      -- Download only: fileshare serves a peer's /public, and nothing
      -- receives an upload. The usage offered `scp <local> <addr>:<remote>`
      -- as well, which only printed this usage again.
      o("Usage: scp <peer>:<remote_path> <local_path>", T.dim)
      o("  Copies a file from a TRUSTED peer's /public.", T.dim)
      return
    end
    if not NM then o(require("shell.ext").noNetwork(), T.error); return end
    local ok2, transferMod = pcall(require, "kernel.net.transfer")
    if not ok2 then o("Transfer module unavailable", T.error); return end
    -- Parse address:path format
    local name, rpath = args[1]:match("^([^:]+):(.+)$")
    if name then
      -- Download: scp peer:remote local
      local addr, none = peerAddress(name)
      local lpath = rp(args[2])
      o("Downloading " .. rpath .. " from " .. name
        .. (addr ~= name and (" (" .. addr:sub(1, 8) .. ")") or "") .. "...", T.dim)
      local ok3, err = transferMod.request(addr, rpath, lpath)
      if ok3 then
        refreshBrowser()
        o("Downloaded: " .. rpath .. " -> " .. lpath, T.highlight)
      else
        o("Transfer failed: " .. tostring(err), T.error)
        if none then o(none, T.warning) end
      end
    else
      o("Usage: scp <peer>:<remote_path> <local_path>", T.dim)
    end
  end
  C.share = C.scp

  -- ── Screen switching ──────────────────────────────────
  --! Copy-on-write root. kernel/cowfs.lua has the mechanism, `man overlay` when
  --! to want it. Root, all of it: this decides what `/` is.
  C.overlay = function(args, o)
    if not rootOnly(o) then return end
    local okC, cowfs = pcall(require, "kernel.cowfs")
    if not okC then o("Overlays are not on this install.", T.error); return end
    local sub = (args[1] or "status"):lower()
    local now = _G._TOS.overlay
    local running = now and now.root
    local real = running and now.lower or require("kernel.fs").rootProxy()

    if sub == "status" then
      if running then
        local c = now.root.changes()
        o(string.format("Root overlay: writes land on %s%s", now.disk:sub(1, 8),
          now.reset and ", forgotten at every boot" or ""), T.highlight)
        o(#c .. " change(s) so far. 'overlay changes' lists them.", T.dim)
      elseif now and now.missing then
        o("The overlay's disk " .. tostring(now.missing):sub(1, 8) .. " is not here.", T.error)
        o("This is the real root, and every write is permanent.", T.warning)
      else
        o("No overlay: writes land on the real root.", T.fg)
        o("Usage: overlay on <disk> [--reset] | off | changes | merge | drop", T.dim)
      end
      -- What is set for the next boot, when that is something else. A read-only
      -- root is asked at each boot instead.
      local disk, reset = cowfs.config(real)
      local cur = running and now.disk or (now and now.missing) or nil
      if real.isReadOnly and real.isReadOnly() then cur = disk end
      if disk ~= cur or (disk and running and (reset or false) ~= (now.reset or false)) then
        o(not disk and "From the next boot: no overlay."
          or string.format("From the next boot: writes land on %s%s.", disk:sub(1, 8),
            reset and " and are forgotten at every boot" or ""), T.highlight)
      end

    elseif sub == "on" then
      local ref, reset
      for i = 2, #args do
        if args[i] == "--reset" then reset = true
        elseif args[i]:sub(1, 1) == "-" then
          o("Unknown option '" .. args[i] .. "'. Nothing was done.", T.error)
          return
        else ref = args[i] end
      end
      if not ref then o("Usage: overlay on <disk> [--reset]", T.dim); return end
      local disk, why, several = helpers.findDisk(S, ref)
      if not disk then
        o(several and ("Several disks match: " .. ref)
          or why:find("is a pool", 1, true) and why .. "."
          or ("No disk matches: " .. ref), T.error)
        return
      end
      local px = component.proxy(disk)
      if disk == real.address or disk == computer.tmpAddress() then
        o("That disk cannot hold the writes: it is what they would change, or it is tmpfs.", T.error)
      elseif px.isReadOnly() then
        o("That disk is read-only.", T.error)
      elseif real.isReadOnly and real.isReadOnly() then
        o("The real root is read-only, so this is chosen at each boot instead.", T.warning)
      else
        local ok2, err2 = cowfs.saveConfig(real, disk, reset)
        if not ok2 then o(tostring(err2), T.error); return end
        o("From the next boot, writes land on " .. disk:sub(1, 8)
          .. (reset and " and are forgotten at every boot." or "."), T.highlight)
        o("It is no longer mounted from then on: whoever can write it can change the kernel.", T.dim)
      end

    elseif sub == "off" then
      if not real.exists(cowfs.CONFIG) then o("No overlay is set.", T.dim); return end
      real.remove(cowfs.CONFIG)
      o("From the next boot this is the real root. What is in the layer stays there.", T.highlight)

    elseif not running then
      o("There is no overlay running.", T.dim)

    elseif sub == "changes" then
      local list = now.root.changes()
      for _, c in ipairs(list) do o((c.removed and "- " or "+ ") .. c.path, T.fg) end
      o(#list .. " change(s).", T.dim)

    elseif sub == "merge" then
      if now.lower.isReadOnly and now.lower.isReadOnly() then
        o("The real root is read-only, so there is nothing to merge into.", T.error)
        o("Install to a writable disk from the boot offer instead.", T.dim)
        return
      end
      local n, err3 = cowfs.merge(now)
      if not n then
        o("Stopped: " .. tostring(err3) .. ". Nothing was lost, and this can be run again.", T.error)
        return
      end
      cowfs.drop(now)
      o(n .. " change(s) written to the real root.", T.highlight)
      local open = 0
      for _ in pairs(now.left or {}) do open = open + 1 end
      if open > 0 then
        o(open .. " of them in use and still in the layer too. Run this again when nothing has them open.", T.dim)
      end

    elseif sub == "drop" then
      local ok3, err4 = cowfs.drop(now)
      if not ok3 then o(tostring(err4), T.error); return end
      o("Everything in the layer goes at the next boot.", T.highlight)

    else
      o("Usage: overlay on <disk> [--reset] | off | changes | merge | drop", T.dim)
    end
  end

  -- strip — feature groups off the base image, and back (kernel/strip.lua).
  -- The operator's 2026-08-11 decision: what a machine carries is chosen in
  -- game, once it has done its job a while, and TOS strips itself.
  C.strip = function(args, o)
    if not rootOnly(o) then return end
    local okS, stripMod = pcall(require, "kernel.strip")
    if not okS then o("Stripping is not on this install.", T.error); return end
    local sub = (args[1] or "list"):lower()
    local flags, rest = {}, {}
    local i = 2
    while i <= #args do
      local a = tostring(args[i])
      if a == "--from" then flags.from = args[i + 1]; i = i + 1   -- takes the mount
      elseif a:sub(1, 2) == "--" then flags[a:sub(3)] = true
      else rest[#rest + 1] = a end
      i = i + 1
    end

    if sub == "list" then
      local rows = stripMod.list()
      if #rows == 0 then o("This install defines no feature groups.", T.dim); return end
      o(string.format(" %-10s %5s %9s  %s", "Group", "Files", "On disk", "State"), T.title)
      for _, r in ipairs(rows) do
        local state = r.stripped and "stripped" or (r.present == r.files and "here"
          or string.format("%d of %d here", r.present, r.files))
        o(string.format(" %-10s %5d %8dK  %s", r.name, r.files, math.ceil(r.bytes / 1024), state),
          r.stripped and T.dim or T.fg)
      end
      o("'strip <group>' takes one off; 'strip restore <group>' puts it back.", T.dim)

    elseif sub == "restore" then
      local name = rest[1]
      if not name then
        o("Usage: strip restore <group> [--from <mount>] [--online [--unanchored]]", T.dim)
        return
      end
      if flags.from == true or flags.from == "" then
        o("--from needs the mount of a TOS disk, e.g. --from /mnt/disk_5e55", T.error); return
      end
      local at = flags.from and helpers.findMount(S, flags.from)
      local okR, rep = stripMod.restore(nil, name, { online = flags.online,
        unanchored = flags.unanchored,
        from = at and at.mountPoint or flags.from and rp(flags.from) or nil,
        unverified = flags.unverified })
      if okR == false and type(rep) == "string" then o(rep, T.error); return end
      for _, l in ipairs(rep.lines or {}) do o(tostring(l.text), T.dim) end
      if okR then
        o(string.format("'%s' is back: %d file(s).", name, rep.restored), T.highlight)
      else
        o(string.format("%d file(s) of '%s' are still not here:", #rep.missing, name), T.warning)
        for i = 1, math.min(#rep.missing, 8) do o("  " .. rep.missing[i], T.warning) end
        o("Bring them from a TOS disk with 'strip restore " .. name .. " --from <mount>',", T.dim)
        o("or from the published release with '--online' (an internet card).", T.dim)
      end

    else
      local name = sub
      local groups = stripMod.groups()
      if not groups[name] then
        o("No feature group called '" .. name .. "'. 'strip list' shows them.", T.error)
        return
      end
      local nFiles = #groups[name]
      -- Refuse what cannot go ahead BEFORE asking anyone to confirm it.
      local can, cannot = stripMod.check(nil, name, { noCopy = flags["no-copy"] })
      if not can then o(tostring(cannot), T.error); return end
      --! DESTRUCTIVE, AND IT SAYS SO IN THOSE WORDS (the design's rule), and
      --! the word must be typed: a stripped group comes back only from
      --! SRM's copies, the network or an install disk.
      local msg = string.format("Strip '%s': delete its %d file(s) from this machine.\n\n"
        .. "This is destructive. It comes back only from a TOS disk ('strip restore %s "
        .. "--from <mount>') or the network ('--online').", name, nFiles, name)
      local yes
      if confirmTyped then
        yes = confirmTyped(msg, "strip", { title = "Strip a feature group", style = "warning",
          yes = "Strip", no = "Keep" })
      elseif confirmBox then
        yes = confirmBox(msg, { title = "Strip a feature group", yes = "Strip", no = "Keep" })
      end
      if not yes then o("Nothing was stripped.", T.dim); return end
      local okX, rep = stripMod.strip(nil, name, { noCopy = flags["no-copy"] })
      if not okX then o(tostring(rep), T.error); return end
      o(string.format("Stripped '%s': %d file(s), about %dK freed.", name, rep.removed,
        math.ceil(rep.freed / 1024)), T.highlight)
      if #rep.failed > 0 then
        o(#rep.failed .. " file(s) could not be removed: " .. table.concat(rep.failed, ", "), T.warning)
      end
      o("Reboot to run without it. 'strip restore " .. name .. "' puts it back.", T.dim)
    end
  end

  C.screen = function(args, o)
    local ok2, screenMod = pcall(require, "kernel.screen")
    if not ok2 then o("Screen module unavailable", T.error); return end
    if args[1] == "res" then
      -- Show or change the screen resolution policy. With no value it reports
      -- current/max/blocks + the configured policy. With a value it writes the
      -- policy to config (authoritative next boot) and applies it live now.
      local gpu = D.getGpu and D.getGpu()
      local curW, curH = D.getSize()
      local maxW, maxH = curW, curH
      if gpu then local okM, mw, mh = pcall(gpu.maxResolution); if okM and mw then maxW, maxH = mw, mh end end
      local cfg = K.getConfig and K.getConfig()
      local val = args[2]
      if not val then
        o("=== Screen Resolution ===", T.title)
        o(string.format("Current : %dx%d", curW or 0, curH or 0), T.fg)
        o(string.format("Maximum : %dx%d", maxW or 0, maxH or 0), T.dim)
        if gpu and gpu.getScreen then
          local okS, s = pcall(gpu.getScreen)
          if okS and type(s) == "string" then
            local okA, aw, ah = pcall(require("component").invoke, s, "getAspectRatio")
            if okA and aw then o(string.format("Blocks  : %dx%d (physical)", aw, ah), T.dim) end
          end
        end
        o("Policy  : " .. ((cfg and cfg.get and cfg.get("screenRes")) or "auto"), T.fg)
        o("Set: screen res <auto|max|WxH>   (e.g. screen res 80x25)", T.dim)
        return
      end
      if not adminOnly(o) then return end
      local vl = tostring(val):lower()
      if vl ~= "auto" and vl ~= "max" and not vl:match("^%d+%s*[x×]%s*%d+$") then
        o("Usage: screen res <auto|max|WxH>", T.error); return
      end
      local ww, wh = vl:match("^(%d+)%D+(%d+)$")
      if ww and (tonumber(ww) < screenMod.MIN_W or tonumber(wh) < screenMod.MIN_H) then
        o(string.format("%s is too small for TOS to draw on. The smallest is %dx%d.",
          vl, screenMod.MIN_W, screenMod.MIN_H), T.error)
        return
      end
      local saved, why = true, nil
      if cfg and cfg.set then cfg.set("screenRes", vl); saved, why = helpers.saveConfig(cfg) end
      -- Apply live to THIS seat: refresh the policy from config, fit the
      -- display, re-fit the panels layout to the new size, and redraw.
      screenMod.setPolicy(screenMod.specFromConfig(cfg))
      local w, h, note = screenMod.fitDisplay(S.displayIdx)
      local okSM, SM = pcall(require, "shell.panels.state")
      if okSM and SM and SM.recomputeLayout then SM.recomputeLayout(S) end
      if deps.drawAll then pcall(deps.drawAll) end
      o(string.format("Resolution -> %dx%d (policy '%s')", w or curW or 0, h or curH or 0, vl), T.highlight)
      if note then o(note, T.warning) end
      if saved then o("Applied now and saved for next boot.", T.dim)
      else o("Applied now. " .. tostring(why), T.warning) end
      return
    end
    if args[1] == "list" or not args[1] then
      local screens = screenMod.list()
      if #screens == 0 then o("No displays", T.dim); return end
      for _, s in ipairs(screens) do
        local mark = s.active and " * " or "   "
        o(string.format("%s%d: %s (%dx%d %d-bit)", mark, s.index, s.label, s.w, s.h, s.depth), T.fg)
      end
    elseif args[1] == "next" then
      screenMod.next()
      o("Switched to: " .. screenMod.active().label, T.highlight)
    elseif tonumber(args[1]) then
      if screenMod.setActive(tonumber(args[1])) then
        o("Switched to screen " .. args[1], T.highlight)
      else o("Invalid screen index", T.error) end
    else
      o("Usage: screen [list|next|<index>|res [auto|max|WxH]]", T.dim)
    end
  end
  local function ext(name)
    return function(args, o)
      local ok2, m2 = pcall(require, "shell.ext")
      if ok2 and m2[name] then
        --! S.st now, not as this file found it: `sudo hostname x` was refused
        --! as "requires admin", and an admin was refused ever after a sudo had
        --! loaded the file. (test_sudo_token.lua)
        m2[name](args, { K=K, E=E, P=P, F=F, D=D, U=U, o=o, st=S.st,
                        computer=computer, cwd=S.cwd })
      else
        if name == "logout" then E.push("tos_logout", S.displayIdx)
        else o("Extension unavailable (low RAM?)", T.error) end
      end
    end
  end
  for _, n in ipairs({ "net", "ping", "hostname", "config", "battery", "audio" }) do
    C[n] = ext(n)
  end

end
