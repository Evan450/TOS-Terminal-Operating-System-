-- ai-uplink — the operator agent's link to its model
-- (cluster/ai-operator-spec-draft.md §1, §5; built 2026-11-22).
--
-- The one box with an internet card. The Master's ai-exec sends it a turn;
-- `aid` carries it to the model proxy (cluster/ai-proxy, a small program
-- on a real computer) and brings back the reply and at most one proposed
-- verb. It decides nothing and runs nothing.
--
-- Never on a cluster machine: a Manager runs job code from the Master, and
-- that must not happen next to the internet card (spec §1.4), so both
-- cluster packages are conflicts. Ships DISABLED: fill /etc/ai-uplink.cfg,
-- `net trust` the Master both ways, then `service start aid`.
return {
  name        = "ai-uplink",
  version     = "1.0.0",
  kind        = "service",
  category    = "network",
  description = "Operator agent uplink: carries the cluster Master's turns to a model proxy over the internet card.",
  author      = "Strata Systems",
  files       = {
    "/usr/lib/aid.lua",
    "/usr/bin/ai-uplink.lua",
    "/etc/rc.d/aid.lua",
    "/etc/ai-uplink.cfg",
  },
  capabilities = { "ipc:aid" },
  service      = { defaultState = "disabled" },
  requires     = {},
  conflicts    = { "cluster-manager", "cluster-master", "ai-exec" },
}
