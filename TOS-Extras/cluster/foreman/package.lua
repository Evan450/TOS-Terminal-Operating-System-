-- foreman — sign on, start work orders, read what happened: a service on the
-- cluster Master, beside clusterd.
--
-- 1.0.0 — new.
return {
  name        = "foreman",
  version     = "1.0.0",
  kind        = "service",
  category    = "network",
  description = "A foreman for the cluster Master: people sign on for a shift with a code or a card, and everything done is written down.",
  author      = "Strata Systems",
  files       = {
    "/usr/lib/foreman/core.lua",
    "/usr/lib/foreman/journal.lua",
    "/usr/lib/foreman/people.lua",
    "/usr/lib/foreman/card.lua",
    "/usr/lib/foreman/watch.lua",
    "/usr/lib/foreman/orders.lua",
    "/usr/lib/foreman/model.lua",
    "/usr/lib/foreman/train.lua",
    "/usr/lib/foreman/report.lua",
    "/usr/lib/foreman/ask.lua",
    "/usr/lib/foreman/words.lua",
    "/usr/bin/foreman.lua",
    "/usr/share/foreman-orders/count-primes.lua",
    "/etc/rc.d/foreman.lua",
    "/etc/foreman.cfg",
  },
  -- The COMMAND's capabilities. The service checks who asks; it runs through
  -- rc.d with its own authority.
  capabilities = { "ipc:foreman" },
  service      = { defaultState = "disabled" },
  requires     = { "cluster-master" },
  recommends   = { "tape-authenticator", "ai-exec" },
}
