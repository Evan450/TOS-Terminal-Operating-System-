-- SPDX-License-Identifier: GPL-3.0-or-later
-- Copyright (C) 2026 Discover! Interactive
-- ╔══════════════════════════════════════════════════════════════╗
-- ║  TOS Shell — the launcher                                    ║
-- ║                                                              ║
-- ║  Picks an interface and hands the seat to it. TOS has two,   ║
-- ║  and they run the SAME commands:                             ║
-- ║                                                              ║
-- ║    shell/panels/   the full panels TUI (default)             ║
-- ║    shell/cli.lua   the command line                          ║
-- ║                                                              ║
-- ║  Either can hand over to the other at any time — `cli` and   ║
-- ║  `tui`, or the quit menu's CLI Mode — so this file loops     ║
-- ║  between them until one of them actually exits.              ║
-- ║                                                              ║
-- ║  THE CLI USED TO LIVE HERE, as ~1,150 lines of hand-rolled   ║
-- ║  commands: a second implementation of ls, cat, pkg, useradd  ║
-- ║  and eighty more, sitting alongside the panels shell's own.  ║
-- ║  Measured before this change it had 85 commands against the  ║
-- ║  TUI's 124, so 45 things you could do in the full interface  ║
-- ║  simply did not exist at the prompt.                         ║
-- ║                                                              ║
-- ║  The gap was the symptom; two command tables was the cause,  ║
-- ║  and hand-writing 45 more entries would have re-armed it for ║
-- ║  the next commit. shell/cli.lua now dispatches through the   ║
-- ║  same registry the panels shell uses, loading its categories ║
-- ║  on first touch — so the CLI came out both fully capable AND ║
-- ║  cheaper to start than the copy it replaced.                 ║
-- ╚══════════════════════════════════════════════════════════════╝

local computer = require("computer")
local S = {}

--! #SEC — ONE SEAT PER RUN, AND NOTHING ABOUT IT IN THE MODULE. The kernel
--! loads this file once and runs it for every seat, and the session, the
--! name, the screen and the folder were module-level: whoever's had logged
--! in LAST. A USER who typed `tui` or `cli` after root had logged in on
--! another screen got root's session, on root's screen. What S.run works out
--! goes in `seat`, and is handed on from there.
--! (test_switch_two_seats.lua)

-- Boot Settings → Interface, resolved once per session. "split" asks for
-- the pre-merge panels: a Shell tab and a separate Desktop tab, with F2
-- cycling between them. It is an escape hatch, not a second design — the
-- merged Home is the default and everything is written against it.
-- Unset, bootcfg picks from installed memory, which is why it gets it.
local function installedKB()
  local ok, total = pcall(computer.totalMemory)
  return (ok and type(total) == "number") and math.floor(total / 1024) or nil
end

local function uiShape()
  local okB, bcM = pcall(require, "kernel.bootcfg")
  local cfg = _G._TOS and _G._TOS.bootcfg
  if okB and bcM and bcM.ui then return bcM.ui(cfg, installedKB()) end
  return "home"
end

local function ctx(seat)
  -- The interface that handed over left the folder it was in.
  local at = seat.login.cwd
  if at and seat.F.isDirectory(at) then seat.cwd = at end
  return { K = seat.K, E = seat.E, P = seat.P, F = seat.F, D = seat.D, U = seat.U,
           SC = seat.SC, NM = seat.NM,
           cwd = seat.cwd, who = seat.who, W = seat.W, H = seat.H, st = seat.st,
           uiSplit = uiShape() == "split",
           -- #FIX (round 4) — thread the seat index. Without it the
           -- panels state had S.displayIdx = nil, so `logout` pushed a
           -- seatless tos_logout, which the kernel used to treat as a
           -- GLOBAL logout -> kernel loop exit -> POWER OFF.
           displayIdx = seat.displayIdx,
           login = seat.login,
           autoCLI = seat.autoCLI,
           tuiFailed = seat.tuiFailed }
end

--- Run the command-line shell. Returns "tui" to hand back, or anything
--- else to end the session.
local function runCLI(seat)
  local D = seat.D
  local okC, cliMod = pcall(require, "shell.cli")
  if not okC then
    -- There is nothing to fall back TO from here: the CLI IS the
    -- fallback. Say what broke and end the session — the emergency
    -- terminal is the layer below this one, it shares none of these
    -- dependencies, and that is exactly why it exists.
    D.clear(D.c("bg"))
    D.set(1, 2, "CLI unavailable: " .. tostring(cliMod), D.c("error"), D.c("bg"))
    D.set(1, 3, "Reboot and hold S at POST for Safe Mode.", D.c("warning"), D.c("bg"))
    computer.pullSignal(5)
    return "logout"
  end
  -- Hand over why the full interface failed, once: the CLI prints it
  -- where it stays, and a later failure sets it again.
  local c = ctx(seat)
  seat.tuiFailed = nil
  return cliMod.run(c)
end

--- Run the panels TUI. Returns "cli" to hand over, nil if it could not
--- load at all, or anything else to end the session.
local function runTUI(seat)
  local D = seat.D
  local ok, pm = pcall(require, "shell.panels")
  if not ok then
    D.clear(D.c("bg"))
    D.set(1, 2, "WARNING: TUI unavailable (" .. tostring(pm) .. ")", D.c("error"), D.c("bg"))
    D.set(1, 3, "Falling back to the command line.", D.c("warning"), D.c("bg"))
    computer.pullSignal(2)
    -- That warning lasts two seconds at most (any signal ends the wait)
    -- before the CLI's banner replaces it. Seen on the headless machine
    -- with the panels tree broken: the seat landed in a working CLI that
    -- never said why, and `tui` just showed the same banner again. So
    -- the reason goes to the CLI too. (test_tui_failure_reported.lua)
    seat.tuiFailed = tostring(pm)
    return nil
  end
  return pm.run(ctx(seat))
end

-- ── Entry point ──────────────────────────────────────────
function S.run(k, token)
  local P, U = k.getProc(), k.getUsers()
  -- Use securefs so every user-initiated FS op goes through ACL checks.
  local F, D = k.getSecureFS() or k.getFS(), k.getDisplay()
  local seat = { K = k, st = token, E = k.getEvent(), P = P, F = F, D = D, U = U,
                 SC = k.getConfig(), NM = k.getNet(),
                 -- nil on a single display / the global kernel.
                 displayIdx = k.getDisplayIdx and k.getDisplayIdx() or nil }
  seat.W, seat.H = D.getSize()
  local who = "root"
  if U and token then local s = U.getSession(token); if s then who = s.user end end
  local cwd = "/home/" .. who
  if not F.exists(cwd) then cwd = "/" end
  -- This user's HOME, not the system default of /. Children inherit it.
  do
    local okE, envMod = pcall(require, "kernel.env")
    if okE and type(envMod) == "table" and envMod.write and P and P.current then
      envMod.write(P.current(), "HOME", who == "root" and "/root" or ("/home/" .. who))
    end
  end
  --! What `profile` keeps for this login: the folder, the variables, the
  --! prompt and the startup commands. The kernel has set the theme and the
  --! language by now; the rest was saved, shown back and never used by
  --! anything. The commands are a table both shells share, so whichever
  --! runs them empties it and `cli` / `tui` does not run them again. A safe
  --! boot leaves them out: it is the way back in when one of them breaks
  --! the login. (test_profile_login.lua)
  local login = { notes = {} }
  local pmod = _G._TOS and _G._TOS.profile
  local okL, p = pcall(function() return pmod.load(U.getSession(token)) end)
  if okL and type(p) == "table" then
    login.prompt, login.startup = p.prompt, p.startup
    if p.cwd and F.isDirectory(p.cwd) then cwd = p.cwd
    elseif p.cwd then
      login.notes[1] = "Your profile starts in " .. p.cwd .. ", which is not there."
    end
    local okE, envMod = pcall(require, "kernel.env")
    for name, v in pairs(okE and p.env or {}) do envMod.write(P.current(), name, v) end
    if _G._TOS.pkgDispatchDisabled and #(p.startup or {}) > 0 then
      login.startup = nil
      table.insert(login.notes, "Safe Mode: your startup commands were not run.")
    end
  end
  seat.who, seat.cwd, seat.login = who, cwd, login

  -- Operator startup-interface knob (Boot Settings → Interface): "cli"
  -- boots every seat straight to the command line — no panels parse or
  -- load at login, which is the lightest-RAM startup there is. `tui`
  -- still opens the full interface on demand, so it is a default and
  -- never a lockout.
  local shape, chosen = uiShape()
  local mode = (shape == "cli") and "cli" or "tui"
  -- The CLI because the panels would not fit, not because anyone asked:
  -- the CLI says so once, with the numbers and the way round it.
  if mode == "cli" and chosen == "auto" then
    local okB, bcM = pcall(require, "kernel.bootcfg")
    seat.autoCLI = { haveKB = installedKB(), needKB = okB and bcM.PANELS_MIN_KB or nil }
  end

  -- Bounce between the two interfaces until one of them ends the
  -- session. A guard on the count because a handoff loop with no exit
  -- would spin the seat forever with nothing on screen to say why —
  -- and the operator would have no way to interrupt it.
  for _ = 1, 64 do
    local code
    if mode == "cli" then
      code = runCLI(seat)
      if code == "tui" then mode = "tui" else return end
    else
      code = runTUI(seat)
      if code == "cli" or code == nil then mode = "cli" else return end
    end
  end
  -- Fell out of the bounce guard: treat as end of session rather than
  -- leaving the seat in an interface nobody asked for.
end

return S
