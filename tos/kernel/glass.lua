-- SPDX-License-Identifier: GPL-3.0-or-later
-- Copyright (C) 2026 Discover! Interactive
-- ╔══════════════════════════════════════════════════════════╗
-- ║  TOS Kernel - A program's graphics card                    ║
-- ║                                                            ║
-- ║  A full-screen program is a tab: ^B puts it behind the     ║
-- ║  shell, and it goes on there. This is the card it is       ║
-- ║  given: the seat's own while the program is in front, and  ║
-- ║  one that changes nothing while something else is.         ║
-- ╚══════════════════════════════════════════════════════════╝
--
--! ^B only changed who gets the keys. A program was finished drawing by the
--! time the shell painted itself, or so it was thought; but the keys typed
--! before ^B reach it afterwards, `stock` redraws every ten seconds, and since
--! time slices a repaint can be cut in the middle. So ^B a moment after a
--! number typed into calc left the sheet on the screen for good, with the
--! shell under it reading the keys (headless machine, 2026-12-25). It would
--! also move the colours under the shell's own colour cache.
--! What is dropped is not missed: tos_focus has the program draw everything
--! when it comes back, as the shell has painted over it by then.
--! Not in the minimal system, which has no full-screen programs to put behind.
--! (test_program_glass.lua)

local M = {}

--- Is the caller a full-screen program with something else in front of it?
function M.behind()
  local P = package.loaded["kernel.process"]
  local p = P and P.current and P.current()
  if not (p and p.background and p.display) then return false end
  local front = P.getForeground(p.display)
  return front ~= nil and front ~= p.pid
end

-- What changes the screen, and what it answers when it does not. `true` is
-- what drawing answers; a set... answers what is set, from the get... beside it.
local CHANGES = {
  set = true, fill = true, copy = true, bitblt = true, bind = true,
  setForeground = "getForeground", setBackground = "getBackground",
  setPaletteColor = "getPaletteColor", setDepth = "getDepth",
  setResolution = "getResolution", setViewport = "getViewport",
  setActiveBuffer = "getActiveBuffer",
}

-- One view for each card, for as long as the card's own table is in use:
-- `component.gpu.set(...)` in a loop asks for the card each time.
local views = setmetatable({}, { __mode = "k" })

--- The card `px` as a program is given it.
function M.over(px)
  if type(px) ~= "table" then return px end
  local view = views[px]
  if view then return view end
  view = setmetatable({}, { __index = px })
  -- Methods are callable tables on the real machine: copied, never tested.
  for k, v in pairs(px) do view[k] = v end
  for name, instead in pairs(CHANGES) do
    local method = px[name]
    if method then
      view[name] = function(...)
        if not M.behind() then return method(...) end
        if instead == true then return true end
        return px[instead](...)
      end
    end
  end
  views[px] = view
  return view
end

return M
