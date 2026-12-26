-- SPDX-License-Identifier: GPL-3.0-or-later
-- Copyright (C) 2026 Discover! Interactive
-- ╔══════════════════════════════════════════════════════════╗
-- ║  TOS Shell - several things asked in one box             ║
-- ║                                                          ║
-- ║    local values, button = form.ask(S, {                  ║
-- ║      title  = "New Shortcut",                            ║
-- ║      fields = { { label = "Name", max = 24 },            ║
-- ║                 { label = "Sign", signs = { "*" } } },   ║
-- ║      note   = "What is good to know.",                   ║
-- ║      buttons = { "Save", "Cancel" },                     ║
-- ║      check  = function(values) return true end,          ║
-- ║    })                                                    ║
-- ║                                                          ║
-- ║  Up, Down and Tab go from field to field, Enter to the   ║
-- ║  next one and from the last one saves. The quit key and  ║
-- ║  the last button leave: nil. `check` answers nil, why    ║
-- ║  and the field it is about, and the box stays up with    ║
-- ║  the reason in it.                                       ║
-- ║                                                          ║
-- ║  A field: label, value, max (cells). With `signs` it is  ║
-- ║  one character, picked with Left and Right or typed;     ║
-- ║  `own` is what an empty one stands for. With `choices`   ║
-- ║  it is one of them: Left and Right, or a letter, go to   ║
-- ║  another. `says` is how each is shown, where that is     ║
-- ║  not the value itself.                                   ║
-- ║                                                          ║
-- ║  `note` can be a function of the values: it is asked     ║
-- ║  again whenever one changes. `noteH` rows are kept.      ║
-- ║                                                          ║
-- ║  Loaded by who asks and given back after.                ║
-- ╚══════════════════════════════════════════════════════════╝

local dialogs = require("shell.panels.dialogs")
local tc = require("shell.panels.textcol")

local M = {}

local WIDE = 60                 -- a line to type in needs no more, on any screen

function M.ask(S, opts)
  if dialogs.nobodyThere(S) then return nil end
  local D, T = S.D, S.T
  local fields = opts.fields
  local n = #fields
  local buttons = opts.buttons or { "Save", "Cancel" }
  local values, cur = {}, {}
  local labelW = 0
  for i, f in ipairs(fields) do
    values[i] = tostring(f.value or "")
    if f.choices then
      local known
      for _, c in ipairs(f.choices) do known = known or c == values[i] end
      if not known then values[i] = f.choices[1] or "" end
    end
    cur[i] = #values[i] + 1
    labelW = math.max(labelW, tc.cells(f.label))
  end
  local wide = math.min(WIDE, S.W - 4)
  labelW = math.min(labelW, math.floor(wide / 2))
  local lineW = wide - labelW - 2
  local said, note
  --- The note as it is now; whether that is another than before.
  local function newNote()
    local text = opts.note
    if type(text) == "function" then text = text(values) end
    if text == said then return false end
    said, note = text, text and dialogs.wrapText(text, wide) or {}
    return true
  end
  newNote()
  note = note or {}
  local noteH = math.max(opts.noteH or #note, 2)      -- two lines at least: a reason fits there
  local rows = math.max(1, math.min(n, S.H - noteH - 6))   -- of the fields, at once
  local focus, top, why = opts.focus or 1, 0, nil
  local r, bg, rects

  local function drawField(i)
    local y = r.y + 1 + i - top
    if i <= top or i > top + rows then return end
    local f, on = fields[i], i == focus
    local x = r.x + 2
    D.set(x, y, tc.slice(f.label .. S.padW, 1, labelW), on and (T.title or T.fg) or T.fg, bg)
    x = x + labelW + 2
    if f.signs then
      local sign = values[i] ~= "" and values[i] or f.own or " "
      D.set(x, y, "‹ ", on and T.fg or T.dim or T.fg, bg)
      D.set(x + 2, y, sign, on and (T.sel_fg or T.bg) or T.fg, on and (T.sel_bg or T.highlight) or bg)
      D.set(x + 3, y, " ›", on and T.fg or T.dim or T.fg, bg)
      D.set(x + 7, y, tc.slice((on and "Left/Right, or type one" or "") .. S.padW, 1, lineW - 7), T.dim or T.fg, bg)
      return
    end
    local v = values[i]
    if f.choices then
      local at = 1
      for k, c in ipairs(f.choices) do if c == v then at = k end end
      local shown = f.says and f.says[at] or v
      local count = on and #f.choices > 1 and ("   %d/%d"):format(at, #f.choices) or ""
      shown = tc.slice(shown, 1, lineW - 4 - #count)
      local w = tc.cells(shown)
      D.set(x, y, "‹ ", on and T.fg or T.dim or T.fg, bg)
      D.set(x + 2, y, shown, on and (T.sel_fg or T.bg) or T.fg, on and (T.sel_bg or T.highlight) or bg)
      D.set(x + 2 + w, y, tc.slice(" ›" .. count .. S.padW, 1, lineW - 2 - w), on and T.fg or T.dim or T.fg, bg)
      return
    end
    local at = tc.cellOf(v, cur[i])
    -- Scrolled so that the cursor is on it: the end of a long line is the part being typed.
    local from = math.max(1, on and at - lineW + 1 or 1)
    local shown = tc.slice(v, from, from + lineW - 1)
    D.set(x, y, shown .. string.rep("_", lineW - tc.cells(shown)), T.fg, bg)
    if on then
      local under = tc.slice(v, at, at)
      D.set(x + at - from, y, under ~= "" and under or " ", T.sel_fg or T.bg, T.sel_bg or T.highlight)
    end
  end
  local function drawNote()
    local lines = why and dialogs.wrapText(why, wide) or note
    for k = 1, noteH do
      D.set(r.x + 2, r.y + rows + 2 + k, tc.slice((lines[k] or "") .. S.padW, 1, wide),
        why and (T.warning or T.fg) or T.dim or T.fg, bg)
    end
  end
  local function drawButtons()
    rects = dialogs.buttonRow(S, r, r.y + rows + noteH + 4, bg, buttons, focus > n and focus - n or nil)
  end
  local function drawAll()
    r, bg = dialogs.frame(S, opts.style or "info", opts.title, wide, rows + noteH + 4)
    for i = 1, n do drawField(i) end
    drawNote()
    drawButtons()
  end
  dialogs.inFrame(S, drawAll)

  local function goTo(i)
    local was = focus
    focus = (i - 1) % (n + #buttons) + 1
    if focus <= n and (focus <= top or focus > top + rows) then
      top = focus <= top and focus - 1 or focus - rows
      for k = 1, n do drawField(k) end
    end
    if was <= n then drawField(was) end
    if focus <= n then drawField(focus) end
    if was > n or focus > n then drawButtons() end
  end
  --- What button `b` answers: the last one leaves, the first one is checked.
  local function press(b)
    if b == #buttons then return true, nil end
    if b == 1 and opts.check then
      local ok, reason, field = opts.check(values)
      if not ok then
        why = tostring(reason or "that is not possible")
        drawNote()
        goTo(field or focus > n and 1 or focus)
        return false
      end
    end
    return true, values, b
  end
  --- Another of the choices of field `i`: `by` further on, or the next one
  --- that begins with `letter`.
  local function choose(i, by, letter)
    local list, says, at = fields[i].choices, fields[i].says, 1
    for k, c in ipairs(list) do if c == values[i] then at = k end end
    if not letter then at = (at - 1 + by) % #list + 1
    else
      letter = tc.lower(letter)
      for k = 1, #list do
        local n = (at - 1 + k) % #list + 1
        if tc.lower(says and says[n] or list[n]):sub(1, #letter) == letter then at = n; break end
      end
    end
    values[i] = list[at] or ""
    drawField(i)
  end
  local function put(i, s)                -- typed or pasted, as much as fits
    if fields[i].choices then return choose(i, 0, s) end
    if fields[i].signs then
      values[i] = tc.slice(s, 1, 1); cur[i] = #values[i] + 1
    else
      local v = values[i]
      s = tc.slice(s, 1, math.max(0, (fields[i].max or 64) - tc.cells(v)))
      values[i] = v:sub(1, cur[i] - 1) .. s .. v:sub(cur[i])
      cur[i] = cur[i] + #s
    end
    drawField(i)
  end

  while true do
    if newNote() and not why then drawNote() end
    local sig, _, a, b = dialogs.pullSignal()
    local f = fields[focus]
    local done, out, which
    if why and sig == "key_down" then why = nil; drawNote() end
    if sig == "key_down" then
      local char = not dialogs.isQuit(a, b) and tc.typed(a)
      if dialogs.isQuit(a, b) then return nil
      elseif b == 28 then                                     -- Enter
        if focus < n then goTo(focus + 1)
        else done, out, which = press(math.max(1, focus - n)) end
      elseif b == 200 then goTo(focus > n and n or focus - 1)
      elseif b == 208 or b == 15 then goTo(focus + 1)
      elseif not f then
        if b == 203 or b == 205 then goTo(n + 1 + (focus - n - 1 + (b == 203 and -1 or 1)) % #buttons) end
      elseif f.choices then
        if b == 203 or b == 205 or char == " " then choose(focus, b == 203 and -1 or 1)
        elseif char then choose(focus, 0, char) end
      elseif f.signs and (b == 203 or b == 205) then
        local at = 0
        for k, s in ipairs(f.signs) do if s == values[focus] then at = k end end
        at = at == 0 and b == 203 and #f.signs or (at + (b == 203 and -2 or 0)) % #f.signs + 1
        values[focus] = f.signs[at]
        drawField(focus)
      elseif b == 203 then cur[focus] = tc.prevCol(values[focus], cur[focus]); drawField(focus)
      elseif b == 205 then cur[focus] = tc.nextCol(values[focus], cur[focus]); drawField(focus)
      elseif b == 199 then cur[focus] = 1; drawField(focus)
      elseif b == 207 then cur[focus] = #values[focus] + 1; drawField(focus)
      elseif b == 14 or b == 211 then
        local v, c = values[focus], cur[focus]
        local from, to = c, c
        if f.signs then from, to = 1, #v + 1
        elseif b == 14 then from = tc.prevCol(v, c)
        else to = tc.nextCol(v, c) end
        values[focus] = v:sub(1, from - 1) .. v:sub(to)
        cur[focus] = from
        drawField(focus)
      elseif char then put(focus, char) end
    elseif sig == "clipboard" and type(a) == "string" and f then
      put(focus, (a:gsub("%c+", " ")))
    elseif sig == "touch" and type(a) == "number" and type(b) == "number" then
      for k, rt in ipairs(rects) do
        if b == rt.y and a >= rt.x1 and a <= rt.x2 then done, out, which = press(k) end
      end
      local i = b - r.y - 1 + top
      if not done and i > top and i <= top + rows and a > r.x and a < r.x + r.w - 1 then
        if i == focus and f and f.choices then choose(i, a > r.x + labelW + 4 and 1 or -1) else goTo(i) end
      end
    end
    if done then return out, which end
  end
end

return M
