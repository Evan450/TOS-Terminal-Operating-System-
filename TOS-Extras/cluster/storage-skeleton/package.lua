-- Storage Node package manifest — the Public storage tier (protocol spec
-- §4.5–§5, storage spec §9): a scratch store for a job's big task lists,
-- inputs and results, so a 6 KB packet is never worked around with
-- chunking when a scratch tier exists.
--
-- One node over its own disk, or one member of a POOL: the Master's
-- `storage_pool` lists several nodes and places each key itself (storage
-- spec §5), so a node never knows it is in one. Nothing in the Master
-- depends on the node: with none configured, or one that is full or
-- unreachable, jobs fall back to inline payloads.
--
-- 1.2.0 — a job's results may be kept here: a Manager writes them on 2100,
--   signed with the job's pass, needing neither trust nor an entry in the
--   config; the Master extends and releases all of a job's keys at once.
--   Needs cluster-manager 1.5.0: an older cluster.protocol drops those
--   writes without a word. The node opens its ports again on a network card
--   that is put in while it runs.
-- 1.1.1 — the index is read back at any size (past 64 KB the node came up
--   empty over it) and a damaged one stops the node, naming the file; a key
--   expires when it should across a restart; a write a full disk refuses is
--   refused, not acknowledged; a long LIST is cut to one packet.
-- 1.1.0 — a pool's shared/ keys carry a version (counter, writer): an
--   older one is refused as stale_version, the same one again is a
--   repeat, and PUB GET and STORE_LIST say which version a node holds.
--
-- DEPENDS on cluster.protocol, which ships inside the cluster-manager
-- package. §4.6's canWrite lives in it and is shared rather than copied:
-- two implementations of one security rule is the drift this tree has
-- already been bitten by. So installing this pulls in a Manager daemon it
-- does not run; a small cluster-protocol package of its own is the real
-- fix (TODO.txt). It names cluster-manager rather than cluster-protocol
-- because `provides` only counts once a provider is installed: neither pkg
-- install nor pkg fetch looks for one, so on a fresh machine this package
-- could not be installed at all.
--
-- Ships DISABLED, and needs a modem that can hold three open ports (the
-- kernel's own, 2101 and 2100): a wired card or a Tier-2 wireless one.
-- A Tier-1 wireless card holds one, and the daemon says so at start.
return {
  name        = "cluster-storage",
  version     = "1.2.0",
  kind        = "service",
  category    = "network",
  description = "Cluster Storage Node: scratch store for big tasks, inputs and results, writes on 2101, reads on 2100.",
  author      = "Strata Systems",
  files       = {
    "/usr/lib/cluster/store.lua",
    "/usr/lib/cluster-storaged.lua",
    "/etc/cluster-storage.cfg",
    "/etc/rc.d/cluster-storaged.lua",
  },
  requires     = { "cluster-manager >=1.5.0" },
  capabilities = {
    "fs.read", "fs.write",      -- /var/cluster-store + its index
    "net",                      -- the TRUSTED write plane
    "component",                -- finding the modems
    "peripheral.modem",         -- opening 2101/2100 and answering reads raw
  },
  service      = { defaultState = "disabled" },
  conflicts    = {},
}
