-- ╔══════════════════════════════════════════════════════════════╗
-- ║  Test: webproxy -- the URL key, the allowlist, the cache, and  ║
-- ║  the daemon's one gate (web/browser-spec-draft.md §3-§5, §10)  ║
-- ╚══════════════════════════════════════════════════════════════╝
-- Run: lua web/proxy/test_webproxy.lua   (from the TOS-Extras root)

local passed, failed = 0, 0
local function test(name, cond, detail)
  if cond then passed = passed + 1; print("  PASS: " .. name)
  else
    failed = failed + 1
    print("  FAIL: " .. name .. (detail ~= nil and ("  (" .. tostring(detail) .. ")") or ""))
  end
end
local function eq(name, want, got) test(name, want == got, "got " .. tostring(got) .. ", want " .. tostring(want)) end
local function has(s, sub) return type(s) == "string" and s:find(sub, 1, true) ~= nil end

local ROOT = "web/proxy/"
local DEV = "../TOS-Dev/"
do local f = io.open(DEV .. "tos/kernel/serialize.lua", "rb"); if f then f:close() else DEV = "../" end end
local serialize = assert(loadfile(DEV .. "tos/kernel/serialize.lua"))()
local url = assert(loadfile(ROOT .. "usr/lib/webproxy/url.lua"))()

print("=== the canonical URL (answer 4) ===")
do
  local function key(u) local c, e = url.canonical(u); return c and c.key or e end
  eq("scheme and host are lower-cased", "http://example.com/A", key("HTTP://Example.COM/A"))
  eq("the default port goes", "http://example.com/", key("http://example.com:80/"))
  eq("...https's too", "https://example.com/", key("https://example.com:443/"))
  eq("any other port stays", "http://example.com:8080/", key("http://example.com:8080/"))
  eq("the fragment goes", "http://example.com/a", key("http://example.com/a#section"))
  eq("an empty path is /", "http://example.com/", key("http://example.com"))
  eq("a trailing slash is kept: /a and /a/ can differ", "http://example.com/a/", key("http://example.com/a/"))
  eq("the query is kept in order", "http://example.com/s?b=2&a=1", key("http://example.com/s?b=2&a=1"))
  eq("escapes get upper-case hex", "http://example.com/a%2Fb?q=%C3%A9", key("http://example.com/a%2fb?q=%c3%a9"))
  test("...and are never decoded (%2F is not a separator)", not has(key("http://example.com/a%2fb"), "a/b"))
  eq("an empty query is kept as written", "http://example.com/?", key("http://example.com/?"))
  test("userinfo is refused, not matched harder",
    has(key("http://allowed.com@evil.com/"), "credentials"))
  test("a scheme outside the set is refused", has(key("ftp://example.com/"), "scheme_not_allowed"))
  test("spaces are refused", has(key("http://exa mple.com/"), "bad_url"))
  test("a bracketed host is refused", has(key("http://[::1]/"), "bad_host") or has(key("http://[::1]/"), "bad"))
  test("a percent-escaped host is refused", has(key("http://exa%6Dple.com/"), "bad"))
  test("a port out of range is refused", has(key("http://example.com:70000/"), "bad port"))
  eq("a trailing dot on the host is the same host", "http://example.com/", key("http://example.com./"))
end

print()
print("=== the allowlist (§3.1 rules 1-2) ===")
do
  local L = { "openprograms.github.io", "*.wikipedia.org" }
  test("an exact host matches", url.allowed("openprograms.github.io", L))
  test("a host under a *. suffix matches", url.allowed("en.wikipedia.org", L))
  test("...and deeper", url.allowed("a.b.wikipedia.org", L))
  test("the bare suffix does not", not url.allowed("wikipedia.org", L))
  test("evil-wikipedia.org does not", not url.allowed("evil-wikipedia.org", L))
  test("wikipedia.org.evil.com does not", not url.allowed("wikipedia.org.evil.com", L))
  test("a substring of an exact entry does not", not url.allowed("github.io", L))
  test("an empty list allows nothing", not url.allowed("example.com", {}))
  test("case does not matter", url.allowed("EN.Wikipedia.ORG", L))
end

-- ══════════════════════════════════════════════════════════════════
-- An in-memory disk, and a clock
-- ══════════════════════════════════════════════════════════════════
local function memfs()
  local files, dirs = {}, {}
  local fs = { files = files }
  function fs.makeDirectory(p) dirs[p] = true; return true end
  function fs.exists(p) return files[p] ~= nil or dirs[p] == true end
  function fs.readFile(p) return files[p] end
  function fs.writeFile(p, d) files[p] = d; return true end
  function fs.remove(p) files[p] = nil; return true end
  function fs.rename(a, b) if files[a] == nil then return false end files[b] = files[a]; files[a] = nil; return true end
  function fs.size(p) return files[p] and #files[p] or 0 end
  function fs.list(p)
    local out = {}
    for f in pairs(files) do
      local dir, name = f:match("^(.*)/([^/]+)$")
      if dir == p then out[#out + 1] = name end
    end
    return out
  end
  --! One read returns at most 2048 bytes, whatever was asked for, as a real
  --! disk does. This returned all of it, which is why every page a proxy
  --! served had holes in it and this file said it was fine.
  function fs.open(p, mode)
    if files[p] == nil then return nil end
    local pos = 0
    return {
      read = function(self, n) if fs.unreadable then return nil, "device error" end
        if pos >= #files[p] then return nil end
        local s = files[p]:sub(pos + 1, pos + math.min(n, 2048)); pos = pos + #s; return s end,
      seek = function(self, whence, off) pos = off; return pos end,
      close = function() end,
    }
  end
  return fs
end

local UP, WORLD, BOOT = 100, 5000, 1
local clock = { uptime = function() return UP end }
os.time = function() return WORLD end

local function freshCache()
  return assert(loadfile(ROOT .. "usr/lib/webproxy/cache.lua"))()
end

print()
print("=== the cache (§4) ===")
do
  local fs = memfs()
  local cache = freshCache()
  cache.init({ fs = fs, serialize = serialize, computer = clock, root = "/c", max_bytes = 100,
               bootNumber = function() return BOOT end })
  fs.writeFile("/tmp1", string.rep("a", 40))
  local rec = cache.adopt("http://a/", "/tmp1", { host = "a" })
  test("a downloaded file is adopted", rec ~= nil and rec.size == 40)
  test("...moved, not copied", fs.files["/tmp1"] == nil)
  eq("its bytes read back by offset", "aaaa", cache.read("http://a/", 10, 4))
  fs.writeFile("/tmp2", string.rep("b", 40)); cache.adopt("http://b/", "/tmp2", {})
  UP = UP + 10
  fs.writeFile("/tmp3", string.rep("c", 40)); cache.adopt("http://c/", "/tmp3", {})
  test("over its size the oldest page goes", cache.lookup("http://a/") == nil
    and cache.lookup("http://c/") ~= nil)
  fs.writeFile("/tmp4", string.rep("d", 500))
  local big, berr = cache.adopt("http://d/", "/tmp4", {})
  test("a page bigger than the whole cache is refused", big == nil and has(berr, "too_big_for_cache"))
  test("...and its download removed", fs.files["/tmp4"] == nil)

  local _, age = cache.lookup("http://c/")
  eq("age within a boot is real seconds", 0, age)
  UP = UP + 30
  _, age = cache.lookup("http://c/")
  eq("...30 s later", 30, age)
  BOOT, UP, WORLD = 2, 5, WORLD + 72 * 600
  _, age = cache.lookup("http://c/")
  eq("across a reboot it is the world clock over 72", 600, age)

  local reloaded = freshCache()
  reloaded.init({ fs = fs, serialize = serialize, computer = clock, root = "/c", max_bytes = 100,
                  bootNumber = function() return BOOT end })
  test("the index survives a restart", reloaded.lookup("http://c/") ~= nil)
  test("there is no call that stores bytes a caller hands in (only adopt)",
    reloaded.put == nil and reloaded.store == nil and reloaded.write == nil)
end

print()
print("=== a big page in a full cache ===")
do
  local fs, indexes = memfs(), 0
  local write = fs.writeFile
  fs.writeFile = function(p, d)
    if p:find("%.index") then indexes = indexes + 1 end
    return write(p, d)
  end
  local opts = { fs = fs, serialize = serialize, computer = clock, root = "/c",
                 max_bytes = 100000, bootNumber = function() return 1 end }
  local cache = freshCache()
  cache.init(opts)
  for i = 1, 50 do
    fs.writeFile("/tmp", string.rep("s", 2000)); cache.adopt("http://a/" .. i, "/tmp", {})
  end
  indexes = 0
  fs.writeFile("/tmp", string.rep("b", 60000))
  --! The whole index was written again for every page that made room, which in
  --! a cache of 262 small ones came to 6 MB for one page of 200 KB.
  test("a page that takes the place of thirty is kept", cache.adopt("http://a/big", "/tmp", {}) ~= nil)
  eq("...with the index written once", 1, indexes)
  local again = freshCache()
  again.init(opts)
  eq("...and right after a restart", 21, again.stats().entries)
  eq("...with what it uses", 100000, again.stats().used)

  -- A page there already, whose new copy is too big for the cache: both go.
  fs.writeFile("/tmp", string.rep("b", 200000))
  test("a page grown too big is refused", cache.adopt("http://a/big", "/tmp", {}) == nil)
  again = freshCache()
  again.init(opts)
  test("...and its old copy is not there after a restart either", again.lookup("http://a/big") == nil)
  test("...nor in the index on the disk", not fs.files["/c/.index"]:find("a/big", 1, true))
end

print()
print("=== a cache of many small pages ===")
do
  local fs = memfs()
  local cache = freshCache()
  local opts = { fs = fs, serialize = serialize, computer = clock, root = "/c",
                 max_bytes = 524288, bootNumber = function() return 1 end }
  cache.init(opts)
  for i = 1, 600 do
    fs.writeFile("/tmp", "page " .. i)
    cache.adopt("http://example.com/some/longish/path/page-" .. i, "/tmp",
      { host = "example.com", mime = "text/html; charset=utf-8" })
  end
  test("(its index is over 64 KB)", #fs.files["/c/.index"] > 65536, #fs.files["/c/.index"])
  local again = freshCache()
  again.init(opts)
  eq("every page is still there after a restart", 600, again.stats().entries)
  eq("...and reads back", "page 7", again.read("http://example.com/some/longish/path/page-7", 0, 3072))

  -- Cut between the two halves of swapping the index in.
  fs.files["/c/.index.tmp"], fs.files["/c/.index"] = fs.files["/c/.index"], nil
  local cut = freshCache()
  cut.init(opts)
  eq("a cut in the middle of saving the index loses nothing", 600, cut.stats().entries)

  -- An index nothing can be made of: its pages cannot be found again, so
  -- they must not go on filling the disk, or be mistaken for new ones.
  fs.files["/c/.index"] = "{ torn"
  local torn = freshCache()
  torn.init(opts)
  eq("a torn index starts an empty cache", 0, torn.stats().entries)
  eq("...and frees the pages nothing points at", 0, #fs.list("/c") - 1)
end

-- ══════════════════════════════════════════════════════════════════
-- The daemon, on a fake network
-- ══════════════════════════════════════════════════════════════════
local protocol
do
  local env = setmetatable({ require = function(n)
    if n == "computer" then return clock end
    if n == "kernel.serialize" then return serialize end
    error("not stubbed: " .. n, 2)
  end }, { __index = _G })
  protocol = assert(loadfile(DEV .. "tos/kernel/net/protocol.lua", "t", env))()
end
test("the base protocol knows WEB_REQ", protocol.TYPE.WEB_REQ == "web_req")

local LEVEL = { BLOCKED = -1, UNKNOWN = 0, KNOWN = 1, TRUSTED = 2 }
local function rig(cfgText, levels)
  local fs = memfs()
  if cfgText then fs.files["/etc/webproxy.cfg"] = cfgText end
  local sent, handler = {}, nil
  local verified = {}
  local R
  local net = {
    getProtocol = function() return protocol end,
    on = function(t, fn) handler = fn; return 7 end,
    off = function() handler = nil end,
    send = function(to, pkt)
      if R and R.refuse and pkt.payload.data then return false, R.refuse end
      sent[#sent + 1] = { to = to, p = pkt.payload, type = pkt.type }; return true
    end,
    verifyPeer = function(a) return verified[a] ~= false end,
  }
  local trust = { LEVEL = LEVEL, getLevel = function(a) return levels[a] or LEVEL.UNKNOWN end }
  local fetches, card = {}, true
  local internet = {
    available = function() return card end,
    download = function(u, dest, o)
      fetches[#fetches + 1] = { url = u, maxBytes = o and o.maxBytes }
      if not card then return false, "no internet card installed" end
      -- Every byte is told apart by where it is, so a hole shows.
      local body = {}
      for i = 1, 1400 do body[i] = string.format("%04d ", i) end
      local page = "<html>" .. table.concat(body) .. "</html>"
      if o and o.maxBytes and #page > o.maxBytes then return false, "response exceeds the limit" end
      fs.files[dest] = page
      return true, nil, { status = 200, headers = { ["Content-Type"] = { "text/html" } } }
    end,
  }
  local env = setmetatable({ require = function(n)
    if n == "computer" then return clock end
    if n == "kernel.serialize" then return serialize end
    error("not stubbed: " .. n, 2)
  end }, { __index = _G })
  local d = assert(loadfile(ROOT .. "usr/lib/webproxyd.lua", "t", env))()
  local ok, err = d.start({ fs = fs, serialize = serialize, net = net, trust = trust,
    internet = internet, url = url, cache = freshCache(), protocol = protocol,
    log = { info = function() end, warn = function() end, error = function() end } })
  R = { d = d, fs = fs, sent = sent, fetches = fetches, verified = verified,
    ok = ok, err = err }
  function R.ask(from, payload)
    local before = #sent
    if handler then handler({ type = "web_req", payload = payload }, from) end
    return sent[before + 1] and sent[before + 1].p, #sent - before
  end
  function R.setCard(v) card = v end
  function R.handler() return handler end
  return R
end

local CFG = '{ allow_hosts = { "example.com", "*.wikipedia.org" }, max_per_min = 3 }'
local TR, KN, UN, BL = "trusted-peer-1", "known-peer-1", "stranger-1", "blocked-1"
local LEVELS = { [TR] = LEVEL.TRUSTED, [KN] = LEVEL.KNOWN, [UN] = LEVEL.UNKNOWN, [BL] = LEVEL.BLOCKED }

print()
print("=== who may ask for what (§2) ===")
do
  local R = rig(CFG, LEVELS)
  test("the daemon starts", R.ok, R.err)
  local r = R.ask(KN, { op = "fetch", url = "http://example.com/", req_id = 1 })
  eq("a fetch from a KNOWN peer is refused", "denied", r and r.err)
  test("...and nothing was fetched", #R.fetches == 0)
  R.verified[TR] = false
  r = R.ask(TR, { op = "fetch", url = "http://example.com/", req_id = 2 })
  eq("a TRUSTED peer that fails verifyPeer is refused", "denied", r and r.err)
  R.verified[TR] = nil
  local _, n = R.ask(BL, { op = "status", req_id = 3 })
  eq("a BLOCKED peer gets no reply at all", 0, n)
  r = R.ask(KN, { op = "status", req_id = 4 })
  test("status answers at the cache level (known)", r and r.err == nil and r.has_card == true)
  r = R.ask(UN, { op = "cache_list", req_id = 5 })
  eq("a stranger cannot read a known-level cache", "denied", r and r.err)
  local _, n2 = R.ask(TR, { op = "put", key = "http://example.com/", data = "forged", req_id = 6 })
  eq("an op that is not one is dropped in silence", 0, n2)
  R.d.stop()
  local _, n3 = R.ask(TR, { op = "status", req_id = 7 })
  test("after stop nothing is listening", R.handler() == nil and n3 == 0)
end

print()
print("=== fetching (§3) ===")
do
  local R = rig(CFG, LEVELS)
  local r = R.ask(TR, { op = "fetch", url = "http://evil.com/", req_id = 1 })
  test("a host off the allowlist is refused by name", has(r and r.err, "host_not_allowed: evil.com"))
  r = R.ask(TR, { op = "fetch", url = "http://example.com@evil.com/", req_id = 2 })
  test("...including through userinfo", r and has(r.err, "credentials"))
  r = R.ask(TR, { op = "fetch", url = "HTTP://EXAMPLE.com:80/page#top", req_id = 3 })
  test("an allowed host is fetched", r and r.err == nil, r and r.err)
  eq("...by its canonical form, not as sent", "http://example.com/page", R.fetches[1] and R.fetches[1].url)
  eq("...capped at max_page", 262144, R.fetches[1] and R.fetches[1].maxBytes)
  eq("the reply names the key", "http://example.com/page", r and r.key)
  eq("...the chunk count (7013 bytes at 3 KB)", 3, r and r.total_chunks)
  eq("...and the type", "text/html", r and r.mime)
  test("...fresh, not cached", r and r.cached == false and r.age == 0)

  local parts = {}
  for i = 1, 3 do
    local c = R.ask(KN, { op = "chunk", key = r.key, idx = i, req_id = 10 + i })
    parts[i] = c and c.data or ""
    if i == 3 then test("the last chunk says eof", c and c.eof == true) end
  end
  local whole = R.fs.files["/var/webcache/p00001"]
  test("chunks reassemble the page, all of it", #whole == 7013 and table.concat(parts) == whole,
    #table.concat(parts) .. " of " .. #whole .. " bytes")
  R.fs.unreadable = true
  local bad = R.ask(KN, { op = "chunk", key = r.key, idx = 1, req_id = 14 })
  test("a page the disk will not give up is an error, not an empty piece",
    bad and bad.data == nil and has(bad.err, "read_failed"), bad and (bad.err or "#" .. #bad.data))
  R.fs.unreadable = nil
  R.fs.files["/var/webcache/p00001"] = whole:sub(1, 5000)
  local cut = R.ask(TR, { op = "fetch", url = "http://example.com/page", req_id = 16 })
  test("a page cut short on the disk is fetched again, not served",
    cut and cut.err == nil and cut.cached == false and #R.fetches == 2, cut and (cut.err or #R.fetches))
  table.remove(R.fetches)
  R.refuse = "Packet too large"
  local _, tries = R.ask(KN, { op = "chunk", key = r.key, idx = 1, req_id = 15 })
  local last = R.sent[#R.sent]
  test("a piece that fits no packet says so, instead of leaving the reader to wait",
    tries == 1 and has(last.p.err, "too_big_to_send"), last.p.err)
  R.refuse = nil

  local again = R.ask(TR, { op = "fetch", url = "http://example.com/page", req_id = 20 })
  test("a second fetch inside the TTL is the cached copy", again and again.cached == true)
  eq("...and costs no egress", 1, #R.fetches)

  R.ask(TR, { op = "fetch", url = "http://en.wikipedia.org/a", req_id = 21 })
  R.ask(TR, { op = "fetch", url = "http://en.wikipedia.org/b", req_id = 22 })
  local limited = R.ask(TR, { op = "fetch", url = "http://en.wikipedia.org/c", req_id = 23 })
  test("a peer's fourth fetch in a minute (max_per_min = 3) is refused",
    has(limited and limited.err, "rate_limited"), limited and limited.err)
  UP = UP + 61
  local later = R.ask(TR, { op = "fetch", url = "http://en.wikipedia.org/c", req_id = 24 })
  test("...and allowed again a minute on", later and later.err == nil, later and later.err)

  -- §7: the fetch fails, the cache has it.
  UP = UP + 100000
  R.setCard(false)
  local stale = R.ask(TR, { op = "fetch", url = "http://example.com/page", req_id = 30 })
  test("with the card gone, an expired page is still served", stale and stale.err == nil, stale and stale.err)
  test("...marked stale, with the reason the fetch failed", stale and stale.stale == true
    and has(stale.fetch_err, "no internet card"))
  local none = R.ask(TR, { op = "fetch", url = "http://example.com/never", req_id = 31 })
  test("a page never fetched fails, naming why", has(none and none.err, "fetch_failed"))
end

print()
print("=== the cache's trust level (§2, answer 2) ===")
do
  local R = rig('{ allow_hosts = { "example.com" }, cache_read_trust = "unknown" }', LEVELS)
  R.ask(TR, { op = "fetch", url = "http://example.com/", req_id = 1 })
  local r = R.ask(UN, { op = "cache_get", url = "http://example.com/", req_id = 2 })
  test("cache_read_trust = unknown serves a stranger", r and r.err == nil and r.cached == true)
  local f = R.ask(UN, { op = "fetch", url = "http://example.com/x", req_id = 3 })
  eq("...but a stranger still cannot fetch", "denied", f and f.err)
  local st = R.ask(UN, { op = "status", req_id = 4 })
  test("...and status says the cache is public", st and st.public == true)

  local R2 = rig('{ allow_hosts = { "example.com" }, cache_read_trust = "trusted" }', LEVELS)
  local k = R2.ask(KN, { op = "cache_list", req_id = 5 })
  eq("cache_read_trust = trusted refuses a KNOWN peer", "denied", k and k.err)

  local R3 = rig("this is { not a table", LEVELS)
  local bad = R3.ask(TR, { op = "fetch", url = "http://example.com/", req_id = 6 })
  test("a config that does not load serves no fetch", has(bad and bad.err, "host_not_allowed"))
  local bk = R3.ask(KN, { op = "status", req_id = 7 })
  eq("...and reads the cache at trusted only", "denied", bk and bk.err)
end

print()
print("=== an older TOS ===")
do
  local d = assert(loadfile(ROOT .. "usr/lib/webproxyd.lua", "t", setmetatable({ require = function(n)
    if n == "computer" then return clock end
    if n == "kernel.serialize" then return serialize end
    error("not stubbed: " .. n, 2) end }, { __index = _G })))()
  local ok, err = d.start({ fs = memfs(), serialize = serialize, url = url, cache = freshCache(),
    net = { getProtocol = function() return { TYPE = {} } end, on = function() end },
    trust = { LEVEL = LEVEL, getLevel = function() return 2 end },
    log = { info = function() end, warn = function() end, error = function() end } })
  test("a TOS with no WEB_REQ type refuses to start, and says why",
    ok == false and has(err, "no WEB_REQ"), err)
end

print()
print(string.format("Results: %d passed, %d failed", passed, failed))
if failed > 0 then print("*** TESTS FAILED ***"); os.exit(1)
else print("All tests passed.") end
return true
