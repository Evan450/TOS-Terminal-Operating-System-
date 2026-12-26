-- CLUSTER-2 — installable manifest for the cluster Master daemon.
--
-- 1.3.1 — work goes to every Manager with a free worker (all that waited at
--   one look went to one of them), and the next piece as soon as a result
--   comes back, not at the next heartbeat. A job submitted while every
--   worker is busy waits its turn (it was refused); 100 may be open at a
--   time, and what waits may take 1/32 of the Master's memory. A save that fails for want of
--   memory collects the garbage and is tried again at once. An ended job
--   no longer keeps its tasks, and a small Master remembers fewer of them:
--   a hundred took most of what a 2 MB machine has free.
--   `cluster.api` can forget a job that has ended (forgetJob), for a
--   program whose own small jobs would push people's out of the list.
--   After a restart it still counts the compute_bound tasks that run, so
--   that no more go out than host_thread_budget allows.
-- 1.3.0 — with a Storage Node a task, or a job's inputs, may be 32 KB, and
--   `result_sink = "public"` keeps results there, past the 32 KB one
--   assignment could return; without a node a task that cannot fit a
--   packet beside the inputs is refused at submit.
--   A stored job no longer fails for waiting over an hour. New: `cluster
--   result <id>` prints results in full, and `cluster jobs <id>` says what
--   an assignment waits for. Inputs in storage need cluster-manager 1.5.0.
--   A job's `timeout`, in seconds for each try, takes the place of
--   `deadline`, which wanted the Master's own clock and ended every retry.
-- 1.2.2 — the state file is read back at any size (it stopped at 256 KB and
--   the Master then started empty over it); one it cannot read is put aside
--   as state.dat.damaged; a save a full disk refused is tried again; only
--   the last 100 finished jobs are kept. Results of any size up to 32 KB
--   arrive and are acknowledged; what a Manager no longer has is run again;
--   a forgotten Manager is told to register; one that refuses is left alone
--   for a minute; `cluster jobs <id>` shows results and errors.
-- 1.2.1 — `cluster status` and `cluster storage` report a storage pool
--   (both said "not configured" for one). A big job no longer holds the
--   state lock across its Public-tier writes, a submit saves twice instead
--   of once per assignment, and a job's task list lives in
--   /var/cluster/specs/<id>.dat instead of in every save of the state.
--   A drain can be undone: undrain tells the Manager, an idle drained
--   Manager stays draining, and an offline Manager that heartbeats again
--   is active.
-- 1.2.0 — storage_pool: several Storage Nodes as one Public tier (storage
--   spec §5). job- keys go to two members or stay inline, shared/ stands
--   at a majority with versions and a repair sweep, each member's lease is
--   released there, and a LIST names any member that did not answer.
-- Run `pkg install cluster-master` after copying this directory tree
-- to a TOS repo location. The Master is the control-plane node; each
-- network should have exactly one. Multiple Masters would each accept
-- registrations independently and the cluster would partition.
--
-- Requires:
--   * A wireless modem (or a wired modem connected to every Manager).
--   * ROOT tier to operate the CLI's mutating subcommands.
--   * The `cluster-master` rc.d service stays disabled by default;
--     enable with `service start clusterd` after first install so an
--     accidentally-installed binary doesn't immediately start
--     advertising itself.
return {
  name        = "cluster-master",
  version     = "1.3.1",
  kind        = "service",
  category    = "network",
  description = "Cluster control-plane Master: registers Managers, schedules jobs, owns persistent state.",
  author      = "Strata Systems",
  files       = {
    "/usr/lib/clusterd.lua",
    "/usr/lib/cluster/state.lua",
    "/usr/lib/cluster/scheduler.lua",
    "/usr/lib/cluster/jobs.lua",
    "/usr/lib/cluster/net.lua",
    "/usr/lib/cluster/api.lua",
    "/usr/lib/cluster/pair.lua",
    -- clusterd.lua requires this at load, unguarded. Leaving it out of
    -- the list did not break anything HERE, where it sits beside the
    -- others in the source tree; it broke the INSTALLED package, whose
    -- daemon died on `require("cluster.store_client")`.
    "/usr/lib/cluster/store_client.lua",
    -- store_client places a storage POOL's keys with this, and runs as
    -- one node without it, so a missing copy would quietly ignore
    -- storage_pool. Listed for the reason store_client is.
    "/usr/lib/cluster/placement.lua",
    "/usr/bin/cluster.lua",
    "/etc/rc.d/clusterd.lua",
    "/etc/cluster-master.cfg",
  },
  -- No `commands` map: the operator CLI ships as /usr/bin/cluster.lua and runs
  -- from PATH. These capabilities are the CLI's and nothing else's: the daemon
  -- runs through rc.d, with the caps its own rc.d script declares. Any user can
  -- start a PATH program, and `cluster submit` evaluates a file, so the CLI
  -- holds no more than it needs.
  capabilities = {
    "ipc:cluster",              -- everything it does, through clusterd
    "load",                     -- evaluating job specs at submit time
  },
  -- The rc.d hook starts the daemon. defaultState=disabled so a fresh
  -- install doesn't auto-start a service on every machine that gets
  -- the package — operator decides per-host.
  service = { defaultState = "disabled" },
  requires    = {},
  -- FEAT-14: no license needed; this is the open control-plane.
}
