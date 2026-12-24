-- SPDX-License-Identifier: GPL-3.0-or-later
-- Copyright (C) 2026 Discover! Interactive
-- ╔══════════════════════════════════════════════════════════════╗
-- ║  /etc/rc.d/clusterd.lua — TOS service shim                   ║
-- ╚══════════════════════════════════════════════════════════════╝
-- Placed under /etc/rc.d/ so TOS's rc manager starts and stops the
-- cluster daemon at boot/shutdown. TOS's rc loader expects a table
-- with `start` and `stop` functions — see tos/kernel/rc.lua.

local clusterd = require("clusterd")

--! rc counts a start as done unless it raises. A daemon that answers
--! `false, why` was therefore listed as running while doing nothing.
return {
  start = function()
    local ok, err = clusterd.start()
    if not ok then error("clusterd: " .. tostring(err), 0) end
  end,
  stop  = clusterd.stop,
}
