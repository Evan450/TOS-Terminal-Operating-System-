-- SPDX-License-Identifier: GPL-3.0-or-later
-- Copyright (C) 2026 Discover! Interactive
-- ╔══════════════════════════════════════════════════════════════╗
-- ║  prefab: what both designers draw with                       ║
-- ║                                                              ║
-- ║  The screen, the keys, and pop-ups in the shell's dialog     ║
-- ║  style, shared by the blueprint designer and the base        ║
-- ║  layout. new() takes component, computer and shell.keys      ║
-- ║  because this file is loaded once and they belong to the     ║
-- ║  sandbox that called it.                                     ║
-- ╚══════════════════════════════════════════════════════════════╝

local M = {}

--- Eight colours a block can be told apart by. Tier 1 has none, so there
--- a block is its letter, reversed.
local T3_BLOCKS = { 0xB0B0B0, 0xC08040, 0x60C0FF, 0x60C060, 0xE06060, 0xE0C040, 0xC060E0, 0x40C0B0 }
local T2_BLOCKS = { 0xCCCCCC, 0xFFCC33, 0x6699FF, 0x33CC33, 0xFF3333, 0xFFFF33, 0xCC66CC, 0x336699 }

function M.new(component, computer, KEYS)
  local U = {}

  U.K = { ENTER = 28, BACK = 14, DEL = 211, TAB = 15, UP = 200, DOWN = 208,
          LEFT = 203, RIGHT = 205, PGUP = 201, PGDN = 209 }

  function U.isQuit(ch, code)
    if KEYS and KEYS.is then return KEYS.is("quit", ch, code) end
    return ch == 17 or code == 68 or code == 1
  end
  function U.quitLabel()
    if KEYS and KEYS.label then
      local l = KEYS.label("quit")
      if l ~= "" then return l end
    end
    return "^Q"
  end

  -- ── Text that measures in screen columns ─────────────────────────
  local function ulen(s)
    local n = 0
    for i = 1, #s do
      local b = s:byte(i)
      if b < 0x80 or b >= 0xC0 then n = n + 1 end
    end
    return n
  end
  local function usub(s, a, b)
    local starts, n = {}, 0
    for i = 1, #s do
      local by = s:byte(i)
      if by < 0x80 or by >= 0xC0 then n = n + 1; starts[n] = i end
    end
    starts[n + 1] = #s + 1
    a, b = math.max(1, a), math.min(n, b)
    if a > b then return "" end
    return s:sub(starts[a], starts[b + 1] - 1)
  end
  local function pad(s, n)
    s = tostring(s or "")
    local w = ulen(s)
    if w > n then return usub(s, 1, n) end
    return s .. string.rep(" ", n - w)
  end
  U.ulen, U.usub, U.pad = ulen, usub, pad

  --- What a key types, or nil. `ch` is the number of a character in Unicode;
  --- halves of a pair, and where some systems number their arrow keys, are none.
  function U.typed(ch)
    if type(ch) ~= "number" or ch < 32 or ch >= 127 and ch < 160 or ch >= 0xD800 and ch < 0xF900 then return nil end
    return utf8.char(ch)
  end

  --- The key bar: hints that fit whole, and the way out always last.
  function U.fitKeys(hints, out, width)
    local sep = " \194\183 "
    local kept = {}
    for _, h in ipairs(hints) do
      kept[#kept + 1] = h
      if ulen(table.concat(kept, sep) .. sep .. out) > width then kept[#kept] = nil; break end
    end
    if #kept == 0 then return out end
    return table.concat(kept, sep) .. sep .. out
  end

  --- Plain word wrap.
  function U.wrap(text, width)
    local out, line = {}, ""
    for word in tostring(text):gmatch("%S+") do
      if line == "" then line = word
      elseif ulen(line) + 1 + ulen(word) <= width then line = line .. " " .. word
      else out[#out + 1] = line; line = word end
    end
    if line ~= "" then out[#out + 1] = line end
    return out
  end

  --- { { text, tone }, ... } with nothing longer than `width`. What goes on
  --- in a second line stands under the first one's words, past its count.
  function U.fold(lines, width)
    local out = {}
    for _, l in ipairs(lines) do
      if ulen(l[1]) <= width then out[#out + 1] = l
      else
        local lead = l[1]:match("^ *%d+  ") or ""
        for i, part in ipairs(U.wrap(l[1]:sub(#lead + 1), width - #lead)) do
          out[#out + 1] = { (i == 1 and lead or string.rep(" ", #lead)) .. part, l[2] }
        end
      end
    end
    return out
  end

  -- ── The screen ───────────────────────────────────────────────────
  function U.screen()
    local addr = component.list and component.list("gpu")()
    if not addr then return nil, "no GPU" end
    local okG, gpu = pcall(component.proxy, addr)
    if not okG or not gpu then return nil, "cannot open the GPU" end
    local Wd, Ht = gpu.getResolution()
    if not Wd or Wd < 50 or Ht < 16 then
      return nil, string.format("the designer needs 50x16 (this one is %sx%s)", tostring(Wd), tostring(Ht))
    end
    local okD, depth = pcall(gpu.getDepth)
    local tier = (okD and type(depth) == "number") and (depth <= 1 and 1 or (depth <= 4 and 2 or 3)) or 1
    local T = (tier == 1) and {
      fg = 0xFFFFFF, dim = 0xFFFFFF, bg = 0x000000, border = 0xFFFFFF, title = 0xFFFFFF,
      hi = 0xFFFFFF, warn = 0xFFFFFF, selfg = 0x000000, selbg = 0xFFFFFF,
    } or {
      fg = 0xFFFFFF, dim = tier == 2 and 0x333333 or 0x666666, bg = 0x000000,
      border = tier == 2 and 0x6699FF or 0x00C0FF, title = tier == 2 and 0xFFFF33 or 0xFFFF00,
      hi = tier == 2 and 0x33CC33 or 0x00FF00, warn = tier == 2 and 0xFF3333 or 0xFF4040,
      selfg = 0x000000, selbg = 0xFFFFFF,
    }
    local S = { W = Wd, H = Ht, tier = tier, T = T, gpu = gpu, mono = tier == 1,
                blocks = tier == 2 and T2_BLOCKS or T3_BLOCKS }
    --! The whole screen was drawn at every key, and a card answers only so many
    --! calls in a tick: the text went away and came back under the typing. So what
    --! S.show draws goes into `frame` first, a list for each row, and a row that is
    --! as it `was` is left alone. Drawing past it makes its rows unknown.
    local frame, was, lastFg, lastBg = nil, {}, 0xFFFFFF, 0x000000
    function S.set(x, y, s, fg, bg)
      lastFg, lastBg = fg or lastFg, bg or lastBg
      if frame then
        local row = frame[y]
        if not row then row = {}; frame[y] = row end
        local n = #row
        row[n + 1], row[n + 2], row[n + 3], row[n + 4] = x, s, lastFg, lastBg
        return
      end
      was[y] = nil
      pcall(gpu.setForeground, lastFg)
      pcall(gpu.setBackground, lastBg)
      pcall(gpu.set, x, y, s)
    end
    function S.fill(x, y, w, h, ch, fg, bg)
      if frame then
        local s = (ch or " "):rep(w)
        for i = y, y + h - 1 do S.set(x, i, s, fg, bg) end
        return
      end
      lastFg, lastBg = fg or lastFg, bg or lastBg
      for i = y, y + h - 1 do was[i] = nil end
      pcall(gpu.setForeground, lastFg)
      pcall(gpu.setBackground, lastBg)
      pcall(gpu.fill, x, y, w, h, ch or " ")
    end
    --- Have `draw` draw, and put on the screen what is not there yet.
    function S.show(draw)
      frame = {}
      local ok, why = pcall(draw)
      local rows, fgNow, bgNow = frame, nil, nil
      frame = nil
      if not ok then error(why, 0) end
      for y = 1, Ht do
        local row = rows[y]
        local new = row and table.concat(row, "\1")
        if new and was[y] ~= new then
          was[y] = new
          for i = 1, #row, 4 do
            if row[i + 2] ~= fgNow then fgNow = row[i + 2]; pcall(gpu.setForeground, fgNow) end
            if row[i + 3] ~= bgNow then bgNow = row[i + 3]; pcall(gpu.setBackground, bgNow) end
            pcall(gpu.set, row[i], y, row[i + 1])
          end
        end
      end
    end
    --- Something else has been on the screen: all of it is unknown.
    function S.forget() was = {} end
    return S
  end

  function U.pullEvent()
    local e = { computer.pullSignal() }
    if e[1] == "key_down" then return "key", e[3], e[4] end
    if e[1] == "interrupted" then return "key", 17, nil end
    if e[1] == "clipboard" and type(e[3]) == "string" then return "paste", e[3] end
    if e[1] == "touch" or e[1] == "drag" then return "mouse", e[3], e[4], e[5], e[1] end
    return e[1]
  end

  --- fn(...), or nil and true when there was not the memory for it.
  --! That error ended the designers, with everything not yet saved. The one
  --! who called can give up what is not needed, and go on.
  function U.guard(fn, ...)
    local ok, r = pcall(fn, ...)
    if ok then return r end
    if tostring(r):find("not enough memory", 1, true) then return nil, true end
    error(r, 0)
  end

  -- ── Pop-ups, in the shell's dialog style ─────────────────────────
  --- draw() repaints what is behind a pop-up.
  function U.kit(S, draw)
    local T, Wd, Ht = S.T, S.W, S.H
    local kit = {}
    local function tone(t) return T[t] or T.fg end

    local function box(title, x, y, w, h)
      local mono = S.mono
      local hz, vt = mono and "=" or "═", mono and "|" or "║"
      if not mono then
        S.set(x + 1, y + h, string.rep(" ", w), T.bg, 0x1A1A1A)
        S.fill(x + w, y + 1, 1, h, " ", T.bg, 0x1A1A1A)
      end
      local inner = string.rep(hz, w - 2)
      S.set(x, y, (mono and "+" or "╔") .. inner .. (mono and "+" or "╗"), T.border, T.bg)
      S.set(x, y + h - 1, (mono and "+" or "╚") .. inner .. (mono and "+" or "╝"), T.border, T.bg)
      S.fill(x, y + 1, 1, h - 2, vt, T.border, T.bg)
      S.fill(x + w - 1, y + 1, 1, h - 2, vt, T.border, T.bg)
      S.fill(x + 1, y + 1, w - 2, h - 2, " ", T.fg, T.bg)
      local label = pad(title, math.min(ulen(title), w - 6))
      S.set(x + math.floor((w - ulen(label) - 4) / 2), y,
        (mono and "[ " or "╡ ") .. label .. (mono and " ]" or " ╞"), T.title, T.bg)
    end

    local again                          -- draws the pop-up on the screen anew
    function kit.popup(title, lines, hint, rows)
      again = function() kit.popup(title, lines, hint, rows) end
      draw()
      local w = math.min(Wd - 6, 64)
      local n = math.min(#lines, Ht - 6 - rows)
      local h = n + rows + 4
      local x, y = math.floor((Wd - w) / 2) + 1, math.floor((Ht - h) / 2) + 1
      box(title, x, y, w, h)
      for i = 1, n do S.set(x + 2, y + i, pad(lines[i][1], w - 4), tone(lines[i][2]), T.bg) end
      S.set(x + 2, y + h - 2, pad(hint, w - 4), T.dim, T.bg)
      return x, y + n + 1, w
    end

    --- A key's character and code. Nil, nil and the text for a paste, and
    --- three nils when the screen was somebody else's and the box is back.
    function kit.nextKey()
      while true do
        local kind, a, b = U.pullEvent()
        if kind == "key" then return a, b end
        if kind == "paste" then return nil, nil, a end
        if kind == "tos_focus" then S.forget(); again(); return end
      end
    end

    --- Show `lines` until a key is pressed, all of them.
    --! What did not fit the box was left out, at the right and at the bottom:
    --! on 50x16 seven kinds of block hid how many blocks a robot cannot place.
    function kit.read(title, lines)
      local width, rows = math.min(Wd - 6, 64) - 4, Ht - 6
      lines = U.fold(lines, width)
      local top, last = 1, math.max(1, #lines - rows + 1)
      while true do
        local part = {}
        for i = top, math.min(#lines, top + rows - 1) do part[#part + 1] = lines[i] end
        kit.popup(title, part, last > 1 and "Up/Down for the rest · Enter to go back" or "Any key to go back", 0)
        local ch, code = kit.nextKey()
        local step = ({ [U.K.UP] = -1, [U.K.DOWN] = 1, [U.K.PGUP] = 1 - rows, [U.K.PGDN] = rows - 1 })[code or 0]
        if last > 1 and step then top = math.max(1, math.min(last, top + step))
        elseif (ch or code) and not (ch == 0 and code and (code == 42 or code == 54)) then return end   -- not Shift
      end
    end

    function kit.prompt(title, label, initial)
      local buf = tostring(initial or "")
      local fresh = buf ~= ""              -- the first letter typed replaces it
      local x, y, w = kit.popup(title, { { label, "fg" } }, "Enter OK · " .. U.quitLabel() .. " cancel", 1)
      while true do
        local line = buf .. "_"
        local over = ulen(line) - (w - 4)
        if over > 0 then line = usub(line, over + 1, ulen(line)) end
        S.set(x + 2, y, pad(line, w - 4), T.title, T.bg)
        local ch, code, paste = kit.nextKey()
        if code == U.K.ENTER then return buf end
        if U.isQuit(ch, code) then return nil end
        if code == U.K.BACK then buf, fresh = usub(buf, 1, ulen(buf) - 1), false
        else
          --! Only a letter ends `fresh`: Shift is a key too, and a name typed
          --! with a capital was put behind the one it should replace.
          local more = paste and utf8.len(paste) and paste:gsub("%c", "") or U.typed(ch)
          if more then buf, fresh = (fresh and "" or buf) .. more, false end
        end
      end
    end

    function kit.yesNo(question)
      local lines = {}
      for _, l in ipairs(U.wrap(question, 56)) do lines[#lines + 1] = { l, "warn" } end
      kit.popup("Confirm", lines, "Y Yes · N No", 0)
      while true do
        local ch, code = kit.nextKey()
        if U.isQuit(ch, code) then return false end
        if ch and ch < 128 then
          local c = string.char(ch):lower()
          if c == "y" then return true end
          if c == "n" then return false end
        end
      end
    end

    return kit
  end

  return U
end

return M
