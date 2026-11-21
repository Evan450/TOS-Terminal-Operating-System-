-- SPDX-License-Identifier: GPL-3.0-or-later
-- Copyright (C) 2026 Discover! Interactive
-- ╔══════════════════════════════════════════════════════════════╗
-- ║  webproxy.url — the canonical URL, and the host allowlist     ║
-- ╚══════════════════════════════════════════════════════════════╝
-- browser-spec-draft.md §3.1 rules 1-3 and §10 answer 4, approved by the
-- operator 2026-11-07. Pure: no network, no disk.
--
-- A peer's URL is PARSED AND RE-RENDERED, never passed through as sent
-- (§3.1 rule 3). The re-rendered form is both what the proxy fetches and
-- the cache key, so the page that was checked against the allowlist is
-- the page that is fetched, and two spellings the rules call the same
-- share one cache entry. The key:
--   * scheme and host lower-cased; the default port (:80 http, :443
--     https) dropped, any other kept;
--   * the fragment dropped (it never reaches a server);
--   * an empty path is "/";
--   * percent-escapes keep their bytes but get upper-case hex, and are
--     never decoded (decoding would let "%2F" become a path separator);
--   * everything else in the path and query exactly as sent, in order:
--     "/a" and "/a/" can be different pages, and a server may care
--     about parameter order.
-- Two spellings of one page that a server treats as the same are cached
-- twice. That wastes space and is never wrong.

local url = {}

local DEFAULT_PORT = { http = 80, https = 443 }
local MAX_URL = 2048

local function upperEscapes(s)
  return (s:gsub("%%(%x%x)", function(h) return "%" .. h:upper() end))
end

--- Parse and re-render. Returns a table, or nil and a stable error code:
---   { key, scheme, host, port, path, query }
--- `schemes` is the set the proxy allows (default http and https).
function url.canonical(raw, schemes)
  schemes = schemes or { http = true, https = true }
  if type(raw) ~= "string" or raw == "" then return nil, "bad_url: empty" end
  if #raw > MAX_URL then return nil, "bad_url: too long" end
  if raw:find("[%c%s]") then return nil, "bad_url: spaces or control characters" end

  local scheme, rest = raw:match("^(%a[%w+.-]*)://(.*)$")
  if not scheme then return nil, "bad_url: no scheme" end
  scheme = scheme:lower()
  if not schemes[scheme] then return nil, "scheme_not_allowed: " .. scheme end

  rest = rest:gsub("#.*$", "")                       -- the fragment never leaves
  local authority, tail = rest:match("^([^/?]*)(.*)$")
  if authority == "" then return nil, "bad_url: no host" end
  --! Userinfo is the classic bypass: in http://allowed.com@evil.com/ the
  --! host is evil.com. A URL carrying it is refused outright rather than
  --! matched harder (§3.1 rule 3).
  if authority:find("@", 1, true) then return nil, "bad_url: credentials in the URL" end

  local host, port = authority:match("^([^:]+):(%d+)$")
  if not host then
    if authority:find(":", 1, true) then return nil, "bad_url: bad port" end
    host = authority
  end
  host = host:lower()
  --! Names and dotted IPv4 only. Brackets (IPv6), percent-escapes and
  --! anything else a host can be spelt with are refused, because each one
  --! is another spelling the allowlist would have to see through.
  if not host:match("^[%w][%w%.%-]*$") or host:find("..", 1, true)
     or host:sub(-1) == "-" then
    return nil, "bad_url: bad host"
  end
  host = host:gsub("%.$", "")                        -- "example.com." is example.com
  port = port and tonumber(port) or nil
  if port and (port < 1 or port > 65535) then return nil, "bad_url: bad port" end
  if port == DEFAULT_PORT[scheme] then port = nil end

  local path, query = tail:match("^([^?]*)%??(.*)$")
  local hadQuery = tail:find("?", 1, true) ~= nil
  if path == "" then path = "/" end
  path = upperEscapes(path)
  query = upperEscapes(query or "")

  local key = scheme .. "://" .. host .. (port and (":" .. port) or "") .. path
    .. (hadQuery and ("?" .. query) or "")
  return { key = key, scheme = scheme, host = host, port = port, path = path,
           query = hadQuery and query or nil }
end

--- Is `host` on the allowlist? Entries are an exact host, or "*." and a
--- suffix that matches any name ENDING in "." plus that suffix (so
--- "*.wikipedia.org" takes en.wikipedia.org, not wikipedia.org itself and
--- never evil-wikipedia.org). No patterns, no substrings (§3.1 rule 2).
--- An empty list allows nothing (rule 1).
function url.allowed(host, list)
  if type(host) ~= "string" or host == "" or type(list) ~= "table" then return false end
  host = host:lower()
  for _, entry in ipairs(list) do
    if type(entry) == "string" then
      local e = entry:lower()
      if e:sub(1, 2) == "*." then
        local suffix = e:sub(2)                      -- ".wikipedia.org"
        if #suffix > 1 and #host > #suffix and host:sub(-#suffix) == suffix then
          return true
        end
      elseif e == host then
        return true
      end
    end
  end
  return false
end

return url
