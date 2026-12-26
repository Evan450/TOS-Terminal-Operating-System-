-- ╔══════════════════════════════════════════════════════════════════╗
-- ║  Regression Test: a long page can be opened                        ║
-- ║                                                                    ║
-- ║  web reads pages of up to 256 KB. Its renderer ran patterns over   ║
-- ║  whole paragraphs, and OpenComputers runs a pattern on 500         ║
-- ║  characters or more in a matcher written in Lua. A program that    ║
-- ║  computes for five seconds is stopped: on a booted machine 205 KB  ║
-- ║  of long paragraphs ended in "too long without yielding"           ║
-- ║  (2026-12-23).                                                     ║
-- ║                                                                    ║
-- ║  The real renderer, with its work counted (fixture_work.lua).      ║
-- ╚══════════════════════════════════════════════════════════════════╝
-- Run: lua usr/lib/tests/test_web_big_page.lua   (from TOS-Dev)

local passed, failed = 0, 0
local function test(name, cond, detail)
  if cond then passed = passed + 1; print("  PASS: " .. name)
  else
    failed = failed + 1
    print("  FAIL: " .. name .. (detail ~= nil and ("  (" .. tostring(detail) .. ")") or ""))
  end
end

-- Beside TOS-Dev here, inside it on the public dev branch.
local RENDER = "TOS-Extras/web/browser/render.lua"
do
  local f = io.open(RENDER, "rb")
  if not f then
    RENDER = "../" .. RENDER
    f = io.open(RENDER, "rb")
  end
  if not f then
    print("  SKIP: TOS-Extras is not here")
    print("Results: 0 passed, 0 failed"); print("All tests passed."); return
  end
  f:close()
end

local WORK = dofile("usr/lib/tests/fixture_work.lua")
local render = dofile(RENDER)

-- The headless machine did about 95 million instructions a second, and five
-- seconds are all there is. A tenth of that leaves room for a slow server.
local LIMIT = 47500000
local SIZE = 256 * 1024
local function fill(piece) return piece:rep(SIZE // #piece) end

print("=== a long page can be opened ===")
for _, c in ipairs({
  { "long paragraphs", fill("<p>" .. ("word "):rep(400) .. "</p>\n"), "word word" },
  { "one text without a tag", fill("word "), "word word" },
  { "one <pre>", "<pre>" .. fill("a line of code\n") .. "</pre>", "a line of code" },
  { "one script", "<script>" .. fill("if (a < b) c(); ") .. "</SCRIPT><p>the page</p>", "the page" },
  { "one style", "<style>" .. fill("p > a { } ") .. "</style><p>the page</p>", "the page" },
  { "one comment", "<!--" .. fill("something - ") .. "--><p>the page</p>", "the page" },
  { "a comment that never ends", "<p>the page</p>" .. fill("<!-- a <p>x</p> "), "the page" },
  { "nothing but links", fill('<a href="/docs/page.html?x=1&amp;y=2">link</a> '), "link [1]" },
  { "nothing but entities", fill("&amp;&lt;&nbsp;x "), "&< x" },
  { "ampersands that are none", fill("&&&& & "), "&&&& &" },
  { "one word", ("x"):rep(SIZE), "xxx" },
  { "nothing but spaces", (" "):rep(SIZE) .. "the page", "the page" },
  { "nothing but <br>", fill("<br> ") .. "the page", "the page" },
  { "one text in Russian", "<p>" .. fill("слово "), "слово слово" },
  { "one text in the letters of old Windows", "<p>" .. fill("caf\233 "), "café café" },
  { "a link that never closes", '<a href="/x">' .. fill("<p>word</p>"), "word" },
  { "one list of one item", "<ul><li>" .. fill("item ") .. "</ul>", "- item" },
}) do
  local work, out = WORK.of(render.render, c[2], 80, "http://a.test/dir/x.html")
  test(c[1], work < LIMIT, string.format("%.0f million instructions", work / 1e6))
  local seen = false
  for _, l in ipairs(out.lines) do if l:find(c[3], 1, true) then seen = true; break end end
  test("...and it is read", seen, out.lines[1])
end

-- What is no HTML.
for _, c in ipairs({
  { "a text file of short lines", fill("a\tline of text\r\n"), "a    line of text" },
  { "a text file of one line", fill("word\t"), "word word" },
  { "one in the letters of old Windows", fill("caf\233 "), "café café" },
}) do
  local work, out = WORK.of(render.plain, c[2], 80)
  test(c[1], work < LIMIT, string.format("%.0f million instructions", work / 1e6))
  test("...and it is read", out.lines[1] and out.lines[1]:find(c[3], 1, true) ~= nil, out.lines[1])
end

print("\n-- in the memory a computer has --")
do
  -- A page of many short tags, as a site's front page is. The renderer first
  -- made a table for every tag and every text between two: 1035 KB at the
  -- worst moment for the 119 KB of www.wikipedia.org, which ended in "not
  -- enough memory" on 2 MB (headless, 2026-12-25).
  local page = "<html><body>" .. ('<div class="lang"><a href="//en.example.org/" title="English">'
    .. '<strong>English</strong> <small><bdi>1 000 000</bdi> <span>articles</span></small></a></div>\n'):rep(700)
    .. "</body></html>"
  collectgarbage(); collectgarbage()
  local base, peak = collectgarbage("count"), 0
  debug.sethook(function()
    collectgarbage()
    peak = math.max(peak, collectgarbage("count") - base)
  end, "", 50000)
  local out = render.render(page, 80, "https://www.example.org/")
  debug.sethook()
  collectgarbage()
  local kept = collectgarbage("count") - base
  test("reading a page takes little more than what is kept of it", peak < kept * 2,
    string.format("%.0f KB at the worst, %.0f KB kept, of %.0f KB", peak, kept, #page / 1024))
  test("...and it is all there", #out.links == 700 and out.lines[1] == "English 1 000 000 articles [1]", out.lines[1])
end

print("\n-- cut into pieces, a page reads the same --")
do
  -- The whitespace and the entities stand on every side of a place where the
  -- text may be cut, whatever that place is.
  local ok, where = true, nil
  for pad = 380, 420 do
    local x = ("x"):rep(pad)
    local out = render.render("<p>" .. x .. " \n\t &amp;  <b> y</b>&nbsp; &#65;<br> z </p>", 1000)
    if out.lines[1] ~= x .. " & y A" or out.lines[2] ~= "z" then ok, where = false, pad end
  end
  test("wherever the cut falls", ok, where)
  local out = render.render("<pre>one\n\n  two\n</pre><p>three</p>", 80)
  test("a <pre> keeps its lines and its spaces", table.concat(out.lines, "|") == "one||  two|||three",
    table.concat(out.lines, "|"))
end

print()
print(string.format("Results: %d passed, %d failed", passed, failed))
if failed > 0 then print("*** TESTS FAILED ***"); os.exit(1)
else print("All tests passed.") end
