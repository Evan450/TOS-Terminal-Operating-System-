-- SPDX-License-Identifier: GPL-3.0-or-later
-- Copyright (C) 2026 Discover! Interactive
-- ╔══════════════════════════════════════════════════════════════╗
-- ║  /etc/rc.d/aid.lua — TOS service shim                        ║
-- ╚══════════════════════════════════════════════════════════════╝
-- The operator agent's uplink (ai-operator-spec-draft.md §1). Bare, like
-- webproxyd's: the library loads with the service's authority. `internet
-- off` on this box is the whole agent's kill switch (spec §1.4).

local aid = require("aid")

return {
  start   = function()
    local ok, err = aid.start()
    if not ok then error("aid: " .. tostring(err), 0) end
  end,
  stop    = aid.stop,
  restart = true,
  needs   = "net",
}
