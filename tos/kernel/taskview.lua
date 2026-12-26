-- SPDX-License-Identifier: GPL-3.0-or-later
-- Copyright (C) 2026 Discover! Interactive
-- ╔══════════════════════════════════════════════════════════╗
-- ║  TOS Kernel - The Monitor where there are no tabs          ║
-- ║                                                            ║
-- ║  What Ctrl+T opens at the command line, in the kiosk and   ║
-- ║  over a program: the same tree as the panels' Monitor tab  ║
-- ║  (kernel.proctree), on the whole screen. Its own file, so  ║
-- ║  that a machine nobody asks for it does not carry it.      ║
-- ╚══════════════════════════════════════════════════════════╝

local computer = require("computer")
local mon  = require("kernel.monitor")
local tree = require("kernel.proctree")

local M = {}

--- Show it on `dsp` until it is closed. Returns the PID switched to, if any.
---   dsp, displayIdx   the seat's display
---   sess              the seat's session: what is seen and allowed
---   opts.pull         waits for a signal (coroutine.yield in a process)
---   opts.fgPID        the seat's shell, which is marked and never killed
---   opts.selfPid      the Monitor's own process, left out of the list
--! The session comes from the kernel's hotkey, not from a program: with no
--! process calling, proc.kill would take every order as the kernel's own.
--! monitor.canAct is what says no here.
function M.run(dsp, displayIdx, sess, opts)
  local proc = require("kernel.process")
  local log = require("kernel.log")
  local W, H = dsp.getSize()
  local T = dsp.getTheme()
  local ascii = dsp.isMonochrome and dsp.isMonochrome() or false
  local user, tier = sess and sess.user or nil, sess and sess.tier or 0
  local pull = opts.pull or function() return computer.pullSignal(0.5) end
  local front = opts.fgPID or proc.getForeground(displayIdx)

  -- Inside the frame: the vitals, the heading, the list, a line about what is
  -- selected (more of them on a screen with room), the keys.
  local inW = W - 2
  local about = H >= 40 and 6 or H >= 22 and 3 or 1
  local listTop, listH = 4, math.max(1, H - 5 - about)

  local all, rows = {}, {}
  local open, memo = {}, {}
  local at, sel, scroll = nil, 1, 0       -- at: the id of the selected row
  local seen = 0                          -- when the machine was looked at last
  local note, ask

  local function fold()
    rows = tree.fold(all, open, ascii)
    sel = math.max(1, math.min(sel, #rows))
    for i, r in ipairs(rows) do if r.id == at then sel = i; break end end
    at = rows[sel] and rows[sel].id
    if sel <= scroll then scroll = sel - 1 end
    if sel > scroll + listH then scroll = sel - listH end
    scroll = math.max(0, math.min(scroll, #rows - listH))
  end
  local function look()
    seen = computer.uptime()
    all = tree.gather({ seat = displayIdx, session = sess, front = front,
      hide = opts.selfPid, small = H < 22 })
    tree.shares(all, memo)
    fold()
  end

  look()
  if #all < 2 then return end      -- the kernel alone: nothing to choose from
  for _, r in ipairs(all) do if r.pid == front then at = r.id end end
  fold()

  dsp.dbox(1, 1, W, H, "System Monitor", { border = T.border, bg = T.panel_bg, title = T.title })

  local function put(y, text, fg, bg)
    dsp.set(2, y, tree.pad(text, inW), fg, bg or T.panel_bg)
  end
  local function draw()
    put(2, " " .. tree.vitals(all, inW), T.fg)
    put(3, tree.head(inW), T.dim)
    for i = 1, listH do
      local r = rows[scroll + i]
      if not r then put(listTop + i - 1, "", T.fg)
      elseif scroll + i == sel then put(listTop + i - 1, tree.line(r, inW), T.sel_fg, T.sel_bg)
      else
        put(listTop + i - 1, tree.line(r, inW), (r.isFg or r.running) and T.highlight
          or (r.kind == "proc" and not r.tsr) and T.fg or T.dim)
      end
    end
    local r = rows[sel]
    local said = note and { note } or ask and { ask.text } or tree.wrap(tree.detail(r), inW - 2)
    for i = 1, about do
      put(listTop + listH + i - 1, " " .. (said[i] or ""), (note and (T.error or T.fg)) or (ask and T.title) or T.dim)
    end
    local act = r.kind == "svc" and "Enter start/stop" or r.kind == "proc" and "Enter go  K kill  T TSR" or ""
    put(H - 1, " " .. act .. "  ←→ fold  ^Q close", T.dim)
  end

  -- The shell's own PID is refused here as in proctree.act: it is what the
  -- seat goes back to.
  local function kill(r, whole)
    local ok, err = tree.kill(r.pid, r.name, user)
    if not ok then note = tostring(err)
    elseif whole then
      --! As the list is now, not as it was when the question went up: with the
      --! old count, "Y all 3" ended the rows after a branch that had got
      --! smaller meanwhile. (test_proctree.lua)
      for i = #all, 1, -1 do                -- beneath it, the last first
        if all[i].id == r.id then
          for j = i + all[i].under, i + 1, -1 do
            local k = all[j]
            if k.kind == "proc" and k.canAct and k.pid ~= front then tree.kill(k.pid, k.name, user) end
          end
          break
        end
      end
    end
    look()
  end

  draw()
  while true do
    local sig, _, ch, co = pull()
    if sig == "key_down" then
      local r = rows[sel]
      note = nil
      if ask then
        local which = (ch == 121 or ch == 89) and "all" or (ch == 111 or ch == 79) and "one"
        local target = ask.row
        ask = nil
        if which then kill(target, which == "all") end
      elseif ch == 17 or ch == 113 then break
      elseif co == 200 or co == 208 or co == 201 or co == 209 or co == 199 or co == 207 then
        local by = ({ [200] = -1, [208] = 1, [201] = -listH, [209] = listH, [199] = -#rows, [207] = #rows })[co]
        sel = math.max(1, math.min(#rows, sel + by))
        at = rows[sel].id
        fold()
      elseif co == 203 or co == 205 then
        at = tree.step(rows, sel, open, co == 205)
        fold()
      elseif r.kind == "svc" and (co == 28 or ch == 115 or ch == 83) then
        local okRC, rc = pcall(require, "kernel.rc")
        local done, err = mon.svcToggle(okRC and rc or nil, r.svc, user)
        note = not done and err or nil
        look()
      elseif r.kind == "proc" and co == 28 then
        if not r.seat then note = "It has no screen to switch to."
        else
          proc.setForeground(r.pid, displayIdx, { kernel = true })
          ;(proc.signalKernel or proc.signal)(r.pid, "tos_focus")
          log.info("kernel", "Switched to PID " .. r.pid .. " (" .. tostring(r.name) .. ")")
          return r.pid
        end
      elseif r.kind == "proc" and (ch == 107 or ch == 75 or ch == 116 or ch == 84) then
        if not r.canAct then note = "Not permitted."
        elseif r.pid == front then note = "That is the shell you came from."
        elseif ch == 116 or ch == 84 then
          local p = proc.get(r.pid)
          if p and p.tsr then p.tsr = false; p.state = proc.STATE.READY
          elseif p then proc.goTSR(r.pid) end
          look()
        else
          local text = tree.question(r, inW)
          if text then ask = { row = r, text = text } else kill(r) end
        end
      elseif ch == 107 or ch == 75 then
        note = r.kind == "svc" and "Enter stops a service." or "Not a process: there is nothing to kill."
      end
      draw()
    elseif computer.uptime() - seen >= 2 then
      look()                                 -- it is live
      draw()
    end
  end
end

return M
