-- Optional Utilities — RBMK reactor controller (HBM Nuclear Tech Mod).
--
-- Supervises an RBMK console: polls it, evaluates safety limits, owns
-- SCRAM, and broadcasts read-only telemetry to display satellites.
-- Structured like the cluster add-on (see rbmk/Plan.md): the
-- safety-critical controller runs on TOS; dashboards are cheap OpenOS
-- machines whose failure must never matter.
--
-- ── 1.0.0: bound to the real console ───────────────────────────────
-- HBM's console is the OC component `rbmk_console`: getColumnData(x, y)
-- per channel, pressAZ5() to shut down, getRBMKPos() for the link. That
-- surface was read off the mod's own bytecode (Plan.md open question
-- #1), and the "hbm-ntm" driver in rbmk.core folds the 225 channels
-- into the readings the safety rules run on. It has NOT been exercised
-- in a world: `rbmk survey` is the first thing to run, and proves the
-- console is linked and the core scans before anything is started.
-- The SAFETY LOGIC (limits, stale-reading handling, SCRAM latching,
-- frame validation) is pure and fully unit-tested off-box.
--
-- Know before relying on it: pressAZ5 drives only the MANUAL control
-- rods within 7 blocks of the core centre, and the ReaSim ones among
-- them only move while they have power (5000 HE to step). Fit the
-- redstone AZ-5 backup (`az5RedstoneSide`) if those can lose power.
--
-- ── 1.1.0: two services, and what each may do ──────────────────────
-- rbmk-controld is READ-ONLY + SCRAM, as before: the single write it
-- makes by itself is the shutdown, it opens no port and registers no
-- receive handler. With only that service started, nothing arriving
-- over the network can move a rod.
--
-- reactor-guard is the second service, installed switched off like the
-- first and started on its own. It lets ONE machine, the cluster Master
-- named in /etc/reactor-guard.cfg, ask for a rod level inside limits
-- written there, and press AZ-5; and it puts the rods back in when that
-- machine goes silent. The rods still move through rbmk-controld, which
-- checks every request against its own reading of the core.
--
-- A level the agent holds is on disk before a rod moves, and is undone by
-- rbmk-controld after a power cut whether or not reactor-guard can start.
-- Whatever switched the agent off (a person, a hand on the lever, a SCRAM)
-- outlives a restart as well.
--
-- A damaged /etc/rbmk.cfg is said, and holds the state at a warning. The
-- console is found by its own type first (a crane console in reach could be
-- taken for it), a pinned one is never replaced by another, and the
-- service goes on looking for one that is missing. AZ-5 is pressed again
-- when the core is over a limit with the rods still out a minute later.
-- The panel says so when nothing is supervising the reactor or a SCRAM has
-- fired, and a key of another alphabet no longer closes it.
-- An AZ-5 redstone line that cannot work (a side there is none of, no
-- redstone card) is said, and does not count as a way to shut down; a side
-- can be given by its name. A network card that is swapped is used at once,
-- by the service and by both displays.
-- A damaged /etc/reactor-guard.cfg is named as the reason too, by
-- `service start` and by `rbmk guard`. Ctrl+C leaves `rbmk skala`; it did
-- nothing there, and twice it ended the session.
--
-- ── 0.2.0: the SKALA panel and the display wall ────────────────────
-- `rbmk skala` draws the operator panel modelled on the RBMK
-- information-output console: a coordinate-ruled core map of one
-- reading per channel, a rail of lettered parameter keys, an alarm
-- page and a trend page. `rbmk skala --wall` drives EVERY screen on
-- the machine, each with a different page; OpenOS satellites
-- (rbmk/openos/rbmk-display.lua) render the same picture from the
-- telemetry broadcast, so a control room is not limited to one
-- computer.
--
-- The panel is a consumer, not a control surface: no key it listens
-- for moves a rod, and the wall takes itself over on SCRAM or on stale
-- telemetry rather than continuing to show a calm-looking page.
--
-- Ships DISABLED: a controller that auto-attaches to whatever
-- reactor-ish component it finds on first boot is not a safe default.
-- Survey, configure, then `service start rbmk-controld`. reactor-guard
-- also refuses to start until its config names the Master, and refuses
-- every level until it names the rods.
return {
  name        = "rbmk-control",
  version     = "1.1.0",
  kind        = "service",
  category    = "control",
  description = "RBMK reactor supervisor for HBM's rbmk_console: SKALA panel, display wall, safety limits, SCRAM, and a guard for the operator agent. Survey first.",
  author      = "Strata Systems",
  files       = {
    "/usr/lib/rbmk/core.lua",        -- pure: binding + safety rules + wire
    "/usr/lib/rbmk/skala.lua",       -- pure: the SKALA panel's model
    "/usr/lib/rbmk/wall.lua",        -- pure: which screen shows what
    "/usr/lib/rbmk/guard.lua",       -- pure: what the agent may ask, and when it ends
    "/usr/lib/rbmk-cmd.lua",         -- the `rbmk` operator command
    "/usr/lib/rbmk-skala.lua",       -- the panel renderer (multi-screen)
    "/usr/lib/rbmk-controld.lua",    -- the supervising service
    "/usr/lib/reactor-guard.lua",    -- the agent's way in (a service of its own)
    "/etc/rc.d/rbmk-controld.lua",
    "/etc/rc.d/reactor-guard.lua",
    "/etc/rbmk.cfg",
    "/etc/reactor-guard.cfg",
  },
  -- The base `rbmk` command stub hands this package the shell context;
  -- no sandboxed command entrypoints (the controller needs kernel.net
  -- for telemetry and raw component access for the console).
  commands     = {},
  capabilities = {},
  requires    = {},
  service      = { defaultState = "disabled" },
}
