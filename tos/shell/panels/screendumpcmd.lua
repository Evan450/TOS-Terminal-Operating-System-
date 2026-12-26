-- SPDX-License-Identifier: GPL-3.0-or-later
-- Copyright (C) 2026 Discover! Interactive
-- ╔══════════════════════════════════════════════════════════╗
-- ║  TOS Shell - the `screendump` command                    ║
-- ║                                                          ║
-- ║  This seat's screen in a text file, for a bug report:    ║
-- ║    screendump            ./screen-<uptime>.txt           ║
-- ║    screendump <path>     that file                       ║
-- ║  What the seat's display says is on the glass, garbled   ║
-- ║  or not. Loaded when it is typed (core.lua, apart).      ║
-- ╚══════════════════════════════════════════════════════════╝

return function(S, helpers, args, o, rp)
  local K, F, D, T = S.K, S.F, S.D, S.T
  if not D or not D.dump then o("Screen capture isn't available on this seat.", T.error); return end
  local okCap, cap = pcall(D.dump)
  if not okCap or type(cap) ~= "table" or not cap.lines then
    o("Screen capture failed.", T.error); return
  end
  local path = (args and args[1]) and rp(args[1])
    or rp("screen-" .. math.floor(K.uptime()) .. ".txt")
  local who = (helpers.sessionOf(S) or {}).user or "?"
  local hdr = string.format("TOS screendump — seat %s · user %s · %dx%d · uptime %ds · read from the %s",
    tostring(S.displayIdx or "?"), who, cap.w or 0, cap.h or 0,
    math.floor(K.uptime()), tostring(cap.source or "?"))
  -- string.char(10) rather than an escape, and a COLOUR MAP alongside
  -- the text: a dump of characters alone cannot show the class of fault
  -- that changes only colour, and "the status bar went black" is exactly
  -- that -- same text, wrong background. Run-length encoded, so a
  -- correct full-width bar is one line and a broken one says where.
  local NL = string.char(10)
  local blob = hdr .. NL .. string.rep("-", #hdr) .. NL
    .. table.concat(cap.lines, NL) .. NL
  if cap.bg then
    blob = blob .. NL .. "--- background colour runs, per row ---" .. NL
    for y = 1, (cap.h or 0) do
      local runs = cap.bg[y]
      if runs then
        local parts = {}
        for _, r in ipairs(runs) do
          parts[#parts + 1] = string.format("%d-%d:%s", r.from, r.to,
            r.c and string.format("%06X", r.c) or "nil")
        end
        blob = blob .. string.format("row %2d  %s", y,
          table.concat(parts, "  ")) .. NL
      end
    end
    local T2 = S.T or {}
    blob = blob .. NL .. "theme: bg=" .. string.format("%06X", T2.bg or 0)
      .. "  statusbar_bg=" .. string.format("%06X", T2.statusbar_bg or 0)
      .. "  menubar_bg=" .. string.format("%06X", T2.menubar_bg or T2.bar_bg or 0)
      .. NL
  end
  -- ── The section that names the guilty layer ───────────────────────
  -- Everything above describes the screen. This describes the MACHINERY,
  -- and for the fault TOS keeps having -- a cell the shadow believes is
  -- painted, so it elides the repaint forever -- the disagreement IS the
  -- bug. Empty is the good answer.
  local hx = function(c) return c and string.format("%06X", c) or "nil" end
  blob = blob .. NL .. "--- cache vs glass ---" .. NL
  if cap.disagree and #cap.disagree > 0 then
    blob = blob .. "THE SHADOW DISAGREES WITH THE SCREEN on "
      .. #cap.disagree .. " row(s)." .. NL
    for _, m in ipairs(cap.disagree) do
      blob = blob .. string.format(
        "  row %2d col %2d  glass=%s  shadow believes=%s", m.row, m.col,
        hx(m.glass), hx(m.shadow)) .. NL
      local pr = cap.pageBg and cap.pageBg[m.row]
      if pr then
        local parts = {}
        for _, r in ipairs(pr) do
          parts[#parts + 1] = string.format("%d-%d:%s", r.from, r.to, hx(r.c))
        end
        blob = blob .. "    off-screen page holds: "
          .. table.concat(parts, "  ") .. NL
      end
    end
  elseif cap.shadowBg then
    blob = blob .. "none — the shadow matches the glass everywhere." .. NL
  else
    blob = blob .. "(no shadow active on this seat)" .. NL
  end
  local st = cap.state
  if st then
    blob = blob .. NL .. "--- display machinery ---" .. NL
      .. "  shadow=" .. tostring(st.shadow)
      .. "  colour cache: fg=" .. hx(st.lastFg) .. " bg=" .. hx(st.lastBg) .. NL
      .. "  backbuffer=" .. tostring(st.backbuffer)
      .. "  broken=" .. tostring(st.backBroken)
      .. "  frameDepth=" .. tostring(st.frameDepth)
      .. "  pageStale=" .. tostring(st.pageStale) .. NL
      .. "  writerGen=" .. tostring(st.writerGen)
      .. "  mine=" .. tostring(st.myWriterGen)
      .. "  lastWriterIsMe=" .. tostring(st.lastWriterIsMe) .. NL
  end
  --! #SEC — through securefs, as the person at this seat. This wrote with
  --! the kernel's own fs, which asks nobody, so any account could replace
  --! any file on the machine with a picture of its screen.
  --! (test_shell_raw_fs.lua)
  local ok, err = F.writeFile(path, blob, helpers.sessionOf(S))
  if ok then
    o("Screen captured -> " .. path .. "  (" .. (cap.h or 0) .. " rows)", T.success or T.fg)
    o("Attach it to a bug report, or 'cat' it to read it back.", T.dim)
  else
    o("Could not write " .. path .. ": "
      .. (F.isDirectory(path) and "it is a folder" or tostring(err)), T.error)
  end
end
