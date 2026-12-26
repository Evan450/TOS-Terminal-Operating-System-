-- CLUSTER-3 — installable manifest for the cluster Manager daemon.
--
-- 1.5.0 — reads a job's inputs, and values longer than a packet, from
--   Public storage, and writes the results of a `result_sink = "public"`
--   job there, signed with the pass the Master gives it for that job. A
--   task the machine ended for computing too long says so. Each task it runs
--   itself has 5 seconds of its own, where an assignment's tasks shared them,
--   and a task can call pause() and take as long as it needs, here and on a
--   worker with the new openos/cluster-worker.lua. On a TOS that gives
--   programs time slices a task needs no pause() here, and a cancel ends one
--   that would never stop. The Master shows a Manager by its machine's name;
--   they were all called "manager". It hears its workers again when its
--   network card has been out.
-- 1.4.2 — a daemon that refuses to start is not listed as running. A result
--   is kept until the Master has it, goes in parts when it is large, and one
--   that cannot be sent is a failure that says why; the heartbeat names what
--   is in hand; a Manager the Master forgot registers again. With
--   task_execution = "bridge" tasks wait for a worker instead of running
--   here, and a worker stuck in a task is not handed the next one. A task
--   gets the same input and gives the same result here and on a worker: copy
--   the new openos/cluster-worker.lua to the workers too (spec §3.5, §3.6).
--   A task that is no task ("tasks = { 5 }") fails alone, and no fault in a
--   job keeps a place that later jobs need.
-- 1.4.1 — the Master's undrain (CLUSTER_DRAIN with undrain = true) ends a
--   drain; before, only `cluster-manager undrain` on this box could.
-- 1.4.0 — a task list in a storage pool is read from its second member
--   when the first refuses or is silent; a Storage Node on this box reports
--   its free space in the heartbeat (storage spec §10, answer 3).
-- One Manager per "compute node" — the machine that actually runs
-- workers. Registers with the Master at startup and accepts
-- assignments. The Master schedules; the Manager executes.
--
-- Topology:
--   [TOS Master]
--    └ via wireless modem ─► [TOS Manager(s)]
--                              └ via worker port 2001+domain_id ─►
--                                   [OpenOS worker(s)] (or local TOS workers)
--
-- The OpenOS worker code is at TOS-Extras/cluster/openos/cluster-worker.lua
-- — that side is OpenOS-native because OpenOS robots and computers are
-- much more common in OC.
return {
  name        = "cluster-manager",
  version     = "1.5.0",
  kind        = "service",
  category    = "network",
  description = "Cluster Manager: registers with Master, accepts assignments, dispatches to workers.",
  author      = "Strata Systems",
  files       = {
    "/usr/lib/cluster-manager.lua",
    "/usr/bin/cluster-manager.lua",
    "/etc/rc.d/cluster-manager.lua",
    "/etc/cluster-manager.cfg",
    -- Cluster protocol core + Manager↔OpenOS-Worker bridge. These moved
    -- out of the base kernel (kernel/net/) so the cluster code ships only
    -- with this optional package. worker.lua is wired into the daemon when
    -- the bridge path is enabled (worker_bridge_address set); the daemon
    -- otherwise runs tasks inline.
    "/usr/lib/cluster/protocol.lua",
    "/usr/lib/cluster/worker.lua",
  },
  --! This package ships /usr/lib/cluster/protocol.lua, the wire format a
  --! Storage Node needs too, and cluster-storage requires it by name. A
  --! Storage Node should not have to install a whole Manager daemon to get
  --! that; the real fix is a small `cluster-protocol` package (TODO.txt).
  provides    = { "cluster-protocol" },
  -- No `commands` map: the operator CLI ships as /usr/bin/cluster-manager.lua
  -- and runs from PATH. This is the CLI's capability and nothing else's: the
  -- daemon runs through rc.d, with the caps its own rc.d script declares.
  capabilities = {
    "ipc:cluster-manager",      -- everything it does, through the daemon
  },
  service = { defaultState = "disabled" },
  requires = {},
}
