-- SPDX-License-Identifier: GPL-3.0-or-later
-- Copyright (C) 2026 Discover! Interactive
-- ╔══════════════════════════════════════════════════════════╗
-- ║  TOS Kernel - System Monitor helpers (pure)                ║
-- ║                                                            ║
-- ║  What every view of the processes shares, and `mem` too:   ║
-- ║  what a process is called, who may act on it, the memory   ║
-- ║  bar, a service's state in words. The tree itself, which   ║
-- ║  is much more, is kernel.proctree, loaded when it is shown.║
-- ╚══════════════════════════════════════════════════════════╝

local monitor = {}

-- Human description of a process from its structured name / source / owner.
-- The kernel spawns processes with machine names (login@N, shell:user@N) and
-- source="kernel" — operators shouldn't have to decode those. Pure.
function monitor.describe(p)
  local name = (p and p.name) or "?"
  local seat = name:match("^login@(%d+)$")
  if seat then return "Login broker — seat " .. seat end
  local shUser, shSeat = name:match("^shell:(.+)@(%d+)$")
  if shUser then return "Shell — " .. shUser .. " (seat " .. shSeat .. ")" end
  local prog = name:match("^prog:(.+)@%d+$")
  if prog then return prog end
  if name:match("^monitor@%d+$") then return "Monitor" end
  local bg = name:match("^bg:(.+)$")
  if bg then return bg .. "  (bg)" end
  local job = name:match("^cron:(.+)$")
  if job then return job .. "  (scheduled)" end
  if p and (p.user == "_kernel_" or p.source == "kernel") then
    return name .. "  (kernel)"
  end
  return name
end

-- A text memory/▮ bar: `width` cells, filled in proportion to used/total.
-- Returns "????" when total is unknown. Pure.
function monitor.memBar(used, total, width)
  width = math.max(1, math.floor(width or 10))
  if not total or total <= 0 then return string.rep("?", width) end
  local frac = (used or 0) / total
  if frac < 0 then frac = 0 elseif frac > 1 then frac = 1 end
  local filled = math.floor(frac * width + 0.5)
  if filled > width then filled = width end
  return string.rep("#", filled) .. string.rep("-", width - filled)
end

-- Compact uptime: 1h23m / 4m05s / 37s. Pure.
function monitor.fmtUptime(sec)
  sec = math.floor(tonumber(sec) or 0)
  if sec < 0 then sec = 0 end
  local h = math.floor(sec / 3600)
  local m = math.floor((sec % 3600) / 60)
  local s = sec % 60
  if h > 0 then return string.format("%dh%02dm", h, m) end
  if m > 0 then return string.format("%dm%02ds", m, s) end
  return string.format("%ds", s)
end

--- One service's state in words, for every view that lists services. A
--- service whose need is missing (rc's `needs`, e.g. no network card) was
--- never loaded and cannot be started; the Monitor tab, the CLI switcher and
--- this text listing each said "stopped", while `service` said why.
--- (test_monitor.lua)
function monitor.svcStatus(s)
  s = s or {}
  if s.running then return "running" end
  if s.unavailable then return "not loaded: " .. tostring(s.unavailable) end
  if s.enabled == false then return "disabled" end
  return "stopped"
end

--- Start a stopped service or stop a running one, for the Monitor tab and
--- the CLI switcher. Returns true, or false and the reason. rc.start and
--- rc.stop REFUSE by returning (false, why); both callers used to treat any
--- call that did not raise as done, so Enter on a service that could not
--- load said "Starting 10-discoveryd" and logged "Started" for a service
--- that never ran. (test_monitor.lua)
function monitor.svcToggle(rcMod, s, who)
  local verb = s.running and "stop" or "start"
  local fn = rcMod and rcMod[verb]
  local okCall, okAct, why
  if fn then okCall, okAct, why = pcall(fn, s.name) end
  local done = okCall == true and okAct ~= false and okAct ~= nil
  local err = (not fn and "rc unavailable") or (not okCall and tostring(okAct))
    or tostring(why or "refused")
  local okL, log = pcall(require, "kernel.log")
  if okL and log and log.info then
    log.info("kernel", (done and ((s.running and "Stopped ") or "Started ")
      or ("Could not " .. verb .. " ")) .. tostring(s.name) .. " from monitor by "
      .. tostring(who or "kernel") .. (done and "" or (": " .. err)))
  end
  if done then return true end
  return false, err
end

-- May a seat principal kill/TSR a given proc.list() entry? One policy for
-- BOTH monitor surfaces (the Ctrl+T switcher and the Monitor app tab), so
-- they can't drift: root → anything; admin → same-display (or unbound);
-- everyone else → their own processes only. Kernel processes are immune
-- unless the caller is root. Pure.
function monitor.canAct(seatTier, seatUser, displayIdx, p)
  if (seatTier or 0) >= 3 then return true end
  if p.user == "_kernel_" then return false end
  if (seatTier or 0) >= 2 then
    return (not p.display) or p.display == displayIdx
  end
  return p.user ~= nil and p.user == seatUser
end

return monitor
