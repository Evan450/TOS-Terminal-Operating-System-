-- SPDX-License-Identifier: GPL-3.0-or-later
-- Copyright (C) 2026 Discover! Interactive
-- ╔══════════════════════════════════════════════════════════════╗
-- ║  webproxy — the fetch proxy's operator command               ║
-- ╚══════════════════════════════════════════════════════════════╝
--   webproxy status                 what the running proxy reports
--   webproxy trust <trusted|known|unknown>
--                                   who may READ the cache
--
-- `unknown` serves every page this proxy fetched to anyone in radio
-- range, and nothing on this machine's screen shows the difference, so
-- it takes a typed confirmation (browser-spec §10 answer 2, approved
-- 2026-11-07). Tightening needs none. The proxy says "PUBLIC CACHE" in
-- its log at every start and in `webproxy status` for as long as it holds.
--
-- Edits the one line in /etc/webproxy.cfg, so the operator's comments and
-- the allowlist stay exactly as written, and re-reads the file to check
-- the edit took before saying so. The allowlist itself is edited by hand:
-- it is the security boundary, and a command that adds hosts is a
-- command something else can be talked into running.

local CFG = "/etc/webproxy.cfg"
local STATUS = "/var/webproxy.status"
local LEVELS = { trusted = true, known = true, unknown = true }

local function unserialize(s)
  local okS, ser = pcall(require, "serialization")
  if not (okS and type(ser) == "table" and ser.unserialize) then return nil end
  local ok, t = pcall(ser.unserialize, s)
  return ok and type(t) == "table" and t or nil
end

local function ask(o, prompt)
  local okT, term = pcall(require, "compat.term")
  if not okT or type(term) ~= "table" or type(term.read) ~= "function" then return nil end
  o(prompt, 0xFFFF55)
  local okR, line = pcall(term.read)
  return (okR and type(line) == "string") and line:gsub("[\r\n]+$", "") or nil
end

local function cmdStatus(o)
  local raw = fs and fs.exists and fs.exists(STATUS) and fs.readFile(STATUS)
  local st = raw and unserialize(raw)
  if not st then
    o("webproxyd has not run on this machine (no " .. STATUS .. ").", 0xAAAAAA)
    o("  service start webproxyd", 0xFFFFFF)
    return
  end
  o(string.format("webproxyd: %s", st.running and "running" or "stopped"),
    st.running and 0x55FF55 or 0xAAAAAA)
  o(string.format("  internet card   %s", st.has_card and "yes" or "NO: serving the cache only"), 0xFFFFFF)
  o(string.format("  allowed hosts   %d%s", st.allow_count or 0,
    (st.allow_count or 0) == 0 and "  (no fetch is served: edit " .. CFG .. ")" or ""), 0xFFFFFF)
  -- Rounded UP: floored, a cache holding a 577-byte page read "0 of 512 KB".
  o(string.format("  cache           %d page(s), %d of %d KB", st.cache_entries or 0,
    math.ceil((st.cache_used or 0) / 1024), math.floor((st.cache_max or 0) / 1024)), 0xFFFFFF)
  if st.public then
    o("  cache readable  by ANYONE IN RANGE: PUBLIC CACHE", 0xFF5555)
  else
    o("  cache readable  by " .. tostring(st.cache_read_trust) .. " peers and up", 0xFFFFFF)
  end
end

local function cmdTrust(level, o)
  level = level and level:lower()
  if not LEVELS[level] then
    o("Usage: webproxy trust <trusted|known|unknown>", 0xFF6600)
    return
  end
  local text = fs and fs.exists(CFG) and fs.readFile(CFG)
  if not text then o("No " .. CFG .. ": install the webproxy package first.", 0xFF5555); return end
  local current = (unserialize(text) or {}).cache_read_trust
  if current == level then o("cache_read_trust is already " .. level .. ".", 0xAAAAAA); return end

  if level == "unknown" then
    o("This serves every page this proxy has fetched to ANY machine in radio", 0xFF5555)
    o("range, trusted or not. Nothing on this screen will look different.", 0xFF5555)
    local typed = ask(o, "Type 'public' to make the cache public:")
    if typed ~= "public" then o("Not changed.", 0xAAAAAA); return end
  end

  local line = 'cache_read_trust = "' .. level .. '",'
  local edited, n = text:gsub('cache_read_trust%s*=%s*"[%a]*"%s*,?', line, 1)
  if n == 0 then
    edited, n = text:gsub("{", "{\n  " .. line, 1)
  end
  local okW, why = fs.writeFile(CFG, edited)
  if not okW then o("Cannot write " .. CFG .. ": " .. tostring(why) .. " (admin only).", 0xFF5555); return end
  local back = unserialize(fs.readFile(CFG) or "")
  if not back or back.cache_read_trust ~= level then
    o("The edit did not take: " .. CFG .. " no longer reads as " .. level
      .. ". Restore it by hand.", 0xFF5555)
    return
  end
  o("cache_read_trust is now " .. level .. ". Apply it with:", 0x55FF55)
  o("  service restart webproxyd", 0xFFFFFF)
end

local function cmdWebproxy(args, o)
  local sub = args and args[1] and tostring(args[1]):lower() or "status"
  if sub == "status" then return cmdStatus(o) end
  if sub == "trust" then return cmdTrust(args[2], o) end
  o("webproxy — the fetch proxy (browser-spec §3)", 0xFFFF55)
  o("  webproxy status                         what the proxy reports", 0xFFFFFF)
  o("  webproxy trust <trusted|known|unknown>  who may read its cache", 0xFFFFFF)
  o("The allowlist is " .. CFG .. "'s allow_hosts, edited by hand.", 0xAAAAAA)
end

return { commands = { webproxy = cmdWebproxy } }
