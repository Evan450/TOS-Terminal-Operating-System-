-- SPDX-License-Identifier: GPL-3.0-or-later
-- Copyright (C) 2026 Discover! Interactive
-- ╔══════════════════════════════════════════════════════════════╗
-- ║  /etc/rc.d/rbmk-controld.lua — TOS service shim              ║
-- ╚══════════════════════════════════════════════════════════════╝
-- Starts the RBMK supervisor at boot. Ships DISABLED: a controller
-- that auto-attaches to whatever reactor-ish component it finds on
-- first boot is not a safe default — the operator surveys, configures
-- /etc/rbmk.cfg, then runs `service start rbmk-controld`.
--
-- (Cluster lesson: rc.d loads BEFORE the OpenOS compat aliases exist,
-- so this shim requires only the package lib, which uses kernel.*.)

local controld = require("rbmk-controld")

return {
  start   = controld.start,
  stop    = controld.stop,
  -- rc's supervisor asks every 30 s. A poll that has stopped answers no,
  -- and starting it again keeps a latched SCRAM.
  check   = controld.running,
  restart = true,
  -- A console whose chunk loads late, or comes back tomorrow, still has to
  -- be found: five tries and no supervisor is not an answer here.
  maxRestart = 1000000000,
}
