-- SPDX-License-Identifier: GPL-3.0-or-later
-- Copyright (C) 2026 Discover! Interactive
-- ╔══════════════════════════════════════════════════════════════╗
-- ║  /etc/rc.d/cluster-manager.lua — TOS service shim            ║
-- ╚══════════════════════════════════════════════════════════════╝
local mgr = require("cluster-manager")
--! rc counts a start as done unless it raises. A daemon that answers
--! `false, why` was therefore listed as running while doing nothing.
return {
  start = function()
    local ok, err = mgr.start()
    if not ok then error("cluster-manager: " .. tostring(err), 0) end
  end,
  stop  = mgr.stop,
}
