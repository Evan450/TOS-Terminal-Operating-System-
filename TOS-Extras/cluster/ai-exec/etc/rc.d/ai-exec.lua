-- SPDX-License-Identifier: GPL-3.0-or-later
-- Copyright (C) 2026 Discover! Interactive
-- ╔══════════════════════════════════════════════════════════════╗
-- ║  /etc/rc.d/ai-exec.lua — TOS service shim                    ║
-- ╚══════════════════════════════════════════════════════════════╝
-- The agent's gate on the Master (ai-operator-spec-draft.md). Bare, like
-- clusterd's: the library loads through the kernel loader with the
-- service's authority and shares cluster.api with clusterd, which is how
-- it reaches the Master's operator surface at all. No pcall around the
-- require: a gate that fails to load must say so here.

local exec = require("ai.exec")

return {
  start   = function()
    local ok, err = exec.start()
    if not ok then error("ai-exec: " .. tostring(err), 0) end
  end,
  stop    = exec.stop,
  check   = exec.isRunning,
  restart = true,
  needs   = "net",
}
