-- SPDX-License-Identifier: GPL-3.0-or-later
-- Copyright (C) 2026 Discover! Interactive
-- ╔══════════════════════════════════════════════════════════════╗
-- ║  /etc/rc.d/foreman.lua — TOS service shim                    ║
-- ╚══════════════════════════════════════════════════════════════╝
-- Beside clusterd: it loads through the kernel loader, with the service's
-- authority, and shares cluster.api with it.

local core = require("foreman.core")

return {
  deps    = { "clusterd" },
  start   = function()
    local ok, err = core.start()
    if not ok then error("foreman: " .. tostring(err), 0) end
  end,
  stop    = core.stop,
  check   = core.isRunning,
  restart = true,
}
