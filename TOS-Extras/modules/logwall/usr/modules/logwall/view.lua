-- SPDX-License-Identifier: GPL-3.0-or-later
-- Copyright (C) 2026 Discover! Interactive
-- ╔══════════════════════════════════════════════════════════════╗
-- ║  logwall.view — how a line becomes rows, and how rows reach    ║
-- ║  the screen                                                    ║
-- ╚══════════════════════════════════════════════════════════════╝
-- TOS's own renderer (kernel.display) keeps a shadow of the screen and sends
-- only the cells that changed. That is right for a screen repainted in place
-- and wrong for one that scrolls, where every cell changes on every line.
-- This one never repaints: gpu.copy moves what is there up in a single call,
-- and each new row is a single gpu.set. One line on a full 160x50 screen is
-- at most four calls to the card (two of them colours) instead of fifty. Use this shape for a stream and
-- kernel.display for everything else.

local view = {}

view.LEVELS = { "INFO", "WARN", "ERR ", "FATL" }
view.MAX_ROWS = 4          -- of one line; the rest is cut

local okU, unicode = pcall(require, "unicode")
if not okU or type(unicode) ~= "table" or not unicode.wlen then unicode = nil end

local function width(s) return unicode and unicode.wlen(s) or utf8.len(s) or #s end

-- The longest head of `s` at most `w` cells wide, and what is left.
local function take(s, w)
  if width(s) <= w then return s, "" end
  local cells, last = 0, 0
  for p, c in utf8.codes(s) do
    local ch = utf8.char(c)
    cells = cells + width(ch)
    if cells > w then break end
    last = p + #ch - 1
  end
  if last == 0 then return "", "" end        -- no room for one character
  -- Break at a space when there is one in the second half.
  local head = s:sub(1, last)
  local sp = head:match("^.*() ")
  if sp and sp > #head // 2 and s:sub(last + 1, last + 1) ~= " " then
    return s:sub(1, sp - 1), s:sub(sp + 1)
  end
  return head, (s:sub(last + 1):gsub("^ ", ""))
end

--- Text as rows of at most `w` cells, every row but the first indented.
function view.wrap(text, w, indent)
  local rows, rest = {}, text
  while #rows < view.MAX_ROWS do
    local pad = #rows > 0 and string.rep(" ", indent) or ""
    local part
    part, rest = take(rest, w - #pad)
    rows[#rows + 1] = pad .. part
    if rest == "" then return rows end
  end
  local last = rows[#rows]
  rows[#rows] = take(last, w - 3) .. "..."
  return rows
end

--- One feed line as screen rows: the time, the level, whose line it is, the
--- source, then the text, wrapped under itself.
function view.rows(line, w)
  local head = string.format("%s %s ", line.at or "--:--", view.LEVELS[line.level] or "INFO")
  if line.from then head = head .. line.from .. " " end
  return view.wrap(head .. "[" .. tostring(line.source) .. "] " .. tostring(line.text),
    w, math.min(11, w // 4))
end

--- A scrolling region of `gpu`, `h` rows from `top`. put(text, colour) adds
--- a row at the bottom. `calls` counts the calls made to the card.
function view.stream(gpu, w, top, h, bg)
  local S = { used = 0, calls = 0 }
  local fg
  local function call(fn, ...) S.calls = S.calls + 1; return pcall(fn, ...) end

  function S.clear()
    call(gpu.setBackground, bg)
    call(gpu.fill, 1, top, w, h, " ")
    S.used, fg = 0, nil
  end

  --- Add rows, a list of { text, colour }. Several at once are one scroll.
  function S.put(rows)
    local n = #rows
    if n == 0 then return end
    local from = math.max(1, n - h + 1)      -- more than a screenful: the last of it
    n = n - from + 1
    local over = math.max(0, S.used + n - h)
    call(gpu.setBackground, bg)
    if over > 0 then
      if over < h then call(gpu.copy, 1, top + over, w, h - over, 0, -over) end
      S.used = S.used - math.min(over, S.used)
    end
    for i = 0, n - 1 do
      local r = rows[from + i]
      if r[2] ~= fg then fg = r[2]; call(gpu.setForeground, fg) end
      -- The row is padded to the edge, which blanks what scrolled off it.
      call(gpu.set, 1, top + S.used, r[1] .. string.rep(" ", math.max(0, w - width(r[1]))))
      S.used = S.used + 1
    end
  end

  return S
end

return view
