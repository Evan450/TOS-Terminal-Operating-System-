-- SPDX-License-Identifier: GPL-3.0-or-later
-- Copyright (C) 2026 Discover! Interactive
-- ╔══════════════════════════════════════════════════════════════╗
-- ║  /etc/rc.d/reactor-guard.lua — TOS service shim              ║
-- ╚══════════════════════════════════════════════════════════════╝
-- Lets one named machine ask for a rod level. Ships DISABLED, and starting
-- rbmk-controld does not start it: until `service start reactor-guard`,
-- nothing that arrives over the network can move a rod.

local guard = require("reactor-guard")

return {
  start = function()
    local ok, err = guard.start()
    if not ok then error("reactor-guard: " .. tostring(err), 0) end
  end,
  stop    = guard.stop,
  check   = guard.running,
  restart = true,
  needs   = "net",
  deps    = { "rbmk-controld" },
}
