-- ╔══════════════════════════════════════════════════════════════╗
-- ║  Test: web's browser screen, driven like an operator would   ║
-- ║                                                              ║
-- ║  Loads the REAL init.lua inside a fake of the package        ║
-- ║  sandbox (a GPU that keeps a screen buffer, a keyboard fed    ║
-- ║  from a script, a fake `internet` capability) and types at    ║
-- ║  it: opening a url, following a numbered link, going back,    ║
-- ║  scrolling, and the no-capability / no-card / fetch-failure    ║
-- ║  paths. render.lua has its own tests; this is the seam between ║
-- ║  keys, the fetch, and the screen.                                ║
-- ╚══════════════════════════════════════════════════════════════╝
-- Run: lua web/browser/test_web_ui.lua   (from the TOS-Extras root)

local passed, failed = 0, 0
local function test(name, cond, got)
  if cond then passed = passed + 1; print("  PASS: " .. name)
  else failed = failed + 1; print("  FAIL: " .. name .. (got ~= nil and "  (" .. tostring(got) .. ")" or "")) end
end

local ROOT = "web/browser/"

local function key(code, ch) return { "key_down", "kbd", ch or 0, code } end
local function char(c) return key(0, c:byte()) end
local function typed(s) local t = {} for c in s:gmatch(".") do t[#t + 1] = char(c) end return t end
local ENTER, UP, DOWN, LEFT, RIGHT = key(28, 13), key(200), key(208), key(203), key(205)
local BKSP, F10 = key(14, 8), key(68)
local function script(...)
  local out = {}
  for _, part in ipairs({ ... }) do
    if part[1] == "key_down" then out[#out + 1] = part
    else for _, k in ipairs(part) do out[#out + 1] = k end end
  end
  return out
end

-- `pages`: url -> html (or a function returning nil, err for a failure
-- case). `opts.noInternet` skips injecting the capability at all, the
-- way the sandbox behaves when the manifest grant was refused.
local function run(opts)
  opts = opts or {}
  local W, H = opts.W or 80, opts.H or 25
  local fx = { screens = {}, pages = opts.pages or {}, asked = {} }
  local rows = {}
  for y = 1, H do rows[y] = {} for x = 1, W do rows[y][x] = " " end end
  local function text() local t = {} for y = 1, H do t[y] = table.concat(rows[y]) end return table.concat(t, "\n") end
  local gpu = {
    getResolution = function() return W, H end,
    getDepth = function() return 8 end,
    setForeground = function() end, setBackground = function() end,
    set = function(x, y, s)
      if y < 1 or y > H then return end
      if not utf8.len(s) then rows[y][x] = "BYTES"; return end          -- half a letter
      for _, c in utf8.codes(s) do if x >= 1 and x <= W then rows[y][x] = utf8.char(c) end x = x + 1 end
    end,
    fill = function(x, y, w, h, ch)
      for yy = y, y + h - 1 do for xx = x, x + w - 1 do
        if yy >= 1 and yy <= H and xx >= 1 and xx <= W then rows[yy][xx] = ch end
      end end
    end,
  }
  local component = {
    list = function(t) local done = false
      return function() if done or t ~= "gpu" then return nil end done = true return "gpu", "gpu" end end,
    proxy = function() return gpu end,
  }
  local queue = {}
  for _, k in ipairs(opts.keys or {}) do queue[#queue + 1] = k end
  local spare = 0
  local computer = {
    pullSignal = function()
      fx.screens[#fx.screens + 1] = text()
      local s = table.remove(queue, 1)
      if s and s[1] == "WIPE" then
        for y = 1, H do for x = 1, W do rows[y][x] = " " end end
      end
      if s then return table.unpack(s) end
      spare = spare + 1
      if spare > 8 then error("the key script ran out", 0) end
      return "interrupted"
    end,
  }
  -- NOT "opts.noInternet and nil or {...}" -- that classic and/or
  -- ternary breaks exactly when the "true" branch is nil, which it is
  -- here on purpose (opts.noInternet means absent, not an empty table).
  local internet = nil
  if not opts.noInternet then
    internet = {
      status = function() return opts.cardStatus or { present = true, http = true, enabled = true } end,
      available = function() return not opts.noCard end,
      get = function(url, o)
        fx.asked[#fx.asked + 1] = url
        local page = fx.pages[url]
        if page == nil then return nil, "404 not found" end
        if type(page) == "function" then return page() end
        return page, nil, { status = 200, headers = { ["Content-Type"] = { opts.mime } } }
      end,
    }
  end
  local env
  local loaded = {}
  local function req(name)
    if name == "component" then return component end
    if name == "computer" then return computer end
    -- The real sandbox's shape (tos/kernel/sandbox.lua): the kernel wrapper
    -- with get() is the `internet` GLOBAL; require("internet") is OpenOS's
    -- library, request/socket/open and no get. This used to hand back the
    -- wrapper here, which is how 1.0.0 shipped calling a nil get.
    if name == "internet" then
      if not internet then error("sandbox: 'compat.internet' needs the internet capability", 2) end
      return { request = function() error("not used") end, socket = function() end, open = function() end }
    end
    if name == "shell.keys" then error("sandbox: module 'shell.keys' is not on the allowed list", 2) end
    if name == "web.render" then
      if not loaded[name] then
        local r = assert(loadfile(ROOT .. "render.lua", "t", env))()
        local render, tight = r.render, opts.tight or 0
        r.render = function(...)                          -- a page this machine has no memory for
          if (...):find("HUGE", 1, true) and tight > 0 then tight = tight - 1; error("not enough memory", 0) end
          return render(...)
        end
        loaded[name] = r
      end
      return loaded[name]
    end
    error("sandbox: module '" .. name .. "' is not on the allowed list", 2)
  end
  env = setmetatable({ require = req, internet = internet }, { __index = _G })
  local main = assert(loadfile(ROOT .. "init.lua", "t", env))()
  fx.ok, fx.err = pcall(main.commands.web, opts.args or {}, function(t) fx.said = (fx.said or "") .. t .. "\n" end)
  function fx.any(pat)
    for _, s in ipairs(fx.screens) do if s:find(pat, 1, true) then return true end end
    return false
  end
  function fx.last() return fx.screens[#fx.screens] end
  return fx
end

print("=== web browser screen Tests ===")
print()

-- ── Help text when no URL is given ──────────────────────────────────
do
  local fx = run({ args = {} })
  test("help text explains usage", fx.said and fx.said:find("web <url>", 1, true) ~= nil)
  test("no screen was ever touched for bare help", #fx.screens == 0)
end

-- ── A page loads and renders ─────────────────────────────────────────
do
  local fx = run({
    pages = { ["http://example.com/"] = "<h1>Hello</h1><p>World.</p>" },
    args = { "http://example.com/" },
    keys = script(F10),
  })
  test("ran without error", fx.ok)
  test("the title bar shows the url", fx.any("example.com"))
  test("the page content reached the screen", fx.any("Hello") and fx.any("World."))
end

-- ── A bare host gets http:// prepended ───────────────────────────────
do
  local fx = run({
    pages = { ["http://example.com/"] = "<p>ok</p>" },
    args = { "example.com/" },
    keys = script(F10),
  })
  test("a scheme-less url still resolves (http:// assumed)", fx.any("ok"))
end

do
  local fx = run({ pages = { ["http://nas:8096/x"] = "<p>ok</p>" }, args = { "nas:8096/x" }, keys = script(F10) })
  test("a name and a port is a host, not a kind of address", fx.any("ok"))
end

-- ── Following a numbered link ────────────────────────────────────────
do
  local fx = run({
    pages = {
      ["http://a.test/"] = '<p>Go to <a href="http://b.test/">page b</a>.</p>',
      ["http://b.test/"] = "<h1>Page B</h1>",
    },
    args = { "http://a.test/" },
    keys = script(typed("1"), ENTER, F10),
  })
  test("following link 1 loads the linked page", fx.any("Page B"))
end

-- ── A link that is not a whole address ───────────────────────────────
-- Every one of these was fetched as "http://" and the text of the link.
do
  local PAGE = '<p><a href="/docs/a.html">docs</a> <a href="two.html#part">next</a> '
    .. '<a href="http://a.test/q?x=1&amp;y=2">query</a> <a href="mailto:rex@a.test">mail</a></p>'
  local pages = {
    ["http://a.test/dir/one.html"] = PAGE,
    ["http://a.test/docs/a.html"] = "<h1>The docs</h1>",
    ["http://a.test/dir/two.html"] = "<h1>Page two</h1>",
    ["http://a.test/q?x=1&y=2"] = "<h1>The answer</h1>",
  }
  local function follow(n)
    return run({ pages = pages, args = { "http://a.test/dir/one.html" }, keys = script(typed(n), ENTER, F10) })
  end
  test("a link from the top of the site opens", follow("1").any("The docs"))
  test("a link to a page beside this one opens", follow("2").any("Page two"))
  test("a link with &amp; in it opens", follow("3").any("The answer"))
  test("a mail link says what it is", follow("4").any("not a web page: mailto:rex@a.test"))
end

-- ── A page that fails leaves you where you were ──────────────────────
do
  local fx = run({
    pages = {
      ["http://a.test/"] = '<h1>First</h1><a href="/b">b</a>',
      ["http://a.test/b"] = '<h1>Second</h1><a href="/gone">gone</a>',
    },
    args = { "http://a.test/" },
    keys = script(typed("1"), ENTER, typed("1"), ENTER, char("b"), F10),
  })
  local failedAt
  for i, s in ipairs(fx.screens) do if s:find("Failed:", 1, true) then failedAt = i end end
  test("the page you were on is still there", failedAt and fx.screens[failedAt]:find("Second", 1, true) ~= nil)
  test("...and back goes to the one before it", fx.last():find("First", 1, true) ~= nil)
end

-- ── A site that answers "it is over there" ───────────────────────────
-- The card follows http to http by itself. From http to https, which is how
-- most sites answer, it hands the answer back, and "web example.com" ended at
-- "Failed: HTTP 301 Moved Permanently".
do
  local function moved(to, code, name)
    return function()
      return nil, "HTTP " .. (code or 301) .. " Moved", { status = code or 301, headers = { [name or "Location"] = to } }
    end
  end
  local pages = {
    ["http://a.test/old/x"] = moved({ "https://www.a.test/new/x" }),       -- as the card hands them out
    ["https://www.a.test/new/x"] = '<h1>It is here</h1><a href="y">more</a>',
    ["https://www.a.test/new/y"] = "<h1>And more</h1>",
    ["http://a.test/short"] = moved("/old/x", 302, "location"),
    ["http://a.test/file"] = moved("ftp://a.test/file"),
    ["http://a.test/none"] = function() return nil, "HTTP 304 Not Modified", { status = 304, headers = {} } end,
    ["http://a.test/gone"] = moved("http://a.test/old/x", 404),
    ["http://a.test/round"] = moved("https://a.test/round"),
    ["https://a.test/round"] = moved("http://a.test/round"),
    ["http://a.test/broken"] = moved("https://a.test/broken"),
    ["https://a.test/broken"] = function() return nil, "request failed: no certificate" end,
  }
  local function open(url, keys) return run({ pages = pages, args = { url }, keys = script(keys or {}, F10) }) end
  local fx = open("http://a.test/old/x", script(typed("1"), ENTER))
  test("the page it moved to opens", fx.any("It is here"))
  test("...under its own address", fx.any("web -- https://www.a.test/new/x"))
  test("...and its links start from there", fx.any("And more"))
  test("a short Location is read against the page", open("http://a.test/short").any("It is here"))
  test("one that is no web page is not fetched", open("http://a.test/file").any("ftp://a.test/file, which is not a web page"))
  test("an answer with no place to go is an error", open("http://a.test/none").any("Failed: HTTP 304"))
  test("a page that is gone is gone, whatever else it says", #open("http://a.test/gone").asked == 1)
  fx = open("http://a.test/round")
  test("two that point at each other come to an end", fx.any("Failed") and #fx.asked < 10)
  test("a failure further on says where", open("http://a.test/broken").any("https://a.test/broken: request failed"))
end

do
  local fx = run({ args = { "http://a.test/" }, pages = { ["http://a.test/"] = function()
    return nil, "timed out after 15s with no data", { bytes = 0 } end }, keys = script(F10) })
  test("a host that does not answer is asked once", #fx.asked == 1 and fx.any("timed out"))
end

-- ── Back returns to the previous page ────────────────────────────────
do
  local fx = run({
    pages = {
      ["http://a.test/"] = '<p>Go to <a href="http://b.test/">page b</a>.</p>',
      ["http://b.test/"] = "<h1>Page B</h1>",
    },
    args = { "http://a.test/" },
    keys = script(typed("1"), ENTER, char("b"), F10),
  })
  test("back returns to the page that had the link", fx.any("Go to"))
end

-- ── Opening a new URL from inside the browser (o) ───────────────────
do
  local fx = run({
    pages = {
      ["http://a.test/"] = "<p>start</p>",
      ["http://c.test/"] = "<h1>Page C</h1>",
    },
    args = { "http://a.test/" },
    keys = script(char("o"), typed("http://c.test/"), ENTER, F10),
  })
  test("opening a new url navigates there", fx.any("Page C"))
end

-- ── Scrolling: a long page's later lines reach the screen ──────────
do
  local lots = {}
  for i = 1, 60 do lots[#lots + 1] = "<p>Line " .. i .. " of the document.</p>" end
  local fx = run({
    pages = { ["http://a.test/"] = table.concat(lots) },
    args = { "http://a.test/" },
    keys = script(DOWN, DOWN, DOWN, DOWN, DOWN, DOWN, DOWN, DOWN, DOWN, DOWN,
      DOWN, DOWN, DOWN, DOWN, DOWN, DOWN, DOWN, DOWN, DOWN, DOWN, F10),
  })
  test("scrolling down reaches lines past the first screenful", fx.any("Line 20"))
end

-- ── Failure semantics (adapted §7 for no-proxy local browsing) ──────
do
  local fx = run({ args = { "http://a.test/" }, noInternet = true, keys = script(F10) })
  test("no capability grant -> a status message, not a crash", fx.ok)
  test("...naming the real cause", fx.any("not granted"))
end
do
  local fx = run({ args = { "http://a.test/" }, noCard = true,
    cardStatus = { present = false, reason = "no internet card installed" },
    keys = script(F10) })
  test("no internet card -> the kernel's own reason surfaces", fx.any("no internet card installed"))
end
do
  local fx = run({ args = { "http://a.test/" }, pages = {}, keys = script(F10) })
  test("a fetch failure (404 here) shows 'Failed:' with the reason, not a blank page",
    fx.any("Failed:") and fx.any("404"))
end

-- ── What a person does in the first ten minutes ──────────────────────
local function last(fx, y) local n = 0; for l in (fx.last() .. "\n"):gmatch("(.-)\n") do n = n + 1; if n == y then return (l:gsub("%s+$", "")) end end end
local function code(c, ch) return { "key_down", "kbd", ch or 0, c } end
local function letters(s) local t = {} for _, c in utf8.codes(s) do t[#t + 1] = code(0, c) end return t end
local function sig(...) return { { ... } } end

do   -- an address
  local long = "http://a.test/a-folder-with-a-name/and-another-one/and-the-page.html"
  local fx = run({ W = 50, H = 16, pages = { [long] = "<p>here</p>" }, args = { "http://a.test/" }, keys = script(char("o"), typed(long), F10) })
  test("an address longer than the screen can be typed", fx.any("and-the-page.html_"))
  fx = run({ W = 50, H = 16, pages = { [long] = "<p>here</p>" }, args = { "http://a.test/" }, keys = script(char("o"), typed(long), ENTER, F10) })
  test("...and it opens", fx.any("here"))
  fx = run({ pages = { [long] = "<p>here</p>" }, args = { "http://a.test/" }, keys = script(char("o"), sig("clipboard", "kbd", long .. "\n", "root"), ENTER, F10) })
  test("an address can be pasted", fx.any("here"))
  fx = run({ pages = { ["http://a.test/%D0%BC%D0%B8%D1%80"] = "<p>here</p>" }, args = { "a.test/" },
    keys = script(char("o"), letters("a.test/мирж"), BKSP, ENTER, F10) })
  test("an address takes any letter, and Backspace takes one away", fx.any("here"), fx.asked[2])
  test("...and shows them", fx.any("Open: a.test/мирж_"))
  test("...and one on the command line goes the same way", run({ pages = { ["http://a.test/%D0%BC%D0%B8%D1%80"] = "<p>here</p>" },
    args = { "a.test/мир" }, keys = script(F10) }).any("here"))
end

do   -- a page
  local lots = {}
  for i = 1, 60 do lots[#lots + 1] = "<p>Line " .. i .. ".</p>" end
  local pages = { ["http://a.test/"] = table.concat(lots) .. '<p>to <a href="/b">b</a></p>', ["http://a.test/b"] = "<p>Second</p>" }
  local fx = run({ pages = pages, args = { "http://a.test/" }, keys = script(code(207), typed("1"), ENTER, char("b"), F10) })
  test("back is to the place on the page, not to its top", fx.any("Second") and fx.last():find("to b [1]", 1, true))
  fx = run({ pages = pages, args = { "http://a.test/" }, keys = script(sig("scroll", "s", 1, 1, -1, "root"), F10) })
  test("the wheel scrolls", not fx.last():find("Line 1.", 1, true) and fx.last():find("Line 4.", 1, true))
  fx = run({ W = 50, H = 16, pages = { ["http://a.test/"] = "<pre>" .. ("0123456789"):rep(7) .. "end</pre>" }, args = { "http://a.test/" },
    keys = script(RIGHT, RIGHT, RIGHT, RIGHT, RIGHT, RIGHT, RIGHT, F10) })
  test("sideways ends where the widest line does", last(fx, 2):find("789end$"), last(fx, 2))
  test("...and one press goes back", run({ W = 50, H = 16, pages = fx.pages, args = { "http://a.test/" },
    keys = script(RIGHT, RIGHT, RIGHT, RIGHT, RIGHT, RIGHT, RIGHT, LEFT, LEFT, LEFT, F10) }).last():find("\n0123456789"))
  fx = run({ pages = { ["http://a.test/"] = "<pre>" .. ("привет "):rep(20) .. "</pre>" }, args = { "http://a.test/" }, keys = script(RIGHT, F10) })
  test("...by whole letters", not fx.any("BYTES") and last(fx, 2):find("^ривет привет"), last(fx, 2))
end

do   -- what is no page
  local function open(body, mime, extra)
    local o = { W = 50, H = 16, mime = mime, pages = { ["http://a.test/x"] = body }, args = { "http://a.test/x" }, keys = script(F10) }
    for k, v in pairs(extra or {}) do o[k] = v end
    return run(o)
  end
  local fx = open("first\n  second <b>\nthird", "text/plain; charset=utf-8")
  test("a text file has its lines", last(fx, 2) == "first" and last(fx, 3) == "  second <b>" and last(fx, 4) == "third")
  test("...when nobody says it is one", last(open("first\nsecond"), 3) == "second")
  test("a page nobody says is one is a page", last(open("<!DOCTYPE html>\n<p>one</p>"), 2) == "one")
  test("a picture is not shown as text", open("\137PNG\0\1\2", "image/png").any("Failed: it is no text but image/png"))
  test("a page of tables says that there is nothing to show", open("<table><tr><td>all</td></tr></table>").any("nothing on this page that can be shown"))
  fx = run({ W = 50, H = 16, args = { "http://a.test/" }, noCard = true, keys = script(F10),
    cardStatus = { present = false, reason = "no internet card installed" } })
  test("a reason is read to its end on a small screen", fx.any("web proxy set)"), fx.last())
end

do   -- memory
  local pages = { ["http://a.test/"] = '<p>Small</p><a href="/huge">huge</a>', ["http://a.test/huge"] = "<p>HUGE page</p>" }
  local fx = run({ pages = pages, tight = 1, args = { "http://a.test/" }, keys = script(typed("1"), ENTER, F10) })
  test("a big page opens once the old one is out of the way", fx.ok and fx.any("HUGE page"), fx.err)
  fx = run({ pages = pages, tight = 9, args = { "http://a.test/" }, keys = script(typed("1"), ENTER, F10) })
  test("one that is too big does not end the browser", fx.ok and fx.any("not enough memory for that page"), fx.err)
end

do   -- another program had the screen
  local fx = run({ pages = { ["http://a.test/"] = "<p>The page</p>" }, args = { "http://a.test/" },
    keys = script(sig("WIPE"), sig("tos_focus"), F10) })
  test("the page is drawn again when the screen is ours again", fx.last():find("The page", 1, true))
end

print()
print(string.format("Results: %d passed, %d failed", passed, failed))
if failed > 0 then print("*** TESTS FAILED ***"); os.exit(1)
else print("All tests passed.") end
return true
