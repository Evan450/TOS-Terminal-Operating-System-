-- SPDX-License-Identifier: GPL-3.0-or-later
-- Copyright (C) 2026 Discover! Interactive
-- ╔══════════════════════════════════════════════════════════════╗
-- ║  /etc/rc.d/webproxyd.lua — TOS service shim                  ║
-- ╚══════════════════════════════════════════════════════════════╝
-- Fetches pages for TRUSTED peers from /etc/webproxy.cfg's allowlist and
-- serves the pages it kept. Stopping the service removes the WEB_REQ
-- listener, so a stopped proxy answers nothing: fail closed, as netfsd
-- and fileshare are (browser-spec §3.1 rule 5).
--
-- Bare, like cluster-storaged's: the daemon's own library loads with the
-- service's authority, so there is no caps table to declare. `needs =
-- "net"` leaves it unloaded on a machine with no network card. No pcall
-- around the require: a daemon that fails to load must say so here.

local webproxyd = require("webproxyd")

return {
  start   = function() local ok, err = webproxyd.start(); if not ok then error("webproxyd: " .. tostring(err), 0) end end,
  stop    = webproxyd.stop,
  restart = true,
  needs   = "net",
}
