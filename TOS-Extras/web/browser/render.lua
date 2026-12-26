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
-- actually has" -- plain ASCII substitutes, never a glyph the font
-- might not have, and never a blank box).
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
}

--! No pattern in this file may run over text of 500 characters or more: OC
--! does that in a matcher written in Lua, some 540 instructions for every
--! character, and stops a program that computes for five seconds. A page of
--! 205 KB in long paragraphs ended in "too long without yielding". Plain finds
--! stay in C, and so do patterns on short pieces. (test_web_big_page.lua)

--- Decode HTML entities in `s` to plain ASCII. Pure. An entity this
--- table (or a numeric reference under 128) doesn't cover becomes "?",
--- the honest-substitute rule above -- never left as a literal "&...;"
--- and never a byte the screen can't show.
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
      if n then out[#out + 1] = (n >= 32 and n < 127) and string.char(n) or "?"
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

--- An href as the address it stands for: "&amp;" is one "&", and what an
--- address may not hold (a space, a letter outside ASCII) goes as its bytes.
--- An entity it does not know is left as it is: a "?" would change the page.
local function hrefText(s)
  s = s:gsub("^%s+", ""):gsub("%s+$", "")
  s = s:gsub("&#([xX]?)(%x+);", function(x, d)
    local n = tonumber(d, x ~= "" and 16 or 10)
    return n and n < 0x110000 and utf8.char(n) or nil
  end)
  s = s:gsub("&(%a+);", { amp = "&", lt = "<", gt = ">", quot = "\"", apos = "'" })
  return (s:gsub("[%c \128-\255]", function(c) return string.format("%%%02X", c:byte()) end))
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
local SKIP_ELEMENT = { script = true, style = true, head = true, title = true,
  table = true, form = true, select = true, noscript = true }

-- Tags that end whatever inline run was accumulating and start a new
-- block. Headings keep their level so the caller can add a blank line
-- around them; everything else is plain prose.
local BLOCK_TAG = { p = true, div = true, section = true, article = true,
  header = true, footer = true, nav = true, blockquote = true,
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
    linkStack = {},        -- nested <a> depth guard (never actually nests)
    curLinkUrl = nil,
    listStack = {},        -- { kind="ul"|"ol", n=counter }
    liDepth = 0,
  }
end

local function flushInline(st)
  local text = table.concat(st.buf)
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
    local prefix = nil
    if st.kind == "li" then
      local top = st.listStack[#st.listStack]
      if top and top.kind == "ol" then
        top.n = top.n + 1
        prefix = top.n .. ". "
      else
        prefix = "- "
      end
      prefix = string.rep("  ", math.max(0, #st.listStack - 1)) .. prefix
    end
    st.blocks[#st.blocks + 1] = { kind = st.kind, text = text, prefix = prefix }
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
    if name == "br" then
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
    st.listStack[#st.listStack + 1] = { kind = name, n = 0 }
    return
  end
  if name == "li" then
    flushInline(st)
    st.kind = "li"
    return
  end
  if name == "a" then
    local href = hrefText(attrOf(tok.raw, "href") or "")
    if href ~= "" and not href:match("^#") and not href:lower():match("^javascript:") then
      st.curLinkUrl = href
      -- Mark where the anchor's OWN text starts in buf, so endTag can
      -- extract just that span -- not everything accumulated in this
      -- block since the last flush, which was every word of the
      -- paragraph the link happened to sit in.
      st.linkBufStart = #st.buf + 1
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
  if name == "a" then
    if st.curLinkUrl then
      local start = st.linkBufStart or (#st.buf + 1)
      local text = table.concat(st.buf, "", start):gsub("^%s+", ""):gsub("%s+$", "")
      st.links[#st.links + 1] = { url = st.curLinkUrl, text = text ~= "" and text or st.curLinkUrl }
      st.buf[#st.buf + 1] = string.format(" [%d] ", #st.links)
      st.curLinkUrl = nil
      st.linkBufStart = nil
    end
    return
  end
  if name == "li" then
    flushInline(st)
    st.kind = "p"
    return
  end
  if name == "ul" or name == "ol" then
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
  text = render.decodeEntities(text)
  if st.inPre then
    local first = true
    split(text, "\n", function(part)
      if not first then
        st.preLines[#st.preLines + 1] = table.concat(st.preLine)
        st.preLine = {}
      end
      first = false
      if part ~= "" then st.preLine[#st.preLine + 1] = part end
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
  if st.inPre then flushPre(st) else flushInline(st) end
  return st.blocks, st.links, st.base and hrefText(st.base)
end

-- ============================================================
-- Word wrap (§6.2): wrap at width, <pre> never wraps (it scrolls
-- sideways -- the caller's job, not this module's: a pre block's lines
-- are handed through unmodified, however wide they are).
-- ============================================================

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
        if #candidate <= width then
          line = candidate
        else
          if line ~= "" then out[#out + 1] = line end
          local at = 1
          while #word - at + 1 > width do
            out[#out + 1] = word:sub(at, at + width - 1)
            at = at + width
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
      for _, wl in ipairs(render.wrapText(string.format("[%d] %s -- %s", i, l.text, l.url), usable)) do
        lines[#lines + 1] = wl
      end
    end
  end

  return { lines = lines, links = links }
end

return render
