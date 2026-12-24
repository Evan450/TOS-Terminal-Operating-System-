-- SPDX-License-Identifier: GPL-3.0-or-later
-- Copyright (C) 2026 Discover! Interactive
-- ╔══════════════════════════════════════════════════════════════╗
-- ║  /etc/rc.d/logwalld.lua — TOS service shim (logwall package)   ║
-- ╚══════════════════════════════════════════════════════════════╝
-- Collects the feed a log wall shows, and on other machines sends theirs to
-- it. Settings: /etc/logwall.cfg. It ships switched off, because it puts
-- log lines where anyone at the screen can read them.
--
-- No `needs = "net"`: a wall that shows one machine's own log has no network
-- to need. No pcall around the require: a service that fails to load must
-- say so here.

local logwalld = require("logwalld")

return {
  start   = function() local ok, err = logwalld.start(); if not ok then error("logwalld: " .. tostring(err), 0) end end,
  stop    = logwalld.stop,
  check   = logwalld.running,
  restart = true,
}
