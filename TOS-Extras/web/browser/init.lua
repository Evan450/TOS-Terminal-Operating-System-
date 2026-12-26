-- SPDX-License-Identifier: GPL-3.0-or-later
-- Copyright (C) 2026 Discover! Interactive
-- ╔══════════════════════════════════════════════════════════════╗
-- ║  TOS Module: web — a text-mode browser                        ║
-- ║                                                              ║
-- ║  browser-spec-draft.md: the renderer is web.render, pure; the  ║
-- ║  proxy and its cache are the `webproxy` package, and the       ║
-- ║  exchange with one is in kernel.internet, not here.            ║
-- ║                                                              ║
-- ║  web.render is pure and unit-tested off-box (test_web.lua, §6.3).  ║
-- ║  This file is fetching, drawing and keys.                           ║
-- ╚══════════════════════════════════════════════════════════════╝

local component = require("component")
local computer  = require("computer")
local render    = require("web.render")

-- The kernel's bounded HTTP wrapper (get, download; http/https only) is
-- the `internet` GLOBAL the sandbox gives a package holding the internet
-- capability (tos/kernel/sandbox.lua). require("internet") is a different
-- thing: OpenOS's library (request/socket/open), which has no get. This
-- took the require, so 1.0.0's first fetch died with "attempt to call a
-- nil value (field 'get')" -- seen on the headless runner 2026-10-26;
-- the tests stubbed require("internet") with a get and could not see it.
-- Absent stays not-an-error: no grant reads as "no internet".
local internet = internet
if type(internet) ~= "table" or type(internet.get) ~= "function" then
  local okI, mod = pcall(require, "internet")
  internet = (okI and type(mod) == "table" and type(mod.get) == "function") and mod or nil
end

-- Per-call cap (never global -- kernel.internet's own convention, and
-- settled rather than re-argued per the spec's "Starting point" note):
-- a page is routinely bigger than kernel.internet's 64 KB default, and
-- 256 KB matches the ceiling the (not-yet-built) fetch proxy's own
-- config in §3.1 uses, so a page that fits through a future proxy also
-- fits here.
local MAX_PAGE = 256 * 1024

-- ── Screen ────────────────────────────────────────────────────────────
-- Same kit stock/calc/write use, duplicated rather than shared so
-- installing `web` pulls in nothing but this package.
local function screen(o, minW, minH)
  local gpuAddr = component.list and component.list("gpu")()
  if not gpuAddr then o("No GPU found.", 0xFF0000); return nil end
  local okG, gpu = pcall(component.proxy, gpuAddr)
  if not okG or not gpu then o("Cannot open the GPU.", 0xFF0000); return nil end
  local W, H = gpu.getResolution()
  if not W or not H then o("Cannot detect screen size.", 0xFF0000); return nil end
  if W < minW or H < minH then
    o(string.format("Screen too small: need %dx%d, have %dx%d.", minW, minH, W, H), 0xFF6600)
    return nil
  end
  local okD, depth = pcall(gpu.getDepth)
  local tier = (okD and type(depth) == "number")
    and (depth <= 1 and 1 or (depth <= 4 and 2 or 3)) or 1
  local T = (tier == 1) and {
    fg = 0xFFFFFF, dim = 0xFFFFFF, border = 0xFFFFFF, title = 0xFFFFFF,
    hi = 0xFFFFFF, warn = 0xFFFFFF, bg = 0x000000,
  } or {
    fg = 0xFFFFFF, dim = 0xAAAAAA, bg = 0x000000,
    border = tier == 2 and 0x55FFFF or 0x00FFFF,
    title  = tier == 2 and 0xFFFF55 or 0xFFFF00,
    hi     = tier == 2 and 0x55FF55 or 0x00FF00,
    warn   = tier == 2 and 0xFF5555 or 0xFF4040,
  }
  local Dv = { W = W, H = H, tier = tier, T = T, gpu = gpu }
  --! The whole screen was drawn at every key, and a card answers only so many
  --! calls in a tick: the text went away and came back under the typing. So what
  --! Dv.show draws goes into `frame` first, a list for each row, and a row that is
  --! as it `was` is left alone. Drawing past it makes its rows unknown.
  local frame, was, lastFg, lastBg = nil, {}, 0xFFFFFF, 0x000000
  function Dv.set(x, y, s, fg, bg)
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
  function Dv.fill(x, y, w, h, ch, fg, bg)
    if frame then
      local s = (ch or " "):rep(w)
      for i = y, y + h - 1 do Dv.set(x, i, s, fg, bg) end
      return
    end
    lastFg, lastBg = fg or lastFg, bg or lastBg
    for i = y, y + h - 1 do was[i] = nil end
    pcall(gpu.setForeground, lastFg)
    pcall(gpu.setBackground, lastBg)
    pcall(gpu.fill, x, y, w, h, ch or " ")
  end
  --- Have `draw` draw, and put on the screen what is not there yet.
  function Dv.show(draw)
    frame = {}
    local ok, why = pcall(draw)
    local rows, fgNow, bgNow = frame, nil, nil
    frame = nil
    if not ok then error(why, 0) end
    for y = 1, H do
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
  function Dv.forget() was = {} end
  function Dv.clear() Dv.fill(1, 1, W, H, " ", T.fg, T.bg) end
  return Dv
end

local function pad(s, w)
  s = tostring(s or "")
  local n = render.cols(s)
  if n > w then return render.cut(s, 1, math.max(1, w - 1)) .. "~" end
  return s .. string.rep(" ", math.max(0, w - n))
end

-- ── Keys ──────────────────────────────────────────────────────────────
local K = {
  ESC = 1, ENTER = 28, BACK = 14,
  UP = 200, DOWN = 208, LEFT = 203, RIGHT = 205,
  PGUP = 201, PGDN = 209, HOME = 199, END = 207, F10 = 68,
}
local CTRL_Q = 17

local KEYS do local okK, m = pcall(require, "shell.keys"); KEYS = okK and m or nil end
local function isQuit(ch, code)
  if KEYS and KEYS.is then return KEYS.is("quit", ch, code) end
  return code == K.F10 or ch == CTRL_Q or code == K.ESC
end

-- A key's character and code; or nil, nil and "focus" when the screen is ours
-- again, "paste" and the text, or "scroll" and which way.
local function pullKey(timeout)
  local e = { computer.pullSignal(timeout) }
  if e[1] == "key_down" then return e[3], e[4] end
  if e[1] == "interrupted" then return CTRL_Q, nil end
  if e[1] == "tos_focus" then return nil, nil, "focus" end
  if e[1] == "clipboard" and type(e[3]) == "string" then return nil, nil, "paste", e[3] end
  if e[1] == "scroll" then return nil, nil, "scroll", tonumber(e[5]) or 0 end
  return nil, nil
end

--- What a key types, or nil. `ch` is the number of a character in Unicode;
--- halves of a pair, and where some systems number their arrow keys, are none.
local function typed(ch)
  if type(ch) ~= "number" or ch < 32 or ch >= 127 and ch < 160 or ch >= 0xD800 and ch < 0xF900 then return nil end
  return utf8.char(ch)
end

-- ── Fetching ──────────────────────────────────────────────────────────

-- ── The proxy (web 1.1.0; browser-spec §10 answer 1) ────────────────
-- A machine with no card can borrow a TRUSTED peer's through webproxyd, or
-- read the pages a KNOWN peer already keeps (1.2.0; it is never asked to
-- fetch, and its pages cross the air unsealed). The operator NAMES it (`web proxy set`): nothing here takes whichever
-- peer answers first, because whoever answers first must never become
-- the gateway. /etc/web.cfg holds the choice for the machine.
local WEB_CFG = "/etc/web.cfg"

local function proxyConfigured()
  if not (fs and fs.exists and fs.readFile) or not fs.exists(WEB_CFG) then return nil end
  local raw = fs.readFile(WEB_CFG) or ""
  local addr = raw:match('proxy%s*=%s*"([%w%-]+)"')
  return addr
end

local function ago(sec)
  sec = tonumber(sec) or 0
  if sec < 90 then return "just now" end
  if sec < 5400 then return math.floor(sec / 60 + 0.5) .. "m ago" end
  if sec < 129600 then return math.floor(sec / 3600 + 0.5) .. "h ago" end
  return math.floor(sec / 86400 + 0.5) .. "d ago"
end

-- A header of the reply by its name in small letters, or nil.
local function header(meta, name)
  for k, v in pairs(type(meta) == "table" and type(meta.headers) == "table" and meta.headers or {}) do
    if tostring(k):lower() == name then
      if type(v) == "table" then v = v[1] end           -- the card gives each header as a list
      return type(v) == "string" and v ~= "" and v or nil
    end
  end
end

--! The card follows a redirect by itself, and says nothing, while http stays
--! http. From http to https it hands the answer back, and that is how most
--! sites answer: `web example.com` ended at "HTTP 301 Moved Permanently".
-- Where such an answer says the page is, or nil.
local MOVED = { [301] = true, [302] = true, [303] = true, [307] = true, [308] = true }
local MAX_MOVES = 5
local function movedTo(meta)
  if type(meta) ~= "table" or not MOVED[tonumber(meta.status)] then return nil end
  return header(meta, "location")
end

--- Fetch `url` and return (body, note, its type) or (nil, message, where it
-- moved to, when that is the reason). The message is
-- written to read well on the status line, not as a bare error code --
-- §7's table is the model. `note` says where the page came from when it
-- was not this machine's own card: "via 1a2b3c4d, cached 3d ago (stale)".
-- Staleness is shown, never hidden (§4.4).
local function fetchPage(url)
  if not internet then
    return nil, "this package was not granted the internet capability"
  end
  local okS, st = pcall(internet.status)
  local haveCard = okS and st and st.present and st.http and st.enabled
  if haveCard then
    local body, err, meta = internet.get(url, { maxBytes = MAX_PAGE })
    if not body then return nil, tostring(err or "fetch failed"), movedTo(meta) end
    return body, nil, header(meta, "content-type")
  end
  local proxy = proxyConfigured()
  if not proxy or not internet.viaProxy then
    -- §7: say both, since the fix differs, and keep the kernel's own
    -- reason for the card (missing, or switched off in the config).
    local why = okS and st and st.reason or "unavailable"
    return nil, "no internet card: " .. tostring(why)
      .. "; and no proxy set (web proxy list, then web proxy set)"
  end
  local body, err, meta = internet.viaProxy(proxy, url, { maxBytes = MAX_PAGE })
  if not body then return nil, tostring(err or "fetch failed"), movedTo(meta) end
  local note = "via " .. proxy:sub(1, 8)
  if meta and meta.cached then
    note = note .. ", cached " .. ago(meta.age) .. (meta.stale and " (stale)" or "")
    if meta.cache_only then note = note .. ", not sealed" end
  end
  return body, note, meta and meta.mime
end

--- How to read what came: "html", "plain", or nil for what is no text at all.
--! Everything was read as HTML: a text file came out as one paragraph, and a
--! picture as a screenful of its bytes.
local function kindOf(mime, body)
  mime = tostring(mime or ""):lower():match("^%s*([%w.+/-]+)") or ""
  if mime:find("html", 1, true) then return "html" end
  if mime:find("^text/") or mime:find("json$") or mime:find("xml$") then
    return "plain"
  end
  if mime == "" or mime == "application/octet-stream" then       -- it does not say
    if body:find("\0", 1, true) then return nil end
    return body:sub(1, 400):find("<[%a!]") and "html" or "plain"
  end
  return nil
end

--- fn(...), or nil and why when this machine has not the memory for it.
--! A page of 256 KB is more than a machine of 1 MB can take apart, and that
--! ended the browser, with the way back to every page before it.
local function inMemory(fn, ...)
  local r = table.pack(pcall(fn, ...))
  if r[1] then return table.unpack(r, 2, r.n) end
  if tostring(r[2]):find("not enough memory", 1, true) then
    return nil, "this machine has not enough memory for that page"
  end
  error(r[2], 0)
end

-- ── Normalizing what the operator typed ─────────────────────────────
-- A bare "example.com" is overwhelmingly what someone means; kernel.
-- internet only speaks http/https (parseUrl refuses anything else), so
-- default the scheme rather than bounce back a parse error for the
-- common case.
local function normalizeUrl(u)
  u = tostring(u or ""):gsub("^%s+", ""):gsub("%s+$", "")
  if u == "" then return u end
  u = render.address(u)
  if u:match("^%a+://") then return u end
  -- "nas:8096/x" is a host and its port; "mailto:rex@a.test" is not a host.
  if u:match("^[%w.-]+:%d+$") or u:match("^[%w.-]+:%d+/") or not render.notWeb(u) then u = "http://" .. u end
  return u
end

-- ── The program ───────────────────────────────────────────────────────

local function run(initialUrl, o)
  local D = screen(o, 40, 10)
  if not D then return end
  local T = D.T

  local state = {
    url = nil, lines = {}, links = {}, status = nil, statusColor = T.fg,
    scroll = 0, hscroll = 0, wide = 0, history = {},             -- history: { url, at }
  }

  local contentTop, contentBot = 2, D.H - 1

  -- What went wrong can take more than a line; it is under the page then.
  --! On a screen of 50 columns the reason stopped before what to do about it.
  local function drawStatus()
    local says = state.statusColor == T.warn and render.wrapText(state.status, D.W - 2)
      or { pad(state.status or "", D.W - 2) }
    local n, old = math.min(#says, math.max(1, math.floor(D.H / 3))), contentBot
    contentBot = D.H - n
    old = math.min(old, contentBot)
    D.fill(1, old + 1, D.W, D.H - old, " ", T.fg, T.bg)
    for i = 1, n do D.set(2, contentBot + i, says[i], state.statusColor, T.bg) end
  end

  --- True once `url` is on the screen, from line `at` on. When it cannot be
  --- read the page that was there stays, under the reason.
  local function load(url, pushHistory, at)
    url = normalizeUrl(url)
    if url == "" then return end
    if render.notWeb(url) then
      state.status, state.statusColor = "That is not a web page: " .. url, T.warn
      return
    end
    local asked, moves, body, err, to = url, 0, nil, nil, nil     -- to: with a body, its type
    repeat
      state.status = "Loading " .. url .. " ..."
      state.statusColor = T.dim
      -- Paint the status line immediately -- a fetch can take real
      -- seconds (kernel.internet's own timeout is 15s), and a program
      -- that looks frozen is worse than one that is merely slow.
      drawStatus()
      body, err, to = inMemory(fetchPage, (url:gsub("#.*$", "")))   -- "#part" is never sent
      if not body and to then
        to = render.resolve(url, to)
        moves = moves + 1
        if render.notWeb(to) then to, err = nil, "it moved to " .. to .. ", which is not a web page"
        elseif moves > MAX_MOVES then to, err = nil, "it keeps sending us on, last to " .. to
        else url = to end
      end
    until body or not to
    local note, mime = body and err or nil, body and to
    local kind = body and kindOf(mime, body)
    if body and not kind then
      body, err = nil, "it is no text but " .. (mime or "something else")
    end
    local out, short
    if body then
      local show = kind == "html" and render.render or render.plain
      out, short = inMemory(show, body, D.W, url)
      if not out then                                 -- with the old page out of the way
        state.lines, state.links = {}, {}
        out, short = inMemory(show, body, D.W, url)
      end
      if not out then body, err = nil, short end
    end
    if not body then
      state.status = "Failed: " .. (url ~= asked and url .. ": " or "") .. tostring(err)
      state.statusColor = T.warn
      return
    end
    if pushHistory and state.url then
      state.history[#state.history + 1] = { url = state.url, at = state.scroll }
    end
    state.url = url
    state.lines, state.links = out.lines, out.links
    if #out.lines == 0 then
      state.lines = render.wrapText("There is nothing on this page that can be shown here. "
        .. "Tables, forms, pictures and what scripts would add are left out.", D.W - 1)
    end
    state.wide = 0
    for _, l in ipairs(state.lines) do state.wide = math.max(state.wide, render.cols(l)) end
    state.scroll, state.hscroll = at or 0, 0
    state.status = note and (url .. "  [" .. note .. "]") or url
    state.statusColor = (note and note:find("stale", 1, true)) and T.warn or T.dim
    return true
  end

  local function draw()
    D.show(function()
      D.fill(1, 1, D.W, 1, " ", T.menubar_fg or T.bg, T.title)
      D.set(2, 1, pad("web -- " .. (state.url or "(no page loaded)"), D.W - 2),
        T.menubar_fg or T.bg, T.title)

      drawStatus()
      D.fill(1, contentTop, D.W, contentBot - contentTop + 1, " ", T.fg, T.bg)
      local rows = contentBot - contentTop + 1
      local maxScroll = math.max(0, #state.lines - rows)
      if state.scroll > maxScroll then state.scroll = maxScroll end
      if state.scroll < 0 then state.scroll = 0 end
      for i = 0, rows - 1 do
        local l = state.lines[state.scroll + i + 1]
        if l then
          D.set(1, contentTop + i, render.cut(l, state.hscroll + 1, state.hscroll + D.W), T.fg, T.bg)
        end
      end
    end)
  end

  local function promptLine(label)
    local buf = ""
    local startX = 2 + #label
    local room = D.W - startX - 1                      -- and the "_" after it
    while true do
      --! The end of what is typed, however long it is: it took no more letters
      --! at the edge of the screen, and most addresses are longer than that.
      local n = render.cols(buf)
      D.fill(1, D.H, D.W, 1, " ", T.fg, T.bg)
      D.set(2, D.H, label, T.hi, T.bg)
      D.set(startX, D.H, render.cut(buf, math.max(1, n - room + 1), math.max(1, n)) .. "_", T.fg, T.bg)
      local ch, code, what, text = pullKey(nil)
      if code == K.ENTER then return buf
      elseif code ~= K.BACK and typed(ch) then buf = buf .. typed(ch)
      elseif isQuit(ch, code) then return nil
      elseif code == K.BACK then buf = render.cut(buf, 1, n - 1)
      elseif what == "paste" then
        text = text:gsub("[%c\127]", "")
        if utf8.len(text) then buf = buf .. text end
      elseif what == "focus" then D.forget(); draw() end
    end
  end

  if initialUrl and initialUrl ~= "" then
    load(initialUrl, false)
  else
    state.status = "o = open a URL   |   F10/^Q = quit"
  end

  D.clear()
  draw()
  local running = true
  while running do
    local ch, code, what, way = pullKey(nil)
    if what == "focus" then
      D.clear(); draw()
    elseif what == "scroll" then
      state.scroll = math.max(0, state.scroll + (way > 0 and -3 or 3)); draw()
    elseif isQuit(ch, code) then
      running = false
    elseif code == K.UP then
      state.scroll = math.max(0, state.scroll - 1); draw()
    elseif code == K.DOWN then
      state.scroll = state.scroll + 1; draw()
    elseif code == K.PGUP then
      state.scroll = math.max(0, state.scroll - (contentBot - contentTop)); draw()
    elseif code == K.PGDN then
      state.scroll = state.scroll + (contentBot - contentTop); draw()
    elseif code == K.HOME then
      state.scroll = 0; draw()
    elseif code == K["END"] then
      state.scroll = math.max(0, #state.lines - (contentBot - contentTop + 1)); draw()
    elseif code == K.LEFT then
      state.hscroll = math.max(0, state.hscroll - 8); draw()
    elseif code == K.RIGHT then
      -- As far as the widest line goes: past it the page looked empty.
      state.hscroll = math.min(state.hscroll + 8, math.max(0, state.wide - D.W + 1)); draw()
    elseif ch == 111 or ch == 79 then                       -- o / O: open URL
      local u = promptLine("Open: ")
      if u and u ~= "" then load(u, true) end
      D.clear(); draw()
    elseif ch == 98 or ch == 66 then                        -- b / B: back
      local prev = state.history[#state.history]
      if prev and load(prev.url, false, prev.at) then state.history[#state.history] = nil end
      D.clear(); draw()
    elseif ch and ch >= 48 and ch <= 57 then                -- 0-9: follow link N
      local digits = string.char(ch)
      while true do
        D.fill(1, D.H, D.W, 1, " ", T.fg, T.bg)
        D.set(2, D.H, "Go to link: " .. digits, T.hi, T.bg)
        local ch2, code2, what2 = pullKey(nil)
        if what2 == "focus" then D.forget(); draw()
        elseif code2 == K.ENTER then break
        elseif isQuit(ch2, code2) then digits = nil; break
        elseif ch2 and ch2 >= 48 and ch2 <= 57 then digits = digits .. string.char(ch2)
        elseif code2 == K.BACK then
          digits = digits:sub(1, -2)
          if digits == "" then break end
        end
      end
      local n = digits and tonumber(digits)
      local target = n and state.links[n]
      if target then
        load(target.url, true)
      elseif n then
        state.status = "No such link: [" .. n .. "]"
        state.statusColor = T.warn
      end
      D.clear(); draw()
    end
  end

  D.clear()
end

-- ══════════════════════════════════════════════════════════════════════
-- Command entry
-- ══════════════════════════════════════════════════════════════════════
-- `web proxy ...`: choose the peer whose card this machine borrows.
local function proxyCmd(args, o)
  local sub = args[2] and tostring(args[2]):lower() or "show"
  if not (internet and internet.proxies) then
    o("This TOS has no proxy support in kernel.internet; update TOS.", 0xFF5555); return
  end
  if sub == "list" then
    o("Asking every TRUSTED and KNOWN peer whether it runs webproxyd ...", 0xAAAAAA)
    local list, err = internet.proxies()
    if not list then o("Cannot list: " .. tostring(err), 0xFF5555); return end
    if #list == 0 then
      o("No peer answered as a proxy.", 0xAAAAAA); return
    end
    for _, p in ipairs(list) do
      o(string.format("  %s  %-12s %s, %d host(s), %d cached%s", p.address:sub(1, 8),
        tostring(p.hostname or "?"), p.has_card and "card" or "NO CARD",
        p.allow_count or 0, p.cache_entries or 0, (p.public and ", PUBLIC CACHE" or "")
          .. (p.cache_only and "  (KNOWN: its cache only)" or "")), 0xFFFFFF)
    end
    o("Choose one with: web proxy set <address or name>", 0xAAAAAA)
  elseif sub == "set" then
    local want = args[3] and tostring(args[3]) or ""
    if #want < 3 then o("Usage: web proxy set <address (or its first characters) or name>", 0xFF6600); return end
    local list = internet.proxies() or {}
    local pick
    for _, p in ipairs(list) do
      if p.address:sub(1, #want) == want or p.hostname == want then
        if pick then o("'" .. want .. "' matches more than one proxy; give more of the address.", 0xFF6600); return end
        pick = p
      end
    end
    if not pick then
      o("No peer answering as a proxy matches '" .. want .. "' (web proxy list).", 0xFF5555)
      return
    end
    local okW, why = fs.writeFile(WEB_CFG, "-- web: the proxy this machine borrows a card from\n"
      .. '{ proxy = "' .. pick.address .. '" }\n')
    if not okW then o("Cannot write " .. WEB_CFG .. ": " .. tostring(why) .. " (admin only).", 0xFF5555); return end
    if pick.cache_only then
      o("With no card here, this machine now reads the pages " .. pick.address:sub(1, 8)
        .. " already keeps.", 0x55FF55)
      o("It is KNOWN, not TRUSTED: it is not asked to fetch, and its pages cross the air unsealed.",
        0xAAAAAA)
    else
      o("Pages now come through " .. pick.address:sub(1, 8) .. " when this machine has no card.", 0x55FF55)
    end
  elseif sub == "clear" then
    if fs.exists(WEB_CFG) then
      local okR, why = fs.remove(WEB_CFG)
      if not okR then o("Cannot remove " .. WEB_CFG .. ": " .. tostring(why) .. " (admin only).", 0xFF5555); return end
    end
    o("No proxy set.", 0x55FF55)
  else
    local p = proxyConfigured()
    o(p and ("Proxy: " .. p) or "No proxy set (web proxy list, then web proxy set).", 0xFFFFFF)
  end
end

local function webCmd(args, o)
  args = args or {}
  local url = args[1]
  if url == "proxy" then return proxyCmd(args, o) end
  if not url or url == "help" then
    o("web -- a text-mode browser", 0xFFFF55)
    o("  web <url>        Fetch and read a page", 0xFFFFFF)
    o("  web proxy list   Peers that run a proxy: TRUSTED ones fetch, KNOWN ones share a cache", 0xFFFFFF)
    o("  web proxy set <peer> | clear   Use one when there is no card here", 0xFFFFFF)
    o("", 0xFFFFFF)
    o("Uses this machine's internet card, or the proxy you set.", 0xAAAAAA)
    o("Inside: o open a url, digits+Enter follow a numbered link,", 0xAAAAAA)
    o("b back, arrows scroll (left/right for a wide <pre> block),", 0xAAAAAA)
    o("F10/^Q quit.", 0xAAAAAA)
    return
  end
  run(url, o)
end

return { commands = { web = webCmd } }
