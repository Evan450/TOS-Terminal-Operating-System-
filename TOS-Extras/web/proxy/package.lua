-- Optional Utilities — webproxy: fetch pages for peers that have no
-- internet card, and keep what was fetched (web/browser-spec-draft.md
-- §3-§5, build steps 3-4, on the answers approved 2026-11-07).
--
-- A fetch is TRUSTED-only and challenge-verified, matched against THIS
-- machine's allowlist, rate-limited per peer and capped in size. The
-- cache is written only by this proxy's own fetches and read at the
-- operator's chosen trust level. Clients are TOS machines whose `web`
-- browser names this one with `web proxy set`; the exchange runs inside
-- their kernel (internet.get's proxy option), never in a program.
--
-- Needs a TOS with the WEB_REQ packet type (build 2026-11-07 or later);
-- the daemon refuses to start on an older one and says so. Ships
-- DISABLED: `service start webproxyd` after filling allow_hosts.
--
-- 1.0.2 — a page arrives whole: 1 KB of every 3 KB was missing. Hundreds of
--   kept pages are still there after a restart. A page that moved from http
--   to https is still not fetched there, but the reader is told where it is,
--   and web 1.2.1 asks for it. A long page comes several pieces for one
--   asking. A big page in a full cache no longer keeps the disk busy with
--   the index. (test_webproxy.lua, test_internet_proxy.lua)
return {
  name        = "webproxy",
  version     = "1.0.2",
  kind        = "service",
  category    = "network",
  description = "Fetch proxy: fetches allowed pages for trusted peers with no internet card, and serves what it kept.",
  author      = "Strata Systems",
  files       = {
    "/usr/lib/webproxyd.lua",
    "/usr/lib/webproxy/url.lua",
    "/usr/lib/webproxy/cache.lua",
    "/usr/modules/webproxy/init.lua",
    "/etc/webproxy.cfg",
    "/etc/rc.d/webproxyd.lua",
  },
  commands     = { webproxy = "/usr/modules/webproxy/init.lua" },
  -- The COMMAND's capabilities: it reads the daemon's status file and
  -- edits one line of /etc/webproxy.cfg (an admin's file). The daemon
  -- runs through rc.d with the service's own authority.
  capabilities = { "fs.read", "fs.write" },
  service      = { defaultState = "disabled" },
  requires     = {},
  conflicts    = {},
}
