-- SPDX-License-Identifier: GPL-3.0-or-later
-- Copyright (C) 2026 Discover! Interactive
-- ╔══════════════════════════════════════════════════════════════╗
-- ║  web.render — HTML to text, the actual work (browser-spec-   ║
-- ║  draft.md §6). Pure: no network, no screen, no filesystem.    ║
-- ║  render(html, width, url) -> { lines, links }. Step 1 of the  ║
-- ║  spec's build order -- "it needs nothing else to exist".      ║
-- ║                                                                ║
-- ║  Deliberate non-goals (§6.1), listed so nobody treats them as  ║
-- ║  gaps: no JavaScript, no CSS, no images, no tables-as-layout,  ║
-- ║  no forms. A tag outside what's handled below either flows its ║
-- ║  text into the surrounding block (span, b, i, em, strong, ...)  ║
-- ║  or is skipped outright (script, style, head, title, table and  ║
-- ║  its children, form and its children) -- never an error. Real    ║
-- ║  pages are not well-formed, so every lookup here is tolerant:    ║
-- ║  an unclosed tag, a missing quote, an unknown entity all degrade ║
-- ║  to "render it as plainly as possible", never a crash.           ║
-- ╚══════════════════════════════════════════════════════════════╝

local render = {}

-- ============================================================
-- Entities (§6.2: "decode to the closest thing the T1/T2 font
-- actually has" -- plain ASCII substitutes for signs, never a glyph the
-- font might not have, and never a blank box; a letter is itself, as it
-- is when the page has it in UTF-8).
-- ============================================================
local ENTITIES = {
  amp = "&", lt = "<", gt = ">", quot = "\"", apos = "'",
  nbsp = " ", mdash = "-", ndash = "-", minus = "-",
  hellip = "...", copy = "(c)", reg = "(R)", trade = "(TM)",
  lsquo = "'", rsquo = "'", ldquo = "\"", rdquo = "\"",
  sbquo = "'", bdquo = "\"",
  laquo = "<<", raquo = ">>", middot = "*", bull = "*",
  deg = " deg", plusmn = "+/-", times = "x", divide = "/",
  frac12 = "1/2", frac14 = "1/4", frac34 = "3/4",
  shy = "", zwnj = "", zwj = "",
}

-- The same signs by number, and by the numbers Windows gave some of them, which
-- pages use all the same. "it&#8217;s" was "it?s".
local SIGNS = {
  [160] = "nbsp", [169] = "copy", [171] = "laquo", [173] = "shy", [174] = "reg", [176] = "deg",
  [177] = "plusmn", [183] = "middot", [187] = "raquo", [188] = "frac14", [189] = "frac12",
  [190] = "frac34", [215] = "times", [247] = "divide", [8203] = "shy", [8204] = "zwnj", [8205] = "zwj",
  [8209] = "mdash", [8211] = "ndash", [8212] = "mdash", [8216] = "lsquo", [8217] = "rsquo",
  [8218] = "sbquo", [8220] = "ldquo", [8221] = "rdquo", [8222] = "bdquo", [8226] = "bull",
  [8230] = "hellip", [8482] = "trade", [8722] = "minus",
  [133] = "hellip", [145] = "lsquo", [146] = "rsquo", [147] = "ldquo", [148] = "rdquo",
  [149] = "bull", [150] = "ndash", [151] = "mdash",
}

-- The named letters are the characters 192 to 255, in this order.
local LETTERS = {}
do
  local n = 192
  for name in ([[Agrave Aacute Acirc Atilde Auml Aring AElig Ccedil Egrave Eacute Ecirc Euml Igrave
    Iacute Icirc Iuml ETH Ntilde Ograve Oacute Ocirc Otilde Ouml times Oslash Ugrave Uacute Ucirc Uuml
    Yacute THORN szlig agrave aacute acirc atilde auml aring aelig ccedil egrave eacute ecirc euml igrave
    iacute icirc iuml eth ntilde ograve oacute ocirc otilde ouml divide oslash ugrave uacute ucirc uuml
    yacute thorn yuml]]):gmatch("%a+") do
    LETTERS[name], n = n, n + 1
  end
end

local function byNumber(n)
  if n >= 32 and n < 127 then return string.char(n) end
  if SIGNS[n] then return ENTITIES[SIGNS[n]] end
  return (n >= 192 and n < 0x2000 or n >= 0x2E80 and n < 0xD800) and utf8.char(n) or "?"
end

--! No pattern in this file may run over text of 500 characters or more: OC
--! does that in a matcher written in Lua, some 540 instructions for every
--! character, and stops a program that computes for five seconds. A page of
--! 205 KB in long paragraphs ended in "too long without yielding". Plain finds
--! stay in C, and so do patterns on short pieces. (test_web_big_page.lua)

--- Decode HTML entities in `s`. Pure. One that is neither a letter nor in
--- the table becomes "?", the honest-substitute rule above -- never left as
--- a literal "&...;" and never something the screen can't show.
function render.decodeEntities(s)
  local at = s:find("&", 1, true)
  if not at then return s end
  local out, from = {}, 1
  while at do
    local near = s:sub(at, at + 40)              -- the longest name there is has 31
    local whole, name = near:match("^(&(#?%w+);)")
    if whole then
      local x, d = name:match("^#([xX]?)(%x+)$")
      local n = d and tonumber(d, x ~= "" and 16 or 10)
      out[#out + 1] = s:sub(from, at - 1)
      if n then out[#out + 1] = byNumber(n)
      elseif LETTERS[name] then out[#out + 1] = byNumber(LETTERS[name])
      elseif name:find("^%a") then out[#out + 1] = ENTITIES[name:lower()] or "?"
      else out[#out + 1] = whole end
      from = at + #whole
      at = from - 1
    end
    at = s:find("&", at + 1, true)
  end
  out[#out + 1] = s:sub(from)
  return table.concat(out)
end

-- s:gsub(find, put), for one byte at a time in a text of any length.
local function inPieces(s, find, put)
  local out = {}
  for i = 1, #s, 400 do out[#out + 1] = s:sub(i, i + 399):gsub(find, put) end
  return table.concat(out)
end

--! A page in the letters of old Windows has no UTF-8 in it, and each of its
--! accents was a byte the screen has no sign for.
local function fromWindows(s)
  return inPieces(s, "[\128-\255]", function(c) return byNumber(c:byte()) end)
end

-- Every run of whitespace as one space.
local function collapse(s)
  local out, last = {}, ""
  for i = 1, #s, 400 do
    local piece = s:sub(i, i + 399):gsub("%s+", " ")
    if last == " " and piece:sub(1, 1) == " " then piece = piece:sub(2) end
    if piece ~= "" then out[#out + 1], last = piece, piece:sub(-1) end
  end
  return table.concat(out)
end

-- each(part) for what stands between one `sep` and the next in `s`.
local function split(s, sep, each)
  local from = 1
  while true do
    local at = s:find(sep, from, true)
    each(s:sub(from, (at or 0) - 1))
    if not at then return end
    from = at + #sep
  end
end

-- ============================================================
-- Links: an href is relative to its page, and is HTML text
-- ============================================================

--- The address `href` means on the page at `page`, as a browser works it
--- out (RFC 3986 §5.2). One that names its own scheme is already whole. Pure.
function render.resolve(page, href)
  if href:match("^%a[%w+.-]*:") then return href end
  local scheme, host, dir, query = tostring(page):match("^(%a[%w+.-]*):(//[^/?#]*)([^?#]*)(%??[^#]*)")
  if not scheme then return href end
  if href:sub(1, 2) == "//" then return scheme .. ":" .. href end
  local path, rest = href:match("^([^?#]*)(.*)$")
  if path == "" then
    return scheme .. ":" .. host .. (dir == "" and "/" or dir) .. (rest:sub(1, 1) == "?" and rest or query .. rest)
  end
  if path:sub(1, 1) ~= "/" then path = (dir:match("^.*/") or "/") .. path end
  local out, last = {}, nil
  for seg in path:gmatch("/([^/]*)") do
    if seg == ".." then out[#out] = nil elseif seg ~= "." then out[#out + 1] = seg end
    last = seg
  end
  if last == "." or last == ".." then out[#out + 1] = "" end
  return scheme .. ":" .. host .. "/" .. table.concat(out, "/") .. rest
end

--- `s` with what an address may not hold (a space, a letter outside ASCII) as
--- its bytes. Pure.
function render.address(s)
  return (s:gsub("[%c \128-\255]", function(c) return string.format("%%%02X", c:byte()) end))
end

--- An href as the address it stands for: "&amp;" is one "&". An entity it does not know is left as it is: a "?" would change the page.
local function hrefText(s)
  s = s:gsub("^%s+", ""):gsub("%s+$", "")
  s = s:gsub("&#([xX]?)(%x+);", function(x, d)
    local n = tonumber(d, x ~= "" and 16 or 10)
    return n and n < 0x110000 and utf8.char(n) or nil
  end)
  s = s:gsub("&(%a+);", { amp = "&", lt = "<", gt = ">", quot = "\"", apos = "'" })
  return render.address(s)
end

--- Does an address name something other than a web page (a mail address)?
function render.notWeb(url)
  local scheme = url:match("^(%a[%w+.-]*):")
  return scheme ~= nil and scheme:lower() ~= "http" and scheme:lower() ~= "https"
end

-- ============================================================
-- Tokenizer: a forward scan, each(token) for every { type="text", text= }
-- and { type="tag", name=, closing=, selfclose=, raw= }. Not a DOM --
-- there is no tree, just a stream, which is enough for block/inline
-- text extraction and keeps this whole module small.
-- ============================================================

--! What is inside these is not markup. `i<n` in a script opened a tag that ran
--! to the next ">", which was the end of </script>: the script never closed
--! and the rest of the page was missing.
local RAW = { script = true, style = true }

-- Where "</name" next stands in `html`, in any case, or nil.
local function closeOf(html, name, pos)
  local at = html:find("</", pos, true)
  while at do
    if html:sub(at + 2, at + 1 + #name):lower() == name then return at end
    at = html:find("</", at + 2, true)
  end
end

--! One at a time. A list of them all came to eight times the page, and a page
--! of 119 KB ended in "not enough memory". (test_web_big_page.lua)
local function tokenize(html, each)
  local pos, n = 1, #html
  while pos <= n do
    local lt = html:find("<", pos, true)
    if not lt then
      return each({ type = "text", text = html:sub(pos) })
    end
    if lt > pos then
      each({ type = "text", text = html:sub(pos, lt - 1) })
    end
    if html:sub(lt, lt + 3) == "<!--" then
      local close = html:find("-->", lt + 4, true)
      pos = close and (close + 3) or (n + 1)
    elseif html:sub(lt, lt + 1) == "<!" then
      local gt = html:find(">", lt + 1, true)
      pos = gt and (gt + 1) or (n + 1)
    else
      local gt = html:find(">", lt + 1, true)
      if not gt then
        -- Unterminated tag at EOF: tolerate it as plain text rather
        -- than dropping the rest of the document.
        each({ type = "text", text = html:sub(lt) })
        pos = n + 1
      else
        local raw = html:sub(lt + 1, gt - 1)
        local closing = raw:sub(1, 1) == "/"
        if closing then raw = raw:sub(2) end
        local selfclose = raw:sub(-1) == "/"
        if selfclose then raw = raw:sub(1, -2) end
        local name = raw:match("^%s*([%a][%w%-]*)")
        if name then
          each({ type = "tag", name = name:lower(),
            closing = closing, selfclose = selfclose, raw = raw })
        end
        pos = gt + 1
        name = name and name:lower()
        if RAW[name or ""] and not closing then pos = closeOf(html, name, pos) or (n + 1) end
      end
    end
  end
end

--- Find an attribute's value in a tag's raw attribute text. Matches the
--- key case-insensitively (HTML attribute names are), and only when it
--- starts a word -- "href" must not match inside "data-href". Pure.
local function attrOf(raw, key)
  local lower = raw:lower()
  local i = lower:find(key, 1, true)
  while i do
    local before = raw:sub(i - 1, i - 1)
    local after = lower:sub(i + #key, i + #key)
    if (i == 1 or before:match("[%s\"']")) and after ~= "-" then
      local rest = raw:sub(i + #key)
      local v = rest:match("^%s*=%s*\"([^\"]*)\"")
        or rest:match("^%s*=%s*'([^']*)'")
        or rest:match("^%s*=%s*([^%s>]+)")
      if v then return v end
    end
    i = lower:find(key, i + 1, true)
  end
  return nil
end
render._attrOf = attrOf   -- test hook

-- Tags whose own content is never rendered at all (and, for the paired
-- ones, whose text between open and close is dropped wholesale).
-- <noscript> is not one: it is written for a browser without scripts, and it is
-- often all such a page has to say.
local SKIP_ELEMENT = { script = true, style = true, head = true, title = true,
  table = true, form = true, select = true }

-- Tags that end whatever inline run was accumulating and start a new
-- block. Headings keep their level so the caller can add a blank line
-- around them; everything else is plain prose.
--! One that is missing runs into the text before it: <dt>Apple</dt><dd>A fruit
--! read "AppleA fruit".
local BLOCK_TAG = { p = true, div = true, section = true, article = true,
  header = true, footer = true, nav = true, blockquote = true, main = true,
  aside = true, figure = true, figcaption = true, dl = true, dt = true, dd = true,
  address = true, details = true, summary = true, center = true, hr = true,
  h1 = true, h2 = true, h3 = true, h4 = true, h5 = true, h6 = true }

local VOID_TAG = { br = true, hr = true, img = true, input = true,
  meta = true, link = true, area = true, base = true, col = true,
  embed = true, source = true, track = true, wbr = true }

-- ============================================================
-- Tokens -> blocks (§6.1's named set: headings, paragraphs, lists,
-- links, <pre>, entities)
-- ============================================================

local function newState()
  return {
    blocks = {},
    links = {},          -- { url=, text= }, reference order
    buf = {},             -- inline text pieces for the block in progress
    kind = "p",
    skip = nil,            -- element name currently being skipped, or nil
    skipDepth = 0,
    inPre = false,
    preLines = nil,
    preLine = nil,
    curLinkUrl = nil,
    listStack = {},        -- { kind="ul"|"ol", n=counter }
  }
end

-- A link can stand around several blocks, or inside a <pre>: what it said so
-- far, up to a point, since one that never closes takes the rest of the page.
local function linkSays(st)
  if #st.linkText < 200 then
    st.linkText = st.linkText .. " " .. table.concat(st.buf, "", st.linkBufStart)
  end
  st.linkBufStart = 1
end

local function flushInline(st)
  local text = table.concat(st.buf)
  if st.curLinkUrl then linkSays(st) end
  -- Collapse ALL whitespace (HTML's own rule -- a literal newline in the
  -- source is just readability and must collapse like a space), THEN
  -- turn the <br> sentinel into the one kind of break that survives:
  -- a real "\n", preserved through the wrap step below as a forced line
  -- break.
  text = collapse(text)
  if text:find("\1", 1, true) then
    local parts = {}
    split(text, "\1", function(part)
      if #parts > 0 and part:sub(1, 1) == " " then part = part:sub(2) end
      parts[#parts + 1] = part
    end)
    for i = 1, #parts - 1 do
      if parts[i]:sub(-1) == " " then parts[i] = parts[i]:sub(1, -2) end
    end
    text = table.concat(parts, "\n")
  end
  local from, to = 1, #text
  while from <= to and text:find("^%s", from) do from = from + 1 end
  while to >= from and text:sub(to, to):find("%s") do to = to - 1 end
  text = text:sub(from, to)
  if text ~= "" then
    local prefix, kind = nil, st.kind
    if st.item == "new" then
      --! The first text of an item gets its mark, whatever it stands in: with
      --! a <p> inside, as every list written in Markdown with blank lines
      --! between its items has, there was none.
      local top = st.listStack[#st.listStack]
      if top and top.kind == "ol" then
        top.n = top.n + 1
        prefix = top.n .. ". "
      else
        prefix = "- "
      end
      prefix, kind = string.rep("  ", math.max(0, #st.listStack - 1)) .. prefix, "li"
      st.item = string.rep(" ", #prefix)
    elseif st.item then prefix = st.item end      -- more of it stands under the first
    st.blocks[#st.blocks + 1] = { kind = kind, text = text, prefix = prefix }
  end
  st.buf = {}
end

local function flushPre(st)
  if st.preLine then
    st.preLines[#st.preLines + 1] = table.concat(st.preLine)
    st.preLine = nil
  end
  if st.preLines and #st.preLines > 0 then
    st.blocks[#st.blocks + 1] = { kind = "pre", lines = st.preLines }
  end
  st.preLines = nil
  st.inPre = false
end

local function endLink(st)
  if not st.curLinkUrl then return end
  local rest = table.concat(st.buf, "", st.linkBufStart)
  local text = collapse(st.linkText .. " " .. rest):gsub("^ ", ""):gsub(" $", "")
  st.links[#st.links + 1] = { url = st.curLinkUrl, text = text ~= "" and text or st.curLinkUrl }
  local mark, last = string.format(" [%d] ", #st.links), st.blocks[#st.blocks]
  --! A link around a heading or a <div>, as every list of news has, left its
  --! number on a line by itself and its words out of the references.
  if st.inPre then st.preLine[#st.preLine + 1] = mark:sub(2, -2)
  elseif #st.blocks > st.linkBlock and last.text and not rest:find("%S") then last.text = last.text .. mark:sub(1, -2)
  else st.buf[#st.buf + 1] = mark end
  st.curLinkUrl, st.linkBufStart, st.linkText, st.linkBlock = nil, nil, nil, nil
end

local function startTag(st, tok)
  local name = tok.name
  -- In the head, which is otherwise skipped.
  if name == "base" and not st.base then st.base = attrOf(tok.raw, "href") end
  -- HTML lets a page leave </head> out; its body starts all the same.
  if st.skip == "head" and name == "body" then st.skip = nil end
  if st.skip then
    if name == st.skip and not tok.selfclose then st.skipDepth = st.skipDepth + 1 end
    return
  end
  if SKIP_ELEMENT[name] and not tok.selfclose then
    st.skip = name
    st.skipDepth = 1
    return
  end
  if VOID_TAG[name] or tok.selfclose then
    if name == "hr" then flushInline(st)
    elseif name == "br" then
      if st.inPre then
        if st.preLine then st.preLines[#st.preLines + 1] = table.concat(st.preLine) end
        st.preLine = {}
      else
        -- A sentinel, not a literal "\n": real HTML source is full of
        -- newlines used purely for readability, which must collapse
        -- like any other whitespace (flushInline, below) -- only an
        -- ACTUAL <br> should force a break in the rendered output.
        st.buf[#st.buf + 1] = "\1"
      end
    end
    return
  end
  if name == "pre" then
    flushInline(st)
    st.inPre = true
    st.preLines, st.preLine = {}, {}
    return
  end
  if name == "ul" or name == "ol" then
    flushInline(st)
    local n = name == "ol" and tonumber(attrOf(tok.raw, "start") or "")
    st.listStack[#st.listStack + 1] = { kind = name, n = n and math.floor(n) - 1 or 0 }
    return
  end
  if name == "li" then
    flushInline(st)
    st.kind, st.item = "p", "new"
    return
  end
  if name == "a" then
    endLink(st)                             -- one never stands inside another
    local href = hrefText(attrOf(tok.raw, "href") or "")
    if href ~= "" and not href:match("^#") and not href:lower():match("^javascript:") then
      st.curLinkUrl = href
      -- Mark where the anchor's OWN text starts in buf, so endTag can
      -- extract just that span -- not everything accumulated in this
      -- block since the last flush, which was every word of the
      -- paragraph the link happened to sit in.
      st.linkBufStart = #st.buf + 1
      st.linkText, st.linkBlock = "", #st.blocks
    end
    return
  end
  if BLOCK_TAG[name] then
    flushInline(st)
    st.kind = name:match("^h%d$") and name or "p"
    return
  end
  -- Any other tag (span, b, i, em, strong, code, ...) is transparent:
  -- its text flows into whatever block is already open.
end

local function endTag(st, tok)
  local name = tok.name
  if st.skip then
    if name == st.skip then
      st.skipDepth = st.skipDepth - 1
      if st.skipDepth <= 0 then st.skip = nil end
    end
    return
  end
  if name == "pre" then flushPre(st); return end
  if name == "a" then return endLink(st) end
  if name == "li" then
    flushInline(st)
    st.kind, st.item = "p", nil
    return
  end
  if name == "ul" or name == "ol" then
    flushInline(st)
    st.item = nil
    if #st.listStack > 0 then st.listStack[#st.listStack] = nil end
    return
  end
  if BLOCK_TAG[name] then
    flushInline(st)
    st.kind = "p"
  end
end

local function addText(st, text)
  if st.skip then return end
  text = render.decodeEntities(utf8.len(text) and text or fromWindows(text))
  if st.inPre then
    if st.curLinkUrl and #st.linkText < 200 then st.linkText = st.linkText .. text end
    local first = true
    split(text, "\n", function(part)
      if not first then
        st.preLines[#st.preLines + 1] = table.concat(st.preLine)
        st.preLine = {}
      end
      first = false
      -- A tab is one cell of the screen, and moved the columns after it.
      split(part, "\t", function(piece)
        if piece ~= "" then st.preLine[#st.preLine + 1] = piece end
        st.preLine[#st.preLine + 1] = "    "
      end)
      st.preLine[#st.preLine] = nil
    end)
  else
    st.buf[#st.buf + 1] = text
  end
end

--- Tokens -> blocks + links + the page's <base>, or nil. Exposed mainly for
--- tests; render() is the real entry point.
function render.toBlocks(html)
  local st = newState()
  tokenize(html, function(tok)
    if tok.type == "text" then
      addText(st, tok.text)
    elseif tok.closing then
      endTag(st, tok)
    else
      startTag(st, tok)
    end
  end)
  if not st.inPre then flushInline(st) end
  endLink(st)
  if st.inPre then flushPre(st) end
  return st.blocks, st.links, st.base and hrefText(st.base)
end

-- ============================================================
-- Word wrap (§6.2): wrap at width, <pre> never wraps (it scrolls
-- sideways -- the caller's job, not this module's: a pre block's lines
-- are handed through unmodified, however wide they are).
-- ============================================================

--- How many columns `s` takes: one a character, whatever its bytes; and one a
--- byte where they make no characters.
function render.cols(s) return utf8.len(s) or #s end

--- Columns `a` to `b` of `s`.
function render.cut(s, a, b)
  if #s <= b - a + 1 and a == 1 then return s end
  local n = utf8.len(s)
  if not n or n == #s then return s:sub(a, b) end
  if a > n then return "" end
  return s:sub(utf8.offset(s, a), b >= n and #s or utf8.offset(s, b + 1) - 1)
end

--- Word-wrap `text` to `width` columns. Breaks only at spaces; a single
--- token longer than `width` is hard-broken (same shape as this tree's
--- other wrap helpers -- shell.chat.wrapLine, dialogs.lua's wrapText).
--- Pure.
function render.wrapText(text, width)
  width = math.max(1, width)
  local out = {}
  split(text, "\n", function(rawLine)
    if rawLine == "" then
      out[#out + 1] = ""
    else
      local line = ""
      split(collapse(rawLine), " ", function(word)
        if word == "" then return end
        local candidate = (line == "") and word or (line .. " " .. word)
        --! A Russian page was wrapped at half the screen, and a long word of it
        --! cut in the middle of a letter: this counted bytes.
        if #candidate <= width or render.cols(candidate) <= width then
          line = candidate
        else
          if line ~= "" then out[#out + 1] = line end
          local at, left, whole = 1, render.cols(word), utf8.len(word)
          while left > width do
            local to = whole and utf8.offset(word, width + 1, at) or at + width
            out[#out + 1] = word:sub(at, to - 1)
            at, left = to, left - width
          end
          line = word:sub(at)
        end
      end)
      out[#out + 1] = line
    end
  end)
  return out
end

-- ============================================================
-- The public entry point
-- ============================================================

--- render(html, width, url) -> { lines, links }
--- `lines` is ready to print, one per screen row, already wrapped to
--- `width` minus the one-column gutter §6.2 asks for. `links` is the
--- numbered list the inline [N] markers refer to, in reference order
--- (1-indexed, matching links[1] == the text's first [1]). With `url`, the
--- page's own address, every link in it is a whole one.
function render.render(html, width, url)
  html = type(html) == "string" and html or ""
  width = math.max(10, math.floor(tonumber(width) or 80))
  local usable = width - 1   -- the gutter §6.2 asks for

  local blocks, links, base = render.toBlocks(html)
  if url then
    base = base and render.resolve(url, base) or url
    for _, l in ipairs(links) do
      local bare = l.text == l.url
      l.url = render.resolve(base, l.url)
      if bare then l.text = l.url end
    end
  end
  local lines = {}
  local prevKind = nil
  for _, b in ipairs(blocks) do
    local isHeading = b.kind and b.kind:match("^h%d$") ~= nil
    if isHeading and #lines > 0 then lines[#lines + 1] = "" end
    if b.kind == "pre" then
      if #lines > 0 then lines[#lines + 1] = "" end
      for _, l in ipairs(b.lines) do lines[#lines + 1] = l end
      lines[#lines + 1] = ""
    else
      local prefix = b.prefix or ""
      local wrapped = render.wrapText(b.text, math.max(1, usable - #prefix))
      for i, l in ipairs(wrapped) do
        lines[#lines + 1] = (i == 1) and (prefix .. l) or (string.rep(" ", #prefix) .. l)
      end
      if isHeading then lines[#lines + 1] = "" end
    end
    prevKind = b.kind
  end
  -- Trim a trailing blank line (block separators can leave one).
  while #lines > 0 and lines[#lines] == "" do lines[#lines] = nil end

  if #links > 0 then
    lines[#lines + 1] = ""
    lines[#lines + 1] = "References:"
    for i, l in ipairs(links) do
      local says = "[" .. i .. "] " .. (l.text ~= l.url and l.text .. " -- " or "") .. l.url
      for _, wl in ipairs(render.wrapText(says, usable)) do
        lines[#lines + 1] = wl
      end
    end
  end

  return { lines = lines, links = links }
end

--- A page that is plain text: a line is a line, and only one too long for the
--- screen is wrapped. Pure.
function render.plain(text, width)
  local lines, usable = {}, math.max(10, math.floor(tonumber(width) or 80)) - 1
  if not utf8.len(text) then text = fromWindows(text) end
  split(text, "\n", function(l)
    if l:sub(-1) == "\r" then l = l:sub(1, -2) end
    if l:find("\t", 1, true) then l = inPieces(l, "\t", "    ") end
    if render.cols(l) <= usable then lines[#lines + 1] = l
    else for _, w in ipairs(render.wrapText(l, usable)) do lines[#lines + 1] = w end end
  end)
  while #lines > 0 and lines[#lines] == "" do lines[#lines] = nil end
  return { lines = lines, links = {} }
end

return render
