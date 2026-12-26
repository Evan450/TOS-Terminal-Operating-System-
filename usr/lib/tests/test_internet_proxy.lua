-- ╔══════════════════════════════════════════════════════════════╗
-- ║  Regression Test: a page through another machine's card       ║
-- ║                                                                ║
-- ║  kernel.internet.viaProxy (this repo) against the REAL          ║
-- ║  webproxyd (TOS-Extras/web/proxy), joined by a loopback that    ║
-- ║  puts every packet through the serializer, as a modem would.     ║
-- ║  Each half has its own test; this is the seam, where the          ║
-- ║  storage and tasks_ref work both found halves that never met.      ║
-- ╚══════════════════════════════════════════════════════════════╝
-- Run: lua usr/lib/tests/test_internet_proxy.lua   (from TOS-Dev)

local passed, failed = 0, 0
local function test(name, cond, detail)
  if cond then passed = passed + 1; print("  PASS: " .. name)
  else
    failed = failed + 1
    print("  FAIL: " .. name .. (detail ~= nil and ("  (" .. tostring(detail) .. ")") or ""))
  end
end
local function has(s, sub) return type(s) == "string" and s:find(sub, 1, true) ~= nil end

package.path = "tos/?.lua;tos/?/init.lua;" .. package.path
local UP = 100
package.loaded["computer"] = { uptime = function() return UP end, pullSignal = function() end }
package.loaded["component"] = { list = function() return function() end end,
  isAvailable = function() return false end, proxy = function() end }
local serialize = require("kernel.serialize")
local protocol = require("kernel.net.protocol")

local function extras(rel)
  for _, b in ipairs({ "../TOS-Extras/", "TOS-Extras/" }) do
    local f = io.open(b .. rel, "rb")
    if f then f:close(); return b .. rel end
  end
  error("cannot find " .. rel)
end

local LEVEL = { BLOCKED = -1, UNKNOWN = 0, KNOWN = 1, TRUSTED = 2 }
local CLIENT, PROXY, SILENT, KNOWNP = "client-0001", "proxy-0001", "silent-0001", "known-0001"
local STRANGER = "stranger-0001"
-- KNOWNP is the same daemon reached by a client neither side TRUSTS: it sees
-- requests from CLIENT_K, which it holds at KNOWN, and answers as KNOWNP.
local CLIENT_K = "client-known"
local asked = {}                 -- every op the client sent, by proxy

-- ── The gate: the REAL permission table (kernel/net/trust.lua) ──────
-- kernel.net refuses a packet type its sender's level may not send BEFORE any
-- listener sees it. A loopback without that rule passed while two machines
-- that only KNEW each other heard nothing at all (headless, 2026-12-22).
local gateTrust = require("kernel.net.trust")
local GATE = { [1] = "11111111-0000-0000-0000-000000000001",
               [2] = "22222222-0000-0000-0000-000000000002" }
for lv, addr in pairs(GATE) do assert(gateTrust.setLevel("root", addr, lv, 3)) end
local function gated(level, wireType)
  return gateTrust.isAllowed(GATE[level] or "unseen-peer", wireType)
end

-- ── The air: two machines, one loopback ─────────────────────────────
local function wire(pkt) return serialize.decode(serialize.encode(pkt)) end
local clientListeners, nextId = {}, 0
local proxyHandler
local dropOnce = {}           -- [idx] = true: the proxy's reply to that chunk is lost once
local cut                     -- cut(payload) may shorten a piece on its way out
local late                    -- replies wait here until the client's waitFor, when set
local old                     -- the proxy is webproxy 1.0.1: it does not know `n`
local waited = 0              -- seconds the client waited for nothing

local clientNet = {
  getProtocol = function() return protocol end,
  getTrust = function()
    return { LEVEL = LEVEL,
      getLevel = function(a) return ({ [PROXY] = 2, [SILENT] = 2, [KNOWNP] = 1 })[a] or 0 end,
      listPeers = function() return {
        { address = PROXY, level = 2, hostname = "gateway" },
        { address = SILENT, level = 2, hostname = "quiet" },
        { address = KNOWNP, level = 1, hostname = "acquaintance" },
      } end }
  end,
  on = function(t, fn) nextId = nextId + 1; clientListeners[nextId] = { t = t, fn = fn }; return nextId end,
  off = function(_, id) clientListeners[id] = nil end,
  waitFor = function(done, timeout)               -- delivery is synchronous here
    for _, r in ipairs(late or {}) do
      if r.at - late.from < timeout then r.go() end
    end
    if done() then return true end
    waited = waited + timeout
    return false
  end,
  send = function(to, pkt)
    if late then late = { from = UP } end
    asked[to] = (asked[to] or "") .. tostring(pkt.payload and pkt.payload.op) .. " "
    if old then pkt.payload.n = nil end
    if to == PROXY and proxyHandler and gated(2, pkt.type) then proxyHandler(wire(pkt), CLIENT) end
    if to == KNOWNP and proxyHandler and gated(1, pkt.type) then proxyHandler(wire(pkt), CLIENT_K) end
    return true                                   -- SILENT: sent, never answered
  end,
}
package.loaded["kernel.net"] = clientNet

local proxyNet = {
  getProtocol = function() return protocol end,
  on = function(t, fn) proxyHandler = fn; return 1 end,
  off = function() proxyHandler = nil end,
  verifyPeer = function() return true end,
  send = function(to, pkt)
    local p = pkt.payload
    if p and p.idx and dropOnce[p.idx] then dropOnce[p.idx] = nil; return true end
    if cut then cut(p) end
    if late then
      local queue, w = late, wire(pkt)
      queue[#queue + 1] = { at = UP, go = function()
        for _, l in pairs(clientListeners) do if l.t == w.type then l.fn(w, PROXY) end end
      end }
      return true
    end
    local w = wire(pkt)
    if not gated(to == CLIENT_K and 1 or 2, w.type) then return true end   -- sent, refused there
    local snap = {}
    for _, l in pairs(clientListeners) do snap[#snap + 1] = l end
    for _, l in ipairs(snap) do if l.t == w.type then l.fn(w, to == CLIENT_K and KNOWNP or PROXY) end end
    return true
  end,
}

local function memfs()
  local files = {}
  local fs = { files = files }
  function fs.makeDirectory() return true end
  function fs.exists(p) return files[p] ~= nil end
  function fs.readFile(p) return files[p] end
  function fs.writeFile(p, d) files[p] = d; return true end
  function fs.remove(p) files[p] = nil; return true end
  function fs.rename(a, b) files[b] = files[a]; files[a] = nil; return files[b] ~= nil end
  function fs.size(p) return files[p] and #files[p] or 0 end
  function fs.open(p)
    if not files[p] then return nil end
    local pos = 0
    return { read = function(_, n) if pos >= #files[p] then return nil end
               local s = files[p]:sub(pos + 1, pos + n); pos = pos + #s; return s end,
             seek = function(_, _, off) pos = off end, close = function() end }
  end
  return fs
end

local PAGE = "<html><body>" .. string.rep("Lorem ipsum dolor sit amet. ", 400) .. "</body></html>"
local card = true
local fetched = 0
local answer                  -- the far host's, in place of the page
local pfs = memfs()
pfs.files["/etc/webproxy.cfg"] = '{ allow_hosts = { "example.com" } }'
local function pload(rel)
  local env = setmetatable({ require = function(n)
    if n == "computer" then return package.loaded["computer"] end
    if n == "kernel.serialize" then return serialize end
    error("not stubbed: " .. n, 2)
  end }, { __index = _G })
  return assert(loadfile(extras(rel), "t", env))()
end
local proxy = pload("web/proxy/usr/lib/webproxyd.lua")
assert(proxy.start({
  fs = pfs, serialize = serialize, net = proxyNet, protocol = protocol,
  trust = { LEVEL = LEVEL, getLevel = function(a) return ({ [CLIENT] = 2, [CLIENT_K] = 1 })[a] or 0 end },
  internet = { available = function() return card end,
    download = function(u, dest)
      if not card then return false, "no internet card installed" end
      fetched = fetched + 1
      if answer then return answer() end
      pfs.files[dest] = PAGE
      return true, nil, { status = 200, headers = { ["Content-Type"] = "text/html" } }
    end },
  url = pload("web/proxy/usr/lib/webproxy/url.lua"),
  cache = pload("web/proxy/usr/lib/webproxy/cache.lua"),
  log = { info = function() end, warn = function() end, error = function() end },
}))

local internet = require("kernel.internet")

print("=== a page through a proxy ===")
do
  local body, err, meta = internet.viaProxy(PROXY, "http://example.com/doc", { maxBytes = 262144 })
  test("the page arrives", body == PAGE, err)
  test("...across several chunks", #PAGE > 6144, #PAGE)
  test("...said to come from the proxy, fresh", meta and meta.proxy == PROXY and meta.cached == false)
  local body2, _, meta2 = internet.viaProxy(PROXY, "http://EXAMPLE.com/doc#x", { maxBytes = 262144 })
  test("a second spelling of it is the proxy's cached copy", body2 == PAGE and meta2 and meta2.cached == true)
  test("...and the far host was asked once", fetched == 1, fetched)
end

print()
print("=== what can go wrong, said plainly (§7) ===")
do
  local _, err = internet.viaProxy(STRANGER, "http://example.com/doc")
  test("a proxy this machine does not even KNOW is refused before anything is sent",
    has(err, "not known here") and asked[STRANGER] == nil, err)
  local _, e2 = internet.viaProxy(PROXY, "http://elsewhere.org/")
  test("a host off the proxy's allowlist is refused", has(e2, "host_not_allowed: elsewhere.org"), e2)
  test("...naming whose allowlist", has(e2, PROXY:sub(1, 8)), e2)
  local _, e3 = internet.viaProxy(SILENT, "http://example.com/doc")
  test("a proxy that never answers says so", has(e3, "did not answer"), e3)
  local _, e4 = internet.viaProxy(PROXY, "http://example.com/doc", { maxBytes = 1024 })
  test("a page over the caller's limit is refused before its chunks are asked for",
    has(e4, "over the 1 KB limit"), e4)

  dropOnce[2] = true
  local body = internet.viaProxy(PROXY, "http://example.com/doc", { maxBytes = 262144 })
  test("a lost chunk is asked for again, and the page still arrives", body == PAGE)

  -- One asking for each piece is the way there and back for each: through a
  -- relay a page of 120 KB took half a minute.
  local short = PAGE
  PAGE = "<html><body>" .. string.rep("Lorem ipsum dolor sit amet. ", 3000) .. "</body></html>"
  local pieces = math.ceil(#PAGE / 3072)
  local function asks() return select(2, asked[PROXY]:gsub("chunk", "")) end
  local before = asks()
  body = internet.viaProxy(PROXY, "http://example.com/long", { maxBytes = 262144 })
  test("a long page takes one asking for eight pieces", body == PAGE and asks() - before <= pieces / 8 + 1,
    asks() - before .. " for " .. pieces)
  before, waited, dropOnce[3], dropOnce[9] = asks(), 0, true, true
  body = internet.viaProxy(PROXY, "http://example.com/long", { maxBytes = 262144 })
  test("...and what is lost of them is asked for alone", body == PAGE and asks() - before <= pieces / 8 + 3
    and waited <= 30, asks() - before .. " askings, " .. waited .. " s")
  before, waited, old = asks(), 0, true
  body = internet.viaProxy(PROXY, "http://example.com/long", { maxBytes = 262144 })
  test("a proxy that sends one piece an asking is not waited for", body == PAGE and waited == 0
    and asks() - before == pieces, asks() - before .. " askings, " .. waited .. " s")
  old, PAGE = nil, short

  UP = UP + 200000                                 -- past the TTL
  card = false
  local b5, e5, m5 = internet.viaProxy(PROXY, "http://example.com/doc", { maxBytes = 262144 })
  test("the proxy losing its card still serves what it kept", b5 == PAGE, e5)
  test("...marked stale, with why the fetch failed", m5 and m5.stale == true
    and has(m5.fetch_err, "no internet card"))
  local _, e6 = internet.viaProxy(PROXY, "http://example.com/other", { maxBytes = 262144 })
  test("a page it never kept fails, saying the fetch failed", has(e6, "fetch_failed"), e6)
  card = true
end

print()
print("=== a far host that does not answer, and one that has moved ===")
do
  -- The proxy gives a silent host 15 seconds (kernel.internet's own limit)
  -- and says so then. The client had stopped listening at 15.
  answer = function() UP = UP + 15; return false, "timed out after 15s with no data", { bytes = 0 } end
  late = { from = UP }
  local _, err = internet.viaProxy(PROXY, "http://example.com/never")
  test("the reason arrives", has(err, "fetch_failed: timed out"), err)
  UP = UP + 200000                                 -- /doc is kept, and past the TTL
  local before = fetched
  local body, e2, m2 = internet.viaProxy(PROXY, "http://example.com/doc", { maxBytes = 262144 })
  test("a page the proxy kept is shown, marked stale", body == PAGE and m2.stale == true
    and has(m2.fetch_err, "timed out"), e2)
  test("...and the host was asked once for it", fetched == before + 1, fetched - before)
  late = nil

  -- From http to https the card hands the answer back. The proxy does not
  -- follow it (its allowlist is asked for every address); the reader can.
  UP = UP + 120                                    -- the rate limit's minute
  answer = function() return false, "HTTP 301 Moved Permanently", { status = 301,
    headers = { Location = { "https://example.com/new" } } } end
  local _, e3, m3 = internet.viaProxy(PROXY, "http://example.com/moved")
  test("a page that moved is not fetched there by the proxy", has(e3, "HTTP 301"), e3)
  test("...and the reader is told where it is", m3 and m3.status == 301 and m3.headers
    and m3.headers.Location == "https://example.com/new", m3 and m3.status)
  answer = function() return false, "HTTP 404 Not Found", { status = 404, headers = {} } end
  local _, e4, m4 = internet.viaProxy(PROXY, "http://example.com/gone")
  test("any other answer is only an error", has(e4, "HTTP 404") and not (m4 and m4.headers), e4)
  answer = nil
end

print()
print("=== a page with a hole in it ===")
do
  -- What webproxy 1.0.1 and before send from a real disk: 2 KB of every 3.
  UP = UP + 120
  assert(internet.viaProxy(PROXY, "http://example.com/whole", { maxBytes = 262144 }) == PAGE)
  cut = function(p) if type(p.data) == "string" then p.data = p.data:sub(1, 2048) end end
  local body, err = internet.viaProxy(PROXY, "http://example.com/whole", { maxBytes = 262144 })
  test("is not shown as the page", body == nil, body and #body)
  test("...and it says what to do", has(err, "update webproxy"), err)
  cut = nil
end

print()
print("=== a KNOWN proxy: its cache, and nothing else ===")
do
  -- The daemon serves its cache to KNOWN peers by default, and no TOS client
  -- could read it: this side refused any proxy it did not TRUST, and a client
  -- that does TRUST the proxy drops the unsealed replies a proxy sends to
  -- peers it holds below TRUSTED.
  local before = fetched
  local body, err, meta = internet.viaProxy(KNOWNP, "http://example.com/doc", { maxBytes = 262144 })
  test("a page it already keeps can be read", body == PAGE, err)
  test("...said to be its copy, cache only", meta and meta.cached == true and meta.cache_only == true)
  test("...and it was never asked to fetch", fetched == before
    and not has(asked[KNOWNP], "fetch"), asked[KNOWNP])
  local _, e2 = internet.viaProxy(KNOWNP, "http://example.com/never-read", { maxBytes = 262144 })
  test("a page it does not keep is refused, saying why and what would change it",
    has(e2, "keeps no copy") and has(e2, "TRUSTED"), e2)
  local _, _, m3 = internet.viaProxy(PROXY, "http://example.com/doc", { maxBytes = 262144 })
  test("a TRUSTED proxy is not marked cache only", m3 and not m3.cache_only)
end

print()
print("=== finding one: listed, never chosen (answer 1) ===")
do
  local list = internet.proxies(1)
  test("proxies() lists the TRUSTED peer that answers first", list and #list == 2 and list[1].address == PROXY,
    list and #list)
  test("...then a KNOWN one, as cache only", list and list[2] and list[2].address == KNOWNP
    and list[2].cache_only == true and not list[1].cache_only)
  test("...with what it reports", list and list[1].has_card == true and list[1].allow_count == 1)
  local st = internet.proxyStatus(PROXY)
  test("proxyStatus says this machine trusts it", st and st.trusted == true)
end

print()
print("=== a program reaches it only through `internet` ===")
do
  -- Folded: a Windows checkout has CRLF working copies.
  local src = io.open("tos/kernel/sandbox.lua", "rb"):read("a"):gsub("\r\n", "\n")
  local block = src:match("if caps%[\"internet\"%] then(.-)\n  end\n")
  test("the sandbox's internet table offers viaProxy", block and block:find("viaProxy", 1, true) ~= nil)
  local types = src:match("local NET_PROGRAM_TYPES = (%b{})")
  test("...and WEB_RES is NOT a type a `net` program may hear", types and not types:find("WEB", 1, true))
end

print()
print(string.format("Results: %d passed, %d failed", passed, failed))
if failed > 0 then print("*** TESTS FAILED ***"); os.exit(1) end
print("All tests passed.")
