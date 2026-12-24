-- SPDX-License-Identifier: GPL-3.0-or-later
-- Copyright (C) 2026 Discover! Interactive
-- ╔══════════════════════════════════════════════════════════════╗
-- ║  TOS Module: logwall — a whole screen of scrolling log          ║
-- ║                                                                 ║
-- ║  Only drawing. It runs in the package sandbox and asks the       ║
-- ║  logwalld service for lines over ipc; what may be shown, and     ║
-- ║  whose lines are believed, is decided there (usr/lib/logwalld). ║
-- ║  How a row reaches the screen is in view.lua.                    ║
-- ╚══════════════════════════════════════════════════════════════╝

local component = require("component")
local computer  = require("computer")
local view      = require("logwall.view")

local EVERY = 1        -- seconds between looks at the feed

local function ask(...)
  if type(ipc) ~= "table" then return nil, "this TOS has no ipc; update TOS" end
  return ipc.call("logwall", ...)
end

local KEYS do local okK, m = pcall(require, "shell.keys"); KEYS = okK and m or nil end
local function isQuit(ch, code)
  if KEYS and KEYS.is and KEYS.is("quit", ch, code) then return true end
  return ch == 17 or ch == 113 or code == 68 or code == 1     -- ^Q, Q, F10, Esc
end
local function quitLabel()
  local l = KEYS and KEYS.label and KEYS.label("quit") or ""
  return l ~= "" and l or "^Q"
end

local function openScreen(o)
  local addr = component.list and component.list("gpu")()
  if not addr then o("No GPU found.", 0xFF0000); return nil end
  local okG, gpu = pcall(component.proxy, addr)
  if not okG or not gpu then o("Cannot open the GPU.", 0xFF0000); return nil end
  local W, H = gpu.getResolution()
  if not W or W < 40 or H < 6 then
    o(string.format("Screen too small: need 40x6, have %sx%s.", tostring(W), tostring(H)), 0xFF6600)
    return nil
  end
  local okD, depth = pcall(gpu.getDepth)
  local mono = okD and depth == 1
  return gpu, W, H, mono
end

local function status(o)
  local s, why = ask("status")
  if not s then
    o("logwalld: " .. tostring(why), 0xFF6600)
    if why == "not running" then o("Start it with: service start logwalld  (admin)", 0xAAAAAA) end
    return
  end
  o("logwalld: running, " .. s.lines .. " line(s) held", 0x55FF55)
  o("  this machine's log at " .. tostring(s.min) .. " and up", 0xFFFFFF)
  o("  other machines' lines: " .. tostring(s.accept) .. " (" .. s.peers .. " heard)", 0xFFFFFF)
  if s.walls > 0 then
    o("  feeding " .. s.walls .. " wall(s), " .. s.waiting .. " line(s) waiting", 0xFFFFFF)
  end
  if s.problem then o("  problem: " .. tostring(s.problem), 0xFF6600) end
end

local function wall(o)
  local gpu, W, H, mono = openScreen(o)
  if not gpu then return end
  local WHITE, BLACK = 0xFFFFFF, 0x000000
  local COLOUR = mono and { WHITE, WHITE, WHITE, WHITE }
    or { 0xAAAAAA, 0xFFFF55, 0xFF5555, 0xFF55FF }
  local NOTE = mono and WHITE or 0x55FFFF

  local function bar(y, text)
    pcall(gpu.setBackground, WHITE); pcall(gpu.setForeground, BLACK)
    pcall(gpu.set, 1, y, (text .. string.rep(" ", W)):sub(1, W))
    pcall(gpu.setBackground, BLACK)
  end

  local S = view.stream(gpu, W, 2, H - 2, BLACK)
  local seq, down
  -- The whole screen from nothing: at the start, and whenever the shell has
  -- had the screen in between. The feed itself is kept by the service.
  local function open()
    S.clear()
    bar(1, " LOG WALL")
    bar(H, " " .. quitLabel() .. " or Q closes")
    seq, down = nil, nil
  end
  open()

  local function note(text)
    local rows = {}
    for _, r in ipairs(view.wrap("-- " .. text, W, 3)) do rows[#rows + 1] = { r, NOTE } end
    S.put(rows)
  end

  local function show(lines)
    local rows = {}
    for _, l in ipairs(lines) do
      for _, r in ipairs(view.rows(l, W)) do rows[#rows + 1] = { r, COLOUR[l.level] or COLOUR[1] } end
    end
    S.put(rows)
  end

  while true do
    local got, why = ask("since", seq or 0, 60)
    if not got then
      if not down then
        note("the logwalld service is " .. tostring(why)
          .. (why == "not running" and ". An admin starts it with: service start logwalld" or ""))
      end
      down = true
    else
      -- The service numbers its lines from 1 each time it starts.
      if seq and got.seq < seq then
        note("the service was restarted")
        seq = 0
        got = ask("since", 0, 60) or { lines = {}, seq = 0, first = 1 }
      end
      down = false
      local first = got.lines[1] and got.lines[1].seq
      if seq and seq > 0 and first and first > seq + 1 then
        note((first - seq - 1) .. " lines went by too fast to show")
      end
      show(got.lines)
      seq = got.seq
    end
    local e = { computer.pullSignal(EVERY) }
    if e[1] == "interrupted" or (e[1] == "key_down" and isQuit(e[3], e[4])) then break end
    if e[1] == "tos_focus" then open() end
  end

  pcall(gpu.setForeground, WHITE); pcall(gpu.setBackground, BLACK)
  pcall(gpu.fill, 1, 1, W, H, " ")
end

local function logwall(args, out)
  local o = out or function(s) print(s) end
  local cmd = args and args[1]
  if cmd == "status" then return status(o) end
  if cmd ~= nil then
    o("logwall           The log, scrolling, on the whole screen", 0xFFFFFF)
    o("logwall status    What the service shows and sends", 0xFFFFFF)
    o("Settings: /etc/logwall.cfg, then: service restart logwalld", 0xAAAAAA)
    return
  end
  return wall(o)
end

return { commands = { logwall = logwall } }
