-- SPDX-License-Identifier: GPL-3.0-or-later
-- Copyright (C) 2026 Discover! Interactive
-- ╔══════════════════════════════════════════════════════════════╗
-- ║  write — the document model                                  ║
-- ║                                                              ║
-- ║  Pure: parsing the source, resolving formatting, and asking  ║
-- ║  printerfmt where the pages fall. No component, no fs, no    ║
-- ║  drawing — so it unit-tests off-box (test_write.lua) and the ║
-- ║  page ruler works on a machine with no printer attached.     ║
-- ║                                                              ║
-- ║  THE FILE FORMAT IS PLAIN TEXT, and that is a decision, not  ║
-- ║  a shortcut. A .txt you can `cat`, `grep`, `edit` and mail   ║
-- ║  is worth more than a binary that only this program opens,   ║
-- ║  and a document that is never executable cannot become an    ║
-- ║  attack surface the way a load()-based format would (same    ║
-- ║  argument calc makes about formulas). Formatting rides on    ║
-- ║  DOT COMMANDS in column one — the roff idiom, which is both  ║
-- ║  period-appropriate and, more to the point, still legible    ║
-- ║  when the file is opened by something that has never heard   ║
-- ║  of this program.                                            ║
-- ║                                                              ║
-- ║    .title My Report      page title (the printed item name)  ║
-- ║    .center / .left       alignment, from here on             ║
-- ║    .color 0xFF0000       colour, from here on (.color off)   ║
-- ║    .page                 start a new page                    ║
-- ║    .nf / .fi             no-fill / fill: lines as typed      ║
-- ║    ..                    a literal line starting with a dot  ║
-- ╚══════════════════════════════════════════════════════════════╝

local fmt = require("printerfmt")

local doc = {}
doc._VERSION = "1.1.3"

doc.MAX_LINES = fmt.MAX_LINES
doc.MAX_WIDTH = fmt.MAX_WIDTH

-- ── Characters ────────────────────────────────────────────────────────
-- A line is bytes and the screen is characters: one key types one, the cursor
-- stops on one, Backspace takes one. A byte that belongs to no character (a
-- file from elsewhere) counts as one, so it can be seen and taken out.

--- The byte where character `n` of `s` starts; one past the end beyond it.
local function byteOf(s, n)
  if n <= 1 then return 1 end
  if not s:find("[\128-\255]") then return math.min(n, #s + 1) end
  local i = 1
  while n > 1 and i <= #s do
    i = utf8.len(s, i, i) and utf8.offset(s, 2, i) or i + 1
    n = n - 1
  end
  return i
end

--- How many characters `s` has.
function doc.len(s)
  if not s:find("[\128-\255]") then return #s end
  local whole = utf8.len(s)
  if whole then return whole end
  local n, i = 0, 1
  while i <= #s do i = byteOf(s:sub(i), 2) + i - 1; n = n + 1 end
  return n
end

--- Characters `a` to `b` of `s`; to the end without `b`.
function doc.sub(s, a, b)
  return s:sub(byteOf(s, a), b and byteOf(s, b + 1) - 1 or #s)
end

--- What a key types: its character, or nil for a key that is none. `ch` is the
--- number of a character in Unicode; half of a pair, and the range some
--- systems number their arrow keys in, are none.
function doc.typed(ch)
  if type(ch) ~= "number" or ch < 32 or ch >= 127 and ch < 160 or ch >= 0xD800 and ch < 0xF900 then return nil end
  return utf8.char(ch)
end

-- ── Parsing ───────────────────────────────────────────────────────────
--- Parse source text (or the editor's lines as they are) into a title plus a flat list of formatted blocks.
-- @return { title=, blocks = { { text=, align=, color=, page=bool } }, warnings = {} }
--
-- Unknown or malformed dot commands are WARNINGS, never errors, and the
-- offending line is kept as literal text. A word processor that refuses
-- to open a document because line 40 has a typo has failed at its one
-- job; the warnings surface in the editor's status row instead.
function doc.parse(text)
  local out = { title = nil, blocks = {}, warnings = {} }
  local align, color = "left", nil
  -- roff's .nf/.fi. Filled text (the default) is re-flowed, which also
  -- squeezes runs of spaces to one — right for prose, wrong for a table
  -- whose columns are lined up with spaces (calc prints one this way).
  -- A no-fill line keeps its spacing whenever it fits the page.
  local nofill = false

  local function warn(n, msg)
    out.warnings[#out.warnings + 1] = { line = n, text = msg }
  end

  -- Every block records the SOURCE LINE it came from. Source lines and
  -- blocks are not 1:1 — .title and .center produce no block at all — so
  -- the editor cannot use its cursor row as a block index, and carrying
  -- the number here is what stops the page ruler drifting the moment a
  -- document acquires its first dot command.
  for n, raw in ipairs(type(text) == "table" and text or fmt.lines(text or "")) do
    if raw:sub(1, 2) == ".." then
      -- Escaped literal: ".." at the start means one leading dot.
      out.blocks[#out.blocks + 1] =
        { text = raw:sub(2), align = align, color = color, srcLine = n, nofill = nofill }
    elseif raw:sub(1, 1) == "." then
      local cmd, rest = raw:match("^%.(%a+)%s*(.*)$")
      cmd = cmd and cmd:lower() or nil
      if cmd == "title" then
        if rest == "" then warn(n, ".title with no text") else out.title = rest end
      elseif cmd == "center" or cmd == "centre" then
        align = "center"
      elseif cmd == "left" then
        align = "left"
      elseif cmd == "page" then
        out.blocks[#out.blocks + 1] = { page = true, srcLine = n }
      elseif cmd == "nf" then
        nofill = true
      elseif cmd == "fi" then
        nofill = false
      elseif cmd == "color" or cmd == "colour" then
        if rest == "" or rest:lower() == "off" then
          color = nil
        else
          -- Six hex digits are a colour with or without the 0x: 000080 was
          -- read as the number eighty.
          local v = rest:match("^%x%x%x%x%x%x$") and tonumber(rest, 16)
            or tonumber(rest) or tonumber(rest, 16)
          --! The line is read at every key, half typed. "1e90", on the way to
          --! 1E90FF, is a number of ninety digits, and taking its low bits
          --! ended the program with the document unsaved.
          if v and v >= 0 and v <= 0xFFFFFF then
            color = math.floor(v)
          else
            warn(n, "'" .. rest .. "' is not a colour (try 0xFF0000)")
          end
        end
      else
        warn(n, "unknown command '" .. raw:match("^(%S+)") .. "'")
        out.blocks[#out.blocks + 1] =
          { text = raw, align = align, color = color, srcLine = n, nofill = nofill }
      end
    else
      out.blocks[#out.blocks + 1] =
        { text = raw, align = align, color = color, srcLine = n, nofill = nofill }
    end
  end
  return out
end

-- ── Layout ────────────────────────────────────────────────────────────
--- Lay a parsed document out into printed pages.
-- @param parsed  from doc.parse
-- @param opts    { measure=, maxWidth=, perPage=, cache= }
-- @return pages — array of arrays of { text=, align=, color=, src= }
--
-- Every emitted line carries `src`, the SOURCE LINE NUMBER it came from.
-- That back-reference is the whole point of doing layout here rather
-- than handing the text straight to the driver: it is what lets the
-- editor answer "the line under the cursor prints on page 2, line 7",
-- which is the one question a word processor exists to answer and a
-- plain text editor cannot.
--! `cache`, a table the caller keeps, holds how each line was wrapped the last
--! time. The editor lays the document out at every key, and doing all of it
--! again went through 3 MB of memory for each letter typed in 16 KB.
function doc.layout(parsed, opts)
  opts = opts or {}
  local measure  = opts.measure or fmt.width
  local maxWidth = tonumber(opts.maxWidth) or fmt.MAX_WIDTH
  local perPage  = tonumber(opts.perPage) or fmt.MAX_LINES

  local cache = opts.cache or {}
  local before, now = cache, { fill = {}, nofill = {} }
  before.fill, before.nofill = before.fill or {}, before.nofill or {}

  local pages, page = {}, {}
  local function flush()
    if #page > 0 then pages[#pages + 1] = page; page = {} end
  end
  local function emit(entry)
    page[#page + 1] = entry
    if #page >= perPage then flush() end
  end

  for _, b in ipairs(parsed.blocks or {}) do
    if b.page then
      flush()
    else
      local text, kind = b.text or "", b.nofill and "nofill" or "fill"
      local pieces = now[kind][text] or before[kind][text]
      if not pieces then
        local clean = fmt.sanitize(text)
        -- A no-fill line that fits goes out exactly as typed; one too wide
        -- for the page still wraps rather than being clipped by the printer.
        if b.nofill and measure((clean:gsub("%s+$", ""))) <= maxWidth then
          pieces = { (clean:gsub("%s+$", "")) }
        else
          pieces = fmt.wrap(clean, maxWidth, measure)
        end
      end
      now[kind][text] = pieces
      for _, piece in ipairs(pieces) do
        emit({ text = piece, align = b.align or "left",
               color = b.color, src = b.srcLine })
      end
    end
  end
  flush()
  cache.fill, cache.nofill = now.fill, now.nofill
  if #pages == 0 then pages[1] = {} end
  return pages
end

-- ── Where does a source line print? ───────────────────────────────────
--- Where source line `srcLine` lands in the printed output.
-- @return page, lineOnPage — nil, nil when that line prints nothing (a
--         .title or .center directive, or a line past the end)
--
-- A source line that WRAPS produces several printed lines; this returns
-- the first, which is what "where does my cursor print" means.
function doc.locate(pages, srcLine)
  if not srcLine then return nil, nil end
  for p, page in ipairs(pages or {}) do
    for l, entry in ipairs(page) do
      if entry.src == srcLine then return p, l end
    end
  end
  return nil, nil
end

--- The page a source line prints on, falling back to the nearest EARLIER
--- line that does print. The editor's ruler needs an answer even when
--- the cursor is sitting on a `.center` — "no page" would make the
--- indicator blink out exactly while you are formatting.
function doc.pageFor(pages, srcLine)
  if not srcLine then return nil end
  local best, bestSrc = nil, -1
  for p, page in ipairs(pages or {}) do
    for _, entry in ipairs(page) do
      if entry.src and entry.src <= srcLine and entry.src > bestSrc then
        best, bestSrc = p, entry.src
      end
    end
  end
  return best
end

-- ── Costing ───────────────────────────────────────────────────────────
--- What printing this document will consume.
function doc.cost(pages, copies) return fmt.cost(pages, copies) end

--- Statistics for the status rail. Words are whitespace-separated runs
--- of the PRINTED text, so dot commands do not inflate the count.
function doc.stats(parsed, pages)
  local words, chars = 0, 0
  for _, b in ipairs(parsed.blocks or {}) do
    if b.text then
      chars = chars + doc.len(b.text)
      for _ in b.text:gmatch("%S+") do words = words + 1 end
    end
  end
  local lines = 0
  for _, p in ipairs(pages or {}) do lines = lines + #p end
  return { words = words, chars = chars, lines = lines, pages = #(pages or {}) }
end

-- ── Serializing ───────────────────────────────────────────────────────
--- Rebuild source text from the editor's line buffer. Trivial by design:
--- the buffer IS the source, so saving is a join and there is no lossy
--- model to round-trip through. `finalNewline` is toBuffer's second answer:
--- a file that ended in a newline is given it back, so opening a document
--- and saving it changes nothing.
function doc.serialize(lines, finalNewline)
  return table.concat(lines or {}, "\n") .. (finalNewline and "\n" or "")
end

--- Split loaded text into the editor's line buffer. An empty file opens
--- as one empty line, not zero lines — a buffer with no lines has no
--- cursor position and every editor that allows it grows a special case.
--- @return lines, whether the text ended in a newline
function doc.toBuffer(text)
  local lines = fmt.lines(text or "")
  if #lines == 0 then lines[1] = "" end
  return lines, tostring(text or ""):find("[\r\n]$") ~= nil
end

return doc
