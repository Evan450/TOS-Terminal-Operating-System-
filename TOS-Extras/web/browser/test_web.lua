-- ╔══════════════════════════════════════════════════════════╗
-- ║  Test: web — the HTML renderer (browser-spec-draft.md §6)  ║
-- ║                                                            ║
-- ║  render.lua is pure (§6.3: "touches no network, no screen, ║
-- ║  no filesystem"), so all of it tests off-box against       ║
-- ║  fixture HTML, exactly as the spec asks for.                ║
-- ╚══════════════════════════════════════════════════════════╝
-- Run: lua web/browser/test_web.lua   (from the TOS-Extras root)

local passed, failed = 0, 0
local function test(name, cond)
  if cond then passed = passed + 1; print("  PASS: " .. name)
  else failed = failed + 1; print("  FAIL: " .. name) end
end
local function eq(name, expected, actual)
  test(name .. "  (got " .. tostring(actual) .. ")", expected == actual)
end

local here = (arg and arg[0]) or "web/browser/test_web.lua"
local base = here:gsub("[^/\\]*$", "")
local function findChunk(rel, roots)
  for _, root in ipairs(roots) do
    local chunk = loadfile(root .. rel)
    if chunk then return chunk end
  end
  error("cannot find " .. rel)
end

local render = findChunk("render.lua", { base, "web/browser/", "TOS-Extras/web/browser/" })()

-- Joins rendered lines with "\n" so a test can grep across wraps without
-- caring exactly where a line broke.
local function text(html, width)
  return table.concat(render.render(html, width or 80).lines, "\n")
end

print("=== web (HTML renderer) Tests ===")
print()

-- ── Entities (§6.2: "decode to the closest thing the T1/T2 font has") ─
eq("amp", "a & b", render.decodeEntities("a &amp; b"))
eq("lt/gt", "<x>", render.decodeEntities("&lt;x&gt;"))
eq("mdash becomes a plain hyphen, not a glyph the font may lack",
  "a - b", render.decodeEntities("a &mdash; b"))
eq("nbsp becomes a plain space", "a b", render.decodeEntities("a&nbsp;b"))
eq("decimal numeric reference", "A", render.decodeEntities("&#65;"))
eq("hex numeric reference", "A", render.decodeEntities("&#x41;"))
eq("an unknown entity is an honest ? , never a dropped/blank glyph",
  "a ? b", render.decodeEntities("a &zzznosuch; b"))
eq("a numeric reference outside printable ASCII is also ?",
  "?", render.decodeEntities("&#8364;"))   -- Euro sign
eq("a name with a number in it", "1/2 cup", render.decodeEntities("&frac12; cup"))
eq("what is decoded is not decoded again", "&lt; &A;", render.decodeEntities("&amp;lt; &&#65;;"))

-- ── Paragraphs + wrapping ────────────────────────────────────────────
do
  local out = render.render("<p>" .. string.rep("word ", 20):gsub("%s+$", "") .. "</p>", 20)
  test("every wrapped line fits the width", (function()
    for _, l in ipairs(out.lines) do if #l > 19 then return false end end
    return true
  end)())
  test("no word was split across the wrap (none contain a broken 'word')",
    not table.concat(out.lines, " "):find("wor d", 1, true))
end

eq("whitespace inside a paragraph collapses, same as a real browser",
  "a b", text("<p>a   \n  b</p>"))

-- ── Headings ─────────────────────────────────────────────────────────
do
  local out = render.render("<h1>Title</h1><p>Body text.</p>", 80)
  eq("heading text present", "Title", out.lines[1])
  eq("a blank line separates the heading from what follows", "", out.lines[2])
  eq("body follows", "Body text.", out.lines[3])
end

-- ── Lists ────────────────────────────────────────────────────────────
eq("unordered list uses a dash bullet", "- one\n- two",
  text("<ul><li>one</li><li>two</li></ul>"))
eq("ordered list auto-numbers from 1", "1. one\n2. two",
  text("<ol><li>one</li><li>two</li></ol>"))
eq("a fresh list restarts its own counter from 1",
  "1. a\n1. b", text("<ol><li>a</li></ol><ol><li>b</li></ol>"))
test("a nested list indents under its parent item",
  text("<ul><li>A<ul><li>A1</li></ul></li></ul>"):find("  %- A1") ~= nil)

-- ── Links (§6.2: bracketed ordinal + numbered footer) ───────────────
do
  local out = render.render('<p>See <a href="http://example.com/x">the docs</a> here.</p>', 80)
  eq("exactly one link collected", 1, #out.links)
  eq("link url", "http://example.com/x", out.links[1].url)
  eq("link text is ONLY the anchor's own words, not the whole paragraph",
    "the docs", out.links[1].text)
  test("the inline marker [1] appears in the body text",
    table.concat(out.lines, " "):find("%[1%]") ~= nil)
  test("the footer references the same url",
    table.concat(out.lines, " "):find("http://example.com/x", 1, true) ~= nil)
end
eq("a link with no text falls back to its own url as the label",
  "http://x.test", render.render('<a href="http://x.test"></a>', 80).links[1].text)
eq("an in-page anchor (#fragment) is not collected as a link",
  0, #render.render('<a href="#top">top</a>', 80).links)
eq("a javascript: href is not collected as a link",
  0, #render.render('<a href="javascript:alert(1)">x</a>', 80).links)
do
  -- The bug this guards against: the link-text capture used to concat
  -- the WHOLE accumulated paragraph buffer, not just what was typed
  -- between <a> and </a> -- so a link near the end of a long sentence
  -- came out holding the entire sentence as its "text".
  local out = render.render(
    '<p>A long sentence leads up to <a href="http://x.test">a short link</a>.</p>', 80)
  eq("link text does not include the text BEFORE the anchor opened",
    "a short link", out.links[1].text)
end

-- ── <pre> (§6.2: never wraps, scrolls sideways instead) ──────────────
do
  local out = render.render("<pre>line one\n   two  spaced   out</pre>", 10)
  eq("pre keeps its own line breaks", "line one", out.lines[1])
  test("pre is not word-wrapped even past the width",
    out.lines[2]:find("two  spaced   out", 1, true) ~= nil)
  eq("internal whitespace in <pre> is preserved exactly, unlike prose",
    "   two  spaced   out", out.lines[2])
end

-- ── <br> forces a line break without starting a new block ───────────
eq("br breaks the line", "one\ntwo", text("<p>one<br>two</p>"))

-- ── Skipped elements never reach the output ──────────────────────────
do
  local out = text("<head><title>T</title><style>.c{color:red}</style></head>"
    .. "<body><script>alert(1)</script><p>visible</p></body>")
  test("title is not rendered", not out:find("T", 1, true))
  test("style rules are not rendered", not out:find("color", 1, true))
  test("script contents are not rendered", not out:find("alert", 1, true))
  test("the real body text still comes through", out:find("visible", 1, true) ~= nil)
end

-- ── Inline/transparent tags pass their text through unchanged ───────
eq("b/i/em/strong/span are transparent to their surrounding block",
  "bold italic span", text("<p><b>bold</b> <i>italic</i> <span>span</span></p>"))

-- ── Tolerance: real pages are not well-formed ────────────────────────
test("an unterminated tag at EOF degrades to plain text, not a crash",
  pcall(render.render, "<p>hello <b>world", 40))
test("a tag with no closing '>' at EOF does not crash",
  pcall(render.render, "<p>hello <b", 40))
eq("a comment is removed entirely", "before after",
  text("<p>before <!-- a comment --> after</p>"))
eq("a DOCTYPE declaration is removed", "text",
  text("<!DOCTYPE html><p>text</p>"))

-- ── A script is not markup ───────────────────────────────────────────
-- "i<n" opened a tag that ran to the next ">", which was the one in
-- </script>, so the script never ended and the rest of the page was gone.
eq("a '<' inside a script does not swallow the page", "before\nafter",
  text("<p>before</p><script>for(var i=0;i<n;i++){go(i)}</script><p>after</p>"))
eq("nor one in a style, whatever case the tags are in", "before\nafter",
  text("<p>before</p><STYLE>a::before{content:'<b'}</Style><p>after</p>"))
eq("a tag named in a script does not end it", "after",
  text("<script>document.write('<p>no</p></scr' + 'ipt>')</script><p>after</p>"))
eq("a script that never ends takes the rest, as in a browser", "before",
  text("<p>before</p><script>if (a<b) {"))
eq("a head that is never closed ends where the body starts", "shown",
  text("<html><head><title>T</title><body><p>shown</p></body></html>"))

-- ── Where a link goes ────────────────────────────────────────────────
do
  local PAGE = "http://example.com/dir/page.html?x=1#here"
  for _, c in ipairs({
    { "other.html", "http://example.com/dir/other.html" },
    { "/top.html", "http://example.com/top.html" },
    { "../up.html", "http://example.com/up.html" },
    { "../../../up.html", "http://example.com/up.html" },
    { "./sub/./a/../b.html", "http://example.com/dir/sub/b.html" },
    { "sub/", "http://example.com/dir/sub/" },
    { "..", "http://example.com/" },
    { "?q=2", "http://example.com/dir/page.html?q=2" },
    { "a.html?back=/x/../y", "http://example.com/dir/a.html?back=/x/../y" },
    { "//cdn.test/lib", "http://cdn.test/lib" },
    { "https://other.test/a", "https://other.test/a" },
    { "mailto:a@b.test", "mailto:a@b.test" },
  }) do
    eq(c[1] .. " goes where a browser would take it", c[2], render.resolve(PAGE, c[1]))
  end
  eq("a page with no path of its own", "http://example.com/a.html",
    render.resolve("http://example.com", "a.html"))
  eq("a port is kept", "http://example.com:8080/a.html",
    render.resolve("http://example.com:8080/x/y", "/a.html"))

  local out = render.render('<p><a href="next.html">next</a></p>', 80, PAGE)
  eq("a page's links are whole addresses", "http://example.com/dir/next.html", out.links[1].url)
  test("...in its list of references too",
    table.concat(out.lines, " "):find("http://example.com/dir/next.html", 1, true) ~= nil)
  out = render.render('<head><base href="/docs/"></head><p><a href="a.html">a</a></p>', 80, PAGE)
  eq("<base> moves them", "http://example.com/docs/a.html", out.links[1].url)
  local function href(h) return render.render('<a href="' .. h .. '">x</a>', 80, PAGE).links[1].url end
  eq("&amp; in a link is one &", "http://example.com/q?a=1&b=2", href("/q?a=1&amp;b=2"))
  eq("...by number too", "http://example.com/q?a=1&b=2", href("/q?a=1&#38;b=2"))
  eq("a name that only looks like an entity is left", "http://example.com/q?a=1&copy=2", href("/q?a=1&copy=2"))
  eq("a space is sent as one", "http://example.com/my%20page.html", href(" /my page.html "))
  eq("a letter outside ASCII goes as its bytes", "http://example.com/caf%C3%A9", href("/caf\195\169"))
  eq("...by number too", "http://example.com/caf%C3%A9", href("/caf&#233;"))
end

-- ── Safety on degenerate input ───────────────────────────────────────
do
  local ok1, out1 = pcall(render.render, "", 80)
  test("empty input does not raise", ok1)
  eq("...and produces no lines", 0, ok1 and #out1.lines)
  local ok2 = pcall(render.render, nil, 80)
  test("nil html does not raise", ok2)
  local ok3 = pcall(render.render, "<p>x</p>", 0)
  test("a width of 0 does not raise (clamped to a sane minimum)", ok3)
end

-- ── What a person reads in the first pages they open ─────────────────
do
  local function page(html, width) return table.concat(render.render(html, width or 60, "http://a.test/d/p.html").lines, "\n") end

  eq("signs by number", 'it\'s "so" - 10 deg ...', render.decodeEntities("it&#8217;s &#8220;so&#8221; &#8212; 10&nbsp;&#176; &#x2026;"):gsub("10  ?deg", "10 deg"))
  eq("...and by the numbers Windows gave them", "it's - so", render.decodeEntities("it&#146;s &#150; so"))
  eq("a letter is itself, by name and by number", "Café Über Привет", render.decodeEntities("Caf&eacute; &Uuml;ber &#x41F;&#1088;&#1080;&#1074;&#1077;&#1090;"))
  eq("a page in the letters of old Windows", "Café - naïve", page("<p>Caf\233 \150 na\239ve</p>"))

  eq("a line holds as many Russian letters as English ones", "Съешь ещё этих мягких французских булок",
    page("<p>Съешь ещё этих мягких французских булок</p>", 45))
  local whole = true
  for _, l in ipairs(render.render("<p>" .. ("длинноеслово"):rep(9) .. "</p>", 20).lines) do
    whole = whole and utf8.len(l) and utf8.len(l) <= 19
  end
  test("a long word is never cut inside a letter", whole)

  eq("a list of terms", "Apple\nA fruit\nBeet\nA root", page("<dl><dt>Apple</dt><dd>A fruit</dd><dt>Beet</dt><dd>A root</dd></dl>"))
  eq("what stands beside the page's text", "One\nTwo\nCap", page("<main>One</main><aside>Two</aside><figure><figcaption>Cap</figcaption></figure>"))
  eq("a line across the page parts two texts", "Before\nafter", page("Before<hr>after"))
  eq("a list item with a paragraph in it has its mark", "- first\n  second\n- third",
    page("<ul><li><p>first</p><p>second</p></li><li>third</li></ul>"))
  eq("a list begins where it says", "5. five\n6. six", page("<ol start=5><li>five</li><li>six</li></ol>"))
  eq("text after a list is not in it", "- a\nafter", page("<ul><li>a</ul>after"))
  eq("a page for browsers without scripts", "Please log in here.", page("<noscript>Please log in here.</noscript>"))
  eq("a tab in a <pre> is not one cell", "a    b", page("<pre>a\tb</pre>"))

  eq("a link around a heading keeps its words and its number", "Big news [1]\n\nReferences:\n[1] Big news -- http://a.test/x",
    (page('<a href="/x"><h3>Big news</h3></a>'):gsub("\n\n\n", "\n\n")))
  eq("...around a block in a list too", "- one [1]\n- two [2]", page('<ul><li><a href="/x">one</a></li><li><a href="/y"><div>two</div></a></li></ul>'):match("^(.-)\n\n"))
  eq("a folder's list, as servers write it", "a.txt[1]   12\nb.txt[2]   13",
    page('<pre><a href="a.txt">a.txt</a>   12\n<a href="b.txt">b.txt</a>   13</pre>'):match("^(.-)\n\n"))
  eq("a link without words is there once", "[1] http://a.test/a.txt", page('<a href="/a.txt"></a>'):match("References:\n(.*)$"))
  eq("a link nobody closed ends at the next one", "one [1] two [2]", page('<p><a href="/1">one <a href="/2">two</a></p>'):match("^(.-)\n\n"))
  test("...and is there at the end of the page", page('<p>x <a href="/z">one<p>two'):find("%[1%] one two %-%- http://a%.test/z"))

  eq("a text file keeps its lines", "a\n  b    c\n\n- d", table.concat(render.plain("a\r\n  b\tc\r\n\r\n- d\r\n", 40).lines, "\n"))
  eq("...and only what is too long for the screen is wrapped", "  short\nlong long\nlong", table.concat(render.plain("  short\nlong long long", 12).lines, "\n"))
end

print()
print(string.format("Results: %d passed, %d failed", passed, failed))
if failed > 0 then print("*** TESTS FAILED ***"); os.exit(1)
else print("All tests passed.") end
return true
